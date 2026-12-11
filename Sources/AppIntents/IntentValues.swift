// More values an intent can take: a person (a messaging intent's recipient), an amount of
// money, a payment method and a widget family. They are plain values on the web, set by the
// app's own code, since nothing here resolves one from Siri. Also the rest of the confirmation
// verbs, and the view modifiers that run an intent from an accessibility action.
import WebFoundation   // Foundation, with LocalizedStringResource on wasm and Linux
#if !os(WASI)
import Foundation      // Decimal and PersonNameComponents off wasm
#endif
import SwiftUI

// MARK: - People

/// A person an intent sends to, calls or mentions.
public struct IntentPerson: Hashable, Codable, Sendable {
    /// How the app knows the person: a contact's identifier or one of its own.
    public enum Identifier: Hashable, Codable, Sendable {
        case contact(String)
        case applicationDefined(String)
        /// A person the app has no identifier for.
        case unknown
    }

    /// The person's name: as shown, or in parts.
    public enum Name: Hashable, Codable, Sendable {
        case displayName(String)
        case components(PersonNameComponents)
        /// A person whose name the app doesn't know.
        case unknown
    }

    /// A way to reach the person: an email address, a phone number or an app's own handle.
    public struct Handle: Hashable, Codable, Sendable {
        public enum Value: Hashable, Codable, Sendable {
            case emailAddress(String)
            case phoneNumber(String)
            case applicationDefined(String)
        }

        /// What kind of address or number a handle is.
        public struct Label: Hashable, Codable, Sendable {
            public let rawValue: String
            public init(_ rawValue: String) { self.rawValue = rawValue }

            public static let home = Label("home")
            public static let work = Label("work")
            public static let iPhone = Label("iPhone")
            public static let mobile = Label("mobile")
            public static let main = Label("main")
            public static let homeFax = Label("homeFax")
            public static let workFax = Label("workFax")
            public static let pager = Label("pager")
            public static let school = Label("school")
            public static let other = Label("other")

            /// A label of the app's own ("cottage").
            public static func custom(_ name: String) -> Label { Label(name) }
        }

        public var value: Value
        public var label: Label?

        public init(value: Value, label: Label? = nil) {
            self.value = value
            self.label = label
        }

        public init(_ value: Value, label: Label? = nil) { self.init(value: value, label: label) }
        public init(emailAddress: String, label: Label? = nil) { self.init(value: .emailAddress(emailAddress), label: label) }
        public init(phoneNumber: String, label: Label? = nil) { self.init(value: .phoneNumber(phoneNumber), label: label) }
        public init(applicationDefined: String, label: Label? = nil) { self.init(value: .applicationDefined(applicationDefined), label: label) }
    }

    /// Which handles a person parameter asks for.
    public enum ParameterMode: String, Hashable, Sendable {
        case contact
        case email
        case phone
        case emailOrPhone
    }

    public var identifier: Identifier
    public var name: Name
    public var handle: Handle?
    public var aliases: [Handle]
    /// Whether the person is the one using the app.
    public var isMe: Bool
    /// The person's picture, when the app has one.
    public var image: DisplayRepresentation.Image?

    public init(identifier: Identifier, name: Name, handle: Handle? = nil, aliases: [Handle] = [], isMe: Bool = false) {
        self.identifier = identifier
        self.name = name
        self.handle = handle
        self.aliases = aliases
        self.isMe = isMe
    }

    /// A person with a picture.
    public init(identifier: Identifier, name: Name, handle: Handle? = nil, aliases: [Handle] = [], isMe: Bool = false, image: DisplayRepresentation.Image?) {
        self.init(identifier: identifier, name: name, handle: handle, aliases: aliases, isMe: isMe)
        self.image = image
    }

    /// A person known only by a way to reach them.
    public init(handle: Handle) {
        self.init(identifier: .unknown, name: .unknown, handle: handle)
    }
}

extension IntentPerson: DisplayRepresentable, _IntentValue {
    public static var typeDisplayRepresentation: TypeDisplayRepresentation { "Person" }

    public var displayRepresentation: DisplayRepresentation {
        let title: String
        switch name {
        case .displayName(let name): title = name
        case .components(let components):
            let parts = [components.namePrefix, components.givenName, components.middleName, components.familyName, components.nameSuffix]
            title = parts.compactMap { $0 }.joined(separator: " ")
        case .unknown:
            // A person with no name shows the way to reach them, as Contacts does.
            switch handle?.value {
            case .emailAddress(let text), .phoneNumber(let text), .applicationDefined(let text): title = text
            case nil: title = "Unknown"
            }
        }
        var representation = DisplayRepresentation(title: LocalizedStringResource(stringLiteral: title))
        representation.image = image
        return representation
    }
}

// MARK: - Money

/// An amount of money in a currency.
public struct IntentCurrencyAmount: Hashable, Codable, Sendable {
    public var amount: Decimal
    /// The ISO 4217 code of the currency ("USD").
    public var currencyCode: String

    public init(amount: Decimal, currencyCode: String) {
        self.amount = amount
        self.currencyCode = currencyCode
    }
}

extension IntentCurrencyAmount: DisplayRepresentable, _IntentValue {
    public static var typeDisplayRepresentation: TypeDisplayRepresentation { "Currency Amount" }
    public var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: LocalizedStringResource(stringLiteral: "\(amount) \(currencyCode)"))
    }
}

/// A way to pay: a card or account and how to tell it apart from others.
public struct IntentPaymentMethod: Hashable, Sendable {
    /// What kind of card or account it is.
    public enum PaymentType: Hashable, Sendable {
        case unknown
        case checking
        case savings
        case brokerage
        case debit
        case credit
        case prepaid
        case store
        case applePay
    }

    public var name: String
    public var paymentType: PaymentType
    /// A short hint that tells the method apart, such as the card's last digits.
    public var identificationHint: String?
    public var icon: DisplayRepresentation.Image?

    public init(name: String, paymentType: PaymentType, identificationHint: String? = nil, icon: DisplayRepresentation.Image? = nil) {
        self.name = name
        self.paymentType = paymentType
        self.identificationHint = identificationHint
        self.icon = icon
    }

    public init(type: PaymentType, name: String, identificationHint: String? = nil, icon: DisplayRepresentation.Image? = nil) {
        self.init(name: name, paymentType: type, identificationHint: identificationHint, icon: icon)
    }

    public static func == (lhs: IntentPaymentMethod, rhs: IntentPaymentMethod) -> Bool {
        lhs.name == rhs.name && lhs.paymentType == rhs.paymentType && lhs.identificationHint == rhs.identificationHint
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(name)
        hasher.combine(paymentType)
        hasher.combine(identificationHint)
    }
}

extension IntentPaymentMethod: DisplayRepresentable, _IntentValue {
    public static var typeDisplayRepresentation: TypeDisplayRepresentation { "Payment Method" }
    public var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: LocalizedStringResource(stringLiteral: name)) }
}

// MARK: - Widget families

/// The size of the widget a widget configuration intent is for.
public enum IntentWidgetFamily: Hashable, Sendable, CaseIterable {
    case systemSmall
    case systemMedium
    case systemLarge
    case systemExtraLarge
    case accessoryCircular
    case accessoryRectangular
    case accessoryInline
    case accessoryCorner
}

extension IntentWidgetFamily: _IntentValue {}

// MARK: - Confirmation verbs

extension ConfirmationActionName {
    public static var addData: ConfirmationActionName { ConfirmationActionName(name: "Add") }
    public static var book: ConfirmationActionName { ConfirmationActionName(name: "Book") }
    public static var checkIn: ConfirmationActionName { ConfirmationActionName(name: "Check In") }
    public static var create: ConfirmationActionName { ConfirmationActionName(name: "Create") }
    public static var download: ConfirmationActionName { ConfirmationActionName(name: "Download") }
    public static var log: ConfirmationActionName { ConfirmationActionName(name: "Log") }
    public static var pay: ConfirmationActionName { ConfirmationActionName(name: "Pay") }
    public static var play: ConfirmationActionName { ConfirmationActionName(name: "Play") }
    public static var playSound: ConfirmationActionName { ConfirmationActionName(name: "Play Sound") }
    public static var share: ConfirmationActionName { ConfirmationActionName(name: "Share") }
    public static var startNavigation: ConfirmationActionName { ConfirmationActionName(name: "Start Navigation") }
    public static var turnOff: ConfirmationActionName { ConfirmationActionName(name: "Turn Off") }
    public static var turnOn: ConfirmationActionName { ConfirmationActionName(name: "Turn On") }
    public static var call: ConfirmationActionName { ConfirmationActionName(name: "Call") }
    public static var `do`: ConfirmationActionName { ConfirmationActionName(name: "Do") }
    public static var filter: ConfirmationActionName { ConfirmationActionName(name: "Filter") }
    public static var find: ConfirmationActionName { ConfirmationActionName(name: "Find") }
    public static var get: ConfirmationActionName { ConfirmationActionName(name: "Get") }
    public static var open: ConfirmationActionName { ConfirmationActionName(name: "Open") }
    public static var request: ConfirmationActionName { ConfirmationActionName(name: "Request") }
    public static var search: ConfirmationActionName { ConfirmationActionName(name: "Search") }
    public static var toggle: ConfirmationActionName { ConfirmationActionName(name: "Toggle") }
    public static var view: ConfirmationActionName { ConfirmationActionName(name: "View") }
}

// MARK: - Views

/// Runs an intent for an accessibility action, dropping its result as a button does.
private func runIntent<Intent: AppIntent>(_ intent: Intent) {
    Task { _ = try? await intent.perform() }
}

extension View {
    /// An accessibility action that runs an intent.
    nonisolated public func accessibilityAction<Intent: AppIntent>(_ actionKind: AccessibilityActionKind = .default, intent: Intent) -> some View {
        accessibilityAction(actionKind) { runIntent(intent) }
    }

    /// A named accessibility action that runs an intent.
    nonisolated public func accessibilityAction<Intent: AppIntent>(named name: Text, intent: Intent) -> some View {
        accessibilityAction(named: name) { runIntent(intent) }
    }

    /// An accessibility action labeled by a view that runs an intent.
    nonisolated public func accessibilityAction<Intent: AppIntent, Label: View>(intent: Intent, @ViewBuilder label: () -> Label) -> some View {
        accessibilityAction(action: { runIntent(intent) }, label: label)
    }

    /// Runs `action` when the system runs an intent of this type for the view's scene. The
    /// system runs no intent on the web; the app's own `Button(intent:)` calls `perform()`.
    nonisolated public func onAppIntentExecution<Intent: AppIntent>(_ intent: Intent.Type, perform action: @escaping (Intent) -> Void) -> some View {
        self
    }
}
