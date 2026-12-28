// The marks: bars, lines, points, areas, rules, rectangles and sectors, each an init per combination of
// dimensions Swift Charts offers (a value, a start and end, or none on an axis).
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif
import SwiftUI

/// What every mark holds: its record.
public protocol _RecordMark: ChartContent where Body == Never {
    var _record: _MarkRecord { get }
}

extension _RecordMark {
    public var body: Never { fatalError() }
    @MainActor public func _collect(into records: inout [_MarkRecord]) {
        var record = _record
        record.index = records.count
        records.append(record)
    }
}

extension _MarkRecord {
    mutating func setX<V: Plottable>(_ v: PlottableValue<V>) { x = v.plotValue; xLabel = v.label; xUnit = v.unit; xWhole = Self.isWhole(V.self) }
    mutating func setY<V: Plottable>(_ v: PlottableValue<V>) { y = v.plotValue; yLabel = v.label; yUnit = v.unit; yWhole = Self.isWhole(V.self) }
    mutating func setZ<V: Plottable>(_ v: PlottableValue<V>) { z = v.plotValue; zLabel = v.label }
    mutating func setXRange<V: Plottable>(_ start: PlottableValue<V>, _ end: PlottableValue<V>) {
        xStart = start.plotValue; xEnd = end.plotValue; xLabel = start.label; xWhole = Self.isWhole(V.self)
    }
    mutating func setYRange<V: Plottable>(_ start: PlottableValue<V>, _ end: PlottableValue<V>) {
        yStart = start.plotValue; yEnd = end.plotValue; yLabel = start.label; yWhole = Self.isWhole(V.self)
    }
    /// Whether a plottable type's values are whole numbers (`Int` and its kin), whose axis is
    /// never marked between them.
    static func isWhole<V: Plottable>(_: V.Type) -> Bool { V.PrimitivePlottable.self is any BinaryInteger.Type }
}

/// A bar: a band on one axis and a value (or range) on the other.
public struct BarMark: _RecordMark {
    public let _record: _MarkRecord

    public init<X: Plottable, Y: Plottable>(x: PlottableValue<X>, y: PlottableValue<Y>, width: MarkDimension = .automatic, height: MarkDimension = .automatic, stacking: MarkStackingMethod = .standard) {
        var r = _MarkRecord(kind: .bar); r.setX(x); r.setY(y); r.width = width; r.height = height; r.stacking = stacking; _record = r
    }

    public init<X: Plottable, Y: Plottable>(x: PlottableValue<X>, yStart: PlottableValue<Y>, yEnd: PlottableValue<Y>, width: MarkDimension = .automatic) {
        var r = _MarkRecord(kind: .bar); r.setX(x); r.setYRange(yStart, yEnd); r.width = width; _record = r
    }

    public init<X: Plottable, Y: Plottable>(xStart: PlottableValue<X>, xEnd: PlottableValue<X>, y: PlottableValue<Y>, height: MarkDimension = .automatic) {
        var r = _MarkRecord(kind: .bar); r.setXRange(xStart, xEnd); r.setY(y); r.height = height; _record = r
    }

    public init<X: Plottable, Y: Plottable>(xStart: PlottableValue<X>, xEnd: PlottableValue<X>, yStart: PlottableValue<Y>, yEnd: PlottableValue<Y>) {
        var r = _MarkRecord(kind: .bar); r.setXRange(xStart, xEnd); r.setYRange(yStart, yEnd); _record = r
    }

    /// A bar over the whole y axis (a single stacked column), or between two heights given
    /// in points from the plot's top.
    public init<X: Plottable>(x: PlottableValue<X>, yStart: CGFloat? = nil, yEnd: CGFloat? = nil, width: MarkDimension = .automatic, stacking: MarkStackingMethod = .standard) {
        var r = _MarkRecord(kind: .bar); r.setX(x); r.width = width; r.pointStart = yStart; r.pointEnd = yEnd; r.stacking = stacking; _record = r
    }

    /// A bar across the whole x axis, or between two points from the plot's leading edge.
    public init<Y: Plottable>(xStart: CGFloat? = nil, xEnd: CGFloat? = nil, y: PlottableValue<Y>, height: MarkDimension = .automatic, stacking: MarkStackingMethod = .standard) {
        var r = _MarkRecord(kind: .bar); r.setY(y); r.height = height; r.pointStart = xStart; r.pointEnd = xEnd; r.stacking = stacking; _record = r
    }
}

/// How marks sharing a position combine: summed one on the other (`standard`), as shares of
/// their total out of 100 (`normalized`), summed and centred on zero (`center`), or each from
/// zero, later marks over earlier ones (`unstacked`).
public enum MarkStackingMethod: Hashable, Sendable {
    case standard, normalized, center, unstacked
}

/// A line through the points of a series.
public struct LineMark: _RecordMark {
    public let _record: _MarkRecord

    public init<X: Plottable, Y: Plottable>(x: PlottableValue<X>, y: PlottableValue<Y>) {
        var r = _MarkRecord(kind: .line); r.setX(x); r.setY(y); _record = r
    }

    public init<X: Plottable, Y: Plottable, S: Plottable>(x: PlottableValue<X>, y: PlottableValue<Y>, series: PlottableValue<S>) {
        var r = _MarkRecord(kind: .line); r.setX(x); r.setY(y); r.dodge = series.plotValue.seriesName; _record = r
    }
}

/// A symbol at a point.
public struct PointMark: _RecordMark {
    public let _record: _MarkRecord

    public init<X: Plottable, Y: Plottable>(x: PlottableValue<X>, y: PlottableValue<Y>) {
        var r = _MarkRecord(kind: .point); r.setX(x); r.setY(y); _record = r
    }
}

/// The area under a series' line, or between two values.
public struct AreaMark: _RecordMark {
    public let _record: _MarkRecord

    public init<X: Plottable, Y: Plottable>(x: PlottableValue<X>, y: PlottableValue<Y>, stacking: MarkStackingMethod = .standard) {
        var r = _MarkRecord(kind: .area); r.setX(x); r.setY(y); r.stacking = stacking; _record = r
    }

    public init<X: Plottable, Y: Plottable>(x: PlottableValue<X>, yStart: PlottableValue<Y>, yEnd: PlottableValue<Y>) {
        var r = _MarkRecord(kind: .area); r.setX(x); r.setYRange(yStart, yEnd); _record = r
    }

    public init<X: Plottable, Y: Plottable, S: Plottable>(x: PlottableValue<X>, y: PlottableValue<Y>, series: PlottableValue<S>, stacking: MarkStackingMethod = .standard) {
        var r = _MarkRecord(kind: .area); r.setX(x); r.setY(y); r.dodge = series.plotValue.seriesName; r.stacking = stacking; _record = r
    }

    /// A band between two values per x, one band per series (FoodTruck's weather card).
    public init<X: Plottable, Y: Plottable, S: Plottable>(x: PlottableValue<X>, yStart: PlottableValue<Y>, yEnd: PlottableValue<Y>, series: PlottableValue<S>) {
        var r = _MarkRecord(kind: .area); r.setX(x); r.setYRange(yStart, yEnd); r.dodge = series.plotValue.seriesName; _record = r
    }

    public init<X: Plottable, Y: Plottable>(xStart: PlottableValue<X>, xEnd: PlottableValue<X>, y: PlottableValue<Y>) {
        var r = _MarkRecord(kind: .area); r.setXRange(xStart, xEnd); r.setY(y); _record = r
    }

    /// A band between two values per y, one band per series.
    public init<X: Plottable, Y: Plottable, S: Plottable>(xStart: PlottableValue<X>, xEnd: PlottableValue<X>, y: PlottableValue<Y>, series: PlottableValue<S>) {
        var r = _MarkRecord(kind: .area); r.setXRange(xStart, xEnd); r.setY(y); r.dodge = series.plotValue.seriesName; _record = r
    }
}

/// A line across the plot at a value, or between two values.
public struct RuleMark: _RecordMark {
    public let _record: _MarkRecord

    public init<X: Plottable>(x: PlottableValue<X>) {
        var r = _MarkRecord(kind: .rule); r.setX(x); _record = r
    }

    public init<Y: Plottable>(y: PlottableValue<Y>) {
        var r = _MarkRecord(kind: .rule); r.setY(y); _record = r
    }

    public init<X: Plottable, Y: Plottable>(x: PlottableValue<X>, yStart: PlottableValue<Y>, yEnd: PlottableValue<Y>) {
        var r = _MarkRecord(kind: .rule); r.setX(x); r.setYRange(yStart, yEnd); _record = r
    }

    public init<X: Plottable, Y: Plottable>(xStart: PlottableValue<X>, xEnd: PlottableValue<X>, y: PlottableValue<Y>) {
        var r = _MarkRecord(kind: .rule); r.setXRange(xStart, xEnd); r.setY(y); _record = r
    }

    public init<X: Plottable, Y: Plottable>(xStart: PlottableValue<X>, xEnd: PlottableValue<X>, yStart: PlottableValue<Y>, yEnd: PlottableValue<Y>) {
        var r = _MarkRecord(kind: .rule); r.setXRange(xStart, xEnd); r.setYRange(yStart, yEnd); _record = r
    }
}

/// A rectangle between two values on each axis, or a cell of two bands.
public struct RectangleMark: _RecordMark {
    public let _record: _MarkRecord

    public init<X: Plottable, Y: Plottable>(x: PlottableValue<X>, y: PlottableValue<Y>, width: MarkDimension = .automatic, height: MarkDimension = .automatic) {
        var r = _MarkRecord(kind: .rectangle); r.setX(x); r.setY(y); r.width = width; r.height = height; _record = r
    }

    public init<X: Plottable, Y: Plottable>(xStart: PlottableValue<X>, xEnd: PlottableValue<X>, yStart: PlottableValue<Y>, yEnd: PlottableValue<Y>) {
        var r = _MarkRecord(kind: .rectangle); r.setXRange(xStart, xEnd); r.setYRange(yStart, yEnd); _record = r
    }

    public init<X: Plottable, Y: Plottable>(x: PlottableValue<X>, yStart: PlottableValue<Y>, yEnd: PlottableValue<Y>, width: MarkDimension = .automatic) {
        var r = _MarkRecord(kind: .rectangle); r.setX(x); r.setYRange(yStart, yEnd); r.width = width; _record = r
    }

    public init<X: Plottable, Y: Plottable>(xStart: PlottableValue<X>, xEnd: PlottableValue<X>, y: PlottableValue<Y>, height: MarkDimension = .automatic) {
        var r = _MarkRecord(kind: .rectangle); r.setXRange(xStart, xEnd); r.setY(y); r.height = height; _record = r
    }

    /// A span between two x values across the plot's whole height.
    public init<X: Plottable>(xStart: PlottableValue<X>, xEnd: PlottableValue<X>) {
        var r = _MarkRecord(kind: .rectangle); r.setXRange(xStart, xEnd); _record = r
    }

    /// A span between two y values across the plot's whole width.
    public init<Y: Plottable>(yStart: PlottableValue<Y>, yEnd: PlottableValue<Y>) {
        var r = _MarkRecord(kind: .rectangle); r.setYRange(yStart, yEnd); _record = r
    }
}

/// A sector of a pie or donut chart: a share of the circle in proportion to its angle value.
public struct SectorMark: _RecordMark {
    public let _record: _MarkRecord

    public init<V: Plottable>(angle: PlottableValue<V>, innerRadius: MarkDimension = .automatic, outerRadius: MarkDimension = .automatic, angularInset: CGFloat? = nil) {
        var r = _MarkRecord(kind: .sector)
        r.angle = angle.plotValue
        r.innerRadius = innerRadius
        r.outerRadius = outerRadius
        r.angularInset = angularInset
        _record = r
    }
}
