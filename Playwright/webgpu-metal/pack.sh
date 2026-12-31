#!/bin/bash
# The demo as a folder a static server can hold: pack.sh <out>
set -e; root=$(cd "$(dirname "$0")/../.." && pwd); mkdir -p "$1"
cp -R "${SITE_PACKAGE:-$root/Examples/MetalDemo/.build/wasm/plugins/PackageToJS/outputs/Package}" "$1/app"
cp "$root/Packages/WebGPUMetal/Runtime/boot.js" "$1/boot.js"
cp "$root/Playwright/webgpu-metal/report.js" "$1/report.js"; node "$root/Playwright/webgpu-metal/gl-replay.mjs" "$1/gl-replay.js"
mkdir -p "$1/shim"; cp "$root"/Playwright/node_modules/@bjorn3/browser_wasi_shim/dist/*.js "$1/shim/" 2>/dev/null || true
sed -e 's|<script src="boot.js">|<script src="report.js"></script><script src="gl-replay.js"></script>&|' -e 's|./.build/wasm/plugins/PackageToJS/outputs/Package/|./app/|' "$root/Examples/MetalDemo/index.html" > "$1/index.html"
# The WASI shim from beside the page, not a CDN.
grep -rlE "cdn.jsdelivr.net/npm/@bjorn3/browser_wasi_shim" "$1/app" | while read -r f; do depth=$(dirname "${f#$1/}" | tr -cd / | wc -c); up=../; for _ in $(seq $depth); do up=../$up; done; sed -i.bak -E "s#https://cdn.jsdelivr.net/npm/@bjorn3/browser_wasi_shim@[^\"'/]+/\+esm#${up}shim/index.js#g" "$f" && rm "$f.bak"; done
