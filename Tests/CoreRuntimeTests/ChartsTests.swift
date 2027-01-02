// Swift Charts (sw-frameworks, Docs/elements/Charts.md): marks collect into records, the scales
// make nice domains and bands, stacking and dodging follow the series, and the painted chart
// puts bars, grid lines and labels where Apple's Charts does (measured on macOS 27).
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless
import Charts

#if !os(WASI)
@Suite @MainActor struct ChartsTests {
    struct Sale: Identifiable {
        let id = UUID()
        let month: String
        let amount: Double
        let kind: String
    }

    static let sales = [Sale(month: "Jan", amount: 42, kind: "Online"), Sale(month: "Feb", amount: 58, kind: "Online"), Sale(month: "Mar", amount: 90, kind: "Online")]
    static let stores = [Sale(month: "Jan", amount: 30, kind: "Store"), Sale(month: "Feb", amount: 25, kind: "Store"), Sale(month: "Mar", amount: 45, kind: "Store")]

    private func records<C: ChartContent>(@ChartContentBuilder _ content: () -> C) -> [_MarkRecord] {
        var out: [_MarkRecord] = []
        content()._collect(into: &out)
        return out
    }

    private func drawn(_ commands: [DisplayCommand]) -> [String] {
        commands.compactMap { command -> String? in
            if case .drawText(let string, _, _, _) = command { return string }
            return nil
        }
    }

    /// A chart's display list at a size, with 11 pt labels 13 tall (the macOS metrics).
    private func render<V: View>(_ view: V, size: CGSize = CGSize(width: 320, height: 240)) -> (Runtime, [DisplayCommand]) {
        let runtime = Runtime()
        runtime.textEngine = MetricsTextEngine()
        runtime.mount(view)
        runtime.layout(in: size)
        return (runtime, runtime.render(scale: 2).commands)
    }

    /// `ios/charts/bar`, `ios/charts/titles`: an iPhone's labels are the Mac's 11 pt, and a
    /// title's strip is its line rounded up with nothing added (32.5 pt take 33).
    @Test func chartsOnAnIPhone() {
        var environment = EnvironmentValues()
        environment.platformProfile = .iOS
        let runtime = Runtime(environment: environment)
        runtime.textEngine = MetricsTextEngine()
        runtime.mount(Chart { BarMark(x: .value("X", "a"), y: .value("Y", 2)) })
        runtime.layout(in: CGSize(width: 320, height: 240))
        let texts = runtime.render(scale: 2).commands.map(\.description).filter { $0.hasPrefix("drawText") }
        #expect(!texts.isEmpty && texts.allSatisfy { $0.contains("system 11 ") }, "\(texts)")
        var rect = CGRect(x: 0, y: 0, width: 288, height: 120)
        var configuration = _AxisConfiguration()
        configuration.labelPosition = .top
        _ = _AxisTitleSlot(axis: .horizontal, configuration: configuration, size: CGSize(width: 60, height: 32.5), yAxisLeading: false, padded: false, taking: &rect)
        #expect(rect == CGRect(x: 0, y: 41, width: 288, height: 79))
    }

    /// A mark without a series is the platform's accent: (0, 122, 255) on a Mac in the dark too,
    /// (0, 136, 255) and (0, 145, 255) on an iPhone; the grid's dashes are 3 pt on
    /// a Mac and 2 pt on an iPhone (`ios/charts/bar`).
    @Test func plainMarksInTheDarkAndTheGridsDashes() {
        func commands(_ profile: PlatformProfile, _ scheme: ColorScheme) -> [String] {
            var environment = EnvironmentValues()
            environment.platformProfile = profile
            environment.colorScheme = scheme
            let runtime = Runtime(environment: environment)
            runtime.textEngine = MetricsTextEngine()
            runtime.mount(Chart { BarMark(x: .value("X", "a"), y: .value("Y", 2)) })
            runtime.layout(in: CGSize(width: 320, height: 240))
            return runtime.render(scale: 2).commands.map(\.description)
        }
        func bar(_ list: [String]) -> String { list.first { $0.hasPrefix("fill") && $0.contains("#00") } ?? "" }
        let mac = commands(.macOS, .dark), phone = commands(.iOS, .dark), light = commands(.iOS, .light)
        #expect(bar(mac).contains("#007AFF"), "\(bar(mac))")
        #expect(bar(light).contains("#0088FF"), "\(bar(light))")
        #expect(bar(phone).contains("#0091FF"), "\(bar(phone))")
        // The grid is the tertiary label's colour.
        let grid = { (list: [String]) in list.first { $0.contains("dash=") } ?? "" }
        #expect(grid(light).contains("#3C3C43"), "\(grid(light))")
        #expect(grid(phone).contains("#EBEBF5"), "\(grid(phone))")
        #expect(grid(mac).contains("#FFFFFF"), "\(grid(mac))")
        #expect(mac.contains { $0.contains("dash=[3,3]") }, "\(mac.filter { $0.contains("dash") }.prefix(2))")
        #expect(phone.contains { $0.contains("dash=[2,2]") }, "\(phone.filter { $0.contains("dash") }.prefix(2))")
    }

    /// `charts/label-options`, `ios/charts/label-options`: under extended marks a Mac lifts the
    /// y labels over their lines and leaves the top one out; an iPhone keeps them on their
    /// lines, the top one too.
    @Test func extendedMarksLabelsOnAMacAndAnIPhone() {
        func commands(_ profile: PlatformProfile) -> [String] {
            var environment = EnvironmentValues()
            environment.platformProfile = profile
            let runtime = Runtime(environment: environment)
            runtime.textEngine = MetricsTextEngine()
            runtime.mount(Chart {
                LineMark(x: .value("X", 0), y: .value("Y", 0))
                LineMark(x: .value("X", 4), y: .value("Y", 100))
            }.chartYAxis { AxisMarks(preset: .extended) })
            runtime.layout(in: CGSize(width: 160, height: 105))
            return runtime.render(scale: 2).commands.map(\.description)
        }
        let mac = commands(.macOS), phone = commands(.iOS)
        #expect(!mac.contains { $0.contains("\"100\"") }, "\(mac.filter { $0.contains("100") })")
        #expect(phone.contains { $0.contains("\"100\"") }, "\(phone.filter { $0.contains("text") }.prefix(3))")
    }

    /// `ios/charts/sideways-bands`, `ios/charts/legends`: on an iPhone a band's label inside
    /// the plot takes 20.5 pt of the band (20 on a Mac), so the bar in what is left is thinner,
    /// and the x labels under a plot that ends between pixels are set down to the next one.
    @Test func bandsWithTheirLabelsInsideOnAnIPhone() {
        func bar(block: CGFloat?) -> (top: CGFloat, thickness: CGFloat, band: CGFloat)? {
            let configuration = _ChartConfiguration()
            var model = _ChartModel(records: records {
                BarMark(x: .value("Sales", 30), y: .value("Month", "Jan"))
                BarMark(x: .value("Sales", 55), y: .value("Month", "Feb"))
                BarMark(x: .value("Sales", 80), y: .value("Month", "Mar"))
            }, configuration: configuration)
            var geometry = _ChartPainter.geometry(finishing: &model, configuration: configuration, size: CGSize(width: 304, height: 140), labelHeight: 15, labelWidth: { _ in 20 })
            if let block { geometry.insideBlock = block }
            let plot = geometry.plot
            guard let extent = geometry.bandExtent(model.y, along: -plot.height, start: plot.maxY, value: .category("Jan"), dimension: nil, inside: geometry.yLabelsInside, records: model.records, axis: .vertical) else { return nil }
            return (min(extent.0, extent.1) - plot.minY, abs(extent.1 - extent.0), plot.height / 3)
        }
        // The label's 20 pt and 70 % of the rest on a Mac, 20.5 pt and 70 % of the rest on an iPhone.
        let mac = bar(block: nil), phone = bar(block: 20.5)
        #expect(mac.map { abs($0.thickness - 0.7 * ($0.band - 20)) < 1e-6 && abs($0.top - 20 - 0.15 * ($0.band - 20)) < 1e-6 } == true, "\(String(describing: mac))")
        #expect(phone.map { abs($0.thickness - 0.7 * ($0.band - 20.5)) < 1e-6 && abs($0.top - 20.5 - 0.15 * ($0.band - 20.5)) < 1e-6 } == true, "\(String(describing: phone))")
    }

    /// `charts/dodge-sides`: dodged marks stack with their own group only.
    @Test func dodgedMarksStackInTheirGroup() {
        let bars = _ChartModel(records: records {
            BarMark(x: .value("X", 1.0), y: .value("Y", 1.0)).position(by: .value("Kind", "b"))
            BarMark(x: .value("X", 1.0), y: .value("Y", 2.0)).position(by: .value("Kind", "b"))
            BarMark(x: .value("X", 1.0), y: .value("Y", 5.0)).position(by: .value("Kind", "a"))
        }, configuration: _ChartConfiguration())
        #expect(bars.records.map { $0.yEnd?.number ?? $0.y?.number } == [1, 3, 5])
        let areas = _ChartModel(records: records {
            AreaMark(x: .value("X", "K"), y: .value("Y", 3.0), series: .value("S", "a")).position(by: .value("Kind", "a"))
            AreaMark(x: .value("X", "K"), y: .value("Y", 1.0), series: .value("S", "b")).position(by: .value("Kind", "b"))
        }, configuration: _ChartConfiguration())
        #expect(areas.records.map { $0.yStart?.number ?? 0 } == [0, 0])
    }

    /// `charts/plot-axes-more`: rules at y values alone have no x axis; with an x domain of
    /// the app's the axis is kept.
    @Test func rulesAlongOneAxisHaveNoOther() {
        let rules = Chart { RuleMark(y: .value("Y", 2)); RuleMark(y: .value("Y", 5)) }
        let labels = drawn(render(rules).1)
        #expect(labels.contains("2") || labels.contains("4"), "\(labels)")
        #expect(!labels.contains("0.5") && !labels.contains("1"), "\(labels)")
        let fixed = drawn(render(rules.chartXScale(domain: 0...1)).1)
        #expect(fixed.contains("0.5"), "\(fixed)")
    }

    @Test func marksCollectIntoRecords() {
        let out = records {
            BarMark(x: .value("Month", "Jan"), y: .value("Sales", 42))
                .foregroundStyle(by: .value("Kind", "Online"))
                .cornerRadius(4)
            ForEach(Self.stores) { sale in
                LineMark(x: .value("Month", sale.month), y: .value("Sales", sale.amount))
                    .interpolationMethod(.catmullRom)
            }
            if Self.stores.count > 2 {
                RuleMark(y: .value("Average", 60)).annotation(position: .top, alignment: .leading) { Text("Average") }
            }
        }
        #expect(out.count == 5)
        #expect(out[0].kind == .bar && out[0].x == .category("Jan") && out[0].y == .number(42) && out[0].series == "Online" && out[0].seriesLabel == "Kind" && out[0].cornerRadius == 4)
        #expect(out[1].kind == .line && out[1].interpolation == .catmullRom && out[3].x == .category("Mar"))
        #expect(out[4].kind == .rule && out[4].y == .number(60) && out[4].annotations.count == 1 && out[4].annotations[0].position == .top)
        #expect(out.map(\.index) == [0, 1, 2, 3, 4])
    }

    @Test func plottableTypes() {
        enum Kind: String, Plottable { case online, store }
        #expect(PlottableValue.value("n", 3).plotValue == .number(3))
        #expect(PlottableValue.value("f", Float(2.5)).plotValue == .number(2.5))
        #expect(PlottableValue.value("s", "x").plotValue == .category("x"))
        #expect(PlottableValue.value("k", Kind.store).plotValue == .category("store"))
        let date = Date(timeIntervalSinceReferenceDate: 1000)
        #expect(PlottableValue.value("d", date).plotValue == .date(date))
        #expect(_PlotValue.number(1500).label == "1,500" && _PlotValue.number(2.5).label == "2.5" && _PlotValue.number(0.125).label == "0.13")
    }

    /// `charts/date-forms`: seconds and minutes, the year on marks in two years, a unit's
    /// span in the domain and in the stacks, dates down the y axis.
    /// A given mark's label is kept while its middle is over the plot, then drawn whole past
    /// the chart (`charts/label-overflow`).
    @Test func aGivenMarksLabelStaysWhileItsMiddleIsOverThePlot() {
        let calendar = Self.fixedCalendar()
        func labels(endDay: Int) -> [String] {
            let start = calendar.date(from: DateComponents(year: 2025, month: 11, day: 10))!
            let end = calendar.date(from: DateComponents(year: 2026, month: 2, day: endDay))!
            let (_, commands) = render(Chart {
                LineMark(x: .value("When", start), y: .value("Y", 1))
                LineMark(x: .value("When", end), y: .value("Y", 2))
            }.chartXAxis { AxisMarks(values: .stride(by: .month)) }.environment(\.calendar, calendar).environment(\.locale, Locale(identifier: "en_US")), size: CGSize(width: 280, height: 120))
            return drawn(commands).filter { $0.contains("20") }
        }
        #expect(labels(endDay: 4) == ["Dec 2025", "Jan 2026"])
        #expect(labels(endDay: 25) == ["Dec 2025", "Jan 2026", "Feb 2026"])
    }

    /// Under a British locale the day comes first and the clock has 24 hours
    /// (`charts/locale-dates`); the locale is the environment's.
    @Test func britishDatesPutTheDayFirst() {
        var calendar = Self.fixedCalendar()
        let date = calendar.date(from: DateComponents(year: 2025, month: 12, day: 21, hour: 7, minute: 5, second: 9))!
        #expect(_formatDate(date, unit: .day, year: true, calendar: calendar) == "Dec 21, 2025")
        calendar.locale = Locale(identifier: "en_GB")
        #expect(_formatDate(date, unit: .day, year: true, calendar: calendar) == "21 Dec 2025")
        #expect(_formatDate(date, unit: .day, calendar: calendar) == "21 Dec")
        #expect(_formatDate(date, unit: .month, year: true, calendar: calendar) == "Dec 2025")
        #expect(_formatDate(date, unit: .minute, calendar: calendar) == "07:05")
        #expect(_formatDate(date, unit: .second, calendar: calendar) == "07:05:09")
        let hour = calendar.date(from: DateComponents(year: 2025, month: 12, day: 21, hour: 15))!
        #expect(_formatDate(hour, unit: .hour, calendar: calendar) == "15")
        // Through a chart: the environment's locale, with the calendar left as it is.
        let start = calendar.date(from: DateComponents(year: 2026, month: 1, day: 6))!
        let end = calendar.date(from: DateComponents(year: 2026, month: 1, day: 9))!
        let (_, commands) = render(Chart {
            LineMark(x: .value("When", start), y: .value("Y", 1))
            LineMark(x: .value("When", end), y: .value("Y", 2))
        }.environment(\.calendar, Self.fixedCalendar()).environment(\.locale, Locale(identifier: "en_GB")), size: CGSize(width: 280, height: 120))
        #expect(drawn(commands).contains("7 Jan"), "\(drawn(commands))")
    }

    /// Given values (`charts/small-forms`): written with the decimal places of their least
    /// gap, halves to the even digit; none outside a fixed domain, whose label still counts
    /// in the labels' column.
    @Test func givenValuesShareTheirDecimalPlaces() {
        func scale(_ values: [Double], fixed: Bool = false) -> _Scale {
            var model = _ChartModel(records: records {
                LineMark(x: .value("X", 0), y: .value("Y", 0.0))
                LineMark(x: .value("X", 1), y: .value("Y", 22.0))
            }, configuration: _ChartConfiguration())
            _ChartModel.finish(&model.y, length: 100, marks: [AxisMarks(values: values)], fixedDomain: fixed)
            return model.y
        }
        func labels(_ values: [Double]) -> [String] { scale(values).ticks.map(\.label) }
        #expect(labels([0, 0.5, 1, 1.5, 2]) == ["0", "0.5", "1.0", "1.5", "2.0"])
        #expect(labels([0.25, 1.75]) == ["0", "2"])
        #expect(labels([1.5, 2.5]) == ["2", "2"])
        #expect(labels([0, 5.5, 11, 16.5]) == ["0", "6", "11", "16"])
        let fixed = scale([-2, 0, 11, 24], fixed: true)
        #expect(fixed.ticks.map(\.label) == ["0", "11"] && fixed.outsideLabels == ["-2", "24"])
    }

    /// Dodged bars of a fixed width over numbers keep the width, 4 pt apart
    /// (`charts/size-forms`).
    @Test func dodgedBarsOfAFixedWidthOnAContinuousAxisKeepIt() {
        let (_, commands) = render(Chart {
            ForEach(0..<3, id: \.self) { index in
                BarMark(x: .value("X", Double(index)), y: .value("Y", 2), width: .fixed(10)).foregroundStyle(Color(red: 0, green: 0, blue: 1)).position(by: .value("Kind", "a"))
                BarMark(x: .value("X", Double(index)), y: .value("Y", 1), width: .fixed(10)).foregroundStyle(Color(red: 0, green: 1, blue: 0)).position(by: .value("Kind", "b"))
            }
        }.chartXAxis(.hidden).chartYAxis(.hidden).chartLegend(.hidden), size: CGSize(width: 200, height: 100))
        let bars = commands.compactMap { command -> CGRect? in
            if case .fillPath(let path, _, _) = command { return path.boundingRect }
            return nil
        }.filter { abs($0.width - 10) < 0.01 }
        #expect(bars.count == 6, "\(bars)")
        if bars.count == 6 { #expect(abs(bars[1].midX - bars[0].midX - 4) < 0.01, "\(bars)") }
    }

    /// A plot style is around the plot area alone, over the axes (`charts/plot-styles`): a
    /// fill behind the plot is as wide as the plot, not the chart, and comes after the grid.
    @Test func aPlotStyleIsAroundThePlotArea() {
        let fill = Color(red: 1, green: 0, blue: 1)
        let (_, commands) = render(Chart {
            ForEach(0..<3, id: \.self) { index in BarMark(x: .value("X", "K\(index)"), y: .value("Y", Double(index + 1))) }
        }.chartPlotStyle { $0.background(fill) }, size: CGSize(width: 200, height: 120))
        let fills = commands.enumerated().compactMap { entry -> (Int, CGRect)? in
            if case .fillRect(let rect, let color) = entry.element, color.red > 0.99, color.green < 0.01, color.blue > 0.99 { return (entry.offset, rect) }
            return nil
        }
        #expect(fills.count == 1, "\(fills)")
        guard let (index, rect) = fills.first else { return }
        // The labels' column and row are outside it.
        #expect(rect.minX == 0 && rect.minY == 0 && rect.width < 195 && rect.width > 170 && rect.height < 105 && rect.height > 90, "\(rect)")
        let firstLabel = commands.firstIndex { if case .drawText = $0 { return true } else { return false } } ?? -1
        #expect(firstLabel >= 0 && firstLabel < index, "labels \(firstLabel), fill \(index)")
    }

    /// A scrollable axis at rest shows the start of its domain (`charts/axis-styles`): the
    /// visible length marked as a domain of its own, or a third of the whole domain with the
    /// whole domain's marks.
    @Test func aScrollableAxisShowsItsStart() {
        func labels(_ length: Int?) -> [String] {
            let chart = Chart {
                ForEach(0..<12, id: \.self) { index in LineMark(x: .value("X", Double(index)), y: .value("Y", Double(index % 4))) }
            }.chartYAxis(.hidden).chartScrollableAxes(.horizontal)
            let (_, commands) = length.map { render(chart.chartXVisibleDomain(length: $0), size: CGSize(width: 160, height: 100)) } ?? render(chart, size: CGSize(width: 160, height: 100))
            return drawn(commands)
        }
        // 0...4 by 1; the label of the mark on the plot's end has no room.
        #expect(labels(4) == ["0", "1", "2", "3"])
        // A third of 0...15, marked by 5.
        #expect(labels(nil) == ["0"])
        var scale = _Scale()
        scale.domain = 0...11
        scale.window = (nil, true, nil)
        _ChartModel.finish(&scale, length: 100, marks: nil, fixedDomain: false)
        #expect(scale.domain == 10...15 && scale.wholeDomain == 0...15 && scale.ticks.map(\.label) == ["10", "15"], "\(scale.domain) \(scale.ticks.map(\.label))")
        // Finishing again starts from the whole domain.
        _ChartModel.finish(&scale, length: 100, marks: nil, fixedDomain: false)
        #expect(scale.domain == 10...15)
    }

    /// `chartScrollPosition(initialX:)` with a category on a scrollable axis of categories: the
    /// visible length's categories from that one fill the axis, the others lie outside it and
    /// have no marks, as Apple's chart starts scrolled to the category.
    @Test func aScrollableAxisOfCategoriesStartsAtTheInitialCategory() {
        let names = ["A", "B", "C", "D", "E", "F"]
        let chart = Chart {
            ForEach(names, id: \.self) { name in BarMark(x: .value("Name", name), y: .value("Amount", 1.0)) }
        }
        .chartYAxis(.hidden).chartScrollableAxes(.horizontal).chartXVisibleDomain(length: 2).chartScrollPosition(initialX: "C")
        let (_, commands) = render(chart, size: CGSize(width: 160, height: 100))
        #expect(drawn(commands) == ["C", "D"])

        var configuration = _ChartConfiguration()
        configuration.scrollableAxes = .horizontal
        configuration.xVisibleLength = 2
        configuration.xScrollCategory = "E"
        let model = _ChartModel(records: records {
            ForEach(names, id: \.self) { name in BarMark(x: .value("Name", name), y: .value("Amount", 1.0)) }
        }, configuration: configuration)
        // "E" would leave one band empty at the end, so the window stops at the last two.
        #expect(model.x.categoryWindow?.start == 4 && model.x.categoryWindow?.count == 2)
        #expect(model.x.fraction(of: .category("E")) == 0.25 && model.x.fraction(of: .category("F")) == 0.75)
        #expect(model.x.value(at: 0.6) == .category("F"))
        // Without a visible length every category shows, even with an initial category.
        configuration.xVisibleLength = nil
        let all = _ChartModel(records: records {
            ForEach(names, id: \.self) { name in BarMark(x: .value("Name", name), y: .value("Amount", 1.0)) }
        }, configuration: configuration)
        #expect(all.x.categoryWindow == nil)
    }

    @Observable final class ScrollPick: @unchecked Sendable { var category = "C" }

    /// A chart of six categories, two in view, whose scroll position binding holds a category.
    struct CategoryScroller: View {
        let pick: ScrollPick
        var body: some View {
            let current = pick.category
            Chart {
                ForEach(["A", "B", "C", "D", "E", "F"], id: \.self) { name in BarMark(x: .value("Name", name), y: .value("Amount", 1.0)) }
            }
            .chartYAxis(.hidden).chartScrollableAxes(.horizontal).chartXVisibleDomain(length: 2)
            .chartScrollPosition(x: Binding(get: { current }, set: { pick.category = $0 }))
            .frame(width: 160, height: 100)
            ._probe("chart")
        }
    }

    /// `chartScrollPosition(x:)` with a category binding on a scrollable axis of categories:
    /// the window starts at the binding's category, setting the binding scrolls there, and a
    /// drag sets the binding to the category the window then starts at.
    @Test func aCategoryScrollPositionBindingIsFollowed() throws {
        let pick = ScrollPick()
        let runtime = Runtime()
        runtime.textEngine = MetricsTextEngine()
        runtime.mount(CategoryScroller(pick: pick))
        let size = CGSize(width: 160, height: 100)
        runtime.layout(in: size)
        #expect(drawn(runtime.render(scale: 2).commands) == ["C", "D"])
        pick.category = "E"
        runtime.layout(in: size)
        #expect(drawn(runtime.render(scale: 2).commands) == ["E", "F"])
        // Dragging right by about half the plot's width shows the category before.
        let chart = try #require(runtime.probeFrames["chart"])
        let start = CGPoint(x: chart.midX - 40, y: chart.minY + 20)
        runtime.pointerDown(at: start)
        runtime.pointerMoved(to: CGPoint(x: start.x + 10, y: start.y))
        runtime.pointerMoved(to: CGPoint(x: start.x + 80, y: start.y))
        runtime.pointerUp(at: CGPoint(x: start.x + 80, y: start.y))
        #expect(pick.category == "D")
        runtime.layout(in: size)
        // A long drag right stops at the first category.
        runtime.pointerDown(at: start)
        runtime.pointerMoved(to: CGPoint(x: start.x + 10, y: start.y))
        // (About 70 points moves one category, so from D this is well past the first.)
        runtime.pointerMoved(to: CGPoint(x: start.x + 320, y: start.y))
        runtime.pointerUp(at: CGPoint(x: start.x + 320, y: start.y))
        #expect(pick.category == "A")
        runtime.layout(in: size)
        #expect(drawn(runtime.render(scale: 2).commands) == ["A", "B"])
    }

    /// `chartScrollPosition(initialY:)` on a scrollable axis of dates with a visible length,
    /// which runs down the axis: the window starts at the date, and at rest (no start) at the
    /// earliest date, the top. Without a visible length the axis shows its whole domain.
    @Test func aScrollableDateYAxisStartsAtTheInitialDate() {
        let day = 86_400.0
        func model(start: Date?, length: Double? = 7 * 86_400) -> _ChartModel {
            var configuration = _ChartConfiguration()
            configuration.scrollableAxes = .vertical
            configuration.yVisibleLength = length
            configuration.yScrollStart = start?.timeIntervalSinceReferenceDate
            var model = _ChartModel(records: records {
                ForEach(0..<30, id: \.self) { i in
                    PointMark(x: .value("Steps", Double(i % 5)), y: .value("Day", Date(timeIntervalSinceReferenceDate: Double(i) * day)))
                }
            }, configuration: configuration)
            _ChartModel.finish(&model.y, length: 200, marks: nil, fixedDomain: false)
            return model
        }
        let started = model(start: Date(timeIntervalSinceReferenceDate: 10 * day))
        #expect(started.y.kind == .temporal && started.y.window != nil)
        #expect(started.y.domain == (10 * day)...(17 * day), "\(started.y.domain)")
        let atRest = model(start: nil)
        let whole = atRest.y.wholeDomain ?? atRest.y.domain
        #expect(atRest.y.domain == whole.lowerBound...(whole.lowerBound + 7 * day), "\(atRest.y.domain)")
        let unwindowed = model(start: Date(timeIntervalSinceReferenceDate: 10 * day), length: nil)
        #expect(unwindowed.y.window == nil && unwindowed.y.wholeDomain == nil)
    }

    /// A mark's shadow, blur and clip shape reach the canvas, and a style aligned with the
    /// plot area fills the plot through the mark's outline (`charts/mark-effects`).
    @Test func marksTakeEffects() {
        func kinds(_ content: some ChartContent) -> [String] {
            let (_, commands) = render(Chart { content }.chartXAxis(.hidden).chartYAxis(.hidden), size: CGSize(width: 120, height: 100))
            return commands.map { String(String(describing: $0).prefix { $0 != "(" && $0 != " " }) }
        }
        let bar = BarMark(x: .value("X", "a"), y: .value("Y", 1))
        let plain = kinds(bar)
        #expect(kinds(bar.shadow(radius: 3)).count > plain.count)
        #expect(kinds(bar.blur(radius: 3)).count > plain.count)
        #expect(kinds(bar.clipShape(Circle())).count > plain.count)
        let aligned = kinds(bar.foregroundStyle(LinearGradient(colors: [.red, .blue], startPoint: .leading, endPoint: .trailing)).alignsMarkStylesWithPlotArea())
        let own = kinds(bar.foregroundStyle(LinearGradient(colors: [.red, .blue], startPoint: .leading, endPoint: .trailing)))
        #expect(aligned.count > own.count, "\(aligned) \(own)")
    }

    /// A mark's shadow is a full one on a Mac, not a canvas's half one, and falls from the mark
    /// after it is faded and cut (`charts/mark-shadows`, `charts/mark-effects`).
    @Test func markShadowsFallFromTheFadedMark() {
        let bar = BarMark(x: .value("X", "a"), y: .value("Y", 1)).opacity(0.5).clipShape(Circle()).shadow(color: .black, radius: 4)
        let (_, commands) = render(Chart { bar }.chartXAxis(.hidden).chartYAxis(.hidden), size: CGSize(width: 120, height: 100))
        let faded = commands.map(\.description)
        let shadow = faded.firstIndex { $0.contains("beginShadow") }, fade = faded.firstIndex { $0.contains("beginGroup") }, clip = faded.lastIndex { $0.contains("clipPath") }
        #expect(shadow != nil && fade != nil && clip != nil, "\(faded)")
        #expect((shadow ?? 0) < (fade ?? 0) && (shadow ?? 0) < (clip ?? 0), "\(faded)")
        #expect(faded.contains { $0.contains("beginShadow") && $0.contains("r=4 ") }, "\(faded)")
        // Each effect works on those before it.
        let blurred = render(Chart { BarMark(x: .value("X", "a"), y: .value("Y", 1)).shadow(radius: 1).blur(radius: 3) }.chartXAxis(.hidden).chartYAxis(.hidden), size: CGSize(width: 120, height: 100)).1.map(\.description)
        let blur = blurred.firstIndex { $0.contains("beginFilter") }, under = blurred.firstIndex { $0.contains("beginShadow") }
        #expect(blur != nil && under != nil && (blur ?? 0) < (under ?? 0), "\(blurred)")
    }

    /// The tip of a pie's sector of half a turn is on one straight line, of more it stops the
    /// inset short of the centre; a whole turn has no gap (`charts/sector-tips`).
    @Test func sectorTips() {
        let c = CGPoint(x: 100, y: 100)
        func pie(_ degrees: Double, corner: CGFloat = 0) -> Path {
            _sectorPath(center: c, inner: 0, outer: 100, start: -.pi / 2, end: -.pi / 2 + degrees * .pi / 180, inset: 5, cornerRadius: corner)
        }
        for corner in [0, 6] as [CGFloat] {
            #expect(!pie(180, corner: corner).contains(CGPoint(x: 104, y: 100)) && pie(180, corner: corner).contains(CGPoint(x: 106, y: 100)))
            // 350 degrees: the gap's middle points up and to the left; opposite it the tip.
            let most = pie(350, corner: corner), down = CGPoint(x: 0.0872, y: 0.9962)
            #expect(!most.contains(CGPoint(x: 100 + 4 * down.x, y: 100 + 4 * down.y)) && most.contains(CGPoint(x: 100 + 6 * down.x, y: 100 + 6 * down.y)))
            #expect(pie(360, corner: corner).contains(CGPoint(x: 100, y: 50)) && pie(360, corner: corner).contains(CGPoint(x: 101, y: 99)))
        }
    }

    /// Given twice, the modifier nearest the mark wins, on the mark and round it in a `Plot`;
    /// offsets add up, shadows and blurs follow one another (`charts/repeated-modifiers`).
    @Test func theNearestModifierWins() {
        let bar = BarMark(x: .value("X", 1), y: .value("Y", 1))
        func one(_ content: some ChartContent) -> _MarkRecord { records { content }[0] }
        #expect(one(bar.opacity(0.2).opacity(0.6)).opacity == 0.2)
        #expect(one(Plot { bar.opacity(0.6) }.opacity(0.2)).opacity == 0.6)
        #expect(one(Plot { bar }.opacity(0.3)).opacity == 0.3)
        #expect(one(bar.cornerRadius(10).cornerRadius(1)).cornerRadius == 10)
        #expect(one(bar.foregroundStyle(.red).foregroundStyle(by: .value("K", "A"))).series == nil)
        #expect(one(bar.foregroundStyle(by: .value("K", "A")).foregroundStyle(.red)).style == nil)
        #expect(one(bar.symbolSize(150).symbolSize(20)).symbolSize == 150)
        #expect(one(bar.zIndex(1).zIndex(-1)).zIndex == 1)
        #expect(one(bar.offset(x: 4).offset(x: 6, y: -5)).offset == CGSize(width: 10, height: -5))
        #expect(one(bar.shadow(radius: 1).blur(radius: 2).shadow(radius: 3)).effects.count == 3)
    }

    /// A mark without a style takes the `foregroundStyle` or `accentColor` round the chart, not
    /// its `tint` (`charts/chart-foreground`).
    @Test func plainMarksTakeTheForegroundStyle() {
        func green(_ view: some View) -> Bool {
            render(view, size: CGSize(width: 120, height: 100)).1.contains { $0.description.hasPrefix("fill") && $0.description.contains("#34C759") }
        }
        let chart = Chart { BarMark(x: .value("X", "a"), y: .value("Y", 1)) }.chartXAxis(.hidden).chartYAxis(.hidden)
        #expect(green(chart.foregroundStyle(.green)) && green(chart.accentColor(.green)) && !green(chart.tint(.green)))
    }

    /// The x labels' block and the labels' options (`charts/label-options`): a label's box
    /// and its spacing, the longest turned label, nothing for inset marks; turned labels are
    /// drawn turned.
    @Test func axisLabelsTakeSpacingsTurnsAndPresets() {
        typealias Options = _ChartPainter.LabelOptions
        #expect(_ChartPainter.xLabelBlock(Options(), labelHeight: 14, longest: 0) == 20)
        #expect(_ChartPainter.xLabelBlock(Options(down: 12), labelHeight: 14, longest: 0) == 28)
        #expect(_ChartPainter.xLabelBlock(Options(down: 0), labelHeight: 14, longest: 0) == 16)
        #expect(_ChartPainter.xLabelBlock(Options(turn: 1), labelHeight: 14, longest: 19.3) == 24)
        #expect(_ChartPainter.xLabelBlock(Options(preset: .inset), labelHeight: 14, longest: 0) == 0)
        func kinds(_ orientation: AxisValueLabelOrientation) -> [String] {
            let (_, commands) = render(Chart {
                LineMark(x: .value("X", 0), y: .value("Y", 0))
                LineMark(x: .value("X", 100), y: .value("Y", 100))
            }.chartXAxis { AxisMarks { AxisValueLabel(orientation: orientation) } }.chartYAxis(.hidden), size: CGSize(width: 160, height: 100))
            return commands.map { String(String(describing: $0).prefix { $0 != "(" && $0 != " " }) }
        }
        let level = kinds(.horizontal), down = kinds(.vertical)
        #expect(!level.contains("concat") && down.filter { $0 == "concat" }.count >= 2, "\(level) \(down)")
    }

    /// `charts/label-anchors`: a label anchored by its bottom trailing corner is in the plot
    /// with its room outside kept, one by its top leading corner hangs below a y mark, and a
    /// centred x label is in the span to the next mark.
    @Test func axisLabelsTakeAnchors() {
        func options(_ label: AxisValueLabel) -> _ChartPainter.LabelOptions {
            var axis = _AxisConfiguration()
            axis.marks = [AxisMarks { label }]
            return _ChartPainter.labelOptions(axis)
        }
        let inside = options(AxisValueLabel(anchor: .bottomTrailing))
        #expect(inside.inside && inside.preset == .automatic && _ChartPainter.xLabelBlock(inside, labelHeight: 14, longest: 0) == 20)
        #expect(options(AxisValueLabel(anchor: .topLeading)).below && !options(AxisValueLabel(anchor: .center)).below)
        #expect(options(AxisValueLabel(centered: true)).centered && !options(AxisValueLabel()).centered)
    }

    /// Inset marks on a band x axis keep the labels' room off each band's start
    /// (`charts/band-label-options`); a band axis does not lower the plot.
    @Test func insetMarksOnABandAxisTakeTheLabelsRoom() {
        var configuration = _ChartConfiguration()
        configuration.xAxis.marks = [AxisMarks(preset: .inset)]
        configuration.yAxis.visibility = .hidden
        var model = _ChartModel(records: records {
            BarMark(x: .value("X", "Alpha"), y: .value("Y", 1))
            BarMark(x: .value("X", "Beta"), y: .value("Y", 2))
        }, configuration: configuration)
        let geometry = _ChartPainter.geometry(finishing: &model, configuration: configuration, size: CGSize(width: 160, height: 100), labelHeight: 14, labelWidth: { CGFloat($0.count) * 6 })
        #expect(geometry.xInsideBlock == 34)
        #expect(geometry.plot == CGRect(x: 0, y: 0, width: 160, height: 100))
    }

    /// A turned y label's column is its line's room and 2 pt, and the spacing: 20 on a Mac, 21 on
    /// an iPhone (`charts/label-options`, `ios/charts/label-options`); no preset lowers the plot.
    @Test(arguments: [(CGFloat(14), CGFloat(20)), (15, 21)]) func turnedLabelsColumn(room: CGFloat, column: CGFloat) {
        var configuration = _ChartConfiguration()
        configuration.xAxis.visibility = .hidden
        configuration.yAxis.marks = [AxisMarks { AxisGridLine(); AxisValueLabel(orientation: .vertical) }]
        var model = _ChartModel(records: records { LineMark(x: .value("X", 0), y: .value("Y", 0)); LineMark(x: .value("X", 1), y: .value("Y", 100)) }, configuration: configuration)
        let geometry = _ChartPainter.geometry(finishing: &model, configuration: configuration, size: CGSize(width: 160, height: 100), labelHeight: room, labelWidth: { CGFloat($0.count) * 6 })
        #expect(geometry.plot == CGRect(x: 0, y: 0, width: 160 - column, height: 100), "\(geometry.plot)")
    }

    /// A Mac moves a chart until its topmost y label starts on a pixel: extended marks' first
    /// label is 12 pt over the line for 75, whose plot is the height less 20.
    @Test(arguments: [(CGFloat(97), CGFloat(0.25)), (104, 0), (97.5, 0.125), (98.3, -0.075)]) func theTopmostLabelStandsOnAPixel(height: CGFloat, down: CGFloat) {
        let (_, commands) = render(Chart {
            LineMark(x: .value("X", 0), y: .value("Y", 0))
            LineMark(x: .value("X", 1), y: .value("Y", 100))
        }.chartYAxis { AxisMarks(preset: .extended) }, size: CGSize(width: 160, height: height))
        let tops = commands.compactMap { command -> CGFloat? in
            if case .strokePath(let path, _, _) = command, path.boundingRect.height == 0 { return path.boundingRect.minY }
            return nil
        }
        #expect(tops.min().map { abs($0 - down) < 0.001 } == true, "\(tops)")
    }

    /// A dodged bar's size within its share of the room (`charts/dodge-forms`).
    @Test func dodgedBarsTakeSizesOfTheirOwn() {
        let share: CGFloat = 56.0 / 3
        #expect(abs(_ChartPainter.dodgedSize(nil, share: share, nominal: true) - share * 0.7) < 0.001)
        #expect(_ChartPainter.dodgedSize(.fixed(8), share: share, nominal: true) == 8)
        #expect(abs(_ChartPainter.dodgedSize(.ratio(0.5), share: share, nominal: true) - share / 2) < 0.001)
        #expect(abs(_ChartPainter.dodgedSize(.inset(3), share: share, nominal: true) - (share - 6)) < 0.001)
        // On a continuous axis a ratio and an inset are of the share too (`charts/dodge-spans`).
        #expect(_ChartPainter.dodgedSize(.ratio(0.5), share: 10, nominal: false) == 5)
        #expect(_ChartPainter.dodgedSize(.inset(2), share: 10, nominal: false) == 6)
    }

    /// `charts/dodge-spans`: a span on a continuous axis is the room about the value (24 pt
    /// holds two 8.4 pt bars 12 pt apart), and dodged rules and lines are moved to the
    /// middles of their shares, where a line that only has a series is not. The bars stand 0.2 pt
    /// after 80: a Mac puts the first one's edge, at -10.2, on a pixel (`numbersSpan`).
    @Test func dodgesReachContinuousAxesRulesAndLines() {
        let blue = Color(red: 0, green: 0, blue: 1), green = Color(red: 0, green: 1, blue: 0)
        let (_, spanned) = render(Chart {
            ForEach(0..<3, id: \.self) { index in
                BarMark(x: .value("X", Double(index)), y: .value("Y", 2)).foregroundStyle(blue).position(by: .value("Kind", "a"), span: .fixed(24))
                BarMark(x: .value("X", Double(index)), y: .value("Y", 1)).foregroundStyle(green).position(by: .value("Kind", "b"), span: .fixed(24))
            }
        }.chartXAxis(.hidden).chartYAxis(.hidden).chartLegend(.hidden), size: CGSize(width: 160, height: 100))
        let bars = spanned.compactMap { command -> CGRect? in
            if case .fillPath(let path, _, _) = command { return path.boundingRect }
            return nil
        }.filter { $0.width < 30 }
        #expect(bars.count == 6, "\(bars)")
        if bars.count == 6 {
            #expect(abs(bars[2].width - 8.4) < 0.01 && abs(bars[3].midX - bars[2].midX - 12) < 0.01 && abs((bars[2].midX + bars[3].midX) / 2 - 80.2) < 0.01, "\(bars)")
        }
        func lines(positioned: Bool) -> [CGRect] {
            let (_, commands) = render(Chart {
                ForEach(0..<3, id: \.self) { index in
                    if positioned {
                        LineMark(x: .value("X", "K\(index)"), y: .value("Y", index), series: .value("S", "a")).position(by: .value("Kind", "a"))
                        LineMark(x: .value("X", "K\(index)"), y: .value("Y", 1), series: .value("S", "b")).position(by: .value("Kind", "b"))
                    } else {
                        LineMark(x: .value("X", "K\(index)"), y: .value("Y", index), series: .value("S", "a"))
                        LineMark(x: .value("X", "K\(index)"), y: .value("Y", 1), series: .value("S", "b"))
                    }
                }
            }.chartXAxis(.hidden).chartYAxis(.hidden).chartLegend(.hidden), size: CGSize(width: 160, height: 100))
            return commands.compactMap { command -> CGRect? in
                if case .strokePath(let path, _, _) = command { return path.boundingRect }
                return nil
            }
        }
        let plain = lines(positioned: false), moved = lines(positioned: true)
        #expect(plain.count == 2 && moved.count == 2, "\(plain) \(moved)")
        if plain.count == 2, moved.count == 2 {
            // Bands of 53.33 pt: the shares are 18.67 pt, so the lines are 9.33 pt either side.
            #expect(abs(plain[0].minX - plain[1].minX) < 0.01, "\(plain)")
            #expect(abs(moved[1].minX - moved[0].minX - 56.0 / 3) < 0.01 && abs(moved[0].minX - (plain[0].minX - 28.0 / 3)) < 0.01, "\(moved) \(plain)")
        }
    }

    /// A band's label keeps to its band, cut short with an ellipsis (`charts/band-labels`).
    @Test func aBandsLabelKeepsToItsBand() {
        func labels(width: CGFloat) -> [String] {
            let runtime = Runtime()
            runtime.textEngine = SixPointTextEngine()
            runtime.mount(Chart {
                ForEach(["Wednesday", "Thursday", "Saturday"], id: \.self) { name in BarMark(x: .value("X", name), y: .value("Y", 1)) }
            }.chartYAxis(.hidden))
            runtime.layout(in: CGSize(width: width, height: 100))
            let commands = runtime.render(scale: 2).commands
            return drawn(commands).filter { !$0.isEmpty && !$0.allSatisfy(\.isNumber) }
        }
        #expect(labels(width: 400) == ["Wednesday", "Thursday", "Saturday"])
        // Bands of 30 pt less 2 have room for four characters: three and the ellipsis, which is
        // drawn by itself.
        #expect(labels(width: 90) == ["Wed", "…", "Thu", "…", "Sat", "…"], "\(labels(width: 90))")
        // Where the ellipsis has no room (5 pt) the name is drawn whole, clipped to the band.
        #expect(labels(width: 21) == ["Wednesday", "Thursday", "Saturday"], "\(labels(width: 21))")
    }

    /// A bar by itself is filled inside a clip when it is no thicker than three times its corner
    /// radius, whichever way it runs (probed on macOS 27.0.1 and iOS 27.2).
    @Test func thinBarsAreFilledInsideAClip() {
        func clips(_ thickness: CGFloat, radius: CGFloat? = nil, sideways: Bool, phone: Bool = false) -> Bool {
            var environment = EnvironmentValues()
            if phone { environment.platformProfile = .iOS }
            let runtime = Runtime(environment: environment)
            runtime.textEngine = MetricsTextEngine()
            let bar = sideways ? BarMark(x: .value("X", 3), y: .value("Y", "a"), height: .fixed(thickness)) : BarMark(x: .value("X", "a"), y: .value("Y", 3), width: .fixed(thickness))
            runtime.mount(Chart { if let radius { bar.cornerRadius(radius) } else { bar } }.chartXAxis(.hidden).chartYAxis(.hidden))
            runtime.layout(in: CGSize(width: 100, height: 100))
            return runtime.render(scale: 2).commands.contains { $0.description.hasPrefix("clip") }
        }
        for sideways in [false, true] {
            for phone in [false, true] {
                #expect(clips(5.9, sideways: sideways, phone: phone) && clips(6, sideways: sideways, phone: phone) && !clips(6.1, sideways: sideways, phone: phone))
                #expect(clips(14.8, radius: 5, sideways: sideways, phone: phone) && !clips(15.2, radius: 5, sideways: sideways, phone: phone))
                #expect(!clips(2, radius: 0, sideways: sideways, phone: phone))
            }
        }
    }

    /// A span given with `position(by:)` is the room the dodged bars share in their band
    /// (`charts/mark-odds`): 30 pt holds two 10.5 pt bars 15 pt apart.
    @Test func dodgedBarsShareTheSpanGiven() {
        func bars(_ span: MarkDimension) -> [CGRect] {
            let (_, commands) = render(Chart {
                ForEach(0..<3, id: \.self) { index in
                    BarMark(x: .value("X", "K\(index)"), y: .value("Y", 2)).foregroundStyle(Color(red: 0, green: 0, blue: 1)).position(by: .value("Kind", "a"), span: span)
                    BarMark(x: .value("X", "K\(index)"), y: .value("Y", 1)).foregroundStyle(Color(red: 0, green: 1, blue: 0)).position(by: .value("Kind", "b"), span: span)
                }
            }.chartXAxis(.hidden).chartYAxis(.hidden).chartLegend(.hidden), size: CGSize(width: 180, height: 100))
            return commands.compactMap { command -> CGRect? in
                if case .fillPath(let path, _, _) = command { return path.boundingRect }
                return nil
            }.filter { $0.width < 30 }
        }
        let fixed = bars(.fixed(30)), half = bars(.ratio(0.5)), inset = bars(.inset(10))
        #expect(fixed.count == 6 && half.count == 6 && inset.count == 6, "\(fixed) \(half) \(inset)")
        guard fixed.count == 6, half.count == 6, inset.count == 6 else { return }
        // The first band is 0...60: the span sits in its middle.
        #expect(abs(fixed[0].width - 10.5) < 0.01 && abs(fixed[1].midX - fixed[0].midX - 15) < 0.01 && abs((fixed[0].midX + fixed[1].midX) / 2 - 30) < 0.01, "\(fixed)")
        #expect(abs(half[0].width - 10.5) < 0.01 && abs(half[1].midX - half[0].midX - 15) < 0.01, "\(half)")
        #expect(abs(inset[0].width - 14) < 0.01 && abs(inset[1].midX - inset[0].midX - 20) < 0.01, "\(inset)")
    }

    /// The calendar the date tests make and read their dates in, whatever the host's is:
    /// Gregorian, weeks from Sunday unless a test asks otherwise, in the host's time zone
    /// (labels are written in the system's zone, as Swift Charts writes them).
    static func fixedCalendar(firstWeekday: Int = 1) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone.current
        calendar.firstWeekday = firstWeekday
        return calendar
    }

    @Test func dateAxisForms() {
        func date(_ y: Int, _ mo: Int, _ d: Int, _ h: Int = 0, _ mi: Int = 0, _ s: Int = 0) -> Date {
            Self.fixedCalendar().date(from: DateComponents(year: y, month: mo, day: d, hour: h, minute: mi, second: s))!
        }
        func labels(_ from: Date, _ to: Date, marks: [AxisMarks]? = nil, firstWeekday: Int? = nil) -> [String] {
            let model = _ChartModel(records: records {
                LineMark(x: .value("When", from), y: .value("Y", 1))
                LineMark(x: .value("When", to), y: .value("Y", 2))
            }, configuration: _ChartConfiguration(), calendar: Self.fixedCalendar(firstWeekday: firstWeekday ?? 1))
            var x = model.x
            _ChartModel.finish(&x, length: 257, marks: marks, fixedDomain: false)
            return x.ticks.map(\.label)
        }
        let space = "\u{202F}"
        #expect(labels(date(2026, 1, 6, 7), date(2026, 1, 6, 7, 20)) == ["7:00", "7:05", "7:10", "7:15", "7:20"].map { $0 + space + "AM" })
        #expect(labels(date(2026, 1, 6, 7, 0, 5), date(2026, 1, 6, 7, 0, 45)) == ["7:00:05", "7:00:20", "7:00:35"].map { $0 + space + "AM" })
        #expect(labels(date(2025, 12, 18), date(2026, 1, 12)) == ["Dec 21, 2025", "Dec 28, 2025", "Jan 4, 2026", "Jan 11, 2026"])
        #expect(labels(date(2025, 11, 10), date(2026, 3, 5), marks: [AxisMarks(values: .stride(by: .month))]) == ["Dec 2025", "Jan 2026", "Feb 2026", "Mar 2026"])
        #expect(labels(date(2026, 1, 6), date(2026, 1, 18)) == ["Jan 11", "Jan 18"])
        // The weeks are the scale's calendar's, not the host's: the environment's in a view
        // (`charts/week-calendar`), and outside one a calendar starting on Sunday.
        #expect(labels(date(2025, 12, 18), date(2026, 1, 12), firstWeekday: 2) == ["Dec 22, 2025", "Dec 29, 2025", "Jan 5, 2026", "Jan 12, 2026"])
        #expect(labels(date(2025, 12, 18), date(2026, 1, 12), firstWeekday: 7) == ["Dec 20, 2025", "Dec 27, 2025", "Jan 3, 2026", "Jan 10, 2026"])
        #expect(labels(date(2025, 12, 18), date(2026, 1, 12), firstWeekday: 1) == ["Dec 21, 2025", "Dec 28, 2025", "Jan 4, 2026", "Jan 11, 2026"])

        let bars = _ChartModel(records: records {
            BarMark(x: .value("When", date(2025, 12, 1), unit: .month), y: .value("Y", 2))
            BarMark(x: .value("When", date(2026, 2, 1), unit: .month), y: .value("Y", 4))
        }, configuration: _ChartConfiguration(), calendar: Self.fixedCalendar())
        // Each month is a place of its own (the bars do not stack), and the axis runs to the
        // end of the last one.
        #expect(bars.y.domain.upperBound == 4)
        #expect(bars.x.domain == date(2025, 12, 1).timeIntervalSinceReferenceDate...date(2026, 3, 1).timeIntervalSinceReferenceDate)

        let down = _ChartModel(records: records {
            LineMark(x: .value("X", 1), y: .value("When", date(2024, 1, 1)))
            LineMark(x: .value("X", 2), y: .value("When", date(2027, 1, 1)))
        }, configuration: _ChartConfiguration(), calendar: Self.fixedCalendar())
        #expect(down.y.fraction(of: .date(date(2024, 1, 1))) == 1 && down.y.fraction(of: .date(date(2027, 1, 1))) == 0)
    }

    /// `charts/axis-value-forms`: a stride's decimal places, and a log domain without a power
    /// of ten.
    @Test func strideLabelsAndLogDomainsInsideADecade() {
        func labels(_ values: [Double], marks: [AxisMarks]?, configuration: _ChartConfiguration = _ChartConfiguration(), fixed: Bool = false) -> [String] {
            let model = _ChartModel(records: records {
                ForEach(Array(values.enumerated()), id: \.offset) { entry in
                    LineMark(x: .value("X", Double(entry.offset)), y: .value("Y", entry.element))
                }
            }, configuration: configuration)
            var y = model.y
            _ChartModel.finish(&y, length: 80, marks: marks, fixedDomain: fixed)
            return y.ticks.map(\.label)
        }
        #expect(labels([0.5, 2, 1.25, 1.75], marks: [AxisMarks(values: .stride(by: 0.5))]) == ["0", "0.5", "1.0", "1.5", "2.0"])
        #expect(labels([1, 9, 4, 7], marks: [AxisMarks(values: .stride(by: 2.5))]) == ["0", "2", "5", "8", "10"])
        var log = _ChartConfiguration()
        log.yDomain = .numbers(20...80)
        log.yScaleType = .log
        #expect(labels([20, 30, 50, 80], marks: nil, configuration: log, fixed: true).isEmpty)
    }

    @Test func niceDomainsAndBands() {
        #expect(_ChartModel.niceStep(22.5) == 25 && _ChartModel.niceStep(18) == 20 && _ChartModel.niceStep(0.3) == 0.5 && _ChartModel.niceStep(120) == 200)
        let model = _ChartModel(records: records {
            ForEach(Self.sales) { sale in BarMark(x: .value("Month", sale.month), y: .value("Sales", sale.amount)) }
        }, configuration: _ChartConfiguration())
        var y = model.y
        _ChartModel.finish(&y, length: 188, marks: nil, fixedDomain: false)
        // 0...90 with four intervals: a 25 step up to 100, five ticks.
        #expect(y.domain == 0...100 && y.ticks.map(\.label) == ["0", "25", "50", "75", "100"])
        #expect(model.x.isNominal && model.x.categories == ["Jan", "Feb", "Mar"])
        #expect(model.x.fraction(of: .category("Feb")) == 0.5 && model.x.band(of: .category("Jan")) == 0...(1.0 / 3))
        // A y band runs top to bottom.
        let horizontal = _ChartModel(records: records {
            ForEach(Self.sales) { sale in BarMark(x: .value("Sales", sale.amount), y: .value("Month", sale.month)) }
        }, configuration: _ChartConfiguration())
        #expect(horizontal.y.isNominal && horizontal.y.fraction(of: .category("Jan")).map { abs($0 - 5.0 / 6) < 1e-9 } == true)
        // Lines include zero too; a fixed domain is kept.
        var configuration = _ChartConfiguration()
        configuration.yDomain = .numbers(10...50)
        let fixed = _ChartModel(records: records {
            ForEach(Self.stores) { sale in LineMark(x: .value("Month", sale.month), y: .value("Sales", sale.amount)) }
        }, configuration: configuration)
        var fy = fixed.y
        _ChartModel.finish(&fy, length: 100, marks: nil, fixedDomain: true)
        #expect(fy.domain == 10...50 && fy.ticks.map(\.label) == ["10", "20", "30", "40", "50"])
    }

    /// The automatic axis values as measured on Swift Charts (macOS 27.0.1): the step whose
    /// count of marks is nearest four, or the count asked for; more marks on a tie.
    @Test func automaticValuesTakeTheStepNearestTheWantedCount() {
        func marks(_ domain: ClosedRange<Double>, count: Int? = nil, fixed: Bool = false, length: CGFloat = 160) -> String {
            var scale = _Scale(); scale.domain = domain
            _ChartModel.finish(&scale, length: length, marks: count.map { [AxisMarks(values: .automatic(desiredCount: $0))] }, fixedDomain: fixed)
            return scale.ticks.map(\.label).joined(separator: " ")
        }
        // The data's own domain, rounded out to the step.
        #expect(marks(0...1) == "0 0.5 1.0" && marks(0...2) == "0 0.5 1.0 1.5 2.0" && marks(0...4) == "0 1 2 3 4")
        #expect(marks(0...5) == "0 2 4 6" && marks(0...7) == "0 2 4 6 8" && marks(0...10) == "0 5 10")
        #expect(marks(0...12) == "0 5 10 15" && marks(0...20) == "0 5 10 15 20" && marks(0...37) == "0 10 20 30 40")
        #expect(marks(0...45) == "0 20 40 60" && marks(0...50) == "0 20 40 60" && marks(0...71) == "0 25 50 75")
        #expect(marks(0...80) == "0 20 40 60 80" && marks(0...90) == "0 25 50 75 100" && marks(0...150) == "0 50 100 150")
        #expect(marks(0...0.71) == "0 0.2 0.4 0.6 0.8" && marks(0...710) == "0 250 500 750" && marks(0...0.9) == "0 0.5 1.0")
        #expect(marks(-30...55) == "-50 0 50 100" && marks(-37.5...37.5) == "-40 -20 0 20 40" && marks(-100...300) == "-200 0 200 400")
        // The axis's length plays no part.
        #expect(marks(0...50, length: 60) == "0 20 40 60" && marks(0...50, length: 660) == "0 20 40 60")
        // A fixed domain is marked inside.
        #expect(marks(0...10, fixed: true) == "0 5 10" && marks(0...50, fixed: true) == "0 20 40" && marks(0...45, fixed: true) == "0 10 20 30 40")
        #expect(marks(0...71, fixed: true) == "0 20 40 60" && marks(0...9, fixed: true) == "0 2 4 6 8" && marks(3...97, fixed: true) == "20 40 60 80")
        #expect(marks(51...62, fixed: true) == "52 54 56 58 60 62" && marks(0...12, fixed: true) == "0 5 10")
        // A count asked for.
        #expect(marks(0...50, count: 2) == "0 50" && marks(0...50, count: 3) == "0 25 50" && marks(0...50, count: 5) == "0 10 20 30 40 50")
        #expect(marks(0...71, count: 2) == "0 100" && marks(0...71, count: 3) == "0 50 100" && marks(0...71, count: 6) == "0 20 40 60 80")
        #expect(marks(0...71, count: 8) == "0 10 20 30 40 50 60 70 80" && marks(0...10, count: 5) == "0 2 4 6 8 10" && marks(0...10, count: 12) == "0 1 2 3 4 5 6 7 8 9 10")
        #expect(marks(0...71, count: 3, fixed: true) == "0 25 50" && marks(0...71, count: 6, fixed: true) == "0 10 20 30 40 50 60 70")
    }

    /// Whole-number data (`Int`) is never marked between its values, and stacks without a
    /// series (`charts/int-axis`).
    @Test func wholeNumberDataIsMarkedAtWholeNumbers() {
        func marks(_ model: _ChartModel, x: Bool = false, count: Int? = nil) -> String {
            var scale = x ? model.x : model.y
            _ChartModel.finish(&scale, length: 160, marks: count.map { [AxisMarks(values: .automatic(desiredCount: $0))] }, fixedDomain: false)
            return scale.ticks.map(\.label).joined(separator: " ")
        }
        func span(_ high: Int) -> _ChartModel {
            _ChartModel(records: records {
                PointMark(x: .value("X", 0), y: .value("Y", 0))
                PointMark(x: .value("X", high), y: .value("Y", high))
            }, configuration: _ChartConfiguration())
        }
        #expect(marks(span(1)) == "0 1" && marks(span(2)) == "0 1 2" && marks(span(3)) == "0 1 2 3" && marks(span(2), x: true) == "0 1 2")
        #expect(marks(span(2), count: 8) == "0 1 2" && marks(span(50)) == "0 20 40 60")
        // A `Double` axis beside an `Int` one keeps its halves.
        let mixed = _ChartModel(records: records {
            PointMark(x: .value("X", 0.0), y: .value("Y", 0))
            PointMark(x: .value("X", 1.0), y: .value("Y", 1))
        }, configuration: _ChartConfiguration())
        #expect(marks(mixed, x: true) == "0 0.5 1.0" && marks(mixed) == "0 1")
        // Bars at one position stack without a series.
        let stacked = _ChartModel(records: records {
            BarMark(x: .value("X", "a"), y: .value("Y", 1))
            BarMark(x: .value("X", "a"), y: .value("Y", 1))
            BarMark(x: .value("X", "b"), y: .value("Y", 1))
        }, configuration: _ChartConfiguration())
        #expect(marks(stacked) == "0 1 2")
        #expect(stacked.records.map { $0.yEnd?.number } == [1, 2, nil])
    }

    @Test func temporalScale() {
        var components = DateComponents()
        components.year = 2026; components.month = 1; components.day = 15
        let calendar = Self.fixedCalendar()
        let jan = calendar.date(from: components)!
        components.month = 4
        let apr = calendar.date(from: components)!
        let model = _ChartModel(records: records {
            LineMark(x: .value("Day", jan), y: .value("v", 1))
            LineMark(x: .value("Day", apr), y: .value("v", 2))
        }, configuration: _ChartConfiguration(), calendar: calendar)
        var x = model.x
        _ChartModel.finish(&x, length: 300, marks: nil, fixedDomain: false)
        #expect(x.kind == .temporal && x.ticks.map(\.label) == ["Feb", "Mar", "Apr"])
        #expect(x.fraction(of: .date(jan)) == 0 && x.fraction(of: .date(apr)) == 1)
    }

    /// A centred step meets the middle between two x values and goes on from there: where x
    /// turns back there is no run out to the point and back. An area across x keeps its
    /// steps along x where its curves are exchanged (`charts/across-forms`).
    @Test func centredStepsHaveNoSpurs() {
        let path = _interpolated([CGPoint(x: 0, y: 0), CGPoint(x: 4, y: 1), CGPoint(x: 2, y: 2)], method: .stepCenter)
        #expect(path.boundingRect.maxX == 3, "\(path.boundingRect)")
        let forward = _interpolated([CGPoint(x: 0, y: 0), CGPoint(x: 4, y: 1)], method: .stepCenter)
        #expect(forward.boundingRect == CGRect(x: 0, y: 0, width: 4, height: 1))
    }

    /// Date axes as measured on Swift Charts (`charts/date-axis`): the stride whose count of
    /// marks is nearest four, from the start of the unit holding the domain's start.
    /// `charts/area-forms`: a stacked area's lower edge is the curve of the area under it, not
    /// straight lines between its points.
    @Test func anAreasLowerEdgeIsTheSameKindOfCurve() {
        let upper = [CGPoint(x: 0, y: 10), CGPoint(x: 10, y: 0), CGPoint(x: 20, y: 10)]
        let lower = [CGPoint(x: 0, y: 40), CGPoint(x: 10, y: 20), CGPoint(x: 20, y: 40)]
        func area(_ method: InterpolationMethod, back: InterpolationMethod) -> Path {
            var path = _interpolated(upper, method: method)
            _interpolate(lower.reversed(), method: back, into: &path, continuing: true)
            path.closeSubpath()
            return path
        }
        // Steps at the middle of each span: just above the lower points' line at x = 4 the
        // stepped edge is still at 40, so the point is inside; a straight edge is at 32 there.
        let stepped = area(.stepCenter, back: .stepCenter)
        #expect(stepped.contains(CGPoint(x: 4, y: 36)))
        var straight = _interpolated(upper, method: .stepCenter)
        for p in lower.reversed() { straight.addLine(to: p) }
        straight.closeSubpath()
        #expect(!straight.contains(CGPoint(x: 4, y: 36)))
        // Walked back, a step at a span's start is one at its end: the edge under x = 2 is
        // the first point's 40 for stepEnd going forward.
        #expect(area(.stepEnd, back: .stepStart).contains(CGPoint(x: 8, y: 38)))
        #expect(!area(.stepStart, back: .stepEnd).contains(CGPoint(x: 8, y: 38)))
        // A curve walked back is the curve walked forward.
        let forward = _interpolated(lower, method: .monotone).boundingRect, backward = _interpolated(lower.reversed(), method: .monotone).boundingRect
        #expect(abs(forward.minY - backward.minY) < 1e-9 && abs(forward.maxY - backward.maxY) < 1e-9)
    }

    @Test func interpolationMethodsAreTheirOwnCurves() {
        let points = [CGPoint(x: 0, y: 50), CGPoint(x: 10, y: 10), CGPoint(x: 20, y: 40), CGPoint(x: 40, y: 40), CGPoint(x: 50, y: 0), CGPoint(x: 80, y: 55), CGPoint(x: 90, y: 30)]
        // Monotone never leaves the points' range, and is flat between equal neighbours.
        let monotone = _interpolated(points, method: .monotone).boundingRect
        #expect(monotone.minY >= -1e-9 && monotone.maxY <= 55 + 1e-9)
        let flat = _interpolated(Array(points[2...3]) + [CGPoint(x: 60, y: 40)], method: .monotone).boundingRect
        #expect(flat.height < 1e-9)
        // The cardinal spline overshoots past the centripetal Catmull-Rom one.
        let cardinal = _interpolated(points, method: .cardinal).boundingRect
        let catmullRom = _interpolated(points, method: .catmullRom).boundingRect
        #expect(cardinal.maxY > catmullRom.maxY && catmullRom.maxY > 55)
        // Tension 1 is the straight line.
        #expect(_interpolated(points, method: .cardinal(tension: 1)).boundingRect == _interpolated(points, method: .linear).boundingRect)
        // Alpha 0 is the cardinal spline of tension 0.
        let uniform = _interpolated(points, method: .catmullRom(alpha: 0)).boundingRect
        #expect(abs(uniform.minY - cardinal.minY) < 1e-6 && abs(uniform.maxY - cardinal.maxY) < 1e-6)
        // The end spans have no tangent at the ends: a first span between equal neighbours of
        // a third point above leaves its first point flat.
        let ends = _interpolated([CGPoint(x: 0, y: 0), CGPoint(x: 10, y: 10), CGPoint(x: 20, y: 0)], method: .cardinal)
        #expect(ends.boundingRect.maxY < 10.4 && ends.boundingRect.minY > -1e-9)
        #expect(InterpolationMethod.catmullRom(alpha: 0.5) == .catmullRom && InterpolationMethod.cardinal(tension: 0) == .cardinal)
        // Two points are a straight line by any of them.
        for method in [InterpolationMethod.monotone, .catmullRom, .cardinal] {
            let line = _interpolated([CGPoint(x: 0, y: 0), CGPoint(x: 10, y: 10)], method: method)
            #expect(line.boundingRect == CGRect(x: 0, y: 0, width: 10, height: 10))
        }
    }

    @Test func aSidewaysBarUnderItsLabelKeepsSeventyPercentOfWhatIsLeft() {
        func bar(chartHeight: CGFloat) -> (CGFloat, CGFloat)? {
            let configuration = _ChartConfiguration()
            var model = _ChartModel(records: records {
                BarMark(x: .value("Sales", 30), y: .value("Month", "Jan"))
                BarMark(x: .value("Sales", 55), y: .value("Month", "Feb"))
                BarMark(x: .value("Sales", 80), y: .value("Month", "Mar"))
            }, configuration: configuration)
            let geometry = _ChartPainter.geometry(finishing: &model, configuration: configuration, size: CGSize(width: 304, height: chartHeight), labelHeight: 12, labelWidth: { _ in 20 })
            let plot = geometry.plot
            guard let extent = geometry.bandExtent(model.y, along: -plot.height, start: plot.maxY, value: .category("Jan"), dimension: nil, inside: geometry.yLabelsInside, records: model.records, axis: .vertical) else { return nil }
            let band = plot.height / 3
            return (min(extent.0, extent.1) - plot.minY, abs(extent.1 - extent.0) / max(abs(band - _ChartGeometry.insideLabelBlock), 0.001))
        }
        // Room under the label: the bar is 70 % of it, centred in it.
        if let roomy = bar(chartHeight: 140) { #expect(abs(roomy.1 - 0.7) < 1e-6 && roomy.0 > _ChartGeometry.insideLabelBlock) }
        // A band shorter than the label's block: 70 % of the overshoot, centred past the band.
        if let tight = bar(chartHeight: 70) { #expect(abs(tight.1 - 0.7) < 1e-6 && tight.0 < _ChartGeometry.insideLabelBlock && tight.0 > 10) }
        #expect(bar(chartHeight: 140) != nil && bar(chartHeight: 70) != nil)
    }

    /// `charts/mark-forms`: with the y axis hidden no label sits in a band, so a sideways bar
    /// is 70 % of its whole band however short the band is (ours kept the label's block and
    /// drew hairlines).
    @Test func aSidewaysBarWithoutLabelsFillsItsBand() {
        var configuration = _ChartConfiguration()
        configuration.yAxis.visibility = .hidden
        var model = _ChartModel(records: records {
            BarMark(xStart: .value("Start", 1), xEnd: .value("End", 4), y: .value("Row", "a"))
            BarMark(xStart: .value("Start", 2), xEnd: .value("End", 5), y: .value("Row", "b"))
            BarMark(xStart: .value("Start", 0), xEnd: .value("End", 3), y: .value("Row", "c"))
        }, configuration: configuration)
        let geometry = _ChartPainter.geometry(finishing: &model, configuration: configuration, size: CGSize(width: 176, height: 45), labelHeight: 12, labelWidth: { _ in 20 })
        #expect(!geometry.yLabelsInside)
        let plot = geometry.plot
        let extent = geometry.bandExtent(model.y, along: -plot.height, start: plot.maxY, value: .category("a"), dimension: nil, inside: geometry.yLabelsInside, records: model.records, axis: .vertical)
        let band = plot.height / 3
        #expect(extent.map { abs(abs($0.1 - $0.0) - band * 0.7) < 1e-6 } == true)
    }

    @Test func aHiddenAxisKeepsItsDataDomain() {
        func domain(hidden: Bool) -> ClosedRange<Double> {
            var configuration = _ChartConfiguration()
            if hidden { configuration.xAxis.visibility = .hidden }
            var model = _ChartModel(records: records {
                LineMark(x: .value("X", 1), y: .value("Y", 1))
                LineMark(x: .value("X", 9), y: .value("Y", 2))
            }, configuration: configuration)
            _ = _ChartPainter.geometry(finishing: &model, configuration: configuration, size: CGSize(width: 200, height: 100), labelHeight: 12, labelWidth: { _ in 20 })
            return model.x.domain
        }
        #expect(domain(hidden: false) == 0...10)
        #expect(domain(hidden: true) == 0...9)
    }

    @Test func dateAxesPickTheirStrideBySpan() {
        func labels(_ from: (Int, Int, Int, Int), _ to: (Int, Int, Int, Int)) -> [String] {
            let calendar = Self.fixedCalendar()
            let start = calendar.date(from: DateComponents(year: from.0, month: from.1, day: from.2, hour: from.3))!
            let end = calendar.date(from: DateComponents(year: to.0, month: to.1, day: to.2, hour: to.3))!
            let model = _ChartModel(records: records {
                LineMark(x: .value("When", start), y: .value("v", 1))
                LineMark(x: .value("When", end), y: .value("v", 2))
            }, configuration: _ChartConfiguration(), calendar: calendar)
            var x = model.x
            _ChartModel.finish(&x, length: 257, marks: nil, fixedDomain: false)
            return x.ticks.map(\.label)
        }
        #expect(labels((2023, 12, 20, 0), (2027, 1, 10, 0)) == ["2024", "2025", "2026", "2027"])
        #expect(labels((2012, 5, 1, 0), (2026, 5, 1, 0)) == ["2017", "2022"])
        #expect(labels((2025, 11, 10, 0), (2026, 7, 20, 0)) == ["Jan", "Mar", "May", "Jul"])
        #expect(labels((2026, 1, 6, 7), (2026, 1, 9, 7)) == ["Jan 7", "Jan 8", "Jan 9"])
        #expect(labels((2026, 1, 6, 7), (2026, 1, 7, 13)) == ["7\u{202F}AM", "7\u{202F}PM", "7\u{202F}AM"])
        #expect(labels((2026, 1, 6, 7), (2026, 1, 6, 12)).count == 6)
        // Weeks start on the calendar's first weekday.
        #expect(labels((2026, 1, 6, 0), (2026, 2, 17, 0)) == ["Jan 18", "Feb 1", "Feb 15"])
        #expect(labels((2026, 1, 6, 0), (2026, 1, 18, 0)) == ["Jan 11", "Jan 18"])
    }

    /// `MarkStackingMethod` as Swift Charts applies it (measured, `charts/stacking`): shares out
    /// of 100, a stack centred on zero, and marks left at zero; a stack's outer ends are the
    /// ones its bars round.
    @Test func stackingMethods() {
        func model(_ stacking: MarkStackingMethod) -> _ChartModel {
            _ChartModel(records: records {
                ForEach(Self.sales + Self.stores) { sale in
                    BarMark(x: .value("Month", sale.month), y: .value("Sales", sale.amount), stacking: stacking)
                        .foregroundStyle(by: .value("Kind", sale.kind))
                }
            }, configuration: _ChartConfiguration())
        }
        // Jan: 42 online, then 30 in store.
        let normalized = model(.normalized)
        #expect(normalized.records[0].yStart == .number(0))
        #expect(abs((normalized.records[0].yEnd?.number ?? 0) - 42.0 / 72 * 100) < 1e-9)
        // Every stack ends at exactly 100, so the domain stops there.
        #expect(normalized.records[3].yEnd == .number(100) && normalized.records[4].yEnd == .number(100) && normalized.records[5].yEnd == .number(100))
        #expect(normalized.y.domain.upperBound == 100)
        let centred = model(.center)
        #expect(centred.records[0].yStart == .number(-36) && centred.records[0].yEnd == .number(6))
        #expect(centred.records[3].yStart == .number(6) && centred.records[3].yEnd == .number(36))
        #expect(centred.records[0].roundsStart && !centred.records[0].roundsEnd)
        #expect(!centred.records[3].roundsStart && centred.records[3].roundsEnd)
        let unstacked = model(.unstacked)
        #expect(unstacked.records[3].yStart == nil && unstacked.records[3].roundsEnd && unstacked.records[0].roundsEnd)
        #expect(unstacked.y.domain.upperBound == 90)
        let standard = model(.standard)
        #expect(!standard.records[0].roundsEnd && standard.records[3].roundsEnd && !standard.records[3].roundsStart)
        // The marks the pass placed are known as stacked; a bar between two given values is
        // not, and rounds all four corners under `cornerRadius` (`charts/bar-corners`).
        #expect(standard.records[0].stacked && standard.records[3].stacked && !unstacked.records[0].stacked)
        // Marks that share a stack know it; a bar alone in its stack does not.
        #expect(standard.records[0].sharesStack && standard.records[3].sharesStack && centred.records[0].sharesStack)
        let alone = _ChartModel(records: records {
            BarMark(x: .value("X", "a"), y: .value("Y", 3))
            BarMark(x: .value("X", "b"), y: .value("Y", 2))
        }, configuration: _ChartConfiguration())
        #expect(!alone.records[0].sharesStack && !alone.records[1].sharesStack)
        let ranged = _ChartModel(records: records {
            BarMark(x: .value("X", "a"), yStart: .value("Y", 1), yEnd: .value("Y", 3)).cornerRadius(8)
        }, configuration: _ChartConfiguration())
        #expect(!ranged.records[0].stacked && ranged.records[0].hasCornerRadius && ranged.records[0].yStart == .number(1))
    }

    @Test func stackingAndDodging() {
        let stacked = _ChartModel(records: records {
            ForEach(Self.sales + Self.stores) { sale in
                BarMark(x: .value("Month", sale.month), y: .value("Sales", sale.amount)).foregroundStyle(by: .value("Kind", sale.kind))
            }
        }, configuration: _ChartConfiguration())
        #expect(stacked.series.map(\.name) == ["Online", "Store"])
        #expect(stacked.records[0].yStart == .number(0) && stacked.records[0].yEnd == .number(42))
        #expect(stacked.records[3].yStart == .number(42) && stacked.records[3].yEnd == .number(72))
        #expect(stacked.y.domain.upperBound == 135)   // Mar: 90 + 45 before the nice rounding
        let dodged = _ChartModel(records: records {
            ForEach(Self.sales + Self.stores) { sale in
                BarMark(x: .value("Month", sale.month), y: .value("Sales", sale.amount))
                    .foregroundStyle(by: .value("Kind", sale.kind))
                    .position(by: .value("Kind", sale.kind))
            }
        }, configuration: _ChartConfiguration())
        #expect(dodged.records[3].yStart == nil && dodged.records[3].dodge == "Store" && dodged.y.domain.upperBound == 90)
    }

    @Test func foregroundStyleScaleOrdersTheLegend() {
        let (_, commands) = render(Chart(Self.sales + Self.stores) { sale in
            LineMark(x: .value("Month", sale.month), y: .value("Sales", sale.amount)).foregroundStyle(by: .value("Kind", sale.kind))
        }.chartForegroundStyleScale(["Store": Color.red, "Online": Color.blue]))
        let texts = drawn(commands)
        #expect(texts.firstIndex(of: "Store")! < texts.firstIndex(of: "Online")!)
        // The lines take the mapping's colours.
        let strokes = commands.compactMap { command -> RGBA? in
            if case .strokePath(_, let style, let color) = command, style.lineWidth == 2 { return color }
            return nil
        }
        #expect(strokes.count == 2 && strokes[0].blue == 1 && strokes[1].red == 1)
    }

    /// Stacks with gains and losses (measured, `charts/stacking-signs`).
    @Test func stacksOfMixedSignsStackNormalizeAndCentreAsMeasured() {
        let results = [Sale(month: "Q2", amount: -20, kind: "North"), Sale(month: "Q3", amount: 45, kind: "North"), Sale(month: "Q4", amount: -10, kind: "North"),
                       Sale(month: "Q2", amount: 15, kind: "South"), Sale(month: "Q3", amount: -30, kind: "South"), Sale(month: "Q4", amount: -25, kind: "South")]
        func spans(_ stacking: MarkStackingMethod) -> [[Double]] {
            _ChartModel(records: records {
                ForEach(results) { sale in
                    BarMark(x: .value("Quarter", sale.month), y: .value("Result", sale.amount), stacking: stacking)
                        .foregroundStyle(by: .value("Shop", sale.kind))
                }
            }, configuration: _ChartConfiguration()).records.map { [$0.yStart?.number ?? .nan, $0.yEnd?.number ?? .nan] }
        }
        // Gains up and losses down from zero.
        #expect(spans(.standard) == [[0, -20], [0, 45], [0, -10], [0, 15], [0, -30], [-10, -35]])
        // 100 is the larger of a position's gains and its losses.
        let normalized = spans(.normalized)
        #expect(normalized[0] == [0, -100] && normalized[3] == [0, 75] && normalized[1] == [0, 100])
        #expect(abs(normalized[4][1] + 200.0 / 3) < 1e-9 && abs(normalized[2][1] + 200.0 / 7) < 1e-9 && normalized[5][1] == -100)
        // A centred stack runs its magnitudes from half their sum below zero, losses first.
        #expect(spans(.center) == [[-17.5, 2.5], [-7.5, 37.5], [-17.5, -7.5], [2.5, 17.5], [-37.5, -7.5], [-7.5, 17.5]])
    }

    /// The nice domain is the tightest one four intervals mark (`charts/scale-types`,
    /// `charts/stacking-signs`).
    @Test func automaticTicksTakeTheTightestNiceDomain() {
        func ticks(_ low: Double, _ high: Double, length: CGFloat = 80) -> [Double] {
            var scale = _Scale()
            scale.domain = low...high
            _ChartModel.finish(&scale, length: length, marks: nil, fixedDomain: false)
            return scale.ticks.compactMap(\.value.number)
        }
        #expect(ticks(0, 71) == [0, 25, 50, 75])
        #expect(ticks(0, 80) == [0, 20, 40, 60, 80])
        #expect(ticks(0, 90, length: 188) == [0, 25, 50, 75, 100])
        #expect(ticks(-30, 55) == [-50, 0, 50, 100])
        #expect(ticks(-37.5, 37.5) == [-40, -20, 0, 20, 40])
    }

    /// Scale types, position ranges and reversed domains (measured, `charts/scale-types`).
    @Test func scaleTypesRangesAndReversedDomainsPlaceValuesAsMeasured() {
        func scale(_ low: Double, _ high: Double, _ transform: _ScaleTransform, fixed: Bool = false) -> _Scale {
            var scale = _Scale()
            scale.domain = low...high
            scale.transform = transform
            _ChartModel.finish(&scale, length: 80, marks: nil, fixedDomain: fixed)
            return scale
        }
        func at(_ scale: _Scale, _ v: Double) -> CGFloat { (scale.fraction(of: .number(v)) ?? -1) * 80 }
        // Log: whole decades, a tick at each power of ten, 20 pt a decade over 80 pt.
        let log = scale(1, 5000, .log)
        #expect(log.domain == 1...10000 && log.ticks.map(\.label) == ["1", "10", "100", "1,000", "10,000"])
        #expect(abs(at(log, 100) - 40) < 1e-6 && abs(at(log, 5000) - 73.979) < 0.01)
        // A fixed log domain keeps its ends and marks the powers of ten inside it.
        let fixed = scale(2, 500, .log, fixed: true)
        #expect(fixed.domain == 2...500 && fixed.ticks.map(\.label) == ["10", "100"] && abs(at(fixed, 10) - 23.32) < 0.01)
        // Square root: a linear scale's ticks, placed by the root.
        let root = scale(0, 100, .squareRoot)
        #expect(root.ticks.map(\.label) == ["0", "25", "50", "75", "100"] && abs(at(root, 25) - 40) < 1e-9 && abs(at(root, 75) - 69.28) < 0.01)
        // A squared scale thins the ticks that crowd at its start.
        let squared = scale(0, 10, .power(2))
        #expect(squared.ticks.map(\.label) == ["0", "5", "10"] && abs(at(squared, 6) - 28.8) < 1e-9)
        // Symmetric log: sign(v) ln(1 + |v|), powers of ten either side of zero without ±1.
        let symmetric = scale(-100, 100, .symmetricLog(1))
        #expect(symmetric.ticks.map(\.label) == ["-100", "-10", "0", "10", "100"] && abs(at(symmetric, 10) - 60.78) < 0.01)
        #expect(abs((symmetric.value(at: 0.75)?.number ?? 0) - 9.05) < 0.01)
        // A steeper slope at zero spreads the small values, yet 1 (11.5 pt from 0 here) has
        // no tick; 10, 14.4 pt from 0 under a slope of 0.2, has one (`charts/mark-odds`).
        #expect(scale(-100, 100, .symmetricLog(5)).ticks.map(\.label) == ["-100", "-10", "0", "10", "100"])
        #expect(scale(-100, 100, .symmetricLog(0.2)).ticks.map(\.label) == ["-100", "-10", "0", "10", "100"])
        // A range's padding keeps the scale inside the axis's ends; a reversed domain flips it.
        var padded = scale(0, 100, .linear, fixed: true)
        padded.startPadding = 10; padded.endPadding = 30
        #expect(at(padded, 0) == 10 && at(padded, 100) == 50 && padded.value(at: 30.0 / 80)?.number == 50)
        var reversed = scale(0, 80, .linear)
        reversed.flipped = true
        #expect(at(reversed, 20) == 60 && reversed.value(at: 0.25)?.number == 60)
        // Bands share the padded range.
        var bands = _Scale()
        bands.kind = .nominal; bands.categories = ["a", "b", "c", "d"]; bands.startPadding = 20; bands.endPadding = 20
        _ChartModel.finish(&bands, length: 118, marks: nil, fixedDomain: false)
        let first: ClosedRange<CGFloat> = bands.band(of: .category("a")) ?? 0...0
        #expect(abs(first.lowerBound * 118 - 20) < 1e-9)
        #expect(abs(first.upperBound * 118 - 39.5) < 1e-9)
    }

    /// Symbol size and line style scales (measured, `charts/symbol-scales`).
    /// `symbol(by:)` gives each value the symbol scale's next symbol, seven in Swift Charts'
    /// order and then again, and the legend's data follows the scales (`charts/legend-scales`).
    @Test func symbolsByValueAndLegendEntriesFollowTheScales() {
        let model = _ChartModel(records: records {
            ForEach(0..<9, id: \.self) { index in
                PointMark(x: .value("X", index), y: .value("Y", index)).symbol(by: .value("Kind", "K\(index)"))
            }
        }, configuration: _ChartConfiguration())
        #expect(model.symbolNames.count == 9 && model.series.isEmpty)
        #expect(model.records.map(\.symbol) == [.circle, .cross, .triangle, .plus, .square, .asterisk, .diamond, .circle, .cross])
        let sized = _ChartModel(records: records {
            ForEach([1.0, 16, 36], id: \.self) { weight in
                PointMark(x: .value("X", weight), y: .value("Y", weight)).symbolSize(by: .value("Weight", weight))
                LineMark(x: .value("X", weight), y: .value("Y", weight)).lineStyle(by: .value("Kind", weight < 10 ? "A" : "B"))
            }
        }, configuration: _ChartConfiguration())
        // 1 to 36 shows circles for 10, 20, 30 and 40; nothing for 0, whose area would be negative.
        #expect(sized.sizeLegend.map(\.label) == ["10", "20", "30", "40"])
        #expect(sized.sizeLegend.first.map { abs($0.area - 1200 * 10 / 36.0) < 0.01 } == true)
        #expect(sized.styleNames == ["A", "B"] && sized.lineStylesBySeries["B"]?.dash == [4, 4])
    }

    /// The sizes a legend shows, read from Swift Charts' pictures (macOS 27.0.1, 2026-12-30): the
    /// default scale takes in zero, a scale with a range is on the data's own values.
    @Test func aSizeLegendShowsTheRoundValuesSwiftChartsDoes() {
        func labels(_ values: [Double], range: ClosedRange<CGFloat>? = nil, domain: ClosedRange<Double>? = nil) -> [String] {
            var configuration = _ChartConfiguration()
            configuration.symbolSizeRange = range
            configuration.symbolSizeDomain = domain
            return _ChartModel(records: records {
                ForEach(values, id: \.self) { PointMark(x: .value("X", 1), y: .value("Y", 1)).symbolSize(by: .value("W", $0)) }
            }, configuration: configuration).sizeLegend.map(\.label)
        }
        let cases: [([Double], [String], [String])] = [
            ([1, 26], ["10", "20", "30"], ["0", "10", "20", "30"]),
            ([1, 36], ["10", "20", "30", "40"], ["0", "10", "20", "30", "40"]),
            ([10, 20], ["5", "10", "15", "20"], ["10", "15", "20"]),
            ([5, 10, 30], ["10", "20", "30"], ["10", "20", "30"]),
            ([20, 21], ["10", "20", "30"], ["20.0", "20.5", "21.0"]),
            ([100, 101], ["50", "100", "150"], ["100.0", "100.5", "101.0"]),
            ([0, 4, 8], ["2", "4", "6", "8"], ["0", "2", "4", "6", "8"]),
            ([-5, 0, 5], ["0", "5"], ["-5", "0", "5"]),
            ([-10, -5], ["-5", "0"], ["-10", "-8", "-6", "-4"]),
            ([7], ["2", "4", "6", "8"], []),
            ([0.1, 0.5], ["0.2", "0.4", "0.6"], ["0.2", "0.4", "0.6"]),
            ([1000, 5000], ["2,000", "4,000", "6,000"], ["2,000", "4,000", "6,000"]),
            ([0], [], []),
            ([3, 12], ["5", "10", "15"], ["5", "10", "15"]),
            ([3, 17], ["5", "10", "15", "20"], ["5", "10", "15", "20"]),
            ([1, 50], ["20", "40", "60"], ["0", "20", "40", "60"]),
            ([90, 100], ["25", "50", "75", "100"], ["90", "95", "100"]),
        ]
        for (values, plain, ranged) in cases {
            #expect(labels(values) == plain, "\(values): \(labels(values))")
            #expect(labels(values, range: 50...500) == ranged, "\(values) in 50...500: \(labels(values, range: 50...500))")
            #expect(labels(values, domain: 0...40) == ["10", "20", "30", "40"], "\(values) on 0...40")
        }
    }

    /// Bars without axes, as Swift Charts drew them on macOS 27.0.1: the first of four in 100 pt
    /// starts at 4, not 3.75, and the first of three in 252 pt stays at 12.6.
    @Test(arguments: [(4, 100.0, 4.0), (3, 252, 12.6), (5, 100, 3)])
    func theFirstBarStandsOnAMacsPixel(count: Int, width: Double, leading: Double) {
        let (_, commands) = render(Chart(0..<count, id: \.self) { i in
            BarMark(x: .value("X", "c\(i)"), y: .value("Y", 1))
        }.chartXAxis(.hidden).chartYAxis(.hidden), size: CGSize(width: width, height: 100))
        let bars = commands.compactMap { command -> CGFloat? in
            switch command {
            case .fillPath(let path, _, _): return path.boundingRect.minX
            case .fillRect(let rect, _): return rect.minX
            default: return nil
            }
        }
        #expect(abs(Double(bars.min() ?? -1) - leading) < 0.01)
    }

    /// Bars without labels drawn by Swift Charts on macOS 27.0.1 at 2x, a set the rule was not
    /// made from: their box's top lands on a pixel too, and beside grid lines nothing moves.
    @Test func theBarsTopStandsOnAMacsPixelAndGridLinesHoldThem() {
        func box(_ width: CGFloat, _ height: CGFloat, top: Double, lines: Bool) -> CGRect {
            let bars = Chart(0..<4, id: \.self) { i in
                BarMark(x: .value("X", "c\(i)"), y: .value("Y", [5.0, 9, 3, 7][i]))
            }.chartYScale(domain: 0...top).chartYAxis(.hidden)
            let size = CGSize(width: width, height: height)
            let commands = lines ? render(bars.chartXAxis { AxisMarks { AxisGridLine() } }, size: size).1 : render(bars.chartXAxis(.hidden), size: size).1
            return commands.compactMap { command -> CGRect? in
                if case .fillPath(let path, _, _) = command { return path.boundingRect }
                return nil
            }.reduce(.null) { $0.union($1) }
        }
        let bare = box(151, 63, top: 9.7, lines: false), lined = box(131, 65, top: 9, lines: true)
        #expect(abs(bare.minX - 5.5) < 0.01 && abs(bare.minY - 4.5) < 0.01, "\(bare)")
        #expect(abs(lined.minX - 4.9125) < 0.01, "\(lined)")
    }

    /// Pies of 40, 25, 15, 12 and 8 drawn by Swift Charts on macOS 27.0.1 at 2x: how far, in
    /// pixels, their sectors stand from where their size puts them.
    @Test(arguments: [(136.0, 0.0, 0.02, 0.41), (136, 0.5, -0.33, -0.43), (135, 0, 0.41, -0.19), (135, 0.5, -0.13, -0.21), (136, 0.85, -0.37, 0.18), (100, 0, 0.04, -0.14), (104, 0, 0.48, 0.26), (200, 0, 0.08, -0.28)])
    func sectorsLandOnAMacsPixels(size: Double, inner: Double, x: Double, y: Double) {
        let radius = CGFloat(size) / 2
        var start = -Double.pi / 2
        var centres: [CGPoint] = []
        for value in [40.0, 25, 15, 12, 8] {
            let end = start + value / 100 * 2 * Double.pi
            centres.append(_sectorCentre(center: CGPoint(x: radius, y: radius), inner: radius * CGFloat(inner), outer: radius, span: start...end))
            start = end
        }
        let nudge = _sectorNudge(centres: centres, half: CGSize(width: radius, height: radius), scale: 2)
        #expect(abs(Double(nudge.width) * 2 - x) < 0.015)
        #expect(abs(Double(nudge.height) * 2 - y) < 0.015)
    }

    /// The steps of the same legends, each a domain and the step read from the picture.
    @Test func aSizeLegendStepsAsSwiftChartsDoes() {
        let measured: [(Double, Double, Double)] = [
            (0, 26, 10), (0, 36, 10), (0, 20, 5), (0, 30, 10), (0, 21, 10), (0, 101, 50), (0, 8, 2), (-5, 5, 5),
            (-10, 0, 5), (0, 7, 2), (0, 0.5, 0.2), (0, 5000, 2000), (0, 12, 5), (0, 17, 5), (0, 50, 20), (0, 100, 25),
            (0, 70, 25), (0, 60, 20), (0, 55, 20), (0, 75, 25), (0, 45, 20), (0, 250, 100), (0, 120, 50), (0, 3, 1),
            (0, 1, 0.5), (0, 2, 0.5), (0, 4, 1), (0, 6, 2), (0, 9, 5), (0, 15, 5), (0, 65, 25), (0, 90, 25),
            (0, 175, 50), (0, 1.5, 0.5), (0, 25, 10), (0, 700, 250), (0, 40, 10), (1, 26, 10), (1, 36, 10), (10, 20, 5),
            (5, 30, 10), (20, 21, 0.5), (100, 101, 0.5), (-10, -5, 2), (0.1, 0.5, 0.2), (1000, 5000, 2000), (3, 12, 5), (3, 17, 5),
            (1, 50, 20), (90, 100, 5), (2, 10, 2), (10, 50, 20), (5, 45, 20), (12, 13.5, 0.5), (20, 80, 20), (30, 95, 25),
            (1, 3, 0.5), (1, 4, 1), (1, 5, 2), (1, 7, 2), (100, 400, 100), (100, 600, 200), (25, 100, 25), (15, 80, 20),
            (40, 47, 2), (-20, 60, 50), (-3, 1, 2), (2, 3, 0.5), (60, 130, 20), (0.3, 0.9, 0.2),
        ]
        for (low, high, step) in measured {
            let ours = _ChartModel.sizeLegendStep(low, high)
            #expect(abs(ours - step) < step * 1e-9, "\(low) to \(high): \(ours), not \(step)")
        }
    }

    @Test func symbolSizeAndLineStyleScalesResolveAsMeasured() {
        struct Reading: Identifiable { let id: Int; let weight: Double; let sensor: String }
        let readings = [Reading(id: 0, weight: 1, sensor: "A"), Reading(id: 1, weight: 16, sensor: "B"), Reading(id: 2, weight: 36, sensor: "C")]
        func model(_ change: (inout _ChartConfiguration) -> Void = { _ in }) -> _ChartModel {
            var configuration = _ChartConfiguration()
            change(&configuration)
            return _ChartModel(records: records {
                ForEach(readings) { reading in
                    PointMark(x: .value("X", reading.id), y: .value("Y", reading.id)).symbolSize(by: .value("Weight", reading.weight))
                    LineMark(x: .value("X", reading.id), y: .value("Y", reading.id)).lineStyle(by: .value("Sensor", reading.sensor))
                }
            }, configuration: configuration)
        }
        func sizes(_ model: _ChartModel) -> [CGFloat] { model.records.filter { $0.kind == .point }.compactMap(\.symbolSize) }
        // Without a range the area runs from 0 at zero to 1200 at the greatest value.
        #expect(sizes(model()).enumerated().allSatisfy { abs($0.element - [33.33, 533.33, 1200][$0.offset]) < 0.01 })
        #expect(sizes(model { $0.symbolSizeRange = 10...400 }).enumerated().allSatisfy { abs($0.element - [10, 177.14, 400][$0.offset]) < 0.01 })
        #expect(sizes(model { $0.symbolSizeRange = 10...400; $0.symbolSizeDomain = 0...72 }).enumerated().allSatisfy { abs($0.element - [15.42, 96.67, 205][$0.offset]) < 0.01 })
        // Lines: solid, 4 on 4 off, 8 on 4 off, round-capped 2 pt; a mapping's styles as given.
        let lines = model().records.filter { $0.kind == .line }
        #expect(lines.map { $0.lineStyle?.dash ?? [-1] } == [[], [4, 4], [8, 4]] && lines.allSatisfy { $0.lineStyle?.lineCap == .round && $0.lineStyle?.lineWidth == 2 })
        #expect(Set(lines.compactMap(\.styleSeries)) == ["A", "B", "C"])
        let mapped = model { $0.lineStyles = [("B", StrokeStyle(lineWidth: 3, dash: [6, 3]))] }.records.filter { $0.kind == .line }
        #expect(mapped[1].lineStyle?.lineWidth == 3 && mapped[1].lineStyle?.dash == [6, 3] && mapped[0].lineStyle?.dash == [])
    }

    /// `charts/title-fonts`: a title's strip is its text's line in whole points, nothing added
    /// (a 25.5 pt `title2` line takes 26, a 16 pt subheadline line 16).
    @Test func aTitlesStripIsItsOwnLine() {
        func plot(_ height: CGFloat, _ position: AnnotationPosition) -> CGRect {
            var rect = CGRect(x: 0, y: 0, width: 288, height: 120)
            var configuration = _AxisConfiguration()
            configuration.labelPosition = position
            _ = _AxisTitleSlot(axis: .horizontal, configuration: configuration, size: CGSize(width: 49, height: height), yAxisLeading: false, padded: false, taking: &rect)
            return rect
        }
        #expect(plot(25.5, .top) == CGRect(x: 0, y: 34, width: 288, height: 86))
        #expect(plot(25.5, .bottom) == CGRect(x: 0, y: 0, width: 288, height: 86))
        #expect(plot(16, .top) == CGRect(x: 0, y: 24, width: 288, height: 96))
        #expect(plot(15, .leading) == CGRect(x: 23, y: 0, width: 265, height: 120))
    }

    /// Axis titles take strips off the chart's edges as Swift Charts' do (measured, `charts/titles`).
    @Test func axisTitlesTakeStripsOffTheChartsEdges() {
        let chart = CGRect(x: 0, y: 0, width: 288, height: 120)
        let title = CGSize(width: 28, height: 14)
        func slot(_ axis: Axis, _ position: AnnotationPosition, alignment: Alignment? = nil, spacing: CGFloat? = nil, in rect: inout CGRect) -> _AxisTitleSlot {
            var configuration = _AxisConfiguration()
            configuration.labelPosition = position
            configuration.labelAlignment = alignment
            configuration.labelSpacing = spacing
            return _AxisTitleSlot(axis: axis, configuration: configuration, size: title, yAxisLeading: false, taking: &rect)
        }
        // Defaults: the x title in a 16 pt row below with 8 pt above it, leading on the plot;
        // the y title in a row above, trailing at the chart's edge.
        var rect = chart
        let x = slot(.horizontal, .automatic, in: &rect)
        let y = slot(.vertical, .automatic, in: &rect)
        #expect(rect == CGRect(x: 0, y: 24, width: 288, height: 72))
        let plot = CGRect(x: 0, y: 24, width: 264, height: 52)
        #expect(x.center(plot: plot, chart: chart) == CGPoint(x: 14, y: 112))
        #expect(y.center(plot: plot, chart: chart) == CGPoint(x: 274, y: 8))
        // Beside the plot: a turned title in a 16 pt column, centred on the plot's height or at
        // the end its alignment names, the title's spacing between.
        rect = chart
        let leading = slot(.vertical, .leading, in: &rect)
        #expect(leading.isColumn && rect == CGRect(x: 24, y: 0, width: 264, height: 120))
        #expect(leading.center(plot: CGRect(x: 24, y: 0, width: 240, height: 100), chart: chart) == CGPoint(x: 8, y: 50))
        rect = chart
        let trailing = slot(.vertical, .trailing, alignment: .top, spacing: 10, in: &rect)
        #expect(rect == CGRect(x: 0, y: 0, width: 262, height: 120))
        #expect(trailing.center(plot: CGRect(x: 0, y: 0, width: 238, height: 100), chart: chart) == CGPoint(x: 280, y: 14))
        // A corner: the row above, and the plot the title's width and spacing from that side.
        rect = chart
        let corner = slot(.vertical, .topLeading, in: &rect)
        #expect(rect == CGRect(x: 36, y: 24, width: 252, height: 96))
        #expect(corner.center(plot: rect, chart: chart) == CGPoint(x: 14, y: 8))
        // An alignment moves a title along the plot.
        rect = chart
        let centred = slot(.horizontal, .bottom, alignment: .center, in: &rect)
        #expect(centred.center(plot: CGRect(x: 36, y: 0, width: 228, height: 76), chart: chart) == CGPoint(x: 150, y: 112))
    }

    /// Two titles on one edge share a strip, and a y title above or below lies along the
    /// chart's width at its axis's side (measured, `charts/title-pairs`).
    @Test func twoAxisTitlesOnOneEdgeShareAStrip() {
        let chart = CGRect(x: 0, y: 0, width: 288, height: 120)
        let title = CGSize(width: 28, height: 14)
        func slot(_ axis: Axis, _ position: AnnotationPosition, alignment: Alignment? = nil, sharing: _AxisTitleSlot? = nil, in rect: inout CGRect) -> _AxisTitleSlot {
            var configuration = _AxisConfiguration()
            configuration.labelPosition = position
            configuration.labelAlignment = alignment
            return _AxisTitleSlot(axis: axis, configuration: configuration, size: title, yAxisLeading: false, sharing: sharing, taking: &rect)
        }
        let plot = CGRect(x: 0, y: 24, width: 264, height: 72)
        // Both above: one row, the x title leading on the plot, the y title at the chart's end.
        var rect = chart
        var x = slot(.horizontal, .top, in: &rect)
        var y = slot(.vertical, .automatic, sharing: x, in: &rect)
        #expect(rect == CGRect(x: 0, y: 24, width: 288, height: 96))
        #expect(x.center(plot: plot, chart: chart) == CGPoint(x: 14, y: 8))
        #expect(y.center(plot: plot, chart: chart) == CGPoint(x: 274, y: 8))
        // Both below: the y title without an alignment is still at the chart's trailing edge.
        rect = chart
        x = slot(.horizontal, .automatic, in: &rect)
        y = slot(.vertical, .bottom, sharing: x, in: &rect)
        #expect(rect == CGRect(x: 0, y: 0, width: 288, height: 96))
        #expect(x.center(plot: plot, chart: chart) == CGPoint(x: 14, y: 112))
        #expect(y.center(plot: plot, chart: chart) == CGPoint(x: 274, y: 112))
        // Both at the leading side: one column, the two over each other.
        rect = chart
        x = slot(.horizontal, .leading, in: &rect)
        y = slot(.vertical, .leading, sharing: x, in: &rect)
        #expect(rect == CGRect(x: 24, y: 0, width: 264, height: 120))
        #expect(x.center(plot: plot, chart: chart) == y.center(plot: plot, chart: chart))
        // Trailing alignments above: the x title ends at the plot's edge, the y title at the chart's.
        rect = chart
        x = slot(.horizontal, .top, alignment: .trailing, in: &rect)
        y = slot(.vertical, .top, alignment: .trailing, sharing: x, in: &rect)
        #expect(x.center(plot: plot, chart: chart) == CGPoint(x: 250, y: 8))
        #expect(y.center(plot: plot, chart: chart) == CGPoint(x: 274, y: 8))
        // Titles on different edges keep a strip each.
        rect = chart
        x = slot(.horizontal, .automatic, in: &rect)
        y = slot(.vertical, .automatic, sharing: x, in: &rect)
        #expect(rect == CGRect(x: 0, y: 24, width: 288, height: 72))
    }

    /// Two titles on one edge each lie against the plot at their own spacing, a view that is
    /// not a text takes its own height, and two in one corner share its column (measured,
    /// `charts/title-sides`).
    @Test func axisTitlesOfDifferentReachShareAnEdge() {
        let chart = CGRect(x: 0, y: 0, width: 288, height: 120)
        func slot(_ axis: Axis, _ position: AnnotationPosition, size: CGSize = CGSize(width: 28, height: 14), spacing: CGFloat? = nil, padded: Bool = true,
                  sharing: _AxisTitleSlot? = nil, in rect: inout CGRect) -> _AxisTitleSlot {
            var configuration = _AxisConfiguration()
            configuration.labelPosition = position
            configuration.labelSpacing = spacing
            return _AxisTitleSlot(axis: axis, configuration: configuration, size: size, yAxisLeading: false, padded: padded, sharing: sharing, taking: &rect)
        }
        // A 24 pt view and a text above: the view's strip is 24, the plot 8 under it, and the
        // text's 16 pt strip ends where the view's does.
        var rect = chart
        var x = slot(.horizontal, .top, size: CGSize(width: 33, height: 24), padded: false, in: &rect)
        var y = slot(.vertical, .top, sharing: x, in: &rect)
        x.settle(with: y)
        #expect(rect.minY == 32)
        #expect(x.strip.minY == 0 && x.strip.height == 24)
        #expect(y.strip.minY == 8 && y.strip.height == 16)
        // The other order: the earlier, smaller title moves down to the plot.
        rect = chart
        x = slot(.horizontal, .top, in: &rect)
        y = slot(.vertical, .top, size: CGSize(width: 33, height: 24), padded: false, sharing: x, in: &rect)
        x.settle(with: y)
        #expect(rect.minY == 32 && x.strip.minY == 8 && y.strip.minY == 0)
        // Below with spacings of 12 and 2: the plot ends 28 up, each title its spacing under it.
        rect = chart
        x = slot(.horizontal, .bottom, spacing: 12, in: &rect)
        y = slot(.vertical, .bottom, spacing: 2, sharing: x, in: &rect)
        x.settle(with: y)
        #expect(rect.maxY == 92 && x.strip.minY == 104 && y.strip.minY == 94)
        // Two in the top trailing corner: one row, one column as wide as the wider, both
        // starting where it starts.
        rect = chart
        x = slot(.horizontal, .topTrailing, size: CGSize(width: 34, height: 14), in: &rect)
        y = slot(.vertical, .topTrailing, sharing: x, in: &rect)
        x.settle(with: y)
        #expect(rect == CGRect(x: 0, y: 24, width: 246, height: 96))
        #expect(x.center(plot: rect, chart: chart).x == 271 && y.center(plot: rect, chart: chart).x == 268)
    }

    @Test func barChartGeometryMatchesTheMeasurements() {
        // charts/bar: 288 × 208 inside 16 pt padding; the y column takes 24 (a 20 pt "100" + 4),
        // the x labels 20 below; bars 70 % of a 44 pt band from a 188 pt plot.
        let (_, commands) = render(Chart(Self.sales + [Sale(month: "Apr", amount: 71, kind: "Online"), Sale(month: "May", amount: 64, kind: "Online"), Sale(month: "Jun", amount: 90, kind: "Online")]) { sale in
            BarMark(x: .value("Month", sale.month), y: .value("Sales", sale.amount))
        }.padding(16))
        let fills = commands.compactMap { command -> CGRect? in
            if case .fillPath(let path, let color, _) = command, color.blue == 1 { return path.boundingRect }
            return nil
        }
        #expect(fills.count == 6)
        let jan = fills[0]
        #expect(abs(jan.minX - 22.6) < 0.05 && abs(jan.width - 30.8) < 0.05 && abs(jan.minY - 125.04) < 0.05 && abs(jan.maxY - 204) < 0.01)
        // Grid: the vertical band edges (dashed) and five horizontal ticks (solid).
        let strokes = commands.compactMap { command -> (CGRect, Bool)? in
            if case .strokePath(let path, let style, _) = command { return (path.boundingRect, !style.dash.isEmpty) }
            return nil
        }
        let verticals = strokes.filter { $0.0.width == 0 }
        let horizontals = strokes.filter { $0.0.height == 0 }
        #expect(verticals.count == 7 && verticals.allSatisfy(\.1) && verticals.map { $0.0.minX } == [16, 60, 104, 148, 192, 236, 280])
        #expect(horizontals.count == 5 && horizontals.allSatisfy { !$0.1 } && horizontals.map { $0.0.minY } == [204, 157, 110, 63, 16])
        // Labels: the months centred under their bands 5 below the plot, the values 4 after it.
        let texts = commands.compactMap { command -> (String, CGPoint)? in
            if case .drawText(let string, _, let origin, _) = command { return (string, origin) }
            return nil
        }
        #expect(texts.map(\.0) == ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "0", "25", "50", "75", "100"])
        #expect(texts[0].1.x < 38 && texts[0].1.x > 28 && abs(texts[0].1.y - (209 + 11)) < 1)   // baseline of a 14 pt line box
        #expect(texts[6].1.x == 284 && abs(texts[10].1.y - (16 - 7 + 11)) < 1)
    }

    @Test func sectorsShareTheCircleClockwiseFromTheTop() {
        let out = records {
            SectorMark(angle: .value("Steps", 1), innerRadius: .ratio(0.5), angularInset: 2)
            SectorMark(angle: .value("Steps", 1), innerRadius: .ratio(0.5), angularInset: 2)
            SectorMark(angle: .value("Steps", 2), innerRadius: .ratio(0.5), angularInset: 2)
        }.enumerated().map { entry -> _MarkRecord in var r = entry.element; r.index = entry.offset; return r }
        #expect(out.map(\.kind) == [.sector, .sector, .sector] && out[0].innerRadius == .ratio(0.5) && out[0].angularInset == 2)
        let spans = out.compactMap { _sectorSpan($0, records: out) }
        #expect(spans.count == 3)
        #expect(abs(spans[0].lowerBound + .pi / 2) < 1e-9 && abs(spans[0].upperBound) < 1e-9)
        #expect(abs(spans[1].upperBound - .pi / 2) < 1e-9 && abs(spans[2].upperBound - 3 * .pi / 2) < 1e-9)
        // A quarter ring from the top to the right between radii 50 and 100.
        let quarter = _sectorPath(center: CGPoint(x: 100, y: 100), inner: 50, outer: 100, start: -.pi / 2, end: 0, inset: 0).boundingRect
        #expect(abs(quarter.minX - 100) < 0.01 && abs(quarter.maxX - 200) < 0.01 && abs(quarter.minY) < 0.01 && abs(quarter.maxY - 100) < 0.01)
        // An inset moves both edges in by all of it.
        let inset = _sectorPath(center: CGPoint(x: 100, y: 100), inner: 50, outer: 100, start: -.pi / 2, end: 0, inset: 4).boundingRect
        #expect(abs(inset.minX - 104) < 0.01 && abs(inset.maxY - 96) < 0.01)
        // Two neighbours with an inset of 1.5 leave a 3-point gap along their shared edge (#369).
        let upper = _sectorPath(center: CGPoint(x: 100, y: 100), inner: 50, outer: 100, start: -.pi / 2, end: 0, inset: 1.5).boundingRect
        let lower = _sectorPath(center: CGPoint(x: 100, y: 100), inner: 50, outer: 100, start: 0, end: .pi / 2, inset: 1.5).boundingRect
        #expect(abs(lower.minY - upper.maxY - 3) < 0.01)
        // cornerRadius rounds the corners between the edges and the arcs (charts/sectors): the
        // plain ring's corner points fall outside, its middle stays, and a pie keeps its tip.
        let c = CGPoint(x: 100, y: 100)
        let plain = _sectorPath(center: c, inner: 50, outer: 100, start: -.pi / 2, end: 0, inset: 0)
        let rounded = _sectorPath(center: c, inner: 50, outer: 100, start: -.pi / 2, end: 0, inset: 0, cornerRadius: 10)
        for corner in [CGPoint(x: 101, y: 1), CGPoint(x: 199, y: 99), CGPoint(x: 101, y: 49), CGPoint(x: 151, y: 99)] {
            #expect(plain.contains(corner) && !rounded.contains(corner))
        }
        #expect(rounded.contains(CGPoint(x: 153, y: 47)) && rounded.contains(CGPoint(x: 103, y: 25)) && rounded.contains(CGPoint(x: 175, y: 97)))
        let roundedPie = _sectorPath(center: c, inner: 0, outer: 100, start: -.pi / 2, end: 0, inset: 0, cornerRadius: 10)
        #expect(roundedPie.contains(CGPoint(x: 101, y: 99)) && !roundedPie.contains(CGPoint(x: 101, y: 1)))
        // A ring thinner than two radii rounds by half its width.
        let thin = _sectorPath(center: c, inner: 90, outer: 100, start: -.pi / 2, end: 0, inset: 0, cornerRadius: 20).boundingRect
        #expect(thin.maxX <= 200.01 && thin.minY >= -0.01 && thin.width > 80)
        #expect(_sectorRadius(.inset(10), full: 100, automatic: 0) == 90 && _sectorRadius(.fixed(30), full: 100, automatic: 0) == 30 && _sectorRadius(.automatic, full: 100, automatic: 0) == 0)
        // The inner radius is resolved against the outer one, not the plot (#365).
        #expect(_sectorRadii(inner: .ratio(0.5), outer: .fixed(40), full: 100).inner == 20 && _sectorRadii(inner: .ratio(0.5), outer: .fixed(40), full: 100).outer == 40)
        #expect(_sectorRadii(inner: .inset(10), outer: .fixed(40), full: 100).inner == 30 && _sectorRadii(inner: .inset(10), outer: .fixed(40), full: 100).outer == 40)
        #expect(_sectorRadii(inner: .ratio(0.6), outer: .automatic, full: 100).inner == 60 && _sectorRadii(inner: .ratio(0.6), outer: .automatic, full: 100).outer == 100)
        #expect(_sectorRadii(inner: .fixed(80), outer: .ratio(0.5), full: 100).inner == 50 && _sectorRadii(inner: .fixed(80), outer: .ratio(0.5), full: 100).outer == 50)
    }

    @Test func aPieChartPaintsItsSectorsWithoutAxes() {
        let (_, commands) = render(Chart {
            SectorMark(angle: .value("Steps", 3))
            SectorMark(angle: .value("Steps", 1), innerRadius: .ratio(0.6))
        }, size: CGSize(width: 200, height: 100))
        let fills = commands.compactMap { command -> CGRect? in
            if case .fillPath(let path, let color, _) = command, color.blue == 1 { return path.boundingRect }
            return nil
        }
        #expect(fills.count == 2)
        // The circle's radius is half the shorter side, centred in the plot: the first sector
        // runs three quarters of the way round from the top, the second the last quarter.
        // A Mac moves them both 0.05 pt up and to the left, the second's centre onto a pixel.
        let nudge = (-29.95 as CGFloat).rounded() + 29.95
        #expect(abs(fills[0].minX - 50 - nudge) < 0.01 && abs(fills[0].maxX - 150 - nudge) < 0.01 && abs(fills[0].minY - nudge) < 0.01 && abs(fills[0].maxY - 100 - nudge) < 0.01)
        #expect(abs(fills[1].minX - 50 - nudge) < 0.01 && abs(fills[1].maxX - 100 - nudge) < 0.01 && abs(fills[1].maxY - 50 - nudge) < 0.01)
        let strokes = commands.filter { if case .strokePath = $0 { return true } else { return false } }
        #expect(strokes.isEmpty && drawn(commands).isEmpty)
    }

    @Test func horizontalBarsRuleAndAnnotation() {
        // charts/scales: inside labels, 4 pt corners at the value end only, a 0...100 domain
        // whose "100" label is dropped at the edge; the legend hidden.
        let (_, commands) = render(Chart(Self.stores) { sale in
            BarMark(x: .value("Sales", sale.amount), y: .value("Month", sale.month))
                .foregroundStyle(by: .value("Kind", sale.kind))
                .cornerRadius(4)
        }
        .chartXScale(domain: 0...100)
        .chartYAxis { AxisMarks(position: .leading) }
        .chartLegend(.hidden)
        .padding(16))
        #expect(drawn(commands) == ["0", "25", "50", "75", "Jan", "Feb", "Mar"])   // no "100" at the edge, no legend
        let bars = commands.compactMap { command -> Path? in
            if case .fillPath(let path, _, _) = command { return path }
            return nil
        }
        #expect(bars.count == 3)
        // The plot is 288 wide, 188 tall: three bands of 62.67, the bar in the 42.67 under the label.
        let jan = bars[0].boundingRect
        #expect(abs(jan.minX - 16) < 0.01 && abs(jan.maxX - (16 + 0.3 * 288)) < 0.01 && abs(jan.height - 0.7 * (188 / 3 - 20)) < 0.01)
        // A rule with an annotation above it at the leading edge.
        let (_, ruled) = render(Chart {
            ForEach(Self.sales) { sale in AreaMark(x: .value("Month", sale.month), y: .value("Sales", sale.amount)) }
            RuleMark(y: .value("Average", 60)).foregroundStyle(.red).annotation(position: .top, alignment: .leading) { Text("Average").font(.caption) }
        }.chartXAxis(.hidden).padding(16))
        let rule = ruled.compactMap { command -> (CGRect, StrokeStyle)? in
            if case .strokePath(let path, let style, let color) = command, color.red == 1 { return (path.boundingRect, style) }
            return nil
        }
        #expect(rule.count == 1 && rule[0].1.lineWidth == 2 && rule[0].1.lineCap == .round && abs(rule[0].0.minY - (224 - 0.6 * 208)) < 0.01 && rule[0].0.minX == 16 && rule[0].0.maxX == 280)
        let annotation = ruled.compactMap { command -> CGPoint? in
            if case .drawText("Average", _, let origin, _) = command { return origin }
            return nil
        }
        #expect(annotation.count == 1 && annotation[0].x == 16 && annotation[0].y < rule[0].0.minY - 4)
        #expect(!ruled.contains { if case .strokePath(_, let style, _) = $0 { return !style.dash.isEmpty } else { return false } })   // no vertical grid with the x axis hidden
    }

    @Test func legendAndProxy() {
        let (_, commands) = render(Chart(Self.sales + Self.stores) { sale in
            PointMark(x: .value("Month", sale.month), y: .value("Sales", sale.amount)).foregroundStyle(by: .value("Kind", sale.kind))
        }.padding(16))
        // Two 8 pt swatches in the 16 pt legend row 5 below the canvas; six 8 pt points.
        let ellipses = commands.compactMap { command -> CGRect? in
            if case .fillPath(let path, _, _) = command, abs(path.boundingRect.width - 8) < 0.01 { return path.boundingRect }
            return nil
        }
        #expect(ellipses.count == 8)
        let legendSwatch = ellipses.max { $0.minY < $1.minY }!
        #expect(legendSwatch.minX == 16 && abs(legendSwatch.midY - (224 - 8)) < 0.01)
        #expect(drawn(commands).suffix(2) == ["Online", "Store"])
        var captured: ChartProxy?
        let (_, _) = render(Chart(Self.sales) { sale in
            BarMark(x: .value("Month", sale.month), y: .value("Sales", sale.amount))
        }.chartOverlay { proxy in _ProxyCapture(proxy: proxy) { captured = $0 } }.padding(16))
        let proxy = try! #require(captured)
        #expect(proxy.plotSize.height == 188)
        #expect(proxy.position(forX: "Feb").map { abs($0 - proxy.plotSize.width / 2) < 0.01 } == true)
        #expect(proxy.position(forY: 50.0).map { abs($0 - 94) < 0.01 } == true)
        let month: String? = proxy.value(atX: 10)
        #expect(month == "Jan")
    }

    @Test func positionScalesOverARangeOfPointsAndTheFiveLineStyles() {
        // Measured on Swift Charts (charts/scale-ranges): x runs from the plot's leading edge,
        // y from its top with the domain's lower end at the range's lower bound.
        var x = _Scale(); x.length = 240; x.points = 40...200
        #expect(abs(x.placed(0) * 240 - 40) < 0.001)
        #expect(abs(x.placed(1) * 240 - 200) < 0.001)
        #expect(abs(x.unplaced(x.placed(0.25)) - 0.25) < 0.001)
        var y = _Scale(); y.length = 100; y.points = 10...50; y.pointsFromEnd = true
        #expect(abs((1 - y.placed(0)) * 100 - 10) < 0.001)
        #expect(abs((1 - y.placed(1)) * 100 - 50) < 0.001)
        #expect(abs(y.unplaced(y.placed(0.6)) - 0.6) < 0.001)
        // Five styles, then the first again.
        let dashes = (0..<6).map { _ChartModel.lineStyle(at: $0).dash }
        #expect(dashes[0].isEmpty && dashes[5].isEmpty)
        #expect(dashes[1] == [4, 4] && dashes[2] == [8, 4] && dashes[3] == [8, 4, 2, 4])
        #expect(dashes[4].count == 2 && abs(dashes[4][0] + dashes[4][1] - 3) < 0.001)
    }

    @Test func automaticValuesKeepAMinimumStride() {
        // FoodTruck's temperature axis: six marks wanted, no closer than 5 apart, the scale fitted
        // to the data (51 to 62), and the lower bound left where the data starts.
        func labels(_ values: AxisMarkValues) -> [String] {
            let temperatures = [51.0, 55.0, 58.0, 62.0]
            let (_, commands) = render(Chart(temperatures, id: \.self) { t in
                LineMark(x: .value("X", "\(t)"), y: .value("Y", t))
            }
            .chartYScale(domain: .automatic(includesZero: false))
            .chartYAxis { AxisMarks(values: values) { _ in AxisValueLabel() } }
            .chartXAxis(.hidden)
            .padding(16))
            return drawn(commands)
        }
        #expect(labels(.automatic(minimumStride: 5, desiredCount: 6, roundLowerBound: false)) == ["55", "60", "65"])
        #expect(labels(.automatic(minimumStride: 5, desiredCount: 6, roundLowerBound: true)) == ["50", "55", "60", "65"])
        // A fractional stride (Swift Charts' BinaryFloatingPoint overload).
        let stride: Double = 0.5
        #expect(labels(.automatic(minimumStride: stride * 10, desiredCount: 6)) == ["50", "55", "60", "65"])
    }

    @Test func dateBinsStepByCalendarUnits() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let start = Date(timeIntervalSinceReferenceDate: 5400)      // 01:30
        let end = Date(timeIntervalSinceReferenceDate: 36000)       // 10:00
        let bins = DateBins(unit: .hour, by: 3, calendar: calendar, range: start...end)
        #expect(bins.thresholds.map(\.timeIntervalSinceReferenceDate) == [3600, 14400, 25200, 36000])
        #expect(bins.count == 3 && bins[1].lowerBound.timeIntervalSinceReferenceDate == 14400)
        #expect(bins.index(for: start) == 0 && bins.index(for: end) == 2)
        #expect(DateBins(timeInterval: 3600, range: start...end).thresholds.count == 10)
    }

    @Test func areaRangesBySeries() {
        // FoodTruck's weather card: one band per series between a low and each value.
        let out = records {
            AreaMark(x: .value("Hour", 1), yStart: .value("T", 50), yEnd: .value("T", 60), series: .value("S", "A"))
            AreaMark(x: .value("Hour", 1), yStart: .value("T", 50), yEnd: .value("T", 70), series: .value("S", "B"))
        }
        #expect(out.map(\.dodge) == ["A", "B"] && out.map(\.kind) == [.area, .area])
    }

    @Test func axisMarksCustomise() {
        let (_, commands) = render(Chart(Self.sales) { sale in
            BarMark(x: .value("Month", sale.month), y: .value("Sales", sale.amount))
        }
        .chartYAxis { AxisMarks(values: [0, 50, 100]) { AxisGridLine(); AxisValueLabel(format: FloatingPointFormatStyle<Double>.number.precision(.fractionLength(1))) } }
        .chartXAxis { AxisMarks { AxisValueLabel() } }
        .padding(16))
        #expect(drawn(commands) == ["Jan", "Feb", "Mar", "0.0", "50.0", "100.0"])
        // No grid lines on the x axis (labels only), three on the y axis.
        let strokes = commands.filter { if case .strokePath = $0 { return true } else { return false } }
        #expect(strokes.count == 3)
    }

    @Test func axisMarksWithAFormat() {
        // `AxisMarks(format:values:)` (Mlem's uptime chart): the default grid lines and ticks,
        // with labels in the format.
        let (_, commands) = render(Chart(Self.sales) { sale in
            BarMark(x: .value("Month", sale.month), y: .value("Sales", sale.amount))
        }
        .chartYAxis { AxisMarks(format: FloatingPointFormatStyle<Double>.number.precision(.fractionLength(1)), values: [0, 50, 100]) }
        .chartXAxis { AxisMarks { AxisValueLabel() } }
        .padding(16))
        #expect(drawn(commands) == ["Jan", "Feb", "Mar", "0.0", "50.0", "100.0"])
        // A grid line per y value (ticks are not drawn, as in axisMarksCustomise).
        let strokes = commands.filter { if case .strokePath = $0 { return true } else { return false } }
        #expect(strokes.count == 3)
    }
}

/// Hands the proxy to the test.
struct _ProxyCapture: View {
    let proxy: ChartProxy
    let capture: (ChartProxy) -> Void
    var body: some View {
        capture(proxy)
        return Color.clear
    }
}

/// Six points a character, cut short with an ellipsis where a line is too wide, which
/// `MetricsTextEngine` does not do.
final class SixPointTextEngine: TextEngine {
    let layouter = TextLayouter(measure: { text, _ in CGFloat(text.count) * 6 }, metrics: { SystemFontMetricsTables.systemFontMetrics(for: $0) })
    func layout(_ runs: [StyledRun], options: TextLayoutOptions, width: CGFloat?) -> TextLayout { layouter.layout(runs, options: options, width: width) }
    func metrics(for font: ResolvedFont) -> FontMetrics { MetricsTextEngine().metrics(for: font) }
}

/// A text engine with the macOS 11 pt metrics the chart's labels use (digits 6.4 wide, the
/// month names as measured, 14 pt line boxes with the baseline at 11) and 10 pt captions.
final class MetricsTextEngine: TextEngine {
    func layout(_ runs: [StyledRun], options: TextLayoutOptions, width: CGFloat?) -> TextLayout {
        let string = runs.map(\.string).joined()
        let size = runs.first?.font.size ?? 13
        let widths: [String: CGFloat] = ["Jan": 18.6, "Feb": 19.4, "Mar": 20.4, "Apr": 18.3, "May": 21.6, "Jun": 18.6, "Online": 33.5, "Store": 28.2, "Average": 38.9]
        let w = widths[string] ?? CGFloat(string.count) * size * 0.58
        let height: CGFloat = size <= 10 ? 12 : 14
        let baseline: CGFloat = size <= 10 ? 9.5 : 11
        let line = TextLayout.Line(range: string.startIndex..<string.endIndex, width: w, baseline: baseline, fragments: [TextLayout.Fragment(text: string, run: 0, x: 0, width: w)])
        return TextLayout(size: CGSize(width: w, height: height), firstBaseline: baseline, lastBaseline: baseline, lines: [line])
    }

    func metrics(for font: ResolvedFont) -> FontMetrics {
        FontMetrics(lineHeight: font.size <= 10 ? 12 : 14, spacingBelow: 0, spacingAbove: 0, textToText: 0)
    }
}
#endif
