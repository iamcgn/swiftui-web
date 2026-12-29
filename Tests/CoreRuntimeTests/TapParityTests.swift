// Taps that move like a swipe, far-apart double taps, an exclusive double tap's fallback, and
// gesture points on transformed views (#1004 to #1007).
import Testing
import SwiftUI

@MainActor private final class Log { var events: [String] = [] }

@Observable private final class Taps { var count = 1 }

private struct CountedTarget: View {
    let taps: Taps
    let log: Log
    var body: some View {
        Color.red.frame(width: 300, height: 40).onTapGesture(count: taps.count) { log.events.append("tap") }
    }
}

@Suite @MainActor struct TapParityTests {
    /// The view centred in a 400 × 100 window.
    private func runtime<V: View>(_ view: V) -> Runtime {
        let runtime = Runtime()
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 400, height: 100))
        return runtime
    }

    private func tap(_ runtime: Runtime, at point: CGPoint, time: Double) {
        runtime.pointerDown(at: point, time: time)
        runtime.pointerUp(at: point, time: time + 0.02)
    }

    // A 300 × 40 target: x 50…350, y 30…70.

    @Test func aSwipeReleasedInsideIsNoTap() {
        let log = Log()
        let plain = runtime(Color.red.frame(width: 300, height: 40).onTapGesture { log.events.append("plain") })
        let recognizer = runtime(Color.red.frame(width: 300, height: 40).gesture(TapGesture().onEnded { log.events.append("gesture") }))
        for r in [plain, recognizer] {
            // Across the target and released inside it.
            r.pointerDown(at: CGPoint(x: 60, y: 50), time: 0)
            r.pointerMoved(to: CGPoint(x: 200, y: 50), time: 0.05)
            r.pointerUp(at: CGPoint(x: 200, y: 50), time: 0.1)
            // Away and back to where it started.
            r.pointerDown(at: CGPoint(x: 60, y: 50), time: 1)
            r.pointerMoved(to: CGPoint(x: 200, y: 50), time: 1.05)
            r.pointerMoved(to: CGPoint(x: 60, y: 50), time: 1.1)
            r.pointerUp(at: CGPoint(x: 60, y: 50), time: 1.15)
        }
        #expect(log.events.isEmpty)
        // A tap that wobbles a few points still counts.
        for r in [plain, recognizer] {
            r.pointerDown(at: CGPoint(x: 60, y: 50), time: 2)
            r.pointerMoved(to: CGPoint(x: 64, y: 52), time: 2.05)
            r.pointerUp(at: CGPoint(x: 63, y: 51), time: 2.1)
        }
        #expect(log.events == ["plain", "gesture"])
    }

    @Test func aSecondTapFarFromTheFirstIsNoDoubleTap() {
        let log = Log()
        let modifier = runtime(Color.red.frame(width: 300, height: 40).onTapGesture(count: 2) { log.events.append("modifier") })
        let gesture = runtime(Color.red.frame(width: 300, height: 40).gesture(TapGesture(count: 2).onEnded { log.events.append("gesture") }))
        let spatial = runtime(Color.red.frame(width: 300, height: 40).gesture(SpatialTapGesture(count: 2).onEnded { _ in log.events.append("spatial") }))
        for r in [modifier, gesture, spatial] {
            tap(r, at: CGPoint(x: 60, y: 50), time: 0)
            tap(r, at: CGPoint(x: 200, y: 50), time: 0.05)
        }
        #expect(log.events.isEmpty)
        // The far tap starts a sequence of its own: one more beside it finishes it.
        for r in [modifier, gesture, spatial] { tap(r, at: CGPoint(x: 203, y: 52), time: 0.1) }
        #expect(log.events == ["modifier", "gesture", "spatial"])
    }

    /// #1429: the tap count the modifier has now decides, not the one it had at the first tap.
    @Test func aChangedTapCountTakesEffect() {
        let taps = Taps(), log = Log()
        let r = runtime(CountedTarget(taps: taps, log: log))
        let p = CGPoint(x: 200, y: 50)
        tap(r, at: p, time: 0)
        #expect(log.events == ["tap"])
        taps.count = 2
        r.layout(in: CGSize(width: 400, height: 100))
        log.events = []
        tap(r, at: p, time: 1)
        #expect(log.events.isEmpty)
        tap(r, at: p, time: 1.15)
        #expect(log.events == ["tap"])
        taps.count = 1
        r.layout(in: CGSize(width: 400, height: 100))
        tap(r, at: p, time: 2)
        #expect(log.events == ["tap", "tap"])
    }

    @Test func anExclusiveDoubleTapWaitsBeforeItsSingleTap() {
        let log = Log()
        let r = runtime(Color.red.frame(width: 300, height: 40).gesture(
            TapGesture(count: 2).exclusively(before: TapGesture()).onEnded { value in
                switch value {
                case .first: log.events.append("double")
                case .second: log.events.append("single")
                }
            }))
        let p = CGPoint(x: 200, y: 50)
        // A double tap is only a double tap.
        tap(r, at: p, time: 0)
        #expect(log.events.isEmpty)
        tap(r, at: p, time: 0.15)
        #expect(log.events == ["double"])
        r.advanceAnimations(elapsed: 1)
        #expect(log.events == ["double"])
        // A single tap waits for the double tap to fail, then reports.
        tap(r, at: p, time: 5)
        #expect(log.events == ["double"])
        r.advanceAnimations(elapsed: 0.2)
        #expect(log.events == ["double"])
        r.advanceAnimations(elapsed: 0.3)
        #expect(log.events == ["double", "single"])
    }

    // A 90 × 20 view centred in the window (x 155…245, y 40…60), scaled 2× about its centre.

    @Test func aGestureOnAScaledViewReadsItsOwnPoints() {
        let log = Log()
        let r = runtime(Color.red.frame(width: 90, height: 20)
            .onTapGesture { point in log.events.append("tap \(Int(point.x)),\(Int(point.y))") }
            .scaleEffect(2))
        // Local (15, 5) is drawn at (200 - 60, 50 - 10).
        tap(r, at: CGPoint(x: 140, y: 40), time: 0)
        #expect(log.events == ["tap 15,5"])

        let drag = Log()
        let d = runtime(Color.red.frame(width: 90, height: 20)
            .gesture(DragGesture(minimumDistance: 0).onEnded { drag.events.append("drag \(Int($0.translation.width))") })
            .scaleEffect(2))
        d.pointerDown(at: CGPoint(x: 200, y: 50), time: 0)
        d.pointerMoved(to: CGPoint(x: 210, y: 50), time: 0.05)
        d.pointerUp(at: CGPoint(x: 220, y: 50), time: 0.1)
        // 20 points on the screen are 10 of the view's own.
        #expect(drag.events == ["drag 10"])
    }

    @Test func aGestureOnATurnedViewReadsItsOwnPoints() {
        let log = Log()
        let r = runtime(Color.red.frame(width: 90, height: 20)
            .onTapGesture { point in log.events.append("tap \(Int(point.x.rounded())),\(Int(point.y.rounded()))") }
            .rotationEffect(.degrees(90)))
        // Turned a quarter about its centre (200, 50): local (45, 5) is drawn 5 points right of
        // the centre, local (35, 10) 10 points above it.
        tap(r, at: CGPoint(x: 205, y: 50), time: 0)
        tap(r, at: CGPoint(x: 200, y: 40), time: 1)
        #expect(log.events == ["tap 45,5", "tap 35,10"])
    }
}
