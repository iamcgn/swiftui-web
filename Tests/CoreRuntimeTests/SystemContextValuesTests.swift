// The builders' fixed arities (commands, toolbar items), toolbar customization defaults, the
// system environment values with the modifiers that set them, and label icon metrics.
import WebFoundation
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct SystemContextValuesTests {
    final class Box: @unchecked Sendable { var environment: EnvironmentValues? }

    struct Reader: View {
        let box: Box
        @Environment(\.self) private var environment
        var body: some View {
            box.environment = environment
            return Color.clear
        }
    }

    private func read<V: View>(_ wrap: (Reader) -> V) -> EnvironmentValues? {
        let box = Box()
        let runtime = Runtime()
        runtime.mount(wrap(Reader(box: box)))
        runtime.layout(in: CGSize(width: 200, height: 200))
        return box.environment
    }

    @Test func defaults() {
        let environment = read { $0 }
        #expect(environment?.sidebarRowSize == .medium)
        #expect(environment?.textSelectionAffinity == .automatic)
        #expect(environment?.writingToolsBehavior == nil)
        #expect(environment?.labelIconToTitleSpacing == nil)
        #expect(environment?.labelReservedIconWidth == nil)
        #expect(environment?.toolbarLabelStyle == nil)
        #expect(environment?.findContext == nil)
        #expect(environment?.documentConfiguration == nil)
        #expect(environment?.isFocusEffectEnabled == true)
        #expect(environment?.keyboardShortcut == nil)
        #expect(environment?.navigationLinkIndicatorVisibility == .automatic)
        #expect(environment?.searchSuggestionsPlacement == .automatic)
        #expect(environment?.isUserAuthenticationEnabled == true)
        #expect(environment?.supportsRemoteScenes == false)
    }

    @Test func modifiersSetValues() {
        let environment = read { reader in
            reader
                .textSelectionAffinity(.upstream)
                .writingToolsBehavior(.limited)
                .writingToolsAffordanceVisibility(.hidden)
                .labelIconToTitleSpacing(4)
                .labelReservedIconWidth(28)
                .navigationLinkIndicatorVisibility(.hidden)
                .focusEffectDisabled()
                .keyboardShortcut("k", modifiers: [.command, .shift])
                .environment(\.sidebarRowSize, .large)
                .fileDialogBrowserOptions([.includeHiddenFiles, .displayFileExtensions])
                .fileDialogMessage("Pick a file")
                .fileDialogConfirmationLabel(Text("Open"))
                .fileExporterFilenameLabel("Export As:")
                .fileDialogDefaultDirectory(nil)
        }
        #expect(environment?.textSelectionAffinity == .upstream)
        #expect(environment?.writingToolsBehavior == .limited)
        #expect(environment?.labelIconToTitleSpacing == 4)
        #expect(environment?.labelReservedIconWidth == 28)
        #expect(environment?.navigationLinkIndicatorVisibility == .hidden)
        #expect(environment?.isFocusEffectEnabled == false)
        #expect(environment?.keyboardShortcut == KeyboardShortcut("k", modifiers: [.command, .shift]))
        #expect(environment?.sidebarRowSize == .large)
    }

    @Test func optionSets() {
        let browsing: FileDialogBrowserOptions = [.enumeratePackages, .includeHiddenFiles]
        #expect(browsing.contains(.includeHiddenFiles) && !browsing.contains(.displayFileExtensions))
        let options: ToolbarCustomizationOptions = [.alwaysAvailable]
        #expect(options.contains(.alwaysAvailable) && options.rawValue != 0)
        #expect(ToolbarLabelStyle.iconOnly != ToolbarLabelStyle.titleAndIcon)
        #expect(WritingToolsBehavior.complete != WritingToolsBehavior.disabled)
    }

    struct ThreeMenus: Commands {
        let showsHelp: Bool
        var body: some Commands {
            CommandMenu("One") { Button("A") {} }
            CommandMenu("Two") { Button("B") {} }
            CommandGroup(after: .help) { Button("C") {} }
            if showsHelp {
                CommandMenu("Extra") { Button("D") {} }
            }
        }
    }

    @Test func commandsBuilderArities() {
        #expect(ThreeMenus(showsHelp: false)._commandMenus.count == 3)
        #expect(ThreeMenus(showsHelp: true)._commandMenus.map(\.title) == ["One", "Two", nil, "Extra"])
    }

    /// Commands whose body is an optional menu, one of two menus, and a group holding an `if let`.
    struct OptionalMenus: Commands {
        let extra: CommandMenu<Button<Text>>?
        let useFirst: Bool
        let title: String?
        var choice: _ConditionalContent<CommandMenu<Button<Text>>, CommandMenu<Button<Text>>> {
            useFirst ? .init(storage: .trueContent(CommandMenu("First") { Button("1") {} }))
                : .init(storage: .falseContent(CommandMenu("Second") { Button("2") {} }))
        }
        var body: some Commands {
            extra
            choice
            Group {
                if let title {
                    CommandMenu(title) { Button("T") {} }
                }
            }
        }
    }

    @Test func optionalAndConditionalCommands() {
        // As SwiftUI's, an optional of commands and a choice between two are commands: nil adds
        // no menu, and the choice adds the branch it holds.
        let none = OptionalMenus(extra: nil, useFirst: true, title: nil)._commandMenus.map(\.title)
        #expect(none == ["First"])
        let all = OptionalMenus(extra: CommandMenu("Extra") { Button("E") {} }, useFirst: false, title: "Named")._commandMenus.map(\.title)
        #expect(all == ["Extra", "Second", "Named"])
    }

    /// Toolbar content whose body is an optional item and a choice between two.
    struct OptionalItems: ToolbarContent {
        let share: ToolbarItem<Never, Text>?
        let editing: Bool
        let title: String?
        var choice: _ConditionalContent<ToolbarItem<Never, Text>, ToolbarItem<Never, Text>> {
            editing ? .init(storage: .trueContent(ToolbarItem(placement: .confirmationAction) { Text("Done") }))
                : .init(storage: .falseContent(ToolbarItem(placement: .primaryAction) { Text("Edit") }))
        }
        var body: some ToolbarContent {
            share
            choice
            if let title {
                ToolbarItem(placement: .principal) { Text(title) }
            }
        }
    }

    @Test func optionalAndConditionalToolbarContent() {
        let none = OptionalItems(share: nil, editing: true, title: nil)._toolbarItems.map(\.placement)
        #expect(none == [.confirmationAction])
        let all = OptionalItems(share: ToolbarItem(placement: .bottomBar) { Text("Share") }, editing: false, title: "Title")._toolbarItems.map(\.placement)
        #expect(all == [.bottomBar, .primaryAction, .principal])
        // A customizable item's optional and choice are customizable content too.
        let customizable: ToolbarItem<String, Text>? = ToolbarItem(id: "share") { Text("Share") }
        let customizableItems = customizableContent(customizable)._toolbarItems
        #expect(customizableItems.count == 1)
        let missing: ToolbarItem<String, Text>? = nil
        let missingItems = customizableContent(missing)._toolbarItems
        #expect(missingItems.isEmpty)
    }

    private func customizableContent<C: CustomizableToolbarContent>(_ content: C) -> C { content }

    @ToolbarContentBuilder private func toolbarItems(extra: Bool) -> some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) { Text("Edit") }
        ToolbarItem(placement: .principal) { Text("Title") }
        ToolbarItem(placement: .topBarTrailing) { Text("Add") }
        if extra {
            ToolbarItem(placement: .bottomBar) { Text("More") }
        }
    }

    @Test func toolbarBuilderArities() {
        #expect(toolbarItems(extra: false)._toolbarItems.count == 3)
        #expect(toolbarItems(extra: true)._toolbarItems.count == 4)
    }

    @Test func defaultCustomization() {
        let hidden = ToolbarItem(id: "share") { Text("Share") }.defaultCustomization(.hidden, options: .alwaysAvailable)
        #expect(hidden._toolbarItems.map(\.showsByDefault) == [false])
        let shown = ToolbarItem(id: "share", showsByDefault: false) { Text("Share") }.defaultCustomization(.visible)
        #expect(shown._toolbarItems.map(\.showsByDefault) == [true])
        let kept = ToolbarItem(id: "share", showsByDefault: false) { Text("Share") }.defaultCustomization().customizationBehavior(.reorderable)
        #expect(kept._toolbarItems.map(\.showsByDefault) == [false])
    }

    @Test func labelIconMetrics() {
        func frames(_ spacing: CGFloat?, _ width: CGFloat?) -> (icon: CGRect, title: CGRect) {
            let label = Label {
                Color.blue.frame(width: 20, height: 10)._probe("title")
            } icon: {
                Color.red.frame(width: 10, height: 10)._probe("icon")
            }
            .labelStyle(.titleAndIcon)
            let runtime = Runtime()
            if let spacing, let width {
                runtime.mount(label.labelIconToTitleSpacing(spacing).labelReservedIconWidth(width).fixedSize())
            } else if let spacing {
                runtime.mount(label.labelIconToTitleSpacing(spacing).fixedSize())
            } else {
                runtime.mount(label.fixedSize())
            }
            runtime.layout(in: CGSize(width: 300, height: 100))
            return (runtime.probeFrames["icon"] ?? .zero, runtime.probeFrames["title"] ?? .zero)
        }
        let spaced = frames(7, nil)
        #expect(spaced.title.minX - spaced.icon.maxX == 7)
        // A 30 pt slot centres the 10 pt icon: 10 before it, 10 after, then the spacing.
        let reserved = frames(7, 30)
        #expect(reserved.title.minX - reserved.icon.maxX == 17)
        let standard = frames(nil, nil)
        #expect(standard.title.minX > standard.icon.maxX)
    }

    @Test func documentConfiguration() {
        let configuration = DocumentConfiguration(fileURL: nil, isEditable: true)
        #expect(configuration.isEditable && configuration.fileURL == nil)
    }
}
#endif

#if os(Linux)
/// fileDialogURLEnabled(_:) is accepted, and its test reaches the host's open request (a browser's
/// file picker takes no test over each file; a macOS host's panel does); on Linux and wasm it
/// takes WebFoundation's Predicate.
@Suite @MainActor struct FileDialogURLEnabledTests {
    @Test func predicateIsAccepted() {
        let runtime = Runtime()
        runtime.mount(Color.clear.frame(width: 10, height: 10)
            .fileDialogURLEnabled(WebFoundation.Predicate { (url: URL) in url.pathExtension == "txt" })
            ._probe("dialog"))
        runtime.layout(in: CGSize(width: 50, height: 50))
        #expect(runtime.probeFrames["dialog"] != nil)
    }

    /// The test reaches the host's open request, so a macOS host's panel can grey out the files it
    /// rejects (#905); with no modifier the request carries none.
    @Test func theImportersRequestCarriesTheTest() {
        for filtered in [true, false] {
            let runtime = Runtime()
            var requests: [HostFileOpenRequest] = []
            runtime.fileOpenHandler = { request, completion in
                requests.append(request)
                completion([])
            }
            let importer = Color.clear.frame(width: 10, height: 10)
                .fileImporter(isPresented: .constant(true), allowedContentTypes: [.plainText]) { _ in }
            if filtered {
                runtime.mount(importer.fileDialogURLEnabled(WebFoundation.Predicate { (url: URL) in url.lastPathComponent == "allowed.txt" }))
            } else {
                runtime.mount(importer)
            }
            for _ in 0..<3 { runtime.layout(in: CGSize(width: 50, height: 50)) }
            #expect(requests.count == 1)
            let request = requests.first
            if filtered {
                let test = request?.isURLEnabled
                #expect(test?(URL(fileURLWithPath: "/notes/allowed.txt")) == true)
                #expect(test?(URL(fileURLWithPath: "/notes/other.txt")) == false)
            } else {
                #expect(request != nil && request?.isURLEnabled == nil)
            }
        }
    }
}
#endif
