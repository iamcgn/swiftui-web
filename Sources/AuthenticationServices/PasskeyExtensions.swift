// Passkey extensions and the browser forms of the passkey requests: the pseudo-random function
// (WebAuthn's `prf`) and large blobs (`largeBlob`) go to the browser with the request and come
// back on the credential, a registration can be conditional (made quietly after a password
// sign-in), a security-key assertion can name a legacy U2F app ID, and a web browser's client
// data makes requests for another origin.
import WebFoundation
import CryptoKit

// MARK: - Pseudo-random function

/// The pseudo-random function inputs a passkey assertion evaluates.
public struct ASAuthorizationPublicKeyCredentialPRFAssertionInput: Sendable {
    /// One or two salts to evaluate the function on.
    public struct InputValues: Hashable, Sendable {
        public let saltInput1: Data
        public let saltInput2: Data?
        public init(saltInput1: Data, saltInput2: Data? = nil) {
            self.saltInput1 = saltInput1
            self.saltInput2 = saltInput2
        }
        public static func saltInput1(_ saltInput1: Data, saltInput2: Data? = nil) -> InputValues {
            InputValues(saltInput1: saltInput1, saltInput2: saltInput2)
        }

        var _json: [String: Any] {
            var values: [String: Any] = ["first": _base64URL(saltInput1)]
            if let saltInput2 { values["second"] = _base64URL(saltInput2) }
            return values
        }
    }

    /// The salts for any passkey.
    public let inputValues: InputValues?
    /// The salts for particular passkeys, by credential ID.
    public let perCredentialInputValues: [Data: InputValues]?

    public static func inputValues(_ inputValues: InputValues, perCredentialInputValues: [Data: InputValues]? = nil) -> Self {
        Self(inputValues: inputValues, perCredentialInputValues: perCredentialInputValues)
    }
    public static func perCredentialInputValues(_ perCredentialInputValues: [Data: InputValues]) -> Self {
        Self(inputValues: nil, perCredentialInputValues: perCredentialInputValues)
    }

    var _json: [String: Any] {
        var prf: [String: Any] = [:]
        if let inputValues { prf["eval"] = inputValues._json }
        if let perCredentialInputValues {
            prf["evalByCredential"] = Dictionary(uniqueKeysWithValues: perCredentialInputValues.map { (_base64URL($0.key), $0.value._json) })
        }
        return prf
    }
}

/// The pseudo-random function's outputs for an assertion's salts.
public struct ASAuthorizationPublicKeyCredentialPRFAssertionOutput: Sendable {
    public let first: SymmetricKey
    public let second: SymmetricKey?
    public init(first: SymmetricKey, second: SymmetricKey?) {
        self.first = first
        self.second = second
    }

    /// The outputs in the browser's `prf` extension result, if it evaluated the function.
    init?(_json json: Any?) {
        guard let results = (json as? [String: Any])?["results"] as? [String: Any],
              let first = _data(base64URL: results["first"] as? String) else { return nil }
        self.init(first: SymmetricKey(data: first), second: _data(base64URL: results["second"] as? String).map { SymmetricKey(data: $0) })
    }
}

/// What a passkey registration asks of the pseudo-random function: whether the passkey supports
/// it, or its outputs for salts right away.
public struct ASAuthorizationPublicKeyCredentialPRFRegistrationInput: Sendable {
    public typealias InputValues = ASAuthorizationPublicKeyCredentialPRFAssertionInput.InputValues

    /// Whether only support is checked.
    public let shouldCheckForSupport: Bool
    /// The salts to evaluate the function on.
    public let inputValues: InputValues?

    public static var checkForSupport: Self { Self(shouldCheckForSupport: true, inputValues: nil) }
    public static func inputValues(_ inputValues: InputValues) -> Self { Self(shouldCheckForSupport: false, inputValues: inputValues) }

    var _json: [String: Any] {
        inputValues.map { ["eval": $0._json] } ?? [:]
    }
}

/// Whether a new passkey supports the pseudo-random function, and its outputs for the salts.
public struct ASAuthorizationPublicKeyCredentialPRFRegistrationOutput: Sendable {
    public let isSupported: Bool
    public let first: SymmetricKey?
    public let second: SymmetricKey?

    public init(first: SymmetricKey, second: SymmetricKey?) {
        isSupported = true
        self.first = first
        self.second = second
    }
    init(isSupported: Bool) {
        self.isSupported = isSupported
        first = nil
        second = nil
    }

    public static var supported: Self { Self(isSupported: true) }
    public static var unsupported: Self { Self(isSupported: false) }

    /// The browser's `prf` extension result: its outputs, or whether it is enabled.
    init(_json json: Any?) {
        if let outputs = ASAuthorizationPublicKeyCredentialPRFAssertionOutput(_json: json) {
            self.init(first: outputs.first, second: outputs.second)
        } else {
            self.init(isSupported: (json as? [String: Any])?["enabled"] as? Bool ?? false)
        }
    }
}

// MARK: - Large blobs

/// Whether a new passkey must be able to keep a large blob.
public struct ASAuthorizationPublicKeyCredentialLargeBlobRegistrationInput: Sendable {
    public enum SupportRequirement: Hashable, Sendable {
        /// Registration fails without large blob support.
        case required
        /// Large blob support is wanted, not needed.
        case preferred
    }

    public let supportRequirement: SupportRequirement

    public static var supportRequired: Self { Self(supportRequirement: .required) }
    public static var supportPreferred: Self { Self(supportRequirement: .preferred) }

    var _json: [String: Any] { ["support": supportRequirement == .required ? "required" : "preferred"] }
}

/// Whether a new passkey can keep a large blob.
public struct ASAuthorizationPublicKeyCredentialLargeBlobRegistrationOutput: Sendable {
    public let isSupported: Bool
    public static var supported: Self { Self(isSupported: true) }
    public static var unsupported: Self { Self(isSupported: false) }
}

/// Reading a passkey's large blob, or writing one.
public struct ASAuthorizationPublicKeyCredentialLargeBlobAssertionInput: Sendable {
    public enum Operation: Sendable {
        case read
        case write(Data)
    }

    public let operation: Operation

    public static var read: Self { Self(operation: .read) }
    public static func write(_ data: Data) -> Self { Self(operation: .write(data)) }

    var _json: [String: Any] {
        switch operation {
        case .read: ["read": true]
        case let .write(data): ["write": _base64URL(data)]
        }
    }
}

/// The large blob a passkey assertion read, or whether its write took.
public struct ASAuthorizationPublicKeyCredentialLargeBlobAssertionOutput: Sendable {
    public enum OperationResult: Sendable {
        case read(data: Data?)
        case write(success: Bool)
    }

    public let result: OperationResult

    public static func read(data: Data?) -> Self { Self(result: .read(data: data)) }
    public static func write(success: Bool) -> Self { Self(result: .write(success: success)) }
}

// MARK: - Request styles, curves and client data

extension ASAuthorizationPlatformPublicKeyCredentialRegistrationRequest {
    /// How a passkey registration appears.
    public struct RequestStyle: RawRepresentable, Hashable, Sendable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }
        /// The passkey sheet.
        public static let standard = RequestStyle(rawValue: 0)
        /// Quietly, when the person just signed in with a saved password.
        public static let conditional = RequestStyle(rawValue: 1)
    }
}

/// An elliptic curve as COSE numbers it.
public struct ASCOSEEllipticCurveIdentifier: RawRepresentable, Hashable, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public init(_ rawValue: Int) { self.rawValue = rawValue }
    /// NIST P-256.
    public static let P256 = ASCOSEEllipticCurveIdentifier(rawValue: 1)
}

/// Whether a web request came from a frame of another origin (Objective-C's form).
public struct ASPublicKeyCredentialClientDataCrossOriginValue: RawRepresentable, Hashable, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let notSet = Self(rawValue: 0)
    public static let crossOrigin = Self(rawValue: 1)
    public static let sameOriginWithAncestors = Self(rawValue: 2)
}

/// The client data a web browser signs a request for: its challenge and the page's origin.
open class ASPublicKeyCredentialClientData: NSObject, @unchecked Sendable {
    /// Whether the page's frame shares its ancestors' origin.
    public enum CrossOriginValue: Hashable, Sendable {
        case crossOrigin
        case sameOriginWithAncestors
    }

    open var challenge: Data
    open var origin: String
    open var topOrigin: String?
    open var crossOrigin: CrossOriginValue?

    public init(challenge: Data, origin: String, topOrigin: String? = nil, crossOrigin: CrossOriginValue? = nil) {
        self.challenge = challenge
        self.origin = origin
        self.topOrigin = topOrigin
        self.crossOrigin = crossOrigin
        super.init()
    }
}

extension ASAuthorizationPlatformPublicKeyCredentialProvider {
    /// A passkey registration that appears as `requestStyle` says.
    public func createCredentialRegistrationRequest(challenge: Data, name: String, userID: Data,
                                                    requestStyle: ASAuthorizationPlatformPublicKeyCredentialRegistrationRequest.RequestStyle) -> ASAuthorizationPlatformPublicKeyCredentialRegistrationRequest {
        let request = createCredentialRegistrationRequest(challenge: challenge, name: name, userID: userID)
        request.requestStyle = requestStyle
        return request
    }

    /// A browser's passkey registration, signing its client data's challenge.
    public func createCredentialRegistrationRequest(clientData: ASPublicKeyCredentialClientData, name: String, userID: Data) -> ASAuthorizationPlatformPublicKeyCredentialRegistrationRequest {
        createCredentialRegistrationRequest(challenge: clientData.challenge, name: name, userID: userID)
    }

    public func createCredentialRegistrationRequest(clientData: ASPublicKeyCredentialClientData, name: String, userID: Data,
                                                    requestStyle: ASAuthorizationPlatformPublicKeyCredentialRegistrationRequest.RequestStyle) -> ASAuthorizationPlatformPublicKeyCredentialRegistrationRequest {
        createCredentialRegistrationRequest(challenge: clientData.challenge, name: name, userID: userID, requestStyle: requestStyle)
    }

    /// A browser's passkey sign-in, signing its client data's challenge.
    public func createCredentialAssertionRequest(clientData: ASPublicKeyCredentialClientData) -> ASAuthorizationPlatformPublicKeyCredentialAssertionRequest {
        createCredentialAssertionRequest(challenge: clientData.challenge)
    }
}

extension ASAuthorizationSecurityKeyPublicKeyCredentialProvider {
    /// A browser's security-key registration, signing its client data's challenge.
    public func createCredentialRegistrationRequest(clientData: ASPublicKeyCredentialClientData, displayName: String, name: String, userID: Data) -> ASAuthorizationSecurityKeyPublicKeyCredentialRegistrationRequest {
        let request = createCredentialRegistrationRequest(challenge: clientData.challenge, displayName: displayName, name: name, userID: userID)
        request._clientData = clientData
        return request
    }

    /// A browser's security-key sign-in, signing its client data's challenge.
    public func createCredentialAssertionRequest(clientData: ASPublicKeyCredentialClientData) -> ASAuthorizationSecurityKeyPublicKeyCredentialAssertionRequest {
        let request = createCredentialAssertionRequest(challenge: clientData.challenge)
        request._clientData = clientData
        return request
    }
}

// MARK: - Raw-value initializers

extension ASAuthorization.Scope {
    public init(_ rawValue: String) { self.init(rawValue: rawValue) }
}

extension ASAuthorization.OpenIDOperation {
    public init(_ rawValue: String) { self.init(rawValue: rawValue) }
}

extension ASAuthorizationPublicKeyCredentialUserVerificationPreference {
    public init(_ rawValue: String) { self.init(rawValue: rawValue) }
}

extension ASAuthorizationPublicKeyCredentialAttestationKind {
    public init(_ rawValue: String) { self.init(rawValue: rawValue) }
}

extension ASAuthorizationPublicKeyCredentialResidentKeyPreference {
    public init(_ rawValue: String) { self.init(rawValue: rawValue) }
}

extension ASAuthorizationSecurityKeyPublicKeyCredentialDescriptor.Transport {
    public init(_ rawValue: String) { self.init(rawValue: rawValue) }
}
