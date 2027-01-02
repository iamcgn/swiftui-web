// Apple's Speech framework for the web (decisions 0021 and 0022, pf-speech): `SFSpeechRecognizer`
// over the browser's on-device `SpeechRecognition`, fed the buffers the app appends to its
// `SFSpeechAudioBufferRecognitionRequest` — the host (`_SpeechHost`) plays them through an
// AudioWorklet into a MediaStreamTrack the recogniser listens to, so what is transcribed is
// exactly what the app's audio tap delivered, and nothing leaves the device. Partial results
// are cumulative, as Apple's are; the one final result comes when the audio ends.
// Written against Scrumdinger's SpeechService.
// In a browser without an on-device recogniser for appended audio (no host, or the host answers
// unavailable), a recognition task is a stub only: it fails, as a desktop app could one day
// recognise instead; so is reading a compressed audio file for a URL request, as only WAV and CAF
// of linear PCM are read. Each warns once (`_WebStub.pageOnly`); the paths that work stay silent.
@_exported import WebFoundation   // as Apple's Speech re-exports Foundation
@_exported import SpeechRecognitionHost
// As Apple's Speech re-exports AVFoundation (CoreMedia's times included): SpeechAnalyzer's
// results are placed in the audio by `CMTime`.
@_exported import AVFoundation

// MARK: - The host

// The hook itself (`_SpeechHost`'s closures, `_SpeechAvailability`, `_SpeechSession`) is in
// SpeechRecognitionHost, a module of its own, so the browser host installs it without linking
// this module into an app that recognises no speech (decision 0006).

extension _SpeechHost {
    /// The authorisation the host remembers.
    nonisolated(unsafe) public static var authorization: SFSpeechRecognizerAuthorizationStatus = .notDetermined
    /// What the host last answered per locale: `isAvailable` is synchronous, so it reads this.
    nonisolated(unsafe) public static var known: [String: _SpeechAvailability] = [:]

    /// Resets to no host.
    public static func _reset() {
        availability = nil
        start = nil
        authorization = .notDetermined
        known = [:]
    }

    static func ask(_ locale: String, install: Bool, _ completion: @escaping @MainActor (_SpeechAvailability) -> Void) {
        guard let availability else { MainActor.assumeIsolated { completion(.unavailable) }; return }
        availability(locale, install) { answer in
            known[locale] = answer
            completion(answer)
        }
    }
}

// MARK: - Authorization and hints

public enum SFSpeechRecognizerAuthorizationStatus: Int, Sendable {
    case notDetermined = 0
    case denied = 1
    case restricted = 2
    case authorized = 3
}

public enum SFSpeechRecognitionTaskHint: Int, Sendable {
    case unspecified = 0
    case dictation = 1
    case search = 2
    case confirmation = 3
}

public enum SFSpeechRecognitionTaskState: Int, Sendable {
    case starting = 0
    case running = 1
    case finishing = 2
    case canceling = 3
    case completed = 4
}

/// The domain of Speech's errors.
public let SFSpeechErrorDomain = "SFSpeechErrorDomain"

/// An error from speech recognition or analysis: its code, and what went wrong in words.
public struct SFSpeechError: Error, CustomStringConvertible, LocalizedError, Hashable, Sendable {
    /// Speech's error codes. Codes 1 to 13 are the ones Apple's header gives; the newer ones,
    /// for SpeechAnalyzer and its assets, count on in the header's order.
    public enum Code: Int, Hashable, Sendable {
        case internalServiceError = 1
        case audioReadFailed = 2
        case undefinedTemplateClassName = 7
        case malformedSupplementalModel = 8
        case timeout = 12
        case missingParameter = 13
        case audioDisordered = 14
        case unexpectedAudioFormat = 15
        case noModel = 16
        case incompatibleAudioFormats = 17
        case moduleOutputFailed = 18
        case assetLocaleNotAllocated = 19
        case tooManyAssetLocalesAllocated = 20
        case cannotAllocateUnsupportedLocale = 21
        case insufficientResources = 22

        /// `catch SFSpeechError.timeout`: whether `error` is a Speech error with this code.
        public static func ~= (code: Code, error: any Error) -> Bool {
            (error as? SFSpeechError)?.code == code
        }
    }

    public let code: Code
    public let description: String
    public var errorDescription: String? { description }
    public static var errorDomain: String { SFSpeechErrorDomain }
    public var errorCode: Int { code.rawValue }

    /// An error with `code`, described by `userInfo`'s localized description when it has one.
    public init(_ code: Code, userInfo: [String: Any] = [:]) {
        self.code = code
        description = userInfo["NSLocalizedDescription"] as? String ?? "Speech error \(code.rawValue)"
    }

    /// An error of the recognition service's, in words.
    public init(_ description: String) { self.init(.internalServiceError, description) }

    init(_ code: Code, _ description: String) {
        self.code = code
        self.description = description
    }

    public static var internalServiceError: Code { .internalServiceError }
    public static var audioReadFailed: Code { .audioReadFailed }
    public static var undefinedTemplateClassName: Code { .undefinedTemplateClassName }
    public static var malformedSupplementalModel: Code { .malformedSupplementalModel }
    public static var timeout: Code { .timeout }
    public static var missingParameter: Code { .missingParameter }
    public static var audioDisordered: Code { .audioDisordered }
    public static var unexpectedAudioFormat: Code { .unexpectedAudioFormat }
    public static var noModel: Code { .noModel }
    public static var incompatibleAudioFormats: Code { .incompatibleAudioFormats }
    public static var moduleOutputFailed: Code { .moduleOutputFailed }
    public static var assetLocaleNotAllocated: Code { .assetLocaleNotAllocated }
    public static var tooManyAssetLocalesAllocated: Code { .tooManyAssetLocalesAllocated }
    public static var cannotAllocateUnsupportedLocale: Code { .cannotAllocateUnsupportedLocale }
    public static var insufficientResources: Code { .insufficientResources }
}

// MARK: - Recognizer

/// An object you use to check for the availability of the speech recognition service, and to
/// initiate the speech recognition process.
public class SFSpeechRecognizer {
    public let locale: Locale
    public weak var delegate: (any SFSpeechRecognizerDelegate)?
    public var defaultTaskHint: SFSpeechRecognitionTaskHint = .unspecified
    /// Recognition here is on the device or not at all.
    public var supportsOnDeviceRecognition: Bool { _SpeechHost.availability != nil }
    public var queue: DispatchQueue = .main

    /// The recognizer for the current locale.
    public convenience init?() { self.init(locale: Locale.current) }

    /// A recognizer for the locale (Apple's is nil only for an unsupported locale; whether the
    /// device recognises it is `isAvailable`, asked of the host when it is in place — an app's
    /// scene can make its recognizer before the host installs).
    public init?(locale: Locale) {
        self.locale = locale
    }

    /// The locale as the browser names it (a BCP 47 tag).
    var tag: String { Self.tag(for: locale) }

    static func tag(for locale: Locale) -> String {
        let identifier = locale.identifier.replacingOccurrences(of: "_", with: "-")
        // "en" alone is no on-device pack; the browser's packs are regioned.
        if identifier == "en" { return "en-US" }
        return identifier
    }

    /// Whether the recognizer is available to process speech right now: the host's last
    /// answer for the locale. Unknown yet, the host is asked (without installing anything) and
    /// the answer is false until it arrives — `requestAuthorization` waits for one.
    public var isAvailable: Bool {
        if let known = _SpeechHost.known[tag] { return known == .available }
        guard _SpeechHost.availability != nil else { return false }
        nonisolated(unsafe) weak let recognizer = self
        _SpeechHost.ask(tag, install: false) { answer in
            guard let recognizer else { return }
            recognizer.delegate?.speechRecognizer(recognizer, availabilityDidChange: answer == .available)
        }
        return false
    }

    /// The locales the host can recognise: the device's packs are asked for one at a time, so
    /// the current locale stands for them.
    public static func supportedLocales() -> Set<Locale> { [Locale.current] }

    public static func authorizationStatus() -> SFSpeechRecognizerAuthorizationStatus { _SpeechHost.authorization }

    /// Asks the user to allow speech recognition. The browser's one prompt is the language
    /// pack's download (when the locale's pack is not on the device yet), so this is where it
    /// is installed; the answer is `.authorized` once the current locale can be recognised on
    /// the device and `.restricted` where it cannot.
    public static func requestAuthorization(_ handler: @escaping (SFSpeechRecognizerAuthorizationStatus) -> Void) {
        nonisolated(unsafe) let handler = handler
        guard _SpeechHost.availability != nil else {
            _SpeechHost.authorization = .restricted
            handler(.restricted)
            return
        }
        _SpeechHost.ask(tag(for: Locale.current), install: true) { answer in
            let status: SFSpeechRecognizerAuthorizationStatus = answer == .available ? .authorized : .restricted
            _SpeechHost.authorization = status
            handler(status)
        }
    }

    /// Executes the speech recognition request and delivers the results to the handler.
    @discardableResult
    public func recognitionTask(with request: SFSpeechRecognitionRequest, resultHandler: @escaping (SFSpeechRecognitionResult?, Error?) -> Void) -> SFSpeechRecognitionTask {
        let task = SFSpeechRecognitionTask(request: request)
        nonisolated(unsafe) let resultHandler = resultHandler
        task.start(locale: tag, partial: request.shouldReportPartialResults,
                   onResult: { resultHandler($0, nil) }, onError: { resultHandler(nil, $0) })
        return task
    }

    @discardableResult
    public func recognitionTask(with request: SFSpeechRecognitionRequest, delegate: any SFSpeechRecognitionTaskDelegate) -> SFSpeechRecognitionTask {
        let task = SFSpeechRecognitionTask(request: request)
        task.delegate = delegate
        nonisolated(unsafe) let delegate = delegate
        nonisolated(unsafe) let held = task
        task.start(locale: tag, partial: request.shouldReportPartialResults, onResult: { result in
            if result.isFinal {
                delegate.speechRecognitionTask(held, didFinishRecognition: result)
                delegate.speechRecognitionTask(held, didFinishSuccessfully: true)
            } else {
                delegate.speechRecognitionTask(held, didHypothesizeTranscription: result.bestTranscription)
            }
        }, onError: { _ in delegate.speechRecognitionTask(held, didFinishSuccessfully: false) })
        return task
    }
}

public protocol SFSpeechRecognizerDelegate: AnyObject {
    func speechRecognizer(_ speechRecognizer: SFSpeechRecognizer, availabilityDidChange available: Bool)
}

public protocol SFSpeechRecognitionTaskDelegate: AnyObject {
    func speechRecognitionDidDetectSpeech(_ task: SFSpeechRecognitionTask)
    func speechRecognitionTask(_ task: SFSpeechRecognitionTask, didHypothesizeTranscription transcription: SFTranscription)
    func speechRecognitionTask(_ task: SFSpeechRecognitionTask, didFinishRecognition recognitionResult: SFSpeechRecognitionResult)
    func speechRecognitionTaskFinishedReadingAudio(_ task: SFSpeechRecognitionTask)
    func speechRecognitionTaskWasCancelled(_ task: SFSpeechRecognitionTask)
    func speechRecognitionTask(_ task: SFSpeechRecognitionTask, didFinishSuccessfully successfully: Bool)
    func speechRecognitionTask(_ task: SFSpeechRecognitionTask, didProcessAudioDuration duration: TimeInterval)
}

extension SFSpeechRecognitionTaskDelegate {
    public func speechRecognitionDidDetectSpeech(_ task: SFSpeechRecognitionTask) {}
    public func speechRecognitionTask(_ task: SFSpeechRecognitionTask, didHypothesizeTranscription transcription: SFTranscription) {}
    public func speechRecognitionTask(_ task: SFSpeechRecognitionTask, didFinishRecognition recognitionResult: SFSpeechRecognitionResult) {}
    public func speechRecognitionTaskFinishedReadingAudio(_ task: SFSpeechRecognitionTask) {}
    public func speechRecognitionTaskWasCancelled(_ task: SFSpeechRecognitionTask) {}
    public func speechRecognitionTask(_ task: SFSpeechRecognitionTask, didFinishSuccessfully successfully: Bool) {}
    public func speechRecognitionTask(_ task: SFSpeechRecognitionTask, didProcessAudioDuration duration: TimeInterval) {}
}

// MARK: - Requests

/// An abstract class that represents a request to recognize speech from an audio source.
public class SFSpeechRecognitionRequest {
    public var taskHint: SFSpeechRecognitionTaskHint = .unspecified
    public var shouldReportPartialResults = true
    public var contextualStrings: [String] = []
    public var interactionIdentifier: String?
    public var requiresOnDeviceRecognition = false
    public var addsPunctuation = false
    /// A custom language model the app prepared. The browser's recogniser takes none, so
    /// recognition goes on with its own model.
    public var customizedLanguageModel: SFSpeechLanguageModel.Configuration?
    package init() {}
}

/// A request to recognize speech from captured audio content, such as audio from the device's
/// microphone. The appended buffers are what the recogniser hears: they go to the task's
/// session as they come, and the ones appended before a task takes the request wait for it.
public final class SFSpeechAudioBufferRecognitionRequest: SFSpeechRecognitionRequest {
    public private(set) var appendedFrames: Int = 0
    public private(set) var audioEnded = false
    public var nativeAudioFormat: AVAudioFormat { AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1) }
    public override init() { super.init() }

    /// Appends audio from a PCM buffer: its first channel, at the buffer's sample rate.
    public func append(_ audioPCMBuffer: AVAudioPCMBuffer) {
        appendedFrames += Int(audioPCMBuffer.frameLength)
        guard !audioEnded else { return }
        let samples = audioPCMBuffer._samples(channel: 0)
        let rate = audioPCMBuffer.format.sampleRate
        if let session { session.append(samples, sampleRate: rate) } else { pending.append((samples, rate)) }
    }

    /// Marks the end of audio input: the recogniser finishes with what was appended.
    public func endAudio() {
        guard !audioEnded else { return }
        audioEnded = true
        if let session { session.endAudio() } else { pending.removeAll() }
    }

    /// The session taking the audio, set when a task starts: what was appended before goes first.
    var session: (any _SpeechSession)? {
        didSet {
            guard let session else { return }
            for (samples, rate) in pending { session.append(samples, sampleRate: rate) }
            pending.removeAll()
            if audioEnded { session.endAudio() }
        }
    }
    private var pending: [([Float], Double)] = []
}

/// A request to recognize speech in a recorded audio file: a WAV or CAF file of linear PCM,
/// read whole and handed to the recogniser as one buffer.
public final class SFSpeechURLRecognitionRequest: SFSpeechRecognitionRequest {
    public let url: URL
    public init(url: URL) {
        self.url = url
        super.init()
    }
}

// MARK: - Results

/// A textual representation of the specified speech in its entirety, as recognized by the
/// speech recognizer.
public final class SFTranscription {
    public let formattedString: String
    public let segments: [SFTranscriptionSegment]
    package init(_ string: String) {
        formattedString = string
        var offset = 0
        segments = string.split(separator: " ", omittingEmptySubsequences: true).map { word in
            let segment = SFTranscriptionSegment(substring: String(word), substringRange: NSRange(location: offset, length: word.count))
            offset += word.count + 1
            return segment
        }
    }
    public var speakingRate: Double { 0 }
    public var averagePauseDuration: TimeInterval { 0 }
}

/// A discrete part of an entire transcription.
public final class SFTranscriptionSegment {
    public let substring: String
    public let substringRange: NSRange
    public let timestamp: TimeInterval = 0
    public let duration: TimeInterval = 0
    public let confidence: Float = 1
    public let alternativeSubstrings: [String] = []
    init(substring: String, substringRange: NSRange) {
        self.substring = substring
        self.substringRange = substringRange
    }
}

/// An object that contains the partial or final results of a speech recognition request.
public final class SFSpeechRecognitionResult {
    public let bestTranscription: SFTranscription
    public let transcriptions: [SFTranscription]
    public let isFinal: Bool
    /// Measures of the speech (its rate, pauses, voice): the browser's recogniser reports none.
    public var speechRecognitionMetadata: SFSpeechRecognitionMetadata? { nil }
    package init(_ string: String, isFinal: Bool) {
        bestTranscription = SFTranscription(string)
        transcriptions = [bestTranscription]
        self.isFinal = isFinal
    }
}

// MARK: - Task

/// A task object for monitoring the speech recognition progress.
public final class SFSpeechRecognitionTask {
    public private(set) var state: SFSpeechRecognitionTaskState = .starting
    public private(set) var isCancelled = false
    public private(set) var isFinishing = false
    public private(set) var error: Error?
    public weak var delegate: (any SFSpeechRecognitionTaskDelegate)?
    private let request: SFSpeechRecognitionRequest
    private var session: (any _SpeechSession)?

    package init(request: SFSpeechRecognitionRequest) { self.request = request }

    func start(locale: String, partial: Bool, onResult: @escaping (SFSpeechRecognitionResult) -> Void, onError: @escaping (Error) -> Void) {
        nonisolated(unsafe) let onResult = onResult
        nonisolated(unsafe) let onError = onError
        nonisolated(unsafe) let task = self
        // A file request: the file's first channel, read whole, is the audio (WAV and CAF of
        // linear PCM; a file AVAudioFile cannot read fails the task).
        var file: (samples: [Float], rate: Double)?
        if let url = (request as? SFSpeechURLRecognitionRequest)?.url {
            guard let audio = try? AVAudioFile(forReading: url),
                  let buffer = AVAudioPCMBuffer(pcmFormat: audio.processingFormat, frameCapacity: AVAudioFrameCount(max(audio.length, 1))),
                  (try? audio.read(into: buffer)) != nil else {
                if (try? Data(contentsOf: url)) != nil {
                    // Stub only (SwiftUI Web): a page decodes no compressed audio (AAC, MP3, ALAC) for recognition.
                    _WebStub.pageOnly("SFSpeechURLRecognitionRequest.init(url:)", "a file that isn't WAV or CAF of linear PCM can't be read, so the task fails with an error")
                }
                fail(SFSpeechError("Speech: the audio file could not be read"), onError)
                return
            }
            file = (buffer._samples(channel: 0), audio.processingFormat.sampleRate)
        }
        if _SpeechHost.start == nil || _SpeechHost.known[locale] == .unavailable { Self.warnNoRecogniser() }
        guard let start = _SpeechHost.start else {
            fail(SFSpeechError("Speech: no speech host"), onError)
            return
        }
        session = start(locale, partial, { transcript, isFinal in
            guard !task.isCancelled, task.state != .completed else { return }
            if isFinal {
                task.state = .completed
                task.delegate?.speechRecognitionTaskFinishedReadingAudio(task)
            } else {
                task.state = .running
                if !partial { return }
            }
            onResult(SFSpeechRecognitionResult(transcript, isFinal: isFinal))
        }, { message in
            task.fail(SFSpeechError(message), onError)
        })
        guard let session else {
            Self.warnNoRecogniser()
            fail(SFSpeechError("Speech: recognition could not start"), onError)
            return
        }
        if state == .starting { state = .running }
        (request as? SFSpeechAudioBufferRecognitionRequest)?.session = session
        if let file {
            session.append(file.samples, sampleRate: file.rate)
            session.endAudio()
        }
    }

    private static func warnNoRecogniser() {
        // Stub only (SwiftUI Web): this browser has no on-device recogniser for the app's audio (Chrome 139+ has one).
        _WebStub.pageOnly("SFSpeechRecognizer.recognitionTask(with:resultHandler:)", "the task fails with an error and nothing is transcribed")
    }

    private func fail(_ error: Error, _ onError: (Error) -> Void) {
        guard !isCancelled, state != .completed else { return }
        self.error = error
        state = .completed
        onError(error)
    }

    /// Cancels the current speech recognition task: no more results.
    public func cancel() {
        guard !isCancelled else { return }
        isCancelled = true
        state = .canceling
        session?.cancel()
        session = nil
        delegate?.speechRecognitionTaskWasCancelled(self)
        state = .completed
    }

    /// Stops accepting new audio and finishes processing on the audio input that has already
    /// been accepted.
    public func finish() {
        guard !isCancelled, !isFinishing else { return }
        isFinishing = true
        state = .finishing
        session?.stop()
    }
}
