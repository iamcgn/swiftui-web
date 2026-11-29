// The iOS 27 toolbar and tab APIs PomPadDo reaches for: the overflow menu, item visibility
// priorities and the prominent tab role.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct PomPadDoAPIsTests {
    @Test func overflowContentIsOneTrailingMenu() {
        let menu = ToolbarOverflowMenu {
            Button("Archive") {}
            Button("Delete") {}
        }
        let items = menu._toolbarItems
        #expect(items.count == 1)
        #expect(items.first?.placement.name == "primaryAction" && items.first?.isGroup == false)
    }

    @Test func theBarShowsAMoreButtonForTheOverflowMenu() {
        struct Screen: View {
            var body: some View {
                NavigationStack {
                    Text("Tasks")
                        .navigationTitle("Inbox")
                        .toolbar {
                            ToolbarItemGroup(placement: .primaryAction) {
                                Button("Add") {}
                            }
                            .visibilityPriority(.high)
                            ToolbarOverflowMenu {
                                Button("Archive") {}
                            }
                        }
                }
            }
        }
        var environment = EnvironmentValues()
        environment.platformProfile = .iOS
        let runtime = Runtime(environment: environment)
        runtime.textEngine = MetricsTextEngine()
        runtime.mount(Screen())
        runtime.layout(in: CGSize(width: 390, height: 600))
        let labels = runtime.semanticsTree().map(\.label)
        #expect(labels.contains("Add"))
        #expect(labels.contains("More"))
        #expect(!labels.contains("Archive"))
    }

    @Test func anImageOnlyMenuReadsAsItsSymbol() {
        let runtime = Runtime()
        runtime.textEngine = MetricsTextEngine()
        runtime.mount(Menu { Button("Archive") {} } label: { Image(systemName: "ellipsis.circle") })
        runtime.layout(in: CGSize(width: 200, height: 100))
        let menu = runtime.semanticsTree().first { $0.role == .popUpButton }
        #expect(menu?.label == "More")
    }

    @Test func prioritiesOrderAndTheProminentRoleIsATab() {
        #expect(ToolbarItemVisibilityPriority.low < .automatic && ToolbarItemVisibilityPriority.automatic < .high)
        #expect(ToolbarItemVisibilityPriority(lowerThan: .low) < .low)
        #expect(ToolbarItemVisibilityPriority(higherThan: .automatic) < .high)
        #expect(ToolbarItemVisibilityPriority(higherThan: .automatic) > .automatic)
        let items = ToolbarItem(placement: .bottomBar) { Text("Sort") }.visibilityPriority(.low)._toolbarItems
        #expect(items.count == 1)
        struct Tabs: View {
            @State var selection = 0
            var body: some View {
                TabView(selection: $selection) {
                    Tab("Inbox", systemImage: "tray", value: 0, role: .prominent) { Text("Inbox") }
                    Tab("Today", systemImage: "calendar", value: 1) { Text("Today") }
                }
            }
        }
        let runtime = Runtime()
        runtime.textEngine = MetricsTextEngine()
        runtime.mount(Tabs())
        runtime.layout(in: CGSize(width: 390, height: 600))
        #expect(!runtime.render(scale: 1).commands.isEmpty)
    }
}
#endif
