// Foundation fills on wasm that ATProtoKit (IcySky) and MapLibre styles (OscarWeather) call:
// an attributed string's index from a position in a string of the same characters, a character
// set from a sequence of scalars, and `NSValue` boxing a vector and an affine transform.
#if os(WASI)
import Testing
import SwiftUI
import WebFoundation

@Suite struct WasmAttributedIndexTests {
    @Test func aStringPositionBecomesAnAttributedStringIndex() throws {
        var text = AttributedString("hi ")
        var mention = AttributedString("@alice")
        mention.link = URL(string: "https://example.com")
        text += mention
        let plain = String(text.characters)
        let at = try #require(plain.firstIndex(of: "@"))
        let start = try #require(AttributedString.Index(at, within: text))
        #expect(String(text[start...].characters) == "@alice")
        #expect(AttributedString.Index(plain.endIndex, within: text) == text.endIndex)
        // A position past the substring's end has no index in it.
        let head = text[text.startIndex..<start]
        #expect(AttributedString.Index(plain.startIndex, within: head) == text.startIndex)
        #expect(AttributedString.Index(plain.index(after: at), within: head) == nil)
    }

    @Test func aCharacterSetComesFromASequenceOfScalars() {
        let scalars: [Unicode.Scalar] = ["\u{2010}", "\u{2011}", "-"]
        let hyphens = CharacterSet(scalars)
        #expect(hyphens.contains("-") && hyphens.contains("\u{2011}") && !hyphens.contains("a"))
        #expect(CharacterSet("ab".unicodeScalars).contains("b"))
    }

    @Test func valuesBoxVectorsAndTransforms() {
        let offset = NSValue(cgVector: CGVector(dx: 0, dy: -1.5))
        #expect(offset.cgVectorValue == CGVector(dx: 0, dy: -1.5) && offset.cgPointValue == .zero)
        let turn = CGAffineTransform(rotationAngle: .pi / 2)
        #expect(NSValue(cgAffineTransform: turn).cgAffineTransformValue == turn)
        #expect(NSValue(cgVector: CGVector(dx: 1, dy: 2)) == NSValue(cgVector: CGVector(dx: 1, dy: 2)))
        #expect(NSValue(cgSize: .zero).cgAffineTransformValue == .identity)
    }

    @Test func aCodableKeyIsAnAttributedStringKey() {
        // IcySky's composer tags hashtags with a key of its own, codable, cleared when its text changes.
        var text = AttributedString("#swift")
        text[text.startIndex..<text.endIndex][WasmPatternAttribute.self] = "hashtag"
        #expect(text[text.startIndex..<text.endIndex][WasmPatternAttribute.self] == "hashtag")
        #expect(WasmPatternAttribute.invalidationConditions == [.textChanged])
        #expect(!WasmPatternAttribute.inheritedByAddedText && WasmPatternAttribute.runBoundaries == nil)
        #expect(AttributeScopes.FoundationAttributes.LinkAttribute.inheritedByAddedText)
        #expect(AttributedString.AttributeInvalidationCondition.attributeChanged(WasmPatternAttribute.self) != .textChanged)
    }
}

private struct WasmPatternAttribute: CodableAttributedStringKey {
    typealias Value = String
    static let name = "Test.Pattern"
    static let inheritedByAddedText = false
    static let invalidationConditions: Set<AttributedString.AttributeInvalidationCondition>? = [.textChanged]
}

#endif
