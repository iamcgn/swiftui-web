// `AVSampleBufferDisplayLayer`: a layer an app feeds decoded frames to itself (a video call's
// picture, a custom decoder's output). The web has no decoder pipeline behind it, so frames
// are accepted and not drawn; picture in picture names the layer as one of its sources.
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif
import UIKitWebCore

/// A layer that shows sample buffers an app enqueues.
open class AVSampleBufferDisplayLayer: CALayer {
    /// How a frame fills the layer.
    open var videoGravity: AVLayerVideoGravity = .resizeAspect
    /// Whether the layer takes another frame: always, as frames are dropped here.
    open var isReadyForMoreMediaData: Bool { true }
    /// Whether the layer stopped taking frames because one failed to decode: never here.
    open var requiresFlushToResumeDecoding: Bool { false }
    /// How many frames were enqueued since the last flush.
    open private(set) var enqueuedCount = 0

    public required init() { super.init() }
    public override init(layer: Any) {
        super.init(layer: layer)
        if let other = layer as? AVSampleBufferDisplayLayer { videoGravity = other.videoGravity }
    }

    /// Takes a frame. Nothing decodes or draws it on the web.
    open func enqueue(_ sampleBuffer: CMSampleBuffer) { enqueuedCount += 1 }
    /// Drops the frames waiting to be shown.
    open func flush() { enqueuedCount = 0 }
    /// Drops the frames waiting to be shown and the one on screen.
    open func flushAndRemoveImage() { enqueuedCount = 0 }
}
