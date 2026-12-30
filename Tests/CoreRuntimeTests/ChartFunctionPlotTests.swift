// Function plots (charts/function-plots): a curve or area drawn from a function, sampled across
// its own domain, the chart's fixed x domain, or the x extent of the other marks.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless
import Charts

#if !os(WASI)
@Suite @MainActor struct ChartFunctionPlotTests {
    private func model(_ content: some ChartContent, xDomain: _ScaleDomain? = nil) -> _ChartModel {
        var records: [_MarkRecord] = []
        content._collect(into: &records)
        return model(records, xDomain: xDomain)
    }

    private func model<C: ChartContent>(xDomain: _ScaleDomain? = nil, @ChartContentBuilder _ content: () -> C) -> _ChartModel {
        model(content(), xDomain: xDomain)
    }

    private func model(_ records: [_MarkRecord], xDomain: _ScaleDomain?) -> _ChartModel {
        var configuration = _ChartConfiguration()
        configuration.xDomain = xDomain
        return _ChartModel(records: records, configuration: configuration)
    }

    @Test func aCurveIsSampledAcrossItsDomain() throws {
        let line = model(LinePlot(x: "x", y: "y", domain: 0...2) { $0 * $0 })
        #expect(line.records.count == 203)
        #expect(line.records.allSatisfy { $0.kind == .line && $0.lineGroup == 0 })
        let first = try #require(line.records.first)
        let last = try #require(line.records.last)
        #expect(first.x == .number(0) && first.y == .number(0))
        #expect(last.x == .number(2) && last.y == .number(4))
        #expect(first.xLabel == "x" && first.yLabel == "y")
    }

    @Test func withoutADomainItFollowsTheChart() throws {
        let fixed = model(LinePlot(x: "x", y: "y") { $0 }, xDomain: .numbers(-1...3))
        #expect(fixed.records.first?.x == .number(-1) && fixed.records.last?.x == .number(3))

        // Beside other marks the curve spans their x values and zero (`charts/function-ends`).
        let mixed = model {
            PointMark(x: .value("x", 10.0), y: .value("y", 1.0))
            PointMark(x: .value("x", 20.0), y: .value("y", 2.0))
            LinePlot(x: "x", y: "y") { $0 / 10 }
        }
        let samples = mixed.records.filter { $0.lineGroup != nil }
        #expect(samples.first?.x == .number(0) && samples.last?.x == .number(20))
        #expect(mixed.records.filter { $0.kind == .point }.count == 2)
    }

    /// Swift Charts on macOS 27.0.1 and iOS 27.2: x² over 0...3 has a y scale to 8.9286, not 9,
    /// 5 + x one from 5.0385 to 7.9881, and a parametric curve an x scale that ends short too.
    @Test func theScaleIsReadShortOfTheEnds() {
        let square = model(LinePlot(x: "x", y: "y", domain: 0...3) { $0 * $0 })
        #expect(abs(square.y.domain.upperBound - 8.928593871429383) < 1e-9 && square.x.domain == 0...3)
        let falling = model(LinePlot(x: "x", y: "y", domain: 0...3) { -5 - $0 })
        #expect(abs(falling.y.domain.lowerBound + 7.98807527874205) < 1e-9)
        let curve = model(LinePlot(x: "x", y: "y", t: "t", domain: 0...3) { (x: $0, y: $0) })
        #expect(abs(curve.x.domain.upperBound - 2.98807527874205) < 1e-9)
    }

    /// Without a domain a function runs over the finished axis: -10 to 10 alone, 0 to 60 beside
    /// points at 3 and 47, 0 to 9 beside 2 and 9 without axes, 0 to 6 beside one over 1...6.
    @Test func withoutADomainItRunsOverTheFinishedAxis() {
        func span<C: ChartContent>(hidden: Bool = false, @ChartContentBuilder _ content: () -> C) -> ClosedRange<Double>? {
            var records: [_MarkRecord] = []
            content()._collect(into: &records)
            var configuration = _ChartConfiguration()
            if hidden { configuration.xAxis.visibility = .hidden }
            var model = _ChartModel(records: records, configuration: configuration)
            _ = _ChartPainter.geometry(finishing: &model, configuration: configuration, size: CGSize(width: 176, height: 115), labelHeight: 14, labelWidth: { _ in 20 })
            let xs = model.records.filter { $0.lineGroup == 0 }.compactMap { $0.x?.number }
            guard let low = xs.min(), let high = xs.max() else { return nil }
            return low...high
        }
        func points(_ a: Double, _ b: Double) -> some ChartContent {
            ForEach([a, b], id: \.self) { PointMark(x: .value("x", $0), y: .value("y", 1.0)) }
        }
        #expect(span { LinePlot(x: "x", y: "y") { $0 } } == -10...10)
        #expect(span { LinePlot(x: "x", y: "y") { $0 }; points(3, 47) } == 0...60)
        #expect(span { LinePlot(x: "x", y: "y") { $0 }; points(-13, 47) } == -25...50)
        #expect(span(hidden: true) { LinePlot(x: "x", y: "y") { $0 }; points(2, 9) } == 0...9)
        #expect(span { LinePlot(x: "x", y: "y") { $0 }; LinePlot(x: "x", y: "y", domain: 1...6) { $0 } } == 0...6)
    }

    @Test func undefinedValuesAreLeftOutAndBandsHaveTwoEdges() throws {
        let gaps = model(LinePlot(x: "x", y: "y", domain: -1...1) { 1 / $0 })
        #expect(gaps.records.allSatisfy { $0.y?.number?.isFinite == true })
        #expect(gaps.records.count < 203)

        let band = model(AreaPlot(x: "x", yStart: "low", yEnd: "high", domain: 0...1) { (yStart: $0, yEnd: $0 + 1) })
        let last = try #require(band.records.last)
        #expect(last.kind == .area && last.y == nil && last.yStart == .number(1) && last.yEnd == .number(2))

        let circle = model(LinePlot(x: "x", y: "y", t: "t", domain: 0...(2 * .pi)) { (x: cos($0), y: sin($0)) })
        #expect(circle.records.count == 203)
        #expect(abs((circle.records[51].x.flatMap(\.number) ?? 1)) < 0.01)
    }

    /// Labels as Text and as resources (#973).
    @Test func labelsTakeTextAndResources() throws {
        let x = Text("Time")
        let y = Text("Distance")
        let line = model(LinePlot(x: x, y: y, domain: 0...1) { $0 })
        #expect(line.records.first?.xLabel == "Time" && line.records.first?.yLabel == "Distance")
        let area = model(AreaPlot(x: x, yStart: Text("Low"), yEnd: Text("High"), domain: 0...1) { (yStart: 0, yEnd: $0) })
        #expect(area.records.first?.yLabel == "Low")
        let tx = LocalizedStringResource("t")
        let resource = model(LinePlot(x: LocalizedStringResource("Time"), y: LocalizedStringResource("Distance"), t: tx, domain: 0...1) { (x: $0, y: $0) })
        #expect(resource.records.count == 203)
        _ = model(AreaPlot(x: x, y: y, domain: 0...1) { $0 })
    }

    /// A typed Float step for axis values (#945).
    @Test func strideTakesAFloatStep() {
        let step: Float = 2.5
        _ = AxisMarks(values: .stride(by: step))
    }

    @Test func twoCurvesStaySeparateLines() {
        let both = model {
            LinePlot(x: "x", y: "y", domain: 0...1) { $0 }
            LinePlot(x: "x", y: "y", domain: 0...1) { 1 - $0 }
        }
        #expect(Set(both.records.compactMap(\.lineGroup)).count == 2)
    }

    /// Function areas fill from zero one over the other, with a series too, and beside marks
    /// (measured on macOS 27.0.1 and iOS 27.2).
    @Test func functionAreasDoNotStack() {
        let both = model {
            AreaPlot(x: "x", y: "y", domain: 0...3) { 3 + $0 }.foregroundStyle(by: .value("s", "a"))
            AreaPlot(x: "x", y: "y", domain: 0...3) { 4 + $0 }.foregroundStyle(by: .value("s", "b"))
            ForEach([0.0, 1.5, 3], id: \.self) { AreaMark(x: .value("x", $0), y: .value("y", 3.0)) }
        }
        #expect(both.records.allSatisfy { ($0.yStart?.number ?? 0) == 0 && ($0.yEnd?.number ?? 0) <= 7 })
        #expect(both.y.domain.upperBound < 7.5)
    }

    /// Marks stack at one place when their values are equal, not when their labels are: 1 and
    /// 1.004 are both written "1" (measured on macOS 27.0.1 and iOS 27.2, down to 1e-15 apart).
    @Test(arguments: [0, 1e-15, 0.001, 0.004]) func onlyEqualPlacesStack(apart: Double) {
        let bars = model {
            BarMark(x: .value("x", 1.0), y: .value("y", 3.0))
            BarMark(x: .value("x", 1.0 + apart), y: .value("y", 3.0))
        }
        #expect(bars.y.domain.upperBound == (apart == 0 ? 6 : 3))
        #expect(bars.records.contains { $0.stacked } == (apart == 0))
    }
}
#endif
