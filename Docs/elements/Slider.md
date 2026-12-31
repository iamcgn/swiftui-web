# Slider

Apple docs: [Slider](https://developer.apple.com/documentation/swiftui/slider).

## API surface

| API | Notes |
|---|---|
| `Slider(value:in:onEditingChanged:)`, `Slider(value:in:step:onEditingChanged:)` | implemented (`V: BinaryFloatingPoint`) |
| `Slider(value:in:label:…)`, `Slider(value:in:step:label:…)` | implemented; on macOS the label is shown before the track |
| `Slider(value:in:label:minimumValueLabel:maximumValueLabel:…)` and the stepped form | implemented |
| `onEditingChanged` | implemented: `true` when a press starts, `false` when it ends |
| `labelsHidden()`, `disabled(_:)` | implemented |
| Knob shadow | implemented (2026-10-11): a blurred shadow, black 25/255, radius 2, 1 pt down (measured below) |
| `sliderStyle`, tick labels, vertical sliders | not SwiftUI API: SwiftUI has no `sliderStyle`, tick labels or vertical sliders on any platform (those are `NSSlider`/`UISlider` features); nothing to implement |
| Keyboard control | missing |

## Behaviour

`Slider` is a composite: its body reads the value (so observation tracks it) and lays the label
(`_ControlLabel`, body font), the footnote value labels and the `_SliderTrack` primitive out in an
`HStack` with 8 pt spacing; each child is `_pixelAligned`, which snaps its origin to the 2 ×
pixel grid (halves up) as the AppKit-backed control rows do. `SliderTrackNode` is a flexible
16 pt leaf: it paints the track, the filled part up to the knob, the ticks and the knob from the
live binding value, and on `pressBegan(at:)`/`pressMoved(to:)` (new on `_Interactive`, forwarded
by `Runtime.pointerDown/pointerMoved`) sets the value for the pointer's x, snapped to the step.
Inside a scroll view a touch that sets off sideways, or rests on the track first, stays with the
slider instead of becoming a pan (`dragAxes`, see ScrollView.md, 2026-09-05).

## Measured (macOS 26.2, `slider/basic`, `slider/steps`, 2026-09-02)

| Property | Value | Probe |
|---|---|---|
| Row | 16 pt tall, flexible width (fills 320, a `frame(width: 120)`, the rest of an `HStack`); 18.5 tall with a body label | `half`, `narrow`, `rowSlider`, `labelled` |
| Track | 6 pt tall on macOS 27.0.1 (pixels 65 … 77 of `half` at 2x, re-read 2026-12-26; 5 pt on 26.2), centred (y + 5), round ends, full width; black 25/255, the part before the knob 58/255 (disabled 42/255) | pixels rows 33…38 of `half` |
| Knob | a 22 × 16 white pill whose centre travels from 11 to width − 11 (148…172 at 0.5 of 320, 0…22 at 0, 298…320 at 1), with a blurred shadow (below) | pixels of `half`, `zero`, `full`, `slider/steps` |
| Ticks | 2 pt dots at y + 14, one per step from the first to the last knob position (21 for 0…100 by 5, 14.9 apart) | pixels of `stepped` |
| Label | body font, 8 pt before the track ("Volume" 45: the track starts at 53) | `labelled`, `minMax` |
| Value labels | footnote font (10 pt, 15 line) in the secondary colour, 8 pt from the track on each side; "Min" 17.5 × 15 at (53, 172) in a row at 170: 1.75 down, pixel-aligned to 2 | `min`, `max` |
| Pixel alignment | children of the row snap to the 2 × grid: the 16 pt track in an 18.5 row sits at +1.5 (not 1.25), the labels at +2 | pixels of `labelled`, `minMax`; `min` |
| Value changes | the knob follows the model; the echo text re-lays out the row | `slider/steps` steps |

## Verification (2026-09-02)

Tier A: 2 fixtures exact (`slider/steps` steps included). Tier B, frames exact in all three
browsers: Chromium ≤ 1.36 % pixels, WebKit ≤ 1.25 %, Firefox ≤ 1.38 % (`slider/basic`, the
knob shadow approximation). wasm js tests pass.

## Knob shadow (macOS 27, 2026-10-11, Phase 9 item 17)

The knob's shadow was a 1 pt ring; Apple's is a blur. Scanning an `NSHostingView` of a
`Slider(value: .constant(0.5))` over white (`cacheDisplay`, alpha printed) gives this darkening
profile below and above the knob, in 255ths per pixel at 2 ×:

| | row 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 |
|---|---|---|---|---|---|---|---|---|---|
| Apple, below the knob | 17 | 14 | 11 | 9 | 6 | 4 | 3 | 2 | 1 |
| Ours (`beginShadow`, black 25/255, σ 2, +1) | 16 | 14 | 11 | 9 | 6 | 5 | 3 | 2 | 1 |
| Apple, above the knob | 0 | 1 | 2 | 3 | 4 | 6 | | | |
| Ours | 0 | 1 | 2 | 3 | 5 | 6 | | | |

`SliderTrackNode` paints the knob inside a shadow group (`beginShadow`/`endGroup`,
`PlatformMetrics.sliderKnobShadow{Alpha,Radius,Offset}`); the disabled knob has no shadow.
Tier C `slider/basic` 1.25 %, `slider/steps` ≤ 0.90 %; Tier B Chromium ≤ 1.36 %.

`sliderStyle`, tick labels and vertical sliders were listed as missing: SwiftUI has none of them
(there is no `SliderStyle` protocol; ticks and vertical orientation are `NSSlider`/`UISlider`
features reached through representables), so the row is closed as not applicable.

## macOS 27.0.1 (`slider/basic`, `slider/steps`, `form/basic`, 2026-12-24)

Two identical captures each. Frames are the 26.2 ones outside a form.

| What | macOS 27.0.1 | macOS 26.2 |
|---|---|---|
| Fill of an enabled slider in the harness window | the accent, (0, 120, 249) | black at 58/255 |
| Fill of a disabled slider | black at 37/255 | 42/255 |
| Knob | 20 × 16, its centre travelling from 10 to width − 10 | the same (the runtime drew 22 and 11 until now) |
| Step ticks | first and last 10 in | the same |
| Knob shadow | above the knob (17/255 at the top edge, 6/255 at the bottom) | below it |
| A form's slider row | 17 tall, the track at the top, the label about 1.5 down (from pixels, ± 0.25) | 23 tall, track 1 down, label 7 down |

Tier C: `slider/basic` 1.19 % (6.06 % before), `slider/steps` at most 0.85 % (4.98 %).

## macOS 27.0.1 details read from the goldens' pixels (2026-12-26)

Read from the committed `slider/basic` golden (macOS 27.0.1), which Tier C passed with these
differences inside its tolerance:

- A minimum or maximum value label stands 4 pt from the track ("Min" ends at 70.5, the track
  runs 74.5 to 296, "Max" starts at 300). Ours used the label spacing, 8
  (`sliderValueLabelSpacing`).
- A disabled slider: the fill reads black at 37/255 where it lies, with no track showing
  through, and the knob is drawn as the enabled one, shadow included. Ours painted 37/255 over
  the track's 25/255 (197 on white where Apple's is 218) and a knob with no shadow, so the
  knob vanished on a white ground.

Probe differences over 8/255 on that golden: `disabled` 20.8 to 5.9 %, `minMax` 4.5 to 3.8 %.
Left: in the 18.5 pt label rows Apple's track is 6 pt tall (a pixel more on each side than
the 5 pt track of a 16 pt row); ours stays 5.

## Not yet covered

The focused (accent) fill, keyboard control and `onEditingChanged` for keyboard changes, ideal
width without a proposal (100, unverified).

## Control sizes (macOS 27.0.1, `slider/sizes`, 2026-12-30)

Two agreeing captures. Read from the frames and the pixels; nothing is fitted.

| Size | Height | Track | Knob | Ticks from the top |
|---|---|---|---|---|
| mini | 12 | 4 | 16 × 12 | – |
| small | 14 | 4 | 18 × 14 | – |
| regular | 16 | 6 | 20 × 16 | 14 |
| large, extra large | 20 | 6 | 24 × 20 | 16 |
| mini with steps | 16 | 4 | 8 × 16 | 12 |
| small with steps | 18 | 4 | 10 × 18 | 14 |

The knob's centre travels half its width in from each end, and the ticks run between the same
points. Ours drew every size as the regular one.

Assumed: a slider with `SliderTick` marks has the stepped knob; extra large with steps is
large with steps. Not measured: value labels beside the other sizes, the sizes in a grouped
form's row, and iOS, which keeps one size here.
