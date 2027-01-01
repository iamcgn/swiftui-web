#!/usr/bin/env bash
# Patches the JavaScriptKit that SwiftPM checked out for an app built with a 64-bit Int (decision
# 0033): scripts/patches/javascriptkit-int64.patch, whose header says what it changes and why.
# Only scripts/build-wasm.sh calls it, and only for a build with the -objc-int64 SDK, so every
# other build uses JavaScriptKit as released.
#   scripts/patch-javascriptkit-int64.sh <scratch path>     (the build's --scratch-path)
set -euo pipefail
PATCH="$(cd "$(dirname "$0")" && pwd)/patches/javascriptkit-int64.patch"
CHECKOUT=""
for d in "$1"/checkouts/JavaScriptKit "$1"/checkouts/javascriptkit; do [[ -d "$d" ]] && CHECKOUT="$d" && break; done
[[ -n "$CHECKOUT" ]] || { echo "error: no JavaScriptKit checkout under $1/checkouts" >&2; exit 1; }
if git -C "$CHECKOUT" apply --check -R "$PATCH" 2>/dev/null; then
  echo "JavaScriptKit: already patched for a 64-bit Int"
elif git -C "$CHECKOUT" apply "$PATCH"; then
  echo "JavaScriptKit: patched for a 64-bit Int (scripts/patches/javascriptkit-int64.patch)"
else
  echo "error: scripts/patches/javascriptkit-int64.patch doesn't apply to $CHECKOUT ($(git -C "$CHECKOUT" describe --tags --always 2>/dev/null)); update it for this JavaScriptKit" >&2
  exit 1
fi
