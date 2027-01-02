// The browser behind URLSession (decision 0021, pf-urlsession): `fetch` with the request's
// method, headers and body, an `AbortController` for cancellation and the timeout, the final
// response's status, headers and bytes read whole. The browser's rules are the app's: CORS is
// decided here — a refused cross-origin request is a `TypeError` from `fetch`, reported as a
// transport failure (`URLError.cannotConnectToHost` with the browser's message), never as a
// status; redirects are followed by the browser (the final URL and status come back); the
// browser's HTTP cache serves `fetch` as it serves the page.
#if os(WASI)
import JavaScriptKit
import WebFoundation

@MainActor
enum NetworkHost {
    static func install() {
        guard JSObject.global.fetch.function != nil else { return }
        _WebHTTPHost.send = { request, completion in FetchTask(request: request, completion: completion) }
        // The body read as it arrives (the response body's stream reader), for the delegates'
        // incremental data, download progress and `bytes(for:)`.
        _WebHTTPHost.stream = { request, events in
            FetchTask(request: request, stream: events) { result in
                switch result {
                case .success: events.end(nil)
                case .failure(let failure): events.end(failure)
                }
            }
        }
        if JSObject.global.WebSocket.function != nil {
            _WebSocketHost.open = { url, protocols, events in BrowserWebSocket(url: url, protocols: protocols, events: events) }
        }
        // Reachability (SystemConfiguration) reads the browser's online state and hears its changes.
        _WebNetworkStatus.isOnline = { JSObject.global.navigator.onLine.boolean ?? true }
        let changed = JSClosure { _ in
            _WebNetworkStatus.changed()
            return .undefined
        }
        _ = JSObject.global.addEventListener?("online", changed)
        _ = JSObject.global.addEventListener?("offline", changed)
        FetchTask.retained.append(changed)
        // The Network Information API (Chrome): the kind of link, its speed and Save-Data, for
        // Network's paths and Core Telephony's radio technology; its changes are changes too.
        if let connection = JSObject.global.navigator.connection.object {
            _WebNetworkStatus.connection = {
                guard let connection = JSObject.global.navigator.connection.object else { return nil }
                return _WebConnection(type: connection.type.string, effectiveType: connection.effectiveType.string,
                                      saveData: connection.saveData.boolean ?? false)
            }
            _ = connection.addEventListener?("change", changed)
        }
    }
}

/// One fetch in flight.
final class FetchTask: _WebHTTPTask, @unchecked Sendable {
    private var controller: JSObject?
    private var closures: [JSClosure] = []
    private var timeout: JSValue = .undefined
    private var done = false

    convenience init?(request: _WebHTTPRequest, completion: @escaping @Sendable (Result<_WebHTTPResponse, _WebHTTPFailure>) -> Void) {
        self.init(request: request, stream: nil, completion: completion)
    }

    /// With `stream`, the head and each piece of the body go to it as they arrive and the
    /// completion's response carries no body; without, the body is read whole.
    init?(request: _WebHTTPRequest, stream: _WebHTTPStreamEvents?,
          completion: @escaping @Sendable (Result<_WebHTTPResponse, _WebHTTPFailure>) -> Void) {
        guard let fetch = JSObject.global.fetch.function else { return nil }
        let options = JSObject.global.Object.function!.new()
        options.method = .string(request.method)
        let headers = JSObject.global.Object.function!.new()
        for (key, value) in request.headers { headers[dynamicMember: key] = .string(value) }
        options.headers = .object(headers)
        if let body = request.body, request.method != "GET", request.method != "HEAD" {
            options.body = JSTypedArray<UInt8>(body).jsValue
        }
        if let abort = JSObject.global.AbortController.function {
            let controller = abort.new()
            self.controller = controller
            options.signal = controller.signal
        }
        let finish: @Sendable (Result<_WebHTTPResponse, _WebHTTPFailure>) -> Void = { [weak self] result in
            guard let self, !self.done else { return }
            self.done = true
            if let clear = JSObject.global.clearTimeout.function { _ = clear(self.timeout) }
            completion(result)
        }
        // The timeout: abort after the interval; a rejection of the headers or of the body then
        // reports `.timedOut`; an abort the app asked for reports `.cancelled` (`cancelled` is
        // set by `cancel()` before the signal fires, so the two never swap).
        nonisolated(unsafe) var timedOut = false
        let cancelledFlag = _CancelFlag()
        self.cancelledFlag = cancelledFlag
        // A streamed body restarts the timeout with each piece, as Foundation's request timeout
        // is the longest wait for data, so a long download or event stream isn't cut off.
        nonisolated(unsafe) var restartTimeout: (() -> Void)?
        if request.timeout > 0, let setTimeout = JSObject.global.setTimeout.function, let controller {
            let fire = JSClosure { (_: [JSValue]) -> JSValue in timedOut = true; _ = controller.abort?(); return .undefined }
            closures.append(fire)
            timeout = setTimeout(fire, request.timeout * 1000)
            restartTimeout = { [weak self] in
                guard let self, !self.done, let clear = JSObject.global.clearTimeout.function else { return }
                _ = clear(self.timeout)
                self.timeout = setTimeout(fire, request.timeout * 1000)
            }
        }
        let onResponse = JSClosure { (arguments: [JSValue]) -> JSValue in
            guard let response = arguments.first?.object, let status = response.status.number else { finish(.failure(.unreachable("no response"))); return .undefined }
            let url = response.url.string ?? request.url
            var headers: [String: String] = [:]
            if let list = response.headers.object, let each = list.forEach.function {
                let collect = JSClosure { (pair: [JSValue]) -> JSValue in
                    if let value = pair.first?.string, let key = pair.dropFirst().first?.string { headers[key] = value }
                    return .undefined
                }
                _ = each(this: list, collect)   // synchronous: the pairs are collected before this returns
            }
            // The body can fail after the headers arrived: the timeout fired (-1001), the app
            // cancelled (-999), or the connection dropped (unreachable with the browser's reason).
            let onBytesError = JSClosure { (arguments: [JSValue]) -> JSValue in
                let error = arguments.first?.object
                let name = error?.name.string ?? ""
                if name == "AbortError" {
                    finish(.failure(cancelledFlag.value ? .cancelled : (timedOut ? .timedOut : .cancelled)))
                } else {
                    finish(.failure(.unreachable("the response body could not be read: " + (name.isEmpty ? "" : name + ": ") + (error?.message.string ?? ""))))
                }
                return .undefined
            }
            FetchTask.retained.append(onBytesError)
            if let stream {
                stream.head(url, Int(status), headers)
                // Each read hands over the next piece until the reader says it is done.
                guard let reader = response.body.object?.getReader?().object else {
                    finish(.success(_WebHTTPResponse(url: url, status: Int(status), headers: headers, body: [])))
                    return .undefined
                }
                nonisolated(unsafe) var readNext: (() -> Void)?
                let onRead = JSClosure { (arguments: [JSValue]) -> JSValue in
                    guard let result = arguments.first?.object, result.done.boolean != true else {
                        readNext = nil
                        finish(.success(_WebHTTPResponse(url: url, status: Int(status), headers: headers, body: [])))
                        return .undefined
                    }
                    if let value = result.value.object {
                        let bytes = JSTypedArray<UInt8>(unsafelyWrapping: value).withUnsafeBytes { Array($0) }
                        if !bytes.isEmpty { restartTimeout?(); stream.chunk(bytes) }
                    }
                    readNext?()
                    return .undefined
                }
                readNext = {
                    guard let promise = reader.read?().object else { finish(.failure(.unreachable("the response body could not be read"))); return }
                    _ = promise.then!(onRead, onBytesError)
                }
                FetchTask.retained.append(onRead)
                readNext?()
                return .undefined
            }
            guard let bytesPromise = response.arrayBuffer?().object else { finish(.success(_WebHTTPResponse(url: url, status: Int(status), headers: headers, body: []))); return .undefined }
            let onBytes = JSClosure { (bytes: [JSValue]) -> JSValue in
                var body: [UInt8] = []
                if let buffer = bytes.first?.object, let array = JSObject.global.Uint8Array.function?.new(buffer) {
                    body = JSTypedArray<UInt8>(unsafelyWrapping: array).withUnsafeBytes { Array($0) }
                }
                finish(.success(_WebHTTPResponse(url: url, status: Int(status), headers: headers, body: body)))
                return .undefined
            }
            _ = bytesPromise.then!(onBytes, onBytesError)
            FetchTask.retained.append(onBytes)
            return .undefined
        }
        let onError = JSClosure { [weak self] (arguments: [JSValue]) -> JSValue in
            let error = arguments.first?.object
            let name = error?.name.string ?? ""
            let message = error?.message.string ?? "fetch failed"
            let reason = (name.isEmpty ? "TypeError" : name) + ": " + message
            if name == "AbortError" {
                finish(.failure(cancelledFlag.value ? .cancelled : (timedOut ? .timedOut : .cancelled)))
            } else if !(JSObject.global.navigator.onLine.boolean ?? true) {
                finish(.failure(.notConnected))
            } else {
                finish(.failure(.unreachable(reason)))
            }
            _ = self
            return .undefined
        }
        closures.append(contentsOf: [onResponse, onError])
        _ = fetch(request.url, options).object?.then?(onResponse, onError)
    }

    func cancel() {
        guard !done else { return }
        cancelledFlag?.value = true
        _ = controller?.abort?()
    }

    private var cancelledFlag: _CancelFlag?
    nonisolated(unsafe) static var retained: [JSClosure] = []
}

final class _CancelFlag: @unchecked Sendable { var value = false }

/// One browser WebSocket behind a URLSessionWebSocketTask: binary messages as ArrayBuffers,
/// the browser's open, message, error and close events reported in order.
final class BrowserWebSocket: _WebSocketConnection, @unchecked Sendable {
    private let socket: JSObject

    /// `new WebSocket(url, protocols)`, null where it throws (a SyntaxError for an address it
    /// does not take).
    nonisolated(unsafe) private static let opener: JSObject? = {
        guard let make = JSObject.global.Function.function else { return nil }
        return try? make.throws.new("url", "protocols", "try { return new WebSocket(url, protocols); } catch (e) { return null; }")
    }()

    init?(url: String, protocols: [String], events: _WebSocketEvents) {
        guard let opener = Self.opener, let list = JSObject.global.Array.function?.new() else { return nil }
        for name in protocols { _ = list.push!(name) }
        guard let socket = opener(url, list).object else { return nil }
        self.socket = socket
        socket.binaryType = .string("arraybuffer")
        let onOpen = JSClosure { _ in
            events.opened(socket["protocol"].string ?? "")
            return .undefined
        }
        let onMessage = JSClosure { arguments in
            let data = arguments.first?.object?.data ?? .undefined
            if let text = data.string {
                events.received(.text(text))
            } else if let buffer = data.object, let array = JSObject.global.Uint8Array.function?.new(buffer) {
                events.received(.binary(JSTypedArray<UInt8>(unsafelyWrapping: array).withUnsafeBytes { Array($0) }))
            }
            return .undefined
        }
        let onError = JSClosure { _ in
            events.failed("the browser reported a WebSocket error")
            return .undefined
        }
        let onClose = JSClosure { arguments in
            let event = arguments.first?.object
            events.closed(Int(event?.code.number ?? 1006), event?.reason.string ?? "", event?.wasClean.boolean ?? false)
            return .undefined
        }
        // Kept for the page's life, as a fetch's are: the browser may fire `close` after the task
        // has let go of this socket.
        FetchTask.retained.append(contentsOf: [onOpen, onMessage, onError, onClose])
        socket.onopen = .object(onOpen)
        socket.onmessage = .object(onMessage)
        socket.onerror = .object(onError)
        socket.onclose = .object(onClose)
    }

    func send(_ frame: _WebSocketFrame) -> Bool {
        guard socket.readyState.number == 1 else { return false }   // OPEN
        switch frame {
        case .text(let text): _ = socket.send!(text)
        case .binary(let bytes): _ = socket.send!(JSTypedArray<UInt8>(bytes).jsValue)
        }
        return true
    }

    func close(code: Int, reason: String) {
        _ = socket.close!(code, reason)
    }
}
#endif
