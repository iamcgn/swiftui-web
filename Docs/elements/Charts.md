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
| `foregroundStyle(by:)` with the palette and a legend, `foregroundStyle(_:)` (colours, gradients through the canvas), `opacity`, `cornerRadius`, `lineStyle`, `interpolationMethod` (linear, steps, Catmull-Rom; monotone and cardinal as Catmull-Rom), `symbol`, `symbolSize`, `position(by:)` (dodged bars), `offset`, `zIndex` | implemented |
| `annotation(position:alignment:spacing:content:)` | implemented: the view is a canvas symbol placed against the mark's frame (overflow resolution accepted) |
| Stacking: bars and areas sharing a position stack by their series (positives up, negatives down), by `MarkStackingMethod` (`standard`, `normalized`, `center`, `unstacked`) | implemented as measured (`charts/stacking`, below) |
| `chartXAxis` / `chartYAxis` (`.hidden`, `AxisMarks` with `values:` automatic, `.stride(by:)`, explicit values, calendar strides; `AxisGridLine`, `AxisTick`, `AxisValueLabel` plain, fixed text, `format:`, custom content; `AxisMarks(format:values:)`; `position: .leading`; marks per value) | implemented (ticks are not drawn: Swift Charts' default ticks are invisible on macOS; custom tick strokes are ignored) |
| `chartXScale` / `chartYScale(domain:)` (numbers, dates, categories), `chartForegroundStyleScale` (mapping, range, domain + range), `chartSymbolScale` | implemented |
| `chartLegend(.hidden)`, `chartLegend(position:)` (bottom, top, leading, trailing) | implemented |
| `chartXAxisLabel` / `chartYAxisLabel` | implemented (approximate: the x title centred below the labels, the y title above the axis column) |
| `chartPlotStyle`, `chartOverlay`, `chartBackground` with `ChartProxy` (`plotSize`, `plotFrame` / `plotAreaFrame` as an `Anchor<CGRect>` read with `GeometryProxy`'s subscript, `position(forX:)`, `position(forY:)`, `value(atX:)`, `value(atY:)`) | implemented (the proxy's geometry estimates label widths at 0.56 em) |
| `Plot { }`; `mask { }` (the mask's marks drawn in the masked content's style, at their own opacity); `RectangleMark(xStart:xEnd:)` and `(yStart:yEnd:)` across the whole plot | implemented |
| `symbol(_:)` with an app's own `ChartSymbolShape` (scaled so its `perceptualUnitRect` fills the symbol), `symbol { view }` and `symbol(view)` (the view centred on the point, a canvas symbol) | implemented |
| `chartForegroundStyleScale(range: Gradient)` (numeric series by value across the gradient, others evenly in order, mixed in sRGB), mappings keyed by any `Plottable`, `Decimal` values, `NumberBins`, `DateBins` (calendar units or a time interval; `thresholds`) | implemented |
| `AxisMarkValues.automatic(desiredCount:)` and `automatic(minimumStride:desiredCount:roundLowerBound:roundUpperBound:)` (marks at least the stride apart, an integer or fractional stride; a bound left unrounded stays at the data), `chartXScale` / `chartYScale(domain: .automatic(includesZero: false))` (a numeric scale fitted to the data), `AxisMarks` content with `if` / `switch` / loops, `AxisMarkPreset.inset`, `foregroundStyle` on grid lines, ticks and labels (colours) | implemented (`inset` is drawn as the default; `font` and `offset` on axis marks accepted) |
| `chartXScale` / `chartYScale(range: .plotDimension(...))` | accepted, the padding is not applied |
| Temporal axes: the domain is the data's extent; ticks at years, months, days or hours by the span, labelled "2026", "Jan", "12", "3 PM" | implemented (approximate: Swift Charts' label formats vary with the span) |
| `chartScrollableAxes`, `chartXSelection`, `chartGesture`, `chartXVisibleDomain`, the accessibility modifiers, `clipShape`, `shadow`, `blur` on marks | accepted, no effect |
| `SectorMark`: pies and donuts, each sector a share of the angles' sum clockwise from the top, its outer radius as a ratio of the plot's radius, points or an inset, its inner radius the same against the outer one, neighbours twice the angular inset apart, no axes or grid | implemented (rounded sector corners and `ChartProxy.angle(forValue:)` open) |
| `AxisTick(centered:length:stroke:)` with `.foregroundStyle` | implemented as measured (`charts/ticks`, below); the default x marks run their dashed line on through the labels' block, the default y marks draw no tick (`charts/bar`, `charts/stacking`) |
| `MapKit`-style `chartPlotStyle` gestures, log scales, `MarkStackingMethod` other than standard, label collision handling beyond dropping the one past the plot's end | missing |

## The measurements (macOS 27, `charts/*` goldens)

- The chart fills its proposal; axis labels are 11 pt (`subheadline`; 12 on iOS) secondary
  text. The y axis sits trailing: a column `ceil(widest label) + 4` wide, each label 4 pt after
  the plot's edge, centred on its tick (the top one spills above the plot). The x axis takes
  the label's line height (14 in the engines) + 6 below the plot, the label's top 5 below it.
- A nominal x axis is bands in order of appearance: labels centred under the band, dashed
  vertical grid lines (1 pt primary at 13 %, 3 on 3 off from the plot's top) at every band
  edge; bars are 70 % of the band, centred; lines, points and areas use the band centres.
- A quantitative axis includes zero, takes four intervals (one per 60 pt past 240) and a step
  of 1, 2, 2.5 or 5 × 10ⁿ, the smallest at least the raw interval (0…90 → 0, 25, 50, 75, 100);
  horizontal grid lines are solid. Quantitative x labels are leading-aligned 4 pt after their
  tick and a label past the plot's end is dropped.
- A nominal y axis runs top to bottom. With `AxisMarks(position: .leading)` its labels sit
  inside the band (4 in, 5 down) and the bar takes 70 % of what is left below a 20 pt block.
- Marks without a series paint Swift Charts' blue (0, 122, 255); series take the system
  colours in order (blue, green, orange, purple, red, cyan, yellow, pink, brown, indigo, mint,
  teal). Lines are 2 pt with round caps and joins, points 8 pt circles (symbol area 16π),
  rules 2 pt with round caps, areas solid. `cornerRadius` rounds the value end only.
- The legend is a row 8 below the chart: 8 pt swatches, 5 before their text, entries 8 apart.
- An annotation at `.top` sits 4 above the mark's frame (a rule's stroke bounds), aligned by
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
| `AxisTick()` as it comes | half a point wide, black at 26 % (twice the grid line's 13 %, over half its width); on the x axis dashed 3 on, 3 off from the plot's edge through the labels' block, on the y axis a solid 4 pt |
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
Not measured: which ends a stacked bar rounds when `cornerRadius` is set (ours rounds each bar's
value end, as before).

## Sectors (macOS 27.0.1, Swift Charts, `charts/sectors`, 2026-12-25)

Six 136 pt charts of five shares (40, 25, 15, 12, 8), captured twice with identical frames and
pixels: a pie, a pie with `angularInset: 3`, a donut (`innerRadius: .ratio(0.6)`, inset 1.5),
`innerRadius: .fixed(30)` with `outerRadius: .inset(12)`, and two with `cornerRadius`.

| Case | Measured |
|---|---|
| Angles, radii, insets | as drawn before: ours matched Apple's outlines in the first four charts without a change |
| `cornerRadius(6)` on a donut with an inset | all four corners of each sector are rounded: a circle of that radius touching the edge and the arc, outside and inside |
| `cornerRadius(8)` on a pie | the two outer corners are rounded; the tip at the centre stays a point, and neighbours still meet along their edges |

Ours against the picture: 1.18 % of pixels (1.32 % with square corners), the rest being the
antialiased seams between colours. `cornerRadius` with the circular style draws the same pixels as the default continuous one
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
and any inset in full: 5.27 % of the picture off, now 1.32 %, the rest being the seams between
colours as in `charts/sectors` (1.16 %).

Not measured: whether the two caps follow the sector's own outer radius or the plot's when
`outerRadius` is set (ours uses the sector's), and the cap on a donut's inner corners on its
own (ours gives them the outer corners' cap).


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
edge: 13.46 % of pixels off, now 0.10 %. Not measured: two titles of different heights or
spacings on one edge (ours uses the first title's strip), and a pair at the trailing side or in
a corner.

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
pixels. Not measured: a range given in points (accepted without effect), log scales inside one
decade (ours marks a linear scale's ticks), `slopeAtZero` other than the default, a reversed
fixed domain, date scales under a type, and scale types on the colour and size scales.

## Symbol size and line style scales (macOS 27.0.1, `charts/symbol-scales`, 2026-12-25)

Six charts of nine points or three lines, captured twice with identical frames and pixels.

| Case | Measured |
|---|---|
| `symbolSize(by:)`, weights 1 to 36 | the area is linear in the value: 32 at the least value, about 1200 at the greatest (circles 6.4 and 39 pt across), the same in a 288 × 108 and a 160 × 70 chart |
| `chartSymbolSizeScale(range: 10...400)` | 10 at the data's least value (1, not 0) and 400 at its greatest |
| `chartSymbolSizeScale(domain: 0...72, range: 10...400)` | 10 + 390 · value / 72 |
| `lineStyle(by:)`, three values | a line for each value in the same colour: solid, 4 on 4 off, 8 on 4 off, all 2 pt with round caps |
| `chartLineStyleScale([...])` | each value's own `StrokeStyle`, as given |
| Order | the marks paint over the axis labels: a large symbol hides the label behind it |

Ours: 0.01 % of pixels. Not measured: the legends these scales add (none is drawn), the fourth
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
| the legend's rows | 16 pt high, 21.5 pt in all below the plot's block for one row, entries 8 pt apart with 5 pt between swatch and label; entries that do not fit start a new row 8 pt below |
| `lineStyle(by:)` | an entry per value: a 16 pt stroke of the value's style (2 pt, round caps, the dashes starting at its leading end), in the mark colour or, where `foregroundStyle(by:)` names the same values, in each one's colour |
| `symbolSize(by:)` | a row of circles for the round values that span the domain in about four steps (10, 20, 30, 40 for weights of 1 to 36), each of its value's area on the size scale, values past the domain's ends included and those of no area left out; the row is as high as its largest circle |
| `symbol(by:)` | each value takes the next of seven symbols, circle, cross, triangle, plus, square, asterisk, diamond, then the circle again; the legend shows each value's symbol, in its colour where the colour names the same values |
| the symbols in an 8 pt box | the square 7.5 pt with soft corners; the triangle and diamond 9 pt wide; the cross, plus and asterisk of bars 2.5 to 3 pt thick with soft ends, the plus and asterisk 9 pt across |

Before, `symbol(by:)` drew circles for every value, a chart without a colour scale had no
legend, and the legend sat 1.5 pt lower in a 13 pt row (7.04 % of this picture off, now 1.18 %;
`charts/line` went from 1.46 % to 0.50 %).

Open, seen in this picture: an axis of whole-number values (`Int`) is marked at whole numbers
by Swift Charts (0, 1, 2) where ours marks halves; the symbols' soft corners are approximate
(the triangle's and diamond's are square in ours). Not measured: a chart with two legends of
different values (ours stacks the size row under the entries), `chartLegend(spacing:)`, the
pentagon, and the legend on the leading, trailing and top sides with rows that wrap.

## The legend's places (macOS 27.0.1, `charts/legend-sides`, 2026-12-25)

Seven 288 × 90 charts of two series, captured twice with identical frames and pixels.

| What | Swift Charts |
|---|---|
| `position: .top` | the row above the plot's block, at the leading end, the same 21.5 pt as below |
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
kept for it), whole-number (`Int`) data, which Swift Charts marks at whole numbers only, and
scales other than linear.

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

Not measured: a corner position with an alignment given (ours takes the alignment). A
trailing overlay row and a side column are placed from estimated label widths and sit up to
2 pt from Swift Charts' here.

