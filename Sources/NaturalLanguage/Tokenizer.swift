// `NLTokenizer`: a text split into words, sentences or paragraphs, as apps count words, step
// through sentences or highlight one. Apple's tokenizer follows Unicode's text segmentation
// (UAX #29) with language dictionaries; this one follows the same rules without dictionaries:
// letters and digits run together, joined across an apostrophe or a full stop between letters
// ("don't", "U.S.A") and a comma or a full stop between digits ("1,000.5"); punctuation and
// spaces belong to no word; an emoji or a symbol is a token of its own; a run of hiragana or of
// katakana is one word, and each Han ideograph is one (Apple's dictionary groups them into words).
// A sentence ends after a full stop, question or exclamation mark (and any closing quotes or
// brackets) once a space follows and the next letter isn't lowercase, and at a line break; it
// keeps the spaces after it. A paragraph ends at a line break, which it keeps.

/// The size of the tokens a tokenizer finds.
public enum NLTokenUnit: Int, Sendable, Hashable {
    case word, sentence, paragraph, document
}

/// Splits a string into tokens of one unit.
open class NLTokenizer {
    /// What a token holds, beyond letters.
    public struct Attributes: OptionSet, Sendable, Hashable {
        public let rawValue: UInt
        public init(rawValue: UInt) { self.rawValue = rawValue }
        /// The token holds digits.
        public static let numeric = Attributes(rawValue: 1 << 0)
        /// The token holds symbols (currency, mathematical and other signs).
        public static let symbolic = Attributes(rawValue: 1 << 1)
        /// The token is an emoji.
        public static let emoji = Attributes(rawValue: 1 << 2)
    }

    /// The unit of the tokens this tokenizer finds.
    public let unit: NLTokenUnit
    /// The text to split.
    open var string: String? {
        didSet { cache = nil }
    }
    private var language: NLLanguage?
    private var cache: [(range: Range<String.Index>, attributes: Attributes)]?

    public init(unit: NLTokenUnit) { self.unit = unit }

    /// The language the text is in. The rules here are the same for every language.
    open func setLanguage(_ language: NLLanguage) { self.language = language }

    /// The tokens that overlap `range`, each whole.
    open func tokens(for range: Range<String.Index>) -> [Range<String.Index>] {
        allTokens().filter { $0.range.overlaps(range) || (range.isEmpty && $0.range.contains(range.lowerBound)) }
            .map(\.range)
    }

    /// Calls `block` with each token that overlaps `range` and what it holds, until `block`
    /// returns false.
    open func enumerateTokens(in range: Range<String.Index>, using block: (Range<String.Index>, Attributes) -> Bool) {
        for token in allTokens() where token.range.overlaps(range) {
            if !block(token.range, token.attributes) { return }
        }
    }

    /// The token that holds the character at `index`, or an empty range there when no token does
    /// (a space or punctuation between words).
    open func tokenRange(at index: String.Index) -> Range<String.Index> {
        for token in allTokens() where token.range.contains(index) { return token.range }
        return index..<index
    }

    /// The span from the first token that overlaps `range` to the last one.
    open func tokenRange(for range: Range<String.Index>) -> Range<String.Index> {
        let overlapping = tokens(for: range)
        guard let first = overlapping.first, let last = overlapping.last else { return range.lowerBound..<range.lowerBound }
        return first.lowerBound..<last.upperBound
    }

    private func allTokens() -> [(range: Range<String.Index>, attributes: Attributes)] {
        if let cache { return cache }
        let text = string ?? ""
        let found: [(range: Range<String.Index>, attributes: Attributes)]
        switch unit {
        case .word: found = _Segmenter.words(in: text)
        case .sentence: found = _Segmenter.sentences(in: text).map { ($0, []) }
        case .paragraph: found = _Segmenter.paragraphs(in: text).map { ($0, []) }
        case .document: found = text.isEmpty ? [] : [(text.startIndex..<text.endIndex, [])]
        }
        cache = found
        return found
    }
}

/// The segmentation rules behind `NLTokenizer`.
enum _Segmenter {
    enum Kind: Equatable {
        case letter, digit, ideograph, hiragana, katakana, emoji, symbol
        case midLetter, midNum, midNumLet, extendNumLet
        case space, newline, other
    }

    static func kind(of character: Character) -> Kind {
        if character.isNewline { return .newline }
        guard let scalar = character.unicodeScalars.first else { return .other }
        let properties = scalar.properties
        if properties.isEmojiPresentation || (properties.isEmoji && character.unicodeScalars.count > 1 && properties.numericType == nil) {
            return .emoji
        }
        switch scalar.value {
        case 0x3040...0x309F: return .hiragana
        case 0x30A0...0x30FF, 0x31F0...0x31FF, 0xFF66...0xFF9F: return .katakana
        case 0x3400...0x4DBF, 0x4E00...0x9FFF, 0xF900...0xFAFF, 0x20000...0x2FFFF: return .ideograph
        case 0x27, 0x2019: return .midNumLet          // apostrophes join letters and digits
        case 0x2E, 0x2024, 0xFE52, 0xFF0E: return .midNumLet
        case 0x3A, 0xB7, 0x387, 0x5F4, 0x2027, 0xFE13, 0xFE55, 0xFF1A: return .midLetter
        case 0x2C, 0x3B, 0x37E, 0x589, 0x60C, 0x60D, 0x66C, 0x7F8, 0x2044, 0xFE10, 0xFE14, 0xFE50, 0xFE54, 0xFF0C, 0xFF1B: return .midNum
        case 0x5F, 0x203F, 0x2040, 0x2054, 0xFE33, 0xFE34, 0xFE4D...0xFE4F, 0xFF3F: return .extendNumLet
        default: break
        }
        if character.isWhitespace { return .space }
        switch properties.generalCategory {
        case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter,
             .nonspacingMark, .spacingMark, .enclosingMark:
            return .letter
        case .decimalNumber, .letterNumber, .otherNumber: return .digit
        case .mathSymbol, .currencySymbol, .modifierSymbol, .otherSymbol: return .symbol
        default: return .other
        }
    }

    static func words(in text: String) -> [(range: Range<String.Index>, attributes: NLTokenizer.Attributes)] {
        let indices = Array(text.indices)
        let kinds = indices.map { kind(of: text[$0]) }
        func isWordPart(_ kind: Kind) -> Bool { kind == .letter || kind == .digit || kind == .extendNumLet }
        var tokens: [(range: Range<String.Index>, attributes: NLTokenizer.Attributes)] = []
        var position = 0
        while position < indices.count {
            let kind = kinds[position]
            let start = position
            var attributes: NLTokenizer.Attributes = []
            switch kind {
            case .letter, .digit, .extendNumLet:
                position += 1
                while position < indices.count {
                    let next = kinds[position]
                    if isWordPart(next) { position += 1; continue }
                    // A joiner between two word characters of the right kinds joins them.
                    if position + 1 < indices.count {
                        let before = kinds[position - 1], after = kinds[position + 1]
                        let joinsLetters = (next == .midLetter || next == .midNumLet) && before == .letter && after == .letter
                        let joinsDigits = (next == .midNum || next == .midNumLet) && before == .digit && after == .digit
                        if joinsLetters || joinsDigits { position += 2; continue }
                    }
                    break
                }
                if kinds[start..<position].contains(.digit) { attributes.insert(.numeric) }
            case .hiragana, .katakana:
                position += 1
                while position < indices.count, kinds[position] == kind { position += 1 }
            case .ideograph:
                position += 1
            case .emoji:
                position += 1
                attributes.insert(.emoji)
            case .symbol:
                position += 1
                attributes.insert(.symbolic)
            default:
                position += 1
                continue
            }
            let end = position < indices.count ? indices[position] : text.endIndex
            tokens.append((indices[start]..<end, attributes))
        }
        return tokens
    }

    static func sentences(in text: String) -> [Range<String.Index>] {
        var ranges: [Range<String.Index>] = []
        var start = text.startIndex
        var index = text.startIndex
        let terminators: Set<Character> = [".", "!", "?", "\u{3002}", "\u{FF01}", "\u{FF1F}", "\u{2026}", "\u{203C}", "\u{2047}", "\u{2048}", "\u{2049}"]
        let closers: Set<Character> = ["\"", "'", ")", "]", "}", "\u{201D}", "\u{2019}", "\u{00BB}", "\u{300D}", "\u{300F}"]
        while index < text.endIndex {
            let character = text[index]
            if character.isNewline {
                let end = text.index(after: index)
                ranges.append(start..<end)
                start = end
                index = end
                continue
            }
            if terminators.contains(character) {
                var cursor = text.index(after: index)
                // A full stop ends a sentence only before a word that doesn't start in lowercase
                // ("e.g. this"); "!" and "?" end one whatever follows (UAX 29's STerm, #1457).
                var fullStopsOnly = character == "." || character == "\u{2026}"
                while cursor < text.endIndex, terminators.contains(text[cursor]) {
                    if text[cursor] != ".", text[cursor] != "\u{2026}" { fullStopsOnly = false }
                    cursor = text.index(after: cursor)
                }
                while cursor < text.endIndex, closers.contains(text[cursor]) { cursor = text.index(after: cursor) }
                let afterMark = cursor
                var sawSpace = false
                while cursor < text.endIndex, text[cursor].isWhitespace, !text[cursor].isNewline { cursor = text.index(after: cursor); sawSpace = true }
                let atEnd = cursor == text.endIndex
                let lineBreak = !atEnd && text[cursor].isNewline
                // A full-width stop needs no space after it.
                let wide = character == "\u{3002}" || character == "\u{FF01}" || character == "\u{FF1F}"
                if atEnd || lineBreak || ((sawSpace || wide) && (!fullStopsOnly || !nextLetterIsLowercase(text, from: cursor))) {
                    var end = cursor
                    if lineBreak { end = text.index(after: cursor) }
                    if end > start { ranges.append(start..<end) }
                    start = end
                    index = end
                    continue
                }
                index = afterMark
                continue
            }
            index = text.index(after: index)
        }
        if start < text.endIndex { ranges.append(start..<text.endIndex) }
        return ranges
    }

    private static func nextLetterIsLowercase(_ text: String, from index: String.Index) -> Bool {
        var cursor = index
        while cursor < text.endIndex {
            let character = text[cursor]
            if character.isLetter { return character.isLowercase }
            if character.isNumber { return false }
            cursor = text.index(after: cursor)
        }
        return false
    }

    static func paragraphs(in text: String) -> [Range<String.Index>] {
        var ranges: [Range<String.Index>] = []
        var start = text.startIndex
        var index = text.startIndex
        while index < text.endIndex {
            let next = text.index(after: index)
            if text[index].isNewline {
                ranges.append(start..<next)
                start = next
            }
            index = next
        }
        if start < text.endIndex { ranges.append(start..<text.endIndex) }
        return ranges
    }
}
