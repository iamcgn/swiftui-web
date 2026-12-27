// Shared between the Apple harness and SwiftUIWeb: paths whose `description` GoldenGen records
// from real SwiftUI into Fixtures/Goldens/shape/paths.json, and PathGoldenTests compares with
// ours element by element (stroked outlines by bounding box only: SwiftUIWeb approximates them).
import SwiftUI

public struct PathRequest: Sendable {
    public enum Comparison: Sendable { case elements, bounds }
    public let name: String
    public let comparison: Comparison
    public let make: @MainActor @Sendable () -> Path

    public init(_ name: String, _ comparison: Comparison = .elements, make: @escaping @MainActor @Sendable () -> Path) {
        self.name = name
        self.comparison = comparison
        self.make = make
    }
}

public enum PathRequests {
    static let rect = CGRect(x: 0, y: 0, width: 100, height: 60)
    static let square = CGRect(x: 0, y: 0, width: 100, height: 100)

    static var triangle: Path {
        Path { p in p.move(to: .zero); p.addLine(to: CGPoint(x: 100, y: 0)); p.addLine(to: CGPoint(x: 50, y: 60)); p.closeSubpath() }
    }

    public static let all: [PathRequest] = [
        PathRequest("rect") { Rectangle().path(in: rect) },
        PathRequest("circle") { Circle().path(in: rect) },
        PathRequest("ellipse") { Ellipse().path(in: rect) },
        PathRequest("rounded-circular-12") { RoundedRectangle(cornerRadius: 12, style: .circular).path(in: rect) },
        PathRequest("rounded-continuous-12") { RoundedRectangle(cornerRadius: 12).path(in: rect) },
        PathRequest("rounded-continuous-size-20x8") { RoundedRectangle(cornerSize: CGSize(width: 20, height: 8)).path(in: rect) },
        PathRequest("rounded-circular-size-60x8") { RoundedRectangle(cornerSize: CGSize(width: 60, height: 8), style: .circular).path(in: rect) },
        PathRequest("rounded-continuous-20") { RoundedRectangle(cornerRadius: 20).path(in: rect) },
        PathRequest("rounded-continuous-25") { RoundedRectangle(cornerRadius: 25).path(in: rect) },
        PathRequest("rounded-continuous-40-clamped") { RoundedRectangle(cornerRadius: 40).path(in: rect) },
        PathRequest("rounded-continuous-100-in-2000x240") { RoundedRectangle(cornerRadius: 100).path(in: CGRect(x: 0, y: 0, width: 2000, height: 240)) },
        PathRequest("rounded-zero") { RoundedRectangle(cornerRadius: 0).path(in: rect) },
        PathRequest("rounded-offset-origin") { RoundedRectangle(cornerRadius: 8, style: .circular).path(in: CGRect(x: 10, y: 20, width: 50, height: 40)) },
        PathRequest("capsule") { Capsule().path(in: rect) },
        PathRequest("capsule-circular") { Capsule(style: .circular).path(in: rect) },
        PathRequest("capsule-tall") { Capsule().path(in: CGRect(x: 0, y: 0, width: 30, height: 80)) },
        PathRequest("uneven-circular") { UnevenRoundedRectangle(cornerRadii: .init(topLeading: 5, bottomLeading: 10, bottomTrailing: 15, topTrailing: 20), style: .circular).path(in: rect) },
        PathRequest("uneven-continuous") { UnevenRoundedRectangle(cornerRadii: .init(topLeading: 5, bottomLeading: 10, bottomTrailing: 15, topTrailing: 20)).path(in: rect) },
        PathRequest("uneven-shared-edge-22-18") { UnevenRoundedRectangle(cornerRadii: .init(topLeading: 22, bottomLeading: 18)).path(in: CGRect(x: 0, y: 0, width: 200, height: 60)) },
        PathRequest("uneven-oversized-20-90") { UnevenRoundedRectangle(cornerRadii: .init(topLeading: 20, topTrailing: 90), style: .circular).path(in: CGRect(x: 0, y: 0, width: 100, height: 300)) },
        PathRequest("uneven-oversized-50-70") { UnevenRoundedRectangle(cornerRadii: .init(topLeading: 50, topTrailing: 70)).path(in: CGRect(x: 0, y: 0, width: 100, height: 300)) },
        PathRequest("uneven-oversized-40-alone") { UnevenRoundedRectangle(cornerRadii: .init(topLeading: 40)).path(in: CGRect(x: 0, y: 0, width: 200, height: 60)) },
        PathRequest("uneven-all-40-in-60") { UnevenRoundedRectangle(cornerRadii: .init(topLeading: 40, bottomLeading: 40, bottomTrailing: 40, topTrailing: 40)).path(in: CGRect(x: 0, y: 0, width: 200, height: 60)) },
        PathRequest("inset-circle-5") { Circle().inset(by: 5).path(in: rect) },
        PathRequest("inset-rounded-5") { RoundedRectangle(cornerRadius: 12).inset(by: 5).path(in: rect) },
        PathRequest("inset-rounded-past-radius") { RoundedRectangle(cornerRadius: 12).inset(by: 20).path(in: rect) },
        PathRequest("inset-capsule-5") { Capsule().inset(by: 5).path(in: rect) },
        PathRequest("inset-uneven-5") { UnevenRoundedRectangle(cornerRadii: .init(topLeading: 5, bottomLeading: 10, bottomTrailing: 15, topTrailing: 20)).inset(by: 5).path(in: rect) },
        PathRequest("inset-rect-twice") { Rectangle().inset(by: 2).inset(by: 3).path(in: rect) },
        PathRequest("arc-0-90") { Path { $0.addArc(center: CGPoint(x: 50, y: 50), radius: 40, startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false) } },
        PathRequest("arc-0-120") { Path { $0.addArc(center: CGPoint(x: 50, y: 50), radius: 40, startAngle: .degrees(0), endAngle: .degrees(120), clockwise: false) } },
        PathRequest("arc-0-30") { Path { $0.addArc(center: CGPoint(x: 50, y: 50), radius: 40, startAngle: .degrees(0), endAngle: .degrees(30), clockwise: false) } },
        PathRequest("arc-0-450") { Path { $0.addArc(center: CGPoint(x: 50, y: 50), radius: 40, startAngle: .degrees(0), endAngle: .degrees(450), clockwise: false) } },
        PathRequest("arc-0-minus90") { Path { $0.addArc(center: CGPoint(x: 50, y: 50), radius: 40, startAngle: .degrees(0), endAngle: .degrees(-90), clockwise: false) } },
        PathRequest("arc-0-360") { Path { $0.addArc(center: CGPoint(x: 50, y: 50), radius: 40, startAngle: .degrees(0), endAngle: .degrees(360), clockwise: false) } },
        PathRequest("arc-0-minus360") { Path { $0.addArc(center: CGPoint(x: 50, y: 50), radius: 40, startAngle: .degrees(0), endAngle: .degrees(-360), clockwise: false) } },
        PathRequest("arc-0-0") { Path { $0.addArc(center: CGPoint(x: 50, y: 50), radius: 40, startAngle: .degrees(0), endAngle: .degrees(0), clockwise: false) } },
        PathRequest("arc-cw-0-minus90") { Path { $0.addArc(center: CGPoint(x: 50, y: 50), radius: 40, startAngle: .degrees(0), endAngle: .degrees(-90), clockwise: true) } },
        PathRequest("arc-cw-0-45") { Path { $0.addArc(center: CGPoint(x: 50, y: 50), radius: 40, startAngle: .degrees(0), endAngle: .degrees(45), clockwise: true) } },
        PathRequest("arc-cw-0-360") { Path { $0.addArc(center: CGPoint(x: 50, y: 50), radius: 40, startAngle: .degrees(0), endAngle: .degrees(360), clockwise: true) } },
        PathRequest("arc-cw-0-720") { Path { $0.addArc(center: CGPoint(x: 50, y: 50), radius: 40, startAngle: .degrees(0), endAngle: .degrees(720), clockwise: true) } },
        PathRequest("arc-cw-minus90-0") { Path { $0.addArc(center: CGPoint(x: 50, y: 50), radius: 40, startAngle: .degrees(-90), endAngle: .degrees(0), clockwise: true) } },
        PathRequest("arc-after-move") { Path { $0.move(to: .zero); $0.addArc(center: CGPoint(x: 50, y: 30), radius: 20, startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false) } },
        PathRequest("arc-transform") { Path { $0.addArc(center: CGPoint(x: 50, y: 50), radius: 40, startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false, transform: CGAffineTransform(scaleX: 2, y: 1)) } },
        PathRequest("relative-arc-190") { Path { $0.addRelativeArc(center: CGPoint(x: 50, y: 50), radius: 40, startAngle: .degrees(0), delta: .degrees(190)) } },
        PathRequest("relative-arc-minus360") { Path { $0.addRelativeArc(center: CGPoint(x: 50, y: 50), radius: 40, startAngle: .degrees(0), delta: .degrees(-360)) } },
        PathRequest("relative-arc-0") { Path { $0.addRelativeArc(center: CGPoint(x: 50, y: 50), radius: 40, startAngle: .degrees(0), delta: .degrees(0)) } },
        PathRequest("lines") { Path { $0.addLines([CGPoint(x: 0, y: 0), CGPoint(x: 10, y: 10), CGPoint(x: 20, y: 0)]) } },
        PathRequest("rect-transform") { Path { $0.addRect(CGRect(x: 0, y: 0, width: 10, height: 10), transform: CGAffineTransform(translationX: 5, y: 5)) } },
        PathRequest("line-after-close") { Path { $0.move(to: .zero); $0.addLine(to: CGPoint(x: 10, y: 0)); $0.closeSubpath(); $0.addLine(to: CGPoint(x: 0, y: 10)) } },
        PathRequest("quad-and-cubic") { Path { $0.move(to: .zero); $0.addQuadCurve(to: CGPoint(x: 100, y: 0), control: CGPoint(x: 50, y: 60)); $0.addCurve(to: CGPoint(x: 0, y: 60), control1: CGPoint(x: 100, y: 60), control2: CGPoint(x: 0, y: 0)) } },
        PathRequest("parsed") { Path("0 0 m 50 60 100 0 q 100 60 0 0 0 60 c h") ?? Path() },
        PathRequest("trim-rect-0.1-0.6") { Rectangle().path(in: rect).trimmedPath(from: 0.1, to: 0.6) },
        PathRequest("trim-rect-0-1") { Rectangle().path(in: rect).trimmedPath(from: 0, to: 1) },
        PathRequest("trim-rect-0-0.999") { Rectangle().path(in: rect).trimmedPath(from: 0, to: 0.999) },
        PathRequest("trim-rect-out-of-range") { Rectangle().path(in: rect).trimmedPath(from: -0.5, to: 1.5) },
        PathRequest("trim-triangle-0.25-0.75") { triangle.trimmedPath(from: 0.25, to: 0.75) },
        PathRequest("trim-circle-0-0.5") { Circle().path(in: rect).trimmedPath(from: 0, to: 0.5) },
        PathRequest("trim-two-subpaths") { Path { $0.addRect(CGRect(x: 0, y: 0, width: 10, height: 10)); $0.addRect(CGRect(x: 20, y: 0, width: 10, height: 10)) }.trimmedPath(from: 0.25, to: 0.75) },
        PathRequest("trim-shape") { Rectangle().trim(from: 0.25, to: 0.5).path(in: rect) },
        PathRequest("trim-circle-0.2-0.8", .bounds) { Circle().path(in: square).trimmedPath(from: 0.2, to: 0.8) },
        PathRequest("offset-shape") { Rectangle().offset(x: 10, y: 5).path(in: rect) },
        PathRequest("scale-shape-0.5") { Rectangle().scale(0.5).path(in: rect) },
        PathRequest("scale-shape-anchor") { Rectangle().scale(x: 0.5, y: 0.5, anchor: .topLeading).path(in: rect) },
        PathRequest("rotation-90") { Rectangle().rotation(.degrees(90)).path(in: rect) },
        PathRequest("rotation-30-anchor") { Rectangle().rotation(.degrees(30), anchor: .bottomTrailing).path(in: rect) },
        PathRequest("transform-shape") { Rectangle().transform(CGAffineTransform(a: 1, b: 0, c: 0.5, d: 1, tx: 0, ty: 0)).path(in: rect) },
        PathRequest("size-shape") { Rectangle().size(width: 40, height: 20).path(in: rect) },
        PathRequest("any-shape") { AnyShape(Circle()).path(in: rect) },
        PathRequest("stroked-triangle-4", .bounds) { triangle.strokedPath(StrokeStyle(lineWidth: 4)) },
        PathRequest("stroked-triangle-round", .bounds) { triangle.strokedPath(StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round)) },
        PathRequest("stroked-line-square", .bounds) { Path { $0.move(to: .zero); $0.addLine(to: CGPoint(x: 50, y: 0)) }.strokedPath(StrokeStyle(lineWidth: 2, lineCap: .square)) },
        PathRequest("stroked-circle", .bounds) { Circle().path(in: CGRect(x: 0, y: 0, width: 40, height: 40)).strokedPath(StrokeStyle(lineWidth: 4)) },
        PathRequest("stroked-shape", .bounds) { Rectangle().stroke(lineWidth: 2).path(in: rect) },
        // ButtonBorderShape as a shape.
        PathRequest("border-automatic") { ButtonBorderShape.automatic.path(in: rect) },
        PathRequest("border-automatic-60x22") { ButtonBorderShape.automatic.path(in: CGRect(x: 0, y: 0, width: 60, height: 22)) },
        PathRequest("border-automatic-200x120") { ButtonBorderShape.automatic.path(in: CGRect(x: 0, y: 0, width: 200, height: 120)) },
        PathRequest("border-automatic-12x12") { ButtonBorderShape.automatic.path(in: CGRect(x: 0, y: 0, width: 12, height: 12)) },
        PathRequest("border-rounded") { ButtonBorderShape.roundedRectangle.path(in: rect) },
        PathRequest("border-rounded-60x22") { ButtonBorderShape.roundedRectangle.path(in: CGRect(x: 0, y: 0, width: 60, height: 22)) },
        PathRequest("border-rounded-radius-12") { ButtonBorderShape.roundedRectangle(radius: 12).path(in: rect) },
        PathRequest("border-rounded-radius-40") { ButtonBorderShape.roundedRectangle(radius: 40).path(in: rect) },
        PathRequest("border-capsule") { ButtonBorderShape.capsule.path(in: rect) },
        PathRequest("border-circle") { ButtonBorderShape.circle.path(in: rect) },
        PathRequest("border-circle-tall") { ButtonBorderShape.circle.path(in: CGRect(x: 0, y: 0, width: 30, height: 80)) },
        PathRequest("border-automatic-inset-3") { ButtonBorderShape.automatic.inset(by: 3).path(in: rect) },
        PathRequest("border-capsule-inset-3") { ButtonBorderShape.capsule.inset(by: 3).path(in: rect) },
        // Arcs between two tangents, and the other element forms with a transform.
        PathRequest("tangent-right-angle") { Path { $0.move(to: .zero); $0.addArc(tangent1End: CGPoint(x: 100, y: 0), tangent2End: CGPoint(x: 100, y: 60), radius: 20) } },
        PathRequest("tangent-left-turn") { Path { $0.move(to: CGPoint(x: 0, y: 60)); $0.addArc(tangent1End: CGPoint(x: 100, y: 60), tangent2End: CGPoint(x: 100, y: 0), radius: 20) } },
        PathRequest("tangent-acute") { Path { $0.move(to: .zero); $0.addArc(tangent1End: CGPoint(x: 100, y: 0), tangent2End: CGPoint(x: 40, y: 40), radius: 10) } },
        PathRequest("tangent-obtuse") { Path { $0.move(to: .zero); $0.addArc(tangent1End: CGPoint(x: 60, y: 0), tangent2End: CGPoint(x: 100, y: 30), radius: 15) } },
        PathRequest("tangent-radius-past-the-lines") { Path { $0.move(to: .zero); $0.addArc(tangent1End: CGPoint(x: 20, y: 0), tangent2End: CGPoint(x: 20, y: 20), radius: 50) } },
        PathRequest("tangent-collinear") { Path { $0.move(to: .zero); $0.addArc(tangent1End: CGPoint(x: 50, y: 0), tangent2End: CGPoint(x: 100, y: 0), radius: 10) } },
        PathRequest("tangent-back-on-itself") { Path { $0.move(to: .zero); $0.addArc(tangent1End: CGPoint(x: 50, y: 0), tangent2End: CGPoint(x: 10, y: 0), radius: 10) } },
        PathRequest("tangent-zero-radius") { Path { $0.move(to: .zero); $0.addArc(tangent1End: CGPoint(x: 100, y: 0), tangent2End: CGPoint(x: 100, y: 60), radius: 0) } },
        PathRequest("tangent-no-current-point") { Path { $0.addArc(tangent1End: CGPoint(x: 100, y: 0), tangent2End: CGPoint(x: 100, y: 60), radius: 20) } },
        PathRequest("tangent-start-at-the-corner") { Path { $0.move(to: CGPoint(x: 100, y: 0)); $0.addArc(tangent1End: CGPoint(x: 100, y: 0), tangent2End: CGPoint(x: 100, y: 60), radius: 20) } },
        PathRequest("tangent-transform") { Path { $0.move(to: .zero); $0.addArc(tangent1End: CGPoint(x: 100, y: 0), tangent2End: CGPoint(x: 100, y: 60), radius: 20, transform: CGAffineTransform(scaleX: 0.5, y: 1).translatedBy(x: 10, y: 5)) } },
        PathRequest("tangent-then-line") { Path { $0.move(to: .zero); $0.addArc(tangent1End: CGPoint(x: 100, y: 0), tangent2End: CGPoint(x: 100, y: 60), radius: 20); $0.addLine(to: CGPoint(x: 100, y: 60)); $0.addArc(tangent1End: CGPoint(x: 0, y: 60), tangent2End: .zero, radius: 30) } },
        PathRequest("quad-without-a-start") { Path { $0.addQuadCurve(to: CGPoint(x: 100, y: 0), control: CGPoint(x: 50, y: 60)) } },
        PathRequest("curve-without-a-start") { Path { $0.addCurve(to: CGPoint(x: 0, y: 60), control1: CGPoint(x: 100, y: 60), control2: CGPoint(x: 50, y: 0)) } },
        PathRequest("line-without-a-start") { Path { $0.addLine(to: CGPoint(x: 10, y: 10)); $0.addLine(to: CGPoint(x: 20, y: 0)) } },
        PathRequest("ellipse-transform") { Path { $0.addEllipse(in: CGRect(x: 0, y: 0, width: 40, height: 20), transform: CGAffineTransform(rotationAngle: .pi / 2)) } },
        PathRequest("rounded-rect-transform") { Path { $0.addRoundedRect(in: CGRect(x: 0, y: 0, width: 40, height: 20), cornerSize: CGSize(width: 6, height: 6), style: .circular, transform: CGAffineTransform(translationX: 10, y: 20)) } },
        PathRequest("rects-transform") { Path { $0.addRects([CGRect(x: 0, y: 0, width: 10, height: 10), CGRect(x: 20, y: 0, width: 10, height: 5)], transform: CGAffineTransform(scaleX: 2, y: 2)) } },
        PathRequest("lines-after-move") { Path { $0.move(to: CGPoint(x: 5, y: 5)); $0.addLines([CGPoint(x: 0, y: 0), CGPoint(x: 10, y: 10)]) } },
        PathRequest("lines-empty") { Path { $0.move(to: CGPoint(x: 5, y: 5)); $0.addLines([]) } },
        PathRequest("path-in-path-transform") { Path { $0.move(to: .zero); $0.addLine(to: CGPoint(x: 10, y: 0)); $0.addPath(triangle, transform: CGAffineTransform(translationX: 0, y: 20)); $0.addLine(to: CGPoint(x: 5, y: 5)) } },
        PathRequest("offset-by") { triangle.offsetBy(dx: 10, dy: -5) },
        PathRequest("applying-scale") { Circle().path(in: rect).applying(CGAffineTransform(scaleX: 0.5, y: 2)) },
        PathRequest("ellipse-init") { Path(ellipseIn: CGRect(x: 10, y: 10, width: 40, height: 20)) },
        PathRequest("rounded-rect-init-circular") { Path(roundedRect: CGRect(x: 0, y: 0, width: 40, height: 20), cornerRadius: 6, style: .circular) },
        PathRequest("rounded-rect-init-radii") { Path(roundedRect: CGRect(x: 0, y: 0, width: 60, height: 40), cornerRadii: RectangleCornerRadii(topLeading: 4, bottomLeading: 8, bottomTrailing: 12, topTrailing: 0), style: .circular) },
        PathRequest("close-twice") { Path { $0.move(to: .zero); $0.addLine(to: CGPoint(x: 10, y: 0)); $0.closeSubpath(); $0.closeSubpath() } },
        PathRequest("move-twice") { Path { $0.move(to: .zero); $0.move(to: CGPoint(x: 10, y: 0)); $0.addLine(to: CGPoint(x: 20, y: 0)) } },
        PathRequest("move-only") { Path { $0.move(to: CGPoint(x: 10, y: 0)) } },
        PathRequest("arc-after-close") { Path { $0.move(to: .zero); $0.addLine(to: CGPoint(x: 10, y: 0)); $0.closeSubpath(); $0.addArc(center: CGPoint(x: 50, y: 30), radius: 20, startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false) } },
        PathRequest("ellipse-after-line") { Path { $0.move(to: .zero); $0.addLine(to: CGPoint(x: 10, y: 0)); $0.addEllipse(in: CGRect(x: 0, y: 0, width: 20, height: 10)); $0.addLine(to: CGPoint(x: 5, y: 5)) } },
        PathRequest("rect-then-line") { Path { $0.addRect(CGRect(x: 10, y: 10, width: 20, height: 10)); $0.addLine(to: CGPoint(x: 0, y: 0)) } },
    ]
}
