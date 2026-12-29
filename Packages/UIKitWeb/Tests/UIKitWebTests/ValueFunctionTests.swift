// Value functions (Layers/CAValueFunction.swift): a `transform` animation's numbers interpolate
// and the named function turns them into the transform, so `rotateZ` from 0 to 2π spins all
// the way round and `translate` moves along all three axes.
import Testing
import UIKit
@testable import UIKitWebCore

@MainActor private func valueFunctionScene() -> (UIKitScene, UIView) {
    let scene = UIKitScene.shared
    scene.removeAllWindows()
    scene.configureScreen(size: CGSize(width: 200, height: 200), scale: 2)
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 200, height: 200))
    let box = UIView(frame: CGRect(x: 50, y: 50, width: 100, height: 100))
    box.backgroundColor = UIColor(red: 0, green: 0, blue: 1, alpha: 1)
    window.addSubview(box)
    window.makeKeyAndVisible()
    scene.layout(in: CGSize(width: 200, height: 200))
    return (scene, box)
}

@MainActor private func shown(_ view: UIView) -> CATransform3D {
    view.layer.presented(.transform, model: view.layer.modelValue(.transform)).transform3D
}

@MainActor private func linear(_ animation: CAPropertyAnimation, _ function: CAValueFunctionName) {
    animation.valueFunction = CAValueFunction(name: function)
    animation.duration = 1
    animation.timingFunction = CAMediaTimingFunction(name: .linear)
}

@Suite @MainActor struct ValueFunctionNameTests {
    /// Core Animation's names make functions; an unknown name makes none.
    @Test func knownNamesMakeFunctions() {
        #expect(CAValueFunction(name: .rotateZ)?.name == .rotateZ)
        #expect(CAValueFunction(name: .translate)?.name.rawValue == "translate")
        #expect(CAValueFunction(name: CAValueFunctionName("skew")) == nil)
    }

    /// One number scales all three axes; three numbers scale each; missing translations are 0.
    @Test func scaleAndTranslateReadTheirNumbers() {
        let scale = CAValueFunction(name: .scale)!
        #expect(scale.transform(from: 2.0)?.parts == [0, 0, 0, 2, 2, 2, 0, 0, 0])
        #expect(scale.transform(from: [1.0, 2.0, 3.0])?.parts == [0, 0, 0, 1, 2, 3, 0, 0, 0])
        let move = CAValueFunction(name: .translate)!
        #expect(move.transform(from: [NSNumber(value: 10), NSNumber(value: 20)])?.parts == [0, 0, 0, 1, 1, 1, 10, 20, 0])
        #expect(move.transform(from: "ten") == nil)
    }
}

@Suite @MainActor struct ValueFunctionAnimationTests {
    /// `rotateZ` from 0 to 2π: a quarter in it stands at a quarter turn and half way at a half
    /// turn, where mixing the two equal matrices would never move.
    @Test func rotateZSpinsAllTheWayRound() {
        let (scene, box) = valueFunctionScene()
        let spin = CABasicAnimation(keyPath: "transform")
        linear(spin, .rotateZ)
        spin.fromValue = 0.0
        spin.toValue = 2 * Double.pi
        box.layer.add(spin, forKey: "spin")
        _ = scene.advanceFrame(elapsed: 0.25)
        let quarter = shown(box)
        #expect(abs(quarter.m11) < 1e-6 && abs(quarter.m12 - 1) < 1e-6, "\(quarter)")
        _ = scene.advanceFrame(elapsed: 0.25)
        let half = shown(box)
        #expect(abs(half.m11 + 1) < 1e-6 && abs(half.m12) < 1e-6, "\(half)")
    }

    /// `translate` from nothing to (40, 20, 10): half way the layer has moved (20, 10, 5).
    @Test func translateMovesAlongAllThreeAxes() {
        let (scene, box) = valueFunctionScene()
        let move = CABasicAnimation(keyPath: "transform")
        linear(move, .translate)
        move.fromValue = [0.0, 0.0, 0.0]
        move.toValue = [40.0, 20.0, 10.0]
        box.layer.add(move, forKey: "move")
        _ = scene.advanceFrame(elapsed: 0.5)
        let moved = shown(box)
        #expect(abs(moved.m41 - 20) < 1e-6 && abs(moved.m42 - 10) < 1e-6 && abs(moved.m43 - 5) < 1e-6, "\(moved)")
    }

    /// A `byValue` with `rotateZ` adds its turn to the start: from π/2 by π, half way stands at π.
    @Test func byValueAddsToTheStart() {
        let (scene, box) = valueFunctionScene()
        let turn = CABasicAnimation(keyPath: "transform")
        linear(turn, .rotateZ)
        turn.fromValue = Double.pi / 2
        turn.byValue = Double.pi
        box.layer.add(turn, forKey: "turn")
        _ = scene.advanceFrame(elapsed: 0.5)
        let shownNow = shown(box)
        #expect(abs(shownNow.m11 + 1) < 1e-6 && abs(shownNow.m12) < 1e-6, "\(shownNow)")
    }

    /// A keyframe animation's numbers go through the function too: `scaleX` through 1, 3 and 1
    /// stands at 2 a quarter in.
    @Test func keyframeValuesGoThroughTheFunction() {
        let (scene, box) = valueFunctionScene()
        let pulse = CAKeyframeAnimation(keyPath: "transform")
        linear(pulse, .scaleX)
        pulse.values = [1.0, 3.0, 1.0]
        box.layer.add(pulse, forKey: "pulse")
        _ = scene.advanceFrame(elapsed: 0.25)
        let scaled = shown(box)
        #expect(abs(scaled.m11 - 2) < 1e-6 && abs(scaled.m22 - 1) < 1e-6, "\(scaled)")
    }
}
