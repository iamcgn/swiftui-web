// The networking WebFoundation gives a page but can't carry out, a stub only in a page: descriptor
// read and write sources (Dispatch.swift), background sessions, resume data and suspending a
// transfer in flight (URLSession.swift), a WebSocket's extra handshake headers, close codes and
// pings (URLSessionWebSocketTask.swift), CF socket streams (CFNetwork.swift), a Secure Transport
// context (Trust.swift) and host lookups (HostLookup.swift). Each answers as before and warns once.
// The fake hosts answer at once or never (the Node runner cannot wait for the loop), each test
// puts back the host it found, and none awaits while one is installed.
#if os(WASI)
import Testing
import WASILibc
import WebFoundation

@Suite(.serialized) struct WebFoundationPageStubTests {
    final class Box<Value>: @unchecked Sendable { var value: Value; init(_ value: Value) { self.value = value } }

    @Test func descriptorSourcesNeverFireAndWarn() {
        let fired = Box(0)
        let read = DispatchSource.makeReadSource(fileDescriptor: 3, queue: .main)
        read.setEventHandler { fired.value += 1 }
        read.resume()
        #expect(read.handle == 3 && read.data == 0 && fired.value == 0)
        read.cancel()
        #expect(read.isCancelled)
        #expect(_WebStub.hasWarned("DispatchSource.makeReadSource(fileDescriptor:queue:)"))

        let write = DispatchSource.makeWriteSource(fileDescriptor: 4, queue: .main)
        write.setEventHandler { fired.value += 1 }
        write.resume()
        #expect(write.handle == 4 && write.data == 0 && fired.value == 0)
        write.cancel()
        #expect(write.isCancelled)
        #expect(_WebStub.hasWarned("DispatchSource.makeWriteSource(fileDescriptor:queue:)"))
    }

    @Test func aBackgroundConfigurationIsADefaultOneAndWarns() {
        let configuration = URLSessionConfiguration.background(withIdentifier: "com.example.page-stub")
        #expect(configuration.identifier == nil)
        #expect(_WebStub.hasWarned("URLSessionConfiguration.background(withIdentifier:)"))
    }

    @Test func resumeDataIsNeverProducedOrReadAndWarns() {
        let download = URLSession.shared.downloadTask(with: URL(string: "https://files.example/big.zip")!)
        let produced = Box<[Data?]>([])
        download.cancel { produced.value.append($0) }
        #expect(produced.value.count == 1 && produced.value[0] == nil && download.state == .completed)
        #expect(_WebStub.hasWarned("URLSessionDownloadTask.cancel(byProducingResumeData:)"))

        let resumed = URLSession.shared.downloadTask(withResumeData: Data([1, 2, 3]))
        #expect(resumed.state == .completed && (resumed.error as? URLError)?.code == .cannotDecodeContentData)
        let errors = Box<[Error?]>([])
        let handled = URLSession.shared.downloadTask(withResumeData: Data([1, 2, 3])) { _, _, error in errors.value.append(error) }
        let firstError = errors.value.first ?? nil
        #expect(handled.state == .completed && errors.value.count == 1)
        #expect((firstError as? URLError)?.code == .cannotDecodeContentData)
        #expect(_WebStub.hasWarned("URLSession.downloadTask(withResumeData:)"))
    }

    @Test func suspendingATransferInFlightOnlyMarksItAndWarns() {
        final class Host: _WebHTTPTask, @unchecked Sendable { func cancel() {} }
        let previous = (send: _WebHTTPHost.send, stream: _WebHTTPHost.stream)
        // A host that takes the request and never answers: the fetch stays in flight.
        _WebHTTPHost.send = { _, _ in Host() }
        _WebHTTPHost.stream = nil
        defer { _WebHTTPHost.send = previous.send; _WebHTTPHost.stream = previous.stream }
        let download = URLSession.shared.downloadTask(with: URL(string: "https://files.example/big.zip")!)
        download.resume()
        #expect(download.state == .running)
        download.suspend()
        #expect(download.state == .suspended)
        #expect(_WebStub.hasWarned("URLSessionTask.suspend()"))
        download.cancel()
    }

    @Test func extraHandshakeHeadersAreNotSentAndWarn() {
        var request = URLRequest(url: URL(string: "wss://relay.example/feed")!)
        request.setValue("Bearer token", forHTTPHeaderField: "Authorization")
        request.setValue("chat", forHTTPHeaderField: "Sec-WebSocket-Protocol")
        let task = URLSession.shared.webSocketTask(with: request)
        #expect(task.state == .suspended && task.currentRequest?.value(forHTTPHeaderField: "Authorization") == "Bearer token")
        #expect(_WebStub.hasWarned("URLSession.webSocketTask(with:)"))
        task.cancel()
    }

    @Test func aCloseCodeTheBrowserRefusesKeepsTheAppsCodeAndWarns() {
        let task = URLSession.shared.webSocketTask(with: URL(string: "wss://relay.example/feed")!)
        task.cancel(with: .goingAway, reason: nil)
        #expect(task.closeCode == .goingAway && task.state == .completed)
        #expect(_WebStub.hasWarned("URLSessionWebSocketTask.cancel(with:reason:)"))
    }

    @Test func aPingIsAnsweredAtOnceAndWarns() {
        final class Socket: _WebSocketConnection, @unchecked Sendable {
            func send(_ frame: _WebSocketFrame) -> Bool { true }
            func close(code: Int, reason: String) {}
        }
        let previous = _WebSocketHost.open
        let events = Box<_WebSocketEvents?>(nil)
        _WebSocketHost.open = { _, _, reported in events.value = reported; return Socket() }
        defer { _WebSocketHost.open = previous }
        let task = URLSession.shared.webSocketTask(with: URL(string: "wss://relay.example/feed")!)
        task.resume()
        events.value?.opened("")
        let pongs = Box(0)
        task.sendPing { error in if error == nil { pongs.value += 1 } }
        #expect(pongs.value == 1 && task.state == .running)
        #expect(_WebStub.hasWarned("URLSessionWebSocketTask.sendPing(pongReceiveHandler:)"))
        task.cancel(with: .normalClosure, reason: nil)
    }

    @Test func aSocketStreamPairOpensIntoAnErrorAndWarns() throws {
        var read: Unmanaged<CFReadStream>?
        var write: Unmanaged<CFWriteStream>?
        CFStreamCreatePairWithSocketToHost(nil, "mail.example.org" as CFString, 143, &read, &write)
        let input = try #require(read).takeRetainedValue()
        let output = try #require(write).takeRetainedValue()
        let inputOpened = CFReadStreamOpen(input)
        let outputOpened = CFWriteStreamOpen(output)
        #expect(!inputOpened && input.streamStatus == .error && (input.streamError as? NSError)?.code == 50)
        #expect(!outputOpened && output.streamStatus == .error)
        #expect(_WebStub.hasWarned("CFStreamCreatePairWithSocketToHost(_:_:_:_:_:)"))
    }

    @Test func aSecureTransportContextOnlyKeepsItsPeerNameAndWarns() throws {
        let context = try #require(SSLCreateContext(nil, .clientSide, .streamType))
        let name = "mail.example.org"
        let named = name.withCString { SSLSetPeerDomainName(context, $0, name.utf8.count) }
        var length = 0
        let got = SSLGetPeerDomainNameLength(context, &length)
        #expect(named == 0 && got == 0 && length == name.utf8.count)
        #expect(_WebStub.hasWarned("SSLCreateContext(_:_:_:)"))
    }

    /// Both lookups, for any name and the IPv4 family (2).
    @Test func hostLookupsFindNothingAndWarn() {
        let found = "mail.example.org".withCString { gethostbyname($0) }
        #expect(found == nil)
        #expect(_WebStub.hasWarned("gethostbyname(_:)"))
        let found2 = "mail.example.org".withCString { gethostbyname2($0, 2) }
        #expect(found2 == nil)
        #expect(_WebStub.hasWarned("gethostbyname2(_:_:)"))
    }
}
#endif
