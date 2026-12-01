// Rich text editing (iOS 26): formatting definitions run their value constraints in order (an
// `if` among them included), a constraint sets its own attribute from the others, a value
// constraint keeps an attribute to its allowed values, and a `TextEditor` over an attributed
// string keeps its selection in step with the host's and paints its runs in the colours and
// underlines the definition gives them. Also `listRowInsets(_:_:)` by edges.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

private enum TagAttribute: AttributedStringKey {
    typealias Value = String
    static let name = "Test.Tag"
}

private enum MoodAttribute: AttributedStringKey {
    typealias Value = Int
    static let name = "Test.Mood"
}

extension AttributeScopes {
    fileprivate struct FormattingTestAttributes: AttributeScope {
        let tag: TagAttribute
        let mood: MoodAttribute
    }
}

extension AttributeDynamicLookup {
    fileprivate subscript<T: AttributedStringKey>(dynamicMember keyPath: KeyPath<AttributeScopes.FormattingTestAttributes, T>) -> T {
        self[T.self]
    }
}

private typealias ForegroundColor = AttributeScopes.SwiftUIAttributes.ForegroundColorAttribute

/// Tagged text is purple, other text has no colour of its own.
private struct TagsArePurple: AttributedTextValueConstraint {
    typealias Scope = AttributeScopes.FormattingTestAttributes
    typealias AttributeKey = ForegroundColor

    func constrain(_ container: inout Attributes) {
        container.foregroundColor = container.tag == nil ? nil : .purple
    }
}

/// Reads and sets its own attribute: the settable member is the one its name means.
private struct MoodAtMostTwo: AttributedTextValueConstraint {
    typealias Scope = AttributeScopes.FormattingTestAttributes
    typealias AttributeKey = MoodAttribute

    func constrain(_ container: inout Attributes) {
        if let mood = container.mood, mood > 2 { container.mood = 2 }
    }
}

extension AttributeScopes {
    /// A scope that lists SwiftUI's colour under SwiftUI's name, as IcySky's composer does.
    fileprivate struct ComposerLikeAttributes: AttributeScope {
        let tag: TagAttribute
        let foregroundColor: AttributeScopes.SwiftUIAttributes.ForegroundColorAttribute
    }
}

extension AttributeDynamicLookup {
    fileprivate subscript<T: AttributedStringKey>(dynamicMember keyPath: KeyPath<AttributeScopes.ComposerLikeAttributes, T>) -> T {
        self[T.self]
    }
}

/// `foregroundColor` is both SwiftUI's and the scope's name: the scope's is the one meant.
private struct ComposerTagsArePurple: AttributedTextValueConstraint {
    typealias Scope = AttributeScopes.ComposerLikeAttributes
    typealias AttributeKey = ForegroundColor

    func constrain(_ container: inout Attributes) {
        if container.tag != nil {
            container.foregroundColor = .purple
        } else {
            container.foregroundColor = nil
        }
    }
}

private struct TestDefinition: AttributedTextFormattingDefinition {
    typealias Scope = AttributeScopes.FormattingTestAttributes
    let limitsMood: Bool

    var body: some AttributedTextFormattingDefinition<Scope> {
        TagsArePurple()
        if limitsMood {
            AttributedTextFormatting.ValueConstraint(for: \Scope.mood, values: [nil, 1, 2], default: 1)
        }
    }
}

@MainActor private final class RichTextBox {
    var text = AttributedString("Hello world")
    var selection = AttributedTextSelection()
}

@Suite @MainActor struct AttributedTextFormattingTests {
    @Test func aDefinitionRunsItsConstraintsInOrder() {
        var tagged = AttributeContainer()
        tagged[TagAttribute.self] = "hashtag"
        tagged[MoodAttribute.self] = 5
        TestDefinition(limitsMood: true).constrain(&tagged)
        #expect(tagged[ForegroundColor.self] == .purple)
        #expect(tagged[MoodAttribute.self] == 1)

        var plain = AttributeContainer()
        plain[ForegroundColor.self] = .red
        plain[MoodAttribute.self] = 5
        TestDefinition(limitsMood: false).constrain(&plain)
        #expect(plain[ForegroundColor.self] == nil)
        #expect(plain[MoodAttribute.self] == 5)

        var lively = AttributeContainer()
        lively[MoodAttribute.self] = 7
        MoodAtMostTwo().constrain(&lively)
        #expect(lively[MoodAttribute.self] == 2)

        // An allowed value stays.
        var calm = AttributeContainer()
        calm[MoodAttribute.self] = 2
        TestDefinition(limitsMood: true).constrain(&calm)
        #expect(calm[MoodAttribute.self] == 2)

        // A scope naming SwiftUI's colour itself, with its own dynamic lookup (IcySky's composer).
        var hashtag = AttributeContainer()
        hashtag[TagAttribute.self] = "hashtag"
        ComposerTagsArePurple().constrain(&hashtag)
        #expect(hashtag[ForegroundColor.self] == .purple)
        var untagged = AttributeContainer()
        untagged[ForegroundColor.self] = .red
        ComposerTagsArePurple().constrain(&untagged)
        #expect(untagged[ForegroundColor.self] == nil)
    }

    @Test func anAttributedSelectionFollowsTheEditor() throws {
        let text = AttributedString("Hello world")
        #expect(AttributedTextSelection().indices(in: text) == .insertionPoint(text.endIndex))
        let start = text.characters.index(text.characters.startIndex, offsetBy: 6)
        guard case .ranges(let ranges) = AttributedTextSelection(range: start..<text.endIndex).indices(in: text) else {
            Issue.record("a range is not an insertion point")
            return
        }
        #expect(String(text[ranges[0]].characters) == "world")
        #expect(AttributedTextSelection(range: start..<start).indices(in: text) == .insertionPoint(start))

        // The editor reads the selection as the host's, over the plain characters, and sets it back.
        let box = RichTextBox()
        let editor = TextEditor(text: Binding(get: { box.text }, set: { box.text = $0 }),
                                selection: Binding(get: { box.selection }, set: { box.selection = $0 }))
        let selection = try #require(editor.selection)
        let plain = "Hello world"
        #expect(selection.wrappedValue?.range == plain.endIndex..<plain.endIndex)
        selection.wrappedValue = TextSelection(range: plain.startIndex..<plain.index(plain.startIndex, offsetBy: 5))
        guard case .ranges(let picked) = box.selection.indices(in: box.text) else {
            Issue.record("the host's range did not come back as one")
            return
        }
        #expect(String(box.text[picked[0]].characters) == "Hello")
        // Typing still edits the attributed string.
        editor.text.wrappedValue = "Hello there"
        #expect(String(box.text.characters) == "Hello there")
    }

    #if !os(WASI)
    /// The pieces of text an editor draws: their characters, x and colour.
    private func drawnText(_ view: some View) -> (texts: [(text: String, x: Double, color: String)], rects: Int) {
        let runtime = Runtime()
        runtime.textEngine = MonospaceTextEngine()
        runtime.mount(view.frame(width: 300, height: 100))
        runtime.layout(in: CGSize(width: 320, height: 200))
        let commands = runtime.render(scale: 1).commands.map(\.description)
        let texts = commands.filter { $0.hasPrefix("drawText(\"") }.map { line -> (text: String, x: Double, color: String) in
            let body = line.dropFirst("drawText(\"".count)
            let parts = body.components(separatedBy: "\" ")
            let place = parts.last!.components(separatedBy: " at ").last!.components(separatedBy: " ")
            return (parts.first!, Double(place[0].components(separatedBy: ",")[0])!, place[1])
        }
        return (texts, commands.filter { $0.hasPrefix("fillRect") }.count)
    }

    @Test func anEditorPaintsItsRunsAsTheDefinitionSays() {
        var text = AttributedString("Hi #swift ok")
        let characters = text.characters
        let tagStart = characters.index(characters.startIndex, offsetBy: 3), tagEnd = characters.index(tagStart, offsetBy: 6)
        text[tagStart..<tagEnd][TagAttribute.self] = "hashtag"
        let okStart = characters.index(tagEnd, offsetBy: 1)
        text[okStart..<text.endIndex][AttributeScopes.SwiftUIAttributes.UnderlineStyleAttribute.self] = .single

        let styled = drawnText(TextEditor(text: .constant(text)).attributedTextFormattingDefinition(TestDefinition(limitsMood: false)))
        #expect(styled.texts.map(\.text) == ["Hi ", "#swift", " ", "ok"], "\(styled.texts)")
        guard styled.texts.count == 4 else { return }
        // The tag is purple, by the definition; the rest keeps the editor's colour.
        #expect(styled.texts[1].color != styled.texts[0].color)
        #expect(styled.texts[2].color == styled.texts[0].color && styled.texts[3].color == styled.texts[0].color)
        // Each piece starts where the text before it ends: 6 points a character.
        #expect(styled.texts[1].x - styled.texts[0].x == 18 && styled.texts[3].x - styled.texts[0].x == 60)

        // Without the definition the tag has no colour, so only the underlined run splits the line.
        let plainRuns = drawnText(TextEditor(text: .constant(text)))
        #expect(plainRuns.texts.map(\.text) == ["Hi #swift ", "ok"], "\(plainRuns.texts)")
        // The underline is one more rectangle than a plain string's editor paints.
        let plain = drawnText(TextEditor(text: .constant("Hi #swift ok")))
        #expect(plain.texts.map(\.text) == ["Hi #swift ok"])
        #expect(styled.rects == plain.rects + 1 && plainRuns.rects == plain.rects + 1)
    }

    @Test func rowInsetsByEdges() {
        let runtime = Runtime()
        runtime.textEngine = MonospaceTextEngine()
        runtime.mount(List {
            Text("Apple")._probe("plain")
            Text("Apple").listRowInsets(.leading, 30)._probe("leading")
            Text("Apple").listRowInsets(.leading, 40)._probe("wider")
            Text("Apple").listRowInsets(.leading, nil)._probe("reset")
            Text("Apple").listRowInsets(.top, 20)._probe("top")
            Text("Apple").listRowInsets(.leading, 30).listRowInsets(.top, 20)._probe("both")
            Text("Apple").listRowInsets(.leading, 30).listRowInsets(.leading, 40)._probe("outerWins")
        })
        runtime.layout(in: CGSize(width: 320, height: 300))
        let plain = runtime.probeFrames["plain"]!, leading = runtime.probeFrames["leading"]!
        let wider = runtime.probeFrames["wider"]!, reset = runtime.probeFrames["reset"]!
        // The inset is measured from the list's margin, so 10 more points of it move the row 10.
        #expect(wider.minX - leading.minX == 10)
        #expect(leading.minX != plain.minX)
        #expect(reset.minX == plain.minX)
        // Only the leading edge moved: the row is as tall as the plain one.
        #expect(leading.height == plain.height)
        // Modifiers on different edges both apply; on the same edge the outer one wins.
        let top = runtime.probeFrames["top"]!, both = runtime.probeFrames["both"]!, outerWins = runtime.probeFrames["outerWins"]!
        // Rows centre their content, so two rows' contents are half of each row's height apart:
        // "both" is as tall as "top" when the step down to the next row matches the step into "top".
        #expect(both.minX == leading.minX)
        #expect(top.minY - reset.minY == outerWins.minY - both.minY)
        #expect(both.minY - top.minY > outerWins.minY - both.minY)
        #expect(outerWins.minX == wider.minX)
    }
    #endif
}
