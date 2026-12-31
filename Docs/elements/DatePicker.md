# DatePicker

Apple docs: [DatePicker](https://developer.apple.com/documentation/swiftui/datepicker),
[DatePickerComponents](https://developer.apple.com/documentation/swiftui/datepickercomponents),
[DatePickerStyle](https://developer.apple.com/documentation/swiftui/datepickerstyle),
[datePickerStyle(_:)](https://developer.apple.com/documentation/swiftui/view/datepickerstyle(_:)),
[EnvironmentValues.timeZone](https://developer.apple.com/documentation/swiftui/environmentvalues/timezone).

## API surface

| API | Notes |
|---|---|
| `DatePicker(selection:displayedComponents:label:)`, `DatePicker(_ title, selection:displayedComponents:)` (key and string) | implemented |
| `in:` ranges (`ClosedRange`, `PartialRangeFrom`, `PartialRangeThrough`) on every form | implemented: stepping and the calendar clamp into the range; the calendar dims the days outside it (black 66/255, `datepicker/looks`) and ignores presses on them (2026-10-04) |
| `DatePickerComponents` (`.date`, `.hourAndMinute`) | implemented |
| `DatePickerStyle`: `.automatic`, `.compact`, `.stepperField` (all the field with a stepper on macOS), `.field`, `.graphical`, `.wheel` (iOS; the field on macOS); `datePickerStyle(_:)` | implemented; custom styles (`makeBody`) are not (the protocol exposes only the platform kind) |
| `.compact` on macOS | implemented (2026-10-04): a press on the field opens the graphical picker in a popover under it (approximate: popovers are not capturable) |
| `.graphical` with both components | implemented: the calendar and the clock side by side, 18 apart (`datepicker/looks` `both`: 275.5 wide) |
| `EnvironmentValues.timeZone`, `EnvironmentValues.calendar` | implemented; dates are drawn in the environment's time zone through the Gregorian calendar |
| `EnvironmentValues.locale` | implemented (2026-10-04): the field's order, padding, 24-hour clock and joiner follow the locale's language and region ("Locales" below); month and weekday names stay English; other calendars are not drawn |
| Typing | implemented: digits type into the selected component (two for the month, day, hour and minute, four for the year; the selection moves on when the component is full or cannot take another digit), Delete takes a digit back, A and P set the period |
| Dragging the clock's hands | implemented: a press beyond the hour hand's reach takes the minute hand (to the nearest minute), nearer the centre the hour hand (to the nearest hour, the period kept) |
| `labelsHidden()`, `disabled` | implemented |

## Behaviour

The field (`DateFieldNode`) draws the shown components in fixed slots: two tabular 8 pt
digits for the month, day, hour and minute, four for the year, 17 pt for AM/PM, joined by
"/" (4), ", " (8), ":" (4) and a space (4); numbers are right-aligned in their slots and the
period starts a point before its slot. The stepper styles put a 72 pt bezel (for a date) a
point in, then a 9.5 pt gap and a 12.5 × 20 mini stepper with the standalone stepper's fill,
divider and chevron colours; the field style has no stepper and a 3 pt inset each side, and is
21 tall instead of 20. Those are the regular size's; the others are in "Control sizes" below.
The bezel is the text field's: white with a 1 pt border of black at 20/255 drawn outside (12/255 on
macOS 26.2). A press on a component selects it (highlighted in the accent colour while the
field is focused), a press on the stepper's halves and the Up/Down keys step the selected
component (the first when none is selected), Left/Right move the selection; `_Adjustable`
for assistive technology. The calendar (`CalendarNode`) is 138.5 × 148: the month and year in
13 pt bold, previous/today/next controls, the weekday row in 10 pt bold grey and six weeks of
18.5 × 18 cells with 11 pt day numbers right-aligned 2 pt from the cell's trailing edge, the
neighbouring months' days in grey and the selected day on a 16 pt rounded highlight; pressing a
day selects it (keeping the time), the arrows page the shown month, the dot returns to today.
The clock (`ClockNode`) is a 119 pt square holding a 120 pt dial: a 6 pt bezel ring with a
light-blue-to-grey vertical gradient over a faint inner shadow, 13 pt numerals at radius
48.5, the period in 13 pt medium grey under the centre, black hands; display only.

## Measured (macOS 26.2, `datepicker/basic`, `datepicker/styles`, `datepicker/graphical`, `datepicker/clock`, `datepicker/steps`, 2026-09-04)

| Property | Value | Probe |
|---|---|---|
| Row | label (body) + 8 + control; the date control 95 × 22 ("Date" 28.5 → 131.5), date and time 160 (203 with "When"), time 80 (118 with "Time"); the field style 78 × 21 and 143 × 21 | `date`, `dateTime`, `time`, `hidden`, `field`, `fieldBoth` |
| Slots | "3" right-aligned in a 16 pt month slot starting 2 in, "/" 4, day 16, "/" 4, year 32; ", " 8; hour 16, ":" 4, minute 16, space 4, period 17 (the "PM" glyphs start a point before it) | glyph columns of `hidden`, `dateTime`, `time` |
| Bezel | the stepper styles: outer 72 wide (date), 137 (date and time), 57 (time), from x + 1; the field style: content + 6 from x; 1 pt border of black 12/255 outside a white fill with 5 pt corners | pixels |
| Stepper | 12.5 × 20 at the trailing edge, centred vertically; fill black 20/255, divider 43/255 at the middle, chevrons 137/255 (3 in, rise 3, feet 6.5 and 13.5 from the top) | pixels of `hidden` |
| Text | 13 pt, centred in the 22 pt row (baseline 16); a point down in the 21 pt field style | pixels of `hidden`, `field` |
| Disabled | text at about 30 % (approximate), the bezel unchanged | `disabled` |
| Compact | identical to the stepper field on macOS 26 | `compact`, `compactTime` |
| In a row | the 22 pt field is centred with a 24 pt button (y + 1) and a text | `row`, `rowPicker` |
| Model changes | the field re-lays out its text; a longer date keeps the width (fixed slots) | `datepicker/steps` |
| Calendar | 138.5 × 148 after "Calendar" + 8 (241 × 188 with the padding); box 137.5 wide with a faint 1 pt border and 3 pt corners; header centre 10 down, 3 in, 13 pt bold; controls 5.5 × 7 triangles and a 7 pt dot 8 apart, 6 from the trailing edge, secondary; weekdays centre 30 down in 10 pt bold at black 66/255; day rows centred 47 + 18k down, cells 18.5 wide from 4 in, numbers 11 pt right-aligned 2 from the cell's end; the selection a 16 pt highlight of black 35/255 across the cell | pixels of `graphical` |
| Clock | 119 × 119 after "Clock" + 8; dial centre (60.25, 61.5), radius 60; ring 54…60 from (209, 231, 237) at the top to (118, 118, 118) at the bottom; inner shadow (185) at the top fading out; face (252, 253, 254); numerals 13 pt at radius 48.5; "PM" 13 pt medium at 170 grey 17.5 under the centre; hands to 52 (minute) and about 36 (hour), cap radius 4.5 | pixels of `clock` |

## Locales (`datepicker/locales` on macOS 26.6, out of the golden set, 2026-10-04)

| Locale | Field |
|---|---|
| en_US (default) | 3/15/2025, 3:09 PM |
| en_GB, fr_FR (and other `d/M/y` languages) | 15/03/2025, 15:09 |
| de_DE (and da, nb, fi, cs, pl, ru, tr) | 15. 3.2025, 15:09 (the month slot right-aligned, so "15.  3.2025") |
| ja_JP (and zh, ko, hu, lt) | 2025/ 3/15 15:09 (joined by a space) |
| nl | 15-03-2025, 15:09 |

macOS 26.6 drew those fields 24 tall and 137.5 wide (the 26.2 goldens: 22 and 160), so the
fixture stays out of the golden set; `DatePickerEditingTests` hold the formats.

## iOS wheel (iPhone SE simulator, `ios/datepicker/wheel`; re-measured on iOS 27.2, 2026-12-26)

A 320 × 216 picker. The selected row lies on a band 9 in from both sides, 34 pt tall with
capsule ends ((115, 115, 128) at 8 %; its top edge reads 91.1 and its bottom 124.9 of the 216),
its 23 pt labels in the label colour. The rows above and below sit on a cylinder:

| Rows from the selection | 1 | 2 | 3 | 4 |
|---|---|---|---|---|
| Centre, pt from the wheel's | 31.4 | 58.4 | 77.5 | 87 |
| Text height, of the selected row's | 0.84 | 0.64 | 0.40 | 0.12 |
| Text width | 0.915 | 0.9 | 0.86 | 0.77 |
| Ink over white | 35.7 % | 32.5 % | 19 % | 10 % |

The fourth rows are the slivers at the wheel's top and bottom. The months and the days go
round (December sits above January), the years do not end.

Columns, with the ink edges read off the golden (selected row; then rows 1 to 4, mean of the
row above and the row below):

| Column | Anchor | Selected | 1 | 2 | 3 | 4 |
|---|---|---|---|---|---|---|
| Month, left edge | 27 (ink 28.5) | 28.5 | 35.25 | 37 | 40.75 | 47 |
| Day, right edge | 194 (ink 193) | 193 | 189.75 | 189 | 188 | 186.5 |
| Year, left edge | 229 (ink 230) | 230 | 232.75 | 231.5 | 229.75 | 230 |
| Hour, right edge | 99 (ink 94.5 for "11") | 94.5 | 94.75 | 96 / 93.5 | 97 / 97.5 | 98 / 99 |
| Minute, left edge | 141 (ink 142) | 142 | 143.75 | 144.25 | 144.75 | 147 |
| Period, left edge | 200.5 | 200.5 | 203 | | | |

They are drawn as the anchor plus a shift per row (`wheelColumnShifts`): month 7.75, 9, 12.75,
18.5; day −3, −4, −5, −6.5; year 3, 1.5, 0, 0.3; hour −2.5, −1.6, −0.25, 1; minute 0.9, 1.5,
2, 3.5; period 1. The time wheel's hours and minutes are tabular figures (its "11" is 21.5
wide, as wide as "10"), drawn digit by digit in 14.25 pt cells; the date wheel's days and
years are proportional. This is a table of measured edges, not a model of UIKit's perspective:
after it our ink edges are within 1 pt of Apple's on every row (most within 0.5), and
`ios/datepicker/wheel` reads 1.14 % (was 3.33 %), so it left the pixel tests' approximate
list. A press on a neighbouring row selects it; a vertical drag turns the column a row every
31.4 pt. The capture shows the time in the simulator's own zone (the wheel ignores
`environment(\.timeZone)` on iOS).

## The pill's fill on iOS (27.2, 2026-12-29)

`tertiarySystemFill`: (118, 118, 128) at 0.12, (238, 238, 239) over white, and at 0.24 in the dark
appearance, (28, 28, 31) over black (`ios/dark/datepicker-graphical`). Ours was the ink at 16/255,
(16, 16, 16) in dark. `IOSSmallLooksTests` holds it.

## Verification (2026-09-04; 2026-10-04 for the looks)

Tier A: all 5 fixtures exact, `datepicker/steps` steps included. Tier B, frames exact in
Chromium, WebKit and Firefox; pixels `basic` ≤ 1.29 %, `styles` ≤ 1.29 %, `graphical` ≤ 1.76 %,
`clock` ≤ 1.67 %, `steps` ≤ 0.95 % (glyph-level differences of the browsers' fallback digits,
the calendar's sub-pixel text snapping, the clock's bezel and hands). Tier C: 1.18 / 1.07 /
1.72 / 1.63 / ≤ 0.82 %. `DatePickerTests` cover the slot and stepper geometry, the displayed
components, stepping and selection by press and keys, range clamping and the period, the
calendar's grid, paging and day selection, and the clock's commands. `datepicker/looks` (the
range calendar and both graphical components): Tier A exact, Tier B 4.0 % and Tier C 4.1 %
(approximate: 26.6 greys the neighbouring months lighter); `ios/datepicker/wheel`: Tier A
exact, Tier B 3.7 % and Tier C 3.7 % (approximate). `DatePickerEditingTests` cover typing,
the compact popover, the dimmed days, the clock's hands, the wheel and the locales.

## iOS (iPhone SE simulator, `ios/datepicker/compact`, 2026-09-18)

The compact picker is iOS's pills (`datePills`): in a form row that spans its width, the label
leading and one tinted pill per value at the trailing edge ("Mar 15, 2025", "11:09 AM"), 38.5
or 40 tall, the row 30 more. Measurements in `Docs/elements/iOS.md`. A tap on a pill does not
open iOS's calendar popover yet (`sw-ios-presentation-rest`).

## macOS 27 (regenerated 2026-10-11 under decision 0019)

The compact and stepper-field styles are 20 tall (26.2: 22; the `.field` style stays 21), the
text line 1 down (digits' bottoms at 15), the mini stepper half a point above the field's top
with its up chevron's feet at 5.5 and the divider at 9.5 (`dateCompactHeight`,
`dateCompactTextTop`, `dateStepperOffset`, `dateStepperDividerTop`). The dark looks are in
Docs/elements/DarkMode.md (`dark/chrome`). Tier A exact, Tier C `basic` 2.5 %.

## Not yet covered

Calendars other than the Gregorian, localised month and weekday names, the compact popover's
real look, the wheel's inertia and its real perspective, the exact hand widths and the stepper's
corner radius (approximate), typing on iOS.

2026-12-26 (`ios/controls/disabled-inputs` `date`): a labelled iOS date picker outside a list
spans the offered width, the label leading and the value trailing (288 × 38.5 in a 288 column).

2026-12-26, macOS 27.0.1 (`datepicker/basic`, pixel columns and rows of `hidden`, `date`,
`dateTime`, `time`): the compact field against its frame of width W.

| | Apple | Was |
|---|---|---|
| Capsule edge | 0 ... W − 17, from a point above the frame's top to its bottom (21 tall) | 1 ... W − 22, 22 tall |
| Stepper | W − 9.5 ... W + 3.5 (13 wide, 3.5 past the frame), 7.5 after the capsule | W − 12.5 ... W |
| Digits | ink 3.5 ... 15.5 below the frame's top | a point lower |
| Stepper divider | 1 pt tall, 2.1 in, black at 35/255 | 2.5 in, 52/255 |
| Stepper chevrons | mitred, 45°, a 1.05 pt stroke of black at 127/255, apex a quarter point left of centre, feet 6.5 and 13 below the stepper's top, 3.2 either side | round joins, 1.5 pt at 137/255, feet at 5.5 and 13.5 |

Tier C after the change: `datepicker/basic` 0.91 % (2.46), `datepicker/styles` 0.96 % (1.74),
`datepicker/steps` 0.61 % (1.51), `dark/chrome` 0.28 % (0.63). The frame (W) is unchanged.

### Control sizes (macOS 27.0.1, `datepicker/sizes`, 2026-12-31)

A date, a time, both, and both in the plain field style, at every `controlSize` without the label;
two agreeing captures.

| | mini | small | regular | large | extraLarge |
|---|---|---|---|---|---|
| Date with its stepper | 69 × 16 | 83 × 18 | 95 × 20 | 98 × 24 | 105 × 32 |
| Date and time | 116 | 139.5 | 160 | 163 | 170 |
| Time | 58 | 70.5 | 80 | 83 | 90 |
| Plain field, date and time | 105 × 16 | 124.5 × 19 | 143 × 21 | 143 × 21 | 143 × 21 |
| Text | 9 pt | 11 pt | 13 pt | 13 pt | 13 pt |
| Box's edge, top to bottom | 0 ... 16 | −1 ... 18 | −1 ... 20 | −5 ... 25 | −5 ... 33 |
| Text line below the frame's top | 1 | 0 | 0 | 5 | 13 |
| Stepper | 9 × 13 | 11 × 16 | 13 × 20 | 23 × 28 | 30 × 36 |
| Stepper's top | 1.5 | 0.5 | −0.5 | −4 | −4 |

At the large sizes only the stepper and the box grow, and the text stays at the box's bottom.
`PlatformMetrics.dateFieldGeometries` holds a row per size. Derived from the system font (CoreText):
the advances the text is drawn with, and a colon between digits standing 0.945, 1.155 and 1.365
higher at 9, 11 and 13 pt than one on its own, which is how ours draws it. Fitted to the pixels: the
steppers' corners (0.7, 2.5, 5, 7, 9) and chevrons (45° arms 3, 3.2 or 4.9 wide; strokes of 1.2, 1.3 or
1.7). The border is black at 20/255 at every size, and the plain field's is outside its frame with 7 pt
corners. At 9 pt the frames do not tell a digit's slot from a separator's (5.75 and 3 are assumed;
only the selected component's highlight and presses use them).

Tier A exact; Tier C 0.04 %, and `datepicker/basic` 0.07 % to 0.01 %, `styles` 0.05 % to 0.01 %,
`steps` 0.04 % to 0.01 %, `values` 0.10 % to 0.03 %. Not measured: the graphical style's sizes,
the sizes in dark, disabled or focused, in another locale's order, and in a form.

2026-12-26, macOS 27.0.1 (`datepicker/looks`, `datepicker/graphical`, `datepicker/clock`): the
graphical style in the light appearance.

| | Apple | Was |
|---|---|---|
| Calendar card | square, opaque white, on whole pixels, 0.5 below the frame's top and 147 tall; hairlines of black at 20/255 on the top and sides, 61/255 along the bottom, a 31/255 line under it | a rounded outline at 5/255, no fill |
| Rule | (230), 37 ... 38 below the frame's top, 2.5 in from the card's edges | none |
| Weekdays | the secondary colour (128) | (189) |
| Neighbouring months' days | (230) | (189) |
| Days outside the range | (189) | same |
| Arrows and dot | half a point lower | |
| Clock ink | numerals, hands and cap plain black | the label colour |
| Clock beside the calendar | the dial 1.25 left and 2 above its place alone | |
| Clock numerals, cap | about 45 from the centre, cap radius 3.75 | 48.5, 4.5 |

Tier C: `datepicker/looks` 2.69 % (4.05), `datepicker/clock` 1.24 % (1.63), `datepicker/graphical`
1.61 % (1.72). Open on the clock: Apple's numerals are larger and sit on a flatter oval, its hands
are thicker, and the bezel's inner shadow is wider at the top (about 5 pt) than drawn; the dark
appearance of the card is not re-measured.

Second pass, same day and fixtures (ink edges read off the goldens, positions in points from
the calendar's or the clock's frame):

| | Apple | Was |
|---|---|---|
| Weekday names | right-aligned with the days under them: ink ends 20, 39, 57, 76, 94.5, 113.5, 131 (the days' 20.5 + 18.5 n); ink 25.5 … 33 down | centred in their columns (ends 20, 40, 56.5, 77, 94, 111.5, 131); 26 … 33.5 |
| Title | ink from 4.5 | from 5 |
| Clock numerals | ink centres 42.6 … 43.6 from the dial's centre, but 3 and 9 at 45.4; all half a point above the hands' pivot (12 at 30.75, 6 at 117.75 of the 148 pt row) | 45 for all, on the pivot's line |
| Hands | hour 33.6 long, minute 51.6, both 2.95 across (ink darker than 90/255, from the cap's centre) | 37.7 and 53.1 long, 3.31 and 2.37 across |
| Cap | 3.0 radius by the same reading | 3.35 |

Drawn with a 43.25 radius (+2.1 for 3 and 9), a 0.5 lift, hands 32 and 50.5 long and 3.1 wide
with round ends, a 3.4 cap; after it our hands and cap read exactly Apple's figures above.
Tier C: `datepicker/looks` 1.93 % (2.69), `datepicker/clock` 0.92 % (1.24),
`datepicker/graphical` 1.20 % (1.61). Still open: the days' ink is 8.5 tall where Apple's is 8
(61.5 … 69.5 against our 61 … 69.5), Apple's pivot reads half a point right of the numerals'
centre, the inner shadow, and the dark card.

## iOS compact pills re-read (iOS 27.2, `ios/datepicker/compact`, 2026-12-26)

From the committed 27.2 golden (the numbers in the code were iOS 26's):

| | iOS 27.2 | before |
|---|---|---|
| Pill shape | a capsule: the 38.5 pt pill's edge runs 238, 224, 220.5, 218 … from its top (radius 19.25) | 8 pt corners |
| Pill width | the date's 124 (215 … 339), the time's 97.5 (241.5 … 339): half a point more than the text and its paddings, before the text | 123.5, 97 |
| Gap between the two pills | 4 (237.5 … 241.5) | 5 |
| Text | 0.75 under the centred line (ink 63.5 … 78.5 in the pill at 50 … 88.5) | centred |

Tier C `ios/datepicker/compact` 1.75 % → 1.49 %. What remains is the time text: Apple's
"11:09 AM" is set about a point wider than ours with a narrower space before AM (text shaping,
not measured here).

## iOS compact pills: where the text sits (iOS 27.2, `ios/datepicker/compact`, 2026-12-27)

Read once the native comparison stopped smoothing iOS text. The pills matched to the pixel;
the date's text in a date-only row (a 38.5 pt pill) was half a point low, the texts of a
40 pt pill right. UIKit places the text as a label of its line's height taken up to the pixel
grid (20.5 for 20.29) and centres that on the grid: 9 down in 38.5, 10 (not 9.75) in 40. Ours
centred the unrounded line and let the drawing round it. `ios/datepicker/compact` 1.07 % →
0.73 %, `ios/controls/disabled-inputs` 0.20 % → 0.05 %, `ios/dark/disabled-inputs` 0.21 % →
0.06 %.

The time's text (iOS 27.2, 2026-12-28, read from the same golden): its figures are tabular and
a narrow no-break space stands before "AM". The 1s of "11" are 10 pt apart (ink 256 to 260.5
and 266 to 270.5; ours 7 apart), the colon at 275.5, "09" 279.5 to 298 and "AM" 301.5 to 325.5,
3.5 after the minutes (ours 5.5). SwiftUI measures that string 73.5 wide in the tabular 17 pt
font (iOS text metrics, #1418; the plain string is 70), so the time's pill pads its text 11.75
a side like the date's, not 13.5: the pills keep their frames (97.5 and 124). Ours now draws
it so. `ios/datepicker/compact` 0.73 % → 0.20 % (native painter); `ios/controls/disabled-inputs`
0.05 % and `ios/dark/disabled-inputs` 0.06 % unchanged. Frames exact.

## The calendar's days (macOS 27.0.1, `datepicker/graphical`, 2026-12-27)

Read from the golden at 2x, cell by cell in the week of the 16th.

- The days are 10 pt, not 11: "16" is 9.5 pt of ink wide and "20" 11 (ours 11 and 11.5), and
  their summed ink is 17 to 19 % under ours at 11 pt and within 0.5 % at 10 pt.
- Their ink ends 20.5 pt into each 18.5 pt column as before (the trailing gap is 2.5 for the
  narrower text) and sits half a point under the cell's centre.
- The neighbouring months' days are the muted grey, 189, as the weekdays' names; ours drew
  them all 230, which is what the ones outside a picker's range are (`datepicker/looks`,
  the ranged calendar). The rule under the weekdays stays 230.

`datepicker/graphical` 1.20 % → 0.53 %, `datepicker/looks` 1.93 % → 1.13 %, `dark/chrome`
0.28 % → 0.27 %. The macOS text metrics gained the 31 ten-point day strings.

## The field's text (macOS 27.0.1, `datepicker/values`, `datepicker/basic`, 2026-12-29)

`datepicker/values` is new (two identical captures): 12/5/2025 9:41 AM, 11/11/2011 11:11 AM and
1/1/2026 12:00 AM with the stepper, a time alone, and two in the field style. Read from the ink
of every glyph in it and in `datepicker/basic` against Core Text's positions for the 13 pt
system font:

| | Apple | ours before |
|---|---|---|
| Digits | tabular: every digit advances 8.1123, the 1 of "15" starts 7.5 before the 5 | the plain font's, right-aligned in 8 pt slots (6 before the 5) |
| Slots | two digits for month, day, hour and minute and four for the year, each as wide as its digits in that font; a short number is right-aligned ("12/  5/2025", "  9:41") | 16 and 32 |
| Separators | their own advances: "/" 3.8848, ":" 3.7832, ", " 7.3633 | 4, 4 and 8 |
| AM/PM | after a narrow space (U+202F, 1.752), right-aligned in the wider one's slot (AM 19.97; PM, 19.47, starts half a point later) | a point before a 17 pt slot, after 4 |
| Start | half a point before the content's start | at it |

So a field whose numbers fill their slots is the plain string in the tabular font. The laid-out
widths (8, 4, 8 and 17, which give Apple's frames) and the selection's rectangle are unchanged;
only where the glyphs are drawn moved. Other locales' "." and "-" take their advances the same
way (not captured on macOS 27).

Tier C: `datepicker/basic` 0.91 % to 0.07 %, `datepicker/styles` 0.96 % to 0.05 %,
`datepicker/steps` 0.61 % / 0.61 % / 0.74 % to 0.04 % each, the new `datepicker/values` 0.10 %,
`button/disabled-inputs` 0.07 % to 0.03 %, `dark/disabled-inputs` 0.19 % to 0.13 %. Frames
exact (7 new probes).

## The clock's numerals (macOS 27.0.1, `datepicker/clock`, `datepicker/looks`, 2026-12-29)

Read from the ink of each numeral against Core Text renderings of the 13 pt system font:

| | Apple | ours before |
|---|---|---|
| Weight | light: "9" has 95 summed levels of ink, "12" 120, "10" 132 (the regular weight renders 117, 139, 163; light is a sixth less) | regular |
| Figures | tabular: in "12" the stem of the 1 ends 3.5 before the 2 (2 in the plain font) | plain |
| AM/PM | regular: 17 of ink wide, 82 of ink (medium: 17.5, 93) | medium |

Ours now draws them so (the numerals' ink 91, 116 and 121), each numeral centred by its ink
(a tabular 1 stands left in its cell). Tier C: `datepicker/clock` 0.92 % to 0.90 %,
`datepicker/looks` 1.13 % to 1.11 %: the strokes' thinning is mostly under the comparison's
threshold. Open, measured and not changed: the numerals' places. Apple's ink boxes against
ours: "10" a point lower, "1", "11" and "6" half a point lower, "1" a point further right; the
diagonal numerals stand 37.0 and 21.0 to 21.5 above and below the middle line where a circle
of the 43.5 that 12 and 6 have gives 37.7 and 21.75. The face's inner shadow and the ring's
inner edge are the rest (about half of what differs).

## Disabled calendar (macOS 27.0.1, `datepicker/disabled-graphical`, 2026-12-29)

The graphical calendar of `datepicker/graphical` with `.disabled(true)`, two identical captures,
read against the enabled golden pixel by pixel.

| | enabled | disabled |
|---|---|---|
| Month and year | (39): black at 0.85 | (192): black at 63/255 |
| Arrows and the dot | (127) | (191): black at 64/255 |
| Card edge, top and sides | black at 20/255 | 5/255 |
| Card edge, bottom | 61/255 | 27/255 |
| Line under the card | 31/255 | 16/255 |
| Weekdays, days, the neighbouring months' days, the selected day's pill, the rule under the weekdays, the label | | unchanged |

Ours drew the disabled calendar as the enabled one (presses were already ignored). Tier C
0.94 % → 0.53 %, the enabled fixture's own figure (the days' glyph edges). Not measured: the
dark appearance, the clock, the wheel on iOS.

`table/disabled` (a table with a selected row) and `list/disabled` (the basic list) are new
too, two identical captures each: Apple draws both as when enabled, except what the rows hold
(texts stay at full strength; the list's checkbox dims); ours already did, 0.01 % each, no code change.

## The iOS calendar (iOS 27.2, `ios/datepicker/graphical*`, `ios/datepicker/multiple*`, `ios/dark/datepicker-graphical`, 2026-12-29)

The graphical style and `MultiDatePicker` on an iPhone. Ours drew macOS's small calendar and
analogue clock there. Read from two identical captures of each fixture, and from scratch
captures (not committed) of the same pickers 240 to 500 wide, tinted, with today in the month
and today chosen. Points from the picker's top-left corner, W its width.

| What | iOS 27.2 |
|---|---|
| Height | 99 + 5/7 of W to the half point, W counted from 280 to 391 (299 at 280 and less, 327.5 at 320, 378.5 at 391 and more), whatever the month's weeks; a `MultiDatePicker` is 8 taller and fills a taller offer |
| Label | not shown; outside a form it still sets the calendar in by 8 (not with `labelsHidden`) |
| Title | 17 pt semibold, 12 in, baseline 41.5 down; a 7 × 12 tint chevron with a 1.9 line 6.25 after it |
| Paging chevrons | 10 × 17.5 with a 2.65 line, the last ending 9.5 before the edge, the other 46.5 before it, 26 to 43.5 down; the tertiary label colour when the range has no day that way |
| Weekdays | 13 pt semibold in the secondary label colour, baseline 84; centres evenly spread from max(23.75, W / 14) in to as far from the other edge |
| Days | 20 pt; columns a sixth of the space between the first and last centres, down to the half point; weeks from 90 down, the rest of the height less 9 (17 in a `MultiDatePicker`) shared by the month's weeks, down to the half point |
| Chosen day | a disc of the label colour as big as the cell's smaller side, at most 44, the number semibold in white (black in dark). A tint does not colour it |
| Today | the tint on a disc of the tint at 31/255; chosen, white on the tint |
| A day out of range | (60, 60, 67) at 45/255 |
| Wider than 391 | the content stays 391 wide, centred; a `MultiDatePicker`'s header grows to 407 |
| With the time | 46 taller; "Time" in 17 pt semibold 8 in and the compact style's pill ending 8 before the edge, its top 4 above the end of the calendar's own height (303, 320 and 335 wide, five and six weeks), the title 1 under the pill's centre. In a form row 303 wide the picker was 424.5 tall, the height of a 391 wide one, with its content at the top; that rule is fitted to this one width |
| In a form row, the date alone | the calendar has its own height (315.5 at 303) and stands centred in a row with 378.5 for it, so 31.5 above and below it. Fitted to that one width |
| The time alone | the compact pill with 8 on every side (56 tall), the label leading |
| Disabled | the whole at 77/255, the chevrons in the secondary label colour; a disabled `MultiDatePicker` looks enabled |
| Right to left | everything mirrored, the chevrons too |
| Bounds of a `MultiDatePicker` | the day the upper bound falls on can be chosen and is where the calendar opens |

The heights and columns are formulas fitted to those widths; the frames of the fixtures and
the sweep follow them exactly.

The height is the settled one. In a process's first calendar it is there from the start. A
calendar that is added or shown again later first reports 378.5 (335 wide, the height at 391)
and takes its own 338.5 at the next update of the view; other captures held 327.5, the height
at 320, in the same way. Both heights came out the same in two runs of a scratch fixture that
hides, shows and changes the picker. Ours has the settled height at once, and the goldens are
captured one per process so that they hold it too. The 424.5 of a form row with the time is
not such a first value: it stayed through a changed day, a changed month and showing the
picker again, in two runs.

The date's row of 378.5 stayed through the same updates too, but once the picker had been
hidden and shown again its row was as tall as the calendar. Ours always has the first of the
two, which is what a form shows when it opens. A `MultiDatePicker`'s row is as tall as its
calendar (323.5 at 303, one capture).

Apple's date picker
also has no ideal width (`fixedSize()` makes it 8 wide, its content overflowing); ours is 391,
as a `MultiDatePicker`'s is.

Apple's numbers stand on quarter points where a week's height is odd in pixels; our painter
puts a baseline on whole pixels, so those rows are a quarter point low
(`ios/datepicker/graphical` 1.32 %, `multiple-fitted` 1.08 %, the others 0.10 to 0.71 %, native
painter).

Not done: the month and year wheels behind the title, the time pill's popover, a first weekday
other than Sunday and other languages. The dark colours of an unavailable day and an
unavailable chevron are UIKit's documented ones where the dark fixture does not show them.
