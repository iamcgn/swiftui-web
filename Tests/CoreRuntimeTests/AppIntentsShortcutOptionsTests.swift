// AppIntents shortcut parameters, scene intents, packages and relevant intents (sw-frameworks):
// a shortcut keeps its parameter presentation with every option group the builder collected; a
// scene intent tells the page scene's delegate and navigates it when it runs; a package lists
// the packages it takes in; and the relevant intents manager keeps the latest list.
import Testing
import Foundation
import SwiftUI
import UIKit
import AppIntents
#if os(Linux)
import WebFoundation   // LocalizedStringResource
#endif

#if !os(WASI)
private struct Folder: AppEntity {
    let id: String
    @Property(title: "Name") var name: String

    init(id: String, name: String) {
        self.id = id
        self.name = name
    }

    static let all = [Folder(id: "inbox", name: "Inbox"), Folder(id: "work", name: "Work")]
    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Folder" }
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: LocalizedStringResource(stringLiteral: name)) }
    static var defaultQuery: FolderQuery { FolderQuery() }
}

private struct FolderQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [Folder] { Folder.all.filter { identifiers.contains($0.id) } }
    func suggestedEntities() async throws -> [Folder] { Folder.all }
}

private struct OpenFolderIntent: AppIntent {
    static var title: LocalizedStringResource { "Open Folder" }
    @Parameter(title: "Folder") var folder: Folder

    func perform() async throws -> some IntentResult { .result() }
}

private struct FolderShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: OpenFolderIntent(),
            phrases: ["Open \(\.$folder) in \(.applicationName)"],
            shortTitle: "Open Folder",
            systemImageName: "folder",
            parameterPresentation: ParameterPresentation(
                for: \.$folder,
                summary: Summary("Open \(\.$folder)"),
                optionsCollections: {
                    OptionsCollection(FolderQuery(), title: "Folders", systemImageName: "folder")
                    OptionsCollection(FolderQuery(), title: "Recent", systemImageName: "clock")
                }
            )
        )
    }
}

@MainActor private enum NavigationLog {
    static var navigated = 0
    static var told: [String] = []
}

private struct ShowInboxIntent: UISceneAppIntent {
    static var title: LocalizedStringResource { "Show Inbox" }

    @MainActor func performNavigation(forScene scene: UIScene) async throws { NavigationLog.navigated += 1 }
}

private final class InboxSceneDelegate: AppIntentSceneDelegate {
    init() {}

    func scene(_ scene: UIScene, willPerformAppIntent intent: any UISceneAppIntent) {
        NavigationLog.told.append(intent.contentIdentifier)
    }
}

private struct WeatherCityIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource { "City" }
}

private struct CorePackage: AppIntentsPackage {}

private struct AppPackage: AppIntentsPackage {
    static var includedPackages: [any AppIntentsPackage.Type] { [CorePackage.self] }
}

private struct ShortcutsExtension: AppIntentsExtension {}

@Suite(.serialized) @MainActor struct AppIntentsShortcutOptionsTests {
    @Test func shortcutKeepsItsParameterPresentation() throws {
        let shortcut = try #require(FolderShortcuts.appShortcuts.first)
        let presentation = try #require(shortcut._parameterPresentation)
        #expect(presentation.optionsCollections.map(\.title) == ["Folders", "Recent"])
        #expect(presentation.optionsCollections.map(\.systemImageName) == ["folder", "clock"])
        #expect(presentation.summary.hasPrefix("Open ${"))
        #expect(!presentation.parameter.isEmpty)
        #expect(shortcut.shortTitle?.key == "Open Folder")
    }

    @Test func summaryKeepsItsTable() {
        let summary = AppShortcutParameterPresentationSummary<OpenFolderIntent>("Open a folder", table: "Shortcuts")
        #expect(summary.text == "Open a folder")
        #expect(summary.table == "Shortcuts")
        let literal: AppShortcutParameterPresentationSummary<OpenFolderIntent> = "Open"
        #expect(literal.table == nil)
    }

    @Test func sceneIntentNavigatesThePageScene() async throws {
        NavigationLog.navigated = 0
        NavigationLog.told = []
        let scene = try #require(ShowInboxIntent().uiScene)
        let delegate = InboxSceneDelegate()
        let previous = scene.delegate
        scene.delegate = delegate
        defer { scene.delegate = previous }

        _ = try await ShowInboxIntent().perform()
        #expect(NavigationLog.navigated == 1)
        #expect(NavigationLog.told == [ShowInboxIntent.persistentIdentifier])
        #expect(ShowInboxIntent().contentIdentifier == ShowInboxIntent.persistentIdentifier)
    }

    @Test func packagesListWhatTheyTakeIn() {
        #expect(CorePackage.includedPackages.isEmpty)
        #expect(AppPackage.includedPackages.count == 1)
        #expect(AppPackage.includedPackages.map { ObjectIdentifier($0) } == [ObjectIdentifier(CorePackage.self)])
        _ = ShortcutsExtension().configuration
    }

    @Test func relevantIntentsManagerKeepsTheLatestList() async throws {
        let morning = Date(timeIntervalSince1970: 1_800_000_000)
        let intents = [
            RelevantIntent(WeatherCityIntent(), widgetKind: "Weather", relevance: .location(inferred: .home)),
            RelevantIntent(WeatherCityIntent(), widgetKind: "Weather", relevance: .date(from: morning, to: morning.addingTimeInterval(3600))),
        ]
        try await RelevantIntentManager.shared.updateRelevantIntents(intents)
        #expect(RelevantIntentManager.shared._relevantIntents.map(\.widgetKind) == ["Weather", "Weather"])
        #expect(RelevantIntentManager.shared._relevantIntents.first?.relevance == .location(inferred: .home))
        #expect(intents[0].debugDescription.contains("Weather"))

        try await RelevantIntentManager.shared.updateRelevantIntents([])
        #expect(RelevantIntentManager.shared._relevantIntents.isEmpty)
    }
}
#endif
