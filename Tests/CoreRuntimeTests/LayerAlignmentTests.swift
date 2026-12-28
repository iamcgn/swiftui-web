// How a background's or overlay's views are aligned (`paint/layer-forms`, Docs/elements/Paint.md):
// the layer's views are one group centred on each other, the group is what is aligned, and the
// content answers with the guides it sets itself.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct LayerAlignmentTests {
    private func frames<V: View>(_ view: V) -> [String: CGRect] {
        let runtime = Runtime()
        runtime.mount(view.frame(width: 200, height: 100, alignment: .topLeading))
        runtime.layout(in: CGSize(width: 200, height: 100))
        return runtime.probeFrames
    }

    private func offset(_ id: String, from base: String, in frames: [String: CGRect]) -> CGPoint {
        CGPoint(x: frames[id]!.minX - frames[base]!.minX, y: frames[id]!.minY - frames[base]!.minY)
    }

    @Test func severalViewsAreCentredOnEachOtherAndAlignedAsOne() {
        let f = frames(Color.red.frame(width: 70, height: 40)._probe("content")
            .background(alignment: .bottomTrailing) {
                Color.blue.frame(width: 90, height: 30)._probe("wide")
                Color.green.frame(width: 20, height: 50)._probe("tall")
            }.padding(30))
        // The 90 × 50 group's bottom trailing corner is the content's.
        #expect(offset("wide", from: "content", in: f) == CGPoint(x: -20, y: 0))
        #expect(offset("tall", from: "content", in: f) == CGPoint(x: 15, y: -10))
    }

    /// The pile is a `ZStack`'s: its views meet on their centre guides, and its box is what is
    /// aligned (`paint/layer-guides`).
    @Test func aGroupsViewsMeetOnTheirCentreGuides() {
        let f = frames(Color.red.frame(width: 70, height: 40)._probe("content")
            .background(alignment: .topLeading) {
                Color.blue.frame(width: 60, height: 20)._probe("wide").alignmentGuide(HorizontalAlignment.center) { _ in 0 }
                Color.green.frame(width: 20, height: 50)._probe("tall")
            }.padding(30))
        // The wide view starts at the tall one's middle; the 70 × 50 box sits in the corner.
        #expect(offset("tall", from: "content", in: f) == CGPoint(x: 0, y: 0))
        #expect(offset("wide", from: "content", in: f) == CGPoint(x: 10, y: 15))
    }

    @Test func aLoneViewsGuidesPlaceItAndAGroupsDoNot() {
        let lone = frames(Color.red.frame(width: 70, height: 40)._probe("content")
            .overlay(alignment: .top) {
                Color.blue.frame(width: 20, height: 10).alignmentGuide(.top) { _ in -6 }.alignmentGuide(HorizontalAlignment.center) { _ in 0 }._probe("box")
            })
        #expect(offset("box", from: "content", in: lone) == CGPoint(x: 35, y: 6))
        let group = frames(Color.red.frame(width: 70, height: 40)._probe("content")
            .overlay(alignment: .top) {
                Color.blue.frame(width: 30, height: 10).alignmentGuide(.top) { _ in -4 }._probe("a")
                Color.green.frame(width: 10, height: 20).alignmentGuide(.top) { _ in -12 }._probe("b")
            })
        #expect(offset("a", from: "content", in: group) == CGPoint(x: 20, y: 5))
        #expect(offset("b", from: "content", in: group) == CGPoint(x: 30, y: 0))
    }

    @Test func theContentsOwnGuideIsWhereItsLayerHangs() {
        let f = frames(Color.red.frame(width: 70, height: 40).alignmentGuide(HorizontalAlignment.center) { _ in 0 }._probe("content")
            .background { Color.blue.frame(width: 20, height: 10)._probe("box") })
        // The box's middle sits on the content's centre guide, its leading edge.
        #expect(offset("box", from: "content", in: f) == CGPoint(x: -10, y: 15))
    }

    /// Several views in one mask are a column at the default spacing, aligned as one box
    /// (measured, `effects/mask-forms`).
    @Test func aMasksViewsAreAColumn() {
        let f = frames(Color.red.frame(width: 70, height: 50)._probe("content")
            .mask(alignment: .bottomTrailing) {
                Rectangle().frame(width: 50, height: 16)._probe("a")
                Rectangle().frame(width: 16, height: 40)._probe("b")
            })
        // 16 + 8 + 40 = 64 tall and 50 wide, its bottom trailing corner the content's.
        #expect(offset("a", from: "content", in: f) == CGPoint(x: 20, y: -14))
        #expect(offset("b", from: "content", in: f) == CGPoint(x: 37, y: 10))
    }
}
#endif
