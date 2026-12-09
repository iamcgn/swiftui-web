// SFCustomLanguageModelData (macOS 14, iOS 17): the training data an app builds for a custom
// language model, as phrases with counts, phrases spelled out from templates, and words with
// their pronunciations, exported to a file that SFSpeechLanguageModel prepares. The browser's
// recogniser has no custom models, so here the data is built, compared, coded and exported as
// JSON exactly as written, and preparing it succeeds without changing what is recognised.
import WebFoundation

/// Something that adds itself to custom language model data: a phrase count, a pronunciation,
/// a generator or phrases from templates.
public protocol DataInsertable {
    func insert(data: SFCustomLanguageModelData)
}

/// Something that adds itself to a template generator: a template, or several.
public protocol TemplateInsertable {
    func insert(generator: SFCustomLanguageModelData.TemplatePhraseCountGenerator)
}

public final class SFCustomLanguageModelData: Hashable, Codable, @unchecked Sendable {
    public let locale: Locale
    public let identifier: String
    public let version: String
    private(set) var phraseCounts: [PhraseCount] = []
    private(set) var generators: [PhraseCountGenerator] = []
    private(set) var terms: [CustomPronunciation] = []

    public init(locale: Locale, identifier: String, version: String) {
        self.locale = locale
        self.identifier = identifier
        self.version = version
    }

    public convenience init(locale: Locale, identifier: String, version: String, @DataInsertableBuilder builder: () -> any DataInsertable) {
        self.init(locale: locale, identifier: identifier, version: version)
        builder().insert(data: self)
    }

    public func insert(phraseCount: PhraseCount) { phraseCounts.append(phraseCount) }
    public func insert(phraseCountGenerator: PhraseCountGenerator) { generators.append(phraseCountGenerator) }
    public func insert(term: CustomPronunciation) { terms.append(term) }

    /// Writes the data to `path`: every phrase with its count (a generator's spelled out, the
    /// same phrase's counts added), then the pronunciations. A template naming a class that was
    /// never defined throws `undefinedTemplateClassName`, as Apple's does.
    public func export(to path: URL) async throws {
        for generator in generators { try generator._check() }
        var order: [String] = []
        var counts: [String: Int] = [:]
        for phrase in phraseCounts + generators.flatMap({ $0._phrases() }) {
            if counts[phrase.phrase] == nil { order.append(phrase.phrase) }
            counts[phrase.phrase, default: 0] += phrase.count
        }
        let export = _Export(locale: locale.identifier, identifier: identifier, version: version,
                             phraseCounts: order.map { PhraseCount(phrase: $0, count: counts[$0] ?? 0) },
                             pronunciations: terms)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(export).write(to: path)
    }

    /// The phonemes a pronunciation may use for `locale`, in X-SAMPA as Apple's are. English's
    /// set; other languages have none here.
    public static func supportedPhonemes(locale: Locale) -> [String] {
        guard locale.identifier.split(whereSeparator: { $0 == "_" || $0 == "-" }).first == "en" else { return [] }
        return ["@", "@`", "3`", "{", "A", "E", "I", "O", "OI", "U", "V", "aI", "aU", "eI", "i", "oU", "u",
                "b", "d", "D", "dZ", "f", "g", "h", "j", "k", "l", "m", "n", "N", "p", "r\\", "s", "S",
                "t", "T", "tS", "v", "w", "z", "Z"]
    }

    public static func == (lhs: SFCustomLanguageModelData, rhs: SFCustomLanguageModelData) -> Bool {
        lhs.locale == rhs.locale && lhs.identifier == rhs.identifier && lhs.version == rhs.version
            && lhs.phraseCounts == rhs.phraseCounts && lhs.generators == rhs.generators && lhs.terms == rhs.terms
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(locale)
        hasher.combine(identifier)
        hasher.combine(version)
        hasher.combine(phraseCounts)
        hasher.combine(generators)
        hasher.combine(terms)
    }

    enum CodingKeys: String, CodingKey { case locale, identifier, version, phraseCounts, generators, terms }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        locale = try container.decode(Locale.self, forKey: .locale)
        identifier = try container.decode(String.self, forKey: .identifier)
        version = try container.decode(String.self, forKey: .version)
        phraseCounts = try container.decode([PhraseCount].self, forKey: .phraseCounts)
        terms = try container.decode([CustomPronunciation].self, forKey: .terms)
        generators = try container.decode([_CodedGenerator].self, forKey: .generators).map(\.generator)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(locale, forKey: .locale)
        try container.encode(identifier, forKey: .identifier)
        try container.encode(version, forKey: .version)
        try container.encode(phraseCounts, forKey: .phraseCounts)
        try container.encode(terms, forKey: .terms)
        try container.encode(generators.map(_CodedGenerator.init), forKey: .generators)
    }

    /// A phrase and how often it is said, which weights it in the model.
    public struct PhraseCount: Hashable, Codable, Sendable, CustomStringConvertible, DataInsertable {
        public let phrase: String
        public let count: Int
        public init(phrase: String, count: Int) {
            self.phrase = phrase
            self.count = count
        }
        public var description: String { "\(phrase): \(count)" }
        public func insert(data: SFCustomLanguageModelData) { data.insert(phraseCount: self) }
    }

    /// A word and how it is said, in phonemes from `supportedPhonemes(locale:)`.
    public struct CustomPronunciation: Hashable, Codable, Sendable, CustomStringConvertible, DataInsertable {
        public let grapheme: String
        public let phonemes: [String]
        public init(grapheme: String, phonemes: [String]) {
            self.grapheme = grapheme
            self.phonemes = phonemes
        }
        public var description: String { "\(grapheme): \(phonemes.joined(separator: " "))" }
        public func insert(data: SFCustomLanguageModelData) { data.insert(term: self) }
    }

    /// Phrase counts produced as they are needed. This one produces none; a template generator
    /// spells its templates out.
    public class PhraseCountGenerator: AsyncSequence, Hashable, Codable, DataInsertable, @unchecked Sendable {
        public typealias Element = PhraseCount
        public typealias AsyncIterator = Iterator

        public struct Iterator: AsyncIteratorProtocol {
            public typealias Element = PhraseCount
            var phrases: [PhraseCount]
            var index = 0
            public mutating func next() async -> PhraseCount? {
                guard index < phrases.count else { return nil }
                defer { index += 1 }
                return phrases[index]
            }
        }

        public init() {}
        public required init(from decoder: any Decoder) throws {}
        public func encode(to encoder: any Encoder) throws {}

        public func makeAsyncIterator() -> Iterator { Iterator(phrases: _phrases()) }
        public func insert(data: SFCustomLanguageModelData) { data.insert(phraseCountGenerator: self) }

        func _phrases() -> [PhraseCount] { [] }
        func _check() throws {}
        func _isEqual(_ other: PhraseCountGenerator) -> Bool { true }

        public static func == (lhs: PhraseCountGenerator, rhs: PhraseCountGenerator) -> Bool {
            ObjectIdentifier(type(of: lhs)) == ObjectIdentifier(type(of: rhs)) && lhs._isEqual(rhs)
        }
        public func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(type(of: self))) }
    }

    /// Phrases spelled out from templates, each `<name>` in a template taking every value of the
    /// class of that name in turn, every phrase with the template's count.
    public final class TemplatePhraseCountGenerator: PhraseCountGenerator, @unchecked Sendable {
        public struct Template: Hashable, Codable, Sendable, TemplateInsertable {
            public let body: String
            public let count: Int
            public init(_ body: String, count: Int) {
                self.body = body
                self.count = count
            }
            public func insert(generator: TemplatePhraseCountGenerator) { generator.insert(template: body, count: count) }
        }

        public struct Iterator: AsyncIteratorProtocol {
            public typealias Element = PhraseCount
            var phrases: [PhraseCount]
            var index = 0
            public init(templates: [Template], templateClasses: [String: [String]]) {
                phrases = TemplatePhraseCountGenerator.spell(templates, templateClasses)
            }
            public mutating func next() async -> PhraseCount? {
                guard index < phrases.count else { return nil }
                defer { index += 1 }
                return phrases[index]
            }
        }

        private(set) var templates: [Template] = []
        private(set) var classes: [String: [String]] = [:]

        public override init() { super.init() }

        public func define(className: String, values: [String]) { classes[className] = values }
        public func insert(template: String, count: Int) { templates.append(Template(template, count: count)) }

        /// The generator's phrases, as its superclass's iterator, so a loop over it has one to
        /// take; `Iterator(templates:templateClasses:)` spells the same phrases on its own.
        public override func makeAsyncIterator() -> PhraseCountGenerator.Iterator {
            PhraseCountGenerator.Iterator(phrases: Self.spell(templates, classes))
        }

        override func _phrases() -> [PhraseCount] { Self.spell(templates, classes) }

        override func _check() throws {
            for template in templates {
                for case .slot(let name) in Self.parts(of: template.body) where classes[name] == nil {
                    throw SFSpeechError(.undefinedTemplateClassName, "Undefined template class name: \(name)")
                }
            }
        }

        override func _isEqual(_ other: PhraseCountGenerator) -> Bool {
            guard let other = other as? TemplatePhraseCountGenerator else { return false }
            return templates == other.templates && classes == other.classes
        }

        public static func == (lhs: TemplatePhraseCountGenerator, rhs: TemplatePhraseCountGenerator) -> Bool {
            lhs._isEqual(rhs)
        }

        public override func hash(into hasher: inout Hasher) {
            super.hash(into: &hasher)
            hasher.combine(templates)
            hasher.combine(classes)
        }

        enum CodingKeys: String, CodingKey { case templates, classes }

        public required init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            templates = try container.decode([Template].self, forKey: .templates)
            classes = try container.decode([String: [String]].self, forKey: .classes)
            super.init()
        }

        public override func encode(to encoder: any Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(templates, forKey: .templates)
            try container.encode(classes, forKey: .classes)
        }

        enum Part: Equatable { case text(String), slot(String) }

        /// A template's text and `<name>` slots, in order. A `<` with no `>` after it is text.
        static func parts(of body: String) -> [Part] {
            var parts: [Part] = []
            var rest = Substring(body)
            while let open = rest.firstIndex(of: "<"), let close = rest[open...].firstIndex(of: ">") {
                if open > rest.startIndex { parts.append(.text(String(rest[..<open]))) }
                parts.append(.slot(String(rest[rest.index(after: open)..<close])))
                rest = rest[rest.index(after: close)...]
            }
            if !rest.isEmpty { parts.append(.text(String(rest))) }
            return parts
        }

        /// Every phrase the templates spell, in order; a template naming an undefined class
        /// spells none.
        static func spell(_ templates: [Template], _ classes: [String: [String]]) -> [PhraseCount] {
            templates.flatMap { template -> [PhraseCount] in
                var phrases = [""]
                for part in parts(of: template.body) {
                    switch part {
                    case .text(let text):
                        phrases = phrases.map { $0 + text }
                    case .slot(let name):
                        guard let values = classes[name] else { return [] }
                        phrases = phrases.flatMap { phrase in values.map { phrase + $0 } }
                    }
                }
                guard !phrases.isEmpty else { return [] }
                // The template's count is shared across the phrases it spells; what doesn't
                // divide evenly goes one each to the first phrases.
                let share = template.count / phrases.count, extra = template.count % phrases.count
                return phrases.enumerated().map { index, phrase in
                    PhraseCount(phrase: phrase, count: share + (index < extra ? 1 : 0))
                }
            }
        }
    }

    /// Several templates as one.
    public struct CompoundTemplate: TemplateInsertable {
        let components: [any TemplateInsertable]
        public init(_ components: [any TemplateInsertable]) { self.components = components }
        public func insert(generator: TemplatePhraseCountGenerator) {
            for component in components { component.insert(generator: generator) }
        }
    }

    /// Phrases from templates over the given classes, added as one template generator.
    public struct PhraseCountsFromTemplates: DataInsertable {
        let classes: [String: [String]]
        let template: any TemplateInsertable
        public init(classes: [String: [String]], @TemplateInsertableBuilder builder: () -> any TemplateInsertable) {
            self.classes = classes
            self.template = builder()
        }
        public func insert(data: SFCustomLanguageModelData) {
            let generator = TemplatePhraseCountGenerator()
            for (name, values) in classes { generator.define(className: name, values: values) }
            template.insert(generator: generator)
            data.insert(phraseCountGenerator: generator)
        }
    }

    @resultBuilder public struct DataInsertableBuilder {
        public static func buildBlock(_ components: any DataInsertable...) -> any DataInsertable { _DataInsertables(components: components) }
        public static func buildArray(_ components: [any DataInsertable]) -> any DataInsertable { _DataInsertables(components: components) }
        public static func buildEither(first component: any DataInsertable) -> any DataInsertable { component }
        public static func buildEither(second component: any DataInsertable) -> any DataInsertable { component }
        public static func buildOptional(_ component: (any DataInsertable)?) -> any DataInsertable {
            _DataInsertables(components: component.map { [$0] } ?? [])
        }
    }

    @resultBuilder public struct TemplateInsertableBuilder {
        public static func buildBlock(_ components: any TemplateInsertable...) -> any TemplateInsertable { CompoundTemplate(components) }
        public static func buildArray(_ components: [any TemplateInsertable]) -> any TemplateInsertable { CompoundTemplate(components) }
        public static func buildEither(first component: any TemplateInsertable) -> any TemplateInsertable { component }
        public static func buildEither(second component: any TemplateInsertable) -> any TemplateInsertable { component }
        public static func buildOptional(_ component: (any TemplateInsertable)?) -> any TemplateInsertable {
            CompoundTemplate(component.map { [$0] } ?? [])
        }
    }
}

/// What a data builder's block makes: its parts, added in order.
struct _DataInsertables: DataInsertable {
    let components: [any DataInsertable]
    func insert(data: SFCustomLanguageModelData) {
        for component in components { component.insert(data: data) }
    }
}

/// A generator as the data codes it: a template generator's templates and classes, or nothing.
private struct _CodedGenerator: Codable {
    var templates: [SFCustomLanguageModelData.TemplatePhraseCountGenerator.Template]?
    var classes: [String: [String]]?

    init(_ generator: SFCustomLanguageModelData.PhraseCountGenerator) {
        if let generator = generator as? SFCustomLanguageModelData.TemplatePhraseCountGenerator {
            templates = generator.templates
            classes = generator.classes
        }
    }

    var generator: SFCustomLanguageModelData.PhraseCountGenerator {
        guard let templates else { return SFCustomLanguageModelData.PhraseCountGenerator() }
        let generator = SFCustomLanguageModelData.TemplatePhraseCountGenerator()
        for (name, values) in classes ?? [:] { generator.define(className: name, values: values) }
        for template in templates { generator.insert(template: template.body, count: template.count) }
        return generator
    }
}

/// The exported file.
private struct _Export: Encodable {
    let locale: String
    let identifier: String
    let version: String
    let phraseCounts: [SFCustomLanguageModelData.PhraseCount]
    let pronunciations: [SFCustomLanguageModelData.CustomPronunciation]
}
