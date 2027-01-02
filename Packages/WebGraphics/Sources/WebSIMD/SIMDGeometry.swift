// simd's geometric predicates and quaternion curves: orientation of two or three vectors and of
// three or four points (`simd_orient`), whether a point lies inside the circle through three
// points or the sphere through four (`simd_incircle`, `simd_insphere`), and the quaternion Bézier
// and spline curves (`simd_bezier`, `simd_spline`), for floats and doubles. The predicates are the
// plain determinants, positive for positively oriented arguments; WebSIMDTests holds them and the
// curves to Apple's simd on macOS.
import WebGraphics   // the platform-independent trigonometry

// MARK: Orientation

/// Positive when `x` turns counterclockwise to `y`: the determinant of the two columns.
public func simd_orient<T: BinaryFloatingPoint>(_ x: SIMD2<T>, _ y: SIMD2<T>) -> T { x.x * y.y - x.y * y.x }
/// Positive when the points `a`, `b` and `c` run counterclockwise.
public func simd_orient<T: BinaryFloatingPoint>(_ a: SIMD2<T>, _ b: SIMD2<T>, _ c: SIMD2<T>) -> T { simd_orient(a - c, b - c) }
/// The determinant of the three columns: positive when they are positively oriented.
public func simd_orient<T: BinaryFloatingPoint>(_ x: SIMD3<T>, _ y: SIMD3<T>, _ z: SIMD3<T>) -> T { simd_dot(x, simd_cross(y, z)) }
/// The orientation of the four points, measured from the last.
public func simd_orient<T: BinaryFloatingPoint>(_ a: SIMD3<T>, _ b: SIMD3<T>, _ c: SIMD3<T>, _ d: SIMD3<T>) -> T {
    simd_orient(a - d, b - d, c - d)
}

/// Positive when `x` lies inside the circle through `a`, `b` and `c` (positively oriented),
/// negative outside, zero on it.
public func simd_incircle<T: BinaryFloatingPoint>(_ x: SIMD2<T>, _ a: SIMD2<T>, _ b: SIMD2<T>, _ c: SIMD2<T>) -> T {
    func lifted(_ p: SIMD2<T>) -> SIMD3<T> {
        let d = p - x
        return SIMD3(d.x, d.y, simd_dot(d, d))
    }
    return simd_dot(lifted(a), simd_cross(lifted(b), lifted(c)))
}

/// Positive when `x` lies inside the sphere through `a`, `b`, `c` and `d` (positively oriented),
/// negative outside, zero on it.
public func simd_insphere<T: BinaryFloatingPoint>(_ x: SIMD3<T>, _ a: SIMD3<T>, _ b: SIMD3<T>, _ c: SIMD3<T>, _ d: SIMD3<T>) -> T {
    let pa = a - x, pb = b - x, pc = c - x, pd = d - x
    let wa = simd_dot(pa, pa), wb = simd_dot(pb, pb), wc = simd_dot(pc, pc), wd = simd_dot(pd, pd)
    // The 4x4 determinant of the rows (p − x, |p − x|²), along its last column.
    let t0: T = -wa * simd_orient(pb, pc, pd)
    let t1: T = wb * simd_orient(pa, pc, pd)
    let t2: T = -wc * simd_orient(pa, pb, pd)
    let t3: T = wd * simd_orient(pa, pb, pc)
    return t0 + t1 + t2 + t3
}

// MARK: Quaternion curves

/// Quaternions as (ix, iy, iz, r) vectors, for the curves' shared arithmetic.
enum _QuaternionCurve {
    static func multiply<T: BinaryFloatingPoint>(_ a: SIMD4<T>, _ b: SIMD4<T>) -> SIMD4<T> {
        let av = SIMD3(a.x, a.y, a.z), bv = SIMD3(b.x, b.y, b.z)
        let v = a.w * bv + b.w * av + simd_cross(av, bv)
        return SIMD4(v, a.w * b.w - simd_dot(av, bv))
    }

    static func inverse<T: BinaryFloatingPoint>(_ q: SIMD4<T>) -> SIMD4<T> {
        let l2 = simd_dot(q, q)
        return l2 > 0 ? SIMD4(-q.x, -q.y, -q.z, q.w) / l2 : q
    }

    static func log<T: BinaryFloatingPoint>(_ q: SIMD4<T>) -> SIMD4<T> {
        let v = SIMD3(q.x, q.y, q.z)
        let length = Double(simd_length(q)), vl = Double(simd_length(v))
        let angle = _atan2(vl, Double(q.w))
        let scale: Double = vl > 0 ? angle / vl : 0
        return SIMD4(v * T(scale), T(_log(length)))
    }

    static func exp<T: BinaryFloatingPoint>(_ q: SIMD4<T>) -> SIMD4<T> {
        let v = SIMD3(q.x, q.y, q.z)
        let vl = Double(simd_length(v))
        let e = _exp(Double(q.w))
        let scale: Double = vl > 0 ? e * _sin(vl) / vl : 0
        return SIMD4(v * T(scale), T(e * _cos(vl)))
    }

    /// The spherical interpolation from `q0` to `q1` as given, not by the shorter arc.
    static func slerp<T: BinaryFloatingPoint>(_ q0: SIMD4<T>, _ q1: SIMD4<T>, _ t: T) -> SIMD4<T> {
        let l0 = simd_length(q0), l1 = simd_length(q1)
        guard l0 > 0, l1 > 0 else { return q0 }
        let d = Double(simd_dot(q0, q1) / (l0 * l1))
        if d > 0.9995 { return simd_normalize(q0 + (q1 - q0) * t) }
        let theta = _acos(Swift.min(Swift.max(d, -1), 1))
        let s = _sin(theta)
        let w0 = _sin((1 - Double(t)) * theta) / s, w1 = _sin(Double(t) * theta) / s
        return q0 * T(w0) + q1 * T(w1)
    }

    static func bezier<T: BinaryFloatingPoint>(_ q0: SIMD4<T>, _ q1: SIMD4<T>, _ q2: SIMD4<T>, _ q3: SIMD4<T>, _ t: T) -> SIMD4<T> {
        let q01 = slerp(q0, q1, t), q12 = slerp(q1, q2, t), q23 = slerp(q2, q3, t)
        return slerp(slerp(q01, q12, t), slerp(q12, q23, t), t)
    }

    /// The control point between `q1`'s neighbours that keeps a spline smooth through `q1`.
    static func intermediate<T: BinaryFloatingPoint>(_ q0: SIMD4<T>, _ q1: SIMD4<T>, _ q2: SIMD4<T>) -> SIMD4<T> {
        let inverse1 = inverse(q1)
        // The logarithms of q·q1⁻¹, taken on the right, as Apple's simd_spline does (its
        // answers measured on macOS 27 match this form and not q1⁻¹·q's).
        let sum = log(multiply(q2, inverse1)) + log(multiply(q0, inverse1))
        return simd_normalize(multiply(q1, exp(sum * T(-0.25))))
    }

    /// A smooth curve through `q1` at 0 and `q2` at 1, shaped by their neighbours `q0` and `q3`.
    static func spline<T: BinaryFloatingPoint>(_ q0: SIMD4<T>, _ q1: SIMD4<T>, _ q2: SIMD4<T>, _ q3: SIMD4<T>, _ t: T) -> SIMD4<T> {
        // Each neighbour on the side of the sphere nearer its partner.
        let near0 = simd_dot(q0, q1) < 0 ? -q0 : q0
        let near2 = simd_dot(q1, q2) < 0 ? -q2 : q2
        let near3 = simd_dot(near2, q3) < 0 ? -q3 : q3
        let a = intermediate(near0, q1, near2), b = intermediate(q1, near2, near3)
        return slerp(slerp(q1, near2, t), slerp(a, b, t), 2 * t * (1 - t))
    }
}

/// A cubic Bézier curve through `q0` at 0 and `q3` at 1, with `q1` and `q2` as its control points.
public func simd_bezier(_ q0: simd_quatf, _ q1: simd_quatf, _ q2: simd_quatf, _ q3: simd_quatf, _ t: Float) -> simd_quatf {
    simd_quatf(vector: _QuaternionCurve.bezier(q0.vector, q1.vector, q2.vector, q3.vector, t))
}
public func simd_bezier(_ q0: simd_quatd, _ q1: simd_quatd, _ q2: simd_quatd, _ q3: simd_quatd, _ t: Double) -> simd_quatd {
    simd_quatd(vector: _QuaternionCurve.bezier(q0.vector, q1.vector, q2.vector, q3.vector, t))
}

/// A smooth curve from `q1` at 0 to `q2` at 1, shaped by `q0` before it and `q3` after it.
public func simd_spline(_ q0: simd_quatf, _ q1: simd_quatf, _ q2: simd_quatf, _ q3: simd_quatf, _ t: Float) -> simd_quatf {
    simd_quatf(vector: _QuaternionCurve.spline(q0.vector, q1.vector, q2.vector, q3.vector, t))
}
public func simd_spline(_ q0: simd_quatd, _ q1: simd_quatd, _ q2: simd_quatd, _ q3: simd_quatd, _ t: Double) -> simd_quatd {
    simd_quatd(vector: _QuaternionCurve.spline(q0.vector, q1.vector, q2.vector, q3.vector, t))
}
