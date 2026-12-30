// Alternating rows and text field bezels as macOS 27.0.1 draws them (read twice from hidden
// AppKit windows, 2026-12-29; Docs/elements/List.md and TextField.md). The colours are too close
// to their grounds for the pixel tier, whose threshold is 32, so these tests hold them.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
/// Every string is one 40 × 16 line, so the rows are the 24 pt of the measured ones.
private final class LineEngine: TextEngine {
    func layout(_ runs: [StyledRun], options: TextLayoutOptions, width: CGFloat?) -> TextLayout {
        let string = runs.map(\.string).joined()
        let line = TextLayout.Line(range: string.startIndex..<string.endIndex, width: 40, baseline: 13, fragments: [TextLayout.Fragment(text: string, run: 0, x: 0, width: 40)])
        return TextLayout(size: CGSize(width: 40, height: 16), firstBaseline: 13, lastBaseline: 13, lines: [line])
    }

    func metrics(for font: ResolvedFont) -> FontMetrics {
        FontMetrics(lineHeight: 16, spacingBelow: 0, spacingAbove: 0, textToText: 0)
    }
}

@Suite @MainActor struct ListStripesTests {
    private func display<V: View>(_ view: V, height: CGFloat) -> DisplayList {
        let runtime = Runtime()
        runtime.textEngine = LineEngine()
        runtime.mount(view.frame(width: 300, height: height))
        runtime.layout(in: CGSize(width: 300, height: height))
        return runtime.render(scale: 2)
    }

    /// The stripes' tops and bottoms, and whether each is a rounded one 10 pt in.
    private func stripes<V: View>(_ view: V, height: CGFloat = 215, dark: Bool = false) -> (ends: [[CGFloat]], inset: Bool) {
        let fill = dark ? RGBA(r: 255, g: 255, b: 255, a: 12.0 / 255) : RGBA(r: 244, g: 245, b: 245)
        var ends: [[CGFloat]] = [], inset = true
        for command in display(view.environment(\.colorScheme, dark ? .dark : .light), height: height).commands {
            switch command {
            case .fillPath(let path, let color, _) where color == fill:
                let box = path.boundingRect
                ends.append([box.minY, box.maxY]); inset = inset && box.minX == 10 && box.maxX == 290
            case .fillRect(let rect, let color) where color == fill:
                ends.append([rect.minY, rect.maxY]); inset = false
            default: break
            }
        }
        return (ends, inset)
    }

    struct Rows: View {
        let count: Int
        var tall = false
        var body: some View { ForEach(0..<count, id: \.self) { i in Text("Row \(i)").frame(height: tall && i == 1 ? 50 : nil) } }
    }

    private let alternating = InsetListStyle(alternatesRowBackgrounds: true)

    @Test func stripesGoOnBelowTheLastRow() {
        let expected: [[CGFloat]] = [[34, 58], [82, 106], [130, 154], [178, 202]]
        for count in [0, 1, 3, 4] {
            let made = stripes(List { Rows(count: count) }.listStyle(alternating))
            #expect(made.ends == expected && made.inset, "\(count) rows: \(made)")
        }
        // Another height, and a taller row: one stripe, and the rest a row's height each.
        #expect(stripes(List { Rows(count: 3) }.listStyle(alternating), height: 150).ends == [[34, 58], [82, 106], [130, 154]])
        #expect(stripes(List { Rows(count: 3, tall: true) }.listStyle(alternating)).ends == [[34, 92], [116, 140], [164, 188], [212, 236]])
        #expect(stripes(List { Rows(count: 3) }.listStyle(alternating), dark: true).ends == expected)
        #expect(stripes(List { Rows(count: 3) }.listStyle(alternating).alternatingRowBackgrounds(.disabled)).ends.isEmpty)
        // The rows' least height is the stripes' too.
        #expect(stripes(List { Rows(count: 3) }.listStyle(alternating).environment(\.defaultMinListRowHeight, 40)).ends == [[50, 90], [130, 170], [210, 250]])
    }

    @Test func plainAndBorderedStripesRunEdgeToEdge() {
        let plain = stripes(List { Rows(count: 3) }.listStyle(.plain).alternatingRowBackgrounds(.enabled))
        #expect(plain.ends == [[24, 48], [72, 96], [120, 144], [168, 192]] && !plain.inset, "\(plain)")
        let bordered = stripes(List { Rows(count: 3) }.listStyle(.bordered(alternatesRowBackgrounds: true)))
        #expect(bordered.ends == [[25, 49], [73, 97], [121, 145], [169, 193]] && !bordered.inset, "\(bordered)")
    }

    @Test func aLaterSectionStartsWithAStripe() {
        #expect(stripes(List { Section("One") { Rows(count: 2) }; Section("Two") { Rows(count: 2) } }.listStyle(alternating), height: 260).ends
            == [[62, 86], [134, 158], [182, 206], [230, 254]])
        #expect(stripes(List { Section("One") { Rows(count: 1) }; Section("Two") { Rows(count: 3) } }.listStyle(alternating), height: 250).ends
            == [[110, 134], [158, 182], [206, 230]])
        #expect(stripes(List { Section { Rows(count: 1) }; Section { Rows(count: 2) } }.listStyle(alternating), height: 240).ends
            == [[54, 78], [102, 126], [150, 174], [198, 222]])
    }

    @Test func looseRowsFollowASectionWithoutAGap() {
        let content = List { Section("One") { Rows(count: 2) }; Text("Loose"); Text("Loose") }
        #expect(stripes(content.listStyle(alternating), height: 180).ends == [[62, 86], [110, 134], [158, 182]])
        #expect(stripes(content.listStyle(.plain).alternatingRowBackgrounds(.enabled), height: 160).ends == [[52, 76], [100, 124], [148, 172]])
        #expect(stripes(content.listStyle(.bordered(alternatesRowBackgrounds: true)), height: 160).ends == [[53, 77], [101, 125], [149, 159]])
        // A plain list has no gap between its sections either.
        #expect(stripes(List { Section("One") { Rows(count: 2) }; Section("Two") { Rows(count: 2) } }.listStyle(.plain).alternatingRowBackgrounds(.enabled), height: 170).ends
            == [[52, 76], [104, 128], [152, 176]])
    }

    @Test func aFooterIsOneOfTheRows() {
        #expect(stripes(List { Section { Rows(count: 3) } footer: { Text("Foot") }; Text("Loose"); Text("Loose") }.listStyle(alternating), height: 180).ends
            == [[34, 58], [82, 110], [134, 158]])
        #expect(stripes(List { Section { Rows(count: 2) } footer: { Text("Foot") } }.listStyle(alternating), height: 180).ends
            == [[34, 58], [86, 110], [134, 158]])
    }

    @Test func aDisabledFieldIsDrawnAsAnEnabledOne() {
        func fills(dark: Bool, disabled: Bool) -> [RGBA] {
            display(TextField("Name", text: .constant("Hello")).padding(20).disabled(disabled).environment(\.colorScheme, dark ? .dark : .light), height: 64).commands.compactMap {
                if case .fillPath(_, let color, _) = $0 { color } else { nil }
            }
        }
        for disabled in [false, true] {
            #expect(fills(dark: false, disabled: disabled) == [RGBA(r: 0, g: 0, b: 0, a: 38.0 / 255), RGBA(r: 255, g: 255, b: 255, a: 249.0 / 255)])
            #expect(fills(dark: true, disabled: disabled) == [RGBA(r: 255, g: 255, b: 255, a: 23.0 / 255), RGBA(r: 23, g: 23, b: 23, a: 249.0 / 255)])
        }
    }
}
#endif
