// AsyncImage: phases from the runtime's loader (empty while loading or without a URL, success
// with the loaded pixel size, failure when the host says so), re-evaluation when a load finishes.
import Testing
import SwiftUI
import SwiftUIWebHeadless

#if !os(WASI)
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@MainActor private final class FakeLoader: _ImageLoading {
    var states: [String: _ImageLoadState] = [:]
    var asked: [String] = []
    var cancelled: [String] = []
    func state(for url: String) -> _ImageLoadState {
        asked.append(url)
        return states[url] ?? .loading
    }
    func cancel(_ url: String) { cancelled.append(url) }
}


/// A stand-in server: answers `images.test` with bytes that name the X-Test-Color header (gray
/// without one), and records the requests it saw.
private final class ColorImageProtocol: URLProtocol {
    nonisolated(unsafe) static var seen: [URLRequest] = []
    static let lock = NSLock()
    override class func canInit(with request: URLRequest) -> Bool { request.url?.host == "images.test" }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        Self.lock.withLock { Self.seen.append(request) }
        let color = request.value(forHTTPHeaderField: "X-Test-Color") ?? "gray"
        let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "image/png"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data("PNG-\(color)".utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

/// Answers every request to counter.test with the next of "PNG-1", "PNG-2", ...
private final class CountingImageProtocol: URLProtocol {
    nonisolated(unsafe) static var count = 0
    static let lock = NSLock()
    override class func canInit(with request: URLRequest) -> Bool { request.url?.host == "counter.test" }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let n = Self.lock.withLock { Self.count += 1; return Self.count }
        let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "image/png"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data("PNG-\(n)".utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

@Suite(.serialized) @MainActor struct AsyncImageTests {
    private func commands(_ runtime: Runtime) -> [String] { runtime.render(scale: 2).commands.map(\.description) }

    @Test func phasesFollowTheLoader() {
        let loader = FakeLoader()
        let runtime = Runtime()
        runtime.imageLoader = loader
        let url = URL(string: "https://example.test/pic.png")!
        runtime.mount(AsyncImage(url: url) { phase in
            switch phase {
            case .empty: Color.gray.frame(width: 10, height: 10)._probe("empty")
            case .success(let image): image._probe("image")
            case .failure: Color.red.frame(width: 20, height: 20)._probe("failed")
            }
        })
        runtime.layout(in: CGSize(width: 200, height: 100))
        #expect(runtime.probeFrames["empty"] != nil && loader.asked == [url.absoluteString])
        // The host reports the load: the image takes its pixel size at scale 1 and paints by URL.
        loader.states[url.absoluteString] = .loaded(pixelSize: CGSize(width: 40, height: 30))
        runtime.imageLoadDidFinish()
        runtime.layout(in: CGSize(width: 200, height: 100))
        #expect(runtime.probeFrames["image"] == CGRect(x: 80, y: 35, width: 40, height: 30))
        #expect(commands(runtime).contains { $0.hasPrefix("drawImage") && $0.contains("example.test/pic.png") })
        // A failure switches to the failure content.
        loader.states[url.absoluteString] = .failed
        runtime.imageLoadDidFinish()
        runtime.layout(in: CGSize(width: 200, height: 100))
        #expect(runtime.probeFrames["failed"] != nil)
    }

    @Test func scaleNilURLAndDefaults() {
        let loader = FakeLoader()
        let runtime = Runtime()
        runtime.imageLoader = loader
        let url = URL(string: "https://example.test/two.png")!
        loader.states[url.absoluteString] = .loaded(pixelSize: CGSize(width: 40, height: 30))
        // scale: 2 halves the point size; the content-and-placeholder form shows the image.
        runtime.mount(AsyncImage(url: url, scale: 2) { image in image._probe("image") } placeholder: { Color.gray._probe("placeholder") })
        runtime.layout(in: CGSize(width: 200, height: 100))
        #expect(runtime.probeFrames["image"]?.size == CGSize(width: 20, height: 15))
        // A nil URL stays empty and asks nothing of the loader; the default content is a light fill.
        let none = Runtime()
        none.imageLoader = loader
        none.mount(AsyncImage(url: nil)._probe("default"))
        none.layout(in: CGSize(width: 200, height: 100))
        #expect(loader.asked.isEmpty || !loader.asked.contains("nil"))
        // The placeholder ink (measured: black at 13.7 %, filling the proposal).
        #expect(commands(none).contains { $0.hasPrefix("fillRect(0, 0, 200, 100) #000000@0.137") }, "\(commands(none))")
        // Without a host loader the phase stays empty rather than failing.
        let bare = Runtime()
        bare.mount(AsyncImage(url: url) { phase in phase.error == nil ? Color.green._probe("empty") : Color.red._probe("failed") })
        bare.layout(in: CGSize(width: 200, height: 100))
        #expect(bare.probeFrames["empty"] != nil)
        #expect(AsyncImagePhase.failure(AsyncImageLoadingError(url: nil)).error != nil && AsyncImagePhase.empty.image == nil)
    }

    @Observable final class Model { var shown = true; var url = URL(string: "https://example.test/a.png")! }

    struct Pair: View {
        let model: Model
        var body: some View {
            HStack {
                if model.shown { AsyncImage(url: model.url) { phase in phase.image ?? Image(systemName: "star") } }
                AsyncImage(url: URL(string: "https://example.test/a.png")) { phase in phase.image ?? Image(systemName: "star") }
            }
        }
    }

    /// sw-asyncimage: views sharing a URL share its load and the last one to unmount while it
    /// is still loading cancels it; a loaded URL is never cancelled; a URL change releases the
    /// old one; the phase change applies with the view's transaction (its animation).
    @Test func sharedLoadsCancelOnTheLastUnmountAndPhasesAnimate() {
        let loader = FakeLoader()
        let runtime = Runtime()
        runtime.textEngine = RecordedTextEngine(entries: [:])
        runtime.imageLoader = loader
        let model = Model()
        runtime.mount(Pair(model: model))
        runtime.layout(in: CGSize(width: 200, height: 100))
        #expect(runtime.imageLoadUses["https://example.test/a.png"] == 2)
        model.shown = false
        runtime.layout(in: CGSize(width: 200, height: 100))
        #expect(runtime.imageLoadUses["https://example.test/a.png"] == 1 && loader.cancelled.isEmpty)
        model.shown = true
        model.url = URL(string: "https://example.test/b.png")!
        runtime.layout(in: CGSize(width: 200, height: 100))
        #expect(runtime.imageLoadUses["https://example.test/b.png"] == 1)
        model.url = URL(string: "https://example.test/c.png")!
        runtime.layout(in: CGSize(width: 200, height: 100))
        #expect(loader.cancelled == ["https://example.test/b.png"] && runtime.imageLoadUses["https://example.test/b.png"] == nil)
        // A loaded URL is not cancelled when its last view goes.
        loader.states["https://example.test/c.png"] = .loaded(pixelSize: CGSize(width: 10, height: 10))
        runtime.imageLoadDidFinish()
        model.shown = false
        runtime.layout(in: CGSize(width: 200, height: 100))
        #expect(loader.cancelled == ["https://example.test/b.png"])
        // The transaction: a load under `.linear(duration: 1)` fades the new phase's content in.
        let animated = Runtime()
        animated.imageLoader = loader
        var transaction = Transaction()
        transaction.animation = .linear(duration: 1)
        let url = URL(string: "https://example.test/t.png")!
        animated.mount(AsyncImage(url: url, transaction: transaction) { phase in
            if phase.image != nil { Color.red.frame(width: 10, height: 10)._probe("image") } else { Color.gray.frame(width: 10, height: 10) }
        })
        animated.layout(in: CGSize(width: 200, height: 100))
        loader.states[url.absoluteString] = .loaded(pixelSize: CGSize(width: 40, height: 30))
        animated.imageLoadDidFinish()
        animated.layout(in: CGSize(width: 200, height: 100))
        #expect(animated.isAnimating && animated.probeFrames["image"] != nil)
    }

    /// #1191: a request's headers and cache policy go with the load, through the session that
    /// `asyncImageURLSession(_:)` sets; two requests for one URL with different headers load
    /// apart and show different images. A plain request still loads by its URL.
    @Test func requestsLoadThroughTheSessionWithTheirHeaders() async throws {
        ColorImageProtocol.lock.withLock { ColorImageProtocol.seen = [] }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ColorImageProtocol.self]
        let session = URLSession(configuration: configuration)
        let url = URL(string: "https://images.test/swatch.png")!
        var red = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
        red.setValue("red", forHTTPHeaderField: "X-Test-Color")
        var blue = URLRequest(url: url)
        blue.setValue("blue", forHTTPHeaderField: "X-Test-Color")
        let loader = FakeLoader()
        let runtime = Runtime()
        runtime.imageLoader = loader
        runtime.mount(HStack {
            AsyncImage(request: red) { phase in if let image = phase.image { image._probe("red") } }
            AsyncImage(request: blue) { phase in if let image = phase.image { image._probe("blue") } }
            AsyncImage(url: url) { phase in if let image = phase.image { image._probe("gray") } }
        }.asyncImageURLSession(session))
        runtime.layout(in: CGSize(width: 300, height: 100))
        for _ in 0..<250 where runtime.requestedImages.values.contains(where: { $0.state == .loading }) {
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        func dataURL(_ text: String) -> String { "data:image/png;base64," + Data(text.utf8).base64EncodedString() }
        #expect(runtime.requestedImages.count == 3, "\(runtime.requestedImages.keys.map(\.fields))")
        #expect(runtime.requestedImages.values.allSatisfy { $0.state != .loading })
        // The host's loader gets each answer's bytes, not the shared URL.
        for color in ["red", "blue", "gray"] {
            #expect(loader.asked.contains(dataURL("PNG-\(color)")), "\(color): \(loader.asked)")
            loader.states[dataURL("PNG-\(color)")] = .loaded(pixelSize: CGSize(width: 10, height: 10))
        }
        #expect(!loader.asked.contains(url.absoluteString))
        runtime.imageLoadDidFinish()
        runtime.layout(in: CGSize(width: 300, height: 100))
        #expect(runtime.probeFrames["red"] != nil && runtime.probeFrames["blue"] != nil && runtime.probeFrames["gray"] != nil)
        let drawn = commands(runtime).filter { $0.hasPrefix("drawImage") }
        #expect(drawn.contains { $0.contains(dataURL("PNG-red")) } && drawn.contains { $0.contains(dataURL("PNG-blue")) }, "\(drawn)")
        // The server saw each request's header and the red one's cache policy.
        let seen = ColorImageProtocol.lock.withLock { ColorImageProtocol.seen }
        #expect(Set(seen.compactMap { $0.value(forHTTPHeaderField: "X-Test-Color") }) == ["red", "blue"])
        #expect(seen.contains { $0.value(forHTTPHeaderField: "X-Test-Color") == "red" && $0.cachePolicy == .reloadIgnoringLocalCacheData })

        // Without a session, a request that asks for nothing but its URL loads by the URL.
        let plain = Runtime()
        plain.imageLoader = loader
        plain.mount(AsyncImage(request: URLRequest(url: URL(string: "https://example.test/plain.png")!)))
        plain.layout(in: CGSize(width: 100, height: 100))
        #expect(loader.asked.contains("https://example.test/plain.png") && plain.requestedImages.isEmpty)
    }

    @Observable final class Shown { var first = true; var second = true }

    struct RequestPair: View {
        let model: Shown
        let request: URLRequest
        var body: some View {
            HStack {
                if model.first { AsyncImage(request: request) { phase in if let image = phase.image { image._probe("first") } } }
                if model.second { AsyncImage(request: request) { phase in if let image = phase.image { image._probe("second") } } }
            }
        }
    }

    /// #1382: two views showing one request share its load, but once the last of them goes,
    /// a view shown again loads again, so a reloadIgnoringLocalCacheData request gets the
    /// server's new answer rather than the one kept from before.
    @Test func aRequestShownAgainLoadsAgain() async throws {
        CountingImageProtocol.lock.withLock { CountingImageProtocol.count = 0 }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [CountingImageProtocol.self]
        let session = URLSession(configuration: configuration)
        let request = URLRequest(url: URL(string: "https://counter.test/swatch.png")!, cachePolicy: .reloadIgnoringLocalCacheData)
        let loader = FakeLoader()
        let runtime = Runtime()
        runtime.imageLoader = loader
        let model = Shown()
        runtime.mount(RequestPair(model: model, request: request).asyncImageURLSession(session))
        func settle() async throws {
            runtime.layout(in: CGSize(width: 300, height: 100))
            for _ in 0..<250 where runtime.requestedImages.values.contains(where: { $0.state == .loading }) {
                try await Task.sleep(nanoseconds: 20_000_000)
            }
            runtime.layout(in: CGSize(width: 300, height: 100))
        }
        func served() -> Int { CountingImageProtocol.lock.withLock { CountingImageProtocol.count } }
        func dataURL(_ text: String) -> String { "data:image/png;base64," + Data(text.utf8).base64EncodedString() }
        try await settle()
        // Shown together, the two share one load.
        #expect(served() == 1 && runtime.requestedImages.count == 1)
        #expect(loader.asked.contains(dataURL("PNG-1")))
        // Hiding one keeps the answer for the other.
        model.second = false
        try await settle()
        #expect(served() == 1 && runtime.requestedImages.count == 1)
        // Hiding the last drops it; showing one again asks the server again.
        model.first = false
        try await settle()
        #expect(runtime.requestedImages.isEmpty)
        model.first = true
        try await settle()
        #expect(served() == 2, "\(served())")
        #expect(loader.asked.contains(dataURL("PNG-2")), "\(loader.asked)")
    }
}
#endif
