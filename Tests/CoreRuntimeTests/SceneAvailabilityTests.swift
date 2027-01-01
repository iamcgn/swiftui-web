// `if #available` in a `SceneBuilder` (buildLimitedAvailability and buildOptional), the scene
// modifiers a page accepts without effect, and small conformances (sw-scenes).
import Foundation
import Testing
import SwiftUI
import SwiftUIWebCore

#if !os(WASI)
@MainActor @SceneBuilder private func availableScenes() -> some Scene {
    WindowGroup(id: "main") { Color.red }
    if #available(macOS 13, iOS 16, *) {
        Window("Inspector", id: "inspector") { Color.blue }
    }
}

/// `Group: Scene`: its windows are its content's, in order, beside the scenes around it.
@MainActor @SceneBuilder private func groupedScenes() -> some Scene {
    Group {
        WindowGroup(id: "one") { Color.red }
        Window("Two", id: "two") { Color.blue }
    }
    WindowGroup(id: "three") { Color.green }
}

@Suite @MainActor struct SceneAvailabilityTests {
    private func title<S: Scene>(_ scene: S) -> String? { S._windows(of: scene).first?.title }

    /// SwiftUI's title forms for `WindowGroup` and `Window`: a `Text`, a localized key and any
    /// string, each kept as the title's text, beside the `String` form a literal still takes.
    @Test func windowTitleForms() {
        let board: Substring = "Board"[...]
        // One scene a statement, so each call resolves on its own.
        let literal = WindowGroup("Literal") { Color.red }
        let text = WindowGroup(Text("Text")) { Color.red }
        let key = WindowGroup(LocalizedStringKey("Key"), id: "key") { Color.red }
        let string = WindowGroup(board) { Color.red }
        let values = WindowGroup(Text("Values"), for: Int.self) { value in Text("\(value.wrappedValue ?? 0)") }
        let defaulted = WindowGroup(board, id: "board", for: Int.self) { value in Text("\(value.wrappedValue)") } defaultValue: { 1 }
        let made = WindowGroup(LocalizedStringKey("Made"), makeContent: { Color.red })
        let tools = Window(Text("Tools"), id: "tools") { Color.red }
        let palette = Window(LocalizedStringKey("Palette"), id: "palette") { Color.red }
        let boardWindow = Window(board, id: "boardWindow") { Color.red }
        let titles: [String?] = [title(literal), title(text), title(key), title(string), title(values), title(defaulted),
                                 title(made), title(tools), title(palette), title(boardWindow)]
        #expect(titles == ["Literal", "Text", "Key", "Board", "Values", "Board", "Made", "Tools", "Palette", "Board"])
        let windows = type(of: key)._windows(of: key)
        #expect(windows.first?.id == "key" && windows.first?.kind == .windowGroup)
        let valueType = type(of: defaulted)._windows(of: defaulted).first?.valueType
        #expect(valueType == Int.self)
    }

    @Test func aGroupOfScenesHasItsContentsWindows() {
        let scene = groupedScenes()
        let windows = type(of: scene)._windows(of: scene)
        #expect(windows.map(\.id) == ["one", "two", "three"])
        #expect(windows.map(\.kind) == [.windowGroup, .window, .windowGroup])
    }

    @Test func availabilityBlockAddsItsWindows() {
        let scene = availableScenes()
            .restorationBehavior(.disabled)
            .windowManagerRole(.principal)
        let windows = type(of: scene)._windows(of: scene)
        #expect(windows.map(\.id) == ["main", "inspector"])
        // A block that didn't run adds none.
        let none = SceneBuilder.buildOptional(nil)
        #expect(type(of: none)._windows(of: none).isEmpty)
        let some = SceneBuilder.buildOptional(SceneBuilder.buildLimitedAvailability(WindowGroup(id: "x") { Color.clear }))
        #expect(type(of: some)._windows(of: some).map(\.id) == ["x"])
        _ = [SceneRestorationBehavior.automatic, .disabled]
        _ = [WindowManagerRole.associated, .automatic, .principal]
    }

    @Test func smallConformances() {
        let placements: Set<ContainerBackgroundPlacement> = [.navigation, .tabView, .navigation]
        #expect(placements.count == 2)
        let press = KeyPress(phase: [.down, .up], key: KeyEquivalent("a"), characters: "a", modifiers: [])
        #expect(press.phase.debugDescription == "[.down, .up]")
        #expect(press.debugDescription.hasPrefix("KeyPress(phase: [.down, .up], key: \"a\""))
    }

    @Test func viewModifiersAccepted() {
        let runtime = Runtime()
        runtime.mount(Color.red
            .handlesExternalEvents(preferring: ["a"], allowing: ["*"])
            .frame(width: 20, height: 20))
        runtime.layout(in: CGSize(width: 100, height: 100))
        let hidden = Color.red.toolbarVisibility(.hidden, for: .windowToolbar)
        #expect((hidden as? ModifiedContent<Color, _ToolbarVisibilityModifier>)?.modifier.visibility == .hidden)
        // Accepted without effect: the view is unchanged.
        let url = URL(fileURLWithPath: "/notes.txt")
        #expect(Color.red.navigationDocument(url) as? Color == .red)
        #expect(Color.red.navigationDocument("notes", preview: SharePreview("Notes")) as? Color == .red)
        #expect(Color.red.handGestureShortcut(.primaryAction) as? Color == .red)
        let otherBar = Color.red.toolbarVisibility(.hidden, for: .bottomBar)
        #expect((otherBar as? ModifiedContent<Color, _ToolbarVisibilityModifier>)?.modifier.visibility == .automatic)
    }
}
#endif
