# 0028 — The goldens move to iOS 27.2 and macOS 27.0.1, family by family

Date: 2026-12-24
Status: accepted (the user's decision of 2026-12-24)

## Context

The goldens are what Apple's SwiftUI drew, and the tests hold the runtime to them. Most were
captured on macOS 26.2 and on the iOS 26.0 simulator. The Mac that captures them is now on
macOS 27.0.1 with Xcode 27, and the harness built with Xcode 27's SDK no longer loads on the
iOS 26.0 runtime (scripts/gen-goldens-sim.sh), so an iOS 26.0 golden cannot be recaptured as it
was. New fixtures have been landing on whatever was at hand: on 2026-12-24 the tree held 214
goldens from macOS 26.2, 35 from 26.6.2, 89 from 27.0.1, 217 from iOS 26.0 and 32 from iOS 27.0.
Parity rows were being held because closing them meant measuring against an OS the family's
other goldens did not come from (the iOS search band, the segmented picker's padding, slider
and date picker sizes, the checked checkbox in an inactive window, `Text` under small control
sizes).

## Decision

- The baselines are **iOS 27.2** (simulator runtime 24B8117, iPhone SE 3rd generation) and
  **macOS 27.0.1**. Every golden moves there.
- They move **family by family** (a family is a top-level folder of `Fixtures/Goldens`, or
  `ios/<name>`): one PR recaptures a family (or a few related ones), changes the runtime so the
  tests pass against the new goldens **without loosening bounds**, and updates the family's
  notes in `Docs/support.json`. A difference that cannot be closed in that PR keeps the
  tightest bound that passes and is named in the PR and in the row's note.
- **Each golden says which OS it came from.** `meta.json` gains `"os"` (`"iOS 27.2"`,
  `"macOS 27.0.1"`) and `"osBuild"`; the `"macOS"` key (the bare version, on either platform)
  and `"host"` stay, and tell the OS of goldens captured before this decision.
  `scripts/golden-baselines.py` prints the families and the OS of their goldens.
- **A family on the new baseline and one on the old can coexist.** The runtime ships one model
  per platform (`PlatformProfile.macOS`, `.iOS`), and it follows the families that have moved.
  A fixture whose golden is still from the previous baseline is run against
  `PlatformProfile.macOS26` / `.iOS26`, whose metric tables put back what a moved family changed
  (`PlatformMetricsPrevious.swift`: a family's PR that changes a metric sets its old value
  there, naming a fixture that still needs it). `FixtureRunner` picks the profile from
  `GoldenBaselines.previous`, a list generated from the goldens' `meta.json`
  (`scripts/golden-baselines.py --write`; `GoldenBaselineTests` fails when a golden from the
  previous baseline is not listed, and `--check` when the list differs at all). All
  three tiers run fixtures through `FixtureRunner`, so they agree.
- `scripts/gen-goldens-sim.sh` captures on iOS 27.2 by default (`IOS_RUNTIME` still selects
  another runtime). `scripts/gen-goldens.sh` captures on the Mac it runs on; the Mac is on
  27.0.1.
- "Previous" means an OS major version below 27. The goldens already from iOS 27.0 and
  macOS 27.0.1 run against the shipped model, as they did; the iOS 27.0 ones are recaptured on
  27.2 with their family.

## Consequences

- While the move is under way the runtime's shipped look is a mix: a moved family draws as
  iOS 27.2 / macOS 27.0.1 does, an unmoved one as 26 did. A metric shared by a moved and an
  unmoved family ships at its 27 value; the unmoved family's fixtures see the 26 one.
- A difference that is not a metric (a branch in a node) needs a metric to switch on, added by
  the family that finds it. `PlatformProfile.isPreviousBaseline` is there for tests, not for
  nodes.
- `Fixtures/Goldens/text-metrics.json` and `ios/text-metrics.json` are single tables shared by
  every family. A string measured on 27 replaces its 26 measurement for every fixture that
  asks for it, so a family's PR regenerates only the requests it needs and checks the unmoved
  fixtures still pass; the text families (the other agent's) settle the tables.
- `uikit/` goldens are outside `GoldenBaselines` (UIKitWeb's fixtures do not use
  `FixtureRunner`); they move when their families do.
- When no golden is left on the previous baseline, `PlatformMetricsPrevious.swift`,
  `GoldenBaselines.swift` and the profile switch in `FixtureRunner` are deleted, and this
  record gets its closing note.

## Addendum (2026-12-24): iOS captures are 8-bit sRGB

Left to its default, `UIGraphicsImageRenderer` on the Xcode 27 simulators (iOS 27.0 and 27.2)
renders 16-bit Display P3, and `pngData()` then writes the premultiplied channel values as if
they were straight alpha: every translucent pixel is darkened by its own alpha. Measured on
`ios/dark/system-colors`: `.secondary` came out (141, 141, 146, 153) where iOS 26.0's 8-bit
capture and the 8-bit capture on 27.2 both give (235, 235, 245, 153); across the 27.2 captures
of 43 iOS fixtures with translucent pixels, none had a channel above its alpha. Opaque window
captures are unaffected, and light fixtures hide it under Tier C's per-channel threshold
(translucent black is unchanged by premultiplying); dark ones do not.

Both simulator harnesses (`GoldenGenIOS`, `UIKitGoldenGen`) now set
`format.preferredRange = .standard`, which gives 8-bit sRGB PNGs with straight alpha, as the
iOS 26.0 goldens are. The goldens captured in 16-bit before this (the iOS navigation, list,
sheet, alert, dialog, search, text, label, button and other fixtures captured on the 27.0 and
27.2 simulators, and 15 `uikit/` ones) have all been recaptured with the fixed harness, each
with frames unchanged; `GoldenBaselineTests.everyGoldenImageIs8BitSRGB` fails on a golden PNG
that is 16-bit or carries a profile.
