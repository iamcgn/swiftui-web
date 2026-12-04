// CGFloat on wasm (decision 0027): its own type, as on iOS and in swift-corelibs Foundation, so a
// package that extends both `Double` and `CGFloat` (GRDB's DatabaseValueConvertible, PureSwiftUI's
// conversions) builds unchanged. It wraps a Double, the native type on every 64-bit Apple platform.
//
// The compiler converts between Double and CGFloat implicitly (SE-0307) only for a `CGFloat` it
// recognises by its module; the Objective-C runtime SDK's compiler (patch 0010 of
// swift-objc-wasm) recognises this module, and imports Objective-C's `typedef double CGFloat` as
// this struct. Linux keeps Foundation's CGFloat and Apple platforms CoreGraphics's, and the stock
// wasm SDK's compiler has no conversion for it, so there the module declares `CGFloat = Double`
// as before (decisions 0006 and 0014).
#if os(WASI) && canImport(ObjectiveC)
#if canImport(WASILibc)
import WASILibc
#endif

@frozen
public struct CGFloat: Sendable {
    /// The type of the value a CGFloat stores: Double, as on 64-bit Apple platforms.
    public typealias NativeType = Double

    /// The stored value.
    public var native: NativeType

    @_transparent public init() { native = 0 }
    @_transparent public init(_ value: Double) { native = value }
    @_transparent public init(_ value: Float) { native = Double(value) }
    @_transparent public init(_ value: CGFloat) { native = value.native }
    @_transparent public init(_ value: Int) { native = Double(value) }
    @inlinable public init<Source: BinaryInteger>(_ value: Source) { native = Double(value) }

    @inlinable public init?<Source: BinaryInteger>(exactly value: Source) {
        guard let d = Double(exactly: value) else { return nil }
        native = d
    }

    @inlinable public init<Source: BinaryFloatingPoint>(_ value: Source) { native = Double(value) }

    @inlinable public init?<Source: BinaryFloatingPoint>(exactly value: Source) {
        guard let d = Double(exactly: value) else { return nil }
        native = d
    }
}

extension CGFloat: ExpressibleByFloatLiteral, ExpressibleByIntegerLiteral {
    @_transparent public init(floatLiteral value: Double) { native = value }
    @_transparent public init(integerLiteral value: Int) { native = Double(value) }
}

extension CGFloat: Equatable, Comparable, Hashable {
    @_transparent public static func == (lhs: CGFloat, rhs: CGFloat) -> Bool { lhs.native == rhs.native }
    @_transparent public static func < (lhs: CGFloat, rhs: CGFloat) -> Bool { lhs.native < rhs.native }
    @_transparent public static func <= (lhs: CGFloat, rhs: CGFloat) -> Bool { lhs.native <= rhs.native }
    @_transparent public static func > (lhs: CGFloat, rhs: CGFloat) -> Bool { lhs.native > rhs.native }
    @_transparent public static func >= (lhs: CGFloat, rhs: CGFloat) -> Bool { lhs.native >= rhs.native }

    // Hashes as its Double, so `AnyHashable(CGFloat(1))` and `AnyHashable(1.0)` agree, as on iOS.
    @inlinable public func hash(into hasher: inout Hasher) { native.hash(into: &hasher) }
}

extension CGFloat: _HasCustomAnyHashableRepresentation {
    public func _toCustomAnyHashable() -> AnyHashable? { AnyHashable(native) }
}

extension CGFloat: CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    public var description: String { native.description }
    public var debugDescription: String { native.debugDescription }
    public var customMirror: Mirror { Mirror(reflecting: native) }
}

extension CGFloat: Codable {
    public init(from decoder: any Decoder) throws {
        native = try decoder.singleValueContainer().decode(Double.self)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(native)
    }
}

extension CGFloat: CVarArg {
    public var _cVarArgEncoding: [Int] { native._cVarArgEncoding }
}

extension CGFloat: Strideable {
    public typealias Stride = CGFloat
    @_transparent public func distance(to other: CGFloat) -> CGFloat { CGFloat(other.native - native) }
    @_transparent public func advanced(by amount: CGFloat) -> CGFloat { CGFloat(native + amount.native) }
}

extension CGFloat: SignedNumeric {
    public typealias Magnitude = CGFloat
    @_transparent public var magnitude: CGFloat { CGFloat(native.magnitude) }
    @_transparent public mutating func negate() { native.negate() }
    @_transparent public static prefix func - (operand: CGFloat) -> CGFloat { CGFloat(-operand.native) }

    @_transparent public static func + (lhs: CGFloat, rhs: CGFloat) -> CGFloat { CGFloat(lhs.native + rhs.native) }
    @_transparent public static func - (lhs: CGFloat, rhs: CGFloat) -> CGFloat { CGFloat(lhs.native - rhs.native) }
    @_transparent public static func * (lhs: CGFloat, rhs: CGFloat) -> CGFloat { CGFloat(lhs.native * rhs.native) }
    @_transparent public static func += (lhs: inout CGFloat, rhs: CGFloat) { lhs.native += rhs.native }
    @_transparent public static func -= (lhs: inout CGFloat, rhs: CGFloat) { lhs.native -= rhs.native }
    @_transparent public static func *= (lhs: inout CGFloat, rhs: CGFloat) { lhs.native *= rhs.native }
}

extension CGFloat: BinaryFloatingPoint {
    public typealias Exponent = Int
    public typealias RawSignificand = UInt64
    public typealias RawExponent = UInt

    @_transparent public static var exponentBitCount: Int { Double.exponentBitCount }
    @_transparent public static var significandBitCount: Int { Double.significandBitCount }

    @_transparent public init(sign: FloatingPointSign, exponentBitPattern: UInt, significandBitPattern: UInt64) {
        native = Double(sign: sign, exponentBitPattern: exponentBitPattern, significandBitPattern: significandBitPattern)
    }

    @_transparent public init(sign: FloatingPointSign, exponent: Int, significand: CGFloat) {
        native = Double(sign: sign, exponent: exponent, significand: significand.native)
    }

    @_transparent public init(signOf: CGFloat, magnitudeOf: CGFloat) {
        native = Double(signOf: signOf.native, magnitudeOf: magnitudeOf.native)
    }

    @_transparent public var exponentBitPattern: UInt { native.exponentBitPattern }
    @_transparent public var significandBitPattern: UInt64 { native.significandBitPattern }
    @_transparent public var sign: FloatingPointSign { native.sign }
    @_transparent public var exponent: Int { native.exponent }
    @_transparent public var significand: CGFloat { CGFloat(native.significand) }
    @_transparent public var binade: CGFloat { CGFloat(native.binade) }
    @_transparent public var significandWidth: Int { native.significandWidth }
    @_transparent public var ulp: CGFloat { CGFloat(native.ulp) }
    @_transparent public var nextUp: CGFloat { CGFloat(native.nextUp) }
    @_transparent public var nextDown: CGFloat { CGFloat(native.nextDown) }

    @_transparent public static var nan: CGFloat { CGFloat(Double.nan) }
    @_transparent public static var signalingNaN: CGFloat { CGFloat(Double.signalingNaN) }
    @_transparent public static var infinity: CGFloat { CGFloat(Double.infinity) }
    @_transparent public static var greatestFiniteMagnitude: CGFloat { CGFloat(Double.greatestFiniteMagnitude) }
    @_transparent public static var leastNormalMagnitude: CGFloat { CGFloat(Double.leastNormalMagnitude) }
    @_transparent public static var leastNonzeroMagnitude: CGFloat { CGFloat(Double.leastNonzeroMagnitude) }
    @_transparent public static var pi: CGFloat { CGFloat(Double.pi) }
    @_transparent public static var ulpOfOne: CGFloat { CGFloat(Double.ulpOfOne) }

    @_transparent public var isNormal: Bool { native.isNormal }
    @_transparent public var isFinite: Bool { native.isFinite }
    @_transparent public var isZero: Bool { native.isZero }
    @_transparent public var isSubnormal: Bool { native.isSubnormal }
    @_transparent public var isInfinite: Bool { native.isInfinite }
    @_transparent public var isNaN: Bool { native.isNaN }
    @_transparent public var isSignalingNaN: Bool { native.isSignalingNaN }
    @_transparent public var isCanonical: Bool { native.isCanonical }

    @_transparent public static func / (lhs: CGFloat, rhs: CGFloat) -> CGFloat { CGFloat(lhs.native / rhs.native) }
    @_transparent public static func /= (lhs: inout CGFloat, rhs: CGFloat) { lhs.native /= rhs.native }

    @_transparent public mutating func formRemainder(dividingBy other: CGFloat) { native.formRemainder(dividingBy: other.native) }
    @_transparent public mutating func formTruncatingRemainder(dividingBy other: CGFloat) {
        native.formTruncatingRemainder(dividingBy: other.native)
    }
    @_transparent public mutating func formSquareRoot() { native.formSquareRoot() }
    @_transparent public mutating func addProduct(_ lhs: CGFloat, _ rhs: CGFloat) { native.addProduct(lhs.native, rhs.native) }
    @_transparent public mutating func round(_ rule: FloatingPointRoundingRule) { native.round(rule) }

    @_transparent public func isEqual(to other: CGFloat) -> Bool { native.isEqual(to: other.native) }
    @_transparent public func isLess(than other: CGFloat) -> Bool { native.isLess(than: other.native) }
    @_transparent public func isLessThanOrEqualTo(_ other: CGFloat) -> Bool { native.isLessThanOrEqualTo(other.native) }
    @_transparent public func isTotallyOrdered(belowOrEqualTo other: CGFloat) -> Bool {
        native.isTotallyOrdered(belowOrEqualTo: other.native)
    }
}

extension Double {
    @_transparent public init(_ value: CGFloat) { self = value.native }
}

extension Float {
    @_transparent public init(_ value: CGFloat) { self = Float(value.native) }
}

// The C math functions for CGFloat, as CoreGraphics's overlay has them on iOS.
#if canImport(WASILibc)
@_transparent public func acos(_ x: CGFloat) -> CGFloat { CGFloat(WASILibc.acos(x.native)) }
@_transparent public func asin(_ x: CGFloat) -> CGFloat { CGFloat(WASILibc.asin(x.native)) }
@_transparent public func atan(_ x: CGFloat) -> CGFloat { CGFloat(WASILibc.atan(x.native)) }
@_transparent public func cos(_ x: CGFloat) -> CGFloat { CGFloat(WASILibc.cos(x.native)) }
@_transparent public func sin(_ x: CGFloat) -> CGFloat { CGFloat(WASILibc.sin(x.native)) }
@_transparent public func tan(_ x: CGFloat) -> CGFloat { CGFloat(WASILibc.tan(x.native)) }
@_transparent public func acosh(_ x: CGFloat) -> CGFloat { CGFloat(WASILibc.acosh(x.native)) }
@_transparent public func asinh(_ x: CGFloat) -> CGFloat { CGFloat(WASILibc.asinh(x.native)) }
@_transparent public func atanh(_ x: CGFloat) -> CGFloat { CGFloat(WASILibc.atanh(x.native)) }
@_transparent public func cosh(_ x: CGFloat) -> CGFloat { CGFloat(WASILibc.cosh(x.native)) }
@_transparent public func sinh(_ x: CGFloat) -> CGFloat { CGFloat(WASILibc.sinh(x.native)) }
@_transparent public func tanh(_ x: CGFloat) -> CGFloat { CGFloat(WASILibc.tanh(x.native)) }
@_transparent public func exp(_ x: CGFloat) -> CGFloat { CGFloat(WASILibc.exp(x.native)) }
@_transparent public func exp2(_ x: CGFloat) -> CGFloat { CGFloat(WASILibc.exp2(x.native)) }
@_transparent public func expm1(_ x: CGFloat) -> CGFloat { CGFloat(WASILibc.expm1(x.native)) }
@_transparent public func log(_ x: CGFloat) -> CGFloat { CGFloat(WASILibc.log(x.native)) }
@_transparent public func log10(_ x: CGFloat) -> CGFloat { CGFloat(WASILibc.log10(x.native)) }
@_transparent public func log2(_ x: CGFloat) -> CGFloat { CGFloat(WASILibc.log2(x.native)) }
@_transparent public func log1p(_ x: CGFloat) -> CGFloat { CGFloat(WASILibc.log1p(x.native)) }
@_transparent public func logb(_ x: CGFloat) -> CGFloat { CGFloat(WASILibc.logb(x.native)) }
@_transparent public func cbrt(_ x: CGFloat) -> CGFloat { CGFloat(WASILibc.cbrt(x.native)) }
@_transparent public func erf(_ x: CGFloat) -> CGFloat { CGFloat(WASILibc.erf(x.native)) }
@_transparent public func erfc(_ x: CGFloat) -> CGFloat { CGFloat(WASILibc.erfc(x.native)) }
@_transparent public func tgamma(_ x: CGFloat) -> CGFloat { CGFloat(WASILibc.tgamma(x.native)) }
@_transparent public func nearbyint(_ x: CGFloat) -> CGFloat { CGFloat(WASILibc.nearbyint(x.native)) }
@_transparent public func rint(_ x: CGFloat) -> CGFloat { CGFloat(WASILibc.rint(x.native)) }
@_transparent public func atan2(_ y: CGFloat, _ x: CGFloat) -> CGFloat { CGFloat(WASILibc.atan2(y.native, x.native)) }
@_transparent public func hypot(_ x: CGFloat, _ y: CGFloat) -> CGFloat { CGFloat(WASILibc.hypot(x.native, y.native)) }
@_transparent public func pow(_ x: CGFloat, _ y: CGFloat) -> CGFloat { CGFloat(WASILibc.pow(x.native, y.native)) }
@_transparent public func copysign(_ x: CGFloat, _ y: CGFloat) -> CGFloat { CGFloat(WASILibc.copysign(x.native, y.native)) }
@_transparent public func nextafter(_ x: CGFloat, _ y: CGFloat) -> CGFloat { CGFloat(WASILibc.nextafter(x.native, y.native)) }
@_transparent public func fdim(_ x: CGFloat, _ y: CGFloat) -> CGFloat { CGFloat(WASILibc.fdim(x.native, y.native)) }
@_transparent public func fmax(_ x: CGFloat, _ y: CGFloat) -> CGFloat { CGFloat(WASILibc.fmax(x.native, y.native)) }
@_transparent public func fmin(_ x: CGFloat, _ y: CGFloat) -> CGFloat { CGFloat(WASILibc.fmin(x.native, y.native)) }
@_transparent public func fmod(_ x: CGFloat, _ y: CGFloat) -> CGFloat { CGFloat(WASILibc.fmod(x.native, y.native)) }
@_transparent public func remainder(_ x: CGFloat, _ y: CGFloat) -> CGFloat { CGFloat(WASILibc.remainder(x.native, y.native)) }
@_transparent public func ldexp(_ x: CGFloat, _ n: Int) -> CGFloat { CGFloat(WASILibc.ldexp(x.native, Int32(truncatingIfNeeded: n))) }
#endif
#elseif os(WASI)
public typealias CGFloat = Double
#endif
