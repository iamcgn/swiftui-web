# 0006. wasm size budget: never link `Foundation` on wasm; own CG geometry types

Date: 2026-09-01
Status: accepted

## Evidence
Spike 0.7 (`Spikes/CanvasSpike`, release, `-Osize`, wasm-opt via PackageToJS), 2026-09-01:

| Variant | raw wasm | brotli -q 11 |
|---|---|---|
| `import Foundation` (String(format:)) | 46.06 MB | 12.07 MB |
| `import FoundationEssentials` (UUID, Date) | 3.87 MB | 1.03 MB |
| no Foundation | 3.85 MB | 1.02 MB |

The Foundation build's data section alone is 35.7 MB: `lib_FoundationICU.a` (41.7 MB in the SDK)
is pulled in by `Foundation`'s re-export of `FoundationInternationalization`. Debug builds are
~60 MB regardless. On wasm, `CGFloat`/`CGRect` are declared in `Foundation` (swift-corelibs),
not in `FoundationEssentials`, so getting them from Foundation costs the full 12 MB.

## Decision
- `SwiftUIWebCore` never imports `Foundation`; it imports `FoundationEssentials` where available
  (`#if canImport(FoundationEssentials)`), else `Foundation` (Apple platforms, where it is free).
- On platforms without `CoreGraphics`, `SwiftUIWebCore` declares its own `CGFloat`, `CGPoint`,
  `CGSize`, `CGRect`, `CGVector`, `CGAffineTransform` with Apple's API surface (Tokamak did the
  same, Apache-2.0; ours will be written fresh from the documented API).
- The thin `SwiftUI` module re-exports `CoreGraphics` + `Foundation` on Apple platforms and
  `FoundationEssentials` on wasm/Linux. Apps that `import Foundation` themselves on wasm pay the
  ICU cost knowingly; a doc page explains it.
- Budget: the Phase 1 Counter release bundle must stay under **3 MB brotli**; CI reports size and
  fails on regressions above the budget.

## Phase 1 result (2026-09-02)
`Examples/Counter` release (`-Osize`, wasm-opt via PackageToJS): 4.29 MB raw, **1.15 MB brotli**,
within the 3 MB budget. `scripts/size-gate.sh` enforces it; the thin module re-exports
`FoundationEssentials` on wasm so no app links `Foundation` by accident.

## Size trials (2026-09-05, Landing 10.8 MB raw, 3.9 MB gzip as GitHub Pages serves it; 2.6 MB brotli)
- The library dominates: `Examples/Counter` release is 10.3 MB raw too (it was 4.3 MB at Phase 1);
  code 7.7 MB, data 2.3 MB (Swift metadata; symbol glyph paths and other strings are ~350 KB).
- `wasm-opt -Oz --strip-*` on the `-Os` output: −1.7 % raw, −0.5 % gzip. Not worth a build change.
- LTO (`-lto=llvm-full -internalize-at-link`): cannot link. `-Xswiftc` flags also reach the
  host-side macro tools (Apple `ld` fails on bitcode); a `--toolset` keeps them to the target but
  SwiftPM then names objects `.o` and the link finds none; `--experimental-lto-mode full` gets
  to the link, where wasm-ld rejects `_swift_js_exception` (a function in `_CJavaScriptKit.c`, a
  global in JavaScriptKit's Swift after LTO). Needs a JavaScriptKit fix first.
- `-Xlinker --strip-all` also reaches Apple's `ld` for the macro tools and fails the build;
  the custom sections it would drop are 79 KB.
- GitHub Pages serves gzip only (`content-encoding: gzip`, no brotli): hosting the bundle where
  brotli is served (Cloudflare Pages, Netlify) would cut the transfer by a third with no build
  change. The page shows a loading screen with download progress meanwhile
  (`Examples/Landing/index.html`; `swiftuiwebready` from the host takes it down).

## 2026-09-18: the FoundationEssentials share
The Phase 8 size work (`uk-size`) found that any FoundationEssentials value type but `Date`
links the whole library (6.3 MB raw) and the Regex engine with it. Decision 0017 adds the
`WebFoundation` module whose stand-ins shadow those types on wasm; Counter fell from 3.05 MB to
about 2.1 MB brotli. `scripts/wasm-size-map.py` reads a linker map.

## 2026-11-01: public symbols internalized at link
PR 19 left Counter 366 bytes under the budget. `Tools/Size/map-diff.py` and the Size compare
workflow (`.github/workflows/size-compare.yml`) diff two link maps symbol by symbol; they showed
that the linker kept public declarations nothing called (`NSString.draw(at:withAttributes:)`,
`UIFontDescriptor.withDesign(_:)`) though the bundle exports only 16 symbols: without
`-internalize-at-link` the compiler marks every public declaration as used. `scripts/build-wasm.sh`
now passes `-Xfrontend -internalize-at-link` to release builds, so `--gc-sections` drops public
code the app doesn't reach. Counter 3,145,362 → 3,050,901 bytes brotli, the counter smoke test
unchanged. Adding `-conditional-runtime-records` as well saved nothing (3,052,530). Unused public
API in the libraries now costs an app nothing; types still cost their metadata, and class
methods stay reachable through their vtables.

## 2026-11-10: the Regex engine, linked by `String.contains(String)`
Counter carried `libswift_StringProcessing` and `libswift_RegexParser` (1.36 MB of code, 166 KB
of data) though nothing in it uses a regex. wasm-ld extracts an archive member when any object
names one of its symbols, before `--gc-sections` runs, and `_StringProcessing` is one member; so a
single reference, even from code the app never reaches, links both libraries. The references were
`StringProtocol.contains(_:)` with a string argument, in `UTType.isText` (inlined into several
files) and in the canvas host's `?perf` check; both now scan UTF-8 bytes. Counter went from
12,226,457 to 11,437,784 bytes raw and 3,142,032 to 2,953,625 brotli. In library code, keep
string-argument `contains`, `firstRange(of:)`, `ranges(of:)`, `replacing(_:with:)`,
`split(separator:)` with a string, `trimmingPrefix` and `Regex` out of anything Counter links
(Character arguments are the standard library's). The Size compare workflow's `--why-extract`
step names the object that brings an archive in.

## 2026-11-10: a framework's host hook in a module of its own
The canvas installs each framework's browser hook at launch, so whatever module declares the hook
is linked into every app. A module is one object in a release build, and its class metadata and
vtables are kept, so naming one static of CoreLocation linked all of it: 51 KB of code and 19 KB
of data in Counter, +14,906 bytes brotli. The hook now lives in `CoreLocationHost`, which depends
on nothing and declares only the hook's closures and value types; CoreLocation re-exports it.
Counter's cost for geolocation is the host's own code: +11,499 bytes raw, +3,032 brotli
(2,958,465 to 2,961,497 against main 8e0457a). A new hook follows the same split.

## 2026-11-15: Decimal named in WebFoundation's object
A first version of decision 0017's name-by-name re-export declared `Decimal /` in WebFoundation
as an ordinary function. Every app links WebFoundation's object, and that one function naming
`Decimal` linked FoundationEssentials' Decimal and much of the library with it: Counter
3,059,074 to 4,008,346 bytes brotli, Gallery 3,850,891 to 4,806,298. The operator is now
`@_alwaysEmitIntoClient`, calling FoundationEssentials' `/` through the WebDecimalDivision
module, so it is compiled into the app that divides and costs Counter nothing. A WebFoundation
declaration that has to name `Decimal` (or another FoundationEssentials value type but `Date`)
does the same, or lives in a module only the apps that use it link (WebDecimalFormats).

## 2026-11-15: every framework hook in a module of its own
The 2026-11-10 split covered CoreLocation only. The canvas still depended on AVFAudio, Speech,
UserNotifications and SwiftData to install their hooks, so every app linked all four: in Counter
at 2791056, 193 KB of code and data before wasm-opt (SwiftData 101 KB, AVFAudio 40 KB,
UserNotifications 28 KB, Speech 24 KB), about 1.2% of the link. Their hooks now live in
AVFAudioHost, SpeechRecognitionHost, UserNotificationsHost and SwiftDataHost, each declaring
only the closures the host sets and the types those closures name (`UNAuthorizationStatus`
moved with its hook); the frameworks re-export them, and the state a framework keeps beside
its hook (`recordPermission`, `authorization`) is a static it adds in an extension. The canvas
depends on the host modules only. Counter 3,060,385 to 3,023,035 bytes brotli, Gallery 3,851,676
to 3,827,025, Progress 3,172,762 to 3,149,771 (CI at fcda409 against 2791056).

## Open items
- Whether a user's explicit `import Foundation` next to `import SwiftUI` makes `CGRect` ambiguous
  on wasm (two modules declaring it). Test in Phase 1 step 1; if it does, evaluate a
  `SwiftUIWebCoreGraphics` module users can exclude, or upstream a split of the geometry types
  into FoundationEssentials.
- CanvasKit sizing (spike 0.13) not measured yet; the unpkg HEAD request did not return a
  content-length. Known from its docs to be ~7 MB uncompressed; measure before offering it.

## Reproducible size (2026-10-31)
The same Counter source compressed to anywhere from 3,144,806 to 3,146,569 bytes brotli across CI
runs, either side of the budget, with the raw size fixed at 12,278,323. `Tools/Size/section-diff.py`
found the only difference between two clean builds was 541 bytes of the data section, and
`Tools/Size/data-symbols.py` (with a wasm-ld map) placed all of them in `.swift_modhash`: the
16-byte hash of its LLVM module that swiftc writes into every object so an incremental build can
skip unchanged codegen. Mach-O and ELF never load that section; wasm-ld links it as data, so each
bundle shipped about 7 KB of hashes that brotli cannot compress, and some of them changed from one
clean build to the next.

`scripts/build-wasm.sh` now passes `-Xfrontend -disable-incremental-llvm-codegen`, so no object
carries one. Two clean builds (the `Size reproducibility` workflow) are now byte-identical, and
Counter is 12,271,427 raw, **3,138,675 brotli** (7,053 bytes under the budget, which is unchanged).

## 2026-11-24: the budget is 4 MiB
Corey raised Counter's budget from 3,145,728 to 4,194,304 bytes brotli when WebGL became the
painter for all drawing (decision 0026): Counter was about 13 KB under 3 MiB and the WebGL
painter alone is about 21 KB. The gate (`scripts/size-gate.sh`) and the rest of this decision
stay as they are; UIKitCounter and UIKitSettings share the default.

**2026-12-27: budgets reported, not enforced, until parity.** The owner asked to "remove the size
limit for now and come back to it once we have parity", after the gallery reached 4,836,591 bytes
brotli against its 4.5 MiB budget. `scripts/size-gate.sh` still prints every size and warns when a
bundle is over its budget, but the step passes; `SIZE_GATE_ENFORCE=1` turns the failure back on.
The budgets to restore at parity: Counter, UIKitCounter and UIKitSettings 4 MiB, the gallery
4.5 MiB, the progress page 4 MiB.
