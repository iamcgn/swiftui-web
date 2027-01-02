// The double-precision quaternions (WebSIMD's SIMDQuaternionDouble.swift): turns worked by hand,
// and on macOS the same answers as Apple's simd_quatd.
import Testing
import WebSIMD
#if canImport(simd)
import simd
#endif

@Suite struct SIMDQuaternionDoubleTests {
    private func near(_ x: Double, _ y: Double) -> Bool { Swift.abs(x - y) <= 1e-12 * Swift.max(1, Swift.abs(y)) }
    private func near(_ x: SIMD3<Double>, _ y: SIMD3<Double>) -> Bool { near(x.x, y.x) && near(x.y, y.y) && near(x.z, y.z) }
    private func near(_ x: SIMD4<Double>, _ y: SIMD4<Double>) -> Bool { near(x.x, y.x) && near(x.y, y.y) && near(x.z, y.z) && near(x.w, y.w) }

    @Test func turnsWorkByHand() {
        // A quarter turn about z takes x to y.
        let quarter = WebSIMD.simd_quatd(angle: Double.pi / 2, axis: SIMD3<Double>(0, 0, 2))
        #expect(near(quarter.act(SIMD3<Double>(1, 0, 0)), SIMD3<Double>(0, 1, 0)))
        #expect(near(quarter.angle, Double.pi / 2) && near(quarter.axis, SIMD3<Double>(0, 0, 1)))
        // Twice is a half turn; the matrix it makes does the same.
        let half = quarter * quarter
        #expect(near(half.act(SIMD3<Double>(1, 0, 0)), SIMD3<Double>(-1, 0, 0)))
        let m = WebSIMD.simd_matrix3x3(quarter)
        #expect(near(m * SIMD3<Double>(1, 0, 0), SIMD3<Double>(0, 1, 0)))
        // Back from the matrix, and the shortest turn between two directions.
        #expect(near(WebSIMD.simd_quatd(m).vector, quarter.vector))
        let between = WebSIMD.simd_quatd(from: SIMD3<Double>(1, 0, 0), to: SIMD3<Double>(0, 1, 0))
        #expect(near(between.vector, quarter.vector))
        // Halfway from no turn to a half turn is a quarter turn.
        let none = WebSIMD.simd_quatd(angle: 0, axis: SIMD3<Double>(0, 0, 1))
        #expect(near(WebSIMD.simd_slerp(none, half, 0.5).vector, quarter.vector))
        #expect(near((quarter * quarter.inverse).vector, SIMD4<Double>(0, 0, 0, 1)))
    }

    @Test func theFusedFastAndPreciseForms() {
        let fused = WebSIMD.simd_muladd(SIMD2<Double>(2, 3), SIMD2<Double>(4, 5), SIMD2<Double>(1, 1))
        #expect(fused == SIMD2<Double>(9, 16) && WebSIMD.simd_muladd(2.0, 4.0, 1.0) == 9)
        #expect(WebSIMD.simd_fast_length(SIMD2<Float>(3, 4)) == 5 && WebSIMD.simd_precise_normalize(SIMD2<Double>(0, 2)) == SIMD2<Double>(0, 1))
        #expect(WebSIMD.simd_fast_rsqrt(4.0) == 0.5 && WebSIMD.simd_precise_recip(SIMD2<Float>(2, 4)) == SIMD2<Float>(0.5, 0.25))
    }

    #if canImport(simd)
    @Test func theAnswersMatchApplesSimd() {
        let axis = SIMD3<Double>(1, -2, 0.5)
        let ours = WebSIMD.simd_quatd(angle: 0.7, axis: axis)
        let apples = simd.simd_quatd(angle: 0.7, axis: simd.simd_normalize(axis))
        #expect(near(ours.vector, apples.vector))
        let v = SIMD3<Double>(0.3, 2, -1)
        #expect(near(ours.act(v), apples.act(v)))
        let other = WebSIMD.simd_quatd(angle: -1.9, axis: SIMD3<Double>(0, 1, 1))
        let appleOther = simd.simd_quatd(angle: -1.9, axis: simd.simd_normalize(SIMD3<Double>(0, 1, 1)))
        #expect(near((ours * other).vector, (apples * appleOther).vector))
        #expect(near(WebSIMD.simd_slerp(ours, other, 0.3).vector, simd.simd_slerp(apples, appleOther, 0.3).vector))
        let ourMatrix = WebSIMD.simd_matrix4x4(ours), appleMatrix = simd.simd_matrix4x4(apples)
        #expect(near(ourMatrix.columns.0, appleMatrix.columns.0) && near(ourMatrix.columns.2, appleMatrix.columns.2))
        #expect(near(ours.angle, apples.angle) && near(ours.axis, apples.axis))
    }
    #endif
}
