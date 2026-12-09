// CoreHaptics' values on the web: a pattern round trips through AHAP's dictionary structure
// (as an app builds it and as a JSON file has it), bad entries throw CoreHaptics' errors by
// code, the capability reports the documented parameter ranges, and the players take dynamic
// parameters and curves under Apple's names.
import Testing
import CoreHaptics
import WebFoundation

@Suite struct CoreHapticsTests {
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

    private func url() -> URL { URL(fileURLWithPath: "/tmp/sound.wav") }
}
