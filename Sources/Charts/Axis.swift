// Axes: `AxisMarks` with its grid lines, ticks and labels, and the chart modifiers that
// configure them (`chartXAxis`, `chartYAxis`), the scales (`chartXScale`, `chartYScale`,
// `chartForegroundStyleScale`), the legend and the plot's styling. The modifiers are view
// modifiers, as Swift Charts' are: they set an environment configuration every chart below
// them reads.
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif
import SwiftUI

/// Which values an axis marks.
public struct AxisMarkValues: Sendable {
    package enum Kind: Sendable {
        /// Rounding a bound (nil: the default, rounded) widens the domain to the step's multiple.
        case automatic(desiredCount: Int?, minimumStride: Double? = nil, roundLowerBound: Bool? = nil, roundUpperBound: Bool? = nil)
        case values([_PlotValue])
        case strideBy(Double)
        case strideCalendar(Calendar.Component, Int)
    }
    package let kind: Kind

    public static var automatic: AxisMarkValues { AxisMarkValues(kind: .automatic(desiredCount: nil)) }
    public static func automatic(desiredCount: Int? = nil, roundLowerBound: Bool? = nil, roundUpperBound: Bool? = nil) -> AxisMarkValues {
        AxisMarkValues(kind: .automatic(desiredCount: desiredCount, roundLowerBound: roundLowerBound, roundUpperBound: roundUpperBound))
    }
    /// Automatic values at least `minimumStride` apart (FoodTruck's temperatures, 5 degrees).
    public static func automatic<S: BinaryInteger>(minimumStride: S, desiredCount: Int? = nil, roundLowerBound: Bool? = nil, roundUpperBound: Bool? = nil) -> AxisMarkValues {
        AxisMarkValues(kind: .automatic(desiredCount: desiredCount, minimumStride: Double(minimumStride), roundLowerBound: roundLowerBound, roundUpperBound: roundUpperBound))
    }
    public static func automatic<S: BinaryFloatingPoint>(minimumStride: S, desiredCount: Int? = nil, roundLowerBound: Bool? = nil, roundUpperBound: Bool? = nil) -> AxisMarkValues {
        AxisMarkValues(kind: .automatic(desiredCount: desiredCount, minimumStride: Double(minimumStride), roundLowerBound: roundLowerBound, roundUpperBound: roundUpperBound))
    }
    public static func values<V: Plottable>(_ values: [V]) -> AxisMarkValues {
        AxisMarkValues(kind: .values(values.map { $0.primitivePlottable._plotValue }))
    }
    /// Values every `step` apart (rounding the bounds is accepted; the domain's ends are kept).
    public static func stride(by step: Double, roundLowerBound: Bool? = nil, roundUpperBound: Bool? = nil) -> AxisMarkValues {
        AxisMarkValues(kind: .strideBy(step))
    }
    /// Values every `step` apart, for a step of any floating-point type (a typed `Float`).
    public static func stride<S: BinaryFloatingPoint>(by step: S, roundLowerBound: Bool? = nil, roundUpperBound: Bool? = nil) -> AxisMarkValues {
        AxisMarkValues(kind: .strideBy(Double(step)))
    }
    public static func stride(by component: Calendar.Component, count: Int = 1, roundLowerBound: Bool? = nil, roundUpperBound: Bool? = nil, calendar: Calendar? = nil) -> AxisMarkValues {
        AxisMarkValues(kind: .strideCalendar(component, count))
    }
}

/// The side of the plot an axis sits on.
public enum AxisMarkPosition: Hashable, Sendable {
    case automatic, leading, trailing, top, bottom
}

/// Preset arrangements of an axis's marks.
public enum AxisMarkPreset: Hashable, Sendable {
    case automatic, aligned, extended, inset
}

/// The parts of an axis mark (`AxisGridLine`, `AxisTick`, `AxisValueLabel`).
public protocol AxisMark {
    var _part: _AxisPart { get }
}

public struct _AxisPart {
    package enum Kind { case gridLine, tick, label }
    package let kind: Kind
    package var stroke: StrokeStyle?
    package var color: Color?
    package var length: CGFloat?
    /// An `AxisTick`'s length as written; nil for the tick of the default marks, which Swift
    /// Charts does not draw (`charts/bar`).
    package var tickLength: AxisTick.Length.Kind?
    package var anchor: UnitPoint?
    package var centered = false
    package var collisionResolution: AxisValueLabelCollisionResolution = .automatic
    /// A label's turn (0 level, 1 reading down, -1 reading up) and its own spacings.
    package var turn = 0
    package var horizontalSpacing: CGFloat?
    package var verticalSpacing: CGFloat?
    package var format: ((_PlotValue) -> String)?
    package var content: ((_PlotValue) -> AnyView)?
}

public struct AxisGridLine: AxisMark {
    public let _part: _AxisPart
    public init(centered: Bool? = nil, stroke: StrokeStyle? = nil) {
        var part = _AxisPart(kind: .gridLine); part.stroke = stroke; part.centered = centered ?? false; _part = part
    }
}

public struct AxisTick: AxisMark {
    /// How long a tick is: automatic, to its label or the longest label (and further), or fixed.
    public struct Length: Hashable, Sendable {
        package enum Kind: Hashable, Sendable { case automatic, label(CGFloat), longestLabel(CGFloat), fixed(CGFloat) }
        package let kind: Kind
        public static var automatic: Length { Length(kind: .automatic) }
        public static var label: Length { Length(kind: .label(0)) }
        public static var longestLabel: Length { Length(kind: .longestLabel(0)) }
        public static func label(extendPastBy length: CGFloat) -> Length { Length(kind: .label(length)) }
        public static func longestLabel(extendPastBy length: CGFloat) -> Length { Length(kind: .longestLabel(length)) }
        package static func fixed(_ length: CGFloat) -> Length { Length(kind: .fixed(length)) }
    }
    public let _part: _AxisPart
    public init(centered: Bool? = nil, length: Length = .automatic, stroke: StrokeStyle? = nil) {
        var part = _AxisPart(kind: .tick); part.stroke = stroke; part.centered = centered ?? false
        part.tickLength = length.kind
        if case .fixed(let l) = length.kind { part.length = l }
        _part = part
    }
    public init(centered: Bool? = nil, length: CGFloat, stroke: StrokeStyle? = nil) {
        self.init(centered: centered, length: .fixed(length), stroke: stroke)
    }
}

/// What a label does when it would collide with its neighbour (accepted; labels that would
/// overlap the plot's end are dropped, as Swift Charts does).
public struct AxisValueLabelCollisionResolution: Hashable, Sendable {
    package enum Kind: Hashable, Sendable { case automatic, greedy(priority: Double, minimumSpacing: CGFloat?), disabled, truncate }
    package let kind: Kind
    public static var automatic: Self { Self(kind: .automatic) }
    public static var greedy: Self { Self(kind: .greedy(priority: 0, minimumSpacing: nil)) }
    /// Greedy, with labels of higher priority placed first and at least `minimumSpacing` apart.
    public static func greedy(priority: Double = 0, minimumSpacing: CGFloat? = nil) -> Self {
        Self(kind: .greedy(priority: priority, minimumSpacing: minimumSpacing))
    }
    public static var disabled: Self { Self(kind: .disabled) }
    public static var truncate: Self { Self(kind: .truncate) }
}

public struct AxisValueLabel: AxisMark {
    public let _part: _AxisPart

    /// Labels showing each value as the axis formats it. The multi-line alignment, offset,
    /// The orientation and the spacings are followed on continuous axes (measured,
    /// `charts/label-options`).
    public init(centered: Bool? = nil, anchor: UnitPoint? = nil, multiLabelAlignment: Alignment? = nil, collisionResolution: AxisValueLabelCollisionResolution = .automatic,
                offsetsMarks: Bool? = nil, orientation: AxisValueLabelOrientation = .automatic, horizontalSpacing: CGFloat? = nil, verticalSpacing: CGFloat? = nil) {
        _part = Self.part(centered, anchor, collisionResolution, orientation, horizontalSpacing, verticalSpacing)
    }

    /// A label with a fixed text for every value.
    public init(_ key: LocalizedStringKey, centered: Bool? = nil, anchor: UnitPoint? = nil, multiLabelAlignment: Alignment? = nil, collisionResolution: AxisValueLabelCollisionResolution = .automatic,
                offsetsMarks: Bool? = nil, orientation: AxisValueLabelOrientation = .automatic, horizontalSpacing: CGFloat? = nil, verticalSpacing: CGFloat? = nil) {
        let text = Text(key).resolvedString
        var part = Self.part(centered, anchor, collisionResolution, orientation, horizontalSpacing, verticalSpacing); part.format = { _ in text }; _part = part
    }

    @_disfavoredOverload
    public init<S: StringProtocol>(_ label: S, centered: Bool? = nil, anchor: UnitPoint? = nil, multiLabelAlignment: Alignment? = nil, collisionResolution: AxisValueLabelCollisionResolution = .automatic,
                                   offsetsMarks: Bool? = nil, orientation: AxisValueLabelOrientation = .automatic, horizontalSpacing: CGFloat? = nil, verticalSpacing: CGFloat? = nil) {
        let text = String(label)
        var part = Self.part(centered, anchor, collisionResolution, orientation, horizontalSpacing, verticalSpacing); part.format = { _ in text }; _part = part
    }

    /// A label formatted with a format style (dates and numbers).
    public init<F: FormatStyle>(format: F, centered: Bool? = nil, anchor: UnitPoint? = nil, multiLabelAlignment: Alignment? = nil, collisionResolution: AxisValueLabelCollisionResolution = .automatic,
                                offsetsMarks: Bool? = nil, orientation: AxisValueLabelOrientation = .automatic, horizontalSpacing: CGFloat? = nil, verticalSpacing: CGFloat? = nil)
        where F.FormatInput: Plottable, F.FormatOutput == String {
        var part = Self.part(centered, anchor, collisionResolution, orientation, horizontalSpacing, verticalSpacing)
        part.format = { value in
            if let typed = _plottable(F.FormatInput.self, from: value) { return format.format(typed) }
            return value.label
        }
        _part = part
    }

    /// A label with custom content.
    public init<V: View>(centered: Bool? = nil, anchor: UnitPoint? = nil, multiLabelAlignment: Alignment? = nil, collisionResolution: AxisValueLabelCollisionResolution = .automatic,
                         offsetsMarks: Bool? = nil, orientation: AxisValueLabelOrientation = .automatic, horizontalSpacing: CGFloat? = nil, verticalSpacing: CGFloat? = nil,
                         @ViewBuilder content: () -> V) {
        var part = Self.part(centered, anchor, collisionResolution, orientation, horizontalSpacing, verticalSpacing)
        let view = AnyView(content())
        part.content = { _ in view }
        _part = part
    }

    private static func part(_ centered: Bool?, _ anchor: UnitPoint?, _ collisionResolution: AxisValueLabelCollisionResolution,
                             _ orientation: AxisValueLabelOrientation = .automatic, _ horizontalSpacing: CGFloat? = nil, _ verticalSpacing: CGFloat? = nil) -> _AxisPart {
        var part = _AxisPart(kind: .label); part.anchor = anchor; part.centered = centered ?? false; part.collisionResolution = collisionResolution
        part.turn = orientation.kind == .vertical ? 1 : orientation.kind == .verticalReversed ? -1 : 0
        part.horizontalSpacing = horizontalSpacing; part.verticalSpacing = verticalSpacing
        return part
    }
}

/// An axis mark with a changed part (`AxisGridLine().foregroundStyle(.gray)`).
public struct _ModifiedAxisMark: AxisMark {
    public let _part: _AxisPart
}

extension AxisMark {
    /// Colours the grid line, tick or label (a colour; other styles keep the default).
    public func foregroundStyle<S: ShapeStyle>(_ style: S) -> _ModifiedAxisMark {
        var part = _part
        if let color = style as? Color { part.color = color }
        else if let erased = style as? AnyShapeStyle, let color = erased.base as? Color { part.color = color }
        return _ModifiedAxisMark(_part: part)
    }

    /// Accepted; labels keep the chart's label font.
    public func font(_ font: Font?) -> _ModifiedAxisMark { _ModifiedAxisMark(_part: _part) }

    /// Accepted; the part stays at its position.
    public func offset(x: CGFloat = 0, y: CGFloat = 0) -> _ModifiedAxisMark { _ModifiedAxisMark(_part: _part) }
    public func offset(_ offset: CGSize) -> _ModifiedAxisMark { _ModifiedAxisMark(_part: _part) }
}

/// Which way a label's text runs.
public struct AxisValueLabelOrientation: Hashable, Sendable {
    package enum Kind: Hashable, Sendable { case automatic, horizontal, vertical, verticalReversed }
    package let kind: Kind
    public static var automatic: Self { Self(kind: .automatic) }
    public static var horizontal: Self { Self(kind: .horizontal) }
    /// Reading top down.
    public static var vertical: Self { Self(kind: .vertical) }
    /// Reading bottom up.
    public static var verticalReversed: Self { Self(kind: .verticalReversed) }
}

/// Converts a scale's value back to a plottable type (for formatted labels).
func _plottable<P: Plottable>(_ type: P.Type, from value: _PlotValue) -> P? {
    switch value {
    case .number(let n):
        if let d = n as? P.PrimitivePlottable { return P(primitivePlottable: d) }
        if P.PrimitivePlottable.self == Int.self, let i = Int(exactly: n) as? P.PrimitivePlottable { return P(primitivePlottable: i) }
        if P.PrimitivePlottable.self == Float.self, let f = Float(n) as? P.PrimitivePlottable { return P(primitivePlottable: f) }
        #if !os(WASI) || canImport(ObjectiveC)
        if P.PrimitivePlottable.self == CGFloat.self, let f = CGFloat(n) as? P.PrimitivePlottable { return P(primitivePlottable: f) }
        #endif
        return nil
    case .category(let s): return (s as? P.PrimitivePlottable).flatMap { P(primitivePlottable: $0) }
    case .date(let d): return (d as? P.PrimitivePlottable).flatMap { P(primitivePlottable: $0) }
    }
}

/// The content of an axis: one or more `AxisMarks`.
public protocol AxisContent {
    var _axisMarks: [AxisMarks] { get }
}

extension AxisContent {
    /// Accepted; axis marks draw straight into the chart without a separate layer.
    public func compositingLayer() -> some AxisContent { self }
    public func compositingLayer<V: View>(@ViewBuilder style: (PlaceholderContentView<Self>) -> V) -> some AxisContent { self }
}

@resultBuilder
public struct AxisContentBuilder {
    public static func buildExpression<C: AxisContent>(_ content: C) -> [AxisMarks] { content._axisMarks }
    public static func buildBlock() -> [AxisMarks] { [] }
    public static func buildBlock(_ parts: [AxisMarks]...) -> [AxisMarks] { parts.flatMap { $0 } }
    public static func buildOptional(_ marks: [AxisMarks]?) -> [AxisMarks] { marks ?? [] }
    public static func buildIf(_ marks: [AxisMarks]?) -> [AxisMarks] { marks ?? [] }
    public static func buildEither(first: [AxisMarks]) -> [AxisMarks] { first }
    public static func buildEither(second: [AxisMarks]) -> [AxisMarks] { second }
    public static func buildArray(_ parts: [[AxisMarks]]) -> [AxisMarks] { parts.flatMap { $0 } }
    public static func buildLimitedAvailability(_ marks: [AxisMarks]) -> [AxisMarks] { marks }
}

@resultBuilder
public struct AxisMarkBuilder {
    public static func buildBlock() -> [any AxisMark] { [] }
    public static func buildBlock(_ parts: [any AxisMark]...) -> [any AxisMark] { parts.flatMap { $0 } }
    public static func buildOptional(_ parts: [any AxisMark]?) -> [any AxisMark] { parts ?? [] }
    public static func buildIf(_ parts: [any AxisMark]?) -> [any AxisMark] { parts ?? [] }
    public static func buildEither(first: [any AxisMark]) -> [any AxisMark] { first }
    public static func buildEither(second: [any AxisMark]) -> [any AxisMark] { second }
    public static func buildArray(_ parts: [[any AxisMark]]) -> [any AxisMark] { parts.flatMap { $0 } }
    public static func buildLimitedAvailability(_ parts: [any AxisMark]) -> [any AxisMark] { parts }
    public static func buildExpression(_ part: any AxisMark) -> [any AxisMark] { [part] }
}

/// A group of axis marks: grid lines, ticks and labels at the values chosen.
public struct AxisMarks: AxisContent {
    package let values: AxisMarkValues
    package let position: AxisMarkPosition
    package let preset: AxisMarkPreset
    package let parts: [_AxisPart]
    /// `AxisMarks { value in ... }`: the parts per value (evaluated with the value).
    package let partsForValue: ((AxisValue) -> [_AxisPart])?
    package let stroke: StrokeStyle?

    public var _axisMarks: [AxisMarks] { [self] }

    /// Marks with the default grid line, tick and label at each value.
    public init(preset: AxisMarkPreset = .automatic, position: AxisMarkPosition = .automatic, values: AxisMarkValues = .automatic, stroke: StrokeStyle? = nil) {
        self.values = values; self.position = position; self.preset = preset; self.stroke = stroke
        parts = _AxisPart.defaults
        partsForValue = nil
    }

    public init<V: Plottable>(preset: AxisMarkPreset = .automatic, position: AxisMarkPosition = .automatic, values: [V], stroke: StrokeStyle? = nil) {
        self.init(preset: preset, position: position, values: .values(values), stroke: stroke)
    }

    /// Marks with the default grid line and tick, and a label formatted with a format style.
    public init<F: FormatStyle>(format: F, preset: AxisMarkPreset = .automatic, position: AxisMarkPosition = .automatic, values: AxisMarkValues = .automatic, stroke: StrokeStyle? = nil)
        where F.FormatInput: Plottable, F.FormatOutput == String {
        self.values = values; self.position = position; self.preset = preset; self.stroke = stroke
        parts = [_AxisPart(kind: .gridLine), _AxisPart(kind: .tick), AxisValueLabel(format: format)._part]
        partsForValue = nil
    }

    public init<F: FormatStyle, V: Plottable>(format: F, preset: AxisMarkPreset = .automatic, position: AxisMarkPosition = .automatic, values: [V], stroke: StrokeStyle? = nil)
        where F.FormatInput: Plottable, F.FormatOutput == String {
        self.init(format: format, preset: preset, position: position, values: .values(values), stroke: stroke)
    }

    /// Marks with the given parts at each value.
    public init(preset: AxisMarkPreset = .automatic, position: AxisMarkPosition = .automatic, values: AxisMarkValues = .automatic, @AxisMarkBuilder content: () -> [any AxisMark]) {
        self.values = values; self.position = position; self.preset = preset; stroke = nil
        parts = content().map(\._part)
        partsForValue = nil
    }

    public init<V: Plottable>(preset: AxisMarkPreset = .automatic, position: AxisMarkPosition = .automatic, values: [V], @AxisMarkBuilder content: () -> [any AxisMark]) {
        self.init(preset: preset, position: position, values: .values(values), content: content)
    }

    /// Marks whose parts depend on the value (`AxisMarks { value in if value.index % 2 == 0 { AxisValueLabel() } }`).
    public init(preset: AxisMarkPreset = .automatic, position: AxisMarkPosition = .automatic, values: AxisMarkValues = .automatic, @AxisMarkBuilder content: @escaping (AxisValue) -> [any AxisMark]) {
        self.values = values; self.position = position; self.preset = preset; stroke = nil
        parts = []
        partsForValue = { content($0).map(\._part) }
    }

    public init<V: Plottable>(preset: AxisMarkPreset = .automatic, position: AxisMarkPosition = .automatic, values: [V], @AxisMarkBuilder content: @escaping (AxisValue) -> [any AxisMark]) {
        self.init(preset: preset, position: position, values: .values(values), content: content)
    }

    func resolvedParts(for value: AxisValue) -> [_AxisPart] { partsForValue?(value) ?? parts }

    /// The length of the marks' tick, if they have one of their own (the first value's for
    /// marks whose parts depend on the value): what the axis reserves room by.
    var tickLength: AxisTick.Length.Kind? {
        let parts = partsForValue?(AxisValue(index: 0, count: 1, value: .number(0))) ?? parts
        return parts.first { $0.kind == .tick }?.tickLength
    }
}

extension _AxisPart {
    static var defaults: [_AxisPart] { [_AxisPart(kind: .gridLine), _AxisPart(kind: .tick), _AxisPart(kind: .label)] }
}

/// A value an axis marks, as the marks' closure sees it.
public struct AxisValue {
    public let index: Int
    public let count: Int
    let value: _PlotValue

    /// The value as a plottable type, if it is one.
    public func `as`<P: Plottable>(_ type: P.Type) -> P? { _plottable(type, from: value) }
}

/// Custom axis content (`AxisContent` conformers from a builder).
public struct _AxisMarksList: AxisContent {
    public let _axisMarks: [AxisMarks]
}

extension Array: AxisContent where Element == AxisMarks {
    public var _axisMarks: [AxisMarks] { self }
}

// MARK: - Configuration carried by the environment

/// An axis as the chart modifiers configured it.
package struct _AxisConfiguration {
    package var visibility: Visibility = .automatic
    package var marks: [AxisMarks]? = nil
    package var label: AnyView? = nil
    package var labelPosition: AnnotationPosition = .automatic
    /// The axis title's alignment along its edge (nil: the edge's own) and its distance from
    /// the plot and its labels (nil: 8 pt, `charts/titles`).
    package var labelAlignment: Alignment?
    package var labelSpacing: CGFloat?

    package init() {}
}

/// A scale's domain as `chartXScale` / `chartYScale` set it.
package enum _ScaleDomain {
    case numbers(ClosedRange<Double>)
    case categories([String])
    case dates(ClosedRange<Date>)
}

package struct _LegendConfiguration {
    package var visibility: Visibility = .automatic
    package var position: AnnotationPosition = .bottom
    package var alignment: Alignment? = nil
    package var spacing: CGFloat? = nil
    /// A legend of the app's own, in place of the chart's (`chartLegend(position:) { }`).
    package var content: AnyView? = nil
}

/// Everything the chart modifiers set.
package struct _ChartConfiguration {
    package var xAxis = _AxisConfiguration()
    package var yAxis = _AxisConfiguration()
    package var legend = _LegendConfiguration()
    package var xDomain: _ScaleDomain?
    package var yDomain: _ScaleDomain?
    /// `chartXScale(domain: .automatic(includesZero:))`: whether a numeric scale reaches zero
    /// (nil: Swift Charts' default, it does).
    /// `chartXScale(type:)` and `chartYScale(type:)`, a position range's padding and a
    /// reversed automatic domain.
    package var xScaleType: ScaleType?
    package var yScaleType: ScaleType?
    package var xRange: PlotDimensionScaleRange?
    /// A range of points for the x or y scale (`chartXScale(range: 40...200)`).
    package var xPoints: ClosedRange<CGFloat>?
    package var yPoints: ClosedRange<CGFloat>?
    package var yRange: PlotDimensionScaleRange?
    package var xReversed: Bool?
    package var yReversed: Bool?
    package var xIncludesZero: Bool?
    package var yIncludesZero: Bool?
    /// `.automatic(dataType:modifyInferredDomain:)`: the function that changes each inferred domain.
    package var xModifyInferred: (([_PlotValue]) -> [_PlotValue])?
    package var yModifyInferred: (([_PlotValue]) -> [_PlotValue])?
    /// `chartForegroundStyleScale`: colours by series value, or the palette in order.
    package var foregroundStyles: [(String, AnyShapeStyle)]?
    package var foregroundPalette: [AnyShapeStyle]?
    /// `chartForegroundStyleScale(range: Gradient)`, and the values its ends stand for.
    package var foregroundGradient: Gradient?
    package var foregroundGradientDomain: ClosedRange<Double>?
    package var plotStyle: ((ChartPlotContent) -> AnyView)?
    /// `chartXAxisStyle` / `chartYAxisStyle`: a style around each axis's own view, which is
    /// as large as the plot area.
    package var xAxisStyle: ((ChartAxisContent) -> AnyView)?
    package var yAxisStyle: ((ChartAxisContent) -> AnyView)?
    /// `chartScrollableAxes` and the visible domains' lengths.
    package var scrollableAxes: Axis.Set = []
    package var xVisibleLength: Double?
    package var yVisibleLength: Double?
    /// Where a scrollable axis's window starts: `chartScrollPosition(initialX:)`, or where the
    /// chart was scrolled to; and `chartScrollPosition(x:)`'s binding, which follows the scroll.
    package var xScrollStart: Double?
    package var yScrollStart: Double?
    /// The category an axis of categories starts at (`chartScrollPosition(initialX:)` with a
    /// category); a drag's start, an index into the categories, goes in the start above.
    package var xScrollCategory: String?
    package var yScrollCategory: String?
    package var xScrollBinding: _ChartScrollBinding?
    package var yScrollBinding: _ChartScrollBinding?
    /// `chartScrollTargetBehavior`: where a scroll comes to rest when the drag lifts.
    package var scrollTargetBehavior: (any ChartScrollTargetBehavior)?
    package var overlay: ((ChartProxy) -> AnyView)?
    package var background: ((ChartProxy) -> AnyView)?
    /// `chartXSelection` / `chartYSelection` (values and ranges): what a press and drag in the
    /// plot area sets, and clears when it lifts.
    package var selections: [_ChartSelection] = []
    /// `chartGesture`: the app's gesture over the plot area, in place of the selection's.
    package var gesture: (@MainActor (ChartProxy) -> AnyGesture<Void>)?
    package var symbolScale: [(String, _SymbolShape)]?
    /// `chartSymbolSizeScale`: the areas the scale's domain maps onto, the domain when it is
    /// not the data's, and sizes given value by value.
    package var symbolSizeRange: ClosedRange<CGFloat>?
    package var symbolSizeDomain: ClosedRange<Double>?
    package var symbolSizes: [(String, CGFloat)]?
    package var symbolSizeMapping: ((_PlotValue) -> CGFloat?)?
    /// `chartLineStyleScale`: styles value by value, or in the order of the values.
    package var lineStyles: [(String, StrokeStyle)]?
    package var lineStyleRange: [StrokeStyle]?
    package var lineStyleMapping: ((_PlotValue) -> StrokeStyle?)?
    package var xAxisLabel: AnyView?
    package var yAxisLabel: AnyView?
    /// Whether the title is a `Text` (padded a point above and below in its strip).
    package var xAxisLabelIsText = true
    package var yAxisLabelIsText = true

    package init() {}
}

/// A scroll position binding as a number along its axis (a date's seconds), or on an axis of
/// categories as the category at the window's leading edge.
package struct _ChartScrollBinding {
    let read: @MainActor () -> Double?
    let write: @MainActor (Double) -> Void
    let readCategory: @MainActor () -> String?
    let writeCategory: @MainActor (String) -> Void
}

/// A scroll position binding's reads and writes, as a number and as a category.
@MainActor func _chartScrollBinding<V: Plottable>(_ binding: Binding<V>) -> _ChartScrollBinding {
    _ChartScrollBinding(read: { _chartNumber(binding.wrappedValue) },
                        write: { n in if let v = _scrollValue(V.self, n) { binding.wrappedValue = v } },
                        readCategory: { _chartCategory(binding.wrappedValue) },
                        writeCategory: { c in if let v = _plottable(V.self, from: .category(c)) { binding.wrappedValue = v } })
}

/// A scroll position as the binding's type: the number, the nearest whole number for an
/// integer binding, or the date that many seconds after the reference date.
func _scrollValue<V: Plottable>(_ type: V.Type, _ n: Double) -> V? {
    _plottable(V.self, from: .number(n)) ?? _plottable(V.self, from: .number(n.rounded()))
        ?? _plottable(V.self, from: .date(Date(timeIntervalSinceReferenceDate: n)))
}

/// A plottable value as a category of an axis of categories (a number as its label reads), or
/// nil for a date.
func _chartCategory(_ value: some Plottable) -> String? {
    switch value.primitivePlottable._plotValue {
    case .category(let c): return c
    case .number(let n): return _formatNumber(n)
    case .date: return nil
    }
}

/// A plottable value as a number along a continuous axis, or nil for a category.
func _chartNumber(_ value: some Plottable) -> Double? {
    switch value.primitivePlottable._plotValue {
    case .number(let n): return n
    case .date(let d): return d.timeIntervalSinceReferenceDate
    case .category: return nil
    }
}

/// A selection modifier's binding, as a press in the plot area sets it: `changed` hears where the
/// press started and where it is now, in the plot's coordinates; `ended` hears it lift.
package struct _ChartSelection {
    package enum Kind { case x, y, xRange, yRange, angle }
    let kind: Kind
    let changed: @MainActor (ChartProxy, CGPoint, CGPoint) -> Void
    let ended: @MainActor () -> Void
}

struct _ChartConfigurationKey: EnvironmentKey {
    static var defaultValue: _ChartConfiguration { _ChartConfiguration() }
}

extension EnvironmentValues {
    package var _chartConfiguration: _ChartConfiguration {
        get { self[_ChartConfigurationKey.self] }
        set { self[_ChartConfigurationKey.self] = newValue }
    }
}

/// The plot area view `chartPlotStyle` receives.
public struct ChartPlotContent: View {
    let content: AnyView
    public var body: some View { content }
}

/// A view modifier on `_ChartConfiguration`.
struct _ChartConfigurationModifier: ViewModifier {
    let change: (inout _ChartConfiguration) -> Void
    func body(content: Content) -> some View {
        content.transformEnvironment(\._chartConfiguration) { change(&$0) }
    }
}

extension View {
    func _chart(_ change: @escaping (inout _ChartConfiguration) -> Void) -> some View {
        modifier(_ChartConfigurationModifier(change: change))
    }

    /// Configures the x axis of charts in this view.
    public func chartXAxis(_ visibility: Visibility) -> some View {
        _chart { $0.xAxis.visibility = visibility }
    }

    /// Styles the x axis's own view. The view is as large as the plot area and lies under
    /// the marks (measured, `charts/axis-styles`: a background fills the plot area, a border
    /// runs around it). A size the style gives the axis is not followed.
    public func chartXAxisStyle<Content: View>(@ViewBuilder content: @escaping (ChartAxisContent) -> Content) -> some View {
        _chart { $0.xAxisStyle = { AnyView(content($0)) } }
    }

    /// Styles the y axis's own view, as `chartXAxisStyle(content:)`; it lies over the x axis's.
    public func chartYAxisStyle<Content: View>(@ViewBuilder content: @escaping (ChartAxisContent) -> Content) -> some View {
        _chart { $0.yAxisStyle = { AnyView(content($0)) } }
    }

    public func chartXAxis<Content: AxisContent>(@AxisContentBuilder content: () -> Content) -> some View {
        let marks = content()._axisMarks
        return _chart { $0.xAxis.marks = marks }
    }

    public func chartYAxis(_ visibility: Visibility) -> some View {
        _chart { $0.yAxis.visibility = visibility }
    }

    public func chartYAxis<Content: AxisContent>(@AxisContentBuilder content: () -> Content) -> some View {
        let marks = content()._axisMarks
        return _chart { $0.yAxis.marks = marks }
    }

    /// Titles for the axes, placed by an annotation position (`.topLeading` puts the y title
    /// above the axis, as GoCycling's speed unit is).
    public func chartXAxisLabel(_ label: String, position: AnnotationPosition = .automatic, alignment: Alignment? = nil, spacing: CGFloat? = nil) -> some View {
        let view = AnyView(Text(label))
        return _chart { $0.xAxisLabelIsText = true; $0.xAxisLabel = view; $0.xAxis.labelPosition = position; $0.xAxis.labelAlignment = alignment; $0.xAxis.labelSpacing = spacing }
    }

    public func chartXAxisLabel<V: View>(position: AnnotationPosition = .automatic, alignment: Alignment? = nil, spacing: CGFloat? = nil, @ViewBuilder content: () -> V) -> some View {
        let view = AnyView(content()), isText = V.self == Text.self
        return _chart { $0.xAxisLabelIsText = isText; $0.xAxisLabel = view; $0.xAxis.labelPosition = position; $0.xAxis.labelAlignment = alignment; $0.xAxis.labelSpacing = spacing }
    }

    public func chartYAxisLabel(_ label: String, position: AnnotationPosition = .automatic, alignment: Alignment? = nil, spacing: CGFloat? = nil) -> some View {
        let view = AnyView(Text(label))
        return _chart { $0.yAxisLabelIsText = true; $0.yAxisLabel = view; $0.yAxis.labelPosition = position; $0.yAxis.labelAlignment = alignment; $0.yAxis.labelSpacing = spacing }
    }

    public func chartYAxisLabel<V: View>(position: AnnotationPosition = .automatic, alignment: Alignment? = nil, spacing: CGFloat? = nil, @ViewBuilder content: () -> V) -> some View {
        let view = AnyView(content()), isText = V.self == Text.self
        return _chart { $0.yAxisLabelIsText = isText; $0.yAxisLabel = view; $0.yAxis.labelPosition = position; $0.yAxis.labelAlignment = alignment; $0.yAxis.labelSpacing = spacing }
    }

    /// The legend's visibility and placement.
    public func chartLegend(_ visibility: Visibility) -> some View {
        _chart { $0.legend.visibility = visibility }
    }

    public func chartLegend(position: AnnotationPosition = .automatic, alignment: Alignment? = nil, spacing: CGFloat? = nil) -> some View {
        _chart { $0.legend.position = position == .automatic ? .bottom : position; $0.legend.alignment = alignment; $0.legend.spacing = spacing; $0.legend.content = nil }
    }

    public func chartLegend<V: View>(position: AnnotationPosition = .automatic, alignment: Alignment? = nil, spacing: CGFloat? = nil, @ViewBuilder content: () -> V) -> some View {
        let legend = AnyView(content())
        return _chart { $0.legend.position = position == .automatic ? .bottom : position; $0.legend.alignment = alignment; $0.legend.spacing = spacing; $0.legend.content = legend }
    }

    /// Colours per series value (`["Online": .blue, "Store": .green]`) or a palette in order.
    public func chartForegroundStyleScale<D: Plottable, S: ShapeStyle>(_ mapping: KeyValuePairs<D, S>) -> some View {
        let styles = mapping.map { ($0.key.primitivePlottable._plotValue.seriesName, AnyShapeStyle($0.value)) }
        return _chart { $0.foregroundStyles = styles }
    }

    /// Colours sampled from a gradient: numeric series by their value across the gradient,
    /// the others evenly in order.
    public func chartForegroundStyleScale(range: Gradient, type: ScaleType? = nil) -> some View {
        _chart { $0.foregroundGradient = range }
    }

    public func chartForegroundStyleScale<D: Plottable>(domain: ClosedRange<D>, range: Gradient, type: ScaleType? = nil) -> some View {
        let bounds = (domain.lowerBound.primitivePlottable._plotValue.number, domain.upperBound.primitivePlottable._plotValue.number)
        return _chart {
            $0.foregroundGradient = range
            if let low = bounds.0, let high = bounds.1 { $0.foregroundGradientDomain = low...high }
        }
    }

    public func chartForegroundStyleScale<S: ShapeStyle>(range: [S]) -> some View {
        let palette = range.map { AnyShapeStyle($0) }
        return _chart { $0.foregroundPalette = palette }
    }

    public func chartForegroundStyleScale<D: Plottable, S: ShapeStyle>(domain: [D], range: [S]) -> some View {
        let styles = zip(domain, range).map { ($0.primitivePlottable._plotValue.seriesName, AnyShapeStyle($1)) }
        return _chart { $0.foregroundStyles = styles }
    }

    public func chartForegroundStyleScale<S: ShapeStyle>(_ mapping: @escaping (String) -> S) -> some View {
        _chart { _ in }
    }

    /// Styles the plot area (its frame, background, clipping).
    public func chartPlotStyle<V: View>(@ViewBuilder content: @escaping (ChartPlotContent) -> V) -> some View {
        _chart { $0.plotStyle = { AnyView(content($0)) } }
    }

    /// Views over and under the plot with a proxy for its geometry.
    public func chartOverlay<V: View>(alignment: Alignment = .center, @ViewBuilder content: @escaping (ChartProxy) -> V) -> some View {
        _chart { $0.overlay = { AnyView(content($0)) } }
    }

    public func chartBackground<V: View>(alignment: Alignment = .center, @ViewBuilder content: @escaping (ChartProxy) -> V) -> some View {
        _chart { $0.background = { AnyView(content($0)) } }
    }

    /// The axes the chart scrolls along. At rest a scrollable axis of numbers shows the start
    /// of its domain (the top of a vertical one): the visible domain's length, or a third of
    /// the domain (measured, `charts/axis-styles`). A drag in the plot area scrolls a numeric
    /// axis's window along its domain, and a horizontal axis of dates the same way (a date
    /// axis's visible length is in seconds). With a visible length, a vertical axis of dates
    /// scrolls too, down from its earliest date, and an axis of categories scrolls by
    /// categories; without one, either shows all of its domain.
    public func chartScrollableAxes(_ axes: Axis.Set) -> some View { _chart { $0.scrollableAxes = axes } }
    public func chartXVisibleDomain(length: some Numeric) -> some View {
        let value = _chartLength(length)
        return _chart { $0.xVisibleLength = value }
    }
    /// The start of a scrollable x axis's window, which a drag in the plot area moves. On an
    /// axis of categories the binding holds the category at the window's leading edge: setting
    /// it scrolls there, and a scroll sets it.
    public func chartScrollPosition<V: Plottable>(x: Binding<V>) -> some View {
        _chart { $0.xScrollBinding = _chartScrollBinding(x) }
    }
    public func chartScrollPosition<V: Plottable>(y: Binding<V>) -> some View {
        _chart { $0.yScrollBinding = _chartScrollBinding(y) }
    }
    /// Where a scrollable axis's window starts before any scroll: a number or a date on a
    /// continuous axis, the category at the leading edge (the top of a vertical axis) on an
    /// axis of categories, as Apple's does.
    public func chartScrollPosition(initialX: some Plottable) -> some View {
        let start = _chartNumber(initialX), category = _chartCategory(initialX)
        return _chart {
            $0.xScrollStart = start
            $0.xScrollCategory = category
        }
    }
    public func chartScrollPosition(initialY: some Plottable) -> some View {
        let start = _chartNumber(initialY), category = _chartCategory(initialY)
        return _chart {
            $0.yScrollStart = start
            $0.yScrollCategory = category
        }
    }
    /// The x value under a press in the plot area, as the finger or pointer drags; nil again
    /// when it lifts.
    public func chartXSelection<V: Plottable>(value: Binding<V?>) -> some View {
        _chart { $0.selections.append(_ChartSelection(kind: .x, changed: { proxy, _, point in value.wrappedValue = proxy.value(atX: point.x, as: V.self) },
                                                      ended: { value.wrappedValue = nil })) }
    }

    /// The y value under a press in the plot area; nil again when it lifts.
    public func chartYSelection<V: Plottable>(value: Binding<V?>) -> some View {
        _chart { $0.selections.append(_ChartSelection(kind: .y, changed: { proxy, _, point in value.wrappedValue = proxy.value(atY: point.y, as: V.self) },
                                                      ended: { value.wrappedValue = nil })) }
    }

    /// The x values between where a press in the plot area started and where it is now; nil
    /// again when it lifts.
    public func chartXSelection<V: Plottable>(range: Binding<ClosedRange<V>?>) -> some View {
        _chart { $0.selections.append(_ChartSelection(kind: .xRange, changed: { proxy, start, point in
            guard let a = proxy.value(atX: start.x, as: V.self), let b = proxy.value(atX: point.x, as: V.self) else { return }
            range.wrappedValue = a <= b ? a...b : b...a
        }, ended: { range.wrappedValue = nil })) }
    }

    /// The y values between where a press in the plot area started and where it is now.
    public func chartYSelection<V: Plottable>(range: Binding<ClosedRange<V>?>) -> some View {
        _chart { $0.selections.append(_ChartSelection(kind: .yRange, changed: { proxy, start, point in
            guard let a = proxy.value(atY: start.y, as: V.self), let b = proxy.value(atY: point.y, as: V.self) else { return }
            range.wrappedValue = a <= b ? a...b : b...a
        }, ended: { range.wrappedValue = nil })) }
    }

    /// The running total of a pie's sector values at the angle of a press in the plot area,
    /// clockwise from the top (the app finds the sector it falls in); nil again when it lifts.
    public func chartAngleSelection<V: Plottable>(value: Binding<V?>) -> some View {
        _chart { $0.selections.append(_ChartSelection(kind: .angle, changed: { proxy, _, point in
            value.wrappedValue = proxy._angleValue(at: point).flatMap { _plottable(V.self, from: .number($0)) }
        }, ended: { value.wrappedValue = nil })) }
    }

    /// The app's gesture over the plot area, made with the chart's proxy, in place of the
    /// selection's press.
    public func chartGesture(_ gesture: @escaping (ChartProxy) -> some Gesture) -> some View {
        _chart { $0.gesture = { proxy in AnyGesture(gesture(proxy).map { _ in () }) } }
    }
}

/// The view of a chart's axis that `chartXAxisStyle(content:)` and `chartYAxisStyle(content:)`
/// hand their closure.
@MainActor @preconcurrency
public struct ChartAxisContent: View {
    nonisolated init() {}
    public var body: some View { Color.clear }
}

/// A visible domain's length as a number.
func _chartLength(_ length: some Numeric) -> Double? {
    if let value = length as? any BinaryFloatingPoint { return Double(value) }
    if let value = length as? any BinaryInteger { return Double(value) }
    return nil
}
