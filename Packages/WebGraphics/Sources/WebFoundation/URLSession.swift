// URLSession over the host's fetch (decision 0021, pf-urlsession). The core (`_WebURLSession`)
// is platform-independent and tested against a fake host; on wasm the public `URLSession`,
// `URLRequest`, `URLResponse`, `HTTPURLResponse`, `URLError` and `URLSessionConfiguration`
// wrap it (Apple's Foundation has them elsewhere). The semantics an app relies on:
//
// - an HTTP error status is a *response* (`HTTPURLResponse.statusCode`, the body as data), as
//   `URLSession.data(for:)` answers on iOS — the app decides what 404 means;
// - a transport failure — the host unreachable, a CORS refusal (the browser hides the response
//   entirely), a timeout, a cancelled task — is a thrown `URLError` with its code, and nothing
//   else: the two are never confused;
// - method, headers and body go to the host as written; the response's status, headers and
//   bytes come back as the host read them.
//
// The browser host is `fetch` (SwiftUIWebCanvas/NetworkHost.swift): CORS is the browser's,
// a refused cross-origin request fails as a transport error, and a redirect is followed by
// the browser (the final response is what comes back).
//
// Stubs only in a page, which the desktop app could do later: a background session (a page's
// fetches end when it closes, and no system daemon finishes them), resume data (the browser keeps
// no partial body), and suspending a task in flight (a fetch can't be paused). Each warns once.

// MARK: - The host

/// A request as the host sends it.
public struct _WebHTTPRequest: Sendable {
    public var url: String
    public var method: String
    public var headers: [String: String]
    public var body: [UInt8]?
    public var timeout: Double
    public init(url: String, method: String, headers: [String: String], body: [UInt8]?, timeout: Double) {
        self.url = url; self.method = method; self.headers = headers; self.body = body; self.timeout = timeout
    }
}

/// What the host read: the final URL, status, headers and bytes.
public struct _WebHTTPResponse: Sendable {
    public var url: String
    public var status: Int
    public var headers: [String: String]
    public var body: [UInt8]
    public init(url: String, status: Int, headers: [String: String], body: [UInt8]) {
        self.url = url; self.status = status; self.headers = headers; self.body = body
    }
}

/// Why the host could not read a response at all.
public enum _WebHTTPFailure: Error, Sendable, Equatable {
    case cancelled
    case timedOut
    case badURL
    case unreachable(String)      // the browser's TypeError: a refused CORS request, DNS, a dropped connection
    case notConnected
}

/// A request in flight at the host; cancelling it ends it with `.cancelled`.
public protocol _WebHTTPTask: AnyObject {
    func cancel()
}

/// What a streaming host reports as a response arrives: its head (final URL, status,
/// headers) once, each piece of the body as it is read, then the end, with the failure if the
/// body could not be read whole (or the request failed before any head).
public struct _WebHTTPStreamEvents: Sendable {
    public var head: @Sendable (_ url: String, _ status: Int, _ headers: [String: String]) -> Void
    public var chunk: @Sendable ([UInt8]) -> Void
    public var end: @Sendable (_WebHTTPFailure?) -> Void
    public init(head: @escaping @Sendable (String, Int, [String: String]) -> Void, chunk: @escaping @Sendable ([UInt8]) -> Void,
                end: @escaping @Sendable (_WebHTTPFailure?) -> Void) {
        self.head = head; self.chunk = chunk; self.end = end
    }
}

/// The host hook: sends a request, answers once with a response or a failure. A host that can
/// read a body as it arrives also sets `stream`, which the session uses for the delegate's
/// incremental data, download progress and `bytes(for:)`.
public enum _WebHTTPHost {
    nonisolated(unsafe) public static var send: ((_WebHTTPRequest, @escaping @Sendable (Result<_WebHTTPResponse, _WebHTTPFailure>) -> Void) -> (any _WebHTTPTask)?)?
    nonisolated(unsafe) public static var stream: ((_WebHTTPRequest, _WebHTTPStreamEvents) -> (any _WebHTTPTask)?)?
}

/// What a session task hears as its response arrives: the head, then each piece of the body
/// (before its completion, which still gets the whole response).
public struct _WebHTTPProgress: Sendable {
    public var head: @Sendable (_ url: String, _ status: Int, _ headers: [String: String]) -> Void
    public var chunk: @Sendable ([UInt8]) -> Void
    public init(head: @escaping @Sendable (String, Int, [String: String]) -> Void, chunk: @escaping @Sendable ([UInt8]) -> Void) {
        self.head = head; self.chunk = chunk
    }
}

// MARK: - The core

/// The session core: the configuration applied to each request, the task bookkeeping, the
/// mapping of the host's answer onto a response or an error.
public final class _WebURLSession: @unchecked Sendable {
    public struct Configuration: Sendable {
        public var timeoutIntervalForRequest: Double = 60
        public var timeoutIntervalForResource: Double = 7 * 24 * 3600
        public var httpAdditionalHeaders: [String: String] = [:]
        public var allowsCellularAccess = true
        public var waitsForConnectivity = false
        public var httpMaximumConnectionsPerHost = 6
        public var httpShouldSetCookies = true
        public init() {}
    }

    public enum Outcome: Sendable {
        case response(_WebHTTPResponse)
        case failure(_WebHTTPFailure)
    }

    /// One task: the host's handle, and whether it already answered.
    public final class Task: @unchecked Sendable {
        public let identifier: Int
        public private(set) var isCancelled = false
        public private(set) var isFinished = false
        fileprivate var hostTask: (any _WebHTTPTask)?
        fileprivate let completion: @Sendable (Outcome) -> Void
        init(identifier: Int, completion: @escaping @Sendable (Outcome) -> Void) {
            self.identifier = identifier
            self.completion = completion
        }
        /// Cancels: the host task is told, and the task answers `.cancelled` once (either here
        /// or when the host reports it, whichever is first).
        public func cancel() {
            guard !isFinished, !isCancelled else { return }
            isCancelled = true
            hostTask?.cancel()
            finish(.failure(.cancelled))
        }
        fileprivate func finish(_ outcome: Outcome) {
            guard !isFinished else { return }
            isFinished = true
            completion(outcome)
        }
    }

    public let configuration: Configuration
    private var nextIdentifier = 1
    public private(set) var tasks: [Task] = []

    public init(configuration: Configuration = Configuration()) { self.configuration = configuration }

    /// Sends `request` through the host; `completion` gets the host's response (any status)
    /// or the failure, exactly once. Without a host every request is `.unreachable`.
    @discardableResult
    public func send(url: String, method: String?, headers: [String: String]?, body: [UInt8]?, timeout: Double?,
                     completion: @escaping @Sendable (Outcome) -> Void) -> Task {
        send(url: url, method: method, headers: headers, timeout: timeout, gatheringBody: { $0(body) }, completion: completion)
    }

    /// As `send(url:method:headers:body:timeout:completion:)`, with the body handed over later
    /// through `gatheringBody` (a body stream whose writer hasn't finished). A task cancelled
    /// before its body is ready never goes out.
    @discardableResult
    public func send(url: String, method: String?, headers: [String: String]?, timeout: Double?,
                     gatheringBody: (@escaping @Sendable ([UInt8]?) -> Void) -> Void,
                     progress: _WebHTTPProgress? = nil,
                     completion: @escaping @Sendable (Outcome) -> Void) -> Task {
        let task = Task(identifier: nextIdentifier, completion: completion)
        nextIdentifier += 1
        tasks.append(task)
        gatheringBody { [self] body in
            guard !task.isFinished else { return }
            dispatch(task, url: url, method: method, headers: headers, body: body, timeout: timeout, progress: progress)
        }
        return task
    }

    private func dispatch(_ task: Task, url: String, method: String?, headers: [String: String]?, body: [UInt8]?, timeout: Double?,
                          progress: _WebHTTPProgress?) {
        var merged = configuration.httpAdditionalHeaders
        for (key, value) in headers ?? [:] { merged[key] = value }
        let request = _WebHTTPRequest(url: url, method: (method ?? "GET").uppercased(), headers: merged, body: body,
                                      timeout: timeout ?? configuration.timeoutIntervalForRequest)
        if let progress, let stream = _WebHTTPHost.stream {
            // The body as it arrives, kept whole too for the completion.
            let head = _Head()
            task.hostTask = stream(request, _WebHTTPStreamEvents(head: { url, status, headers in
                guard !task.isFinished else { return }
                head.response = _WebHTTPResponse(url: url, status: status, headers: headers, body: [])
                progress.head(url, status, headers)
            }, chunk: { bytes in
                guard !task.isFinished, head.response != nil, !bytes.isEmpty else { return }
                head.response?.body += bytes
                progress.chunk(bytes)
            }, end: { failure in
                if let failure { task.finish(.failure(failure)) }
                else if let response = head.response { task.finish(.response(response)) }
                else { task.finish(.failure(.unreachable("no response"))) }
            }))
            return
        }
        guard let send = _WebHTTPHost.send else {
            task.finish(.failure(.unreachable("no network host")))
            return
        }
        task.hostTask = send(request) { result in
            switch result {
            case .success(let response):
                // A host that reads the body whole tells the progress once, as one piece.
                if let progress, !task.isFinished {
                    progress.head(response.url, response.status, response.headers)
                    if !response.body.isEmpty, !task.isFinished { progress.chunk(response.body) }
                }
                task.finish(.response(response))
            case .failure(let failure): task.finish(.failure(failure))
            }
        }
    }

    /// The response a stream is reading.
    private final class _Head: @unchecked Sendable { var response: _WebHTTPResponse? }

    /// Ends every task in flight with `.cancelled`.
    public func cancelAll() { for task in tasks where !task.isFinished { task.cancel() } }
}

#if os(WASI)

// MARK: - The public API on wasm

/// A URL load request that is independent of protocol or URL scheme.
public struct URLRequest: Hashable, Sendable {
    public enum CachePolicy: UInt, Sendable {
        case useProtocolCachePolicy = 0
        case reloadIgnoringLocalCacheData = 1
        case reloadIgnoringLocalAndRemoteCacheData = 4
        case returnCacheDataElseLoad = 2
        case returnCacheDataDontLoad = 3
        case reloadRevalidatingCacheData = 5
    }
    /// The cases swift-corelibs-foundation has, under its names, because packages that build off
    /// Apple platforms switch over exactly those (swift-custom-dump lists all six and ends in
    /// `@unknown default`, which doesn't stand in for a known case). Apple's names for the rest
    /// are constants: `callSignaling` is corelibs' `networkServiceTypeCallSignaling`, and the
    /// responsive and streaming types, which mean nothing to a browser's fetch, are `.default`.
    public enum NetworkServiceType: UInt, Sendable {
        case `default` = 0, voip = 1, video = 2, background = 3, voice = 4
        case networkServiceTypeCallSignaling = 11
        public static let callSignaling: NetworkServiceType = .networkServiceTypeCallSignaling
        public static let responsiveData: NetworkServiceType = .default
        public static let avStreaming: NetworkServiceType = .default
        public static let responsiveAV: NetworkServiceType = .default
    }

    public var url: URL?
    public var cachePolicy: CachePolicy
    public var timeoutInterval: TimeInterval
    public var httpMethod: String? = "GET"
    public var allHTTPHeaderFields: [String: String]?
    /// The body sent. Setting it clears `httpBodyStream`, as setting that clears this.
    public var httpBody: Data? {
        get { _httpBody }
        set {
            _httpBody = newValue
            if newValue != nil { _httpBodyStream = nil }
        }
    }
    /// The body as a stream, read to its end when the request is sent.
    public var httpBodyStream: InputStream? {
        get { _httpBodyStream?.stream }
        set {
            _httpBodyStream = newValue.map(_URLRequestBodyStream.init)
            if newValue != nil { _httpBody = nil }
        }
    }
    var _httpBody: Data?
    var _httpBodyStream: _URLRequestBodyStream?
    /// Hands `done` what the request sends: its body, or its stream's bytes once the stream ends.
    func _gatherBody(_ done: @escaping @Sendable (Data?) -> Void) {
        if let body = _httpBody { return done(body) }
        guard let stream = _httpBodyStream?.stream else { return done(nil) }
        URLSession.readBody(stream) { done($0) }
    }
    public var allowsCellularAccess = true
    public var httpShouldHandleCookies = true
    public var networkServiceType: NetworkServiceType = .default
    public var mainDocumentURL: URL?
    public var httpShouldUsePipelining = false
    public var allowsConstrainedNetworkAccess = true
    public var allowsExpensiveNetworkAccess = true
    /// The properties URL protocols set on the request (`URLProtocol.setProperty(_:forKey:in:)`).
    public var _protocolProperties = _URLProtocolProperties()

    public init(url: URL, cachePolicy: CachePolicy = .useProtocolCachePolicy, timeoutInterval: TimeInterval = 60) {
        self.url = url
        self.cachePolicy = cachePolicy
        self.timeoutInterval = timeoutInterval
    }

    public func value(forHTTPHeaderField field: String) -> String? {
        allHTTPHeaderFields?.first { $0.key.lowercased() == field.lowercased() }?.value
    }
    public mutating func setValue(_ value: String?, forHTTPHeaderField field: String) {
        var fields = allHTTPHeaderFields ?? [:]
        for key in fields.keys where key.lowercased() == field.lowercased() { fields[key] = nil }
        if let value { fields[field] = value }
        allHTTPHeaderFields = fields.isEmpty ? nil : fields
    }
    public mutating func addValue(_ value: String, forHTTPHeaderField field: String) {
        if let existing = self.value(forHTTPHeaderField: field) { setValue(existing + "," + value, forHTTPHeaderField: field) } else { setValue(value, forHTTPHeaderField: field) }
    }
}

/// The properties URL protocols keep on a request, by key. They ride along with the request but
/// are not part of what makes two requests equal.
public struct _URLProtocolProperties: Hashable, @unchecked Sendable {
    public var values: [String: Any] = [:]
    public init() {}
    public static func == (lhs: Self, rhs: Self) -> Bool { true }
    public func hash(into hasher: inout Hasher) {}
}

/// A request's body stream, compared by identity so the request stays `Hashable`.
struct _URLRequestBodyStream: Hashable, Sendable {
    let stream: InputStream
    static func == (lhs: Self, rhs: Self) -> Bool { lhs.stream === rhs.stream }
    func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(stream)) }
}

/// The metadata associated with the response to a URL load request. An `NSObject` under the
/// Objective-C runtime, as Foundation's is, so it is `Equatable` and `@objc` members can take it
/// (RevenueCat's `NetworkError` synthesizes `Equatable` over a `URLResponse?`).
open class URLResponse: _WebObjectBase, @unchecked Sendable {
    public let url: URL?
    public let mimeType: String?
    public let expectedContentLength: Int64
    public let textEncodingName: String?
    public init(url: URL, mimeType: String?, expectedContentLength: Int, textEncodingName: String?) {
        self.url = url
        self.mimeType = mimeType
        self.expectedContentLength = Int64(expectedContentLength)
        self.textEncodingName = textEncodingName
        super.init()
    }
    /// An empty response, as `NSObject`'s `init()` gives Foundation's: no URL, no type, an unknown
    /// length (OAuth2's data loader hands `HTTPURLResponse()` to an error it reports).
    public override init() {
        url = nil
        mimeType = nil
        expectedContentLength = -1
        textEncodingName = nil
        super.init()
    }
    public var suggestedFilename: String? { url?.lastPathComponent }
    #if !canImport(ObjectiveC)
    // What `NSObject` gives a response under the runtime, overridable as there (OAuth2's
    // `HTTPURLResponse.debugDescription` prints the status line and headers for its log).
    open var description: String { "<\(type(of: self))> { URL: \(url?.absoluteString ?? "(null)") }" }
    open var debugDescription: String { description }
    #endif
}

#if !canImport(ObjectiveC)
extension URLResponse: CustomStringConvertible, CustomDebugStringConvertible {}

/// Responses are equal only to themselves, as `NSObject`s are, so an error enum that carries one
/// synthesizes `Equatable` (Networkable's `unexpectedResponse(URLResponse, Data)`). With the
/// runtime they inherit this from `NSObject`.
extension URLResponse: Hashable {
    public static func == (lhs: URLResponse, rhs: URLResponse) -> Bool { lhs === rhs }
    public func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
}
#endif

/// The metadata associated with the response to an HTTP protocol URL load request. Open, as
/// Foundation's is, so an app's extension can override what it inherits (OAuth2's
/// `override open var debugDescription`).
open class HTTPURLResponse: URLResponse, @unchecked Sendable {
    public let statusCode: Int
    public let allHeaderFields: [AnyHashable: Any]
    private let headerFields: [String: String]

    public init?(url: URL, statusCode: Int, httpVersion: String?, headerFields: [String: String]?) {
        self.statusCode = statusCode
        self.headerFields = headerFields ?? [:]
        var all: [AnyHashable: Any] = [:]
        for (key, value) in headerFields ?? [:] { all[key] = value }
        allHeaderFields = all
        let contentType = headerFields?.first { $0.key.lowercased() == "content-type" }?.value
        let lengthField = headerFields?.first { $0.key.lowercased() == "content-length" }?.value
        let length = lengthField.flatMap { Int($0) } ?? -1
        // The media type before any parameter ("application/json; charset=utf-8"), trimmed.
        let mime = contentType.map { String($0.prefix { $0 != ";" }) }.map { value -> String in
            var scalars = Substring(value)
            while scalars.first == " " { scalars = scalars.dropFirst() }
            while scalars.last == " " { scalars = scalars.dropLast() }
            return String(scalars)
        }
        super.init(url: url, mimeType: mime, expectedContentLength: length, textEncodingName: nil)
    }
    /// An empty response with no status and no headers, as `HTTPURLResponse()` makes in Foundation.
    public override init() {
        statusCode = 0
        headerFields = [:]
        allHeaderFields = [:]
        super.init()
    }

    /// A header's value, case-insensitively as HTTP headers are.
    public func value(forHTTPHeaderField field: String) -> String? {
        headerFields.first { $0.key.lowercased() == field.lowercased() }?.value
    }

    public class func localizedString(forStatusCode statusCode: Int) -> String {
        switch statusCode {
        case 200: "no error"
        case 201: "created"
        case 204: "no content"
        case 301: "moved permanently"
        case 304: "not modified"
        case 400: "bad request"
        case 401: "unauthorized"
        case 403: "forbidden"
        case 404: "not found"
        case 429: "too many requests"
        case 500: "internal server error"
        case 502: "bad gateway"
        case 503: "service unavailable"
        default: statusCode < 400 ? "no error" : "server error"
        }
    }
}

/// An error that occurs during URL loading.
/// Matches a URL error's code against any error, as Foundation's `~=` for error codes does
/// (`if case URLError.cancelled = error as NSError`, Mlem's REST client): a `URLError` with that
/// code, or an `NSError` in `NSURLErrorDomain` with it.
public func ~= (code: URLError.Code, error: any Error) -> Bool {
    if let error = error as? URLError { return error.code == code }
    if let error = error as? NSError { return error.domain == NSURLErrorDomain && error.code == code.rawValue }
    return false
}

public struct URLError: Error, Hashable, @unchecked Sendable, CustomStringConvertible, LocalizedError, CustomNSError {
    public struct Code: RawRepresentable, Hashable, Sendable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }
        public static let unknown = Code(rawValue: -1)
        public static let cancelled = Code(rawValue: -999)
        public static let badURL = Code(rawValue: -1000)
        public static let timedOut = Code(rawValue: -1001)
        public static let unsupportedURL = Code(rawValue: -1002)
        public static let cannotFindHost = Code(rawValue: -1003)
        public static let cannotConnectToHost = Code(rawValue: -1004)
        public static let networkConnectionLost = Code(rawValue: -1005)
        public static let resourceUnavailable = Code(rawValue: -1008)
        public static let notConnectedToInternet = Code(rawValue: -1009)
        public static let badServerResponse = Code(rawValue: -1011)
        public static let userCancelledAuthentication = Code(rawValue: -1012)
        public static let cannotDecodeRawData = Code(rawValue: -1015)
        public static let cannotParseResponse = Code(rawValue: -1017)
        public static let secureConnectionFailed = Code(rawValue: -1200)
        // The rest of Foundation's codes, which the browser's fetch never reports; computed, so an
        // app that never names them does not ship them.
        public static var backgroundSessionRequiresSharedContainer: Code { Code(rawValue: -995) }
        public static var backgroundSessionInUseByAnotherProcess: Code { Code(rawValue: -996) }
        public static var backgroundSessionWasDisconnected: Code { Code(rawValue: -997) }
        public static var dnsLookupFailed: Code { Code(rawValue: -1006) }
        public static var httpTooManyRedirects: Code { Code(rawValue: -1007) }
        public static var redirectToNonExistentLocation: Code { Code(rawValue: -1010) }
        public static var userAuthenticationRequired: Code { Code(rawValue: -1013) }
        public static var zeroByteResource: Code { Code(rawValue: -1014) }
        public static var cannotDecodeContentData: Code { Code(rawValue: -1016) }
        public static var internationalRoamingOff: Code { Code(rawValue: -1018) }
        public static var callIsActive: Code { Code(rawValue: -1019) }
        public static var dataNotAllowed: Code { Code(rawValue: -1020) }
        public static var requestBodyStreamExhausted: Code { Code(rawValue: -1021) }
        public static var appTransportSecurityRequiresSecureConnection: Code { Code(rawValue: -1022) }
        public static var fileDoesNotExist: Code { Code(rawValue: -1100) }
        public static var fileIsDirectory: Code { Code(rawValue: -1101) }
        public static var noPermissionsToReadFile: Code { Code(rawValue: -1102) }
        public static var dataLengthExceedsMaximum: Code { Code(rawValue: -1103) }
        public static var fileOutsideSafeArea: Code { Code(rawValue: -1104) }
        public static var serverCertificateHasBadDate: Code { Code(rawValue: -1201) }
        public static var serverCertificateUntrusted: Code { Code(rawValue: -1202) }
        public static var serverCertificateHasUnknownRoot: Code { Code(rawValue: -1203) }
        public static var serverCertificateNotYetValid: Code { Code(rawValue: -1204) }
        public static var clientCertificateRejected: Code { Code(rawValue: -1205) }
        public static var clientCertificateRequired: Code { Code(rawValue: -1206) }
        public static var cannotLoadFromNetwork: Code { Code(rawValue: -2000) }
        public static var cannotCreateFile: Code { Code(rawValue: -3000) }
        public static var cannotOpenFile: Code { Code(rawValue: -3001) }
        public static var cannotCloseFile: Code { Code(rawValue: -3002) }
        public static var cannotWriteToFile: Code { Code(rawValue: -3003) }
        public static var cannotRemoveFile: Code { Code(rawValue: -3004) }
        public static var cannotMoveFile: Code { Code(rawValue: -3005) }
        public static var downloadDecodingFailedMidStream: Code { Code(rawValue: -3006) }
        public static var downloadDecodingFailedToComplete: Code { Code(rawValue: -3007) }
    }

    public let code: Code
    public let userInfo: [String: Any]
    private let reason: String?

    public init(_ code: Code, userInfo: [String: Any] = [:]) {
        self.code = code
        self.userInfo = userInfo
        reason = userInfo[NSLocalizedDescriptionKey] as? String
    }
    init(_ code: Code, reason: String) {
        self.code = code
        self.userInfo = [NSLocalizedDescriptionKey: reason]
        self.reason = reason
    }

    public var errorCode: Int { code.rawValue }
    /// Bridged to `NSError` in Foundation's URL domain with its code and user info, as Foundation's is.
    public static var errorDomain: String { NSURLErrorDomain }
    public var errorUserInfo: [String: Any] { userInfo }
    public var failingURL: URL? { userInfo["NSErrorFailingURLKey"] as? URL }
    /// The address that failed, as text.
    public var failureURLString: String? { userInfo["NSErrorFailingURLStringKey"] as? String ?? failingURL?.absoluteString }
    public var localizedDescription: String { reason ?? description }
    public var errorDescription: String? { localizedDescription }
    public var description: String {
        switch code {
        case .cancelled: "cancelled"
        case .timedOut: "The request timed out."
        case .badURL: "bad URL"
        case .notConnectedToInternet: "The Internet connection appears to be offline."
        case .cannotConnectToHost: "Could not connect to the server."
        default: "URLError \(code.rawValue)"
        }
    }
    public static func == (lhs: URLError, rhs: URLError) -> Bool { lhs.code == rhs.code }
    public func hash(into hasher: inout Hasher) { hasher.combine(code) }

    /// Why a request the system kept off the network failed: the browser's fetch never says, so
    /// this is nil unless the error was made with Foundation's key.
    public var networkUnavailableReason: NetworkUnavailableReason? {
        (userInfo["NSURLErrorNetworkUnavailableReasonKey"] as? Int).flatMap(NetworkUnavailableReason.init(rawValue:))
    }
    /// Why the system cancelled a background task: never, in a page.
    public var backgroundTaskCancelledReason: BackgroundTaskCancelledReason? {
        (userInfo["NSURLErrorBackgroundTaskCancelledReasonKey"] as? Int).flatMap(BackgroundTaskCancelledReason.init(rawValue:))
    }
    /// The data a cancelled download resumes from, when the error carries it.
    public var downloadTaskResumeData: Data? { userInfo["NSURLSessionDownloadTaskResumeData"] as? Data }

    /// The network a request was kept off, with Apple's raw values.
    public enum NetworkUnavailableReason: Int, Sendable {
        case cellular = 0
        case expensive = 1
        case constrained = 2
    }

    /// Why a background task was cancelled, with Apple's raw values.
    public enum BackgroundTaskCancelledReason: Int, Sendable {
        case userForceQuitApplication = 0
        case backgroundUpdatesDisabled = 1
        case insufficientSystemResources = 2
    }
}

/// Foundation names every code on `URLError` itself too (`URLError.cancelled`); computed, so an
/// app ships only the ones it names.
extension URLError {
    public static var unknown: Code { .unknown }
    public static var cancelled: Code { .cancelled }
    public static var badURL: Code { .badURL }
    public static var timedOut: Code { .timedOut }
    public static var unsupportedURL: Code { .unsupportedURL }
    public static var cannotFindHost: Code { .cannotFindHost }
    public static var cannotConnectToHost: Code { .cannotConnectToHost }
    public static var networkConnectionLost: Code { .networkConnectionLost }
    public static var resourceUnavailable: Code { .resourceUnavailable }
    public static var notConnectedToInternet: Code { .notConnectedToInternet }
    public static var badServerResponse: Code { .badServerResponse }
    public static var userCancelledAuthentication: Code { .userCancelledAuthentication }
    public static var cannotDecodeRawData: Code { .cannotDecodeRawData }
    public static var cannotParseResponse: Code { .cannotParseResponse }
    public static var secureConnectionFailed: Code { .secureConnectionFailed }
    public static var backgroundSessionRequiresSharedContainer: Code { .backgroundSessionRequiresSharedContainer }
    public static var backgroundSessionInUseByAnotherProcess: Code { .backgroundSessionInUseByAnotherProcess }
    public static var backgroundSessionWasDisconnected: Code { .backgroundSessionWasDisconnected }
    public static var dnsLookupFailed: Code { .dnsLookupFailed }
    public static var httpTooManyRedirects: Code { .httpTooManyRedirects }
    public static var redirectToNonExistentLocation: Code { .redirectToNonExistentLocation }
    public static var userAuthenticationRequired: Code { .userAuthenticationRequired }
    public static var zeroByteResource: Code { .zeroByteResource }
    public static var cannotDecodeContentData: Code { .cannotDecodeContentData }
    public static var internationalRoamingOff: Code { .internationalRoamingOff }
    public static var callIsActive: Code { .callIsActive }
    public static var dataNotAllowed: Code { .dataNotAllowed }
    public static var requestBodyStreamExhausted: Code { .requestBodyStreamExhausted }
    public static var appTransportSecurityRequiresSecureConnection: Code { .appTransportSecurityRequiresSecureConnection }
    public static var fileDoesNotExist: Code { .fileDoesNotExist }
    public static var fileIsDirectory: Code { .fileIsDirectory }
    public static var noPermissionsToReadFile: Code { .noPermissionsToReadFile }
    public static var dataLengthExceedsMaximum: Code { .dataLengthExceedsMaximum }
    public static var fileOutsideSafeArea: Code { .fileOutsideSafeArea }
    public static var serverCertificateHasBadDate: Code { .serverCertificateHasBadDate }
    public static var serverCertificateUntrusted: Code { .serverCertificateUntrusted }
    public static var serverCertificateHasUnknownRoot: Code { .serverCertificateHasUnknownRoot }
    public static var serverCertificateNotYetValid: Code { .serverCertificateNotYetValid }
    public static var clientCertificateRejected: Code { .clientCertificateRejected }
    public static var clientCertificateRequired: Code { .clientCertificateRequired }
    public static var cannotLoadFromNetwork: Code { .cannotLoadFromNetwork }
    public static var cannotCreateFile: Code { .cannotCreateFile }
    public static var cannotOpenFile: Code { .cannotOpenFile }
    public static var cannotCloseFile: Code { .cannotCloseFile }
    public static var cannotWriteToFile: Code { .cannotWriteToFile }
    public static var cannotRemoveFile: Code { .cannotRemoveFile }
    public static var cannotMoveFile: Code { .cannotMoveFile }
    public static var downloadDecodingFailedMidStream: Code { .downloadDecodingFailedMidStream }
    public static var downloadDecodingFailedToComplete: Code { .downloadDecodingFailedToComplete }
}

/// A configuration object that defines behavior and policies for a URL session.
public final class URLSessionConfiguration: @unchecked Sendable {
    public static var `default`: URLSessionConfiguration { URLSessionConfiguration() }
    public static var ephemeral: URLSessionConfiguration { URLSessionConfiguration() }
    public static func background(withIdentifier identifier: String) -> URLSessionConfiguration {
        // Stub only (SwiftUI Web): a page has no system daemon to carry a session's transfers past the page's own life.
        _WebStub.pageOnly("URLSessionConfiguration.background(withIdentifier:)", "the session is a default one whose transfers end with the page")
        return URLSessionConfiguration()
    }

    public var timeoutIntervalForRequest: TimeInterval = 60
    public var timeoutIntervalForResource: TimeInterval = 7 * 24 * 3600
    public var httpAdditionalHeaders: [AnyHashable: Any]?
    public var requestCachePolicy: URLRequest.CachePolicy = .useProtocolCachePolicy
    public var urlCache: URLCache? = .shared
    public var allowsCellularAccess = true
    public var waitsForConnectivity = false
    public var httpMaximumConnectionsPerHost = 6
    public var httpShouldSetCookies = true
    /// Recorded: the browser's jar is what `fetch` sends (HTTPCookie.swift).
    public var httpCookieStorage: HTTPCookieStorage? = .shared
    public var httpCookieAcceptPolicy: HTTPCookieStorage.AcceptPolicy = .onlyFromMainDocumentDomain
    public var httpShouldUsePipelining = false
    public var isDiscretionary = false
    public var sessionSendsLaunchEvents = false
    /// Recorded: a page can't tell a constrained or expensive network from another.
    public var allowsConstrainedNetworkAccess = true
    public var allowsExpensiveNetworkAccess = true
    /// Recorded: a page has no background sessions to keep alive.
    public var shouldUseExtendedBackgroundIdleMode = false
    public var networkServiceType: URLRequest.NetworkServiceType = .default
    /// Recorded: the browser answers HTTP authentication itself, so nothing reads it. Held
    /// untyped, and the shared storage named only when read, so a page that never asks links no
    /// credential storage (Counter's size budget).
    public var urlCredentialStorage: URLCredentialStorage? {
        get { _credentialStorageIsShared ? .shared : _credentialStorage.map { unsafeDowncast($0, to: URLCredentialStorage.self) } }
        set { _credentialStorageIsShared = false; _credentialStorage = newValue }
    }
    private var _credentialStorage: AnyObject?
    private var _credentialStorageIsShared = true
    public var identifier: String? { nil }
    /// Recorded: the browser's `fetch` loads every request (URLProtocol.swift).
    public var protocolClasses: [AnyClass]?
    public init() {}

    var core: _WebURLSession.Configuration {
        var configuration = _WebURLSession.Configuration()
        configuration.timeoutIntervalForRequest = timeoutIntervalForRequest
        configuration.timeoutIntervalForResource = timeoutIntervalForResource
        for (key, value) in httpAdditionalHeaders ?? [:] {
            if let key = key as? String, let value = value as? String { configuration.httpAdditionalHeaders[key] = value }
        }
        configuration.allowsCellularAccess = allowsCellularAccess
        configuration.waitsForConnectivity = waitsForConnectivity
        configuration.httpMaximumConnectionsPerHost = httpMaximumConnectionsPerHost
        configuration.httpShouldSetCookies = httpShouldSetCookies
        return configuration
    }
}

/// The browser's cache is the cache `fetch` consults; this object keeps, in memory, the responses
/// an app stores in it itself (`storeCachedResponse(_:for:)`), keyed by the request's URL, so an
/// app reading back what it stored (EmojiText's emoji cache) finds it. Nothing goes to disk.
public final class URLCache: @unchecked Sendable {
    nonisolated(unsafe) public static var shared = URLCache(memoryCapacity: 512_000, diskCapacity: 10_000_000)
    /// The bytes of response data the cache keeps; lowering it drops the oldest responses.
    public var memoryCapacity: Int { didSet { trim(toFit: 0) } }
    public var diskCapacity: Int
    private var stored: [String: (response: CachedURLResponse, at: Date)] = [:]
    public var currentMemoryUsage: Int { stored.values.reduce(0) { $0 + $1.response.data.count } }
    public var currentDiskUsage: Int { 0 }
    public init(memoryCapacity: Int, diskCapacity: Int, diskPath: String? = nil) {
        self.memoryCapacity = memoryCapacity
        self.diskCapacity = diskCapacity
    }
    public convenience init(memoryCapacity: Int, diskCapacity: Int, directory: URL?) {
        self.init(memoryCapacity: memoryCapacity, diskCapacity: diskCapacity)
    }
    private func key(_ request: URLRequest) -> String? { request.url?.absoluteString }

    /// The response stored for the request's URL, if any.
    public func cachedResponse(for request: URLRequest) -> CachedURLResponse? {
        key(request).flatMap { stored[$0]?.response }
    }
    /// Keeps `cachedResponse` for the request's URL, unless its policy says not to or its data
    /// alone is larger than the memory capacity; the oldest responses go to make room (#316).
    public func storeCachedResponse(_ cachedResponse: CachedURLResponse, for request: URLRequest) {
        guard let key = key(request), cachedResponse.storagePolicy != .notAllowed,
              cachedResponse.data.count <= memoryCapacity else { return }
        stored[key] = nil
        trim(toFit: cachedResponse.data.count)
        stored[key] = (cachedResponse, Date())
    }
    /// Drops the oldest responses until `extra` more bytes fit in the memory capacity.
    private func trim(toFit extra: Int) {
        var usage = currentMemoryUsage
        guard usage + extra > memoryCapacity else { return }
        for (key, entry) in stored.sorted(by: { $0.value.at < $1.value.at }) {
            guard usage + extra > memoryCapacity else { break }
            stored[key] = nil
            usage -= entry.response.data.count
        }
    }
    public func removeCachedResponse(for request: URLRequest) {
        if let key = key(request) { stored[key] = nil }
    }
    /// Removes the responses stored at or after `date`.
    public func removeCachedResponses(since date: Date) {
        stored = stored.filter { $0.value.at < date }
    }
    public func removeAllCachedResponses() { stored = [:] }

    public func storeCachedResponse(_ cachedResponse: CachedURLResponse, for dataTask: URLSessionDataTask) {
        if let request = dataTask.currentRequest ?? dataTask.originalRequest { storeCachedResponse(cachedResponse, for: request) }
    }
    public func getCachedResponse(for dataTask: URLSessionDataTask, completionHandler: @escaping @Sendable (CachedURLResponse?) -> Void) {
        completionHandler((dataTask.currentRequest ?? dataTask.originalRequest).flatMap { cachedResponse(for: $0) })
    }
    public func removeCachedResponse(for dataTask: URLSessionDataTask) {
        if let request = dataTask.currentRequest ?? dataTask.originalRequest { removeCachedResponse(for: request) }
    }
}

/// A body's pieces as they arrive, for `bytes(for:)`: the reader waits for the next piece or
/// the end.
final class _ByteFeed: @unchecked Sendable {
    /// Every piece so far: each iterator reads them from its own place, so the bytes can be
    /// read more than once (as lines, then as characters).
    private var chunks: [[UInt8]] = []
    private(set) var ended = false
    private(set) var failure: Error?
    private(set) var cancelled = false
    private var waiters: [CheckedContinuation<Void, Never>] = []
    var task: _WebURLSession.Task?

    func push(_ bytes: [UInt8]) {
        guard !ended, !bytes.isEmpty else { return }
        chunks.append(bytes)
        wake()
    }
    func end(_ error: Error?) {
        guard !ended else { return }
        ended = true
        failure = error
        wake()
    }
    /// The piece at `index`, nil while it hasn't arrived.
    func chunk(at index: Int) -> [UInt8]? { index < chunks.count ? chunks[index] : nil }
    func wait() async { await withCheckedContinuation { waiters.append($0) } }
    func cancel() {
        cancelled = true
        task?.cancel()
        end(URLError(.cancelled))
    }
    private func wake() {
        let waiting = waiters
        waiters = []
        for waiter in waiting { waiter.resume() }
    }
}

/// What a task hears as its response arrives: the head, then each piece of the body.
enum _TaskProgress: Sendable {
    case head(HTTPURLResponse)
    case data(Data)
}

/// The size of a body that is not known (Foundation's `NSURLSessionTransferSizeUnknown`).
public let NSURLSessionTransferSizeUnknown: Int64 = -1
/// The user-info key of a failed download's resume data (never set: see
/// `URLSessionDownloadTask.cancel(byProducingResumeData:)`).
public let NSURLSessionDownloadTaskResumeData = "NSURLSessionDownloadTaskResumeData"

/// A task that retrieves the contents of a URL (cancellable; `resume` sends it). An `NSObject`,
/// so tasks key dictionaries by identity, as Alamofire's request map does.
open class URLSessionTask: NSObject, @unchecked Sendable {
    public enum State: Int, Sendable { case running = 0, suspended = 1, canceling = 2, completed = 3 }
    public let taskIdentifier: Int
    public let originalRequest: URLRequest?
    public internal(set) var currentRequest: URLRequest?
    public internal(set) var response: URLResponse?
    public internal(set) var error: Error?
    public private(set) var state: State = .suspended
    public var priority: Float = URLSessionTask.defaultPriority
    public var taskDescription: String?
    /// Whether the delegate hears the body as it arrives. The browser's fetch reads it as it
    /// comes, so the data delegate hears each piece either way; the flag is stored.
    public var prefersIncrementalDelivery = true
    /// The body's bytes read so far, and the length the response gives (Content-Length), or
    /// `NSURLSessionTransferSizeUnknown`.
    public internal(set) var countOfBytesReceived: Int64 = 0
    public internal(set) var countOfBytesExpectedToReceive: Int64 = NSURLSessionTransferSizeUnknown
    /// The request body's bytes sent, and its length.
    public internal(set) var countOfBytesSent: Int64 = 0
    public internal(set) var countOfBytesExpectedToSend: Int64 = 0
    /// Sizes the app expects, for the system's scheduling (stored).
    public var countOfBytesClientExpectsToSend: Int64 = NSURLSessionTransferSizeUnknown
    public var countOfBytesClientExpectsToReceive: Int64 = NSURLSessionTransferSizeUnknown
    /// The task's progress: the body's bytes, its total once the response gives a length, and
    /// finished when the task completes.
    public let progress = Progress.discreteProgress(totalUnitCount: -1)

    /// The response's head arrived: its expected length is the progress's total.
    func received(head response: HTTPURLResponse) {
        self.response = response
        let length = response.value(forHTTPHeaderField: "Content-Length").flatMap { Int64($0) } ?? NSURLSessionTransferSizeUnknown
        countOfBytesExpectedToReceive = length
        progress.totalUnitCount = length
    }

    /// A piece of the body arrived.
    func received(_ count: Int) {
        countOfBytesReceived += Int64(count)
        progress.completedUnitCount = countOfBytesReceived
    }
    public static let defaultPriority: Float = 0.5
    public static let lowPriority: Float = 0.25
    public static let highPriority: Float = 0.75
    /// What sends the request; nil for a task made with `init()`, which has nothing to send.
    private let start: (@Sendable () -> _WebURLSession.Task)?
    var core: _WebURLSession.Task?

    init(identifier: Int, request: URLRequest, start: @escaping @Sendable () -> _WebURLSession.Task) {
        taskIdentifier = identifier
        originalRequest = request
        currentRequest = request
        self.start = start
        super.init()
    }

    /// A task with no request, which resuming sends nothing for, as `URLSessionTask()` makes on
    /// Apple's platforms (Apollo returns one from a session already invalidated).
    public override init() {
        taskIdentifier = 0
        originalRequest = nil
        currentRequest = nil
        start = nil
        super.init()
    }

    /// Sends the request (a new task waits for this, as Foundation's does), or marks a
    /// suspended one running again.
    public func resume() {
        guard state == .suspended else { return }
        state = .running
        if core == nil { core = start?() }
    }

    /// Marks the task suspended. A fetch the browser has started can't be paused, so its
    /// outcome still arrives; one not yet resumed waits, as it would anyway.
    public func suspend() {
        guard state == .running else { return }
        if core != nil {
            // Stub only (SwiftUI Web): the browser can't pause a fetch it has started.
            _WebStub.pageOnly("URLSessionTask.suspend()", "the task reads as suspended but its transfer goes on and its outcome still arrives")
        }
        state = .suspended
    }

    public func cancel() {
        guard state == .running || state == .suspended else { return }
        state = .canceling
        if let core { core.cancel() } else { state = .completed; error = URLError(.cancelled) }
    }

    func finished(response: URLResponse?, error: Error?) {
        self.response = response
        self.error = error
        state = .completed
        if error == nil {
            if progress.totalUnitCount < 0 { progress.totalUnitCount = max(countOfBytesReceived, 1) }
            progress.completedUnitCount = max(progress.totalUnitCount, countOfBytesReceived)
        }
    }
}

open class URLSessionDataTask: URLSessionTask, @unchecked Sendable {}
open class URLSessionUploadTask: URLSessionDataTask, @unchecked Sendable {}
/// A TCP stream task. A page can't open raw sockets, so no session makes one; the class is here
/// for the data delegate's `urlSession(_:dataTask:didBecome:)` that takes it (Apollo's client).
open class URLSessionStreamTask: URLSessionTask, @unchecked Sendable {}

open class URLSessionDownloadTask: URLSessionTask, @unchecked Sendable {
    /// Cancels the download. The browser keeps no partial body to resume from, so the resume
    /// data is always nil and a download starts again from the beginning.
    public func cancel(byProducingResumeData completionHandler: @escaping @Sendable (Data?) -> Void) {
        cancel()
        // Stub only (SwiftUI Web): the browser keeps no partial body of a fetch to resume from.
        _WebStub.pageOnly("URLSessionDownloadTask.cancel(byProducingResumeData:)", "the download is cancelled and the resume data is nil")
        completionHandler(nil)
    }
}

/// An object that coordinates a group of related, network data transfer tasks.
public final class URLSession: _WebObjectBase, @unchecked Sendable {
    public static let shared = URLSession(configuration: .default)
    public let configuration: URLSessionConfiguration
    public var sessionDescription: String?
    /// The delegate (URLSessionDelegate.swift), held until the session is invalidated, as
    /// Foundation holds it. With the runtime the Foundation module names its type and reads it.
    private(set) var _delegate: _SessionDelegate?
    #if canImport(ObjectiveC)
    public var _delegateObject: AnyObject? { _delegate }
    #else
    public var delegate: (any URLSessionDelegate)? { _delegate }
    #endif
    /// The queue given, or one made when first read, as a session makes its own. Held untyped,
    /// so a page that never names it links no OperationQueue (Counter's size budget).
    public var delegateQueue: OperationQueue {
        if let queue = _delegateQueue { return unsafeDowncast(queue, to: OperationQueue.self) }
        let queue = OperationQueue()
        _delegateQueue = queue
        return queue
    }
    private var _delegateQueue: AnyObject?
    let core: _WebURLSession
    var nextTaskIdentifier = 1

    public init(configuration: URLSessionConfiguration) {
        self.configuration = configuration
        core = _WebURLSession(configuration: configuration.core)
    }
    #if canImport(ObjectiveC)
    /// A session with a delegate: the Foundation module's `init(configuration:delegate:delegateQueue:)`.
    public init(configuration: URLSessionConfiguration, _delegate delegate: AnyObject?, delegateQueue queue: OperationQueue?) {
        self.configuration = configuration
        core = _WebURLSession(configuration: configuration.core)
        _delegate = delegate
        _delegateQueue = queue
    }
    #else
    public init(configuration: URLSessionConfiguration, delegate: (any URLSessionDelegate)?, delegateQueue queue: OperationQueue?) {
        self.configuration = configuration
        core = _WebURLSession(configuration: configuration.core)
        _delegate = delegate
        _delegateQueue = queue
    }
    #endif

    /// Maps the host's answer: a response of any status is `(data, HTTPURLResponse)`; a
    /// failure is a `URLError`.
    static func outcome(_ outcome: _WebURLSession.Outcome, for url: URL) -> Result<(Data, URLResponse), URLError> {
        switch outcome {
        case .response(let response):
            let final = URL(string: response.url) ?? url
            let http = HTTPURLResponse(url: final, statusCode: response.status, httpVersion: "HTTP/1.1", headerFields: response.headers)!
            return .success((Data(response.body), http))
        case .failure(let failure):
            switch failure {
            case .cancelled: return .failure(URLError(.cancelled))
            case .timedOut: return .failure(URLError(.timedOut))
            case .badURL: return .failure(URLError(.badURL))
            case .notConnected: return .failure(URLError(.notConnectedToInternet))
            case .unreachable(let reason): return .failure(URLError(.cannotConnectToHost, reason: reason))
            }
        }
    }

    /// A task of the kind `make` builds (a data, upload or download task), which sends
    /// `request` when resumed and hands its outcome to `completionHandler`. `body`, when given,
    /// supplies the body at that moment (a streamed upload's, from the delegate).
    func makeTask<Kind: URLSessionTask>(_ request: URLRequest,
                                        as make: (Int, URLRequest, @escaping @Sendable () -> _WebURLSession.Task) -> Kind,
                                        failure: URLError? = nil,
                                        body: (@Sendable (Kind, @escaping @Sendable (Data?) -> Void) -> Void)? = nil,
                                        onProgress: (@Sendable (Kind, _TaskProgress) -> Void)? = nil,
                                        completionHandler: @escaping @Sendable (Data?, URLResponse?, Error?) -> Void) -> Kind {
        let identifier = nextTaskIdentifier
        nextTaskIdentifier += 1
        guard let url = request.url, url.scheme != nil, failure == nil else {
            let error = failure ?? URLError(.badURL)
            let task = make(identifier, request) { _WebURLSession.Task(identifier: 0) { _ in } }
            task.finished(response: nil, error: error)
            _tellCreated(task)
            completionHandler(nil, nil, error)
            return task
        }
        nonisolated(unsafe) var task: Kind!
        let core = self.core
        let timeout = request.timeoutInterval == 60 ? nil : request.timeoutInterval
        // The task's counters follow the response as it arrives, and `onProgress` hears it.
        let progress = _WebHTTPProgress(head: { headURL, status, headers in
            let response = HTTPURLResponse(url: URL(string: headURL) ?? url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers)!
            task.received(head: response)
            onProgress?(task, .head(response))
        }, chunk: { bytes in
            task.received(bytes.count)
            onProgress?(task, .data(Data(bytes)))
        })
        task = make(identifier, request) {
            core.send(url: url.absoluteString, method: request.httpMethod, headers: request.allHTTPHeaderFields, timeout: timeout,
                      gatheringBody: { send in
                          let sent: @Sendable (Data?) -> Void = { data in
                              task.countOfBytesExpectedToSend = Int64(data?.count ?? 0)
                              send(data.map { Array($0) })
                          }
                          if let body { body(task, sent) } else { request._gatherBody(sent) }
                      }, progress: progress) { outcome in
                switch Self.outcome(outcome, for: url) {
                case .success(let (data, response)):
                    task.countOfBytesSent = task.countOfBytesExpectedToSend
                    task.finished(response: response, error: nil)
                    completionHandler(data, response, nil)
                case .failure(let error):
                    task.finished(response: nil, error: error)
                    completionHandler(nil, nil, error)
                }
            }
        }
        _tellCreated(task)
        return task
    }

    public func dataTask(with request: URLRequest, completionHandler: @escaping @Sendable (Data?, URLResponse?, Error?) -> Void) -> URLSessionDataTask {
        makeTask(request, as: URLSessionDataTask.init(identifier:request:start:), completionHandler: completionHandler)
    }
    public func dataTask(with url: URL, completionHandler: @escaping @Sendable (Data?, URLResponse?, Error?) -> Void) -> URLSessionDataTask {
        makeTask(URLRequest(url: url), as: URLSessionDataTask.init(identifier:request:start:), completionHandler: completionHandler)
    }
    /// A task that reports to the delegate (URLSessionDelegate.swift).
    public func dataTask(with request: URLRequest) -> URLSessionDataTask { delegatedTask(request) }
    public func dataTask(with url: URL) -> URLSessionDataTask { delegatedTask(URLRequest(url: url)) }

    // MARK: Download and upload tasks

    /// Downloads to a file under the temporary directory and hands its URL to the handler; the
    /// file is removed once the handler returns, as Foundation removes it, so a handler that
    /// keeps it moves it first.
    public func downloadTask(with request: URLRequest, completionHandler: @escaping @Sendable (URL?, URLResponse?, Error?) -> Void) -> URLSessionDownloadTask {
        makeTask(request, as: URLSessionDownloadTask.init(identifier:request:start:)) { data, response, error in
            guard let data, let response else { completionHandler(nil, response, error); return }
            do {
                let file = try Self.temporaryDownload(data)
                completionHandler(file, response, nil)
                try? FileManager.default.removeItem(at: file)
            } catch {
                completionHandler(nil, response, error)
            }
        }
    }
    public func downloadTask(with url: URL, completionHandler: @escaping @Sendable (URL?, URLResponse?, Error?) -> Void) -> URLSessionDownloadTask {
        downloadTask(with: URLRequest(url: url), completionHandler: completionHandler)
    }
    /// A download that reports to the delegate (`URLSessionDownloadDelegate`).
    public func downloadTask(with request: URLRequest) -> URLSessionDownloadTask { delegatedDownload(request) }
    public func downloadTask(with url: URL) -> URLSessionDownloadTask { delegatedDownload(URLRequest(url: url)) }
    /// No resume data is ever produced here, so a task made from some fails with
    /// `URLError.cannotDecodeContentData` once resumed.
    public func downloadTask(withResumeData resumeData: Data) -> URLSessionDownloadTask {
        // Stub only (SwiftUI Web): the browser can't resume a fetch part way through, so no resume data is read.
        _WebStub.pageOnly("URLSession.downloadTask(withResumeData:)", "the task fails with URLError.cannotDecodeContentData once resumed")
        return delegatedDownload(Self.resumeRequest, failure: URLError(.cannotDecodeContentData))
    }
    public func downloadTask(withResumeData resumeData: Data, completionHandler: @escaping @Sendable (URL?, URLResponse?, Error?) -> Void) -> URLSessionDownloadTask {
        // Stub only (SwiftUI Web): the browser can't resume a fetch part way through, so no resume data is read.
        _WebStub.pageOnly("URLSession.downloadTask(withResumeData:)", "the task fails with URLError.cannotDecodeContentData once resumed")
        return makeTask(Self.resumeRequest, as: URLSessionDownloadTask.init(identifier:request:start:), failure: URLError(.cannotDecodeContentData)) { _, response, error in
            completionHandler(nil, response, error)
        }
    }
    static var resumeRequest: URLRequest { URLRequest(url: URL(fileURLWithPath: "/")) }

    /// Sends `bodyData` as the request's body (POST unless the request names another method).
    public func uploadTask(with request: URLRequest, from bodyData: Data?, completionHandler: @escaping @Sendable (Data?, URLResponse?, Error?) -> Void) -> URLSessionUploadTask {
        makeTask(Self.uploading(request, bodyData), as: URLSessionUploadTask.init(identifier:request:start:), completionHandler: completionHandler)
    }
    /// Sends the file's contents; a file missing from the store fails with
    /// `URLError.fileDoesNotExist`.
    public func uploadTask(with request: URLRequest, fromFile fileURL: URL, completionHandler: @escaping @Sendable (Data?, URLResponse?, Error?) -> Void) -> URLSessionUploadTask {
        let body = try? Data(contentsOf: fileURL)
        return makeTask(Self.uploading(request, body), as: URLSessionUploadTask.init(identifier:request:start:),
                        failure: body == nil ? URLError(.fileDoesNotExist) : nil, completionHandler: completionHandler)
    }
    /// An upload that reports to the delegate.
    public func uploadTask(with request: URLRequest, from bodyData: Data) -> URLSessionUploadTask {
        delegatedUpload(Self.uploading(request, bodyData), bodyCount: bodyData.count)
    }
    public func uploadTask(with request: URLRequest, fromFile fileURL: URL) -> URLSessionUploadTask {
        let body = try? Data(contentsOf: fileURL)
        return delegatedUpload(Self.uploading(request, body), bodyCount: body?.count ?? 0, failure: body == nil ? URLError(.fileDoesNotExist) : nil)
    }
    /// Asks the delegate for the body (`urlSession(_:task:needNewBodyStream:)`) when resumed,
    /// reads the whole stream, then sends it.
    public func uploadTask(withStreamedRequest request: URLRequest) -> URLSessionUploadTask { streamedUpload(request) }

    static func uploading(_ request: URLRequest, _ body: Data?) -> URLRequest {
        var uploading = request
        uploading.httpBody = body
        if uploading.httpMethod == nil || uploading.httpMethod == "GET" { uploading.httpMethod = "POST" }
        return uploading
    }

    /// Writes a download's body to a new file under the temporary directory (the in-memory file
    /// system on wasm).
    static func temporaryDownload(_ data: Data) throws -> URL {
        let name = "CFNetworkDownload_" + String(UInt64(Date().timeIntervalSince1970 * 1000), radix: 36) + "_" + String(data.count) + ".tmp"
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        try data.write(to: file)
        return file
    }

    /// Retrieves the contents of a URL request and delivers the data asynchronously; a
    /// cancelled Swift task cancels the request (`URLError.cancelled`).
    /// A `delegate` is accepted for the forms that take one; the browser reports no progress
    /// while a body goes out, so an upload tells it once, when the body is sent.
    public func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        guard let url = request.url, url.scheme != nil else { throw URLError(.badURL) }
        // A task cancelled before the request goes out never sends it (Foundation's behaviour).
        if Task.isCancelled { throw URLError(.cancelled) }
        let inFlight = _Box<(task: _WebURLSession.Task?, cancelled: Bool)>((nil, false))
        let core = self.core
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<(Data, URLResponse), Error>) in
                if inFlight.value.cancelled { continuation.resume(throwing: URLError(.cancelled)); return }
                inFlight.value.task = core.send(url: url.absoluteString, method: request.httpMethod, headers: request.allHTTPHeaderFields,
                                                timeout: request.timeoutInterval == 60 ? nil : request.timeoutInterval,
                                                gatheringBody: { send in request._gatherBody { send($0.map { Array($0) }) } }) { outcome in
                    switch Self.outcome(outcome, for: url) {
                    case .success(let pair): continuation.resume(returning: pair)
                    case .failure(let error): continuation.resume(throwing: error)
                    }
                }
            }
        } onCancel: {
            inFlight.value.cancelled = true
            inFlight.value.task?.cancel()
        }
    }

    // The forms without a delegate are their own methods on Apple's URLSession (iOS 15), so a
    // protocol that requires `data(from:)` (RevenueCat's FontDownloadSession) finds them: a
    // defaulted parameter does not satisfy a requirement. With the runtime the forms that take a
    // delegate are the Foundation module's, which names the delegate protocols.
    public func data(from url: URL) async throws -> (Data, URLResponse) { try await data(for: URLRequest(url: url)) }
    public func download(from url: URL) async throws -> (URL, URLResponse) { try await download(for: URLRequest(url: url)) }
    public func upload(for request: URLRequest, from bodyData: Data) async throws -> (Data, URLResponse) { try await _upload(for: request, from: bodyData, telling: nil) }

    #if !canImport(ObjectiveC)
    public func data(for request: URLRequest, delegate: (any URLSessionTaskDelegate)? = nil) async throws -> (Data, URLResponse) { try await data(for: request) }
    public func data(from url: URL, delegate: (any URLSessionTaskDelegate)? = nil) async throws -> (Data, URLResponse) { try await data(for: URLRequest(url: url)) }
    public func download(for request: URLRequest, delegate: (any URLSessionTaskDelegate)? = nil) async throws -> (URL, URLResponse) { try await download(for: request) }
    public func download(from url: URL, delegate: (any URLSessionTaskDelegate)? = nil) async throws -> (URL, URLResponse) { try await download(for: URLRequest(url: url)) }
    public func upload(for request: URLRequest, from bodyData: Data, delegate: (any URLSessionTaskDelegate)? = nil) async throws -> (Data, URLResponse) {
        try await _upload(for: request, from: bodyData, telling: delegate)
    }
    public func bytes(for request: URLRequest, delegate: (any URLSessionTaskDelegate)? = nil) async throws -> (AsyncBytes, URLResponse) { try await bytes(for: request) }
    public func bytes(from url: URL, delegate: (any URLSessionTaskDelegate)? = nil) async throws -> (AsyncBytes, URLResponse) { try await bytes(for: URLRequest(url: url)) }
    #endif

    /// Downloads to a file under the temporary directory (the in-memory file system on wasm,
    /// `Data(contentsOf:)` reads it back, as the Countries image repository does) and answers
    /// its URL with the response; an HTTP error status is still a response.
    public func download(for request: URLRequest) async throws -> (URL, URLResponse) {
        let (data, response) = try await data(for: request)
        return (try Self.temporaryDownload(data), response)
    }

    /// Uploads `bodyData` with the request's method (POST unless the request says otherwise),
    /// and tells `delegate` the body went out.
    public func _upload(for request: URLRequest, from bodyData: Data, telling delegate: _TaskDelegate?) async throws -> (Data, URLResponse) {
        let uploading = Self.uploading(request, bodyData)
        let result = try await data(for: uploading)
        if let delegate {
            let task = URLSessionUploadTask(identifier: nextTaskIdentifier, request: uploading) { _WebURLSession.Task(identifier: 0) { _ in } }
            nextTaskIdentifier += 1
            task.finished(response: result.1, error: nil)
            let sent = Int64(bodyData.count)
            _tellSent(delegate, task, sent, expected: sent)
            _tellComplete(delegate, task, nil)
        }
        return result
    }

    /// The response's body as a sequence of bytes, with the response: answered once the head
    /// arrives, the bytes then read as the browser receives them (a server's event stream or a
    /// long download reads as it comes). A failure while the body is read is thrown by the
    /// sequence; a cancelled Swift task cancels the request.
    public func bytes(for request: URLRequest) async throws -> (AsyncBytes, URLResponse) {
        guard let url = request.url, url.scheme != nil else { throw URLError(.badURL) }
        if Task.isCancelled { throw URLError(.cancelled) }
        let feed = _ByteFeed()
        let core = self.core
        let response: URLResponse = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<URLResponse, Error>) in
                let answered = _Box(false)
                if feed.cancelled { answered.value = true; continuation.resume(throwing: URLError(.cancelled)); return }
                let progress = _WebHTTPProgress(head: { headURL, status, headers in
                    guard !answered.value else { return }
                    answered.value = true
                    continuation.resume(returning: HTTPURLResponse(url: URL(string: headURL) ?? url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers)!)
                }, chunk: { feed.push($0) })
                feed.task = core.send(url: url.absoluteString, method: request.httpMethod, headers: request.allHTTPHeaderFields,
                                      timeout: request.timeoutInterval == 60 ? nil : request.timeoutInterval,
                                      gatheringBody: { send in request._gatherBody { send($0.map { Array($0) }) } }, progress: progress) { outcome in
                    var failure: Error?
                    if case .failure(let error) = Self.outcome(outcome, for: url) { failure = error }
                    if answered.value { feed.end(failure) } else {
                        answered.value = true
                        continuation.resume(throwing: failure ?? URLError(.badServerResponse))
                    }
                }
            }
        } onCancel: {
            feed.cancel()
        }
        return (AsyncBytes(feed: feed), response)
    }
    public func bytes(from url: URL) async throws -> (AsyncBytes, URLResponse) { try await bytes(for: URLRequest(url: url)) }

    /// A response body's bytes, one at a time, as they arrive.
    public struct AsyncBytes: AsyncSequence, Sendable {
        public typealias Element = UInt8
        let feed: _ByteFeed
        init(data: Data) {
            feed = _ByteFeed()
            feed.push(Array(data))
            feed.end(nil)
        }
        init(feed: _ByteFeed) { self.feed = feed }
        public struct AsyncIterator: AsyncIteratorProtocol {
            let feed: _ByteFeed
            var chunk: [UInt8] = []
            var index = 0
            var nextChunk = 0
            public mutating func next() async throws -> UInt8? {
                while index >= chunk.count {
                    if Task.isCancelled { feed.cancel(); throw URLError(.cancelled) }
                    if let next = feed.chunk(at: nextChunk) { chunk = next; index = 0; nextChunk += 1; continue }
                    if feed.ended {
                        if let failure = feed.failure { throw failure }
                        return nil
                    }
                    await feed.wait()
                }
                defer { index += 1 }
                return chunk[index]
            }
        }
        public func makeAsyncIterator() -> AsyncIterator { AsyncIterator(feed: feed) }

        /// The bytes split at newlines, as strings.
        public var lines: AsyncLineSequence<AsyncBytes> { AsyncLineSequence(base: self) }
        /// The bytes decoded as UTF-8 characters.
        public var characters: AsyncCharacterSequence<AsyncBytes> { AsyncCharacterSequence(base: self) }
        /// The bytes decoded as UTF-8 scalars.
        public var unicodeScalars: AsyncUnicodeScalarSequence<AsyncBytes> { AsyncUnicodeScalarSequence(base: self) }
    }

    /// Cancels the session's tasks, tells the delegate the session is invalid and lets it go.
    public func invalidateAndCancel() {
        core.cancelAll()
        invalidate()
    }
    /// Lets running tasks finish; tells the delegate the session is invalid and lets it go.
    public func finishTasksAndInvalidate() { invalidate() }

    private func invalidate() {
        guard let delegate = _delegate else { return }
        _delegate = nil
        _tellInvalid(delegate)
    }
    public func getAllTasks(completionHandler: @escaping ([URLSessionTask]) -> Void) { completionHandler([]) }
}

final class _Box<Value>: @unchecked Sendable {
    var value: Value
    init(_ value: Value) { self.value = value }
}


#endif
