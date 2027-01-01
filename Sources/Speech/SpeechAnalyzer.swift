// Apple's newer speech API (iOS 26) for the web, over the same on-device recogniser as
// `SFSpeechRecognizer` (decisions 0021 and 0022, pf-speech): a `SpeechAnalyzer` takes the app's
// audio as `AnalyzerInput` buffers and hands it to its modules. A transcriber
// (`SpeechTranscriber`, `DictationTranscriber`) opens a host session for its locale and reports
// what the browser recognises as results placed in the audio by time: volatile ones while the
// speech goes on, then a final one when the analyzer finalizes. `SpeechDetector` judges speech
// by the loudness of each buffer itself. Nothing leaves the device.
//
// The host gives one transcript per session, so a result's time range is the stretch of audio
// the session heard, and its text carries that range as its `audioTimeRange`: word timings and
// confidences are not reported. The modules' work runs on the main actor, where the host's
// callbacks arrive, so the order of the audio and of the results is the order they came in.
// Word timings, alternatives and confidences, and custom language models, are stubs only in a
// page: the browser's recogniser reports one transcript per stretch and takes no custom model,
// though a desktop app could later. Asking for them warns once (`_WebStub.pageOnly`).

// MARK: - Modules

/// A result of a speech module: the audio it covers, and how far the module's results are final.
public protocol SpeechModuleResult: Sendable {
    /// The audio the result covers.
    var range: CMTimeRange { get }
    /// The time up to which the module's results will not change.
    var resultsFinalizationTime: CMTime { get }
}

extension SpeechModuleResult {
    /// Whether the result will not change: the module's results are final through its end.
    public var isFinal: Bool { resultsFinalizationTime >= range.end }
}

/// A module a `SpeechAnalyzer` runs over its audio.
public protocol SpeechModule: AnyObject, Sendable {
    associatedtype Result: SpeechModuleResult
    associatedtype Results: AsyncSequence where Results.Element == Result
    /// The module's results, as the analyzer produces them; it ends when the analysis finishes.
    var results: Results { get }
    /// The audio formats the module takes.
    var availableCompatibleAudioFormats: [AVAudioFormat] { get async }
}

/// A module that works in particular locales.
public protocol LocaleDependentSpeechModule: SpeechModule {
    /// The locales the module can work in on this device.
    static var supportedLocales: [Locale] { get async }
    /// The supported locale that stands for `locale`, if one does.
    static func supportedLocale(equivalentTo locale: Locale) async -> Locale?
    /// The locales the module was made for.
    var selectedLocales: [Locale] { get }
}

/// The models the system keeps loaded for the app's analyzers.
public enum SpeechModels {
    /// Lets the models go once no analyzer uses them. The browser keeps its own models.
    public static func endRetention() async {}
}

/// Context that may help the analysis: words the audio is likely to hold, and data of the app's.
public final class AnalysisContext: @unchecked Sendable {
    public struct ContextualStringsTag: RawRepresentable, Hashable, Sendable {
        public var rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public init(_ rawValue: String) { self.rawValue = rawValue }
        /// Strings that apply anywhere in the audio.
        public static let general = ContextualStringsTag("general")
    }

    public struct UserDataTag: RawRepresentable, Hashable, Sendable {
        public var rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public init(_ rawValue: String) { self.rawValue = rawValue }
    }

    /// Words and phrases the audio is likely to hold, by tag. The browser's recogniser takes no
    /// hints, so these are kept for the app and not passed on.
    public var contextualStrings: [ContextualStringsTag: [String]] = [:]
    /// Data of the app's, by tag.
    public var userData: [UserDataTag: any Sendable] = [:]
    public init() {}
}

/// A buffer of audio for an analyzer, and where in the audio it starts (right after the
/// previous buffer when nil).
public struct AnalyzerInput: @unchecked Sendable {
    public let buffer: AVAudioPCMBuffer
    public let bufferStartTime: CMTime?
    public init(buffer: AVAudioPCMBuffer) { self.init(buffer: buffer, bufferStartTime: nil) }
    public init(buffer: AVAudioPCMBuffer, bufferStartTime: CMTime?) {
        self.buffer = buffer
        self.bufferStartTime = bufferStartTime
    }
}

// MARK: - Analyzer

/// Analyzes audio with a set of modules: it takes the audio, gives each module what it needs and
/// finalizes and finishes their results when asked.
public actor SpeechAnalyzer {
    public struct Options: Hashable, Sendable {
        /// How long the models stay loaded after the analysis.
        public enum ModelRetention: CaseIterable, Hashable, Sendable {
            case whileInUse, lingering, processLifetime
        }
        public let priority: TaskPriority
        public let modelRetention: ModelRetention
        public init(priority: TaskPriority, modelRetention: ModelRetention) {
            self.priority = priority
            self.modelRetention = modelRetention
        }
        public static func == (a: Options, b: Options) -> Bool {
            a.priority.rawValue == b.priority.rawValue && a.modelRetention == b.modelRetention
        }
        public func hash(into hasher: inout Hasher) {
            hasher.combine(priority.rawValue)
            hasher.combine(modelRetention)
        }
    }

    public private(set) var modules: [any SpeechModule]
    public private(set) var context = AnalysisContext()
    /// The audio whose results may still change; nil when every result is final.
    public private(set) var volatileRange: CMTimeRange?
    private let options: Options?
    private var volatileRangeChanged: (@Sendable (_ range: CMTimeRange, _ changedStart: Bool, _ changedEnd: Bool) -> Void)?
    /// Where the next buffer starts when it does not say.
    private var position = CMTime.zero
    private var analysis: Task<Void, Never>?
    private var finishAfter: CMTime?
    private var finished = false
    /// How many input sequences are being read. An analyzer can go on with a new sequence after
    /// one ends, so the input has ended only while none is being read.
    private var openInputs = 0
    /// Set once every input sequence started has ended, so nothing more will come until another
    /// starts.
    private var inputEnded = false
    /// Finalizations waiting for the audio through their time to be taken.
    private var finalizeWaiters: [(time: CMTime, resume: CheckedContinuation<Void, Never>)] = []

    public init(modules: [any SpeechModule], options: Options? = nil) {
        self.modules = modules
        self.options = options
    }

    /// An analyzer that starts analyzing `inputSequence` at once.
    public init<InputSequence: AsyncSequence & Sendable>(
        inputSequence: InputSequence, modules: [any SpeechModule], options: Options? = nil,
        analysisContext: AnalysisContext = AnalysisContext(),
        volatileRangeChangedHandler: (@Sendable (_ range: CMTimeRange, _ changedStart: Bool, _ changedEnd: Bool) -> Void)? = nil
    ) where InputSequence.Element == AnalyzerInput {
        self.init(modules: modules, options: options)
        Task { await self._begin(inputSequence, context: analysisContext, handler: volatileRangeChangedHandler) }
    }

    /// An analyzer that starts analyzing an audio file at once, and finishes after it when
    /// `finishAfterFile` is true.
    public init(inputAudioFile: AVAudioFile, modules: [any SpeechModule], options: Options? = nil,
                analysisContext: AnalysisContext = AnalysisContext(), finishAfterFile: Bool = false,
                volatileRangeChangedHandler: (@Sendable (_ range: CMTimeRange, _ changedStart: Bool, _ changedEnd: Bool) -> Void)? = nil) async throws {
        self.init(modules: modules, options: options)
        try await setContext(analysisContext)
        setVolatileRangeChangedHandler(volatileRangeChangedHandler)
        try await _start(Self._inputs(inputAudioFile), finishAfterFile: finishAfterFile)
    }

    /// Starts analyzing an audio file from its current position and returns; with
    /// `finishAfterFile`, the analysis finishes once the file's audio is taken.
    public func start(inputAudioFile audioFile: AVAudioFile, finishAfterFile: Bool = false) async throws {
        try await _start(Self._inputs(audioFile), finishAfterFile: finishAfterFile)
    }

    private func _start(_ inputs: AsyncStream<AnalyzerInput>, finishAfterFile: Bool) async throws {
        try await start(inputSequence: inputs)
        if finishAfterFile {
            Task { try? await self.finalizeAndFinishThroughEndOfInput() }
        }
    }

    /// Analyzes an audio file from its current position until it ends, and returns the time
    /// where its audio ends.
    @discardableResult
    public nonisolated func analyzeSequence(from audioFile: AVAudioFile) async throws -> CMTime? {
        try await analyzeSequence(Self._inputs(audioFile))
    }

    /// An audio file's frames as analyzer input, in buffers of a few thousand frames.
    private nonisolated static func _inputs(_ audioFile: AVAudioFile) -> AsyncStream<AnalyzerInput> {
        var inputs: [AnalyzerInput] = []
        while let buffer = AVAudioPCMBuffer(pcmFormat: audioFile.processingFormat, frameCapacity: 4096),
              (try? audioFile.read(into: buffer)) != nil, buffer.frameLength > 0 {
            inputs.append(AnalyzerInput(buffer: buffer))
        }
        let read = inputs
        return AsyncStream { continuation in
            for input in read { continuation.yield(input) }
            continuation.finish()
        }
    }

    private func _begin<InputSequence: AsyncSequence & Sendable>(
        _ inputSequence: InputSequence, context: AnalysisContext,
        handler: (@Sendable (CMTimeRange, Bool, Bool) -> Void)?
    ) async where InputSequence.Element == AnalyzerInput {
        self.context = context
        volatileRangeChanged = handler
        do { try await start(inputSequence: inputSequence) } catch { await _finishModules(throwing: error) }
    }

    /// The format that suits all of `modules`: the natural format's rate, as mono float samples,
    /// when it is float audio; otherwise 16 kHz mono float. The recogniser takes any rate.
    public static func bestAvailableAudioFormat(compatibleWith modules: [any SpeechModule]) async -> AVAudioFormat? {
        await bestAvailableAudioFormat(compatibleWith: modules, considering: nil)
    }

    public static func bestAvailableAudioFormat(compatibleWith modules: [any SpeechModule], considering naturalFormat: AVAudioFormat?) async -> AVAudioFormat? {
        guard !modules.isEmpty else { return nil }
        if let naturalFormat, naturalFormat.commonFormat == .pcmFormatFloat32, naturalFormat.sampleRate > 0 {
            return AVAudioFormat(standardFormatWithSampleRate: naturalFormat.sampleRate, channels: 1)
        }
        return AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1)
    }

    /// Checks that each module can run: a transcriber needs the host's recogniser.
    public func prepareToAnalyze(in audioFormat: AVAudioFormat?) async throws {
        for module in modules { try await (module as? any _SpeechModuleBacked)?._analysis.prepare() }
    }

    public func prepareToAnalyze(in audioFormat: AVAudioFormat?, withProgressReadyHandler progressReadyHandler: (@Sendable (Progress) -> Void)?) async throws {
        let progress = Progress(totalUnitCount: 1)
        progressReadyHandler?(progress)
        try await prepareToAnalyze(in: audioFormat)
        progress.completedUnitCount = 1
    }

    /// Starts analyzing `inputSequence` and returns: the analysis goes on as the audio comes.
    public func start<InputSequence: AsyncSequence & Sendable>(inputSequence: InputSequence) async throws where InputSequence.Element == AnalyzerInput {
        try await prepareToAnalyze(in: nil)
        // Counted before returning, so a finalization asked for right after waits for this input.
        _beginInput()
        analysis = Task { _ = try? await self._read(inputSequence) }
    }

    /// Analyzes `inputSequence` until it ends, and returns the time where its audio ends. The
    /// sequence is read outside the actor, each buffer handed in as it comes.
    @discardableResult
    public nonisolated func analyzeSequence<InputSequence: AsyncSequence & Sendable>(_ inputSequence: InputSequence) async throws -> CMTime? where InputSequence.Element == AnalyzerInput {
        await _beginInput()
        return try await _read(inputSequence)
    }

    /// Reads an input sequence already counted as open, and counts it as ended when it ends.
    private nonisolated func _read<InputSequence: AsyncSequence & Sendable>(_ inputSequence: InputSequence) async throws -> CMTime? where InputSequence.Element == AnalyzerInput {
        var last: CMTime?
        do {
            for try await input in inputSequence {
                guard let end = try await _take(input) else { break }
                last = end
            }
        } catch {
            await _endInput()
            await _finishModules(throwing: error)
            throw error
        }
        await _endInput()
        return last
    }

    /// An input sequence starts: until it ends, finalizations wait for its audio.
    private func _beginInput() {
        openInputs += 1
        inputEnded = false
    }

    /// An input sequence has ended. Once none is left, finalizations still waiting for audio go
    /// ahead with what came.
    private func _endInput() {
        openInputs = max(openInputs - 1, 0)
        guard openInputs == 0 else { return }
        inputEnded = true
        _resumeFinalizations(through: nil)
    }

    /// Lets go the finalizations waiting for audio through `time`, or every one when nil.
    private func _resumeFinalizations(through time: CMTime?) {
        let ready = finalizeWaiters.filter { waiter in time.map { waiter.time <= $0 } ?? true }
        finalizeWaiters.removeAll { waiter in time.map { waiter.time <= $0 } ?? true }
        for waiter in ready { waiter.resume.resume() }
    }

    /// Takes one buffer: nil once the analysis has finished.
    private func _take(_ input: AnalyzerInput) async throws -> CMTime? {
        guard !finished else { return nil }
        let end = await _analyze(input)
        _resumeFinalizations(through: end)
        if let finishAfter, end >= finishAfter {
            self.finishAfter = nil
            try await finalizeAndFinish(through: finishAfter)
        }
        return end
    }

    /// Hands one buffer to each module, placed in the audio where it says or after the last
    /// one, and widens the volatile range when a transcriber heard it. Returns where its audio
    /// ends.
    private func _analyze(_ input: AnalyzerInput) async -> CMTime {
        let rate = input.buffer.format.sampleRate > 0 ? input.buffer.format.sampleRate : 16_000
        let start = input.bufferStartTime ?? position
        let end = CMTime(seconds: start.seconds + Double(input.buffer.frameLength) / rate)
        let samples = input.buffer._samples(channel: 0)
        position = end
        var transcribed = false
        for module in modules {
            guard let backed = module as? any _SpeechModuleBacked else { continue }
            await backed._analysis.take(samples, sampleRate: rate, from: start, to: end)
            if backed._transcribes { transcribed = true }
        }
        if transcribed {
            let old = volatileRange
            let range = CMTimeRange(start: old?.start ?? start, end: end)
            volatileRange = range
            volatileRangeChanged?(range, old == nil, true)
        }
        return end
    }

    /// Finalizes the results through `finalizeTime`, waiting until the audio through that time
    /// has been taken (or the input ends); nil finalizes what has been taken so far. Each
    /// transcriber's session ends with its final result.
    public func finalize(through finalizeTime: CMTime?) async throws {
        if let finalizeTime, position < finalizeTime, !finished, !inputEnded {
            await withCheckedContinuation { finalizeWaiters.append((finalizeTime, $0)) }
        }
        for module in modules { await (module as? any _SpeechModuleBacked)?._analysis.finalize() }
        if let range = volatileRange {
            volatileRange = nil
            volatileRangeChanged?(CMTimeRange(start: range.end, duration: .zero), true, false)
        }
    }

    /// Finalizes the results so far and ends the analysis: the modules' results end.
    public func finalizeAndFinish(through finalizeTime: CMTime) async throws {
        try await finalize(through: finalizeTime)
        await _finishModules(throwing: nil)
    }

    /// Waits for the input to end, then finalizes everything and ends the analysis.
    public func finalizeAndFinishThroughEndOfInput() async throws {
        _ = await analysis?.value
        try await finalize(through: nil)
        await _finishModules(throwing: nil)
    }

    /// Ends the analysis once the audio through `time` has been taken.
    public func finish(after time: CMTime) async throws {
        if position >= time { try await finalizeAndFinish(through: time) } else { finishAfter = time }
    }

    /// Stops at once: results not yet final are dropped and the modules' results end.
    public func cancelAndFinishNow() async {
        analysis?.cancel()
        for module in modules { await (module as? any _SpeechModuleBacked)?._analysis.cancel() }
        finished = true
        volatileRange = nil
        _resumeFinalizations(through: nil)
    }

    /// Stops analyzing audio before `time`. The recogniser gives back nothing it has heard, so
    /// results for that audio still come.
    public func cancelAnalysis(before time: CMTime) {}

    /// Replaces the modules: removed ones finish, added ones are prepared.
    public func setModules(_ newModules: [any SpeechModule]) async throws {
        for module in modules where !newModules.contains(where: { $0 === module }) {
            await (module as? any _SpeechModuleBacked)?._analysis.finish(throwing: nil)
        }
        for module in newModules where !modules.contains(where: { $0 === module }) {
            try await (module as? any _SpeechModuleBacked)?._analysis.prepare()
        }
        modules = newModules
    }

    public func setContext(_ newContext: AnalysisContext) async throws { context = newContext }

    public func setVolatileRangeChangedHandler(_ handler: (@Sendable (_ range: CMTimeRange, _ changedStart: Bool, _ changedEnd: Bool) -> Void)?) {
        volatileRangeChanged = handler
    }

    private func _finishModules(throwing error: (any Error)?) async {
        finished = true
        _resumeFinalizations(through: nil)
        for module in modules { await (module as? any _SpeechModuleBacked)?._analysis.finish(throwing: error) }
    }
}

// MARK: - The modules' work

/// What the analyzer drives in each of its modules.
@MainActor protocol _SpeechAnalysis: AnyObject, Sendable {
    func prepare() throws
    func take(_ samples: [Float], sampleRate: Double, from start: CMTime, to end: CMTime)
    /// Ends the open stretch of audio and waits for its final result.
    func finalize() async
    func finish(throwing error: (any Error)?)
    func cancel()
}

/// A module of this framework's: its work, and the locales it transcribes in.
protocol _SpeechModuleBacked: AnyObject, Sendable {
    var _analysis: any _SpeechAnalysis { get }
    var _transcribes: Bool { get }
    var _locales: [Locale] { get }
}

/// A transcriber's work: one host session per stretch of audio up to a finalization, its
/// transcripts made into results.
@MainActor final class _Transcription<R: SpeechModuleResult>: _SpeechAnalysis {
    let locale: Locale
    let volatile: Bool
    let make: @Sendable (_ text: String, _ range: CMTimeRange, _ finalization: CMTime) -> R
    let continuation: AsyncThrowingStream<R, any Error>.Continuation
    private var session: (any _SpeechSession)?
    private var segment = 0
    private var segmentStart = CMTime.zero
    private var end = CMTime.zero
    /// The segment that was ended and whose final result is awaited, with its audio.
    private var ending: (id: Int, range: CMTimeRange)?
    private var waiters: [CheckedContinuation<Void, Never>] = []
    private var closed = false

    nonisolated init(locale: Locale, volatile: Bool, continuation: AsyncThrowingStream<R, any Error>.Continuation,
                     make: @escaping @Sendable (String, CMTimeRange, CMTime) -> R) {
        self.locale = locale
        self.volatile = volatile
        self.continuation = continuation
        self.make = make
    }

    func prepare() throws {
        guard _SpeechHost.start != nil else { throw SFSpeechError(.noModel, "Speech: no speech host") }
    }

    func take(_ samples: [Float], sampleRate: Double, from start: CMTime, to end: CMTime) {
        guard !closed else { return }
        if session == nil {
            guard let host = _SpeechHost.start else {
                finish(throwing: SFSpeechError(.noModel, "Speech: no speech host"))
                return
            }
            segment += 1
            segmentStart = start
            let id = segment
            session = host(SFSpeechRecognizer.tag(for: locale), volatile, { [weak self] text, isFinal in
                self?.receive(id, text, isFinal)
            }, { [weak self] message in
                self?.failed(id, message)
            })
            guard session != nil else {
                finish(throwing: SFSpeechError(.internalServiceError, "Speech: recognition could not start"))
                return
            }
        }
        self.end = end
        session?.append(samples, sampleRate: sampleRate)
    }

    func finalize() async {
        guard !closed, let session else { return }
        self.session = nil
        ending = (id: segment, range: _range(segmentStart, end))
        session.endAudio()
        if ending != nil { await withCheckedContinuation { waiters.append($0) } }
    }

    /// The audio from `start` to `end`, at least one sample long so that a volatile result's
    /// finalization time is before its end.
    private func _range(_ start: CMTime, _ end: CMTime) -> CMTimeRange {
        CMTimeRange(start: start, end: end > start ? end : start + CMTime(value: 1, timescale: 48_000))
    }

    private func receive(_ id: Int, _ text: String, _ isFinal: Bool) {
        guard !closed else { return }
        if let ending, ending.id == id {
            if isFinal {
                continuation.yield(make(text, ending.range, ending.range.end))
                _settle()
            }
        } else if id == segment, session != nil {
            let range = _range(segmentStart, end)
            if isFinal {
                // The recogniser ended the stretch itself: the next audio opens another.
                session = nil
                continuation.yield(make(text, range, range.end))
            } else if volatile {
                continuation.yield(make(text, range, range.start))
            }
        }
    }

    private func failed(_ id: Int, _ message: String) {
        guard ending?.id == id || (id == segment && session != nil) else { return }
        finish(throwing: SFSpeechError(.internalServiceError, message))
    }

    private func _settle() {
        ending = nil
        let waiting = waiters
        waiters = []
        for waiter in waiting { waiter.resume() }
    }

    func finish(throwing error: (any Error)?) {
        guard !closed else { return }
        closed = true
        session?.cancel()
        session = nil
        if let error { continuation.finish(throwing: error) } else { continuation.finish() }
        _settle()
    }

    func cancel() { finish(throwing: nil) }
}

/// The host's answer for `locale`, asked on the main actor where the host's callbacks arrive.
@MainActor func _speechAvailability(_ locale: Locale, install: Bool) async -> _SpeechAvailability {
    guard _SpeechHost.availability != nil else { return .unavailable }
    let tag = SFSpeechRecognizer.tag(for: locale)
    return await withCheckedContinuation { continuation in
        _SpeechHost.ask(tag, install: install) { continuation.resume(returning: $0) }
    }
}

/// The locales the recogniser can work in: the current one, and those the host has answered
/// for, as far as the host's answers say (`installed` for those on the device now).
func _speechLocales(installed: Bool) async -> [Locale] {
    guard _SpeechHost.availability != nil else { return [] }
    var locales: [Locale] = []
    let current = await _speechAvailability(Locale.current, install: false)
    if current == .available || (!installed && current == .downloadable) { locales.append(Locale.current) }
    let currentTag = SFSpeechRecognizer.tag(for: Locale.current)
    for (tag, answer) in _SpeechHost.known.sorted(by: { $0.key < $1.key }) where tag != currentTag {
        if answer == .available || (!installed && answer == .downloadable) { locales.append(Locale(identifier: tag)) }
    }
    return locales
}

/// The audio formats a transcriber takes: mono float samples at any rate.
func _transcriberFormats() -> [AVAudioFormat] {
    [AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1), AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1)]
}

/// A transcript as a result's text: the time range it covers, when asked for.
func _transcriptText(_ transcript: String, range: CMTimeRange, timeRange: Bool) -> AttributedString {
    var text = AttributedString(transcript)
    if timeRange { text[AttributeScopes.SpeechAttributes.TimeRangeAttribute.self] = range }
    return text
}

// MARK: - SpeechTranscriber

/// Transcribes speech into text for ordinary conversation and general purposes.
public final class SpeechTranscriber: LocaleDependentSpeechModule, _SpeechModuleBacked, @unchecked Sendable {
    public enum TranscriptionOption: CaseIterable, Hashable, Sendable {
        case etiquetteReplacements
    }

    public enum ReportingOption: CaseIterable, Hashable, Sendable {
        case volatileResults, alternativeTranscriptions, fastResults
    }

    public enum ResultAttributeOption: CaseIterable, Hashable, Sendable {
        case audioTimeRange, transcriptionConfidence
    }

    /// A combination of options for a common use.
    public struct Preset: Hashable, Sendable {
        public let transcriptionOptions: Set<TranscriptionOption>
        public let reportingOptions: Set<ReportingOption>
        public let attributeOptions: Set<ResultAttributeOption>
        public init(transcriptionOptions: Set<TranscriptionOption>, reportingOptions: Set<ReportingOption>, attributeOptions: Set<ResultAttributeOption>) {
            self.transcriptionOptions = transcriptionOptions
            self.reportingOptions = reportingOptions
            self.attributeOptions = attributeOptions
        }
        public static let transcription = Preset(transcriptionOptions: [], reportingOptions: [], attributeOptions: [])
        public static let transcriptionWithAlternatives = Preset(transcriptionOptions: [], reportingOptions: [.alternativeTranscriptions], attributeOptions: [])
        public static let timeIndexedTranscriptionWithAlternatives = Preset(transcriptionOptions: [], reportingOptions: [.alternativeTranscriptions], attributeOptions: [.audioTimeRange])
        public static let progressiveTranscription = Preset(transcriptionOptions: [], reportingOptions: [.volatileResults, .fastResults], attributeOptions: [])
        public static let timeIndexedProgressiveTranscription = Preset(transcriptionOptions: [], reportingOptions: [.volatileResults, .fastResults], attributeOptions: [.audioTimeRange])
    }

    /// A transcription of some of the audio.
    public struct Result: SpeechModuleResult, Sendable, Hashable, CustomStringConvertible {
        public let range: CMTimeRange
        public let resultsFinalizationTime: CMTime
        /// The most likely transcription.
        public let text: AttributedString
        /// The transcriptions in order of likelihood, the most likely first.
        public let alternatives: [AttributedString]
        public var description: String { String(text.characters) }
    }

    public typealias Results = AsyncThrowingStream<Result, any Error>

    public let locale: Locale
    public let transcriptionOptions: Set<TranscriptionOption>
    public let reportingOptions: Set<ReportingOption>
    public let attributeOptions: Set<ResultAttributeOption>
    public let results: Results
    let _analysis: any _SpeechAnalysis
    var _transcribes: Bool { true }
    var _locales: [Locale] { [locale] }

    public init(locale: Locale, transcriptionOptions: Set<TranscriptionOption>, reportingOptions: Set<ReportingOption>, attributeOptions: Set<ResultAttributeOption>) {
        self.locale = locale
        self.transcriptionOptions = transcriptionOptions
        self.reportingOptions = reportingOptions
        self.attributeOptions = attributeOptions
        let (stream, continuation) = AsyncThrowingStream<Result, any Error>.makeStream()
        results = stream
        let timeRange = attributeOptions.contains(.audioTimeRange)
        _analysis = _Transcription(locale: locale, volatile: reportingOptions.contains(.volatileResults), continuation: continuation) { transcript, range, finalization in
            let text = _transcriptText(transcript, range: range, timeRange: timeRange)
            return Result(range: range, resultsFinalizationTime: finalization, text: text, alternatives: [text])
        }
        if timeRange {
            // Stub only (SwiftUI Web): the browser's recogniser gives no word timings, only the stretch it heard.
            _WebStub.pageOnly("SpeechTranscriber.ResultAttributeOption.audioTimeRange", "a result's text carries one time range for the whole stretch, not one per word")
        }
        if attributeOptions.contains(.transcriptionConfidence) {
            // Stub only (SwiftUI Web): the browser's recogniser reports no confidence a result could carry.
            _WebStub.pageOnly("SpeechTranscriber.ResultAttributeOption.transcriptionConfidence", "results carry no confidence attribute")
        }
        if reportingOptions.contains(.alternativeTranscriptions) {
            // Stub only (SwiftUI Web): the browser's recogniser gives one transcript, no alternatives.
            _WebStub.pageOnly("SpeechTranscriber.ReportingOption.alternativeTranscriptions", "each result's alternatives hold only its text")
        }
    }

    public convenience init(locale: Locale, preset: Preset) {
        self.init(locale: locale, transcriptionOptions: preset.transcriptionOptions, reportingOptions: preset.reportingOptions, attributeOptions: preset.attributeOptions)
    }

    /// Whether this device can transcribe: the browser has an on-device recogniser.
    public static var isAvailable: Bool { _SpeechHost.start != nil }
    public static var supportedLocales: [Locale] { get async { await _speechLocales(installed: false) } }
    public static var installedLocales: [Locale] { get async { await _speechLocales(installed: true) } }
    public static func supportedLocale(equivalentTo locale: Locale) async -> Locale? {
        await _speechAvailability(locale, install: false) == .unavailable ? nil : locale
    }
    public var selectedLocales: [Locale] { [locale] }
    public var availableCompatibleAudioFormats: [AVAudioFormat] { get async { _transcriberFormats() } }
}

// MARK: - DictationTranscriber

/// Transcribes speech into text as the keyboard's dictation does: punctuation and the like.
public final class DictationTranscriber: LocaleDependentSpeechModule, _SpeechModuleBacked, @unchecked Sendable {
    /// What the speech is likely to be like.
    public enum ContentHint: Hashable, Sendable {
        case shortForm, farField, atypicalSpeech
        case customizedLanguage(modelConfiguration: SFSpeechLanguageModel.Configuration)
    }

    public enum TranscriptionOption: CaseIterable, Hashable, Sendable {
        case punctuation, emoji, etiquetteReplacements
    }

    public enum ReportingOption: CaseIterable, Hashable, Sendable {
        case volatileResults, alternativeTranscriptions, frequentFinalization
    }

    public enum ResultAttributeOption: CaseIterable, Hashable, Sendable {
        case audioTimeRange, transcriptionConfidence
    }

    public struct Preset: Hashable, Sendable {
        public let contentHints: Set<ContentHint>
        public let transcriptionOptions: Set<TranscriptionOption>
        public let reportingOptions: Set<ReportingOption>
        public let attributeOptions: Set<ResultAttributeOption>
        public init(contentHints: Set<ContentHint>, transcriptionOptions: Set<TranscriptionOption>, reportingOptions: Set<ReportingOption>, attributeOptions: Set<ResultAttributeOption>) {
            self.contentHints = contentHints
            self.transcriptionOptions = transcriptionOptions
            self.reportingOptions = reportingOptions
            self.attributeOptions = attributeOptions
        }
        public static let phrase = Preset(contentHints: [.shortForm], transcriptionOptions: [], reportingOptions: [], attributeOptions: [])
        public static let shortDictation = Preset(contentHints: [.shortForm], transcriptionOptions: [.punctuation], reportingOptions: [], attributeOptions: [])
        public static let progressiveShortDictation = Preset(contentHints: [.shortForm], transcriptionOptions: [.punctuation], reportingOptions: [.volatileResults], attributeOptions: [])
        public static let longDictation = Preset(contentHints: [], transcriptionOptions: [.punctuation], reportingOptions: [], attributeOptions: [])
        public static let progressiveLongDictation = Preset(contentHints: [], transcriptionOptions: [.punctuation], reportingOptions: [.volatileResults], attributeOptions: [])
        public static let timeIndexedLongDictation = Preset(contentHints: [], transcriptionOptions: [.punctuation], reportingOptions: [], attributeOptions: [.audioTimeRange])
    }

    public struct Result: SpeechModuleResult, Sendable, Hashable, CustomStringConvertible {
        public let range: CMTimeRange
        public let resultsFinalizationTime: CMTime
        public let text: AttributedString
        public let alternatives: [AttributedString]
        public var description: String { String(text.characters) }
    }

    public typealias Results = AsyncThrowingStream<Result, any Error>

    public let locale: Locale
    public let contentHints: Set<ContentHint>
    public let transcriptionOptions: Set<TranscriptionOption>
    public let reportingOptions: Set<ReportingOption>
    public let attributeOptions: Set<ResultAttributeOption>
    public let results: Results
    let _analysis: any _SpeechAnalysis
    var _transcribes: Bool { true }
    var _locales: [Locale] { [locale] }

    public init(locale: Locale, contentHints: Set<ContentHint>, transcriptionOptions: Set<TranscriptionOption>, reportingOptions: Set<ReportingOption>, attributeOptions: Set<ResultAttributeOption>) {
        self.locale = locale
        self.contentHints = contentHints
        self.transcriptionOptions = transcriptionOptions
        self.reportingOptions = reportingOptions
        self.attributeOptions = attributeOptions
        let (stream, continuation) = AsyncThrowingStream<Result, any Error>.makeStream()
        results = stream
        let timeRange = attributeOptions.contains(.audioTimeRange)
        _analysis = _Transcription(locale: locale, volatile: reportingOptions.contains(.volatileResults), continuation: continuation) { transcript, range, finalization in
            let text = _transcriptText(transcript, range: range, timeRange: timeRange)
            return Result(range: range, resultsFinalizationTime: finalization, text: text, alternatives: [text])
        }
        if timeRange {
            // Stub only (SwiftUI Web): the browser's recogniser gives no word timings, only the stretch it heard.
            _WebStub.pageOnly("DictationTranscriber.ResultAttributeOption.audioTimeRange", "a result's text carries one time range for the whole stretch, not one per word")
        }
        if attributeOptions.contains(.transcriptionConfidence) {
            // Stub only (SwiftUI Web): the browser's recogniser reports no confidence a result could carry.
            _WebStub.pageOnly("DictationTranscriber.ResultAttributeOption.transcriptionConfidence", "results carry no confidence attribute")
        }
        if reportingOptions.contains(.alternativeTranscriptions) {
            // Stub only (SwiftUI Web): the browser's recogniser gives one transcript, no alternatives.
            _WebStub.pageOnly("DictationTranscriber.ReportingOption.alternativeTranscriptions", "each result's alternatives hold only its text")
        }
        if contentHints.contains(where: { if case .customizedLanguage = $0 { true } else { false } }) {
            // Stub only (SwiftUI Web): the browser's recogniser takes no custom language model.
            _WebStub.pageOnly("DictationTranscriber.ContentHint.customizedLanguage(modelConfiguration:)", "recognition goes on with the recogniser's own model")
        }
    }

    public convenience init(locale: Locale, preset: Preset) {
        self.init(locale: locale, contentHints: preset.contentHints, transcriptionOptions: preset.transcriptionOptions,
                  reportingOptions: preset.reportingOptions, attributeOptions: preset.attributeOptions)
    }

    public static var supportedLocales: [Locale] { get async { await _speechLocales(installed: false) } }
    public static var installedLocales: [Locale] { get async { await _speechLocales(installed: true) } }
    public static func supportedLocale(equivalentTo locale: Locale) async -> Locale? {
        await _speechAvailability(locale, install: false) == .unavailable ? nil : locale
    }
    public var selectedLocales: [Locale] { [locale] }
    public var availableCompatibleAudioFormats: [AVAudioFormat] { get async { _transcriberFormats() } }
}

// MARK: - SpeechDetector

/// Detects speech in the audio: here by how loud each buffer is against a threshold the
/// sensitivity sets, the way a voice activity detector gates on energy.
public final class SpeechDetector: SpeechModule, _SpeechModuleBacked, @unchecked Sendable {
    public enum SensitivityLevel: Int, CaseIterable, Hashable, Sendable {
        case low = 0, medium = 1, high = 2

        /// The loudness (root mean square of the samples) above which a buffer holds speech.
        var threshold: Float {
            switch self {
            case .low: 0.03
            case .medium: 0.015
            case .high: 0.006
            }
        }
    }

    public struct DetectionOptions: Hashable, Sendable {
        public var sensitivityLevel: SensitivityLevel
        public init(sensitivityLevel: SensitivityLevel) { self.sensitivityLevel = sensitivityLevel }
    }

    /// Whether a buffer of the audio holds speech.
    public struct Result: SpeechModuleResult, Sendable, CustomStringConvertible {
        public let range: CMTimeRange
        public let resultsFinalizationTime: CMTime
        public let speechDetected: Bool
        public var description: String { "SpeechDetector.Result(speechDetected: \(speechDetected), start: \(range.start.seconds), duration: \(range.duration.seconds))" }
    }

    public typealias Results = AsyncThrowingStream<Result, any Error>

    public let detectionOptions: DetectionOptions
    public let reportResults: Bool
    public let results: Results
    let _analysis: any _SpeechAnalysis
    var _transcribes: Bool { false }
    var _locales: [Locale] { [] }

    public init(detectionOptions: DetectionOptions, reportResults: Bool) {
        self.detectionOptions = detectionOptions
        self.reportResults = reportResults
        let (stream, continuation) = AsyncThrowingStream<Result, any Error>.makeStream()
        results = stream
        _analysis = _Detection(threshold: detectionOptions.sensitivityLevel.threshold, reports: reportResults, continuation: continuation)
    }

    public convenience init() { self.init(detectionOptions: DetectionOptions(sensitivityLevel: .medium), reportResults: false) }

    public var availableCompatibleAudioFormats: [AVAudioFormat] { get async { _transcriberFormats() } }
}

@MainActor final class _Detection: _SpeechAnalysis {
    let threshold: Float
    let reports: Bool
    let continuation: AsyncThrowingStream<SpeechDetector.Result, any Error>.Continuation
    private var closed = false

    nonisolated init(threshold: Float, reports: Bool, continuation: AsyncThrowingStream<SpeechDetector.Result, any Error>.Continuation) {
        self.threshold = threshold
        self.reports = reports
        self.continuation = continuation
    }

    func prepare() throws {}

    func take(_ samples: [Float], sampleRate: Double, from start: CMTime, to end: CMTime) {
        guard reports, !closed else { return }
        var power: Float = 0
        for sample in samples { power += sample * sample }
        let loudness = samples.isEmpty ? 0 : (power / Float(samples.count)).squareRoot()
        let range = CMTimeRange(start: start, end: end)
        continuation.yield(SpeechDetector.Result(range: range, resultsFinalizationTime: end, speechDetected: loudness > threshold))
    }

    func finalize() async {}

    func finish(throwing error: (any Error)?) {
        guard !closed else { return }
        closed = true
        if let error { continuation.finish(throwing: error) } else { continuation.finish() }
    }

    func cancel() { finish(throwing: nil) }
}

// MARK: - Assets

/// The speech models on the device: what the modules need, and installing it. The browser's
/// language packs are the assets: installing one is the browser's download.
public final class AssetInventory: Sendable {
    public enum Status: Comparable, Hashable, Sendable {
        /// A module's locale cannot be recognised on this device.
        case unsupported
        /// Everything can be installed, but some is not yet.
        case supported
        /// Something is being downloaded.
        case downloading
        /// Everything is on the device.
        case installed

        init(_ availability: _SpeechAvailability) {
            switch availability {
            case .available: self = .installed
            case .downloadable: self = .supported
            case .unavailable: self = .unsupported
            }
        }
    }

    /// The least ready of the modules' assets.
    public static func status(forModules modules: [any SpeechModule]) async -> Status {
        var status = Status.installed
        for module in modules {
            guard let backed = module as? any _SpeechModuleBacked else { continue }
            if backed._transcribes, _SpeechHost.start == nil { return .unsupported }
            for locale in backed._locales {
                let answer = await _speechAvailability(locale, install: false)
                status = Swift.min(status, Status(answer))
            }
        }
        return status
    }

    /// A request that installs what the modules need; nil when it is all on the device.
    public static func assetInstallationRequest(supporting modules: [any SpeechModule]) async throws -> AssetInstallationRequest? {
        var missing: [Locale] = []
        for module in modules {
            guard let backed = module as? any _SpeechModuleBacked else { continue }
            for locale in backed._locales {
                switch await _speechAvailability(locale, install: false) {
                case .available: break
                case .downloadable: missing.append(locale)
                case .unavailable: throw SFSpeechError(.noModel, "Speech: no on-device recognition for \(locale.identifier)")
                }
            }
        }
        return missing.isEmpty ? nil : AssetInstallationRequest(locales: missing)
    }

    /// How many locales the app may reserve at once (a limit of this framework's own).
    public static var maximumReservedLocales: Int { 4 }

    public static var reservedLocales: [Locale] { get async { await MainActor.run { _SpeechReservations.locales } } }

    /// Reserves `locale`'s assets for the app; false when it already was.
    public static func reserve(locale: Locale) async throws -> Bool {
        if await MainActor.run(body: { _SpeechReservations.locales.contains(locale) }) { return false }
        guard await _speechAvailability(locale, install: false) != .unavailable else {
            throw SFSpeechError(.cannotAllocateUnsupportedLocale, "Speech: no on-device recognition for \(locale.identifier)")
        }
        return try await MainActor.run {
            if _SpeechReservations.locales.contains(locale) { return false }
            guard _SpeechReservations.locales.count < AssetInventory.maximumReservedLocales else {
                throw SFSpeechError(.tooManyAssetLocalesAllocated, "Speech: \(AssetInventory.maximumReservedLocales) locales are reserved already")
            }
            _SpeechReservations.locales.append(locale)
            return true
        }
    }

    /// Releases a reservation; false when `locale` was not reserved.
    public static func release(reservedLocale locale: Locale) async -> Bool {
        await MainActor.run {
            guard let index = _SpeechReservations.locales.firstIndex(of: locale) else { return false }
            _SpeechReservations.locales.remove(at: index)
            return true
        }
    }
}

@MainActor enum _SpeechReservations {
    static var locales: [Locale] = []
}

/// Installs the language packs some modules need: the browser downloads each.
public final class AssetInstallationRequest: @unchecked Sendable {
    public let progress: Progress
    let locales: [Locale]

    init(locales: [Locale]) {
        self.locales = locales
        progress = Progress(totalUnitCount: Int64(locales.count))
    }

    public func downloadAndInstall() async throws {
        let progress = self.progress
        for locale in locales {
            guard await _speechAvailability(locale, install: true) == .available else {
                throw SFSpeechError(.noModel, "Speech: the language pack for \(locale.identifier) was not installed")
            }
            await MainActor.run { progress.completedUnitCount += 1 }
        }
    }
}

// MARK: - Result attributes

extension AttributeScopes {
    /// The attributes of a transcriber's text: where in the audio it was spoken, and how sure
    /// the recogniser is of it.
    public struct SpeechAttributes: AttributeScope {
        public let audioTimeRange: TimeRangeAttribute
        public let transcriptionConfidence: ConfidenceAttribute

        public enum TimeRangeAttribute: CodableAttributedStringKey {
            public typealias Value = CMTimeRange
            public static let name = "SFSpeechAudioTimeRange"
            public static func encode(_ value: CMTimeRange, to encoder: any Encoder) throws {
                var container = encoder.unkeyedContainer()
                try container.encode(value.start.seconds)
                try container.encode(value.duration.seconds)
            }
            public static func decode(from decoder: any Decoder) throws -> CMTimeRange {
                var container = try decoder.unkeyedContainer()
                let start = try container.decode(Double.self)
                let duration = try container.decode(Double.self)
                return CMTimeRange(start: CMTime(seconds: start), duration: CMTime(seconds: duration))
            }
        }

        public enum ConfidenceAttribute: CodableAttributedStringKey {
            public typealias Value = Double
            public static let name = "SFSpeechTranscriptionConfidence"
        }
    }

    public var speech: SpeechAttributes.Type { SpeechAttributes.self }
}

extension AttributeDynamicLookup {
    public subscript<T: AttributedStringKey>(dynamicMember keyPath: KeyPath<AttributeScopes.SpeechAttributes, T>) -> T {
        self[T.self]
    }
}

extension AttributedString {
    /// The text spoken in `timeRange`: from the first run whose audio time range meets it to the
    /// last; nil when none does.
    public func rangeOfAudioTimeRangeAttributes(intersecting timeRange: CMTimeRange) -> Range<AttributedString.Index>? {
        var lower: AttributedString.Index?
        var upper: AttributedString.Index?
        for run in runs {
            guard let range = run[AttributeScopes.SpeechAttributes.TimeRangeAttribute.self],
                  range.start < timeRange.end, timeRange.start < range.end else { continue }
            if lower == nil { lower = run.range.lowerBound }
            upper = run.range.upperBound
        }
        guard let lower, let upper else { return nil }
        return lower..<upper
    }
}

// MARK: - Custom language models and metadata

/// A custom language model an app trained for recognition.
public final class SFSpeechLanguageModel {
    /// Where a prepared custom model and its vocabulary are, and how much weight it gets.
    public final class Configuration: Hashable, @unchecked Sendable {
        public let languageModel: URL
        public let vocabulary: URL?
        public let weight: NSNumber?
        public convenience init(languageModel: URL) { self.init(languageModel: languageModel, vocabulary: nil, weight: nil) }
        public convenience init(languageModel: URL, vocabulary: URL?) { self.init(languageModel: languageModel, vocabulary: vocabulary, weight: nil) }
        public init(languageModel: URL, vocabulary: URL?, weight: NSNumber?) {
            self.languageModel = languageModel
            self.vocabulary = vocabulary
            self.weight = weight
        }
        public static func == (a: Configuration, b: Configuration) -> Bool {
            a.languageModel == b.languageModel && a.vocabulary == b.vocabulary && a.weight?.doubleValue == b.weight?.doubleValue
        }
        public func hash(into hasher: inout Hasher) {
            hasher.combine(languageModel)
            hasher.combine(vocabulary)
        }
    }

    /// Prepares the custom model in `asset` for recognition. The browser's recogniser takes no
    /// custom model, so there is nothing to build: this succeeds, and recognition goes on with
    /// the recogniser's own model.
    public static func prepareCustomLanguageModel(for asset: URL, configuration: Configuration) async throws {
        warnCustomModel()
    }

    public static func prepareCustomLanguageModel(for asset: URL, configuration: Configuration, ignoresCache: Bool) async throws {
        warnCustomModel()
    }

    public static func prepareCustomLanguageModel(for asset: URL, configuration: Configuration, completion: @escaping (Error?) -> Void) {
        warnCustomModel()
        completion(nil)
    }

    public static func prepareCustomLanguageModel(for asset: URL, configuration: Configuration, ignoresCache: Bool, completion: @escaping (Error?) -> Void) {
        warnCustomModel()
        completion(nil)
    }

    private static func warnCustomModel() {
        // Stub only (SwiftUI Web): the browser's recogniser takes no custom language model.
        _WebStub.pageOnly("SFSpeechLanguageModel.prepareCustomLanguageModel(for:configuration:)", "it succeeds and recognition goes on with the recogniser's own model")
    }
}

/// Measures of recognised speech: its rate, pauses and voice.
public final class SFSpeechRecognitionMetadata: @unchecked Sendable {
    public let speakingRate: Double
    public let averagePauseDuration: TimeInterval
    public let speechStartTimestamp: TimeInterval
    public let speechDuration: TimeInterval
    public let voiceAnalytics: SFVoiceAnalytics?
    package init(speakingRate: Double, averagePauseDuration: TimeInterval, speechStartTimestamp: TimeInterval, speechDuration: TimeInterval, voiceAnalytics: SFVoiceAnalytics?) {
        self.speakingRate = speakingRate
        self.averagePauseDuration = averagePauseDuration
        self.speechStartTimestamp = speechStartTimestamp
        self.speechDuration = speechDuration
        self.voiceAnalytics = voiceAnalytics
    }
}

/// Measures of the voice in recognised speech, frame by frame.
public final class SFVoiceAnalytics: @unchecked Sendable {
    public let jitter: SFAcousticFeature
    public let shimmer: SFAcousticFeature
    public let pitch: SFAcousticFeature
    public let voicing: SFAcousticFeature
    package init(jitter: SFAcousticFeature, shimmer: SFAcousticFeature, pitch: SFAcousticFeature, voicing: SFAcousticFeature) {
        self.jitter = jitter
        self.shimmer = shimmer
        self.pitch = pitch
        self.voicing = voicing
    }
}

/// One measure of the voice: a value per audio frame.
public final class SFAcousticFeature: @unchecked Sendable {
    public let acousticFeatureValuePerFrame: [Double]
    public let frameDuration: TimeInterval
    package init(acousticFeatureValuePerFrame: [Double], frameDuration: TimeInterval) {
        self.acousticFeatureValuePerFrame = acousticFeatureValuePerFrame
        self.frameDuration = frameDuration
    }
}
