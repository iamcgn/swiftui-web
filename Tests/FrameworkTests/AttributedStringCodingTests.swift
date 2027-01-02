// Attributed strings as Codable, and the localized initializer's options. The JSON is held to
// Foundation's: these cases run against Foundation on macOS too, so the wasm coder writes what
// Apple's writes and reads it back. corelibs Foundation's AttributedString is not Codable, so
// they don't run on Linux.
import Testing
import WebFoundation

#if os(WASI) || canImport(Darwin)

enum CodingProbeAttribute: CodableAttributedStringKey {
    typealias Value = Int
    static let name = "test.codingProbe"
}

extension AttributeScopes {
    struct CodingProbeAttributes: AttributeScope {
        let codingProbe: CodingProbeAttribute
        let foundation: FoundationAttributes
    }
    var codingProbe: CodingProbeAttributes.Type { CodingProbeAttributes.self }
}

extension AttributeDynamicLookup {
    subscript<T: AttributedStringKey>(dynamicMember keyPath: KeyPath<AttributeScopes.CodingProbeAttributes, T>) -> T { self[T.self] }
}

/// A model that keeps an app's own attribute through `@CodableConfiguration`.
private struct ProbeNote: Codable {
    @CodableConfiguration(from: \.codingProbe) var text = AttributedString()
}

@Suite struct AttributedStringCodingTests {
    private func json<T: Encodable>(_ value: T) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return String(decoding: try encoder.encode(value), as: UTF8.self)
    }

    @Test func plainAndSingleRunStrings() throws {
        #expect(try json(AttributedString("Hello")) == #""Hello""#)
        var french = AttributedString("Bonjour")
        french.languageIdentifier = "fr"
        #expect(try json(french) == #"["Bonjour",{"NSLanguage":"fr"}]"#)
        let back = try JSONDecoder().decode(AttributedString.self, from: Data(try json(french).utf8))
        #expect(back == french && back.languageIdentifier == "fr")
    }

    @Test func runsAlternateWithTheirAttributes() throws {
        var text = AttributedString("Hi ")
        var there = AttributedString("there")
        there.languageIdentifier = "fr"
        text.append(there)
        text.append(AttributedString("!"))
        var again = AttributedString(" encore")
        again.languageIdentifier = "fr"
        text.append(again)
        let encoded = try json(text)
        #expect(encoded == #"["Hi ",{},"there",{"NSLanguage":"fr"},"!",{}," encore",{"NSLanguage":"fr"}]"#)
        let back = try JSONDecoder().decode(AttributedString.self, from: Data(encoded.utf8))
        #expect(back == text)
        #expect(back.runs.count == 4)
    }

    @Test func plainCodableKeepsFoundationsAttributesOnly() throws {
        var text = AttributedString("Tagged")
        text.codingProbe = 7
        text.languageIdentifier = "en"
        let back = try JSONDecoder().decode(AttributedString.self, from: JSONEncoder().encode(text))
        #expect(back.languageIdentifier == "en" && back.codingProbe == nil)

        // Through the scope, the app's own attribute travels too.
        var note = ProbeNote()
        note.text = text
        let decoded = try JSONDecoder().decode(ProbeNote.self, from: JSONEncoder().encode(note))
        #expect(decoded.text.codingProbe == 7 && decoded.text.languageIdentifier == "en")
    }

    @Test func containersAndLinksRoundTrip() throws {
        var container = AttributeContainer()
        container.languageIdentifier = "de"
        container.link = URL(string: "https://example.com/a")
        var linked = AttributedString("site", attributes: container)
        linked.inlinePresentationIntent = .stronglyEmphasized
        let again = try JSONDecoder().decode(AttributedString.self, from: JSONEncoder().encode(linked))
        #expect(again.link == URL(string: "https://example.com/a") && again.inlinePresentationIntent == .stronglyEmphasized)
    }

    /// A localized string with values is read as Markdown with the values in place, as
    /// Foundation reads it (a value's own asterisks emphasize, there too).
    @Test func localizedValuesAreReadWithTheMarkdown() {
        let name = "*Ada*"
        let text = AttributedString(localized: "**Hello** \(name), you have \(3) notes")
        #expect(String(text.characters) == "Hello Ada, you have 3 notes")
        let runs = text.runs.map { (String(text.characters[$0.range]), $0.inlinePresentationIntent) }
        #expect(runs.first?.0 == "Hello" && runs.first?.1 == .stronglyEmphasized)
        #expect(runs.contains { $0.0 == "Ada" && $0.1 == .emphasized })
    }

    /// Asked to, a localized string marks each value's characters with its replacement index,
    /// its place among the values counted from 1, as Foundation does (macOS 27); not asked, nothing is marked.
    @Test func localizedValuesCarryTheirReplacementIndex() {
        let name = "Ada"
        var options = AttributedString.LocalizationOptions()
        options.applyReplacementIndexAttribute = true
        let text = AttributedString(localized: "Hello **\(name)**, you have \(3) notes", options: options)
        #expect(String(text.characters) == "Hello Ada, you have 3 notes")
        let marked = text.runs.compactMap { run in run.replacementIndex.map { (String(text.characters[run.range]), $0) } }
        #expect(marked.count == 2)
        #expect(marked.first?.0 == "Ada" && marked.first?.1 == 1 && marked.last?.0 == "3" && marked.last?.1 == 2, "\(marked)")
        let bold = text.runs.first { $0.replacementIndex == 1 }
        #expect(bold?.inlinePresentationIntent == .stronglyEmphasized)
        let plain = AttributedString(localized: "Hello \(name), you have \(3) notes")
        let unmarked = plain.runs.filter { $0.replacementIndex != nil }
        #expect(unmarked.isEmpty)
    }
}
#endif
