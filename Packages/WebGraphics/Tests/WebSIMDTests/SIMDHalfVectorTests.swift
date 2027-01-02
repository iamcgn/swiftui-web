// simd's half-precision vector vocabulary (WebSIMD's SIMDHalfVectors.swift and the generic forms in
// SIMDMath.swift): the constructors and their _undef forms, lane selection with 16-bit masks, the
// conversions to half, the vector comparison and the common functions on Float16, worked by hand
// and on macOS against Apple's simd.
import Testing
import WebSIMD
#if canImport(simd)
import simd
#endif

#if !(os(macOS) && arch(x86_64))
@Suite struct SIMDHalfVectorTests {
    @Test func constructorsTakeLanesPiecesAndOtherWidths() {
        #expect(WebSIMD.simd_make_half2(1, 2) == SIMD2<Float16>(1, 2))
        #expect(WebSIMD.simd_make_half3(1, SIMD2<Float16>(2, 3)) == SIMD3<Float16>(1, 2, 3))
        #expect(WebSIMD.simd_make_half4(SIMD2<Float16>(1, 2), 3, 4) == SIMD4<Float16>(1, 2, 3, 4))
        #expect(WebSIMD.simd_make_half4(1, SIMD3<Float16>(2, 3, 4)) == SIMD4<Float16>(1, 2, 3, 4))
        #expect(WebSIMD.simd_make_half8(SIMD4<Float16>(1, 2, 3, 4), SIMD4<Float16>(5, 6, 7, 8)) == SIMD8<Float16>(1, 2, 3, 4, 5, 6, 7, 8))
        // Wider vectors are cut short; narrower ones and scalars are filled out with zeros.
        #expect(WebSIMD.simd_make_half3(SIMD4<Float16>(1, 2, 3, 4)) == SIMD3<Float16>(1, 2, 3))
        #expect(WebSIMD.simd_make_half4(SIMD2<Float16>(1, 2)) == SIMD4<Float16>(1, 2, 0, 0))
        #expect(WebSIMD.simd_make_half2(SIMD32<Float16>(repeating: 3)) == SIMD2<Float16>(3, 3))
        #expect(WebSIMD.simd_make_half32(Float16(7)).sum() == 7)
        #expect(WebSIMD.simd_make_half32(SIMD16<Float16>(repeating: 1), SIMD16<Float16>(repeating: 2)).sum() == 48)
        // The _undef forms keep the given lanes; the rest, which Apple leaves undefined, are zero here.
        let undefined = WebSIMD.simd_make_half4_undef(SIMD3<Float16>(1, 2, 3))
        #expect(undefined.lowHalf == SIMD2<Float16>(1, 2) && undefined[2] == 3)
        #expect(WebSIMD.simd_make_half16_undef(Float16(5))[0] == 5)
    }

    @Test func selectionByTheMasksTopBit() {
        let x = SIMD4<Float16>(1, 2, 3, 4), y = SIMD4<Float16>(-1, -2, -3, -4)
        #expect(WebSIMD.simd_select(x, y, SIMD4<Int16>(0, -1, 1, Int16.min)) == SIMD4<Float16>(1, -2, 3, -4))
        // Bits: all of y's where the mask is all ones, the sign bit alone negates.
        #expect(WebSIMD.simd_bitselect(x, y, SIMD4<Int16>(0, -1, Int16.min, 0)) == SIMD4<Float16>(1, -2, -3, 4))
        #expect(WebSIMD.simd_select(SIMD32<Float16>(repeating: 1), SIMD32<Float16>(repeating: 2), SIMD32<Int16>(repeating: -1)).sum() == 64)
    }

    @Test func conversionsRoundToTheNearestHalf() {
        #expect(WebSIMD.simd_half(SIMD3<Int32>(1, -2, 3)) == SIMD3<Float16>(1, -2, 3))
        #expect(WebSIMD.simd_half(SIMD2<Double>(0.5, 1.5)) == SIMD2<Float16>(0.5, 1.5))
        // 2049 lies halfway between the halves 2048 and 2050 and goes to the even one; past
        // 65504, the largest half, a value is an infinity.
        let rounded = WebSIMD.simd_half(SIMD4<Int32>(2049, 2051, 70_000, -70_000))
        #expect(rounded == SIMD4<Float16>(2048, 2052, .infinity, -.infinity))
        #expect(WebSIMD.simd_half(SIMD4<Float>(0.1, 1e-8, 65_504, .nan)).x == Float16(0.1))
        #expect(WebSIMD.simd_half(SIMD16<UInt8>(repeating: 200)) == SIMD16<Float16>(repeating: 200))
    }

    @Test func comparisonsAndTheCommonFunctions() {
        let v = SIMD4<Float16>(3, 0, 4, 0)
        // Worked outside #expect, which reads `WebSIMD.simd_equal(a, b)` as a method call on
        // the module.
        let signedZeros = WebSIMD.simd_equal(v, SIMD4<Float16>(3, 0, 4, -0))
        let nans = WebSIMD.simd_equal(SIMD2<Float16>(.nan, 1), SIMD2<Float16>(.nan, 1))
        let ints = WebSIMD.simd_equal(SIMD3<Int32>(1, 2, 3), SIMD3<Int32>(1, 2, 3))
        #expect(signedZeros)
        #expect(!nans)
        #expect(ints)
        #expect(WebSIMD.simd_length(v) == 5 && WebSIMD.simd_dot(v, v) == 25)
        #expect(WebSIMD.simd_fast_project(SIMD2<Float16>(2, 3), SIMD2<Float16>(1, 0)) == SIMD2<Float16>(2, 0))
        #expect(WebSIMD.simd_precise_project(SIMD2<Float16>(2, 3), SIMD2<Float16>(0, 2)) == SIMD2<Float16>(0, 3))
        #expect(WebSIMD.simd_mix(Float16(0), Float16(10), Float16(0.25)) == 2.5)
        #expect(WebSIMD.simd_clamp(SIMD2<Float16>(-1, 9), SIMD2<Float16>(0, 0), SIMD2<Float16>(5, 5)) == SIMD2<Float16>(0, 5))
        #expect(WebSIMD.simd_reduce_max(SIMD8<Float16>(1, 7, 2, 3, 4, 5, 6, 0)) == 7)
    }

    #if canImport(simd)
    @Test func theAnswersMatchApplesSimd() {
        guard #available(macOS 15, iOS 18, *) else { return }
        #expect(WebSIMD.simd_make_half4(SIMD2<Float16>(1, 2), 3, 4) == simd.simd_make_half4(SIMD2<Float16>(1, 2), 3, 4))
        let eight = SIMD8<Float16>(1, 2, 3, 4, 5, 6, 7, 8)
        #expect(WebSIMD.simd_make_half3(eight) == simd.simd_make_half3(eight))
        #expect(WebSIMD.simd_make_half16(eight) == simd.simd_make_half16(eight))
        let x = SIMD4<Float16>(1, 2, 3, 4), y = SIMD4<Float16>(-1, -2, -3, -4), mask = SIMD4<Int16>(0, -1, Int16.min, 5)
        #expect(WebSIMD.simd_select(x, y, mask) == simd.simd_select(x, y, mask))
        #expect(WebSIMD.simd_bitselect(x, y, mask) == simd.simd_bitselect(x, y, mask))
        let integers = SIMD4<Int32>(2049, 2051, -7, 300)
        #expect(WebSIMD.simd_half(integers) == simd.simd_half(integers))
        let reals = SIMD4<Float>(0.1, -1.9, 1e-3, 4096.5)
        #expect(WebSIMD.simd_half(reals) == simd.simd_half(reals))
        let apples = simd.simd_equal(x, x)
        #expect(WebSIMD.simd_equal(x, x) == apples)
        #expect(WebSIMD.simd_precise_project(x, y) == simd.simd_precise_project(x, y))
    }
    #endif
}
#endif
