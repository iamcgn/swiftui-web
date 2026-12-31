// Speech's newer API (pf-speech) against a fake host: a SpeechAnalyzer feeding a transcriber's
// session the app's buffers, its results volatile then final and placed in the audio by time,
// the detector judging loudness, the asset inventory over the host's language packs, and what
// happens with no host. In AVAudioAndSpeechTests' suite, which is serialized, as both set the
// one speech host.
import Testing
import AVFoundation
import Speech
import WebFoundation

#if !os(WASI)
extension AVAudioAndSpeechTests {
    /// A host's session whose end of audio brings the final result at once, as the browser's
    /// recogniser does once it has heard the rest.
    final class AnalyzerSession: _SpeechSession {
        var appended: [([Float], Double)] = []
        var audioEnded = false, cancelled = false
        var finalText = ""
        var emit: (@MainActor (String, Bool) -> Void)?
        func append(_ samples: [Float], sampleRate: Double) { appended.append((samples, sampleRate)) }
        func endAudio() {
            audioEnded = true
            let emit = self.emit, text = finalText
            MainActor.assumeIsolated { emit?(text, true) }
        }
        func stop() {}
        func cancel() { cancelled = true }
    }

    private func analyzerHost(_ answer: _SpeechAvailability = .available) -> AnalyzerSession {
        _SpeechHost._reset()
        let session = AnalyzerSession()
        _SpeechHost.availability = { _, _, completion in completion(answer) }
        _SpeechHost.start = { locale, partial, result, _ in
            #expect(locale == "en-US" && partial)
            session.emit = result
            return session
        }
        return session
    }

    /// Waits (a few seconds at most) for the analyzer's work to reach the host.
    private func until(_ condition: () -> Bool) async throws {
        for _ in 0..<3_000 where !condition() { try await Task.sleep(nanoseconds: 1_000_000) }
        #expect(condition())
    }

    private func tenthOfASecond(_ level: Float) -> AnalyzerInput {
        AnalyzerInput(buffer: AVAudioPCMBuffer(samples: Array(repeating: level, count: 4_800), sampleRate: 48_000))
    }

    @Test func anAnalyzerFeedsTheTranscribersSessionAndItsResultsAreVolatileThenFinal() async throws {
        let session = analyzerHost()
        session.finalText = "hello world"
        let transcriber = SpeechTranscriber(locale: Locale(identifier: "en_US"), preset: .timeIndexedProgressiveTranscription)
        #expect(transcriber.selectedLocales == [Locale(identifier: "en_US")] && SpeechTranscriber.isAvailable)
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        let collector = Task {
            var seen: [SpeechTranscriber.Result] = []
            for try await result in transcriber.results { seen.append(result) }
            return seen
        }
        let (input, builder) = AsyncStream<AnalyzerInput>.makeStream()
        try await analyzer.start(inputSequence: input)
        builder.yield(tenthOfASecond(0.1))
        try await until { session.appended.count == 1 }
        #expect(session.appended[0].0.count == 4_800 && session.appended[0].1 == 48_000)
        session.emit?("hello", false)
        builder.yield(tenthOfASecond(0.1))
        try await until { session.appended.count == 2 }
        session.emit?("hello world", false)
        // The audio heard since the last finalization is volatile, through the second buffer.
        var volatileEnd: Double?
        for _ in 0..<3_000 {
            volatileEnd = await analyzer.volatileRange?.end.seconds
            if volatileEnd == 0.2 { break }
            try await Task.sleep(nanoseconds: 1_000_000)
        }
        #expect(volatileEnd == 0.2)
        builder.finish()
        try await analyzer.finalizeAndFinishThroughEndOfInput()
        let seen = try await collector.value
        #expect(seen.map(\.description) == ["hello", "hello world", "hello world"])
        #expect(seen.map(\.isFinal) == [false, false, true])
        #expect(seen[0].range.end.seconds == 0.1 && seen[2].range.start == .zero && seen[2].range.end.seconds == 0.2)
        #expect(session.audioEnded && !session.cancelled)
        #expect(await analyzer.volatileRange == nil)
        // The text carries the audio it was heard in.
        let text = seen[2].text
        #expect(text[AttributeScopes.SpeechAttributes.TimeRangeAttribute.self] == seen[2].range)
        #expect(text.rangeOfAudioTimeRangeAttributes(intersecting: CMTimeRange(start: CMTime(seconds: 0.05), duration: CMTime(seconds: 0.01))) == text.startIndex..<text.endIndex)
        #expect(text.rangeOfAudioTimeRangeAttributes(intersecting: CMTimeRange(start: CMTime(seconds: 1), duration: CMTime(seconds: 1))) == nil)
        _SpeechHost._reset()
    }

    /// An analyzer reads an audio file in buffers and, asked to, finishes after it.
    @Test func anAnalyzerTranscribesAnAudioFile() async throws {
        let session = analyzerHost()
        session.finalText = "from a file"
        let url = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("speech-\(UUID().uuidString).wav")
        defer { try? FileManager.default.removeItem(at: url) }
        let writer = try AVAudioFile(forWriting: url, settings: [AVSampleRateKey: 16_000.0, AVNumberOfChannelsKey: 1])
        try writer.write(from: AVAudioPCMBuffer(samples: Array(repeating: 0.1, count: 10_000), sampleRate: 16_000))
        writer.close()
        let transcriber = SpeechTranscriber(locale: Locale(identifier: "en_US"), preset: .progressiveTranscription)
        let collector = Task {
            var seen: [String] = []
            for try await result in transcriber.results { seen.append(String(result.text.characters)) }
            return seen
        }
        let analyzer = try await SpeechAnalyzer(inputAudioFile: try AVAudioFile(forReading: url), modules: [transcriber], finishAfterFile: true)
        let seen = try await collector.value
        #expect(seen.last == "from a file" && session.audioEnded)
        // In buffers of 4,096 frames: three for 10,000.
        #expect(session.appended.map(\.0.count) == [4_096, 4_096, 1_808] && session.appended.allSatisfy { $0.1 == 16_000 })
        _ = analyzer
        _SpeechHost._reset()
    }

    @Test func withoutAHostTheAnalyzerCannotStartAndNothingIsSupported() async throws {
        _SpeechHost._reset()
        let transcriber = SpeechTranscriber(locale: Locale(identifier: "en_US"), preset: .transcription)
        #expect(!SpeechTranscriber.isAvailable)
        #expect(await SpeechTranscriber.supportedLocales.isEmpty)
        #expect(await DictationTranscriber.installedLocales.isEmpty)
        #expect(await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: "en_US")) == nil)
        #expect(await AssetInventory.status(forModules: [transcriber]) == .unsupported)
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        let (input, _) = AsyncStream<AnalyzerInput>.makeStream()
        do {
            try await analyzer.start(inputSequence: input)
            Issue.record("started without a host")
        } catch {
            #expect((error as? SFSpeechError)?.code == .noModel)
            #expect(SFSpeechError.noModel ~= error)
        }
        // Speech's errors: a code in Speech's domain, or the service's words.
        #expect(SFSpeechError.errorDomain == SFSpeechErrorDomain && SFSpeechError(.timeout).code == .timeout)
        #expect(SFSpeechError("Speech: network").code == .internalServiceError && SFSpeechError(.audioReadFailed).errorCode == 2)
    }

    @Test func theAssetInventoryInstallsAndReservesTheHostsLanguagePacks() async throws {
        _SpeechHost._reset()
        nonisolated(unsafe) var installed = false
        _SpeechHost.availability = { _, install, completion in
            if install { installed = true }
            completion(installed ? .available : .downloadable)
        }
        _SpeechHost.start = { _, _, _, _ in nil }
        let transcriber = DictationTranscriber(locale: Locale(identifier: "en_US"), preset: .progressiveShortDictation)
        #expect(transcriber.reportingOptions == [.volatileResults] && transcriber.contentHints == [.shortForm])
        #expect(await AssetInventory.status(forModules: [transcriber]) == .supported)
        let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber])
        #expect(request?.progress.totalUnitCount == 1)
        try await request?.downloadAndInstall()
        #expect(installed && request?.progress.completedUnitCount == 1)
        #expect(await AssetInventory.status(forModules: [transcriber]) == .installed)
        #expect(try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) == nil)
        // Reserving a locale: once, then released.
        let locale = Locale(identifier: "en_US")
        #expect(try await AssetInventory.reserve(locale: locale))
        #expect(try await !AssetInventory.reserve(locale: locale))
        #expect(await AssetInventory.reservedLocales == [locale])
        #expect(await AssetInventory.release(reservedLocale: locale))
        #expect(await !AssetInventory.release(reservedLocale: locale))
        _SpeechHost._reset()
    }

    @Test func theDetectorHearsSpeechByLoudnessWithoutAHost() async throws {
        _SpeechHost._reset()
        let detector = SpeechDetector(detectionOptions: SpeechDetector.DetectionOptions(sensitivityLevel: .medium), reportResults: true)
        #expect(await AssetInventory.status(forModules: [detector]) == .installed)
        let analyzer = SpeechAnalyzer(modules: [detector])
        let collector = Task {
            var seen: [SpeechDetector.Result] = []
            for try await result in detector.results { seen.append(result) }
            return seen
        }
        let (input, builder) = AsyncStream<AnalyzerInput>.makeStream()
        try await analyzer.start(inputSequence: input)
        builder.yield(tenthOfASecond(0))
        builder.yield(tenthOfASecond(0.3))
        builder.finish()
        try await analyzer.finalizeAndFinishThroughEndOfInput()
        let seen = try await collector.value
        #expect(seen.map(\.speechDetected) == [false, true])
        #expect(seen.allSatisfy(\.isFinal) && seen[1].range.start.seconds == 0.1)
        #expect(await analyzer.volatileRange == nil)
    }

    @Test func finalizingThroughATimeWaitsForTheAudioThroughIt() async throws {
        _SpeechHost._reset()
        let detector = SpeechDetector(detectionOptions: SpeechDetector.DetectionOptions(sensitivityLevel: .medium), reportResults: true)
        let analyzer = SpeechAnalyzer(modules: [detector])
        let (input, builder) = AsyncStream<AnalyzerInput>.makeStream()
        try await analyzer.start(inputSequence: input)
        let done = WaitFlag()
        let finalizing = Task {
            try await analyzer.finalize(through: CMTime(seconds: 0.2))
            await done.set()
        }
        // Nothing has come yet, so the finalization still waits; a tenth of a second is not enough.
        await Task.yield()
        #expect(await !done.value)
        builder.yield(tenthOfASecond(0))
        try await Task.sleep(nanoseconds: 50_000_000)
        #expect(await !done.value)
        // The second tenth brings the audio through the time asked for.
        builder.yield(tenthOfASecond(0.3))
        try await finalizing.value
        #expect(await done.value)
        // A time already taken finalizes at once, and a time past the input's end goes ahead
        // once the input ends.
        try await analyzer.finalize(through: CMTime(seconds: 0.1))
        let late = Task { try await analyzer.finalize(through: CMTime(seconds: 5)) }
        builder.finish()
        try await late.value
        try await analyzer.finalizeAndFinishThroughEndOfInput()
    }

    /// An analyzer goes on with a new input sequence after one ends (#736): a finalization asked
    /// for once the second sequence has started waits for its audio, though the first has ended.
    @Test func finalizingAfterASecondInputStartsWaitsForThatInput() async throws {
        _SpeechHost._reset()
        let detector = SpeechDetector(detectionOptions: SpeechDetector.DetectionOptions(sensitivityLevel: .medium), reportResults: true)
        let analyzer = SpeechAnalyzer(modules: [detector])
        let (first, firstBuilder) = AsyncStream<AnalyzerInput>.makeStream()
        firstBuilder.finish()
        _ = try await analyzer.analyzeSequence(first)
        let (second, builder) = AsyncStream<AnalyzerInput>.makeStream()
        try await analyzer.start(inputSequence: second)
        let done = WaitFlag()
        let finalizing = Task {
            try await analyzer.finalize(through: CMTime(seconds: 0.2))
            await done.set()
        }
        try await Task.sleep(nanoseconds: 50_000_000)
        #expect(await !done.value)
        builder.yield(tenthOfASecond(0))
        try await Task.sleep(nanoseconds: 50_000_000)
        #expect(await !done.value)
        // Ending the second sequence lets the finalization go ahead with what came.
        builder.finish()
        try await finalizing.value
        #expect(await done.value)
        try await analyzer.finalizeAndFinishThroughEndOfInput()
    }

    actor WaitFlag {
        private(set) var value = false
        func set() { value = true }
    }

    @Test func formatsAndPresets() async {
        let transcriber = SpeechTranscriber(locale: Locale(identifier: "en_US"), preset: .progressiveTranscription)
        #expect(transcriber.reportingOptions == [.volatileResults, .fastResults] && transcriber.attributeOptions.isEmpty)
        #expect(await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber])?.sampleRate == 16_000)
        let natural = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2)
        #expect(await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber], considering: natural)?.sampleRate == 44_100)
        #expect(await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: []) == nil)
        #expect(await !transcriber.availableCompatibleAudioFormats.isEmpty)
        #expect(SpeechTranscriber.Preset.timeIndexedTranscriptionWithAlternatives.attributeOptions == [.audioTimeRange])
        #expect(DictationTranscriber.Preset.timeIndexedLongDictation.transcriptionOptions == [.punctuation])
        let model = SFSpeechLanguageModel.Configuration(languageModel: URL(string: "file:///lm.bin")!)
        #expect(DictationTranscriber.ContentHint.customizedLanguage(modelConfiguration: model) == .customizedLanguage(modelConfiguration: SFSpeechLanguageModel.Configuration(languageModel: URL(string: "file:///lm.bin")!)))
    }
}
#endif
