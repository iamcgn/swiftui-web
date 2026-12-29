// `AsyncImage`: a view that loads an image from a URL through the runtime's image loader (the
// browser host fetches with an `Image` element, the native host with `Data(contentsOf:)`) and
// shows its content for the current phase. Docs/elements/AsyncImage.md.
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif
#if canImport(FoundationNetworking) && !os(WASI)
import FoundationNetworking   // Linux keeps URLRequest and URLSession here
#endif

/// The phases of loading an image.
public enum AsyncImagePhase: Sendable {
    /// Nothing loaded yet.
    case empty
    /// The image loaded.
    case success(Image)
    /// Loading failed.
    case failure(any Error)

    /// The loaded image, if any.
    public var image: Image? {
        if case .success(let image) = self { return image }
        return nil
    }

    /// The error, if loading failed.
    public var error: (any Error)? {
        if case .failure(let error) = self { return error }
        return nil
    }
}

/// The error an `AsyncImage` reports when the host could not load the URL.
public struct AsyncImageLoadingError: Error, Sendable {
    public let url: URL?
    public init(url: URL?) { self.url = url }
}

/// A view that asynchronously loads and displays an image.
public struct AsyncImage<Content: View>: View {
    package let url: URL?
    /// The request an `init(request:)` form was given: its method, headers, body and cache
    /// policy go with the load (#1191). Nil for the URL forms.
    package var request: URLRequest?
    package let scale: CGFloat
    /// The transaction a phase change applies with (`transaction:`), its animation included.
    package var transaction: Transaction = Transaction()
    package let content: @MainActor (AsyncImagePhase) -> Content

    /// Loads and displays an image from the URL; a placeholder while it loads.
    public init(url: URL?, scale: CGFloat = 1) where Content == _AsyncImageDefaultContent {
        self.url = url
        self.scale = scale
        content = { phase in _AsyncImageDefaultContent(phase: phase) }
    }

    /// Loads the image, showing `content` for a loaded image and `placeholder` until then.
    public init<I: View, P: View>(url: URL?, scale: CGFloat = 1, @ViewBuilder content: @escaping @MainActor (Image) -> I, @ViewBuilder placeholder: @escaping @MainActor () -> P)
    where Content == _ConditionalContent<I, P> {
        self.url = url
        self.scale = scale
        self.content = { phase in
            if let image = phase.image { return ViewBuilder.buildEither(first: content(image)) }
            return ViewBuilder.buildEither(second: placeholder())
        }
    }

    /// Loads the image, showing `content` for every phase.
    public init(url: URL?, scale: CGFloat = 1, transaction: Transaction = Transaction(), @ViewBuilder content: @escaping @MainActor (AsyncImagePhase) -> Content) {
        self.url = url
        self.scale = scale
        self.transaction = transaction
        self.content = content
    }

    // MARK: Requests (iOS 27)
    // A request that asks for more than its URL (another method, headers, a body, a cache
    // policy or timeout of its own) loads through a URL session, with all of it; so does any
    // image under `asyncImageURLSession(_:)`. A plain request loads by its URL, as before.

    /// Loads and displays the image the request names; a placeholder while it loads.
    public init(request: URLRequest, scale: CGFloat = 1) where Content == _AsyncImageDefaultContent {
        self.init(url: request.url, scale: scale)
        self.request = request
    }

    /// Loads the image the request names, showing `content` for it and `placeholder` until then.
    public init<I: View, P: View>(request: URLRequest?, scale: CGFloat = 1, @ViewBuilder content: @escaping @MainActor (Image) -> I,
                                  @ViewBuilder placeholder: @escaping @MainActor () -> P) where Content == _ConditionalContent<I, P> {
        self.init(url: request?.url, scale: scale, content: content, placeholder: placeholder)
        self.request = request
    }

    /// Loads the image the request names, showing `content` for every phase.
    public init(request: URLRequest?, scale: CGFloat = 1, transaction: Transaction = Transaction(),
                @ViewBuilder content: @escaping @MainActor (AsyncImagePhase) -> Content) {
        self.init(url: request?.url, scale: scale, transaction: transaction, content: content)
        self.request = request
    }

    public typealias Body = Never
    public static func _makeNode(_ context: _NodeContext<AsyncImage<Content>>) -> TypedNode<AsyncImage<Content>> {
        AsyncImageNode(context)
    }
}

/// The default content: the image, else the placeholder ink (measured 2026-10-11: black at
/// 13.7 %, white at 13.7 % in the dark appearance, filling the proposal; the ink of
/// `redacted(reason: .placeholder)`).
public struct _AsyncImageDefaultContent: View {
    let phase: AsyncImagePhase
    public var body: some View {
        if let image = phase.image {
            image
        } else {
            _PlaceholderInk()
        }
    }
}

/// A flexible fill in the environment's placeholder ink.
package struct _PlaceholderInk: View {
    @Environment(\.self) private var environment
    package var body: some View {
        let ink = environment._placeholderColor
        Color(red: ink.red, green: ink.green, blue: ink.blue, opacity: ink.alpha)
    }
}

extension Runtime {
    /// The host's image loader; without one every `AsyncImage` fails.
    public var imageLoader: (any _ImageLoading)? {
        get { _imageLoader }
        set { _imageLoader = newValue }
    }

    /// Tells the runtime a load finished: every `AsyncImage` re-evaluates its phase.
    public func imageLoadDidFinish() {
        for node in asyncImageNodes.compactMap(\.node) { node.reload() }
        asyncImageNodes.removeAll { $0.node == nil }
        setNeedsDisplay()
    }

    package func register(asyncImage node: any _AsyncImageReloading) {
        if !asyncImageNodes.contains(where: { $0.node === node }) { asyncImageNodes.append(WeakAsyncImageNode(node: node)) }
    }

    /// Views sharing a URL share its load (the loader caches by URL); the last one to unmount
    /// while it is still loading cancels it.
    package func retainImageLoad(_ url: String) {
        imageLoadUses[url, default: 0] += 1
    }

    /// Where a load run through a URL session stands.
    package func requestedImage(_ key: RequestedImageKey) -> RequestedImageLoad.State {
        requestedImages[key]?.state ?? .loading
    }

    /// Starts the session load the first time a view asks for it; views sharing a request and
    /// session share it. When the last one unmounts the load goes (cancelled if it's still
    /// loading), so a view shown again loads again under the request's cache policy (#1382).
    package func retainRequestedImage(_ key: RequestedImageKey, session: URLSession) {
        if let load = requestedImages[key] {
            load.uses += 1
            return
        }
        let load = RequestedImageLoad()
        load.uses = 1
        requestedImages[key] = load
        let generation = load.generation
        let task = session.dataTask(with: key.request) { [weak self] data, response, error in
            var outcome: String?
            let status = (response as? HTTPURLResponse)?.statusCode ?? 200
            if error == nil, (200..<300).contains(status), let data, !data.isEmpty {
                // The bytes go to the host's loader as a data URL, which it decodes as it does
                // any image.
                let mime = response?.mimeType.flatMap { $0.hasPrefix("image/") ? $0 : nil } ?? RequestedImageLoad.sniffedType(data)
                outcome = "data:\(mime);base64," + data.base64EncodedString()
            }
            let result = outcome
            Task { @MainActor [weak self] in
                guard let self, let load = self.requestedImages[key], load.generation == generation else { return }
                load.state = result.map { .loaded(dataURL: $0) } ?? .failed
                load.task = nil
                self.imageLoadDidFinish()
            }
        }
        load.task = task
        task.resume()
    }

    package func releaseRequestedImage(_ key: RequestedImageKey) {
        guard let load = requestedImages[key] else { return }
        load.uses -= 1
        guard load.uses <= 0 else { return }
        // Once the last view goes the answer goes too, loaded or failed, so a view shown again
        // loads again and the request's cache policy, not this table, decides what it gets (#1382).
        load.task?.cancel()
        requestedImages[key] = nil
    }

    package func releaseImageLoad(_ url: String) {
        guard let count = imageLoadUses[url] else { return }
        if count <= 1 {
            imageLoadUses[url] = nil
            if case .loading = imageLoader?.state(for: url) { imageLoader?.cancel(url) }
        } else {
            imageLoadUses[url] = count - 1
        }
    }
}

/// A request and the session it loads through: the views that share both share the load.
/// Equality reads the request's fields itself, since Linux's `URLRequest` equality leaves its
/// headers out (two requests that differ only in a header would share one load).
package struct RequestedImageKey: Hashable, Sendable {
    package let request: URLRequest
    package let session: ObjectIdentifier?

    package init(request: URLRequest, session: ObjectIdentifier?) {
        self.request = request
        self.session = session
    }

    /// What the request asks for, field by field.
    package var fields: RequestFields { RequestFields(request) }

    package static func == (lhs: Self, rhs: Self) -> Bool { lhs.session == rhs.session && lhs.fields == rhs.fields }
    package func hash(into hasher: inout Hasher) {
        hasher.combine(session)
        hasher.combine(fields)
    }
}

/// A request's URL, method, headers, body, cache policy and timeout, compared as values.
package struct RequestFields: Hashable, Sendable {
    let url: String?
    let method: String
    let headers: [String: String]
    let body: Data?
    let cachePolicy: UInt
    let timeout: Double

    package init(_ request: URLRequest) {
        url = request.url?.absoluteString
        method = (request.httpMethod ?? "GET").uppercased()
        headers = Dictionary((request.allHTTPHeaderFields ?? [:]).map { ($0.key.lowercased(), $0.value) }, uniquingKeysWith: { _, last in last })
        body = request.httpBody
        cachePolicy = request.cachePolicy.rawValue
        timeout = request.timeoutInterval
    }

    /// Whether the request asks for nothing but its URL: a GET with no headers or body, the
    /// default cache policy and timeout.
    package var isPlain: Bool {
        method == "GET" && headers.isEmpty && body == nil
            && cachePolicy == URLRequest.CachePolicy.useProtocolCachePolicy.rawValue && timeout == 60
    }
}

/// One load run through a URL session for `AsyncImage`.
@MainActor
package final class RequestedImageLoad {
    package enum State: Equatable {
        case loading
        case failed
        case loaded(dataURL: String)
    }
    private static var nextGeneration = 0
    package var state: State = .loading
    package var uses = 0
    package var task: URLSessionDataTask?
    /// Which load this is, so a cancelled one's late answer is ignored.
    package let generation: Int

    init() {
        Self.nextGeneration += 1
        generation = Self.nextGeneration
    }

    /// The image type the bytes start with, for a response that names none.
    nonisolated package static func sniffedType(_ data: Data) -> String {
        let bytes = [UInt8](data.prefix(12))
        if bytes.starts(with: [0x89, 0x50, 0x4E, 0x47]) { return "image/png" }
        if bytes.starts(with: [0xFF, 0xD8, 0xFF]) { return "image/jpeg" }
        if bytes.starts(with: [0x47, 0x49, 0x46]) { return "image/gif" }
        if bytes.count >= 12, bytes[0...3] == [0x52, 0x49, 0x46, 0x46], bytes[8...11] == [0x57, 0x45, 0x42, 0x50] { return "image/webp" }
        if bytes.starts(with: Array("<svg".utf8)) || bytes.starts(with: Array("<?xml".utf8)) { return "image/svg+xml" }
        return "image/png"
    }
}

/// A node that re-reads its image's load state (`AsyncImageNode`).
@MainActor
package protocol _AsyncImageReloading: AnyObject {
    func reload()
}

package struct WeakAsyncImageNode {
    weak var node: (any _AsyncImageReloading)?
}

package struct AsyncImageURLSessionKey: EnvironmentKey {
    package static let defaultValue: URLSession? = nil
}

extension EnvironmentValues {
    /// The session `asyncImageURLSession(_:)` set; nil for the shared one.
    package var _asyncImageURLSession: URLSession? {
        get { self[AsyncImageURLSessionKey.self] }
        set { self[AsyncImageURLSessionKey.self] = newValue }
    }
}

extension View {
    /// Sets the session the `AsyncImage`s inside load with (iOS 27): their downloads run
    /// through it, and its configuration (headers, cache) applies.
    nonisolated public func asyncImageURLSession(_ urlSession: URLSession) -> some View {
        environment(\._asyncImageURLSession, urlSession)
    }
}
