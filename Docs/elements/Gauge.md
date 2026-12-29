# Gauge

Apple docs: [Gauge](https://developer.apple.com/documentation/swiftui/gauge),
[GaugeStyle](https://developer.apple.com/documentation/swiftui/gaugestyle),
[GaugeStyleConfiguration](https://developer.apple.com/documentation/swiftui/gaugestyleconfiguration),
[gaugeStyle(_:)](https://developer.apple.com/documentation/swiftui/view/gaugestyle(_:)).

## API surface

| API | Notes |
|---|---|
| `Gauge(value:in:label:)`, `Gauge(value:in:label:currentValueLabel:)`, `Gauge(value:in:label:currentValueLabel:minimumValueLabel:maximumValueLabel:)` | implemented; the value is normalised into the bounds and clamped |
| `Gauge(value:in:label:currentValueLabel:markedValueLabels:)`, the six-label form | accepted; marked value labels are not drawn (macOS draws none either) |
| `GaugeStyle`, `GaugeStyleConfiguration` (`value`, `label`, `currentValueLabel`, `minimumValueLabel`, `maximumValueLabel`), `gaugeStyle(_:)` | implemented; custom styles receive the configuration |
| `.automatic` (= `.linearCapacity` on macOS), `.linearCapacity`, `.accessoryLinear`, `.accessoryLinearCapacity`, `.accessoryCircular`, `.accessoryCircularCapacity` | implemented |
| `tint(_:)` | the linear capacity bar's fill (green by default); the accessory styles are monochrome as on macOS |
| `labelsHidden()` | no effect (macOS keeps the gauge's label) |
| Animated value changes | implemented (2026-10-04): a value changed under `withAnimation` tweens the bar's fill and the ring's marker (`presentedFraction`) |
| The accessory styles' tinted variants (watchOS), `GaugeStyleConfiguration.MarkedValueLabel` | missing (marked value labels are accepted and not drawn, as on macOS) |

## Behaviour

Every style is a composite of the existing stacks and two leaves (`GaugeBarNode`,
`GaugeRingNode`). Linear capacity: a `VStack` at the default spacing of the label, the bar row
and the current value label (all centred); the row is an `HStack(spacing: 8)` of the minimum
label, the 16 pt bar and the maximum label. Accessory linear capacity: the bounds labels flank a
leading-aligned column of the label, the 8 pt capsule and the 12 pt secondary value, 6 pt apart.
Accessory linear: `_AccessoryLinearLayout`, a `Layout` that is as tall as the 8 pt track whatever
its labels, places the minimum (or current) value label before the track and the maximum after
it 8 pt apart in the 17 pt semibold font, centred on the track. Accessory circular: a `ZStack` of
the 58 pt ring, the 24 pt medium current value label lifted 1 pt, and, for the open style, the
11 pt label (or the bounds labels, the minimum starting and the maximum ending at the arc's
ends) offset 26/√2 under the centre.

## Measured (macOS 26.2, `gauge/basic`, `gauge/accessory`, 2026-09-04)

| Property | Value | Probe |
|---|---|---|
| Linear capacity | 280 × 40.1509: a 13 pt label (16) 8.1509 over a 16 pt bar; a current value label adds 4.7422 + 16 (60.8931); everything centred | `bare`, `value`, `total`, `capacity`, `hidden` |
| Bar | corner radius 1.5 (the corner ramp at 2×), track black 18/255 (237), the fill the tint (green 52/199/89 by default, red 255/56/60 for `tint(.red)`) as a rounded rect of the fraction's width (112 for 0.4 × 280); a `frame(width: 120)` narrows it | `narrow`, `tinted`, pixels |
| Bounds labels | "0" (8.5) and "100" (22.5) in 13 pt 8 pt from the bar (36.5…269.5) on its row; the labels above and below stay centred on the whole width | `bounds` |
| Accessory circular | 58 × 58: a 6 pt ring at radius 26 in the primary black (216/255); the open arc spans 270° centred on the bottom with round caps, 242° (14° less at each end) when bounds labels are shown; the marker at the fraction along the arc is a 2.5 pt dot in a ≈ 4.5 pt white halo | `circular`, `circularBare`, `circularBounds`, pixels |
| Accessory circular capacity | a full ring at black 76/255 (179) under the primary arc from the top, clockwise, round caps; no label under it | `circularCapacity`, pixels |
| Ring labels | the current value in 24 pt medium (pixel-identical against candidates) centred, 1 pt above the centre; the label in 11 pt with its line 18.4 under the centre; bounds labels in 11 pt from x = centre − 18.4 to centre + 18.4 | pixels |
| Accessory linear | 280 × 8: a capsule track in the primary black; the knob a 4 pt-radius dot in an 8 pt white halo at 4 + fraction × (track − 8); the minimum (or current) value label before and the maximum after the track in 17 pt semibold, 8 pt apart, centred on the track and overflowing the 8 pt row (the current value is not shown when bounds labels are) | `linear`, `linearBounds`, `linearBare`, pixels |
| Accessory linear capacity | 280 × 52: the 13 pt label, a 6 pt gap, the 8 pt capsule (track black 15/255, fill black 85/255 of the fraction's width), a 6 pt gap, the 12 pt secondary value; leading-aligned, the 13 pt bounds labels 8 pt beside the column, vertically centred on it | `linearCapacity`, `linearCapacityBounds`, pixels |

## Verification (2026-09-04)

Tier A: both fixtures exact (every gauge's frame, the 8 pt accessory linear rows included).
Tier B, frames exact in Chromium, WebKit and Firefox; pixels `gauge/basic` ≤ 0.32 % and
`gauge/accessory` ≤ 1.12 % (Chromium 1.12, WebKit 0.92, Firefox 1.07: the browsers' fallback
digits in the 17 pt labels, half-pixel edges of the ring, the marker halo). Tier C: 0.14 % and
0.92 %. `GaugeTests` cover the linear capacity layout and fills, the tint and normalisation, the
accessory row (labels centred on the 8 pt track, the knob), the capsule capacity column, the
rings' arcs, trim and marker, and a custom style.

## iOS (iOS 27.2, `ios/gauge/basic` and `ios/gauge/accessory`, 2026-12-26)

Two captures each, identical. The styles are built as on macOS; what differs:

| Property | Value | Probe |
|---|---|---|
| Linear capacity | the body label (24.5) 14.81 over a 16 pt bar, a current value label 8.43 under it: a view's distances from a text, with bounds labels in the row as without | `bare` 55.31, `value` 88.24, `bounds` 96.74 |
| Bar | a capsule; the track (115, 115, 123) at 31/255, the fill the accent (0, 136, 255) or the tint, a capsule of the fraction's width | `bare`, `tinted` |
| Bounds labels | body, 8 from the bar, centred on it | `min`, `max` |
| `labelsHidden()` | no effect, as on macOS | `hidden` |
| Accessory linear capacity | the progress bar: the body label, a 4 pt capsule 4 under it (accent on (120, 120, 125) at 51/255), a caption value in the secondary colour 4 under that; 54 tall | `linearCapacity`, `capacityLabel`, `capacityValue` |
| Accessory linear | an 8 pt track and knob in the label colour at full strength (macOS: 216/255); the labels 17 pt semibold rounded (17 pt bold has the same frames; the rounded glyphs are the closer picture, and a browser without the rounded font sets "100" a point narrower), 8 from the track and centred on it; the knob's centre runs from 4 inside one end to 4 inside the other | `linear`, `linearValue`, `linearMin`, `linearMax` |
| Rings | 58 pt, radius 26, 6 pt stroke in the label colour at full strength; a capacity ring's track is 89/255 of it | `circular`, `circularCapacity` |
| A ring's texts | iOS 27.2, re-measured 2026-12-26 on `ios/gauge/accessory`: an open ring's value 0.75 above the ring's centre (ink 34.5 … 52 of the 58 pt frame; the capacity ring's value is on the centre, 35 … 53); the end labels' centres 18.8 under it (ink 59 … 67; 20.3 before), the minimum starting and the maximum ending 17.98 from it. `ios/gauge/accessory` 1.06 % to 0.91 %. Open: Apple's open-ring value ink is 17.5 tall where ours is 18 | first capture's `circularValue`, `circularMin`, `circularMax`, `circularLabel` |

Not matched: the texts inside a ring. Apple reported them 30.5 × 31 ("40"), 7.5 × 16 ("0"),
20 × 16 ("100") and 8.5 × 16 ("D"): frames taller than any font of those widths, which reads as
26 pt and 13 pt text scaled down to fit. Ours are 24 pt medium and 11 pt medium, the same
widths in frames of those heights, and the fixture carries no probes on them. The knob and
marker halos are painted white rather than cut out of the track, and the dark appearance is
not measured.

Dark (`ios/dark/form-controls`, 2026-12-26): the capacity bar's track is (50, 50, 54) over a
form's (28, 28, 30) card (ours white at 26/255, (51, 51, 53)); the accessory capacity bar's
track is the progress bar's dark one, (120, 120, 128) at 92/255. The accessory rings and the
knob track are not measured in dark.

## Not yet covered

Marked value labels, the watchOS tinted accessory looks, the exact marker halo radius and the
sub-pixel snapping of the ring labels.

2026-12-26 (`button/disabled-more` `gauge`; macOS 27.0.1): an accessory linear capacity gauge with
a label and no current value label is 36 tall on macOS, the gap for the value row kept under the
bar (`gaugeAccessoryCapacityKeepsValueGap`); on iOS it is not kept (`ios/controls/disabled-more`).

## The accessory capacity bar in dark (macOS 27.0.1, `dark/disabled-more`, 2026-12-27)

The filled part is the progress bar's opaque (170, 170, 170) in dark as in light, on the
progress bar's track (white at 20/255). Ours drew the ink at 85/255, which reads 170 over
white and 85 over the dark window. `dark/disabled-more` 1.03 % → 0.21 %.

## Ring values and the accessory texts (macOS 27.0.1 and iOS 27.2, `gauge/ring-values`, `gauge/accessory`, 2026-12-28)

Two identical captures of `gauge/ring-values` on macOS and of the same view on iOS. Read from the goldens at 2× and from a scratch capture
that set the same strings beside the rings in boxes of 39 to 44 pt with `minimumScaleFactor`.

| What | Apple | Ours before |
|---|---|---|
| A ring's value that is too wide (both ring styles, both systems) | one line shrunk to fit: "100" a little under 24 pt (ink 38.5 wide), "1000" 13 tall, "88888" 9, nine digits 4.5; the ink is that of the same text fitted to a box between 40 and 41 wide | 24 pt whatever the length, over the ring |
| The macOS capacity ring's value | 25 pt medium ("40": ink 29.5 × 19, the open ring's 28 × 18), its ink centred 0.5 under the ring's centre (the open ring's 0.5 above) | 24 pt, 0.5 above |
| The iOS capacity ring's value | 24 pt like the open ring's | the same |
| A ring's stroke (both systems, both styles) | 5.5 wide, from 23.5 to 29 off the centre (6 to 11.5 of the 58 pt frame on every side) | 6 wide, from 23 |
| The macOS ring's label and end labels | heavier than 11 pt regular, as iOS's medium ("A" has 21 % more ink, "D" 12 %) | regular; left open: `dark/chrome`'s label needs its medium metrics recorded first (measured with medium: `gauge/ring-values` 1.93 % to 1.88 %) |
| macOS accessory linear labels | the rounded design as on iOS ("100": ink 29 × 12.5; the default design's is 28 × 13) | the default design |
| The macOS accessory capacity bar's value | 11 pt (digits 8 tall, "40" 12.5 wide) on a baseline 18 under the bar, the gauge still 52 tall | 12 pt (8.5 tall, 13 wide), baseline 19 under the bar |

So the value is a 24 pt (25 pt) text on one line with a minimum scale factor, in a 40.5 pt
frame: Apple's "1000", "88888" and nine digits have exactly the ink of that text in a 40.5 pt
box (673, 527, 222 summed levels; a 40 pt box gives 654, 498, 222 and a 41 pt one 702, 544,
240), "100" lies between the 40.5 and 41 pt results (906 against 887 and 941). The result did
not depend on the factor from 0.01 to 0.25; 0.3 was too large for nine digits. No smallest size was reached with nine digits (a quarter of the font's size); ours
allows down to a tenth, which is not measured. The 11 pt value sits at the top of a 15 pt
frame; whether Apple's frame is that or the spacing differs by a point is not known, the
pixels and the 52 pt height are the same.

Tier C: `gauge/accessory` 0.92 % to 0.26 %, `ios/gauge/accessory` 0.45 % to 0.20 %,
`ios/dark/gauge-accessory` 0.46 % to 0.21 %; the new `gauge/ring-values` 1.93 %
(3.51 % before the stroke's width). The same view on iOS measures 1.98 % here and 3.10 % in
Chromium, over the browser tier's 3 %, so its golden is not in the repository yet: it comes
with the fitted text's rule. What is left there is the fitted text: our search for the scale takes five halvings between the factor and 1 and
lands up to 3 % under Apple's size ("100" 867 to 895 summed levels of ink against 906), where
Apple's result did not change with the factor. The rule for a fitted text (the largest
quarter-point size that fits by its unrounded width, and a shrunk text style's own line) is
measured and lands separately in the text layouter; these two fixtures are to be measured again
once it is on main. `dark/chrome`, `dark/disabled-more`,
`button/disabled-more` unchanged; frames exact.

