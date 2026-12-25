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

        var body: some View {
            Chart(ChartFixtures.shares) { share in
                if let radius {
                    SectorMark(angle: .value("Amount", share.amount), innerRadius: inner, outerRadius: outer, angularInset: inset)
                        .cornerRadius(radius)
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

    public static let all: [Fixture] = [bar, line, area, scales, ticks, stacking, sectors]
}
#else
public enum ChartFixtures {
    public static let all: [Fixture] = []
}
#endif
