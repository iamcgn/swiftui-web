#!/bin/bash
# The demo as a folder a static server can hold: pack.sh <out>
set -e; root=$(cd "$(dirname "$0")/../.." && pwd); mkdir -p "$1"
cp -R "$root/Examples/MetalDemo/.build/wasm/plugins/PackageToJS/outputs/Package" "$1/app"
cp "$root/Packages/WebGPUMetal/Runtime/boot.js" "$1/boot.js"
sed 's|./.build/wasm/plugins/PackageToJS/outputs/Package/|./app/|' "$root/Examples/MetalDemo/index.html" > "$1/index.html"
