// A layer's actions (Docs/elements/UIKit/Animation.md, "Layer actions"): when an animatable
// property of a standalone layer changes outside a disabled transaction, the layer asks
// `action(forKey:)` what to do, as Core Animation does. That looks to the delegate's
// `action(for:forKey:)`, then the `actions` dictionary, then the class's
// `defaultAction(forKey:)`, and an `NSNull` at any of them stops the search with no action;
// with none of them it gives the implicit animation, which runs under the current transaction
// as before. Any other action is run: an animation is added to the layer under the property's
// key, starting from the value the layer showed before the change when it gives no start of
// its own (and animating that key when it names none). Other events ask the same chain with no
// implicit fallback: `onOrderIn` when the layer comes into a painted tree (added, or shown
// again), `onOrderOut` when it leaves one (taken out, or hidden), `contents` when its image
// changes and `sublayers` when its list is set.
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif

/// Something a layer runs when one of its properties changes.
@preconcurrency @MainActor
public protocol CAAction {
    func run(forKey event: String, object anObject: Any, arguments dict: [AnyHashable: Any]?)
}

extension NSNull: CAAction {
    /// The action that does nothing: in a layer's actions it stops the search.
    @MainActor public func run(forKey event: String, object anObject: Any, arguments dict: [AnyHashable: Any]?) {}
}

extension CAAnimation: CAAction {
    /// Adds the animation to the layer it runs for, under the event's key.
    public func run(forKey event: String, object anObject: Any, arguments dict: [AnyHashable: Any]?) {
        (anObject as? CALayer)?.add(self, forKey: event)
    }
}

/// The animation `action(forKey:)` gives for a change no one else claims: the change runs as
/// the transaction's implicit animation.
final class CAImplicitAnimation: CABasicAnimation {
    override func _blankCopy() -> CAAnimation { CAImplicitAnimation(keyPath: nil) }
}

extension AnimatableProperty {
    /// The key a change to the property asks its layer's actions for: the property's name.
    var actionKey: String { String(describing: self) }
}

extension CALayer {
    /// The change an action runs for: the layer, its key and the value shown before it.
    struct RunningAction {
        weak var layer: CALayer?
        let key: String
        let property: AnimatableProperty
        let from: AnimatableValue
    }
    static var runningAction: RunningAction?

    /// The key an animation run as an action animates when it names none.
    static func actionKey(for layer: CALayer) -> String? {
        guard let running = runningAction, running.layer === layer else { return nil }
        return running.key
    }

    /// The value an action's animation starts from when it gives none: what the layer showed
    /// before the change.
    static func actionStart(for layer: CALayer, _ property: AnimatableProperty) -> AnimatableValue? {
        guard let running = runningAction, running.layer === layer, running.property == property else { return nil }
        return running.from
    }

    /// Asks the layer's actions what a change to `property` does, and does it: the implicit
    /// animation goes into `group`, any other action runs, and none does nothing.
    func runAction(for property: AnimatableProperty, from: AnimatableValue, to: AnimatableValue, implicit group: UIViewAnimationGroup) {
        let key = property.actionKey
        guard let action = action(forKey: key) else { return }
        if action is CAImplicitAnimation {
            group.record(self, property, from: from, to: to)
            return
        }
        let previous = Self.runningAction
        Self.runningAction = RunningAction(layer: self, key: key, property: property, from: presented(property, model: from))
        defer { Self.runningAction = previous }
        action.run(forKey: key, object: self, arguments: nil)
    }
}

/// The event a layer's actions are asked for when it comes into a painted layer tree, by
/// being added to one or shown again after being hidden.
public let kCAOnOrderIn = "onOrderIn"
/// The event a layer's actions are asked for when it leaves a painted layer tree, by being
/// taken out of it or hidden.
public let kCAOnOrderOut = "onOrderOut"

extension CALayer {
    /// Asks the layer's actions what an event that isn't a property change does (`onOrderIn`,
    /// `onOrderOut`, `transition`, `contents`, `sublayers`) and runs what they give; nothing is implicit for
    /// these. Only a layer already painted is asked (for `onOrderIn` on being added, one whose
    /// new superlayer is painted), and not while actions are disabled.
    func runEventAction(_ event: String) {
        guard !UIViewAnimationContext.disabled, !CATransaction.disableActions() else { return }
        let painted = event == kCAOnOrderIn || event == kCATransition ? (isCommitted || superlayer?.isCommitted == true) : isCommitted
        guard painted, let action = action(forKey: event), !(action is CAImplicitAnimation) else { return }
        action.run(forKey: event, object: self, arguments: nil)
    }

    /// The layer has just been added to a superlayer.
    func orderedIn() {
        guard superlayer?.isCommitted == true, !isHidden else { return }
        runEventAction(kCAOnOrderIn)
    }

    /// The layer has just replaced another in a painted tree (`replaceSublayer(_:with:)`): its
    /// actions are asked for `kCATransition`, as the older Core Animation Programming Guide
    /// lists that event (modelled, not measured), after its `onOrderIn`.
    func replacedIn() {
        guard superlayer?.isCommitted == true, !isHidden else { return }
        runEventAction(kCATransition)
    }

    /// The layer is about to be taken out of its superlayer.
    func orderedOut() {
        guard !isHidden else { return }
        runEventAction(kCAOnOrderOut)
    }
}
