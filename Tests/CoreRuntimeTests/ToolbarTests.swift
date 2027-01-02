// Phase 6: `toolbar` items collected on the runtime; hosts painting chrome get a 52 pt bar with
// the title and the items, and the content is laid out below it.
import Testing
import SwiftUI
import SwiftUIWebHeadless

#if !os(WASI)
@MainActor private final class Counter { var taps = 0 }

/// Toolbar items returned in a `Group` (Mlem's `MarkAllAsReadButton`).
/// A custom content type whose body lists its items with no `Group`, as a `toolbar` closure does.
private struct ListedItems: ToolbarContent {
    let showsShare: Bool
    var body: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) { Button("Cancel") {} }
        if showsShare {
            ToolbarItem(placement: .primaryAction) { Button("Share") {} }
        }
        ToolbarItem(placement: .confirmationAction) { Button("Post") {} }
    }
}

/// A server name an ancestor puts in the environment, read by a toolbar's own content
/// (IceCubes' timeline title reads its `MastodonClient` so).
@Observable private final class ServerModel { var server = "mastodon.example" }

private struct ServerTitle: ToolbarContent {
    @Environment(ServerModel.self) private var model
    @Environment(\.locale) private var locale
    var body: some ToolbarContent {
        ToolbarItem(placement: .principal) { Text("\(model.server) \(locale.identifier)") }
    }
}

private struct TimelineScreen: View {
    var body: some View {
        Color.red.toolbar { ServerTitle() }
    }
}

private struct GroupedItems: ToolbarContent {
    var body: some ToolbarContent {
        Group {
            ToolbarItem(placement: .navigation) { Button("Back") {} }
            ToolbarItem(placement: .primaryAction) { Button("Action") {} }
        }
    }
}

@Suite @MainActor struct ToolbarTests {
    private static let bold13 = ResolvedFont(family: "system", size: 13, weight: .semibold, italic: false, textStyle: nil)
    private static let bold15 = ResolvedFont(family: "system", size: 15, weight: .semibold, italic: false, textStyle: nil)

    private func runtime<V: View>(_ view: V, chrome: Bool = true) -> Runtime {
        var entries: [String: RecordedTextEngine.Entry] = [:]
        for (word, width) in [("Action", 44.0), ("Back", 30.0), ("One", 26.0), ("Two", 28.0)] {
            entries[RecordedTextEngine.key(font: Self.bold13, width: nil, string: word)] = .init(width: width, height: 16, firstBaseline: 13, lastBaseline: 13)
        }
        entries[RecordedTextEngine.key(font: Self.bold15, width: nil, string: "Title")] = .init(width: 40, height: 18, firstBaseline: 15, lastBaseline: 15)
        let regular13 = ResolvedFont(family: "system", size: 13, weight: .regular, italic: false, textStyle: nil)
        for (word, width) in [("Find", 28.0), ("Idle", 26.0), ("Searching", 60.0), ("ap", 14.0)] {
            entries[RecordedTextEngine.key(font: regular13, width: nil, string: word)] = .init(width: width, height: 16, firstBaseline: 13, lastBaseline: 13)
        }
        let runtime = Runtime()
        runtime.textEngine = RecordedTextEngine(entries: entries)
        runtime.paintsWindowChrome = chrome
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 400, height: 200))
        return runtime
    }

    @Test func viewContentIsOneAutomaticGroup() {
        let counter = Counter()
        let runtime = runtime(Color.red.toolbar {
            Button("One") { counter.taps += 1 }
            Button("Two") {}
        })
        #expect(runtime.toolbarItems.map(\.placement) == [.automatic])
        let semantics = runtime.semanticsTree()
        let one = semantics.first { $0.label == "One" }
        #expect(one != nil && semantics.contains { $0.label == "Two" })
        if let frame = one?.frame {
            runtime.pointerDown(at: CGPoint(x: frame.midX, y: frame.midY))
            runtime.pointerUp(at: CGPoint(x: frame.midX, y: frame.midY))
        }
        #expect(counter.taps == 1)
    }

    @Test func aCustomContentsBodyListsItsItems() {
        let runtime = runtime(Color.red.toolbar { ListedItems(showsShare: false) })
        #expect(runtime.toolbarItems.map(\.placement) == [.cancellationAction, .confirmationAction])
        #expect(runtime.semanticsTree().contains { $0.label == "Post" })
        #expect(ListedItems(showsShare: true)._toolbarItems.count == 3)
    }

    @Test func aCustomContentReadsTheEnvironmentOfTheViewItIsIn() {
        let runtime = runtime(TimelineScreen().environment(ServerModel()).environment(\.locale, Locale(identifier: "fr_FR")))
        let texts = runtime.render(scale: 1).commands.compactMap { command -> String? in
            guard case .drawText(let text, _, _, _) = command else { return nil }
            return text
        }
        #expect(texts.contains("mastodon.example fr_FR"))
    }

    @Test func groupedItemsJoinTheBar() {
        let runtime = runtime(Color.red.toolbar {
            GroupedItems()
            ToolbarItemGroup { Button("One") {} }
        })
        #expect(runtime.toolbarItems.map(\.placement) == [.navigation, .primaryAction, .automatic])
        #expect(runtime.semanticsTree().contains { $0.label == "Action" })
    }

    @Test func itemsAreCollectedAndTheBarLaysOutAboveTheContent() {
        let counter = Counter()
        let runtime = runtime(Color.red._probe("content").navigationTitle("Title").toolbar {
            ToolbarItem(placement: .navigation) { Button("Back") { counter.taps += 10 } }
            ToolbarItem(placement: .primaryAction) { Button("Action") { counter.taps += 1 } }
            ToolbarItemGroup { Button("One") {}; Button("Two") {} }
        })
        #expect(runtime.toolbarItems.map(\.placement) == [.navigation, .primaryAction, .automatic])
        #expect(runtime.toolbarFrame == CGRect(x: 0, y: 0, width: 400, height: 52))
        #expect(runtime.probeFrames["content"] == CGRect(x: 0, y: 52, width: 400, height: 148))
        // The bar paints its background and hairline, then the platters and labels.
        let commands = runtime.render(scale: 2).commands.map(\.description)
        #expect(commands.contains("fillRect(0, 0, 400, 52) #FFFFFF") && commands.contains("fillRect(0, 51.5, 400, 0.5) #000000@0.12"))
        #expect(commands.contains { $0.hasPrefix("drawText(\"Title\"") } && commands.contains { $0.hasPrefix("drawText(\"Action\"") })
        // Leading item after the 8 pt margin, trailing items right-aligned 8 pt apart; 36 pt platters centred.
        let semantics = runtime.semanticsTree()
        let back = semantics.first { $0.label == "Back" }!.frame
        let action = semantics.first { $0.label == "Action" }!.frame
        let two = semantics.first { $0.label == "Two" }!.frame
        #expect(back.minX == 8 && back.midY == 26 && back.height == 36)
        #expect(two.maxX == 392 && action.maxX + 8 <= two.minX)
        // The bar's buttons are hit tested before the content and take clicks.
        let actionCentre = CGPoint(x: action.midX, y: action.midY)
        runtime.pointerDown(at: actionCentre)
        runtime.pointerUp(at: actionCentre)
        #expect(counter.taps == 1)
        #expect(runtime.interactiveNode(at: CGPoint(x: 200, y: 100)) == nil)
    }

    /// NSToolbar's title fields (macOS 27.0.1): alone 15 pt semibold with its baseline at 31.5,
    /// over a subtitle 13 pt bold at 24 with 11 pt regular at 38; 16 from the edge and 12 after
    /// a leading item.
    @Test func titleAndSubtitleInTheBar() {
        func texts<V: View>(_ view: V) -> [String] {
            let runtime = Runtime()
            runtime.textEngine = MetricsTextEngine()
            runtime.paintsWindowChrome = true
            runtime.mount(view)
            runtime.layout(in: CGSize(width: 400, height: 200))
            return runtime.render(scale: 2).commands.compactMap { command in
                guard case .drawText(let text, let font, let origin, _) = command, ["Inbox", "3 unread"].contains(text) else { return nil }
                return "\(text) \(font.size) \(font.weight) x\(origin.x) y\(origin.y)"
            }
        }
        let content = Color.red.navigationTitle("Inbox")
        let alone = ["Inbox 15.0 600 x16.0 y31.5"]
        #expect(texts(content.toolbar { ToolbarItem { Button("Action") {} } }) == alone)
        #expect(texts(content.navigationSubtitle("").toolbar { ToolbarItem { Button("Action") {} } }) == alone)
        #expect(texts(content.navigationSubtitle("3 unread").toolbar { ToolbarItem { Button("Action") {} } }) == ["Inbox 13.0 700 x16.0 y24.0", "3 unread 11.0 400 x16.0 y38.0"])
        // A 36 pt platter from 8, then 12.
        #expect(texts(content.navigationSubtitle("3 unread").toolbar { ToolbarItem(placement: .navigation) { Color.clear.frame(width: 36, height: 36) } }) == ["Inbox 13.0 700 x56.0 y24.0", "3 unread 11.0 400 x56.0 y38.0"])
    }

    /// Which title and subtitle the window takes (macOS 27.0.1's NSWindow).
    @Test func windowTitleAndSubtitle() {
        func titles<V: View>(_ view: V) -> [String?] {
            let runtime = runtime(view)
            return [runtime.toolbarTitle, runtime.toolbarSubtitle]
        }
        let inner = Color.red.navigationTitle("Inner")
        #expect(titles(inner.navigationSubtitle("inner").navigationTitle("Outer")) == ["Inner", "inner"])
        #expect(titles(VStack { inner.navigationSubtitle("inner"); Color.blue }.navigationSubtitle("outer")) == ["Inner", "outer"])
        #expect(titles(VStack { Color.red.navigationTitle("A").navigationSubtitle("a"); Color.red.navigationTitle("B").navigationSubtitle("b") }) == ["A", "a"])
        #expect(titles(NavigationStack { inner }.navigationTitle("Outer").navigationSubtitle("outer")) == ["Inner", "outer"])
        #expect(titles(NavigationSplitView { Color.red.navigationTitle("Side").navigationSubtitle("side") } detail: { inner.navigationSubtitle("inner") }) == ["Inner", "inner"])
        #expect(titles(NavigationSplitView { Color.red.navigationTitle("Side").navigationSubtitle("side") } detail: { Color.blue }) == [nil, nil])
        #expect(titles(inner.navigationSubtitle("")) == ["Inner", nil])
        func pushed<V: View>(_ page: V) -> Runtime {
            runtime(NavigationStack(path: .constant([1])) {
                inner.navigationSubtitle("inner").navigationDestination(for: Int.self) { _ in page }
            })
        }
        #expect([pushed(Color.blue.navigationTitle("Page")).toolbarTitle, pushed(Color.blue.navigationTitle("Page")).toolbarSubtitle] == ["Page", nil])
        #expect(pushed(Color.blue.navigationTitle("Page").navigationSubtitle("page")).toolbarSubtitle == "page")
        #expect([pushed(Color.blue).toolbarTitle, pushed(Color.blue).toolbarSubtitle] == ["Inner", nil])
    }

    @Test func searchableShowsAFieldInTheBarAndFiltersThroughItsBinding() {
        @MainActor final class Model: ObservableObject { @Published var query = "" }
        // `isSearching` is read inside the searchable view, as in SwiftUI.
        struct Status: View {
            @Environment(\.isSearching) private var searching
            var body: some View { Text(searching ? "Searching" : "Idle") }
        }
        struct Root: View {
            @ObservedObject var model: Model
            var body: some View {
                VStack { Status() }.searchable(text: $model.query, prompt: "Find")
            }
        }
        let model = Model()
        let runtime = runtime(Root(model: model))
        #expect(runtime.hasSearchField && runtime.toolbarFrame != nil)
        // The field's text line sits at the trailing end of the bar (10 pt inside its capsule),
        // centred on the bar, with the prompt as its placeholder.
        let field = runtime.semanticsTree().first { $0.role == .textField }
        #expect(field?.label == "Find" && field.map { $0.frame.maxX == 382 && $0.frame.midY == 26 } == true)
        // Typing through the host's hook edits the binding; the content reads isSearching.
        var commands = runtime.render(scale: 2).commands.map(\.description)
        #expect(commands.contains { $0.hasPrefix("drawText(\"Idle\"") })
        runtime.textField(field!.identifier, didChange: "ap")
        runtime.layout(in: CGSize(width: 400, height: 200))
        #expect(model.query == "ap")
        commands = runtime.render(scale: 2).commands.map(\.description)
        #expect(commands.contains { $0.hasPrefix("drawText(\"Searching\"") })
        // Without chrome the field is not shown but the modifier still registers.
        let plain = self.runtime(Root(model: model), chrome: false)
        #expect(plain.hasSearchField && plain.toolbarFrame == nil && !plain.semanticsTree().contains { $0.role == .textField })
    }

    @Test func noChromeNoBar() {
        let runtime = runtime(Color.red._probe("content").toolbar { ToolbarItem { Button("Action") {} } }, chrome: false)
        #expect(runtime.toolbarItems.count == 1 && runtime.toolbarFrame == nil)
        #expect(runtime.probeFrames["content"] == CGRect(x: 0, y: 0, width: 400, height: 200))
        #expect(!runtime.render(scale: 2).commands.map(\.description).contains { $0.hasPrefix("drawText(\"Action\"") })
    }

    @Test func hiddenToolbarAndUnmountedItems() {
        struct Host: View {
            @Binding var shown: Bool
            @Binding var hidden: Bool
            var body: some View {
                VStack {
                    if shown { Color.red.toolbar { ToolbarItem { Button("Action") {} } } }
                    Color.blue
                }
                .toolbar(hidden ? .hidden : .visible, for: .windowToolbar)
            }
        }
        @MainActor final class Model: ObservableObject { @Published var shown = true; @Published var hidden = false }
        let model = Model()
        struct Root: View {
            @ObservedObject var model: Model
            var body: some View { Host(shown: $model.shown, hidden: $model.hidden) }
        }
        let runtime = runtime(Root(model: model))
        #expect(runtime.toolbarFrame != nil)
        model.hidden = true
        runtime.layout(in: CGSize(width: 400, height: 200))
        #expect(runtime.toolbarFrame == nil)
        model.hidden = false
        model.shown = false
        runtime.layout(in: CGSize(width: 400, height: 200))
        #expect(runtime.toolbarItems.isEmpty && runtime.toolbarFrame == nil)
        // Accepted modifiers change nothing.
        _ = Color.red.toolbarBackground(.hidden, for: .windowToolbar).toolbarRole(.editor).toolbarTitleDisplayMode(.inline)
    }

    /// sw-label-forms: a label in a toolbar shows its icon alone with the title as help; the
    /// same label in the content shows title and icon.
    @Test func labelsInToolbarsShowTheIconAlone() {
        let runtime = Runtime()
        runtime.textEngine = MonospaceTextEngine()
        runtime.paintsWindowChrome = true
        runtime.mount(VStack {
            Label("Add", systemImage: "plus")._probe("content")
        }.toolbar {
            ToolbarItem(placement: .primaryAction) { Button(action: {}) { Label("Add", systemImage: "plus") } }
        })
        runtime.layout(in: CGSize(width: 400, height: 200))
        let commands = runtime.render(scale: 2).commands.map(\.description)
        #expect(commands.filter { $0.hasPrefix("drawText(\"Add\"") }.count == 1, "\(commands)")
        #expect(runtime.probeFrames["content"]?.width == 16.5 + 8 + 15)   // the plus glyph, 8, "Add" at 5 a character
        #expect(runtime.semanticsTree().contains { $0.role == .button })
    }

    /// sw-toolbar: `toolbarBackground` fills the painted bar with a style or hides its ground
    /// and hairline, `toolbarRole(.editor)` leads with the title, a customisable toolbar keeps
    /// `showsByDefault: false` items out until shown (a secondary click on the bar offers them),
    /// and a sheet's `toolbar` shows a bar across the sheet's top.
    @Test func backgroundsRolesCustomisationAndSheetBars() {
        let styled = runtime(Color.red.navigationTitle("Title").toolbar { ToolbarItem { Button("Action") {} } }.toolbarBackground(Color.blue, for: .windowToolbar))
        var commands = styled.render(scale: 2).commands.map(\.description)
        #expect(commands.contains { $0.hasPrefix("fillPath") && $0.hasSuffix("#0088FF") } && !commands.contains("fillRect(0, 0, 400, 52) #FFFFFF"), "\(commands.prefix(4))")
        let hidden = runtime(Color.red.navigationTitle("Title").toolbar { ToolbarItem { Button("Action") {} } }.toolbarBackground(.hidden))
        commands = hidden.render(scale: 2).commands.map(\.description)
        #expect(!commands.contains("fillRect(0, 0, 400, 52) #FFFFFF") && !commands.contains("fillRect(0, 51.5, 400, 0.5) #000000@0.12"))
        // The editor role: the title before the leading item.
        let editor = runtime(Color.red.navigationTitle("Title").toolbar { ToolbarItem(placement: .navigation) { Button("Back") {} } }.toolbarRole(.editor))
        let title = editor.semanticsTree().first { $0.label == "Title" }!.frame
        let back = editor.semanticsTree().first { $0.label == "Back" }!.frame
        #expect(title.minX < back.minX, "\(title) \(back)")
        // Customisation: "Two" hides by default; shown through the runtime it joins the bar.
        let custom = runtime(Color.red.toolbar(id: "main") {
            ToolbarItem(id: "one") { Button("One") {} }
            ToolbarItem(id: "two", showsByDefault: false) { Button("Two") {} }
        })
        #expect(custom.semanticsTree().contains { $0.label == "One" } && !custom.semanticsTree().contains { $0.label == "Two" })
        custom.setToolbarItem("two", visible: true, in: "main")
        custom.layout(in: CGSize(width: 400, height: 200))
        #expect(custom.semanticsTree().contains { $0.label == "Two" })
        // A secondary click on the bar's empty middle opens the menu of items (two toggles).
        custom.secondaryPointerDown(at: CGPoint(x: 200, y: 26))
        custom.layout(in: CGSize(width: 400, height: 200))
        #expect(custom.hasPresentations && custom.semanticsTree().filter { $0.role == .checkbox }.count == 2, "\(custom.semanticsTree().map(\.role))")
        // A sheet with a toolbar: its panel grows by the 52 pt bar and the item sits in it (the
        // sheet centred in the 200 pt window: the 112 pt panel starts at 44, the item 8 below).
        let sheet = runtime(Color.red.sheet(isPresented: .constant(true)) { Color.blue.frame(width: 100, height: 60).toolbar { ToolbarItem { Button("Action") {} } } })
        sheet.layout(in: CGSize(width: 400, height: 200))
        let action = sheet.semanticsTree().first { $0.label == "Action" }!.frame
        let panel = sheet.probeFrames["window.sheet"]!
        #expect(action.height == 36 && action.minY == panel.minY + 8 && panel.height == 112, "\(action) in \(panel)")
        #expect(sheet.toolbarFrame == nil)
    }

    @Test func zoomSourceItemsStayInTheBar() {
        let runtime = runtime(ZoomSourceToolbar())
        #expect(runtime.toolbarItems.map(\.placement) == [.primaryAction, .automatic])
        let semantics = runtime.semanticsTree()
        #expect(semantics.contains { $0.label == "Action" } && semantics.contains { $0.label == "One" })
    }
}

/// Toolbar items marked as zoom transition sources, as iOS 26 apps mark their bar buttons.
private struct ZoomSourceToolbar: View {
    @Namespace private var namespace
    var body: some View {
        Color.red.toolbar {
            ToolbarItem(placement: .primaryAction) { Button("Action") {} }
                .matchedTransitionSource(id: "action", in: namespace)
            ToolbarItemGroup { Button("One") {} }
                .matchedTransitionSource(id: 1, in: namespace)
        }
    }
}
#endif
