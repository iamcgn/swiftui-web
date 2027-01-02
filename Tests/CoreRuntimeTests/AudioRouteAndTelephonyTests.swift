// OldOS's voice memos, status bar and YouTube player: the audio session's ports and route, the
// network info of a page with no cellular radio, and the player members its YouTube view reads.
// This file imports MediaPlayer and not AVFoundation, as OldOS's shared file does: Apple's
// MediaPlayer brings AVFoundation's names (`AVAudioSession`) with it.
import Testing
import MediaPlayer
import CoreTelephony
import WebFoundation
// The macOS and Linux builds of these modules import Foundation without passing it on.
#if !os(WASI)
import Foundation
#else
import SwiftUI   // NSValue is WebGraphics' on wasm, which SwiftUI passes on
#endif

@Suite @MainActor struct AudioRouteAndTelephonyTests {
    @Test func theSessionRoutesTheMicrophoneOnlyWhenItRecords() throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback)
        #expect(session.currentRoute.inputs.isEmpty)
        #expect(session.currentRoute.outputs.map(\.portType) == [.builtInSpeaker])
        try session.setCategory(.playAndRecord)
        let mic = try #require(session.availableInputs?.first { $0.portType == .builtInMic })
        try session.setPreferredInput(mic)
        #expect(session.preferredInput === mic)
        #expect(session.currentRoute.inputs.first?.portType == .builtInMic)
        try session.setPreferredInputNumberOfChannels(session.maximumInputNumberOfChannels)
        #expect(session.preferredInputNumberOfChannels == 1)
        #expect(mic.channels?.count == 1)
        try session.setCategory(.record)
        #expect(session.currentRoute.outputs.isEmpty)
        try session.setCategory(.soloAmbient)
        #expect(AVAudioSession.routeChangeNotification.rawValue == "AVAudioSessionRouteChangeNotification")
    }

    @Test func aPageHasNoCarrier() {
        let info = CTTelephonyNetworkInfo()
        #expect(info.serviceSubscriberCellularProviders == nil)
        #expect(info.serviceCurrentRadioAccessTechnology == nil)
        #expect(info.serviceSubscriberCellularProviders?.first?.value.carrierName == nil)
        #expect(CTCellularData().restrictedState == .notRestricted)
        #expect(Notification.Name.CTServiceRadioAccessTechnologyDidChange.rawValue == "kCTServiceRadioAccessTechnologyDidChangeNotification")
    }

    @Test func aCellularLinkIsTheDataServicesRadio() {
        final class Link: @unchecked Sendable { var connection: _WebConnection? = _WebConnection(type: "cellular", effectiveType: "3g") }
        let link = Link()
        let saved = CTTelephonyNetworkInfo._connection
        CTTelephonyNetworkInfo._connection = { link.connection }
        defer { CTTelephonyNetworkInfo._connection = saved }
        let info = CTTelephonyNetworkInfo()
        #expect(info.serviceCurrentRadioAccessTechnology == ["0000000100000001": CTRadioAccessTechnologyHSDPA])
        #expect(info.dataServiceIdentifier == "0000000100000001")
        #expect(info.currentRadioAccessTechnology == CTRadioAccessTechnologyHSDPA)
        final class Heard: @unchecked Sendable { var services: [String] = []; var posted: [String] = [] }
        let heard = Heard()
        info.serviceSubscriberCellularProvidersDidUpdateNotifier = { heard.services.append($0) }
        let token = NotificationCenter.default.addObserver(forName: .CTRadioAccessTechnologyDidChange, object: nil, queue: nil) { note in
            heard.posted.append(note.object as? String ?? "none")
        }
        defer { NotificationCenter.default.removeObserver(token) }
        link.connection = _WebConnection(type: "cellular", effectiveType: "4g")
        info._connectionChanged()
        #expect(info.currentRadioAccessTechnology == CTRadioAccessTechnologyLTE)
        // The same speed again changes nothing; Wi-Fi leaves no cellular service.
        info._connectionChanged()
        link.connection = _WebConnection(type: "wifi", effectiveType: "4g")
        info._connectionChanged()
        #expect(info.serviceCurrentRadioAccessTechnology == nil && info.dataServiceIdentifier == nil)
        #expect(heard.services == ["0000000100000001", "0000000100000001"])
        #expect(heard.posted == [CTRadioAccessTechnologyLTE, "none"])
    }

    @Test func theBrowsersLinkNamesItsInterface() {
        #expect(_WebConnection(type: "wifi").interface == .wifi)
        #expect(_WebConnection(type: "cellular").interface == .cellular)
        #expect(_WebConnection(type: "ethernet").interface == .wiredEthernet)
        #expect(_WebConnection(type: "bluetooth").interface == .other)
        #expect(_WebConnection(type: "unknown").interface == nil && _WebConnection(type: nil).interface == nil)
        #expect(_WebConnection(type: "none").isNone)
        #expect(_WebConnection(type: "cellular", effectiveType: "slow-2g").radioAccessTechnology == CTRadioAccessTechnologyGPRS)
        #expect(_WebConnection(type: "cellular", effectiveType: "2g").radioAccessTechnology == CTRadioAccessTechnologyEdge)
        #expect(_WebConnection(type: "wifi", effectiveType: "2g").radioAccessTechnology == nil)
    }

    @Test func thePlayerAnswersWhatTheYouTubeViewReads() {
        let item = AVPlayerItem(asset: AVURLAsset(url: URL(string: "https://example.com/video.m3u8")!))
        item.preferredForwardBufferDuration = 6
        #expect(item.preferredForwardBufferDuration == 6)
        #expect(item.error == nil && item.loadedTimeRanges.isEmpty)
        let player = AVPlayer(playerItem: item)
        player.automaticallyWaitsToMinimizeStalling = false
        #expect(!player.automaticallyWaitsToMinimizeStalling)
        #expect(player.reasonForWaitingToPlay == nil && player.error == nil)
        player.playImmediately(atRate: 1)
        #expect(player.timeControlStatus == .playing)
        #expect(item.asset.duration == .invalid)
        let range = CMTimeRange(start: CMTime(seconds: 2), duration: CMTime(seconds: 3))
        #expect(range.end == CMTime(seconds: 5) && range.containsTime(CMTime(seconds: 4)) && !range.containsTime(CMTime(seconds: 5)))
        #expect(NSValue(timeRange: range).timeRangeValue == range)
        // Mixed timescales add in their least common multiple, as CMTimeAdd does: 1/1 + 1/4 is 5/4.
        let mixed = CMTimeRangeGetEnd(CMTimeRange(start: CMTime(value: 1, timescale: 1), duration: CMTime(value: 1, timescale: 4)))
        #expect(mixed.value == 5 && mixed.timescale == 4 && mixed.seconds == 1.25)
        let between = CMTimeRange(start: CMTime(value: 1, timescale: 1), end: CMTime(value: 7, timescale: 4))
        #expect(between.duration.value == 3 && between.duration.timescale == 4)
        #expect(CMTimeAdd(CMTime(value: 1, timescale: 30), CMTime(value: 1, timescale: 25)).timescale == 150)
    }

    /// The recorded times of a periodic observer, kept off the main actor.
    final class Times: @unchecked Sendable {
        var seconds: [Double] = []
    }

    // OldOS's YouTube scrubber: a periodic observer hears the playing time move on, and stops
    // hearing it once removed. Not under the wasm test runner: Node's WASI has no timers for a
    // sleeping task ("async io not supported"), and the observer waits by sleeping.
    #if !os(WASI)
    @Test func aPeriodicObserverHearsThePlayingTime() async throws {
        let item = AVPlayerItem(url: URL(string: "https://example.com/video.mp4")!)
        let player = AVPlayer(playerItem: item)
        let times = Times()
        let token = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.05, preferredTimescale: 600), queue: .main) { time in
            times.seconds.append(time.seconds)
        }
        try await Task.sleep(nanoseconds: 150_000_000)
        #expect(times.seconds.isEmpty)   // paused: no ticks
        player.play()
        #expect(times.seconds.count == 1 && times.seconds[0] < 0.05)   // told the rate changed
        for _ in 0..<100 where times.seconds.count < 4 { try await Task.sleep(nanoseconds: 50_000_000) }
        #expect(times.seconds.count >= 4)
        #expect(zip(times.seconds, times.seconds.dropFirst()).allSatisfy { $0 <= $1 })
        #expect(player.currentTime().seconds > 0)
        player.removeTimeObserver(token)
        let heard = times.seconds.count
        try await Task.sleep(nanoseconds: 200_000_000)
        #expect(times.seconds.count == heard)
        player.pause()
        let pausedAt = player.currentTime()
        try await Task.sleep(nanoseconds: 50_000_000)
        #expect(player.currentTime() == pausedAt)
        player.seek(to: CMTime(seconds: 10))
        #expect(player.currentTime().seconds == 10)
    }

    // A call queued on the observer's own queue before the observer is removed does not begin
    // after the removal returns (review issue 488).
    @Test func aCallQueuedBeforeRemovalDoesNotBegin() async {
        let player = AVPlayer(playerItem: AVPlayerItem(url: URL(string: "https://example.com/video.mp4")!))
        let queue = DispatchQueue(label: "observer")
        let gate = DispatchSemaphore(value: 0)
        let times = Times()
        let token = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 10, preferredTimescale: 600), queue: queue) { time in
            times.seconds.append(time.seconds)
        }
        queue.async { gate.wait() }   // hold the queue
        player.play()                 // queues the started call behind the hold
        player.removeTimeObserver(token)
        gate.signal()
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in queue.async { done.resume() } }
        #expect(times.seconds.isEmpty)
        player.pause()
    }
    #endif
}

