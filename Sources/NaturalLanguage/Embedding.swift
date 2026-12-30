// `NLEmbedding`: vectors for words or sentences, distances between them and nearest neighbours.
// Apple ships trained embeddings for some languages; a page has none, so `wordEmbedding(for:)`
// and `sentenceEmbedding(for:)` answer nil, as Apple's do for a language without one. An app's
// own embedding (`write(_:language:revision:to:)`, then `init(contentsOf:)`) works in full, with
// cosine distances. Its file is this module's JSON, not Apple's compiled format.

/// A distance between two vectors (cosine: 0 for the same direction, up to 2 for opposite).
public typealias NLDistance = Double

/// How an embedding measures distance.
public enum NLDistanceType: Int, Sendable {
    case cosine
}

/// Vectors for the strings of a vocabulary.
open class NLEmbedding: @unchecked Sendable {
    private struct Archive: Codable {
        var language: String?
        var revision: Int
        var vectors: [String: [Double]]
    }

    private let vectors: [String: [Double]]
    /// How many numbers each vector has.
    public let dimension: Int
    /// How many strings have vectors.
    public var vocabularySize: Int { vectors.count }
    public let language: NLLanguage?
    public let revision: Int

    private init(vectors: [String: [Double]], language: NLLanguage?, revision: Int) {
        self.vectors = vectors
        dimension = vectors.values.first?.count ?? 0
        self.language = language
        self.revision = revision
    }

    /// An embedding from a file `write(_:language:revision:to:)` wrote.
    public convenience init(contentsOf url: URL) throws {
        let archive = try JSONDecoder().decode(Archive.self, from: Data(contentsOf: url))
        self.init(vectors: archive.vectors, language: archive.language.map(NLLanguage.init(rawValue:)), revision: archive.revision)
    }

    /// The word embedding for `language`: none on a page.
    open class func wordEmbedding(for language: NLLanguage) -> NLEmbedding? { nil }
    open class func wordEmbedding(for language: NLLanguage, revision: Int) -> NLEmbedding? { nil }
    /// The sentence embedding for `language`: none on a page.
    open class func sentenceEmbedding(for language: NLLanguage) -> NLEmbedding? { nil }
    open class func sentenceEmbedding(for language: NLLanguage, revision: Int) -> NLEmbedding? { nil }
    /// The revisions available for `language`: none on a page.
    open class func supportedRevisions(for language: NLLanguage) -> IndexSet { IndexSet() }
    open class func currentRevision(for language: NLLanguage) -> Int { 0 }
    open class func supportedSentenceEmbeddingRevisions(for language: NLLanguage) -> IndexSet { IndexSet() }
    open class func currentSentenceEmbeddingRevision(for language: NLLanguage) -> Int { 0 }

    /// Whether `string` has a vector.
    open func contains(_ string: String) -> Bool { vectors[string] != nil }

    /// The vector of `string`, nil when it has none.
    open func vector(for string: String) -> [Double]? { vectors[string] }

    /// The distance between two strings' vectors (2 when either has none).
    open func distance(between firstString: String, and secondString: String, distanceType: NLDistanceType = .cosine) -> NLDistance {
        guard let a = vectors[firstString], let b = vectors[secondString] else { return 2 }
        return Self.cosine(a, b)
    }

    /// The strings nearest `string`, closest first, at most `maxCount`.
    open func neighbors(for string: String, maximumCount maxCount: Int, distanceType: NLDistanceType = .cosine) -> [(String, NLDistance)] {
        guard let vector = vectors[string] else { return [] }
        return neighbors(for: vector, maximumCount: maxCount, excluding: string)
    }

    /// The strings nearest `vector`, closest first, at most `maxCount`.
    open func neighbors(for vector: [Double], maximumCount maxCount: Int, distanceType: NLDistanceType = .cosine) -> [(String, NLDistance)] {
        neighbors(for: vector, maximumCount: maxCount, excluding: nil)
    }

    /// Calls `block` with each neighbour of `string`, closest first, until it returns false.
    open func enumerateNeighbors(for string: String, maximumCount maxCount: Int, distanceType: NLDistanceType = .cosine,
                                 using block: (String, NLDistance) -> Bool) {
        for (neighbor, distance) in neighbors(for: string, maximumCount: maxCount) where !block(neighbor, distance) { return }
    }

    /// Calls `block` with each neighbour of `vector`, closest first, until it returns false.
    open func enumerateNeighbors(for vector: [Double], maximumCount maxCount: Int, distanceType: NLDistanceType = .cosine,
                                 using block: (String, NLDistance) -> Bool) {
        for (neighbor, distance) in neighbors(for: vector, maximumCount: maxCount) where !block(neighbor, distance) { return }
    }

    /// Writes an embedding of `dictionary`'s vectors to `url`. Every vector must have the same
    /// length.
    open class func write(_ dictionary: [String: [Double]], language: NLLanguage?, revision: Int, to url: URL) throws {
        let lengths = Set(dictionary.values.map(\.count))
        guard lengths.count <= 1 else { throw CocoaError(.fileWriteUnknown) }
        try JSONEncoder().encode(Archive(language: language?.rawValue, revision: revision, vectors: dictionary)).write(to: url)
    }

    private func neighbors(for vector: [Double], maximumCount: Int, excluding: String?) -> [(String, NLDistance)] {
        let ranked = vectors.compactMap { key, value -> (String, NLDistance)? in
            key == excluding ? nil : (key, Self.cosine(vector, value))
        }.sorted { $0.1 != $1.1 ? $0.1 < $1.1 : $0.0 < $1.0 }
        return Array(ranked.prefix(Swift.max(0, maximumCount)))
    }

    private static func cosine(_ a: [Double], _ b: [Double]) -> NLDistance {
        guard a.count == b.count, !a.isEmpty else { return 2 }
        var dot = 0.0, na = 0.0, nb = 0.0
        for i in a.indices {
            dot += a[i] * b[i]
            na += a[i] * a[i]
            nb += b[i] * b[i]
        }
        guard na > 0, nb > 0 else { return 2 }
        return 1 - dot / (na.squareRoot() * nb.squareRoot())
    }
}
