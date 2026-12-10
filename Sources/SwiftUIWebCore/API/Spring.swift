// Spring: a damped harmonic oscillator, described by its perceptual duration and bounce or by
// mass, stiffness and damping. Besides shaping spring animations and keyframes, it answers the
// motion of a value pulled by it directly: the value, velocity and force at a time, one step
// of the simulation, and how long it takes to settle. Every answer comes from the oscillator's
// closed-form solution, so a step of any length is exact.

/// A representation of a spring's motion.
public struct Spring: Hashable, Sendable {
    /// The perceptual duration: the period of the spring without damping, in seconds.
    public var duration: Double
    /// How bouncy the spring is: 0 settles without overshoot, up to 1 for more bounce;
    /// negative values are overdamped (slower than critically damped).
    public var bounce: Double
    /// The mass the spring moves; stiffness and damping scale with it.
    package var _mass: Double = 1

    /// A spring with the given perceptual duration and bounce.
    public init(duration: Double = 0.5, bounce: Double = 0) {
        self.duration = duration
        self.bounce = bounce
    }

    /// A spring with the given response (the period without damping) and damping ratio
    /// (1 is critically damped, below 1 bounces).
    public init(response: Double, dampingRatio: Double) {
        self.duration = response
        self.bounce = Self.bounce(dampingRatio: dampingRatio)
    }

    /// A spring of the given mass, stiffness and damping. The damping ratio is held at 1 or
    /// below unless `allowOverDamping`.
    public init(mass: Double = 1, stiffness: Double, damping: Double, allowOverDamping: Bool = false) {
        let m = max(mass, 1e-9), k = max(stiffness, 1e-9)
        var ratio = max(damping, 0) / (2 * (k * m).squareRoot())
        if !allowOverDamping { ratio = min(ratio, 1) }
        self.duration = 2 * Double.pi / (k / m).squareRoot()
        self.bounce = Self.bounce(dampingRatio: ratio)
        self._mass = m
    }

    /// The spring with the given damping ratio that settles, to within `epsilon` of a unit
    /// change, in `settlingDuration` seconds.
    public init(settlingDuration: Double, dampingRatio: Double, epsilon: Double = 0.001) {
        // At a fixed damping ratio the motion scales with the response: settle a unit-response
        // spring and scale.
        let unit = Spring(response: 1, dampingRatio: dampingRatio)
        let time = unit._settle(from: -1.0, velocity: 0.0, scale: 1, epsilon: epsilon)
        self.init(response: max(settlingDuration, 1e-9) / max(time, 1e-9), dampingRatio: dampingRatio)
    }

    private static func bounce(dampingRatio: Double) -> Double {
        let ratio = max(dampingRatio, 0)
        return ratio <= 1 ? 1 - ratio : 1 / ratio - 1
    }

    // MARK: Presets

    public static var smooth: Spring { Spring(duration: 0.5, bounce: 0) }
    public static var snappy: Spring { Spring(duration: 0.5, bounce: 0.15) }
    public static var bouncy: Spring { Spring(duration: 0.5, bounce: 0.3) }
    public static func smooth(duration: Double = 0.5, extraBounce: Double = 0) -> Spring { Spring(duration: duration, bounce: extraBounce) }
    public static func snappy(duration: Double = 0.5, extraBounce: Double = 0) -> Spring { Spring(duration: duration, bounce: 0.15 + extraBounce) }
    public static func bouncy(duration: Double = 0.5, extraBounce: Double = 0) -> Spring { Spring(duration: duration, bounce: 0.3 + extraBounce) }

    // MARK: Physical description

    /// The period of the spring without damping, in seconds (the same as `duration`).
    public var response: Double { duration }
    /// The damping ratio: 1 is critically damped, below 1 bounces, above 1 is overdamped.
    public var dampingRatio: Double { bounce >= 0 ? 1 - bounce : 1 / (1 + bounce) }
    /// The mass the spring moves.
    public var mass: Double { _mass }
    /// The spring's stiffness.
    public var stiffness: Double {
        let omega = 2 * Double.pi / max(duration, 1e-9)
        return omega * omega * _mass
    }
    /// The spring's damping.
    public var damping: Double { 4 * Double.pi * dampingRatio * _mass / max(duration, 1e-9) }

    /// The animation with this spring's curve.
    package var animation: Animation { .spring(duration: duration, bounce: bounce) }
    /// How long the spring takes to settle after a unit change.
    public var settlingDuration: Double { animation.duration }

    // MARK: Motion

    /// The value `time` seconds into a motion from zero towards `target`, starting at
    /// `initialVelocity`.
    public func value<V: VectorArithmetic>(target: V, initialVelocity: V = .zero, time: Double) -> V {
        let (a, b, _, _) = coefficients(at: time)
        // The displacement from the target starts at -target.
        return target.scaled(by: 1 - a) + initialVelocity.scaled(by: b)
    }

    /// The velocity `time` seconds into a motion from zero towards `target`.
    public func velocity<V: VectorArithmetic>(target: V, initialVelocity: V = .zero, time: Double) -> V {
        let (_, _, da, db) = coefficients(at: time)
        return target.scaled(by: -da) + initialVelocity.scaled(by: db)
    }

    /// The value `time` seconds into a motion from `fromValue` towards `toValue`.
    public func value<V: Animatable>(fromValue: V, toValue: V, initialVelocity: V, time: Double) -> V {
        var result = fromValue
        result.animatableData = fromValue.animatableData
            + value(target: toValue.animatableData - fromValue.animatableData, initialVelocity: initialVelocity.animatableData, time: time)
        return result
    }

    /// The velocity `time` seconds into a motion from `fromValue` towards `toValue`.
    public func velocity<V: Animatable>(fromValue: V, toValue: V, initialVelocity: V, time: Double) -> V {
        var result = fromValue
        result.animatableData = velocity(target: toValue.animatableData - fromValue.animatableData, initialVelocity: initialVelocity.animatableData, time: time)
        return result
    }

    /// The force on a value at `position` moving at `velocity`, pulled towards `target`.
    public func force<V: VectorArithmetic>(target: V, position: V, velocity: V) -> V {
        (target - position).scaled(by: stiffness) - velocity.scaled(by: damping)
    }

    /// The force on a value at `position` moving at `velocity`, in a motion from `fromValue`
    /// towards `toValue`.
    public func force<V: Animatable>(fromValue: V, toValue: V, position: V, velocity: V) -> V {
        var result = fromValue
        result.animatableData = force(target: toValue.animatableData, position: position.animatableData, velocity: velocity.animatableData)
        return result
    }

    /// Advances a value and its velocity `deltaTime` seconds towards `target`.
    public func update<V: VectorArithmetic>(value: inout V, velocity: inout V, target: V, deltaTime: Double) {
        let (a, b, da, db) = coefficients(at: deltaTime)
        let displacement = value - target
        let speed = velocity
        value = target + displacement.scaled(by: a) + speed.scaled(by: b)
        velocity = displacement.scaled(by: da) + speed.scaled(by: db)
    }

    /// How long a motion from zero towards `target` takes to come within `epsilon` of it (as
    /// a fraction of the distance, or absolutely for no distance) and stay there.
    public func settlingDuration<V: VectorArithmetic>(target: V, initialVelocity: V = .zero, epsilon: Double) -> Double {
        let distance = target.magnitudeSquared.squareRoot()
        let scale = distance > 0 ? distance : 1
        return _settle(from: target.scaled(by: -1), velocity: initialVelocity, scale: scale, epsilon: epsilon)
    }

    /// How long a motion from `fromValue` towards `toValue` takes to settle within `epsilon`.
    public func settlingDuration<V: Animatable>(fromValue: V, toValue: V, initialVelocity: V, epsilon: Double) -> Double {
        settlingDuration(target: toValue.animatableData - fromValue.animatableData, initialVelocity: initialVelocity.animatableData, epsilon: epsilon)
    }

    // MARK: The oscillator

    /// The displacement and velocity after `t` seconds as linear in the starting displacement
    /// and velocity: d(t) = a·d0 + b·v0 and v(t) = da·d0 + db·v0.
    package func coefficients(at t: Double) -> (a: Double, b: Double, da: Double, db: Double) {
        let omega = 2 * Double.pi / max(duration, 1e-9)
        let zeta = max(dampingRatio, 0)
        if t <= 0 { return (1, 0, 0, 1) }
        if zeta < 1 {
            let wd = omega * (1 - zeta * zeta).squareRoot()
            let e = _exp(-zeta * omega * t), c = _cos(wd * t), s = _sin(wd * t)
            return (e * (c + zeta * omega / wd * s), e * s / wd,
                    -e * s * omega * omega / wd, e * (c - zeta * omega / wd * s))
        }
        if zeta == 1 {
            let e = _exp(-omega * t)
            return (e * (1 + omega * t), e * t, -omega * omega * t * e, e * (1 - omega * t))
        }
        let root = (zeta * zeta - 1).squareRoot()
        let r1 = -omega * (zeta - root), r2 = -omega * (zeta + root)
        let e1 = _exp(r1 * t), e2 = _exp(r2 * t), span = r1 - r2
        return ((r1 * e2 - r2 * e1) / span, (e1 - e2) / span,
                r1 * r2 * (e2 - e1) / span, (r1 * e1 - r2 * e2) / span)
    }

    /// The last time the motion's amplitude (displacement and velocity over the natural
    /// frequency, together) is above `epsilon` of `scale`.
    package func _settle<V: VectorArithmetic>(from displacement: V, velocity: V, scale: Double, epsilon: Double) -> Double {
        let omega = 2 * Double.pi / max(duration, 1e-9)
        let threshold = max(epsilon, 1e-12) * scale
        func amplitude(_ t: Double) -> Double {
            let (a, b, da, db) = coefficients(at: t)
            let d = (displacement.scaled(by: a) + velocity.scaled(by: b)).magnitudeSquared
            let v = (displacement.scaled(by: da) + velocity.scaled(by: db)).magnitudeSquared
            return (d + v / (omega * omega)).squareRoot()
        }
        guard amplitude(0) > threshold else { return 0 }
        // Step through the motion a period at a time (finely), up to a few minutes.
        let step = max(duration, 1e-9) / 64
        var t = 0.0, last = 0.0, quiet = 0
        while t < 300, quiet < 256 {
            t += step
            if amplitude(t) > threshold { last = t; quiet = 0 } else { quiet += 1 }
        }
        // Refine the crossing within the last step.
        var low = last, high = last + step
        for _ in 0..<32 {
            let mid = (low + high) / 2
            if amplitude(mid) > threshold { low = mid } else { high = mid }
        }
        return high
    }
}
