// Picture in picture: the controller UIKit apps make for a player layer, a sample-buffer layer
// or a video call, its delegates and AVKit's error. The browser's own picture in picture isn't
// wired to the host's video element yet, so the controller reports it as unsupported and a
// start fails through the delegate, as on a device without the feature.
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif
import SwiftUI
import AVFoundation

// MARK: - Errors

public let AVKitErrorDomain = "AVKitErrorDomain"

/// An error AVKit reports, such as a picture in picture that couldn't start.
public struct AVKitError: CustomNSError, Hashable, Sendable {
    public enum Code: Int, Sendable {
        case unknown = -1000
        case pictureInPictureStartFailed = -1001
    }

    public let code: Code
    public init(_ code: Code) { self.code = code }

    public static var errorDomain: String { AVKitErrorDomain }
    public var errorCode: Int { code.rawValue }

    public static var unknown: Code { .unknown }
    public static var pictureInPictureStartFailed: Code { .pictureInPictureStartFailed }
}

// MARK: - Delegates

/// Methods a picture in picture controller calls on its delegate; each has a do-nothing default.
@MainActor
public protocol AVPictureInPictureControllerDelegate: AnyObject {
    func pictureInPictureControllerWillStartPictureInPicture(_ pictureInPictureController: AVPictureInPictureController)
    func pictureInPictureControllerDidStartPictureInPicture(_ pictureInPictureController: AVPictureInPictureController)
    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController,
                                    failedToStartPictureInPictureWithError error: any Error)
    func pictureInPictureControllerWillStopPictureInPicture(_ pictureInPictureController: AVPictureInPictureController)
    func pictureInPictureControllerDidStopPictureInPicture(_ pictureInPictureController: AVPictureInPictureController)
    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController,
                                    restoreUserInterfaceForPictureInPictureStopWithCompletionHandler completionHandler: @escaping (Bool) -> Void)
    /// The async form of restoring the app's interface: true once it is restored.
    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController) async -> Bool
}

extension AVPictureInPictureControllerDelegate {
    public func pictureInPictureControllerWillStartPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {}
    public func pictureInPictureControllerDidStartPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {}
    public func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController,
                                           failedToStartPictureInPictureWithError error: any Error) {}
    public func pictureInPictureControllerWillStopPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {}
    public func pictureInPictureControllerDidStopPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {}
    public func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController,
                                           restoreUserInterfaceForPictureInPictureStopWithCompletionHandler completionHandler: @escaping (Bool) -> Void) {
        completionHandler(true)
    }
    public func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController) async -> Bool { true }
}

/// What a picture in picture window asks of an app that plays its own sample buffers.
@MainActor
public protocol AVPictureInPictureSampleBufferPlaybackDelegate: AnyObject {
    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController, setPlaying playing: Bool)
    func pictureInPictureControllerTimeRangeForPlayback(_ pictureInPictureController: AVPictureInPictureController) -> CMTimeRange
    func pictureInPictureControllerIsPlaybackPaused(_ pictureInPictureController: AVPictureInPictureController) -> Bool
    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController,
                                    didTransitionToRenderSize newRenderSize: CMVideoDimensions)
    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController,
                                    skipByInterval skipInterval: CMTime, completion completionHandler: @escaping () -> Void)
    /// The async form of skipping.
    func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController, skipByInterval skipInterval: CMTime) async
    func pictureInPictureControllerShouldProhibitBackgroundAudioPlayback(_ pictureInPictureController: AVPictureInPictureController) -> Bool
}

extension AVPictureInPictureSampleBufferPlaybackDelegate {
    public func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController,
                                           skipByInterval skipInterval: CMTime, completion completionHandler: @escaping () -> Void) {
        completionHandler()
    }
    public func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController, skipByInterval skipInterval: CMTime) async {}
    public func pictureInPictureControllerShouldProhibitBackgroundAudioPlayback(_ pictureInPictureController: AVPictureInPictureController) -> Bool { false }
}

// MARK: - Controller

/// The view controller a video call shows in its picture in picture window.
@MainActor
open class AVPictureInPictureVideoCallViewController: UIViewController {}

/// Shows a player's video in a floating window over other apps. Not supported on the web yet:
/// the controller is made and kept, nothing is possible, and a start fails through the delegate.
@MainActor
open class AVPictureInPictureController: NSObject {
    /// Where the window's picture comes from.
    @MainActor
    public final class ContentSource: NSObject {
        public let playerLayer: AVPlayerLayer?
        public let sampleBufferDisplayLayer: AVSampleBufferDisplayLayer?
        public private(set) weak var sampleBufferPlaybackDelegate: AVPictureInPictureSampleBufferPlaybackDelegate?
        public let activeVideoCallSourceView: UIView?
        public let activeVideoCallContentViewController: AVPictureInPictureVideoCallViewController?

        public init(playerLayer: AVPlayerLayer) {
            self.playerLayer = playerLayer
            sampleBufferDisplayLayer = nil
            activeVideoCallSourceView = nil
            activeVideoCallContentViewController = nil
        }

        public init(sampleBufferDisplayLayer: AVSampleBufferDisplayLayer, playbackDelegate: AVPictureInPictureSampleBufferPlaybackDelegate) {
            playerLayer = nil
            self.sampleBufferDisplayLayer = sampleBufferDisplayLayer
            sampleBufferPlaybackDelegate = playbackDelegate
            activeVideoCallSourceView = nil
            activeVideoCallContentViewController = nil
        }

        public init(activeVideoCallSourceView sourceView: UIView, contentViewController: AVPictureInPictureVideoCallViewController) {
            playerLayer = nil
            sampleBufferDisplayLayer = nil
            activeVideoCallSourceView = sourceView
            activeVideoCallContentViewController = contentViewController
        }
    }

    /// Whether the device can show picture in picture: not yet on the web.
    public class func isPictureInPictureSupported() -> Bool { false }

    /// The image of a button that starts picture in picture.
    public class var pictureInPictureButtonStartImage: UIImage { pictureInPictureButtonStartImage(compatibleWith: nil) }
    /// The image of a button that stops picture in picture.
    public class var pictureInPictureButtonStopImage: UIImage { pictureInPictureButtonStopImage(compatibleWith: nil) }
    public class func pictureInPictureButtonStartImage(compatibleWith traitCollection: UITraitCollection?) -> UIImage {
        UIImage(systemName: "pip.enter", compatibleWith: traitCollection) ?? UIImage()
    }
    public class func pictureInPictureButtonStopImage(compatibleWith traitCollection: UITraitCollection?) -> UIImage {
        UIImage(systemName: "pip.exit", compatibleWith: traitCollection) ?? UIImage()
    }

    public var contentSource: ContentSource?
    public weak var delegate: AVPictureInPictureControllerDelegate?
    /// Whether picture in picture can start now: never on the web yet.
    public private(set) var isPictureInPicturePossible = false
    public private(set) var isPictureInPictureActive = false
    public private(set) var isPictureInPictureSuspended = false
    public var canStartPictureInPictureAutomaticallyFromInline = false
    public var requiresLinearPlayback = false

    /// The player layer the window shows, for a controller made from one.
    public var playerLayer: AVPlayerLayer { contentSource?.playerLayer ?? fallbackLayer }
    private lazy var fallbackLayer = AVPlayerLayer()

    /// A controller for a player layer. Nil where picture in picture isn't supported, as on iOS.
    public convenience init?(playerLayer: AVPlayerLayer) {
        guard Self.isPictureInPictureSupported() else { return nil }
        self.init(contentSource: ContentSource(playerLayer: playerLayer))
    }

    public init(contentSource: ContentSource) {
        self.contentSource = contentSource
        super.init()
    }

    /// Asks for the window. It can't open on the web, so the delegate hears that the start failed.
    public func startPictureInPicture() {
        delegate?.pictureInPictureController(self, failedToStartPictureInPictureWithError: AVKitError(.pictureInPictureStartFailed))
    }

    /// Closes the window: none is open on the web.
    public func stopPictureInPicture() {}

    /// Asks the sample-buffer delegate for its playback state again: nothing shows it here.
    public func invalidatePlaybackState() {}
}
