// The rest of simd's vector vocabulary, over the standard library's SIMD types: the older
// `vector_` names of the vector types, the `simd_make_<type><n>` constructors with Apple's set of
// overloads (lanes, smaller vectors and lanes, and any other width, which is truncated or filled
// with zeros) and their `_undef` forms (the extra lanes zero), `simd_select` and `simd_bitselect`
// with the signed integer masks simd pairs with each type, and the lane-by-lane conversions
// `simd_float`, `simd_int`, ... and their saturating `_sat` forms. Generated from one table of
// element types and widths: the 512-bit vectors are the widest (64 chars, 32 shorts, 16 ints or
// floats, 8 longs or doubles), as in Apple's headers.
// A floating-point lane out of an integer type's range converts to the nearest end of it (NaN to
// 0), which is what Apple's saturating forms promise and what its plain ones do on Apple silicon
// (the headers leave it undefined). The half-precision forms are in SIMDHalfVectors.swift.

// MARK: - The vector_ names

public typealias vector_char2 = SIMD2<Int8>
public typealias vector_char3 = SIMD3<Int8>
public typealias vector_char4 = SIMD4<Int8>
public typealias vector_char8 = SIMD8<Int8>
public typealias vector_char16 = SIMD16<Int8>
public typealias vector_char32 = SIMD32<Int8>
public typealias vector_uchar2 = SIMD2<UInt8>
public typealias vector_uchar3 = SIMD3<UInt8>
public typealias vector_uchar4 = SIMD4<UInt8>
public typealias vector_uchar8 = SIMD8<UInt8>
public typealias vector_uchar16 = SIMD16<UInt8>
public typealias vector_uchar32 = SIMD32<UInt8>
public typealias vector_short2 = SIMD2<Int16>
public typealias vector_short3 = SIMD3<Int16>
public typealias vector_short4 = SIMD4<Int16>
public typealias vector_short8 = SIMD8<Int16>
public typealias vector_short16 = SIMD16<Int16>
public typealias vector_short32 = SIMD32<Int16>
public typealias vector_ushort2 = SIMD2<UInt16>
public typealias vector_ushort3 = SIMD3<UInt16>
public typealias vector_ushort4 = SIMD4<UInt16>
public typealias vector_ushort8 = SIMD8<UInt16>
public typealias vector_ushort16 = SIMD16<UInt16>
public typealias vector_ushort32 = SIMD32<UInt16>
public typealias vector_int2 = SIMD2<Int32>
public typealias vector_int3 = SIMD3<Int32>
public typealias vector_int4 = SIMD4<Int32>
public typealias vector_int8 = SIMD8<Int32>
public typealias vector_int16 = SIMD16<Int32>
public typealias vector_uint2 = SIMD2<UInt32>
public typealias vector_uint3 = SIMD3<UInt32>
public typealias vector_uint4 = SIMD4<UInt32>
public typealias vector_uint8 = SIMD8<UInt32>
public typealias vector_uint16 = SIMD16<UInt32>
public typealias vector_float2 = SIMD2<Float>
public typealias vector_float3 = SIMD3<Float>
public typealias vector_float4 = SIMD4<Float>
public typealias vector_float8 = SIMD8<Float>
public typealias vector_float16 = SIMD16<Float>
public typealias vector_long2 = SIMD2<Int>
public typealias vector_long3 = SIMD3<Int>
public typealias vector_long4 = SIMD4<Int>
public typealias vector_long8 = SIMD8<Int>
public typealias vector_ulong2 = SIMD2<UInt>
public typealias vector_ulong3 = SIMD3<UInt>
public typealias vector_ulong4 = SIMD4<UInt>
public typealias vector_ulong8 = SIMD8<UInt>
public typealias vector_double2 = SIMD2<Double>
public typealias vector_double3 = SIMD3<Double>
public typealias vector_double4 = SIMD4<Double>
public typealias vector_double8 = SIMD8<Double>

// MARK: - Helpers

/// The lanes of `v` in a vector of another width: cut short, or filled out with zeros.
@inline(__always) func _simd_resized<From: SIMD, To: SIMD>(_ v: From) -> To where From.Scalar == To.Scalar {
    var out = To()
    for i in 0..<Swift.min(v.scalarCount, out.scalarCount) { out[i] = v[i] }
    return out
}

/// A vector of the given width whose first lane is `x` and the rest zero.
@inline(__always) func _simd_first<To: SIMD>(_ x: To.Scalar) -> To {
    var out = To()
    out[0] = x
    return out
}

/// Each lane of `x` converted by `lane`, in a vector of the same width.
@inline(__always) func _simd_converted<From: SIMD, To: SIMD>(_ x: From, _ lane: (From.Scalar) -> To.Scalar) -> To {
    var out = To()
    for i in x.indices { out[i] = lane(x[i]) }
    return out
}

/// `x` toward zero, held to the integer type's range; NaN is 0.
@inline(__always) func _simd_saturated<F: BinaryFloatingPoint, I: FixedWidthInteger>(_ x: F) -> I {
    if x.isNaN { return 0 }
    if x <= F(I.min) { return I.min }
    if x >= F(I.max) { return I.max }
    return I(x.rounded(.towardZero))
}

/// `y`'s lane where the mask lane's top bit is set, `x`'s where it is clear.
@inline(__always) func _simd_selected<V: SIMD, M: SIMD>(_ x: V, _ y: V, _ mask: M) -> V where M.Scalar: FixedWidthInteger & SignedInteger {
    var out = x
    for i in x.indices where mask[i] < 0 { out[i] = y[i] }
    return out
}

/// Each lane's bits from `x` where the mask's are clear and from `y` where they are set.
@inline(__always) func _simd_bitselected<V: SIMD, M: SIMD>(_ x: V, _ y: V, _ mask: M) -> V where V.Scalar: FixedWidthInteger, M.Scalar: FixedWidthInteger {
    var out = x
    for i in x.indices {
        let bits = V.Scalar(truncatingIfNeeded: mask[i])
        out[i] = (x[i] & ~bits) | (y[i] & bits)
    }
    return out
}

@inline(__always) func _simd_bitselected<V: SIMD, M: SIMD>(_ x: V, _ y: V, _ mask: M) -> V where V.Scalar == Float, M.Scalar: FixedWidthInteger {
    var out = x
    for i in x.indices {
        let bits = UInt32(truncatingIfNeeded: mask[i])
        out[i] = Float(bitPattern: (x[i].bitPattern & ~bits) | (y[i].bitPattern & bits))
    }
    return out
}

@inline(__always) func _simd_bitselected<V: SIMD, M: SIMD>(_ x: V, _ y: V, _ mask: M) -> V where V.Scalar == Double, M.Scalar: FixedWidthInteger {
    var out = x
    for i in x.indices {
        let bits = UInt64(truncatingIfNeeded: mask[i])
        out[i] = Double(bitPattern: (x[i].bitPattern & ~bits) | (y[i].bitPattern & bits))
    }
    return out
}

// MARK: - simd_make

// char
public func simd_make_char2(_ x: Int8, _ y: Int8) -> SIMD2<Int8> { SIMD2<Int8>(x, y) }
public func simd_make_char2(_ other: Int8) -> SIMD2<Int8> { _simd_first(other) }
public func simd_make_char2(_ other: SIMD2<Int8>) -> SIMD2<Int8> { other }
public func simd_make_char2(_ other: SIMD3<Int8>) -> SIMD2<Int8> { _simd_resized(other) }
public func simd_make_char2(_ other: SIMD4<Int8>) -> SIMD2<Int8> { _simd_resized(other) }
public func simd_make_char2(_ other: SIMD8<Int8>) -> SIMD2<Int8> { _simd_resized(other) }
public func simd_make_char2(_ other: SIMD16<Int8>) -> SIMD2<Int8> { _simd_resized(other) }
public func simd_make_char2(_ other: SIMD32<Int8>) -> SIMD2<Int8> { _simd_resized(other) }
public func simd_make_char2(_ other: SIMD64<Int8>) -> SIMD2<Int8> { _simd_resized(other) }
public func simd_make_char3(_ x: Int8, _ y: Int8, _ z: Int8) -> SIMD3<Int8> { SIMD3<Int8>(x, y, z) }
public func simd_make_char3(_ x: Int8, _ yz: SIMD2<Int8>) -> SIMD3<Int8> { SIMD3<Int8>(x, yz.x, yz.y) }
public func simd_make_char3(_ xy: SIMD2<Int8>, _ z: Int8) -> SIMD3<Int8> { SIMD3<Int8>(xy.x, xy.y, z) }
public func simd_make_char3(_ other: Int8) -> SIMD3<Int8> { _simd_first(other) }
public func simd_make_char3(_ other: SIMD2<Int8>) -> SIMD3<Int8> { _simd_resized(other) }
public func simd_make_char3(_ other: SIMD3<Int8>) -> SIMD3<Int8> { other }
public func simd_make_char3(_ other: SIMD4<Int8>) -> SIMD3<Int8> { _simd_resized(other) }
public func simd_make_char3(_ other: SIMD8<Int8>) -> SIMD3<Int8> { _simd_resized(other) }
public func simd_make_char3(_ other: SIMD16<Int8>) -> SIMD3<Int8> { _simd_resized(other) }
public func simd_make_char3(_ other: SIMD32<Int8>) -> SIMD3<Int8> { _simd_resized(other) }
public func simd_make_char3(_ other: SIMD64<Int8>) -> SIMD3<Int8> { _simd_resized(other) }
public func simd_make_char4(_ x: Int8, _ y: Int8, _ z: Int8, _ w: Int8) -> SIMD4<Int8> { SIMD4<Int8>(x, y, z, w) }
public func simd_make_char4(_ x: Int8, _ y: Int8, _ zw: SIMD2<Int8>) -> SIMD4<Int8> { SIMD4<Int8>(x, y, zw.x, zw.y) }
public func simd_make_char4(_ x: Int8, _ yz: SIMD2<Int8>, _ w: Int8) -> SIMD4<Int8> { SIMD4<Int8>(x, yz.x, yz.y, w) }
public func simd_make_char4(_ xy: SIMD2<Int8>, _ z: Int8, _ w: Int8) -> SIMD4<Int8> { SIMD4<Int8>(xy.x, xy.y, z, w) }
public func simd_make_char4(_ x: Int8, _ yzw: SIMD3<Int8>) -> SIMD4<Int8> { SIMD4<Int8>(x, yzw.x, yzw.y, yzw.z) }
public func simd_make_char4(_ xy: SIMD2<Int8>, _ zw: SIMD2<Int8>) -> SIMD4<Int8> { SIMD4<Int8>(lowHalf: xy, highHalf: zw) }
public func simd_make_char4(_ xyz: SIMD3<Int8>, _ w: Int8) -> SIMD4<Int8> { SIMD4<Int8>(xyz, w) }
public func simd_make_char4(_ other: Int8) -> SIMD4<Int8> { _simd_first(other) }
public func simd_make_char4(_ other: SIMD2<Int8>) -> SIMD4<Int8> { _simd_resized(other) }
public func simd_make_char4(_ other: SIMD3<Int8>) -> SIMD4<Int8> { _simd_resized(other) }
public func simd_make_char4(_ other: SIMD4<Int8>) -> SIMD4<Int8> { other }
public func simd_make_char4(_ other: SIMD8<Int8>) -> SIMD4<Int8> { _simd_resized(other) }
public func simd_make_char4(_ other: SIMD16<Int8>) -> SIMD4<Int8> { _simd_resized(other) }
public func simd_make_char4(_ other: SIMD32<Int8>) -> SIMD4<Int8> { _simd_resized(other) }
public func simd_make_char4(_ other: SIMD64<Int8>) -> SIMD4<Int8> { _simd_resized(other) }
public func simd_make_char8(_ lo: SIMD4<Int8>, _ hi: SIMD4<Int8>) -> SIMD8<Int8> { SIMD8<Int8>(lowHalf: lo, highHalf: hi) }
public func simd_make_char8(_ other: Int8) -> SIMD8<Int8> { _simd_first(other) }
public func simd_make_char8(_ other: SIMD2<Int8>) -> SIMD8<Int8> { _simd_resized(other) }
public func simd_make_char8(_ other: SIMD3<Int8>) -> SIMD8<Int8> { _simd_resized(other) }
public func simd_make_char8(_ other: SIMD4<Int8>) -> SIMD8<Int8> { _simd_resized(other) }
public func simd_make_char8(_ other: SIMD8<Int8>) -> SIMD8<Int8> { other }
public func simd_make_char8(_ other: SIMD16<Int8>) -> SIMD8<Int8> { _simd_resized(other) }
public func simd_make_char8(_ other: SIMD32<Int8>) -> SIMD8<Int8> { _simd_resized(other) }
public func simd_make_char8(_ other: SIMD64<Int8>) -> SIMD8<Int8> { _simd_resized(other) }
public func simd_make_char16(_ lo: SIMD8<Int8>, _ hi: SIMD8<Int8>) -> SIMD16<Int8> { SIMD16<Int8>(lowHalf: lo, highHalf: hi) }
public func simd_make_char16(_ other: Int8) -> SIMD16<Int8> { _simd_first(other) }
public func simd_make_char16(_ other: SIMD2<Int8>) -> SIMD16<Int8> { _simd_resized(other) }
public func simd_make_char16(_ other: SIMD3<Int8>) -> SIMD16<Int8> { _simd_resized(other) }
public func simd_make_char16(_ other: SIMD4<Int8>) -> SIMD16<Int8> { _simd_resized(other) }
public func simd_make_char16(_ other: SIMD8<Int8>) -> SIMD16<Int8> { _simd_resized(other) }
public func simd_make_char16(_ other: SIMD16<Int8>) -> SIMD16<Int8> { other }
public func simd_make_char16(_ other: SIMD32<Int8>) -> SIMD16<Int8> { _simd_resized(other) }
public func simd_make_char16(_ other: SIMD64<Int8>) -> SIMD16<Int8> { _simd_resized(other) }
public func simd_make_char32(_ lo: SIMD16<Int8>, _ hi: SIMD16<Int8>) -> SIMD32<Int8> { SIMD32<Int8>(lowHalf: lo, highHalf: hi) }
public func simd_make_char32(_ other: Int8) -> SIMD32<Int8> { _simd_first(other) }
public func simd_make_char32(_ other: SIMD2<Int8>) -> SIMD32<Int8> { _simd_resized(other) }
public func simd_make_char32(_ other: SIMD3<Int8>) -> SIMD32<Int8> { _simd_resized(other) }
public func simd_make_char32(_ other: SIMD4<Int8>) -> SIMD32<Int8> { _simd_resized(other) }
public func simd_make_char32(_ other: SIMD8<Int8>) -> SIMD32<Int8> { _simd_resized(other) }
public func simd_make_char32(_ other: SIMD16<Int8>) -> SIMD32<Int8> { _simd_resized(other) }
public func simd_make_char32(_ other: SIMD32<Int8>) -> SIMD32<Int8> { other }
public func simd_make_char32(_ other: SIMD64<Int8>) -> SIMD32<Int8> { _simd_resized(other) }
public func simd_make_char64(_ lo: SIMD32<Int8>, _ hi: SIMD32<Int8>) -> SIMD64<Int8> { SIMD64<Int8>(lowHalf: lo, highHalf: hi) }
public func simd_make_char64(_ other: Int8) -> SIMD64<Int8> { _simd_first(other) }
public func simd_make_char64(_ other: SIMD2<Int8>) -> SIMD64<Int8> { _simd_resized(other) }
public func simd_make_char64(_ other: SIMD3<Int8>) -> SIMD64<Int8> { _simd_resized(other) }
public func simd_make_char64(_ other: SIMD4<Int8>) -> SIMD64<Int8> { _simd_resized(other) }
public func simd_make_char64(_ other: SIMD8<Int8>) -> SIMD64<Int8> { _simd_resized(other) }
public func simd_make_char64(_ other: SIMD16<Int8>) -> SIMD64<Int8> { _simd_resized(other) }
public func simd_make_char64(_ other: SIMD32<Int8>) -> SIMD64<Int8> { _simd_resized(other) }
public func simd_make_char64(_ other: SIMD64<Int8>) -> SIMD64<Int8> { other }

// uchar
public func simd_make_uchar2(_ x: UInt8, _ y: UInt8) -> SIMD2<UInt8> { SIMD2<UInt8>(x, y) }
public func simd_make_uchar2(_ other: UInt8) -> SIMD2<UInt8> { _simd_first(other) }
public func simd_make_uchar2(_ other: SIMD2<UInt8>) -> SIMD2<UInt8> { other }
public func simd_make_uchar2(_ other: SIMD3<UInt8>) -> SIMD2<UInt8> { _simd_resized(other) }
public func simd_make_uchar2(_ other: SIMD4<UInt8>) -> SIMD2<UInt8> { _simd_resized(other) }
public func simd_make_uchar2(_ other: SIMD8<UInt8>) -> SIMD2<UInt8> { _simd_resized(other) }
public func simd_make_uchar2(_ other: SIMD16<UInt8>) -> SIMD2<UInt8> { _simd_resized(other) }
public func simd_make_uchar2(_ other: SIMD32<UInt8>) -> SIMD2<UInt8> { _simd_resized(other) }
public func simd_make_uchar2(_ other: SIMD64<UInt8>) -> SIMD2<UInt8> { _simd_resized(other) }
public func simd_make_uchar3(_ x: UInt8, _ y: UInt8, _ z: UInt8) -> SIMD3<UInt8> { SIMD3<UInt8>(x, y, z) }
public func simd_make_uchar3(_ x: UInt8, _ yz: SIMD2<UInt8>) -> SIMD3<UInt8> { SIMD3<UInt8>(x, yz.x, yz.y) }
public func simd_make_uchar3(_ xy: SIMD2<UInt8>, _ z: UInt8) -> SIMD3<UInt8> { SIMD3<UInt8>(xy.x, xy.y, z) }
public func simd_make_uchar3(_ other: UInt8) -> SIMD3<UInt8> { _simd_first(other) }
public func simd_make_uchar3(_ other: SIMD2<UInt8>) -> SIMD3<UInt8> { _simd_resized(other) }
public func simd_make_uchar3(_ other: SIMD3<UInt8>) -> SIMD3<UInt8> { other }
public func simd_make_uchar3(_ other: SIMD4<UInt8>) -> SIMD3<UInt8> { _simd_resized(other) }
public func simd_make_uchar3(_ other: SIMD8<UInt8>) -> SIMD3<UInt8> { _simd_resized(other) }
public func simd_make_uchar3(_ other: SIMD16<UInt8>) -> SIMD3<UInt8> { _simd_resized(other) }
public func simd_make_uchar3(_ other: SIMD32<UInt8>) -> SIMD3<UInt8> { _simd_resized(other) }
public func simd_make_uchar3(_ other: SIMD64<UInt8>) -> SIMD3<UInt8> { _simd_resized(other) }
public func simd_make_uchar4(_ x: UInt8, _ y: UInt8, _ z: UInt8, _ w: UInt8) -> SIMD4<UInt8> { SIMD4<UInt8>(x, y, z, w) }
public func simd_make_uchar4(_ x: UInt8, _ y: UInt8, _ zw: SIMD2<UInt8>) -> SIMD4<UInt8> { SIMD4<UInt8>(x, y, zw.x, zw.y) }
public func simd_make_uchar4(_ x: UInt8, _ yz: SIMD2<UInt8>, _ w: UInt8) -> SIMD4<UInt8> { SIMD4<UInt8>(x, yz.x, yz.y, w) }
public func simd_make_uchar4(_ xy: SIMD2<UInt8>, _ z: UInt8, _ w: UInt8) -> SIMD4<UInt8> { SIMD4<UInt8>(xy.x, xy.y, z, w) }
public func simd_make_uchar4(_ x: UInt8, _ yzw: SIMD3<UInt8>) -> SIMD4<UInt8> { SIMD4<UInt8>(x, yzw.x, yzw.y, yzw.z) }
public func simd_make_uchar4(_ xy: SIMD2<UInt8>, _ zw: SIMD2<UInt8>) -> SIMD4<UInt8> { SIMD4<UInt8>(lowHalf: xy, highHalf: zw) }
public func simd_make_uchar4(_ xyz: SIMD3<UInt8>, _ w: UInt8) -> SIMD4<UInt8> { SIMD4<UInt8>(xyz, w) }
public func simd_make_uchar4(_ other: UInt8) -> SIMD4<UInt8> { _simd_first(other) }
public func simd_make_uchar4(_ other: SIMD2<UInt8>) -> SIMD4<UInt8> { _simd_resized(other) }
public func simd_make_uchar4(_ other: SIMD3<UInt8>) -> SIMD4<UInt8> { _simd_resized(other) }
public func simd_make_uchar4(_ other: SIMD4<UInt8>) -> SIMD4<UInt8> { other }
public func simd_make_uchar4(_ other: SIMD8<UInt8>) -> SIMD4<UInt8> { _simd_resized(other) }
public func simd_make_uchar4(_ other: SIMD16<UInt8>) -> SIMD4<UInt8> { _simd_resized(other) }
public func simd_make_uchar4(_ other: SIMD32<UInt8>) -> SIMD4<UInt8> { _simd_resized(other) }
public func simd_make_uchar4(_ other: SIMD64<UInt8>) -> SIMD4<UInt8> { _simd_resized(other) }
public func simd_make_uchar8(_ lo: SIMD4<UInt8>, _ hi: SIMD4<UInt8>) -> SIMD8<UInt8> { SIMD8<UInt8>(lowHalf: lo, highHalf: hi) }
public func simd_make_uchar8(_ other: UInt8) -> SIMD8<UInt8> { _simd_first(other) }
public func simd_make_uchar8(_ other: SIMD2<UInt8>) -> SIMD8<UInt8> { _simd_resized(other) }
public func simd_make_uchar8(_ other: SIMD3<UInt8>) -> SIMD8<UInt8> { _simd_resized(other) }
public func simd_make_uchar8(_ other: SIMD4<UInt8>) -> SIMD8<UInt8> { _simd_resized(other) }
public func simd_make_uchar8(_ other: SIMD8<UInt8>) -> SIMD8<UInt8> { other }
public func simd_make_uchar8(_ other: SIMD16<UInt8>) -> SIMD8<UInt8> { _simd_resized(other) }
public func simd_make_uchar8(_ other: SIMD32<UInt8>) -> SIMD8<UInt8> { _simd_resized(other) }
public func simd_make_uchar8(_ other: SIMD64<UInt8>) -> SIMD8<UInt8> { _simd_resized(other) }
public func simd_make_uchar16(_ lo: SIMD8<UInt8>, _ hi: SIMD8<UInt8>) -> SIMD16<UInt8> { SIMD16<UInt8>(lowHalf: lo, highHalf: hi) }
public func simd_make_uchar16(_ other: UInt8) -> SIMD16<UInt8> { _simd_first(other) }
public func simd_make_uchar16(_ other: SIMD2<UInt8>) -> SIMD16<UInt8> { _simd_resized(other) }
public func simd_make_uchar16(_ other: SIMD3<UInt8>) -> SIMD16<UInt8> { _simd_resized(other) }
public func simd_make_uchar16(_ other: SIMD4<UInt8>) -> SIMD16<UInt8> { _simd_resized(other) }
public func simd_make_uchar16(_ other: SIMD8<UInt8>) -> SIMD16<UInt8> { _simd_resized(other) }
public func simd_make_uchar16(_ other: SIMD16<UInt8>) -> SIMD16<UInt8> { other }
public func simd_make_uchar16(_ other: SIMD32<UInt8>) -> SIMD16<UInt8> { _simd_resized(other) }
public func simd_make_uchar16(_ other: SIMD64<UInt8>) -> SIMD16<UInt8> { _simd_resized(other) }
public func simd_make_uchar32(_ lo: SIMD16<UInt8>, _ hi: SIMD16<UInt8>) -> SIMD32<UInt8> { SIMD32<UInt8>(lowHalf: lo, highHalf: hi) }
public func simd_make_uchar32(_ other: UInt8) -> SIMD32<UInt8> { _simd_first(other) }
public func simd_make_uchar32(_ other: SIMD2<UInt8>) -> SIMD32<UInt8> { _simd_resized(other) }
public func simd_make_uchar32(_ other: SIMD3<UInt8>) -> SIMD32<UInt8> { _simd_resized(other) }
public func simd_make_uchar32(_ other: SIMD4<UInt8>) -> SIMD32<UInt8> { _simd_resized(other) }
public func simd_make_uchar32(_ other: SIMD8<UInt8>) -> SIMD32<UInt8> { _simd_resized(other) }
public func simd_make_uchar32(_ other: SIMD16<UInt8>) -> SIMD32<UInt8> { _simd_resized(other) }
public func simd_make_uchar32(_ other: SIMD32<UInt8>) -> SIMD32<UInt8> { other }
public func simd_make_uchar32(_ other: SIMD64<UInt8>) -> SIMD32<UInt8> { _simd_resized(other) }
public func simd_make_uchar64(_ lo: SIMD32<UInt8>, _ hi: SIMD32<UInt8>) -> SIMD64<UInt8> { SIMD64<UInt8>(lowHalf: lo, highHalf: hi) }
public func simd_make_uchar64(_ other: UInt8) -> SIMD64<UInt8> { _simd_first(other) }
public func simd_make_uchar64(_ other: SIMD2<UInt8>) -> SIMD64<UInt8> { _simd_resized(other) }
public func simd_make_uchar64(_ other: SIMD3<UInt8>) -> SIMD64<UInt8> { _simd_resized(other) }
public func simd_make_uchar64(_ other: SIMD4<UInt8>) -> SIMD64<UInt8> { _simd_resized(other) }
public func simd_make_uchar64(_ other: SIMD8<UInt8>) -> SIMD64<UInt8> { _simd_resized(other) }
public func simd_make_uchar64(_ other: SIMD16<UInt8>) -> SIMD64<UInt8> { _simd_resized(other) }
public func simd_make_uchar64(_ other: SIMD32<UInt8>) -> SIMD64<UInt8> { _simd_resized(other) }
public func simd_make_uchar64(_ other: SIMD64<UInt8>) -> SIMD64<UInt8> { other }

// short
public func simd_make_short2(_ x: Int16, _ y: Int16) -> SIMD2<Int16> { SIMD2<Int16>(x, y) }
public func simd_make_short2(_ other: Int16) -> SIMD2<Int16> { _simd_first(other) }
public func simd_make_short2(_ other: SIMD2<Int16>) -> SIMD2<Int16> { other }
public func simd_make_short2(_ other: SIMD3<Int16>) -> SIMD2<Int16> { _simd_resized(other) }
public func simd_make_short2(_ other: SIMD4<Int16>) -> SIMD2<Int16> { _simd_resized(other) }
public func simd_make_short2(_ other: SIMD8<Int16>) -> SIMD2<Int16> { _simd_resized(other) }
public func simd_make_short2(_ other: SIMD16<Int16>) -> SIMD2<Int16> { _simd_resized(other) }
public func simd_make_short2(_ other: SIMD32<Int16>) -> SIMD2<Int16> { _simd_resized(other) }
public func simd_make_short3(_ x: Int16, _ y: Int16, _ z: Int16) -> SIMD3<Int16> { SIMD3<Int16>(x, y, z) }
public func simd_make_short3(_ x: Int16, _ yz: SIMD2<Int16>) -> SIMD3<Int16> { SIMD3<Int16>(x, yz.x, yz.y) }
public func simd_make_short3(_ xy: SIMD2<Int16>, _ z: Int16) -> SIMD3<Int16> { SIMD3<Int16>(xy.x, xy.y, z) }
public func simd_make_short3(_ other: Int16) -> SIMD3<Int16> { _simd_first(other) }
public func simd_make_short3(_ other: SIMD2<Int16>) -> SIMD3<Int16> { _simd_resized(other) }
public func simd_make_short3(_ other: SIMD3<Int16>) -> SIMD3<Int16> { other }
public func simd_make_short3(_ other: SIMD4<Int16>) -> SIMD3<Int16> { _simd_resized(other) }
public func simd_make_short3(_ other: SIMD8<Int16>) -> SIMD3<Int16> { _simd_resized(other) }
public func simd_make_short3(_ other: SIMD16<Int16>) -> SIMD3<Int16> { _simd_resized(other) }
public func simd_make_short3(_ other: SIMD32<Int16>) -> SIMD3<Int16> { _simd_resized(other) }
public func simd_make_short4(_ x: Int16, _ y: Int16, _ z: Int16, _ w: Int16) -> SIMD4<Int16> { SIMD4<Int16>(x, y, z, w) }
public func simd_make_short4(_ x: Int16, _ y: Int16, _ zw: SIMD2<Int16>) -> SIMD4<Int16> { SIMD4<Int16>(x, y, zw.x, zw.y) }
public func simd_make_short4(_ x: Int16, _ yz: SIMD2<Int16>, _ w: Int16) -> SIMD4<Int16> { SIMD4<Int16>(x, yz.x, yz.y, w) }
public func simd_make_short4(_ xy: SIMD2<Int16>, _ z: Int16, _ w: Int16) -> SIMD4<Int16> { SIMD4<Int16>(xy.x, xy.y, z, w) }
public func simd_make_short4(_ x: Int16, _ yzw: SIMD3<Int16>) -> SIMD4<Int16> { SIMD4<Int16>(x, yzw.x, yzw.y, yzw.z) }
public func simd_make_short4(_ xy: SIMD2<Int16>, _ zw: SIMD2<Int16>) -> SIMD4<Int16> { SIMD4<Int16>(lowHalf: xy, highHalf: zw) }
public func simd_make_short4(_ xyz: SIMD3<Int16>, _ w: Int16) -> SIMD4<Int16> { SIMD4<Int16>(xyz, w) }
public func simd_make_short4(_ other: Int16) -> SIMD4<Int16> { _simd_first(other) }
public func simd_make_short4(_ other: SIMD2<Int16>) -> SIMD4<Int16> { _simd_resized(other) }
public func simd_make_short4(_ other: SIMD3<Int16>) -> SIMD4<Int16> { _simd_resized(other) }
public func simd_make_short4(_ other: SIMD4<Int16>) -> SIMD4<Int16> { other }
public func simd_make_short4(_ other: SIMD8<Int16>) -> SIMD4<Int16> { _simd_resized(other) }
public func simd_make_short4(_ other: SIMD16<Int16>) -> SIMD4<Int16> { _simd_resized(other) }
public func simd_make_short4(_ other: SIMD32<Int16>) -> SIMD4<Int16> { _simd_resized(other) }
public func simd_make_short8(_ lo: SIMD4<Int16>, _ hi: SIMD4<Int16>) -> SIMD8<Int16> { SIMD8<Int16>(lowHalf: lo, highHalf: hi) }
public func simd_make_short8(_ other: Int16) -> SIMD8<Int16> { _simd_first(other) }
public func simd_make_short8(_ other: SIMD2<Int16>) -> SIMD8<Int16> { _simd_resized(other) }
public func simd_make_short8(_ other: SIMD3<Int16>) -> SIMD8<Int16> { _simd_resized(other) }
public func simd_make_short8(_ other: SIMD4<Int16>) -> SIMD8<Int16> { _simd_resized(other) }
public func simd_make_short8(_ other: SIMD8<Int16>) -> SIMD8<Int16> { other }
public func simd_make_short8(_ other: SIMD16<Int16>) -> SIMD8<Int16> { _simd_resized(other) }
public func simd_make_short8(_ other: SIMD32<Int16>) -> SIMD8<Int16> { _simd_resized(other) }
public func simd_make_short16(_ lo: SIMD8<Int16>, _ hi: SIMD8<Int16>) -> SIMD16<Int16> { SIMD16<Int16>(lowHalf: lo, highHalf: hi) }
public func simd_make_short16(_ other: Int16) -> SIMD16<Int16> { _simd_first(other) }
public func simd_make_short16(_ other: SIMD2<Int16>) -> SIMD16<Int16> { _simd_resized(other) }
public func simd_make_short16(_ other: SIMD3<Int16>) -> SIMD16<Int16> { _simd_resized(other) }
public func simd_make_short16(_ other: SIMD4<Int16>) -> SIMD16<Int16> { _simd_resized(other) }
public func simd_make_short16(_ other: SIMD8<Int16>) -> SIMD16<Int16> { _simd_resized(other) }
public func simd_make_short16(_ other: SIMD16<Int16>) -> SIMD16<Int16> { other }
public func simd_make_short16(_ other: SIMD32<Int16>) -> SIMD16<Int16> { _simd_resized(other) }
public func simd_make_short32(_ lo: SIMD16<Int16>, _ hi: SIMD16<Int16>) -> SIMD32<Int16> { SIMD32<Int16>(lowHalf: lo, highHalf: hi) }
public func simd_make_short32(_ other: Int16) -> SIMD32<Int16> { _simd_first(other) }
public func simd_make_short32(_ other: SIMD2<Int16>) -> SIMD32<Int16> { _simd_resized(other) }
public func simd_make_short32(_ other: SIMD3<Int16>) -> SIMD32<Int16> { _simd_resized(other) }
public func simd_make_short32(_ other: SIMD4<Int16>) -> SIMD32<Int16> { _simd_resized(other) }
public func simd_make_short32(_ other: SIMD8<Int16>) -> SIMD32<Int16> { _simd_resized(other) }
public func simd_make_short32(_ other: SIMD16<Int16>) -> SIMD32<Int16> { _simd_resized(other) }
public func simd_make_short32(_ other: SIMD32<Int16>) -> SIMD32<Int16> { other }

// ushort
public func simd_make_ushort2(_ x: UInt16, _ y: UInt16) -> SIMD2<UInt16> { SIMD2<UInt16>(x, y) }
public func simd_make_ushort2(_ other: UInt16) -> SIMD2<UInt16> { _simd_first(other) }
public func simd_make_ushort2(_ other: SIMD2<UInt16>) -> SIMD2<UInt16> { other }
public func simd_make_ushort2(_ other: SIMD3<UInt16>) -> SIMD2<UInt16> { _simd_resized(other) }
public func simd_make_ushort2(_ other: SIMD4<UInt16>) -> SIMD2<UInt16> { _simd_resized(other) }
public func simd_make_ushort2(_ other: SIMD8<UInt16>) -> SIMD2<UInt16> { _simd_resized(other) }
public func simd_make_ushort2(_ other: SIMD16<UInt16>) -> SIMD2<UInt16> { _simd_resized(other) }
public func simd_make_ushort2(_ other: SIMD32<UInt16>) -> SIMD2<UInt16> { _simd_resized(other) }
public func simd_make_ushort3(_ x: UInt16, _ y: UInt16, _ z: UInt16) -> SIMD3<UInt16> { SIMD3<UInt16>(x, y, z) }
public func simd_make_ushort3(_ x: UInt16, _ yz: SIMD2<UInt16>) -> SIMD3<UInt16> { SIMD3<UInt16>(x, yz.x, yz.y) }
public func simd_make_ushort3(_ xy: SIMD2<UInt16>, _ z: UInt16) -> SIMD3<UInt16> { SIMD3<UInt16>(xy.x, xy.y, z) }
public func simd_make_ushort3(_ other: UInt16) -> SIMD3<UInt16> { _simd_first(other) }
public func simd_make_ushort3(_ other: SIMD2<UInt16>) -> SIMD3<UInt16> { _simd_resized(other) }
public func simd_make_ushort3(_ other: SIMD3<UInt16>) -> SIMD3<UInt16> { other }
public func simd_make_ushort3(_ other: SIMD4<UInt16>) -> SIMD3<UInt16> { _simd_resized(other) }
public func simd_make_ushort3(_ other: SIMD8<UInt16>) -> SIMD3<UInt16> { _simd_resized(other) }
public func simd_make_ushort3(_ other: SIMD16<UInt16>) -> SIMD3<UInt16> { _simd_resized(other) }
public func simd_make_ushort3(_ other: SIMD32<UInt16>) -> SIMD3<UInt16> { _simd_resized(other) }
public func simd_make_ushort4(_ x: UInt16, _ y: UInt16, _ z: UInt16, _ w: UInt16) -> SIMD4<UInt16> { SIMD4<UInt16>(x, y, z, w) }
public func simd_make_ushort4(_ x: UInt16, _ y: UInt16, _ zw: SIMD2<UInt16>) -> SIMD4<UInt16> { SIMD4<UInt16>(x, y, zw.x, zw.y) }
public func simd_make_ushort4(_ x: UInt16, _ yz: SIMD2<UInt16>, _ w: UInt16) -> SIMD4<UInt16> { SIMD4<UInt16>(x, yz.x, yz.y, w) }
public func simd_make_ushort4(_ xy: SIMD2<UInt16>, _ z: UInt16, _ w: UInt16) -> SIMD4<UInt16> { SIMD4<UInt16>(xy.x, xy.y, z, w) }
public func simd_make_ushort4(_ x: UInt16, _ yzw: SIMD3<UInt16>) -> SIMD4<UInt16> { SIMD4<UInt16>(x, yzw.x, yzw.y, yzw.z) }
public func simd_make_ushort4(_ xy: SIMD2<UInt16>, _ zw: SIMD2<UInt16>) -> SIMD4<UInt16> { SIMD4<UInt16>(lowHalf: xy, highHalf: zw) }
public func simd_make_ushort4(_ xyz: SIMD3<UInt16>, _ w: UInt16) -> SIMD4<UInt16> { SIMD4<UInt16>(xyz, w) }
public func simd_make_ushort4(_ other: UInt16) -> SIMD4<UInt16> { _simd_first(other) }
public func simd_make_ushort4(_ other: SIMD2<UInt16>) -> SIMD4<UInt16> { _simd_resized(other) }
public func simd_make_ushort4(_ other: SIMD3<UInt16>) -> SIMD4<UInt16> { _simd_resized(other) }
public func simd_make_ushort4(_ other: SIMD4<UInt16>) -> SIMD4<UInt16> { other }
public func simd_make_ushort4(_ other: SIMD8<UInt16>) -> SIMD4<UInt16> { _simd_resized(other) }
public func simd_make_ushort4(_ other: SIMD16<UInt16>) -> SIMD4<UInt16> { _simd_resized(other) }
public func simd_make_ushort4(_ other: SIMD32<UInt16>) -> SIMD4<UInt16> { _simd_resized(other) }
public func simd_make_ushort8(_ lo: SIMD4<UInt16>, _ hi: SIMD4<UInt16>) -> SIMD8<UInt16> { SIMD8<UInt16>(lowHalf: lo, highHalf: hi) }
public func simd_make_ushort8(_ other: UInt16) -> SIMD8<UInt16> { _simd_first(other) }
public func simd_make_ushort8(_ other: SIMD2<UInt16>) -> SIMD8<UInt16> { _simd_resized(other) }
public func simd_make_ushort8(_ other: SIMD3<UInt16>) -> SIMD8<UInt16> { _simd_resized(other) }
public func simd_make_ushort8(_ other: SIMD4<UInt16>) -> SIMD8<UInt16> { _simd_resized(other) }
public func simd_make_ushort8(_ other: SIMD8<UInt16>) -> SIMD8<UInt16> { other }
public func simd_make_ushort8(_ other: SIMD16<UInt16>) -> SIMD8<UInt16> { _simd_resized(other) }
public func simd_make_ushort8(_ other: SIMD32<UInt16>) -> SIMD8<UInt16> { _simd_resized(other) }
public func simd_make_ushort16(_ lo: SIMD8<UInt16>, _ hi: SIMD8<UInt16>) -> SIMD16<UInt16> { SIMD16<UInt16>(lowHalf: lo, highHalf: hi) }
public func simd_make_ushort16(_ other: UInt16) -> SIMD16<UInt16> { _simd_first(other) }
public func simd_make_ushort16(_ other: SIMD2<UInt16>) -> SIMD16<UInt16> { _simd_resized(other) }
public func simd_make_ushort16(_ other: SIMD3<UInt16>) -> SIMD16<UInt16> { _simd_resized(other) }
public func simd_make_ushort16(_ other: SIMD4<UInt16>) -> SIMD16<UInt16> { _simd_resized(other) }
public func simd_make_ushort16(_ other: SIMD8<UInt16>) -> SIMD16<UInt16> { _simd_resized(other) }
public func simd_make_ushort16(_ other: SIMD16<UInt16>) -> SIMD16<UInt16> { other }
public func simd_make_ushort16(_ other: SIMD32<UInt16>) -> SIMD16<UInt16> { _simd_resized(other) }
public func simd_make_ushort32(_ lo: SIMD16<UInt16>, _ hi: SIMD16<UInt16>) -> SIMD32<UInt16> { SIMD32<UInt16>(lowHalf: lo, highHalf: hi) }
public func simd_make_ushort32(_ other: UInt16) -> SIMD32<UInt16> { _simd_first(other) }
public func simd_make_ushort32(_ other: SIMD2<UInt16>) -> SIMD32<UInt16> { _simd_resized(other) }
public func simd_make_ushort32(_ other: SIMD3<UInt16>) -> SIMD32<UInt16> { _simd_resized(other) }
public func simd_make_ushort32(_ other: SIMD4<UInt16>) -> SIMD32<UInt16> { _simd_resized(other) }
public func simd_make_ushort32(_ other: SIMD8<UInt16>) -> SIMD32<UInt16> { _simd_resized(other) }
public func simd_make_ushort32(_ other: SIMD16<UInt16>) -> SIMD32<UInt16> { _simd_resized(other) }
public func simd_make_ushort32(_ other: SIMD32<UInt16>) -> SIMD32<UInt16> { other }

// int
public func simd_make_int2(_ x: Int32, _ y: Int32) -> SIMD2<Int32> { SIMD2<Int32>(x, y) }
public func simd_make_int2(_ other: Int32) -> SIMD2<Int32> { _simd_first(other) }
public func simd_make_int2(_ other: SIMD2<Int32>) -> SIMD2<Int32> { other }
public func simd_make_int2(_ other: SIMD3<Int32>) -> SIMD2<Int32> { _simd_resized(other) }
public func simd_make_int2(_ other: SIMD4<Int32>) -> SIMD2<Int32> { _simd_resized(other) }
public func simd_make_int2(_ other: SIMD8<Int32>) -> SIMD2<Int32> { _simd_resized(other) }
public func simd_make_int2(_ other: SIMD16<Int32>) -> SIMD2<Int32> { _simd_resized(other) }
public func simd_make_int3(_ x: Int32, _ y: Int32, _ z: Int32) -> SIMD3<Int32> { SIMD3<Int32>(x, y, z) }
public func simd_make_int3(_ x: Int32, _ yz: SIMD2<Int32>) -> SIMD3<Int32> { SIMD3<Int32>(x, yz.x, yz.y) }
public func simd_make_int3(_ xy: SIMD2<Int32>, _ z: Int32) -> SIMD3<Int32> { SIMD3<Int32>(xy.x, xy.y, z) }
public func simd_make_int3(_ other: Int32) -> SIMD3<Int32> { _simd_first(other) }
public func simd_make_int3(_ other: SIMD2<Int32>) -> SIMD3<Int32> { _simd_resized(other) }
public func simd_make_int3(_ other: SIMD3<Int32>) -> SIMD3<Int32> { other }
public func simd_make_int3(_ other: SIMD4<Int32>) -> SIMD3<Int32> { _simd_resized(other) }
public func simd_make_int3(_ other: SIMD8<Int32>) -> SIMD3<Int32> { _simd_resized(other) }
public func simd_make_int3(_ other: SIMD16<Int32>) -> SIMD3<Int32> { _simd_resized(other) }
public func simd_make_int4(_ x: Int32, _ y: Int32, _ z: Int32, _ w: Int32) -> SIMD4<Int32> { SIMD4<Int32>(x, y, z, w) }
public func simd_make_int4(_ x: Int32, _ y: Int32, _ zw: SIMD2<Int32>) -> SIMD4<Int32> { SIMD4<Int32>(x, y, zw.x, zw.y) }
public func simd_make_int4(_ x: Int32, _ yz: SIMD2<Int32>, _ w: Int32) -> SIMD4<Int32> { SIMD4<Int32>(x, yz.x, yz.y, w) }
public func simd_make_int4(_ xy: SIMD2<Int32>, _ z: Int32, _ w: Int32) -> SIMD4<Int32> { SIMD4<Int32>(xy.x, xy.y, z, w) }
public func simd_make_int4(_ x: Int32, _ yzw: SIMD3<Int32>) -> SIMD4<Int32> { SIMD4<Int32>(x, yzw.x, yzw.y, yzw.z) }
public func simd_make_int4(_ xy: SIMD2<Int32>, _ zw: SIMD2<Int32>) -> SIMD4<Int32> { SIMD4<Int32>(lowHalf: xy, highHalf: zw) }
public func simd_make_int4(_ xyz: SIMD3<Int32>, _ w: Int32) -> SIMD4<Int32> { SIMD4<Int32>(xyz, w) }
public func simd_make_int4(_ other: Int32) -> SIMD4<Int32> { _simd_first(other) }
public func simd_make_int4(_ other: SIMD2<Int32>) -> SIMD4<Int32> { _simd_resized(other) }
public func simd_make_int4(_ other: SIMD3<Int32>) -> SIMD4<Int32> { _simd_resized(other) }
public func simd_make_int4(_ other: SIMD4<Int32>) -> SIMD4<Int32> { other }
public func simd_make_int4(_ other: SIMD8<Int32>) -> SIMD4<Int32> { _simd_resized(other) }
public func simd_make_int4(_ other: SIMD16<Int32>) -> SIMD4<Int32> { _simd_resized(other) }
public func simd_make_int8(_ lo: SIMD4<Int32>, _ hi: SIMD4<Int32>) -> SIMD8<Int32> { SIMD8<Int32>(lowHalf: lo, highHalf: hi) }
public func simd_make_int8(_ other: Int32) -> SIMD8<Int32> { _simd_first(other) }
public func simd_make_int8(_ other: SIMD2<Int32>) -> SIMD8<Int32> { _simd_resized(other) }
public func simd_make_int8(_ other: SIMD3<Int32>) -> SIMD8<Int32> { _simd_resized(other) }
public func simd_make_int8(_ other: SIMD4<Int32>) -> SIMD8<Int32> { _simd_resized(other) }
public func simd_make_int8(_ other: SIMD8<Int32>) -> SIMD8<Int32> { other }
public func simd_make_int8(_ other: SIMD16<Int32>) -> SIMD8<Int32> { _simd_resized(other) }
public func simd_make_int16(_ lo: SIMD8<Int32>, _ hi: SIMD8<Int32>) -> SIMD16<Int32> { SIMD16<Int32>(lowHalf: lo, highHalf: hi) }
public func simd_make_int16(_ other: Int32) -> SIMD16<Int32> { _simd_first(other) }
public func simd_make_int16(_ other: SIMD2<Int32>) -> SIMD16<Int32> { _simd_resized(other) }
public func simd_make_int16(_ other: SIMD3<Int32>) -> SIMD16<Int32> { _simd_resized(other) }
public func simd_make_int16(_ other: SIMD4<Int32>) -> SIMD16<Int32> { _simd_resized(other) }
public func simd_make_int16(_ other: SIMD8<Int32>) -> SIMD16<Int32> { _simd_resized(other) }
public func simd_make_int16(_ other: SIMD16<Int32>) -> SIMD16<Int32> { other }

// uint
public func simd_make_uint2(_ x: UInt32, _ y: UInt32) -> SIMD2<UInt32> { SIMD2<UInt32>(x, y) }
public func simd_make_uint2(_ other: UInt32) -> SIMD2<UInt32> { _simd_first(other) }
public func simd_make_uint2(_ other: SIMD2<UInt32>) -> SIMD2<UInt32> { other }
public func simd_make_uint2(_ other: SIMD3<UInt32>) -> SIMD2<UInt32> { _simd_resized(other) }
public func simd_make_uint2(_ other: SIMD4<UInt32>) -> SIMD2<UInt32> { _simd_resized(other) }
public func simd_make_uint2(_ other: SIMD8<UInt32>) -> SIMD2<UInt32> { _simd_resized(other) }
public func simd_make_uint2(_ other: SIMD16<UInt32>) -> SIMD2<UInt32> { _simd_resized(other) }
public func simd_make_uint3(_ x: UInt32, _ y: UInt32, _ z: UInt32) -> SIMD3<UInt32> { SIMD3<UInt32>(x, y, z) }
public func simd_make_uint3(_ x: UInt32, _ yz: SIMD2<UInt32>) -> SIMD3<UInt32> { SIMD3<UInt32>(x, yz.x, yz.y) }
public func simd_make_uint3(_ xy: SIMD2<UInt32>, _ z: UInt32) -> SIMD3<UInt32> { SIMD3<UInt32>(xy.x, xy.y, z) }
public func simd_make_uint3(_ other: UInt32) -> SIMD3<UInt32> { _simd_first(other) }
public func simd_make_uint3(_ other: SIMD2<UInt32>) -> SIMD3<UInt32> { _simd_resized(other) }
public func simd_make_uint3(_ other: SIMD3<UInt32>) -> SIMD3<UInt32> { other }
public func simd_make_uint3(_ other: SIMD4<UInt32>) -> SIMD3<UInt32> { _simd_resized(other) }
public func simd_make_uint3(_ other: SIMD8<UInt32>) -> SIMD3<UInt32> { _simd_resized(other) }
public func simd_make_uint3(_ other: SIMD16<UInt32>) -> SIMD3<UInt32> { _simd_resized(other) }
public func simd_make_uint4(_ x: UInt32, _ y: UInt32, _ z: UInt32, _ w: UInt32) -> SIMD4<UInt32> { SIMD4<UInt32>(x, y, z, w) }
public func simd_make_uint4(_ x: UInt32, _ y: UInt32, _ zw: SIMD2<UInt32>) -> SIMD4<UInt32> { SIMD4<UInt32>(x, y, zw.x, zw.y) }
public func simd_make_uint4(_ x: UInt32, _ yz: SIMD2<UInt32>, _ w: UInt32) -> SIMD4<UInt32> { SIMD4<UInt32>(x, yz.x, yz.y, w) }
public func simd_make_uint4(_ xy: SIMD2<UInt32>, _ z: UInt32, _ w: UInt32) -> SIMD4<UInt32> { SIMD4<UInt32>(xy.x, xy.y, z, w) }
public func simd_make_uint4(_ x: UInt32, _ yzw: SIMD3<UInt32>) -> SIMD4<UInt32> { SIMD4<UInt32>(x, yzw.x, yzw.y, yzw.z) }
public func simd_make_uint4(_ xy: SIMD2<UInt32>, _ zw: SIMD2<UInt32>) -> SIMD4<UInt32> { SIMD4<UInt32>(lowHalf: xy, highHalf: zw) }
public func simd_make_uint4(_ xyz: SIMD3<UInt32>, _ w: UInt32) -> SIMD4<UInt32> { SIMD4<UInt32>(xyz, w) }
public func simd_make_uint4(_ other: UInt32) -> SIMD4<UInt32> { _simd_first(other) }
public func simd_make_uint4(_ other: SIMD2<UInt32>) -> SIMD4<UInt32> { _simd_resized(other) }
public func simd_make_uint4(_ other: SIMD3<UInt32>) -> SIMD4<UInt32> { _simd_resized(other) }
public func simd_make_uint4(_ other: SIMD4<UInt32>) -> SIMD4<UInt32> { other }
public func simd_make_uint4(_ other: SIMD8<UInt32>) -> SIMD4<UInt32> { _simd_resized(other) }
public func simd_make_uint4(_ other: SIMD16<UInt32>) -> SIMD4<UInt32> { _simd_resized(other) }
public func simd_make_uint8(_ lo: SIMD4<UInt32>, _ hi: SIMD4<UInt32>) -> SIMD8<UInt32> { SIMD8<UInt32>(lowHalf: lo, highHalf: hi) }
public func simd_make_uint8(_ other: UInt32) -> SIMD8<UInt32> { _simd_first(other) }
public func simd_make_uint8(_ other: SIMD2<UInt32>) -> SIMD8<UInt32> { _simd_resized(other) }
public func simd_make_uint8(_ other: SIMD3<UInt32>) -> SIMD8<UInt32> { _simd_resized(other) }
public func simd_make_uint8(_ other: SIMD4<UInt32>) -> SIMD8<UInt32> { _simd_resized(other) }
public func simd_make_uint8(_ other: SIMD8<UInt32>) -> SIMD8<UInt32> { other }
public func simd_make_uint8(_ other: SIMD16<UInt32>) -> SIMD8<UInt32> { _simd_resized(other) }
public func simd_make_uint16(_ lo: SIMD8<UInt32>, _ hi: SIMD8<UInt32>) -> SIMD16<UInt32> { SIMD16<UInt32>(lowHalf: lo, highHalf: hi) }
public func simd_make_uint16(_ other: UInt32) -> SIMD16<UInt32> { _simd_first(other) }
public func simd_make_uint16(_ other: SIMD2<UInt32>) -> SIMD16<UInt32> { _simd_resized(other) }
public func simd_make_uint16(_ other: SIMD3<UInt32>) -> SIMD16<UInt32> { _simd_resized(other) }
public func simd_make_uint16(_ other: SIMD4<UInt32>) -> SIMD16<UInt32> { _simd_resized(other) }
public func simd_make_uint16(_ other: SIMD8<UInt32>) -> SIMD16<UInt32> { _simd_resized(other) }
public func simd_make_uint16(_ other: SIMD16<UInt32>) -> SIMD16<UInt32> { other }

// float
public func simd_make_float2(_ x: Float, _ y: Float) -> SIMD2<Float> { SIMD2<Float>(x, y) }
public func simd_make_float2(_ other: Float) -> SIMD2<Float> { _simd_first(other) }
public func simd_make_float2(_ other: SIMD2<Float>) -> SIMD2<Float> { other }
public func simd_make_float2(_ other: SIMD3<Float>) -> SIMD2<Float> { _simd_resized(other) }
public func simd_make_float2(_ other: SIMD4<Float>) -> SIMD2<Float> { _simd_resized(other) }
public func simd_make_float2(_ other: SIMD8<Float>) -> SIMD2<Float> { _simd_resized(other) }
public func simd_make_float2(_ other: SIMD16<Float>) -> SIMD2<Float> { _simd_resized(other) }
public func simd_make_float3(_ x: Float, _ y: Float, _ z: Float) -> SIMD3<Float> { SIMD3<Float>(x, y, z) }
public func simd_make_float3(_ x: Float, _ yz: SIMD2<Float>) -> SIMD3<Float> { SIMD3<Float>(x, yz.x, yz.y) }
public func simd_make_float3(_ xy: SIMD2<Float>, _ z: Float) -> SIMD3<Float> { SIMD3<Float>(xy.x, xy.y, z) }
public func simd_make_float3(_ other: Float) -> SIMD3<Float> { _simd_first(other) }
public func simd_make_float3(_ other: SIMD2<Float>) -> SIMD3<Float> { _simd_resized(other) }
public func simd_make_float3(_ other: SIMD3<Float>) -> SIMD3<Float> { other }
public func simd_make_float3(_ other: SIMD4<Float>) -> SIMD3<Float> { _simd_resized(other) }
public func simd_make_float3(_ other: SIMD8<Float>) -> SIMD3<Float> { _simd_resized(other) }
public func simd_make_float3(_ other: SIMD16<Float>) -> SIMD3<Float> { _simd_resized(other) }
public func simd_make_float4(_ x: Float, _ y: Float, _ z: Float, _ w: Float) -> SIMD4<Float> { SIMD4<Float>(x, y, z, w) }
public func simd_make_float4(_ x: Float, _ y: Float, _ zw: SIMD2<Float>) -> SIMD4<Float> { SIMD4<Float>(x, y, zw.x, zw.y) }
public func simd_make_float4(_ x: Float, _ yz: SIMD2<Float>, _ w: Float) -> SIMD4<Float> { SIMD4<Float>(x, yz.x, yz.y, w) }
public func simd_make_float4(_ xy: SIMD2<Float>, _ z: Float, _ w: Float) -> SIMD4<Float> { SIMD4<Float>(xy.x, xy.y, z, w) }
public func simd_make_float4(_ x: Float, _ yzw: SIMD3<Float>) -> SIMD4<Float> { SIMD4<Float>(x, yzw.x, yzw.y, yzw.z) }
public func simd_make_float4(_ xy: SIMD2<Float>, _ zw: SIMD2<Float>) -> SIMD4<Float> { SIMD4<Float>(lowHalf: xy, highHalf: zw) }
public func simd_make_float4(_ xyz: SIMD3<Float>, _ w: Float) -> SIMD4<Float> { SIMD4<Float>(xyz, w) }
public func simd_make_float4(_ other: Float) -> SIMD4<Float> { _simd_first(other) }
public func simd_make_float4(_ other: SIMD2<Float>) -> SIMD4<Float> { _simd_resized(other) }
public func simd_make_float4(_ other: SIMD3<Float>) -> SIMD4<Float> { _simd_resized(other) }
public func simd_make_float4(_ other: SIMD4<Float>) -> SIMD4<Float> { other }
public func simd_make_float4(_ other: SIMD8<Float>) -> SIMD4<Float> { _simd_resized(other) }
public func simd_make_float4(_ other: SIMD16<Float>) -> SIMD4<Float> { _simd_resized(other) }
public func simd_make_float8(_ lo: SIMD4<Float>, _ hi: SIMD4<Float>) -> SIMD8<Float> { SIMD8<Float>(lowHalf: lo, highHalf: hi) }
public func simd_make_float8(_ other: Float) -> SIMD8<Float> { _simd_first(other) }
public func simd_make_float8(_ other: SIMD2<Float>) -> SIMD8<Float> { _simd_resized(other) }
public func simd_make_float8(_ other: SIMD3<Float>) -> SIMD8<Float> { _simd_resized(other) }
public func simd_make_float8(_ other: SIMD4<Float>) -> SIMD8<Float> { _simd_resized(other) }
public func simd_make_float8(_ other: SIMD8<Float>) -> SIMD8<Float> { other }
public func simd_make_float8(_ other: SIMD16<Float>) -> SIMD8<Float> { _simd_resized(other) }
public func simd_make_float16(_ lo: SIMD8<Float>, _ hi: SIMD8<Float>) -> SIMD16<Float> { SIMD16<Float>(lowHalf: lo, highHalf: hi) }
public func simd_make_float16(_ other: Float) -> SIMD16<Float> { _simd_first(other) }
public func simd_make_float16(_ other: SIMD2<Float>) -> SIMD16<Float> { _simd_resized(other) }
public func simd_make_float16(_ other: SIMD3<Float>) -> SIMD16<Float> { _simd_resized(other) }
public func simd_make_float16(_ other: SIMD4<Float>) -> SIMD16<Float> { _simd_resized(other) }
public func simd_make_float16(_ other: SIMD8<Float>) -> SIMD16<Float> { _simd_resized(other) }
public func simd_make_float16(_ other: SIMD16<Float>) -> SIMD16<Float> { other }

// long
public func simd_make_long2(_ x: Int, _ y: Int) -> SIMD2<Int> { SIMD2<Int>(x, y) }
public func simd_make_long2(_ other: Int) -> SIMD2<Int> { _simd_first(other) }
public func simd_make_long2(_ other: SIMD2<Int>) -> SIMD2<Int> { other }
public func simd_make_long2(_ other: SIMD3<Int>) -> SIMD2<Int> { _simd_resized(other) }
public func simd_make_long2(_ other: SIMD4<Int>) -> SIMD2<Int> { _simd_resized(other) }
public func simd_make_long2(_ other: SIMD8<Int>) -> SIMD2<Int> { _simd_resized(other) }
public func simd_make_long3(_ x: Int, _ y: Int, _ z: Int) -> SIMD3<Int> { SIMD3<Int>(x, y, z) }
public func simd_make_long3(_ x: Int, _ yz: SIMD2<Int>) -> SIMD3<Int> { SIMD3<Int>(x, yz.x, yz.y) }
public func simd_make_long3(_ xy: SIMD2<Int>, _ z: Int) -> SIMD3<Int> { SIMD3<Int>(xy.x, xy.y, z) }
public func simd_make_long3(_ other: Int) -> SIMD3<Int> { _simd_first(other) }
public func simd_make_long3(_ other: SIMD2<Int>) -> SIMD3<Int> { _simd_resized(other) }
public func simd_make_long3(_ other: SIMD3<Int>) -> SIMD3<Int> { other }
public func simd_make_long3(_ other: SIMD4<Int>) -> SIMD3<Int> { _simd_resized(other) }
public func simd_make_long3(_ other: SIMD8<Int>) -> SIMD3<Int> { _simd_resized(other) }
public func simd_make_long4(_ x: Int, _ y: Int, _ z: Int, _ w: Int) -> SIMD4<Int> { SIMD4<Int>(x, y, z, w) }
public func simd_make_long4(_ x: Int, _ y: Int, _ zw: SIMD2<Int>) -> SIMD4<Int> { SIMD4<Int>(x, y, zw.x, zw.y) }
public func simd_make_long4(_ x: Int, _ yz: SIMD2<Int>, _ w: Int) -> SIMD4<Int> { SIMD4<Int>(x, yz.x, yz.y, w) }
public func simd_make_long4(_ xy: SIMD2<Int>, _ z: Int, _ w: Int) -> SIMD4<Int> { SIMD4<Int>(xy.x, xy.y, z, w) }
public func simd_make_long4(_ x: Int, _ yzw: SIMD3<Int>) -> SIMD4<Int> { SIMD4<Int>(x, yzw.x, yzw.y, yzw.z) }
public func simd_make_long4(_ xy: SIMD2<Int>, _ zw: SIMD2<Int>) -> SIMD4<Int> { SIMD4<Int>(lowHalf: xy, highHalf: zw) }
public func simd_make_long4(_ xyz: SIMD3<Int>, _ w: Int) -> SIMD4<Int> { SIMD4<Int>(xyz, w) }
public func simd_make_long4(_ other: Int) -> SIMD4<Int> { _simd_first(other) }
public func simd_make_long4(_ other: SIMD2<Int>) -> SIMD4<Int> { _simd_resized(other) }
public func simd_make_long4(_ other: SIMD3<Int>) -> SIMD4<Int> { _simd_resized(other) }
public func simd_make_long4(_ other: SIMD4<Int>) -> SIMD4<Int> { other }
public func simd_make_long4(_ other: SIMD8<Int>) -> SIMD4<Int> { _simd_resized(other) }
public func simd_make_long8(_ lo: SIMD4<Int>, _ hi: SIMD4<Int>) -> SIMD8<Int> { SIMD8<Int>(lowHalf: lo, highHalf: hi) }
public func simd_make_long8(_ other: Int) -> SIMD8<Int> { _simd_first(other) }
public func simd_make_long8(_ other: SIMD2<Int>) -> SIMD8<Int> { _simd_resized(other) }
public func simd_make_long8(_ other: SIMD3<Int>) -> SIMD8<Int> { _simd_resized(other) }
public func simd_make_long8(_ other: SIMD4<Int>) -> SIMD8<Int> { _simd_resized(other) }
public func simd_make_long8(_ other: SIMD8<Int>) -> SIMD8<Int> { other }

// ulong
public func simd_make_ulong2(_ x: UInt, _ y: UInt) -> SIMD2<UInt> { SIMD2<UInt>(x, y) }
public func simd_make_ulong2(_ other: UInt) -> SIMD2<UInt> { _simd_first(other) }
public func simd_make_ulong2(_ other: SIMD2<UInt>) -> SIMD2<UInt> { other }
public func simd_make_ulong2(_ other: SIMD3<UInt>) -> SIMD2<UInt> { _simd_resized(other) }
public func simd_make_ulong2(_ other: SIMD4<UInt>) -> SIMD2<UInt> { _simd_resized(other) }
public func simd_make_ulong2(_ other: SIMD8<UInt>) -> SIMD2<UInt> { _simd_resized(other) }
public func simd_make_ulong3(_ x: UInt, _ y: UInt, _ z: UInt) -> SIMD3<UInt> { SIMD3<UInt>(x, y, z) }
public func simd_make_ulong3(_ x: UInt, _ yz: SIMD2<UInt>) -> SIMD3<UInt> { SIMD3<UInt>(x, yz.x, yz.y) }
public func simd_make_ulong3(_ xy: SIMD2<UInt>, _ z: UInt) -> SIMD3<UInt> { SIMD3<UInt>(xy.x, xy.y, z) }
public func simd_make_ulong3(_ other: UInt) -> SIMD3<UInt> { _simd_first(other) }
public func simd_make_ulong3(_ other: SIMD2<UInt>) -> SIMD3<UInt> { _simd_resized(other) }
public func simd_make_ulong3(_ other: SIMD3<UInt>) -> SIMD3<UInt> { other }
public func simd_make_ulong3(_ other: SIMD4<UInt>) -> SIMD3<UInt> { _simd_resized(other) }
public func simd_make_ulong3(_ other: SIMD8<UInt>) -> SIMD3<UInt> { _simd_resized(other) }
public func simd_make_ulong4(_ x: UInt, _ y: UInt, _ z: UInt, _ w: UInt) -> SIMD4<UInt> { SIMD4<UInt>(x, y, z, w) }
public func simd_make_ulong4(_ x: UInt, _ y: UInt, _ zw: SIMD2<UInt>) -> SIMD4<UInt> { SIMD4<UInt>(x, y, zw.x, zw.y) }
public func simd_make_ulong4(_ x: UInt, _ yz: SIMD2<UInt>, _ w: UInt) -> SIMD4<UInt> { SIMD4<UInt>(x, yz.x, yz.y, w) }
public func simd_make_ulong4(_ xy: SIMD2<UInt>, _ z: UInt, _ w: UInt) -> SIMD4<UInt> { SIMD4<UInt>(xy.x, xy.y, z, w) }
public func simd_make_ulong4(_ x: UInt, _ yzw: SIMD3<UInt>) -> SIMD4<UInt> { SIMD4<UInt>(x, yzw.x, yzw.y, yzw.z) }
public func simd_make_ulong4(_ xy: SIMD2<UInt>, _ zw: SIMD2<UInt>) -> SIMD4<UInt> { SIMD4<UInt>(lowHalf: xy, highHalf: zw) }
public func simd_make_ulong4(_ xyz: SIMD3<UInt>, _ w: UInt) -> SIMD4<UInt> { SIMD4<UInt>(xyz, w) }
public func simd_make_ulong4(_ other: UInt) -> SIMD4<UInt> { _simd_first(other) }
public func simd_make_ulong4(_ other: SIMD2<UInt>) -> SIMD4<UInt> { _simd_resized(other) }
public func simd_make_ulong4(_ other: SIMD3<UInt>) -> SIMD4<UInt> { _simd_resized(other) }
public func simd_make_ulong4(_ other: SIMD4<UInt>) -> SIMD4<UInt> { other }
public func simd_make_ulong4(_ other: SIMD8<UInt>) -> SIMD4<UInt> { _simd_resized(other) }
public func simd_make_ulong8(_ lo: SIMD4<UInt>, _ hi: SIMD4<UInt>) -> SIMD8<UInt> { SIMD8<UInt>(lowHalf: lo, highHalf: hi) }
public func simd_make_ulong8(_ other: UInt) -> SIMD8<UInt> { _simd_first(other) }
public func simd_make_ulong8(_ other: SIMD2<UInt>) -> SIMD8<UInt> { _simd_resized(other) }
public func simd_make_ulong8(_ other: SIMD3<UInt>) -> SIMD8<UInt> { _simd_resized(other) }
public func simd_make_ulong8(_ other: SIMD4<UInt>) -> SIMD8<UInt> { _simd_resized(other) }
public func simd_make_ulong8(_ other: SIMD8<UInt>) -> SIMD8<UInt> { other }

// double
public func simd_make_double2(_ x: Double, _ y: Double) -> SIMD2<Double> { SIMD2<Double>(x, y) }
public func simd_make_double2(_ other: Double) -> SIMD2<Double> { _simd_first(other) }
public func simd_make_double2(_ other: SIMD2<Double>) -> SIMD2<Double> { other }
public func simd_make_double2(_ other: SIMD3<Double>) -> SIMD2<Double> { _simd_resized(other) }
public func simd_make_double2(_ other: SIMD4<Double>) -> SIMD2<Double> { _simd_resized(other) }
public func simd_make_double2(_ other: SIMD8<Double>) -> SIMD2<Double> { _simd_resized(other) }
public func simd_make_double3(_ x: Double, _ y: Double, _ z: Double) -> SIMD3<Double> { SIMD3<Double>(x, y, z) }
public func simd_make_double3(_ x: Double, _ yz: SIMD2<Double>) -> SIMD3<Double> { SIMD3<Double>(x, yz.x, yz.y) }
public func simd_make_double3(_ xy: SIMD2<Double>, _ z: Double) -> SIMD3<Double> { SIMD3<Double>(xy.x, xy.y, z) }
public func simd_make_double3(_ other: Double) -> SIMD3<Double> { _simd_first(other) }
public func simd_make_double3(_ other: SIMD2<Double>) -> SIMD3<Double> { _simd_resized(other) }
public func simd_make_double3(_ other: SIMD3<Double>) -> SIMD3<Double> { other }
public func simd_make_double3(_ other: SIMD4<Double>) -> SIMD3<Double> { _simd_resized(other) }
public func simd_make_double3(_ other: SIMD8<Double>) -> SIMD3<Double> { _simd_resized(other) }
public func simd_make_double4(_ x: Double, _ y: Double, _ z: Double, _ w: Double) -> SIMD4<Double> { SIMD4<Double>(x, y, z, w) }
public func simd_make_double4(_ x: Double, _ y: Double, _ zw: SIMD2<Double>) -> SIMD4<Double> { SIMD4<Double>(x, y, zw.x, zw.y) }
public func simd_make_double4(_ x: Double, _ yz: SIMD2<Double>, _ w: Double) -> SIMD4<Double> { SIMD4<Double>(x, yz.x, yz.y, w) }
public func simd_make_double4(_ xy: SIMD2<Double>, _ z: Double, _ w: Double) -> SIMD4<Double> { SIMD4<Double>(xy.x, xy.y, z, w) }
public func simd_make_double4(_ x: Double, _ yzw: SIMD3<Double>) -> SIMD4<Double> { SIMD4<Double>(x, yzw.x, yzw.y, yzw.z) }
public func simd_make_double4(_ xy: SIMD2<Double>, _ zw: SIMD2<Double>) -> SIMD4<Double> { SIMD4<Double>(lowHalf: xy, highHalf: zw) }
public func simd_make_double4(_ xyz: SIMD3<Double>, _ w: Double) -> SIMD4<Double> { SIMD4<Double>(xyz, w) }
public func simd_make_double4(_ other: Double) -> SIMD4<Double> { _simd_first(other) }
public func simd_make_double4(_ other: SIMD2<Double>) -> SIMD4<Double> { _simd_resized(other) }
public func simd_make_double4(_ other: SIMD3<Double>) -> SIMD4<Double> { _simd_resized(other) }
public func simd_make_double4(_ other: SIMD4<Double>) -> SIMD4<Double> { other }
public func simd_make_double4(_ other: SIMD8<Double>) -> SIMD4<Double> { _simd_resized(other) }
public func simd_make_double8(_ lo: SIMD4<Double>, _ hi: SIMD4<Double>) -> SIMD8<Double> { SIMD8<Double>(lowHalf: lo, highHalf: hi) }
public func simd_make_double8(_ other: Double) -> SIMD8<Double> { _simd_first(other) }
public func simd_make_double8(_ other: SIMD2<Double>) -> SIMD8<Double> { _simd_resized(other) }
public func simd_make_double8(_ other: SIMD3<Double>) -> SIMD8<Double> { _simd_resized(other) }
public func simd_make_double8(_ other: SIMD4<Double>) -> SIMD8<Double> { _simd_resized(other) }
public func simd_make_double8(_ other: SIMD8<Double>) -> SIMD8<Double> { other }

// MARK: - simd_make _undef

// The given lanes, in a wider vector whose other lanes Apple leaves undefined; zero here. One
// from the scalar and from each narrower vector, as Apple's documentation lists them.

// char
public func simd_make_char2_undef(_ other: Int8) -> SIMD2<Int8> { _simd_first(other) }
public func simd_make_char3_undef(_ other: Int8) -> SIMD3<Int8> { _simd_first(other) }
public func simd_make_char3_undef(_ other: SIMD2<Int8>) -> SIMD3<Int8> { _simd_resized(other) }
public func simd_make_char4_undef(_ other: Int8) -> SIMD4<Int8> { _simd_first(other) }
public func simd_make_char4_undef(_ other: SIMD2<Int8>) -> SIMD4<Int8> { _simd_resized(other) }
public func simd_make_char4_undef(_ other: SIMD3<Int8>) -> SIMD4<Int8> { _simd_resized(other) }
public func simd_make_char8_undef(_ other: Int8) -> SIMD8<Int8> { _simd_first(other) }
public func simd_make_char8_undef(_ other: SIMD2<Int8>) -> SIMD8<Int8> { _simd_resized(other) }
public func simd_make_char8_undef(_ other: SIMD3<Int8>) -> SIMD8<Int8> { _simd_resized(other) }
public func simd_make_char8_undef(_ other: SIMD4<Int8>) -> SIMD8<Int8> { _simd_resized(other) }
public func simd_make_char16_undef(_ other: Int8) -> SIMD16<Int8> { _simd_first(other) }
public func simd_make_char16_undef(_ other: SIMD2<Int8>) -> SIMD16<Int8> { _simd_resized(other) }
public func simd_make_char16_undef(_ other: SIMD3<Int8>) -> SIMD16<Int8> { _simd_resized(other) }
public func simd_make_char16_undef(_ other: SIMD4<Int8>) -> SIMD16<Int8> { _simd_resized(other) }
public func simd_make_char16_undef(_ other: SIMD8<Int8>) -> SIMD16<Int8> { _simd_resized(other) }
public func simd_make_char32_undef(_ other: Int8) -> SIMD32<Int8> { _simd_first(other) }
public func simd_make_char32_undef(_ other: SIMD2<Int8>) -> SIMD32<Int8> { _simd_resized(other) }
public func simd_make_char32_undef(_ other: SIMD3<Int8>) -> SIMD32<Int8> { _simd_resized(other) }
public func simd_make_char32_undef(_ other: SIMD4<Int8>) -> SIMD32<Int8> { _simd_resized(other) }
public func simd_make_char32_undef(_ other: SIMD8<Int8>) -> SIMD32<Int8> { _simd_resized(other) }
public func simd_make_char32_undef(_ other: SIMD16<Int8>) -> SIMD32<Int8> { _simd_resized(other) }
public func simd_make_char64_undef(_ other: Int8) -> SIMD64<Int8> { _simd_first(other) }
public func simd_make_char64_undef(_ other: SIMD2<Int8>) -> SIMD64<Int8> { _simd_resized(other) }
public func simd_make_char64_undef(_ other: SIMD3<Int8>) -> SIMD64<Int8> { _simd_resized(other) }
public func simd_make_char64_undef(_ other: SIMD4<Int8>) -> SIMD64<Int8> { _simd_resized(other) }
public func simd_make_char64_undef(_ other: SIMD8<Int8>) -> SIMD64<Int8> { _simd_resized(other) }
public func simd_make_char64_undef(_ other: SIMD16<Int8>) -> SIMD64<Int8> { _simd_resized(other) }
public func simd_make_char64_undef(_ other: SIMD32<Int8>) -> SIMD64<Int8> { _simd_resized(other) }

// uchar
public func simd_make_uchar2_undef(_ other: UInt8) -> SIMD2<UInt8> { _simd_first(other) }
public func simd_make_uchar3_undef(_ other: UInt8) -> SIMD3<UInt8> { _simd_first(other) }
public func simd_make_uchar3_undef(_ other: SIMD2<UInt8>) -> SIMD3<UInt8> { _simd_resized(other) }
public func simd_make_uchar4_undef(_ other: UInt8) -> SIMD4<UInt8> { _simd_first(other) }
public func simd_make_uchar4_undef(_ other: SIMD2<UInt8>) -> SIMD4<UInt8> { _simd_resized(other) }
public func simd_make_uchar4_undef(_ other: SIMD3<UInt8>) -> SIMD4<UInt8> { _simd_resized(other) }
public func simd_make_uchar8_undef(_ other: UInt8) -> SIMD8<UInt8> { _simd_first(other) }
public func simd_make_uchar8_undef(_ other: SIMD2<UInt8>) -> SIMD8<UInt8> { _simd_resized(other) }
public func simd_make_uchar8_undef(_ other: SIMD3<UInt8>) -> SIMD8<UInt8> { _simd_resized(other) }
public func simd_make_uchar8_undef(_ other: SIMD4<UInt8>) -> SIMD8<UInt8> { _simd_resized(other) }
public func simd_make_uchar16_undef(_ other: UInt8) -> SIMD16<UInt8> { _simd_first(other) }
public func simd_make_uchar16_undef(_ other: SIMD2<UInt8>) -> SIMD16<UInt8> { _simd_resized(other) }
public func simd_make_uchar16_undef(_ other: SIMD3<UInt8>) -> SIMD16<UInt8> { _simd_resized(other) }
public func simd_make_uchar16_undef(_ other: SIMD4<UInt8>) -> SIMD16<UInt8> { _simd_resized(other) }
public func simd_make_uchar16_undef(_ other: SIMD8<UInt8>) -> SIMD16<UInt8> { _simd_resized(other) }
public func simd_make_uchar32_undef(_ other: UInt8) -> SIMD32<UInt8> { _simd_first(other) }
public func simd_make_uchar32_undef(_ other: SIMD2<UInt8>) -> SIMD32<UInt8> { _simd_resized(other) }
public func simd_make_uchar32_undef(_ other: SIMD3<UInt8>) -> SIMD32<UInt8> { _simd_resized(other) }
public func simd_make_uchar32_undef(_ other: SIMD4<UInt8>) -> SIMD32<UInt8> { _simd_resized(other) }
public func simd_make_uchar32_undef(_ other: SIMD8<UInt8>) -> SIMD32<UInt8> { _simd_resized(other) }
public func simd_make_uchar32_undef(_ other: SIMD16<UInt8>) -> SIMD32<UInt8> { _simd_resized(other) }
public func simd_make_uchar64_undef(_ other: UInt8) -> SIMD64<UInt8> { _simd_first(other) }
public func simd_make_uchar64_undef(_ other: SIMD2<UInt8>) -> SIMD64<UInt8> { _simd_resized(other) }
public func simd_make_uchar64_undef(_ other: SIMD3<UInt8>) -> SIMD64<UInt8> { _simd_resized(other) }
public func simd_make_uchar64_undef(_ other: SIMD4<UInt8>) -> SIMD64<UInt8> { _simd_resized(other) }
public func simd_make_uchar64_undef(_ other: SIMD8<UInt8>) -> SIMD64<UInt8> { _simd_resized(other) }
public func simd_make_uchar64_undef(_ other: SIMD16<UInt8>) -> SIMD64<UInt8> { _simd_resized(other) }
public func simd_make_uchar64_undef(_ other: SIMD32<UInt8>) -> SIMD64<UInt8> { _simd_resized(other) }

// short
public func simd_make_short2_undef(_ other: Int16) -> SIMD2<Int16> { _simd_first(other) }
public func simd_make_short3_undef(_ other: Int16) -> SIMD3<Int16> { _simd_first(other) }
public func simd_make_short3_undef(_ other: SIMD2<Int16>) -> SIMD3<Int16> { _simd_resized(other) }
public func simd_make_short4_undef(_ other: Int16) -> SIMD4<Int16> { _simd_first(other) }
public func simd_make_short4_undef(_ other: SIMD2<Int16>) -> SIMD4<Int16> { _simd_resized(other) }
public func simd_make_short4_undef(_ other: SIMD3<Int16>) -> SIMD4<Int16> { _simd_resized(other) }
public func simd_make_short8_undef(_ other: Int16) -> SIMD8<Int16> { _simd_first(other) }
public func simd_make_short8_undef(_ other: SIMD2<Int16>) -> SIMD8<Int16> { _simd_resized(other) }
public func simd_make_short8_undef(_ other: SIMD3<Int16>) -> SIMD8<Int16> { _simd_resized(other) }
public func simd_make_short8_undef(_ other: SIMD4<Int16>) -> SIMD8<Int16> { _simd_resized(other) }
public func simd_make_short16_undef(_ other: Int16) -> SIMD16<Int16> { _simd_first(other) }
public func simd_make_short16_undef(_ other: SIMD2<Int16>) -> SIMD16<Int16> { _simd_resized(other) }
public func simd_make_short16_undef(_ other: SIMD3<Int16>) -> SIMD16<Int16> { _simd_resized(other) }
public func simd_make_short16_undef(_ other: SIMD4<Int16>) -> SIMD16<Int16> { _simd_resized(other) }
public func simd_make_short16_undef(_ other: SIMD8<Int16>) -> SIMD16<Int16> { _simd_resized(other) }
public func simd_make_short32_undef(_ other: Int16) -> SIMD32<Int16> { _simd_first(other) }
public func simd_make_short32_undef(_ other: SIMD2<Int16>) -> SIMD32<Int16> { _simd_resized(other) }
public func simd_make_short32_undef(_ other: SIMD3<Int16>) -> SIMD32<Int16> { _simd_resized(other) }
public func simd_make_short32_undef(_ other: SIMD4<Int16>) -> SIMD32<Int16> { _simd_resized(other) }
public func simd_make_short32_undef(_ other: SIMD8<Int16>) -> SIMD32<Int16> { _simd_resized(other) }
public func simd_make_short32_undef(_ other: SIMD16<Int16>) -> SIMD32<Int16> { _simd_resized(other) }

// ushort
public func simd_make_ushort2_undef(_ other: UInt16) -> SIMD2<UInt16> { _simd_first(other) }
public func simd_make_ushort3_undef(_ other: UInt16) -> SIMD3<UInt16> { _simd_first(other) }
public func simd_make_ushort3_undef(_ other: SIMD2<UInt16>) -> SIMD3<UInt16> { _simd_resized(other) }
public func simd_make_ushort4_undef(_ other: UInt16) -> SIMD4<UInt16> { _simd_first(other) }
public func simd_make_ushort4_undef(_ other: SIMD2<UInt16>) -> SIMD4<UInt16> { _simd_resized(other) }
public func simd_make_ushort4_undef(_ other: SIMD3<UInt16>) -> SIMD4<UInt16> { _simd_resized(other) }
public func simd_make_ushort8_undef(_ other: UInt16) -> SIMD8<UInt16> { _simd_first(other) }
public func simd_make_ushort8_undef(_ other: SIMD2<UInt16>) -> SIMD8<UInt16> { _simd_resized(other) }
public func simd_make_ushort8_undef(_ other: SIMD3<UInt16>) -> SIMD8<UInt16> { _simd_resized(other) }
public func simd_make_ushort8_undef(_ other: SIMD4<UInt16>) -> SIMD8<UInt16> { _simd_resized(other) }
public func simd_make_ushort16_undef(_ other: UInt16) -> SIMD16<UInt16> { _simd_first(other) }
public func simd_make_ushort16_undef(_ other: SIMD2<UInt16>) -> SIMD16<UInt16> { _simd_resized(other) }
public func simd_make_ushort16_undef(_ other: SIMD3<UInt16>) -> SIMD16<UInt16> { _simd_resized(other) }
public func simd_make_ushort16_undef(_ other: SIMD4<UInt16>) -> SIMD16<UInt16> { _simd_resized(other) }
public func simd_make_ushort16_undef(_ other: SIMD8<UInt16>) -> SIMD16<UInt16> { _simd_resized(other) }
public func simd_make_ushort32_undef(_ other: UInt16) -> SIMD32<UInt16> { _simd_first(other) }
public func simd_make_ushort32_undef(_ other: SIMD2<UInt16>) -> SIMD32<UInt16> { _simd_resized(other) }
public func simd_make_ushort32_undef(_ other: SIMD3<UInt16>) -> SIMD32<UInt16> { _simd_resized(other) }
public func simd_make_ushort32_undef(_ other: SIMD4<UInt16>) -> SIMD32<UInt16> { _simd_resized(other) }
public func simd_make_ushort32_undef(_ other: SIMD8<UInt16>) -> SIMD32<UInt16> { _simd_resized(other) }
public func simd_make_ushort32_undef(_ other: SIMD16<UInt16>) -> SIMD32<UInt16> { _simd_resized(other) }

// int
public func simd_make_int2_undef(_ other: Int32) -> SIMD2<Int32> { _simd_first(other) }
public func simd_make_int3_undef(_ other: Int32) -> SIMD3<Int32> { _simd_first(other) }
public func simd_make_int3_undef(_ other: SIMD2<Int32>) -> SIMD3<Int32> { _simd_resized(other) }
public func simd_make_int4_undef(_ other: Int32) -> SIMD4<Int32> { _simd_first(other) }
public func simd_make_int4_undef(_ other: SIMD2<Int32>) -> SIMD4<Int32> { _simd_resized(other) }
public func simd_make_int4_undef(_ other: SIMD3<Int32>) -> SIMD4<Int32> { _simd_resized(other) }
public func simd_make_int8_undef(_ other: Int32) -> SIMD8<Int32> { _simd_first(other) }
public func simd_make_int8_undef(_ other: SIMD2<Int32>) -> SIMD8<Int32> { _simd_resized(other) }
public func simd_make_int8_undef(_ other: SIMD3<Int32>) -> SIMD8<Int32> { _simd_resized(other) }
public func simd_make_int8_undef(_ other: SIMD4<Int32>) -> SIMD8<Int32> { _simd_resized(other) }
public func simd_make_int16_undef(_ other: Int32) -> SIMD16<Int32> { _simd_first(other) }
public func simd_make_int16_undef(_ other: SIMD2<Int32>) -> SIMD16<Int32> { _simd_resized(other) }
public func simd_make_int16_undef(_ other: SIMD3<Int32>) -> SIMD16<Int32> { _simd_resized(other) }
public func simd_make_int16_undef(_ other: SIMD4<Int32>) -> SIMD16<Int32> { _simd_resized(other) }
public func simd_make_int16_undef(_ other: SIMD8<Int32>) -> SIMD16<Int32> { _simd_resized(other) }

// uint
public func simd_make_uint2_undef(_ other: UInt32) -> SIMD2<UInt32> { _simd_first(other) }
public func simd_make_uint3_undef(_ other: UInt32) -> SIMD3<UInt32> { _simd_first(other) }
public func simd_make_uint3_undef(_ other: SIMD2<UInt32>) -> SIMD3<UInt32> { _simd_resized(other) }
public func simd_make_uint4_undef(_ other: UInt32) -> SIMD4<UInt32> { _simd_first(other) }
public func simd_make_uint4_undef(_ other: SIMD2<UInt32>) -> SIMD4<UInt32> { _simd_resized(other) }
public func simd_make_uint4_undef(_ other: SIMD3<UInt32>) -> SIMD4<UInt32> { _simd_resized(other) }
public func simd_make_uint8_undef(_ other: UInt32) -> SIMD8<UInt32> { _simd_first(other) }
public func simd_make_uint8_undef(_ other: SIMD2<UInt32>) -> SIMD8<UInt32> { _simd_resized(other) }
public func simd_make_uint8_undef(_ other: SIMD3<UInt32>) -> SIMD8<UInt32> { _simd_resized(other) }
public func simd_make_uint8_undef(_ other: SIMD4<UInt32>) -> SIMD8<UInt32> { _simd_resized(other) }
public func simd_make_uint16_undef(_ other: UInt32) -> SIMD16<UInt32> { _simd_first(other) }
public func simd_make_uint16_undef(_ other: SIMD2<UInt32>) -> SIMD16<UInt32> { _simd_resized(other) }
public func simd_make_uint16_undef(_ other: SIMD3<UInt32>) -> SIMD16<UInt32> { _simd_resized(other) }
public func simd_make_uint16_undef(_ other: SIMD4<UInt32>) -> SIMD16<UInt32> { _simd_resized(other) }
public func simd_make_uint16_undef(_ other: SIMD8<UInt32>) -> SIMD16<UInt32> { _simd_resized(other) }

// float
public func simd_make_float2_undef(_ other: Float) -> SIMD2<Float> { _simd_first(other) }
public func simd_make_float3_undef(_ other: Float) -> SIMD3<Float> { _simd_first(other) }
public func simd_make_float3_undef(_ other: SIMD2<Float>) -> SIMD3<Float> { _simd_resized(other) }
public func simd_make_float4_undef(_ other: Float) -> SIMD4<Float> { _simd_first(other) }
public func simd_make_float4_undef(_ other: SIMD2<Float>) -> SIMD4<Float> { _simd_resized(other) }
public func simd_make_float4_undef(_ other: SIMD3<Float>) -> SIMD4<Float> { _simd_resized(other) }
public func simd_make_float8_undef(_ other: Float) -> SIMD8<Float> { _simd_first(other) }
public func simd_make_float8_undef(_ other: SIMD2<Float>) -> SIMD8<Float> { _simd_resized(other) }
public func simd_make_float8_undef(_ other: SIMD3<Float>) -> SIMD8<Float> { _simd_resized(other) }
public func simd_make_float8_undef(_ other: SIMD4<Float>) -> SIMD8<Float> { _simd_resized(other) }
public func simd_make_float16_undef(_ other: Float) -> SIMD16<Float> { _simd_first(other) }
public func simd_make_float16_undef(_ other: SIMD2<Float>) -> SIMD16<Float> { _simd_resized(other) }
public func simd_make_float16_undef(_ other: SIMD3<Float>) -> SIMD16<Float> { _simd_resized(other) }
public func simd_make_float16_undef(_ other: SIMD4<Float>) -> SIMD16<Float> { _simd_resized(other) }
public func simd_make_float16_undef(_ other: SIMD8<Float>) -> SIMD16<Float> { _simd_resized(other) }

// long
public func simd_make_long2_undef(_ other: Int) -> SIMD2<Int> { _simd_first(other) }
public func simd_make_long3_undef(_ other: Int) -> SIMD3<Int> { _simd_first(other) }
public func simd_make_long3_undef(_ other: SIMD2<Int>) -> SIMD3<Int> { _simd_resized(other) }
public func simd_make_long4_undef(_ other: Int) -> SIMD4<Int> { _simd_first(other) }
public func simd_make_long4_undef(_ other: SIMD2<Int>) -> SIMD4<Int> { _simd_resized(other) }
public func simd_make_long4_undef(_ other: SIMD3<Int>) -> SIMD4<Int> { _simd_resized(other) }
public func simd_make_long8_undef(_ other: Int) -> SIMD8<Int> { _simd_first(other) }
public func simd_make_long8_undef(_ other: SIMD2<Int>) -> SIMD8<Int> { _simd_resized(other) }
public func simd_make_long8_undef(_ other: SIMD3<Int>) -> SIMD8<Int> { _simd_resized(other) }
public func simd_make_long8_undef(_ other: SIMD4<Int>) -> SIMD8<Int> { _simd_resized(other) }

// ulong
public func simd_make_ulong2_undef(_ other: UInt) -> SIMD2<UInt> { _simd_first(other) }
public func simd_make_ulong3_undef(_ other: UInt) -> SIMD3<UInt> { _simd_first(other) }
public func simd_make_ulong3_undef(_ other: SIMD2<UInt>) -> SIMD3<UInt> { _simd_resized(other) }
public func simd_make_ulong4_undef(_ other: UInt) -> SIMD4<UInt> { _simd_first(other) }
public func simd_make_ulong4_undef(_ other: SIMD2<UInt>) -> SIMD4<UInt> { _simd_resized(other) }
public func simd_make_ulong4_undef(_ other: SIMD3<UInt>) -> SIMD4<UInt> { _simd_resized(other) }
public func simd_make_ulong8_undef(_ other: UInt) -> SIMD8<UInt> { _simd_first(other) }
public func simd_make_ulong8_undef(_ other: SIMD2<UInt>) -> SIMD8<UInt> { _simd_resized(other) }
public func simd_make_ulong8_undef(_ other: SIMD3<UInt>) -> SIMD8<UInt> { _simd_resized(other) }
public func simd_make_ulong8_undef(_ other: SIMD4<UInt>) -> SIMD8<UInt> { _simd_resized(other) }

// double
public func simd_make_double2_undef(_ other: Double) -> SIMD2<Double> { _simd_first(other) }
public func simd_make_double3_undef(_ other: Double) -> SIMD3<Double> { _simd_first(other) }
public func simd_make_double3_undef(_ other: SIMD2<Double>) -> SIMD3<Double> { _simd_resized(other) }
public func simd_make_double4_undef(_ other: Double) -> SIMD4<Double> { _simd_first(other) }
public func simd_make_double4_undef(_ other: SIMD2<Double>) -> SIMD4<Double> { _simd_resized(other) }
public func simd_make_double4_undef(_ other: SIMD3<Double>) -> SIMD4<Double> { _simd_resized(other) }
public func simd_make_double8_undef(_ other: Double) -> SIMD8<Double> { _simd_first(other) }
public func simd_make_double8_undef(_ other: SIMD2<Double>) -> SIMD8<Double> { _simd_resized(other) }
public func simd_make_double8_undef(_ other: SIMD3<Double>) -> SIMD8<Double> { _simd_resized(other) }
public func simd_make_double8_undef(_ other: SIMD4<Double>) -> SIMD8<Double> { _simd_resized(other) }

// MARK: - simd_select and simd_bitselect

// Lane by lane by the top bit of the mask, whose lanes are the signed integers of the type's width.
public func simd_select(_ x: SIMD2<Int8>, _ y: SIMD2<Int8>, _ mask: SIMD2<Int8>) -> SIMD2<Int8> { _simd_selected(x, y, mask) }
public func simd_select(_ x: SIMD3<Int8>, _ y: SIMD3<Int8>, _ mask: SIMD3<Int8>) -> SIMD3<Int8> { _simd_selected(x, y, mask) }
public func simd_select(_ x: SIMD4<Int8>, _ y: SIMD4<Int8>, _ mask: SIMD4<Int8>) -> SIMD4<Int8> { _simd_selected(x, y, mask) }
public func simd_select(_ x: SIMD8<Int8>, _ y: SIMD8<Int8>, _ mask: SIMD8<Int8>) -> SIMD8<Int8> { _simd_selected(x, y, mask) }
public func simd_select(_ x: SIMD16<Int8>, _ y: SIMD16<Int8>, _ mask: SIMD16<Int8>) -> SIMD16<Int8> { _simd_selected(x, y, mask) }
public func simd_select(_ x: SIMD32<Int8>, _ y: SIMD32<Int8>, _ mask: SIMD32<Int8>) -> SIMD32<Int8> { _simd_selected(x, y, mask) }
public func simd_select(_ x: SIMD64<Int8>, _ y: SIMD64<Int8>, _ mask: SIMD64<Int8>) -> SIMD64<Int8> { _simd_selected(x, y, mask) }
public func simd_select(_ x: SIMD2<UInt8>, _ y: SIMD2<UInt8>, _ mask: SIMD2<Int8>) -> SIMD2<UInt8> { _simd_selected(x, y, mask) }
public func simd_select(_ x: SIMD3<UInt8>, _ y: SIMD3<UInt8>, _ mask: SIMD3<Int8>) -> SIMD3<UInt8> { _simd_selected(x, y, mask) }
public func simd_select(_ x: SIMD4<UInt8>, _ y: SIMD4<UInt8>, _ mask: SIMD4<Int8>) -> SIMD4<UInt8> { _simd_selected(x, y, mask) }
public func simd_select(_ x: SIMD8<UInt8>, _ y: SIMD8<UInt8>, _ mask: SIMD8<Int8>) -> SIMD8<UInt8> { _simd_selected(x, y, mask) }
public func simd_select(_ x: SIMD16<UInt8>, _ y: SIMD16<UInt8>, _ mask: SIMD16<Int8>) -> SIMD16<UInt8> { _simd_selected(x, y, mask) }
public func simd_select(_ x: SIMD32<UInt8>, _ y: SIMD32<UInt8>, _ mask: SIMD32<Int8>) -> SIMD32<UInt8> { _simd_selected(x, y, mask) }
public func simd_select(_ x: SIMD64<UInt8>, _ y: SIMD64<UInt8>, _ mask: SIMD64<Int8>) -> SIMD64<UInt8> { _simd_selected(x, y, mask) }
public func simd_select(_ x: SIMD2<Int16>, _ y: SIMD2<Int16>, _ mask: SIMD2<Int16>) -> SIMD2<Int16> { _simd_selected(x, y, mask) }
public func simd_select(_ x: SIMD3<Int16>, _ y: SIMD3<Int16>, _ mask: SIMD3<Int16>) -> SIMD3<Int16> { _simd_selected(x, y, mask) }
public func simd_select(_ x: SIMD4<Int16>, _ y: SIMD4<Int16>, _ mask: SIMD4<Int16>) -> SIMD4<Int16> { _simd_selected(x, y, mask) }
public func simd_select(_ x: SIMD8<Int16>, _ y: SIMD8<Int16>, _ mask: SIMD8<Int16>) -> SIMD8<Int16> { _simd_selected(x, y, mask) }
public func simd_select(_ x: SIMD16<Int16>, _ y: SIMD16<Int16>, _ mask: SIMD16<Int16>) -> SIMD16<Int16> { _simd_selected(x, y, mask) }
public func simd_select(_ x: SIMD32<Int16>, _ y: SIMD32<Int16>, _ mask: SIMD32<Int16>) -> SIMD32<Int16> { _simd_selected(x, y, mask) }
public func simd_select(_ x: SIMD2<UInt16>, _ y: SIMD2<UInt16>, _ mask: SIMD2<Int16>) -> SIMD2<UInt16> { _simd_selected(x, y, mask) }
public func simd_select(_ x: SIMD3<UInt16>, _ y: SIMD3<UInt16>, _ mask: SIMD3<Int16>) -> SIMD3<UInt16> { _simd_selected(x, y, mask) }
public func simd_select(_ x: SIMD4<UInt16>, _ y: SIMD4<UInt16>, _ mask: SIMD4<Int16>) -> SIMD4<UInt16> { _simd_selected(x, y, mask) }
public func simd_select(_ x: SIMD8<UInt16>, _ y: SIMD8<UInt16>, _ mask: SIMD8<Int16>) -> SIMD8<UInt16> { _simd_selected(x, y, mask) }
public func simd_select(_ x: SIMD16<UInt16>, _ y: SIMD16<UInt16>, _ mask: SIMD16<Int16>) -> SIMD16<UInt16> { _simd_selected(x, y, mask) }
public func simd_select(_ x: SIMD32<UInt16>, _ y: SIMD32<UInt16>, _ mask: SIMD32<Int16>) -> SIMD32<UInt16> { _simd_selected(x, y, mask) }
public func simd_select(_ x: SIMD2<Int32>, _ y: SIMD2<Int32>, _ mask: SIMD2<Int32>) -> SIMD2<Int32> { _simd_selected(x, y, mask) }
public func simd_select(_ x: SIMD3<Int32>, _ y: SIMD3<Int32>, _ mask: SIMD3<Int32>) -> SIMD3<Int32> { _simd_selected(x, y, mask) }
public func simd_select(_ x: SIMD4<Int32>, _ y: SIMD4<Int32>, _ mask: SIMD4<Int32>) -> SIMD4<Int32> { _simd_selected(x, y, mask) }
public func simd_select(_ x: SIMD8<Int32>, _ y: SIMD8<Int32>, _ mask: SIMD8<Int32>) -> SIMD8<Int32> { _simd_selected(x, y, mask) }
public func simd_select(_ x: SIMD16<Int32>, _ y: SIMD16<Int32>, _ mask: SIMD16<Int32>) -> SIMD16<Int32> { _simd_selected(x, y, mask) }
public func simd_select(_ x: SIMD2<UInt32>, _ y: SIMD2<UInt32>, _ mask: SIMD2<Int32>) -> SIMD2<UInt32> { _simd_selected(x, y, mask) }
public func simd_select(_ x: SIMD3<UInt32>, _ y: SIMD3<UInt32>, _ mask: SIMD3<Int32>) -> SIMD3<UInt32> { _simd_selected(x, y, mask) }
public func simd_select(_ x: SIMD4<UInt32>, _ y: SIMD4<UInt32>, _ mask: SIMD4<Int32>) -> SIMD4<UInt32> { _simd_selected(x, y, mask) }
public func simd_select(_ x: SIMD8<UInt32>, _ y: SIMD8<UInt32>, _ mask: SIMD8<Int32>) -> SIMD8<UInt32> { _simd_selected(x, y, mask) }
public func simd_select(_ x: SIMD16<UInt32>, _ y: SIMD16<UInt32>, _ mask: SIMD16<Int32>) -> SIMD16<UInt32> { _simd_selected(x, y, mask) }
public func simd_select(_ x: SIMD2<Float>, _ y: SIMD2<Float>, _ mask: SIMD2<Int32>) -> SIMD2<Float> { _simd_selected(x, y, mask) }
public func simd_select(_ x: SIMD3<Float>, _ y: SIMD3<Float>, _ mask: SIMD3<Int32>) -> SIMD3<Float> { _simd_selected(x, y, mask) }
public func simd_select(_ x: SIMD4<Float>, _ y: SIMD4<Float>, _ mask: SIMD4<Int32>) -> SIMD4<Float> { _simd_selected(x, y, mask) }
public func simd_select(_ x: SIMD8<Float>, _ y: SIMD8<Float>, _ mask: SIMD8<Int32>) -> SIMD8<Float> { _simd_selected(x, y, mask) }
public func simd_select(_ x: SIMD16<Float>, _ y: SIMD16<Float>, _ mask: SIMD16<Int32>) -> SIMD16<Float> { _simd_selected(x, y, mask) }
public func simd_select(_ x: SIMD2<Int>, _ y: SIMD2<Int>, _ mask: SIMD2<Int>) -> SIMD2<Int> { _simd_selected(x, y, mask) }
public func simd_select(_ x: SIMD3<Int>, _ y: SIMD3<Int>, _ mask: SIMD3<Int>) -> SIMD3<Int> { _simd_selected(x, y, mask) }
public func simd_select(_ x: SIMD4<Int>, _ y: SIMD4<Int>, _ mask: SIMD4<Int>) -> SIMD4<Int> { _simd_selected(x, y, mask) }
public func simd_select(_ x: SIMD8<Int>, _ y: SIMD8<Int>, _ mask: SIMD8<Int>) -> SIMD8<Int> { _simd_selected(x, y, mask) }
public func simd_select(_ x: SIMD2<UInt>, _ y: SIMD2<UInt>, _ mask: SIMD2<Int>) -> SIMD2<UInt> { _simd_selected(x, y, mask) }
public func simd_select(_ x: SIMD3<UInt>, _ y: SIMD3<UInt>, _ mask: SIMD3<Int>) -> SIMD3<UInt> { _simd_selected(x, y, mask) }
public func simd_select(_ x: SIMD4<UInt>, _ y: SIMD4<UInt>, _ mask: SIMD4<Int>) -> SIMD4<UInt> { _simd_selected(x, y, mask) }
public func simd_select(_ x: SIMD8<UInt>, _ y: SIMD8<UInt>, _ mask: SIMD8<Int>) -> SIMD8<UInt> { _simd_selected(x, y, mask) }
public func simd_select(_ x: SIMD2<Double>, _ y: SIMD2<Double>, _ mask: SIMD2<Int>) -> SIMD2<Double> { _simd_selected(x, y, mask) }
public func simd_select(_ x: SIMD3<Double>, _ y: SIMD3<Double>, _ mask: SIMD3<Int>) -> SIMD3<Double> { _simd_selected(x, y, mask) }
public func simd_select(_ x: SIMD4<Double>, _ y: SIMD4<Double>, _ mask: SIMD4<Int>) -> SIMD4<Double> { _simd_selected(x, y, mask) }
public func simd_select(_ x: SIMD8<Double>, _ y: SIMD8<Double>, _ mask: SIMD8<Int>) -> SIMD8<Double> { _simd_selected(x, y, mask) }

// Bit by bit (the signed integer forms, whose mask is their own type, are in SIMDMath.swift).
public func simd_bitselect(_ x: SIMD2<UInt8>, _ y: SIMD2<UInt8>, _ mask: SIMD2<Int8>) -> SIMD2<UInt8> { _simd_bitselected(x, y, mask) }
public func simd_bitselect(_ x: SIMD3<UInt8>, _ y: SIMD3<UInt8>, _ mask: SIMD3<Int8>) -> SIMD3<UInt8> { _simd_bitselected(x, y, mask) }
public func simd_bitselect(_ x: SIMD4<UInt8>, _ y: SIMD4<UInt8>, _ mask: SIMD4<Int8>) -> SIMD4<UInt8> { _simd_bitselected(x, y, mask) }
public func simd_bitselect(_ x: SIMD8<UInt8>, _ y: SIMD8<UInt8>, _ mask: SIMD8<Int8>) -> SIMD8<UInt8> { _simd_bitselected(x, y, mask) }
public func simd_bitselect(_ x: SIMD16<UInt8>, _ y: SIMD16<UInt8>, _ mask: SIMD16<Int8>) -> SIMD16<UInt8> { _simd_bitselected(x, y, mask) }
public func simd_bitselect(_ x: SIMD32<UInt8>, _ y: SIMD32<UInt8>, _ mask: SIMD32<Int8>) -> SIMD32<UInt8> { _simd_bitselected(x, y, mask) }
public func simd_bitselect(_ x: SIMD64<UInt8>, _ y: SIMD64<UInt8>, _ mask: SIMD64<Int8>) -> SIMD64<UInt8> { _simd_bitselected(x, y, mask) }
public func simd_bitselect(_ x: SIMD2<UInt16>, _ y: SIMD2<UInt16>, _ mask: SIMD2<Int16>) -> SIMD2<UInt16> { _simd_bitselected(x, y, mask) }
public func simd_bitselect(_ x: SIMD3<UInt16>, _ y: SIMD3<UInt16>, _ mask: SIMD3<Int16>) -> SIMD3<UInt16> { _simd_bitselected(x, y, mask) }
public func simd_bitselect(_ x: SIMD4<UInt16>, _ y: SIMD4<UInt16>, _ mask: SIMD4<Int16>) -> SIMD4<UInt16> { _simd_bitselected(x, y, mask) }
public func simd_bitselect(_ x: SIMD8<UInt16>, _ y: SIMD8<UInt16>, _ mask: SIMD8<Int16>) -> SIMD8<UInt16> { _simd_bitselected(x, y, mask) }
public func simd_bitselect(_ x: SIMD16<UInt16>, _ y: SIMD16<UInt16>, _ mask: SIMD16<Int16>) -> SIMD16<UInt16> { _simd_bitselected(x, y, mask) }
public func simd_bitselect(_ x: SIMD32<UInt16>, _ y: SIMD32<UInt16>, _ mask: SIMD32<Int16>) -> SIMD32<UInt16> { _simd_bitselected(x, y, mask) }
public func simd_bitselect(_ x: SIMD2<UInt32>, _ y: SIMD2<UInt32>, _ mask: SIMD2<Int32>) -> SIMD2<UInt32> { _simd_bitselected(x, y, mask) }
public func simd_bitselect(_ x: SIMD3<UInt32>, _ y: SIMD3<UInt32>, _ mask: SIMD3<Int32>) -> SIMD3<UInt32> { _simd_bitselected(x, y, mask) }
public func simd_bitselect(_ x: SIMD4<UInt32>, _ y: SIMD4<UInt32>, _ mask: SIMD4<Int32>) -> SIMD4<UInt32> { _simd_bitselected(x, y, mask) }
public func simd_bitselect(_ x: SIMD8<UInt32>, _ y: SIMD8<UInt32>, _ mask: SIMD8<Int32>) -> SIMD8<UInt32> { _simd_bitselected(x, y, mask) }
public func simd_bitselect(_ x: SIMD16<UInt32>, _ y: SIMD16<UInt32>, _ mask: SIMD16<Int32>) -> SIMD16<UInt32> { _simd_bitselected(x, y, mask) }
public func simd_bitselect(_ x: SIMD2<Float>, _ y: SIMD2<Float>, _ mask: SIMD2<Int32>) -> SIMD2<Float> { _simd_bitselected(x, y, mask) }
public func simd_bitselect(_ x: SIMD3<Float>, _ y: SIMD3<Float>, _ mask: SIMD3<Int32>) -> SIMD3<Float> { _simd_bitselected(x, y, mask) }
public func simd_bitselect(_ x: SIMD4<Float>, _ y: SIMD4<Float>, _ mask: SIMD4<Int32>) -> SIMD4<Float> { _simd_bitselected(x, y, mask) }
public func simd_bitselect(_ x: SIMD8<Float>, _ y: SIMD8<Float>, _ mask: SIMD8<Int32>) -> SIMD8<Float> { _simd_bitselected(x, y, mask) }
public func simd_bitselect(_ x: SIMD16<Float>, _ y: SIMD16<Float>, _ mask: SIMD16<Int32>) -> SIMD16<Float> { _simd_bitselected(x, y, mask) }
public func simd_bitselect(_ x: SIMD2<UInt>, _ y: SIMD2<UInt>, _ mask: SIMD2<Int>) -> SIMD2<UInt> { _simd_bitselected(x, y, mask) }
public func simd_bitselect(_ x: SIMD3<UInt>, _ y: SIMD3<UInt>, _ mask: SIMD3<Int>) -> SIMD3<UInt> { _simd_bitselected(x, y, mask) }
public func simd_bitselect(_ x: SIMD4<UInt>, _ y: SIMD4<UInt>, _ mask: SIMD4<Int>) -> SIMD4<UInt> { _simd_bitselected(x, y, mask) }
public func simd_bitselect(_ x: SIMD8<UInt>, _ y: SIMD8<UInt>, _ mask: SIMD8<Int>) -> SIMD8<UInt> { _simd_bitselected(x, y, mask) }
public func simd_bitselect(_ x: SIMD2<Double>, _ y: SIMD2<Double>, _ mask: SIMD2<Int>) -> SIMD2<Double> { _simd_bitselected(x, y, mask) }
public func simd_bitselect(_ x: SIMD3<Double>, _ y: SIMD3<Double>, _ mask: SIMD3<Int>) -> SIMD3<Double> { _simd_bitselected(x, y, mask) }
public func simd_bitselect(_ x: SIMD4<Double>, _ y: SIMD4<Double>, _ mask: SIMD4<Int>) -> SIMD4<Double> { _simd_bitselected(x, y, mask) }
public func simd_bitselect(_ x: SIMD8<Double>, _ y: SIMD8<Double>, _ mask: SIMD8<Int>) -> SIMD8<Double> { _simd_bitselected(x, y, mask) }

// MARK: - Conversions

// Each lane converted: integers to narrower integers keep their low bits, and floating-point
// values to integers go toward zero. The `_sat` forms hold integers to the range instead.

// simd_char
public func simd_char<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD2<Source>) -> SIMD2<Int8> { _simd_converted(x) { Int8(truncatingIfNeeded: $0) } }
public func simd_char<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD2<Source>) -> SIMD2<Int8> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_char_sat<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD2<Source>) -> SIMD2<Int8> { _simd_converted(x) { Int8(clamping: $0) } }
public func simd_char_sat<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD2<Source>) -> SIMD2<Int8> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_char<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD3<Source>) -> SIMD3<Int8> { _simd_converted(x) { Int8(truncatingIfNeeded: $0) } }
public func simd_char<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD3<Source>) -> SIMD3<Int8> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_char_sat<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD3<Source>) -> SIMD3<Int8> { _simd_converted(x) { Int8(clamping: $0) } }
public func simd_char_sat<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD3<Source>) -> SIMD3<Int8> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_char<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD4<Source>) -> SIMD4<Int8> { _simd_converted(x) { Int8(truncatingIfNeeded: $0) } }
public func simd_char<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD4<Source>) -> SIMD4<Int8> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_char_sat<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD4<Source>) -> SIMD4<Int8> { _simd_converted(x) { Int8(clamping: $0) } }
public func simd_char_sat<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD4<Source>) -> SIMD4<Int8> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_char<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD8<Source>) -> SIMD8<Int8> { _simd_converted(x) { Int8(truncatingIfNeeded: $0) } }
public func simd_char<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD8<Source>) -> SIMD8<Int8> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_char_sat<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD8<Source>) -> SIMD8<Int8> { _simd_converted(x) { Int8(clamping: $0) } }
public func simd_char_sat<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD8<Source>) -> SIMD8<Int8> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_char<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD16<Source>) -> SIMD16<Int8> { _simd_converted(x) { Int8(truncatingIfNeeded: $0) } }
public func simd_char<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD16<Source>) -> SIMD16<Int8> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_char_sat<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD16<Source>) -> SIMD16<Int8> { _simd_converted(x) { Int8(clamping: $0) } }
public func simd_char_sat<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD16<Source>) -> SIMD16<Int8> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_char<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD32<Source>) -> SIMD32<Int8> { _simd_converted(x) { Int8(truncatingIfNeeded: $0) } }
public func simd_char<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD32<Source>) -> SIMD32<Int8> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_char_sat<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD32<Source>) -> SIMD32<Int8> { _simd_converted(x) { Int8(clamping: $0) } }
public func simd_char_sat<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD32<Source>) -> SIMD32<Int8> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_char<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD64<Source>) -> SIMD64<Int8> { _simd_converted(x) { Int8(truncatingIfNeeded: $0) } }
public func simd_char<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD64<Source>) -> SIMD64<Int8> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_char_sat<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD64<Source>) -> SIMD64<Int8> { _simd_converted(x) { Int8(clamping: $0) } }
public func simd_char_sat<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD64<Source>) -> SIMD64<Int8> { _simd_converted(x) { _simd_saturated($0) } }

// simd_uchar
public func simd_uchar<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD2<Source>) -> SIMD2<UInt8> { _simd_converted(x) { UInt8(truncatingIfNeeded: $0) } }
public func simd_uchar<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD2<Source>) -> SIMD2<UInt8> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_uchar_sat<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD2<Source>) -> SIMD2<UInt8> { _simd_converted(x) { UInt8(clamping: $0) } }
public func simd_uchar_sat<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD2<Source>) -> SIMD2<UInt8> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_uchar<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD3<Source>) -> SIMD3<UInt8> { _simd_converted(x) { UInt8(truncatingIfNeeded: $0) } }
public func simd_uchar<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD3<Source>) -> SIMD3<UInt8> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_uchar_sat<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD3<Source>) -> SIMD3<UInt8> { _simd_converted(x) { UInt8(clamping: $0) } }
public func simd_uchar_sat<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD3<Source>) -> SIMD3<UInt8> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_uchar<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD4<Source>) -> SIMD4<UInt8> { _simd_converted(x) { UInt8(truncatingIfNeeded: $0) } }
public func simd_uchar<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD4<Source>) -> SIMD4<UInt8> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_uchar_sat<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD4<Source>) -> SIMD4<UInt8> { _simd_converted(x) { UInt8(clamping: $0) } }
public func simd_uchar_sat<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD4<Source>) -> SIMD4<UInt8> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_uchar<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD8<Source>) -> SIMD8<UInt8> { _simd_converted(x) { UInt8(truncatingIfNeeded: $0) } }
public func simd_uchar<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD8<Source>) -> SIMD8<UInt8> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_uchar_sat<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD8<Source>) -> SIMD8<UInt8> { _simd_converted(x) { UInt8(clamping: $0) } }
public func simd_uchar_sat<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD8<Source>) -> SIMD8<UInt8> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_uchar<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD16<Source>) -> SIMD16<UInt8> { _simd_converted(x) { UInt8(truncatingIfNeeded: $0) } }
public func simd_uchar<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD16<Source>) -> SIMD16<UInt8> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_uchar_sat<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD16<Source>) -> SIMD16<UInt8> { _simd_converted(x) { UInt8(clamping: $0) } }
public func simd_uchar_sat<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD16<Source>) -> SIMD16<UInt8> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_uchar<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD32<Source>) -> SIMD32<UInt8> { _simd_converted(x) { UInt8(truncatingIfNeeded: $0) } }
public func simd_uchar<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD32<Source>) -> SIMD32<UInt8> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_uchar_sat<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD32<Source>) -> SIMD32<UInt8> { _simd_converted(x) { UInt8(clamping: $0) } }
public func simd_uchar_sat<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD32<Source>) -> SIMD32<UInt8> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_uchar<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD64<Source>) -> SIMD64<UInt8> { _simd_converted(x) { UInt8(truncatingIfNeeded: $0) } }
public func simd_uchar<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD64<Source>) -> SIMD64<UInt8> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_uchar_sat<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD64<Source>) -> SIMD64<UInt8> { _simd_converted(x) { UInt8(clamping: $0) } }
public func simd_uchar_sat<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD64<Source>) -> SIMD64<UInt8> { _simd_converted(x) { _simd_saturated($0) } }

// simd_short
public func simd_short<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD2<Source>) -> SIMD2<Int16> { _simd_converted(x) { Int16(truncatingIfNeeded: $0) } }
public func simd_short<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD2<Source>) -> SIMD2<Int16> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_short_sat<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD2<Source>) -> SIMD2<Int16> { _simd_converted(x) { Int16(clamping: $0) } }
public func simd_short_sat<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD2<Source>) -> SIMD2<Int16> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_short<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD3<Source>) -> SIMD3<Int16> { _simd_converted(x) { Int16(truncatingIfNeeded: $0) } }
public func simd_short<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD3<Source>) -> SIMD3<Int16> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_short_sat<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD3<Source>) -> SIMD3<Int16> { _simd_converted(x) { Int16(clamping: $0) } }
public func simd_short_sat<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD3<Source>) -> SIMD3<Int16> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_short<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD4<Source>) -> SIMD4<Int16> { _simd_converted(x) { Int16(truncatingIfNeeded: $0) } }
public func simd_short<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD4<Source>) -> SIMD4<Int16> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_short_sat<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD4<Source>) -> SIMD4<Int16> { _simd_converted(x) { Int16(clamping: $0) } }
public func simd_short_sat<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD4<Source>) -> SIMD4<Int16> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_short<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD8<Source>) -> SIMD8<Int16> { _simd_converted(x) { Int16(truncatingIfNeeded: $0) } }
public func simd_short<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD8<Source>) -> SIMD8<Int16> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_short_sat<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD8<Source>) -> SIMD8<Int16> { _simd_converted(x) { Int16(clamping: $0) } }
public func simd_short_sat<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD8<Source>) -> SIMD8<Int16> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_short<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD16<Source>) -> SIMD16<Int16> { _simd_converted(x) { Int16(truncatingIfNeeded: $0) } }
public func simd_short<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD16<Source>) -> SIMD16<Int16> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_short_sat<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD16<Source>) -> SIMD16<Int16> { _simd_converted(x) { Int16(clamping: $0) } }
public func simd_short_sat<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD16<Source>) -> SIMD16<Int16> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_short<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD32<Source>) -> SIMD32<Int16> { _simd_converted(x) { Int16(truncatingIfNeeded: $0) } }
public func simd_short<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD32<Source>) -> SIMD32<Int16> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_short_sat<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD32<Source>) -> SIMD32<Int16> { _simd_converted(x) { Int16(clamping: $0) } }
public func simd_short_sat<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD32<Source>) -> SIMD32<Int16> { _simd_converted(x) { _simd_saturated($0) } }

// simd_ushort
public func simd_ushort<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD2<Source>) -> SIMD2<UInt16> { _simd_converted(x) { UInt16(truncatingIfNeeded: $0) } }
public func simd_ushort<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD2<Source>) -> SIMD2<UInt16> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_ushort_sat<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD2<Source>) -> SIMD2<UInt16> { _simd_converted(x) { UInt16(clamping: $0) } }
public func simd_ushort_sat<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD2<Source>) -> SIMD2<UInt16> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_ushort<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD3<Source>) -> SIMD3<UInt16> { _simd_converted(x) { UInt16(truncatingIfNeeded: $0) } }
public func simd_ushort<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD3<Source>) -> SIMD3<UInt16> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_ushort_sat<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD3<Source>) -> SIMD3<UInt16> { _simd_converted(x) { UInt16(clamping: $0) } }
public func simd_ushort_sat<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD3<Source>) -> SIMD3<UInt16> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_ushort<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD4<Source>) -> SIMD4<UInt16> { _simd_converted(x) { UInt16(truncatingIfNeeded: $0) } }
public func simd_ushort<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD4<Source>) -> SIMD4<UInt16> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_ushort_sat<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD4<Source>) -> SIMD4<UInt16> { _simd_converted(x) { UInt16(clamping: $0) } }
public func simd_ushort_sat<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD4<Source>) -> SIMD4<UInt16> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_ushort<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD8<Source>) -> SIMD8<UInt16> { _simd_converted(x) { UInt16(truncatingIfNeeded: $0) } }
public func simd_ushort<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD8<Source>) -> SIMD8<UInt16> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_ushort_sat<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD8<Source>) -> SIMD8<UInt16> { _simd_converted(x) { UInt16(clamping: $0) } }
public func simd_ushort_sat<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD8<Source>) -> SIMD8<UInt16> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_ushort<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD16<Source>) -> SIMD16<UInt16> { _simd_converted(x) { UInt16(truncatingIfNeeded: $0) } }
public func simd_ushort<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD16<Source>) -> SIMD16<UInt16> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_ushort_sat<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD16<Source>) -> SIMD16<UInt16> { _simd_converted(x) { UInt16(clamping: $0) } }
public func simd_ushort_sat<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD16<Source>) -> SIMD16<UInt16> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_ushort<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD32<Source>) -> SIMD32<UInt16> { _simd_converted(x) { UInt16(truncatingIfNeeded: $0) } }
public func simd_ushort<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD32<Source>) -> SIMD32<UInt16> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_ushort_sat<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD32<Source>) -> SIMD32<UInt16> { _simd_converted(x) { UInt16(clamping: $0) } }
public func simd_ushort_sat<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD32<Source>) -> SIMD32<UInt16> { _simd_converted(x) { _simd_saturated($0) } }

// simd_int
public func simd_int<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD2<Source>) -> SIMD2<Int32> { _simd_converted(x) { Int32(truncatingIfNeeded: $0) } }
public func simd_int<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD2<Source>) -> SIMD2<Int32> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_int_sat<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD2<Source>) -> SIMD2<Int32> { _simd_converted(x) { Int32(clamping: $0) } }
public func simd_int_sat<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD2<Source>) -> SIMD2<Int32> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_int<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD3<Source>) -> SIMD3<Int32> { _simd_converted(x) { Int32(truncatingIfNeeded: $0) } }
public func simd_int<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD3<Source>) -> SIMD3<Int32> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_int_sat<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD3<Source>) -> SIMD3<Int32> { _simd_converted(x) { Int32(clamping: $0) } }
public func simd_int_sat<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD3<Source>) -> SIMD3<Int32> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_int<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD4<Source>) -> SIMD4<Int32> { _simd_converted(x) { Int32(truncatingIfNeeded: $0) } }
public func simd_int<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD4<Source>) -> SIMD4<Int32> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_int_sat<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD4<Source>) -> SIMD4<Int32> { _simd_converted(x) { Int32(clamping: $0) } }
public func simd_int_sat<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD4<Source>) -> SIMD4<Int32> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_int<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD8<Source>) -> SIMD8<Int32> { _simd_converted(x) { Int32(truncatingIfNeeded: $0) } }
public func simd_int<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD8<Source>) -> SIMD8<Int32> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_int_sat<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD8<Source>) -> SIMD8<Int32> { _simd_converted(x) { Int32(clamping: $0) } }
public func simd_int_sat<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD8<Source>) -> SIMD8<Int32> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_int<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD16<Source>) -> SIMD16<Int32> { _simd_converted(x) { Int32(truncatingIfNeeded: $0) } }
public func simd_int<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD16<Source>) -> SIMD16<Int32> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_int_sat<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD16<Source>) -> SIMD16<Int32> { _simd_converted(x) { Int32(clamping: $0) } }
public func simd_int_sat<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD16<Source>) -> SIMD16<Int32> { _simd_converted(x) { _simd_saturated($0) } }

// simd_uint
public func simd_uint<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD2<Source>) -> SIMD2<UInt32> { _simd_converted(x) { UInt32(truncatingIfNeeded: $0) } }
public func simd_uint<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD2<Source>) -> SIMD2<UInt32> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_uint_sat<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD2<Source>) -> SIMD2<UInt32> { _simd_converted(x) { UInt32(clamping: $0) } }
public func simd_uint_sat<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD2<Source>) -> SIMD2<UInt32> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_uint<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD3<Source>) -> SIMD3<UInt32> { _simd_converted(x) { UInt32(truncatingIfNeeded: $0) } }
public func simd_uint<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD3<Source>) -> SIMD3<UInt32> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_uint_sat<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD3<Source>) -> SIMD3<UInt32> { _simd_converted(x) { UInt32(clamping: $0) } }
public func simd_uint_sat<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD3<Source>) -> SIMD3<UInt32> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_uint<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD4<Source>) -> SIMD4<UInt32> { _simd_converted(x) { UInt32(truncatingIfNeeded: $0) } }
public func simd_uint<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD4<Source>) -> SIMD4<UInt32> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_uint_sat<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD4<Source>) -> SIMD4<UInt32> { _simd_converted(x) { UInt32(clamping: $0) } }
public func simd_uint_sat<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD4<Source>) -> SIMD4<UInt32> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_uint<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD8<Source>) -> SIMD8<UInt32> { _simd_converted(x) { UInt32(truncatingIfNeeded: $0) } }
public func simd_uint<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD8<Source>) -> SIMD8<UInt32> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_uint_sat<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD8<Source>) -> SIMD8<UInt32> { _simd_converted(x) { UInt32(clamping: $0) } }
public func simd_uint_sat<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD8<Source>) -> SIMD8<UInt32> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_uint<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD16<Source>) -> SIMD16<UInt32> { _simd_converted(x) { UInt32(truncatingIfNeeded: $0) } }
public func simd_uint<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD16<Source>) -> SIMD16<UInt32> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_uint_sat<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD16<Source>) -> SIMD16<UInt32> { _simd_converted(x) { UInt32(clamping: $0) } }
public func simd_uint_sat<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD16<Source>) -> SIMD16<UInt32> { _simd_converted(x) { _simd_saturated($0) } }

// simd_float
public func simd_float<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD2<Source>) -> SIMD2<Float> { _simd_converted(x) { Float($0) } }
public func simd_float<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD2<Source>) -> SIMD2<Float> { _simd_converted(x) { Float($0) } }
public func simd_float<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD3<Source>) -> SIMD3<Float> { _simd_converted(x) { Float($0) } }
public func simd_float<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD3<Source>) -> SIMD3<Float> { _simd_converted(x) { Float($0) } }
public func simd_float<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD4<Source>) -> SIMD4<Float> { _simd_converted(x) { Float($0) } }
public func simd_float<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD4<Source>) -> SIMD4<Float> { _simd_converted(x) { Float($0) } }
public func simd_float<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD8<Source>) -> SIMD8<Float> { _simd_converted(x) { Float($0) } }
public func simd_float<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD8<Source>) -> SIMD8<Float> { _simd_converted(x) { Float($0) } }
public func simd_float<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD16<Source>) -> SIMD16<Float> { _simd_converted(x) { Float($0) } }
public func simd_float<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD16<Source>) -> SIMD16<Float> { _simd_converted(x) { Float($0) } }

// simd_long
public func simd_long<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD2<Source>) -> SIMD2<Int> { _simd_converted(x) { Int(truncatingIfNeeded: $0) } }
public func simd_long<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD2<Source>) -> SIMD2<Int> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_long_sat<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD2<Source>) -> SIMD2<Int> { _simd_converted(x) { Int(clamping: $0) } }
public func simd_long_sat<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD2<Source>) -> SIMD2<Int> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_long<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD3<Source>) -> SIMD3<Int> { _simd_converted(x) { Int(truncatingIfNeeded: $0) } }
public func simd_long<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD3<Source>) -> SIMD3<Int> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_long_sat<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD3<Source>) -> SIMD3<Int> { _simd_converted(x) { Int(clamping: $0) } }
public func simd_long_sat<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD3<Source>) -> SIMD3<Int> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_long<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD4<Source>) -> SIMD4<Int> { _simd_converted(x) { Int(truncatingIfNeeded: $0) } }
public func simd_long<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD4<Source>) -> SIMD4<Int> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_long_sat<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD4<Source>) -> SIMD4<Int> { _simd_converted(x) { Int(clamping: $0) } }
public func simd_long_sat<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD4<Source>) -> SIMD4<Int> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_long<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD8<Source>) -> SIMD8<Int> { _simd_converted(x) { Int(truncatingIfNeeded: $0) } }
public func simd_long<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD8<Source>) -> SIMD8<Int> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_long_sat<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD8<Source>) -> SIMD8<Int> { _simd_converted(x) { Int(clamping: $0) } }
public func simd_long_sat<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD8<Source>) -> SIMD8<Int> { _simd_converted(x) { _simd_saturated($0) } }

// simd_ulong
public func simd_ulong<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD2<Source>) -> SIMD2<UInt> { _simd_converted(x) { UInt(truncatingIfNeeded: $0) } }
public func simd_ulong<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD2<Source>) -> SIMD2<UInt> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_ulong_sat<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD2<Source>) -> SIMD2<UInt> { _simd_converted(x) { UInt(clamping: $0) } }
public func simd_ulong_sat<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD2<Source>) -> SIMD2<UInt> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_ulong<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD3<Source>) -> SIMD3<UInt> { _simd_converted(x) { UInt(truncatingIfNeeded: $0) } }
public func simd_ulong<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD3<Source>) -> SIMD3<UInt> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_ulong_sat<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD3<Source>) -> SIMD3<UInt> { _simd_converted(x) { UInt(clamping: $0) } }
public func simd_ulong_sat<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD3<Source>) -> SIMD3<UInt> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_ulong<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD4<Source>) -> SIMD4<UInt> { _simd_converted(x) { UInt(truncatingIfNeeded: $0) } }
public func simd_ulong<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD4<Source>) -> SIMD4<UInt> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_ulong_sat<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD4<Source>) -> SIMD4<UInt> { _simd_converted(x) { UInt(clamping: $0) } }
public func simd_ulong_sat<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD4<Source>) -> SIMD4<UInt> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_ulong<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD8<Source>) -> SIMD8<UInt> { _simd_converted(x) { UInt(truncatingIfNeeded: $0) } }
public func simd_ulong<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD8<Source>) -> SIMD8<UInt> { _simd_converted(x) { _simd_saturated($0) } }
public func simd_ulong_sat<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD8<Source>) -> SIMD8<UInt> { _simd_converted(x) { UInt(clamping: $0) } }
public func simd_ulong_sat<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD8<Source>) -> SIMD8<UInt> { _simd_converted(x) { _simd_saturated($0) } }

// simd_double
public func simd_double<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD2<Source>) -> SIMD2<Double> { _simd_converted(x) { Double($0) } }
public func simd_double<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD2<Source>) -> SIMD2<Double> { _simd_converted(x) { Double($0) } }
public func simd_double<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD3<Source>) -> SIMD3<Double> { _simd_converted(x) { Double($0) } }
public func simd_double<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD3<Source>) -> SIMD3<Double> { _simd_converted(x) { Double($0) } }
public func simd_double<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD4<Source>) -> SIMD4<Double> { _simd_converted(x) { Double($0) } }
public func simd_double<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD4<Source>) -> SIMD4<Double> { _simd_converted(x) { Double($0) } }
public func simd_double<Source: FixedWidthInteger & SIMDScalar>(_ x: SIMD8<Source>) -> SIMD8<Double> { _simd_converted(x) { Double($0) } }
public func simd_double<Source: BinaryFloatingPoint & SIMDScalar>(_ x: SIMD8<Source>) -> SIMD8<Double> { _simd_converted(x) { Double($0) } }
