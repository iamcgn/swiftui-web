#!/usr/bin/env python3
"""Patches the JavaScriptKit that SwiftPM checked out for an app built with a 64-bit Int (decision 0033).

JavaScriptKit (https://github.com/swiftwasm/JavaScriptKit) is MIT-licensed, Copyright (c) 2020 Yuta
Saito; the changes this script makes to its files are under the same licence, whose text is in the
LICENSE file of the checkout it edits. Only scripts/build-wasm.sh runs it, and only for a build with
the -objc-int64 SDK, so every other build uses JavaScriptKit as released.

- Int and UInt's jsValue assert a 32-bit width, so a debug build of such an app stopped at the first
  Int it passed to JavaScript (EasyCrypto). The assertion goes: a 64-bit value crosses as the same
  number, exact up to 2^53 as any JavaScript number.
- JSTypedArray<Int> and <UInt> pick Int32Array and Uint32Array by pointer width, which is still 32
  bits there, so each 8-byte element was read as two. They take BigInt64Array and BigUint64Array.

It edits lines rather than applying a diff, since each app resolves its own JavaScriptKit version
(0.49 to 0.67 at the time of writing), and fails if a line it expects has changed.

    scripts/patch-javascriptkit-int64.py <scratch path>     (the build's --scratch-path)
"""
import pathlib, re, sys

MARK = "swiftui-web (decision 0033)"


def fail(message):
    sys.exit(f"error: {message}; update scripts/patch-javascriptkit-int64.py for this JavaScriptKit")


def checkout(scratch):
    for name in ("JavaScriptKit", "javascriptkit"):
        path = pathlib.Path(scratch, "checkouts", name)
        if path.is_dir():
            return path
    sys.exit(f"error: no JavaScriptKit checkout under {scratch}/checkouts")


def convertible(text):
    # The two `assert(Self.bitWidth == 32)` lines, in Int's and UInt's jsValue.
    lines = [l for l in text.splitlines(keepends=True) if l.strip() == "assert(Self.bitWidth == 32)"]
    if len(lines) != 2:
        fail(f"ConvertibleToJSValue.swift has {len(lines)} 32-bit assertions, not 2")
    for line in lines:
        indent = line[: len(line) - len(line.lstrip())]
        text = text.replace(line, f"{indent}// {MARK}: no 32-bit assertion, a 64-bit Int crosses as the same number.\n", 1)
    return text


def typed(text):
    for swift, big in (("Int", "BigInt64Array"), ("UInt", "BigUint64Array")):
        block = re.search(r"extension %s: TypedArrayElement \{.*?#if _pointerBitWidth\(_32\)\n(\s*)return (.+)\n" % swift, text, re.S)
        if not block:
            fail(f"JSTypedArray.swift has no 32-bit typedArrayClass for {swift}")
        indent, expr = block.group(1), block.group(2)
        line = f"{indent}return {expr}\n"
        new = (f"{indent}// {MARK}: with a 64-bit {swift} over 32-bit memory an element is 8 bytes.\n"
               f"{indent}if {swift}.bitWidth == 64 {{ return JSObject.global.{big}.object! }}\n" + line)
        start = block.start(0)
        text = text[:start] + text[start:].replace(line, new, 1)
    return text


def main():
    root = checkout(sys.argv[1])
    files = {
        root / "Sources/JavaScriptKit/ConvertibleToJSValue.swift": convertible,
        root / "Sources/JavaScriptKit/BasicObjects/JSTypedArray.swift": typed,
    }
    if all(MARK in p.read_text() for p in files):
        print("JavaScriptKit: already patched for a 64-bit Int")
        return
    for path, edit in files.items():
        if not path.is_file():
            fail(f"{path.relative_to(root)} is missing")
        text = path.read_text()
        if MARK not in text:
            # SwiftPM leaves a checkout read-only; the patched file stays so too.
            mode = path.stat().st_mode
            path.chmod(mode | 0o200)
            path.write_text(edit(text))
            path.chmod(mode)
    print(f"JavaScriptKit: patched for a 64-bit Int (scripts/patch-javascriptkit-int64.py, {root})")


main()
