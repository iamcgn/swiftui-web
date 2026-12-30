// `NLTagger`: a token's type (word, punctuation, whitespace or other), the language of a word,
// sentence, paragraph or the document through the recognizer, and a word's script, in every
// language; in English also each word's lexical class, lemma and name type and a sentence's or
// paragraph's sentiment, by the rules in EnglishTagging.swift. In other languages those schemes
// tag nothing (nil), as Apple's do for a language they have no model for; punctuation and spaces
// get their lexical classes in any language.

/// A kind of tag a tagger assigns.
public struct NLTagScheme: RawRepresentable, Hashable, Sendable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(_ rawValue: String) { self.rawValue = rawValue }

    public static let tokenType = NLTagScheme("TokenType")
    public static let lexicalClass = NLTagScheme("LexicalClass")
    public static let nameType = NLTagScheme("NameType")
    public static let nameTypeOrLexicalClass = NLTagScheme("NameTypeOrLexicalClass")
    public static let lemma = NLTagScheme("Lemma")
    public static let language = NLTagScheme("Language")
    public static let script = NLTagScheme("Script")
    public static let sentimentScore = NLTagScheme("SentimentScore")
}

/// A tag: a token type, a lexical class, a name type, or a language's code.
public struct NLTag: RawRepresentable, Hashable, Sendable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public init(_ rawValue: String) { self.rawValue = rawValue }

    // Token types.
    public static let word = NLTag("Word")
    public static let punctuation = NLTag("Punctuation")
    public static let whitespace = NLTag("Whitespace")
    public static let other = NLTag("Other")
    // Lexical classes.
    public static let noun = NLTag("Noun")
    public static let verb = NLTag("Verb")
    public static let adjective = NLTag("Adjective")
    public static let adverb = NLTag("Adverb")
    public static let pronoun = NLTag("Pronoun")
    public static let determiner = NLTag("Determiner")
    public static let particle = NLTag("Particle")
    public static let preposition = NLTag("Preposition")
    public static let number = NLTag("Number")
    public static let conjunction = NLTag("Conjunction")
    public static let interjection = NLTag("Interjection")
    public static let classifier = NLTag("Classifier")
    public static let idiom = NLTag("Idiom")
    public static let otherWord = NLTag("OtherWord")
    public static let sentenceTerminator = NLTag("SentenceTerminator")
    public static let openQuote = NLTag("OpenQuote")
    public static let closeQuote = NLTag("CloseQuote")
    public static let openParenthesis = NLTag("OpenParenthesis")
    public static let closeParenthesis = NLTag("CloseParenthesis")
    public static let wordJoiner = NLTag("WordJoiner")
    public static let dash = NLTag("Dash")
    public static let otherPunctuation = NLTag("OtherPunctuation")
    public static let paragraphBreak = NLTag("ParagraphBreak")
    public static let otherWhitespace = NLTag("OtherWhitespace")
    // Name types.
    public static let personalName = NLTag("PersonalName")
    public static let placeName = NLTag("PlaceName")
    public static let organizationName = NLTag("OrganizationName")
}

/// Tags the tokens of a string by the schemes it was made with.
open class NLTagger {
    /// Which tokens a tagger leaves out, and which it joins.
    public struct Options: OptionSet, Sendable, Hashable {
        public let rawValue: UInt
        public init(rawValue: UInt) { self.rawValue = rawValue }
        public static let omitWords = Options(rawValue: 1 << 0)
        public static let omitPunctuation = Options(rawValue: 1 << 1)
        public static let omitWhitespace = Options(rawValue: 1 << 2)
        public static let omitOther = Options(rawValue: 1 << 3)
        public static let joinNames = Options(rawValue: 1 << 4)
        public static let joinContractions = Options(rawValue: 1 << 5)
    }

    /// The schemes this tagger tags by.
    public let tagSchemes: [NLTagScheme]
    /// The text to tag.
    open var string: String?
    private var languages: [(range: Range<String.Index>, language: NLLanguage)] = []
    /// The English tags of the words, by where each starts, worked out once for `string`.
    private var englishCache: (string: String, fixes: Int, words: [String.Index: (lexical: NLTag, lemma: String, name: NLTag?)])?

    public init(tagSchemes: [NLTagScheme]) { self.tagSchemes = tagSchemes }

    private var gazetteersByScheme: [NLTagScheme: [NLGazetteer]] = [:]

    /// Labels from `gazetteers` for words of `tagScheme`, ahead of the scheme's own tags.
    open func setGazetteers(_ gazetteers: [NLGazetteer], for tagScheme: NLTagScheme) {
        gazetteersByScheme[tagScheme] = gazetteers
    }

    /// The gazetteers set for `tagScheme`.
    open func gazetteers(for tagScheme: NLTagScheme) -> [NLGazetteer] { gazetteersByScheme[tagScheme] ?? [] }

    /// The schemes a tagger answers for `unit` here: the token type for words, and the language
    /// for every unit.
    open class func availableTagSchemes(for unit: NLTokenUnit, language: NLLanguage) -> [NLTagScheme] {
        let english = language == .english
        if unit == .word {
            return english ? [.tokenType, .lexicalClass, .nameType, .nameTypeOrLexicalClass, .lemma, .language, .script]
                : [.tokenType, .language, .script]
        }
        return english ? [.language, .sentimentScore] : [.language]
    }

    /// The most likely language of the whole string.
    open var dominantLanguage: NLLanguage? {
        guard let string else { return nil }
        return NLLanguageRecognizer.dominantLanguage(for: string)
    }

    /// Fixes the language of `range`, as the language scheme then reports it.
    open func setLanguage(_ language: NLLanguage, range: Range<String.Index>) {
        languages.append((range, language))
    }

    /// The token of `unit` that holds `index`.
    open func tokenRange(at index: String.Index, unit: NLTokenUnit) -> Range<String.Index> {
        for segment in segments(unit) where segment.range.contains(index) { return segment.range }
        return index..<index
    }

    /// The span of the tokens of `unit` that overlap `range`.
    open func tokenRange(for range: Range<String.Index>, unit: NLTokenUnit) -> Range<String.Index> {
        let overlapping = segments(unit).filter { $0.range.overlaps(range) }
        guard let first = overlapping.first, let last = overlapping.last else { return range.lowerBound..<range.lowerBound }
        return first.range.lowerBound..<last.range.upperBound
    }

    /// The tag of the token of `unit` that holds `index`, and that token's range.
    open func tag(at index: String.Index, unit: NLTokenUnit, scheme: NLTagScheme) -> (NLTag?, Range<String.Index>) {
        for segment in segments(unit) where segment.range.contains(index) {
            return (tag(for: segment, scheme: scheme, unit: unit), segment.range)
        }
        return (nil, index..<index)
    }

    /// The tags of the tokens of `unit` that overlap `range`.
    open func tags(in range: Range<String.Index>, unit: NLTokenUnit, scheme: NLTagScheme,
                   options: Options = []) -> [(NLTag?, Range<String.Index>)] {
        var found: [(NLTag?, Range<String.Index>)] = []
        enumerateTags(in: range, unit: unit, scheme: scheme, options: options) { tag, tokenRange in
            found.append((tag, tokenRange))
            return true
        }
        return found
    }

    /// Calls `block` with each token of `unit` that overlaps `range` and its tag, until `block`
    /// returns false. With a word unit, punctuation, spaces and other characters are tokens too,
    /// unless the options leave them out.
    open func enumerateTags(in range: Range<String.Index>, unit: NLTokenUnit, scheme: NLTagScheme,
                            options: Options = [], using block: (NLTag?, Range<String.Index>) -> Bool) {
        let overlapping = segments(unit).filter { $0.range.overlaps(range) }
        var items = overlapping.map { (tag: tag(for: $0, scheme: scheme, unit: unit), range: $0.range, type: $0.type) }
        // With joinNames, the words of one name and the spaces between them are one token.
        if unit == .word, options.contains(.joinNames), scheme == .nameType || scheme == .nameTypeOrLexicalClass {
            let names: Set<NLTag> = [.personalName, .placeName, .organizationName]
            var joined: [(tag: NLTag?, range: Range<String.Index>, type: NLTag)] = []
            var index = 0
            while index < items.count {
                var item = items[index]
                if let tag = item.tag, names.contains(tag) {
                    while index + 2 < items.count, items[index + 1].type == .whitespace, items[index + 2].tag == tag {
                        item.range = item.range.lowerBound..<items[index + 2].range.upperBound
                        index += 2
                    }
                }
                joined.append(item)
                index += 1
            }
            items = joined
        }
        for item in items {
            if unit == .word {
                switch item.type {
                case .word where options.contains(.omitWords): continue
                case .punctuation where options.contains(.omitPunctuation): continue
                case .whitespace where options.contains(.omitWhitespace): continue
                case .other where options.contains(.omitOther): continue
                default: break
                }
            }
            if !block(item.tag, item.range) { return }
        }
    }

    private struct Segment {
        let range: Range<String.Index>
        let type: NLTag
    }

    private func tag(for segment: Segment, scheme: NLTagScheme, unit: NLTokenUnit) -> NLTag? {
        guard tagSchemes.contains(scheme), let string else { return nil }
        let text = string[segment.range]
        if segment.type == .word, let gazetteers = gazetteersByScheme[scheme],
           let label = gazetteers.lazy.compactMap({ $0.label(for: String(text)) }).first {
            return NLTag(label)
        }
        switch scheme {
        case .tokenType:
            return segment.type
        case .language:
            if let fixed = languages.last(where: { $0.range.overlaps(segment.range) }) { return NLTag(fixed.language.rawValue) }
            guard segment.type == .word else { return nil }
            return NLLanguageRecognizer.dominantLanguage(for: String(text)).map { NLTag($0.rawValue) }
        case .script:
            guard unit == .word, segment.type == .word || segment.type == .other else { return nil }
            return _EnglishTagging.script(String(text)).map { NLTag($0) }
        case .sentimentScore:
            guard unit != .word, isEnglish(segment.range) else { return nil }
            return NLTag(_EnglishTagging.sentiment(String(text)))
        case .lexicalClass, .nameType, .nameTypeOrLexicalClass, .lemma:
            guard unit == .word else { return nil }
            switch segment.type {
            case .word:
                guard let english = englishTags()[segment.range.lowerBound] else { return nil }
                switch scheme {
                case .lexicalClass: return english.lexical
                case .nameType: return english.name ?? .otherWord
                case .nameTypeOrLexicalClass: return english.name ?? english.lexical
                default: return NLTag(english.lemma)
                }
            case .punctuation:
                guard scheme != .lemma else { return nil }
                let afterSpace = segment.range.lowerBound == string.startIndex
                    || string[string.index(before: segment.range.lowerBound)].isWhitespace
                return _EnglishTagging.punctuationClass(String(text), afterSpace: afterSpace)
            case .whitespace:
                guard scheme != .lemma else { return nil }
                return text.contains(where: \.isNewline) ? .paragraphBreak : .whitespace
            default:
                return scheme == .lemma ? nil : .otherWord
            }
        default:
            return nil
        }
    }

    /// Whether `range` is English: a language fixed for it, the recognizer's answer for it, the
    /// whole string's, or, when nothing is recognized, Latin letters alone.
    private func isEnglish(_ range: Range<String.Index>) -> Bool {
        guard let string else { return false }
        if let fixed = languages.last(where: { $0.range.overlaps(range) }) { return fixed.language == .english }
        if let language = NLLanguageRecognizer.dominantLanguage(for: String(string[range])) ?? dominantLanguage {
            return language == .english
        }
        return string[range].unicodeScalars.allSatisfy { !$0.properties.isAlphabetic || $0.value < 0x0250 }
    }

    /// Each English word's lexical class, lemma and name type, sentence by sentence.
    private func englishTags() -> [String.Index: (lexical: NLTag, lemma: String, name: NLTag?)] {
        guard let string else { return [:] }
        if let englishCache, englishCache.string == string, englishCache.fixes == languages.count { return englishCache.words }
        var result: [String.Index: (lexical: NLTag, lemma: String, name: NLTag?)] = [:]
        let words = segments(.word).filter { $0.type == .word }
        for sentence in _Segmenter.sentences(in: string) where isEnglish(sentence) {
            let inside = words.filter { sentence.contains($0.range.lowerBound) }
            let tokens = inside.enumerated().map { offset, segment in
                _EnglishTagging.Word(text: String(string[segment.range]), lower: string[segment.range].lowercased(),
                                     range: segment.range, sentenceStart: offset == 0)
            }
            let classes = _EnglishTagging.lexicalClasses(tokens)
            let names = _EnglishTagging.nameTypes(tokens)
            for (index, token) in tokens.enumerated() {
                let lexical = names[index] != nil ? NLTag.noun : classes[index]
                result[token.range.lowerBound] = (lexical, _EnglishTagging.lemma(token, lexicalClass: lexical), names[index])
            }
        }
        englishCache = (string, languages.count, result)
        return result
    }

    private func segments(_ unit: NLTokenUnit) -> [Segment] {
        guard let string else { return [] }
        switch unit {
        case .word:
            var result: [Segment] = []
            var cursor = string.startIndex
            func addGap(upTo end: String.Index) {
                var index = cursor
                while index < end {
                    let character = string[index]
                    var next = string.index(after: index)
                    if character.isWhitespace {
                        while next < end, string[next].isWhitespace { next = string.index(after: next) }
                        result.append(Segment(range: index..<next, type: .whitespace))
                    } else if character.isPunctuation {
                        result.append(Segment(range: index..<next, type: .punctuation))
                    } else {
                        result.append(Segment(range: index..<next, type: .other))
                    }
                    index = next
                }
            }
            for word in _Segmenter.words(in: string) {
                addGap(upTo: word.range.lowerBound)
                let isWord = !word.attributes.contains(.symbolic) && !word.attributes.contains(.emoji)
                result.append(Segment(range: word.range, type: isWord ? .word : .other))
                cursor = word.range.upperBound
            }
            addGap(upTo: string.endIndex)
            return result
        case .sentence:
            return _Segmenter.sentences(in: string).map { Segment(range: $0, type: .word) }
        case .paragraph:
            return _Segmenter.paragraphs(in: string).map { Segment(range: $0, type: .word) }
        case .document:
            return string.isEmpty ? [] : [Segment(range: string.startIndex..<string.endIndex, type: .word)]
        }
    }
}
