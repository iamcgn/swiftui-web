// Prompts and instructions: text for the model, built from strings and the app's own values with
// result builders, as `LanguageModelSession` takes them.
import WebFoundation

/// A type that can be written into a prompt.
public protocol PromptRepresentable {
    /// The value as a prompt.
    @PromptBuilder var promptRepresentation: Prompt { get }
}

/// A type that can be written into instructions.
public protocol InstructionsRepresentable {
    /// The value as instructions.
    @InstructionsBuilder var instructionsRepresentation: Instructions { get }
}

/// What the app asks the model.
public struct Prompt: Sendable, PromptRepresentable {
    let parts: [String]

    init(_parts: [String]) { parts = _parts }
    init(_text: String) { parts = [_text] }

    /// The prompt `content` makes.
    public init(_ content: some PromptRepresentable) { self = content.promptRepresentation }

    /// The prompt the builder makes.
    public init(@PromptBuilder _ content: () throws -> Prompt) rethrows { self = try content() }

    public var promptRepresentation: Prompt { self }

    /// The prompt's text, its parts on their own lines.
    var text: String { parts.joined(separator: "\n") }
}

/// What the model is told to do before any prompt: its role, its rules and its style.
public struct Instructions: Sendable, InstructionsRepresentable {
    let parts: [String]

    init(_parts: [String]) { parts = _parts }
    init(_text: String) { parts = [_text] }

    /// The instructions `content` makes.
    public init(_ content: some InstructionsRepresentable) { self = content.instructionsRepresentation }

    /// The instructions the builder makes.
    public init(@InstructionsBuilder _ content: () throws -> Instructions) rethrows { self = try content() }

    public var instructionsRepresentation: Instructions { self }

    /// The instructions' text, their parts on their own lines.
    var text: String { parts.joined(separator: "\n") }
}

extension String {
    /// The string itself, as a prompt.
    public var promptRepresentation: Prompt { Prompt(_text: self) }
    /// The string itself, as instructions.
    public var instructionsRepresentation: Instructions { Instructions(_text: self) }
}

/// Builds a prompt from strings and other representable values, one per line.
@resultBuilder
public struct PromptBuilder {
    public static func buildExpression<P: PromptRepresentable>(_ expression: P) -> Prompt { expression.promptRepresentation }
    public static func buildExpression(_ expression: Prompt) -> Prompt { expression }
    public static func buildBlock(_ components: Prompt...) -> Prompt { Prompt(_parts: components.flatMap(\.parts)) }
    public static func buildArray(_ components: [Prompt]) -> Prompt { Prompt(_parts: components.flatMap(\.parts)) }
    public static func buildEither(first component: Prompt) -> Prompt { component }
    public static func buildEither(second component: Prompt) -> Prompt { component }
    public static func buildOptional(_ component: Prompt?) -> Prompt { component ?? Prompt(_parts: []) }
    public static func buildLimitedAvailability(_ prompt: Prompt) -> Prompt { prompt }
}

/// Builds instructions from strings and other representable values, one per line.
@resultBuilder
public struct InstructionsBuilder {
    public static func buildExpression<I: InstructionsRepresentable>(_ expression: I) -> Instructions { expression.instructionsRepresentation }
    public static func buildExpression(_ expression: Instructions) -> Instructions { expression }
    public static func buildBlock(_ components: Instructions...) -> Instructions { Instructions(_parts: components.flatMap(\.parts)) }
    public static func buildArray(_ components: [Instructions]) -> Instructions { Instructions(_parts: components.flatMap(\.parts)) }
    public static func buildEither(first component: Instructions) -> Instructions { component }
    public static func buildEither(second component: Instructions) -> Instructions { component }
    public static func buildOptional(_ component: Instructions?) -> Instructions { component ?? Instructions(_parts: []) }
    public static func buildLimitedAvailability(_ instructions: Instructions) -> Instructions { instructions }
}
