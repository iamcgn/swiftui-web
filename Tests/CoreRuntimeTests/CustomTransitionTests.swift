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

    /// An animatable modifier whose opacity is the square of its amount: interpolated, it is at
    /// 0.25 halfway, where a tween of the opacity alone would be at 0.5.
    struct Squared: AnimatableModifier {
        var amount: Double
        nonisolated var animatableData: Double {
            get { amount }
            set { amount = newValue }
        }
        func body(content: Content) -> some View { content.opacity(amount * amount) }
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

    /// An animatable active modifier is interpolated: its body is evaluated each frame with the
    /// amount between the active and identity ones.
    @Test func anAnimatableModifierIsInterpolated() {
        let model = Model(), count = Count()
        let r = runtime(model, .modifier(active: Squared(amount: 0), identity: Squared(amount: 1)), count)
        withAnimation(.linear(duration: 1)) { model.show = true }
        relayout(r)
        #expect(!redShows(r))
        r.advanceAnimations(elapsed: 0)
        relayout(r)
        r.advanceAnimations(elapsed: 0.5)
        relayout(r)
        #expect(commands(r).contains("beginGroup(opacity: 0.25)"))
        r.advanceAnimations(elapsed: 0.6)
        relayout(r)
        #expect(redShows(r) && !commands(r).contains { $0.hasPrefix("beginGroup(opacity: 0.") })
        withAnimation(.linear(duration: 1)) { model.show = false }
        relayout(r)
        r.advanceAnimations(elapsed: 0.5)
        relayout(r)
        #expect(commands(r).contains("beginGroup(opacity: 0.25)") && count.left == 0)
        r.advanceAnimations(elapsed: 0.6)
        relayout(r)
        #expect(count.left == 1)
    }

    /// `blurReplace` blurs the view at its removed end as well as scaling and fading it: inserted
    /// at the full blur, which animates to none, and removed back to it.
    @Test func blurReplacePaintsItsBlur() {
        let model = Model(), count = Count()
        let r = runtime(model, .blurReplace, count)
        func blur(_ radius: String) -> Bool { commands(r).contains { $0.hasPrefix("beginFilter(blur(\(radius))") } }
        withAnimation(.linear(duration: 1)) { model.show = true }
        relayout(r)
        // Inserted transparent (nothing painted), at the full blur.
        #expect(!commands(r).contains { $0.contains(Self.red) } && count.appeared == 1)
        r.advanceAnimations(elapsed: 0)
        relayout(r)
        r.advanceAnimations(elapsed: 0.5)
        #expect(blur("10"))
        r.advanceAnimations(elapsed: 0.6)
        relayout(r)
        let settled = commands(r)
        #expect(settled.contains { $0.contains(Self.red) } && !settled.contains { $0.hasPrefix("beginFilter(blur") })
        withAnimation(.linear(duration: 1)) { model.show = false }
        relayout(r)
        r.advanceAnimations(elapsed: 0.25)
        #expect(blur("5") && count.left == 0)
        r.advanceAnimations(elapsed: 0.8)
        relayout(r)
        #expect(!commands(r).contains { $0.contains(Self.red) } && count.left == 1)
        // Without an animation there is no blur at all.
        model.show = true
        relayout(r)
        #expect(redShows(r) && !commands(r).contains { $0.hasPrefix("beginFilter(blur") })
        // The Transition type reads as the same transition: the blur part beside the scale and fade.
        let upUp = AnyTransition(BlurReplaceTransition(configuration: .upUp))
        let parts = upUp.customParts()
        #expect(parts.count == 1 && upUp.effects(insertion: false).scale == 1.2 && upUp.effects(insertion: false).fades)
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

    /// A transition whose body narrows the view as it leaves: a layout change, not an effect.
    struct Narrow: Transition {
        func body(content: Content, phase: TransitionPhase) -> some View {
            content.frame(width: phase == .didDisappear ? 10 : 40, height: 20)
        }
    }

    struct Narrowing: View {
        let model: Model
        var body: some View {
            HStack(spacing: 0) {
                if model.show { Color.red.transition(Narrow()) }
                Color.blue.frame(width: 40, height: 20)
            }
        }
    }

    /// The red rectangle's painted frame (x and width), if it is painted.
    private func redRect(_ r: Runtime) -> (x: Double, width: Double)? {
        guard let command = r.render(scale: 1).commands.map(\.description).first(where: { $0.hasPrefix("fillRect(") && $0.contains(Self.red) }),
              let open = command.firstIndex(of: "("), let close = command.firstIndex(of: ")") else { return nil }
        let numbers = command[command.index(after: open)..<close].split(separator: ",").compactMap { part in Double(part.filter { $0 != " " }) }
        guard numbers.count == 4 else { return nil }
        return (numbers[0], numbers[2])
    }

    /// As in SwiftUI, a frame the transition's body changes for `.didDisappear` animates while
    /// the view is removed: the leaving view is laid out again at its place, and its frames
    /// tween under the transition's animation until it goes.
    @Test func aLayoutChangeInARemovedViewsBodyAnimates() throws {
        let model = Model()
        model.show = true
        let r = Runtime()
        r.mount(Narrowing(model: model))
        relayout(r)
        let shown = try #require(redRect(r))
        #expect(shown.width == 40)
        withAnimation(.linear(duration: 1)) { model.show = false }
        relayout(r)
        r.advanceAnimations(elapsed: 0.5)
        // Halfway from 40 points wide to 10, where it stood.
        let leaving = try #require(redRect(r))
        // Only the width is held here: where SwiftUI places a removed view laid out again isn't
        // measured yet (the row's note), and the stack around it re-centres as it shrinks.
        #expect(abs(leaving.width - 25) < 1e-9, "x \(leaving.x) shown at \(shown.x)")
        r.advanceAnimations(elapsed: 0.6)
        relayout(r)
        let gone = redRect(r) == nil
        #expect(gone)
    }
}
#endif
