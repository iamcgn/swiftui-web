// Firebase on the web (decision 0029): the Apple SDK's API over Firebase's own REST services,
// sent with the page's fetch. The app's GoogleService-Info.plist names the project, as on iOS.
// Tests put a stand-in transport in fetch's place, so nothing they run reaches a real project.
@_exported import WebFoundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// The level Firebase's own log messages are written at.
public enum FirebaseLoggerLevel: Int, Sendable {
    case error = 3
    case warning = 4
    case notice = 5
    case info = 6
    case debug = 7
    public static let min = FirebaseLoggerLevel.error
    public static let max = FirebaseLoggerLevel.debug
}

/// Firebase's shared settings.
public final class FirebaseConfiguration: NSObject, @unchecked Sendable {
    public static let shared = FirebaseConfiguration()
    private let lock = NSLock()
    private var level = FirebaseLoggerLevel.notice

    /// Sets the level Firebase logs at.
    public func setLoggerLevel(_ loggerLevel: FirebaseLoggerLevel) { lock.withLock { level = loggerLevel } }
    package var loggerLevel: FirebaseLoggerLevel { lock.withLock { level } }
}

/// A configured Firebase app: a project's options under a name.
public final class FirebaseApp: NSObject, @unchecked Sendable {
    private final class Registry: @unchecked Sendable {
        let lock = NSLock()
        var apps: [String: FirebaseApp] = [:]
        var transport: any _FirebaseTransport = URLSessionFirebaseTransport()
    }
    private static let registry = Registry()

    /// The default app's name.
    public static let defaultAppName = "__FIRAPP_DEFAULT"

    /// The app's name.
    public let name: String
    /// The options the app was configured with.
    public let options: FirebaseOptions
    private let lock = NSLock()
    private var dataCollection = true
    private var services: [String: AnyObject] = [:]

    private init(name: String, options: FirebaseOptions) {
        self.name = name
        self.options = options
    }

    /// Configures the default app from the bundle's GoogleService-Info.plist.
    public static func configure() {
        guard let options = FirebaseOptions.defaultOptions() else {
            print("[FirebaseCore] The default app was not configured: GoogleService-Info.plist was not found in the bundle.")
            return
        }
        configure(options: options)
    }

    /// Configures the default app with `options`.
    public static func configure(options: FirebaseOptions) {
        configure(name: defaultAppName, options: options)
    }

    /// Configures an app named `name` with `options`.
    public static func configure(name: String, options: FirebaseOptions) {
        registry.lock.withLock {
            if registry.apps[name] == nil {
                registry.apps[name] = FirebaseApp(name: name, options: options.copy(with: nil) as? FirebaseOptions ?? options)
            }
        }
    }

    /// The default app, once configured.
    public static func app() -> FirebaseApp? { app(name: defaultAppName) }

    /// The app named `name`, once configured.
    public static func app(name: String) -> FirebaseApp? { registry.lock.withLock { registry.apps[name] } }

    /// Every configured app, by name, or nil before one is configured.
    public static var allApps: [String: FirebaseApp]? {
        registry.lock.withLock { registry.apps.isEmpty ? nil : registry.apps }
    }

    /// Removes the app; `completion` is told whether it was there.
    public func delete(_ completion: @escaping @Sendable (Bool) -> Void) {
        let removed = Self.registry.lock.withLock { Self.registry.apps.removeValue(forKey: name) != nil }
        DispatchQueue.main.async { completion(removed) }
    }

    /// Whether the app's services may collect usage data.
    public var isDataCollectionDefaultEnabled: Bool {
        get { lock.withLock { dataCollection } }
        set { lock.withLock { dataCollection = newValue } }
    }

    /// What sends requests: the page's fetch, or a test's stand-in.
    package static var _transport: any _FirebaseTransport {
        get { registry.lock.withLock { registry.transport } }
        set { registry.lock.withLock { registry.transport = newValue } }
    }

    /// Clears every configured app (tests).
    package static func _reset() { registry.lock.withLock { registry.apps = [:] } }

    /// The service of type `T` this app keeps, made once with `make`.
    package func _service<T: AnyObject>(_ key: String, _ make: () -> T) -> T {
        if let found = lock.withLock({ services[key] as? T }) { return found }
        // Made outside the lock: a service's initializer may set the app's token provider.
        let made = make()
        return lock.withLock {
            if let found = services[key] as? T { return found }
            services[key] = made
            return made
        }
    }

    /// The signed-in user's ID token for requests to the app's services, when Firebase Auth has one.
    package var _idTokenProvider: (@Sendable () async -> String?)? {
        get { lock.withLock { tokenProvider } }
        set { lock.withLock { tokenProvider = newValue } }
    }
    private var tokenProvider: (@Sendable () async -> String?)?
}
