// Scroll target behaviors for charts (`chartScrollTargetBehavior(_:)`): the value-aligned
// behavior and its options. When a drag in a scrollable chart lifts, the chart asks the behavior
// where the throw should come to rest, in the content coordinates of the whole scrollable domain
// (the scrolling itself is in Axis.swift and Chart.swift).
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif
import SwiftUI

/// A type that configures the scroll behavior of charts.
public protocol ChartScrollTargetBehavior: ScrollTargetBehavior {
    func updateTarget(_ target: inout ScrollTarget, context: ChartScrollTargetBehaviorContext)
}

extension ChartScrollTargetBehavior {
    /// A chart behavior outside a chart has no chart to align to: the target stays as proposed.
    public func updateTarget(_ target: inout ScrollTarget, context: ScrollTargetBehaviorContext) {}
}

/// Contextual information that you can use to determine how to best adjust how charts scroll.
@dynamicMemberLookup
public struct ChartScrollTargetBehaviorContext {
    /// The chart proxy that you use to access the scales and plot area of the chart.
    public var chartProxy: ChartProxy
    package var scrollContext: ScrollTargetBehaviorContext

    package init(chartProxy: ChartProxy, scrollContext: ScrollTargetBehaviorContext) {
        self.chartProxy = chartProxy
        self.scrollContext = scrollContext
    }

    public subscript<T>(dynamicMember keyPath: KeyPath<ScrollTargetBehaviorContext, T>) -> T {
        scrollContext[keyPath: keyPath]
    }
}

/// How the value-aligned chart scroll target behavior aligns to major values on a swipe.
public struct MajorValueAlignment<Value: Plottable> {
    package enum Kind {
        case page
        case unit(Value)
        case matching(DateComponents)
    }
    package let kind: Kind

    /// The size of the visible domain, which is a page.
    public static var page: MajorValueAlignment<Value> { MajorValueAlignment(kind: .page) }
    /// Align to multiples of `unit`.
    public static func unit(_ unit: Value) -> MajorValueAlignment<Value> { MajorValueAlignment(kind: .unit(unit)) }
    /// Align to dates matching the calendar components.
    public static func matching(_ components: DateComponents) -> MajorValueAlignment<Value> { MajorValueAlignment(kind: .matching(components)) }
}

/// The amount of marks that can be scrolled at a time.
public struct ValueAlignedLimitBehavior: Hashable, Sendable {
    package enum Kind: Hashable, Sendable { case automatic, always, never }
    package let kind: Kind

    /// Limits scrolls on platforms whose charts page by default.
    public static var automatic: ValueAlignedLimitBehavior { ValueAlignedLimitBehavior(kind: .automatic) }
    /// Always limits a scroll to a nearby value.
    public static var always: ValueAlignedLimitBehavior { ValueAlignedLimitBehavior(kind: .always) }
    /// Never limits a scroll.
    public static var never: ValueAlignedLimitBehavior { ValueAlignedLimitBehavior(kind: .never) }
}

/// A scroll target behavior that aligns to values spaced at regular intervals along the
/// scrollable axes.
public struct ValueAlignedChartScrollTargetBehavior: ChartScrollTargetBehavior {
    /// The alignment along one axis: a calendar match for dates, or a numeric unit.
    package enum Spacing {
        case matching(DateComponents)
        case unit(Double)
    }
    package enum Major {
        case page
        case matching(DateComponents)
        case unit(Double)
    }
    package let x: Spacing?
    package let y: Spacing?
    package let xMajor: Major?
    package let yMajor: Major?
    package let limitBehavior: ValueAlignedLimitBehavior

    private static func major<V: Plottable>(_ alignment: MajorValueAlignment<V>?) -> Major? {
        switch alignment?.kind {
        case nil: return nil
        case .page: return .page
        case .matching(let components): return .matching(components)
        case .unit(let unit): return .unit(unit.primitivePlottable._plotValue.number ?? 0)
        }
    }

    private static func spacing<V: Plottable>(_ unit: V) -> Spacing {
        .unit(unit.primitivePlottable._plotValue.number ?? 0)
    }

    /// Aligns the scrolling axis to dates matching `matching`.
    public init(matching: DateComponents, majorAlignment: MajorValueAlignment<Date>? = nil,
                limitBehavior: ValueAlignedLimitBehavior = .automatic) {
        x = .matching(matching); y = .matching(matching)
        xMajor = Self.major(majorAlignment); yMajor = xMajor
        self.limitBehavior = limitBehavior
    }

    /// Aligns the scrolling axis to multiples of `unit`.
    public init<T: Plottable & Numeric>(unit: T, majorAlignment: MajorValueAlignment<T>? = nil,
                                        limitBehavior: ValueAlignedLimitBehavior = .automatic) {
        x = Self.spacing(unit); y = x
        xMajor = Self.major(majorAlignment); yMajor = xMajor
        self.limitBehavior = limitBehavior
    }

    public init(xMatching: DateComponents, yMatching: DateComponents,
                xMajorAlignment: MajorValueAlignment<Date>? = nil, yMajorAlignment: MajorValueAlignment<Date>? = nil,
                limitBehavior: ValueAlignedLimitBehavior = .automatic) {
        x = .matching(xMatching); y = .matching(yMatching)
        xMajor = Self.major(xMajorAlignment); yMajor = Self.major(yMajorAlignment)
        self.limitBehavior = limitBehavior
    }

    public init<Y: Plottable & Numeric>(xMatching: DateComponents, yUnit: Y,
                                        xMajorAlignment: MajorValueAlignment<Date>? = nil, yMajorAlignment: MajorValueAlignment<Y>? = nil,
                                        limitBehavior: ValueAlignedLimitBehavior = .automatic) {
        x = .matching(xMatching); y = Self.spacing(yUnit)
        xMajor = Self.major(xMajorAlignment); yMajor = Self.major(yMajorAlignment)
        self.limitBehavior = limitBehavior
    }

    public init<X: Plottable & Numeric>(xUnit: X, yMatching: DateComponents,
                                        xMajorAlignment: MajorValueAlignment<X>? = nil, yMajorAlignment: MajorValueAlignment<Date>? = nil,
                                        limitBehavior: ValueAlignedLimitBehavior = .automatic) {
        x = Self.spacing(xUnit); y = .matching(yMatching)
        xMajor = Self.major(xMajorAlignment); yMajor = Self.major(yMajorAlignment)
        self.limitBehavior = limitBehavior
    }

    public init<X: Plottable & Numeric, Y: Plottable & Numeric>(xUnit: X, yUnit: Y,
                                                                xMajorAlignment: MajorValueAlignment<X>? = nil, yMajorAlignment: MajorValueAlignment<Y>? = nil,
                                                                limitBehavior: ValueAlignedLimitBehavior = .automatic) {
        x = Self.spacing(xUnit); y = Self.spacing(yUnit)
        xMajor = Self.major(xMajorAlignment); yMajor = Self.major(yMajorAlignment)
        self.limitBehavior = limitBehavior
    }

    /// Moves the target to the nearest aligned value along each scrollable axis. A swipe (a
    /// throw faster than 500 points a second) lands on the nearest major value when the
    /// behavior has a major alignment; a limited scroll stops at the major value (or the page)
    /// next to where the drag began.
    public func updateTarget(_ target: inout ScrollTarget, context: ChartScrollTargetBehaviorContext) {
        let proxy = context.chartProxy
        let plot = proxy.geometry.plot
        let scroll = context.scrollContext
        if scroll.axes.contains(.horizontal), let axis = _ChartScrollAxis(proxy.model.x, points: plot.width, fromEnd: false) {
            let aligned = Self.align(axis.start(atOffset: target.rect.minX), from: axis.start(atOffset: scroll.startOffset.x), axis: axis,
                                     spacing: x, major: xMajor, swipe: abs(scroll.velocity.dx) > 500, limit: limitBehavior, calendar: proxy.model.x.calendar)
            target.rect.origin.x = axis.offset(ofStart: aligned)
        }
        // Dates run down a vertical axis, so its content starts at their low end.
        if scroll.axes.contains(.vertical), let axis = _ChartScrollAxis(proxy.model.y, points: plot.height, fromEnd: proxy.model.y.kind == .quantitative) {
            let aligned = Self.align(axis.start(atOffset: target.rect.minY), from: axis.start(atOffset: scroll.startOffset.y), axis: axis,
                                     spacing: y, major: yMajor, swipe: abs(scroll.velocity.dy) > 500, limit: limitBehavior, calendar: proxy.model.y.calendar)
            target.rect.origin.y = axis.offset(ofStart: aligned)
        }
    }

    /// Where a window that would rest at `proposed` (its start, along one axis) settles: kept
    /// between the major values around `origin` when scrolls are limited, then moved to the
    /// nearest major value on a swipe or the nearest aligned value otherwise, inside the domain.
    package static func align(_ proposed: Double, from origin: Double, axis: _ChartScrollAxis, spacing: Spacing?, major: Major?,
                              swipe: Bool, limit: ValueAlignedLimitBehavior, calendar: Calendar) -> Double {
        var value = proposed
        if limit.kind == .always {
            let around = neighbors(of: origin, major: major, length: axis.length, calendar: calendar)
            value = min(max(value, around.lowerBound), around.upperBound)
        }
        if swipe, let major {
            switch major {
            case .page: value = origin + ((value - origin) / axis.length).rounded() * axis.length
            case .unit(let unit): value = nearest(value, unit: unit)
            case .matching(let components): value = nearest(value, matching: components, calendar: calendar)
            }
        } else if let spacing {
            switch spacing {
            case .unit(let unit): value = nearest(value, unit: unit)
            case .matching(let components): value = nearest(value, matching: components, calendar: calendar)
            }
        }
        return axis.clamped(value)
    }

    /// The major values just before and after `origin`: a page either side without a major
    /// alignment.
    static func neighbors(of origin: Double, major: Major?, length: Double, calendar: Calendar) -> ClosedRange<Double> {
        switch major {
        case .unit(let unit) where unit > 0:
            let below = (origin / unit - 1e-9).rounded(.up) * unit - unit
            let above = (origin / unit + 1e-9).rounded(.down) * unit + unit
            return below...above
        case .matching(let components):
            let date = Date(timeIntervalSinceReferenceDate: origin)
            let below = _matchingDate(components, from: date, forward: false, including: false, calendar: calendar)?.timeIntervalSinceReferenceDate ?? origin - length
            let above = _matchingDate(components, from: date, forward: true, including: false, calendar: calendar)?.timeIntervalSinceReferenceDate ?? origin + length
            return min(below, origin)...max(above, origin)
        default:
            return (origin - length)...(origin + length)
        }
    }

    static func nearest(_ value: Double, unit: Double) -> Double {
        unit > 0 ? (value / unit).rounded() * unit : value
    }

    static func nearest(_ value: Double, matching components: DateComponents, calendar: Calendar) -> Double {
        let date = Date(timeIntervalSinceReferenceDate: value)
        let candidates = [_matchingDate(components, from: date, forward: false, including: true, calendar: calendar),
                          _matchingDate(components, from: date, forward: true, including: true, calendar: calendar)].compactMap { $0?.timeIntervalSinceReferenceDate }
        return candidates.min { abs($0 - value) < abs($1 - value) } ?? value
    }

    public func properties(context: ScrollTargetBehaviorPropertiesContext) -> ScrollTargetBehaviorProperties {
        var properties = ScrollTargetBehaviorProperties()
        properties.limitsScrolls = limitBehavior.kind == .always
        return properties
    }
}

extension ChartScrollTargetBehavior where Self == ValueAlignedChartScrollTargetBehavior {
    public static func valueAligned(matching: DateComponents, majorAlignment: MajorValueAlignment<Date>? = nil,
                                    limitBehavior: ValueAlignedLimitBehavior = .automatic) -> ValueAlignedChartScrollTargetBehavior {
        ValueAlignedChartScrollTargetBehavior(matching: matching, majorAlignment: majorAlignment, limitBehavior: limitBehavior)
    }

    public static func valueAligned<P: Plottable & Numeric>(unit: P, majorAlignment: MajorValueAlignment<P>? = nil,
                                                            limitBehavior: ValueAlignedLimitBehavior = .automatic) -> ValueAlignedChartScrollTargetBehavior {
        ValueAlignedChartScrollTargetBehavior(unit: unit, majorAlignment: majorAlignment, limitBehavior: limitBehavior)
    }

    public static func valueAligned(xMatching: DateComponents, yMatching: DateComponents,
                                    xMajorAlignment: MajorValueAlignment<Date>? = nil, yMajorAlignment: MajorValueAlignment<Date>? = nil,
                                    limitBehavior: ValueAlignedLimitBehavior = .automatic) -> ValueAlignedChartScrollTargetBehavior {
        ValueAlignedChartScrollTargetBehavior(xMatching: xMatching, yMatching: yMatching, xMajorAlignment: xMajorAlignment,
                                              yMajorAlignment: yMajorAlignment, limitBehavior: limitBehavior)
    }

    public static func valueAligned<Y: Plottable & Numeric>(xMatching: DateComponents, yUnit: Y,
                                                            xMajorAlignment: MajorValueAlignment<Date>? = nil, yMajorAlignment: MajorValueAlignment<Y>? = nil,
                                                            limitBehavior: ValueAlignedLimitBehavior = .automatic) -> ValueAlignedChartScrollTargetBehavior {
        ValueAlignedChartScrollTargetBehavior(xMatching: xMatching, yUnit: yUnit, xMajorAlignment: xMajorAlignment,
                                              yMajorAlignment: yMajorAlignment, limitBehavior: limitBehavior)
    }

    public static func valueAligned<X: Plottable & Numeric>(xUnit: X, yMatching: DateComponents,
                                                            xMajorAlignment: MajorValueAlignment<X>? = nil, yMajorAlignment: MajorValueAlignment<Date>? = nil,
                                                            limitBehavior: ValueAlignedLimitBehavior = .automatic) -> ValueAlignedChartScrollTargetBehavior {
        ValueAlignedChartScrollTargetBehavior(xUnit: xUnit, yMatching: yMatching, xMajorAlignment: xMajorAlignment,
                                              yMajorAlignment: yMajorAlignment, limitBehavior: limitBehavior)
    }

    public static func valueAligned<X: Plottable & Numeric, Y: Plottable & Numeric>(xUnit: X, yUnit: Y,
                                                                                    xMajorAlignment: MajorValueAlignment<X>? = nil, yMajorAlignment: MajorValueAlignment<Y>? = nil,
                                                                                    limitBehavior: ValueAlignedLimitBehavior = .automatic) -> ValueAlignedChartScrollTargetBehavior {
        ValueAlignedChartScrollTargetBehavior(xUnit: xUnit, yUnit: yUnit, xMajorAlignment: xMajorAlignment,
                                              yMajorAlignment: yMajorAlignment, limitBehavior: limitBehavior)
    }
}

extension View {
    /// Sets where scrollable charts in this view come to rest when a drag lifts. Without a
    /// behavior a chart stays where the drag left it.
    public func chartScrollTargetBehavior(_ behavior: some ChartScrollTargetBehavior) -> some View {
        _chart { $0.scrollTargetBehavior = behavior }
    }

    /// The length of the visible y domain of scrollable charts.
    public func chartYVisibleDomain(length: some Numeric) -> some View {
        let value = _chartLength(length)
        return _chart { $0.yVisibleLength = value }
    }
}

/// One scrollable axis of a chart as a scroll view sees it: the whole domain laid out as content
/// at the window's scale, a window's start (its lower value) as a content offset. Along x the
/// content starts at the domain's low end; along y at its high end, the top.
package struct _ChartScrollAxis {
    package let low: Double
    package let high: Double
    /// The window's length in values, and how many points a value spans.
    package let length: Double
    package let pointsPerValue: Double
    package let fromEnd: Bool

    package init?(_ scale: _Scale, points: CGFloat, fromEnd: Bool) {
        guard scale.window != nil else { return nil }
        let whole = scale.wholeDomain ?? scale.domain
        let length = scale.domain.upperBound - scale.domain.lowerBound
        guard length > 0, points > 0, whole.upperBound - whole.lowerBound >= length else { return nil }
        low = whole.lowerBound; high = whole.upperBound
        self.length = length
        pointsPerValue = Double(points) / length
        self.fromEnd = fromEnd
    }

    package func start(atOffset offset: CGFloat) -> Double {
        let values = Double(offset) / pointsPerValue
        return fromEnd ? high - length - values : low + values
    }

    package func offset(ofStart start: Double) -> CGFloat {
        CGFloat((fromEnd ? high - length - start : start - low) * pointsPerValue)
    }

    /// The whole domain's length in points.
    package var contentLength: CGFloat { CGFloat((high - low) * pointsPerValue) }

    package func clamped(_ start: Double) -> Double { min(max(start, low), high - length) }
}

/// The nearest date at or after (or before) `date` whose calendar fields match `components`, at
/// the start of the smallest field given (matching an hour of 0 is midnight); nil past a few
/// thousand steps or when no field is given.
package func _matchingDate(_ components: DateComponents, from date: Date, forward: Bool, including: Bool, calendar: Calendar) -> Date? {
    let fields: [(Calendar.Component, Int?)] = [(.year, components.year), (.month, components.month), (.day, components.day),
                                                (.weekday, components.weekday), (.hour, components.hour), (.minute, components.minute),
                                                (.second, components.second)]
    let given = fields.compactMap { field, value in value.map { (field, $0) } }
    guard let smallest = given.last?.0 else { return nil }
    let step: Calendar.Component = smallest == .weekday ? .day : smallest
    let kept: [Calendar.Component] = [.year, .month, .day, .hour, .minute, .second]
    let upTo = kept.firstIndex(of: step) ?? kept.count - 1
    var parts = calendar.dateComponents(Set(kept[...upTo]), from: date)
    parts.calendar = calendar
    guard var candidate = calendar.date(from: parts) else { return nil }
    // The floored date is before `date` unless `date` is already at a field's start.
    if forward && candidate < date { candidate = calendar.date(byAdding: step, value: 1, to: candidate) ?? candidate }
    for _ in 0..<4000 {
        let matches = given.allSatisfy { field, value in calendar.component(field, from: candidate) == value }
        if matches && (including || candidate != date) { return candidate }
        guard let next = calendar.date(byAdding: step, value: forward ? 1 : -1, to: candidate) else { return nil }
        candidate = next
    }
    return nil
}
