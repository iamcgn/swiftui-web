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

Not measured: a tick's default colour and line width (ours uses the grid line's colour at 1 pt),
`.label` and `.longestLabel` on the x axis (ours runs through the labels' block), the
`extendPastBy:` forms (ours adds the length, and that much room on the y axis), and a
fixed-length x tick without labels (ours takes its length as room).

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

Not measured: stacks mixing positive and negative values under `normalized` and `center` (ours
takes shares of the sum of magnitudes, and centres one stack), horizontal stacks (the same code
along x), and which ends a stacked bar rounds when `cornerRadius` is set (ours rounds each
bar's value end, as before).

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
antialiased seams between colours. Not measured: how the radius gives way on a sector too
narrow or a ring too thin for it (ours shrinks it to fit), and `cornerRadius` with a
`RoundedCornerStyle`.

