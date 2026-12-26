// A stack places each child with the offer of its sizing pass, not with an offer re-derived
// from the size the stack came out at (layout/stack-offer, macOS 27.0.1; agent 2b's grid case).
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
/// Answers half of what it is offered plus 30 along the axis: not a fixed point, so a second
/// offer of its own answer gives a different size.
private struct HalfPlusThirty: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        CGSize(width: (proposal.width ?? 100) / 2 + 30, height: (proposal.height ?? 100) / 2 + 30)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {}
}

@Suite @MainActor struct StackPlacementOfferTests {
    private func frames<V: View>(_ view: V, size: CGSize = CGSize(width: 440, height: 400)) -> [String: CGRect] {
        let runtime = Runtime(environment: EnvironmentValues())
        runtime.textEngine = MonospaceTextEngine()
        runtime.mount(view)
        runtime.layout(in: size)
        runtime.layout(in: size)
        return runtime.probeFrames
    }

    @Test func anHStackPlacesWithItsSizingOffer() throws {
        let f = frames(VStack(spacing: 12) {
            HStack(spacing: 16) {
                Color.red.frame(width: 112, height: 20)
                Color.blue.frame(width: 96, height: 20)
                HalfPlusThirty { }.frame(height: 20)._probe("half")
            }
            .frame(height: 130)
            ._probe("row")
        })
        // 440 offered: 200 is left for the third child, which answers 130.
        #expect(try #require(f["half"]).width == 130, "\(f)")
        #expect(try #require(f["row"]).width == 112 + 16 + 96 + 16 + 130, "\(f)")
    }

    @Test func aVStackPlacesWithItsSizingOffer() throws {
        let f = frames(HStack(spacing: 12) {
            VStack(spacing: 16) {
                Color.red.frame(width: 20, height: 112)
                Color.blue.frame(width: 20, height: 96)
                HalfPlusThirty { }.frame(width: 20)._probe("half")
            }
            .frame(width: 130)
            ._probe("column")
        })
        // 400 offered: 160 is left for the third child, which answers 110.
        #expect(try #require(f["half"]).height == 110, "\(f)")
        #expect(try #require(f["column"]).height == 112 + 16 + 96 + 16 + 110, "\(f)")
    }
}
#endif
