#!/bin/bash
# The packed demo on a Mac: Chrome (pictures, then speed), and Safari in an iPhone simulator.
#   mac.sh <site> <out>
site=$1 out=$2 port=8791; mkdir -p "$out/shots"; root=$(cd "$(dirname "$0")" && pwd)
(cd "$root/.." && npm install && npm install --no-save playwright@latest) > /tmp/npm.log 2>&1
node "$root/serve.mjs" "$site" $port "$PWD/$out/simulator.jsonl" & server=$!
cp -R "$root/../node_modules/@bjorn3/browser_wasi_shim/dist" /tmp/shim
sleep 1; url=http://127.0.0.1:$port/index.html
sw_vers > "$out/machine.txt"; sysctl -n machdep.cpu.brand_string >> "$out/machine.txt"
node --import "$root/../ci-local-shim.mjs" "$root/probe.mjs" $url --real --channel chrome --headed --out "$out/shots" 2>&1 | tee "$out/probe.log"
node --import "$root/../ci-local-shim.mjs" "$root/bench.mjs" $url --channel chrome --headed --shots "$out/shots" --out "$out/bench.json" 2>&1 | tee "$out/bench.log"
[ "$3" = no-simulator ] && { kill $server; exit 0; }
xcrun simctl list devices available > "$out/simulators.txt"
id=$(grep -E "iPhone 1[67]" "$out/simulators.txt" | tail -1 | grep -oE "[0-9A-F-]{36}")
xcrun simctl boot "$id" && xcrun simctl bootstatus "$id" -b > /dev/null
for scene in cubes particles glow; do
  xcrun simctl openurl "$id" "http://localhost:$port/index.html?scene=$scene&report=sim-$scene"; sleep 45
  xcrun simctl io "$id" screenshot "$out/shots/simulator-$scene.png" > /dev/null 2>&1
done
xcrun simctl shutdown "$id"; kill $server; cat "$out/simulator.jsonl"; true
