// `NLGazetteer`: labels for terms an app supplies ("Pinot Noir" → "Red"), looked up as Apple's
// are, case and diacritics aside, and given to a tagger for a scheme with `setGazetteers(_:for:)`,
// where they label matching words (and runs of words) ahead of the scheme's own tags. A
// gazetteer's data is its own JSON here (the labels and the language), not Apple's compiled
// format, so data written by `write(_:language:to:)` here reads back here. Data in Apple's compiled
// format is a stub only in a browser and the desktop app, which lack Apple's reader: loading it
// warns once in the console (`_WebStub`) and throws, as before.
import WebFoundation   // _WebStub

/// A list of terms, each with the label it carries.
open class NLGazetteer: @unchecked Sendable {
    private struct Archive: Codable {
        var language: String?
        var labels: [String: [String]]
    }

    /// The language the gazetteer's terms are in, when it says.
    public let language: NLLanguage?
    /// The gazetteer as data, to save and load with `init(data:)`.
    public let data: Data
    private let labels: [String: String]

    /// A gazetteer from labels and the terms each covers.
    public init(dictionary: [String: [String]], language: NLLanguage?) throws {
        self.language = language
        var labels: [String: String] = [:]
        for (label, terms) in dictionary {
            for term in terms { labels[Self.key(term)] = label }
        }
        self.labels = labels
        data = try JSONEncoder().encode(Archive(language: language?.rawValue, labels: dictionary))
    }

    /// A gazetteer from data `data` or `write(_:language:to:)` made.
    public convenience init(data: Data) throws {
        let archive = try NLGazetteer.archive(from: data, api: "NLGazetteer.init(data:)")
        try self.init(dictionary: archive.labels, language: archive.language.map(NLLanguage.init(rawValue:)))
    }

    /// A gazetteer from a file `write(_:language:to:)` wrote.
    public convenience init(contentsOf url: URL) throws {
        let archive = try NLGazetteer.archive(from: Data(contentsOf: url), api: "NLGazetteer.init(contentsOf:)")
        try self.init(dictionary: archive.labels, language: archive.language.map(NLLanguage.init(rawValue:)))
    }

    /// This module's archive in `data`; data it can't read (Apple's compiled format) throws.
    private static func archive(from data: Data, api: String) throws -> Archive {
        do {
            return try JSONDecoder().decode(Archive.self, from: data)
        } catch {
            // Stub only (SwiftUI Web): Apple's compiled gazetteer format needs Apple's reader, which a page and the desktop app lack; only this module's own data loads.
            _WebStub.used(api, "data in Apple's compiled format fails to load and throws")
            throw error
        }
    }

    /// The label of `string`, matched without regard to case, diacritics or surrounding spaces.
    open func label(for string: String) -> String? { labels[Self.key(string)] }

    /// Writes a gazetteer's data to `url`.
    open class func write(_ dictionary: [String: [String]], language: NLLanguage?, to url: URL) throws {
        try NLGazetteer(dictionary: dictionary, language: language).data.write(to: url)
    }

    static func key(_ term: String) -> String {
        term.trimmingCharacters(in: .whitespacesAndNewlines).folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }
}
