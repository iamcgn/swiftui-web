#!/usr/bin/env python3
"""Measure the SF Symbols of Fixtures/Goldens/symbol/metrics-full.txt (macOS) in an iOS simulator at
the same variants, and write the ones iOS lays out differently to
Fixtures/Goldens/symbol/metrics-ios.txt, in the same format: name, then width, height and descent per
variant. `scripts/symbol-metrics-table.py` puts them into the table the iOS profile reads first.
Every variant is measured twice and the two runs must agree.

    python3 scripts/symbol-metrics-ios.py <booted simulator's UDID>
"""
import subprocess, sys, tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
FULL = ROOT / "Fixtures/Goldens/symbol/metrics-full.txt"
OUT = ROOT / "Fixtures/Goldens/symbol/metrics-ios.txt"
# The columns of metrics-full.txt (`scripts/symbol-metrics-full.swift`).
VARIANTS = [(s, "-", "medium") for s in (10, 11, 12, 13, 15, 17, 22, 26)] + [
    (13, "semibold", "medium"), (13, "bold", "medium"), (13, "-", "small"), (13, "-", "large")] + [
    (s, "-", "medium") for s in (20, 28, 34)] + [
    (17, w, "medium") for w in ("light", "medium", "semibold", "bold", "heavy")] + [
    (17, "-", "small"), (17, "-", "large"), (36, "-", "medium")]


def main():
    device = sys.argv[1]
    mac = {p[0]: p[1:] for p in (line.split() for line in FULL.read_text().splitlines()) if p}
    if any(len(v) != 3 * len(VARIANTS) for v in mac.values()): sys.exit("metrics-full.txt has other columns")
    ios = {name: [] for name in mac}
    with tempfile.TemporaryDirectory() as folder:
        names, probe = Path(folder) / "names.txt", Path(folder) / "symbol-metrics-ios"
        names.write_text("\n".join(mac))
        subprocess.run(["xcrun", "--sdk", "iphonesimulator", "swiftc", "-swift-version", "5", "-target", "arm64-apple-ios27.0-simulator",
                        "-o", str(probe), str(ROOT / "scripts/symbol-metrics-ios.swift")], check=True)
        for variant in VARIANTS:
            command = ["xcrun", "simctl", "spawn", device, str(probe), str(names), *map(str, variant)]
            runs = [subprocess.run(command, check=True, capture_output=True, text=True).stdout for _ in range(2)]
            if runs[0] != runs[1]: sys.exit(f"two runs differ at {variant}")
            for line in runs[0].splitlines():
                name, *values = line.split()
                if len(values) != 3 or float(values[0]) == 0: sys.exit(f"{name} was not measured at {variant}")
                ios[name] += values
    rows = [name for name in mac if list(map(float, ios[name])) != list(map(float, mac[name]))]
    OUT.write_text("".join(f"{name} {' '.join(ios[name])}\n" for name in rows))
    print(f"{len(rows)} of {len(mac)} symbols differ; wrote {OUT.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
