// `GeometryProxy.frame(in:)` through geometry effects (`position/geometry-forms`,
// Docs/elements/Position.md).
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct GeometryFrameTests {
    private func frames<V: View>(_ view: V) -> [String: CGRect] {
        let runtime = Runtime()
        runtime.mount(view.frame(width: 200, height: 300, alignment: .topLeading))
        runtime.layout(in: CGSize(width: 200, height: 300))
        return runtime.probeFrames
    }

    /// A frame read in a space outside a geometry effect is the box of where the view is
    /// drawn; in a space inside the effect it is the plain one (measured, `position/geometry-forms`).
    @Test func framesReadThroughGeometryEffects() {
        final class Readings { var frames: [String: CGRect] = [:] }
        let readings = Readings()
        func reader(_ id: String, in space: String) -> some View {
            GeometryReader { proxy -> Color in
                readings.frames[id] = proxy.frame(in: .named(space))
                return Color.clear
            }
            .frame(width: 30, height: 30)
        }
        _ = frames(VStack(spacing: 0) {
            reader("moved", in: "a").offset(x: 20, y: 10).frame(width: 80, height: 70, alignment: .topLeading).coordinateSpace(name: "a")
            reader("scaled", in: "b").padding(10).scaleEffect(1.5, anchor: .topLeading).frame(width: 80, height: 70, alignment: .topLeading).coordinateSpace(name: "b")
            reader("turned", in: "c").padding(.leading, 20).rotationEffect(.degrees(90)).frame(width: 80, height: 70, alignment: .topLeading).coordinateSpace(name: "c")
            reader("inside", in: "d").padding(.leading, 10).coordinateSpace(name: "d").scaleEffect(1.5)
        })
        let read = readings.frames
        func close(_ a: CGRect?, _ b: CGRect) -> Bool {
            guard let a else { return false }
            return abs(a.minX - b.minX) < 1e-6 && abs(a.minY - b.minY) < 1e-6 && abs(a.width - b.width) < 1e-6 && abs(a.height - b.height) < 1e-6
        }
        #expect(close(read["moved"], CGRect(x: 20, y: 10, width: 30, height: 30)), "\(read)")
        #expect(close(read["scaled"], CGRect(x: 15, y: 15, width: 45, height: 45)), "\(read)")
        #expect(close(read["turned"], CGRect(x: 10, y: 10, width: 30, height: 30)), "\(read)")
        #expect(close(read["inside"], CGRect(x: 10, y: 0, width: 30, height: 30)), "\(read)")
    }

    /// An anchor carries its view's geometry through the effects above the view, and a reader
    /// under an effect reads it in its own coordinates (measured, `position/anchor-forms`).
    @Test func anchorsReadThroughGeometryEffects() {
        let bounds = Anchor<CGRect>.Source.bounds
        let scaled = CGAffineTransform(scaleX: 1.5, y: 1.5).concatenating(CGAffineTransform(translationX: 10, y: 20))
        let anchor = bounds.make(CGSize(width: 30, height: 20), scaled)
        #expect(anchor.rootValue == CGRect(x: 10, y: 20, width: 45, height: 30))
        // A quarter turn: the box around the turned rectangle.
        let turned = bounds.make(CGSize(width: 30, height: 20), CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: 20, ty: 0)).rootValue
        #expect(abs(turned.width - 20) < 1e-9 && abs(turned.height - 30) < 1e-9)
        // Read by a reader scaled by 2 at the root's origin.
        #expect(anchor.value(in: CGAffineTransform(scaleX: 2, y: 2)) == CGRect(x: 5, y: 10, width: 22.5, height: 15))
        let point = Anchor<CGPoint>.Source.bottomTrailing.make(CGSize(width: 30, height: 20), scaled)
        #expect(point.rootValue == CGPoint(x: 55, y: 50))
    }

    /// A turn the anchor and the reader share cancels: the rectangle keeps its orientation until
    /// it's read, and isn't turned back from the box around it (#1323).
    @Test func aSharedTurnCancelsForRectangleAnchors() {
        let turn = CGAffineTransform(rotationAngle: .pi / 4)
        let bounds = Anchor<CGRect>.Source.bounds.make(CGSize(width: 30, height: 20), turn)
        // The root value is still the box around the turned rectangle.
        #expect(abs(bounds.rootValue.width - 25 * 2.squareRoot()) < 1e-9)
        let read = bounds.value(in: turn)
        #expect(abs(read.minX) < 1e-9 && abs(read.minY) < 1e-9, "\(read)")
        #expect(abs(read.width - 30) < 1e-9 && abs(read.height - 20) < 1e-9, "\(read)")
        let rect = Anchor<CGRect>.Source.rect(CGRect(x: 5, y: 4, width: 10, height: 6)).make(CGSize(width: 30, height: 20), turn).value(in: turn)
        #expect(abs(rect.minX - 5) < 1e-9 && abs(rect.minY - 4) < 1e-9 && abs(rect.width - 10) < 1e-9 && abs(rect.height - 6) < 1e-9, "\(rect)")
        // Shared turn and translation, the reader offset by 7 from the anchor: only the offset is left.
        let source = turn.concatenating(CGAffineTransform(translationX: 40, y: 15))
        let reader = CGAffineTransform(translationX: 7, y: 0).concatenating(source)
        let offset = Anchor<CGRect>.Source.bounds.make(CGSize(width: 30, height: 20), source).value(in: reader)
        #expect(abs(offset.minX + 7) < 1e-9 && abs(offset.minY) < 1e-9 && abs(offset.width - 30) < 1e-9 && abs(offset.height - 20) < 1e-9, "\(offset)")
        // An optional anchor keeps the same reading.
        let optional = Anchor<CGRect?>.Source(Anchor<CGRect>.Source.bounds).make(CGSize(width: 30, height: 20), turn).value(in: turn)
        #expect(optional.map { abs($0.width - 30) < 1e-9 && abs($0.height - 20) < 1e-9 } == true, "\(String(describing: optional))")
    }

    /// Two sheared rectangles can share a bounding box and still read as different rectangles,
    /// so they don't compare equal or hash as one (#1373).
    @Test func rectangleAnchorsWithOneBoxButDifferentCornersDiffer() {
        let aTransform = CGAffineTransform(a: 1, b: 0, c: 1, d: 1, tx: 0, ty: 0)
        let bTransform = CGAffineTransform(a: 1, b: 0, c: -1, d: 1, tx: 20, ty: 0)
        let size = CGSize(width: 30, height: 20)
        let a = Anchor<CGRect>.Source.bounds.make(size, aTransform)
        let b = Anchor<CGRect>.Source.bounds.make(size, bTransform)
        #expect(a.rootValue == b.rootValue, "\(a.rootValue) \(b.rootValue)")
        #expect(a.value(in: aTransform) != b.value(in: aTransform))
        #expect(a != b)
        #expect(Set([a, b]).count == 2)
        #expect(a == Anchor<CGRect>.Source.bounds.make(size, aTransform))
        let optionalA = Anchor<CGRect?>.Source(Anchor<CGRect>.Source.bounds).make(size, aTransform)
        let optionalB = Anchor<CGRect?>.Source(Anchor<CGRect>.Source.bounds).make(size, bTransform)
        #expect(optionalA != optionalB)
        // A rectangle that's only moved is still told by its box alone.
        let moved = Anchor<CGRect>.Source.bounds.make(size, CGAffineTransform(translationX: 5, y: 7))
        #expect(moved == Anchor<CGRect>(rootRect: CGRect(x: 5, y: 7, width: 30, height: 20)))
    }

    /// A named space's bounds in a reader's coordinates go back through the reader's effects;
    /// a turned reader reads none (measured, `position/bounds-of`).
    @Test func boundsOfASpaceReadThroughTheReadersEffects() {
        final class Readings { var bounds: [String: CGRect?] = [:] }
        let readings = Readings()
        func reader(_ id: String) -> some View {
            GeometryReader { proxy -> Color in
                readings.bounds[id] = proxy.bounds(of: .named(id))
                return Color.clear
            }
            .frame(width: 30, height: 20)
        }
        _ = frames(VStack(spacing: 0) {
            reader("moved").offset(x: 12, y: -8).frame(width: 80, height: 70).coordinateSpace(.named("moved"))
            reader("scaled").scaleEffect(1.5).frame(width: 80, height: 70).coordinateSpace(.named("scaled"))
            reader("turned").rotationEffect(.degrees(90)).frame(width: 80, height: 70).coordinateSpace(.named("turned"))
        })
        func close(_ a: CGRect??, _ b: CGRect) -> Bool {
            guard let a = a ?? nil else { return false }
            return abs(a.minX - b.minX) < 1e-6 && abs(a.minY - b.minY) < 1e-6 && abs(a.width - b.width) < 1e-6 && abs(a.height - b.height) < 1e-6
        }
        #expect(close(readings.bounds["moved"], CGRect(x: -37, y: -17, width: 80, height: 70)), "\(readings.bounds)")
        #expect(close(readings.bounds["scaled"], CGRect(x: -17.5 / 1.5, y: -20 / 1.5, width: 80 / 1.5, height: 70 / 1.5)), "\(readings.bounds)")
        #expect(readings.bounds["turned"] != nil && (readings.bounds["turned"] ?? nil) == nil, "\(readings.bounds)")
    }
}
#endif
