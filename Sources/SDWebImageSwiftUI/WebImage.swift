// SDWebImageSwiftUI (decision 0029): `WebImage`, which loads a URL through SDWebImage's manager
// and shows it as an `Image`, and `AnimatedImage`, an `SDAnimatedImageView` in a SwiftUI view.
@_exported import SwiftUI
@_exported import SDWebImage

/// A progress view shown while an image loads.
public struct Indicator<T: View> {
    let content: (Binding<Bool>, Binding<Double>) -> T
    public init(@ViewBuilder content: @escaping (_ isAnimating: Binding<Bool>, _ progress: Binding<Double>) -> T) {
        self.content = content
    }
}

/// A spinning activity indicator.
public struct ActivityIndicator: View {
    @Binding var isAnimating: Bool
    public init(_ isAnimating: Binding<Bool>) { _isAnimating = isAnimating }
    public var body: some View { ProgressView() }
}

/// A bar that fills as the image arrives.
public struct ProgressIndicator: View {
    @Binding var isAnimating: Bool
    @Binding var progress: Double
    public init(_ isAnimating: Binding<Bool>, progress: Binding<Double>) {
        _isAnimating = isAnimating
        _progress = progress
    }
    public var body: some View { ProgressView(value: progress) }
}

extension Indicator where T == ActivityIndicator {
    public static var activity: Indicator<ActivityIndicator> { Indicator { animating, _ in ActivityIndicator(animating) } }
}

extension Indicator where T == ProgressIndicator {
    public static var progress: Indicator<ProgressIndicator> { Indicator { animating, progress in ProgressIndicator(animating, progress: progress) } }
}

/// An image loaded from a URL, shown as an `Image`, with a placeholder until it arrives.
public struct WebImage: View {
    let url: URL?
    let scale: CGFloat
    let options: SDWebImageOptions
    let context: SDWebImageContext?
    @Binding var isAnimating: Bool
    var capInsets: EdgeInsets?
    var resizingMode: Image.ResizingMode = .stretch
    var templateRenderingMode: Image.TemplateRenderingMode?
    var interpolationValue: Image.Interpolation?
    var antialiasedValue: Bool?
    var placeholderView: AnyView?
    var indicatorView: AnyView?
    var successAction: ((UIImage, Data?, SDImageCacheType) -> Void)?
    var failureAction: ((Error) -> Void)?
    @State private var loaded: Loaded?

    private struct LoadResult: @unchecked Sendable {
        let image: UIImage?
        let data: Data?
        let error: Error?
        let cacheType: SDImageCacheType
    }

    private struct Loaded: Equatable {
        let url: URL?
        let image: UIImage
        static func == (a: Loaded, b: Loaded) -> Bool { a.url == b.url && a.image === b.image }
    }

    public init(url: URL?, scale: CGFloat = 1, options: SDWebImageOptions = [], context: [SDWebImageContextOption: Any]? = nil,
                isAnimating: Binding<Bool> = .constant(true)) {
        self.url = url
        self.scale = scale
        self.options = options
        self.context = context
        _isAnimating = isAnimating
    }

    public var body: some View {
        Group {
            if let loaded, loaded.url == url {
                configured(Image(uiImage: loaded.image))
            } else if let placeholderView {
                placeholderView
            } else if let indicatorView {
                indicatorView
            } else {
                Color.clear
            }
        }
        .task(id: url) { await load() }
    }

    private func configured(_ image: Image) -> Image {
        var image = image
        if let capInsets { image = image.resizable(capInsets: capInsets, resizingMode: resizingMode) }
        if let templateRenderingMode { image = image.renderingMode(templateRenderingMode) }
        if let interpolationValue { image = image.interpolation(interpolationValue) }
        if let antialiasedValue { image = image.antialiased(antialiasedValue) }
        return image
    }

    @MainActor private func load() async {
        guard let url else { return }
        var context = context ?? [:]
        if context[.imageScaleFactor] == nil { context[.imageScaleFactor] = scale }
        nonisolated(unsafe) let given = context
        let options = options
        let result: LoadResult = await withCheckedContinuation { done in
            SDWebImageManager.shared.loadImage(with: url, options: options, context: given) { image, data, error, cacheType, _, _ in
                done.resume(returning: LoadResult(image: image, data: data, error: error, cacheType: cacheType))
            }
        }
        let (image, data, error, cacheType) = (result.image, result.data, result.error, result.cacheType)
        if let image {
            loaded = Loaded(url: url, image: image)
            successAction?(image, data, cacheType)
        } else if let error {
            failureAction?(error)
        }
    }

    /// Lets the image stretch to the frame it's given, as `Image.resizable` does.
    public func resizable(capInsets: EdgeInsets = EdgeInsets(), resizingMode: Image.ResizingMode = .stretch) -> WebImage {
        var copy = self
        copy.capInsets = capInsets
        copy.resizingMode = resizingMode
        return copy
    }
    public func renderingMode(_ renderingMode: Image.TemplateRenderingMode?) -> WebImage {
        var copy = self
        copy.templateRenderingMode = renderingMode
        return copy
    }
    public func interpolation(_ interpolation: Image.Interpolation) -> WebImage {
        var copy = self
        copy.interpolationValue = interpolation
        return copy
    }
    public func antialiased(_ isAntialiased: Bool) -> WebImage {
        var copy = self
        copy.antialiasedValue = isAntialiased
        return copy
    }
    /// What shows until the image arrives.
    public func placeholder<T: View>(@ViewBuilder content: () -> T) -> WebImage {
        var copy = self
        copy.placeholderView = AnyView(content())
        return copy
    }
    public func placeholder(_ image: Image?) -> WebImage {
        placeholder { if let image { image.resizable() } else { Color.clear } }
    }
    public func indicator<T>(_ indicator: Indicator<T>) -> WebImage {
        var copy = self
        copy.indicatorView = AnyView(indicator.content(.constant(true), .constant(0)))
        return copy
    }
    public func onSuccess(perform action: ((UIImage, Data?, SDImageCacheType) -> Void)? = nil) -> WebImage {
        var copy = self
        copy.successAction = action
        return copy
    }
    public func onFailure(perform action: ((Error) -> Void)? = nil) -> WebImage {
        var copy = self
        copy.failureAction = action
        return copy
    }
    public func onProgress(perform action: ((Int, Int) -> Void)? = nil) -> WebImage { self }
    public func purgeable(_ isPurgeable: Bool) -> WebImage { self }
    public func playbackRate(_ playbackRate: Double) -> WebImage { self }
    public func playbackMode(_ playbackMode: SDAnimatedImagePlaybackMode) -> WebImage { self }
    public func customLoopCount(_ loopCount: UInt?) -> WebImage { self }
    public func maxBufferSize(_ bufferSize: UInt?) -> WebImage { self }
    public func pausable(_ pausable: Bool) -> WebImage { self }
}

/// An `SDAnimatedImageView` as a SwiftUI view, loading from a URL, bytes or a bundled file.
public struct AnimatedImage: UIViewRepresentable {
    enum Source { case url(URL?, SDWebImageOptions, SDWebImageContext?), data(Data, CGFloat), name(String, Bundle?) }
    let source: Source
    @Binding var isAnimating: Bool
    var placeholderImage: UIImage?
    var successAction: ((UIImage, Data?, SDImageCacheType) -> Void)?
    var failureAction: ((Error) -> Void)?
    var contentModeValue: UIView.ContentMode = .scaleToFill

    public init(url: URL?, options: SDWebImageOptions = [], context: [SDWebImageContextOption: Any]? = nil,
                isAnimating: Binding<Bool> = .constant(true)) {
        source = .url(url, options, context)
        _isAnimating = isAnimating
    }
    public init(name: String, bundle: Bundle? = nil, isAnimating: Binding<Bool> = .constant(true)) {
        source = .name(name, bundle)
        _isAnimating = isAnimating
    }
    public init(data: Data, scale: CGFloat = 1, isAnimating: Binding<Bool> = .constant(true)) {
        source = .data(data, scale)
        _isAnimating = isAnimating
    }

    public func makeUIView(context: Context) -> SDAnimatedImageView {
        let view = SDAnimatedImageView()
        view.contentMode = contentModeValue
        switch source {
        case let .url(url, options, imageContext):
            view.sd_setImage(with: url, placeholderImage: placeholderImage, options: options, context: imageContext, progress: nil) { image, error, cacheType, _ in
                if let image { successAction?(image, nil, cacheType) } else if let error { failureAction?(error) }
            }
        case let .data(data, scale):
            view.image = SDAnimatedImage(data: data, scale: scale) ?? UIImage(data: data, scale: scale)
        case let .name(name, bundle):
            let url = (bundle ?? .main).url(forResource: name, withExtension: nil)
            view.image = url.flatMap { try? Data(contentsOf: $0) }.flatMap { SDAnimatedImage(data: $0) } ?? UIImage(named: name)
        }
        return view
    }

    public func updateUIView(_ uiView: SDAnimatedImageView, context: Context) {
        uiView.contentMode = contentModeValue
        if isAnimating, !uiView.isAnimating { uiView.startAnimating() } else if !isAnimating, uiView.isAnimating { uiView.stopAnimating() }
    }

    public func resizable(capInsets: EdgeInsets = EdgeInsets(), resizingMode: Image.ResizingMode = .stretch) -> AnimatedImage { self }
    public func placeholder(_ image: UIImage?) -> AnimatedImage {
        var copy = self
        copy.placeholderImage = image
        return copy
    }
    public func onSuccess(perform action: ((UIImage, Data?, SDImageCacheType) -> Void)? = nil) -> AnimatedImage {
        var copy = self
        copy.successAction = action
        return copy
    }
    public func onFailure(perform action: ((Error) -> Void)? = nil) -> AnimatedImage {
        var copy = self
        copy.failureAction = action
        return copy
    }
    public func indicator<T>(_ indicator: Indicator<T>) -> AnimatedImage { self }
    public func playbackRate(_ playbackRate: Double) -> AnimatedImage { self }
    public func customLoopCount(_ loopCount: UInt?) -> AnimatedImage { self }
}
