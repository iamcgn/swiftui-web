// The AVFoundation audio and Speech stand-ins (decision 0021: pf-avfoundation-audio, pf-speech)
// against a fake host — what Scrumdinger's AudioService and SpeechService call, in the order
// they call it. Without a host: players play nothing, the engine fails to start, no permission
// and no recognition; the browser host installs both (MediaHost.swift, SpeechHost.swift — the
// recogniser hears the buffers the app appends, decision 0022).
import Testing
import AVFoundation
import Speech
import WebFoundation

#if !os(WASI)
@Suite(.serialized) @MainActor struct AVAudioAndSpeechTests {
    final class FakePlayback: _AVAudioPlayback {
        var played = 0, paused = 0
        var currentTime: Double = 0
        var duration: Double { 1.5 }
        var volume: Double = 1
        var rate: Double = 1
        var loops = 0
        var isPlaying = false
        var onFinished: (@MainActor () -> Void)?
        func play() { played += 1; isPlaying = true }
        func pause() { paused += 1; isPlaying = false }
        func stop() { isPlaying = false; currentTime = 0 }
    }

    final class FakeCapture: _AVAudioCapture {
        let sampleRate: Double = 16_000
        var stopped = false
        func stop() { stopped = true }
    }

    private func withoutHost() {
        _AVAudioHost.makePlayer = nil
        _AVAudioHost.requestRecordPermission = nil
        _AVAudioHost.openMicrophone = nil
        _AVAudioHost.recordPermission = .undetermined
        _SpeechHost._reset()
    }

    @Test func dataIsTypedByItsSignature() throws {
        withoutHost()
        var urls: [String] = []
        _AVAudioHost.makePlayer = { url in urls.append(url.absoluteString); return FakePlayback() }
        let samples: [([UInt8], String?, String)] = [
            (Array("RIFF\u{0}\u{0}\u{0}\u{0}WAVEfmt ".utf8), nil, "audio/wav"),
            (Array("ID3\u{3}\u{0}".utf8), nil, "audio/mpeg"),
            ([0xFF, 0xFB, 0x90, 0x00], nil, "audio/mpeg"),
            ([0xFF, 0xF1, 0x50, 0x80], nil, "audio/aac"),
            (Array("\u{0}\u{0}\u{0}\u{20}ftypM4A ".utf8), nil, "audio/mp4"),
            (Array("fLaC".utf8), nil, "audio/flac"),
            (Array("OggS".utf8), nil, "audio/ogg"),
            (Array("caff".utf8), nil, "audio/x-caf"),
            (Array("FORM\u{0}\u{0}\u{0}\u{0}AIFF".utf8), nil, "audio/aiff"),
            ([1, 2, 3, 4], "com.apple.m4a-audio", "audio/mp4"),
            ([1, 2, 3, 4], nil, "audio/wav"),
        ]
        for (bytes, hint, _) in samples {
            let player = try AVAudioPlayer(data: Data(bytes), fileTypeHint: hint)
            _ = player.prepareToPlay()
        }
        let types: [String] = urls.map { String($0.dropFirst(5).prefix { $0 != ";" }) }
        #expect(types == samples.map(\.2))
        withoutHost()
    }

    @Test func playerPlaysThroughTheHostAndIsInertWithoutOne() throws {
        withoutHost()
        let url = URL(string: "assets/ding.wav")!
        let silent = try AVAudioPlayer(contentsOf: url)
        #expect(!silent.prepareToPlay() && !silent.play() && !silent.isPlaying && silent.duration == 0)
        var made: [FakePlayback] = []
        _AVAudioHost.makePlayer = { _ in let p = FakePlayback(); made.append(p); return p }
        let player = try AVAudioPlayer(contentsOf: url)
        player.numberOfLoops = 2
        player.volume = 0.5
        #expect(player.prepareToPlay() && made.count == 1)
        // As AudioService replays a cached player: the time back to 0, play again.
        player.currentTime = 0
        #expect(player.play() && player.isPlaying && made[0].played == 1 && made[0].loops == 2 && made[0].volume == 0.5)
        #expect(player.duration == 1.5)
        player.pause()
        #expect(!player.isPlaying && made[0].paused == 1)
        withoutHost()
    }

    @Test func sessionRecordsItsConfigurationAndAsksTheHostForTheMicrophone() throws {
        withoutHost()
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playAndRecord, mode: .measurement, options: .duckOthers)
        try session.setActive(true, options: .notifyOthersOnDeactivation)
        #expect(session.category == .playAndRecord && session.mode == .measurement && session.categoryOptions == .duckOthers && session.isActive)
        var refused = false
        AVAudioApplication.requestRecordPermission { refused = !$0 }
        #expect(refused && session.recordPermission == .denied)
        _AVAudioHost.recordPermission = .undetermined
        _AVAudioHost.requestRecordPermission = { answer in answer(true) }
        var granted = false
        AVAudioApplication.requestRecordPermission { granted = $0 }
        #expect(granted && session.recordPermission == .granted && AVAudioApplication.shared.recordPermission == .granted)
        try session.setActive(false, options: .notifyOthersOnDeactivation)
        #expect(!session.isActive)
        withoutHost()
    }

    @Test func engineDeliversTheMicrophoneToTheTapAsPCMBuffers() throws {
        withoutHost()
        let engine = AVAudioEngine()
        engine.prepare()
        #expect(throws: (any Error).self) { try engine.start() }
        var received: [(frames: Int, rate: Double, sample: Float, position: Int64)] = []
        engine.inputNode.installTap(onBus: 0, bufferSize: 1024, format: engine.inputNode.outputFormat(forBus: 0)) { buffer, time in
            received.append((Int(buffer.frameLength), buffer.format.sampleRate, buffer.floatChannelData![0][1], time.sampleTime))
        }
        var deliver: (@MainActor ([Float], Double) -> Void)?
        let capture = FakeCapture()
        _AVAudioHost.openMicrophone = { size, send, _ in
            #expect(size == 1024)
            deliver = send
            return capture
        }
        try engine.start()
        #expect(engine.isRunning)
        deliver?([0, 0.25, 0.5], 16_000)
        deliver?([1, 1, 1, 1], 16_000)
        #expect(received.count == 2 && received[0].frames == 3 && received[0].rate == 16_000 && received[0].sample == 0.25 && received[1].position == 3)
        // SpeechService appends every buffer to its request: counted, not transcribed.
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.append(AVAudioPCMBuffer(samples: [0, 0], sampleRate: 16_000))
        #expect(request.appendedFrames == 2)
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        #expect(!engine.isRunning && capture.stopped)
        withoutHost()
    }

    @Test func speechIsUnavailableWithoutAHostAndTheAppSeesIt() async {
        withoutHost()
        // SpeechService: the recognizer exists, is not available, and authorisation is refused.
        let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en_US"))
        #expect(recognizer != nil && recognizer?.isAvailable == false)
        var status: SFSpeechRecognizerAuthorizationStatus?
        SFSpeechRecognizer.requestAuthorization { status = $0 }
        #expect(status == .restricted && SFSpeechRecognizer.authorizationStatus() == .restricted)
        var failure: Error?
        let task = recognizer!.recognitionTask(with: SFSpeechAudioBufferRecognitionRequest()) { _, error in failure = error }
        #expect(failure != nil && task.state == .completed)
    }

    /// A host's session: what it was given, and the results it can emit.
    final class FakeSession: _SpeechSession {
        var appended: [([Float], Double)] = []
        var audioEnded = false, stopped = false, cancelled = false
        func append(_ samples: [Float], sampleRate: Double) { appended.append((samples, sampleRate)) }
        func endAudio() { audioEnded = true }
        func stop() { stopped = true }
        func cancel() { cancelled = true }
    }

    private func hostedSession(available: _SpeechAvailability = .available, installs: Bool? = nil) -> (FakeSession, () -> (@MainActor (String, Bool) -> Void)?, () -> (@MainActor (String) -> Void)?) {
        let session = FakeSession()
        nonisolated(unsafe) var emit: (@MainActor (String, Bool) -> Void)?
        nonisolated(unsafe) var failed: (@MainActor (String) -> Void)?
        // Authorisation asks for the current locale's pack (whatever the machine's is: en-001 on
        // CI's Linux), a recognizer's availability for its own locale.
        _SpeechHost.availability = { _, install, completion in
            if let installs { #expect(install == installs) }
            completion(available)
        }
        _SpeechHost.start = { locale, partial, result, fail in
            #expect(locale == "en-US" && partial)
            emit = result
            failed = fail
            return session
        }
        return (session, { emit }, { failed })
    }

    @Test func authorizationInstallsThePackAndAvailabilityIsTheHostsAnswer() {
        withoutHost()
        _ = hostedSession(available: .available, installs: true)
        let recognizer = SFSpeechRecognizer()!   // the current locale, as Scrumdinger's service makes it
        var status: SFSpeechRecognizerAuthorizationStatus?
        SFSpeechRecognizer.requestAuthorization { status = $0 }
        #expect(status == .authorized && recognizer.isAvailable && recognizer.supportsOnDeviceRecognition)
        // Another locale's recognizer asks the host for its own pack (without installing) and is
        // unavailable until the answer lands — here at once.
        _SpeechHost.availability = { locale, install, completion in
            #expect(locale == "ja-JP" && !install)
            completion(.available)
        }
        let other = SFSpeechRecognizer(locale: Locale(identifier: "ja_JP"))!
        #expect(!other.isAvailable && other.isAvailable)
        // A locale the device has no pack for: restricted, and not available.
        _SpeechHost._reset()
        _ = hostedSession(available: .unavailable)
        SFSpeechRecognizer.requestAuthorization { status = $0 }
        #expect(status == .restricted && !recognizer.isAvailable)
        withoutHost()
    }

    @Test func theAppendedBuffersReachTheSessionAndResultsAreCumulativeThenFinal() {
        withoutHost()
        let (session, emit, _) = hostedSession()
        let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en_US"))!
        var seen: [(String, Bool)] = []
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        // Buffers appended before the task takes the request wait for it (Apple allows the order).
        request.append(AVAudioPCMBuffer(samples: [0.1, 0.2], sampleRate: 48_000))
        #expect(session.appended.isEmpty && request.appendedFrames == 2)
        let task = recognizer.recognitionTask(with: request) { result, _ in
            if let result { seen.append((result.bestTranscription.formattedString, result.isFinal)) }
        }
        #expect(session.appended.count == 1 && session.appended[0].0 == [0.1, 0.2] && session.appended[0].1 == 48_000)
        request.append(AVAudioPCMBuffer(samples: [0.3], sampleRate: 48_000))
        #expect(session.appended.count == 2 && request.appendedFrames == 3)
        emit()?("hello", false)
        emit()?("hello world", false)
        #expect(seen.map(\.0) == ["hello", "hello world"] && seen.allSatisfy { !$0.1 } && task.state == .running)
        // The app ends its audio: the session drains, and the host's final result completes the task.
        request.endAudio()
        #expect(session.audioEnded && request.audioEnded)
        request.append(AVAudioPCMBuffer(samples: [0.4], sampleRate: 48_000))   // after the end: not forwarded
        #expect(session.appended.count == 2)
        emit()?("hello world", true)
        #expect(seen.last?.0 == "hello world" && seen.last?.1 == true && task.state == .completed)
        #expect(SFTranscription("hello world").segments.map(\.substring) == ["hello", "world"])
        emit()?("late", true)   // nothing after the final
        #expect(seen.count == 3)
        withoutHost()
    }

    @Test func aTaskCancelsFinishesAndFailsThroughTheSession() {
        withoutHost()
        let (session, _, failed) = hostedSession()
        let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en_US"))!
        let cancelled = recognizer.recognitionTask(with: SFSpeechAudioBufferRecognitionRequest()) { _, _ in }
        cancelled.cancel()
        #expect(cancelled.isCancelled && session.cancelled && cancelled.state == .completed)
        let finished = recognizer.recognitionTask(with: SFSpeechAudioBufferRecognitionRequest()) { _, _ in }
        finished.finish()
        #expect(finished.isFinishing && session.stopped && finished.state == .finishing)
        var failure: Error?
        let failing = recognizer.recognitionTask(with: SFSpeechAudioBufferRecognitionRequest()) { _, error in failure = error }
        failed()?("Speech: network")
        #expect(failure?.localizedDescription == "Speech: network" && failing.state == .completed)
        // A file request for a file that isn't there fails.
        var fileFailure: Error?
        recognizer.recognitionTask(with: SFSpeechURLRecognitionRequest(url: URL(string: "file:///a.wav")!)) { _, error in fileFailure = error }
        #expect(fileFailure != nil)
        withoutHost()
    }

    /// A file request hands the recogniser the file's audio, then its end.
    @Test func aFileRequestReadsTheFileIntoTheSession() throws {
        withoutHost()
        let (session, emit, _) = hostedSession()
        let url = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("memo-\(UUID().uuidString).wav")
        defer { try? FileManager.default.removeItem(at: url) }
        let writer = try AVAudioFile(forWriting: url, settings: [AVSampleRateKey: 8_000.0, AVNumberOfChannelsKey: 1, AVLinearPCMIsFloatKey: true])
        try writer.write(from: AVAudioPCMBuffer(samples: [0.25, -0.25, 0.5], sampleRate: 8_000))
        writer.close()
        let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en_US"))!
        var final: String?
        recognizer.recognitionTask(with: SFSpeechURLRecognitionRequest(url: url)) { result, _ in
            if let result, result.isFinal { final = result.bestTranscription.formattedString }
        }
        #expect(session.appended.count == 1 && session.appended[0].0 == [0.25, -0.25, 0.5] && session.appended[0].1 == 8_000 && session.audioEnded)
        emit()?("call me back", true)
        #expect(final == "call me back")
        withoutHost()
    }

    @Test func recorderMetersTheMicrophoneAndWritesItsFile() throws {
        withoutHost()
        let url = URL(fileURLWithPath: "/tmp/level.caf")
        let settings: [String: Any] = [AVFormatIDKey: NSNumber(value: kAudioFormatAppleLossless), AVSampleRateKey: 44100.0,
                                       AVNumberOfChannelsKey: 1, AVEncoderAudioQualityKey: AVAudioQuality.min.rawValue]
        let silent = try AVAudioRecorder(url: url, settings: settings)
        #expect(silent.format.sampleRate == 44100 && !silent.record() && silent.averagePower(forChannel: 0) == -160)
        var deliver: (@MainActor ([Float], Double) -> Void)?
        let capture = FakeCapture()
        _AVAudioHost.openMicrophone = { _, send, _ in deliver = send; return capture }
        let recorder = try AVAudioRecorder(url: url, settings: settings)
        recorder.isMeteringEnabled = true
        #expect(recorder.record() && recorder.isRecording)
        deliver?([0.5, -0.5, 0.5, -0.5], 16_000)
        recorder.updateMeters()
        // An RMS of 0.5 is -6.02 dBFS; the peak is the same here.
        #expect(abs(recorder.averagePower(forChannel: 0) + 6.0206) < 0.01 && abs(recorder.peakPower(forChannel: 0) + 6.0206) < 0.01)
        #expect(recorder.currentTime == 4.0 / 16_000)
        recorder.stop()
        #expect(capture.stopped && !recorder.isRecording)
        // The file is linear PCM at the settings' rate: 4 samples at 16 kHz are about 11 at 44.1.
        let file = try AVAudioFile(forReading: url)
        #expect(file.fileFormat.sampleRate == 44100 && file.fileFormat.channelCount == 1 && file.fileFormat.commonFormat == .pcmFormatInt16)
        #expect(file.length >= 9 && file.length <= 11, "\(file.length)")
        #expect(recorder.deleteRecording() && !FileManager.default.fileExists(atPath: url.path) && !recorder.deleteRecording())
        withoutHost()
    }

    /// A recording of a set duration stops itself once that much is recorded.
    @Test func recordingForADurationStopsItself() throws {
        withoutHost()
        let url = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("memo-\(UUID().uuidString).wav")
        var deliver: (@MainActor ([Float], Double) -> Void)?
        let capture = FakeCapture()
        _AVAudioHost.openMicrophone = { _, send, _ in deliver = send; return capture }
        let recorder = try AVAudioRecorder(url: url, settings: [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 16_000.0, AVNumberOfChannelsKey: 1])
        #expect(recorder.record(forDuration: 0.001))
        deliver?([Float](repeating: 0.25, count: 10), 16_000)
        #expect(recorder.isRecording)
        deliver?([Float](repeating: 0.25, count: 10), 16_000)
        #expect(!recorder.isRecording && capture.stopped)
        let file = try AVAudioFile(forReading: url)
        #expect(file.length == 16)
        _ = recorder.deleteRecording()
        withoutHost()
    }

    /// Audio files of linear PCM: a WAV and a CAF written and read back, frames in pieces, a
    /// stereo file filled from a mono buffer, a hand-made 16-bit WAV, and errors for the rest.
    @Test func audioFilesWriteAndReadLinearPCM() throws {
        let folder = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("audio-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let tone: [Float] = (0..<100).map { Float(sin(Double($0) / 5)) * 0.5 }
        let buffer = AVAudioPCMBuffer(pcmFormat: AVAudioFormat(standardFormatWithSampleRate: 8000, channels: 1), frameCapacity: 100)!
        tone.withUnsafeBufferPointer { buffer.floatChannelData![0].update(from: $0.baseAddress!, count: 100) }
        buffer.frameLength = 100
        for (name, settings) in [("tone.wav", [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 8000.0, AVNumberOfChannelsKey: 1] as [String: Any]),
                                 ("tone.caf", [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 8000.0, AVNumberOfChannelsKey: 1,
                                               AVLinearPCMIsFloatKey: true, AVLinearPCMBitDepthKey: 32])] {
            let url = folder.appendingPathComponent(name)
            let writer = try AVAudioFile(forWriting: url, settings: settings)
            try writer.write(from: buffer)
            #expect(writer.length == 100 && writer.framePosition == 100)
            writer.close()
            let reader = try AVAudioFile(forReading: url)
            #expect(reader.length == 100 && reader.processingFormat.sampleRate == 8000 && reader.processingFormat.channelCount == 1)
            let half = AVAudioPCMBuffer(pcmFormat: reader.processingFormat, frameCapacity: 60)!
            try reader.read(into: half)
            #expect(half.frameLength == 60 && reader.framePosition == 60)
            try reader.read(into: half)
            #expect(half.frameLength == 40 && reader.framePosition == 100)
            // 16-bit samples come back within a step of 1/32767; float ones exactly.
            let tolerance: Float = name.hasSuffix(".wav") ? 1.0 / 32_000 : 0
            #expect(zip(half._samples(), tone[60...]).allSatisfy { abs($0 - $1) <= tolerance })
            try reader.read(into: half)
            #expect(half.frameLength == 0)
        }
        // A stereo file takes a mono buffer in both channels.
        let stereoURL = folder.appendingPathComponent("stereo.wav")
        let stereo = try AVAudioFile(forWriting: stereoURL, settings: [AVSampleRateKey: 8000, AVNumberOfChannelsKey: 2])
        try stereo.write(from: buffer)
        stereo.close()
        let both = try AVAudioFile(forReading: stereoURL)
        let pair = AVAudioPCMBuffer(pcmFormat: both.processingFormat, frameCapacity: 100)!
        try both.read(into: pair)
        #expect(both.fileFormat.channelCount == 2 && pair._samples(channel: 0) == pair._samples(channel: 1) && pair.frameLength == 100)
        // A WAV made by hand: 16-bit stereo, two frames.
        var bytes = Array("RIFF".utf8) + [44, 0, 0, 0] + Array("WAVEfmt ".utf8) + [16, 0, 0, 0, 1, 0, 2, 0]
        bytes += [0x44, 0xAC, 0, 0, 0x10, 0xB1, 0x02, 0, 4, 0, 16, 0] + Array("data".utf8) + [8, 0, 0, 0]
        bytes += [0x00, 0x40, 0x00, 0xC0, 0xFF, 0x7F, 0x00, 0x80]
        let handMade = folder.appendingPathComponent("hand.wav")
        try Data(bytes).write(to: handMade)
        let hand = try AVAudioFile(forReading: handMade)
        let frames = AVAudioPCMBuffer(pcmFormat: hand.processingFormat, frameCapacity: 8)!
        try hand.read(into: frames)
        #expect(hand.fileFormat.sampleRate == 44100 && hand.length == 2)
        #expect(frames._samples(channel: 0) == [0.5, Float(32767) / 32768] && frames._samples(channel: 1) == [-0.5, -1])
        // Not audio, or no file: errors, as Apple's.
        let text = folder.appendingPathComponent("notes.wav")
        try Data("hello".utf8).write(to: text)
        #expect(throws: NSError.self) { _ = try AVAudioFile(forReading: text) }
        #expect(throws: NSError.self) { _ = try AVAudioFile(forReading: folder.appendingPathComponent("missing.wav")) }
        #expect(AVAudioFormat(settings: [AVSampleRateKey: 22050.0, AVNumberOfChannelsKey: 2])?.channelCount == 2)
    }
}
#endif
