// 3D charts (Swift Charts, iOS 26): Chart3D draws points, rules, rectangles and surface plots in
// three dimensions, seen from a pose (an azimuth and an inclination) through an orthographic or
// perspective camera. Here the chart is projected onto a Canvas: marks are placed in a unit cube
// from their data ranges, turned by the pose and drawn back to front. Dragging the chart turns it,
// and a chart3DPose binding follows. Materials (metalness, roughness) and symbol shapes are
// accepted; every symbol draws as a disc, and a surface shades by height.
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif
import SwiftUI

// MARK: - Spatial values

/// An angle in radians or degrees (Spatial).
public struct Angle2D: Hashable, Sendable, Comparable {
    public var radians: Double
    public var degrees: Double {
        get { radians * 180 / .pi }
        set { radians = newValue * .pi / 180 }
    }
    public init() { radians = 0 }
    public init(radians: Double) { self.radians = radians }
    public init(degrees: Double) { radians = degrees * .pi / 180 }
    public static func radians(_ radians: Double) -> Angle2D { Angle2D(radians: radians) }
    public static func degrees(_ degrees: Double) -> Angle2D { Angle2D(degrees: degrees) }
    public static let zero = Angle2D()
    public static func < (a: Angle2D, b: Angle2D) -> Bool { a.radians < b.radians }
}

/// An axis of a rotation in three dimensions (Spatial).
public struct RotationAxis3D: Hashable, Sendable {
    public var x: Double, y: Double, z: Double
    public init(x: Double, y: Double, z: Double) { self.x = x; self.y = y; self.z = z }
    public static let x = RotationAxis3D(x: 1, y: 0, z: 0)
    public static let y = RotationAxis3D(x: 0, y: 1, z: 0)
    public static let z = RotationAxis3D(x: 0, y: 0, z: 1)
}

/// A rotation in three dimensions (Spatial): an angle about an axis.
public struct Rotation3D: Hashable, Sendable {
    public var angle: Angle2D
    public var axis: RotationAxis3D
    public init() { angle = .zero; axis = .y }
    public init(angle: Angle2D, axis: RotationAxis3D) { self.angle = angle; self.axis = axis }
    public static let identity = Rotation3D()
}

// MARK: - Pose and camera

/// Where a 3D chart is seen from: the azimuth turns it about the vertical axis, the inclination
/// tilts it toward the viewer.
public struct Chart3DPose: Hashable, Sendable {
    public var azimuth: Angle2D
    public var inclination: Angle2D
    public init(azimuth: Angle2D, inclination: Angle2D) {
        self.azimuth = azimuth
        self.inclination = inclination
    }
    /// A three-quarter view from above and to the side (approximate).
    public static let `default` = Chart3DPose(azimuth: .degrees(-30), inclination: .degrees(20))
    public static let front = Chart3DPose(azimuth: .zero, inclination: .zero)
    public static let back = Chart3DPose(azimuth: .degrees(180), inclination: .zero)
    public static let left = Chart3DPose(azimuth: .degrees(90), inclination: .zero)
    public static let right = Chart3DPose(azimuth: .degrees(-90), inclination: .zero)
    public static let top = Chart3DPose(azimuth: .zero, inclination: .degrees(90))
    public static let bottom = Chart3DPose(azimuth: .zero, inclination: .degrees(-90))
}

/// How a 3D chart is projected onto the screen.
public struct Chart3DCameraProjection: Hashable, Sendable {
    enum Kind: Hashable, Sendable { case automatic, orthographic, perspective }
    let kind: Kind
    public static let automatic = Chart3DCameraProjection(kind: .automatic)
    public static let orthographic = Chart3DCameraProjection(kind: .orthographic)
    public static let perspective = Chart3DCameraProjection(kind: .perspective)
}

// MARK: - Symbols and surface styles

/// A shape for the symbols of a 3D chart's marks.
public protocol Chart3DSymbolShape {}

public struct BasicChart3DSymbolShape: Chart3DSymbolShape, Hashable, Sendable {
    let name: String
}

extension Chart3DSymbolShape where Self == BasicChart3DSymbolShape {
    public static var cone: BasicChart3DSymbolShape { BasicChart3DSymbolShape(name: "cone") }
    public static var cube: BasicChart3DSymbolShape { BasicChart3DSymbolShape(name: "cube") }
    public static var cylinder: BasicChart3DSymbolShape { BasicChart3DSymbolShape(name: "cylinder") }
    public static var sphere: BasicChart3DSymbolShape { BasicChart3DSymbolShape(name: "sphere") }
}

/// How a surface plot is colored.
public protocol Chart3DSurfaceStyle: Hashable {}

public struct BasicChart3DSurfaceStyle: Chart3DSurfaceStyle, Sendable {
    enum Kind: Hashable, Sendable { case heightBased, normalBased }
    let kind: Kind
    let gradient: Gradient?
    let yRange: ClosedRange<CGFloat>?
}

extension Chart3DSurfaceStyle where Self == BasicChart3DSurfaceStyle {
    /// Colored by height (y), from the low end of the gradient to the high end.
    public static var heightBased: BasicChart3DSurfaceStyle { BasicChart3DSurfaceStyle(kind: .heightBased, gradient: nil, yRange: nil) }
    /// Colored by the direction the surface faces.
    public static var normalBased: BasicChart3DSurfaceStyle { BasicChart3DSurfaceStyle(kind: .normalBased, gradient: nil, yRange: nil) }
    public static func heightBased(_ gradient: Gradient, yRange: ClosedRange<CGFloat>? = nil) -> BasicChart3DSurfaceStyle {
        BasicChart3DSurfaceStyle(kind: .heightBased, gradient: gradient, yRange: yRange)
    }
    public static func heightBased(yRange: ClosedRange<CGFloat>) -> BasicChart3DSurfaceStyle {
        BasicChart3DSurfaceStyle(kind: .heightBased, gradient: nil, yRange: yRange)
    }
}

// MARK: - Content

/// One mark of a 3D chart, as the chart draws it.
public struct _Mark3D {
    public enum Kind: Sendable { case point, rule, rectangle, surface }
    public var kind: Kind
    package var x: _PlotValue?, y: _PlotValue?, z: _PlotValue?
    package var xLabel: String?, yLabel: String?, zLabel: String?
    package var function: ((Double, Double) -> Double)?
    package var style: AnyShapeStyle?
    package var surfaceStyle: BasicChart3DSurfaceStyle?
    package var series: _PlotValue?
    package var symbol: BasicChart3DSymbolShape?
    package var symbolSize: CGFloat?
    package var symbolRotation: Rotation3D?
    package var metalness: Double?
    package var roughness: Double?
    package init(kind: Kind) { self.kind = kind }
}

/// Three-dimensional content drawn on a Chart3D.
public protocol Chart3DContent {
    associatedtype Body: Chart3DContent
    @Chart3DContentBuilder @MainActor @preconcurrency var body: Body { get }
    /// Appends the marks this content stands for.
    @MainActor func _collect3D(into marks: inout [_Mark3D])
}

extension Chart3DContent {
    @MainActor public func _collect3D(into marks: inout [_Mark3D]) { body._collect3D(into: &marks) }
}

extension Never: Chart3DContent {
    @MainActor public func _collect3D(into marks: inout [_Mark3D]) {}
}

@resultBuilder
public struct Chart3DContentBuilder {
    public static func buildBlock() -> _EmptyChart3DContent { _EmptyChart3DContent() }
    public static func buildBlock<C: Chart3DContent>(_ content: C) -> C { content }
    public static func buildBlock<each C: Chart3DContent>(_ content: repeat each C) -> _TupleChart3DContent<repeat each C> {
        _TupleChart3DContent(content: (repeat each content))
    }
    public static func buildExpression<C: Chart3DContent>(_ content: C) -> C { content }
    public static func buildOptional<C: Chart3DContent>(_ content: C?) -> _OptionalChart3DContent<C> { _OptionalChart3DContent(content: content) }
    public static func buildEither<T: Chart3DContent, F: Chart3DContent>(first: T) -> BuilderConditional<T, F> { BuilderConditional(storage: .first(first)) }
    public static func buildEither<T: Chart3DContent, F: Chart3DContent>(second: F) -> BuilderConditional<T, F> { BuilderConditional(storage: .second(second)) }
    public static func buildArray<C: Chart3DContent>(_ components: [C]) -> _ArrayChart3DContent<C> { _ArrayChart3DContent(contents: components) }
    public static func buildLimitedAvailability<C: Chart3DContent>(_ content: C) -> C { content }
}

public struct _EmptyChart3DContent: Chart3DContent {
    public var body: Never { fatalError() }
    @MainActor public func _collect3D(into marks: inout [_Mark3D]) {}
}

public struct _TupleChart3DContent<each C: Chart3DContent>: Chart3DContent {
    let content: (repeat each C)
    public var body: Never { fatalError() }
    @MainActor public func _collect3D(into marks: inout [_Mark3D]) {
        for element in repeat each content { element._collect3D(into: &marks) }
    }
}

public struct _OptionalChart3DContent<C: Chart3DContent>: Chart3DContent {
    let content: C?
    public var body: Never { fatalError() }
    @MainActor public func _collect3D(into marks: inout [_Mark3D]) { content?._collect3D(into: &marks) }
}

/// One of two contents a result builder's `if`/`else` chose.
public struct BuilderConditional<TrueContent, FalseContent> {
    enum Storage { case first(TrueContent), second(FalseContent) }
    let storage: Storage
}

extension BuilderConditional: Chart3DContent where TrueContent: Chart3DContent, FalseContent: Chart3DContent {
    public var body: Never { fatalError() }
    @MainActor public func _collect3D(into marks: inout [_Mark3D]) {
        switch storage {
        case .first(let content): content._collect3D(into: &marks)
        case .second(let content): content._collect3D(into: &marks)
        }
    }
}

public struct _ArrayChart3DContent<C: Chart3DContent>: Chart3DContent {
    let contents: [C]
    public var body: Never { fatalError() }
    @MainActor public func _collect3D(into marks: inout [_Mark3D]) { for content in contents { content._collect3D(into: &marks) } }
}

/// Content whose marks a modifier changed.
public struct _ModifiedChart3DContent<Content: Chart3DContent>: Chart3DContent {
    let content: Content
    let change: (inout _Mark3D) -> Void
    public var body: Never { fatalError() }
    @MainActor public func _collect3D(into marks: inout [_Mark3D]) {
        let start = marks.count
        content._collect3D(into: &marks)
        for index in start..<marks.count { change(&marks[index]) }
    }
}

extension Chart3DContent {
    private func modified(_ change: @escaping (inout _Mark3D) -> Void) -> _ModifiedChart3DContent<Self> {
        _ModifiedChart3DContent(content: self, change: change)
    }
    public func foregroundStyle(_ style: some Chart3DSurfaceStyle) -> some Chart3DContent {
        let basic = style as? BasicChart3DSurfaceStyle
        return modified { $0.surfaceStyle = basic }
    }
    public func foregroundStyle(_ style: some ShapeStyle) -> some Chart3DContent {
        let erased = AnyShapeStyle(style)
        return modified { $0.style = erased }
    }
    public func foregroundStyle<D: Plottable>(by value: PlottableValue<D>) -> some Chart3DContent {
        let series = value.plotValue
        return modified { $0.series = series }
    }
    /// Accepted: marks draw without a metallic look.
    public func metalness(_ metalness: Double) -> some Chart3DContent { modified { $0.metalness = metalness } }
    /// Accepted: marks draw without surface roughness.
    public func roughness(_ roughness: Double) -> some Chart3DContent { modified { $0.roughness = roughness } }
    public func symbol<S: Chart3DSymbolShape>(_ symbol: S) -> some Chart3DContent {
        let basic = symbol as? BasicChart3DSymbolShape
        return modified { $0.symbol = basic }
    }
    public func symbolRotation(_ rotation: Rotation3D) -> some Chart3DContent { modified { $0.symbolRotation = rotation } }
    public func symbolSize(_ size: CGFloat) -> some Chart3DContent { modified { $0.symbolSize = size } }
}

// MARK: - Marks

extension _MarkRecord {
    /// The record's 3D mark: its x and y, and the z the 3D initializer kept.
    func mark3D(_ kind: _Mark3D.Kind) -> _Mark3D {
        var mark = _Mark3D(kind: kind)
        mark.x = x; mark.y = y; mark.z = z
        mark.xLabel = xLabel; mark.yLabel = yLabel; mark.zLabel = zLabel
        return mark
    }
}

extension PointMark: Chart3DContent {
    /// A point at x, y and z in a 3D chart.
    public init(x: PlottableValue<some Plottable>, y: PlottableValue<some Plottable>, z: PlottableValue<some Plottable>) {
        var record = _MarkRecord(kind: .point); record.setX(x); record.setY(y); record.setZ(z)
        _record = record
    }
    @MainActor public func _collect3D(into marks: inout [_Mark3D]) { marks.append(_record.mark3D(.point)) }
}

extension RuleMark: Chart3DContent {
    /// A rule in a 3D chart, rising from the floor to y at x and z.
    public init(x: PlottableValue<some Plottable>, y: PlottableValue<some Plottable>, z: PlottableValue<some Plottable>) {
        var record = _MarkRecord(kind: .rule); record.setX(x); record.setY(y); record.setZ(z)
        _record = record
    }
    @MainActor public func _collect3D(into marks: inout [_Mark3D]) { marks.append(_record.mark3D(.rule)) }
}

extension RectangleMark: Chart3DContent {
    /// A rectangle in a 3D chart at x, y and z.
    public init(x: PlottableValue<some Plottable>, y: PlottableValue<some Plottable>, z: PlottableValue<some Plottable>) {
        var record = _MarkRecord(kind: .rectangle); record.setX(x); record.setY(y); record.setZ(z)
        _record = record
    }
    @MainActor public func _collect3D(into marks: inout [_Mark3D]) { marks.append(_record.mark3D(.rectangle)) }
}

/// A function of two variables, y = f(x, z), drawn as a surface.
@MainActor @preconcurrency
public struct SurfacePlot: Chart3DContent {
    let xLabel: String, yLabel: String, zLabel: String
    let function: (Double, Double) -> Double
    public var body: Never { fatalError() }

    public init(x: Text, y: Text, z: Text, function: @escaping (Double, Double) -> Double) {
        self.init(labels: (x.resolvedString, y.resolvedString, z.resolvedString), function)
    }
    public init(x: LocalizedStringKey, y: LocalizedStringKey, z: LocalizedStringKey, function: @escaping (Double, Double) -> Double) {
        self.init(labels: (Text(x).resolvedString, Text(y).resolvedString, Text(z).resolvedString), function)
    }
    public init(x: LocalizedStringResource, y: LocalizedStringResource, z: LocalizedStringResource, function: @escaping (Double, Double) -> Double) {
        self.init(labels: (_label(x), _label(y), _label(z)), function)
    }
    public init(x: some StringProtocol, y: some StringProtocol, z: some StringProtocol, function: @escaping (Double, Double) -> Double) {
        self.init(labels: (String(x), String(y), String(z)), function)
    }
    private init(labels: (String, String, String), _ function: @escaping (Double, Double) -> Double) {
        (xLabel, yLabel, zLabel) = labels
        self.function = function
    }

    @MainActor public func _collect3D(into marks: inout [_Mark3D]) {
        var mark = _Mark3D(kind: .surface)
        mark.xLabel = xLabel; mark.yLabel = yLabel; mark.zLabel = zLabel
        mark.function = function
        marks.append(mark)
    }
}

// MARK: - Projection

/// Places marks in a unit cube and turns the cube by a pose.
package struct _Chart3DProjection {
    package var pose: Chart3DPose
    package var perspective: Bool

    package init(pose: Chart3DPose, perspective: Bool) {
        self.pose = pose
        self.perspective = perspective
    }

    /// A point of the unit cube (each axis -0.5...0.5) on the screen plane, with its depth: x to
    /// the right, y up, depth growing away from the viewer.
    package func project(_ p: (x: Double, y: Double, z: Double)) -> (x: Double, y: Double, depth: Double) {
        let a = pose.azimuth.radians, e = pose.inclination.radians
        // Turn about the vertical axis, then tilt about the horizontal one.
        let x1 = p.x * cos(a) + p.z * sin(a)
        let z1 = -p.x * sin(a) + p.z * cos(a)
        let y2 = p.y * cos(e) - z1 * sin(e)
        let z2 = p.y * sin(e) + z1 * cos(e)
        guard perspective else { return (x1, y2, z2) }
        let scale = 2.5 / (2.5 + z2)
        return (x1 * scale, y2 * scale, z2)
    }
}

/// Maps a value on one axis into -0.5...0.5 from the values the marks give it.
struct _Axis3D {
    var low = Double.infinity, high = -Double.infinity
    var categories: [String] = []

    mutating func include(_ value: _PlotValue?) {
        guard let value else { return }
        switch value {
        case .number(let n): low = min(low, n); high = max(high, n)
        case .date(let d): let t = d.timeIntervalSinceReferenceDate; low = min(low, t); high = max(high, t)
        case .category(let c): if !categories.contains(c) { categories.append(c) }
        }
    }
    mutating func include(_ number: Double) { low = min(low, number); high = max(high, number) }

    func position(_ value: _PlotValue?) -> Double {
        guard let value else { return 0 }
        switch value {
        case .number(let n): return position(n)
        case .date(let d): return position(d.timeIntervalSinceReferenceDate)
        case .category(let c):
            guard let index = categories.firstIndex(of: c) else { return 0 }
            return categories.count < 2 ? 0 : Double(index) / Double(categories.count - 1) - 0.5
        }
    }
    func position(_ n: Double) -> Double {
        guard low.isFinite, high > low else { return 0 }
        return (n - low) / (high - low) - 0.5
    }
    var range: ClosedRange<Double> { low.isFinite && high >= low ? low...high : -1...1 }
}

// MARK: - The chart

private struct _Chart3DPoseKey: EnvironmentKey { static let defaultValue: Binding<Chart3DPose>? = nil }
private struct _Chart3DProjectionKey: EnvironmentKey { static let defaultValue = Chart3DCameraProjection.automatic }

extension EnvironmentValues {
    var _chart3DPose: Binding<Chart3DPose>? {
        get { self[_Chart3DPoseKey.self] }
        set { self[_Chart3DPoseKey.self] = newValue }
    }
    var _chart3DCameraProjection: Chart3DCameraProjection {
        get { self[_Chart3DProjectionKey.self] }
        set { self[_Chart3DProjectionKey.self] = newValue }
    }
}

extension View {
    /// The pose a 3D chart is drawn from, kept up to date as the chart is dragged.
    @MainActor @preconcurrency public func chart3DPose(_ pose: Binding<Chart3DPose>) -> some View {
        environment(\._chart3DPose, pose)
    }
    /// The pose a 3D chart is drawn from.
    @MainActor @preconcurrency public func chart3DPose(_ pose: Chart3DPose) -> some View {
        environment(\._chart3DPose, .constant(pose))
    }
    nonisolated public func chart3DCameraProjection(_ projection: Chart3DCameraProjection = .automatic) -> some View {
        environment(\._chart3DCameraProjection, projection)
    }
    /// Accepted: a 3D chart draws no axes.
    nonisolated public func chartZAxis<Content: AxisContent>(@AxisContentBuilder content: () -> Content) -> some View { self }
    /// Accepted: a 3D chart takes its z range from its marks.
    nonisolated public func chartZScale<Domain: ScaleDomain, Range: PositionScaleRange>(domain: Domain, range: Range, type: ScaleType? = nil) -> some View { self }
    /// Accepted: a 3D chart draws no axis labels.
    nonisolated public func chartZAxisLabel(_ label: some StringProtocol, position: AnnotationPosition = .automatic, alignment: Alignment? = nil,
                                            spacing: CGFloat? = nil) -> some View { self }
}

/// A view that displays a 3D chart.
@MainActor @preconcurrency
public struct Chart3D<Content: Chart3DContent>: View {
    let content: Content
    @Environment(\._chart3DPose) private var boundPose
    @Environment(\._chart3DCameraProjection) private var projection
    @State private var localPose = Chart3DPose.default
    @State private var dragStart: Chart3DPose?

    public init(@Chart3DContentBuilder content: () -> Content) { self.content = content() }

    public init<Data: RandomAccessCollection, C: Chart3DContent>(_ data: Data, @Chart3DContentBuilder content: @escaping (Data.Element) -> C)
    where Content == _ArrayChart3DContent<C>, Data.Element: Identifiable {
        self.content = _ArrayChart3DContent(contents: data.map(content))
    }

    public init<Data: RandomAccessCollection, ID: Hashable, C: Chart3DContent>(_ data: Data, id: KeyPath<Data.Element, ID>,
                                                                              @Chart3DContentBuilder content: @escaping (Data.Element) -> C)
    where Content == _ArrayChart3DContent<C> {
        self.content = _ArrayChart3DContent(contents: data.map(content))
    }

    /// The marks the content stands for.
    package var marks: [_Mark3D] {
        var marks: [_Mark3D] = []
        content._collect3D(into: &marks)
        return marks
    }

    private var pose: Chart3DPose { boundPose?.wrappedValue ?? localPose }

    private func setPose(_ pose: Chart3DPose) {
        if let boundPose { boundPose.wrappedValue = pose } else { localPose = pose }
    }

    public var body: some View {
        let marks = self.marks
        let projector = _Chart3DProjection(pose: pose, perspective: projection == .perspective)
        return Canvas { context, size in
            _Chart3DRenderer(marks: marks, projector: projector).draw(in: &context, size: size)
        }
        .contentShape(Rectangle())
        .gesture(DragGesture().onChanged { value in
            let start = dragStart ?? pose
            if dragStart == nil { dragStart = start }
            let azimuth = start.azimuth.degrees - Double(value.translation.width) / 2
            let inclination = min(90, max(-90, start.inclination.degrees + Double(value.translation.height) / 2))
            setPose(Chart3DPose(azimuth: .degrees(azimuth), inclination: .degrees(inclination)))
        }.onEnded { _ in dragStart = nil })
    }
}

/// Draws projected marks back to front.
package struct _Chart3DRenderer {
    let marks: [_Mark3D]
    let projector: _Chart3DProjection
    static let surfaceSteps = 16

    package init(marks: [_Mark3D], projector: _Chart3DProjection) {
        self.marks = marks
        self.projector = projector
    }

    /// The axes' ranges, with surfaces sampled over the x and z the other marks give (or -1...1).
    package func axes() -> (x: ClosedRange<Double>, y: ClosedRange<Double>, z: ClosedRange<Double>) {
        let built = buildAxes()
        return (built.x.range, built.y.range, built.z.range)
    }

    private func buildAxes() -> (x: _Axis3D, y: _Axis3D, z: _Axis3D) {
        var x = _Axis3D(), y = _Axis3D(), z = _Axis3D()
        for mark in marks where mark.kind != .surface { x.include(mark.x); y.include(mark.y); z.include(mark.z) }
        for mark in marks where mark.kind == .surface {
            guard let f = mark.function else { continue }
            let xr = x.range, zr = z.range
            for i in 0...Self.surfaceSteps {
                for j in 0...Self.surfaceSteps {
                    let value = f(xr.lowerBound + (xr.upperBound - xr.lowerBound) * Double(i) / Double(Self.surfaceSteps),
                                  zr.lowerBound + (zr.upperBound - zr.lowerBound) * Double(j) / Double(Self.surfaceSteps))
                    if value.isFinite { y.include(value) }
                }
            }
            if !x.low.isFinite { x.include(-1); x.include(1) }
            if !z.low.isFinite { z.include(-1); z.include(1) }
        }
        return (x, y, z)
    }

    private struct Shape3D { var depth: Double; var path: Path; var fill: GraphicsContext.Shading?; var stroke: GraphicsContext.Shading? }

    func draw(in context: inout GraphicsContext, size: CGSize) {
        let (xAxis, yAxis, zAxis) = buildAxes()
        let side = min(size.width, size.height) * 0.62
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        func screen(_ p: (x: Double, y: Double, z: Double)) -> (CGPoint, Double) {
            let q = projector.project(p)
            return (CGPoint(x: center.x + CGFloat(q.x) * side, y: center.y - CGFloat(q.y) * side), q.depth)
        }
        var shapes: [Shape3D] = []
        let accent = GraphicsContext.Shading.color(.accentColor)
        for mark in marks {
            switch mark.kind {
            case .point, .rectangle:
                let (p, depth) = screen((xAxis.position(mark.x), yAxis.position(mark.y), zAxis.position(mark.z)))
                let r = (mark.symbolSize ?? 10) / 2
                let rect = CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)
                let path = mark.kind == .point ? Path(ellipseIn: rect) : Path(rect)
                shapes.append(Shape3D(depth: depth, path: path, fill: mark.style.map { GraphicsContext.Shading.style($0) } ?? accent, stroke: nil))
            case .rule:
                let x = xAxis.position(mark.x), z = zAxis.position(mark.z)
                let (top, d1) = screen((x, yAxis.position(mark.y), z))
                let (base, d2) = screen((x, -0.5, z))
                var path = Path(); path.move(to: base); path.addLine(to: top)
                shapes.append(Shape3D(depth: (d1 + d2) / 2, path: path, fill: nil, stroke: mark.style.map { GraphicsContext.Shading.style($0) } ?? accent))
            case .surface:
                guard let f = mark.function else { continue }
                let n = Self.surfaceSteps, xr = xAxis.range, zr = zAxis.range
                func corner(_ i: Int, _ j: Int) -> (CGPoint, Double, Double) {
                    let xv = xr.lowerBound + (xr.upperBound - xr.lowerBound) * Double(i) / Double(n)
                    let zv = zr.lowerBound + (zr.upperBound - zr.lowerBound) * Double(j) / Double(n)
                    let yv = f(xv, zv)
                    let (p, d) = screen((Double(i) / Double(n) - 0.5, yAxis.position(yv.isFinite ? yv : 0), Double(j) / Double(n) - 0.5))
                    return (p, d, yAxis.position(yv.isFinite ? yv : 0) + 0.5)
                }
                for i in 0..<n {
                    for j in 0..<n {
                        let c = [corner(i, j), corner(i + 1, j), corner(i + 1, j + 1), corner(i, j + 1)]
                        var path = Path(); path.move(to: c[0].0); for k in 1..<4 { path.addLine(to: c[k].0) }; path.closeSubpath()
                        let height = c.map(\.2).reduce(0, +) / 4
                        let fill: GraphicsContext.Shading
                        if let style = mark.style, mark.surfaceStyle == nil { fill = .style(style) }
                        else { fill = .color(Color(hue: 0.66 * (1 - min(1, max(0, height))), saturation: 0.75, brightness: 0.9)) }
                        shapes.append(Shape3D(depth: c.map(\.1).reduce(0, +) / 4, path: path, fill: fill, stroke: nil))
                    }
                }
            }
        }
        for shape in shapes.sorted(by: { $0.depth > $1.depth }) {
            if let fill = shape.fill { context.fill(shape.path, with: fill) }
            if let stroke = shape.stroke { context.stroke(shape.path, with: stroke, lineWidth: 2) }
        }
    }
}
