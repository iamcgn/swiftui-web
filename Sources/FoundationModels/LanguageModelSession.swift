// A session with the language model: its instructions, tools and transcript, and the calls that
// ask it for text, for a generable type or for content of a schema, at once or streamed. With no
// model in a browser every call fails with `GenerationError.assetsUnavailable`, and a stream
// throws that on its first step, so an app's error handling runs as it does on a device whose
// model isn't ready. The transcript keeps the session's instructions. The calls to the model are
// stubs only in a browser and the desktop app, which can't reach Apple's on-device model: each
// warns once in the console (`_WebStub`) and fails as above.
import WebFoundation

/// Settings for one request.
public struct GenerationOptions: Sendable, Equatable {
    /// How the next token is picked.
    public struct SamplingMode: Sendable, Equatable {
        enum Mode: Sendable, Equatable {
            case greedy
            case top(Int, seed: UInt64?)
            case threshold(Double, seed: UInt64?)
        }
        let mode: Mode
        /// Always the likeliest token.
        public static var greedy: SamplingMode { SamplingMode(mode: .greedy) }
        /// A random pick among the `k` likeliest tokens.
        public static func random(top k: Int, seed: UInt64? = nil) -> SamplingMode { SamplingMode(mode: .top(k, seed: seed)) }
        /// A random pick among the likeliest tokens whose probabilities add up to `probabilityThreshold`.
        public static func random(probabilityThreshold: Double, seed: UInt64? = nil) -> SamplingMode {
            SamplingMode(mode: .threshold(probabilityThreshold, seed: seed))
        }
    }

    /// How tokens are picked; nil for the model's default.
    public var sampling: SamplingMode?
    /// How varied the output is, from 0; nil for the model's default.
    public var temperature: Double?
    /// The most tokens a response may have; nil for no limit.
    public var maximumResponseTokens: Int?

    public init(sampling: SamplingMode? = nil, temperature: Double? = nil, maximumResponseTokens: Int? = nil) {
        self.sampling = sampling
        self.temperature = temperature
        self.maximumResponseTokens = maximumResponseTokens
    }
}

/// A tool the model can call while it answers: its name, what it does, its arguments' schema,
/// and the call itself.
public protocol Tool<Arguments, Output>: Sendable {
    /// The arguments the model passes.
    associatedtype Arguments: ConvertibleFromGeneratedContent
    /// What the tool hands back to the model.
    associatedtype Output: PromptRepresentable
    /// The tool's name, as the model sees it.
    var name: String { get }
    /// What the tool does, in plain words, for the model.
    var description: String { get }
    /// The shape of the arguments.
    var parameters: GenerationSchema { get }
    /// Whether the session puts the arguments' schema in its instructions.
    var includesSchemaInInstructions: Bool { get }
    /// Runs the tool.
    func call(arguments: Arguments) async throws -> Output
}

extension Tool {
    public var name: String { String(describing: Self.self) }
    public var includesSchemaInInstructions: Bool { true }
}

extension Tool where Arguments: Generable {
    public var parameters: GenerationSchema { Arguments.generationSchema }
}

/// The error a tool threw while the model called it.
public struct ToolCallError: Error, LocalizedError {
    /// The tool that threw.
    public var tool: any Tool
    /// What it threw.
    public var underlyingError: any Error

    public init(tool: any Tool, underlyingError: any Error) {
        self.tool = tool
        self.underlyingError = underlyingError
    }

    public var errorDescription: String? { "The tool \(tool.name) failed: \(underlyingError)" }
}

/// A conversation with the language model.
public final class LanguageModelSession: Sendable {
    /// The model this session uses.
    let model: SystemLanguageModel
    /// The tools the model may call.
    public let tools: [any Tool]
    private let initialTranscript: Transcript

    /// Everything said so far: the instructions, then each prompt and response.
    public var transcript: Transcript { initialTranscript }

    /// Whether a response is being generated: never here, as none can start.
    public var isResponding: Bool { false }

    /// A session with `instructions` given as text.
    public convenience init(model: SystemLanguageModel = .default, tools: [any Tool] = [], instructions: String? = nil) {
        self.init(model: model, tools: tools, instructions: instructions.map { Instructions(_text: $0) })
    }

    /// A session with the instructions the builder makes.
    public convenience init(model: SystemLanguageModel = .default, tools: [any Tool] = [],
                            @InstructionsBuilder instructions: () throws -> Instructions) rethrows {
        self.init(model: model, tools: tools, instructions: try instructions())
    }

    /// A session with `instructions`.
    @_disfavoredOverload
    public init(model: SystemLanguageModel = .default, tools: [any Tool] = [], instructions: Instructions? = nil) {
        self.model = model
        self.tools = tools
        var entries: [Transcript.Entry] = []
        if let instructions {
            entries.append(.instructions(Transcript.Instructions(segments: [.text(Transcript.TextSegment(content: instructions.text))],
                                                                 toolDefinitions: tools.map { Transcript.ToolDefinition(tool: $0) })))
        }
        initialTranscript = Transcript(entries: entries)
    }

    /// A session that carries on from `transcript`.
    public init(model: SystemLanguageModel = .default, tools: [any Tool] = [], transcript: Transcript) {
        self.model = model
        self.tools = tools
        initialTranscript = transcript
    }

    /// Loads the model ahead of the first request: nothing to load here.
    public func prewarm(promptPrefix: Prompt? = nil) {
        // Stub only (SwiftUI Web): Apple's on-device language model runs only on a device with Apple Intelligence, which a page and the desktop app can't reach.
        _WebStub.used("LanguageModelSession.prewarm(promptPrefix:)", "nothing loads")
    }

    // MARK: Responses

    /// A response: the generated content as the asked-for type, and the transcript entries it added.
    public struct Response<Content> {
        public let content: Content
        public let rawContent: GeneratedContent
        public let transcriptEntries: ArraySlice<Transcript.Entry>
    }

    /// A response as it is generated: each step is a snapshot of the content so far.
    public struct ResponseStream<Content: Generable>: AsyncSequence, Sendable {
        /// The content so far.
        public struct Snapshot {
            public var content: Content.PartiallyGenerated
            public var rawContent: GeneratedContent
        }
        public typealias Element = Snapshot

        let error: GenerationError

        public struct AsyncIterator: AsyncIteratorProtocol {
            let error: GenerationError
            public mutating func next() async throws -> Snapshot? { throw error }
        }

        public func makeAsyncIterator() -> AsyncIterator { AsyncIterator(error: error) }

        /// The whole response, once it is complete.
        public func collect() async throws -> Response<Content> { throw error }
    }

    /// Why a request failed.
    public enum GenerationError: Error, LocalizedError {
        /// What went wrong, for debugging.
        public struct Context: Sendable {
            public let debugDescription: String
            public init(debugDescription: String) { self.debugDescription = debugDescription }
        }

        /// The model's refusal to answer.
        public struct Refusal: Sendable {
            public let transcriptEntries: [Transcript.Entry]
            public init(transcriptEntries: [Transcript.Entry]) { self.transcriptEntries = transcriptEntries }
        }

        case exceededContextWindowSize(Context)
        case assetsUnavailable(Context)
        case guardrailViolation(Context)
        case unsupportedGuide(Context)
        case unsupportedLanguageOrLocale(Context)
        case decodingFailure(Context)
        case rateLimited(Context)
        case concurrentRequests(Context)
        case refusal(Refusal, Context)

        public var errorDescription: String? {
            switch self {
            case .exceededContextWindowSize: return "The conversation is too long for the model."
            case .assetsUnavailable: return "The language model isn't available on this device."
            case .guardrailViolation: return "The request was blocked by the model's safety checks."
            case .unsupportedGuide: return "The model doesn't support one of the generation guides."
            case .unsupportedLanguageOrLocale: return "The model doesn't support this language."
            case .decodingFailure(let context): return context.debugDescription
            case .rateLimited: return "Too many requests were made."
            case .concurrentRequests: return "The session is already responding."
            case .refusal: return "The model declined to answer."
            }
        }

        public var failureReason: String? {
            switch self {
            case .exceededContextWindowSize(let context), .assetsUnavailable(let context), .guardrailViolation(let context),
                 .unsupportedGuide(let context), .unsupportedLanguageOrLocale(let context), .decodingFailure(let context),
                 .rateLimited(let context), .concurrentRequests(let context), .refusal(_, let context):
                return context.debugDescription
            }
        }
    }

    private var unavailable: GenerationError {
        .assetsUnavailable(.init(debugDescription: "There is no on-device language model in a web browser."))
    }

    // MARK: Text

    @discardableResult
    public func respond(to prompt: String, options: GenerationOptions = GenerationOptions()) async throws -> Response<String> {
        // Stub only (SwiftUI Web): Apple's on-device language model runs only on a device with Apple Intelligence, which a page and the desktop app can't reach.
        _WebStub.used("LanguageModelSession.respond(to:options:)", "it throws GenerationError.assetsUnavailable")
        throw unavailable
    }

    @discardableResult
    public func respond(to prompt: Prompt, options: GenerationOptions = GenerationOptions()) async throws -> Response<String> {
        // Stub only (SwiftUI Web): Apple's on-device language model runs only on a device with Apple Intelligence, which a page and the desktop app can't reach.
        _WebStub.used("LanguageModelSession.respond(to:options:)", "it throws GenerationError.assetsUnavailable")
        throw unavailable
    }

    @discardableResult
    public func respond(options: GenerationOptions = GenerationOptions(),
                        @PromptBuilder prompt: () throws -> Prompt) async throws -> Response<String> {
        // Stub only (SwiftUI Web): Apple's on-device language model runs only on a device with Apple Intelligence, which a page and the desktop app can't reach.
        _WebStub.used("LanguageModelSession.respond(options:prompt:)", "it throws GenerationError.assetsUnavailable")
        _ = try prompt()
        throw unavailable
    }

    // MARK: Generable types

    @_disfavoredOverload @discardableResult
    public func respond<Content: Generable>(to prompt: String, generating type: Content.Type = Content.self,
                                            includeSchemaInPrompt: Bool = true,
                                            options: GenerationOptions = GenerationOptions()) async throws -> Response<Content> {
        // Stub only (SwiftUI Web): Apple's on-device language model runs only on a device with Apple Intelligence, which a page and the desktop app can't reach.
        _WebStub.used("LanguageModelSession.respond(to:generating:includeSchemaInPrompt:options:)", "it throws GenerationError.assetsUnavailable")
        throw unavailable
    }

    @_disfavoredOverload @discardableResult
    public func respond<Content: Generable>(to prompt: Prompt, generating type: Content.Type = Content.self,
                                            includeSchemaInPrompt: Bool = true,
                                            options: GenerationOptions = GenerationOptions()) async throws -> Response<Content> {
        // Stub only (SwiftUI Web): Apple's on-device language model runs only on a device with Apple Intelligence, which a page and the desktop app can't reach.
        _WebStub.used("LanguageModelSession.respond(to:generating:includeSchemaInPrompt:options:)", "it throws GenerationError.assetsUnavailable")
        throw unavailable
    }

    @_disfavoredOverload @discardableResult
    public func respond<Content: Generable>(generating type: Content.Type = Content.self, includeSchemaInPrompt: Bool = true,
                                            options: GenerationOptions = GenerationOptions(),
                                            @PromptBuilder prompt: () throws -> Prompt) async throws -> Response<Content> {
        // Stub only (SwiftUI Web): Apple's on-device language model runs only on a device with Apple Intelligence, which a page and the desktop app can't reach.
        _WebStub.used("LanguageModelSession.respond(generating:includeSchemaInPrompt:options:prompt:)", "it throws GenerationError.assetsUnavailable")
        _ = try prompt()
        throw unavailable
    }

    // MARK: Schemas

    @discardableResult
    public func respond(to prompt: String, schema: GenerationSchema, includeSchemaInPrompt: Bool = true,
                        options: GenerationOptions = GenerationOptions()) async throws -> Response<GeneratedContent> {
        // Stub only (SwiftUI Web): Apple's on-device language model runs only on a device with Apple Intelligence, which a page and the desktop app can't reach.
        _WebStub.used("LanguageModelSession.respond(to:schema:includeSchemaInPrompt:options:)", "it throws GenerationError.assetsUnavailable")
        throw unavailable
    }

    @discardableResult
    public func respond(to prompt: Prompt, schema: GenerationSchema, includeSchemaInPrompt: Bool = true,
                        options: GenerationOptions = GenerationOptions()) async throws -> Response<GeneratedContent> {
        // Stub only (SwiftUI Web): Apple's on-device language model runs only on a device with Apple Intelligence, which a page and the desktop app can't reach.
        _WebStub.used("LanguageModelSession.respond(to:schema:includeSchemaInPrompt:options:)", "it throws GenerationError.assetsUnavailable")
        throw unavailable
    }

    @discardableResult
    public func respond(schema: GenerationSchema, includeSchemaInPrompt: Bool = true, options: GenerationOptions = GenerationOptions(),
                        @PromptBuilder prompt: () throws -> Prompt) async throws -> Response<GeneratedContent> {
        // Stub only (SwiftUI Web): Apple's on-device language model runs only on a device with Apple Intelligence, which a page and the desktop app can't reach.
        _WebStub.used("LanguageModelSession.respond(schema:includeSchemaInPrompt:options:prompt:)", "it throws GenerationError.assetsUnavailable")
        _ = try prompt()
        throw unavailable
    }

    // MARK: Streams

    public func streamResponse(to prompt: String, options: GenerationOptions = GenerationOptions()) -> ResponseStream<String> {
        // Stub only (SwiftUI Web): Apple's on-device language model runs only on a device with Apple Intelligence, which a page and the desktop app can't reach.
        _WebStub.used("LanguageModelSession.streamResponse(to:options:)", "the stream throws GenerationError.assetsUnavailable on its first step")
        return ResponseStream(error: unavailable)
    }

    public func streamResponse(to prompt: Prompt, options: GenerationOptions = GenerationOptions()) -> ResponseStream<String> {
        // Stub only (SwiftUI Web): Apple's on-device language model runs only on a device with Apple Intelligence, which a page and the desktop app can't reach.
        _WebStub.used("LanguageModelSession.streamResponse(to:options:)", "the stream throws GenerationError.assetsUnavailable on its first step")
        return ResponseStream(error: unavailable)
    }

    public func streamResponse(options: GenerationOptions = GenerationOptions(),
                               @PromptBuilder prompt: () throws -> Prompt) rethrows -> ResponseStream<String> {
        // Stub only (SwiftUI Web): Apple's on-device language model runs only on a device with Apple Intelligence, which a page and the desktop app can't reach.
        _WebStub.used("LanguageModelSession.streamResponse(options:prompt:)", "the stream throws GenerationError.assetsUnavailable on its first step")
        _ = try prompt()
        return ResponseStream(error: unavailable)
    }

    @_disfavoredOverload
    public func streamResponse<Content: Generable>(to prompt: String, generating type: Content.Type = Content.self,
                                                   includeSchemaInPrompt: Bool = true,
                                                   options: GenerationOptions = GenerationOptions()) -> ResponseStream<Content> {
        // Stub only (SwiftUI Web): Apple's on-device language model runs only on a device with Apple Intelligence, which a page and the desktop app can't reach.
        _WebStub.used("LanguageModelSession.streamResponse(to:generating:includeSchemaInPrompt:options:)", "the stream throws GenerationError.assetsUnavailable on its first step")
        return ResponseStream(error: unavailable)
    }

    @_disfavoredOverload
    public func streamResponse<Content: Generable>(to prompt: Prompt, generating type: Content.Type = Content.self,
                                                   includeSchemaInPrompt: Bool = true,
                                                   options: GenerationOptions = GenerationOptions()) -> ResponseStream<Content> {
        // Stub only (SwiftUI Web): Apple's on-device language model runs only on a device with Apple Intelligence, which a page and the desktop app can't reach.
        _WebStub.used("LanguageModelSession.streamResponse(to:generating:includeSchemaInPrompt:options:)", "the stream throws GenerationError.assetsUnavailable on its first step")
        return ResponseStream(error: unavailable)
    }

    @_disfavoredOverload
    public func streamResponse<Content: Generable>(generating type: Content.Type = Content.self, includeSchemaInPrompt: Bool = true,
                                                   options: GenerationOptions = GenerationOptions(),
                                                   @PromptBuilder prompt: () throws -> Prompt) rethrows -> ResponseStream<Content> {
        // Stub only (SwiftUI Web): Apple's on-device language model runs only on a device with Apple Intelligence, which a page and the desktop app can't reach.
        _WebStub.used("LanguageModelSession.streamResponse(generating:includeSchemaInPrompt:options:prompt:)", "the stream throws GenerationError.assetsUnavailable on its first step")
        _ = try prompt()
        return ResponseStream(error: unavailable)
    }

    public func streamResponse(to prompt: String, schema: GenerationSchema, includeSchemaInPrompt: Bool = true,
                               options: GenerationOptions = GenerationOptions()) -> ResponseStream<GeneratedContent> {
        // Stub only (SwiftUI Web): Apple's on-device language model runs only on a device with Apple Intelligence, which a page and the desktop app can't reach.
        _WebStub.used("LanguageModelSession.streamResponse(to:schema:includeSchemaInPrompt:options:)", "the stream throws GenerationError.assetsUnavailable on its first step")
        return ResponseStream(error: unavailable)
    }

    public func streamResponse(to prompt: Prompt, schema: GenerationSchema, includeSchemaInPrompt: Bool = true,
                               options: GenerationOptions = GenerationOptions()) -> ResponseStream<GeneratedContent> {
        // Stub only (SwiftUI Web): Apple's on-device language model runs only on a device with Apple Intelligence, which a page and the desktop app can't reach.
        _WebStub.used("LanguageModelSession.streamResponse(to:schema:includeSchemaInPrompt:options:)", "the stream throws GenerationError.assetsUnavailable on its first step")
        return ResponseStream(error: unavailable)
    }
}

extension LanguageModelSession.Response: Sendable where Content: Sendable {}
extension LanguageModelSession.ResponseStream.Snapshot: Sendable where Content.PartiallyGenerated: Sendable {}
