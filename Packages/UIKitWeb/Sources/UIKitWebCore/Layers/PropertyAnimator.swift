// UIViewPropertyAnimator (Docs/elements/UIKit/Animation.md): an animation block that can be
// started, paused, scrubbed, reversed, stopped and finished, over the same animation group
// `UIView.animate` records into.
#if os(WASI)
import WebFoundation   // NSNumber (a shape layer's dash lengths)
#else
import Foundation
#endif

/// How a timing provider describes its curve.
public enum UITimingCurveType: Int, Sendable { case builtin = 0, cubic, spring, composed }

/// The timing curve a property animator plays: cubic, spring, or both (a composed provider,
/// whose spring wins here). An app's own provider answers the same three questions.
public protocol UITimingCurveProvider {
    var timingCurveType: UITimingCurveType { get }
    var cubicTimingParameters: UICubicTimingParameters? { get }
    var springTimingParameters: UISpringTimingParameters? { get }
}

extension UITimingCurveProvider {
    /// The curve the animator plays.
    var _curve: AnimationCurve { springTimingParameters?.curve ?? cubicTimingParameters?.curve ?? .easeInOut }
}

/// A cubic Bézier timing curve: one of UIKit's named curves or two control points.
public final class UICubicTimingParameters: UITimingCurveProvider {
    let curve: AnimationCurve
    public let animationCurve: UIView.AnimationCurve
    public let controlPoint1: CGPoint
    public let controlPoint2: CGPoint
    public let timingCurveType: UITimingCurveType

    /// UIKit's default curve, ease in and out.
    public convenience init() { self.init(animationCurve: .easeInOut) }

    public init(animationCurve curve: UIView.AnimationCurve) {
        self.curve = curve.animationCurve
        animationCurve = curve
        let points = Self.points(curve)
        controlPoint1 = points.0
        controlPoint2 = points.1
        timingCurveType = .builtin
    }

    public init(controlPoint1 point1: CGPoint, controlPoint2 point2: CGPoint) {
        curve = .cubic(Double(point1.x), Double(point1.y), Double(point2.x), Double(point2.y))
        animationCurve = .easeInOut
        controlPoint1 = point1
        controlPoint2 = point2
        timingCurveType = .cubic
    }

    /// An animation option's curve (`runningPropertyAnimator(withDuration:delay:options:…)`).
    convenience init(curve: AnimationCurve) {
        switch curve {
        case .easeIn: self.init(animationCurve: .easeIn)
        case .easeOut: self.init(animationCurve: .easeOut)
        case .linear: self.init(animationCurve: .linear)
        case .cubic(let x1, let y1, let x2, let y2): self.init(controlPoint1: CGPoint(x: x1, y: y1), controlPoint2: CGPoint(x: x2, y: y2))
        default: self.init(animationCurve: .easeInOut)
        }
    }

    public var cubicTimingParameters: UICubicTimingParameters? { self }
    public var springTimingParameters: UISpringTimingParameters? { nil }

    /// The control points of UIKit's named curves, as Core Animation's timing functions have them.
    private static func points(_ curve: UIView.AnimationCurve) -> (CGPoint, CGPoint) {
        switch curve {
        case .easeInOut: return (CGPoint(x: 0.42, y: 0), CGPoint(x: 0.58, y: 1))
        case .easeIn: return (CGPoint(x: 0.42, y: 0), CGPoint(x: 1, y: 1))
        case .easeOut: return (CGPoint(x: 0, y: 0), CGPoint(x: 0.58, y: 1))
        case .linear: return (CGPoint(x: 0, y: 0), CGPoint(x: 1, y: 1))
        }
    }
}

/// A damped spring's timing: a damping ratio over the animator's duration, or a spring of its own
/// (mass, stiffness and damping, or iOS 17's duration and bounce) whose settling time the
/// animator plays instead, as UIKit does.
public final class UISpringTimingParameters: UITimingCurveProvider {
    let curve: AnimationCurve
    public let initialVelocity: CGVector
    /// The spring's own terms, when it has them: they set how long the run lasts.
    let physics: (mass: Double, stiffness: Double, damping: Double)?

    /// A critically damped spring.
    public convenience init() { self.init(dampingRatio: 1, initialVelocity: .zero) }

    public convenience init(dampingRatio ratio: CGFloat) { self.init(dampingRatio: ratio, initialVelocity: .zero) }

    public init(dampingRatio ratio: CGFloat, initialVelocity velocity: CGVector) {
        curve = .spring(damping: Double(ratio), velocity: Double(velocity.dy))
        initialVelocity = velocity
        physics = nil
    }

    public init(mass: CGFloat, stiffness: CGFloat, damping: CGFloat, initialVelocity velocity: CGVector) {
        let critical = 2 * (Double(stiffness) * Double(mass)).squareRoot()
        curve = .spring(damping: critical > 0 ? min(1, Double(damping) / critical) : 1, velocity: Double(velocity.dy))
        initialVelocity = velocity
        physics = (Double(mass), Double(stiffness), Double(damping))
    }

    /// A spring that settles in about `duration` seconds (its perceptual duration), bouncing more
    /// as `bounce` goes from 0 to 1, in SwiftUI's terms.
    public init(duration: Double, bounce: CGFloat = 0, initialVelocity velocity: CGVector = .zero) {
        let ratio = bounce >= 0 ? 1 - Double(bounce) : 1 / (1 + Double(bounce))
        let omega = 2 * Double.pi / max(0.001, duration)
        curve = .spring(damping: min(1, ratio), velocity: Double(velocity.dy))
        initialVelocity = velocity
        physics = (1, omega * omega, 2 * ratio * omega)
    }

    public var timingCurveType: UITimingCurveType { .spring }
    public var cubicTimingParameters: UICubicTimingParameters? { nil }
    public var springTimingParameters: UISpringTimingParameters? { self }

    /// How long a spring of its own takes to come to rest (CASpringAnimation's settling time).
    @MainActor var settlingDuration: Double? {
        guard let physics else { return nil }
        let spring = CASpringAnimation(keyPath: nil)
        spring.mass = CGFloat(physics.mass)
        spring.stiffness = CGFloat(physics.stiffness)
        spring.damping = CGFloat(physics.damping)
        spring.initialVelocity = initialVelocity.dy
        return spring.settlingDuration
    }
}

/// What an animator does: start, pause, stop, finish and scrub, as UIKit's protocols name it.
@preconcurrency @MainActor
public protocol UIViewAnimating: AnyObject {
    var state: UIViewAnimatingState { get }
    var isRunning: Bool { get }
    var isReversed: Bool { get set }
    var fractionComplete: CGFloat { get set }
    func startAnimation()
    func startAnimation(afterDelay delay: Double)
    func pauseAnimation()
    func stopAnimation(_ withoutFinishing: Bool)
    func finishAnimation(at finalPosition: UIViewAnimatingPosition)
}

/// An animator that takes more animation blocks and completions while it exists.
@preconcurrency @MainActor
public protocol UIViewImplicitlyAnimating: UIViewAnimating {
    func addAnimations(_ animation: @escaping () -> Void, delayFactor: CGFloat)
    func addAnimations(_ animation: @escaping () -> Void)
    func addCompletion(_ completion: @escaping (UIViewAnimatingPosition) -> Void)
    func continueAnimation(withTimingParameters parameters: (any UITimingCurveProvider)?, durationFactor: CGFloat)
}

/// The animator's position at the end of a run, for completions.
public enum UIViewAnimatingPosition: Int, Sendable { case end = 0, start, current }
public enum UIViewAnimatingState: Int, Sendable { case inactive = 0, active, stopped }

/// A class that animates changes to views and allows the dynamic modification of those animations.
@preconcurrency @MainActor
open class UIViewPropertyAnimator: UIViewImplicitlyAnimating {
    public let duration: Double
    public private(set) var timingParameters: (any UITimingCurveProvider)?
    open var delay: Double = 0
    /// Whether the animated views take touches while it runs (false: touches pass them by).
    open var isUserInteractionEnabled = true { didSet { group?.blocksInteraction = !isUserInteractionEnabled } }
    /// Whether the app hit-tests the animated views itself: by default touches find them where
    /// they show mid-animation; when true, where their models are, as for any view.
    open var isManualHitTestingEnabled = false { didSet { group?.hitTestsPresentation = !isManualHitTestingEnabled } }
    open var isInterruptible = true
    open var scrubsLinearly = false
    open var pausesOnCompletion = false
    public private(set) var state: UIViewAnimatingState = .inactive
    public private(set) var isRunning = false

    private var animations: [() -> Void] = []
    private var completions: [(UIViewAnimatingPosition) -> Void] = []
    private var group: UIViewAnimationGroup?
    private var reversed = false

    public init(duration: Double, timingParameters parameters: any UITimingCurveProvider) {
        self.duration = duration
        timingParameters = parameters
    }

    public convenience init(duration: Double, curve: UIView.AnimationCurve, animations: (() -> Void)? = nil) {
        self.init(duration: duration, timingParameters: UICubicTimingParameters(animationCurve: curve))
        if let animations { addAnimations(animations) }
    }

    public convenience init(duration: Double, controlPoint1 point1: CGPoint, controlPoint2 point2: CGPoint, animations: (() -> Void)? = nil) {
        self.init(duration: duration, timingParameters: UICubicTimingParameters(controlPoint1: point1, controlPoint2: point2))
        if let animations { addAnimations(animations) }
    }

    public convenience init(duration: Double, dampingRatio ratio: CGFloat, animations: (() -> Void)? = nil) {
        self.init(duration: duration, timingParameters: UISpringTimingParameters(dampingRatio: ratio))
        if let animations { addAnimations(animations) }
    }

    /// An animator already running.
    public class func runningPropertyAnimator(withDuration duration: Double, delay: Double, options: UIView.AnimationOptions = [],
                                              animations: @escaping () -> Void, completion: ((UIViewAnimatingPosition) -> Void)? = nil) -> UIViewPropertyAnimator {
        let animator = UIViewPropertyAnimator(duration: duration, timingParameters: UICubicTimingParameters(curve: options.curve))
        animator.addAnimations(animations)
        if let completion { animator.addCompletion(completion) }
        animator.startAnimation(afterDelay: delay)
        return animator
    }

    open func addAnimations(_ animation: @escaping () -> Void) { addAnimations(animation, delayFactor: 0) }

    open func addAnimations(_ animation: @escaping () -> Void, delayFactor: CGFloat) {
        let factor = Double(min(1, max(0, delayFactor)))
        if factor > 0 { delayed.append((animation, factor)) } else { animations.append(animation) }
        // Added while running: the block joins the group from where it is, a delay factor
        // starting it that fraction of the remaining run later.
        if let group, state == .active {
            let start = group.fraction + factor * (1 - group.fraction)
            record(animation, into: group, from: start)
        }
    }
    /// Blocks added with a delay factor before the start: they begin that fraction of the way in.
    private var delayed: [(() -> Void, Double)] = []

    open func addCompletion(_ completion: @escaping (UIViewAnimatingPosition) -> Void) { completions.append(completion) }

    /// The linear fraction of the run played (0 at the start, 1 at the end); settable while
    /// paused, when `scrubsLinearly` shows the values without the curve until it runs again.
    open var fractionComplete: CGFloat {
        get { CGFloat(group?.fraction ?? 0) }
        set {
            if group == nil { makeGroup() }
            group?.setFraction(Double(newValue))
            group?.scrubsLinearly = scrubsLinearly && !isRunning
            UIKitScene.shared.setNeedsFrame()
        }
    }

    /// Reversing swaps the ends: the animation plays back to where it started.
    open var isReversed: Bool {
        get { reversed }
        set {
            guard newValue != reversed else { return }
            reversed = newValue
            group?.reverse()
            UIKitScene.shared.setNeedsFrame()
        }
    }

    open func startAnimation() { startAnimation(afterDelay: 0) }

    open func startAnimation(afterDelay delay: Double) {
        guard state != .stopped else { return }
        self.delay = delay
        if group == nil { makeGroup() }
        guard let group else { return }
        state = .active
        isRunning = true
        group.scrubsLinearly = false
        if !UIKitScene.shared.animationGroups.contains(where: { $0 === group }) { UIKitScene.shared.add(group) }
    }

    /// Continues a paused run with new timing (a spring with the finger's velocity, say) over
    /// `durationFactor` times the full duration (the remaining time when 0), from where it shows.
    open func continueAnimation(withTimingParameters parameters: (any UITimingCurveProvider)?, durationFactor: CGFloat) {
        guard state != .stopped else { return }
        if group == nil { makeGroup() }
        guard let group else { return }
        let remaining = durationFactor > 0 ? duration * Double(durationFactor) : max(0.001, duration * (1 - group.fraction))
        group.restart(curve: parameters?._curve ?? group.curve, duration: remaining)
        if let parameters { timingParameters = parameters }
        startAnimation()
    }

    /// Pausing keeps the presented values on screen; `startAnimation` resumes.
    open func pauseAnimation() {
        guard let group, isRunning else { return }
        isRunning = false
        state = .active
        UIKitScene.shared.animationGroups.removeAll { $0 === group }
    }

    /// Stopping ends the run: `withoutFinishing` leaves the views where the animation had them
    /// (the models take the presented values) and the animator can be finished later.
    open func stopAnimation(_ withoutFinishing: Bool) {
        guard let group else { state = .inactive; return }
        UIKitScene.shared.animationGroups.removeAll { $0 === group }
        isRunning = false
        group.applyPresentedToModels()
        group.removeFromLayers()
        if withoutFinishing {
            state = .stopped
        } else {
            state = .inactive
            self.group = nil
            let completions = self.completions
            self.completions = []
            for completion in completions { completion(.current) }
        }
    }

    /// Finishing a stopped animator puts the views at the start, the end or where they are and runs the completions.
    open func finishAnimation(at finalPosition: UIViewAnimatingPosition) {
        guard let group else { return }
        let previous = UIViewAnimationContext.disabled
        UIViewAnimationContext.disabled = true
        switch finalPosition {
        case .end: group.setFraction(1)
        case .start: group.setFraction(0)
        case .current: break
        }
        UIViewAnimationContext.disabled = previous
        if finalPosition != .current {
            for entry in group.entries { entry.layer?.animatingGroups.append(group) }
            group.applyPresentedToModels()
            group.removeFromLayers()
        }
        self.group = nil
        state = .inactive
        isRunning = false
        let completions = self.completions
        self.completions = []
        let position: UIViewAnimatingPosition = finalPosition == .current ? .current : (reversed ? (finalPosition == .end ? .start : .end) : finalPosition)
        for completion in completions { completion(position) }
        UIKitScene.shared.setNeedsFrame()
    }

    /// Runs the blocks inside a fresh group (the models take the end values; painting interpolates).
    private func makeGroup() {
        let curve = timingParameters?._curve ?? .easeInOut
        // A spring of its own (mass and stiffness, or duration and bounce) plays for as long as it
        // takes to settle, whatever duration the animator was given.
        let played = timingParameters?.springTimingParameters?.settlingDuration ?? duration
        let group = UIViewAnimationGroup(duration: played, delay: delay, curve: curve)
        group.completion = { [weak self] _ in self?.didFinish() }
        group.hitTestsPresentation = !isManualHitTestingEnabled
        group.blocksInteraction = !isUserInteractionEnabled
        for animation in animations { record(animation, into: group) }
        for (animation, factor) in delayed { record(animation, into: group, from: factor) }
        if reversed { group.reverse() }
        self.group = group
    }

    private func record(_ animation: () -> Void, into group: UIViewAnimationGroup, from start: Double = 0) {
        let outer = UIViewAnimationContext.current
        UIViewAnimationContext.current = group
        group.entryStart = start
        animation()
        group.entryStart = 0
        UIViewAnimationContext.current = outer
    }

    private func didFinish() {
        guard state == .active else { return }
        if pausesOnCompletion {
            isRunning = false
            return
        }
        state = .inactive
        isRunning = false
        group = nil
        let completions = self.completions
        self.completions = []
        for completion in completions { completion(reversed ? .start : .end) }
    }
}

extension UIView.AnimationCurve {
    var animationCurve: AnimationCurve {
        switch self {
        case .easeInOut: return .easeInOut
        case .easeIn: return .easeIn
        case .easeOut: return .easeOut
        case .linear: return .linear
        }
    }
}

extension CALayer {
    /// An animatable property's model value.
    func modelValue(_ property: AnimatableProperty) -> AnimatableValue {
        switch property {
        case .opacity: return .scalar(Double(opacity))
        case .position: return .point(position)
        case .bounds: return .rect(bounds)
        case .transform: return .layerTransform(transform)
        case .cornerRadius: return .scalar(Double(cornerRadius))
        case .borderWidth: return .scalar(Double(borderWidth))
        case .backgroundColor: return .color(backgroundColor.flatMap { RGBA(cgColor: $0) })
        case .borderColor: return .color(borderColor.flatMap { RGBA(cgColor: $0) })
        case .shadowOpacity: return .scalar(Double(shadowOpacity))
        case .strokeStart: return .scalar(Double((self as? CAShapeLayer)?.strokeStart ?? 0))
        case .strokeEnd: return .scalar(Double((self as? CAShapeLayer)?.strokeEnd ?? 1))
        case .lineWidth: return .scalar(Double((self as? CAShapeLayer)?.lineWidth ?? 1))
        case .fillColor: return .color((self as? CAShapeLayer)?.fillColor.flatMap { RGBA(cgColor: $0) })
        case .strokeColor: return .color((self as? CAShapeLayer)?.strokeColor.flatMap { RGBA(cgColor: $0) })
        case .path: return .path((self as? CAShapeLayer)?._path)
        case .shadowRadius: return .scalar(Double(shadowRadius))
        case .shadowOffset: return .point(CGPoint(x: shadowOffset.width, y: shadowOffset.height))
        case .shadowColor: return .color(shadowColor.flatMap { RGBA(cgColor: $0) })
        case .colors: return .colors(((self as? CAGradientLayer)?.colors ?? []).compactMap { RGBA(cgColor: $0) })
        case .locations: return .numbers((self as? CAGradientLayer)?.stops.map(\.location) ?? [])
        case .startPoint: return .point((self as? CAGradientLayer)?.startPoint ?? CGPoint(x: 0.5, y: 0))
        case .endPoint: return .point((self as? CAGradientLayer)?.endPoint ?? CGPoint(x: 0.5, y: 1))
        case .lineDashPhase: return .scalar(Double((self as? CAShapeLayer)?.lineDashPhase ?? 0))
        case .lineDashPattern: return .numbers(((self as? CAShapeLayer)?.lineDashPattern ?? []).map(\.doubleValue))
        case .miterLimit: return .scalar(Double((self as? CAShapeLayer)?.miterLimit ?? 10))
        case .zPosition: return .scalar(Double(zPosition))
        case .anchorPoint: return .point(anchorPoint)
        case .contentsRect: return .rect(contentsRect)
        case .shadowPath: return .path(_shadowPath)
        case .transitionProgress: return .scalar(1)
        case .instanceDelay: return .scalar((self as? CAReplicatorLayer)?.instanceDelay ?? 0)
        case .instanceTransform: return .layerTransform((self as? CAReplicatorLayer)?.instanceTransform ?? CATransform3DIdentity)
        case .instanceColor:
            return .color((self as? CAReplicatorLayer)?.instanceColor.flatMap { RGBA(cgColor: $0) } ?? RGBA(red: 1, green: 1, blue: 1))
        case .instanceRedOffset: return .scalar(Double((self as? CAReplicatorLayer)?.instanceRedOffset ?? 0))
        case .instanceGreenOffset: return .scalar(Double((self as? CAReplicatorLayer)?.instanceGreenOffset ?? 0))
        case .instanceBlueOffset: return .scalar(Double((self as? CAReplicatorLayer)?.instanceBlueOffset ?? 0))
        case .instanceAlphaOffset: return .scalar(Double((self as? CAReplicatorLayer)?.instanceAlphaOffset ?? 0))
        }
    }

    /// Writes an animatable property's value into the model.
    func apply(_ property: AnimatableProperty, _ value: AnimatableValue) {
        switch property {
        case .opacity: opacity = Float(value.scalar)
        case .position: position = value.point
        case .bounds: bounds = value.rect
        case .transform: transform = value.transform3D
        case .cornerRadius: cornerRadius = CGFloat(value.scalar)
        case .borderWidth: borderWidth = CGFloat(value.scalar)
        case .backgroundColor: backgroundColor = value.color.map { $0.cgColor }
        case .borderColor: borderColor = value.color.map { $0.cgColor }
        case .shadowOpacity: shadowOpacity = Float(value.scalar)
        case .strokeStart: (self as? CAShapeLayer)?.strokeStart = CGFloat(value.scalar)
        case .strokeEnd: (self as? CAShapeLayer)?.strokeEnd = CGFloat(value.scalar)
        case .lineWidth: (self as? CAShapeLayer)?.lineWidth = CGFloat(value.scalar)
        case .fillColor: (self as? CAShapeLayer)?.fillColor = value.color.map { $0.cgColor }
        case .strokeColor: (self as? CAShapeLayer)?.strokeColor = value.color.map { $0.cgColor }
        case .path: (self as? CAShapeLayer)?._path = value.pathValue
        case .shadowRadius: shadowRadius = CGFloat(value.scalar)
        case .shadowOffset: shadowOffset = CGSize(width: value.point.x, height: value.point.y)
        case .shadowColor: shadowColor = value.color.map { $0.cgColor }
        case .colors: (self as? CAGradientLayer)?.colors = value.colors.isEmpty ? nil : value.colors.map { $0.cgColor }
        case .locations: (self as? CAGradientLayer)?.locations = value.numbers.isEmpty ? nil : value.numbers
        case .startPoint: (self as? CAGradientLayer)?.startPoint = value.point
        case .endPoint: (self as? CAGradientLayer)?.endPoint = value.point
        case .lineDashPhase: (self as? CAShapeLayer)?.lineDashPhase = CGFloat(value.scalar)
        case .lineDashPattern:
            let lengths = value.numbers
            (self as? CAShapeLayer)?.lineDashPattern = lengths.isEmpty ? nil : lengths.map { NSNumber(value: $0) }
        case .miterLimit: (self as? CAShapeLayer)?.miterLimit = CGFloat(value.scalar)
        case .zPosition: zPosition = CGFloat(value.scalar)
        case .anchorPoint: anchorPoint = value.point
        case .contentsRect: contentsRect = value.rect
        case .shadowPath: _shadowPath = value.pathValue
        case .transitionProgress: break
        case .instanceDelay: (self as? CAReplicatorLayer)?.instanceDelay = value.scalar
        case .instanceTransform: (self as? CAReplicatorLayer)?.instanceTransform = value.transform3D
        case .instanceColor: (self as? CAReplicatorLayer)?.instanceColor = value.color.map { $0.cgColor }
        case .instanceRedOffset: (self as? CAReplicatorLayer)?.instanceRedOffset = Float(value.scalar)
        case .instanceGreenOffset: (self as? CAReplicatorLayer)?.instanceGreenOffset = Float(value.scalar)
        case .instanceBlueOffset: (self as? CAReplicatorLayer)?.instanceBlueOffset = Float(value.scalar)
        case .instanceAlphaOffset: (self as? CAReplicatorLayer)?.instanceAlphaOffset = Float(value.scalar)
        }
    }
}
