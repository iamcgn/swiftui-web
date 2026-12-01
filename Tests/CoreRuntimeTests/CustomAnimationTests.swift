// Custom animations, `AnimatableValues`, the `@Animatable` macro and `animation(_:body:)`
// (OscarWeather's reel spin, card flip, sticker fold and sun layers).
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
/// A custom animation that eases in (time squared) over its duration, then ends.
private struct SquareIn: CustomAnimation {
    let duration: TimeInterval
    func animate<V: VectorArithmetic>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V? {
        guard time < duration else { return nil }
        return value.scaled(by: (time / duration) * (time / duration))
    }
}

/// A key counting the frames a custom animation saw.
private struct FrameCount: AnimationStateKey {
    static var defaultValue: Int { 0 }
}

@Animatable
private struct Widen: ViewModifier {
    var extra: Double
    func body(content: Content) -> some View { content.frame(width: 40 + extra, height: 10)._probe("widened") }
}

@Animatable
private struct Sticker: View {
    let name: String
    var fold: CGFloat
    var tilt: Double
    @AnimatableIgnored var scale: CGFloat
    var body: some View { Color.green.frame(width: 100 * fold + tilt, height: 10 * scale)._probe(name) }
}

@Suite @MainActor struct CustomAnimationTests {
    @Observable final class Model: @unchecked Sendable {
        var extra = 0.0
    }

    struct Host: View {
        let model: Model
        var body: some View { Color.red.modifier(Widen(extra: model.extra)) }
    }

    struct Scoped: View {
        let model: Model
        var body: some View {
            // The sun layers' shape: an animatable modifier applied in the body.
            Color.blue.animation(.linear(duration: 1)) { content in
                content.modifier(Widen(extra: model.extra))
            }
        }
    }

    private func runtime<V: View>(_ view: V) -> Runtime {
        let runtime = Runtime()
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 400, height: 200))
        return runtime
    }

    private func tick(_ r: Runtime, _ seconds: Double) {
        r.advanceAnimations(elapsed: seconds)
        r.layout(in: CGSize(width: 400, height: 200))
    }

    @Test func customAnimationsRunTheirCurveAndEnd() {
        let animation = Animation(SquareIn(duration: 2))
        #expect(abs(animation.value(at: 1) - 0.25) < 1e-9)
        #expect(animation.isFinished(at: 2.1))
        #expect(!animation.isFinished(at: 1.5))
        #expect(animation == Animation(SquareIn(duration: 2)))
        #expect(animation != Animation(SquareIn(duration: 3)))
    }

    @Test func builtInAnimationsAnimateValuesAsCustomOnesDo() {
        var context = AnimationContext<Double>()
        #expect(Animation.linear(duration: 2).animate(value: 10.0, time: 1, context: &context) == 5)
        #expect(Animation.linear(duration: 2).animate(value: 10.0, time: 3, context: &context) == nil)
        let velocity = Animation.linear(duration: 2).velocity(value: 10.0, time: 1, context: context) ?? 0
        #expect(abs(velocity - 5) < 1e-6)
        context.state[FrameCount.self] += 2
        #expect(context.state[FrameCount.self] == 2)
        #expect(!context.isLogicallyComplete)
    }

    @Test func animatableValuesAddScaleAndCompare() {
        let a = AnimatableValues(1.0, Float(2), 3.0)
        let b = AnimatableValues(0.5, Float(1), 1.0)
        let sum = a + b
        #expect(sum.value.0 == 1.5 && sum.value.1 == 3 && sum.value.2 == 4)
        #expect((a - b).value.2 == 2)
        #expect(a.scaled(by: 2).value.1 == 4)
        #expect(b.magnitudeSquared == 2.25)
        #expect(a == AnimatableValues(1.0, Float(2), 3.0))
        #expect(a != b)
        #expect(AnimatableValues<Double, Float>.zero == AnimatableValues(0.0, Float(0)))
    }

    @Test func theAnimatableMacroMakesStoredVarsTheAnimatableData() {
        var sticker = Sticker(name: "s", fold: 0.5, tilt: 3, scale: 2)
        #expect(sticker.animatableData == AnimatableValues(CGFloat(0.5), 3.0))
        sticker.animatableData = AnimatableValues(CGFloat(1), 4.0)
        #expect(sticker.fold == 1 && sticker.tilt == 4 && sticker.scale == 2)
        var widen = Widen(extra: 2)
        widen.animatableData = 7
        #expect(widen.extra == 7)
    }

    @Test func aMacroAnimatableModifierInterpolates() {
        let model = Model()
        let r = runtime(Host(model: model))
        #expect(r.probeFrames["widened"]?.width == 40)
        withAnimation(Animation(SquareIn(duration: 1))) { model.extra = 100 }
        r.layout(in: CGSize(width: 400, height: 200))
        tick(r, 0.5)
        #expect(r.probeFrames["widened"]?.width == 65)
        tick(r, 0.6)
        #expect(r.probeFrames["widened"]?.width == 140)
    }

    @Test func animationBodyAnimatesItsModifiers() {
        let model = Model()
        let r = runtime(Scoped(model: model))
        #expect(r.probeFrames["widened"]?.width == 40)
        model.extra = 100
        r.layout(in: CGSize(width: 400, height: 200))
        tick(r, 0.5)
        #expect(r.probeFrames["widened"]?.width == 90)
        tick(r, 0.6)
        #expect(r.probeFrames["widened"]?.width == 140)
    }
}
#endif
