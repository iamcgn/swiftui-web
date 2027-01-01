// App Shortcuts and the SwiftUI views that run intents. A web page has no Shortcuts app and no
// Siri, so the shortcuts an app declares are kept as values and never offered; the Siri tip and
// the link to Shortcuts show nothing. A button or toggle made with an intent runs the intent's
// `perform()` when pressed, as it does in an app on iOS. Asking the system for something is a
// stub only in a browser and the desktop app, since neither has Siri or Shortcuts: updating the
// shortcuts' parameters, donating, and the Siri tip and Shortcuts link each warn once in the
// console (`_WebStub`) and answer as above. Intents the app runs itself are not stubs.
import WebFoundation   // Foundation, with LocalizedStringResource on wasm and Linux
import SwiftUI

/// A word Siri fills into a phrase.
public enum AppShortcutPhraseToken: Hashable, Sendable {
    /// The app's name.
    case applicationName
}

/// A phrase that runs a shortcut: `"Start a workout in \(.applicationName)"`.
public struct AppShortcutPhrase<Intent: AppIntent>: ExpressibleByStringInterpolation {
    /// The phrase, with `${applicationName}` and each parameter's key path in place.
    public let text: String

    public init(_ value: String) { text = value }
    public init(stringLiteral value: String) { text = value }
    public init(stringInterpolation: StringInterpolation) { text = stringInterpolation.text }

    public struct StringInterpolation: StringInterpolationProtocol {
        var text = ""
        public init(literalCapacity: Int, interpolationCount: Int) {}
        public mutating func appendLiteral(_ literal: String) { text += literal }
        public mutating func appendInterpolation(_ token: AppShortcutPhraseToken) { text += "${applicationName}" }
        public mutating func appendInterpolation<Value: _IntentValue & Sendable, Subject: KeyPath<Intent, IntentParameter<Value>>>(_ subject: Subject) {
            text += "${\(subject)}"
        }
    }
}

/// A phrase that should not run a shortcut.
public struct NegativeAppShortcutPhrase: ExpressibleByStringInterpolation {
    public let text: String
    public init(_ value: String) { text = value }
    public init(stringLiteral value: String) { text = value }
    public init(stringInterpolation: StringInterpolation) { text = stringInterpolation.text }

    public struct StringInterpolation: StringInterpolationProtocol {
        var text = ""
        public init(literalCapacity: Int, interpolationCount: Int) {}
        public mutating func appendLiteral(_ literal: String) { text += literal }
        public mutating func appendInterpolation(_ token: AppShortcutPhraseToken) { text += "${applicationName}" }
    }
}

/// The phrases that should not run any of the app's shortcuts.
public struct NegativeAppShortcutPhrases: Sendable {
    /// The phrases, as text.
    public let phrases: [String]
    public init(phrases: [NegativeAppShortcutPhrase]) { self.phrases = phrases.map(\.text) }
}

/// A shortcut the app offers without the user setting it up: an intent and its phrases.
public struct AppShortcut {
    /// The intent's type name.
    public let intentIdentifier: String
    /// The phrases, as text.
    public let phrases: [String]
    public let shortTitle: LocalizedStringResource?
    public let systemImageName: String?
    /// How the shortcut offers one of the intent's parameters, if it does.
    public internal(set) var _parameterPresentation: AppShortcutParameterPresentationInfo? = nil

    public init<Intent: AppIntent>(intent: Intent, phrases: [AppShortcutPhrase<Intent>], shortTitle: LocalizedStringResource? = nil, systemImageName: String? = nil) {
        intentIdentifier = Intent.persistentIdentifier
        self.phrases = phrases.map(\.text)
        self.shortTitle = shortTitle
        self.systemImageName = systemImageName
    }
}

/// Builds an app's list of shortcuts.
@resultBuilder
public enum AppShortcutsBuilder {
    public static func buildExpression(_ component: AppShortcut) -> [AppShortcut] { [component] }
    public static func buildBlock(_ components: [AppShortcut]...) -> [AppShortcut] { components.flatMap { $0 } }
    public static func buildBlock() -> [AppShortcut] { [] }
    public static func buildOptional(_ appShortcuts: [AppShortcut]?) -> [AppShortcut] { appShortcuts ?? [] }
    public static func buildEither(first component: [AppShortcut]) -> [AppShortcut] { component }
    public static func buildEither(second component: [AppShortcut]) -> [AppShortcut] { component }
    public static func buildArray(_ components: [[AppShortcut]]) -> [AppShortcut] { components.flatMap { $0 } }
    public static func buildLimitedAvailability(_ components: [AppShortcut]) -> [AppShortcut] { components }
}

/// The app's shortcuts. On iOS the system reads them at install; nothing reads them on the web.
public protocol AppShortcutsProvider: Sendable {
    @AppShortcutsBuilder static var appShortcuts: [AppShortcut] { get }
    static var shortcutTileColor: ShortcutTileColor { get }
    /// Phrases that sound like the app's shortcuts but should not run them.
    static var negativePhrases: NegativeAppShortcutPhrases { get }
}

extension AppShortcutsProvider {
    public static var shortcutTileColor: ShortcutTileColor { .navy }
    public static var negativePhrases: NegativeAppShortcutPhrases { NegativeAppShortcutPhrases(phrases: []) }
    /// Tells Siri the shortcuts' parameter options changed. Nothing listens on the web.
    public static func updateAppShortcutParameters() {
        // Stub only (SwiftUI Web): a browser and the desktop app have no Siri or Shortcuts to tell.
        _WebStub.used("AppShortcutsProvider.updateAppShortcutParameters()", "nothing hears of the change")
    }
}

/// The color of an app's tiles in Shortcuts.
public enum ShortcutTileColor: Hashable, Sendable {
    case red, orange, tangerine, yellow, lime, teal, lightBlue, blue, navy, grape, purple, pink, grayBlue, grayGreen, grayBrown
}

/// The donations the app made, so it can delete them. On iOS Siri learns from them; nothing
/// learns on the web, but the manager keeps them for the page's life, so deleting the ones that
/// match a predicate behaves as it does on iOS.
public struct IntentDonationManager: Sendable {
    public static var shared: IntentDonationManager { IntentDonationManager() }

    struct Donation {
        let identifier: IntentDonationIdentifier
        let intentType: String
        let entities: [EntityIdentifier]
    }

    private final class Log: @unchecked Sendable {
        let lock = NSLock()
        var donations: [Donation] = []
    }

    private static let log = Log()

    /// Keeps a donation of an intent, with the entities its parameters hold.
    static func record<Intent: AppIntent>(_ intent: Intent) -> IntentDonationIdentifier {
        let donation = Donation(identifier: IntentDonationIdentifier(), intentType: Intent.persistentIdentifier,
                                entities: entityIdentifiers(in: intent))
        log.lock.lock()
        log.donations.append(donation)
        log.lock.unlock()
        return donation.identifier
    }

    /// The entities an intent's parameters hold, one or many.
    private static func entityIdentifiers(in intent: some AppIntent) -> [EntityIdentifier] {
        Mirror(reflecting: intent).children.flatMap { child -> [EntityIdentifier] in
            guard let parameter = child.value as? any _EntityHolding else { return [] }
            return parameter._entityIdentifiers
        }
    }

    /// Donates an intent the app ran, as `intent.donate()` does.
    @discardableResult
    public func donate<Intent: AppIntent>(intent: Intent) -> IntentDonationIdentifier {
        // Stub only (SwiftUI Web): a browser and the desktop app have no Siri, so nothing learns from a donation.
        _WebStub.used("IntentDonationManager.donate(intent:)", "the donation is kept for the page, so it can be deleted, and nothing learns from it")
        return Self.record(intent)
    }

    /// Donates an intent the app ran, as `intent.donate()` does.
    @discardableResult
    public func donate<Intent: AppIntent>(intent: Intent) async throws -> IntentDonationIdentifier {
        // Stub only (SwiftUI Web): a browser and the desktop app have no Siri, so nothing learns from a donation.
        _WebStub.used("IntentDonationManager.donate(intent:)", "the donation is kept for the page, so it can be deleted, and nothing learns from it")
        return Self.record(intent)
    }

    /// Donates an intent the app ran with its result.
    @discardableResult
    public func donate<Intent: AppIntent>(intent: Intent, result: some IntentResult) async throws -> IntentDonationIdentifier {
        // Stub only (SwiftUI Web): a browser and the desktop app have no Siri, so nothing learns from a donation.
        _WebStub.used("IntentDonationManager.donate(intent:result:)", "the donation is kept for the page, so it can be deleted, and nothing learns from it")
        return Self.record(intent)
    }

    /// Deletes the donations that match.
    public func deleteDonations(matching predicate: IntentDonationMatchingPredicate) async throws {
        Self.removeDonations(matching: predicate)
    }

    /// Takes matching donations out of the log (synchronous, as the lock must not span a suspension).
    static func removeDonations(matching predicate: IntentDonationMatchingPredicate) {
        log.lock.lock()
        log.donations.removeAll { predicate.matches($0) }
        log.lock.unlock()
    }

    /// How many kept donations match; 0 after deleting them.
    public func _donationCount(matching predicate: IntentDonationMatchingPredicate) -> Int {
        Self.log.lock.lock()
        defer { Self.log.lock.unlock() }
        return Self.log.donations.filter { predicate.matches($0) }.count
    }
}

/// A parameter that can say which entities it holds.
protocol _EntityHolding {
    var _entityIdentifiers: [EntityIdentifier] { get }
}

extension IntentParameter: _EntityHolding {
    var _entityIdentifiers: [EntityIdentifier] {
        guard case .set(let value) = valueState else { return [] }
        if let entity = value as? any AppEntity { return [identifier(of: entity)] }
        if let entities = value as? [any AppEntity] { return entities.map { identifier(of: $0) } }
        return []
    }

    private func identifier(of entity: some AppEntity) -> EntityIdentifier { EntityIdentifier(for: entity) }
}

/// Which donations to delete.
public struct IntentDonationMatchingPredicate: Sendable {
    private let test: @Sendable (IntentDonationManager.Donation) -> Bool

    private init(_ test: @escaping @Sendable (IntentDonationManager.Donation) -> Bool) { self.test = test }

    func matches(_ donation: IntentDonationManager.Donation) -> Bool { test(donation) }

    /// Every donation of an intent type.
    public static func intentType<Intent: AppIntent>(_ intentType: Intent.Type) -> IntentDonationMatchingPredicate {
        let name = Intent.persistentIdentifier
        return IntentDonationMatchingPredicate { $0.intentType == name }
    }

    /// The donations of an intent type whose parameters hold an entity.
    public static func intentType<Intent: AppIntent>(_ intentType: Intent.Type, entityIdentifier: EntityIdentifier) -> IntentDonationMatchingPredicate {
        let name = Intent.persistentIdentifier
        return IntentDonationMatchingPredicate { $0.intentType == name && $0.entities.contains(entityIdentifier) }
    }

    /// Every donation whose parameters hold an entity.
    public static func entityIdentifier(_ entityIdentifier: EntityIdentifier) -> IntentDonationMatchingPredicate {
        IntentDonationMatchingPredicate { $0.entities.contains(entityIdentifier) }
    }

    /// One donation.
    public static func donationIdentifier(_ donationIdentifier: IntentDonationIdentifier) -> IntentDonationMatchingPredicate {
        IntentDonationMatchingPredicate { $0.identifier == donationIdentifier }
    }

    /// Several donations.
    public static func donationIdentifiers(_ donationIdentifiers: [IntentDonationIdentifier]) -> IntentDonationMatchingPredicate {
        let identifiers = Set(donationIdentifiers)
        return IntentDonationMatchingPredicate { identifiers.contains($0.identifier) }
    }
}

// MARK: SwiftUI

/// Runs an intent for a button or toggle, dropping its result (a widget's button does too).
private func run<Intent: AppIntent>(_ intent: Intent) {
    Task { _ = try? await intent.perform() }
}

extension Button {
    /// A button that runs an intent.
    @preconcurrency nonisolated public init<Intent: AppIntent>(intent: Intent, @ViewBuilder label: () -> Label) {
        self.init(action: { run(intent) }, label: label)
    }

    /// A button with a role that runs an intent.
    @preconcurrency nonisolated public init<Intent: AppIntent>(role: ButtonRole?, intent: Intent, @ViewBuilder label: () -> Label) {
        self.init(role: role, action: { run(intent) }, label: label)
    }
}

extension Button where Label == Text {
    /// A button titled from a localized key that runs an intent.
    @preconcurrency nonisolated public init<Intent: AppIntent>(_ titleKey: LocalizedStringKey, intent: Intent) {
        self.init(titleKey, action: { run(intent) })
    }

    /// A button titled from a string that runs an intent.
    @_disfavoredOverload
    @preconcurrency nonisolated public init<S: StringProtocol, Intent: AppIntent>(_ title: S, intent: Intent) {
        self.init(title, action: { run(intent) })
    }
}

extension Button where Label == SwiftUI.Label<Text, Image> {
    /// A button with a localized title, a symbol and an optional role that runs an intent.
    @preconcurrency nonisolated public init(_ titleKey: LocalizedStringKey, systemImage: String, role: ButtonRole? = nil, intent: some AppIntent) {
        self.init(titleKey, systemImage: systemImage, role: role, action: { run(intent) })
    }

    /// A button with a string title, a symbol and an optional role that runs an intent.
    @_disfavoredOverload
    @preconcurrency nonisolated public init(_ title: some StringProtocol, systemImage: String, role: ButtonRole? = nil, intent: some AppIntent) {
        self.init(title, systemImage: systemImage, role: role, action: { run(intent) })
    }
}

extension Toggle {
    /// A toggle that shows `isOn` and runs an intent when the user flips it.
    @MainActor
    public init<Intent: AppIntent>(isOn: Bool, intent: Intent, @ViewBuilder label: () -> Label) {
        self.init(isOn: Binding(get: { isOn }, set: { _ in run(intent) }), label: label)
    }
}

extension Toggle where Label == Text {
    /// A toggle titled from a localized key that runs an intent.
    @MainActor
    public init<Intent: AppIntent>(_ titleKey: LocalizedStringKey, isOn: Bool, intent: Intent) {
        self.init(isOn: isOn, intent: intent) { Text(titleKey) }
    }

    /// A toggle titled from a string that runs an intent.
    @_disfavoredOverload
    @MainActor
    public init<S: StringProtocol, Intent: AppIntent>(_ title: S, isOn: Bool, intent: Intent) {
        self.init(isOn: isOn, intent: intent) { Text(title) }
    }
}

/// A tip suggesting the phrase that runs an intent. Siri can't be asked on the web, so it shows
/// nothing.
public struct SiriTipView: View {
    public init<Intent: AppIntent>(intent: Intent, isVisible: Binding<Bool> = .constant(true)) {}
    public var body: some View {
        // Stub only (SwiftUI Web): a browser and the desktop app have no Siri to suggest the phrase to.
        _WebStub.used("SiriTipView(intent:isVisible:)", "the tip shows nothing")
        return EmptyView()
    }
}

/// A link to the app's shortcuts in the Shortcuts app. There is no Shortcuts app on the web, so
/// it shows nothing.
public struct ShortcutsLink: View {
    public init(action: (() -> Void)? = nil) {}
    public var body: some View {
        // Stub only (SwiftUI Web): a browser and the desktop app have no Shortcuts app to open.
        _WebStub.used("ShortcutsLink(action:)", "the link shows nothing")
        return EmptyView()
    }
}

/// The look of a Siri tip.
public struct SiriTipViewStyle: Hashable, Sendable {
    let name: String
    public static var automatic: SiriTipViewStyle { SiriTipViewStyle(name: "automatic") }
    public static var light: SiriTipViewStyle { SiriTipViewStyle(name: "light") }
    public static var dark: SiriTipViewStyle { SiriTipViewStyle(name: "dark") }
}

/// The look of a Shortcuts link.
public struct ShortcutsLinkStyle: Hashable, Sendable {
    let name: String
    public static var automatic: ShortcutsLinkStyle { ShortcutsLinkStyle(name: "automatic") }
    public static var automaticOutline: ShortcutsLinkStyle { ShortcutsLinkStyle(name: "automaticOutline") }
    public static var light: ShortcutsLinkStyle { ShortcutsLinkStyle(name: "light") }
    public static var lightOutline: ShortcutsLinkStyle { ShortcutsLinkStyle(name: "lightOutline") }
    public static var dark: ShortcutsLinkStyle { ShortcutsLinkStyle(name: "dark") }
    public static var darkOutline: ShortcutsLinkStyle { ShortcutsLinkStyle(name: "darkOutline") }
}

extension View {
    /// Sets the look of Siri tips inside: nothing to style on the web.
    public func siriTipViewStyle(_ style: SiriTipViewStyle) -> Self { self }
    /// Sets the look of Shortcuts links inside: nothing to style on the web.
    public func shortcutsLinkStyle(_ style: ShortcutsLinkStyle) -> Self { self }
}
