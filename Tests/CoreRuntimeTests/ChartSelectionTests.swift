// Chart selection: `chartXSelection(value:)` sets the x value under a press in the plot area as
// it drags and clears it when the press lifts; the range form spans the press's start and
// current place; `chartYSelection` reads the y value; `chartGesture` runs the app's gesture with
// the chart's proxy in place of the selection's press.
import Foundation
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless
import Charts

#if !os(WASI)
private final class Picked: @unchecked Sendable {
    var x: String?
    var range: ClosedRange<Double>?
    var y: Double?
    var gestureValue: String?
    var scrolledTo: Double = 0
    var angleValue: Double?
    var halfTurn: Double?
}

private struct Sale: Identifiable {
    let id: String
    let amount: Double
}

private let sales = [Sale(id: "A", amount: 3), Sale(id: "B", amount: 6), Sale(id: "C", amount: 9)]

private struct SelectingChart: View {
    let picked: Picked
    var body: some View {
        Chart(sales) { sale in
            BarMark(x: .value("Name", sale.id), y: .value("Amount", sale.amount))
        }
        .chartXSelection(value: Binding(get: { picked.x }, set: { picked.x = $0 }))
        .chartYSelection(value: Binding(get: { picked.y }, set: { picked.y = $0 }))
        .frame(width: 240, height: 160)
        ._probe("chart")
    }
}

private struct RangeChart: View {
    let picked: Picked
    var body: some View {
        Chart {
            LineMark(x: .value("Day", 0.0), y: .value("Steps", 1.0))
            LineMark(x: .value("Day", 10.0), y: .value("Steps", 5.0))
        }
        .chartXSelection(range: Binding(get: { picked.range }, set: { picked.range = $0 }))
        .frame(width: 240, height: 160)
        ._probe("chart")
    }
}

private struct GestureChart: View {
    let picked: Picked
    var body: some View {
        Chart(sales) { sale in
            BarMark(x: .value("Name", sale.id), y: .value("Amount", sale.amount))
        }
        .chartGesture { proxy in
            SpatialTapGesture().onEnded { tap in picked.gestureValue = proxy.value(atX: tap.location.x, as: String.self) }
        }
        .frame(width: 240, height: 160)
        ._probe("chart")
    }
}

private struct ScrollingChart: View {
    let picked: Picked
    var body: some View {
        Chart {
            ForEach(0...30, id: \.self) { day in
                LineMark(x: .value("Day", Double(day)), y: .value("Steps", Double(day % 7)))
            }
        }
        .chartScrollableAxes(.horizontal)
        .chartXVisibleDomain(length: 10)
        .chartScrollPosition(x: Binding(get: { picked.scrolledTo }, set: { picked.scrolledTo = $0 }))
        .frame(width: 240, height: 160)
        ._probe("chart")
    }
}

private struct PieChart: View {
    let picked: Picked
    var body: some View {
        Chart {
            SectorMark(angle: .value("Count", 1.0))
            SectorMark(angle: .value("Count", 1.0))
            SectorMark(angle: .value("Count", 2.0))
        }
        .chartAngleSelection(value: Binding(get: { picked.angleValue }, set: { picked.angleValue = $0 }))
        .chartOverlay { proxy in
            Color.clear.onAppear { picked.halfTurn = proxy.angle(forValue: 2.0)?.degrees }
        }
        .frame(width: 200, height: 200)
        ._probe("chart")
    }
}

/// A chart whose own gesture selects through the proxy.
private struct ProxySelectingChart: View {
    let picked: Picked
    var body: some View {
        Chart(sales) { sale in
            BarMark(x: .value("Name", sale.id), y: .value("Amount", sale.amount))
        }
        .chartXSelection(value: Binding(get: { picked.x }, set: { picked.x = $0 }))
        .chartGesture { proxy in
            SpatialTapGesture().onEnded { tap in proxy.selectXValue(at: tap.location.x) }
        }
        .frame(width: 240, height: 160)
        ._probe("chart")
    }
}

@Suite @MainActor struct ChartSelectionTests {
    @Test func aPressSelectsTheValueUnderItUntilItLifts() throws {
        let picked = Picked()
        let runtime = Runtime()
        runtime.mount(SelectingChart(picked: picked))
        runtime.layout(in: CGSize(width: 300, height: 200))
        let chart = try #require(runtime.probeFrames["chart"])
        runtime.pointerDown(at: CGPoint(x: chart.minX + 4, y: chart.midY))
        runtime.pointerMoved(to: CGPoint(x: chart.minX + 6, y: chart.midY))
        #expect(picked.x == "A")
        #expect(picked.y != nil)
        runtime.pointerMoved(to: CGPoint(x: chart.minX + 110, y: chart.midY))
        #expect(picked.x == "B")
        runtime.pointerUp(at: CGPoint(x: chart.minX + 110, y: chart.midY))
        #expect(picked.x == nil && picked.y == nil)
    }

    @Test func aRangeSpansThePress() throws {
        let picked = Picked()
        let runtime = Runtime()
        runtime.mount(RangeChart(picked: picked))
        runtime.layout(in: CGSize(width: 300, height: 200))
        let chart = try #require(runtime.probeFrames["chart"])
        runtime.pointerDown(at: CGPoint(x: chart.minX + 150, y: chart.midY))
        runtime.pointerMoved(to: CGPoint(x: chart.minX + 30, y: chart.midY))
        let range = try #require(picked.range)
        #expect(range.lowerBound < range.upperBound)
        runtime.pointerUp(at: CGPoint(x: chart.minX + 30, y: chart.midY))
        #expect(picked.range == nil)
    }

    /// A drag in a scrollable chart moves its window along the domain, and the scroll position
    /// binding follows; the window stays inside the domain.
    @Test func aDragScrollsTheVisibleDomain() throws {
        let picked = Picked()
        let runtime = Runtime()
        runtime.mount(ScrollingChart(picked: picked))
        runtime.layout(in: CGSize(width: 300, height: 200))
        let chart = try #require(runtime.probeFrames["chart"])
        let start = CGPoint(x: chart.minX + 150, y: chart.midY)
        runtime.pointerDown(at: start)
        runtime.pointerMoved(to: CGPoint(x: start.x - 20, y: start.y))
        runtime.pointerMoved(to: CGPoint(x: start.x - 60, y: start.y))
        runtime.pointerUp(at: CGPoint(x: start.x - 60, y: start.y))
        // Dragging left shows later days: some days past the start, less than a window.
        #expect(picked.scrolledTo > 0.5 && picked.scrolledTo < 10)
        let first = picked.scrolledTo
        // A long drag right stops at the domain's start.
        runtime.pointerDown(at: CGPoint(x: chart.minX + 20, y: chart.midY))
        runtime.pointerMoved(to: CGPoint(x: chart.minX + 30, y: chart.midY))
        runtime.pointerMoved(to: CGPoint(x: chart.minX + 220, y: chart.midY))
        runtime.pointerUp(at: CGPoint(x: chart.minX + 220, y: chart.midY))
        #expect(first > 0 && picked.scrolledTo == 0)
    }

    /// A press on a pie selects the running total at its angle, clockwise from the top; the
    /// proxy maps values to angles the same way.
    @Test func aPressOnAPieSelectsTheRunningTotalAtItsAngle() throws {
        let picked = Picked()
        let runtime = Runtime()
        runtime.mount(PieChart(picked: picked))
        runtime.layout(in: CGSize(width: 300, height: 300))
        let chart = try #require(runtime.probeFrames["chart"])
        // Straight to the right of the centre: a quarter turn, a quarter of the total of 4.
        runtime.pointerDown(at: CGPoint(x: chart.midX + 60, y: chart.midY))
        runtime.pointerMoved(to: CGPoint(x: chart.midX + 61, y: chart.midY))
        #expect(abs((picked.angleValue ?? -1) - 1) < 0.05)
        // Straight below: half a turn.
        runtime.pointerMoved(to: CGPoint(x: chart.midX, y: chart.midY + 60))
        #expect(abs((picked.angleValue ?? -1) - 2) < 0.05)
        runtime.pointerUp(at: CGPoint(x: chart.midX, y: chart.midY + 60))
        #expect(picked.angleValue == nil)
        #expect(abs((picked.halfTurn ?? 0) - 180) < 0.001)
    }

    @Test func anAppsGestureSelectsThroughTheProxy() throws {
        let picked = Picked()
        let runtime = Runtime()
        runtime.mount(ProxySelectingChart(picked: picked))
        runtime.layout(in: CGSize(width: 300, height: 200))
        let chart = try #require(runtime.probeFrames["chart"])
        runtime.pointerDown(at: CGPoint(x: chart.minX + 4, y: chart.midY))
        runtime.pointerUp(at: CGPoint(x: chart.minX + 4, y: chart.midY))
        #expect(picked.x == "A")
    }

    @Test func anAppsGestureRunsWithTheProxy() throws {
        let picked = Picked()
        let runtime = Runtime()
        runtime.mount(GestureChart(picked: picked))
        runtime.layout(in: CGSize(width: 300, height: 200))
        let chart = try #require(runtime.probeFrames["chart"])
        runtime.pointerDown(at: CGPoint(x: chart.minX + 4, y: chart.midY))
        runtime.pointerUp(at: CGPoint(x: chart.minX + 4, y: chart.midY))
        #expect(picked.gestureValue == "A")
    }
}
#endif
