// A view that is also a layout, the shape of SwiftUI-Flow's `HFlow`/`VFlow` (Mlem lays out tags
// with it): a generic view over its content, made a `Layout` when the content is `EmptyView`, whose
// content-less initializer hands an empty `@ViewBuilder` closure to the one that takes content.
// The types are compiled on every platform, wasm included, because the build itself is half of
// what this checks; the layout runs where the headless runtime does.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

public struct ColumnFlowLayout: Layout {
    @usableFromInline let alignment: HorizontalAlignment
    @usableFromInline let itemSpacing: CGFloat?
    @usableFromInline let columnSpacing: CGFloat?

    @inlinable
    public init(alignment: HorizontalAlignment = .center, itemSpacing: CGFloat? = nil, columnSpacing: CGFloat? = nil) {
        self.alignment = alignment
        self.itemSpacing = itemSpacing
        self.columnSpacing = columnSpacing
    }

    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let spacing = (itemSpacing ?? 0) * CGFloat(max(0, sizes.count - 1))
        return CGSize(width: sizes.map(\.width).max() ?? 0, height: sizes.map(\.height).reduce(0, +) + spacing)
    }

    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            subview.place(at: CGPoint(x: bounds.minX, y: y), proposal: ProposedViewSize(size))
            y += size.height + (itemSpacing ?? 0)
        }
    }
}

@frozen
public struct ColumnFlow<Content: View>: View {
    @usableFromInline let layout: ColumnFlowLayout
    @usableFromInline let content: Content

    @inlinable
    public init(
        alignment: HorizontalAlignment = .center,
        itemSpacing: CGFloat? = nil,
        columnSpacing: CGFloat? = nil,
        justified: Bool = false,
        distributeItemsEvenly: Bool = false,
        @ViewBuilder content contentBuilder: () -> Content
    ) {
        content = contentBuilder()
        layout = ColumnFlowLayout(alignment: alignment, itemSpacing: itemSpacing, columnSpacing: columnSpacing)
    }

    @inlinable
    public var body: some View {
        layout {
            content
        }
    }
}

extension ColumnFlow: Animatable where Content == EmptyView {
    public typealias AnimatableData = EmptyAnimatableData
}

extension ColumnFlow: Layout where Content == EmptyView {
    @inlinable
    public init(
        alignment: HorizontalAlignment = .center,
        itemSpacing: CGFloat? = nil,
        columnSpacing: CGFloat? = nil,
        justified: Bool = false,
        distributeItemsEvenly: Bool = false
    ) {
        self.init(
            alignment: alignment,
            itemSpacing: itemSpacing,
            columnSpacing: columnSpacing,
            justified: justified,
            distributeItemsEvenly: distributeItemsEvenly
        ) {
            EmptyView()
        }
    }

    @inlinable
    public func sizeThatFits(proposal: ProposedViewSize, subviews: LayoutSubviews, cache: inout ()) -> CGSize {
        layout.sizeThatFits(proposal: proposal, subviews: subviews, cache: &cache)
    }

    @inlinable
    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: LayoutSubviews, cache: inout ()) {
        layout.placeSubviews(in: bounds, proposal: proposal, subviews: subviews, cache: &cache)
    }
}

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
