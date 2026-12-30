// A keyframe animation's timing (Layers/CAAnimation.swift, LayerAnimation.swift): its own
// timingFunction maps the whole track's time, timingFunctions ease each span from one value
// to the next (not when paced), and the cubic modes follow a Kochanek–Bartels spline through
// the values, Catmull–Rom when tension, continuity and bias are all zero.
import Testing
import UIKit
import WebGraphicsHeadless
@testable import UIKitWebCore

@Suite @MainActor struct KeyframeTimingTests {
    private func scene() -> (UIKitScene, CALayer) {
        let scene = UIKitScene.shared
        scene.removeAllWindows()
        scene.configureScreen(size: CGSize(width: 320, height: 400), scale: 2)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 400))
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 40, height: 40))
        window.addSubview(view)
        window.makeKeyAndVisible()
        scene.layout(in: CGSize(width: 320, height: 400))
        return (scene, view.layer)
    }

    private func x(_ layer: CALayer) -> CGFloat { layer.presented(.position, model: .point(layer.position)).point.x }

    private func keyframes(_ values: [Double]) -> CAKeyframeAnimation {
        let frames = CAKeyframeAnimation(keyPath: "position.x")
        frames.values = values
        frames.duration = 1
        return frames
    }

    @Test func eachSpanEasesWithItsOwnTimingFunction() {
        let (scene, layer) = scene()
        let frames = keyframes([0, 100, 200])
        frames.keyTimes = [0, 0.5, 1]
        frames.timingFunctions = [CAMediaTimingFunction(name: .easeIn), CAMediaTimingFunction(name: .linear)]
        layer.add(frames, forKey: "spans")
        _ = scene.advanceFrame(elapsed: 0.25)
        // Half way through the first span, eased in: behind the linear 50.
        let easedIn = 100 * AnimationCurve.easeIn.value(at: 0.5)
        #expect(abs(x(layer) - easedIn) < 0.01 && easedIn < 40, "\(x(layer))")
        _ = scene.advanceFrame(elapsed: 0.5)
        // Half way through the second, linear.
        #expect(abs(x(layer) - 150) < 0.01, "\(x(layer))")
    }

    @Test func theAnimationsTimingFunctionMapsTheWholeTrack() {
        let (scene, layer) = scene()
        let frames = keyframes([0, 100, 200])
        frames.timingFunction = CAMediaTimingFunction(name: .easeIn)
        layer.add(frames, forKey: "track")
        _ = scene.advanceFrame(elapsed: 0.5)
        // The clock's half way is eased in first, then found on the track (linear spans).
        let time = AnimationCurve.easeIn.value(at: 0.5)
        #expect(abs(x(layer) - 200 * time) < 0.01, "\(x(layer))")

        // Without one, the track runs linearly (Core Animation's nil timing function).
        layer.removeAllAnimations()
        layer.add(keyframes([0, 100, 200]), forKey: "plain")
        _ = scene.advanceFrame(elapsed: 0.25)
        #expect(abs(x(layer) - 50) < 0.01, "\(x(layer))")
    }

    @Test func pacedKeyframesIgnoreSpanTimingFunctions() {
        let (scene, layer) = scene()
        let frames = keyframes([0, 100, 200])
        frames.calculationMode = .paced
        frames.timingFunctions = [CAMediaTimingFunction(name: .easeIn), CAMediaTimingFunction(name: .easeIn)]
        layer.add(frames, forKey: "paced")
        _ = scene.advanceFrame(elapsed: 0.25)
        #expect(abs(x(layer) - 50) < 0.01, "\(x(layer))")
    }

    @Test func cubicKeyframesFollowASplineThroughTheValues() {
        let (scene, layer) = scene()
        // Four values at a third of the time apart.
        layer.add({ let f = keyframes([0, 100, 200, 400]); f.calculationMode = .cubic; return f }(), forKey: "cubic")
        _ = scene.advanceFrame(elapsed: 1.0 / 6)
        // Half way through the first span: the first value counts as its own neighbour
        // (tangents 50 leaving 0 and 100 arriving at 100), so the curve lags the linear 50.
        #expect(abs(x(layer) - 43.75) < 0.05, "\(x(layer))")
        _ = scene.advanceFrame(elapsed: 1.0 / 3)
        // Half way through the middle span: Catmull–Rom gives 143.75 where linear gives 150.
        #expect(abs(x(layer) - 143.75) < 0.05, "\(x(layer))")
        _ = scene.advanceFrame(elapsed: 1.0 / 6)
        // It passes through the values themselves.
        #expect(abs(x(layer) - 200) < 0.05, "\(x(layer))")

        // Full tension flattens the tangents: the middle of a span is the midpoint again.
        layer.removeAllAnimations()
        let taut = keyframes([0, 100, 200, 400])
        taut.calculationMode = .cubic
        taut.tensionValues = [1, 1, 1, 1]
        layer.add(taut, forKey: "taut")
        _ = scene.advanceFrame(elapsed: 0.5)
        #expect(abs(x(layer) - 150) < 0.05, "\(x(layer))")
    }

    @Test func splinesWorkOnEveryKindOfValue() {
        let a = AnimatableValue.point(CGPoint(x: 0, y: 0)), b = AnimatableValue.point(CGPoint(x: 100, y: 10))
        let c = AnimatableValue.point(CGPoint(x: 200, y: 20)), d = AnimatableValue.point(CGPoint(x: 400, y: 40))
        let mid = KeyframeSpline().value([a, b, c, d], span: 1, 0.5)
        if case .point(let p)? = mid {
            #expect(abs(p.x - 143.75) < 1e-9 && abs(p.y - 14.375) < 1e-9)
        } else {
            Issue.record("\(String(describing: mid))")
        }
        // A colour's channels stay in range even where the spline overshoots.
        let colors: [AnimatableValue] = [.color(RGBA(red: 0, green: 0, blue: 0, alpha: 1)), .color(RGBA(red: 1, green: 1, blue: 1, alpha: 1)),
                                         .color(RGBA(red: 0, green: 0, blue: 0, alpha: 1))]
        if case .color(let color?)? = KeyframeSpline().value(colors, span: 0, 0.9) {
            #expect(color.red >= 0 && color.red <= 1 && abs(color.alpha - 1) < 1e-9)
        } else {
            Issue.record("no colour")
        }
        // A falling channel keeps its signed tangent (-0.5 at both ends of white → black between
        // two holds), clamped only in the result (issue 1257): the Hermite value at 0.25 is
        // 0.84375 − 0.0703125 + 0.0234375; a rising channel mirrors it.
        let white = AnimatableValue.color(RGBA(red: 1, green: 1, blue: 1, alpha: 1)), black = AnimatableValue.color(RGBA(red: 0, green: 0, blue: 0, alpha: 1))
        if case .color(let falling?)? = KeyframeSpline().value([white, white, black, black], span: 1, 0.25),
           case .color(let rising?)? = KeyframeSpline().value([black, black, white, white], span: 1, 0.25) {
            #expect(abs(falling.red - 0.796875) < 1e-9 && abs(falling.blue - 0.796875) < 1e-9)
            #expect(abs(rising.red - 0.203125) < 1e-9)
        } else {
            Issue.record("no colour")
        }
        // Values of different kinds have no spline.
        #expect(KeyframeSpline().value([.scalar(0), a], span: 0, 0.5) == nil)
    }
}
