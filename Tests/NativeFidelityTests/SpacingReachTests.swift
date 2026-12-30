#if canImport(AppKit)
import CoreGraphics
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebNative

private final class Distances { var values: [CGFloat] = [] }

/// The default distances of its first subview to a box and to a text: above and below the box,
/// above and below the text.
private struct AskingDistances: Layout {
    let answers: Distances
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let view = subviews[0].spacing, box = subviews[1].spacing, text = subviews[2].spacing
        answers.values = [view.distance(to: box, along: .vertical), box.distance(to: view, along: .vertical),
                          view.distance(to: text, along: .vertical), text.distance(to: view, along: .vertical)]
        return CGSize(width: 10, height: 10)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {}
}

/// What spacers, frames and padding do to a text's distances, against SwiftUI's own answers on
/// macOS 27.0.1 (two identical runs, 2026-12-29; `layout/spacing-reach`, Docs/elements/Layout.md).
@Suite @MainActor struct SpacingReachTests {
    @Test func spacersFramesAndPadding() {
        let text = Text("Ag"), box = Color.red.frame(width: 5, height: 5)
        func check(_ name: String, _ expected: [CGFloat], _ view: some View) {
            let answers = Distances(), runtime = Runtime()
            runtime.textEngine = CoreTextEngine()
            runtime.mount(AskingDistances(answers: answers) { view; box; Text("Ag") })
            runtime.layout(in: CGSize(width: 400, height: 300))
            #expect(zip(answers.values, expected).allSatisfy { abs($0 - $1) < 0.01 } && answers.values.count == 4, "\(name): \(answers.values), not \(expected)")
        }
        let asText: [CGFloat] = [8.15, 4.74, 0, 0], plain: [CGFloat] = [8, 8, 4.74, 8.15]
        check("text", asText, text)
        check("spacer beside text", asText, HStack { Spacer(); text })
        check("spacer beside box", plain, HStack { Spacer(); box })
        check("row of a spacer", [8, 8, 8, 8], HStack { Spacer() })
        check("column of a spacer", [0, 0, 0, 0], VStack { Spacer() })
        check("pile of a spacer", [0, 0, 0, 0], ZStack { Spacer() })
        check("text over spacer", [0, 4.74, 0, 0], VStack { text; Spacer() })
        check("empty row", [0, 0, 0, 0], HStack { })
        check("width", asText, text.frame(width: 40))
        check("maxWidth", asText, text.frame(maxWidth: .infinity))
        check("height", plain, text.frame(height: 40))
        check("minHeight", plain, text.frame(minHeight: 30))
        check("idealHeight", plain, text.frame(idealHeight: 30))
        check("maxHeight", plain, text.frame(maxHeight: .infinity))
        check("height around a spacer", [0, 0, 0, 0], VStack { Spacer() }.frame(height: 12))
        check("height around a text over a spacer", plain, VStack { text; Spacer() }.frame(height: 30))
        check("padding", plain, text.padding(4))
        check("padding at the sides", asText, text.padding(.horizontal, 4))
        check("padding of 0", asText, text.padding(0))
        check("padding below", [8, 4.74, 4.74, 0], text.padding(.bottom, 3))
    }
}
#endif
