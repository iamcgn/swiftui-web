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
app = next((t["module"] for t in apps[0]["targets"] if t.get("app") and not t.get("skip")), None)
if not app:
    local = [t["module"] + (" (executable)" if t.get("executable") else "") + (" (skipped)" if t.get("skip") else "")
             for t in apps[0]["targets"] if not t.get("remote")]
    sys.exit("the scan found no app target to run; its own targets: " + ", ".join(local))
print(app)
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
# What the app's bundle holds on iOS, from its Xcode project: its Info.plist as Xcode writes it
# (for `Bundle.main`'s version and identifier) and its resource files (a GoogleService-Info.plist,
# sample data, fonts, and its string tables in `.lproj` folders and string catalogs), which
# scripts/build-wasm.sh adds to the page's assets; its asset catalogs come from the app's own folder.
APP_DIR=$(python3 -I - "$ROOT/Tools/Coverage" "$WORK/src/$APP" "$WORK/pkg" <<'PY'
import json, shutil, sys
from pathlib import Path
sys.path.insert(0, sys.argv[1])
import xcodeproj
root, pkg = Path(sys.argv[2]), Path(sys.argv[3])
pbx = [p for p in root.rglob("project.pbxproj") if ".build" not in p.parts]
bundle = xcodeproj.app_bundle(root, pbx) if pbx else None
if not bundle:
    print(root)
    sys.exit(0)
(pkg / ".app-info.json").write_text(json.dumps(bundle["info"], sort_keys=True))
out = pkg / ".app-resources"
shutil.rmtree(out, ignore_errors=True)
for source, dest in bundle["resources"]:
    (out / dest).parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(root / source, out / dest)
# Firebase: the app's own project config is never used, and one the app keeps out of its
# repository is never missing: a made-up project stands in (Tools/Coverage/fixtures), so no run
# reaches a real project.
import re
uses_firebase = any(re.search(r"^\s*import\s+Firebase", f.read_text(errors="replace"), re.M)
                    for f in root.rglob("*.swift") if ".build" not in f.parts and f.is_file())
if uses_firebase or (out / "GoogleService-Info.plist").exists():
    out.mkdir(parents=True, exist_ok=True)
    shutil.copy2(Path(sys.argv[1]) / "fixtures" / "GoogleService-Info.plist", out / "GoogleService-Info.plist")
    print("app bundle: a made-up GoogleService-Info.plist stands in for the app's Firebase project", file=sys.stderr)
print(f"app bundle: {bundle['target']}, {len(bundle['info'])} Info.plist keys, {len(bundle['resources'])} resource file(s)", file=sys.stderr)
print(root / bundle["project"])
PY
)
export SWIFTUIWEB_ASSETS="$APP_DIR"
export SWIFTUIWEB_C_INCLUDE_AFTER="$ROOT/Tools/Coverage/wasi-include"
[[ -f "$WORK/pkg/.app-info.json" ]] && export SWIFTUIWEB_APP_INFO="$WORK/pkg/.app-info.json"
[[ -d "$WORK/pkg/.app-resources" ]] && export SWIFTUIWEB_APP_RESOURCES="$WORK/pkg/.app-resources"
# swiftly picks its toolchain from the nearest .swift-version, and the work folder is outside
# this checkout (a runner's home can hold an older one): this repository's version, here too.
cp "$ROOT/.swift-version" "$WORK/pkg/.swift-version"
# The page: the apps' own, which loads the bundle and the asset manifest from .build/wasm.
cp "$ROOT/Apps/index.html" "$WORK/pkg/index.html"
CONFIG=(--debug); [[ -n "$RELEASE" ]] && CONFIG=()
SWIFTUIWEB_WASM_SDK="$SDK" "$ROOT/scripts/build-wasm.sh" "$WORK/pkg" ${CONFIG[@]+"${CONFIG[@]}"} --product "$PRODUCT"
echo "corpus app: $APP ($PRODUCT) at $REF"
echo "$WORK/pkg"
