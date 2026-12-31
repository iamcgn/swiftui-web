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

    /// Legends of line styles with other scales (`charts/legend-mixes`): colours by one value
    /// and line styles by another, line styles and symbols of different values, all three, and
    /// line styles with sizes.
    public static let legendMixes = Fixture("charts/legend-mixes", size: CGSize(width: 320, height: 640)) {
        VStack(spacing: 12) {
            Chart(readings) { reading in
                LineMark(x: .value("X", reading.x), y: .value("Y", reading.y), series: .value("Sensor", reading.sensor))
                    .foregroundStyle(by: .value("Sensor", reading.sensor))
                    .lineStyle(by: .value("Wired", reading.sensor == "B" ? "wireless" : "wired"))
            }
            .probe("coloursAndStyles")
            Chart(readings) { reading in
                LineMark(x: .value("X", reading.x), y: .value("Y", reading.y), series: .value("Sensor", reading.sensor))
                    .lineStyle(by: .value("Sensor", reading.sensor))
                    .symbol(by: .value("Wired", reading.sensor == "B" ? "wireless" : "wired"))
            }
            .probe("stylesAndSymbols")
            Chart(readings) { reading in
                LineMark(x: .value("X", reading.x), y: .value("Y", reading.y), series: .value("Sensor", reading.sensor))
                    .foregroundStyle(by: .value("Sensor", reading.sensor))
                    .symbol(by: .value("Wired", reading.sensor == "B" ? "wireless" : "wired"))
                    .lineStyle(by: .value("Room", reading.sensor == "C" ? "attic" : "hall"))
            }
            .probe("allThree")
            Chart(readings) { reading in
                LineMark(x: .value("X", reading.x), y: .value("Y", reading.y))
                    .lineStyle(by: .value("Sensor", reading.sensor))
                PointMark(x: .value("X", reading.x), y: .value("Y", reading.y))
                    .symbolSize(by: .value("Weight", reading.weight))
            }
            .probe("stylesAndSizes")
        }
        .padding(16)
    }

    /// Symbols on lines (`charts/line-symbols`): nine lines with a symbol each by a value, a
    /// line with a symbol given, lines and points sharing a symbol scale, and symbols by a
    /// value on lines with a size.
    public static let lineSymbols = Fixture("charts/line-symbols", size: CGSize(width: 320, height: 560)) {
        VStack(spacing: 12) {
            Chart(0..<18, id: \.self) { index in
                LineMark(x: .value("X", index / 9), y: .value("Y", index % 9 + index / 9), series: .value("Kind", "K\(index % 9)"))
                    .symbol(by: .value("Kind", "K\(index % 9)"))
            }
            .probe("order")
            Chart(readings) { reading in
                LineMark(x: .value("X", reading.x), y: .value("Y", reading.y), series: .value("Sensor", reading.sensor))
                    .symbol(reading.sensor == "A" ? BasicChartSymbolShape.circle : reading.sensor == "B" ? .square : .cross)
            }
            .probe("given")
            Chart(readings) { reading in
                LineMark(x: .value("X", reading.x), y: .value("Y", reading.y), series: .value("Sensor", reading.sensor))
                    .symbol(by: .value("Sensor", reading.sensor))
                PointMark(x: .value("X", reading.x + 0.5), y: .value("Y", reading.y))
                    .symbol(by: .value("Sensor", reading.sensor))
            }
            .probe("withPoints")
            Chart(readings) { reading in
                LineMark(x: .value("X", reading.x), y: .value("Y", reading.y), series: .value("Sensor", reading.sensor))
                    .foregroundStyle(by: .value("Sensor", reading.sensor))
                    .symbol(by: .value("Sensor", reading.sensor))
                    .symbolSize(160)
            }
            .probe("sized")
        }
        .padding(16)
    }

    /// Two series of bars, for the legend's places.
    struct LegendChart: View {
        /// The series named by strings the iOS text metrics hold.
        var fruits = false

        var body: some View {
            Chart(ChartFixtures.sales + ChartFixtures.stores) { sale in
                BarMark(x: .value("Month", sale.month), y: .value("Sales", sale.amount))
                    .foregroundStyle(by: .value("Kind", fruits ? (sale.kind == "Online" ? "Apple" : "Banana") : sale.kind))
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

    /// Legends placed with an alignment (`charts/legend-alignments`): corners with an
    /// alignment of their own, the overlay at the bottom leading corner and centred, and a
    /// legend above and below with a trailing and a centred alignment.
    public static let legendAlignments = Fixture("charts/legend-alignments", size: CGSize(width: 320, height: 848)) {
        VStack(spacing: 12) {
            LegendChart().chartLegend(position: .topLeading, alignment: .bottomTrailing).frame(height: 90).probe("cornerBottomTrailing")
            LegendChart().chartLegend(position: .bottomTrailing, alignment: .center).frame(height: 90).probe("cornerCenter")
            LegendChart().chartLegend(position: .topTrailing, alignment: .topTrailing).frame(height: 90).probe("cornerTopTrailing")
            LegendChart().chartLegend(position: .overlay, alignment: .bottomLeading).frame(height: 90).probe("overlayBottomLeading")
            LegendChart().chartLegend(position: .overlay, alignment: .center).frame(height: 90).probe("overlayCenter")
            LegendChart().chartLegend(position: .top, alignment: .trailing).frame(height: 90).probe("topTrailingRow")
            LegendChart().chartLegend(position: .bottom, alignment: .center).frame(height: 90).probe("bottomCenterRow")
            LegendChart().chartLegend(position: .overlay, alignment: .top, spacing: 20).frame(height: 90).probe("overlaySpaced")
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

    struct WholeSpanChart: View {
        let low: Int
        let high: Int
        var body: some View {
            Chart {
                PointMark(x: .value("X", low), y: .value("Y", low))
                PointMark(x: .value("X", high), y: .value("Y", high))
            }
        }
    }

    /// Automatic axis values for whole-number data (`charts/int-axis`): `Int` values are never
    /// marked between them, where the same domain of `Double`s is; with a fixed domain, a count
    /// asked for, a `Double` axis beside an `Int` one, and stacked `Int` bars.
    /// Date axes by span (`charts/date-axis`): years, months, weeks, days and hours. The dates
    /// are wall-clock times in the machine's calendar, as Swift Charts marks and labels them,
    /// and keep clear of daylight-saving changes so the marks sit alike in any time zone.
    public static let dateAxis = Fixture("charts/date-axis", size: CGSize(width: 560, height: 560)) {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                DateSpanChart(from: (2023, 12, 20, 0), to: (2027, 1, 10, 0)).probe("years")
                DateSpanChart(from: (2025, 11, 10, 0), to: (2026, 7, 20, 0)).probe("months")
            }
            HStack(spacing: 8) {
                DateSpanChart(from: (2026, 1, 6, 0), to: (2026, 2, 17, 0)).probe("weeks")
                DateSpanChart(from: (2026, 1, 6, 0), to: (2026, 1, 18, 0)).probe("days")
            }
            HStack(spacing: 8) {
                DateSpanChart(from: (2026, 1, 6, 7), to: (2026, 1, 7, 13)).probe("hours")
                DateSpanChart(from: (2026, 1, 6, 7), to: (2026, 1, 6, 12)).probe("fewHours")
            }
            HStack(spacing: 8) {
                DateSpanChart(from: (2026, 1, 6, 7), to: (2026, 1, 9, 7)).probe("threeDays")
                DateSpanChart(from: (2012, 5, 1, 0), to: (2026, 5, 1, 0)).probe("manyYears")
            }
        }
        .padding(8)
    }

    struct DateSpanChart: View {
        let from: (Int, Int, Int, Int)
        let to: (Int, Int, Int, Int)
        static func date(_ parts: (Int, Int, Int, Int)) -> Date {
            ChartFixtures.fixedCalendar.date(from: DateComponents(year: parts.0, month: parts.1, day: parts.2, hour: parts.3)) ?? Date(timeIntervalSinceReferenceDate: 0)
        }
        var body: some View { chart.fixedChartDates(ChartFixtures.fixedCalendar) }
        @ViewBuilder private var chart: some View {
            let start = Self.date(from), end = Self.date(to)
            Chart {
                LineMark(x: .value("When", start), y: .value("Y", 1))
                LineMark(x: .value("When", Date(timeIntervalSinceReferenceDate: (start.timeIntervalSinceReferenceDate + end.timeIntervalSinceReferenceDate) / 2)), y: .value("Y", 3))
                LineMark(x: .value("When", end), y: .value("Y", 2))
            }
        }
    }

    /// Whose first weekday the weekly marks of a date axis start on (`charts/week-calendar`):
    /// 18 December to 12 January under the environment's calendar set to a Gregorian one that
    /// starts its weeks on Monday, on Saturday and on Sunday. (Under a British locale with the
    /// calendar left alone the weeks stay the calendar's and the labels read "21 Dec 2025":
    /// measured, not in the fixture, since ours formats dates in English as the US does.)
    public static let weekCalendar = Fixture("charts/week-calendar", size: CGSize(width: 560, height: 300)) {
        func calendar(_ first: Int) -> Calendar {
            var calendar = ChartFixtures.fixedCalendar
            calendar.firstWeekday = first
            return calendar
        }
        return VStack(spacing: 8) {
            HStack(spacing: 8) {
                DateFormChart(from: (2025, 12, 18, 0, 0, 0), to: (2026, 1, 12, 0, 0, 0), calendar: calendar(2)).probe("monday")
                DateFormChart(from: (2025, 12, 18, 0, 0, 0), to: (2026, 1, 12, 0, 0, 0), calendar: calendar(7)).probe("saturday")
            }
            HStack(spacing: 8) {
                DateFormChart(from: (2025, 12, 18, 0, 0, 0), to: (2026, 1, 12, 0, 0, 0), calendar: calendar(1)).probe("sunday")
                Color.clear
            }
        }
        .padding(8)
        .probe("stack")
    }

    /// Date labels under a British locale (`charts/locale-dates`): the fixed calendar with its
    /// locale set to `en_GB` (weeks still from Sunday). Minutes, hours, seconds, weeks across
    /// a new year, a stride of days, of months, days, and a stride of hours.
    public static let localeDates = Fixture("charts/locale-dates", size: CGSize(width: 560, height: 420)) {
        var british = ChartFixtures.fixedCalendar
        british.locale = Locale(identifier: "en_GB")
        british.firstWeekday = 1
        return VStack(spacing: 8) {
            HStack(spacing: 8) {
                DateFormChart(from: (2026, 1, 6, 7, 0, 0), to: (2026, 1, 6, 7, 20, 0), calendar: british).probe("minutes")
                DateFormChart(from: (2026, 1, 6, 7, 10, 0), to: (2026, 1, 6, 15, 40, 0), calendar: british).probe("hours")
            }
            HStack(spacing: 8) {
                DateFormChart(from: (2026, 1, 6, 7, 0, 5), to: (2026, 1, 6, 7, 0, 45), calendar: british).probe("seconds")
                DateFormChart(from: (2025, 12, 18, 0, 0, 0), to: (2026, 1, 12, 0, 0, 0), calendar: british).probe("acrossYear")
            }
            HStack(spacing: 8) {
                DateFormChart(from: (2026, 1, 6, 0, 0, 0), to: (2026, 1, 11, 0, 0, 0), calendar: british)
                    .chartXAxis { AxisMarks(values: .stride(by: .day)) }.probe("strideDay")
                DateFormChart(from: (2025, 11, 10, 0, 0, 0), to: (2026, 3, 5, 0, 0, 0), calendar: british)
                    .chartXAxis { AxisMarks(values: .stride(by: .month)) }.probe("strideMonth")
            }
            HStack(spacing: 8) {
                DateFormChart(from: (2026, 1, 6, 0, 0, 0), to: (2026, 1, 9, 0, 0, 0), calendar: british).probe("days")
                DateFormChart(from: (2026, 1, 6, 7, 0, 0), to: (2026, 1, 6, 19, 0, 0), calendar: british)
                    .chartXAxis { AxisMarks(values: .stride(by: .hour, count: 4)) }.probe("strideHours")
            }
        }
        .padding(8)
        .probe("stack")
    }

    /// Small forms left unmeasured (`charts/small-forms`): five default line styles, eight
    /// default symbols, and given marks at and past the end of a y axis and of a numeric x axis.
    public static let smallForms = Fixture("charts/small-forms", size: CGSize(width: 560, height: 550)) {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                SmallFormLines().probe("lineStyles")
                SmallFormSymbols().probe("symbols")
            }
            HStack(spacing: 8) {
                ScaleChart(values: [3, 9, 14, 22]).chartYScale(domain: 0...22).chartYAxis { AxisMarks(values: [0, 10, 20, 22]) }.probe("yAtEnd")
                ScaleChart(values: [3, 9, 14, 22]).chartYScale(domain: 0...22).chartYAxis { AxisMarks(values: [-2, 0, 11, 24]) }.probe("yPast")
                ScaleChart(values: [3, 9, 14, 22]).chartXScale(domain: 0...3).chartXAxis { AxisMarks(values: [0, 1.5, 3]) }.probe("xAtEnd")
            }
            HStack(spacing: 8) {
                ScaleChart(values: [3, 9, 14, 22]).chartXScale(domain: 0...3).chartXAxis { AxisMarks(values: [0, 2.9, 3.2]) }.probe("xPast")
                ScaleChart(values: [3, 9, 14, 22]).chartXScale(domain: 0...3000000).chartXAxis { AxisMarks(values: [0, 2900000]) }.probe("xWide")
                ScaleChart(values: [3, 9, 14, 22]).chartYScale(domain: 0...22).chartYAxis { AxisMarks(position: .leading, values: [0, 11, 22]) }.probe("yLeading")
            }
            HStack(spacing: 8) {
                ScaleChart(values: [3, 9, 14, 22]).chartXAxis { AxisMarks(values: [0, 0.5, 1, 1.5, 2]) }.probe("xHalves")
                ScaleChart(values: [3, 9, 14, 22]).chartXAxis { AxisMarks(values: [0.25, 1.75]) }.probe("xQuarters")
                ScaleChart(values: [3, 9, 14, 22]).chartXAxis { AxisMarks(values: [1.5, 2.5]) }.probe("xTwoHalves")
            }
            HStack(spacing: 8) {
                ScaleChart(values: [3, 9, 14, 22]).chartYAxis { AxisMarks(values: [0, 5.5, 11, 16.5]) }.probe("yHalves")
                ScaleChart(values: [3, 9, 14, 22]).chartXAxis { AxisMarks(values: [0, 1.25, 2.5]) }.probe("xMixed")
                ScaleChart(values: [3, 9, 14, 22]).chartYAxis { AxisMarks(values: [0.5, 10.25, 20]) }.probe("yMixed")
            }
        }
        .padding(8)
        .probe("stack")
    }

    struct SmallFormLines: View {
        var body: some View {
            Chart {
                ForEach(0..<5, id: \.self) { series in
                    ForEach(0..<4, id: \.self) { step in
                        LineMark(x: .value("Step", step), y: .value("Value", series * 2 + step % 2))
                            .lineStyle(by: .value("Kind", "K\(series)"))
                    }
                }
            }
            .chartLegend(.hidden)
            .frame(height: 100)
        }
    }

    struct SmallFormSymbols: View {
        var body: some View {
            Chart {
                ForEach(0..<8, id: \.self) { series in
                    PointMark(x: .value("Step", series), y: .value("Value", series % 3))
                        .symbol(by: .value("Kind", "K\(series)"))
                        .symbolSize(160)
                }
            }
            .chartLegend(.hidden)
            .frame(height: 100)
        }
    }

    /// When a given mark's label that runs past the chart is kept (`charts/label-overflow`):
    /// months from 10 November marked with `.stride(by: .month)`, the axis ending on 11 to 18
    /// February, so "Feb 2026" starts 27 to 45 pt before the plot's end (ending on 3 to 10 February it is dropped every time: captured, not in the fixture).
    public static let labelOverflow = Fixture("charts/label-overflow", size: CGSize(width: 560, height: 420)) {
        VStack(spacing: 8) {
            ForEach(0..<4, id: \.self) { row in
                HStack(spacing: 8) {
                    ForEach(0..<2, id: \.self) { column in
                        DateFormChart(from: (2025, 11, 10, 0, 0, 0), to: (2026, 2, 11 + row * 2 + column, 0, 0, 0))
                            .chartXAxis { AxisMarks(values: .stride(by: .month)) }.probe("end\(11 + row * 2 + column)")
                    }
                }
            }
        }
        .padding(8)
        .probe("stack")
    }

    /// More date axes (`charts/date-forms`): minutes and seconds, a span across a new year,
    /// calendar strides, dates up the y axis, and bars with a calendar unit.
    /// The month stride ends on 5 March and the month bars are December and February (January
    /// absent): no hour, day, week or month here holds a US daylight saving change (2 November
    /// 2025, 8 March 2026), so the marks sit the same in any time zone.
    public static let dateForms = Fixture("charts/date-forms", size: CGSize(width: 560, height: 700)) {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                DateFormChart(from: (2026, 1, 6, 7, 0, 0), to: (2026, 1, 6, 7, 20, 0)).probe("minutes")
                DateFormChart(from: (2026, 1, 6, 7, 10, 0), to: (2026, 1, 6, 8, 40, 0)).probe("ninetyMinutes")
            }
            HStack(spacing: 8) {
                DateFormChart(from: (2026, 1, 6, 7, 0, 5), to: (2026, 1, 6, 7, 0, 45)).probe("seconds")
                DateFormChart(from: (2025, 12, 18, 0, 0, 0), to: (2026, 1, 12, 0, 0, 0)).probe("acrossYear")
            }
            HStack(spacing: 8) {
                DateFormChart(from: (2026, 1, 6, 0, 0, 0), to: (2026, 1, 11, 0, 0, 0))
                    .chartXAxis { AxisMarks(values: .stride(by: .day)) }.probe("strideDay")
                DateFormChart(from: (2025, 11, 10, 0, 0, 0), to: (2026, 3, 5, 0, 0, 0))
                    .chartXAxis { AxisMarks(values: .stride(by: .month)) }.probe("strideMonth")
            }
            HStack(spacing: 8) {
                DateFormChart(from: (2023, 12, 20, 0, 0, 0), to: (2027, 1, 10, 0, 0, 0), sideways: true).probe("upY")
                DateFormChart(from: (2026, 1, 6, 7, 0, 0), to: (2026, 1, 6, 19, 0, 0))
                    .chartXAxis { AxisMarks(values: .stride(by: .hour, count: 4)) }.probe("strideHours")
            }
            HStack(spacing: 8) {
                DateUnitBars(unit: .day, starts: [(2026, 1, 6), (2026, 1, 7), (2026, 1, 8), (2026, 1, 10)]).probe("dayBars")
                DateUnitBars(unit: .month, starts: [(2025, 12, 1), (2026, 2, 1)]).probe("monthBars")
            }
        }
        .padding(8)
    }

    struct DateFormChart: View {
        let from: (Int, Int, Int, Int, Int, Int)
        let to: (Int, Int, Int, Int, Int, Int)
        var sideways = false
        /// The environment's calendar for the chart (`charts/week-calendar` sets its own).
        var calendar = ChartFixtures.fixedCalendar
        static func date(_ parts: (Int, Int, Int, Int, Int, Int)) -> Date {
            ChartFixtures.fixedCalendar.date(from: DateComponents(year: parts.0, month: parts.1, day: parts.2, hour: parts.3, minute: parts.4, second: parts.5)) ?? Date(timeIntervalSinceReferenceDate: 0)
        }
        var body: some View { chart.fixedChartDates(calendar) }
        @ViewBuilder private var chart: some View {
            let start = Self.date(from), end = Self.date(to)
            let middle = Date(timeIntervalSinceReferenceDate: (start.timeIntervalSinceReferenceDate + end.timeIntervalSinceReferenceDate) / 2)
            Chart {
                if sideways {
                    LineMark(x: .value("X", 1), y: .value("When", start))
                    LineMark(x: .value("X", 3), y: .value("When", middle))
                    LineMark(x: .value("X", 2), y: .value("When", end))
                } else {
                    LineMark(x: .value("When", start), y: .value("Y", 1))
                    LineMark(x: .value("When", middle), y: .value("Y", 3))
                    LineMark(x: .value("When", end), y: .value("Y", 2))
                }
            }
        }
    }

    struct DateUnitBars: View {
        let unit: Calendar.Component
        let starts: [(Int, Int, Int)]
        var body: some View { chart.fixedChartDates(ChartFixtures.fixedCalendar) }
        @ViewBuilder private var chart: some View {
            Chart {
                ForEach(Array(starts.enumerated()), id: \.offset) { entry in
                    BarMark(x: .value("When", DateFormChart.date((entry.element.0, entry.element.1, entry.element.2, 0, 0, 0)), unit: unit),
                            y: .value("Y", entry.offset + 1))
                }
            }
        }
    }

    /// Axis values and scales left unmeasured elsewhere (`charts/axis-value-forms`): log
    /// scales inside one decade, a minimum stride, bounds that are not rounded, strides with
    /// decimals, reversed x and date y scales.
    public static let axisValueForms = Fixture("charts/axis-value-forms", size: CGSize(width: 320, height: 580)) {
        VStack(spacing: 12) {
            HStack(spacing: 16) {
                ScaleChart(values: [2, 3, 5, 8]).chartYScale(type: .log).probe("logDecade")
                ScaleChart(values: [20, 30, 50, 80]).chartYScale(domain: 20...80, type: .log).probe("logFixed")
            }
            HStack(spacing: 16) {
                ScaleChart(values: [3, 9, 14, 22]).chartYAxis { AxisMarks(values: .automatic(minimumStride: 5)) }.probe("minStride")
                ScaleChart(values: [3, 9, 14, 22]).chartYAxis { AxisMarks(values: .automatic(minimumStride: 10, desiredCount: 3)) }.probe("minStrideCount")
            }
            HStack(spacing: 16) {
                ScaleChart(values: [3, 9, 14, 22]).chartYAxis { AxisMarks(values: .automatic(roundUpperBound: false)) }.probe("noRoundUp")
                ScaleChart(values: [13, 22, 17, 19]).chartYScale(domain: .automatic(includesZero: false))
                    .chartYAxis { AxisMarks(values: .automatic(roundLowerBound: false)) }.probe("noRoundLow")
            }
            HStack(spacing: 16) {
                ScaleChart(values: [0.5, 2, 1.25, 1.75]).chartYAxis { AxisMarks(values: .stride(by: 0.5)) }.probe("strideHalf")
                ScaleChart(values: [1, 9, 4, 7]).chartYAxis { AxisMarks(values: .stride(by: 2.5)) }.probe("strideDecimals")
            }
            HStack(spacing: 16) {
                ScaleChart(values: [1, 9, 4, 7]).chartXScale(domain: .automatic(reversed: true)).probe("xReversed")
                DateFormChart(from: (2023, 12, 20, 0, 0, 0), to: (2027, 1, 10, 0, 0, 0), sideways: true)
                    .chartYScale(domain: .automatic(reversed: true)).frame(width: 136, height: 100).probe("dateReversed")
            }
        }
        .padding(16)
    }

    /// Areas and rectangles in forms left unmeasured (`charts/more-mark-forms`): areas over
    /// categories and dates, a curved range area, a curved area across x, three stacked series
    /// with a gap in one, rectangles on a category and a range, their widths as a ratio and an
    /// inset, and rules with annotations; axes and legends hidden.
    public static let moreMarkForms = Fixture("charts/more-mark-forms", size: CGSize(width: 560, height: 380)) {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                MoreMarkChart { MoreMarks.categoryArea }.probe("categoryArea")
                MoreMarkChart { MoreMarks.dateArea }.probe("dateArea")
                MoreMarkChart { MoreMarks.curvedRange }.probe("curvedRange")
            }
            HStack(spacing: 8) {
                MoreMarkChart { MoreMarks.curvedSideways }.probe("curvedSideways")
                MoreMarkChart { MoreMarks.gappedStack }.probe("gappedStack")
                MoreMarkChart { MoreMarks.categoryRectangles }.probe("categoryRectangles")
            }
            HStack(spacing: 8) {
                MoreMarkChart { MoreMarks.ratioRectangles }.probe("ratioRectangles")
                MoreMarkChart { MoreMarks.insetRectangles }.probe("insetRectangles")
                MoreMarkChart { MoreMarks.annotatedRules }.chartYScale(domain: 0...6).chartXScale(domain: 0...4).probe("annotatedRules")
            }
        }
        .padding(8)
    }

    struct MoreMarkChart<Content: ChartContent>: View {
        @ChartContentBuilder var content: () -> Content
        var body: some View { chart.fixedChartDates(ChartFixtures.fixedCalendar) }
        @ViewBuilder private var chart: some View {
            Chart { content() }
                .chartXAxis(.hidden).chartYAxis(.hidden).chartLegend(.hidden)
        }
    }

    enum MoreMarks {
        static let names = ["a", "b", "c", "d"]
        static let heights: [Double] = [2, 5, 3, 4]

        @ChartContentBuilder static var categoryArea: some ChartContent {
            ForEach(0..<4, id: \.self) { i in
                AreaMark(x: .value("X", names[i]), y: .value("Y", heights[i]))
            }
        }

        @ChartContentBuilder static var dateArea: some ChartContent {
            ForEach(0..<4, id: \.self) { i in
                AreaMark(x: .value("X", DateFormChart.date((2026, 1, 6 + i * 2, 0, 0, 0))), y: .value("Y", heights[i]))
            }
        }

        @ChartContentBuilder static var curvedRange: some ChartContent {
            ForEach(0..<4, id: \.self) { i in
                AreaMark(x: .value("X", i), yStart: .value("Low", heights[i] - 1.5), yEnd: .value("High", heights[i] + 1))
                    .interpolationMethod(.catmullRom)
            }
        }

        @ChartContentBuilder static var curvedSideways: some ChartContent {
            ForEach(0..<4, id: \.self) { i in
                AreaMark(xStart: .value("Low", heights[i] - 1.5), xEnd: .value("High", heights[i] + 1), y: .value("Y", i))
                    .interpolationMethod(.monotone)
            }
        }

        @ChartContentBuilder static var gappedStack: some ChartContent {
            ForEach(0..<4, id: \.self) { i in
                AreaMark(x: .value("X", i), y: .value("Y", heights[i])).foregroundStyle(by: .value("S", "one"))
            }
            ForEach([0, 1, 3], id: \.self) { i in
                AreaMark(x: .value("X", i), y: .value("Y", 2)).foregroundStyle(by: .value("S", "two"))
            }
            ForEach(0..<4, id: \.self) { i in
                AreaMark(x: .value("X", i), y: .value("Y", 1)).foregroundStyle(by: .value("S", "three"))
            }
        }

        @ChartContentBuilder static var categoryRectangles: some ChartContent {
            ForEach(0..<4, id: \.self) { i in
                RectangleMark(x: .value("X", names[i]), yStart: .value("Low", heights[i] - 1.5), yEnd: .value("High", heights[i] + 1))
            }
        }

        @ChartContentBuilder static var ratioRectangles: some ChartContent {
            ForEach(0..<4, id: \.self) { i in
                RectangleMark(x: .value("X", names[i]), yStart: .value("Low", heights[i] - 1.5), yEnd: .value("High", heights[i] + 1), width: .ratio(0.5))
            }
        }

        @ChartContentBuilder static var insetRectangles: some ChartContent {
            ForEach(0..<4, id: \.self) { i in
                RectangleMark(x: .value("X", names[i]), y: .value("Y", names[3 - i]), width: .inset(6), height: .ratio(0.4))
            }
        }

        @ChartContentBuilder static var annotatedRules: some ChartContent {
            RuleMark(y: .value("Y", 4)).annotation(position: .top, alignment: .leading, spacing: 2) { Color.orange.frame(width: 24, height: 8) }
            RuleMark(x: .value("X", 1)).annotation(position: .trailing, alignment: .bottom, spacing: 2) { Color.green.frame(width: 10, height: 20) }
            RuleMark(xStart: .value("A", 2), xEnd: .value("B", 3.5), y: .value("Y", 2)).annotation(position: .bottom, alignment: .trailing) { Color.purple.frame(width: 14, height: 8) }
            RuleMark(x: .value("X", 3)).annotation(position: .overlay, alignment: .top) { Color.red.frame(width: 10, height: 10) }
        }
    }

    /// Legends with more in them (`charts/legend-wraps`): entries that wrap below, above and
    /// at a side, long names, two scales of different values, and a colour and a size scale.
    public static let legendWraps = Fixture("charts/legend-wraps", size: CGSize(width: 320, height: 760)) {
        VStack(spacing: 12) {
            ManySeriesChart(count: 9, long: false).frame(height: 90).probe("bottomWrap")
            ManySeriesChart(count: 9, long: false).chartLegend(position: .top).frame(height: 90).probe("topWrap")
            ManySeriesChart(count: 6, long: true).frame(height: 90).probe("longNames")
            ManySeriesChart(count: 9, long: false).chartLegend(position: .trailing).frame(height: 90).probe("sideMany")
            ManySeriesChart(count: 6, long: true).chartLegend(position: .leading).frame(height: 90).probe("sideLong")
            Chart(0..<6, id: \.self) { index in
                PointMark(x: .value("X", index), y: .value("Y", index % 3))
                    .foregroundStyle(by: .value("Colour", "C\(index % 2)"))
                    .symbol(by: .value("Kind", "K\(index % 3)"))
            }
            .frame(height: 90).probe("twoScales")
            Chart(0..<6, id: \.self) { index in
                PointMark(x: .value("X", index), y: .value("Y", index % 3))
                    .foregroundStyle(by: .value("Colour", "C\(index % 2)"))
                    .symbolSize(by: .value("Weight", index * 5 + 1))
            }
            .frame(height: 90).probe("colourAndSize")
        }
        .padding(16)
    }

    /// Short charts whose y labels stand over or under their lines, some past the plot's edge
    /// (`charts/label-edges`).
    public static let labelEdges = Fixture("charts/label-edges", size: CGSize(width: 560, height: 350)) {
        VStack(alignment: .leading, spacing: 14) {
            LabelEdgeRow(name: "extended") { AxisMarks(preset: .extended, values: [0, 25, 50, 75, 100]) }
            LabelEdgeRow(name: "over") { AxisMarks(values: [0, 25, 50, 75, 100]) { AxisGridLine(); AxisValueLabel(anchor: .bottomTrailing) } }
            LabelEdgeRow(name: "under") { AxisMarks(values: [0, 25, 50, 75, 100]) { AxisGridLine(); AxisValueLabel(anchor: .topLeading) } }
        }
        .padding(12)
        .probe("stack")
    }
    public static let iOSLabelEdges = Fixture("ios/charts/label-edges", size: labelEdges.size) { labelEdges.content() }.platform(.iOS)

    struct LabelEdgeRow<Marks: AxisContent>: View {
        let name: String
        @AxisContentBuilder let marks: () -> Marks
        var body: some View {
            HStack(alignment: .top, spacing: 14) {
                ForEach([60, 64, 68, 83, 97], id: \.self) { height in
                    Chart([0, 50, 75, 100], id: \.self) { x in
                        LineMark(x: .value("X", Double(x)), y: .value("Y", x == 50 ? 100 : x == 100 ? 50 : 0.0))
                    }
                    .chartYAxis { marks() }
                    .frame(width: 96, height: CGFloat(height)).probe("\(name)\(height)")
                }
            }
            .frame(height: 97, alignment: .top)
        }
    }

    /// A y axis of names sent to the trailing side, over cells, bars and points, with ticks,
    /// presets, thin rows and no x axis, and the presets and ticks at the leading side
    /// (`charts/trailing-names`).
    public static let trailingNames = Fixture("charts/trailing-names", size: CGSize(width: 560, height: 510)) {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 50) {
                TrailingNames(form: .cells).chartYAxis { AxisMarks(position: .trailing) }.frame(width: 126, height: 106).probe("cells")
                TrailingNames(form: .bars).chartYAxis { AxisMarks(position: .trailing) }.frame(width: 126, height: 106).probe("bars")
                TrailingNames(form: .points).chartYAxis { AxisMarks(position: .trailing) }.frame(width: 126, height: 106).probe("points")
            }
            HStack(alignment: .top, spacing: 50) {
                TrailingNames(form: .bars).chartYAxis { AxisMarks(position: .trailing) { AxisGridLine(); AxisTick(); AxisValueLabel() } }.frame(width: 126, height: 106).probe("ticks")
                TrailingNames(form: .bars).chartYAxis { AxisMarks(preset: .inset, position: .trailing) }.frame(width: 126, height: 106).probe("inset")
                TrailingNames(form: .bars).chartYAxis { AxisMarks(preset: .extended, position: .trailing) }.frame(width: 126, height: 106).probe("extended")
            }
            HStack(alignment: .top, spacing: 50) {
                TrailingNames(form: .bars).chartYAxis { AxisMarks(position: .trailing) }.chartXAxis(.hidden).frame(width: 126, height: 106).probe("bare")
                TrailingNames(form: .bars, names: ["North", "South", "East", "West", "Up", "Down"]).chartYAxis { AxisMarks(position: .trailing) }.frame(width: 126, height: 106).probe("thin")
                TrailingNames(form: .bars).chartYAxis { AxisMarks(preset: .aligned, position: .trailing) }.frame(width: 126, height: 106).probe("aligned")
            }
            HStack(alignment: .top, spacing: 50) {
                TrailingNames(form: .bars).chartYAxis { AxisMarks(preset: .extended, position: .leading) }.frame(width: 126, height: 106).probe("leadingExtended")
                TrailingNames(form: .bars).chartYAxis { AxisMarks(preset: .aligned) }.frame(width: 126, height: 106).probe("automaticAligned")
                TrailingNames(form: .bars).chartYAxis { AxisMarks { AxisGridLine(); AxisTick(); AxisValueLabel() } }.frame(width: 126, height: 106).probe("automaticTicks")
            }
        }
        .padding(20)
        .probe("stack")
    }
    public static let iOSTrailingNames = Fixture("ios/charts/trailing-names", size: trailingNames.size) { trailingNames.content() }.platform(.iOS)

    struct TrailingNames: View {
        enum Form { case cells, bars, points }
        let form: Form
        var names = ["North", "South", "East"]
        var body: some View {
            Chart(0..<names.count, id: \.self) { i in
                switch form {
                case .cells:
                    RectangleMark(x: .value("X", "P"), y: .value("Y", names[i]))
                    RectangleMark(x: .value("X", "Q"), y: .value("Y", names[i]))
                case .bars: BarMark(x: .value("X", Double(i % 3 * 2 + 3)), y: .value("Y", names[i]))
                case .points: PointMark(x: .value("X", Double(i % 3 * 2 + 3)), y: .value("Y", names[i]))
                }
            }
        }
    }

    /// Function plots that are steep at the ends of their domain, and ones without a domain:
    /// alone, beside points, beside another function and over a fixed axis
    /// (`charts/function-ends`).
    public static let functionEnds = Fixture("charts/function-ends", size: CGSize(width: 520, height: 330)) {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 20) {
                Chart { LinePlot(x: "x", y: "y", domain: 0...4) { exp($0) } }.chartXAxis(.hidden).chartYAxis(.hidden).frame(width: 146, height: 88).probe("rising")
                Chart { AreaPlot(x: "x", y: "y", domain: -3...1) { $0 * $0 * $0 } }.chartXAxis(.hidden).chartYAxis(.hidden).frame(width: 146, height: 88).probe("falling")
                Chart { AreaPlot(x: "x", yStart: "low", yEnd: "high", domain: 0...3) { (yStart: -$0 * $0, yEnd: exp($0)) } }
                    .chartXAxis(.hidden).chartYAxis(.hidden).frame(width: 146, height: 88).probe("band")
            }
            HStack(alignment: .top, spacing: 20) {
                Chart { LinePlot(x: "x", y: "y", t: "t", domain: 0...3) { (x: $0 * $0, y: 9 - exp($0)) } }.chartXAxis(.hidden).chartYAxis(.hidden).frame(width: 146, height: 88).probe("curve")
                Chart { LinePlot(x: "x", y: "y") { $0 * $0 } }.frame(width: 146, height: 88).probe("alone")
                Chart { LinePlot(x: "x", y: "y") { $0 / 2 }; FunctionPoints(xs: [3, 47]) }.frame(width: 146, height: 88).probe("besidePoints")
            }
            HStack(alignment: .top, spacing: 20) {
                Chart { LinePlot(x: "x", y: "y") { $0 / 2 }; FunctionPoints(xs: [2, 9]) }.chartXAxis(.hidden).chartYAxis(.hidden).frame(width: 146, height: 88).probe("besideBare")
                Chart { LinePlot(x: "x", y: "y") { 6 - $0 }; LinePlot(x: "x", y: "y", domain: 1...6) { $0 } }.frame(width: 146, height: 88).probe("besideFunction")
                Chart { AreaPlot(x: "x", y: "y") { $0 * $0 } }.chartXScale(domain: 0...4).frame(width: 146, height: 88).probe("fixedAxis")
            }
        }
        .padding(18)
        .probe("stack")
    }
    public static let iOSFunctionEnds = Fixture("ios/charts/function-ends", size: functionEnds.size) { functionEnds.content() }.platform(.iOS)

    struct FunctionPoints: ChartContent {
        let xs: [Double]
        var body: some ChartContent {
            ForEach(xs, id: \.self) { PointMark(x: .value("x", $0), y: .value("y", $0 / 3)) }
        }
    }

    /// Legends that leave the plot no room (`charts/legend-crowded`): six long names below and
    /// above charts 80 and 50 pt high, and below one without an x axis.
    public static let legendCrowded = Fixture("charts/legend-crowded", size: CGSize(width: 320, height: 520)) {
        VStack(spacing: 44) {
            ManySeriesChart(count: 6, long: true).frame(height: 80).probe("below80")
            ManySeriesChart(count: 6, long: true).chartLegend(position: .top).frame(height: 80).probe("above80")
            ManySeriesChart(count: 6, long: true).chartXAxis(.hidden).frame(height: 70).probe("noAxis70")
            ManySeriesChart(count: 6, long: true).frame(height: 50).probe("below50")
            Color.clear.frame(height: 1)
        }
        .padding(16)
    }
    public static let iOSLegendCrowded = Fixture("ios/charts/legend-crowded", size: legendCrowded.size) { legendCrowded.content() }.platform(.iOS)

    /// The areas `symbolSize(by:)` gives and the sizes its legend shows (`charts/symbol-sizes`):
    /// values away from zero, round it and below it, then with a range and with a domain given.
    public static let symbolSizes = Fixture("charts/symbol-sizes", size: CGSize(width: 620, height: 400)) {
        HStack(alignment: .top, spacing: 12) {
            VStack(spacing: 8) {
                SymbolSizesChart(values: [10, 15, 20]).probe("tens")
                SymbolSizesChart(values: [-5, 0, 5]).probe("roundZero")
                SymbolSizesChart(values: [-10, -5]).probe("negative")
                SymbolSizesChart(values: [7]).probe("one")
            }
            VStack(spacing: 8) {
                SymbolSizesChart(values: [90, 100]).probe("hundred")
                SymbolSizesChart(values: [20, 21]).chartSymbolSizeScale(range: 50...500).probe("range")
                SymbolSizesChart(values: [3, 12]).chartSymbolSizeScale(range: 50...500).probe("rangePastZero")
                SymbolSizesChart(values: [1, 26]).chartSymbolSizeScale(domain: 0...40).probe("domain")
            }
        }
        .padding(16)
    }
    public static let iOSSymbolSizes = Fixture("ios/charts/symbol-sizes", size: symbolSizes.size) { symbolSizes.content() }.platform(.iOS)

    struct SymbolSizesChart: View {
        let values: [Double]
        var body: some View {
            Chart(0..<values.count, id: \.self) { index in
                PointMark(x: .value("X", Double(index) + 0.5), y: .value("Y", 0.5))
                    .symbolSize(by: .value("Weight", values[index]))
            }
            .chartXScale(domain: 0...3).chartYScale(domain: 0...1)
            .chartXAxis(.hidden).chartYAxis(.hidden)
            .frame(height: 86)
        }
    }

    struct ManySeriesChart: View {
        let count: Int
        let long: Bool
        var body: some View {
            Chart(0..<count, id: \.self) { index in
                BarMark(x: .value("X", index), y: .value("Y", index % 4 + 1))
                    .foregroundStyle(by: .value("Series", long ? "Series number \(index)" : "S\(index)"))
            }
        }
    }

    /// Bars and rectangles on continuous axes (`charts/continuous-bars`): their automatic
    /// width by count and plot size, across y, on dates without a unit, and stacked.
    public static let continuousBars = Fixture("charts/continuous-bars", size: CGSize(width: 560, height: 420)) {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                ContinuousBars(xs: [0, 1], kind: .bars).probe("two")
                ContinuousBars(xs: [0, 1, 2, 3], kind: .bars).probe("four")
                ContinuousBars(xs: Array(0..<24).map(Double.init), kind: .bars).probe("many")
            }
            HStack(spacing: 8) {
                ContinuousBars(xs: [0, 0.5, 2, 3], kind: .bars).probe("uneven")
                ContinuousBars(xs: [0, 1, 2, 3], kind: .sideways).probe("sideways")
                ContinuousBars(xs: [0, 1, 2, 3], kind: .dates).probe("dates")
            }
            HStack(spacing: 8) {
                ContinuousBars(xs: [0, 1, 2, 3], kind: .stacked).probe("stacked")
                ContinuousBars(xs: [0, 1, 2, 3], kind: .rectangles).probe("rectangles")
                ContinuousBars(xs: [0, 1, 2, 3], kind: .ranges).probe("ranges")
            }
        }
        .padding(8)
    }

    struct ContinuousBars: View {
        enum Kind { case bars, sideways, dates, stacked, rectangles, ranges }
        let xs: [Double]
        let kind: Kind
        var body: some View { chart.fixedChartDates(ChartFixtures.fixedCalendar) }
        @ViewBuilder private var chart: some View {
            Chart(Array(xs.enumerated()), id: \.offset) { entry in
                let height = Double(entry.offset % 3 + 1)
                switch kind {
                case .bars: BarMark(x: .value("X", entry.element), y: .value("Y", height))
                case .sideways: BarMark(x: .value("X", height), y: .value("Y", entry.element))
                case .dates: BarMark(x: .value("X", DateFormChart.date((2026, 1, 6 + entry.offset, 0, 0, 0))), y: .value("Y", height))
                case .stacked:
                    BarMark(x: .value("X", entry.element), y: .value("Y", height)).foregroundStyle(.blue)
                    BarMark(x: .value("X", entry.element), y: .value("Y", 1)).foregroundStyle(.green)
                case .rectangles: RectangleMark(x: .value("X", entry.element), y: .value("Y", height))
                case .ranges: BarMark(x: .value("X", entry.element), yStart: .value("Low", height - 0.5), yEnd: .value("High", height + 1))
                }
            }
            .chartXAxis(.hidden).chartYAxis(.hidden)
        }
    }

    /// Bar and rectangle sizes given on continuous axes (`charts/continuous-sizes`): a ratio of
    /// a half and of one, insets of 2 and 10, a fixed 20; a half ratio over uneven gaps, for
    /// one bar alone and on dates; dates with a day unit, automatic and at a half ratio;
    /// rectangles at a half ratio both ways and with insets.
    public static let continuousSizes = Fixture("charts/continuous-sizes", size: CGSize(width: 560, height: 420)) {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                SizedBars(xs: [0, 1, 2, 3], kind: .bars(.ratio(0.5))).probe("half")
                SizedBars(xs: [0, 1, 2, 3], kind: .bars(.ratio(1))).probe("whole")
                SizedBars(xs: [0, 1, 2, 3], kind: .bars(.inset(2))).probe("inset2")
            }
            HStack(spacing: 8) {
                SizedBars(xs: [0, 1, 2, 3], kind: .bars(.inset(10))).probe("inset10")
                SizedBars(xs: [0, 1, 2, 3], kind: .bars(.fixed(20))).probe("fixed")
                SizedBars(xs: [0, 0.5, 2, 3], kind: .bars(.ratio(0.5))).probe("unevenHalf")
            }
            HStack(spacing: 8) {
                SizedBars(xs: [2], kind: .bars(.ratio(0.5))).probe("aloneHalf")
                SizedBars(xs: [0, 1, 2, 3], kind: .dates(.ratio(0.5), unit: false)).probe("datesHalf")
                SizedBars(xs: [0, 1, 2, 3], kind: .dates(.automatic, unit: true)).probe("dayUnit")
            }
            HStack(spacing: 8) {
                SizedBars(xs: [0, 1, 2, 3], kind: .dates(.ratio(0.5), unit: true)).probe("dayUnitHalf")
                SizedBars(xs: [0, 1, 2, 3], kind: .rectangles(.ratio(0.5))).probe("rectHalf")
                SizedBars(xs: [0, 1, 2, 3], kind: .rectangles(.inset(3))).probe("rectInset")
            }
        }
        .padding(8)
    }

    /// Sizes left unmeasured by `charts/continuous-sizes` (`charts/size-forms`): negative
    /// insets on numbers and on categories, given sizes on stacked and on dodged bars over
    /// numbers, and position ranges on a band scale: inside the plot, past it, on both axes.
    public static let sizeForms = Fixture("charts/size-forms", size: CGSize(width: 560, height: 320)) {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                SizedBars(xs: [0, 1, 2, 3], kind: .bars(.inset(-4))).probe("negativeInset")
                SizeFormBars(kind: .categories(.inset(-6))).probe("categoryNegative")
                SizeFormBars(kind: .stacked(.fixed(16))).probe("stackedFixed")
            }
            HStack(spacing: 8) {
                SizeFormBars(kind: .stacked(.inset(6))).probe("stackedInset")
                SizeFormBars(kind: .dodged(.fixed(10))).probe("dodgedFixed")
                SizeFormBars(kind: .dodged(.automatic)).probe("dodgedAutomatic")
            }
            HStack(spacing: 8) {
                SizeFormBars(kind: .categories(.automatic)).chartXScale(range: 30...120).probe("bandRange")
                SizeFormBars(kind: .categories(.automatic)).chartXScale(range: 30...260).probe("bandPast")
                SizeFormBars(kind: .categories(.ratio(0.5))).chartXScale(range: 20...150).chartYScale(range: 10...60).probe("bandBoth")
            }
        }
        .padding(8)
        .probe("stack")
    }

    /// Odds left unmeasured (`charts/mark-odds`). Row 0: bars dodged along y on category rows,
    /// dodged bars with a span of 30 pt, with a span of a ratio. Row 1: rectangles of
    /// automatic size on two continuous axes, a Catmull-Rom line of alpha 2, a cardinal line
    /// of tension -0.5. Row 2: a cardinal line of tension 1.5, a symmetric log scale with a
    /// slope of 5 at zero, the same with a slope of 0.2.
    public static let markOdds = Fixture("charts/mark-odds", size: CGSize(width: 560, height: 320)) {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                MarkOddsChart(kind: .dodgedRows).probe("dodgedRows")
                MarkOddsChart(kind: .span(.fixed(30))).probe("spanFixed")
                MarkOddsChart(kind: .span(.ratio(0.5))).probe("spanRatio")
            }
            HStack(spacing: 8) {
                MarkOddsChart(kind: .rectangles).probe("rectangles")
                InterpolationChart(method: .catmullRom(alpha: 2), area: false).probe("alphaTwo")
                InterpolationChart(method: .cardinal(tension: -0.5), area: false).probe("tensionNegative")
            }
            HStack(spacing: 8) {
                InterpolationChart(method: .cardinal(tension: 1.5), area: false).probe("tensionOver")
                ScaleChart(values: [-40, -2, 3, 60]).chartYScale(type: .symmetricLog(slopeAtZero: 5)).probe("slopeFive")
                ScaleChart(values: [-40, -2, 3, 60]).chartYScale(type: .symmetricLog(slopeAtZero: 0.2)).probe("slopeFifth")
            }
            .frame(height: 100)
        }
        .padding(8)
        .probe("stack")
    }

    /// The size a chart takes (`charts/chart-sizes`): its own (offered nothing), its own
    /// across or down only, with a legend and with a side legend, beside a text in a row,
    /// and in a frame of nothing.
    public static let chartSizes = Fixture("charts/chart-sizes", size: CGSize(width: 480, height: 260)) {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                SizedChart(legend: false).fixedSize().probe("own")
                SizedChart(legend: true).fixedSize().probe("ownLegend")
                SizedChart(legend: true).chartLegend(position: .trailing).fixedSize().probe("ownSideLegend")
                SizedChart(legend: false).frame(width: 0, height: 0).probe("none")
                SizedChart(legend: false).fixedSize(horizontal: true, vertical: false).probe("ownAcross")
            }
            .frame(height: 110)
            HStack(alignment: .top, spacing: 8) {
                SizedChart(legend: false).fixedSize(horizontal: false, vertical: true).probe("ownDown")
                Text("Beside").probe("beside")
                SizedChart(legend: true).frame(maxWidth: 60).probe("narrow")
            }
        }
        .padding(8)
        .probe("stack")
    }

    /// Band labels with less room than they need (`charts/band-labels`): short names in
    /// bands narrower than they are, one long word, two words, three words in wider bands,
    /// and long names beside sideways bars in a narrow chart.
    public static let bandLabels = Fixture("charts/band-labels", size: CGSize(width: 520, height: 250)) {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                BandLabelChart(names: ["K0", "K1", "K2", "K3"]).frame(width: 60, height: 100).probe("tight")
                BandLabelChart(names: ["K0", "K1", "K2", "K3"]).frame(width: 40, height: 100).probe("tighter")
                BandLabelChart(names: ["Monday", "Tuesday", "Friday", "Sunday"]).frame(width: 90, height: 100).probe("word")
                BandLabelChart(names: ["ab cd", "ef gh", "ij kl", "mn op"]).frame(width: 90, height: 100).probe("words")
                BandLabelChart(names: ["One long name", "Another long one", "Short"]).frame(width: 150, height: 100).probe("phrases")
            }
            HStack(alignment: .top, spacing: 10) {
                BandLabelChart(names: ["One long name", "Another long one", "Short"], sideways: true).frame(width: 90, height: 100).probe("sideways")
                BandLabelChart(names: ["One long name", "Another long one", "Short"], sideways: true).frame(width: 200, height: 100).probe("sidewaysWide")
                BandLabelChart(names: ["Wednesday", "Thursday"]).frame(width: 150, height: 100).probe("fits")
            }
        }
        .padding(10)
        .probe("stack")
    }

    struct BandLabelChart: View {
        let names: [String]
        var sideways = false
        var body: some View {
            Chart {
                ForEach(Array(names.enumerated()), id: \.offset) { entry in
                    if sideways {
                        BarMark(x: .value("X", Double(entry.offset + 1)), y: .value("Y", entry.element))
                    } else {
                        BarMark(x: .value("X", entry.element), y: .value("Y", Double(entry.offset + 1)))
                    }
                }
            }
            .chartYAxis(sideways ? .automatic : .hidden)
            .chartXAxis(sideways ? .hidden : .automatic)
        }
    }

    /// The plot area's own style and the views over and under a chart (`charts/plot-styles`):
    /// `chartPlotStyle` with a tint behind, an opaque fill behind, a border, a clip, a view
    /// over it, a height and a width of its own; `chartBackground` and `chartOverlay` with
    /// the plot's frame from the proxy.
    public static let plotStyles = Fixture("charts/plot-styles", size: CGSize(width: 520, height: 370)) {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                PlotStyleChart().chartPlotStyle { $0.background(Color.yellow.opacity(0.3)) }.frame(width: 160, height: 100).probe("tinted")
                PlotStyleChart().chartPlotStyle { $0.background(Color(red: 0.8, green: 0.9, blue: 1)) }.frame(width: 160, height: 100).probe("filled")
                PlotStyleChart().chartPlotStyle { $0.border(Color.red, width: 2) }.frame(width: 160, height: 100).probe("bordered")
            }
            HStack(alignment: .top, spacing: 10) {
                PlotStyleChart().chartPlotStyle { $0.clipShape(Capsule()) }.frame(width: 160, height: 100).probe("clipped")
                PlotStyleChart().chartPlotStyle { $0.overlay(alignment: .topLeading) { Color.green.opacity(0.4).frame(width: 30, height: 20) } }
                    .frame(width: 160, height: 100).probe("covered")
                PlotStyleChart().chartPlotStyle { $0.frame(height: 50).background(Color.yellow.opacity(0.3)) }.frame(width: 160).probe("ownHeight")
            }
            .frame(height: 100, alignment: .top)
            HStack(alignment: .top, spacing: 10) {
                PlotStyleChart().chartPlotStyle { $0.frame(width: 80).background(Color.yellow.opacity(0.3)) }.frame(height: 100).probe("ownWidth")
                PlotStyleChart()
                    .chartBackground { proxy in
                        GeometryReader { geometry in
                            if let frame = proxy.plotFrame {
                                let plot = geometry[frame]
                                Color.green.opacity(0.3).frame(width: plot.width / 2, height: plot.height).offset(x: plot.minX, y: plot.minY)
                            }
                        }
                    }
                    .frame(width: 160, height: 100).probe("under")
                PlotStyleChart()
                    .chartOverlay { proxy in
                        GeometryReader { geometry in
                            if let frame = proxy.plotFrame {
                                let plot = geometry[frame]
                                Rectangle().stroke(Color.red, lineWidth: 2).frame(width: plot.width, height: plot.height / 2).offset(x: plot.minX, y: plot.minY)
                            }
                        }
                    }
                    .frame(width: 160, height: 100).probe("over")
            }
            .frame(height: 100, alignment: .top)
        }
        .padding(10)
        .probe("stack")
    }

    /// Effects on marks (`charts/mark-effects`): a shadow on bars, a blur on points, a clip
    /// shape on bars, a later mark under an earlier one by `zIndex`, and a gradient across
    /// each bar or across the plot area (`alignsMarkStylesWithPlotArea`).
    public static let markEffects = Fixture("charts/mark-effects", size: CGSize(width: 520, height: 250)) {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                MarkEffectChart(kind: .shadow).probe("shadow")
                MarkEffectChart(kind: .blur).probe("blur")
                MarkEffectChart(kind: .clip).probe("clip")
            }
            HStack(alignment: .top, spacing: 10) {
                MarkEffectChart(kind: .order).probe("order")
                MarkEffectChart(kind: .gradient(aligned: false)).probe("ownGradient")
                MarkEffectChart(kind: .gradient(aligned: true)).probe("plotGradient")
            }
        }
        .padding(10)
        .probe("stack")
    }

    struct MarkEffectChart: View {
        enum Kind { case shadow, blur, clip, order, gradient(aligned: Bool) }
        let kind: Kind
        var body: some View {
            Chart {
                ForEach(0..<3, id: \.self) { index in
                    let height = Double(index + 1)
                    switch kind {
                    case .shadow:
                        BarMark(x: .value("X", "K\(index)"), y: .value("Y", height)).shadow(color: .black.opacity(0.5), radius: 4, x: 3, y: 3)
                    case .blur:
                        BarMark(x: .value("X", "K\(index)"), y: .value("Y", height)).blur(radius: CGFloat(index) * 2)
                    case .clip:
                        BarMark(x: .value("X", "K\(index)"), y: .value("Y", height)).clipShape(Capsule())
                    case .order:
                        BarMark(x: .value("X", "K\(index)"), y: .value("Y", height), width: .ratio(1.3)).foregroundStyle(index == 1 ? Color.orange : Color.blue).zIndex(index == 1 ? -1 : 0)
                    case .gradient(let aligned):
                        BarMark(x: .value("X", "K\(index)"), y: .value("Y", height))
                            .foregroundStyle(LinearGradient(colors: [.red, .blue], startPoint: .bottomLeading, endPoint: .topTrailing))
                            .alignsMarkStylesWithPlotArea(aligned)
                    }
                }
            }
            .chartXAxis(.hidden).chartYAxis(.hidden)
            .frame(width: 160, height: 110)
        }
    }

    /// `charts/mark-effects` on iOS.
    public static let iOSMarkEffects = Fixture("ios/charts/mark-effects", size: markEffects.size) { markEffects.content() }.platform(.iOS)

    /// `shadow(color:radius:x:y:)` on the other marks: a line, an area, points, a pie's
    /// sectors, rules, and bars that are faded or blurred too.
    public static let markShadows = Fixture("charts/mark-shadows", size: CGSize(width: 520, height: 250)) {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                MarkShadowChart(kind: .line).probe("line")
                MarkShadowChart(kind: .area).probe("area")
                MarkShadowChart(kind: .point).probe("point")
            }
            HStack(alignment: .top, spacing: 10) {
                MarkShadowChart(kind: .sector).probe("sector")
                MarkShadowChart(kind: .rule).probe("rule")
                MarkShadowChart(kind: .mixed).probe("mixed")
            }
        }
        .padding(10)
        .background(Color.white)
        .probe("stack")
    }
    /// `charts/mark-shadows` on iOS.
    public static let iOSMarkShadows = Fixture("ios/charts/mark-shadows", size: markShadows.size) { markShadows.content() }.platform(.iOS)

    /// The tips of sectors of half a turn and more with an `angularInset`, and of whole turns
    /// (`charts/sector-tips`): 180, 240, 300 and 350 degrees, a whole turn, one with corners.
    public static let sectorTips = Fixture("charts/sector-tips", size: CGSize(width: 520, height: 180)) {
        HStack(spacing: 10) {
            ForEach([180.0, 240, 300, 350, 360], id: \.self) { degrees in
                VStack(spacing: 10) {
                    SectorTipChart(degrees: degrees, hole: 0, corner: 0)
                    SectorTipChart(degrees: degrees, hole: degrees == 360 ? 0.4 : 0, corner: 6)
                }
                .probe("turn\(Int(degrees))")
            }
        }
        .padding(10)
        .probe("stack")
    }
    /// `charts/sector-tips` on iOS.
    public static let iOSSectorTips = Fixture("ios/charts/sector-tips", size: sectorTips.size) { sectorTips.content() }.platform(.iOS)

    struct SectorTipChart: View {
        let degrees: Double, hole: Double, corner: CGFloat
        var body: some View {
            Chart {
                SectorMark(angle: .value("Turn", degrees), innerRadius: .ratio(hole), angularInset: 3).cornerRadius(corner).foregroundStyle(Color.blue)
                if degrees < 360 {
                    SectorMark(angle: .value("Turn", 360 - degrees), innerRadius: .ratio(hole), angularInset: 3).cornerRadius(corner).foregroundStyle(Color.orange)
                }
            }
            .frame(width: 75, height: 75)
        }
    }

    /// One modifier given twice, on the mark and on the mark in a `Plot`, and a shadow and a
    /// blur in both orders (`charts/repeated-modifiers`).
    public static let repeatedModifiers = Fixture("charts/repeated-modifiers", size: CGSize(width: 520, height: 250)) {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                RepeatedModifierChart { x, y in BarMark(x: x, y: y).foregroundStyle(.red).foregroundStyle(.green) }
                RepeatedModifierChart { x, y in Plot { BarMark(x: x, y: y).foregroundStyle(.red) }.foregroundStyle(.green) }
                RepeatedModifierChart { x, y in BarMark(x: x, y: y).foregroundStyle(.red).foregroundStyle(by: .value("Kind", "A")) }
                RepeatedModifierChart { x, y in BarMark(x: x, y: y).foregroundStyle(by: .value("Kind", "A")).foregroundStyle(.red) }
                RepeatedModifierChart { x, y in BarMark(x: x, y: y).opacity(0.2).opacity(0.6) }
                RepeatedModifierChart { x, y in Plot { BarMark(x: x, y: y).opacity(0.6) }.opacity(0.2) }
            }
            HStack(spacing: 10) {
                RepeatedModifierChart { x, y in BarMark(x: x, y: y).cornerRadius(10).cornerRadius(1) }
                RepeatedModifierChart { x, y in LineMark(x: x, y: y).lineStyle(StrokeStyle(lineWidth: 6)).lineStyle(StrokeStyle(lineWidth: 1)) }
                RepeatedModifierChart { x, y in LineMark(x: x, y: y).interpolationMethod(.stepCenter).interpolationMethod(.linear) }
                RepeatedModifierChart { x, y in PointMark(x: x, y: y).symbol(.square).symbol(.triangle).symbolSize(150).symbolSize(20) }
                RepeatedModifierChart { x, y in BarMark(x: x, y: y).clipShape(Circle()).clipShape(Rectangle().inset(by: 8)) }
                RepeatedModifierChart { x, y in BarMark(x: x, y: y).offset(x: 4).offset(x: 6, y: -5) }
            }
            HStack(spacing: 10) {
                RepeatedModifierChart { x, y in BarMark(x: x, y: y).shadow(color: .red, radius: 1, y: 8).blur(radius: 3) }
                RepeatedModifierChart { x, y in BarMark(x: x, y: y).blur(radius: 3).shadow(color: .red, radius: 1, y: 8) }
                RepeatedModifierChart { x, y in BarMark(x: x, y: y).shadow(color: .red, radius: 1, y: 8).shadow(color: .green, radius: 1, x: -6) }
                RepeatedModifierChart { x, y in BarMark(x: x, y: y).blur(radius: 2).blur(radius: 4) }
                RepeatedModifierChart { x, y in BarMark(x: x, y: y).clipShape(Circle()).shadow(color: .red, radius: 1, y: 8) }
                RepeatedModifierChart { x, y in BarMark(x: x, y: y).shadow(color: .red, radius: 1, y: 8).clipShape(Circle()) }
            }
        }
        .padding(10)
        .background(Color.white)
        .probe("stack")
    }
    /// `charts/repeated-modifiers` on iOS.
    public static let iOSRepeatedModifiers = Fixture("ios/charts/repeated-modifiers", size: repeatedModifiers.size) { repeatedModifiers.content() }.platform(.iOS)

    /// What colours a mark without a style: a `tint`, a `foregroundStyle` and an `accentColor`
    /// round the chart, a mark in `.tint`, both of the last two, and a lower level
    /// (`charts/chart-foreground`).
    public static let chartForeground = Fixture("charts/chart-foreground", size: CGSize(width: 520, height: 90)) {
        HStack(spacing: 10) {
            RepeatedModifierChart { x, y in BarMark(x: x, y: y) }.tint(.green)
            RepeatedModifierChart { x, y in BarMark(x: x, y: y) }.foregroundStyle(.green)
            RepeatedModifierChart { x, y in BarMark(x: x, y: y) }.accentColor(.green)
            RepeatedModifierChart { x, y in BarMark(x: x, y: y).foregroundStyle(.tint) }.tint(.green)
            RepeatedModifierChart { x, y in BarMark(x: x, y: y) }.accentColor(.green).foregroundStyle(.red)
            RepeatedModifierChart { x, y in BarMark(x: x, y: y) }.foregroundStyle(.secondary)
        }
        .padding(10)
        .background(Color.white)
        .probe("stack")
    }
    /// `charts/chart-foreground` on iOS.
    public static let iOSChartForeground = Fixture("ios/charts/chart-foreground", size: chartForeground.size) { chartForeground.content() }.platform(.iOS)

    struct RepeatedModifierChart<C: ChartContent>: View {
        @ChartContentBuilder let mark: (PlottableValue<Double>, PlottableValue<Double>) -> C
        var body: some View {
            Chart {
                ForEach([2.0, 5.0, 8.0], id: \.self) { x in mark(.value("X", x), .value("Y", x + 1)) }
            }
            .chartXAxis(.hidden).chartYAxis(.hidden).chartLegend(.hidden)
            .chartXScale(domain: 0...10).chartYScale(domain: 0...10)
            .frame(width: 75, height: 70)
        }
    }

    struct MarkShadowChart: View {
        enum Kind { case line, area, point, sector, rule, mixed }
        let kind: Kind
        var body: some View {
            Chart {
                ForEach(0..<3, id: \.self) { index in
                    let height = Double(index + 1)
                    switch kind {
                    case .line:
                        LineMark(x: .value("X", index), y: .value("Y", height)).shadow(color: .black.opacity(0.5), radius: 4, x: 3, y: 3)
                    case .area:
                        AreaMark(x: .value("X", index), y: .value("Y", height)).shadow(color: .black.opacity(0.5), radius: 4, x: 3, y: 3)
                    case .point:
                        PointMark(x: .value("X", index), y: .value("Y", height)).symbolSize(200).shadow(color: .black.opacity(0.5), radius: 4, x: 3, y: 3)
                    case .sector:
                        SectorMark(angle: .value("Y", height), angularInset: 4).foregroundStyle(index == 1 ? Color.orange : Color.blue)
                            .shadow(color: .black.opacity(0.5), radius: 4, x: 3, y: 3)
                    case .rule:
                        RuleMark(y: .value("Y", height)).lineStyle(StrokeStyle(lineWidth: 6)).shadow(color: .black.opacity(0.5), radius: 4, x: 3, y: 3)
                    case .mixed:
                        BarMark(x: .value("X", "K\(index)"), y: .value("Y", height)).cornerRadius(index == 0 ? 0 : 8).opacity(index == 2 ? 0.5 : 1)
                            .shadow(color: .red, radius: index == 1 ? 1 : 4, y: 4)
                    }
                }
            }
            .chartXAxis(.hidden).chartYAxis(.hidden)
            .frame(width: 160, height: 110)
        }
    }

    /// The axes' own styles and a scrollable chart at rest (`charts/axis-styles`):
    /// `chartXAxisStyle` and `chartYAxisStyle` with a fill behind, a border and a height of
    /// their own, and `chartScrollableAxes` with a visible domain shorter than the data.
    public static let axisStyles = Fixture("charts/axis-styles", size: CGSize(width: 520, height: 360)) {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                PlotStyleChart().chartXAxisStyle { $0.background(Color.yellow.opacity(0.3)) }.frame(width: 160, height: 100).probe("xFilled")
                PlotStyleChart().chartYAxisStyle { $0.background(Color.yellow.opacity(0.3)) }.frame(width: 160, height: 100).probe("yFilled")
                PlotStyleChart().chartXAxisStyle { $0.border(Color.red, width: 1) }.chartYAxisStyle { $0.border(Color.green, width: 1) }
                    .frame(width: 160, height: 100).probe("bordered")
            }
            HStack(alignment: .top, spacing: 10) {
                PlotStyleChart().chartXAxisStyle { $0.frame(height: 40).background(Color.yellow.opacity(0.3)) }.frame(width: 160, height: 100).probe("xTall")
                ScrollableChart().chartScrollableAxes(.horizontal).chartXVisibleDomain(length: 4).frame(width: 160, height: 100).probe("scrollable")
                ScrollableChart().chartScrollableAxes(.horizontal).frame(width: 160, height: 100).probe("scrollableWhole")
            }
            HStack(alignment: .top, spacing: 10) {
                ScrollableChart(count: 8).chartScrollableAxes(.horizontal).frame(width: 160, height: 100).probe("scrollableEight")
                ScrollableChart(count: 21).chartScrollableAxes(.horizontal).frame(width: 160, height: 100).probe("scrollableTwentyOne")
                ScrollableChart(count: 12).chartScrollableAxes(.vertical).chartYVisibleDomain(length: 2).frame(width: 160, height: 100).probe("scrollableDown")
            }
        }
        .padding(10)
        .probe("stack")
    }

    struct ScrollableChart: View {
        var count = 12
        var body: some View {
            Chart {
                ForEach(0..<count, id: \.self) { index in
                    LineMark(x: .value("X", Double(index)), y: .value("Y", Double(index % 4)))
                    PointMark(x: .value("X", Double(index)), y: .value("Y", Double(index % 4)))
                }
            }
        }
    }

    /// Axis mark presets and label options (`charts/label-options`): the `.aligned`,
    /// `.extended` and `.inset` presets on both axes, labels turned upright both ways, and
    /// labels with a spacing of their own across and down.
    public static let labelOptions = Fixture("charts/label-options", size: CGSize(width: 520, height: 355)) {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                LabelOptionChart(kind: .preset(.aligned)).probe("aligned")
                LabelOptionChart(kind: .preset(.extended)).probe("extended")
                LabelOptionChart(kind: .preset(.inset)).probe("inset")
            }
            HStack(alignment: .top, spacing: 10) {
                LabelOptionChart(kind: .orientation(.vertical)).probe("upright")
                LabelOptionChart(kind: .orientation(.verticalReversed)).probe("uprightReversed")
                LabelOptionChart(kind: .spacing(12)).probe("spaced")
            }
            HStack(alignment: .top, spacing: 10) {
                LabelOptionChart(kind: .preset(.automatic)).probe("automatic")
                LabelOptionChart(kind: .spacing(0)).probe("unspaced")
                LabelOptionChart(kind: .orientation(.horizontal)).probe("level")
            }
        }
        .padding(10)
        .probe("stack")
    }

    /// Rectangles placed by one value on each axis without a size (`charts/rectangle-sizes`):
    /// on two continuous axes evenly and unevenly spaced, against categories, against dates,
    /// with only a width given, one alone, and with automatic domains.
    public static let rectangleSizes = Fixture("charts/rectangle-sizes", size: CGSize(width: 560, height: 260)) {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                MoreMarkChart { RectangleSizes.even }.chartXScale(domain: 0...5).chartYScale(domain: 0...5).probe("even")
                MoreMarkChart { RectangleSizes.uneven }.chartXScale(domain: 0...10).chartYScale(domain: 0...5).probe("uneven")
                MoreMarkChart { RectangleSizes.categories }.chartXScale(domain: 0...5).probe("categories")
                MoreMarkChart { RectangleSizes.dates }.chartYScale(domain: 0...5).probe("dates")
            }
            HStack(spacing: 8) {
                MoreMarkChart { RectangleSizes.widthOnly }.chartXScale(domain: 0...5).chartYScale(domain: 0...5).probe("widthOnly")
                MoreMarkChart { RectangleSizes.single }.chartXScale(domain: 0...5).chartYScale(domain: 0...5).probe("single")
                MoreMarkChart { RectangleSizes.even }.probe("automatic")
                MoreMarkChart { RectangleSizes.grid }.chartXScale(domain: 0...4).chartYScale(domain: 0...3).probe("grid")
            }
        }
        .padding(8)
    }

    enum RectangleSizes {
        @ChartContentBuilder static var even: some ChartContent {
            ForEach(1..<5, id: \.self) { i in
                RectangleMark(x: .value("X", Double(i)), y: .value("Y", Double(i)))
            }
        }
        @ChartContentBuilder static var uneven: some ChartContent {
            ForEach([1.0, 2, 4, 8], id: \.self) { x in
                RectangleMark(x: .value("X", x), y: .value("Y", x / 2))
            }
        }
        @ChartContentBuilder static var categories: some ChartContent {
            ForEach(0..<4, id: \.self) { i in
                RectangleMark(x: .value("X", Double(i + 1)), y: .value("Y", MoreMarks.names[i]))
            }
        }
        @ChartContentBuilder static var dates: some ChartContent {
            ForEach(0..<4, id: \.self) { i in
                RectangleMark(x: .value("X", DateFormChart.date((2026, 1, 6 + i * 2, 0, 0, 0))), y: .value("Y", Double(i + 1)))
            }
        }
        @ChartContentBuilder static var widthOnly: some ChartContent {
            ForEach(1..<5, id: \.self) { i in
                RectangleMark(x: .value("X", Double(i)), y: .value("Y", Double(i)), width: .fixed(10))
            }
        }
        @ChartContentBuilder static var single: some ChartContent {
            RectangleMark(x: .value("X", 2.0), y: .value("Y", 3.0))
        }
        @ChartContentBuilder static var grid: some ChartContent {
            ForEach(0..<6, id: \.self) { i in
                RectangleMark(x: .value("X", Double(i % 3) + 1), y: .value("Y", Double(i / 3) + 1))
                    .foregroundStyle(i % 2 == 0 ? Color.blue : Color.orange)
            }
        }
    }

    /// Crowded axis labels under each collision resolution (`charts/label-collisions`): eleven
    /// five-digit labels along 288 pt, automatic, greedy, greedy with a minimum spacing,
    /// truncated and disabled; and seven values up 60 pt, automatic and disabled.
    public static let labelCollisions = Fixture("charts/label-collisions", size: CGSize(width: 320, height: 520)) {
        VStack(spacing: 10) {
            LabelCollisionChart(resolution: .automatic).probe("automatic")
            LabelCollisionChart(resolution: .greedy).probe("greedy")
            LabelCollisionChart(resolution: .greedy(minimumSpacing: 24)).probe("greedySpaced")
            LabelCollisionChart(resolution: .truncate).probe("truncate")
            LabelCollisionChart(resolution: .disabled).probe("disabled")
            HStack(spacing: 10) {
                LabelCollisionChart(resolution: .automatic, upright: true).probe("uprightAutomatic")
                LabelCollisionChart(resolution: .disabled, upright: true).probe("uprightDisabled")
            }
        }
        .padding(16)
    }

    struct LabelCollisionChart: View {
        let resolution: AxisValueLabelCollisionResolution
        var upright = false
        var body: some View {
            Chart {
                ForEach(0..<11, id: \.self) { index in
                    LineMark(x: .value("X", Double(index) * 10000), y: .value("Y", Double(index % 4) * 10000))
                }
            }
            .chartXAxis {
                if upright { AxisMarks() } else {
                    AxisMarks(values: Array(stride(from: 0.0, through: 100000, by: 10000))) { AxisGridLine(); AxisTick(); AxisValueLabel(collisionResolution: resolution) }
                }
            }
            .chartYAxis {
                if upright {
                    AxisMarks(values: Array(stride(from: 0.0, through: 30000, by: 5000))) { AxisGridLine(); AxisTick(); AxisValueLabel(collisionResolution: resolution) }
                } else { AxisMarks() }
            }
            .frame(height: upright ? 90 : 62)
        }
    }

    /// Where an axis label sits against its mark (`charts/label-anchors`): `anchor` at the
    /// top leading corner, the bottom trailing corner and the centre; `centered`;
    /// `offsetsMarks` on and off.
    public static let labelAnchors = Fixture("charts/label-anchors", size: CGSize(width: 520, height: 240)) {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                LabelAnchorChart { AxisValueLabel(anchor: .topLeading) }.probe("topLeading")
                LabelAnchorChart { AxisValueLabel(anchor: .bottomTrailing) }.probe("bottomTrailing")
                LabelAnchorChart { AxisValueLabel(anchor: .center) }.probe("center")
            }
            HStack(alignment: .top, spacing: 10) {
                LabelAnchorChart { AxisValueLabel(centered: true) }.probe("centered")
                LabelAnchorChart { AxisValueLabel(offsetsMarks: true) }.probe("offsets")
                LabelAnchorChart { AxisValueLabel(offsetsMarks: false) }.probe("noOffsets")
            }
        }
        .padding(10)
        .probe("stack")
    }

    struct LabelAnchorChart<Label: AxisMark>: View {
        let label: () -> Label
        init(_ label: @escaping () -> Label) { self.label = label }
        var body: some View {
            Chart {
                ForEach(0..<5, id: \.self) { index in
                    LineMark(x: .value("X", Double(index) * 25), y: .value("Y", Double(index % 3) * 50))
                }
            }
            .chartXAxis { AxisMarks { AxisGridLine(); AxisTick(); label() } }
            .chartYAxis { AxisMarks { AxisGridLine(); AxisTick(); label() } }
            .frame(width: 160, height: 105)
        }
    }

    /// The same options on a band axis (`charts/band-label-options`): bars over four
    /// categories with the `.aligned`, `.extended` and `.inset` presets, labels turned
    /// upright, labels 12 pt down, and sideways bars with inset marks.
    public static let bandLabelOptions = Fixture("charts/band-label-options", size: CGSize(width: 520, height: 240)) {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                BandLabelOptionChart(kind: .preset(.aligned)).probe("aligned")
                BandLabelOptionChart(kind: .preset(.extended)).probe("extended")
                BandLabelOptionChart(kind: .preset(.inset)).probe("inset")
            }
            HStack(alignment: .top, spacing: 10) {
                BandLabelOptionChart(kind: .upright).probe("upright")
                BandLabelOptionChart(kind: .spaced).probe("spaced")
                BandLabelOptionChart(kind: .sideways).probe("sideways")
            }
        }
        .padding(10)
        .probe("stack")
    }

    struct BandLabelOptionChart: View {
        enum Kind { case preset(AxisMarkPreset), upright, spaced, sideways }
        let kind: Kind
        var body: some View {
            let names = ["Alpha", "Beta", "Gamma", "Delta"]
            Group {
                switch kind {
                case .preset(let preset):
                    chart(names, sideways: false).chartXAxis { AxisMarks(preset: preset) }.chartYAxis(.hidden)
                case .upright:
                    chart(names, sideways: false).chartXAxis { AxisMarks { AxisGridLine(); AxisTick(); AxisValueLabel(orientation: .vertical) } }.chartYAxis(.hidden)
                case .spaced:
                    chart(names, sideways: false).chartXAxis { AxisMarks { AxisGridLine(); AxisTick(); AxisValueLabel(horizontalSpacing: 12, verticalSpacing: 12) } }.chartYAxis(.hidden)
                case .sideways:
                    chart(names, sideways: true).chartYAxis { AxisMarks(preset: .inset) }.chartXAxis(.hidden)
                }
            }
            .frame(width: 160, height: 105)
        }

        func chart(_ names: [String], sideways: Bool) -> some View {
            Chart {
                ForEach(0..<4, id: \.self) { index in
                    if sideways {
                        BarMark(x: .value("X", Double(index % 3 + 1)), y: .value("Y", names[index]))
                    } else {
                        BarMark(x: .value("X", names[index]), y: .value("Y", Double(index % 3 + 1)))
                    }
                }
            }
        }
    }

    struct LabelOptionChart: View {
        enum Kind { case preset(AxisMarkPreset), orientation(AxisValueLabelOrientation), spacing(CGFloat) }
        let kind: Kind
        var body: some View {
            let chart = Chart {
                ForEach(0..<5, id: \.self) { index in
                    LineMark(x: .value("X", Double(index) * 25), y: .value("Y", Double(index % 3) * 50))
                }
            }
            Group {
                switch kind {
                case .preset(let preset):
                    chart.chartXAxis { AxisMarks(preset: preset) }.chartYAxis { AxisMarks(preset: preset) }
                case .orientation(let orientation):
                    chart.chartXAxis { AxisMarks { AxisGridLine(); AxisTick(); AxisValueLabel(orientation: orientation) } }
                        .chartYAxis { AxisMarks { AxisGridLine(); AxisTick(); AxisValueLabel(orientation: orientation) } }
                case .spacing(let spacing):
                    chart.chartXAxis { AxisMarks { AxisGridLine(); AxisTick(); AxisValueLabel(horizontalSpacing: spacing, verticalSpacing: spacing) } }
                        .chartYAxis { AxisMarks { AxisGridLine(); AxisTick(); AxisValueLabel(horizontalSpacing: spacing, verticalSpacing: spacing) } }
                }
            }
            .frame(width: 160, height: 105)
        }
    }

    struct PlotStyleChart: View {
        var body: some View {
            Chart {
                ForEach(0..<4, id: \.self) { index in
                    BarMark(x: .value("X", "K\(index)"), y: .value("Y", Double(index % 3 + 1)))
                }
            }
        }
    }

    struct SizedChart: View {
        let legend: Bool
        var body: some View {
            Chart {
                ForEach(0..<3, id: \.self) { index in
                    if legend {
                        BarMark(x: .value("X", "K\(index)"), y: .value("Y", Double(index + 1))).foregroundStyle(by: .value("Kind", index == 0 ? "first" : "second"))
                    } else {
                        BarMark(x: .value("X", "K\(index)"), y: .value("Y", Double(index + 1)))
                    }
                }
            }
        }
    }

    /// Dodged marks with sizes of their own (`charts/dodge-forms`). Row 0: bars on a band
    /// scale dodged with a width of 8 pt, of a ratio of 0.5, of an inset of 3 pt. Row 1: bars
    /// dodged along y with a height of 6 pt, three dodged series, dodged points.
    public static let dodgeForms = Fixture("charts/dodge-forms", size: CGSize(width: 520, height: 236)) {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                DodgeFormChart(kind: .columns(.fixed(8))).probe("fixed")
                DodgeFormChart(kind: .columns(.ratio(0.5))).probe("ratio")
                DodgeFormChart(kind: .columns(.inset(3))).probe("inset")
            }
            HStack(spacing: 8) {
                DodgeFormChart(kind: .rows(.fixed(6))).probe("rows")
                DodgeFormChart(kind: .three).probe("three")
                DodgeFormChart(kind: .points).probe("points")
            }
        }
        .padding(10)
        .frame(width: 520, height: 236, alignment: .topLeading)
        .background(Color.white)
    }

    /// More of `position(by:)` (`charts/dodge-spans`). Row 0: bars dodged on a continuous
    /// axis, the same with a ratio and an inset width, with a fixed span. Row 1: on a band
    /// axis a fixed width with a ratio span and an inset span, dodged rules, dodged lines.
    public static let dodgeSpans = Fixture("charts/dodge-spans", size: CGSize(width: 692, height: 236)) {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                DodgeSpanChart(kind: .numbers(.automatic, .automatic)).probe("numbers")
                DodgeSpanChart(kind: .numbers(.ratio(0.5), .automatic)).probe("numbersRatio")
                DodgeSpanChart(kind: .numbers(.inset(2), .automatic)).probe("numbersInset")
                DodgeSpanChart(kind: .numbers(.automatic, .fixed(24))).probe("numbersSpan")
            }
            HStack(spacing: 8) {
                DodgeSpanChart(kind: .bands(.fixed(6), .ratio(0.5))).probe("sizeAndSpan")
                DodgeSpanChart(kind: .bands(.automatic, .inset(6))).probe("insetSpan")
                DodgeSpanChart(kind: .rules).probe("rules")
                DodgeSpanChart(kind: .lines).probe("lines")
            }
        }
        .padding(10)
        .frame(width: 692, height: 236, alignment: .topLeading)
        .background(Color.white)
    }

    /// What `charts/dodge-more` left (`charts/dodge-sides`): dodged bars along x at numbers
    /// on y, with the automatic span, a ratio span and a fixed span; a ratio and an inset
    /// width in a fixed span on a continuous x axis; and dodged areas that stack.
    public static let dodgeSides = Fixture("charts/dodge-sides", size: CGSize(width: 516, height: 228)) {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                DodgeSideChart().probe("sideways")
                DodgeSideChart(span: .ratio(0.5)).probe("sidewaysRatio")
                DodgeSideChart(height: .fixed(4), span: .fixed(24)).probe("sidewaysFixed")
            }
            HStack(spacing: 8) {
                DodgeSpanChart(kind: .numbers(.ratio(0.5), .fixed(24))).probe("ratioWidth")
                DodgeSpanChart(kind: .numbers(.inset(2), .fixed(24))).probe("insetWidth")
                DodgeSideChart(areas: true).probe("stackedAreas")
            }
        }
        .padding(10)
        .frame(width: 516, height: 228, alignment: .topLeading)
        .background(Color.white)
    }

    /// What `charts/dodge-spans` left (`charts/dodge-more`): on a continuous axis a ratio span,
    /// an inset span and a fixed span with a fixed width; dodged areas on a band axis.
    public static let dodgeMore = Fixture("charts/dodge-more", size: CGSize(width: 692, height: 120)) {
        HStack(spacing: 8) {
            DodgeSpanChart(kind: .numbers(.automatic, .ratio(0.5))).probe("ratioSpan")
            DodgeSpanChart(kind: .numbers(.automatic, .inset(2))).probe("insetSpan")
            DodgeSpanChart(kind: .numbers(.fixed(4), .fixed(24))).probe("fixedBoth")
            DodgeSpanChart(kind: .areas).probe("areas")
        }
        .padding(10)
        .frame(width: 692, height: 120, alignment: .topLeading)
        .background(Color.white)
    }

    struct DodgeSpanChart: View {
        enum Kind { case numbers(MarkDimension, MarkDimension), bands(MarkDimension, MarkDimension), rules, lines, areas }
        let kind: Kind
        var body: some View {
            Chart {
                ForEach(0..<3, id: \.self) { index in
                    let length = Double(index % 3 + 1)
                    switch kind {
                    case .numbers(let width, let span):
                        BarMark(x: .value("X", Double(index)), y: .value("Y", length), width: width).foregroundStyle(.blue).position(by: .value("Kind", "a"), span: span)
                        BarMark(x: .value("X", Double(index)), y: .value("Y", 1), width: width).foregroundStyle(.green).position(by: .value("Kind", "b"), span: span)
                    case .bands(let width, let span):
                        BarMark(x: .value("X", "K\(index)"), y: .value("Y", length), width: width).foregroundStyle(.blue).position(by: .value("Kind", "a"), span: span)
                        BarMark(x: .value("X", "K\(index)"), y: .value("Y", 1), width: width).foregroundStyle(.green).position(by: .value("Kind", "b"), span: span)
                    case .rules:
                        RuleMark(x: .value("X", "K\(index)"), yStart: .value("Low", 0), yEnd: .value("High", length)).foregroundStyle(.blue).position(by: .value("Kind", "a"))
                        RuleMark(x: .value("X", "K\(index)"), yStart: .value("Low", 0), yEnd: .value("High", 1)).foregroundStyle(.green).position(by: .value("Kind", "b"))
                    case .lines:
                        LineMark(x: .value("X", "K\(index)"), y: .value("Y", length), series: .value("S", "a")).foregroundStyle(.blue).position(by: .value("Kind", "a"))
                        LineMark(x: .value("X", "K\(index)"), y: .value("Y", 1), series: .value("S", "b")).foregroundStyle(.green).position(by: .value("Kind", "b"))
                    case .areas:
                        AreaMark(x: .value("X", "K\(index)"), y: .value("Y", length), series: .value("S", "a"), stacking: .unstacked).foregroundStyle(.blue.opacity(0.6)).position(by: .value("Kind", "a"))
                        AreaMark(x: .value("X", "K\(index)"), y: .value("Y", 1), series: .value("S", "b"), stacking: .unstacked).foregroundStyle(.green.opacity(0.6)).position(by: .value("Kind", "b"))
                    }
                }
            }
            .chartXAxis(.hidden).chartYAxis(.hidden).chartLegend(.hidden)
            .frame(width: 160, height: 100)
        }
    }

    /// One chart of `charts/dodge-sides`.
    struct DodgeSideChart: View {
        var height: MarkDimension = .automatic
        var span: MarkDimension = .automatic
        var areas = false
        var body: some View {
            Group {
                if areas {
                    Chart(0..<3, id: \.self) { index in
                        AreaMark(x: .value("X", "K\(index)"), y: .value("Y", Double(index % 3 + 1)), series: .value("S", "a")).foregroundStyle(.blue.opacity(0.6)).position(by: .value("Kind", "a"))
                        AreaMark(x: .value("X", "K\(index)"), y: .value("Y", 1), series: .value("S", "b")).foregroundStyle(.green.opacity(0.6)).position(by: .value("Kind", "b"))
                    }
                } else {
                    Chart(0..<3, id: \.self) { index in
                        BarMark(x: .value("X", Double(index % 3 + 1)), y: .value("Y", Double(index)), height: height).foregroundStyle(.blue).position(by: .value("Kind", "a"), span: span)
                        BarMark(x: .value("X", 1), y: .value("Y", Double(index)), height: height).foregroundStyle(.green).position(by: .value("Kind", "b"), span: span)
                    }
                }
            }
            .chartXAxis(.hidden).chartYAxis(.hidden).chartLegend(.hidden)
            .frame(width: 160, height: 100)
        }
    }

    struct DodgeFormChart: View {
        enum Kind { case columns(MarkDimension), rows(MarkDimension), three, points }
        let kind: Kind
        var body: some View {
            Chart {
                ForEach(0..<3, id: \.self) { index in
                    let length = Double(index % 3 + 1)
                    switch kind {
                    case .columns(let width):
                        BarMark(x: .value("X", "K\(index)"), y: .value("Y", length), width: width).foregroundStyle(.blue).position(by: .value("Kind", "a"))
                        BarMark(x: .value("X", "K\(index)"), y: .value("Y", 1), width: width).foregroundStyle(.green).position(by: .value("Kind", "b"))
                    case .rows(let height):
                        BarMark(x: .value("X", length), y: .value("Y", "K\(index)"), height: height).foregroundStyle(.blue).position(by: .value("Kind", "a"))
                        BarMark(x: .value("X", 1), y: .value("Y", "K\(index)"), height: height).foregroundStyle(.green).position(by: .value("Kind", "b"))
                    case .three:
                        BarMark(x: .value("X", "K\(index)"), y: .value("Y", length)).foregroundStyle(.blue).position(by: .value("Kind", "a"))
                        BarMark(x: .value("X", "K\(index)"), y: .value("Y", 1)).foregroundStyle(.green).position(by: .value("Kind", "b"))
                        BarMark(x: .value("X", "K\(index)"), y: .value("Y", 2)).foregroundStyle(.orange).position(by: .value("Kind", "c"))
                    case .points:
                        PointMark(x: .value("X", "K\(index)"), y: .value("Y", length)).foregroundStyle(.blue).position(by: .value("Kind", "a"))
                        PointMark(x: .value("X", "K\(index)"), y: .value("Y", 1)).foregroundStyle(.green).position(by: .value("Kind", "b"))
                    }
                }
            }
            .chartXAxis(.hidden).chartYAxis(.hidden).chartLegend(.hidden)
            .frame(width: 160, height: 100)
        }
    }

    struct MarkOddsChart: View {
        enum Kind { case dodgedRows, span(MarkDimension), rectangles }
        let kind: Kind
        var body: some View {
            Chart {
                ForEach(0..<3, id: \.self) { index in
                    let length = Double(index % 3 + 1)
                    switch kind {
                    case .dodgedRows:
                        BarMark(x: .value("X", length), y: .value("Y", "K\(index)")).foregroundStyle(.blue).position(by: .value("Kind", "a"))
                        BarMark(x: .value("X", 1), y: .value("Y", "K\(index)")).foregroundStyle(.green).position(by: .value("Kind", "b"))
                    case .span(let span):
                        BarMark(x: .value("X", "K\(index)"), y: .value("Y", length)).foregroundStyle(.blue).position(by: .value("Kind", "a"), span: span)
                        BarMark(x: .value("X", "K\(index)"), y: .value("Y", 1)).foregroundStyle(.green).position(by: .value("Kind", "b"), span: span)
                    case .rectangles:
                        RectangleMark(x: .value("X", Double(index)), y: .value("Y", length))
                    }
                }
            }
            .chartXAxis(.hidden).chartYAxis(.hidden).chartLegend(.hidden)
        }
    }

    struct SizeFormBars: View {
        enum Kind { case categories(MarkDimension), stacked(MarkDimension), dodged(MarkDimension) }
        let kind: Kind
        var body: some View {
            Chart {
                ForEach(0..<4, id: \.self) { index in
                    let height = Double(index % 3 + 1)
                    switch kind {
                    case .categories(let width):
                        BarMark(x: .value("X", "K\(index)"), y: .value("Y", height), width: width)
                    case .stacked(let width):
                        BarMark(x: .value("X", Double(index)), y: .value("Y", height), width: width).foregroundStyle(.blue)
                        BarMark(x: .value("X", Double(index)), y: .value("Y", 1), width: width).foregroundStyle(.green)
                    case .dodged(let width):
                        BarMark(x: .value("X", Double(index)), y: .value("Y", height), width: width)
                            .foregroundStyle(.blue).position(by: .value("Kind", "a"))
                        BarMark(x: .value("X", Double(index)), y: .value("Y", 1), width: width)
                            .foregroundStyle(.green).position(by: .value("Kind", "b"))
                    }
                }
            }
            .chartXAxis(.hidden).chartYAxis(.hidden).chartLegend(.hidden)
        }
    }

    struct SizedBars: View {
        enum Kind { case bars(MarkDimension), dates(MarkDimension, unit: Bool), rectangles(MarkDimension) }
        let xs: [Double]
        let kind: Kind
        var body: some View { chart.fixedChartDates(ChartFixtures.fixedCalendar) }
        @ViewBuilder private var chart: some View {
            Chart(Array(xs.enumerated()), id: \.offset) { entry in
                let height = Double(entry.offset % 3 + 1)
                switch kind {
                case .bars(let width): BarMark(x: .value("X", entry.element), y: .value("Y", height), width: width)
                case .dates(let width, let unit):
                    let date = DateFormChart.date((2026, 1, 6 + entry.offset, 0, 0, 0))
                    if unit {
                        BarMark(x: .value("X", date, unit: .day), y: .value("Y", height), width: width)
                    } else {
                        BarMark(x: .value("X", date), y: .value("Y", height), width: width)
                    }
                case .rectangles(let size): RectangleMark(x: .value("X", entry.element), y: .value("Y", height), width: size, height: size)
                }
            }
            .chartXAxis(.hidden).chartYAxis(.hidden)
        }
    }

    /// Sector corners with radii of the sector's own (`charts/sector-radii`): a smaller outer
    /// radius by ratio, points and inset, a donut with a small corner radius, sectors of
    /// different outer radii, and a wide ring.
    public static let sectorRadii = Fixture("charts/sector-radii", size: CGSize(width: 320, height: 476)) {
        VStack(spacing: 12) {
            HStack(spacing: 16) {
                SectorChart(name: "smallOuter", outer: .ratio(0.6), inset: 1, radius: 40)
                SectorChart(name: "fixedOuter", outer: .fixed(40), inset: 1, radius: 40)
            }
            HStack(spacing: 16) {
                SectorChart(name: "insetOuter", inner: .ratio(0.4), outer: .inset(20), inset: 1, radius: 40)
                SectorChart(name: "smallCorners", inner: .ratio(0.5), inset: 1, radius: 3)
            }
            HStack(spacing: 16) {
                Chart(ChartFixtures.shares) { share in
                    SectorMark(angle: .value("Amount", share.amount), innerRadius: .ratio(0.3), outerRadius: .ratio(share.amount > 25 ? 1 : 0.7), angularInset: 1)
                        .cornerRadius(40)
                        .foregroundStyle(by: .value("Name", share.name))
                }
                .chartLegend(.hidden)
                .frame(width: 136, height: 136)
                .probe("mixedOuter")
                SectorChart(name: "wideRing", inner: .fixed(10), inset: 1, radius: 40)
            }
        }
        .padding(16)
    }

    /// `cornerRadius(_:)` on bars and rectangles (`charts/bar-corners`): a bar alone, in a
    /// stack, pointing down and sideways, a radius past half the bar, zero, the circular
    /// style, and a `RectangleMark`.
    public static let barCorners = Fixture("charts/bar-corners", size: CGSize(width: 560, height: 420)) {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Chart {
                    BarMark(x: .value("X", "a"), y: .value("Y", 3)).cornerRadius(8)
                    BarMark(x: .value("X", "b"), y: .value("Y", -2)).cornerRadius(8)
                    BarMark(x: .value("X", "c"), y: .value("Y", 2)).cornerRadius(0)
                    BarMark(x: .value("X", "d"), y: .value("Y", 2.5)).cornerRadius(8, style: .circular)
                }
                .probe("alone")
                Chart {
                    BarMark(x: .value("X", "a"), y: .value("Y", 2)).foregroundStyle(.blue).cornerRadius(8)
                    BarMark(x: .value("X", "a"), y: .value("Y", 1)).foregroundStyle(.green).cornerRadius(8)
                    BarMark(x: .value("X", "a"), y: .value("Y", 1.5)).foregroundStyle(.orange).cornerRadius(8)
                    BarMark(x: .value("X", "b"), y: .value("Y", 2)).foregroundStyle(.blue).cornerRadius(8)
                    BarMark(x: .value("X", "b"), y: .value("Y", 1)).foregroundStyle(.green)
                    BarMark(x: .value("X", "c"), y: .value("Y", 1)).foregroundStyle(.blue)
                    BarMark(x: .value("X", "c"), y: .value("Y", 2)).foregroundStyle(.green).cornerRadius(8)
                }
                .probe("stacked")
            }
            HStack(spacing: 8) {
                Chart {
                    BarMark(x: .value("X", 3), y: .value("Y", "a")).cornerRadius(8)
                    BarMark(x: .value("X", -2), y: .value("Y", "b")).cornerRadius(8)
                    BarMark(x: .value("X", 1), y: .value("Y", "c")).foregroundStyle(.blue).cornerRadius(8)
                    BarMark(x: .value("X", 2), y: .value("Y", "c")).foregroundStyle(.green).cornerRadius(8)
                }
                .probe("sideways")
                Chart {
                    BarMark(x: .value("X", "a"), y: .value("Y", 3), width: 20).cornerRadius(30)
                    BarMark(x: .value("X", "b"), y: .value("Y", 0.2)).cornerRadius(12)
                    BarMark(x: .value("X", "c"), yStart: .value("Y", 1), yEnd: .value("Y", 3)).cornerRadius(8)
                    RectangleMark(x: .value("X", "d"), yStart: .value("Y", 0.5), yEnd: .value("Y", 2.5), width: 24).cornerRadius(8)
                }
                .probe("limits")
            }
        }
        .padding(8)
    }

    /// Radii in stacks that are not plain (`charts/stack-corners`): centred, normalized, of
    /// mixed signs, sideways and centred, the continuous style at a large radius, and a stack
    /// with a gap between its bars.
    public static let stackCorners = Fixture("charts/stack-corners", size: CGSize(width: 560, height: 420)) {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Chart { StackCorners.upright(.center) }.probe("centred")
                Chart { StackCorners.upright(.normalized) }.probe("normalized")
                Chart { StackCorners.mixed }.probe("mixed")
            }
            HStack(spacing: 8) {
                Chart { StackCorners.sideways }.probe("sideways")
                Chart {
                    BarMark(x: .value("X", "a"), y: .value("Y", 3)).cornerRadius(20, style: .continuous)
                    BarMark(x: .value("X", "b"), y: .value("Y", 2)).cornerRadius(20, style: .circular)
                    BarMark(x: .value("X", "c"), y: .value("Y", -2)).cornerRadius(12, style: .continuous)
                }
                .probe("continuous")
                Chart { StackCorners.unstacked }.probe("unstacked")
            }
        }
        .padding(8)
    }

    enum StackCorners {
        @ChartContentBuilder static func upright(_ method: MarkStackingMethod) -> some ChartContent {
            BarMark(x: .value("X", "a"), y: .value("Y", 2), stacking: method).foregroundStyle(.blue).cornerRadius(8)
            BarMark(x: .value("X", "a"), y: .value("Y", 1), stacking: method).foregroundStyle(.green).cornerRadius(8)
            BarMark(x: .value("X", "a"), y: .value("Y", 1.5), stacking: method).foregroundStyle(.orange).cornerRadius(8)
            BarMark(x: .value("X", "b"), y: .value("Y", 1), stacking: method).foregroundStyle(.blue).cornerRadius(8)
            BarMark(x: .value("X", "b"), y: .value("Y", 1), stacking: method).foregroundStyle(.green)
            BarMark(x: .value("X", "c"), y: .value("Y", 3), stacking: method).foregroundStyle(.blue).cornerRadius(8)
        }
        @ChartContentBuilder static var mixed: some ChartContent {
            BarMark(x: .value("X", "a"), y: .value("Y", 2)).foregroundStyle(.blue).cornerRadius(8)
            BarMark(x: .value("X", "a"), y: .value("Y", -1)).foregroundStyle(.green).cornerRadius(8)
            BarMark(x: .value("X", "a"), y: .value("Y", 1)).foregroundStyle(.orange).cornerRadius(8)
            BarMark(x: .value("X", "b"), y: .value("Y", -2)).foregroundStyle(.blue).cornerRadius(8)
            BarMark(x: .value("X", "b"), y: .value("Y", -1)).foregroundStyle(.green).cornerRadius(8)
            BarMark(x: .value("X", "c"), y: .value("Y", 1)).foregroundStyle(.blue)
            BarMark(x: .value("X", "c"), y: .value("Y", -1.5)).foregroundStyle(.green).cornerRadius(8)
        }
        @ChartContentBuilder static var sideways: some ChartContent {
            BarMark(x: .value("X", 2), y: .value("Y", "a"), stacking: .center).foregroundStyle(.blue).cornerRadius(8)
            BarMark(x: .value("X", 1), y: .value("Y", "a"), stacking: .center).foregroundStyle(.green).cornerRadius(8)
            BarMark(x: .value("X", 3), y: .value("Y", "b"), stacking: .center).foregroundStyle(.blue).cornerRadius(8)
        }
        @ChartContentBuilder static var unstacked: some ChartContent {
            BarMark(x: .value("X", "a"), y: .value("Y", 3), stacking: .unstacked).foregroundStyle(.blue).cornerRadius(8)
            BarMark(x: .value("X", "a"), y: .value("Y", 2), stacking: .unstacked).foregroundStyle(.green).cornerRadius(8)
            BarMark(x: .value("X", "b"), y: .value("Y", 1), stacking: .unstacked).foregroundStyle(.blue).cornerRadius(8)
            BarMark(x: .value("X", "b"), y: .value("Y", 2.5), stacking: .unstacked).foregroundStyle(.green)
        }
    }

    public static let intAxis = Fixture("charts/int-axis", size: CGSize(width: 320, height: 432)) {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                WholeSpanChart(low: 0, high: 2).probe("to2")
                WholeSpanChart(low: 0, high: 1).probe("to1")
            }
            HStack(spacing: 8) {
                WholeSpanChart(low: 0, high: 3).probe("to3")
                SpanChart(low: 0, high: 2).probe("doubles")
            }
            HStack(spacing: 8) {
                WholeSpanChart(low: 0, high: 1).chartXScale(domain: 0...1).chartYScale(domain: 0...1).probe("fixed")
                WholeSpanChart(low: 0, high: 2).chartYAxis { AxisMarks(values: .automatic(desiredCount: 8)) }.probe("count8")
            }
            HStack(spacing: 8) {
                Chart {
                    PointMark(x: .value("X", 0.0), y: .value("Y", 0))
                    PointMark(x: .value("X", 1.0), y: .value("Y", 1))
                }
                .probe("mixed")
                Chart {
                    BarMark(x: .value("X", "a"), y: .value("Y", 1))
                    BarMark(x: .value("X", "a"), y: .value("Y", 1))
                    BarMark(x: .value("X", "b"), y: .value("Y", 1))
                }
                .probe("stacked")
            }
        }
        .padding(8)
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

    /// The first charts on an iPhone (`ios/charts/bar`, `ios/charts/line`, `ios/charts/titles`):
    /// the bars of `charts/bar`, the lines and legend of `charts/line` (the series named by
    /// strings the iOS text metrics hold), and default and larger axis titles.
    public static let iOSBar = Fixture("ios/charts/bar", size: CGSize(width: 320, height: 240)) {
        Chart(sales) { sale in
            BarMark(x: .value("Month", sale.month), y: .value("Sales", sale.amount))
        }
        .padding(16)
        .probe("chart")
    }.platform(.iOS)

    public static let iOSLine = Fixture("ios/charts/line", size: CGSize(width: 320, height: 240)) {
        Chart(sales + stores) { sale in
            LineMark(x: .value("Month", sale.month), y: .value("Sales", sale.amount))
                .foregroundStyle(by: .value("Kind", sale.kind == "Online" ? "Apple" : "Banana"))
            PointMark(x: .value("Month", sale.month), y: .value("Sales", sale.amount))
                .foregroundStyle(by: .value("Kind", sale.kind == "Online" ? "Apple" : "Banana"))
        }
        .padding(16)
        .probe("chart")
    }.platform(.iOS)

    public static let iOSTitles = Fixture("ios/charts/titles", size: CGSize(width: 320, height: 416)) {
        VStack(spacing: 12) {
            TitleChart()
                .chartXAxisLabel("Month")
                .chartYAxisLabel("Sales")
                .probe("defaults")
            TitleChart()
                .chartXAxisLabel(position: .top) { Text("Month").font(.title2) }
                .chartYAxisLabel(position: .leading) { Text("Sales").font(.caption2) }
                .probe("fonts")
            TitleChart()
                .chartXAxisLabel(position: .top) { Text("Month").foregroundStyle(.red).frame(height: 24, alignment: .top).background(Color.yellow) }
                .probe("framed")
        }
        .padding(16)
    }.platform(.iOS)

    /// More marks on an iPhone (`ios/charts/marks`): an area under a rule without an x axis,
    /// sideways bars over categories with their labels inside, a pie and a ring.
    public static let iOSMarks = Fixture("ios/charts/marks", size: CGSize(width: 320, height: 444)) {
        VStack(spacing: 12) {
            Chart {
                ForEach(sales) { sale in
                    AreaMark(x: .value("Month", sale.month), y: .value("Sales", sale.amount))
                }
                RuleMark(y: .value("Average", 60)).foregroundStyle(.red)
            }
            .chartXAxis(.hidden)
            .frame(height: 120)
            .probe("area")
            Chart(stores) { sale in
                BarMark(x: .value("Sales", sale.amount), y: .value("Month", sale.month)).cornerRadius(4)
            }
            .chartXScale(domain: 0...100)
            .chartYAxis { AxisMarks(position: .leading) }
            .frame(height: 140)
            .probe("sideways")
            HStack(spacing: 16) {
                SectorChart(name: "pie")
                SectorChart(name: "ring", inner: .ratio(0.6), inset: 1.5)
            }
        }
        .padding(16)
    }.platform(.iOS)

    /// Date axes on an iPhone (`ios/charts/dates`): years, days and hours across the axis.
    public static let iOSDates = Fixture("ios/charts/dates", size: CGSize(width: 320, height: 416)) {
        VStack(spacing: 12) {
            DateSpanChart(from: (2023, 12, 20, 0), to: (2027, 1, 10, 0)).probe("years")
            DateSpanChart(from: (2026, 1, 6, 0), to: (2026, 1, 18, 0)).probe("days")
            DateSpanChart(from: (2026, 1, 6, 7), to: (2026, 1, 7, 13)).probe("hours")
        }
        .padding(16)
    }.platform(.iOS)

    /// Stacking on an iPhone (`ios/charts/stacking`): standard, normalized and centred bars,
    /// normalized areas and sideways bars.
    public static let iOSStacking = Fixture("ios/charts/stacking", size: CGSize(width: 320, height: 620)) {
        VStack(spacing: 12) {
            StackedBars(name: "standard", stacking: .standard)
            StackedBars(name: "normalized", stacking: .normalized)
            StackedBars(name: "center", stacking: .center)
            StackedAreas(name: "areaNormalized", stacking: .normalized)
            SidewaysBars(name: "sideways", stacking: .standard)
        }
        .padding(16)
    }.platform(.iOS)

    /// Scale types and position ranges on an iPhone (`ios/charts/scales`): the charts of
    /// `charts/scale-types`.
    public static let iOSScales = Fixture("ios/charts/scales", size: CGSize(width: 320, height: 580)) {
        ScaleTypeCharts()
            .padding(16)
    }.platform(.iOS)

    /// Sideways bands on an iPhone (`ios/charts/sideways-bands`): the charts of
    /// `charts/sideways-bands`, bars along x in bands of five heights with their labels inside.
    public static let iOSSidewaysBands = Fixture("ios/charts/sideways-bands", size: CGSize(width: 320, height: 660)) {
        VStack(spacing: 12) {
            SidewaysBandChart(names: ["Jan", "Feb", "Mar"]).frame(height: 70).probe("h70")
            SidewaysBandChart(names: ["Jan", "Feb", "Mar"]).frame(height: 100).probe("h100")
            SidewaysBandChart(names: ["Jan", "Feb", "Mar"]).frame(height: 140).probe("h140")
            SidewaysBandChart(names: ["Jan", "Feb", "Mar"]).frame(height: 190).probe("h190")
            SidewaysBandChart(names: ["Jan", "Feb"]).frame(height: 100).probe("two")
        }
        .padding(8)
    }.platform(.iOS)

    /// The legend's places on an iPhone (`ios/charts/legends`): above, at each side, below at
    /// the trailing end, below with a spacing and over the plot at a corner.
    public static let iOSLegends = Fixture("ios/charts/legends", size: CGSize(width: 320, height: 644)) {
        VStack(spacing: 12) {
            LegendChart(fruits: true).chartLegend(position: .top).frame(height: 90).probe("top")
            LegendChart(fruits: true).chartLegend(position: .trailing).frame(height: 90).probe("trailing")
            LegendChart(fruits: true).chartLegend(position: .leading).frame(height: 90).probe("leading")
            LegendChart(fruits: true).chartLegend(position: .bottom, alignment: .trailing).frame(height: 90).probe("bottomTrailing")
            LegendChart(fruits: true).chartLegend(position: .bottom, spacing: 20).frame(height: 90).probe("spaced")
            LegendChart(fruits: true).chartLegend(position: .overlay, alignment: .topTrailing).frame(height: 90).probe("overlay")
        }
        .padding(16)
    }.platform(.iOS)

    /// The legend's other places on an iPhone (`ios/charts/legend-corners`): the four corners
    /// and over the plot with no alignment; (`ios/charts/legend-overlays`) over the plot at its
    /// bottom leading corner, centred and at the top with a spacing, and at a side with a
    /// spacing and at the bottom. Two fixtures: one of all ten is taller than the browser
    /// comparison's window.
    public static let iOSLegendCorners = Fixture("ios/charts/legend-corners", size: CGSize(width: 320, height: 530)) {
        VStack(spacing: 12) {
            LegendChart(fruits: true).chartLegend(position: .topLeading).frame(height: 90).probe("topLeading")
            LegendChart(fruits: true).chartLegend(position: .topTrailing).frame(height: 90).probe("topTrailing")
            LegendChart(fruits: true).chartLegend(position: .bottomLeading).frame(height: 90).probe("bottomLeading")
            LegendChart(fruits: true).chartLegend(position: .bottomTrailing).frame(height: 90).probe("bottomTrailing")
            LegendChart(fruits: true).chartLegend(position: .overlay).frame(height: 90).probe("overlay")
        }
        .padding(16)
    }.platform(.iOS)

    public static let iOSLegendOverlays = Fixture("ios/charts/legend-overlays", size: CGSize(width: 320, height: 530)) {
        VStack(spacing: 12) {
            LegendChart(fruits: true).chartLegend(position: .overlay, alignment: .bottomLeading).frame(height: 90).probe("overlayBottomLeading")
            LegendChart(fruits: true).chartLegend(position: .overlay, alignment: .center).frame(height: 90).probe("overlayCenter")
            LegendChart(fruits: true).chartLegend(position: .overlay, alignment: .top, spacing: 20).frame(height: 90).probe("overlaySpaced")
            LegendChart(fruits: true).chartLegend(position: .trailing, spacing: 20).frame(height: 90).probe("sideSpaced")
            LegendChart(fruits: true).chartLegend(position: .leading, alignment: .bottom).frame(height: 90).probe("sideBottom")
        }
        .padding(16)
    }.platform(.iOS)

    /// More of the Mac's chart fixtures on an iPhone, the same views: `ios/charts/x` draws
    /// what `charts/x` does.
    public static let iOSDodgeForms = Fixture("ios/charts/dodge-forms", size: dodgeForms.size) { dodgeForms.content() }.platform(.iOS)
    public static let iOSPlots = Fixture("ios/charts/plots", size: plots.size) { plots.content() }.platform(.iOS)
    public static let iOSPlotAxes = Fixture("ios/charts/plot-axes", size: plotAxes.size) { plotAxes.content() }.platform(.iOS)
    public static let iOSAreaForms = Fixture("ios/charts/area-forms", size: areaForms.size) { areaForms.content() }.platform(.iOS)
    public static let iOSInterpolation = Fixture("ios/charts/interpolation", size: interpolation.size) { interpolation.content() }.platform(.iOS)
    public static let iOSBarCorners = Fixture("ios/charts/bar-corners", size: barCorners.size) { barCorners.content() }.platform(.iOS)
    public static let iOSStackCorners = Fixture("ios/charts/stack-corners", size: stackCorners.size) { stackCorners.content() }.platform(.iOS)
    public static let iOSContinuousBars = Fixture("ios/charts/continuous-bars", size: continuousBars.size) { continuousBars.content() }.platform(.iOS)
    public static let iOSBandLabels = Fixture("ios/charts/band-labels", size: bandLabels.size) { bandLabels.content() }.platform(.iOS)
    public static let iOSTickForms = Fixture("ios/charts/tick-forms", size: tickForms.size) { tickForms.content() }.platform(.iOS)
    public static let iOSStackingSigns = Fixture("ios/charts/stacking-signs", size: stackingSigns.size) { stackingSigns.content() }.platform(.iOS)
    public static let iOSSectorCorners = Fixture("ios/charts/sector-corners", size: sectorCorners.size) { sectorCorners.content() }.platform(.iOS)
    /// Axis presets and label options on an iPhone, and nine fixtures that read as ours draws them.
    public static let iOSLabelOptions = Fixture("ios/charts/label-options", size: labelOptions.size) { labelOptions.content() }.platform(.iOS)
    public static let iOSLabelAnchors = Fixture("ios/charts/label-anchors", size: labelAnchors.size) { labelAnchors.content() }.platform(.iOS)
    public static let iOSBandLabelOptions = Fixture("ios/charts/band-label-options", size: bandLabelOptions.size) { bandLabelOptions.content() }.platform(.iOS)
    public static let iOSLabelCollisions = Fixture("ios/charts/label-collisions", size: labelCollisions.size) { labelCollisions.content() }.platform(.iOS)
    public static let iOSDodgeMore = Fixture("ios/charts/dodge-more", size: dodgeMore.size) { dodgeMore.content() }.platform(.iOS)
    public static let iOSDodgeSpans = Fixture("ios/charts/dodge-spans", size: dodgeSpans.size) { dodgeSpans.content() }.platform(.iOS)
    public static let iOSContinuousSizes = Fixture("ios/charts/continuous-sizes", size: continuousSizes.size) { continuousSizes.content() }.platform(.iOS)
    public static let iOSMoreMarkForms = Fixture("ios/charts/more-mark-forms", size: moreMarkForms.size) { moreMarkForms.content() }.platform(.iOS)
    public static let iOSDateForms = Fixture("ios/charts/date-forms", size: dateForms.size) { dateForms.content() }.platform(.iOS)
    public static let iOSIntAxis = Fixture("ios/charts/int-axis", size: intAxis.size) { intAxis.content() }.platform(.iOS)
    public static let iOSLegendWraps = Fixture("ios/charts/legend-wraps", size: legendWraps.size) { legendWraps.content() }.platform(.iOS)
    public static let iOSLegendMixes = Fixture("ios/charts/legend-mixes", size: legendMixes.size) { legendMixes.content() }.platform(.iOS)
    public static let iOSLegendScales = Fixture("ios/charts/legend-scales", size: legendScales.size) { legendScales.content() }.platform(.iOS)
    public static let iOSLegendSides = Fixture("ios/charts/legend-sides", size: legendSides.size) { legendSides.content() }.platform(.iOS)

    /// Symbols on an iPhone (`ios/charts/symbols`): lines with a symbol given, lines and points
    /// sharing a symbol scale with its legend, and coloured lines with larger symbols.
    public static let iOSSymbols = Fixture("ios/charts/symbols", size: CGSize(width: 320, height: 428)) {
        VStack(spacing: 12) {
            Chart(readings) { reading in
                LineMark(x: .value("X", reading.x), y: .value("Y", reading.y), series: .value("Sensor", reading.sensor))
                    .symbol(reading.sensor == "A" ? BasicChartSymbolShape.circle : reading.sensor == "B" ? .square : .cross)
            }
            .probe("given")
            Chart(readings) { reading in
                LineMark(x: .value("X", reading.x), y: .value("Y", reading.y), series: .value("Sensor", reading.sensor))
                    .symbol(by: .value("Sensor", reading.sensor))
                PointMark(x: .value("X", reading.x + 0.5), y: .value("Y", reading.y))
                    .symbol(by: .value("Sensor", reading.sensor))
            }
            .probe("withPoints")
            Chart(readings) { reading in
                LineMark(x: .value("X", reading.x), y: .value("Y", reading.y), series: .value("Sensor", reading.sensor))
                    .foregroundStyle(by: .value("Sensor", reading.sensor))
                    .symbol(by: .value("Sensor", reading.sensor))
                    .symbolSize(160)
            }
            .probe("sized")
        }
        .padding(16)
    }.platform(.iOS)

    /// Charts in the dark on a Mac (`dark/charts`): bars, and lines with a legend.
    public static let darkCharts = Fixture("dark/charts", size: CGSize(width: 320, height: 380)) {
        VStack(spacing: 12) {
            Chart(sales) { sale in
                BarMark(x: .value("Month", sale.month), y: .value("Sales", sale.amount))
            }
            .probe("bars")
            Chart(sales + stores) { sale in
                LineMark(x: .value("Month", sale.month), y: .value("Sales", sale.amount))
                    .foregroundStyle(by: .value("Kind", sale.kind == "Online" ? "Apple" : "Banana"))
            }
            .probe("lines")
        }
        .padding(16)
    }.colorScheme(.dark)

    /// Charts in the dark on an iPhone (`ios/dark/charts`): bars, and lines with a legend.
    public static let iOSDarkCharts = Fixture("ios/dark/charts", size: CGSize(width: 320, height: 380)) {
        VStack(spacing: 12) {
            Chart(sales) { sale in
                BarMark(x: .value("Month", sale.month), y: .value("Sales", sale.amount))
            }
            .probe("bars")
            Chart(sales + stores) { sale in
                LineMark(x: .value("Month", sale.month), y: .value("Sales", sale.amount))
                    .foregroundStyle(by: .value("Kind", sale.kind == "Online" ? "Apple" : "Banana"))
            }
            .probe("lines")
        }
        .padding(16)
    }.platform(.iOS).colorScheme(.dark)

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
    struct ScaleTypeCharts: View {
        var body: some View {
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
        }
    }

    /// The Mac's `charts/scale-types`; `ios/charts/scales` draws the same charts.
    public static let scaleTypes = Fixture("charts/scale-types", size: CGSize(width: 320, height: 580)) {
        ScaleTypeCharts()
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

    /// More pairs of axis titles (`charts/title-sides`): both at the trailing side, both above
    /// with the x title in a taller frame, both below with spacings of their own, both in the
    /// top trailing corner, and a y axis whose marks are whole numbers and fractions mixed.
    public static let titleSides = Fixture("charts/title-sides", size: CGSize(width: 320, height: 680)) {
        VStack(spacing: 12) {
            TitleChart()
                .chartXAxisLabel(position: .trailing) { Text("Month").foregroundStyle(.red) }
                .chartYAxisLabel(position: .trailing) { Text("Sales").foregroundStyle(.blue) }
                .probe("bothTrailing")
            TitleChart()
                .chartXAxisLabel(position: .top) { Text("Month").foregroundStyle(.red).frame(height: 24, alignment: .top).background(Color.yellow) }
                .chartYAxisLabel(position: .top) { Text("Sales").foregroundStyle(.blue) }
                .probe("tallAndShort")
            TitleChart()
                .chartXAxisLabel(position: .bottom, spacing: 12) { Text("Month").foregroundStyle(.red) }
                .chartYAxisLabel(position: .bottom, spacing: 2) { Text("Sales").foregroundStyle(.blue) }
                .probe("spacings")
            TitleChart()
                .chartXAxisLabel(position: .topTrailing) { Text("Month").foregroundStyle(.red) }
                .chartYAxisLabel(position: .topTrailing) { Text("Sales").foregroundStyle(.blue) }
                .probe("corner")
            MixedNumberChart()
                .probe("mixed")
        }
        .padding(16)
    }

    struct MixedNumberChart: View {
        var body: some View {
            Chart {
                BarMark(x: .value("Name", "A"), y: .value("Count", 3))
                BarMark(x: .value("Name", "B"), y: .value("Count", 1.5))
                BarMark(x: .value("Name", "C"), y: .value("Count", 2))
            }
        }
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

    /// `interpolationMethod(_:)` (`charts/interpolation`): the three curves and the three steps
    /// through points unevenly spaced in x, as lines and as areas, with the axes hidden so the
    /// curve alone is compared.
    public static let interpolation = Fixture("charts/interpolation", size: CGSize(width: 560, height: 420)) {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                InterpolationChart(method: .monotone, area: false).probe("monotone")
                InterpolationChart(method: .catmullRom, area: false).probe("catmullRom")
                InterpolationChart(method: .cardinal, area: false).probe("cardinal")
            }
            HStack(spacing: 8) {
                InterpolationChart(method: .stepStart, area: false).probe("stepStart")
                InterpolationChart(method: .stepCenter, area: false).probe("stepCenter")
                InterpolationChart(method: .stepEnd, area: false).probe("stepEnd")
            }
            HStack(spacing: 8) {
                InterpolationChart(method: .monotone, area: true).probe("monotoneArea")
                InterpolationChart(method: .catmullRom, area: true).probe("catmullRomArea")
                InterpolationChart(method: .stepCenter, area: true).probe("stepCenterArea")
            }
        }
        .padding(8)
    }

    /// Interpolation across y (`charts/across-forms`): an area between two x values at each
    /// of six uneven y values, and a line given by y, by method. Row 0: the area linear,
    /// monotone, Catmull-Rom, cardinal. Row 1: the area in the three steps, then the line
    /// with a centred step. Row 2: an area and a line over categories with a series each.
    public static let acrossForms = Fixture("charts/across-forms", size: CGSize(width: 560, height: 420)) {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                AcrossChart(method: .linear, kind: .area).probe("linear")
                AcrossChart(method: .monotone, kind: .area).probe("monotone")
                AcrossChart(method: .catmullRom, kind: .area).probe("catmullRom")
                AcrossChart(method: .cardinal, kind: .area).probe("cardinal")
            }
            HStack(spacing: 8) {
                AcrossChart(method: .stepStart, kind: .area).probe("stepStart")
                AcrossChart(method: .stepCenter, kind: .area).probe("stepCenter")
                AcrossChart(method: .stepEnd, kind: .area).probe("stepEnd")
                AcrossChart(method: .stepCenter, kind: .line).probe("lineStep")
            }
            HStack(spacing: 8) {
                AcrossChart(method: .linear, kind: .bandArea).probe("bandArea")
                AcrossChart(method: .monotone, kind: .bandArea).probe("bandCurve")
                AcrossChart(method: .stepCenter, kind: .bandArea).probe("bandStep")
                AcrossChart(method: .linear, kind: .bandLine).probe("bandLine")
            }
        }
        .padding(8)
    }

    /// The curves' parameters (`charts/interpolation-parameters`): Catmull-Rom splines of
    /// alpha 0, 0.25 and 1, cardinal splines of tension 0.3, 0.7 and 1.
    public static let interpolationParameters = Fixture("charts/interpolation-parameters", size: CGSize(width: 560, height: 280)) {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                InterpolationChart(method: .catmullRom(alpha: 0), area: false).probe("alpha0")
                InterpolationChart(method: .catmullRom(alpha: 0.25), area: false).probe("alphaQuarter")
                InterpolationChart(method: .catmullRom(alpha: 1), area: false).probe("alpha1")
            }
            HStack(spacing: 8) {
                InterpolationChart(method: .cardinal(tension: 0.3), area: false).probe("tension03")
                InterpolationChart(method: .cardinal(tension: 0.7), area: false).probe("tension07")
                InterpolationChart(method: .cardinal(tension: 1), area: false).probe("tension1")
            }
        }
        .padding(8)
    }

    /// Sideways bars in bands of different heights (`charts/sideways-bands`): three and two
    /// categories along y in charts 70, 100, 140 and 190 pt tall, where the label inside the
    /// band leaves the bar from almost nothing to most of the band.
    public static let sidewaysBands = Fixture("charts/sideways-bands", size: CGSize(width: 320, height: 660)) {
        VStack(spacing: 12) {
            SidewaysBandChart(names: ["Jan", "Feb", "Mar"]).frame(height: 70).probe("h70")
            SidewaysBandChart(names: ["Jan", "Feb", "Mar"]).frame(height: 100).probe("h100")
            SidewaysBandChart(names: ["Jan", "Feb", "Mar"]).frame(height: 140).probe("h140")
            SidewaysBandChart(names: ["Jan", "Feb", "Mar"]).frame(height: 190).probe("h190")
            SidewaysBandChart(names: ["Jan", "Feb"]).frame(height: 100).probe("two")
        }
        .padding(8)
    }

    /// The plot beside y labels of different widths and over different numbers of bands
    /// (`charts/label-columns`): one, three and four digits and a minus sign with two bands;
    /// three, four, five and seven bands under one label; four bands with rounded bars.
    public static let labelColumns = Fixture("charts/label-columns", size: CGSize(width: 320, height: 640)) {
        VStack(alignment: .leading, spacing: 8) {
            LabelColumnChart(low: 0, high: 4).probe("one")
            LabelColumnChart(low: 0, high: 400).probe("three")
            LabelColumnChart(low: 0, high: 4000).probe("four")
            LabelColumnChart(low: -2, high: 3).probe("minus")
            LabelColumnChart(low: 0, high: 4, bands: 3).probe("bands3")
            LabelColumnChart(low: 0, high: 4, bands: 4).probe("bands4")
            LabelColumnChart(low: 0, high: 4, bands: 5).probe("bands5")
            LabelColumnChart(low: 0, high: 4, bands: 7).probe("bands7")
        }
        .padding(8)
    }

    /// Areas in their forms (`charts/area-forms`): two series stacked the four ways, a range
    /// between two values, curves and steps under stacks, a line and points over an area, an
    /// area across x, values on both sides of zero and a gradient fill; axes and legends hidden.
    public static let areaForms = Fixture("charts/area-forms", size: CGSize(width: 560, height: 500)) {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                AreaFormChart(form: .stacked(.standard)).probe("standard")
                AreaFormChart(form: .stacked(.normalized)).probe("normalized")
                AreaFormChart(form: .stacked(.center)).probe("center")
            }
            HStack(spacing: 8) {
                AreaFormChart(form: .stacked(.unstacked)).probe("unstacked")
                AreaFormChart(form: .range).probe("range")
                AreaFormChart(form: .curved(.monotone)).probe("monotoneStack")
            }
            HStack(spacing: 8) {
                AreaFormChart(form: .curved(.catmullRom)).probe("catmullRomStack")
                AreaFormChart(form: .curved(.stepCenter)).probe("stepStack")
                AreaFormChart(form: .lined).probe("lined")
            }
            HStack(spacing: 8) {
                AreaFormChart(form: .sideways).probe("sideways")
                AreaFormChart(form: .signed).probe("signed")
                AreaFormChart(form: .gradient).probe("gradient")
            }
        }
        .padding(8)
    }

    /// Points, rules, rectangles and range bars in their forms (`charts/mark-forms`): axes and
    /// legends hidden, so the marks' own geometry is compared.
    public static let markForms = Fixture("charts/mark-forms", size: CGSize(width: 560, height: 500)) {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                MarkFormChart(form: .points).probe("points")
                MarkFormChart(form: .largePoints).probe("largePoints")
                MarkFormChart(form: .seriesPoints).probe("seriesPoints")
            }
            HStack(spacing: 8) {
                MarkFormChart(form: .rulesX).probe("rulesX")
                MarkFormChart(form: .rulesY).probe("rulesY")
                MarkFormChart(form: .ruleSpans).probe("ruleSpans")
            }
            HStack(spacing: 8) {
                MarkFormChart(form: .wicks).probe("wicks")
                MarkFormChart(form: .rectangles).probe("rectangles")
                MarkFormChart(form: .cells).probe("cells")
            }
            HStack(spacing: 8) {
                MarkFormChart(form: .sizedRectangles).probe("sizedRectangles")
                MarkFormChart(form: .spanBars).probe("spanBars")
                MarkFormChart(form: .candles).probe("candles")
            }
        }
        .padding(8)
    }

    /// The vectorized plots and the function plots, each beside nothing: they are compared with
    /// Apple's pixels (the frames are the charts').
    public static let plots = Fixture("charts/plots", size: CGSize(width: 560, height: 500)) {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                PlotFormChart(form: .points).probe("points")
                PlotFormChart(form: .lines).probe("lines")
                PlotFormChart(form: .bars).probe("bars")
            }
            HStack(spacing: 8) {
                PlotFormChart(form: .groupedBars).probe("groupedBars")
                PlotFormChart(form: .areas).probe("areas")
                PlotFormChart(form: .rules).probe("rules")
            }
            HStack(spacing: 8) {
                PlotFormChart(form: .cells).probe("cells")
                PlotFormChart(form: .sectors).probe("sectors")
                PlotFormChart(form: .function).probe("function")
            }
            HStack(spacing: 8) {
                PlotFormChart(form: .functionArea).probe("functionArea")
                PlotFormChart(form: .band).probe("band")
                PlotFormChart(form: .parametric).probe("parametric")
            }
        }
        .padding(8)
    }

    /// What `charts/int-axis` left (`charts/number-mixes`): whole and fractional marks on one
    /// axis, whole numbers under a minimum stride below 1, two areas without a series at the
    /// same positions, and a stride of a quarter.
    public static let numberMixes = Fixture("charts/number-mixes", size: CGSize(width: 580, height: 126)) {
        HStack(spacing: 8) {
            Chart {
                ForEach(0..<3, id: \.self) { index in
                    BarMark(x: .value("X", "K\(index)"), y: .value("Y", index + 1))
                    PointMark(x: .value("X", "K\(index)"), y: .value("Z", Double(index) * 0.5 + 0.25)).foregroundStyle(.orange)
                }
            }
            .probe("mixed")
            Chart {
                ForEach(0..<3, id: \.self) { index in BarMark(x: .value("X", "K\(index)"), y: .value("Y", index + 1)) }
            }
            .chartYAxis { AxisMarks(values: .automatic(minimumStride: 0.5)) }
            .probe("minimumStride")
            Chart {
                ForEach(0..<4, id: \.self) { index in
                    AreaMark(x: .value("X", index), y: .value("Y", index % 2 + 1)).foregroundStyle(.blue.opacity(0.6))
                    AreaMark(x: .value("X", index), y: .value("Y", 2 - index % 2)).foregroundStyle(.green.opacity(0.6))
                }
            }
            .probe("areas")
            Chart {
                ForEach(0..<4, id: \.self) { index in LineMark(x: .value("X", index), y: .value("Y", Double(index) * 0.25)) }
            }
            .chartYAxis { AxisMarks(values: .stride(by: 0.25)) }
            .probe("quarters")
        }
        .frame(height: 110)
        .padding(8)
    }

    /// The other plots of `charts/plots` with their axes and legends (`charts/plot-axes-more`).
    public static let plotAxesMore = Fixture("charts/plot-axes-more", size: CGSize(width: 560, height: 336)) {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                PlotFormChart(form: .groupedBars, axes: true).probe("groupedBars")
                PlotFormChart(form: .rules, axes: true).probe("rules")
                PlotFormChart(form: .cells, axes: true).probe("cells")
            }
            HStack(spacing: 8) {
                PlotFormChart(form: .sectors, axes: true).probe("sectors")
                PlotFormChart(form: .functionArea, axes: true).probe("functionArea")
                PlotFormChart(form: .band, axes: true).probe("band")
            }
        }
        .padding(8)
    }

    /// Axis titles in other fonts (`charts/title-fonts`): the strip a title takes above and
    /// below the plot and beside it when its text is larger or smaller than the default.
    public static let titleFonts = Fixture("charts/title-fonts", size: CGSize(width: 320, height: 548)) {
        VStack(spacing: 12) {
            TitleChart()
                .chartXAxisLabel(position: .top) { Text("Month").font(.title2) }
                .probe("largeTop")
            TitleChart()
                .chartXAxisLabel(position: .bottom) { Text("Month").font(.title2) }
                .probe("largeBottom")
            TitleChart()
                .chartYAxisLabel(position: .trailing) { Text("Sales").font(.title2) }
                .probe("largeTrailing")
            TitleChart()
                .chartXAxisLabel(position: .top) { Text("Month").font(.caption2) }
                .chartYAxisLabel(position: .leading) { Text("Sales").font(.caption2) }
                .probe("small")
        }
        .padding(16)
    }

    /// What `charts/line-symbols` left (`charts/line-symbol-forms`): a plus and an asterisk
    /// given to lines, a symbol scale of the chart's own on lines, a line through another
    /// line's symbols, and symbols on an area.
    public static let lineSymbolForms = Fixture("charts/line-symbol-forms", size: CGSize(width: 320, height: 560)) {
        VStack(spacing: 12) {
            Chart(readings) { reading in
                LineMark(x: .value("X", reading.x), y: .value("Y", reading.y), series: .value("Sensor", reading.sensor))
                    .symbol(reading.sensor == "A" ? BasicChartSymbolShape.plus : reading.sensor == "B" ? .asterisk : .pentagon)
            }
            .probe("strokes")
            Chart(readings) { reading in
                LineMark(x: .value("X", reading.x), y: .value("Y", reading.y), series: .value("Sensor", reading.sensor))
                    .symbol(by: .value("Sensor", reading.sensor))
            }
            .chartSymbolScale(["A": BasicChartSymbolShape.diamond, "B": .plus, "C": .square])
            .probe("scale")
            Chart {
                ForEach(0..<3, id: \.self) { index in
                    LineMark(x: .value("X", index), y: .value("Y", 30), series: .value("S", "flat")).symbol(.circle).symbolSize(200)
                    LineMark(x: .value("X", index), y: .value("Y", index * 30), series: .value("S", "rise")).foregroundStyle(.orange)
                }
            }
            .probe("through")
            Chart {
                ForEach(0..<4, id: \.self) { index in
                    AreaMark(x: .value("X", index), y: .value("Y", index % 2 * 20 + 20)).symbol(.circle).foregroundStyle(.blue.opacity(0.5))
                }
            }
            .probe("area")
        }
        .padding(16)
    }

    /// More strides (`charts/stride-decimals`): an eighth, a twentieth, one and a half and two
    /// and a half, the decimal places their labels show.
    public static let strideDecimals = Fixture("charts/stride-decimals", size: CGSize(width: 580, height: 126)) {
        HStack(spacing: 8) {
            ForEach([0.125, 0.05, 1.5, 2.5], id: \.self) { step in
                Chart {
                    ForEach(0..<4, id: \.self) { index in LineMark(x: .value("X", index), y: .value("Y", Double(index) * step)) }
                }
                .chartYAxis { AxisMarks(values: .stride(by: step)) }
                .probe("step\(Int(step * 1000))")
            }
        }
        .frame(height: 110)
        .padding(8)
    }

    /// The plots of `charts/plots` with their axes and legends (`charts/plot-axes`): the
    /// domains, marks and legend entries a plot gives a chart.
    public static let plotAxes = Fixture("charts/plot-axes", size: CGSize(width: 560, height: 336)) {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                PlotFormChart(form: .points, axes: true).probe("points")
                PlotFormChart(form: .lines, axes: true).probe("lines")
                PlotFormChart(form: .bars, axes: true).probe("bars")
            }
            HStack(spacing: 8) {
                PlotFormChart(form: .areas, axes: true).probe("areas")
                PlotFormChart(form: .function, axes: true).probe("function")
                PlotFormChart(form: .parametric, axes: true).probe("parametric")
            }
        }
        .padding(8)
    }

    /// Annotations against bars, points, rules, lines, areas and sectors: compared with Apple's
    /// pixels (annotations are drawn in the chart, they have no frames of their own).
    public static let annotations = Fixture("charts/annotations", size: CGSize(width: 560, height: 500)) {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                AnnotationChart(form: .positions).probe("positions")
                AnnotationChart(form: .alignments).probe("alignments")
                AnnotationChart(form: .spacings).probe("spacings")
            }
            HStack(spacing: 8) {
                AnnotationChart(form: .automaticBars).probe("automaticBars")
                AnnotationChart(form: .automaticSideways).probe("automaticSideways")
                AnnotationChart(form: .points).probe("points")
            }
            HStack(spacing: 8) {
                AnnotationChart(form: .rules).probe("rules")
                AnnotationChart(form: .overflow).probe("overflow")
                AnnotationChart(form: .lines).probe("lines")
            }
            HStack(spacing: 8) {
                AnnotationChart(form: .areas).probe("areas")
                AnnotationChart(form: .sectors).probe("sectors")
                AnnotationChart(form: .rectangles).probe("rectangles")
            }
        }
        .padding(8)
    }

    /// Annotations that widen an automatic domain (the axes shown), and overlays on sectors of
    /// several inner radii.
    public static let annotationDomains = Fixture("charts/annotation-domains", size: CGSize(width: 560, height: 390)) {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                AnnotationDomainChart(form: .labels).probe("labels")
                AnnotationDomainChart(form: .small).probe("small")
                AnnotationDomainChart(form: .tall).probe("tall")
            }
            HStack(spacing: 8) {
                AnnotationDomainChart(form: .points).probe("points")
                AnnotationDomainChart(form: .widePoints).probe("widePoints")
                AnnotationDomainChart(form: .fixedDomain).probe("fixedDomain")
            }
            HStack(spacing: 8) {
                AnnotationDomainChart(form: .pie).probe("pie")
                AnnotationDomainChart(form: .thinRing).probe("thinRing")
                AnnotationDomainChart(form: .smallRing).probe("smallRing")
            }
        }
        .padding(8)
    }

    /// The calendar every date in the chart fixtures is made and read in, so that a golden
    /// reads the same whatever the host's calendar and locale are: Gregorian, weeks from
    /// Sunday, US English. The time zone stays the host's: Swift Charts places its marks by
    /// the environment's calendar but writes their labels in the system's time zone (measured
    /// 2026-12-27: under a GMT calendar on a host six hours behind, the mark at 1 January
    /// 2024 reads "2023"), so a zone set here would give labels that depend on the host. With
    /// the host's zone the dates, the marks and the labels agree in any zone.
    static let fixedCalendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone.current
        calendar.firstWeekday = 1
        calendar.locale = Locale(identifier: "en_US")
        return calendar
    }()

    public static let all: [Fixture] = [labelEdges, iOSLabelEdges, trailingNames, iOSTrailingNames, functionEnds, iOSFunctionEnds, dateAxis, titleSides, continuousSizes, legendAlignments, dateForms, labelOverflow, localeDates, smallForms, sizeForms, markOdds, chartSizes, bandLabels, plotStyles, markEffects, iOSMarkEffects, markShadows, iOSMarkShadows, sectorTips, iOSSectorTips, repeatedModifiers, iOSRepeatedModifiers, chartForeground, iOSChartForeground, axisStyles, labelOptions, labelAnchors, labelCollisions, rectangleSizes, dodgeForms, dodgeSpans, dodgeMore, dodgeSides, bandLabelOptions, weekCalendar, axisValueForms, moreMarkForms, legendWraps, continuousBars, sectorRadii, barCorners, stackCorners, areaForms, markForms, plots, plotAxes, plotAxesMore, iOSBar, iOSLine, iOSTitles, iOSMarks, iOSDates, iOSStacking, iOSScales, iOSSidewaysBands, iOSLegends, iOSLegendCorners, iOSLegendOverlays, iOSDodgeForms, iOSPlots, iOSPlotAxes, iOSAreaForms, iOSInterpolation, iOSBarCorners, iOSStackCorners, iOSContinuousBars, iOSBandLabels, iOSTickForms, iOSStackingSigns, iOSSectorCorners, iOSLabelOptions, iOSLabelAnchors, iOSBandLabelOptions, iOSLabelCollisions, iOSDodgeMore, iOSDodgeSpans, iOSContinuousSizes, iOSMoreMarkForms, iOSDateForms, iOSIntAxis, iOSLegendWraps, iOSLegendMixes, iOSLegendScales, iOSLegendSides, legendCrowded, iOSLegendCrowded, symbolSizes, iOSSymbolSizes, iOSSymbols, iOSDarkCharts, darkCharts, numberMixes, titleFonts, lineSymbolForms, strideDecimals, annotations, annotationDomains, interpolation, acrossForms, interpolationParameters, sidewaysBands, labelColumns, bar, line, area, scales, ticks, stacking, sectors, titles, scaleTypes, stackingSigns, symbolScales, tickForms, sectorCorners, legendScales, legendMixes, lineSymbols, legendSides, scaleRanges, autoValues, legendCorners, titlePairs, intAxis]
}
/// One small chart of `charts/across-forms`.
struct AcrossChart: View {
    enum Kind { case area, line, bandArea, bandLine }
    var method: InterpolationMethod
    var kind: Kind
    /// y, then the x values the area runs between.
    static let points: [(Double, Double, Double)] = [(0, 1, 3), (1, 0.5, 5), (2, 2, 4), (4, 1, 6.3), (5, 3, 4), (8, 0.5, 2)]
    static let names = ["a", "b", "c", "d"]

    var body: some View {
        Chart {
            switch kind {
            case .area:
                ForEach(0..<Self.points.count, id: \.self) { i in
                    AreaMark(xStart: .value("Low", Self.points[i].1), xEnd: .value("High", Self.points[i].2), y: .value("Y", Self.points[i].0))
                        .interpolationMethod(method)
                }
            case .line:
                // In the order given: y rises, x goes back and forth.
                ForEach(0..<Self.points.count, id: \.self) { i in
                    LineMark(x: .value("X", Self.points[i].2), y: .value("Y", Self.points[i].0))
                        .interpolationMethod(method)
                }
            case .bandArea:
                ForEach(0..<8, id: \.self) { i in
                    AreaMark(x: .value("X", Self.names[i % 4]), y: .value("Y", Double((i * 5) % 7 + 1)), series: .value("S", i < 4 ? "one" : "two"))
                        .foregroundStyle(i < 4 ? Color.blue : Color.orange)
                        .interpolationMethod(method)
                }
            case .bandLine:
                ForEach(0..<8, id: \.self) { i in
                    LineMark(x: .value("X", Self.names[i % 4]), y: .value("Y", Double((i * 5) % 7 + 1)), series: .value("S", i < 4 ? "one" : "two"))
                        .foregroundStyle(i < 4 ? Color.blue : Color.orange)
                }
            }
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartLegend(.hidden)
    }
}
/// One series through seven points, uneven in x, by an interpolation method.
struct InterpolationChart: View {
    var method: InterpolationMethod
    var area: Bool
    static let points: [(Double, Double)] = [(0, 1), (1, 5), (2, 2), (4, 2), (5, 6.3), (8, 0.5), (9, 3)]

    var body: some View {
        Chart {
            ForEach(0..<Self.points.count, id: \.self) { i in
                if area {
                    AreaMark(x: .value("X", Self.points[i].0), y: .value("Y", Self.points[i].1))
                        .interpolationMethod(method)
                } else {
                    LineMark(x: .value("X", Self.points[i].0), y: .value("Y", Self.points[i].1))
                        .interpolationMethod(method)
                }
            }
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
    }
}
/// One small chart of areas in one form, over the same two series.
struct AreaFormChart: View {
    enum Form {
        case stacked(MarkStackingMethod), range, curved(InterpolationMethod), lined, sideways, signed, gradient
    }
    var form: Form
    static let first: [Double] = [2, 5, 3, 6, 4, 1]
    static let second: [Double] = [3, 1, 4, 2, 5, 3]
    static let indices: [Int] = Array(0..<6)

    var body: some View {
        chart
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .chartLegend(.hidden)
    }

    @ViewBuilder var chart: some View {
        switch form {
        case .stacked(let method): Chart(Self.indices, id: \.self) { i in Self.stacked(i, method) }
        case .range: Chart(Self.indices, id: \.self) { i in Self.range(i) }
        case .curved(let method): Chart(Self.indices, id: \.self) { i in Self.curved(i, method) }
        case .lined: Chart(Self.indices, id: \.self) { i in Self.lined(i) }
        case .sideways: Chart(Self.indices, id: \.self) { i in Self.sideways(i) }
        case .signed: Chart(Self.indices, id: \.self) { i in Self.signed(i) }
        case .gradient: Chart(Self.indices, id: \.self) { i in Self.gradient(i) }
        }
    }

    @ChartContentBuilder static func stacked(_ i: Int, _ method: MarkStackingMethod) -> some ChartContent {
        AreaMark(x: .value("X", i), y: .value("Y", first[i]), stacking: method)
            .foregroundStyle(by: .value("Series", "A"))
            .opacity(0.7)
        AreaMark(x: .value("X", i), y: .value("Y", second[i]), stacking: method)
            .foregroundStyle(by: .value("Series", "B"))
            .opacity(0.7)
    }

    @ChartContentBuilder static func range(_ i: Int) -> some ChartContent {
        AreaMark(x: .value("X", i), yStart: .value("Low", second[i] - 1), yEnd: .value("High", first[i] + 3))
    }

    @ChartContentBuilder static func curved(_ i: Int, _ method: InterpolationMethod) -> some ChartContent {
        AreaMark(x: .value("X", i), y: .value("Y", first[i]))
            .foregroundStyle(by: .value("Series", "A"))
            .interpolationMethod(method)
        AreaMark(x: .value("X", i), y: .value("Y", second[i]))
            .foregroundStyle(by: .value("Series", "B"))
            .interpolationMethod(method)
    }

    @ChartContentBuilder static func lined(_ i: Int) -> some ChartContent {
        AreaMark(x: .value("X", i), y: .value("Y", first[i]))
            .opacity(0.3)
        LineMark(x: .value("X", i), y: .value("Y", first[i]))
        PointMark(x: .value("X", i), y: .value("Y", first[i]))
    }

    @ChartContentBuilder static func sideways(_ i: Int) -> some ChartContent {
        AreaMark(xStart: .value("Low", second[i] - 1), xEnd: .value("High", first[i] + 3), y: .value("Y", i))
    }

    @ChartContentBuilder static func signed(_ i: Int) -> some ChartContent {
        AreaMark(x: .value("X", i), y: .value("Y", first[i] - 3.5))
    }

    @ChartContentBuilder static func gradient(_ i: Int) -> some ChartContent {
        AreaMark(x: .value("X", i), y: .value("Y", first[i]))
            .foregroundStyle(LinearGradient(colors: [.blue, .blue.opacity(0.1)], startPoint: .top, endPoint: .bottom))
    }
}
/// One small chart of points, rules, rectangles or range bars in one form.
struct MarkFormChart: View {
    enum Form {
        case points, largePoints, seriesPoints, rulesX, rulesY, ruleSpans, wicks, rectangles, cells, sizedRectangles, spanBars, candles
    }
    var form: Form
    static let first: [Double] = [2, 5, 3, 6, 4, 1]
    static let second: [Double] = [3, 1, 4, 2, 5, 3]
    static let indices: [Int] = Array(0..<6)
    static let names = ["a", "b", "c"]

    var body: some View {
        chart
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .chartLegend(.hidden)
    }

    @ViewBuilder var chart: some View {
        switch form {
        case .points: Chart(Self.indices, id: \.self) { i in PointMark(x: .value("X", i), y: .value("Y", Self.first[i])) }
        case .largePoints: Chart(Self.indices, id: \.self) { i in PointMark(x: .value("X", i), y: .value("Y", Self.first[i])).symbolSize(CGFloat(40 + 60 * i)) }
        case .seriesPoints: Chart(Self.indices, id: \.self) { i in Self.seriesPoints(i) }
        case .rulesX: Chart(Self.indices, id: \.self) { i in RuleMark(x: .value("X", Self.first[i])) }
        case .rulesY: Chart(Self.indices, id: \.self) { i in RuleMark(y: .value("Y", Self.first[i])).lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 2])) }
        case .ruleSpans: Chart(Self.indices, id: \.self) { i in RuleMark(xStart: .value("Start", Self.second[i]), xEnd: .value("End", Self.second[i] + Self.first[i]), y: .value("Y", i)) }
        case .wicks: Chart(Self.indices, id: \.self) { i in RuleMark(x: .value("X", i), yStart: .value("Low", Self.second[i]), yEnd: .value("High", Self.second[i] + Self.first[i])).lineStyle(StrokeStyle(lineWidth: 3)) }
        case .rectangles: Chart(Self.indices, id: \.self) { i in Self.rectangle(i) }
        case .cells: Chart(Self.indices, id: \.self) { i in Self.cell(i) }
        case .sizedRectangles: Chart(Self.indices, id: \.self) { i in RectangleMark(x: .value("X", i), y: .value("Y", Self.first[i]), width: .fixed(12), height: .fixed(CGFloat(6 + 3 * i))) }
        case .spanBars: Chart(Self.indices, id: \.self) { i in BarMark(xStart: .value("Start", Self.second[i]), xEnd: .value("End", Self.second[i] + Self.first[i]), y: .value("Y", "r\(i)")) }
        case .candles: Chart(Self.indices, id: \.self) { i in BarMark(x: .value("X", i), yStart: .value("Low", Self.second[i]), yEnd: .value("High", Self.second[i] + Self.first[i]), width: .fixed(10)) }
        }
    }

    @ChartContentBuilder static func seriesPoints(_ i: Int) -> some ChartContent {
        PointMark(x: .value("X", i), y: .value("Y", first[i]))
            .foregroundStyle(by: .value("Series", "A"))
        PointMark(x: .value("X", i), y: .value("Y", second[i]))
            .foregroundStyle(by: .value("Series", "B"))
            .opacity(0.5)
    }

    @ChartContentBuilder static func rectangle(_ i: Int) -> some ChartContent {
        RectangleMark(xStart: .value("X0", Double(i)), xEnd: .value("X1", Double(i) + 0.8), yStart: .value("Y0", second[i]), yEnd: .value("Y1", second[i] + first[i]))
            .opacity(0.6)
    }

    @ChartContentBuilder static func cell(_ i: Int) -> some ChartContent {
        RectangleMark(x: .value("X", names[i % 3]), y: .value("Y", names[i / 3]))
            .opacity(0.3 + 0.1 * Double(i))
    }
}
/// Bars along x, one to a category along y.
struct SidewaysBandChart: View {
    var names: [String]

    var body: some View {
        Chart {
            ForEach(0..<names.count, id: \.self) { i in
                BarMark(x: .value("Sales", Double(30 + 25 * i)), y: .value("Month", names[i]))
            }
        }
    }
}
/// Bars whose values set the y labels' widths, one to a band.
struct LabelColumnChart: View {
    var low: Double
    var high: Double
    var bands = 2

    var body: some View {
        Chart {
            ForEach(0..<bands, id: \.self) { i in
                BarMark(x: .value("X", "b\(i)"), y: .value("Y", i == 0 ? high : (low == 0 ? high / 2 : low)))
            }
        }
        .frame(height: 70)
    }
}
/// One plot per chart: a vectorized plot over a collection, or a function plot.
struct PlotFormChart: View {
    enum Form {
        case points, lines, bars, groupedBars, areas, rules, cells, sectors, function, functionArea, band, parametric
    }
    struct Item: Identifiable {
        let id: Int
        let x: Double
        let y: Double
        let name: String
        let group: String
        let size: CGFloat
        var alpha: CGFloat { size / 160 }
    }
    var form: Form
    var axes = false
    static let items: [Item] = [
        Item(id: 0, x: 0, y: 2, name: "a", group: "A", size: 40),
        Item(id: 1, x: 1, y: 5, name: "b", group: "A", size: 90),
        Item(id: 2, x: 2, y: 3, name: "c", group: "A", size: 160),
        Item(id: 3, x: 0, y: 3, name: "a", group: "B", size: 60),
        Item(id: 4, x: 1, y: 1, name: "b", group: "B", size: 120),
        Item(id: 5, x: 2, y: 4, name: "c", group: "B", size: 30),
    ]

    var body: some View {
        if axes { chart } else {
            chart
                .chartXAxis(.hidden)
                .chartYAxis(.hidden)
                .chartLegend(.hidden)
        }
    }

    @ViewBuilder var chart: some View {
        switch form {
        case .points:
            Chart {
                PointPlot(Self.items, x: .value("X", \.x), y: .value("Y", \.y))
                    .foregroundStyle(by: .value("Group", \.group))
                    .symbolSize(\.size)
            }
        case .lines:
            Chart {
                LinePlot(Self.items, x: .value("X", \.x), y: .value("Y", \.y), series: .value("Group", \.group))
                    .foregroundStyle(by: .value("Group", \.group))
            }
        case .bars:
            Chart {
                BarPlot(Self.items, x: .value("Name", \.name), y: .value("Y", \.y))
                    .foregroundStyle(by: .value("Group", \.group))
            }
        case .groupedBars:
            Chart {
                BarPlot(Self.items, x: .value("Name", \.name), y: .value("Y", \.y))
                    .foregroundStyle(by: .value("Group", \.group))
                    .position(by: .value("Group", \.group))
            }
        case .areas:
            Chart {
                AreaPlot(Self.items, x: .value("X", \.x), y: .value("Y", \.y), series: .value("Group", \.group))
                    .foregroundStyle(by: .value("Group", \.group))
            }
        case .rules:
            Chart {
                RulePlot(Self.items, y: .value("Y", \.y))
                    .foregroundStyle(by: .value("Group", \.group))
            }
        case .cells:
            Chart {
                RectanglePlot(Self.items, x: .value("Name", \.name), y: .value("Group", \.group))
                    .opacity(\.alpha)
            }
        case .sectors:
            Chart {
                SectorPlot(Self.items, angle: .value("Y", \.y), innerRadius: .ratio(0.5), angularInset: 1)
                    .foregroundStyle(by: .value("Name", \.name))
            }
        case .function:
            Chart {
                LinePlot(x: "x", y: "y", domain: 0...6) { sin($0) }
            }
        case .functionArea:
            Chart {
                AreaPlot(x: "x", y: "y", domain: 0...3) { $0 * $0 }
            }
        case .band:
            Chart {
                AreaPlot(x: "x", yStart: "low", yEnd: "high", domain: 0...6) { (yStart: sin($0), yEnd: sin($0) + 1) }
            }
        case .parametric:
            Chart {
                LinePlot(x: "x", y: "y", t: "t", domain: 0...6.2831853) { (x: cos($0) * (1 + $0 / 6), y: sin($0) * (1 + $0 / 6)) }
            }
        }
    }
}

/// One kind of annotation per chart, the annotations small coloured rectangles.
struct AnnotationChart: View {
    enum Form {
        case positions, alignments, spacings, automaticBars, automaticSideways, points, rules, overflow, lines, areas, sectors, rectangles
    }
    var form: Form
    static let names = ["a", "b", "c"]
    static let values: [Double] = [3, 6, 4]

    struct Tag: View {
        var color: Color
        var width: CGFloat = 10
        var height: CGFloat = 6
        var body: some View { Rectangle().fill(color).frame(width: width, height: height) }
    }

    var body: some View {
        chart
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .chartLegend(.hidden)
    }

    @ViewBuilder var chart: some View {
        switch form {
        case .positions: Chart { Self.positions }.chartYScale(domain: -2...10).chartXScale(domain: -2...4)
        case .alignments: Chart { Self.alignments }.chartYScale(domain: 0...10)
        case .spacings: Chart { Self.spacings }.chartYScale(domain: 0...10)
        case .automaticBars: Chart { Self.automaticBars }.chartYScale(domain: -8...8)
        case .automaticSideways: Chart { Self.automaticSideways }.chartXScale(domain: -8...8)
        case .points: Chart { Self.points }.chartYScale(domain: 0...6).chartXScale(domain: 0...6)
        case .rules: Chart { Self.rules }.chartYScale(domain: 0...6).chartXScale(domain: 0...6)
        case .overflow: Chart { Self.overflow }.chartYScale(domain: 0...6)
        case .lines: Chart { Self.lines }.chartYScale(domain: 0...8)
        case .areas: Chart { Self.areas }.chartYScale(domain: 0...8)
        case .sectors: Chart { Self.sectors }
        case .rectangles: Chart { Self.rectangles }.chartYScale(domain: 0...6).chartXScale(domain: 0...6)
        }
    }

    @ChartContentBuilder static var positions: some ChartContent {
        RectangleMark(xStart: .value("X", 0), xEnd: .value("X", 2), yStart: .value("Y", 2), yEnd: .value("Y", 6))
            .foregroundStyle(.gray.opacity(0.4))
            .annotation(position: .top) { Tag(color: .red) }
            .annotation(position: .bottom) { Tag(color: .blue) }
            .annotation(position: .leading) { Tag(color: .green) }
            .annotation(position: .trailing) { Tag(color: .orange) }
            .annotation(position: .topLeading) { Tag(color: .purple) }
            .annotation(position: .topTrailing) { Tag(color: .pink) }
            .annotation(position: .bottomLeading) { Tag(color: .brown) }
            .annotation(position: .bottomTrailing) { Tag(color: .cyan) }
            .annotation(position: .overlay) { Tag(color: .black) }
    }

    @ChartContentBuilder static var alignments: some ChartContent {
        BarMark(x: .value("Name", "a"), y: .value("Y", 5))
            .foregroundStyle(.gray.opacity(0.4))
            .annotation(position: .top, alignment: .leading) { Tag(color: .red) }
            .annotation(position: .bottom, alignment: .trailing) { Tag(color: .blue) }
            .annotation(position: .overlay, alignment: .topLeading) { Tag(color: .black) }
            .annotation(position: .overlay, alignment: .bottomTrailing) { Tag(color: .purple) }
        BarMark(x: .value("Name", "b"), y: .value("Y", 5))
            .foregroundStyle(.gray.opacity(0.4))
            .annotation(position: .leading, alignment: .top) { Tag(color: .green) }
            .annotation(position: .trailing, alignment: .bottom) { Tag(color: .orange) }
            .annotation(position: .overlay, alignment: .top) { Tag(color: .black) }
            .annotation(position: .overlay, alignment: .bottom) { Tag(color: .purple) }
        BarMark(x: .value("Name", "c"), y: .value("Y", 5))
            .foregroundStyle(.gray.opacity(0.4))
            .annotation(position: .top, alignment: .trailing) { Tag(color: .red) }
            .annotation(position: .topTrailing, alignment: .bottomLeading) { Tag(color: .pink) }
            .annotation(position: .overlay, alignment: .leading) { Tag(color: .black) }
            .annotation(position: .overlay, alignment: .trailing) { Tag(color: .purple) }
    }

    @ChartContentBuilder static var spacings: some ChartContent {
        BarMark(x: .value("Name", "a"), y: .value("Y", 5))
            .foregroundStyle(.gray.opacity(0.4))
            .annotation(position: .top, spacing: 0) { Tag(color: .red) }
            .annotation(position: .trailing, spacing: 0) { Tag(color: .orange) }
        BarMark(x: .value("Name", "b"), y: .value("Y", 5))
            .foregroundStyle(.gray.opacity(0.4))
            .annotation(position: .top, spacing: 12) { Tag(color: .red) }
            .annotation(position: .topTrailing, spacing: 6) { Tag(color: .pink) }
        BarMark(x: .value("Name", "c"), y: .value("Y", 5))
            .foregroundStyle(.gray.opacity(0.4))
            .annotation { Tag(color: .red) }
            .annotation { Tag(color: .blue, width: 20) }
    }

    @ChartContentBuilder static var automaticBars: some ChartContent {
        BarMark(x: .value("Name", "a"), y: .value("Y", 5)).foregroundStyle(.gray.opacity(0.4)).annotation { Tag(color: .red) }
        BarMark(x: .value("Name", "b"), y: .value("Y", -5)).foregroundStyle(.gray.opacity(0.4)).annotation { Tag(color: .blue) }
        BarMark(x: .value("Name", "c"), y: .value("Y", -3)).foregroundStyle(.gray.opacity(0.4)).annotation(position: .top) { Tag(color: .green) }
        BarMark(x: .value("Name", "d"), yStart: .value("Y", 2), yEnd: .value("Y", 6)).foregroundStyle(.gray.opacity(0.4)).annotation { Tag(color: .orange) }
    }

    @ChartContentBuilder static var automaticSideways: some ChartContent {
        BarMark(x: .value("X", 5), y: .value("Name", "a")).foregroundStyle(.gray.opacity(0.4)).annotation { Tag(color: .red) }
        BarMark(x: .value("X", -5), y: .value("Name", "b")).foregroundStyle(.gray.opacity(0.4)).annotation { Tag(color: .blue) }
        BarMark(x: .value("X", -3), y: .value("Name", "c")).foregroundStyle(.gray.opacity(0.4)).annotation(position: .trailing) { Tag(color: .green) }
        BarMark(xStart: .value("X", 2), xEnd: .value("X", 6), y: .value("Name", "d")).foregroundStyle(.gray.opacity(0.4)).annotation { Tag(color: .orange) }
    }

    @ChartContentBuilder static var points: some ChartContent {
        PointMark(x: .value("X", 1), y: .value("Y", 3)).annotation { Tag(color: .red) }
        PointMark(x: .value("X", 2), y: .value("Y", 3)).annotation(position: .bottom) { Tag(color: .blue) }
        PointMark(x: .value("X", 3), y: .value("Y", 3)).annotation(position: .leading) { Tag(color: .green) }
        PointMark(x: .value("X", 4), y: .value("Y", 3)).annotation(position: .trailing) { Tag(color: .orange) }
        PointMark(x: .value("X", 5), y: .value("Y", 3)).symbolSize(300).annotation(position: .overlay) { Tag(color: .black) }
        PointMark(x: .value("X", 3), y: .value("Y", 5)).symbolSize(300).annotation(position: .topTrailing, spacing: 0) { Tag(color: .pink) }
        PointMark(x: .value("X", 3), y: .value("Y", 1)).symbolSize(300).annotation(position: .top, alignment: .leading, spacing: 0) { Tag(color: .purple) }
    }

    @ChartContentBuilder static var rules: some ChartContent {
        RuleMark(y: .value("Y", 5)).annotation { Tag(color: .red) }
        RuleMark(y: .value("Y", 4)).annotation(position: .top, alignment: .leading) { Tag(color: .blue) }
        RuleMark(y: .value("Y", 3)).annotation(position: .bottom, alignment: .trailing) { Tag(color: .green) }
        RuleMark(y: .value("Y", 2)).lineStyle(StrokeStyle(lineWidth: 6)).annotation(position: .top, alignment: .trailing, spacing: 0) { Tag(color: .orange) }
        RuleMark(x: .value("X", 2)).annotation(position: .trailing, alignment: .top) { Tag(color: .purple) }
        RuleMark(x: .value("X", 4)).annotation(position: .leading, alignment: .bottom) { Tag(color: .pink) }
        RuleMark(xStart: .value("X", 1), xEnd: .value("X", 3), y: .value("Y", 1)).annotation(position: .overlay) { Tag(color: .black) }
    }

    @ChartContentBuilder static var overflow: some ChartContent {
        BarMark(x: .value("Name", "a"), y: .value("Y", 6)).foregroundStyle(.gray.opacity(0.4)).annotation { Tag(color: .red) }
        BarMark(x: .value("Name", "b"), y: .value("Y", 6)).foregroundStyle(.gray.opacity(0.4))
            .annotation(position: .top, overflowResolution: .init(x: .disabled, y: .disabled)) { Tag(color: .blue) }
        BarMark(x: .value("Name", "c"), y: .value("Y", 6)).foregroundStyle(.gray.opacity(0.4))
            .annotation(position: .trailing, alignment: .top) { Tag(color: .green, width: 30) }
        BarMark(x: .value("Name", "d"), y: .value("Y", 3)).foregroundStyle(.gray.opacity(0.4))
            .annotation(position: .trailing, overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))) { Tag(color: .orange, width: 30) }
    }

    @ChartContentBuilder static var lines: some ChartContent {
        ForEach(0..<3, id: \.self) { i in
            LineMark(x: .value("X", i), y: .value("Y", values[i]))
                .annotation { Tag(color: .red) }
                .annotation(position: .bottom, spacing: 8) { Tag(color: .blue) }
        }
    }

    @ChartContentBuilder static var areas: some ChartContent {
        ForEach(0..<3, id: \.self) { i in
            AreaMark(x: .value("X", i), y: .value("Y", values[i]))
                .foregroundStyle(.gray.opacity(0.4))
                .annotation { Tag(color: .red) }
                .annotation(position: .overlay) { Tag(color: .black) }
        }
    }

    @ChartContentBuilder static var sectors: some ChartContent {
        ForEach(0..<3, id: \.self) { i in
            SectorMark(angle: .value("Y", values[i]), innerRadius: .ratio(0.5))
                .foregroundStyle(by: .value("Name", names[i]))
                .annotation(position: .overlay) { Tag(color: .black) }
        }
    }

    @ChartContentBuilder static var rectangles: some ChartContent {
        RectangleMark(xStart: .value("X", 1), xEnd: .value("X", 3), yStart: .value("Y", 1), yEnd: .value("Y", 3))
            .foregroundStyle(.gray.opacity(0.4))
            .annotation { Tag(color: .red) }
            .annotation(position: .overlay, alignment: .bottomLeading) { Tag(color: .black) }
        RectangleMark(xStart: .value("X", 4), xEnd: .value("X", 5), yStart: .value("Y", 3), yEnd: .value("Y", 5))
            .foregroundStyle(.gray.opacity(0.4))
            .annotation(position: .bottom) { Text("12").font(.system(size: 10)) }
            .annotation(position: .leading) { Tag(color: .green) }
    }
}
struct AnnotationDomainChart: View {
    enum Form { case labels, small, tall, points, widePoints, fixedDomain, pie, thinRing, smallRing }
    var form: Form
    typealias A = AnnotationChart
    var body: some View { chart.chartLegend(.hidden) }
    @ViewBuilder var chart: some View {
        switch form {
        case .labels: Chart { Self.labels }
        case .small: Chart { Self.bars(10, 6, .top) }
        case .tall: Chart { Self.bars(10, 24, .top) }
        case .points: Chart { Self.lines(10, 6) }
        case .widePoints: Chart { Self.lines(50, 20) }
        case .fixedDomain: Chart { Self.padded }.chartYScale(domain: 0...6)
        case .pie: Chart { Self.sectors(.ratio(0), .automatic) }.chartXAxis(.hidden).chartYAxis(.hidden)
        case .thinRing: Chart { Self.sectors(.ratio(0.75), .automatic) }.chartXAxis(.hidden).chartYAxis(.hidden)
        case .smallRing: Chart { Self.sectors(.inset(30), .ratio(0.8)) }.chartXAxis(.hidden).chartYAxis(.hidden)
        }
    }
    @ChartContentBuilder static func bars(_ w: CGFloat, _ h: CGFloat, _ position: AnnotationPosition) -> some ChartContent {
        ForEach(0..<3, id: \.self) { i in
            BarMark(x: .value("Name", A.names[i]), y: .value("Y", A.values[i])).foregroundStyle(.gray.opacity(0.4))
                .annotation(position: position) { A.Tag(color: .red, width: w, height: h) }
        }
    }
    @ChartContentBuilder static func lines(_ w: CGFloat, _ h: CGFloat) -> some ChartContent {
        ForEach(0..<3, id: \.self) { i in
            LineMark(x: .value("X", i), y: .value("Y", A.values[i]))
            PointMark(x: .value("X", i), y: .value("Y", A.values[i]))
                .annotation { A.Tag(color: .red, width: w, height: h) }
        }
    }
    @ChartContentBuilder static var labels: some ChartContent {
        ForEach(0..<3, id: \.self) { i in
            BarMark(x: .value("Name", A.names[i]), y: .value("Y", A.values[i])).foregroundStyle(.gray.opacity(0.4))
                .annotation { Text("\(Int(A.values[i]))").font(.system(size: 10)) }
        }
    }
    @ChartContentBuilder static var padded: some ChartContent {
        ForEach(0..<3, id: \.self) { i in
            BarMark(x: .value("Name", A.names[i]), y: .value("Y", A.values[i])).foregroundStyle(.gray.opacity(0.4))
                .annotation(position: .top, overflowResolution: .init(x: .padScale, y: .padScale)) { A.Tag(color: .red, width: 10, height: 20) }
        }
    }
    @ChartContentBuilder static func sectors(_ inner: MarkDimension, _ outer: MarkDimension) -> some ChartContent {
        ForEach(0..<3, id: \.self) { i in
            SectorMark(angle: .value("Y", A.values[i]), innerRadius: inner, outerRadius: outer)
                .foregroundStyle(by: .value("Name", A.names[i]))
                .annotation(position: .overlay) { A.Tag(color: .black) }
        }
    }
}
extension View {
    /// Sets the calendar, time zone and locale a chart of dates reads (`ChartFixtures.fixedCalendar`).
    func fixedChartDates(_ calendar: Calendar) -> some View {
        environment(\.calendar, calendar).environment(\.timeZone, calendar.timeZone).environment(\.locale, calendar.locale ?? Locale(identifier: "en_US"))
    }
}

#else
public enum ChartFixtures {
    public static let all: [Fixture] = []
}
#endif
