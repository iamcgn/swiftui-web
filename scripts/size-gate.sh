#!/usr/bin/env bash
# Reports the release wasm bundle's size against its brotli budget. The budgets are not enforced
# until parity (owner, 2026-12-27: "let's remove the size limit for now and come back to it once
# we have parity"): a bundle over its budget prints a warning and the size, and the step passes.
# Set SIZE_GATE_ENFORCE=1 to fail again. Budgets in force until then (decision 0006): Counter,
# UIKitCounter and UIKitSettings 4 MiB (the default here; 3 MiB before Nov 24, 2026), the gallery
# 4.5 MiB and the progress page 4 MiB (scripts/build-landing.sh).
# Usage: scripts/size-gate.sh Examples/Counter [budget-bytes]
set -euo pipefail
PKG="${1:-Examples/Counter}"; BUDGET="${2:-4194304}"
DIR="$PKG/.build/wasm/plugins/PackageToJS/outputs/Package"
WASM="$(ls "$DIR"/*.wasm | head -1)"
RAW=$(stat -f%z "$WASM" 2>/dev/null || stat -c%s "$WASM")
BR=$(brotli -q 11 -c "$WASM" | wc -c | tr -d ' ')
echo "$WASM: raw $RAW bytes, brotli $BR bytes (budget $BUDGET)"
# Full Foundation on wasm brings ICU's data and FoundationInternationalization (decision 0006):
# about 43 MB raw, 11 MB brotli in the gallery of Dec 31, 2026, from one fixture file's
# `import Foundation` (issue 1579). SwiftUI and the shadows re-export WebFoundation instead.
if grep -qaF -e "-lFoundationInternationalization" "$WASM"; then
  echo "::warning::$PKG links full Foundation and ICU: a target it builds imports Foundation where WebFoundation is meant (look for a bare 'import Foundation' outside #if !os(WASI))"
fi
# Which of our larger modules the bundle links, by their mangled names (a Swift module M appears
# as <length>M in the symbols and metadata that name it). SIZE_GATE_NO_MODULES lists modules the
# bundle must not link: Counter had WebFoundationFormats put back through Core Image's barcodes
# (#1577) a day after #1597 took it out, 0.85 MB brotli that no size check named. Like the
# budgets, it warns by name until parity and fails only with SIZE_GATE_ENFORCE=1; at parity it
# turns into a failure with the other limits.
python3 - "$WASM" "$PKG" "${SIZE_GATE_NO_MODULES:-}" "${SIZE_GATE_ENFORCE:-0}" <<'PY'
import re, sys
wasm, pkg, banned, enforce = sys.argv[1], sys.argv[2], sys.argv[3].split(), sys.argv[4] == "1"
data = open(wasm, "rb").read()
def links(module):
    return re.search(rb"(?<![0-9])%d%s(?![a-z])" % (len(module), module.encode()), data) is not None
if not links("SwiftUI") and not links("UIKitWebCore"):
    print(f"::warning::{pkg}: the bundle carries no module names, so the module check can't run")
    sys.exit(0)
watched = ["WebFoundationFormats", "WebMetal", "WebPNG", "WebBarcodes", "WebImageDestination"]
print(f"{pkg} links: " + (", ".join(m for m in watched if links(m)) or "none of " + ", ".join(watched)))
bad = [m for m in banned if links(m)]
for m in bad:
    level = "error" if enforce else "warning"
    print(f"::{level}::{pkg} LINKS {m}, WHICH IT MUST NOT: a target every app links has started depending on it (check the Package.swift dependencies that name it)")
sys.exit(1 if bad and enforce else 0)
PY
if [[ "$BR" -gt "$BUDGET" ]]; then
  if [[ "${SIZE_GATE_ENFORCE:-0}" == 1 ]]; then echo "size gate FAILED"; exit 1; fi
  echo "::warning::$PKG is $((BR - BUDGET)) bytes over its brotli budget of $BUDGET (not enforced until parity)"
fi
