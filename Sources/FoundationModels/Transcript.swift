// A session's transcript: its instructions, prompts, tool calls and their output, and responses,
// each made of text and structured segments. An app saves one and starts a session from it.
import WebFoundation

/// The entries of a conversation with the model, in order.
public struct Transcript: Sendable, Equatable, RandomAccessCollection {
    nonisolated(unsafe) private static var nextID = 0
    @usableFromInline static func makeID() -> String {
        nextID &+= 1
        return "transcript-\(nextID)"
    }

    private var entries: [Entry]

    /// A transcript of `entries`.
    public init(entries: some Sequence<Entry> = []) { self.entries = Array(entries) }

    public var startIndex: Int { entries.startIndex }
    public var endIndex: Int { entries.endIndex }
    public subscript(position: Int) -> Entry { entries[position] }

    /// One entry.
    public enum Entry: Sendable, Identifiable, Equatable, CustomStringConvertible {
        case instructions(Instructions)
        case prompt(Prompt)
        case toolCalls(ToolCalls)
        case toolOutput(ToolOutput)
        case response(Response)

        public var id: String {
            switch self {
            case .instructions(let entry): return entry.id
            case .prompt(let entry): return entry.id
            case .toolCalls(let entry): return entry.id
            case .toolOutput(let entry): return entry.id
            case .response(let entry): return entry.id
            }
        }

        public var description: String {
            switch self {
            case .instructions(let entry): return "Instructions: " + Segment.joinedText(entry.segments)
            case .prompt(let entry): return "Prompt: " + Segment.joinedText(entry.segments)
            case .toolCalls(let entry): return "Tool calls: " + entry.map(\.toolName).joined(separator: ", ")
            case .toolOutput(let entry): return "Tool output (\(entry.toolName)): " + Segment.joinedText(entry.segments)
            case .response(let entry): return "Response: " + Segment.joinedText(entry.segments)
            }
        }
    }

    /// Part of an entry: text, or generated content.
    public enum Segment: Sendable, Identifiable, Equatable, CustomStringConvertible {
        case text(TextSegment)
        case structure(StructuredSegment)

        public var id: String {
            switch self {
            case .text(let segment): return segment.id
            case .structure(let segment): return segment.id
            }
        }

        public var description: String {
            switch self {
            case .text(let segment): return segment.content
            case .structure(let segment): return segment.content.jsonString
            }
        }

        static func joinedText(_ segments: [Segment]) -> String { segments.map(\.description).joined(separator: "\n") }
    }

    /// Text in an entry.
    public struct TextSegment: Sendable, Identifiable, Equatable {
        public var id: String
        public var content: String
        public init(id: String = Transcript.makeID(), content: String) {
            self.id = id
            self.content = content
        }
    }

    /// Generated content in an entry, and what produced it.
    public struct StructuredSegment: Sendable, Identifiable, Equatable {
        public var id: String
        public var source: String
        public var content: GeneratedContent
        public init(id: String = Transcript.makeID(), source: String, content: GeneratedContent) {
            self.id = id
            self.source = source
            self.content = content
        }
    }

    /// The session's instructions, and the tools it offered.
    public struct Instructions: Sendable, Identifiable, Equatable {
        public var id: String
        public var segments: [Segment]
        public var toolDefinitions: [ToolDefinition]
        public init(id: String = Transcript.makeID(), segments: [Segment], toolDefinitions: [ToolDefinition]) {
            self.id = id
            self.segments = segments
            self.toolDefinitions = toolDefinitions
        }
    }

    /// A prompt, with its options and the format asked for.
    public struct Prompt: Sendable, Identifiable, Equatable {
        public var id: String
        public var segments: [Segment]
        public var options: GenerationOptions
        public var responseFormat: ResponseFormat?
        public init(id: String = Transcript.makeID(), segments: [Segment], options: GenerationOptions = GenerationOptions(),
                    responseFormat: ResponseFormat? = nil) {
            self.id = id
            self.segments = segments
            self.options = options
            self.responseFormat = responseFormat
        }
    }

    /// The model's answer.
    public struct Response: Sendable, Identifiable, Equatable {
        public var id: String
        public var assetIDs: [String]
        public var segments: [Segment]
        public init(id: String = Transcript.makeID(), assetIDs: [String], segments: [Segment]) {
            self.id = id
            self.assetIDs = assetIDs
            self.segments = segments
        }
    }

    /// The tools the model called at one point.
    public struct ToolCalls: Sendable, Identifiable, Equatable, RandomAccessCollection {
        public var id: String
        private var calls: [ToolCall]
        public init<S: Sequence>(id: String = Transcript.makeID(), _ calls: S) where S.Element == ToolCall {
            self.id = id
            self.calls = Array(calls)
        }
        public var startIndex: Int { calls.startIndex }
        public var endIndex: Int { calls.endIndex }
        public subscript(position: Int) -> ToolCall { calls[position] }
    }

    /// One call of a tool, with its arguments.
    public struct ToolCall: Sendable, Identifiable, Equatable {
        public var id: String
        public var toolName: String
        public var arguments: GeneratedContent
        public init(id: String, toolName: String, arguments: GeneratedContent) {
            self.id = id
            self.toolName = toolName
            self.arguments = arguments
        }
    }

    /// What a tool handed back.
    public struct ToolOutput: Sendable, Identifiable, Equatable {
        public var id: String
        public var toolName: String
        public var segments: [Segment]
        public init(id: String, toolName: String, segments: [Segment]) {
            self.id = id
            self.toolName = toolName
            self.segments = segments
        }
    }

    /// A tool as the session described it to the model.
    public struct ToolDefinition: Sendable, Equatable {
        public var name: String
        public var description: String
        let parameters: GenerationSchema
        public init(name: String, description: String, parameters: GenerationSchema) {
            self.name = name
            self.description = description
            self.parameters = parameters
        }
        public init(tool: some Tool) {
            self.init(name: tool.name, description: tool.description, parameters: tool.parameters)
        }
    }

    /// The format a prompt asked the response to take.
    public struct ResponseFormat: Sendable, Equatable {
        public var name: String
        let schema: GenerationSchema
        public init(type: any Generable.Type) {
            name = GenerationSchema.name(of: type)
            schema = type.generationSchema
        }
        public init(schema: GenerationSchema) {
            if case .object(let name, _, _) = schema.root { self.name = name } else { name = "" }
            self.schema = schema
        }
    }
}
