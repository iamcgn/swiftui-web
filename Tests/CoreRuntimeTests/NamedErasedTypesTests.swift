// The types SwiftUI names for what its API makes: a style's lower hierarchy levels
// (HierarchicalShapeStyleModifier), a value window's content (PresentedWindowContent), a widget
// configuration under `if #available` (LimitedAvailabilityConfiguration), and the type-erased
// views OutlineSubgroupChildren and DebugReplaceableView.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless
import WidgetKit

#if !os(WASI)
private struct TallyEntry: TimelineEntry {
    let date: Date
    let count: Int
}

private struct TallyProvider: TimelineProvider {
    func placeholder(in context: Context) -> TallyEntry { TallyEntry(date: Date(timeIntervalSince1970: 0), count: 3) }
    func getSnapshot(in context: Context, completion: @escaping (TallyEntry) -> Void) { completion(placeholder(in: context)) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<TallyEntry>) -> Void) {
        completion(Timeline(entries: [placeholder(in: context)], policy: .atEnd))
    }
}

/// A widget whose configuration is made only where it's available, as apps adopting a newer
/// configuration write it.
private struct TallyWidget: Widget {
    var body: some WidgetConfiguration {
        if #available(iOS 17, macOS 14, *) {
            StaticConfiguration(kind: "Tally", provider: TallyProvider()) { Text(verbatim: "\($0.count) done") }
                .configurationDisplayName("Tally")
        } else {
            EmptyWidgetConfiguration()
        }
    }
}

@Suite @MainActor struct NamedErasedTypesTests {
    private func mount<V: View>(_ view: V) -> Runtime {
        let runtime = Runtime()
        runtime.textEngine = MonospaceTextEngine()
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 400, height: 200))
        _ = runtime.render(scale: 1)
        return runtime
    }

    @Test func aStylesLowerLevelsAreHierarchicalModifiersOfIt() {
        let levels: [HierarchicalShapeStyleModifier<Color>] = [Color.red.secondary, Color.red.tertiary, Color.red.quaternary, Color.red.quinary]
        let environment = EnvironmentValues()
        let red = Color.red.resolveColor(in: environment)
        for (style, alpha) in zip(levels, [0.5, 0.25, 0.18, 0.18]) {
            let resolved = style.resolveColor(in: environment)
            #expect(resolved == red.multiplyingAlpha(by: alpha), "\(alpha): \(resolved)")
        }
        // A level of a level fades again.
        let twice: HierarchicalShapeStyleModifier<HierarchicalShapeStyleModifier<Color>> = Color.red.secondary.secondary
        #expect(abs(twice.resolveColor(in: environment).alpha - red.alpha * 0.25) < 1e-9)
    }

    @Test func aValueWindowShowsPresentedWindowContent() {
        let group: WindowGroup<PresentedWindowContent<Int, Text>> = WindowGroup("Note", id: "note", for: Int.self) { value in
            Text(verbatim: "Note \(value.wrappedValue.map(String.init) ?? "none")")
        }
        let descriptor = WindowGroup<PresentedWindowContent<Int, Text>>._windows(of: group)[0]
        #expect(descriptor.id == "note" && descriptor.title == "Note")
        #expect(mount(descriptor.make(_WindowValueBox(nil))).semanticsTree().contains { $0.label == "Note none" })
        let box = _WindowValueBox(nil)
        box.value = 4
        #expect(mount(descriptor.make(box)).semanticsTree().contains { $0.label == "Note 4" })
        // With a default value, the window's content is the same type.
        let defaulted = WindowGroup(for: Int.self) { value in Text(verbatim: "Count \(value.wrappedValue)") } defaultValue: { 9 }
        let _: WindowGroup<PresentedWindowContent<Int, Text>> = defaulted
        #expect(mount(type(of: defaulted)._windows(of: defaulted)[0].make(_WindowValueBox(nil))).semanticsTree().contains { $0.label == "Count 9" })
    }

    @Test func aConfigurationUnderAvailabilityKeepsItsValuesAndDraws() throws {
        let configuration = StaticConfiguration(kind: "Tally", provider: TallyProvider()) { Text(verbatim: "\($0.count) done") }
            .configurationDisplayName("Tally")
        let limited: LimitedAvailabilityConfiguration = WidgetConfigurationBuilder.buildLimitedAvailability(configuration)
        #expect(limited._widgetInfo?.displayName == "Tally")
        // A modifier after it reaches the configuration it holds.
        let described = limited.description("Today's count")
        #expect(described._widgetInfo?.displayName == "Tally" && described._widgetInfo?.description == "Today's count")
        let view = try #require(limited._entryView(for: TallyEntry(date: Date(), count: 5)))
        #expect(mount(view).semanticsTree().contains { $0.label == "5 done" })
        // A widget's `if #available` builds and draws the configuration it chose.
        let body = try #require(TallyWidget().body as? any _EntryViewConfiguration)
        let chosen = try #require(body._entryView(for: TallyEntry(date: Date(), count: 7)))
        #expect(mount(chosen).semanticsTree().contains { $0.label == "7 done" })
    }

    @Test func erasedViewsShowWhatTheyHold() {
        let children = OutlineSubgroupChildren(VStack { Text(verbatim: "Leaf A"); Text(verbatim: "Leaf B") })
        let group = DisclosureGroup(isExpanded: .constant(true)) { children } label: { Text(verbatim: "Folder") }
        let _: DisclosureGroup<Text, OutlineSubgroupChildren> = group
        let tree = mount(group).semanticsTree()
        #expect(tree.contains { $0.label == "Leaf A" } && tree.contains { $0.label == "Leaf B" }, "\(tree.map(\.label))")
        let replaceable = mount(DebugReplaceableView(Text(verbatim: "Swapped"))).semanticsTree()
        #expect(replaceable.contains { $0.label == "Swapped" })
    }
}
#endif
