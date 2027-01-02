// iOS 17's condition monitor and iOS 18's service and background sessions, over the same
// browser positions as the location manager (pf-corelocation). A circular condition is
// satisfied while the browser's position is inside it; its state is decided by the first
// position after it is added and reported again on each change, as the manager reports
// circular regions. A page has no beacons: a beacon condition is kept and its events say
// `conditionUnsupported`. Records are kept in the page's defaults (localStorage), so a monitor
// made again with the same name, in this page or after a reload, finds its conditions and their
// last events, as a relaunched app does. Without a host (no geolocation) an
// added circular condition's event says the authorization is denied, globally.
// A beacon condition is a stub only in a page (a browser can't see Bluetooth beacons): adding
// one warns once in the console (`_WebStub.pageOnly`) and its event says as before.
import WebFoundation   // _WebStub

// MARK: - Conditions

/// A condition a `CLMonitor` watches: a circle on the map, or a beacon's identity.
public protocol CLCondition: Codable, Sendable {}

/// Monitored conditions and the events that say when each is satisfied.
public actor CLMonitor {
    /// Satisfied while the device is within `radius` metres of `center`.
    public struct CircularGeographicCondition: CLCondition {
        public let center: CLLocationCoordinate2D
        public let radius: CLLocationDistance
        public init(center: CLLocationCoordinate2D, radius: CLLocationDistance) {
            self.center = center
            self.radius = radius
        }

        func contains(_ coordinate: CLLocationCoordinate2D) -> Bool {
            CLCircularRegion(center: center, radius: radius, identifier: "").contains(coordinate)
        }
    }

    /// Satisfied while a beacon with this identity is in range (never, in a page).
    public struct BeaconIdentityCondition: CLCondition {
        public let uuid: UUID
        public let major: CLBeaconMajorValue?
        public let minor: CLBeaconMinorValue?
        public init(uuid: UUID) {
            self.uuid = uuid
            major = nil
            minor = nil
        }
        public init(uuid: UUID, major: CLBeaconMajorValue) {
            self.uuid = uuid
            self.major = major
            minor = nil
        }
        public init(uuid: UUID, major: CLBeaconMajorValue, minor: CLBeaconMinorValue) {
            self.uuid = uuid
            self.major = major
            self.minor = minor
        }
    }

    // MARK: Events and records

    /// A condition's state when it was decided, and why it could not be, if it could not.
    public struct Event: Sendable {
        public enum State: UInt, Sendable {
            case unknown = 0
            case satisfied = 1
            case unsatisfied = 2
            case unmonitored = 3
        }

        public let identifier: String
        public let state: State
        public let date: Date
        /// The narrower condition that was met (none in a page).
        public let refinement: (any CLCondition)?
        public let authorizationDenied: Bool
        public let authorizationDeniedGlobally: Bool
        public let authorizationRestricted: Bool
        public let authorizationRequestInProgress: Bool
        public let insufficientlyInUse: Bool
        public let accuracyLimited: Bool
        public let conditionLimitExceeded: Bool
        public let conditionUnsupported: Bool
        public let persistenceUnavailable: Bool
        public let serviceSessionRequired: Bool

        init(_ identifier: String, _ state: State, date: Date = Date(), denied: Bool = false, deniedGlobally: Bool = false, unsupported: Bool = false) {
            self.identifier = identifier
            self.state = state
            self.date = date
            refinement = nil
            authorizationDenied = denied
            authorizationDeniedGlobally = deniedGlobally
            authorizationRestricted = false
            authorizationRequestInProgress = false
            insufficientlyInUse = false
            accuracyLimited = false
            conditionLimitExceeded = false
            conditionUnsupported = unsupported
            persistenceUnavailable = false
            serviceSessionRequired = false
        }
    }

    /// A monitored condition and the last event about it.
    public struct Record: Sendable {
        public let condition: any CLCondition
        public let lastEvent: Event
    }

    /// The monitor's events as they happen, for as long as the sequence is iterated.
    public struct Events: AsyncSequence, Sendable {
        public typealias Element = Event
        public typealias AsyncIterator = Iterator
        let stream: AsyncStream<Event>

        public struct Iterator: AsyncIteratorProtocol {
            public typealias Element = Event
            var base: AsyncStream<Event>.Iterator
            public mutating func next() async -> Event? { await base.next() }
        }

        public func makeAsyncIterator() -> Iterator { Iterator(base: stream.makeAsyncIterator()) }
    }

    // MARK: The monitor

    /// Each name's records, for a monitor made again with that name in this page.
    nonisolated(unsafe) static var saved: [String: [(identifier: String, record: Record)]] = [:]

    /// The defaults key that keeps every monitor's records across reloads.
    static let storeKey = "CLMonitor.records"

    /// A record as the defaults keep it.
    private struct Stored: Codable {
        var identifier: String
        var circle: CircularGeographicCondition?
        var beacon: BeaconIdentityCondition?
        var state: UInt
        var date: Date
        var denied: Bool
        var deniedGlobally: Bool
        var unsupported: Bool
    }

    /// The records a monitor of this name kept before this page loaded.
    private static func stored(_ name: String) -> [(identifier: String, record: Record)]? {
        guard let data = UserDefaults.standard.data(forKey: storeKey),
              let all = try? JSONDecoder().decode([String: [Stored]].self, from: data), let list = all[name] else { return nil }
        return list.compactMap { item in
            let condition: any CLCondition
            if let circle = item.circle { condition = circle } else if let beacon = item.beacon { condition = beacon } else { return nil }
            let event = Event(item.identifier, Event.State(rawValue: item.state) ?? .unknown, date: item.date,
                              denied: item.denied, deniedGlobally: item.deniedGlobally, unsupported: item.unsupported)
            return (item.identifier, Record(condition: condition, lastEvent: event))
        }
    }

    /// Keeps this name's records in the defaults, for a monitor made after a reload.
    private static func store(_ records: [(identifier: String, record: Record)], for name: String) {
        var all = UserDefaults.standard.data(forKey: storeKey).flatMap { try? JSONDecoder().decode([String: [Stored]].self, from: $0) } ?? [:]
        all[name] = records.map { identifier, record in
            Stored(identifier: identifier, circle: record.condition as? CircularGeographicCondition,
                   beacon: record.condition as? BeaconIdentityCondition, state: record.lastEvent.state.rawValue,
                   date: record.lastEvent.date, denied: record.lastEvent.authorizationDenied,
                   deniedGlobally: record.lastEvent.authorizationDeniedGlobally, unsupported: record.lastEvent.conditionUnsupported)
        }
        if all[name]?.isEmpty == true { all[name] = nil }
        if all.isEmpty {
            UserDefaults.standard.removeObject(forKey: storeKey)
        } else if let data = try? JSONEncoder().encode(all) {
            UserDefaults.standard.set(data, forKey: storeKey)
        }
    }

    /// Forgets this page's records, as a reload does, keeping what the defaults hold.
    package static func _forgetPageRecords() { saved.removeAll() }

    private enum Input: Sendable {
        case location(CLLocationCoordinate2D)
        case denied
        case unavailable
    }

    private final class Box: @unchecked Sendable {
        weak var monitor: CLMonitor?
    }

    private let name: String
    private var records: [(identifier: String, record: Record)]
    private let continuation: AsyncStream<Event>.Continuation
    private let stream: AsyncStream<Event>
    private let box = Box()
    private var watchID: Int?

    public init(_ name: String) async {
        self.name = name
        records = Self.saved[name] ?? Self.stored(name) ?? []
        let (stream, continuation) = AsyncStream.makeStream(of: Event.self)
        self.stream = stream
        self.continuation = continuation
        box.monitor = self
        startWatchingIfNeeded()
    }

    deinit {
        continuation.finish()
        if let id = watchID { _CoreLocationHost.clearWatch?(id) }
    }

    public var events: Events { Events(stream: stream) }

    /// The identifiers of the monitored conditions, in the order they were added.
    public var identifiers: [String] { records.map(\.identifier) }

    public func record(for identifier: String) -> Record? {
        records.first { $0.identifier == identifier }?.record
    }

    public func add(_ condition: any CLCondition, identifier: String) {
        add(condition, identifier: identifier, assuming: .unknown)
    }

    /// Watches `condition`, its state taken as `state` until a position decides it.
    public func add(_ condition: any CLCondition, identifier: String, assuming state: Event.State) {
        let event: Event
        if condition is CircularGeographicCondition {
            if _CoreLocationHost.watch == nil {
                event = Event(identifier, state, denied: true, deniedGlobally: true)
            } else if let location = CLLocationManager.lastLocation, let circle = condition as? CircularGeographicCondition {
                event = Event(identifier, circle.contains(location.coordinate) ? .satisfied : .unsatisfied)
            } else {
                event = Event(identifier, state)
            }
        } else {
            // Stub only (SwiftUI Web): a page can't see Bluetooth beacons, so a beacon condition is never satisfied
            _WebStub.pageOnly("CLMonitor.add(_:identifier:)", "a beacon condition is never satisfied and its event says conditionUnsupported")
            event = Event(identifier, .unknown, unsupported: true)
        }
        let record = Record(condition: condition, lastEvent: event)
        if let index = records.firstIndex(where: { $0.identifier == identifier }) {
            records[index].record = record
        } else {
            records.append((identifier, record))
        }
        save()
        if event.state != state || event.conditionUnsupported || event.authorizationDenied { continuation.yield(event) }
        startWatchingIfNeeded()
    }

    public func remove(_ identifier: String) {
        records.removeAll { $0.identifier == identifier }
        save()
        stopWatchingIfIdle()
    }

    // MARK: Positions

    private var needsWatch: Bool { records.contains { $0.record.condition is CircularGeographicCondition } }

    private func save() {
        Self.saved[name] = records
        Self.store(records, for: name)
    }

    private func startWatchingIfNeeded() {
        guard watchID == nil, needsWatch, let watch = _CoreLocationHost.watch else { return }
        let box = self.box
        watchID = watch(true) { result in
            let location = CLLocationManager.settle(result)
            CLLocationManager.authorizationMayHaveChanged()
            let input: Input
            switch result {
            case .success: input = location.map { .location($0.coordinate) } ?? .unavailable
            case .failure(.denied): input = .denied
            case .failure: input = .unavailable
            }
            let monitor = box.monitor
            Task { await monitor?.receive(input) }
        }
    }

    private func stopWatchingIfIdle() {
        guard !needsWatch, let id = watchID else { return }
        watchID = nil
        _CoreLocationHost.clearWatch?(id)
    }

    private func receive(_ input: Input) {
        switch input {
        case .unavailable:
            return
        case .denied:
            // The browser sends nothing more once refused.
            if let id = watchID {
                watchID = nil
                _CoreLocationHost.clearWatch?(id)
            }
            for (identifier, record) in records where record.condition is CircularGeographicCondition {
                continuation.yield(Event(identifier, record.lastEvent.state, denied: true))
            }
        case .location(let coordinate):
            for index in records.indices {
                guard let circle = records[index].record.condition as? CircularGeographicCondition else { continue }
                let state: Event.State = circle.contains(coordinate) ? .satisfied : .unsatisfied
                guard state != records[index].record.lastEvent.state else { continue }
                let event = Event(records[index].identifier, state)
                records[index].record = Record(condition: circle, lastEvent: event)
                continuation.yield(event)
            }
            save()
        }
    }
}

// MARK: - Sessions (iOS 18)

/// What the sessions' diagnostics read: a refusal, no geolocation at all, or no answer yet.
enum CLSessionState {
    static var current: (denied: Bool, deniedGlobally: Bool, inProgress: Bool) {
        (CLLocationManager.status == .denied, _CoreLocationHost.locate == nil, CLLocationManager.status == .notDetermined)
    }
}

/// Keeps location services in use for the app; in a page, asks the browser for its permission.
public final class CLServiceSession: @unchecked Sendable {
    public enum AuthorizationRequirement: Hashable, Sendable {
        case none
        case whenInUse
        /// A page has no "always": the browser's one permission is when in use.
        case always
    }

    /// Why a session's service may not be available.
    public struct Diagnostic: Sendable {
        public let authorizationDenied: Bool
        public let authorizationDeniedGlobally: Bool
        public let authorizationRestricted: Bool
        public let insufficientlyInUse: Bool
        public let fullAccuracyDenied: Bool
        public let alwaysAuthorizationDenied: Bool
        public let authorizationRequestInProgress: Bool
        public let serviceSessionRequired: Bool

        init(requirement: AuthorizationRequirement) {
            let state = CLSessionState.current
            authorizationDenied = state.denied || state.deniedGlobally
            authorizationDeniedGlobally = state.deniedGlobally
            authorizationRestricted = false
            insufficientlyInUse = false
            fullAccuracyDenied = false
            alwaysAuthorizationDenied = requirement == .always && CLLocationManager.status == .authorizedWhenInUse
            authorizationRequestInProgress = requirement != .none && state.inProgress && !state.deniedGlobally
            serviceSessionRequired = false
        }
    }

    /// The session's diagnostics: the state now, then each change, until the session ends.
    public struct Diagnostics: AsyncSequence, Sendable {
        public typealias Element = Diagnostic
        public typealias AsyncIterator = Iterator
        let stream: AsyncStream<Diagnostic>

        public struct Iterator: AsyncIteratorProtocol {
            public typealias Element = Diagnostic
            var base: AsyncStream<Diagnostic>.Iterator
            public mutating func next() async -> Diagnostic? { await base.next() }
        }

        public func makeAsyncIterator() -> Iterator { Iterator(base: stream.makeAsyncIterator()) }
    }

    nonisolated(unsafe) static var live: [CLSessionBox] = []

    let requirement: AuthorizationRequirement
    private let stream: AsyncStream<Diagnostic>
    private let continuation: AsyncStream<Diagnostic>.Continuation
    private lazy var box = CLSessionBox(self)

    public convenience init(authorization: AuthorizationRequirement) {
        self.init(authorization: authorization, fullAccuracyPurposeKey: "")
    }

    /// The browser gives a page full accuracy once it is allowed, so the purpose key is unused.
    public init(authorization: AuthorizationRequirement, fullAccuracyPurposeKey: String) {
        requirement = authorization
        let (stream, continuation) = AsyncStream.makeStream(of: Diagnostic.self, bufferingPolicy: .bufferingNewest(1))
        self.stream = stream
        self.continuation = continuation
        continuation.yield(Diagnostic(requirement: authorization))
        Self.live.removeAll { $0.session == nil }
        Self.live.append(box)
        if authorization != .none { CLLocationManager.requestBrowserAuthorization() }
    }

    deinit { continuation.finish() }

    public var diagnostics: Diagnostics { Diagnostics(stream: stream) }

    public func invalidate() {
        continuation.finish()
        Self.live.removeAll { $0.session == nil || $0.session === self }
    }

    func authorizationChanged() { continuation.yield(Diagnostic(requirement: requirement)) }
}

final class CLSessionBox: @unchecked Sendable {
    weak var session: CLServiceSession?
    init(_ session: CLServiceSession) { self.session = session }
}

/// Keeps a background location session open; a page has no background, so it only reports.
public final class CLBackgroundActivitySession: @unchecked Sendable {
    public struct Diagnostic: Sendable {
        public let authorizationDenied: Bool
        public let authorizationDeniedGlobally: Bool
        public let authorizationRestricted: Bool
        public let insufficientlyInUse: Bool
        public let serviceSessionRequired: Bool
        public let authorizationRequestInProgress: Bool

        init() {
            let state = CLSessionState.current
            authorizationDenied = state.denied || state.deniedGlobally
            authorizationDeniedGlobally = state.deniedGlobally
            authorizationRestricted = false
            insufficientlyInUse = false
            serviceSessionRequired = false
            authorizationRequestInProgress = state.inProgress && !state.deniedGlobally
        }
    }

    public struct Diagnostics: AsyncSequence, Sendable {
        public typealias Element = Diagnostic
        public typealias AsyncIterator = Iterator
        let stream: AsyncStream<Diagnostic>

        public struct Iterator: AsyncIteratorProtocol {
            public typealias Element = Diagnostic
            var base: AsyncStream<Diagnostic>.Iterator
            public mutating func next() async -> Diagnostic? { await base.next() }
        }

        public func makeAsyncIterator() -> Iterator { Iterator(base: stream.makeAsyncIterator()) }
    }

    private let stream: AsyncStream<Diagnostic>
    private let continuation: AsyncStream<Diagnostic>.Continuation

    public init() {
        let (stream, continuation) = AsyncStream.makeStream(of: Diagnostic.self)
        self.stream = stream
        self.continuation = continuation
        continuation.yield(Diagnostic())
    }

    deinit { continuation.finish() }

    public var diagnostics: Diagnostics { Diagnostics(stream: stream) }

    public func invalidate() { continuation.finish() }
}

// MARK: - Location pushes

public let CLLocationPushServiceErrorDomain = "CLLocationPushServiceErrorDomain"

/// Why location pushes can't start: a page has no push extension, so always `unsupportedPlatform`.
public struct CLLocationPushServiceError: CustomNSError, Hashable, Sendable {
    public enum Code: Int, Sendable {
        case unknown = 0
        case missingPushExtension = 1
        case missingPushServerEnvironment = 2
        case missingEntitlement = 3
        case unsupportedPlatform = 4
    }

    public let code: Code
    public init(_ code: Code) { self.code = code }

    public static var errorDomain: String { CLLocationPushServiceErrorDomain }
    public var errorCode: Int { code.rawValue }

    public static var unknown: Code { .unknown }
    public static var missingPushExtension: Code { .missingPushExtension }
    public static var missingPushServerEnvironment: Code { .missingPushServerEnvironment }
    public static var missingEntitlement: Code { .missingEntitlement }
    public static var unsupportedPlatform: Code { .unsupportedPlatform }
}

/// The app extension that wakes for a location push. A page has no extensions and never
/// receives location pushes, so nothing calls these; an app's extension type compiles and its
/// methods can be called directly.
///
/// As on iOS, an extension implements either form of the payload method: each one's default
/// calls the other.
public protocol CLLocationPushServiceExtension: AnyObject {
    /// Handles a location push's payload, calling `completion` when done.
    func didReceiveLocationPushPayload(_ payload: [String: Any], completion: @escaping () -> Void)
    /// Handles a location push's payload and returns when done.
    func didReceiveLocationPushPayload(_ payload: [String: Any]) async
    /// Called just before the system ends the extension.
    func serviceExtensionWillTerminate()
}

extension CLLocationPushServiceExtension {
    public func serviceExtensionWillTerminate() {}

    public func didReceiveLocationPushPayload(_ payload: [String: Any]) async {
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            didReceiveLocationPushPayload(payload) { done.resume() }
        }
    }

    public func didReceiveLocationPushPayload(_ payload: [String: Any], completion: @escaping () -> Void) {
        // The async form is called through a closure made here, outside the task, so the task
        // captures no generic Self (whose metatype isn't Sendable).
        let receive: () async -> Void = { await self.didReceiveLocationPushPayload(payload) }
        nonisolated(unsafe) let run = receive
        nonisolated(unsafe) let completion = completion
        Task {
            await run()
            completion()
        }
    }
}
