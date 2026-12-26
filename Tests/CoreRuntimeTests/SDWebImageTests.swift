// SDWebImage's web version (decision 0029): formats read from their headers, an animated GIF's
// frames, delays and loop count, the player stepping through them, the image view playing them,
// the coders manager's order and the memory cache. Nothing here loads from the network.
import Testing
import SDWebImage
import SDWebImageWebPCoder
import SDWebImageSwiftUI

/// A 1×1 GIF of two frames, 0.1 s and 0.2 s, that loops 3 times.
private let twoFrameGIF = Data([
    0x47, 0x49, 0x46, 0x38, 0x39, 0x61, 0x01, 0x00, 0x01, 0x00, 0x80, 0x00, 0x00,
    0x00, 0x00, 0x00, 0xFF, 0xFF, 0xFF,
    0x21, 0xFF, 0x0B, 0x4E, 0x45, 0x54, 0x53, 0x43, 0x41, 0x50, 0x45, 0x32, 0x2E, 0x30, 0x03, 0x01, 0x03, 0x00, 0x00,
    0x21, 0xF9, 0x04, 0x00, 0x0A, 0x00, 0x00, 0x00,
    0x2C, 0x00, 0x00, 0x00, 0x00, 0x01, 0x00, 0x01, 0x00, 0x00, 0x02, 0x02, 0x44, 0x01, 0x00,
    0x21, 0xF9, 0x04, 0x00, 0x14, 0x00, 0x00, 0x00,
    0x2C, 0x00, 0x00, 0x00, 0x00, 0x01, 0x00, 0x01, 0x00, 0x00, 0x02, 0x02, 0x44, 0x01, 0x00,
    0x3B,
])
private let pngHeader = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
                              0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, 0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89])

@Suite struct SDWebImageTests {
    @Test func formatsComeFromTheHeader() {
        #expect(SDImageFormat.format(forImageData: twoFrameGIF) == .GIF)
        #expect(SDImageFormat.format(forImageData: pngHeader) == .PNG)
        #expect(SDImageFormat.format(forImageData: Data("not an image".utf8)) == .undefined)
        #expect(SDImageFormat.format(forImageData: nil) == .undefined)
    }

    @Test func animatedImagesKnowTheirFrames() throws {
        let image = try #require(SDAnimatedImage(data: twoFrameGIF))
        #expect(image.animatedImageFrameCount == 2 && image.animatedImageLoopCount == 3)
        #expect(abs(image.animatedImageDuration(at: 0) - 0.1) < 0.001 && abs(image.animatedImageDuration(at: 1) - 0.2) < 0.001)
        #expect(image.animatedImageFormat == .GIF && image.sd_isAnimated)
        #expect(image.animatedImageFrame(at: 1) != nil && image.animatedImageFrame(at: 2) == nil)
        image.preloadAllFrames()
        #expect(image.isAllFramesLoaded)
        #expect(SDAnimatedImage(data: Data("nope".utf8)) == nil)
    }

    @Test func codersDecodeAndTheLastAddedAnswersFirst() {
        let manager = SDImageCodersManager()
        #expect(manager.canDecode(from: twoFrameGIF))
        #expect(manager.decodedImage(with: twoFrameGIF, options: nil) is SDAnimatedImage)
        let still = manager.decodedImage(with: twoFrameGIF, options: [.decodeFirstFrameOnly: true])
        #expect(still != nil && !(still is SDAnimatedImage))
        manager.addCoder(SDImageWebPCoder.shared)
        #expect(manager.coders?.last === SDImageWebPCoder.shared)
        #expect(!SDImageWebPCoder.shared.canDecode(from: twoFrameGIF))
        manager.removeCoder(SDImageWebPCoder.shared)
        #expect(manager.coders?.contains { $0 === SDImageWebPCoder.shared } == false)
    }

    @Test func theCacheKeepsTheNewest() {
        let cache = SDImageCache()
        cache.countLimit = 2
        for key in ["a", "b", "c"] { cache.store(UIImage(data: pngHeader), forKey: key) }
        #expect(cache.imageFromCache(forKey: "a") == nil && cache.imageFromCache(forKey: "c") != nil && cache.totalCount == 2)
        cache.clearMemory()
        #expect(cache.totalCount == 0)
    }

    @Test @MainActor func thePlayerStepsThroughFramesAndLoops() throws {
        let image = try #require(SDAnimatedImage(data: twoFrameGIF))
        let player = try #require(SDAnimatedImagePlayer(provider: image))
        var shown: [UInt] = []
        var loops: [UInt] = []
        player.animationFrameHandler = { index, _ in shown.append(index) }
        player.animationLoopHandler = { loops.append($0) }
        for _ in 0..<4 { player.advance() }
        #expect(shown == [1, 0, 1, 0] && loops == [1, 2])
        player.seekToFrame(at: 1, loopCount: 0)
        #expect(player.currentFrameIndex == 1 && player.totalFrameCount == 2)
    }

    @Test @MainActor func theImageViewPlaysTheFileAsItsAnimation() {
        let view = SDAnimatedImageView()
        let animated: SDAnimatedImage? = SDAnimatedImage(data: twoFrameGIF)
        #expect(animated != nil)
        view.image = animated
        #expect(view.animationImages?.count == 2 && view.animationRepeatCount == 3)
        #expect(abs(view.animationDuration - 0.3) < 0.001 && view.isAnimating && view.player != nil)
        view.stopAnimating()
        #expect(!view.isAnimating)
        view.image = UIImage(data: pngHeader)
        #expect(view.animationImages == nil && view.player == nil)
    }

    @Test @MainActor func webImageTakesItsModifiers() {
        _ = WebImage(url: nil).resizable().placeholder { Color.gray }.indicator(.activity).onSuccess { _, _, _ in }
        _ = AnimatedImage(data: twoFrameGIF).resizable()
    }
}
