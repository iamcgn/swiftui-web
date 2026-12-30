// Chart symbols (charts/symbols): type-erased symbol shapes, basic symbols outlined inside their
// frame with `strokeBorder(lineWidth:)` or `strokeBorder(style:)` (erased and generic shapes too), and chart content erased with `AnyChartContent(erasing:)`.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless
import Charts

#if !os(WASI)
@Suite @MainActor struct ChartSymbolShapeTests {
    private func render(_ chart: some View) -> Runtime {
        let runtime = Runtime()
        runtime.textEngine = MetricsTextEngine()
        runtime.mount(chart.chartXAxis(.hidden).chartYAxis(.hidden).chartLegend(.hidden).frame(width: 320, height: 240))
        runtime.layout(in: CGSize(width: 320, height: 240))
        return runtime
    }

    private func fills(_ chart: some View) -> [CGRect] {
        render(chart).render(scale: 2).commands.compactMap { command in
            if case .fillPath(let path, _, _) = command { return path.boundingRect }
            return nil
        }
    }

    private func strokes(_ chart: some View) -> [(CGRect, CGFloat)] {
        render(chart).render(scale: 2).commands.compactMap { command in
            if case .strokePath(let path, let style, _) = command { return (path.boundingRect, style.lineWidth) }
            return nil
        }
    }

    private func dashes(_ chart: some View) -> [[CGFloat]] {
        render(chart).render(scale: 2).commands.compactMap { command in
            if case .strokePath(_, let style, _) = command { return style.dash }
            return nil
        }
    }

    private func outlined<S: ChartSymbolShape>(_ shape: S) -> some ChartSymbolShape { shape.strokeBorder(lineWidth: 3) }

    private func point() -> PointMark { PointMark(x: .value("Day", "Mon"), y: .value("Sales", 4)) }

    @Test func erasedSymbolShapesDrawAsWhatTheyWrap() throws {
        let square = try #require(fills(Chart { point().symbol(.square) }).first)
        let erased = try #require(fills(Chart { point().symbol(AnyChartSymbolShape(BasicChartSymbolShape.square)) }).first)
        #expect(erased == square)
        let shape = AnyChartSymbolShape(BasicChartSymbolShape.diamond)
        #expect(shape.perceptualUnitRect == BasicChartSymbolShape.diamond.perceptualUnitRect)
        let rect = CGRect(x: 0, y: 0, width: 10, height: 10)
        #expect(shape.path(in: rect).boundingRect == BasicChartSymbolShape.diamond.path(in: rect).boundingRect)
        // Wrapping an erased shape again keeps the shape underneath.
        #expect(AnyChartSymbolShape(shape)._symbol == BasicChartSymbolShape.diamond._symbol)
    }

    @Test func strokedSymbolsOutlineInsideTheirFrame() throws {
        let filled = try #require(fills(Chart { point().symbol(.circle) }).first)
        func atSymbol(_ r: CGRect) -> Bool { abs(r.midX - filled.midX) < 0.01 && abs(r.midY - filled.midY) < 0.01 }
        let stroked = Chart { point().symbol(BasicChartSymbolShape.circle.strokeBorder(lineWidth: 2)) }
        let (outline, width) = try #require(strokes(stroked).first { atSymbol($0.0) })
        #expect(width == 2)
        // Half the line inside the outline's path keeps the whole line within the filled symbol.
        #expect(abs(outline.minX - (filled.minX + 1)) < 0.01 && abs(outline.width - (filled.width - 2)) < 0.01)
        #expect(!fills(stroked).contains { atSymbol($0) })
        let erased = strokes(Chart { point().symbol(AnyChartSymbolShape(BasicChartSymbolShape.square.strokeBorder())) })
        #expect(erased.contains { atSymbol($0.0) && $0.1 == 1 })
    }

    @Test func erasedAndGenericSymbolsOutlineToo() throws {
        // strokeBorder works on an erased shape and in generic code, by width or by style (#949).
        let filled = try #require(fills(Chart { point().symbol(.circle) }).first)
        func atSymbol(_ r: CGRect) -> Bool { abs(r.midX - filled.midX) < 0.01 && abs(r.midY - filled.midY) < 0.01 }
        let erased = AnyChartSymbolShape(BasicChartSymbolShape.circle)
        let fromErased = strokes(Chart { point().symbol(erased.strokeBorder(lineWidth: 2)) })
        #expect(fromErased.contains { atSymbol($0.0) && $0.1 == 2 })
        let generic = strokes(Chart { point().symbol(outlined(BasicChartSymbolShape.square)) })
        #expect(generic.contains { atSymbol($0.0) && $0.1 == 3 })
        let styled = Chart { point().symbol(erased.strokeBorder(style: StrokeStyle(lineWidth: 2, dash: [2, 1]))) }
        #expect(strokes(styled).contains { atSymbol($0.0) && $0.1 == 2 })
        #expect(dashes(styled).contains([2, 1]))
        #expect(!fills(styled).contains { atSymbol($0) })
    }

    @Test func erasingInitWrapsContent() {
        var plain: [_MarkRecord] = []
        var erased: [_MarkRecord] = []
        point()._collect(into: &plain)
        AnyChartContent(erasing: point())._collect(into: &erased)
        #expect(erased.count == 1 && erased.first?.x == plain.first?.x && erased.first?.y == plain.first?.y)
    }

    @Test func basicSymbolsHaveSwiftChartsOutlines() {
        // `BasicChartSymbolShape.path(in:)` asked of Swift Charts for an 8 pt box (macOS 27.0.1).
        func bounds(_ shape: BasicChartSymbolShape, _ rect: CGRect = CGRect(x: 0, y: 0, width: 8, height: 8)) -> CGRect { shape.path(in: rect).boundingRect }
        func close(_ a: CGRect, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> Bool {
            abs(a.minX - x) < 0.01 && abs(a.minY - y) < 0.01 && abs(a.width - w) < 0.01 && abs(a.height - h) < 0.01
        }
        #expect(close(bounds(.square), 0.341, 0.341, 7.317, 7.317))
        #expect(close(bounds(.triangle), -0.366, 0.087, 8.731, 7.825))
        #expect(close(bounds(.diamond), -0.398, -0.398, 8.797, 8.797))
        #expect(close(bounds(.pentagon), -0.340, -0.177, 8.681, 8.353))
        #expect(close(bounds(.plus), -0.552, -0.552, 9.104, 9.104))
        #expect(close(bounds(.cross), 0.056, 0.056, 7.889, 7.889))
        #expect(close(bounds(.asterisk), -0.366, -0.664, 8.732, 9.328))
        // A longer rectangle: the centred square.
        #expect(close(bounds(.triangle, CGRect(x: 10, y: 20, width: 8, height: 16)), 9.634, 24.087, 8.731, 7.825))
        #expect(close(bounds(.circle, CGRect(x: 10, y: 20, width: 8, height: 16)), 10, 24, 8, 8))
    }
}
#endif
