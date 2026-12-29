// A window's root view that carries a geometry effect is hit where it paints, as the same view
// one level down always was: the runtime's hit tests start at the root's children, and take the
// point through each one's offset and transform (`ViewNode.hitTestPoint(fromParent:)`).
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct RootEffectHitTests {
    final class Counter: @unchecked Sendable { var taps = 0 }

    /// A 60 × 20 target at the middle of a 300 × 200 window: x 120...180, y 90...110.
    private func target(_ counter: Counter) -> some View {
        Color.red.frame(width: 60, height: 20).contentShape(Rectangle()).onTapGesture { counter.taps += 1 }
    }

    /// Mounts `view` as the window's root and reports which of `points` reach the tap.
    private func hits<V: View>(_ view: V, counter: Counter, _ points: [CGPoint]) -> [Bool] {
        let runtime = Runtime()
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 300, height: 200))
        return points.map { point in
            let before = counter.taps
            runtime.pointerDown(at: point); runtime.pointerUp(at: point)
            return counter.taps > before
        }
    }

    @Test func aPlainRootIsHitInItsFrame() {
        let counter = Counter()
        #expect(hits(target(counter), counter: counter, [CGPoint(x: 150, y: 100), CGPoint(x: 200, y: 100), CGPoint(x: 150, y: 125)]) == [true, false, false])
    }

    @Test func aScaledRootIsHitWhereItPaints() {
        // Twice the size about its centre: x 90...210, y 80...120.
        let counter = Counter()
        let points = [CGPoint(x: 150, y: 100), CGPoint(x: 200, y: 100), CGPoint(x: 150, y: 115), CGPoint(x: 220, y: 100), CGPoint(x: 150, y: 125)]
        #expect(hits(target(counter).scaleEffect(2), counter: counter, points) == [true, true, true, false, false])
        // The same one level down, as before.
        let nested = Counter()
        #expect(hits(VStack { target(nested).scaleEffect(2) }, counter: nested, points) == [true, true, true, false, false])
    }

    @Test func aTurnedRootIsHitWhereItPaints() {
        // A quarter turn about its centre: x 140...160, y 70...130.
        let counter = Counter()
        let points = [CGPoint(x: 150, y: 100), CGPoint(x: 175, y: 100), CGPoint(x: 150, y: 125)]
        #expect(hits(target(counter).rotationEffect(.degrees(90)), counter: counter, points) == [true, false, true])
        // Half the size from its top leading corner: x 120...150, y 90...100.
        let shrunk = Counter()
        #expect(hits(target(shrunk).scaleEffect(0.5, anchor: .topLeading), counter: shrunk, [CGPoint(x: 130, y: 95), CGPoint(x: 170, y: 105)]) == [true, false])
        // An affine transform, from the view's origin.
        let moved = Counter()
        #expect(hits(target(moved).transformEffect(CGAffineTransform(translationX: 0, y: 60)), counter: moved, [CGPoint(x: 150, y: 100), CGPoint(x: 150, y: 160)]) == [false, true])
    }

    @Test func anOffsetRootStillFollowsItsOffset() {
        let counter = Counter()
        #expect(hits(target(counter).offset(x: 80), counter: counter, [CGPoint(x: 150, y: 100), CGPoint(x: 230, y: 100)]) == [false, true])
    }

    @Test func dragSourcesAndContextMenusFollowARootsEffect() {
        let runtime = Runtime()
        runtime.mount(Color.red.frame(width: 60, height: 20).draggable("word").scaleEffect(2))
        runtime.layout(in: CGSize(width: 300, height: 200))
        #expect(runtime.dragSource(at: CGPoint(x: 200, y: 100)) != nil)
        #expect(runtime.dragSource(at: CGPoint(x: 220, y: 100)) == nil)
    }

    @Test func thePointConversionIsTheNodeHitTests() {
        let runtime = Runtime()
        runtime.mount(Color.red.frame(width: 60, height: 20).scaleEffect(2))
        runtime.layout(in: CGSize(width: 300, height: 200))
        let node = runtime.root.layoutChildren[0]
        // The scaled view's right edge, 210, is its own 60 (wherever its frame starts).
        let local = node.hitTestPoint(fromParent: CGPoint(x: 210, y: 100))
        let centre = node.hitTestPoint(fromParent: CGPoint(x: 150, y: 100))
        guard let local, let centre else {
            Issue.record("a scaled view has an inverse")
            return
        }
        #expect(abs(local.x - centre.x - 30) < 1e-9 && abs(local.y - centre.y) < 1e-9)
    }

    /// #1171: a wheel finds a scaled scroll view where it paints, as a press does.
    @Test func aWheelScrollsAScaledScrollViewWhereItPaints() {
        func moved(_ point: CGPoint, nested: Bool) -> CGFloat {
            let rows = ScrollView {
                VStack(spacing: 0) {
                    ForEach(0..<20, id: \.self) { index in Color.blue.frame(width: 60, height: 20)._probe("row\(index)") }
                }
            }
            .frame(width: 60, height: 20)
            .scaleEffect(2)
            let runtime = Runtime()
            if nested { runtime.mount(VStack { rows }) } else { runtime.mount(rows) }
            runtime.layout(in: CGSize(width: 300, height: 200))
            let before = runtime.probeFrames["row0"]?.minY ?? 0
            runtime.scrollWheel(by: CGSize(width: 0, height: 10), at: point)
            runtime.layout(in: CGSize(width: 300, height: 200))
            return before - (runtime.probeFrames["row0"]?.minY ?? 0)
        }
        for nested in [false, true] {
            // The centre and a point the scale reaches (x 90...210) both scroll; one past it does not.
            #expect(moved(CGPoint(x: 150, y: 100), nested: nested) == 10)
            #expect(moved(CGPoint(x: 200, y: 100), nested: nested) == 10, "nested: \(nested)")
            #expect(moved(CGPoint(x: 230, y: 100), nested: nested) == 0)
        }
    }
}
#endif
