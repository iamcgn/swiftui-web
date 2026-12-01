// A widget's own types (WidgetKit's Widgets.swift), as Dime's widget files declare them: a widget
// with a static configuration and its gallery name, description and sizes, a bundle of widgets,
// and the provider context a preview asks with. The configuration keeps the entry view, so a
// widget's view draws for an entry here as a preview would show it.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless
import WidgetKit
import ActivityKit
import AppIntents

#if !os(WASI)
private struct BudgetEntry: TimelineEntry {
    let date: Date
    let left: Int
}

private struct OtherEntry: TimelineEntry {
    let date: Date
}

private struct BudgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> BudgetEntry { BudgetEntry(date: Date(timeIntervalSince1970: 0), left: 120) }
    func getSnapshot(in context: Context, completion: @escaping (BudgetEntry) -> Void) { completion(placeholder(in: context)) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<BudgetEntry>) -> Void) {
        completion(Timeline(entries: [placeholder(in: context)], policy: .atEnd))
    }
}

private struct CityIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource { "City" }
    var city = "Default"
    init() {}
    init(city: String) { self.city = city }
}

private struct CityEntry: TimelineEntry {
    let date: Date
    let city: String
}

/// Its placeholder names no city; its snapshot and timeline name the intent's.
private struct CityProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> CityEntry { CityEntry(date: Date(timeIntervalSince1970: 0), city: "Nowhere") }
    func snapshot(for configuration: CityIntent, in context: Context) async -> CityEntry {
        CityEntry(date: Date(timeIntervalSince1970: 0), city: configuration.city)
    }
    func timeline(for configuration: CityIntent, in context: Context) async -> Timeline<CityEntry> {
        Timeline(entries: [await snapshot(for: configuration, in: context)], policy: .atEnd)
    }
}

private struct CityWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "City", intent: CityIntent.self, provider: CityProvider()) { Text("in \($0.city)") }
    }
}

private struct BudgetWidget: Widget {
    let kind = "BudgetWidget"
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: BudgetProvider()) { entry in
            Text("\(entry.left) left").widgetURL(URL(string: "dime://budget"))
        }
        .configurationDisplayName("Budget")
        .description(Text("Your budget at a glance."))
        .supportedFamilies([.systemSmall, .systemMedium])
        .contentMarginsDisabled()
    }
}

private struct InsightsWidget: Widget {
    var showsChart = true
    var body: some WidgetConfiguration {
        if showsChart {
            StaticConfiguration(kind: "Insights", provider: BudgetProvider()) { Text("\($0.left)") }
        }
    }
}

private struct DimeWidgets: WidgetBundle {
    var body: some Widget {
        BudgetWidget()
        InsightsWidget()
    }
}

private struct RainAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var minutesToRain: Int
    }
    var place: String
}

private struct RainActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: RainAttributes.self) { context in
            Text("Rain in \(context.state.minutesToRain) min at \(context.attributes.place)")
                .activityBackgroundTint(.black)
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Text(context.attributes.place) }
                DynamicIslandExpandedRegion(.trailing, priority: 1) { Text("\(context.state.minutesToRain) min") }
                if !context.isStale {
                    DynamicIslandExpandedRegion(.bottom) { Text("Take an umbrella").dynamicIsland(verticalPlacement: .belowIfTooWide) }
                }
            } compactLeading: {
                Image(systemName: "cloud.rain")
            } compactTrailing: {
                Text("\(context.state.minutesToRain)m")
            } minimal: {
                Image(systemName: "cloud.rain")
            }
            .keylineTint(.blue)
            .widgetURL(URL(string: "oscar://radar"))
            .contentMargins(.horizontal, 8, for: .expanded)
        }
        .supplementalActivityFamilies([.small])
    }
}

private struct FamilyReader: View {
    @Environment(\.activityFamily) private var family
    var body: some View { Text(family == .small ? "small" : "medium") }
}

// A widget previewed at a size with the entries its timeline lists (OscarWeather's widgets), and
// with its provider's placeholder.
#Preview("Budget", as: .systemMedium) {
    BudgetWidget()
} timeline: {
    BudgetEntry(date: Date(timeIntervalSince1970: 0), left: 80)
    BudgetEntry(date: Date(timeIntervalSince1970: 60), left: 75)
}

#Preview(as: .systemSmall) {
    BudgetWidget()
} timelineProvider: {
    BudgetProvider()
}

#Preview("Paris", as: .systemSmall, using: CityIntent(city: "Paris")) {
    CityWidget()
} timelineProvider: {
    CityProvider()
}

@Suite @MainActor struct WidgetConfigurationTests {
    @Test func aConfigurationKeepsWhatItsModifiersSet() throws {
        let info = try #require(BudgetWidget().body._widgetInfo)
        #expect(info.displayName == "Budget")
        #expect(info.description == "Your budget at a glance.")
        #expect(info.supportedFamilies == [.systemSmall, .systemMedium])
        #expect(info.contentMarginsDisabled)
        // A configuration with no modifiers comes in every size.
        let plain = StaticConfiguration(kind: "Plain", provider: BudgetProvider()) { Text("\($0.left)") }
        #expect(plain.kind == "Plain" && plain._info.supportedFamilies == WidgetFamily.allCases && plain._info.displayName == nil)
        // An `if` in a body builds; a bundle lists its widgets.
        _ = InsightsWidget(showsChart: false).body
        _ = DimeWidgets().body
    }

    @Test func aConfigurationDrawsItsViewForAnEntryOfItsProvider() throws {
        let configuration = StaticConfiguration(kind: "Budget", provider: BudgetProvider()) { entry in
            Text("\(entry.left) left").widgetURL(URL(string: "dime://budget"))
        }
        #expect(configuration._view(for: OtherEntry(date: Date())) == nil)
        let view = try #require(configuration._placeholderView())
        let runtime = Runtime()
        runtime.textEngine = MonospaceTextEngine()  // Linux has no font measuring of its own
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 170, height: 170))
        let commands = runtime.render(scale: 2).commands.map(\.description)
        let drawn = commands.filter { $0.hasPrefix("drawText(\"") }
        #expect(drawn.count == 1 && drawn.first?.hasPrefix("drawText(\"120 left\"") == true, "\(commands)")
    }

    @Test func aLiveActivityKeepsItsLockScreenViewAndDynamicIsland() throws {
        let widget = RainActivityWidget()
        _ = widget.body
        let configuration = ActivityConfiguration(for: RainAttributes.self) { context in
            Text("Rain in \(context.state.minutesToRain) min")
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Text("left") }
                if context.isStale {
                    DynamicIslandExpandedRegion(.bottom) { Text("stale") }
                }
            } compactLeading: { Text("L") } compactTrailing: { Text("T") } minimal: { Text("M") }
            .keylineTint(.blue)
            .widgetURL(URL(string: "oscar://radar"))
        }
        let fresh = ActivityViewContext(_attributes: RainAttributes(place: "Austin"), state: .init(minutesToRain: 12))
        let island = configuration._dynamicIsland(for: fresh)
        #expect(island._expandedRegions.map(\.position) == [.leading])
        #expect(island._keylineTint == .blue && island._widgetURL == URL(string: "oscar://radar"))
        let stale = ActivityViewContext(_attributes: RainAttributes(place: "Austin"), state: .init(minutesToRain: 12), isStale: true)
        #expect(configuration._dynamicIsland(for: stale)._expandedRegions.map(\.position) == [.leading, .bottom])

        let runtime = Runtime()
        runtime.textEngine = MonospaceTextEngine()
        runtime.mount(configuration._lockScreenView(for: fresh))
        runtime.layout(in: CGSize(width: 360, height: 160))
        let drawn = runtime.render(scale: 2).commands.map(\.description).filter { $0.hasPrefix("drawText(\"") }
        #expect(drawn.first?.hasPrefix("drawText(\"Rain in 12 min\"") == true, "\(drawn)")

        // A view reads the medium family unless the environment sets the small one.
        let reader = Runtime()
        reader.textEngine = MonospaceTextEngine()
        reader.mount(VStack { FamilyReader(); FamilyReader().environment(\.activityFamily, .small) })
        reader.layout(in: CGSize(width: 200, height: 100))
        let families = reader.render(scale: 2).commands.map(\.description).filter { $0.hasPrefix("drawText(\"") }
        #expect(families.count == 2 && families[0].hasPrefix("drawText(\"medium\"") && families[1].hasPrefix("drawText(\"small\""), "\(families)")
    }

    @Test func aPreviewContextIsASmallWidgetsUnlessToldOtherwise() {
        let small = TimelineProviderContext()
        #expect(small.family == .systemSmall && small.isPreview && small.displaySize == CGSize(width: 170, height: 170))
        let medium = TimelineProviderContext(family: .systemMedium, isPreview: false)
        #expect(medium.displaySize == CGSize(width: 364, height: 170) && !medium.isPreview)
        var entries: [BudgetEntry] = []
        BudgetProvider().getTimeline(in: medium) { entries = $0.entries }
        #expect(entries.map(\.left) == [120])
    }

    /// A widget preview draws the widget's view for each entry its timeline lists, at the size.
    @Test func aWidgetPreviewDrawsEachEntry() async {
        #if canImport(MachO)
        let previews = _PreviewRegistry.all.filter { $0.file.hasSuffix("WidgetConfigurationTests.swift") }
        #expect(previews.map(\.name) == ["Budget", nil, "Paris"], "\(previews.map(\.displayName))")
        #endif
        func drawn(_ view: some View) async -> [String] {
            let runtime = Runtime()
            runtime.textEngine = MonospaceTextEngine()
            runtime.mount(view)
            var texts: [String] = []
            for _ in 0..<50 {
                runtime.layout(in: CGSize(width: 400, height: 600))
                texts = runtime.render(scale: 1).commands.map(\.description).filter { $0.hasPrefix("drawText") }
                if !texts.isEmpty { break }
                try? await Task.sleep(nanoseconds: 10_000_000)
            }
            return texts
        }
        let listed = await drawn(_WidgetPreview(family: .systemMedium, widget: { BudgetWidget() }, timeline: {
            BudgetEntry(date: Date(timeIntervalSince1970: 0), left: 80)
            BudgetEntry(date: Date(timeIntervalSince1970: 60), left: 75)
        }))
        #expect(listed.contains { $0.hasPrefix("drawText(\"80 left\"") } && listed.contains { $0.hasPrefix("drawText(\"75 left\"") }, "\(listed)")
        let provided = await drawn(_WidgetPreview(family: .systemSmall, widget: { BudgetWidget() }, timelineProvider: { BudgetProvider() }))
        #expect(provided.contains { $0.hasPrefix("drawText(\"120 left\"") }, "\(provided)")
        // An App Intent provider is asked with the preview's intent, not for its placeholder (issue 542).
        let paris = await drawn(_WidgetPreview(family: .systemSmall, intent: CityIntent(city: "Paris"), widget: { CityWidget() },
                                               timelineProvider: { CityProvider() }))
        let rome = await drawn(_WidgetPreview(family: .systemSmall, intent: CityIntent(city: "Rome"), widget: { CityWidget() },
                                              timelineProvider: { CityProvider() }))
        #expect(paris.contains { $0.hasPrefix("drawText(\"in Paris\"") }, "\(paris)")
        #expect(rome.contains { $0.hasPrefix("drawText(\"in Rome\"") }, "\(rome)")
    }
}
#endif
