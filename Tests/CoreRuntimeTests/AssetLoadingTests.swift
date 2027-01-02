// A movie's asset loading (AVFoundation's `load(_:)` and `loadTracks(withMediaType:)`) over a
// stand-in for the browser's `<video>` metadata, and the seeking and queue players a video view
// drives: what Mlem's video view calls. The movie's length, picture and sound come from one read
// of the host per asset; sound the browser does not report is taken to be there; without a host
// or for a movie that fails to load, loading throws; an item keeps where it was sought to; and a
// queue player made from one item queues that item. An asset whose resource loader answers with
// the bytes is read from the URL made for them, not its own.
#if !os(WASI)
import AVFoundation
import AVCaptureHost
import UIKitWebCore   // CALayer's bounds, for AVPlayerLayer
import Foundation
import Testing
#if canImport(CoreGraphics)
import CoreGraphics
#endif

@MainActor
private enum StandInMetadata {
    nonisolated(unsafe) static var reads: [String] = []

    static func install(_ info: _AVMovieInfo?) {
        reads = []
        _AVFrameHost.info = { url, done in
            StandInMetadata.reads.append(url)
            Task { @MainActor in done(info) }
        }
    }
}

private final class AnswersWithBytes: NSObject, AVAssetResourceLoaderDelegate {
    func resourceLoader(_ resourceLoader: AVAssetResourceLoader,
                        shouldWaitForLoadingOfRequestedResource loadingRequest: AVAssetResourceLoadingRequest) -> Bool {
        loadingRequest.contentInformationRequest?.contentType = AVFileType.mp4.rawValue
        loadingRequest.dataRequest?.respond(with: Data([0, 0, 0, 0x18]))
        loadingRequest.finishLoading()
        return true
    }
}

@MainActor
@Suite(.serialized) struct AssetLoadingTests {
    // A URL of this suite's own: other suites' players read their movies' metadata too.
    let movie = URL(string: "https://example.com/asset-loading-clip.mp4")!

    /// The item learns its picture's size from the movie's metadata, and a layer showing it
    /// places the picture by its gravity.
    @Test func aLayerPlacesThePictureByItsSizeAndGravity() async throws {
        StandInMetadata.install(_AVMovieInfo(duration: 3, width: 1920, height: 1080, hasAudio: true))
        defer { _AVFrameHost.info = nil }
        let item = AVPlayerItem(asset: AVURLAsset(url: movie))
        let layer = AVPlayerLayer(player: AVPlayer(playerItem: item))
        layer.bounds = CGRect(x: 0, y: 0, width: 200, height: 200)
        #expect(layer.videoRect == .zero && item.presentationSize == .zero && !layer.isReadyForDisplay)
        for _ in 0..<100 where item.presentationSize == .zero { try await Task.sleep(nanoseconds: 10_000_000) }
        #expect(item.presentationSize == CGSize(width: 1920, height: 1080) && layer.isReadyForDisplay)
        #expect(layer.videoRect == CGRect(x: 0, y: 43.75, width: 200, height: 112.5))
        layer.videoGravity = .resizeAspectFill
        let filled = layer.videoRect
        #expect(abs(filled.minX + 77.7778) < 0.001 && filled.minY == 0 && abs(filled.width - 355.5556) < 0.001 && filled.height == 200)
        layer.videoGravity = .resize
        #expect(layer.videoRect == layer.bounds)
        #expect(AVMakeRect(aspectRatio: CGSize(width: 4, height: 3), insideRect: CGRect(x: 10, y: 10, width: 100, height: 100)) == CGRect(x: 10, y: 22.5, width: 100, height: 75))
    }

    @Test func durationAndTracksComeFromOneRead() async throws {
        StandInMetadata.install(_AVMovieInfo(duration: 12.5, width: 640, height: 360, hasAudio: false))
        defer { _AVFrameHost.info = nil }
        let asset = AVURLAsset(url: movie)
        let duration = try await asset.load(.duration)
        #expect(duration.seconds == 12.5)
        #expect(duration.timescale == 600)
        #expect(duration.value == 7500)
        let video = try await asset.loadTracks(withMediaType: .video)
        #expect(video.count == 1)
        #expect(video.first?.naturalSize == CGSize(width: 640, height: 360))
        #expect(try await video[0].load(.naturalSize) == CGSize(width: 640, height: 360))
        #expect(try await asset.loadTracks(withMediaType: .audio).isEmpty)
        let (length, playable) = try await asset.load(.duration, .isPlayable)
        #expect(length == duration)
        #expect(playable)
        // The item a player is made from keeps the same asset, so it is not read again.
        let item = AVPlayerItem(asset: asset)
        #expect(try await item.asset.load(.tracks).count == 1)
        #expect(StandInMetadata.reads.filter { $0 == movie.absoluteString } == [movie.absoluteString])
    }

    @Test func soundTheBrowserDoesNotReportIsTakenToBeThere() async throws {
        StandInMetadata.install(_AVMovieInfo(duration: .infinity, width: 0, height: 0, hasAudio: nil))
        defer { _AVFrameHost.info = nil }
        let asset = AVURLAsset(url: movie)
        #expect(try await asset.loadTracks(withMediaType: .audio).count == 1)
        #expect(try await asset.loadTracks(withMediaType: .video).isEmpty)
        #expect(try await asset.load(.duration) == .indefinite)
    }

    @Test func aMovieThatFailsToLoadThrows() async {
        StandInMetadata.install(nil)
        defer { _AVFrameHost.info = nil }
        await #expect(throws: AVError.self) { try await AVURLAsset(url: movie).load(.duration) }
        _AVFrameHost.info = nil
        await #expect(throws: AVError.self) { try await AVURLAsset(url: movie).loadTracks(withMediaType: .audio) }
    }

    @Test func aLoadersBytesAreReadFromTheURLMadeForThem() async throws {
        StandInMetadata.install(_AVMovieInfo(duration: 3, width: 4, height: 3, hasAudio: false))
        defer { _AVFrameHost.info = nil }
        let asset = AVURLAsset(url: URL(string: "in-memory-data://clip")!)
        let loader = AnswersWithBytes()
        asset.resourceLoader.setDelegate(loader, queue: .global())
        let duration = try await asset.load(.duration)
        #expect(duration.seconds == 3)
        // A data: URL, or a blob: URL while ResourceLoaderTests has its stand-in host installed.
        let read = StandInMetadata.reads.filter { !$0.hasPrefix("http") }
        #expect(read.count == 1 && (read.first?.hasPrefix("data:video/mp4;base64,") == true || read.first?.hasPrefix("blob:") == true))
    }

    /// An item is ready once the movie's metadata is read, with its length; a movie the
    /// browser can't read fails it, with an error.
    @Test func anItemIsReadyOnceItsMetadataIsRead() async throws {
        StandInMetadata.install(_AVMovieInfo(duration: 90, width: 640, height: 480, hasAudio: true))
        defer { _AVFrameHost.info = nil }
        let item = AVPlayerItem(url: movie)
        #expect(item.status == .unknown && item.duration == .invalid)
        for _ in 0..<100 where item.status == .unknown { try await Task.sleep(nanoseconds: 10_000_000) }
        #expect(item.status == .readyToPlay && item.duration.seconds == 90 && item.error == nil)
        StandInMetadata.install(nil)
        let broken = AVPlayerItem(url: URL(string: "https://example.com/asset-loading-broken.mp4")!)
        _ = broken.status
        for _ in 0..<100 where broken.status == .unknown { try await Task.sleep(nanoseconds: 10_000_000) }
        #expect(broken.status == .failed && broken.error is AVError)
    }

    @Test func itemsKeepWhereTheyWereSoughtTo() {
        let item = AVPlayerItem(url: movie)
        #expect(item.currentTime() == .zero)
        item.seek(to: CMTime(seconds: 4, preferredTimescale: 30), toleranceBefore: .zero, toleranceAfter: .zero, completionHandler: nil)
        #expect(item.currentTime().seconds == 4)
        let player: AVQueuePlayer = .init(playerItem: item)
        #expect(player.items.count == 1)
        #expect(player.currentTime().seconds == 4)
        player.seek(to: CMTime(value: 3, timescale: 2))
        #expect(item.currentTime().seconds == 1.5)
        #expect(CMTime(value: 1, timescale: 2) == CMTime(seconds: 0.5, preferredTimescale: 600))
        #expect(CMTime.invalid == CMTime.invalid)
    }
}
#endif
