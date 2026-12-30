// The URLSession pieces Alamofire builds on (its requests, uploads, downloads and streams), over a
// host that answers at once: tasks that key a dictionary, download and upload tasks with handlers
// and with a delegate, a streamed upload's body asked of the delegate, bound streams, the
// credential store, certificate trust built by hand, and the browser's online state.
#if os(WASI)
import Testing
import WebFoundation

@Suite(.serialized) struct WasmNetworkingTests {
    final class Host: _WebHTTPTask, @unchecked Sendable { func cancel() {} }

    /// Answers every request with `body`, recording what was sent.
    final class Echo: @unchecked Sendable {
        var sent: [_WebHTTPRequest] = []
        func install(_ body: String = "ok") {
            _WebHTTPHost.send = { [self] request, completion in
                sent.append(request)
                completion(.success(_WebHTTPResponse(url: request.url, status: 200, headers: ["Content-Type": "text/plain"], body: Array(body.utf8))))
                return Host()
            }
        }
    }

    @Test func tasksKeyDictionariesAndSuspend() {
        let echo = Echo(); echo.install(); defer { _WebHTTPHost.send = nil }
        let session = URLSession(configuration: .default)
        let first = session.dataTask(with: URL(string: "https://api.example/a")!) { _, _, _ in }
        let second = session.dataTask(with: URL(string: "https://api.example/b")!) { _, _, _ in }
        let requests: [URLSessionTask: String] = [first: "a", second: "b"]
        #expect(requests[first] == "a" && requests[second] == "b" && first != second)
        first.resume()
        #expect(first.state == .completed)
        second.suspend()
        #expect(second.state == .suspended && echo.sent.count == 1)
        #expect(session.configuration.urlCredentialStorage === URLCredentialStorage.shared)
        #expect(NSURLSessionTransferSizeUnknown == -1 && URLSessionTaskMetrics().taskInterval.duration == 0)
    }

    @Test func downloadAndUploadTasksWithHandlers() throws {
        let echo = Echo(); echo.install("downloaded"); defer { _WebHTTPHost.send = nil }
        let session = URLSession(configuration: .default)
        nonisolated(unsafe) var contents: String?
        nonisolated(unsafe) var kept: URL?
        session.downloadTask(with: URL(string: "https://files.example/report.txt")!) { file, response, error in
            kept = file
            contents = file.flatMap { try? Data(contentsOf: $0) }.map { String(decoding: $0, as: UTF8.self) }
            #expect((response as? HTTPURLResponse)?.statusCode == 200 && error == nil)
        }.resume()
        #expect(contents == "downloaded")
        // Removed once the handler returned, as Foundation removes it.
        #expect(kept.map { (try? $0.checkResourceIsReachable()) == nil } == true)

        var request = URLRequest(url: URL(string: "https://api.example/upload")!)
        request.httpMethod = "PUT"
        nonisolated(unsafe) var answer: Data?
        let upload = session.uploadTask(with: request, from: Data("body".utf8)) { data, _, _ in answer = data }
        upload.resume()
        #expect(echo.sent.last?.method == "PUT" && echo.sent.last?.body == Array("body".utf8) && answer == Data("downloaded".utf8))

        let file = FileManager.default.temporaryDirectory.appendingPathComponent("part.bin")
        try Data([1, 2, 3]).write(to: file)
        #expect(try file.checkPromisedItemIsReachable())
        session.uploadTask(with: URLRequest(url: URL(string: "https://api.example/file")!), fromFile: file) { _, _, _ in }.resume()
        #expect(echo.sent.last?.method == "POST" && echo.sent.last?.body == [1, 2, 3])

        nonisolated(unsafe) var missing: Error?
        _ = session.uploadTask(with: request, fromFile: FileManager.default.temporaryDirectory.appendingPathComponent("none")) { _, _, error in missing = error }
        #expect((missing as? URLError)?.code == .fileDoesNotExist)

        nonisolated(unsafe) var resumeData: Data? = Data([0])
        let download = session.downloadTask(with: URL(string: "https://files.example/big")!) { _, _, _ in }
        download.cancel { resumeData = $0 }
        #expect(resumeData == nil && (download.error as? URLError)?.code == .cancelled)
    }

    @Test func delegatedDownloadsAndStreamedUploads() {
        final class Delegate: NSObject, URLSessionDownloadDelegate, URLSessionDataDelegate {
            var events: [String] = []
            func urlSession(_ session: URLSession, didCreateTask task: URLSessionTask) {
                events.append("created")
            }
            func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                            totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
                events.append("wrote \(totalBytesWritten)")
            }
            func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
                events.append("file " + String(decoding: (try? Data(contentsOf: location)) ?? Data(), as: UTF8.self))
            }
            func urlSession(_ session: URLSession, task: URLSessionTask, needNewBodyStream completionHandler: @escaping @Sendable (InputStream?) -> Void) {
                events.append("stream")
                completionHandler(InputStream(data: Data("streamed".utf8)))
            }
            func urlSession(_ session: URLSession, task: URLSessionTask, didSendBodyData bytesSent: Int64, totalBytesSent: Int64,
                            totalBytesExpectedToSend: Int64) {
                events.append("sent \(totalBytesSent)")
            }
            func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
                events.append("data " + String(decoding: data, as: UTF8.self))
            }
            func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
                events.append("complete \((error as? URLError)?.errorCode ?? 0)")
            }
        }
        let echo = Echo(); echo.install("hello"); defer { _WebHTTPHost.send = nil }
        let delegate = Delegate()
        let session = URLSession(configuration: .default, delegate: delegate, delegateQueue: .main)
        session.downloadTask(with: URL(string: "https://files.example/hello")!).resume()
        #expect(delegate.events == ["created", "wrote 5", "file hello", "complete 0"])

        delegate.events = []
        session.uploadTask(withStreamedRequest: URLRequest(url: URL(string: "https://api.example/stream")!)).resume()
        #expect(delegate.events == ["created", "stream", "sent 8", "data hello", "complete 0"])
        #expect(echo.sent.last?.body == Array("streamed".utf8) && echo.sent.last?.method == "POST")

        delegate.events = []
        session.uploadTask(with: URLRequest(url: URL(string: "https://api.example/up")!), from: Data("abc".utf8)).resume()
        #expect(delegate.events == ["created", "sent 3", "data hello", "complete 0"])
    }

    /// A host that reads the body as it arrives: the head, then the body in two pieces.
    final class Streamer: @unchecked Sendable {
        func install(_ pieces: [String] = ["hel", "lo"]) {
            _WebHTTPHost.stream = { request, events in
                let length = pieces.reduce(0) { $0 + $1.utf8.count }
                events.head(request.url, 200, ["Content-Type": "text/plain", "Content-Length": String(length)])
                for piece in pieces { events.chunk(Array(piece.utf8)) }
                events.end(nil)
                return Host()
            }
        }
    }

    @Test func delegatesHearTheBodyAsItArrives() async throws {
        final class Delegate: NSObject, URLSessionDownloadDelegate, URLSessionDataDelegate {
            var events: [String] = []
            func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                            completionHandler: @escaping @Sendable (URLSession.ResponseDisposition) -> Void) {
                events.append("response \((response as? HTTPURLResponse)?.statusCode ?? 0)")
                completionHandler(.allow)
            }
            func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
                events.append("data " + String(decoding: data, as: UTF8.self))
            }
            func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                            totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
                events.append("wrote \(bytesWritten) \(totalBytesWritten)/\(totalBytesExpectedToWrite)")
            }
            func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
                events.append("file " + String(decoding: (try? Data(contentsOf: location)) ?? Data(), as: UTF8.self))
            }
            func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
                events.append("complete \((error as? URLError)?.errorCode ?? 0)")
            }
        }
        Streamer().install()
        defer { _WebHTTPHost.stream = nil }
        let delegate = Delegate()
        let session = URLSession(configuration: .default, delegate: delegate, delegateQueue: .main)
        let data = session.dataTask(with: URL(string: "https://api.example/text")!)
        data.resume()
        #expect(delegate.events == ["response 200", "data hel", "data lo", "complete 0"])
        #expect(data.countOfBytesReceived == 5 && data.countOfBytesExpectedToReceive == 5 && data.progress.fractionCompleted == 1)

        delegate.events = []
        session.downloadTask(with: URL(string: "https://files.example/hello")!).resume()
        #expect(delegate.events == ["wrote 3 3/5", "wrote 2 5/5", "file hello", "complete 0"])

        // A completion handler still gets the whole body.
        final class Whole: @unchecked Sendable { var text: String? }
        let whole = Whole()
        session.dataTask(with: URL(string: "https://api.example/text")!) { body, _, _ in whole.text = body.map { String(decoding: $0, as: UTF8.self) } }.resume()
        #expect(whole.text == "hello")

        // `bytes(for:)` answers at the head and reads the pieces as they come.
        let (bytes, response) = try await URLSession.shared.bytes(from: URL(string: "https://api.example/lines")!)
        #expect((response as? HTTPURLResponse)?.statusCode == 200)
        var text = ""
        for try await byte in bytes { text.append(Character(Unicode.Scalar(byte))) }
        #expect(text == "hello")
    }

    /// The data delegate may refuse the response at its head: nothing more is told but the
    /// cancelled completion.
    @Test func aRefusedResponseStopsTheStream() {
        final class Refuser: NSObject, URLSessionDataDelegate {
            var events: [String] = []
            func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                            completionHandler: @escaping @Sendable (URLSession.ResponseDisposition) -> Void) {
                events.append("response")
                completionHandler(.cancel)
            }
            func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) { events.append("data") }
            func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
                events.append("complete \((error as? URLError)?.errorCode ?? 0)")
            }
        }
        Streamer().install()
        defer { _WebHTTPHost.stream = nil }
        let delegate = Refuser()
        let session = URLSession(configuration: .default, delegate: delegate, delegateQueue: .main)
        session.dataTask(with: URL(string: "https://api.example/text")!).resume()
        #expect(delegate.events == ["response", "complete \(URLError.cancelled.rawValue)"])
    }

    /// A request's body stream is read to its end and sent (EhPanda reads it back for its
    /// domain-fronting requests); setting either body clears the other.
    @Test func aBodyStreamIsSentAsTheBody() async throws {
        let echo = Echo(); echo.install(); defer { _WebHTTPHost.send = nil }
        var request = URLRequest(url: URL(string: "https://api.example/form")!)
        request.httpMethod = "POST"
        request.httpBody = Data("old".utf8)
        request.httpBodyStream = InputStream(data: Data("a=1&b=2".utf8))
        #expect(request.httpBody == nil && request.httpBodyStream != nil)
        _ = try await URLSession.shared.data(for: request)
        #expect(echo.sent.last?.body == Array("a=1&b=2".utf8))
        let copy = request
        #expect(copy == request && copy.hashValue == request.hashValue)
        request.httpBody = Data("x".utf8)
        #expect(request.httpBodyStream == nil && request != copy)
    }

    /// A bound body stream whose writer pauses isn't finished (issue 596): the request waits and
    /// sends every byte once the writer closes, and one cancelled while it waits never goes out.
    @Test func aBoundBodyStreamIsSentWhole() {
        final class Outcome: @unchecked Sendable { var body: Data?; var code: URLError.Code?; var done = false }
        let echo = Echo(); echo.install(); defer { _WebHTTPHost.send = nil }
        var input: InputStream?
        var output: OutputStream?
        Stream.getBoundStreams(withBufferSize: 4, inputStream: &input, outputStream: &output)
        guard let input, let output else { Issue.record("no streams"); return }
        output.open()
        #expect(output.write(Array("abc".utf8), maxLength: 3) == 3)
        var request = URLRequest(url: URL(string: "https://api.example/upload")!)
        request.httpMethod = "POST"
        request.httpBodyStream = input
        let outcome = Outcome()
        URLSession.shared.dataTask(with: request) { data, _, error in
            outcome.body = data
            outcome.code = (error as? URLError)?.code
            outcome.done = true
        }.resume()
        #expect(echo.sent.isEmpty && !outcome.done)
        #expect(output.write(Array("defgh".utf8), maxLength: 5) == 4)
        #expect(output.write(Array("h".utf8), maxLength: 1) == 1)
        #expect(echo.sent.isEmpty && !outcome.done)
        output.close()
        #expect(echo.sent.count == 1 && echo.sent.last?.body == Array("abcdefgh".utf8) && echo.sent.last?.method == "POST")
        #expect(outcome.done && outcome.code == nil && outcome.body == Data("ok".utf8))

        var idleInput: InputStream?
        var idleOutput: OutputStream?
        Stream.getBoundStreams(withBufferSize: 4, inputStream: &idleInput, outputStream: &idleOutput)
        guard let idleInput, let idleOutput else { Issue.record("no streams"); return }
        idleOutput.open()
        var waiting = URLRequest(url: URL(string: "https://api.example/idle")!)
        waiting.httpMethod = "POST"
        waiting.httpBodyStream = idleInput
        let cancelled = Outcome()
        let task = URLSession.shared.dataTask(with: waiting) { _, _, error in
            cancelled.code = (error as? URLError)?.code
            cancelled.done = true
        }
        task.resume()
        #expect(echo.sent.count == 1 && !cancelled.done)
        task.cancel()
        idleOutput.close()
        #expect(echo.sent.count == 1 && cancelled.done && cancelled.code == .cancelled)
    }

    @Test func boundStreamsCarryWritesToTheirInput() {
        var input: InputStream?
        var output: OutputStream?
        Stream.getBoundStreams(withBufferSize: 4, inputStream: &input, outputStream: &output)
        guard let input, let output else { Issue.record("no streams"); return }
        input.open()
        output.open()
        let bytes: [UInt8] = Array("abcdef".utf8)
        #expect(output.write(bytes, maxLength: bytes.count) == 4 && !output.hasSpaceAvailable)
        var buffer = [UInt8](repeating: 0, count: 8)
        #expect(input.read(&buffer, maxLength: 8) == 4 && Array(buffer[0..<4]) == Array("abcd".utf8))
        #expect(output.write(Array(bytes[4...]), maxLength: 2) == 2)
        output.close()
        #expect(input.read(&buffer, maxLength: 8) == 2 && input.streamStatus == .atEnd)
    }

    @Test func credentialStorageKeysByProtectionSpace() {
        let storage = URLCredentialStorage()
        let space = URLProtectionSpace(host: "api.example", port: 443, protocol: NSURLProtectionSpaceHTTPS, realm: "api",
                                       authenticationMethod: NSURLAuthenticationMethodHTTPBasic)
        let same = URLProtectionSpace(host: "api.example", port: 443, protocol: NSURLProtectionSpaceHTTPS, realm: "api",
                                      authenticationMethod: NSURLAuthenticationMethodHTTPBasic)
        let ada = URLCredential(user: "ada", password: "x", persistence: .forSession)
        storage.setDefaultCredential(ada, for: space)
        storage.set(URLCredential(user: "bo", password: "y", persistence: .permanent), for: same)
        storage.set(URLCredential(user: "cy", password: "z", persistence: .none), for: same)
        #expect(space == same && storage.defaultCredential(for: same)?.user == "ada")
        #expect(storage.credentials(for: space).map { Set($0.keys) } == ["ada", "bo"] && storage.allCredentials.count == 1)
        storage.remove(ada, for: same)
        #expect(storage.defaultCredential(for: space) == nil && storage.credentials(for: space)?.count == 1)
    }

    @Test func trustBuiltFromCertificatesIsKeptButNotEvaluated() {
        #expect(SecCertificateCreateWithData(nil, Data()) == nil)
        let leaf = SecCertificateCreateWithData(nil, Data([0x30, 0x01]))!
        let root = SecCertificateCreateWithData(kCFAllocatorDefault, Data([0x30, 0x02]))!
        var trust: SecTrust?
        #expect(SecTrustCreateWithCertificates([leaf, root] as CFArray, SecPolicyCreateSSL(true, "api.example"), &trust) == 0)
        guard let trust else { Issue.record("no trust"); return }
        #expect(SecTrustGetCertificateCount(trust) == 2 && SecTrustGetCertificateAtIndex(trust, 1) == root)
        #expect(SecCertificateCopyData(leaf) == Data([0x30, 0x01]) && (SecTrustCopyCertificateChain(trust) as? [SecCertificate]) == [leaf, root])
        #expect(SecTrustSetPolicies(trust, [SecPolicyCreateBasicX509(), SecPolicyCreateRevocation(kSecRevocationUseAnyAvailableMethod)!]) == 0)
        #expect(SecTrustSetAnchorCertificates(trust, [root]) == 0 && SecTrustCopyKey(trust) == nil)
        var error: CFError?
        #expect(!SecTrustEvaluateWithError(trust, &error) && error?.domain == NSOSStatusErrorDomain)
        var result = SecTrustResultType.invalid
        #expect(SecTrustEvaluate(trust, &result) != 0 && result == .otherError)
    }

    /// TPInAppReceipt's receipt check: a key made from its bytes is kept, but a signature never
    /// verifies, since a page has nothing to verify it with.
    @Test func aKeyIsKeptButSignaturesDoNotVerify() {
        let attributes: [String: Any] = [kSecAttrKeyClass as String: kSecAttrKeyClassPublic,
                                         kSecAttrKeyType as String: kSecAttrKeyTypeRSA,
                                         kSecAttrKeySizeInBits as String: 2048]
        #expect(SecKeyCreateWithData(Data() as CFData, attributes as CFDictionary, nil) == nil)
        guard let key = SecKeyCreateWithData(Data([0x30, 0x03]) as CFData, attributes as CFDictionary, nil) else {
            Issue.record("no key"); return
        }
        #expect(SecKeyCopyExternalRepresentation(key, nil) == Data([0x30, 0x03]))
        #expect(SecKeyGetBlockSize(key) == 256 && SecKeyCopyPublicKey(key) == key)
        let algorithm = SecKeyAlgorithm.rsaSignatureMessagePKCS1v15SHA256
        #expect(algorithm.rawValue == "algid:sign:RSA:message-PKCS1v15:SHA256")
        #expect(!SecKeyIsAlgorithmSupported(key, .verify, algorithm))
        var error: Unmanaged<CFError>?
        #expect(!SecKeyVerifySignature(key, algorithm, Data([1]) as CFData, Data([2]) as CFData, &error))
        #expect(error?.takeRetainedValue().code == Int(errSecUnimplemented))
        #expect(errSecSuccess == 0)
    }

    @Test func onlineStateComesFromTheHost() {
        nonisolated(unsafe) var online = false
        _WebNetworkStatus.isOnline = { online }
        defer { _WebNetworkStatus.isOnline = nil }
        nonisolated(unsafe) var heard = 0
        let token = _WebNetworkStatus.addObserver { heard += 1 }
        #expect(!_WebNetworkStatus.online)
        online = true
        _WebNetworkStatus.changed()
        #expect(_WebNetworkStatus.online && heard == 1)
        _WebNetworkStatus.removeObserver(token)
        _WebNetworkStatus.changed()
        #expect(heard == 1)
    }
}
#endif
