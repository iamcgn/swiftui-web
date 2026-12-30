// `AttributedString(markdown:)`'s block structure on wasm: with the full syntax, headings,
// paragraphs, block quotes, ordered and unordered list items, fenced code blocks and thematic
// breaks become `presentationIntent` attributes, and the blocks' text runs on with no
// separator between them, as Foundation's does ("# Hi\n\nThere" is "HiThere" with a header
// intent on "Hi" and a paragraph intent on "There"). A paragraph's line breaks read as spaces.
// The inline-only syntax collapses runs of white space to one space; the whitespace-preserving
// one keeps the text as written. Tables are not read (their lines are paragraphs).
#if os(WASI)

/// A block's place in a document: its kind and its enclosing blocks, innermost first.
public struct PresentationIntent: Hashable, Codable, Sendable, CustomDebugStringConvertible {
    public enum Kind: Hashable, Codable, Sendable, CustomDebugStringConvertible {
        case paragraph
        case header(level: Int)
        case orderedList
        case unorderedList
        case listItem(ordinal: Int)
        case codeBlock(languageHint: String?)
        case blockQuote
        case thematicBreak
        case table(columns: [TableColumn])
        case tableHeaderRow
        case tableRow(rowIndex: Int)
        case tableCell(columnIndex: Int)

        public var debugDescription: String {
            switch self {
            case .paragraph: "paragraph"
            case .header(let level): "header \(level)"
            case .orderedList: "orderedList"
            case .unorderedList: "unorderedList"
            case .listItem(let ordinal): "listItem \(ordinal)"
            case .codeBlock(let hint): "codeBlock '\(hint ?? "")'"
            case .blockQuote: "blockQuote"
            case .thematicBreak: "thematicBreak"
            case .table: "table"
            case .tableHeaderRow: "tableHeaderRow"
            case .tableRow(let index): "tableRow \(index)"
            case .tableCell(let index): "tableCell \(index)"
            }
        }
    }

    public struct TableColumn: Hashable, Codable, Sendable {
        public enum Alignment: Int, Hashable, Codable, Sendable { case left, center, right }
        public var alignment: Alignment
        public init(alignment: Alignment) { self.alignment = alignment }
    }

    /// One block: its kind and a number that tells it from other blocks of the document.
    public struct IntentType: Hashable, Codable, Sendable, CustomDebugStringConvertible {
        public var kind: Kind
        public var identity: Int
        public init(kind: Kind, identity: Int) {
            self.kind = kind
            self.identity = identity
        }
        public var debugDescription: String { "\(kind.debugDescription) (id \(identity))" }
    }

    /// The blocks the text is in, innermost first.
    public var components: [IntentType]

    public init(types: [IntentType]) { components = types }

    /// A block of `kind` inside `parent`.
    public init(_ kind: Kind, identity: Int, parent: PresentationIntent? = nil) {
        components = [IntentType(kind: kind, identity: identity)] + (parent?.components ?? [])
    }

    /// How many lists and block quotes enclose the text.
    public var indentationLevel: Int {
        components.filter {
            switch $0.kind {
            case .orderedList, .unorderedList, .blockQuote: true
            default: false
            }
        }.count
    }

    /// The same blocks by kind, whatever their identities.
    public func isEquivalent(_ other: PresentationIntent) -> Bool { components.map(\.kind) == other.components.map(\.kind) }

    public var debugDescription: String { components.map(\.debugDescription).joined(separator: ", ") }
}

extension AttributeScopes.FoundationAttributes {
    /// The block a run of Markdown text belongs to.
    public enum PresentationIntentAttribute: AttributedStringKey {
        public typealias Value = PresentationIntent
        public static let name = "NSPresentationIntent"
    }
}

/// The blocks of a Markdown document, each with its text and its intent.
enum _MarkdownBlocks {
    struct Block {
        var text: String
        var intent: PresentationIntent
        /// Code keeps its text as written; other blocks are read as inline Markdown.
        var isCode = false
    }

    static func parse(_ markdown: String) -> [Block] {
        var blocks: [Block] = []
        var identity = 0
        func next() -> Int { identity += 1; return identity }
        let lines = markdown.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        var index = 0
        var paragraph: [String] = []
        var quote: PresentationIntent?
        // The list being read, with its intent and the next ordinal.
        var list: (intent: PresentationIntent, ordered: Bool, ordinal: Int)?

        func flushParagraph() {
            guard !paragraph.isEmpty else { return }
            let text = paragraph.map { $0.trimmingCharacters(in: .whitespaces) }.joined(separator: " ")
            blocks.append(Block(text: text, intent: PresentationIntent(.paragraph, identity: next(), parent: quote)))
            paragraph = []
        }

        while index < lines.count {
            let line = lines[index]
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            index += 1
            if trimmed.isEmpty {
                flushParagraph()
                quote = nil
                continue
            }
            if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
                flushParagraph()
                list = nil
                let fence = String(trimmed.prefix(3))
                let hint = trimmed.dropFirst(3).trimmingCharacters(in: .whitespaces)
                var code: [String] = []
                while index < lines.count, !lines[index].trimmingCharacters(in: .whitespaces).hasPrefix(fence) {
                    code.append(lines[index])
                    index += 1
                }
                index += 1
                blocks.append(Block(text: code.map { $0 + "\n" }.joined(),
                                    intent: PresentationIntent(.codeBlock(languageHint: hint.isEmpty ? nil : hint), identity: next(), parent: quote),
                                    isCode: true))
                continue
            }
            if let level = headerLevel(trimmed) {
                flushParagraph()
                list = nil
                let text = trimmed.drop { $0 == "#" }.trimmingCharacters(in: .whitespaces)
                blocks.append(Block(text: text, intent: PresentationIntent(.header(level: level), identity: next(), parent: quote)))
                continue
            }
            if isThematicBreak(trimmed) {
                flushParagraph()
                list = nil
                blocks.append(Block(text: "", intent: PresentationIntent(.thematicBreak, identity: next(), parent: quote)))
                continue
            }
            if trimmed.hasPrefix(">") {
                flushParagraph()
                list = nil
                if quote == nil { quote = PresentationIntent(.blockQuote, identity: next()) }
                let content = trimmed.dropFirst().trimmingCharacters(in: .whitespaces)
                if !content.isEmpty { paragraph.append(content) }
                continue
            }
            if let (ordered, ordinal, content) = listItem(trimmed) {
                flushParagraph()
                if list == nil || list?.ordered != ordered {
                    list = (PresentationIntent(ordered ? .orderedList : .unorderedList, identity: next(), parent: quote), ordered, ordered ? ordinal : 1)
                }
                let item = PresentationIntent(.listItem(ordinal: list!.ordinal), identity: next(), parent: list!.intent)
                list!.ordinal += 1
                blocks.append(Block(text: content, intent: PresentationIntent(.paragraph, identity: next(), parent: item)))
                continue
            }
            if list != nil, paragraph.isEmpty, line.first == " " || line.first == "\t", let last = blocks.indices.last {
                // An indented line goes on with the list item before it.
                blocks[last].text += " " + trimmed
                continue
            }
            list = nil
            paragraph.append(line)
        }
        flushParagraph()
        return blocks
    }

    private static func headerLevel(_ line: String) -> Int? {
        let hashes = line.prefix { $0 == "#" }.count
        guard (1...6).contains(hashes) else { return nil }
        let rest = line.dropFirst(hashes)
        return rest.isEmpty || rest.first == " " ? hashes : nil
    }

    private static func isThematicBreak(_ line: String) -> Bool {
        let marks = line.filter { $0 != " " }
        guard marks.count >= 3, let first = marks.first, "-*_".contains(first) else { return false }
        return marks.allSatisfy { $0 == first }
    }

    private static func listItem(_ line: String) -> (ordered: Bool, ordinal: Int, content: String)? {
        if let first = line.first, "-*+".contains(first), line.dropFirst().first == " " {
            return (false, 1, line.dropFirst(2).trimmingCharacters(in: .whitespaces))
        }
        let digits = line.prefix { $0.isASCII && $0.isNumber }
        if !digits.isEmpty, digits.count <= 9 {
            let rest = line.dropFirst(digits.count)
            if let mark = rest.first, mark == "." || mark == ")", rest.dropFirst().first == " " {
                return (true, Int(digits) ?? 1, rest.dropFirst(2).trimmingCharacters(in: .whitespaces))
            }
        }
        return nil
    }
}
#endif
