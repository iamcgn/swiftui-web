// App dependencies: an app registers the objects its intents and queries need
// (`AppDependencyManager.shared.add(dependency: store)`), and an intent reads one with
// `@Dependency var store: Store`. The web runs intents in the app's own page, so the manager is
// a plain registry: a dependency is made the first time something reads it and kept after.
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif

/// The registry of the objects an app's intents and queries depend on.
public final class AppDependencyManager: @unchecked Sendable {
    /// The app's dependencies.
    public static let shared = AppDependencyManager()

    /// Why a dependency could not be read.
    public enum Error: Swift.Error, LocalizedError, CustomStringConvertible, Sendable {
        /// Making the dependency failed.
        case failedToLoadDependency(String, any Swift.Error)
        /// No dependency was added under the key.
        case failedToRetrieveDependency(String, (any Swift.Error)?)
        /// The dependency under the key is another type than the one asked for.
        case incorrectDependencyType(String, String, String)

        public var errorDescription: String? { description }

        public var description: String {
            switch self {
            case .failedToLoadDependency(let key, let error): "The dependency '\(key)' failed to load: \(error)"
            case .failedToRetrieveDependency(let key, _): "No dependency was added for '\(key)'."
            case .incorrectDependencyType(let key, let expected, let actual): "The dependency '\(key)' is a \(actual), not a \(expected)."
            }
        }
    }

    private let lock = NSLock()
    private var makers: [AnyHashable: @Sendable () -> any Sendable] = [:]
    private var made: [AnyHashable: any Sendable] = [:]
    /// How many times each key was added, so a read that started before a replacement doesn't
    /// cache the old maker's value over the new one.
    private var generations: [AnyHashable: Int] = [:]

    public init() {}

    /// Adds a dependency under `key`, or under its type when `key` is nil. The dependency is
    /// made the first time something reads it; adding again under the same key replaces it.
    public func add<Dependency: Sendable>(key: AnyHashable? = nil, dependency: @autoclosure @escaping @Sendable () -> Dependency) {
        let key = key ?? AnyHashable(ObjectIdentifier(Dependency.self))
        lock.lock()
        makers[key] = dependency
        made[key] = nil
        generations[key, default: 0] += 1
        lock.unlock()
    }

    /// The dependency under `key` (its type, when nil), made if it hasn't been yet.
    package func value<Dependency>(_ type: Dependency.Type, key: AnyHashable?) throws -> Dependency {
        let key = key ?? AnyHashable(ObjectIdentifier(Dependency.self))
        lock.lock()
        let existing = made[key]
        let maker = makers[key]
        let generation = generations[key, default: 0]
        lock.unlock()
        let value: any Sendable
        if let existing {
            value = existing
        } else if let maker {
            value = maker()
            lock.lock()
            if generations[key, default: 0] == generation { made[key] = value }
            lock.unlock()
        } else {
            throw Error.failedToRetrieveDependency(String(describing: key.base), nil)
        }
        guard let typed = value as? Dependency else {
            throw Error.incorrectDependencyType(String(describing: key.base), String(describing: Dependency.self),
                                                String(describing: Swift.type(of: value)))
        }
        return typed
    }
}

/// A property an intent or query reads from the app's dependencies: `@Dependency var store: Store`.
@propertyWrapper
public final class AppDependency<Value: Sendable>: @unchecked Sendable {
    private let key: AnyHashable?
    private let manager: AppDependencyManager
    private let fallback: (@Sendable () -> Value)?

    /// The dependency under `key` (the value's type, when nil) in `manager`.
    public init(key: AnyHashable? = nil, manager: AppDependencyManager = .shared) {
        self.key = key
        self.manager = manager
        fallback = nil
    }

    /// The dependency under `key`, or `default` when none was added.
    public init(key: AnyHashable? = nil, manager: AppDependencyManager = .shared, default: @autoclosure @escaping @Sendable () -> Value) {
        self.key = key
        self.manager = manager
        fallback = `default`
    }

    /// The dependency. Reading one that was never added stops the app, as Apple's does.
    public var wrappedValue: Value {
        do {
            return try manager.value(Value.self, key: key)
        } catch {
            if let fallback { return fallback() }
            fatalError("\(error)")
        }
    }

    /// The property wrapper itself.
    public var projectedValue: AppDependency<Value> { self }
}

extension _SupportsAppDependencies {
    /// `@Dependency var store: Store` in an intent, query or options provider.
    public typealias Dependency<Value: Sendable> = AppDependency<Value>
}
