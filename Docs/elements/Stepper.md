# Stepper

Apple docs: [Stepper](https://developer.apple.com/documentation/swiftui/stepper).

## API surface

| API | Notes |
|---|---|
| `Stepper(_ title:value:step:onEditingChanged:)`, `Stepper(_ title:value:in:step:…)`, `Stepper(value:step:label:…)`, `Stepper(value:in:step:label:…)` | implemented (`V: Strideable`; the bounded forms clamp) |
| `Stepper(_ title:onIncrement:onDecrement:onEditingChanged:)`, `Stepper(onIncrement:onDecrement:onEditingChanged:label:)` | implemented (`nil` closures do nothing) |
| `onEditingChanged` | implemented: `true` then `false` around each press |
| `labelsHidden()`, `disabled(_:)` | implemented |
| Press-and-hold repeat | implemented (2026-10-11): the press steps at once, then after 0.5 s repeats every 0.1 s until released |
| `Stepper(_:value:step:format:)`, `Stepper(_:value:in:step:format:)` (`F: ParseableFormatStyle`) | implemented (2026-10-11): the format is accepted for source compatibility; the stepper itself shows no value, so it changes nothing |
| `Stepper(…formatter:)` | not SwiftUI API (there is no `formatter:` form; `format:` is the only formatted initialiser) |
| Keyboard control | missing |

## Behaviour

`Stepper` is a composite: the label (`_ControlLabel`, body font, dimmed when disabled) and the
`_StepperControl` primitive 8 pt apart in an `HStack`, each `_pixelAligned`. The stepper is its
natural size (a `frame(width: 200)` centres it). `StepperControlNode` is a 20 × 24 leaf (26 on macOS 26.2) that
paints the button pair and, when a press begins, runs the increment action for the top half or
the decrement action for the bottom half (NSStepper steps on mouse down, not on release).
Held, it repeats as `NSStepper` does with `autorepeat`: a `_FrameSubscriber` steps once more
`PlatformMetrics.stepperRepeatDelay` (0.5 s) after the press and then every
`stepperRepeatInterval` (0.1 s) on the animation clock until the pointer lifts;
`onEditingChanged` is `true` at the press and `false` at the release (2026-10-11, Phase 9
item 17, `ControlTests.stepperHoldRepeats`).

## Measured (macOS 27.0.1, `stepper/basic`, `stepper/steps`, `stepper/sizes`, 2026-12-23)

macOS 27 draws the regular stepper 20 × 24 (26.2: 20 × 26). `stepper/basic`, `stepper/steps`
and `accessibility/basic` were regenerated on macOS 27.0.1. `form/basic` and `dark/controls`
keep their 26.2 goldens, because macOS 27 also changes the slider (17 tall for 23) and the
segmented picker (174 wide for 168) in them, which are not this work; their probes are allowed
the point the shorter stepper moves them. `form/grouped` was already a macOS 27 golden.

| Property | Value | Probe |
|---|---|---|
| Size | label + 8 + 20 × 24: "Count" (body, 36.5) makes 64.5 × 24; hidden labels leave the 20 × 24 control | `basic`, `hidden` |
| Control | fill black 20/255, corners a quarter of the height (6); chevrons in 1.5 pt strokes with round ends and a mitred apex at black 127/255 ((118) on the (235) bezel); a 1 pt divider at 35/255 ((203)) across the middle, 3.1 pt in from each side (macOS 27.0.1, re-measured 2026-12-26) | pixels of `basic` |
| Disabled | fill 10/255, chevrons 132/255, label dimmed | `disabled` |
| Label | body font at every control size, vertically centred | `basic`, `sizes` |
| Custom label | a `Label` keeps its layout: 24 + 8 + 36.5 + 8 + 20 = 96.5 | `labelStepper` |
| In a grouped form | the control's text baseline is 16.5 down: the row's label sits 2.5 below the control's top | `form/grouped` |
| Value changes | the control looks the same; the echo text re-lays out the row | `stepper/steps` steps |

### Control sizes (`stepper/sizes`)

| | mini | small | regular | large | extraLarge |
|---|---|---|---|---|---|
| Control | 13 × 16 | 17 × 20 | 20 × 24 | 23 × 28 | 30 × 36 |
| With "Count" | 57.5 × 18.5 | 61.5 × 20 | 64.5 × 24 | 67.5 × 28 | 74.5 × 36 |
| Corners | 4 | 5 | 6 | 7 | 9 |
| Divider inset | 2 | 3 | 3.1 | 4 | 5 |
| Up chevron: feet x, feet y, rise | 2.5 to 10, 4.75, 2.5 | 4 to 12.5, 7.25, 3.5 | 5.3 to 15, 8.5, 4.85 | 6 to 17, 9.75, 5 | 9.5 to 20.5, 11.75, 5 |
| Down chevron feet y | 12.25 | 13.75 | 15.5 | 18.75 | 24.75 |

The label is the body font at every size, 8 pt before the control (so a mini stepper with its
label is 18.5 tall, the label's line). The mini bezel is drawn 20 tall, 2 pt past its 16 pt
frame above and below, as AppKit draws it. The chevron numbers are read from the ink's bounding
boxes at 2× (within half a pixel); the corners from the anti-aliasing ramps.

## Verification (2026-12-23)

Tier A exact for `stepper/basic`, `stepper/steps` (steps included) and `stepper/sizes`. Tier C
(native pixels): `basic` 0.31 %, `steps` 0.09 %, `sizes` 0.40 %.

## Not yet covered

Keyboard control. The held half: Button.md "Held".

## The chevrons at the other control sizes (macOS 27.0.1, `stepper/sizes`, 2026-12-27)

Ink boxes of the up chevron at 2x, Apple against ours before: mini 15 × 9 px (19 × 8), small
18 × 11 (21 × 10), large and extra large 23 × 13 (26 × 13), the regular size's glyph, not a
larger one. The feet now span 5.5 pt (mini), 7 (small) and 9.5 (large, extra large), a
quarter point right of centre as at regular; the mini and small chevrons rise 3 and 4 and
their down chevrons start half a point higher. `stepper/sizes` 0.35 % → 0.18 %. A rise a
quarter point lower at mini, large and extra large gives the same ink boxes as Apple's but
more differing pixels (0.21 %), so the mitre's tip is not quite Apple's; left at the better
figure.

