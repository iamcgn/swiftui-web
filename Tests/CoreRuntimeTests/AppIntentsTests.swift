// AppIntents (sw-frameworks): an intent's parameters hold what the app set, else their default,
// else nil when optional; running it returns its result; entities and enumerations show
// themselves; a summary and a shortcut phrase keep their text; asking the user for a value
// throws, since no one can be asked on the web; and a button or toggle made with an intent runs
// the intent's perform() when pressed.
import Testing
import Foundation
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless
import AppIntents
#if os(Linux)
import WebFoundation   // LocalizedStringResource
#endif

#if !os(WASI)
@MainActor private final class IntentLog {
    static let shared = IntentLog()
    var entries: [String] = []
    func add(_ entry: String) { entries.append(entry) }
}

private enum Mood: String, AppEnum {
    case calm, busy

    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Mood" }
    static var caseDisplayRepresentations: [Mood: DisplayRepresentation] {
        [.calm: DisplayRepresentation(title: "Calm", image: .init(systemName: "leaf")), .busy: "Busy"]
    }
}

private struct Note: AppEntity {
    let id: String
    @Property(title: "Text") var text: String

    init(id: String, text: String) {
        self.id = id
        self.text = text
    }

    static let all = [Note(id: "a", text: "Milk"), Note(id: "b", text: "Bread")]
    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Note" }
    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: LocalizedStringResource(stringLiteral: text), subtitle: LocalizedStringResource(stringLiteral: "Note " + id))
    }
    static var defaultQuery: NoteQuery { NoteQuery() }
}

private struct NoteQuery: EntityStringQuery {
    func entities(for identifiers: [String]) async throws -> [Note] { Note.all.filter { identifiers.contains($0.id) } }
    func entities(matching string: String) async throws -> [Note] { Note.all.filter { $0.text.contains(string) } }
    func suggestedEntities() async throws -> [Note] { Note.all }
}

private struct LogIntent: AppIntent {
    static var title: LocalizedStringResource { "Log a mood" }
    static var description: IntentDescription? { IntentDescription("Writes a mood down.", categoryName: "Journal") }

    @Parameter(title: "Mood", default: .calm) var mood: Mood
    @Parameter(title: "Note") var note: Note?
    @Parameter(title: "Times", default: 1, controlStyle: .stepper, inclusiveRange: (1, 5)) var times: Int
    @Parameter(title: "Name", requestValueDialog: "Whose mood?") var name: String

    static var parameterSummary: some ParameterSummary {
        Summary("Log \(\.$mood) for \(\.$name)") {
            \.$times
            \.$note
        }
    }

    init() {}
    init(mood: Mood, name: String) {
        self.mood = mood
        self.name = name
    }

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let line = "\(name) \(mood.rawValue) x\(times) \(note?.text ?? "-")"
        await IntentLog.shared.add(line)
        return .result(value: line, dialog: "Logged \(name)")
    }
}

private struct PingIntent: AppIntent {
    static var title: LocalizedStringResource { "Ping" }
    @Parameter(title: "Label", default: "ping") var label: String
    init() {}
    func perform() async throws -> some IntentResult {
        await IntentLog.shared.add(label)
        return .result()
    }
}

private struct Shortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: LogIntent(), phrases: ["Log my mood in \(.applicationName)", "\(.applicationName) mood"],
                    shortTitle: "Log mood", systemImageName: "face.smiling")
        AppShortcut(intent: PingIntent(), phrases: ["Ping \(.applicationName)"])
    }
}

@Suite(.serialized) @MainActor struct AppIntentsTests {
    private func render<V: View>(_ view: V) -> Runtime {
        let runtime = Runtime()
        runtime.textEngine = MetricsTextEngine()
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 320, height: 480))
        _ = runtime.render(scale: 2)
        return runtime
    }

    /// Lets the tasks a press started run.
    private func settle(until count: Int) async {
        for _ in 0..<200 where IntentLog.shared.entries.count < count { await Task.yield() }
    }

    @Test func parametersHoldWhatTheAppSetElseTheirDefault() async throws {
        let intent = LogIntent(mood: .busy, name: "Sam")
        #expect(intent.mood == .busy)
        #expect(intent.times == 1)
        #expect(intent.note == nil)
        #expect(intent.$note.isOptional)
        #expect(!intent.$name.isOptional)
        #expect(intent.$mood.title.key == "Mood")
        #expect(intent.$times.valueState == .set(1))
        #expect(LogIntent().$name.valueState == .unset)
        #expect(LogIntent().mood == .calm)

        intent.note = Note.all[1]
        intent.times = 3
        let result = try await intent.perform()
        #expect(result.value == "Sam busy x3 Bread")
        #expect(try await intent() == "Sam busy x3 Bread")
        #expect(LogIntent.title.key == "Log a mood")
        #expect(LogIntent.description?.categoryName?.key == "Journal")
        #expect(LogIntent.persistentIdentifier == "LogIntent")
        #expect(!LogIntent.openAppWhenRun)
    }

    @Test func askingForAValueThrows() async {
        let intent = LogIntent()
        let error = intent.$name.needsValueError()
        #expect(error.description == "The intent needs a value for 'Name': Whose mood?")
        await #expect(throws: AppIntentError.self) { _ = try await intent.$name.requestValue() }
        await #expect(throws: AppIntentError.self) { _ = try await intent.$mood.requestDisambiguation(among: [.calm, .busy]) }
        await #expect(throws: AppIntentError.self) { try await intent.requestConfirmation() }
    }

    @Test func entitiesAndEnumsShowThemselves() async throws {
        #expect(Mood.calm.localizedStringResource.key == "Calm")
        #expect(Mood.busy.localizedStringResource.key == "Busy")
        #expect(Mood.caseDisplayRepresentations[.calm]?.image == DisplayRepresentation.Image(systemName: "leaf"))
        // SFSafeSymbols passes an optional on: nil is a template, as a symbol is.
        let unsaid: Bool? = nil
        #expect(DisplayRepresentation.Image(systemName: "leaf", isTemplate: unsaid).isTemplate)
        #expect(!DisplayRepresentation.Image(systemName: "leaf", isTemplate: false).isTemplate)
        // UIKit's tinted symbol (SFSafeSymbols) is the same template symbol.
        #expect(DisplayRepresentation.Image(systemName: "leaf", tintColor: .red, symbolConfiguration: nil) == DisplayRepresentation.Image(systemName: "leaf"))
        #expect(Mood.typeDisplayRepresentation.name.key == "Mood")

        let note = Note.all[0]
        #expect(note.text == "Milk")
        #expect(note.$text.title.key == "Text")
        #expect(note.localizedStringResource.key == "Milk")
        #expect(note.displayRepresentation.subtitle?.key == "Note a")
        #expect(note.id.entityIdentifierString == "a")

        let query = Note.defaultQuery
        #expect(try await query.entities(for: ["b"]).map(\.text) == ["Bread"])
        #expect(try await query.entities(matching: "Mi").map(\.id) == ["a"])
        #expect(try await query.results().count == 2)
        #expect(String.entityIdentifier(for: "x") == "x")
        #expect(Int.entityIdentifier(for: "42") == 42)
    }

    @Test func summaryAndPhrasesKeepTheirText() {
        // The summary is opaque, as apps declare it; its concrete type is the sentence.
        let summary = LogIntent.parameterSummary as? IntentParameterSummary<LogIntent>
        #expect(summary?.text.hasPrefix("Log ${") == true)
        #expect(summary?.text.contains(" for ${") == true)
        #expect(summary?.additionalParameters.count == 2)

        let shortcuts = Shortcuts.appShortcuts
        #expect(shortcuts.count == 2)
        #expect(shortcuts[0].intentIdentifier == "LogIntent")
        #expect(shortcuts[0].phrases == ["Log my mood in ${applicationName}", "${applicationName} mood"])
        #expect(shortcuts[0].shortTitle?.key == "Log mood")
        #expect(shortcuts[1].phrases == ["Ping ${applicationName}"])
        #expect(Shortcuts.shortcutTileColor == .navy)

        let dialog: IntentDialog = "Hi \(3)"
        #expect(dialog.full.key == "Hi 3")
        #expect(IntentCollectionSize(exactly: 2) == IntentCollectionSize(min: 2, max: 2))
    }

    @Test func buttonWithAnIntentRunsIt() async {
        IntentLog.shared.entries = []
        let runtime = render(VStack {
            Button(intent: PingIntent()) { Text("Ping") }
            Button("Log", intent: LogIntent(mood: .busy, name: "Ada"))
            SiriTipView(intent: PingIntent())
            ShortcutsLink()
        })
        let tree = runtime.semanticsTree()
        #expect(tree.map(\.label) == ["Ping", "Log"])
        runtime.activate(semanticsIdentifier: tree[0].identifier)
        await settle(until: 1)
        #expect(IntentLog.shared.entries == ["ping"])
        runtime.activate(semanticsIdentifier: tree[1].identifier)
        await settle(until: 2)
        #expect(IntentLog.shared.entries == ["ping", "Ada busy x1 -"])
    }

    @Test func buttonWithASymbolAndAnIntentRunsIt() async {
        IntentLog.shared.entries = []
        let runtime = render(VStack {
            Button("Ping", systemImage: "bolt", intent: PingIntent())
            Button(String("Log"), systemImage: "pencil", role: .destructive, intent: LogIntent(mood: .calm, name: "Bo"))
        })
        let tree = runtime.semanticsTree()
        #expect(tree.map(\.label) == ["Ping", "Log"])
        runtime.activate(semanticsIdentifier: tree[0].identifier)
        await settle(until: 1)
        runtime.activate(semanticsIdentifier: tree[1].identifier)
        await settle(until: 2)
        #expect(IntentLog.shared.entries == ["ping", "Bo calm x1 -"])
    }

    @Test func toggleWithAnIntentRunsItWhenFlipped() async {
        IntentLog.shared.entries = []
        let runtime = render(Toggle("Ping", isOn: false, intent: PingIntent()))
        let toggle = runtime.semanticsTree().first { $0.label == "Ping" }
        #expect(toggle != nil)
        if let toggle { runtime.activate(semanticsIdentifier: toggle.identifier) }
        await settle(until: 1)
        #expect(IntentLog.shared.entries == ["ping"])
    }
}
private final class Pantry: Sendable {
    let shelves: Int
    init(shelves: Int) { self.shelves = shelves }
}

private struct CountShelvesIntent: AppIntent {
    static var title: LocalizedStringResource { "Count shelves" }
    @Dependency var pantry: Pantry
    @Parameter(title: "Label", inputOptions: String.IntentInputOptions(keyboardType: .URL, capitalizationType: .none)) var label: String?
    @Parameter(title: "Lit", displayName: Bool.IntentDisplayName(true: "On", false: "Off")) var lit: Bool?
    @Parameter(title: "When", kind: .time) var when: Date?

    func perform() async throws -> some IntentResult & ReturnsValue<Int> { .result(value: pantry.shelves) }
}

/// Dependencies an app registers reach its intents; parameter options stay on the parameter;
/// the error kinds describe themselves; a sort keeps its property and order.
@Suite(.serialized) struct AppIntentsDependencyTests {
    @Test func anIntentReadsTheDependencyTheAppAdded() async throws {
        AppDependencyManager.shared.add(dependency: Pantry(shelves: 4))
        let intent = CountShelvesIntent()
        #expect(intent.pantry.shelves == 4)
        AppDependencyManager.shared.add(dependency: Pantry(shelves: 6))
        #expect(intent.pantry.shelves == 6)
        let manager = AppDependencyManager()
        manager.add(key: "count", dependency: 3)
        #expect(AppDependency<Int>(key: "count", manager: manager).wrappedValue == 3)
        #expect(AppDependency<String>(key: "missing", manager: manager, default: "none").wrappedValue == "none")
        #expect(throws: AppDependencyManager.Error.self) { _ = try manager.value(String.self, key: "count") }
    }

    @Test func parametersKeepTheirOptions() {
        let intent = CountShelvesIntent()
        #expect(intent.$label.inputOptions?.keyboardType == .URL)
        #expect(intent.$label.inputOptions?.capitalizationType == String.IntentInputOptions.CapitalizationType.none)
        #expect(intent.$lit.displayName?.true.key == "On")
        #expect(intent.$when.dateKind == .time)
        #expect(intent.$label.controlStyle == .stepper)
    }

    @Test func errorKindsDescribeThemselves() {
        #expect(AppIntentError.Unrecoverable.entityNotFound.description == "The item could not be found.")
        #expect(AppIntentError.PermissionRequired.location(precise: true).description == "The intent needs permission to use your precise location.")
        #expect(AppIntentError.UserActionRequired.signin.description == "Sign in to the app first.")
        let sort = EntityQuerySort<Note>(by: \Note.id, order: .descending)
        #expect(sort.order == .descending && sort.by == (\Note.id as PartialKeyPath<Note>))
        #expect(IntentModes([.background, .foreground]).contains(.foreground))
    }
}

@MainActor private final class RanIntents {
    static let shared = RanIntents()
    var count = 0
}

private struct TurnOnLightsIntent: AppIntent {
    static var title: LocalizedStringResource { "Turn On Lights" }
    func perform() async throws -> some IntentResult {
        await MainActor.run { RanIntents.shared.count += 1 }
        return .result()
    }
}

@Suite @MainActor struct AppIntentsValueTests {
    @Test func peopleAndMoneyKeepWhatTheAppSet() {
        let ada = IntentPerson(identifier: .contact("ada"),
                               name: .components(PersonNameComponents(givenName: "Ada", familyName: "Lovelace")),
                               handle: .init(value: .emailAddress("ada@example.com"), label: .work))
        #expect(ada.displayRepresentation.title.key == "Ada Lovelace")
        #expect(ada.handle?.label == .work && !ada.isMe)
        #expect(IntentPerson(identifier: .applicationDefined("me"), name: .displayName("Me"), isMe: true).displayRepresentation.title.key == "Me")
        let fee = IntentCurrencyAmount(amount: 12, currencyCode: "USD")
        #expect(fee == IntentCurrencyAmount(amount: 12, currencyCode: "USD"))
        let card = IntentPaymentMethod(name: "Visa", paymentType: .credit, identificationHint: "4242")
        #expect(card.paymentType == .credit && card.displayRepresentation.title.key == "Visa")
        #expect(IntentWidgetFamily.allCases.count == 8)
        _ = [ConfirmationActionName.pay, .turnOn, .startNavigation]
    }

    @Test func accessibilityActionsBuildWithIntents() {
        let view = Text("Lights")
            .accessibilityAction(intent: TurnOnLightsIntent())
            .accessibilityAction(named: Text("Turn on"), intent: TurnOnLightsIntent())
            .accessibilityAction(intent: TurnOnLightsIntent()) { Text("On") }
            .onAppIntentExecution(TurnOnLightsIntent.self) { _ in }
        _ = view
        #expect(RanIntents.shared.count == 0)
    }
}

private struct RunIntent: AppIntent {
    static var title: LocalizedStringResource { "Run" }
    @Parameter(title: "Distance", defaultUnit: .miles, supportsNegativeNumbers: false)
    var distance: Measurement<UnitLength>?
    @Parameter(title: "Heat", defaultUnit: .celsius, defaultUnitAdjustForLocale: false)
    var heat: Measurement<UnitTemperature>?
    func perform() async throws -> some IntentResult { .result() }
}

@Suite @MainActor struct AppIntentsMeasurementTests {
    @Test func measurementParametersKeepTheirUnits() {
        let intent = RunIntent()
        #expect(intent.$distance.defaultUnitName == "miles")
        #expect(!intent.$distance.supportsNegativeNumbers && intent.$distance.unitAdjustForLocale)
        #expect(intent.$heat.defaultUnitName == "celsius" && !intent.$heat.unitAdjustForLocale)
        #expect(IntentParameter<Measurement<UnitLength>?>.Length.allCases.contains(.nauticalMiles))
        #expect(IntentParameter<Measurement<UnitInformationStorage>?>.InformationStorage.allCases.count > 30)
    }
}
private struct Book: AppEntity {
    let id: String
    @Property(title: "Title") var title: String
    @Property(title: "Pages") var pages: Int

    init(id: String, title: String, pages: Int) {
        self.id = id
        self.title = title
        self.pages = pages
    }

    static let all = [Book(id: "a", title: "Dune", pages: 412), Book(id: "b", title: "Emma", pages: 474), Book(id: "c", title: "Dracula", pages: 418)]
    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Book" }
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: LocalizedStringResource(stringLiteral: title)) }
    static var defaultQuery: BookQuery { BookQuery() }
}

private enum BookFilter: Equatable {
    case titleIs(String)
    case titleHas(String)
    case pagesBetween(Int, Int)
}

private struct BookQuery: EntityPropertyQuery {
    typealias ComparatorMappingType = BookFilter

    static let properties = QueryProperties {
        Property(\Book.$title) {
            EqualToComparator { BookFilter.titleIs($0) }
            ContainsComparator { BookFilter.titleHas($0) }
        }
        Property(\Book.$pages) {
            IsBetweenComparator { BookFilter.pagesBetween($0, $1) }
        }
    }
    static let sortingOptions = SortingOptions {
        SortableBy(\Book.$title)
    }

    func entities(for identifiers: [String]) async throws -> [Book] { Book.all.filter { identifiers.contains($0.id) } }

    func entities(matching comparators: [BookFilter], mode: ComparatorMode, sortedBy: [Sort], limit: Int?) async throws -> [Book] {
        var books = Book.all.filter { book in
            let hits = comparators.map { filter in
                switch filter {
                case .titleIs(let title): book.title == title
                case .titleHas(let part): book.title.contains(part)
                case .pagesBetween(let low, let high): (low...high).contains(book.pages)
                }
            }
            return mode == .and ? hits.allSatisfy { $0 } : hits.contains(true)
        }
        books.sort { $0.title < $1.title }
        if sortedBy.first?.order == .descending { books.reverse() }
        return limit.map { Array(books.prefix($0)) } ?? books
    }
}

private struct ReaderSettings: UniqueAppEntity {
    var fontSize = 17
    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Reader Settings" }
    static var defaultQuery: UniqueAppEntityProvider<ReaderSettings> { UniqueAppEntityProvider { ReaderSettings() } }
}

private struct Digest: TransientAppEntity {
    @Property(title: "Text") var text: String
    init() { text = "" }
    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Digest" }
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: LocalizedStringResource(stringLiteral: text)) }
}

@Suite struct AppIntentsEntityQueryTests {
    @Test func aPropertyQueryKeepsItsComparatorsAndFindsWhatTheyMatch() async throws {
        let title = try #require(BookQuery.properties[\Book.$title] as? EntityQueryProperty<Book, EntityProperty<String>, BookFilter>)
        #expect(title.operations == [.equalTo, .contains])
        #expect(title.map(.contains, ["Dr"]) == .titleHas("Dr"))
        #expect(title.map(.hasPrefix, ["D"]) == nil)
        let pages = try #require(BookQuery.properties[\Book.$pages] as? EntityQueryProperty<Book, EntityProperty<Int>, BookFilter>)
        #expect(pages.map(.isBetween, [400, 420]) == .pagesBetween(400, 420))
        #expect(BookQuery.sortingOptions[\Book.$title] != nil && BookQuery.sortingOptions[\Book.$pages] == nil)

        let query = BookQuery()
        let found = try await query.entities(matching: [.titleHas("D"), .pagesBetween(400, 415)], mode: .and,
                                             sortedBy: [EntityQuerySort(by: \Book.$title, order: .descending)], limit: nil)
        #expect(found.map(\.id) == ["a"])
        let either = try await query.entities(matching: [.titleIs("Emma"), .pagesBetween(410, 420)], mode: .or,
                                              sortedBy: [EntityQuerySort(by: \Book.$title, order: .descending)], limit: 2)
        #expect(either.map(\.id) == ["b", "a"])
    }

    @Test func aUniqueEntityIsTheOneItsProviderMakes() async throws {
        let query = ReaderSettings.defaultQuery
        let settings = try await query.uniqueEntity()
        #expect(settings.fontSize == 17 && settings.id == ReaderSettings.persistentIdentifier)
        #expect(try await query.entities(for: [settings.id]).count == 1)
        #expect(try await query.entities(for: ["other"]).isEmpty)
        #expect(try await query.suggestedEntities().count == 1)
        await #expect(throws: AppIntentError.self) { try await UniqueAppEntityProvider<ReaderSettings>().uniqueEntity() }
        #expect(settings.displayRepresentation.title.key == "Reader Settings")
    }

    @Test func transientFileAndIdentifierValuesReadBack() async throws {
        #expect(try await Digest.defaultQuery.entities(for: [Digest().id]).isEmpty)

        let file = FileEntityIdentifier.file(url: URL(string: "file:///tmp/a.txt")!)
        #expect(!file.isDraft && FileEntityIdentifier.entityIdentifier(for: file.entityIdentifierString) == file)
        let draft = FileEntityIdentifier.draft(identifier: UUID())
        #expect(draft.isDraft && FileEntityIdentifier.entityIdentifier(for: draft.entityIdentifierString) == draft)

        let book = EntityIdentifier(for: Book.all[1])
        #expect(book.entityType == Book.persistentIdentifier && book.identifier == "b")
        #expect(EntityIdentifier(activityIdentifier: book.description) == book)

        #expect(StringSearchCriteria(term: "dune").term == "dune")
        #expect(StringSearchScope.allCases.count == 4 && StringSearchScope.caseDisplayRepresentations[.tv]?.title.key == "TV")
        #expect(EntityPropertyModifiers([.readOnly, .async]).contains(.async))
    }
}
private enum Difficulty: String, URLRepresentableEnum {
    case easy, hard
    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Difficulty" }
    static var caseDisplayRepresentations: [Difficulty: DisplayRepresentation] { [.easy: "Easy", .hard: "Hard"] }
    static var urlRepresentation: URLRepresentation { "https://example.com/difficulty/\(.rawValue)" }
}

private struct Trail: URLRepresentableEntity {
    let id: String
    @Property(title: "Name") var name: String

    init(id: String, name: String) {
        self.id = id
        self.name = name
    }

    static var typeDisplayRepresentation: TypeDisplayRepresentation { "Trail" }
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: LocalizedStringResource(stringLiteral: name)) }
    static var defaultQuery: TrailQuery { TrailQuery() }
    static var urlRepresentation: URLRepresentation { "https://example.com/trail/\(.id)/\(\.$name)" }
}

private struct TrailQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [Trail] { [] }
}

private struct OpenTrailIntent: URLRepresentableIntent {
    static var title: LocalizedStringResource { "Open Trail" }
    @Parameter(title: "Trail") var trail: Trail
    @Parameter(title: "Level", default: .hard) var level: Difficulty
    static var urlRepresentation: URLRepresentation { "https://example.com/open/\(\.$trail)?level=\(\.$level)" }
}

private struct BrewIntent: PredictableIntent {
    static var title: LocalizedStringResource { "Brew" }
    @Parameter(title: "Drink", default: "Tea") var drink: String
    @Parameter(title: "Cups", default: 1) var cups: Int

    static var predictionConfiguration: IntentPrediction<BrewIntent> {
        IntentPrediction(parameters: (\BrewIntent.$drink, \BrewIntent.$cups)) { drink, cups in
            DisplayRepresentation(title: LocalizedStringResource(stringLiteral: "\(cups) \(drink)"))
        }
    }

    func perform() async throws -> some IntentResult { .result() }
}

private struct RetiredIntent: DeprecatedAppIntent, CustomIntentMigratedAppIntent {
    static var title: LocalizedStringResource { "Retired" }
    static var intentClassName: String { "RetiredIntentIntent" }
    static var deprecation: IntentDeprecation<BrewIntent> { IntentDeprecation(message: "Use Brew", replacedBy: BrewIntent.self) }
    func perform() async throws -> some IntentResult { .result() }
}

private struct CaptureIntent: CameraCaptureIntent {
    typealias AppContext = [String]
    static var title: LocalizedStringResource { "Capture" }
    func perform() async throws -> some IntentResult { .result() }
}

private struct QuietFilter: SetFocusFilterIntent {
    static var title: LocalizedStringResource { "Quiet" }
    func perform() async throws -> some IntentResult { .result() }
}

private struct ShowCardIntent: AppIntent {
    static var title: LocalizedStringResource { "Show Card" }
    func perform() async throws -> IntentResultContainer<Never, Never, _SnippetIntentContainer, IntentDialog> {
        .result(dialog: "Here", snippetIntent: EmptySnippetIntent())
    }
}

@Suite struct AppIntentsKindsTests {
    @Test func urlRepresentationsPutValuesInPlace() async throws {
        let trail = Trail(id: "t 1", name: "Ridge")
        #expect(Trail.urlRepresentation._url(for: trail)?.absoluteString == "https://example.com/trail/t%201/Ridge")
        #expect(Difficulty.urlRepresentation._url(for: .hard)?.absoluteString == "https://example.com/difficulty/hard")
        let intent = OpenTrailIntent()
        intent.trail = trail
        #expect(OpenTrailIntent.urlRepresentation._url(for: intent)?.absoluteString == "https://example.com/open/t%201?level=hard")
        intent.level = .easy
        #expect(OpenTrailIntent.urlRepresentation._url(for: intent)?.absoluteString == "https://example.com/open/t%201?level=easy")
        _ = try await intent.perform()
    }

    @Test func aPredictionShowsItsParameterValues() {
        let prediction = BrewIntent.predictionConfiguration
        let intent = BrewIntent()
        #expect(prediction._displayRepresentation(for: intent).title.key == "1 Tea")
        intent.cups = 2
        intent.drink = "Coffee"
        #expect(prediction._displayRepresentation(for: intent).title.key == "2 Coffee")
    }

    @Test func retiredCaptureAndFocusIntentsAnswerAsTheWebCan() async throws {
        #expect(RetiredIntent.persistentIdentifier == "RetiredIntentIntent")
        #expect(RetiredIntent.deprecation.message?.key == "Use Brew" && RetiredIntent.deprecation.replacedBy != nil)

        #expect(try await CaptureIntent.appContext == nil)
        try await CaptureIntent.updateAppContext(["front"])
        #expect(try await CaptureIntent.appContext == ["front"])

        await #expect(throws: SetFocusFilterIntentError.notFound) { _ = try await QuietFilter.current }
        #expect(QuietFilter().appContext.notificationFilterPredicate == nil)
        #expect(await QuietFilter.suggestedFocusFilters(for: FocusFilterSuggestionContext()).isEmpty)

        #expect(QuietFilter().systemContext.currentMode == .foreground && !IntentModes.Current.foreground.canContinueInForeground)
        try await QuietFilter().continueInForeground()
        await #expect(throws: AppIntentError.self) { try await QuietFilter().requestConfirmation(dialog: "Sure?") { Text("Sure?") } }

        let result = try await ShowCardIntent().perform()
        #expect(result.dialog?.full.key == "Here")
        #expect(VideoCategory.allCases.count == 3)
    }
}
private struct CardSnippet: SnippetIntent {
    static var title: LocalizedStringResource { "Card" }
    @Parameter(title: "Name") var name: String
    func perform() async throws -> some IntentResult & ShowsSnippetView { .result(view: Text(name)) }
}

private struct ShowNamedCardIntent: AppIntent {
    static var title: LocalizedStringResource { "Show Named Card" }
    func perform() async throws -> IntentResultContainer<Int, Never, _SnippetIntentContainer, IntentDialog> {
        let card = CardSnippet()
        card.name = "Ridge"
        return .result(value: 7, dialog: "Here", snippetIntent: card)
    }
}

/// As IceCubes' inline post intents declare it: a dialog-only result where a snippet view is promised.
private struct PostedIntent: AppIntent {
    static var title: LocalizedStringResource { "Posted" }
    @Parameter(title: "Failed", default: false) var failed: Bool
    func perform() async throws -> some IntentResult & ProvidesDialog & ShowsSnippetView {
        if failed { return .result(dialog: "Couldn't post") }
        return .result(dialog: "Posted")
    }
}

private struct SaidIntent: AppIntent {
    static var title: LocalizedStringResource { "Said" }
    func perform() async throws -> some IntentResult & ProvidesDialog { .result(dialog: "Said") }
}

private final class Gate: @unchecked Sendable {
    let entered = DispatchSemaphore(value: 0)
    let release = DispatchSemaphore(value: 0)
    let finished = DispatchSemaphore(value: 0)
}

private func slowFirst(_ gate: Gate) -> Int {
    gate.entered.signal()
    gate.release.wait()
    return 1
}

@Suite struct AppIntentsSnippetResultTests {
    @Test func aSnippetIntentResultKeepsItsIntent() async throws {
        let result = try await ShowNamedCardIntent().perform()
        #expect(result.value == 7 && result.dialog?.full.key == "Here")
        let card = try #require(result.snippetIntent?.intent as? CardSnippet)
        #expect(card.name == "Ridge")
        let empty = try await ShowCardIntent().perform()
        #expect(empty.snippetIntent?.intent is EmptySnippetIntent)
    }

    @Test func aDialogOnlyResultCanPromiseASnippetView() async throws {
        let posted = try await PostedIntent().perform()
        let container = try #require(posted as? IntentResultContainer<Never, Never, _SnippetViewContainer, IntentDialog>)
        #expect(container.dialog?.full.key == "Posted" && container.snippet != nil)
        let said = try await SaidIntent().perform()
        #expect((said as? IntentResultContainer<Never, Never, Never, IntentDialog>)?.dialog?.full.key == "Said")
    }

    @Test func aReadStartedBeforeAReplacementDoesNotCacheTheOldValue() throws {
        let manager = AppDependencyManager()
        let gate = Gate()
        manager.add(key: "k", dependency: slowFirst(gate))
        DispatchQueue.global().async {
            _ = try? manager.value(Int.self, key: "k")
            gate.finished.signal()
        }
        gate.entered.wait()
        manager.add(key: "k", dependency: 2)
        gate.release.signal()
        gate.finished.wait()
        #expect(try manager.value(Int.self, key: "k") == 2)
    }
}
#endif
