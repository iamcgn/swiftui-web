# Charts (sw-frameworks, 2026-10-12)

Swift Charts for SwiftUIWeb: `import Charts` unchanged, a `Chart` of marks painted into a
canvas over the display list (`Sources/Charts`, product `Charts`; decision 0018). The look is
measured from Apple's Charts on macOS 27 (`charts/bar`, `charts/line`, `charts/area`,
`charts/scales`; the goldens come from the real framework through the harness). Native Tier C
agrees to 0.1–1.5 %, the browser's Tier B to 0.3–1.7 %, both within the approximate bound: the
glyphs are the same, the axis and mark geometry follows the measurements below.

## What is there

| API | Status |
|---|---|
| `Chart { }`, `Chart(data) { }`, `Chart(data, id:) { }`, `ChartContentBuilder` (conditionals, arrays, `ForEach`) | implemented |
| `BarMark` (x/y, ranges, a single axis), `LineMark`, `PointMark`, `AreaMark` (y or a range; `series:` on lines and areas, ranges too), `RuleMark` (x, y, ranges), `RectangleMark` | implemented |
| `PlottableValue.value(_:_:)`, `Plottable` (numbers, strings, dates, raw-representable enums), `.value(_:_:unit:)` for dates | implemented |
| `foregroundStyle(by:)` with the palette and a legend, `foregroundStyle(_:)` (colours, gradients through the canvas), `opacity`, `cornerRadius`, `lineStyle`, `interpolationMethod` (linear, the three steps, monotone, centripetal Catmull-Rom, cardinal), `symbol`, `symbolSize`, `position(by:)` (dodged bars), `offset`, `zIndex` | implemented |
| `annotation(position:alignment:spacing:content:)` | implemented: the view is a canvas symbol placed against the mark's frame; `fit` moves it inside, an automatic domain widens for it (see Annotations below) |
| Stacking: bars and areas sharing a position stack by their series (positives up, negatives down), by `MarkStackingMethod` (`standard`, `normalized`, `center`, `unstacked`) | implemented as measured (`charts/stacking`, below) |
| `chartXAxis` / `chartYAxis` (`.hidden`, `AxisMarks` with `values:` automatic, `.stride(by:)`, explicit values, calendar strides; `AxisGridLine`, `AxisTick`, `AxisValueLabel` plain, fixed text, `format:`, custom content; `AxisMarks(format:values:)`; `position: .leading`; marks per value) | implemented (ticks are not drawn: Swift Charts' default ticks are invisible on macOS; custom tick strokes are ignored) |
| `chartXScale` / `chartYScale(domain:)` (numbers, dates, categories), `chartForegroundStyleScale` (mapping, range, domain + range), `chartSymbolScale` | implemented |
| `chartLegend(.hidden)`, `chartLegend(position:)` (bottom, top, leading, trailing) | implemented |
| `chartXAxisLabel` / `chartYAxisLabel` | implemented (approximate: the x title centred below the labels, the y title above the axis column) |
| `chartPlotStyle`, `chartOverlay`, `chartBackground` with `ChartProxy` (`plotSize`, `plotFrame` / `plotAreaFrame` as an `Anchor<CGRect>` read with `GeometryProxy`'s subscript, `position(forX:)`, `position(forY:)`, `value(atX:)`, `value(atY:)`) | implemented (the proxy's geometry estimates label widths at 0.56 em) |
| `Plot { }`; `mask { }` (the mask's marks drawn in the masked content's style, at their own opacity); `RectangleMark(xStart:xEnd:)` and `(yStart:yEnd:)` across the whole plot | implemented |
| `symbol(_:)` with an app's own `ChartSymbolShape` (scaled so its `perceptualUnitRect` fills the symbol), `symbol { view }` and `symbol(view)` (the view centred on the point, a canvas symbol) | implemented |
| `chartForegroundStyleScale(range: Gradient)` (numeric series by value across the gradient, others evenly in order, mixed in sRGB), mappings keyed by any `Plottable`, `Decimal` values, `NumberBins`, `DateBins` (calendar units or a time interval; `thresholds`) | implemented |
| `AxisMarkValues.automatic(desiredCount:)` and `automatic(minimumStride:desiredCount:roundLowerBound:roundUpperBound:)` (marks at least the stride apart, an integer or fractional stride; a bound left unrounded stays at the data), `chartXScale` / `chartYScale(domain: .automatic(includesZero: false))` (a numeric scale fitted to the data), `AxisMarks` content with `if` / `switch` / loops, `AxisMarkPreset.inset`, `foregroundStyle` on grid lines, ticks and labels (colours) | implemented (`font` and `offset` on axis marks accepted); `AxisMarkPreset.aligned`, `.extended` and `.inset`, `AxisValueLabel(orientation:horizontalSpacing:verticalSpacing:)` as measured (`charts/label-options`, below) |
| `chartXScale` / `chartYScale(range: .plotDimension(...))`, a range of points (`range: 40...200`) | implemented (measured, `charts/scale-types` and `charts/scale-ranges`) |
| Temporal axes: the domain is the data's extent; marks at the stride whose count is nearest four (minutes to centuries), labelled "2026", "Jan", "Jan 18", "7 AM" | implemented (measured, `charts/date-axis`; minutes, a year beside a month and other locales not measured) |
| `chartXSelection`, `chartGesture`, `chartScrollPosition`, the accessibility modifiers | accepted, no effect |
| `clipShape`, `shadow`, `blur` and `alignsMarkStylesWithPlotArea` on marks; `chartXAxisStyle` / `chartYAxisStyle`; `chartScrollableAxes` with `chartXVisibleDomain` / `chartYVisibleDomain` at rest | implemented as measured (`charts/mark-effects`, `charts/axis-styles`, below); scrolling itself is not |
| `SectorMark`: pies and donuts, each sector a share of the angles' sum clockwise from the top, its outer radius as a ratio of the plot's radius, points or an inset, its inner radius the same against the outer one, neighbours twice the angular inset apart, no axes or grid | implemented (rounded sector corners and `ChartProxy.angle(forValue:)` open) |
| `AxisTick(centered:length:stroke:)` with `.foregroundStyle` | implemented as measured (`charts/ticks`, below); the default x marks run their dashed line on through the labels' block, the default y marks draw no tick (`charts/bar`, `charts/stacking`) |
| `AxisValueLabel(collisionResolution:)` on a continuous x axis: `.automatic`, `.truncate`, `.disabled`, `.greedy(minimumSpacing:)` | implemented as measured (`charts/label-collisions`, below); `priority` is accepted and not followed |
| `MapKit`-style `chartPlotStyle` gestures | missing |

## The measurements (macOS 27, `charts/*` goldens)

- The chart fills its proposal; axis labels are 11 pt (`subheadline`; 12 on iOS) secondary
  text. The y axis sits trailing: a column `ceil(widest label) + 4` wide, each label 4 pt after
  the plot's edge, centred on its tick (the top one spills above the plot). The x axis takes
  the label's line height (14 in the engines) + 6 below the plot, the label's top 5 below it.
- A nominal x axis is bands in order of appearance: labels centred under the band, dashed
  vertical grid lines (half a point of primary at 26 %, which on a whole point reads as 1 pt at 13 %; 3 on 3 off from the plot's top) at every band
  edge; bars are 70 % of the band, centred; lines, points and areas use the band centres.
- A quantitative axis includes zero, takes four intervals (one per 60 pt past 240) and a step
  of 1, 2, 2.5 or 5 × 10ⁿ, the smallest at least the raw interval (0…90 → 0, 25, 50, 75, 100);
  horizontal grid lines are solid. Quantitative x labels are leading-aligned 4 pt after their
  tick and a label past the plot's end is dropped.
- A nominal y axis runs top to bottom. With `AxisMarks(position: .leading)` its labels sit
  inside the band (4 in, 5 down) and the bar takes 70 % of what is left below a 20 pt block.
- Marks without a series paint Swift Charts' blue (0, 122, 255); series take the system
  colours in order (blue, green, orange, purple, red, teal, yellow, then blue again). Lines are 2 pt with round caps and joins, points 8 pt circles (symbol area 16π),
  rules 2 pt with round caps, areas solid. `cornerRadius` rounds the value end only.
- The legend is a row 8 below the chart: 8 pt swatches, 5 before their text, entries 8 apart.
- An annotation at `.top` sits 4 above the mark's frame (a rule's centre line, see Annotations below), aligned by
  its alignment.

## How

`Chart` collects its content into `_MarkRecord`s (`ChartContent._collect`), `_ChartModel`
resolves series, stacking and the scales, and `_ChartPainter` paints grid, marks, labels and
annotations into a `Canvas` that is not clipped to its bounds (`Canvas._unclipped`, so the top
label and round caps spill as Apple's do). Annotations and axis titles are the canvas's
symbols. `ChartsTests` (10 tests) holds the records, scales, stacking, the measured geometry
and the proxy, `ChartsParityTests` what Swift Charts Examples uses; `charts/*` the pixels in Tiers B and C.

## Axis ticks (macOS 27.0.1, Swift Charts, `charts/ticks`, 2026-12-25)

Four 288 × 100 bar charts over a nominal x axis and a 0 to 100 y axis, with coloured 2 pt ticks
and no grid lines, read from the picture (our render's tick rectangles equal Apple's in all
four).

| Case | Measured |
|---|---|
| Default marks (`charts/bar`, `charts/stacking`) | x axis: each vertical grid line runs on below the plot through the labels' block (20 pt), in the same dashes without a break; y axis: nothing past the plot |
| Where a tick is | a line from the plot's edge outwards, centred on the value's position; on a nominal axis one at every band edge (seven for six bands), with `centered: true` and `centered: false` alike |
| `AxisTick(length: 8)` with labels, x axis | 8 pt below the plot; the room under the plot grows from 20 to 28, and the labels stay 8 pt below the plot |
| `AxisTick(length: 6)` with labels, x axis | 6 pt; the room is 26 |
| `AxisTick(length: 8)` with labels, leading y axis | 8 pt left of the plot, over the labels' trailing end; the column grows from 24 to 32 for "100" |
| `AxisTick(length: .label)`, trailing y axis | from the plot's edge to the end of that value's label (23.5 for "100", 18 for "50", 11 for "0"), through the text; the column stays 24 |
| `AxisTick()` without labels | 4 pt on both axes; the y axis takes a 4 pt column, the x axis no room (its ticks hang below the chart's frame) |
| `AxisTick()` with labels, x axis | runs through the labels' block, 20 pt, with no more room taken |
| `AxisTick()` with labels, trailing y axis | 4 pt, in the gap before the labels; the column grows from 24 to 28 and the labels stay 4 pt from the plot |

The forms this picture leaves out are measured in `charts/tick-forms`, below.

## Tick forms (macOS 27.0.1, Swift Charts, `charts/tick-forms`, 2026-12-25)

Six 288 × 80 bar charts with a tick on both axes and no grid lines, captured twice with
identical frames and pixels.

| What | Swift Charts |
|---|---|
| `AxisTick()` as it comes | half a point wide, black at 26 % (the grid line's own width and colour); on the x axis dashed 3 on, 3 off from the plot's edge through the labels' block, on the y axis a solid 4 pt |
| `.label` and `.longestLabel` on the x axis | both run through the labels' block (20 pt); every x label is one line, so the two are the same length |
| `.longestLabel` on a y axis | every tick as long as the gap and the widest label (23.5 pt for "100") |
| `.label(extendPastBy: 6)`, `.longestLabel(extendPastBy: 6)` | the tick is 6 pt longer and the chart gives it no room: the plot and the labels stay where they are, and a y tick past the labels ends outside the chart's frame (5.5 pt past its trailing edge here; an x tick 6 pt below its bottom) |
| the same on a leading y axis | mirrored: the tick ends 5.5 pt before the chart's leading edge |
| a fixed 8 pt tick on axes without labels | the plot gives up 8 pt on each axis and the ticks end at the chart's edges |

Before this fixture ours drew a plain tick 1 pt wide in the grid's colour without dashes, and
took `extendPastBy:`'s length off the plot on the y axis (3.26 % of the picture off; now 0.23 %).

Not measured: the plain tick's colour in the dark appearance (ours keeps the same share of the
primary colour), and whether a plain x tick without labels (4 pt) is dashed (ours dashes it,
which shows its first 3 pt). In the first chart of the picture Swift Charts places the whole
plot a sixth of a point further left than ours; nothing else in the fixture shows that shift
and it is not modelled.

## Stacking methods and bar ends (macOS 27.0.1, Swift Charts, `charts/stacking`, 2026-12-25)

Six 288 × 96 charts of two series over six months (bars by each method, areas normalized and
centred), read from the picture; captured twice with identical frames and pixels.

| Case | Measured |
|---|---|
| `.standard` | each value starts where the one before it ended; the y domain covers the sums (0 to 150 for sums up to 135) |
| `.normalized` | each value is its share of the position's total out of 100: every stack ends at 100, and the axis reads 0, 25, 50, 75, 100 |
| `.center` | the stack starts half its total below zero, so it is centred on zero; the axis reads −100 to 100 for totals up to 135 |
| `.unstacked` | every mark starts at zero and later marks paint over earlier ones; the y domain covers the largest value, not the sums |
| Areas | the same per x: normalized bands fill the plot to 100, centred bands straddle zero |
| A bar's ends without `cornerRadius` | the outer ends of a stack are rounded by 2 pt: the value end of a bar on its own (and of every unstacked bar), the last bar's end in a stack, and the first bar's start too in a centred stack; bars inside a stack meet square. With this `charts/bar` matches to 0.00 % |

Stacks mixing gains and losses and stacks along x are measured below (`charts/stacking-signs`).
With `cornerRadius` set the same ends are rounded, by that radius (measured, `charts/bar-corners`
below).

## Sectors (macOS 27.0.1, Swift Charts, `charts/sectors`, 2026-12-25)

Six 136 pt charts of five shares (40, 25, 15, 12, 8), captured twice with identical frames and
pixels: a pie, a pie with `angularInset: 3`, a donut (`innerRadius: .ratio(0.6)`, inset 1.5),
`innerRadius: .fixed(30)` with `outerRadius: .inset(12)`, and two with `cornerRadius`.

| Case | Measured |
|---|---|
| Angles, radii, insets | as drawn before: ours matched Apple's outlines in the first four charts without a change |
| `cornerRadius(6)` on a donut with an inset | all four corners of each sector are rounded: a circle of that radius touching the edge and the arc, outside and inside |
| `cornerRadius(8)` on a pie | the two outer corners are rounded; the tip at the centre stays a point, and neighbours still meet along their edges |

Ours against the picture: 1.18 % of pixels (1.32 % with square corners), and 0.00 % since pies
stand on a Mac's pixels (`charts/sector-corners`, below). `cornerRadius` with the circular style draws the same pixels as the default continuous one
(`charts/sector-corners`, below).

## Sector corners and insets with no room (macOS 27.0.1, `charts/sector-corners`, 2026-12-25)

Six 136 pt charts asking for more than fits, captured twice with identical frames and pixels,
and two scratch captures of 60 to 128 pt two-sector pies read for the rule (not kept as goldens):

| What | Swift Charts |
|---|---|
| a corner radius larger than a tenth of the outer radius | drawn at a tenth of it: 8 pt and 40 pt on a 68 pt pie are the same pixels (6.8 pt), 40 pt is 4.8 on a 48 pt pie and 3 on a 30 pt one, whatever the number or width of the sectors |
| an angular inset larger than a twentieth of the outer radius | drawn at a twentieth: the gap between two sectors is never wider than a tenth of the radius (insets of 3, 6 and 8 on a 48 pt pie all leave 4.8 pt; 4 leaves 3.0 on a 30 pt pie and 6.4 on a 64 pt one) |
| a ring thinner than twice the radius | the corners are half the ring's thickness, so its ends are round |
| `cornerRadius(12, style: .circular)` against `.continuous` | the same pixels |

Before, ours drew the radius asked for wherever it fitted the sector (petals for a 40 pt radius)
and any inset in full: 5.27 % of the picture off, then 1.32 % and `charts/sectors` 1.16 %. That
rest was not seams between colours but the whole pie standing part of a pixel away, as below:
now 0.02 % and 0.00 %.

With radii of the sector's own (`charts/sector-radii`, 2026-12-27, six pies of 136 pt, captured
twice, identical): an outer radius given as a ratio, in points or as an inset is capped by a
tenth of that sector's own outer radius, sector by sector when they differ, as ours did
already. A donut's inner corners are smaller round a small hole: fitted at about three tenths
of the inner radius (holes of 10 and 20 pt; a tenth, a fifth, 0.35, 0.42 and a half fit worse),
where ours gave them the outer corners' cap. 0.98 % of the picture off before, 0.97 % after:
the difference is in a few hundred pixels round the holes (0.06 % since the pies stand on a
Mac's pixels, below). The rule itself is a fit, not derived.

Where a pie stands (macOS 27.0.1, 22 pies of 100 to 200 pt drawn in a window at 2x, 2026-12-30):
a Mac moves all the sectors of a chart together by less than a pixel. Take each sector's own
centre, on its middle angle at the golden section (0.618) of the way from its inner radius to its
outer one; the least x and the least y of them, each less half the plot, land on whole pixels.
That gives every one of the 22 to 0.01 of a pixel, holes, insets and chart places included.
`charts/sector-tips` 1.01 to 0.00 %, `sector-radii` 0.97 to 0.06 %, `plots` 0.56 to 0.45 %,
`annotations` 0.32 to 0.22 %, `annotation-domains` 0.72 to 0.58 %. An iPhone's pies are not moved
(`ios/charts/sector-corners`). Ours counts pixels from the chart's own corner: a chart that
itself starts between two pixels is not measured. At other scales the rule is assumed.

A Mac moves other charts too, by up to half a pixel (macOS 27.0.1, window captures at 2x,
2026-12-30):

| Chart | What lands on a whole pixel |
|---|---|
| a level label or title starts less than 40 pt in | the leading edge of the first one across, its width whole pixels; labels, grid and marks all move with it |
| no such text, but grid lines or ticks | nothing moves |
| neither, or the marks apart from the axes under a plot style | the corner of the bars' box: its leading edge if less than 10 pt in, its top edge if less than 10 pt down |
| down, a chart with y labels | the top of the topmost one: its middle less 7 pt, or for a turned label less half its width in whole pixels. A tie goes down the screen |

The last row replaces a quarter point that ours added under extended and inset marks and turned
labels without knowing why (2026-12-31): at 104 pt high Apple's chart does not move. The rule was
read from the goldens and the names axis below, and then predicted 61 more charts, all right to
the 0.08 of a pixel a line's edge can be read to: extended, inset and bottom-trailing labels at
13 heights (39 charts; presets on the x axis alone move nothing) and turned labels of 11 widths
both ways; five more heights in a window of fractional size could not be compared. Pixels count
from the screen, not from the chart: one that starts between two
(`charts/date-forms`, `upY`, at 846.4 px) lands its label on the screen's. `label-anchors` 0.89 to
0.00 % (with the 4 pt gap below), `date-forms` 0.30 to 0.02 %, `axis-value-forms` 0.25 to 0.00 %, `small-forms` 0.22 to
0.16 %, `auto-values` 0.12 to 0.03 % and `scale-types` 0.12 to 0.02 %; no other chart moves.

A label cut short counts from its band's edge and 1 pt, a leading title and the y labels inside a
category axis from a whole point: those charts stay where they are. The 40 and the 10 are fits: a
label 39.58 pt in moves its chart and one 40.25 pt in does not, a bar 9.75 pt in does and one
10.43 pt in does not.

The first form of this rule, read from 224 charts and the goldens, had exceptions for x titles,
legends at a side, padded ranges, cut labels and rectangles, each resting on one to four charts. It
was then checked on 201 charts it was not made from, ours drawn before Apple's each time, two
agreeing captures of each. Of the first 99 it had 81 right across: legends at a side (0 of 8) and
padded ranges (1 of 8) are no exceptions, x titles only where they start before the labels,
rectangles only with category names inside the plot; and four charts under a plot style moved up,
which it did not know. The rule above came from that and gave 94 of the next 95 right, across and
down (centred and trailing titles, padding, cells, leading y axes, dates, numbers, lines, points, y
labels alone, tops under plot styles). The one it misses is bars of a fixed width over numbers
without axes, by 0.3 of a pixel. The last seven could not be compared: four had bars too low to
see, and three were cells with their names at the trailing side, which ours laid out otherwise until
`charts/trailing-names` (below).

31 chart pictures come closer and none moves away: `charts/stack-corners` 0.94 to 0.20 %, `plot-styles`
0.79 to 0.00 %, `axis-styles` 0.78 to 0.39 %, `chart-sizes` 0.70 to 0.30 %, `dodge-spans` 0.69 to 0.24 %,
`bar-corners` 0.68 to 0.18 %, `dodge-forms` 0.67 to 0.00 %, `title-fonts` 0.53 to 0.09 %, and `number-mixes`
0.49, `ticks` 0.43, `label-columns` 0.29, `tick-forms` 0.23 and `date-axis` 0.11 to 0.00 %. An iPhone's
charts show no such shift (`ios/charts/bar-corners`, `ios/charts/stack-corners`, `ios/charts/plots`). Not
measured: other scales than 2x, a chart that itself starts between two pixels, points or lines
without axes that start less than 10 pt in.


## Axis titles (macOS 27.0.1, Swift Charts, `charts/titles`, 2026-12-25)

Four 288 × 120 bar charts, captured twice with identical frames and pixels.

| Case | Measured |
|---|---|
| Text | the axis labels' 11 pt font and secondary grey unless the title styles itself |
| Strip | 16 pt thick (2 more than the title's line), the title centred in it; 8 pt between the strip and the plot with its labels, or the title's `spacing` |
| x title, no position | below the x labels, leading on the plot |
| y title, no position | above the plot, trailing at the chart's edge (over the y labels) |
| `.top`, `.bottom` | along the plot's width: leading, or where the `alignment` says (`.center` centres it on the plot, not the chart) |
| `.leading`, `.trailing` | turned a quarter clockwise in a 16 pt column outside the y labels, centred on the plot's height; `alignment: .top` starts it at the plot's top |
| `.topLeading` | unturned in the row above, at the chart's corner, and the plot starts the title's width and spacing in from that side |

Ours was 18.60 % of pixels off (body-size primary text, never turned, always top-trailing and
bottom-centre) and is 0.21 %; every title's ink box is within half a point of Apple's. Not
measured: `.overlay`, the other three corners (mirrored from `.topLeading`), a y title without a
position beside a leading y axis (ours puts it at the chart's leading edge), and titles on a pie.

### Two titles on one edge (`charts/title-pairs`, 2026-12-25)

Four 288 × 120 bar charts, captured twice with identical frames and pixels.

| Case | Measured |
|---|---|
| x title `.top`, y title with no position | one 16 pt row above the plot: the x title leading on the plot, the y title trailing at the chart's edge |
| x title with no position, y title `.bottom` | one row below the x labels: the x title leading on the plot, the y title trailing at the chart's edge. A y title above or below lies along the chart's width at its axis's side, as the automatic one does |
| both `.leading` | one 16 pt column: both turned and centred on the plot's height, drawn over each other |
| both `.top`, `alignment: .trailing` | one row: the x title ends at the plot's trailing edge, the y title at the chart's, so they run into each other |

Ours gave each title a strip of its own, and put a y title above or below at the plot's leading
edge: 13.46 % of pixels off, now 0.10 %.

More pairs (macOS 27.0.1, `charts/title-sides`, 2026-12-27, captured twice, identical):

| Titles | Swift Charts |
|---|---|
| both `.trailing` | one column, both turned and drawn over each other (as at the leading side) |
| both `.top`, the x title a 24 pt frame | the frame's strip is its own 24 pt (no point above and below, which a text has), the plot 8 pt under it; the y title's 16 pt strip ends where the frame's does |
| both `.bottom`, spacings 12 and 2 | each title lies its own spacing from the plot's block; the block ends where the farther title needs it |
| both `.topTrailing` | one row; one column as wide as the wider title, both titles starting where it starts; the plot is the column and 8 pt away from the chart's edge, and the y labels stand inside that room, not beside it |
| a y axis with marks at 3, 1.5 and 2 | 0 to 3 by 1, as an axis of fractions (ours already) |

Ours used the first title's strip for both, gave corner titles a row and a column each and
kept the labels' column beside a corner title's: 5.46 % of pixels off, now 0.12 %. Left: a
text inside a framed title sits 1 pt lower in Swift Charts than ours. Not measured: pairs in the other corners (mirrored), iOS.

Titles in other fonts (macOS 27.0.1, `charts/title-fonts`, 2026-12-28, four charts captured
twice, identical): a title's strip is its text's own line, in whole points, with nothing
added: a `title2` text (a 25.5 pt line) takes 26 pt above or below the plot, a `caption2`
text 15 pt above it and 15 pt at the leading side. The default title's 16 pt is then the
line of the subheadline style (11 pt), not a 14 pt line with a point on either side, which
is also why a text in a framed title sat 1 pt lower in Swift Charts (`charts/title-sides`
0.12 to 0.08 %). Ours added 2 pt to every text: 5.03 % of pixels off, now 0.53 %. Left:
a `title2` title at the trailing side takes half a point more in Swift Charts than ours
(26.5 against 26). An iPhone's titles are in the section on iOS, below.

## Scale types, ranges and reversed domains (macOS 27.0.1, `charts/scale-types`, 2026-12-25)

Ten 136 × 100 charts, captured twice with identical frames and pixels.

| Case | Measured |
|---|---|
| `.log`, data 1 to 5000 | domain 1 to 10,000 (whole decades), a tick at each power of ten, 20 pt a decade over 80 pt; zero is not included |
| `.log` under `domain: 2...500` | the domain keeps its ends; ticks at 10 and 100 |
| `.squareRoot`, data 0 to 100 | the linear scale's ticks 0, 25, 50, 75, 100 placed by the root (75 and 100 are 10.75 pt apart and both stay) |
| `.power(exponent: 2)`, data 0 to 10 | ticks 0, 5, 10: the linear 2.5 would sit 5 pt above 0 and is thinned out |
| `.symmetricLog`, data -100 to 100 | sign(v) · ln(1 + \|v\|): ticks -100, -10, 0, 10, 100 (±1 would sit 6 pt from 0) |
| `chartXScale(range: .plotDimension(padding: 20))` | values run from 20 pt inside the plot's leading edge to 20 pt inside its trailing edge; grid lines still span the plot; a nominal axis's bands share the padded range |
| `chartYScale(domain: 0...100, range: .plotDimension(startPadding: 10, endPadding: 30))` | 0 sits 10 pt above the plot's bottom and 100 30 pt below its top; labels 10 pt apart all stay |
| `.automatic(reversed: true)` | the domain runs from its upper bound: 0 at the top |
| Tick steps | 0 to 71 over 80 pt is 0, 25, 50, 75 where 0 to 80 is by 20: of the nice steps that need no more than four intervals, the one with the tightest domain |

Ticks nearer than 8 pt are thinned (`_ChartModel.minimumTickGap`); the threshold is inferred
from the gaps above (5 and 6 pt thinned, 10 pt kept), not measured directly. Ours: 0.43 % of
pixels. Not measured: `slopeAtZero` other than the default, a reversed
fixed domain, date scales under a type, and scale types on the colour and size scales.

## Symbol size and line style scales (macOS 27.0.1, `charts/symbol-scales`, 2026-12-25)

Six charts of nine points or three lines, captured twice with identical frames and pixels.

| Case | Measured |
|---|---|
| `symbolSize(by:)`, weights 1 to 36 | the area is linear in the value from nothing at zero to 1200 at the greatest (39 pt across; 1 of 36 is 33), the same in a 288 × 108 and a 160 × 70 chart |
| `chartSymbolSizeScale(range: 10...400)` | 10 at the data's least value (1, not 0) and 400 at its greatest |
| `chartSymbolSizeScale(domain: 0...72, range: 10...400)` | 10 + 390 · value / 72 |
| `lineStyle(by:)`, three values | a line for each value in the same colour: solid, 4 on 4 off, 8 on 4 off, all 2 pt with round caps |
| `chartLineStyleScale([...])` | each value's own `StrokeStyle`, as given |
| Order | the marks paint over the axis labels: a large symbol hides the label behind it |

Ours: 0.01 % of pixels. The legends of size scales are under
`charts/symbol-sizes`, below. Not measured: the fourth
and later default line styles (ours repeat the three), and a size scale's type.

## Stacks of mixed signs and along x (macOS 27.0.1, `charts/stacking-signs`, 2026-12-25)

Seven charts of two series, captured twice with identical frames and pixels.

| Case | Measured |
|---|---|
| Standard | gains stack up from zero and losses down, each in the data's order |
| `normalized` | 100 is the larger of the position's gains and its losses: -20 and 15 plot as -100 and 75 |
| `center` | the magnitudes in one run from half their sum below zero, the losses first: 45 and -30 are -37.5 to -7.5 (the loss) and -7.5 to 37.5 |
| Along x | the same rules; a nominal y axis draws its labels inside the bands whether or not its marks are `.leading` |
| Bands 19 pt tall | the 20 pt label leaves the bar no room: a half-point hairline at the band's end |
| Domains | -30 to 55 is -50 to 100 by 50, ±37.5 is ±40 by 20, ±41.5 is ±50 by 25 |

Ours was 22.88 % of pixels off and is 1.57 %, the rest antialiasing on labels and bar edges.

## Legends of the other scales and `symbol(by:)` (macOS 27.0.1, `charts/legend-scales`, 2026-12-25)

Five 288 × 104 charts with their automatic legends, captured twice with identical frames and
pixels.

| What | Swift Charts |
|---|---|
| the legend's rows | 16 pt high, 21.68 pt in all below the plot's block for one row (read as 21.5 until 2026-12-30, see `charts/legend-crowded`), entries 8 pt apart with 5 pt between swatch and label; entries that do not fit start a new row 8 pt below |
| `lineStyle(by:)` | an entry per value: a 16 pt stroke of the value's style (2 pt, round caps, the dashes starting at its leading end), in the mark colour or, where `foregroundStyle(by:)` names the same values, in each one's colour |
| `symbolSize(by:)` | a row of circles for the round values that span the domain in about three steps (10, 20, 30, 40 for weights of 1 to 36; the steps are under `charts/symbol-sizes`, below), each of its value's area on the size scale, values past the domain's ends included and those of no area left out; the row is as high as its largest circle |
| `symbol(by:)` | each value takes the next of seven symbols, circle, cross, triangle, plus, square, asterisk, diamond, then the circle again; the legend shows each value's symbol, in its colour where the colour names the same values |
| the symbols in an 8 pt box | the square 7.5 pt with soft corners; the triangle and diamond 9 pt wide; the cross, plus and asterisk of bars 2.5 to 3 pt thick with soft ends, the plus and asterisk 9 pt across |

Before, `symbol(by:)` drew circles for every value, a chart without a colour scale had no
legend, and the legend sat 1.5 pt lower in a 13 pt row (7.04 % of this picture off, now 1.18 %;
`charts/line` went from 1.46 % to 0.50 %).

An axis of whole-number values (`Int`) is marked at whole numbers by Swift Charts (0, 1, 2),
as ours is since `charts/int-axis`. The symbols' outlines are Swift Charts' own since 2026-12-29:
`BasicChartSymbolShape.path(in:)` was asked for each of the seven in a unit box and ours holds
those paths (soft corners on the triangle, diamond and pentagon, which were square in ours;
in a longer rectangle the symbol sits in the centred square). `charts/line-symbols` went from
1.81 % to 1.29 %, `legend-scales` 0.41 → 0.26, `line-symbol-forms` 0.24 → 0.15, `legend-mixes`
0.47 → 0.42, `legend-wraps` 0.82 → 0.77, `small-forms` 0.33 → 0.27; no other chart picture
moved. Not applied: Swift Charts answers the same `perceptualUnitRect` for all eight basic
symbols (−0.0642, −0.0642, 1.1284 × 1.1284); ours keeps its own, which sizes stroked symbols.
On an iPhone the same paths bring `ios/charts/symbols` from 0.57 % to 0.02 %. Legends of two scales and legends that wrap are in
`charts/legend-wraps`, below.

## The legend's places (macOS 27.0.1, `charts/legend-sides`, 2026-12-25)

Seven 288 × 90 charts of two series, captured twice with identical frames and pixels.

| What | Swift Charts |
|---|---|
| `position: .top` | the row above the plot's block, at the leading end, the same 21.68 pt as below |
| `.trailing`, `.leading` | a column of entries from the chart's top, one per 16 pt row with 8 pt between rows, 8 pt from the plot's block, which keeps its full height |
| `.bottom, alignment: .trailing` | the row at the trailing end |
| `.bottom, spacing: 20` | the row 20 pt below the block (36 pt in all) |
| `.overlay, alignment: .topTrailing` | over the plot area, 8 pt inside its edges; the plot keeps the chart's whole size |
| `chartLegend(position: .top, alignment: .center) { }` | the app's own view in the legend's place, centred, 4 pt from the block |

Before, a legend at a side was a centred row, the alignment and the app's own legend were
ignored and an overlay legend sat below the plot (11.27 % of the picture off).

The corner positions, an overlay with no alignment and a side legend with a spacing or an
alignment are measured in `charts/legend-corners`, below. The overlay legend is placed from estimated label widths and sits
1 pt from Swift Charts' here.

## Position scales over points and the line styles past the third (macOS 27.0.1, `charts/scale-ranges`, 2026-12-25)

Four charts in 320 × 500, captured twice with identical frames and pixels.

| What | Swift Charts |
|---|---|
| `lineStyle(by:)`, six values | solid, dashes 4 on 4 off, 8 on 4 off, 8-4-2-4, dots 3 pt apart, then solid again: five styles in a cycle, 2 pt wide with round ends |
| `chartXScale(range: 40...200)` | the domain over those points from the plot's leading edge; the plot keeps its width and the axis marks move with the scale |
| `chartYScale(range: 10...50)` | the domain over those points from the plot's top, its lower end at 10 pt, so values grow downward |
| both on bars | bars between the two ranges, hanging from the 10 pt line |

Before, a range of points was accepted without effect and the fourth and later styles repeated
the first three (13.12 % of the picture off; 0.52 % now).

Not measured: a range of points on a band (category) scale beyond the bars here, a range
running past the plot, and a reversed range (`200...40` cannot be written as a closed range).

## Automatic axis values (macOS 27.0.1, `charts/auto-values`, 2026-12-25)

Read from Swift Charts itself: a program that draws a chart of two points through
`ImageRenderer` and records the values its `AxisMarks` content is called with, over 60 domains,
five chart sizes from 100 × 60 to 900 × 700 and eight counts. The fixture holds eight of the
cases as a picture (captured twice, identical).

| What | Swift Charts |
|---|---|
| The steps | 1, 2 and 5 times a power of ten, and 25 times one from 25 up (25, 250, 2500); never 2.5 or 0.25 |
| Which step | the one whose count of marks is nearest the count wanted; of two as near, the one with more marks; of two with as many, the smaller |
| The count wanted | four, whatever the axis's length (the same marks at 60 pt and at 660 pt) and on x as on y; `desiredCount` replaces it |
| The data's own domain | rounded out to the step: 0 to 50 is 0, 20, 40, 60; 0 to 71 is 0 to 75 by 25; 0 to 10 is 0, 5, 10; -100 to 300 is -200 to 400 by 200; 0 to 0.71 is 0 to 0.8 by 0.2 |
| A fixed domain | marked inside: 0 to 45 by 10, 0 to 50 is 0, 20, 40, 51 to 62 is 52 to 62 by 2 |
| `desiredCount` | 0 to 71: two gives 0 and 100, three 0, 50, 100, six 0 to 80 by 20, eight 0 to 80 by 10 |

Before, the count wanted grew with the axis's length and the tightest domain won, so 0 to 50
was marked 0, 25, 50 and a 0 to 1 x axis in quarters.

Not measured: `roundLowerBound` / `roundUpperBound` given as false without a minimum stride
(ours marks inside that end, as for a fixed domain), a minimum stride (the earlier rule is
kept for it) and scales other than linear.

## Whole-number axes (macOS 27.0.1, `charts/int-axis`, 2026-12-26)

Eight 148 × 98 charts, captured twice, identical.

| What | Swift Charts |
|---|---|
| `Int` data from 0 to 2, 0 to 1, 0 to 3 | 0, 1, 2; 0, 1; 0, 1, 2, 3 on both axes: no mark between whole numbers |
| The same with `desiredCount: 8` | still 0, 1, 2 |
| A fixed domain `0...1` of `Int`s | 0 and 1 |
| `Double` data from 0 to 2 | 0, 0.5, 1.0, 1.5, 2.0: the marks share their decimal places, the zero bare |
| A `Double` x axis beside an `Int` y axis | each by its own type: 0, 0.5 (and 1.0) across, 0, 1 up |
| Two `Int` bars at one position, no series | stacked: the axis runs to 2 |

Ours had marked `Int` axes at halves, written 1 and 2 on an axis with halves, and drawn bars
without a series over each other at one position. Now the mark's value type is kept (a whole
axis is one where every mark's value on it is of an integer type), steps under 1 are left out
for it, automatic marks share their decimal places, and marks without a series stack where
two or more share a position. Tier C 1.58 % to 0.09 %.

Those cases since (macOS 27.0.1, `charts/number-mixes`, 2026-12-28, four charts captured
twice, identical; 2.10 % of pixels before, 0.49 % now): bars on whole numbers with points on
fractions are marked 0, 1, 2, 3, as ours was; whole numbers under
`.automatic(minimumStride: 0.5)` are marked 0, 1, 2, 3, as ours was; two areas without a series
at the same positions stack, as ours did; marks by `.stride(by: 0.25)` are written "0",
"0.25", "0.50", "0.75" where ours wrote "0", "0.2", "0.5", "0.8". 

More strides (macOS 27.0.1, `charts/stride-decimals`, 2026-12-28, four charts captured twice,
identical): by 0.125 the marks are written "0", "0.125", "0.25", "0.375" (two places, more
only where the value has them), by 0.05 "0.05", "0.10", "0.15", "0.20", by 1.5 "0", "2", "3",
"4" and by 2.5 "0", "2", "5", "8" (no places, halves to the even digit). Ours wrote "0.250"
by an eighth: 1.07 % of pixels off, now 0.00 %. Not measured: strides under 0.01, iOS.

## The legend's corners and side alignments (macOS 27.0.1, `charts/legend-corners`, 2026-12-25)

Eight 288 × 90 charts of two series, captured twice with identical frames and pixels.

| What | Swift Charts |
|---|---|
| `position: .topLeading`, `.topTrailing`, `.bottomLeading`, `.bottomTrailing` | all four alike: the row over the plot area at its top leading corner, 8 pt inside, the plot keeping the chart's whole size |
| `position: .overlay` with no alignment | over the plot area at its top trailing corner, 8 pt inside |
| `.trailing, spacing: 20` | the column 20 pt from the plot's block |
| `.leading, alignment: .bottom` | the column's bottom on the chart's bottom |
| `.trailing, alignment: .center` | the column centred on the chart's height |

Before, a corner legend was a row above or below the plot and an overlay with no alignment was
centred (11.76 % of the picture off; 1.05 % now). The side spacing and alignment were already
as measured.

With an alignment (macOS 27.0.1, `charts/legend-alignments`, 2026-12-27, eight charts,
captured twice with identical pixels): a corner position with an alignment of its own is over
the plot where the alignment says (`.topLeading` with `.bottomTrailing` is at the bottom
trailing corner, `.bottomTrailing` with `.center` in the middle); an overlay likewise; a row
above or below ends at the chart's trailing edge or is centred on the chart's width. All as
ours had them. An overlay's `spacing` is the room it keeps from the plot's edges (20 pt from
the top at 20, where ours kept 8): 0.69 % of pixels before, 0.55 % after (the rest is label antialiasing over the bars).

A trailing overlay row and a side column are placed from estimated label widths and sit up to
2 pt from Swift Charts' here.

## Date axes (macOS 27.0.1, `charts/date-axis`, 2026-12-26)

Eight line charts 257 pt wide over spans from five hours to fourteen years. Before: marks at
every year, month, day or hour by fixed span limits (40 days marked daily, 14 years yearly),
days labelled by number: 1.37 % of pixels. Now 0.17 %.

| Span | Marks | Labels |
|---|---|---|
| 5 hours from 7 AM | hourly | "7 AM" … "11 AM" (the sixth, on the plot's end, dropped) |
| 30 hours from 7 AM | every 12 hours from 7 AM | "7 AM", "7 PM", "7 AM" |
| 3 days from 7 AM | each midnight | "Jan 7", "Jan 8", "Jan 9" |
| 12 days | each Sunday | "Jan 11" ("Jan 18" on the end dropped) |
| 6 weeks | every other Sunday from the week of the start | "Jan 18", "Feb 1" |
| 8 months from 10 November | every two months from November | "Jan", "Mar", "May", "Jul" |
| 3 years | each year | "2024", "2025", "2026" |
| 14 years from May 2012 | every five years from 2012 | "2017", "2022" |

The rule that fits all eight, and the one numeric axes follow (`charts/auto-values`): of a fixed
list of strides the one whose count of marks in the domain is nearest four (the desired count
when one is given), more marks on a tie; the marks run from the start of the unit holding the
domain's start. The list here is 1, 5, 15, 30 minutes; 1, 3, 6, 12 hours; 1, 2 days; 1, 2 weeks;
1, 2, 3, 6 months; 1, 2, 5, 10, 20, 50, 100 years. Of it the measurements show 1 and 12 hours,
1 day, 1 and 2 weeks, 2 months, 1 and 5 years, and that 2 hours is not in it (5 hours would be
marked every two); the rest is filled in by analogy. The hour is written with a narrow
no-break space, as the system's formatter writes it.

A label sits 4 pt after its mark and is dropped when it starts past the plot's end or runs
past the chart's edge: "Jan 9" runs 7 pt past the plot and stays, "2027" would pass the
chart's edge and goes. (Before: any label past the plot's end was dropped.)

Swift Charts takes the marks' calendar from the environment and writes the labels in the
machine's time zone (seen in a first capture with a GMT calendar in the environment: the
marks stood on GMT midnights and read "2023" for 1 January 2024). Ours uses the current
calendar for both; the fixture's dates are wall-clock times in it and keep clear of
daylight-saving changes, so it reads alike in any zone.

Not measured: other locales and calendars, a week's first day other than Sunday, iOS. Minutes,
seconds, years beside months and days, strides, the y axis and units are in the next section.

## Bars on continuous axes (macOS 27.0.1, `charts/continuous-bars`, 2026-12-27)

Nine charts 176 pt wide with hidden axes, captured twice with identical pixels.

| Case | Measured |
|---|---|
| Bars at 2, 4 and 24 whole-number x values | every bar 8 pt wide, centred on its value: the first and last straddle the plot's edges, and the 24 overlap |
| Bars at 0, 0.5, 2, 3 | 8 pt each, whatever the gaps |
| Bars on four dates without a unit | 8 pt each |
| Two bars at each x | stacked, 8 pt |
| `RectangleMark(x:y:)` on two continuous axes | 8 by 8 pt, centred on the point |
| `BarMark(x:yStart:yEnd:)` | 8 pt wide, all four corners rounded |

Ours made a bar 70 % of the smallest gap between values (and half the plot for a bar alone).
With that changed to 8 pt the fixture is 0.07 % off. Not measured: iOS.

Sizes given there (macOS 27.0.1, `charts/continuous-sizes`, 2026-12-27, twelve charts with
hidden axes, captured twice with identical pixels):

| Case | Measured |
|---|---|
| `width: .ratio(0.5)` and `.ratio(1)`, on numbers (even or uneven gaps, one bar alone) and on dates without a unit | no bar at all |
| `width: .inset(2)`, `.inset(10)` | 4 and 20 pt: the inset on each side of the value |
| `width: .fixed(20)` | 20 pt |
| Dates with `unit: .day`, automatic | 70 % of the day's 44 pt (as before) |
| Dates with `unit: .day`, `.ratio(0.5)` | 22 pt: the ratio of the day |
| `RectangleMark(x:y:width:height:)` with ratios | nothing; with `.inset(3)` 6 by 6 pt |

Ours took ratios and insets of the smallest gap between values, and ignored a size given on a
date with a unit: 22.06 % of the picture off, now 0.16 %. A value on a continuous axis has no
span of its own, which fits all of it (a ratio of nothing, an inset around nothing).
More sizes (macOS 27.0.1, `charts/size-forms`, 2026-12-27, nine charts, captured twice,
identical; 1.08 % of pixels before, 0.27 % now):

| Case | Measured | Ours before |
|---|---|---|
| `.inset(-4)` on numbers, `.inset(-6)` on categories | the bar grows by the inset on each side (8 pt wide on a number; bands overlapping their neighbours) | the same |
| Stacked bars over numbers with `.fixed(16)` and `.inset(6)` | each segment the given width | the same |
| Dodged bars over numbers, automatic | two bars side by side in the automatic 8 pt | the same |
| Dodged bars over numbers with `.fixed(10)` | each bar 10 pt wide, centred where its share of the automatic 8 pt is: 4 pt apart, the later over the earlier | 5 pt each, side by side in 10 |
| A band scale with `chartXScale(range:)` inside the plot, past its end, and with a y range | the bands share the range, also past the plot | the same |

Dodged marks with sizes of their own (macOS 27.0.1, `charts/dodge-forms`, 2026-12-27, six
charts of 160 by 100 with three bands of 53.33 pt, captured twice, identical; 11.69 % of
pixels before, 0.67 % now):

| Case | Measured | Ours before |
|---|---|---|
| `BarMark(width: .fixed(8)).position(by:)` on a band scale | the room the bars share stays a bar's 70 % of the band (37.33 pt, two shares of 18.67 pt); each bar is 8 pt in the middle of its share (13.5 to 21.5 and 32 to 40) | the 8 pt were split: two 4 pt bars touching |
| `width: .ratio(0.5)` | half of the share: 9.33 pt (12.5 to 22, 31.5 to 40.5) | half of the band split in two, touching |
| `width: .inset(3)` | the share less 3 pt at each side: 12.67 pt (11 to 23.5, 29.5 to 42.5) | the band less 6 pt split in two |
| `BarMark(height: .fixed(6))` dodged along y | the same across: 6 pt rows in the middles of their shares | two 3 pt rows touching |
| Three dodged series | three shares of 12.44 pt, bars of 70 % (8.7 pt) | the same |
| `PointMark` with `position(by:)` | each point in the middle of its share of the same room (9.33 pt either side of the band's middle for two) | all on the band's middle |

More of the same (macOS 27.0.1, `charts/dodge-spans`, 2026-12-27, eight charts captured
twice, identical; 3.83 % of pixels before, 0.69 % now):

| Case | Measured | Ours before |
|---|---|---|
| Bars dodged on a continuous axis | each 70 % of its share of the automatic extent | the same |
| The same with `width: .ratio(0.5)` | half of each share (2 pt of 4) | nothing drawn |
| The same with `width: .inset(2)` | the share less the insets: nothing where that is 0 | the whole share |
| The same with `span: .fixed(24)` | the room is 24 pt about the value: two 8.4 pt bars 12 pt apart | the span ignored |
| A band axis, `width: .fixed(6)` with `span: .ratio(0.5)`; `span: .inset(6)` | the width given, in the shares of the span | the same |
| `RuleMark(x:yStart:yEnd:)` with `position(by:)` | each rule in the middle of its share, as a point | not moved |
| `LineMark` with `position(by:)` | the line through the middles of its shares (a line with a `series` alone is not moved: `charts/across-forms`) | not moved |

What is left of the 0.69 % is half a point at the edges of the thin bars on the continuous
axis. Not measured: iOS.

What that left (macOS 27.0.1, `charts/dodge-more`, 2026-12-27, four charts captured twice,
identical; 8.40 % of pixels before, 0.32 % now):

| Case | Measured | Ours before |
|---|---|---|
| A continuous axis, `span: .ratio(0.5)` | the bars are not dodged: both at the value, at the automatic extent (8 pt), one over the other | two thin bars side by side |
| The same, `span: .inset(2)` | the span is the insets taken off nothing, 4 pt the other way round: 1.4 pt bars centred a point after the value (the first) and a point before it (the second) | two thin bars side by side, the first before |
| The same, `width: .fixed(4)` with `span: .fixed(24)` | 4 pt bars in the middles of the span's shares, 6 pt before and after the value | the bars next to each other at the value |
| `AreaMark` with `position(by:)` on a band axis | each area through the middles of its shares, as a line: 9.33 pt before and after the middles of 53.33 pt bands | not moved |

More (macOS 27.0.1, `charts/dodge-sides`, 2026-12-28, six charts captured twice, identical;
6.82 % of pixels before, 0.28 % now): dodged marks stack with those of their own group only.
Three bars of one `position(by:)` value at one x reach their sum (0 + 1 + 2 makes the axis
run to 3) beside the other group's bars, with the automatic span, a ratio span and a fixed
one; ours drew them over each other. Two dodged areas with the default stacking each start at
the axis, where ours set the second on the first. A ratio and an inset width in a fixed span
on a continuous axis were as ours drew them. Not measured: bars along x at numbers on y
(a bar with numbers on both axes stands on x), iOS.

Odd marks (macOS 27.0.1, `charts/mark-odds`, 2026-12-27, nine charts, captured twice,
identical; 6.67 % of pixels before, 0.22 % now):

| Case | Measured | Ours before |
|---|---|---|
| Bars dodged along y on category rows | two bars a row, each 70 % of half of 70 % of the row | the same (edges within a quarter point) |
| `position(by:span:)` with `.fixed(30)` | the dodged bars share 30 pt in the band's middle: two 10.5 pt bars 15 pt apart | the span ignored (14.4 pt bars) |
| `position(by:span:)` with `.ratio(0.5)` | half of the 58.67 pt band shared: two 10.3 pt bars | the span ignored |
| `RectangleMark(x:y:)` on numbers | an 8 pt square at each value | the same |
| `.catmullRom(alpha: 2)`, `.cardinal(tension: -0.5)`, `.cardinal(tension: 1.5)` | the curves | the same |
| `.symmetricLog(slopeAtZero: 5)`, values -40...60 | ticks -100, -10, 0, 10, 100; 1 would be 11.4 pt from 0 and has none | ticks at 1 and -1 too |
| `.symmetricLog(slopeAtZero: 0.2)` | the same ticks, 10 is 14 pt from 0 | the same |

A span is `.fixed` points, a `.ratio` of the band or the band less an `.inset` on each side
(the inset form follows the same rule and is not measured). The powers of ten nearest zero
on a symmetric log scale now go while two ticks are nearer than 13 pt (a label's line; the
measurements put the limit between 11.4 and 13.6).

Not measured: iOS (spans on a continuous axis and inset spans are above, `charts/dodge-spans` and `charts/dodge-more`).

A chart's own size (macOS 27.0.1, `charts/chart-sizes`, 2026-12-27, captured twice, identical;
also read from real SwiftUI with a `Layout` that asks its subview): a chart answers what it
is offered on each axis, 100 pt where it is offered nothing and 1 pt at least, whatever it
holds (axes, a legend below or at the side, sectors, an axis title). With `fixedSize()` it is
100 by 100, legend included. Ours answered a canvas's 10 pt and no least size; now the
chart's block has that flexible frame. 0.75 % of pixels with the frame and the band
labels below (the picture before the frame was not recorded; the probes' frames were off).
Not reproduced: a chart in a frame of nothing draws its labels over each other on macOS and
tiny bars in ours. Not measured: iOS.

Band labels without room (macOS 27.0.1, `charts/band-labels`, 2026-12-27, eight charts,
captured twice, identical; 1.53 % of pixels before, 0.01 % since 2026-12-31): a label under a band keeps
to the band's width less 2 pt and is cut short with an ellipsis, on one line (words do not
wrap).

| Bands | Labels | Measured | Ours before |
|---|---|---|---|
| 15 pt | K0...K3 | "…", "K1", "…", "…" ("K1" is 12.4 pt, "K0" 14.1) | whole, over each other |
| 10 pt | K0...K3 | "K" each: the ellipsis (8.9 pt) has no room either, so the start that fits | whole |
| 22.5 pt | Monday, Tuesday, Friday, Sunday | "M…", "T…", "Fr…", "S…" | whole |
| 22.5 pt | ab cd, ef gh, ij kl, mn op | "a…", "ef…", "ij kl", "m…" | whole |
| 50 pt | One long name, Another long one, Short | "One lo…", "Anothe…", "Short" | whole |
| rows (sideways bars), 90 and 200 pt charts | the same names | whole, running out of a narrow chart | the same |

The widths put the 2 pt between 1.1 and 2.6; the clipped names below confirm them. Not measured: labels
given with `AxisValueLabel` options, a rotated label.

How a cut label is drawn (macOS 27.0.1 and iOS 27.2, read off the same goldens on 2026-12-31): as
a line of text is, with no kerning before the ellipsis ("Fr…" is 19.5 pt, not 18.8), starting a whole
number of pixels into the band's room (all nine names agree). In 10 pt bands the name starts at the room's edge
and is clipped 8 pt on, so a sliver of the "0" of "K0" shows.
The plot area's style (macOS 27.0.1, `charts/plot-styles`, 2026-12-27, nine charts, captured
twice, identical; 25.92 % of pixels before with four probe frames off, 0.79 % now, frames
exact):

| Case | Measured | Ours before |
|---|---|---|
| `chartPlotStyle { $0.background(tint) }` | the tint over the plot area only, the grid lines showing through | over the whole chart, labels included |
| the same with an opaque fill | the fill covers the grid lines: the axes are under the plot's view, the marks in it | the grid over the fill |
| `.border(red, width: 2)` | around the plot area | around the chart |
| `.clipShape(Capsule())` | the marks cut, the grid and labels whole | the whole chart cut |
| `.overlay(alignment: .topLeading)` | at the plot's corner | the same place (the plot starts at the chart's corner) |
| `.frame(height: 50)` in a chart offered 100 | the plot 50 pt, the chart 70: the plot and its labels' row | the chart squeezed into 50 |
| `.frame(width: 80)` | the chart 91 pt: the plot and its labels' column | the chart 80 |
| `chartBackground` / `chartOverlay` with `proxy.plotFrame` | at the plot's frame | the same |

A chart with a plot style is now two canvases in a layout (`_ChartPlotLayout`): the axes over
the whole chart and, where the plot is, the styled view holding the marks. The chart's size
is the styled plot's and the axes' room around it. Sector charts keep the style around the
whole chart (not measured). Not measured: a plot style with a legend at a side, padding in a
plot style, axis titles with a sized plot (the titles are measured for the room), iOS.

Effects on marks (macOS 27.0.1, `charts/mark-effects`, 2026-12-27, six charts of bars,
captured twice, identical; 9.08 % of pixels before, 0.19 % now):

| Case | Measured | Ours before |
|---|---|---|
| `.shadow(color:radius:x:y:)` | each bar casts the shadow | none |
| `.blur(radius:)` of 0, 2 and 4 | each bar blurred by its own radius | none |
| `.clipShape(Capsule())` | each bar cut to the shape in its own frame (a square bar is a circle) | none |
| `.zIndex(-1)` on the middle of three overlapping bars | under its neighbours | the same |
| a `LinearGradient` style | across each bar's own box | the same |
| the same with `.alignsMarkStylesWithPlotArea()` | across the plot area: each bar shows its part | across each bar |

The effects are the canvas's filters and clip on the mark's drawing; an aligned style fills
the plot area through the mark's outline. The clip shape and the aligned style are applied
to bars and rectangles (the marks with a frame); shadow and blur to every mark. See "Shadows,
sector tips and repeated modifiers" for the other marks and iOS.

The axes' own styles and scrollable axes at rest (macOS 27.0.1, `charts/axis-styles`,
2026-12-27, nine charts, captured twice, identical; 0.78 % of pixels now; 18.65 % before on
the first six charts, the last three were not compared before):

| Case | Measured | Ours before |
|---|---|---|
| `chartXAxisStyle { $0.background(tint) }`, the same on y | the tint over the plot area: an axis's view is as large as the plot, under the marks | nothing |
| a border on each | around the plot area, the y axis's over the x axis's, bars over both | nothing |
| `chartXAxisStyle { $0.frame(height: 40) }` | a 40 pt view at the plot's top; the x labels are gone and the plot takes their room | the view the same, the labels kept (not reproduced) |
| `chartScrollableAxes(.horizontal)`, `chartXVisibleDomain(length: 4)`, x from 0 to 11 | the axis shows 0 to 4 marked by 1; marks end at the plot's sides (a point on the edge is half), not at its top | the whole domain |
| scrollable, no visible domain: 12, 8 and 21 values | a third of the whole domain (5 of 0...15, 2.67 of 0...8, 6.67 of 0...20) with the whole domain's marks | the whole domain |
| `chartScrollableAxes(.vertical)`, `chartYVisibleDomain(length: 2)`, y from 0 to 3 | the upper end, 1.0 to 3.0 by 0.5; marks end at the plot's top and bottom | the whole domain |

Not reproduced: the label on the lower edge of a vertically scrolled axis is cut by the
edge (ours draws it whole); an axis style's own size. Not implemented: scrolling (the chart
stays at rest), `chartScrollPosition`, scrollable band and date axes (shown whole). Not
measured: iOS.


Axis mark presets and label options (macOS 27.0.1, `charts/label-options`, 2026-12-27, nine
charts of 160 by 105 on numbers 0 to 100, captured twice, identical; 8.46 % of pixels before,
0.40 % now):

| Case | Measured | Ours before |
|---|---|---|
| `AxisMarks(preset: .aligned)` | the x labels centred under their marks, the last one ("100") too; the dashed lines end 4 pt under the plot instead of running through the labels | as automatic |
| `.extended` | the y labels over their lines (middle 12 pt above the line), the lines running on under them to the chart's edge; the label of the top line is left out; x as aligned's lines | as automatic |
| `.inset` | the plot is the whole chart; x labels inside it, their middle 11.75 pt above its bottom, the dashed lines ending 17 pt above it; y labels inside, ending 4 pt from the edge, over their lines | as automatic |
| `AxisValueLabel(orientation: .vertical)` / `.verticalReversed` | the labels turned to read down / up: an x label starts under the plot, its 16 pt box after the mark's spacing, and the block is the longest label; a y label is centred on its line in a 16 pt column | level |
| `horizontalSpacing: 12, verticalSpacing: 12` | the x labels start 12 pt after their marks and 12 pt under the plot (the block is 16 pt and the spacing), the y labels 12 pt from the plot | 4 pt |
| the same with 0 | no room: the block is 16 pt, the labels touch the plot | 4 pt |
| `.automatic` preset, `orientation: .horizontal` | as the default | the same |

A y label over or under its line is drawn as long as its middle is on the plot (macOS 27.0.1 and
iOS 27.2, `charts/label-edges` and `ios/charts/label-edges`, 2026-12-31, fifteen charts of 60 to 97
pt high, two agreeing captures each, and 45 more on a Mac): with its middle on the edge it is kept,
a quarter point past it left out, above and below alike. Ours wanted its whole box on the plot and
left "75" out of charts under 98 pt high. 0.01 % and 0.27 % of pixels.

A label's box is its line and 2 pt (16 pt on a Mac, 17 on an iPhone); the spacings default to
4 pt. On a Mac these charts stand up to half a pixel up or down, by the topmost y label (the rule
for a Mac's pixels, above). The options are followed on continuous axes with the y axis at either side, and on band axes as
below. Not measured: presets and turned labels on date axes, `multiLabelAlignment`.

On an iPhone (iOS 27.2, `ios/charts/label-options`, 2026-12-28, captured twice, identical;
2.36 % of pixels before, 0.96 % now): under `.extended` and `.inset` the y labels stay centred
on their lines and the top one is drawn too. The rest is as on a Mac (until 2026-12-31 ours ended
extended marks' lines at the plot there, wrongly). Turned y labels' column is a point wider
than a Mac's, 21 pt with the spacing (0.80 to 0.22 % on 2026-12-31). Nine more chart fixtures read on an iPhone as
ours drew them, each captured twice: `ios/charts/label-anchors` 0.21 %, `band-label-options`
0.37 %, `label-collisions` 0.13 %, `dodge-more` 0.33 %, `dodge-spans` 0.15 %,
`continuous-sizes` 0.07 %, `more-mark-forms` 0.03 %, `date-forms` 0.02 %, `int-axis` 0.06 %.
A one-off comparison of the other chart fixtures on an iPhone (not kept as goldens; those with
legends need text measurements that are not recorded) found no difference over 0.6 % but
`charts/legend-wraps` (1.55 %; the sixth colour, see `charts/legend-crowded` below).

Labels that do not fit (macOS 27.0.1, `charts/label-collisions`, 2026-12-27; eleven
five-digit x labels on marks 24.6 pt apart): under `.automatic` and `.truncate` each label is
cut short with an ellipsis a point before the next mark ("1…"); under `.disabled` every label
is drawn whole, one over the next; under `.greedy` a label is drawn whole when it starts at
or after the end of the last one drawn, and left out otherwise ("0", "10,000", "30,000",
"50,000", "70,000", "90,000"), and with `minimumSpacing: 24` when it starts 24 pt after that
end ("0", "20,000", "50,000", "80,000"). The marks' lines and ticks stay. Seven y labels
4.7 pt apart are drawn the same under `.automatic` and `.disabled`. Not measured: greedy's
default minimum spacing (between 0 and 18 pt by this fixture; 0 is used), `priority`, band
and date axes, y labels that would be cut, iOS.

Where a label sits against its mark (macOS 27.0.1, `charts/label-anchors`, 2026-12-27, six
charts on continuous axes captured twice, identical; 1.82 % of pixels before, 0.89 % now):

| `AxisValueLabel(...)` | Measured | Ours before |
|---|---|---|
| `anchor: .topLeading` | x labels as without it; a y label hangs below its mark, its middle 12 pt under the line, and one whose middle is below the plot is left out | the anchor ignored |
| `anchor: .bottomTrailing` | the labels are in the plot: an x label ends 4 pt before its mark, its middle 12 pt above the plot's bottom, none left out; a y label is over its line as an inset mark's is. The room outside the plot stays | ignored |
| `anchor: .center` | as without it | the same |
| `centered: true` | an x label is centred in the span to the next mark, the last mark has none; y labels as without it | ignored |
| `offsetsMarks: true`, `false` | as without it (on these continuous axes) | the same |

The bottom trailing chart was half a pixel off until the rule for a Mac's pixels counted the
topmost y label (above), and its y labels half a point too far in: 0.00 % since 2026-12-31. Not measured: the other anchors (ours: nothing),
`centered` and `offsetsMarks` on band and date axes, a leading y axis.

The same on a band axis (macOS 27.0.1, `charts/band-label-options`, 2026-12-27, six charts of
160 by 105 with four bars in 40 pt bands, captured twice, identical; 8.61 % of pixels before,
0.26 % now; `charts/label-options` went from 0.40 % to 0.24 % with the ticks' dashes):

| Case | Measured | Ours before |
|---|---|---|
| `AxisMarks(preset: .aligned)` over categories | the labels centred under their bands and never cut short ("Gamma", 39.8 pt, whole in a 40 pt band where the default cuts it to "Gam…"); the lines end at the plot | cut short |
| `.extended` | as the default, the lines running to the chart's bottom edge | the lines ended at the plot, the plot a quarter point low |
| `.inset` | the plot is the whole chart and the labels are inside it, 24 pt higher than below a plot. The labels' room comes off each band's start, and the bar takes 70 % of what is left; in these 40 pt bands the room (the widest label rounded up and 4 pt: 44 pt) is more than the band, and the bars are 3 pt wide at the start of the next band, the last one cut by the chart's edge | labels below the chart, outside it |
| `AxisValueLabel(orientation: .vertical)` | turned labels centred under their bands; the block is the longest label | level labels in the turned labels' block |
| `verticalSpacing: 12` | the labels 12 pt under the plot | the same |
| sideways bars with `chartYAxis { AxisMarks(preset: .inset) }` | as the default: the labels in the bands' tops | drawn a quarter point low |

An automatic tick's dashes carry on from its grid line's, counted from the plot's top (seen
where the plot's height is not a multiple of the 6 pt pattern). The room inset labels take
is inferred from one case (a 3 pt bar is 70 % of 4.3 pt; 44 pt gives 2.8): whether it is the
widest label's or a constant is not measured, nor inset marks on wider bands, `.verticalReversed`
on a band axis (drawn by the same rule), or a turned label longer than its room.

## Rectangles without a size (macOS 27.0.1, `charts/rectangle-sizes`, 2026-12-27)

Eight charts of 130 × 118 with the axes hidden, captured twice with identical pixels:
`RectangleMark(x:y:)` at values evenly and unevenly spaced, against categories, against
dates, with only a width given, one alone, with automatic domains, and six in a grid.

| Case | Measured |
|---|---|
| A value on a continuous axis, no size | 8 pt along that axis, centred on the value, whatever the gaps between the values (1, 2, 4, 8 and one alone give the same 8 pt) |
| Against a category | 8 pt along the values, 70 % of the band along the categories (20.65 pt of 29.5) |
| Against dates | 8 pt, as numbers |
| Only a width given (10 pt) | 10 × 8 pt |
| A value at the end of its domain | the rectangle is drawn whole, half of it past the plot (and past the chart's frame: 548 to 556 in a chart ending at 552) |

Ours drew all of this already (the note that said 70 % of the smallest gap was stale): 0.02 %
of pixels, the rest half-pixel edges. Tier A exact. Not measured: iOS.

## Legends with more in them (macOS 27.0.1, `charts/legend-wraps`, 2026-12-27)

Seven charts of 288 × 90, captured twice with identical pixels. Before 20.47 % of pixels off
(12.83 % from the bars above), now 0.89 %.

| Case | Measured | Ours before |
|---|---|---|
| Nine series | seven colours, then blue and green again | twelve colours |
| Nine entries below or above | rows of eight and one, 8 pt apart | the same |
| Six long names below | three rows of two; the plot keeps what is left (nothing here) | the same |
| Nine entries at the trailing side of a 90 pt chart | columns of four, four and one: rows 16 pt high and 8 apart, a new column 8 pt after the widest entry where the next row does not fit | one column of nine, taller than the chart |
| Six long names at the leading side | columns of four and two | one column |
| Colours by one value and symbols by another | one row: the colours' entries as dots, then the symbols' in the plain blue | the colours only |
| Colours and `symbolSize(by:)` | one row: the colours' entries, then the sizes' circles; the row is as high as the largest | the sizes in a row of their own |

Legends with line styles of other values are in `charts/legend-mixes`, below. Not measured:
a side legend's columns when the chart's height is not fixed.

## Crowded legends, the sixth colour and size scales from zero (macOS 27.0.1 and iOS 27.2, 2026-12-30)

`charts/legend-crowded` and `charts/symbol-sizes` with their `ios/` twins, and `ios/charts/legend-wraps`,
`legend-mixes`, `legend-scales` and `legend-sides`: two agreeing captures each.

| Case | Measured | Ours before |
|---|---|---|
| The sixth series colour | teal: (0, 195, 208), in the dark (0, 210, 224), the same on both systems | cyan |
| A legend above or below that leaves the plot no room | the axes keep their room and the plot 1 pt; what does not fit runs past the chart's bottom, a legend above staying at the top | the plot vanished, the overflow was shared by top and bottom |
| `symbolSize(by:)` without a range | the domain takes in zero: nothing at 0, 1200 at the greatest value (10 of 10 to 20 is 600), the same on both systems | 32 at the least value |
| `chartSymbolSizeScale(range:)` | the domain is the data's own | the same |
| The sizes in the legend | round values whose steps are 1, 2 or 5 times a power of ten, or 2.5 times one from 25 up; they share their decimal places (20.0, 20.5, 21.0) | about four steps |

Fitted, not derived: which step a legend takes. Three steps over the domain come first, then four,
two and five, and of two equal ones the step that reaches less far. That gives all 72 domains
read from Swift Charts' own pictures. Those 72 were read on macOS only; on iOS the same steps are
checked by the charts of `ios/charts/symbol-sizes` and `ios/charts/legend-scales`.

The gap between the plot and a legend above or below is 5.68 pt on a Mac when none is given
(charts of 90, 100, 101, 143 and 156 pt without axes, all the same; a given spacing is exact).
Ours had 5.5. `charts/line`, `legend-mixes`, `legend-scales`, `line-symbols` and `dark/charts` are
now at 0.00 %, `line-symbol-forms` 0.15 to 0.01 %, `scale-ranges` 0.32 to 0.07 %, `plot-axes` 0.33 to
0.14 %, `plot-axes-more` 0.62 to 0.19 %.

Of pixels, before and after the rows of the table: `charts/legend-wraps` 0.77 to 0.10 % (0.00 % with the gap), `charts/legend-mixes` 0.42 to 0.40 % (0.00 %),
`ios/charts/legend-wraps` 1.50 to 0.02 %, `ios/charts/legend-mixes` 0.13 to 0.11 %. New:
`legend-crowded` 0.00 % (iOS 0.01 %), `symbol-sizes` 0.19 % (iOS 0.15 %), `ios/charts/legend-scales`
0.06 %, `ios/charts/legend-sides` 0.32 %. Not measured: a crowded legend at a side, size scales with
negative values.

## Legends of several scales, and symbols on lines (macOS 27.0.1, `charts/legend-mixes` and `charts/line-symbols`, 2026-12-27)

Two fixtures of four charts each, 288 pt wide, each captured twice with identical pixels.

| Case | Measured | Ours before |
|---|---|---|
| Colours by one value, line styles by another | one row: the colours' dots, then the styles' strokes in the plain blue | the same |
| Colours, symbols and line styles of three values | colours, symbols, line styles, in that order | the same |
| A legend that wraps | rows break by the entries' own widths; then every column is as wide as its widest entry ("A" over "attic" is as wide as "attic"; "A" over a 41 pt circle and "40" likewise). A first row widened that way runs past the chart's edge (10 pt here) and the chart is not widened or moved for it | each row packed by itself |
| `symbol(by:)` on lines | circle, square, triangle, diamond, pentagon, then the circle again (nine lines) | the points' order (circle, cross, triangle, plus …) |
| The same value on lines and points of one chart | the lines take their five, the points the points' seven; the legend shows the lines' | one order for both |
| A symbol on a line: circle, square, triangle, diamond, pentagon | an outline: 2 pt of the line's colour inside the symbol's edge (an 8 pt circle has a 4 pt hole, a 14.3 pt one a 10.3 pt hole), and the line is not drawn inside it: the hole is clear, not white | filled |
| A cross given to a line | filled, over the line | the same |
| The lines' symbols in the legend | filled | the same |
| The pentagon | 9 pt wide and 8.6 pt high in the 8 pt box, its bounds centred | 7.6 pt wide, its centre in the middle |

Ours now: `charts/legend-mixes` 0.47 % of pixels (4.89 % before), `charts/line-symbols` 1.81 %
(2.49 % before), `charts/legend-wraps` 0.89 to 0.82 %. Tier A exact for both.

What was left in `charts/line-symbols` came from the gap between plot and legend, 5.68 pt and not
5.5 (below): the plot's bottom edge is that much higher. With it the picture is exact (1.29 to
0.00 %).

Those cases (macOS 27.0.1, `charts/line-symbol-forms`, 2026-12-28, four charts captured
twice, identical): a plus and an asterisk given to a line are filled, a pentagon is an
outline; a symbol scale of the chart's own gives lines the outlines of its shapes (a plus
filled) and the legend the filled ones; another line runs through a line's symbol, drawn over
it; `symbol` on an area draws nothing. Ours did all four already: 0.24 % of pixels.
Not measured: iOS.

## Areas and rectangles, more forms (macOS 27.0.1, `charts/more-mark-forms`, 2026-12-27)

Nine charts with hidden axes, captured twice with identical pixels. Before 1.25 % of pixels
off, now 0.17 %.

| Case | Measured | Ours before |
|---|---|---|
| An area over four categories, and over four dates | from the first band's centre to the last's; from the first date to the last | the same |
| A range area (`yStart`, `yEnd`) under `.catmullRom` | both edges curved | the same |
| `AreaMark(xStart:xEnd:y:)` under `.monotone` | both edges curved along y: the method's curve with the axes exchanged | the upper edge curved along x, the lower straight |
| Three stacked series, the middle one without a value at one x | the middle series joins its neighbours straight across the gap; the series above still sits on the sum at each of its own points | the same |
| `RectangleMark(x: category, yStart:yEnd:)` | 70 % of the band, square corners | corners rounded by 2 pt, as a bar's |
| The same with `width: .ratio(0.5)` | half the band, square | rounded |
| `RectangleMark` on two categories, `width: .inset(6)`, `height: .ratio(0.4)` | the band less 6 pt a side, 40 % of the row | the same |
| Rules with annotations: `.top` leading, `.trailing` bottom, `.bottom` trailing on a rule between two x values, an overlay at the top | against the rule's centre line, aligned to its ends | the same |

Not measured: iOS. Steps across y and areas over categories with a `series` are in
`charts/across-forms`, below.

Interpolation across y (macOS 27.0.1, `charts/across-forms`, 2026-12-27, twelve charts
captured twice, identical; 8.95 % of pixels before, 0.00 % now):

| Case | Measured | Ours before |
|---|---|---|
| `AreaMark(xStart:xEnd:y:)`, linear, monotone, Catmull-Rom, cardinal | curved along y, both edges | the same |
| The same with `.stepStart`, `.stepEnd` | the steps stay steps along x: between two points an edge keeps the first point's x up to the second's y (`.stepStart`) or takes the second's x at once (`.stepEnd`) | stepped along y, so the two were each other's |
| The same with `.stepCenter` | each edge turns at the middle between the two x values | turned at the middle between the two y values |
| `LineMark` with `.stepCenter` through points whose x goes back and forth | from each middle straight to the next: no run out to a point and back | a spur out to every point where x turns |
| `AreaMark` and `LineMark` over categories with `series:` (linear, monotone, stepped) | one area or line a series, stacked, through the bands' middles | the same |

## Axis values and scales, more forms (macOS 27.0.1, `charts/axis-value-forms`, 2026-12-26)

Ten charts of 136 × 100, captured twice with identical pixels. Before 1.85 % of pixels off,
now 0.25 %.

| Case | Measured | Ours before |
|---|---|---|
| A log y scale over 2 to 8 | the domain grows to 1...10, marks at both | the same |
| `chartYScale(domain: 20...80, type: .log)` | no marks, no labels, and no label column: the plot takes the chart's width | a linear scale's marks 20, 40, 60, 80 |
| `.automatic(minimumStride: 5)`, `.automatic(minimumStride: 10, desiredCount: 3)` over 3 to 22 | 0, 10, 20, 30 and 0, 20, 40 | the same |
| `.automatic(roundUpperBound: false)` over 3 to 22 | marks 0 to 20 by 5, the domain ending at 22 | the same |
| `.automatic(roundLowerBound: false)` without zero, 13 to 22 | marks 14 to 22 by 2, the domain starting at 13 | the same |
| `.stride(by: 0.5)` | "0", "0.5", "1.0", "1.5", "2.0" | "1", "2" |
| `.stride(by: 2.5)` | marks at 0, 2.5, 5, 7.5, 10 written "0", "2", "5", "8", "10" | "2.5", "7.5" |
| `chartXScale(domain: .automatic(reversed: true))` | each label before its mark, ending 4 pt from it; the last value's label hangs out of the chart's leading edge, none is dropped | labels after their marks |
| A date y scale with `.automatic(reversed: true)` | upwards: 2024 at the bottom | the same |

A stride's labels take the decimal places a stride under 1 is written with (one for 0.5, two
for 0.25: "0.25", "0.50", "0.75", measured in `charts/number-mixes`) and none for a stride of 1
or more (2.5), halves going to the even digit. Not measured: a log domain inside a decade on the x axis (the same rule), a
reversed x axis with dates or with labels long enough to meet, iOS.

## Whose weeks a date axis marks (macOS 27.0.1, `charts/week-calendar`, 2026-12-27)

Three charts of 18 December to 12 January, captured twice, identical. The weekly marks start on
the first weekday of the environment's calendar: under a Gregorian calendar starting on Monday
they are 22 and 29 December and 5 January, on Saturday 20 and 27 December and 3 January, on
Sunday 21 and 28 December and 4 January. Ours read `Calendar.current`, so the marks followed
the host (a Linux container starting on Monday gave Mondays whatever the view said). The
scale now carries the environment's calendar (`_Scale.calendar`); outside a view it is a
Gregorian calendar starting on Sunday. Tier A exact, Tier C 0.25 %. Also measured, not in the
fixture: under a British locale with the calendar left alone the weeks stay the calendar's and
the labels read "21 Dec 2025" (measured in `charts/locale-dates`, below). Not measured: iOS.

### Dates under a British locale (macOS 27.0.1, `charts/locale-dates`, 2026-12-27)

Eight charts under the fixed calendar with the environment's locale `en_GB`, captured twice,
identical. Before 1.42 % of pixels, now 0.09 %.

| Marks | US English | British English |
|---|---|---|
| Minutes | 7:05 AM | 07:05 |
| Seconds | 7:00:20 AM | 07:00:20 |
| Hours | 10 AM, 1 PM | 10, 13 (and 07) |
| Days | Jan 7 | 7 Jan |
| Weeks across a new year | Dec 21, 2025 | 21 Dec 2025 |
| Months | Dec 2025 | Dec 2025 |

The chart reads the environment's locale (`_writesDayFirst`); only `en_GB` is written this
way. Not measured: any other locale (ours writes them as the US does, month names in
English), a 12-hour setting on a British system, iOS.

### Small forms (macOS 27.0.1, `charts/small-forms`, 2026-12-27)

Fifteen charts, captured twice, identical. Before 1.38 % of pixels, now 0.33 %.

| Case | Measured | Ours before |
|---|---|---|
| `lineStyle(by:)` with five values, `symbol(by:)` with eight | the fourth and fifth line styles and the eight symbols (the pentagon among them) as ours had them | the same |
| Given y values -2, 0, 11, 24 on a fixed 0...22 | the values outside the domain have neither a line nor a label, but the labels' column is as wide as their labels need | drawn outside the plot |
| Given x values 0, 2.9, 3.2 on 0...3 | 3.2 has no mark; the label at 2.9 is dropped (its middle is past the plot) | the label at 2.9 cut to an ellipsis |
| Given values 0, 0.5, 1, 1.5, 2 | "0", "0.5", "1.0", "1.5", "2.0": the decimal places of the least gap, the zero bare | "0.5", "1", "1.5", "2" |
| 0.25 and 1.75; 1.5 and 2.5; 0, 1.5, 3; 0, 5.5, 11, 16.5; 0.5, 10.25, 20 | "0", "2"; "2", "2"; "0", "2"; "0", "6", "11", "16"; "0", "10", "20": no decimals when the least gap is 1 or more, halves to the even digit | every decimal written |
| Labels between marks 19.7 pt apart | a label ends a point before the next mark: "1.0" (14.8 pt) is "1…", "0.5" is "…" alone | "1.0" whole, "0…" |
| A mark on the end of a y axis beside one 2 below it, a leading y axis | as ours (the labels overlap) | the same |

Not measured: a single given value's decimals (ours writes them all), given values on a log
scale, the same on iOS.

### The calendar in fixtures and tests (2026-12-27)

Every chart fixture that plots dates sets the environment's calendar, time zone and locale to
one calendar (`ChartFixtures.fixedCalendar`: Gregorian, weeks from Sunday, US English), and the
chart tests make their models with the same kind, so nothing compared follows the host's week
or locale. Recaptured with the pin: `charts/date-axis`, `date-forms`, `week-calendar` and
`axis-value-forms` are pixel for pixel the committed goldens. The time zone stays the host's on
purpose. Captured with a GMT calendar and time zone on a host six hours behind, Swift Charts
kept the marks where the GMT calendar puts them but wrote their labels in the system's zone
(the mark at 1 January 2024 read "2023", "Jan" read "Dec"): so labels are written in the
system's zone here too (`labelCalendar` in `_ChartModel.finish`), and a zone other than the
host's in a fixture would make its labels depend on the host. With the host's zone the dates,
the marks and the labels agree anywhere. The whole chart now reads its dates in the
environment's calendar (unit starts, strides, bars of a calendar unit), where it read
`Calendar.current`.

## A given mark's label at the plot's end (macOS 27.0.1, `charts/label-overflow`, 2026-12-27)

Eight charts from 10 November marked with `.stride(by: .month)`, ending on 11 to 18 February,
captured twice, identical; eight more ending on 3 to 10 February were captured once and are not
in the fixture. A label of a mark given with `AxisMarks` is kept while its middle is over the
plot, and then drawn whole, hanging out of the chart: "Feb 2026" (52 pt) is dropped when it
starts 23.6 pt before the plot's end (and in all eight of the earlier ends) and kept when it
starts 26.1 pt before it. Ours kept every such label. Tier A exact, Tier C 0.05 %; the figure
before was not recorded (one chart of the eight differed). Not measured: the same on the y
axis, a label wider than the plot, iOS.

### Daylight saving in the date fixtures (2026-12-27)

The fixtures' dates are made in the host's time zone (see the calendar note above), so a range
that holds a US daylight saving change is an hour shorter or longer on a Mac in a US zone than
in UTC. No hour, day or week chart holds one (all are in January 2026, the weeks 6 January to
17 February, the charts across a year's end 18 December to 12 January). `charts/date-forms`'
month stride and month bars held 8 March and 2 November and were moved clear (to 5 March;
December and February) and recaptured twice. Two charts of `charts/date-axis` cannot be moved
clear, since standard time lasts four months: eight months from 10 November (marks up to
0.014 pt apart between a US zone and UTC) and fourteen years from 1 May 2012 (0.002 pt), both by
arithmetic, with no stride, label or probe frame affected. The spans of several years from 20
December have both ends and every mark in standard time, so the changes between cancel.

## More date axes (macOS 27.0.1, `charts/date-forms`, 2026-12-26)

Ten charts 257 pt wide, captured twice with identical pixels. Before 8.23 % of pixels off,
now 0.37 % (the same after two ranges were moved clear of daylight saving changes and
recaptured on 2026-12-27).

| Case | Measured | Ours before |
|---|---|---|
| 20 minutes from 7:00 | every 5 minutes: "7:00 AM", "7:05 AM", "7:10 AM", "7:15 AM" | "7 AM", "7:05", "7:10" |
| 90 minutes from 7:10 | every 30 minutes from the domain's start: "7:10 AM", "7:40 AM", "8:10 AM" | "7:10", "7:40" |
| 40 seconds from 7:00:05 | every 15 seconds: "7:00:05 AM", "7:00:20 AM", "7:00:35 AM" | no marks |
| 18 December to 12 January | each Sunday, with the year: "Dec 21, 20…", "Dec 28, 20…", "Jan 4, 2026" | "Dec 21" |
| `.stride(by: .day)` over five days | "Jan 6" … "Jan 10" | the same |
| `.stride(by: .month)`, 10 November to 5 March (to 20 March until 2026-12-27) | "Dec 2025", "Jan 2026", "Feb 2026"; March's mark has no label (to 20 March it had one, running 5.5 pt past the chart: see `charts/label-overflow`) | "Dec", "Jan", "Feb" |
| `.stride(by: .hour, count: 4)` | "7 AM", "11 AM", "3 PM" | the same |
| Dates on the y axis | they run downwards: 2024 at the top, 2027 at the bottom | upwards |
| Bars with `unit: .day` on 6, 7, 8 and 10 January | the axis runs from the 6th to the 11th, each bar 70 % of its day, marks every other day | the axis ended on the 10th: the last bar was outside |
| Bars with `unit: .month`, December and February (November to March with February absent until 2026-12-27) | the axis runs to 1 March, a mark each month with the year, January's place empty | the bars stacked: their place was the day's number, 1 |

The rules taken from it: seconds join the list of strides (1, 5, 15, 30; 15 is measured, the
rest by analogy); a mark by the minute or the second writes the whole time and "AM"; marks that
fall in more than one year carry it (the eight-month span of `charts/date-axis` has all its
marks in 2026 and none does); a label ends at the next mark at the latest, cut short with an
ellipsis ("Dec 21, 2025" needs 69 pt and has 68); marks given with `AxisMarks` keep a label that
runs past the chart's edge, where the default marks drop it; a date with a unit spans the unit,
in the domain and as a stack's place; a date scale on y is turned over, like a category scale.

Not measured: `chartYScale(domain: .automatic(reversed: true))` on a date axis (ours turns it
upwards again), hours or minutes across a year's end, a label cut short on a numeric axis (the
same rule is applied), the labels' truncation under a custom label format, units on lines and
points, iOS.

## Bar corners (macOS 27.0.1, `charts/bar-corners`, 2026-12-26)

Four charts. Before: every bar with `cornerRadius(_:)` rounded its own value end, and a bar or
rectangle between two given values only one end: 0.64 % of pixels. Now 0.56 %, the rest
antialiasing along dashes and text; the outlines agree.

- A bar on its own rounds its value end by its radius, up or down, sideways too; zero is
  square; the circular style gives the same outline at this size.
- In a stack only the outer end is rounded, by the radius of the bar that holds it (or by the
  2 pt default when that bar has none); bars inside meet square whatever their radius.
- A radius past half the bar's width stops at half (a 20 pt bar under 30 ends in a half
  circle); a bar shorter than its radius stops at its height.
- A bar between two given values (`yStart:yEnd:`) and a `RectangleMark` round all four
  corners.

### Stacks that are not plain (macOS 27.0.1, `charts/stack-corners`, 2026-12-28)

Six charts, captured twice with identical pixels. 7.36 % of pixels off before, 0.94 % now;
Tier A exact.

| Case | Measured | Ours before |
|---|---|---|
| A centred stack with radii | both outer ends rounded, the bars inside square | the same |
| A normalized stack | the top end rounded, by the top bar's radius or the 2 pt default | the same |
| A bar alone at its place with `stacking: .center` | centred on zero (3 runs from −1.5 to 1.5), both ends rounded; sideways too | from zero to its value, one end rounded |
| A bar alone with `stacking: .normalized` | reaches 100 | its own value on an axis to 100 |
| Gains and losses at one place | each side's outer end rounded by its last bar's radius; the ends at zero square | the same |
| `cornerRadius(20, style: .continuous)` on a 37 pt bar | a half circle, as the circular style | the same |
| `stacking: .unstacked` | every bar from zero with its own rounded end, later bars over earlier | the same |

Left, measured and not reproduced: in the two charts whose labels run from −4 to 4 Apple's
vertical grid lines and labels sit 0.25 pt right of ours at the same pitch (53 pt), on whole
pixels where ours fall between two; the chart to 100 agrees.

Not measured: radii on area or range bars over a date axis, iOS.

## Interpolation and hidden axes (macOS 27.0.1, `charts/interpolation`, 2026-12-26)

Nine charts with both axes hidden: one series through seven points uneven in x, as lines by
each method and as areas by three. Before: 9.84 % of pixels (measured with a peak of 6, the
golden has 6.3); now 0.00 %.

- `monotone` is a monotone cubic in x with Steffen's slopes: flat between two equal
  neighbours, never past a point's value. It was a Catmull-Rom spline with halved tangents.
- `catmullRom` is centripetal (alpha 0.5); `cardinal` is the cardinal spline of tension 0,
  which overshoots more next to a long span. Both were the cardinal one.
- Both splines leave their first point and reach their last with no tangent (the first
  control point is the first point itself). Read off the golden: Apple's cardinal curve at
  x = 0.3 is at 2.58 in the data's units, 2.51 with a tangent towards the neighbour.
- The steps were right: `stepStart` changes value at the earlier point, `stepEnd` at the
  later, `stepCenter` half way.
- A hidden axis does not round its scale's domain out to a step: x runs 0...9 and y 0...6.3
  here, zero still included. We rounded to 0...10 and 0...8.
- A canvas draws from the pixel grid but at its own size: these charts are 129.33 pt tall
  and scale to 129.33 (20.53 pt a unit in every row), where ours scaled to the 129 or 129.5
  between the rounded edges. That was the last 0.55 %; `charts/legend-scales`,
  `charts/scale-ranges` and `charts/stacking-signs` gained from it too (0.70 to 0.68, 0.52
  to 0.49, 1.57 to 1.35 %), no fixture lost.

`charts/interpolation-parameters` (six line charts, two captures agreeing, 0.00 % of pixels):
`catmullRom(alpha:)` at 0 (the uniform spline, the cardinal one of tension 0), 0.25 and 1
(chordal) weighs the neighbours by their distances to the power alpha;
`cardinal(tension:)` at 0.3, 0.7 and 1 scales the tangents by one less the tension, straight
segments at 1. `InterpolationMethod` is a struct with these two functions, as Swift Charts
has it.

Not measured: alphas above 1 and tensions outside 0...1, interpolation across y (`AreaMark`
with x values per y), a hidden axis on a date or log scale, a canvas of fractional width
(only heights here), what a canvas clips to at a fractional size (ours clips to the rounded
edges).

## Sideways bands and bar edges (macOS 27.0.1, `charts/sideways-bands`, 2026-12-26)

Five charts of bars along x with three or two categories along y, 70 to 190 pt tall, two
captures agreeing. Read off the golden's pixels:

| Band | Bar, from the band's top | Thickness |
|---|---|---|
| 16.67 pt (chart 70 pt) | 17.2 to 19.4, past the band's end | 2.2 (0.7 x 3.33 = 2.33 less the edge effect below) |
| 26.67 pt (100 pt) | 21.0 to 25.56 | 4.56 (0.7 x 6.67 = 4.67 less the edge effect) |
| 40 pt (140 pt, and 100 pt with two) | 23 to 37 | 14 |
| 56.67 pt (190 pt) | 25.5 to 51.17 | 25.67 |

- The label takes 20 pt of the band's top and the bar is 70 % of the rest, centred in it, as
  before. In a band shorter than 20 pt the bar is 70 % of the overshoot, centred where the
  leftover would be, which is under the band's own end. We drew a hairline there.
- A bar's edge between pixels: a bar that shares its stack with another, and one alone that is
  no thicker than three times its corner radius, cover the edge pixel by the square of its share (a
  third of a pixel reads 11 %, two thirds 44 %), as a fill inside a clip of the same outline
  gives. Any other covers it by the share. The limit was found on 2026-12-31 (until then every
  sideways bar was squared here): bars of 2.3 to 30.3 pt along either axis change at 6 pt, those
  with radii of 1, 3 and 5 pt at 3, 9 and 15, and those with no radius are never squared, on
  macOS 27.0.1 and iOS 27.2. A thin bar's round corners are covered by the share
  (`charts/repeated-modifiers`), and bars of exactly 6 pt count as thin (`charts/dodge-forms`). Not
  measured: bars between two given values, and shared stacks with another radius.
  Checked over the earlier goldens by filling each kind both ways: `charts/bar` reads 0.00 % plain and 0.93 % clipped; `charts/scales` 0.60 %
  plain and 0.02 % clipped. Ours clips those two kinds, the clip running past the
  bar's square ends.

Pixels differing, before and after: `charts/sideways-bands` 0.39 % (measured after the band
rule, before the edge rule; not measured before both) to 0.21 %, `charts/stacking-signs`
1.35 to 0.27 %, `charts/legend-corners` 1.05 to 0.26 %, `charts/legend-sides` 1.19 to 0.61 %,
`charts/scales` 0.60 to 0.02 %, `charts/stacking` 0.62 to 0.22 %, `charts/int-axis` 0.09 to
0.04 %. `charts/bar-corners` went from 0.56 to 0.59 %.

Grid lines, read off the same golden: a line a third of a point off the pixel grid covers
one pixel at 22 % and the next at 4 %, and one on a whole point two pixels at 13 % each. That
is a line half a point wide at 26 %, a tick's width and colour, not the 1 pt at 13 % we drew
(the two agree only on whole points). With it: `charts/auto-values` 0.26 to 0.12 %,
`charts/date-axis` 0.17 to 0.11 %, `charts/int-axis` 0.04 to 0.00 %, `charts/legend-scales`
0.68 to 0.41 %, `charts/line` 0.50 to 0.33 %, `charts/scale-ranges` 0.49 to 0.32 %,
`charts/scale-types` 0.43 to 0.25 %, `charts/stacking-signs` 0.27 to 0.20 %, and smaller
gains in three more. `charts/bar-corners` went from 0.59 to 0.68 %: in its two upper charts
Apple's plot (lines and bars alike) sits a quarter of a point further right than ours, which
the wider line half hid. That offset is not explained and not reproduced.

Not measured:
why the two kinds of bar differ, dodged bars, bars with a width of their own in these bands,
iOS.

## Where a y axis of names stands (macOS 27.0.1 and iOS 27.2, `charts/trailing-names`, 2026-12-30)

Twelve charts (cells, bars, points, ticks, presets, thin rows, no x axis), and the same as
`ios/charts/trailing-names`, each captured twice, the captures agree. 0.29 % and 0.37 % of pixels.
Ours gave names sent to the trailing side a column and centred them on their bands, unmeasured.

| Marks | Apple's |
|---|---|
| `AxisMarks(position: .trailing)`, `preset: .inset` too | no column: the plot keeps the chart's width and the names stand 4 pt past it, outside the chart's frame, at the height they have inside the bands; bars and cells still keep below the 20 pt block |
| `preset: .extended` | a column as wide as the widest name and 4 pt, bars at 70 % of their band, names at the column's outer edge and centred on their bands; the lines run on to the chart's edge |
| `preset: .aligned` | the same column, the names ending 4 pt before the plot's edge at their side: at the leading side in the column, at the trailing side inside the plot, under the bars |
| No position | the leading side |
| `AxisTick()` | 4 pt off the plot at the names' side, and the tick runs into the plot |
| On an iPhone | the same across; the names centred on their bands' upper edges |

A Mac moves a chart with a column of names down or up to where the first name's 14 pt line starts on
a whole pixel. That was read from one height and predicted right for 20 more charts (3 to 7
names, 95 to 188 pt high, extended and aligned). Open: on an iPhone the names of an automatic axis
whose marks are given in parts (`AxisGridLine`, `AxisTick`, `AxisValueLabel`) are cut short ("No…"),
ours are whole; an iPhone's aligned names stand half a pixel higher than ours. Not measured:
such axes together with titles, and ticks beside a column of names.

## The plot beside its labels and over its bands (macOS 27.0.1, `charts/label-columns`, 2026-12-26)

Eight charts 304 pt wide, two captures agreeing; grid line centres read off the golden.
0.29 % of pixels differ.

| Chart | Plot, from the chart's leading edge | Label column |
|---|---|---|
| labels of one digit, two bands | 0 to 292 | 12 |
| three digits | 0 to 278 | 26 |
| four digits ("4,000") | 0 to 269 | 35 |
| a minus sign ("-2") | 0 to 288 | 16 |
| three bands, four bands | 0 to 292, lines every 97.33 and 73 | 12 |
| five bands | -0.20 to 291.80, lines every 58.40 | 12 |
| seven bands | 0.14 to 292.14, lines every 41.71 | 12 |

The column widths are ours already (the widest label rounded up, and 4). Not reproduced:
with five and seven bands Apple's whole plot, lines and bars, sits a fifth of a point before
and a seventh after where the widths put it, and in `charts/bar-corners` a quarter of a point
after with four bands of 63 pt and a twelfth after with three of 85.33. Two, three and four
bands here sit exactly. No rule found: it is not the band's half or the bar's edge rounded to
a point or a pixel. Ours puts the plot at the chart's edge in every case.

## Areas in their forms (macOS 27.0.1, `charts/area-forms`, 2026-12-26)

Twelve small charts of two series, axes and legends hidden, captured twice (the captures
agree): areas stacked the four ways (standard, normalized, centred, unstacked), a range between
two values, monotone, Catmull-Rom and stepped areas in a stack, a line and points over an area,
an area across x, values on both sides of zero, a gradient fill.

Nine drew as Swift Charts does already, to the pixel. The three stacks with an interpolation
method did not: SwiftUI's upper area sits on the curve (or the steps) of the area under it, and
ours filled down to straight lines between the lower area's points, leaving white slivers
under a curve and triangles under steps (2.5 to 7.9 % of those cells). The lower edge is now
the same kind of curve through the lower points, walked back from the last one; walked back, a
step at a span's start is a step at its end. Ours: 0.90 % of the picture's pixels before,
0.00 % after.

Not measured: the same on iOS. Areas across x under a curve, range areas with a method, areas
over categories and dates and stacks with gaps are in `charts/more-mark-forms`, below.

## Points, rules, rectangles and range bars (macOS 27.0.1, `charts/mark-forms`, 2026-12-26)

Twelve small charts, axes and legends hidden, captured twice (the captures agree): points
(plain, by `symbolSize`, two series), rules (at x values, dashed at y values, spans along x,
thick spans along y), rectangles (between four values, one to a pair of categories, of a fixed
size at a value), bars between two x values on category rows, and bars between two y values of
a fixed width.

Seven drew as Swift Charts does, to the pixel or within a few edge pixels. Three did not
(6.98 % of the picture):

- `RectangleMark(x:y:)` on two category axes is a heat map's cell: 70 % of its band along both
  axes, square-cornered. Ours drew a bar from the plot's floor with the bar's rounded end.
- `RectangleMark(x:y:width:height:)` at values on continuous axes is a rectangle of those
  dimensions centred on the point, cut off at the plot's edge. Ours drew a bar down to zero.
- Bars on category rows with the y axis hidden are 70 % of their rows. Ours still kept the
  20 pt block a row's label takes at its top, and in rows shorter than that drew hairlines.
  With no labels there is no block.

Now 0.43 %. What is left, measured and not reproduced: the marks of a band axis sit a
constant fraction of a pixel from where the bands' arithmetic puts them, the same for every
mark of the chart: the six bars +0.125 pt down (tops at 3.0, 22.17, 41.33 … for 2.875,
22.04 …), the cells +0.2 pt along x and −0.125 pt along y. In all three the first mark's
leading edge lands on a whole pixel (5.75 px → 6, 17.6 → 18, 17.25 → 17) and the others keep
their exact pitch from it. That rule does not explain the offsets measured on
`charts/label-columns` (two, three and four bands sit exactly, where it would move two bands
by 0.1 pt), so it is not applied. Also left: the largest points' edges (0.58 % of that cell).

Automatic rectangle sizes on continuous axes are in `charts/rectangle-sizes`, below. Not
measured: the same on iOS. Rectangles on a category and a range, their ratio and inset sizes
and rules with annotations are in `charts/more-mark-forms`, below.

## Plots (macOS 27.0.1, `charts/plots`, 2026-12-26)

Twelve charts without axes: `PointPlot`, `LinePlot`, `BarPlot` (stacked and with
`position(by:)`), `AreaPlot`, `RulePlot`, `RectanglePlot`, `SectorPlot` over one collection,
and four function plots (a line, an area under a curve, a band between two, a parametric
line). Captured twice, the captures agree. Pixels 6.31 % before, 0.56 % now (limit 3 %).

| Rule | Value |
|---|---|
| A plot and the `ForEach` of its marks | the same picture on Apple's: 0 pixels apart for points, lines, bars, dodged bars, areas, rules, rectangles and sectors (a scratch capture of the marks, not kept as a golden) |
| `AreaMark` / `AreaPlot` with `series:` | the series stack (the second from 5 to 7 over the first's 2 to 5); ours drew them from zero, one over the other |
| `position(by:)` on bars | the bar's 70 % of the band is divided among the values and each bar takes 70 % of its share: two bars in a 58.67 pt band are 14.4 pt wide and 6.2 pt apart (12 to 26.5 and 32.5 to 47 at 2x); ours filled the shares, 20.5 pt each and touching |
| `opacity` by key path, `symbolSize` by key path, `foregroundStyle(by:)` | as the marks' modifiers (no change needed) |

On iPhone the same twelve charts are `ios/charts/plots`.

Which marks stack (macOS 27.0.1 and iOS 27.2, scratch charts, two runs each, 2026-12-30):
marks share a place when their values are equal, however close others are. Bars of 3 at 1 and
at 1 + 1e-15 reach 3, two at 1 reach 6. Ours compared the values as they are written, to two
decimals, and piled 1.004 on 1. The areas of functions never stack, with a series or beside
area marks: each fills from zero, the later over the earlier. Ours stacked them.

Function plots at the ends of their domain, and without one (macOS 27.0.1 and iOS 27.2,
`charts/function-ends` and `ios/charts/function-ends`, 2026-12-30, nine charts, each captured
twice, the captures agree):

| Rule | Value |
|---|---|
| The automatic scale | is read from 0.0128183 to 0.9960251 of the domain, not from its ends, so a curve that is steep there runs past the plot: eˣ over 0 to 4 sets the scale at 3.984. The two fractions are read off the domains Swift Charts answers, not explained. A parametric plot's x follows too |
| No domain, beside marks with numbers | the function runs over the finished x axis: 0 to 60 beside points at 3 and 47, −25 to 50 beside −13 and 47, 0 to 6 beside a function over 1 to 6; with the axes hidden 0 to 9 beside 2 and 9 |
| No domain, a fixed x scale | over that scale |
| No domain, alone | −10 to 10 |

`charts/function-ends` 0.40 % and `ios/charts/function-ends` 0.02 % of pixels;
`charts/plots` 0.25 to 0.19 %, `ios/charts/plots` 0.15 to 0.06 %. Open: some functions alone
get a range of their own (sin −3π to 3π without axes, exp(−x²) −2 to 2) where ours keep −10 to
10; a constant function's y scale follows x (0 to 3 for a function of 7 over 0 to 3) where ours
reads the constant.

With their axes and legends (macOS 27.0.1, `charts/plot-axes`, 2026-12-27, six charts
captured twice, identical): `PointPlot`, `LinePlot`, `BarPlot` and `AreaPlot` over a
collection and the function and parametric `LinePlot` give the chart the domains, marks,
labels and legend entries the same marks would; ours matched as it was (0.33 % of pixels,
the six charts' frames exact). 

The other plots with theirs (macOS 27.0.1, `charts/plot-axes-more`, 2026-12-28, six charts
captured twice, identical): bars with `position(by:)`, a sector plot with its legend, an area
under a function and a band between two were as ours drew them. Two were not. Rules at y
values alone have no x axis: no labels, no vertical grid lines, and the plot runs down to
where the labels would end (ours marked x at 0, 0.5 and 1). Rectangles over categories on
both axes sit under the y labels written inside the bands, as sideways bars do: 70 % of the
band less the label's 20 pt. 5.53 % of pixels before, 0.62 % now. The axis is left out only
for rules; a chart of other marks with no value along an axis keeps it (not measured), as
does one given a domain. Not measured: rules at x values alone (the same rule is applied to
the y axis), iOS.

## Annotations (macOS 27.0.1, `charts/annotations`, `charts/annotation-domains`, 2026-12-26)

Annotations are small coloured rectangles (one `Text`), so their places read from the pixels;
they have no frames of their own. Both fixtures captured twice, the captures agree.
`charts/annotations` 1.32 % before, 0.32 % now; `charts/annotation-domains` 0.72 %.

| Rule | Value |
|---|---|
| Outside positions | the spacing (4 pt unless given) from the mark's frame; `automatic` is `top` for bars up, down and sideways, for points, rules and rectangles (as before) |
| `overlay` | centred, or the spacing inside each edge the alignment names (4 pt in from a bar's top leading corner); ours was flush |
| A rule's frame | its centre line, whatever its width: a 6 pt rule's annotation at `top` with no spacing ends on the line's middle; ours used the stroke's bounds, 1 pt off for a 2 pt rule |
| `LineMark` and `AreaMark` | every mark's annotations sit at the series' first point: a line's at the point, an area's against the point's drop to the lower edge (overlay at its middle); ours used the whole path's bounds |
| `SectorMark`, `overlay` | on the sector's middle angle, 62 % of the way from the inner radius to the outer (0.618 since 2026-12-30: 36.5 of 58.75 for a pie, 46.5 for half, 53.1 for three quarters, 35.8 between 17 and 47); ours used the middle of the bounding box |
| Order | a mark's annotations are drawn with the mark: a later mark covers them |
| `fit` / `fit(to:)` | the annotation moves back inside along that axis (a 30 pt one trailing the last bar ends on the edge; one above a bar at the top of a fixed domain lies over the bar) |
| Left to itself | drawn where it falls, outside the chart too, when the axis is a band or its domain is given; an automatic domain is widened until it fits: bars to 6 in 98 pt with a 6 pt annotation 4 pt above get an axis to 8, with a 24 pt one to 10; a 10 pt annotation over points at 0 and 2 makes the x axis −2 to 4; with the axes hidden the domain is not rounded and the first point sits half the annotation's width in |
| A point, for that | counts as its centre: 24 pt above a point at 6 gives an axis to 8 (not 10) and the annotation is drawn 2.5 pt past the plot |
| The plot, after widening | keeps the place its first labels gave it: an axis that becomes 0, 5, 10 keeps the column of its one-digit labels |
| `padScale` with a fixed domain | changes nothing |

Measured and not reproduced: with the axes hidden the last point of the line sits 5.5 pt in
where the first sits 5 (ours 5 and 5). Not measured: annotations below bars with an automatic
domain (Apple's makes the axis −5 to 10, but its two captures differed in the plot's width, so
the case is not in the fixture), a sector's other positions, an overlay's inset with a
spacing given, `fit` against a plot smaller than the chart (the axes were hidden), iOS. Open:
the chart proxy (`chartOverlay`, `chartBackground`) is made without the annotations' sizes and
does not see a widened domain.

## On an iPhone (iOS 27.2, `ios/charts/bar`, `ios/charts/line`, `ios/charts/titles`, 2026-12-28)

The first charts captured on the simulator, each twice with identical pixels.

| What | iOS 27.2 | Ours before |
|---|---|---|
| Axis labels and legend text | the Mac's 11 pt, not 12 | 12 pt |
| The x labels' room | a point more than the Mac's: the plot of `ios/charts/bar` ends at 171 pt where `charts/bar`'s ends at 172 (a 15 pt line and 2 pt where the Mac has 14 and 2) | half a point less than the Mac's |
| A legend's row | 16.5 pt (16 on a Mac), the entry centred in it, and 5.94 pt between a legend above or below and the plot where the Mac has 5.68 (see the legends below; first read as a 17 pt row) | 16 pt |
| The default axis title | 11 pt in a 17 pt strip: the second caption style, whose line is 16.5 pt, counted in whole points | 12 pt, its line and 2 pt |
| A `title2` title above | 33 pt (its 32.5 pt line); a `caption2` title at the leading side 17 pt | the line and 2 pt |
| A framed title of 24 pt | 24 pt, as on a Mac | the same |
| The grid's and ticks' dashes | 2 pt on, 2 off (3 and 3 on a Mac) | 3 and 3 |

Ours now: bar 3.38 to 0.00 % of pixels, line 4.72 to 0.35 %, titles 4.97 to 0.06 %. The series
of `ios/charts/line` are named "Apple" and "Banana", strings the iOS text metrics already
hold.

More of them (`ios/charts/marks`, `ios/charts/dates`, captured twice, identical): an area
under a rule with the x axis hidden, sideways bars over categories with the labels inside the
bands, a pie and a ring, and date axes across years, days and hours follow the Mac's rules
with the differences above: 0.77 % and 0.02 % of pixels.

In the dark (`ios/dark/charts` on iOS 27.2, `dark/charts` on macOS 27.0.1, 2026-12-28, each
captured twice, identical): labels and legend text are the secondary label colour ((235, 235, 245)
at 60 % on an iPhone, white at 55 % on a Mac), the grid the same colours at 15 % and 12 %, the series the dark
system colours, as ours drew them. A mark without a series is the system's dark blue
(0, 145, 255) on an iPhone, where ours kept (0, 122, 255); on a Mac it keeps (0, 122, 255)
in the dark too. Ours: 0.26 % and 0.22 % of pixels.

Legends, bands, stacks, scales and symbols (`ios/charts/legends`, `ios/charts/sideways-bands`,
`ios/charts/stacking`, `ios/charts/scales`, `ios/charts/symbols`, 2026-12-28, each captured
twice, identical):

- A legend's row is the text's 13.5 pt line and 3 pt, 16.5 pt: entries down a side are
  24.5 pt apart (25 on a Mac, 16 and 8). A legend below with a spacing of 20 leaves the plot
  half a point more than a 17 pt row would. With no spacing given the plot of a 90 pt chart
  ends a sixteenth of a point lower than 16.5 and 5.5 pt leave it (its last line covers its
  two pixels 22 to 37 where a line on the half point covers them 29 to 29), and the x labels
  are a pixel lower than under a plot on whole points: ours takes 5.9375 pt for the default
  spacing and sets the x labels' top down to the next pixel. `ios/charts/line` went from
  0.35 to 0.00 % and `ios/dark/charts` from 0.26 to 0.00 % with it.
- A band's label inside the plot (bars along x over categories) is centred on the band's
  first line, so the first one stands half over the plot's top edge, where a Mac draws it
  5 pt under the line; it takes 20.5 pt of the band where a Mac's takes 20, the bar 70 % of
  the rest as there (a 29 pt band's bar is 5.95 pt, from 21.8 pt down). The same in bands of
  16.5, 26.5, 39.75 and 56.5 pt. `ios/charts/marks` went from 0.77 to 0.10 % with it.
- Stacking methods, scale types, position ranges and symbols follow the Mac's rules.

Ours: legends 1.50 to 0.83 %, sideways-bands 0.40 %, stacking 0.77 to 0.46 %, scales 0.02 %,
symbols 0.68 to 0.57 %.

The sixteenth of a point is read from one chart height.

Legends over the plot and bars' edges (`ios/charts/legend-corners`, `ios/charts/legend-overlays`,
2026-12-28, each captured twice, identical): a legend over the plot has a point less room at the plot's trailing end
than on a Mac: at the top trailing corner it is 9 pt from the edge, and centred it is half a
point to the leading side; the leading and vertical places are the Mac's. An upright bar that
shares its stack covers an edge pixel by its share, as a bar alone does, where a Mac covers
it by the square (a sideways bar is as on a Mac). Ours: the ten charts as one fixture 0.88 to
0.25 % (now two: legend-corners 0.18 %, legend-overlays 0.31 %), legends 0.83 to 0.23 %,
stacking 0.46 to 0.12 %.

Twelve more of the Mac's fixtures drawn on the simulator, the same views, nothing changed
for them (each captured twice, identical; frames exact): `ios/charts/area-forms` 0.00 % of
pixels, `band-labels` 0.69 %, `bar-corners` 0.20 %, `continuous-bars` 0.06 %, `dodge-forms`
0.01 %, `interpolation` 0.04 %, `plot-axes` 0.19 %, `plots` 0.15 %, `sector-corners` 0.24 %,
`stack-corners` 0.24 %, `stacking-signs` 0.35 %, `tick-forms` 0.02 %.

Since 2026-12-31 `band-labels` is 0.24 %, `bar-corners` 0.08 % and `stack-corners` 0.18 % (cut names
and thin bars' edges, above).

Not measured on an iPhone: annotations, a larger Dynamic Type size.

## Shadows, sector tips and repeated modifiers (macOS 27.0.1 and iOS 27.2, 2026-12-29)

`charts/mark-shadows`, `charts/sector-tips`, `charts/repeated-modifiers`, `charts/chart-foreground`
and their `ios/` twins, and `ios/charts/mark-effects`: two agreeing captures each, the same rules on
both systems.

| Case | Measured | Ours before |
|---|---|---|
| A shadow on a line, an area, points, sectors, rules and bars | as wide as a view's of its radius | half as wide on a Mac, as a canvas's |
| A mark with `opacity` and `shadow`, in either order | a shadow as faint as the mark, seen through it | the mark over its shadow, faded together |
| `clipShape` and `shadow`, in either order | the cut mark's shadow | the shadow cut too |
| A shadow, then a blur, and the other way round; two shadows; two blurs | each works on what is before it | one of each, the shadow first |
| A pie's sector of exactly half a turn with an `angularInset` | one straight edge | a bulge to the centre |
| A sector of more than half a turn | the tip is an arc of the inset's radius round the centre (gaps of 3 to 120 degrees, macOS) | the tip at the centre |
| A whole turn with an inset or corners | a whole disc or ring | a gap at the top |
| `foregroundStyle` (a style or by a value), `opacity`, `cornerRadius`, `lineStyle`, `interpolationMethod`, `symbol`, `symbolSize`, `clipShape`, `position(by:)`, `zIndex`, `alignsMarkStylesWithPlotArea` given twice, on the mark or on a `Plot` round it | the one nearest the mark | the outermost; opacities multiplied |
| `offset` given twice | their sum | the same |
| A mark without a style in a chart with `foregroundStyle` or `accentColor` | that colour, the first if both are given | the system accent |
| The same in a chart with `tint` | not the tint, unless the mark asks for `.tint` | the same |

Pixels of ours, macOS and iOS: mark-shadows 0.10 % (2.98 before) and 0.07 % (2.97), sector-tips 1.01 %
(the whole outline, by less than a pixel) and 0.27 %, repeated-modifiers 0.05 % and 0.00 %,
chart-foreground 0.00 % on both, mark-effects 0.16 % (0.19) and 0.10 %.

The marks of a vectorized plot follow the same rule: a key path's opacity, style or symbol size wins
over a plain one after it (macOS). Not measured: `position` and `zIndex` given twice on iOS, a `foregroundStyle(_:)` and a `foregroundStyle(by:)` together in the legend,
accessibility modifiers given twice (ours: the outermost), a gradient round a chart as its foreground
style (ours: the accent).

The colours of `ios/charts/` (2026-12-29): a mark without a series is the system's tint, (0, 136, 255)
and in the dark (0, 145, 255); grid lines and ticks are the tertiary label's colour, on both systems
and in both appearances. The seven series colours are UIColor's own on iOS 27.2, light and dark. More
than fifteen fixtures had areas 5 to 31 levels off; none has now.
