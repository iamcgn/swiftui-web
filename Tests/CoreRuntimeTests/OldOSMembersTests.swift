// Members OldOS calls: times in order, text a formatter writes, a map delegate's renderer of no
// overlay, the microphone data sources its voice memos look through, and a camera frame as a
// Core Image image.
import Testing
import SwiftUI
import SwiftUIWebCore
import AVFoundation
import MapKit
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif
#if !canImport(CoreGraphics) || os(WASI)
import WebGraphics
import WebCoreImage
#endif

@Suite @MainActor struct OldOSMembersTests {
    @Test func timesAreInOrder() {
        let half = CMTime(value: 1, timescale: 2), one = CMTime(seconds: 1)
        #expect(half < one && one > half)
        // CMTimeCompare puts an invalid time after every other, positive infinity included.
        #expect(half < CMTime.invalid && CMTime.positiveInfinity < CMTime.invalid && !(CMTime.invalid < half))
        #expect(CMTimeCompare(CMTime.invalid, CMTime.positiveInfinity) == 1 && CMTimeCompare(CMTime.invalid, CMTime.invalid) == 0)
        #expect(CMTimeMinimum(CMTime.invalid, half) == half && CMTimeMaximum(CMTime.invalid, half) == CMTime.invalid)
        #expect(CMTimeCompare(half, one) == -1 && CMTimeCompare(one, CMTime(value: 600, timescale: 600)) == 0
                && CMTimeCompare(one, half) == 1)
        #expect(CMTimeMaximum(half, one) == one && CMTimeMinimum(half, one) == half)
    }

    // Node's WASI runner has no timers for Task.sleep ("async io not supported"), so this
    // one runs natively.
    #if !os(WASI)
    @Test func aPlayingPlayersTimeObserverHearsTheTime() async throws {
        // The observer runs on the main actor, which the rest of the suite keeps busy, so the
        // test waits for what it expects (up to 10 s) instead of counting calls in a fixed time.
        let player = AVPlayer(playerItem: AVPlayerItem(url: URL(fileURLWithPath: "/clip.mp4")))
        let heard = HeardTimes()
        let queue = DispatchQueue(label: "times")
        let token = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.02, preferredTimescale: 600), queue: queue) { time in
            heard.append(time.seconds)
        }
        try await Task.sleep(nanoseconds: 100_000_000)
        #expect(heard.times.isEmpty)   // paused: no calls
        player.play()
        let played = try await waitUntil { heard.times.count >= 3 && (heard.times.last ?? 0) > 0.1 }
        #expect(played)
        player.pause()
        let stopped = player.currentTime().seconds
        queue.sync {}
        let playing = heard.times
        #expect(playing == playing.sorted() && stopped >= (playing.last ?? 0))
        try await Task.sleep(nanoseconds: 100_000_000)
        #expect(player.currentTime().seconds == stopped)   // paused: the time stays
        player.seek(to: CMTime(seconds: 10, preferredTimescale: 600))
        let jumped = try await waitUntil { heard.times.last == 10 }
        #expect(jumped)   // a jump is reported
        player.removeTimeObserver(token)
        queue.sync {}
        let count = heard.times.count
        player.play()
        try await Task.sleep(nanoseconds: 150_000_000)
        queue.sync {}
        #expect(heard.times.count == count && player.currentTime().seconds > 10)
        player.pause()
    }
    #endif

    @Test func aFormatterWritesTheText() {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        let date = Date(timeIntervalSince1970: 1_775_000_000)
        let written = formatter.string(from: date)
        #expect(written.count == 10)
        #expect(Text(date, formatter: formatter).resolvedString == written)
        let key: LocalizedStringKey = "Edited \(date, formatter: formatter)"
        #expect(Text(key).resolvedString == "Edited \(written)")
    }

    @Test func aRendererOfNoOverlayDrawsAnEmptyLine() {
        let renderer = MKOverlayRenderer()
        #expect((renderer.overlay as? MKPolyline)?.pointCount == 0)
        #expect(MKPolylineRenderer().polyline?.pointCount == 0)
    }

    @Test func theBrowsersMicrophoneHasNoDataSourceToFace() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord)
        let mic = try #require(session.availableInputs?.first { $0.portType == .builtInMic })
        #expect(mic.dataSources?.first(where: { $0.orientation == .back }) == nil)
        #expect(AVAudioSession.Orientation.back.rawValue == "Back" && AVAudioSession.PolarPattern.cardioid != .omnidirectional)
        try session.setCategory(.playback)
    }

    #if !canImport(CoreGraphics) || os(WASI)
    @Test func aCameraFrameBecomesAnImageInItsColors() throws {
        // One red and one blue pixel, stored blue-green-red-alpha as the web camera delivers them.
        let frame = CVPixelBuffer(width: 2, height: 1, bytes: [0, 0, 255, 255, 255, 0, 0, 255])
        let image = CIImage(cvPixelBuffer: frame)
        #expect(image.extent.size == CGSize(width: 2, height: 1))
        let content = try #require(image.cgImage?._content)
        guard case .bitmap(let bitmap) = content else { Issue.record("not a bitmap"); return }
        #expect(bitmap.pixels == [255, 0, 0, 255, 0, 0, 255, 255])
        let argb = CVPixelBuffer(width: 1, height: 1, pixelFormatType: kCVPixelFormatType_32ARGB, bytes: [255, 10, 20, 30])
        guard case .bitmap(let other)? = CIImage(cvImageBuffer: argb, options: nil).cgImage?._content else {
            Issue.record("not a bitmap"); return
        }
        #expect(other.pixels == [10, 20, 30, 255])
    }
    #endif
}

#if !os(WASI)
/// Whether `condition` holds within `seconds`, looked at every 10 ms.
private func waitUntil(seconds: Double = 10, _ condition: @Sendable () -> Bool) async throws -> Bool {
    let deadline = ContinuousClock.now + .milliseconds(Int(seconds * 1000))
    while !condition() {
        if ContinuousClock.now >= deadline { return false }
        try await Task.sleep(nanoseconds: 10_000_000)
    }
    return true
}

/// The times a periodic observer heard, from its queue.
private final class HeardTimes: @unchecked Sendable {
    private let lock = NSLock()
    private var heard: [Double] = []
    func append(_ time: Double) { lock.lock(); heard.append(time); lock.unlock() }
    var times: [Double] { lock.lock(); defer { lock.unlock() }; return heard }
}
#endif
