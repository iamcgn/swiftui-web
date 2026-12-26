// Built in the Swift 5 language mode, as SwiftUI-Flow is (Mlem lays out tags with its `HFlow` and
// `VFlow`): a view that is also a layout. The view is generic over its content and becomes a
// `Layout` when the content is `EmptyView`; its content-less initializer hands an empty
// `@ViewBuilder` closure to the one that takes content. A `View` in its primary declaration, the
// type is main-actor isolated while `Layout` is not, which this mode allows (Swift 6 rejects the
// conformance), as it does over Apple's SwiftUI. Mlem's copy stopped compiling for wasm with Swift
// 6.4.4 (a crash lowering that initializer), so building this module for wasm is half the check.
import SwiftUI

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

// PROBE (temporary, to find which shape crashes Swift 6.4.4's SILGen): the same type with the
// content-less initializer marked @MainActor, then with the closure passed by label.
@frozen
public struct ColumnFlowMainActorProbe<Content: View>: View {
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

extension ColumnFlowMainActorProbe: Animatable where Content == EmptyView {
    public typealias AnimatableData = EmptyAnimatableData
}

extension ColumnFlowMainActorProbe: Layout where Content == EmptyView {
    @inlinable @MainActor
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

@frozen
public struct ColumnFlowLabelProbe<Content: View>: View {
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

extension ColumnFlowLabelProbe: Animatable where Content == EmptyView {
    public typealias AnimatableData = EmptyAnimatableData
}

extension ColumnFlowLabelProbe: Layout where Content == EmptyView {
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
            distributeItemsEvenly: distributeItemsEvenly,
            content: { EmptyView() }
        )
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
