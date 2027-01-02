// The half-precision matrices and vector names (WebSIMD's SIMDHalfMatrices.swift and SIMDMath.swift):
// products, transposes, determinants and inverses worked by hand, and on macOS the same answers as
// Apple's simd for the same matrices.
import Testing
import WebSIMD
#if canImport(simd)
import simd
#endif

#if !(os(macOS) && arch(x86_64))
@Suite struct SIMDHalfMatrixTests {
    static let m2 = WebSIMD.simd_half2x2(SIMD2<Float16>(3, 1), SIMD2<Float16>(2, 4))
    static let m3 = WebSIMD.simd_half3x3(columns: (SIMD3<Float16>(2, 0, 0), SIMD3<Float16>(0, 3, 0), SIMD3<Float16>(1, -4, 1)))
    static let m4 = WebSIMD.simd_half4x4(SIMD4<Float16>(2, 0, 1, 0), SIMD4<Float16>(1, 3, 0, 0), SIMD4<Float16>(0, 1, 4, 0), SIMD4<Float16>(5, -2, 1, 1))

    private func near(_ x: Float16, _ y: Float16) -> Bool {
        let scale: Float = Swift.max(1, Swift.abs(Float(y)))
        return Swift.abs(Float(x) - Float(y)) <= 1e-2 * scale
    }
    private func near<V: SIMD>(_ x: V, _ y: V) -> Bool where V.Scalar == Float16 { x.indices.allSatisfy { near(x[$0], y[$0]) } }

    @Test func theTypeNamesAreTheStandardLibrarys() {
        let h: WebSIMD.simd_half4 = SIMD4<Float16>(1, 2, 3, 4)
        let c: WebSIMD.simd_char16 = SIMD16<Int8>(repeating: -1)
        let l: WebSIMD.simd_ulong2 = SIMD2<UInt>(1, 2)
        #expect(h.sum() == 10 && c.wrappedSum() == -16 && l.wrappedSum() == 3)
        #expect(MemoryLayout<WebSIMD.simd_half8>.size == 16 && MemoryLayout<WebSIMD.simd_uchar64>.size == 64)
    }

    @Test func theMatricesWorkByHand() {
        let m2 = Self.m2
        // det [[3 2] [1 4]] = 10; the inverse times the matrix is the identity.
        #expect(m2.determinant == 10)
        let one2 = m2.inverse * m2
        #expect(near(one2.columns.0, SIMD2<Float16>(1, 0)) && near(one2.columns.1, SIMD2<Float16>(0, 1)))
        let m3 = Self.m3
        #expect(m3.determinant == 6)
        let one3 = m3 * m3.inverse
        #expect(near(one3.columns.0, SIMD3<Float16>(1, 0, 0)) && near(one3.columns.2, SIMD3<Float16>(0, 0, 1)))
        let m4 = Self.m4
        let one4 = m4 * m4.inverse
        #expect(near(one4.columns.3, SIMD4<Float16>(0, 0, 0, 1)) && near(one4.columns.1, SIMD4<Float16>(0, 1, 0, 0)))
        #expect(m4.transpose.transpose == m4)
        // A 2x3 (two columns of three) times a vector of two, and its transpose.
        let m23 = WebSIMD.simd_half2x3(SIMD3<Float16>(1, 2, 3), SIMD3<Float16>(4, 5, 6))
        #expect(m23 * SIMD2<Float16>(1, 1) == SIMD3<Float16>(5, 7, 9))
        #expect(m23.transpose.columns.2 == SIMD2<Float16>(3, 6))
        #expect(WebSIMD.matrix_identity_half3x3 * SIMD3<Float16>(1, 2, 3) == SIMD3<Float16>(1, 2, 3))
    }

    #if canImport(simd)
    /// Apple's simd imports its half matrices as plain C structs, with no determinant, inverse,
    /// transpose or product in Swift, so the same matrices are worked in Apple's float matrices
    /// and the answers compared at half precision.
    @Test func theAnswersMatchApplesSimd() {
        let w4 = Self.m4
        let a4 = simd.simd_float4x4(columns: (SIMD4<Float>(w4.columns.0), SIMD4<Float>(w4.columns.1),
                                              SIMD4<Float>(w4.columns.2), SIMD4<Float>(w4.columns.3)))
        let point = SIMD4<Float16>(0.5, -2, 3, 1)
        #expect(near(w4.determinant, Float16(a4.determinant)))
        for c in 0..<4 {
            #expect(near(w4.inverse[c], SIMD4<Float16>(a4.inverse[c])))
            #expect(near(w4.transpose[c], SIMD4<Float16>(a4.transpose[c])))
        }
        #expect(near(w4 * point, SIMD4<Float16>(a4 * SIMD4<Float>(point))))
        let w3 = Self.m3
        let a3 = simd.simd_float3x3(columns: (SIMD3<Float>(w3.columns.0), SIMD3<Float>(w3.columns.1), SIMD3<Float>(w3.columns.2)))
        #expect(near(w3.determinant, Float16(a3.determinant)))
        for c in 0..<3 { #expect(near(w3.inverse[c], SIMD3<Float16>(a3.inverse[c]))) }
        let w2 = Self.m2
        let a2 = simd.simd_float2x2(columns: (SIMD2<Float>(w2.columns.0), SIMD2<Float>(w2.columns.1)))
        #expect(near(w2.determinant, Float16(a2.determinant)))
        for c in 0..<2 { #expect(near(w2.inverse[c], SIMD2<Float16>(a2.inverse[c]))) }
    }
    #endif
}
#endif
