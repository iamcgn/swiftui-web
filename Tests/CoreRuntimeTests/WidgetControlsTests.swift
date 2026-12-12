// Controls (iOS 18), widget relevance and Live Activity previews (WidgetKit's Controls.swift,
// Placement.swift and LiveActivities.swift): a control keeps its kind, its gallery name and the
// template its provider's preview value makes; a provider is relevant nowhere unless it says so;
// and a Live Activity preview draws the activity's view of the kind it asks for, for each state.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless
import WidgetKit
import ActivityKit
import AppIntents

#if !os(WASI)
private struct TimerRunningIntent: SetValueIntent {
    static var title: LocalizedStringResource { "Timer" }
    var value = false
    init() {}
    func perform() async throws -> some IntentResult { .result() }
}

private struct StartTimerIntent: AppIntent {
    static var title: LocalizedStringResource { "Start timer" }
    init() {}
    func perform() async throws -> some IntentResult { .result() }
}

private struct TimerProvider: ControlValueProvider {
    var previewValue: Bool { true }
    func currentValue() async throws -> Bool { false }
}

private struct RoomIntent: ControlConfigurationIntent {
    static var title: LocalizedStringResource { "Room" }
    var room = "Kitchen"
    init() {}
    func perform() async throws -> some IntentResult { .result() }
}

/// The kitchen's light shows as on in the gallery, any other room's as off.
private struct LightProvider: AppIntentControlValueProvider {
    func previewValue(configuration: RoomIntent) -> Bool { configuration.room == "Kitchen" }
    func currentValue(configuration: RoomIntent) async throws -> Bool { false }
}

private struct TimerControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "Timer", provider: TimerProvider()) { isRunning in
            ControlWidgetToggle("Timer", isOn: isRunning, action: TimerRunningIntent()) { isOn in
                Label(isOn ? "Running" : "Stopped", systemImage: "timer")
            }
            .tint(.orange)
        }
        .displayName("Timer")
        .description("Starts and stops the timer.")
        .pushHandler(TimerPushHandler.self)
    }
}

private struct TimerPushHandler: ControlPushHandler {
    func pushTokensDidChange(controls: [ControlInfo]) {}
}

private struct DayEntry: TimelineEntry {
    let date: Date
}

private struct DayProvider: TimelineProvider {
    func placeholder(in context: Context) -> DayEntry { DayEntry(date: Date(timeIntervalSince1970: 0)) }
    func getSnapshot(in context: Context, completion: @escaping (DayEntry) -> Void) { completion(placeholder(in: context)) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<DayEntry>) -> Void) {
        completion(Timeline(entries: [placeholder(in: context)], policy: .never))
    }
}

private struct StormAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var minutes: Int
    }
    var place: String
}

private struct StormWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: StormAttributes.self) { context in
            Text("Storm in \(context.state.minutes) min")
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Text(context.attributes.place) }
                DynamicIslandExpandedRegion(.bottom) { Text("Stay inside") }.contentMargins(.horizontal, 8)
            } compactLeading: {
                Text("S")
            } compactTrailing: {
                Text("\(context.state.minutes)m")
            } minimal: {
                Text("M")
            }
        }
    }
}

// A Live Activity previewed on the Lock Screen with each state its builder lists.
#Preview("Storm", as: .content, using: StormAttributes(place: "Austin")) {
    StormWidget()
} contentStates: {
    StormAttributes.ContentState(minutes: 5)
    StormAttributes.ContentState(minutes: 2)
}

@MainActor
private func drawn(_ view: some View, in size: CGSize = CGSize(width: 400, height: 600)) async -> [String] {
    let runtime = Runtime()
    runtime.textEngine = MonospaceTextEngine()  // Linux has no font measuring of its own
    runtime.mount(view)
    var texts: [String] = []
    for _ in 0..<50 {
        runtime.layout(in: size)
        texts = runtime.render(scale: 1).commands.map(\.description).filter { $0.hasPrefix("drawText(\"") }
        if !texts.isEmpty { break }
        try? await Task.sleep(nanoseconds: 10_000_000)
    }
    return texts
}

@Suite @MainActor struct WidgetControlsTests {
    @Test func aControlKeepsItsGalleryNameAndPreviewTemplate() async throws {
        let info = try #require(TimerControl().body._controlWidgetInfo)
        #expect(info.displayName == "Timer" && info.description == "Starts and stops the timer.")
        #expect(!info.promptsForUserConfiguration)

        // The template is made for the provider's preview value.
        let timer = StaticControlConfiguration(kind: "Timer", provider: TimerProvider()) { isRunning in
            ControlWidgetToggle(isOn: isRunning, action: TimerRunningIntent()) { Text("Timer") }
        }
        #expect(timer.kind == "Timer" && timer._previewTemplate()._isOn)
        // A toggle with no value label says Off or On.
        let off = await drawn(timer._previewTemplate()._valueLabel(isOn: false), in: CGSize(width: 100, height: 40))
        #expect(off.first?.hasPrefix("drawText(\"Off\"") == true, "\(off)")

        // An App Intent control's template follows the intent it was configured with.
        let light = AppIntentControlConfiguration(kind: "Light", provider: LightProvider()) { isOn in
            ControlWidgetToggle("Light", isOn: isOn, action: TimerRunningIntent()) { Text($0 ? "On" : "Off") }
        }
        #expect(light._previewTemplate()._isOn)
        var bedroom = RoomIntent()
        bedroom.room = "Bedroom"
        #expect(!light._previewTemplate(for: bedroom)._isOn)

        // A button keeps its label and the one it shows while its action runs.
        let start = StaticControlConfiguration(kind: "Start") {
            ControlWidgetButton("Start", action: StartTimerIntent()) { isActive in
                Text(isActive ? "Starting" : "Started")
            }
        }
        .promptsForUserConfiguration()
        #expect(start._controlWidgetInfo?.promptsForUserConfiguration == true)
        let running = await drawn(StaticControlConfiguration(kind: "Start") {
            ControlWidgetButton("Start", action: StartTimerIntent()) { Text($0 ? "Starting" : "Started") }
        }._previewTemplate()._actionLabel(isActive: true), in: CGSize(width: 200, height: 40))
        #expect(running.first?.hasPrefix("drawText(\"Starting\"") == true, "\(running)")
        _ = ControlWidgetButton(action: StartTimerIntent()) { Label("Start", systemImage: "play") }

        // A page has no controls to push to.
        #expect(try await ControlCenter.shared.currentControls().isEmpty)
    }

    /// A Live Activity preview draws the view it asks for, once for each state.
    @Test func aLiveActivityPreviewDrawsEachState() async {
        #if canImport(MachO)
        let previews = _PreviewRegistry.all.filter { $0.file.hasSuffix("WidgetControlsTests.swift") }
        #expect(previews.map(\.name) == ["Storm"], "\(previews.map(\.displayName))")
        #endif
        let attributes = StormAttributes(place: "Austin")
        let lockScreen = await drawn(_WidgetPreview(family: .content, intent: attributes, widget: { StormWidget() }, contentStates: {
            StormAttributes.ContentState(minutes: 5)
            StormAttributes.ContentState(minutes: 2)
        }))
        #expect(lockScreen.contains { $0.hasPrefix("drawText(\"Storm in 5 min\"") } && lockScreen.contains { $0.hasPrefix("drawText(\"Storm in 2 min\"") },
                "\(lockScreen)")
        let compact = await drawn(_WidgetPreview(family: .dynamicIsland(.compact), intent: attributes, widget: { StormWidget() }, contentStates: {
            StormAttributes.ContentState(minutes: 5)
        }))
        #expect(compact.contains { $0.hasPrefix("drawText(\"S\"") } && compact.contains { $0.hasPrefix("drawText(\"5m\"") }, "\(compact)")
        let expanded = await drawn(_WidgetPreview(family: .dynamicIsland(.expanded), intent: attributes, widget: { StormWidget() }, contentStates: {
            StormAttributes.ContentState(minutes: 5)
        }))
        #expect(expanded.contains { $0.hasPrefix("drawText(\"Austin\"") } && expanded.contains { $0.hasPrefix("drawText(\"Stay inside\"") }, "\(expanded)")
        let minimal = await drawn(_WidgetPreview(family: .dynamicIsland(.minimal), intent: attributes, widget: { StormWidget() }, contentStates: {
            StormAttributes.ContentState(minutes: 5)
        }))
        #expect(minimal.contains { $0.hasPrefix("drawText(\"M\"") }, "\(minimal)")
    }
}

@Suite struct WidgetRelevanceTests {
    @Test func aProviderIsRelevantNowhereUnlessItSaysSo() async {
        let relevance = await DayProvider().relevance()
        #expect(relevance.attributes.isEmpty)
        let grouped = WidgetRelevance<Void>([WidgetRelevanceAttribute(group: .named("Weather")), WidgetRelevanceAttribute(group: .ungrouped)])
        #expect(grouped.attributes.map(\._group) == [.named("Weather"), .ungrouped])
    }

    @Test func aPageHasNoWidgetsToPushToOrPlace() {
        #expect(WidgetCenter.shared.currentPushInfo == nil)
        WidgetCenter.shared.invalidateRelevance(ofKind: "Day")
        #expect(WidgetLocation.lockScreen != .homeScreen && WidgetMountingStyle.elevated != .recessed)
        #expect(TimelineProviderContext().environmentVariants.widgetFamily == [.systemSmall])
        #expect(ActivityFamily(rawValue: "small") == .small && ActivityFamily.medium.description == "medium")
        #expect(WidgetFamily.systemSmall.debugDescription == "WidgetFamily.systemSmall")
        #expect(EnvironmentValues().levelOfDetail == .default && !EnvironmentValues().showsWidgetLabel)
    }
}
#endif
