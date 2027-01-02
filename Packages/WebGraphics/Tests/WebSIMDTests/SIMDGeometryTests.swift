// simd's geometric predicates and quaternion curves (WebSIMD's SIMDGeometry.swift): signs worked
// by hand, and on macOS the same values as Apple's simd.
import Testing
import WebSIMD
#if canImport(simd)
import simd
#endif

@Suite struct SIMDGeometryTests {
    private func near(_ x: Double, _ y: Double) -> Bool { Swift.abs(x - y) <= 1e-9 * Swift.max(1, Swift.abs(y)) }
    private func near(_ x: SIMD4<Double>, _ y: SIMD4<Double>) -> Bool { (0..<4).allSatisfy { near(x[$0], y[$0]) } }

    @Test func thePredicatesSignsWorkByHand() {
        let a = SIMD2<Double>(0, 0), b = SIMD2<Double>(1, 0), c = SIMD2<Double>(0, 1)
        // Counterclockwise is positive; inside the circle through them is positive.
        #expect(WebSIMD.simd_orient(b, c) == 1 && WebSIMD.simd_orient(a, b, c) == 1 && WebSIMD.simd_orient(a, c, b) == -1)
        #expect(WebSIMD.simd_incircle(SIMD2<Double>(0.3, 0.3), a, b, c) > 0 && WebSIMD.simd_incircle(SIMD2<Double>(2, 2), a, b, c) < 0)
        #expect(WebSIMD.simd_incircle(SIMD2<Double>(1, 1), a, b, c) == 0)
        let x = SIMD3<Double>(1, 0, 0), y = SIMD3<Double>(0, 1, 0), z = SIMD3<Double>(0, 0, 1)
        #expect(WebSIMD.simd_orient(x, y, z) == 1 && WebSIMD.simd_orient(y, x, z) == -1)
        // Measured from the last point, (x, y, z, 0) is positively oriented.
        let o = SIMD3<Double>(0, 0, 0)
        #expect(WebSIMD.simd_orient(x, y, z, o) == 1 && WebSIMD.simd_orient(y, x, z, o) == -1)
        #expect(WebSIMD.simd_insphere(SIMD3<Double>(0.25, 0.25, 0.25), x, y, z, o) > 0)
        #expect(WebSIMD.simd_insphere(SIMD3<Double>(3, 3, 3), x, y, z, o) < 0)
    }

    @Test func theCurvesEndAtTheirEnds() {
        let q1 = WebSIMD.simd_quatd(angle: 0.3, axis: SIMD3<Double>(0, 0, 1))
        let q2 = WebSIMD.simd_quatd(angle: 1.1, axis: SIMD3<Double>(0, 1, 1))
        let q0 = WebSIMD.simd_quatd(angle: -0.4, axis: SIMD3<Double>(1, 0, 0))
        let q3 = WebSIMD.simd_quatd(angle: 2, axis: SIMD3<Double>(1, 1, 0))
        #expect(near(WebSIMD.simd_spline(q0, q1, q2, q3, 0).vector, q1.vector) && near(WebSIMD.simd_spline(q0, q1, q2, q3, 1).vector, q2.vector))
        #expect(near(WebSIMD.simd_bezier(q0, q1, q2, q3, 0).vector, q0.vector) && near(WebSIMD.simd_bezier(q0, q1, q2, q3, 1).vector, q3.vector))
        // Bézier with every control point on one great circle stays on it.
        let turn = { (angle: Double) in WebSIMD.simd_quatd(angle: angle, axis: SIMD3<Double>(0, 0, 1)) }
        let mid = WebSIMD.simd_bezier(turn(0), turn(0.2), turn(0.4), turn(0.6), 0.5)
        #expect(near(mid.vector, turn(0.3).vector))
    }

    #if canImport(simd)
    @Test func theAnswersMatchApplesSimd() {
        var lines: [String] = []
        let a = SIMD2<Double>(0.2, -1), b = SIMD2<Double>(1.5, 0.3), c = SIMD2<Double>(-0.7, 2), p = SIMD2<Double>(0.1, 0.4)
        let pairs2: [(String, Double, Double)] = [
            ("orient 2", WebSIMD.simd_orient(a, b), simd.simd_orient(a, b)),
            ("orient 3 points", WebSIMD.simd_orient(a, b, c), simd.simd_orient(a, b, c)),
            ("incircle", WebSIMD.simd_incircle(p, a, b, c), simd.simd_incircle(p, a, b, c)),
        ]
        let x = SIMD3<Double>(0.2, -1, 0.5), y = SIMD3<Double>(1.5, 0.3, -0.2), z = SIMD3<Double>(-0.7, 2, 1), w = SIMD3<Double>(0.4, 0.1, -1.3)
        let q = SIMD3<Double>(0.1, 0.3, 0.05)
        let pairs3: [(String, Double, Double)] = [
            ("orient 3", WebSIMD.simd_orient(x, y, z), simd.simd_orient(x, y, z)),
            ("orient 4 points", WebSIMD.simd_orient(x, y, z, w), simd.simd_orient(x, y, z, w)),
            ("insphere", WebSIMD.simd_insphere(q, x, y, z, w), simd.simd_insphere(q, x, y, z, w)),
        ]
        for (name, ours, apples) in pairs2 + pairs3 where !near(ours, apples) { lines.append("SIMDGEO \(name) ours \(ours) Apple's \(apples)") }
        let angles: [Double] = [-0.4, 0.3, 1.1, 2]
        let axes: [SIMD3<Double>] = [SIMD3(1, 0, 0), SIMD3(0, 0, 1), SIMD3(0, 1, 1), SIMD3(1, 1, 0)]
        let ours = (0..<4).map { WebSIMD.simd_quatd(angle: angles[$0], axis: axes[$0]) }
        let apples = (0..<4).map { simd.simd_quatd(angle: angles[$0], axis: simd.simd_normalize(axes[$0])) }
        for t in [0.25, 0.5, 0.8] {
            let ourSpline = WebSIMD.simd_spline(ours[0], ours[1], ours[2], ours[3], t).vector
            let appleSpline = simd.simd_spline(apples[0], apples[1], apples[2], apples[3], t).vector
            if !near(ourSpline, appleSpline) { lines.append("SIMDGEO spline \(t) ours \(ourSpline) Apple's \(appleSpline)") }
            let ourBezier = WebSIMD.simd_bezier(ours[0], ours[1], ours[2], ours[3], t).vector
            let appleBezier = simd.simd_bezier(apples[0], apples[1], apples[2], apples[3], t).vector
            if !near(ourBezier, appleBezier) { lines.append("SIMDGEO bezier \(t) ours \(ourBezier) Apple's \(appleBezier)") }
        }
        for line in lines { print(line) }
        #expect(lines.isEmpty)
    }
    #endif
}
