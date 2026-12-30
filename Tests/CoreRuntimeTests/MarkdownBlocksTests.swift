// `AttributedString(markdown:)`'s blocks: headings, paragraphs, list items and code blocks as
// presentation intents, their text running on with no separator, as Foundation's does; on macOS
// the same expectations run against Apple's Foundation.
#if os(WASI) || canImport(Darwin)
import Testing
#if canImport(Darwin)
import Foundation
#endif
import SwiftUI

private func kinds(_ text: AttributedString) -> [[PresentationIntent.Kind]] {
    text.runs.map { $0.presentationIntent?.components.map(\.kind) ?? [] }
}

@Suite struct MarkdownBlocksTests {
    @Test func headingsAndParagraphsRunOn() throws {
        let text = try AttributedString(markdown: "# Title\n\nSome **bold** text.")
        #expect(String(text.characters) == "TitleSome bold text.")
        #expect(kinds(text).first == [.header(level: 1)])
        #expect(kinds(text).last == [.paragraph])
        #expect(text.runs.contains { $0.inlinePresentationIntent == .stronglyEmphasized })
    }

    @Test func listItemsSitInTheirLists() throws {
        let bullets = try AttributedString(markdown: "- one\n- two")
        #expect(String(bullets.characters) == "onetwo")
        #expect(kinds(bullets) == [[.paragraph, .listItem(ordinal: 1), .unorderedList], [.paragraph, .listItem(ordinal: 2), .unorderedList]])
        let numbered = try AttributedString(markdown: "1. a\n2. b")
        #expect(kinds(numbered) == [[.paragraph, .listItem(ordinal: 1), .orderedList], [.paragraph, .listItem(ordinal: 2), .orderedList]])
    }

    @Test func codeKeepsItsText() throws {
        let code = try AttributedString(markdown: "```swift\nlet x = 1\n```")
        #expect(String(code.characters) == "let x = 1\n")
        #expect(kinds(code) == [[.codeBlock(languageHint: "swift")]])
    }

    @Test func tablesSetTheirCellsInRows() throws {
        let text = try AttributedString(markdown: "| Name | Count |\n|:-----|------:|\n| **Figs** | 3 |\n| Kiwis | 12 |")
        #expect(String(text.characters) == "NameCountFigs3Kiwis12")
        let table = PresentationIntent.Kind.table(columns: [.init(alignment: .left), .init(alignment: .right)])
        let cells = kinds(text).filter { !$0.isEmpty }
        #expect(cells.first == [.tableCell(columnIndex: 0), .tableHeaderRow, table])
        #expect(cells.contains([.tableCell(columnIndex: 1), .tableRow(rowIndex: 1), table]))
        #expect(cells.last == [.tableCell(columnIndex: 1), .tableRow(rowIndex: 2), table])
        #expect(text.runs.contains { $0.inlinePresentationIntent == .stronglyEmphasized })
    }

    @Test func theWhitespacePreservingSyntaxKeepsLines() throws {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        let text = try AttributedString(markdown: "**a**\nb", options: options)
        #expect(String(text.characters) == "a\nb")
        #expect(text.runs.first?.presentationIntent == nil)
    }

    #if os(WASI)
    @Test func quotesBreaksAndCollapsedWhitespace() throws {
        let quoted = try AttributedString(markdown: "> wise words\n\n---\n\nafter")
        #expect(String(quoted.characters) == "wise wordsafter")
        #expect(kinds(quoted).first == [.paragraph, .blockQuote])
        let collapsed = try AttributedString(markdown: "a\n\n  b  c", options: .init(interpretedSyntax: .inlineOnly))
        #expect(String(collapsed.characters) == "a b c")
        let intent = PresentationIntent(.listItem(ordinal: 1), identity: 2, parent: PresentationIntent(.unorderedList, identity: 1))
        #expect(intent.indentationLevel == 1)
        #expect(intent.isEquivalent(PresentationIntent(.listItem(ordinal: 1), identity: 9, parent: PresentationIntent(.unorderedList, identity: 8))))
    }
    #endif
}
#endif
