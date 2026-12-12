// Tab view customization: tabs a customization hides or a default visibility hides leave the
// bar, the customization is Codable, tab modifiers keep a tab a tab, tabs without a role or a
// label, and the bottom accessory.
import WebFoundation
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Observable private final class CustomizedTabsModel: @unchecked Sendable {
    var selection = 0
    var customization = TabViewCustomization()
}

private struct CustomizedTabs: View {
    let model: CustomizedTabsModel
    var body: some View {
        TabView(selection: Binding(get: { model.selection }, set: { model.selection = $0 })) {
            Tab("Home", systemImage: "house", value: 0) { Text("Home content") }
                .customizationID("home")
            Tab("Alerts", systemImage: "bell", value: 1) { Text("Alerts content") }
                .customizationID("alerts")
            Tab("Extra", systemImage: "star", value: 2) { Text("Extra content") }
                .defaultVisibility(.hidden, for: .tabBar)
                .customizationID("extra")
        }
        .tabViewCustomization(Binding(get: { model.customization }, set: { model.customization = $0 }))
    }
}

private struct ModifiedTabs: View {
    @State var selection = 0
    @State var showsPopover = false
    var body: some View {
        TabView(selection: $selection) {
            Tab("One", systemImage: "1.circle", value: 0) { Text("One content")._probe("one") }
                .contextMenu { Button("Rename") {} }
                .popover(isPresented: $showsPopover) { Text("Popover") }
                .customizationBehavior(.reorderable, for: .sidebar)
            Tab("Two", systemImage: "2.circle", value: 1) { Text("Two content") }
                .swipeActions { Button("Delete") {} }
                .draggable("two")
                .dropDestination(for: String.self) { _ in }
                .springLoadingBehavior(.enabled)
                .sectionActions { Button("Add") {} }
            Tab("Gone", systemImage: "trash", value: 2) { Text("Gone content") }
                .hidden(true)
            Tab("Kept", systemImage: "tray", value: 3) { Text("Kept content") }
                .hidden(false)
            Tab(value: 4, role: .search) { Text("Search content") }
        }
    }
}

private struct AccessoryTabs: View {
    var isEnabled: Bool
    var body: some View {
        TabView {
            Tab("Home", systemImage: "house") { Text("Home content") }
            Tab("Library", systemImage: "books.vertical") { Text("Library content") }
        }
        .tabViewBottomAccessory(isEnabled: isEnabled) { _AccessoryPlacementProbe() }
    }
}

private struct _AccessoryPlacementProbe: View {
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement
    var body: some View {
        Color.clear.frame(width: placement == .expanded ? 40 : 20, height: 20)._probe("accessory")
    }
}

nonisolated private func tabValueType<C: TabContent>(_ content: C) -> C.TabValue.Type { C.TabValue.self }

@Suite @MainActor struct TabCustomizationTests {
    private let size = CGSize(width: 360, height: 260)

    private func tabNode(_ runtime: Runtime) -> TabViewNode {
        runtime.root.descendants(where: { $0 is TabViewNode }).first as! TabViewNode
    }

    @Test func aCustomizationHidesAndShowsTabs() {
        let model = CustomizedTabsModel()
        let runtime = Runtime()
        runtime.mount(CustomizedTabs(model: model))
        runtime.layout(in: size)
        // Extra is hidden by default; the others show.
        #expect(tabNode(runtime).tabs.map(\.title) == ["Home", "Alerts"])
        model.customization[tab: "extra"].tabBarVisibility = .visible
        model.customization[tab: "alerts"].tabBarVisibility = .hidden
        runtime.layout(in: size)
        #expect(tabNode(runtime).tabs.map(\.title) == ["Home", "Extra"])
        // The tags stay the tabs' values.
        #expect(tabNode(runtime).tabs.map(\.tag) == [AnyHashable(0), AnyHashable(2)])
        model.customization.resetVisibility()
        runtime.layout(in: size)
        #expect(tabNode(runtime).tabs.map(\.title) == ["Home", "Alerts"])
    }

    @Test func theCustomizationIsCodable() throws {
        var customization = TabViewCustomization()
        #expect(customization == TabViewCustomization())
        customization[tab: "home"].sidebarVisibility = .hidden
        customization[tab: "alerts"].tabBarVisibility = .visible
        customization[section: "library"] = TabViewCustomization.SectionCustomization(order: ["b", "a"])
        #expect(customization[section: "library"].tabOrder == ["b", "a"])
        #expect(customization[tab: "missing"].tabBarVisibility == .automatic)
        let data = try JSONEncoder().encode(customization)
        let decoded = try JSONDecoder().decode(TabViewCustomization.self, from: data)
        #expect(decoded == customization)
        #expect(decoded[tab: "home"].sidebarVisibility == .hidden)
        #expect(decoded[tab: "alerts"].tabBarVisibility == .visible)
        var section = decoded[section: "library"]
        section.resetTabOrder()
        #expect(section.tabOrder.isEmpty)
        customization.resetVisibility()
        customization.resetSectionOrder()
        #expect(customization[tab: "home"].sidebarVisibility == .automatic)
        #expect(TabCustomizationBehavior.reorderable != .disabled)
        #expect(TabSearchActivation.searchTabSelection != .automatic)
        #expect(TabViewBottomAccessoryPlacement.inline != .expanded)
        #expect(TabRole.search != .prominent)
    }

    @Test func modifiedTabsStayTabs() {
        let runtime = Runtime()
        runtime.mount(ModifiedTabs())
        runtime.layout(in: size)
        let node = tabNode(runtime)
        // A hidden tab leaves the bar; a search tab without a label is titled Search.
        #expect(node.tabs.map(\.title) == ["One", "Two", "Kept", "Search"])
        #expect(node.tabs.map(\.symbol) == ["1.circle", "2.circle", "tray", "magnifyingglass"])
        #expect(node.tabs.map(\.tag) == [AnyHashable(0), AnyHashable(1), AnyHashable(3), AnyHashable(4)])
        #expect(runtime.probeFrames["one"] != nil)
    }

    @Test func containersOfTabsAreTabContent() {
        let tabs = ForEach([1, 2], id: \.self) { value -> Tab<Int, Text, DefaultTabLabel> in
            Tab(String(value), systemImage: "circle", value: value) { Text("content") }
        }
        #expect(tabValueType(tabs) == Int.self)
        let optional: Tab<Int, Text, DefaultTabLabel>? = Tab("One", systemImage: "1.circle", value: 1) { Text("one") }
        #expect(tabValueType(optional) == Int.self)
        let named: Tab<String, Text, DefaultTabLabel> = Tab("One", systemImage: "1.circle", value: "one") { Text("one") }
        let grouped: Group<Tab<String, Text, DefaultTabLabel>> = Group { named }
        #expect(tabValueType(grouped) == String.self)
        let decimal: Tab<Double, Text, DefaultTabLabel> = Tab("One", systemImage: "1.circle", value: 1.5) { Text("one") }
        let section = TabSection("Section") { decimal }
        #expect(tabValueType(section) == Double.self)
        let unlabelled = Tab(value: 3) { Text("three") }
        #expect(unlabelled.role == nil)
        let positional = Tab { Text("four") } label: { Text("Four") }
        #expect(positional.value == nil)
    }

    @Test func theBottomAccessorySitsAboveTheBottomEdge() {
        let runtime = Runtime()
        runtime.textEngine = MetricsTextEngine()
        runtime.mount(AccessoryTabs(isEnabled: true))
        runtime.layout(in: size)
        // The accessory's content reads the expanded placement and sits above the bottom edge.
        let frame = runtime.probeFrames["accessory"]
        #expect(frame?.width == 40)
        #expect(frame.map { $0.maxY < size.height } == true)

        let hidden = Runtime()
        hidden.textEngine = MetricsTextEngine()
        hidden.mount(AccessoryTabs(isEnabled: false))
        hidden.layout(in: size)
        #expect(hidden.probeFrames["accessory"] == nil)
    }
}
#endif
