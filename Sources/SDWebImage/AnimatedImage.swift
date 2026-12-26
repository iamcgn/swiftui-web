// SDWebImage's animated images: `SDAnimatedImage` (an image that knows its file's frames),
// `SDAnimatedImagePlayer` (steps through any frame provider on a clock) and `SDAnimatedImageView`
// (an image view that plays an animated image with that player).
@_exported import UIKit
import WebGraphics

/// An image made from an animated file, whose frames it gives one at a time.
open class SDAnimatedImage: UIImage, SDAnimatedImageProvider, @unchecked Sendable {
    private var frameReader: SDImageFrames?
    private var loadedFrames: [UInt: UIImage] = [:]
    private let framesLock = NSLock()

    public override init?(data: Data, scale: CGFloat) {
        guard let reader = SDImageFrames(data: data, scale: scale) else { return nil }
        super.init(data: data, scale: scale)
        frameReader = reader
    }
    public convenience init?(data: Data) { self.init(data: data, scale: 1) }
    public convenience init?(data: Data, scale: CGFloat, options: SDImageCoderOptions?) { self.init(data: data, scale: scale) }
    public convenience init?(contentsOfFile path: String) {
        guard let data = FileManager.default.contents(atPath: path) else { return nil }
        self.init(data: data, scale: 1)
    }
    public convenience init?(named name: String) {
        guard let url = Bundle.main.url(forResource: name, withExtension: nil), let data = try? Data(contentsOf: url) else { return nil }
        self.init(data: data, scale: 1)
    }

    public var animatedImageData: Data? { frameReader?.data }
    public var animatedImageFormat: SDImageFormat { .format(forImageData: frameReader?.data) }
    public var animatedImageFrameCount: UInt { frameReader?.count ?? 1 }
    /// How many times the file plays (0 for ever).
    public var animatedImageLoopCount: UInt { frameReader?.loopCount ?? 0 }
    public func animatedImageFrame(at index: UInt) -> UIImage? {
        if let frame = framesLock.withLock({ loadedFrames[index] }) { return frame }
        return frameReader?.frame(at: index)
    }
    public func animatedImageDuration(at index: UInt) -> TimeInterval { frameReader?.duration(at: index) ?? 0 }

    /// Decodes every frame now, so playing never waits for one.
    public func preloadAllFrames() {
        guard let reader = frameReader else { return }
        let frames = Dictionary(uniqueKeysWithValues: (0..<reader.count).compactMap { i in reader.frame(at: i).map { (i, $0) } })
        framesLock.withLock { loadedFrames = frames }
    }
    public func unloadAllFrames() { framesLock.withLock { loadedFrames = [:] } }
    public var isAllFramesLoaded: Bool { framesLock.withLock { UInt(loadedFrames.count) } == animatedImageFrameCount }
    public var sd_isAnimated: Bool { animatedImageFrameCount > 1 }
}

/// How a player goes through the frames.
public enum SDAnimatedImagePlaybackMode: UInt, Sendable {
    case normal = 0, reverse, bounce, reversedBounce
}

/// Plays a frame provider's frames on a clock, handing each to `animationFrameHandler`.
@MainActor
open class SDAnimatedImagePlayer: NSObject {
    public let animatedProvider: SDAnimatedImageProvider
    public private(set) var currentFrame: UIImage?
    public private(set) var currentFrameIndex: UInt = 0
    public private(set) var currentLoopCount: UInt = 0
    public let totalFrameCount: UInt
    public var totalLoopCount: UInt
    public var playbackRate: Double = 1
    public var playbackMode: SDAnimatedImagePlaybackMode = .normal
    public var maxBufferSize: UInt = 0
    public var animationFrameHandler: ((UInt, UIImage) -> Void)?
    public var animationLoopHandler: ((UInt) -> Void)?
    public private(set) var isPlaying = false
    private var clock: Task<Void, Never>?
    private var bouncingBack = false

    public init?(provider: SDAnimatedImageProvider) {
        guard provider.animatedImageFrameCount > 0 else { return nil }
        animatedProvider = provider
        totalFrameCount = provider.animatedImageFrameCount
        totalLoopCount = provider.animatedImageLoopCount
        currentFrame = provider.animatedImageFrame(at: 0)
    }

    public func startPlaying() {
        guard !isPlaying, totalFrameCount > 1 else { return }
        isPlaying = true
        clock = Task { [weak self] in
            while let self, self.isPlaying, !Task.isCancelled {
                let delay = self.animatedProvider.animatedImageDuration(at: self.currentFrameIndex) / max(0.01, self.playbackRate)
                try? await Task.sleep(nanoseconds: UInt64(max(0.01, delay) * 1_000_000_000))
                guard self.isPlaying, !Task.isCancelled else { return }
                self.advance()
            }
        }
    }
    public func pausePlaying() {
        isPlaying = false
        clock?.cancel()
        clock = nil
    }
    public func stopPlaying() {
        pausePlaying()
        seekToFrame(at: 0, loopCount: 0)
    }
    public func seekToFrame(at index: UInt, loopCount: UInt) {
        guard index < totalFrameCount else { return }
        currentFrameIndex = index
        currentLoopCount = loopCount
        show(index)
    }
    public func clearFrameBuffer() {}

    /// Steps to the next frame as the playback mode orders them, counting loops.
    package func advance() {
        let last = totalFrameCount - 1
        var next = currentFrameIndex
        var looped = false
        switch playbackMode {
        case .normal:
            if next == last { next = 0; looped = true } else { next += 1 }
        case .reverse:
            if next == 0 { next = last; looped = true } else { next -= 1 }
        case .bounce, .reversedBounce:
            let forward = (playbackMode == .bounce) != bouncingBack
            if forward { if next == last { bouncingBack.toggle(); next = last > 0 ? last - 1 : 0 } else { next += 1 } }
            else if next == 0 { bouncingBack.toggle(); looped = true; next = min(1, last) } else { next -= 1 }
        }
        if looped {
            currentLoopCount += 1
            animationLoopHandler?(currentLoopCount)
            if totalLoopCount > 0, currentLoopCount >= totalLoopCount {
                pausePlaying()
                return
            }
        }
        currentFrameIndex = next
        show(next)
    }

    private func show(_ index: UInt) {
        guard let frame = animatedProvider.animatedImageFrame(at: index) else { return }
        currentFrame = frame
        animationFrameHandler?(index, frame)
    }
}

/// An image view that plays an `SDAnimatedImage` frame by frame: its frames play as the image
/// view's animation, over the file's own delays and loop count, with a player alongside that
/// reports the frame showing.
open class SDAnimatedImageView: UIImageView {
    public private(set) var player: SDAnimatedImagePlayer?
    public var autoPlayAnimatedImage = true
    /// Whether `animationRepeatCount` replaces the file's own loop count.
    public var shouldCustomLoopCount = false
    public var playbackRate: Double = 1 { didSet { player?.playbackRate = playbackRate; replacePlayer() } }
    public var playbackMode: SDAnimatedImagePlaybackMode = .normal { didSet { player?.playbackMode = playbackMode } }
    public var maxBufferSize: UInt = 0
    public var resetFrameIndexWhenStopped = false
    public var clearBufferWhenStopped = false
    public var shouldIncrementalLoad = true
    /// The frame showing.
    public var currentFrame: UIImage? { player?.currentFrame ?? image }
    public var currentFrameIndex: UInt { player?.currentFrameIndex ?? 0 }
    public var currentLoopCount: UInt { player?.currentLoopCount ?? 0 }

    open override var image: UIImage? {
        didSet { replacePlayer() }
    }

    private func replacePlayer() {
        player?.pausePlaying()
        player = nil
        guard let provider = image as? SDAnimatedImage, provider.animatedImageFrameCount > 1,
              let player = SDAnimatedImagePlayer(provider: provider) else {
            if animationImages != nil { animationImages = nil }
            return
        }
        player.playbackRate = playbackRate
        player.playbackMode = playbackMode
        player.maxBufferSize = maxBufferSize
        if shouldCustomLoopCount { player.totalLoopCount = UInt(max(0, animationRepeatCount)) }
        self.player = player
        let count = provider.animatedImageFrameCount
        animationImages = (0..<count).compactMap(provider.animatedImageFrame(at:))
        animationDuration = (0..<count).reduce(0) { $0 + provider.animatedImageDuration(at: $1) } / max(0.01, playbackRate)
        if !shouldCustomLoopCount { animationRepeatCount = Int(provider.animatedImageLoopCount) }
        if autoPlayAnimatedImage { startAnimating() }
    }

    open override func startAnimating() {
        super.startAnimating()
        player?.startPlaying()
    }
    open override func stopAnimating() {
        super.stopAnimating()
        guard let player else { return }
        if resetFrameIndexWhenStopped { player.stopPlaying() } else { player.pausePlaying() }
        if clearBufferWhenStopped { player.clearFrameBuffer() }
    }
}
