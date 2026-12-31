// Vectorized plots (charts/vectorized-plots): a plot draws what a `ForEach` of its marks draws,
// and the key path modifiers style each element's mark from the element.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless
import Charts

#if !os(WASI)
private struct PlotSale: Identifiable {
    let id: Int
    let month: String
    let units: Double
    let low: Double
    let region: String
    let weight: CGFloat
}

private let plotSales = [
    PlotSale(id: 0, month: "Jan", units: 40, low: 10, region: "North", weight: 1),
    PlotSale(id: 1, month: "Feb", units: 25, low: 5, region: "South", weight: 0.5),
    PlotSale(id: 2, month: "Mar", units: 60, low: 20, region: "North", weight: 0.25),
]

@Suite @MainActor struct ChartVectorizedPlotTests {
    private func fills(_ chart: some View) -> [CGRect] {
        let runtime = Runtime()
        runtime.textEngine = MetricsTextEngine()
        runtime.mount(chart.chartXAxis(.hidden).chartYAxis(.hidden).chartLegend(.hidden).frame(width: 320, height: 240))
        runtime.layout(in: CGSize(width: 320, height: 240))
        return runtime.render(scale: 2).commands.compactMap { command in
            if case .fillPath(let path, _, _) = command { return path.boundingRect }
            return nil
        }
    }

    /// The rectangles the chart's symbols (its annotations) fill, in the chart's space.
    private func tags(_ chart: some View) -> [CGRect] {
        let runtime = Runtime()
        runtime.textEngine = MetricsTextEngine()
        runtime.mount(chart.chartXAxis(.hidden).chartYAxis(.hidden).chartLegend(.hidden).frame(width: 320, height: 240))
        runtime.layout(in: CGSize(width: 320, height: 240))
        var stack: [CGAffineTransform] = [], current = CGAffineTransform.identity
        var rects: [CGRect] = []
        for command in runtime.render(scale: 2).commands {
            switch command {
            case .save: stack.append(current)
            case .restore: current = stack.popLast() ?? .identity
            case .concat(let t): current = t.concatenating(current)
            case .fillRect(let rect, _): rects.append(rect.applying(current))
            default: break
            }
        }
        return rects
    }

    private func records(_ content: some ChartContent) -> [_MarkRecord] {
        var records: [_MarkRecord] = []
        content._collect(into: &records)
        return records
    }

    @Test func barPlotDrawsWhatItsMarksDraw() {
        let plot = fills(Chart { BarPlot(plotSales, x: .value("Month", \.month), y: .value("Units", \.units)) })
        let marks = fills(Chart { ForEach(plotSales) { BarMark(x: .value("Month", $0.month), y: .value("Units", $0.units)) } })
        #expect(plot.count == 3)
        #expect(plot == marks)

        let ranged = fills(Chart { BarPlot(plotSales, x: .value("Month", \.month), yStart: .value("Low", \.low), yEnd: .value("Units", \.units), width: .ratio(0.5)) })
        let rangedMarks = fills(Chart {
            ForEach(plotSales) { BarMark(x: .value("Month", $0.month), yStart: .value("Low", $0.low), yEnd: .value("Units", $0.units), width: .ratio(0.5)) }
        })
        #expect(ranged.count == 3)
        #expect(ranged == rangedMarks)
    }

    @Test func pointAndRectanglePlotsMatchTheirMarks() {
        let points = fills(Chart { PointPlot(plotSales, x: .value("Month", \.month), y: .value("Units", \.units)) })
        let pointMarks = fills(Chart { ForEach(plotSales) { PointMark(x: .value("Month", $0.month), y: .value("Units", $0.units)) } })
        #expect(!points.isEmpty)
        #expect(points == pointMarks)

        let cells = fills(Chart { RectanglePlot(plotSales, x: .value("Month", \.month), y: .value("Region", \.region)) })
        let cellMarks = fills(Chart { ForEach(plotSales) { RectangleMark(x: .value("Month", $0.month), y: .value("Region", $0.region)) } })
        #expect(cells.count == 3)
        #expect(cells == cellMarks)
    }

    @Test func eachKindMakesOneRecordPerElement() {
        #expect(records(LinePlot(plotSales, x: .value("Month", \.month), y: .value("Units", \.units))).map(\.kind) == [.line, .line, .line])
        #expect(records(AreaPlot(plotSales, x: .value("Month", \.month), yStart: .value("Low", \.low), yEnd: .value("Units", \.units))).map(\.kind) == [.area, .area, .area])
        #expect(records(RulePlot(plotSales, y: .value("Units", \.units))).map(\.kind) == [.rule, .rule, .rule])
        #expect(records(SectorPlot(plotSales, angle: .value("Units", \.units), innerRadius: .ratio(0.5))).map(\.innerRadius) == [.ratio(0.5), .ratio(0.5), .ratio(0.5)])
        #expect(records(LinePlot(plotSales, x: .value("Month", \.month), y: .value("Units", \.units), series: .value("Region", \.region))).map(\.dodge) == ["North", "South", "North"])
    }

    @Test func keyPathModifiersStyleEachElement() {
        let styled = records(
            PointPlot(plotSales, x: .value("Month", \.month), y: .value("Units", \.units))
                .foregroundStyle(by: .value("Region", \.region))
                .opacity(\.weight)
                .symbolSize(\.weight)
                .position(by: .value("Region", \.region))
        )
        #expect(styled.map(\.series) == ["North", "South", "North"])
        #expect(styled.map(\.seriesLabel) == ["Region", "Region", "Region"])
        #expect(styled.map(\.opacity) == [1, 0.5, 0.25])
        #expect(styled.map(\.symbolSize) == [1, 0.5, 0.25])
        #expect(styled.map(\.dodge) == ["North", "South", "North"])
        #expect(styled.map(\.index) == [0, 1, 2])

        // The key path's opacity is nearer the marks and wins over a plain one after it (measured
        // on macOS 27.0.1, with styles and symbol sizes the same).
        let faded = records(BarPlot(plotSales, x: .value("Month", \.month), y: .value("Units", \.units)).opacity(\.weight).opacity(0.5))
        #expect(faded.map(\.opacity) == [1, 0.5, 0.25])
    }

    @Test func dimensionsReadFromEachElement() {
        let bars = records(BarPlot(plotSales, x: .value("Month", \.month), y: .value("Units", \.units), width: .fixed(\.weight)))
        #expect(bars.map(\.width) == [.fixed(1), .fixed(0.5), .fixed(0.25)])
        let literal = records(BarPlot(plotSales, x: .value("Month", \.month), y: .value("Units", \.units), width: 12))
        #expect(literal.map(\.width) == [.fixed(12), .fixed(12), .fixed(12)])
    }
    /// Measured on macOS 27.0.1 (`charts/plots`): areas named by `series:` stack, and bars
    /// dodged by `position(by:)` each take 70 % of their own share of the band.
    @Test func seriesAreasStackAndDodgedBarsKeepTheirGaps() {
        let areas = records(AreaPlot(plotSales, x: .value("Month", \.month), y: .value("Units", \.units), series: .value("Region", \.region)))
        #expect(areas.allSatisfy { $0.dodge != nil })
        let twoAtJan = [PlotSale(id: 0, month: "Jan", units: 40, low: 0, region: "North", weight: 1), PlotSale(id: 1, month: "Jan", units: 20, low: 0, region: "South", weight: 1)]
        let stacked = fills(Chart { AreaPlot(twoAtJan + [PlotSale(id: 2, month: "Feb", units: 40, low: 0, region: "North", weight: 1), PlotSale(id: 3, month: "Feb", units: 20, low: 0, region: "South", weight: 1)],
                                             x: .value("Month", \.month), y: .value("Units", \.units), series: .value("Region", \.region)).foregroundStyle(by: .value("Region", \.region)) })
        // The second series sits on the first: its area starts at the first's top, not the baseline.
        #expect(stacked.count == 2 && abs(stacked[1].maxY - stacked[0].minY) < 0.5 && stacked[1].minY < stacked[0].minY, "\(stacked)")
        let bars = fills(Chart { BarPlot(twoAtJan, x: .value("Month", \.month), y: .value("Units", \.units)).position(by: .value("Region", \.region)) })
        // One 320 pt band: the bar's share is 224, each half 112, each bar 78.4 with 33.6 between.
        #expect(bars.count == 2 && abs(bars[0].width - 78.4) < 0.01 && abs(bars[1].minX - bars[0].maxX - 33.6) < 0.01, "\(bars)")
    }
    /// Measured on macOS 27.0.1 (`charts/more-mark-forms`): a rectangle on a category and a
    /// range has square corners, where a bar between two values is rounded.
    @Test func rectanglesHaveSquareCorners() {
        func corner(_ chart: some View) -> Bool {
            let runtime = Runtime()
            runtime.textEngine = MetricsTextEngine()
            runtime.mount(chart.chartXAxis(.hidden).chartYAxis(.hidden).chartLegend(.hidden).frame(width: 320, height: 240))
            runtime.layout(in: CGSize(width: 320, height: 240))
            for command in runtime.render(scale: 2).commands {
                if case .fillPath(let path, _, _) = command {
                    let box = path.boundingRect
                    return path.contains(CGPoint(x: box.minX + 0.2, y: box.minY + 0.2))
                }
            }
            return false
        }
        #expect(corner(Chart { RectangleMark(x: .value("X", "a"), yStart: .value("Low", 1), yEnd: .value("High", 3)) }.chartYScale(domain: 0...4)))
        #expect(!corner(Chart { BarMark(x: .value("X", "a"), yStart: .value("Low", 1), yEnd: .value("High", 3)) }.chartYScale(domain: 0...4)))
    }
    /// Measured on macOS 27.0.1 (`charts/continuous-bars`, `charts/legend-wraps`): a bar on a
    /// continuous axis is 8 pt across whatever the gaps, and the palette is seven colours.
    @Test func barsOnAContinuousAxisAreEightPointsAcross() {
        let bars = fills(Chart { BarMark(x: .value("X", 0), y: .value("Y", 1)); BarMark(x: .value("X", 1), y: .value("Y", 2)); BarMark(x: .value("X", 3), y: .value("Y", 2)) })
        #expect(bars.count == 3 && bars.allSatisfy { abs($0.width - 8) < 0.01 }, "\(bars)")
        // Centred on the value: the first straddles the plot's leading edge.
        #expect(abs(bars[0].midX) < 0.01 && abs(bars[2].midX - 320) < 0.01, "\(bars)")
        #expect(_ChartModel.palette.count == 7)
    }

    /// `charts/continuous-sizes`: a value on a continuous axis has no span, so a ratio of it
    /// draws nothing and an inset leaves its width on each side.
    @Test func ratioAndInsetSizesOnAContinuousAxis() {
        func bars(_ width: MarkDimension) -> [CGRect] {
            fills(Chart { BarMark(x: .value("X", 1), y: .value("Y", 1), width: width); BarMark(x: .value("X", 2), y: .value("Y", 2), width: width) }
                .chartXScale(domain: 0...3).chartXAxis(.hidden).chartYAxis(.hidden))
        }
        #expect(bars(.ratio(0.5)).isEmpty && bars(.ratio(1)).isEmpty)
        #expect(bars(.inset(2)).map(\.width) == [4, 4] && bars(.inset(10)).map(\.width) == [20, 20])
        #expect(bars(.fixed(20)).map(\.width) == [20, 20])
    }

    /// `charts/legend-wraps`: beside the chart a legend's entries go on in a new column where
    /// the next does not fit in the height.
    @Test func aSideLegendWrapsIntoColumns() {
        let runtime = Runtime()
        runtime.textEngine = MetricsTextEngine()
        let flow = _LegendFlow(column: true) {
            ForEach(0..<9, id: \.self) { _ in Color.red.frame(width: 20, height: 10) }
        }
        runtime.mount(flow._probe("flow").frame(height: 90).fixedSize())
        runtime.layout(in: CGSize(width: 400, height: 300))
        // Rows of 16 with 8 between: four fit in 90. Three columns of 20 with 8 between.
        // 88 tall: four rows.
        #expect(runtime.probeFrames["flow"]?.size == CGSize(width: 76, height: 88), "\(String(describing: runtime.probeFrames["flow"]))")
    }
    /// `charts/stack-corners`: a bar alone at its place is still centred on zero by
    /// `center` and still reaches 100 by `normalized`.
    @Test func aBarAloneIsCentredOrNormalized() {
        let centred = fills(Chart {
            BarMark(x: .value("X", "a"), y: .value("Y", 3), stacking: .center)
            BarMark(x: .value("X", "b"), y: .value("Y", 1), stacking: .center)
        })
        // The domain is -1.5 to 1.5 (nice: -2 to 2): both bars are centred on the middle.
        #expect(centred.count == 2 && centred.allSatisfy { abs($0.midY - 120) < 0.01 } && centred[0].height > centred[1].height * 2.9, "\(centred)")
        let shares = fills(Chart {
            BarMark(x: .value("X", "a"), y: .value("Y", 3), stacking: .normalized)
            BarMark(x: .value("X", "b"), y: .value("Y", 1), stacking: .normalized)
        })
        #expect(shares.count == 2 && shares.allSatisfy { abs($0.height - 240) < 0.01 }, "\(shares)")
        let plain = fills(Chart {
            BarMark(x: .value("X", "a"), y: .value("Y", 3))
            BarMark(x: .value("X", "b"), y: .value("Y", 1))
        })
        #expect(plain.count == 2 && plain[0].height > plain[1].height * 2.9 && abs(plain[0].maxY - plain[1].maxY) < 0.01, "\(plain)")
    }

    /// `charts/number-mixes`, `charts/axis-value-forms`: marks a stride apart are written
    /// with the stride's own decimal places under 1 and with none from 1 up.
    @Test func aStridesLabelsHaveItsDecimalPlaces() {
        #expect([0.25, 0.5, 0.75].map { _formatNumber($0, stride: 0.25) } == ["0.25", "0.50", "0.75"])
        #expect([0.5, 1, 1.5].map { _formatNumber($0, stride: 0.5) } == ["0.5", "1.0", "1.5"])
        #expect([2.5, 5, 7.5, 10].map { _formatNumber($0, stride: 2.5) } == ["2", "5", "8", "10"])
        #expect(_formatNumber(0, stride: 0.25) == "0")
        // `charts/stride-decimals`: past two places the zeros at the end go.
        #expect([0.125, 0.25, 0.375].map { _formatNumber($0, stride: 0.125) } == ["0.125", "0.25", "0.375"])
        #expect([0.05, 0.1, 0.2].map { _formatNumber($0, stride: 0.05) } == ["0.05", "0.10", "0.20"])
        #expect([1.5, 3, 4.5].map { _formatNumber($0, stride: 1.5) } == ["2", "3", "4"])
    }

    /// `charts/dodge-more`: on a continuous axis a ratio span leaves the bars undodged, an
    /// inset span turns them round, and a fixed span holds bars of a fixed width.
    @Test func spansOnAContinuousAxis() {
        func bars(width: MarkDimension = .automatic, span: MarkDimension) -> [CGRect] {
            fills(Chart {
                ForEach(0..<3, id: \.self) { index in
                    BarMark(x: .value("X", Double(index)), y: .value("Y", 2), width: width).position(by: .value("Kind", "a"), span: span)
                    BarMark(x: .value("X", Double(index)), y: .value("Y", 1), width: width).position(by: .value("Kind", "b"), span: span)
                }
            })
        }
        let ratio = bars(span: .ratio(0.5))
        #expect(ratio.count == 6 && abs(ratio[2].midX - ratio[3].midX) < 0.01 && abs(ratio[2].width - ratio[3].width) < 0.01 && ratio[2].width > 4, "\(ratio)")
        let inset = bars(span: .inset(2))
        #expect(inset.count == 6 && abs(inset[2].midX - inset[3].midX - 2) < 0.01 && abs(inset[2].width - 1.4) < 0.01, "\(inset)")
        let fixed = bars(width: .fixed(4), span: .fixed(24))
        #expect(fixed.count == 6 && abs(fixed[3].midX - fixed[2].midX - 12) < 0.01 && fixed.allSatisfy { abs($0.width - 4) < 0.01 }, "\(fixed)")
    }

    /// `charts/legend-mixes`: rows break by the entries' own widths, then every column is as
    /// wide as its widest entry, and a row carried past the edge does not widen the legend.
    @Test func aWrappedLegendsColumnsAreAsWideAsTheirWidestEntry() {
        let runtime = Runtime()
        runtime.textEngine = MetricsTextEngine()
        let widths: [CGFloat] = [10, 30, 30, 20, 50]
        let flow = _LegendFlow {
            ForEach(0..<5, id: \.self) { index in Color.red.frame(width: widths[index], height: 10)._probe("e\(index)") }
        }
        runtime.mount(flow._probe("flow").frame(width: 100, alignment: .leading))
        runtime.layout(in: CGSize(width: 100, height: 300))
        // 10 + 8 + 30 + 8 + 30 = 86 fit, 20 more do not: rows of three and two. The first
        // column is 20 wide, the second 50: the third entry starts at 20 + 8 + 50 + 8.
        let x = (0..<5).map { runtime.probeFrames["e\($0)"]?.minX ?? -1 }
        #expect(x == [0, 28, 86, 0, 28], "\(x)")
        #expect(runtime.probeFrames["flow"]?.size == CGSize(width: 100, height: 40), "\(String(describing: runtime.probeFrames["flow"]))")
    }

    /// `charts/line-symbols`: a line's symbols by a value are the five with an inside, drawn
    /// as outlines inside their edge with the line cut out of them; points beside them keep
    /// the points' symbols, and a cross is filled.
    @Test func aLinesSymbolsAreOutlines() {
        #expect(_ChartModel.lineSymbolOrder == [.circle, .square, .triangle, .diamond, .pentagon])
        func drawn<C: ChartContent>(@ChartContentBuilder _ content: () -> C) -> [String] {
            let runtime = Runtime()
            runtime.textEngine = MetricsTextEngine()
            runtime.mount(Chart { content() }.chartXAxis(.hidden).chartYAxis(.hidden).chartLegend(.hidden))
            runtime.layout(in: CGSize(width: 160, height: 100))
            return runtime.render(scale: 1).commands.map(\.description)
        }
        let byValue = drawn {
            ForEach(0..<4, id: \.self) { index in
                LineMark(x: .value("X", index / 2), y: .value("Y", index), series: .value("S", "s\(index % 2)"))
                    .symbol(by: .value("S", "s\(index % 2)"))
            }
        }
        // Two lines, each clipped by its symbols' outlines; four outlines of 4 pt clipped to
        // their own paths; nothing filled.
        #expect(byValue.filter { $0.hasPrefix("strokePath(") && $0.contains("w=4") }.count == 4, "\(byValue)")
        #expect(byValue.filter { $0.hasPrefix("strokePath(") && $0.contains("w=2") }.count == 2, "\(byValue)")
        #expect(byValue.filter { $0.hasPrefix("fillPath(") }.isEmpty && byValue.filter { $0.hasPrefix("clipPath(") }.count == 6, "\(byValue)")
        let crosses = drawn {
            ForEach(0..<2, id: \.self) { index in
                LineMark(x: .value("X", index), y: .value("Y", index)).symbol(.cross)
            }
        }
        #expect(crosses.filter { $0.hasPrefix("fillPath(") }.count == 2 && crosses.filter { $0.hasPrefix("clipPath(") }.isEmpty, "\(crosses)")
    }

    /// `charts/label-collisions`: which x labels are drawn under each collision resolution.
    @Test func labelsThatCollideAreCutLeftOutOrDrawnOver() {
        func labels(_ resolution: AxisValueLabelCollisionResolution, engine: any TextEngine = MetricsTextEngine()) -> [String] {
            let runtime = Runtime()
            runtime.textEngine = engine
            runtime.mount(Chart {
                ForEach(0..<11, id: \.self) { index in LineMark(x: .value("X", Double(index) * 10000), y: .value("Y", Double(index % 4))) }
            }
            .chartXAxis { AxisMarks(values: Array(stride(from: 0.0, through: 100000, by: 10000))) { AxisValueLabel(collisionResolution: resolution) } }
            .chartYAxis(.hidden))
            runtime.layout(in: CGSize(width: 246, height: 62))
            return runtime.render(scale: 1).commands.map(\.description).filter { $0.contains("0") && ($0.contains(",000") || $0.contains("…")) }
        }
        let automatic = labels(.automatic, engine: SixPointTextEngine()), greedy = labels(.greedy), spaced = labels(.greedy(minimumSpacing: 24)), disabled = labels(.disabled)
        #expect(automatic.count == 9 && automatic.allSatisfy { $0.contains("…") }, "\(automatic)")
        #expect(labels(.truncate, engine: SixPointTextEngine()) == automatic)
        #expect(disabled.count == 9 && disabled.allSatisfy { !$0.contains("…") }, "\(disabled)")
        #expect(greedy.count == 5 && ["10,000", "30,000", "50,000", "70,000", "90,000"].allSatisfy { value in greedy.contains { $0.contains(value) } }, "\(greedy)")
        #expect(spaced.count == 3 && ["20,000", "50,000", "80,000"].allSatisfy { value in spaced.contains { $0.contains(value) } }, "\(spaced)")
    }

    /// Measured on macOS 27.0.1 (`charts/annotations`, `charts/annotation-domains`).
    @Test func annotationsWidenAnAutomaticDomainAndSitAgainstTheMarksFrame() {
        func tag(_ height: CGFloat) -> some View { Color.red.frame(width: 10, height: height) }
        // Left to itself, the annotation makes the axis longer until it fits: 20 pt and its
        // 4 pt of spacing above the tallest bar.
        let automatic = fills(Chart { BarMark(x: .value("Month", "Jan"), y: .value("Units", 6)).annotation { tag(20) } })
        #expect(automatic.contains { abs($0.minY - 24) < 0.01 && $0.width > 100 }, "\(automatic)")
        // A fixed domain stays, and the annotation is drawn past the plot.
        let fixed = fills(Chart { BarMark(x: .value("Month", "Jan"), y: .value("Units", 6)).annotation { tag(20) } }.chartYScale(domain: 0...6))
        #expect(fixed.contains { abs($0.minY) < 0.01 && $0.width > 100 }, "\(fixed)")
        // `fit` moves it back inside instead.
        let fitted = tags(Chart { BarMark(x: .value("Month", "Jan"), y: .value("Units", 6)).annotation(position: .top, overflowResolution: .init(x: .fit, y: .fit)) { tag(20) } }.chartYScale(domain: 0...6))
        #expect(fitted.contains { abs($0.width - 10) < 0.01 && abs($0.minY) < 0.01 && abs($0.height - 20) < 0.01 }, "\(fitted)")
        // An overlay aligned to an edge sits its spacing inside it; a rule's frame is its centre line.
        let overlay = tags(Chart { BarMark(x: .value("Month", "Jan"), y: .value("Units", 6)).annotation(position: .overlay, alignment: .top) { tag(6) } }.chartYScale(domain: 0...6))
        #expect(overlay.contains { abs($0.width - 10) < 0.01 && abs($0.minY - 4) < 0.01 }, "\(overlay)")
        let rule = tags(Chart { RuleMark(y: .value("Units", 3)).lineStyle(StrokeStyle(lineWidth: 6)).annotation(position: .top, spacing: 0) { tag(6) } }.chartYScale(domain: 0...6))
        #expect(rule.contains { abs($0.width - 10) < 0.01 && abs($0.maxY - 120) < 0.01 }, "\(rule)")
    }
}
#endif
