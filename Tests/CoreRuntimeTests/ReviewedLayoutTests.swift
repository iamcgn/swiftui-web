// Layout cases from the reviewer reports, against Apple's ImageRenderer measurements: a
// horizontal ViewThatFits keeps the offered height while it measures (#1001), and a flexible
// frame with one bound around wider content (#1002).
import Testing
import SwiftUI

#if !os(WASI)
@Suite @MainActor struct ReviewedLayoutTests {
    private func probes<V: View>(_ view: V) -> [String: CGRect] {
        let runtime = Runtime()
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 300, height: 300))
        return runtime.probeFrames
    }

    /// #1001: Apple picks the 2:1 shape at heights 40 and 50 of a 100 pt width, and the
    /// fallback at 51 and 100.
    @Test func viewThatFitsMeasuresAtTheOfferedHeight() {
        func chosen(height: CGFloat) -> String {
            let frames = probes(ViewThatFits(in: .horizontal) {
                Color.red.aspectRatio(2, contentMode: .fit)._probe("red")
                Color.blue.frame(width: 60, height: 20)._probe("blue")
            }
            .frame(width: 100, height: height))
            return frames["red"] != nil ? "red" : frames["blue"] != nil ? "blue" : "none"
        }
        #expect([40, 50, 51, 100].map { chosen(height: $0) } == ["red", "red", "blue", "blue"])
    }

    /// #1002: a maximum alone never makes the frame narrower than its content (60 in a 30 pt
    /// frame); both bounds take the offer (30); a minimum alone takes the offer too.
    @Test func aOneSidedFlexibleFrameAroundWiderContent() {
        let maximum = probes(Rectangle().frame(width: 60).frame(maxWidth: .infinity)._probe("flex").clipped().frame(width: 30))
        #expect(maximum["flex"]?.width == 60)
        let both = probes(Rectangle().frame(width: 60).frame(minWidth: 0, maxWidth: .infinity)._probe("flex").clipped().frame(width: 30))
        #expect(both["flex"]?.width == 30)
        let minimum = probes(Rectangle().frame(width: 60).frame(minWidth: 10)._probe("flex").clipped().frame(width: 30))
        #expect(minimum["flex"]?.width == 30)
    }
}
#endif
