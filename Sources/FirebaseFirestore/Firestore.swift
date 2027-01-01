// Cloud Firestore on the web (decision 0029): the Apple SDK's API over Firestore's REST service,
// as the app's project serves it, with the signed-in user's ID token when Firebase Auth has one.
// Reads and queries go to the service; writes are sent as one commit, with server timestamps and
// other field transforms. Listeners hear the first snapshot and every change written through this
// page. A page keeps no offline cache, so snapshots never come from one.
@_exported import FirebaseCore
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// A value of any type, carried between tasks (Firestore's data is `[String: Any]`).
struct _Carried: @unchecked Sendable {
    let value: Any
}

/// Firestore's settings.
public final class FirestoreSettings: NSObject, NSCopying, @unchecked Sendable {
    public var host = "firestore.googleapis.com"
    public var isSSLEnabled = true
    public var dispatchQueue = DispatchQueue.main
    public var isPersistenceEnabled = false
    public var cacheSizeBytes: Int64 = 100 * 1024 * 1024
    public var cacheSettings: any LocalCacheSettings = MemoryCacheSettings()

    public override init() {}

    public func copy(with zone: NSZone? = nil) -> Any {
        let copy = FirestoreSettings()
        copy.host = host
        copy.isSSLEnabled = isSSLEnabled
        copy.dispatchQueue = dispatchQueue
        copy.isPersistenceEnabled = isPersistenceEnabled
        copy.cacheSizeBytes = cacheSizeBytes
        copy.cacheSettings = cacheSettings
        return copy
    }
}

/// Where Firestore caches documents. A page keeps them in memory only.
public protocol LocalCacheSettings: Sendable {}
public struct MemoryCacheSettings: LocalCacheSettings {
    public init() {}
}
public struct PersistentCacheSettings: LocalCacheSettings {
    public init() {}
    public init(sizeBytes: NSNumber) {}
}

/// A Firestore database.
public final class Firestore: NSObject, @unchecked Sendable {
    /// The app the database belongs to.
    public let app: FirebaseApp
    /// The database's ID in the project.
    public let databaseID: String
    private let lock = NSLock()
    private var currentSettings = FirestoreSettings()
    private var listeners: [ObjectIdentifier: _Listener] = [:]

    /// The default app's database.
    /// Turns Firestore's debug logging on or off (to the console on the web).
    public static func enableLogging(_ logging: Bool) { _logging.withLock { $0 = logging } }
    static let _logging = _FirestoreLogging()

    public static func firestore() -> Firestore {
        guard let app = FirebaseApp.app() else {
            fatalError("Failed to get FirebaseApp instance. Please call FirebaseApp.configure() before using Firestore")
        }
        return firestore(app: app)
    }

    /// `app`'s default database.
    public static func firestore(app: FirebaseApp) -> Firestore { firestore(app: app, database: "(default)") }

    /// The default app's database named `database`.
    public static func firestore(database: String) -> Firestore {
        guard let app = FirebaseApp.app() else {
            fatalError("Failed to get FirebaseApp instance. Please call FirebaseApp.configure() before using Firestore")
        }
        return firestore(app: app, database: database)
    }

    /// `app`'s database named `database`.
    public static func firestore(app: FirebaseApp, database: String) -> Firestore {
        app._service("firestore:\(database)") { Firestore(app: app, databaseID: database) }
    }

    private init(app: FirebaseApp, databaseID: String) {
        self.app = app
        self.databaseID = databaseID
    }

    /// The database's settings.
    public var settings: FirestoreSettings {
        get { lock.withLock { currentSettings.copy(with: nil) as? FirestoreSettings ?? currentSettings } }
        set { lock.withLock { currentSettings = newValue.copy(with: nil) as? FirestoreSettings ?? newValue } }
    }

    /// Sends requests to the Firestore emulator at `host` and `port`.
    public func useEmulator(withHost host: String, port: Int) {
        lock.withLock {
            currentSettings.host = "\(host):\(port)"
            currentSettings.isSSLEnabled = false
        }
    }

    /// The collection at `collectionPath`.
    public func collection(_ collectionPath: String) -> CollectionReference {
        CollectionReference(firestore: self, path: _Path(collectionPath))
    }

    /// The document at `documentPath`.
    public func document(_ documentPath: String) -> DocumentReference {
        DocumentReference(firestore: self, path: _Path(documentPath))
    }

    /// Every collection named `collectionID`, wherever it is.
    public func collectionGroup(_ collectionID: String) -> Query {
        Query(firestore: self, parent: _Path(""), collectionID: collectionID, allDescendants: true)
    }

    /// A batch of writes, committed together.
    public func batch() -> WriteBatch { WriteBatch(firestore: self) }

    /// A page has no network to turn off: these only keep the calls working.
    public func disableNetwork() async throws {}
    public func enableNetwork() async throws {}
    public func clearPersistence() async throws {}
    public func terminate() async throws {}
    public func waitForPendingWrites() async throws {}

    public func disableNetwork(completion: (@Sendable (Error?) -> Void)? = nil) { DispatchQueue.main.async { completion?(nil) } }
    public func enableNetwork(completion: (@Sendable (Error?) -> Void)? = nil) { DispatchQueue.main.async { completion?(nil) } }
    public func clearPersistence(completion: (@Sendable (Error?) -> Void)? = nil) { DispatchQueue.main.async { completion?(nil) } }
    public func terminate(completion: (@Sendable (Error?) -> Void)? = nil) { DispatchQueue.main.async { completion?(nil) } }

    // MARK: The service

    /// `projects/<project>/databases/<database>/documents`
    var root: String { "projects/\(app.options.projectID ?? "")/databases/\(databaseID)/documents" }

    func name(of path: _Path) -> String { path.isEmpty ? root : "\(root)/\(path.string)" }

    func url(_ resource: String, query: String = "") -> URL {
        let (host, ssl) = lock.withLock { (currentSettings.host, currentSettings.isSSLEnabled) }
        let key = app.options.apiKey.map { "key=\(_FirebaseREST.escaped($0))" } ?? ""
        let items = [query, key].filter { !$0.isEmpty }.joined(separator: "&")
        return URL(string: "\(ssl ? "https" : "http")://\(host)/v1/\(resource)\(items.isEmpty ? "" : "?" + items)")!
    }

    func send(_ method: String, _ url: URL, body: [String: Any]? = nil) async throws -> [String: Any] {
        let token = await app._idTokenProvider?()
        if Self._logging.isOn { print("[Firestore] \(method) \(url.path)") }  // the path alone: the query holds the API key
        do {
            return try await _FirebaseREST.json(method, url, body: body, bearer: token)
        } catch let failure as _FirebaseREST.Failure {
            throw FirestoreErrorCode(status: failure.status, message: failure.message)
        } catch let error as FirestoreErrorCode {
            throw error
        } catch {
            throw FirestoreErrorCode(.unavailable, message: String(describing: error))
        }
    }

    /// Sends `writes` as one commit, then tells the listeners whose documents they touched.
    func commit(_ writes: [[String: Any]], transaction: String? = nil) async throws {
        var body: [String: Any] = ["writes": writes]
        if let transaction { body["transaction"] = transaction }
        _ = try await send("POST", url("\(root):commit"), body: body)
        let touched = writes.compactMap { ($0["update"] as? [String: Any])?["name"] as? String ?? $0["delete"] as? String }
        refreshListeners(touching: touched)
    }

    // MARK: Listeners

    func add(_ listener: _Listener) {
        lock.withLock { listeners[ObjectIdentifier(listener)] = listener }
        listener.refresh()
    }

    func remove(_ listener: _Listener) {
        _ = lock.withLock { listeners.removeValue(forKey: ObjectIdentifier(listener)) }
    }

    private func refreshListeners(touching names: [String]) {
        let paths = names.map { _Path(String($0.dropFirst(root.count + 1))) }
        let current = lock.withLock { Array(listeners.values) }
        for listener in current where paths.contains(where: listener.watches) {
            listener.refresh()
        }
    }

    var callbackQueue: DispatchQueue { lock.withLock { currentSettings.dispatchQueue } }
}

/// A slash-separated path of collection and document IDs.
struct _Path: Hashable, Sendable {
    let segments: [String]

    init(_ string: String) { segments = string.split(separator: "/").map(String.init) }
    init(segments: [String]) { self.segments = segments }

    var string: String { segments.joined(separator: "/") }
    var isEmpty: Bool { segments.isEmpty }
    var last: String { segments.last ?? "" }
    var parent: _Path { _Path(segments: Array(segments.dropLast())) }
    func appending(_ child: String) -> _Path { _Path(segments: segments + _Path(child).segments) }
}

/// What a listener asks for, and how it hears again.
class _Listener: @unchecked Sendable {
    func watches(_ path: _Path) -> Bool { false }
    func refresh() {}
}

/// Removes a listener.
public protocol ListenerRegistration: NSObjectProtocol, Sendable {
    func remove()
}

final class _Registration: NSObject, ListenerRegistration, @unchecked Sendable {
    private weak var firestore: Firestore?
    private let listener: _Listener

    init(firestore: Firestore, listener: _Listener) {
        self.firestore = firestore
        self.listener = listener
    }

    func remove() { firestore?.remove(listener) }
}

/// Firestore's error domain and codes, as gRPC's status codes.
public struct FirestoreErrorCode: Error, CustomNSError, Hashable, Sendable {
    public enum Code: Int, Sendable {
        case OK = 0
        case cancelled = 1
        case unknown = 2
        case invalidArgument = 3
        case deadlineExceeded = 4
        case notFound = 5
        case alreadyExists = 6
        case permissionDenied = 7
        case resourceExhausted = 8
        case failedPrecondition = 9
        case aborted = 10
        case outOfRange = 11
        case unimplemented = 12
        case `internal` = 13
        case unavailable = 14
        case dataLoss = 15
        case unauthenticated = 16
    }

    public static let errorDomain = "FIRFirestoreErrorDomain"
    public let code: Code
    public let message: String?

    public init(_ code: Code) {
        self.code = code
        self.message = nil
    }

    init(_ code: Code, message: String?) {
        self.code = code
        self.message = message
    }

    init(status: Int, message: String) {
        let codes: [Int: Code] = [400: .invalidArgument, 401: .unauthenticated, 403: .permissionDenied, 404: .notFound,
                                  409: .aborted, 412: .failedPrecondition, 429: .resourceExhausted, 499: .cancelled,
                                  500: .internal, 501: .unimplemented, 503: .unavailable, 504: .deadlineExceeded]
        self.init(codes[status] ?? .unknown, message: message)
    }

    public var errorCode: Int { code.rawValue }
    public var errorUserInfo: [String: Any] { [NSLocalizedDescriptionKey: message ?? "Firestore error \(code.rawValue)"] }
    public var localizedDescription: String { message ?? "Firestore error \(code.rawValue)" }

    public static func == (lhs: FirestoreErrorCode, rhs: FirestoreErrorCode) -> Bool { lhs.code == rhs.code }
    public func hash(into hasher: inout Hasher) { hasher.combine(code) }
}

/// Whether `Firestore.enableLogging(_:)` is on.
final class _FirestoreLogging: @unchecked Sendable {
    private let lock = NSLock()
    private var on = false
    func withLock<T>(_ body: (inout Bool) -> T) -> T { lock.withLock { body(&on) } }
    var isOn: Bool { withLock { $0 } }
}
