// iOS bar items by placement (ios/nav/toolbar-items, -principal, -large; iOS 27.2,
// Docs/elements/Toolbar.md): where the buttons' frames sit, a group's shared row, the bottom
// bar, and an inline title that cannot be centred. Pixels: NativePixelTests.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct IOSBarItemsTests {
    /// Every character 10 wide, whatever the font.
    final class TenPointTextEngine: TextEngine {
        func layout(_ runs: [StyledRun], options: TextLayoutOptions, width: CGFloat?) -> TextLayout {
            let string = runs.map(\.string).joined()
            let w = CGFloat(string.count) * 10
            let line = TextLayout.Line(range: string.startIndex..<string.endIndex, width: w, baseline: 17, fragments: [TextLayout.Fragment(text: string, run: 0, x: 0, width: w)])
            return TextLayout(size: CGSize(width: w, height: 22), firstBaseline: 17, lastBaseline: 17, lines: [line])
        }
        func metrics(for font: ResolvedFont) -> FontMetrics { FontMetrics(lineHeight: 22, spacingBelow: 0, spacingAbove: 0, textToText: 0) }
    }

    private func runtime<V: View>(_ view: V) -> Runtime {
        var environment = EnvironmentValues()
        environment.platformProfile = .iOS
        let runtime = Runtime(environment: environment)
        runtime.textEngine = TenPointTextEngine()
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 320, height: 300))
        return runtime
    }

    private func titleX(_ runtime: Runtime, _ title: String) -> Double? {
        for command in runtime.render(scale: 2).commands.map(\.description) where command.hasPrefix("drawText(\"\(title)\"") {
            return Double(command.split(separator: " at ")[1].split(separator: ",")[0])
        }
        return nil
    }

    @Test func framesByPlacement() {
        let r = runtime(NavigationStack {
            Text("Body")
                .navigationTitle("Title")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) { Button("Lead") {}._probe("lead") }
                    ToolbarItem(placement: .topBarTrailing) { Button { } label: { Image(systemName: "plus") }._probe("plus") }
                    ToolbarItemGroup(placement: .bottomBar) {
                        Button("One") {}._probe("one")
                        Spacer()
                        Button("Two") {}._probe("two")
                    }
                }
        })
        // A title: its width and 12 either side in a 36 pt frame 14 below the top, 20 in.
        #expect(r.probeFrames["lead"] == CGRect(x: 20, y: 14, width: 64, height: 36))
        // A symbol alone: the 36 pt square at the trailing inset.
        #expect(r.probeFrames["plus"] == CGRect(x: 264, y: 14, width: 36, height: 36))
        // The bottom bar: 32 in from either side, 36 pt frames in a 48 pt capsule 28 above the bottom.
        let one = r.probeFrames["one"]!, two = r.probeFrames["two"]!
        #expect(one.minX == 32 && two.maxX == 288 && one.height == 36 && one.minY == 300 - 28 - 6 - 36, "\(one) \(two)")
    }

    @Test func aGroupSharesOneRowSixteenApart() {
        let r = runtime(NavigationStack {
            Text("Body")
                .toolbar {
                    ToolbarItemGroup(placement: .topBarTrailing) {
                        Button { } label: { Image(systemName: "plus") }._probe("a")
                        Button { } label: { Image(systemName: "plus") }._probe("b")
                    }
                }
        })
        let a = r.probeFrames["a"]!, b = r.probeFrames["b"]!
        #expect(b.minX - a.maxX == 16 && b.maxX == 300 && a.width == b.width, "\(a) \(b)")
        // One capsule under the pair: its rim is stroked once.
        let strokes = r.render(scale: 2).commands.map(\.description).filter { $0.hasPrefix("strokeGradient") }
        #expect(strokes.count == 1 && strokes[0].contains("linear \(a.minX - 4.5),32.0→304.5,32.0"), "\(strokes)")
    }

    @Test func anInlineTitleStartsAfterTheLeadingGlassWhenItCannotBeCentred() {
        func stack(trailing: String) -> some View {
            NavigationStack {
                Text("Body")
                    .navigationTitle("Title")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) { Button("L") {} }
                        ToolbarItem(placement: .topBarTrailing) { Button(trailing) {} }
                    }
            }
        }
        // Centred: 50 wide in 320, the trailing glass far away.
        #expect(titleX(runtime(stack(trailing: "T")), "Title") == 135)
        // The trailing button is 104 wide, its glass starting at 191.5: the centred title would
        // end at 185, nearer than 11.5, so it starts 11.5 after the leading glass (ends at 60.5).
        #expect(titleX(runtime(stack(trailing: "TrailingT")), "Title") == 72)
    }
}
#endif
