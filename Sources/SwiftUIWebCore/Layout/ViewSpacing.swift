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
        /// Marks an edge of a spacing made with the public `init()` and not merged with a
        /// view's since: it is the default distance from anything, a text included (measured,
        /// `customlayout/properties`).
        case unset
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

    /// Initializes an instance with default spacing values: a plain view's, with every edge
    /// marked as unset until a view's spacing is merged into it.
    public init() {
        self = Self.plain
        for edge in Edge.allCases { self[.unset, edge] = Self.defaultDistance }
    }

    /// A plain view's spacing: the default category on every edge, plus zero for the
    /// text-edge categories so a text neighbour's font-derived distance wins.
    package static let plain: ViewSpacing = {
        var spacing = ViewSpacing(uniform: defaultDistance)
        spacing[.edgeBelowText, .top] = 0
        spacing[.edgeAboveText, .bottom] = 0
        return spacing
    }()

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

    /// Spacing of a system symbol: a text's categories, with distances of its own and none for a
    /// text beside it. The one below a view is how far the symbol hangs below the baseline less
    /// 0.08722 of the point size, the one above a point more; the image scales have factors of
    /// their own. All four numbers are fitted: 468 sizes on macOS 27.0.1 (to whole points, a
    /// window at 1x) and 41 on iOS 27.2 at 2x, to the half points kept here.
    package static func symbol(descent: CGFloat, pointSize: CGFloat, scale: Image.Scale) -> ViewSpacing {
        let factor: CGFloat = scale == .small ? 0.0685 : scale == .large ? 0.1126 : 0.08722
        let above = descent - (pointSize * factor * 2).rounded() / 2
        var spacing = ViewSpacing(minima: [:])
        spacing[nil, .leading] = Self.defaultDistance
        spacing[nil, .trailing] = Self.defaultDistance
        spacing[.edgeAboveText, .top] = above
        spacing[.edgeBelowText, .bottom] = above + 1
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
        if minima[Key(category: .unset, edge: selfEdge)] != nil || next.minima[Key(category: .unset, edge: nextEdge)] != nil {
            return Self.defaultDistance
        }
        // A fixed distance on either side wins unless the other side is a text (which declares
        // no default category on that edge and keeps its font's distance).
        let ownFixed = minima[Key(category: .fixed, edge: selfEdge)], nextFixed = next.minima[Key(category: .fixed, edge: nextEdge)]
        if ownFixed != nil, nextFixed == nil, let kept = next.minima[Key(category: .keepsOwn, edge: nextEdge)] { return kept }
        if nextFixed != nil, ownFixed == nil, let kept = minima[Key(category: .keepsOwn, edge: selfEdge)] { return kept }
        if let ownFixed, nextFixed != nil || next.minima[Key(category: nil, edge: nextEdge)] != nil { return max(ownFixed, nextFixed ?? 0) }
        if let nextFixed, minima[Key(category: nil, edge: selfEdge)] != nil { return nextFixed }
        // What both sides say of a text goes before the default distance: a row of a text and a
        // box stands the text's 4.74 below another box, not 8 (macOS 27.0.1 and iOS 27.2,
        // `layout/spacing-mixed`: 5.94 below one with a caption on iOS).
        var result: CGFloat?
        for (key, value) in minima where key.edge == selfEdge && key.category != nil {
            guard let other = next.minima[Key(category: key.category, edge: nextEdge)] else { continue }
            // A plain view's zero gives way to any distance, one below zero too: a minus sign
            // reaches 4 over the box above it (`layout/spacing-symbols`).
            let candidate = value == 0 ? other : other == 0 ? value : max(value, other)
            result = result.map { max($0, candidate) } ?? candidate
        }
        if let result { return result }
        guard let own = minima[Key(category: nil, edge: selfEdge)], let other = next.minima[Key(category: nil, edge: nextEdge)] else { return 0 }
        return max(own, other)
    }

    /// Merges the spacing preferences of another spacing instance with this instance for a
    /// specified set of edges.
    public mutating func formUnion(_ other: ViewSpacing, edges: Edge.Set = .all) {
        for (key, value) in other.minima where edges.contains(key.edge) && key.category != .unset {
            minima[key] = minima[key].map { max($0, value) } ?? value
        }
        // An edge stays unset only while everything merged into it is.
        for edge in Edge.allCases where edges.contains(edge) && other.minima[Key(category: .unset, edge: edge)] == nil {
            minima[Key(category: .unset, edge: edge)] = nil
        }
    }

    /// Gives `edges` a plain view's distances, whatever was asked for there; an edge that asks
    /// for nothing still does (a framed pile of spacers touches its neighbours).
    package mutating func makePlain(_ edges: Edge.Set) {
        for edge in Edge.allCases where edges.contains(edge) && minima.keys.contains(where: { $0.edge == edge }) {
            minima = minima.filter { $0.key.edge != edge }
            for (key, value) in Self.plain.minima where key.edge == edge { minima[key] = value }
        }
    }

    /// What a frame of some height does: both edges above and below become a plain view's when
    /// either asks for anything (a column of a text over a spacer stands 8 from what follows it
    /// in a frame), and neither does when neither did (a column of only a spacer).
    package mutating func makePlainVertically() {
        guard minima.keys.contains(where: { $0.edge == .top || $0.edge == .bottom }) else { return }
        minima = minima.filter { $0.key.edge != .top && $0.key.edge != .bottom }
        for (key, value) in Self.plain.minima where key.edge == .top || key.edge == .bottom { minima[key] = value }
    }

    /// Gets a new value that merges the spacing preferences of another spacing instance with
    /// this instance for a specified set of edges.
    public func union(_ other: ViewSpacing, edges: Edge.Set = .all) -> ViewSpacing {
        var copy = self
        copy.formUnion(other, edges: edges)
        return copy
    }
}
