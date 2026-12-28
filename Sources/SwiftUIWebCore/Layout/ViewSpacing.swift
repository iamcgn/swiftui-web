/// A collection of the geometric spacing preferences of a view.
///
/// Modelled on SwiftUI's internal `Spacing`: each edge carries minima per *category*. The
/// distance between two neighbours is the largest minimum over the categories both declare
/// for the facing edges; with no category in common the distance is 0 (which is how `Spacer`
/// hugs its neighbours). Plain views declare the default category at 8 points; text views add
/// font-derived categories (measured per platform from goldens, step 6).
public struct ViewSpacing: Sendable, Equatable {
    package enum Category: Hashable, Sendable {
        case textToText
        case textBaseline
        case edgeBelowText
        case edgeAboveText
        /// A distance that replaces the other categories next to anything but a text (macOS
        /// 27's checkbox: 6 from a button's 8 and a pop-up button's 8.15 alike).
        case fixed
        /// The distance a view keeps from a `fixed` neighbour instead of that neighbour's own
        /// (macOS 27: a form's labelled pop-up or stepper row stays 4.74 under a checkbox and
        /// 8.15 above one, as a text does; form/toggle-rows).
        case keepsOwn
    }

    package struct Key: Hashable, Sendable {
        package let category: Category?
        package let edge: Edge

        package init(category: Category?, edge: Edge) {
            self.category = category
            self.edge = edge
        }
    }

    package var minima: [Key: CGFloat]

    /// The default spacing between sibling views on this platform.
    package static let defaultDistance: CGFloat = 8

    /// A view spacing instance that contains zero on all edges.
    public static let zero = ViewSpacing(uniform: 0)

    /// Initializes an instance with default spacing values: the default category on every edge,
    /// plus zero for the text-edge categories so a text neighbour's font-derived distance wins.
    public init() {
        self.init(uniform: Self.defaultDistance)
        self[.edgeBelowText, .top] = 0
        self[.edgeAboveText, .bottom] = 0
    }

    /// Spacing of a text run (see `FontMetrics`).
    package static func text(_ metrics: FontMetrics) -> ViewSpacing {
        var spacing = ViewSpacing(minima: [:])
        spacing[nil, .leading] = Self.defaultDistance
        spacing[nil, .trailing] = Self.defaultDistance
        spacing[.edgeBelowText, .bottom] = metrics.spacingBelow
        spacing[.edgeAboveText, .top] = metrics.spacingAbove
        // Between two text runs the lower run's value applies (measured: largeTitle over body
        // gives body's 1.0, body over largeTitle gives largeTitle's 1.5), so only the top edge
        // carries it.
        spacing[.textToText, .bottom] = 0
        spacing[.textToText, .top] = metrics.textToText
        return spacing
    }

    package init(minima: [Key: CGFloat]) {
        self.minima = minima
    }

    package init(uniform value: CGFloat) {
        minima = [:]
        for edge in Edge.allCases { minima[Key(category: nil, edge: edge)] = value }
    }

    package subscript(category: Category?, edge: Edge) -> CGFloat? {
        get { minima[Key(category: category, edge: edge)] }
        set { minima[Key(category: category, edge: edge)] = newValue }
    }

    /// Gets the preferred spacing distance along the specified axis to the view that returns a
    /// specified spacing preference.
    public func distance(to next: ViewSpacing, along axis: Axis) -> CGFloat {
        let (selfEdge, nextEdge): (Edge, Edge) = axis == .horizontal ? (.trailing, .leading) : (.bottom, .top)
        // A fixed distance on either side wins unless the other side is a text (which declares
        // no default category on that edge and keeps its font's distance).
        let ownFixed = minima[Key(category: .fixed, edge: selfEdge)], nextFixed = next.minima[Key(category: .fixed, edge: nextEdge)]
        if ownFixed != nil, nextFixed == nil, let kept = next.minima[Key(category: .keepsOwn, edge: nextEdge)] { return kept }
        if nextFixed != nil, ownFixed == nil, let kept = minima[Key(category: .keepsOwn, edge: selfEdge)] { return kept }
        if let ownFixed, nextFixed != nil || next.minima[Key(category: nil, edge: nextEdge)] != nil { return max(ownFixed, nextFixed ?? 0) }
        if let nextFixed, minima[Key(category: nil, edge: selfEdge)] != nil { return nextFixed }
        var result: CGFloat?
        for (key, value) in minima where key.edge == selfEdge {
            guard let other = next.minima[Key(category: key.category, edge: nextEdge)] else { continue }
            let candidate = max(value, other)
            result = result.map { max($0, candidate) } ?? candidate
        }
        return result ?? 0
    }

    /// Merges the spacing preferences of another spacing instance with this instance for a
    /// specified set of edges.
    public mutating func formUnion(_ other: ViewSpacing, edges: Edge.Set = .all) {
        for (key, value) in other.minima where edges.contains(key.edge) {
            minima[key] = minima[key].map { max($0, value) } ?? value
        }
    }

    /// Gets a new value that merges the spacing preferences of another spacing instance with
    /// this instance for a specified set of edges.
    public func union(_ other: ViewSpacing, edges: Edge.Set = .all) -> ViewSpacing {
        var copy = self
        copy.formUnion(other, edges: edges)
        return copy
    }
}
