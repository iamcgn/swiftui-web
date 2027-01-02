// UIView.animate on the frame clock (Docs/elements/UIKit/Animation.md, decision 0014 Phase 3):
// property changes made inside an animation block are recorded as animations from the old
// value to the new one; the model takes the new value at once, painting reads the presented
// value while the animation runs, and the scene advances every group per frame.

/// A value a layer property can interpolate.
enum AnimatableValue {
    case scalar(Double)
    case point(CGPoint)
    case rect(CGRect)
    case color(RGBA?)
    case transform(CGAffineTransform)
    /// A transform with depth or perspective, or one a component key path animates.
    case transform3D(LayerTransform)
    /// A shape layer's path (nil for none).
    case path(Path?)
    /// A list of numbers (a gradient's locations) and a list of colours (its colours).
    case numbers([Double])
    case colors([RGBA])

    func interpolated(to other: AnimatableValue, _ t: Double) -> AnimatableValue {
        func mix(_ a: Double, _ b: Double) -> Double { a + (b - a) * t }
        switch (self, other) {
        case (.scalar(let a), .scalar(let b)): return .scalar(mix(a, b))
        case (.point(let a), .point(let b)): return .point(CGPoint(x: mix(a.x, b.x), y: mix(a.y, b.y)))
        case (.rect(let a), .rect(let b)):
            return .rect(CGRect(x: mix(a.minX, b.minX), y: mix(a.minY, b.minY), width: mix(a.width, b.width), height: mix(a.height, b.height)))
        case (.color(let a), .color(let b)):
            let from = a ?? (b.map { RGBA(red: $0.red, green: $0.green, blue: $0.blue, alpha: 0) } ?? .clear)
            let to = b ?? (a.map { RGBA(red: $0.red, green: $0.green, blue: $0.blue, alpha: 0) } ?? .clear)
            return .color(RGBA(red: mix(from.red, to.red), green: mix(from.green, to.green), blue: mix(from.blue, to.blue), alpha: mix(from.alpha, to.alpha)))
        case (.transform(let a), .transform(let b)):
            return .transform(CGAffineTransform(a: mix(a.a, b.a), b: mix(a.b, b.b), c: mix(a.c, b.c), d: mix(a.d, b.d), tx: mix(a.tx, b.tx), ty: mix(a.ty, b.ty)))
        case (.transform3D, .transform), (.transform, .transform3D), (.transform3D, .transform3D):
            guard let a = layerTransform, let b = other.layerTransform else { return t < 1 ? self : other }
            return .transform3D(a.interpolated(to: b, t))
        case (.path(let a?), .path(let b?)):
            // Point by point when the two have the same elements, as Core Animation's paths
            // interpolate; any other pair shows the start until the end.
            return .path(Self.interpolatedPath(a, b, t) ?? (t < 1 ? a : b))
        case (.numbers(let a), .numbers(let b)) where a.count == b.count:
            // Element by element; lists of different lengths show the start until the end.
            return .numbers(zip(a, b).map { mix($0, $1) })
        case (.colors(let a), .colors(let b)) where a.count == b.count:
            return .colors(zip(a, b).map { p, q in
                RGBA(red: mix(p.red, q.red), green: mix(p.green, q.green), blue: mix(p.blue, q.blue), alpha: mix(p.alpha, q.alpha))
            })
        default: return t < 1 ? self : other
        }
    }

    /// The path `t` of the way from `a` to `b`, each point moved along its line, or nil when
    /// the two differ in their elements' kinds.
    static func interpolatedPath(_ a: Path, _ b: Path, _ t: Double) -> Path? {
        guard a.elements.count == b.elements.count else { return nil }
        func mix(_ p: CGPoint, _ q: CGPoint) -> CGPoint { CGPoint(x: p.x + (q.x - p.x) * t, y: p.y + (q.y - p.y) * t) }
        var result = Path()
        for (x, y) in zip(a.elements, b.elements) {
            switch (x, y) {
            case (.move(let p), .move(let q)): result.move(to: mix(p, q))
            case (.line(let p), .line(let q)): result.addLine(to: mix(p, q))
            case (.quadCurve(let p, let c), .quadCurve(let q, let d)): result.addQuadCurve(to: mix(p, q), control: mix(c, d))
            case (.curve(let p, let c1, let c2), .curve(let q, let d1, let d2)):
                result.addCurve(to: mix(p, q), control1: mix(c1, d1), control2: mix(c2, d2))
            case (.closeSubpath, .closeSubpath): result.closeSubpath()
            default: return nil
            }
        }
        return result
    }

    /// A weighted sum of paths with the same elements, point by point; nil when their elements
    /// differ in number or kind.
    static func combinedPath(_ terms: [(Double, Path)]) -> Path? {
        guard let head = terms.first?.1 else { return nil }
        let count = head.elements.count
        guard terms.allSatisfy({ $0.1.elements.count == count }) else { return nil }
        func parts(_ element: Path.Element) -> (kind: Int, points: [CGPoint]) {
            switch element {
            case .move(let p): return (0, [p])
            case .line(let p): return (1, [p])
            case .quadCurve(let p, let c): return (2, [p, c])
            case .curve(let p, let c1, let c2): return (3, [p, c1, c2])
            case .closeSubpath: return (4, [])
            }
        }
        var result = Path()
        for index in 0..<count {
            let kind = parts(head.elements[index]).kind
            var points = [CGPoint](repeating: .zero, count: parts(head.elements[index]).points.count)
            for (weight, path) in terms {
                let element = parts(path.elements[index])
                guard element.kind == kind else { return nil }
                for (i, p) in element.points.enumerated() {
                    points[i].x += CGFloat(weight) * p.x
                    points[i].y += CGFloat(weight) * p.y
                }
            }
            switch kind {
            case 0: result.move(to: points[0])
            case 1: result.addLine(to: points[0])
            case 2: result.addQuadCurve(to: points[0], control: points[1])
            case 3: result.addCurve(to: points[0], control1: points[1], control2: points[2])
            default: result.closeSubpath()
            }
        }
        return result
    }

    /// A weighted sum of values of one kind, component by component (a colour's channels kept
    /// in 0…1 unless `clampsColors` is false, as for a spline's signed tangents, issue 1257),
    /// or nil for values of mixed kinds or an absent colour.
    static func combination(_ terms: [(Double, AnimatableValue)], clampsColors: Bool = true) -> AnimatableValue? {
        guard var first = terms.first?.1 else { return nil }
        // Any transform with depth or parts makes the sum one of those (an affine one joins it).
        if terms.contains(where: { if case .transform3D = $0.1 { return true } else { return false } }) {
            first = .transform3D(LayerTransform(base: CATransform3DIdentity))
        }
        func sum(_ part: (AnimatableValue) -> [Double]?) -> [Double]? {
            var total: [Double]?
            for (weight, value) in terms {
                guard let parts = part(value) else { return nil }
                total = total.map { zip($0, parts).map { $0 + weight * $1 } } ?? parts.map { weight * $0 }
            }
            return total
        }
        switch first {
        case .scalar:
            return sum { if case .scalar(let v) = $0 { return [v] } else { return nil } }.map { .scalar($0[0]) }
        case .point:
            return sum { if case .point(let p) = $0 { return [p.x, p.y] } else { return nil } }.map { .point(CGPoint(x: $0[0], y: $0[1])) }
        case .rect:
            return sum { if case .rect(let r) = $0 { return [r.minX, r.minY, r.width, r.height] } else { return nil } }
                .map { .rect(CGRect(x: $0[0], y: $0[1], width: $0[2], height: $0[3])) }
        case .transform:
            return sum { if case .transform(let t) = $0 { return [t.a, t.b, t.c, t.d, t.tx, t.ty] } else { return nil } }
                .map { .transform(CGAffineTransform(a: $0[0], b: $0[1], c: $0[2], d: $0[3], tx: $0[4], ty: $0[5])) }
        case .transform3D:
            return sum { $0.layerTransform?.components }.map { .transform3D(LayerTransform(components: $0)) }
        case .path:
            // Paths with the same elements add point by point (a spline through keyframe paths).
            var paths: [(Double, Path)] = []
            for (weight, value) in terms {
                guard case .path(let path?) = value else { return nil }
                paths.append((weight, path))
            }
            return combinedPath(paths).map { .path($0) }
        case .colors(let head):
            var lists: [[Double]] = []
            for (_, value) in terms {
                guard case .colors(let list) = value, list.count == head.count else { return nil }
                lists.append(list.flatMap { [$0.red, $0.green, $0.blue, $0.alpha] })
            }
            var total = [Double](repeating: 0, count: head.count * 4)
            for ((weight, _), channels) in zip(terms, lists) {
                for index in total.indices { total[index] += weight * channels[index] }
            }
            func unit(_ v: Double) -> Double { clampsColors ? min(1, max(0, v)) : v }
            return .colors((0..<head.count).map { i in
                RGBA(red: unit(total[4 * i]), green: unit(total[4 * i + 1]), blue: unit(total[4 * i + 2]), alpha: unit(total[4 * i + 3]))
            })
        case .numbers(let head):
            return sum { if case .numbers(let v) = $0, v.count == head.count { return v } else { return nil } }.map { .numbers($0) }
        case .color:
            return sum { if case .color(let c?) = $0 { return [c.red, c.green, c.blue, c.alpha] } else { return nil } }
                .map { c in
                    func unit(_ v: Double) -> Double { clampsColors ? min(1, max(0, v)) : v }
                    return .color(RGBA(red: unit(c[0]), green: unit(c[1]), blue: unit(c[2]), alpha: unit(c[3])))
                }
        }
    }
}

/// A Kochanek–Bartels spline through keyframes (Core Animation's cubic calculation modes):
/// each keyframe's tension, continuity and bias shape the tangents there; all zero is a
/// Catmull–Rom spline.
struct KeyframeSpline {
    var tension: [Double] = []
    var continuity: [Double] = []
    var bias: [Double] = []

    private func parameter(_ list: [Double], _ index: Int) -> Double { index < list.count ? list[index] : 0 }

    /// The value a fraction `s` of the way through the span from keyframe `index` to the next.
    func value(_ values: [AnimatableValue], span index: Int, _ s: Double) -> AnimatableValue? {
        let last = values.count - 1
        guard index >= 0, index < last else { return nil }
        func point(_ i: Int) -> AnimatableValue { values[min(last, max(0, i))] }
        // The tangent leaving keyframe i (outgoing) or arriving at it (incoming).
        func tangent(_ i: Int, outgoing: Bool) -> AnimatableValue? {
            let t = parameter(tension, i), c = parameter(continuity, i), b = parameter(bias, i)
            let before = outgoing ? (1 - t) * (1 + c) * (1 + b) / 2 : (1 - t) * (1 - c) * (1 + b) / 2
            let after = outgoing ? (1 - t) * (1 - c) * (1 - b) / 2 : (1 - t) * (1 + c) * (1 - b) / 2
            return AnimatableValue.combination([(before, point(i)), (-before, point(i - 1)), (after, point(i + 1)), (-after, point(i))], clampsColors: false)
        }
        guard let leaving = tangent(index, outgoing: true), let arriving = tangent(index + 1, outgoing: false) else { return nil }
        let s2 = s * s, s3 = s2 * s
        return AnimatableValue.combination([(2 * s3 - 3 * s2 + 1, point(index)), (s3 - 2 * s2 + s, leaving),
                                            (-2 * s3 + 3 * s2, point(index + 1)), (s3 - s2, arriving)])
    }
}

/// The layer properties that animate.
enum AnimatableProperty: Hashable, CaseIterable {
    case position, bounds, opacity, backgroundColor, transform, cornerRadius, borderWidth, shadowOpacity, borderColor
    /// A shape layer's stroke window, line width and colours.
    case strokeStart, strokeEnd, lineWidth, fillColor, strokeColor
    /// A shape layer's path, and the shadow's blur, offset and colour.
    case path, shadowRadius, shadowOffset, shadowColor
    /// A gradient layer's colours, their locations and its start and end points.
    case colors, locations, startPoint, endPoint
    /// A shape layer's dash phase, dash lengths and miter limit; a layer's depth, anchor point,
    /// the part of its contents it shows and its shadow's shape.
    case lineDashPhase, lineDashPattern, miterLimit, zPosition, anchorPoint, contentsRect, shadowPath
    /// A transition's progress from its old picture to the new content (Layers/CATransition.swift).
    case transitionProgress
    /// A replicator layer's step between copies: its delay, transform, first colour and the
    /// colour offsets added per copy (Layers/CAReplicatorLayer.swift).
    case instanceDelay, instanceTransform, instanceColor, instanceRedOffset, instanceGreenOffset, instanceBlueOffset, instanceAlphaOffset
}

/// The timing of an animation block.
enum AnimationCurve {
    case easeInOut, easeIn, easeOut, linear
    case spring(damping: Double, velocity: Double)
    /// A CSS-style cubic bezier (`CAMediaTimingFunction(controlPoints:)`).
    case cubic(Double, Double, Double, Double)

    /// The eased fraction at linear fraction `t` (0…1).
    func value(at t: Double) -> Double {
        switch self {
        case .linear: return t
        case .cubic(let x1, let y1, let x2, let y2): return Self.cubicBezier(x1, y1, x2, y2, t)
        case .easeIn: return Self.cubicBezier(0.42, 0, 1, 1, t)
        case .easeOut: return Self.cubicBezier(0, 0, 0.58, 1, t)
        case .easeInOut: return Self.cubicBezier(0.42, 0, 0.58, 1, t)
        case .spring(let damping, let velocity):
            // A damped spring that settles by the end of the duration (UIKit's block spring).
            let zeta = max(0.05, min(1, damping))
            let omega = 6.9 / max(0.05, zeta)   // e^(-zeta * omega) ≈ 0.001 at t = 1
            let decay = _exp(-zeta * omega * t)
            if zeta >= 1 {
                return 1 - decay * (1 + (omega - velocity) * t)
            }
            let damped = omega * (1 - zeta * zeta).squareRoot()
            let phase = (zeta * omega - velocity) / damped
            return 1 - decay * (_cos(damped * t) + phase * _sin(damped * t))
        }
    }

    /// CSS's cubic-bezier(x1, y1, x2, y2): solve x(s) = t for s by Newton's method, return y(s).
    static func cubicBezier(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double, _ t: Double) -> Double {
        if t <= 0 { return 0 }
        if t >= 1 { return 1 }
        func x(_ s: Double) -> Double { 3 * (1 - s) * (1 - s) * s * x1 + 3 * (1 - s) * s * s * x2 + s * s * s }
        func y(_ s: Double) -> Double { 3 * (1 - s) * (1 - s) * s * y1 + 3 * (1 - s) * s * s * y2 + s * s * s }
        func dx(_ s: Double) -> Double { 3 * (1 - s) * (1 - s) * x1 + 6 * (1 - s) * s * (x2 - x1) + 3 * s * s * (1 - x2) }
        var s = t
        for _ in 0..<8 {
            let slope = dx(s)
            if abs(slope) < 1e-6 { break }
            s -= (x(s) - t) / slope
            s = min(1, max(0, s))
        }
        return y(s)
    }
}

/// One `UIView.animate` block: its timing and the layer changes recorded inside it.
@preconcurrency @MainActor
final class UIViewAnimationGroup {
    private(set) var duration: Double
    let delay: Double
    private(set) var curve: AnimationCurve
    var completion: ((Bool) -> Void)?
    /// Run once when the group ends, finished or removed: the transactions it was added under
    /// count it as done (`CATransaction`'s completion block waits for it).
    var whenEnded: [() -> Void] = []
    func ended() {
        let calls = whenEnded
        whenEnded = []
        for call in calls { call() }
    }
    private(set) var elapsed: Double = 0
    /// Core Animation timing: how many times the animation plays (`.infinity` for ever) and
    /// whether it plays back to the start each time (`CAAnimation.repeatCount`, `autoreverses`).
    var repeatCount: Double = 1
    var autoreverses = false
    /// A Core Animation that keeps its final value (`fillMode` forwards without removal):
    /// finished, it stays on its layers at progress 1 until removed.
    var retainsFinalValue = false
    /// Whether the start values show while the delay runs (a block animation's, and a Core
    /// Animation's with `fillMode` backwards or both); otherwise the model shows until it starts.
    var fillsBackwards = true
    /// A property animator's group runs backwards after `isReversed` (the entries swap ends).
    private(set) var isReversed = false
    /// Core Animation's `timeOffset`, in the group's seconds: added to the time before the
    /// cycle is found, so the run starts that far in and wraps round to the start (the run's
    /// length stays the same).
    var timeOffset: Double = 0
    /// An animation with a speed of 0: its clock stands at `timeOffset` and it never ends.
    var isFrozen = false
    /// A Core Animation with a negative speed: its own time starts at `timeOffset` and runs
    /// back towards 0, so the run plays backwards from there and ends when it reaches the
    /// start. While its time stands past the run's end it shows the end only when it fills
    /// forwards (`fillsForwards`), and the model otherwise.
    var playsBackwards = false
    var fillsForwards = false
    /// A transition's picture of its layer as it showed when the transition was added (in the
    /// layer's own space): what the layer passes from while the transition runs.
    var transitionPicture: [DisplayCommand] = []
    struct Entry {
        weak var layer: CALayer?
        let property: AnimatableProperty
        var from: AnimatableValue
        var to: AnimatableValue
        /// The entry's window as fractions of the group's cycle (a grouped child's own
        /// beginTime and duration; an animator block added with a delay factor).
        var start: Double = 0
        var end: Double = 1
        /// The entry's own curve, when it differs from the group's (a grouped child's).
        var curve: AnimationCurve? = nil
        /// Keyframes (time 0…1, value) interpolated piecewise instead of `from` → `to`;
        /// `discrete` holds each value until the next time.
        var keyframes: [(Double, AnimatableValue)]? = nil
        var discrete = false
        /// A keyframe animation's own timing function over its whole track (none: linear),
        /// each span's timing function, and the spline its cubic modes follow.
        var keyframeCurve: AnimationCurve? = nil
        var spanCurves: [AnimationCurve]? = nil
        var spline: KeyframeSpline? = nil
        /// An additive animation: the interpolated value is added to the model's.
        var additive = false
        /// A cumulative animation (`CAPropertyAnimation.isCumulative`): each repeat carries on
        /// from where the one before ended, the change of a whole cycle added once per cycle done.
        var cumulative = false
    }
    private(set) var entries: [Entry] = []
    /// Scrubbing linearly (`UIViewPropertyAnimator.scrubsLinearly`): the curve is skipped.
    var scrubsLinearly = false
    /// A property animator's: touches find its views where they show rather than where their
    /// models are (`isManualHitTestingEnabled` false), or pass them by (`isUserInteractionEnabled`
    /// false).
    var hitTestsPresentation = false
    var blocksInteraction = false

    init(duration: Double, delay: Double, curve: AnimationCurve) {
        self.duration = duration
        self.delay = delay
        self.curve = curve
    }

    /// The eased progress now (0 before the delay ends, 1 when done); a repeating animation
    /// cycles, an autoreversing one goes back each odd cycle.
    var progress: Double { scrubsLinearly ? cycleFraction : curve.value(at: cycleFraction) }

    /// The linear position in the current cycle (0…1; back from 1 on an autoreversing odd cycle).
    var cycleFraction: Double { cycleFraction(at: elapsed) }

    /// The linear position in the cycle when the clock reads `time`.
    private func cycleFraction(at time: Double) -> Double {
        if playsBackwards {
            let local = backwardTime(at: time)
            guard duration > 0 else { return local > 0 ? 1 : 0 }
            if local >= totalDuration { return cyclePosition(atTime: totalDuration, endingACycle: true) }
            return cyclePosition(atTime: max(0, local), endingACycle: false)
        }
        guard duration > 0 else { return time >= delay ? 1 : 0 }
        if !isFrozen, time >= delay + totalDuration {
            guard timeOffset != 0 else { return autoreverses ? 0 : 1 }
            return cyclePosition(atTime: totalDuration + timeOffset, endingACycle: true)
        }
        return cyclePosition(atTime: max(0, time - delay) + timeOffset, endingACycle: false)
    }

    /// The position in the cycle at `time` into the run; a time on a cycle's boundary counts as
    /// that cycle's end when `endingACycle` (the run's last frame), otherwise as the next's start.
    private func cyclePosition(atTime time: Double, endingACycle: Bool) -> Double {
        let cycle = max(0, time) / duration
        var whole = cycle.rounded(.down)
        var fraction = cycle - whole
        if endingACycle, fraction == 0, cycle > 0 { whole -= 1; fraction = 1 }
        if autoreverses, Int(whole) % 2 == 1 { fraction = 1 - fraction }
        return min(1, max(0, fraction))
    }

    /// A backwards run's own time when the clock reads `time`: `timeOffset`, less what has
    /// played since the delay.
    private func backwardTime(at time: Double) -> Double { timeOffset - max(0, time - delay) }

    /// The whole run: the duration times the repeats (twice each when autoreversing).
    var totalDuration: Double {
        guard repeatCount.isFinite else { return .infinity }
        return duration * max(1, repeatCount) * (autoreverses ? 2 : 1)
    }

    /// Done once every layer's clock has run the whole of it. A layer clock that runs backwards
    /// (a negative speed on the layer or above it) never finishes a group: it plays the group
    /// back to its start and leaves it there on its layers, as Core Animation keeps an animation
    /// whose time runs back before its begin.
    var isFinished: Bool {
        guard !isFrozen, timeScale >= 0 else { return false }
        let time = clocks.values.reduce(elapsed, min)
        return playsBackwards ? backwardTime(at: time) <= 0 : time >= delay + totalDuration
    }

    /// The layer whose clock runs the group: its first entry's (a Core Animation's own layer).
    /// Its time is `elapsed`; each other layer in a block keeps its own time in `clocks`, since
    /// a layer's time runs at its own speed, which its siblings don't share.
    var clockLayer: CALayer? { entries.first?.layer }
    private var clocks: [ObjectIdentifier: Double] = [:]

    /// How long `layer` has run the group on its own clock.
    func elapsed(for layer: CALayer?) -> Double {
        guard let layer, layer !== clockLayer else { return elapsed }
        return clocks[ObjectIdentifier(layer)] ?? elapsed
    }

    /// The other layers' clocks start where the group's stands (a set or restarted clock).
    private func alignClocks() { clocks.removeAll() }

    /// How fast the group runs against the scene's clock: 0 when frozen, otherwise the
    /// product of the layer speeds above its layer.
    var timeScale: Double { isFrozen ? 0 : (clockLayer?.effectiveSpeed ?? 1) }

    /// Whether any of the group's layers' clocks still runs (a frame is needed).
    /// (A clock running backwards stops once it is back before the group's start.)
    var isTicking: Bool {
        guard !isFrozen else { return false }
        func runs(_ speed: Double, _ time: Double) -> Bool { speed > 0 || (speed < 0 && time >= delay) }
        return runs(timeScale, elapsed) || otherClockLayers().contains { runs($0.effectiveSpeed, elapsed(for: $0)) }
    }

    /// The root clock's time when the group finished and stayed on its layers holding its last
    /// frame (a Core Animation that isn't removed on completion), nil while it runs. Its layer's
    /// time goes on meanwhile, so when that layer's clock changes the group catches up, and if
    /// the change takes its time back into the run (a negative speed, an earlier timeOffset) it
    /// runs again.
    var heldSince: Double?

    /// While a replicator draws one of its later instances: how many seconds of the root clock
    /// that instance runs behind (CAReplicatorLayer.instanceDelay), 0 otherwise.
    static var instanceLag: Double = 0

    /// `layer`'s local time jumped (its clock changed): its part of the group moves with it.
    func shift(by seconds: Double, for layer: CALayer) {
        guard !isFrozen else { return }
        if layer === clockLayer {
            // The other layers' clocks stay where they stand.
            for other in otherClockLayers() { clocks[ObjectIdentifier(other)] = elapsed(for: other) }
            elapsed += seconds
        } else {
            let key = ObjectIdentifier(layer)
            clocks[key] = (clocks[key] ?? elapsed) + seconds
        }
    }

    /// The layers other than the clock layer that entries animate, each once.
    private func otherClockLayers() -> [CALayer] {
        var layers: [CALayer] = []
        for entry in entries {
            guard let layer = entry.layer, layer !== clockLayer, !layers.contains(where: { $0 === layer }) else { continue }
            layers.append(layer)
        }
        return layers
    }

    /// `UIView.animate`'s `.beginFromCurrentState`: a property already animating starts from
    /// its presented value rather than the model's.
    var beginsFromCurrentState = false
    /// Where entries recorded from now on start (an animator block added with a delay factor).
    var entryStart: Double = 0

    func record(_ layer: CALayer, _ property: AnimatableProperty, from: AnimatableValue, to: AnimatableValue) {
        if let index = entries.firstIndex(where: { $0.layer === layer && $0.property == property }) {
            entries[index].to = to
        } else {
            var start = from
            if beginsFromCurrentState, let running = layer.animatingGroups.last(where: { $0 !== self }), let presented = running.presented(layer, property, model: from) { start = presented }
            var entry = Entry(layer: layer, property: property, from: start, to: to)
            entry.start = entryStart
            entries.append(entry)
        }
        layer.animatingGroups.append(self)
    }

    /// Adds an entry with its own timing (a grouped Core Animation's child).
    func add(_ entry: Entry) {
        entries.append(entry)
        entry.layer?.animatingGroups.append(self)
    }

    /// Starts the clock part way through the run (a Core Animation whose beginTime has passed).
    func start(after offset: Double) {
        elapsed = max(0, offset)
        alignClocks()
    }

    /// Moves the clock; returns whether the group still runs. A finished group leaves its
    /// layers unless it retains its final value (`removeFromLayers` takes it off then).
    func advance(by seconds: Double) -> Bool {
        if !isFrozen {
            // Each other layer runs on at its own speed, from where it stood.
            // (A layer that has gone keeps no clock, so it can't hold the group back.)
            clocks = Dictionary(uniqueKeysWithValues: otherClockLayers().map { (ObjectIdentifier($0), stepped(elapsed(for: $0), by: seconds * $0.effectiveSpeed)) })
        }
        elapsed = stepped(elapsed, by: seconds * timeScale)
        if isFinished {
            if !retainsFinalValue { removeFromLayers() }
            return false
        }
        return true
    }

    /// A clock moved on by `step`. Running backwards it stops just before the group's start,
    /// where nothing changes any more, rather than running on down as long as other things take
    /// frames; a clock turned forward again plays the group from its start at once.
    private func stepped(_ time: Double, by step: Double) -> Double {
        let next = time + step
        guard step < 0, next < delay else { return next }
        return min(time, delay.nextDown)
    }

    func removeFromLayers() {
        for entry in entries { entry.layer?.animatingGroups.removeAll { $0 === self } }
    }

    /// Scrubbing (`UIViewPropertyAnimator.fractionComplete`): the clock set to a fraction of the run.
    func setFraction(_ fraction: Double) {
        elapsed = delay + min(1, max(0, fraction)) * totalDuration
        alignClocks()
    }

    /// The linear fraction of the run played so far (before easing).
    var fraction: Double {
        guard totalDuration > 0, totalDuration.isFinite else { return isFinished ? 1 : 0 }
        return min(1, max(0, (elapsed - delay) / totalDuration))
    }

    /// Reverses the direction: the ends swap and the clock mirrors, so the presented value
    /// continues from where it is.
    func reverse() {
        isReversed.toggle()
        let played = fraction
        for index in entries.indices { let from = entries[index].from; entries[index].from = entries[index].to; entries[index].to = from }
        setFraction(1 - played)
    }

    /// Continues from the presented values with a new curve over `duration` seconds
    /// (`UIViewPropertyAnimator.continueAnimation`): the entries restart from where they show.
    func restart(curve: AnimationCurve, duration: Double) {
        for index in entries.indices {
            guard let layer = entries[index].layer, let value = presented(layer, entries[index].property, model: entries[index].additive ? layer.modelValue(entries[index].property) : nil) else { continue }
            entries[index].from = value
            entries[index].keyframes = nil
            entries[index].start = 0
            entries[index].end = 1
            entries[index].curve = nil
        }
        self.curve = curve
        self.duration = max(0.001, duration)
        elapsed = delay
        alignClocks()
        scrubsLinearly = false
    }

    /// Writes the presented values into the layers' models (a stopped animator holds where it is).
    func applyPresentedToModels() {
        let previous = UIViewAnimationContext.disabled
        UIViewAnimationContext.disabled = true
        defer { UIViewAnimationContext.disabled = previous }
        for entry in entries {
            guard let layer = entry.layer, let value = presented(layer, entry.property, model: entry.additive ? layer.modelValue(entry.property) : nil) else { continue }
            layer.apply(entry.property, value)
        }
    }

    /// The presented value of a layer's property, if this group animates it (`model` is the
    /// layer's own value, which an additive entry adds to).
    func presented(_ layer: CALayer, _ property: AnimatableProperty, model: AnimatableValue? = nil) -> AnimatableValue? {
        guard let entry = entries.first(where: { $0.layer === layer && $0.property == property }) else { return nil }
        // A replicator's later instance shows the animation as it stood `instanceLag` root
        // seconds ago, on the layer's clock.
        let time = elapsed(for: layer) - (Self.instanceLag != 0 ? Self.instanceLag * layer.effectiveSpeed : 0)
        if !fillsBackwards, time < delay { return nil }
        if playsBackwards, !fillsForwards, backwardTime(at: time) > totalDuration { return nil }
        // The entry's own window of the cycle, eased by its curve (or the group's).
        let cycle = cycleFraction(at: time)
        let local = entry.end > entry.start ? min(1, max(0, (cycle - entry.start) / (entry.end - entry.start))) : 1
        let eased = scrubsLinearly ? local : (entry.curve ?? curve).value(at: local)
        let value: AnimatableValue
        if let keyframes = entry.keyframes, let first = keyframes.first, let last = keyframes.last {
            // The track's own timing function maps the time, then each span's eases within it.
            let time = scrubsLinearly ? local : (entry.keyframeCurve?.value(at: local) ?? local)
            if time <= first.0 { value = first.1 } else if time >= last.0 { value = last.1 } else {
                var result = last.1
                for index in 1..<keyframes.count where time < keyframes[index].0 {
                    let (t0, v0) = keyframes[index - 1], (t1, v1) = keyframes[index]
                    var fraction = t1 > t0 ? (time - t0) / (t1 - t0) : 1
                    if let spans = entry.spanCurves, index - 1 < spans.count { fraction = spans[index - 1].value(at: fraction) }
                    if entry.discrete {
                        result = v0
                    } else if let spline = entry.spline, let curved = spline.value(keyframes.map(\.1), span: index - 1, fraction) {
                        result = curved
                    } else {
                        result = v0.interpolated(to: v1, fraction)
                    }
                    break
                }
                value = result
            }
        } else {
            value = entry.from.interpolated(to: entry.to, eased)
        }
        var shown = value
        if entry.cumulative {
            let done = completedCycles(at: time)
            if done > 0, let carried = Self.accumulated(value, start: entry.keyframes?.first?.1 ?? entry.from,
                                                       end: entry.keyframes?.last?.1 ?? entry.to, cycles: done) {
                shown = carried
            }
        }
        if entry.additive, let model { return model.adding(shown) }
        return shown
    }

    /// How many whole repeats have played when the clock reads `time` (an autoreversing pair
    /// counts as one), for a cumulative animation.
    func completedCycles(at time: Double) -> Double {
        guard duration > 0, !playsBackwards else { return 0 }
        let run: Double, ending: Bool
        if !isFrozen, time >= delay + totalDuration {
            run = totalDuration + timeOffset; ending = true
        } else {
            run = max(0, time - delay) + timeOffset; ending = false
        }
        let cycle = run / duration
        var whole = cycle.rounded(.down)
        if ending, cycle - whole == 0, cycle > 0 { whole -= 1 }
        if autoreverses { whole = (whole / 2).rounded(.down) }
        return max(0, whole)
    }

    /// `value` carried on by `cycles` whole cycles of the change from `start` to `end`;
    /// transforms add their parts (turns, scales, translations), so a cumulative half turn
    /// repeated turns on round.
    static func accumulated(_ value: AnimatableValue, start: AnimatableValue, end: AnimatableValue, cycles: Double) -> AnimatableValue? {
        func parts(_ v: AnimatableValue) -> AnimatableValue {
            switch v {
            // A component key path's value already holds its parts (turns past a whole one).
            case .transform: return .transform3D(LayerTransform.decomposing(v.transform3D))
            default: return v
            }
        }
        return AnimatableValue.combination([(1, parts(value)), (cycles, parts(end)), (-cycles, parts(start))])
    }
}

/// The animation block being recorded, if any.
@preconcurrency @MainActor
enum UIViewAnimationContext {
    static var current: UIViewAnimationGroup?
    static var disabled = false

    /// Records a change to `property` when inside an animation block, or as a standalone
    /// layer's implicit animation under the current `CATransaction` (a view's backing layer
    /// animates only in `UIView.animate` blocks, as in UIKit).
    static func record(_ layer: CALayer, _ property: AnimatableProperty, from: AnimatableValue, to: AnimatableValue) {
        guard !disabled else { return }
        if let group = current {
            group.record(layer, property, from: from, to: to)
        } else if layer.view == nil, layer.isCommitted, let group = CATransaction.implicitGroup() {
            // The layer's actions say what the change does (Layers/CAAction.swift).
            layer.runAction(for: property, from: from, to: to, implicit: group)
        }
    }
}

extension CALayer {
    /// The value painting uses: the running animations' interpolation, else the model's.
    func presented(_ property: AnimatableProperty, model: AnimatableValue) -> AnimatableValue {
        guard !animatingGroups.isEmpty else { return model }
        // The most recent group animating the property wins.
        for group in animatingGroups.reversed() {
            if let value = group.presented(self, property, model: model) { return value }
        }
        return model
    }
}

extension UIKitScene {
    /// Runs the animation groups by `elapsed` seconds; true while any still runs.
    func advanceAnimations(elapsed: Double) -> Bool {
        guard !animationGroups.isEmpty else { return false }
        let finished = animationGroups.filter { !$0.advance(by: elapsed) }
        animationGroups.removeAll { group in finished.contains { $0 === group } }
        let now = finished.contains { $0.retainsFinalValue } ? layerMediaTime() : 0
        for group in finished where group.retainsFinalValue { group.heldSince = now }
        for group in finished {
            let completion = group.completion
            group.completion = nil
            completion?(true)
            group.ended()
        }
        // Frames are needed while something moves: a frozen or paused group holds still
        // (a change to a layer's clock asks for a frame again).
        return animationGroups.contains { $0.isTicking }
    }

    func add(_ group: UIViewAnimationGroup) {
        animationGroups.append(group)
        setNeedsFrame()
    }
}

extension AnimatableValue {
    var point: CGPoint { if case .point(let p) = self { return p }; return .zero }
    var rect: CGRect { if case .rect(let r) = self { return r }; return .zero }
    var scalar: Double { if case .scalar(let s) = self { return s }; return 0 }
    var transform: CGAffineTransform {
        if case .transform(let t) = self { return t }
        if case .transform3D(let t) = self { return t.matrix.affine }
        return .identity
    }
    var color: RGBA? { if case .color(let c) = self { return c }; return nil }
    var pathValue: Path? { if case .path(let p) = self { return p }; return nil }
    var numbers: [Double] { if case .numbers(let v) = self { return v }; return [] }
    var colors: [RGBA] { if case .colors(let v) = self { return v }; return [] }
}
