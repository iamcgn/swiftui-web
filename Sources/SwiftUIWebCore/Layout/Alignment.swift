/// A type that you use to create custom alignment guides.
public protocol AlignmentID {
    /// Calculates a default value for a custom alignment guide.
    static func defaultValue(in context: ViewDimensions) -> CGFloat

    /// Updates `value` with the next value in a merge of explicit guides. The default is the
    /// mean of the values (layout/guide-crossing `m`, `n`, macOS 27.0.1: guides of 10 and 4 in
    /// one column give 7).
    static func _combineExplicit(childValue: CGFloat, _ n: Int, into parentValue: inout CGFloat?)
}

extension AlignmentID {
    public static func _combineExplicit(childValue: CGFloat, _ n: Int, into parentValue: inout CGFloat?) {
        parentValue = parentValue.map { ($0 * CGFloat(n) + childValue) / CGFloat(n + 1) } ?? childValue
    }
}

/// Identity of an alignment guide: the `AlignmentID` type plus the axis it applies to.
package struct AlignmentKey: Hashable, @unchecked Sendable {
    package let id: ObjectIdentifier
    package let axis: Axis
    package let type: any AlignmentID.Type

    package init(_ type: any AlignmentID.Type, axis: Axis) {
        self.id = ObjectIdentifier(type)
        self.axis = axis
        self.type = type
    }

    package static func == (lhs: AlignmentKey, rhs: AlignmentKey) -> Bool { lhs.id == rhs.id && lhs.axis == rhs.axis }

    /// Whether this is one of SwiftUI's own edge or centre guides. An explicit value for one of
    /// those reaches only the container that aligns the view; it does not cross a stack to
    /// whatever aligns the stack. A guide with an `AlignmentID` of the app's own does
    /// (layout/guide-crossing, macOS 27.0.1).
    package var isEdgeOrCentre: Bool {
        id == ObjectIdentifier(HorizontalAlignment._Leading.self) || id == ObjectIdentifier(HorizontalAlignment._HCenter.self)
            || id == ObjectIdentifier(HorizontalAlignment._Trailing.self) || id == ObjectIdentifier(VerticalAlignment._Top.self)
            || id == ObjectIdentifier(VerticalAlignment._VCenter.self) || id == ObjectIdentifier(VerticalAlignment._Bottom.self)
    }

    /// Merges children's explicit values by the alignment's own rule (the mean unless its
    /// `AlignmentID` says otherwise); nil when there are none.
    package func merged(_ values: [CGFloat]) -> CGFloat? {
        var result: CGFloat?
        for (n, value) in values.enumerated() { type._combineExplicit(childValue: value, n, into: &result) }
        return result
    }
    package func hash(into hasher: inout Hasher) { hasher.combine(id); hasher.combine(axis) }
}

/// An alignment position along the horizontal axis.
public struct HorizontalAlignment: Equatable, Hashable, Sendable {
    package let key: AlignmentKey

    /// Creates a custom horizontal alignment of the specified type.
    public init(_ id: AlignmentID.Type) {
        key = AlignmentKey(id, axis: .horizontal)
    }

    public static let leading = HorizontalAlignment(_Leading.self)
    public static let center = HorizontalAlignment(_HCenter.self)
    public static let trailing = HorizontalAlignment(_Trailing.self)
    /// Where a list row's separator starts: guides of their own, so an explicit value crosses
    /// the row's stacks to the list. Without one the list starts the line at the row's first
    /// text on iOS (ios/list/separator-leading).
    public static let listRowSeparatorLeading = HorizontalAlignment(_ListRowSeparatorLeading.self)
    public static let listRowSeparatorTrailing = HorizontalAlignment(_ListRowSeparatorTrailing.self)

    package enum _ListRowSeparatorLeading: AlignmentID {
        public static func defaultValue(in context: ViewDimensions) -> CGFloat { 0 }
    }
    package enum _ListRowSeparatorTrailing: AlignmentID {
        public static func defaultValue(in context: ViewDimensions) -> CGFloat { context.width }
    }

    package enum _Leading: AlignmentID {
        public static func defaultValue(in context: ViewDimensions) -> CGFloat { 0 }
    }
    package enum _HCenter: AlignmentID {
        public static func defaultValue(in context: ViewDimensions) -> CGFloat { context.width / 2 }
    }
    package enum _Trailing: AlignmentID {
        public static func defaultValue(in context: ViewDimensions) -> CGFloat { context.width }
    }
}

/// An alignment position along the vertical axis.
public struct VerticalAlignment: Equatable, Hashable, Sendable {
    package let key: AlignmentKey

    /// Creates a custom vertical alignment of the specified type.
    public init(_ id: AlignmentID.Type) {
        key = AlignmentKey(id, axis: .vertical)
    }

    public static let top = VerticalAlignment(_Top.self)
    public static let center = VerticalAlignment(_VCenter.self)
    public static let bottom = VerticalAlignment(_Bottom.self)
    public static let firstTextBaseline = VerticalAlignment(_FirstTextBaseline.self)
    public static let lastTextBaseline = VerticalAlignment(_LastTextBaseline.self)

    package enum _Top: AlignmentID {
        public static func defaultValue(in context: ViewDimensions) -> CGFloat { 0 }
    }
    package enum _VCenter: AlignmentID {
        public static func defaultValue(in context: ViewDimensions) -> CGFloat { context.height / 2 }
    }
    package enum _Bottom: AlignmentID {
        public static func defaultValue(in context: ViewDimensions) -> CGFloat { context.height }
    }
    /// Views without text report their bottom edge, as SwiftUI does.
    package enum _FirstTextBaseline: AlignmentID {
        public static func defaultValue(in context: ViewDimensions) -> CGFloat { context.height }
    }
    package enum _LastTextBaseline: AlignmentID {
        public static func defaultValue(in context: ViewDimensions) -> CGFloat { context.height }
    }
}

/// An alignment in both axes.
@frozen
public struct Alignment: Equatable, Hashable, Sendable {
    public var horizontal: HorizontalAlignment
    public var vertical: VerticalAlignment

    @inlinable
    public init(horizontal: HorizontalAlignment, vertical: VerticalAlignment) {
        self.horizontal = horizontal
        self.vertical = vertical
    }

    public static let center = Alignment(horizontal: .center, vertical: .center)
    public static let leading = Alignment(horizontal: .leading, vertical: .center)
    public static let trailing = Alignment(horizontal: .trailing, vertical: .center)
    public static let top = Alignment(horizontal: .center, vertical: .top)
    public static let bottom = Alignment(horizontal: .center, vertical: .bottom)
    public static let topLeading = Alignment(horizontal: .leading, vertical: .top)
    public static let topTrailing = Alignment(horizontal: .trailing, vertical: .top)
    public static let bottomLeading = Alignment(horizontal: .leading, vertical: .bottom)
    public static let bottomTrailing = Alignment(horizontal: .trailing, vertical: .bottom)
    public static let centerFirstTextBaseline = Alignment(horizontal: .center, vertical: .firstTextBaseline)
    public static let centerLastTextBaseline = Alignment(horizontal: .center, vertical: .lastTextBaseline)
    public static let leadingFirstTextBaseline = Alignment(horizontal: .leading, vertical: .firstTextBaseline)
    public static let leadingLastTextBaseline = Alignment(horizontal: .leading, vertical: .lastTextBaseline)
    public static let trailingFirstTextBaseline = Alignment(horizontal: .trailing, vertical: .firstTextBaseline)
    public static let trailingLastTextBaseline = Alignment(horizontal: .trailing, vertical: .lastTextBaseline)
}

extension HorizontalAlignment {
    /// Merges explicit alignment values the way a stack merges its children's guides (the
    /// alignment's own rule: the mean for the built-in ones).
    public func combineExplicit<S: Sequence>(_ values: S) -> CGFloat? where S.Element == CGFloat? {
        [.leading, .center, .trailing].contains(self) ? _mean(values) : _combineExplicit(values, type: key.type)
    }
}

extension VerticalAlignment {
    /// Merges explicit alignment values (the mean for most; the first baseline takes the
    /// smallest, the last baseline the largest; a custom alignment by its `AlignmentID`'s rule).
    public func combineExplicit<S: Sequence>(_ values: S) -> CGFloat? where S.Element == CGFloat? {
        if self == .firstTextBaseline { return values.compactMap { $0 }.min() }
        if self == .lastTextBaseline { return values.compactMap { $0 }.max() }
        return [.top, .center, .bottom].contains(self) ? _mean(values) : _combineExplicit(values, type: key.type)
    }
}

private func _mean<S: Sequence>(_ values: S) -> CGFloat? where S.Element == CGFloat? {
    let present = values.compactMap { $0 }
    return present.isEmpty ? nil : present.reduce(0, +) / CGFloat(present.count)
}

private func _combineExplicit<S: Sequence>(_ values: S, type: any AlignmentID.Type) -> CGFloat? where S.Element == CGFloat? {
    var result: CGFloat?
    var n = 0
    for case let value? in values {
        type._combineExplicit(childValue: value, n, into: &result)
        n += 1
    }
    return result
}
