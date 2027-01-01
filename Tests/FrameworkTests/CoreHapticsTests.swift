// CoreHaptics' values on the web: a pattern round trips through AHAP's dictionary structure
// (as an app builds it and as a JSON file has it), bad entries throw CoreHaptics' errors by
// code, the capability reports the documented parameter ranges, and the players take dynamic
// parameters and curves under Apple's names.
import Testing
@testable import CoreHaptics
import AVFAudioHost
import WebFoundation

@Suite(.serialized) struct CoreHapticsTests {
    @Test func aPatternRoundTripsThroughItsDictionary() throws {
        let tap = CHHapticEvent(eventType: .hapticTransient, parameters: [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.75),
        ], relativeTime: 0.5)
        let hum = CHHapticEvent(eventType: .hapticContinuous, parameters: [], relativeTime: 1, duration: 2)
        let pattern = try CHHapticPattern(events: [tap, hum], parameterCurves: [
            CHHapticParameterCurve(parameterID: .hapticIntensityControl, controlPoints: [
                .init(relativeTime: 0, value: 0.25), .init(relativeTime: 1, value: 1),
            ], relativeTime: 0),
        ])
        let dictionary = try pattern.exportDictionary()
        #expect(dictionary[.version] as? Double == 1)
        let copy = try CHHapticPattern(dictionary: dictionary)
        #expect(copy.events.map(\.type) == [.hapticTransient, .hapticContinuous])
        #expect(copy.events.map(\.relativeTime) == [0.5, 1])
        #expect(copy.events[0].eventParameters.first?.parameterID == .hapticIntensity)
        #expect(copy.events[0].eventParameters.first?.value == 0.75)
        #expect(copy.duration == 3)
        #expect(copy.parameterCurves.first?.controlPoints.map(\.value) == [0.25, 1])
    }

    @Test func aCustomAudioEventKeepsItsWaveformThroughTheDictionary() throws {
        let dictionary: [CHHapticPattern.Key: Any] = [.pattern: [[CHHapticPattern.Key.event: [
            CHHapticPattern.Key.eventType: CHHapticEvent.EventType.audioCustom.rawValue, .time: 0.0,
            .eventWaveformPath: "tone.caf", .eventWaveformLoopEnabled: true, .eventWaveformUseVolumeEnvelope: false,
        ] as [CHHapticPattern.Key: Any]]]]
        let exported = try CHHapticPattern(dictionary: dictionary).exportDictionary()
        let entries = try #require(exported[.pattern] as? [Any])
        let event = try #require((entries.first as? [CHHapticPattern.Key: Any])?[.event] as? [CHHapticPattern.Key: Any])
        #expect(event[.eventType] as? String == "AudioCustom")
        #expect(event[.eventWaveformPath] as? String == "tone.caf")
        #expect(event[.eventWaveformLoopEnabled] as? Bool == true)
        #expect(event[.eventWaveformUseVolumeEnvelope] as? Bool == false)
        // A haptic event has no waveform, and its dictionary names none.
        let tap = try CHHapticPattern(events: [CHHapticEvent(eventType: .hapticTransient, parameters: [], relativeTime: 0)], parameters: [])
        let tapEntries = try #require(try tap.exportDictionary()[.pattern] as? [Any])
        let tapEvent = try #require((tapEntries.first as? [CHHapticPattern.Key: Any])?[.event] as? [CHHapticPattern.Key: Any])
        #expect(tapEvent[.eventWaveformPath] == nil)
    }

    @Test func aJSONShapedDictionaryLoadsAndAFileLoadsFromDisk() throws {
        let json = #"{"Version": 1.0, "Pattern": [{"Event": {"Time": 0, "EventType": "HapticTransient", "EventParameters": [{"ParameterID": "HapticSharpness", "ParameterValue": 0.5}]}}, {"Parameter": {"ParameterID": "HapticIntensityControl", "Time": 0.25, "ParameterValue": 0.5}}]}"#
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("tap-\(UUID().uuidString).ahap")
        try Data(json.utf8).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let pattern = try CHHapticPattern(contentsOf: url)
        #expect(pattern.events.count == 1)
        #expect(pattern.events[0].eventParameters.first?.parameterID == .hapticSharpness)
        #expect(pattern.parameters.first?.parameterID == .hapticIntensityControl)
        #expect(pattern.parameters.first?.relativeTime == 0.25)
    }

    @Test func badDictionariesThrowCoreHapticsErrors() {
        #expect(throws: CHHapticError.self) { try CHHapticPattern(dictionary: [:]) }
        do {
            _ = try CHHapticPattern(dictionary: [.pattern: [[CHHapticPattern.Key.event: [CHHapticPattern.Key.time: 0]]]])
            Issue.record("an event with no type loaded")
        } catch CHHapticError.badEventEntry {
        } catch {
            Issue.record("unexpected \(error)")
        }
        do {
            _ = try CHHapticPattern(contentsOf: URL(fileURLWithPath: "/nonexistent/pattern.ahap"))
            Issue.record("a missing file loaded")
        } catch CHHapticError.fileNotFound {
        } catch {
            Issue.record("unexpected \(error)")
        }
        #expect(CHHapticError.errorDomain == CoreHapticsErrorDomain)
        #expect(CHHapticError(.engineNotRunning).errorCode == -4805)
        #expect(CHHapticError.Code(rawValue: -4899) == .memoryError)
    }

    @Test func theCapabilityReportsParameterRanges() throws {
        let capability = CHHapticEngine.capabilitiesForHardware()
        let intensity = try capability.attributes(forEventParameter: .hapticIntensity, eventType: .hapticTransient)
        #expect(intensity.minValue == 0 && intensity.maxValue == 1 && intensity.defaultValue == 1)
        let pan = try capability.attributes(forDynamicParameter: .audioPanControl)
        #expect(pan.minValue == -1)
        #expect(throws: CHHapticError.self) {
            try capability.attributes(forEventParameter: .init(rawValue: "Nope"), eventType: .hapticTransient)
        }
    }

    @Test func playersTakeParametersAndCurves() async throws {
        let engine = try CHHapticEngine()
        try engine.start()
        let event = CHHapticEvent(audioResourceID: 1, parameters: [], relativeTime: 0, duration: 0.5)
        #expect(event.type == .audioCustom)
        #expect(event.duration == 0.5)
        let pattern = try CHHapticPattern(events: [event], parameters: [])
        let player = try engine.makeAdvancedPlayer(with: pattern)
        player.isMuted = true
        let finished: CHHapticAdvancedPatternPlayerCompletionHandler = { _ in }
        player.completionHandler = finished
        try player.sendParameters([CHHapticDynamicParameter(parameterID: .hapticIntensityControl, value: 0.5, relativeTime: 0)],
                                  atTime: CHHapticTimeImmediate)
        try player.scheduleParameterCurve(CHHapticParameterCurve(parameterID: .audioVolumeControl, controlPoints: [], relativeTime: 0),
                                          atTime: CHHapticTimeImmediate)
        #expect(player.isMuted)
        let options: [AnyHashable: Any] = [CHHapticAudioResourceKeyLoopEnabled: true, CHHapticAudioResourceKeyUseVolumeEnvelope: false]
        _ = try engine.registerAudioResource(url(), options: options)
        try await engine.stop()
    }

    // Native only: the wait needs a timer, and wasm's test runner under node has no event loop to
    // run one ("async io not supported"). In a page the start ahead runs on the browser's timer.
    #if !os(WASI)
    /// A player started at a time ahead on the engine's clock buzzes then, and a cancel before
    /// it comes drops it.
    @Test func aStartAheadWaitsForItsTime() async throws {
        final class Motor: @unchecked Sendable { var buzzes: [[Int]] = [] }
        let motor = Motor()
        let saved = (_AVAudioHost.vibrate, _AVAudioHost.canVibrate)
        _AVAudioHost.vibrate = { motor.buzzes.append($0) }
        _AVAudioHost.canVibrate = { true }
        defer { (_AVAudioHost.vibrate, _AVAudioHost.canVibrate) = saved }
        let engine = try CHHapticEngine()
        try engine.start()
        let tap = CHHapticEvent(eventType: .hapticTransient, parameters: [CHHapticEventParameter(parameterID: .hapticIntensity, value: 1)], relativeTime: 0)
        let pattern = try CHHapticPattern(events: [tap], parameters: [])
        let player = try engine.makePlayer(with: pattern)
        try player.start(atTime: engine.currentTime + 0.1)
        #expect(motor.buzzes.isEmpty)
        // Under a busy test run the wake can come late, so wait for it, up to five seconds.
        for _ in 0..<100 where motor.buzzes.isEmpty { try await Task.sleep(nanoseconds: 50_000_000) }
        #expect(motor.buzzes.first == [30])
        let dropped = try engine.makePlayer(with: pattern)
        try dropped.start(atTime: engine.currentTime + 0.1)
        try dropped.cancel()
        try await Task.sleep(nanoseconds: 300_000_000)
        // The cancel's own stop is the only buzz after the first.
        let after: [[Int]] = Array(motor.buzzes.dropFirst())
        #expect(after == [[0]])
        try player.start(atTime: CHHapticTimeImmediate)
        #expect(motor.buzzes.last == [30])
    }
    #endif

    /// A pattern plays on a phone's motor as on and off steps (navigator.vibrate's pattern).
    @Test func aPatternBecomesTheMotorsSteps() throws {
        func intensity(_ value: Float) -> CHHapticEventParameter { CHHapticEventParameter(parameterID: .hapticIntensity, value: value) }
        let events: [CHHapticEvent] = [
            CHHapticEvent(eventType: .hapticTransient, parameters: [intensity(1)], relativeTime: 0),
            CHHapticEvent(eventType: .hapticContinuous, parameters: [intensity(0.8)], relativeTime: 0.1, duration: 0.2),
            // Inside the continuous event: joined with it.
            CHHapticEvent(eventType: .hapticTransient, parameters: [intensity(0.5)], relativeTime: 0.25),
            // No intensity, or sound only: no step.
            CHHapticEvent(eventType: .hapticTransient, parameters: [intensity(0)], relativeTime: 0.5),
            CHHapticEvent(audioResourceID: 1, parameters: [], relativeTime: 0.6, duration: 1),
            // A weak tap is shorter than a strong one.
            CHHapticEvent(eventType: .hapticTransient, parameters: [intensity(0)], relativeTime: 0.7),
            CHHapticEvent(eventType: .hapticTransient, parameters: [intensity(0.25)], relativeTime: 0.8),
        ]
        let steps = _vibrationSteps(try CHHapticPattern(events: events, parameters: []))
        // On 30, off 70, on 200, off 500, on 15.
        #expect(steps == [30, 70, 200, 500, 15], "\(steps)")
        // A pattern that starts later opens with a zero-length on step.
        let later = _vibrationSteps(try CHHapticPattern(events: [CHHapticEvent(eventType: .hapticTransient, parameters: [], relativeTime: 0.05)], parameters: []))
        #expect(later == [0, 50, 30])
        #expect(_vibrationSteps(try CHHapticPattern(events: [], parameters: [])).isEmpty)
    }

    private func url() -> URL { URL(fileURLWithPath: "/tmp/sound.wav") }
}
