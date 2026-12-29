// A layer's actions (Layers/CAAction.swift): a standalone layer's change asks the delegate,
// then `actions`, then the class's default; an NSNull stops it animating, an animation found
// there runs under the property's key from the value shown before the change, and with none
// the change animates implicitly under the transaction. A view made a sublayer's delegate
// stops it animating outside an animation block, as in UIKit. A transaction's completion block
// waits for every animation added under it, the actions' included. Modelled on Core Animation's
// documented behaviour, not measured.
import Testing
import UIKit
@testable import UIKitWebCore

@MainActor private func actionHost(_ layer: CALayer = CALayer()) -> (UIKitScene, UIView, CALayer) {
    let scene = UIKitScene.shared
    scene.removeAllWindows()
    scene.configureScreen(size: CGSize(width: 200, height: 200), scale: 2)
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 200, height: 200))
    window.makeKeyAndVisible()
    let host = UIView(frame: window.bounds)
    window.addSubview(host)
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    layer.frame = CGRect(x: 0, y: 0, width: 100, height: 100)
    layer.backgroundColor = CGColor(red: 1, green: 0, blue: 0, alpha: 1)
    host.layer.addSublayer(layer)
    CATransaction.commit()
    scene.layout(in: CGSize(width: 200, height: 200))
    _ = scene.render(scale: 2, background: false)
    return (scene, host, layer)
}

@MainActor private func opacity(_ layer: CALayer) -> Double {
    layer.presented(.opacity, model: .scalar(Double(layer.opacity))).scalar
}

@MainActor private func x(_ layer: CALayer) -> CGFloat {
    layer.presented(.position, model: .point(layer.position)).point.x
}

@MainActor private func slow(_ keyPath: String? = nil) -> CABasicAnimation {
    let animation = CABasicAnimation(keyPath: keyPath)
    animation.duration = 1
    animation.timingFunction = CAMediaTimingFunction(name: .linear)
    return animation
}

@MainActor private final class Actions: CALayerDelegate {
    var answers: [String: any CAAction] = [:]
    func action(for layer: CALayer, forKey event: String) -> (any CAAction)? { answers[event] }
}

@MainActor private final class SlowFadeLayer: CALayer {
    override class func defaultAction(forKey event: String) -> (any CAAction)? {
        guard event == "opacity" else { return nil }
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.duration = 1
        fade.timingFunction = CAMediaTimingFunction(name: .linear)
        return fade
    }
}

@Suite @MainActor struct LayerActionTests {
    @Test func withNoActionTheChangeAnimatesImplicitly() {
        let (scene, _, layer) = actionHost()
        layer.opacity = 0.5
        _ = scene.advanceFrame(elapsed: 0.1)
        #expect(opacity(layer) > 0.55, "\(opacity(layer))")
        let action = layer.action(forKey: "opacity") as? CABasicAnimation
        #expect(action?.keyPath == "opacity" && action?.duration == 0.25)
        #expect(layer.action(forKey: "somethingElse") == nil)
    }

    @Test func aNullInActionsStopsIt() {
        let (scene, _, layer) = actionHost()
        layer.actions = ["opacity": NSNull()]
        layer.opacity = 0.5
        _ = scene.advanceFrame(elapsed: 0.1)
        #expect(opacity(layer) == 0.5, "\(opacity(layer))")
        #expect(layer.action(forKey: "opacity") == nil)
    }

    @Test func anAnimationInActionsRunsUnderTheKeyFromTheOldValue() {
        let (scene, _, layer) = actionHost()
        // No key path: it animates the key it runs for.
        layer.actions = ["position": slow()]
        layer.position = CGPoint(x: 150, y: 50)
        #expect(layer.animation(forKey: "position") != nil)
        _ = scene.advanceFrame(elapsed: 0.5)
        #expect(abs(x(layer) - 100) < 0.5, "\(x(layer))")
    }

    @Test func theDelegateComesFirstAndNilLooksFurther() {
        let (scene, _, layer) = actionHost()
        let delegate = Actions()
        delegate.answers = ["position": NSNull()]
        layer.delegate = delegate
        layer.actions = ["position": slow(), "opacity": slow("opacity")]
        layer.position = CGPoint(x: 150, y: 50)
        layer.opacity = 0
        _ = scene.advanceFrame(elapsed: 0.5)
        #expect(x(layer) == 150, "\(x(layer))")          // the delegate's NSNull
        #expect(abs(opacity(layer) - 0.5) < 0.01, "\(opacity(layer))")   // nil: the actions' fade
    }

    @Test func aClassDefaultActionRuns() {
        let (scene, _, layer) = actionHost(SlowFadeLayer())
        layer.opacity = 0
        _ = scene.advanceFrame(elapsed: 0.25)
        #expect(abs(opacity(layer) - 0.75) < 0.01, "\(opacity(layer))")
    }

    @Test func aSublayerAViewDelegatesDoesNotAnimateOutsideABlock() {
        let (scene, host, layer) = actionHost()
        layer.delegate = host
        layer.opacity = 0.5
        _ = scene.advanceFrame(elapsed: 0.1)
        #expect(opacity(layer) == 0.5, "\(opacity(layer))")
    }

    @Test func aChangeNotYetCommittedGoesWithTheWindows() {
        let (scene, _, layer) = actionHost()
        layer.opacity = 0.5   // an implicit animation the next frame would start
        scene.removeAllWindows()
        _ = scene.advanceFrame(elapsed: 1.0 / 60)
        #expect(!scene.isAnimating)
    }

    /// A transaction's completion block waits for the animations its changes' actions add,
    /// and for any added in it, as Core Animation's does.
    @Test func theCompletionWaitsForAnActionsAnimation() {
        let (scene, _, layer) = actionHost()
        layer.actions = ["opacity": slow("opacity")]
        var completed = 0
        CATransaction.begin()
        CATransaction.setCompletionBlock { completed += 1 }
        layer.opacity = 0
        CATransaction.commit()
        _ = scene.advanceFrame(elapsed: 0.1)
        #expect(opacity(layer) > 0.85, "\(opacity(layer))")
        #expect(completed == 0)
        _ = scene.advanceFrame(elapsed: 0.5)
        #expect(completed == 0)
        _ = scene.advanceFrame(elapsed: 0.5)
        #expect(completed == 1)
        _ = scene.advanceFrame(elapsed: 0.1)
        #expect(completed == 1)
    }

    @Test func theCompletionWaitsForTheLongestOfImplicitAndActionAnimations() {
        let (scene, _, layer) = actionHost()
        layer.actions = ["opacity": slow("opacity")]
        var completed = 0
        CATransaction.begin()
        CATransaction.setCompletionBlock { completed += 1 }
        layer.opacity = 0          // a 1 s action
        layer.cornerRadius = 10    // the 0.25 s implicit animation
        CATransaction.commit()
        _ = scene.advanceFrame(elapsed: 0.4)
        #expect(layer.presented(.cornerRadius, model: .scalar(10)).scalar == 10)
        #expect(completed == 0)
        _ = scene.advanceFrame(elapsed: 0.7)
        #expect(completed == 1)
    }

    @Test func removingTheAnimationCompletesTheTransaction() {
        let (scene, _, layer) = actionHost()
        var completed = 0
        CATransaction.begin()
        CATransaction.setCompletionBlock { completed += 1 }
        let fade = slow("opacity")
        fade.fromValue = 1
        fade.toValue = 0
        layer.add(fade, forKey: "fade")
        CATransaction.commit()
        _ = scene.advanceFrame(elapsed: 0.1)
        #expect(completed == 0)
        layer.removeAnimation(forKey: "fade")
        #expect(completed == 1)
    }

    @Test func disabledActionsAreNotAsked() {
        let (scene, _, layer) = actionHost()
        layer.actions = ["opacity": slow("opacity")]
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.opacity = 0.5
        CATransaction.commit()
        _ = scene.advanceFrame(elapsed: 0.1)
        #expect(opacity(layer) == 0.5, "\(opacity(layer))")
        #expect(layer.animationKeys() == nil)
    }
}
