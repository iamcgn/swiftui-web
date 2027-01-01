#!/usr/bin/env bash
# Builds a corpus app (Tools/Coverage/corpus.json) to run in a browser, the way the scan builds it
# to compile: its repository at a pinned commit, laid out by Tools/Coverage/sweep.py as a package
# whose app target is an executable linking SwiftUIWeb, then bundled with PackageToJS like an
# example (scripts/build-wasm.sh). Building without errors doesn't show an app works; the flow
# its Playwright script runs does (Playwright/corpus/<app>.mjs).
#
# Nothing of the app is kept in this repository or published: the clone and the bundle live in
# the work folder, which CI leaves on the runner.
#
#   scripts/run-corpus-app.sh <App> <commit> [--work dir] [--ios] [--sdk name] [--release]
#
# The build is a debug one, as an app's screenshot mode and other `#if DEBUG` code need. With
# --release it is a release build with DEBUG still defined for every target, to time the app as
# users run it.
#
# Prints, last, the folder to serve (its index.html loads the bundle).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="${1:?usage: run-corpus-app.sh <App> <commit> [--work dir] [--ios] [--sdk name]}"
REF="${2:?the commit to build}"
shift 2
WORK="${RUNNER_TEMP:-/tmp}/corpus-run"; IOS=""; RELEASE=""; SDK="swift-$(cat "$ROOT/.swift-version")-RELEASE_wasm"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --work) WORK="$2"; shift 2;;
    --ios) IOS="--ios"; shift;;
    --sdk) SDK="$2"; shift 2;;
    --release) RELEASE=1; shift;;
    *) echo "unknown argument $1"; exit 1;;
  esac
done
mkdir -p "$WORK"
# The app's corpus entry, pinned to the commit asked for.
python3 -I - "$ROOT/Tools/Coverage/corpus.json" "$APP" "$REF" "$WORK/corpus.json" <<'PY'
import json, sys
corpus = json.load(open(sys.argv[1]))
entries = [a for a in corpus["apps"] if a["name"] == sys.argv[2]]
if not entries:
    sys.exit(f"{sys.argv[2]} is not in the corpus")
json.dump({"apps": [{**entries[0], "ref": sys.argv[3]}]}, open(sys.argv[4], "w"))
PY
python3 "$ROOT/Tools/Coverage/sweep.py" plan --corpus "$WORK/corpus.json" --work "$WORK/src" --batch-size 1 -o "$WORK/plan.json"
python3 "$ROOT/Tools/Coverage/sweep.py" fetch --plan "$WORK/plan.json" --work "$WORK/src" --batch 0
python3 "$ROOT/Tools/Coverage/sweep.py" prepare --plan "$WORK/plan.json" --work "$WORK/src" --batch 0 --root "$ROOT" $IOS -o "$WORK/pkg"
# The app's executable target, and JavaScriptKit for PackageToJS (`swift package js`).
PRODUCT=$(python3 -I - "$WORK/plan.json" <<'PY'
import json, sys
apps = json.load(open(sys.argv[1]))["apps"]
print(next(t["module"] for t in apps[0]["targets"] if t.get("app") and not t.get("skip")))
PY
)
python3 -I - "$WORK/pkg/Package.swift" <<'PY'
import sys
path = sys.argv[1]
text = open(path).read()
anchor = "platforms: [.macOS(.v14)],\n    dependencies: [\n"
assert anchor in text, "the sweep's manifest has no dependencies list"
text = text.replace(anchor, anchor + '        .package(url: "https://github.com/swiftwasm/JavaScriptKit.git", from: "0.49.0"),\n', 1)
open(path, "w").write(text)
PY
if [[ -n "$RELEASE" ]]; then
  python3 -I - "$WORK/pkg/Package.swift" <<'PY'
import sys
path = sys.argv[1]
text = open(path).read()
assert "swiftSettings: [" in text
open(path, "w").write(text.replace("swiftSettings: [", 'swiftSettings: [.define("DEBUG"), '))
PY
fi
# swiftly picks its toolchain from the nearest .swift-version, and the work folder is outside
# this checkout (a runner's home can hold an older one): this repository's version, here too.
cp "$ROOT/.swift-version" "$WORK/pkg/.swift-version"
# The page: the apps' own, which loads the bundle and the asset manifest from .build/wasm.
cp "$ROOT/Apps/index.html" "$WORK/pkg/index.html"
CONFIG=(--debug); [[ -n "$RELEASE" ]] && CONFIG=()
SWIFTUIWEB_WASM_SDK="$SDK" "$ROOT/scripts/build-wasm.sh" "$WORK/pkg" ${CONFIG[@]+"${CONFIG[@]}"} --product "$PRODUCT"
echo "corpus app: $APP ($PRODUCT) at $REF"
echo "$WORK/pkg"
