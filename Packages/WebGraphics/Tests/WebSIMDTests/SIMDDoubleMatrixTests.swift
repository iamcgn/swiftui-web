// The double-precision matrices (WebSIMD's SIMDDoubleMatrices.swift): products, transposes,
// determinants and inverses worked by hand (2x2, 3x3 and 4x4), a projection's round trip as OscarWeather's wind
// particles make it, and on macOS every one matches Apple's simd for the same matrices.
import Testing
import WebSIMD
#if canImport(simd)
import simd
#endif

@Suite struct SIMDDoubleMatrixTests {
    static let m4 = WebSIMD.simd_double4x4(SIMD4(2, 0, 1, 0), SIMD4(1, 3, 0, 0), SIMD4(0, 1, 4, 0), SIMD4(5, -2, 1, 1))
    static let m2 = WebSIMD.simd_double2x2(SIMD2(3, 1), SIMD2(2, 4))
    static let m3 = WebSIMD.simd_double3x3(columns: (SIMD3(2, 0, 0), SIMD3(0, 3, 0), SIMD3(1, -4, 1)))

    private func near(_ x: Double, _ y: Double) -> Bool { Swift.abs(x - y) <= 1e-9 * Swift.max(1, Swift.abs(y)) }
    private func near(_ x: SIMD4<Double>, _ y: SIMD4<Double>) -> Bool { (0..<4).allSatisfy { near(x[$0], y[$0]) } }
    private func near(_ x: SIMD2<Double>, _ y: SIMD2<Double>) -> Bool { near(x.x, y.x) && near(x.y, y.y) }
    private func near(_ x: SIMD3<Double>, _ y: SIMD3<Double>) -> Bool { near(x.x, y.x) && near(x.y, y.y) && near(x.z, y.z) }

    @Test func twoByTwoWorksByHand() {
        let m = Self.m2
        #expect(m.determinant == 10)
        #expect(m * SIMD2(1, 1) == SIMD2(5, 5))
        #expect(m.transpose == WebSIMD.simd_double2x2(SIMD2(3, 2), SIMD2(1, 4)))
        let identity = m * m.inverse
        #expect(near(identity.columns.0, SIMD2(1, 0)) && near(identity.columns.1, SIMD2(0, 1)))
        #expect(WebSIMD.simd_double2x2(SIMD2(1, 2), SIMD2(2, 4)).inverse == WebSIMD.simd_double2x2(), "a singular matrix")
    }

    @Test func fourByFourWorksByHand() {
        let m = Self.m4
        // det = 2·(3·4 − 1·0) − 1·(0·4 − 1·1) + 0 = 24 + 1 = 25, along the first row of the
        // upper-left 3x3 block (the fourth row is 0 0 0 1).
        #expect(near(m.determinant, 25))
        let identity = m * m.inverse
        for c in 0..<4 { #expect(near(identity[c], SIMD4((0..<4).map { $0 == c ? 1.0 : 0.0 }))) }
        // A point projects and comes back through the inverse.
        let point = SIMD4<Double>(0.5, -2, 3, 1)
        #expect(near(m.inverse * (m * point), point))
        #expect(m.transpose.transpose == m)
        #expect(WebSIMD.simd_mul(m, point) == m * point)
    }

    @Test func threeByThreeWorksByHand() {
        // A 2D affine map as OscarWeather's radar layer builds one: scale x by 2 and y by 3,
        // then move by (1, -4). det = 2 · 3 · 1 = 6.
        let m = Self.m3
        #expect(near(m.determinant, 6))
        #expect(m * SIMD3(1, 1, 1) == SIMD3(3, -1, 1))
        #expect(m.transpose == WebSIMD.simd_double3x3(rows: [SIMD3(2, 0, 0), SIMD3(0, 3, 0), SIMD3(1, -4, 1)]))
        let identity = m * m.inverse
        for c in 0..<3 { #expect(near(identity[c], SIMD3((0..<3).map { $0 == c ? 1.0 : 0.0 }))) }
        // The inverse takes the moved point back: (3, -1) to (1, 1).
        #expect(near((m.inverse * SIMD3(3, -1, 1)), SIMD3(1, 1, 1)))
        #expect(near(WebSIMD.simd_inverse(m)[2], SIMD3(-0.5, 4.0 / 3.0, 1)))
        #expect(WebSIMD.simd_double3x3(SIMD3(1, 2, 3), SIMD3(2, 4, 6), SIMD3(0, 0, 1)).inverse == WebSIMD.simd_double3x3(), "a singular matrix")
        #expect(WebSIMD.simd_mul(m, m) == m * m)
    }

    #if canImport(simd)
    @Test func everyOperationMatchesApplesSimd() {
        let w4 = Self.m4
        let a4 = simd.simd_double4x4(w4.columns.0, w4.columns.1, w4.columns.2, w4.columns.3)
        let point = SIMD4<Double>(0.5, -2, 3, 1)
        #expect(near(w4.determinant, a4.determinant))
        for c in 0..<4 {
            #expect(near(w4.inverse[c], a4.inverse[c]))
            #expect(near(w4.transpose[c], a4.transpose[c]))
            #expect(near((w4 * w4)[c], (a4 * a4)[c]))
        }
        #expect(near(w4 * point, a4 * point))
        #expect(near(point * w4, point * a4))
        let w2 = Self.m2
        let a2 = simd.simd_double2x2(w2.columns.0, w2.columns.1)
        #expect(near(w2.determinant, a2.determinant))
        for c in 0..<2 {
            #expect(near(w2.inverse[c], a2.inverse[c]))
            #expect(near((w2 * w2)[c], (a2 * a2)[c]))
        }
        let w3 = Self.m3
        let a3 = simd.simd_double3x3(w3.columns.0, w3.columns.1, w3.columns.2)
        #expect(near(w3.determinant, a3.determinant))
        for c in 0..<3 {
            #expect(near(w3.inverse[c], a3.inverse[c]))
            #expect(near(w3.transpose[c], a3.transpose[c]))
            #expect(near((w3 * w3)[c], (a3 * a3)[c]))
        }
    }
    #endif
}
