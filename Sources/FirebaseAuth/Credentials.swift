/// A provider's proof of who the user is, for signing in or linking.
public class AuthCredential: NSObject, @unchecked Sendable {
    /// The provider's ID, such as `apple.com` or `password`.
    public let provider: String

    init(provider: String) { self.provider = provider }

    /// The request body that signs in with this credential through the Identity Toolkit.
    func idpBody(idToken: String?) -> [String: Any] {
        var body: [String: Any] = ["postBody": "providerId=\(_FirebaseREST.escaped(provider))", "requestUri": "http://localhost",
                                   "returnSecureToken": true, "returnIdpCredential": true]
        if let idToken { body["idToken"] = idToken }
        return body
    }
}

/// An email address and password.
final class EmailPasswordAuthCredential: AuthCredential, @unchecked Sendable {
    let email: String
    let password: String

    init(email: String, password: String) {
        self.email = email
        self.password = password
        super.init(provider: "password")
    }
}

/// An OAuth or OpenID Connect provider's tokens.
public final class OAuthCredential: AuthCredential, @unchecked Sendable {
    public let idToken: String?
    public let accessToken: String?
    public let secret: String?
    let rawNonce: String?

    init(provider: String, idToken: String?, accessToken: String?, secret: String? = nil, rawNonce: String?) {
        self.idToken = idToken
        self.accessToken = accessToken
        self.secret = secret
        self.rawNonce = rawNonce
        super.init(provider: provider)
    }

    override func idpBody(idToken userToken: String?) -> [String: Any] {
        var parts = ["providerId=\(_FirebaseREST.escaped(provider))"]
        if let idToken { parts.append("id_token=\(_FirebaseREST.escaped(idToken))") }
        if let accessToken { parts.append("access_token=\(_FirebaseREST.escaped(accessToken))") }
        if let secret { parts.append("oauth_token_secret=\(_FirebaseREST.escaped(secret))") }
        if let rawNonce { parts.append("nonce=\(_FirebaseREST.escaped(rawNonce))") }
        var body = super.idpBody(idToken: userToken)
        body["postBody"] = parts.joined(separator: "&")
        return body
    }
}

/// The providers Firebase Auth names.
public enum AuthProviderID: String, Sendable {
    case apple = "apple.com"
    case email = "password"
    case facebook = "facebook.com"
    case gameCenter = "gc.apple.com"
    case gitHub = "github.com"
    case google = "google.com"
    case phone = "phone"
}

/// Credentials from an OAuth or OpenID Connect provider.
public final class OAuthProvider: NSObject, @unchecked Sendable {
    public let providerID: String

    public init(providerID: String) { self.providerID = providerID }
    public convenience init(providerID: AuthProviderID) { self.init(providerID: providerID.rawValue) }

    public static func credential(withProviderID providerID: String, idToken: String, rawNonce: String?) -> OAuthCredential {
        OAuthCredential(provider: providerID, idToken: idToken, accessToken: nil, rawNonce: rawNonce)
    }

    public static func credential(withProviderID providerID: String, idToken: String, rawNonce: String?, accessToken: String?) -> OAuthCredential {
        OAuthCredential(provider: providerID, idToken: idToken, accessToken: accessToken, rawNonce: rawNonce)
    }

    public static func credential(withProviderID providerID: String, idToken: String, accessToken: String?) -> OAuthCredential {
        OAuthCredential(provider: providerID, idToken: idToken, accessToken: accessToken, rawNonce: nil)
    }

    public static func credential(withProviderID providerID: String, accessToken: String) -> OAuthCredential {
        OAuthCredential(provider: providerID, idToken: nil, accessToken: accessToken, rawNonce: nil)
    }

    public static func credential(providerID: AuthProviderID, idToken: String, rawNonce: String? = nil, accessToken: String? = nil) -> OAuthCredential {
        OAuthCredential(provider: providerID.rawValue, idToken: idToken, accessToken: accessToken, rawNonce: rawNonce)
    }

    public static func credential(providerID: AuthProviderID, accessToken: String) -> OAuthCredential {
        OAuthCredential(provider: providerID.rawValue, idToken: nil, accessToken: accessToken, rawNonce: nil)
    }

    /// Sign in with Apple's ID token, with the name Apple gave on the first sign-in.
    public static func appleCredential(withIDToken idToken: String, rawNonce: String?, fullName: PersonNameComponents?) -> OAuthCredential {
        OAuthCredential(provider: AuthProviderID.apple.rawValue, idToken: idToken, accessToken: nil, rawNonce: rawNonce)
    }
}

/// Google Sign-In's tokens.
public final class GoogleAuthProvider: NSObject, @unchecked Sendable {
    public static let id = AuthProviderID.google.rawValue

    public static func credential(withIDToken idToken: String, accessToken: String) -> AuthCredential {
        OAuthCredential(provider: id, idToken: idToken, accessToken: accessToken, rawNonce: nil)
    }
}

/// An email address and password as a credential.
public final class EmailAuthProvider: NSObject, @unchecked Sendable {
    public static let id = AuthProviderID.email.rawValue

    public static func credential(withEmail email: String, password: String) -> AuthCredential {
        EmailPasswordAuthCredential(email: email, password: password)
    }
}

/// The error domain and codes Firebase Auth reports.
public struct AuthErrorCode: Error, CustomNSError, Hashable, Sendable {
    public enum Code: Int, Sendable {
        case invalidCustomToken = 17000
        case customTokenMismatch = 17002
        case invalidCredential = 17004
        case userDisabled = 17005
        case operationNotAllowed = 17006
        case emailAlreadyInUse = 17007
        case invalidEmail = 17008
        case wrongPassword = 17009
        case tooManyRequests = 17010
        case userNotFound = 17011
        case accountExistsWithDifferentCredential = 17012
        case requiresRecentLogin = 17014
        case providerAlreadyLinked = 17015
        case noSuchProvider = 17016
        case invalidUserToken = 17017
        case networkError = 17020
        case userTokenExpired = 17021
        case invalidAPIKey = 17023
        case userMismatch = 17024
        case credentialAlreadyInUse = 17025
        case weakPassword = 17026
        case appNotAuthorized = 17028
        case expiredActionCode = 17029
        case invalidActionCode = 17030
        case missingEmail = 17034
        case keychainError = 17995
        case internalError = 17999
    }

    public static let errorDomain = "FIRAuthErrorDomain"
    public let code: Code
    /// The service's own message, when the error came from it.
    public let message: String?

    public init(_ code: Code) {
        self.code = code
        self.message = nil
    }

    init(_ code: Code, underlying: Error) {
        self.code = code
        self.message = String(describing: underlying)
    }

    /// The code for an Identity Toolkit error message, such as `EMAIL_EXISTS`.
    init(message: String) {
        let key = message.split(separator: " ").first.map(String.init) ?? message
        let codes: [String: Code] = [
            "EMAIL_EXISTS": .emailAlreadyInUse, "EMAIL_NOT_FOUND": .userNotFound, "USER_NOT_FOUND": .userNotFound,
            "INVALID_PASSWORD": .wrongPassword, "INVALID_LOGIN_CREDENTIALS": .invalidCredential,
            "INVALID_IDP_RESPONSE": .invalidCredential, "USER_DISABLED": .userDisabled, "WEAK_PASSWORD": .weakPassword,
            "INVALID_EMAIL": .invalidEmail, "MISSING_EMAIL": .missingEmail, "TOO_MANY_ATTEMPTS_TRY_LATER": .tooManyRequests,
            "OPERATION_NOT_ALLOWED": .operationNotAllowed, "TOKEN_EXPIRED": .userTokenExpired,
            "INVALID_ID_TOKEN": .invalidUserToken, "INVALID_REFRESH_TOKEN": .invalidUserToken,
            "CREDENTIAL_TOO_OLD_LOGIN_AGAIN": .requiresRecentLogin, "FEDERATED_USER_ID_ALREADY_LINKED": .credentialAlreadyInUse,
            "INVALID_CUSTOM_TOKEN": .invalidCustomToken, "CREDENTIAL_MISMATCH": .customTokenMismatch,
            "EXPIRED_OOB_CODE": .expiredActionCode, "INVALID_OOB_CODE": .invalidActionCode,
        ]
        self.code = codes[key] ?? (message.contains("API key not valid") ? .invalidAPIKey : .internalError)
        self.message = message
    }

    public var errorCode: Int { code.rawValue }
    public var errorUserInfo: [String: Any] {
        [NSLocalizedDescriptionKey: message ?? "An Auth error occurred (\(code.rawValue))."]
    }
    public var localizedDescription: String { message ?? "An Auth error occurred (\(code.rawValue))." }

    public static func == (lhs: AuthErrorCode, rhs: AuthErrorCode) -> Bool { lhs.code == rhs.code }
    public func hash(into hasher: inout Hasher) { hasher.combine(code) }

    public static var emailAlreadyInUse: Code { .emailAlreadyInUse }
    public static var invalidEmail: Code { .invalidEmail }
    public static var wrongPassword: Code { .wrongPassword }
    public static var userNotFound: Code { .userNotFound }
    public static var weakPassword: Code { .weakPassword }
    public static var networkError: Code { .networkError }
    public static var invalidCredential: Code { .invalidCredential }
    public static var requiresRecentLogin: Code { .requiresRecentLogin }
}
