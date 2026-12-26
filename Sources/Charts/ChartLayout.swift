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
    package var kind: _ScaleKind = .quantitative
    package var categories: [String] = []
    package var domain: ClosedRange<Double> = 0...1
    package var unit: Calendar.Component?
    package var ticks: [_Tick] = []
    package var customValues: [_PlotValue]?
    /// Nominal bands on the y axis run top to bottom.
    package var reversed = false
    package var transform = _ScaleTransform.linear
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
            let f = (CGFloat(i) + 0.5) / CGFloat(max(categories.count, 1))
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
        let n = CGFloat(max(categories.count, 1))
        return reversed ? placed(1 - CGFloat(i + 1) / n)...placed(1 - CGFloat(i) / n) : placed(CGFloat(i) / n)...placed(CGFloat(i + 1) / n)
    }

    package var bandFraction: CGFloat { isNominal ? (placed(1) - placed(0)) / CGFloat(max(categories.count, 1)) : 0 }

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
            let i = min(max(Int(f * CGFloat(categories.count)), 0), categories.count - 1)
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
    /// A chart of sectors is a pie or donut: no axes or grid, the circle in the whole plot.
    package var isPie: Bool { records.contains { $0.kind == .sector } }

    /// The categorical palette: the system colours in Swift Charts' order.
    package static let palette: [Color] = [.blue, .green, .orange, .purple, .red, .cyan, .yellow, .pink, .brown, .indigo, .mint, .teal]
    /// Marks without a series paint Swift Charts' own blue (0, 122, 255), not the system's.
    package static let defaultColor = Color(red: 0, green: 122 / 255, blue: 1)

    package init(records: [_MarkRecord], configuration: _ChartConfiguration) {
        self.records = Self.sampleFunctions(records, configured: configuration.xDomain)
        resolveSeries(configuration)
        stack()
        x = Self.makeScale(records: self.records, axis: .horizontal, configured: configuration.xDomain, includesZero: configuration.xIncludesZero ?? (_ScaleTransform(configuration.xScaleType) == .log ? false : nil), modify: configuration.xModifyInferred, marks: configuration.xAxis.marks)
        y = Self.makeScale(records: self.records, axis: .vertical, configured: configuration.yDomain, includesZero: configuration.yIncludesZero ?? (_ScaleTransform(configuration.yScaleType) == .log ? false : nil), modify: configuration.yModifyInferred, marks: configuration.yAxis.marks)
        y.reversed = y.isNominal
        x.transform = _ScaleTransform(configuration.xScaleType); y.transform = _ScaleTransform(configuration.yScaleType)
        x.flipped = configuration.xReversed ?? false; y.flipped = configuration.yReversed ?? false
        if let range = configuration.xRange { x.startPadding = range.startPadding; x.endPadding = range.endPadding }
        if let range = configuration.yRange { y.startPadding = range.startPadding; y.endPadding = range.endPadding }
        x.points = configuration.xPoints
        y.points = configuration.yPoints; y.pointsFromEnd = true
    }

    /// Replaces each function plot's record with its samples: over the plot's own domain, else
    /// the chart's fixed x domain, else the x extent of the other marks (0 to 1 with none).
    static func sampleFunctions(_ records: [_MarkRecord], configured: _ScaleDomain?) -> [_MarkRecord] {
        guard records.contains(where: { $0.sampler != nil }) else { return records }
        var fallback: ClosedRange<Double> = 0...1
        if case .numbers(let range)? = configured {
            fallback = range
        } else {
            let xs = records.filter { $0.sampler == nil }.flatMap { [$0.x, $0.xStart, $0.xEnd].compactMap { $0?.number } }
            if let low = xs.min(), let high = xs.max(), low < high { fallback = low...high }
        }
        var out: [_MarkRecord] = []
        for (n, record) in records.enumerated() {
            guard let sampler = record.sampler else {
                var copy = record
                copy.index = out.count
                out.append(copy)
                continue
            }
            for point in sampler.sample(sampler.domain ?? fallback, _functionSamples) where point.x.isFinite && point.y.isFinite {
                var sample = record
                sample.sampler = nil
                sample.lineGroup = n
                sample.index = out.count
                sample.x = .number(point.x)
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

    /// How many intervals a function plot is sampled at.
    static let _functionSamples = 200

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
        for (index, name) in symbolNames.enumerated() where symbolsBySeries[name] == nil {
            symbolsBySeries[name] = Self.symbolOrder[index % Self.symbolOrder.count]
        }
        for i in records.indices { if let s = records[i].symbolSeries, let symbol = symbolsBySeries[s] { records[i].symbol = symbol } }
        for i in records.indices where records[i].style == nil {
            if let s = records[i].series, let entry = series.first(where: { $0.name == s }) { records[i].style = entry.style }
            if let s = records[i].series, let symbol = symbolsBySeries[s] { records[i].symbol = symbol }
        }
        resolveSymbolSizes(configuration)
        resolveLineStyles(configuration)
    }

    /// The areas a symbol size scale's least and greatest values get without a range: circles
    /// about 6.4 and 39 pt across, whatever the chart's size (measured to a hundredth of the
    /// area from the pictures, `charts/symbol-scales`).
    package static let defaultSymbolSizeRange: ClosedRange<CGFloat> = 32...1200

    /// `symbolSize(by:)` (measured, `charts/symbol-scales`): the area is linear in the value,
    /// from the range's lower bound at the domain's least value to its upper bound at the
    /// greatest; the domain is the data's own values, not widened to zero or to round numbers.
    private mutating func resolveSymbolSizes(_ configuration: _ChartConfiguration) {
        let sized = records.indices.filter { records[$0].sizeValue != nil }
        guard !sized.isEmpty else { return }
        let numbers = sized.compactMap { records[$0].sizeValue?.number }
        let domain = configuration.symbolSizeDomain ?? (numbers.min() ?? 0)...(numbers.max() ?? 1)
        let range = configuration.symbolSizeRange ?? Self.defaultSymbolSizeRange
        func area(_ n: Double) -> CGFloat {
            let span = domain.upperBound - domain.lowerBound
            let t = span > 0 ? (n - domain.lowerBound) / span : 0.5
            return range.lowerBound + CGFloat(t) * (range.upperBound - range.lowerBound)
        }
        // The legend's sizes: the round values about four steps span the domain with, a circle
        // of each one's area, those of no area left out (1 to 36 shows 10, 20, 30 and 40).
        if configuration.symbolSizes == nil, configuration.symbolSizeMapping == nil, numbers.count == sized.count, domain.upperBound > domain.lowerBound {
            let raw = (domain.upperBound - domain.lowerBound) / 4
            let step = Self.niceStep(raw)
            var value = (domain.lowerBound / step).rounded(.down) * step
            let last = (domain.upperBound / step).rounded(.up) * step
            while value <= last + step * 1e-6 {
                if area(value) > 0 { sizeLegend.append((_formatNumber(value), area(value))) }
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
            (r.kind == .bar || r.kind == .area) && r.series != nil && r.dodge == nil && r.stacking != .unstacked
        }
        /// The position a record stacks at and its value, up y or (bars only) along x.
        func entry(_ r: _MarkRecord) -> (key: String, value: Double, vertical: Bool)? {
            guard stacks(r) else { return nil }
            if let y = r.y?.number, r.yStart == nil, let x = r.x { return ("x:" + x.label, y, true) }
            if let x = r.x?.number, r.xStart == nil, let y = r.y, r.kind == .bar { return ("y:" + y.label, x, false) }
            return nil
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
            records[i].roundsStart = last[stackKey] == nil
            if let previous = last[stackKey] { records[previous].roundsEnd = false }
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
            records[i].roundsStart = false
            if let previous = last[stackKey] { records[previous].roundsEnd = false }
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

    private static func makeScale(records: [_MarkRecord], axis: Axis, configured: _ScaleDomain?, includesZero wantsZero: Bool?, modify: (([_PlotValue]) -> [_PlotValue])? = nil, marks: [AxisMarks]?) -> _Scale {
        var scale = _Scale()
        var values: [_PlotValue] = []
        var unit: Calendar.Component?
        var includesZero = false
        for r in records {
            // A stacked mark spans its start and end; the value it was given is its length, not
            // a place on the axis (a centred stack of 45 and -30 reaches 37.5, not 45).
            var own: [_PlotValue?] = axis == .horizontal ? [r.x, r.xStart, r.xEnd] : [r.y, r.yStart, r.yEnd]
            if own[0]?.number != nil, own[1] != nil, own[2] != nil { own[0] = nil }
            values += own.compactMap { $0 }
            if axis == .horizontal, let u = r.xUnit { unit = u }
            if axis == .vertical, let u = r.yUnit { unit = u }
            // A quantitative scale includes zero (Swift Charts' default for every mark), unless
            // `chartYScale(domain: .automatic(includesZero: false))` says not to.
            includesZero = wantsZero ?? true
        }
        scale.unit = unit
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
        let values = marks?.first?.values.kind ?? .automatic(desiredCount: nil)
        scale.length = length
        if scale.kind == .quantitative, scale.transform != .linear, finishTransformed(&scale, length: length, values: values, fixedDomain: fixedDomain) { return }
        switch scale.kind {
        case .nominal:
            scale.ticks = scale.categories.enumerated().map { i, c in
                let band = scale.band(of: .category(c)) ?? 0...1
                return _Tick(value: .category(c), label: c, fraction: scale.fraction(of: .category(c)) ?? 0, bandStart: band.lowerBound, bandEnd: band.upperBound)
            }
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
                scale.ticks = numbers.map { n in _Tick(value: .number(n), label: _formatNumber(n), fraction: scale.fraction(of: .number(n)) ?? 0) }
                return
            default:
                var desiredCount: Int?, minimumStride: Double?
                if case .automatic(let d, let m, let rl, let ru) = values { desiredCount = d; minimumStride = m; roundLower = rl ?? true; roundUpper = ru ?? true }
                let intervals = max(1, (desiredCount.map { $0 - 1 }) ?? min(max(Int(length / 60), 4), 10))
                let span = hi - lo
                step = span > 0 ? niceStep(span / Double(intervals)) : niceStep(max(abs(hi), 1) / Double(intervals))
                if let m = minimumStride, m > 0 { step = max(step, niceStep(m)) }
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
                    ticks.append(_Tick(value: .number(rounded), label: _formatNumber(rounded), fraction: scale.fraction(of: .number(rounded)) ?? 0))
                    v += step
                    guardCount += 1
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
            var component: Calendar.Component
            var count = 1
            if case .strideCalendar(let c, let n) = values { component = c; count = n }
            else if span >= 2 * 365 * 86400 { component = .year }
            else if span >= 60 * 86400 { component = .month }
            else if span >= 3 * 86400 { component = .day }
            else { component = .hour; count = span >= 86400 ? 6 : 1 }
            if case .values(let v) = values {
                scale.ticks = v.compactMap { value in
                    guard let d = value.date else { return nil }
                    return _Tick(value: value, label: _formatDate(d, unit: component), fraction: scale.fraction(of: value) ?? 0)
                }
                return
            }
            let calendar = Calendar.current
            var date = Date(timeIntervalSinceReferenceDate: lo)
            if let start = _unitStart(calendar, component, date) { date = start }
            var ticks: [_Tick] = []
            var guardCount = 0
            while date.timeIntervalSinceReferenceDate <= hi && guardCount < 400 {
                if date.timeIntervalSinceReferenceDate >= lo - 1 {
                    ticks.append(_Tick(value: .date(date), label: _formatDate(date, unit: component), fraction: scale.fraction(of: .date(date)) ?? 0))
                }
                guard let next = calendar.date(byAdding: component, value: count, to: date) else { break }
                date = next
                guardCount += 1
            }
            scale.ticks = ticks
        }
    }

    /// Ticks nearer than this crowd each other (inferred from `charts/scale-types`: ticks 5 and
    /// 6 pt apart are thinned, ticks 10 pt apart are kept).
    package static let minimumTickGap: CGFloat = 8

    private static func tooClose(_ ticks: [_Tick], length: CGFloat) -> Bool {
        zip(ticks, ticks.dropFirst()).contains { abs($1.fraction - $0.fraction) * length < minimumTickGap }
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
            guard first <= last else { return false }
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
            } while scale.ticks.count > 2 && tooClose(scale.ticks, length: length) && from <= top && rounds < 40
            return true
        default:
            return false
        }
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
    /// The axis titles and the strips they took.
    package var titles: [_AxisTitleSlot] = []

    package static let labelGap: CGFloat = 4
    package static let labelBelow: CGFloat = 5
    package static let xAxisExtra: CGFloat = 6
    package static let insideLabelBlock: CGFloat = 20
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
                lo += Self.insideLabelBlock
            }
            // A band the label leaves no room in keeps a hairline at its end (`charts/stacking-signs`).
            guard hi - lo > 0 else { return (hi, hi + 0.5) }
            let width = hi - lo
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
            let calendar = Calendar.current
            if let unitStart = _unitStart(calendar, unit, date), let unitEnd = calendar.date(byAdding: unit, value: 1, to: unitStart) {
                let a = scale.fraction(of: .date(unitStart)).map { start + $0 * length } ?? c
                let b = scale.fraction(of: .date(unitEnd)).map { start + $0 * length } ?? c
                let inset = (b - a) * 0.15
                return (a + inset, b - inset)
            }
        }
        let positions = Set(records.compactMap { r -> CGFloat? in
            let v = axis == .horizontal ? r.x : r.y
            return v.flatMap { scale.fraction(of: $0) }.map { start + $0 * length }
        }).sorted()
        var gap = length
        for (a, b) in zip(positions, positions.dropFirst()) { gap = min(gap, b - a) }
        if positions.count < 2 { gap = length / 2 }
        let size: CGFloat
        switch dimension ?? .automatic {
        case .automatic: size = gap * 0.7
        case .fixed(let w): size = w
        case .ratio(let r): size = gap * r
        case .inset(let i): size = max(gap - 2 * i, 0)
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

    package static let padding: CGFloat = 2
    package static let spacing: CGFloat = 8

    package var isColumn: Bool { edge == .leading || edge == .trailing }

    /// `sharing`: the title placed before this one. Two titles on one edge of the chart lie in
    /// one strip (`charts/title-pairs`: an x and a y title both above share the row, and two
    /// at the leading side are drawn over each other), so the second takes no room of its own.
    package init(axis: Axis, configuration: _AxisConfiguration, size: CGSize, yAxisLeading: Bool, sharing earlier: _AxisTitleSlot? = nil, taking rect: inout CGRect) {
        self.axis = axis
        self.size = size
        let spacing = configuration.labelSpacing ?? Self.spacing
        let thickness = size.height + Self.padding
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
        if let earlier, earlier.edge == edge, edge != .overlay, corner == nil {
            strip = earlier.strip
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
            let column = size.width.rounded(.up) + spacing
            if corner == .leading { rect.origin.x += column }
            rect.size.width -= column
        }
    }

    /// Where the title's centre goes, for the finished plot rectangle.
    package func center(plot: CGRect, chart: CGRect) -> CGPoint {
        switch edge {
        case .top, .bottom:
            let span = alongChart ? chart : plot
            let x: CGFloat
            switch alignment.horizontal {
            case .leading: x = span.minX + size.width / 2
            case .trailing: x = span.maxX - size.width / 2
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
    default: wanted = [.year, .month, .day]
    }
    return calendar.date(from: calendar.dateComponents(wanted, from: date))
}
