// Firebase Auth on the web (decision 0029): the Apple SDK's API over the Identity Toolkit REST
// service, as Firebase's own web SDK calls it. Sign-in with email and password, anonymous
// sign-in, and a provider's ID token (Sign in with Apple, Google) work against the app's project;
// the session is kept in the page's storage and its ID token refreshed when it nears expiry.
@_exported import FirebaseCore
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// A handle for a listener added to `Auth`.
public protocol AuthStateDidChangeListenerHandle: NSObjectProtocol {}
/// A handle for an ID token listener added to `Auth`.
public protocol IDTokenDidChangeListenerHandle: NSObjectProtocol {}

final class ListenerHandle: NSObject, AuthStateDidChangeListenerHandle, IDTokenDidChangeListenerHandle, @unchecked Sendable {}

/// The result of a sign-in: the user, and what the provider said about them.
public final class AuthDataResult: NSObject, @unchecked Sendable {
    public let user: User
    public let additionalUserInfo: AdditionalUserInfo?
    public let credential: AuthCredential?

    init(user: User, additionalUserInfo: AdditionalUserInfo?, credential: AuthCredential?) {
        self.user = user
        self.additionalUserInfo = additionalUserInfo
        self.credential = credential
    }
}

/// What the provider said about a user at sign-in.
public final class AdditionalUserInfo: NSObject, @unchecked Sendable {
    public let providerID: String
    public let profile: [String: NSObject]?
    public let username: String?
    public let isNewUser: Bool

    init(providerID: String, username: String?, isNewUser: Bool) {
        self.providerID = providerID
        self.profile = nil
        self.username = username
        self.isNewUser = isNewUser
    }
}

/// The entry point to Firebase Auth for an app.
public final class Auth: NSObject, @unchecked Sendable {
    /// The app this instance signs in to.
    public let app: FirebaseApp?
    private let lock = NSLock()
    private var user: User?
    private var stateListeners: [(ListenerHandle, @Sendable (Auth, User?) -> Void)] = []
    private var tokenListeners: [(ListenerHandle, @Sendable (Auth, User?) -> Void)] = []
    private var emulator: String?
    private var language: String?

    /// The default app's instance.
    public static func auth() -> Auth {
        guard let app = FirebaseApp.app() else {
            fatalError("The default FirebaseApp instance must be configured before the default Auth instance can be initialized. Call FirebaseApp.configure() first.")
        }
        return auth(app: app)
    }

    /// The instance for `app`.
    public static func auth(app: FirebaseApp) -> Auth {
        app._service("auth") { Auth(app: app) }
    }

    private init(app: FirebaseApp) {
        self.app = app
        super.init()
        user = restoredUser()
        app._idTokenProvider = { [weak self] in
            guard let user = self?.currentUser else { return nil }
            return try? await user.getIDToken()
        }
    }

    /// The signed-in user, if there is one.
    public var currentUser: User? { lock.withLock { user } }

    /// The language Auth's messages to users are sent in.
    public var languageCode: String? {
        get { lock.withLock { language } }
        set { lock.withLock { language = newValue } }
    }

    /// Sends Auth's messages in the page's language.
    public func useAppLanguage() { languageCode = Locale.preferredLanguages.first }

    /// The keychain access group the session is kept in. On Apple platforms it shares the
    /// signed-in user between apps and extensions of one team; a page has one storage for all of
    /// the site's code, so the group is kept and the session stays where it was.
    public var userAccessGroup: String? { lock.withLock { _userAccessGroup } }
    private var _userAccessGroup: String?
    /// Whether the session syncs to the user's other devices through iCloud Keychain. A page's
    /// storage doesn't sync, so it is kept and the session stays on this browser.
    public var shareAuthStateAcrossDevices: Bool {
        get { lock.withLock { _shareAuthStateAcrossDevices } }
        set { lock.withLock { _shareAuthStateAcrossDevices = newValue } }
    }
    private var _shareAuthStateAcrossDevices = false
    public func useUserAccessGroup(_ accessGroup: String?) throws {
        lock.withLock { _userAccessGroup = accessGroup }
    }

    /// Sends requests to the Auth emulator at `host` and `port`.
    public func useEmulator(withHost host: String, port: Int) {
        lock.withLock { emulator = "http://\(host):\(port)" }
    }

    // MARK: Signing in

    /// Signs in as a new anonymous user.
    public func signInAnonymously() async throws -> AuthDataResult {
        if let user = currentUser, user.isAnonymous {
            return AuthDataResult(user: user, additionalUserInfo: AdditionalUserInfo(providerID: "", username: nil, isNewUser: false), credential: nil)
        }
        let reply = try await call("accounts:signUp", ["returnSecureToken": true])
        return try signedIn(reply, provider: "", isNew: true, credential: nil)
    }

    /// Signs in with an email address and password.
    public func signIn(withEmail email: String, password: String) async throws -> AuthDataResult {
        let reply = try await call("accounts:signInWithPassword", ["email": email, "password": password, "returnSecureToken": true])
        return try signedIn(reply, provider: "password", isNew: false, credential: nil)
    }

    /// Creates an account with an email address and password, and signs in to it.
    public func createUser(withEmail email: String, password: String) async throws -> AuthDataResult {
        let reply = try await call("accounts:signUp", ["email": email, "password": password, "returnSecureToken": true])
        return try signedIn(reply, provider: "password", isNew: true, credential: nil)
    }

    /// Signs in with a credential from a provider.
    public func signIn(with credential: AuthCredential) async throws -> AuthDataResult {
        if let email = credential as? EmailPasswordAuthCredential {
            return try await signIn(withEmail: email.email, password: email.password)
        }
        let reply = try await call("accounts:signInWithIdp", credential.idpBody(idToken: nil))
        return try signedIn(reply, provider: credential.provider, isNew: reply["isNewUser"] as? Bool ?? false, credential: credential)
    }

    /// Signs in with a token the app's server minted.
    public func signIn(withCustomToken token: String) async throws -> AuthDataResult {
        let reply = try await call("accounts:signInWithCustomToken", ["token": token, "returnSecureToken": true])
        return try signedIn(reply, provider: "custom", isNew: reply["isNewUser"] as? Bool ?? false, credential: nil)
    }

    /// Signs the current user out.
    public func signOut() throws {
        setUser(nil)
    }

    /// Asks Firebase to email `email` a link to reset its password.
    public func sendPasswordReset(withEmail email: String) async throws {
        var body: [String: Any] = ["requestType": "PASSWORD_RESET", "email": email]
        if let languageCode { body["languageCode"] = languageCode }
        _ = try await call("accounts:sendOobCode", body)
    }

    // MARK: Completion handlers

    public func signInAnonymously(completion: (@Sendable (AuthDataResult?, Error?) -> Void)? = nil) {
        deliver(completion) { try await self.signInAnonymously() }
    }

    public func signIn(withEmail email: String, password: String, completion: (@Sendable (AuthDataResult?, Error?) -> Void)? = nil) {
        deliver(completion) { try await self.signIn(withEmail: email, password: password) }
    }

    public func createUser(withEmail email: String, password: String, completion: (@Sendable (AuthDataResult?, Error?) -> Void)? = nil) {
        deliver(completion) { try await self.createUser(withEmail: email, password: password) }
    }

    public func signIn(with credential: AuthCredential, completion: (@Sendable (AuthDataResult?, Error?) -> Void)? = nil) {
        deliver(completion) { try await self.signIn(with: credential) }
    }

    public func signIn(withCustomToken token: String, completion: (@Sendable (AuthDataResult?, Error?) -> Void)? = nil) {
        deliver(completion) { try await self.signIn(withCustomToken: token) }
    }

    public func sendPasswordReset(withEmail email: String, completion: (@Sendable (Error?) -> Void)? = nil) {
        Task {
            do {
                try await self.sendPasswordReset(withEmail: email)
                DispatchQueue.main.async { completion?(nil) }
            } catch {
                DispatchQueue.main.async { completion?(error) }
            }
        }
    }

    private func deliver(_ completion: (@Sendable (AuthDataResult?, Error?) -> Void)?, _ work: @escaping @Sendable () async throws -> AuthDataResult) {
        Task {
            do {
                let result = try await work()
                DispatchQueue.main.async { completion?(result, nil) }
            } catch {
                DispatchQueue.main.async { completion?(nil, error) }
            }
        }
    }

    // MARK: Listeners

    /// Calls `listener` now and whenever the signed-in user changes.
    @discardableResult
    public func addStateDidChangeListener(_ listener: @escaping @Sendable (Auth, User?) -> Void) -> AuthStateDidChangeListenerHandle {
        let handle = ListenerHandle()
        let current = lock.withLock { () -> User? in
            stateListeners.append((handle, listener))
            return user
        }
        DispatchQueue.main.async { listener(self, current) }
        return handle
    }

    public func removeStateDidChangeListener(_ listenerHandle: AuthStateDidChangeListenerHandle) {
        lock.withLock { stateListeners.removeAll { $0.0 === listenerHandle } }
    }

    /// Calls `listener` now and whenever the user or their ID token changes.
    @discardableResult
    public func addIDTokenDidChangeListener(_ listener: @escaping @Sendable (Auth, User?) -> Void) -> IDTokenDidChangeListenerHandle {
        let handle = ListenerHandle()
        let current = lock.withLock { () -> User? in
            tokenListeners.append((handle, listener))
            return user
        }
        DispatchQueue.main.async { listener(self, current) }
        return handle
    }

    public func removeIDTokenDidChangeListener(_ listenerHandle: IDTokenDidChangeListenerHandle) {
        lock.withLock { tokenListeners.removeAll { $0.0 === listenerHandle } }
    }

    // MARK: The service

    func endpoint(_ method: String) -> URL {
        let host = lock.withLock { emulator }.map { "\($0)/identitytoolkit.googleapis.com" } ?? "https://identitytoolkit.googleapis.com"
        return URL(string: "\(host)/v1/\(method)?key=\(_FirebaseREST.escaped(app?.options.apiKey ?? ""))")!
    }

    func tokenEndpoint() -> URL {
        let host = lock.withLock { emulator }.map { "\($0)/securetoken.googleapis.com" } ?? "https://securetoken.googleapis.com"
        return URL(string: "\(host)/v1/token?key=\(_FirebaseREST.escaped(app?.options.apiKey ?? ""))")!
    }

    func call(_ method: String, _ body: [String: Any]) async throws -> [String: Any] {
        do {
            return try await _FirebaseREST.json("POST", endpoint(method), body: body)
        } catch let failure as _FirebaseREST.Failure {
            throw AuthErrorCode(message: failure.message)
        } catch let error as AuthErrorCode {
            throw error
        } catch {
            throw AuthErrorCode(.networkError, underlying: error)
        }
    }

    private func signedIn(_ reply: [String: Any], provider: String, isNew: Bool, credential: AuthCredential?) throws -> AuthDataResult {
        guard let uid = reply["localId"] as? String else { throw AuthErrorCode(.internalError) }
        let user = User(auth: self, uid: uid)
        user.apply(reply)
        user.isAnonymous = provider.isEmpty
        setUser(user)
        let info = AdditionalUserInfo(providerID: provider, username: reply["screenName"] as? String, isNewUser: isNew)
        return AuthDataResult(user: user, additionalUserInfo: info, credential: credential)
    }

    func setUser(_ newUser: User?) {
        let (state, token) = lock.withLock { () -> ([@Sendable (Auth, User?) -> Void], [@Sendable (Auth, User?) -> Void]) in
            user = newUser
            return (stateListeners.map(\.1), tokenListeners.map(\.1))
        }
        persist(newUser)
        DispatchQueue.main.async {
            for listener in state { listener(self, newUser) }
            for listener in token { listener(self, newUser) }
        }
    }

    func userChanged(_ changed: User) {
        persist(changed)
        let token = lock.withLock { tokenListeners.map(\.1) }
        DispatchQueue.main.async { for listener in token { listener(self, changed) } }
    }

    // MARK: Keeping the session

    private var storageKey: String { "firebase:authUser:\(app?.options.apiKey ?? ""):\(app?.name ?? "")" }

    private func persist(_ user: User?) {
        guard let user else {
            UserDefaults.standard.removeObject(forKey: storageKey)
            return
        }
        UserDefaults.standard.set(user.stored, forKey: storageKey)
    }

    private func restoredUser() -> User? {
        guard let stored = UserDefaults.standard.dictionary(forKey: storageKey),
              let uid = stored["uid"] as? String else { return nil }
        let user = User(auth: self, uid: uid)
        user.restore(stored)
        return user
    }
}
