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
if [[ "$BR" -gt "$BUDGET" ]]; then
  if [[ "${SIZE_GATE_ENFORCE:-0}" == 1 ]]; then echo "size gate FAILED"; exit 1; fi
  echo "::warning::$PKG is $((BR - BUDGET)) bytes over its brotli budget of $BUDGET (not enforced until parity)"
fi
