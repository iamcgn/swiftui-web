// Animation runtime: the transaction's animation is recorded when state changes and consumed by
// the next update and layout; nodes whose frame, opacity or colour changes under it keep a
// tween and paint the interpolated value; inserted and removed subtrees get transitions, removed
// ones lingering as exiting ghosts until theirs ends (Docs/elements/Animation.md).

/// An interpolation of a vector of values over an animation.
package struct Tween {
    package let from: [Double]
    package let to: [Double]
    package let animation: Animation
    package let start: Double
    /// Each value's velocity when the tween starts (units per second), tracked during the
    /// interaction before it (`Transaction.tracksVelocity`); a spring starts moving with it.
    package var velocity: [Double]?

    package init(from: [Double], to: [Double], animation: Animation, start: Double, velocity: [Double]? = nil) {
        self.from = from
        self.to = to
        self.animation = animation
        self.start = start
        self.velocity = velocity
    }

    package func value(at time: Double) -> [Double] {
        let t = animation.value(at: time - start)
        guard let velocity, velocity.count == from.count, animation.repeatCount == 1,
              case .spring(let omega, let zeta, let initial) = animation.curve else {
            return zip(from, to).map { $0 + ($1 - $0) * t }
        }
        // A spring's motion is linear in its initial velocity: the response with one unit of the
        // travel per second more, less the response, is what each point per second adds (the
        // spring's time runs at the animation's speed, so a velocity is that much slower in it).
        var faster = animation
        faster.curve = .spring(omega: omega, zeta: zeta, velocity: initial + 1)
        let perVelocity = (faster.value(at: time - start) - t) / animation.speed
        return (0..<from.count).map { from[$0] + (to[$0] - from[$0]) * t + velocity[$0] * perVelocity }
    }

    package func isFinished(at time: Double) -> Bool { animation.isFinished(at: time - start) }
}

/// A transition in flight on a node: the effects at the removed end, whether the node is
/// entering (effects fade out) or leaving (effects fade in), and its timing.
package struct TransitionState {
    package let effects: AnyTransition.Effects
    package let insertion: Bool
    package let animation: Animation
    package let start: Double
    package var onFinish: (@MainActor () -> Void)?

    /// How much of the removed-end effects applies now (1 = fully removed look).
    package func factor(at time: Double) -> Double {
        let progress = min(max(animation.value(at: time - start), 0), 1)
        return insertion ? 1 - progress : progress
    }

    package func isFinished(at time: Double) -> Bool { animation.isFinished(at: time - start) }

    /// `factor(at:)` for the symbols inside a symbol effect transition: the effect's progress at
    /// its own speed.
    package func symbolFactor(at time: Double) -> Double {
        let progress = effects.symbolStyle.progress(min(max(animation.value(at: time - start), 0), 1))
        return insertion ? 1 - progress : progress
    }
}

/// What a node currently shows while animating.
@MainActor
package final class NodePresentation {
    package var frame: Tween?
    package var opacity: Tween?
    package var color: Tween?
    package var effect: Tween?
    package var transition: TransitionState?

    package var isEmpty: Bool { frame == nil && opacity == nil && color == nil && effect == nil && transition == nil }
}

/// A weak reference for the runtime's list of animating nodes.
package struct WeakNode {
    package weak var node: ViewNode?
}

extension Runtime {
    /// Whether any animation is in flight: a node's tween or transition, a paint-only
    /// animation (a navigation slide) that repaints without laying out again, or a scroll view
    /// gliding to a target under withAnimation.
    public var isAnimating: Bool { !animatingNodes.isEmpty || paintAnimations > 0 || isGlidingToScrollTarget }

    /// Advances the animation clock by `elapsed` seconds, drops finished animations and asks
    /// for a repaint while any remains. Returns whether animations are still in flight.
    @discardableResult
    public func advanceAnimations(elapsed: Double) -> Bool {
        animationClock += max(0, elapsed)
        let now = animationClock
        var remaining: [WeakNode] = []
        var finished: [@MainActor () -> Void] = []
        var relayout = false
        for entry in animatingNodes {
            // A node that left the tree takes its animations with it (a repeating one would
            // otherwise keep the scene animating — and laying out — for as long as something
            // retains the node: the Ember app's shimmer on a skeleton row that had loaded).
            guard let node = entry.node, node.isMounted, let presentation = node.presentation else { continue }
            // A layout whose parameters tween lays out again each frame (and once settled).
            if node is any _RelayoutWhileAnimating, presentation.effect != nil { relayout = true }
            if let tween = presentation.frame, tween.isFinished(at: now) { presentation.frame = nil }
            if let tween = presentation.opacity, tween.isFinished(at: now) { presentation.opacity = nil }
            if let tween = presentation.color, tween.isFinished(at: now) { presentation.color = nil }
            if let tween = presentation.effect, tween.isFinished(at: now) { presentation.effect = nil }
            if let transition = presentation.transition, transition.isFinished(at: now) {
                presentation.transition = nil
                if let onFinish = transition.onFinish { finished.append(onFinish) }
            }
            if presentation.isEmpty { node.presentation = nil } else { remaining.append(entry) }
        }
        let hadAnimations = !animatingNodes.isEmpty
        animatingNodes = remaining
        for onFinish in finished { onFinish() }
        fireAnimationCompletions(now: now)
        // Repaint while animating and once more when the last animation ends, so the final frame
        // shows the settled state rather than the last interpolated one. A repaint: the tweens
        // are read when painting (`presentedFrame`, the opacities), the laid-out frames stand;
        // a layout whose parameters tween asks for its own layout below.
        if hadAnimations { requestRepaint() }
        if relayout { requestLayout(invalidatingSizes: true) }
        let subscribers = advanceFrameSubscribers()
        let tooltip = advanceTooltip()
        return !remaining.isEmpty || subscribers || tooltip || !activeAnimationCompletions.isEmpty
    }

    /// Runs the completions whose animation has met its criteria by `now`.
    package func fireAnimationCompletions(now: Double) {
        var due: [_AnimationCompletion] = []
        activeAnimationCompletions.removeAll { active in
            let done: Bool
            if let animation = active.animation {
                let elapsed = now - active.start
                switch active.entry.criteria {
                case .logicallyComplete: done = elapsed >= animation.delay + animation.logicalDuration / animation.speed
                case .removed: done = animation.isFinished(at: elapsed) && !stillAnimates(under: active.entry)
                }
            } else {
                done = true
            }
            if done { due.append(active.entry) }
            return done
        }
        for entry in due {
            animationCompletionScopes[ObjectIdentifier(entry)] = nil
            entry.completion()
        }
    }

    /// Whether a view under the nodes the completion's transaction invalidated is still
    /// animating, as it is when a later transaction retargeted the same property (#1029).
    private func stillAnimates(under entry: _AnimationCompletion) -> Bool {
        guard let scopes = animationCompletionScopes[ObjectIdentifier(entry)], !scopes.isEmpty else { return false }
        let roots = scopes.compactMap(\.node)
        for animating in animatingNodes {
            guard var current = animating.node, current.isMounted, current.presentation != nil else { continue }
            while true {
                if roots.contains(where: { $0 === current }) { return true }
                guard let parent = current.parent else { break }
                current = parent
            }
        }
        return false
    }

    package func register(animating node: ViewNode) {
        if !animatingNodes.contains(where: { $0.node === node }) { animatingNodes.append(WeakNode(node: node)) }
    }

    /// The animation for changes applied in the current update pass at `node`: the nearest
    /// enclosing `animation(_:value:)` or `transaction` scope's (which may switch animation off),
    /// else the transaction's.
    package func effectiveUpdateAnimation(for node: ViewNode) -> Animation? {
        if let scoped = scopedAnimation(for: node) { return scoped }
        return inRepeatingScope(node) ? updateAnimation : nil
    }

    /// Whether a repeating transaction animation reaches `node`: always for one that ends, for
    /// `repeatForever` only within the subtrees its transaction invalidated.
    private func inRepeatingScope(_ node: ViewNode) -> Bool {
        guard !repeatingAnimationScopes.isEmpty else { return true }
        var current: ViewNode? = node
        while let candidate = current {
            if repeatingAnimationScopes.contains(where: { $0.node === candidate }) { return true }
            current = candidate.parent
        }
        return false
    }

    /// The animation for frames placed in the current layout pass at `node`.
    package func effectiveLayoutAnimation(for node: ViewNode) -> Animation? {
        if let scoped = scopedAnimation(for: node) { return scoped }
        return inRepeatingScope(node) ? layoutAnimation : nil
    }

    /// The nearest active scope's animation: `.none` without a scope, `.some(nil)` for a scope
    /// that disables animation.
    private func scopedAnimation(for node: ViewNode) -> Animation?? {
        guard activeAnimationScopes > 0 else { return nil }
        let target = upcomingLayoutPass
        var current: ViewNode? = node
        while let candidate = current {
            if let scope = candidate as? any _AnimationScoping, scope.scopeGeneration == target { return .some(scope.scopeAnimation) }
            current = candidate.parent
        }
        return nil
    }
}

extension Runtime {
    /// The transaction of the update applied now at `node`, as a `transaction` closure and a
    /// representable's context see it: the one whose state change is being applied (its
    /// custom keys and flags, `withTransaction`), as the nearest enclosing `transaction` scope
    /// changed it in this pass, with `animation` (the animation that reaches the node).
    package func transactionOfUpdate(at node: ViewNode?, animation: Animation?) -> Transaction {
        var transaction = updateTransaction ?? Transaction()
        if activeAnimationScopes > 0 {
            let target = upcomingLayoutPass
            var current = node
            while let candidate = current {
                if let scope = candidate as? any _TransactionScoping, scope.scopeGeneration == target, let scoped = scope.scopeTransaction {
                    transaction = scoped
                    break
                }
                current = candidate.parent
            }
        }
        transaction.animation = animation
        return transaction
    }
}

/// A `transaction` scope: the transaction its closure made in its last update, which the
/// subtree's updates of that pass see.
@MainActor
package protocol _TransactionScoping: AnyObject {
    var scopeTransaction: Transaction? { get }
    var scopeGeneration: UInt64 { get }
}

/// A node that supplies an animation to the subtree changes that follow one of its updates.
@MainActor
package protocol _AnimationScoping: AnyObject {
    var scopeAnimation: Animation? { get }
    var scopeGeneration: UInt64 { get }
}

@MainActor
package final class AnimationScopeNode<Content: View, Value: Equatable>: TypedNode<ModifiedContent<Content, _AnimationModifier<Value>>>, _AnimationScoping {
    package private(set) var child: TypedNode<Content>!
    package private(set) var scopeAnimation: Animation?
    package private(set) var scopeGeneration: UInt64 = 0

    init(_ context: _NodeContext<ModifiedContent<Content, _AnimationModifier<Value>>>) {
        super.init(view: context.view, parent: context.parent, runtime: context.runtime, environment: context.environment)
        runtime.activeAnimationScopes += 1
        child = Content._makeNode(_NodeContext(view: context.view.content, parent: self, environment: context.environment))
    }

    override package func update(view: ModifiedContent<Content, _AnimationModifier<Value>>, environment: EnvironmentValues, force: Bool) {
        let changed = view.modifier.value == nil || self.view.modifier.value != view.modifier.value
        self.view = view
        self.environment = environment
        clearNeedsUpdate()
        if changed {
            scopeAnimation = view.modifier.animation
            scopeGeneration = runtime.upcomingLayoutPass
        }
        child.update(view: view.content, environment: environment, force: force)
    }

    override package func unmount() {
        runtime.activeAnimationScopes -= 1
        super.unmount()
    }

    override package var structuralChildren: [ViewNode] { [child] }
    override package var layoutChildren: [ViewNode] { child.layoutChildren }
    override package var nodeDescription: String { "Animation" }
}

@MainActor
package final class TransactionScopeNode<Content: View>: TypedNode<ModifiedContent<Content, _TransactionModifier>>, _AnimationScoping, _TransactionScoping {
    package private(set) var child: TypedNode<Content>!
    package private(set) var scopeAnimation: Animation?
    package private(set) var scopeTransaction: Transaction?
    package private(set) var scopeGeneration: UInt64 = 0

    init(_ context: _NodeContext<ModifiedContent<Content, _TransactionModifier>>) {
        super.init(view: context.view, parent: context.parent, runtime: context.runtime, environment: context.environment)
        runtime.activeAnimationScopes += 1
        child = Content._makeNode(_NodeContext(view: context.view.content, parent: self, environment: context.environment))
    }

    override package func update(view: ModifiedContent<Content, _TransactionModifier>, environment: EnvironmentValues, force: Bool) {
        // `transaction(value:_:)` scopes only the update that changes its value.
        let unchanged = view.modifier.sameValue?(self.view.modifier.value, view.modifier.value) ?? false
        self.view = view
        self.environment = environment
        clearNeedsUpdate()
        if !unchanged {
            // The closure gets the update's whole transaction (custom keys, `disablesAnimations`,
            // `isContinuous`, the scroll anchor), as an enclosing scope left it.
            var transaction = runtime.transactionOfUpdate(at: parent, animation: runtime.updateAnimation)
            view.modifier.transform(&transaction)
            scopeAnimation = transaction.disablesAnimations ? nil : transaction.animation
            scopeTransaction = transaction
            scopeGeneration = runtime.upcomingLayoutPass
        }
        child.update(view: view.content, environment: environment, force: force)
    }

    override package func unmount() {
        runtime.activeAnimationScopes -= 1
        super.unmount()
    }

    override package var structuralChildren: [ViewNode] { [child] }
    override package var layoutChildren: [ViewNode] { child.layoutChildren }
    override package var nodeDescription: String { "Transaction" }
}

/// Records a transition for its content; identity for layout.
@MainActor
package protocol _TransitionProviding: AnyObject {
    var transition: AnyTransition { get }
    /// The node that applies the transition's custom parts, for one that has them.
    var customHost: (any _CustomTransitionHosting)? { get }
}

@MainActor
package final class TransitionNode<Content: View>: UnaryLayoutModifierNode<Content, _TransitionModifier>, _TransitionProviding {
    package var transition: AnyTransition { modifier.transition }
    package weak var customHost: (any _CustomTransitionHosting)?
}

/// A node that applies an app's own transition to its content for a phase of insertion or removal.
@MainActor
package protocol _CustomTransitionHosting: AnyObject {
    func begin(insertion: Bool, animation: Animation)
}

/// `transition(_:)` with an app's own transition (a `Transition` type's body, or
/// `AnyTransition.modifier(active:identity:)`): the content, styled by the custom parts for the
/// current phase, inside the `TransitionNode` that paints the built-in parts. Inserted under an
/// animation, it lays out once at `.willAppear` with animation off, then on the next frame moves
/// to `.identity` under the transition's animation; removed, it moves to `.didDisappear` under it
/// while its ghost lingers, which the ghost's transition ends.
@MainActor
package final class CustomTransitionNode<Content: View>: TypedNode<ModifiedContent<Content, _TransitionModifier>>, _AnimationScoping, _FrameSubscriber, _CustomTransitionHosting {
    package private(set) var child: TransitionNode<AnyView>!
    package private(set) var phase: TransitionPhase = .identity
    package private(set) var scopeAnimation: Animation?
    package private(set) var scopeGeneration: UInt64 = 0
    /// The animation the insertion moves to identity with, on the next frame.
    private var pendingInsertion: Animation?

    init(_ context: _NodeContext<ModifiedContent<Content, _TransitionModifier>>) {
        super.init(view: context.view, parent: context.parent, runtime: context.runtime, environment: context.environment)
        runtime.activeAnimationScopes += 1
        child = TransitionNode<AnyView>(_NodeContext(view: composed(), parent: self, environment: context.environment))
        child.customHost = self
    }

    /// The content styled by each custom part for the phase it acts in, inside the transition.
    private func composed() -> ModifiedContent<AnyView, _TransitionModifier> {
        let transition = view.modifier.transition
        var content = AnyView(view.content)
        for part in transition.customParts() {
            let partPhase: TransitionPhase
            switch phase {
            case .willAppear: partPhase = part.insertion ? .willAppear : .identity
            case .didDisappear: partPhase = part.removal ? .didDisappear : .identity
            case .identity: partPhase = .identity
            }
            content = part.box.apply(content, partPhase)
        }
        return ModifiedContent(content: content, modifier: _TransitionModifier(transition: transition))
    }

    override package func update(view: ModifiedContent<Content, _TransitionModifier>, environment: EnvironmentValues, force: Bool) {
        self.view = view
        self.environment = environment
        clearNeedsUpdate()
        child.update(view: composed(), environment: environment, force: force)
    }

    override package func performUpdate() {
        clearNeedsUpdate()
        child.update(view: composed(), environment: environment, force: false)
    }

    package func begin(insertion: Bool, animation: Animation) {
        scopeGeneration = runtime.upcomingLayoutPass
        if insertion {
            // The active look, laid out as it is, without animating into it.
            phase = .willAppear
            scopeAnimation = nil
            pendingInsertion = animation
            runtime.subscribeFrames(self)
        } else {
            phase = .didDisappear
            scopeAnimation = animation
            pendingInsertion = nil
            runtime.unsubscribeFrames(self)
        }
        child.update(view: composed(), environment: environment, force: false)
        if !insertion { relayOutRemoved() }
    }

    /// A removed view is laid out again for its `.didDisappear` look, as SwiftUI's is, so a
    /// frame or padding the transition's body changes animates while the view leaves: the
    /// ghost keeps its place (its top-leading corner) and the offer of its last size, and the
    /// frames that change inside it tween under the transition's animation (this node's scope).
    /// Its container leaves it out of its own layout from now on, so nothing else moves for it.
    private func relayOutRemoved() {
        guard child.hasBeenPlaced, let placer = child.layoutParent, placer.isMounted else { return }
        let frame = child.frame
        // `place` mirrors the position inside a right-to-left container; the frame already is.
        let x = placer.mirrorsPlacements ? placer.frame.width - frame.maxX : frame.minX
        child.place(at: CGPoint(x: x, y: frame.minY), anchor: .topLeading, proposal: ProposedViewSize(frame.size), by: placer)
    }

    package func frameDidAdvance() {
        runtime.unsubscribeFrames(self)
        guard let animation = pendingInsertion, isMounted else { return }
        pendingInsertion = nil
        phase = .identity
        scopeAnimation = animation
        scopeGeneration = runtime.upcomingLayoutPass
        invalidate()
    }

    override package func unmount() {
        runtime.unsubscribeFrames(self)
        runtime.activeAnimationScopes -= 1
        super.unmount()
    }

    override package var structuralChildren: [ViewNode] { [child] }
    override package var layoutChildren: [ViewNode] { child.layoutChildren }
    override package var nodeDescription: String { "CustomTransition" }
}

extension ViewNode {
    /// The node that declares the transition for this layout node: itself or a modifier chain
    /// inside it.
    private func transitionProvider() -> (any _TransitionProviding)? {
        var current: ViewNode? = self
        while let node = current {
            if let provider = node as? any _TransitionProviding { return provider }
            guard let modifier = node as? any _UnaryLayoutModifier else { break }
            current = modifier.modifiedContent.layoutChildren.first
        }
        return nil
    }

    /// The transition declared on this layout node or on a modifier chain inside it (the
    /// default, as in SwiftUI, is a fade).
    package func declaredTransition() -> AnyTransition {
        transitionProvider()?.transition ?? .opacity
    }

    /// Starts an insertion or removal transition on this node.
    package func beginTransition(insertion: Bool, animation: Animation, onFinish: (@MainActor () -> Void)? = nil) {
        let provider = transitionProvider()
        let transition = provider?.transition ?? .opacity
        provider?.customHost?.begin(insertion: insertion, animation: transition.animation ?? animation)
        let effects = transition.effects(insertion: insertion)
        guard !effects.isIdentity || onFinish != nil else { return }
        let presentation = self.presentation ?? NodePresentation()
        presentation.transition = TransitionState(effects: effects, insertion: insertion, animation: transition.animation ?? animation,
                                                  start: runtime.animationClock, onFinish: onFinish)
        self.presentation = presentation
        runtime.register(animating: self)
    }

    /// Replaces `child` (a structural child of this node) with a ghost that keeps painting
    /// through its removal transition when an animation is active, else unmounts it.
    package func retire(_ child: ViewNode) {
        guard let animation = runtime.effectiveUpdateAnimation(for: self) else { child.unmount(); return }
        // A view whose transition changes nothing at its removed end leaves at once, whatever the
        // animation (measured on macOS 27.0.1 and iOS 27.2: `.identity`, an offset of zero, a
        // scale of 1; its neighbours still move).
        let layoutNodes = child.layoutChildren.filter(\.staysToLeave)
        guard !layoutNodes.isEmpty else { child.unmount(); return }
        // A revealed view goes at once (a disclosure group's content).
        if layoutNodes.allSatisfy({ $0.declaredTransition().effects(insertion: false).reveals }) { child.unmount(); return }
        exitingChildren.append(child)
        var pending = layoutNodes.count
        child.layoutChildren.forEach { $0.markExiting() }
        for node in layoutNodes {
            node.beginTransition(insertion: false, animation: animation) { [weak self, weak child] in
                pending -= 1
                guard pending == 0, let self, let child, let index = self.exitingChildren.firstIndex(where: { $0 === child }) else { return }
                self.exitingChildren.remove(at: index)
                child.unmount()
            }
        }
    }

    /// Starts insertion transitions on a freshly created structural child when an animation is active.
    package func noteInserted(_ child: ViewNode) {
        guard let animation = runtime.effectiveUpdateAnimation(for: self) else { return }
        for node in child.layoutChildren { node.beginTransition(insertion: true, animation: animation) }
    }

    /// Ghosts left by structural descendants that are not layout nodes, painted by this node.
    package func collectExiting() -> [ViewNode] {
        var result: [ViewNode] = []
        func walk(_ node: ViewNode) {
            for child in node.structuralChildren where !child.isLayoutNode {
                result += child.exitingChildren.flatMap { $0.layoutChildren }
                walk(child)
            }
        }
        result += exitingChildren.flatMap { $0.layoutChildren }
        walk(self)
        return result
    }

    /// Whether this node's removal transition has something to show: an effect, an app's own
    /// transition, or a symbol for a symbol effect.
    private var staysToLeave: Bool {
        let effects = declaredTransition().effects(insertion: false)
        guard effects.symbols, !effects.custom else { return effects.custom || !effects.isIdentity }
        var seen = effects
        seen.symbols = false
        return !seen.isIdentity || holdsSymbol
    }

    /// Whether a symbol image is in this node's tree.
    private var holdsSymbol: Bool {
        if let image = self as? ImageNode, case .system = image.view.source { return true }
        return structuralChildren.contains { $0.holdsSymbol }
    }

    /// Flags this node and its descendants as ghosts of a removal transition.
    package func markExiting() {
        isExiting = true
        for child in structuralChildren { child.markExiting() }
    }

    /// Starts a frame tween from `from` to the current frame, with the frame's velocity when
    /// an interaction tracked one.
    package func beginFrameTween(from: CGRect, animation: Animation, velocity: [Double]? = nil) {
        let presentation = self.presentation ?? NodePresentation()
        presentation.frame = Tween(from: [from.minX, from.minY, from.width, from.height], to: [frame.minX, frame.minY, frame.width, frame.height],
                                   animation: animation, start: runtime.animationClock, velocity: velocity)
        self.presentation = presentation
        runtime.register(animating: self)
    }

    /// The frame to paint at: the tweened frame, offset by a transition's movement.
    package var presentedFrame: CGRect {
        guard let presentation else { return frame }
        var rect = frame
        if let tween = presentation.frame {
            let v = tween.value(at: runtime.animationClock)
            rect = CGRect(x: v[0], y: v[1], width: v[2], height: v[3])
        }
        if let transition = presentation.transition {
            let factor = transition.factor(at: runtime.animationClock)
            rect.origin.x += (transition.effects.fraction.width * rect.width + transition.effects.points.width) * factor
            rect.origin.y += (transition.effects.fraction.height * rect.height + transition.effects.points.height) * factor
        }
        return rect
    }

    /// The group opacity a transition applies while painting this node.
    package var presentedTransitionOpacity: Double {
        guard let transition = presentation?.transition, transition.effects.fades else { return 1 }
        return 1 - transition.factor(at: runtime.animationClock)
    }

    /// The opacity, scale and drawn fraction of its width that symbol effect transitions on this
    /// node and its ancestors give a symbol image inside them now (1, 1 and 1 when none): appear
    /// and disappear scale and fade it, draw on and draw off draw it from the leading edge.
    package var presentedSymbolTransition: (opacity: Double, scale: CGFloat, drawn: CGFloat) {
        var opacity = 1.0
        var scale: CGFloat = 1
        var drawn: CGFloat = 1
        var current: ViewNode? = self
        while let node = current {
            if let transition = node.presentation?.transition, transition.effects.symbols {
                let remaining = 1 - transition.symbolFactor(at: runtime.animationClock)
                if transition.effects.symbolStyle.draws {
                    drawn *= CGFloat(remaining)
                } else {
                    opacity *= remaining
                    scale *= CGFloat(remaining)
                }
            }
            current = node.parent
        }
        return (opacity, scale, drawn)
    }

    /// The part of its height, from the top, a revealing transition shows of this node (nil when none).
    package var presentedReveal: CGFloat? {
        guard let transition = presentation?.transition, transition.effects.reveals else { return nil }
        return 1 - CGFloat(transition.factor(at: runtime.animationClock))
    }

    /// The scale a transition applies while painting this node (1 when none).
    package var presentedTransitionScale: CGFloat {
        guard let transition = presentation?.transition, transition.effects.scale != 1 else { return 1 }
        return 1 + (transition.effects.scale - 1) * CGFloat(transition.factor(at: runtime.animationClock))
    }
}

// MARK: - Velocity tracking

/// What a tracked velocity belongs to: a node's frame, its geometry effect's parameters, its
/// opacity or its colour.
package struct _VelocityKey: Hashable {
    package enum Channel: Hashable { case frame, effect, opacity, color }
    package let node: ObjectIdentifier
    package let channel: Channel
}

/// A tracked value: the last one a change under `tracksVelocity` set, when (the input event's
/// time), and the velocity from the one before.
package struct _VelocityTrack {
    package weak var node: ViewNode?
    package var value: [Double]
    package var time: Double
    package var velocity: [Double]?
}

extension Runtime {
    /// Records a change made without an animation. Under a transaction that tracks velocity
    /// (SwiftUI's gesture `onChanged` and `updating` callbacks set `tracksVelocity`), the value
    /// and the time of the input event that made it are kept, and the velocity from the value
    /// before; any other change ends the tracking, as the animation of a later change would.
    package func trackVelocity(of node: ViewNode, _ channel: _VelocityKey.Channel, value: @autoclosure () -> [Double]) {
        guard let transaction = updateTransaction, transaction.tracksVelocity else {
            if !velocityTracks.isEmpty { velocityTracks[_VelocityKey(node: ObjectIdentifier(node), channel: channel)] = nil }
            return
        }
        let key = _VelocityKey(node: ObjectIdentifier(node), channel: channel)
        // Samples are timed by the pointer event being handled: hosts stamp each one with a
        // monotonic time. Two changes at one time give no velocity; the later value stands.
        let time = lastPointerTime
        let value = value()
        if var track = velocityTracks[key], track.node === node, track.value.count == value.count {
            if time > track.time {
                let elapsed = time - track.time
                track.velocity = zip(value, track.value).map { ($0 - $1) / elapsed }
                track.time = time
            }
            track.value = value
            velocityTracks[key] = track
        } else {
            velocityTracks = velocityTracks.filter { $0.value.node != nil }
            velocityTracks[key] = _VelocityTrack(node: node, value: value, time: time, velocity: nil)
        }
    }

    /// The velocity tracked for a node's frame or effect, which the animation of the change
    /// that ends the interaction starts with; the tracking ends.
    package func takeVelocity(of node: ViewNode, _ channel: _VelocityKey.Channel) -> [Double]? {
        guard !velocityTracks.isEmpty else { return nil }
        let key = _VelocityKey(node: ObjectIdentifier(node), channel: channel)
        guard let track = velocityTracks.removeValue(forKey: key), track.node === node else { return nil }
        return track.velocity
    }
}
