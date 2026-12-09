#!/usr/bin/env python3
"""The iOS branches of an app's `#if os(iOS)` (decision 0025).

On wasm every `os(...)` condition is false, so an iOS app's `#if os(iOS)` code (a binding one
view passes and another declares only on iOS, the iOS toolbar placement) would compile its
other branch, which is not the app the browser emulates. For each app listed in
`Apps/ios-conditions.txt` this copies `Apps/upstream/<app>` to `Apps/ios-sources/<app>` with
`os(iOS)` read as true in `#if`/`#elseif` lines (and an import of FoundationEssentials or
FoundationInternationalization made an import of Foundation, as an iPhone's SDK has neither
module, and a name qualified with either module a name in Foundation) and nothing else changed (same files, same lines, so diagnostics keep their line numbers); `Apps/Package.swift` builds the copy. The
upstream tree itself stays exactly its pin (scripts/check-apps.sh). A file is rewritten only
when its text changes, so an incremental build recompiles nothing it need not.
"""
import os
import re
import shutil
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
APPS = os.path.join(ROOT, "Apps")
CONDITION = re.compile(r"^(\s*#\s*(?:if|elseif)\b.*)$")
IOS = re.compile(r"\bos\(\s*iOS\s*\)")
# In a condition that keeps Foundation API off WASI (`#if canImport(Foundation) && !os(WASI)`),
# `os(WASI)` reads false: that guard is about swift-corelibs-foundation, and Foundation here is
# WebFoundation, which has the API. Other `os(WASI)` conditions are about the platform and stay.
FOUNDATION_GUARD = re.compile(r"\bcanImport\(\s*Foundation\s*\)|\bFoundationNetworking\b")
WASI = re.compile(r"\bos\(\s*WASI\s*\)")
# An import of one of Foundation's halves, which aren't modules on an iPhone, becomes an import of
# Foundation, whose types here are WebFoundation's (decision 0017). `canImport` of either half stays
# true, so a file's non-Darwin branch still compiles, as `canImport(Darwin)` is false on wasm.
FOUNDATION_HALF = re.compile(
    r"^(\s*(?:@\w+(?:\([^)]*\))?\s+)*(?:(?:public|package|internal|fileprivate|private)\s+)?import\s+)"
    r"Foundation(?:Essentials|Internationalization)(?=\s*(?://.*)?$)"
)
# A name qualified with either half's module (`FoundationEssentials.JSONEncoder()`) names it in
# Foundation, which the file now imports in that half's place.
FOUNDATION_HALF_QUALIFIED = re.compile(r"\bFoundation(?:Essentials|Internationalization)\.(?=[A-Za-z_])")


def code_runs(line, mask, start):
    """`line` (which starts at `start` in the text `mask` was made from) as consecutive
    (begin, end, is_code) runs."""
    runs, a = [], 0
    for k in range(1, len(line) + 1):
        if k == len(line) or bool(mask[start + k]) != bool(mask[start + a]):
            runs.append((a, k, bool(mask[start + a])))
            a = k
    return runs


def code_mask(text):
    """One byte per character of `text`: 1 where it is Swift code, 0 inside a comment, a string
    literal (plain, multi-line or raw, apart from the code of its interpolations) or a `#/…/#`
    regex literal. A bare `/…/` regex literal reads as code: telling one from division takes the
    parser, and none in the corpus holds a qualified Foundation name."""
    n = len(text)
    mask = bytearray([1]) * n
    interpolations = []  # per open `\(`: [paren depth, quote, hashes] of the string it continues

    def string(start, k, quote, hashes):
        # The literal from `start` (its opening delimiter, or the `)` ending an interpolation) to
        # its closing delimiter; returns where code resumes.
        close = quote + "#" * hashes
        escape = "\\" + "#" * hashes
        while k < n:
            if text.startswith(close, k):
                k += len(close)
                break
            if quote == '"' and text[k] == "\n":
                break
            if text.startswith(escape, k):
                k += len(escape)
                if k < n and text[k] == "(":
                    mask[start:k + 1] = bytes(k + 1 - start)
                    interpolations.append([1, quote, hashes])
                    return k + 1
                k += 1
                continue
            k += 1
        mask[start:k] = bytes(k - start)
        return k

    i = 0
    while i < n:
        c = text[i]
        if text.startswith("//", i):
            j = text.find("\n", i)
            j = n if j < 0 else j
            mask[i:j] = bytes(j - i)
            i = j
        elif text.startswith("/*", i):
            j, level = i + 2, 1
            while j < n and level:
                if text.startswith("/*", j):
                    level, j = level + 1, j + 2
                elif text.startswith("*/", j):
                    level, j = level - 1, j + 2
                else:
                    j += 1
            mask[i:j] = bytes(j - i)
            i = j
        elif c == "#" or c == '"':
            j = i
            while j < n and text[j] == "#":
                j += 1
            hashes = j - i
            if j < n and text[j] == '"':
                # `"""` opens a multi-line literal only at the end of its line (`#""""#` is `""`).
                end = text.find("\n", j)
                multi = text.startswith('"""', j) and not text[j + 3:n if end < 0 else end].strip()
                quote = '"""' if multi else '"'
                i = string(i, j + len(quote), quote, hashes)
            elif hashes and j < n and text[j] == "/":
                close = "/" + "#" * hashes
                k = text.find(close, j + 1)
                k = n if k < 0 else k + len(close)
                mask[i:k] = bytes(k - i)
                i = k
            else:
                i = j
        elif interpolations and c in "()":
            interpolations[-1][0] += 1 if c == "(" else -1
            if interpolations[-1][0]:
                i += 1
            else:
                _, quote, hashes = interpolations.pop()
                i = string(i, i + 1, quote, hashes)
        else:
            i += 1
    return mask


def rewrite(text: str) -> str:
    # Only code changes: a string, regex literal or comment that spells a directive, an import or
    # a qualified name keeps its text (`"FoundationEssentials.JSONEncoder"` stays as written).
    mask = code_mask(text)
    lines = text.split("\n")
    offset = 0
    for i, line in enumerate(lines):
        start = offset
        offset += len(line) + 1
        at_code = bool(line) and mask[start]
        if at_code and CONDITION.match(line):
            # Only the directive's code changes: a trailing comment that names FoundationNetworking
            # or spells `os(iOS)` neither changes what the condition means nor is rewritten.
            runs = code_runs(line, mask, start)
            guards = any(FOUNDATION_GUARD.search(line[a:b]) for a, b, code in runs if code)
            lines[i] = "".join(
                ((WASI.sub("false", IOS.sub("true", line[a:b])) if guards else IOS.sub("true", line[a:b]))
                 if code else line[a:b])
                for a, b, code in runs
            )
        else:
            line = FOUNDATION_HALF_QUALIFIED.sub(
                lambda m: "Foundation." if mask[start + m.start()] else m.group(0), line
            )
            if at_code:
                line = FOUNDATION_HALF.sub(r"\1Foundation", line)
            lines[i] = line
    return "\n".join(lines)


def mirror(app: str) -> int:
    source = os.path.join(APPS, "upstream", app)
    target = os.path.join(APPS, "ios-sources", app)
    if not os.path.isdir(source):
        print(f"ios-conditions: no Apps/upstream/{app} (submodules not checked out?)", file=sys.stderr)
        return 1
    seen = set()
    changed = 0
    for directory, dirs, files in os.walk(source):
        dirs[:] = [d for d in dirs if d != ".git"]
        relative = os.path.relpath(directory, source)
        os.makedirs(os.path.join(target, relative), exist_ok=True)
        for name in files:
            if name == ".git":
                continue
            src = os.path.join(directory, name)
            dst = os.path.normpath(os.path.join(target, relative, name))
            seen.add(dst)
            if name.endswith(".swift"):
                with open(src, encoding="utf-8", errors="surrogateescape") as f:
                    text = rewrite(f.read())
                old = None
                if os.path.exists(dst):
                    with open(dst, encoding="utf-8", errors="surrogateescape") as f:
                        old = f.read()
                if old != text:
                    with open(dst, "w", encoding="utf-8", errors="surrogateescape") as f:
                        f.write(text)
                    changed += 1
            elif not os.path.exists(dst) or os.path.getmtime(dst) < os.path.getmtime(src) or os.path.getsize(dst) != os.path.getsize(src):
                shutil.copy2(src, dst)
                changed += 1
    # Files upstream no longer has.
    for directory, _, files in os.walk(target):
        for name in files:
            path = os.path.normpath(os.path.join(directory, name))
            if path not in seen:
                os.remove(path)
                changed += 1
    print(f"ios-conditions: Apps/ios-sources/{app} ({changed} files written)")
    return 0


# Each case: Swift text in, the rewrite's text out. `--self-test` checks this script's rewrite and
# the coverage sweep's (Tools/Coverage/sweep.py's ios_conditions), which must agree.
SELF_TEST = [
    ("#if os(iOS)\n#elseif os(macOS)\n#endif", "#if true\n#elseif os(macOS)\n#endif"),
    ("#if canImport(Foundation) && !os(WASI)", "#if canImport(Foundation) && !false"),
    ("#if os(WASI)", "#if os(WASI)"),
    ("import FoundationEssentials", "import Foundation"),
    ("@preconcurrency internal import FoundationInternationalization // dates", "@preconcurrency internal import Foundation // dates"),
    ("let encoder = FoundationEssentials.JSONEncoder()", "let encoder = Foundation.JSONEncoder()"),
    ('let name = "FoundationEssentials.JSONEncoder"', 'let name = "FoundationEssentials.JSONEncoder"'),
    ("let r = #/FoundationInternationalization.Locale/#", "let r = #/FoundationInternationalization.Locale/#"),
    ('let raw = #"FoundationEssentials.URL "quoted""#; let u = FoundationEssentials.URL(string: s)',
     'let raw = #"FoundationEssentials.URL "quoted""#; let u = Foundation.URL(string: s)'),
    ('let s = "\\(FoundationEssentials.Date.now) FoundationEssentials.Date"',
     'let s = "\\(Foundation.Date.now) FoundationEssentials.Date"'),
    ('let t = """\nimport FoundationEssentials\n#if os(iOS)\nFoundationEssentials.Data\n"""\nlet d = FoundationEssentials.Data()',
     'let t = """\nimport FoundationEssentials\n#if os(iOS)\nFoundationEssentials.Data\n"""\nlet d = Foundation.Data()'),
    ("// FoundationEssentials.Data\n/* #if os(iOS) /* FoundationEssentials.URL */ */ let x = FoundationEssentials.URL.self",
     "// FoundationEssentials.Data\n/* #if os(iOS) /* FoundationEssentials.URL */ */ let x = Foundation.URL.self"),
    ('let e = #""""#; let f = FoundationEssentials.URL.self', 'let e = #""""#; let f = Foundation.URL.self'),
    ('let q = "a\\"b FoundationEssentials.Data"; f(FoundationEssentials.Data())',
     'let q = "a\\"b FoundationEssentials.Data"; f(Foundation.Data())'),
    # A trailing comment changes neither what a directive means nor its own text.
    ("#if !os(WASI) // FoundationNetworking\nlet x = 1\n#endif", "#if !os(WASI) // FoundationNetworking\nlet x = 1\n#endif"),
    ("#if os(iOS) /* os(iOS) */ || canImport(Foundation) && !os(WASI) // os(iOS)",
     "#if true /* os(iOS) */ || canImport(Foundation) && !false // os(iOS)"),
    ("#if os(macOS) // was os(iOS), FoundationNetworking", "#if os(macOS) // was os(iOS), FoundationNetworking"),
]


def self_test() -> int:
    import importlib.util

    spec = importlib.util.spec_from_file_location("sweep", os.path.join(ROOT, "Tools", "Coverage", "sweep.py"))
    sweep = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(sweep)
    failures = 0
    for given, expected in SELF_TEST:
        for name, function in (("ios-conditions.py", rewrite), ("sweep.py", sweep.ios_conditions)):
            got = function(given)
            if got != expected:
                failures += 1
                print(f"ios-conditions self-test: {name} rewrote {given!r}\n  to {got!r}\n  not {expected!r}", file=sys.stderr)
    print(f"ios-conditions self-test: {len(SELF_TEST)} cases, {failures} failures")
    return 1 if failures else 0


def main() -> int:
    if sys.argv[1:] == ["--self-test"]:
        return self_test()
    listing = os.path.join(APPS, "ios-conditions.txt")
    with open(listing, encoding="utf-8") as f:
        apps = [line.split("#")[0].strip() for line in f]
    status = 0
    for app in filter(None, apps):
        status |= mirror(app)
    return status


if __name__ == "__main__":
    sys.exit(main())
