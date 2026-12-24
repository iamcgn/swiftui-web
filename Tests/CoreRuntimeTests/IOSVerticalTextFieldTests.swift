// A vertical text field on iOS (ios/textfield/vertical, iPhone SE simulator): its lines are a
// body line plus 1.5 apart (26 for the 24.5 pt line), which is also what its frame is built
// from; a bordered one draws them 1.5 further out and has a point-wide border across its edge.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

/// Breaks every string at its space into two lines, so a field has lines to place (the field
/// takes its line height from the platform's font table: 24.5 for the iOS body, 16 on macOS).
private final class TwoLineEngine: TextEngine {
    func layout(_ runs: [StyledRun], options: TextLayoutOptions, width: CGFloat?) -> TextLayout {
        let string = runs.map(\.string).joined()
        guard width != nil, let space = string.firstIndex(of: " ") else {
            let line = TextLayout.Line(range: string.startIndex..<string.endIndex, width: 40, baseline: 16, fragments: [TextLayout.Fragment(text: string, run: 0, x: 0, width: 40)])
            return TextLayout(size: CGSize(width: 40, height: 20), firstBaseline: 16, lastBaseline: 16, lines: [line])
        }
        let first = String(string[..<space]), second = String(string[string.index(after: space)...])
        let lines = [
            TextLayout.Line(range: string.startIndex..<space, width: 40, baseline: 16, fragments: [TextLayout.Fragment(text: first, run: 0, x: 0, width: 40)]),
            TextLayout.Line(range: string.index(after: space)..<string.endIndex, width: 40, baseline: 36, fragments: [TextLayout.Fragment(text: second, run: 0, x: 0, width: 40)]),
        ]
        return TextLayout(size: CGSize(width: 40, height: 40), firstBaseline: 16, lastBaseline: 36, lines: lines)
    }

    func metrics(for font: ResolvedFont) -> FontMetrics {
        FontMetrics(lineHeight: 20, spacingBelow: 0, spacingAbove: 0, textToText: 0)
    }
}

@Suite @MainActor struct IOSVerticalTextFieldTests {
    private func drawn(_ field: some View, profile: PlatformProfile = .iOS) -> (frame: CGRect, texts: [String: CGPoint], commands: [DisplayCommand]) {
        var environment = EnvironmentValues()
        environment.platformProfile = profile
        let runtime = Runtime(environment: environment)
        runtime.textEngine = TwoLineEngine()
        runtime.mount(VStack { field }.frame(width: 300, height: 200, alignment: .topLeading))
        runtime.layout(in: CGSize(width: 300, height: 200))
        let commands = runtime.render(scale: 2).commands
        var texts: [String: CGPoint] = [:]
        for command in commands {
            if case .drawText(let string, _, let origin, _) = command { texts[string] = origin }
        }
        let frame = runtime.root.descendants(where: { $0 is TextFieldNode }).first?.frameInRoot ?? .zero
        return (frame, texts, commands)
    }

    @Test func aPlainVerticalFieldDrawsItsLinesAtTheFramesPitch() {
        let (frame, texts, _) = drawn(TextField("Notes", text: .constant("first second"), axis: .vertical))
        // Two 24.5 pt lines 26 apart make the frame; each line sits at the top of its slot.
        #expect(frame.height == 52)
        #expect((texts["second"]?.y ?? 0) - (texts["first"]?.y ?? 0) == 26)
        #expect(texts["first"]?.y == frame.minY + 18.5)
    }

    @Test func aBorderedVerticalFieldDrawsItsTextFurtherOutAndHigher() {
        let (frame, texts, commands) = drawn(TextField("Notes", text: .constant("first second"), axis: .vertical).textFieldStyle(.roundedBorder))
        #expect(abs(frame.height - 60) < 0.01)
        #expect((texts["second"]?.y ?? 0) - (texts["first"]?.y ?? 0) == 26)
        // 7.5 of padding less the 1.5 the text is drawn further out; the first line's box 3.75 down.
        #expect(texts["first"]?.x == frame.minX + 6)
        #expect(abs((texts["first"]?.y ?? 0) - (frame.minY + 3.75 + 18.5)) <= 0.25)   // drawn on the half-point grid
        // The border: a ring half a point outside the frame.
        let rings = commands.compactMap { command -> CGRect? in
            if case .fillRRect(let rect, _, _) = command { return rect }
            return nil
        }
        #expect(rings.contains(frame.insetBy(dx: -0.5, dy: -0.5)))
    }

    @Test func aMacVerticalFieldKeepsItsLineHeight() {
        let (_, texts, _) = drawn(TextField("Notes", text: .constant("first second"), axis: .vertical), profile: .macOS)
        #expect((texts["second"]?.y ?? 0) - (texts["first"]?.y ?? 0) == 16)
    }
}
