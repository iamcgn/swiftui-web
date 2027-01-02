// Speech's stubs only in a page (Sources/Speech): a recognition task with no on-device
// recogniser, a compressed file for a URL request, word timings, alternatives and confidences,
// and custom language models each warn once and answer as before. In AVAudioAndSpeechTests'
// suite, which is serialized, as these set the one speech host.
import Testing
import AVFoundation
import Speech
import WebFoundation

#if !os(WASI)
extension AVAudioAndSpeechTests {
    @Test func aRecognitionTaskWithNoRecogniserWarnsThatItIsAStub() {
        _SpeechHost._reset()
        let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en_US"))!
        var failure: Error?
        let task = recognizer.recognitionTask(with: SFSpeechAudioBufferRecognitionRequest()) { _, error in failure = error }
        #expect(failure != nil && task.state == .completed)
        #expect(_WebStub.hasWarned("SFSpeechRecognizer.recognitionTask(with:resultHandler:)"))
    }

    @Test func aCompressedFileForAURLRequestWarnsThatItIsAStub() throws {
        _SpeechHost._reset()
        let url = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("page-stub-\(UUID().uuidString).m4a")
        // The start of an MPEG-4 audio file: no WAV or CAF header.
        try Data([0, 0, 0, 0x20, 0x66, 0x74, 0x79, 0x70, 0x4D, 0x34, 0x41, 0x20, 0, 0, 0, 0]).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en_US"))!
        var failure: Error?
        let task = recognizer.recognitionTask(with: SFSpeechURLRecognitionRequest(url: url)) { _, error in failure = error }
        #expect(failure != nil && task.state == .completed)
        #expect(_WebStub.hasWarned("SFSpeechURLRecognitionRequest.init(url:)"))
    }

    @Test func transcriberTimingsAlternativesAndConfidencesWarnThatTheyAreStubs() {
        let transcriber = SpeechTranscriber(locale: Locale(identifier: "en_US"), transcriptionOptions: [],
                                            reportingOptions: [.alternativeTranscriptions],
                                            attributeOptions: [.audioTimeRange, .transcriptionConfidence])
        #expect(transcriber.reportingOptions == [.alternativeTranscriptions])
        #expect(transcriber.attributeOptions == [.audioTimeRange, .transcriptionConfidence])
        #expect(_WebStub.hasWarned("SpeechTranscriber.ResultAttributeOption.audioTimeRange"))
        #expect(_WebStub.hasWarned("SpeechTranscriber.ResultAttributeOption.transcriptionConfidence"))
        #expect(_WebStub.hasWarned("SpeechTranscriber.ReportingOption.alternativeTranscriptions"))

        let configuration = SFSpeechLanguageModel.Configuration(languageModel: URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("page-stub.lm"))
        let dictation = DictationTranscriber(locale: Locale(identifier: "en_US"),
                                             contentHints: [.customizedLanguage(modelConfiguration: configuration)],
                                             transcriptionOptions: [.punctuation], reportingOptions: [.alternativeTranscriptions],
                                             attributeOptions: [.audioTimeRange, .transcriptionConfidence])
        #expect(dictation.contentHints == [.customizedLanguage(modelConfiguration: configuration)])
        #expect(_WebStub.hasWarned("DictationTranscriber.ResultAttributeOption.audioTimeRange"))
        #expect(_WebStub.hasWarned("DictationTranscriber.ResultAttributeOption.transcriptionConfidence"))
        #expect(_WebStub.hasWarned("DictationTranscriber.ReportingOption.alternativeTranscriptions"))
        #expect(_WebStub.hasWarned("DictationTranscriber.ContentHint.customizedLanguage(modelConfiguration:)"))
    }

    @Test func preparingACustomLanguageModelWarnsThatItIsAStub() async throws {
        let asset = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("page-stub.bin")
        let configuration = SFSpeechLanguageModel.Configuration(languageModel: URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("page-stub.lm"))
        try await SFSpeechLanguageModel.prepareCustomLanguageModel(for: asset, configuration: configuration)
        var answered = false
        var failure: Error?
        SFSpeechLanguageModel.prepareCustomLanguageModel(for: asset, configuration: configuration) { error in
            answered = true
            failure = error
        }
        let succeeded = answered && failure == nil
        #expect(succeeded)
        #expect(_WebStub.hasWarned("SFSpeechLanguageModel.prepareCustomLanguageModel(for:configuration:)"))
    }
}
#endif
