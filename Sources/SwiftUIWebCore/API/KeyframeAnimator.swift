// KeyframeAnimator: drives a value along keyframe tracks (linear, cubic, spring and move
// keyframes per animatable property) and rebuilds its content every frame with the value.
// `KeyframeTimeline` exposes the same evaluation for direct use.

/// A view that animates a value through keyframes and renders content with it.
public struct KeyframeAnimator<Value, KeyframePath: Keyframes, Content: View>: View where KeyframePath.Value == Value {
    package let initialValue: Value
    package let trigger: _AnyEquatable?
    package let repeating: Bool
    package let content: (Value) -> Content
    package let keyframes: (Value) -> KeyframePath

    /// Plays the keyframes when the view appears, once or repeatedly.
    public init(initialValue: Value, repeating: Bool = false, @ViewBuilder content: @escaping (Value) -> Content,
                @KeyframesBuilder<Value> keyframes: @escaping (Value) -> KeyframePath) {
        self.initialValue = initialValue
        self.trigger = nil
        self.repeating = repeating
        self.content = content
        self.keyframes = keyframes
    }

    /// Plays the keyframes each time `trigger` changes.
    public init(initialValue: Value, trigger: some Equatable, @ViewBuilder content: @escaping (Value) -> Content,
                @KeyframesBuilder<Value> keyframes: @escaping (Value) -> KeyframePath) {
        self.initialValue = initialValue
        self.trigger = _AnyEquatable(trigger)
        self.repeating = false
        self.content = content
        self.keyframes = keyframes
    }

    public var body: Never { fatalError("KeyframeAnimator is a primitive view") }

    public static func _makeNode(_ context: _NodeContext<KeyframeAnimator<Value, KeyframePath, Content>>) -> TypedNode<KeyframeAnimator<Value, KeyframePath, Content>> {
        KeyframeAnimatorNode(context)
    }
}

extension View {
    /// Animates a value through keyframes when the view appears (once or repeatedly), restyling this view with it.
    public func keyframeAnimator<Value, KeyframePath: Keyframes, V: View>(
        initialValue: Value, repeating: Bool = false,
        @ViewBuilder content: @escaping (PlaceholderContentView<Self>, Value) -> V,
        @KeyframesBuilder<Value> keyframes: @escaping (Value) -> KeyframePath
    ) -> some View where KeyframePath.Value == Value {
        let placeholder = PlaceholderContentView(self)
        return KeyframeAnimator(initialValue: initialValue, repeating: repeating, content: { content(placeholder, $0) }, keyframes: keyframes)
    }

    /// Animates a value through keyframes whenever `trigger` changes, restyling this view with it.
    public func keyframeAnimator<Value, KeyframePath: Keyframes, V: View>(
        initialValue: Value, trigger: some Equatable,
        @ViewBuilder content: @escaping (PlaceholderContentView<Self>, Value) -> V,
        @KeyframesBuilder<Value> keyframes: @escaping (Value) -> KeyframePath
    ) -> some View where KeyframePath.Value == Value {
        let placeholder = PlaceholderContentView(self)
        return KeyframeAnimator(initialValue: initialValue, trigger: trigger, content: { content(placeholder, $0) }, keyframes: keyframes)
    }
}

// MARK: - Keyframes

/// A set of keyframe tracks over `Value`: each track drives one animatable property.
public protocol Keyframes<Value> {
    associatedtype Value
    var _tracks: [_AnyKeyframeTrack<Value>] { get }
}

/// A keyframe track's content: the keyframes in order.
public protocol KeyframeTrackContent<Value> {
    associatedtype Value: Animatable
    var _segments: [_KeyframeSegment<Value>] { get }
}

/// One keyframe track: the keyframes applied to `keyPath` of the value.
public struct KeyframeTrack<Root, Value: Animatable, Content: KeyframeTrackContent<Value>>: Keyframes {
    package let keyPath: WritableKeyPath<Root, Value>
    package let content: Content

    public init(_ keyPath: WritableKeyPath<Root, Value>, @KeyframeTrackContentBuilder<Value> content: () -> Content) {
        self.keyPath = keyPath
        self.content = content()
    }

    public var _tracks: [_AnyKeyframeTrack<Root>] {
        [_AnyKeyframeTrack(keyPath: keyPath, segments: content._segments)]
    }
}

extension KeyframeTrack where Root == Value {
    /// A track over the value itself.
    public init(@KeyframeTrackContentBuilder<Value> content: () -> Content) {
        self.init(\.self, content: content)
    }
}

extension _AnyKeyframeTrack where Root: Animatable {
    /// A track of keyframes written bare, over the value itself.
    package init(bare segments: [_KeyframeSegment<Root>]) {
        self.init(keyPath: \.self, segments: segments)
        bareSegments = segments
        joining = { next in
            guard let more = next.bareSegments as? [_KeyframeSegment<Root>] else { return nil }
            return _AnyKeyframeTrack(bare: segments + more)
        }
    }
}

/// A group of tracks (the result of `KeyframesBuilder`).
public struct _KeyframeTrackGroup<Value>: Keyframes {
    public let _tracks: [_AnyKeyframeTrack<Value>]
    package init(_ tracks: [_AnyKeyframeTrack<Value>]) { _tracks = tracks }
}

@resultBuilder
public enum KeyframesBuilder<Value> {
    public static func buildExpression<K: Keyframes>(_ expression: K) -> _KeyframeTrackGroup<Value> where K.Value == Value {
        _KeyframeTrackGroup(expression._tracks)
    }
    public static func buildBlock(_ components: _KeyframeTrackGroup<Value>...) -> _KeyframeTrackGroup<Value> {
        _KeyframeTrackGroup(_AnyKeyframeTrack.joiningBare(components.flatMap(\._tracks)))
    }
    public static func buildOptional(_ component: _KeyframeTrackGroup<Value>?) -> _KeyframeTrackGroup<Value> {
        component ?? _KeyframeTrackGroup([])
    }
    public static func buildEither(first component: _KeyframeTrackGroup<Value>) -> _KeyframeTrackGroup<Value> { component }
    public static func buildEither(second component: _KeyframeTrackGroup<Value>) -> _KeyframeTrackGroup<Value> { component }
    public static func buildArray(_ components: [_KeyframeTrackGroup<Value>]) -> _KeyframeTrackGroup<Value> {
        _KeyframeTrackGroup(_AnyKeyframeTrack.joiningBare(components.flatMap(\._tracks)))
    }
    public static func buildFinalResult(_ component: _KeyframeTrackGroup<Value>) -> _KeyframeTrackGroup<Value> { component }
    public static func buildBlock() -> _KeyframeTrackGroup<Value> { _KeyframeTrackGroup([]) }
    public static func buildPartialBlock(first: _KeyframeTrackGroup<Value>) -> _KeyframeTrackGroup<Value> { first }
    /// Tracks one after another: bare keyframes either side of the join run as one track.
    public static func buildPartialBlock(accumulated: _KeyframeTrackGroup<Value>, next: _KeyframeTrackGroup<Value>) -> _KeyframeTrackGroup<Value> {
        _KeyframeTrackGroup(_AnyKeyframeTrack.joiningBare(accumulated._tracks + next._tracks))
    }
}

extension KeyframesBuilder where Value: Animatable {
    /// A keyframe written bare: a track over the value itself, joined with the bare keyframes
    /// around it (`LinearKeyframe(0.2, duration: 0.08)` straight in `keyframeAnimator`).
    public static func buildExpression<K: KeyframeTrackContent>(_ expression: K) -> _KeyframeTrackGroup<Value> where K.Value == Value {
        _KeyframeTrackGroup([_AnyKeyframeTrack(bare: expression._segments)])
    }
}

/// The keyframes of a track (the result of `KeyframeTrackContentBuilder`).
public struct _KeyframeList<Value: Animatable>: KeyframeTrackContent {
    public let _segments: [_KeyframeSegment<Value>]
    package init(_ segments: [_KeyframeSegment<Value>]) { _segments = segments }
}

@resultBuilder
public enum KeyframeTrackContentBuilder<Value: Animatable> {
    public static func buildExpression<K: KeyframeTrackContent>(_ expression: K) -> _KeyframeList<Value> where K.Value == Value {
        _KeyframeList(expression._segments)
    }
    public static func buildBlock(_ components: _KeyframeList<Value>...) -> _KeyframeList<Value> {
        _KeyframeList(components.flatMap(\._segments))
    }
    public static func buildOptional(_ component: _KeyframeList<Value>?) -> _KeyframeList<Value> { component ?? _KeyframeList([]) }
    public static func buildEither(first component: _KeyframeList<Value>) -> _KeyframeList<Value> { component }
    public static func buildEither(second component: _KeyframeList<Value>) -> _KeyframeList<Value> { component }
    public static func buildArray(_ components: [_KeyframeList<Value>]) -> _KeyframeList<Value> { _KeyframeList(components.flatMap(\._segments)) }
    public static func buildFinalResult(_ component: _KeyframeList<Value>) -> _KeyframeList<Value> { component }
    public static func buildBlock() -> _KeyframeList<Value> { _KeyframeList([]) }
    public static func buildPartialBlock(first: _KeyframeList<Value>) -> _KeyframeList<Value> { first }
    public static func buildPartialBlock(accumulated: _KeyframeList<Value>, next: _KeyframeList<Value>) -> _KeyframeList<Value> {
        _KeyframeList(accumulated._segments + next._segments)
    }
}

// MARK: Keyframe kinds

/// One keyframe: the value to reach, how long it takes and how it gets there.
public struct _KeyframeSegment<Value: Animatable> {
    package enum Kind {
        case linear(UnitCurve)
        case cubic(startVelocity: Value.AnimatableData?, endVelocity: Value.AnimatableData?)
        case spring(Spring, startVelocity: Value.AnimatableData?)
        case move
    }
    package var to: Value
    package var duration: Double
    package var kind: Kind
}

/// Interpolates linearly (through `timingCurve`) to the value.
public struct LinearKeyframe<Value: Animatable>: KeyframeTrackContent {
    package let segment: _KeyframeSegment<Value>
    public init(_ to: Value, duration: Double, timingCurve: UnitCurve = .linear) {
        segment = _KeyframeSegment(to: to, duration: duration, kind: .linear(timingCurve))
    }
    public var _segments: [_KeyframeSegment<Value>] { [segment] }
}

/// A smooth cubic curve through the value, with velocities derived from the neighbours unless given.
public struct CubicKeyframe<Value: Animatable>: KeyframeTrackContent {
    package let segment: _KeyframeSegment<Value>
    public init(_ to: Value, duration: Double, startVelocity: Value? = nil, endVelocity: Value? = nil) {
        segment = _KeyframeSegment(to: to, duration: duration,
                                   kind: .cubic(startVelocity: startVelocity?.animatableData, endVelocity: endVelocity?.animatableData))
    }
    public var _segments: [_KeyframeSegment<Value>] { [segment] }
}

/// A spring motion to the value: the spring's settling time unless a duration is given.
public struct SpringKeyframe<Value: Animatable>: KeyframeTrackContent {
    package let segment: _KeyframeSegment<Value>
    public init(_ to: Value, duration: Double? = nil, spring: Spring = .smooth, startVelocity: Value? = nil) {
        segment = _KeyframeSegment(to: to, duration: duration ?? spring.settlingDuration,
                                   kind: .spring(spring, startVelocity: startVelocity?.animatableData))
    }
    public var _segments: [_KeyframeSegment<Value>] { [segment] }
}

/// Jumps to the value.
public struct MoveKeyframe<Value: Animatable>: KeyframeTrackContent {
    package let segment: _KeyframeSegment<Value>
    public init(_ to: Value) { segment = _KeyframeSegment(to: to, duration: 0, kind: .move) }
    public var _segments: [_KeyframeSegment<Value>] { [segment] }
}

// MARK: Evaluation

/// A track with its key path erased: evaluates one property of `Root` at a time.
public struct _AnyKeyframeTrack<Root> {
    package let duration: Double
    package let apply: (inout Root, Double) -> Void
    /// Keyframes written bare in a `KeyframesBuilder` (a track over the value itself): joins the
    /// next such track into one track that runs after this one's keyframes, or `nil`.
    package var joining: ((_AnyKeyframeTrack<Root>) -> _AnyKeyframeTrack<Root>?)?
    package var bareSegments: Any?

    package init<Value: Animatable>(keyPath: WritableKeyPath<Root, Value>, segments: [_KeyframeSegment<Value>]) {
        let duration = segments.reduce(0) { $0 + $1.duration }
        self.duration = duration
        apply = { root, time in
            let start = root[keyPath: keyPath]
            root[keyPath: keyPath] = Self.evaluate(segments, from: start, at: time)
        }
    }

    /// Joins consecutive bare keyframes into one track: written one after another they run one
    /// after another, where separate tracks would all start at once.
    package static func joiningBare(_ tracks: [_AnyKeyframeTrack<Root>]) -> [_AnyKeyframeTrack<Root>] {
        var result: [_AnyKeyframeTrack<Root>] = []
        for track in tracks {
            if let last = result.last, let joined = last.joining?(track) {
                result[result.count - 1] = joined
            } else {
                result.append(track)
            }
        }
        return result
    }

    /// The value at `time` along `segments` starting from `initial` (SwiftUI's rule: a value
    /// past the end holds the last keyframe).
    package static func evaluate<Value: Animatable>(_ segments: [_KeyframeSegment<Value>], from initial: Value, at time: Double) -> Value {
        guard !segments.isEmpty else { return initial }
        // Keyframe times and values along the track.
        var times: [Double] = [0]
        var values: [Value.AnimatableData] = [initial.animatableData]
        for segment in segments {
            times.append(times.last! + segment.duration)
            values.append(segment.to.animatableData)
        }
        if time >= times.last! { return segments.last!.to }
        if time <= 0 { return initial }
        var index = 0
        while index + 1 < segments.count, time >= times[index + 1] { index += 1 }
        let segment = segments[index]
        let from = values[index], to = values[index + 1]
        let span = max(segment.duration, 1e-9)
        let u = min(1, max(0, (time - times[index]) / span))
        var result: Value.AnimatableData
        switch segment.kind {
        case .move:
            result = u >= 1 ? to : from
        case .linear(let curve):
            result = lerp(from, to, curve.value(at: u))
        case .spring(let spring, let startVelocity):
            let animation = spring.animation
            let factor = animation.value(at: u * animation.duration)
            result = lerp(from, to, factor)
            if let v = startVelocity {
                // The initial velocity adds a decaying displacement.
                var kick = v
                kick.scale(by: u * (1 - u) * (1 - u) * span)
                result += kick
            }
        case .cubic(let startVelocity, let endVelocity):
            // Catmull-Rom velocities from the neighbouring keyframes unless given.
            func velocity(at k: Int) -> Value.AnimatableData {
                let before = max(0, k - 1), after = min(values.count - 1, k + 1)
                let dt = times[after] - times[before]
                guard dt > 0 else { return .zero }
                var v = values[after] - values[before]
                v.scale(by: 1 / dt)
                return v
            }
            let m0 = startVelocity ?? velocity(at: index)
            let m1 = endVelocity ?? velocity(at: index + 1)
            result = hermite(from, to, m0, m1, u: u, span: span)
        }
        var value = initial
        value.animatableData = result
        return value
    }

    static func lerp<V: VectorArithmetic>(_ a: V, _ b: V, _ t: Double) -> V {
        var delta = b - a
        delta.scale(by: t)
        return a + delta
    }

    static func hermite<V: VectorArithmetic>(_ p0: V, _ p1: V, _ m0: V, _ m1: V, u: Double, span: Double) -> V {
        let u2 = u * u, u3 = u2 * u
        var a = p0; a.scale(by: 2 * u3 - 3 * u2 + 1)
        var b = m0; b.scale(by: (u3 - 2 * u2 + u) * span)
        var c = p1; c.scale(by: -2 * u3 + 3 * u2)
        var d = m1; d.scale(by: (u3 - u2) * span)
        return a + b + c + d
    }
}

/// Evaluates keyframes directly: the value at a time or progress.
public struct KeyframeTimeline<Value> {
    package let initialValue: Value
    package let tracks: [_AnyKeyframeTrack<Value>]

    public init<K: Keyframes>(initialValue: Value, @KeyframesBuilder<Value> content: () -> K) where K.Value == Value {
        self.initialValue = initialValue
        self.tracks = content()._tracks
    }

    package init(initialValue: Value, tracks: [_AnyKeyframeTrack<Value>]) {
        self.initialValue = initialValue
        self.tracks = tracks
    }

    /// The longest track's duration.
    public var duration: Double { tracks.map(\.duration).max() ?? 0 }

    public func value(time: Double) -> Value {
        var value = initialValue
        for track in tracks { track.apply(&value, time) }
        return value
    }

    public func value(progress: Double) -> Value { value(time: progress * duration) }
}

// MARK: UnitCurve (Spring is in Spring.swift)

/// A timing curve over the unit interval.
public struct UnitCurve: Hashable, Sendable {
    package enum Kind: Hashable, Sendable {
        case linear
        case bezier(Double, Double, Double, Double)
        /// A quarter circle: 0 easing in, 1 out, 2 in and out, 3 the inverse of in and out.
        case circular(Int)
    }
    package let kind: Kind

    public static let linear = UnitCurve(kind: .linear)
    public static let easeIn = UnitCurve(kind: .bezier(0.42, 0, 1, 1))
    public static let easeOut = UnitCurve(kind: .bezier(0, 0, 0.58, 1))
    public static let easeInOut = UnitCurve(kind: .bezier(0.42, 0, 0.58, 1))
    /// The circular curves are arcs of a circle, not Béziers: easing in is `1 - sqrt(1 - t²)`
    /// (0.134 at a half, velocity `t / sqrt(1 - t²)`, infinite at the end), easing out its
    /// mirror, and in-and-out the two at half size (asked of SwiftUI at seven points each,
    /// macOS 27.0.1).
    public static let circularEaseIn = UnitCurve(kind: .circular(0))
    public static let circularEaseOut = UnitCurve(kind: .circular(1))
    public static let circularEaseInOut = UnitCurve(kind: .circular(2))

    public static func bezier(startControlPoint: UnitPoint, endControlPoint: UnitPoint) -> UnitCurve {
        UnitCurve(kind: .bezier(startControlPoint.x, startControlPoint.y, endControlPoint.x, endControlPoint.y))
    }

    /// The curve's value at `progress`.
    public func value(at progress: Double) -> Double {
        switch kind {
        case .linear: return min(1, max(0, progress))
        case .bezier(let x1, let y1, let x2, let y2):
            return Animation.timingCurve(x1, y1, x2, y2, duration: 1).value(at: min(1, max(0, progress)))
        case .circular(let form):
            let t = min(1, max(0, progress))
            func arc(_ u: Double) -> Double { 1 - (max(1 - u * u, 0)).squareRoot() }
            switch form {
            case 0: return arc(t)
            case 1: return 1 - arc(1 - t)
            case 2: return t < 0.5 ? arc(2 * t) / 2 : 1 - arc(2 - 2 * t) / 2
            default: return t < 0.5 ? (1 - arc(1 - 2 * t)) / 2 : 1 - (1 - arc(2 * t - 1)) / 2
            }
        }
    }

    /// The rate of change of the curve's value at `progress`.
    public func velocity(at progress: Double) -> Double {
        switch kind {
        case .linear: return 1
        case .bezier(let x1, let y1, let x2, let y2):
            let u = min(1, max(0, progress))
            // The curve parameter where x reaches `u` (x rises monotonically for valid points).
            var low = 0.0, high = 1.0
            for _ in 0..<40 {
                let mid = (low + high) / 2
                if Self.cubic(mid, x1, x2) < u { low = mid } else { high = mid }
            }
            let t = (low + high) / 2
            let dx = Self.slope(t, x1, x2), dy = Self.slope(t, y1, y2)
            if abs(dx) < 1e-12 { return dy == 0 ? 0 : (dy > 0 ? .infinity : -.infinity) }
            return dy / dx
        case .circular(let form):
            let t = min(1, max(0, progress))
            func slope(_ u: Double) -> Double { u >= 1 ? .infinity : u / (1 - u * u).squareRoot() }
            switch form {
            case 0: return slope(t)
            case 1: return slope(1 - t)
            case 2: return t < 0.5 ? slope(2 * t) : t > 0.5 ? slope(2 - 2 * t) : .infinity
            default: return t < 0.5 ? slope(1 - 2 * t) : slope(2 * t - 1)
            }
        }
    }

    /// The inverse curve: the progress at which this curve reaches a value.
    public var inverse: UnitCurve {
        switch kind {
        case .linear: return .linear
        case .bezier(let x1, let y1, let x2, let y2): return UnitCurve(kind: .bezier(y1, x1, y2, x2))
        case .circular(let form): return UnitCurve(kind: .circular([1, 0, 3, 2][min(max(form, 0), 3)]))
        }
    }

    /// One coordinate of the Bézier through 0, `a`, `b` and 1 at parameter `t`.
    private static func cubic(_ t: Double, _ a: Double, _ b: Double) -> Double {
        let mt = 1 - t
        return 3 * mt * mt * t * a + 3 * mt * t * t * b + t * t * t
    }

    /// That coordinate's derivative with respect to `t`.
    private static func slope(_ t: Double, _ a: Double, _ b: Double) -> Double {
        let mt = 1 - t
        return 3 * mt * mt * a + 6 * mt * t * (b - a) + 3 * t * t * (1 - b)
    }
}
