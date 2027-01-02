// An app's own transitions applied: AnyTransition.modifier(active:identity:) and a Transition
// type's body. Inserted under an animation the view starts at the active look and animates to
// identity; removed, it animates back to the active look and leaves when the animation ends.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless
import WebGraphics

#if !os(WASI)
@Suite @MainActor struct CustomTransitionTests {
    @Observable final class Model: @unchecked Sendable {
        var show = false
    }
    @MainActor final class Count { var appeared = 0, left = 0 }

    static let red = "#FF383C"

    struct Fade: ViewModifier {
        let amount: Double
        func body(content: Content) -> some View { content.opacity(amount) }
    }

    struct Dim: Transition {
        func body(content: Content, phase: TransitionPhase) -> some View { content.opacity(phase.isIdentity ? 1 : 0.5) }
    }

    struct Shown: View {
        let model: Model
        let transition: AnyTransition
        let count: Count
        var body: some View {
            HStack(spacing: 0) {
                if model.show {
                    Color.red.frame(width: 40, height: 20)
                        .onAppear { count.appeared += 1 }
                        .onDisappear { count.left += 1 }
                        .transition(transition)
                }
                Color.blue.frame(width: 40, height: 20)
            }
        }
    }

    private func runtime(_ model: Model, _ transition: AnyTransition, _ count: Count) -> Runtime {
        let runtime = Runtime()
        runtime.mount(Shown(model: model, transition: transition, count: count))
        runtime.layout(in: CGSize(width: 320, height: 200))
        return runtime
    }
    private func commands(_ r: Runtime) -> [String] { r.render(scale: 2).commands.map(\.description) }
    private func relayout(_ r: Runtime) { r.layout(in: CGSize(width: 320, height: 200)) }
    /// Whether the red view shows at some opacity above zero.
    private func redShows(_ r: Runtime) -> Bool {
        let painted = commands(r)
        return painted.contains { $0.contains(Self.red) } && !painted.contains("beginGroup(opacity: 0.0)") && !painted.contains("beginGroup(opacity: 0)")
    }

    @Test func aModifierTransitionFadesInAndOut() {
        let model = Model(), count = Count()
        let r = runtime(model, .modifier(active: Fade(amount: 0), identity: Fade(amount: 1)), count)
        withAnimation(.linear(duration: 1)) { model.show = true }
        relayout(r)
        // Inserted at the active look, with nothing animating into it.
        #expect(!redShows(r) && count.appeared == 1)
        // The next frame moves it to identity under the animation.
        r.advanceAnimations(elapsed: 0)
        relayout(r)
        r.advanceAnimations(elapsed: 0.5)
        #expect(commands(r).contains("beginGroup(opacity: 0.5)"))
        r.advanceAnimations(elapsed: 0.6)
        relayout(r)
        #expect(redShows(r) && !commands(r).contains { $0.hasPrefix("beginGroup(opacity: 0.") })
        // Removed: back to the active look, then gone when the animation ends.
        withAnimation(.linear(duration: 1)) { model.show = false }
        relayout(r)
        r.advanceAnimations(elapsed: 0.25)
        #expect(commands(r).contains("beginGroup(opacity: 0.75)") && count.left == 0)
        r.advanceAnimations(elapsed: 0.8)
        relayout(r)
        #expect(!commands(r).contains { $0.contains(Self.red) } && count.left == 1 && count.appeared == 1)
    }

    @Test func aTransitionTypesBodyStylesEachPhase() {
        let model = Model(), count = Count()
        let r = runtime(model, AnyTransition(Dim()), count)
        withAnimation(.linear(duration: 1)) { model.show = true }
        relayout(r)
        #expect(commands(r).contains("beginGroup(opacity: 0.5)"))
        r.advanceAnimations(elapsed: 0)
        relayout(r)
        r.advanceAnimations(elapsed: 0.5)
        #expect(commands(r).contains("beginGroup(opacity: 0.75)"))
        r.advanceAnimations(elapsed: 0.6)
        relayout(r)
        #expect(!commands(r).contains { $0.hasPrefix("beginGroup(opacity: 0.") })
    }

    @Test func withoutAnAnimationNothingTransitions() {
        let model = Model(), count = Count()
        let r = runtime(model, .modifier(active: Fade(amount: 0), identity: Fade(amount: 1)), count)
        model.show = true
        relayout(r)
        #expect(redShows(r) && !r.isAnimating)
        model.show = false
        relayout(r)
        #expect(!commands(r).contains { $0.contains(Self.red) } && count.left == 1)
    }

    /// An asymmetric transition applies the app's part on its own side only: inserted with the
    /// custom fade, removed with the built-in one.
    @Test func anAsymmetricTransitionAppliesEachSide() {
        let model = Model(), count = Count()
        let r = runtime(model, .asymmetric(insertion: .modifier(active: Fade(amount: 0.2), identity: Fade(amount: 1)), removal: .opacity), count)
        withAnimation(.linear(duration: 1)) { model.show = true }
        relayout(r)
        #expect(commands(r).contains("beginGroup(opacity: 0.2)"))
        r.advanceAnimations(elapsed: 0)
        relayout(r)
        r.advanceAnimations(elapsed: 1.1)
        relayout(r)
        #expect(redShows(r) && !commands(r).contains { $0.hasPrefix("beginGroup(opacity: 0.") })
        withAnimation(.linear(duration: 1)) { model.show = false }
        relayout(r)
        r.advanceAnimations(elapsed: 0.5)
        #expect(commands(r).contains { $0.contains(Self.red) } && count.left == 0)
        r.advanceAnimations(elapsed: 0.6)
        relayout(r)
        #expect(count.left == 1)
    }
}
#endif
