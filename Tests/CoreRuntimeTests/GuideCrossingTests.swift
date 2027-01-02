// Which explicit alignment guides cross a stack (layout/guide-crossing, macOS 27.0.1): an edge
// or centre guide stops at the stack; a guide with an AlignmentID of the app's own crosses it.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

private enum Column: AlignmentID {
    static func defaultValue(in context: ViewDimensions) -> CGFloat { context[HorizontalAlignment.leading] }
}

private extension HorizontalAlignment {
    static let column = HorizontalAlignment(Column.self)
}

/// Places its subviews at its origin and answers an explicit top only when given one.
private struct Step: Layout {
    var top: CGFloat?

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        subviews.reduce(CGSize.zero) { size, subview in
            let fit = subview.sizeThatFits(.unspecified)
            return CGSize(width: max(size.width, fit.width), height: max(size.height, fit.height))
        }
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for subview in subviews { subview.place(at: bounds.origin, anchor: .topLeading, proposal: .unspecified) }
    }

    func explicitAlignment(of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGFloat? {
        guide == .top ? top.map { bounds.minY + $0 } : nil
    }
}

/// A column that indents each row 10 pt more than the one above and answers no guide itself,
/// so its guides are the protocol's default: the subviews' guides merged.
private struct Staircase: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        var size = CGSize.zero
        for (index, subview) in subviews.enumerated() {
            let fit = subview.sizeThatFits(.unspecified)
            size = CGSize(width: max(size.width, CGFloat(index) * 10 + fit.width), height: size.height + fit.height)
        }
        return size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for (index, subview) in subviews.enumerated() {
            subview.place(at: CGPoint(x: bounds.minX + CGFloat(index) * 10, y: y), anchor: .topLeading, proposal: .unspecified)
            y += subview.sizeThatFits(.unspecified).height
        }
    }
}

#if !os(WASI)
@Suite @MainActor struct GuideCrossingTests {
    private func frames<V: View>(_ view: V) -> [String: CGRect] {
        let runtime = Runtime()
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 200, height: 100))
        return runtime.probeFrames
    }

    private var blue: some View { Color.blue.frame(width: 30, height: 10) }
    private var green: some View { Color.green.frame(width: 10, height: 20) }

    /// An overlay aligned on `.leading` over a centre-aligned column whose children set
    /// `.leading`: the column sits flush, its children's guides telling the overlay nothing.
    @Test func anEdgeGuideDoesNotReachAnOverlayThroughAColumn() throws {
        let f = frames(Color.clear.frame(width: 80, height: 50)._probe("cell").overlay(alignment: .leading) {
            VStack(spacing: 2) {
                blue.alignmentGuide(.leading) { _ in -6 }
                green.alignmentGuide(.leading) { _ in -10 }
            }._probe("stack")
        })
        let cell = try #require(f["cell"]), stack = try #require(f["stack"])
        #expect(stack.minX == cell.minX && stack.width == 30)
    }

    /// The same along the stack's axis: a row under `.leading`, a column under `.top`.
    @Test func anEdgeGuideAlongTheAxisDoesNotReachAnOverlay() throws {
        let row = frames(Color.clear.frame(width: 80, height: 50)._probe("cell").overlay(alignment: .leading) {
            HStack(spacing: 2) { blue.alignmentGuide(.leading) { _ in -6 }; green }._probe("stack")
        })
        #expect(try #require(row["stack"]).minX == (try #require(row["cell"])).minX)
        let column = frames(Color.clear.frame(width: 80, height: 50)._probe("cell").overlay(alignment: .top) {
            VStack(spacing: 2) { blue.alignmentGuide(.top) { _ in -6 }; green }._probe("stack")
        })
        #expect(try #require(column["stack"]).minY == (try #require(column["cell"])).minY)
    }

    /// A row aligned on `.top` honours a child layout's explicit top inside itself (the row is
    /// 40 tall, that child 10 above the others) and a frame aligning the row on `.top` still
    /// puts the row's top edge at its own.
    @Test func aRowsOwnEdgeGuideDoesNotReachAFrame() throws {
        let f = frames(HStack(alignment: .top, spacing: 4) {
            Step { blue.alignmentGuide(.top) { _ in -6 } }._probe("hidden")
            Step(top: 10) { green }._probe("answered")
            Color.red.frame(width: 20, height: 30)._probe("plain")
        }._probe("row").frame(width: 80, height: 50, alignment: .top)._probe("cell"))
        let cell = try #require(f["cell"]), row = try #require(f["row"])
        #expect(row.minY == cell.minY && row.size == CGSize(width: 68, height: 40))
        #expect(try #require(f["answered"]).minY == row.minY)
        #expect(try #require(f["hidden"]).minY == row.minY + 10 && (try #require(f["plain"])).minY == row.minY + 10)
    }

    /// An outer column aligned on `.leading` gets nothing from an inner column's children either.
    @Test func anEdgeGuideDoesNotReachAnOuterStack() throws {
        let f = frames(VStack(alignment: .leading, spacing: 2) {
            Color.red.frame(width: 4, height: 4)._probe("mark")
            VStack(spacing: 2) {
                blue.alignmentGuide(.leading) { _ in -6 }
                green.alignmentGuide(.leading) { _ in -10 }
            }._probe("inner")
        })
        #expect(try #require(f["mark"]).minX == (try #require(f["inner"])).minX)
    }

    /// A guide of the app's own crosses a column, a row, a ZStack and a GroupBox: the marker's
    /// leading edge lines up 10 pt into the blue box.
    @Test func aCustomGuideCrossesEveryStack() throws {
        func offset<V: View>(@ViewBuilder _ inner: () -> V) throws -> CGFloat {
            let f = frames(VStack(alignment: .column, spacing: 2) {
                Color.red.frame(width: 4, height: 4)._probe("mark")
                inner()
            })
            return try #require(f["mark"]).minX - (try #require(f["blue"])).minX
        }
        #expect(try offset { VStack(spacing: 2) { blue._probe("blue").alignmentGuide(.column) { _ in 10 }; green } } == 10)
        #expect(try offset { HStack(spacing: 2) { green; blue._probe("blue").alignmentGuide(.column) { _ in 10 } } } == 10)
        #expect(try offset { ZStack { green; blue._probe("blue").alignmentGuide(.column) { _ in 10 } } } == 10)
        #expect(try offset { GroupBox { blue._probe("blue").alignmentGuide(.column) { _ in 10 }; green } } == 10)
    }

    /// A custom layout that doesn't answer for a guide merges its subviews' guides, as Apple
    /// documents the protocol's default: each where the layout places it, the mean of several.
    @Test func aCustomLayoutsDefaultGuideMergesItsSubviews() throws {
        func offset<V: View>(@ViewBuilder _ rows: () -> V) throws -> CGFloat {
            let f = frames(VStack(alignment: .column, spacing: 2) {
                Color.red.frame(width: 4, height: 4)._probe("mark")
                Staircase { rows() }._probe("stairs")
            })
            return try #require(f["mark"]).minX - (try #require(f["stairs"])).minX
        }
        // The second row sits 10 in, its guide 5 into it.
        let second = try offset { Color.red.frame(width: 40, height: 10); blue.alignmentGuide(.column) { _ in 5 } }
        #expect(abs(second - 15) < 0.01, "\(second)")
        // Guides of 4 (first row, at 0) and 5 (second row, at 10) meet at their mean.
        let both = try offset { blue.alignmentGuide(.column) { _ in 4 }; blue.alignmentGuide(.column) { _ in 5 } }
        #expect(abs(both - 9.5) < 0.01, "\(both)")
        // No subview with the guide: none explicit, so the layout's leading edge stands for it.
        #expect(try offset { blue; green } == 0)
    }

    /// The text baselines merge by their own rule: the topmost first baseline where its row sits.
    @Test func aCustomLayoutsDefaultFirstBaselineIsItsTopmostSubviews() throws {
        let f = frames(HStack(alignment: .firstTextBaseline, spacing: 0) {
            green.alignmentGuide(.firstTextBaseline) { _ in 16 }._probe("green")
            Staircase {
                Color.red.frame(width: 40, height: 10)
                Color.red.frame(width: 40, height: 10).alignmentGuide(.firstTextBaseline) { _ in 4 }
                Color.red.frame(width: 40, height: 10).alignmentGuide(.firstTextBaseline) { _ in 2 }
            }._probe("stairs")
        })
        // Baselines at 14 and 22 in the staircase: 14 meets the green box's 16.
        let drop = try #require(f["stairs"]).minY - (try #require(f["green"])).minY
        #expect(abs(drop - 2) < 0.01, "\(drop)")
    }

    /// An edge guide stops at a custom layout as at a stack.
    @Test func anEdgeGuideDoesNotReachThroughACustomLayoutsDefault() throws {
        let f = frames(VStack(alignment: .leading, spacing: 2) {
            Color.red.frame(width: 4, height: 4)._probe("mark")
            Staircase { green; blue.alignmentGuide(.leading) { _ in -6 } }._probe("stairs")
        })
        #expect(try #require(f["mark"]).minX == (try #require(f["stairs"])).minX)
    }

    /// Two children with the guide: the stack's value is their mean, where each sits.
    @Test func aCustomGuideIsTheMeanOfItsChildren() throws {
        let f = frames(VStack(alignment: .column, spacing: 2) {
            Color.red.frame(width: 4, height: 4)._probe("mark")
            VStack(alignment: .leading, spacing: 2) {
                blue.alignmentGuide(.column) { _ in 10 }
                green.alignmentGuide(.column) { _ in 4 }
            }._probe("inner")
        })
        let offset = try #require(f["mark"]).minX - (try #require(f["inner"])).minX
        #expect(abs(offset - 7) < 0.01, "\(offset)")
    }
}
#endif
