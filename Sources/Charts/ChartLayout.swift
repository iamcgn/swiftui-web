// The scales and the geometry: records become positions in a plot rectangle. The rules are
// measured from Apple's Charts on macOS 27 (`charts/*` goldens, Docs/elements/Charts.md): a
// nominal axis is bands in order of appearance with bars 70 % wide, a quantitative one a
// "nice" domain including zero with four intervals (more past 240 pt) of 1, 2, 2.5 or 5 ×
// 10ⁿ; the axis labels are 11 pt secondary text (12 on iOS), 4 pt after a tick on the x axis
// and after the plot on the trailing y axis, 5 below the plot; grid lines are 1 pt primary at
// 13 %, dashed 3/3 vertically and solid horizontally.
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif
import SwiftUI
import WebGraphics

package enum _ScaleKind { case nominal, quantitative, temporal }

/// A tick: its value, the label text and its fraction along the axis (0 at the start).
package struct _Tick {
    package var value: _PlotValue
    package var label: String
    package var fraction: CGFloat
    /// A nominal tick spans a band: its start and end fractions.
    package var bandStart: CGFloat = 0
    package var bandEnd: CGFloat = 0
}

/// How a continuous scale spaces its values (`ScaleType`), measured against Swift Charts on
/// macOS 27 (`charts/scale-types`): positions are linear in the transformed value.
package enum _ScaleTransform: Equatable {
    case linear, log, squareRoot
    case power(Double)
    /// sign(v) · ln(1 + |v| · slope), d3's symlog with the constant 1 / slope.
    case symmetricLog(Double)

    package init(_ type: ScaleType?) {
        switch type?.kind {
        case .log: self = .log
        case .squareRoot: self = .squareRoot
        case .power(let exponent): self = exponent == 1 || exponent <= 0 ? .linear : .power(exponent)
        case .symmetricLog(let slope): self = .symmetricLog(slope.map { $0 > 0 ? $0 : 1 } ?? 1)
        default: self = .linear
        }
    }

    package func apply(_ v: Double) -> Double {
        switch self {
        case .linear: return v
        case .log: return v > 0 ? _log(v) / _log(10) : -.greatestFiniteMagnitude
        case .squareRoot: return v < 0 ? -(-v).squareRoot() : v.squareRoot()
        case .power(let exponent): return v < 0 ? -_exp(exponent * _log(-v)) : (v == 0 ? 0 : _exp(exponent * _log(v)))
        case .symmetricLog(let slope): return (v < 0 ? -1 : 1) * _log(1 + abs(v) * slope)
        }
    }

    package func invert(_ t: Double) -> Double {
        switch self {
        case .linear: return t
        case .log: return _exp(t * _log(10))
        case .squareRoot: return t < 0 ? -(t * t) : t * t
        case .power(let exponent): return t < 0 ? -_exp(_log(-t) / exponent) : (t == 0 ? 0 : _exp(_log(t) / exponent))
        case .symmetricLog(let slope): return (t < 0 ? -1 : 1) * (_exp(abs(t)) - 1) / slope
        }
    }
}

/// One axis's scale: its kind, categories or domain, and ticks.
package struct _Scale {
    /// The calendar whose weeks the weekly marks of a date axis start on: the environment's
    /// (measured, `charts/week-calendar`: a calendar starting on Monday marks Mondays). Outside
    /// a view it is a Gregorian calendar starting on Sunday, whatever the host's is.
    package var calendar: Calendar = _Scale.defaultCalendar
    package static let defaultCalendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.firstWeekday = 1
        return calendar
    }()
    package var kind: _ScaleKind = .quantitative
    package var categories: [String] = []
    package var domain: ClosedRange<Double> = 0...1
    /// A scrollable axis at rest shows a window of its domain: of the length given or a
    /// third of the domain, from the domain's start or (a vertical axis) its end; scrolled, from
    /// the start it was scrolled to, kept inside the domain.
    package var window: (length: Double?, fromEnd: Bool, start: Double?)?
    /// A scrollable axis of categories shows `count` of them from the one at `start` (an index,
    /// fractional while dragged): the bands are as wide as `count` of them fill the axis, and
    /// the others lie outside it.
    package var categoryWindow: (start: Double, count: Double)?
    /// The whole domain of a windowed scale, kept from its first finishing.
    package var wholeDomain: ClosedRange<Double>?
    package var unit: Calendar.Component?
    package var ticks: [_Tick] = []
    package var customValues: [_PlotValue]?
    /// The labels of given values outside a fixed domain: not drawn, but the labels' column
    /// is as wide as they need (measured, `charts/small-forms`).
    package var outsideLabels: [String] = []
    /// Nominal bands on the y axis run top to bottom.
    package var reversed = false
    package var transform = _ScaleTransform.linear
    /// The axis's data are whole numbers (`Int`): automatic marks never fall between them.
    package var whole = false
    /// `.automatic(reversed: true)`: a continuous domain runs from its upper bound.
    package var flipped = false
    /// A position range's padding at the axis's start (leading, or the bottom) and end, in
    /// points of the axis's length (`.plotDimension(startPadding:endPadding:)`).
    package var startPadding: CGFloat = 0
    package var endPadding: CGFloat = 0
    package var length: CGFloat = 0

    /// A range of points the scale maps onto, from the plot's leading edge for x and from its
    /// top for y, the domain's lower end at the range's (`chartXScale(range: 40...200)`;
    /// measured, `charts/scale-ranges`). `pointsFromEnd` is set for the y scale, whose
    /// fractions run up from the plot's bottom.
    package var points: ClosedRange<CGFloat>?
    package var pointsFromEnd = false

    /// A fraction of the scale's range as a fraction of the axis: inside the range's padding,
    /// or along its range of points.
    package func placed(_ f: CGFloat) -> CGFloat {
        guard length > 0 else { return f }
        if let points {
            let at = points.lowerBound + f * (points.upperBound - points.lowerBound)
            return (pointsFromEnd ? length - at : at) / length
        }
        guard startPadding != 0 || endPadding != 0 else { return f }
        return (startPadding + f * (length - startPadding - endPadding)) / length
    }

    /// The fraction of the scale's range at a fraction of the axis.
    package func unplaced(_ f: CGFloat) -> CGFloat {
        guard length > 0 else { return f }
        if let points {
            guard points.upperBound > points.lowerBound else { return f }
            let at = pointsFromEnd ? length - f * length : f * length
            return (at - points.lowerBound) / (points.upperBound - points.lowerBound)
        }
        guard startPadding != 0 || endPadding != 0, length - startPadding - endPadding > 0 else { return f }
        return (f * length - startPadding) / (length - startPadding - endPadding)
    }

    package init() {}

    package var isNominal: Bool { kind == .nominal }

    /// The fraction along the axis for a value: a band's centre, or the linear position.
    package func fraction(of value: _PlotValue) -> CGFloat? {
        switch kind {
        case .nominal:
            guard let category = value.category ?? value.continuous.map({ _formatNumber($0) }), let i = categories.firstIndex(of: category) else { return nil }
            let f = (CGFloat(i) - shownCategories.start + 0.5) / shownCategories.count
            return placed(reversed ? 1 - f : f)
        case .quantitative, .temporal:
            guard let v = value.continuous else { return nil }
            let low = transform.apply(domain.lowerBound)
            let span = transform.apply(domain.upperBound) - low
            let f = span > 0 ? CGFloat((transform.apply(v) - low) / span) : 0.5
            return placed(flipped ? 1 - f : f)
        }
    }

    /// A band's extent in fractions.
    package func band(of value: _PlotValue) -> ClosedRange<CGFloat>? {
        guard isNominal, let category = value.category, let i = categories.firstIndex(of: category) else { return nil }
        let (start, n) = shownCategories
        let lower = (CGFloat(i) - start) / n, upper = (CGFloat(i + 1) - start) / n
        return reversed ? placed(1 - upper)...placed(1 - lower) : placed(lower)...placed(upper)
    }

    package var bandFraction: CGFloat { isNominal ? (placed(1) - placed(0)) / shownCategories.count : 0 }

    /// The first category along the axis (an index) and how many fill it: all of them, or a
    /// scrollable axis's window of them.
    private var shownCategories: (start: CGFloat, count: CGFloat) {
        if let window = categoryWindow, window.count > 0 { return (CGFloat(window.start), CGFloat(window.count)) }
        return (0, CGFloat(max(categories.count, 1)))
    }

    /// The value at a fraction of a continuous scale's range.
    private func continuous(at fraction: CGFloat) -> Double {
        let low = transform.apply(domain.lowerBound)
        return transform.invert(low + Double(flipped ? 1 - fraction : fraction) * (transform.apply(domain.upperBound) - low))
    }

    /// The value at a fraction (for `ChartProxy.value(atX:)`).
    package func value(at fraction: CGFloat) -> _PlotValue? {
        let fraction = unplaced(fraction)
        switch kind {
        case .nominal:
            guard !categories.isEmpty else { return nil }
            let f = reversed ? 1 - fraction : fraction
            let i = min(max(Int((f * shownCategories.count + shownCategories.start).rounded(.down)), 0), categories.count - 1)
            return .category(categories[i])
        case .quantitative:
            return .number(continuous(at: fraction))
        case .temporal:
            return .date(Date(timeIntervalSinceReferenceDate: continuous(at: fraction)))
        }
    }
}

/// The chart's resolved data: records with stacking applied, the scales and the series.
package struct _ChartModel {
    package var records: [_MarkRecord] = []
    package var x = _Scale()
    package var y = _Scale()
    /// Legend entries in order of appearance with their styles.
    package var series: [(name: String, style: AnyShapeStyle)] = []
    package var seriesLabel: String?
    /// Each series name's value as plotted (a date, number or string).
    package var seriesValues: [String: _PlotValue] = [:]
    package var symbolsBySeries: [String: _SymbolShape] = [:]
    /// The values of `symbol(by:)`, `lineStyle(by:)` in order of appearance, each line style
    /// value's stroke, and the sizes a symbol size legend shows (`charts/legend-scales`).
    package var symbolNames: [String] = []
    package var styleNames: [String] = []
    package var lineStylesBySeries: [String: StrokeStyle] = [:]
    package var sizeLegend: [(label: String, area: CGFloat)] = []
    /// The symbol scale's own symbols in order (measured, `charts/legend-scales`): seven, then
    /// they repeat.
    package static let symbolOrder: [_SymbolShape] = [.circle, .cross, .triangle, .plus, .square, .asterisk, .diamond]
    /// On lines the symbols of `symbol(by:)` are the five with an inside, in this order
    /// (measured, `charts/line-symbols`: nine lines repeat them from the sixth).
    package static let lineSymbolOrder: [_SymbolShape] = [.circle, .square, .triangle, .diamond, .pentagon]
    /// A chart of sectors is a pie or donut: no axes or grid, the circle in the whole plot.
    package var isPie: Bool { records.contains { $0.kind == .sector } }

    /// The categorical palette: the system colours in Swift Charts' order. The sixth is teal,
    /// (0, 195, 208), on both systems, not cyan (`charts/legend-wraps`, `ios/charts/legend-wraps`).
    /// Seven, then the first again (measured, `charts/legend-wraps`: the eighth of nine series
    /// is blue, the ninth green).
    package static let palette: [Color] = [.blue, .green, .orange, .purple, .red, .teal, .yellow]
    /// Marks without a series paint the platform's accent: (0, 122, 255) on a Mac in both
    /// appearances, (0, 136, 255) and in the dark (0, 145, 255) on an iPhone (the systems' own
    /// `controlAccentColor` and `tintColor`, macOS 27.0.1 and iOS 27.2; `charts/bar`,
    /// `dark/charts`, `ios/charts/bar`, `ios/dark/charts`).
    /// A `foregroundStyle` or an `accentColor` round the chart goes first; a `tint` does not
    /// reach them (`charts/chart-foreground`).
    package static func defaultColor(in environment: EnvironmentValues) -> Color {
        if let color = environment.foregroundColor ?? environment._accentColor { return color }
        let accent = environment.platformProfile.resolve(.accentColor, scheme: environment.colorScheme)
        return Color(red: accent.red, green: accent.green, blue: accent.blue, opacity: accent.alpha)
    }

    /// The calendar the chart's dates are read in: the environment's in a view, else
    /// `_Scale.defaultCalendar`.
    package var calendar: Calendar

    /// The records as given, when a function among them has no domain and the chart fixes none.
    private var openFunctions: [_MarkRecord]?

    package init(records: [_MarkRecord], configuration: _ChartConfiguration, calendar: Calendar = _Scale.defaultCalendar, functionAxis: ClosedRange<Double>? = nil) {
        self.calendar = calendar
        self.records = Self.sampleFunctions(records, configuration: configuration, axis: functionAxis, calendar: calendar)
        if configuration.xDomain == nil, records.contains(where: { $0.sampler != nil && $0.sampler?.domain == nil }) { openFunctions = records }
        resolveSeries(configuration)
        stack()
        x = Self.makeScale(records: self.records, axis: .horizontal, configured: configuration.xDomain, includesZero: configuration.xIncludesZero ?? (_ScaleTransform(configuration.xScaleType) == .log ? false : nil), modify: configuration.xModifyInferred, marks: configuration.xAxis.marks, calendar: calendar)
        y = Self.makeScale(records: self.records, axis: .vertical, configured: configuration.yDomain, includesZero: configuration.yIncludesZero ?? (_ScaleTransform(configuration.yScaleType) == .log ? false : nil), modify: configuration.yModifyInferred, marks: configuration.yAxis.marks, calendar: calendar)
        x.calendar = calendar; y.calendar = calendar
        if configuration.scrollableAxes.contains(.horizontal) {
            if x.kind == .nominal {
                x.categoryWindow = Self.categoryWindow(x, length: configuration.xVisibleLength, start: configuration.xScrollStart, category: configuration.xScrollCategory)
            } else {
                x.window = (configuration.xVisibleLength, false, configuration.xScrollStart)
            }
        }
        if configuration.scrollableAxes.contains(.vertical) {
            switch y.kind {
            case .nominal: y.categoryWindow = Self.categoryWindow(y, length: configuration.yVisibleLength, start: configuration.yScrollStart, category: configuration.yScrollCategory)
            case .quantitative: y.window = (configuration.yVisibleLength, true, configuration.yScrollStart)
            // Dates run down a vertical axis (below), so at rest it shows its earliest, at the top.
            // Without a visible length it shows its whole domain.
            case .temporal:
                if configuration.yVisibleLength != nil { y.window = (configuration.yVisibleLength, false, configuration.yScrollStart) }
            }
        }
        y.reversed = y.isNominal
        x.transform = _ScaleTransform(configuration.xScaleType); y.transform = _ScaleTransform(configuration.yScaleType)
        x.flipped = configuration.xReversed ?? false
        // Dates run down the y axis, as categories do (measured, `charts/date-forms`: 2024 at
        // the top, 2027 at the bottom).
        y.flipped = (configuration.yReversed ?? false) != (y.kind == .temporal)
        if let range = configuration.xRange { x.startPadding = range.startPadding; x.endPadding = range.endPadding }
        if let range = configuration.yRange { y.startPadding = range.startPadding; y.endPadding = range.endPadding }
        x.points = configuration.xPoints
        y.points = configuration.yPoints; y.pointsFromEnd = true
    }

    /// The window of a scrollable axis of categories: the visible domain's length of them, from
    /// the named category, or from a drag's start, kept inside the axis. Nil, so that every
    /// category shows, without a visible length.
    static func categoryWindow(_ scale: _Scale, length: Double?, start: Double?, category: String?) -> (start: Double, count: Double)? {
        let total = Double(scale.categories.count)
        guard total > 0, let length, length > 0 else { return nil }
        let shown = min(length, total)
        let index = category.flatMap { scale.categories.firstIndex(of: $0) }.map(Double.init)
        // A drag keeps its own, finer start while the category given is the one nearest it (the
        // one the drag wrote to a scroll position binding); a category given any other way (set
        // on the binding, or the initial one) moves the window to it.
        let from: Double
        if let start, let index, start.rounded() == index { from = start } else { from = index ?? start ?? 0 }
        return (min(max(from, 0), total - shown), shown)
    }

    /// Replaces each function plot's record with its samples: over the plot's own domain, else
    /// the chart's x domain. That is the fixed one, or `axis`, the finished axis of the other
    /// marks, or before the axis is finished their extent and zero; alone it is -10 to 10
    /// (measured on macOS 27.0.1 and iOS 27.2: beside points at 3 and 47 a function runs from 0
    /// to 60, without axes beside 2 and 9 from 0 to 9. Not followed: a function of its own scale
    /// alone, sin from -3π to 3π and exp(-x²) from -2 to 2).
    static func sampleFunctions(_ records: [_MarkRecord], configuration: _ChartConfiguration, axis: ClosedRange<Double>?, calendar: Calendar) -> [_MarkRecord] {
        guard records.contains(where: { $0.sampler != nil }) else { return records }
        var fallback = axis ?? -10...10
        if case .numbers(let range)? = configuration.xDomain {
            fallback = range
        } else if axis == nil {
            let others = sampled(records.filter { $0.sampler == nil || $0.sampler?.domain != nil }, over: fallback)
            if others.contains(where: { r in [r.x, r.xStart, r.xEnd].contains { $0?.number != nil } }) {
                let scale = makeScale(records: others, axis: .horizontal, configured: nil, includesZero: configuration.xIncludesZero, marks: nil, calendar: calendar)
                if scale.kind == .quantitative, scale.domain.lowerBound < scale.domain.upperBound { fallback = scale.domain }
            }
        }
        return sampled(records, over: fallback)
    }

    private static func sampled(_ records: [_MarkRecord], over fallback: ClosedRange<Double>) -> [_MarkRecord] {
        var out: [_MarkRecord] = []
        for (n, record) in records.enumerated() {
            guard let sampler = record.sampler else {
                var copy = record
                copy.index = out.count
                out.append(copy)
                continue
            }
            for (at, point) in zip(_FunctionSampler.fractions, sampler.sample(sampler.domain ?? fallback)) where point.x.isFinite && point.y.isFinite {
                var sample = record
                sample.sampler = nil
                sample.lineGroup = n
                sample.index = out.count
                sample.x = .number(point.x)
                if !_FunctionSampler.scaled.contains(at) { sample.unscaled = sampler.parametric ? [.horizontal, .vertical] : .vertical }
                if let end = point.yEnd {
                    guard end.isFinite else { continue }
                    sample.y = nil
                    sample.yStart = .number(point.y)
                    sample.yEnd = .number(end)
                } else {
                    sample.y = .number(point.y)
                }
                out.append(sample)
            }
        }
        return out
    }

    /// Samples the functions without a domain again over the finished x axis, for a chart `width`
    /// wide.
    package mutating func sampleFunctionsOverAxis(_ configuration: _ChartConfiguration, width: CGFloat) {
        guard let open = openFunctions, configuration.xAxis.visibility != .hidden, x.kind == .quantitative else { return }
        var axis = x
        Self.finish(&axis, length: max(width, 1), marks: configuration.xAxis.marks, fixedDomain: false)
        guard axis.domain != x.domain else { return }
        self = _ChartModel(records: open, configuration: configuration, calendar: calendar, functionAxis: axis.domain)
        openFunctions = nil
    }

    private mutating func resolveSeries(_ configuration: _ChartConfiguration) {
        var names: [String] = []
        for record in records {
            guard let s = record.series else { continue }
            if !names.contains(s) { names.append(s) }
            if seriesValues[s] == nil, let v = record.seriesValue { seriesValues[s] = v }
            if seriesLabel == nil { seriesLabel = record.seriesLabel }
        }
        if let fixed = configuration.foregroundStyles {
            // The scale's order is the mapping's, with unmapped values after it.
            var ordered = fixed.map(\.0)
            for n in names where !ordered.contains(n) { ordered.append(n) }
            names = ordered
        }
        let palette = configuration.foregroundPalette ?? Self.palette.map { AnyShapeStyle($0) }
        let sampled = configuration.foregroundGradient.map { Self.sample($0, names: names, domain: configuration.foregroundGradientDomain) }
        for (i, name) in names.enumerated() {
            let style = configuration.foregroundStyles?.first { $0.0 == name }?.1 ?? sampled?[i] ?? palette[i % max(palette.count, 1)]
            series.append((name, style))
        }
        if let symbols = configuration.symbolScale {
            for (name, symbol) in symbols { symbolsBySeries[name] = symbol }
        }
        // `symbol(by:)`: a symbol per value in order of appearance, unless the scale maps it.
        for record in records { if let s = record.symbolSeries, !symbolNames.contains(s) { symbolNames.append(s) } }
        // A chart with lines among those marks shows the lines' symbols in its legend; its
        // points keep the points' own (measured, `charts/line-symbols`).
        let onLines = records.contains { $0.symbolSeries != nil && $0.kind == .line }
        var unmapped: Set<String> = []
        for (index, name) in symbolNames.enumerated() where symbolsBySeries[name] == nil {
            unmapped.insert(name)
            symbolsBySeries[name] = onLines ? Self.lineSymbolOrder[index % Self.lineSymbolOrder.count] : Self.symbolOrder[index % Self.symbolOrder.count]
        }
        for i in records.indices {
            guard let s = records[i].symbolSeries, let symbol = symbolsBySeries[s] else { continue }
            if onLines, records[i].kind != .line, unmapped.contains(s), let index = symbolNames.firstIndex(of: s) {
                records[i].symbol = Self.symbolOrder[index % Self.symbolOrder.count]
            } else {
                records[i].symbol = symbol
            }
        }
        for i in records.indices where records[i].style == nil {
            if let s = records[i].series, let entry = series.first(where: { $0.name == s }) { records[i].style = entry.style }
            if let s = records[i].series, let symbol = symbolsBySeries[s] { records[i].symbol = symbol }
        }
        resolveSymbolSizes(configuration)
        resolveLineStyles(configuration)
    }

    /// The areas of a symbol size scale without a range, whatever the chart's size: nothing at
    /// the domain's lower bound, a circle about 39 pt across at its upper one.
    package static let defaultSymbolSizeRange: ClosedRange<CGFloat> = 0...1200

    /// `symbolSize(by:)` (measured, `charts/symbol-scales` and `charts/symbol-sizes`): the area is
    /// linear in the value, from the range's lower bound at the domain's to its upper bound at the
    /// domain's. The domain is the data's own values when a range is given, and takes in zero when
    /// none is: 26 of 1 to 26 is 1200 and 1 is 46, 10 of 10 to 20 is 600.
    private mutating func resolveSymbolSizes(_ configuration: _ChartConfiguration) {
        let sized = records.indices.filter { records[$0].sizeValue != nil }
        guard !sized.isEmpty else { return }
        let numbers = sized.compactMap { records[$0].sizeValue?.number }
        let least = numbers.min() ?? 0, greatest = numbers.max() ?? 1
        let domain = configuration.symbolSizeDomain ?? (configuration.symbolSizeRange == nil ? min(least, 0)...max(greatest, 0) : least...greatest)
        let range = configuration.symbolSizeRange ?? Self.defaultSymbolSizeRange
        func area(_ n: Double) -> CGFloat {
            let span = domain.upperBound - domain.lowerBound
            let t = span > 0 ? (n - domain.lowerBound) / span : 0.5
            return range.lowerBound + CGFloat(t) * (range.upperBound - range.lowerBound)
        }
        // The legend's sizes: the round values a few steps span the domain with, a circle
        // of each one's area, those of no area left out (1 to 36 shows 10, 20, 30 and 40).
        if configuration.symbolSizes == nil, configuration.symbolSizeMapping == nil, numbers.count == sized.count, domain.upperBound > domain.lowerBound {
            let step = Self.sizeLegendStep(domain.lowerBound, domain.upperBound)
            var value = (domain.lowerBound / step).rounded(.down) * step
            let last = (domain.upperBound / step).rounded(.up) * step
            while value <= last + step * 1e-6 {
                if area(value) > 0 { sizeLegend.append((_formatNumber(value, stride: step), area(value))) }
                value += step
            }
        }
        for i in sized {
            guard let value = records[i].sizeValue else { continue }
            if let fixed = configuration.symbolSizes?.first(where: { $0.0 == value.seriesName })?.1 ?? configuration.symbolSizeMapping?(value) {
                records[i].symbolSize = fixed
            } else if let n = value.number {
                let span = domain.upperBound - domain.lowerBound
                let t = span > 0 ? (n - domain.lowerBound) / span : 0.5
                records[i].symbolSize = max(range.lowerBound + CGFloat(t) * (range.upperBound - range.lowerBound), 0)
            }
        }
    }

    /// The line style scale's own styles in order (measured, `charts/symbol-scales` and
    /// `charts/scale-ranges`): solid, dashes of 4 with gaps of 4, dashes of 8 with gaps of 4,
    /// a dash of 8 and a dash of 2 with gaps of 4, and dots 3 apart, all 2 pt with round caps;
    /// the sixth value is solid again.
    package static func lineStyle(at index: Int) -> StrokeStyle {
        let dashes: [[CGFloat]] = [[], [4, 4], [8, 4], [8, 4, 2, 4], [0.01, 2.99]]
        return StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round, dash: dashes[index % dashes.count])
    }

    /// `lineStyle(by:)`: each value's marks take the scale's style for it, unless they set one.
    private mutating func resolveLineStyles(_ configuration: _ChartConfiguration) {
        var names: [String] = []
        for r in records { if let s = r.styleSeries, !names.contains(s) { names.append(s) } }
        guard !names.isEmpty else { return }
        styleNames = names
        for (index, name) in names.enumerated() {
            lineStylesBySeries[name] = configuration.lineStyles?.first(where: { $0.0 == name })?.1 ?? configuration.lineStyleMapping?(.category(name))
                ?? configuration.lineStyleRange.map { $0[index % $0.count] } ?? Self.lineStyle(at: index)
        }
        for i in records.indices where records[i].lineStyle == nil {
            guard let name = records[i].styleSeries, let index = names.firstIndex(of: name) else { continue }
            if let fixed = configuration.lineStyles?.first(where: { $0.0 == name })?.1 ?? configuration.lineStyleMapping?(.category(name)) {
                records[i].lineStyle = fixed
            } else if let range = configuration.lineStyleRange {
                records[i].lineStyle = range[index % range.count]
            } else {
                records[i].lineStyle = Self.lineStyle(at: index)
            }
        }
    }

    /// A colour per series from a gradient: where every series value is a number, by where it
    /// falls between the smallest and largest (or the scale's domain); otherwise evenly in order.
    /// The stops are mixed in sRGB in the light appearance.
    static func sample(_ gradient: Gradient, names: [String], domain: ClosedRange<Double>?) -> [AnyShapeStyle] {
        let stops = gradient.stops.sorted { $0.location < $1.location }
        guard !stops.isEmpty else { return [] }
        let environment = EnvironmentValues()
        let colors = stops.map { $0.color.resolve(in: environment) }
        func color(at t: Double) -> AnyShapeStyle {
            let t = min(max(t, 0), 1)
            var upper = stops.firstIndex { Double($0.location) >= t } ?? stops.count - 1
            if upper == 0 { upper = min(1, stops.count - 1) }
            let lower = max(upper - 1, 0)
            let a = Double(stops[lower].location), b = Double(stops[upper].location)
            let f = b > a ? min(max((t - a) / (b - a), 0), 1) : 0
            let c0 = colors[lower], c1 = colors[upper]
            return AnyShapeStyle(Color(red: c0.red + (c1.red - c0.red) * f, green: c0.green + (c1.green - c0.green) * f,
                                       blue: c0.blue + (c1.blue - c0.blue) * f, opacity: c0.alpha + (c1.alpha - c0.alpha) * f))
        }
        let numbers = names.compactMap { Double($0) }
        if numbers.count == names.count, let low = domain?.lowerBound ?? numbers.min(), let high = domain?.upperBound ?? numbers.max() {
            return numbers.map { color(at: high > low ? ($0 - low) / (high - low) : 0) }
        }
        return names.indices.map { color(at: names.count > 1 ? Double($0) / Double(names.count - 1) : 0) }
    }

    /// Bars and areas sharing a position stack by their series (positive values up, negative
    /// down) unless dodged, the way their stacking method says (measured, `charts/stacking`):
    /// `normalized` plots each value as its share of the position's total out of 100 (the
    /// larger of its gains and its losses, when it has both), `center` starts the stack half
    /// its total below zero, `unstacked` leaves every mark starting at zero. A stack's outer ends are the ones a bar rounds: the last bar's end,
    /// and the first bar's start in a centred stack.
    private mutating func stack() {
        func stacks(_ r: _MarkRecord) -> Bool {
            // An area's `series:` names its series and does not dodge it: such areas stack
            // (measured, `charts/plots`).
            // A function's area never does, with a series or beside marks: each fills from zero
            // (measured on macOS 27.0.1 and iOS 27.2).
            (r.kind == .bar || r.kind == .area) && r.stacking != .unstacked && r.lineGroup == nil
        }
        /// The position a record would stack at and its value, up y or (bars only) along x.
        func position(_ r: _MarkRecord) -> (key: String, value: Double, vertical: Bool)? {
            guard stacks(r) else { return nil }
            // A number's place is the number itself, not its label, which is rounded: marks
            // 1e-15 apart are two places (measured on macOS 27.0.1 and iOS 27.2). A date's is its calendar
            // unit when it has one, else the date itself.
            func place(_ value: _PlotValue, _ unit: Calendar.Component?) -> String {
                if let date = value.date {
                    return "\((unit.flatMap { _unitStart(calendar, $0, date) } ?? date).timeIntervalSinceReferenceDate)"
                }
                if let number = value.number { return "\(number + 0)" }   // -0 is 0
                return value.label
            }
            // Dodged marks stack with those of their own group only: three bars of one group
            // at one x reach their sum beside the other group's, and a dodged area stays on
            // the axis beside the other (`charts/dodge-sides`). An area's `series:` alone is
            // no group.
            let group = r.kind == .bar || r.positioned ? r.dodge.map { "|d:" + $0 } ?? "" : ""
            if let y = r.y?.number, r.yStart == nil, let x = r.x { return ("x:" + place(x, r.xUnit) + group, y, true) }
            if let x = r.x?.number, r.xStart == nil, let y = r.y, r.kind == .bar { return ("y:" + place(y, r.yUnit) + group, x, false) }
            return nil
        }
        // Marks of a series stack, and so do marks without one that share a position
        // (`charts/int-axis`: two bars at "a" reach their sum); a mark alone at its position
        // and without a series keeps its own value, unless its method is `center` or
        // `normalized`: such a bar alone is centred on zero, or reaches 100
        // (`charts/stack-corners`).
        var sharing: [String: Int] = [:]
        for r in records { if let p = position(r) { sharing[p.key, default: 0] += 1 } }
        func entry(_ r: _MarkRecord) -> (key: String, value: Double, vertical: Bool)? {
            // A dodged mark alone in its group at a position is left as it is.
            let dodged = (r.kind == .bar || r.positioned) && r.dodge != nil
            guard let p = position(r), (r.series != nil && !dodged) || (sharing[p.key] ?? 0) > 1 || (!dodged && (r.stacking == .center || r.stacking == .normalized)) else { return nil }
            return p
        }
        // What a position's values are shares of or centred on: a normalized stack's 100 is the
        // larger of its gains and its losses, a centred one spans the sum of its magnitudes.
        var gains: [String: Double] = [:], losses: [String: Double] = [:]
        for r in records {
            guard let e = entry(r), r.stacking != .standard else { continue }
            if e.value >= 0 { gains[e.key, default: 0] += e.value } else { losses[e.key, default: 0] -= e.value }
        }
        var positive: [String: Double] = [:]
        var negative: [String: Double] = [:]
        // The last record of each stack, whose end is the stack's outer end.
        var last: [String: Int] = [:]
        func place(_ i: Int, from rawStart: Double, by value: Double, vertical: Bool, plotted: (Double) -> Double) {
            let start = plotted(rawStart), end = plotted(rawStart + value)
            if vertical {
                records[i].yStart = .number(start); records[i].yEnd = .number(end)
            } else {
                records[i].xStart = .number(start); records[i].xEnd = .number(end)
            }
        }
        // A centred stack is one run of magnitudes from half its total below zero, the losses
        // first and then the gains, each in the data's order (`charts/stacking-signs`).
        let centred = records.indices.filter { records[$0].stacking == .center && entry(records[$0]) != nil }
        for i in centred.filter({ entry(records[$0])!.value < 0 }) + centred.filter({ entry(records[$0])!.value >= 0 }) {
            let e = entry(records[i])!
            let total = (gains[e.key] ?? 0) + (losses[e.key] ?? 0)
            let stackKey = "c" + e.key
            records[i].stacked = true
            records[i].roundsStart = last[stackKey] == nil
            if let previous = last[stackKey] {
                records[previous].roundsEnd = false
                records[previous].sharesStack = true
                records[i].sharesStack = true
            }
            last[stackKey] = i
            let rawStart = positive[stackKey] ?? -total / 2
            positive[stackKey] = rawStart + abs(e.value)
            place(i, from: rawStart, by: abs(e.value), vertical: e.vertical) { $0 }
        }
        for i in records.indices {
            let r = records[i]
            guard let e = entry(r), r.stacking != .center else { continue }
            let up = e.value >= 0
            let stackKey = (up ? "+" : "-") + e.key
            records[i].stacked = true
            records[i].roundsStart = false
            if let previous = last[stackKey] {
                records[previous].roundsEnd = false
                records[previous].sharesStack = true
                records[i].sharesStack = true
            }
            last[stackKey] = i
            // Running sums stay in the data's units, and a normalized value is its sum's share:
            // the last end is then total / total, exactly 100, where adding shares can pass it
            // and push the domain a step further.
            let total = max(gains[e.key] ?? 0, losses[e.key] ?? 0)
            let rawStart: Double
            if up {
                rawStart = positive[e.key] ?? 0
                positive[e.key] = rawStart + e.value
            } else {
                rawStart = negative[e.key] ?? 0
                negative[e.key] = rawStart + e.value
            }
            place(i, from: rawStart, by: e.value, vertical: e.vertical) { sum in
                r.stacking == .normalized ? (total > 0 ? sum / total * 100 : 0) : sum
            }
        }
    }

    private static func makeScale(records: [_MarkRecord], axis: Axis, configured: _ScaleDomain?, includesZero wantsZero: Bool?, modify: (([_PlotValue]) -> [_PlotValue])? = nil, marks: [AxisMarks]?, calendar: Calendar = _Scale.defaultCalendar) -> _Scale {
        var scale = _Scale()
        var values: [_PlotValue] = []
        var unit: Calendar.Component?
        var includesZero = false
        for r in records where !r.unscaled.contains(axis == .horizontal ? .horizontal : .vertical) {
            // A stacked mark spans its start and end; the value it was given is its length, not
            // a place on the axis (a centred stack of 45 and -30 reaches 37.5, not 45).
            var own: [_PlotValue?] = axis == .horizontal ? [r.x, r.xStart, r.xEnd] : [r.y, r.yStart, r.yEnd]
            if own[0]?.number != nil, own[1] != nil, own[2] != nil { own[0] = nil }
            values += own.compactMap { $0 }
            if axis == .horizontal, let u = r.xUnit { unit = u }
            if axis == .vertical, let u = r.yUnit { unit = u }
            // A date with a calendar unit spans the unit: the domain runs from the first
            // unit's start to the last one's end (measured, `charts/date-forms`: bars by the
            // day on 6 to 10 January have an axis to the 11th).
            if let u = axis == .horizontal ? r.xUnit : r.yUnit, let date = own[0]?.date, let start = _unitStart(calendar, u, date) {
                values.append(.date(start))
                if let end = calendar.date(byAdding: u, value: 1, to: start) { values.append(.date(end)) }
            }
            // A quantitative scale includes zero (Swift Charts' default for every mark), unless
            // `chartYScale(domain: .automatic(includesZero: false))` says not to.
            includesZero = wantsZero ?? true
        }
        scale.unit = unit
        let numeric = records.filter { r in (axis == .horizontal ? [r.x, r.xStart, r.xEnd] : [r.y, r.yStart, r.yEnd]).contains { $0?.number != nil } }
        scale.whole = !numeric.isEmpty && numeric.allSatisfy { axis == .horizontal ? $0.xWhole : $0.yWhole }
        switch configured {
        case .categories(let c):
            scale.kind = .nominal; scale.categories = c
        case .numbers(let range):
            scale.kind = .quantitative; scale.domain = range
        case .dates(let range):
            scale.kind = .temporal; scale.domain = range.lowerBound.timeIntervalSinceReferenceDate...range.upperBound.timeIntervalSinceReferenceDate
        case nil:
            if values.contains(where: { $0.category != nil }) {
                scale.kind = .nominal
                for v in values { if let c = v.category, !scale.categories.contains(c) { scale.categories.append(c) } }
            } else if values.contains(where: { $0.date != nil }) {
                scale.kind = .temporal
                let seconds = values.compactMap(\.continuous)
                scale.domain = (seconds.min() ?? 0)...(seconds.max() ?? 1)
            } else {
                scale.kind = .quantitative
                let numbers = values.compactMap(\.number)
                var lo = numbers.min() ?? 0, hi = numbers.max() ?? 1
                if includesZero || numbers.isEmpty { lo = min(lo, 0); hi = max(hi, 0) }
                scale.domain = lo...hi
            }
            // `.automatic(dataType:modifyInferredDomain:)`: the app's function changes the
            // inferred domain, and the scale spans what it returns.
            if let modify {
                let inferred: [_PlotValue]
                switch scale.kind {
                case .nominal: inferred = scale.categories.map { .category($0) }
                case .temporal: inferred = [scale.domain.lowerBound, scale.domain.upperBound].map { .date(Date(timeIntervalSinceReferenceDate: $0)) }
                case .quantitative: inferred = [.number(scale.domain.lowerBound), .number(scale.domain.upperBound)]
                }
                switch _ScaleDomain(values: modify(inferred)) {
                case .categories(let c)?: scale.kind = .nominal; scale.categories = c
                case .numbers(let range)?: scale.kind = .quantitative; scale.domain = range
                case .dates(let range)?: scale.kind = .temporal; scale.domain = range.lowerBound.timeIntervalSinceReferenceDate...range.upperBound.timeIntervalSinceReferenceDate
                case nil: break
                }
            }
        }
        if let m = marks?.first, case .values(let v) = m.values.kind { scale.customValues = v }
        return scale
    }

    /// Finalises a scale for an axis length: the nice domain and the ticks.
    package static func finish(_ scale: inout _Scale, length: CGFloat, marks: [AxisMarks]?, fixedDomain: Bool) {
        // A scrollable axis at rest (measured, `charts/axis-styles`): without a visible domain
        // it shows a third of its whole domain with the whole domain's marks (0 to 15 by 5
        // shows 0 to 5); with one, that length marked as a domain of its own (4 of 0 to 15
        // shows 0 to 4 by 1). A vertical axis shows its upper end.
        if let window = scale.window, scale.kind != .nominal, scale.transform == .linear {
            var whole = scale
            whole.window = nil
            if let kept = scale.wholeDomain { whole.domain = kept }
            finish(&whole, length: length, marks: marks, fixedDomain: fixedDomain && scale.wholeDomain == nil)
            let low = whole.domain.lowerBound, high = whole.domain.upperBound
            let shownLength = min(window.length.flatMap { $0 > 0 ? $0 : nil } ?? (high - low) / 3, high - low)
            if shownLength > 0 {
                let shown: ClosedRange<Double>
                if let start = window.start {
                    let from = min(max(start, low), high - shownLength)
                    shown = from...(from + shownLength)
                } else {
                    shown = window.fromEnd ? (high - shownLength)...high : low...(low + shownLength)
                }
                var part = whole
                part.domain = shown
                if window.length != nil {
                    finish(&part, length: length, marks: marks, fixedDomain: true)
                } else {
                    part.ticks = whole.ticks.compactMap { tick in
                        guard let fraction = part.fraction(of: tick.value), fraction > -1e-6, fraction < 1 + 1e-6 else { return nil }
                        var moved = tick
                        moved.fraction = fraction
                        return moved
                    }
                }
                part.window = window
                part.wholeDomain = whole.domain
                scale = part
                return
            }
        }
        let values = marks?.first?.values.kind ?? .automatic(desiredCount: nil)
        scale.length = length
        if scale.kind == .quantitative, scale.transform != .linear, finishTransformed(&scale, length: length, values: values, fixedDomain: fixedDomain) { return }
        switch scale.kind {
        case .nominal:
            scale.ticks = scale.categories.enumerated().map { i, c in
                let band = scale.band(of: .category(c)) ?? 0...1
                return _Tick(value: .category(c), label: c, fraction: scale.fraction(of: .category(c)) ?? 0, bandStart: band.lowerBound, bandEnd: band.upperBound)
            }
            // A window of the categories marks only those whose band's centre is in it.
            if scale.categoryWindow != nil { scale.ticks.removeAll { $0.fraction < -1e-6 || $0.fraction > 1 + 1e-6 } }
        case .quantitative:
            var lo = scale.domain.lowerBound, hi = scale.domain.upperBound
            var step: Double
            var roundLower = true, roundUpper = true
            switch values {
            case .strideBy(let s): step = s
            case .values(let v):
                let numbers = v.compactMap(\.number)
                if !fixedDomain, let mn = numbers.min(), let mx = numbers.max() { lo = min(lo, mn); hi = max(hi, mx) }
                scale.domain = lo...hi
                // A value outside a fixed domain has no mark (measured, `charts/small-forms`:
                // -2 and 24 on 0...22 leave neither a line nor a label).
                // Given values are written like marks a stride apart, the stride being the
                // least gap between them: by 0.5 "0", "0.5", "1.0"; 0.25 and 1.75 are "0" and
                // "2", 1.5 and 2.5 "2" and "2", 5.5 and 16.5 "6" and "16" (the same picture).
                let sorted = numbers.sorted()
                let gap = zip(sorted, sorted.dropFirst()).map { $1 - $0 }.filter { $0 > 0 }.min()
                scale.outsideLabels = numbers.filter { $0 < lo || $0 > hi }.map { n in gap.map { _formatNumber(n, stride: $0) } ?? _formatNumber(n) }
                scale.ticks = numbers.filter { $0 >= lo && $0 <= hi }.map { n in
                    _Tick(value: .number(n), label: gap.map { _formatNumber(n, stride: $0) } ?? _formatNumber(n), fraction: scale.fraction(of: .number(n)) ?? 0)
                }
                return
            default:
                var desiredCount: Int?, minimumStride: Double?
                if case .automatic(let d, let m, let rl, let ru) = values { desiredCount = d; minimumStride = m; roundLower = rl ?? true; roundUpper = ru ?? true }
                let intervals = max(1, (desiredCount.map { $0 - 1 }) ?? min(max(Int(length / 60), 4), 10))
                let span = hi - lo
                step = span > 0 ? niceStep(span / Double(intervals)) : niceStep(max(abs(hi), 1) / Double(intervals))
                if let m = minimumStride, m > 0 { step = max(step, niceStep(m)) }
                if scale.whole { step = max(step, 1) }
            }
            let dataLow = lo, dataHigh = hi
            if !fixedDomain {
                lo = roundLower ? (dataLow / step).rounded(.down) * step : dataLow
                hi = roundUpper ? (dataHigh / step).rounded(.up) * step : dataHigh
                if hi == lo { hi = lo + step }
            }
            // Automatic values: Swift Charts marks the axis with the step whose count of marks
            // is nearest the count wanted, four unless given; of two as near, the one with more
            // marks, and of two with as many, the smaller step. The steps are 1, 2 and 5 times
            // a power of ten, and 25 times one from 25 up (never 2.5 or 0.25). A domain of the
            // data's is rounded out to the step first; a fixed one is marked inside. The axis's
            // length plays no part. (Measured on macOS 27.0.1 over 60 domains at five sizes and
            // eight counts, Docs/elements/Charts.md.)
            if case .automatic(let desired, let minimumStride, _, _) = values, minimumStride == nil, dataHigh > dataLow {
                let wanted = max(desired ?? 4, 2)
                let top = Int((_log(dataHigh - dataLow) / _log(10)).rounded(.down)) + 1
                var best: (step: Double, lo: Double, hi: Double, count: Int)?
                for exponent in (top - 3)...top {
                    var power = 1.0
                    for _ in 0..<min(abs(exponent), 400) { power *= 10 }
                    if exponent < 0 { power = 1 / power }
                    for mantissa in [1, 2, 2.5, 5] where mantissa != 2.5 || exponent >= 1 {
                        let candidate = mantissa * power
                        // Whole-number data (`Int`) is never marked between its values (`charts/int-axis`).
                        if scale.whole, candidate < 1 { continue }
                        let low = !fixedDomain && roundLower ? (dataLow / candidate + 1e-9).rounded(.down) * candidate : dataLow
                        let high = !fixedDomain && roundUpper ? (dataHigh / candidate - 1e-9).rounded(.up) * candidate : dataHigh
                        let count = Int((high / candidate + 1e-9).rounded(.down)) - Int((low / candidate - 1e-9).rounded(.up)) + 1
                        guard count >= 2 || best == nil else { continue }
                        let better: Bool
                        if let best {
                            let d = abs(count - wanted), bd = abs(best.count - wanted)
                            better = d < bd || (d == bd && count > best.count)
                        } else { better = true }
                        if better { best = (candidate, low, high, count) }
                    }
                }
                if let best { step = best.step; lo = best.lo; hi = best.hi }
            }
            scale.domain = lo...hi
            func ticks(every step: Double) -> [_Tick] {
                var ticks: [_Tick] = []
                var v = (lo / step).rounded(.up) * step
                var guardCount = 0
                while v <= hi + step * 1e-9 && guardCount < 200 {
                    let rounded = (v / step).rounded() * step
                    var label = _formatNumber(rounded)
                    // Marks a stride apart are written with the decimal places of the stride's
                    // leading digit, the zero left bare (measured, `charts/axis-value-forms`:
                    // by 0.5 "0", "0.5", "1.0", "1.5", "2.0"; by 2.5 "0", "2", "5", "8", "10",
                    // halves to the even digit).
                    if case .strideBy = values, step > 0, rounded != 0 { label = _formatNumber(rounded, stride: step) }
                    ticks.append(_Tick(value: .number(rounded), label: label, fraction: scale.fraction(of: .number(rounded)) ?? 0))
                    v += step
                    guardCount += 1
                }
                // Automatic marks share their decimal places: 0, 0.5, 1.0, 1.5, 2.0, the zero
                // left bare (`charts/int-axis`).
                if case .automatic = values {
                    func places(_ label: String) -> Int { label.firstIndex(of: ".").map { label.distance(from: $0, to: label.endIndex) - 1 } ?? 0 }
                    let most = ticks.map { places($0.label) }.max() ?? 0
                    if most > 0 {
                        for i in ticks.indices where ticks[i].value.number != 0 {
                            let have = places(ticks[i].label)
                            guard have < most else { continue }
                            ticks[i].label += (have == 0 ? "." : "") + String(repeating: "0", count: most - have)
                        }
                    }
                }
                return ticks
            }
            scale.ticks = ticks(every: step)
            // A square root or power scale crowds its ticks at one end: while two are closer
            // than `minimumTickGap`, the step grows to the next nice one (`charts/scale-types`:
            // 0, 5, 10 under a squared scale 80 pt high, where a linear one has 2.5 and 7.5).
            if scale.transform != .linear, case .automatic = values {
                var rounds = 0
                while scale.ticks.count > 2, tooClose(scale.ticks, length: length), rounds < 8 {
                    step = niceStep(step * 1.01)
                    scale.ticks = ticks(every: step)
                    rounds += 1
                }
            }
        case .temporal:
            let lo = scale.domain.lowerBound, hi = scale.domain.upperBound
            let span = hi - lo
            var component: Calendar.Component = .day
            var count = 1
            let calendar = scale.calendar
            // Labels are written in the system's time zone whatever the calendar's is
            // (measured 2026-12-27: under a GMT calendar on a host six hours behind, the mark
            // at 1 January 2024 reads "2023").
            var labelCalendar = calendar
            labelCalendar.timeZone = TimeZone.current
            // The marks of a stride from the start of the unit holding the domain's start.
            // `seconds` is the stride's rough length: the walk stops without stepping past the
            // domain's end (a step of a century from today is past what a 32-bit calendar holds).
            func dates(every count: Int, _ component: Calendar.Component, seconds: Double = 0, limit: Int = 400) -> [Date] {
                var date = Date(timeIntervalSinceReferenceDate: lo)
                if component == .weekOfYear {
                    let day = _unitStart(calendar, .day, date) ?? date
                    let back = (calendar.component(.weekday, from: day) - calendar.firstWeekday + 7) % 7
                    date = calendar.date(byAdding: .day, value: -back, to: day) ?? day
                } else if let start = _unitStart(calendar, component, date) {
                    date = start
                }
                var found: [Date] = []
                var rounds = 0
                while date.timeIntervalSinceReferenceDate <= hi && rounds < limit {
                    if date.timeIntervalSinceReferenceDate >= lo - 1 { found.append(date) }
                    if date.timeIntervalSinceReferenceDate + seconds * 0.9 > hi { break }
                    guard let next = calendar.date(byAdding: component, value: count, to: date), next > date else { break }
                    date = next
                    rounds += 1
                }
                return found
            }
            var chosen: [Date]?
            if case .strideCalendar(let c, let n) = values { component = c; count = n }
            else {
                // As measured on Swift Charts (`charts/date-axis`): of the strides below, the one
                // whose count of marks is nearest four (or the desired count), more marks on a
                // tie: 5 hours are marked hourly, 30 every 12 hours, 3 days daily, 12 days
                // weekly, 6 weeks every two, 8 months every two, 3 years yearly, 14 every five.
                var wanted = 4
                if case .automatic(let desired?, _, _, _) = values { wanted = max(1, desired) }
                let strides: [(Calendar.Component, Int, Double)] = [
                    (.second, 1, 1), (.second, 5, 5), (.second, 15, 15), (.second, 30, 30),
                    (.minute, 1, 60), (.minute, 5, 300), (.minute, 15, 900), (.minute, 30, 1800),
                    (.hour, 1, 3600), (.hour, 3, 10800), (.hour, 6, 21600), (.hour, 12, 43200),
                    (.day, 1, 86400), (.day, 2, 172_800), (.weekOfYear, 1, 604_800), (.weekOfYear, 2, 1_209_600),
                    (.month, 1, 2_629_800), (.month, 2, 5_259_600), (.month, 3, 7_889_400), (.month, 6, 15_778_800),
                    (.year, 1, 31_557_600), (.year, 2, 63_115_200), (.year, 5, 157_788_000), (.year, 10, 315_576_000),
                    (.year, 20, 631_152_000), (.year, 50, 1_577_880_000), (.year, 100, 3_155_760_000),
                ]
                var best: (distance: Int, marks: Int)?
                for (unit, n, seconds) in strides where span / seconds <= 60 {
                    let found = dates(every: n, unit, seconds: seconds, limit: 80)
                    let distance = abs(found.count - wanted)
                    if best == nil || distance < best!.distance || (distance == best!.distance && found.count > best!.marks) {
                        best = (distance, found.count); component = unit; count = n; chosen = found
                    }
                }
            }
            if case .values(let v) = values {
                scale.ticks = v.compactMap { value in
                    guard let d = value.date else { return nil }
                    return _Tick(value: value, label: _formatDate(d, unit: component, calendar: labelCalendar), fraction: scale.fraction(of: value) ?? 0)
                }
                return
            }
            let found = chosen ?? dates(every: count, component)
            // Marks in more than one year carry the year.
            let years = Set(found.map { calendar.component(.year, from: $0) })
            let ticks = found.map { date in
                _Tick(value: .date(date), label: _formatDate(date, unit: component, year: years.count > 1, calendar: labelCalendar), fraction: scale.fraction(of: .date(date)) ?? 0)
            }
            scale.ticks = ticks
        }
    }

    /// Ticks nearer than this crowd each other (inferred from `charts/scale-types`: ticks 5 and
    /// 6 pt apart are thinned, ticks 10 pt apart are kept).
    package static let minimumTickGap: CGFloat = 8

    /// A bar's or a rectangle's automatic extent along a continuous axis.
    package static let continuousMarkSize: CGFloat = 8

    /// On a symmetric log scale the powers nearest zero go while two ticks are nearer than
    /// this (between 11.4 and 13.6, `charts/mark-odds`: with a slope of 5 at zero, 1 would be
    /// 11.4 pt from 0 and has no tick; 10 is 13.6 pt from where it would be and 14 pt from 0
    /// with a slope of 0.2, and has one). 13 is a label's line height.
    package static let symmetricLogTickGap: CGFloat = 13

    private static func tooClose(_ ticks: [_Tick], length: CGFloat, gap: CGFloat = minimumTickGap) -> Bool {
        zip(ticks, ticks.dropFirst()).contains { abs($1.fraction - $0.fraction) * length < gap }
    }

    /// Finishes a log or symmetric log scale, as measured (`charts/scale-types`): a domain
    /// taken from the data grows to whole powers of ten, the ticks are the powers of ten in
    /// the domain (and zero and their negatives on a symmetric scale, the ones nearest zero
    /// thinned while they crowd). False when the scale has no such ticks (explicit values, a
    /// stride, a domain inside one decade, a log scale without positive values): the caller
    /// then finishes it as a linear scale's ticks, placed by the transform.
    private static func finishTransformed(_ scale: inout _Scale, length: CGFloat, values: AxisMarkValues.Kind, fixedDomain: Bool) -> Bool {
        guard case .automatic = values else { return false }
        func power(_ exponent: Int) -> Double {
            var p = 1.0
            for _ in 0..<min(abs(exponent), 300) { p *= 10 }
            return exponent < 0 ? 1 / p : p
        }
        func exponent(_ v: Double, up: Bool) -> Int {
            let e = _log(v) / _log(10)
            // A whole power of ten whose logarithm lands a hair off still counts as whole.
            if abs(e - e.rounded()) < 1e-9 { return Int(e.rounded()) }
            return Int(e.rounded(up ? .up : .down))
        }
        var lo = scale.domain.lowerBound, hi = scale.domain.upperBound
        switch scale.transform {
        case .log:
            guard hi > 0 else { scale.transform = .linear; return false }
            if lo <= 0 { lo = min(hi, 1) }
            if !fixedDomain {
                lo = power(exponent(lo, up: false)); hi = power(exponent(hi, up: true))
                if hi <= lo { hi = lo * 10 }
            }
            let first = exponent(lo, up: true), last = exponent(hi, up: false)
            scale.domain = lo...hi
            // A log scale whose domain holds no power of ten has no marks and no labels
            // (measured, `charts/axis-value-forms`: 20...80).
            guard first <= last else { scale.ticks = []; return true }
            scale.ticks = (first...last).map { e in
                let v = power(e)
                return _Tick(value: .number(v), label: _formatNumber(v), fraction: scale.fraction(of: .number(v)) ?? 0)
            }
            return true
        case .symmetricLog:
            if !fixedDomain {
                if lo < 0 { lo = -power(exponent(-lo, up: true)) }
                if hi > 0 { hi = power(exponent(hi, up: true)) }
                if hi <= lo { hi = lo + 1 }
            }
            scale.domain = lo...hi
            let reach = max(abs(lo), abs(hi))
            guard reach >= 1 else { return false }
            var from = 0
            let top = exponent(reach, up: false)
            var rounds = 0
            repeat {
                var numbers: [Double] = [0]
                if from <= top { for e in from...top { numbers.append(power(e)); numbers.append(-power(e)) } }
                numbers = numbers.filter { $0 >= lo && $0 <= hi }.sorted()
                scale.ticks = numbers.map { v in _Tick(value: .number(v), label: _formatNumber(v), fraction: scale.fraction(of: .number(v)) ?? 0) }
                from += 1
                rounds += 1
            } while scale.ticks.count > 2 && tooClose(scale.ticks, length: length, gap: symmetricLogTickGap) && from <= top && rounds < 40
            return true
        default:
            return false
        }
    }

    /// The step between the sizes a legend shows for a domain. Of 1, 2 and 5 times a power of ten,
    /// and 2.5 times one from 25 up, Swift Charts takes the one that spans the domain in three
    /// steps, else in four, two or five, and of two such the one that reaches less far. The order
    /// is fitted: it gives all 72 domains read from Swift Charts' pictures (`charts/symbol-sizes`).
    package static func sizeLegendStep(_ low: Double, _ high: Double) -> Double {
        let span = high - low
        guard span > 0, span.isFinite else { return 1 }
        var power = 1.0
        while power > span / 100 { power /= 10 }
        while power * 100 < span / 10 { power *= 10 }
        var best = (order: Double.infinity, reach: Double.infinity, step: 1.0)
        for _ in 0..<5 {
            for multiple in [1.0, 2, 2.5, 5] where multiple != 2.5 || power > 9 {
                let step = multiple * power
                let count = (high / step - 1e-9).rounded(.up) - (low / step + 1e-9).rounded(.down)
                let order = abs(count - 3.4), reach = count * step
                if order < best.order - 1e-9 || (order < best.order + 1e-9 && reach < best.reach) { best = (order, reach, step) }
            }
            power *= 10
        }
        return best.step
    }

    /// The nice step for a raw interval: 1, 2, 2.5 or 5 times a power of ten, the smallest at
    /// least the raw value.
    package static func niceStep(_ raw: Double) -> Double {
        guard raw > 0, raw.isFinite else { return 1 }
        // The power of ten by whole multiplications: a `pow` that lands a hair under 10 makes
        // the step a hair under 25, and a domain ending on an exact multiple (a normalized
        // stack's 100) then rounds up a whole step further (seen in the browser, `charts/stacking`).
        let exponent = Int((_log(raw) / _log(10)).rounded(.down))
        var power = 1.0
        for _ in 0..<min(abs(exponent), 400) { power *= 10 }
        if exponent < 0 { power = 1 / power }
        let fraction = raw / power
        for candidate in [1.0, 2.0, 2.5, 5.0, 10.0] where candidate >= fraction - 1e-9 {
            return candidate * power
        }
        return 10 * power
    }
}

/// The plot's geometry for a size: the plot rectangle and the blocks around it.
package struct _ChartGeometry {
    package var plot: CGRect
    package var labelHeight: CGFloat
    package var xLabelsVisible: Bool
    package var yLabelsVisible: Bool
    package var yAxisLeading: Bool
    /// Nominal y labels are drawn inside the band's top (leading position).
    package var yLabelsInside: Bool
    /// The column of a y axis of names, its gap included.
    package var nameColumn: CGFloat = 0
    /// The axis titles and the strips they took.
    package var titles: [_AxisTitleSlot] = []
    /// The height of the x labels' block below the plot.
    package var xLabelBlock: CGFloat = 0
    /// The room a band's label takes at the band's start when inset marks draw the labels
    /// inside the plot of a band x axis; the bar sits in what is left.
    package var xInsideBlock: CGFloat = 0

    package static let labelGap: CGFloat = 4
    /// A label's box across its line: the line and 2 pt (measured, `charts/label-options`:
    /// a turned label's column is 16 pt and the x labels' block 16 pt and their spacing).
    package static let labelBox: CGFloat = 16
    package static let labelBelow: CGFloat = 5
    package static let xAxisExtra: CGFloat = 6
    package static let insideLabelBlock: CGFloat = 20
    /// What a label inside a band takes of it: 20 pt on a Mac, 20.5 on an iPhone
    /// (`ios/charts/sideways-bands`).
    package var insideBlock: CGFloat = _ChartGeometry.insideLabelBlock
    /// An automatic tick's length beside the plot (`charts/ticks`).
    package static let automaticTick: CGFloat = 4

    /// A record's x coordinate for a value.
    package func x(_ model: _ChartModel, _ value: _PlotValue) -> CGFloat? {
        model.x.fraction(of: value).map { plot.minX + $0 * plot.width }
    }

    package func y(_ model: _ChartModel, _ value: _PlotValue) -> CGFloat? {
        model.y.fraction(of: value).map { plot.maxY - $0 * plot.height }
    }

    /// A bar's extent across a band (or around a continuous x).
    package func bandExtent(_ scale: _Scale, along length: CGFloat, start: CGFloat, value: _PlotValue, dimension: MarkDimension?, inside: Bool, records: [_MarkRecord], axis: Axis) -> (CGFloat, CGFloat)? {
        if let band = scale.band(of: value) {
            let a = start + band.lowerBound * length
            let b = start + band.upperBound * length
            var lo = min(a, b)
            let hi = max(a, b)
            if inside {
                // The label takes the band's top; the bar sits in what is left (measured 2026-10-12).
                lo += insideBlock
            }
            // Inset marks on a band x axis: the labels' room comes off the band's start
            // (`charts/band-label-options`).
            if axis == .horizontal { lo += xInsideBlock }
            // A band shorter than the label's block still draws its bar, 70 % of what the block
            // overshoots by, centred where the leftover would be: under the band's end, in the
            // next band's label space (`charts/sideways-bands`: 16.67 pt bands draw 2.3 pt bars
            // centred 18.33 pt down). Only a band of exactly the block's height has a hairline.
            guard hi != lo else { return (hi, hi + 0.5) }
            let width = abs(hi - lo)
            let size: CGFloat
            switch dimension ?? .automatic {
            case .automatic: size = width * 0.7
            case .fixed(let w): size = min(w, width)
            case .ratio(let r): size = width * r
            case .inset(let i): size = max(width - 2 * i, 0)
            }
            let center = (lo + hi) / 2
            return (center - size / 2, center + size / 2)
        }
        guard let c = scale.fraction(of: value).map({ start + $0 * length }) else { return nil }
        // A continuous axis: the unit's span, else 70 % of the smallest gap between values.
        if let unit = scale.unit, let date = value.date, scale.kind == .temporal {
            let calendar = scale.calendar
            if let unitStart = _unitStart(calendar, unit, date), let unitEnd = calendar.date(byAdding: unit, value: 1, to: unitStart) {
                let a = scale.fraction(of: .date(unitStart)).map { start + $0 * length } ?? c
                let b = scale.fraction(of: .date(unitEnd)).map { start + $0 * length } ?? c
                // The unit's span is a band: 70 % of it, or the size given (`charts/continuous-sizes`:
                // a half ratio of a 44 pt day is 22).
                let span = abs(b - a), middle = (a + b) / 2
                let size: CGFloat
                switch dimension ?? .automatic {
                case .automatic: size = span * 0.7
                case .fixed(let w): size = w
                case .ratio(let r): size = span * r
                case .inset(let i): size = max(span - 2 * i, 0)
                }
                return (middle - size / 2, middle + size / 2)
            }
        }
        let size: CGFloat
        switch dimension ?? .automatic {
        // On a continuous axis a bar or a rectangle is 8 pt across whatever the plot's size and
        // the values' gaps (measured, `charts/continuous-bars`: 2, 4 and 24 bars in 176 pt, where
        // the 24 overlap; dates without a unit the same).
        case .automatic: size = _ChartModel.continuousMarkSize
        case .fixed(let w): size = w
        // A value has no span of its own there: a ratio of it is nothing, and an inset leaves
        // its own width on each side (measured, `charts/continuous-sizes`: no mark at ratios
        // of a half and of one, 4 pt at an inset of 2, 20 pt at an inset of 10).
        case .ratio: size = 0
        case .inset(let i): size = 2 * abs(i)
        }
        return (c - size / 2, c + size / 2)
    }
}

/// An axis title's place, as measured against Swift Charts on macOS 27 (`charts/titles`): a strip
/// 2 pt thicker than the title off one edge of the chart, with 8 pt (or the title's spacing)
/// between it and the plot with its labels. Above and below, the title lies along the plot's
/// width, leading unless its alignment says otherwise; beside the plot it is turned a quarter
/// clockwise and centred on the plot's height. At a corner it takes the row above or below and
/// keeps the plot its own width and spacing away from that side. Without a position the x title
/// goes below, and the y title above at the chart's edge on the y axis's side.
package struct _AxisTitleSlot {
    package enum Edge { case top, bottom, leading, trailing, overlay }
    package var axis: Axis
    package var edge: Edge
    package var alignment: Alignment
    /// The strip off the chart's edge.
    package var strip: CGRect
    package var size: CGSize
    /// The automatic y title lies along the chart's width, not the plot's.
    package var alongChart = false
    /// What the title took off the chart's edge: its strip and its spacing.
    package var reach: CGFloat = 0
    /// How far the title placed before this one moves towards the plot: two titles on one edge
    /// each lie against the plot at their own spacing (`charts/title-sides`).
    package var pushesEarlier: CGFloat = 0
    /// A corner title's side, the room its column keeps the plot away, and the width of the
    /// widest title in that corner (two start at the same place).
    package var corner: HorizontalAlignment?
    package var column: CGFloat = 0
    package var cornerWidth: CGFloat = 0

    package static let padding: CGFloat = 2
    package static let spacing: CGFloat = 8

    package var isColumn: Bool { edge == .leading || edge == .trailing }

    /// `sharing`: the title placed before this one. Two titles on one edge of the chart lie in
    /// one strip (`charts/title-pairs`: an x and a y title both above share the row, and two
    /// at the leading side are drawn over each other), so the second takes no room of its own.
    ///
    /// `padded`: a title that is a text has a point above and below it in its strip; any other
    /// view's strip is the view's own height (`charts/title-sides`: a 24 pt frame takes 24).
    package init(axis: Axis, configuration: _AxisConfiguration, size: CGSize, yAxisLeading: Bool, padded: Bool = true, sharing earlier: _AxisTitleSlot? = nil, taking rect: inout CGRect) {
        self.axis = axis
        self.size = size
        let spacing = configuration.labelSpacing ?? Self.spacing
        // A title's height counts in whole points, rounded up: a 25.5 pt `title2` line takes
        // 26 on a Mac (`charts/title-fonts`); on an iPhone its 32.5 pt take 33 and a 16.5 pt
        // `caption2` line 17 (`ios/charts/titles`).
        let thickness = size.height.rounded(.up) + (padded ? Self.padding : 0)
        var corner: HorizontalAlignment?
        switch configuration.labelPosition {
        case .automatic:
            edge = axis == .horizontal ? .bottom : .top
            alignment = axis == .horizontal ? .leading : (yAxisLeading ? .leading : .trailing)
            alongChart = axis == .vertical
        // A y title above or below lies along the chart's width at the axis's side, as the
        // automatic one does (`charts/title-pairs` `bothBottom`, `bothTopTrailing`).
        case .top: edge = .top; alignment = axis == .horizontal || yAxisLeading ? .leading : .trailing; alongChart = axis == .vertical
        case .bottom: edge = .bottom; alignment = axis == .horizontal || yAxisLeading ? .leading : .trailing; alongChart = axis == .vertical
        case .leading: edge = .leading; alignment = .center
        case .trailing: edge = .trailing; alignment = .center
        case .topLeading: edge = .top; alignment = .leading; corner = .leading
        case .topTrailing: edge = .top; alignment = .trailing; corner = .trailing
        case .bottomLeading: edge = .bottom; alignment = .leading; corner = .leading
        case .bottomTrailing: edge = .bottom; alignment = .trailing; corner = .trailing
        case .overlay: edge = .overlay; alignment = .center
        }
        if corner == nil, let own = configuration.labelAlignment { alignment = own }
        strip = rect
        self.corner = corner
        reach = thickness + spacing
        if let earlier, earlier.edge == edge, edge != .overlay, corner == earlier.corner {
            // One strip's room for both: the larger reach, each title against the plot at its
            // own spacing.
            let grow = max(0, reach - earlier.reach)
            let offset = max(reach, earlier.reach) - reach
            pushesEarlier = grow
            strip = earlier.strip
            switch edge {
            case .top:
                strip.origin.y = earlier.strip.minY + offset; strip.size.height = thickness
                rect.origin.y += grow; rect.size.height -= grow
            case .bottom:
                strip.origin.y = earlier.strip.maxY - offset - thickness; strip.size.height = thickness
                rect.size.height -= grow
            case .leading:
                strip.origin.x = earlier.strip.minX + offset; strip.size.width = thickness
                rect.origin.x += grow; rect.size.width -= grow
            case .trailing:
                strip.origin.x = earlier.strip.maxX - offset - thickness; strip.size.width = thickness
                rect.size.width -= grow
            case .overlay: break
            }
            reach = max(reach, earlier.reach)
            // Two titles in one corner share its column, as wide as the wider.
            if let corner {
                alongChart = true
                cornerWidth = max(size.width.rounded(.up), earlier.cornerWidth)
                column = cornerWidth + max(spacing, earlier.column - earlier.cornerWidth)
                let more = max(0, column - earlier.column)
                if corner == .leading { rect.origin.x += more }
                rect.size.width -= more
            }
            return
        }
        switch edge {
        case .top:
            strip.size.height = thickness
            rect.origin.y += thickness + spacing; rect.size.height -= thickness + spacing
        case .bottom:
            strip.origin.y = rect.maxY - thickness; strip.size.height = thickness
            rect.size.height -= thickness + spacing
        case .leading:
            strip.size.width = thickness
            rect.origin.x += thickness + spacing; rect.size.width -= thickness + spacing
        case .trailing:
            strip.origin.x = rect.maxX - thickness; strip.size.width = thickness
            rect.size.width -= thickness + spacing
        case .overlay:
            break
        }
        // A corner title keeps the plot its width away on that side.
        if let corner {
            alongChart = true
            cornerWidth = size.width.rounded(.up)
            column = cornerWidth + spacing
            if corner == .leading { rect.origin.x += column }
            rect.size.width -= column
        }
    }

    /// Takes the place the title after it leaves this one: nearer the plot when the later
    /// title reaches further, and in a corner as wide as the wider of the two.
    package mutating func settle(with later: _AxisTitleSlot) {
        guard later.edge == edge, edge != .overlay, later.corner == corner else { return }
        let push = later.pushesEarlier
        switch edge {
        case .top: strip.origin.y += push
        case .bottom: strip.origin.y -= push
        case .leading: strip.origin.x += push
        case .trailing: strip.origin.x -= push
        case .overlay: break
        }
        reach = later.reach
        if corner != nil { cornerWidth = later.cornerWidth; column = later.column }
    }

    /// Where the title's centre goes, for the finished plot rectangle.
    package func center(plot: CGRect, chart: CGRect) -> CGPoint {
        switch edge {
        case .top, .bottom:
            let span = alongChart ? chart : plot
            let x: CGFloat
            switch alignment.horizontal {
            case .leading: x = span.minX + size.width / 2
            // The titles of one corner start together, the widest ending at the chart's edge.
            case .trailing: x = corner != nil ? span.maxX - cornerWidth + size.width / 2 : span.maxX - size.width / 2
            default: x = span.midX
            }
            return CGPoint(x: x, y: strip.midY)
        case .leading, .trailing:
            let y: CGFloat
            switch alignment.vertical {
            case .top: y = plot.minY + size.width / 2
            case .bottom: y = plot.maxY - size.width / 2
            default: y = plot.midY
            }
            return CGPoint(x: strip.midX, y: y)
        case .overlay:
            return CGPoint(x: plot.midX, y: plot.midY)
        }
    }
}

/// The start of the calendar unit holding a date (WebFoundation has no `dateInterval(of:for:)`).
package func _unitStart(_ calendar: Calendar, _ unit: Calendar.Component, _ date: Date) -> Date? {
    let wanted: Set<Calendar.Component>
    switch unit {
    case .year: wanted = [.year]
    case .month: wanted = [.year, .month]
    case .hour: wanted = [.year, .month, .day, .hour]
    case .minute: wanted = [.year, .month, .day, .hour, .minute]
    case .second: wanted = [.year, .month, .day, .hour, .minute, .second]
    default: wanted = [.year, .month, .day]
    }
    return calendar.date(from: calendar.dateComponents(wanted, from: date))
}
