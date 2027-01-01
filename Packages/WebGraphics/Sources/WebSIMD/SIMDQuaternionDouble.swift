// simd's double-precision quaternions (simd_quatd), made from the float ones' text
// (SIMDMatrices.swift) with Double for Float: rotations from an angle and axis, between two
// directions and from a rotation matrix, the Hamilton product, acting on a vector, the matrices a
// rotation makes and the spherical interpolations.
import WebGraphics   // the platform-independent trigonometry

/// A quaternion of doubles: `vector` is (ix, iy, iz, r). A unit quaternion is a rotation.
public struct simd_quatd: Sendable, Equatable, CustomStringConvertible {
    public var vector: simd_double4

    public init() { vector = .zero }
    public init(vector: simd_double4) { self.vector = vector }
    public init(ix: Double, iy: Double, iz: Double, r: Double) { vector = simd_double4(ix, iy, iz, r) }
    public init(real: Double, imag: simd_double3) { vector = simd_double4(imag, real) }
    /// A turn of `angle` radians about `axis` (normalized here).
    public init(angle: Double, axis: simd_double3) {
        let n = simd_length(axis) > 0 ? simd_normalize(axis) : axis
        let half = angle / 2
        self.init(real: Double(_cos(Double(half))), imag: n * Double(_sin(Double(half))))
    }
    /// The shortest rotation taking the direction `from` to the direction `to`.
    public init(from: simd_double3, to: simd_double3) {
        let a = simd_normalize(from), b = simd_normalize(to)
        let d = simd_dot(a, b)
        if d < -0.999999 {
            // Opposite: half a turn about any axis at right angles to them.
            var axis = simd_cross(simd_double3(1, 0, 0), a)
            if simd_length(axis) < 1e-6 { axis = simd_cross(simd_double3(0, 1, 0), a) }
            self.init(angle: .pi, axis: axis)
            return
        }
        self = simd_quatd(real: 1 + d, imag: simd_cross(a, b)).normalized
    }
    /// The rotation a rotation matrix makes.
    public init(_ m: simd_double3x3) {
        // r(row, column) of the matrix that maps v to m * v.
        func r(_ row: Int, _ column: Int) -> Double { m[column, row] }
        let trace = r(0, 0) + r(1, 1) + r(2, 2)
        if trace > 0 {
            let s = (trace + 1).squareRoot() * 2
            self.init(ix: (r(2, 1) - r(1, 2)) / s, iy: (r(0, 2) - r(2, 0)) / s, iz: (r(1, 0) - r(0, 1)) / s, r: s / 4)
        } else if r(0, 0) > r(1, 1) && r(0, 0) > r(2, 2) {
            let s = (1 + r(0, 0) - r(1, 1) - r(2, 2)).squareRoot() * 2
            self.init(ix: s / 4, iy: (r(0, 1) + r(1, 0)) / s, iz: (r(0, 2) + r(2, 0)) / s, r: (r(2, 1) - r(1, 2)) / s)
        } else if r(1, 1) > r(2, 2) {
            let s = (1 + r(1, 1) - r(0, 0) - r(2, 2)).squareRoot() * 2
            self.init(ix: (r(0, 1) + r(1, 0)) / s, iy: s / 4, iz: (r(1, 2) + r(2, 1)) / s, r: (r(0, 2) - r(2, 0)) / s)
        } else {
            let s = (1 + r(2, 2) - r(0, 0) - r(1, 1)).squareRoot() * 2
            self.init(ix: (r(0, 2) + r(2, 0)) / s, iy: (r(1, 2) + r(2, 1)) / s, iz: s / 4, r: (r(1, 0) - r(0, 1)) / s)
        }
    }
    /// The rotation in a transform's upper 3x3.
    public init(_ m: simd_double4x4) {
        self.init(simd_double3x3(simd_double3(m.columns.0.x, m.columns.0.y, m.columns.0.z),
                                simd_double3(m.columns.1.x, m.columns.1.y, m.columns.1.z),
                                simd_double3(m.columns.2.x, m.columns.2.y, m.columns.2.z)))
    }

    public var real: Double {
        get { vector.w }
        set { vector.w = newValue }
    }
    public var imag: simd_double3 {
        get { simd_double3(vector.x, vector.y, vector.z) }
        set { vector = simd_double4(newValue, vector.w) }
    }
    public var length: Double { simd_length(vector) }
    public var normalized: simd_quatd { length > 0 ? simd_quatd(vector: vector / length) : self }
    public var conjugate: simd_quatd { simd_quatd(real: real, imag: -imag) }
    public var inverse: simd_quatd {
        let l2 = simd_length_squared(vector)
        return l2 > 0 ? simd_quatd(vector: conjugate.vector / l2) : self
    }
    /// The turn's angle in radians, 0...2π.
    public var angle: Double { 2 * Double(_atan2(Double(simd_length(imag)), Double(real))) }
    /// The turn's axis (x when there is no turn).
    public var axis: simd_double3 {
        let l = simd_length(imag)
        return l > 0 ? imag / l : simd_double3(1, 0, 0)
    }

    /// `v` turned by the rotation.
    public func act(_ v: simd_double3) -> simd_double3 {
        let t = 2 * simd_cross(imag, v)
        return v + real * t + simd_cross(imag, t)
    }

    /// `a * b` turns by `b`, then `a` (the Hamilton product).
    public static func * (a: simd_quatd, b: simd_quatd) -> simd_quatd {
        simd_quatd(real: a.real * b.real - simd_dot(a.imag, b.imag),
                   imag: a.real * b.imag + b.real * a.imag + simd_cross(a.imag, b.imag))
    }
    public static func * (q: simd_quatd, s: Double) -> simd_quatd { simd_quatd(vector: q.vector * s) }
    public static func * (s: Double, q: simd_quatd) -> simd_quatd { q * s }
    public static func / (q: simd_quatd, s: Double) -> simd_quatd { simd_quatd(vector: q.vector / s) }
    public static func + (a: simd_quatd, b: simd_quatd) -> simd_quatd { simd_quatd(vector: a.vector + b.vector) }
    public static func - (a: simd_quatd, b: simd_quatd) -> simd_quatd { simd_quatd(vector: a.vector - b.vector) }
    public static prefix func - (q: simd_quatd) -> simd_quatd { simd_quatd(vector: -q.vector) }
    public static func *= (a: inout simd_quatd, b: simd_quatd) { a = a * b }

    public var description: String { "simd_quatd(real: \(real), imag: \(imag))" }
}


extension simd_double3x3 {
    /// The rotation a unit quaternion makes.
    public init(_ q: simd_quatd) {
        self.init(q.act(simd_double3(1, 0, 0)), q.act(simd_double3(0, 1, 0)), q.act(simd_double3(0, 0, 1)))
    }
}

extension simd_double4x4 {
    /// The rotation a unit quaternion makes.
    public init(_ q: simd_quatd) {
        let m = simd_double3x3(q)
        self.init(simd_double4(m.columns.0, 0), simd_double4(m.columns.1, 0), simd_double4(m.columns.2, 0), simd_double4(0, 0, 0, 1))
    }
}

// MARK: Functions

public func simd_mul(_ a: simd_quatd, _ b: simd_quatd) -> simd_quatd { a * b }
public func simd_matrix3x3(_ q: simd_quatd) -> simd_double3x3 { simd_double3x3(q) }
public func simd_matrix4x4(_ q: simd_quatd) -> simd_double4x4 { simd_double4x4(q) }
public func simd_quaternion(_ ix: Double, _ iy: Double, _ iz: Double, _ r: Double) -> simd_quatd { simd_quatd(ix: ix, iy: iy, iz: iz, r: r) }
public func simd_quaternion(_ angle: Double, _ axis: simd_double3) -> simd_quatd { simd_quatd(angle: angle, axis: axis) }
public func simd_quaternion(_ from: simd_double3, _ to: simd_double3) -> simd_quatd { simd_quatd(from: from, to: to) }
public func simd_quaternion(_ m: simd_double3x3) -> simd_quatd { simd_quatd(m) }
public func simd_quaternion(_ m: simd_double4x4) -> simd_quatd { simd_quatd(m) }
public func simd_act(_ q: simd_quatd, _ v: simd_double3) -> simd_double3 { q.act(v) }
public func simd_normalize(_ q: simd_quatd) -> simd_quatd { q.normalized }
public func simd_length(_ q: simd_quatd) -> Double { q.length }
public func simd_inverse(_ q: simd_quatd) -> simd_quatd { q.inverse }
public func simd_conjugate(_ q: simd_quatd) -> simd_quatd { q.conjugate }
public func simd_angle(_ q: simd_quatd) -> Double { q.angle }
public func simd_axis(_ q: simd_quatd) -> simd_double3 { q.axis }
public func simd_dot(_ a: simd_quatd, _ b: simd_quatd) -> Double { simd_dot(a.vector, b.vector) }
/// The rotation `t` of the way from `q0` to `q1` along the shorter arc.
public func simd_slerp(_ q0: simd_quatd, _ q1: simd_quatd, _ t: Double) -> simd_quatd {
    var b = q1
    var d = simd_dot(q0.vector, b.vector)
    if d < 0 { b = -b; d = -d }
    if d > 0.9995 { return simd_quatd(vector: q0.vector + (b.vector - q0.vector) * t).normalized }
    let theta = Double(_acos(Double(Swift.min(Swift.max(d, -1), 1))))
    let s = Double(_sin(Double(theta)))
    let w0 = Double(_sin(Double((1 - t) * theta))) / s, w1 = Double(_sin(Double(t * theta))) / s
    return simd_quatd(vector: q0.vector * w0 + b.vector * w1)
}
public func simd_slerp_longest(_ q0: simd_quatd, _ q1: simd_quatd, _ t: Double) -> simd_quatd { simd_slerp(q0, -q1, t) }
