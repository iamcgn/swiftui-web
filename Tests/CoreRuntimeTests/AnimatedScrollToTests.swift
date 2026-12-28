// withAnimation around ScrollViewProxy.scrollTo or a scroll position change glides the content
// to its target under the transaction's animation; without one the content jumps there.
import Testing
import SwiftUI

@MainActor
@Suite struct AnimatedScrollToTests {
    @Observable final class Model {
        var row: Int?
        var animated = true
        var position = ScrollPosition(idType: Int.self)
        var phases: [ScrollPhase] = []
    }

    struct Reader: View {
        let model: Model
        var body: some View {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(0..<40, id: \.self) { index in
                            Color.blue.frame(width: 100, height: 20)._probe("row\(index)").id(index)
                        }
                    }
                }
                .onScrollPhaseChange { _, phase in model.phases.append(phase) }
                .onChange(of: model.row) { _, row in
                    guard let row else { return }
                    if model.animated {
                        withAnimation(.linear(duration: 1)) { proxy.scrollTo(row, anchor: .top) }
                    } else {
                        proxy.scrollTo(row, anchor: .top)
                    }
                }
            }
        }
    }

    struct Positioned: View {
        @Bindable var model: Model
        var body: some View {
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(0..<40, id: \.self) { index in
                        Color.blue.frame(width: 100, height: 20)._probe("row\(index)").id(index)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollPosition($model.position, anchor: .top)
        }
    }

    let size = CGSize(width: 300, height: 200)

    @Test func scrollToUnderAnAnimationGlidesThere() {
        let model = Model()
        let runtime = Runtime()
        runtime.mount(Reader(model: model))
        runtime.layout(in: size)
        model.row = 10
        runtime.layout(in: size)
        #expect(runtime.probeFrames["row10"]?.minY == 200, "the content starts where it was")
        _ = runtime.advanceScrollAnimations(elapsed: 0.5)
        runtime.layout(in: size)
        #expect(runtime.probeFrames["row10"]?.minY == 100, "halfway through a linear second")
        #expect(model.phases.contains(.animating))
        #expect(runtime.isAnimating, "hosts wait for a glide as for any other animation")
        _ = runtime.advanceScrollAnimations(elapsed: 0.6)
        runtime.layout(in: size)
        #expect(runtime.probeFrames["row10"]?.minY == 0)
        #expect(!runtime.isAnimating)
        #expect(model.phases.last == .idle)
        #expect(!runtime.advanceScrollAnimations(elapsed: 0.1))
    }

    @Test func scrollToWithoutAnAnimationJumps() {
        let model = Model()
        model.animated = false
        let runtime = Runtime()
        runtime.mount(Reader(model: model))
        runtime.layout(in: size)
        model.row = 10
        runtime.layout(in: size)
        #expect(runtime.probeFrames["row10"]?.minY == 0)
        #expect(!model.phases.contains(.animating))
    }

    @Test func scrollingByHandStopsTheGlide() {
        let model = Model()
        let runtime = Runtime()
        runtime.mount(Reader(model: model))
        runtime.layout(in: size)
        model.row = 10
        runtime.layout(in: size)
        _ = runtime.advanceScrollAnimations(elapsed: 0.5)
        runtime.layout(in: size)
        runtime.scrollWheel(by: CGSize(width: 0, height: 10), at: CGPoint(x: 150, y: 50))
        _ = runtime.advanceScrollAnimations(elapsed: 0.6)
        runtime.layout(in: size)
        #expect(runtime.probeFrames["row10"]?.minY == 90, "the wheel's 10 points from halfway, and no further glide")
    }

    @Test func aScrollPositionChangedUnderAnAnimationGlides() {
        let model = Model()
        let runtime = Runtime()
        runtime.mount(Positioned(model: model))
        runtime.layout(in: size)
        withAnimation(.linear(duration: 1)) { model.position.scrollTo(id: 10) }
        runtime.layout(in: size)
        #expect(runtime.probeFrames["row10"]?.minY == 200)
        _ = runtime.advanceScrollAnimations(elapsed: 1.1)
        runtime.layout(in: size)
        #expect(runtime.probeFrames["row10"]?.minY == 0)
    }

    /// #1197: a glide to a position the app set is not the user's; the binding keeps the app's
    /// target throughout and only a real scroll marks it positioned by the user.
    @Test func anAnimatedScrollToIsNotTheUsers() {
        let model = Model()
        let runtime = Runtime()
        runtime.mount(Positioned(model: model))
        runtime.layout(in: size)
        withAnimation(.linear(duration: 1)) { model.position.scrollTo(id: 10) }
        runtime.layout(in: size)
        #expect(!model.position.isPositionedByUser)
        _ = runtime.advanceScrollAnimations(elapsed: 0.5)
        runtime.layout(in: size)
        #expect(runtime.probeFrames["row10"]?.minY == 100, "halfway, rows have crossed the top")
        #expect(!model.position.isPositionedByUser && model.position.viewID(type: Int.self) == 10)
        _ = runtime.advanceScrollAnimations(elapsed: 0.6)
        runtime.layout(in: size)
        #expect(runtime.probeFrames["row10"]?.minY == 0)
        #expect(!model.position.isPositionedByUser && model.position.viewID(type: Int.self) == 10)
        // A wheel scroll is the user's.
        runtime.scrollWheel(by: CGSize(width: 0, height: 70), at: CGPoint(x: 150, y: 50))
        runtime.layout(in: size)
        #expect(runtime.probeFrames["row13"]?.minY == -10, "the wheel moved the rows")
        #expect(model.position.isPositionedByUser, "\(String(describing: model.position.viewID(type: Int.self)))")
        #expect(model.position.viewID(type: Int.self) != 10)
    }
}
