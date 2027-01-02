// A layer's actions (Layers/CAAction.swift): a standalone layer's change asks the delegate,
// then `actions`, then the class's default; an NSNull stops it animating, an animation found
// there runs under the property's key from the value shown before the change, and with none
// the change animates implicitly under the transaction. A view made a sublayer's delegate
// stops it animating outside an animation block, as in UIKit. A transaction's completion block
// waits for every animation added under it, the actions' included. The onOrderIn, onOrderOut,
// contents and sublayers events ask the same chain with no implicit fallback. Modelled on Core
// Animation's documented behaviour, not measured.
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

/// Notes the events a layer's actions are asked for (not its property changes).
@MainActor private final class EventRecorder: CALayerDelegate {
    var events: [String] = []
    func action(for layer: CALayer, forKey event: String) -> (any CAAction)? {
        if [kCAOnOrderIn, kCAOnOrderOut, "contents", "sublayers"].contains(event) { events.append(event) }
        return nil
    }
}

@MainActor private func fadeIn() -> CABasicAnimation {
    let fade = slow("opacity")
    fade.fromValue = 0.0
    fade.toValue = 1.0
    return fade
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

    /// A layer added to a painted tree runs its `onOrderIn` action (a fade in), one added to a
    /// tree not yet painted doesn't, and taking it out runs `onOrderOut`.
    @Test func orderInAndOutRunWhenTheTreeIsPainted() {
        let (scene, host, _) = actionHost()
        let badge = CALayer()
        badge.frame = CGRect(x: 0, y: 0, width: 20, height: 20)
        badge.actions = [kCAOnOrderIn: fadeIn()]
        host.layer.addSublayer(badge)
        #expect(badge.animation(forKey: kCAOnOrderIn) != nil)
        _ = scene.advanceFrame(elapsed: 0.5)
        #expect(abs(opacity(badge) - 0.5) < 0.01, "\(opacity(badge))")

        let unpainted = CALayer(), other = CALayer()
        other.actions = [kCAOnOrderIn: fadeIn()]
        unpainted.addSublayer(other)
        #expect(other.animation(forKey: kCAOnOrderIn) == nil)

        // Once painted, taking it out asks onOrderOut.
        _ = scene.render(scale: 2, background: false)
        let recorder = EventRecorder()
        badge.delegate = recorder
        badge.removeFromSuperlayer()
        #expect(recorder.events == [kCAOnOrderOut])
    }

    /// Moving a layer within its superlayer keeps it in the tree, so neither event is asked;
    /// hiding it asks `onOrderOut` and showing it again `onOrderIn`; with actions disabled
    /// nothing is asked.
    @Test func movingHidingAndDisabledActions() {
        let (_, host, layer) = actionHost()
        let recorder = EventRecorder()
        layer.delegate = recorder
        let sibling = CALayer()
        host.layer.addSublayer(sibling)
        host.layer.insertSublayer(layer, above: sibling)
        #expect(recorder.events.isEmpty)
        layer.isHidden = true
        layer.isHidden = false
        #expect(recorder.events == [kCAOnOrderOut, kCAOnOrderIn])
        recorder.events = []
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.removeFromSuperlayer()
        host.layer.addSublayer(layer)
        layer.contents = nil
        CATransaction.commit()
        #expect(recorder.events.isEmpty)
    }

    /// An action set for `contents` runs when the image changes (none by default).
    @Test func aContentsActionRuns() {
        let (_, _, layer) = actionHost()
        layer.contents = nil
        #expect(layer.animationKeys() == nil)
        layer.actions = ["contents": slow("opacity")]
        layer.contents = nil
        #expect(layer.animation(forKey: "contents") != nil)
    }

    /// Setting `sublayers` takes each new layer from its old superlayer and lets go of the old
    /// ones it drops, asking their order events and then the layer's `sublayers` event.
    @Test func settingSublayersReparentsAndAsks() {
        let (_, host, _) = actionHost()
        let parent = CALayer(), kept = CALayer(), dropped = CALayer(), moved = CALayer()
        host.layer.addSublayer(parent)
        parent.isCommitted = true
        parent.addSublayer(kept)
        parent.addSublayer(dropped)
        host.layer.addSublayer(moved)
        let recorders = (parent: EventRecorder(), kept: EventRecorder(), dropped: EventRecorder(), moved: EventRecorder())
        parent.delegate = recorders.parent; kept.delegate = recorders.kept
        dropped.delegate = recorders.dropped; moved.delegate = recorders.moved
        dropped.isCommitted = true; moved.isCommitted = true; kept.isCommitted = true
        parent.sublayers = [moved, kept]
        #expect(parent.sublayers?.count == 2 && parent.sublayers?.first === moved)
        #expect(moved.superlayer === parent && kept.superlayer === parent && dropped.superlayer == nil)
        #expect(host.layer.sublayers?.contains { $0 === moved } == false)
        #expect(recorders.dropped.events == [kCAOnOrderOut])
        #expect(recorders.moved.events == [kCAOnOrderOut, kCAOnOrderIn])
        #expect(recorders.kept.events.isEmpty)
        #expect(recorders.parent.events == ["sublayers"])
        parent.sublayers = nil
        #expect(parent.sublayers == nil && kept.superlayer == nil)
    }

    /// `replaceSublayer(_:with:)` puts the new layer in the old one's place.
    @Test func replacingASublayerKeepsItsPlace() {
        let parent = CALayer(), first = CALayer(), middle = CALayer(), last = CALayer(), replacement = CALayer()
        for layer in [first, middle, last] { parent.addSublayer(layer) }
        parent.replaceSublayer(middle, with: replacement)
        #expect(parent.sublayers?.map { ObjectIdentifier($0) } == [first, replacement, last].map { ObjectIdentifier($0) })
        #expect(middle.superlayer == nil && replacement.superlayer === parent)
        parent.replaceSublayer(middle, with: CALayer())   // not a sublayer: nothing changes
        #expect(parent.sublayers?.count == 3)
    }

    /// A layer that replaces another in a painted tree is asked for `kCATransition` (the older
    /// Core Animation Programming Guide's event for replaceSublayer(_:with:)), after onOrderIn;
    /// in a tree not yet painted it isn't.
    @Test func aReplacingLayerIsAskedForTheTransition() {
        let (scene, host, old) = actionHost()
        let replacement = CALayer()
        replacement.frame = old.frame
        let fade = CATransition()
        fade.duration = 1
        replacement.actions = [kCATransition: fade]
        host.layer.replaceSublayer(old, with: replacement)
        #expect(replacement.animation(forKey: kCATransition) is CATransition)
        _ = scene.advanceFrame(elapsed: 0.5)
        #expect(replacement.animationKeys() == [kCATransition])

        let unpainted = CALayer(), before = CALayer(), after = CALayer()
        after.actions = [kCATransition: CATransition()]
        unpainted.addSublayer(before)
        unpainted.replaceSublayer(before, with: after)
        #expect(after.animation(forKey: kCATransition) == nil)
    }
}

@Suite @MainActor struct LayerStyleTests {
    /// The style's actions are asked after the layer's own, through nested styles: an NSNull
    /// there stops a change animating, an animation there is the action.
    @Test func theStyleDictionaryGivesActions() {
        let layer = CALayer()
        let fade = CABasicAnimation(keyPath: "opacity")
        let inner: [AnyHashable: Any] = ["actions": ["bounds": fade]]
        layer.style = ["actions": ["position": NSNull()], "style": inner]
        #expect(layer.action(forKey: "position") == nil)
        #expect(layer.action(forKey: "bounds") as? CABasicAnimation === fade)
        // The layer's own actions come first.
        let own = CABasicAnimation(keyPath: "bounds")
        layer.actions = ["bounds": own]
        #expect(layer.action(forKey: "bounds") as? CABasicAnimation === own)
        #expect(layer.styleValue(forKey: "missing") == nil)
        #expect(layer.styleValue(forKey: "actions") != nil)
    }
}

@Suite @MainActor struct LayerStyleTests {
    /// The style's actions are asked after the layer's own, through nested styles: an NSNull
    /// there stops a change animating, an animation there is the action.
    @Test func theStyleDictionaryGivesActions() {
        let layer = CALayer()
        let fade = CABasicAnimation(keyPath: "opacity")
        let inner: [AnyHashable: Any] = ["actions": ["bounds": fade]]
        layer.style = ["actions": ["position": NSNull()], "style": inner]
        #expect(layer.action(forKey: "position") == nil)
        #expect(layer.action(forKey: "bounds") as? CABasicAnimation === fade)
        // The layer's own actions come first.
        let own = CABasicAnimation(keyPath: "bounds")
        layer.actions = ["bounds": own]
        #expect(layer.action(forKey: "bounds") as? CABasicAnimation === own)
        #expect(layer.styleValue(forKey: "missing") == nil)
        #expect(layer.styleValue(forKey: "actions") != nil)
    }
}
