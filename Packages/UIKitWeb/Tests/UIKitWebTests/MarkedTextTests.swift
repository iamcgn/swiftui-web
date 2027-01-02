// Marked text (Controls/UITextField.swift, Controls/UITextView.swift): an input method's
// composition, as the host's element reports it or as setMarkedText(_:selectedRange:) sets
// it, is the field's markedTextRange and is drawn underlined; unmarkText keeps the text.
import Testing
@testable import UIKitWebCore
import WebFoundation
import WebGraphics
import WebGraphicsNative

@Suite @MainActor struct MarkedTextTests {
    private func setUp() -> (UIKitScene, UIViewController) {
        let scene = UIKitScene.shared
        scene.removeAllWindows()
        // A text engine that lays out any text (the default one knows only recorded text).
        #if canImport(AppKit)
        scene.textEngine = CoreTextEngine()
        #else
        scene.textEngine = SyntheticTextEngine()
        #endif
        scene.configureScreen(size: CGSize(width: 320, height: 400), scale: 2)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 400))
        let controller = UIViewController()
        window.rootViewController = controller
        window.makeKeyAndVisible()
        return (scene, controller)
    }

    private func range(_ r: UITextRange?) -> NSRange? {
        r.map { NSRange(location: $0.start.offset, length: $0.end.offset - $0.start.offset) }
    }

    /// The thin rectangles filled in a colour with no transparency: the underlines.
    private func underlines(_ commands: [DisplayCommand]) -> [CGRect] {
        commands.compactMap {
            if case .fillRect(let rect, let color) = $0, abs(rect.height - 1) < 0.01, color.alpha > 0.5 { return rect }
            return nil
        }
    }

    /// What a failed check shows: the text drawn and every thin fill.
    private func drawn(_ commands: [DisplayCommand]) -> String {
        commands.compactMap { command -> String? in
            switch command {
            case .drawText(let text, _, let origin, _): return "text \(text) at \(origin)"
            case .fillRect(let rect, let color) where rect.height <= 3: return "fill \(rect) \(color)"
            default: return nil
            }
        }.joined(separator: "; ")
    }

    @Test func setMarkedTextComposesInPlaceOfTheSelection() {
        let field = UITextField(frame: CGRect(x: 0, y: 0, width: 200, height: 30))
        field.text = "ab"
        #expect(field.markedTextRange == nil)
        field.setMarkedText("k", selectedRange: NSRange(location: 1, length: 0))
        #expect(field.text == "abk")
        #expect(range(field.markedTextRange) == NSRange(location: 2, length: 1))
        #expect(range(field.selectedTextRange) == NSRange(location: 3, length: 0))
        // A new composition replaces the marked text, not the selection.
        field.setMarkedText("か", selectedRange: NSRange(location: 1, length: 0))
        #expect(field.text == "abか")
        #expect(range(field.markedTextRange) == NSRange(location: 2, length: 1))
        field.unmarkText()
        #expect(field.text == "abか")
        #expect(field.markedTextRange == nil)
        // An empty composition leaves nothing marked and removes what was marked.
        field.setMarkedText("x", selectedRange: NSRange(location: 1, length: 0))
        field.setMarkedText(nil, selectedRange: NSRange(location: 0, length: 0))
        #expect(field.text == "abか")
        #expect(field.markedTextRange == nil)
    }

    @Test func anAppSetTextEndsTheComposition() {
        let field = UITextField(frame: CGRect(x: 0, y: 0, width: 200, height: 30))
        field.setMarkedText("ni", selectedRange: NSRange(location: 2, length: 0))
        #expect(field.markedTextRange != nil)
        field.text = "done"
        #expect(field.markedTextRange == nil)
    }

    @Test func theHostsCompositionMarksTheFieldAndIsUnderlined() {
        let (scene, controller) = setUp()
        let field = UITextField(frame: CGRect(x: 10, y: 10, width: 200, height: 30))
        controller.view.addSubview(field)
        scene.layout(in: CGSize(width: 320, height: 400))
        scene.textField(field.semanticsIdentifier, focused: true)
        scene.textField(field.semanticsIdentifier, didChange: "hello ni")
        scene.textField(field.semanticsIdentifier, markedRange: 6..<8)
        #expect(range(field.markedTextRange) == NSRange(location: 6, length: 2))
        scene.layout(in: CGSize(width: 320, height: 400))
        let commands = scene.render(scale: 2, background: false).commands
        let marked = underlines(commands)
        #expect(marked.count == 1, "\(drawn(commands))")
        // The underline runs from the marked character's caret to the end of the text.
        if let line = marked.first {
            let start = field.convert(field.caretRect(for: UITextPosition(offset: 6)), to: nil).minX
            let end = field.convert(field.caretRect(for: UITextPosition(offset: 8)), to: nil).minX
            #expect(abs(line.minX - start) < 0.5 && abs(line.maxX - end) < 0.5)
        }
        // The composition ends: the text stays, unmarked and no longer underlined.
        scene.textField(field.semanticsIdentifier, markedRange: nil)
        #expect(field.markedTextRange == nil)
        #expect(field.text == "hello ni")
        #expect(underlines(scene.render(scale: 2, background: false).commands).isEmpty)
    }

    @Test func aTextViewTakesMarkedTextToo() {
        let (scene, controller) = setUp()
        let textView = UITextView(frame: CGRect(x: 10, y: 60, width: 200, height: 100))
        textView.text = "ab"
        textView.selectedRange = NSRange(location: 2, length: 0)
        controller.view.addSubview(textView)
        scene.layout(in: CGSize(width: 320, height: 400))
        textView.setMarkedText("ni", selectedRange: NSRange(location: 2, length: 0))
        #expect(textView.text == "abni")
        #expect(range(textView.markedTextRange) == NSRange(location: 2, length: 2))
        #expect(textView.selectedRange == NSRange(location: 4, length: 0))
        scene.layout(in: CGSize(width: 320, height: 400))
        let commands = scene.render(scale: 2, background: false).commands
        #expect(underlines(commands).count == 1, "\(drawn(commands))")
        textView.unmarkText()
        #expect(textView.markedTextRange == nil)
        // The host's composition marks it as it does a field.
        scene.textField(textView.semanticsIdentifier, markedRange: 0..<1)
        #expect(range(textView.markedTextRange) == NSRange(location: 0, length: 1))
    }

    @Test func theRestOfUITextInputAnswersAsUIKitDoes() {
        let field = UITextField(frame: CGRect(x: 0, y: 0, width: 200, height: 30))
        field.text = "hello"
        let start = field.beginningOfDocument, end = field.endOfDocument
        #expect(field.position(from: start, in: .right, offset: 2)?.offset == 2)
        #expect(field.position(from: end, in: .left, offset: 1)?.offset == 4)
        let whole = field.textRange(from: start, to: end)!
        #expect(field.position(within: whole, farthestIn: .left)?.offset == 0)
        #expect(field.position(within: whole, farthestIn: .down)?.offset == 5)
        let middle = UITextPosition(offset: 2)
        #expect(range(field.characterRange(byExtending: middle, in: .right)) == NSRange(location: 2, length: 3))
        #expect(range(field.characterRange(byExtending: middle, in: .left)) == NSRange(location: 0, length: 2))
        let inner = field.textRange(from: UITextPosition(offset: 1), to: UITextPosition(offset: 4))!
        #expect(field.position(within: inner, atCharacterOffset: 2)?.offset == 3)
        #expect(field.position(within: inner, atCharacterOffset: 5) == nil)
        #expect(field.characterOffset(of: UITextPosition(offset: 3), within: inner) == 2)
        #expect(field.shouldChangeText(in: whole, replacementText: "x"))
        #expect(field.textInputView === field)
        #expect(field.baseWritingDirection(for: start, in: .forward) == .natural)
        field.setAttributedMarkedText(NSAttributedString(string: "yo"), selectedRange: NSRange(location: 2, length: 0))
        #expect(field.text == "helloyo")
        #expect(range(field.markedTextRange) == NSRange(location: 5, length: 2))
        field.unmarkText()
        field.insertText("!", alternatives: ["?"], style: .lowConfidence)
        #expect(field.text == "helloyo!")
        field.insertDictationResult([UIDictationPhrase(text: " hi")])
        #expect(field.text == "helloyo! hi")
    }
}
