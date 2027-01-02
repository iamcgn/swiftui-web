#!/usr/bin/env bash
# Builds a wasm bundle for an example/app package using the JavaScriptKit PackageToJS plugin.
# Usage: scripts/build-wasm.sh Examples/Counter [--debug] [--product Name]
#        scripts/build-wasm.sh Apps --product Scrumdinger   (one of the apps of decision 0021)
#        --int64: Int holds 64 bits, as on a phone (decision 0033). An app asks for it for good with
#        the line `// swiftui-web: int64` in its Package.swift (`// swiftui-web: int64 Name` for
#        one product of a package).
set -euo pipefail
PKG="${1:-Examples/Counter}"; shift || true
DEBUG=0; PRODUCT=""; INT64="${SWIFTUIWEB_INT64:-0}"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --debug) DEBUG=1; shift;;
    --product) PRODUCT="$2"; shift 2;;
    --int64) INT64=1; shift;;
    *) echo "unknown argument $1"; exit 1;;
  esac
done
PRODUCT_FLAG=""; [[ -n "$PRODUCT" ]] && PRODUCT_FLAG="--product $PRODUCT"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# SWIFTUIWEB_WASM_SDK picks the Swift SDK: the stock one, or the Objective-C runtime one
# (`swift-<version>-RELEASE_wasm-objc`, decision 0023) that unmodified @objc apps need.
SDK="${SWIFTUIWEB_WASM_SDK:-swift-$(cat "$ROOT/.swift-version")-RELEASE_wasm}"
STOCK_SDK="swift-$(cat "$ROOT/.swift-version")-RELEASE_wasm"
# On wasm32 Swift's Int is 32 bits, and a larger number stops the build (a literal) or the app.
# The -objc-int64 SDK has a 64-bit Int over the same 32-bit memory (decision 0033).
if grep -qE "^// swiftui-web: int64( *| .*\b${PRODUCT:-$(basename "$PKG")}\b.*)$" "$PKG/Package.swift" 2>/dev/null; then INT64=1; fi
[[ "$INT64" == 1 && "$SDK" != *-int64 ]] && SDK="$STOCK_SDK-objc-int64"
# shellcheck disable=SC1091
. "$(dirname "$0")/env.sh"
case "$PKG" in *Gallery|*Gallery/) python3 "$(dirname "$0")/gen-fixture-sources.py";; esac   # fixture code shown in the gallery
# The landing and progress pages' data, from Docs/support.json and Docs/todo.json (not committed).
case "$PKG" in *Examples/Landing|*Examples/Landing/|*Examples/Progress|*Examples/Progress/) python3 "$ROOT/scripts/gen-progress.py" >/dev/null;; esac
# The apps whose `#if os(iOS)` branches are the app the browser runs build from a copy with
# that condition read as true (decision 0025, Apps/ios-conditions.txt).
case "$PKG" in Apps|Apps/|*/Apps|*/Apps/) python3 "$ROOT/scripts/ios-conditions.py";; esac
if [[ "$SDK" == *-int64 ]]; then
  SDKS="$(swift sdk list 2>/dev/null || true)"
  [[ $'\n'"$SDKS"$'\n' == *$'\n'"$SDK"$'\n'* ]] || { echo "error: a 64-bit Int needs the Swift SDK $SDK: run scripts/objc-sdk/install-int64.sh" >&2; exit 1; }
fi
cd "$PKG"
# A number that doesn't fit is an error about a literal; say what makes it fit.
INT_LOG="$(mktemp)"; trap 'rm -f "$INT_LOG"' EXIT
wasm_build() {
  local status=0
  "$@" 2>&1 | tee "$INT_LOG" || status=$?
  if [[ $status != 0 && "$SDK" != *-int64 ]] && grep -qE "overflows when stored into 'U?Int'" "$INT_LOG"; then
    echo "note: this app has a number too large for wasm32's 32-bit Int. Build it with --int64, or put the line \`// swiftui-web: int64\` in its Package.swift (decision 0033)." >&2
  fi
  return $status
}
# Package traits the app needs (decision 0024): a Core Data app whose files import only SwiftUI
# or Foundation needs the CoreData trait on its SwiftUIWeb and Shadows dependencies; an app that
# names Decimal needs the DecimalFormatting trait on Shadows for Decimal.formatted and on
# SwiftUIWeb for plotting one in Charts; one that names DateComponentsFormatter or the like needs
# FoundationFormats on SwiftUIWeb (and on UIKitWeb, for a file that imports only UIKit and names
# NSCountedSet or NSMutableArray); one that names CGImageDestination needs ImageWriting on
# SwiftUIWeb, so `import AVFoundation` brings the destinations as Apple's does.
python3 "$ROOT/Tools/Traits/traits.py" . --check Package.swift || true
# The 4 MB wasm stack (wasm-ld defaults to 64 KB) is set per package in Package.swift (linkerSettings).
# Each SDK builds in a scratch path of its own: a module the stock SDK's compiler wrote is
# stale for the Objective-C runtime SDK's and the other way round (the same triple, different
# compilers and `canImport`s — SwiftPM does not rebuild it). The page loads the bundle from
# `.build/wasm`, so another SDK's bundle is copied there after its build.
SCRATCH=.build/wasm; [[ "$SDK" != "$STOCK_SDK" ]] && SCRATCH=".build/wasm-${SDK#swift-*-RELEASE_wasm-}"
# No `.swift_modhash`: swiftc stamps each object with a hash of its LLVM module (to skip
# unchanged codegen in incremental builds). On Mach-O and ELF it is a section the loader never
# maps, but wasm-ld links it as data, so every bundle shipped about 7 KB of hashes that brotli
# cannot compress, and some of them changed from one clean build to the next (the drift of
# Counter's compressed size around the decision 0006 budget).
NO_MODHASH=(-Xswiftc -Xfrontend -Xswiftc -disable-incremental-llvm-codegen)
# The Objective-C runtime SDK builds with SwiftPM's native build system. Swift 6.4 builds with
# Swift Build by default, which with this SDK's toolset compiles the host's macro tools against
# the wrong headers and leaves `-package-name` off its wasm modules (the 6.4.4 landing deploy:
# "module '_stddef' requires feature ...", "the package access level used on '_runs' requires
# a package name"); the stock SDK builds with Swift Build.
BUILD_SYSTEM=(); [[ "$SDK" != "$STOCK_SDK" ]] && BUILD_SYSTEM=(--build-system native)
# A corpus app's C packages (scripts/run-corpus-app.sh) find the scan's stand-ins for the POSIX
# headers WASI lacks (c-ares' netdb.h, Thunderbird), after the SDK's own, as the scan builds them.
INCLUDE_AFTER=(); [[ -n "${SWIFTUIWEB_C_INCLUDE_AFTER:-}" ]] && INCLUDE_AFTER=(-Xcc -idirafter -Xcc "$SWIFTUIWEB_C_INCLUDE_AFTER")
# A 64-bit Int (decision 0033) builds with a patched JavaScriptKit: as released it assumes 32 bits.
if [[ "$SDK" == *-int64 ]]; then
  swift package --disable-sandbox ${BUILD_SYSTEM[@]+"${BUILD_SYSTEM[@]}"} --scratch-path "$SCRATCH" resolve
  python3 "$ROOT/scripts/patch-javascriptkit-int64.py" "$SCRATCH"
fi
if [[ $DEBUG == 1 ]]; then
  wasm_build swift package --disable-sandbox ${BUILD_SYSTEM[@]+"${BUILD_SYSTEM[@]}"} --swift-sdk "$SDK" --scratch-path "$SCRATCH" "${NO_MODHASH[@]}" ${INCLUDE_AFTER[@]+"${INCLUDE_AFTER[@]}"} js $PRODUCT_FLAG --use-cdn --debug-info-format dwarf
else
  # `-internalize-at-link`: without it the compiler marks every public declaration as used, so
  # the linker keeps each library's whole public surface whether or not the app calls it (an
  # unused `NSString.draw(at:)` shipped in Counter). With it, public symbols are ordinary ones
  # that `--gc-sections` drops when nothing references them. An executable is the end of the
  # line, so nothing outside the bundle can need them (decision 0006: Counter 3,145,362 →
  # 3,050,901 bytes brotli).
  wasm_build swift package --disable-sandbox ${BUILD_SYSTEM[@]+"${BUILD_SYSTEM[@]}"} --swift-sdk "$SDK" --scratch-path "$SCRATCH" -c release -Xswiftc -Osize "${NO_MODHASH[@]}" ${INCLUDE_AFTER[@]+"${INCLUDE_AFTER[@]}"} \
    -Xswiftc -Xfrontend -Xswiftc -internalize-at-link js $PRODUCT_FLAG --use-cdn
fi
# Asset catalogs (decision 0011): every *.xcassets of the package becomes assets/manifest.js plus
# the image files in the bundle; index.html includes the script before the module.
BUNDLE=".build/wasm/plugins/PackageToJS/outputs/Package"
if [[ "$SCRATCH" != .build/wasm ]]; then
  rm -rf "$BUNDLE" && mkdir -p "$(dirname "$BUNDLE")" && cp -R "$SCRATCH/plugins/PackageToJS/outputs/Package" "$BUNDLE"
fi
# Metal on WebGPU (decision 0032): `MTLCreateSystemDefaultDevice()` answers at once and a page's
# GPU doesn't, so an app that asks for a device (its wasm names the page's) starts once the page
# has asked for one, or found it has none.
if grep -qa __swiftuiwebGPU "$BUNDLE"/*.wasm && ! grep -q __swiftuiwebGPUReady "$BUNDLE/index.js"; then
  { cat "$ROOT/Packages/WebGPUMetal/Runtime/boot.js"; echo "await globalThis.__swiftuiwebGPUReady;"; cat "$BUNDLE/index.js"; } > "$BUNDLE/index.js.new" && mv "$BUNDLE/index.js.new" "$BUNDLE/index.js"
  echo "Metal: the page asks for its GPU before the app starts"
fi
# An app of decision 0021 takes the catalogs of its own upstream tree (Apps/README.md), not
# every app's (three AccentColors).
case "$PKG" in *Gallery|*Gallery/) ASSETS="$ROOT/Fixtures";; *) ASSETS=".";; esac
case "$PRODUCT" in
  SwiftUI2048) ASSETS="upstream/SwiftUI-2048";;
  Scrumdinger) ASSETS="upstream/Scrumdinger";;
  Ember) ASSETS="upstream/ember-hackernews";;
esac
# A corpus app (scripts/run-corpus-app.sh) takes the catalogs of its own project's folder.
ASSETS="${SWIFTUIWEB_ASSETS:-$ASSETS}"
rm -rf "$BUNDLE/assets"
python3 "$ROOT/scripts/assets.py" "$ASSETS" --js "$BUNDLE/assets/manifest.js" --out "$BUNDLE/assets"
# The app's Info.plist as Xcode writes it, which the browser host gives `Bundle.main`.
if [[ -n "${SWIFTUIWEB_APP_INFO:-}" && -f "$SWIFTUIWEB_APP_INFO" ]]; then
  python3 -I - "$SWIFTUIWEB_APP_INFO" "$BUNDLE/assets/manifest.js" <<'PY'
import json, sys
info = json.load(open(sys.argv[1], encoding="utf-8"))
with open(sys.argv[2], "a", encoding="utf-8") as script:
    script.write("(function(){var m=window.__swiftuiwebAssets;if(m)m.info=" + json.dumps(info, separators=(",", ":")) + ";})();\n")
PY
  echo "app info: $(python3 -I -c 'import json,sys; print(len(json.load(open(sys.argv[1]))))' "$SWIFTUIWEB_APP_INFO") key(s)"
fi
# A package target's processed resources (`resources: [.process("Resources")]`, SwiftPM lays
# them out as `<Package>_<Target>.resources`) join the assets, where `Bundle.url(forResource:)`
# looks (decision 0021); catalogs and string catalogs are the manifest's. Swift Build (the
# default from Swift 6.4, the stock SDK) puts them in `out/Products/<Configuration>-webassembly-
# wasm32/<Package>_<Target>.bundle`; SwiftPM's native build system (the Objective-C runtime SDK)
# in `wasm32-unknown-wasip1/<configuration>/<Package>_<Target>.resources`. Only this build's
# configuration is read, so a bundle left by an earlier build of the other one is not copied.
if [[ $DEBUG == 1 ]]; then CONFIG=debug; CONFIGURATION=Debug; else CONFIG=release; CONFIGURATION=Release; fi
# The copied files are listed in the manifest (`resources`), so `Bundle` reads one when the app
# asks (`Data(contentsOf: Bundle.module.url(forResource:withExtension:)!)`, a `.strings` table)
# and never asks for a file that isn't there.
RESOURCE_LIST="$BUNDLE/assets/.resources"
: > "$RESOURCE_LIST"
# Where each copied file came from (bundle, path, source), so a name two bundles share can be
# given each bundle's own copy below.
RESOURCE_ORIGINS="$BUNDLE/assets/.resource-origins"
: > "$RESOURCE_ORIGINS"
# Swift Build's product folder is named for the configuration and platform, whose spelling has
# changed between releases, so every product folder of this configuration is looked in.
RESOURCE_DIRS=()
while IFS= read -r dir; do RESOURCE_DIRS+=("$dir"); done < <(
  { find "$SCRATCH/out/Products" -mindepth 2 -maxdepth 2 -type d \( -name '*.bundle' -o -name '*.resources' \) -path "*/$CONFIGURATION-*" 2>/dev/null
    find "$SCRATCH/wasm32-unknown-wasip1/$CONFIG" -mindepth 1 -maxdepth 1 -type d -name '*.resources' 2>/dev/null; } | sort -u)
echo "package resources: ${#RESOURCE_DIRS[@]} bundle(s)${RESOURCE_DIRS[*]:+: ${RESOURCE_DIRS[*]##*/}}"
# A package that declares resources but whose bundle wasn't found: where the build put bundles.
if [[ ${#RESOURCE_DIRS[@]} == 0 ]] && grep -q 'resources:' Package.swift 2>/dev/null; then
  find "$SCRATCH" -maxdepth 6 -type d \( -name '*.bundle' -o -name '*.resources' \) -not -path '*/checkouts/*' 2>/dev/null | head -20 | sed 's/^/package resources: candidate /'
fi
for RES in ${RESOURCE_DIRS[@]+"${RESOURCE_DIRS[@]}"}; do
  [[ -d "$RES" ]] || continue
  # A bundle laid out as Apple's (`Contents/Resources/…`) keeps its files under that folder;
  # they are copied from there, as `Bundle` finds them beside the assets.
  ROOT_IN="$RES"
  for inner in "$RES/Contents/Resources" "$RES/Resources"; do [[ -d "$inner" ]] && { ROOT_IN="$inner"; break; }; done
  (cd "$ROOT_IN" && find . -type f ! -path '*.xcassets/*' ! -name 'Info.plist' | while read -r f; do
    mkdir -p "$OLDPWD/$BUNDLE/assets/$(dirname "$f")" && cp "$f" "$OLDPWD/$BUNDLE/assets/$f" && echo "${f#./}" >> "$OLDPWD/$RESOURCE_LIST"
    printf '%s\t%s\t%s\n' "${RES##*/}" "${f#./}" "$PWD/${f#./}" >> "$OLDPWD/$RESOURCE_ORIGINS"; done)
  echo "package resources: ${RES##*/}: $(find "$RES" -type f | sed "s|^$RES/||" | head -20 | tr '\n' ' ')"
done
# The app's own bundle resources, as its Xcode project copies them (scripts/run-corpus-app.sh).
if [[ -n "${SWIFTUIWEB_APP_RESOURCES:-}" && -d "$SWIFTUIWEB_APP_RESOURCES" ]]; then
  (cd "$SWIFTUIWEB_APP_RESOURCES" && find . -type f | while read -r f; do
    mkdir -p "$OLDPWD/$BUNDLE/assets/$(dirname "$f")" && cp "$f" "$OLDPWD/$BUNDLE/assets/$f" && echo "${f#./}" >> "$OLDPWD/$RESOURCE_LIST"
    printf '%s\t%s\t%s\n' "app" "${f#./}" "$PWD/${f#./}" >> "$OLDPWD/$RESOURCE_ORIGINS"; done)
  echo "app resources: $(find "$SWIFTUIWEB_APP_RESOURCES" -type f | wc -l | tr -d ' ') file(s)"
fi
# The copies above share the assets' one folder, where the last copy of a name wins. A name that
# two bundles (or a bundle and the app) share is also copied into each target bundle's own
# folder, `<Package>_<Target>.resources/<path>`, and listed there, so each target's
# `Bundle.module` reads its own (WebFoundation's Bundle.swift looks there first); the main
# bundle keeps the file beside the assets.
python3 -I - "$RESOURCE_ORIGINS" "$RESOURCE_LIST" "$BUNDLE/assets" <<'PY'
import os, shutil, sys
origins, listing, assets = sys.argv[1:4]
sources = {}
for line in open(origins, encoding="utf-8"):
    name, path, source = line.rstrip("\n").split("\t", 2)
    sources.setdefault(path, {})[name] = source
with open(listing, "a", encoding="utf-8") as listed:
    for path, by_bundle in sorted(sources.items()):
        if len(by_bundle) < 2:
            continue
        for name, source in sorted(by_bundle.items()):
            stem = next((name[: -len(suffix)] for suffix in (".resources", ".bundle") if name.endswith(suffix)), None)
            if not stem:
                continue
            own = f"{stem}.resources/{path}"
            os.makedirs(os.path.dirname(os.path.join(assets, own)), exist_ok=True)
            shutil.copyfile(source, os.path.join(assets, own))
            listed.write(own + "\n")
            print(f"package resources: {own} (a name another bundle shares)")
PY
rm -f "$RESOURCE_ORIGINS"
# The package's Metal source files, and the headers they include, join the resources under `metal/`,
# where a device's `makeDefaultLibrary()` (WebGL2's or WebGPU's) finds them.
python3 -I "$ROOT/scripts/metal-sources.py" "$BUNDLE/assets/metal" "$RESOURCE_LIST"
echo "package resources: listed $(grep -c . "$RESOURCE_LIST" || true) file(s)"
python3 -I - "$RESOURCE_LIST" "$BUNDLE/assets/manifest.js" <<'PY'
import json, sys
paths = sorted(set(line.strip() for line in open(sys.argv[1], encoding="utf-8") if line.strip()))
if paths:
    with open(sys.argv[2], "a", encoding="utf-8") as script:
        script.write("(function(){var m=window.__swiftuiwebAssets;if(m)m.resources=" + json.dumps(paths, separators=(",", ":")) + ";})();\n")
PY
rm -f "$RESOURCE_LIST"
# The full SF Symbol layout table (sw-symbols): fetched by the host on the first symbol outside
# the built-in set.
cp "$ROOT/Fixtures/Goldens/symbol/metrics-full.txt" "$BUNDLE/assets/symbol-metrics.txt"
# The gallery's fixture code (scripts/gen-fixture-sources.py): fetched by the page, not linked.
case "$PKG" in *Gallery|*Gallery/) cp "$ROOT/Examples/Gallery/.build/fixture-sources.txt" "$BUNDLE/assets/";; esac
# No Apple font is ever published (its license allows mock-ups only): assets.py leaves them out
# of an app's fonts, a package resource that is one is removed here, and the bundle is checked.
python3 -I "$ROOT/scripts/check-fonts.py" --remove "$BUNDLE"
python3 -I "$ROOT/scripts/check-fonts.py" "$BUNDLE"
echo "Bundle: $PKG/$BUNDLE"
