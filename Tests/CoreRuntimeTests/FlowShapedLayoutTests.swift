// SwiftUI-Flow's shape (LanguageMode5Fixtures/FlowShapedLayout.swift): a view that is also a
// layout lays out its content as a view, and lays out what it's called with as a layout.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless
import LanguageMode5Fixtures

#if !os(WASI)
@Suite @MainActor struct FlowShapedLayoutTests {
    struct AsView: View {
        var body: some View {
            ColumnFlow(itemSpacing: 4) {
                Color.red.frame(width: 30, height: 10)._probe("a")
                Color.blue.frame(width: 20, height: 10)._probe("b")
            }
        }
    }

    @Test func flowShapedViewLaysOutAsViewAndAsLayout() {
        let r = Runtime()
        r.mount(AsView())
        r.layout(in: CGSize(width: 200, height: 200))
        #expect(r.probeFrames["b"]!.minY - r.probeFrames["a"]!.minY == 14)

        let layout = ColumnFlow(itemSpacing: 6)
        let l = Runtime()
        l.mount(layout {
            Color.red.frame(width: 30, height: 10)._probe("a")
            Color.blue.frame(width: 20, height: 10)._probe("b")
        })
        l.layout(in: CGSize(width: 200, height: 200))
        #expect(l.probeFrames["b"]!.minY - l.probeFrames["a"]!.minY == 16)
    }
}
#endif
