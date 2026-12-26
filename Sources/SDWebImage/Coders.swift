// SDWebImage's coders (decision 0029): the formats it reads, and the manager apps register coders
// with (`SDImageCodersManager.shared.addCoder(SDImageWebPCoder.shared)`). The browser decodes every
// format a page shows (PNG, JPEG, GIF, WebP, APNG), so each coder is a view of that one decoder,
// telling apart the formats it answers for by the file's own header.
@_exported import UIKit
import WebGraphics
#if os(WASI)
import WebImageIO
#endif

/// An image file's format, from its first bytes.
public struct SDImageFormat: RawRepresentable, Hashable, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let undefined = SDImageFormat(rawValue: -1)
    public static let JPEG = SDImageFormat(rawValue: 0)
    public static let PNG = SDImageFormat(rawValue: 1)
    public static let GIF = SDImageFormat(rawValue: 2)
    public static let TIFF = SDImageFormat(rawValue: 3)
    public static let webP = SDImageFormat(rawValue: 4)
    public static let HEIC = SDImageFormat(rawValue: 5)
    public static let HEIF = SDImageFormat(rawValue: 6)
    public static let PDF = SDImageFormat(rawValue: 7)
    public static let SVG = SDImageFormat(rawValue: 8)
    public static let BMP = SDImageFormat(rawValue: 9)
    public static let RAW = SDImageFormat(rawValue: 10)
    public static let AVIF = SDImageFormat(rawValue: 11)

    /// The format `data` is in, read from its header.
    public static func format(forImageData data: Data?) -> SDImageFormat {
        guard let data, let info = _ImageFileInfo(data) else { return .undefined }
        switch info.kind {
        case .png: return .PNG
        case .jpeg: return .JPEG
        case .gif: return .GIF
        case .webp: return .webP
        default: return .undefined
        }
    }
}

extension UIImage {
    /// The format of the bytes the image was made from.
    public var sd_imageFormat: SDImageFormat { .format(forImageData: data) }
    /// Whether the image is a file of more than one frame.
    public var sd_isAnimated: Bool {
        if let animated = self as? SDAnimatedImage { return animated.animatedImageFrameCount > 1 }
        return (images?.count ?? 0) > 1 || (data.flatMap(_ImageFileInfo.init)?.frameCount ?? 1) > 1
    }
}

/// A coder option's name.
public struct SDImageCoderOption: RawRepresentable, Hashable, Sendable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(_ rawValue: String) { self.rawValue = rawValue }
    public static let decodeFirstFrameOnly = SDImageCoderOption("decodeFirstFrameOnly")
    public static let decodeScaleFactor = SDImageCoderOption("decodeScaleFactor")
    public static let decodePreserveAspectRatio = SDImageCoderOption("decodePreserveAspectRatio")
    public static let decodeThumbnailPixelSize = SDImageCoderOption("decodeThumbnailPixelSize")
    public static let decodeFileExtensionHint = SDImageCoderOption("decodeFileExtensionHint")
    public static let decodeTypeIdentifierHint = SDImageCoderOption("decodeTypeIdentifierHint")
    public static let decodeUseLazyDecoding = SDImageCoderOption("decodeUseLazyDecoding")
    public static let decodeScaleDownLimitBytes = SDImageCoderOption("decodeScaleDownLimitBytes")
    public static let encodeFirstFrameOnly = SDImageCoderOption("encodeFirstFrameOnly")
    public static let encodeCompressionQuality = SDImageCoderOption("encodeCompressionQuality")
    public static let encodeBackgroundColor = SDImageCoderOption("encodeBackgroundColor")
    public static let encodeMaxPixelSize = SDImageCoderOption("encodeMaxPixelSize")
    public static let encodeMaxFileSize = SDImageCoderOption("encodeMaxFileSize")
    public static let encodeEmbedThumbnail = SDImageCoderOption("encodeEmbedThumbnail")
    public static let webImageContext = SDImageCoderOption("webImageContext")
}

public typealias SDImageCoderOptions = [SDImageCoderOption: Any]

/// Something that turns bytes into an image and back.
public protocol SDImageCoder: AnyObject {
    func canDecode(from data: Data?) -> Bool
    func decodedImage(with data: Data?, options: SDImageCoderOptions?) -> UIImage?
    func canEncode(to format: SDImageFormat) -> Bool
    func encodedData(with image: UIImage?, format: SDImageFormat, options: SDImageCoderOptions?) -> Data?
}

/// A coder that also reads files frame by frame.
public protocol SDAnimatedImageCoder: SDImageCoder, SDAnimatedImageProvider {
    init?(animatedImageData data: Data?, options: SDImageCoderOptions?)
}

/// The frames of an animated image.
public protocol SDAnimatedImageProvider: AnyObject {
    var animatedImageData: Data? { get }
    var animatedImageFrameCount: UInt { get }
    var animatedImageLoopCount: UInt { get }
    func animatedImageFrame(at index: UInt) -> UIImage?
    func animatedImageDuration(at index: UInt) -> TimeInterval
}

/// A coder for the formats the browser decodes, limited to those `formats` names.
open class SDImageBrowserCoder: NSObject, SDAnimatedImageCoder, @unchecked Sendable {
    let formats: Set<SDImageFormat>
    private let frames: SDImageFrames?

    package init(formats: Set<SDImageFormat>) {
        self.formats = formats
        frames = nil
    }

    public required init?(animatedImageData data: Data?, options: SDImageCoderOptions?) {
        guard let data, let frames = SDImageFrames(data: data, scale: Self.scale(options)) else { return nil }
        formats = [SDImageFormat.format(forImageData: data)]
        self.frames = frames
    }

    open func canDecode(from data: Data?) -> Bool { formats.contains(.format(forImageData: data)) }

    open func decodedImage(with data: Data?, options: SDImageCoderOptions?) -> UIImage? {
        guard let data, canDecode(from: data) else { return nil }
        let scale = Self.scale(options)
        if (options?[.decodeFirstFrameOnly] as? Bool) == true { return UIImage(data: data, scale: scale) }
        return SDAnimatedImage(data: data, scale: scale) ?? UIImage(data: data, scale: scale)
    }

    open func canEncode(to format: SDImageFormat) -> Bool { format == .PNG && formats.contains(.PNG) }

    open func encodedData(with image: UIImage?, format: SDImageFormat, options: SDImageCoderOptions?) -> Data? {
        guard canEncode(to: format), let image else { return nil }
        return image.data.flatMap { SDImageFormat.format(forImageData: $0) == .PNG ? $0 : nil } ?? image.pngData()
    }

    public var animatedImageData: Data? { frames?.data }
    public var animatedImageFrameCount: UInt { frames?.count ?? 0 }
    public var animatedImageLoopCount: UInt { frames?.loopCount ?? 0 }
    public func animatedImageFrame(at index: UInt) -> UIImage? { frames?.frame(at: index) }
    public func animatedImageDuration(at index: UInt) -> TimeInterval { frames?.duration(at: index) ?? 0 }

    static func scale(_ options: SDImageCoderOptions?) -> CGFloat {
        (options?[.decodeScaleFactor] as? CGFloat) ?? (options?[.decodeScaleFactor] as? Double).map { CGFloat($0) } ?? 1
    }
}

/// The browser's decoder for every format a page shows.
public final class SDImageIOCoder: SDImageBrowserCoder, @unchecked Sendable {
    public static let shared = SDImageIOCoder()
    public init() { super.init(formats: [.PNG, .JPEG, .GIF, .webP]) }
    public required init?(animatedImageData data: Data?, options: SDImageCoderOptions?) { super.init(animatedImageData: data, options: options) }
}

/// GIF files, frame by frame.
public final class SDImageGIFCoder: SDImageBrowserCoder, @unchecked Sendable {
    public static let shared = SDImageGIFCoder()
    public init() { super.init(formats: [.GIF]) }
    public required init?(animatedImageData data: Data?, options: SDImageCoderOptions?) { super.init(animatedImageData: data, options: options) }
}

/// Animated PNG files.
public final class SDImageAPNGCoder: SDImageBrowserCoder, @unchecked Sendable {
    public static let shared = SDImageAPNGCoder()
    public init() { super.init(formats: [.PNG]) }
    public required init?(animatedImageData data: Data?, options: SDImageCoderOptions?) { super.init(animatedImageData: data, options: options) }
}

/// WebP through ImageIO, as SDWebImage's built-in WebP coder does.
public final class SDImageAWebPCoder: SDImageBrowserCoder, @unchecked Sendable {
    public static let shared = SDImageAWebPCoder()
    public init() { super.init(formats: [.webP]) }
    public required init?(animatedImageData data: Data?, options: SDImageCoderOptions?) { super.init(animatedImageData: data, options: options) }
}

/// The coders SDWebImage asks in turn, the last added first.
public final class SDImageCodersManager: NSObject, SDImageCoder, @unchecked Sendable {
    public static let shared = SDImageCodersManager()
    private let lock = NSLock()
    private var list: [SDImageCoder] = [SDImageIOCoder.shared, SDImageGIFCoder.shared, SDImageAPNGCoder.shared]

    public override init() {}

    public var coders: [SDImageCoder]? {
        get { lock.withLock { list } }
        set { lock.withLock { list = newValue ?? [] } }
    }
    public func addCoder(_ coder: SDImageCoder) { lock.withLock { list.removeAll { $0 === coder }; list.append(coder) } }
    public func removeCoder(_ coder: SDImageCoder) { lock.withLock { list.removeAll { $0 === coder } } }

    private func first(_ test: (SDImageCoder) -> Bool) -> SDImageCoder? { lock.withLock { list.reversed().first(where: test) } }
    public func canDecode(from data: Data?) -> Bool { first { $0.canDecode(from: data) } != nil }
    public func decodedImage(with data: Data?, options: SDImageCoderOptions?) -> UIImage? {
        first { $0.canDecode(from: data) }?.decodedImage(with: data, options: options)
    }
    public func canEncode(to format: SDImageFormat) -> Bool { first { $0.canEncode(to: format) } != nil }
    public func encodedData(with image: UIImage?, format: SDImageFormat, options: SDImageCoderOptions?) -> Data? {
        first { $0.canEncode(to: format) }?.encodedData(with: image, format: format, options: options)
    }
}

/// An animated file's frames: their count, delays and loop count from its header, and each frame
/// as an image of the file at that index (the browser decodes it).
struct SDImageFrames {
    let data: Data
    let scale: CGFloat
    let info: _ImageFileInfo

    init?(data: Data, scale: CGFloat) {
        guard let info = _ImageFileInfo(data) else { return nil }
        self.data = data
        self.scale = scale
        self.info = info
    }

    var count: UInt { UInt(max(1, info.frameCount)) }
    var loopCount: UInt { UInt(max(0, info.loopCount ?? 0)) }
    /// A frame's delay, with the 0.1 s browsers and SDWebImage give a frame of under 0.011 s.
    func duration(at index: UInt) -> TimeInterval {
        guard Int(index) < info.frameDelays.count else { return info.frameCount > 1 ? 0.1 : 0 }
        let delay = info.frameDelays[Int(index)]
        return delay < 0.011 ? 0.1 : delay
    }
    func frame(at index: UInt) -> UIImage? {
        guard index < count else { return nil }
        #if os(WASI)
        if info.frameCount > 1 {
            let source = CGImageSourceCreateWithData(data, nil)
            if let source, let image = CGImageSourceCreateImageAtIndex(source, Int(index), nil) {
                return UIImage(cgImage: image, scale: scale, orientation: .up)
            }
        }
        #endif
        return UIImage(data: data, scale: scale)
    }
    var frames: [UIImage] { (0..<count).compactMap(frame(at:)) }
    var totalDuration: TimeInterval { (0..<count).reduce(0) { $0 + duration(at: $1) } }
}
