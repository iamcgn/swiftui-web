# ProgressView

Apple docs: [ProgressView](https://developer.apple.com/documentation/swiftui/progressview),
[ProgressViewStyle](https://developer.apple.com/documentation/swiftui/progressviewstyle),
[controlSize](https://developer.apple.com/documentation/swiftui/view/controlsize(_:)).

## API surface

| API | Notes |
|---|---|
| `ProgressView()`, `ProgressView(_ title)`, `ProgressView(label:)` | implemented: the indeterminate spinner (linear style: an indeterminate bar) |
| `ProgressView(value:total:)`, `ProgressView(_ title, value:total:)`, `ProgressView(value:total:label:)`, `ProgressView(value:total:label:currentValueLabel:)`, `ProgressView(_ configuration:)` | implemented; `nil` values are indeterminate, values clamp to 0…1 |
| `ProgressViewStyle`, `ProgressViewStyleConfiguration` (`fractionCompleted`, `label`, `currentValueLabel`), `.automatic`, `.linear`, `.circular`, `progressViewStyle(_:)` | implemented |
| `ControlSize`, `controlSize(_:)`, `EnvironmentValues.controlSize` | implemented: spinners and rings follow it (16 small, 32 regular measured; mini 12, large 32 unverified); other controls ignore it |
| `tint(_:)` | implemented (2026-10-04): the iOS bar's fill; on macOS the bar and ring of an active window (`Runtime.windowIsActive`, unset by default: the measured looks, macOS 27's included, are grey) |
| `ProgressView(timerInterval:countsDown:)` (with `label`, `currentValueLabel`) | implemented: the bar follows the clock through the animation timeline (filling, or emptying when counting down); the default current value label is the time left as m:ss, refreshed four times a second |
| `ProgressView(_ progress: Progress)` | implemented: wasm's `Progress` is `_WebProgress` (unit counts, a fraction, a description; observable); Apple platforms' Foundation `Progress` is re-read every frame (no key-value observing) |
| The spinner's rotation, the indeterminate bar's motion | implemented, approximate: the darkest spoke steps clockwise one spoke every eighth of a second; the bar's segment crosses the track once every 1.5 s and wraps (frame subscriptions while indeterminate; the goldens' first frames stay) |
| Animated values | implemented: a fraction changed under `withAnimation` tweens in the bar and the ring (`presentedFraction`) |
| `gaugeStyle` | see Docs/elements/Gauge.md |

## Behaviour

The default style is linear for a determinate task and circular otherwise. `_LinearProgress`
stacks the label, a `_ProgressBar` row and the current value label (secondary colour) with no
spacing, leading-aligned; `_CircularProgress` stacks a `_ProgressRing` and the labels (secondary)
with the stack's default spacing. `ProgressBarNode` is as wide as proposed (100 unproposed,
unverified) and 20 tall, painting an 8 pt pill track at black 15/255 and a pill of the fraction's
width at black 85/255 (an indeterminate bar an 8 pt segment at the start). `ProgressRingNode` is
a square of the control size's diameter: a 5 pt ring at black 13/255 with the fraction's arc
from the top, clockwise, round-capped, at black 70/255; without a fraction, eight round 3 pt
spokes from radius 6.5 to 14 fading clockwise from the darkest one on the left (black 53/255 to
17/255; the spinner's animation phase is fixed, so its pixels are approximate).

## Measured (macOS 26.2, `progress/basic`, `progress/indeterminate`, 2026-09-04)

| Property | Value | Probe |
|---|---|---|
| Bar row | 20 tall, full width; the pill 8 tall centred, track black 15/255, fill black 85/255, rounded both ends | `bare` (280 × 20 in 280), pixels |
| Label above the bar, value label below | 16 + 20 = 36; 16 + 20 + 16 = 52, no spacing, leading | `labelled`, `valueLabel` |
| Frame | `frame(width: 120)` narrows the bar | `narrow` |
| `total` | 25 of 50 fills half | `total` |
| Ring | 32 × 32, 5 pt stroke, track black 13/255, fill black 70/255 clockwise from the top | `ring`, `ringFull`, pixels |
| Ring label | under the ring at the stack's default spacing: 32 + 4.74 + 16 = 52.74 | `ringLabelled` |
| Spinner | 32 × 32 regular, 16 × 16 `.small`; label under it like the ring's | `spinner`, `small`, `spinnerLabelled` |
| Indeterminate bar | the 20 pt row with an 8 pt segment at the start (the animation's first frame) | `bar` |
| `tint(.red)` | the inactive golden window keeps the grey fill | `tinted` |

## Verification (2026-09-04)

Tier A: both fixtures exact. Tier B and Tier C: see the roadmap row (`progress/indeterminate` is
approximate in both: the spinner's spokes and the bar segment animate). `ProgressViewTests` cover
the bar and ring commands, labels, `total`, the spinner and control sizes.

## iOS dark track (iOS 27.2, `ios/dark/form-controls`, 2026-12-26)

The bar's track in the dark appearance is (61, 61, 65) over a form's (28, 28, 30) card: the
system fill's dark value, (120, 120, 128) at 92/255 (`progressTrackColorDark`; the light one
is (120, 120, 125) at 51/255). The fill is the dark accent, (0, 145, 255); Apple's has a faint
vertical gradient from (0, 142, 249), ours is flat.

## macOS 27.0.1 details read from the goldens' pixels (2026-12-26)

Read from the committed `progress/basic` and `dark/controls` goldens (macOS 27.0.1):

- The bar's fill is an opaque (170, 170, 170) in the light appearance as in the dark one;
  ours was the ink at 85/255 over the track, 160 on white (`progressFillLight`).
- The track has a half-point line just inside its edge reading 32/255 where the track is
  15/255 (dark: white 29/255 on 20/255): the ink at 18/255, in dark 10/255, stroked over the
  track (`progressTrackEdgeAlpha`).
- The ring's arc is an opaque (185, 185, 185) in light; ours was the ink at 70/255 over the
  track, 176 (`progressRingFillLight`). The ring in dark is not measured.

Probe differences over 8/255: `bare` 18.8 to 0.2 %, `ring` 9.2 to 0.7 %, `ringFull` 19.2 to 0 %.

## iOS forms (iOS 27.2, `ios/progress/forms`, 2026-12-28)

Two captures, identical. 17 probes exact; pixels 9.60 % → 0.16 % (what is left is the spinner's
phase: Apple's spinner animates, and this capture caught it half a step from `ios/progress/basic`,
the left spoke at 119/255 instead of 108).

- Control sizes of the spinner: mini and small are 14 × 14 (2 pt spokes whose ink runs from 3 to
  7 pt out), regular 20 × 20, large and extra large 37 × 37. The large spinner is drawn in a 35 pt
  square at the top left of its frame: 5 pt spokes from 5 to 17.5 pt out. They had been 12, 16, 20
  and 20, the regular spokes scaled.
- The spokes are (60, 60, 66) at the spinner's alphas (they had been black at the same alphas, up
  to 31/255 darker). Under a tint they are the tint at 5/3 of those alphas: the left spoke is
  119/255 plain and 198/255 under `.tint(.red)`, the faintest 42 and 69. Light appearance only;
  the dark spinner keeps the ink.
- The linear style's current value label is the caption style in the secondary colour, 4 pt under
  the bar: a bar with only a value label is 25.5 tall (4 + 4 + 17.5), with both labels 54. It had
  been the body style (32.5 and 61).
- A total, a value past 1 and a value of 0 fill as expected; `controlSize` does not change the
  bar (4 pt at small and large); a tint fills the bar with the tint.

## macOS control sizes (macOS 27.0.1, `progress/sizes`, 2026-12-28)

Two captures, identical. 20 probes exact; pixels 6.97 % → 0.12 %.

| | mini | small | regular | large | extra large |
|---|---|---|---|---|---|
| Ring | 16 | 16 | 32 | 32 | 32 |
| Spinner | 10 | 16 | 32 | 32 | 32 |
| Bar's row / pill | 12 / 6 | 12 / 6 | 20 / 8 | 20 / 8 | 20 / 8 |

- The ring's stroke is 5 pt at every size: the 16 pt ring's hole is 6 across (ours had scaled the
  stroke to 2.5, and drew the mini ring 12 and the mini spinner 12).
- At mini and small the bar is a 6 pt pill in a 12 pt row (ours kept the regular 8 in 20).
- A small view's label is 11 pt (14 tall; "Loading" over a small bar is 26 tall, "Ring" under a
  small ring 23.5 wide), a large one's the regular 13 pt. Ours applies it when no font is set.
  The mini label is not measured and keeps the environment's font.

## macOS labels by size, sizes offered nothing, dark (macOS 27.0.1, 2026-12-28)

Three fixtures, two identical captures each.

- `progress/size-labels` (6 probes exact, 4.61 % → 0.18 %): a mini view's label is 9 pt (11 tall;
  "Loading" over a mini bar is 23 tall, "Ring" under a mini ring 20 wide), a large one's the
  regular 13 pt; a small bar's value label stays 13 pt (label 14 + row 12 + value 16 = 42).
- `progress/ideal-sizes` (5 probes exact, 0.02 %): under `fixedSize()` a bar is 0 wide (a
  labelled bar as wide as its label, 48.5), and a `List` 0 × 0. Ours had a 100 pt bar and a
  200 pt list. The list's answer is only changed when both axes are offered nothing, on macOS.
- Measured in the same session and **not applied**: a `Slider` under `fixedSize()` is 30 wide
  and a 13 pt `TextEditor` 0 × 12. Ours keeps 100 and 100 × 100, because our stacks share width
  from those values: applying Apple's moved `slider/basic`, `texteditor/sizing` and the two
  `disabled-inputs` fixtures. The linear gauge's width offered nothing is not measured (100).
- `dark/progress` (9 probes exact, 0.03 %): the ring, the small ring, the full ring, both
  spinners and the bars in the dark appearance; ours already matched.

## iOS dark (iOS 27.2, `ios/dark/progress`, 2026-12-28)

Four captures; three are identical and one caught the spinners at another moment of their fade
(the left spoke at 130/255 where the others have 119/255, as `ios/progress/basic` against
`ios/progress/forms`). The golden is one of the three.

- The spokes are (235, 235, 245), the dark secondary label's colour, at the light spinner's
  alphas (119, 75 and 42 of 255 in the capture). Ours drew them white. Over black the brightest
  spoke is (110, 110, 114) in Apple's and (120, 120, 125) in ours, which holds the 130/255
  moment; it was (130, 130, 130).
- A red tint is the dark system red (255, 66, 69) at 5/3 of the alphas, as in light; the track
  is (120, 120, 128) at 92/255; the bar's value label is the caption style in the secondary
  colour. Ours already had these.
- 10 probes exact. Tier C 0.12 % before and after: the colour change is under the comparison's
  32-level threshold.

## Not yet covered

The real motion of the spinner and the indeterminate bar (unmeasured: the goldens hold their
first frames), the active window's accent fill against an active window, key-value observing of
Foundation's `Progress`, `gauge`-like value labels, mini/large sizes. `ProgressAnimationTests`
cover the spinner phase, the travelling segment, animated values, timer intervals, `Progress`
objects and tint.
