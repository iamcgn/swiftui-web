// What a container asks of the views around it, against the answers SwiftUI's own layout gave a
// custom layout on macOS 27.0.1: how far a `layoutPriority` reaches, the default distances of
// containers of nothing, and what lazy containers, piles and circles answer to an offer.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

private final class Answers { var priorities: [Double] = []; var sizes: [CGSize] = []; var distances: [CGFloat] = [] }

private struct Asking: Layout {
    let answers: Answers
    var offers: [ProposedViewSize] = []
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        answers.priorities = subviews.map(\.priority)
        answers.sizes = subviews.first.map { first in offers.map { first.sizeThatFits($0) } } ?? []
        if subviews.count > 1 {
            answers.distances = [subviews[0].spacing.distance(to: subviews[1].spacing, along: .vertical), subviews[1].spacing.distance(to: subviews[0].spacing, along: .vertical),
                                 subviews[0].spacing.distance(to: subviews[1].spacing, along: .horizontal), subviews[1].spacing.distance(to: subviews[0].spacing, along: .horizontal)]
        }
        return CGSize(width: 10, height: 10)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {}
}

private struct First: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { subviews.first?.sizeThatFits(proposal) ?? CGSize(width: 5, height: 5) }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {}
}

@Suite @MainActor struct LayoutReachTests {
    private func ask(_ view: some View, _ offers: [ProposedViewSize] = []) -> Answers {
        let answers = Answers(), runtime = Runtime()
        runtime.mount(Asking(answers: answers, offers: offers) { view })
        runtime.layout(in: CGSize(width: 400, height: 300))
        return answers
    }

    private func priority(_ view: some View) -> [Double] { ask(view).priorities }

    @Test func emptyAndConcatenatedModifiers() {
        struct Padded: ViewModifier { let by: CGFloat; func body(content: Content) -> some View { content.padding(by) } }
        let box = Color.red.frame(width: 10, height: 10)
        #expect(ask(box.modifier(EmptyModifier()), [.unspecified]).sizes == [CGSize(width: 10, height: 10)])
        #expect(ask(box.modifier(Padded(by: 1).concat(Padded(by: 2))), [.unspecified]).sizes == [CGSize(width: 16, height: 16)])
        #expect(ask(box.modifier(EmptyModifier().concat(Padded(by: 2)).concat(EmptyModifier())), [.unspecified]).sizes == [CGSize(width: 14, height: 14)])
    }

    @Test func aCircleOfferedOneLengthTakesIt() {
        #expect(ask(Circle(), [ProposedViewSize(width: 200, height: nil), ProposedViewSize(width: nil, height: 80), .unspecified, ProposedViewSize(width: 30, height: 150)]).sizes
            == [CGSize(width: 200, height: 200), CGSize(width: 80, height: 80), CGSize(width: 10, height: 10), CGSize(width: 30, height: 30)])
    }

    @Test func lazyStacksTakeTheirOfferAcross() {
        let narrow = Color.red.frame(width: 20, height: 15), wide = Color.red.frame(width: 40, height: 15)
        let offers = [ProposedViewSize(width: nil, height: nil), .zero, ProposedViewSize(width: 5, height: nil), ProposedViewSize(width: 90, height: 3)]
        #expect(ask(LazyVStack(spacing: 5) { narrow; wide }, offers).sizes == [CGSize(width: 20, height: 35), .zero, CGSize(width: 5, height: 35), CGSize(width: 90, height: 35)])
        #expect(ask(LazyVStack(spacing: 5) { wide; narrow }, offers).sizes[0] == CGSize(width: 40, height: 35))
        #expect(ask(LazyHStack(spacing: 5) { Color.red.frame(width: 20, height: 15); Color.red.frame(width: 20, height: 45) }, [.unspecified, .zero, ProposedViewSize(width: nil, height: 5)]).sizes
            == [CGSize(width: 45, height: 15), .zero, CGSize(width: 45, height: 5)])
        // A grid offered everything across its tracks answers nothing.
        let grid = LazyVGrid(columns: [GridItem(.fixed(40)), GridItem(.fixed(20))]) { narrow; narrow }
        #expect(ask(grid, [.infinity, ProposedViewSize(width: 5, height: 5)]).sizes == [.zero, CGSize(width: 68, height: 15)])
    }

    @Test func aPriorityReachesThroughEffectsAndNotThroughLayout() {
        let p = Color.red.layoutPriority(3)
        #expect(priority(p.border(.red)) == [3])
        #expect(priority(p.background(.blue)) == [3])
        #expect(priority(p.offset(x: 3)) == [3])
        #expect(priority(p.scaleEffect(2)) == [3])
        #expect(priority(p.alignmentGuide(.leading) { _ in 3 }) == [3])
        #expect(priority(p.onGeometryChange(for: CGSize.self) { $0.size } action: { _ in }) == [3])
        #expect(priority(p.padding(3)) == [0])
        #expect(priority(p.padding(0)) == [0])
        #expect(priority(p.frame(width: 20)) == [0])
        #expect(priority(p.frame(maxWidth: .infinity)) == [0])
        #expect(priority(p.fixedSize()) == [0])
        #expect(priority(p.aspectRatio(1, contentMode: .fit)) == [0])
        #expect(priority(p.position(x: 3, y: 3)) == [0])
        #expect(priority(p.safeAreaInset(edge: .bottom) { Color.red }) == [0])
        #expect(priority(p.containerRelativeFrame(.horizontal)) == [0])
        #expect(priority(p.layoutPriority(1)) == [1])
        #expect(priority(p.padding(3).layoutPriority(2)) == [2])
    }

    @Test func aStackOfOneViewHasItsPriority() {
        let shown = [1].count == 1
        let p = Color.red.layoutPriority(3)
        #expect(priority(VStack { p }) == [3])
        #expect(priority(HStack { VStack { p } }) == [3])
        #expect(priority(ZStack { p; EmptyView() }) == [3])
        #expect(priority(AnyView(p)) == [3])
        #expect(priority(HStack { p; p }) == [0])
        #expect(priority(VStack { ForEach(0..<1, id: \.self) { _ in p } }) == [0])
        #expect(priority(VStack { if shown { p } }) == [0])
        #expect(priority(VStack { p.padding(2) }) == [0])
        #expect(priority(LazyVStack { p }) == [0])
        #expect(priority(Grid { p }) == [0])
        #expect(priority(First { p }) == [0])
        #expect(priority(ViewThatFits { p }) == [0])
        #expect(priority(Color.blue.overlay { p }) == [0])
    }

    @Test func aPileIsAsLargeAsItsHighestPriority() {
        #expect(ask(ZStack { Color.red.layoutPriority(1); Color.blue.frame(width: 200, height: 10) }, [ProposedViewSize(width: 100, height: 50), .unspecified]).sizes
            == [CGSize(width: 100, height: 50), CGSize(width: 10, height: 10)])
        #expect(ask(ZStack { Color.red.frame(width: 30, height: 40).layoutPriority(-1); Color.blue.frame(width: 50, height: 20).layoutPriority(-2) }, [.unspecified]).sizes == [CGSize(width: 30, height: 40)])
    }

    @Test func containersOfNothingAskForNoDistance() {
        let box = Color.red.frame(width: 5, height: 5)
        func distances(_ view: some View) -> [CGFloat] { ask(Group { view; box }).distances }   // above, below, before, after
        #expect(distances(HStack { }) == [0, 0, 0, 0])
        #expect(distances(ZStack { Spacer() }) == [0, 0, 0, 0])
        #expect(distances(HStack { Spacer() }) == [8, 8, 0, 0])
        #expect(distances(VStack { Spacer() }) == [0, 0, 8, 8])
        #expect(distances(VStack { box; Spacer() }) == [0, 8, 8, 8])
        #expect(distances(HStack { Spacer(); box }) == [8, 8, 8, 0])
        #expect(distances(Grid { }) == [0, 0, 0, 0])
        #expect(distances(Grid { GridRow { Spacer() } }) == [0, 0, 0, 0])
        #expect(distances(First { }) == [0, 0, 0, 0])
        #expect(distances(LazyVStack { }) == [8, 8, 8, 8])
        #expect(distances(HStack { box }) == [8, 8, 8, 8])
    }
}
