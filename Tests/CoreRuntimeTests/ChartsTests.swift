// Swift Charts (sw-frameworks, Docs/elements/Charts.md): marks collect into records, the scales
// make nice domains and bands, stacking and dodging follow the series, and the painted chart
// puts bars, grid lines and labels where Apple's Charts does (measured on macOS 27).
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless
import Charts

#if !os(WASI)
@Suite @MainActor struct ChartsTests {
    struct Sale: Identifiable {
        let id = UUID()
        let month: String
        let amount: Double
        let kind: String
    }

    static let sales = [Sale(month: "Jan", amount: 42, kind: "Online"), Sale(month: "Feb", amount: 58, kind: "Online"), Sale(month: "Mar", amount: 90, kind: "Online")]
    static let stores = [Sale(month: "Jan", amount: 30, kind: "Store"), Sale(month: "Feb", amount: 25, kind: "Store"), Sale(month: "Mar", amount: 45, kind: "Store")]

    private func records<C: ChartContent>(@ChartContentBuilder _ content: () -> C) -> [_MarkRecord] {
        var out: [_MarkRecord] = []
        content()._collect(into: &out)
        return out
    }

    private func drawn(_ commands: [DisplayCommand]) -> [String] {
        commands.compactMap { command -> String? in
            if case .drawText(let string, _, _, _) = command { return string }
            return nil
        }
    }

    /// A chart's display list at a size, with 11 pt labels 13 tall (the macOS metrics).
    private func render<V: View>(_ view: V, size: CGSize = CGSize(width: 320, height: 240)) -> (Runtime, [DisplayCommand]) {
        let runtime = Runtime()
        runtime.textEngine = MetricsTextEngine()
        runtime.mount(view)
        runtime.layout(in: size)
        return (runtime, runtime.render(scale: 2).commands)
    }

    @Test func marksCollectIntoRecords() {
        let out = records {
            BarMark(x: .value("Month", "Jan"), y: .value("Sales", 42))
                .foregroundStyle(by: .value("Kind", "Online"))
                .cornerRadius(4)
            ForEach(Self.stores) { sale in
                LineMark(x: .value("Month", sale.month), y: .value("Sales", sale.amount))
                    .interpolationMethod(.catmullRom)
            }
            if Self.stores.count > 2 {
                RuleMark(y: .value("Average", 60)).annotation(position: .top, alignment: .leading) { Text("Average") }
            }
        }
        #expect(out.count == 5)
        #expect(out[0].kind == .bar && out[0].x == .category("Jan") && out[0].y == .number(42) && out[0].series == "Online" && out[0].seriesLabel == "Kind" && out[0].cornerRadius == 4)
        #expect(out[1].kind == .line && out[1].interpolation == .catmullRom && out[3].x == .category("Mar"))
        #expect(out[4].kind == .rule && out[4].y == .number(60) && out[4].annotations.count == 1 && out[4].annotations[0].position == .top)
        #expect(out.map(\.index) == [0, 1, 2, 3, 4])
    }

    @Test func plottableTypes() {
        enum Kind: String, Plottable { case online, store }
        #expect(PlottableValue.value("n", 3).plotValue == .number(3))
        #expect(PlottableValue.value("f", Float(2.5)).plotValue == .number(2.5))
        #expect(PlottableValue.value("s", "x").plotValue == .category("x"))
        #expect(PlottableValue.value("k", Kind.store).plotValue == .category("store"))
        let date = Date(timeIntervalSinceReferenceDate: 1000)
        #expect(PlottableValue.value("d", date).plotValue == .date(date))
        #expect(_PlotValue.number(1500).label == "1,500" && _PlotValue.number(2.5).label == "2.5" && _PlotValue.number(0.125).label == "0.13")
    }

    @Test func niceDomainsAndBands() {
        #expect(_ChartModel.niceStep(22.5) == 25 && _ChartModel.niceStep(18) == 20 && _ChartModel.niceStep(0.3) == 0.5 && _ChartModel.niceStep(120) == 200)
        let model = _ChartModel(records: records {
            ForEach(Self.sales) { sale in BarMark(x: .value("Month", sale.month), y: .value("Sales", sale.amount)) }
        }, configuration: _ChartConfiguration())
        var y = model.y
        _ChartModel.finish(&y, length: 188, marks: nil, fixedDomain: false)
        // 0...90 with four intervals: a 25 step up to 100, five ticks.
        #expect(y.domain == 0...100 && y.ticks.map(\.label) == ["0", "25", "50", "75", "100"])
        #expect(model.x.isNominal && model.x.categories == ["Jan", "Feb", "Mar"])
        #expect(model.x.fraction(of: .category("Feb")) == 0.5 && model.x.band(of: .category("Jan")) == 0...(1.0 / 3))
        // A y band runs top to bottom.
        let horizontal = _ChartModel(records: records {
            ForEach(Self.sales) { sale in BarMark(x: .value("Sales", sale.amount), y: .value("Month", sale.month)) }
        }, configuration: _ChartConfiguration())
        #expect(horizontal.y.isNominal && horizontal.y.fraction(of: .category("Jan")).map { abs($0 - 5.0 / 6) < 1e-9 } == true)
        // Lines include zero too; a fixed domain is kept.
        var configuration = _ChartConfiguration()
        configuration.yDomain = .numbers(10...50)
        let fixed = _ChartModel(records: records {
            ForEach(Self.stores) { sale in LineMark(x: .value("Month", sale.month), y: .value("Sales", sale.amount)) }
        }, configuration: configuration)
        var fy = fixed.y
        _ChartModel.finish(&fy, length: 100, marks: nil, fixedDomain: true)
        #expect(fy.domain == 10...50 && fy.ticks.map(\.label) == ["10", "20", "30", "40", "50"])
    }

    /// The automatic axis values as measured on Swift Charts (macOS 27.0.1): the step whose
    /// count of marks is nearest four, or the count asked for; more marks on a tie.
    @Test func automaticValuesTakeTheStepNearestTheWantedCount() {
        func marks(_ domain: ClosedRange<Double>, count: Int? = nil, fixed: Bool = false, length: CGFloat = 160) -> String {
            var scale = _Scale(); scale.domain = domain
            _ChartModel.finish(&scale, length: length, marks: count.map { [AxisMarks(values: .automatic(desiredCount: $0))] }, fixedDomain: fixed)
            return scale.ticks.map(\.label).joined(separator: " ")
        }
        // The data's own domain, rounded out to the step.
        #expect(marks(0...1) == "0 0.5 1" && marks(0...2) == "0 0.5 1 1.5 2" && marks(0...4) == "0 1 2 3 4")
        #expect(marks(0...5) == "0 2 4 6" && marks(0...7) == "0 2 4 6 8" && marks(0...10) == "0 5 10")
        #expect(marks(0...12) == "0 5 10 15" && marks(0...20) == "0 5 10 15 20" && marks(0...37) == "0 10 20 30 40")
        #expect(marks(0...45) == "0 20 40 60" && marks(0...50) == "0 20 40 60" && marks(0...71) == "0 25 50 75")
        #expect(marks(0...80) == "0 20 40 60 80" && marks(0...90) == "0 25 50 75 100" && marks(0...150) == "0 50 100 150")
        #expect(marks(0...0.71) == "0 0.2 0.4 0.6 0.8" && marks(0...710) == "0 250 500 750" && marks(0...0.9) == "0 0.5 1")
        #expect(marks(-30...55) == "-50 0 50 100" && marks(-37.5...37.5) == "-40 -20 0 20 40" && marks(-100...300) == "-200 0 200 400")
        // The axis's length plays no part.
        #expect(marks(0...50, length: 60) == "0 20 40 60" && marks(0...50, length: 660) == "0 20 40 60")
        // A fixed domain is marked inside.
        #expect(marks(0...10, fixed: true) == "0 5 10" && marks(0...50, fixed: true) == "0 20 40" && marks(0...45, fixed: true) == "0 10 20 30 40")
        #expect(marks(0...71, fixed: true) == "0 20 40 60" && marks(0...9, fixed: true) == "0 2 4 6 8" && marks(3...97, fixed: true) == "20 40 60 80")
        #expect(marks(51...62, fixed: true) == "52 54 56 58 60 62" && marks(0...12, fixed: true) == "0 5 10")
        // A count asked for.
        #expect(marks(0...50, count: 2) == "0 50" && marks(0...50, count: 3) == "0 25 50" && marks(0...50, count: 5) == "0 10 20 30 40 50")
        #expect(marks(0...71, count: 2) == "0 100" && marks(0...71, count: 3) == "0 50 100" && marks(0...71, count: 6) == "0 20 40 60 80")
        #expect(marks(0...71, count: 8) == "0 10 20 30 40 50 60 70 80" && marks(0...10, count: 5) == "0 2 4 6 8 10" && marks(0...10, count: 12) == "0 1 2 3 4 5 6 7 8 9 10")
        #expect(marks(0...71, count: 3, fixed: true) == "0 25 50" && marks(0...71, count: 6, fixed: true) == "0 10 20 30 40 50 60 70")
    }

    @Test func temporalScale() {
        var components = DateComponents()
        components.year = 2026; components.month = 1; components.day = 15
        let calendar = Calendar.current
        let jan = calendar.date(from: components)!
        components.month = 4
        let apr = calendar.date(from: components)!
        let model = _ChartModel(records: records {
            LineMark(x: .value("Day", jan), y: .value("v", 1))
            LineMark(x: .value("Day", apr), y: .value("v", 2))
        }, configuration: _ChartConfiguration())
        var x = model.x
        _ChartModel.finish(&x, length: 300, marks: nil, fixedDomain: false)
        #expect(x.kind == .temporal && x.ticks.map(\.label) == ["Feb", "Mar", "Apr"])
        #expect(x.fraction(of: .date(jan)) == 0 && x.fraction(of: .date(apr)) == 1)
    }

    /// `MarkStackingMethod` as Swift Charts applies it (measured, `charts/stacking`): shares out
    /// of 100, a stack centred on zero, and marks left at zero; a stack's outer ends are the
    /// ones its bars round.
    @Test func stackingMethods() {
        func model(_ stacking: MarkStackingMethod) -> _ChartModel {
            _ChartModel(records: records {
                ForEach(Self.sales + Self.stores) { sale in
                    BarMark(x: .value("Month", sale.month), y: .value("Sales", sale.amount), stacking: stacking)
                        .foregroundStyle(by: .value("Kind", sale.kind))
                }
            }, configuration: _ChartConfiguration())
        }
        // Jan: 42 online, then 30 in store.
        let normalized = model(.normalized)
        #expect(normalized.records[0].yStart == .number(0))
        #expect(abs((normalized.records[0].yEnd?.number ?? 0) - 42.0 / 72 * 100) < 1e-9)
        // Every stack ends at exactly 100, so the domain stops there.
        #expect(normalized.records[3].yEnd == .number(100) && normalized.records[4].yEnd == .number(100) && normalized.records[5].yEnd == .number(100))
        #expect(normalized.y.domain.upperBound == 100)
        let centred = model(.center)
        #expect(centred.records[0].yStart == .number(-36) && centred.records[0].yEnd == .number(6))
        #expect(centred.records[3].yStart == .number(6) && centred.records[3].yEnd == .number(36))
        #expect(centred.records[0].roundsStart && !centred.records[0].roundsEnd)
        #expect(!centred.records[3].roundsStart && centred.records[3].roundsEnd)
        let unstacked = model(.unstacked)
        #expect(unstacked.records[3].yStart == nil && unstacked.records[3].roundsEnd && unstacked.records[0].roundsEnd)
        #expect(unstacked.y.domain.upperBound == 90)
        let standard = model(.standard)
        #expect(!standard.records[0].roundsEnd && standard.records[3].roundsEnd && !standard.records[3].roundsStart)
    }

    @Test func stackingAndDodging() {
        let stacked = _ChartModel(records: records {
            ForEach(Self.sales + Self.stores) { sale in
                BarMark(x: .value("Month", sale.month), y: .value("Sales", sale.amount)).foregroundStyle(by: .value("Kind", sale.kind))
            }
        }, configuration: _ChartConfiguration())
        #expect(stacked.series.map(\.name) == ["Online", "Store"])
        #expect(stacked.records[0].yStart == .number(0) && stacked.records[0].yEnd == .number(42))
        #expect(stacked.records[3].yStart == .number(42) && stacked.records[3].yEnd == .number(72))
        #expect(stacked.y.domain.upperBound == 135)   // Mar: 90 + 45 before the nice rounding
        let dodged = _ChartModel(records: records {
            ForEach(Self.sales + Self.stores) { sale in
                BarMark(x: .value("Month", sale.month), y: .value("Sales", sale.amount))
                    .foregroundStyle(by: .value("Kind", sale.kind))
                    .position(by: .value("Kind", sale.kind))
            }
        }, configuration: _ChartConfiguration())
        #expect(dodged.records[3].yStart == nil && dodged.records[3].dodge == "Store" && dodged.y.domain.upperBound == 90)
    }

    @Test func foregroundStyleScaleOrdersTheLegend() {
        let (_, commands) = render(Chart(Self.sales + Self.stores) { sale in
            LineMark(x: .value("Month", sale.month), y: .value("Sales", sale.amount)).foregroundStyle(by: .value("Kind", sale.kind))
        }.chartForegroundStyleScale(["Store": Color.red, "Online": Color.blue]))
        let texts = drawn(commands)
        #expect(texts.firstIndex(of: "Store")! < texts.firstIndex(of: "Online")!)
        // The lines take the mapping's colours.
        let strokes = commands.compactMap { command -> RGBA? in
            if case .strokePath(_, let style, let color) = command, style.lineWidth == 2 { return color }
            return nil
        }
        #expect(strokes.count == 2 && strokes[0].blue == 1 && strokes[1].red == 1)
    }

    /// Stacks with gains and losses (measured, `charts/stacking-signs`).
    @Test func stacksOfMixedSignsStackNormalizeAndCentreAsMeasured() {
        let results = [Sale(month: "Q2", amount: -20, kind: "North"), Sale(month: "Q3", amount: 45, kind: "North"), Sale(month: "Q4", amount: -10, kind: "North"),
                       Sale(month: "Q2", amount: 15, kind: "South"), Sale(month: "Q3", amount: -30, kind: "South"), Sale(month: "Q4", amount: -25, kind: "South")]
        func spans(_ stacking: MarkStackingMethod) -> [[Double]] {
            _ChartModel(records: records {
                ForEach(results) { sale in
                    BarMark(x: .value("Quarter", sale.month), y: .value("Result", sale.amount), stacking: stacking)
                        .foregroundStyle(by: .value("Shop", sale.kind))
                }
            }, configuration: _ChartConfiguration()).records.map { [$0.yStart?.number ?? .nan, $0.yEnd?.number ?? .nan] }
        }
        // Gains up and losses down from zero.
        #expect(spans(.standard) == [[0, -20], [0, 45], [0, -10], [0, 15], [0, -30], [-10, -35]])
        // 100 is the larger of a position's gains and its losses.
        let normalized = spans(.normalized)
        #expect(normalized[0] == [0, -100] && normalized[3] == [0, 75] && normalized[1] == [0, 100])
        #expect(abs(normalized[4][1] + 200.0 / 3) < 1e-9 && abs(normalized[2][1] + 200.0 / 7) < 1e-9 && normalized[5][1] == -100)
        // A centred stack runs its magnitudes from half their sum below zero, losses first.
        #expect(spans(.center) == [[-17.5, 2.5], [-7.5, 37.5], [-17.5, -7.5], [2.5, 17.5], [-37.5, -7.5], [-7.5, 17.5]])
    }

    /// The nice domain is the tightest one four intervals mark (`charts/scale-types`,
    /// `charts/stacking-signs`).
    @Test func automaticTicksTakeTheTightestNiceDomain() {
        func ticks(_ low: Double, _ high: Double, length: CGFloat = 80) -> [Double] {
            var scale = _Scale()
            scale.domain = low...high
            _ChartModel.finish(&scale, length: length, marks: nil, fixedDomain: false)
            return scale.ticks.compactMap(\.value.number)
        }
        #expect(ticks(0, 71) == [0, 25, 50, 75])
        #expect(ticks(0, 80) == [0, 20, 40, 60, 80])
        #expect(ticks(0, 90, length: 188) == [0, 25, 50, 75, 100])
        #expect(ticks(-30, 55) == [-50, 0, 50, 100])
        #expect(ticks(-37.5, 37.5) == [-40, -20, 0, 20, 40])
    }

    /// Scale types, position ranges and reversed domains (measured, `charts/scale-types`).
    @Test func scaleTypesRangesAndReversedDomainsPlaceValuesAsMeasured() {
        func scale(_ low: Double, _ high: Double, _ transform: _ScaleTransform, fixed: Bool = false) -> _Scale {
            var scale = _Scale()
            scale.domain = low...high
            scale.transform = transform
            _ChartModel.finish(&scale, length: 80, marks: nil, fixedDomain: fixed)
            return scale
        }
        func at(_ scale: _Scale, _ v: Double) -> CGFloat { (scale.fraction(of: .number(v)) ?? -1) * 80 }
        // Log: whole decades, a tick at each power of ten, 20 pt a decade over 80 pt.
        let log = scale(1, 5000, .log)
        #expect(log.domain == 1...10000 && log.ticks.map(\.label) == ["1", "10", "100", "1,000", "10,000"])
        #expect(abs(at(log, 100) - 40) < 1e-6 && abs(at(log, 5000) - 73.979) < 0.01)
        // A fixed log domain keeps its ends and marks the powers of ten inside it.
        let fixed = scale(2, 500, .log, fixed: true)
        #expect(fixed.domain == 2...500 && fixed.ticks.map(\.label) == ["10", "100"] && abs(at(fixed, 10) - 23.32) < 0.01)
        // Square root: a linear scale's ticks, placed by the root.
        let root = scale(0, 100, .squareRoot)
        #expect(root.ticks.map(\.label) == ["0", "25", "50", "75", "100"] && abs(at(root, 25) - 40) < 1e-9 && abs(at(root, 75) - 69.28) < 0.01)
        // A squared scale thins the ticks that crowd at its start.
        let squared = scale(0, 10, .power(2))
        #expect(squared.ticks.map(\.label) == ["0", "5", "10"] && abs(at(squared, 6) - 28.8) < 1e-9)
        // Symmetric log: sign(v) ln(1 + |v|), powers of ten either side of zero without ±1.
        let symmetric = scale(-100, 100, .symmetricLog(1))
        #expect(symmetric.ticks.map(\.label) == ["-100", "-10", "0", "10", "100"] && abs(at(symmetric, 10) - 60.78) < 0.01)
        #expect(abs((symmetric.value(at: 0.75)?.number ?? 0) - 9.05) < 0.01)
        // A range's padding keeps the scale inside the axis's ends; a reversed domain flips it.
        var padded = scale(0, 100, .linear, fixed: true)
        padded.startPadding = 10; padded.endPadding = 30
        #expect(at(padded, 0) == 10 && at(padded, 100) == 50 && padded.value(at: 30.0 / 80)?.number == 50)
        var reversed = scale(0, 80, .linear)
        reversed.flipped = true
        #expect(at(reversed, 20) == 60 && reversed.value(at: 0.25)?.number == 60)
        // Bands share the padded range.
        var bands = _Scale()
        bands.kind = .nominal; bands.categories = ["a", "b", "c", "d"]; bands.startPadding = 20; bands.endPadding = 20
        _ChartModel.finish(&bands, length: 118, marks: nil, fixedDomain: false)
        let first: ClosedRange<CGFloat> = bands.band(of: .category("a")) ?? 0...0
        #expect(abs(first.lowerBound * 118 - 20) < 1e-9)
        #expect(abs(first.upperBound * 118 - 39.5) < 1e-9)
    }

    /// Symbol size and line style scales (measured, `charts/symbol-scales`).
    /// `symbol(by:)` gives each value the symbol scale's next symbol, seven in Swift Charts'
    /// order and then again, and the legend's data follows the scales (`charts/legend-scales`).
    @Test func symbolsByValueAndLegendEntriesFollowTheScales() {
        let model = _ChartModel(records: records {
            ForEach(0..<9, id: \.self) { index in
                PointMark(x: .value("X", index), y: .value("Y", index)).symbol(by: .value("Kind", "K\(index)"))
            }
        }, configuration: _ChartConfiguration())
        #expect(model.symbolNames.count == 9 && model.series.isEmpty)
        #expect(model.records.map(\.symbol) == [.circle, .cross, .triangle, .plus, .square, .asterisk, .diamond, .circle, .cross])
        let sized = _ChartModel(records: records {
            ForEach([1.0, 16, 36], id: \.self) { weight in
                PointMark(x: .value("X", weight), y: .value("Y", weight)).symbolSize(by: .value("Weight", weight))
                LineMark(x: .value("X", weight), y: .value("Y", weight)).lineStyle(by: .value("Kind", weight < 10 ? "A" : "B"))
            }
        }, configuration: _ChartConfiguration())
        // 1 to 36 shows circles for 10, 20, 30 and 40; nothing for 0, whose area would be negative.
        #expect(sized.sizeLegend.map(\.label) == ["10", "20", "30", "40"])
        #expect(sized.sizeLegend.first.map { abs($0.area - (32 + 9.0 / 35 * 1168)) < 0.01 } == true)
        #expect(sized.styleNames == ["A", "B"] && sized.lineStylesBySeries["B"]?.dash == [4, 4])
    }

    @Test func symbolSizeAndLineStyleScalesResolveAsMeasured() {
        struct Reading: Identifiable { let id: Int; let weight: Double; let sensor: String }
        let readings = [Reading(id: 0, weight: 1, sensor: "A"), Reading(id: 1, weight: 16, sensor: "B"), Reading(id: 2, weight: 36, sensor: "C")]
        func model(_ change: (inout _ChartConfiguration) -> Void = { _ in }) -> _ChartModel {
            var configuration = _ChartConfiguration()
            change(&configuration)
            return _ChartModel(records: records {
                ForEach(readings) { reading in
                    PointMark(x: .value("X", reading.id), y: .value("Y", reading.id)).symbolSize(by: .value("Weight", reading.weight))
                    LineMark(x: .value("X", reading.id), y: .value("Y", reading.id)).lineStyle(by: .value("Sensor", reading.sensor))
                }
            }, configuration: configuration)
        }
        func sizes(_ model: _ChartModel) -> [CGFloat] { model.records.filter { $0.kind == .point }.compactMap(\.symbolSize) }
        // The area runs from 32 at the least value to 1200 at the greatest.
        #expect(sizes(model()).enumerated().allSatisfy { abs($0.element - [32, 532.57, 1200][$0.offset]) < 0.01 })
        #expect(sizes(model { $0.symbolSizeRange = 10...400 }).enumerated().allSatisfy { abs($0.element - [10, 177.14, 400][$0.offset]) < 0.01 })
        #expect(sizes(model { $0.symbolSizeRange = 10...400; $0.symbolSizeDomain = 0...72 }).enumerated().allSatisfy { abs($0.element - [15.42, 96.67, 205][$0.offset]) < 0.01 })
        // Lines: solid, 4 on 4 off, 8 on 4 off, round-capped 2 pt; a mapping's styles as given.
        let lines = model().records.filter { $0.kind == .line }
        #expect(lines.map { $0.lineStyle?.dash ?? [-1] } == [[], [4, 4], [8, 4]] && lines.allSatisfy { $0.lineStyle?.lineCap == .round && $0.lineStyle?.lineWidth == 2 })
        #expect(Set(lines.compactMap(\.styleSeries)) == ["A", "B", "C"])
        let mapped = model { $0.lineStyles = [("B", StrokeStyle(lineWidth: 3, dash: [6, 3]))] }.records.filter { $0.kind == .line }
        #expect(mapped[1].lineStyle?.lineWidth == 3 && mapped[1].lineStyle?.dash == [6, 3] && mapped[0].lineStyle?.dash == [])
    }

    /// Axis titles take strips off the chart's edges as Swift Charts' do (measured, `charts/titles`).
    @Test func axisTitlesTakeStripsOffTheChartsEdges() {
        let chart = CGRect(x: 0, y: 0, width: 288, height: 120)
        let title = CGSize(width: 28, height: 14)
        func slot(_ axis: Axis, _ position: AnnotationPosition, alignment: Alignment? = nil, spacing: CGFloat? = nil, in rect: inout CGRect) -> _AxisTitleSlot {
            var configuration = _AxisConfiguration()
            configuration.labelPosition = position
            configuration.labelAlignment = alignment
            configuration.labelSpacing = spacing
            return _AxisTitleSlot(axis: axis, configuration: configuration, size: title, yAxisLeading: false, taking: &rect)
        }
        // Defaults: the x title in a 16 pt row below with 8 pt above it, leading on the plot;
        // the y title in a row above, trailing at the chart's edge.
        var rect = chart
        let x = slot(.horizontal, .automatic, in: &rect)
        let y = slot(.vertical, .automatic, in: &rect)
        #expect(rect == CGRect(x: 0, y: 24, width: 288, height: 72))
        let plot = CGRect(x: 0, y: 24, width: 264, height: 52)
        #expect(x.center(plot: plot, chart: chart) == CGPoint(x: 14, y: 112))
        #expect(y.center(plot: plot, chart: chart) == CGPoint(x: 274, y: 8))
        // Beside the plot: a turned title in a 16 pt column, centred on the plot's height or at
        // the end its alignment names, the title's spacing between.
        rect = chart
        let leading = slot(.vertical, .leading, in: &rect)
        #expect(leading.isColumn && rect == CGRect(x: 24, y: 0, width: 264, height: 120))
        #expect(leading.center(plot: CGRect(x: 24, y: 0, width: 240, height: 100), chart: chart) == CGPoint(x: 8, y: 50))
        rect = chart
        let trailing = slot(.vertical, .trailing, alignment: .top, spacing: 10, in: &rect)
        #expect(rect == CGRect(x: 0, y: 0, width: 262, height: 120))
        #expect(trailing.center(plot: CGRect(x: 0, y: 0, width: 238, height: 100), chart: chart) == CGPoint(x: 280, y: 14))
        // A corner: the row above, and the plot the title's width and spacing from that side.
        rect = chart
        let corner = slot(.vertical, .topLeading, in: &rect)
        #expect(rect == CGRect(x: 36, y: 24, width: 252, height: 96))
        #expect(corner.center(plot: rect, chart: chart) == CGPoint(x: 14, y: 8))
        // An alignment moves a title along the plot.
        rect = chart
        let centred = slot(.horizontal, .bottom, alignment: .center, in: &rect)
        #expect(centred.center(plot: CGRect(x: 36, y: 0, width: 228, height: 76), chart: chart) == CGPoint(x: 150, y: 112))
    }

    /// Two titles on one edge share a strip, and a y title above or below lies along the
    /// chart's width at its axis's side (measured, `charts/title-pairs`).
    @Test func twoAxisTitlesOnOneEdgeShareAStrip() {
        let chart = CGRect(x: 0, y: 0, width: 288, height: 120)
        let title = CGSize(width: 28, height: 14)
        func slot(_ axis: Axis, _ position: AnnotationPosition, alignment: Alignment? = nil, sharing: _AxisTitleSlot? = nil, in rect: inout CGRect) -> _AxisTitleSlot {
            var configuration = _AxisConfiguration()
            configuration.labelPosition = position
            configuration.labelAlignment = alignment
            return _AxisTitleSlot(axis: axis, configuration: configuration, size: title, yAxisLeading: false, sharing: sharing, taking: &rect)
        }
        let plot = CGRect(x: 0, y: 24, width: 264, height: 72)
        // Both above: one row, the x title leading on the plot, the y title at the chart's end.
        var rect = chart
        var x = slot(.horizontal, .top, in: &rect)
        var y = slot(.vertical, .automatic, sharing: x, in: &rect)
        #expect(rect == CGRect(x: 0, y: 24, width: 288, height: 96))
        #expect(x.center(plot: plot, chart: chart) == CGPoint(x: 14, y: 8))
        #expect(y.center(plot: plot, chart: chart) == CGPoint(x: 274, y: 8))
        // Both below: the y title without an alignment is still at the chart's trailing edge.
        rect = chart
        x = slot(.horizontal, .automatic, in: &rect)
        y = slot(.vertical, .bottom, sharing: x, in: &rect)
        #expect(rect == CGRect(x: 0, y: 0, width: 288, height: 96))
        #expect(x.center(plot: plot, chart: chart) == CGPoint(x: 14, y: 112))
        #expect(y.center(plot: plot, chart: chart) == CGPoint(x: 274, y: 112))
        // Both at the leading side: one column, the two over each other.
        rect = chart
        x = slot(.horizontal, .leading, in: &rect)
        y = slot(.vertical, .leading, sharing: x, in: &rect)
        #expect(rect == CGRect(x: 24, y: 0, width: 264, height: 120))
        #expect(x.center(plot: plot, chart: chart) == y.center(plot: plot, chart: chart))
        // Trailing alignments above: the x title ends at the plot's edge, the y title at the chart's.
        rect = chart
        x = slot(.horizontal, .top, alignment: .trailing, in: &rect)
        y = slot(.vertical, .top, alignment: .trailing, sharing: x, in: &rect)
        #expect(x.center(plot: plot, chart: chart) == CGPoint(x: 250, y: 8))
        #expect(y.center(plot: plot, chart: chart) == CGPoint(x: 274, y: 8))
        // Titles on different edges keep a strip each.
        rect = chart
        x = slot(.horizontal, .automatic, in: &rect)
        y = slot(.vertical, .automatic, sharing: x, in: &rect)
        #expect(rect == CGRect(x: 0, y: 24, width: 288, height: 72))
    }

    @Test func barChartGeometryMatchesTheMeasurements() {
        // charts/bar: 288 × 208 inside 16 pt padding; the y column takes 24 (a 20 pt "100" + 4),
        // the x labels 20 below; bars 70 % of a 44 pt band from a 188 pt plot.
        let (_, commands) = render(Chart(Self.sales + [Sale(month: "Apr", amount: 71, kind: "Online"), Sale(month: "May", amount: 64, kind: "Online"), Sale(month: "Jun", amount: 90, kind: "Online")]) { sale in
            BarMark(x: .value("Month", sale.month), y: .value("Sales", sale.amount))
        }.padding(16))
        let fills = commands.compactMap { command -> CGRect? in
            if case .fillPath(let path, let color, _) = command, color.blue == 1 { return path.boundingRect }
            return nil
        }
        #expect(fills.count == 6)
        let jan = fills[0]
        #expect(abs(jan.minX - 22.6) < 0.05 && abs(jan.width - 30.8) < 0.05 && abs(jan.minY - 125.04) < 0.05 && abs(jan.maxY - 204) < 0.01)
        // Grid: the vertical band edges (dashed) and five horizontal ticks (solid).
        let strokes = commands.compactMap { command -> (CGRect, Bool)? in
            if case .strokePath(let path, let style, _) = command { return (path.boundingRect, !style.dash.isEmpty) }
            return nil
        }
        let verticals = strokes.filter { $0.0.width == 0 }
        let horizontals = strokes.filter { $0.0.height == 0 }
        #expect(verticals.count == 7 && verticals.allSatisfy(\.1) && verticals.map { $0.0.minX } == [16, 60, 104, 148, 192, 236, 280])
        #expect(horizontals.count == 5 && horizontals.allSatisfy { !$0.1 } && horizontals.map { $0.0.minY } == [204, 157, 110, 63, 16])
        // Labels: the months centred under their bands 5 below the plot, the values 4 after it.
        let texts = commands.compactMap { command -> (String, CGPoint)? in
            if case .drawText(let string, _, let origin, _) = command { return (string, origin) }
            return nil
        }
        #expect(texts.map(\.0) == ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "0", "25", "50", "75", "100"])
        #expect(texts[0].1.x < 38 && texts[0].1.x > 28 && abs(texts[0].1.y - (209 + 11)) < 1)   // baseline of a 14 pt line box
        #expect(texts[6].1.x == 284 && abs(texts[10].1.y - (16 - 7 + 11)) < 1)
    }

    @Test func sectorsShareTheCircleClockwiseFromTheTop() {
        let out = records {
            SectorMark(angle: .value("Steps", 1), innerRadius: .ratio(0.5), angularInset: 2)
            SectorMark(angle: .value("Steps", 1), innerRadius: .ratio(0.5), angularInset: 2)
            SectorMark(angle: .value("Steps", 2), innerRadius: .ratio(0.5), angularInset: 2)
        }.enumerated().map { entry -> _MarkRecord in var r = entry.element; r.index = entry.offset; return r }
        #expect(out.map(\.kind) == [.sector, .sector, .sector] && out[0].innerRadius == .ratio(0.5) && out[0].angularInset == 2)
        let spans = out.compactMap { _sectorSpan($0, records: out) }
        #expect(spans.count == 3)
        #expect(abs(spans[0].lowerBound + .pi / 2) < 1e-9 && abs(spans[0].upperBound) < 1e-9)
        #expect(abs(spans[1].upperBound - .pi / 2) < 1e-9 && abs(spans[2].upperBound - 3 * .pi / 2) < 1e-9)
        // A quarter ring from the top to the right between radii 50 and 100.
        let quarter = _sectorPath(center: CGPoint(x: 100, y: 100), inner: 50, outer: 100, start: -.pi / 2, end: 0, inset: 0).boundingRect
        #expect(abs(quarter.minX - 100) < 0.01 && abs(quarter.maxX - 200) < 0.01 && abs(quarter.minY) < 0.01 && abs(quarter.maxY - 100) < 0.01)
        // An inset moves both edges in by all of it.
        let inset = _sectorPath(center: CGPoint(x: 100, y: 100), inner: 50, outer: 100, start: -.pi / 2, end: 0, inset: 4).boundingRect
        #expect(abs(inset.minX - 104) < 0.01 && abs(inset.maxY - 96) < 0.01)
        // Two neighbours with an inset of 1.5 leave a 3-point gap along their shared edge (#369).
        let upper = _sectorPath(center: CGPoint(x: 100, y: 100), inner: 50, outer: 100, start: -.pi / 2, end: 0, inset: 1.5).boundingRect
        let lower = _sectorPath(center: CGPoint(x: 100, y: 100), inner: 50, outer: 100, start: 0, end: .pi / 2, inset: 1.5).boundingRect
        #expect(abs(lower.minY - upper.maxY - 3) < 0.01)
        // cornerRadius rounds the corners between the edges and the arcs (charts/sectors): the
        // plain ring's corner points fall outside, its middle stays, and a pie keeps its tip.
        let c = CGPoint(x: 100, y: 100)
        let plain = _sectorPath(center: c, inner: 50, outer: 100, start: -.pi / 2, end: 0, inset: 0)
        let rounded = _sectorPath(center: c, inner: 50, outer: 100, start: -.pi / 2, end: 0, inset: 0, cornerRadius: 10)
        for corner in [CGPoint(x: 101, y: 1), CGPoint(x: 199, y: 99), CGPoint(x: 101, y: 49), CGPoint(x: 151, y: 99)] {
            #expect(plain.contains(corner) && !rounded.contains(corner))
        }
        #expect(rounded.contains(CGPoint(x: 153, y: 47)) && rounded.contains(CGPoint(x: 103, y: 25)) && rounded.contains(CGPoint(x: 175, y: 97)))
        let roundedPie = _sectorPath(center: c, inner: 0, outer: 100, start: -.pi / 2, end: 0, inset: 0, cornerRadius: 10)
        #expect(roundedPie.contains(CGPoint(x: 101, y: 99)) && !roundedPie.contains(CGPoint(x: 101, y: 1)))
        // A ring thinner than two radii rounds by half its width.
        let thin = _sectorPath(center: c, inner: 90, outer: 100, start: -.pi / 2, end: 0, inset: 0, cornerRadius: 20).boundingRect
        #expect(thin.maxX <= 200.01 && thin.minY >= -0.01 && thin.width > 80)
        #expect(_sectorRadius(.inset(10), full: 100, automatic: 0) == 90 && _sectorRadius(.fixed(30), full: 100, automatic: 0) == 30 && _sectorRadius(.automatic, full: 100, automatic: 0) == 0)
        // The inner radius is resolved against the outer one, not the plot (#365).
        #expect(_sectorRadii(inner: .ratio(0.5), outer: .fixed(40), full: 100).inner == 20 && _sectorRadii(inner: .ratio(0.5), outer: .fixed(40), full: 100).outer == 40)
        #expect(_sectorRadii(inner: .inset(10), outer: .fixed(40), full: 100).inner == 30 && _sectorRadii(inner: .inset(10), outer: .fixed(40), full: 100).outer == 40)
        #expect(_sectorRadii(inner: .ratio(0.6), outer: .automatic, full: 100).inner == 60 && _sectorRadii(inner: .ratio(0.6), outer: .automatic, full: 100).outer == 100)
        #expect(_sectorRadii(inner: .fixed(80), outer: .ratio(0.5), full: 100).inner == 50 && _sectorRadii(inner: .fixed(80), outer: .ratio(0.5), full: 100).outer == 50)
    }

    @Test func aPieChartPaintsItsSectorsWithoutAxes() {
        let (_, commands) = render(Chart {
            SectorMark(angle: .value("Steps", 3))
            SectorMark(angle: .value("Steps", 1), innerRadius: .ratio(0.6))
        }, size: CGSize(width: 200, height: 100))
        let fills = commands.compactMap { command -> CGRect? in
            if case .fillPath(let path, let color, _) = command, color.blue == 1 { return path.boundingRect }
            return nil
        }
        #expect(fills.count == 2)
        // The circle's radius is half the shorter side, centred in the plot: the first sector
        // runs three quarters of the way round from the top, the second the last quarter.
        #expect(abs(fills[0].minX - 50) < 0.01 && abs(fills[0].maxX - 150) < 0.01 && abs(fills[0].minY) < 0.01 && abs(fills[0].maxY - 100) < 0.01)
        #expect(abs(fills[1].minX - 50) < 0.01 && abs(fills[1].maxX - 100) < 0.01 && abs(fills[1].maxY - 50) < 0.01)
        let strokes = commands.filter { if case .strokePath = $0 { return true } else { return false } }
        #expect(strokes.isEmpty && drawn(commands).isEmpty)
    }

    @Test func horizontalBarsRuleAndAnnotation() {
        // charts/scales: inside labels, 4 pt corners at the value end only, a 0...100 domain
        // whose "100" label is dropped at the edge; the legend hidden.
        let (_, commands) = render(Chart(Self.stores) { sale in
            BarMark(x: .value("Sales", sale.amount), y: .value("Month", sale.month))
                .foregroundStyle(by: .value("Kind", sale.kind))
                .cornerRadius(4)
        }
        .chartXScale(domain: 0...100)
        .chartYAxis { AxisMarks(position: .leading) }
        .chartLegend(.hidden)
        .padding(16))
        #expect(drawn(commands) == ["0", "25", "50", "75", "Jan", "Feb", "Mar"])   // no "100" at the edge, no legend
        let bars = commands.compactMap { command -> Path? in
            if case .fillPath(let path, _, _) = command { return path }
            return nil
        }
        #expect(bars.count == 3)
        // The plot is 288 wide, 188 tall: three bands of 62.67, the bar in the 42.67 under the label.
        let jan = bars[0].boundingRect
        #expect(abs(jan.minX - 16) < 0.01 && abs(jan.maxX - (16 + 0.3 * 288)) < 0.01 && abs(jan.height - 0.7 * (188 / 3 - 20)) < 0.01)
        // A rule with an annotation above it at the leading edge.
        let (_, ruled) = render(Chart {
            ForEach(Self.sales) { sale in AreaMark(x: .value("Month", sale.month), y: .value("Sales", sale.amount)) }
            RuleMark(y: .value("Average", 60)).foregroundStyle(.red).annotation(position: .top, alignment: .leading) { Text("Average").font(.caption) }
        }.chartXAxis(.hidden).padding(16))
        let rule = ruled.compactMap { command -> (CGRect, StrokeStyle)? in
            if case .strokePath(let path, let style, let color) = command, color.red == 1 { return (path.boundingRect, style) }
            return nil
        }
        #expect(rule.count == 1 && rule[0].1.lineWidth == 2 && rule[0].1.lineCap == .round && abs(rule[0].0.minY - (224 - 0.6 * 208)) < 0.01 && rule[0].0.minX == 16 && rule[0].0.maxX == 280)
        let annotation = ruled.compactMap { command -> CGPoint? in
            if case .drawText("Average", _, let origin, _) = command { return origin }
            return nil
        }
        #expect(annotation.count == 1 && annotation[0].x == 16 && annotation[0].y < rule[0].0.minY - 4)
        #expect(!ruled.contains { if case .strokePath(_, let style, _) = $0 { return !style.dash.isEmpty } else { return false } })   // no vertical grid with the x axis hidden
    }

    @Test func legendAndProxy() {
        let (_, commands) = render(Chart(Self.sales + Self.stores) { sale in
            PointMark(x: .value("Month", sale.month), y: .value("Sales", sale.amount)).foregroundStyle(by: .value("Kind", sale.kind))
        }.padding(16))
        // Two 8 pt swatches in the 16 pt legend row 5 below the canvas; six 8 pt points.
        let ellipses = commands.compactMap { command -> CGRect? in
            if case .fillPath(let path, _, _) = command, abs(path.boundingRect.width - 8) < 0.01 { return path.boundingRect }
            return nil
        }
        #expect(ellipses.count == 8)
        let legendSwatch = ellipses.max { $0.minY < $1.minY }!
        #expect(legendSwatch.minX == 16 && abs(legendSwatch.midY - (224 - 8)) < 0.01)
        #expect(drawn(commands).suffix(2) == ["Online", "Store"])
        var captured: ChartProxy?
        let (_, _) = render(Chart(Self.sales) { sale in
            BarMark(x: .value("Month", sale.month), y: .value("Sales", sale.amount))
        }.chartOverlay { proxy in _ProxyCapture(proxy: proxy) { captured = $0 } }.padding(16))
        let proxy = try! #require(captured)
        #expect(proxy.plotSize.height == 188)
        #expect(proxy.position(forX: "Feb").map { abs($0 - proxy.plotSize.width / 2) < 0.01 } == true)
        #expect(proxy.position(forY: 50.0).map { abs($0 - 94) < 0.01 } == true)
        let month: String? = proxy.value(atX: 10)
        #expect(month == "Jan")
    }

    @Test func positionScalesOverARangeOfPointsAndTheFiveLineStyles() {
        // Measured on Swift Charts (charts/scale-ranges): x runs from the plot's leading edge,
        // y from its top with the domain's lower end at the range's lower bound.
        var x = _Scale(); x.length = 240; x.points = 40...200
        #expect(abs(x.placed(0) * 240 - 40) < 0.001)
        #expect(abs(x.placed(1) * 240 - 200) < 0.001)
        #expect(abs(x.unplaced(x.placed(0.25)) - 0.25) < 0.001)
        var y = _Scale(); y.length = 100; y.points = 10...50; y.pointsFromEnd = true
        #expect(abs((1 - y.placed(0)) * 100 - 10) < 0.001)
        #expect(abs((1 - y.placed(1)) * 100 - 50) < 0.001)
        #expect(abs(y.unplaced(y.placed(0.6)) - 0.6) < 0.001)
        // Five styles, then the first again.
        let dashes = (0..<6).map { _ChartModel.lineStyle(at: $0).dash }
        #expect(dashes[0].isEmpty && dashes[5].isEmpty)
        #expect(dashes[1] == [4, 4] && dashes[2] == [8, 4] && dashes[3] == [8, 4, 2, 4])
        #expect(dashes[4].count == 2 && abs(dashes[4][0] + dashes[4][1] - 3) < 0.001)
    }

    @Test func automaticValuesKeepAMinimumStride() {
        // FoodTruck's temperature axis: six marks wanted, no closer than 5 apart, the scale fitted
        // to the data (51 to 62), and the lower bound left where the data starts.
        func labels(_ values: AxisMarkValues) -> [String] {
            let temperatures = [51.0, 55.0, 58.0, 62.0]
            let (_, commands) = render(Chart(temperatures, id: \.self) { t in
                LineMark(x: .value("X", "\(t)"), y: .value("Y", t))
            }
            .chartYScale(domain: .automatic(includesZero: false))
            .chartYAxis { AxisMarks(values: values) { _ in AxisValueLabel() } }
            .chartXAxis(.hidden)
            .padding(16))
            return drawn(commands)
        }
        #expect(labels(.automatic(minimumStride: 5, desiredCount: 6, roundLowerBound: false)) == ["55", "60", "65"])
        #expect(labels(.automatic(minimumStride: 5, desiredCount: 6, roundLowerBound: true)) == ["50", "55", "60", "65"])
        // A fractional stride (Swift Charts' BinaryFloatingPoint overload).
        let stride: Double = 0.5
        #expect(labels(.automatic(minimumStride: stride * 10, desiredCount: 6)) == ["50", "55", "60", "65"])
    }

    @Test func dateBinsStepByCalendarUnits() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let start = Date(timeIntervalSinceReferenceDate: 5400)      // 01:30
        let end = Date(timeIntervalSinceReferenceDate: 36000)       // 10:00
        let bins = DateBins(unit: .hour, by: 3, calendar: calendar, range: start...end)
        #expect(bins.thresholds.map(\.timeIntervalSinceReferenceDate) == [3600, 14400, 25200, 36000])
        #expect(bins.count == 3 && bins[1].lowerBound.timeIntervalSinceReferenceDate == 14400)
        #expect(bins.index(for: start) == 0 && bins.index(for: end) == 2)
        #expect(DateBins(timeInterval: 3600, range: start...end).thresholds.count == 10)
    }

    @Test func areaRangesBySeries() {
        // FoodTruck's weather card: one band per series between a low and each value.
        let out = records {
            AreaMark(x: .value("Hour", 1), yStart: .value("T", 50), yEnd: .value("T", 60), series: .value("S", "A"))
            AreaMark(x: .value("Hour", 1), yStart: .value("T", 50), yEnd: .value("T", 70), series: .value("S", "B"))
        }
        #expect(out.map(\.dodge) == ["A", "B"] && out.map(\.kind) == [.area, .area])
    }

    @Test func axisMarksCustomise() {
        let (_, commands) = render(Chart(Self.sales) { sale in
            BarMark(x: .value("Month", sale.month), y: .value("Sales", sale.amount))
        }
        .chartYAxis { AxisMarks(values: [0, 50, 100]) { AxisGridLine(); AxisValueLabel(format: FloatingPointFormatStyle<Double>.number.precision(.fractionLength(1))) } }
        .chartXAxis { AxisMarks { AxisValueLabel() } }
        .padding(16))
        #expect(drawn(commands) == ["Jan", "Feb", "Mar", "0.0", "50.0", "100.0"])
        // No grid lines on the x axis (labels only), three on the y axis.
        let strokes = commands.filter { if case .strokePath = $0 { return true } else { return false } }
        #expect(strokes.count == 3)
    }

    @Test func axisMarksWithAFormat() {
        // `AxisMarks(format:values:)` (Mlem's uptime chart): the default grid lines and ticks,
        // with labels in the format.
        let (_, commands) = render(Chart(Self.sales) { sale in
            BarMark(x: .value("Month", sale.month), y: .value("Sales", sale.amount))
        }
        .chartYAxis { AxisMarks(format: FloatingPointFormatStyle<Double>.number.precision(.fractionLength(1)), values: [0, 50, 100]) }
        .chartXAxis { AxisMarks { AxisValueLabel() } }
        .padding(16))
        #expect(drawn(commands) == ["Jan", "Feb", "Mar", "0.0", "50.0", "100.0"])
        // A grid line per y value (ticks are not drawn, as in axisMarksCustomise).
        let strokes = commands.filter { if case .strokePath = $0 { return true } else { return false } }
        #expect(strokes.count == 3)
    }
}

/// Hands the proxy to the test.
struct _ProxyCapture: View {
    let proxy: ChartProxy
    let capture: (ChartProxy) -> Void
    var body: some View {
        capture(proxy)
        return Color.clear
    }
}

/// A text engine with the macOS 11 pt metrics the chart's labels use (digits 6.4 wide, the
/// month names as measured, 14 pt line boxes with the baseline at 11) and 10 pt captions.
final class MetricsTextEngine: TextEngine {
    func layout(_ runs: [StyledRun], options: TextLayoutOptions, width: CGFloat?) -> TextLayout {
        let string = runs.map(\.string).joined()
        let size = runs.first?.font.size ?? 13
        let widths: [String: CGFloat] = ["Jan": 18.6, "Feb": 19.4, "Mar": 20.4, "Apr": 18.3, "May": 21.6, "Jun": 18.6, "Online": 33.5, "Store": 28.2, "Average": 38.9]
        let w = widths[string] ?? CGFloat(string.count) * size * 0.58
        let height: CGFloat = size <= 10 ? 12 : 14
        let baseline: CGFloat = size <= 10 ? 9.5 : 11
        let line = TextLayout.Line(range: string.startIndex..<string.endIndex, width: w, baseline: baseline, fragments: [TextLayout.Fragment(text: string, run: 0, x: 0, width: w)])
        return TextLayout(size: CGSize(width: w, height: height), firstBaseline: baseline, lastBaseline: baseline, lines: [line])
    }

    func metrics(for font: ResolvedFont) -> FontMetrics {
        FontMetrics(lineHeight: font.size <= 10 ? 12 : 14, spacingBelow: 0, spacingAbove: 0, textToText: 0)
    }
}
#endif
