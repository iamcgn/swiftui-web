// SDWebImage's loading: the manager that downloads an image, decodes it with the coders and keeps
// it in the memory cache, and the `sd_setImage` calls image views and buttons load through.
@_exported import UIKit
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// How a load behaves.
public struct SDWebImageOptions: OptionSet, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    public static let retryFailed = SDWebImageOptions(rawValue: 1 << 0)
    public static let lowPriority = SDWebImageOptions(rawValue: 1 << 1)
    public static let progressiveLoad = SDWebImageOptions(rawValue: 1 << 2)
    public static let refreshCached = SDWebImageOptions(rawValue: 1 << 3)
    public static let continueInBackground = SDWebImageOptions(rawValue: 1 << 4)
    public static let handleCookies = SDWebImageOptions(rawValue: 1 << 5)
    public static let allowInvalidSSLCertificates = SDWebImageOptions(rawValue: 1 << 6)
    public static let highPriority = SDWebImageOptions(rawValue: 1 << 7)
    public static let delayPlaceholder = SDWebImageOptions(rawValue: 1 << 8)
    public static let transformAnimatedImage = SDWebImageOptions(rawValue: 1 << 9)
    public static let avoidAutoSetImage = SDWebImageOptions(rawValue: 1 << 10)
    public static let scaleDownLargeImages = SDWebImageOptions(rawValue: 1 << 11)
    public static let queryMemoryData = SDWebImageOptions(rawValue: 1 << 12)
    public static let queryMemoryDataSync = SDWebImageOptions(rawValue: 1 << 13)
    public static let queryDiskDataSync = SDWebImageOptions(rawValue: 1 << 14)
    public static let fromCacheOnly = SDWebImageOptions(rawValue: 1 << 15)
    public static let fromLoaderOnly = SDWebImageOptions(rawValue: 1 << 16)
    public static let forceTransition = SDWebImageOptions(rawValue: 1 << 17)
    public static let avoidDecodeImage = SDWebImageOptions(rawValue: 1 << 18)
    public static let decodeFirstFrameOnly = SDWebImageOptions(rawValue: 1 << 19)
    public static let preloadAllFrames = SDWebImageOptions(rawValue: 1 << 20)
    public static let matchAnimatedImageClass = SDWebImageOptions(rawValue: 1 << 21)
    public static let waitStoreCache = SDWebImageOptions(rawValue: 1 << 22)
    public static let transformVectorImage = SDWebImageOptions(rawValue: 1 << 23)
    public static let avoidAutoCancelImage = SDWebImageOptions(rawValue: 1 << 24)
}

/// A load context key.
public struct SDWebImageContextOption: RawRepresentable, Hashable, Sendable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(_ rawValue: String) { self.rawValue = rawValue }
    public static let imageScaleFactor = SDWebImageContextOption("imageScaleFactor")
    public static let imageThumbnailPixelSize = SDWebImageContextOption("imageThumbnailPixelSize")
    public static let imagePreserveAspectRatio = SDWebImageContextOption("imagePreserveAspectRatio")
    public static let animatedImageClass = SDWebImageContextOption("animatedImageClass")
    public static let imageCoder = SDWebImageContextOption("imageCoder")
    public static let imageTransformer = SDWebImageContextOption("imageTransformer")
    public static let storeCacheType = SDWebImageContextOption("storeCacheType")
    public static let queryCacheType = SDWebImageContextOption("queryCacheType")
    public static let customManager = SDWebImageContextOption("customManager")
    public static let cacheKeyFilter = SDWebImageContextOption("cacheKeyFilter")
}

public typealias SDWebImageContext = [SDWebImageContextOption: Any]

/// Where a loaded image came from.
public enum SDImageCacheType: Int, Sendable {
    case none = 0, disk, memory, all
}

/// Why a load failed.
public enum SDWebImageError: Int, Error, Sendable {
    case invalidURL = 1000, badImageData = 1001, cacheNotModified = 1002, blackListed = 1003
    case invalidDownloadOperation = 2000, invalidDownloadStatusCode = 2001, cancelled = 2002
}

public typealias SDImageLoaderProgressBlock = (Int, Int, URL?) -> Void
public typealias SDExternalCompletionBlock = (UIImage?, Error?, SDImageCacheType, URL?) -> Void
public typealias SDInternalCompletionBlock = (UIImage?, Data?, Error?, SDImageCacheType, Bool, URL?) -> Void

/// The images loaded so far, by URL.
public final class SDImageCache: NSObject, @unchecked Sendable {
    public static let shared = SDImageCache()
    private let lock = NSLock()
    private var images: [String: UIImage] = [:]
    private var order: [String] = []
    /// The most images kept; the oldest go first.
    public var countLimit = 200

    public override init() {}

    public func store(_ image: UIImage?, forKey key: String?, completion: (() -> Void)? = nil) {
        if let image, let key {
            lock.withLock {
                if images.updateValue(image, forKey: key) == nil { order.append(key) }
                while order.count > countLimit, let oldest = order.first { order.removeFirst(); images.removeValue(forKey: oldest) }
            }
        }
        completion?()
    }
    public func imageFromCache(forKey key: String?) -> UIImage? { key.flatMap { k in lock.withLock { images[k] } } }
    public func imageFromMemoryCache(forKey key: String?) -> UIImage? { imageFromCache(forKey: key) }
    public func imageFromDiskCache(forKey key: String?) -> UIImage? { nil }
    public func removeImage(forKey key: String?, withCompletion completion: (() -> Void)? = nil) {
        if let key { lock.withLock { images.removeValue(forKey: key); order.removeAll { $0 == key } } }
        completion?()
    }
    public func clearMemory() { lock.withLock { images = [:]; order = [] } }
    public func clearDisk(onCompletion completion: (() -> Void)? = nil) { completion?() }
    public func clear(with cacheType: SDImageCacheType = .all, completion: (() -> Void)? = nil) {
        clearMemory()
        completion?()
    }
    public func containsImage(forKey key: String?, cacheType: SDImageCacheType = .all, completion: ((SDImageCacheType) -> Void)? = nil) {
        completion?(imageFromCache(forKey: key) != nil ? .memory : .none)
    }
    public var totalCount: Int { lock.withLock { images.count } }
}

/// A load under way, which can be cancelled.
public final class SDWebImageCombinedOperation: NSObject, @unchecked Sendable {
    private let lock = NSLock()
    private var task: URLSessionDataTask?
    private var cancelledFlag = false
    var isCancelled: Bool { lock.withLock { cancelledFlag } }
    func attach(_ task: URLSessionDataTask) { lock.withLock { self.task = task } }
    public func cancel() {
        let task = lock.withLock { () -> URLSessionDataTask? in cancelledFlag = true; return self.task }
        task?.cancel()
    }
}

/// Downloads, decodes and caches images.
public final class SDWebImageManager: NSObject, @unchecked Sendable {
    public static let shared = SDWebImageManager()
    public let imageCache: SDImageCache
    public var session: URLSession = .shared

    public override convenience init() { self.init(cache: .shared) }
    public init(cache: SDImageCache) { imageCache = cache }

    public func cacheKey(for url: URL?) -> String? { url?.absoluteString }

    /// Loads `url`, from the cache when it's there; `completed` runs on the main queue.
    @discardableResult
    public func loadImage(with url: URL?, options: SDWebImageOptions = [], context: SDWebImageContext? = nil,
                          progress: SDImageLoaderProgressBlock? = nil,
                          completed: @escaping SDInternalCompletionBlock) -> SDWebImageCombinedOperation? {
        let operation = SDWebImageCombinedOperation()
        nonisolated(unsafe) let done = completed
        guard let url, let key = cacheKey(for: url) else {
            DispatchQueue.main.async { done(nil, nil, SDWebImageError.invalidURL, .none, true, url) }
            return operation
        }
        if !options.contains(.refreshCached), !options.contains(.fromLoaderOnly), let cached = imageCache.imageFromCache(forKey: key) {
            DispatchQueue.main.async { done(cached, cached.data, nil, .memory, true, url) }
            return operation
        }
        if options.contains(.fromCacheOnly) {
            DispatchQueue.main.async { done(nil, nil, nil, .none, true, url) }
            return operation
        }
        var decodeOptions: SDImageCoderOptions = [:]
        if let scale = context?[.imageScaleFactor] { decodeOptions[.decodeScaleFactor] = scale }
        if options.contains(.decodeFirstFrameOnly) { decodeOptions[.decodeFirstFrameOnly] = true }
        nonisolated(unsafe) let codeOptions = decodeOptions
        let cache = imageCache
        let preload = options.contains(.preloadAllFrames)
        let task = session.dataTask(with: url) { data, response, error in
            let image: UIImage?
            let failure: Error?
            if operation.isCancelled {
                image = nil; failure = SDWebImageError.cancelled
            } else if let status = (response as? HTTPURLResponse)?.statusCode, !(200..<400).contains(status) {
                image = nil; failure = SDWebImageError.invalidDownloadStatusCode
            } else if let data, error == nil {
                let decoded = SDImageCodersManager.shared.decodedImage(with: data, options: codeOptions)
                if preload { (decoded as? SDAnimatedImage)?.preloadAllFrames() }
                if let decoded { cache.store(decoded, forKey: key) }
                image = decoded; failure = decoded == nil ? SDWebImageError.badImageData : nil
            } else {
                image = nil; failure = error ?? SDWebImageError.badImageData
            }
            nonisolated(unsafe) let result = (image, data, failure)
            DispatchQueue.main.async { done(result.0, result.1, result.2, .none, true, url) }
        }
        operation.attach(task)
        task.resume()
        return operation
    }

    public func cancelAll() {}
}

/// Downloads images without caching them (what the manager uses underneath).
public final class SDWebImageDownloader: NSObject, @unchecked Sendable {
    public static let shared = SDWebImageDownloader()
    public func setValue(_ value: String?, forHTTPHeaderField field: String) {}
    @discardableResult
    public func downloadImage(with url: URL?, completed: ((UIImage?, Data?, Error?, Bool) -> Void)?) -> SDWebImageCombinedOperation? {
        nonisolated(unsafe) let done = completed
        return SDWebImageManager(cache: SDImageCache()).loadImage(with: url, options: [.fromLoaderOnly]) { image, data, error, _, finished, _ in
            done?(image, data, error, finished)
        }
    }
}

/// Loads images ahead of time into the cache.
public final class SDWebImagePrefetcher: NSObject, @unchecked Sendable {
    public static let shared = SDWebImagePrefetcher()
    public var manager = SDWebImageManager.shared
    public func prefetchURLs(_ urls: [URL]?) { prefetchURLs(urls, progress: nil, completed: nil) }
    public func prefetchURLs(_ urls: [URL]?, progress: ((UInt, UInt) -> Void)?, completed: ((UInt, UInt) -> Void)?) {
        guard let urls, !urls.isEmpty else { completed?(0, 0); return }
        for url in urls { manager.loadImage(with: url) { _, _, _, _, _, _ in } }
    }
    public func cancelPrefetching() {}
}

@MainActor private var currentLoads: [ObjectIdentifier: SDWebImageCombinedOperation] = [:]

extension UIImageView {
    /// Loads `url` into the image view, showing `placeholder` meanwhile.
    public func sd_setImage(with url: URL?, placeholderImage placeholder: UIImage? = nil, options: SDWebImageOptions = [],
                            context: SDWebImageContext? = nil, progress: SDImageLoaderProgressBlock? = nil,
                            completed: SDExternalCompletionBlock? = nil) {
        sd_cancelCurrentImageLoad()
        if !options.contains(.delayPlaceholder) { image = placeholder }
        nonisolated(unsafe) let done = completed
        let id = ObjectIdentifier(self)
        let finish: @Sendable (UIImage?, Data?, Error?, SDImageCacheType, Bool, URL?) -> Void = { [weak self] image, _, error, cacheType, _, url in
            MainActor.assumeIsolated {
                currentLoads[id] = nil
                guard let self else { return }
                if let image, !options.contains(.avoidAutoSetImage) { self.image = image }
                else if image == nil, options.contains(.delayPlaceholder) { self.image = placeholder }
            }
            done?(image, error, cacheType, url)
        }
        let operation = SDWebImageManager.shared.loadImage(with: url, options: options, context: context, progress: progress, completed: finish)
        currentLoads[id] = operation
    }
    public func sd_setImage(with url: URL?, completed: SDExternalCompletionBlock?) {
        sd_setImage(with: url, placeholderImage: nil, options: [], context: nil, progress: nil, completed: completed)
    }
    public func sd_setImage(with url: URL?, placeholderImage placeholder: UIImage?, completed: SDExternalCompletionBlock?) {
        sd_setImage(with: url, placeholderImage: placeholder, options: [], context: nil, progress: nil, completed: completed)
    }
    public func sd_cancelCurrentImageLoad() {
        currentLoads.removeValue(forKey: ObjectIdentifier(self))?.cancel()
    }
}
