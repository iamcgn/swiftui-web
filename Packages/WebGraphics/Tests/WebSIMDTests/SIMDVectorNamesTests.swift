// simd's remaining vector and matrix vocabulary (WebSIMD's SIMDVectorNames.swift and
// SIMDMatrixExtras.swift): the vector_ names, the simd_make constructors, lane selection, the
// conversions, the relative matrix comparison, the quaternions' functions and operators, the
// square matrices' negation and compound sums, and the debug descriptions, worked by hand and on
// macOS against Apple's simd.
import Testing
import WebSIMD
#if canImport(simd)
import simd
#endif

@Suite struct SIMDVectorNamesTests {
    @Test func theVectorNamesAreTheSIMDTypes() {
        let names: [Any.Type] = [WebSIMD.vector_float3.self, WebSIMD.vector_double8.self, WebSIMD.vector_int4.self,
                                 WebSIMD.vector_uint16.self, WebSIMD.vector_char32.self, WebSIMD.vector_uchar2.self,
                                 WebSIMD.vector_short8.self, WebSIMD.vector_ushort3.self, WebSIMD.vector_long2.self, WebSIMD.vector_ulong4.self]
        let types: [Any.Type] = [SIMD3<Float>.self, SIMD8<Double>.self, SIMD4<Int32>.self, SIMD16<UInt32>.self, SIMD32<Int8>.self,
                                 SIMD2<UInt8>.self, SIMD8<Int16>.self, SIMD3<UInt16>.self, SIMD2<Int>.self, SIMD4<UInt>.self]
        let same = zip(names, types).allSatisfy { $0 == $1 }
        #expect(same)
    }

    @Test func constructorsTakeLanesPiecesAndOtherWidths() {
        #expect(WebSIMD.simd_make_float2(1, 2) == SIMD2(1, 2))
        #expect(WebSIMD.simd_make_float3(1, SIMD2<Float>(2, 3)) == SIMD3(1, 2, 3))
        #expect(WebSIMD.simd_make_float3(SIMD2<Float>(1, 2), 3) == SIMD3(1, 2, 3))
        #expect(WebSIMD.simd_make_float4(1, SIMD2<Float>(2, 3), 4) == SIMD4(1, 2, 3, 4))
        #expect(WebSIMD.simd_make_float4(SIMD2<Float>(1, 2), SIMD2<Float>(3, 4)) == SIMD4(1, 2, 3, 4))
        #expect(WebSIMD.simd_make_float4(SIMD3<Float>(1, 2, 3), 4) == SIMD4(1, 2, 3, 4))
        #expect(WebSIMD.simd_make_float4(1, SIMD3<Float>(2, 3, 4)) == SIMD4(1, 2, 3, 4))
        // Wider vectors are cut short; narrower ones and scalars are filled out with zeros.
        #expect(WebSIMD.simd_make_float3(SIMD4<Float>(1, 2, 3, 4)) == SIMD3(1, 2, 3))
        #expect(WebSIMD.simd_make_float4(SIMD2<Float>(1, 2)) == SIMD4(1, 2, 0, 0))
        #expect(WebSIMD.simd_make_int4(Int32(7)) == SIMD4(7, 0, 0, 0))
        #expect(WebSIMD.simd_make_double8(SIMD4<Double>(1, 2, 3, 4), SIMD4<Double>(5, 6, 7, 8)) == SIMD8(1, 2, 3, 4, 5, 6, 7, 8))
        #expect(WebSIMD.simd_make_uchar64(SIMD16<UInt8>(repeating: 1)).wrappedSum() == 16)
        #expect(WebSIMD.simd_make_short2(SIMD32<Int16>(repeating: 3)) == SIMD2(3, 3))
        // The _undef forms keep the given lanes; Apple leaves the rest undefined.
        #expect(WebSIMD.simd_make_float4_undef(SIMD2<Float>(1, 2)).lowHalf == SIMD2(1, 2))
        #expect(WebSIMD.simd_make_char64_undef(SIMD32<Int8>(repeating: 1)).lowHalf == SIMD32(repeating: 1))
        #expect(WebSIMD.simd_make_double8_undef(Double(4))[0] == 4 && WebSIMD.simd_make_ulong3_undef(SIMD2<UInt>(5, 6)).x == 5)
    }

    @Test func selectionByTheMasksTopBit() {
        let x = SIMD4<Float>(1, 2, 3, 4), y = SIMD4<Float>(-1, -2, -3, -4)
        #expect(WebSIMD.simd_select(x, y, SIMD4<Int32>(0, -1, 1, Int32.min)) == SIMD4(1, -2, 3, -4))
        #expect(WebSIMD.simd_select(SIMD2<UInt8>(1, 2), SIMD2<UInt8>(9, 9), SIMD2<Int8>(-1, 0)) == SIMD2(9, 2))
        // Bits: all of y's where the mask is all ones, the sign bit alone negates.
        #expect(WebSIMD.simd_bitselect(x, y, SIMD4<Int32>(0, -1, Int32.min, 0)) == SIMD4(1, -2, -3, 4))
        #expect(WebSIMD.simd_bitselect(SIMD2<Double>(2, 2), SIMD2<Double>(-2, -2), SIMD2<Int>(Int.min, 0)) == SIMD2(-2, 2))
        #expect(WebSIMD.simd_bitselect(SIMD2<UInt32>(0b1100, 0), SIMD2<UInt32>(0b0011, 7), SIMD2<Int32>(0b0101, 0)) == SIMD2(0b1001, 0))
    }

    @Test func conversionsLaneByLane() {
        #expect(WebSIMD.simd_float(SIMD3<Int32>(1, -2, 3)) == SIMD3(1, -2, 3))
        #expect(WebSIMD.simd_double(SIMD2<Float>(0.5, 1.5)) == SIMD2(0.5, 1.5))
        #expect(WebSIMD.simd_int(SIMD4<Float>(1.9, -1.9, 0, 2.5)) == SIMD4(1, -1, 0, 2))
        // Narrower integers keep the low bits; the saturating forms hold to the range.
        #expect(WebSIMD.simd_char(SIMD2<Int32>(300, -1)) == SIMD2(44, -1))
        #expect(WebSIMD.simd_char_sat(SIMD2<Int32>(300, -300)) == SIMD2(127, -128))
        #expect(WebSIMD.simd_uchar_sat(SIMD2<Int32>(-5, 256)) == SIMD2(0, 255))
        #expect(WebSIMD.simd_uint_sat(SIMD3<Float>(-1, 5e9, .nan)) == SIMD3(0, UInt32.max, 0))
        #expect(WebSIMD.simd_short_sat(SIMD2<Double>(1e6, -1e6)) == SIMD2(Int16.max, Int16.min))
        #expect(WebSIMD.simd_long(SIMD8<UInt8>(repeating: 200)) == SIMD8(repeating: 200))
        #expect(WebSIMD.simd_ulong(SIMD2<Int>(-1, 1)) == SIMD2(UInt.max, 1))
    }

    #if canImport(simd)
    @Test func theAnswersMatchApplesSimd() {
        #expect(WebSIMD.simd_make_float4(SIMD2<Float>(1, 2), 3, 4) == simd.simd_make_float4(SIMD2<Float>(1, 2), 3, 4))
        #expect(WebSIMD.simd_make_float3(SIMD8<Float>(1, 2, 3, 4, 5, 6, 7, 8)) == simd.simd_make_float3(SIMD8<Float>(1, 2, 3, 4, 5, 6, 7, 8)))
        let x = SIMD4<Float>(1, 2, 3, 4), y = SIMD4<Float>(-1, -2, -3, -4), mask = SIMD4<Int32>(0, -1, Int32.min, 5)
        #expect(WebSIMD.simd_select(x, y, mask) == simd.simd_select(x, y, mask))
        #expect(WebSIMD.simd_bitselect(x, y, mask) == simd.simd_bitselect(x, y, mask))
        let wide = SIMD4<Int32>(300, -300, 127, -1)
        #expect(WebSIMD.simd_char(wide) == simd.simd_char(wide))
        #expect(WebSIMD.simd_char_sat(wide) == simd.simd_char_sat(wide))
        let reals = SIMD4<Float>(1.9, -1.9, 1e10, -1e10)
        #expect(WebSIMD.simd_int_sat(reals) == simd.simd_int_sat(reals))
        #expect(WebSIMD.simd_float(wide) == simd.simd_float(wide))
    }
    #endif
}

@Suite struct SIMDMatrixExtrasTests {
    @Test func relativeComparisonScalesByTheElements() {
        let big = WebSIMD.simd_float2x2(SIMD2(1000, 0), SIMD2(0, 1000))
        let nudged = big + WebSIMD.simd_float2x2(SIMD2(0.5, 0), SIMD2(0, 0.5))
        let relative = WebSIMD.simd_almost_equal_elements_relative(big, nudged, 1e-3)
        #expect(relative)
        let absolute = WebSIMD.simd_almost_equal_elements(big, nudged, 1e-3)
        #expect(!absolute)
        let far = WebSIMD.simd_almost_equal_elements_relative(WebSIMD.simd_double3x3(1), WebSIMD.simd_double3x3(2), 0.1)
        #expect(!far)
    }

    @Test func squareMatricesNegateAndAccumulate() {
        var m = WebSIMD.simd_float3x3(2)
        m += WebSIMD.simd_float3x3(1)
        #expect(m == WebSIMD.simd_float3x3(3))
        m -= WebSIMD.simd_float3x3(4)
        #expect(-m == WebSIMD.simd_float3x3(1))
        var d = WebSIMD.simd_double4x4(1)
        d += WebSIMD.simd_double4x4(1)
        #expect(-d == WebSIMD.simd_double4x4(-2))
        #expect(-WebSIMD.simd_double2x2(SIMD2(1, 2), SIMD2(3, 4)) == WebSIMD.simd_double2x2(SIMD2(-1, -2), SIMD2(-3, -4)))
    }

    @Test func quaternionFunctionsAndOperators() {
        let q = WebSIMD.simd_quaternion(SIMD4<Float>(1, 2, 3, 4))
        #expect(WebSIMD.simd_real(q) == 4 && WebSIMD.simd_imag(q) == SIMD3(1, 2, 3))
        #expect(WebSIMD.simd_add(q, q).vector == SIMD4(2, 4, 6, 8))
        #expect(WebSIMD.simd_sub(q, q).vector == .zero)
        #expect(WebSIMD.simd_negate(q).vector == SIMD4(-1, -2, -3, -4))
        #expect(WebSIMD.simd_mul(q, 2).vector == SIMD4(2, 4, 6, 8) && WebSIMD.simd_mul(2, q).vector == SIMD4(2, 4, 6, 8))
        var p = q
        p += q
        p -= q
        p *= 3
        p /= 3
        #expect(p == q)
        // Dividing by a quaternion multiplies by its inverse: a turn divided by itself is no turn.
        let turn = WebSIMD.simd_quatf(angle: 1, axis: SIMD3(0, 0, 1))
        let none = turn / turn
        #expect(Swift.abs(none.real - 1) < 1e-6 && WebSIMD.simd_length(none.imag) < 1e-6)
        var d = WebSIMD.simd_quaternion(SIMD4<Double>(0, 0, 0, 2))
        d /= WebSIMD.simd_quatd(ix: 0, iy: 0, iz: 0, r: 2)
        #expect(d.vector == SIMD4(0, 0, 0, 1))
        #expect(WebSIMD.simd_imag(d) == .zero && WebSIMD.simd_real(WebSIMD.simd_negate(d)) == -1)
    }

    @Test func debugDescriptionsShowColumnsAsArrays() {
        #expect(WebSIMD.simd_float2x2(SIMD2(1, 0), SIMD2(0, 1)).debugDescription == "simd_float2x2([[1.0, 0.0], [0.0, 1.0]])")
        #expect(WebSIMD.simd_double2x3(SIMD3(1, 2, 3), SIMD3(4, 5, 6)).debugDescription == "simd_double2x3([[1.0, 2.0, 3.0], [4.0, 5.0, 6.0]])")
        #expect(WebSIMD.simd_quatf(ix: 0, iy: 0, iz: 0, r: 1).debugDescription == "simd_quatf(real: 1.0, imag: SIMD3<Float>(0.0, 0.0, 0.0))")
    }

    #if canImport(simd)
    @Test func theAnswersMatchApplesSimd() {
        let a = simd.simd_float2x2(SIMD2(1000, 0), SIMD2(0, 1))
        let b = simd.simd_float2x2(SIMD2(1000.5, 0), SIMD2(0, 1.0005))
        let ours = WebSIMD.simd_almost_equal_elements_relative(WebSIMD.simd_float2x2(SIMD2(1000, 0), SIMD2(0, 1)),
                                                               WebSIMD.simd_float2x2(SIMD2(1000.5, 0), SIMD2(0, 1.0005)), 1e-3)
        let theirs = simd.simd_almost_equal_elements_relative(a, b, 1e-3)
        #expect(ours == theirs)
        #expect(WebSIMD.simd_float2x2(SIMD2(1, 0), SIMD2(0, 1)).debugDescription == simd.simd_float2x2(SIMD2(1, 0), SIMD2(0, 1)).debugDescription)
        #expect(WebSIMD.simd_quatf(ix: 1, iy: 2, iz: 3, r: 4).debugDescription == simd.simd_quatf(ix: 1, iy: 2, iz: 3, r: 4).debugDescription)
        let q = simd.simd_quaternion(SIMD4<Float>(1, 2, 3, 4))
        #expect(simd.simd_add(q, q).vector == WebSIMD.simd_add(WebSIMD.simd_quaternion(SIMD4<Float>(1, 2, 3, 4)), WebSIMD.simd_quaternion(SIMD4<Float>(1, 2, 3, 4))).vector)
        #expect(simd.simd_imag(q) == SIMD3(1, 2, 3) && simd.simd_real(q) == 4)
    }
    #endif
}
