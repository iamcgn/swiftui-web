// SDWebImage's WebP coder (decision 0029): still and animated WebP, which the browser decodes, as
// libwebp does for SDWebImageWebPCoder.
@_exported import SDWebImage

/// Reads WebP files, animated ones frame by frame.
public final class SDImageWebPCoder: SDImageBrowserCoder, @unchecked Sendable {
    public static let shared = SDImageWebPCoder()
    public init() { super.init(formats: [.webP]) }
    public required init?(animatedImageData data: Data?, options: SDImageCoderOptions?) { super.init(animatedImageData: data, options: options) }
}
