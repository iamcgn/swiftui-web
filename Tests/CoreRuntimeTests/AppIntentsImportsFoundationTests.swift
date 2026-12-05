// A file with only `import AppIntents` names Foundation's `LocalizedStringResource`, as on iOS,
// where AppIntents re-exports Foundation (CriticalMaps' shortcuts give a `shortTitle` that way),
// and a package's `bundle: .module` names its resource bundle (CriticalMaps' intent titles).
#if !os(WASI)
import AppIntents
import Testing

private struct ObservationModeIntent: AppIntent {
    #if os(Linux)
    static let title = LocalizedStringResource("intent.title", defaultValue: "Toggle Observation Mode", bundle: .module)
    #else
    static let title = LocalizedStringResource("intent.title", defaultValue: "Toggle Observation Mode")
    #endif
    func perform() async throws -> some IntentResult { .result() }
}

private struct ObservationShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: ObservationModeIntent(), phrases: ["Toggle observation mode in \(.applicationName)"],
                    shortTitle: LocalizedStringResource("shortcut.title", defaultValue: "Observation Mode"),
                    systemImageName: "eye")
    }
}

struct AppIntentsImportsFoundationTests {
    @Test func aShortcutsTitleIsAStringResource() {
        let shortcut = ObservationShortcuts.appShortcuts[0]
        #expect(shortcut.systemImageName == "eye")
        #expect(shortcut.shortTitle?.key == "shortcut.title")
    }

    #if os(Linux)
    @Test func aModuleBundleResolvesLikeTheMainBundle() {
        let title = ObservationModeIntent.title
        #expect(title.bundle == .module)
        #expect(title.bundle == .main)
        #expect("\(title)" == "Toggle Observation Mode")
    }
    #endif
}
#endif
