// Sentry on the web (decision 0029): sentry-cocoa's `SentrySDK` over the page's fetch. A capture
// takes on the current scope and the options' release and environment, passes `beforeSend` and
// the sample rate, and goes to the DSN's envelope endpoint as one envelope, as Sentry's own SDKs
// send it (authenticated in the query, so the browser sends it without a preflight; Sentry's
// ingestion answers pages). What a page can't watch, crash signals and app hangs, isn't watched:
// `pauseAppHangTracking` and its pair only keep their state.
@_exported import WebFoundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Hands an envelope request to the network. Tests put one in its place; nothing they run reaches
/// a real Sentry project.
package protocol _SentryTransport: Sendable {
    func send(_ request: URLRequest)
}

struct URLSessionSentryTransport: _SentryTransport {
    func send(_ request: URLRequest) {
        URLSession.shared.dataTask(with: request) { _, _, _ in }.resume()
    }
}

/// The SDK's entry points.
open class SentrySDK: NSObject {
    private final class Hub: @unchecked Sendable {
        let lock = NSLock()
        var options: Options?
        var scope = Scope()
        var appHangTrackingPaused = false
        var transport: any _SentryTransport = URLSessionSentryTransport()
    }
    private static let hub = Hub()

    /// What sends envelopes: the page's fetch, or a test's stand-in.
    package static var _transport: any _SentryTransport {
        get { hub.lock.withLock { hub.transport } }
        set { hub.lock.withLock { hub.transport = newValue } }
    }

    /// Whether the SDK was started with options that send events.
    public static var isEnabled: Bool { hub.lock.withLock { hub.options.map { $0.enabled && $0.parsedDsn != nil } ?? false } }
    /// A page keeps no record of the last run, so it never crashed.
    public static var crashedLastRun: Bool { false }
    public static var detectedStartUpCrash: Bool { false }

    public static func start(options: Options) {
        let scope = options.initialScope(Scope(maxBreadcrumbs: Int(options.maxBreadcrumbs)))
        hub.lock.withLock {
            hub.options = options
            hub.scope = scope
        }
        if options.debug { print("[Sentry] started, sending to \(options.parsedDsn?.envelopeEndpoint.absoluteString ?? "nowhere")") }
    }

    public static func start(configureOptions: (Options) -> Void) {
        let options = Options()
        configureOptions(options)
        start(options: options)
    }

    @discardableResult public static func capture(event: Event) -> SentryId { send(event, scope: nil) }
    @discardableResult public static func capture(event: Event, scope: Scope) -> SentryId { send(event, scope: scope) }
    @discardableResult public static func capture(event: Event, block: (Scope) -> Void) -> SentryId {
        send(event, scope: withLocalScope(block))
    }

    @discardableResult public static func capture(error: Error) -> SentryId { send(Event(error: error), scope: nil) }
    @discardableResult public static func capture(error: Error, scope: Scope) -> SentryId { send(Event(error: error), scope: scope) }
    @discardableResult public static func capture(error: Error, block: (Scope) -> Void) -> SentryId {
        send(Event(error: error), scope: withLocalScope(block))
    }

    @discardableResult public static func capture(message: String) -> SentryId { send(messageEvent(message), scope: nil) }
    @discardableResult public static func capture(message: String, scope: Scope) -> SentryId { send(messageEvent(message), scope: scope) }
    @discardableResult public static func capture(message: String, block: (Scope) -> Void) -> SentryId {
        send(messageEvent(message), scope: withLocalScope(block))
    }

    public static func addBreadcrumb(_ crumb: Breadcrumb) {
        let (options, scope) = hub.lock.withLock { (hub.options, hub.scope) }
        guard let options, options.enabled else { return }
        guard let kept = options.beforeBreadcrumb.map({ $0(crumb) }) ?? crumb else { return }
        scope.addBreadcrumb(kept)
    }

    public static func configureScope(_ callback: (Scope) -> Void) {
        callback(hub.lock.withLock { hub.scope })
    }

    public static func setUser(_ user: User?) { configureScope { $0.setUser(user) } }

    public static func pauseAppHangTracking() { hub.lock.withLock { hub.appHangTrackingPaused = true } }
    public static func resumeAppHangTracking() { hub.lock.withLock { hub.appHangTrackingPaused = false } }
    /// Whether app hang tracking is paused (it watches nothing on a page either way).
    package static var _appHangTrackingPaused: Bool { hub.lock.withLock { hub.appHangTrackingPaused } }

    public static func startSession() {}
    public static func endSession() {}
    public static func reportFullyDisplayed() {}
    /// Sends are handed to fetch as they're captured, so there is nothing left to wait for.
    public static func flush(timeout: TimeInterval) {}
    /// Stops sending: later captures go nowhere until the SDK is started again.
    public static func close() { hub.lock.withLock { hub.options = nil; hub.scope = Scope() } }
    /// Stops the app, as Sentry's test crash does.
    public static func crash() -> Never { fatalError("SentrySDK.crash()") }

    private static func messageEvent(_ message: String) -> Event {
        let event = Event(level: .info)
        event.message = SentryMessage(formatted: message)
        return event
    }

    private static func withLocalScope(_ block: (Scope) -> Void) -> Scope {
        let local = Scope(scope: hub.lock.withLock { hub.scope })
        block(local)
        return local
    }

    private static func send(_ event: Event, scope given: Scope?) -> SentryId {
        let (options, current, transport) = hub.lock.withLock { (hub.options, hub.scope, hub.transport) }
        guard let options, options.enabled, let dsn = options.parsedDsn else { return .empty }
        if let rate = options.sampleRate?.doubleValue, rate < 1, Double.random(in: 0..<1) >= rate { return .empty }
        let scope = given ?? current
        if event.releaseName == nil { event.releaseName = options.releaseName }
        if event.dist == nil { event.dist = options.dist }
        scope.apply(to: event, maxBreadcrumbs: Int(options.maxBreadcrumbs))
        if event.environment == nil { event.environment = options.environment }
        event.sdk = event.sdk ?? ["name": SentryEnvelope.sdkName, "version": SentryEnvelope.sdkVersion]
        guard let kept = options.beforeSend.map({ $0(event) }) ?? event else { return .empty }
        guard let request = SentryEnvelope.request(for: kept, attachments: scope.attachments, dsn: dsn) else { return .empty }
        transport.send(request)
        if options.debug { print("[Sentry] sent event \(kept.eventId.sentryIdString)") }
        return kept.eventId
    }
}

/// An event as the envelope Sentry's ingestion takes.
enum SentryEnvelope {
    static let sdkName = "sentry.cocoa.swiftuiweb"
    static let sdkVersion = "8.0.0"

    static func request(for event: Event, attachments: [Attachment], dsn: SentryDsn) -> URLRequest? {
        guard JSONSerialization.isValidJSONObject(event.serialize()),
              let payload = try? JSONSerialization.data(withJSONObject: event.serialize()) else { return nil }
        let header: [String: Any] = ["event_id": event.eventId.sentryIdString,
                                     "sent_at": ISO8601DateFormatter().string(from: Date()),
                                     "sdk": ["name": sdkName, "version": sdkVersion]]
        guard let headerData = try? JSONSerialization.data(withJSONObject: header) else { return nil }
        var body = headerData
        body.append(0x0A)
        body.append(item(type: "event", payload: payload, extra: ["content_type": "application/json"]))
        for attachment in attachments {
            guard let data = attachment.data ?? attachment.path.flatMap({ FileManager.default.contents(atPath: $0) }) else { continue }
            var extra: [String: Any] = ["filename": attachment.filename, "attachment_type": "event.attachment"]
            if let contentType = attachment.contentType { extra["content_type"] = contentType }
            body.append(item(type: "attachment", payload: data, extra: extra))
        }
        var components = URLComponents(url: dsn.envelopeEndpoint, resolvingAgainstBaseURL: false)
        components?.queryItems = [URLQueryItem(name: "sentry_key", value: dsn.publicKey),
                                  URLQueryItem(name: "sentry_version", value: "7"),
                                  URLQueryItem(name: "sentry_client", value: "\(sdkName)/\(sdkVersion)")]
        guard let url = components?.url else { return nil }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("text/plain;charset=UTF-8", forHTTPHeaderField: "Content-Type")
        request.httpBody = body
        return request
    }

    private static func item(type: String, payload: Data, extra: [String: Any]) -> Data {
        var header = extra
        header["type"] = type
        header["length"] = payload.count
        var out = (try? JSONSerialization.data(withJSONObject: header)) ?? Data()
        out.append(0x0A)
        out.append(payload)
        out.append(0x0A)
        return out
    }
}
