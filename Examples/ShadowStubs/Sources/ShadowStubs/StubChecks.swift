// The calls an app makes into the page-only stubs, each written as iOS code writes it, and the
// line each one shows: the answer the stub gave, then "warned" when `_WebStub` holds that API's
// one console warning (it reaches this file through SwiftUI's re-export of WebFoundation), else
// "silent". The API strings are the ones each stub passes to `_WebStub.pageOnly`.
import SwiftUI
import Network
import dnssd
import LocalAuthentication
import Vision
import Security

@MainActor
final class StubChecks: ObservableObject {
    @Published private(set) var lines: [String] = ["stubs: pending"]
    private(set) var runs = 0
    private var running = false

    /// Calls every stub once and shows the lines, with the run's number last.
    func run() {
        guard !running else { return }
        running = true
        runs += 1
        let run = runs
        Task { @MainActor in
            var found = [Self.connection(), Self.listener(), Self.browse(), Self.canEvaluate()]
            found.append(await Self.evaluate())
            found.append(Self.recognizeText())
            found.append(contentsOf: Self.keychain())
            lines = found + ["stubs: run \(run)"]
            running = false
        }
    }

    private static func mark(_ api: String) -> String {
        _WebStub.hasWarned(api) ? "warned" : "silent"
    }

    // MARK: Network

    private static func errorName(_ error: NWError) -> String {
        error == .posix(.ENETDOWN) ? "ENETDOWN" : error.debugDescription
    }

    private static func stateName(_ state: NWConnection.State) -> String {
        switch state {
        case .setup: "setup"
        case .waiting(let error): "waiting(\(errorName(error)))"
        case .preparing: "preparing"
        case .ready: "ready"
        case .failed(let error): "failed(\(errorName(error)))"
        case .cancelled: "cancelled"
        }
    }

    private static func stateName(_ state: NWListener.State) -> String {
        switch state {
        case .setup: "setup"
        case .waiting(let error): "waiting(\(errorName(error)))"
        case .ready: "ready"
        case .failed(let error): "failed(\(errorName(error)))"
        case .cancelled: "cancelled"
        }
    }

    /// A TCP connection, started: the state it reports right after `start(queue:)`.
    private static func connection() -> String {
        let connection = NWConnection(host: "example.com", port: 443, using: .tcp)
        connection.start(queue: .main)
        let state = stateName(connection.state)
        connection.cancel()
        return "nw connection \(state) \(mark("NWConnection.start(queue:)"))"
    }

    /// A TCP listener on any port, started: the state it reports right after `start(queue:)`.
    private static func listener() -> String {
        do {
            let listener = try NWListener(using: .tcp)
            listener.start(queue: .main)
            let state = stateName(listener.state)
            listener.cancel()
            return "nw listener \(state) \(mark("NWListener.start(queue:)"))"
        } catch {
            return "nw listener init threw \(error)"
        }
    }

    // MARK: dnssd

    /// A Bonjour browse for web servers: the error code it returns and the reference it leaves.
    private static func browse() -> String {
        var ref: DNSServiceRef?
        let code = DNSServiceBrowse(&ref, 0, kDNSServiceInterfaceIndexAny, "_http._tcp", nil, nil, nil)
        return "dnssd browse \(code) ref \(ref == nil ? "nil" : "set") \(mark("DNSServiceBrowse(_:_:_:_:_:_:_:)"))"
    }

    // MARK: LocalAuthentication

    /// Whether biometry can be evaluated, and the error's code.
    private static func canEvaluate() -> String {
        var error: NSError?
        let can = LAContext().canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error)
        return "la canEvaluate \(can) \(error?.code ?? 0) \(mark("LAContext.canEvaluatePolicy(_:error:)"))"
    }

    /// Asks for biometry (the async form): what it returns, or the code of the error it throws.
    private static func evaluate() async -> String {
        let context = LAContext()
        let answer: String
        do {
            let success = try await context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: "Check the stub")
            answer = "\(success) 0"
        } catch let error as LAError {
            answer = "false \(error.errorCode)"
        } catch {
            answer = "false other \(error)"
        }
        return "la evaluate \(answer) \(mark("LAContext.evaluatePolicy(_:localizedReason:)"))"
    }

    // MARK: Vision

    /// Text recognition on an image: the code of the error `perform` throws, and the results.
    private static func recognizeText() -> String {
        let request = VNRecognizeTextRequest()
        let handler = VNImageRequestHandler(data: Data())
        let outcome: String
        do {
            try handler.perform([request])
            outcome = "no error"
        } catch {
            outcome = "\((error as NSError).code)"
        }
        let results: [VNRecognizedTextObservation]? = request.results
        let count = results.map { "\($0.count)" } ?? "nil"
        return "vision perform \(outcome) results \(count) \(mark("VNImageRequestHandler.perform(_:)"))"
    }

    // MARK: Security

    /// A generic password whose access control asks for the user's presence, added and read back.
    private static func keychain() -> [String] {
        let secret = Data("secret".utf8)
        let item: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                   kSecAttrService as String: "ShadowStubs",
                                   kSecAttrAccount as String: "probe"]
        SecItemDelete(item as CFDictionary)   // a reload finds the one an earlier run left
        guard let access = SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
                                                           .userPresence, nil) else {
            return ["sec access control nil"]
        }
        var attributes = item
        attributes[kSecValueData as String] = secret
        attributes[kSecAttrAccessControl as String] = access
        let added = SecItemAdd(attributes as CFDictionary, nil)
        var query = item
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let copied = SecItemCopyMatching(query as CFDictionary, &result)
        let data = (result as? Data) == secret ? "data ok" : "data missing"
        SecItemDelete(item as CFDictionary)
        return ["sec add \(added) \(mark("SecItemAdd(_:_:)"))",
                "sec copy \(copied) \(data) \(mark("SecItemCopyMatching(_:_:)"))"]
    }
}
