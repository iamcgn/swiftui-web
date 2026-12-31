#!/bin/bash
# bench.html in the browsers a Mac already has: Chrome in a profile of its own, then Safari.
# Installs nothing, leaves a Safari that was open alone, and stops what it started.
#   mac-bench.sh <site> <out> [safari|only-safari]
here=$(cd "$(dirname "$0")" && pwd); site=$1 out=$2; port=8793; mkdir -p "$out"; out=$(cd "$out" && pwd)
cp "$here"/bench.html "$here"/bench-page.js "$site"/
{ sw_vers; sysctl -n machdep.cpu.brand_string; uptime; } > "$out/machine.txt"
node "$here/serve.mjs" "$site" $port "$out/reports.jsonl" & server=$!
sleep 1; url=http://localhost:$port/bench.html
waitfor() { for _ in $(seq $2); do grep -q "\"name\":\"$1\",\(\"done\"\|\"failed\"\)" "$out/reports.jsonl" 2>/dev/null && return 0; sleep 1; done; echo "$1: no answer in $2 s" | tee -a "$out/machine.txt"; }
profile=$(mktemp -d)
if [ "$3" != only-safari ]; then
"/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" --version >> "$out/machine.txt"
"/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" --headless=new --user-data-dir="$profile" --no-first-run --no-default-browser-check --force-device-scale-factor=2 --window-size=1100,1000 "$url?report=chrome&pictures" > "$out/chrome.log" 2>&1 & chrome=$!
waitfor chrome 100; kill $chrome; wait $chrome 2>/dev/null; 
fi
rm -rf "$profile"
if [ "$3" = safari ] || [ "$3" = only-safari ]; then
  if pgrep -u "$(id -u)" -x Safari > /dev/null; then echo "Safari was open already, so it was left alone" >> "$out/machine.txt"
  else
    defaults read /Applications/Safari.app/Contents/Info.plist CFBundleShortVersionString >> "$out/machine.txt"
    only=$(node -p 'encodeURIComponent("^(1,000 draw|10,000|Lit|100,000|Fractal|Blurred)")')
    open -g -a Safari "$url?report=safari&timer&pictures&only=$only"; sleep 3; safari=$(pgrep -u "$(id -u)" -x Safari | head -1); waitfor safari 100; [ -n "$safari" ] && kill "$safari"
  fi
fi
kill $server; node "$here/pictures.mjs" "$out"
