// Generated content: the structured value a model produces (null, a Boolean, a number, a string,
// an array or an object with ordered keys), its JSON form, and the protocols that turn the app's
// own types into it and back. `@Generable` writes those conformances for a struct or an enum.
import WebFoundation

/// The identity of one generated value, kept while it streams in.
public struct GenerationID: Sendable, Hashable {
    let value: Int
    nonisolated(unsafe) private static var next = 0

    /// A new identity.
    public init() {
        Self.next &+= 1
        value = Self.next
    }
}

/// A type that can be made from generated content.
public protocol ConvertibleFromGeneratedContent {
    /// Makes the value from `content`, or throws when the content has another shape.
    init(_ content: GeneratedContent) throws
}

/// A type that can be turned into generated content, and so into a prompt or instructions.
public protocol ConvertibleToGeneratedContent: InstructionsRepresentable, PromptRepresentable {
    /// The value as generated content.
    var generatedContent: GeneratedContent { get }
}

extension ConvertibleToGeneratedContent {
    /// The value's JSON, as a prompt.
    public var promptRepresentation: Prompt { Prompt(_text: generatedContent.jsonString) }
    /// The value's JSON, as instructions.
    public var instructionsRepresentation: Instructions { Instructions(_text: generatedContent.jsonString) }
}

/// A type a model can generate: it describes its shape with a schema, and is made from (and
/// turned into) generated content. `PartiallyGenerated` is what a stream yields before the value
/// is complete; `@Generable` makes one with every property optional.
public protocol Generable: ConvertibleFromGeneratedContent, ConvertibleToGeneratedContent {
    /// The value while it is being generated.
    associatedtype PartiallyGenerated: ConvertibleFromGeneratedContent = Self
    /// The shape the model is asked to follow.
    static var generationSchema: GenerationSchema { get }
}

extension Generable {
    /// The value as a partially generated one (all of it present).
    public func asPartiallyGenerated() -> PartiallyGenerated {
        // The value's own content always makes its partial form.
        try! PartiallyGenerated(generatedContent)
    }
}

/// `T.PartiallyGenerated`, which `@Generable` names for each property.
public typealias _PartiallyGenerated<T: Generable> = T.PartiallyGenerated

/// A value a model generated, or one made to stand for it.
public struct GeneratedContent: Sendable, Equatable, Generable, CustomDebugStringConvertible {
    /// The shape of the value.
    public enum Kind: Sendable, Equatable {
        case null
        case bool(Bool)
        case number(Double)
        case string(String)
        case array([GeneratedContent])
        /// An object: its properties, and the order its keys were written in.
        case structure(properties: [String: GeneratedContent], orderedKeys: [String])
    }

    /// The value's shape.
    public var kind: Kind
    /// The value's identity while it streams, if it has one.
    public var id: GenerationID?
    /// Whether the value is complete (generated content made here always is).
    public var isComplete: Bool { true }

    /// Content of `kind`.
    public init(kind: Kind, id: GenerationID? = nil) {
        self.kind = kind
        self.id = id
    }

    /// The content of `value`.
    public init(_ value: some ConvertibleToGeneratedContent) {
        self = value.generatedContent
    }

    /// The content of `value`, with `id`.
    public init(_ value: some ConvertibleToGeneratedContent, id: GenerationID) {
        self = value.generatedContent
        self.id = id
    }

    /// An object with `properties`, in their order.
    public init(properties: KeyValuePairs<String, any ConvertibleToGeneratedContent>, id: GenerationID? = nil) {
        var values: [String: GeneratedContent] = [:]
        var keys: [String] = []
        for (key, value) in properties {
            if values[key] == nil { keys.append(key) }
            values[key] = value.generatedContent
        }
        self.init(kind: .structure(properties: values, orderedKeys: keys), id: id)
    }

    /// An array of `elements`.
    public init<S: Sequence>(elements: S, id: GenerationID? = nil) where S.Element == any ConvertibleToGeneratedContent {
        self.init(kind: .array(elements.map { $0.generatedContent }), id: id)
    }

    /// The content `json` describes.
    public init(json: String) throws {
        var parser = _JSONReader(Array(json.utf8))
        self = try parser.document()
    }

    /// Content made from content: itself.
    public init(_ content: GeneratedContent) { self = content }

    public var generatedContent: GeneratedContent { self }

    /// Any value at all.
    public static var generationSchema: GenerationSchema { GenerationSchema(_root: .any) }

    /// The content as JSON, objects keeping their keys' order.
    public var jsonString: String {
        var out = ""
        write(to: &out)
        return out
    }

    public var debugDescription: String { jsonString }

    public static func == (lhs: GeneratedContent, rhs: GeneratedContent) -> Bool { lhs.kind == rhs.kind }

    /// The content as a value of `type`.
    public func value<Value: ConvertibleFromGeneratedContent>(_ type: Value.Type = Value.self) throws -> Value {
        try Value(self)
    }

    /// The property `property` as a value of `type`; throws when it is missing.
    public func value<Value: ConvertibleFromGeneratedContent>(_ type: Value.Type = Value.self, forProperty property: String) throws -> Value {
        guard let content = try properties()[property] else {
            throw _decodingFailure("the content has no property '\(property)'")
        }
        return try Value(content)
    }

    /// The property `property` as a value of `type`, or nil when it is missing or null.
    public func value<Value: ConvertibleFromGeneratedContent>(_ type: Value?.Type = Value?.self, forProperty property: String) throws -> Value? {
        guard let content = try properties()[property] else { return nil }
        if case .null = content.kind { return nil }
        return try Value(content)
    }

    /// The object's properties; throws for content that isn't an object.
    public func properties() throws -> [String: GeneratedContent] {
        guard case .structure(let properties, _) = kind else { throw _decodingFailure("the content isn't an object") }
        return properties
    }

    /// The array's elements; throws for content that isn't an array.
    public func elements() throws -> [GeneratedContent] {
        guard case .array(let elements) = kind else { throw _decodingFailure("the content isn't an array") }
        return elements
    }

    private func write(to out: inout String) {
        switch kind {
        case .null: out += "null"
        case .bool(let value): out += value ? "true" : "false"
        case .number(let value): out += Self.format(value)
        case .string(let value): Self.writeString(value, to: &out)
        case .array(let elements):
            out += "["
            for (index, element) in elements.enumerated() {
                if index > 0 { out += ", " }
                element.write(to: &out)
            }
            out += "]"
        case .structure(let properties, let keys):
            out += "{"
            var first = true
            for key in keys {
                guard let value = properties[key] else { continue }
                if !first { out += ", " }
                first = false
                Self.writeString(key, to: &out)
                out += ": "
                value.write(to: &out)
            }
            out += "}"
        }
    }

    static func format(_ value: Double) -> String {
        if value.isFinite, value == value.rounded(), abs(value) < 1e15 { return String(Int64(value)) }
        return value.isFinite ? String(value) : "null"
    }

    static func writeString(_ value: String, to out: inout String) {
        out += "\""
        for scalar in value.unicodeScalars {
            switch scalar {
            case "\"": out += "\\\""
            case "\\": out += "\\\\"
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            case "\t": out += "\\t"
            default:
                if scalar.value < 0x20 {
                    let hex = String(scalar.value, radix: 16)
                    out += "\\u" + String(repeating: "0", count: 4 - hex.count) + hex
                } else {
                    out.unicodeScalars.append(scalar)
                }
            }
        }
        out += "\""
    }
}

func _decodingFailure(_ message: String) -> LanguageModelSession.GenerationError {
    .decodingFailure(.init(debugDescription: message))
}

/// The error `@Generable`'s init throws for content of another shape.
public func _generableDecodingFailure(_ message: String) -> LanguageModelSession.GenerationError { _decodingFailure(message) }

/// A small JSON reader for `GeneratedContent(json:)`.
struct _JSONReader {
    private let bytes: [UInt8]
    private var index = 0

    init(_ bytes: [UInt8]) { self.bytes = bytes }

    mutating func document() throws -> GeneratedContent {
        let value = try readValue()
        skipSpace()
        guard index == bytes.count else { throw _decodingFailure("unexpected text after the JSON value") }
        return value
    }

    private mutating func skipSpace() {
        while index < bytes.count, bytes[index] == 0x20 || bytes[index] == 0x0A || bytes[index] == 0x0D || bytes[index] == 0x09 {
            index += 1
        }
    }

    private mutating func expect(_ word: String) throws {
        for byte in word.utf8 {
            guard index < bytes.count, bytes[index] == byte else { throw _decodingFailure("malformed JSON") }
            index += 1
        }
    }

    private mutating func readValue() throws -> GeneratedContent {
        skipSpace()
        guard index < bytes.count else { throw _decodingFailure("the JSON ends early") }
        switch bytes[index] {
        case UInt8(ascii: "n"): try expect("null"); return GeneratedContent(kind: .null)
        case UInt8(ascii: "t"): try expect("true"); return GeneratedContent(kind: .bool(true))
        case UInt8(ascii: "f"): try expect("false"); return GeneratedContent(kind: .bool(false))
        case UInt8(ascii: "\""): return GeneratedContent(kind: .string(try readString()))
        case UInt8(ascii: "["):
            index += 1
            var elements: [GeneratedContent] = []
            skipSpace()
            if index < bytes.count, bytes[index] == UInt8(ascii: "]") { index += 1; return GeneratedContent(kind: .array(elements)) }
            while true {
                elements.append(try readValue())
                skipSpace()
                guard index < bytes.count else { throw _decodingFailure("the JSON ends early") }
                if bytes[index] == UInt8(ascii: ",") { index += 1; continue }
                if bytes[index] == UInt8(ascii: "]") { index += 1; return GeneratedContent(kind: .array(elements)) }
                throw _decodingFailure("malformed JSON array")
            }
        case UInt8(ascii: "{"):
            index += 1
            var properties: [String: GeneratedContent] = [:]
            var keys: [String] = []
            skipSpace()
            if index < bytes.count, bytes[index] == UInt8(ascii: "}") {
                index += 1
                return GeneratedContent(kind: .structure(properties: properties, orderedKeys: keys))
            }
            while true {
                skipSpace()
                guard index < bytes.count, bytes[index] == UInt8(ascii: "\"") else { throw _decodingFailure("malformed JSON object") }
                let key = try readString()
                skipSpace()
                try expect(":")
                let value = try readValue()
                if properties[key] == nil { keys.append(key) }
                properties[key] = value
                skipSpace()
                guard index < bytes.count else { throw _decodingFailure("the JSON ends early") }
                if bytes[index] == UInt8(ascii: ",") { index += 1; continue }
                if bytes[index] == UInt8(ascii: "}") {
                    index += 1
                    return GeneratedContent(kind: .structure(properties: properties, orderedKeys: keys))
                }
                throw _decodingFailure("malformed JSON object")
            }
        default:
            return GeneratedContent(kind: .number(try readNumber()))
        }
    }

    private mutating func readNumber() throws -> Double {
        let start = index
        while index < bytes.count {
            let byte = bytes[index]
            let isNumberByte = (byte >= UInt8(ascii: "0") && byte <= UInt8(ascii: "9")) || byte == UInt8(ascii: "-")
                || byte == UInt8(ascii: "+") || byte == UInt8(ascii: ".") || byte == UInt8(ascii: "e") || byte == UInt8(ascii: "E")
            guard isNumberByte else { break }
            index += 1
        }
        guard index > start, let value = Double(String(decoding: bytes[start..<index], as: UTF8.self)) else {
            throw _decodingFailure("malformed JSON number")
        }
        return value
    }

    private static func isHexDigit(_ byte: UInt8) -> Bool {
        (byte >= UInt8(ascii: "0") && byte <= UInt8(ascii: "9")) || (byte >= UInt8(ascii: "a") && byte <= UInt8(ascii: "f"))
            || (byte >= UInt8(ascii: "A") && byte <= UInt8(ascii: "F"))
    }

    private mutating func readString() throws -> String {
        index += 1  // the opening quote
        var scalars = String.UnicodeScalarView()
        var pendingHigh: UInt32?
        while index < bytes.count {
            let byte = bytes[index]
            if byte == UInt8(ascii: "\"") {
                if pendingHigh != nil { throw _decodingFailure("the JSON string has an unpaired surrogate") }
                index += 1
                return String(scalars)
            }
            if byte == UInt8(ascii: "\\") {
                index += 1
                guard index < bytes.count else { break }
                let escape = bytes[index]
                index += 1
                if escape != UInt8(ascii: "u"), pendingHigh != nil { throw _decodingFailure("the JSON string has an unpaired surrogate") }
                switch escape {
                case UInt8(ascii: "n"): scalars.append("\n")
                case UInt8(ascii: "t"): scalars.append("\t")
                case UInt8(ascii: "r"): scalars.append("\r")
                case UInt8(ascii: "b"): scalars.append("\u{08}")
                case UInt8(ascii: "f"): scalars.append("\u{0C}")
                case UInt8(ascii: "u"):
                    guard index + 4 <= bytes.count, bytes[index..<index + 4].allSatisfy(Self.isHexDigit),
                          let code = UInt32(String(decoding: bytes[index..<index + 4], as: UTF8.self), radix: 16) else {
                        throw _decodingFailure("malformed JSON escape")
                    }
                    index += 4
                    if code >= 0xD800, code < 0xDC00 {
                        if pendingHigh != nil { throw _decodingFailure("the JSON string has an unpaired surrogate") }
                        pendingHigh = code
                    } else if code >= 0xDC00, code < 0xE000 {
                        guard let high = pendingHigh,
                              let scalar = Unicode.Scalar(0x10000 + ((high - 0xD800) << 10) + (code - 0xDC00)) else {
                            throw _decodingFailure("the JSON string has an unpaired surrogate")
                        }
                        pendingHigh = nil
                        scalars.append(scalar)
                    } else {
                        if pendingHigh != nil { throw _decodingFailure("the JSON string has an unpaired surrogate") }
                        guard let scalar = Unicode.Scalar(code) else { throw _decodingFailure("malformed JSON escape") }
                        scalars.append(scalar)
                    }
                case UInt8(ascii: "\""), UInt8(ascii: "\\"), UInt8(ascii: "/"): scalars.append(Unicode.Scalar(escape))
                default: throw _decodingFailure("the JSON string has an unknown escape")
                }
                continue
            }
            if pendingHigh != nil { throw _decodingFailure("the JSON string has an unpaired surrogate") }
            // A run of plain bytes, decoded as UTF-8; control characters must be escaped.
            let start = index
            while index < bytes.count, bytes[index] != UInt8(ascii: "\""), bytes[index] != UInt8(ascii: "\\") {
                if bytes[index] < 0x20 { throw _decodingFailure("the JSON string has an unescaped control character") }
                index += 1
            }
            scalars.append(contentsOf: String(decoding: bytes[start..<index], as: UTF8.self).unicodeScalars)
        }
        throw _decodingFailure("the JSON string isn't closed")
    }
}

// MARK: - The standard types

extension String: Generable {
    public init(_ content: GeneratedContent) throws {
        guard case .string(let value) = content.kind else { throw _decodingFailure("the content isn't a string") }
        self = value
    }
    public var generatedContent: GeneratedContent { GeneratedContent(kind: .string(self)) }
    public static var generationSchema: GenerationSchema { GenerationSchema(_root: .string) }
}

extension Bool: Generable {
    public init(_ content: GeneratedContent) throws {
        guard case .bool(let value) = content.kind else { throw _decodingFailure("the content isn't a Boolean") }
        self = value
    }
    public var generatedContent: GeneratedContent { GeneratedContent(kind: .bool(self)) }
    public static var generationSchema: GenerationSchema { GenerationSchema(_root: .boolean) }
}

extension Int: Generable {
    public init(_ content: GeneratedContent) throws {
        guard case .number(let value) = content.kind, value == value.rounded(), let integer = Int(exactly: value) else {
            throw _decodingFailure("the content isn't an integer")
        }
        self = integer
    }
    public var generatedContent: GeneratedContent { GeneratedContent(kind: .number(Double(self))) }
    public static var generationSchema: GenerationSchema { GenerationSchema(_root: .integer) }
}

extension Double: Generable {
    public init(_ content: GeneratedContent) throws {
        guard case .number(let value) = content.kind else { throw _decodingFailure("the content isn't a number") }
        self = value
    }
    public var generatedContent: GeneratedContent { GeneratedContent(kind: .number(self)) }
    public static var generationSchema: GenerationSchema { GenerationSchema(_root: .number) }
}

extension Float: Generable {
    public init(_ content: GeneratedContent) throws {
        guard case .number(let value) = content.kind else { throw _decodingFailure("the content isn't a number") }
        self = Float(value)
    }
    public var generatedContent: GeneratedContent { GeneratedContent(kind: .number(Double(self))) }
    public static var generationSchema: GenerationSchema { GenerationSchema(_root: .number) }
}

extension Array: InstructionsRepresentable, PromptRepresentable, ConvertibleToGeneratedContent where Element: ConvertibleToGeneratedContent {
    public var generatedContent: GeneratedContent { GeneratedContent(kind: .array(map { $0.generatedContent })) }
}

extension Array: ConvertibleFromGeneratedContent where Element: ConvertibleFromGeneratedContent {
    public init(_ content: GeneratedContent) throws {
        self = try content.elements().map { try Element($0) }
    }
}

extension Array: Generable where Element: Generable {
    public typealias PartiallyGenerated = [Element.PartiallyGenerated]
    public static var generationSchema: GenerationSchema {
        GenerationSchema(_root: .array(Element.generationSchema.root, minimum: nil, maximum: nil))
    }
}

extension Optional: InstructionsRepresentable, PromptRepresentable, ConvertibleToGeneratedContent where Wrapped: ConvertibleToGeneratedContent {
    public var generatedContent: GeneratedContent { self?.generatedContent ?? GeneratedContent(kind: .null) }
}
