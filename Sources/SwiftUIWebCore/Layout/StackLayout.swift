// The stack algorithm SwiftUI documents and that black-box measurements confirm: along the
// stack axis, children are sized from least to most flexible (flexibility = size at an infinite
// proposal minus size at a zero proposal), each proposed an equal share of the remaining space;
// higher `layoutPriority` groups are sized first, with lower groups guaranteed their minimum.
// Spacers stand aside: their minimum lengths are reserved while the other children are sized,
// and they share what is left (`pressure/spacer-*`, 2026-09-05: a text next to a default Spacer
// in a 130 pt column is proposed 50 − 8, next to `Spacer(minLength: 30)` 50 − 30).
// Across the axis, children align on the requested guide and the stack spans their union.

package struct StackChildMeasurement {
    package let index: Int
    package let minimum: CGFloat
    package let maximum: CGFloat
    /// The size at the infinite proposal, whole: a child whose share is at least its maximum
    /// takes this (see `distribute`).
    package let maximumSize: CGSize
    package let priority: Double
    /// Never below zero: a child that answers less to an endless offer than to none (a lazy grid
    /// across its tracks) counts as one of a fixed size (`layout/stack-shrinking-order`).
    package var flexibility: CGFloat { max(0, maximum - minimum) }
}

@MainActor
package enum StackLayoutEngine {
    /// Distances between adjacent children (count - 1 entries).
    /// What a stack asks of its neighbours: along its own axis the first child's preference
    /// before it and the last child's after it, across it every child's merged (a pile, with no
    /// axis, merges all four edges). An edge no child speaks for asks for nothing and gets
    /// nothing, as beside a `Spacer`: an empty stack, or the top of a pile of spacers, touches
    /// its neighbour. Across its axis a stack of only spacers stands the default distance from
    /// anything, a text included; beside another child its spacers say nothing, so a row of a
    /// text and a spacer is a text to its neighbours (macOS 27.0.1, `layout/spacing-reach`).
    package static func spacing(of subviews: LayoutSubviews, axis: Axis? = nil) -> ViewSpacing {
        var spacing = ViewSpacing(minima: [:])
        let (before, after): (Edge.Set, Edge.Set) = axis == .vertical ? (.top, .bottom) : (.leading, .trailing)
        for (index, subview) in subviews.enumerated() {
            var edges: Edge.Set = .all
            if axis != nil {
                if index != 0 { edges.subtract(before) }
                if index != subviews.count - 1 { edges.subtract(after) }
            }
            spacing.formUnion(subview.spacing, edges: edges)
        }
        if let axis, !subviews.isEmpty, subviews.allSatisfy(\.isSpacer) {
            spacing.formUnion(ViewSpacing.plain, edges: axis == .horizontal ? .vertical : .horizontal)
            for edge in axis == .horizontal ? [Edge.top, .bottom] : [.leading, .trailing] { spacing[.unset, edge] = ViewSpacing.defaultDistance }
        }
        return spacing
    }

    package static func spacings(_ subviews: LayoutSubviews, axis: Axis, explicit: CGFloat?) -> [CGFloat] {
        guard subviews.count > 1 else { return [] }
        if let explicit { return Array(repeating: explicit, count: subviews.count - 1) }
        return (1..<subviews.count).map { subviews[$0 - 1].spacing.distance(to: subviews[$0].spacing, along: axis) }
    }

    /// Sizes for every child along `axis`, distributing `available` (already net of spacing).
    package static func distribute(_ subviews: LayoutSubviews, axis: Axis, available: CGFloat,
                                   crossProposal: CGFloat?) -> [CGSize] {
        distributeWithOffers(subviews, axis: axis, available: available, crossProposal: crossProposal).sizes
    }

    /// The sizes, and for each child that was offered a share of the length, that share: the
    /// stack places the child with the same offer (layout/stack-offer). A child that answers
    /// less than its share and would answer something else again if offered its own answer (a
    /// grid with flexible cells, a custom layout) is laid out for the share, as SwiftUI does;
    /// offering it its answer a second time laid it out narrower than the size the stack had
    /// counted for it.
    package static func distributeWithOffers(_ subviews: LayoutSubviews, axis: Axis, available: CGFloat,
                                             crossProposal: CGFloat?) -> (sizes: [CGSize], offers: [CGFloat?]) {
        var sizes = Array(repeating: CGSize.zero, count: subviews.count)
        var offers = [CGFloat?](repeating: nil, count: subviews.count)
        var zero = ProposedViewSize.unspecified, infinite = ProposedViewSize.unspecified
        zero[axis] = 0
        infinite[axis] = .infinity
        zero[axis.perpendicular] = crossProposal
        infinite[axis.perpendicular] = crossProposal
        // Spacers stand aside: their minimums are reserved while the others are sized.
        var spacers: [(position: Int, minimum: CGFloat)] = []
        var measurements: [StackChildMeasurement] = []
        for (position, subview) in subviews.enumerated() {
            if subview.isSpacer {
                spacers.append((position, subview.sizeThatFits(zero)[axis]))
            } else {
                let maximumSize = subview.sizeThatFits(infinite)
                measurements.append(StackChildMeasurement(
                    index: position,
                    minimum: subview.sizeThatFits(zero)[axis],
                    maximum: maximumSize[axis],
                    maximumSize: maximumSize,
                    priority: subview.priority))
            }
        }
        let reserved = spacers.reduce(0) { $0 + $1.minimum }
        // Priority groups, highest first.
        let priorities = Set(measurements.map(\.priority)).sorted(by: >)
        var remaining = max(0, available - reserved)
        for (groupIndex, priority) in priorities.enumerated() {
            let group = measurements.filter { $0.priority == priority }
            let lowerMinimum = priorities[(groupIndex + 1)...].reduce(CGFloat(0)) { sum, p in
                sum + measurements.filter { $0.priority == p }.reduce(0) { $0 + $1.minimum }
            }
            var groupAvailable = max(0, remaining - lowerMinimum)
            // Among children that grow without end the one that needs most is served first, as
            // though "without end" were one large length its least size is taken from: beside
            // two colours in 90 a colour of 40 at least is 40 wherever it stands and the others
            // 25 each, not three shares of 30 and 10 over. Children of the same bounded
            // flexibility are served in order (layout/stack-flex-order).
            let ordered = group.enumerated().sorted { a, b in
                if a.element.flexibility == b.element.flexibility {
                    if a.element.flexibility == .infinity, a.element.minimum != b.element.minimum { return a.element.minimum > b.element.minimum }
                    return a.offset < b.offset
                }
                return a.element.flexibility < b.element.flexibility
            }.map(\.element)
            for (k, measurement) in ordered.enumerated() {
                let share = groupAvailable / CGFloat(ordered.count - k)
                let size: CGSize
                if measurement.maximum.isFinite, measurement.minimum == measurement.maximum
                    || (share >= measurement.maximum && isBounded(subviews[measurement.index], axis: axis, maximum: measurement.maximum, crossProposal: crossProposal)) {
                    // A child of one size (its zero and infinite answers agree: a text that
                    // cannot wrap further, an image, a fixed frame, a row of them), or a bounded
                    // child offered at least what it takes when offered everything, takes the
                    // infinite probe's answer, already measured. The share itself is not
                    // proposed: it is a fraction of what the siblings left, a different number
                    // for every child, every pass and every change of a sibling's size, and a
                    // proposal nothing memoises (a stack placed at its own ideal length gave
                    // every comment of Ember's thread a fresh height every time a lazy row
                    // appeared, and the row's whole subtree was measured again for it).
                    size = measurement.maximumSize
                } else {
                    var proposal = ProposedViewSize.unspecified
                    proposal[axis] = share
                    proposal[axis.perpendicular] = crossProposal
                    let subview = subviews[measurement.index]
                    if subview.node.runtime.profileLayout {
                        let why = share < measurement.maximum ? "share \(share) < max \(measurement.maximum), min \(measurement.minimum)" : "unbounded"
                        subview.node.runtime.shareProbes["\(subview.node.nodeDescription.prefix(40)) in \(subview.container.nodeDescription.prefix(30)) [\(axis)]: \(why)", default: 0] += 1
                    }
                    size = subview.sizeThatFits(proposal)
                    offers[measurement.index] = share
                }
                sizes[measurement.index] = size
                groupAvailable = max(0, groupAvailable - size[axis])
            }
            remaining = groupAvailable + lowerMinimum
        }
        // The spacers share what the others left.
        if !spacers.isEmpty {
            let used = measurements.reduce(CGFloat(0)) { $0 + sizes[$1.index][axis] }
            var leftover = max(0, available - used)
            for (k, spacer) in spacers.enumerated() {
                var proposal = ProposedViewSize.unspecified
                proposal[axis] = leftover / CGFloat(spacers.count - k)
                proposal[axis.perpendicular] = crossProposal
                let size = subviews[spacer.position].sizeThatFits(proposal)
                sizes[spacer.position] = size
                leftover = max(0, leftover - size[axis])
            }
        }
        return (sizes, offers)
    }

    /// A length no layout proposes in earnest: a child's answer to it tells a bounded view (a
    /// text, an image, a stack of them — the answer is its maximum) from one that takes any
    /// finite proposal and reports a default when offered infinity (a slider, a text field, a
    /// gauge, a text editor: the answer is the length). The probe is the same every time, so
    /// it is measured once per child and memoised like the zero and infinite ones.
    package static let boundednessProbe: CGFloat = 1_000_000

    /// Whether `subview` takes no more than `maximum` along `axis` for any finite proposal.
    private static func isBounded(_ subview: LayoutSubview, axis: Axis, maximum: CGFloat, crossProposal: CGFloat?) -> Bool {
        var probe = ProposedViewSize.unspecified
        probe[axis] = boundednessProbe
        probe[axis.perpendicular] = crossProposal
        return subview.sizeThatFits(probe)[axis] == maximum
    }

    /// Ideal sizes (unspecified proposal along the axis).
    package static func idealSizes(_ subviews: LayoutSubviews, axis: Axis, crossProposal: CGFloat?) -> [CGSize] {
        subviews.map { subview in
            var proposal = ProposedViewSize.unspecified
            proposal[axis.perpendicular] = crossProposal
            return subview.sizeThatFits(proposal)
        }
    }

    package struct CrossExtent {
        package let size: CGFloat
        /// Position of the alignment guide within the stack's cross extent.
        package let guide: CGFloat
    }

    /// Cross-axis extent so that every child's `guide` lines up.
    package static func crossExtent(_ dimensions: [ViewDimensions], guide key: AlignmentKey, axis: Axis) -> CrossExtent {
        var before: CGFloat = 0, after: CGFloat = 0
        for dims in dimensions {
            let g = dims[key]
            before = max(before, g)
            after = max(after, dims.size[axis.perpendicular] - g)
        }
        return CrossExtent(size: before + after, guide: before)
    }
}

/// A horizontal container that you can use in conditional layouts.
@frozen
public struct HStackLayout: Sendable {
    public var alignment: VerticalAlignment
    public var spacing: CGFloat?

    public init(alignment: VerticalAlignment = .center, spacing: CGFloat? = nil) {
        self.alignment = alignment
        self.spacing = spacing
    }
}

extension HStackLayout: Layout {

    public static var layoutProperties: LayoutProperties {
        var properties = LayoutProperties()
        properties.stackOrientation = .horizontal
        return properties
    }

    /// A stack asks for what its children ask for and adds nothing of its own, so a row, a column
    /// or a pile of texts keeps a text's distance from a plain view (4.74 below a divider on
    /// macOS, not 8), and a column whose last child is a plain view stands 8 above what follows
    /// whatever texts it holds (layout/spacing-frames, ios/layout/spacing-frames).
    public func spacing(subviews: Subviews, cache: inout Void) -> ViewSpacing { onMain { StackLayoutEngine.spacing(of: subviews, axis: .horizontal) } }

    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
        onMain { _StackAxisLayout.sizeThatFits(axis: .horizontal, guide: alignment.key, spacing: spacing,
                                      proposal: proposal, subviews: subviews) }
    }

    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        onMain { _StackAxisLayout.placeSubviews(axis: .horizontal, guide: alignment.key, spacing: spacing,
                                       in: bounds, proposal: proposal, subviews: subviews) }
    }

    public func explicitAlignment(of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize,
                                  subviews: Subviews, cache: inout Void) -> CGFloat? {
        onMain { _StackAxisLayout.explicitCrossAlignment(axis: .horizontal, stackGuide: alignment.key, guide: guide.key,
                                                spacing: spacing, proposal: proposal, subviews: subviews) }
    }

    public func explicitAlignment(of guide: HorizontalAlignment, in bounds: CGRect, proposal: ProposedViewSize,
                                  subviews: Subviews, cache: inout Void) -> CGFloat? {
        onMain { _StackAxisLayout.explicitAxisAlignment(axis: .horizontal, stackGuide: alignment.key, guide: guide.key,
                                               spacing: spacing, in: bounds, proposal: proposal, subviews: subviews) }
    }

    public typealias AnimatableData = EmptyAnimatableData
}

/// A vertical container that you can use in conditional layouts.
@frozen
public struct VStackLayout: Sendable {
    public var alignment: HorizontalAlignment
    public var spacing: CGFloat?

    public init(alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil) {
        self.alignment = alignment
        self.spacing = spacing
    }
}

extension VStackLayout: Layout {

    public static var layoutProperties: LayoutProperties {
        var properties = LayoutProperties()
        properties.stackOrientation = .vertical
        return properties
    }

    /// A stack asks for what its children ask for and adds nothing of its own, so a row, a column
    /// or a pile of texts keeps a text's distance from a plain view (4.74 below a divider on
    /// macOS, not 8), and a column whose last child is a plain view stands 8 above what follows
    /// whatever texts it holds (layout/spacing-frames, ios/layout/spacing-frames).
    public func spacing(subviews: Subviews, cache: inout Void) -> ViewSpacing { onMain { StackLayoutEngine.spacing(of: subviews, axis: .vertical) } }

    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
        onMain { _StackAxisLayout.sizeThatFits(axis: .vertical, guide: alignment.key, spacing: spacing,
                                      proposal: proposal, subviews: subviews) }
    }

    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        onMain { _StackAxisLayout.placeSubviews(axis: .vertical, guide: alignment.key, spacing: spacing,
                                       in: bounds, proposal: proposal, subviews: subviews) }
    }

    public func explicitAlignment(of guide: HorizontalAlignment, in bounds: CGRect, proposal: ProposedViewSize,
                                  subviews: Subviews, cache: inout Void) -> CGFloat? {
        onMain { _StackAxisLayout.explicitCrossAlignment(axis: .vertical, stackGuide: alignment.key, guide: guide.key,
                                                spacing: spacing, proposal: proposal, subviews: subviews) }
    }

    public func explicitAlignment(of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize,
                                  subviews: Subviews, cache: inout Void) -> CGFloat? {
        onMain { _StackAxisLayout.explicitAxisBaseline(axis: .vertical, stackGuide: alignment.key, guide: guide.key,
                                              spacing: spacing, in: bounds, proposal: proposal, subviews: subviews) }
    }

    public typealias AnimatableData = EmptyAnimatableData
}

/// An overlaying container that you can use in conditional layouts.
@frozen
public struct ZStackLayout: Sendable {
    public var alignment: Alignment

    public init(alignment: Alignment = .center) {
        self.alignment = alignment
    }
}

extension ZStackLayout: Layout {

    /// A stack asks for what its children ask for and adds nothing of its own, so a row, a column
    /// or a pile of texts keeps a text's distance from a plain view (4.74 below a divider on
    /// macOS, not 8), and a column whose last child is a plain view stands 8 above what follows
    /// whatever texts it holds (layout/spacing-frames, ios/layout/spacing-frames).
    public func spacing(subviews: Subviews, cache: inout Void) -> ViewSpacing { onMain { StackLayoutEngine.spacing(of: subviews) } }

    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) -> CGSize {
        onMain { size(proposal: proposal, subviews: subviews) }
    }

    /// A pile is as large as its children of the highest layout priority; the others, however
    /// large, are only lined up with them (measured on macOS 27.0.1, `layout/pile-priority`: a
    /// colour with `layoutPriority(1)` over a 200 x 10 box is 100 x 50 in 100 x 50, not 200).
    @MainActor private func sizing(_ subviews: Subviews) -> [LayoutSubview] {
        let top = subviews.map(\.priority).max() ?? 0
        return subviews.filter { $0.priority == top }
    }

    @MainActor private func size(proposal: ProposedViewSize, subviews: Subviews) -> CGSize {
        let dimensions = sizing(subviews).map { $0.dimensions(in: proposal) }
        let horizontal = StackLayoutEngine.crossExtent(dimensions, guide: alignment.horizontal.key, axis: .vertical)
        let vertical = StackLayoutEngine.crossExtent(dimensions, guide: alignment.vertical.key, axis: .horizontal)
        return CGSize(width: horizontal.size, height: vertical.size)
    }

    /// The offer the children are placed with: where the stack was offered nothing, the size it
    /// came out at, so a colour behind a 30 x 20 box in a fixed stack is 30 x 20, not its ideal
    /// 10 x 10 (layout/fixed-stack-cross).
    @MainActor private func placementProposal(_ proposal: ProposedViewSize, subviews: Subviews) -> ProposedViewSize {
        guard proposal.width == nil || proposal.height == nil else { return proposal }
        let own = size(proposal: proposal, subviews: subviews)
        var result = proposal
        if result.width == nil, own.width > 0, own.width.isFinite { result.width = own.width }
        if result.height == nil, own.height > 0, own.height.isFinite { result.height = own.height }
        return result
    }

    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Void) {
        onMain { place(in: bounds, proposal: proposal, subviews: subviews) }
    }

    /// The offer every child is placed with. Those of the highest priority have the pile's
    /// offer; the others are offered what the pile came out at, so a colour under a 30 x 20 box
    /// of priority 1 is 30 x 20 in a 60 x 40 frame (`layout/pile-priority`).
    @MainActor private func offers(_ proposal: ProposedViewSize, subviews: Subviews) -> [ProposedViewSize] {
        let priorities = subviews.map(\.priority)
        guard let top = priorities.max(), priorities.contains(where: { $0 != top }) else { return priorities.map { _ in proposal } }
        let own = ProposedViewSize(size(proposal: proposal, subviews: subviews))
        return priorities.map { $0 == top ? proposal : own }
    }

    @MainActor private func place(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews) {
        let proposal = placementProposal(proposal, subviews: subviews)
        let dimensions = sizing(subviews).map { $0.dimensions(in: proposal) }
        let horizontal = StackLayoutEngine.crossExtent(dimensions, guide: alignment.horizontal.key, axis: .vertical)
        let vertical = StackLayoutEngine.crossExtent(dimensions, guide: alignment.vertical.key, axis: .horizontal)
        let originX = bounds.minX
        let originY = bounds.minY
        for (subview, proposal) in zip(subviews, offers(proposal, subviews: subviews)) {
            let dims = subview.dimensions(in: proposal)
            let x = originX + horizontal.guide - dims[alignment.horizontal.key]
            let y = originY + vertical.guide - dims[alignment.vertical.key]
            subview.place(at: CGPoint(x: x, y: y), anchor: .topLeading, proposal: proposal)
        }
    }

    /// A guide of the app's own crosses a `ZStack` like any stack: its children's explicit
    /// values where they sit, merged by the guide's rule; an edge or centre guide does not
    /// (layout/guide-crossing `j`).
    @MainActor private func explicitValue(of guide: AlignmentKey, proposal: ProposedViewSize, subviews: Subviews) -> CGFloat? {
        guard !guide.isEdgeOrCentre, guide != VerticalAlignment.firstTextBaseline.key, guide != VerticalAlignment.lastTextBaseline.key else { return nil }
        let dimensions = zip(subviews, offers(proposal, subviews: subviews)).map { $0.dimensions(in: $1) }
        let own = guide.axis == .horizontal ? alignment.horizontal.key : alignment.vertical.key
        let extent = StackLayoutEngine.crossExtent(sizing(subviews).map { $0.dimensions(in: proposal) }, guide: own, axis: guide.axis == .horizontal ? .vertical : .horizontal)
        return guide.merged(dimensions.compactMap { dims in dims.explicitValue(guide).map { extent.guide - dims[own] + $0 } })
    }

    public func explicitAlignment(of guide: HorizontalAlignment, in bounds: CGRect, proposal: ProposedViewSize,
                                  subviews: Subviews, cache: inout Void) -> CGFloat? {
        onMain { explicitValue(of: guide.key, proposal: proposal, subviews: subviews) }
    }

    public func explicitAlignment(of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize,
                                  subviews: Subviews, cache: inout Void) -> CGFloat? {
        onMain { explicitValue(of: guide.key, proposal: proposal, subviews: subviews) }
    }

    public typealias AnimatableData = EmptyAnimatableData
}

@MainActor
package enum _StackAxisLayout {
    package struct Plan {
        package let sizes: [CGSize]
        package let proposals: [ProposedViewSize]
        package let dimensions: [ViewDimensions]
        package let gaps: [CGFloat]
        package let extent: StackLayoutEngine.CrossExtent
        /// The stack's own size across its axis: `extent.size`, except that a stack offered
        /// nothing across keeps the extent of its first pass whatever its children answer to
        /// the size it then offers them.
        package let crossSize: CGFloat
        package var length: CGFloat { sizes.reduce(0) { $0 + $1.width } }
    }

    private struct PlanKey: Hashable {
        let axis: Axis
        let guide: AlignmentKey
        let spacing: CGFloat?
        let proposal: ProposedViewSize
    }

    /// The plan for `proposal`, memoised on the container for the layout pass: sizing, placing
    /// and each alignment guide the container's own stack asks for all plan the same way, and
    /// a plan asks every child stack for its plan in turn.
    package static func plan(axis: Axis, guide: AlignmentKey, spacing: CGFloat?,
                             proposal: ProposedViewSize, subviews: LayoutSubviews) -> Plan {
        guard let container = subviews.first?.container else {
            return makePlan(axis: axis, guide: guide, spacing: spacing, proposal: proposal, subviews: subviews)
        }
        return container.memoisedPlan(for: PlanKey(axis: axis, guide: guide, spacing: spacing, proposal: proposal)) {
            makePlan(axis: axis, guide: guide, spacing: spacing, proposal: proposal, subviews: subviews)
        }
    }

    private static func makePlan(axis: Axis, guide: AlignmentKey, spacing: CGFloat?,
                                 proposal: ProposedViewSize, subviews: LayoutSubviews) -> Plan {
        let gaps = StackLayoutEngine.spacings(subviews, axis: axis, explicit: spacing)
        let totalSpacing = gaps.reduce(0, +)
        let cross = proposal[axis.perpendicular]
        let sizes: [CGSize]
        var offers = [CGFloat?](repeating: nil, count: subviews.count)
        if let length = proposal[axis] {
            (sizes, offers) = StackLayoutEngine.distributeWithOffers(subviews, axis: axis, available: length - totalSpacing, crossProposal: cross)
        } else {
            sizes = StackLayoutEngine.idealSizes(subviews, axis: axis, crossProposal: cross)
        }
        var proposals: [ProposedViewSize] = []
        var dimensions = zip(subviews.indices, sizes).map { index, size -> ViewDimensions in
            let subview = subviews[index]
            var p = ProposedViewSize.unspecified
            // The share the child was offered, where it was offered one; else its size, and
            // nothing along the axis when the stack itself was offered nothing along it.
            p[axis] = proposal[axis] == nil ? nil : offers[index] ?? size[axis]
            p[axis.perpendicular] = cross
            proposals.append(p)
            return subview.dimensions(in: p)
        }
        var extent = StackLayoutEngine.crossExtent(dimensions, guide: guide, axis: axis)
        // Offered nothing across its axis (under `fixedSize`, a row in a vertical scroll view),
        // a stack is as large across as its largest child, and then offers every child that
        // size across: a colour or a divider beside a 30 pt box in a row is 30 high, not its
        // ideal 10 (layout/fixed-stack-cross). The lengths along the axis stay those of the
        // first pass, which is what the stack's own size counts, and so does its size across:
        // a child that answers the offer with less than it asked for (a custom layout that
        // takes half of an offer plus 30: 80 of nothing, 70 of 80) leaves the stack 80 across,
        // with the children aligned among themselves from the stack's leading edge
        // (layout/fixed-stack-cross-layouts `hHalfStack`, `vHalfStack`).
        let crossSize = extent.size
        if cross == nil, extent.size > 0, extent.size.isFinite {
            for index in proposals.indices { proposals[index][axis.perpendicular] = extent.size }
            dimensions = zip(subviews, proposals).map { $0.dimensions(in: $1) }
            extent = StackLayoutEngine.crossExtent(dimensions, guide: guide, axis: axis)
        }
        return Plan(sizes: sizes, proposals: proposals, dimensions: dimensions, gaps: gaps, extent: extent, crossSize: crossSize)
    }

    package static func sizeThatFits(axis: Axis, guide: AlignmentKey, spacing: CGFloat?,
                                     proposal: ProposedViewSize, subviews: LayoutSubviews) -> CGSize {
        guard !subviews.isEmpty else { return .zero }
        let plan = plan(axis: axis, guide: guide, spacing: spacing, proposal: proposal, subviews: subviews)
        var result = CGSize.zero
        result[axis] = plan.sizes.reduce(0) { $0 + $1[axis] } + plan.gaps.reduce(0, +)
        result[axis.perpendicular] = plan.crossSize
        return result
    }

    package static func placeSubviews(axis: Axis, guide: AlignmentKey, spacing: CGFloat?,
                                      in bounds: CGRect, proposal: ProposedViewSize, subviews: LayoutSubviews) {
        guard !subviews.isEmpty else { return }
        let plan = plan(axis: axis, guide: guide, spacing: spacing, proposal: proposal, subviews: subviews)
        let used = plan.sizes.reduce(0) { $0 + $1[axis] } + plan.gaps.reduce(0, +)
        // Children are centred along the axis when the bounds exceed what they use; across the
        // axis the union is positioned by the stack's guide within the bounds.
        var cursor = bounds.origin[axis] + (bounds.size[axis] - used) / 2
        let crossOrigin = bounds.origin[axis.perpendicular]
        for (index, subview) in subviews.enumerated() {
            var origin = CGPoint.zero
            origin[axis] = cursor
            origin[axis.perpendicular] = crossOrigin + plan.extent.guide - plan.dimensions[index][guide]
            subview.place(at: origin, anchor: .topLeading, proposal: plan.proposals[index])
            cursor += plan.sizes[index][axis] + (index < plan.gaps.count ? plan.gaps[index] : 0)
        }
    }

    /// A stack reports an explicit cross-axis guide when asked for the guide it aligns on: the
    /// position where its children's guides meet. An `HStack` also reports text baselines across
    /// its axis: the topmost first baseline and the bottommost last baseline of its children
    /// (a `Label` in a baseline-aligned row sits on its title's baseline, `label/basic` `row`).
    package static func explicitCrossAlignment(axis: Axis, stackGuide: AlignmentKey, guide: AlignmentKey,
                                               spacing: CGFloat?, proposal: ProposedViewSize,
                                               subviews: LayoutSubviews) -> CGFloat? {
        guard !subviews.isEmpty else { return nil }
        let first = VerticalAlignment.firstTextBaseline.key, last = VerticalAlignment.lastTextBaseline.key
        if axis == .horizontal, guide == first || guide == last {
            let plan = plan(axis: axis, guide: stackGuide, spacing: spacing, proposal: proposal, subviews: subviews)
            let values = plan.dimensions.map { dims in plan.extent.guide - dims[stackGuide] + dims[guide] }
            return guide == first ? values.min() : values.max()
        }
        // An edge or centre guide stops at the stack (layout/guide-crossing): a child's explicit
        // `.leading` or `.top`, set with `alignmentGuide` or answered by a custom layout, moves
        // the child inside the stack that aligns on it and tells whoever aligns the stack
        // nothing, whether that is an overlay, a frame or another stack.
        guard !guide.isEdgeOrCentre else { return nil }
        let plan = plan(axis: axis, guide: stackGuide, spacing: spacing, proposal: proposal, subviews: subviews)
        if guide == stackGuide {
            // The stack's own guide, when a child's value for it is explicit: where the children's
            // guides meet.
            return plan.dimensions.contains { $0.explicitValue(guide) != nil } ? plan.extent.guide : nil
        }
        // Any other guide of the app's own (or the form's control column) crosses the stack:
        // the children's explicit values, where they sit in the stack, merged by the guide's
        // rule (the mean), and none when no child has one (groupbox/form: a box holding a
        // labelled row lines its control column up with the form's, a toggle beside it having
        // no say).
        return guide.merged(plan.dimensions.compactMap { dims in dims.explicitValue(guide).map { plan.extent.guide - dims[stackGuide] + $0 } })
    }

    /// A guide of the app's own that runs along the stack's axis (a horizontal guide in an
    /// `HStack`, a vertical one in a `VStack`): the children's explicit values, each where its
    /// child sits along the axis when the stack is placed in `bounds`, merged by the guide's
    /// rule (layout/guide-crossing `h`).
    package static func explicitAxisAlignment(axis: Axis, stackGuide: AlignmentKey, guide: AlignmentKey,
                                              spacing: CGFloat?, in bounds: CGRect, proposal: ProposedViewSize,
                                              subviews: LayoutSubviews) -> CGFloat? {
        guard !subviews.isEmpty, !guide.isEdgeOrCentre else { return nil }
        let plan = plan(axis: axis, guide: stackGuide, spacing: spacing, proposal: proposal, subviews: subviews)
        let used = plan.sizes.reduce(0) { $0 + $1[axis] } + plan.gaps.reduce(0, +)
        var cursor = (bounds.size[axis] - used) / 2
        var values: [CGFloat] = []
        for index in subviews.indices {
            if let value = plan.dimensions[index].explicitValue(guide) { values.append(cursor + value) }
            cursor += plan.sizes[index][axis] + (index < plan.gaps.count ? plan.gaps[index] : 0)
        }
        return guide.merged(values)
    }

    /// A `VStack`'s text baselines run along its axis: the first child's first baseline and the
    /// last child's last baseline, where the children sit when the stack is placed in `bounds`.
    package static func explicitAxisBaseline(axis: Axis, stackGuide: AlignmentKey, guide: AlignmentKey,
                                             spacing: CGFloat?, in bounds: CGRect, proposal: ProposedViewSize,
                                             subviews: LayoutSubviews) -> CGFloat? {
        let first = VerticalAlignment.firstTextBaseline.key, last = VerticalAlignment.lastTextBaseline.key
        guard axis == .vertical, !subviews.isEmpty else { return nil }
        guard guide == first || guide == last else {
            return explicitAxisAlignment(axis: axis, stackGuide: stackGuide, guide: guide, spacing: spacing, in: bounds, proposal: proposal, subviews: subviews)
        }
        let plan = plan(axis: axis, guide: stackGuide, spacing: spacing, proposal: proposal, subviews: subviews)
        let used = plan.sizes.reduce(0) { $0 + $1[axis] } + plan.gaps.reduce(0, +)
        var cursor = (bounds.size[axis] - used) / 2
        if guide == first { return cursor + plan.dimensions[0][guide] }
        for index in 0..<(subviews.count - 1) { cursor += plan.sizes[index][axis] + plan.gaps[index] }
        return cursor + plan.dimensions[subviews.count - 1][guide]
    }
}
