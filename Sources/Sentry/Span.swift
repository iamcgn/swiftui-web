// Sentry's span (sentry-cocoa 8's `SentrySpan` protocol, imported as `Span`): one timed operation
// of a trace. The web records no performance traces, so nothing here makes or sends a span; the
// types exist for what an app's options and callbacks name (`beforeSendSpan`).
@_exported import WebFoundation

/// A span's 16-hex-digit identifier.
open class SpanId: NSObject, @unchecked Sendable {
    /// The identifier made of zeros.
    public static let empty = SpanId(value: String(repeating: "0", count: 16))
    /// The identifier as Sentry writes it: 16 lowercase hex digits.
    public let sentrySpanIdString: String

    public override convenience init() {
        self.init(value: String(UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased().prefix(16)))
    }
    /// From 16 hex digits; anything else is the empty id.
    public init(value: String) {
        let hex = value.lowercased()
        sentrySpanIdString = hex.count == 16 && hex.allSatisfy(\.isHexDigit) ? hex : String(repeating: "0", count: 16)
    }
    open override var description: String { sentrySpanIdString }
    open override func isEqual(_ object: Any?) -> Bool { (object as? SpanId)?.sentrySpanIdString == sentrySpanIdString }
    open override var hash: Int { sentrySpanIdString.hashValue }
}

/// How a span ended.
public enum SentrySpanStatus: UInt, Sendable {
    case undefined = 0, ok, deadlineExceeded, unauthenticated, permissionDenied, notFound,
         resourceExhausted, invalidArgument, unimplemented, unavailable, internalError, unknownError,
         cancelled, alreadyExists, failedPrecondition, aborted, outOfRange, dataLoss
}

/// One timed operation of a trace.
public protocol Span: AnyObject {
    var traceId: SentryId { get }
    var spanId: SpanId { get }
    var parentSpanId: SpanId? { get }
    var operation: String { get set }
    var origin: String { get set }
    var spanDescription: String? { get set }
    var status: SentrySpanStatus { get set }
    var startTimestamp: Date? { get set }
    var timestamp: Date? { get set }
    var isFinished: Bool { get }
    var data: [String: Any] { get }
    var tags: [String: String] { get }

    func setData(value: Any?, key: String)
    func removeData(key: String)
    func setTag(value: String, key: String)
    func removeTag(key: String)
    func startChild(operation: String, description: String?) -> any Span
    func finish()
    func finish(status: SentrySpanStatus)
    func serialize() -> [String: Any]
}

extension Span {
    public func startChild(operation: String) -> any Span { startChild(operation: operation, description: nil) }
}
