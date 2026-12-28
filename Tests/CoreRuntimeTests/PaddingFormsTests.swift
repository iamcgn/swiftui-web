// Negative padding (`layout/padding-forms`, Docs/elements/Layout.md).
import Testing
import SwiftUI
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct PaddingFormsTests {
    private func frames<V: View>(_ view: V) -> [String: CGRect] {
        let runtime = Runtime()
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 200, height: 100))
        return runtime.probeFrames
    }

    /// Measured on macOS 27: a size never goes below zero, and the content keeps its inset.
    @Test func negativePaddingStopsAtAnEmptySize() {
        let f = frames(Color.blue.frame(width: 20, height: 20)._probe("inner").padding(-15)._probe("outer"))
        #expect(f["outer"] == CGRect(x: 100, y: 50, width: 0, height: 0))
        #expect(f["inner"] == CGRect(x: 85, y: 35, width: 20, height: 20))
        let g = frames(Color.red.frame(width: 40, height: 30)._probe("inner").padding(-8)._probe("outer"))
        #expect(g["outer"]?.size == CGSize(width: 24, height: 14))
        #expect(g["inner"]?.origin == CGPoint(x: g["outer"]!.minX - 8, y: g["outer"]!.minY - 8))
    }
}
#endif
