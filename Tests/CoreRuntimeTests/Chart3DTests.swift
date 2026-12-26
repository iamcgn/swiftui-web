// 3D charts (Swift Charts, iOS 26): Chart3D's content, poses and projection.
//
// What the tests prove: points, rules and rectangles keep their x, y and z, and modifiers reach
// their marks; a surface plot samples its function over the other marks' x and z (or -1...1);
// the front pose shows x to the right and y up, the top pose shows z down the screen, and turning
// the azimuth a quarter turns x into depth; a perspective camera draws farther points smaller;
// and a chart of points and a surface paints on a Canvas.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless
import Charts

#if !os(WASI)
@Suite @MainActor struct Chart3DTests {
    private struct Sample: Identifiable { let id: Int; let x, y, z: Double }

    private func close(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 1e-9 }

    @Test func marksKeepTheirThreeValuesAndModifiers() {
        let chart = Chart3D {
            PointMark(x: .value("X", 1.0), y: .value("Y", 2.0), z: .value("Z", 3.0))
                .symbolSize(20)
                .metalness(0.5)
            RuleMark(x: .value("X", 4.0), y: .value("Y", 5.0), z: .value("Z", 6.0))
            RectangleMark(x: .value("X", "a"), y: .value("Y", 7.0), z: .value("Z", 8.0))
                .foregroundStyle(.red)
        }
        let marks = chart.marks
        #expect(marks.map(\.kind) == [.point, .rule, .rectangle])
        #expect(marks[0].symbolSize == 20)
        #expect(marks[0].metalness == 0.5)
        #expect(marks[1].z == .number(6))
        #expect(marks[2].x == .category("a"))
        #expect(marks[2].style != nil)
    }

    @Test func dataChartsMakeAMarkPerElement() {
        let samples = (0..<4).map { Sample(id: $0, x: Double($0), y: Double($0 * $0), z: 1) }
        let chart = Chart3D(samples) { PointMark(x: .value("X", $0.x), y: .value("Y", $0.y), z: .value("Z", $0.z)) }
        #expect(chart.marks.count == 4)
    }

    @Test func aSurfaceSamplesOverTheOtherMarksRanges() {
        let alone = Chart3D { SurfacePlot(x: "X", y: "Y", z: "Z") { x, z in x * z } }
        let axes = _Chart3DRenderer(marks: alone.marks, projector: _Chart3DProjection(pose: .default, perspective: false)).axes()
        #expect(axes.x == -1...1)
        #expect(axes.z == -1...1)
        #expect(axes.y == -1...1)

        let withPoints = Chart3D {
            PointMark(x: .value("X", 0.0), y: .value("Y", 0.0), z: .value("Z", 0.0))
            PointMark(x: .value("X", 2.0), y: .value("Y", 0.0), z: .value("Z", 3.0))
            SurfacePlot(x: "X", y: "Y", z: "Z") { x, z in x + z }
        }
        let spanned = _Chart3DRenderer(marks: withPoints.marks, projector: _Chart3DProjection(pose: .default, perspective: false)).axes()
        #expect(spanned.x == 0...2)
        #expect(spanned.y == 0...5)
    }

    @Test func posesTurnTheCube() {
        let front = _Chart3DProjection(pose: .front, perspective: false)
        let p = front.project((x: 0.5, y: 0.25, z: 0))
        #expect(close(p.x, 0.5) && close(p.y, 0.25))

        let top = _Chart3DProjection(pose: .top, perspective: false)
        let q = top.project((x: 0, y: 0, z: 0.5))
        #expect(close(q.x, 0) && close(q.y, -0.5))

        let quarter = _Chart3DProjection(pose: Chart3DPose(azimuth: .degrees(90), inclination: .zero), perspective: false)
        let r = quarter.project((x: 0.5, y: 0, z: 0))
        #expect(close(r.x, 0) && close(r.depth, -0.5))
        #expect(Chart3DPose.default.inclination.degrees > 0)
    }

    @Test func perspectiveDrawsFartherPointsSmaller() {
        let camera = _Chart3DProjection(pose: .front, perspective: true)
        let near = camera.project((x: 0.5, y: 0, z: -0.5))
        let far = camera.project((x: 0.5, y: 0, z: 0.5))
        #expect(near.x > far.x)
    }

    @Test func aChartPaintsOnItsCanvas() {
        let runtime = Runtime()
        runtime.textEngine = MetricsTextEngine()
        runtime.mount(Chart3D {
            PointMark(x: .value("X", 0.0), y: .value("Y", 0.0), z: .value("Z", 0.0))
            SurfacePlot(x: "X", y: "Y", z: "Z") { x, z in sin(x) * cos(z) }
                .foregroundStyle(.heightBased)
        }
        .chart3DPose(.default)
        .chart3DCameraProjection(.perspective)
        .frame(width: 300, height: 300))
        runtime.layout(in: CGSize(width: 300, height: 300))
        let fills = runtime.render(scale: 1).commands.filter { if case .fillPath = $0 { return true } else { return false } }
        #expect(fills.count >= 16 * 16)
    }
}
#endif
