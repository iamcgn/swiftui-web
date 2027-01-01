#!/usr/bin/env python3
"""Copies a package's Metal source files, and the headers they include, for makeDefaultLibrary().

    scripts/metal-sources.py <out folder> <resource list>     (from the package's folder)
    scripts/metal-sources.py --self-test

SwiftPM builds `.metal` only on Apple's platforms, so scripts/build-wasm.sh puts them among the
app's resources, in one folder, where a device finds them by name (decisions 0031 and 0032).

A quoted include is found as Xcode finds it: beside the file that names it, or else anywhere in the
package. Two files may share a name, such as one ShaderTypes.h per folder of shaders. The second
is then copied as ShaderTypes-2.h, and the includes that mean it say so, so each file still reads
its own. An include that could mean several different headers names them all instead, which no
header answers to: the device leaves that shader file out and says why, as guessing could draw
with another's constants.
"""
import os
import re
import sys
import tempfile

INCLUDE = re.compile(r'^([ \t]*#[ \t]*(?:include|import)[ \t]*")([^"\n]+)(")', re.M)
SKIPPED = {".build", ".git", "checkouts", "node_modules"}


def read(path):
    with open(path, encoding="utf-8", errors="surrogateescape", newline="") as file:
        return file.read()


def collect(root):
    """The files to write, as (name, text) with the `.metal` files first, and what to tell the builder."""
    metal, headers = [], {}
    for folder, folders, files in os.walk(root):
        folders[:] = sorted(d for d in folders if d not in SKIPPED)
        for name in sorted(files):
            path = os.path.join(folder, name)
            if not os.path.isfile(path):
                continue
            if name.endswith(".metal"):
                metal.append(path)
            if name.endswith((".h", ".hpp", ".metal")):
                headers.setdefault(name, []).append(path)
    metal.sort()

    names, taken, order, notes = {}, set(), [], []   # a file's real path to the name it is copied under

    def take(path):
        real = os.path.realpath(path)
        if real in names:
            return
        stem, extension = os.path.splitext(os.path.basename(path))
        name, count = stem + extension, 1
        while name.lower() in taken:   # a Mac's disk doesn't tell Types.h from types.h
            count += 1
            name = f"{stem}-{count}{extension}"
        taken.add(name.lower())
        names[real] = name
        order.append(path)

    def find(file, name):
        """The files that `name` could mean in `file`: none, the one, or several that differ."""
        beside = os.path.normpath(os.path.join(os.path.dirname(file), name))
        if os.path.isfile(beside):
            return [beside]
        found = headers.get(os.path.basename(name), [])
        ending = os.sep + os.path.normpath(name)
        found = [path for path in found if path.endswith(ending)] or found
        return found[:1] if len({read(path) for path in found}) == 1 else found

    for path in metal:
        take(path)
    texts, at = {}, 0
    while at < len(order):
        file = order[at]
        at += 1

        def resolved(match):
            found = find(file, match[2])
            if not found:
                notes.append(f"{shown(file)} includes {match[2]}, which isn't in the package")
                return match[0]
            if len(found) > 1:
                could = ", ".join(shown(path) for path in found)
                notes.append(f"{shown(file)} is left out: it includes {match[2]}, which could be any of {could}")
                return f"{match[1]}{match[2]} (could be any of {could}){match[3]}"
            take(found[0])
            name = names[os.path.realpath(found[0])]
            return match[0] if name == os.path.basename(match[2]) else match[1] + name + match[3]

        def shown(path):
            return os.path.relpath(path, root)

        texts[file] = INCLUDE.sub(resolved, read(file))
    return [(names[os.path.realpath(path)], texts[path]) for path in order], notes


def main():
    if sys.argv[1:] == ["--self-test"]:
        return self_test()
    out, listed = sys.argv[1:]
    files, notes = collect(".")
    for note in notes:
        print(f"metal: {note}")
    if not files:
        return 0
    os.makedirs(out, exist_ok=True)
    for name, text in files:
        with open(os.path.join(out, name), "w", encoding="utf-8", errors="surrogateescape", newline="") as file:
            file.write(text)
    with open(listed, "a", encoding="utf-8") as lines:
        lines.writelines(f"metal/{name}\n" for name, _ in files)
    copied = sorted(name for name, _ in files if not name.endswith(".metal"))
    if copied:
        print("metal: headers " + " ".join(copied))
    return 0


def self_test():
    cases = [
        ("a header beside its file, and one that it includes from elsewhere in the package",
         {"S/A.metal": '#include <metal_stdlib>\n#include "T.h"\n', "S/T.h": '#import "Deep.hpp"\r\n', "Other/Deep.hpp": "deep", "S/Unused.h": "no"},
         {"A.metal": '#include <metal_stdlib>\n#include "T.h"\n', "T.h": '#import "Deep.hpp"\r\n', "Deep.hpp": "deep"}, 0),
        ("two folders with a header of one name (issue 1585)",
         {"A/A.metal": '#include "Shared.h"\nA', "B/B.metal": '#include "Shared.h"\nB', "A/Shared.h": "3", "B/Shared.h": "7"},
         {"A.metal": '#include "Shared.h"\nA', "B.metal": '#include "Shared-2.h"\nB', "Shared.h": "3", "Shared-2.h": "7"}, 0),
        ("the same, one level down",
         {"A/A.metal": '#include "One.h"', "A/One.h": '#include "Shared.h"', "A/Shared.h": "3", "B/B.metal": '#include "Two.h"', "B/Two.h": '#include "Shared.h"', "B/Shared.h": "7"},
         {"A.metal": '#include "One.h"', "One.h": '#include "Shared.h"', "Shared.h": "3", "B.metal": '#include "Two.h"', "Two.h": '#include "Shared-2.h"', "Shared-2.h": "7"}, 0),
        ("a path picks its own, from beside the file or by its end",
         {"A.metal": '#include "X/T.h"\n#include "Y/T.h"', "X/T.h": "x", "Deep/Y/T.h": "y"},
         {"A.metal": '#include "X/T.h"\n#include "T-2.h"', "T.h": "x", "T-2.h": "y"}, 0),
        ("two shader files of one name, and names that differ by case",
         {"A/S.metal": '#include "T.h"', "A/T.h": "a", "B/S.metal": '#include "t.h"', "B/t.h": "b"},
         {"S.metal": '#include "T.h"', "S-2.metal": '#include "t-2.h"', "T.h": "a", "t-2.h": "b"}, 0),
        ("headers that include each other",
         {"A.metal": '#include "One.h"', "One.h": '#include "Two.h"', "Two.h": '#include "One.h"'},
         {"A.metal": '#include "One.h"', "One.h": '#include "Two.h"', "Two.h": '#include "One.h"'}, 0),
        ("several copies of one header are one answer",
         {"S/A.metal": '#include "T.h"', "X/T.h": "t", "Y/T.h": "t"},
         {"A.metal": '#include "T.h"', "T.h": "t"}, 0),
        ("several different ones are none",
         {"S/A.metal": '#include "T.h"', "X/T.h": "x", "Y/T.h": "y"},
         {"A.metal": '#include "T.h (could be any of X/T.h, Y/T.h)"'}, 1),
        ("one that isn't there",
         {"A.metal": '#include "T.h"'}, {"A.metal": '#include "T.h"'}, 1),
    ]
    failures = 0
    for what, given, expected, notes in cases:
        with tempfile.TemporaryDirectory() as root:
            for name, text in {**given, ".build/checkouts/X/Not.metal": "no"}.items():
                os.makedirs(os.path.dirname(os.path.join(root, name)), exist_ok=True)
                with open(os.path.join(root, name), "w", encoding="utf-8", newline="") as file:
                    file.write(text)
            files, said = collect(root)
        if dict(files) != expected or len(files) != len(expected) or len(said) != notes:
            failures += 1
            print(f"metal-sources self-test: {what}\n  gave {dict(files)!r} {said!r}\n  not  {expected!r}", file=sys.stderr)
    print(f"metal-sources self-test: {len(cases)} cases, {failures} failures")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
