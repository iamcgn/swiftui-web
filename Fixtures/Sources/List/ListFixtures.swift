// List fixtures: the macOS inset list (default) with plain rows, taller rows, rows with
// controls, sections with headers and footers, list styles, row modifiers, data-driven lists
// and a behaviour fixture that changes the selection.
import SwiftUI
import FixtureKit

public struct ListItem: Identifiable, Hashable, Sendable {
    public let id: Int
    public let name: String
    public init(id: Int, name: String) { self.id = id; self.name = name }
    public static let fruits = [ListItem(id: 1, name: "Apple"), ListItem(id: 2, name: "Banana"), ListItem(id: 3, name: "Cherry")]
}

/// Drives `list/steps`.
@Observable
public final class ListSelectionModel {
    public var selection: Int? = nil
    public var items = ListItem.fruits
    public init() {}
}

/// Drives `list/multiselect`.
@Observable
public final class ListMultipleSelectionModel {
    public var selection: Set<Int> = []
    public init() {}
}

public enum ListFixtures {
    /// Row geometry: text rows, a tall row, a full-width row, a label and a toggle row.
    public static let basic = Fixture("list/basic", size: CGSize(width: 320, height: 260)) {
        List {
            Text("Apple").probe("row1")
            Text("Banana").probe("row2")
            Color.red.frame(height: 40).probe("tall")
            HStack { Text("Cherry").probe("wideText"); Spacer(); Text("A").probe("wideTrailing") }.probe("wide")
            Label("Title", image: "icon").probe("label")
            Toggle("Enabled", isOn: .constant(true)).probe("toggle")
        }
        .probe("list")
    }

    /// The basic list, disabled.
    public static let disabled = Fixture("list/disabled", size: CGSize(width: 320, height: 260)) {
        List {
            Text("Apple").probe("row1")
            Text("Banana").probe("row2")
            Color.red.frame(height: 40).probe("tall")
            HStack { Text("Cherry").probe("wideText"); Spacer(); Text("A").probe("wideTrailing") }.probe("wide")
            Label("Title", image: "icon").probe("label")
            Toggle("Enabled", isOn: .constant(true)).probe("toggle")
        }
        .disabled(true)
        .probe("list")
    }

    /// Sections with headers and footers, and the sectioned data forms.
    public static let sections = Fixture("list/sections", size: CGSize(width: 320, height: 300)) {
        List {
            Section("Fruits") {
                Text("Apple").probe("apple")
                Text("Banana").probe("banana")
            }
            .probe("fruits")
            Section {
                Text("Carrot").probe("carrot")
            } header: {
                Text("Vegetables").probe("vegHeader")
            } footer: {
                Text("Footer").probe("vegFooter")
            }
            .probe("vegetables")
            Section {
                Text("Cherry").probe("cherry")
            }
            .probe("plainSection")
        }
        .probe("list")
    }

    /// The list styles, each in its own 70 pt tall frame.
    public static let styles = Fixture("list/styles", size: CGSize(width: 320, height: 320)) { stylesBody() }

    @MainActor public static func stylesBody() -> some View {
        VStack(spacing: 8) {
            List { Text("Apple").probe("insetRow1"); Text("Banana").probe("insetRow2") }.listStyle(.inset).frame(height: 70).probe("inset")
            List { Text("Apple").probe("plainRow1"); Text("Banana").probe("plainRow2") }.listStyle(.plain).frame(height: 70).probe("plain")
            #if !os(iOS)   // macOS-only API (true on macOS, wasm and Linux); the iOS builds render only ios/ fixtures
            List { Text("Apple").probe("borderedRow1"); Text("Banana").probe("borderedRow2") }.listStyle(.bordered).frame(height: 70).probe("bordered")
            #endif
            List { Text("Apple").probe("sidebarRow1"); Text("Banana").probe("sidebarRow2") }.listStyle(.sidebar).frame(height: 70).probe("sidebar")
        }
        .probe("stack")
    }

    /// Row modifiers: insets, background, hidden separator; a data-driven list.
    public static let modifiers = Fixture("list/modifiers", size: CGSize(width: 320, height: 260)) {
        List {
            Text("Apple").listRowInsets(EdgeInsets(top: 2, leading: 30, bottom: 2, trailing: 10)).probe("inset")
            Text("Banana").listRowBackground(Color.yellow).probe("background")
            Text("Cherry").listRowSeparator(.hidden).probe("noSeparator")
            Text("Carrot").listRowSeparatorTint(Color.red).probe("tinted")
            ForEach(ListItem.fruits) { item in Text(item.name).probe("item\(item.id)") }
        }
        .probe("list")
    }

    /// Behaviour: selection follows the model; items can be removed.
    public static let steps = Fixture(
        "list/steps", size: CGSize(width: 320, height: 200),
        model: { ListSelectionModel() },
        steps: [
            FixtureStep("select") { $0.selection = 2 },
            FixtureStep("remove") { $0.items.removeFirst() },
            FixtureStep("deselect") { $0.selection = nil },
        ]
    ) { model in
        List(model.items, selection: Binding(get: { model.selection }, set: { model.selection = $0 })) { item in
            Text(item.name).probe("item\(item.id)")
        }
        .probe("list")
    }

    /// Separator tints by edge: a tint on a row's top edge alone, on its bottom edge alone, on
    /// both, and a bottom tint meeting the next row's top tint.
    public static let separatorEdges = Fixture("list/separator-edges", size: CGSize(width: 320, height: 320)) {
        List {
            Text("Apple").probe("r0")
            Text("Apple").listRowSeparatorTint(Color.red, edges: .top).probe("r1")
            Text("Apple").probe("r2")
            Text("Apple").listRowSeparatorTint(Color.blue, edges: .bottom).probe("r3")
            Text("Apple").probe("r4")
            Text("Apple").listRowSeparatorTint(Color.green).probe("r5")
            Text("Apple").probe("r6")
            Text("Apple").listRowSeparatorTint(Color.blue, edges: .bottom).probe("r7")
            Text("Apple").listRowSeparatorTint(Color.red, edges: .top).probe("r8")
            Text("Apple").probe("r9")
        }
        .probe("list")
    }

    /// `.visible` asked of rows where the style draws no line: the last row, the first row, the
    /// rows around a section header.
    public static let separatorVisible = Fixture("list/separator-visible", size: CGSize(width: 320, height: 320)) {
        List {
            Text("Apple").listRowSeparator(.visible).probe("r0")
            Text("Apple").probe("r1")
            Section("Fruit") {
                Text("Apple").listRowSeparator(.visible).probe("r2")
                Text("Apple").listRowSeparator(.visible).probe("r3")
            }
            Section("Fruit") {
                Text("Apple").probe("r4")
                Text("Apple").listRowSeparator(.visible).probe("r5")
            }
        }
        .probe("list")
    }

    /// Behaviour: `ScrollViewReader.scrollTo` on a list's rows, with and without an anchor.
    public static let scrollTo = Fixture(
        "list/scroll-to", size: CGSize(width: 300, height: 200),
        model: { ScrollTargetModel() },
        steps: [
            FixtureStep("row20") { $0.target = 20 },
            FixtureStep("row5-top") { $0.anchor = .top; $0.target = 5 },
            FixtureStep("row12-center") { $0.anchor = .center; $0.target = 12 },
            FixtureStep("row0") { $0.anchor = nil; $0.target = 0 },
        ]
    ) { model in
        ScrollViewReader { proxy in
            List {
                ForEach(0..<30, id: \.self) { index in
                    Text("Row").probe("row\(index)").id(index)
                }
            }
            .probe("list")
            .onChange(of: model.target) { _, target in
                if let target { proxy.scrollTo(target, anchor: model.anchor) }
            }
        }
    }

    /// Where a row's separator starts and ends on macOS: the rows of `ios/list/separator-leading`.
    public static let separatorLeading = Fixture("list/separator-leading", size: CGSize(width: 320, height: 360)) {
        List {
            Text("Apple").probe("r0")
            HStack { Color.red.frame(width: 30, height: 12); Text("Apple").probe("t1") }.probe("r1")
            Label { Text("Apple").probe("t2") } icon: { Color.blue.frame(width: 12, height: 12).probe("i2") }.probe("r2")
            HStack { Text("One").probe("t3"); Spacer(); Text("Apple") }.probe("r3")
            HStack { Color.red.frame(width: 30, height: 12); Text("Apple").probe("t4") }
                .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }.probe("r4")
            Text("Apple").alignmentGuide(.listRowSeparatorLeading) { $0[.leading] + 40 }.probe("r5")
            HStack { Text("Apple"); Spacer() }.alignmentGuide(.listRowSeparatorTrailing) { $0[.trailing] - 40 }.probe("r6")
            VStack(alignment: .leading) { Color.red.frame(width: 60, height: 8); Text("Apple").padding(.leading, 30).probe("t7") }.probe("r7")
            Color.green.frame(height: 12).probe("r8")
            Color.green.frame(height: 16.2).probe("r8b")
            Text("Apple").probe("r9")
        }
        .probe("list")
    }

    /// Two selected rows join into one band and keep the line between them.
    public static let multiselect = Fixture(
        "list/multiselect", size: CGSize(width: 320, height: 160),
        model: { ListMultipleSelectionModel() },
        steps: [
            FixtureStep("two") { $0.selection = [2, 3] },
            FixtureStep("apart") { $0.selection = [1, 3] },
        ]
    ) { model in
        List(["Apple", "Banana", "Cherry", "Date"].indices, id: \.self, selection: Binding(get: { model.selection }, set: { model.selection = $0 })) { index in
            Text(["Apple", "Banana", "Cherry", "Date"][index]).probe("row\(index)")
        }
        .probe("list")
    }

    public static let all: [Fixture] = [basic, sections, styles, modifiers, steps, multiselect, separatorEdges, separatorVisible, scrollTo, separatorLeading, disabled]
}
