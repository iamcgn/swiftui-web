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
}
