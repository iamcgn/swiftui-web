#!/usr/bin/env python3
"""Fails when a directory we publish holds an Apple font file (SF Pro, SF Mono, New York…).

Apple's fonts are licensed only for mock-ups of interfaces on Apple's platforms, never to be
redistributed or embedded, so no app bundle, demo or site page may carry one. scripts/assets.py
leaves them out when it copies an app's fonts; this check runs on what is about to be published
(scripts/build-wasm.sh on every bundle, scripts/build-landing.sh on the whole site).

    scripts/check-fonts.py <dir>...            # exit 1 listing each Apple font
    scripts/check-fonts.py --remove <dir>...   # delete each, with a warning (a bundle's package resources)
    scripts/check-fonts.py --self-test
"""
import os
import struct
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from assets import apple_font, font_tables  # noqa: E402

FONT_SUFFIXES = {".ttf", ".otf", ".ttc", ".woff", ".woff2", ".dfont"}
# Apple's system families as file names, for the formats whose names aren't read here.
APPLE_FILE_PREFIXES = ("sf-", "sfpro", "sfmono", "sfcompact", "sfarabic", "sfhebrew", "sfns", "newyork", "new-york", "new york")


def is_apple_font(path):
    data = path.read_bytes()
    if path.suffix.lower() in (".ttf", ".otf") and apple_font(data, font_tables(data)):
        return True
    return path.name.lower().lstrip(".").startswith(APPLE_FILE_PREFIXES)


def apple_fonts(directories):
    found = []
    for directory in directories:
        for path in sorted(Path(directory).rglob("*")):
            if path.is_file() and path.suffix.lower() in FONT_SUFFIXES and is_apple_font(path):
                found.append(path)
    return found


def remove(directories):
    for path in apple_fonts(directories):
        path.unlink()
        print(f"::warning::{path}: removed, an Apple font (its license allows no redistribution)", file=sys.stderr)
    return 0


def check(directories, quiet=False):
    found = apple_fonts(directories)
    for path in [] if quiet else found:
        print(f"::error::{path}: an Apple font, which its license forbids publishing", file=sys.stderr)
    return 1 if found else 0


def fake_font(entries):
    """A minimal sfnt with `head`, `hhea` and a `name` table holding the given (id, text) entries."""
    strings = b"".join(text.encode("utf-16-be") for _, text in entries)
    records, offset = b"", 0
    for name_id, text in entries:
        length = len(text.encode("utf-16-be"))
        records += struct.pack(">HHHHHH", 3, 1, 0x409, name_id, length, offset)
        offset += length
    name = struct.pack(">HHH", 0, len(entries), 6 + 12 * len(entries)) + records + strings
    tables = [(b"head", bytes(54)), (b"hhea", bytes(36)), (b"name", name)]
    header = struct.pack(">IHHHH", 0x00010000, len(tables), 0, 0, 0)
    directory, body, at = b"", b"", 12 + 16 * len(tables)
    for tag, table in tables:
        directory += tag + struct.pack(">III", 0, at + len(body), len(table))
        body += table
    return header + directory + body


def self_test():
    failures = 0
    with tempfile.TemporaryDirectory() as root:
        root = Path(root)
        cases = {
            "apple/SF-Pro-Rounded-Bold.otf": (fake_font([(0, "© 2020 Apple Inc."), (1, "SF Pro Rounded")]), True),
            "apple/Renamed.ttf": (fake_font([(1, "Body"), (8, "Apple Inc.")]), True),
            "apple/Serif.ttf": (fake_font([(1, "New York Medium")]), True),
            "apple/SFMono-Regular.woff2": (b"wOF2", True),
            "free/Abel.ttf": (fake_font([(0, "Copyright (c) 2011, Matthew Desmond"), (1, "Abel")]), False),
            "free/Inter.woff2": (b"wOF2", False),
        }
        for name, (data, apple) in cases.items():
            path = root / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(data)
            if is_apple_font(path) != apple:
                print(f"check-fonts self-test: {name} read as {'Apple' if not apple else 'free'}", file=sys.stderr)
                failures += 1
        if check([root / "free"], quiet=True) != 0 or check([root / "apple"], quiet=True) != 1:
            print("check-fonts self-test: a directory's verdict is wrong", file=sys.stderr)
            failures += 1
        for path in apple_fonts([root / "apple"]):
            path.unlink()
        if check([root], quiet=True) != 0 or len(list((root / "free").iterdir())) != 2:
            print("check-fonts self-test: removing left an Apple font or took a free one", file=sys.stderr)
            failures += 1
    print(f"check-fonts self-test: {len(cases) + 2} cases, {failures} failures")
    return 1 if failures else 0


if __name__ == "__main__":
    if sys.argv[1:] == ["--self-test"]:
        sys.exit(self_test())
    if sys.argv[1:2] == ["--remove"] and sys.argv[2:]:
        sys.exit(remove(sys.argv[2:]))
    if not sys.argv[1:]:
        sys.exit(__doc__)
    sys.exit(check(sys.argv[1:]))
