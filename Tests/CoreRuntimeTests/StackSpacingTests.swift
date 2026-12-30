// What stacks, frames and dividers ask of their neighbours, and the divider's line (measured in
// layout/spacing-frames, ios/layout/spacing-frames, layout/divider, dark/divider and
// ios/divider/basic; Docs/elements/Layout.md), and iOS's disclosure group.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct StackSpacingTests {
    private func runtime<V: View>(_ view: V, iOS: Bool = false, dark: Bool = false) -> Runtime {
        var environment = EnvironmentValues()
        if iOS { environment.platformProfile = .iOS }
        if dark { environment.colorScheme = .dark }
        let runtime = Runtime(environment: environment)
        runtime.textEngine = MonospaceTextEngine()
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 320, height: 600))
        return runtime
    }

    private func gap(_ r: Runtime, _ a: String, _ b: String) throws -> CGFloat {
        let first = try #require(r.probeFrames[a]), second = try #require(r.probeFrames[b])
        return ((second.minY - first.maxY) * 1000).rounded() / 1000
    }

    /// A row, a column or a pile of texts stands where a text would: a stack adds no distance of
    /// its own.
    @Test(arguments: [false, true]) func aStackOfTextsKeepsATextsDistances(iOS: Bool) throws {
        let r = runtime(VStack {
            Divider()._probe("d0")
            Text("A")._probe("text")
            Divider()._probe("d1")
            HStack { Text("A"); Text("B") }._probe("row")
            Divider()._probe("d2")
            VStack { Text("A"); Text("B") }._probe("column")
            Divider()._probe("d3")
            ZStack { Text("A"); Text("B") }._probe("pile")
            Divider()._probe("d4")
        }, iOS: iOS)
        let above = try gap(r, "d0", "text"), below = try gap(r, "text", "d1")
        #expect(above != 8 && below != 8 && above != below)
        #expect(try gap(r, "d1", "row") == above)
        #expect(try gap(r, "row", "d2") == below)
        #expect(try gap(r, "d2", "column") == above)
        #expect(try gap(r, "column", "d3") == below)
        #expect(try gap(r, "d3", "pile") == above)
        #expect(try gap(r, "pile", "d4") == below)
    }

    /// Along its axis a stack asks what its first child asks before it and what its last child
    /// asks after it: a column that starts or ends with a plain view stands 8 from a divider
    /// there, whatever texts it holds.
    @Test(arguments: [false, true]) func aColumnAsksWhatItsFirstAndLastChildAsk(iOS: Bool) throws {
        let r = runtime(VStack {
            Divider()._probe("d0")
            Text("A")._probe("text")
            Divider()._probe("d1")
            VStack { Color.red.frame(width: 10, height: 10); Text("B") }._probe("colorFirst")
            Divider()._probe("d2")
            VStack { Text("A"); Color.red.frame(width: 10, height: 10) }._probe("textFirst")
            Divider()._probe("d3")
            HStack { Spacer(); Color.red.frame(width: 10, height: 10) }._probe("plain")
            Divider()._probe("d4")
        }, iOS: iOS)
        let above = try gap(r, "d0", "text"), below = try gap(r, "text", "d1")
        #expect(try gap(r, "d1", "colorFirst") == 8)
        #expect(try gap(r, "colorFirst", "d2") == below)
        #expect(try gap(r, "d2", "textFirst") == above)
        #expect(try gap(r, "textFirst", "d3") == 8)
        #expect(try gap(r, "d3", "plain") == 8)
        #expect(try gap(r, "plain", "d4") == 8)
    }

    /// A frame of a set height keeps the default distances above and below; one of a set width
    /// leaves its content's.
    @Test(arguments: [false, true]) func aFrameOfASetHeightKeepsTheDefaultDistances(iOS: Bool) throws {
        let r = runtime(VStack {
            Divider()._probe("d0")
            Text("A")._probe("text")
            Divider()._probe("d1")
            Text("A").frame(height: 40)._probe("tall")
            Divider()._probe("d2")
            Text("A").frame(width: 100)._probe("wide")
            Divider()._probe("d3")
            HStack { Text("A"); Text("B") }.frame(height: 40)._probe("tallRow")
            Divider()._probe("d4")
        }, iOS: iOS)
        let above = try gap(r, "d0", "text"), below = try gap(r, "text", "d1")
        #expect(try gap(r, "d1", "tall") == 8)
        #expect(try gap(r, "tall", "d2") == 8)
        #expect(try gap(r, "d2", "wide") == above)
        #expect(try gap(r, "wide", "d3") == below)
        #expect(try gap(r, "d3", "tallRow") == 8)
        #expect(try gap(r, "tallRow", "d4") == 8)
    }

    // MARK: The values themselves

    /// Records what each child asks for, through the public `Layout` API.
    /// A spacing made with `ViewSpacing()` and not merged with a view's is the default
    /// distance from anything, a text included; merged with a view's it is the view's
    /// (`customlayout/properties`).
    @Test func anEmptySpacingIsTheDefaultDistance() {
        var text = ViewSpacing(minima: [:])
        text[.edgeBelowText, .bottom] = 8.15
        text[.edgeAboveText, .top] = 4.74
        #expect(text.distance(to: ViewSpacing(), along: .vertical) == 8)
        #expect(ViewSpacing().distance(to: text, along: .vertical) == 8)
        #expect(ViewSpacing().distance(to: .zero, along: .vertical) == 8)
        #expect(text.distance(to: ViewSpacing.plain, along: .vertical) == 8.15)
        var merged = ViewSpacing()
        merged.formUnion(text)
        #expect(merged.distance(to: text, along: .vertical) == text.union(.plain).distance(to: text, along: .vertical))
        var sides = ViewSpacing()
        sides.formUnion(text, edges: .horizontal)
        #expect(text.distance(to: sides, along: .vertical) == 8)
        #expect(ViewSpacing().union(ViewSpacing()).distance(to: text, along: .vertical) == 8)
    }

    private final class Asked { var spacings: [ViewSpacing] = [] }
    private struct Recorder: Layout {
        let asked: Asked
        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
            asked.spacings = subviews.map(\.spacing)
            return CGSize(width: 10, height: 10)
        }
        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {}
    }

    /// What the children of a recorder ask for, in order.
    private func asked<V: View>(iOS: Bool, @ViewBuilder _ content: () -> V) -> [ViewSpacing] {
        let box = Asked()
        _ = runtime(Recorder(asked: box) { content() }, iOS: iOS)
        return box.spacings
    }

    private func edge(_ spacing: ViewSpacing, _ edge: Edge) -> [ViewSpacing.Category?: CGFloat] {
        var result: [ViewSpacing.Category?: CGFloat] = [:]
        for (key, value) in spacing.minima where key.edge == edge { result[key.category] = value }
        return result
    }

    /// Along its axis a stack's value is its first child's before it and its last child's after
    /// it, with nothing merged in from the others.
    @Test(arguments: [false, true]) func alongItsAxisAStackHasItsFirstAndLastChildsValues(iOS: Bool) {
        let s = asked(iOS: iOS) {
            Text("A")
            Color.red
            VStack { Text("A"); Color.red; Color.red }
            VStack { Color.red; Text("A"); Text("B") }
            HStack { Text("A"); Color.red; Color.red }
            HStack { Color.red; Text("A"); Text("B") }
        }
        let text = s[0], plain = s[1]
        #expect(edge(text, .top) != edge(plain, .top) && edge(text, .bottom) != edge(plain, .bottom))
        #expect(edge(s[2], .top) == edge(text, .top) && edge(s[2], .bottom) == edge(plain, .bottom))
        #expect(edge(s[3], .top) == edge(plain, .top) && edge(s[3], .bottom) == edge(text, .bottom))
        #expect(edge(s[4], .leading) == edge(text, .leading) && edge(s[4], .trailing) == edge(plain, .trailing))
        #expect(edge(s[5], .leading) == edge(plain, .leading) && edge(s[5], .trailing) == edge(text, .trailing))
    }

    /// Across its axis a stack's value is every child's merged (the larger minimum per
    /// category), and a pile merges all four edges; a stack of texts adds no default category.
    @Test(arguments: [false, true]) func acrossItsAxisAStackMergesItsChildren(iOS: Bool) {
        let s = asked(iOS: iOS) {
            Text("A")
            Color.red
            HStack { Text("A"); Color.red }
            VStack { Text("A"); Color.red }
            ZStack { Text("A"); Color.red }
            HStack { Text("A"); Text("B") }
            ZStack { Text("A"); Text("B") }
        }
        let text = s[0], plain = s[1], merged = text.union(plain)
        for vertical in [Edge.top, .bottom] { #expect(edge(s[2], vertical) == edge(merged, vertical)) }
        for horizontal in [Edge.leading, .trailing] { #expect(edge(s[3], horizontal) == edge(merged, horizontal)) }
        for any in Edge.allCases { #expect(edge(s[4], any) == edge(merged, any)) }
        for vertical in [Edge.top, .bottom] {
            #expect(edge(s[5], vertical) == edge(text, vertical))
            #expect(edge(s[5], vertical)[nil] == nil)
        }
        for any in Edge.allCases { #expect(edge(s[6], any) == edge(text, any)) }
    }

    /// An edge no child speaks for asks for nothing, and an empty stack for nothing on any; a
    /// stack of only spacers is a plain view across its axis (`layout/spacing-reach`).
    @Test func anEdgeNoChildSpeaksForAsksForNothing() {
        let s = asked(iOS: false) {
            HStack { Spacer() }
            VStack { Spacer() }
            VStack {}
        }
        for any in Edge.allCases {
            let vertical = any == .top || any == .bottom
            #expect(edge(s[0], any)[nil] == (vertical ? 8 : nil))
            #expect(edge(s[1], any)[nil] == (vertical ? nil : 8))
            #expect(edge(s[2], any).isEmpty)
        }
        #expect(edge(s[0], .leading).isEmpty && edge(s[1], .top).isEmpty)
    }

    /// A frame of a set height has the default values above and below and its content's at the
    /// sides; a frame of a set width has its content's on every edge.
    @Test(arguments: [false, true]) func aFrameOfASetHeightHasTheDefaultValuesAboveAndBelow(iOS: Bool) {
        let s = asked(iOS: iOS) {
            Text("A")
            Color.red
            Text("A").frame(height: 40)
            Text("A").frame(width: 100)
            Text("A").frame(width: 100, height: 40)
        }
        let text = s[0], plain = s[1]
        for tall in [s[2], s[4]] {
            #expect(edge(tall, .top) == edge(plain, .top) && edge(tall, .bottom) == edge(plain, .bottom))
            #expect(edge(tall, .leading) == edge(text, .leading) && edge(tall, .trailing) == edge(text, .trailing))
        }
        #expect(s[3] == text)
    }
}
#endif
