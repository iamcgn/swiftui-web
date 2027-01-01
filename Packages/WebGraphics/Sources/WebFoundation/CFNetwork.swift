// CFNetwork's HTTP messages and socket streams on wasm, which Apple's Foundation re-exports.
// Starscream builds its WebSocket upgrade request and reads the server's answer with
// `CFHTTPMessage`, and opens its plain transport with `CFStreamCreatePairWithSocketToHost`.
//
// A message is real here: it is built from a method, URL and headers or a status line, parsed
// from bytes as they arrive (the header is complete at the blank line, and later bytes are the
// body), and serialized back to HTTP/1.1 text. A page has no sockets, so a socket stream pair
// opens into an error (`ENETDOWN`), as streams on a device with no network do. That socket pair
// is a stub only in a page, and warns once; the desktop app could open real sockets later.
#if os(WASI)

/// A value a Core Foundation Create or Copy function hands back. Apple's is an `Unmanaged`
/// reference; Core Foundation's value types are Swift values here (`CFData` is `Data`), so the
/// value itself is held and `takeRetainedValue()` returns it.
public struct _CFReturn<Value> {
    let value: Value
    public func takeRetainedValue() -> Value { value }
    public func takeUnretainedValue() -> Value { value }
    // `Unmanaged`'s reference counting, which a value here doesn't need: EhPanda's
    // `CFHTTPMessageCopyRequestURL(self)?.autorelease().takeUnretainedValue()`.
    public func retain() -> _CFReturn<Value> { self }
    public func release() {}
    public func autorelease() -> _CFReturn<Value> { self }
}

extension _CFReturn: Sendable where Value: Sendable {}

// MARK: - HTTP messages

public let kCFHTTPVersion1_0: CFString = "HTTP/1.0"
public let kCFHTTPVersion1_1: CFString = "HTTP/1.1"
public let kCFHTTPVersion2_0: CFString = "HTTP/2.0"
public let kCFHTTPVersion3_0: CFString = "HTTP/3.0"

/// An HTTP request or response: its start line, headers and body.
public final class CFHTTPMessage: @unchecked Sendable {
    let isRequest: Bool
    var method: String?
    var url: URL?
    var version: String
    var statusCode: Int
    var statusDescription: String?
    /// The headers in the order they were set or read; names keep their case.
    var headers: [(name: String, value: String)] = []
    var body = Data()
    /// Bytes read but not yet parsed into the header.
    private var pending: [UInt8] = []
    private(set) var headerComplete: Bool
    private(set) var malformed = false

    init(request method: String, url: URL, version: String) {
        isRequest = true
        self.method = method
        self.url = url
        self.version = version
        statusCode = 0
        headerComplete = true
    }

    init(response statusCode: Int, description: String?, version: String) {
        isRequest = false
        self.version = version
        self.statusCode = statusCode
        statusDescription = description
        headerComplete = true
    }

    init(empty isRequest: Bool) {
        self.isRequest = isRequest
        version = kCFHTTPVersion1_1 as String
        statusCode = 0
        headerComplete = false
    }

    func index(of name: String) -> Int? {
        let lowered = name.lowercased()
        return headers.firstIndex { $0.name.lowercased() == lowered }
    }

    func set(_ name: String, _ value: String?) {
        let existing = index(of: name)
        switch (existing, value) {
        case (let index?, let value?): headers[index].value = value
        case (let index?, nil): headers.remove(at: index)
        case (nil, let value?): headers.append((name, value))
        case (nil, nil): break
        }
    }

    /// Reads `bytes`: into the header until its blank line, then into the body. False once the
    /// header's text is not HTTP.
    func append(_ bytes: [UInt8]) -> Bool {
        guard !malformed else { return false }
        guard !headerComplete else {
            body.append(contentsOf: bytes)
            return true
        }
        pending += bytes
        guard let end = Self.blankLine(in: pending) else { return true }
        let head = Array(pending[..<end])
        let rest = Array(pending[(end + 4)...])
        pending = []
        guard parseHead(head) else {
            malformed = true
            return false
        }
        headerComplete = true
        body.append(contentsOf: rest)
        return true
    }

    /// Where the first `\r\n\r\n` starts.
    private static func blankLine(in bytes: [UInt8]) -> Int? {
        guard bytes.count >= 4 else { return nil }
        for index in 0...(bytes.count - 4)
        where bytes[index] == 13 && bytes[index + 1] == 10 && bytes[index + 2] == 13 && bytes[index + 3] == 10 {
            return index
        }
        return nil
    }

    private func parseHead(_ head: [UInt8]) -> Bool {
        var lines: [[UInt8]] = [[]]
        var index = 0
        while index < head.count {
            if head[index] == 13, index + 1 < head.count, head[index + 1] == 10 {
                lines.append([])
                index += 2
            } else {
                lines[lines.count - 1].append(head[index])
                index += 1
            }
        }
        let start = Self.fields(of: lines[0], limit: 3)
        guard start.count >= 2 else { return false }
        if isRequest {
            method = start[0]
            version = start.count > 2 ? start[2] : kCFHTTPVersion1_0 as String
            url = URL(string: start[1])
        } else {
            guard start[0].hasPrefix("HTTP/"), let code = Int(start[1]) else { return false }
            version = start[0]
            statusCode = code
            statusDescription = start.count > 2 ? start[2] : nil
        }
        for line in lines.dropFirst() where !line.isEmpty {
            guard let colon = line.firstIndex(of: 58) else { return false }
            let name = String(decoding: line[..<colon], as: UTF8.self)
            let value = String(decoding: Self.trimmed(line[(colon + 1)...]), as: UTF8.self)
            if let existing = self.index(of: name) {
                headers[existing].value += ", " + value
            } else {
                headers.append((name, value))
            }
        }
        return true
    }

    /// The start line's fields: split at spaces, the last one keeping its own spaces.
    private static func fields(of line: [UInt8], limit: Int) -> [String] {
        var result: [String] = []
        var current: [UInt8] = []
        for byte in line {
            if byte == 32, result.count < limit - 1 {
                if !current.isEmpty { result.append(String(decoding: current, as: UTF8.self)) }
                current = []
            } else {
                current.append(byte)
            }
        }
        if !current.isEmpty { result.append(String(decoding: current, as: UTF8.self)) }
        return result
    }

    private static func trimmed(_ bytes: ArraySlice<UInt8>) -> ArraySlice<UInt8> {
        var slice = bytes
        while let first = slice.first, first == 32 || first == 9 { slice = slice.dropFirst() }
        while let last = slice.last, last == 32 || last == 9 { slice = slice.dropLast() }
        return slice
    }

    /// The message as HTTP/1.1 text: start line, headers, blank line, body.
    func serialized() -> Data {
        var text: String
        if isRequest {
            text = (method ?? "GET") + " " + Self.target(of: url) + " " + version + "\r\n"
        } else {
            text = version + " " + String(statusCode) + " " + (statusDescription ?? Self.reason(for: statusCode)) + "\r\n"
        }
        for header in headers { text += header.name + ": " + header.value + "\r\n" }
        text += "\r\n"
        var data = Data(Array(text.utf8))
        data.append(body)
        return data
    }

    /// The request target: the URL's path and query, `/` for none.
    private static func target(of url: URL?) -> String {
        guard let url else { return "/" }
        var path = url.path
        if path.isEmpty { path = "/" }
        if let query = url.query { path += "?" + query }
        return path
    }

    static func reason(for code: Int) -> String {
        switch code {
        case 100: "Continue"
        case 101: "Switching Protocols"
        case 200: "OK"
        case 201: "Created"
        case 202: "Accepted"
        case 204: "No Content"
        case 301: "Moved Permanently"
        case 302: "Found"
        case 304: "Not Modified"
        case 400: "Bad Request"
        case 401: "Unauthorized"
        case 403: "Forbidden"
        case 404: "Not Found"
        case 426: "Upgrade Required"
        case 500: "Internal Server Error"
        case 503: "Service Unavailable"
        default: "Unknown"
        }
    }
}

/// A request for `url`, with no headers or body yet.
public func CFHTTPMessageCreateRequest(_ alloc: CFAllocator?, _ requestMethod: CFString, _ url: CFURL,
                                       _ httpVersion: CFString) -> Unmanaged<CFHTTPMessage> {
    .passRetained(CFHTTPMessage(request: requestMethod as String, url: url, version: httpVersion as String))
}

/// A response with `statusCode`, and its standard reason phrase when `statusDescription` is nil.
public func CFHTTPMessageCreateResponse(_ alloc: CFAllocator?, _ statusCode: CFIndex, _ statusDescription: CFString?,
                                        _ httpVersion: CFString) -> Unmanaged<CFHTTPMessage> {
    .passRetained(CFHTTPMessage(response: statusCode, description: statusDescription.map { $0 as String }, version: httpVersion as String))
}

/// A message to fill from bytes with `CFHTTPMessageAppendBytes`.
public func CFHTTPMessageCreateEmpty(_ alloc: CFAllocator?, _ isRequest: Bool) -> Unmanaged<CFHTTPMessage> {
    .passRetained(CFHTTPMessage(empty: isRequest))
}

/// Parses `numBytes` more bytes into the message; false when they are not HTTP.
public func CFHTTPMessageAppendBytes(_ message: CFHTTPMessage, _ newBytes: UnsafePointer<UInt8>, _ numBytes: CFIndex) -> Bool {
    message.append(Array(UnsafeBufferPointer(start: newBytes, count: max(0, numBytes))))
}

/// Whether the message's header has been read to its blank line.
public func CFHTTPMessageIsHeaderComplete(_ message: CFHTTPMessage) -> Bool { message.headerComplete }

public func CFHTTPMessageIsRequest(_ message: CFHTTPMessage) -> Bool { message.isRequest }

/// Sets a header, replacing one of the same name in any case; nil removes it.
public func CFHTTPMessageSetHeaderFieldValue(_ message: CFHTTPMessage, _ headerField: CFString, _ value: CFString?) {
    message.set(headerField as String, value.map { $0 as String })
}

/// A header's value, looked up in any case.
public func CFHTTPMessageCopyHeaderFieldValue(_ message: CFHTTPMessage, _ headerField: CFString) -> _CFReturn<CFString>? {
    message.index(of: headerField as String).map { _CFReturn(value: message.headers[$0].value as CFString) }
}

/// Every header, by name.
public func CFHTTPMessageCopyAllHeaderFields(_ message: CFHTTPMessage) -> _CFReturn<CFDictionary>? {
    guard message.headerComplete else { return nil }
    var fields: [String: Any] = [:]
    for header in message.headers { fields[header.name] = header.value }
    return _CFReturn(value: _cfDictionary(fields))
}

public func CFHTTPMessageSetBody(_ message: CFHTTPMessage, _ bodyData: CFData) { message.body = bodyData }

public func CFHTTPMessageCopyBody(_ message: CFHTTPMessage) -> _CFReturn<CFData>? {
    message.headerComplete ? _CFReturn(value: message.body) : nil
}

/// The whole message as bytes; nil until its header is complete.
public func CFHTTPMessageCopySerializedMessage(_ message: CFHTTPMessage) -> _CFReturn<CFData>? {
    message.headerComplete ? _CFReturn(value: message.serialized()) : nil
}

public func CFHTTPMessageCopyVersion(_ message: CFHTTPMessage) -> _CFReturn<CFString> { _CFReturn(value: message.version as CFString) }

/// A request's method; nil for a response.
public func CFHTTPMessageCopyRequestMethod(_ message: CFHTTPMessage) -> _CFReturn<CFString>? {
    message.isRequest ? message.method.map { _CFReturn(value: $0 as CFString) } : nil
}

/// A request's URL; nil for a response.
public func CFHTTPMessageCopyRequestURL(_ message: CFHTTPMessage) -> _CFReturn<CFURL>? {
    message.isRequest ? message.url.map { _CFReturn(value: $0) } : nil
}

/// A response's status code; 0 for a request.
public func CFHTTPMessageGetResponseStatusCode(_ response: CFHTTPMessage) -> CFIndex { response.statusCode }

/// A response's status line, such as `HTTP/1.1 200 OK`; nil for a request.
public func CFHTTPMessageCopyResponseStatusLine(_ response: CFHTTPMessage) -> _CFReturn<CFString>? {
    guard !response.isRequest else { return nil }
    let reason = response.statusDescription ?? CFHTTPMessage.reason(for: response.statusCode)
    return _CFReturn(value: (response.version + " " + String(response.statusCode) + " " + reason) as CFString)
}

// MARK: - Socket streams

/// Core Foundation's stream types are Foundation's streams, as on Apple platforms.
public typealias CFReadStream = InputStream
public typealias CFWriteStream = OutputStream

/// A stream property's name, as the CF stream functions take it.
public struct CFStreamPropertyKey: Hashable, RawRepresentable, Sendable {
    public let rawValue: CFString
    public init(rawValue: CFString) { self.rawValue = rawValue }
    public init(_ rawValue: CFString) { self.rawValue = rawValue }
    /// From a `kCFStream...` name, which is a `Stream.PropertyKey` here.
    public init(rawValue key: Stream.PropertyKey) { rawValue = key.rawValue as CFString }
    public init(_ key: Stream.PropertyKey) { rawValue = key.rawValue as CFString }
    var key: Stream.PropertyKey { Stream.PropertyKey(rawValue: rawValue as String) }
}

// The property names. On Apple platforms each is a CFString that bridges to a
// `Stream.PropertyKey`. With the Objective-C runtime they are the same here: CF strings
// (NSString), so `kCFStreamPropertySSLSettings as String` and `key as Stream.PropertyKey` both
// convert (EhPanda's domain fronting writes each). Without it a CF string is a String, which can't
// convert to the key type, so each is the key itself and `kCFStreamPropertySSLPeerTrust as
// Stream.PropertyKey` is the same value.
#if canImport(ObjectiveC)
public let kCFStreamPropertySocketSecurityLevel: CFString = "kCFStreamPropertySocketSecurityLevel"
public let kCFStreamPropertySSLSettings: CFString = "kCFStreamPropertySSLSettings"
public let kCFStreamPropertySSLPeerTrust: CFString = "kCFStreamPropertySSLPeerTrust"
public let kCFStreamPropertySSLContext: CFString = "kCFStreamPropertySSLContext"
public let kCFStreamPropertyShouldCloseNativeSocket: CFString = "kCFStreamPropertyShouldCloseNativeSocket"
public let kCFStreamPropertySocketRemoteHostName: CFString = "kCFStreamPropertySocketRemoteHostName"
public let kCFStreamPropertySocketRemotePortNumber: CFString = "kCFStreamPropertySocketRemotePortNumber"
public let kCFStreamNetworkServiceType: CFString = "kCFStreamNetworkServiceType"
public let kCFStreamSSLPeerName: CFString = "kCFStreamSSLPeerName"
public let kCFStreamSSLValidatesCertificateChain: CFString = "kCFStreamSSLValidatesCertificateChain"
public let kCFStreamSSLLevel: CFString = "kCFStreamSSLLevel"
#else
public let kCFStreamPropertySocketSecurityLevel = Stream.PropertyKey("kCFStreamPropertySocketSecurityLevel")
public let kCFStreamPropertySSLSettings = Stream.PropertyKey("kCFStreamPropertySSLSettings")
public let kCFStreamPropertySSLPeerTrust = Stream.PropertyKey("kCFStreamPropertySSLPeerTrust")
public let kCFStreamPropertySSLContext = Stream.PropertyKey("kCFStreamPropertySSLContext")
public let kCFStreamPropertyShouldCloseNativeSocket = Stream.PropertyKey("kCFStreamPropertyShouldCloseNativeSocket")
public let kCFStreamPropertySocketRemoteHostName = Stream.PropertyKey("kCFStreamPropertySocketRemoteHostName")
public let kCFStreamPropertySocketRemotePortNumber = Stream.PropertyKey("kCFStreamPropertySocketRemotePortNumber")
public let kCFStreamNetworkServiceType = Stream.PropertyKey("kCFStreamNetworkServiceType")
public let kCFStreamSSLPeerName = Stream.PropertyKey("kCFStreamSSLPeerName")
public let kCFStreamSSLValidatesCertificateChain = Stream.PropertyKey("kCFStreamSSLValidatesCertificateChain")
public let kCFStreamSSLLevel = Stream.PropertyKey("kCFStreamSSLLevel")
#endif

// The security levels a socket stream may ask for.
public let kCFStreamSocketSecurityLevelNone: CFString = "kCFStreamSocketSecurityLevelNone"
public let kCFStreamSocketSecurityLevelSSLv2: CFString = "kCFStreamSocketSecurityLevelSSLv2"
public let kCFStreamSocketSecurityLevelSSLv3: CFString = "kCFStreamSocketSecurityLevelSSLv3"
public let kCFStreamSocketSecurityLevelTLSv1: CFString = "kCFStreamSocketSecurityLevelTLSv1"
public let kCFStreamSocketSecurityLevelNegotiatedSSL: CFString = "kCFStreamSocketSecurityLevelNegotiatedSSL"

/// A read stream that sends `request` and reads its response, as Core Foundation's deprecated
/// HTTP stream does. A page has no sockets, so it opens into an error, as a device with no
/// network's does; URLSession is the way a page makes the request.
public func CFReadStreamCreateForHTTPRequest(_ alloc: CFAllocator?, _ request: CFHTTPMessage) -> Unmanaged<CFReadStream> {
    let input = InputStream(data: Data())
    input._openFailure = NSError(domain: NSPOSIXErrorDomain, code: 50, userInfo: [NSLocalizedDescriptionKey: "Network is down"])
    return .passRetained(input)
}

/// A read and write stream to `host` on `port`. A page has no sockets, so both open into an
/// error, as a device with no network's do.
public func CFStreamCreatePairWithSocketToHost(_ alloc: CFAllocator?, _ host: CFString, _ port: UInt32,
                                               _ readStream: UnsafeMutablePointer<Unmanaged<CFReadStream>?>?,
                                               _ writeStream: UnsafeMutablePointer<Unmanaged<CFWriteStream>?>?) {
    // Stub only (SwiftUI Web): a page can't open a TCP socket, so neither stream ever connects.
    _WebStub.pageOnly("CFStreamCreatePairWithSocketToHost(_:_:_:_:_:)", "both streams open into an ENETDOWN error")
    let failure = NSError(domain: NSPOSIXErrorDomain, code: 50, userInfo: [NSLocalizedDescriptionKey: "Network is down"])
    let input = InputStream(data: Data())
    input._openFailure = failure
    input.properties[kCFStreamPropertySocketRemoteHostName as Stream.PropertyKey] = host as String
    let output = OutputStream(toMemory: ())
    output._openFailure = failure
    output.properties[kCFStreamPropertySocketRemoteHostName as Stream.PropertyKey] = host as String
    readStream?.pointee = .passRetained(input)
    writeStream?.pointee = .passRetained(output)
}

#if !canImport(ObjectiveC)
/// The same, for a host given as an `NSString` (Starscream's `host as NSString`); with the
/// runtime a `CFString` is an `NSString`, so the one above takes it.
@_disfavoredOverload
public func CFStreamCreatePairWithSocketToHost(_ alloc: CFAllocator?, _ host: NSString, _ port: UInt32,
                                               _ readStream: UnsafeMutablePointer<Unmanaged<CFReadStream>?>?,
                                               _ writeStream: UnsafeMutablePointer<Unmanaged<CFWriteStream>?>?) {
    CFStreamCreatePairWithSocketToHost(alloc, host.string, port, readStream, writeStream)
}
#else
/// A stream property's name bridges to the string object, as Foundation's does on Apple's
/// platforms, so a CF string constant converts with `as Stream.PropertyKey` (EhPanda).
extension Stream.PropertyKey: _ObjectiveCBridgeable {
    public typealias _ObjectiveCType = NSString
    public func _bridgeToObjectiveC() -> NSString { NSString(string: rawValue) }
    public static func _forceBridgeFromObjectiveC(_ source: NSString, result: inout Stream.PropertyKey?) { result = Stream.PropertyKey(rawValue: source.string) }
    public static func _conditionallyBridgeFromObjectiveC(_ source: NSString, result: inout Stream.PropertyKey?) -> Bool {
        result = Stream.PropertyKey(rawValue: source.string)
        return true
    }
    public static func _unconditionallyBridgeFromObjectiveC(_ source: NSString?) -> Stream.PropertyKey { Stream.PropertyKey(rawValue: source?.string ?? "") }
}
#endif

@discardableResult
public func CFReadStreamSetProperty(_ stream: CFReadStream, _ propertyName: CFStreamPropertyKey, _ propertyValue: Any?) -> Bool {
    stream.setProperty(propertyValue, forKey: propertyName.key)
}

@discardableResult
public func CFWriteStreamSetProperty(_ stream: CFWriteStream, _ propertyName: CFStreamPropertyKey, _ propertyValue: Any?) -> Bool {
    stream.setProperty(propertyValue, forKey: propertyName.key)
}

public func CFReadStreamCopyProperty(_ stream: CFReadStream, _ propertyName: CFStreamPropertyKey) -> AnyObject? {
    stream.property(forKey: propertyName.key).map { $0 as AnyObject }
}

public func CFWriteStreamCopyProperty(_ stream: CFWriteStream, _ propertyName: CFStreamPropertyKey) -> AnyObject? {
    stream.property(forKey: propertyName.key).map { $0 as AnyObject }
}

/// The queue a stream's delegate hears its events on; nil stops them.
public func CFReadStreamSetDispatchQueue(_ stream: CFReadStream, _ queue: DispatchQueue?) { stream._eventQueue = queue }

/// The queue a stream's delegate hears its events on; nil stops them.
public func CFWriteStreamSetDispatchQueue(_ stream: CFWriteStream, _ queue: DispatchQueue?) { stream._eventQueue = queue }

@discardableResult public func CFReadStreamOpen(_ stream: CFReadStream) -> Bool {
    stream.open()
    return stream.streamStatus != .error
}

@discardableResult public func CFWriteStreamOpen(_ stream: CFWriteStream) -> Bool {
    stream.open()
    return stream.streamStatus != .error
}

public func CFReadStreamClose(_ stream: CFReadStream) { stream.close() }
public func CFWriteStreamClose(_ stream: CFWriteStream) { stream.close() }
#endif
