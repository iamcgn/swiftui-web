#!/bin/bash
# The demo as a folder a static server can hold: pack.sh <out>
set -e; root=$(cd "$(dirname "$0")/../.." && pwd); mkdir -p "$1"
cp -R "$root/Examples/MetalDemo/.build/wasm/plugins/PackageToJS/outputs/Package" "$1/app"
cp "$root/Packages/WebGPUMetal/Runtime/boot.js" "$1/boot.js"
cp "$root/Playwright/webgpu-metal/report.js" "$1/report.js"; node "$root/Playwright/webgpu-metal/gl-replay.mjs" "$1/gl-replay.js"
mkdir -p "$1/shim"; cp "$root"/Playwright/node_modules/@bjorn3/browser_wasi_shim/dist/*.js "$1/shim/" 2>/dev/null || true
sed -e 's|<script src="boot.js">|<script src="report.js"></script><script src="gl-replay.js"></script>&|' -e 's|./.build/wasm/plugins/PackageToJS/outputs/Package/|./app/|' "$root/Examples/MetalDemo/index.html" > "$1/index.html"
