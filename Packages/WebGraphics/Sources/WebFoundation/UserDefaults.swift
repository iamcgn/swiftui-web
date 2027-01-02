// Foundation's `UserDefaults` on wasm (decision 0021): FoundationEssentials has none. A
// dictionary of the property-list scalars apps store (strings, numbers, booleans, data, arrays
// and dictionaries of them), kept in memory and handed to the host as JSON after every change
// (`_hostStore`: the browser host keeps it in localStorage under the suite's name); registered
// defaults answer for missing keys as Foundation's do.
#if os(WASI)
public final class UserDefaults: _WebObjectBase, @unchecked Sendable {
    /// The app's defaults.
    public static let standard = UserDefaults(suite: nil)
    /// Posted, with the defaults as its object, after a value of this process's changes.
    public static let didChangeNotification = Notification.Name("NSUserDefaultsDidChangeNotification")
    /// The iCloud and size notifications exist for code that observes them; a page posts none.
    public static let sizeLimitExceededNotification = Notification.Name("NSUserDefaultsSizeLimitExceededNotification")
    public static let completedInitialCloudSyncNotification = Notification.Name("NSUserDefaultsCompletedInitialCloudSyncNotification")
    public static let didChangeCloudAccountsNotification = Notification.Name("NSUserDefaultsDidChangeCloudAccountsNotification")
    public static let noCloudAccountNotification = Notification.Name("NSUserDefaultsNoCloudAccountNotification")

    /// The domain of values from the command line: on a page, the launch arguments its URL
    /// gives (`?arg=-key&arg=value`, as Xcode's scheme passes `-key value`).
    public static let argumentDomain = "NSArgumentDomain"
    /// The app's launch arguments, which the host sets from the page's URL before the app runs.
    /// Each `-key value` pair answers `key` ahead of every stored value, is never saved, and a
    /// write to the key changes the stored value only, as Foundation's argument domain does.
    nonisolated(unsafe) public static var _launchArguments: [String] = [] {
        didSet { argumentValues = Self.parse(_launchArguments) }
    }
    nonisolated(unsafe) private static var argumentValues: [String: _Value] = [:]
    private static func parse(_ arguments: [String]) -> [String: _Value] {
        var values: [String: _Value] = [:]
        var i = 0
        while i < arguments.count {
            let argument = arguments[i]
            if argument.count > 1, argument.hasPrefix("-"), !argument.hasPrefix("--"), i + 1 < arguments.count {
                values[String(argument.dropFirst())] = .string(arguments[i + 1])
                i += 2
            } else {
                i += 1
            }
        }
        return values
    }
    /// The domain every app reads (a page keeps it as a suite of its own).
    public static let globalDomain = "NSGlobalDomain"
    /// The volatile domain of registered defaults (`register(defaults:)`).
    public static let registrationDomain = "NSRegistrationDomain"

    /// Where a suite's values live between loads: the host installs one before the app runs.
    nonisolated(unsafe) public static var _hostStore: (load: (String) -> String?, save: (String, String) -> Void)?

    public let _suiteName: String
    /// A suite's values and whether they were read from the host, shared by every object for
    /// that suite: two `UserDefaults(suiteName:)` for one name see each other's writes, and
    /// neither's save drops the other's keys, as Foundation's (#1021).
    final class _SuiteValues: @unchecked Sendable {
        var values: [String: _Value] = [:]
        var loaded = false
    }
    nonisolated(unsafe) private static var suiteValues: [String: _SuiteValues] = [:]
    private let shared: _SuiteValues
    private var values: [String: _Value] {
        get { shared.values }
        set { shared.values = newValue }
    }
    /// The registration domain, which every instance shares, as Foundation's do (#1299).
    nonisolated(unsafe) private static var sharedRegistered: [String: _Value] = [:]
    private var registered: [String: _Value] {
        get { Self.sharedRegistered }
        set { Self.sharedRegistered = newValue }
    }
    private var loaded: Bool {
        get { shared.loaded }
        set { shared.loaded = newValue }
    }
    /// Suites added to the search list (`addSuite(named:)`), read after this suite's own values.
    private var suites: [UserDefaults] = []
    /// Volatile domains other than the registration domain, kept in memory and never searched.
    private var volatileDomains: [String: [String: _Value]] = [:]

    private init(suite: String?) {
        let name = suite ?? "standard"
        _suiteName = name
        if let existing = Self.suiteValues[name] {
            shared = existing
        } else {
            shared = _SuiteValues()
            Self.suiteValues[name] = shared
        }
        super.init()
        Self.instances[name] = (Self.instances[name] ?? []).filter { $0.defaults != nil } + [_WeakDefaults(self)]
    }

    /// The objects for each suite, so that a change another tab makes reaches each of them.
    private struct _WeakDefaults { weak var defaults: UserDefaults?; init(_ d: UserDefaults) { defaults = d } }
    nonisolated(unsafe) private static var instances: [String: [_WeakDefaults]] = [:]

    /// Told of each key that changed in another tab, with the object whose suite holds it
    /// (SwiftUI's `@AppStorage` installs one, so the views that show the key update).
    nonisolated(unsafe) public static var _externalChangeHandler: ((UserDefaults, String) -> Void)?

    /// The suites this page has read, whose values another tab's change can replace.
    public static var _loadedSuiteNames: [String] { suiteValues.filter { $0.value.loaded }.keys.sorted() }

    /// The host's word that another tab stored `text` for `suite` (nil when it removed the
    /// suite): the suite's values become that tab's, and for each key whose value changed, the
    /// key's observers hear of it and `_externalChangeHandler` is told, as Foundation reports a
    /// change another process makes to its observers. `didChangeNotification` is not posted,
    /// as Foundation's is only for changes in this process.
    public static func _hostChanged(suite: String, text: String?) {
        guard let shared = suiteValues[suite], shared.loaded else { return }
        var stored: [String: _Value] = [:]
        if let text, let decoded = try? _TransferJSONDecoder().decode([String: _Value].self, from: Data(text.utf8)) { stored = decoded }
        let before = shared.values
        let changed = Set(before.keys).union(stored.keys).filter { before[$0] != stored[$0] }.sorted()
        guard !changed.isEmpty else { return }
        let objects = (instances[suite] ?? []).compactMap(\.defaults)
        instances[suite] = objects.map(_WeakDefaults.init)
        for key in changed {
            for object in objects where _KeyPathObservers.isObserved(object, key: key) { _KeyPathObservers.report(object, key: key, prior: true) }
        }
        shared.values = stored
        for key in changed {
            for object in objects {
                if _KeyPathObservers.isObserved(object, key: key) { _KeyPathObservers.report(object, key: key, prior: false) }
                _externalChangeHandler?(object, key)
            }
        }
    }
    public convenience init?(suiteName: String?) {
        if suiteName == nil { return nil }
        self.init(suite: suiteName)
    }

    // MARK: Reading

    public func object(forKey key: String) -> Any? { _stored(forKey: key)?.any }
    /// Key-value coding's read, which on Apple's platforms answers as `object(forKey:)`.
    #if canImport(ObjectiveC)
    public override func value(forKey key: String) -> Any? { object(forKey: key) }
    #else
    public func value(forKey key: String) -> Any? { object(forKey: key) }
    #endif
    public func string(forKey key: String) -> String? {
        switch _stored(forKey: key) {
        case .string(let s)?: return s
        case .int(let i)?: return String(i)
        case .double(let d)?: return String(d)
        case .bool(let b)?: return b ? "1" : "0"
        default: return nil
        }
    }
    public func integer(forKey key: String) -> Int {
        switch _stored(forKey: key) {
        case .int(let i)?: return i
        case .double(let d)?: return Int(d)
        case .bool(let b)?: return b ? 1 : 0
        case .string(let s)?: return Int(s) ?? Int(Double(s) ?? 0)
        default: return 0
        }
    }
    public func double(forKey key: String) -> Double {
        switch _stored(forKey: key) {
        case .int(let i)?: return Double(i)
        case .double(let d)?: return d
        case .bool(let b)?: return b ? 1 : 0
        case .string(let s)?: return Double(s) ?? 0
        default: return 0
        }
    }
    public func float(forKey key: String) -> Float { Float(double(forKey: key)) }
    public func bool(forKey key: String) -> Bool {
        switch _stored(forKey: key) {
        case .bool(let b)?: return b
        case .int(let i)?: return i != 0
        case .double(let d)?: return d != 0
        case .string(let s)?: return ["1", "true", "YES", "yes"].contains(s)
        default: return false
        }
    }
    public func data(forKey key: String) -> Data? { if case .data(let d)? = _stored(forKey: key) { return d } else { return nil } }
    public func url(forKey key: String) -> URL? { string(forKey: key).flatMap { URL(string: $0) } }
    public func array(forKey key: String) -> [Any]? { if case .array(let a)? = _stored(forKey: key) { return a.map(\.any) } else { return nil } }
    public func stringArray(forKey key: String) -> [String]? {
        guard case .array(let a)? = _stored(forKey: key) else { return nil }
        var strings: [String] = []
        for element in a { if case .string(let s) = element { strings.append(s) } else { return nil } }
        return strings
    }
    public func dictionary(forKey key: String) -> [String: Any]? { if case .dictionary(let d)? = _stored(forKey: key) { return d.mapValues(\.any) } else { return nil } }
    public func dictionaryRepresentation() -> [String: Any] {
        load()
        var all = registered
        for suite in suites.reversed() {
            suite.load()
            all.merge(suite.values) { $1 }
        }
        return all.merging(values) { $1 }.merging(Self.argumentValues) { $1 }.mapValues(\.any)
    }

    // MARK: Writing

    public func set(_ value: Any?, forKey key: String) {
        // Observers added for the key (`addObserver(_:forKeyPath:…)`) hear of the set, as
        // Foundation's user defaults report a set of an observed key.
        let observed = _KeyPathObservers.isObserved(self, key: key)
        if observed { _KeyPathObservers.report(self, key: key, prior: true) }
        load()
        if let value, let stored = _Value(value) { values[key] = stored } else { values[key] = nil }
        save()
        if observed { _KeyPathObservers.report(self, key: key, prior: false) }
        didChange()
    }
    public func set(_ value: Int, forKey key: String) { set(value as Any, forKey: key) }
    public func set(_ value: Double, forKey key: String) { set(value as Any, forKey: key) }
    public func set(_ value: Float, forKey key: String) { set(Double(value) as Any, forKey: key) }
    public func set(_ value: Bool, forKey key: String) { set(value as Any, forKey: key) }
    public func set(_ url: URL?, forKey key: String) { set(url?.absoluteString as Any?, forKey: key) }
    public func removeObject(forKey key: String) { set(nil, forKey: key) }
    /// Key-value coding's write, which on Apple's platforms stores as `set(_:forKey:)`.
    #if canImport(ObjectiveC)
    public override func setValue(_ value: Any?, forKey key: String) { set(value, forKey: key) }
    #else
    public func setValue(_ value: Any?, forKey key: String) { set(value, forKey: key) }
    #endif
    public func register(defaults: [String: Any]) {
        for (key, value) in defaults { if let stored = _Value(value) { registered[key] = stored } }
    }
    @discardableResult public func synchronize() -> Bool { true }

    // MARK: Domains

    /// The suite a persistent domain's name stands for: this one for its own name or the app's
    /// bundle identifier (as `standard` is the app's domain), else the suite of that name.
    private func persistentSuite(named name: String) -> UserDefaults {
        if name == _suiteName || name == Bundle.main.bundleIdentifier { return self }
        if let added = suites.first(where: { $0._suiteName == name }) { return added }
        return UserDefaults(suite: name)
    }

    /// The values a persistent domain holds, or nil when it holds none.
    public func persistentDomain(forName name: String) -> [String: Any]? {
        let suite = persistentSuite(named: name)
        suite.load()
        return suite.values.isEmpty ? nil : suite.values.mapValues(\.any)
    }

    /// Replaces a persistent domain's values.
    public func setPersistentDomain(_ domain: [String: Any], forName name: String) {
        let suite = persistentSuite(named: name)
        suite.load()
        suite.values = domain.compactMapValues { _Value($0) }
        suite.save()
        suite.didChange()
        if suite !== self { didChange() }
    }

    /// Removes a persistent domain's values (`standard` with the bundle identifier resets the app).
    public func removePersistentDomain(forName name: String) {
        let suite = persistentSuite(named: name)
        suite.load()
        suite.values.removeAll()
        suite.save()
        suite.didChange()
        if suite !== self { didChange() }
    }

    /// Adds a suite to the search list: its values answer for keys this suite lacks, before
    /// the registered defaults.
    public func addSuite(named suiteName: String) {
        guard suiteName != _suiteName, !suites.contains(where: { $0._suiteName == suiteName }) else { return }
        suites.append(UserDefaults(suite: suiteName))
    }

    /// Takes a suite off the search list.
    public func removeSuite(named suiteName: String) { suites.removeAll { $0._suiteName == suiteName } }

    /// A volatile domain's values: the registered defaults for the registration domain.
    public func volatileDomain(forName domainName: String) -> [String: Any] {
        (domainName == UserDefaults.registrationDomain ? registered : volatileDomains[domainName] ?? [:]).mapValues(\.any)
    }

    /// Replaces a volatile domain; the registration domain's values answer for missing keys.
    public func setVolatileDomain(_ domain: [String: Any], forName domainName: String) {
        let stored = domain.compactMapValues { _Value($0) }
        if domainName == UserDefaults.registrationDomain { registered = stored } else { volatileDomains[domainName] = stored }
    }

    public func removeVolatileDomain(forName domainName: String) {
        if domainName == UserDefaults.registrationDomain { registered.removeAll() } else { volatileDomains[domainName] = nil }
    }

    public var volatileDomainNames: [String] { [UserDefaults.registrationDomain] + volatileDomains.keys.sorted() }

    /// Whether an administrator forced the value (a page has no managed preferences).
    public func objectIsForced(forKey key: String) -> Bool { false }
    public func objectIsForced(forKey key: String, inDomain domain: String) -> Bool { false }

    /// Tells observers of `didChangeNotification` that a value changed.
    private func didChange() {
        NotificationCenter.default.post(name: UserDefaults.didChangeNotification, object: self)
    }

    // MARK: Storage

    private func _stored(forKey key: String) -> _Value? {
        if let argument = Self.argumentValues[key] { return argument }
        load()
        if let own = values[key] { return own }
        for suite in suites {
            suite.load()
            if let value = suite.values[key] { return value }
        }
        return registered[key]
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        guard let text = UserDefaults._hostStore?.load(_suiteName),
              let stored = try? _TransferJSONDecoder().decode([String: _Value].self, from: Data(text.utf8)) else { return }
        values = stored
    }

    private func save() {
        guard let store = UserDefaults._hostStore, let data = try? _TransferJSONEncoder().encode(values) else { return }
        store.save(_suiteName, String(decoding: data, as: UTF8.self))
    }

    /// A property-list value: what Foundation's defaults accept.
    public indirect enum _Value: Codable, Equatable {
        case string(String), int(Int), double(Double), bool(Bool), data(Data), date(Date)
        case array([_Value]), dictionary([String: _Value])

        init?(_ any: Any) {
            switch any {
            case let v as String: self = .string(v)
            case let v as Bool: self = .bool(v)
            case let v as Int: self = .int(v)
            case let v as Double: self = .double(v)
            case let v as Float: self = .double(Double(v))
            case let v as Data: self = .data(v)
            case let v as Date: self = .date(v)
            case let v as URL: self = .string(v.absoluteString)
            case let v as [Any]:
                var elements: [_Value] = []
                for element in v { guard let e = _Value(element) else { return nil }; elements.append(e) }
                self = .array(elements)
            case let v as [String: Any]:
                var entries: [String: _Value] = [:]
                for (key, element) in v { guard let e = _Value(element) else { return nil }; entries[key] = e }
                self = .dictionary(entries)
            default: return nil
            }
        }

        var any: Any {
            switch self {
            case .string(let v): return v
            case .int(let v): return v
            case .double(let v): return v
            case .bool(let v): return v
            case .data(let v): return v
            case .date(let v): return v
            case .array(let v): return v.map(\.any)
            case .dictionary(let v): return v.mapValues(\.any)
            }
        }
    }
}
#if !canImport(ObjectiveC)
/// Defaults objects are equal only to themselves, as `NSObject`s are, so a key can name its
/// store (swift-sharing's `AppStorageKeyID`). With the runtime they inherit this from `NSObject`.
extension UserDefaults: Hashable {
    public static func == (lhs: UserDefaults, rhs: UserDefaults) -> Bool { lhs === rhs }
    public func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
}
#endif
#endif
