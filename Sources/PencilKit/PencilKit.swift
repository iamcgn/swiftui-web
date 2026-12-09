// PencilKit: a canvas that draws with a finger, a mouse or a pen
// on the page. A stroke is the points the pointer passed through, drawn as a round-capped line
// in the tool's ink and width; the marker draws translucent. A vector eraser removes the
// strokes it touches; a bitmap eraser cuts away only the part of each line inside its circle,
// leaving the rest as separate strokes.
// A drawing saves to our own JSON form (`dataRepresentation()`), which `init(data:)` reads back;
// a drawing saved by Apple's PencilKit doesn't open here.
#if os(WASI)
@_exported import WebFoundation
#else
@_exported import Foundation
#endif
@_exported import UIKit

// MARK: Tools

/// A tool for drawing on or interacting with a canvas.
public protocol PKTool: Sendable {}

/// The kind of ink a stroke is drawn with, and its colour.
public struct PKInk: Equatable, Sendable {
    public struct InkType: RawRepresentable, Hashable, Sendable {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }

        public static let pen = InkType(rawValue: "com.apple.ink.pen")
        public static let pencil = InkType(rawValue: "com.apple.ink.pencil")
        public static let marker = InkType(rawValue: "com.apple.ink.marker")
        public static let monoline = InkType(rawValue: "com.apple.ink.monoline")
        public static let fountainPen = InkType(rawValue: "com.apple.ink.fountainpen")
        public static let watercolor = InkType(rawValue: "com.apple.ink.watercolor")
        public static let crayon = InkType(rawValue: "com.apple.ink.crayon")

        /// The width a new tool of this type draws with.
        public var defaultWidth: CGFloat { Self.widths[self]?.standard ?? 4 }
        /// The widths a tool of this type can draw with.
        public var validWidthRange: ClosedRange<CGFloat> {
            let widths = Self.widths[self] ?? (standard: 4, min: 1, max: 30)
            return widths.min...widths.max
        }
        /// Whether the ink takes the pen's pressure (none reaches the page, so no).
        public var requiresDeviceSupport: Bool { false }

        private static let widths: [InkType: (standard: CGFloat, min: CGFloat, max: CGFloat)] = [
            .pen: (5, 1, 25), .pencil: (3, 2, 16), .marker: (15, 10, 30), .monoline: (3, 1, 15),
            .fountainPen: (5, 1, 25), .watercolor: (20, 10, 60), .crayon: (12, 5, 40),
        ]
    }

    public var inkType: InkType
    public var color: UIColor

    public init(_ type: InkType, color: UIColor) {
        inkType = type
        self.color = color
    }

    public static func == (lhs: PKInk, rhs: PKInk) -> Bool {
        lhs.inkType == rhs.inkType && PKInk.components(lhs.color) == PKInk.components(rhs.color)
    }

    static func components(_ color: UIColor) -> [CGFloat] {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        _ = color.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return [red, green, blue, alpha]
    }
}

/// A tool that draws lines: a pen, a pencil, a marker and the like.
public struct PKInkingTool: PKTool, Equatable {
    public typealias InkType = PKInk.InkType

    public var ink: PKInk
    public var width: CGFloat
    public var inkType: InkType { ink.inkType }
    public var color: UIColor { ink.color }

    public init(_ type: InkType, color: UIColor = .black, width: CGFloat? = nil) {
        ink = PKInk(type, color: color)
        self.width = Self.clamp(width ?? type.defaultWidth, for: type)
    }

    public init(ink: PKInk, width: CGFloat) {
        self.ink = ink
        self.width = Self.clamp(width, for: ink.inkType)
    }

    public static func defaultWidth(forInkType inkType: InkType) -> CGFloat { inkType.defaultWidth }
    public static func minimumWidth(forInkType inkType: InkType) -> CGFloat { inkType.validWidthRange.lowerBound }
    public static func maximumWidth(forInkType inkType: InkType) -> CGFloat { inkType.validWidthRange.upperBound }

    /// The colour as it would show on a dark background (no dynamic colours here: unchanged).
    public static func convertColor(_ color: UIColor, from: UIUserInterfaceStyle, to: UIUserInterfaceStyle) -> UIColor { color }

    private static func clamp(_ width: CGFloat, for type: InkType) -> CGFloat {
        let range = type.validWidthRange
        return min(max(width, range.lowerBound), range.upperBound)
    }
}

/// A tool that removes strokes.
public struct PKEraserTool: PKTool, Equatable {
    public enum EraserType: Int, Hashable, Sendable {
        case vector = 0, bitmap, fixedWidthBitmap
        public var defaultWidth: CGFloat { 10 }
        public var validWidthRange: ClosedRange<CGFloat> { 5...50 }
    }

    public var eraserType: EraserType
    public var width: CGFloat

    public init(_ eraserType: EraserType) {
        self.eraserType = eraserType
        width = eraserType.defaultWidth
    }

    public init(_ eraserType: EraserType, width: CGFloat) {
        self.eraserType = eraserType
        self.width = min(max(width, eraserType.validWidthRange.lowerBound), eraserType.validWidthRange.upperBound)
    }

    public static func defaultWidth(forEraserType eraserType: EraserType) -> CGFloat { eraserType.defaultWidth }
    public static func minimumWidth(forEraserType eraserType: EraserType) -> CGFloat { eraserType.validWidthRange.lowerBound }
    public static func maximumWidth(forEraserType eraserType: EraserType) -> CGFloat { eraserType.validWidthRange.upperBound }
}

/// A tool that selects strokes (selection is not drawn here: the lasso draws nothing).
public struct PKLassoTool: PKTool, Equatable {
    public init() {}
}

// MARK: Strokes and drawings

/// A point a stroke passes through, with what the pointer did there.
public struct PKStrokePoint: Equatable, Sendable {
    public let location: CGPoint
    public let timeOffset: TimeInterval
    public let size: CGSize
    public let opacity: CGFloat
    public let force: CGFloat
    public let azimuth: CGFloat
    public let altitude: CGFloat
    public let secondaryScale: CGFloat

    public init(location: CGPoint, timeOffset: TimeInterval, size: CGSize, opacity: CGFloat, force: CGFloat, azimuth: CGFloat, altitude: CGFloat) {
        self.init(location: location, timeOffset: timeOffset, size: size, opacity: opacity, force: force, azimuth: azimuth, altitude: altitude, secondaryScale: 1)
    }

    public init(location: CGPoint, timeOffset: TimeInterval, size: CGSize, opacity: CGFloat, force: CGFloat, azimuth: CGFloat, altitude: CGFloat, secondaryScale: CGFloat) {
        self.location = location
        self.timeOffset = timeOffset
        self.size = size
        self.opacity = opacity
        self.force = force
        self.azimuth = azimuth
        self.altitude = altitude
        self.secondaryScale = secondaryScale
    }
}

/// The points of a stroke, in the order they were drawn.
public struct PKStrokePath: RandomAccessCollection, Equatable, Sendable {
    public typealias Element = PKStrokePoint
    public typealias Index = Int

    private var points: [PKStrokePoint]
    public let creationDate: Date

    public init() {
        points = []
        creationDate = Date()
    }

    public init<T: Sequence>(controlPoints: T, creationDate: Date) where T.Element == PKStrokePoint {
        points = Array(controlPoints)
        self.creationDate = creationDate
    }

    public var startIndex: Int { 0 }
    public var endIndex: Int { points.count }
    public subscript(position: Int) -> PKStrokePoint { points[position] }

    /// The point at a parametric value along the path (one per control point), between the two
    /// control points either side of it.
    public func interpolatedLocation(at parametricValue: CGFloat) -> CGPoint {
        guard !points.isEmpty else { return .zero }
        let clamped = Swift.min(Swift.max(parametricValue, 0), CGFloat(points.count - 1))
        let index = Int(clamped)
        guard index + 1 < points.count else { return points[points.count - 1].location }
        let t = clamped - CGFloat(index)
        let a = points[index].location, b = points[index + 1].location
        return CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
    }

    public func interpolatedPoint(at parametricValue: CGFloat) -> PKStrokePoint {
        guard !points.isEmpty else { return PKStrokePoint(location: .zero, timeOffset: 0, size: .zero, opacity: 1, force: 1, azimuth: 0, altitude: .pi / 2) }
        let nearest = points[Swift.min(Swift.max(Int(parametricValue.rounded()), 0), points.count - 1)]
        return PKStrokePoint(location: interpolatedLocation(at: parametricValue), timeOffset: nearest.timeOffset, size: nearest.size,
                             opacity: nearest.opacity, force: nearest.force, azimuth: nearest.azimuth, altitude: nearest.altitude)
    }
}

/// One line drawn on a canvas.
public struct PKStroke: Equatable, Sendable {
    public var ink: PKInk
    public var path: PKStrokePath
    public var transform: CGAffineTransform

    public init(ink: PKInk, path: PKStrokePath, transform: CGAffineTransform = .identity) {
        self.ink = ink
        self.path = path
        self.transform = transform
    }

    /// Where the stroke draws: its points, widened by half the widest point, then transformed.
    public var renderBounds: CGRect {
        guard let first = path.first else { return .null }
        var minX = first.location.x, maxX = minX, minY = first.location.y, maxY = minY, widest: CGFloat = 0
        for point in path {
            minX = min(minX, point.location.x); maxX = max(maxX, point.location.x)
            minY = min(minY, point.location.y); maxY = max(maxY, point.location.y)
            widest = max(widest, point.size.width, point.size.height)
        }
        let rect = CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY).insetBy(dx: -widest / 2, dy: -widest / 2)
        return rect.applying(transform)
    }

    /// The stroke's points where it draws (its transform applied).
    var drawnLocations: [CGPoint] { path.map { $0.location.applying(transform) } }

    /// Whether a circle of `radius` at `point` touches the stroke's line.
    func touches(_ point: CGPoint, radius: CGFloat) -> Bool {
        let locations = drawnLocations
        let reach = radius + (path.map { max($0.size.width, $0.size.height) }.max() ?? 0) / 2
        guard let first = locations.first else { return false }
        if locations.count == 1 { return Self.length(point.x - first.x, point.y - first.y) <= reach }
        for index in 1..<locations.count where Self.distance(from: point, to: locations[index - 1], locations[index]) <= reach {
            return true
        }
        return false
    }

    /// The pieces of the stroke left once a circle of `radius` at `point` cuts away the part of
    /// its line inside the circle; nil when the circle misses the line.
    func cut(at point: CGPoint, radius: CGFloat) -> [PKStroke]? {
        let locations = drawnLocations
        let points = Array(path)
        func inside(_ location: CGPoint) -> Bool { Self.length(location.x - point.x, location.y - point.y) <= radius }
        guard let first = locations.first else { return nil }
        if locations.count == 1 { return inside(first) ? [] : nil }
        var pieces: [[PKStrokePoint]] = []
        var current: [PKStrokePoint] = inside(first) ? [] : [points[0]]
        var cutAny = current.isEmpty
        for index in 1..<locations.count {
            // The part of the segment inside the circle, as parameters along it (the transform is
            // affine, so a parameter is the same along the drawn and the stored segment).
            guard let (enter, leave) = Self.overlap(locations[index - 1], locations[index], point, radius) else {
                current.append(points[index])
                continue
            }
            cutAny = true
            if enter > 0, !current.isEmpty {
                current.append(Self.point(between: points[index - 1], points[index], at: enter))
                pieces.append(current)
            }
            current = leave < 1 ? [Self.point(between: points[index - 1], points[index], at: leave), points[index]] : []
        }
        guard cutAny else { return nil }
        pieces.append(current)
        return pieces.filter { $0.count > 1 }.map {
            PKStroke(ink: ink, path: PKStrokePath(controlPoints: $0, creationDate: path.creationDate), transform: transform)
        }
    }

    /// Where the segment from `a` to `b` is inside a circle, as parameters 0...1 along it.
    private static func overlap(_ a: CGPoint, _ b: CGPoint, _ center: CGPoint, _ radius: CGFloat) -> (CGFloat, CGFloat)? {
        let dx = b.x - a.x, dy = b.y - a.y
        let fx = a.x - center.x, fy = a.y - center.y
        let qa = dx * dx + dy * dy
        let qc = fx * fx + fy * fy - radius * radius
        guard qa > 0 else { return qc <= 0 ? (0, 1) : nil }
        let qb = 2 * (fx * dx + fy * dy)
        let discriminant = qb * qb - 4 * qa * qc
        guard discriminant >= 0 else { return nil }
        let root = discriminant.squareRoot()
        let enter = max((-qb - root) / (2 * qa), 0), leave = min((-qb + root) / (2 * qa), 1)
        return enter < leave ? (enter, leave) : nil
    }

    /// The point `t` of the way from `a` to `b`.
    private static func point(between a: PKStrokePoint, _ b: PKStrokePoint, at t: CGFloat) -> PKStrokePoint {
        func mix(_ x: CGFloat, _ y: CGFloat) -> CGFloat { x + (y - x) * t }
        return PKStrokePoint(location: CGPoint(x: mix(a.location.x, b.location.x), y: mix(a.location.y, b.location.y)),
                             timeOffset: a.timeOffset + (b.timeOffset - a.timeOffset) * Double(t),
                             size: CGSize(width: mix(a.size.width, b.size.width), height: mix(a.size.height, b.size.height)),
                             opacity: mix(a.opacity, b.opacity), force: mix(a.force, b.force), azimuth: mix(a.azimuth, b.azimuth),
                             altitude: mix(a.altitude, b.altitude), secondaryScale: mix(a.secondaryScale, b.secondaryScale))
    }

    private static func distance(from p: CGPoint, to a: CGPoint, _ b: CGPoint) -> CGFloat {
        let dx = b.x - a.x, dy = b.y - a.y
        let length = dx * dx + dy * dy
        guard length > 0 else { return Self.length(p.x - a.x, p.y - a.y) }
        let t = min(max(((p.x - a.x) * dx + (p.y - a.y) * dy) / length, 0), 1)
        return Self.length(p.x - (a.x + dx * t), p.y - (a.y + dy * t))
    }

    private static func length(_ dx: CGFloat, _ dy: CGFloat) -> CGFloat { (dx * dx + dy * dy).squareRoot() }
}

/// The strokes drawn on a canvas.
public struct PKDrawing: Equatable, Sendable {
    public var strokes: [PKStroke]

    public init() { strokes = [] }
    public init<S: Sequence>(strokes: S) where S.Element == PKStroke { self.strokes = Array(strokes) }

    /// The area the strokes draw in (zero for an empty drawing).
    public var bounds: CGRect {
        strokes.map(\.renderBounds).reduce(CGRect.null) { $0.union($1) }.standardizedOrZero
    }

    public mutating func append(_ other: PKDrawing) { strokes += other.strokes }
    public func appending(_ other: PKDrawing) -> PKDrawing { PKDrawing(strokes: strokes + other.strokes) }

    public mutating func transform(using transform: CGAffineTransform) {
        for index in strokes.indices { strokes[index].transform = strokes[index].transform.concatenating(transform) }
    }

    public func transformed(using transform: CGAffineTransform) -> PKDrawing {
        var copy = self
        copy.transform(using: transform)
        return copy
    }

    /// The drawing as data: our own JSON form, which `init(data:)` reads.
    public func dataRepresentation() -> Data {
        let archive = Archive(strokes: strokes.map(Archive.Stroke.init))
        return (try? JSONEncoder().encode(archive)) ?? Data()
    }

    public init(data: Data) throws {
        let archive = try JSONDecoder().decode(Archive.self, from: data)
        strokes = archive.strokes.map(\.stroke)
    }

    /// The drawing's strokes within `rect`, as an image at `scale`.
    @preconcurrency @MainActor
    public func image(from rect: CGRect, scale: CGFloat) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        return UIGraphicsImageRenderer(bounds: rect, format: format).image { _ in paint() }
    }

    /// Strokes every stroke into the current graphics context, oldest first.
    @preconcurrency @MainActor
    func paint() {
        for stroke in strokes {
            let locations = stroke.drawnLocations
            guard let first = locations.first else { continue }
            let width = stroke.path.map { max($0.size.width, $0.size.height) }.max() ?? 1
            let alpha: CGFloat = stroke.ink.inkType == .marker ? 0.5 : 1
            stroke.ink.color.set()
            if locations.count == 1 {
                let dot = UIBezierPath()
                dot.addArc(withCenter: first, radius: width / 2, startAngle: 0, endAngle: 2 * .pi, clockwise: true)
                dot.close()
                dot.fill(with: .normal, alpha: alpha)
                continue
            }
            let line = UIBezierPath()
            line.lineWidth = width
            line.lineCapStyle = .round
            line.lineJoinStyle = .round
            line.move(to: first)
            for point in locations.dropFirst() { line.addLine(to: point) }
            line.stroke(with: .normal, alpha: alpha)
        }
    }

    /// The JSON form a drawing saves to.
    private struct Archive: Codable {
        struct Point: Codable {
            var x, y, t, w, h, opacity, force, azimuth, altitude: Double
        }
        struct Stroke: Codable {
            var ink: String
            var color: [Double]
            var created: Double
            var transform: [Double]
            var points: [Point]

            init(_ stroke: PKStroke) {
                ink = stroke.ink.inkType.rawValue
                color = PKInk.components(stroke.ink.color).map { Double($0) }
                created = stroke.path.creationDate.timeIntervalSinceReferenceDate
                let m = stroke.transform
                transform = [m.a, m.b, m.c, m.d, m.tx, m.ty].map { Double($0) }
                points = stroke.path.map {
                    Point(x: Double($0.location.x), y: Double($0.location.y), t: $0.timeOffset, w: Double($0.size.width), h: Double($0.size.height),
                          opacity: Double($0.opacity), force: Double($0.force), azimuth: Double($0.azimuth), altitude: Double($0.altitude))
                }
            }

            var stroke: PKStroke {
                let rgba = color.count == 4 ? color.map { CGFloat($0) } : [0, 0, 0, 1]
                let ink = PKInk(PKInk.InkType(rawValue: ink), color: UIColor(red: rgba[0], green: rgba[1], blue: rgba[2], alpha: rgba[3]))
                let m = transform.count == 6 ? transform.map { CGFloat($0) } : [1, 0, 0, 1, 0, 0]
                let path = PKStrokePath(controlPoints: points.map {
                    PKStrokePoint(location: CGPoint(x: CGFloat($0.x), y: CGFloat($0.y)), timeOffset: $0.t, size: CGSize(width: CGFloat($0.w), height: CGFloat($0.h)),
                                  opacity: CGFloat($0.opacity), force: CGFloat($0.force), azimuth: CGFloat($0.azimuth), altitude: CGFloat($0.altitude))
                }, creationDate: Date(timeIntervalSinceReferenceDate: created))
                return PKStroke(ink: ink, path: path, transform: CGAffineTransform(a: m[0], b: m[1], c: m[2], d: m[3], tx: m[4], ty: m[5]))
            }
        }
        var strokes: [Stroke]
    }
}

private extension CGRect {
    var standardizedOrZero: CGRect { isNull ? .zero : self }
}

// MARK: The canvas

/// Which touches draw on a canvas.
public enum PKCanvasViewDrawingPolicy: Int, Sendable {
    /// Any touch draws, as no pen pairs with the page.
    case `default` = 0
    case anyInput = 1
    case pencilOnly = 2
}

/// What a canvas tells its delegate about its drawing and its tools.
@preconcurrency @MainActor
public protocol PKCanvasViewDelegate: UIScrollViewDelegate {
    func canvasViewDrawingDidChange(_ canvasView: PKCanvasView)
    func canvasViewDidBeginUsingTool(_ canvasView: PKCanvasView)
    func canvasViewDidEndUsingTool(_ canvasView: PKCanvasView)
    func canvasViewDidFinishRendering(_ canvasView: PKCanvasView)
}

extension PKCanvasViewDelegate {
    public func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {}
    public func canvasViewDidBeginUsingTool(_ canvasView: PKCanvasView) {}
    public func canvasViewDidEndUsingTool(_ canvasView: PKCanvasView) {}
    public func canvasViewDidFinishRendering(_ canvasView: PKCanvasView) {}
}

/// A view that captures drawing and shows it.
@preconcurrency @MainActor
open class PKCanvasView: UIScrollView {
    public required init?(coder: NSCoder) { return nil }

    public override init(frame: CGRect) {
        super.init(frame: frame)
        let recognizer = _PKDrawingGestureRecognizer()
        recognizer.canvas = self
        drawingGestureRecognizer = recognizer
        addGestureRecognizer(recognizer)
    }

    /// The canvas's delegate is a canvas delegate too.
    open override weak var delegate: (any UIScrollViewDelegate)? {
        didSet { canvasDelegate = delegate as? any PKCanvasViewDelegate }
    }
    private weak var canvasDelegate: (any PKCanvasViewDelegate)?

    /// The strokes on the canvas; setting it redraws and tells the delegate.
    open var drawing = PKDrawing() {
        didSet {
            setNeedsDisplay()
            canvasDelegate?.canvasViewDrawingDidChange(self)
        }
    }

    /// The tool new touches draw (or erase) with.
    open var tool: any PKTool = PKInkingTool(.pen, color: .black, width: PKInk.InkType.pen.defaultWidth)
    open var drawingPolicy: PKCanvasViewDrawingPolicy = .default
    /// Whether a finger draws (the older form of `drawingPolicy`).
    open var allowsFingerDrawing: Bool {
        get { drawingPolicy != .pencilOnly }
        set { drawingPolicy = newValue ? .anyInput : .pencilOnly }
    }
    open var isRulerActive = false
    open var isDrawingEnabled = true
    open var maximumSupportedContentVersion = 0
    /// The recognizer that turns touches into strokes.
    public private(set) var drawingGestureRecognizer: UIGestureRecognizer!

    /// Whether a stroke is being drawn now.
    public var isUsingTool: Bool { inProgress != nil || erasing }

    private var inProgress: (ink: PKInk, width: CGFloat, points: [PKStrokePoint], start: Double, created: Date)?
    private var erasing = false
    private var lastEraserPoint: CGPoint?
    private var drawingBeforeTouch = PKDrawing()

    override open func draw(_ rect: CGRect) {
        var shown = drawing
        if let inProgress {
            shown.strokes.append(PKStroke(ink: inProgress.ink, path: PKStrokePath(controlPoints: inProgress.points, creationDate: inProgress.created)))
        }
        shown.paint()
    }

    /// A drag on the canvas draws rather than scrolls.
    override open func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
        if recognizer === panGestureRecognizer, isUsingTool { return false }
        return super.gestureRecognizerShouldBegin(recognizer)
    }

    func mayDraw(with touch: UITouch) -> Bool {
        guard isDrawingEnabled, isUserInteractionEnabled, !(tool is PKLassoTool) else { return false }
        // A pen on the page arrives as a pointer that isn't a finger.
        return drawingPolicy != .pencilOnly || touch.type != .direct
    }

    func toolBegan(at point: CGPoint, time: Double) {
        drawingBeforeTouch = drawing
        canvasDelegate?.canvasViewDidBeginUsingTool(self)
        if let eraser = tool as? PKEraserTool {
            erasing = true
            lastEraserPoint = point
            erase(at: point, with: eraser)
        } else if let inking = tool as? PKInkingTool {
            inProgress = (inking.ink, inking.width, [], time, Date())
            addPoint(point, time: time)
        }
    }

    func toolMoved(to point: CGPoint, time: Double) {
        if let eraser = tool as? PKEraserTool, erasing {
            // The eraser sweeps the whole way from where it was, a half width at a time.
            let from = lastEraserPoint ?? point
            let distance = ((point.x - from.x) * (point.x - from.x) + (point.y - from.y) * (point.y - from.y)).squareRoot()
            let steps = max(1, Int((distance / max(eraser.width / 2, 1)).rounded(.up)))
            for step in 1...steps {
                let t = CGFloat(step) / CGFloat(steps)
                erase(at: CGPoint(x: from.x + (point.x - from.x) * t, y: from.y + (point.y - from.y) * t), with: eraser)
            }
            lastEraserPoint = point
        } else if inProgress != nil {
            addPoint(point, time: time)
        }
    }

    func toolEnded(cancelled: Bool) {
        if let stroke = inProgress {
            inProgress = nil
            if !cancelled {
                drawing.strokes.append(PKStroke(ink: stroke.ink, path: PKStrokePath(controlPoints: stroke.points, creationDate: stroke.created)))
            } else {
                setNeedsDisplay()
            }
        }
        erasing = false
        lastEraserPoint = nil
        if drawing != drawingBeforeTouch { registerUndo(restoring: drawingBeforeTouch) }
        canvasDelegate?.canvasViewDidEndUsingTool(self)
        canvasDelegate?.canvasViewDidFinishRendering(self)
    }

    private func addPoint(_ point: CGPoint, time: Double) {
        guard var stroke = inProgress else { return }
        if let last = stroke.points.last?.location, last == point { return }
        stroke.points.append(PKStrokePoint(location: point, timeOffset: time - stroke.start, size: CGSize(width: stroke.width, height: stroke.width),
                                           opacity: 1, force: 1, azimuth: 0, altitude: .pi / 2))
        inProgress = stroke
        setNeedsDisplay()
    }

    /// A vector eraser removes each stroke it touches; a bitmap one cuts away what its circle
    /// covers of each line (along the line's middle), keeping the rest.
    private func erase(at point: CGPoint, with eraser: PKEraserTool) {
        let radius = eraser.width / 2
        if eraser.eraserType == .vector {
            let kept = drawing.strokes.filter { !$0.touches(point, radius: radius) }
            if kept.count != drawing.strokes.count { drawing.strokes = kept }
            return
        }
        var changed = false
        var kept: [PKStroke] = []
        for stroke in drawing.strokes {
            if let pieces = stroke.cut(at: point, radius: radius) {
                changed = true
                kept += pieces
            } else {
                kept.append(stroke)
            }
        }
        if changed { drawing.strokes = kept }
    }

    /// Records the change as one undo step that puts `previous` back (and its redo).
    private func registerUndo(restoring previous: PKDrawing) {
        guard let undoManager else { return }
        let current = drawing
        undoManager.registerUndo(withTarget: self) { canvas in
            MainActor.assumeIsolated {
                canvas.drawing = previous
                canvas.registerUndo(restoring: current)
            }
        }
    }
}

/// The canvas's drawing recognizer: it claims a touch the canvas may draw with as it lands and
/// feeds its moves to the canvas.
@preconcurrency @MainActor
final class _PKDrawingGestureRecognizer: UIGestureRecognizer {
    weak var canvas: PKCanvasView?

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesBegan(touches, with: event)
        guard let canvas, let touch = touches.first, canvas.mayDraw(with: touch) else {
            state = .failed
            return
        }
        canvas.toolBegan(at: touch.location(in: canvas), time: event.timestamp)
        state = .began
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let canvas, let touch = touches.first, state == .began || state == .changed else { return }
        canvas.toolMoved(to: touch.location(in: canvas), time: event.timestamp)
        state = .changed
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let canvas, state == .began || state == .changed else { return }
        if let touch = touches.first { canvas.toolMoved(to: touch.location(in: canvas), time: event.timestamp) }
        canvas.toolEnded(cancelled: false)
        state = .ended
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        if state == .began || state == .changed { canvas?.toolEnded(cancelled: true) }
        super.touchesCancelled(touches, with: event)
    }
}
