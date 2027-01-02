// Core Animation's explicit animations and transactions (Docs/elements/UIKit/Animation.md):
// `CABasicAnimation` / `CAKeyframeAnimation` added to a layer drive its presented value over
// the scene's animation groups without touching the model (removed on completion unless the
// fill mode keeps them); `CATransaction` groups a standalone layer's implicit property
// animations (0.25 s by default), disables them, and runs a completion block.
#if os(WASI)
import WebFoundation   // NSNumber (the spline's tension, continuity and bias values)
#else
import Foundation
#endif

/// A timing function: the named curves or a cubic bezier's control points.
public final class CAMediaTimingFunction: @unchecked Sendable {
    public let curve: AnimationCurveBox

    public init(name: CAMediaTimingFunctionName) {
        switch name.rawValue {
        case "linear": curve = AnimationCurveBox(.linear)
        case "easeIn": curve = AnimationCurveBox(.easeIn)
        case "easeOut": curve = AnimationCurveBox(.easeOut)
        case "easeInEaseOut": curve = AnimationCurveBox(.easeInOut)
        default: curve = AnimationCurveBox(.cubic(0.25, 0.1, 0.25, 1))
        }
    }

    public init(controlPoints c1x: Float, _ c1y: Float, _ c2x: Float, _ c2y: Float) {
        curve = AnimationCurveBox(.cubic(Double(c1x), Double(c1y), Double(c2x), Double(c2y)))
    }

    /// One of the curve's four control points as x and y: 0 is (0, 0), 1 and 2 are the
    /// bezier's own, 3 is (1, 1). The named curves give the points CSS's keywords use.
    public func getControlPoint(at idx: Int, values ptr: UnsafeMutablePointer<Float>) {
        let (c1x, c1y, c2x, c2y): (Double, Double, Double, Double)
        switch curve.curve {
        case .linear: (c1x, c1y, c2x, c2y) = (0, 0, 1, 1)
        case .easeIn: (c1x, c1y, c2x, c2y) = (0.42, 0, 1, 1)
        case .easeOut: (c1x, c1y, c2x, c2y) = (0, 0, 0.58, 1)
        case .easeInOut: (c1x, c1y, c2x, c2y) = (0.42, 0, 0.58, 1)
        case .cubic(let a, let b, let c, let d): (c1x, c1y, c2x, c2y) = (a, b, c, d)
        default: (c1x, c1y, c2x, c2y) = (0.25, 0.1, 0.25, 1)
        }
        let point: (Double, Double)
        switch idx {
        case ...0: point = (0, 0)
        case 1: point = (c1x, c1y)
        case 2: point = (c2x, c2y)
        default: point = (1, 1)
        }
        ptr[0] = Float(point.0)
        ptr[1] = Float(point.1)
    }
}

/// The curve behind a timing function (the enum stays internal).
public final class AnimationCurveBox: @unchecked Sendable {
    let curve: AnimationCurve
    init(_ curve: AnimationCurve) { self.curve = curve }
}

public struct CAMediaTimingFunctionName: Hashable, Sendable, RawRepresentable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let linear = CAMediaTimingFunctionName(rawValue: "linear")
    public static let easeIn = CAMediaTimingFunctionName(rawValue: "easeIn")
    public static let easeOut = CAMediaTimingFunctionName(rawValue: "easeOut")
    public static let easeInEaseOut = CAMediaTimingFunctionName(rawValue: "easeInEaseOut")
    public static let `default` = CAMediaTimingFunctionName(rawValue: "default")
}

public struct CAMediaTimingFillMode: Hashable, Sendable, RawRepresentable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let forwards = CAMediaTimingFillMode(rawValue: "forwards")
    public static let backwards = CAMediaTimingFillMode(rawValue: "backwards")
    public static let both = CAMediaTimingFillMode(rawValue: "both")
    public static let removed = CAMediaTimingFillMode(rawValue: "removed")
}

/// The methods an animation's delegate implements.
@preconcurrency @MainActor
public protocol CAAnimationDelegate: AnyObject {
    func animationDidStart(_ anim: CAAnimation)
    func animationDidStop(_ anim: CAAnimation, finished flag: Bool)
}

extension CAAnimationDelegate {
    public func animationDidStart(_ anim: CAAnimation) {}
    public func animationDidStop(_ anim: CAAnimation, finished flag: Bool) {}
}

/// The transaction properties `CATransaction.value(forKey:)` names.
public let kCATransactionAnimationDuration = "animationDuration"
public let kCATransactionDisableActions = "disableActions"
public let kCATransactionAnimationTimingFunction = "animationTimingFunction"
public let kCATransactionCompletionBlock = "completionBlock"

/// The timing an animation has: when it starts, how long and how fast it runs, how often it
/// repeats and what it shows outside its time.
@preconcurrency @MainActor
public protocol CAMediaTiming: AnyObject {
    var beginTime: Double { get set }
    var duration: Double { get set }
    var speed: Float { get set }
    var timeOffset: Double { get set }
    var repeatCount: Float { get set }
    var repeatDuration: Double { get set }
    var autoreverses: Bool { get set }
    var fillMode: CAMediaTimingFillMode { get set }
}

/// The abstract superclass for animations.
@preconcurrency @MainActor
open class CAAnimation: CAMediaTiming {
    open var duration: Double = 0.25
    open var beginTime: Double = 0
    open var timingFunction: CAMediaTimingFunction?
    open var isRemovedOnCompletion = true
    open var fillMode: CAMediaTimingFillMode = .removed
    open var repeatCount: Float = 0
    open var repeatDuration: Double = 0
    open var autoreverses = false
    open var speed: Float = 1
    open var timeOffset: Double = 0
    /// The delegate, held strongly as Core Animation holds it: an app can hand an animation a
    /// delegate it keeps nowhere else.
    open var delegate: (any CAAnimationDelegate)?
    /// The values set by key-value coding under keys that aren't the animation's properties:
    /// apps tag an animation this way to tell it apart in the delegate.
    var _keyedValues: [String: Any] = [:]
    /// The frame rates the animation would like: kept, as a page draws at the display's rate.
    open var preferredFrameRateRange: CAFrameRateRange = .default

    public init() {}

    // MARK: Key-value coding and copies

    /// The value for `key`: a timing property by its name, else what `setValue(_:forKey:)` set,
    /// else the class's `defaultValue(forKey:)`.
    open func value(forKey key: String) -> Any? {
        if let value = _timingValue(forKey: key) { return value }
        return _keyedValues[key] ?? Self.defaultValue(forKey: key)
    }

    /// Sets a timing property by its name, or keeps any other value under its key.
    open func setValue(_ value: Any?, forKey key: String) {
        if _setTimingValue(value, forKey: key) { return }
        _keyedValues[key] = value
    }

    /// The value a key has before anything sets it: Core Animation's defaults for the timing
    /// properties, nil for the rest.
    open class func defaultValue(forKey key: String) -> Any? {
        switch key {
        case "duration": return 0.0
        case "speed": return Float(1)
        case "removedOnCompletion": return true
        default: return nil
        }
    }

    /// Whether an archive of the animation keeps the value for `key`: every value, as Core
    /// Animation's default.
    open func shouldArchiveValue(forKey key: String) -> Bool { true }

    /// A new animation of the same class with the same settings, delegate and keyed values, as
    /// Core Animation's copy. `CALayer.add(_:forKey:)` adds such a copy.
    open func copy() -> Any {
        let copy = _blankCopy()
        copy._takeSettings(from: self)
        return copy
    }

    /// An animation of this class with nothing set; each class makes its own.
    func _blankCopy() -> CAAnimation { CAAnimation() }

    /// Takes `other`'s settings; each class takes its own after its superclass's.
    func _takeSettings(from other: CAAnimation) {
        duration = other.duration
        beginTime = other.beginTime
        timingFunction = other.timingFunction
        isRemovedOnCompletion = other.isRemovedOnCompletion
        fillMode = other.fillMode
        repeatCount = other.repeatCount
        repeatDuration = other.repeatDuration
        autoreverses = other.autoreverses
        speed = other.speed
        timeOffset = other.timeOffset
        delegate = other.delegate
        _keyedValues = other._keyedValues
        preferredFrameRateRange = other.preferredFrameRateRange
    }

    func _timingValue(forKey key: String) -> Any? {
        switch key {
        case "duration": return duration
        case "beginTime": return beginTime
        case "timingFunction": return timingFunction
        case "removedOnCompletion": return isRemovedOnCompletion
        case "fillMode": return fillMode.rawValue
        case "repeatCount": return repeatCount
        case "repeatDuration": return repeatDuration
        case "autoreverses": return autoreverses
        case "speed": return speed
        case "timeOffset": return timeOffset
        case "delegate": return delegate
        default: return nil
        }
    }

    func _setTimingValue(_ value: Any?, forKey key: String) -> Bool {
        func number() -> Double? { (value as? Double) ?? (value as? Float).map(Double.init) ?? (value as? Int).map(Double.init) ?? (value as? NSNumber)?.doubleValue }
        switch key {
        case "duration": duration = number() ?? 0
        case "beginTime": beginTime = number() ?? 0
        case "timingFunction": timingFunction = value as? CAMediaTimingFunction
        case "removedOnCompletion": isRemovedOnCompletion = (value as? Bool) ?? (value as? NSNumber)?.boolValue ?? true
        case "fillMode": fillMode = ((value as? String) ?? (value as? CAMediaTimingFillMode)?.rawValue).map { CAMediaTimingFillMode(rawValue: $0) } ?? .removed
        case "repeatCount": repeatCount = Float(number() ?? 0)
        case "repeatDuration": repeatDuration = number() ?? 0
        case "autoreverses": autoreverses = (value as? Bool) ?? (value as? NSNumber)?.boolValue ?? false
        case "speed": speed = Float(number() ?? 1)
        case "timeOffset": timeOffset = number() ?? 0
        case "delegate": delegate = value as? any CAAnimationDelegate
        default: return false
        }
        return true
    }

    /// The group that plays this animation on `layer` (nil when nothing animates). A beginTime
    /// is in the layer's local time (CACurrentMediaTime()'s, until the layer's own clock is
    /// changed): one ahead delays the start, one passed starts part way through, and 0 starts
    /// now. A speed above 0 plays it that many times as fast; a speed of 0 holds it at its
    /// `timeOffset` for as long as it stays on the layer. A timeOffset starts the run that far
    /// in, wrapping round to the start for the rest of its length. A negative speed runs the
    /// animation's own time backwards from its `timeOffset` at that rate: a speed of -1 with a
    /// timeOffset of the duration plays it in reverse, and it ends when it reaches the start
    /// (at once with no timeOffset), holding the start values only when it fills backwards and
    /// stays on the layer.
    func makeGroup(for layer: CALayer) -> UIViewAnimationGroup? {
        let entries = self.entries(for: layer, window: 0...1)
        guard !entries.isEmpty else { return nil }
        let frozen = speed == 0
        let rate = speed != 0 ? abs(Double(speed)) : 1
        // Only a beginTime of 0 means now. A negative one is a time like any other: early in
        // the page's life the media clock is still small, so a stagger written as
        // CACurrentMediaTime() - 0.25 can come out below zero and still starts part way.
        let begin = beginTime != 0 && !frozen ? beginTime - layer.convertTime(layerMediaTime(), from: nil) : 0
        let group = UIViewAnimationGroup(duration: duration / rate, delay: max(0, begin), curve: curve)
        configure(group)
        if speed < 0 {
            group.playsBackwards = true
            group.fillsForwards = fillMode == .forwards || fillMode == .both
            group.retainsFinalValue = !isRemovedOnCompletion && (fillMode == .backwards || fillMode == .both)
        }
        group.isFrozen = frozen
        group.timeOffset = timeOffset / rate
        if begin < 0 { group.start(after: -begin) }
        for entry in entries { group.add(entry) }
        return group
    }

    /// The entries this animation contributes, timed within `window` (its share of a group's cycle).
    func entries(for layer: CALayer, window: ClosedRange<Double>) -> [UIViewAnimationGroup.Entry] { [] }

    /// The curve: the timing function's, else Core Animation's default.
    var curve: AnimationCurve { timingFunction?.curve.curve ?? .cubic(0.25, 0.1, 0.25, 1) }

    func configure(_ group: UIViewAnimationGroup) {
        group.repeatCount = repeatCount > 0 ? Double(repeatCount) : 1
        if repeatDuration > 0, duration > 0 { group.repeatCount = repeatDuration / duration }
        group.autoreverses = autoreverses
        group.retainsFinalValue = !isRemovedOnCompletion && (fillMode == .forwards || fillMode == .both)
        group.fillsBackwards = fillMode == .backwards || fillMode == .both
    }
}

/// An animation of one of a layer's properties, named by key path.
@preconcurrency @MainActor
open class CAPropertyAnimation: CAAnimation {
    open var keyPath: String?
    open var isAdditive = false
    open var isCumulative = false
    /// Turns a `transform` animation's numbers into its transform (CAValueFunction.swift).
    open var valueFunction: CAValueFunction?

    public init(keyPath path: String?) {
        keyPath = path
        super.init()
    }

    /// An animation of no key path yet (`CABasicAnimation()`, as with Core Animation's `init`).
    public override convenience init() { self.init(keyPath: nil) }

    override func _blankCopy() -> CAAnimation { CAPropertyAnimation(keyPath: nil) }
    override func _takeSettings(from other: CAAnimation) {
        super._takeSettings(from: other)
        guard let other = other as? CAPropertyAnimation else { return }
        keyPath = other.keyPath
        isAdditive = other.isAdditive
        isCumulative = other.isCumulative
        valueFunction = other.valueFunction
    }
    override func _timingValue(forKey key: String) -> Any? {
        switch key {
        case "keyPath": return keyPath
        case "additive": return isAdditive
        case "cumulative": return isCumulative
        case "valueFunction": return valueFunction
        default: return super._timingValue(forKey: key)
        }
    }
    override func _setTimingValue(_ value: Any?, forKey key: String) -> Bool {
        switch key {
        case "keyPath": keyPath = value as? String
        case "additive": isAdditive = (value as? Bool) ?? false
        case "cumulative": isCumulative = (value as? Bool) ?? false
        case "valueFunction": valueFunction = value as? CAValueFunction
        default: return super._setTimingValue(value, forKey: key)
        }
        return true
    }

    /// Whether the value function makes this animation's values.
    func usesValueFunction(_ property: LayerKeyPath) -> Bool {
        valueFunction != nil && property.property == .transform && property.component == .whole
    }

    /// An animation value as the property's: through the value function when there is one.
    @MainActor func animationValue(_ any: Any, _ property: LayerKeyPath, model: AnimatableValue) -> AnimatableValue? {
        if usesValueFunction(property), let valueFunction {
            return valueFunction.transform(from: any).map { .transform3D($0) }
        }
        return property.value(from: any, model: model)
    }

    /// A value the animation wasn't given (the model's or the presented transform) split into
    /// its parts when a value function makes the others, so they interpolate part by part.
    func defaultValue(_ value: AnimatableValue, _ property: LayerKeyPath) -> AnimatableValue {
        guard usesValueFunction(property), let transform = value.layerTransform else { return value }
        return .transform3D(LayerTransform.decomposing(transform.matrix))
    }
}

/// An animation from one value to another.
@preconcurrency @MainActor
open class CABasicAnimation: CAPropertyAnimation {
    open var fromValue: Any?
    open var toValue: Any?
    open var byValue: Any?

    override func _blankCopy() -> CAAnimation { CABasicAnimation(keyPath: nil) }
    override func _takeSettings(from other: CAAnimation) {
        super._takeSettings(from: other)
        guard let other = other as? CABasicAnimation else { return }
        fromValue = other.fromValue
        toValue = other.toValue
        byValue = other.byValue
    }
    override func _timingValue(forKey key: String) -> Any? {
        switch key {
        case "fromValue": return fromValue
        case "toValue": return toValue
        case "byValue": return byValue
        default: return super._timingValue(forKey: key)
        }
    }
    override func _setTimingValue(_ value: Any?, forKey key: String) -> Bool {
        switch key {
        case "fromValue": fromValue = value
        case "toValue": toValue = value
        case "byValue": byValue = value
        default: return super._setTimingValue(value, forKey: key)
        }
        return true
    }

    override func entries(for layer: CALayer, window: ClosedRange<Double>) -> [UIViewAnimationGroup.Entry] {
        // Run as a layer's action, one naming no key path animates the action's key.
        guard let keyPath = keyPath ?? CALayer.actionKey(for: layer), let property = LayerKeyPath(keyPath) else { return [] }
        let model = property.value(of: layer)
        // Additive: the values are deltas from zero added to the model while it plays.
        let zero = model.zero
        // With no start of its own it starts from what shows now, or, run as an action, from
        // what showed before the change.
        let shown = property.component == .whole ? CALayer.actionStart(for: layer, property.property) ?? property.current(of: layer) : property.current(of: layer)
        let from = fromValue.flatMap { animationValue($0, property, model: isAdditive ? zero : model) }
            ?? defaultValue(isAdditive ? zero : shown, property)
        var to = toValue.flatMap { animationValue($0, property, model: isAdditive ? zero : model) }
            ?? defaultValue(isAdditive ? zero : model, property)
        // A byValue is a change, so it is read against nothing (a position.x change keeps no y).
        if toValue == nil, let by = byValue.flatMap({ animationValue($0, property, model: zero) }) { to = from.adding(by) }
        var entry = UIViewAnimationGroup.Entry(layer: layer, property: property.property, from: from, to: to)
        entry.start = window.lowerBound
        entry.end = window.upperBound
        entry.curve = window == 0...1 ? nil : curve
        entry.additive = isAdditive
        entry.cumulative = isCumulative
        return [entry]
    }
}

/// A basic animation that eases with a damped spring: `mass`, `stiffness` and `damping` give
/// the spring's damping ratio, `settlingDuration` how long it takes to come to rest, and the
/// presented value follows that spring over the animation's `duration` (set it to
/// `settlingDuration` for the spring's own length, as apps do). iOS 17's
/// `init(perceptualDuration:bounce:)` sets the stiffness and damping from SwiftUI's terms.
@preconcurrency @MainActor
open class CASpringAnimation: CABasicAnimation {
    open var mass: CGFloat = 1
    open var stiffness: CGFloat = 100
    open var damping: CGFloat = 10
    open var initialVelocity: CGFloat = 0
    open var allowsOverdamping = false

    public override init(keyPath path: String?) { super.init(keyPath: path) }

    override func _blankCopy() -> CAAnimation { CASpringAnimation(keyPath: nil) }
    override func _takeSettings(from other: CAAnimation) {
        super._takeSettings(from: other)
        guard let other = other as? CASpringAnimation else { return }
        mass = other.mass
        stiffness = other.stiffness
        damping = other.damping
        initialVelocity = other.initialVelocity
        allowsOverdamping = other.allowsOverdamping
    }

    /// A spring that settles in about `perceptualDuration` seconds, bouncing more as `bounce`
    /// goes from 0 to 1 (negative values overdamp).
    public convenience init(perceptualDuration: Double, bounce: Double) {
        self.init(keyPath: nil)
        let duration = max(0.001, perceptualDuration)
        let ratio = bounce >= 0 ? 1 - bounce : 1 / (1 + bounce)
        let omega = 2 * Double.pi / duration
        mass = 1
        stiffness = CGFloat(omega * omega)
        damping = CGFloat(2 * ratio * omega)
        allowsOverdamping = bounce < 0
        self.duration = settlingDuration
    }

    /// The spring's damping ratio: 1 is critically damped, less bounces.
    var dampingRatio: Double {
        let critical = 2 * (Double(stiffness) * Double(mass)).squareRoot()
        guard critical > 0 else { return 1 }
        let ratio = Double(damping) / critical
        return allowsOverdamping ? ratio : min(1, ratio)
    }

    /// The perceptual duration: one period of the undamped spring.
    public var perceptualDuration: Double {
        guard stiffness > 0, mass > 0 else { return 0 }
        return 2 * Double.pi / (Double(stiffness) / Double(mass)).squareRoot()
    }

    /// The bounce in SwiftUI's terms (1 − the damping ratio, or the overdamped equivalent).
    public var bounce: Double {
        let ratio = dampingRatio
        return ratio <= 1 ? 1 - ratio : 1 / ratio - 1
    }

    /// The time until the spring comes within a thousandth of its target, from its mass,
    /// stiffness, damping and initial velocity (issue 1070).
    open var settlingDuration: Double {
        guard stiffness > 0, mass > 0 else { return 0 }
        let omega = (Double(stiffness) / Double(mass)).squareRoot()
        let zeta = max(0.01, dampingRatio)
        // The envelope e^(−ζω t) (or the slow root's decay when overdamped) reaches 0.001 for a
        // spring let go at rest; a starting velocity changes how far the motion swings, and so
        // the time its swing takes to shrink within the thousandth.
        let rate = zeta <= 1 ? zeta * omega : omega * (zeta - (zeta * zeta - 1).squareRoot())
        let atRest = -_log(0.001) / max(0.0001, rate)
        let velocity = Double(initialVelocity)
        guard velocity != 0 else { return atRest }
        if zeta < 0.999 {
            // Underdamped: the displacement from the target is e^(−ζω t) (A cos ω_d t + B sin ω_d t)
            // with A = −1 and B = (v − ζω) / ω_d (a velocity towards the target is positive), so its
            // envelope's height is √(A² + B²): the time moves by the log of the heights' ratio.
            let damped = omega * (1 - zeta * zeta).squareRoot()
            func height(_ v: Double) -> Double { (1 + ((v - zeta * omega) / damped) * ((v - zeta * omega) / damped)).squareRoot() }
            return max(0, atRest + _log(height(velocity) / height(0)) / rate)
        }
        // Critically or over-damped: no swing to take an envelope of, so the last time the motion
        // is a thousandth or more from the target is found on its curve, with and without the
        // velocity, and the time moves by the difference.
        let last = Self.lastTimeOutside(0.001, omega: omega, zeta: zeta, velocity: velocity, near: atRest)
        let still = Self.lastTimeOutside(0.001, omega: omega, zeta: zeta, velocity: 0, near: atRest)
        return max(0, atRest + last - still)
    }

    /// The last time a critically or over-damped spring let go one distance from its target at
    /// `velocity` (distances a second, positive towards the target) is `epsilon` or more from it.
    private static func lastTimeOutside(_ epsilon: Double, omega: Double, zeta: Double, velocity: Double, near guess: Double) -> Double {
        func displacement(_ t: Double) -> Double {
            if zeta < 1.001 {
                // (A + B t) e^(−ω t) with A = −1, B = v − ω.
                return (-1 + (velocity - omega) * t) * _exp(-omega * t)
            }
            let root = (zeta * zeta - 1).squareRoot()
            let r1 = -omega * (zeta - root), r2 = -omega * (zeta + root)
            // C1 e^(r1 t) + C2 e^(r2 t) with C1 + C2 = −1 and r1 C1 + r2 C2 = v.
            let c1 = (velocity + r2) / (r1 - r2), c2 = -1 - c1
            return c1 * _exp(r1 * t) + c2 * _exp(r2 * t)
        }
        // Far enough out that the tail has fallen inside: the curve's tail only falls.
        var end = max(guess, 0.01)
        var doublings = 0
        while abs(displacement(end)) >= epsilon / 2, doublings < 40 { end *= 2; doublings += 1 }
        let steps = 4000
        let step = end / Double(steps)
        var index = steps
        while index > 0, abs(displacement(Double(index) * step)) < epsilon { index -= 1 }
        guard index > 0 else { return 0 }
        // Narrow the crossing between the last step outside and the next one inside.
        var low = Double(index) * step, high = low + step
        for _ in 0..<40 {
            let middle = (low + high) / 2
            if abs(displacement(middle)) >= epsilon { low = middle } else { high = middle }
        }
        return low
    }

    override var curve: AnimationCurve {
        .spring(damping: dampingRatio, velocity: Double(initialVelocity) * max(0, duration))
    }
}

/// How a keyframe animation moves between its keyframes.
public struct CAAnimationCalculationMode: Hashable, Sendable, RawRepresentable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let linear = CAAnimationCalculationMode(rawValue: "linear")
    public static let discrete = CAAnimationCalculationMode(rawValue: "discrete")
    public static let paced = CAAnimationCalculationMode(rawValue: "paced")
    public static let cubic = CAAnimationCalculationMode(rawValue: "cubic")
    public static let cubicPaced = CAAnimationCalculationMode(rawValue: "cubicPaced")
}

/// Whether a layer moving along a keyframe path turns to follow it.
public struct CAAnimationRotationMode: Hashable, Sendable, RawRepresentable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let rotateAuto = CAAnimationRotationMode(rawValue: "auto")
    public static let rotateAutoReverse = CAAnimationRotationMode(rawValue: "autoReverse")
}

/// An animation through a series of values at `keyTimes` (evenly spread without any),
/// interpolated piecewise (`calculationMode` linear and cubic; discrete holds each value; paced
/// spreads the time by distance). A `path` moves a point property (`position`) along it, each
/// segment taking an equal share of the time (by length when paced), curves sampled along
/// their parameter; `rotationMode` turns the layer to the path's direction.
@preconcurrency @MainActor
open class CAKeyframeAnimation: CAPropertyAnimation {
    open var values: [Any]?
    open var keyTimes: [Double]?
    /// The path `position` follows, a CoreGraphics path as on iOS (`UIBezierPath.cgPath`).
    open var path: CGPath? {
        get { _path?.cgPath }
        set { _path = newValue.map { Path($0) } }
    }
    var _path: Path?
    open var calculationMode: CAAnimationCalculationMode = .linear
    open var rotationMode: CAAnimationRotationMode?
    /// Each span's timing function, from one keyframe to the next (ignored when paced, as in
    /// Core Animation); the animation's own timingFunction maps the whole track's time.
    open var timingFunctions: [CAMediaTimingFunction]?
    /// The cubic modes' spline: each keyframe's tension, continuity and bias (none: zero).
    open var tensionValues: [NSNumber]?
    open var continuityValues: [NSNumber]?
    open var biasValues: [NSNumber]?

    override func _blankCopy() -> CAAnimation { CAKeyframeAnimation(keyPath: nil) }
    override func _takeSettings(from other: CAAnimation) {
        super._takeSettings(from: other)
        guard let other = other as? CAKeyframeAnimation else { return }
        values = other.values
        keyTimes = other.keyTimes
        _path = other._path
        calculationMode = other.calculationMode
        rotationMode = other.rotationMode
        timingFunctions = other.timingFunctions
        tensionValues = other.tensionValues
        continuityValues = other.continuityValues
        biasValues = other.biasValues
    }

    var paced: Bool { calculationMode == .paced || calculationMode == .cubicPaced }

    override func entries(for layer: CALayer, window: ClosedRange<Double>) -> [UIViewAnimationGroup.Entry] {
        guard let keyPath = keyPath ?? CALayer.actionKey(for: layer), let property = LayerKeyPath(keyPath) else { return [] }
        let model = property.value(of: layer)
        let base = isAdditive ? model.zero : model
        if let path = _path, property.property == .position, property.component == .whole,
           let track = Self.track(path, keyTimes: keyTimes, paced: paced, endpointsOnly: calculationMode == .discrete), !track.isEmpty {
            var entries = [entry(layer: layer, property: property.property, window: window,
                                 keyframes: track.map { ($0.time, AnimatableValue.point($0.point)) })]
            if let rotationMode, let turn = LayerKeyPath("transform.rotation") {
                let reverse = rotationMode == .rotateAutoReverse ? Double.pi : 0
                let transform = turn.value(of: layer)
                let angles = track.compactMap { sample in turn.value(from: sample.angle + reverse, model: transform).map { (sample.time, $0) } }
                if !angles.isEmpty {
                    var spin = entry(layer: layer, property: turn.property, window: window, keyframes: angles)
                    spin.additive = false
                    entries.append(spin)
                }
            }
            return entries
        }
        guard let values, !values.isEmpty else { return [] }
        let converted = values.compactMap { animationValue($0, property, model: base) }
        guard !converted.isEmpty else { return [] }
        let times: [Double]
        if keyTimes?.count == converted.count, !paced {
            times = keyTimes!
        } else if paced, let spread = Self.pacedTimes(converted) {
            times = spread
        } else {
            times = converted.indices.map { converted.count > 1 ? Double($0) / Double(converted.count - 1) : 0 }
        }
        var keyed = entry(layer: layer, property: property.property, window: window, keyframes: Array(zip(times, converted)))
        // The spans and the spline run from one given value to the next, which a path's
        // samples are not.
        if !paced { keyed.spanCurves = timingFunctions?.map(\.curve.curve) }
        if calculationMode == .cubic || calculationMode == .cubicPaced {
            keyed.spline = KeyframeSpline(tension: tensionValues?.map { $0.doubleValue } ?? [],
                                          continuity: continuityValues?.map { $0.doubleValue } ?? [],
                                          bias: biasValues?.map { $0.doubleValue } ?? [])
        }
        return [keyed]
    }

    private func entry(layer: CALayer, property: AnimatableProperty, window: ClosedRange<Double>, keyframes: [(Double, AnimatableValue)]) -> UIViewAnimationGroup.Entry {
        var entry = UIViewAnimationGroup.Entry(layer: layer, property: property, from: keyframes[0].1, to: keyframes[keyframes.count - 1].1)
        entry.start = window.lowerBound
        entry.end = window.upperBound
        entry.curve = window == 0...1 ? nil : curve
        entry.keyframes = keyframes
        entry.discrete = calculationMode == .discrete
        entry.additive = isAdditive
        entry.cumulative = isCumulative
        entry.keyframeCurve = timingFunction?.curve.curve
        return entry
    }

    /// Key times spread by the distance between successive values (numbers and points); nil
    /// for values without a distance or of no length.
    static func pacedTimes(_ values: [AnimatableValue]) -> [Double]? {
        guard values.count > 1 else { return values.isEmpty ? nil : [0] }
        var lengths: [Double] = [0]
        for index in 1..<values.count {
            let step: Double
            switch (values[index - 1], values[index]) {
            case (.scalar(let a), .scalar(let b)): step = abs(b - a)
            case (.point(let a), .point(let b)): step = distance(a, b)
            default: return nil
            }
            lengths.append(lengths[index - 1] + step)
        }
        guard let total = lengths.last, total > 0 else { return nil }
        return lengths.map { $0 / total }
    }

    /// The straight-line distance between two points.
    static func distance(_ a: CGPoint, _ b: CGPoint) -> Double {
        let dx = Double(b.x - a.x), dy = Double(b.y - a.y)
        return (dx * dx + dy * dy).squareRoot()
    }

    /// A sample along a keyframe path: when it is reached, where, and the path's direction there.
    struct PathSample { var time: Double; var point: CGPoint; var angle: Double }

    /// Curves are followed through this many points.
    static let curveSteps = 16

    /// The path as timed samples: each segment (line, curve, or a subpath's close) takes an equal
    /// share of the time, or the share of the given key times (one per segment end, the start
    /// included), or its share of the length when `paced`. Nil for a path with no segment.
    /// `endpointsOnly` keeps just each segment's ends (the discrete mode, which jumps from one
    /// segment end to the next and never shows a point inside a curve; issue 1093).
    static func track(_ path: Path, keyTimes: [Double]?, paced: Bool, endpointsOnly: Bool = false) -> [PathSample]? {
        // Each segment as its points, the segment's start first.
        var segments: [[CGPoint]] = []
        var current: CGPoint?
        var subpathStart: CGPoint?
        var origin: CGPoint?
        func bezier(_ points: (CGFloat) -> CGPoint) -> [CGPoint] { (0...curveSteps).map { points(CGFloat($0) / CGFloat(curveSteps)) } }
        for element in path.elements {
            switch element {
            case .move(let to):
                current = to; subpathStart = to
                if origin == nil { origin = to }
            case .line(let to):
                let from = current ?? to
                segments.append([from, to]); current = to
            case .quadCurve(let to, let c):
                let p0 = current ?? to
                segments.append(bezier { t in
                    let u = 1 - t
                    return CGPoint(x: u * u * p0.x + 2 * u * t * c.x + t * t * to.x, y: u * u * p0.y + 2 * u * t * c.y + t * t * to.y)
                })
                current = to
            case .curve(let to, let c1, let c2):
                let p0 = current ?? to
                segments.append(bezier { t in
                    let u = 1 - t
                    let a = u * u * u, b = 3 * u * u * t, c = 3 * u * t * t, d = t * t * t
                    return CGPoint(x: a * p0.x + b * c1.x + c * c2.x + d * to.x, y: a * p0.y + b * c1.y + c * c2.y + d * to.y)
                })
                current = to
            case .closeSubpath:
                if let from = current, let to = subpathStart, from != to { segments.append([from, to]) }
                current = subpathStart
            }
        }
        guard !segments.isEmpty else { return nil }
        func length(_ points: [CGPoint]) -> Double {
            zip(points, points.dropFirst()).reduce(0) { $0 + distance($1.0, $1.1) }
        }
        let total = segments.reduce(0) { $0 + length($1) }
        // The time each segment starts and ends.
        var bounds: [Double]
        if paced, total > 0 {
            bounds = [0]
            for segment in segments { bounds.append(bounds[bounds.count - 1] + length(segment) / total) }
        } else if let keyTimes, keyTimes.count == segments.count + 1 {
            bounds = keyTimes
        } else {
            bounds = (0...segments.count).map { Double($0) / Double(segments.count) }
        }
        var samples: [PathSample] = []
        for (index, segment) in segments.enumerated() {
            let (t0, t1) = (bounds[index], bounds[index + 1])
            let segmentLength = length(segment)
            var walked = 0.0
            for (step, point) in segment.enumerated() {
                if step > 0 { walked += distance(segment[step - 1], point) }
                if endpointsOnly, step > 0, step < segment.count - 1 { continue }
                // A segment's start repeats the previous one's end at the same time, with the new
                // direction, so a turn at a corner is sudden as Core Animation's is.
                // Within a segment: by length when paced, else along the curve's parameter.
                let fraction = paced ? (segmentLength > 0 ? walked / segmentLength : 1) : Double(step) / Double(segment.count - 1)
                let ahead = step + 1 < segment.count ? segment[step + 1] : point
                let behind = step > 0 ? segment[step - 1] : point
                let direction = ahead != point ? (point, ahead) : (behind, point)
                let angle = Double(_atan2(direction.1.y - direction.0.y, direction.1.x - direction.0.x))
                samples.append(PathSample(time: t0 + (t1 - t0) * fraction, point: point, angle: angle))
            }
        }
        return samples
    }
}

/// Several animations played together over the group's duration: each child runs in its own
/// window (its `beginTime` and `duration` as fractions of the group's), with its own curve.
@preconcurrency @MainActor
open class CAAnimationGroup: CAAnimation {
    open var animations: [CAAnimation]?

    override func _blankCopy() -> CAAnimation { CAAnimationGroup() }
    override func _takeSettings(from other: CAAnimation) {
        super._takeSettings(from: other)
        animations = (other as? CAAnimationGroup)?.animations
    }

    override func entries(for layer: CALayer, window: ClosedRange<Double>) -> [UIViewAnimationGroup.Entry] {
        guard duration > 0 else { return [] }
        let span = window.upperBound - window.lowerBound
        return (animations ?? []).flatMap { child -> [UIViewAnimationGroup.Entry] in
            let start = window.lowerBound + span * min(1, max(0, child.beginTime / duration))
            let end = window.lowerBound + span * min(1, max(0, (child.beginTime + child.duration) / duration))
            return child.entries(for: layer, window: start...max(start, end))
        }
    }
}

/// A layer property an animation names: `opacity`, `position`, `position.x` / `.y`, `bounds`,
/// `bounds.size.width` / `.height`, `transform`, `transform.scale`, `transform.rotation` (`.z`),
/// `cornerRadius`, `borderWidth`, `backgroundColor`, `borderColor`, `shadowOpacity`, a shape
/// layer's `strokeStart`, `strokeEnd`, `lineWidth`, `fillColor` and `strokeColor`, and the keys
/// in Docs/elements/UIKit/Animation.md ("More layer keys").
struct LayerKeyPath {
    enum Component {
        case whole, x, y, width, height, scale, rotation
        /// A rectangle's origin or size as a whole, or its origin's x or y.
        case origin, size, originX, originY
        /// The transform's parts a key path names alone (turns about x and y, scale and
        /// translation along one axis, translation in the plane).
        case rotationX, rotationY, scaleX, scaleY, scaleZ, translationX, translationY, translationZ, translation
    }
    let property: AnimatableProperty
    let component: Component

    init?(_ keyPath: String) {
        switch keyPath {
        case "opacity": property = .opacity; component = .whole
        case "position": property = .position; component = .whole
        case "position.x": property = .position; component = .x
        case "position.y": property = .position; component = .y
        case "bounds": property = .bounds; component = .whole
        case "bounds.size.width": property = .bounds; component = .width
        case "bounds.size.height": property = .bounds; component = .height
        case "transform": property = .transform; component = .whole
        case "transform.scale", "transform.scale.xy": property = .transform; component = .scale
        case "transform.rotation", "transform.rotation.z": property = .transform; component = .rotation
        case "transform.rotation.x": property = .transform; component = .rotationX
        case "transform.rotation.y": property = .transform; component = .rotationY
        case "transform.scale.x": property = .transform; component = .scaleX
        case "transform.scale.y": property = .transform; component = .scaleY
        case "transform.scale.z": property = .transform; component = .scaleZ
        case "transform.translation.x": property = .transform; component = .translationX
        case "transform.translation.y": property = .transform; component = .translationY
        case "transform.translation.z": property = .transform; component = .translationZ
        case "transform.translation": property = .transform; component = .translation
        case "cornerRadius": property = .cornerRadius; component = .whole
        case "borderWidth": property = .borderWidth; component = .whole
        case "backgroundColor": property = .backgroundColor; component = .whole
        case "borderColor": property = .borderColor; component = .whole
        case "shadowOpacity": property = .shadowOpacity; component = .whole
        case "strokeStart": property = .strokeStart; component = .whole
        case "strokeEnd": property = .strokeEnd; component = .whole
        case "lineWidth": property = .lineWidth; component = .whole
        case "fillColor": property = .fillColor; component = .whole
        case "strokeColor": property = .strokeColor; component = .whole
        case "path": property = .path; component = .whole
        case "shadowRadius": property = .shadowRadius; component = .whole
        case "shadowOffset": property = .shadowOffset; component = .whole
        case "shadowColor": property = .shadowColor; component = .whole
        case "colors": property = .colors; component = .whole
        case "locations": property = .locations; component = .whole
        case "startPoint": property = .startPoint; component = .whole
        case "endPoint": property = .endPoint; component = .whole
        case "lineDashPhase": property = .lineDashPhase; component = .whole
        case "lineDashPattern": property = .lineDashPattern; component = .whole
        case "miterLimit": property = .miterLimit; component = .whole
        case "zPosition": property = .zPosition; component = .whole
        case "anchorPoint": property = .anchorPoint; component = .whole
        case "anchorPoint.x": property = .anchorPoint; component = .x
        case "anchorPoint.y": property = .anchorPoint; component = .y
        case "contentsRect": property = .contentsRect; component = .whole
        case "shadowPath": property = .shadowPath; component = .whole
        case "bounds.origin": property = .bounds; component = .origin
        case "bounds.size": property = .bounds; component = .size
        case "bounds.origin.x": property = .bounds; component = .originX
        case "bounds.origin.y": property = .bounds; component = .originY
        case "shadowOffset.width": property = .shadowOffset; component = .x
        case "shadowOffset.height": property = .shadowOffset; component = .y
        case "instanceDelay": property = .instanceDelay; component = .whole
        case "instanceTransform": property = .instanceTransform; component = .whole
        case "instanceColor": property = .instanceColor; component = .whole
        case "instanceRedOffset": property = .instanceRedOffset; component = .whole
        case "instanceGreenOffset": property = .instanceGreenOffset; component = .whole
        case "instanceBlueOffset": property = .instanceBlueOffset; component = .whole
        case "instanceAlphaOffset": property = .instanceAlphaOffset; component = .whole
        default: return nil
        }
    }

    /// The layer's model value of the property (split into its parts for a key path that
    /// names one of the transform's).
    @MainActor func value(of layer: CALayer) -> AnimatableValue { split(layer.modelValue(property)) }

    /// The value painting shows now (a running animation's, else the model's).
    @MainActor func current(of layer: CALayer) -> AnimatableValue {
        split(layer.presented(property, model: layer.modelValue(property)))
    }

    /// Whether the key path names one part of the transform.
    var namesTransformPart: Bool {
        switch component {
        case .scale, .rotation, .rotationX, .rotationY, .scaleX, .scaleY, .scaleZ, .translationX, .translationY, .translationZ, .translation: return true
        case .whole, .x, .y, .width, .height, .origin, .size, .originX, .originY: return false
        }
    }

    /// A transform split into its parts when the key path names one, so the part it sets
    /// replaces the model's own (a z translation of 100 animated to 200 shows 200, not 300) and
    /// interpolates against it as a number.
    func split(_ value: AnimatableValue) -> AnimatableValue {
        guard namesTransformPart, let transform = value.layerTransform else { return value }
        return .transform3D(LayerTransform.decomposing(transform.matrix))
    }

    /// An animation value (a number, point, rect, colour or transform) as the property's value,
    /// a component (`position.x`, `transform.scale`) applied to the model.
    @MainActor func value(from any: Any, model: AnimatableValue) -> AnimatableValue? {
        let number = Self.number(any)
        let point = Self.point(any), size = Self.size(any)
        switch component {
        case .whole:
            switch property {
            case .opacity, .cornerRadius, .borderWidth, .shadowOpacity, .strokeStart, .strokeEnd, .lineWidth, .transitionProgress, .shadowRadius,
                 .lineDashPhase, .miterLimit, .zPosition,
                 .instanceDelay, .instanceRedOffset, .instanceGreenOffset, .instanceBlueOffset, .instanceAlphaOffset:
                return number.map { .scalar($0) }
            case .shadowOffset:
                if let size { return .point(CGPoint(x: size.width, y: size.height)) }
                return point.map { .point($0) }
            case .path, .shadowPath:
                return Self.path(any).map { .path($0) }
            case .position, .startPoint, .endPoint, .anchorPoint:
                return point.map { .point($0) }
            case .lineDashPattern:
                guard let list = any as? [Any] else { return nil }
                let numbers = list.compactMap(Self.number)
                return numbers.count == list.count ? .numbers(numbers) : nil
            case .colors:
                guard let list = any as? [Any] else { return nil }
                let colors = list.compactMap { Self.color($0) }
                return colors.count == list.count ? .colors(colors) : nil
            case .locations:
                guard let list = any as? [Any] else { return nil }
                let numbers = list.compactMap(Self.number)
                return numbers.count == list.count ? .numbers(numbers) : nil
            case .bounds, .contentsRect:
                return Self.rect(any).map { .rect($0) }
            case .transform, .instanceTransform:
                if let transform = Self.transform3D(any) { return .layerTransform(transform) }
                return Self.affineTransform(any).map { .transform($0) }
            case .backgroundColor, .borderColor, .fillColor, .strokeColor, .shadowColor, .instanceColor:
                return Self.color(any).map { .color($0) }
            }
        case .x: return number.map { .point(CGPoint(x: CGFloat($0), y: model.point.y)) }
        case .y: return number.map { .point(CGPoint(x: model.point.x, y: CGFloat($0))) }
        case .width: return number.map { .rect(CGRect(origin: model.rect.origin, size: CGSize(width: CGFloat($0), height: model.rect.height))) }
        case .height: return number.map { .rect(CGRect(origin: model.rect.origin, size: CGSize(width: model.rect.width, height: CGFloat($0)))) }
        case .origin: return point.map { .rect(CGRect(origin: $0, size: model.rect.size)) }
        case .size: return size.map { .rect(CGRect(origin: model.rect.origin, size: $0)) }
        case .originX: return number.map { .rect(CGRect(x: CGFloat($0), y: model.rect.minY, width: model.rect.width, height: model.rect.height)) }
        case .originY: return number.map { .rect(CGRect(x: model.rect.minX, y: CGFloat($0), width: model.rect.width, height: model.rect.height)) }
        case .scale, .rotation, .rotationX, .rotationY, .scaleX, .scaleY, .scaleZ, .translationX, .translationY, .translationZ:
            // The part as a number on the model's transform, so it interpolates as one.
            guard let number else { return nil }
            let base = split(model).layerTransform ?? LayerTransform(base: CATransform3DIdentity)
            let parts: [Int]
            switch component {
            case .scale: parts = [LayerTransform.scaleX, LayerTransform.scaleY]
            case .rotation: parts = [LayerTransform.rotationZ]
            case .rotationX: parts = [LayerTransform.rotationX]
            case .rotationY: parts = [LayerTransform.rotationY]
            case .scaleX: parts = [LayerTransform.scaleX]
            case .scaleY: parts = [LayerTransform.scaleY]
            case .scaleZ: parts = [LayerTransform.scaleZ]
            case .translationX: parts = [LayerTransform.translationX]
            case .translationY: parts = [LayerTransform.translationY]
            default: parts = [LayerTransform.translationZ]
            }
            return .transform3D(parts.reduce(base) { $0.setting($1, to: number) })
        case .translation:
            let base = split(model).layerTransform ?? LayerTransform(base: CATransform3DIdentity)
            let offset: CGSize? = size ?? point.map { CGSize(width: $0.x, height: $0.y) }
            guard let offset else { return nil }
            return .transform3D(base.setting(LayerTransform.translationX, to: Double(offset.width)).setting(LayerTransform.translationY, to: Double(offset.height)))
        }
    }
}

extension LayerKeyPath {
    /// A colour value: a `UIColor`, or a `CGColor` (a CoreFoundation type on Apple platforms,
    /// where `as?` cannot test it; the type id can).
    @MainActor static func color(_ any: Any) -> RGBA? {
        if let color = any as? UIColor { return color.rgba(for: .light) }
        #if canImport(CoreGraphics) && !os(WASI)
        if CFGetTypeID(any as CFTypeRef) == CGColor.typeID { return RGBA(cgColor: any as! CGColor) }
        return nil
        #else
        return (any as? CGColor).flatMap { RGBA(cgColor: $0) }
        #endif
    }
}

extension LayerKeyPath {
    /// A number in any of the forms an animation value takes (a gradient location).
    static func number(_ any: Any) -> Double? {
        switch any {
        case let value as Double: return value
        case let value as CGFloat: return Double(value)
        case let value as Float: return Double(value)
        case let value as Int: return Double(value)
        case let value as NSNumber: return value.doubleValue
        default: return nil
        }
    }

    /// A point, size, rectangle or affine transform, bare or boxed in an `NSValue`
    /// (`NSValue(cgPoint:)`), as apps written for Foundation pass them.
    static func point(_ any: Any) -> CGPoint? { (any as? CGPoint) ?? (any as? NSValue)?.boxed(CGPoint.self) }
    static func size(_ any: Any) -> CGSize? { (any as? CGSize) ?? (any as? NSValue)?.boxed(CGSize.self) }
    static func rect(_ any: Any) -> CGRect? { (any as? CGRect) ?? (any as? NSValue)?.boxed(CGRect.self) }
    static func affineTransform(_ any: Any) -> CGAffineTransform? { (any as? CGAffineTransform) ?? (any as? NSValue)?.boxed(CGAffineTransform.self) }
    static func transform3D(_ any: Any) -> CATransform3D? { any as? CATransform3D }

    /// A path value: the substrate's `Path` (`UIBezierPath.cgPath`), a `UIBezierPath`, or a
    /// `CGPath` (a CoreFoundation type on Apple platforms, tested by its type id).
    @MainActor static func path(_ any: Any) -> Path? {
        if let path = any as? Path { return path }
        if let bezier = any as? UIBezierPath { return bezier._path }
        #if canImport(CoreGraphics) && !os(WASI)
        if CFGetTypeID(any as CFTypeRef) == CGPath.typeID { return Path(cgPath: any as! CGPath) }
        return nil
        #else
        return (any as? CGPath)?.path
        #endif
    }
}

extension AnimatableValue {
    /// `byValue`: the sum with another value of the same kind (transforms concatenate, a
    /// colour's components add).
    func adding(_ other: AnimatableValue) -> AnimatableValue {
        switch (self, other) {
        case (.scalar(let a), .scalar(let b)): return .scalar(a + b)
        case (.point(let a), .point(let b)): return .point(CGPoint(x: a.x + b.x, y: a.y + b.y))
        case (.rect(let a), .rect(let b)): return .rect(CGRect(x: a.minX + b.minX, y: a.minY + b.minY, width: a.width + b.width, height: a.height + b.height))
        case (.transform(let a), .transform(let b)): return .transform(a.concatenating(b))
        case (.transform3D, .transform), (.transform, .transform3D), (.transform3D, .transform3D):
            guard let a = layerTransform, let b = other.layerTransform else { return other }
            return .transform3D(a.adding(b))
        case (.color(let a?), .color(let b?)): return .color(RGBA(red: min(1, a.red + b.red), green: min(1, a.green + b.green), blue: min(1, a.blue + b.blue), alpha: min(1, a.alpha + b.alpha)))
        default: return other
        }
    }

    /// The additive identity of this value's kind (a zero scalar, point or rect, the identity
    /// transform, a clear colour).
    var zero: AnimatableValue {
        switch self {
        case .scalar: return .scalar(0)
        case .point: return .point(.zero)
        case .rect: return .rect(.zero)
        case .transform: return .transform(.identity)
        case .transform3D: return .transform3D(LayerTransform(base: CATransform3DIdentity))
        case .color: return .color(RGBA(red: 0, green: 0, blue: 0, alpha: 0))
        case .path: return .path(nil)
        case .numbers(let v): return .numbers(v.map { _ in 0 })
        case .colors(let v): return .colors(v.map { _ in RGBA(red: 0, green: 0, blue: 0, alpha: 0) })
        }
    }
}

extension CALayer {
    /// Adds an explicit animation: its presented value runs from the start; the model stays.
    public func add(_ added: CAAnimation, forKey key: String?) {
        // Core Animation adds a copy, so later changes to `added` leave this one as it is; a
        // subclass that makes no copy of its own class is added as it is.
        let copied = added.copy() as? CAAnimation
        let anim = copied.flatMap { type(of: $0) == type(of: added) ? $0 : nil } ?? added
        // A transition starts from the layer as it shows now (a running one included).
        let picture = anim is CATransition ? transitionPicture() : []
        guard let group = anim.makeGroup(for: self) else { return }
        group.transitionPicture = picture
        let name = key ?? (anim is CATransition ? kCATransition : "animation\(explicitAnimations.count)")
        removeAnimation(forKey: name)
        explicitAnimations[name] = (anim, group)
        anim.delegate?.animationDidStart(anim)
        group.completion = { [weak self, weak anim, weak group] finished in
            guard let anim else { return }
            // Removed on completion unless told not to: then it stays listed (its key, its
            // animation), showing its final value only when it fills forwards.
            if let self, let group, self.explicitAnimations[name]?.group === group, anim.isRemovedOnCompletion { self.explicitAnimations.removeValue(forKey: name) }
            anim.delegate?.animationDidStop(anim, finished: finished)
        }
        // The open transactions' completion blocks wait for it, as Core Animation's do.
        CATransaction.track(group)
        UIKitScene.shared.add(group)
    }

    public func removeAnimation(forKey key: String) {
        guard let entry = explicitAnimations.removeValue(forKey: key) else { return }
        entry.group.removeFromLayers()
        // One that already finished told its delegate then (and gave up its completion).
        let running = entry.group.completion != nil
        entry.group.completion = nil
        UIKitScene.shared.animationGroups.removeAll { $0 === entry.group }
        if running { entry.animation.delegate?.animationDidStop(entry.animation, finished: false) }
        entry.group.ended()
        setNeedsDisplay()
    }

    public func removeAllAnimations() {
        for key in Array(explicitAnimations.keys) { removeAnimation(forKey: key) }
    }

    public func animation(forKey key: String) -> CAAnimation? { explicitAnimations[key]?.animation }
    public func animationKeys() -> [String]? { explicitAnimations.isEmpty ? nil : Array(explicitAnimations.keys) }
}

/// A grouping of Core Animation property changes: standalone layers' implicit animations run
/// with the transaction's duration (0.25 s by default) unless actions are disabled; the
/// completion block runs when they end. Changes outside any transaction join an implicit one
/// the scene commits at its next frame, as Core Animation commits at the end of the run loop.
@preconcurrency @MainActor
public enum CATransaction {
    @MainActor final class Transaction {
        var values: [String: Any] = [:]
        var duration: Double = 0.25
        var disableActions = false
        var timingFunction: CAMediaTimingFunction?
        var completion: (() -> Void)?
        var group: UIViewAnimationGroup?
        var implicit = false
        /// The animations added while it was open (and its own implicit ones) still running.
        var outstanding = 0
        var committed = false

        func track(_ group: UIViewAnimationGroup) {
            outstanding += 1
            group.whenEnded.append { [self] in
                outstanding -= 1
                completeIfDone()
            }
        }

        /// Runs the completion block once committed with nothing left running.
        func completeIfDone() {
            guard committed, outstanding == 0, let completion else { return }
            self.completion = nil
            completion()
        }
    }

    private static var stack: [Transaction] = []
    private static var pending: Transaction?

    /// Drops the implicit transaction not yet committed: the changes it holds belonged to
    /// windows the scene let go (`UIKitScene.removeAllWindows`), so they don't start animating
    /// at the next frame.
    static func discardPending() { pending = nil }

    public static func begin() { stack.append(Transaction()) }

    public static func commit() {
        guard let transaction = stack.popLast() else { return }
        finish(transaction)
    }

    /// Commits every open transaction (and the implicit one).
    public static func flush() {
        while !stack.isEmpty { commit() }
        commitImplicit()
    }

    public static func animationDuration() -> Double { stack.last?.duration ?? 0.25 }
    public static func setAnimationDuration(_ duration: Double) { stack.last?.duration = duration }
    public static func disableActions() -> Bool { stack.last?.disableActions ?? false }
    public static func setDisableActions(_ flag: Bool) { stack.last?.disableActions = flag }
    public static func animationTimingFunction() -> CAMediaTimingFunction? { stack.last?.timingFunction }
    public static func setAnimationTimingFunction(_ function: CAMediaTimingFunction?) { stack.last?.timingFunction = function }
    public static func completionBlock() -> (() -> Void)? { stack.last?.completion }
    public static func setCompletionBlock(_ block: (() -> Void)?) { stack.last?.completion = block }

    /// The transaction's property for `key`: the four named by the kCATransaction keys, else
    /// what `setValue(_:forKey:)` kept in the open transaction.
    public static func value(forKey key: String) -> Any? {
        switch key {
        case kCATransactionAnimationDuration: return animationDuration()
        case kCATransactionDisableActions: return disableActions()
        case kCATransactionAnimationTimingFunction: return animationTimingFunction()
        case kCATransactionCompletionBlock: return completionBlock()
        default: return stack.last?.values[key]
        }
    }

    /// Sets the transaction's property for `key`, as the setters do for the kCATransaction keys.
    public static func setValue(_ anObject: Any?, forKey key: String) {
        switch key {
        case kCATransactionAnimationDuration:
            setAnimationDuration((anObject as? Double) ?? (anObject as? NSNumber)?.doubleValue ?? 0.25)
        case kCATransactionDisableActions:
            setDisableActions((anObject as? Bool) ?? (anObject as? NSNumber)?.boolValue ?? false)
        case kCATransactionAnimationTimingFunction: setAnimationTimingFunction(anObject as? CAMediaTimingFunction)
        case kCATransactionCompletionBlock: setCompletionBlock(anObject as? () -> Void)
        default: stack.last?.values[key] = anObject
        }
    }

    /// Takes the lock that guards a layer's properties across threads. The page runs its layers
    /// on one thread, so there is nothing to wait for; the calls pair up as Core Animation's do.
    public static func lock() {}
    public static func unlock() {}

    /// Counts an animation added now as one the open transactions (or the implicit one) wait
    /// for before their completion blocks run.
    static func track(_ group: UIViewAnimationGroup) {
        if stack.isEmpty {
            if pending == nil {
                let implicit = Transaction()
                implicit.implicit = true
                pending = implicit
                UIKitScene.shared.setNeedsFrame()
            }
            pending?.track(group)
        } else {
            for transaction in stack { transaction.track(group) }
        }
    }

    /// The group a standalone layer's property change joins now, if actions are enabled.
    static func implicitGroup() -> UIViewAnimationGroup? {
        let transaction: Transaction
        if let open = stack.last {
            transaction = open
        } else {
            if pending == nil {
                let implicit = Transaction()
                implicit.implicit = true
                pending = implicit
                UIKitScene.shared.setNeedsFrame()
            }
            transaction = pending!
        }
        guard !transaction.disableActions else { return nil }
        if transaction.group == nil {
            transaction.group = UIViewAnimationGroup(duration: transaction.duration, delay: 0, curve: transaction.timingFunction?.curve.curve ?? .cubic(0.25, 0.1, 0.25, 1))
        }
        return transaction.group
    }

    /// The scene commits the implicit transaction before advancing a frame.
    static func commitImplicit() {
        guard let transaction = pending else { return }
        pending = nil
        finish(transaction)
    }

    private static func finish(_ transaction: Transaction) {
        if let group = transaction.group, !group.entries.isEmpty {
            // Its implicit animations: this transaction and the ones still open wait for them.
            transaction.track(group)
            for open in stack { open.track(group) }
            UIKitScene.shared.add(group)
        }
        transaction.committed = true
        if transaction.outstanding == 0, let completion = transaction.completion {
            transaction.completion = nil
            UIKitScene.shared.schedule(after: 0) { completion() }
        }
    }
}

extension NSValue {
    /// The geometry value the box holds when it is a `T`, nil for a box of another kind.
    func boxed<T>(_ type: T.Type) -> T? {
        #if os(WASI)
        return _webGeometry as? T
        #else
        let kind = String(cString: objCType)
        switch type {
        case is CGPoint.Type: return kind.hasPrefix("{CGPoint") || kind.hasPrefix("{_NSPoint") ? pointValue as? T : nil
        case is CGSize.Type: return kind.hasPrefix("{CGSize") || kind.hasPrefix("{_NSSize") ? sizeValue as? T : nil
        case is CGRect.Type: return kind.hasPrefix("{CGRect") || kind.hasPrefix("{_NSRect") ? rectValue as? T : nil
        default: return nil
        }
        #endif
    }
}
