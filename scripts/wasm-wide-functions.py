#!/usr/bin/env python3
"""The functions of a wasm module whose parameter count passes a browser's limit (V8 and
JavaScriptCore refuse a module with a function type of more than 1,000 parameters, so the page
never starts), with their names from the module's name section, demangled where swift-demangle
is on PATH.

    python3 scripts/wasm-wide-functions.py app.wasm [--limit 1000]
"""
import shutil, subprocess, sys


def leb(data, pos):
    result = shift = 0
    while True:
        byte = data[pos]; pos += 1
        result |= (byte & 0x7F) << shift
        shift += 7
        if not byte & 0x80:
            return result, pos


def main():
    path = sys.argv[1]
    limit = int(sys.argv[sys.argv.index("--limit") + 1]) if "--limit" in sys.argv else 1000
    data = open(path, "rb").read()
    pos, types, funcs, imported, names = 8, [], [], 0, {}
    while pos < len(data):
        sid = data[pos]; size, pos = leb(data, pos + 1); end = pos + size
        if sid == 1:   # types
            count, p = leb(data, pos)
            for _ in range(count):
                p += 1   # 0x60
                n, p = leb(data, p); p += n
                m, p = leb(data, p); p += m
                types.append(n)
        elif sid == 2:   # imports: functions take indices first
            count, p = leb(data, pos)
            for _ in range(count):
                n, p = leb(data, p); p += n
                n, p = leb(data, p); p += n
                kind = data[p]; p += 1
                if kind == 0:
                    t, p = leb(data, p); funcs.append(t); imported += 1
                elif kind == 1:
                    p += 1; flags, p = leb(data, p); _, p = leb(data, p)
                    if flags & 1: _, p = leb(data, p)
                elif kind == 2:
                    flags, p = leb(data, p); _, p = leb(data, p)
                    if flags & 1: _, p = leb(data, p)
                elif kind == 3:
                    p += 2
                else:
                    p += 1
        elif sid == 3:   # functions
            count, p = leb(data, pos)
            for _ in range(count):
                t, p = leb(data, p); funcs.append(t)
        elif sid == 0:   # custom: the name section
            n, p = leb(data, pos)
            if data[p:p + n] == b"name":
                p += n
                while p < end:
                    sub = data[p]; ssize, p = leb(data, p + 1); send = p + ssize
                    if sub == 1:
                        count, q = leb(data, p)
                        for _ in range(count):
                            idx, q = leb(data, q); ln, q = leb(data, q)
                            names[idx] = data[q:q + ln].decode(errors="replace"); q += ln
                    p = send
        pos = end
    wide = [(i, types[t]) for i, t in enumerate(funcs) if t < len(types) and types[t] > limit]
    widest = max((types[t] for t in funcs if t < len(types)), default=0)
    print(f"wasm: {len(funcs)} functions, the widest takes {widest} parameters; {len(wide)} over {limit}")
    demangle = shutil.which("swift-demangle")
    for index, params in sorted(wide, key=lambda w: -w[1])[:20]:
        name = names.get(index, f"function {index}")
        if demangle and name.startswith("$s"):
            name = subprocess.run([demangle, "--simplified", name], capture_output=True, text=True).stdout.strip() or name
        print(f"  {params} parameters: {name[:400]}")


if __name__ == "__main__":
    main()
