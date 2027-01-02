// The rest of simd's matrix and quaternion vocabulary over WebSIMD's types: the relative form of
// `simd_almost_equal_elements`, the negation and the compound sums of the square matrices that
// lacked them, the quaternions' C functions for sums, differences, negation, scaling and their
// parts, their remaining compound operators and division, and the debug descriptions Apple's
// overlay gives matrices and quaternions ("simd_float2x2([[1.0, 0.0], [0.0, 1.0]])",
// "simd_quatf(real: 1.0, imag: SIMD3<Float>(0.0, 0.0, 0.0))").

/// The lanes as an array literal prints them ("[1.0, 0.0]"), as Apple's matrix descriptions show a column.
func _simd_arrayDescription<V: SIMD>(_ v: V) -> String { "[" + v.indices.map { "\(v[$0])" }.joined(separator: ", ") + "]" }

/// Whether every lane of `x` is within `tolerance` times its own size of `y`'s.
func _simd_relativelyClose<V: SIMD>(_ x: V, _ y: V, _ tolerance: V.Scalar) -> Bool where V.Scalar: BinaryFloatingPoint {
    x.indices.allSatisfy { (x[$0] - y[$0]).magnitude <= tolerance * x[$0].magnitude }
}

// MARK: - Float

/// Whether every element of `a` is within `tolerance` times its own size of `b`'s.
public func simd_almost_equal_elements_relative(_ a: simd_float2x2, _ b: simd_float2x2, _ tolerance: Float) -> Bool { _simd_relativelyClose(a.columns.0, b.columns.0, tolerance) && _simd_relativelyClose(a.columns.1, b.columns.1, tolerance) }
extension simd_float2x2: CustomDebugStringConvertible {
    public var debugDescription: String { "simd_float2x2([\(_simd_arrayDescription(columns.0)), \(_simd_arrayDescription(columns.1))])" }
}

/// Whether every element of `a` is within `tolerance` times its own size of `b`'s.
public func simd_almost_equal_elements_relative(_ a: simd_float2x3, _ b: simd_float2x3, _ tolerance: Float) -> Bool { _simd_relativelyClose(a.columns.0, b.columns.0, tolerance) && _simd_relativelyClose(a.columns.1, b.columns.1, tolerance) }
extension simd_float2x3: CustomDebugStringConvertible {
    public var debugDescription: String { "simd_float2x3([\(_simd_arrayDescription(columns.0)), \(_simd_arrayDescription(columns.1))])" }
}

/// Whether every element of `a` is within `tolerance` times its own size of `b`'s.
public func simd_almost_equal_elements_relative(_ a: simd_float2x4, _ b: simd_float2x4, _ tolerance: Float) -> Bool { _simd_relativelyClose(a.columns.0, b.columns.0, tolerance) && _simd_relativelyClose(a.columns.1, b.columns.1, tolerance) }
extension simd_float2x4: CustomDebugStringConvertible {
    public var debugDescription: String { "simd_float2x4([\(_simd_arrayDescription(columns.0)), \(_simd_arrayDescription(columns.1))])" }
}

/// Whether every element of `a` is within `tolerance` times its own size of `b`'s.
public func simd_almost_equal_elements_relative(_ a: simd_float3x2, _ b: simd_float3x2, _ tolerance: Float) -> Bool { _simd_relativelyClose(a.columns.0, b.columns.0, tolerance) && _simd_relativelyClose(a.columns.1, b.columns.1, tolerance) && _simd_relativelyClose(a.columns.2, b.columns.2, tolerance) }
extension simd_float3x2: CustomDebugStringConvertible {
    public var debugDescription: String { "simd_float3x2([\(_simd_arrayDescription(columns.0)), \(_simd_arrayDescription(columns.1)), \(_simd_arrayDescription(columns.2))])" }
}

/// Whether every element of `a` is within `tolerance` times its own size of `b`'s.
public func simd_almost_equal_elements_relative(_ a: simd_float3x3, _ b: simd_float3x3, _ tolerance: Float) -> Bool { _simd_relativelyClose(a.columns.0, b.columns.0, tolerance) && _simd_relativelyClose(a.columns.1, b.columns.1, tolerance) && _simd_relativelyClose(a.columns.2, b.columns.2, tolerance) }
extension simd_float3x3: CustomDebugStringConvertible {
    public var debugDescription: String { "simd_float3x3([\(_simd_arrayDescription(columns.0)), \(_simd_arrayDescription(columns.1)), \(_simd_arrayDescription(columns.2))])" }
}

/// Whether every element of `a` is within `tolerance` times its own size of `b`'s.
public func simd_almost_equal_elements_relative(_ a: simd_float3x4, _ b: simd_float3x4, _ tolerance: Float) -> Bool { _simd_relativelyClose(a.columns.0, b.columns.0, tolerance) && _simd_relativelyClose(a.columns.1, b.columns.1, tolerance) && _simd_relativelyClose(a.columns.2, b.columns.2, tolerance) }
extension simd_float3x4: CustomDebugStringConvertible {
    public var debugDescription: String { "simd_float3x4([\(_simd_arrayDescription(columns.0)), \(_simd_arrayDescription(columns.1)), \(_simd_arrayDescription(columns.2))])" }
}

/// Whether every element of `a` is within `tolerance` times its own size of `b`'s.
public func simd_almost_equal_elements_relative(_ a: simd_float4x2, _ b: simd_float4x2, _ tolerance: Float) -> Bool { _simd_relativelyClose(a.columns.0, b.columns.0, tolerance) && _simd_relativelyClose(a.columns.1, b.columns.1, tolerance) && _simd_relativelyClose(a.columns.2, b.columns.2, tolerance) && _simd_relativelyClose(a.columns.3, b.columns.3, tolerance) }
extension simd_float4x2: CustomDebugStringConvertible {
    public var debugDescription: String { "simd_float4x2([\(_simd_arrayDescription(columns.0)), \(_simd_arrayDescription(columns.1)), \(_simd_arrayDescription(columns.2)), \(_simd_arrayDescription(columns.3))])" }
}

/// Whether every element of `a` is within `tolerance` times its own size of `b`'s.
public func simd_almost_equal_elements_relative(_ a: simd_float4x3, _ b: simd_float4x3, _ tolerance: Float) -> Bool { _simd_relativelyClose(a.columns.0, b.columns.0, tolerance) && _simd_relativelyClose(a.columns.1, b.columns.1, tolerance) && _simd_relativelyClose(a.columns.2, b.columns.2, tolerance) && _simd_relativelyClose(a.columns.3, b.columns.3, tolerance) }
extension simd_float4x3: CustomDebugStringConvertible {
    public var debugDescription: String { "simd_float4x3([\(_simd_arrayDescription(columns.0)), \(_simd_arrayDescription(columns.1)), \(_simd_arrayDescription(columns.2)), \(_simd_arrayDescription(columns.3))])" }
}

/// Whether every element of `a` is within `tolerance` times its own size of `b`'s.
public func simd_almost_equal_elements_relative(_ a: simd_float4x4, _ b: simd_float4x4, _ tolerance: Float) -> Bool { _simd_relativelyClose(a.columns.0, b.columns.0, tolerance) && _simd_relativelyClose(a.columns.1, b.columns.1, tolerance) && _simd_relativelyClose(a.columns.2, b.columns.2, tolerance) && _simd_relativelyClose(a.columns.3, b.columns.3, tolerance) }
extension simd_float4x4: CustomDebugStringConvertible {
    public var debugDescription: String { "simd_float4x4([\(_simd_arrayDescription(columns.0)), \(_simd_arrayDescription(columns.1)), \(_simd_arrayDescription(columns.2)), \(_simd_arrayDescription(columns.3))])" }
}

extension simd_float3x3 {
    public static prefix func - (m: simd_float3x3) -> simd_float3x3 { simd_float3x3(-m.columns.0, -m.columns.1, -m.columns.2) }
    public static func += (a: inout simd_float3x3, b: simd_float3x3) { a = a + b }
    public static func -= (a: inout simd_float3x3, b: simd_float3x3) { a = a - b }
}

extension simd_float4x4 {
    public static prefix func - (m: simd_float4x4) -> simd_float4x4 { simd_float4x4(-m.columns.0, -m.columns.1, -m.columns.2, -m.columns.3) }
    public static func += (a: inout simd_float4x4, b: simd_float4x4) { a = a + b }
    public static func -= (a: inout simd_float4x4, b: simd_float4x4) { a = a - b }
}

extension simd_quatf: CustomDebugStringConvertible {
    public var debugDescription: String { "simd_quatf(real: \(real), imag: \(imag))" }
}

extension simd_quatf {
    public static func += (a: inout simd_quatf, b: simd_quatf) { a = a + b }
    public static func -= (a: inout simd_quatf, b: simd_quatf) { a = a - b }
    public static func *= (q: inout simd_quatf, s: Float) { q = q * s }
    public static func /= (q: inout simd_quatf, s: Float) { q = q / s }
    /// `a` times the inverse of `b`.
    public static func / (a: simd_quatf, b: simd_quatf) -> simd_quatf { a * b.inverse }
    public static func /= (a: inout simd_quatf, b: simd_quatf) { a = a / b }
}

public func simd_add(_ a: simd_quatf, _ b: simd_quatf) -> simd_quatf { a + b }
public func simd_sub(_ a: simd_quatf, _ b: simd_quatf) -> simd_quatf { a - b }
public func simd_negate(_ q: simd_quatf) -> simd_quatf { -q }
public func simd_mul(_ q: simd_quatf, _ s: Float) -> simd_quatf { q * s }
public func simd_mul(_ s: Float, _ q: simd_quatf) -> simd_quatf { q * s }
/// The real (scalar) part.
public func simd_real(_ q: simd_quatf) -> Float { q.real }
/// The imaginary (vector) part.
public func simd_imag(_ q: simd_quatf) -> simd_float3 { q.imag }
/// The quaternion whose (ix, iy, iz, r) are the vector's lanes.
public func simd_quaternion(_ xyzr: simd_float4) -> simd_quatf { simd_quatf(vector: xyzr) }

// MARK: - Double

/// Whether every element of `a` is within `tolerance` times its own size of `b`'s.
public func simd_almost_equal_elements_relative(_ a: simd_double2x2, _ b: simd_double2x2, _ tolerance: Double) -> Bool { _simd_relativelyClose(a.columns.0, b.columns.0, tolerance) && _simd_relativelyClose(a.columns.1, b.columns.1, tolerance) }
extension simd_double2x2: CustomDebugStringConvertible {
    public var debugDescription: String { "simd_double2x2([\(_simd_arrayDescription(columns.0)), \(_simd_arrayDescription(columns.1))])" }
}

/// Whether every element of `a` is within `tolerance` times its own size of `b`'s.
public func simd_almost_equal_elements_relative(_ a: simd_double2x3, _ b: simd_double2x3, _ tolerance: Double) -> Bool { _simd_relativelyClose(a.columns.0, b.columns.0, tolerance) && _simd_relativelyClose(a.columns.1, b.columns.1, tolerance) }
extension simd_double2x3: CustomDebugStringConvertible {
    public var debugDescription: String { "simd_double2x3([\(_simd_arrayDescription(columns.0)), \(_simd_arrayDescription(columns.1))])" }
}

/// Whether every element of `a` is within `tolerance` times its own size of `b`'s.
public func simd_almost_equal_elements_relative(_ a: simd_double2x4, _ b: simd_double2x4, _ tolerance: Double) -> Bool { _simd_relativelyClose(a.columns.0, b.columns.0, tolerance) && _simd_relativelyClose(a.columns.1, b.columns.1, tolerance) }
extension simd_double2x4: CustomDebugStringConvertible {
    public var debugDescription: String { "simd_double2x4([\(_simd_arrayDescription(columns.0)), \(_simd_arrayDescription(columns.1))])" }
}

/// Whether every element of `a` is within `tolerance` times its own size of `b`'s.
public func simd_almost_equal_elements_relative(_ a: simd_double3x2, _ b: simd_double3x2, _ tolerance: Double) -> Bool { _simd_relativelyClose(a.columns.0, b.columns.0, tolerance) && _simd_relativelyClose(a.columns.1, b.columns.1, tolerance) && _simd_relativelyClose(a.columns.2, b.columns.2, tolerance) }
extension simd_double3x2: CustomDebugStringConvertible {
    public var debugDescription: String { "simd_double3x2([\(_simd_arrayDescription(columns.0)), \(_simd_arrayDescription(columns.1)), \(_simd_arrayDescription(columns.2))])" }
}

/// Whether every element of `a` is within `tolerance` times its own size of `b`'s.
public func simd_almost_equal_elements_relative(_ a: simd_double3x3, _ b: simd_double3x3, _ tolerance: Double) -> Bool { _simd_relativelyClose(a.columns.0, b.columns.0, tolerance) && _simd_relativelyClose(a.columns.1, b.columns.1, tolerance) && _simd_relativelyClose(a.columns.2, b.columns.2, tolerance) }
extension simd_double3x3: CustomDebugStringConvertible {
    public var debugDescription: String { "simd_double3x3([\(_simd_arrayDescription(columns.0)), \(_simd_arrayDescription(columns.1)), \(_simd_arrayDescription(columns.2))])" }
}

/// Whether every element of `a` is within `tolerance` times its own size of `b`'s.
public func simd_almost_equal_elements_relative(_ a: simd_double3x4, _ b: simd_double3x4, _ tolerance: Double) -> Bool { _simd_relativelyClose(a.columns.0, b.columns.0, tolerance) && _simd_relativelyClose(a.columns.1, b.columns.1, tolerance) && _simd_relativelyClose(a.columns.2, b.columns.2, tolerance) }
extension simd_double3x4: CustomDebugStringConvertible {
    public var debugDescription: String { "simd_double3x4([\(_simd_arrayDescription(columns.0)), \(_simd_arrayDescription(columns.1)), \(_simd_arrayDescription(columns.2))])" }
}

/// Whether every element of `a` is within `tolerance` times its own size of `b`'s.
public func simd_almost_equal_elements_relative(_ a: simd_double4x2, _ b: simd_double4x2, _ tolerance: Double) -> Bool { _simd_relativelyClose(a.columns.0, b.columns.0, tolerance) && _simd_relativelyClose(a.columns.1, b.columns.1, tolerance) && _simd_relativelyClose(a.columns.2, b.columns.2, tolerance) && _simd_relativelyClose(a.columns.3, b.columns.3, tolerance) }
extension simd_double4x2: CustomDebugStringConvertible {
    public var debugDescription: String { "simd_double4x2([\(_simd_arrayDescription(columns.0)), \(_simd_arrayDescription(columns.1)), \(_simd_arrayDescription(columns.2)), \(_simd_arrayDescription(columns.3))])" }
}

/// Whether every element of `a` is within `tolerance` times its own size of `b`'s.
public func simd_almost_equal_elements_relative(_ a: simd_double4x3, _ b: simd_double4x3, _ tolerance: Double) -> Bool { _simd_relativelyClose(a.columns.0, b.columns.0, tolerance) && _simd_relativelyClose(a.columns.1, b.columns.1, tolerance) && _simd_relativelyClose(a.columns.2, b.columns.2, tolerance) && _simd_relativelyClose(a.columns.3, b.columns.3, tolerance) }
extension simd_double4x3: CustomDebugStringConvertible {
    public var debugDescription: String { "simd_double4x3([\(_simd_arrayDescription(columns.0)), \(_simd_arrayDescription(columns.1)), \(_simd_arrayDescription(columns.2)), \(_simd_arrayDescription(columns.3))])" }
}

/// Whether every element of `a` is within `tolerance` times its own size of `b`'s.
public func simd_almost_equal_elements_relative(_ a: simd_double4x4, _ b: simd_double4x4, _ tolerance: Double) -> Bool { _simd_relativelyClose(a.columns.0, b.columns.0, tolerance) && _simd_relativelyClose(a.columns.1, b.columns.1, tolerance) && _simd_relativelyClose(a.columns.2, b.columns.2, tolerance) && _simd_relativelyClose(a.columns.3, b.columns.3, tolerance) }
extension simd_double4x4: CustomDebugStringConvertible {
    public var debugDescription: String { "simd_double4x4([\(_simd_arrayDescription(columns.0)), \(_simd_arrayDescription(columns.1)), \(_simd_arrayDescription(columns.2)), \(_simd_arrayDescription(columns.3))])" }
}

extension simd_double2x2 {
    public static prefix func - (m: simd_double2x2) -> simd_double2x2 { simd_double2x2(-m.columns.0, -m.columns.1) }
    public static func += (a: inout simd_double2x2, b: simd_double2x2) { a = a + b }
    public static func -= (a: inout simd_double2x2, b: simd_double2x2) { a = a - b }
}

extension simd_double3x3 {
    public static prefix func - (m: simd_double3x3) -> simd_double3x3 { simd_double3x3(-m.columns.0, -m.columns.1, -m.columns.2) }
    public static func += (a: inout simd_double3x3, b: simd_double3x3) { a = a + b }
    public static func -= (a: inout simd_double3x3, b: simd_double3x3) { a = a - b }
}

extension simd_double4x4 {
    public static prefix func - (m: simd_double4x4) -> simd_double4x4 { simd_double4x4(-m.columns.0, -m.columns.1, -m.columns.2, -m.columns.3) }
    public static func += (a: inout simd_double4x4, b: simd_double4x4) { a = a + b }
    public static func -= (a: inout simd_double4x4, b: simd_double4x4) { a = a - b }
}

extension simd_quatd: CustomDebugStringConvertible {
    public var debugDescription: String { "simd_quatd(real: \(real), imag: \(imag))" }
}

extension simd_quatd {
    public static func += (a: inout simd_quatd, b: simd_quatd) { a = a + b }
    public static func -= (a: inout simd_quatd, b: simd_quatd) { a = a - b }
    public static func *= (q: inout simd_quatd, s: Double) { q = q * s }
    public static func /= (q: inout simd_quatd, s: Double) { q = q / s }
    /// `a` times the inverse of `b`.
    public static func / (a: simd_quatd, b: simd_quatd) -> simd_quatd { a * b.inverse }
    public static func /= (a: inout simd_quatd, b: simd_quatd) { a = a / b }
}

public func simd_add(_ a: simd_quatd, _ b: simd_quatd) -> simd_quatd { a + b }
public func simd_sub(_ a: simd_quatd, _ b: simd_quatd) -> simd_quatd { a - b }
public func simd_negate(_ q: simd_quatd) -> simd_quatd { -q }
public func simd_mul(_ q: simd_quatd, _ s: Double) -> simd_quatd { q * s }
public func simd_mul(_ s: Double, _ q: simd_quatd) -> simd_quatd { q * s }
/// The real (scalar) part.
public func simd_real(_ q: simd_quatd) -> Double { q.real }
/// The imaginary (vector) part.
public func simd_imag(_ q: simd_quatd) -> simd_double3 { q.imag }
/// The quaternion whose (ix, iy, iz, r) are the vector's lanes.
public func simd_quaternion(_ xyzr: simd_double4) -> simd_quatd { simd_quatd(vector: xyzr) }

// MARK: - Half

// Float16 is missing on Intel Macs, as Apple's half types are there (SIMDHalfMatrices.swift).
#if !(os(macOS) && arch(x86_64))

/// Whether every element of `a` is within `tolerance` times its own size of `b`'s.
public func simd_almost_equal_elements_relative(_ a: simd_half2x2, _ b: simd_half2x2, _ tolerance: Float16) -> Bool { _simd_relativelyClose(a.columns.0, b.columns.0, tolerance) && _simd_relativelyClose(a.columns.1, b.columns.1, tolerance) }
extension simd_half2x2: CustomDebugStringConvertible {
    public var debugDescription: String { "simd_half2x2([\(_simd_arrayDescription(columns.0)), \(_simd_arrayDescription(columns.1))])" }
}

/// Whether every element of `a` is within `tolerance` times its own size of `b`'s.
public func simd_almost_equal_elements_relative(_ a: simd_half2x3, _ b: simd_half2x3, _ tolerance: Float16) -> Bool { _simd_relativelyClose(a.columns.0, b.columns.0, tolerance) && _simd_relativelyClose(a.columns.1, b.columns.1, tolerance) }
extension simd_half2x3: CustomDebugStringConvertible {
    public var debugDescription: String { "simd_half2x3([\(_simd_arrayDescription(columns.0)), \(_simd_arrayDescription(columns.1))])" }
}

/// Whether every element of `a` is within `tolerance` times its own size of `b`'s.
public func simd_almost_equal_elements_relative(_ a: simd_half2x4, _ b: simd_half2x4, _ tolerance: Float16) -> Bool { _simd_relativelyClose(a.columns.0, b.columns.0, tolerance) && _simd_relativelyClose(a.columns.1, b.columns.1, tolerance) }
extension simd_half2x4: CustomDebugStringConvertible {
    public var debugDescription: String { "simd_half2x4([\(_simd_arrayDescription(columns.0)), \(_simd_arrayDescription(columns.1))])" }
}

/// Whether every element of `a` is within `tolerance` times its own size of `b`'s.
public func simd_almost_equal_elements_relative(_ a: simd_half3x2, _ b: simd_half3x2, _ tolerance: Float16) -> Bool { _simd_relativelyClose(a.columns.0, b.columns.0, tolerance) && _simd_relativelyClose(a.columns.1, b.columns.1, tolerance) && _simd_relativelyClose(a.columns.2, b.columns.2, tolerance) }
extension simd_half3x2: CustomDebugStringConvertible {
    public var debugDescription: String { "simd_half3x2([\(_simd_arrayDescription(columns.0)), \(_simd_arrayDescription(columns.1)), \(_simd_arrayDescription(columns.2))])" }
}

/// Whether every element of `a` is within `tolerance` times its own size of `b`'s.
public func simd_almost_equal_elements_relative(_ a: simd_half3x3, _ b: simd_half3x3, _ tolerance: Float16) -> Bool { _simd_relativelyClose(a.columns.0, b.columns.0, tolerance) && _simd_relativelyClose(a.columns.1, b.columns.1, tolerance) && _simd_relativelyClose(a.columns.2, b.columns.2, tolerance) }
extension simd_half3x3: CustomDebugStringConvertible {
    public var debugDescription: String { "simd_half3x3([\(_simd_arrayDescription(columns.0)), \(_simd_arrayDescription(columns.1)), \(_simd_arrayDescription(columns.2))])" }
}

/// Whether every element of `a` is within `tolerance` times its own size of `b`'s.
public func simd_almost_equal_elements_relative(_ a: simd_half3x4, _ b: simd_half3x4, _ tolerance: Float16) -> Bool { _simd_relativelyClose(a.columns.0, b.columns.0, tolerance) && _simd_relativelyClose(a.columns.1, b.columns.1, tolerance) && _simd_relativelyClose(a.columns.2, b.columns.2, tolerance) }
extension simd_half3x4: CustomDebugStringConvertible {
    public var debugDescription: String { "simd_half3x4([\(_simd_arrayDescription(columns.0)), \(_simd_arrayDescription(columns.1)), \(_simd_arrayDescription(columns.2))])" }
}

/// Whether every element of `a` is within `tolerance` times its own size of `b`'s.
public func simd_almost_equal_elements_relative(_ a: simd_half4x2, _ b: simd_half4x2, _ tolerance: Float16) -> Bool { _simd_relativelyClose(a.columns.0, b.columns.0, tolerance) && _simd_relativelyClose(a.columns.1, b.columns.1, tolerance) && _simd_relativelyClose(a.columns.2, b.columns.2, tolerance) && _simd_relativelyClose(a.columns.3, b.columns.3, tolerance) }
extension simd_half4x2: CustomDebugStringConvertible {
    public var debugDescription: String { "simd_half4x2([\(_simd_arrayDescription(columns.0)), \(_simd_arrayDescription(columns.1)), \(_simd_arrayDescription(columns.2)), \(_simd_arrayDescription(columns.3))])" }
}

/// Whether every element of `a` is within `tolerance` times its own size of `b`'s.
public func simd_almost_equal_elements_relative(_ a: simd_half4x3, _ b: simd_half4x3, _ tolerance: Float16) -> Bool { _simd_relativelyClose(a.columns.0, b.columns.0, tolerance) && _simd_relativelyClose(a.columns.1, b.columns.1, tolerance) && _simd_relativelyClose(a.columns.2, b.columns.2, tolerance) && _simd_relativelyClose(a.columns.3, b.columns.3, tolerance) }
extension simd_half4x3: CustomDebugStringConvertible {
    public var debugDescription: String { "simd_half4x3([\(_simd_arrayDescription(columns.0)), \(_simd_arrayDescription(columns.1)), \(_simd_arrayDescription(columns.2)), \(_simd_arrayDescription(columns.3))])" }
}

/// Whether every element of `a` is within `tolerance` times its own size of `b`'s.
public func simd_almost_equal_elements_relative(_ a: simd_half4x4, _ b: simd_half4x4, _ tolerance: Float16) -> Bool { _simd_relativelyClose(a.columns.0, b.columns.0, tolerance) && _simd_relativelyClose(a.columns.1, b.columns.1, tolerance) && _simd_relativelyClose(a.columns.2, b.columns.2, tolerance) && _simd_relativelyClose(a.columns.3, b.columns.3, tolerance) }
extension simd_half4x4: CustomDebugStringConvertible {
    public var debugDescription: String { "simd_half4x4([\(_simd_arrayDescription(columns.0)), \(_simd_arrayDescription(columns.1)), \(_simd_arrayDescription(columns.2)), \(_simd_arrayDescription(columns.3))])" }
}

extension simd_half2x2 {
    public static prefix func - (m: simd_half2x2) -> simd_half2x2 { simd_half2x2(-m.columns.0, -m.columns.1) }
    public static func += (a: inout simd_half2x2, b: simd_half2x2) { a = a + b }
    public static func -= (a: inout simd_half2x2, b: simd_half2x2) { a = a - b }
}

extension simd_half3x3 {
    public static prefix func - (m: simd_half3x3) -> simd_half3x3 { simd_half3x3(-m.columns.0, -m.columns.1, -m.columns.2) }
    public static func += (a: inout simd_half3x3, b: simd_half3x3) { a = a + b }
    public static func -= (a: inout simd_half3x3, b: simd_half3x3) { a = a - b }
}

extension simd_half4x4 {
    public static prefix func - (m: simd_half4x4) -> simd_half4x4 { simd_half4x4(-m.columns.0, -m.columns.1, -m.columns.2, -m.columns.3) }
    public static func += (a: inout simd_half4x4, b: simd_half4x4) { a = a + b }
    public static func -= (a: inout simd_half4x4, b: simd_half4x4) { a = a - b }
}
#endif
