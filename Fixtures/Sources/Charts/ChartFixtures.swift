// Swift Charts fixtures (sw-frameworks, Docs/elements/Charts.md): the marks apps reach for first
// with the default axes and legend, measured against Apple's Charts on macOS. The harness
// builds these against the real framework; the web build against `Sources/Charts`.
import SwiftUI
import FixtureKit
#if canImport(Charts)
import Charts

public enum ChartFixtures {
    struct Sale: Identifiable {
        let id = UUID()
        let month: String
        let amount: Double
        let kind: String
    }

    static let sales: [Sale] = [
        Sale(month: "Jan", amount: 42, kind: "Online"), Sale(month: "Feb", amount: 58, kind: "Online"),
        Sale(month: "Mar", amount: 35, kind: "Online"), Sale(month: "Apr", amount: 71, kind: "Online"),
        Sale(month: "May", amount: 64, kind: "Online"), Sale(month: "Jun", amount: 90, kind: "Online"),
    ]

    static let stores: [Sale] = [
        Sale(month: "Jan", amount: 30, kind: "Store"), Sale(month: "Feb", amount: 25, kind: "Store"),
        Sale(month: "Mar", amount: 48, kind: "Store"), Sale(month: "Apr", amount: 40, kind: "Store"),
        Sale(month: "May", amount: 52, kind: "Store"), Sale(month: "Jun", amount: 45, kind: "Store"),
    ]

    /// Bars over a nominal x axis and the default quantitative y axis on the trailing edge.
    public static let bar = Fixture("charts/bar", size: CGSize(width: 320, height: 240)) {
        Chart(sales) { sale in
            BarMark(x: .value("Month", sale.month), y: .value("Sales", sale.amount))
        }
        .padding(16)
        .probe("chart")
    }

    /// Two line series coloured by their kind with points, and the legend the series make.
    public static let line = Fixture("charts/line", size: CGSize(width: 320, height: 240)) {
        Chart(sales + stores) { sale in
            LineMark(x: .value("Month", sale.month), y: .value("Sales", sale.amount))
                .foregroundStyle(by: .value("Kind", sale.kind))
            PointMark(x: .value("Month", sale.month), y: .value("Sales", sale.amount))
                .foregroundStyle(by: .value("Kind", sale.kind))
        }
        .padding(16)
        .probe("chart")
    }

    /// An area, a rule at the average with an annotation, the x axis hidden.
    public static let area = Fixture("charts/area", size: CGSize(width: 320, height: 240)) {
        Chart {
            ForEach(sales) { sale in
                AreaMark(x: .value("Month", sale.month), y: .value("Sales", sale.amount))
            }
            RuleMark(y: .value("Average", 60))
                .foregroundStyle(.red)
                .annotation(position: .top, alignment: .leading) {
                    Text("Average").font(.caption).foregroundStyle(.red)
                }
        }
        .chartXAxis(.hidden)
        .padding(16)
        .probe("chart")
    }

    /// Horizontal bars with rounded corners, a fixed x domain, the y axis leading and the legend hidden.
    public static let scales = Fixture("charts/scales", size: CGSize(width: 320, height: 240)) {
        Chart(stores) { sale in
            BarMark(x: .value("Sales", sale.amount), y: .value("Month", sale.month))
                .foregroundStyle(by: .value("Kind", sale.kind))
                .cornerRadius(4)
        }
        .chartXScale(domain: 0...100)
        .chartYAxis { AxisMarks(position: .leading) }
        .chartLegend(.hidden)
        .padding(16)
        .probe("chart")
    }

    /// Axis ticks on their own, so their place, length and stroke can be read from the picture:
    /// fixed-length coloured ticks without grid lines on a quantitative and a nominal axis,
    /// ticks asked to centre on their band and not to, ticks as long as their label, and
    /// automatic ticks without and with labels.
    public static let ticks = Fixture("charts/ticks", size: CGSize(width: 320, height: 468)) {
        VStack(spacing: 12) {
            Chart(sales) { sale in
                BarMark(x: .value("Month", sale.month), y: .value("Sales", sale.amount))
            }
            .chartYScale(domain: 0...100)
            .chartXAxis {
                AxisMarks {
                    AxisTick(centered: true, length: 8, stroke: StrokeStyle(lineWidth: 2)).foregroundStyle(.red)
                    AxisValueLabel()
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading, values: [0, 50, 100]) {
                    AxisTick(length: 8, stroke: StrokeStyle(lineWidth: 2)).foregroundStyle(.green)
                    AxisValueLabel()
                }
            }
            .probe("fixed")
            Chart(sales) { sale in
                BarMark(x: .value("Month", sale.month), y: .value("Sales", sale.amount))
            }
            .chartYScale(domain: 0...100)
            .chartXAxis {
                AxisMarks {
                    AxisTick(centered: false, length: 6, stroke: StrokeStyle(lineWidth: 2)).foregroundStyle(.red)
                    AxisValueLabel()
                }
            }
            .chartYAxis {
                AxisMarks(values: [0, 50, 100]) {
                    AxisTick(length: .label, stroke: StrokeStyle(lineWidth: 2)).foregroundStyle(.green)
                    AxisValueLabel()
                }
            }
            .probe("label")
            Chart(sales) { sale in
                BarMark(x: .value("Month", sale.month), y: .value("Sales", sale.amount))
            }
            .chartYScale(domain: 0...100)
            .chartXAxis {
                AxisMarks {
                    AxisTick(stroke: StrokeStyle(lineWidth: 2)).foregroundStyle(.red)
                }
            }
            .chartYAxis {
                AxisMarks(values: [0, 50, 100]) {
                    AxisTick(stroke: StrokeStyle(lineWidth: 2)).foregroundStyle(.green)
                }
            }
            .probe("automatic")
            Chart(sales) { sale in
                BarMark(x: .value("Month", sale.month), y: .value("Sales", sale.amount))
            }
            .chartYScale(domain: 0...100)
            .chartXAxis {
                AxisMarks {
                    AxisTick(stroke: StrokeStyle(lineWidth: 2)).foregroundStyle(.red)
                    AxisValueLabel()
                }
            }
            .chartYAxis {
                AxisMarks(values: [0, 50, 100]) {
                    AxisTick(stroke: StrokeStyle(lineWidth: 2)).foregroundStyle(.green)
                    AxisValueLabel()
                }
            }
            .probe("automaticLabels")
        }
        .padding(16)
    }

    /// Two series of bars at each month under one stacking method (`charts/stacking`).
    struct StackedBars: View {
        let name: String
        let stacking: MarkStackingMethod

        var body: some View {
            Chart(ChartFixtures.sales + ChartFixtures.stores) { sale in
                BarMark(x: .value("Month", sale.month), y: .value("Sales", sale.amount), stacking: stacking)
                    .foregroundStyle(by: .value("Kind", sale.kind))
            }
            .chartLegend(.hidden)
            .probe(name)
        }
    }

    /// Two area series under one stacking method (`charts/stacking`).
    struct StackedAreas: View {
        let name: String
        let stacking: MarkStackingMethod

        var body: some View {
            Chart(ChartFixtures.sales + ChartFixtures.stores) { sale in
                AreaMark(x: .value("Month", sale.month), y: .value("Sales", sale.amount), stacking: stacking)
                    .foregroundStyle(by: .value("Kind", sale.kind))
            }
            .chartLegend(.hidden)
            .probe(name)
        }
    }

    /// The four stacking methods on bars, and the two that move an area's baseline: standard
    /// sums, normalized shares of each total, centred stacks and unstacked marks from zero.
    public static let stacking = Fixture("charts/stacking", size: CGSize(width: 320, height: 668)) {
        VStack(spacing: 12) {
            StackedBars(name: "standard", stacking: .standard)
            StackedBars(name: "normalized", stacking: .normalized)
            StackedBars(name: "center", stacking: .center)
            StackedBars(name: "unstacked", stacking: .unstacked)
            StackedAreas(name: "areaNormalized", stacking: .normalized)
            StackedAreas(name: "areaCenter", stacking: .center)
        }
        .padding(16)
    }

    /// The shares the sector charts draw: five slices of 40, 25, 15, 12 and 8.
    struct Share: Identifiable {
        let name: String
        let amount: Double
        var id: String { name }
    }

    static let shares = [Share(name: "A", amount: 40), Share(name: "B", amount: 25), Share(name: "C", amount: 15), Share(name: "D", amount: 12), Share(name: "E", amount: 8)]

    /// One 136 pt sector chart without its legend (`charts/sectors`).
    struct SectorChart: View {
        let name: String
        var inner: MarkDimension = .automatic
        var outer: MarkDimension = .automatic
        var inset: CGFloat?
        var radius: CGFloat?
        var style: RoundedCornerStyle = .continuous

        var body: some View {
            Chart(ChartFixtures.shares) { share in
                if let radius {
                    SectorMark(angle: .value("Amount", share.amount), innerRadius: inner, outerRadius: outer, angularInset: inset)
                        .cornerRadius(radius, style: style)
                        .foregroundStyle(by: .value("Name", share.name))
                } else {
                    SectorMark(angle: .value("Amount", share.amount), innerRadius: inner, outerRadius: outer, angularInset: inset)
                        .foregroundStyle(by: .value("Name", share.name))
                }
            }
            .chartLegend(.hidden)
            .frame(width: 136, height: 136)
            .probe(name)
        }
    }

    /// Pies and donuts: plain, with an angular inset, with inner radii by ratio, points and
    /// inset, a smaller outer radius, and rounded corners with and without an inset.
    public static let sectors = Fixture("charts/sectors", size: CGSize(width: 320, height: 476)) {
        VStack(spacing: 12) {
            HStack(spacing: 16) {
                SectorChart(name: "pie")
                SectorChart(name: "inset", inset: 3)
            }
            HStack(spacing: 16) {
                SectorChart(name: "donut", inner: .ratio(0.6), inset: 1.5)
                SectorChart(name: "fixed", inner: .fixed(30), outer: .inset(12))
            }
            HStack(spacing: 16) {
                SectorChart(name: "rounded", inner: .ratio(0.5), inset: 2, radius: 6)
                SectorChart(name: "roundedPie", radius: 8)
            }
        }
        .padding(16)
    }

    /// Sector corners with no room for their radius (`charts/sector-corners`): a ring thinner
    /// than twice the radius, a pie and a donut whose narrow sectors are shorter than it, and
    /// the circular corner style beside the default continuous one.
    public static let sectorCorners = Fixture("charts/sector-corners", size: CGSize(width: 320, height: 476)) {
        VStack(spacing: 12) {
            HStack(spacing: 16) {
                SectorChart(name: "thinRing", inner: .ratio(0.85), inset: 1, radius: 20)
                SectorChart(name: "bigPie", radius: 40)
            }
            HStack(spacing: 16) {
                SectorChart(name: "bigDonut", inner: .ratio(0.5), inset: 2, radius: 30)
                SectorChart(name: "bigInset", inset: 6, radius: 16)
            }
            HStack(spacing: 16) {
                SectorChart(name: "circular", inner: .ratio(0.5), inset: 2, radius: 12, style: .circular)
                SectorChart(name: "continuous", inner: .ratio(0.5), inset: 2, radius: 12)
            }
        }
        .padding(16)
    }

    /// Legends of the scales that are not colours (`charts/legend-scales`): lines told apart by
    /// their style alone, points sized by a value, lines whose colour and style name the same
    /// series, points whose symbol and colour do, and nine series of symbols in their own order.
    public static let legendScales = Fixture("charts/legend-scales", size: CGSize(width: 320, height: 600)) {
        VStack(spacing: 12) {
            Chart(readings) { reading in
                LineMark(x: .value("X", reading.x), y: .value("Y", reading.y))
                    .lineStyle(by: .value("Sensor", reading.sensor))
            }
            .probe("styles")
            Chart(readings) { reading in
                PointMark(x: .value("X", reading.x), y: .value("Y", reading.y))
                    .symbolSize(by: .value("Weight", reading.weight))
            }
            .probe("sizes")
            Chart(readings) { reading in
                LineMark(x: .value("X", reading.x), y: .value("Y", reading.y))
                    .foregroundStyle(by: .value("Sensor", reading.sensor))
                    .lineStyle(by: .value("Sensor", reading.sensor))
            }
            .probe("both")
            Chart(readings) { reading in
                PointMark(x: .value("X", reading.x), y: .value("Y", reading.y))
                    .foregroundStyle(by: .value("Sensor", reading.sensor))
                    .symbol(by: .value("Sensor", reading.sensor))
            }
            .probe("symbols")
            Chart(0..<9, id: \.self) { index in
                PointMark(x: .value("X", index), y: .value("Y", index % 3))
                    .symbol(by: .value("Kind", "K\(index)"))
            }
            .probe("order")
        }
        .padding(16)
    }

    /// Two series of bars, for the legend's places.
    struct LegendChart: View {
        var body: some View {
            Chart(ChartFixtures.sales + ChartFixtures.stores) { sale in
                BarMark(x: .value("Month", sale.month), y: .value("Sales", sale.amount))
                    .foregroundStyle(by: .value("Kind", sale.kind))
            }
        }
    }

    /// The legend's places (`charts/legend-sides`): above, at each side, below at the trailing
    /// end, below with a spacing, over the plot at a corner, and a legend of the app's own.
    public static let legendSides = Fixture("charts/legend-sides", size: CGSize(width: 320, height: 746)) {
        VStack(spacing: 12) {
            LegendChart().chartLegend(position: .top).frame(height: 90).probe("top")
            LegendChart().chartLegend(position: .trailing).frame(height: 90).probe("trailing")
            LegendChart().chartLegend(position: .leading).frame(height: 90).probe("leading")
            LegendChart().chartLegend(position: .bottom, alignment: .trailing).frame(height: 90).probe("bottomTrailing")
            LegendChart().chartLegend(position: .bottom, spacing: 20).frame(height: 90).probe("spaced")
            LegendChart().chartLegend(position: .overlay, alignment: .topTrailing).frame(height: 90).probe("overlay")
            LegendChart().chartLegend(position: .top, alignment: .center) {
                Text("Sales by kind").font(.system(size: 11)).foregroundStyle(.purple).probe("customLegend")
            }
            .frame(height: 90).probe("custom")
        }
        .padding(16)
    }

    /// The legend's other places (`charts/legend-corners`): the four corners, over the plot with
    /// no alignment, and a side legend with a spacing and with an alignment.
    public static let legendCorners = Fixture("charts/legend-corners", size: CGSize(width: 320, height: 848)) {
        VStack(spacing: 12) {
            LegendChart().chartLegend(position: .topLeading).frame(height: 90).probe("topLeading")
            LegendChart().chartLegend(position: .topTrailing).frame(height: 90).probe("topTrailing")
            LegendChart().chartLegend(position: .bottomLeading).frame(height: 90).probe("bottomLeading")
            LegendChart().chartLegend(position: .bottomTrailing).frame(height: 90).probe("bottomTrailing")
            LegendChart().chartLegend(position: .overlay).frame(height: 90).probe("overlay")
            LegendChart().chartLegend(position: .trailing, spacing: 20).frame(height: 90).probe("sideSpaced")
            LegendChart().chartLegend(position: .leading, alignment: .bottom).frame(height: 90).probe("sideBottom")
            LegendChart().chartLegend(position: .trailing, alignment: .center).frame(height: 90).probe("sideCenter")
        }
        .padding(16)
    }

    /// Line styles past the third and position scales over a range of points
    /// (`charts/scale-ranges`): six lines told apart by their style, then points with the x
    /// scale, the y scale and both mapped onto part of the plot.
    public static let scaleRanges = Fixture("charts/scale-ranges", size: CGSize(width: 320, height: 500)) {
        VStack(spacing: 12) {
            Chart(0..<12, id: \.self) { index in
                LineMark(x: .value("X", index % 2 == 0 ? "From" : "To"), y: .value("Y", Double(index / 2) * 20))
                    .lineStyle(by: .value("Kind", "K\(index / 2)"))
            }
            .frame(height: 140)
            .probe("styles")
            Chart(readings) { reading in
                PointMark(x: .value("X", reading.x), y: .value("Y", reading.y))
            }
            .chartXScale(range: 40...200)
            .probe("xRange")
            Chart(readings) { reading in
                PointMark(x: .value("X", reading.x), y: .value("Y", reading.y))
            }
            .chartYScale(range: 10...50)
            .probe("yRange")
            Chart(sales) { sale in
                BarMark(x: .value("Month", sale.month), y: .value("Sales", sale.amount))
            }
            .chartXScale(range: 40...200)
            .chartYScale(range: 10...50)
            .probe("bars")
        }
        .padding(16)
    }

    /// Two points at a domain's ends, for the automatic axis values fixture.
    struct SpanChart: View {
        let low: Double
        let high: Double
        var body: some View {
            Chart {
                PointMark(x: .value("X", low), y: .value("Y", low))
                PointMark(x: .value("X", high), y: .value("Y", high))
            }
        }
    }

    /// The automatic axis values (`charts/auto-values`): the data's own domains rounded out to
    /// the step, fixed domains marked inside, and counts asked for.
    public static let autoValues = Fixture("charts/auto-values", size: CGSize(width: 320, height: 432)) {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                SpanChart(low: 0, high: 50).probe("to50")
                SpanChart(low: 0, high: 10).probe("to10")
            }
            HStack(spacing: 8) {
                SpanChart(low: 0, high: 71).probe("to71")
                SpanChart(low: -100, high: 300).probe("signs")
            }
            HStack(spacing: 8) {
                SpanChart(low: 0, high: 45).chartXScale(domain: 0.0...45.0).chartYScale(domain: 0.0...45.0).probe("fixed45")
                SpanChart(low: 51, high: 62).chartXScale(domain: 51.0...62.0).chartYScale(domain: 51.0...62.0).probe("fixed62")
            }
            HStack(spacing: 8) {
                SpanChart(low: 0, high: 71)
                    .chartXAxis { AxisMarks(values: .automatic(desiredCount: 6)) }
                    .chartYAxis { AxisMarks(values: .automatic(desiredCount: 3)) }
                    .probe("counts")
                SpanChart(low: 0, high: 0.71).probe("fraction")
            }
        }
        .padding(16)
    }

    /// One bar chart of the six months, for the axis title fixture.
    struct TitleChart: View {
        var body: some View {
            Chart(ChartFixtures.sales) { sale in
                BarMark(x: .value("Month", sale.month), y: .value("Sales", sale.amount))
            }
        }
    }

    /// One chart of `charts/tick-forms`: bars with the given tick on both axes and no grid lines.
    struct TickChart<X: AxisMark, Y: AxisMark>: View {
        let name: String
        var leading = false
        var labels = true
        let x: X
        let y: Y

        var body: some View {
            Chart(ChartFixtures.sales) { sale in
                BarMark(x: .value("Month", sale.month), y: .value("Sales", sale.amount))
            }
            .chartYScale(domain: 0...100)
            .chartXAxis {
                AxisMarks {
                    x
                    if labels { AxisValueLabel() }
                }
            }
            .chartYAxis {
                AxisMarks(position: leading ? .leading : .trailing, values: [0, 50, 100]) {
                    y
                    if labels { AxisValueLabel() }
                }
            }
            .frame(height: 80)
            .probe(name)
        }
    }

    /// The forms of an axis tick the first ticks fixture leaves out (`charts/tick-forms`): a
    /// tick as it comes (its own colour and width), ticks as long as their label and as the
    /// longest label on both axes, the same reaching past the label, on a leading y axis, and
    /// ticks of a fixed length on axes without labels.
    public static let tickForms = Fixture("charts/tick-forms", size: CGSize(width: 320, height: 572)) {
        VStack(spacing: 12) {
            TickChart(name: "plain", x: AxisTick(), y: AxisTick())
            TickChart(name: "label",
                      x: AxisTick(length: .label, stroke: StrokeStyle(lineWidth: 2)).foregroundStyle(.red),
                      y: AxisTick(length: .longestLabel, stroke: StrokeStyle(lineWidth: 2)).foregroundStyle(.green))
            TickChart(name: "longest",
                      x: AxisTick(length: .longestLabel, stroke: StrokeStyle(lineWidth: 2)).foregroundStyle(.red),
                      y: AxisTick(length: .label, stroke: StrokeStyle(lineWidth: 2)).foregroundStyle(.green))
            TickChart(name: "past",
                      x: AxisTick(length: .label(extendPastBy: 6), stroke: StrokeStyle(lineWidth: 2)).foregroundStyle(.red),
                      y: AxisTick(length: .longestLabel(extendPastBy: 6), stroke: StrokeStyle(lineWidth: 2)).foregroundStyle(.green))
            TickChart(name: "leading", leading: true,
                      x: AxisTick(length: .longestLabel(extendPastBy: 6), stroke: StrokeStyle(lineWidth: 2)).foregroundStyle(.red),
                      y: AxisTick(length: .label(extendPastBy: 6), stroke: StrokeStyle(lineWidth: 2)).foregroundStyle(.green))
            TickChart(name: "bare", labels: false,
                      x: AxisTick(length: 8, stroke: StrokeStyle(lineWidth: 2)).foregroundStyle(.red),
                      y: AxisTick(length: 8, stroke: StrokeStyle(lineWidth: 2)).foregroundStyle(.green))
        }
        .padding(16)
    }

    /// Axis titles (`charts/titles`): the default places of plain titles, the top and leading
    /// places, a title at a corner, and titles with an alignment and a spacing. The coloured
    /// titles are there to be found in the picture.
    public static let titles = Fixture("charts/titles", size: CGSize(width: 320, height: 548)) {
        VStack(spacing: 12) {
            TitleChart()
                .chartXAxisLabel("Month")
                .chartYAxisLabel("Sales")
                .probe("defaults")
            TitleChart()
                .chartXAxisLabel(position: .top) { Text("Month").foregroundStyle(.red) }
                .chartYAxisLabel(position: .leading) { Text("Sales").foregroundStyle(.red) }
                .probe("topLeading")
            TitleChart()
                .chartXAxisLabel(position: .bottom, alignment: .center) { Text("Month").foregroundStyle(.red) }
                .chartYAxisLabel(position: .topLeading) { Text("Units").foregroundStyle(.red) }
                .probe("corner")
            TitleChart()
                .chartXAxisLabel(position: .bottom, alignment: .leading, spacing: 12) { Text("Month").foregroundStyle(.red) }
                .chartYAxisLabel(position: .trailing, alignment: .top, spacing: 10) { Text("Sales").foregroundStyle(.red) }
                .probe("spaced")
        }
        .padding(16)
    }

    /// One 136 × 100 chart of a line with points over `values` (`charts/scale-types`).
    struct ScaleChart: View {
        let values: [Double]

        var body: some View {
            Chart(Array(values.enumerated()), id: \.offset) { entry in
                LineMark(x: .value("Step", Double(entry.offset)), y: .value("Value", entry.element))
                PointMark(x: .value("Step", Double(entry.offset)), y: .value("Value", entry.element))
            }
            .frame(width: 136, height: 100)
        }
    }

    /// Scale types and position ranges (`charts/scale-types`): log, square root, power and
    /// symmetric log y scales, an x range padded at both ends, a y range padded at each end
    /// under a fixed domain, a reversed y domain, a log x scale, bands in a padded x range and
    /// a log scale over a domain that is not whole decades.
    public static let scaleTypes = Fixture("charts/scale-types", size: CGSize(width: 320, height: 580)) {
        VStack(spacing: 12) {
            HStack(spacing: 16) {
                ScaleChart(values: [1, 10, 100, 1000, 5000]).chartYScale(type: .log).probe("log")
                ScaleChart(values: [0, 4, 16, 36, 100]).chartYScale(type: .squareRoot).probe("squareRoot")
            }
            HStack(spacing: 16) {
                ScaleChart(values: [0, 2, 4, 6, 10]).chartYScale(type: .power(exponent: 2)).probe("power")
                ScaleChart(values: [-100, -10, 0, 10, 100]).chartYScale(type: .symmetricLog).probe("symmetricLog")
            }
            HStack(spacing: 16) {
                ScaleChart(values: [20, 60, 40, 80, 50]).chartXScale(range: .plotDimension(padding: 20)).probe("xPadding")
                ScaleChart(values: [20, 60, 40, 80, 50]).chartYScale(domain: 0...100, range: .plotDimension(startPadding: 10, endPadding: 30)).probe("yPadding")
            }
            HStack(spacing: 16) {
                ScaleChart(values: [20, 60, 40, 80, 50]).chartYScale(domain: .automatic(reversed: true)).probe("reversed")
                Chart(Array([1.0, 10, 100, 1000].enumerated()), id: \.offset) { entry in
                    PointMark(x: .value("Value", entry.element), y: .value("Step", Double(entry.offset)))
                }
                .chartXScale(type: .log)
                .frame(width: 136, height: 100)
                .probe("logX")
            }
            HStack(spacing: 16) {
                Chart(Array(ChartFixtures.sales.prefix(4))) { sale in
                    BarMark(x: .value("Month", sale.month), y: .value("Sales", sale.amount))
                }
                .chartXScale(range: .plotDimension(padding: 20))
                .frame(width: 136, height: 100)
                .probe("bandPadding")
                ScaleChart(values: [3, 20, 45, 150, 400]).chartYScale(domain: 2...500, type: .log).probe("logDomain")
            }
        }
        .padding(16)
    }

    /// Profit and loss of two shops over four quarters, losses among them (`charts/stacking-signs`).
    static let results: [Sale] = [
        Sale(month: "Q1", amount: 30, kind: "North"), Sale(month: "Q2", amount: -20, kind: "North"),
        Sale(month: "Q3", amount: 45, kind: "North"), Sale(month: "Q4", amount: -10, kind: "North"),
        Sale(month: "Q1", amount: 25, kind: "South"), Sale(month: "Q2", amount: 15, kind: "South"),
        Sale(month: "Q3", amount: -30, kind: "South"), Sale(month: "Q4", amount: -25, kind: "South"),
    ]

    /// Bars along x under one stacking method, of the sales or of the results with their losses.
    struct SidewaysBars: View {
        let name: String
        let stacking: MarkStackingMethod
        var data = Array(ChartFixtures.sales.prefix(3)) + Array(ChartFixtures.stores.prefix(3))

        var body: some View {
            Chart(data) { sale in
                BarMark(x: .value("Sales", sale.amount), y: .value("Month", sale.month), stacking: stacking)
                    .foregroundStyle(by: .value("Kind", sale.kind))
            }
            .chartLegend(.hidden)
            .probe(name)
        }
    }

    /// Stacks of mixed signs and stacks along x (`charts/stacking-signs`): gains and losses
    /// stacked upwards and downwards from zero, normalized and centred; sideways stacks under
    /// the standard, normalized and centred methods, and a sideways stack with losses.
    public static let stackingSigns = Fixture("charts/stacking-signs", size: CGSize(width: 320, height: 780)) {
        VStack(spacing: 12) {
            Chart(results) { sale in
                BarMark(x: .value("Quarter", sale.month), y: .value("Result", sale.amount))
                    .foregroundStyle(by: .value("Shop", sale.kind))
            }
            .chartLegend(.hidden)
            .probe("mixed")
            Chart(results) { sale in
                BarMark(x: .value("Quarter", sale.month), y: .value("Result", sale.amount), stacking: .normalized)
                    .foregroundStyle(by: .value("Shop", sale.kind))
            }
            .chartLegend(.hidden)
            .probe("mixedNormalized")
            Chart(results) { sale in
                BarMark(x: .value("Quarter", sale.month), y: .value("Result", sale.amount), stacking: .center)
                    .foregroundStyle(by: .value("Shop", sale.kind))
            }
            .chartLegend(.hidden)
            .probe("mixedCenter")
            SidewaysBars(name: "sideways", stacking: .standard)
            SidewaysBars(name: "sidewaysNormalized", stacking: .normalized)
            SidewaysBars(name: "sidewaysCenter", stacking: .center)
            SidewaysBars(name: "sidewaysMixed", stacking: .standard, data: results)
        }
        .padding(16)
    }

    /// A reading of one of three sensors (`charts/symbol-scales`).
    struct Reading: Identifiable {
        let id: Int
        let x: Double
        let y: Double
        let weight: Double
        let sensor: String
    }

    static let readings: [Reading] = [
        Reading(id: 0, x: 1, y: 20, weight: 1, sensor: "A"), Reading(id: 1, x: 2, y: 50, weight: 4, sensor: "A"), Reading(id: 2, x: 3, y: 35, weight: 9, sensor: "A"),
        Reading(id: 3, x: 1, y: 60, weight: 16, sensor: "B"), Reading(id: 4, x: 2, y: 30, weight: 25, sensor: "B"), Reading(id: 5, x: 3, y: 70, weight: 36, sensor: "B"),
        Reading(id: 6, x: 1, y: 40, weight: 2, sensor: "C"), Reading(id: 7, x: 2, y: 75, weight: 12, sensor: "C"), Reading(id: 8, x: 3, y: 55, weight: 30, sensor: "C"),
    ]

    /// Symbol size and line style scales (`charts/symbol-scales`): points sized by a value with
    /// the default range, with a range of areas and with a fixed domain; lines styled by their
    /// series with the default styles and with styles of the chart's own; and the default sizes
    /// again in a smaller chart.
    public static let symbolScales = Fixture("charts/symbol-scales", size: CGSize(width: 320, height: 702)) {
        VStack(spacing: 12) {
            Chart(readings) { reading in
                PointMark(x: .value("X", reading.x), y: .value("Y", reading.y))
                    .symbolSize(by: .value("Weight", reading.weight))
            }
            .chartLegend(.hidden)
            .probe("sized")
            Chart(readings) { reading in
                PointMark(x: .value("X", reading.x), y: .value("Y", reading.y))
                    .symbolSize(by: .value("Weight", reading.weight))
            }
            .chartSymbolSizeScale(range: 10...400)
            .chartLegend(.hidden)
            .probe("sizedRange")
            Chart(readings) { reading in
                PointMark(x: .value("X", reading.x), y: .value("Y", reading.y))
                    .symbolSize(by: .value("Weight", reading.weight))
            }
            .chartSymbolSizeScale(domain: 0...72, range: 10...400)
            .chartLegend(.hidden)
            .probe("sizedDomain")
            Chart(readings) { reading in
                LineMark(x: .value("X", reading.x), y: .value("Y", reading.y))
                    .lineStyle(by: .value("Sensor", reading.sensor))
            }
            .chartLegend(.hidden)
            .probe("styled")
            Chart(readings) { reading in
                LineMark(x: .value("X", reading.x), y: .value("Y", reading.y))
                    .lineStyle(by: .value("Sensor", reading.sensor))
            }
            .chartLineStyleScale(["A": StrokeStyle(lineWidth: 1), "B": StrokeStyle(lineWidth: 3, dash: [6, 3]), "C": StrokeStyle(lineWidth: 2, dash: [1, 4])])
            .chartLegend(.hidden)
            .probe("styledMapping")
            Chart(readings) { reading in
                PointMark(x: .value("X", reading.x), y: .value("Y", reading.y))
                    .symbolSize(by: .value("Weight", reading.weight))
            }
            .chartLegend(.hidden)
            .frame(width: 160, height: 70)
            .probe("sizedSmall")
        }
        .padding(16)
    }

    /// Two axis titles on one edge of the chart (`charts/title-pairs`): both above, both below,
    /// both at the leading side, and both above at the trailing end.
    public static let titlePairs = Fixture("charts/title-pairs", size: CGSize(width: 320, height: 548)) {
        VStack(spacing: 12) {
            TitleChart()
                .chartXAxisLabel(position: .top) { Text("Month").foregroundStyle(.red) }
                .chartYAxisLabel("Sales")
                .probe("bothTop")
            TitleChart()
                .chartXAxisLabel("Month")
                .chartYAxisLabel(position: .bottom) { Text("Sales").foregroundStyle(.red) }
                .probe("bothBottom")
            TitleChart()
                .chartXAxisLabel(position: .leading) { Text("Month").foregroundStyle(.red) }
                .chartYAxisLabel(position: .leading) { Text("Sales").foregroundStyle(.blue) }
                .probe("bothLeading")
            TitleChart()
                .chartXAxisLabel(position: .top, alignment: .trailing) { Text("Month").foregroundStyle(.red) }
                .chartYAxisLabel(position: .top, alignment: .trailing) { Text("Sales").foregroundStyle(.blue) }
                .probe("bothTopTrailing")
        }
        .padding(16)
    }

    public static let all: [Fixture] = [bar, line, area, scales, ticks, stacking, sectors, titles, scaleTypes, stackingSigns, symbolScales, tickForms, sectorCorners, legendScales, legendSides, scaleRanges, autoValues, legendCorners, titlePairs]
}
#else
public enum ChartFixtures {
    public static let all: [Fixture] = []
}
#endif
