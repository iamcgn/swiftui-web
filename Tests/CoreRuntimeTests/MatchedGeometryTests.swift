// @Namespace and matchedGeometryEffect: a view arriving under an animation glides from the
// frame its predecessor had, the predecessor's ghost glides to it, non-sources paint at the
// source's frame.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct MatchedGeometryTests {
    @Observable final class Model: @unchecked Sendable {
        var top = true
    }

    static let red = "#FF383C"

    private func runtime<V: View>(_ view: V) -> Runtime {
        let runtime = Runtime()
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 320, height: 200))
        return runtime
    }

    private func commands(_ r: Runtime) -> [String] { r.render(scale: 2).commands.map(\.description) }
    private func relayout(_ r: Runtime) { r.layout(in: CGSize(width: 320, height: 200)) }

    struct Hero: View {
        let model: Model
        var properties: MatchedGeometryProperties = .frame
        @Namespace private var space
        var body: some View {
            VStack(spacing: 0) {
                if model.top {
                    Color.red.frame(width: 40, height: 40).matchedGeometryEffect(id: "box", in: space, properties: properties)._probe("top")
                }
                Color.clear.frame(width: 200, height: 100)
                if !model.top {
                    Color.red.frame(width: 80, height: 40).matchedGeometryEffect(id: "box", in: space, properties: properties)._probe("bottom")
                }
            }
        }
    }

    /// A namespace is Sendable, as Apple's is.
    @Test func namespacesAreSendable() {
        func requireSendable<T: Sendable>(_: T.Type) -> Bool { true }
        #expect(requireSendable(Namespace.self))
    }

    @Test func namespacesAreDistinctAndStable() {
        final class Seen { var ids: [Namespace.ID] = [] }
        struct Pair: View {
            let seen: Seen
            @Namespace var a
            @Namespace var b
            var body: some View {
                seen.ids += [a, b]
                return Color.clear
            }
        }
        let seen = Seen()
        let r = runtime(Pair(seen: seen))
        relayout(r)
        #expect(seen.ids.count >= 2 && seen.ids[0] != seen.ids[1])
        // Re-evaluations keep the same ids.
        #expect(seen.ids.count < 4 || (seen.ids[2] == seen.ids[0] && seen.ids[3] == seen.ids[1]))
    }

    @Test func arrivingViewGlidesFromItsPredecessor() {
        let model = Model()
        let r = runtime(Hero(model: model))
        #expect(r.probeFrames["top"] == CGRect(x: 140, y: 30, width: 40, height: 40))
        withAnimation(.linear(duration: 1)) { model.top = false }
        relayout(r)
        #expect(r.probeFrames["bottom"] == CGRect(x: 120, y: 130, width: 80, height: 40))
        #expect(r.isAnimating)
        // Half-way both the arriving box and the ghost of the old one sit between the two frames.
        r.advanceAnimations(elapsed: 0.5)
        let mid = commands(r)
        let reds = mid.filter { $0.hasPrefix("fillRect(") && $0.hasSuffix(Self.red) }
        // Origins follow the tween; the sizes scale through concat ops (80 → 60 and 40 → 60).
        #expect(reds == ["fillRect(130, 80, 80, 40) \(Self.red)", "fillRect(130, 80, 40, 40) \(Self.red)"])
        #expect(mid.filter { $0.hasPrefix("concat(") }.count == 2)
        r.advanceAnimations(elapsed: 0.5)
        r.advanceAnimations(elapsed: 0.01)
        let end = commands(r)
        #expect(end == ["fillRect(120, 130, 80, 40) \(Self.red)"])
        #expect(!r.isAnimating)
    }

    struct Shadow: View {
        @Namespace private var space
        var body: some View {
            ZStack(alignment: .topLeading) {
                Color.red.frame(width: 40, height: 40).matchedGeometryEffect(id: "s", in: space)
                    .padding(EdgeInsets(top: 30, leading: 100, bottom: 0, trailing: 0))
                Color.blue.matchedGeometryEffect(id: "s", in: space, isSource: false)._probe("follower")
            }
            .frame(width: 200, height: 100, alignment: .topLeading)
        }
    }

    @Test func followerContentTakesTheSourceFrame() {
        let r = runtime(Shadow())
        // The follower's own slot fills the stack (as a Color would); its content is laid out at
        // the source's size on the source's centre (measured on matched/anchors).
        #expect(r.probeFrames["follower"] == CGRect(x: 60, y: 50, width: 200, height: 100))
        let blue = commands(r).filter { $0.hasPrefix("fillRect(") && $0.hasSuffix("#0088FF") }
        #expect(blue == ["fillRect(160, 80, 40, 40) #0088FF"])
    }

    /// With `.position` only, the arriving box keeps its own size and glides from the old box's
    /// centre; the ghost keeps its size too and glides to the new centre. Nothing scales.
    @Test func arrivalGlidesOnlyThePositionWhenOnlyThePositionIsMatched() {
        let model = Model()
        let r = runtime(Hero(model: model, properties: .position))
        withAnimation(.linear(duration: 1)) { model.top = false }
        relayout(r)
        #expect(r.probeFrames["bottom"] == CGRect(x: 120, y: 130, width: 80, height: 40))
        r.advanceAnimations(elapsed: 0.5)
        let mid = commands(r)
        let reds = Set(mid.filter { $0.hasPrefix("fillRect(") && $0.hasSuffix(Self.red) })
        // From (120, 30) to (120, 130) at 80x40; the ghost from (140, 30) to (140, 130) at 40x40.
        #expect(reds == ["fillRect(120, 80, 80, 40) \(Self.red)", "fillRect(140, 80, 40, 40) \(Self.red)"])
        let concats = mid.filter { $0.hasPrefix("concat(") }
        #expect(concats.isEmpty)
    }

    /// With `.size` only, the arriving box stays where it is and grows from the old box's size;
    /// the ghost stays where it was and grows to the new size.
    @Test func arrivalGlidesOnlyTheSizeWhenOnlyTheSizeIsMatched() {
        let model = Model()
        let r = runtime(Hero(model: model, properties: .size))
        withAnimation(.linear(duration: 1)) { model.top = false }
        relayout(r)
        r.advanceAnimations(elapsed: 0.5)
        let mid = commands(r)
        let reds = Set(mid.filter { $0.hasPrefix("fillRect(") && $0.hasSuffix(Self.red) })
        // Origins stay put (120, 130 and 140, 30); the widths scale through concat ops (40 → 60, 40 → 60).
        #expect(reds == ["fillRect(120, 130, 80, 40) \(Self.red)", "fillRect(140, 30, 40, 40) \(Self.red)"])
        let concats = mid.filter { $0.hasPrefix("concat(") }
        #expect(concats.count == 2)
    }
}
#endif
