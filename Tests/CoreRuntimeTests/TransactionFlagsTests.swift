// The transaction flags the framework sets during an interaction, as Apple documents them:
// `isContinuous` while a slider is dragged and while a held stepper repeats, and
// `tracksVelocity` in a gesture's `onChanged` and `updating` callbacks, whose tracked velocity
// a spring that ends the interaction starts with.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless
import WebGraphics

#if !os(WASI)
import Foundation

@Suite @MainActor struct TransactionFlagsTests {
    @MainActor private final class Log { var entries: [String] = []; var value = 0.5 }
    @Observable final class Model: @unchecked Sendable { var offset: CGFloat = 0 }

    /// Whether the change being made now is in a continuous transaction.
    private static var continuous: String { Transaction._current?.isContinuous == true ? "continuous" : "discrete" }

    @Test func draggingASliderIsContinuous() {
        let log = Log()
        var environment = EnvironmentValues()
        environment.platformProfile = .iOS
        let runtime = Runtime(environment: environment)
        let binding = Binding(get: { log.value }, set: { log.value = $0; log.entries.append(Self.continuous) })
        runtime.mount(Slider(value: binding, in: 0...1).frame(width: 100)._probe("slider").frame(width: 320, height: 100, alignment: .topLeading))
        runtime.layout(in: CGSize(width: 320, height: 100))
        let frame = runtime.probeFrames["slider"]!
        // A press on the track away from the thumb jumps there: a tap's change. Then the drag's.
        runtime.pointerDown(at: CGPoint(x: frame.minX + 85, y: frame.midY), time: 0)
        runtime.pointerMoved(to: CGPoint(x: frame.minX + 70, y: frame.midY), time: 0.05)
        runtime.pointerMoved(to: CGPoint(x: frame.minX + 60, y: frame.midY), time: 0.1)
        runtime.pointerUp(at: CGPoint(x: frame.minX + 60, y: frame.midY), time: 0.15)
        #expect(log.entries == ["discrete", "continuous", "continuous"])
    }

    @Test func aHeldStepperRepeatsContinuously() {
        let log = Log()
        let runtime = Runtime()
        runtime.mount(Stepper("Count", onIncrement: { log.entries.append(Self.continuous) }, onDecrement: nil).labelsHidden()._probe("stepper"))
        runtime.layout(in: CGSize(width: 320, height: 200))
        let frame = runtime.probeFrames["stepper"]!
        // macOS stacks the arrows (the upper half increments); iOS's + is on the right.
        let upper = CGPoint(x: frame.maxX - 3, y: frame.minY + frame.height / 4)
        runtime.pointerDown(at: upper)
        runtime.advanceAnimations(elapsed: 0.5)
        runtime.advanceAnimations(elapsed: 0.1)
        runtime.pointerUp(at: upper)
        #expect(log.entries == ["discrete", "continuous", "continuous"])
    }

    /// A box whose drag logs what its callbacks' transactions say.
    private struct Logged: View {
        let log: Log
        @GestureState private var dragged = false
        var body: some View {
            Color.red.frame(width: 40, height: 20)
                .gesture(DragGesture(minimumDistance: 0)
                    .updating($dragged) { _, state, transaction in
                        state = true
                        log.entries.append("updating \(transaction.tracksVelocity)")
                    }
                    .onChanged { _ in log.entries.append("changed \(Transaction._current?.tracksVelocity == true)") }
                    .onEnded { _ in log.entries.append("ended \(Transaction._current?.tracksVelocity == true)") })
        }
    }

    @Test func gestureCallbacksTrackVelocity() {
        let log = Log()
        let runtime = Runtime()
        runtime.mount(Logged(log: log))
        runtime.layout(in: CGSize(width: 200, height: 100))
        runtime.pointerDown(at: CGPoint(x: 100, y: 50), time: 0)
        runtime.pointerMoved(to: CGPoint(x: 110, y: 50), time: 0.05)
        runtime.pointerUp(at: CGPoint(x: 110, y: 50), time: 0.1)
        #expect(log.entries == ["updating true", "changed true", "ended false"])
    }

    /// A box the finger drags sideways, which springs back when released.
    struct Dragged: View {
        let model: Model
        var body: some View {
            Color.red.frame(width: 40, height: 20)
                .offset(x: model.offset)
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { model.offset = $0.translation.width }
                    .onEnded { _ in withAnimation(.spring(response: 0.5, dampingFraction: 1)) { model.offset = 0 } })
        }
    }

    /// The horizontal offset the box is painted at now.
    private func paintedOffset(_ runtime: Runtime) -> CGFloat {
        for command in runtime.render(scale: 1).commands {
            if case .concat(let t) = command, t.a == 1, t.b == 0, t.c == 0, t.d == 1, t.ty == 0 { return t.tx }
        }
        return 0
    }

    @Test func aSpringEndingADragStartsWithItsVelocity() {
        let size = CGSize(width: 200, height: 100)
        let model = Model()
        let runtime = Runtime()
        runtime.mount(Dragged(model: model))
        runtime.layout(in: size)
        // Moving right at 200 pt/s (10 pt every 0.05 s), released 30 pt along.
        runtime.pointerDown(at: CGPoint(x: 100, y: 50), time: 0)
        for (step, time) in [0.05, 0.1, 0.15].enumerated() {
            runtime.pointerMoved(to: CGPoint(x: 100 + 10 * CGFloat(step + 1), y: 50), time: time)
            runtime.layout(in: size)
        }
        #expect(paintedOffset(runtime) == 30)
        runtime.pointerUp(at: CGPoint(x: 130, y: 50), time: 0.2)
        runtime.layout(in: size)
        // The spring back starts moving the way the finger did, so it first carries the box on
        // past where it was let go (30 − 30·s(t) + 200·t·e^(−ωt) for the critically damped spring).
        runtime.advanceAnimations(elapsed: 0.02)
        let omega = 2 * Double.pi / 0.5, t = 0.02
        let expected = 30 - 30 * (1 - exp(-omega * t) * (1 + omega * t)) + 200 * t * exp(-omega * t)
        let carried = paintedOffset(runtime)
        #expect(abs(Double(carried) - expected) < 1e-6, "\(carried) vs \(expected)")
        #expect(carried > 30)

        // The same spring from rest, after a change that tracked nothing, heads straight back.
        let still = Model()
        let other = Runtime()
        other.mount(Dragged(model: still))
        other.layout(in: size)
        still.offset = 30
        other.layout(in: size)
        withAnimation(.spring(response: 0.5, dampingFraction: 1)) { still.offset = 0 }
        other.layout(in: size)
        other.advanceAnimations(elapsed: 0.02)
        #expect(paintedOffset(other) < 30)
    }

    @Observable final class Fade: @unchecked Sendable { var level: Double = 0.2 }

    /// A square whose colour and a text whose opacity follow the finger, and spring to nothing
    /// when released.
    struct Faded: View {
        let model: Fade
        var body: some View {
            ZStack {
                Color(red: model.level, green: 0, blue: 0).frame(width: 200, height: 100)
                Text("x").opacity(model.level)
            }
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { model.level = 0.2 + $0.translation.width / 100 }
                .onEnded { _ in withAnimation(.spring(response: 0.5, dampingFraction: 1)) { model.level = 0 } })
        }
    }

    /// Opacity and colour track their velocity under a drag as frames and effects do, and the
    /// spring that ends the drag starts with it.
    @Test func opacityAndColourSpringsStartWithTheDragsVelocity() throws {
        let size = CGSize(width: 200, height: 100)
        let model = Fade()
        let runtime = Runtime()
        runtime.mount(Faded(model: model))
        runtime.layout(in: size)
        // Rising 2 a second (0.1 every 0.05 s), released at 0.5.
        runtime.pointerDown(at: CGPoint(x: 50, y: 50), time: 0)
        for (step, time) in [0.05, 0.1, 0.15].enumerated() {
            runtime.pointerMoved(to: CGPoint(x: 50 + 10 * CGFloat(step + 1), y: 50), time: time)
            runtime.layout(in: size)
        }
        let fade = try #require(runtime.root.descendants(where: { $0 is OpacityNode<Text> }).first as? OpacityNode<Text>)
        let square = try #require(runtime.root.descendants(where: { $0 is ColorNode }).first as? ColorNode)
        #expect(abs(fade.presentedOpacity - 0.5) < 1e-9)
        runtime.pointerUp(at: CGPoint(x: 80, y: 50), time: 0.2)
        runtime.layout(in: size)
        runtime.advanceAnimations(elapsed: 0.02)
        // 0.5 − 0.5·s(t) + 2·t·e^(−ωt) for the critically damped spring: still rising at first.
        let omega = 2 * Double.pi / 0.5, t = 0.02
        let expected = 0.5 - 0.5 * (1 - exp(-omega * t) * (1 + omega * t)) + 2 * t * exp(-omega * t)
        let opacity = fade.presentedOpacity
        #expect(abs(opacity - expected) < 1e-6, "\(opacity) vs \(expected)")
        #expect(opacity > 0.5)
        let red = square.presentedColor.red
        #expect(abs(red - expected) < 1e-6, "\(red) vs \(expected)")

        // The same spring after changes that tracked nothing heads straight down.
        let still = Fade()
        let other = Runtime()
        other.mount(Faded(model: still))
        other.layout(in: size)
        still.level = 0.5
        other.layout(in: size)
        withAnimation(.spring(response: 0.5, dampingFraction: 1)) { still.level = 0 }
        other.layout(in: size)
        other.advanceAnimations(elapsed: 0.02)
        let resting = try #require(other.root.descendants(where: { $0 is OpacityNode<Text> }).first as? OpacityNode<Text>)
        #expect(resting.presentedOpacity < 0.5)
    }

    @Test func aTweenCarriesItsVelocityOnlyOnASpring() {
        let spring = Animation.spring(response: 0.5, dampingFraction: 0.8)
        let carried = Tween(from: [0, 10], to: [100, 10], animation: spring, start: 0, velocity: [500, -50])
        let rest = Tween(from: [0, 10], to: [100, 10], animation: spring, start: 0)
        // The initial slope is the velocity; a value that does not change still moves with it
        // and comes back.
        let h = 1e-5
        let slope = carried.value(at: h).map { $0 / h }
        #expect(abs(slope[0] - 500) < 1 && abs((carried.value(at: h)[1] - 10) / h + 50) < 1)
        #expect(carried.value(at: 0.05)[0] > rest.value(at: 0.05)[0])
        #expect(abs(carried.value(at: spring.duration)[1] - 10) < 0.05)
        // An eased animation manages its own timing: the velocity does not reach it.
        let eased = Tween(from: [0], to: [100], animation: .easeInOut(duration: 1), start: 0, velocity: [500])
        let easedFromRest = Tween(from: [0], to: [100], animation: .easeInOut(duration: 1), start: 0)
        #expect(eased.value(at: 0.3) == easedFromRest.value(at: 0.3))
    }
}
#endif
