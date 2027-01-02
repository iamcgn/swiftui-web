// simd's half-precision vector vocabulary (iOS 18 and macOS 15), over the standard library's
// SIMD types of Float16, as Apple's documentation lists it for simd_half2 to simd_half32: the
// `simd_make_half<n>` constructors with the same overloads as the other types (lanes, smaller
// vectors and lanes, and any other width, cut short or filled with zeros), their `_undef` forms,
// whose extra lanes Apple leaves undefined and which fill them with zeros here, `simd_select` and
// `simd_bitselect` with the 16-bit integer masks simd pairs with half, and the lane-by-lane
// conversions `simd_half(_:)` from every element type, rounding to the nearest half (a value
// past the half's range becomes an infinity). The geometric and common functions (`simd_dot`,
// `simd_mix`, `simd_clamp`, ...) take Float16 through SIMDMath.swift's generic forms. Float16 is
// missing on Intel Macs, as Apple's half types are there.
#if !(os(macOS) && arch(x86_64))

@inline(__always) func _simd_bitselected<V: SIMD, M: SIMD>(_ x: V, _ y: V, _ mask: M) -> V where V.Scalar == Float16, M.Scalar: FixedWidthInteger {
    var out = x
    for i in x.indices {
        let bits = UInt16(truncatingIfNeeded: mask[i])
        out[i] = Float16(bitPattern: (x[i].bitPattern & ~bits) | (y[i].bitPattern & bits))
    }
    return out
}

// MARK: - simd_make

public func simd_make_half2(_ x: Float16, _ y: Float16) -> SIMD2<Float16> { SIMD2<Float16>(x, y) }
public func simd_make_half2(_ other: Float16) -> SIMD2<Float16> { _simd_first(other) }
public func simd_make_half2(_ other: SIMD2<Float16>) -> SIMD2<Float16> { other }
public func simd_make_half2(_ other: SIMD3<Float16>) -> SIMD2<Float16> { _simd_resized(other) }
public func simd_make_half2(_ other: SIMD4<Float16>) -> SIMD2<Float16> { _simd_resized(other) }
public func simd_make_half2(_ other: SIMD8<Float16>) -> SIMD2<Float16> { _simd_resized(other) }
public func simd_make_half2(_ other: SIMD16<Float16>) -> SIMD2<Float16> { _simd_resized(other) }
public func simd_make_half2(_ other: SIMD32<Float16>) -> SIMD2<Float16> { _simd_resized(other) }
public func simd_make_half2_undef(_ other: Float16) -> SIMD2<Float16> { _simd_first(other) }
public func simd_make_half3(_ x: Float16, _ y: Float16, _ z: Float16) -> SIMD3<Float16> { SIMD3<Float16>(x, y, z) }
public func simd_make_half3(_ x: Float16, _ yz: SIMD2<Float16>) -> SIMD3<Float16> { SIMD3<Float16>(x, yz.x, yz.y) }
public func simd_make_half3(_ xy: SIMD2<Float16>, _ z: Float16) -> SIMD3<Float16> { SIMD3<Float16>(xy.x, xy.y, z) }
public func simd_make_half3(_ other: Float16) -> SIMD3<Float16> { _simd_first(other) }
public func simd_make_half3(_ other: SIMD2<Float16>) -> SIMD3<Float16> { _simd_resized(other) }
public func simd_make_half3(_ other: SIMD3<Float16>) -> SIMD3<Float16> { other }
public func simd_make_half3(_ other: SIMD4<Float16>) -> SIMD3<Float16> { _simd_resized(other) }
public func simd_make_half3(_ other: SIMD8<Float16>) -> SIMD3<Float16> { _simd_resized(other) }
public func simd_make_half3(_ other: SIMD16<Float16>) -> SIMD3<Float16> { _simd_resized(other) }
public func simd_make_half3(_ other: SIMD32<Float16>) -> SIMD3<Float16> { _simd_resized(other) }
public func simd_make_half3_undef(_ other: Float16) -> SIMD3<Float16> { _simd_first(other) }
public func simd_make_half3_undef(_ other: SIMD2<Float16>) -> SIMD3<Float16> { _simd_resized(other) }
public func simd_make_half4(_ x: Float16, _ y: Float16, _ z: Float16, _ w: Float16) -> SIMD4<Float16> { SIMD4<Float16>(x, y, z, w) }
public func simd_make_half4(_ x: Float16, _ y: Float16, _ zw: SIMD2<Float16>) -> SIMD4<Float16> { SIMD4<Float16>(x, y, zw.x, zw.y) }
public func simd_make_half4(_ x: Float16, _ yz: SIMD2<Float16>, _ w: Float16) -> SIMD4<Float16> { SIMD4<Float16>(x, yz.x, yz.y, w) }
public func simd_make_half4(_ xy: SIMD2<Float16>, _ z: Float16, _ w: Float16) -> SIMD4<Float16> { SIMD4<Float16>(xy.x, xy.y, z, w) }
public func simd_make_half4(_ x: Float16, _ yzw: SIMD3<Float16>) -> SIMD4<Float16> { SIMD4<Float16>(x, yzw.x, yzw.y, yzw.z) }
public func simd_make_half4(_ xy: SIMD2<Float16>, _ zw: SIMD2<Float16>) -> SIMD4<Float16> { SIMD4<Float16>(lowHalf: xy, highHalf: zw) }
public func simd_make_half4(_ xyz: SIMD3<Float16>, _ w: Float16) -> SIMD4<Float16> { SIMD4<Float16>(xyz, w) }
public func simd_make_half4(_ other: Float16) -> SIMD4<Float16> { _simd_first(other) }
public func simd_make_half4(_ other: SIMD2<Float16>) -> SIMD4<Float16> { _simd_resized(other) }
public func simd_make_half4(_ other: SIMD3<Float16>) -> SIMD4<Float16> { _simd_resized(other) }
public func simd_make_half4(_ other: SIMD4<Float16>) -> SIMD4<Float16> { other }
public func simd_make_half4(_ other: SIMD8<Float16>) -> SIMD4<Float16> { _simd_resized(other) }
public func simd_make_half4(_ other: SIMD16<Float16>) -> SIMD4<Float16> { _simd_resized(other) }
public func simd_make_half4(_ other: SIMD32<Float16>) -> SIMD4<Float16> { _simd_resized(other) }
public func simd_make_half4_undef(_ other: Float16) -> SIMD4<Float16> { _simd_first(other) }
public func simd_make_half4_undef(_ other: SIMD2<Float16>) -> SIMD4<Float16> { _simd_resized(other) }
public func simd_make_half4_undef(_ other: SIMD3<Float16>) -> SIMD4<Float16> { _simd_resized(other) }
public func simd_make_half8(_ lo: SIMD4<Float16>, _ hi: SIMD4<Float16>) -> SIMD8<Float16> { SIMD8<Float16>(lowHalf: lo, highHalf: hi) }
public func simd_make_half8(_ other: Float16) -> SIMD8<Float16> { _simd_first(other) }
public func simd_make_half8(_ other: SIMD2<Float16>) -> SIMD8<Float16> { _simd_resized(other) }
public func simd_make_half8(_ other: SIMD3<Float16>) -> SIMD8<Float16> { _simd_resized(other) }
public func simd_make_half8(_ other: SIMD4<Float16>) -> SIMD8<Float16> { _simd_resized(other) }
public func simd_make_half8(_ other: SIMD8<Float16>) -> SIMD8<Float16> { other }
public func simd_make_half8(_ other: SIMD16<Float16>) -> SIMD8<Float16> { _simd_resized(other) }
public func simd_make_half8(_ other: SIMD32<Float16>) -> SIMD8<Float16> { _simd_resized(other) }
public func simd_make_half8_undef(_ other: Float16) -> SIMD8<Float16> { _simd_first(other) }
public func simd_make_half8_undef(_ other: SIMD2<Float16>) -> SIMD8<Float16> { _simd_resized(other) }
public func simd_make_half8_undef(_ other: SIMD3<Float16>) -> SIMD8<Float16> { _simd_resized(other) }
public func simd_make_half8_undef(_ other: SIMD4<Float16>) -> SIMD8<Float16> { _simd_resized(other) }
public func simd_make_half16(_ lo: SIMD8<Float16>, _ hi: SIMD8<Float16>) -> SIMD16<Float16> { SIMD16<Float16>(lowHalf: lo, highHalf: hi) }
public func simd_make_half16(_ other: Float16) -> SIMD16<Float16> { _simd_first(other) }
public func simd_make_half16(_ other: SIMD2<Float16>) -> SIMD16<Float16> { _simd_resized(other) }
public func simd_make_half16(_ other: SIMD3<Float16>) -> SIMD16<Float16> { _simd_resized(other) }
public func simd_make_half16(_ other: SIMD4<Float16>) -> SIMD16<Float16> { _simd_resized(other) }
public func simd_make_half16(_ other: SIMD8<Float16>) -> SIMD16<Float16> { _simd_resized(other) }
public func simd_make_half16(_ other: SIMD16<Float16>) -> SIMD16<Float16> { other }
public func simd_make_half16(_ other: SIMD32<Float16>) -> SIMD16<Float16> { _simd_resized(other) }
public func simd_make_half16_undef(_ other: Float16) -> SIMD16<Float16> { _simd_first(other) }
public func simd_make_half16_undef(_ other: SIMD2<Float16>) -> SIMD16<Float16> { _simd_resized(other) }
public func simd_make_half16_undef(_ other: SIMD3<Float16>) -> SIMD16<Float16> { _simd_resized(other) }
public func simd_make_half16_undef(_ other: SIMD4<Float16>) -> SIMD16<Float16> { _simd_resized(other) }
public func simd_make_half16_undef(_ other: SIMD8<Float16>) -> SIMD16<Float16> { _simd_resized(other) }
public func simd_make_half32(_ lo: SIMD16<Float16>, _ hi: SIMD16<Float16>) -> SIMD32<Float16> { SIMD32<Float16>(lowHalf: lo, highHalf: hi) }
public func simd_make_half32(_ other: Float16) -> SIMD32<Float16> { _simd_first(other) }
public func simd_make_half32(_ other: SIMD2<Float16>) -> SIMD32<Float16> { _simd_resized(other) }
public func simd_make_half32(_ other: SIMD3<Float16>) -> SIMD32<Float16> { _simd_resized(other) }
public func simd_make_half32(_ other: SIMD4<Float16>) -> SIMD32<Float16> { _simd_resized(other) }
public func simd_make_half32(_ other: SIMD8<Float16>) -> SIMD32<Float16> { _simd_resized(other) }
public func simd_make_half32(_ other: SIMD16<Float16>) -> SIMD32<Float16> { _simd_resized(other) }
public func simd_make_half32(_ other: SIMD32<Float16>) -> SIMD32<Float16> { other }
public func simd_make_half32_undef(_ other: Float16) -> SIMD32<Float16> { _simd_first(other) }
public func simd_make_half32_undef(_ other: SIMD2<Float16>) -> SIMD32<Float16> { _simd_resized(other) }
public func simd_make_half32_undef(_ other: SIMD3<Float16>) -> SIMD32<Float16> { _simd_resized(other) }
public func simd_make_half32_undef(_ other: SIMD4<Float16>) -> SIMD32<Float16> { _simd_resized(other) }
public func simd_make_half32_undef(_ other: SIMD8<Float16>) -> SIMD32<Float16> { _simd_resized(other) }
public func simd_make_half32_undef(_ other: SIMD16<Float16>) -> SIMD32<Float16> { _simd_resized(other) }

// MARK: - simd_select and simd_bitselect

// A lane of y where the mask lane's top bit is set (select), or y's bits where the mask's are set
// (bitselect), with the 16-bit signed masks of Apple's declarations.
public func simd_select(_ x: SIMD2<Float16>, _ y: SIMD2<Float16>, _ mask: SIMD2<Int16>) -> SIMD2<Float16> { _simd_selected(x, y, mask) }
public func simd_select(_ x: SIMD3<Float16>, _ y: SIMD3<Float16>, _ mask: SIMD3<Int16>) -> SIMD3<Float16> { _simd_selected(x, y, mask) }
public func simd_select(_ x: SIMD4<Float16>, _ y: SIMD4<Float16>, _ mask: SIMD4<Int16>) -> SIMD4<Float16> { _simd_selected(x, y, mask) }
public func simd_select(_ x: SIMD8<Float16>, _ y: SIMD8<Float16>, _ mask: SIMD8<Int16>) -> SIMD8<Float16> { _simd_selected(x, y, mask) }
public func simd_select(_ x: SIMD16<Float16>, _ y: SIMD16<Float16>, _ mask: SIMD16<Int16>) -> SIMD16<Float16> { _simd_selected(x, y, mask) }
public func simd_select(_ x: SIMD32<Float16>, _ y: SIMD32<Float16>, _ mask: SIMD32<Int16>) -> SIMD32<Float16> { _simd_selected(x, y, mask) }
public func simd_bitselect(_ x: SIMD2<Float16>, _ y: SIMD2<Float16>, _ mask: SIMD2<Int16>) -> SIMD2<Float16> { _simd_bitselected(x, y, mask) }
public func simd_bitselect(_ x: SIMD3<Float16>, _ y: SIMD3<Float16>, _ mask: SIMD3<Int16>) -> SIMD3<Float16> { _simd_bitselected(x, y, mask) }
public func simd_bitselect(_ x: SIMD4<Float16>, _ y: SIMD4<Float16>, _ mask: SIMD4<Int16>) -> SIMD4<Float16> { _simd_bitselected(x, y, mask) }
public func simd_bitselect(_ x: SIMD8<Float16>, _ y: SIMD8<Float16>, _ mask: SIMD8<Int16>) -> SIMD8<Float16> { _simd_bitselected(x, y, mask) }
public func simd_bitselect(_ x: SIMD16<Float16>, _ y: SIMD16<Float16>, _ mask: SIMD16<Int16>) -> SIMD16<Float16> { _simd_bitselected(x, y, mask) }
public func simd_bitselect(_ x: SIMD32<Float16>, _ y: SIMD32<Float16>, _ mask: SIMD32<Int16>) -> SIMD32<Float16> { _simd_bitselected(x, y, mask) }

// MARK: - Conversions

// Each lane to the nearest half, integers and wider floats alike (Apple's list stops at 16 lanes).
public func simd_half<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD2<Source>) -> SIMD2<Float16> { _simd_converted(x) { Float16($0) } }
public func simd_half<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD2<Source>) -> SIMD2<Float16> { _simd_converted(x) { Float16($0) } }
public func simd_half<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD3<Source>) -> SIMD3<Float16> { _simd_converted(x) { Float16($0) } }
public func simd_half<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD3<Source>) -> SIMD3<Float16> { _simd_converted(x) { Float16($0) } }
public func simd_half<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD4<Source>) -> SIMD4<Float16> { _simd_converted(x) { Float16($0) } }
public func simd_half<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD4<Source>) -> SIMD4<Float16> { _simd_converted(x) { Float16($0) } }
public func simd_half<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD8<Source>) -> SIMD8<Float16> { _simd_converted(x) { Float16($0) } }
public func simd_half<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD8<Source>) -> SIMD8<Float16> { _simd_converted(x) { Float16($0) } }
public func simd_half<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD16<Source>) -> SIMD16<Float16> { _simd_converted(x) { Float16($0) } }
public func simd_half<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD16<Source>) -> SIMD16<Float16> { _simd_converted(x) { Float16($0) } }

#endif
