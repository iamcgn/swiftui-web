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
    /// The chart's selection modifiers, which `selectXValue(at:)` and the others set.
    package var selections: [_ChartSelection] = []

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

    /// A pie's angle for a running total of its sectors' values, clockwise from the top: half
    /// the total is half a turn.
    public func angle<A: Plottable>(forValue value: A) -> Angle? {
        guard let total = _sectorTotal, let v = _chartNumber(value) else { return nil }
        return Angle(radians: v / total * 2 * .pi)
    }

    /// The sum of a pie's sectors' values, or nil for a chart without sectors.
    var _sectorTotal: Double? {
        let total = model.records.filter { $0.kind == .sector }.reduce(0) { $0 + max($1.angle?.number ?? 0, 0) }
        return total > 0 ? total : nil
    }

    /// The running total at a point in the plot's coordinates: its angle about the plot's centre,
    /// clockwise from the top, as a share of the sectors' sum.
    func _angleValue(at point: CGPoint) -> Double? {
        guard let total = _sectorTotal else { return nil }
        return min(angle(at: point).radians / (2 * .pi), 1) * total
    }
    public func selectedValue<X: Plottable>(atX position: CGFloat, as type: X.Type = X.self) -> X? { value(atX: position) }
}

extension _ChartBody {
    /// Over the plot area, the press the selection modifiers read (or the app's own gesture
    /// from `chartGesture`): its start and current place in the plot's coordinates, the current
    /// one kept inside the plot. A press that starts outside the plot area selects nothing.
    @ViewBuilder
    func selectionLayer(_ proxy: ChartProxy, size: CGSize) -> some View {
        let area = proxy.geometry.plot
        let selections = configuration.selections
        if let gesture = configuration.gesture {
            // Placed by layout (padding to the plot's corner), so the press lands where it is
            // drawn and the gesture's locations are in the plot's coordinates.
            Color.clear.contentShape(Rectangle())
                .frame(width: max(area.width, 0), height: max(area.height, 0))
                .gesture(gesture(proxy))
                .padding(.leading, max(area.minX, 0))
                .padding(.top, max(area.minY, 0))
                .frame(width: size.width, height: size.height, alignment: .topLeading)
        } else if !selections.isEmpty {
            Color.clear.contentShape(Rectangle())
                .frame(width: size.width, height: size.height)
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        guard area.contains(drag.startLocation) else { return }
                        let start = CGPoint(x: drag.startLocation.x - area.minX, y: drag.startLocation.y - area.minY)
                        let now = CGPoint(x: min(max(drag.location.x, area.minX), area.maxX) - area.minX,
                                          y: min(max(drag.location.y, area.minY), area.maxY) - area.minY)
                        for selection in selections { selection.changed(proxy, start, now) }
                    }
                    .onEnded { _ in
                        for selection in selections { selection.ended() }
                    })
        } else if !configuration.scrollableAxes.isEmpty {
            Color.clear.contentShape(Rectangle())
                .frame(width: size.width, height: size.height)
                .gesture(DragGesture(minimumDistance: 4)
                    .onChanged { drag in scroll(by: drag.translation, area: area) }
                    .onEnded { drag in settle(drag, proxy: proxy, area: area) })
        }
    }

    /// Where a scroll comes to rest when its drag lifts: the chart's scroll target behavior is
    /// handed the throw's projected rest, as a rect in the whole domain's content coordinates, and
    /// the windows move to the target it settles on. Without a behavior the chart stays where
    /// the drag left it.
    private func settle(_ drag: DragGesture.Value, proxy: ChartProxy, area: CGRect) {
        defer { dragOrigin = nil }
        guard let behavior = configuration.scrollTargetBehavior, let origin = dragOrigin else { return }
        let axes = configuration.scrollableAxes
        let x = axes.contains(.horizontal) ? _ChartScrollAxis(proxy.model.x, points: area.width, fromEnd: false) : nil
        let y = axes.contains(.vertical) ? _ChartScrollAxis(proxy.model.y, points: area.height, fromEnd: proxy.model.y.kind == .quantitative) : nil
        guard x != nil || y != nil else { return }
        // The content follows the finger, so a throw to the left moves the x window later and a
        // throw down moves the y window higher (its offset from the top smaller).
        let restX = x.map { $0.clamped(Double(origin.x) - Double(drag.predictedEndTranslation.width) / $0.pointsPerValue) }
        let restY = y.map { $0.clamped(Double(origin.y) + ($0.fromEnd ? 1 : -1) * Double(drag.predictedEndTranslation.height) / $0.pointsPerValue) }
        let rest = CGRect(x: x.flatMap { axis in restX.map { axis.offset(ofStart: $0) } } ?? 0,
                          y: y.flatMap { axis in restY.map { axis.offset(ofStart: $0) } } ?? 0,
                          width: area.width, height: area.height)
        let began = CGPoint(x: x?.offset(ofStart: Double(origin.x)) ?? 0, y: y?.offset(ofStart: Double(origin.y)) ?? 0)
        var target = ScrollTarget(rect: rest)
        let scrollContext = ScrollTargetBehaviorContext(originalTarget: target, velocity: CGVector(dx: -drag.velocity.width, dy: -drag.velocity.height),
                                                        contentSize: CGSize(width: x?.contentLength ?? area.width, height: y?.contentLength ?? area.height),
                                                        containerSize: area.size, axes: axes, environment: environment, targets: [],
                                                        startOffset: began, contentInsets: EdgeInsets())
        behavior.updateTarget(&target, context: ChartScrollTargetBehaviorContext(chartProxy: proxy, scrollContext: scrollContext))
        if let x {
            let start = x.clamped(x.start(atOffset: target.rect.minX))
            if let binding = configuration.xScrollBinding { binding.write(start) } else { scrolledX = start }
        }
        if let y {
            let start = y.clamped(y.start(atOffset: target.rect.minY))
            if let binding = configuration.yScrollBinding { binding.write(start) } else { scrolledY = start }
        }
    }

    /// Moves the scrollable axes' windows by a drag's translation: the content follows the
    /// finger, so dragging left shows later x values and dragging down higher y values. The
    /// window's length is the visible domain given, else a third of the domain, and its start
    /// stays inside the domain.
    private func scroll(by translation: CGSize, area: CGRect) {
        let configuration = self.configuration
        let model = self.model
        func window(_ scale: _Scale, length: Double?, start: Double?, fromEnd: Bool) -> (start: Double, length: Double, low: Double, high: Double)? {
            // An axis of categories scrolls by categories, its start an index.
            if let shown = scale.categoryWindow { return (shown.start, shown.count, 0, Double(scale.categories.count)) }
            guard scale.kind != .nominal else { return nil }
            let low = scale.domain.lowerBound, high = scale.domain.upperBound
            let shown = min(length.flatMap { $0 > 0 ? $0 : nil } ?? (high - low) / 3, high - low)
            guard shown > 0 else { return nil }
            return (start ?? (fromEnd ? high - shown : low), shown, low, high)
        }
        let x = configuration.scrollableAxes.contains(.horizontal) ? window(model.x, length: configuration.xVisibleLength, start: configuration.xScrollStart, fromEnd: false) : nil
        // Numbers run up a vertical axis; dates and categories run down it, so dragging down
        // shows earlier ones.
        let yRunsUp = model.y.kind == .quantitative
        let y = configuration.scrollableAxes.contains(.vertical) ? window(model.y, length: configuration.yVisibleLength, start: configuration.yScrollStart, fromEnd: yRunsUp) : nil
        let origin = dragOrigin ?? CGPoint(x: x?.start ?? 0, y: y?.start ?? 0)
        if dragOrigin == nil { dragOrigin = origin }
        if let x, area.width > 0 {
            let start = min(max(Double(origin.x) - Double(translation.width) / Double(area.width) * x.length, x.low), x.high - x.length)
            if let binding = configuration.xScrollBinding, !model.x.isNominal { binding.write(start) } else {
                scrolledX = start
                if let binding = configuration.xScrollBinding { Self.writeCategory(nearest: start, of: model.x, to: binding) }
            }
        }
        if let y, area.height > 0 {
            let moved = Double(translation.height) / Double(area.height) * y.length
            let start = min(max(Double(origin.y) + (yRunsUp ? moved : -moved), y.low), y.high - y.length)
            if let binding = configuration.yScrollBinding, !model.y.isNominal { binding.write(start) } else {
                scrolledY = start
                if let binding = configuration.yScrollBinding { Self.writeCategory(nearest: start, of: model.y, to: binding) }
            }
        }
    }

    /// A scroll along an axis of categories sets the binding to the category its window starts
    /// nearest (the start is an index into the categories, fractional while the drag moves).
    private static func writeCategory(nearest start: Double, of scale: _Scale, to binding: _ChartScrollBinding) {
        let categories = scale.categories
        guard !categories.isEmpty, start.isFinite else { return }
        let category = categories[min(max(Int(start.rounded()), 0), categories.count - 1)]
        if binding.readCategory() != category { binding.writeCategory(category) }
    }
}

/// The chart's body: the plot canvas and the legend.
struct _ChartBody: View {
    let records: [_MarkRecord]
    @Environment(\._chartConfiguration) private var givenConfiguration
    /// The chart's configuration, an axis hidden when the marks are rules with no value along it and
    /// the app gave it no domain: rules across the plot at y values alone have no x axis, and the
    /// plot runs down to where its labels would end (`charts/plot-axes-more`).
    /// Where the chart was scrolled to by a drag, when no `chartScrollPosition` binding holds it,
    /// and the windows' starts when the drag began.
    @State private var scrolledX: Double?
    @State private var scrolledY: Double?
    @State private var dragOrigin: CGPoint?

    private var configuration: _ChartConfiguration {
        var configuration = givenConfiguration
        if let start = configuration.xScrollBinding?.read() ?? scrolledX { configuration.xScrollStart = start }
        if let start = configuration.yScrollBinding?.read() ?? scrolledY { configuration.yScrollStart = start }
        // A drag along an axis of categories starts its window where the drag left it, not at
        // the initial category any more.
        if scrolledX != nil { configuration.xScrollCategory = nil }
        if scrolledY != nil { configuration.yScrollCategory = nil }
        // On an axis of categories a binding holds a category: the window starts there, unless
        // a drag's finer start is the one that wrote it (`_ChartModel.categoryWindow`).
        if let category = configuration.xScrollBinding?.readCategory() { configuration.xScrollCategory = category }
        if let category = configuration.yScrollBinding?.readCategory() { configuration.yScrollCategory = category }
        let marks = records.filter { $0.kind != .sector }
        // Only rules are measured; the other marks keep both axes.
        guard !marks.isEmpty, marks.allSatisfy({ $0.kind == .rule }) else { return configuration }
        if configuration.xDomain == nil, !marks.contains(where: { $0.x != nil || $0.xStart != nil || $0.xEnd != nil }) { configuration.xAxis.visibility = .hidden }
        if configuration.yDomain == nil, !marks.contains(where: { $0.y != nil || $0.yStart != nil || $0.yEnd != nil }) { configuration.yAxis.visibility = .hidden }
        return configuration
    }
    @Environment(\.platformProfile) private var platform

    /// The labels' font: 11 pt on a Mac and on an iPhone alike (`ios/charts/bar`).
    private var labelFont: Font { Font.system(size: 11) }
    private var labelRoom: CGFloat { _axisLabelLineHeight(platform) }
    /// An axis title's font: the subheadline style on a Mac and the second caption style on
    /// an iPhone, 11 pt both. The strip a title takes is its text's own line (16 pt and
    /// 16.5 pt for these; 25.5 pt for a `title2` text on a Mac, `charts/title-fonts`, and
    /// 32.5 pt on an iPhone, `ios/charts/titles`), counted in whole points.
    private var titleFont: Font { platform.name == "iOS" ? .caption2 : .subheadline }
    @Environment(\.calendar) private var environmentCalendar
    @Environment(\.locale) private var locale
    @Environment(\.self) private var environment
    /// The environment's calendar, carrying the environment's locale for the labels.
    private var calendar: Calendar {
        var calendar = environmentCalendar
        calendar.locale = locale
        return calendar
    }
    private var model: _ChartModel {
        _ChartModel(records: records, configuration: configuration, calendar: calendar)
    }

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
            var painter = _ChartPainter(model: model, configuration: configuration, labelFont: labelFont, labelRoom: labelRoom, gridDash: platform.name == "iOS" ? 2 : 3, phone: platform.name == "iOS", context: context, size: size)
            painter.paint()
        } symbols: {
            ForEach(annotations) { entry in entry.view.tag(entry.id) }
        }._unclipped()
        let ownsItsSize = (configuration.plotStyle != nil || configuration.xAxisStyle != nil || configuration.yAxisStyle != nil) && !model.isPie
        let styled = ownsItsSize ? styledPlot(model, annotations: annotations, style: configuration.plotStyle ?? { AnyView($0) })
            : configuration.plotStyle.map { $0(ChartPlotContent(content: AnyView(canvas))) } ?? AnyView(canvas)
        let plot = model.records.contains(where: { $0.accessibility.isElement }) ? AnyView(styled.accessibilityChildren { markElements(model) }) : styled
        let needsProxy = configuration.overlay != nil || configuration.background != nil || !configuration.selections.isEmpty || configuration.gesture != nil
            || (!configuration.scrollableAxes.isEmpty && !model.isPie)
        // The legend's places (measured, `charts/line`, `charts/legend-scales`,
        // `charts/legend-sides`): above or below the plot's block, 5.68 pt from it (4 for a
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
        VStack(alignment: legend.alignment?.horizontal ?? .leading, spacing: legend.spacing ?? (legend.content == nil ? (platform.name == "iOS" ? 5.9375 : 5.68) : 4)) {
            if above { legendView(model, column: false) }
            // Beside a legend above or below that leaves no room the axes keep theirs and the plot
            // a point, and what does not fit runs past the chart's bottom (measured,
            // `charts/legend-crowded`).
            HStack(alignment: legend.alignment?.vertical ?? .top, spacing: legend.spacing ?? 8) {
                if legendVisible && legend.position == .leading { legendView(model, column: true) }
                if needsProxy {
                    GeometryReader { geometry in
                        let proxy = proxy(model, size: geometry.size, origin: geometry.frame(in: .global).origin)
                        ZStack {
                            if let background = configuration.background { background(proxy) }
                            plot
                            if let overlay = configuration.overlay { overlay(proxy) }
                            selectionLayer(proxy, size: geometry.size)
                        }
                    }
                } else if legendVisible, let over {
                    plot.overlay {
                        GeometryReader { geometry in
                            let area = proxy(model, size: geometry.size, origin: .zero).geometry.plot
                            // The spacing given is the room kept inside the plot's edges
                            // (measured, `charts/legend-alignments`: 20 from the top at 20).
                            // On an iPhone the legend's room ends a point before the plot's
                            // trailing edge: a trailing legend is 9 pt from it and a centred
                            // one half a point to the leading side (measured on iOS 27.2,
                            // `ios/charts/legend-corners`).
                            legendView(model, column: false)
                                .padding(legend.spacing ?? 8)
                                .frame(width: max(area.width - (platform.name == "iOS" ? 1 : 0), 0), height: area.height, alignment: legend.alignment ?? over)
                                .offset(x: area.minX, y: area.minY)
                        }
                    }
                } else {
                    plot
                }
                if legendVisible && legend.position == .trailing { legendView(model, column: true) }
            }
            .frame(minHeight: (above || below) && !ownsItsSize ? leastHeight(model) : nil)
            if below { legendView(model, column: false) }
        }
        // A chart takes what it is offered, 100 pt a side when offered nothing and 1 pt at
        // least, whatever it holds: axes, a legend, sectors (measured on macOS 27.0.1,
        // `charts/chart-sizes`).
        .frame(minWidth: ownsItsSize ? nil : 1, idealWidth: ownsItsSize ? nil : 100, maxWidth: ownsItsSize ? nil : .infinity,
               minHeight: ownsItsSize ? nil : 1, idealHeight: ownsItsSize ? nil : 100, maxHeight: ownsItsSize ? nil : .infinity, alignment: .top)
    }

    /// The chart with a plot style (`chartPlotStyle`): the style is around the plot area
    /// alone, which holds the marks; the axes are under it, so a fill behind the plot covers
    /// the grid lines and a clip cuts the marks only. A size the style gives the plot is the
    /// chart's less its axes (measured, `charts/plot-styles`: a 50 pt plot makes a 70 pt
    /// chart, an 80 pt one a 91 pt chart).
    private func styledPlot(_ model: _ChartModel, annotations: [_SymbolEntry], style: (ChartPlotContent) -> AnyView) -> AnyView {
        let configuration = configuration, labelFont = labelFont, environment = environment
        let placed = _ChartPlotPlace()
        let axes = Canvas { context, size in
            var painter = _ChartPainter(model: model, configuration: configuration, labelFont: labelFont, labelRoom: labelRoom, gridDash: platform.name == "iOS" ? 2 : 3, phone: platform.name == "iOS", context: context, size: size)
            painter.layer = .axes
            painter.paint()
        } symbols: {
            ForEach(annotations) { entry in entry.view.tag(entry.id) }
        }._unclipped()
        let marks = Canvas { context, size in
            var moved = context
            moved.translateBy(x: -placed.plot.minX, y: -placed.plot.minY)
            var painter = _ChartPainter(model: model, configuration: configuration, labelFont: labelFont, labelRoom: labelRoom, gridDash: platform.name == "iOS" ? 2 : 3, phone: platform.name == "iOS", context: moved, size: placed.chart)
            painter.layer = .marks
            painter.paint()
        } symbols: {
            ForEach(annotations) { entry in entry.view.tag(entry.id) }
        }._unclipped()
        let titles = annotations.filter { $0.id == "axis.x" || $0.id == "axis.y" }
        let under = [configuration.xAxisStyle, configuration.yAxisStyle].compactMap { $0 }
        let layout = _ChartPlotLayout(placed: placed, underlays: under.count, hasXTitle: titles.contains { $0.id == "axis.x" }, hasYTitle: titles.contains { $0.id == "axis.y" }) { size, titleSizes in
            let recorder = _GraphicsRecorder(environment: environment, textEngine: Runtime.hostTextEngine ?? ZeroTextEngine(), scale: 1)
            var painter = _ChartPainter(model: model, configuration: configuration, labelFont: labelFont, labelRoom: labelRoom, gridDash: platform.name == "iOS" ? 2 : 3, phone: platform.name == "iOS", context: GraphicsContext(recorder: recorder), size: size)
            painter.layer = .none
            painter.titleSizes = titleSizes
            painter.paint()
            return painter.plot
        }
        return AnyView(layout {
            // The axes' own styles, the x axis's under the y axis's, both under the axes.
            ForEach(Array(under.enumerated()), id: \.offset) { entry in entry.element(ChartAxisContent()) }
            axes
            style(ChartPlotContent(content: AnyView(marks)))
            // The titles, to be measured only.
            ForEach(titles) { entry in entry.view.hidden() }
        })
    }

    /// The legend to show: the app's own, or the chart's in rows or (at a side) in a column.
    private func legendView(_ model: _ChartModel, column: Bool) -> AnyView {
        if let content = configuration.legend.content { return content }
        return AnyView(self.legend(model, column: column))
    }

    /// The height of the axes' room above and below the plot, and a point of plot.
    private func leastHeight(_ model: _ChartModel) -> CGFloat {
        let tall: CGFloat = 1000
        return tall - proxy(model, size: CGSize(width: 300, height: tall), origin: .zero).geometry.plot.height + 1
    }

    /// The proxy for a plot size: the geometry with estimated label widths and the scales
    /// finished for it.
    private func proxy(_ model: _ChartModel, size: CGSize, origin: CGPoint) -> ChartProxy {
        var finished = model
        var geometry = _ChartPainter.geometry(finishing: &finished, configuration: configuration, size: size, labelHeight: _axisLabelLineHeight(platform), labelWidth: { estimatedWidth($0) })
        if platform.name == "iOS" { geometry.insideBlock = 20.5 }
        var proxy = ChartProxy(model: finished, geometry: geometry, origin: origin)
        proxy.selections = configuration.selections
        return proxy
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
        if let title = configuration.xAxisLabel { entries.append(_SymbolEntry(id: "axis.x", view: AnyView(title.font(titleFont).foregroundStyle(Color.secondary)))) }
        if let title = configuration.yAxisLabel { entries.append(_SymbolEntry(id: "axis.y", view: AnyView(title.font(titleFont).foregroundStyle(Color.secondary)))) }
        return entries
    }

    /// A label's width without the engine: an average glyph of 0.56 em.
    private func estimatedWidth(_ text: String) -> CGFloat {
        CGFloat(text.count) * 11 * 0.56
    }

    /// The legend (`charts/legend-scales`): an entry per colour series, or per line style or
    /// symbol value where no colour tells the marks apart, in rows 16 pt high that wrap 8 pt
    /// apart; a value drawn in a line style of its own shows a 16 pt stroke of it, any other
    /// its symbol. Sizes follow as circles of each round value's area.
    ///
    /// One legend holds every scale (measured, `charts/legend-wraps`): the colour entries, then
    /// the symbols' and the line styles' where they name other values than the colours do, in
    /// the plain colour, then the sizes, all in one run of rows.
    @ViewBuilder
    private func legend(_ model: _ChartModel, column: Bool) -> some View {
        let plain = AnyShapeStyle(_ChartModel.defaultColor(in: environment))
        let named = Set(model.series.map(\.name))
        let symbols = model.symbolNames.filter { !named.contains($0) }
        let styles = model.styleNames.filter { !named.contains($0) && !symbols.contains($0) }
        let entries: [(name: String, style: AnyShapeStyle)] = model.series + symbols.map { ($0, plain) } + styles.map { ($0, plain) }
        if !entries.isEmpty || !model.sizeLegend.isEmpty {
            _LegendFlow(rowHeight: platform.name == "iOS" ? 16.5 : 16, column: column) {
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
                ForEach(Array(model.sizeLegend.enumerated()), id: \.offset) { entry in
                    let diameter = 2 * (entry.element.area / .pi).squareRoot()
                    HStack(spacing: 5) {
                        Circle().fill(plain).frame(width: diameter, height: diameter)
                        // Its own width: what the circle leaves of the entry's can round to less.
                        Text(entry.element.label).font(labelFont).foregroundStyle(.secondary).fixedSize()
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

/// Where a chart with a plot style put its plot, for the marks' canvas to read.
final class _ChartPlotPlace: @unchecked Sendable {
    var chart = CGSize(width: 100, height: 100)
    var plot = CGRect(x: 0, y: 0, width: 100, height: 100)
}

/// A chart whose plot area has a style: the axes' canvas over the whole chart, the styled
/// plot where the plot is, and the axis titles (measured, not placed). The chart takes what it
/// is offered (100 pt offered nothing, 1 pt at least) unless the plot has a size of its own:
/// then it is that and the axes' room around it.
struct _ChartPlotLayout: Layout {
    let placed: _ChartPlotPlace
    /// How many views come first that lie under the axes, each over the plot area.
    var underlays = 0
    let hasXTitle: Bool, hasYTitle: Bool
    /// The plot's frame in a chart of a size, given the titles' sizes.
    let plot: @MainActor (CGSize, [Axis: CGSize]) -> CGRect

    private func titleSizes(_ subviews: Subviews) -> [Axis: CGSize] {
        var sizes: [Axis: CGSize] = [:]
        var index = underlays + 2
        if hasXTitle, index < subviews.count { sizes[.horizontal] = subviews[index].sizeThatFits(.unspecified); index += 1 }
        if hasYTitle, index < subviews.count { sizes[.vertical] = subviews[index].sizeThatFits(.unspecified) }
        return sizes
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count >= underlays + 2 else { return .zero }
        let offered = CGSize(width: max(proposal.width ?? 100, 1), height: max(proposal.height ?? 100, 1))
        let finite = CGSize(width: offered.width.isFinite ? offered.width : 100, height: offered.height.isFinite ? offered.height : 100)
        let area = _runOnMainActor((plot, finite, titleSizes(subviews))) { $0.0($0.1, $0.2) }
        let across = finite.width - area.width, down = finite.height - area.height
        let own = subviews[underlays + 1].sizeThatFits(ProposedViewSize(width: offered.width.isFinite ? area.width : .infinity, height: offered.height.isFinite ? area.height : .infinity))
        return CGSize(width: own.width.isFinite ? max(own.width + across, 1) : .infinity, height: own.height.isFinite ? max(own.height + down, 1) : .infinity)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count >= underlays + 2 else { return }
        let area = _runOnMainActor((plot, bounds.size, titleSizes(subviews))) { $0.0($0.1, $0.2) }
        placed.chart = bounds.size
        placed.plot = area
        let corner = CGPoint(x: bounds.minX + area.minX, y: bounds.minY + area.minY)
        for subview in subviews.prefix(underlays) { subview.place(at: corner, proposal: ProposedViewSize(area.size)) }
        subviews[underlays].place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
        subviews[underlays + 1].place(at: corner, proposal: ProposedViewSize(area.size))
        for subview in subviews.dropFirst(underlays + 2) { subview.place(at: bounds.origin, proposal: .unspecified) }
    }
}

/// A legend's entries: left to right 8 pt apart in rows at least 16 pt high (16.5 on an iPhone), a new row 8 pt
/// below where the next entry does not fit (measured, `charts/legend-scales`).
package struct _LegendFlow: Layout {
    static let spacing: CGFloat = 8
    /// A row's least height: the text's line and 3 pt, 16 pt on a Mac and 16.5 on an iPhone,
    /// where rows down a side are 24.5 pt apart (measured, `ios/charts/legends`).
    var rowHeight: CGFloat = 16
    /// At a chart's side the entries run down, each in a row of its own, and go on in a new
    /// column 8 pt after the widest entry where the next does not fit in the height (measured,
    /// `charts/legend-wraps`: nine entries beside a 90 pt chart are columns of four, four and
    /// one).
    var column = false

    package init(rowHeight: CGFloat = 16, column: Bool = false) { self.rowHeight = rowHeight; self.column = column }

    /// The entries break into rows by their own widths; then each column is as wide as its
    /// widest entry, which can carry a row past the chart's edge (measured,
    /// `charts/legend-mixes`: "A" over "attic" is as wide as "attic", and a row of six ends
    /// 10 pt past the chart).
    private func rows(_ subviews: Subviews, width: CGFloat?) -> (rows: [(items: [(index: Int, size: CGSize)], height: CGFloat)], widths: [CGFloat]) {
        var rows: [(items: [(index: Int, size: CGSize)], height: CGFloat)] = []
        var x: CGFloat = 0
        for (index, subview) in subviews.enumerated() {
            let size = subview.sizeThatFits(.unspecified)
            if rows.isEmpty || (width.map { x + size.width > $0 + 0.01 } ?? false) && !rows[rows.count - 1].items.isEmpty {
                rows.append(([], rowHeight))
                x = 0
            }
            rows[rows.count - 1].items.append((index, size))
            rows[rows.count - 1].height = max(rows[rows.count - 1].height, size.height)
            x += size.width + Self.spacing
        }
        let count = rows.map(\.items.count).max() ?? 0
        let widths = (0..<count).map { column in rows.compactMap { $0.items.count > column ? $0.items[column].size.width : nil }.max() ?? 0 }
        return (rows, widths)
    }

    private func columns(_ subviews: Subviews, height: CGFloat?) -> [(items: [(index: Int, size: CGSize)], width: CGFloat, height: CGFloat)] {
        var columns: [(items: [(index: Int, size: CGSize)], width: CGFloat, height: CGFloat)] = []
        for (index, subview) in subviews.enumerated() {
            let size = subview.sizeThatFits(.unspecified)
            let row = max(rowHeight, size.height)
            if columns.isEmpty || (height.map { columns[columns.count - 1].height + Self.spacing + row > $0 + 0.01 } ?? false) {
                columns.append(([], 0, 0))
            }
            let last = columns.count - 1
            columns[last].height += (columns[last].items.isEmpty ? 0 : Self.spacing) + row
            columns[last].width = max(columns[last].width, size.width)
            columns[last].items.append((index, size))
        }
        return columns
    }

    package func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        if column {
            let columns = columns(subviews, height: proposal.height.flatMap { $0.isFinite ? $0 : nil })
            return CGSize(width: columns.reduce(0) { $0 + $1.width } + Self.spacing * CGFloat(max(columns.count - 1, 0)), height: columns.map(\.height).max() ?? 0)
        }
        let (rows, widths) = rows(subviews, width: proposal.width)
        let width = rows.count == 1 ? rows[0].items.reduce(0) { $0 + $1.size.width } + Self.spacing * CGFloat(max(rows[0].items.count - 1, 0))
            : widths.reduce(0, +) + Self.spacing * CGFloat(max(widths.count - 1, 0))
        let height = (rows.reduce(0) { $0 + $1.height } + Self.spacing * CGFloat(max(rows.count - 1, 0)))
        // A row that its columns carry past the chart's edge does not widen the chart.
        return CGSize(width: proposal.width.map { min(width, max($0, 0)) } ?? width, height: height)
    }

    package func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        if column {
            var x = bounds.minX
            for column in columns(subviews, height: bounds.height) {
                var y = bounds.minY
                for item in column.items {
                    let row = max(rowHeight, item.size.height)
                    subviews[item.index].place(at: CGPoint(x: x, y: y + (row - item.size.height) / 2), proposal: ProposedViewSize(item.size))
                    y += row + Self.spacing
                }
                x += column.width + Self.spacing
            }
            return
        }
        let (rows, widths) = rows(subviews, width: bounds.width)
        var y = bounds.minY
        for row in rows {
            var x = bounds.minX
            for (column, item) in row.items.enumerated() {
                subviews[item.index].place(at: CGPoint(x: x, y: y + (row.height - item.size.height) / 2), proposal: ProposedViewSize(item.size))
                x += (rows.count == 1 ? item.size.width : widths[column]) + Self.spacing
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

/// Swift Charts' own outlines of the symbols in a unit box (`BasicChartSymbolShape.path(in:)`
/// asked for a 1 pt square, macOS 27.0.1, 2026-12-29; they scale with the box and sit in the
/// centred square of a longer rectangle). Each element: 0 close, 1 move, 2 line, 3 curve (end,
/// then the two control points).
let _symbolUnitOutlines: [_SymbolShape: [(Int, [CGFloat])]] = [
    .square: [(1, [0.166987, 0.957323]), (3, [0.042677, 0.833013, 0.098395, 0.957323, 0.042677, 0.901605]), (2, [0.042677, 0.166987]), (3, [0.166987, 0.042677, 0.042677, 0.098395, 0.098395, 0.042677]), (2, [0.833013, 0.042677]), (3, [0.957323, 0.166987, 0.901605, 0.042677, 0.957323, 0.098395]), (2, [0.957323, 0.833013]), (3, [0.833013, 0.957323, 0.957323, 0.901605, 0.901605, 0.957323]), (0, [])],
    .triangle: [(1, [0.078678, 0.98909]), (3, [-0.028977, 0.802625, -0.016722, 0.98909, -0.076677, 0.885244]), (2, [0.392344, 0.072874]), (3, [0.607656, 0.072874, 0.440044, -0.009745, 0.559956, -0.009745]), (2, [1.028977, 0.802625]), (3, [0.921322, 0.98909, 1.076677, 0.885244, 1.016722, 0.98909]), (0, [])],
    .diamond: [(1, [-0.013425, 0.5879]), (3, [-0.013425, 0.4121, -0.061927, 0.539399, -0.061927, 0.460601]), (2, [0.4121, -0.013425]), (3, [0.5879, -0.013425, 0.460601, -0.061927, 0.539399, -0.061927]), (2, [1.013425, 0.4121]), (3, [1.013425, 0.5879, 1.061927, 0.460601, 1.061927, 0.539399]), (2, [0.5879, 1.013425]), (3, [0.4121, 1.013425, 0.539399, 1.061927, 0.460601, 1.061927]), (0, [])],
    .pentagon: [(1, [0.241519, 1.022066]), (3, [0.123294, 0.93617, 0.187685, 1.022066, 0.139929, 0.98737]), (2, [-0.036456, 0.444511]), (3, [0.008702, 0.305528, -0.053092, 0.393311, -0.034851, 0.337171]), (2, [0.426932, 0.001666]), (3, [0.573068, 0.001666, 0.470486, -0.029977, 0.529514, -0.029977]), (2, [0.991298, 0.305528]), (3, [1.036456, 0.444511, 1.034851, 0.337171, 1.053092, 0.393311]), (2, [0.876706, 0.93617]), (3, [0.758481, 1.022066, 0.860071, 0.98737, 0.812315, 1.022066]), (0, [])],
    .plus: [(1, [0.687155, 0.687155]), (2, [0.687155, 0.944703]), (3, [0.562845, 1.069013, 0.687155, 1.013295, 0.631437, 1.069013]), (2, [0.437155, 1.069013]), (3, [0.312845, 0.944703, 0.368563, 1.069013, 0.312845, 1.013295]), (2, [0.312845, 0.687155]), (2, [0.055297, 0.687155]), (3, [-0.069013, 0.562845, -0.013295, 0.687155, -0.069013, 0.631437]), (2, [-0.069013, 0.437155]), (3, [0.055297, 0.312845, -0.069013, 0.368563, -0.013295, 0.312845]), (2, [0.312845, 0.312845]), (2, [0.312845, 0.055297]), (3, [0.437155, -0.069013, 0.312845, -0.013295, 0.368563, -0.069013]), (2, [0.562845, -0.069013]), (3, [0.687155, 0.055297, 0.631437, -0.069013, 0.687155, -0.013295]), (2, [0.687155, 0.312845]), (2, [0.944703, 0.312845]), (3, [1.069013, 0.437155, 1.013295, 0.312845, 1.069013, 0.368563]), (2, [1.069013, 0.562845]), (3, [0.944703, 0.687155, 1.069013, 0.631437, 1.013295, 0.687155]), (0, [])],
    .cross: [(1, [0.5, 0.764677]), (2, [0.307997, 0.95668]), (3, [0.132196, 0.95668, 0.259496, 1.005181, 0.180698, 1.005181]), (2, [0.04332, 0.867804]), (3, [0.04332, 0.692003, -0.005181, 0.819302, -0.005181, 0.740504]), (2, [0.235323, 0.5]), (2, [0.04332, 0.307997]), (3, [0.04332, 0.132196, -0.005181, 0.259496, -0.005181, 0.180698]), (2, [0.132196, 0.04332]), (3, [0.307997, 0.04332, 0.180698, -0.005181, 0.259496, -0.005181]), (2, [0.5, 0.235323]), (2, [0.692003, 0.04332]), (3, [0.867804, 0.04332, 0.740504, -0.005181, 0.819302, -0.005181]), (2, [0.95668, 0.132196]), (3, [0.95668, 0.307997, 1.005181, 0.180698, 1.005181, 0.259496]), (2, [0.764677, 0.5]), (2, [0.95668, 0.692003]), (3, [0.95668, 0.867804, 1.005181, 0.740504, 1.005181, 0.819302]), (2, [0.867804, 0.95668]), (3, [0.692003, 0.95668, 0.819302, 1.005181, 0.740504, 1.005181]), (0, [])],
    .asterisk: [(1, [0.64848, 0.757175]), (2, [0.64848, 0.991838]), (3, [0.55732, 1.082998, 0.64848, 1.042138, 0.60762, 1.082998]), (2, [0.44268, 1.082998]), (3, [0.35152, 0.991838, 0.39238, 1.082998, 0.35152, 1.042138]), (2, [0.35152, 0.757175]), (2, [0.148296, 0.874506]), (3, [0.023769, 0.841139, 0.104735, 0.899656, 0.048919, 0.884701]), (2, [-0.033551, 0.741858]), (3, [-0.000184, 0.617331, -0.058701, 0.698297, -0.043745, 0.642482]), (2, [0.20304, 0.5]), (2, [-0.000184, 0.382669]), (3, [-0.033551, 0.258142, -0.043745, 0.357518, -0.058701, 0.301703]), (2, [0.023769, 0.158861]), (3, [0.148296, 0.125494, 0.048919, 0.115299, 0.104735, 0.100344]), (2, [0.35152, 0.242825]), (2, [0.35152, 0.008162]), (3, [0.44268, -0.082998, 0.35152, -0.042138, 0.39238, -0.082998]), (2, [0.55732, -0.082998]), (3, [0.64848, 0.008162, 0.60762, -0.082998, 0.64848, -0.042138]), (2, [0.64848, 0.242825]), (2, [0.851704, 0.125494]), (3, [0.976231, 0.158861, 0.895265, 0.100344, 0.951081, 0.115299]), (2, [1.033551, 0.258142]), (3, [1.000184, 0.382669, 1.058701, 0.301703, 1.043745, 0.357518]), (2, [0.79696, 0.5]), (2, [1.000184, 0.617331]), (3, [1.033551, 0.741858, 1.043745, 0.642482, 1.058701, 0.698297]), (2, [0.976231, 0.841139]), (3, [0.851704, 0.874506, 0.951081, 0.884701, 0.895265, 0.899656]), (0, [])],
]

/// The symbols' outlines as Swift Charts draws them: its own paths, scaled to the centred
/// square of `rect` (the square a little inside the box with soft corners, the triangle,
/// diamond and pentagon a little outside it with soft corners, and the cross, plus and
/// asterisk of thick bars with soft ends).
func _symbolPath(_ symbol: _SymbolShape, in rect: CGRect) -> Path {
    var path = Path()
    let side = min(rect.width, rect.height)
    guard let outline = _symbolUnitOutlines[symbol] else {
        path.addEllipse(in: CGRect(x: rect.midX - side / 2, y: rect.midY - side / 2, width: side, height: side))
        return path
    }
    let origin = CGPoint(x: rect.midX - side / 2, y: rect.midY - side / 2)
    func point(_ v: [CGFloat], _ i: Int) -> CGPoint { CGPoint(x: origin.x + v[i] * side, y: origin.y + v[i + 1] * side) }
    for (kind, v) in outline {
        switch kind {
        case 1: path.move(to: point(v, 0))
        case 2: path.addLine(to: point(v, 0))
        case 3: path.addCurve(to: point(v, 0), control1: point(v, 2), control2: point(v, 4))
        default: path.closeSubpath()
        }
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
package struct _ChartPainter {
    var model: _ChartModel
    let configuration: _ChartConfiguration
    let labelFont: Font
    /// The least room a line of labels takes (`_axisLabelLineHeight`).
    var labelRoom: CGFloat = 14
    /// The grid's and the ticks' dashes: 3 pt on and 3 off on a Mac, 2 and 2 on an iPhone
    /// (`ios/charts/bar`).
    var gridDash: CGFloat = 3
    /// An iPhone's chart: a band's label inside the plot is centred on the band's first line
    /// and takes 20.5 pt of the band (measured, `ios/charts/sideways-bands`).
    var phone = false
    /// How far the x labels are set down for a line shorter than 14 pt, found by `paint()`.
    var labelDrop: CGFloat = 0
    /// The least leading edge of the level texts drawn: labels and titles.
    private var leadingText: CGFloat?
    /// The top of the topmost y label painted.
    private var topText: CGFloat?
    var context: GraphicsContext
    let size: CGSize
    /// What `paint()` draws: everything, the axes alone (grid, ticks, labels, titles), the
    /// marks alone, or nothing (the geometry is found and kept in `plot`).
    enum Layer { case all, axes, marks, none }
    var layer: Layer = .all
    /// The axis titles' sizes where the context has no symbols to ask.
    var titleSizes: [Axis: CGSize]?
    /// The plot's frame in the chart, found by `paint()`.
    private(set) var plot: CGRect = .zero

    /// A grid line's and a tick's own colour and width: the tertiary label (black at 26 % on a
    /// Mac, (60, 60, 67) at 30 % on an iPhone, white at 25 % and (235, 235, 245) at 30 % in the dark), half a point wide, as a tick's. On a
    /// whole point it covers two pixels at 13 % each, which reads as a 1 pt line at 13 %; a third
    /// of a point off it covers one pixel at 22 % and the next at 4 % (`charts/sideways-bands`).
    var gridColor: Color { HierarchicalShapeStyle.tertiary.color(foreground: nil, isIOS: phone) }

    func label(_ text: String) -> Text { Text(text).font(labelFont).foregroundStyle(Color.secondary) }

    /// What an axis's marks ask of their labels: the preset, a turn and spacings of the
    /// label's own (measured, `charts/label-options`).
    /// Whether a y axis of names has its labels in a column of their own, as extended or aligned
    /// marks' are (measured on macOS 27.0.1 and iOS 27.2, `charts/trailing-names`).
    static func hasNameColumn(_ axis: _AxisConfiguration) -> Bool {
        axis.marks?.first.map { $0.preset == .extended || $0.preset == .aligned } ?? false
    }

    package struct LabelOptions {
        package var preset: AxisMarkPreset
        package var turn: Int
        package var across: CGFloat?
        package var down: CGFloat?
        /// `AxisValueLabel(anchor: .topLeading)`: a y label hangs below its mark.
        package var below = false
        /// `AxisValueLabel(anchor: .bottomTrailing)`: the label is in the plot, over its mark's
        /// line and before the mark or the plot's end.
        package var inside = false
        /// `AxisValueLabel(centered: true)`: an x label is centred in the span to the next mark.
        package var centered = false
        package init(preset: AxisMarkPreset = .automatic, turn: Int = 0, across: CGFloat? = nil, down: CGFloat? = nil) {
            self.preset = preset; self.turn = turn; self.across = across; self.down = down
        }
    }
    package static func labelOptions(_ axis: _AxisConfiguration) -> LabelOptions {
        guard let marks = axis.marks?.first else { return LabelOptions() }
        let parts = marks.partsForValue?(AxisValue(index: 0, count: 1, value: .number(0))) ?? marks.parts
        let label = parts.first { $0.kind == .label }
        var options = LabelOptions(preset: marks.preset, turn: label?.turn ?? 0, across: label?.horizontalSpacing, down: label?.verticalSpacing)
        // The label's anchor is the point of it at its mark: by its bottom trailing corner a
        // label is inside the plot, as an inset mark's is; by its top leading corner a y
        // label hangs below its mark, where an x label is anyway. The centre changes nothing
        // (measured, `charts/label-anchors`; the other anchors are not measured and do nothing).
        // (The room the labels had outside the plot stays.)
        if label?.anchor == .bottomTrailing, options.preset == .automatic { options.inside = true }
        options.below = label?.anchor == .topLeading
        options.centered = label?.centered ?? false
        return options
    }
    /// The height of the x labels' block below the plot: a label's box, or the longest
    /// turned label, and the spacing (4 pt unless given). Nothing for inset marks.
    package static func xLabelBlock(_ options: LabelOptions, labelHeight: CGFloat, longest: CGFloat) -> CGFloat {
        if options.preset == .inset { return 0 }
        return (options.turn != 0 ? longest.rounded(.up) : labelHeight + 2) + (options.down ?? _ChartGeometry.labelGap)
    }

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
        model.sampleFunctionsOverAxis(configuration, width: size.width - 24)
        let xVisible = configuration.xAxis.visibility != .hidden
        let yVisible = configuration.yAxis.visibility != .hidden
        let yPosition = configuration.yAxis.marks?.first?.position ?? .automatic
        let yLeading = yPosition == .leading
        // A nominal y axis writes its labels at the bands' tops and the bars keep below them
        // (`charts/scales`, `charts/stacking-signs`). At the trailing side they stand past the
        // plot, which gives them no room; only extended and aligned marks have a column
        // (`charts/trailing-names`).
        let yInside = model.y.isNominal && !Self.hasNameColumn(configuration.yAxis)
        // Names are at the leading side unless sent to the other.
        let besideLeading = model.y.isNominal ? yPosition != .trailing : yLeading
        var plot = CGRect(origin: .zero, size: size)
        // The axis titles take strips off the chart's edges, the x axis's first.
        // A title's strip is its own line, a text's too (`charts/title-fonts`).
        let paddedTitles = false
        var titles: [_AxisTitleSlot] = []
        if configuration.xAxisLabel != nil {
            titles.append(_AxisTitleSlot(axis: .horizontal, configuration: configuration.xAxis, size: titleSize(.horizontal) ?? CGSize(width: 30, height: labelHeight + (paddedTitles ? 0 : 2)), yAxisLeading: yLeading, padded: paddedTitles && configuration.xAxisLabelIsText, taking: &plot))
        }
        if configuration.yAxisLabel != nil {
            let slot = _AxisTitleSlot(axis: .vertical, configuration: configuration.yAxis, size: titleSize(.vertical) ?? CGSize(width: 30, height: labelHeight + (paddedTitles ? 0 : 2)), yAxisLeading: yLeading, padded: paddedTitles && configuration.yAxisLabelIsText, sharing: titles.first, taking: &plot)
            if !titles.isEmpty { titles[0].settle(with: slot) }
            titles.append(slot)
        }
        // A corner title's column on the y labels' side holds the labels too: the plot keeps
        // the wider of the two away (`charts/title-sides`).
        var cornerColumn: CGFloat = 0
        for title in titles where title.corner == (yLeading ? .leading : .trailing) { cornerColumn = max(cornerColumn, title.column) }
        // The x labels take a block below the plot.
        let xHasLabels = xVisible && (configuration.xAxis.marks?.first.map { $0.parts.contains { $0.kind == .label } || $0.partsForValue != nil } ?? true)
        let xOptions = labelOptions(configuration.xAxis), yOptions = labelOptions(configuration.yAxis)
        var xBlock: CGFloat = 0
        if xHasLabels {
            var longest: CGFloat = 0
            if xOptions.turn != 0 {
                // The labels are known once the axis is finished: for a length near the final one.
                var probe = model.x
                _ChartModel.finish(&probe, length: max(size.width - 24, 1), marks: configuration.xAxis.marks, fixedDomain: configuration.xDomain != nil || !xVisible)
                longest = probe.ticks.map { labelWidth($0.label) }.max() ?? 0
            }
            xBlock = xLabelBlock(xOptions, labelHeight: labelHeight, longest: longest)
            plot.size.height -= xBlock
        }
        // A tick of a fixed length adds it below the labels' block; the labels stay where they
        // are, and an automatic tick takes no room (`charts/ticks`).
        if xVisible, case .fixed(let length)? = configuration.xAxis.marks?.first?.tickLength { plot.size.height -= length }
        // The y labels a column beside it (unless drawn inside the bands).
        var nameColumn: CGFloat = 0
        _ChartModel.finish(&model.y, length: plot.height, marks: configuration.yAxis.marks, fixedDomain: configuration.yDomain != nil || !yVisible)
        let yHasLabels = yVisible && (configuration.yAxis.marks?.first.map { $0.parts.contains { $0.kind == .label } || $0.partsForValue != nil } ?? true)
        if yHasLabels && !yInside && !model.y.ticks.isEmpty && yOptions.preset != .inset {
            let widest = (model.y.ticks.map(\.label) + model.y.outsideLabels).map { labelWidth($0) }.max() ?? 0
            // A turned label's column is its box; the spacing is the label's own or 4 pt.
            let whole = (yOptions.turn != 0 && !model.y.isNominal ? labelHeight + 2 : widest.rounded(.up)) + (model.y.isNominal ? _ChartGeometry.labelGap : yOptions.across ?? _ChartGeometry.labelGap)
            if model.y.isNominal { nameColumn = whole }
            let column = max(0, whole - cornerColumn)
            cornerColumn = max(0, cornerColumn - whole)
            if besideLeading { plot.origin.x += column }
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
            let more = max(0, extra - cornerColumn)
            if besideLeading { plot.origin.x += more }
            plot.size.width -= more
        }
        _ChartModel.finish(&model.x, length: plot.width, marks: configuration.xAxis.marks, fixedDomain: configuration.xDomain != nil || !xVisible)
        var geometry = _ChartGeometry(plot: plot, labelHeight: labelHeight, xLabelsVisible: xHasLabels, yLabelsVisible: yHasLabels, yAxisLeading: besideLeading, yLabelsInside: yInside && yHasLabels)
        geometry.titles = titles
        geometry.nameColumn = nameColumn
        geometry.xLabelBlock = xBlock
        // Inset marks on a band x axis keep the labels inside the bands: the widest label and
        // its spacing come off each band's start, and the bar takes its 70 % of the rest, or
        // of what the room overshoots the band by, past the band's end, as a sideways band
        // shorter than its label does (measured, `charts/band-label-options`: 40 pt bands
        // under "Gamma", 39.8 pt, draw 3 pt bars at the start of the next band).
        if xHasLabels, model.x.isNominal, xOptions.preset == .inset {
            geometry.xInsideBlock = (model.x.ticks.map { labelWidth($0.label) }.max() ?? 0).rounded(.up) + (xOptions.across ?? _ChartGeometry.labelGap)
        }
        return geometry
    }

    mutating func paint() {
        let sample = context.resolve(label("0"))
        // An iPhone's labels are the Mac's 11 pt in a 15 pt room (`ios/charts/bar`: the plot
        // ends a point higher than `charts/bar`'s).
        let ownLine = sample.measure(in: CGSize(width: 1000, height: 1000)).height
        let labelHeight = max(ownLine, labelRoom)
        // A shorter line's text stands where a 14 pt line's would (the x labels of
        // `ios/charts/bar`, whose line is 13.5 pt).
        labelDrop = max(0, 14 - ownLine)
        let raw = model
        func measured(_ model: inout _ChartModel) -> _ChartGeometry {
            var found = unblocked(&model)
            if phone { found.insideBlock = 20.5 }
            return found
        }
        func unblocked(_ model: inout _ChartModel) -> _ChartGeometry {
            Self.geometry(finishing: &model, configuration: configuration, size: size, labelHeight: labelHeight, labelWidth: { text in
                context.resolve(label(text)).measure(in: CGSize(width: 1000, height: 1000)).width
            }, titleSize: { axis in
                if let titleSizes { return titleSizes[axis] }
                return context.resolveSymbol(id: axis == .horizontal ? "axis.x" : "axis.y")?.size
            })
        }
        var finished = raw
        let geometry = measured(&finished)
        model = finished
        guard geometry.plot.width > 0, geometry.plot.height > 0 else { return }
        // Annotations left to resolve their own overflow widen an automatic domain until they
        // fit in the plot (measured, `charts/annotations`: bars to 6 with a 6 pt annotation
        // 4 pt above them get an axis to 8, with a 24 pt one an axis to 10; a fixed domain
        // stays and the annotation draws past the plot). The domain grows by what sticks out,
        // and is rounded to the axis's step as any other, so one pass usually settles it. A
        // point counts as its centre here: a 24 pt reach above a point at 6 in 98 pt makes the
        // axis 8, not 10, and the annotation is drawn 2.5 pt past the plot.
        if !model.isPie, model.records.contains(where: { !$0.annotations.isEmpty }) {
            var widened = raw
            for _ in 0..<8 {
                let over = annotationOverflow(geometry)
                guard over.top > 0.01 || over.bottom > 0.01 || over.leading > 0.01 || over.trailing > 0.01 else { break }
                let plot = geometry.plot
                let x = model.x.domain, y = model.y.domain
                let perPointX = (x.upperBound - x.lowerBound) / Double(plot.width), perPointY = (y.upperBound - y.lowerBound) / Double(plot.height)
                let wantX = (x.lowerBound - Double(over.leading) * perPointX)...(x.upperBound + Double(over.trailing) * perPointX)
                let wantY = (y.lowerBound - Double(over.bottom) * perPointY)...(y.upperBound + Double(over.top) * perPointY)
                if over.leading > 0.01 || over.trailing > 0.01 { widened.x.domain = min(widened.x.domain.lowerBound, wantX.lowerBound)...max(widened.x.domain.upperBound, wantX.upperBound) }
                if over.top > 0.01 || over.bottom > 0.01 { widened.y.domain = min(widened.y.domain.lowerBound, wantY.lowerBound)...max(widened.y.domain.upperBound, wantY.upperBound) }
                // The plot keeps the place it had: the labels' column is not measured again
                // (an axis that grows from 6 to 10 keeps the column of its one-digit labels).
                finished = widened
                let xVisible = configuration.xAxis.visibility != .hidden, yVisible = configuration.yAxis.visibility != .hidden
                _ChartModel.finish(&finished.y, length: plot.height, marks: configuration.yAxis.marks, fixedDomain: configuration.yDomain != nil || !yVisible)
                _ChartModel.finish(&finished.x, length: plot.width, marks: configuration.xAxis.marks, fixedDomain: configuration.xDomain != nil || !xVisible)
                model = finished
            }
        }
        let plot = geometry.plot
        guard plot.width > 0, plot.height > 0 else { return }

        // The marks paint over the axes' labels and titles (`charts/symbol-scales`: a large
        // symbol covers the label behind it).
        self.plot = plot
        let nudge = pixelNudge(geometry)
        context.translateBy(x: nudge.width, y: nudge.height)
        if !model.isPie, layer == .all || layer == .axes { paintGrid(geometry); paintTicks(geometry); paintLabels(geometry) }
        if layer == .all || layer == .marks {
            // Along a scrollable axis the marks end at the plot's edges (measured,
            // `charts/axis-styles`: a point on the edge is cut in half; across it, a point on
            // the plot's top is whole).
            let across = model.x.window != nil || model.x.categoryWindow != nil, down = model.y.window != nil || model.y.categoryWindow != nil
            let whole = context
            if across || down {
                let far: CGFloat = 100_000
                context.clip(to: Path(CGRect(x: across ? plot.minX : -far, y: down ? plot.minY : -far,
                                             width: across ? plot.width : 2 * far, height: down ? plot.height : 2 * far)))
            }
            paintMarks(geometry, annotating: true)
            context = whole
        }
    }

    /// How far the annotations that resolve their own overflow stick out of the plot along
    /// the axes whose domains are the chart's to choose. The marks are painted to find their
    /// frames and the painting is thrown away.
    private func annotationOverflow(_ geometry: _ChartGeometry) -> (top: CGFloat, bottom: CGFloat, leading: CGFloat, trailing: CGFloat) {
        func grows(_ scale: _Scale, _ configured: _ScaleDomain?) -> Bool { configured == nil && scale.kind == .quantitative && scale.transform == .linear }
        let growsX = grows(model.x, configuration.xDomain), growsY = grows(model.y, configuration.yDomain)
        var over: (top: CGFloat, bottom: CGFloat, leading: CGFloat, trailing: CGFloat) = (0, 0, 0, 0)
        guard growsX || growsY else { return over }
        let recorder = context.recorder
        let saved = (recorder.list, recorder.extent, recorder.blendsWithOwnLayer)
        let frames = paintMarks(geometry, annotating: false)
        (recorder.list, recorder.extent, recorder.blendsWithOwnLayer) = saved
        let plot = geometry.plot
        func automatic(_ strategy: AnnotationOverflowResolution.Strategy) -> Bool { strategy.kind == .automatic || strategy.kind == .padScale }
        for (i, r) in model.records.enumerated() where !r.annotations.isEmpty {
            // A line's or an area's mark counts where its own point is, though its annotation
            // is drawn at the series' first (the measured plot leaves room at both ends).
            guard var frame = (r.kind == .line || r.kind == .area ? pointAnchor(r, kind: r.kind, geometry: geometry) : nil) ?? frames[i] else { continue }
            if r.kind == .point { frame = CGRect(x: frame.midX, y: frame.midY, width: 0, height: 0) }
            for (j, annotation) in r.annotations.enumerated() {
                guard let rect = annotationRect(annotation, id: "\(r.index).\(j)", record: r, frame: frame, geometry: geometry)?.rect else { continue }
                if growsX, automatic(annotation.overflow.x) { over.leading = max(over.leading, plot.minX - rect.minX); over.trailing = max(over.trailing, rect.maxX - plot.maxX) }
                if growsY, automatic(annotation.overflow.y) { over.top = max(over.top, plot.minY - rect.minY); over.bottom = max(over.bottom, rect.maxY - plot.maxY) }
            }
        }
        return over
    }

    /// Paints the marks in their order, each with its annotations, and returns the frames the
    /// annotations sit against.
    @discardableResult
    private func paintMarks(_ geometry: _ChartGeometry, annotating: Bool) -> [Int: CGRect] {
        var frames: [Int: CGRect] = [:]
        let ordered = model.records.indices.sorted { (model.records[$0].zIndex, $0) < (model.records[$1].zIndex, $1) }
        // Lines and areas join the records of a series; the others paint one by one.
        var painted = Set<Int>()
        // A mark's annotations are drawn with it, so a later mark covers them (measured,
        // `charts/annotations`).
        func annotate(_ indices: [Int]) {
            for i in indices where annotating {
                let r = model.records[i]
                guard !r.annotations.isEmpty, let frame = frames[i] else { continue }
                for (j, annotation) in r.annotations.enumerated() {
                    paintAnnotation(annotation, id: "\(r.index).\(j)", record: r, frame: frame, geometry: geometry)
                }
            }
        }
        let sectorNudge = sectorNudge(geometry)
        for i in ordered where !painted.contains(i) {
            let r = model.records[i]
            defer { if r.kind != .line && r.kind != .area { annotate([i]) } }
            switch r.kind {
            case .line, .area:
                let members = ordered.filter { j in
                    let o = model.records[j]
                    return j == i || (!painted.contains(j) && o.kind == r.kind && o.series == r.series && o.styleSeries == r.styleSeries && o.dodge == r.dodge && o.lineGroup == r.lineGroup && Self.isBandAcrossX(o) == Self.isBandAcrossX(r))
                }
                let frame = paintPath(members, kind: r.kind, geometry: geometry)
                // Every mark of a line or an area is annotated at the series' first point: a
                // line's at the point, an area's along the point's drop to its lower edge.
                let anchor = frame.flatMap { _ in seriesAnchor(members, kind: r.kind, geometry: geometry) } ?? frame
                for m in members { painted.insert(m); frames[m] = anchor }
                annotate(members)
            case .bar, .rectangle:
                frames[i] = paintBar(r, geometry: geometry); painted.insert(i)
            case .point:
                frames[i] = paintPoint(r, geometry: geometry); painted.insert(i)
            case .rule:
                frames[i] = paintRule(r, geometry: geometry); painted.insert(i)
            case .sector:
                frames[i] = paintSector(r, geometry: geometry, nudge: sectorNudge); painted.insert(i)
            }
        }
        return frames
    }

    // MARK: Grid and labels

    private func gridStroke(dashed: Bool, custom: StrokeStyle?) -> StrokeStyle {
        if let custom { return custom }
        return StrokeStyle(lineWidth: 0.5, dash: dashed ? [gridDash, gridDash] : [])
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
            var below = configuration.xAxis.marks == nil && geometry.xLabelsVisible ? geometry.labelHeight + _ChartGeometry.xAxisExtra : 0
            // Inset marks' lines end above the labels inside the plot (`charts/label-options`:
            // 17 pt above its bottom edge).
            if Self.labelOptions(configuration.xAxis).preset == .inset, geometry.xLabelsVisible, !model.x.isNominal { below = -17 }
            // Extended marks' lines on a band axis run on to the chart's bottom edge
            // (`charts/band-label-options`).
            if Self.labelOptions(configuration.xAxis).preset == .extended, geometry.xLabelsVisible, model.x.isNominal { below = size.height - plot.maxY }
            for (x, part) in positions {
                guard let part else { continue }
                var line = Path()
                line.move(to: CGPoint(x: x, y: plot.minY))
                line.addLine(to: CGPoint(x: x, y: plot.maxY + below))
                context.stroke(line, with: .color(part.color ?? gridColor), style: gridStroke(dashed: true, custom: part.stroke ?? configuration.xAxis.marks?.first?.stroke))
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
            // Extended marks' lines run on under their labels to the chart's edge, on an iPhone
            // too (`ios/charts/label-edges`).
            let extended = Self.labelOptions(configuration.yAxis).preset == .extended && geometry.yLabelsVisible && (!model.y.isNominal || !geometry.yLabelsInside)
            for (y, part) in positions {
                guard let part else { continue }
                var line = Path()
                line.move(to: CGPoint(x: extended && geometry.yAxisLeading ? 0 : plot.minX, y: y))
                line.addLine(to: CGPoint(x: extended && !geometry.yAxisLeading ? size.width : plot.maxX, y: y))
                context.stroke(line, with: .color(part.color ?? gridColor), style: gridStroke(dashed: false, custom: part.stroke ?? configuration.yAxis.marks?.first?.stroke))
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
        func stroke(_ part: _AxisPart, dashed: Bool) -> StrokeStyle { part.stroke ?? StrokeStyle(lineWidth: 0.5, dash: dashed ? [gridDash, gridDash] : []) }
        if configuration.xAxis.visibility != .hidden, configuration.xAxis.marks?.first != nil {
            let count = model.x.ticks.count
            let block = geometry.xLabelsVisible ? geometry.xLabelBlock : 0
            let preset = Self.labelOptions(configuration.xAxis).preset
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
                // Aligned and extended marks' ticks are 4 pt, not the labels' block; inset
                // marks have none below the plot (`charts/label-options`).
                case .automatic: length = preset == .inset ? 0 : geometry.xLabelsVisible && preset == .automatic ? block : _ChartGeometry.automaticTick
                case .label(let past), .longestLabel(let past): length = block + past
                }
                guard length > 0 else { continue }
                var line = Path()
                line.move(to: CGPoint(x: x, y: plot.maxY))
                line.addLine(to: CGPoint(x: x, y: plot.maxY + length))
                // The tick's dashes carry on from the grid line's, counted from the plot's top
                // (`charts/band-label-options`).
                var style = stroke(part, dashed: true)
                if part.stroke == nil { style.dashPhase = plot.height.truncatingRemainder(dividingBy: 2 * gridDash) }
                context.stroke(line, with: .color(part.color ?? gridColor), style: style)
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
                // A tick of an axis of names runs into the plot, though its length still comes
                // off the plot (`charts/trailing-names`).
                let backward = geometry.yAxisLeading != model.y.isNominal
                var line = Path()
                line.move(to: CGPoint(x: start, y: y))
                line.addLine(to: CGPoint(x: backward ? start - length : start + length, y: y))
                context.stroke(line, with: .color(part.color ?? gridColor), style: stroke(part, dashed: false))
            }
        }
    }

    private func gridPart(_ parts: [_AxisPart]) -> _AxisPart? { parts.first { $0.kind == .gridLine } }
    private func labelPart(_ parts: [_AxisPart]) -> _AxisPart? { parts.first { $0.kind == .label } }

    private func labelText(for tick: _Tick, part: _AxisPart) -> String {
        part.format?(tick.value) ?? tick.label
    }

    /// Draws a level label, keeping the least leading edge.
    private mutating func drawLabel(_ text: GraphicsContext.ResolvedText, at point: CGPoint, anchor: UnitPoint, down: Bool = false) {
        let scale = max(context.environment.displayScale, 1)
        let width = (text.measure(in: CGSize(width: 1000, height: 1000)).width * scale - 0.01).rounded(.up) / scale
        leadingText = min(leadingText ?? .infinity, point.x - anchor.x * width)
        if down { topText = min(topText ?? .infinity, point.y - anchor.y * 14) }
        context.draw(text, at: point, anchor: anchor)
    }

    /// How far a Mac moves a chart, less than a pixel (an iPhone moves none): the leading edge of
    /// its first text across lands on a whole pixel, axes and marks and all. With no text and no
    /// lines, or for the marks apart from their axes, the corner of the bars' box does. Neither
    /// counts further in than was measured to: 40 pt for a text, 10 pt for the bars. Down, the top of
    /// the topmost y label lands on one.
    private mutating func pixelNudge(_ geometry: _ChartGeometry) -> CGSize {
        guard !phone, !model.isPie, layer != .axes, layer != .none else { return .zero }
        let recorder = context.recorder
        let saved = (recorder.list, recorder.extent, recorder.blendsWithOwnLayer)
        defer { (recorder.list, recorder.extent, recorder.blendsWithOwnLayer) = saved }
        if layer == .all {
            // Painted to find the edge, and thrown away.
            paintLabels(geometry)
            // Down, the top of the topmost y label does (`charts/trailing-names`,
            // `charts/label-options`, and 81 more charts, each as predicted).
            // On the screen's pixels, so a chart that starts between two counts from there
            // (`charts/date-forms`, `upY`).
            let past = context.recorder.pastPixel
            let down = topText.map { toPixel($0 + past.height) + past.height } ?? 0
            if let edge = leadingText, edge < 40 { return CGSize(width: toPixel(edge + past.width) + past.width, height: down) }
            if down != 0 { return CGSize(width: 0, height: down) }
            let before = recorder.list.commands.count
            paintGrid(geometry); paintTicks(geometry)
            guard recorder.list.commands.count == before else { return .zero }
        }
        guard !model.records.isEmpty, model.records.allSatisfy({ $0.kind == .bar || $0.kind == .rectangle }) else { return .zero }
        let frames = paintMarks(geometry, annotating: false).values
        guard let x = frames.map(\.minX).min(), let y = frames.map(\.minY).min() else { return .zero }
        return CGSize(width: x < 10 ? toPixel(x) : 0, height: y < 10 ? toPixel(y) : 0)
    }

    private func toPixel(_ at: CGFloat) -> CGFloat {
        let scale = max(context.environment.displayScale, 1)
        return ((at * scale + 0.5).rounded(.down) - at * scale) / scale
    }

    private mutating func paintLabels(_ geometry: _ChartGeometry) {
        let plot = geometry.plot
        if geometry.xLabelsVisible {
            let count = model.x.ticks.count
            var greedyEnd: CGFloat?
            for (i, tick) in model.x.ticks.enumerated() {
                guard let part = labelPart(xParts(for: tick, index: i, count: count)) else { continue }
                let text = context.resolve(label(labelText(for: tick, part: part)))
                let width = text.measure(in: CGSize(width: 1000, height: 1000)).width
                let options = Self.labelOptions(configuration.xAxis)
                // The labels' own spacing down is the room over them (4 pt unless given); inset
                // marks' labels are inside the plot, their middle 11.5 pt above its bottom edge
                // (measured, `charts/label-options`).
                let y = options.preset == .inset && !model.x.isNominal ? plot.maxY - 11.75 - geometry.labelHeight / 2
                    : labelDrop > 0 ? ((plot.maxY + (options.down ?? _ChartGeometry.labelGap) + _ChartGeometry.labelBelow - _ChartGeometry.labelGap + labelDrop) * 2).rounded(.up) / 2
                    : plot.maxY + (options.down ?? _ChartGeometry.labelGap) + _ChartGeometry.labelBelow - _ChartGeometry.labelGap
                if !model.x.isNominal, !model.x.flipped, options.preset == .aligned || options.turn != 0 {
                    let tickX = plot.minX + tick.fraction * plot.width
                    if options.turn != 0 {
                        // A turned label starts under the plot and reads down or up, its box's
                        // middle 8 pt and the spacing after the mark; one that starts past the
                        // plot's end is dropped as a level one is.
                        let start = tickX + (options.across ?? _ChartGeometry.labelGap)
                        guard start <= plot.maxX + 0.5 else { continue }
                        var turned = context
                        turned.translateBy(x: start + _ChartGeometry.labelBox / 2, y: y - 1)
                        turned.rotate(by: .degrees(options.turn > 0 ? 90 : -90))
                        turned.draw(text, at: .zero, anchor: options.turn > 0 ? .leading : .trailing)
                    } else {
                        // Aligned marks' labels are centred under their marks, the last one too.
                        drawLabel(text, at: CGPoint(x: tickX, y: y), anchor: .top)
                    }
                    continue
                }
                if model.x.isNominal {
                    let center = plot.minX + tick.fraction * plot.width
                    // On a band axis a turned label is centred under its band, an aligned one
                    // is never cut short, and inset marks' labels are inside the plot, 24 pt
                    // higher (measured, `charts/band-label-options`).
                    if options.turn != 0 {
                        var turned = context
                        turned.translateBy(x: center, y: y - 1)
                        turned.rotate(by: .degrees(options.turn > 0 ? 90 : -90))
                        turned.draw(text, at: .zero, anchor: options.turn > 0 ? .leading : .trailing)
                        continue
                    }
                    let y = options.preset == .inset ? y - 24 : y
                    if options.preset == .aligned {
                        drawLabel(text, at: CGPoint(x: center, y: y), anchor: .top)
                        continue
                    }
                    // A band's label keeps to its band less 2 pt, cut short with an ellipsis
                    // (measured, `charts/band-labels`: in 15 pt bands "K1", 12.4 pt, is whole
                    // and "K0", 14.1 pt, is "…"; in 22.5 pt bands "Friday" is "Fr…", 18.8 pt,
                    // "Fri…" being 22.3; in 10 pt bands, where the ellipsis has no room
                    // either, "K" and what shows of the next character in 8 pt).
                    let band = count > 1 ? abs(model.x.ticks[i == 0 ? 1 : i].fraction - model.x.ticks[i == 0 ? 0 : i - 1].fraction) * plot.width : plot.width
                    let room = band - 2
                    if room > 0, width > room {
                        drawShortened(labelText(for: tick, part: part), room: room, at: CGPoint(x: center - room / 2, y: y), centered: true)
                        continue
                    }
                    drawLabel(text, at: CGPoint(x: center, y: y), anchor: .top)
                } else {
                    // Leading of the tick, 4 pt after it. A label is dropped when it starts past
                    // the plot's end or runs past the chart's (measured, `charts/date-axis`:
                    // "Jan 9" 7 pt past the plot stays, "2027" past the chart's edge goes, as
                    // does the label of a mark on the plot's end).
                    let x = plot.minX + tick.fraction * plot.width + (options.across ?? _ChartGeometry.labelGap)
                    // A centred label is in the middle of the span to the next mark; the last
                    // mark's has no span (measured, `charts/label-anchors`).
                    if options.inside {
                        drawLabel(text, at: CGPoint(x: plot.minX + tick.fraction * plot.width - _ChartGeometry.labelGap, y: plot.maxY - 12), anchor: .trailing)
                        continue
                    }
                    if options.centered {
                        guard i + 1 < count else { continue }
                        let middle = plot.minX + (tick.fraction + model.x.ticks[i + 1].fraction) / 2 * plot.width
                        drawLabel(text, at: CGPoint(x: middle, y: y), anchor: .top)
                        continue
                    }
                    // On a reversed axis a label sits before its mark, ending 4 pt from it, and
                    // none is dropped (measured, `charts/axis-value-forms`: the last value's
                    // label hangs out of the chart's leading edge).
                    if model.x.flipped {
                        drawLabel(text, at: CGPoint(x: x - 2 * _ChartGeometry.labelGap, y: y), anchor: .topTrailing)
                        continue
                    }
                    // A label ends a point before the next mark at the latest, cut short with an
                    // ellipsis (measured, `charts/date-forms`: "Dec 21, 20…" between marks 72 pt
                    // apart, "Feb 2026", 50.2 pt, whole between marks 55.5 apart;
                    // `charts/small-forms`: between marks 19.7 pt apart "1.0", 14.8 pt, is
                    // "1…", 13.8 pt, and "0.5" is "…" alone, "0…" being 15.5).
                    // The labels' collision resolution decides what happens to one that does not
                    // fit (measured, `charts/label-collisions`, eleven five-digit labels 24.6 pt
                    // apart): `.automatic` and `.truncate` cut it short as above; `.disabled`
                    // draws every label whole, one over the next; `.greedy` draws a label whole
                    // when it starts at or after the end of the last one drawn plus the minimum
                    // spacing, and leaves it out otherwise ("0", "10,000", "30,000"…; with a
                    // minimum spacing of 24, "0", "20,000", "50,000", "80,000").
                    var cuts = true
                    switch part.collisionResolution.kind {
                    case .automatic, .truncate: break
                    case .disabled: cuts = false
                    case .greedy(_, let spacing):
                        cuts = false
                        guard x <= plot.maxX + 0.5 else { continue }
                        if let end = greedyEnd, x < end + (spacing ?? 0) { continue }
                        greedyEnd = x + width
                    }
                    if cuts, i + 1 < count, !model.x.flipped {
                        let room = plot.minX + model.x.ticks[i + 1].fraction * plot.width - x - 1
                        if room > 0, width > room {
                            guard x <= plot.maxX + 0.5 else { continue }
                            drawShortened(labelText(for: tick, part: part), room: room, at: CGPoint(x: x, y: y), centered: false)
                            continue
                        }
                    }
                    // Marks given with `AxisMarks` keep a label that runs past the chart's edge
                    // while its middle is still over the plot (measured, `charts/label-overflow`:
                    // "Feb 2026", 52 pt wide, goes when it starts 23.6 pt before the plot's end
                    // and stays, hanging out of the chart, when it starts 26.1 pt before it).
                    let given = configuration.xAxis.marks != nil
                    guard x <= plot.maxX + 0.5, given ? x + width / 2 <= plot.maxX + 0.5 : x + width <= size.width + 0.5 else { continue }
                    drawLabel(text, at: CGPoint(x: x, y: y), anchor: .topLeading)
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
                leadingText = min(leadingText ?? .infinity, center.x - symbol.size.width / 2)
                context.draw(symbol, at: center, anchor: .center)
            }
        }
        if geometry.yLabelsVisible {
            let count = model.y.ticks.count
            for (i, tick) in model.y.ticks.enumerated() {
                guard let part = labelPart(yParts(for: tick, index: i, count: count)) else { continue }
                let text = context.resolve(label(labelText(for: tick, part: part)))
                if geometry.yLabelsInside {
                    // At the band's top, leading (horizontal bar charts) or past the plot.
                    let top = plot.maxY - tick.bandEnd * plot.height
                    let x = (geometry.yAxisLeading ? plot.minX : plot.maxX) + _ChartGeometry.labelGap
                    if phone {
                        drawLabel(text, at: CGPoint(x: x, y: top), anchor: .leading, down: true)
                    } else {
                        drawLabel(text, at: CGPoint(x: x, y: top + _ChartGeometry.labelBelow), anchor: .topLeading, down: true)
                    }
                } else if model.y.isNominal {
                    // In the middle of the band, on an iPhone on its upper edge. Extended marks'
                    // start or end at their column's outer edge; aligned marks' end before the
                    // plot's edge at that side, so at the trailing one inside the plot, under
                    // the bars.
                    let y = plot.maxY - (phone ? tick.bandEnd : tick.fraction) * plot.height
                    if Self.labelOptions(configuration.yAxis).preset == .aligned {
                        drawLabel(text, at: CGPoint(x: (geometry.yAxisLeading ? plot.minX : plot.maxX) - _ChartGeometry.labelGap, y: y), anchor: .trailing, down: true)
                    } else if geometry.yAxisLeading {
                        drawLabel(text, at: CGPoint(x: plot.minX - geometry.nameColumn, y: y), anchor: .leading, down: true)
                    } else {
                        drawLabel(text, at: CGPoint(x: plot.maxX + geometry.nameColumn, y: y), anchor: .trailing, down: true)
                    }
                } else {
                    var y = plot.maxY - tick.fraction * plot.height
                    let options = Self.labelOptions(configuration.yAxis)
                    let gap = options.across ?? _ChartGeometry.labelGap
                    // Extended and inset marks' labels sit over their lines, the middle
                    // 12 pt up, and one whose middle is off the plot is left out
                    // (`charts/label-edges`); inset
                    // ones are inside the plot, ending 4 pt from its edge (measured,
                    // `charts/label-options`).
                    // On an iPhone the presets' labels stay centred on their lines, the top
                    // one too (measured, `ios/charts/label-options`).
                    let lifted = options.inside || (!phone && (options.preset == .extended || options.preset == .inset))
                    if lifted {
                        y -= 12
                        guard y >= plot.minY - 0.001 else { continue }
                    } else if options.below {
                        y += 12
                        guard y <= plot.maxY + 0.001 else { continue }
                    }
                    if options.preset == .inset || options.inside {
                        if geometry.yAxisLeading {
                            drawLabel(text, at: CGPoint(x: plot.minX + _ChartGeometry.labelGap, y: y), anchor: .leading, down: true)
                        } else {
                            drawLabel(text, at: CGPoint(x: plot.maxX - _ChartGeometry.labelGap, y: y), anchor: .trailing, down: true)
                        }
                    } else if options.turn != 0 {
                        // A turned label is centred on its mark, its box's middle half the box
                        // (its line's room and 2 pt: 16, on an iPhone 17) and the spacing from
                        // the plot.
                        let box = geometry.labelHeight + 2, scale = max(context.environment.displayScale, 1)
                        let length = (text.measure(in: CGSize(width: 1000, height: 1000)).width * scale - 0.01).rounded(.up) / scale
                        topText = min(topText ?? .infinity, y - length / 2)
                        var turned = context
                        turned.translateBy(x: geometry.yAxisLeading ? plot.minX - gap - box / 2 : plot.maxX + gap + box / 2, y: y)
                        turned.rotate(by: .degrees(options.turn > 0 ? 90 : -90))
                        turned.draw(text, at: .zero, anchor: .center)
                    } else if geometry.yAxisLeading {
                        drawLabel(text, at: CGPoint(x: plot.minX - gap, y: y), anchor: .trailing, down: true)
                    } else {
                        drawLabel(text, at: CGPoint(x: plot.maxX + gap, y: y), anchor: .leading, down: true)
                    }
                }
            }
        }
    }

    // MARK: Marks

    private func shading(_ r: _MarkRecord) -> GraphicsContext.Shading {
        if let style = r.style { return .style(style) }
        return .color(_ChartModel.defaultColor(in: context.environment))
    }

    /// Runs a mark's drawing with the mark's opacity, its shadows and blurs in the order they
    /// were asked for and, for a mark with a frame, its clip shape (measured,
    /// `charts/mark-effects`, `charts/mark-shadows`: the mark is cut and faded first, so its
    /// shadow is that of what is left, as faint, and seen through it).
    private func withOpacity(_ r: _MarkRecord, frame: CGRect? = nil, _ body: (GraphicsContext) -> Void) {
        guard r.opacity < 1 || !r.effects.isEmpty || (r.clipShape != nil && frame != nil) else { return body(context) }
        func plain(_ context: GraphicsContext) {
            var changed = context
            if r.opacity < 1 { changed.opacity *= r.opacity }
            if let clip = r.clipShape, let frame { changed.clip(to: clip(frame), style: FillStyle(eoFill: r.clipsEvenOdd)) }
            body(changed)
        }
        guard !r.effects.isEmpty else { return plain(context) }
        context.recorder.drawsChart = true
        var layer = context
        // A context's last filter is the innermost, a mark's last modifier the outermost.
        for effect in r.effects.reversed() { layer.addFilter(effect) }
        layer.drawLayer { plain($0) }
    }

    /// Fills a mark's outline with its style: across the outline's own box, or across the
    /// plot area with `alignsMarkStylesWithPlotArea` (the outline is then a clip).
    private func fillStyled(_ path: Path, for record: _MarkRecord, in context: GraphicsContext) {
        guard record.alignsStyleWithPlot, record.style != nil, plot.width > 0, plot.height > 0 else {
            context.fill(path, with: shading(record))
            return
        }
        var clipped = context
        clipped.clip(to: path)
        clipped.fill(Path(plot), with: shading(record))
    }

    /// How far a Mac moves all the sectors of a chart, less than a pixel: the leftmost and the
    /// topmost of the sectors' own centres, each less half the circle, land on whole pixels
    /// (`_sectorNudge`). An iPhone moves none (`ios/charts/sector-corners`).
    private func sectorNudge(_ geometry: _ChartGeometry) -> CGSize {
        guard !phone, model.isPie else { return .zero }
        let plot = geometry.plot, full = min(plot.width, plot.height) / 2
        let centres: [CGPoint] = model.records.filter { $0.kind == .sector }.compactMap { r in
            guard let span = _sectorSpan(r, records: model.records), span.upperBound > span.lowerBound else { return nil }
            let (inner, outer) = _sectorRadii(inner: r.innerRadius, outer: r.outerRadius, full: full)
            return _sectorCentre(center: CGPoint(x: plot.midX, y: plot.midY), inner: inner, outer: outer, span: span)
        }
        return _sectorNudge(centres: centres, half: CGSize(width: plot.width / 2, height: plot.height / 2), scale: context.environment.displayScale)
    }

    /// A sector: its share of the sum of the sectors' angles, clockwise from the top in the
    /// order the marks come, between its radii (each a fraction of the circle's radius with
    /// `ratio`, points with `fixed`, or the radius less points with `inset`), the edges moved
    /// in by half the angular inset, so neighbours are that far apart all along.
    private func paintSector(_ r: _MarkRecord, geometry: _ChartGeometry, nudge: CGSize) -> CGRect? {
        guard let span = _sectorSpan(r, records: model.records) else { return nil }
        let plot = geometry.plot
        let center = CGPoint(x: plot.midX, y: plot.midY)
        let full = min(plot.width, plot.height) / 2
        let (inner, outer) = _sectorRadii(inner: r.innerRadius, outer: r.outerRadius, full: full)
        guard outer > 0, span.upperBound > span.lowerBound else { return nil }
        let path = _sectorPath(center: center, inner: inner, outer: outer, start: span.lowerBound, end: span.upperBound, inset: r.angularInset ?? 0, cornerRadius: r.cornerRadius)
        withOpacity(r) { ctx in ctx.fill(nudge == .zero ? path : path.offsetBy(dx: nudge.width, dy: nudge.height), with: shading(r), style: FillStyle(eoFill: true)) }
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
        if r.kind == .rectangle, let xv = r.x, let yv = r.y, r.xStart == nil, r.yStart == nil {
            // A rectangle placed by one value on each axis (`charts/mark-forms`): on a band axis
            // it takes its dimension of the band (70 % unless given), a heat map's cell; on a
            // continuous one it is centred on the value.
            guard let (x0, x1) = geometry.bandExtent(model.x, along: plot.width, start: plot.minX, value: xv, dimension: r.width, inside: false, records: model.records, axis: .horizontal),
                  let (y1, y0) = geometry.bandExtent(model.y, along: -plot.height, start: plot.maxY, value: yv, dimension: r.height, inside: geometry.yLabelsInside, records: model.records, axis: .vertical) else { return nil }
            let rect = r.edges.applied(to: CGRect(x: min(x0, x1), y: min(y0, y1), width: abs(x1 - x0), height: abs(y1 - y0)).offsetBy(dx: r.offset.width, dy: r.offset.height))
            withOpacity(r, frame: rect) { ctx in fillStyled(r.cornerRadius > 0 ? Path(roundedRect: rect, cornerRadius: r.cornerRadius) : Path(rect), for: r, in: ctx) }
            return rect
        }
        else if model.x.isNominal, xValue != nil { horizontalBand = true }
        else if model.y.isNominal, yValue != nil { horizontalBand = false }
        else if r.xStart != nil, r.xEnd != nil, r.yStart != nil, r.yEnd != nil {
            // A rectangle between four values.
            guard let x0 = geometry.x(model, r.xStart!), let x1 = geometry.x(model, r.xEnd!), let y0 = geometry.y(model, r.yStart!), let y1 = geometry.y(model, r.yEnd!) else { return nil }
            let rect = r.edges.applied(to: CGRect(x: min(x0, x1), y: min(y0, y1), width: abs(x1 - x0), height: abs(y1 - y0)).offsetBy(dx: r.offset.width, dy: r.offset.height))
            withOpacity(r, frame: rect) { ctx in fillStyled(r.cornerRadius > 0 ? Path(roundedRect: rect, cornerRadius: r.cornerRadius) : Path(rect), for: r, in: ctx) }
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
            withOpacity(r, frame: rect) { ctx in fillStyled(r.cornerRadius > 0 ? Path(roundedRect: rect, cornerRadius: r.cornerRadius) : Path(rect), for: r, in: ctx) }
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
                    // Each mark takes its share of its own sub-band, as a bar does of a band
                    // (measured, `charts/plots`: two bars in a 58.67 pt band are 14.4 pt wide,
                    // 6.2 pt apart).
                    // A span given with the dodge is the room the marks share, of the band
                    // (measured, `charts/mark-odds`: a 30 pt span holds two 10.5 pt bars 15 pt
                    // apart; half of a 58.67 pt band, two 10.3 pt bars).
                    // On a continuous axis there is no band for a span to be of: a ratio is of
                    // nothing and an inset comes off nothing, so the bars of a ratio span are
                    // undodged at their automatic extent, over each other, and those of an inset
                    // span share twice the inset the other way round, the first value's bar
                    // after the second's; a fixed span holds bars of a fixed width in its shares
                    // (measured, `charts/dodge-more`: `.ratio(0.5)`, two 8 pt bars at the
                    // value; `.inset(2)`, 1.4 pt bars centred a point after and before it;
                    // `.fixed(24)` with `width: .fixed(4)`, 4 pt bars 6 pt before and after).
                    if !model.x.isNominal, r.dodgeSpan != .automatic, let middle = geometry.x(model, xv) {
                        let span: CGFloat
                        switch r.dodgeSpan {
                        case .fixed(let points): span = points
                        case .inset(let inset): span = -2 * inset
                        case .automatic, .ratio: span = 0
                        }
                        let share = span / CGFloat(dodges.count)
                        let own: CGFloat
                        if case .fixed(let fixed)? = r.width { own = fixed }
                        else if share == 0 { own = rect.width }
                        else { own = Self.dodgedSize(r.width, share: abs(share), nominal: true) }
                        let centre = middle - span / 2 + (CGFloat(index) + 0.5) * share
                        rect = r.edges.applied(to: CGRect(x: centre - own / 2, y: rect.minY, width: own, height: rect.height).offsetBy(dx: r.offset.width, dy: r.offset.height))
                        withOpacity(r, frame: rect) { ctx in fillBar(rect, for: r, towards: yEnd <= yStart ? .top : .bottom, in: ctx) }
                        return rect
                    }
                    if let shared = dodgeSpan(r, geometry: geometry, scale: model.x, along: plot.width, start: plot.minX, value: xv, axis: .horizontal) {
                        rect = CGRect(x: shared.lowerBound, y: rect.minY, width: shared.upperBound - shared.lowerBound, height: rect.height)
                    }
                    // A width of the bars' own leaves the room they share as it is, a bar's 70 %
                    // of the band, and sizes each bar within its share (measured,
                    // `charts/dodge-forms`).
                    else if r.width != nil, r.width != .automatic,
                            let (a0, a1) = geometry.bandExtent(model.x, along: plot.width, start: plot.minX, value: xv, dimension: nil, inside: false, records: model.records, axis: .horizontal) {
                        rect = CGRect(x: a0, y: rect.minY, width: a1 - a0, height: rect.height)
                    }
                    var w = rect.width / CGFloat(dodges.count)
                    var own = Self.dodgedSize(r.width, share: w, nominal: model.x.isNominal)
                    // On a continuous axis a bar of a fixed width keeps it, centred where its
                    // share of the automatic extent is (measured, `charts/size-forms`: two
                    // 10 pt bars 4 pt apart, over each other).
                    if !model.x.isNominal, case .fixed(let fixed)? = r.width,
                       let (a0, a1) = geometry.bandExtent(model.x, along: plot.width, start: plot.minX, value: xv, dimension: nil, inside: false, records: model.records, axis: .horizontal) {
                        w = (a1 - a0) / CGFloat(dodges.count)
                        own = fixed
                        rect = CGRect(x: a0, y: rect.minY, width: a1 - a0, height: rect.height)
                    }
                    rect = CGRect(x: rect.minX + CGFloat(index) * w + (w - own) / 2, y: rect.minY, width: own, height: rect.height)
                }
            }
            rect = r.edges.applied(to: rect.offsetBy(dx: r.offset.width, dy: r.offset.height))
            withOpacity(r, frame: rect) { ctx in fillBar(rect, for: r, towards: yEnd <= yStart ? .top : .bottom, in: ctx) }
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
                    if let shared = dodgeSpan(r, geometry: geometry, scale: model.y, along: -plot.height, start: plot.maxY, value: yv, axis: .vertical) {
                        rect = CGRect(x: rect.minX, y: shared.lowerBound, width: rect.width, height: shared.upperBound - shared.lowerBound)
                    }
                    else if r.height != nil, r.height != .automatic,
                            let (b1, b0) = geometry.bandExtent(model.y, along: -plot.height, start: plot.maxY, value: yv, dimension: nil, inside: geometry.yLabelsInside, records: model.records, axis: .vertical) {
                        rect = CGRect(x: rect.minX, y: min(b0, b1), width: rect.width, height: abs(b1 - b0))
                    }
                    let h = rect.height / CGFloat(dodges.count)
                    let own = Self.dodgedSize(r.height, share: h, nominal: model.y.isNominal)
                    rect = CGRect(x: rect.minX, y: rect.minY + CGFloat(index) * h + (h - own) / 2, width: rect.width, height: own)
                }
            }
            rect = r.edges.applied(to: rect.offsetBy(dx: r.offset.width, dy: r.offset.height))
            withOpacity(r, frame: rect) { ctx in fillBar(rect, for: r, towards: xEnd >= xStart ? .trailing : .leading, in: ctx) }
        } else {
            return nil
        }
        return rect
    }

    /// Draws a label cut to `room`, whose top leading corner is `point`: the longest start that
    /// fits with an ellipsis after it, or the ellipsis alone, as a line of text is cut (with no
    /// kerning before the ellipsis). In the middle of the room it starts a whole number of
    /// pixels in. Where the ellipsis has no room either, the text starts at the room's leading
    /// edge and is clipped at its end (measured on macOS 27.0.1 and iOS 27.2,
    /// `charts/band-labels`; `charts/small-forms`).
    private mutating func drawShortened(_ string: String, room: CGFloat, at point: CGPoint, centered: Bool) {
        // It fills the room, so its edge is the room's.
        leadingText = min(leadingText ?? .infinity, point.x)
        // The glyphs' own width: a text's size is rounded up to a whole pixel.
        func width(_ layout: TextLayout) -> CGFloat { layout.lines.first?.fragments.last.map { $0.x + $0.width } ?? 0 }
        let whole = context.resolve(label(string))
        guard width(context.resolve(label("…")).layout(width: nil)) <= room else {
            var clipped = context
            clipped.clip(to: Path(CGRect(x: point.x, y: point.y - 100, width: room, height: 200)))
            clipped.draw(whole, at: point, anchor: .topLeading)
            return
        }
        var options = whole.options
        options.lineLimit = 1
        let line = GraphicsContext.ResolvedText(runs: whole.runs, colors: whole.colors, engine: whole.engine, options: options)
        let scale = max(context.environment.displayScale, 1)
        let inset = centered ? ((room - width(line.layout(width: room))) / 2 * scale).rounded() / scale : 0
        context.draw(line, in: CGRect(x: point.x + inset, y: point.y, width: room, height: 100))
    }

    /// A dodged bar's extent within its share of the room: 70 % of it by default; on a band
    /// scale a fixed size, a ratio of the share, or the share less an inset at each side
    /// (measured, `charts/dodge-forms`: in a 53.33 pt band the shares are 18.67 pt, and the
    /// bars 8 pt for `.fixed(8)`, 9.33 pt for `.ratio(0.5)`, 12.67 pt for `.inset(3)`).
    package static func dodgedSize(_ dimension: MarkDimension?, share: CGFloat, nominal: Bool) -> CGFloat {
        switch dimension ?? .automatic {
        case .automatic: return share * 0.7
        case .fixed(let points): return nominal ? points : share
        case .ratio(let ratio): return share * ratio
        case .inset(let inset): return max(share - 2 * inset, 0)
        }
    }

    /// Where a dodged point sits in its band, from the band's middle: the middle of its
    /// share of a bar's 70 % of the band (measured, `charts/dodge-forms`).
    private func dodgedOffset(_ r: _MarkRecord, scale: _Scale, value: _PlotValue, along: CGFloat) -> CGFloat {
        guard let dodge = r.dodge, let fractions = scale.band(of: value) else { return 0 }
        let dodges = dodgeValues(for: r)
        guard dodges.count > 1, let index = dodges.firstIndex(of: dodge) else { return 0 }
        let band = abs(fractions.upperBound - fractions.lowerBound) * along
        let room = band * 0.7, share = room / CGFloat(dodges.count)
        return -room / 2 + (CGFloat(index) + 0.5) * share
    }

    private func dodgeSpan(_ r: _MarkRecord, geometry: _ChartGeometry, scale: _Scale, along: CGFloat, start: CGFloat, value: _PlotValue, axis: Axis) -> ClosedRange<CGFloat>? {
        // On a continuous axis the room is about the value (measured, `charts/dodge-spans`:
        // a 24 pt span holds two 8.4 pt bars 12 pt apart). Bars across a continuous x axis
        // with a span do not come here (`charts/dodge-more`); for bars along a continuous y
        // axis a ratio or an inset is of the automatic extent (not measured).
        guard r.dodgeSpan != .automatic,
              let (a, b) = geometry.bandExtent(scale, along: along, start: start, value: value, dimension: scale.isNominal ? .ratio(1) : nil, inside: false, records: model.records, axis: axis) else { return nil }
        let band = abs(b - a), middle = (a + b) / 2
        let size: CGFloat
        switch r.dodgeSpan {
        case .automatic: return nil
        case .fixed(let points): size = points
        case .ratio(let ratio): size = band * ratio
        case .inset(let inset): size = max(band - 2 * inset, 0)
        }
        return (middle - size / 2)...(middle + size / 2)
    }

    private func dodgeValues(for r: _MarkRecord) -> [String] {
        var values: [String] = []
        for other in model.records where other.kind == r.kind {
            if let d = other.dodge, !values.contains(d) { values.append(d) }
        }
        return values
    }

    /// Fills a bar. One that shares its stack is filled inside a clip of the same outline, and one
    /// no thicker than three times its corner radius (6 pt at the 2 pt a bar has by itself)
    /// inside a clip of its rectangle, so an edge between pixels is covered by the square of
    /// its share of the pixel rather than the share (a third of a pixel reads 11 %, two thirds
    /// 44 %); a thin bar's round corners are not (`charts/repeated-modifiers`). The others are
    /// filled plainly. Exactly three times counts as thin (`charts/dodge-forms`). Measured
    /// across bars of 2.3 to 30.3 pt, along either axis, with radii of 0, 1, 2, 3 and 5 pt, on
    /// macOS 27.0.1 and iOS 27.2.
    /// The clip runs past the bar's square ends, where it meets its neighbour or the baseline.
    /// On an iPhone's screen an upright bar in a shared stack is filled plainly (iOS 27.2:
    /// `ios/charts/stacking` reads 0.12 % that way and 0.46 % clipped, `ios/charts/legends`
    /// 0.23 and 0.70 %), though an image rendered there clips it.
    private func fillBar(_ rect: CGRect, for record: _MarkRecord, towards edge: Edge, in context: GraphicsContext) {
        // A bar with no width or height is not drawn (a ratio on a continuous axis).
        guard rect.width > 0, rect.height > 0 else { return }
        let path = barPath(rect, for: record, towards: edge)
        let sideways = edge == .leading || edge == .trailing
        let radius = record.hasCornerRadius ? record.cornerRadius : Self.barCornerRadius
        let alone = record.kind == .bar && !record.sharesStack
        let clips = switch record.kind {
        case .bar where alone: radius > 0 && (sideways ? rect.height : rect.width) <= 3 * radius + 1e-6
        default: sideways || (record.sharesStack && !phone)
        }
        guard clips else {
            fillStyled(path, for: record, in: context)
            return
        }
        var outer = rect
        let past: CGFloat = 2
        let endIsFar = edge == .top || edge == .leading   // the value end is the rect's min edge
        let squareMin = endIsFar ? !record.roundsEnd : !record.roundsStart
        let squareMax = endIsFar ? !record.roundsStart : !record.roundsEnd
        if sideways {
            if squareMin { outer.origin.x -= past; outer.size.width += past }
            if squareMax { outer.size.width += past }
        } else {
            if squareMin { outer.origin.y -= past; outer.size.height += past }
            if squareMax { outer.size.height += past }
        }
        var clipped = context
        clipped.clip(to: alone ? Path(outer) : barPath(outer, for: record, towards: edge))
        fillStyled(path, for: record, in: clipped)
    }

    /// Bars round the corners at their value end only (measured: a 4 pt radius leaves the
    /// baseline end square).
    /// Swift Charts' own rounding of a bar's outer ends (measured on macOS 27, `charts/stacking`).
    static let barCornerRadius: CGFloat = 2

    /// A bar's outline. The ends that are its stack's outer ends are rounded, by the bar's
    /// `cornerRadius(_:)` or else by 2 pt: the value end of a bar on its own or the last of a
    /// stack, and both ends of a centred stack; bars inside a stack meet square whatever their
    /// radius (measured, `charts/stacking` and `charts/bar-corners`). A bar or rectangle
    /// between two given values rounds all four corners by its `cornerRadius(_:)`.
    private func barPath(_ rect: CGRect, for record: _MarkRecord, towards edge: Edge) -> Path {
        let radius = record.hasCornerRadius ? record.cornerRadius : Self.barCornerRadius
        // A rectangle has square corners unless it is given a radius (`charts/more-mark-forms`).
        if record.kind == .rectangle, !record.hasCornerRadius { return Path(rect) }
        if record.hasCornerRadius, !record.stacked,
           record.kind == .rectangle || (record.yStart != nil && record.yEnd != nil) || (record.xStart != nil && record.xEnd != nil) {
            let r = min(max(radius, 0), rect.width / 2, rect.height / 2)
            return r > 0 ? Path(roundedRect: rect, cornerRadius: r, style: .circular) : Path(rect)
        }
        switch (record.roundsStart, record.roundsEnd) {
        case (false, false): return Path(rect)
        case (true, true):
            let r = min(max(radius, 0), rect.width / 2, rect.height / 2)
            return r > 0 ? Path(roundedRect: rect, cornerRadius: r, style: .circular) : Path(rect)
        case (false, true): return barPath(rect, radius: radius, towards: edge)
        case (true, false):
            let opposite: Edge = switch edge {
            case .top: .bottom
            case .bottom: .top
            case .leading: .trailing
            case .trailing: .leading
            }
            return barPath(rect, radius: radius, towards: opposite)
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
        let dx = dodgedOffset(r, scale: model.x, value: xv, along: geometry.plot.width)
        let dy = model.x.isNominal ? 0 : dodgedOffset(r, scale: model.y, value: yv, along: geometry.plot.height)
        let rect = CGRect(x: x + dx - d / 2 + r.offset.width, y: y + dy - d / 2 + r.offset.height, width: d, height: d)
        paintSymbol(r, in: rect)
        return rect
    }

    /// Whether a line draws this record's symbol as an outline.
    static func isHollowOnLine(_ r: _MarkRecord) -> Bool {
        guard r.symbolView == nil, r.customSymbol == nil else { return false }
        switch r.symbol {
        case .circle, .square, .triangle, .diamond, .pentagon: return true
        case .cross, .plus, .asterisk: return false
        }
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
            guard var x = geometry.x(model, xv), let y0 = geometry.y(model, y0v), let y1 = geometry.y(model, y1v) else { return nil }
            // A dodged rule is in the middle of its share, as a point is (`charts/dodge-spans`).
            x += dodgedOffset(r, scale: model.x, value: xv, along: plot.width)
            path.move(to: CGPoint(x: x, y: y0)); path.addLine(to: CGPoint(x: x, y: y1))
            frame = CGRect(x: x - style.lineWidth / 2, y: min(y0, y1), width: style.lineWidth, height: abs(y1 - y0))
        } else if let yv = r.y, let x0v = r.xStart, let x1v = r.xEnd {
            guard var y = geometry.y(model, yv), let x0 = geometry.x(model, x0v), let x1 = geometry.x(model, x1v) else { return nil }
            y += dodgedOffset(r, scale: model.y, value: yv, along: plot.height)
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
            // A dodged line runs through the middles of its shares (`charts/dodge-spans`).
            // So does a dodged area, its lower edge with it (`charts/dodge-more`: two areas in
            // 53.33 pt bands start 9.33 pt before and after the bands' middles).
            let dodged = (kind == .line || kind == .area) && r.positioned ? dodgedOffset(r, scale: model.x, value: xv, along: plot.width) : 0
            points.append(CGPoint(x: x + dodged + r.offset.width, y: y + r.offset.height))
            pointRecords.append(r)
            let low = r.yStart.flatMap { geometry.y(model, $0) } ?? (model.y.isNominal ? plot.maxY : (geometry.y(model, .number(0)) ?? plot.maxY))
            lows.append(CGPoint(x: x + dodged + r.offset.width, y: min(max(low, plot.minY), plot.maxY) + r.offset.height))
        }
        guard !points.isEmpty else { return nil }
        // A band across x is curved along y: both its edges are the method's curve with the
        // axes exchanged (measured, `charts/more-mark-forms`: a monotone band is an S).
        let exchange = CGAffineTransform(a: 0, b: 1, c: 1, d: 0, tx: 0, ty: 0)
        func exchanged(_ p: CGPoint) -> CGPoint { CGPoint(x: p.y, y: p.x) }
        // Its steps are not: they stay steps along x, each edge held or met at the middle
        // between two x values (measured, `charts/across-forms`).
        let stepped: Bool = { switch first.interpolation.kind { case .stepStart, .stepCenter, .stepEnd: return true; default: return false } }()
        let across = acrossX && kind == .area && !stepped
        let drawn = across ? _interpolated(points.map(exchanged), method: first.interpolation) : _interpolated(points, method: first.interpolation)
        let upper = across ? drawn.applying(exchange) : drawn
        var frame = upper.boundingRect
        if kind == .line {
            let style = first.lineStyle ?? StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)
            // A line's symbols with an inside (circle, square, triangle, diamond, pentagon) are
            // outlines, 2 pt drawn inside the symbol's edge, and the line is not drawn within
            // them; a cross, a plus and an asterisk are filled over the line (measured,
            // `charts/line-symbols`).
            var symbols: [(record: _MarkRecord, rect: CGRect)] = []
            for (p, r) in zip(points, pointRecords) where r.symbolSize != nil || r.symbolView != nil {
                let d = symbolDiameter(r)
                symbols.append((r, CGRect(x: p.x - d / 2, y: p.y - d / 2, width: d, height: d)))
            }
            let hollow = symbols.filter { Self.isHollowOnLine($0.record) && $0.rect.width > 0 }
            withOpacity(first) { ctx in
                var ctx = ctx
                if !hollow.isEmpty {
                    var outside = Path(upper.boundingRect.union(geometry.plot).insetBy(dx: -style.lineWidth - 64, dy: -style.lineWidth - 64))
                    for symbol in hollow { outside.addPath(_symbolPath(symbol.record.symbol, in: symbol.rect)) }
                    ctx.clip(to: outside, style: FillStyle(eoFill: true))
                }
                ctx.stroke(upper, with: shading(first), style: style)
            }
            for symbol in symbols {
                if Self.isHollowOnLine(symbol.record) {
                    let path = _symbolPath(symbol.record.symbol, in: symbol.rect)
                    withOpacity(symbol.record) { ctx in
                        var ctx = ctx
                        ctx.clip(to: path)
                        ctx.stroke(path, with: shading(symbol.record), style: StrokeStyle(lineWidth: 4))
                    }
                } else {
                    paintSymbol(symbol.record, in: symbol.rect)
                }
            }
            frame = frame.insetBy(dx: -style.lineWidth / 2, dy: -style.lineWidth / 2)
        } else {
            // The lower edge is the same kind of curve as the upper one (`charts/area-forms`: a
            // stacked area sits on the curve or the steps of the one below it), walked back:
            // a step taken at a span's start is, backwards, one taken at its end.
            var area = drawn
            var back = first.interpolation
            switch back.kind {
            case .stepStart: back = .stepEnd
            case .stepEnd: back = .stepStart
            default: break
            }
            _interpolate(across ? lows.reversed().map(exchanged) : lows.reversed(), method: back, into: &area, continuing: true)
            area.closeSubpath()
            if across { area = area.applying(exchange) }
            withOpacity(first) { ctx in ctx.fill(area, with: shading(first)) }
            frame = area.boundingRect
        }
        return frame
    }

    // MARK: Annotations

    /// Where a line's or an area's annotations sit: the first point of the series.
    private func seriesAnchor(_ members: [Int], kind: _MarkKind, geometry: _ChartGeometry) -> CGRect? {
        for r in members.map({ model.records[$0] }) {
            if let anchor = pointAnchor(r, kind: kind, geometry: geometry) { return anchor }
        }
        return nil
    }

    /// A line mark's point, or an area mark's drop from its point to its lower edge.
    private func pointAnchor(_ r: _MarkRecord, kind: _MarkKind, geometry: _ChartGeometry) -> CGRect? {
        let plot = geometry.plot
        guard !Self.isBandAcrossX(r), let xv = r.x, let x = geometry.x(model, xv), let y = (r.yEnd ?? r.y).flatMap({ geometry.y(model, $0) }) else { return nil }
        let origin = CGPoint(x: x + r.offset.width, y: y + r.offset.height)
        guard kind == .area else { return CGRect(origin: origin, size: .zero) }
        let low = r.yStart.flatMap { geometry.y(model, $0) } ?? (model.y.isNominal ? plot.maxY : (geometry.y(model, .number(0)) ?? plot.maxY))
        let bottom = min(max(low, plot.minY), plot.maxY) + r.offset.height
        return CGRect(x: origin.x, y: min(origin.y, bottom), width: 0, height: abs(bottom - origin.y))
    }

    /// As measured on macOS 27 (`charts/annotations`): an annotation sits its spacing (4 pt)
    /// outside the mark's frame, or, as an overlay, at its centre or its spacing inside the
    /// edges it is aligned to. A rule's frame is its centre line whatever its width; a sector's
    /// overlay sits on the sector's middle angle, the golden section of the way from its inner radius to its
    /// outer one. `fit` moves an annotation back inside the plot or the chart; left alone, it
    /// is drawn where it falls, outside the chart too.
    private func paintAnnotation(_ annotation: _Annotation, id: String, record: _MarkRecord, frame: CGRect, geometry: _ChartGeometry) {
        guard let placed = annotationRect(annotation, id: id, record: record, frame: frame, geometry: geometry) else { return }
        context.draw(placed.symbol, in: placed.rect)
    }

    private func annotationRect(_ annotation: _Annotation, id: String, record: _MarkRecord, frame markFrame: CGRect, geometry: _ChartGeometry) -> (symbol: GraphicsContext.ResolvedSymbol, rect: CGRect)? {
        guard let symbol = context.resolveSymbol(id: id) else { return nil }
        let size = symbol.size
        let spacing = annotation.spacing ?? 4
        var position = annotation.position
        if position == .automatic { position = .top }
        let alignment = annotation.alignment
        var frame = markFrame
        if record.kind == .rule {
            if record.y != nil, record.yStart == nil { frame = CGRect(x: frame.minX, y: frame.midY, width: frame.width, height: 0) }
            else if record.x != nil, record.xStart == nil { frame = CGRect(x: frame.midX, y: frame.minY, width: 0, height: frame.height) }
        }
        if record.kind == .sector, position == .overlay, let span = _sectorSpan(record, records: model.records) {
            let plot = geometry.plot
            let (inner, outer) = _sectorRadii(inner: record.innerRadius, outer: record.outerRadius, full: min(plot.width, plot.height) / 2)
            let centre = _sectorCentre(center: CGPoint(x: plot.midX, y: plot.midY), inner: inner, outer: outer, span: span)
            frame = CGRect(x: centre.x + record.offset.width, y: centre.y + record.offset.height, width: 0, height: 0)
        }
        let inset = position == .overlay ? spacing : 0
        func alignedX() -> CGFloat {
            switch alignment.horizontal {
            case .leading: return frame.minX + inset
            case .trailing: return frame.maxX - size.width - inset
            default: return frame.midX - size.width / 2
            }
        }
        func alignedY() -> CGFloat {
            switch alignment.vertical {
            case .top: return frame.minY + inset
            case .bottom: return frame.maxY - size.height - inset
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
        func bounds(_ strategy: AnnotationOverflowResolution.Strategy) -> CGRect? {
            guard case .fit(let boundary) = strategy.kind else { return nil }
            return boundary.kind == .chart ? CGRect(origin: .zero, size: self.size) : geometry.plot
        }
        if let within = bounds(annotation.overflow.x) { origin.x = max(within.minX, min(origin.x, within.maxX - size.width)) }
        if let within = bounds(annotation.overflow.y) { origin.y = max(within.minY, min(origin.y, within.maxY - size.height)) }
        return (symbol, CGRect(origin: origin, size: size))
    }
}

/// A path through points by an interpolation method.
package func _interpolated(_ points: [CGPoint], method: InterpolationMethod) -> Path {
    var path = Path()
    _interpolate(points, method: method, into: &path, continuing: false)
    return path
}

/// Adds the curve through `points` to `path`: from a move to the first point, or, `continuing`,
/// from a line to it (an area's lower edge, walked back from its last point).
package func _interpolate(_ points: [CGPoint], method: InterpolationMethod, into path: inout Path, continuing: Bool) {
    guard let first = points.first else { return }
    if continuing { path.addLine(to: first) } else { path.move(to: first) }
    guard points.count > 1 else { return }
    switch method.kind {
    case .linear:
        for p in points.dropFirst() { path.addLine(to: p) }
    case .stepStart:
        for (a, b) in zip(points, points.dropFirst()) { path.addLine(to: CGPoint(x: a.x, y: b.y)); path.addLine(to: b) }
    case .stepEnd:
        for (a, b) in zip(points, points.dropFirst()) { path.addLine(to: CGPoint(x: b.x, y: a.y)); path.addLine(to: b) }
    case .stepCenter:
        for (a, b) in zip(points, points.dropFirst()) {
            // Not on to `b`: where x turns back the path would run out to the point and
            // return (measured, `charts/across-forms`: a line given by y has no such spurs).
            let mid = (a.x + b.x) / 2
            path.addLine(to: CGPoint(x: mid, y: a.y)); path.addLine(to: CGPoint(x: mid, y: b.y))
        }
        if let last = points.last { path.addLine(to: last) }
    case .cardinal:
        // A cardinal spline: each tangent a sixth of the chord between the neighbours at
        // tension 0, less by the tension, nothing at 1 (straight segments). The curve leaves
        // its first point and reaches its last with no tangent, as the Catmull-Rom one does
        // (measured on `charts/interpolation`: the end spans follow this, not a tangent
        // towards the one neighbour).
        let k = CGFloat(1 - method.parameter) / 6
        let last = points.count - 2
        for i in 0...last {
            let p0 = points[max(i - 1, 0)], p1 = points[i], p2 = points[i + 1], p3 = points[min(i + 2, points.count - 1)]
            let c1 = i == 0 ? p1 : CGPoint(x: p1.x + (p2.x - p0.x) * k, y: p1.y + (p2.y - p0.y) * k)
            let c2 = i == last ? p2 : CGPoint(x: p2.x - (p3.x - p1.x) * k, y: p2.y - (p3.y - p1.y) * k)
            path.addCurve(to: p2, control1: c1, control2: c2)
        }
    case .catmullRom:
        // A Catmull-Rom spline, centripetal at alpha 0.5: the tangents weigh the neighbours
        // by their distances to the power alpha, so a short span next to a long one does not
        // overshoot as the uniform spline (alpha 0) does. At alpha 0 it is the cardinal
        // spline of tension 0.
        let alpha = method.parameter
        func root(_ a: CGPoint, _ b: CGPoint) -> CGFloat {
            let dx = b.x - a.x, dy = b.y - a.y, d2 = Double(dx * dx + dy * dy)
            if d2 <= 0 { return 0 }
            if alpha == 0.5 { return CGFloat(d2.squareRoot().squareRoot()) }
            return alpha == 0 ? 1 : CGFloat(_pow(d2, alpha / 2))
        }
        for i in 0..<(points.count - 1) {
            let p0 = points[max(i - 1, 0)], p1 = points[i], p2 = points[i + 1], p3 = points[min(i + 2, points.count - 1)]
            let l01 = root(p0, p1), l12 = root(p1, p2), l23 = root(p2, p3)
            var c1 = p1, c2 = p2
            if l01 > 1e-12 {
                let a = 2 * l01 * l01 + 3 * l01 * l12 + l12 * l12, n = 3 * l01 * (l01 + l12)
                c1 = CGPoint(x: (p1.x * a - p0.x * l12 * l12 + p2.x * l01 * l01) / n, y: (p1.y * a - p0.y * l12 * l12 + p2.y * l01 * l01) / n)
            }
            if l23 > 1e-12 {
                let b = 2 * l23 * l23 + 3 * l23 * l12 + l12 * l12, m = 3 * l23 * (l23 + l12)
                c2 = CGPoint(x: (p2.x * b + p1.x * l23 * l23 - p3.x * l12 * l12) / m, y: (p2.y * b + p1.y * l23 * l23 - p3.y * l12 * l12) / m)
            }
            path.addCurve(to: p2, control1: c1, control2: c2)
        }
    case .monotone:
        // A monotone cubic in x (Steffen's slopes): between two points the curve never leaves
        // their range, and it is flat through equal neighbours.
        guard points.count > 2 else { path.addLine(to: points[1]); break }
        func sign(_ v: CGFloat) -> CGFloat { v < 0 ? -1 : 1 }
        var slopes = [CGFloat](repeating: 0, count: points.count)
        for i in 1..<(points.count - 1) {
            let h0 = points[i].x - points[i - 1].x, h1 = points[i + 1].x - points[i].x
            guard h0 != 0, h1 != 0, h0 + h1 != 0 else { continue }
            let s0 = (points[i].y - points[i - 1].y) / h0, s1 = (points[i + 1].y - points[i].y) / h1
            let p = (s0 * h1 + s1 * h0) / (h0 + h1)
            let t = (sign(s0) + sign(s1)) * min(abs(s0), abs(s1), 0.5 * abs(p))
            slopes[i] = t.isFinite ? t : 0
        }
        func endSlope(_ a: CGPoint, _ b: CGPoint, _ t: CGFloat) -> CGFloat {
            let h = b.x - a.x
            return h != 0 ? (3 * (b.y - a.y) / h - t) / 2 : t
        }
        let last = points.count - 1
        slopes[0] = endSlope(points[0], points[1], slopes[1])
        slopes[last] = endSlope(points[last - 1], points[last], slopes[last - 1])
        for i in 0..<last {
            let a = points[i], b = points[i + 1], dx = (b.x - a.x) / 3
            path.addCurve(to: b, control1: CGPoint(x: a.x + dx, y: a.y + dx * slopes[i]), control2: CGPoint(x: b.x - dx, y: b.y - dx * slopes[i + 1]))
        }
    }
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
/// A sector's own centre, where an overlay sits and the drawing is anchored: on its middle angle,
/// the golden section of the way from its inner radius to its outer one.
package func _sectorCentre(center: CGPoint, inner: CGFloat, outer: CGFloat, span: ClosedRange<Double>) -> CGPoint {
    let radius = inner + 0.618034 * (outer - inner), mid = (span.lowerBound + span.upperBound) / 2
    return CGPoint(x: center.x + radius * CGFloat(_cos(mid)), y: center.y + radius * CGFloat(_sin(mid)))
}

/// What brings the least x and the least y of the sectors' centres, less half the plot, onto
/// whole pixels. Read from 22 pies on macOS 27.0.1 (`charts/sector-corners`, `charts/sectors`).
package func _sectorNudge(centres: [CGPoint], half: CGSize, scale: CGFloat) -> CGSize {
    guard scale > 0, let x = centres.map(\.x).min(), let y = centres.map(\.y).min() else { return .zero }
    func nudge(_ at: CGFloat) -> CGFloat { ((at * scale).rounded() - at * scale) / scale }
    return CGSize(width: nudge(x - half.width), height: nudge(y - half.height))
}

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
/// Apple's charts, where an inset of 1.5 leaves a 3-point gap); a whole turn is the ring itself,
/// whatever its inset or corners.
package func _sectorPath(center: CGPoint, inner: CGFloat, outer: CGFloat, start: Double, end: Double, inset: CGFloat, cornerRadius: CGFloat = 0) -> Path {
    if cornerRadius > 0, let rounded = _roundedSectorPath(center: center, inner: inner, outer: outer, start: start, end: end, inset: inset, cornerRadius: cornerRadius) {
        return rounded
    }
    var path = Path()
    let sweep = end - start
    if sweep >= 2 * .pi - 1e-9 {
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
        _addSectorTip(to: &path, center: center, start: start, end: end, edge: edge)
    }
    path.closeSubpath()
    return path
}

/// The tip of a sector without a hole, from its end edge to its start edge: where the two edges
/// moved in by `edge` meet, or, past half a turn, an arc of that radius round the centre
/// between them (measured on macOS 27.0.1: gaps of 3 to 120 degrees all end `edge` short of
/// the centre; `charts/sector-tips`).
private func _addSectorTip(to path: inout Path, center: CGPoint, start: Double, end: Double, edge: Double) {
    let sweep = end - start
    if sweep > .pi, edge > 0 {
        path.addRelativeArc(center: center, radius: CGFloat(edge), startAngle: .radians(end - .pi / 2), delta: .radians(.pi - sweep))
    } else {
        let mid = (start + end) / 2, distance = edge / Swift.max(_sin(sweep / 2), 1e-9)
        path.addLine(to: CGPoint(x: center.x + CGFloat(distance * _cos(mid)), y: center.y + CGFloat(distance * _sin(mid))))
    }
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
    guard sweep < 2 * .pi - 1e-9, sweep > 0, outer > 0 else { return nil }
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
        // A small hole has smaller corners: about three tenths of the inner radius, fitted
        // to `charts/sector-radii` (holes of 10 and 20 pt; tried from a tenth to a half).
        var innerCorner = min(limit, ring / 2, Double(inner) * 0.3)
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
        _addSectorTip(to: &path, center: center, start: start, end: end, edge: edge)
    }
    path.closeSubpath()
    return path
}

