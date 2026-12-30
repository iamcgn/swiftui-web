// The other matrix shapes (WebSIMD's SIMDMoreMatrices.swift): products across shapes, vectors on
// either side, transposes, rows, sums and the 2x2 inverse, worked by hand, and on macOS the same
// answers as Apple's simd.
import Testing
import WebSIMD
#if canImport(simd)
import simd
#endif

@Suite struct SIMDMoreMatrixTests {
    /// Two columns of three rows: (1, 2, 3) and (4, 5, 6).
    static let m = WebSIMD.simd_float2x3(SIMD3(1, 2, 3), SIMD3(4, 5, 6))
    /// Three columns of two rows: (1, 0), (0, 1) and (1, 1).
    static let n = WebSIMD.simd_float3x2(SIMD2(1, 0), SIMD2(0, 1), SIMD2(1, 1))

    @Test func vectorsOnEitherSide() {
        #expect(Self.m * SIMD2<Float>(1, 1) == SIMD3(5, 7, 9))
        #expect(SIMD3<Float>(1, 0, 1) * Self.m == SIMD2(4, 10))
        #expect(WebSIMD.simd_mul(Self.m, SIMD2<Float>(2, 0)) == SIMD3(2, 4, 6))
        #expect(WebSIMD.simd_mul(SIMD3<Float>(0, 1, 0), Self.m) == SIMD2(2, 5))
    }

    @Test func productsAcrossShapes() {
        let product: WebSIMD.simd_float3x3 = Self.m * Self.n
        #expect(product == WebSIMD.simd_float3x3(SIMD3(1, 2, 3), SIMD3(4, 5, 6), SIMD3(5, 7, 9)))
        let other: WebSIMD.simd_float2x2 = Self.n * Self.m
        #expect(other == WebSIMD.simd_float2x2(SIMD2(4, 5), SIMD2(10, 11)))
        #expect(WebSIMD.simd_mul(Self.m, Self.n) == product)
        let wide = WebSIMD.simd_double4x3(SIMD3(1, 0, 0), SIMD3(0, 1, 0), SIMD3(0, 0, 1), SIMD3(1, 1, 1))
        #expect(wide * SIMD4<Double>(1, 2, 3, 4) == SIMD3(5, 6, 7))
        #expect(wide * WebSIMD.simd_double4x4(1) == wide)
    }

    @Test func transposesRowsAndSums() {
        #expect(Self.m.transpose == WebSIMD.simd_float3x2(SIMD2(1, 4), SIMD2(2, 5), SIMD2(3, 6)))
        #expect(WebSIMD.simd_float2x3(rows: [SIMD2(1, 4), SIMD2(2, 5), SIMD2(3, 6)]) == Self.m)
        #expect(WebSIMD.simd_matrix_from_rows(SIMD2<Float>(1, 4), SIMD2(2, 5), SIMD2(3, 6)) == Self.m)
        #expect(WebSIMD.simd_add(Self.m, Self.m) == 2 * Self.m)
        #expect(WebSIMD.simd_sub(Self.m, Self.m) == WebSIMD.simd_float2x3())
        #expect(-Self.m + Self.m == WebSIMD.simd_float2x3())
        #expect(Self.m[1, 2] == 6)
        var copy = Self.m
        copy[0] = SIMD3(7, 8, 9)
        copy[1, 0] = 0
        #expect(copy == WebSIMD.simd_float2x3(SIMD3(7, 8, 9), SIMD3(0, 5, 6)))
        let check1 = WebSIMD.simd_almost_equal_elements(Self.m, Self.m + WebSIMD.simd_float2x3(SIMD3(repeating: 1e-4), .zero), 1e-3)
        #expect(check1)
        let check2 = WebSIMD.simd_almost_equal_elements(Self.m, 2 * Self.m, 1e-3)
        #expect(!check2)
    }

    @Test func aTwoByTwoFloatInverts() {
        let square = WebSIMD.simd_float2x2(SIMD2(3, 1), SIMD2(2, 4))
        #expect(square.determinant == 10)
        let inverse = WebSIMD.simd_inverse(square)
        #expect(inverse == WebSIMD.simd_float2x2(SIMD2(0.4, -0.1), SIMD2(-0.2, 0.3)))
        let check3 = WebSIMD.simd_almost_equal_elements(square * inverse, WebSIMD.matrix_identity_float2x2, 1e-6)
        #expect(check3)
        #expect(WebSIMD.simd_diagonal_matrix(SIMD2<Float>(2, 3)) == WebSIMD.simd_float2x2(SIMD2(2, 0), SIMD2(0, 3)))
    }

    #if canImport(simd)
    @Test func theAnswersMatchApplesSimd() {
        let apple = simd.simd_float2x3(SIMD3(1, 2, 3), SIMD3(4, 5, 6))
        let appleN = simd.simd_float3x2(SIMD2(1, 0), SIMD2(0, 1), SIMD2(1, 1))
        let ours = Self.m * Self.n, theirs = simd.simd_mul(apple, appleN)
        #expect(ours.columns.0 == theirs.columns.0 && ours.columns.1 == theirs.columns.1 && ours.columns.2 == theirs.columns.2)
        #expect(Self.m * SIMD2<Float>(1, 1) == simd.simd_mul(apple, SIMD2<Float>(1, 1)))
        #expect(SIMD3<Float>(1, 0, 1) * Self.m == simd.simd_mul(SIMD3<Float>(1, 0, 1), apple))
        let appleT = apple.transpose, oursT = Self.m.transpose
        #expect(appleT.columns.0 == oursT.columns.0 && appleT.columns.2 == oursT.columns.2)
        let square = simd.simd_float2x2(SIMD2(3, 1), SIMD2(2, 4)).inverse
        let oursSquare = WebSIMD.simd_float2x2(SIMD2(3, 1), SIMD2(2, 4)).inverse
        #expect(Swift.abs(square.columns.0.x - oursSquare.columns.0.x) < 1e-6 && Swift.abs(square.columns.1.y - oursSquare.columns.1.y) < 1e-6)
        let rows = simd.simd_float2x3(rows: [SIMD2(1, 4), SIMD2(2, 5), SIMD2(3, 6)])
        #expect(rows.columns.0 == Self.m.columns.0 && rows.columns.1 == Self.m.columns.1)
    }
    #endif
}

/// The integer vectors' functions, by hand and, on macOS, against Apple's.
@Suite struct SIMDIntegerVectorTests {
    @Test func integerVectorsWorkByHand() {
        #expect(WebSIMD.simd_abs(SIMD3<Int32>(-1, 2, -3)) == SIMD3(1, 2, 3))
        #expect(WebSIMD.simd_abs(SIMD2<Int32>(Int32.min, 5)) == SIMD2(Int32.min, 5))
        #expect(WebSIMD.simd_reduce_add(SIMD4<Int32>(1, 2, 3, 4)) == 10)
        #expect(WebSIMD.simd_reduce_add(SIMD2<Int32>(Int32.max, 1)) == Int32.min)
        #expect(WebSIMD.simd_reduce_min(SIMD3<UInt32>(4, 2, 9)) == 2)
        #expect(WebSIMD.simd_reduce_max(SIMD3<Int32>(-4, 2, -9)) == 2)
        #expect(WebSIMD.simd_bitselect(SIMD2<Int32>(0b1100, 0), SIMD2<Int32>(0b0011, -1), SIMD2<Int32>(0b0101, 0)) == SIMD2(0b1001, 0))
        let check4 = WebSIMD.simd_any(SIMD3<Int32>(0, -1, 0))
        #expect(check4)
        let check5 = WebSIMD.simd_any(SIMD3<Int32>(0, 1, 2))
        #expect(!check5)
        let check6 = WebSIMD.simd_all(SIMD2<Int32>(-1, -5))
        #expect(check6)
        let check7 = WebSIMD.simd_all(SIMD2<UInt32>(0x8000_0000, 1))
        #expect(!check7)
    }

    #if canImport(simd)
    @Test func theAnswersMatchApplesSimd() {
        let v = SIMD4<Int32>(-7, 3, Int32.min, 12)
        #expect(WebSIMD.simd_abs(v) == simd.simd_abs(v))
        #expect(WebSIMD.simd_reduce_add(v) == simd.simd_reduce_add(v))
        #expect(WebSIMD.simd_reduce_min(v) == simd.simd_reduce_min(v))
        #expect(WebSIMD.simd_reduce_max(v) == simd.simd_reduce_max(v))
        let mask = SIMD4<Int32>(0, -1, 0x0F0F, 0)
        #expect(WebSIMD.simd_bitselect(v, SIMD4(repeating: 0x5555), mask) == simd.simd_bitselect(v, SIMD4(repeating: 0x5555), mask))
        let check8 = WebSIMD.simd_any(v) == simd.simd_any(v)
        #expect(check8)
        let check9 = WebSIMD.simd_all(v) == simd.simd_all(v)
        #expect(check9)
    }
    #endif
}
