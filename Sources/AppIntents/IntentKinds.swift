// The kinds of intent the system knows by role (deleting, searching in the app, playing video,
// starting and pausing a workout, capturing with the camera, setting a Focus filter), intents
// that point at the app with a URL, intents Siri predicts, deprecated and migrated intents, and
// the results and requests that show another intent's snippet. The system never runs these on
// the web; the app runs them itself, a URL representation turns an entity or an intent into its
// address, and a prediction shows the representation its closure gives.
import WebFoundation
import SwiftUI

// MARK: - Intents by role

/// An intent that deletes entities.
public protocol DeleteIntent: AppIntent {
    associatedtype Entity: AppEntity
    /// The entities to delete.
    var entities: [Self.Entity] { get set }
}

/// An intent whose work the person can undo.
public protocol UndoableIntent: AppIntent {}

/// An intent that records audio.
public protocol AudioRecordingIntent: SystemIntent {}

/// An intent that starts or stops a push-to-talk transmission.
public protocol PushToTalkTransmissionIntent: SystemIntent {}

/// An intent that pauses the current workout.
public protocol PauseWorkoutIntent: SystemIntent {}

/// An intent that resumes the current workout.
public protocol ResumeWorkoutIntent: SystemIntent {}

/// An intent that starts a workout of one style.
public protocol StartWorkoutIntent: SystemIntent {
    associatedtype WorkoutStyle: AppEnum
    /// The workout's style.
    var workoutStyle: Self.WorkoutStyle { get }
    /// The workouts the system suggests.
    static var suggestedWorkouts: [Self] { get async throws }
    init(style: Self.WorkoutStyle)
}

extension StartWorkoutIntent {
    public static var openAppWhenRun: Bool { true }
    /// Asks the system to read the suggested workouts again; nothing keeps them on the web.
    public static func invalidateSuggestedWorkouts() {}
}

/// The kinds of video a video intent plays.
public enum VideoCategory: String, AppEnum, CaseIterable, Sendable {
    case freeform
    case movies
    case tv

    public static var typeDisplayRepresentation: TypeDisplayRepresentation { "Video Category" }
    public static var caseDisplayRepresentations: [VideoCategory: DisplayRepresentation] {
        [.freeform: "Videos", .movies: "Movies", .tv: "TV"]
    }
}

/// An intent that plays video in the app.
public protocol PlayVideoIntent: SystemIntent {
    /// The kinds of video the app plays.
    static var supportedCategories: [VideoCategory] { get }
}

extension PlayVideoIntent {
    public static var openAppWhenRun: Bool { true }
    public static var supportedCategories: [VideoCategory] { [.freeform] }
}

/// An intent that opens the app's own search with a term.
public protocol ShowInAppSearchResultsIntent: AppIntent {
    associatedtype Criteria: SearchCriteria = StringSearchCriteria
    /// What to search for.
    var criteria: Self.Criteria { get set }
    /// The kinds of thing the search can be limited to.
    static var searchScopes: [Self.Criteria.SearchScopes] { get }
}

extension ShowInAppSearchResultsIntent {
    public static var openAppWhenRun: Bool { true }
    public static var searchScopes: [Self.Criteria.SearchScopes] { [] }
}

/// An intent whose result is shown in a scene the app picks by content identifier.
public protocol TargetContentProvidingIntent: AppIntent {}

extension TargetContentProvidingIntent {
    /// The identifier a scene matches to show the intent: the intent's type.
    public var contentIdentifier: String { Self.persistentIdentifier }
}

/// An intent that captures with the camera, with app context it saves for the capture extension.
public protocol CameraCaptureIntent: SystemIntent {
    associatedtype AppContext: Codable & Sendable
}

/// The app contexts camera capture intents saved, by intent type.
private final class _CameraCaptureContexts: @unchecked Sendable {
    static let shared = _CameraCaptureContexts()
    private let lock = NSLock()
    private var contexts: [String: any Sendable] = [:]

    func context(for key: String) -> (any Sendable)? {
        lock.lock(); defer { lock.unlock() }
        return contexts[key]
    }

    func set(_ context: any Sendable, for key: String) {
        lock.lock(); defer { lock.unlock() }
        contexts[key] = context
    }
}

extension CameraCaptureIntent {
    /// The context the app last saved, if any.
    public static var appContext: Self.AppContext? {
        get async throws { _CameraCaptureContexts.shared.context(for: persistentIdentifier) as? Self.AppContext }
    }

    /// Saves the context the capture extension reads.
    public static func updateAppContext(_ context: Self.AppContext) async throws {
        _CameraCaptureContexts.shared.set(context, for: persistentIdentifier)
    }
}

// MARK: - Focus filters

/// What a Focus filter tells the app: which notifications to let through.
public struct FocusFilterAppContext: @unchecked Sendable {
    /// The predicate notifications are filtered by (an `NSPredicate`, on iOS).
    public let notificationFilterPredicate: Any?
    /// The prefix of the content identifiers the filter lets through.
    public let targetContentIdentifierPrefix: String?

    public init(notificationFilterPredicate: Any?) {
        self.init(notificationFilterPredicate: notificationFilterPredicate, targetContentIdentifierPrefix: nil)
    }

    public init(notificationFilterPredicate: Any?, targetContentIdentifierPrefix: String?) {
        self.notificationFilterPredicate = notificationFilterPredicate
        self.targetContentIdentifierPrefix = targetContentIdentifierPrefix
    }
}

/// What the system knows when it asks for suggested Focus filters.
public struct FocusFilterSuggestionContext: Hashable, Sendable {
    public init() {}
}

/// Why the current Focus filter can't be read.
public enum SetFocusFilterIntentError: Error, Hashable, Sendable {
    case notFound
    case missingParameterValue
}

/// An intent that sets the app's filter for a Focus.
public protocol SetFocusFilterIntent: AppIntent {
    /// What the filter tells the app.
    var appContext: FocusFilterAppContext { get }
    /// The filters the system suggests for a Focus.
    static func suggestedFocusFilters(for context: FocusFilterSuggestionContext) async -> [Self]
}

extension SetFocusFilterIntent {
    public var appContext: FocusFilterAppContext { FocusFilterAppContext(notificationFilterPredicate: nil) }
    public static func suggestedFocusFilters(for context: FocusFilterSuggestionContext) async -> [Self] { [] }

    /// The filter of the Focus that's on. No Focus is on for a page, so this throws `.notFound`.
    public static var current: Self {
        get async throws { throw SetFocusFilterIntentError.notFound }
    }

    /// Asks the system to read `appContext` again; nothing reads it on the web.
    public func invalidateFocusFilterAppContext() {}
}

// MARK: - Deprecated and migrated intents

/// Why an intent is deprecated, and the intent that replaces it.
public struct IntentDeprecation<ReplacementIntent: AppIntent>: @unchecked Sendable {
    public let message: LocalizedStringResource?
    public let replacedBy: ReplacementIntent.Type?

    public init(message: LocalizedStringResource) where ReplacementIntent == Never {
        self.message = message
        replacedBy = nil
    }

    public init(replacedBy: ReplacementIntent.Type) {
        message = nil
        self.replacedBy = replacedBy
    }

    public init(message: LocalizedStringResource, replacedBy: ReplacementIntent.Type) {
        self.message = message
        self.replacedBy = replacedBy
    }
}

/// An intent the app no longer wants offered.
public protocol DeprecatedAppIntent: AppIntent {
    associatedtype ReplacementIntent: AppIntent = Never
    static var deprecation: IntentDeprecation<Self.ReplacementIntent> { get }
}

/// An intent that replaces a SiriKit custom intent, keeping its shortcuts.
public protocol CustomIntentMigratedAppIntent: AppIntent {
    /// The custom intent's class name.
    static var intentClassName: String { get }
}

extension CustomIntentMigratedAppIntent {
    public static var persistentIdentifier: String { intentClassName }
}

// MARK: - Running in the foreground

extension IntentModes {
    /// Where an intent is running now.
    public struct Current: Hashable, Sendable, CustomDebugStringConvertible {
        let isForeground: Bool
        public static var background: Current { Current(isForeground: false) }
        public static var foreground: Current { Current(isForeground: true) }
        /// Whether the intent can bring the app to the front.
        public var canContinueInForeground: Bool { !isForeground }
        public var debugDescription: String { isForeground ? "foreground" : "background" }
    }
}

/// What the system tells a running intent about how it runs.
public struct IntentSystemContext: Sendable {
    /// Where the intent is running.
    public let currentMode: IntentModes.Current
    /// When the intent started.
    public let preciseTimestamp: Date
}

extension AppIntent {
    /// How the intent runs: on the web, always in the app, in the foreground.
    public var systemContext: IntentSystemContext { IntentSystemContext(currentMode: .foreground, preciseTimestamp: Date()) }

    /// Brings the app to the front before going on. A page is already in front, so this returns.
    public func continueInForeground(_ dialog: IntentDialog? = nil, alwaysConfirm: Bool = true) async throws {}

    /// The error that asks the system to bring the app to the front.
    public func needsToContinueInForegroundError(_ dialog: IntentDialog? = nil, alwaysConfirm: Bool = true) -> AppIntentError {
        AppIntentError(.userActionRequired(dialog.map { "\($0.full.key)" } ?? "Continue in the app."))
    }

    /// Asks the user to confirm, showing a view. There is no one to ask on the web, so this throws.
    public func requestConfirmation<Content: View>(conditions: ConfirmationConditions = [], actionName: ConfirmationActionName = .continue,
                                                   dialog: IntentDialog? = nil, showDialogAsPrompt: Bool = true,
                                                   @ViewBuilder content: () -> Content) async throws {
        throw AppIntentError(.unanswered(Self.title))
    }

    /// Asks the user to confirm, showing another intent's snippet. There is no one to ask on the
    /// web, so this throws.
    public func requestConfirmation<Snippet: SnippetIntent>(conditions: ConfirmationConditions = [], actionName: ConfirmationActionName = .continue,
                                                            dialog: IntentDialog? = nil, showDialogAsPrompt: Bool = true,
                                                            snippetIntent: Snippet) async throws {
        throw AppIntentError(.unanswered(Self.title))
    }

    /// Asks the user to pick an option, showing a view. There is no one to ask on the web, so
    /// this throws.
    public func requestChoice<Content: View>(between options: [IntentChoiceOption], dialog: IntentDialog,
                                             @ViewBuilder content: () -> Content) async throws -> IntentChoiceOption {
        throw AppIntentError(.unanswered(Self.title))
    }

    public func requestChoice<Content: View>(between options: [IntentChoiceOption], dialog: IntentDialog, view: Content) async throws -> IntentChoiceOption {
        throw AppIntentError(.unanswered(Self.title))
    }
}

// MARK: - Snippet intents

/// A snippet intent that shows nothing.
public struct EmptySnippetIntent: SnippetIntent {
    public static var title: LocalizedStringResource { "Empty Snippet" }
    public static var isDiscoverable: Bool { false }
    public init() {}
    public func perform() async throws -> IntentResultContainer<Never, Never, _SnippetViewContainer, Never> { .result(view: EmptyView()) }
}

extension IntentResult {
    // Results that show another intent's snippet.

    public static func result<Snippet: SnippetIntent>(snippetIntent: Snippet) -> Self where Self == IntentResultContainer<Never, Never, _SnippetIntentContainer, Never> {
        .init(snippetIntent: snippetIntent)
    }

    public static func result<Snippet: SnippetIntent>(dialog: IntentDialog, snippetIntent: Snippet) -> Self where Self == IntentResultContainer<Never, Never, _SnippetIntentContainer, IntentDialog> {
        .init(dialog: dialog, snippetIntent: snippetIntent)
    }

    public static func result<Value: _IntentValue, Snippet: SnippetIntent>(value: Value, snippetIntent: Snippet) -> Self where Self == IntentResultContainer<Value, Never, _SnippetIntentContainer, Never> {
        .init(value: value, snippetIntent: snippetIntent)
    }

    public static func result<Value: _IntentValue, Snippet: SnippetIntent>(value: Value, dialog: IntentDialog, snippetIntent: Snippet) -> Self
    where Self == IntentResultContainer<Value, Never, _SnippetIntentContainer, IntentDialog> {
        .init(value: value, dialog: dialog, snippetIntent: snippetIntent)
    }

    public static func result<OpensAppIntent: AppIntent, Snippet: SnippetIntent>(opensIntent: OpensAppIntent, snippetIntent: Snippet) -> Self
    where Self == IntentResultContainer<Never, OpensAppIntent, _SnippetIntentContainer, Never> {
        .init(opensIntent: opensIntent, snippetIntent: snippetIntent)
    }

    public static func result<OpensAppIntent: AppIntent, Snippet: SnippetIntent>(opensIntent: OpensAppIntent, dialog: IntentDialog, snippetIntent: Snippet) -> Self
    where Self == IntentResultContainer<Never, OpensAppIntent, _SnippetIntentContainer, IntentDialog> {
        .init(dialog: dialog, opensIntent: opensIntent, snippetIntent: snippetIntent)
    }

    public static func result<Value: _IntentValue, OpensAppIntent: AppIntent, Snippet: SnippetIntent>(value: Value, opensIntent: OpensAppIntent, snippetIntent: Snippet) -> Self
    where Self == IntentResultContainer<Value, OpensAppIntent, _SnippetIntentContainer, Never> {
        .init(value: value, opensIntent: opensIntent, snippetIntent: snippetIntent)
    }

    public static func result<Value: _IntentValue, OpensAppIntent: AppIntent, Snippet: SnippetIntent>(value: Value, opensIntent: OpensAppIntent, dialog: IntentDialog,
                                                                                                    snippetIntent: Snippet) -> Self
    where Self == IntentResultContainer<Value, OpensAppIntent, _SnippetIntentContainer, IntentDialog> {
        .init(value: value, dialog: dialog, opensIntent: opensIntent, snippetIntent: snippetIntent)
    }

    // Results that open an intent and show a view.

    public static func result<OpensAppIntent: AppIntent, Content: View>(opensIntent: OpensAppIntent, @ViewBuilder content: () -> Content) -> Self
    where Self == IntentResultContainer<Never, OpensAppIntent, _SnippetViewContainer, Never> {
        .init(opensIntent: opensIntent, snippet: _SnippetViewContainer(view: AnyView(content())))
    }

    public static func result<OpensAppIntent: AppIntent, Content: View>(opensIntent: OpensAppIntent, view: Content) -> Self
    where Self == IntentResultContainer<Never, OpensAppIntent, _SnippetViewContainer, Never> {
        .init(opensIntent: opensIntent, snippet: _SnippetViewContainer(view: AnyView(view)))
    }

    public static func result<OpensAppIntent: AppIntent, Content: View>(opensIntent: OpensAppIntent, dialog: IntentDialog, @ViewBuilder content: () -> Content) -> Self
    where Self == IntentResultContainer<Never, OpensAppIntent, _SnippetViewContainer, IntentDialog> {
        .init(dialog: dialog, opensIntent: opensIntent, snippet: _SnippetViewContainer(view: AnyView(content())))
    }

    public static func result<OpensAppIntent: AppIntent, Content: View>(opensIntent: OpensAppIntent, dialog: IntentDialog, view: Content) -> Self
    where Self == IntentResultContainer<Never, OpensAppIntent, _SnippetViewContainer, IntentDialog> {
        .init(dialog: dialog, opensIntent: opensIntent, snippet: _SnippetViewContainer(view: AnyView(view)))
    }

    public static func result<Value: _IntentValue, OpensAppIntent: AppIntent, Content: View>(value: Value, opensIntent: OpensAppIntent, @ViewBuilder content: () -> Content) -> Self
    where Self == IntentResultContainer<Value, OpensAppIntent, _SnippetViewContainer, Never> {
        .init(value: value, opensIntent: opensIntent, snippet: _SnippetViewContainer(view: AnyView(content())))
    }

    public static func result<Value: _IntentValue, OpensAppIntent: AppIntent, Content: View>(value: Value, opensIntent: OpensAppIntent, view: Content) -> Self
    where Self == IntentResultContainer<Value, OpensAppIntent, _SnippetViewContainer, Never> {
        .init(value: value, opensIntent: opensIntent, snippet: _SnippetViewContainer(view: AnyView(view)))
    }

    public static func result<Value: _IntentValue, OpensAppIntent: AppIntent, Content: View>(value: Value, opensIntent: OpensAppIntent, dialog: IntentDialog,
                                                                                         @ViewBuilder content: () -> Content) -> Self
    where Self == IntentResultContainer<Value, OpensAppIntent, _SnippetViewContainer, IntentDialog> {
        .init(value: value, dialog: dialog, opensIntent: opensIntent, snippet: _SnippetViewContainer(view: AnyView(content())))
    }

    public static func result<Value: _IntentValue, OpensAppIntent: AppIntent, Content: View>(value: Value, opensIntent: OpensAppIntent, dialog: IntentDialog, view: Content) -> Self
    where Self == IntentResultContainer<Value, OpensAppIntent, _SnippetViewContainer, IntentDialog> {
        .init(value: value, dialog: dialog, opensIntent: opensIntent, snippet: _SnippetViewContainer(view: AnyView(view)))
    }
}

// MARK: - Predictions

/// The intents Siri can predict for an intent type, and how each shows.
public protocol IntentPredictionConfiguration {
    associatedtype Intent: AppIntent
}

/// One prediction: the parameters it varies and the representation it shows for their values.
public struct IntentPrediction<Intent: AppIntent>: IntentPredictionConfiguration, @unchecked Sendable {
    private let display: (Intent) -> DisplayRepresentation

    public init(displayRepresentation: @escaping () -> DisplayRepresentation) {
        display = { _ in displayRepresentation() }
    }

    public init<A>(parameters: KeyPath<Intent, IntentParameter<A>>, displayRepresentation: @escaping (A) -> DisplayRepresentation) {
        display = { intent in displayRepresentation(intent[keyPath: parameters].wrappedValue) }
    }

    public init<A, B>(parameters: (KeyPath<Intent, IntentParameter<A>>, KeyPath<Intent, IntentParameter<B>>),
                      displayRepresentation: @escaping (A, B) -> DisplayRepresentation) {
        display = { intent in displayRepresentation(intent[keyPath: parameters.0].wrappedValue, intent[keyPath: parameters.1].wrappedValue) }
    }

    public init<A, B, C>(parameters: (KeyPath<Intent, IntentParameter<A>>, KeyPath<Intent, IntentParameter<B>>, KeyPath<Intent, IntentParameter<C>>),
                         displayRepresentation: @escaping (A, B, C) -> DisplayRepresentation) {
        display = { intent in
            displayRepresentation(intent[keyPath: parameters.0].wrappedValue, intent[keyPath: parameters.1].wrappedValue, intent[keyPath: parameters.2].wrappedValue)
        }
    }

    /// The representation the prediction shows for `intent`'s parameter values.
    public func _displayRepresentation(for intent: Intent) -> DisplayRepresentation { display(intent) }
}

/// Several predictions of one intent type.
public struct TupleIntentPrediction<Intent: AppIntent>: IntentPredictionConfiguration, @unchecked Sendable {
    public let predictions: [IntentPrediction<Intent>]
}

/// Builds an intent's predictions.
@resultBuilder
public enum IntentPredictionsBuilder<Intent: AppIntent> {
    public static func buildExpression(_ prediction: IntentPrediction<Intent>) -> IntentPrediction<Intent> { prediction }
    public static func buildBlock(_ prediction: IntentPrediction<Intent>) -> IntentPrediction<Intent> { prediction }
    public static func buildBlock(_ predictions: IntentPrediction<Intent>...) -> TupleIntentPrediction<Intent> { TupleIntentPrediction(predictions: predictions) }
}

/// An intent Siri suggests, with the predictions it offers.
public protocol PredictableIntent: AppIntent {
    associatedtype Prediction: IntentPredictionConfiguration where Self.Prediction.Intent == Self
    @IntentPredictionsBuilder<Self> static var predictionConfiguration: Self.Prediction { get }
}

// MARK: - URL representations

/// A value an app's URL can hold in place of an entity or an enumeration case.
public protocol CustomURLRepresentationParameterConvertible {
    var urlRepresentationParameter: String { get }
}

extension String: CustomURLRepresentationParameterConvertible {
    public var urlRepresentationParameter: String { addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? self }
}

/// The pieces of a URL template: literal text and values read from the thing it stands for.
public struct _URLTemplate<Root>: @unchecked Sendable {
    var pieces: [(Root) -> String] = []

    func url(for root: Root) -> URL? { URL(string: pieces.map { $0(root) }.joined()) }
}

/// The URL an entity opens: `"https://example.com/trail/\(.id)/details"`.
public struct EntityURLRepresentation<Entity: AppEntity>: ExpressibleByStringInterpolation, @unchecked Sendable {
    let template: _URLTemplate<Entity>

    public init(_ representation: Self) { self = representation }
    public init(stringInterpolation: StringInterpolation) { template = stringInterpolation.template }
    public init(stringLiteral value: String) {
        var interpolation = StringInterpolation(literalCapacity: value.count, interpolationCount: 0)
        interpolation.appendLiteral(value)
        template = interpolation.template
    }

    /// The URL for `entity`.
    public func _url(for entity: Entity) -> URL? { template.url(for: entity) }

    public struct StringInterpolation: StringInterpolationProtocol, @unchecked Sendable {
        /// A value of the entity a template can name.
        public enum Token: Hashable, Sendable {
            /// The entity's identifier.
            case id
        }

        var template = _URLTemplate<Entity>()

        public init(literalCapacity: Int, interpolationCount: Int) {}
        public mutating func appendLiteral(_ literal: String) { template.pieces.append { _ in literal } }
        public mutating func appendInterpolation(_ token: Token) {
            template.pieces.append { $0.id.entityIdentifierString.urlRepresentationParameter }
        }
        public mutating func appendInterpolation<Value: _IntentValue & Sendable>(_ property: KeyPath<Entity, EntityProperty<Value>>) {
            template.pieces.append { _urlParameter($0[keyPath: property].wrappedValue) }
        }
    }
}

/// The URL an enumeration case opens: `"https://example.com/difficulty/\(.rawValue)"`, or one
/// URL per case.
public struct EnumURLRepresentation<Enum: AppEnum>: ExpressibleByStringInterpolation, @unchecked Sendable {
    let template: (Enum) -> URL?

    /// The URLs of each case.
    public init(_ representations: [Enum: EnumSingleURLRepresentation]) {
        template = { representations[$0].flatMap { URL(string: $0.string) } }
    }
    public init(stringInterpolation: StringInterpolation) {
        let pieces = stringInterpolation.template
        template = { pieces.url(for: $0) }
    }
    public init(stringLiteral value: String) {
        template = { _ in URL(string: value) }
    }

    /// The URL for `value`.
    public func _url(for value: Enum) -> URL? { template(value) }

    /// One case's URL.
    public struct EnumSingleURLRepresentation: ExpressibleByStringInterpolation, Sendable {
        let string: String
        public init(stringLiteral value: String) { string = value }
        public init(stringInterpolation: DefaultStringInterpolation) { string = String(stringInterpolation: stringInterpolation) }
    }

    public struct StringInterpolation: StringInterpolationProtocol, @unchecked Sendable {
        /// A value of the case a template can name.
        public enum Token: Hashable, Sendable {
            /// The case's raw value.
            case rawValue
        }

        var template = _URLTemplate<Enum>()

        public init(literalCapacity: Int, interpolationCount: Int) {}
        public mutating func appendLiteral(_ literal: String) { template.pieces.append { _ in literal } }
        public mutating func appendInterpolation(_ token: Token) {
            template.pieces.append { String(describing: $0.rawValue).urlRepresentationParameter }
        }
    }
}

/// The URL an intent opens, with its parameters in place: `"https://example.com/trail/\(\.$target)"`.
public struct IntentURLRepresentation<Intent: AppIntent>: ExpressibleByStringInterpolation, @unchecked Sendable {
    let template: _URLTemplate<Intent>

    public init(_ representation: Self) { self = representation }
    public init(stringInterpolation: StringInterpolation) { template = stringInterpolation.template }
    public init(stringLiteral value: String) {
        var interpolation = StringInterpolation(literalCapacity: value.count, interpolationCount: 0)
        interpolation.appendLiteral(value)
        template = interpolation.template
    }

    /// The URL for `intent`.
    public func _url(for intent: Intent) -> URL? { template.url(for: intent) }

    public struct StringInterpolation: StringInterpolationProtocol, @unchecked Sendable {
        var template = _URLTemplate<Intent>()

        public init(literalCapacity: Int, interpolationCount: Int) {}
        public mutating func appendLiteral(_ literal: String) { template.pieces.append { _ in literal } }
        public mutating func appendInterpolation<Value: _IntentValue & Sendable>(_ parameter: KeyPath<Intent, IntentParameter<Value>>) {
            template.pieces.append { _urlParameter($0[keyPath: parameter].wrappedValue) }
        }
    }
}

/// A value as it goes in a URL: an entity's or case's own parameter, else its description.
func _urlParameter(_ value: Any) -> String {
    if let convertible = value as? any CustomURLRepresentationParameterConvertible { return convertible.urlRepresentationParameter }
    return String(describing: value).urlRepresentationParameter
}

/// An entity that has a URL.
public protocol URLRepresentableEntity: AppEntity, CustomURLRepresentationParameterConvertible {
    static var urlRepresentation: EntityURLRepresentation<Self> { get }
}

extension URLRepresentableEntity {
    public typealias URLRepresentation = EntityURLRepresentation<Self>
    /// The entity in another URL: its identifier.
    public var urlRepresentationParameter: String { id.entityIdentifierString.urlRepresentationParameter }
}

/// An enumeration whose cases have URLs.
public protocol URLRepresentableEnum: AppEnum, CustomURLRepresentationParameterConvertible {
    static var urlRepresentation: EnumURLRepresentation<Self> { get }
}

extension URLRepresentableEnum {
    public typealias URLRepresentation = EnumURLRepresentation<Self>
    /// The case in another URL: its raw value.
    public var urlRepresentationParameter: String { String(describing: rawValue).urlRepresentationParameter }
}

/// An intent that opens its URL: running it hands the URL, parameters in place, to the page's
/// opener, as `OpenURLIntent` does.
public protocol URLRepresentableIntent: AppIntent {
    static var urlRepresentation: IntentURLRepresentation<Self> { get }
}

extension URLRepresentableIntent {
    public typealias URLRepresentation = IntentURLRepresentation<Self>

    public func perform() async throws -> IntentResultContainer<Never, Never, Never, Never> {
        if let url = Self.urlRepresentation._url(for: self) {
            await MainActor.run { OpenURLAction.systemHandler?(url) }
        }
        return .result()
    }
}
