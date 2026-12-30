// The paths of SwiftUI's shapes and path builders, element by element: each case was asked of
// SwiftUI itself (`Shape.path(in:)`, `Path` builders, trims, insets, transforms and
// `strokedPath`, macOS 27.0.1, 2026-12-29) and ours gives the same elements. Two trims differ in
// the third decimal's neighbourhood (arc length along curves) and are held to 0.06 pt.
import Testing
import Foundation
import SwiftUI
import SwiftUIWebCore

#if !os(WASI)
@MainActor private func shapePathCases() -> [(String, Path)] {
    let r = CGRect(x: 0, y: 0, width: 100, height: 60)
    var out: [(String, Path)] = []
    out.append(("rr10", RoundedRectangle(cornerRadius: 10, style: .circular).path(in: r)))
    out.append(("rr10c", RoundedRectangle(cornerRadius: 10, style: .continuous).path(in: r)))
    out.append(("rr40", RoundedRectangle(cornerRadius: 40, style: .circular).path(in: r)))
    out.append(("rr40c", RoundedRectangle(cornerRadius: 40, style: .continuous).path(in: r)))
    out.append(("rr25c", RoundedRectangle(cornerRadius: 25, style: .continuous).path(in: r)))
    out.append(("rrSize", RoundedRectangle(cornerSize: CGSize(width: 20, height: 8), style: .circular).path(in: r)))
    out.append(("rrSizec", RoundedRectangle(cornerSize: CGSize(width: 20, height: 8), style: .continuous).path(in: r)))
    out.append(("capsule", Capsule(style: .circular).path(in: r)))
    out.append(("capsulec", Capsule(style: .continuous).path(in: r)))
    out.append(("capsuleTall", Capsule().path(in: CGRect(x: 0, y: 0, width: 40, height: 90))))
    out.append(("ellipse", Ellipse().path(in: r)))
    out.append(("circle", Circle().path(in: r)))
    out.append(("rect", Rectangle().path(in: r)))
    out.append(("uneven", UnevenRoundedRectangle(topLeadingRadius: 5, bottomLeadingRadius: 10, bottomTrailingRadius: 20, topTrailingRadius: 30, style: .circular).path(in: r)))
    out.append(("unevenc", UnevenRoundedRectangle(topLeadingRadius: 5, bottomLeadingRadius: 10, bottomTrailingRadius: 20, topTrailingRadius: 30, style: .continuous).path(in: r)))
    out.append(("unevenBig", UnevenRoundedRectangle(topLeadingRadius: 50, bottomLeadingRadius: 40, bottomTrailingRadius: 0, topTrailingRadius: 70, style: .circular).path(in: r)))
    out.append(("pathRR", Path(roundedRect: r, cornerRadius: 12)))
    out.append(("pathRRc", Path(roundedRect: r, cornerRadius: 12, style: .continuous)))
    out.append(("pathRRsize", Path(roundedRect: r, cornerSize: CGSize(width: 30, height: 10))))
    out.append(("pathEllipse", Path(ellipseIn: r)))
    out.append(("arc", Path { $0.addArc(center: CGPoint(x: 50, y: 30), radius: 20, startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false) }))
    out.append(("arcCW", Path { $0.addArc(center: CGPoint(x: 50, y: 30), radius: 20, startAngle: .degrees(0), endAngle: .degrees(90), clockwise: true) }))
    out.append(("arcBig", Path { $0.addArc(center: CGPoint(x: 50, y: 30), radius: 20, startAngle: .degrees(-30), endAngle: .degrees(250), clockwise: false) }))
    out.append(("arcFull", Path { $0.addArc(center: CGPoint(x: 50, y: 30), radius: 20, startAngle: .degrees(0), endAngle: .degrees(360), clockwise: false) }))
    out.append(("arcAfterMove", Path { $0.move(to: CGPoint(x: 0, y: 0)); $0.addArc(center: CGPoint(x: 50, y: 30), radius: 20, startAngle: .degrees(45), endAngle: .degrees(135), clockwise: false) }))
    out.append(("relArc", Path { $0.addRelativeArc(center: CGPoint(x: 50, y: 30), radius: 20, startAngle: .degrees(10), delta: .degrees(200)) }))
    out.append(("relArcNeg", Path { $0.addRelativeArc(center: CGPoint(x: 50, y: 30), radius: 20, startAngle: .degrees(10), delta: .degrees(-100)) }))
    out.append(("tangent", Path { $0.move(to: CGPoint(x: 0, y: 0)); $0.addArc(tangent1End: CGPoint(x: 60, y: 0), tangent2End: CGPoint(x: 60, y: 50), radius: 15) }))
    out.append(("tangentObtuse", Path { $0.move(to: CGPoint(x: 0, y: 0)); $0.addArc(tangent1End: CGPoint(x: 60, y: 0), tangent2End: CGPoint(x: 90, y: 20), radius: 15) }))
    out.append(("quad", Path { $0.move(to: CGPoint(x: 0, y: 0)); $0.addQuadCurve(to: CGPoint(x: 80, y: 40), control: CGPoint(x: 40, y: 80)) }))
    out.append(("lines", Path { $0.addLines([CGPoint(x: 1, y: 2), CGPoint(x: 30, y: 4), CGPoint(x: 20, y: 40)]); $0.closeSubpath() }))
    out.append(("rects", Path { $0.addRects([CGRect(x: 0, y: 0, width: 10, height: 10), CGRect(x: 20, y: 5, width: 10, height: 30)]) }))
    out.append(("trimCircle", Circle().trim(from: 0.1, to: 0.6).path(in: r)))
    out.append(("trimRect", Rectangle().trim(from: 0.2, to: 0.7).path(in: r)))
    out.append(("trimRR", RoundedRectangle(cornerRadius: 10).trim(from: 0.05, to: 0.5).path(in: r)))
    out.append(("trimLine", Path { $0.move(to: .zero); $0.addLine(to: CGPoint(x: 100, y: 0)); $0.addLine(to: CGPoint(x: 100, y: 50)) }.trimmedPath(from: 0.25, to: 0.9)))
    out.append(("inset", Rectangle().inset(by: 5).path(in: r)))
    out.append(("insetRR", RoundedRectangle(cornerRadius: 10).inset(by: 4).path(in: r)))
    out.append(("insetCircle", Circle().inset(by: 4).path(in: r)))
    out.append(("insetCapsule", Capsule().inset(by: 4).path(in: r)))
    out.append(("insetEllipse", Ellipse().inset(by: 4).path(in: r)))
    out.append(("offset", Rectangle().offset(x: 3, y: 4).path(in: r)))
    out.append(("rotation", Rectangle().rotation(.degrees(30)).path(in: r)))
    out.append(("rotationAnchor", Rectangle().rotation(.degrees(30), anchor: .topLeading).path(in: r)))
    out.append(("scale", Rectangle().scale(0.5).path(in: r)))
    out.append(("scaleXY", Rectangle().scale(x: 0.5, y: 2, anchor: .bottomTrailing).path(in: r)))
    out.append(("size", Rectangle().size(width: 30, height: 20).path(in: r)))
    out.append(("transform", Rectangle().transform(CGAffineTransform(a: 1, b: 0.5, c: 0, d: 1, tx: 5, ty: 6)).path(in: r)))
    out.append(("stroked", Path { $0.move(to: CGPoint(x: 10, y: 10)); $0.addLine(to: CGPoint(x: 60, y: 10)) }.strokedPath(StrokeStyle(lineWidth: 6))))
    out.append(("strokedRound", Path { $0.move(to: CGPoint(x: 10, y: 10)); $0.addLine(to: CGPoint(x: 60, y: 10)) }.strokedPath(StrokeStyle(lineWidth: 6, lineCap: .round))))
    out.append(("strokedSquare", Path { $0.move(to: CGPoint(x: 10, y: 10)); $0.addLine(to: CGPoint(x: 60, y: 10)) }.strokedPath(StrokeStyle(lineWidth: 6, lineCap: .square))))
    out.append(("strokedMiter", Path { $0.move(to: CGPoint(x: 10, y: 10)); $0.addLine(to: CGPoint(x: 60, y: 10)); $0.addLine(to: CGPoint(x: 60, y: 50)) }.strokedPath(StrokeStyle(lineWidth: 6))))
    out.append(("strokedBevel", Path { $0.move(to: CGPoint(x: 10, y: 10)); $0.addLine(to: CGPoint(x: 60, y: 10)); $0.addLine(to: CGPoint(x: 60, y: 50)) }.strokedPath(StrokeStyle(lineWidth: 6, lineJoin: .bevel))))
    out.append(("strokedDash", Path { $0.move(to: CGPoint(x: 10, y: 10)); $0.addLine(to: CGPoint(x: 60, y: 10)) }.strokedPath(StrokeStyle(lineWidth: 2, dash: [8, 4], dashPhase: 3))))
    out.append(("applying", Path(r).applying(CGAffineTransform(rotationAngle: 0.5))))
    out.append(("offsetBy", Path(r).offsetBy(dx: 5, dy: -3)))
    return out
}
private func describeShapePath(_ p: Path) -> String {
    func f(_ v: CGFloat) -> String { String(format: "%.3f", Double(v) + 0.0) .replacingOccurrences(of: "-0.000", with: "0.000") }
    var out: [String] = []
    p.forEach { e in
        switch e {
        case .move(let to): out.append("m \(f(to.x)) \(f(to.y))")
        case .line(let to): out.append("l \(f(to.x)) \(f(to.y))")
        case .curve(let to, let c1, let c2): out.append("c \(f(to.x)) \(f(to.y)) \(f(c1.x)) \(f(c1.y)) \(f(c2.x)) \(f(c2.y))")
        case .quadCurve(let to, let c): out.append("q \(f(to.x)) \(f(to.y)) \(f(c.x)) \(f(c.y))")
        case .closeSubpath: out.append("h")
        }
    }
    let b = p.boundingRect
    return "bounds \(f(b.minX)) \(f(b.minY)) \(f(b.width)) \(f(b.height)) | " + out.joined(separator: " ; ")
}

private let swiftUIShapePaths: [String: String] = [
    "rr10": "bounds 0.000 0.000 100.000 60.000 | m 100.000 30.000 ; l 100.000 50.000 ; c 90.000 60.000 100.000 55.523 95.523 60.000 ; l 10.000 60.000 ; c 0.000 50.000 4.477 60.000 0.000 55.523 ; l 0.000 10.000 ; c 10.000 0.000 0.000 4.477 4.477 0.000 ; l 90.000 0.000 ; c 100.000 10.000 95.523 0.000 100.000 4.477 ; h",
    "rr10c": "bounds 0.000 0.000 100.000 60.000 | m 100.000 30.000 ; l 100.000 44.713 ; c 99.251 53.685 100.000 49.115 100.000 51.316 ; c 93.685 59.251 98.309 56.272 96.272 58.309 ; c 84.713 60.000 91.316 60.000 89.115 60.000 ; l 15.287 60.000 ; c 6.315 59.251 10.885 60.000 8.684 60.000 ; c 0.749 53.685 3.728 58.309 1.691 56.272 ; c 0.000 44.713 0.000 51.316 0.000 49.115 ; l 0.000 15.287 ; c 0.749 6.315 0.000 10.885 0.000 8.684 ; c 6.315 0.749 1.691 3.728 3.728 1.691 ; c 15.287 0.000 8.684 0.000 10.885 0.000 ; l 84.713 0.000 ; c 93.685 0.749 89.115 0.000 91.316 0.000 ; c 99.251 6.315 96.272 1.691 98.309 3.728 ; c 100.000 15.287 100.000 8.684 100.000 10.885 ; h",
    "rr40": "bounds 0.000 0.000 100.000 60.000 | m 100.000 30.000 ; l 100.000 30.000 ; c 70.000 60.000 100.000 46.569 86.569 60.000 ; l 30.000 60.000 ; c 0.000 30.000 13.431 60.000 0.000 46.569 ; l 0.000 30.000 ; c 30.000 0.000 0.000 13.431 13.431 0.000 ; l 70.000 0.000 ; c 100.000 30.000 86.569 0.000 100.000 13.431 ; h",
    "rr40c": "bounds 0.000 0.000 100.000 60.000 | m 100.000 30.000 ; l 100.000 30.000 ; c 97.753 41.055 100.000 31.200 100.000 35.400 ; c 81.055 57.753 94.928 48.815 88.815 54.928 ; c 54.140 60.000 73.948 60.000 67.345 60.000 ; l 45.860 60.000 ; c 18.945 57.753 32.655 60.000 26.052 60.000 ; c 2.247 41.055 11.185 54.928 5.072 48.815 ; c 0.000 30.000 0.000 35.400 0.000 31.200 ; l 0.000 30.000 ; c 2.247 18.945 0.000 28.800 0.000 24.600 ; c 18.945 2.247 5.072 11.185 11.185 5.072 ; c 45.860 0.000 26.052 0.000 32.655 0.000 ; l 54.140 0.000 ; c 81.055 2.247 67.345 0.000 73.948 0.000 ; c 97.753 18.945 88.815 5.072 94.928 11.185 ; c 100.000 30.000 100.000 24.600 100.000 28.800 ; h",
    "rr25c": "bounds 0.000 0.000 100.000 60.000 | m 100.000 30.000 ; l 100.000 30.000 ; c 98.127 44.213 100.000 34.785 100.000 39.042 ; c 84.213 58.127 95.773 50.679 90.679 55.773 ; c 61.783 60.000 78.290 60.000 72.788 60.000 ; l 38.217 60.000 ; c 15.787 58.127 27.212 60.000 21.710 60.000 ; c 1.873 44.213 9.321 55.773 4.227 50.679 ; c 0.000 30.000 0.000 39.042 0.000 34.785 ; l 0.000 30.000 ; c 1.873 15.787 0.000 25.215 0.000 20.958 ; c 15.787 1.873 4.227 9.321 9.321 4.227 ; c 38.217 0.000 21.710 0.000 27.212 0.000 ; l 61.783 0.000 ; c 84.213 1.873 72.788 0.000 78.290 0.000 ; c 98.127 15.787 90.679 4.227 95.773 9.321 ; c 100.000 30.000 100.000 20.958 100.000 25.215 ; h",
    "rrSize": "bounds 0.000 0.000 100.000 60.000 | m 100.000 30.000 ; l 100.000 52.000 ; c 80.000 60.000 100.000 56.418 91.046 60.000 ; l 20.000 60.000 ; c 0.000 52.000 8.954 60.000 0.000 56.418 ; l 0.000 8.000 ; c 20.000 0.000 0.000 3.582 8.954 0.000 ; l 80.000 0.000 ; c 100.000 8.000 91.046 0.000 100.000 3.582 ; h",
    "rrSizec": "bounds 0.000 0.000 100.000 60.000 | m 100.000 30.000 ; l 100.000 47.771 ; c 98.502 54.948 100.000 51.292 100.000 53.053 ; c 87.370 59.401 96.619 57.017 92.544 58.648 ; c 69.427 60.000 82.632 60.000 78.230 60.000 ; l 30.573 60.000 ; c 12.630 59.401 21.770 60.000 17.368 60.000 ; c 1.498 54.948 7.456 58.648 3.381 57.017 ; c 0.000 47.771 0.000 53.053 0.000 51.292 ; l 0.000 12.229 ; c 1.498 5.052 0.000 8.708 0.000 6.947 ; c 12.630 0.599 3.381 2.983 7.456 1.352 ; c 30.573 0.000 17.368 0.000 21.770 0.000 ; l 69.427 0.000 ; c 87.370 0.599 78.230 0.000 82.632 0.000 ; c 98.502 5.052 92.544 1.352 96.619 2.983 ; c 100.000 12.229 100.000 6.947 100.000 8.708 ; h",
    "capsule": "bounds 0.000 0.000 100.000 60.000 | m 100.000 30.000 ; l 100.000 30.000 ; c 70.000 60.000 100.000 46.569 86.569 60.000 ; l 30.000 60.000 ; c 0.000 30.000 13.431 60.000 0.000 46.569 ; l 0.000 30.000 ; c 30.000 0.000 0.000 13.431 13.431 0.000 ; l 70.000 0.000 ; c 100.000 30.000 86.569 0.000 100.000 13.431 ; h",
    "capsulec": "bounds 0.000 0.000 100.000 60.000 | m 100.000 30.000 ; l 100.000 30.000 ; c 97.753 41.055 100.000 31.200 100.000 35.400 ; c 81.055 57.753 94.928 48.815 88.815 54.928 ; c 54.140 60.000 73.948 60.000 67.345 60.000 ; l 45.860 60.000 ; c 18.945 57.753 32.655 60.000 26.052 60.000 ; c 2.247 41.055 11.185 54.928 5.072 48.815 ; c 0.000 30.000 0.000 35.400 0.000 31.200 ; l 0.000 30.000 ; c 2.247 18.945 0.000 28.800 0.000 24.600 ; c 18.945 2.247 5.072 11.185 11.185 5.072 ; c 45.860 0.000 26.052 0.000 32.655 0.000 ; l 54.140 0.000 ; c 81.055 2.247 67.345 0.000 73.948 0.000 ; c 97.753 18.945 88.815 5.072 94.928 11.185 ; c 100.000 30.000 100.000 24.600 100.000 28.800 ; h",
    "capsuleTall": "bounds 0.000 0.000 40.000 90.000 | m 40.000 45.000 ; l 40.000 59.427 ; c 38.502 77.370 40.000 68.230 40.000 72.632 ; c 27.370 88.502 36.619 82.544 32.544 86.619 ; c 20.000 90.000 23.600 90.000 20.800 90.000 ; l 20.000 90.000 ; c 12.630 88.502 19.200 90.000 16.400 90.000 ; c 1.498 77.370 7.456 86.619 3.381 82.544 ; c 0.000 59.427 0.000 72.632 0.000 68.230 ; l 0.000 30.573 ; c 1.498 12.630 0.000 21.770 0.000 17.368 ; c 12.630 1.498 3.381 7.456 7.456 3.381 ; c 20.000 0.000 16.400 0.000 19.200 0.000 ; l 20.000 0.000 ; c 27.370 1.498 20.800 0.000 23.600 0.000 ; c 38.502 12.630 32.544 3.381 36.619 7.456 ; c 40.000 30.573 40.000 17.368 40.000 21.770 ; h",
    "ellipse": "bounds 0.000 0.000 100.000 60.000 | m 100.000 30.000 ; c 50.000 60.000 100.000 46.569 77.614 60.000 ; c 0.000 30.000 22.386 60.000 0.000 46.569 ; c 50.000 0.000 0.000 13.431 22.386 0.000 ; c 100.000 30.000 77.614 0.000 100.000 13.431 ; h",
    "circle": "bounds 20.000 0.000 60.000 60.000 | m 80.000 30.000 ; c 50.000 60.000 80.000 46.569 66.569 60.000 ; c 20.000 30.000 33.431 60.000 20.000 46.569 ; c 50.000 0.000 20.000 13.431 33.431 0.000 ; c 80.000 30.000 66.569 0.000 80.000 13.431 ; h",
    "rect": "bounds 0.000 0.000 100.000 60.000 | m 0.000 0.000 ; l 100.000 0.000 ; l 100.000 60.000 ; l 0.000 60.000 ; h",
    "uneven": "bounds 0.000 0.000 100.000 60.000 | m 100.000 35.000 ; l 100.000 40.000 ; c 80.000 60.000 100.000 51.046 91.046 60.000 ; l 10.000 60.000 ; c 0.000 50.000 4.477 60.000 0.000 55.523 ; l 0.000 5.000 ; c 5.000 0.000 0.000 2.239 2.239 0.000 ; l 70.000 0.000 ; c 100.000 30.000 86.569 0.000 100.000 13.431 ; h",
    "unevenc": "bounds 0.000 0.000 100.000 60.000 | m 100.000 35.000 ; l 100.000 36.000 ; c 98.502 47.370 100.000 39.828 100.000 43.234 ; c 87.370 58.502 96.619 52.544 92.544 56.619 ; c 69.427 60.000 82.632 60.000 78.230 60.000 ; l 15.287 60.000 ; c 6.315 59.251 10.885 60.000 8.684 60.000 ; c 0.749 53.685 3.728 58.309 1.691 56.272 ; c 0.000 44.713 0.000 51.316 0.000 49.115 ; l 0.000 7.643 ; c 0.375 3.157 0.000 5.442 0.000 4.342 ; c 3.157 0.375 0.845 1.864 1.864 0.845 ; c 7.643 0.000 4.342 0.000 5.442 0.000 ; l 54.140 0.000 ; c 81.055 2.247 67.345 0.000 73.948 0.000 ; c 97.753 18.945 88.815 5.072 94.928 11.185 ; c 100.000 36.000 100.000 25.149 100.000 30.258 ; h",
    "unevenBig": "bounds 0.000 0.000 100.000 60.000 | m 100.000 55.000 ; l 100.000 60.000 ; c 100.000 60.000 100.000 60.000 100.000 60.000 ; l 30.000 60.000 ; c 0.000 30.000 13.431 60.000 0.000 46.569 ; l 0.000 30.000 ; c 30.000 0.000 0.000 13.431 13.431 0.000 ; l 50.000 0.000 ; c 100.000 50.000 77.614 0.000 100.000 22.386 ; h",
    "pathRR": "bounds 0.000 0.000 100.000 60.000 | m 100.000 30.000 ; l 100.000 41.656 ; c 99.101 52.422 100.000 46.938 100.000 49.579 ; c 92.422 59.101 97.971 55.526 95.526 57.971 ; c 81.656 60.000 89.579 60.000 86.938 60.000 ; l 18.344 60.000 ; c 7.578 59.101 13.062 60.000 10.421 60.000 ; c 0.899 52.422 4.474 57.971 2.029 55.526 ; c 0.000 41.656 0.000 49.579 0.000 46.938 ; l 0.000 18.344 ; c 0.899 7.578 0.000 13.062 0.000 10.421 ; c 7.578 0.899 2.029 4.474 4.474 2.029 ; c 18.344 0.000 10.421 0.000 13.062 0.000 ; l 81.656 0.000 ; c 92.422 0.899 86.938 0.000 89.579 0.000 ; c 99.101 7.578 95.526 2.029 97.971 4.474 ; c 100.000 18.344 100.000 10.421 100.000 13.062 ; h",
    "pathRRc": "bounds 0.000 0.000 100.000 60.000 | m 100.000 30.000 ; l 100.000 41.656 ; c 99.101 52.422 100.000 46.938 100.000 49.579 ; c 92.422 59.101 97.971 55.526 95.526 57.971 ; c 81.656 60.000 89.579 60.000 86.938 60.000 ; l 18.344 60.000 ; c 7.578 59.101 13.062 60.000 10.421 60.000 ; c 0.899 52.422 4.474 57.971 2.029 55.526 ; c 0.000 41.656 0.000 49.579 0.000 46.938 ; l 0.000 18.344 ; c 0.899 7.578 0.000 13.062 0.000 10.421 ; c 7.578 0.899 2.029 4.474 4.474 2.029 ; c 18.344 0.000 10.421 0.000 13.062 0.000 ; l 81.656 0.000 ; c 92.422 0.899 86.938 0.000 89.579 0.000 ; c 99.101 7.578 95.526 2.029 97.971 4.474 ; c 100.000 18.344 100.000 10.421 100.000 13.062 ; h",
    "pathRRsize": "bounds 0.000 0.000 100.000 60.000 | m 100.000 30.000 ; l 100.000 44.713 ; c 97.753 53.685 100.000 49.115 100.000 51.316 ; c 81.055 59.251 94.928 56.272 88.815 58.309 ; c 54.140 60.000 73.948 60.000 67.345 60.000 ; l 45.860 60.000 ; c 18.945 59.251 32.655 60.000 26.052 60.000 ; c 2.247 53.685 11.185 58.309 5.072 56.272 ; c 0.000 44.713 0.000 51.316 0.000 49.115 ; l 0.000 15.287 ; c 2.247 6.315 0.000 10.885 0.000 8.684 ; c 18.945 0.749 5.072 3.728 11.185 1.691 ; c 45.860 0.000 26.052 0.000 32.655 0.000 ; l 54.140 0.000 ; c 81.055 0.749 67.345 0.000 73.948 0.000 ; c 97.753 6.315 88.815 1.691 94.928 3.728 ; c 100.000 15.287 100.000 8.684 100.000 10.885 ; h",
    "pathEllipse": "bounds 0.000 0.000 100.000 60.000 | m 100.000 30.000 ; c 50.000 60.000 100.000 46.569 77.614 60.000 ; c 0.000 30.000 22.386 60.000 0.000 46.569 ; c 50.000 0.000 0.000 13.431 22.386 0.000 ; c 100.000 30.000 77.614 0.000 100.000 13.431 ; h",
    "arc": "bounds 50.000 30.000 20.000 20.000 | m 70.000 30.000 ; c 50.000 50.000 70.000 41.046 61.046 50.000",
    "arcCW": "bounds 30.000 10.000 40.000 40.000 | m 70.000 30.000 ; c 50.000 10.000 70.000 18.954 61.046 10.000 ; c 30.000 30.000 38.954 10.000 30.000 18.954 ; c 50.000 50.000 30.000 41.046 38.954 50.000",
    "arcBig": "bounds 29.997 11.206 40.007 38.797 | m 67.321 20.000 ; c 60.000 47.321 72.843 29.566 69.566 41.798 ; c 32.679 40.000 50.434 52.843 38.202 49.566 ; c 40.000 12.679 27.157 30.434 30.434 18.202 ; c 43.160 11.206 41.008 12.097 42.066 11.604",
    "arcFull": "bounds 30.000 10.000 40.000 40.000 | m 70.000 30.000 ; c 50.000 50.000 70.000 41.046 61.046 50.000 ; c 30.000 30.000 38.954 50.000 30.000 41.046 ; c 50.000 10.000 30.000 18.954 38.954 10.000 ; c 70.000 30.000 61.046 10.000 70.000 18.954 ; h",
    "arcAfterMove": "bounds 0.000 0.000 64.142 50.000 | m 0.000 0.000 ; l 64.142 44.142 ; c 35.858 44.142 56.332 51.953 43.668 51.953",
    "relArc": "bounds 29.997 20.000 39.699 30.003 | m 69.696 33.473 ; c 46.527 49.696 67.778 44.351 57.405 51.614 ; c 30.304 26.527 35.649 47.778 28.386 37.405 ; c 32.679 20.000 30.709 24.229 31.513 22.020",
    "relArcNeg": "bounds 50.000 10.000 20.003 23.473 | m 69.696 33.473 ; c 53.473 10.304 71.614 22.595 64.351 12.222 ; c 50.000 10.000 52.326 10.102 51.164 10.000",
    "tangent": "bounds 0.000 0.000 60.000 15.000 | m 0.000 0.000 ; l 45.000 0.000 ; c 60.000 15.000 53.284 0.000 60.000 6.716",
    "tangentObtuse": "bounds 0.000 0.000 63.779 2.519 | m 0.000 0.000 ; l 55.458 0.000 ; c 63.779 2.519 58.420 0.000 61.315 0.877",
    "quad": "bounds 0.000 0.000 80.000 53.333 | m 0.000 0.000 ; q 80.000 40.000 40.000 80.000",
    "lines": "bounds 1.000 2.000 29.000 38.000 | m 1.000 2.000 ; l 30.000 4.000 ; l 20.000 40.000 ; h",
    "rects": "bounds 0.000 0.000 30.000 35.000 | m 0.000 0.000 ; l 10.000 0.000 ; l 10.000 10.000 ; l 0.000 10.000 ; h ; m 20.000 5.000 ; l 30.000 5.000 ; l 30.000 35.000 ; l 20.000 35.000 ; h",
    "trimCircle": "bounds 20.000 12.360 54.269 47.640 | m 74.269 47.640 ; c 50.000 60.000 68.814 55.131 59.976 60.000 ; c 20.000 30.000 33.431 60.000 20.000 46.569 ; c 25.731 12.360 20.000 23.407 22.127 17.311",
    "trimRect": "bounds 36.000 0.000 64.000 60.000 | m 64.000 0.000 ; l 100.000 0.000 ; l 100.000 60.000 ; l 36.000 60.000",
    "trimRR": "bounds 0.000 30.000 100.000 30.000 | m 100.000 45.203 ; c 99.251 53.685 99.999 49.282 99.972 51.405 ; c 93.685 59.251 98.309 56.272 96.272 58.309 ; c 84.713 60.000 91.316 60.000 89.115 60.000 ; l 15.287 60.000 ; c 6.315 59.251 10.885 60.000 8.684 60.000 ; c 0.749 53.685 3.728 58.309 1.691 56.272 ; c 0.000 44.713 0.000 51.316 0.000 49.115 ; l 0.000 30.000",
    "trimLine": "bounds 37.500 0.000 62.500 35.000 | m 37.500 0.000 ; l 100.000 0.000 ; l 100.000 35.000",
    "inset": "bounds 5.000 5.000 90.000 50.000 | m 5.000 5.000 ; l 95.000 5.000 ; l 95.000 55.000 ; l 5.000 55.000 ; h",
    "insetRR": "bounds 4.000 4.000 92.000 52.000 | m 96.000 30.000 ; l 96.000 46.828 ; c 95.551 52.211 96.000 49.469 96.000 50.790 ; c 92.211 55.551 94.986 53.763 93.763 54.986 ; c 86.828 56.000 90.790 56.000 89.469 56.000 ; l 13.172 56.000 ; c 7.789 55.551 10.531 56.000 9.210 56.000 ; c 4.449 52.211 6.237 54.986 5.014 53.763 ; c 4.000 46.828 4.000 50.790 4.000 49.469 ; l 4.000 13.172 ; c 4.449 7.789 4.000 10.531 4.000 9.210 ; c 7.789 4.449 5.014 6.237 6.237 5.014 ; c 13.172 4.000 9.210 4.000 10.531 4.000 ; l 86.828 4.000 ; c 92.211 4.449 89.469 4.000 90.790 4.000 ; c 95.551 7.789 93.763 5.014 94.986 6.237 ; c 96.000 13.172 96.000 9.210 96.000 10.531 ; h",
    "insetCircle": "bounds 24.000 4.000 52.000 52.000 | m 76.000 30.000 ; c 50.000 56.000 76.000 44.359 64.359 56.000 ; c 24.000 30.000 35.641 56.000 24.000 44.359 ; c 50.000 4.000 24.000 15.641 35.641 4.000 ; c 76.000 30.000 64.359 4.000 76.000 15.641 ; h",
    "insetCapsule": "bounds 4.000 4.000 92.000 52.000 | m 96.000 30.000 ; l 96.000 30.000 ; c 94.052 39.581 96.000 31.040 96.000 34.680 ; c 79.581 54.052 91.604 46.307 86.307 51.604 ; c 56.255 56.000 73.421 56.000 67.699 56.000 ; l 43.745 56.000 ; c 20.419 54.052 32.301 56.000 26.579 56.000 ; c 5.948 39.581 13.693 51.604 8.396 46.307 ; c 4.000 30.000 4.000 34.680 4.000 31.040 ; l 4.000 30.000 ; c 5.948 20.419 4.000 28.960 4.000 25.320 ; c 20.419 5.948 8.396 13.693 13.693 8.396 ; c 43.745 4.000 26.579 4.000 32.301 4.000 ; l 56.255 4.000 ; c 79.581 5.948 67.699 4.000 73.421 4.000 ; c 94.052 20.419 86.307 8.396 91.604 13.693 ; c 96.000 30.000 96.000 25.320 96.000 28.960 ; h",
    "insetEllipse": "bounds 4.000 4.000 92.000 52.000 | m 96.000 30.000 ; c 50.000 56.000 96.000 44.359 75.405 56.000 ; c 4.000 30.000 24.595 56.000 4.000 44.359 ; c 50.000 4.000 4.000 15.641 24.595 4.000 ; c 96.000 30.000 75.405 4.000 96.000 15.641 ; h",
    "offset": "bounds 3.000 4.000 100.000 60.000 | m 3.000 4.000 ; l 103.000 4.000 ; l 103.000 64.000 ; l 3.000 64.000 ; h",
    "rotation": "bounds -8.301 -20.981 116.603 101.962 | m 21.699 -20.981 ; l 108.301 29.019 ; l 78.301 80.981 ; l -8.301 30.981 ; h",
    "rotationAnchor": "bounds -30.000 0.000 116.603 101.962 | m 0.000 0.000 ; l 86.603 50.000 ; l 56.603 101.962 ; l -30.000 51.962 ; h",
    "scale": "bounds 25.000 15.000 50.000 30.000 | m 25.000 15.000 ; l 75.000 15.000 ; l 75.000 45.000 ; l 25.000 45.000 ; h",
    "scaleXY": "bounds 50.000 -60.000 50.000 120.000 | m 50.000 -60.000 ; l 100.000 -60.000 ; l 100.000 60.000 ; l 50.000 60.000 ; h",
    "size": "bounds 0.000 0.000 30.000 20.000 | m 0.000 0.000 ; l 30.000 0.000 ; l 30.000 20.000 ; l 0.000 20.000 ; h",
    "transform": "bounds 5.000 6.000 100.000 110.000 | m 5.000 6.000 ; l 105.000 56.000 ; l 105.000 116.000 ; l 5.000 66.000 ; h",
    "stroked": "bounds 10.000 7.000 50.000 6.000 | m 10.000 13.000 ; l 60.000 13.000 ; l 60.000 7.000 ; l 10.000 7.000 ; l 10.000 13.000 ; h",
    "strokedRound": "bounds 7.000 7.000 56.000 6.000 | m 10.000 13.000 ; l 60.000 13.000 ; c 63.000 10.000 61.657 13.000 63.000 11.657 ; c 60.000 7.000 63.000 8.343 61.657 7.000 ; l 10.000 7.000 ; c 7.000 10.000 8.343 7.000 7.000 8.343 ; c 10.000 13.000 7.000 11.657 8.343 13.000 ; h",
    "strokedSquare": "bounds 7.000 7.000 56.000 6.000 | m 10.000 13.000 ; l 60.000 13.000 ; l 63.000 13.000 ; l 63.000 7.000 ; l 60.000 7.000 ; l 10.000 7.000 ; l 7.000 7.000 ; l 7.000 13.000 ; l 10.000 13.000 ; h",
    "strokedMiter": "bounds 10.000 7.000 53.000 43.000 | m 10.000 13.000 ; l 60.000 13.000 ; l 57.000 10.000 ; l 57.000 50.000 ; l 63.000 50.000 ; l 63.000 10.000 ; l 63.000 7.000 ; l 60.000 7.000 ; l 10.000 7.000 ; l 10.000 13.000 ; h",
    "strokedBevel": "bounds 10.000 7.000 53.000 43.000 | m 10.000 13.000 ; l 60.000 13.000 ; l 57.000 10.000 ; l 57.000 50.000 ; l 63.000 50.000 ; l 63.000 10.000 ; l 60.000 7.000 ; l 10.000 7.000 ; l 10.000 13.000 ; h",
    "strokedDash": "bounds 10.000 9.000 50.000 2.000 | m 10.000 11.000 ; l 15.000 11.000 ; l 15.000 9.000 ; l 10.000 9.000 ; l 10.000 11.000 ; h ; m 19.000 11.000 ; l 27.000 11.000 ; l 27.000 9.000 ; l 19.000 9.000 ; l 19.000 11.000 ; h ; m 31.000 11.000 ; l 39.000 11.000 ; l 39.000 9.000 ; l 31.000 9.000 ; l 31.000 11.000 ; h ; m 43.000 11.000 ; l 51.000 11.000 ; l 51.000 9.000 ; l 43.000 9.000 ; l 43.000 11.000 ; h ; m 55.000 11.000 ; l 60.000 11.000 ; l 60.000 9.000 ; l 55.000 9.000 ; l 55.000 11.000 ; h",
    "applying": "bounds -28.766 0.000 116.524 100.598 | m 0.000 0.000 ; l 87.758 47.943 ; l 58.993 100.598 ; l -28.766 52.655 ; h",
    "offsetBy": "bounds 5.000 -3.000 100.000 60.000 | m 5.000 -3.000 ; l 105.000 -3.000 ; l 105.000 57.000 ; l 5.000 57.000 ; h",
]

@Suite @MainActor struct ShapePathParityTests {
    @Test func shapesGiveSwiftUIsPaths() throws {
        func numbers(_ text: String) -> [Double] {
            text.split(whereSeparator: { " ;|".contains($0) }).compactMap { Double($0) }
        }
        func kinds(_ text: String) -> String {
            String(text.split(separator: "|").last.map { $0.split(separator: ";").compactMap { $0.trimmingCharacters(in: .whitespaces).first } } ?? [])
        }
        let cases = shapePathCases()
        #expect(cases.count == swiftUIShapePaths.count)
        for (name, path) in cases {
            let ours = describeShapePath(path)
            let theirs = try #require(swiftUIShapePaths[name])
            #expect(kinds(ours) == kinds(theirs), "\(name): \(ours)")
            let a = numbers(ours), b = numbers(theirs)
            #expect(a.count == b.count, "\(name)")
            let tolerance = name == "trimCircle" || name == "trimRR" ? 0.06 : 0.0015
            let worst = zip(a, b).map { abs($0 - $1) }.max() ?? 0
            #expect(worst <= tolerance, "\(name): off by \(worst)")
        }
    }
}
#endif
