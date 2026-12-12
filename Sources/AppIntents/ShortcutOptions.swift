// App Shortcuts with a parameter, the scene intents of iOS 26, intent packages and the intents
// a widget offers as relevant. On iOS the system reads these to fill Spotlight and the Shortcuts
// app with one shortcut per option, to bring a scene forward before an intent runs, and to
// suggest widgets in the Smart Stack. None of those exist on a web page, so the values are kept
// as the app built them, and a scene intent runs its navigation on the page's one scene.
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif
import UIKit

// MARK: - Shortcut parameters

/// A group of a parameter's options that Shortcuts lists as shortcuts of their own.
public protocol AppShortcutOptionsCollectionProtocol {
    associatedtype Provider: DynamicOptionsProvider
    /// What lists the options.
    var dynamicOptionsProvider: Provider { get }
    /// The group's name.
    var title: LocalizedStringResource { get }
    /// The symbol shown for the group.
    var systemImageName: String { get }
}

/// The option groups a parameter presentation offers, as its builder collects them.
public protocol AppShortcutOptionsCollectionSpecification {
    associatedtype Value
    /// Each group's name and symbol, in order.
    var _optionsCollections: [AppShortcutOptionsCollectionInfo] { get }
}

/// A group of a parameter's options, listed by a provider such as an entity query.
public struct AppShortcutOptionsCollection<Provider: DynamicOptionsProvider>: AppShortcutOptionsCollectionProtocol, AppShortcutOptionsCollectionSpecification {
    public typealias Value = Provider.Result.Result
    public let dynamicOptionsProvider: Provider
    public let title: LocalizedStringResource
    public let systemImageName: String

    public init(_ provider: Provider, title: LocalizedStringResource, systemImageName: String) {
        dynamicOptionsProvider = provider
        self.title = title
        self.systemImageName = systemImageName
    }

    public var _optionsCollections: [AppShortcutOptionsCollectionInfo] { [AppShortcutOptionsCollectionInfo(self)] }
}

/// A group's name and symbol, without its provider.
public struct AppShortcutOptionsCollectionInfo: Sendable, Hashable {
    public let title: String
    public let systemImageName: String

    public init<Collection: AppShortcutOptionsCollectionProtocol>(_ collection: Collection) {
        title = collection.title.key
        systemImageName = collection.systemImageName
    }
}

/// The groups a builder collected.
public struct AppShortcutOptionsCollectionList<Value>: AppShortcutOptionsCollectionSpecification {
    public let _optionsCollections: [AppShortcutOptionsCollectionInfo]
    init(_ collections: [AppShortcutOptionsCollectionInfo]) { _optionsCollections = collections }
}

/// Collects up to fifteen option groups for a parameter presentation.
@resultBuilder
public enum AppShortcutOptionsCollectionSpecificationBuilder {
    public static func buildBlock<C0: AppShortcutOptionsCollectionProtocol>(_ c0: C0) -> AppShortcutOptionsCollectionList<C0.Provider.Result.Result> {
        AppShortcutOptionsCollectionList([AppShortcutOptionsCollectionInfo(c0)])
    }
    public static func buildBlock<C0: AppShortcutOptionsCollectionProtocol, C1: AppShortcutOptionsCollectionProtocol>(_ c0: C0, _ c1: C1) -> AppShortcutOptionsCollectionList<C0.Provider.Result.Result> {
        AppShortcutOptionsCollectionList([AppShortcutOptionsCollectionInfo(c0), AppShortcutOptionsCollectionInfo(c1)])
    }
    public static func buildBlock<C0: AppShortcutOptionsCollectionProtocol, C1: AppShortcutOptionsCollectionProtocol, C2: AppShortcutOptionsCollectionProtocol>(_ c0: C0, _ c1: C1, _ c2: C2) -> AppShortcutOptionsCollectionList<C0.Provider.Result.Result> {
        AppShortcutOptionsCollectionList([AppShortcutOptionsCollectionInfo(c0), AppShortcutOptionsCollectionInfo(c1), AppShortcutOptionsCollectionInfo(c2)])
    }
    public static func buildBlock<C0: AppShortcutOptionsCollectionProtocol, C1: AppShortcutOptionsCollectionProtocol, C2: AppShortcutOptionsCollectionProtocol, C3: AppShortcutOptionsCollectionProtocol>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3) -> AppShortcutOptionsCollectionList<C0.Provider.Result.Result> {
        AppShortcutOptionsCollectionList([AppShortcutOptionsCollectionInfo(c0), AppShortcutOptionsCollectionInfo(c1), AppShortcutOptionsCollectionInfo(c2), AppShortcutOptionsCollectionInfo(c3)])
    }
    public static func buildBlock<C0: AppShortcutOptionsCollectionProtocol, C1: AppShortcutOptionsCollectionProtocol, C2: AppShortcutOptionsCollectionProtocol, C3: AppShortcutOptionsCollectionProtocol, C4: AppShortcutOptionsCollectionProtocol>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4) -> AppShortcutOptionsCollectionList<C0.Provider.Result.Result> {
        AppShortcutOptionsCollectionList([AppShortcutOptionsCollectionInfo(c0), AppShortcutOptionsCollectionInfo(c1), AppShortcutOptionsCollectionInfo(c2), AppShortcutOptionsCollectionInfo(c3), AppShortcutOptionsCollectionInfo(c4)])
    }
    public static func buildBlock<C0: AppShortcutOptionsCollectionProtocol, C1: AppShortcutOptionsCollectionProtocol, C2: AppShortcutOptionsCollectionProtocol, C3: AppShortcutOptionsCollectionProtocol, C4: AppShortcutOptionsCollectionProtocol, C5: AppShortcutOptionsCollectionProtocol>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5) -> AppShortcutOptionsCollectionList<C0.Provider.Result.Result> {
        AppShortcutOptionsCollectionList([AppShortcutOptionsCollectionInfo(c0), AppShortcutOptionsCollectionInfo(c1), AppShortcutOptionsCollectionInfo(c2), AppShortcutOptionsCollectionInfo(c3), AppShortcutOptionsCollectionInfo(c4), AppShortcutOptionsCollectionInfo(c5)])
    }
    public static func buildBlock<C0: AppShortcutOptionsCollectionProtocol, C1: AppShortcutOptionsCollectionProtocol, C2: AppShortcutOptionsCollectionProtocol, C3: AppShortcutOptionsCollectionProtocol, C4: AppShortcutOptionsCollectionProtocol, C5: AppShortcutOptionsCollectionProtocol, C6: AppShortcutOptionsCollectionProtocol>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6) -> AppShortcutOptionsCollectionList<C0.Provider.Result.Result> {
        AppShortcutOptionsCollectionList([AppShortcutOptionsCollectionInfo(c0), AppShortcutOptionsCollectionInfo(c1), AppShortcutOptionsCollectionInfo(c2), AppShortcutOptionsCollectionInfo(c3), AppShortcutOptionsCollectionInfo(c4), AppShortcutOptionsCollectionInfo(c5), AppShortcutOptionsCollectionInfo(c6)])
    }
    public static func buildBlock<C0: AppShortcutOptionsCollectionProtocol, C1: AppShortcutOptionsCollectionProtocol, C2: AppShortcutOptionsCollectionProtocol, C3: AppShortcutOptionsCollectionProtocol, C4: AppShortcutOptionsCollectionProtocol, C5: AppShortcutOptionsCollectionProtocol, C6: AppShortcutOptionsCollectionProtocol, C7: AppShortcutOptionsCollectionProtocol>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7) -> AppShortcutOptionsCollectionList<C0.Provider.Result.Result> {
        AppShortcutOptionsCollectionList([AppShortcutOptionsCollectionInfo(c0), AppShortcutOptionsCollectionInfo(c1), AppShortcutOptionsCollectionInfo(c2), AppShortcutOptionsCollectionInfo(c3), AppShortcutOptionsCollectionInfo(c4), AppShortcutOptionsCollectionInfo(c5), AppShortcutOptionsCollectionInfo(c6), AppShortcutOptionsCollectionInfo(c7)])
    }
    public static func buildBlock<C0: AppShortcutOptionsCollectionProtocol, C1: AppShortcutOptionsCollectionProtocol, C2: AppShortcutOptionsCollectionProtocol, C3: AppShortcutOptionsCollectionProtocol, C4: AppShortcutOptionsCollectionProtocol, C5: AppShortcutOptionsCollectionProtocol, C6: AppShortcutOptionsCollectionProtocol, C7: AppShortcutOptionsCollectionProtocol, C8: AppShortcutOptionsCollectionProtocol>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7, _ c8: C8) -> AppShortcutOptionsCollectionList<C0.Provider.Result.Result> {
        AppShortcutOptionsCollectionList([AppShortcutOptionsCollectionInfo(c0), AppShortcutOptionsCollectionInfo(c1), AppShortcutOptionsCollectionInfo(c2), AppShortcutOptionsCollectionInfo(c3), AppShortcutOptionsCollectionInfo(c4), AppShortcutOptionsCollectionInfo(c5), AppShortcutOptionsCollectionInfo(c6), AppShortcutOptionsCollectionInfo(c7), AppShortcutOptionsCollectionInfo(c8)])
    }
    public static func buildBlock<C0: AppShortcutOptionsCollectionProtocol, C1: AppShortcutOptionsCollectionProtocol, C2: AppShortcutOptionsCollectionProtocol, C3: AppShortcutOptionsCollectionProtocol, C4: AppShortcutOptionsCollectionProtocol, C5: AppShortcutOptionsCollectionProtocol, C6: AppShortcutOptionsCollectionProtocol, C7: AppShortcutOptionsCollectionProtocol, C8: AppShortcutOptionsCollectionProtocol, C9: AppShortcutOptionsCollectionProtocol>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7, _ c8: C8, _ c9: C9) -> AppShortcutOptionsCollectionList<C0.Provider.Result.Result> {
        AppShortcutOptionsCollectionList([AppShortcutOptionsCollectionInfo(c0), AppShortcutOptionsCollectionInfo(c1), AppShortcutOptionsCollectionInfo(c2), AppShortcutOptionsCollectionInfo(c3), AppShortcutOptionsCollectionInfo(c4), AppShortcutOptionsCollectionInfo(c5), AppShortcutOptionsCollectionInfo(c6), AppShortcutOptionsCollectionInfo(c7), AppShortcutOptionsCollectionInfo(c8), AppShortcutOptionsCollectionInfo(c9)])
    }
    public static func buildBlock<C0: AppShortcutOptionsCollectionProtocol, C1: AppShortcutOptionsCollectionProtocol, C2: AppShortcutOptionsCollectionProtocol, C3: AppShortcutOptionsCollectionProtocol, C4: AppShortcutOptionsCollectionProtocol, C5: AppShortcutOptionsCollectionProtocol, C6: AppShortcutOptionsCollectionProtocol, C7: AppShortcutOptionsCollectionProtocol, C8: AppShortcutOptionsCollectionProtocol, C9: AppShortcutOptionsCollectionProtocol, C10: AppShortcutOptionsCollectionProtocol>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7, _ c8: C8, _ c9: C9, _ c10: C10) -> AppShortcutOptionsCollectionList<C0.Provider.Result.Result> {
        AppShortcutOptionsCollectionList([AppShortcutOptionsCollectionInfo(c0), AppShortcutOptionsCollectionInfo(c1), AppShortcutOptionsCollectionInfo(c2), AppShortcutOptionsCollectionInfo(c3), AppShortcutOptionsCollectionInfo(c4), AppShortcutOptionsCollectionInfo(c5), AppShortcutOptionsCollectionInfo(c6), AppShortcutOptionsCollectionInfo(c7), AppShortcutOptionsCollectionInfo(c8), AppShortcutOptionsCollectionInfo(c9), AppShortcutOptionsCollectionInfo(c10)])
    }
    public static func buildBlock<C0: AppShortcutOptionsCollectionProtocol, C1: AppShortcutOptionsCollectionProtocol, C2: AppShortcutOptionsCollectionProtocol, C3: AppShortcutOptionsCollectionProtocol, C4: AppShortcutOptionsCollectionProtocol, C5: AppShortcutOptionsCollectionProtocol, C6: AppShortcutOptionsCollectionProtocol, C7: AppShortcutOptionsCollectionProtocol, C8: AppShortcutOptionsCollectionProtocol, C9: AppShortcutOptionsCollectionProtocol, C10: AppShortcutOptionsCollectionProtocol, C11: AppShortcutOptionsCollectionProtocol>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7, _ c8: C8, _ c9: C9, _ c10: C10, _ c11: C11) -> AppShortcutOptionsCollectionList<C0.Provider.Result.Result> {
        AppShortcutOptionsCollectionList([AppShortcutOptionsCollectionInfo(c0), AppShortcutOptionsCollectionInfo(c1), AppShortcutOptionsCollectionInfo(c2), AppShortcutOptionsCollectionInfo(c3), AppShortcutOptionsCollectionInfo(c4), AppShortcutOptionsCollectionInfo(c5), AppShortcutOptionsCollectionInfo(c6), AppShortcutOptionsCollectionInfo(c7), AppShortcutOptionsCollectionInfo(c8), AppShortcutOptionsCollectionInfo(c9), AppShortcutOptionsCollectionInfo(c10), AppShortcutOptionsCollectionInfo(c11)])
    }
    public static func buildBlock<C0: AppShortcutOptionsCollectionProtocol, C1: AppShortcutOptionsCollectionProtocol, C2: AppShortcutOptionsCollectionProtocol, C3: AppShortcutOptionsCollectionProtocol, C4: AppShortcutOptionsCollectionProtocol, C5: AppShortcutOptionsCollectionProtocol, C6: AppShortcutOptionsCollectionProtocol, C7: AppShortcutOptionsCollectionProtocol, C8: AppShortcutOptionsCollectionProtocol, C9: AppShortcutOptionsCollectionProtocol, C10: AppShortcutOptionsCollectionProtocol, C11: AppShortcutOptionsCollectionProtocol, C12: AppShortcutOptionsCollectionProtocol>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7, _ c8: C8, _ c9: C9, _ c10: C10, _ c11: C11, _ c12: C12) -> AppShortcutOptionsCollectionList<C0.Provider.Result.Result> {
        AppShortcutOptionsCollectionList([AppShortcutOptionsCollectionInfo(c0), AppShortcutOptionsCollectionInfo(c1), AppShortcutOptionsCollectionInfo(c2), AppShortcutOptionsCollectionInfo(c3), AppShortcutOptionsCollectionInfo(c4), AppShortcutOptionsCollectionInfo(c5), AppShortcutOptionsCollectionInfo(c6), AppShortcutOptionsCollectionInfo(c7), AppShortcutOptionsCollectionInfo(c8), AppShortcutOptionsCollectionInfo(c9), AppShortcutOptionsCollectionInfo(c10), AppShortcutOptionsCollectionInfo(c11), AppShortcutOptionsCollectionInfo(c12)])
    }
    public static func buildBlock<C0: AppShortcutOptionsCollectionProtocol, C1: AppShortcutOptionsCollectionProtocol, C2: AppShortcutOptionsCollectionProtocol, C3: AppShortcutOptionsCollectionProtocol, C4: AppShortcutOptionsCollectionProtocol, C5: AppShortcutOptionsCollectionProtocol, C6: AppShortcutOptionsCollectionProtocol, C7: AppShortcutOptionsCollectionProtocol, C8: AppShortcutOptionsCollectionProtocol, C9: AppShortcutOptionsCollectionProtocol, C10: AppShortcutOptionsCollectionProtocol, C11: AppShortcutOptionsCollectionProtocol, C12: AppShortcutOptionsCollectionProtocol, C13: AppShortcutOptionsCollectionProtocol>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7, _ c8: C8, _ c9: C9, _ c10: C10, _ c11: C11, _ c12: C12, _ c13: C13) -> AppShortcutOptionsCollectionList<C0.Provider.Result.Result> {
        AppShortcutOptionsCollectionList([AppShortcutOptionsCollectionInfo(c0), AppShortcutOptionsCollectionInfo(c1), AppShortcutOptionsCollectionInfo(c2), AppShortcutOptionsCollectionInfo(c3), AppShortcutOptionsCollectionInfo(c4), AppShortcutOptionsCollectionInfo(c5), AppShortcutOptionsCollectionInfo(c6), AppShortcutOptionsCollectionInfo(c7), AppShortcutOptionsCollectionInfo(c8), AppShortcutOptionsCollectionInfo(c9), AppShortcutOptionsCollectionInfo(c10), AppShortcutOptionsCollectionInfo(c11), AppShortcutOptionsCollectionInfo(c12), AppShortcutOptionsCollectionInfo(c13)])
    }
    public static func buildBlock<C0: AppShortcutOptionsCollectionProtocol, C1: AppShortcutOptionsCollectionProtocol, C2: AppShortcutOptionsCollectionProtocol, C3: AppShortcutOptionsCollectionProtocol, C4: AppShortcutOptionsCollectionProtocol, C5: AppShortcutOptionsCollectionProtocol, C6: AppShortcutOptionsCollectionProtocol, C7: AppShortcutOptionsCollectionProtocol, C8: AppShortcutOptionsCollectionProtocol, C9: AppShortcutOptionsCollectionProtocol, C10: AppShortcutOptionsCollectionProtocol, C11: AppShortcutOptionsCollectionProtocol, C12: AppShortcutOptionsCollectionProtocol, C13: AppShortcutOptionsCollectionProtocol, C14: AppShortcutOptionsCollectionProtocol>(_ c0: C0, _ c1: C1, _ c2: C2, _ c3: C3, _ c4: C4, _ c5: C5, _ c6: C6, _ c7: C7, _ c8: C8, _ c9: C9, _ c10: C10, _ c11: C11, _ c12: C12, _ c13: C13, _ c14: C14) -> AppShortcutOptionsCollectionList<C0.Provider.Result.Result> {
        AppShortcutOptionsCollectionList([AppShortcutOptionsCollectionInfo(c0), AppShortcutOptionsCollectionInfo(c1), AppShortcutOptionsCollectionInfo(c2), AppShortcutOptionsCollectionInfo(c3), AppShortcutOptionsCollectionInfo(c4), AppShortcutOptionsCollectionInfo(c5), AppShortcutOptionsCollectionInfo(c6), AppShortcutOptionsCollectionInfo(c7), AppShortcutOptionsCollectionInfo(c8), AppShortcutOptionsCollectionInfo(c9), AppShortcutOptionsCollectionInfo(c10), AppShortcutOptionsCollectionInfo(c11), AppShortcutOptionsCollectionInfo(c12), AppShortcutOptionsCollectionInfo(c13), AppShortcutOptionsCollectionInfo(c14)])
    }
}

/// The text of a parameter presentation's summary, with parameters interpolated by key path:
/// `"Open \(\.$folder)"`.
public struct AppShortcutParameterPresentationSummaryString<Intent: AppIntent>: ExpressibleByStringInterpolation, Sendable {
    public typealias StringLiteralType = String
    public typealias ExtendedGraphemeClusterLiteralType = String
    public typealias UnicodeScalarLiteralType = String

    /// The text, with `${parameter}` where each parameter goes.
    public let text: String

    public init(_ value: String) { text = value }
    public init(stringLiteral value: String) { text = value }
    public init(stringInterpolation: StringInterpolation) { text = stringInterpolation.text }

    public struct StringInterpolation: StringInterpolationProtocol {
        public typealias StringLiteralType = String
        var text = ""
        public init(literalCapacity: Int, interpolationCount: Int) {}
        public mutating func appendLiteral(_ literal: String) { text += literal }
        public mutating func appendInterpolation<Value: _IntentValue & Sendable>(_ parameter: KeyPath<Intent, IntentParameter<Value>>) {
            text += "${\(parameter)}"
        }
    }
}

/// The summary Shortcuts shows for each option's shortcut.
public struct AppShortcutParameterPresentationSummary<Intent: AppIntent>: ExpressibleByStringInterpolation, Sendable {
    public typealias StringInterpolation = AppShortcutParameterPresentationSummaryString<Intent>.StringInterpolation

    /// The text, with `${parameter}` where each parameter goes.
    public let text: String
    /// The strings table the text is looked up in, if not the default.
    public let table: String?

    public init(_ key: AppShortcutParameterPresentationSummaryString<Intent>, table: String? = nil) {
        text = key.text
        self.table = table
    }
    public init(stringLiteral value: String) { self.init(AppShortcutParameterPresentationSummaryString(value)) }
    public init(stringInterpolation: StringInterpolation) {
        self.init(AppShortcutParameterPresentationSummaryString(stringInterpolation: stringInterpolation))
    }
}

/// How a shortcut's parameter is offered: one shortcut per option, in named groups.
public struct AppShortcutParameterPresentation<Intent: AppIntent, Value: _IntentValue & Sendable> {
    /// The parameter's key path, as text.
    public let parameter: String
    public let summary: AppShortcutParameterPresentationSummary<Intent>
    public let optionsCollections: [AppShortcutOptionsCollectionInfo]

    public init<Specification: AppShortcutOptionsCollectionSpecification>(
        for parameter: KeyPath<Intent, IntentParameter<Value>>,
        summary: AppShortcutParameterPresentationSummary<Intent>,
        @AppShortcutOptionsCollectionSpecificationBuilder optionsCollections: () -> Specification
    ) {
        self.parameter = "\(parameter)"
        self.summary = summary
        self.optionsCollections = optionsCollections()._optionsCollections
    }
}

/// A shortcut's parameter presentation without its types.
public struct AppShortcutParameterPresentationInfo: Sendable, Hashable {
    public let parameter: String
    public let summary: String
    public let optionsCollections: [AppShortcutOptionsCollectionInfo]
}

extension AppShortcut {
    /// A shortcut that Shortcuts offers once per option of one of the intent's parameters.
    public init<Intent: AppIntent, Value: _IntentValue & Sendable>(
        intent: Intent, phrases: [AppShortcutPhrase<Intent>], shortTitle: LocalizedStringResource? = nil,
        systemImageName: String? = nil, parameterPresentation: AppShortcutParameterPresentation<Intent, Value>
    ) {
        self.init(intent: intent, phrases: phrases, shortTitle: shortTitle, systemImageName: systemImageName)
        _parameterPresentation = AppShortcutParameterPresentationInfo(
            parameter: parameterPresentation.parameter, summary: parameterPresentation.summary.text,
            optionsCollections: parameterPresentation.optionsCollections)
    }
}

extension AppShortcutsProvider {
    public typealias OptionsCollection<Provider: DynamicOptionsProvider> = AppShortcutOptionsCollection<Provider>
    public typealias ParameterPresentation<Intent: AppIntent, Value: _IntentValue & Sendable> = AppShortcutParameterPresentation<Intent, Value>
    public typealias Summary<Intent: AppIntent> = AppShortcutParameterPresentationSummary<Intent>
}

// MARK: - Scene intents

/// An intent that shows its result in a UIKit scene: the system brings the scene forward and
/// tells its delegate before the intent runs. The web page has one scene, which is the one used.
public protocol UISceneAppIntent: TargetContentProvidingIntent {
    /// Moves the scene to what the intent shows. Does nothing unless the intent says otherwise.
    @MainActor func performNavigation(forScene scene: UIScene) async throws
}

extension UISceneAppIntent {
    /// The identifier a scene matches to show the intent: the intent's type.
    public var contentIdentifier: String { Self.persistentIdentifier }

    /// The scene the intent runs in: the page's active scene.
    @MainActor public var uiScene: UIScene? {
        let scenes = UIApplication.shared.connectedScenes
        return scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
    }

    @MainActor public func performNavigation(forScene scene: UIScene) async throws {}

    /// Tells the scene's delegate, then navigates the scene. An intent that returns more
    /// declares its own `perform()` and calls `performNavigation(forScene:)` itself.
    public func perform() async throws -> IntentResultContainer<Never, Never, Never, Never> {
        try await Self._navigate(self)
        return .result()
    }

    @MainActor static func _navigate(_ intent: Self) async throws {
        guard let scene = intent.uiScene else { return }
        (scene.delegate as? any AppIntentSceneDelegate)?.scene(scene, willPerformAppIntent: intent)
        try await intent.performNavigation(forScene: scene)
    }
}

/// A scene delegate that hears about the intents about to run in its scene.
public protocol AppIntentSceneDelegate: UISceneDelegate {
    func scene(_ scene: UIScene, willPerformAppIntent intent: any UISceneAppIntent)
}

extension AppIntentSceneDelegate {
    public func scene(_ scene: UIScene, willPerformAppIntent intent: any UISceneAppIntent) {}
}

// MARK: - Extensions and packages

/// What an App Intents extension offers: its intents, read from the binary on iOS.
public struct AppIntentsExtensionConfiguration: Sendable {
    public init() {}
}

/// An app extension whose only job is to run the app's intents.
public protocol AppIntentsExtension {
    var configuration: AppIntentsExtensionConfiguration { get }
    init()
}

extension AppIntentsExtension {
    public var configuration: AppIntentsExtensionConfiguration { AppIntentsExtensionConfiguration() }
    /// The extension's entry point. The web has no extension process, so it only builds the
    /// extension.
    public static func main() { _ = Self().configuration }
}

/// A module whose intents the app takes in, listing the modules it takes in itself.
public protocol AppIntentsPackage {
    static var includedPackages: [any AppIntentsPackage.Type] { get }
}

extension AppIntentsPackage {
    public static var includedPackages: [any AppIntentsPackage.Type] { [] }
}

// MARK: - Relevant intents

/// When a widget configuration is worth showing in the Smart Stack.
public struct RelevantContext: Sendable, Hashable, CustomStringConvertible {
    /// A place the system works out on its own.
    public enum InferredLocation: Sendable, Hashable { case home, work, school, commute }
    public enum SleepCondition: Sendable, Hashable { case bedtime, wakeup }
    public enum FitnessCondition: Sendable, Hashable { case activeWorkout, activityRingsIncomplete }

    enum Kind: Sendable, Hashable {
        case date(Date, Date)
        case location(InferredLocation)
        case sleep(SleepCondition)
        case fitness(FitnessCondition)
    }

    let kind: Kind

    /// At a moment.
    public static func date(_ date: Date) -> RelevantContext { RelevantContext(kind: .date(date, date)) }
    /// Between two moments.
    public static func date(from start: Date, to end: Date) -> RelevantContext { RelevantContext(kind: .date(start, end)) }
    /// At a place the system infers.
    public static func location(inferred location: InferredLocation) -> RelevantContext { RelevantContext(kind: .location(location)) }
    /// Around bedtime or waking.
    public static func sleep(_ condition: SleepCondition) -> RelevantContext { RelevantContext(kind: .sleep(condition)) }
    /// During a workout, or while the rings are open.
    public static func fitness(_ condition: FitnessCondition) -> RelevantContext { RelevantContext(kind: .fitness(condition)) }

    public var description: String {
        switch kind {
        case .date(let start, let end): return start == end ? "date(\(start))" : "date(\(start) to \(end))"
        case .location(let location): return "location(\(location))"
        case .sleep(let condition): return "sleep(\(condition))"
        case .fitness(let condition): return "fitness(\(condition))"
        }
    }
}

/// A widget configuration the app says is relevant, and when.
public struct RelevantIntent: Sendable, CustomDebugStringConvertible {
    /// The configuration intent.
    public let intent: any WidgetConfigurationIntent
    /// The widget the configuration is for.
    public let widgetKind: String
    /// When it is relevant.
    public let relevance: RelevantContext

    public init<WidgetIntent: WidgetConfigurationIntent>(_ intent: WidgetIntent, widgetKind: String, relevance: RelevantContext) {
        self.intent = intent
        self.widgetKind = widgetKind
        self.relevance = relevance
    }

    public var debugDescription: String {
        "RelevantIntent(\(type(of: intent).persistentIdentifier), widgetKind: \(widgetKind), relevance: \(relevance))"
    }
}

/// Where the app keeps its relevant intents. No Smart Stack reads them on the web; the manager
/// keeps the latest list for the page's life.
public final class RelevantIntentManager: Sendable {
    public static let shared = RelevantIntentManager()

    private final class Store: @unchecked Sendable {
        let lock = NSLock()
        var intents: [RelevantIntent] = []
    }

    private let store = Store()

    private init() {}

    /// Replaces the app's relevant intents with these.
    public func updateRelevantIntents(_ relevantIntents: [RelevantIntent]) async throws {
        replace(with: relevantIntents)
    }

    /// The relevant intents the app gave last.
    public var _relevantIntents: [RelevantIntent] {
        store.lock.withLock { store.intents }
    }

    private func replace(with intents: [RelevantIntent]) {
        store.lock.withLock { store.intents = intents }
    }
}
