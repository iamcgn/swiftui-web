// Sentry's event values (sentry-cocoa 8, under the Swift names it imports with): the event, its
// breadcrumbs, user, message, exceptions, threads and frames, the level and the identifier, each
// with the `serialize()` that turns it into the JSON Sentry's ingestion takes.
@_exported import WebFoundation

/// How severe an event or breadcrumb is.
public enum SentryLevel: UInt, Sendable, CustomStringConvertible {
    case none = 0, debug, info, warning, error, fatal

    public var description: String {
        switch self {
        case .none: "none"
        case .debug: "debug"
        case .info: "info"
        case .warning: "warning"
        case .error: "error"
        case .fatal: "fatal"
        }
    }
}

/// An event's 32-hex-digit identifier.
open class SentryId: NSObject, @unchecked Sendable {
    /// The identifier made of zeros: what a capture answers when nothing was sent.
    public static let empty = SentryId(uuidString: "00000000-0000-0000-0000-000000000000")
    /// The identifier as Sentry writes it: 32 lowercase hex digits, no dashes.
    public let sentryIdString: String

    public override convenience init() { self.init(uuid: UUID()) }
    public init(uuid: UUID) {
        sentryIdString = uuid.uuidString.replacingOccurrences(of: "-", with: "").lowercased()
    }
    /// From a UUID string, with or without dashes; one that isn't 32 hex digits is the empty id.
    public init(uuidString: String) {
        let hex = uuidString.replacingOccurrences(of: "-", with: "").lowercased()
        sentryIdString = hex.count == 32 && hex.allSatisfy(\.isHexDigit) ? hex : String(repeating: "0", count: 32)
    }
    open override var description: String { sentryIdString }
    open override func isEqual(_ object: Any?) -> Bool { (object as? SentryId)?.sentryIdString == sentryIdString }
    open override var hash: Int { sentryIdString.hashValue }
}

/// A message, as written and as formatted.
open class SentryMessage: NSObject, @unchecked Sendable {
    public let formatted: String
    open var message: String?
    open var params: [String]?
    public init(formatted: String) { self.formatted = formatted }
    open func serialize() -> [String: Any] {
        var out: [String: Any] = ["formatted": formatted]
        if let message { out["message"] = message }
        if let params { out["params"] = params }
        return out
    }
}

/// Who was using the app.
open class User: NSObject, @unchecked Sendable {
    open var userId: String?
    open var email: String?
    open var username: String?
    open var ipAddress: String?
    open var segment: String?
    open var name: String?
    open var data: [String: Any]?
    public override init() {}
    public init(userId: String) { self.userId = userId }
    open func serialize() -> [String: Any] {
        var out: [String: Any] = [:]
        if let userId { out["id"] = userId }
        if let email { out["email"] = email }
        if let username { out["username"] = username }
        if let ipAddress { out["ip_address"] = ipAddress }
        if let segment { out["segment"] = segment }
        if let name { out["name"] = name }
        if let data { out["data"] = data }
        return out
    }
}

/// A record of something that happened before an event.
open class Breadcrumb: NSObject, @unchecked Sendable {
    open var level: SentryLevel
    open var category: String
    open var timestamp: Date?
    open var type: String?
    open var message: String?
    open var origin: String?
    open var data: [String: Any]?
    public override convenience init() { self.init(level: .info, category: "default") }
    public init(level: SentryLevel, category: String) {
        self.level = level
        self.category = category
        timestamp = Date()
    }
    /// Sets one value of the breadcrumb's data, or removes it when the value is nil.
    open func setData(value: Any?, key: String) {
        var data = self.data ?? [:]
        data[key] = value
        self.data = data.isEmpty ? nil : data
    }
    open func serialize() -> [String: Any] {
        var out: [String: Any] = ["level": level.description, "category": category]
        if let timestamp { out["timestamp"] = sentryTimestamp(timestamp) }
        if let type { out["type"] = type }
        if let message { out["message"] = message }
        if let origin { out["origin"] = origin }
        if let data { out["data"] = data }
        return out
    }
}

/// One line of a stack trace.
open class Frame: NSObject, @unchecked Sendable {
    open var symbolAddress: String?
    open var fileName: String?
    open var function: String?
    open var module: String?
    open var package: String?
    open var imageAddress: String?
    open var platform: String?
    open var instructionAddress: String?
    open var lineNumber: NSNumber?
    open var columnNumber: NSNumber?
    open var contextLine: String?
    open var inApp: NSNumber?
    open var stackStart: NSNumber?
    public override init() {}
    open func serialize() -> [String: Any] {
        var out: [String: Any] = [:]
        if let function { out["function"] = function }
        if let fileName { out["filename"] = fileName }
        if let module { out["module"] = module }
        if let package { out["package"] = package }
        if let instructionAddress { out["instruction_addr"] = instructionAddress }
        if let symbolAddress { out["symbol_addr"] = symbolAddress }
        if let imageAddress { out["image_addr"] = imageAddress }
        if let platform { out["platform"] = platform }
        if let lineNumber { out["lineno"] = lineNumber.intValue }
        if let columnNumber { out["colno"] = columnNumber.intValue }
        if let contextLine { out["context_line"] = contextLine }
        if let inApp { out["in_app"] = inApp.boolValue }
        return out
    }
}

/// A stack trace, its innermost frame last, as Sentry orders them.
open class SentryStacktrace: NSObject, @unchecked Sendable {
    open var frames: [Frame]
    open var registers: [String: String]
    open var snapshot: NSNumber?
    public init(frames: [Frame], registers: [String: String]) {
        self.frames = frames
        self.registers = registers
    }
    open func serialize() -> [String: Any] {
        var out: [String: Any] = ["frames": frames.map { $0.serialize() }]
        if !registers.isEmpty { out["registers"] = registers }
        if let snapshot { out["snapshot"] = snapshot.boolValue }
        return out
    }
}

/// A thread at the time of an event.
open class SentryThread: NSObject, @unchecked Sendable {
    open var threadId: NSNumber
    open var name: String?
    open var stacktrace: SentryStacktrace?
    open var crashed: NSNumber?
    open var current: NSNumber?
    open var isMain: NSNumber?
    public init(threadId: NSNumber) { self.threadId = threadId }
    open func serialize() -> [String: Any] {
        var out: [String: Any] = ["id": threadId.intValue]
        if let name { out["name"] = name }
        if let stacktrace { out["stacktrace"] = stacktrace.serialize() }
        if let crashed { out["crashed"] = crashed.boolValue }
        if let current { out["current"] = current.boolValue }
        if let isMain { out["main"] = isMain.boolValue }
        return out
    }
}

/// How an exception was caught.
open class Mechanism: NSObject, @unchecked Sendable {
    open var type: String
    open var desc: String?
    open var data: [String: Any]?
    open var handled: NSNumber?
    open var synthetic: NSNumber?
    open var helpLink: String?
    public init(type: String) { self.type = type }
    open func serialize() -> [String: Any] {
        var out: [String: Any] = ["type": type]
        if let desc { out["description"] = desc }
        if let data { out["data"] = data }
        if let handled { out["handled"] = handled.boolValue }
        if let synthetic { out["synthetic"] = synthetic.boolValue }
        if let helpLink { out["help_link"] = helpLink }
        return out
    }
}

/// An error or exception in an event.
open class Exception: NSObject, @unchecked Sendable {
    open var value: String
    open var type: String
    open var mechanism: Mechanism?
    open var module: String?
    open var threadId: NSNumber?
    open var stacktrace: SentryStacktrace?
    public init(value: String, type: String) {
        self.value = value
        self.type = type
    }
    open func serialize() -> [String: Any] {
        var out: [String: Any] = ["value": value, "type": type]
        if let mechanism { out["mechanism"] = mechanism.serialize() }
        if let module { out["module"] = module }
        if let threadId { out["thread_id"] = threadId.intValue }
        if let stacktrace { out["stacktrace"] = stacktrace.serialize() }
        return out
    }
}

/// A file sent with an event.
open class Attachment: NSObject, @unchecked Sendable {
    public let data: Data?
    public let path: String?
    public let filename: String
    public let contentType: String?
    public init(data: Data, filename: String, contentType: String? = nil) {
        self.data = data
        path = nil
        self.filename = filename
        self.contentType = contentType
    }
    public init(path: String, filename: String? = nil, contentType: String? = nil) {
        data = nil
        self.path = path
        self.filename = filename ?? URL(fileURLWithPath: path).lastPathComponent
        self.contentType = contentType
    }
}

/// Something to report: an error, a message or a crash, with its context.
open class Event: NSObject, @unchecked Sendable {
    open var eventId = SentryId()
    open var message: SentryMessage?
    open var error: Error?
    open var timestamp: Date? = Date()
    open var startTimestamp: Date?
    open var level: SentryLevel
    open var platform = "cocoa"
    open var logger: String?
    open var serverName: String?
    open var releaseName: String?
    open var dist: String?
    open var environment: String?
    open var transaction: String?
    open var type: String?
    open var tags: [String: String]?
    open var extra: [String: Any]?
    open var sdk: [String: Any]?
    open var modules: [String: String]?
    open var fingerprint: [String]?
    open var user: User?
    open var context: [String: [String: Any]]?
    open var threads: [SentryThread]?
    open var exceptions: [Exception]?
    open var stacktrace: SentryStacktrace?
    open var breadcrumbs: [Breadcrumb]?
    open var request: SentryRequest?

    public override convenience init() { self.init(level: .none) }
    public init(level: SentryLevel) { self.level = level }
    /// An event for an error: one exception named after the error's type and domain.
    public convenience init(error: Error) {
        self.init(level: .error)
        self.error = error
        // The web doesn't always bridge errors to NSError, so an error that isn't one is named by its
        // type, as Swift's own bridging would name its domain. Casting through Any keeps the check
        // where a Foundation does bridge (the cast would otherwise warn that it always succeeds).
        #if os(WASI)
        let domain: String, code: Int
        if let ns = (error as Any) as? NSError { (domain, code) = (ns.domain, ns.code) } else { (domain, code) = (String(reflecting: Swift.type(of: error)), 1) }
        #else
        let ns = error as NSError
        let (domain, code) = (ns.domain, ns.code)
        #endif
        let exception = Exception(value: "Code: \(code)", type: domain)
        exception.mechanism = Mechanism(type: "NSError")
        exceptions = [exception]
        message = SentryMessage(formatted: String(describing: error))
    }

    open func serialize() -> [String: Any] {
        var out: [String: Any] = ["event_id": eventId.sentryIdString, "platform": platform]
        if let timestamp { out["timestamp"] = sentryTimestamp(timestamp) }
        if let startTimestamp { out["start_timestamp"] = sentryTimestamp(startTimestamp) }
        if level != .none { out["level"] = level.description }
        if let message { out["message"] = message.serialize() }
        if let logger { out["logger"] = logger }
        if let serverName { out["server_name"] = serverName }
        if let releaseName { out["release"] = releaseName }
        if let dist { out["dist"] = dist }
        if let environment { out["environment"] = environment }
        if let transaction { out["transaction"] = transaction }
        if let type { out["type"] = type }
        if let tags, !tags.isEmpty { out["tags"] = tags }
        if let extra, !extra.isEmpty { out["extra"] = extra }
        if let sdk { out["sdk"] = sdk }
        if let modules { out["modules"] = modules }
        if let fingerprint { out["fingerprint"] = fingerprint }
        if let user { out["user"] = user.serialize() }
        if let context, !context.isEmpty { out["contexts"] = context }
        if let threads { out["threads"] = ["values": threads.map { $0.serialize() }] }
        if let exceptions { out["exception"] = ["values": exceptions.map { $0.serialize() }] }
        if let stacktrace { out["stacktrace"] = stacktrace.serialize() }
        if let breadcrumbs, !breadcrumbs.isEmpty { out["breadcrumbs"] = breadcrumbs.map { $0.serialize() } }
        if let request { out["request"] = request.serialize() }
        return out
    }
}

/// The HTTP request an event happened during, as Sentry's `request` interface takes it.
open class SentryRequest: NSObject, @unchecked Sendable {
    open var bodySize: NSNumber?
    open var cookies: String?
    open var headers: [String: String]?
    open var fragment: String?
    open var method: String?
    open var queryString: String?
    open var url: String?
    public override init() {}
    open func serialize() -> [String: Any] {
        var out: [String: Any] = [:]
        if let bodySize, bodySize.intValue != 0 { out["body_size"] = bodySize }
        if let cookies { out["cookies"] = cookies }
        if let headers { out["headers"] = headers }
        if let fragment { out["fragment"] = fragment }
        if let method { out["method"] = method }
        if let queryString { out["query_string"] = queryString }
        if let url { out["url"] = url }
        return out
    }
}

/// Seconds since 1970, as Sentry's JSON takes a time.
func sentryTimestamp(_ date: Date) -> Double { date.timeIntervalSince1970 }
