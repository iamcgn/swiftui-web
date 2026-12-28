// `AsyncImage` (API/AsyncImage.swift): the node asks the runtime's loader for the URL's state,
// mounts the content for that phase, and re-evaluates when the host reports a finished load.
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif
#if canImport(FoundationNetworking) && !os(WASI)
import FoundationNetworking   // Linux keeps URLRequest and URLSession here
#endif

@MainActor
package final class AsyncImageNode<Content: View>: TypedNode<AsyncImage<Content>>, _AsyncImageReloading {
    package private(set) var child: TypedNode<Content>!
    package private(set) var phase: AsyncImagePhase = .empty
    private var lastState: _ImageLoadState?

    /// The URL whose load this node holds (released on unmount or a URL change).
    private var retainedURL: String?
    /// The session load this node holds instead, for a request that asks for more than its URL
    /// or an image under `asyncImageURLSession(_:)` (#1191).
    private var retainedRequest: RequestedImageKey?

    /// The session load the view needs: nil when its URL alone says what to load.
    private func sessionLoad() -> (key: RequestedImageKey, session: URLSession)? {
        let session = environment._asyncImageURLSession
        let request: URLRequest
        if let given = view.request {
            guard let url = given.url else { return nil }
            request = given
            if session == nil, RequestFields(given).isPlain { return nil }
        } else {
            guard let url = view.url, session != nil else { return nil }
            request = URLRequest(url: url)
        }
        return (RequestedImageKey(request: request, session: session.map(ObjectIdentifier.init)), session ?? .shared)
    }

    package init(_ context: _NodeContext<AsyncImage<Content>>) {
        super.init(view: context.view, parent: context.parent, runtime: context.runtime, environment: context.environment)
        retain()
        phase = currentPhase()
        child = Content._makeNode(_NodeContext(view: view.content(phase), parent: self, environment: environment))
        runtime.register(asyncImage: self)
    }

    private func retain() {
        if let load = sessionLoad() {
            if let retainedURL { runtime.releaseImageLoad(retainedURL) }
            retainedURL = nil
            guard load.key != retainedRequest else { return }
            if let retainedRequest { runtime.releaseRequestedImage(retainedRequest) }
            retainedRequest = load.key
            runtime.retainRequestedImage(load.key, session: load.session)
            return
        }
        if let retainedRequest { runtime.releaseRequestedImage(retainedRequest) }
        retainedRequest = nil
        let url = view.url?.absoluteString
        guard url != retainedURL else { return }
        if let retainedURL { runtime.releaseImageLoad(retainedURL) }
        retainedURL = url
        if let url { runtime.retainImageLoad(url) }
    }

    /// The phase for the view's URL as the loader knows it now.
    private func currentPhase() -> AsyncImagePhase {
        // A nil URL stays in the empty phase (measured: SwiftUI never reports a failure for it).
        guard let url = view.url else {
            lastState = nil
            return .empty
        }
        // A session load hands the host's loader the bytes it fetched, as a data URL.
        var source = url.absoluteString
        if let retainedRequest {
            switch runtime.requestedImage(retainedRequest) {
            case .loading:
                lastState = .loading
                return .empty
            case .failed:
                lastState = .failed
                return .failure(AsyncImageLoadingError(url: url))
            case .loaded(let dataURL):
                source = dataURL
            }
        }
        let state = runtime.imageLoader?.state(for: source) ?? .loading
        lastState = state
        switch state {
        case .loading: return .empty
        case .failed: return .failure(AsyncImageLoadingError(url: url))
        case .loaded(let pixelSize):
            return .success(Image(source: .url(source, pixelSize: pixelSize, scale: view.scale), label: url.lastPathComponent))
        }
    }

    /// A finished load: the phase changes under the view's transaction (its animation drives
    /// the content's transitions, as `AsyncImage(url:scale:transaction:content:)` promises).
    package func reload() {
        let before = lastState
        let phase = currentPhase()
        guard lastState != before else { return }
        self.phase = phase
        let animation = view.transaction.disablesAnimations ? nil : view.transaction.animation
        let previous = runtime.updateAnimation
        if let animation {
            runtime.updateAnimation = animation
            runtime.pendingAnimation = animation
        }
        withTransaction(view.transaction) {
            child.update(view: view.content(phase), environment: environment, force: true)
        }
        runtime.updateAnimation = previous
        runtime.requestLayout()
    }

    override package func update(view: AsyncImage<Content>, environment: EnvironmentValues, force: Bool) {
        let urlChanged = self.view.url != view.url || self.view.request.map(RequestFields.init) != view.request.map(RequestFields.init)
            || self.environment._asyncImageURLSession !== environment._asyncImageURLSession
        self.view = view
        self.environment = environment
        clearNeedsUpdate()
        if urlChanged {
            retain()
            phase = currentPhase()
        }
        child.update(view: view.content(phase), environment: environment, force: force || urlChanged)
    }

    override package func unmount() {
        if let retainedURL { runtime.releaseImageLoad(retainedURL) }
        retainedURL = nil
        if let retainedRequest { runtime.releaseRequestedImage(retainedRequest) }
        retainedRequest = nil
        child.unmount()
        super.unmount()
    }

    override package var structuralChildren: [ViewNode] { [child] }
    override package var layoutChildren: [ViewNode] { child.layoutChildren }
    override package var nodeDescription: String { "AsyncImage" }
}
