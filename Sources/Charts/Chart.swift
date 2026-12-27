// The `Chart` view: collects its content's marks, resolves the scales and paints the grid,
// the marks and the axis labels into a `Canvas` (annotations are the canvas's symbols placed
// against their marks); the legend is a row of swatches below. `chartOverlay` and
// `chartBackground` get a `ChartProxy` over the same geometry.
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif
import SwiftUI

/// A SwiftUI view that displays a chart.
public struct Chart<Content: ChartContent>: View {
    let content: Content

    /// Creates a chart composed of marks.
    public init(@ChartContentBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        var records: [_MarkRecord] = []
        content._collect(into: &records)
        return _ChartBody(records: records)
    }
}

extension Chart {
    /// Creates a chart with a mark for every element of a collection.
    public init<Data: RandomAccessCollection, C: ChartContent>(_ data: Data, @ChartContentBuilder content: @escaping (Data.Element) -> C)
        where Content == ForEach<Data, Data.Element.ID, C>, Data.Element: Identifiable {
        self.content = ForEach(data, content: content)
    }

    public init<Data: RandomAccessCollection, ID: Hashable, C: ChartContent>(_ data: Data, id: KeyPath<Data.Element, ID>, @ChartContentBuilder content: @escaping (Data.Element) -> C)
        where Content == ForEach<Data, ID, C> {
        self.content = ForEach(data, id: id, content: content)
    }
}

/// The geometry a `chartOverlay` / `chartBackground` closure sees.
public struct ChartProxy {
    package let model: _ChartModel
    package let geometry: _ChartGeometry
    /// Where the chart's plot coordinates start, in the root view's.
    package var origin: CGPoint = .zero

    /// The plot area's size.
    public var plotSize: CGSize { geometry.plot.size }
    public var plotAreaSize: CGSize { geometry.plot.size }
    /// The plot area's frame, read in a view's coordinates with `GeometryProxy`'s subscript
    /// (`geometry[proxy.plotFrame!]`).
    public var plotFrame: Anchor<CGRect>? { plotAreaFrame }
    public var plotAreaFrame: Anchor<CGRect> { Anchor(rootRect: geometry.plot.offsetBy(dx: origin.x, dy: origin.y)) }

    /// The x position (in the plot's coordinates) for a value.
    public func position<X: Plottable>(forX value: X) -> CGFloat? {
        geometry.x(model, value.primitivePlottable._plotValue).map { $0 - geometry.plot.minX }
    }

    public func position<Y: Plottable>(forY value: Y) -> CGFloat? {
        geometry.y(model, value.primitivePlottable._plotValue).map { $0 - geometry.plot.minY }
    }

    public func position<X: Plottable, Y: Plottable>(for value: (x: X, y: Y)) -> CGPoint? {
        guard let x = position(forX: value.x), let y = position(forY: value.y) else { return nil }
        return CGPoint(x: x, y: y)
    }

    /// The value at an x position in the plot's coordinates.
    public func value<X: Plottable>(atX position: CGFloat, as type: X.Type = X.self) -> X? {
        guard geometry.plot.width > 0, let v = model.x.value(at: position / geometry.plot.width) else { return nil }
        return _plottable(type, from: v)
    }

    public func value<Y: Plottable>(atY position: CGFloat, as type: Y.Type = Y.self) -> Y? {
        guard geometry.plot.height > 0, let v = model.y.value(at: 1 - position / geometry.plot.height) else { return nil }
        return _plottable(type, from: v)
    }

    public func value<X: Plottable, Y: Plottable>(at point: CGPoint, as type: (X, Y).Type = (X, Y).self) -> (x: X, y: Y)? {
        guard let x: X = value(atX: point.x), let y: Y = value(atY: point.y) else { return nil }
        return (x, y)
    }

    public func angle<A: Plottable>(forValue value: A) -> Angle? { nil }
    public func selectedValue<X: Plottable>(atX position: CGFloat, as type: X.Type = X.self) -> X? { value(atX: position) }
}

/// The chart's body: the plot canvas and the legend.
struct _ChartBody: View {
    let records: [_MarkRecord]
    @Environment(\._chartConfiguration) private var configuration
    @Environment(\.platformProfile) private var platform

    private var labelFont: Font { Font.system(size: platform.name == "iOS" ? 12 : 11) }
    private var model: _ChartModel { _ChartModel(records: records, configuration: configuration) }

    private var legendVisible: Bool {
        switch configuration.legend.visibility {
        case .hidden: return false
        case .visible: return true
        case .automatic:
            let model = model
            return !model.series.isEmpty || !model.styleNames.isEmpty || !model.symbolNames.isEmpty || !model.sizeLegend.isEmpty
        }
    }

    var body: some View {
        let model = self.model
        let annotations = symbolEntries(model)
        let canvas = Canvas { context, size in
            var painter = _ChartPainter(model: model, configuration: configuration, labelFont: labelFont, context: context, size: size)
            painter.paint()
        } symbols: {
            ForEach(annotations) { entry in entry.view.tag(entry.id) }
        }._unclipped()
        let styled = configuration.plotStyle.map { $0(ChartPlotContent(content: AnyView(canvas))) } ?? AnyView(canvas)
        let plot = model.records.contains(where: { $0.accessibility.isElement }) ? AnyView(styled.accessibilityChildren { markElements(model) }) : styled
        let needsProxy = configuration.overlay != nil || configuration.background != nil
        // The legend's places (measured, `charts/line`, `charts/legend-scales`,
        // `charts/legend-sides`): above or below the plot's block, 5.5 pt from it (4 for a
        // legend of the app's own) or the spacing given, at the leading end or where the
        // alignment says; at a side, a column of entries from the top, 8 pt from the block;
        // as an overlay, inside the plot area 8 pt from its edges, the plot keeping its size.
        let legend = configuration.legend
        // A corner position puts the legend over the plot too, at its top leading corner
        // whichever corner is named; an overlay with no alignment sits top trailing
        // (measured, `charts/legend-corners`).
        let above = legendVisible && legend.position == .top
        let below = legendVisible && (legend.position == .bottom || legend.position == .automatic)
        let corners: [AnnotationPosition] = [.topLeading, .topTrailing, .bottomLeading, .bottomTrailing]
        let over: Alignment? = legend.position == .overlay ? .topTrailing : corners.contains(legend.position) ? .topLeading : nil
        VStack(alignment: legend.alignment?.horizontal ?? .leading, spacing: legend.spacing ?? (legend.content == nil ? 5.5 : 4)) {
            if above { legendView(model, column: false) }
            HStack(alignment: legend.alignment?.vertical ?? .top, spacing: legend.spacing ?? 8) {
                if legendVisible && legend.position == .leading { legendView(model, column: true) }
                if needsProxy {
                    GeometryReader { geometry in
                        let proxy = proxy(model, size: geometry.size, origin: geometry.frame(in: .global).origin)
                        ZStack {
                            if let background = configuration.background { background(proxy) }
                            plot
                            if let overlay = configuration.overlay { overlay(proxy) }
                        }
                    }
                } else if legendVisible, let over {
                    plot.overlay {
                        GeometryReader { geometry in
                            let area = proxy(model, size: geometry.size, origin: .zero).geometry.plot
                            legendView(model, column: false)
                                .padding(8)
                                .frame(width: area.width, height: area.height, alignment: legend.alignment ?? over)
                                .offset(x: area.minX, y: area.minY)
                        }
                    }
                } else {
                    plot
                }
                if legendVisible && legend.position == .trailing { legendView(model, column: true) }
            }
            if below { legendView(model, column: false) }
        }
    }

    /// The legend to show: the app's own, or the chart's in rows or (at a side) in a column.
    private func legendView(_ model: _ChartModel, column: Bool) -> AnyView {
        if let content = configuration.legend.content { return content }
        return AnyView(self.legend(model, column: column))
    }

    /// The proxy for a plot size: the geometry with estimated label widths and the scales
    /// finished for it.
    private func proxy(_ model: _ChartModel, size: CGSize, origin: CGPoint) -> ChartProxy {
        var finished = model
        let geometry = _ChartPainter.geometry(finishing: &finished, configuration: configuration, size: size, labelHeight: _axisLabelLineHeight(platform), labelWidth: { estimatedWidth($0) })
        return ChartProxy(model: finished, geometry: geometry, origin: origin)
    }

    /// An element over each mark that has a label, value or identifier and isn't hidden, in the
    /// order of the chart's content.
    private func markElements(_ model: _ChartModel) -> some View {
        GeometryReader { geometry in
            let proxy = proxy(model, size: geometry.size, origin: .zero)
            let plot = proxy.geometry.plot
            ZStack(alignment: .topLeading) {
                ForEach(Array(proxy.model.records.enumerated().filter { $0.element.accessibility.isElement }), id: \.offset) { entry in
                    let record = entry.element
                    let x = (record.x ?? record.xStart).flatMap { proxy.geometry.x(proxy.model, $0) } ?? plot.midX
                    let y = (record.y ?? record.yStart).flatMap { proxy.geometry.y(proxy.model, $0) } ?? plot.midY
                    let a = record.accessibility
                    Color.clear.frame(width: 8, height: 8)
                        ._accessibilityChange { $0.label = a.label; $0.value = a.value; $0.identifier = a.identifier; $0.children = .ignore }
                        .position(x: x, y: y)
                }
            }
        }
    }

    /// The canvas's symbols: the annotations and the axis titles.
    private func symbolEntries(_ model: _ChartModel) -> [_SymbolEntry] {
        var entries = model.records.flatMap { r in r.annotations.enumerated().map { _SymbolEntry(id: "\(r.index).\($0.offset)", view: $0.element.content) } }
        entries += model.records.compactMap { r in r.symbolView.map { _SymbolEntry(id: "symbol.\(r.index)", view: $0) } }
        // A title is the axis labels' text unless it styles itself (`charts/titles`).
        if let title = configuration.xAxisLabel { entries.append(_SymbolEntry(id: "axis.x", view: AnyView(title.font(labelFont).foregroundStyle(Color.secondary)))) }
        if let title = configuration.yAxisLabel { entries.append(_SymbolEntry(id: "axis.y", view: AnyView(title.font(labelFont).foregroundStyle(Color.secondary)))) }
        return entries
    }

    /// A label's width without the engine: an average glyph of 0.56 em.
    private func estimatedWidth(_ text: String) -> CGFloat {
        CGFloat(text.count) * (platform.name == "iOS" ? 12 : 11) * 0.56
    }

    /// The legend (`charts/legend-scales`): an entry per colour series, or per line style or
    /// symbol value where no colour tells the marks apart, in rows 16 pt high that wrap 8 pt
    /// apart; a value drawn in a line style of its own shows a 16 pt stroke of it, any other
    /// its symbol. Sizes follow as circles of each round value's area.
    @ViewBuilder
    private func legend(_ model: _ChartModel, column: Bool) -> some View {
        let plain = AnyShapeStyle(_ChartModel.defaultColor)
        let entries: [(name: String, style: AnyShapeStyle)] = !model.series.isEmpty ? model.series
            : !model.styleNames.isEmpty ? model.styleNames.map { ($0, plain) } : model.symbolNames.map { ($0, plain) }
        VStack(alignment: .leading, spacing: 8) {
            if !entries.isEmpty {
                _LegendFlow(column: column) {
                    ForEach(Array(entries.enumerated()), id: \.offset) { entry in
                        HStack(spacing: 5) {
                            if let stroke = model.lineStylesBySeries[entry.element.name] {
                                _LegendStroke().stroke(entry.element.style, style: stroke).frame(width: 16, height: 8)
                            } else {
                                _LegendSwatch(style: entry.element.style, symbol: model.symbolsBySeries[entry.element.name] ?? .circle)
                            }
                            Text(entry.element.name).font(labelFont).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            if !model.sizeLegend.isEmpty {
                _LegendFlow {
                    ForEach(Array(model.sizeLegend.enumerated()), id: \.offset) { entry in
                        let diameter = 2 * (entry.element.area / .pi).squareRoot()
                        HStack(spacing: 5) {
                            Circle().fill(plain).frame(width: diameter, height: diameter)
                            Text(entry.element.label).font(labelFont).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
    }
}

/// A legend's line swatch: a level line across the middle.
struct _LegendStroke: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return path
    }
}

/// A legend's entries: left to right 8 pt apart in rows at least 16 pt high, a new row 8 pt
/// below where the next entry does not fit (measured, `charts/legend-scales`).
struct _LegendFlow: Layout {
    static let spacing: CGFloat = 8, rowHeight: CGFloat = 16
    /// At a chart's side every entry has a row of its own.
    var column = false

    private func rows(_ subviews: Subviews, width: CGFloat?) -> [(items: [(index: Int, size: CGSize)], height: CGFloat)] {
        var rows: [(items: [(index: Int, size: CGSize)], height: CGFloat)] = []
        var x: CGFloat = 0
        for (index, subview) in subviews.enumerated() {
            let size = subview.sizeThatFits(.unspecified)
            if rows.isEmpty || column || (width.map { x + size.width > $0 + 0.01 } ?? false) && !rows[rows.count - 1].items.isEmpty {
                rows.append(([], Self.rowHeight))
                x = 0
            }
            rows[rows.count - 1].items.append((index, size))
            rows[rows.count - 1].height = max(rows[rows.count - 1].height, size.height)
            x += size.width + Self.spacing
        }
        return rows
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = rows(subviews, width: proposal.width)
        let width = rows.map { $0.items.reduce(0) { $0 + $1.size.width } + Self.spacing * CGFloat(max($0.items.count - 1, 0)) }.max() ?? 0
        let height = rows.reduce(0) { $0 + $1.height } + Self.spacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(subviews, width: bounds.width) {
            var x = bounds.minX
            for item in row.items {
                subviews[item.index].place(at: CGPoint(x: x, y: y + (row.height - item.size.height) / 2), proposal: ProposedViewSize(item.size))
                x += item.size.width + Self.spacing
            }
            y += row.height + Self.spacing
        }
    }
}

struct _SymbolEntry: Identifiable {
    let id: String
    let view: AnyView
}

/// A legend's 8 pt swatch.
struct _LegendSwatch: View {
    let style: AnyShapeStyle
    let symbol: _SymbolShape
    var body: some View {
        _SymbolPath(symbol: symbol).fill(style).frame(width: 8, height: 8)
    }
}

/// The symbol shapes as a `Shape`.
struct _SymbolPath: Shape {
    let symbol: _SymbolShape
    func path(in rect: CGRect) -> Path { _symbolPath(symbol, in: rect) }
}

/// The symbols' outlines as Swift Charts draws them in an 8 pt box (measured from the legend
/// of `charts/legend-scales`): the square a little inside the box with soft corners, the
/// triangle and diamond a little outside it, and the cross, plus and asterisk of thick bars
/// with soft ends.
func _symbolPath(_ symbol: _SymbolShape, in rect: CGRect) -> Path {
    var path = Path()
    let c = CGPoint(x: rect.midX, y: rect.midY)
    let r = min(rect.width, rect.height) / 2
    /// A bar through the centre, `length` long and `thickness` thick, turned by `angle`.
    func bar(length: CGFloat, thickness: CGFloat, angle: CGFloat) -> Path {
        var bar = Path()
        bar.addRoundedRect(in: CGRect(x: -length / 2, y: -thickness / 2, width: length, height: thickness), cornerSize: CGSize(width: r * 0.15, height: r * 0.15))
        return bar.applying(CGAffineTransform(rotationAngle: angle)).applying(CGAffineTransform(translationX: c.x, y: c.y))
    }
    switch symbol {
    case .circle: path.addEllipse(in: rect)
    case .square:
        let side = r * 1.875
        path.addRoundedRect(in: CGRect(x: c.x - side / 2, y: c.y - side / 2, width: side, height: side), cornerSize: CGSize(width: r * 0.25, height: r * 0.25))
    case .triangle:
        path.move(to: CGPoint(x: c.x, y: c.y - r))
        path.addLine(to: CGPoint(x: c.x + r * 1.125, y: c.y + r))
        path.addLine(to: CGPoint(x: c.x - r * 1.125, y: c.y + r))
        path.closeSubpath()
    case .diamond:
        let d = r * 1.125
        path.move(to: CGPoint(x: c.x, y: c.y - d))
        path.addLine(to: CGPoint(x: c.x + d, y: c.y))
        path.addLine(to: CGPoint(x: c.x, y: c.y + d))
        path.addLine(to: CGPoint(x: c.x - d, y: c.y))
        path.closeSubpath()
    case .cross:
        // Two diagonal bars whose box is the symbol's.
        let t = r * 0.625
        let length = (2 * r - t) * 1.41421356 + t
        for angle in [CGFloat.pi / 4, -CGFloat.pi / 4] { path.addPath(bar(length: length, thickness: t, angle: angle)) }
    case .plus:
        let t = r * 0.75
        for angle in [CGFloat(0), .pi / 2] { path.addPath(bar(length: r * 2.25, thickness: t, angle: angle)) }
    case .asterisk:
        let t = r * 0.625
        for i in 0..<3 { path.addPath(bar(length: r * 2.25, thickness: t, angle: .pi / 2 + CGFloat(i) * .pi / 3)) }
    case .pentagon:
        for i in 0..<5 {
            let angle = -CGFloat.pi / 2 + CGFloat(i) * 2 * .pi / 5
            let p = CGPoint(x: c.x + r * CGFloat(_cos(Double(angle))), y: c.y + r * CGFloat(_sin(Double(angle))))
            if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        path.closeSubpath()
    }
    return path
}

/// The line height of an axis label without the engine (the proxy's geometry; the painter
/// measures the real one).
func _axisLabelLineHeight(_ platform: PlatformProfile) -> CGFloat {
    platform.name == "iOS" ? 15 : 14
}

// MARK: - Painting

/// Paints one chart into a canvas context.
@MainActor
struct _ChartPainter {
    var model: _ChartModel
    let configuration: _ChartConfiguration
    let labelFont: Font
    let context: GraphicsContext
    let size: CGSize

    static let gridColor = Color.primary.opacity(0.13)
    /// A tick's own colour: black at 26 % in the light appearance (`charts/tick-forms`).
    static let tickColor = Color.primary.opacity(0.305)

    func label(_ text: String) -> Text { Text(text).font(labelFont).foregroundStyle(Color.secondary) }

    /// The geometry for a size, given a way to measure labels.
    package static func geometry(model: _ChartModel, configuration: _ChartConfiguration, size: CGSize, labelHeight: CGFloat, labelWidth: (String) -> CGFloat, titleSize: (Axis) -> CGSize? = { _ in nil }) -> _ChartGeometry {
        var model = model
        return geometry(finishing: &model, configuration: configuration, size: size, labelHeight: labelHeight, labelWidth: labelWidth, titleSize: titleSize)
    }

    /// The geometry, leaving the model's scales finished for the plot's lengths.
    package static func geometry(finishing model: inout _ChartModel, configuration: _ChartConfiguration, size: CGSize, labelHeight: CGFloat, labelWidth: (String) -> CGFloat, titleSize: (Axis) -> CGSize? = { _ in nil }) -> _ChartGeometry {
        if model.isPie {
            return _ChartGeometry(plot: CGRect(origin: .zero, size: size), labelHeight: labelHeight, xLabelsVisible: false, yLabelsVisible: false, yAxisLeading: false, yLabelsInside: false)
        }
        let xVisible = configuration.xAxis.visibility != .hidden
        let yVisible = configuration.yAxis.visibility != .hidden
        let yPosition = configuration.yAxis.marks?.first?.position ?? .automatic
        let yLeading = yPosition == .leading
        // A nominal y axis draws its labels inside the bands, leading, wherever the axis is not
        // sent to the trailing side (`charts/scales`, `charts/stacking-signs`).
        let yInside = model.y.isNominal && yPosition != .trailing
        var plot = CGRect(origin: .zero, size: size)
        // The axis titles take strips off the chart's edges, the x axis's first.
        var titles: [_AxisTitleSlot] = []
        if configuration.xAxisLabel != nil {
            titles.append(_AxisTitleSlot(axis: .horizontal, configuration: configuration.xAxis, size: titleSize(.horizontal) ?? CGSize(width: 30, height: labelHeight), yAxisLeading: yLeading, taking: &plot))
        }
        if configuration.yAxisLabel != nil {
            titles.append(_AxisTitleSlot(axis: .vertical, configuration: configuration.yAxis, size: titleSize(.vertical) ?? CGSize(width: 30, height: labelHeight), yAxisLeading: yLeading, sharing: titles.first, taking: &plot))
        }
        // The x labels take a block below the plot.
        let xHasLabels = xVisible && (configuration.xAxis.marks?.first.map { $0.parts.contains { $0.kind == .label } || $0.partsForValue != nil } ?? true)
        if xHasLabels { plot.size.height -= labelHeight + _ChartGeometry.xAxisExtra }
        // A tick of a fixed length adds it below the labels' block; the labels stay where they
        // are, and an automatic tick takes no room (`charts/ticks`).
        if xVisible, case .fixed(let length)? = configuration.xAxis.marks?.first?.tickLength { plot.size.height -= length }
        // The y labels a column beside it (unless drawn inside the bands).
        _ChartModel.finish(&model.y, length: plot.height, marks: configuration.yAxis.marks, fixedDomain: configuration.yDomain != nil)
        let yHasLabels = yVisible && (configuration.yAxis.marks?.first.map { $0.parts.contains { $0.kind == .label } || $0.partsForValue != nil } ?? true)
        if yHasLabels && !yInside {
            let widest = model.y.ticks.map { labelWidth($0.label) }.max() ?? 0
            let column = widest.rounded(.up) + _ChartGeometry.labelGap
            if yLeading { plot.origin.x += column }
            plot.size.width -= column
        }
        // A y tick widens the column by its length (4 for an automatic one) without moving the
        // labels.
        if yVisible, let tick = configuration.yAxis.marks?.first?.tickLength {
            let extra: CGFloat
            switch tick {
            case .automatic: extra = _ChartGeometry.automaticTick
            case .fixed(let length): extra = length
            // One that runs to its label, or past it, takes nothing: what reaches past the label
            // draws outside the chart (`charts/tick-forms`).
            case .label, .longestLabel: extra = 0
            }
            if yLeading { plot.origin.x += extra }
            plot.size.width -= extra
        }
        _ChartModel.finish(&model.x, length: plot.width, marks: configuration.xAxis.marks, fixedDomain: configuration.xDomain != nil)
        var geometry = _ChartGeometry(plot: plot, labelHeight: labelHeight, xLabelsVisible: xHasLabels, yLabelsVisible: yHasLabels, yAxisLeading: yLeading, yLabelsInside: yInside)
        geometry.titles = titles
        return geometry
    }

    mutating func paint() {
        let sample = context.resolve(label("0"))
        let labelHeight = sample.measure(in: CGSize(width: 1000, height: 1000)).height
        var finished = model
        let geometry = Self.geometry(finishing: &finished, configuration: configuration, size: size, labelHeight: labelHeight, labelWidth: { text in
            context.resolve(label(text)).measure(in: CGSize(width: 1000, height: 1000)).width
        }, titleSize: { axis in
            context.resolveSymbol(id: axis == .horizontal ? "axis.x" : "axis.y")?.size
        })
        model = finished
        let plot = geometry.plot
        guard plot.width > 0, plot.height > 0 else { return }

        // The marks paint over the axes' labels and titles (`charts/symbol-scales`: a large
        // symbol covers the label behind it).
        if !model.isPie { paintGrid(geometry); paintTicks(geometry); paintLabels(geometry) }
        var frames: [Int: CGRect] = [:]
        let ordered = model.records.indices.sorted { (model.records[$0].zIndex, $0) < (model.records[$1].zIndex, $1) }
        // Lines and areas join the records of a series; the others paint one by one.
        var painted = Set<Int>()
        for i in ordered where !painted.contains(i) {
            let r = model.records[i]
            switch r.kind {
            case .line, .area:
                let members = ordered.filter { j in
                    let o = model.records[j]
                    return j == i || (!painted.contains(j) && o.kind == r.kind && o.series == r.series && o.styleSeries == r.styleSeries && o.dodge == r.dodge && o.lineGroup == r.lineGroup && Self.isBandAcrossX(o) == Self.isBandAcrossX(r))
                }
                let frame = paintPath(members, kind: r.kind, geometry: geometry)
                for m in members { painted.insert(m); frames[m] = frame }
            case .bar, .rectangle:
                frames[i] = paintBar(r, geometry: geometry); painted.insert(i)
            case .point:
                frames[i] = paintPoint(r, geometry: geometry); painted.insert(i)
            case .rule:
                frames[i] = paintRule(r, geometry: geometry); painted.insert(i)
            case .sector:
                frames[i] = paintSector(r, geometry: geometry); painted.insert(i)
            }
        }
        for (i, r) in model.records.enumerated() where !r.annotations.isEmpty {
            guard let frame = frames[i] else { continue }
            for (j, annotation) in r.annotations.enumerated() {
                paintAnnotation(annotation, id: "\(r.index).\(j)", frame: frame, geometry: geometry)
            }
        }
    }

    // MARK: Grid and labels

    private func gridStroke(dashed: Bool, custom: StrokeStyle?) -> StrokeStyle {
        if let custom { return custom }
        return StrokeStyle(lineWidth: 1, dash: dashed ? [3, 3] : [])
    }

    private func xParts(for tick: _Tick, index: Int, count: Int) -> [_AxisPart] {
        guard let marks = configuration.xAxis.marks?.first else { return _AxisPart.defaults }
        return marks.resolvedParts(for: AxisValue(index: index, count: count, value: tick.value))
    }

    private func yParts(for tick: _Tick, index: Int, count: Int) -> [_AxisPart] {
        guard let marks = configuration.yAxis.marks?.first else { return _AxisPart.defaults }
        return marks.resolvedParts(for: AxisValue(index: index, count: count, value: tick.value))
    }

    private mutating func paintGrid(_ geometry: _ChartGeometry) {
        let plot = geometry.plot
        if configuration.xAxis.visibility != .hidden {
            // A nominal axis rules the band edges; a continuous one its ticks.
            let positions: [(CGFloat, _AxisPart?)]
            if model.x.isNominal {
                let n = model.x.ticks.count
                positions = (0...max(n, 1)).map { i in (plot.minX + model.x.placed(CGFloat(i) / CGFloat(max(n, 1))) * plot.width, gridPart(xParts(for: model.x.ticks[min(i, max(n - 1, 0))], index: min(i, max(n - 1, 0)), count: n))) }
            } else {
                positions = model.x.ticks.enumerated().map { ($0.element.fraction * plot.width + plot.minX, gridPart(xParts(for: $0.element, index: $0.offset, count: model.x.ticks.count))) }
            }
            // The default marks' line runs on below the plot through the labels' block, in the
            // same dashes (measured, `charts/bar` and `charts/stacking`).
            let below = configuration.xAxis.marks == nil && geometry.xLabelsVisible ? geometry.labelHeight + _ChartGeometry.xAxisExtra : 0
            for (x, part) in positions {
                guard let part else { continue }
                var line = Path()
                line.move(to: CGPoint(x: x, y: plot.minY))
                line.addLine(to: CGPoint(x: x, y: plot.maxY + below))
                context.stroke(line, with: .color(part.color ?? Self.gridColor), style: gridStroke(dashed: true, custom: part.stroke ?? configuration.xAxis.marks?.first?.stroke))
            }
        }
        if configuration.yAxis.visibility != .hidden {
            let positions: [(CGFloat, _AxisPart?)]
            if model.y.isNominal {
                let n = model.y.ticks.count
                positions = (0...max(n, 1)).map { i in (plot.maxY - model.y.placed(CGFloat(i) / CGFloat(max(n, 1))) * plot.height, gridPart(yParts(for: model.y.ticks[min(i, max(n - 1, 0))], index: min(i, max(n - 1, 0)), count: n))) }
            } else {
                positions = model.y.ticks.enumerated().map { (plot.maxY - $0.element.fraction * plot.height, gridPart(yParts(for: $0.element, index: $0.offset, count: model.y.ticks.count))) }
            }
            for (y, part) in positions {
                guard let part else { continue }
                var line = Path()
                line.move(to: CGPoint(x: plot.minX, y: y))
                line.addLine(to: CGPoint(x: plot.maxX, y: y))
                context.stroke(line, with: .color(part.color ?? Self.gridColor), style: gridStroke(dashed: false, custom: part.stroke ?? configuration.yAxis.marks?.first?.stroke))
            }
        }
    }

    /// The ticks an axis's marks ask for (`AxisTick`; the default marks' line below the plot is the grid line's, in `paintGrid`), measured on
    /// macOS 27 in `charts/ticks`: a line from the plot's edge outwards, centred on the value's
    /// position, or on each band edge of a nominal axis whether or not the tick is `centered`.
    /// A fixed length is that long. An automatic x tick is 4 pt, or runs through the labels'
    /// block when the marks have labels; an automatic y tick is 4 pt. A `.label` tick runs to
    /// the end of its label (the x axis's `.label` forms are not measured and run through the
    /// labels' block).
    private mutating func paintTicks(_ geometry: _ChartGeometry) {
        let plot = geometry.plot
        // A tick as it comes is half a point of a darker grey than the grid's, and an x axis's
        // is dashed like its grid lines (measured, `charts/tick-forms`).
        func stroke(_ part: _AxisPart, dashed: Bool) -> StrokeStyle { part.stroke ?? StrokeStyle(lineWidth: 0.5, dash: dashed ? [3, 3] : []) }
        if configuration.xAxis.visibility != .hidden, configuration.xAxis.marks?.first != nil {
            let count = model.x.ticks.count
            let block = geometry.xLabelsVisible ? geometry.labelHeight + _ChartGeometry.xAxisExtra : 0
            var positions: [(CGFloat, Int)] = []
            if model.x.isNominal {
                guard count > 0 else { return }
                positions = (0...count).map { (plot.minX + model.x.placed(CGFloat($0) / CGFloat(count)) * plot.width, min($0, count - 1)) }
            } else {
                positions = model.x.ticks.enumerated().map { (plot.minX + $0.element.fraction * plot.width, $0.offset) }
            }
            for (x, index) in positions {
                guard let part = xParts(for: model.x.ticks[index], index: index, count: count).first(where: { $0.kind == .tick }),
                      let kind = part.tickLength else { continue }
                let length: CGFloat
                switch kind {
                case .fixed(let fixed): length = fixed
                case .automatic: length = geometry.xLabelsVisible ? block : _ChartGeometry.automaticTick
                case .label(let past), .longestLabel(let past): length = block + past
                }
                var line = Path()
                line.move(to: CGPoint(x: x, y: plot.maxY))
                line.addLine(to: CGPoint(x: x, y: plot.maxY + length))
                context.stroke(line, with: .color(part.color ?? Self.tickColor), style: stroke(part, dashed: true))
            }
        }
        if configuration.yAxis.visibility != .hidden, configuration.yAxis.marks?.first != nil {
            let count = model.y.ticks.count
            guard count > 0 else { return }
            let widths: [CGFloat] = geometry.yLabelsVisible && !geometry.yLabelsInside ? model.y.ticks.enumerated().map { index, tick in
                guard let part = labelPart(yParts(for: tick, index: index, count: count)) else { return 0 }
                return context.resolve(label(labelText(for: tick, part: part))).measure(in: CGSize(width: 1000, height: 1000)).width
            } : Array(repeating: 0, count: count)
            let widest = widths.max() ?? 0
            var positions: [(CGFloat, Int)] = []
            if model.y.isNominal {
                positions = (0...count).map { (plot.maxY - model.y.placed(CGFloat($0) / CGFloat(count)) * plot.height, min($0, count - 1)) }
            } else {
                positions = model.y.ticks.enumerated().map { (plot.maxY - $0.element.fraction * plot.height, $0.offset) }
            }
            for (y, index) in positions {
                guard let part = yParts(for: model.y.ticks[index], index: index, count: count).first(where: { $0.kind == .tick }),
                      let kind = part.tickLength else { continue }
                let length: CGFloat
                switch kind {
                case .fixed(let fixed): length = fixed
                case .automatic: length = _ChartGeometry.automaticTick
                case .label(let past): length = (widths[index] > 0 ? _ChartGeometry.labelGap + widths[index] : 0) + past
                case .longestLabel(let past): length = (widest > 0 ? _ChartGeometry.labelGap + widest : 0) + past
                }
                let start = geometry.yAxisLeading ? plot.minX : plot.maxX
                var line = Path()
                line.move(to: CGPoint(x: start, y: y))
                line.addLine(to: CGPoint(x: geometry.yAxisLeading ? start - length : start + length, y: y))
                context.stroke(line, with: .color(part.color ?? Self.tickColor), style: stroke(part, dashed: false))
            }
        }
    }

    private func gridPart(_ parts: [_AxisPart]) -> _AxisPart? { parts.first { $0.kind == .gridLine } }
    private func labelPart(_ parts: [_AxisPart]) -> _AxisPart? { parts.first { $0.kind == .label } }

    private func labelText(for tick: _Tick, part: _AxisPart) -> String {
        part.format?(tick.value) ?? tick.label
    }

    private mutating func paintLabels(_ geometry: _ChartGeometry) {
        let plot = geometry.plot
        if geometry.xLabelsVisible {
            let count = model.x.ticks.count
            for (i, tick) in model.x.ticks.enumerated() {
                guard let part = labelPart(xParts(for: tick, index: i, count: count)) else { continue }
                let text = context.resolve(label(labelText(for: tick, part: part)))
                let width = text.measure(in: CGSize(width: 1000, height: 1000)).width
                let y = plot.maxY + _ChartGeometry.labelBelow
                if model.x.isNominal {
                    let center = plot.minX + tick.fraction * plot.width
                    context.draw(text, at: CGPoint(x: center, y: y), anchor: .top)
                } else {
                    // Leading of the tick, 4 pt after it; a label past the plot's end is dropped.
                    let x = plot.minX + tick.fraction * plot.width + _ChartGeometry.labelGap
                    guard x + width <= plot.maxX + 0.5 else { continue }
                    context.draw(text, at: CGPoint(x: x, y: y), anchor: .topLeading)
                }
            }
        }
        for title in geometry.titles {
            guard let symbol = context.resolveSymbol(id: title.axis == .horizontal ? "axis.x" : "axis.y") else { continue }
            let center = title.center(plot: plot, chart: CGRect(origin: .zero, size: size))
            if title.isColumn {
                // A title beside the plot reads downwards: turned a quarter clockwise.
                var turned = context
                turned.translateBy(x: center.x, y: center.y)
                turned.rotate(by: .degrees(90))
                turned.draw(symbol, at: .zero, anchor: .center)
            } else {
                context.draw(symbol, at: center, anchor: .center)
            }
        }
        if geometry.yLabelsVisible {
            let count = model.y.ticks.count
            for (i, tick) in model.y.ticks.enumerated() {
                guard let part = labelPart(yParts(for: tick, index: i, count: count)) else { continue }
                let text = context.resolve(label(labelText(for: tick, part: part)))
                if geometry.yLabelsInside {
                    // Inside the band's top, leading (horizontal bar charts).
                    let top = plot.maxY - tick.bandEnd * plot.height
                    context.draw(text, at: CGPoint(x: plot.minX + _ChartGeometry.labelGap, y: top + _ChartGeometry.labelBelow), anchor: .topLeading)
                } else if model.y.isNominal {
                    let center = plot.maxY - tick.fraction * plot.height
                    if geometry.yAxisLeading {
                        context.draw(text, at: CGPoint(x: plot.minX - _ChartGeometry.labelGap, y: center), anchor: .trailing)
                    } else {
                        context.draw(text, at: CGPoint(x: plot.maxX + _ChartGeometry.labelGap, y: center), anchor: .leading)
                    }
                } else {
                    let y = plot.maxY - tick.fraction * plot.height
                    if geometry.yAxisLeading {
                        context.draw(text, at: CGPoint(x: plot.minX - _ChartGeometry.labelGap, y: y), anchor: .trailing)
                    } else {
                        context.draw(text, at: CGPoint(x: plot.maxX + _ChartGeometry.labelGap, y: y), anchor: .leading)
                    }
                }
            }
        }
    }

    // MARK: Marks

    private func shading(_ r: _MarkRecord) -> GraphicsContext.Shading {
        if let style = r.style { return .style(style) }
        return .color(_ChartModel.defaultColor)
    }

    private func withOpacity(_ r: _MarkRecord, _ body: (GraphicsContext) -> Void) {
        if r.opacity < 1 {
            var faded = context
            faded.opacity *= r.opacity
            body(faded)
        } else {
            body(context)
        }
    }

    /// A sector: its share of the sum of the sectors' angles, clockwise from the top in the
    /// order the marks come, between its radii (each a fraction of the circle's radius with
    /// `ratio`, points with `fixed`, or the radius less points with `inset`), the edges moved
    /// in by half the angular inset, so neighbours are that far apart all along.
    private func paintSector(_ r: _MarkRecord, geometry: _ChartGeometry) -> CGRect? {
        guard let span = _sectorSpan(r, records: model.records) else { return nil }
        let plot = geometry.plot
        let center = CGPoint(x: plot.midX, y: plot.midY)
        let full = min(plot.width, plot.height) / 2
        let (inner, outer) = _sectorRadii(inner: r.innerRadius, outer: r.outerRadius, full: full)
        guard outer > 0, span.upperBound > span.lowerBound else { return nil }
        let path = _sectorPath(center: center, inner: inner, outer: outer, start: span.lowerBound, end: span.upperBound, inset: r.angularInset ?? 0, cornerRadius: r.cornerRadius)
        withOpacity(r) { ctx in ctx.fill(path, with: shading(r), style: FillStyle(eoFill: true)) }
        return path.boundingRect.offsetBy(dx: r.offset.width, dy: r.offset.height)
    }

    /// A bar or rectangle: a band on one axis, a value or range on the other.
    private func paintBar(_ r: _MarkRecord, geometry: _ChartGeometry) -> CGRect? {
        let plot = geometry.plot
        var rect: CGRect
        let xValue = r.x ?? r.xStart
        let yValue = r.y ?? r.yStart
        // Which axis holds the band: the nominal one, else the one with a single value.
        let horizontalBand: Bool
        if model.x.isNominal, xValue != nil { horizontalBand = true }
        else if model.y.isNominal, yValue != nil { horizontalBand = false }
        else if r.xStart != nil, r.xEnd != nil, r.yStart != nil, r.yEnd != nil {
            // A rectangle between four values.
            guard let x0 = geometry.x(model, r.xStart!), let x1 = geometry.x(model, r.xEnd!), let y0 = geometry.y(model, r.yStart!), let y1 = geometry.y(model, r.yEnd!) else { return nil }
            let rect = r.edges.applied(to: CGRect(x: min(x0, x1), y: min(y0, y1), width: abs(x1 - x0), height: abs(y1 - y0)).offsetBy(dx: r.offset.width, dy: r.offset.height))
            withOpacity(r) { ctx in ctx.fill(r.cornerRadius > 0 ? Path(roundedRect: rect, cornerRadius: r.cornerRadius) : Path(rect), with: shading(r)) }
            return rect
        }
        else if r.kind == .rectangle, (r.xStart != nil && r.xEnd != nil && yValue == nil) || (r.yStart != nil && r.yEnd != nil && xValue == nil) {
            // A span across the whole plot on the axis without values.
            var x0 = plot.minX, x1 = plot.maxX, y0 = plot.maxY, y1 = plot.minY
            if let s = r.xStart, let e = r.xEnd {
                guard let a = geometry.x(model, s), let b = geometry.x(model, e) else { return nil }
                x0 = a; x1 = b
            }
            if let s = r.yStart, let e = r.yEnd {
                guard let a = geometry.y(model, s), let b = geometry.y(model, e) else { return nil }
                y0 = a; y1 = b
            }
            let rect = r.edges.applied(to: CGRect(x: min(x0, x1), y: min(y0, y1), width: abs(x1 - x0), height: abs(y1 - y0)).offsetBy(dx: r.offset.width, dy: r.offset.height))
            withOpacity(r) { ctx in ctx.fill(r.cornerRadius > 0 ? Path(roundedRect: rect, cornerRadius: r.cornerRadius) : Path(rect), with: shading(r)) }
            return rect
        }
        else if r.xStart != nil, r.xEnd != nil { horizontalBand = false }
        else { horizontalBand = true }
        if horizontalBand, let xv = xValue {
            guard let (x0, x1) = geometry.bandExtent(model.x, along: plot.width, start: plot.minX, value: xv, dimension: r.width, inside: false, records: model.records, axis: .horizontal) else { return nil }
            var yStart = r.yStart.flatMap { geometry.y(model, $0) } ?? geometry.y(model, .number(0)) ?? plot.maxY
            var yEnd = (r.yEnd ?? r.y).flatMap { geometry.y(model, $0) } ?? plot.minY
            // A bar between heights given in points: from the plot's bottom edge and top unless set.
            if r.pointStart != nil || r.pointEnd != nil {
                yStart = r.pointStart.map { plot.minY + $0 } ?? plot.maxY
                yEnd = r.pointEnd.map { plot.minY + $0 } ?? plot.minY
            }
            rect = CGRect(x: x0, y: min(yStart, yEnd), width: x1 - x0, height: abs(yEnd - yStart))
            // The band may be dodged into sub-bands.
            if let dodge = r.dodge, !model.y.isNominal {
                let dodges = dodgeValues(for: r)
                if let index = dodges.firstIndex(of: dodge), dodges.count > 1 {
                    let w = rect.width / CGFloat(dodges.count)
                    rect = CGRect(x: rect.minX + CGFloat(index) * w, y: rect.minY, width: w, height: rect.height)
                }
            }
            rect = r.edges.applied(to: rect.offsetBy(dx: r.offset.width, dy: r.offset.height))
            withOpacity(r) { ctx in ctx.fill(barPath(rect, for: r, towards: yEnd <= yStart ? .top : .bottom), with: shading(r)) }
        } else if let yv = yValue {
            guard let (y1, y0) = geometry.bandExtent(model.y, along: -plot.height, start: plot.maxY, value: yv, dimension: r.height, inside: geometry.yLabelsInside, records: model.records, axis: .vertical).map({ ($0.0, $0.1) }) else { return nil }
            var xStart = r.xStart.flatMap { geometry.x(model, $0) } ?? geometry.x(model, .number(0)) ?? plot.minX
            var xEnd = (r.xEnd ?? r.x).flatMap { geometry.x(model, $0) } ?? plot.maxX
            // A bar between points from the plot's leading edge: its whole width unless set.
            if r.pointStart != nil || r.pointEnd != nil {
                xStart = r.pointStart.map { plot.minX + $0 } ?? plot.minX
                xEnd = r.pointEnd.map { plot.minX + $0 } ?? plot.maxX
            }
            rect = CGRect(x: min(xStart, xEnd), y: min(y0, y1), width: abs(xEnd - xStart), height: abs(y1 - y0))
            if let dodge = r.dodge {
                let dodges = dodgeValues(for: r)
                if let index = dodges.firstIndex(of: dodge), dodges.count > 1 {
                    let h = rect.height / CGFloat(dodges.count)
                    rect = CGRect(x: rect.minX, y: rect.minY + CGFloat(index) * h, width: rect.width, height: h)
                }
            }
            rect = r.edges.applied(to: rect.offsetBy(dx: r.offset.width, dy: r.offset.height))
            withOpacity(r) { ctx in ctx.fill(barPath(rect, for: r, towards: xEnd >= xStart ? .trailing : .leading), with: shading(r)) }
        } else {
            return nil
        }
        return rect
    }

    private func dodgeValues(for r: _MarkRecord) -> [String] {
        var values: [String] = []
        for other in model.records where other.kind == r.kind {
            if let d = other.dodge, !values.contains(d) { values.append(d) }
        }
        return values
    }

    /// Bars round the corners at their value end only (measured: a 4 pt radius leaves the
    /// baseline end square).
    /// Swift Charts' own rounding of a bar's outer ends (measured on macOS 27, `charts/stacking`).
    static let barCornerRadius: CGFloat = 2

    /// A bar's outline. With `cornerRadius(_:)` its value end is rounded by that radius; without,
    /// the ends that are its stack's outer ends are rounded by 2 pt: the value end of a bar on
    /// its own or the last of a stack, and both ends of a centred stack (measured,
    /// `charts/stacking`: bars inside a stack meet square).
    private func barPath(_ rect: CGRect, for record: _MarkRecord, towards edge: Edge) -> Path {
        if record.hasCornerRadius { return barPath(rect, radius: record.cornerRadius, towards: edge) }
        switch (record.roundsStart, record.roundsEnd) {
        case (false, false): return Path(rect)
        case (true, true):
            let r = min(Self.barCornerRadius, rect.width / 2, rect.height / 2)
            return Path(roundedRect: rect, cornerRadius: r, style: .circular)
        case (false, true): return barPath(rect, radius: Self.barCornerRadius, towards: edge)
        case (true, false):
            let opposite: Edge = switch edge {
            case .top: .bottom
            case .bottom: .top
            case .leading: .trailing
            case .trailing: .leading
            }
            return barPath(rect, radius: Self.barCornerRadius, towards: opposite)
        }
    }

    private func barPath(_ rect: CGRect, radius: CGFloat, towards edge: Edge) -> Path {
        guard radius > 0 else { return Path(rect) }
        let r = min(radius, rect.width / 2, rect.height / 2)
        var path = Path()
        switch edge {
        case .top:
            path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + r))
            path.addArc(center: CGPoint(x: rect.minX + r, y: rect.minY + r), radius: r, startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
            path.addLine(to: CGPoint(x: rect.maxX - r, y: rect.minY))
            path.addArc(center: CGPoint(x: rect.maxX - r, y: rect.minY + r), radius: r, startAngle: .degrees(270), endAngle: .degrees(360), clockwise: false)
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        case .bottom:
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - r))
            path.addArc(center: CGPoint(x: rect.maxX - r, y: rect.maxY - r), radius: r, startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false)
            path.addLine(to: CGPoint(x: rect.minX + r, y: rect.maxY))
            path.addArc(center: CGPoint(x: rect.minX + r, y: rect.maxY - r), radius: r, startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false)
        case .trailing:
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX - r, y: rect.minY))
            path.addArc(center: CGPoint(x: rect.maxX - r, y: rect.minY + r), radius: r, startAngle: .degrees(270), endAngle: .degrees(360), clockwise: false)
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - r))
            path.addArc(center: CGPoint(x: rect.maxX - r, y: rect.maxY - r), radius: r, startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false)
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        case .leading:
            path.move(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX + r, y: rect.maxY))
            path.addArc(center: CGPoint(x: rect.minX + r, y: rect.maxY - r), radius: r, startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false)
            path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + r))
            path.addArc(center: CGPoint(x: rect.minX + r, y: rect.minY + r), radius: r, startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
        }
        path.closeSubpath()
        return path
    }

    private func symbolDiameter(_ r: _MarkRecord) -> CGFloat {
        let area = r.symbolSize ?? _defaultSymbolArea
        return 2 * CGFloat((Double(area) / Double.pi).squareRoot())
    }

    private func paintPoint(_ r: _MarkRecord, geometry: _ChartGeometry) -> CGRect? {
        guard let xv = r.x, let yv = r.y, let x = geometry.x(model, xv), let y = geometry.y(model, yv) else { return nil }
        let d = symbolDiameter(r)
        let rect = CGRect(x: x - d / 2 + r.offset.width, y: y - d / 2 + r.offset.height, width: d, height: d)
        paintSymbol(r, in: rect)
        return rect
    }

    /// A record's symbol in `rect`: its view, its own shape or a basic symbol.
    private func paintSymbol(_ r: _MarkRecord, in rect: CGRect) {
        if r.symbolView != nil {
            guard let symbol = context.resolveSymbol(id: "symbol.\(r.index)") else { return }
            withOpacity(r) { ctx in ctx.draw(symbol, at: CGPoint(x: rect.midX, y: rect.midY), anchor: .center) }
            return
        }
        guard rect.width > 0, rect.height > 0 else { return }
        let path = r.customSymbol?.path(rect) ?? _symbolPath(r.symbol, in: rect)
        if let style = r.customSymbol?.style {
            withOpacity(r) { ctx in ctx.stroke(path, with: shading(r), style: style) }
        } else {
            withOpacity(r) { ctx in ctx.fill(path, with: shading(r)) }
        }
    }

    /// A rule: across the plot at a value, or between two values; 2 pt with round caps.
    private func paintRule(_ r: _MarkRecord, geometry: _ChartGeometry) -> CGRect? {
        let plot = geometry.plot
        let style = r.lineStyle ?? StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)
        var path = Path()
        var frame: CGRect
        if let yv = r.y ?? r.yStart, r.x == nil, r.xStart == nil || r.xEnd == nil {
            guard let y = geometry.y(model, yv) else { return nil }
            let x0 = r.xStart.flatMap { geometry.x(model, $0) } ?? plot.minX
            let x1 = r.xEnd.flatMap { geometry.x(model, $0) } ?? plot.maxX
            path.move(to: CGPoint(x: x0, y: y)); path.addLine(to: CGPoint(x: x1, y: y))
            frame = CGRect(x: x0, y: y - style.lineWidth / 2, width: x1 - x0, height: style.lineWidth)
        } else if let xv = r.x ?? r.xStart, r.y == nil, r.yStart == nil || r.yEnd == nil {
            guard let x = geometry.x(model, xv) else { return nil }
            let y0 = r.yStart.flatMap { geometry.y(model, $0) } ?? plot.maxY
            let y1 = r.yEnd.flatMap { geometry.y(model, $0) } ?? plot.minY
            path.move(to: CGPoint(x: x, y: y0)); path.addLine(to: CGPoint(x: x, y: y1))
            frame = CGRect(x: x - style.lineWidth / 2, y: min(y0, y1), width: style.lineWidth, height: abs(y1 - y0))
        } else if let xv = r.x, let y0v = r.yStart, let y1v = r.yEnd {
            guard let x = geometry.x(model, xv), let y0 = geometry.y(model, y0v), let y1 = geometry.y(model, y1v) else { return nil }
            path.move(to: CGPoint(x: x, y: y0)); path.addLine(to: CGPoint(x: x, y: y1))
            frame = CGRect(x: x - style.lineWidth / 2, y: min(y0, y1), width: style.lineWidth, height: abs(y1 - y0))
        } else if let yv = r.y, let x0v = r.xStart, let x1v = r.xEnd {
            guard let y = geometry.y(model, yv), let x0 = geometry.x(model, x0v), let x1 = geometry.x(model, x1v) else { return nil }
            path.move(to: CGPoint(x: x0, y: y)); path.addLine(to: CGPoint(x: x1, y: y))
            frame = CGRect(x: min(x0, x1), y: y - style.lineWidth / 2, width: abs(x1 - x0), height: style.lineWidth)
        } else if let x0v = r.xStart, let x1v = r.xEnd, let y0v = r.yStart, let y1v = r.yEnd {
            guard let x0 = geometry.x(model, x0v), let x1 = geometry.x(model, x1v), let y0 = geometry.y(model, y0v), let y1 = geometry.y(model, y1v) else { return nil }
            path.move(to: CGPoint(x: x0, y: y0)); path.addLine(to: CGPoint(x: x1, y: y1))
            frame = CGRect(x: min(x0, x1), y: min(y0, y1), width: abs(x1 - x0), height: abs(y1 - y0))
        } else {
            return nil
        }
        path = path.applying(CGAffineTransform(translationX: r.offset.width, y: r.offset.height))
        withOpacity(r) { ctx in ctx.stroke(path, with: shading(r), style: style) }
        return frame.offsetBy(dx: r.offset.width, dy: r.offset.height)
    }

    /// Whether an area runs across x (`AreaMark(xStart:xEnd:y:)`) rather than up from x. Bands of
    /// the two orientations never join one path, so neither drops the other's records.
    private static func isBandAcrossX(_ r: _MarkRecord) -> Bool {
        r.kind == .area && r.x == nil && r.y != nil && (r.xStart != nil || r.xEnd != nil)
    }

    /// A line or area through a series' records, in data order.
    private func paintPath(_ members: [Int], kind: _MarkKind, geometry: _ChartGeometry) -> CGRect? {
        let plot = geometry.plot
        let records = members.map { model.records[$0] }
        guard let first = records.first else { return nil }
        var points: [CGPoint] = []
        var pointRecords: [_MarkRecord] = []
        var lows: [CGPoint] = []
        // A band across x (`AreaMark(xStart:xEnd:y:)`): the edge runs down the y values, filled
        // back to each start (or to zero).
        let acrossX = Self.isBandAcrossX(first)
        for r in records where acrossX {
            guard let yv = r.y, let y = geometry.y(model, yv), let x = (r.xEnd ?? r.x).flatMap({ geometry.x(model, $0) }) else { continue }
            points.append(CGPoint(x: x + r.offset.width, y: y + r.offset.height))
            pointRecords.append(r)
            let low = r.xStart.flatMap { geometry.x(model, $0) } ?? (model.x.isNominal ? plot.minX : (geometry.x(model, .number(0)) ?? plot.minX))
            lows.append(CGPoint(x: min(max(low, plot.minX), plot.maxX) + r.offset.width, y: y + r.offset.height))
        }
        for r in records where !acrossX {
            guard let xv = r.x, let x = geometry.x(model, xv) else { continue }
            let top = (r.yEnd ?? r.y).flatMap { geometry.y(model, $0) }
            guard let y = top else { continue }
            points.append(CGPoint(x: x + r.offset.width, y: y + r.offset.height))
            pointRecords.append(r)
            let low = r.yStart.flatMap { geometry.y(model, $0) } ?? (model.y.isNominal ? plot.maxY : (geometry.y(model, .number(0)) ?? plot.maxY))
            lows.append(CGPoint(x: x + r.offset.width, y: min(max(low, plot.minY), plot.maxY) + r.offset.height))
        }
        guard !points.isEmpty else { return nil }
        let upper = _interpolated(points, method: first.interpolation)
        var frame = upper.boundingRect
        if kind == .line {
            let style = first.lineStyle ?? StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)
            withOpacity(first) { ctx in ctx.stroke(upper, with: shading(first), style: style) }
            for (p, r) in zip(points, pointRecords) where r.symbolSize != nil || r.symbolView != nil {
                let d = symbolDiameter(r)
                paintSymbol(r, in: CGRect(x: p.x - d / 2, y: p.y - d / 2, width: d, height: d))
            }
            frame = frame.insetBy(dx: -style.lineWidth / 2, dy: -style.lineWidth / 2)
        } else {
            var area = upper
            for p in lows.reversed() { area.addLine(to: p) }
            area.closeSubpath()
            withOpacity(first) { ctx in ctx.fill(area, with: shading(first)) }
            frame = area.boundingRect
        }
        return frame
    }

    // MARK: Annotations

    private func paintAnnotation(_ annotation: _Annotation, id: String, frame: CGRect, geometry: _ChartGeometry) {
        guard let symbol = context.resolveSymbol(id: id) else { return }
        let size = symbol.size
        let spacing = annotation.spacing ?? 4
        var position = annotation.position
        if position == .automatic { position = .top }
        let alignment = annotation.alignment
        func alignedX() -> CGFloat {
            switch alignment.horizontal {
            case .leading: return frame.minX
            case .trailing: return frame.maxX - size.width
            default: return frame.midX - size.width / 2
            }
        }
        func alignedY() -> CGFloat {
            switch alignment.vertical {
            case .top: return frame.minY
            case .bottom: return frame.maxY - size.height
            default: return frame.midY - size.height / 2
            }
        }
        var origin: CGPoint
        switch position {
        case .top: origin = CGPoint(x: alignedX(), y: frame.minY - spacing - size.height)
        case .bottom: origin = CGPoint(x: alignedX(), y: frame.maxY + spacing)
        case .leading: origin = CGPoint(x: frame.minX - spacing - size.width, y: alignedY())
        case .trailing: origin = CGPoint(x: frame.maxX + spacing, y: alignedY())
        case .topLeading: origin = CGPoint(x: frame.minX - spacing - size.width, y: frame.minY - spacing - size.height)
        case .topTrailing: origin = CGPoint(x: frame.maxX + spacing, y: frame.minY - spacing - size.height)
        case .bottomLeading: origin = CGPoint(x: frame.minX - spacing - size.width, y: frame.maxY + spacing)
        case .bottomTrailing: origin = CGPoint(x: frame.maxX + spacing, y: frame.maxY + spacing)
        case .overlay, .automatic: origin = CGPoint(x: alignedX(), y: alignedY())
        }
        context.draw(symbol, in: CGRect(origin: origin, size: size))
    }
}

/// A path through points by an interpolation method.
func _interpolated(_ points: [CGPoint], method: InterpolationMethod) -> Path {
    var path = Path()
    guard let first = points.first else { return path }
    path.move(to: first)
    guard points.count > 1 else { return path }
    switch method {
    case .linear:
        for p in points.dropFirst() { path.addLine(to: p) }
    case .stepStart:
        for (a, b) in zip(points, points.dropFirst()) { path.addLine(to: CGPoint(x: a.x, y: b.y)); path.addLine(to: b) }
    case .stepEnd:
        for (a, b) in zip(points, points.dropFirst()) { path.addLine(to: CGPoint(x: b.x, y: a.y)); path.addLine(to: b) }
    case .stepCenter:
        for (a, b) in zip(points, points.dropFirst()) {
            let mid = (a.x + b.x) / 2
            path.addLine(to: CGPoint(x: mid, y: a.y)); path.addLine(to: CGPoint(x: mid, y: b.y)); path.addLine(to: b)
        }
    case .catmullRom, .cardinal, .monotone:
        // Catmull-Rom as cubic Béziers (tension 0.5; monotone clamps overshoot by halving the tangents).
        let tension: CGFloat = method == .monotone ? 0.25 : 0.5
        for i in 0..<(points.count - 1) {
            let p0 = points[max(i - 1, 0)], p1 = points[i], p2 = points[i + 1], p3 = points[min(i + 2, points.count - 1)]
            let c1 = CGPoint(x: p1.x + (p2.x - p0.x) * tension / 3, y: p1.y + (p2.y - p0.y) * tension / 3)
            let c2 = CGPoint(x: p2.x - (p3.x - p1.x) * tension / 3, y: p2.y - (p3.y - p1.y) * tension / 3)
            path.addCurve(to: p2, control1: c1, control2: c2)
        }
    }
    return path
}

// MARK: - Sectors

/// A sector's start and end angles in radians, clockwise from the top: the running sum of the
/// sectors' angle values (zero and negative values take no share) over their total.
package func _sectorSpan(_ record: _MarkRecord, records: [_MarkRecord]) -> ClosedRange<Double>? {
    let sectors = records.filter { $0.kind == .sector }
    func share(_ r: _MarkRecord) -> Double { max(r.angle?.number ?? 0, 0) }
    let total = sectors.reduce(0) { $0 + share($1) }
    guard total > 0, let i = sectors.firstIndex(where: { $0.index == record.index }) else { return nil }
    let before = sectors[..<i].reduce(0) { $0 + share($1) }
    let top = -Double.pi / 2
    let start = top + before / total * 2 * .pi
    return start...(start + share(sectors[i]) / total * 2 * .pi)
}

/// A radius for a mark dimension against the circle's.
/// A sector's radii: the outer one against the plot's radius, the inner one against the outer
/// one (a ratio of it, or an inset from it), as Swift Charts resolves them.
package func _sectorRadii(inner: MarkDimension, outer: MarkDimension, full: CGFloat) -> (inner: CGFloat, outer: CGFloat) {
    let outerRadius = max(_sectorRadius(outer, full: full, automatic: full), 0)
    let innerRadius = min(max(_sectorRadius(inner, full: outerRadius, automatic: 0), 0), outerRadius)
    return (innerRadius, outerRadius)
}

package func _sectorRadius(_ dimension: MarkDimension, full: CGFloat, automatic: CGFloat) -> CGFloat {
    switch dimension {
    case .automatic: return automatic
    case .fixed(let points): return points
    case .ratio(let ratio): return full * ratio
    case .inset(let points): return full - points
    }
}

/// The ring segment between two radii and two angles (clockwise on screen), with each edge
/// moved in by `inset` points, so two neighbours with the same inset sit twice it apart (as in
/// Apple's charts, where an inset of 1.5 leaves a 3-point gap); a whole turn without an inset
/// is the ring itself.
package func _sectorPath(center: CGPoint, inner: CGFloat, outer: CGFloat, start: Double, end: Double, inset: CGFloat, cornerRadius: CGFloat = 0) -> Path {
    if cornerRadius > 0, let rounded = _roundedSectorPath(center: center, inner: inner, outer: outer, start: start, end: end, inset: inset, cornerRadius: cornerRadius) {
        return rounded
    }
    var path = Path()
    let sweep = end - start
    if inset <= 0, sweep >= 2 * .pi - 1e-9 {
        path.addEllipse(in: CGRect(x: center.x - outer, y: center.y - outer, width: 2 * outer, height: 2 * outer))
        if inner > 0 { path.addEllipse(in: CGRect(x: center.x - inner, y: center.y - inner, width: 2 * inner, height: 2 * inner)) }
        return path
    }
    let edge = _sectorInset(inset, outer: outer)
    let outerTrim = edge / Double(outer)
    guard sweep > 2 * outerTrim else { return path }
    path.addRelativeArc(center: center, radius: outer, startAngle: .radians(start + outerTrim), delta: .radians(sweep - 2 * outerTrim))
    let innerTrim = inner > 0 ? edge / Double(inner) : 0
    if inner > 0, sweep > 2 * innerTrim {
        path.addRelativeArc(center: center, radius: inner, startAngle: .radians(end - innerTrim), delta: .radians(-(sweep - 2 * innerTrim)))
    } else {
        // The edges meet before the centre: at the point the inset away from each edge.
        let mid = (start + end) / 2
        let distance = sweep < .pi ? edge / Swift.max(_sin(sweep / 2), 1e-9) : 0
        path.addLine(to: CGPoint(x: center.x + CGFloat(distance * _cos(mid)), y: center.y + CGFloat(distance * _sin(mid))))
    }
    path.closeSubpath()
    return path
}

/// The inset of a sector's edges: what was asked, up to a twentieth of the outer radius, so
/// the gap between two neighbours is never wider than a tenth of it (measured: an inset of 3,
/// 6 or 8 on a 48 pt pie all leave 4.8 pt, `charts/sector-corners`).
package func _sectorInset(_ inset: CGFloat, outer: CGFloat) -> Double {
    Double(min(max(inset, 0), outer / 20))
}

/// A sector with `cornerRadius(_:)`: each corner between an edge and an arc is a circle of
/// that radius touching both (measured, `charts/sectors`): the two outer corners, and the two
/// inner ones of a donut. A pie's tip at the centre stays a point. The radius is capped as
/// Swift Charts caps it, and gives way where the ring is thinner than two of it or the sector
/// too narrow for two corners. Nil when the
/// sector is a whole turn or has no room, which the plain path draws.
package func _roundedSectorPath(center: CGPoint, inner: CGFloat, outer: CGFloat, start: Double, end: Double, inset: CGFloat, cornerRadius: CGFloat) -> Path? {
    let sweep = end - start
    let edge = _sectorInset(inset, outer: outer)
    guard sweep < 2 * .pi - 1e-9 || edge > 0, sweep > 0, outer > 0 else { return nil }
    let ring = Double(outer - inner)
    /// How far round from an edge a corner's centre sits, for a centre `distance` from the
    /// chart's: the angle at which it is the radius (and the inset) away from the edge.
    func turn(_ radius: Double, at distance: Double) -> Double? {
        guard distance > 0, edge + radius < distance else { return nil }
        let sine = (edge + radius) / distance
        return _atan2(sine, (1 - sine * sine).squareRoot())
    }
    // Swift Charts caps the radius at a tenth of the outer radius (measured on pies of 30 to
    // 68 pt, `charts/sector-corners`).
    let limit = min(Double(cornerRadius), Double(outer) / 10)
    guard limit > 0.01 else { return nil }
    var outerCorner = min(limit, ring / 2)
    var outerTurn = turn(outerCorner, at: Double(outer) - outerCorner)
    var tries = 0
    while tries < 40, outerCorner > 0.01, (outerTurn.map { 2 * $0 > sweep } ?? true) {
        outerCorner *= 0.85
        outerTurn = turn(outerCorner, at: Double(outer) - outerCorner)
        tries += 1
    }
    guard let outerTurn, 2 * outerTurn <= sweep else { return nil }
    func point(_ distance: Double, _ angle: Double) -> CGPoint {
        CGPoint(x: center.x + CGFloat(distance * _cos(angle)), y: center.y + CGFloat(distance * _sin(angle)))
    }
    var path = Path()
    // Round the outer edge: the start corner, the arc, the end corner.
    let outerCentre = Double(outer) - outerCorner
    let outerStart = start + outerTurn, outerEnd = end - outerTurn
    path.addRelativeArc(center: point(outerCentre, outerStart), radius: CGFloat(outerCorner), startAngle: .radians(start - .pi / 2), delta: .radians(.pi / 2 + outerTurn))
    path.addRelativeArc(center: center, radius: outer, startAngle: .radians(outerStart), delta: .radians(outerEnd - outerStart))
    path.addRelativeArc(center: point(outerCentre, outerEnd), radius: CGFloat(outerCorner), startAngle: .radians(outerEnd), delta: .radians(.pi / 2 + outerTurn))
    if inner > 0 {
        var innerCorner = min(limit, ring / 2)
        var innerTurn = turn(innerCorner, at: Double(inner) + innerCorner)
        tries = 0
        while tries < 40, innerCorner > 0.01, (innerTurn.map { 2 * $0 > sweep } ?? true) {
            innerCorner *= 0.85
            innerTurn = turn(innerCorner, at: Double(inner) + innerCorner)
            tries += 1
        }
        if let innerTurn, 2 * innerTurn <= sweep {
            let innerCentre = Double(inner) + innerCorner
            let innerStart = start + innerTurn, innerEnd = end - innerTurn
            path.addRelativeArc(center: point(innerCentre, innerEnd), radius: CGFloat(innerCorner), startAngle: .radians(end + .pi / 2), delta: .radians(.pi / 2 - innerTurn))
            path.addRelativeArc(center: center, radius: inner, startAngle: .radians(innerEnd), delta: .radians(innerStart - innerEnd))
            path.addRelativeArc(center: point(innerCentre, innerStart), radius: CGFloat(innerCorner), startAngle: .radians(innerStart + .pi), delta: .radians(.pi / 2 - innerTurn))
        } else {
            // No room for inner corners: the edges meet as the plain sector's do.
            let innerTrim = edge / Double(inner)
            if sweep > 2 * innerTrim {
                path.addRelativeArc(center: center, radius: inner, startAngle: .radians(end - innerTrim), delta: .radians(-(sweep - 2 * innerTrim)))
            }
        }
    } else {
        let mid = (start + end) / 2
        let distance = sweep < .pi && edge > 0 ? edge / Swift.max(_sin(sweep / 2), 1e-9) : 0
        path.addLine(to: point(distance, mid))
    }
    path.closeSubpath()
    return path
}

