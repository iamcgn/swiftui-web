// The providers a page has no extension or system sheet for: enterprise single sign-on (an
// identity provider's extension on the device), passkey account creation (the system sheet that
// makes an account and its passkey at once), and the settings a credential manager opens. Their
// requests build as on iOS; a controller given only these ends with `.notHandled`, and the
// settings helper's openers throw `.notHandled`, as a device without the extension or the
// settings app would. Single sign-on is a stub only in a browser and the desktop app, where no
// identity provider's extension runs: asking whether one can answer warns once in the console
// (`_WebStub`).
import WebFoundation   // and _WebStub
#if canImport(FoundationNetworking) && !os(WASI)
import FoundationNetworking   // Linux keeps HTTPURLResponse here
#endif

// MARK: - Single sign-on

/// What a single sign-on extension is asked to do.
public struct ASAuthorizationProviderAuthorizationOperation: RawRepresentable, Hashable, Sendable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(_ rawValue: String) { self.rawValue = rawValue }
    /// The extension's configuration was removed.
    public static let configurationRemoved = Self(rawValue: "configuration_removed")
    /// The app asked the extension directly.
    public static let directRequest = Self(rawValue: "direct_request")
}

/// An identity provider's single sign-on extension, by the provider's address.
open class ASAuthorizationSingleSignOnProvider: NSObject, ASAuthorizationProvider, @unchecked Sendable {
    /// The identity provider's address.
    public let url: URL

    public init(identityProvider url: URL) {
        self.url = url
        super.init()
    }

    /// Whether an extension on the device handles the provider (a page has none).
    open var canPerformAuthorization: Bool {
        // Stub only (SwiftUI Web): an identity provider's single sign-on extension runs on the device, never in a page or the desktop app.
        _WebStub.used("ASAuthorizationSingleSignOnProvider.canPerformAuthorization", "it is false")
        return false
    }

    open func createRequest() -> ASAuthorizationSingleSignOnRequest { ASAuthorizationSingleSignOnRequest(provider: self) }
}

/// A request to an identity provider's single sign-on extension.
open class ASAuthorizationSingleSignOnRequest: ASAuthorizationOpenIDRequest, @unchecked Sendable {
    /// Query items the extension receives with the request.
    open var authorizationOptions: [URLQueryItem] = []
    /// Whether the extension may show its interface.
    open var isUserInterfaceEnabled = true
}

/// What an identity provider's extension returns.
open class ASAuthorizationSingleSignOnCredential: NSObject, ASAuthorizationCredential, @unchecked Sendable {
    public let state: String?
    public let accessToken: Data?
    public let identityToken: Data?
    public let authorizedScopes: [ASAuthorization.Scope]
    public let authenticatedResponse: HTTPURLResponse?

    package init(state: String?, accessToken: Data?, identityToken: Data?, authorizedScopes: [ASAuthorization.Scope], authenticatedResponse: HTTPURLResponse?) {
        self.state = state
        self.accessToken = accessToken
        self.identityToken = identityToken
        self.authorizedScopes = authorizedScopes
        self.authenticatedResponse = authenticatedResponse
        super.init()
    }
}

// MARK: - Account creation

/// An email address a new account gives.
public struct ASEmailIdentifier: Hashable, Sendable, Codable {
    public let value: String
    public init(_ value: String) { self.value = value }
}

/// A phone number a new account gives.
public struct ASPhoneNumberIdentifier: Hashable, Sendable, Codable {
    public let value: String
    public init(_ value: String) { self.value = value }
}

/// How a new account can be reached.
public enum ASContactIdentifier: Hashable, Sendable {
    case email(ASEmailIdentifier)
    case phoneNumber(ASPhoneNumberIdentifier)
}

/// A kind of contact identifier an account creation request accepts.
public enum ASContactIdentifierRequest: Hashable, Sendable, Codable {
    case email
    case phoneNumber
}

/// Makes requests that create an account and its passkey in one sheet.
open class ASAuthorizationAccountCreationProvider: NSObject, ASAuthorizationProvider, @unchecked Sendable {
    public override init() { super.init() }

    open func createPlatformPublicKeyCredentialRegistrationRequest(acceptedContactIdentifiers: [ASContactIdentifierRequest], shouldRequestName: Bool,
                                                                   relyingPartyIdentifier: String, challenge: Data,
                                                                   userID: Data) -> ASAuthorizationAccountCreationPlatformPublicKeyCredentialRequest {
        ASAuthorizationAccountCreationPlatformPublicKeyCredentialRequest(provider: self, acceptedContactIdentifiers: acceptedContactIdentifiers, shouldRequestName: shouldRequestName,
                                                                         relyingPartyIdentifier: relyingPartyIdentifier, challenge: challenge, userID: userID)
    }
}

/// A request to create an account and its passkey: the contact identifiers it accepts, whether
/// it asks for a name, and the passkey's relying party, challenge and user ID.
open class ASAuthorizationAccountCreationPlatformPublicKeyCredentialRequest: ASAuthorizationRequest, Codable, @unchecked Sendable {
    public let acceptedContactIdentifiers: [ASContactIdentifierRequest]
    public let shouldRequestName: Bool
    public let relyingPartyIdentifier: String
    public let challenge: Data
    public let userID: Data

    init(provider: ASAuthorizationAccountCreationProvider, acceptedContactIdentifiers: [ASContactIdentifierRequest], shouldRequestName: Bool,
         relyingPartyIdentifier: String, challenge: Data, userID: Data) {
        self.acceptedContactIdentifiers = acceptedContactIdentifiers
        self.shouldRequestName = shouldRequestName
        self.relyingPartyIdentifier = relyingPartyIdentifier
        self.challenge = challenge
        self.userID = userID
        super.init(provider: provider)
    }

    private enum CodingKeys: String, CodingKey {
        case acceptedContactIdentifiers, shouldRequestName, relyingPartyIdentifier, challenge, userID
    }

    public required init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        acceptedContactIdentifiers = try container.decode([ASContactIdentifierRequest].self, forKey: .acceptedContactIdentifiers)
        shouldRequestName = try container.decode(Bool.self, forKey: .shouldRequestName)
        relyingPartyIdentifier = try container.decode(String.self, forKey: .relyingPartyIdentifier)
        challenge = try container.decode(Data.self, forKey: .challenge)
        userID = try container.decode(Data.self, forKey: .userID)
        super.init(provider: ASAuthorizationAccountCreationProvider())
    }

    open func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(acceptedContactIdentifiers, forKey: .acceptedContactIdentifiers)
        try container.encode(shouldRequestName, forKey: .shouldRequestName)
        try container.encode(relyingPartyIdentifier, forKey: .relyingPartyIdentifier)
        try container.encode(challenge, forKey: .challenge)
        try container.encode(userID, forKey: .userID)
    }

    /// Archives the request's fields.
    open func encode(with coder: NSCoder) {
        coder.encode(shouldRequestName, forKey: CodingKeys.shouldRequestName.rawValue)
        coder.encode(relyingPartyIdentifier, forKey: CodingKeys.relyingPartyIdentifier.rawValue)
        coder.encode(challenge, forKey: CodingKeys.challenge.rawValue)
        coder.encode(userID, forKey: CodingKeys.userID.rawValue)
    }
}

/// The account a creation request made: its contact identifier, the name given, and its passkey.
open class ASAuthorizationAccountCreationPlatformPublicKeyCredential: NSObject, ASAuthorizationCredential, @unchecked Sendable {
    public let contactIdentifier: ASContactIdentifier
    public let name: PersonNameComponents?
    public let credentialRegistration: ASAuthorizationPlatformPublicKeyCredentialRegistration

    package init(contactIdentifier: ASContactIdentifier, name: PersonNameComponents?, credentialRegistration: ASAuthorizationPlatformPublicKeyCredentialRegistration) {
        self.contactIdentifier = contactIdentifier
        self.name = name
        self.credentialRegistration = credentialRegistration
        super.init()
    }

    public static var supportsSecureCoding: Bool { true }

    /// Archives the account's contact identifier (the passkey's registration is not archived).
    open func encode(with coder: NSCoder) {
        switch contactIdentifier {
        case let .email(email): coder.encode(email.value, forKey: "email")
        case let .phoneNumber(phone): coder.encode(phone.value, forKey: "phoneNumber")
        }
    }

    /// An archived account comes back without its passkey's registration, so not at all.
    public required init?(coder: NSCoder) { return nil }

    open func copy(with zone: NSZone? = nil) -> Any { self }
}

// MARK: - Credential managers

/// A kind of credential a credential manager is asked for.
public enum ASCredentialRequestType: Int, Hashable, Sendable {
    case password = 0
    case passkeyAssertion = 1
    case passkeyRegistration = 2
    case oneTimeCode = 3
}

/// Opens the settings for credential managers and verification codes (a page has no settings app).
public enum ASSettingsHelper {
    /// Opens the app's credential manager settings; throws `.notHandled` on the web.
    public static func openCredentialProviderAppSettings() async throws { throw ASAuthorizationError(.notHandled) }
    public static func openCredentialProviderAppSettings(completionHandler: @escaping @Sendable ((any Error)?) -> Void) {
        completionHandler(ASAuthorizationError(.notHandled))
    }

    /// Opens the app's verification code settings; throws `.notHandled` on the web.
    public static func openVerificationCodeAppSettings() async throws { throw ASAuthorizationError(.notHandled) }
    public static func openVerificationCodeAppSettings(completionHandler: @escaping @Sendable ((any Error)?) -> Void) {
        completionHandler(ASAuthorizationError(.notHandled))
    }

    /// Asks the person to turn on the app's credential provider extension: false on the web.
    public static func requestToTurnOnCredentialProviderExtension() async -> Bool { false }
    public static func requestToTurnOnCredentialProviderExtension(completionHandler: @escaping @Sendable (Bool) -> Void) {
        completionHandler(false)
    }
}
