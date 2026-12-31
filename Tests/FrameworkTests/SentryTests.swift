// Sentry's web version (decision 0029): what a capture sends, checked against a stand-in transport
// that keeps each request instead of sending it, so nothing here reaches any Sentry project. The
// DSNs use the `.invalid` domain, which never resolves, should one ever leave the process.
import Testing
import Sentry
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

private final class KeptRequests: _SentryTransport, @unchecked Sendable {
    private let lock = NSLock()
    private var kept: [URLRequest] = []
    func send(_ request: URLRequest) { lock.withLock { kept.append(request) } }
    var requests: [URLRequest] { lock.withLock { kept } }
}

/// An envelope's lines: its header, then each item's header and payload.
private func lines(_ request: URLRequest) -> [[String: Any]] {
    let body = request.httpBody ?? Data()
    return body.split(separator: 0x0A).compactMap { try? JSONSerialization.jsonObject(with: Data($0)) as? [String: Any] }
}

@Suite(.serialized) struct SentryTests {
    private func started(_ configure: (Options) -> Void = { _ in }) -> KeptRequests {
        let transport = KeptRequests()
        SentrySDK._transport = transport
        SentrySDK.start { options in
            options.dsn = "https://abc123@o1.ingest.sentry.invalid/42"
            options.releaseName = "dime@1.0"
            configure(options)
        }
        return transport
    }

    @Test func dsnsGiveTheEnvelopeEndpoint() {
        #expect(SentryDsn("https://key@o1.ingest.sentry.invalid/42")?.envelopeEndpoint.absoluteString == "https://o1.ingest.sentry.invalid/api/42/envelope/")
        #expect(SentryDsn("http://key:secret@self.invalid:9000/sentry/7")?.envelopeEndpoint.absoluteString == "http://self.invalid:9000/sentry/api/7/envelope/")
        #expect(SentryDsn("http://key:secret@self.invalid:9000/sentry/7")?.publicKey == "key")
        #expect(SentryDsn("https://o1.ingest.sentry.invalid/42") == nil && SentryDsn("not a dsn") == nil)
    }

    @Test func aMessageGoesOutAsOneEnvelopeWithTheScope() throws {
        let transport = started { options in
            options.environment = "staging"
            options.initialScope = { scope in
                scope.setTag(value: "pro", key: "plan")
                return scope
            }
        }
        defer { SentrySDK.close() }
        SentrySDK.configureScope { scope in
            scope.setUser(User(userId: "u-1"))
            scope.setExtra(value: 3, key: "accounts")
        }
        SentrySDK.addBreadcrumb(Breadcrumb(level: .info, category: "navigation"))
        let id = SentrySDK.capture(message: "Budget recalculated")
        #expect(id != SentryId.empty)

        let request = try #require(transport.requests.first)
        #expect(transport.requests.count == 1 && request.httpMethod == "POST")
        let url = try #require(request.url?.absoluteString)
        #expect(url.hasPrefix("https://o1.ingest.sentry.invalid/api/42/envelope/?") && url.contains("sentry_key=abc123") && url.contains("sentry_version=7"))
        let parts = lines(request)
        #expect(parts.count == 3)
        #expect(parts[0]["event_id"] as? String == id.sentryIdString)
        #expect(parts[1]["type"] as? String == "event")
        let event = parts[2]
        #expect((event["message"] as? [String: Any])?["formatted"] as? String == "Budget recalculated")
        #expect(event["level"] as? String == "info" && event["environment"] as? String == "staging" && event["release"] as? String == "dime@1.0")
        #expect(event["tags"] as? [String: String] == ["plan": "pro"])
        #expect((event["user"] as? [String: Any])?["id"] as? String == "u-1")
        #expect((event["extra"] as? [String: Any])?["accounts"] as? Int == 3)
        #expect((event["breadcrumbs"] as? [[String: Any]])?.first?["category"] as? String == "navigation")
    }

    @Test func beforeSendCanChangeOrDropEvents() {
        let transport = started { options in
            options.beforeSend = { event in
                guard event.message?.formatted != "drop me" else { return nil }
                event.tags = ["scrubbed": "yes"]
                return event
            }
        }
        defer { SentrySDK.close() }
        #expect(SentrySDK.capture(message: "drop me") == SentryId.empty)
        #expect(transport.requests.isEmpty)
        SentrySDK.capture(message: "keep me")
        #expect(transport.requests.count == 1)
        #expect(lines(transport.requests[0]).last?["tags"] as? [String: String] == ["scrubbed": "yes"])
    }

    @Test func errorsBecomeExceptionsAndLocalScopesStayLocal() throws {
        struct SyncFailure: Error {}
        let transport = started()
        defer { SentrySDK.close() }
        SentrySDK.capture(error: SyncFailure()) { scope in scope.setTag(value: "sync", key: "area") }
        SentrySDK.capture(message: "after")
        #expect(transport.requests.count == 2)
        let first = try #require(lines(transport.requests[0]).last)
        let values = (first["exception"] as? [String: Any])?["values"] as? [[String: Any]]
        #expect(values?.count == 1 && first["level"] as? String == "error")
        #expect(first["tags"] as? [String: String] == ["area": "sync"])
        #expect(lines(transport.requests[1]).last?["tags"] == nil)
    }

    @Test func anEventCarriesItsRequestAndScopePersistenceIsStored() {
        let request = SentryRequest()
        request.url = "https://example.invalid/forecast"
        request.method = "GET"
        request.headers = ["Accept": "application/json"]
        request.queryString = "lat=1"
        let event = Event(level: .error)
        event.request = request
        let sent = event.serialize()["request"] as? [String: Any]
        #expect(sent?["url"] as? String == "https://example.invalid/forecast")
        #expect(sent?["method"] as? String == "GET")
        #expect(sent?["query_string"] as? String == "lat=1")
        #expect((sent?["headers"] as? [String: String])?["Accept"] == "application/json")
        #expect(Event(level: .info).serialize()["request"] == nil)
        let options = Options()
        #expect(options.enableScopePersistence)
        options.enableScopePersistence = false
        #expect(!options.enableScopePersistence)
    }

    @Test func aBreadcrumbsDataIsSetAndRemovedByKey() {
        let crumb = Breadcrumb(level: .info, category: "integrity")
        crumb.setData(value: 3, key: "rows")
        crumb.setData(value: "ok", key: "state")
        #expect(crumb.data?["rows"] as? Int == 3)
        crumb.setData(value: nil, key: "rows")
        #expect(crumb.data?["rows"] == nil)
        #expect((crumb.serialize()["data"] as? [String: Any])?["state"] as? String == "ok")
        crumb.setData(value: nil, key: "state")
        #expect(crumb.data == nil)
    }

    /// Dime turns screenshots off per event and OscarWeather filters spans; both callbacks are only
    /// stored, since the web takes no screenshots and records no spans.
    @Test func screenshotAndSpanCallbacksAreStored() {
        let options = Options()
        options.beforeCaptureScreenshot = { _ in false }
        options.beforeCaptureViewHierarchy = { event in event.level == .fatal }
        options.beforeSendSpan = { span in span.operation == "ui.load" ? nil : span }
        #expect(options.beforeCaptureScreenshot?(Event(level: .error)) == false)
        #expect(options.beforeCaptureViewHierarchy?(Event(level: .fatal)) == true)
        let span = KeptSpan(operation: "http.client")
        #expect(options.beforeSendSpan?(span) === span)
        #expect(options.beforeSendSpan?(KeptSpan(operation: "ui.load")) == nil)
        #expect(SpanId(value: "0123456789ABCDEF").sentrySpanIdString == "0123456789abcdef")
        #expect(SpanId(value: "nope") == SpanId.empty)
        #expect(SpanId().sentrySpanIdString.count == 16)
    }

    @Test func breadcrumbsAreFilteredAndCapped() throws {
        let transport = started { options in
            options.maxBreadcrumbs = 2
            options.beforeBreadcrumb = { crumb in crumb.category == "secret" ? nil : crumb }
        }
        defer { SentrySDK.close() }
        for category in ["a", "secret", "b", "c"] { SentrySDK.addBreadcrumb(Breadcrumb(level: .debug, category: category)) }
        SentrySDK.capture(message: "m")
        let crumbs = try #require(lines(transport.requests[0]).last?["breadcrumbs"] as? [[String: Any]])
        #expect(crumbs.compactMap { $0["category"] as? String } == ["b", "c"])
    }

    @Test func sessionReplaySettingsAreKept() {
        let options = Options()
        options.sessionReplay.sessionSampleRate = 0
        options.sessionReplay.onErrorSampleRate = 0.5
        #expect(options.sessionReplay.onErrorSampleRate == 0.5)
        #expect(options.sessionReplay.maskAllText)
    }

    @Test func withoutADsnNothingIsSent() {
        let transport = KeptRequests()
        SentrySDK._transport = transport
        SentrySDK.start { _ in }
        defer { SentrySDK.close() }
        #expect(!SentrySDK.isEnabled)
        #expect(SentrySDK.capture(message: "nowhere") == SentryId.empty && transport.requests.isEmpty)
        SentrySDK.pauseAppHangTracking()
        #expect(SentrySDK._appHangTrackingPaused)
        SentrySDK.resumeAppHangTracking()
        #expect(!SentrySDK._appHangTrackingPaused)
    }

    /// Dime reads its memory footprint this way before reporting.
    @Test func taskInfoGivesTheFootprint() {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        #expect(result == KERN_SUCCESS)
        #expect(info.phys_footprint > 0)
    }
}

/// A span an app's callback receives: only what the protocol asks for.
private final class KeptSpan: Sentry.Span {
    let traceId = SentryId()
    let spanId = SpanId()
    let parentSpanId: SpanId? = nil
    var operation: String
    var origin = "manual"
    var spanDescription: String?
    var status: SentrySpanStatus = .undefined
    var startTimestamp: Date? = Date()
    var timestamp: Date?
    private(set) var isFinished = false
    private(set) var data: [String: Any] = [:]
    private(set) var tags: [String: String] = [:]
    init(operation: String) { self.operation = operation }
    func setData(value: Any?, key: String) { data[key] = value }
    func removeData(key: String) { data[key] = nil }
    func setTag(value: String, key: String) { tags[key] = value }
    func removeTag(key: String) { tags[key] = nil }
    func startChild(operation: String, description: String?) -> any Sentry.Span { KeptSpan(operation: operation) }
    func finish() { finish(status: .ok) }
    func finish(status: SentrySpanStatus) { self.status = status; timestamp = Date(); isFinished = true }
    func serialize() -> [String: Any] { ["op": operation, "span_id": spanId.sentrySpanIdString] }
}
