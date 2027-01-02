// Transaction.scrollTargetAnchor: a scroll position written in a transaction with an anchor
// aligns its target to that anchor instead of scrolling the least distance.
import Testing
import SwiftUI

@Observable
private final class AnchorModel {
    var id: Int? = 0
}

private struct AnchoredRows: View {
    let model: AnchorModel
    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                ForEach(0..<30, id: \.self) { index in
                    Color.blue.frame(width: 100, height: 20)._probe("row\(index)")
                }
            }
            .scrollTargetLayout()
        }
        .scrollPosition(id: Binding(get: { model.id }, set: { model.id = $0 }))
    }
}

@MainActor
private final class ProxyHolder {
    var proxy: ScrollViewProxy?
}

/// The same rows driven through a ScrollViewReader's proxy instead of a binding.
private struct ReaderRows: View {
    let holder: ProxyHolder
    var body: some View {
        ScrollViewReader { proxy in
            let _ = { holder.proxy = proxy }()
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(0..<30, id: \.self) { index in
                        Color.blue.frame(width: 100, height: 20)._probe("row\(index)").id(index)
                    }
                }
            }
        }
    }
}

@Observable
private final class GrowingModel {
    var count = 20
}

/// Rows that start at the bottom and keep to it as they grow (`defaultScrollAnchor` for size
/// changes).
private struct GrowingRows: View {
    let model: GrowingModel
    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                ForEach(0..<model.count, id: \.self) { index in
                    Color.blue.frame(width: 100, height: 20)._probe("row\(index)")
                }
            }
        }
        .defaultScrollAnchor(.bottom, for: .initialOffset)
        .defaultScrollAnchor(.bottom, for: .sizeChanges)
    }
}

@Suite @MainActor struct ScrollTargetAnchorTests {
    private let size = CGSize(width: 300, height: 200)

    @Test func aTransactionAnchorAlignsTheTarget() {
        let model = AnchorModel()
        let runtime = Runtime()
        runtime.mount(AnchoredRows(model: model))
        runtime.layout(in: size)
        var transaction = Transaction()
        transaction.scrollTargetAnchor = .top
        withTransaction(transaction) { model.id = 20 }
        runtime.layout(in: size)
        #expect(runtime.probeFrames["row20"]?.minY == 0)
        // Without one the next write scrolls the least distance again: row 27, already in view,
        // stays where it is rather than moving to the top.
        model.id = 27
        runtime.layout(in: size)
        #expect(runtime.probeFrames["row27"]?.minY == 140)
    }

    private func scrolled(_ scroll: (ScrollViewProxy) -> Void) -> CGRect? {
        let holder = ProxyHolder()
        let runtime = Runtime()
        runtime.mount(ReaderRows(holder: holder))
        runtime.layout(in: size)
        guard let proxy = holder.proxy else { return nil }
        scroll(proxy)
        runtime.layout(in: size)
        return runtime.probeFrames["row20"]
    }

    @Test func aTransactionAnchorAlignsAProxyScroll() {
        // Unanchored, row 20 scrolls the least distance: its bottom meets the viewport's.
        #expect(scrolled { $0.scrollTo(20) }?.minY == 180)
        // The transaction's anchor aligns it to the top, like an explicit anchor does.
        #expect(scrolled { proxy in withTransaction(\.scrollTargetAnchor, .top) { proxy.scrollTo(20) } }?.minY == 0)
        #expect(scrolled { $0.scrollTo(20, anchor: .top) }?.minY == 0)
        // An explicit anchor wins over the transaction's.
        #expect(scrolled { proxy in withTransaction(\.scrollTargetAnchor, .top) { proxy.scrollTo(20, anchor: .bottom) } }?.minY == 180)
    }

    /// Whether the scroll view is still decelerating after a fling and then a position update.
    private func stillDecelerating(_ update: (AnchorModel, ScrollViewProxy) -> Void) -> Bool? {
        let model = AnchorModel()
        let holder = ProxyHolder()
        let runtime = Runtime()
        runtime.mount(VStack(spacing: 0) {
            AnchoredRows(model: model).frame(height: 200)
            ReaderRows(holder: holder).frame(height: 200)
        })
        runtime.layout(in: CGSize(width: 300, height: 400))
        let scrolls = runtime.root.descendants(where: { $0 is _Scrollable }).compactMap { $0 as? _Scrollable }
        guard scrolls.count == 2, let proxy = holder.proxy else { return nil }
        for scroll in scrolls { scroll.beginMomentum(velocity: CGSize(width: 0, height: 400)) }
        update(model, proxy)
        runtime.layout(in: CGSize(width: 300, height: 400))
        // The view the update scrolled: the binding's or the proxy's.
        let moved = scrolls.filter { $0.contentOffset.y > 150 }
        guard moved.count == 1 else { return nil }
        return moved[0].isDecelerating
    }

    /// A scroll position update ends a fling, as a programmatic scroll does on Apple's
    /// platforms, unless its transaction sets `scrollPositionUpdatePreservesVelocity`, which
    /// Apple documents as keeping the scroll view's velocity through the update.
    @Test func aPositionUpdateKeepsTheVelocityOnlyWhenItsTransactionSaysSo() {
        let boundEnds = stillDecelerating { model, _ in model.id = 20 }
        let boundKeeps = stillDecelerating { model, _ in withTransaction(\.scrollPositionUpdatePreservesVelocity, true) { model.id = 20 } }
        let proxyEnds = stillDecelerating { _, proxy in proxy.scrollTo(20) }
        let proxyKeeps = stillDecelerating { _, proxy in withTransaction(\.scrollPositionUpdatePreservesVelocity, true) { proxy.scrollTo(20) } }
        #expect(boundEnds == false)
        #expect(boundKeeps == true)
        #expect(proxyEnds == false)
        #expect(proxyKeeps == true)
    }

    /// `scrollContentOffsetAdjustmentBehavior`: the scroll view keeps its bottom as its content
    /// grows (`.automatic`), and a transaction with `.disabled` keeps its offset instead, as
    /// Apple documents ("a scroll view will not adjust its content offset").
    @Test func aDisabledOffsetAdjustmentKeepsTheOffsetAsTheContentGrows() {
        func lastRowTop(adjusting: Bool) -> CGFloat? {
            let model = GrowingModel()
            let runtime = Runtime()
            runtime.mount(GrowingRows(model: model))
            runtime.layout(in: size)
            if adjusting {
                model.count = 25
            } else {
                withTransaction(\.scrollContentOffsetAdjustmentBehavior, .disabled) { model.count = 25 }
            }
            runtime.layout(in: size)
            return runtime.probeFrames["row19"]?.minY
        }
        let adjusted = lastRowTop(adjusting: true)
        let kept = lastRowTop(adjusting: false)
        // Row 19 was the last, at the bottom (180): five rows more push it up 100 points when
        // the bottom is kept, and leave it where it was when the offset is.
        #expect(adjusted == 80)
        #expect(kept == 180)
    }
}
