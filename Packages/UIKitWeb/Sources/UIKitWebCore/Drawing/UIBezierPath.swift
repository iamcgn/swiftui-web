// UIBezierPath (Docs/elements/UIKit/Drawing.md): a path in the view's coordinates over the
// substrate's `Path`, filled and stroked into the current graphics context (decision 0014,
// Phase 3).

/// A path that consists of straight and curved line segments that you can render in your
/// custom views. Rooted as the responders are (`UIResponderBase`, `NSObject` with the runtime),
/// as UIKit's is an `NSObject`: an `@objc` method or block can return one (CVCalendar's
/// delegate, `selectionViewPath() -> ((CGRect) -> UIBezierPath)`).
@preconcurrency @MainActor
public final class UIBezierPath: UIResponderBase {
    /// The path itself, as the substrate's `Path` (sibling modules draw it directly).
    public var _path: Path
    /// The path as CoreGraphics names it, as in UIKit: a layer's `path` or `shadowPath` takes it,
    /// and setting it replaces the path.
    public var cgPath: CGPath {
        get { _path.cgPath }
        set { _path = Path(newValue) }
    }
    public var lineWidth: CGFloat = 1
    public var lineCapStyle: CGLineCap = .butt
    public var lineJoinStyle: CGLineJoin = .miter
    public var miterLimit: CGFloat = 10
    public var flatness: CGFloat = 0.6
    public var usesEvenOddFillRule = false
    private var dash: [CGFloat] = []
    private var dashPhase: CGFloat = 0

    public override init() { _path = Path(); super.init() }
    public init(cgPath: Path) { _path = cgPath; super.init() }
    public init(rect: CGRect) { _path = Path(rect); super.init() }
    public init(ovalIn rect: CGRect) { _path = Path(ellipseIn: rect); super.init() }
    public init(roundedRect rect: CGRect, cornerRadius: CGFloat) { _path = Path(roundedRect: rect, cornerRadius: cornerRadius, style: .circular); super.init() }
    public init(roundedRect rect: CGRect, byRoundingCorners corners: UIRectCorner, cornerRadii: CGSize) {
        let r = cornerRadii.width
        _path = Path(roundedRect: rect, cornerRadii: RectangleCornerRadii(
            topLeading: corners.contains(.topLeft) ? r : 0, bottomLeading: corners.contains(.bottomLeft) ? r : 0,
            bottomTrailing: corners.contains(.bottomRight) ? r : 0, topTrailing: corners.contains(.topRight) ? r : 0), style: .circular)
        super.init()
    }
    public init(arcCenter center: CGPoint, radius: CGFloat, startAngle: CGFloat, endAngle: CGFloat, clockwise: Bool) {
        _path = Path()
        super.init()
        addArc(withCenter: center, radius: radius, startAngle: startAngle, endAngle: endAngle, clockwise: clockwise)
    }

    // MARK: Building

    public var currentPoint: CGPoint { _path.currentPoint ?? .zero }
    public var isEmpty: Bool { _path.isEmpty }
    public var bounds: CGRect { _path.boundingRect }

    public func move(to point: CGPoint) { _path.move(to: point) }
    public func addLine(to point: CGPoint) { _path.addLine(to: point) }
    public func addCurve(to endPoint: CGPoint, controlPoint1: CGPoint, controlPoint2: CGPoint) { _path.addCurve(to: endPoint, control1: controlPoint1, control2: controlPoint2) }
    public func addQuadCurve(to endPoint: CGPoint, controlPoint: CGPoint) { _path.addQuadCurve(to: endPoint, control: controlPoint) }
    /// UIKit's angles run clockwise on screen (y down): its `clockwise` is the substrate's.
    public func addArc(withCenter center: CGPoint, radius: CGFloat, startAngle: CGFloat, endAngle: CGFloat, clockwise: Bool) {
        _path.addArc(center: center, radius: radius, startAngle: Angle(radians: Double(startAngle)), endAngle: Angle(radians: Double(endAngle)), clockwise: !clockwise)
    }
    public func close() { _path.closeSubpath() }
    public func removeAllPoints() { _path = Path() }
    public func append(_ bezierPath: UIBezierPath) { _path.addPath(bezierPath._path) }
    public func apply(_ transform: CGAffineTransform) { _path = _path.applying(transform) }
    public func reversing() -> UIBezierPath { UIBezierPath(cgPath: _path) }
    /// Whether the point is inside the path, by its fill rule, as UIKit's is.
    public func contains(_ point: CGPoint) -> Bool { _path.contains(point, eoFill: usesEvenOddFillRule) }

    public func setLineDash(_ pattern: [CGFloat]?, count: Int, phase: CGFloat) {
        dash = Array((pattern ?? []).prefix(count))
        dashPhase = phase
    }

    public func getLineDash(_ pattern: UnsafeMutablePointer<CGFloat>?, count: UnsafeMutablePointer<Int>?, phase: UnsafeMutablePointer<CGFloat>?) {
        if let pattern { for (index, value) in dash.enumerated() { pattern[index] = value } }
        count?.pointee = dash.count
        phase?.pointee = dashPhase
    }

    var strokeStyle: StrokeStyle {
        StrokeStyle(lineWidth: lineWidth, lineCap: lineCapStyle, lineJoin: lineJoinStyle, miterLimit: miterLimit, dash: dash, dashPhase: dashPhase)
    }

    // MARK: Drawing into the current context

    public func fill() { UIGraphicsGetCurrentContext()?.fill(self, alpha: 1) }
    public func fill(with blendMode: CGBlendMode, alpha: CGFloat) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        context.withBlendMode(blendMode) { context.fill(self, alpha: alpha) }
    }
    public func stroke() { UIGraphicsGetCurrentContext()?.stroke(self, alpha: 1) }
    public func stroke(with blendMode: CGBlendMode, alpha: CGFloat) {
        guard let context = UIGraphicsGetCurrentContext() else { return }
        context.withBlendMode(blendMode) { context.stroke(self, alpha: alpha) }
    }
    public func addClip() { UIGraphicsGetCurrentContext()?.clip(to: _path, evenOdd: usesEvenOddFillRule) }
}

#if !canImport(CoreGraphics) || os(WASI)
/// Blend modes as CoreGraphics names them (accepted; drawing uses normal compositing).
public enum CGBlendMode: Int32, Sendable {
    case normal = 0, multiply, screen, overlay, darken, lighten, colorDodge, colorBurn, softLight, hardLight, difference, exclusion
    case hue, saturation, color, luminosity, clear, copy, sourceIn, sourceOut, sourceAtop, destinationOver, destinationIn, destinationOut, destinationAtop, xor, plusDarker, plusLighter
}

/// Fill rules as CoreGraphics names them.
public enum CGPathFillRule: Int, Sendable { case winding = 0, evenOdd }
public enum CGPathDrawingMode: Int32, Sendable { case fill = 0, eoFill, stroke, fillStroke, eoFillStroke }
#endif
