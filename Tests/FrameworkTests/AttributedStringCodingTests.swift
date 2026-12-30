// Attributed strings as Codable, and the localized initializer's options. The JSON is held to
// Foundation's: these cases run against Foundation on macOS and Linux too (corelibs builds on
// swift-foundation), so the wasm coder writes what Apple's writes and reads it back.
import Testing
import WebFoundation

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

// corelibs Foundation's AttributedString is Codable but not coded with a configuration, so the
// scope's form is held to Apple's on macOS only.
#if os(WASI) || canImport(Darwin)
/// A model that keeps an app's own attribute through `@CodableConfiguration`.
private struct ProbeNote: Codable {
    @CodableConfiguration(from: \.codingProbe) var text = AttributedString()
}
#endif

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

    @Test func runsShareAnAttributeTable() throws {
        var text = AttributedString("Hi ")
        var there = AttributedString("there")
        there.languageIdentifier = "fr"
        text.append(there)
        text.append(AttributedString("!"))
        var again = AttributedString(" encore")
        again.languageIdentifier = "fr"
        text.append(again)
        let encoded = try json(text)
        #expect(encoded == #"{"attributeTable":[{"NSLanguage":"fr"}],"runs":["Hi ","there",0,"!"," encore",0]}"#)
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

        #if os(WASI) || canImport(Darwin)
        // Through the scope, the app's own attribute travels too.
        var note = ProbeNote()
        note.text = text
        let decoded = try JSONDecoder().decode(ProbeNote.self, from: JSONEncoder().encode(note))
        #expect(decoded.text.codingProbe == 7 && decoded.text.languageIdentifier == "en")
        #endif
    }

    @Test func containersAndLinksRoundTrip() throws {
        var container = AttributeContainer()
        container.languageIdentifier = "de"
        container.link = URL(string: "https://example.com/a")
        let back = try JSONDecoder().decode(AttributeContainer.self, from: JSONEncoder().encode(container))
        #expect(back == container)
        var linked = AttributedString("site", attributes: container)
        linked.inlinePresentationIntent = .stronglyEmphasized
        let again = try JSONDecoder().decode(AttributedString.self, from: JSONEncoder().encode(linked))
        #expect(again.link == URL(string: "https://example.com/a") && again.inlinePresentationIntent == .stronglyEmphasized)
    }

    #if os(WASI) || canImport(Darwin)
    @Test func localizedValuesGoInAfterTheMarkdown() {
        let name = "*Ada*"
        var options = AttributedString.LocalizationOptions()
        options.applyReplacementIndexAttribute = true
        let text = AttributedString(localized: "**Hello** \(name), you have \(3) notes", options: options)
        #expect(String(text.characters) == "Hello *Ada*, you have 3 notes")
        let runs = text.runs.map { (String(text.characters[$0.range]), $0.replacementIndex, $0.inlinePresentationIntent) }
        #expect(runs.first?.0 == "Hello" && runs.first?.2 == .stronglyEmphasized)
        #expect(runs.contains { $0.0 == "*Ada*" && $0.1 == 0 })
        #expect(runs.contains { $0.0 == "3" && $0.1 == 1 })
        // Without the option the values carry no index.
        let plain = AttributedString(localized: "Hi \(name)")
        #expect(String(plain.characters) == "Hi *Ada*" && plain.runs.allSatisfy { $0.replacementIndex == nil })
    }
    #endif
}
