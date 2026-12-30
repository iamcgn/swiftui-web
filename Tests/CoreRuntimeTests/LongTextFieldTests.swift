// One-line fields with more text than room, and aligned ones (textfield/long, textfield/aligned
// and their iOS twins, ios/search/long; Docs/elements/TextField.md, "Long and aligned text").
#if !os(WASI)
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

@Suite @MainActor struct LongTextFieldTests {
    static let long = "abcdefghijklmnopqrstuvwxyz"

    private func mounted<V: View>(_ field: V, iOS: Bool) throws -> (Runtime, TextFieldNode) {
        var environment = EnvironmentValues()
        if iOS { environment.platformProfile = .iOS }
        let runtime = Runtime(environment: environment)
        runtime.textEngine = MonospaceTextEngine()
        runtime.mount(field.textFieldStyle(.plain).frame(width: 100))
        runtime.layout(in: CGSize(width: 300, height: 100))
        return (runtime, try #require(runtime.root.descendants(where: { $0 is TextFieldNode }).first as? TextFieldNode))
    }

    /// The field's text and where it starts from the field's left edge.
    private func drawn(_ runtime: Runtime, _ node: TextFieldNode) -> (text: String, x: CGFloat)? {
        for command in runtime.render(scale: 2).commands {
            if case .drawText(let text, _, let origin, _) = command { return (text, origin.x - node.frameInRoot.minX) }
        }
        return nil
    }


    @Test func atRestLongTextStartsAtItsBeginning() throws {
        let (mac, macField) = try mounted(TextField("", text: .constant(Self.long)), iOS: false)
        #expect(drawn(mac, macField)?.text == Self.long)
        #expect(drawn(mac, macField)?.x == 0)
        let (phone, field) = try mounted(TextField("", text: .constant(Self.long)), iOS: true)
        let shown = try #require(drawn(phone, field))
        #expect(shown.text.hasSuffix("…") && shown.text.hasPrefix("abc") && shown.text.count < Self.long.count)
        #expect(shown.x == 0)
    }

    /// Editing shows the text's end and the caret; the caret moved to the start brings the
    /// beginning back, and leaving the field ends it in "…" again.
    @Test(arguments: [false, true]) func editingScrollsToTheCaret(iOS: Bool) throws {
        let (runtime, field) = try mounted(TextField("", text: .constant(Self.long)), iOS: iOS)
        runtime.focusTextField(field.semantics.identifier)
        field.setSelection(start: 26, end: 26)
        let end = try #require(drawn(runtime, field))
        #expect(end.text == Self.long && end.x < 0)
        #expect(field.semantics.textInput?.textOffset == end.x)
        let full = field.scrollOffset + 100 - (iOS ? 1 : 0)   // less half iOS's caret
        field.setSelection(start: 0, end: 0)
        #expect(drawn(runtime, field)?.x == 0)
        // From the start, a caret past the edge comes to the middle on macOS, to 9 pt before the
        // edge on iOS.
        field.setSelection(start: 20, end: 20)
        _ = drawn(runtime, field)
        let caret = full * 20 / 26
        let expected = min(iOS ? caret + 9 - 100 : caret - 50, full - 100 + (iOS ? 1 : 0))
        #expect(expected > 0 && abs(field.scrollOffset - expected) < 0.01)
        if !iOS {
            field.setSelection(start: 0, end: 0)
            _ = drawn(runtime, field)
            field.setSelection(start: 0, end: 26)
            #expect(drawn(runtime, field)?.x == 0)
        }
        runtime.focusTextField(nil)
        #expect(drawn(runtime, field)?.x == 0)
    }

    @Test(arguments: [false, true]) func alignmentPlacesShortText(iOS: Bool) throws {
        for (alignment, part) in [(TextAlignment.leading, CGFloat(0)), (.center, 0.5), (.trailing, 1)] {
            let (runtime, field) = try mounted(TextField("", text: .constant("abc")).multilineTextAlignment(alignment), iOS: iOS)
            let (whole, wide) = try mounted(TextField("", text: .constant("abc")).multilineTextAlignment(.trailing), iOS: iOS)
            let free = try #require(drawn(whole, wide)).x
            let shown = try #require(drawn(runtime, field))
            #expect(free > 0 && abs(shown.x - free * part) < 0.01)
            #expect(field.semantics.textInput?.textAlignment == part)
        }
    }
}
#endif
