#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// When a user was created and last signed in.
public final class UserMetadata: NSObject, @unchecked Sendable {
    public let creationDate: Date?
    public let lastSignInDate: Date?

    init(creationDate: Date?, lastSignInDate: Date?) {
        self.creationDate = creationDate
        self.lastSignInDate = lastSignInDate
    }
}

/// A signed-in Firebase user.
/// What a sign-in provider knows of a user (Firebase's `FIRUserInfo`): the user itself, and
/// each provider linked to it in `providerData`.
public protocol UserInfo: NSObjectProtocol {
    var providerID: String { get }
    var uid: String { get }
    var displayName: String? { get }
    var photoURL: URL? { get }
    var email: String? { get }
    var phoneNumber: String? { get }
}

/// One linked provider, from the account lookup's `providerUserInfo`.
final class _ProviderUserInfo: NSObject, UserInfo, @unchecked Sendable {
    let providerID: String
    let uid: String
    let displayName: String?
    let photoURL: URL?
    let email: String?
    let phoneNumber: String?

    init(_ entry: [String: Any]) {
        providerID = entry["providerId"] as? String ?? ""
        uid = entry["rawId"] as? String ?? entry["federatedId"] as? String ?? ""
        displayName = entry["displayName"] as? String
        photoURL = (entry["photoUrl"] as? String).flatMap { URL(string: $0) }
        email = entry["email"] as? String
        phoneNumber = entry["phoneNumber"] as? String
    }
}

public final class User: NSObject, UserInfo, @unchecked Sendable {
    private weak var auth: Auth?
    private let lock = NSLock()
    /// The user's ID in the project.
    public let uid: String
    private var values: [String: Any] = [:]
    private var idToken: String?
    private var expiry = Date.distantPast
    private var refresh: String?

    init(auth: Auth, uid: String) {
        self.auth = auth
        self.uid = uid
    }

    private func value<T>(_ key: String) -> T? { lock.withLock { values[key] as? T } }

    public var email: String? { value("email") }
    public var displayName: String? { value("displayName") }
    public var phoneNumber: String? { value("phoneNumber") }
    public var photoURL: URL? { (value("photoUrl") as String?).flatMap { URL(string: $0) } }
    public var isEmailVerified: Bool { value("emailVerified") ?? false }
    public internal(set) var isAnonymous: Bool {
        get { value("isAnonymous") ?? false }
        set { lock.withLock { values["isAnonymous"] = newValue } }
    }
    public var providerID: String { "Firebase" }
    /// The sign-in providers linked to the account ("password", "google.com" ...), as the
    /// account lookup and the sign-in replies list them.
    public var providerData: [UserInfo] {
        ((value("providerUserInfo") as [[String: Any]]?) ?? []).map(_ProviderUserInfo.init)
    }
    public var refreshToken: String? { lock.withLock { refresh } }
    public var tenantID: String? { value("tenantId") }
    public var metadata: UserMetadata {
        func date(_ key: String) -> Date? {
            (value(key) as String?).flatMap(Double.init).map { Date(timeIntervalSince1970: $0 / 1000) }
        }
        return UserMetadata(creationDate: date("createdAt"), lastSignInDate: date("lastLoginAt"))
    }

    /// The user's ID token, refreshed when it is within five minutes of expiring.
    public func getIDToken() async throws -> String { try await idTokenForcingRefresh(false) }

    public func idTokenForcingRefresh(_ forceRefresh: Bool) async throws -> String {
        let (token, fresh, refreshToken) = lock.withLock { (idToken, expiry.timeIntervalSinceNow > 300, refresh) }
        if let token, fresh, !forceRefresh { return token }
        guard let auth, let refreshToken else { throw AuthErrorCode(.userTokenExpired) }
        let reply: [String: Any]
        do {
            reply = try await _FirebaseREST.json("POST", auth.tokenEndpoint(),
                                                 form: "grant_type=refresh_token&refresh_token=\(_FirebaseREST.escaped(refreshToken))")
        } catch let failure as _FirebaseREST.Failure {
            throw AuthErrorCode(message: failure.message)
        }
        guard let newToken = reply["id_token"] as? String else { throw AuthErrorCode(.internalError) }
        lock.withLock {
            idToken = newToken
            refresh = reply["refresh_token"] as? String ?? refresh
            expiry = Date().addingTimeInterval(Double(reply["expires_in"] as? String ?? "") ?? 3600)
        }
        auth.userChanged(self)
        return newToken
    }

    public func getIDToken(completion: (@Sendable (String?, Error?) -> Void)? = nil) {
        getIDTokenForcingRefresh(false, completion: completion)
    }

    public func getIDTokenForcingRefresh(_ forceRefresh: Bool, completion: (@Sendable (String?, Error?) -> Void)? = nil) {
        Task {
            do {
                let token = try await idTokenForcingRefresh(forceRefresh)
                DispatchQueue.main.async { completion?(token, nil) }
            } catch {
                DispatchQueue.main.async { completion?(nil, error) }
            }
        }
    }

    /// Reads the user's profile again from the service.
    public func reload() async throws {
        guard let auth else { return }
        let reply = try await auth.call("accounts:lookup", ["idToken": try await getIDToken()])
        if let profile = (reply["users"] as? [[String: Any]])?.first { apply(profile) }
        auth.userChanged(self)
    }

    /// Deletes the user's account and signs them out.
    public func delete() async throws {
        guard let auth else { return }
        _ = try await auth.call("accounts:delete", ["idToken": try await getIDToken()])
        if auth.currentUser === self { auth.setUser(nil) }
    }

    /// Changes the user's password.
    public func updatePassword(to password: String) async throws {
        try await update(["password": password])
    }

    /// Changes the user's email address.
    public func updateEmail(to email: String) async throws {
        try await update(["email": email])
    }

    /// Asks Firebase to email the user a link that verifies their address.
    public func sendEmailVerification() async throws {
        guard let auth else { return }
        _ = try await auth.call("accounts:sendOobCode", ["requestType": "VERIFY_EMAIL", "idToken": try await getIDToken()])
    }

    /// Adds a provider's credential to the user's account.
    public func link(with credential: AuthCredential) async throws -> AuthDataResult {
        guard let auth else { throw AuthErrorCode(.internalError) }
        let reply: [String: Any]
        if let email = credential as? EmailPasswordAuthCredential {
            reply = try await auth.call("accounts:update", ["idToken": try await getIDToken(), "email": email.email,
                                                            "password": email.password, "returnSecureToken": true])
        } else {
            reply = try await auth.call("accounts:signInWithIdp", credential.idpBody(idToken: try await getIDToken()))
        }
        apply(reply)
        isAnonymous = false
        auth.userChanged(self)
        return AuthDataResult(user: self, additionalUserInfo: AdditionalUserInfo(providerID: credential.provider, username: nil, isNewUser: false),
                              credential: credential)
    }

    /// Signs the user in again with `credential`, as a sensitive change asks.
    public func reauthenticate(with credential: AuthCredential) async throws -> AuthDataResult {
        guard let auth else { throw AuthErrorCode(.internalError) }
        return try await auth.signIn(with: credential)
    }

    /// A request that changes the user's display name or photo.
    public func createProfileChangeRequest() -> UserProfileChangeRequest { UserProfileChangeRequest(user: self) }

    func update(_ changes: [String: Any]) async throws {
        guard let auth else { return }
        var body = changes
        body["idToken"] = try await getIDToken()
        body["returnSecureToken"] = true
        apply(try await auth.call("accounts:update", body))
        auth.userChanged(self)
    }

    public func delete(completion: (@Sendable (Error?) -> Void)? = nil) {
        Task {
            do {
                try await self.delete()
                DispatchQueue.main.async { completion?(nil) }
            } catch {
                DispatchQueue.main.async { completion?(error) }
            }
        }
    }

    public func reload(completion: (@Sendable (Error?) -> Void)? = nil) {
        Task {
            do {
                try await self.reload()
                DispatchQueue.main.async { completion?(nil) }
            } catch {
                DispatchQueue.main.async { completion?(error) }
            }
        }
    }

    // MARK: State

    /// Takes on what a reply from the service says about the user.
    func apply(_ reply: [String: Any]) {
        lock.withLock {
            for key in ["email", "displayName", "photoUrl", "emailVerified", "phoneNumber", "createdAt", "lastLoginAt", "tenantId", "providerUserInfo"] {
                if let value = reply[key] { values[key] = value }
            }
            if let token = reply["idToken"] as? String {
                idToken = token
                expiry = Date().addingTimeInterval(Double(reply["expiresIn"] as? String ?? "") ?? 3600)
            }
            if let token = reply["refreshToken"] as? String { refresh = token }
        }
    }

    /// What the page keeps of the session.
    var stored: [String: Any] {
        lock.withLock {
            var kept = values
            kept["uid"] = uid
            kept["refreshToken"] = refresh
            return kept
        }
    }

    func restore(_ stored: [String: Any]) {
        lock.withLock {
            values = stored.filter { $0.key != "uid" && $0.key != "refreshToken" }
            refresh = stored["refreshToken"] as? String
        }
    }
}

/// Changes to a user's display name or photo, sent together.
public final class UserProfileChangeRequest: NSObject, @unchecked Sendable {
    private let user: User
    public var displayName: String?
    public var photoURL: URL?

    init(user: User) { self.user = user }

    /// Sends the changes.
    public func commitChanges() async throws {
        var changes: [String: Any] = [:]
        if let displayName { changes["displayName"] = displayName }
        if let photoURL { changes["photoUrl"] = photoURL.absoluteString }
        try await user.update(changes)
    }

    public func commitChanges(completion: (@Sendable (Error?) -> Void)? = nil) {
        Task {
            do {
                try await self.commitChanges()
                DispatchQueue.main.async { completion?(nil) }
            } catch {
                DispatchQueue.main.async { completion?(error) }
            }
        }
    }
}
