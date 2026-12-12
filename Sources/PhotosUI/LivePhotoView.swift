// Live photo views, content editing extensions, the limited library picker and shared album
// posting. A live photo here is its still image, so a live photo view shows the still, and
// playback begins and ends at once: the delegate hears both, so an app's playback state
// settles. A page has no limited library to widen (the library is what the app saved and the
// person picked) and no shared albums to post to.
import SwiftUI
import Photos

// MARK: - Live photo view

/// How a live photo view plays: the whole moment or a hint of it.
public enum PHLivePhotoViewPlaybackStyle: Int, Sendable {
    case undefined = 0, full, hint
}

/// Which live photo badge to draw.
public struct PHLivePhotoBadgeOptions: OptionSet, Hashable, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    /// A badge drawn over the photo.
    public static let overContent = PHLivePhotoBadgeOptions(rawValue: 1 << 0)
    /// The badge of a live photo with its motion off.
    public static let liveOff = PHLivePhotoBadgeOptions(rawValue: 1 << 1)
}

/// Told when a live photo view plays.
@preconcurrency @MainActor
public protocol PHLivePhotoViewDelegate: AnyObject {
    func livePhotoView(_ livePhotoView: PHLivePhotoView, canBeginPlaybackWith playbackStyle: PHLivePhotoViewPlaybackStyle) -> Bool
    func livePhotoView(_ livePhotoView: PHLivePhotoView, willBeginPlaybackWith playbackStyle: PHLivePhotoViewPlaybackStyle)
    func livePhotoView(_ livePhotoView: PHLivePhotoView, didEndPlaybackWith playbackStyle: PHLivePhotoViewPlaybackStyle)
    func livePhotoView(_ livePhotoView: PHLivePhotoView, extraMinimumTouchDurationFor touch: UITouch,
                       with playbackStyle: PHLivePhotoViewPlaybackStyle) -> TimeInterval
}

extension PHLivePhotoViewDelegate {
    public func livePhotoView(_ livePhotoView: PHLivePhotoView, canBeginPlaybackWith playbackStyle: PHLivePhotoViewPlaybackStyle) -> Bool { true }
    public func livePhotoView(_ livePhotoView: PHLivePhotoView, willBeginPlaybackWith playbackStyle: PHLivePhotoViewPlaybackStyle) {}
    public func livePhotoView(_ livePhotoView: PHLivePhotoView, didEndPlaybackWith playbackStyle: PHLivePhotoViewPlaybackStyle) {}
    public func livePhotoView(_ livePhotoView: PHLivePhotoView, extraMinimumTouchDurationFor touch: UITouch,
                              with playbackStyle: PHLivePhotoViewPlaybackStyle) -> TimeInterval { 0 }
}

/// Shows a live photo: its still image, filling the view by the content mode.
open class PHLivePhotoView: UIView {
    private let imageView = UIImageView(frame: .zero)
    open weak var delegate: (any PHLivePhotoViewDelegate)?
    /// The live photo shown.
    open var livePhoto: PHLivePhoto? { didSet { imageView.image = livePhoto?._image } }
    open var isMuted = false
    /// The part of the photo shown, in unit coordinates.
    open var contentsRect = CGRect(x: 0, y: 0, width: 1, height: 1)
    /// The press that plays the photo (playback here begins and ends at once).
    open private(set) var playbackGestureRecognizer: UIGestureRecognizer = UILongPressGestureRecognizer(target: nil, action: nil)

    public override init(frame: CGRect) {
        super.init(frame: frame)
        imageView.frame = CGRect(origin: .zero, size: frame.size)
        imageView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        imageView.contentMode = .scaleAspectFill
        addSubview(imageView)
    }

    /// No archive to decode on the web: nil, as for an archive this class cannot read.
    public required init?(coder: NSCoder) { return nil }

    open override func layoutSubviews() {
        super.layoutSubviews()
        imageView.frame = bounds
    }

    /// Plays the photo: there is no motion to play, so the delegate hears playback begin and end.
    open func startPlayback(with playbackStyle: PHLivePhotoViewPlaybackStyle) {
        guard livePhoto != nil, delegate?.livePhotoView(self, canBeginPlaybackWith: playbackStyle) ?? true else { return }
        delegate?.livePhotoView(self, willBeginPlaybackWith: playbackStyle)
        delegate?.livePhotoView(self, didEndPlaybackWith: playbackStyle)
    }

    /// Stops playback (already ended).
    open func stopPlayback() {}

    /// The live photo badge: a symbol, struck through when the motion is off.
    open class func livePhotoBadgeImage(options badgeOptions: PHLivePhotoBadgeOptions = []) -> UIImage {
        UIImage(systemName: badgeOptions.contains(.liveOff) ? "livephoto.slash" : "livephoto") ?? UIImage()
    }
}

/// A live photo dragged, copied or shared as its still image.
extension PHLivePhoto: Transferable {
    public static var transferRepresentation: some TransferRepresentation<PHLivePhoto> {
        DataRepresentation(exportedContentType: .image) { (photo: PHLivePhoto) in photo._image?.pngData() ?? Data() }
    }
}

// MARK: - Content editing extensions

/// A photo editing extension's view controller: it edits an asset's input and hands back an
/// output for the app's change request.
@preconcurrency @MainActor
public protocol PHContentEditingController: AnyObject {
    /// Whether the extension reads an earlier edit's adjustment data.
    func canHandle(_ adjustmentData: PHAdjustmentData) -> Bool
    func startContentEditing(with contentEditingInput: PHContentEditingInput, placeholderImage: UIImage)
    func finishContentEditing(completionHandler: @escaping (PHContentEditingOutput?) -> Void)
    var shouldShowCancelConfirmation: Bool { get }
    func cancelContentEditing()
}

extension PHContentEditingController {
    /// The edit, once the extension has finished it.
    public func finishContentEditing() async -> PHContentEditingOutput? {
        await withCheckedContinuation { continuation in
            finishContentEditing { output in continuation.resume(returning: output) }
        }
    }
}

// MARK: - Limited library and shared albums

extension PHPhotoLibrary {
    /// Lets the person change which photos the app sees: the app sees all it saved and the
    /// person picked, so there is nothing to change.
    @MainActor
    public func presentLimitedLibraryPicker(from controller: UIViewController) {}

    /// Lets the person change which photos the app sees, then hands back the identifiers they
    /// added: none, as there is nothing to change.
    @MainActor
    public func presentLimitedLibraryPicker(from controller: UIViewController, completionHandler: @escaping ([String]) -> Void) {
        completionHandler([])
    }
}

/// The error a shared album post fails with: a page has no shared albums.
public struct _SharedAlbumUnavailable: Error, CustomStringConvertible {
    public var description: String { "Shared albums aren't available on the web." }
}

extension View {
    /// A sheet that posts the items to a shared album: a page has none, so when it shows, the
    /// binding resets and the completion hears an error.
    public func postToPhotosSharedAlbumSheet<Item: Transferable>(isPresented: Binding<Bool>, items: [Item], photoLibrary: PHPhotoLibrary,
                                                                defaultAlbumIdentifier: String? = nil,
                                                                completion: @escaping (Result<Void, any Error>) -> Void) -> some View {
        onChange(of: isPresented.wrappedValue, initial: true) { _, shown in
            guard shown else { return }
            isPresented.wrappedValue = false
            completion(.failure(_SharedAlbumUnavailable()))
        }
    }
}
