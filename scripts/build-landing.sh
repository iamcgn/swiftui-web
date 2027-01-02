#!/usr/bin/env bash
# Builds the landing page as a static site for GitHub Pages: Examples/Landing/dist holds
# index.html and the wasm bundle. Usage: scripts/build-landing.sh [--debug]
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
python3 "$ROOT/scripts/gen-progress.py"
"$ROOT/scripts/build-wasm.sh" Examples/Landing ${1:+"$1"}
DIST="$ROOT/Examples/Landing/dist"
rm -rf "$DIST" && mkdir -p "$DIST"
# The bundle lives under a name unique to this build, so browsers that cached the previous
# index.js and wasm (Pages sends max-age=600; Safari keeps modules longer) fetch the new ones.
BUNDLE="bundle-$(git -C "$ROOT" rev-parse --short HEAD)-$(date +%Y%m%d%H%M)"
cp -R "$ROOT/Examples/Landing/.build/wasm/plugins/PackageToJS/outputs/Package" "$DIST/$BUNDLE"
# The page's loading bar measures the download against the wasm size (Pages serves it gzip
# compressed, so the response's Content-Length is not the byte count the stream delivers).
WASM="$DIST/$BUNDLE/Landing.wasm"
BYTES=$(stat -f%z "$WASM" 2>/dev/null || stat -c%s "$WASM")
sed -e "s|./.build/wasm/plugins/PackageToJS/outputs/Package/|./$BUNDLE/|" -e "s|data-wasm-bytes=\"\"|data-wasm-bytes=\"$BYTES\"|" \
  "$ROOT/Examples/Landing/index.html" > "$DIST/index.html"
# The gallery (decision 0016): a release build of every fixture with its source and steps at
# /gallery/, with the same loading screen; the deploy refuses a bundle over its budget.
"$ROOT/scripts/build-wasm.sh" Examples/Gallery ${1:+"$1"}
GALLERY="$DIST/gallery"
mkdir -p "$GALLERY"
GBUNDLE="bundle-$(git -C "$ROOT" rev-parse --short HEAD)-$(date +%Y%m%d%H%M)"
cp -R "$ROOT/Examples/Gallery/.build/wasm/plugins/PackageToJS/outputs/Package" "$GALLERY/$GBUNDLE"
GWASM="$GALLERY/$GBUNDLE/Gallery.wasm"
GBYTES=$(stat -f%z "$GWASM" 2>/dev/null || stat -c%s "$GWASM")
sed -e "s|./.build/wasm/plugins/PackageToJS/outputs/Package/|./$GBUNDLE/|g" -e "s|data-wasm-bytes=\"\"|data-wasm-bytes=\"$GBYTES\"|" \
  "$ROOT/Examples/Gallery/index.html" > "$GALLERY/index.html"
if [[ -z "${1:-}" ]]; then
  # The size line (raw and brotli) and the gate: 4.5 MiB brotli (3.53 MB at the first release build,
  # 2026-09-18; 4 MiB until 2026-12-22, when the gallery reached 4.17 MB and the owner raised it).
  "$ROOT/scripts/size-gate.sh" Examples/Gallery 4718592
fi
# The progress page (decision 0016): counts, the full matrix, the todo list, at /progress/.
"$ROOT/scripts/build-wasm.sh" Examples/Progress ${1:+"$1"}
PROGRESS="$DIST/progress"
mkdir -p "$PROGRESS"
PBUNDLE="bundle-$(git -C "$ROOT" rev-parse --short HEAD)-$(date +%Y%m%d%H%M)"
cp -R "$ROOT/Examples/Progress/.build/wasm/plugins/PackageToJS/outputs/Package" "$PROGRESS/$PBUNDLE"
PWASM="$PROGRESS/$PBUNDLE/Progress.wasm"
PBYTES=$(stat -f%z "$PWASM" 2>/dev/null || stat -c%s "$PWASM")
sed -e "s|./.build/wasm/plugins/PackageToJS/outputs/Package/|./$PBUNDLE/|g" -e "s|data-wasm-bytes=\"\"|data-wasm-bytes=\"$PBYTES\"|" \
  -e "s|data-commit=\"\"|data-commit=\"$(git -C "$ROOT" rev-parse --short HEAD)\"|" \
  "$ROOT/Examples/Progress/index.html" > "$PROGRESS/index.html"
if [[ -z "${1:-}" ]]; then
  # 4 MiB brotli (3.5 MiB until 2026-12-25, when the page reached 3,685,457 bytes and the owner
  # raised it): decision 0006's base budget.
  "$ROOT/scripts/size-gate.sh" Examples/Progress 4194304
fi
# The Metal demo (decision 0032): MetalKit scenes and compute shaders through WebGPU, at /metal/, with
# a page that says so where the browser can't draw them. ci.yml draws it on every pull request; if
# it doesn't build here it is left out, as an app is, and the rest of the site still deploys.
METAL="$DIST/metal"
if "$ROOT/scripts/build-wasm.sh" Examples/MetalDemo ${1:+"$1"} && python3 -I "$ROOT/scripts/check-wasm-imports.py" "$ROOT/Examples/MetalDemo/.build/wasm/plugins/PackageToJS/outputs/Package/MetalDemo.wasm"; then
  mkdir -p "$METAL"
  MBUNDLE="bundle-$(git -C "$ROOT" rev-parse --short HEAD)-$(date +%Y%m%d%H%M)"
  cp -R "$ROOT/Examples/MetalDemo/.build/wasm/plugins/PackageToJS/outputs/Package" "$METAL/$MBUNDLE"
  MWASM="$METAL/$MBUNDLE/MetalDemo.wasm"
  MBYTES=$(stat -f%z "$MWASM" 2>/dev/null || stat -c%s "$MWASM")
  sed -e "s|./.build/wasm/plugins/PackageToJS/outputs/Package/|./$MBUNDLE/|g" -e "s|data-wasm-bytes=\"\"|data-wasm-bytes=\"$MBYTES\"|" \
    "$ROOT/Examples/MetalDemo/index.html" > "$METAL/index.html"
else
  echo "::warning::build-landing: MetalDemo did not build; /metal/ is left out"
fi
# The apps (decision 0021): the eight unmodified iOS apps, each a release build at /apps/<app>/,
# from Apps/index.html with the bundle path, name and wasm size filled in. The submodules must be
# checked out at their pins (scripts/check-apps.sh --verify). SwiftUI2048 needs the Objective-C
# runtime SDK (decision 0023), installed where this runs; it goes last because the Apps scratch
# path's bundle is the one last built (build-wasm.sh copies the other SDK's bundle into it).
"$ROOT/scripts/check-apps.sh" --verify
OBJC_SDK="swift-$(cat "$ROOT/.swift-version")-RELEASE_wasm-objc"
# shellcheck disable=SC1091
. "$ROOT/scripts/env.sh"
swift sdk list | grep -qx "$OBJC_SDK" || { echo "build-landing: the Objective-C runtime SDK $OBJC_SDK is not installed (decision 0023); SwiftUI2048 cannot be built"; exit 1; }
app_page() {   # app_page <dir> <Product> <name shown while loading>
  local APP="$DIST/apps/$1" ABUNDLE="bundle-$(git -C "$ROOT" rev-parse --short HEAD)-$(date +%Y%m%d%H%M)"
  mkdir -p "$APP"
  cp -R "$ROOT/Apps/.build/wasm/plugins/PackageToJS/outputs/Package" "$APP/$ABUNDLE"
  local AWASM="$APP/$ABUNDLE/$2.wasm" ABYTES
  # A page whose module browsers refuse is a broken app: leave it out, as a failed build is.
  if ! python3 -I "$ROOT/scripts/check-wasm-imports.py" "$AWASM"; then
    echo "::warning::build-landing: $2's module uses an import encoding browsers refuse; /apps/$1/ is left out"
    rm -rf "$APP"
    return
  fi
  ABYTES=$(stat -f%z "$AWASM" 2>/dev/null || stat -c%s "$AWASM")
  sed -e "s|./.build/wasm/plugins/PackageToJS/outputs/Package/|./$ABUNDLE/|g" -e "s|data-wasm-bytes=\"\"|data-wasm-bytes=\"$ABYTES\"|" \
    -e "s|data-wasm=\"\"|data-wasm=\"$2.wasm\"|" -e "s|data-app=\"\"|data-app=\"$3\"|" -e "s|<title>App — SwiftUIWeb</title>|<title>$3 — SwiftUIWeb</title>|" \
    "$ROOT/Apps/index.html" > "$APP/index.html"
}
# Every app of Apps/Package.swift that CI's browser job runs. A release build first; when that
# does not compile (SwiftUI-2048 and PomPadDo with the Objective-C runtime SDK, 2026-11-17:
# NSNumber's `description` is ambiguous with ObjectiveC's in release only) the debug build the
# browser job proves, with its DWARF stripped so the page downloads the code alone. An app whose
# build fails is reported and left out; the rest of the site still deploys.
app_build() {  # app_build <dir> <Product> <name shown while loading> [sdk]
  local SDK_ENV=()
  [[ -n "${4:-}" ]] && SDK_ENV=(SWIFTUIWEB_WASM_SDK="$4")
  if env ${SDK_ENV[@]+"${SDK_ENV[@]}"} "$ROOT/scripts/build-wasm.sh" Apps $BUILD_FLAG --product "$2"; then
    app_page "$1" "$2" "$3"
  elif [[ -z "$BUILD_FLAG" ]] && env ${SDK_ENV[@]+"${SDK_ENV[@]}"} "$ROOT/scripts/build-wasm.sh" Apps --debug --product "$2"; then
    local W="$ROOT/Apps/.build/wasm/plugins/PackageToJS/outputs/Package/$2.wasm"
    # Every feature but the compact import section: with it, wasm-opt writes the imports in an
    # encoding Chrome refuses by default ("Invalid import kind 127"; issue #238).
    if command -v wasm-opt >/dev/null; then
      wasm-opt --all-features --disable-compact-imports --strip-debug --strip-dwarf "$W" -o "$W.stripped" \
        && python3 -I "$ROOT/scripts/check-wasm-imports.py" "$W.stripped" && mv "$W.stripped" "$W" || rm -f "$W.stripped"
    fi
    app_page "$1" "$2" "$3"
    echo "build-landing: $2 is a debug build (its release build failed)"
  else
    echo "::warning::build-landing: $2 did not build; /apps/$1/ is left out"
  fi
}
BUILD_FLAG="${1:-}"
app_build scrumdinger Scrumdinger "Scrumdinger"
app_build ember Ember "Ember"
app_build charts ChartsExamples "Swift Charts Examples"
app_build buttoncraft Buttoncraft "Buttoncraft"
app_build simplescores SimpleScores "SimpleScores"
app_build simpletodo SimpleToDo "SimpleToDo"
app_build 2048 SwiftUI2048 "SwiftUI 2048" "$OBJC_SDK"
app_build pompaddo Pompaddo "PomPadDo" "$OBJC_SDK"
# Licences (decision 0021's apps are MIT and BSD-2-Clause, whose copyright lines, conditions and
# disclaimers go with every copy, builds included): each app's folder carries the licence texts
# of the upstream code it was built from, as LICENSES.txt (its page links it), and the site's
# root carries THIRD-PARTY-NOTICES.txt with every app's, JavaScriptKit's (its runtime script is
# in each bundle) and this repository's own LICENSE and NOTICE.
licence_text() {  # licence_text <title> <dir>: the licence files of dir, under a heading
  local found=0 file restore
  # One pattern per spelling, case-blind: the site is built on macOS, whose file system is.
  restore="$(shopt -p nocaseglob nullglob)"
  shopt -s nocaseglob nullglob
  local files=("$2"/LICEN[CS]E* "$2"/COPYING*)
  eval "$restore"
  for file in ${files[@]+"${files[@]}"}; do
    [[ -f "$file" ]] || continue
    printf '==== %s (%s) ====\n\n' "$1" "$(basename "$file")"
    cat "$file"
    printf '\n\n'
    found=1
  done
  [[ $found == 1 ]] || { echo "::warning::build-landing: no licence file in $2 ($1)" >&2; return 1; }
}
app_licences() {  # app_licences <dir> <title>:<upstream folder>...
  local APP="$DIST/apps/$1"; shift
  [[ -d "$APP" ]] || return 0
  : > "$APP/LICENSES.txt"
  local entry
  for entry in "$@"; do licence_text "${entry%%:*}" "$ROOT/Apps/upstream/${entry#*:}" >> "$APP/LICENSES.txt" || true; done
  cat "$APP/LICENSES.txt" >> "$DIST/THIRD-PARTY-NOTICES.txt"
}
{
  printf 'Third-party notices for this site\n\n'
  printf 'Each app under /apps/ is built from its upstream sources, unmodified (Apps/README.md); its\n'
  printf 'folder holds the same texts as LICENSES.txt.\n\n'
} > "$DIST/THIRD-PARTY-NOTICES.txt"
app_licences scrumdinger "Scrumdinger:Scrumdinger"
app_licences ember "Ember:ember-hackernews"
app_licences charts "Swift Charts Examples:Swift-Charts-Examples"
app_licences buttoncraft "buttoncraft:buttoncraft"
app_licences simplescores "simple-swiftui (SimpleScores):simple-swiftui"
app_licences simpletodo "simple-swiftui (SimpleToDo):simple-swiftui"
app_licences 2048 "SwiftUI-2048:SwiftUI-2048"
app_licences pompaddo "PomPadDo:pompaddo" "CloudStorage:CloudStorage" "SwiftDataTransferrable:swiftdata-transferrable"
JSK=""
for dir in "$ROOT/Apps/.build/checkouts/JavaScriptKit" "$ROOT/.build/checkouts/JavaScriptKit"; do [[ -d "$dir" ]] && { JSK="$dir"; break; }; done
if [[ -n "$JSK" ]]; then licence_text "JavaScriptKit" "$JSK" >> "$DIST/THIRD-PARTY-NOTICES.txt" || true
else echo "::warning::build-landing: JavaScriptKit's checkout not found for its licence"; fi
{ licence_text "SwiftUIWeb" "$ROOT" && printf '==== SwiftUIWeb (NOTICE) ====\n\n' && cat "$ROOT/NOTICE"; } >> "$DIST/THIRD-PARTY-NOTICES.txt" || true
touch "$DIST/.nojekyll"
# Nothing the site publishes is an Apple font (scripts/check-fonts.py).
python3 -I "$ROOT/scripts/check-fonts.py" "$DIST"
echo "Site: $DIST ($(du -sh "$DIST" | cut -f1); gallery $(du -sh "$GALLERY" | cut -f1); progress $(du -sh "$PROGRESS" | cut -f1); apps $(du -sh "$DIST/apps" | cut -f1)); serve with: python3 -m http.server --directory $DIST"
