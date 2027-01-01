// Intents on the web (Docs/support.json, "Intents"): the shortcut, voice shortcut, interaction
// and preference types an app's Siri code names. A page has no Siri: authorization is denied,
// donations are accepted and go nowhere, and the voice shortcuts the user adds through
// IntentsUI's sheets are kept by `INVoiceShortcutCenter` while the page is open, so the app's
// "Add to Siri" flow finishes and its button shows the phrase. Apple's framework re-exports
// Foundation, so a file importing only it names `NSUserActivity` and `UUID`.
// The whole module is a stub only in a browser and the desktop app, since neither has Siri to
// hear a phrase, learn from a donation or grant access: Siri authorization, interaction
// donations and voice shortcuts each warn once in the console (`_WebStub`) and answer as above.
// The intent, response, resolution result and custom types are the app's own values and work.
@_exported import WebFoundation   // also _WebStub

// MARK: - Intents and responses

/// A request for the app to do something: Xcode generates its subclasses from an intent
/// definition file. Like Apple's, it isn't `Sendable`: an app's subclasses (Xcode's generated
/// intents, its handlers) would otherwise have to restate the conformance under Swift 6.
open class INIntent: NSObject {
    /// The identifier the system gives the intent once it is donated or run.
    open internal(set) var identifier: String?
    /// The phrase the app suggests the user record for a voice shortcut.
    open var suggestedInvocationPhrase: String?
    /// The intent's description for the shortcut's subtitle.
    open var intentDescription: String?

    public override init() { super.init() }
}

/// The app's answer to an intent.
open class INIntentResponse: NSObject {
    /// The activity the app continues when the user opens it from the response.
    open var userActivity: NSUserActivity?

    public override init() { super.init() }
}

// MARK: - Shortcuts

/// Something the user can run from Siri or the Shortcuts app: an intent or a user activity.
public enum INShortcut: Hashable, @unchecked Sendable {
    case intent(INIntent)
    case userActivity(NSUserActivity)

    /// A shortcut for the intent (nil for an intent a shortcut can't run; none here).
    public init?(intent: INIntent) { self = .intent(intent) }
    public init(userActivity: NSUserActivity) { self = .userActivity(userActivity) }

    public var intent: INIntent? {
        if case .intent(let intent) = self { return intent }
        return nil
    }

    public var userActivity: NSUserActivity? {
        if case .userActivity(let activity) = self { return activity }
        return nil
    }

    /// The phrase the app suggests for the shortcut: the intent's or the activity's.
    public var _suggestedPhrase: String? {
        switch self {
        case .intent(let intent): intent.suggestedInvocationPhrase
        case .userActivity(let activity): activity.suggestedInvocationPhrase ?? activity.title
        }
    }

    private var _object: ObjectIdentifier {
        switch self {
        case .intent(let intent): ObjectIdentifier(intent)
        case .userActivity(let activity): ObjectIdentifier(activity)
        }
    }

    /// Two shortcuts are equal when they run the same intent or activity object.
    public static func == (lhs: INShortcut, rhs: INShortcut) -> Bool { lhs._object == rhs._object }
    public func hash(into hasher: inout Hasher) { hasher.combine(_object) }
}

#if canImport(Darwin)
import ObjectiveC
#endif

extension NSUserActivity {
    /// The phrase the app suggests the user record for a voice shortcut to the activity.
    public var suggestedInvocationPhrase: String? {
        get { _intentsValue(.phrase) as? String }
        set { _setIntentsValue(newValue, .phrase) }
    }

    /// Whether the activity may be offered as a shortcut (where shortcuts can't be run: kept).
    public var shortcutAvailability: INShortcutAvailabilityOptions {
        get { INShortcutAvailabilityOptions(rawValue: _intentsValue(.availability) as? UInt ?? 0) }
        set { _setIntentsValue(newValue.rawValue, .availability) }
    }
}

enum _IntentsSlot: String { case phrase = "Intents.suggestedInvocationPhrase", availability = "Intents.shortcutAvailability" }

#if canImport(Darwin)
// Apple's Foundation activity has no slot for other frameworks, so the phrase and availability
// ride on it as associated objects (this module stands in for Apple's Intents on a Mac host).
extension NSUserActivity {
    private static func _key(_ slot: _IntentsSlot) -> UnsafeRawPointer {
        switch slot {
        case .phrase: UnsafeRawPointer(bitPattern: 0x1A7E_0001)!
        case .availability: UnsafeRawPointer(bitPattern: 0x1A7E_0002)!
        }
    }

    func _intentsValue(_ slot: _IntentsSlot) -> Any? { objc_getAssociatedObject(self, Self._key(slot)) }
    func _setIntentsValue(_ value: Any?, _ slot: _IntentsSlot) {
        objc_setAssociatedObject(self, Self._key(slot), value, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
    }
}
#else
extension NSUserActivity {
    func _intentsValue(_ slot: _IntentsSlot) -> Any? { _attached[slot.rawValue] }
    func _setIntentsValue(_ value: Any?, _ slot: _IntentsSlot) { _attached[slot.rawValue] = value }
}
#endif

/// The kinds of moment a shortcut suits, for the Shortcuts app's suggestions.
public struct INShortcutAvailabilityOptions: OptionSet, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    public static let sleepMindfulness = INShortcutAvailabilityOptions(rawValue: 1 << 0)
    public static let sleepJournaling = INShortcutAvailabilityOptions(rawValue: 1 << 1)
    public static let sleepMusic = INShortcutAvailabilityOptions(rawValue: 1 << 2)
    public static let sleepPodcasts = INShortcutAvailabilityOptions(rawValue: 1 << 3)
    public static let sleepReading = INShortcutAvailabilityOptions(rawValue: 1 << 4)
    public static let wrapUpYourDay = INShortcutAvailabilityOptions(rawValue: 1 << 5)
    public static let sleepYogaAndStretching = INShortcutAvailabilityOptions(rawValue: 1 << 6)
}

// MARK: - Voice shortcuts

/// A shortcut the user recorded a phrase for.
open class INVoiceShortcut: NSObject, @unchecked Sendable {
    public let identifier: UUID
    public let invocationPhrase: String
    public let shortcut: INShortcut

    init(identifier: UUID = UUID(), invocationPhrase: String, shortcut: INShortcut) {
        self.identifier = identifier
        self.invocationPhrase = invocationPhrase
        self.shortcut = shortcut
        super.init()
    }
}

/// The voice shortcuts the user added for the app: on the web, the ones added through
/// IntentsUI's sheets since the page opened.
public final class INVoiceShortcutCenter: @unchecked Sendable {
    public static let shared = INVoiceShortcutCenter()

    /// The shortcuts the app last suggested to the Shortcuts app.
    public private(set) var _suggestions: [INShortcut] = []
    private var shortcuts: [INVoiceShortcut] = []

    private init() {}

    public func getAllVoiceShortcuts(completion completionHandler: @escaping ([INVoiceShortcut]?, (any Error)?) -> Void) {
        // Stub only (SwiftUI Web): a browser and the desktop app have no Siri, so no voice shortcut is registered with it.
        _WebStub.used("INVoiceShortcutCenter.getAllVoiceShortcuts(completion:)", "only the phrases added on this page since it opened, which Siri never hears")
        completionHandler(shortcuts, nil)
    }

    public func getVoiceShortcut(with identifier: UUID, completion completionHandler: @escaping (INVoiceShortcut?, (any Error)?) -> Void) {
        // Stub only (SwiftUI Web): a browser and the desktop app have no Siri, so no voice shortcut is registered with it.
        _WebStub.used("INVoiceShortcutCenter.getVoiceShortcut(with:completion:)", "only the phrases added on this page since it opened, which Siri never hears")
        completionHandler(shortcuts.first { $0.identifier == identifier }, nil)
    }

    public func allVoiceShortcuts() async throws -> [INVoiceShortcut] {
        // Stub only (SwiftUI Web): a browser and the desktop app have no Siri, so no voice shortcut is registered with it.
        _WebStub.used("INVoiceShortcutCenter.getAllVoiceShortcuts(completion:)", "only the phrases added on this page since it opened, which Siri never hears")
        return shortcuts
    }

    public func voiceShortcut(with identifier: UUID) async throws -> INVoiceShortcut? {
        // Stub only (SwiftUI Web): a browser and the desktop app have no Siri, so no voice shortcut is registered with it.
        _WebStub.used("INVoiceShortcutCenter.getVoiceShortcut(with:completion:)", "only the phrases added on this page since it opened, which Siri never hears")
        return shortcuts.first { $0.identifier == identifier }
    }

    /// Offers the shortcuts to the Shortcuts app (kept: a page has none to show them).
    public func setShortcutSuggestions(_ suggestions: [INShortcut]) {
        // Stub only (SwiftUI Web): a browser and the desktop app have no Shortcuts app to offer suggestions to.
        _WebStub.used("INVoiceShortcutCenter.setShortcutSuggestions(_:)", "the suggestions are kept and never offered")
        _suggestions = suggestions
    }

    /// The voice shortcut recorded for the shortcut, if any.
    public func _voiceShortcut(for shortcut: INShortcut) -> INVoiceShortcut? {
        shortcuts.first { $0.shortcut == shortcut }
    }

    /// Records a phrase for the shortcut, replacing one the shortcut had.
    @discardableResult
    public func _add(_ phrase: String, for shortcut: INShortcut) -> INVoiceShortcut {
        let identifier = _voiceShortcut(for: shortcut)?.identifier ?? UUID()
        let added = INVoiceShortcut(identifier: identifier, invocationPhrase: phrase, shortcut: shortcut)
        shortcuts.removeAll { $0.identifier == identifier }
        shortcuts.append(added)
        return added
    }

    public func _remove(_ identifier: UUID) { shortcuts.removeAll { $0.identifier == identifier } }
}

// MARK: - Interactions

/// An intent the app ran, with its response, given to the system so Siri can suggest it again.
open class INInteraction: NSObject, @unchecked Sendable {
    public let intent: INIntent
    public let intentResponse: INIntentResponse?
    open var identifier: String?
    open var groupIdentifier: String?
    open var date = Date()

    public init(intent: INIntent, response: INIntentResponse?) {
        self.intent = intent
        self.intentResponse = response
        super.init()
    }

    /// Gives the interaction to the system: accepted, with nothing to learn from it on a page.
    open func donate(completion: (((any Error)?) -> Void)? = nil) {
        if intent.identifier == nil { intent.identifier = identifier ?? UUID().uuidString }
        // Stub only (SwiftUI Web): a browser and the desktop app have no Siri, so nothing learns from a donation.
        _WebStub.used("INInteraction.donate(completion:)", "the donation is accepted and goes nowhere")
        completion?(nil)
    }

    open func donate() async throws {
        // Stub only (SwiftUI Web): a browser and the desktop app have no Siri, so nothing learns from a donation.
        _WebStub.used("INInteraction.donate(completion:)", "the donation is accepted and goes nowhere")
    }

    open class func delete(with identifiers: [String], completion: (((any Error)?) -> Void)? = nil) {
        // Stub only (SwiftUI Web): a browser and the desktop app have no Siri, so it keeps no donations to delete.
        _WebStub.used("INInteraction.delete(with:completion:)", "nothing was donated, so the delete succeeds with nothing to remove")
        completion?(nil)
    }
    open class func delete(with groupIdentifier: String, completion: (((any Error)?) -> Void)? = nil) {
        // Stub only (SwiftUI Web): a browser and the desktop app have no Siri, so it keeps no donations to delete.
        _WebStub.used("INInteraction.delete(with:completion:)", "nothing was donated, so the delete succeeds with nothing to remove")
        completion?(nil)
    }
    open class func deleteAll(completion: (((any Error)?) -> Void)? = nil) {
        // Stub only (SwiftUI Web): a browser and the desktop app have no Siri, so it keeps no donations to delete.
        _WebStub.used("INInteraction.deleteAll(completion:)", "nothing was donated, so the delete succeeds with nothing to remove")
        completion?(nil)
    }
}

// MARK: - Siri authorization

public enum INSiriAuthorizationStatus: Int, Sendable {
    case notDetermined = 0, restricted, denied, authorized
}

/// The user's Siri settings for the app: a page can't use Siri, so access is denied.
open class INPreferences: NSObject, @unchecked Sendable {
    open class func siriAuthorizationStatus() -> INSiriAuthorizationStatus {
        // Stub only (SwiftUI Web): a browser and the desktop app have no Siri, so none can grant access.
        _WebStub.used("INPreferences.siriAuthorizationStatus()", "access is denied (.denied)")
        return .denied
    }

    open class func requestSiriAuthorization(_ handler: @escaping (INSiriAuthorizationStatus) -> Void) {
        // Stub only (SwiftUI Web): a browser and the desktop app have no Siri, so none can grant access.
        _WebStub.used("INPreferences.requestSiriAuthorization(_:)", "the request is answered .denied")
        handler(.denied)
    }

    /// The language Siri speaks (the page's).
    open class func siriLanguageCode() -> String { Locale.current.identifier.replacingOccurrences(of: "_", with: "-") }
}

// MARK: - Custom types and their options

/// A string with how to say it, as a custom type's display and an intent's spoken values.
open class INSpeakableString: NSObject, @unchecked Sendable {
    open var vocabularyIdentifier: String?
    open var spokenPhrase: String
    open var pronunciationHint: String?

    public init(vocabularyIdentifier: String, spokenPhrase: String, pronunciationHint: String?) {
        self.vocabularyIdentifier = vocabularyIdentifier
        self.spokenPhrase = spokenPhrase
        self.pronunciationHint = pronunciationHint
        super.init()
    }

    public init(spokenPhrase: String) {
        self.spokenPhrase = spokenPhrase
        super.init()
    }
}

/// A value of a custom type an intent definition declares: Xcode generates its subclasses.
open class INObject: NSObject {
    open var identifier: String?
    open var displayString: String
    open var pronunciationHint: String?
    open var subtitleString: String?
    open var alternativeSpeakableMatches: [INSpeakableString]?

    public init(identifier: String?, display displayString: String, pronunciationHint: String?) {
        self.identifier = identifier
        self.displayString = displayString
        self.pronunciationHint = pronunciationHint
        super.init()
    }

    public convenience init(identifier: String?, display displayString: String) {
        self.init(identifier: identifier, display: displayString, pronunciationHint: nil)
    }

    public convenience init(identifier: String?, display displayString: String, subtitle subtitleString: String?) {
        self.init(identifier: identifier, display: displayString, pronunciationHint: nil)
        self.subtitleString = subtitleString
    }
}

/// A titled group of the options a parameter offers.
open class INObjectSection<ObjectType>: NSObject, @unchecked Sendable {
    public let title: String?
    public let items: [ObjectType]

    public init(title: String?, items: [ObjectType]) {
        self.title = title
        self.items = items
        super.init()
    }
}

/// The options an app gives for a parameter whose values it lists (a widget's configuration).
open class INObjectCollection<ObjectType>: NSObject, @unchecked Sendable {
    public let sections: [INObjectSection<ObjectType>]
    /// Whether the system may filter the options by what the user types.
    open var usesIndexedCollation = false

    public init(sections: [INObjectSection<ObjectType>]) {
        self.sections = sections
        super.init()
    }

    public convenience init(items: [ObjectType]) {
        self.init(sections: [INObjectSection(title: nil, items: items)])
    }

    /// Every section's options, in order.
    public var allItems: [ObjectType] { sections.flatMap(\.items) }
}

/// An Intents extension's principal class: it hands each intent the object that handles it.
open class INExtension: NSObject {
    public override init() { super.init() }

    /// The object that handles the intent (the extension itself unless overridden).
    open func handler(for intent: INIntent) -> Any? { self }
}

// MARK: - Resolution results

/// What a handler's `resolve…` method decides about a parameter's value before Siri or the
/// widget gallery confirms and handles the intent. The class methods make each kind of result;
/// the subclasses add the ones that carry values of their type.
open class INIntentResolutionResult: NSObject, @unchecked Sendable {
    /// The kind of result, and the reason code of an unsupported one.
    public enum _Kind: Equatable, Sendable {
        case success, disambiguation, confirmationRequired, needsValue, notRequired
        case unsupported(reason: Int)
    }

    public private(set) var _kind: _Kind = .notRequired
    /// The resolved value, or the value to confirm.
    public private(set) var _value: Any?
    /// The values to choose between.
    public private(set) var _values: [Any] = []

    public required override init() { super.init() }

    /// Sets what the result says; the generated subclasses' class methods use it.
    public func _resolve(_ kind: _Kind, value: Any? = nil, values: [Any] = []) -> Self {
        _kind = kind
        _value = value
        _values = values
        return self
    }

    /// The parameter has no value yet and the user should give one.
    open class func needsValue() -> Self { self.init()._resolve(.needsValue) }
    /// The parameter does not matter for this intent.
    open class func notRequired() -> Self { self.init()._resolve(.notRequired) }
    /// The value cannot be used.
    open class func unsupported() -> Self { self.init()._resolve(.unsupported(reason: 0)) }
    /// The value cannot be used, for a reason the definition numbers.
    open class func unsupported(withReason reason: Int) -> Self { self.init()._resolve(.unsupported(reason: reason)) }
}

/// A Boolean parameter's resolution.
open class INBooleanResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedValue: Bool) -> Self { self.init()._resolve(.success, value: resolvedValue) }
    open class func confirmationRequired(with valueToConfirm: NSNumber?) -> Self { self.init()._resolve(.confirmationRequired, value: valueToConfirm?.boolValue) }
}

/// A whole-number parameter's resolution.
open class INIntegerResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedValue: Int) -> Self { self.init()._resolve(.success, value: resolvedValue) }
    open class func confirmationRequired(with valueToConfirm: NSNumber?) -> Self { self.init()._resolve(.confirmationRequired, value: valueToConfirm?.intValue) }
}

/// A decimal parameter's resolution.
open class INDoubleResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedValue: Double) -> Self { self.init()._resolve(.success, value: resolvedValue) }
    open class func confirmationRequired(with valueToConfirm: NSNumber?) -> Self { self.init()._resolve(.confirmationRequired, value: valueToConfirm?.doubleValue) }
}

/// A string parameter's resolution.
open class INStringResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedString: String) -> Self { self.init()._resolve(.success, value: resolvedString) }
    open class func disambiguation(with stringsToDisambiguate: [String]) -> Self { self.init()._resolve(.disambiguation, values: stringsToDisambiguate) }
    open class func confirmationRequired(with stringToConfirm: String?) -> Self { self.init()._resolve(.confirmationRequired, value: stringToConfirm) }
}

/// A date components parameter's resolution.
open class INDateComponentsResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedDateComponents: DateComponents) -> Self { self.init()._resolve(.success, value: resolvedDateComponents) }
    open class func disambiguation(with dateComponentsToDisambiguate: [DateComponents]) -> Self { self.init()._resolve(.disambiguation, values: dateComponentsToDisambiguate) }
    open class func confirmationRequired(with dateComponentsToConfirm: DateComponents?) -> Self { self.init()._resolve(.confirmationRequired, value: dateComponentsToConfirm) }
}

/// A URL parameter's resolution.
open class INURLResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedURL: URL) -> Self { self.init()._resolve(.success, value: resolvedURL) }
    open class func disambiguation(with urlsToDisambiguate: [URL]) -> Self { self.init()._resolve(.disambiguation, values: urlsToDisambiguate) }
    open class func confirmationRequired(with urlToConfirm: URL?) -> Self { self.init()._resolve(.confirmationRequired, value: urlToConfirm) }
}

/// A speakable string parameter's resolution.
open class INSpeakableStringResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedString: INSpeakableString) -> Self { self.init()._resolve(.success, value: resolvedString) }
    open class func disambiguation(with stringsToDisambiguate: [INSpeakableString]) -> Self { self.init()._resolve(.disambiguation, values: stringsToDisambiguate) }
    open class func confirmationRequired(with stringToConfirm: INSpeakableString?) -> Self { self.init()._resolve(.confirmationRequired, value: stringToConfirm) }
}

/// A custom type's parameter's resolution: Xcode generates a subclass for each type, with
/// class methods that take that type.
open class INObjectResolutionResult: INIntentResolutionResult, @unchecked Sendable {
    open class func success(with resolvedObject: INObject) -> Self { self.init()._resolve(.success, value: resolvedObject) }
    open class func disambiguation(with objectsToDisambiguate: [INObject]) -> Self { self.init()._resolve(.disambiguation, values: objectsToDisambiguate) }
    open class func confirmationRequired(with objectToConfirm: INObject?) -> Self { self.init()._resolve(.confirmationRequired, value: objectToConfirm) }
}
