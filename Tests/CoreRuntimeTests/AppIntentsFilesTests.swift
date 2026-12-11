// AppIntents' files, URL intents, Spotlight-keyed properties and UIKit views
// (Sources/AppIntents/FilesAndIndexing.swift, UIKitViews.swift): an intent file round-trips
// through Codable and lands on disk for code that wants a URL, `OpenURLIntent` takes an
// entity's, case's or intent's URL, a property may name its Spotlight attribute, and the Siri
// tip and Shortcuts button stay hidden on the web.
import WebFoundation
import Testing
import UIKit
import CoreSpotlight
import AppIntents

private enum Pace: String, URLRepresentableEnum {
    case slow, fast
    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Pace" }
    static var caseDisplayRepresentations: [Pace: DisplayRepresentation] { [.slow: "Slow", .fast: "Fast"] }
    static var urlRepresentation: URLRepresentation { "https://example.com/pace/\(.rawValue)" }
}

private struct Route: URLRepresentableEntity {
    let id: String
    @Property(title: "Name", indexingKey: \.displayName) var name: String
    @Property(customIndexingKey: CSCustomAttributeKey(keyName: "routeGrade")!) var grade: Int

    init(id: String, name: String, grade: Int) {
        self.id = id
        self.name = name
        self.grade = grade
    }

    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Route" }
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: LocalizedStringResource(stringLiteral: name)) }
    static var defaultQuery: RouteQuery { RouteQuery() }
    static var urlRepresentation: URLRepresentation { "https://example.com/route/\(.id)" }
}

private struct RouteQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [Route] { [] }
}

private struct ShowPaceIntent: URLRepresentableIntent {
    static var title: LocalizedStringResource { "Show Pace" }
    @Parameter(title: "Pace", default: .fast) var pace: Pace
    static var urlRepresentation: URLRepresentation { "https://example.com/show?pace=\(\.$pace)" }
}

@Suite struct AppIntentsFilesTests {
    @Test func openURLIntentTakesTheURLOfWhatItIsGiven() {
        let route = Route(id: "r1", name: "Ridge", grade: 5)
        #expect(OpenURLIntent(urlRepresentable: route).url.absoluteString == "https://example.com/route/r1")
        #expect(OpenURLIntent(urlRepresentable: Pace.slow).url.absoluteString == "https://example.com/pace/slow")
        #expect(OpenURLIntent(urlRepresentable: ShowPaceIntent()).url.absoluteString == "https://example.com/show?pace=fast")
    }

    @Test func indexedPropertiesKeepTheirValues() {
        let route = Route(id: "r2", name: "Gully", grade: 3)
        #expect(route.name == "Gully")
        #expect(route.grade == 3)
        #expect(route.$name.title.key == "Name")
        #expect(route.$grade.title.key == "routeGrade")
    }

    @Test func customAttributeKeysRefuseReservedNames() {
        #expect(CSCustomAttributeKey(keyName: "") == nil)
        #expect(CSCustomAttributeKey(keyName: "a:b") == nil)
        #expect(CSCustomAttributeKey(keyName: "_private") == nil)
        let key = CSCustomAttributeKey(keyName: "tags", searchable: true, searchableByDefault: true, unique: false, multiValued: true)!
        #expect(key.isSearchableByDefault && key.isMultiValued && !key.isUnique)
        #expect(key == CSCustomAttributeKey(keyName: "tags"))

        let attributes = CSSearchableItemAttributeSet()
        attributes.setValue("climbing", forCustomKey: key)
        #expect(attributes.value(forCustomKey: key) as? String == "climbing")
        attributes.setValue(nil, forCustomKey: key)
        #expect(attributes.value(forCustomKey: key) == nil)
    }

    @Test func fileErrorsCarryAppleCodes() {
        let error = IntentFile.IntentFileError.failedToLoadFile
        #expect(error.errorCode == 1)
        #expect(IntentFile.IntentFileError.failedToLoadData.errorCode == 0)
        #expect(IntentFile.IntentFileError.errorDomain == "AppIntents.IntentFile.IntentFileError")
    }

    @Test func aFileRoundTripsThroughCodable() throws {
        var file = IntentFile(data: Data("hello".utf8), filename: "note.txt", type: .plainText)
        file.removedOnCompletion = true
        let decoded = try JSONDecoder().decode(IntentFile.self, from: JSONEncoder().encode(file))
        #expect(decoded.filename == "note.txt")
        #expect(decoded.type == .plainText)
        #expect(decoded.data == Data("hello".utf8))
        #expect(decoded.removedOnCompletion)

        let linked = IntentFile(fileURL: URL(fileURLWithPath: "/tmp/photo.png"))
        let decodedLink = try JSONDecoder().decode(IntentFile.self, from: JSONEncoder().encode(linked))
        #expect(decodedLink.fileURL?.path == "/tmp/photo.png")
        #expect(decodedLink.filename == "photo.png")
    }

    #if !os(WASI)
    @Test func aFileLandsOnDiskAndACopyIsRemoved() async throws {
        let directory = FileManager.default.temporaryDirectory
        let file = IntentFile(data: Data("route".utf8), filename: "intent-file-\(UUID().uuidString).txt")
        let written = try await file.file(destinationDirectory: directory)
        defer { try? FileManager.default.removeItem(at: written) }
        #expect(try Data(contentsOf: written) == Data("route".utf8))

        let seen = try await file.withFile { url, openedInPlace in
            (url, openedInPlace, try Data(contentsOf: url))
        }
        #expect(!seen.1)
        #expect(seen.2 == Data("route".utf8))
        #expect(!FileManager.default.fileExists(atPath: seen.0.path))

        let inPlace = IntentFile(fileURL: written)
        let opened = try await inPlace.withFile(allowOpenInPlace: true) { url, openedInPlace in (url, openedInPlace) }
        #expect(opened.0 == written && opened.1)
        // A copy of a file already in the temporary directory never replaces it.
        let copied = try await inPlace.withFile { url, _ in url }
        #expect(copied != written)
        #expect(FileManager.default.fileExists(atPath: written.path))
    }
    #endif
}

@Suite @MainActor struct AppIntentsUIKitViewTests {
    @Test func theSiriTipStaysHiddenAndKeepsItsIntent() {
        let tip = SiriTipUIView(style: .dark)
        #expect(tip.style == .dark)
        #expect(tip.isHidden)
        #expect(tip.allowsDismissal && tip.isPresented)
        #expect(tip.intrinsicContentSize == .zero)
        #expect(tip.sizeThatFits(CGSize(width: 300, height: 80)) == .zero)
        tip.setIntent(intent: ShowPaceIntent())
        #expect(tip.intentIdentifier == ShowPaceIntent.persistentIdentifier)
        tip.allowsDismissal = false
        #expect(!tip.allowsDismissal)
    }

    @Test func theShortcutsButtonStaysHidden() {
        let button = ShortcutsUIButton(style: .darkOutline)
        #expect(button.style == .darkOutline)
        #expect(button.isHidden)
        #expect(button.sizeThatFits(CGSize(width: 200, height: 50)) == .zero)
        button.addTarget(nil, action: Selector(("openShortcuts")), for: .touchUpInside)
    }
}
