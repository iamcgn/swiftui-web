// The list's content node: lays rows, section headers and footers out in a column with the
// style's insets, paints row backgrounds, separators and the selection, and turns presses into
// selection changes (Docs/elements/List.md).
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif

@MainActor
private var nextListIdentifier = 4_000_000

/// A list whose ground colour a navigation stack extends under its bar (iOS grouped lists).
@MainActor
package protocol _ListGroundProviding: AnyObject {
    var _groundColor: Color? { get }
}

@MainActor
package final class ListContentNode<Content: View>: LayoutNode<_ListContent<Content>>, _Interactive, _KeyHandling, _ListGroundProviding, _DropTarget, _FrameSubscriber, _SwipeWheelReceiving, _SectionIndexScrolling, _ScrollTargetCellProviding {
    package var _groundColor: Color? { profile.cards ? profile.background : nil }
    package private(set) var child: TypedNode<Content>!
    private let identifier: Int

    /// One laid-out element of the list.
    package struct Element {
        package enum Kind { case row, header, footer }
        package let kind: Kind
        package let node: ViewNode
        package let id: AnyHashable?
        package var frame: CGRect = .zero          // the cell, full list width
        package var contentFrame: CGRect = .zero   // where the node is placed
        package var separator: Bool = true          // a separator below the cell
        package var separatorTint: Color?
        /// Where the separator starts and ends, from the content's leading edge: the row's
        /// `listRowSeparatorLeading` / `listRowSeparatorTrailing` guides, else on iOS its first
        /// text's leading edge (ios/list/separator-leading); nil for the style's own edges.
        package var separatorLeading: CGFloat?
        package var separatorTrailing: CGFloat?
        package var separatorLeadingIsExplicit = false
        /// A line at the cell's top: the section's top separator, drawn only when asked for.
        package var topSeparator: Bool = false
        package var topSeparatorTint: Color?
        package var isSectionStart = false
        /// The first element of a `Section` (its header, or its first row without one).
        package var opensSection = false
        /// The slot of a header shown pinned at the top instead: laid out, not painted.
        package var isHidden = false
        /// The `ForEach` the row belongs to and its offset in it (edit actions).
        package var owner: (any _ForEachNodeProviding)?
        package var offset = 0
        /// How deep the row sits in an outline (from the row's own environment).
        package var outlineDepth = 0
    }

    package private(set) var elements: [Element] = []
    private var backgrounds: [ObjectIdentifier: TypedNode<AnyView>] = [:]

    package init(_ context: _NodeContext<_ListContent<Content>>) {
        nextListIdentifier += 1
        identifier = nextListIdentifier
        super.init(view: context.view, parent: context.parent, runtime: context.runtime, environment: Self.styled(context.environment, context.view.profile))
        child = Content._makeNode(_NodeContext(view: context.view.content, parent: self, environment: environment))
    }

    /// Rows inherit the style's font and colour; section headers and footers their styling.
    private static func styled(_ environment: EnvironmentValues, _ profile: _ListProfile) -> EnvironmentValues {
        var environment = environment
        // A list's rows are lazy (pf-perf): a `ForEach` in it creates rows as they come within
        // a viewport of the visible region, as a lazy stack's does (Docs/elements/Lazy.md).
        environment._lazyContainerAxis = .vertical
        if let font = profile.rowFont { environment.font = font }
        if let color = profile.rowForeground { environment.foregroundColor = color }
        environment._sectionStyling = _SectionStyling(font: profile.headerFont ?? .subheadline.weight(.semibold), foreground: .secondary, footerFont: profile.footerFont)
        let metrics = environment.platformProfile.metrics   // read explicitly: updates run outside a profile selection
        environment._labelIconLayout = _LabelIconLayout(iconWidth: metrics.listLabelIconWidth, spacing: metrics.listLabelIconSpacing,
                                                        tint: Color(storage: .system(.listIconTint)), scale: metrics.listLabelIconScale,
                                                        titleHeightOnly: metrics.listLabelIsTitleHeight)
        environment._inListRow = true
        return environment
    }

    override package func update(view: _ListContent<Content>, environment: EnvironmentValues, force: Bool) {
        self.view = view
        self.environment = Self.styled(environment, view.profile)
        clearNeedsUpdate()
        child.update(view: view.content, environment: self.environment, force: force)
    }

    private var profile: _ListProfile { view.profile }

    /// iOS (ios/list/inset-margins, iOS 27.2): a list set in from the window's edge gives up
    /// as much of its side margin, down to `listMinimumEdgeMargin` (a form 12 pt in has its
    /// cards 8 from its edge, not 16; a plain list's rows start 8 in). The rows are laid out
    /// in a frame that reaches this far past the list's own on each side.
    private var edgeOutset: (left: CGFloat, right: CGFloat) = (0, 0)
    /// The laid-out frame's edges in the list's coordinates.
    private var layoutMinX: CGFloat { -edgeOutset.left }
    private var layoutMaxX: CGFloat { frame.width + edgeOutset.right }

    private func measuredEdgeOutset() -> (left: CGFloat, right: CGFloat) {
        let metrics = environment.platformProfile.metrics
        let most = metrics.listEdgeMarginGiven
        guard most > 0, iOSLayout else { return (0, 0) }
        let window = runtime.layoutSize.width, placed = frameInRoot
        guard window > 0, placed.width > 0 else { return (0, 0) }
        return (min(most, max(0, placed.minX)), min(most, max(0, window - placed.maxX)))
    }

    // MARK: Elements

    /// Walks the content: sections contribute header, rows and footer; `ForEach` rows carry their
    /// identity; a unary modifier on a section or `ForEach` applies to each element (its proxy
    /// stands in for the element); other containers are transparent.
    private func collect() -> [Element] {
        var result: [Element] = []
        func walk(_ node: ViewNode, id: AnyHashable?, owner: (any _ForEachNodeProviding)? = nil, offset: Int = 0,
                  sectionStart: inout Bool, wrap: @MainActor (ViewNode) -> ViewNode) {
            if let section = node as? any _SectionNodeProviding {
                var start = true
                let first = result.count
                for header in section._headerNode.layoutChildren {
                    var element = Element(kind: .header, node: wrap(header), id: nil)
                    element.isSectionStart = start; start = false
                    result.append(element)
                }
                walk(section._contentNode, id: id, owner: owner, offset: offset, sectionStart: &start, wrap: wrap)
                for footer in section._footerNode.layoutChildren {
                    var element = Element(kind: .footer, node: wrap(footer), id: nil)
                    element.isSectionStart = start; start = false
                    result.append(element)
                }
                if result.indices.contains(first) { result[first].opensSection = true }
                sectionStart = true
                return
            }
            if let forEach = node as? any _ForEachNodeProviding {
                for (index, (entryID, entryNode)) in forEach._entries.enumerated() {
                    walk(entryNode, id: entryID, owner: forEach, offset: index, sectionStart: &sectionStart, wrap: wrap)
                }
                return
            }
            if let modifier = node as? any _UnaryLayoutModifier {
                var proxies: [ObjectIdentifier: ViewNode] = [:]
                for (target, proxy) in zip(modifier.targets, node.layoutChildren) { proxies[ObjectIdentifier(target)] = proxy }
                walk(modifier.modifiedContent, id: id, owner: owner, offset: offset, sectionStart: &sectionStart) { wrap(proxies[ObjectIdentifier($0)] ?? $0) }
                return
            }
            if node.isLayoutNode {
                // A row outside a `ForEach` is identified by its `tag`, read through the modifiers
                // above it (ios/list/selection).
                let row = wrap(node)
                var element = Element(kind: .row, node: row, id: id ?? row.layoutValue(for: TagKey.self))
                element.isSectionStart = sectionStart; sectionStart = false
                element.owner = owner
                element.offset = offset
                element.outlineDepth = node.environment._outlineDepth
                result.append(element)
                return
            }
            for structural in node.structuralChildren { walk(structural, id: id, owner: owner, offset: offset, sectionStart: &sectionStart, wrap: wrap) }
        }
        var start = false
        walk(child, id: nil, sectionStart: &start) { $0 }
        if view.pinsFirstHeader, let first = result.first, first.kind == .header { result[0].isHidden = true }
        return result
    }

    private func rowInsets(_ node: ViewNode) -> EdgeInsets {
        let standard = profile.rowPadding > 0
            ? EdgeInsets(top: profile.rowPadding, leading: profile.contentInset, bottom: profile.rowPadding, trailing: profile.contentInset)
            : EdgeInsets(top: PlatformMetrics.listRowVerticalInset, leading: 0, bottom: PlatformMetrics.listRowVerticalInset, trailing: 0)
        var insets = node.layoutValue(for: ListRowInsetsKey.self) ?? standard
        for set in node.layoutValue(for: ListRowEdgeInsetsKey.self)?.parts ?? [] {
            if set.edges.contains(Edge.Set.top) { insets.top = set.length ?? standard.top }
            if set.edges.contains(Edge.Set.leading) { insets.leading = set.length ?? standard.leading }
            if set.edges.contains(Edge.Set.bottom) { insets.bottom = set.length ?? standard.bottom }
            if set.edges.contains(Edge.Set.trailing) { insets.trailing = set.length ?? standard.trailing }
        }
        return insets
    }

    /// Whether the style lays out the iOS way (rows padded, headers with their own gaps).
    private var iOSLayout: Bool { profile.rowPadding > 0 }

    // MARK: Layout

    private struct Plan {
        var elements: [Element]
        var height: CGFloat
    }

    private func plan(width: CGFloat) -> Plan {
        var elements = collect()
        let outline = elements.contains { $0.node.layoutValue(for: OutlineRowKey.self) != nil }
        var y = profile.topInset
        let last = elements.indices.last
        // iOS: a first section that opens with a header starts at its header's gap, not the top inset.
        if iOSLayout, let first = elements.first, first.kind == .header { y = 0 }
        // `listSectionMargins(.top, length)` on a first section without a header: its card starts there.
        if iOSLayout, let first = elements.first, first.kind == .row, let top = first.node.environment._listSectionMargins?.top { y = top }
        for index in elements.indices {
            var element = elements[index]
            if index > 0, element.isSectionStart {
                if !iOSLayout {
                    // macOS 27.0.1: a section stands off what is above it, loose rows after one do
                    // not, and a plain list has no gaps (ListStripesTests).
                    if element.opensSection, profile.name != "plain" { y += PlatformMetrics.listSectionSpacing }
                } else if element.kind == .row, elements[index - 1].kind == .row {
                    // iOS: a card without a header sits the top inset (35) below the previous
                    // card (ios/representable/form); headers and footers carry their own gaps.
                    // A custom section spacing is that gap itself, `.compact` 12
                    // (ios/list/sectionspacing, ios/list/compact).
                    // `listSectionMargins(.top, length)` on the section is that gap itself.
                    if let top = element.node.environment._listSectionMargins?.top {
                        y += top
                    } else {
                        switch environment._listSectionSpacing {
                        case .custom(let spacing)?: y += spacing
                        case .compact?: y += PlatformMetrics.listGroupedCompactSectionSpacing
                        default: y += profile.topInset
                        }
                    }
                }
            } else if iOSLayout, index > 0, element.kind == .row, elements[index - 1].kind == .row, let spacing = environment._listRowSpacing {
                // iOS `listRowSpacing`: the rows of a section are cards of their own, this far apart.
                y += spacing
            }
            let contentWidth = width - 2 * profile.margin
            switch element.kind {
            case .header where iOSLayout:
                // iOS: the header text sits `headerTop` below the previous card (`firstHeaderTop` at
                // the top, `listGroupedFooterToHeader` below a footer's slot) and `headerBottom`
                // above its card, inset like a row's content. `listSectionSpacing` replaces the
                // default 17.5 of that gap above the header's 10 (ios/list/spacing).
                let afterFooter = index > 0 && elements[index - 1].kind == .footer
                var top = index == 0 ? profile.firstHeaderTop : afterFooter ? PlatformMetrics.listGroupedFooterToHeader : profile.headerTop
                if index > 0, !afterFooter {
                    switch environment._listSectionSpacing {
                    case .custom(let spacing)?: top = spacing + PlatformMetrics.listGroupedHeaderPadding
                    case .compact?: top = PlatformMetrics.listGroupedCompactHeaderTop
                    default: break
                    }
                }
                // `listSectionMargins(.top, length)`: the header text starts that far below.
                if let margin = element.node.environment._listSectionMargins?.top { top = margin }
                let size = element.node.sizeThatFits(ProposedViewSize(width: nil, height: nil))
                element.contentFrame = CGRect(x: profile.margin + profile.contentInset, y: y + top,
                                              width: min(size.width, contentWidth - 2 * profile.contentInset), height: size.height)
                element.frame = CGRect(x: 0, y: y, width: width, height: top + size.height + profile.headerBottom)
                element.separator = false
            case .footer where iOSLayout:
                // iOS (ios/list/footer): the footnote text 8 below its card in a 21 pt slot (UIKit's
                // label height for the 18.5 pt line), the next card 23.5 below the slot.
                let size = element.node.sizeThatFits(ProposedViewSize(width: nil, height: nil))
                let followedByHeader = index + 1 < elements.count && elements[index + 1].kind == .header
                element.contentFrame = CGRect(x: profile.margin + profile.contentInset, y: y + PlatformMetrics.listGroupedFooterTop,
                                              width: min(size.width, contentWidth - 2 * profile.contentInset), height: size.height)
                element.frame = CGRect(x: 0, y: y, width: width,
                                       height: PlatformMetrics.listGroupedFooterTop + max(size.height, PlatformMetrics.listFooterSlotHeight)
                                           + (followedByHeader ? 0 : PlatformMetrics.listGroupedFooterBottom))
                element.separator = false
            case .header, .footer:
                let pad = PlatformMetrics.listSectionHeaderPadding
                let size = element.node.sizeThatFits(ProposedViewSize(width: contentWidth, height: nil))
                element.contentFrame = CGRect(x: profile.margin, y: y + pad, width: contentWidth, height: size.height)
                element.frame = CGRect(x: 0, y: y, width: width, height: size.height + 2 * pad)
                element.separator = profile.showsSeparators && index != last && !element.isHidden
                // `listSectionSeparator(.hidden)` on the section hides its header's line
                // (list/separators). On macOS only with both edges: hidden on the top or the bottom
                // edge alone, the line stays (list/section-separator-visible).
                let (sectionVisibility, sectionEdges) = element.node.layoutValue(for: ListSectionSeparatorKey.self)
                if element.kind == .header, sectionVisibility == .hidden, sectionEdges.contains(.top), iOSLayout || sectionEdges.contains(.bottom) {
                    element.separator = false
                }
                // The pinned first header's slot sits where the pinned title is drawn, so its
                // probe reads the title's place (list/prominence).
                if element.isHidden { element.contentFrame.origin.y = PlatformMetrics.listPinnedHeaderTextTop }
            case .row:
                var insets = rowInsets(element.node)
                insets.leading += outlineIndent(element, hasOutline: outline)
                // macOS right to left: a plain list's rows start 9 from the right edge and end
                // 8 from the left, where left to right they start 8 from the left
                // (layout/rtl-list-styles).
                if profile.name == "plain", !environment.platformProfile.isIOS, environment.layoutDirection == .rightToLeft {
                    insets.leading += PlatformMetrics.listPlainLeadingExtraRTL
                }
                // iOS edit mode: the content moves in for the delete circle and leaves the grip its slot.
                if editingAccessories, canDelete(element) || selectionCircles { insets.leading += PlatformMetrics.listEditLeadingInset }
                if editingAccessories, canMove(element) { insets.trailing += PlatformMetrics.listEditGripWidth }
                let available = max(0, contentWidth - insets.leading - insets.trailing)
                let size = element.node.sizeThatFits(ProposedViewSize(width: available, height: nil))
                var height = max(environment._defaultMinListRowHeight ?? profile.minimumRowHeight,
                                 max(size.height, element.node.layoutValue(for: _ListRowContentHeightKey.self)) + insets.top + insets.bottom)
                // A row's height is rounded up to a whole pixel and the content centred in it
                // (ios/dark/form-controls: a 55.31 pt gauge makes an 85.5 pt row at 2x, the
                // gauge 15.1 below its top; macOS 27.0.1, list/separator-leading: 28.74 and
                // 16.2 pt of content make 37 and 24.5 pt rows).
                let scale = max(1, environment.displayScale)
                height = (height * scale - 0.001).rounded(.up) / scale
                element.frame = CGRect(x: 0, y: y, width: width, height: height)
                let contentY = y + (height - size.height) / 2
                let shift = swipe?.row == index ? presentedSwipeOffset(swipe!) : 0
                element.contentFrame = CGRect(x: profile.margin + insets.leading + shift, y: contentY, width: available, height: size.height)
                let (visibility, edges) = element.node.layoutValue(for: ListRowSeparatorKey.self)
                // A card's last row has no separator: the next element is a header, footer or nothing.
                let followedByRow = index + 1 < elements.count && elements[index + 1].kind == .row && !(iOSLayout && elements[index + 1].isSectionStart)
                element.separator = profile.showsSeparators && index != last && !(visibility == .hidden && edges.contains(.bottom)) && (!iOSLayout || followedByRow)
                // The next row hiding its top edge alone hides this one's line (`.hidden` with every
                // edge hides only the row's own, list/modifiers); spaced or alternating rows have none.
                if index + 1 < elements.count, elements[index + 1].kind == .row {
                    let (nextVisibility, nextEdges) = elements[index + 1].node.layoutValue(for: ListRowSeparatorKey.self)
                    if nextVisibility == .hidden, nextEdges == .top { element.separator = false }
                }
                if iOSLayout && environment._listRowSpacing != nil || profile.alternatesRowBackgrounds { element.separator = false }
                let (tint, tintEdges) = element.node.layoutValue(for: ListRowSeparatorTintKey.self)
                if tintEdges.contains(.bottom) { element.separatorTint = tint }
                // The line under a row also takes the next row's top tint, unless the row has a
                // bottom tint of its own (list/separator-edges: red above a row tinted red on its
                // top edge; blue between a blue bottom and a red top).
                if element.separatorTint == nil, index + 1 < elements.count, elements[index + 1].kind == .row {
                    let (nextTint, nextEdges) = elements[index + 1].node.layoutValue(for: ListRowSeparatorTintKey.self)
                    if nextEdges.contains(.top) { element.separatorTint = nextTint }
                }
                // An iOS plain list draws a line under the last row of a section and of the list
                // too (ios/list/plain: under the row before a header, and under the last row).
                // That one is the section's bottom separator (ios/list/section-separators,
                // -edges, -rows, -visible): `listSectionSeparator(.hidden)` with the bottom edge
                // hides it; `.visible` draws it whatever the row says, grey unless the section
                // has a tint; a section tint on the bottom edge draws it in that tint, also over
                // a row that hides its own; otherwise it follows the row (hidden with the row's
                // bottom edge, in the row's tint).
                //
                // The section's top separator, at the top of its first row's cell, is drawn only
                // when asked for: `.visible` with the top edge on the section (also over a row
                // hiding its top edge) or on the row itself, unless the section says something
                // about its top edge (a tint there, without `.visible`, takes the row's line
                // away; ios/list/section-separator-top-tint, -tint-edges).
                //
                // Both lines have one colour, the bottom edge's tint, as a UIKit cell has one
                // separator colour: a tint on the top edge alone colours neither, and one on the
                // bottom edge alone colours both.
                //
                // An inset grouped card has neither line unless the section or a row asks for it
                // with `.visible`: its last row then gets the usual line, its first row one
                // across the card's whole width at its top (ios/list/separator-visible-grouped,
                // section-visible-grouped, section-tint-edges-grouped).
                if iOSLayout, profile.showsSeparators, environment._listRowSpacing == nil {
                    let (sectionVisibility, sectionEdges) = element.node.layoutValue(for: ListSectionSeparatorKey.self)
                    let (sectionTint, sectionTintEdges) = element.node.layoutValue(for: ListSectionSeparatorTintKey.self)
                    let sectionSetsBottom = sectionVisibility != .automatic && sectionEdges.contains(.bottom)
                    let sectionSetsTop = sectionVisibility != .automatic && sectionEdges.contains(.top)
                    let sectionBottomTint = sectionTintEdges.contains(.bottom) ? sectionTint : nil
                    let sectionTopTint = sectionTintEdges.contains(.top) ? sectionTint : nil
                    let rowBottomTint = tintEdges.contains(.bottom) ? tint : nil
                    let rowAsksBottom = visibility == .visible && edges.contains(.bottom)
                    let rowAsksTop = visibility == .visible && edges.contains(.top)
                    if !followedByRow {
                        if sectionSetsBottom {
                            element.separator = sectionVisibility == .visible
                            element.separatorTint = sectionBottomTint
                        } else if profile.cards {
                            element.separator = rowAsksBottom
                        } else if let sectionBottomTint {
                            element.separator = true
                            element.separatorTint = sectionBottomTint
                        } else {
                            element.separator = !(visibility == .hidden && edges.contains(.bottom))
                        }
                    }
                    let startsSection = index == 0 || elements[index - 1].kind != .row || element.isSectionStart
                    if startsSection {
                        element.topSeparator = sectionSetsTop ? sectionVisibility == .visible : (rowAsksTop && sectionTopTint == nil)
                        element.topSeparatorTint = sectionSetsBottom ? sectionBottomTint : (sectionBottomTint ?? rowBottomTint)
                    }
                }
            }
            y = element.frame.maxY
            elements[index] = element
        }
        // macOS keeps the top inset below the last row too (list/pinning: scrolled to the end, the
        // last row's bottom sits 10 above the viewport's).
        return Plan(elements: elements, height: iOSLayout ? y : y + profile.topInset)
    }

    override package func computeSizeThatFits(_ proposal: ProposedViewSize) -> CGSize {
        // macOS 27.0.1 (progress/ideal-sizes): a list offered nothing on both axes is 0 × 0.
        if proposal.width == nil, proposal.height == nil, PlatformMetrics.listCollapsesUnproposed { return .zero }
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? PlatformMetrics.listIdealWidth
        return CGSize(width: width, height: plan(width: width).height)
    }

    /// After the rows are placed: each separator's ends from the row above it.
    private func resolveSeparatorGuides() {
        for index in elements.indices where elements[index].kind == .row && elements[index].separator {
            let element = elements[index]
            let dimensions = element.node.dimensions(in: ProposedViewSize(element.contentFrame.size))
            elements[index].separatorTrailing = dimensions[explicit: .listRowSeparatorTrailing]
            if let leading = dimensions[explicit: .listRowSeparatorLeading] {
                elements[index].separatorLeading = leading
                elements[index].separatorLeadingIsExplicit = true
            } else if PlatformMetrics.listSeparatorStartsAtText, let text = element.node.descendants(where: { $0 is TextNode }).first {
                // From the row's leading edge, which is its right one right to left (ios/list/rtl).
                elements[index].separatorLeading = environment.layoutDirection == .rightToLeft
                    ? element.node.frameInRoot.maxX - text.frameInRoot.maxX
                    : text.frameInRoot.minX - element.node.frameInRoot.minX
            }
        }
    }

    override package func layoutContents(proposal: ProposedViewSize) {
        edgeOutset = measuredEdgeOutset()
        let width = frame.width + edgeOutset.left + edgeOutset.right
        var plan = plan(width: width)
        if edgeOutset.left != 0 {
            for index in plan.elements.indices {
                plan.elements[index].frame.origin.x -= edgeOutset.left
                plan.elements[index].contentFrame.origin.x -= edgeOutset.left
            }
        }
        elements = plan.elements
        defer { resolveSeparatorGuides() }
        var live = Set<ObjectIdentifier>()
        for element in elements {
            let target = element.contentFrame
            let size = element.node.sizeThatFits(ProposedViewSize(target.size))
            element.node.place(at: target.origin, anchor: .topLeading,
                               proposal: ProposedViewSize(width: target.width, height: element.kind == .row ? size.height : target.height), by: self)
            if element.kind == .row, let background = element.node.layoutValue(for: ListRowBackgroundKey.self) {
                let key = ObjectIdentifier(element.node)
                live.insert(key)
                let node = backgrounds[key] ?? AnyView._makeNode(_NodeContext(view: background.view, parent: self, environment: environment))
                node.update(view: background.view, environment: environment, force: false)
                backgrounds[key] = node
                let cell = profile.rowBackgroundExtendsToEdges ? element.frame : element.frame.insetBy(dx: profile.margin, dy: 0)
                for layer in node.layoutChildren {
                    layer.place(at: cell.origin, anchor: .topLeading, proposal: ProposedViewSize(cell.size), by: self)
                }
            }
        }
        for (key, node) in backgrounds where !live.contains(key) {
            node.unmount()
            backgrounds[key] = nil
        }
        layoutStrips()
        updateSectionIndex()
    }

    // MARK: Section index

    /// Registers these rows with the list's section index (iOS 26 `sectionIndexLabel`).
    private func updateSectionIndex() {
        view.sectionIndex?.rows = self
    }

    /// Scrolls the entry's section to the top of the viewport: by its place when it has been
    /// made, else by its `ForEach` identity, which a lazy list makes it from.
    /// `_ScrollTargetCellProviding`: the row cell holding `node` (UIKit's cells on iOS; AppKit's
    /// 24 pt rows on macOS, where `scrollTo` lands the row and not its text: list/scroll-to).
    package func cellFrameInRoot(containing node: ViewNode) -> CGRect? {
        // The identifier sits around the row (id(_:) on a row is looked through to its content)
        // or somewhere inside it.
        let inside = Set(node.descendants(where: { _ in true }).map { ObjectIdentifier($0) })
        guard let element = elements.first(where: { element in
            element.kind == .row && (inside.contains(ObjectIdentifier(element.node)) || element.node.descendants(where: { $0 === node }).first != nil)
        }) else { return nil }
        let origin = frameInRoot.origin
        return element.frame.offsetBy(dx: origin.x, dy: origin.y)
    }

    package func scrollToIndexedSection(_ entry: _SectionIndexEntry) {
        var ancestor = parent
        while let node = ancestor, !(node is _Scrollable) { ancestor = node.parent }
        guard let viewport = ancestor, let scrollable = viewport as? _Scrollable else { return }
        let made = elements.first { element in
            element.isSectionStart && element.node.layoutValue(for: SectionIndexLabelKey.self)?.text.resolvedString == entry.label
        }
        if let made {
            let delta = frameInRoot.minY + made.frame.minY - viewport.frameInRoot.minY
            _ = scrollable.scroll(by: CGSize(width: 0, height: delta))
        } else if let id = entry.id, let target = viewport as? _ScrollTarget {
            _ = target.scrollTo(id: id, anchor: .top)
        }
    }

    override package var paintedChildren: [ViewNode] { elements.map(\.node) }
    override package var structuralChildren: [ViewNode] { [child] + strips.values.flatMap { Array($0.values) } }
    override package var nodeDescription: String { "List" }

    override package func unmount() {
        for node in backgrounds.values { node.unmount() }
        for byEdge in strips.values { for node in byEdge.values { node.unmount() } }
        backgrounds.removeAll()
        super.unmount()
    }

    // MARK: Painting

    private func isSelected(_ element: Element) -> Bool {
        guard let selection = view.selection, !isSelectionDisabled(element) else { return false }
        if let value = linkValue(of: element), selection.accepts(value) { return selection.isSelected(value) }
        guard let id = selectionValue(of: element) else { return false }
        return selection.isSelected(id)
    }

    /// The value a row's selection holds: its `tag` where the selection takes that type (an
    /// explicit tag wins over the `ForEach` id, as in SwiftUI: SimpleToDo's `Set<ToDoItem>`
    /// over rows identified by the items' ids), else its id.
    private func selectionValue(of element: Element) -> AnyHashable? {
        if isSelectionDisabled(element) { return nil }
        if let selection = view.selection, let tag = element.node.layoutValue(for: TagKey.self), selection.accepts(tag) { return tag }
        return element.id
    }

    /// Whether `selectionDisabled(_:)` keeps the row from being selected.
    private func isSelectionDisabled(_ element: Element) -> Bool {
        element.node.layoutValue(for: SelectionDisabledKey.self)
    }

    /// The value of the value link a row is or holds (`NavigationLink(value:)`).
    private func linkActivation(of element: Element) -> _ActionBox? {
        element.node.layoutValue(for: NavigationLinkActivationKey.self)
            ?? element.node.descendants(where: { $0.layoutValue(for: NavigationLinkActivationKey.self) != nil }).first?.layoutValue(for: NavigationLinkActivationKey.self)
    }

    private func linkValue(of element: Element) -> AnyHashable? { linkActivation(of: element)?.linkValue }

    /// iOS inset grouped: the runs of rows between headers and footers, each a white card.
    private var cardFrames: [CGRect] {
        var cards: [CGRect] = []
        var current: CGRect?
        let spaced = environment._listRowSpacing != nil
        for element in elements {
            if element.kind == .row, !(element.isSectionStart && current != nil), !(spaced && current != nil) {
                current = current.map { $0.union(element.frame) } ?? element.frame
            } else {
                if let card = current { cards.append(card) }
                current = element.kind == .row ? element.frame : nil
            }
        }
        if let card = current { cards.append(card) }
        return cards.map { $0.insetBy(dx: profile.margin, dy: 0) }
    }

    /// The striped slots of an alternating list (macOS 27.0.1, Docs/elements/List.md, "Alternating
    /// rows"): every second row or footer, the first one plain; each section after the first starts
    /// again with a striped row; below the last row the stripes go on, a row's height each, to the
    /// bottom of the visible region.
    private func stripes() -> [(frame: CGRect, element: Int?)] {
        var result: [(frame: CGRect, element: Int?)] = []
        var striped = false
        for (index, element) in elements.enumerated() {
            if element.opensSection, index > 0 { striped = true }
            if element.kind == .header { continue }
            if striped { result.append((element.frame, index)) }
            striped.toggle()
        }
        var ancestor = parent
        while let node = ancestor, !(node is _Scrollable) { ancestor = node.parent }
        let bottom = (ancestor.map { $0.frameInRoot.maxY - frameInRoot.minY } ?? frame.height) - (profile.borderColor == nil ? 0 : PlatformMetrics.listBorderWidth)
        let height = environment._defaultMinListRowHeight ?? profile.minimumRowHeight
        var y = elements.last?.frame.maxY ?? profile.topInset
        while height > 0, y < bottom {
            if striped { result.append((CGRect(x: 0, y: y, width: frame.width, height: profile.borderColor == nil ? height : min(height, bottom - y)), nil)) }
            striped.toggle()
            y += height
        }
        return result
    }

    override package func paint(into list: inout DisplayList, context: PaintContext) {
        let selected = elements.map(isSelected)
        let cards = profile.cards ? cardFrames : []
        if profile.cards {
            for card in cards {
                list.append(.fillPath(Path(roundedRect: context.absoluteRect(card), cornerRadius: profile.cardCornerRadius, style: .continuous),
                                      environment._groupedCard))
            }
        }
        // Separators first: below each element that has one, from its content's leading edge to
        // the style's trailing margin; none next to a selected row, and a row background covers
        // its own (list/modifiers).
        // The list paints these itself, so it mirrors them itself right to left (layout/rtl-list,
        // ios/list/rtl): separators, and the disclosure chevrons below.
        let rightToLeft = environment.layoutDirection == .rightToLeft
        let mirrorAxis = layoutMinX + layoutMaxX
        func visual(_ rect: CGRect) -> CGRect {
            rightToLeft ? CGRect(x: mirrorAxis - rect.maxX, y: rect.minY, width: rect.width, height: rect.height) : rect
        }
        func visual(_ path: Path) -> Path {
            rightToLeft ? path.applying(CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: 2 * context.origin.x + mirrorAxis, ty: 0)) : path
        }
        // Two selected rows of a macOS list keep the line between them (white at 0.36 when the
        // list is focused) and join into one band; a line beside a single one goes.
        let joinsSelection = PlatformMetrics.listSelectionFill == nil && !profile.cards
        func joinsNext(_ index: Int) -> Bool {
            joinsSelection && elements.indices.contains(index) && index + 1 < elements.count && selected[index] && selected[index + 1]
                && elements[index].kind == .row && elements[index + 1].kind == .row && abs(elements[index].frame.maxY - elements[index + 1].frame.minY) < 0.01
        }
        func separatorLine(_ element: Element) -> CGRect {
            var x = element.contentFrame.minX + (element.separatorLeading ?? 0)
            // macOS right to left: every line is where a top-level row's is left to right,
            // whatever the row's depth or the outline's indent: from the list's margin on the
            // left to the line's usual end on the right (layout/rtl-list: 16 to 304;
            // layout/rtl-list-styles: a plain list's 8 to 320). Left to right list/outline
            // starts them at the row's text.
            var maxX = element.separatorTrailing.map { element.contentFrame.minX + $0 } ?? layoutMaxX - profile.separatorTrailing
            if rightToLeft, !environment.platformProfile.isIOS, !element.separatorLeadingIsExplicit {
                x = layoutMinX + profile.separatorTrailing
                if element.separatorTrailing == nil { maxX = layoutMaxX - profile.margin }
            }
            let line = CGRect(x: x, y: element.frame.maxY - PlatformMetrics.listSeparatorThickness,
                              width: max(0, maxX - x), height: PlatformMetrics.listSeparatorThickness)
            return context.absoluteRect(visual(line))
        }
        // iOS: the lines at both ends of a swiped row go.
        let swiped = environment.platformProfile.isIOS && swipe.map(presentedSwipeOffset) != 0 ? swipe?.row : nil
        for (index, element) in elements.enumerated() where element.separator {
            if selected[index] || (index + 1 < elements.count && selected[index + 1]), !joinsNext(index) { continue }
            if let swiped, swiped == index || swiped == index + 1 { continue }
            list.append(.fillRect(separatorLine(element), element.separatorTint?.resolve(in: environment) ?? environment._listSeparator))
        }
        for (index, element) in elements.enumerated() where element.topSeparator && !selected[index] {
            let color = element.topSeparatorTint?.resolve(in: environment) ?? environment._listSeparator
            // A card's top line spans the card; a plain list's is a row line.
            let x = profile.cards ? layoutMinX + profile.margin : element.contentFrame.minX
            let trailing = profile.cards ? profile.margin : profile.separatorTrailing
            let line = CGRect(x: x, y: element.frame.minY, width: max(0, layoutMaxX - trailing - x), height: PlatformMetrics.listSeparatorThickness)
            list.append(.fillRect(context.absoluteRect(visual(line)), color))
        }
        if profile.alternatesRowBackgrounds {
            let fill = environment._isDark ? PlatformMetrics.listAlternateRowFillDark : PlatformMetrics.listAlternateRowFill
            for (stripe, index) in stripes() where index.map({ !selected[$0] }) ?? true {
                list.append(profile.insetsStripes
                    ? .fillPath(Path(roundedRect: context.absoluteRect(stripe.insetBy(dx: PlatformMetrics.listSelectionInset, dy: 0)),
                                     cornerRadius: PlatformMetrics.listSelectionCornerRadius, style: .continuous), fill)
                    : .fillRect(context.absoluteRect(stripe.insetBy(dx: profile.borderColor == nil ? 0 : PlatformMetrics.listBorderWidth, dy: 0)), fill))
            }
        }
        let outline = hasOutline
        // While a row is being reordered it is painted last, lifted (scaled up a little under a
        // shadow) at its drag offset; the rows it has passed shift into the gap it left.
        let lifted = reordering ? pressedRow : nil
        let liftedShift = lifted.map { reorderShifts(for: $0) } ?? [:]
        for (index, element) in elements.enumerated() where !element.isHidden && index != lifted {
            if let shift = liftedShift[index], shift != 0 {
                list.append(.save)
                list.append(.concat(CGAffineTransform(translationX: 0, y: shift)))
            }
            defer { if let shift = liftedShift[index], shift != 0 { list.append(.restore) } }
            if outline, element.kind == .row, let row = outlineRow(element), row.hasChildren {
                // iOS: the chevron stands at the row's trailing edge, in the label colour (ios/disclosure/form).
                if PlatformMetrics.disclosureChevronTrailing {
                    let path = _DisclosureChevronShape.trailingPath(maxX: context.origin.x + element.contentFrame.maxX, midY: context.origin.y + element.frame.midY,
                                                                    isExpanded: row.isExpanded)
                    list.append(.strokePath(visual(path), style: StrokeStyle(lineWidth: PlatformMetrics.disclosureChevronStroke, lineCap: .round, lineJoin: .round), environment._ink(1)))
                }
                // The disclosure chevron: 1 pt grey, pointing right, or down while expanded.
                let centre = CGPoint(x: context.origin.x + PlatformMetrics.listOutlineChevronCentre + CGFloat(row.depth) * PlatformMetrics.listOutlineLevelIndent,
                                     y: context.origin.y + element.frame.midY)
                let size = PlatformMetrics.listOutlineChevronSize
                var chevron = Path()
                if row.isExpanded {
                    chevron.move(to: CGPoint(x: centre.x - size.height / 2 - 0.5, y: centre.y - size.width / 2 + 0.5))
                    chevron.addLine(to: CGPoint(x: centre.x, y: centre.y + size.width / 2 - 0.5))
                    chevron.addLine(to: CGPoint(x: centre.x + size.height / 2 + 0.5, y: centre.y - size.width / 2 + 0.5))
                } else {
                    chevron.move(to: CGPoint(x: centre.x - size.width / 2, y: centre.y - size.height / 2))
                    chevron.addLine(to: CGPoint(x: centre.x + size.width / 2, y: centre.y))
                    chevron.addLine(to: CGPoint(x: centre.x - size.width / 2, y: centre.y + size.height / 2))
                }
                if !PlatformMetrics.disclosureChevronTrailing {
                    list.append(.strokePath(visual(chevron), style: StrokeStyle(lineWidth: 1, lineCap: .round, lineJoin: .round), environment._ink(PlatformMetrics.listOutlineChevronAlpha)))
                }
            }
            if element.kind == .row, let background = backgrounds[ObjectIdentifier(element.node)] {
                for layer in background.layoutChildren { layer.paint(into: &list, context: context.child(at: layer.presentedFrame)) }
            }
            if swiped == index, let state = swipe, backgrounds[ObjectIdentifier(element.node)] == nil {
                // iOS: the swiped row is a grey slab over the list's ground, rounded like a card
                // at the end it uncovers the actions from.
                let row = CGRect(x: layoutMinX + profile.margin, y: element.frame.minY, width: layoutMaxX - layoutMinX - 2 * profile.margin, height: element.frame.height)
                let shift = presentedSwipeOffset(state), radius = PlatformMetrics.listGroupedCornerRadius
                let ground = profile.cards ? profile.background.resolve(in: environment) : nil
                list.append(.save)
                let card = cards.first { $0.contains(CGPoint(x: $0.midX, y: element.frame.midY)) }
                list.append(.clipPath(Path(roundedRect: context.absoluteRect(card ?? row), cornerRadius: card == nil ? 0 : profile.cardCornerRadius, style: .continuous)))
                list.append(.fillRect(context.absoluteRect(row), ground ?? environment._windowBackground))
                let radii = shift < 0 ? RectangleCornerRadii(bottomTrailing: radius, topTrailing: radius) : RectangleCornerRadii(topLeading: radius, bottomLeading: radius)
                list.append(.fillPath(Path(roundedRect: context.absoluteRect(row.offsetBy(dx: shift, dy: 0)), cornerRadii: radii, style: .continuous),
                                      environment._isDark ? PlatformMetrics.swipedRowFillDark : PlatformMetrics.swipedRowFill))
                list.append(.restore)
            }
            let focusedSelection = selected[index] && PlatformMetrics.listSelectionFill == nil && isFocusedInKeyWindow
            if selected[index] {
                let cell = context.absoluteRect(element.frame.insetBy(dx: PlatformMetrics.listSelectionInset, dy: 0))
                // A focused list in a key window shows its selection in the system's selected
                // content colour with white text (measured); elsewhere the grey band; iOS fills
                // the row with its grey.
                // A card's selection stays inside the card (ios/list/multiselect: the fill ends at
                // the card's rounded edges).
                let card = cards.first { $0.contains(CGPoint(x: $0.midX, y: element.frame.midY)) }
                if let card {
                    list.append(.save)
                    list.append(.clipPath(Path(roundedRect: context.absoluteRect(card), cornerRadius: profile.cardCornerRadius, style: .continuous)))
                }
                if let fill = PlatformMetrics.listSelectionFill {
                    list.append(.fillRRect(cell, cornerRadius: PlatformMetrics.listSelectionCornerRadius, fill))
                } else {
                    // Joined rows each paint their part of the band's one rounded rectangle.
                    var first = index, last = index
                    while joinsNext(first - 1) { first -= 1 }
                    while joinsNext(last) { last += 1 }
                    let band = context.absoluteRect(elements[first].frame.union(elements[last].frame).insetBy(dx: PlatformMetrics.listSelectionInset, dy: 0))
                    if first != last { list.append(.save); list.append(.clipRect(cell)) }
                    list.append(.fillPath(Path(roundedRect: band, cornerRadius: PlatformMetrics.listSelectionCornerRadius, style: .continuous),
                                          focusedSelection ? environment._focusedSelectionFill : environment._ink(PlatformMetrics.listSelectionAlpha)))
                    if first != last { list.append(.restore) }
                    if focusedSelection, element.separator, joinsNext(index) {
                        list.append(.fillRect(separatorLine(element), RGBA(red: 1, green: 1, blue: 1, alpha: PlatformMetrics.listFocusedSeparatorAlpha)))
                    }
                }
                if card != nil { list.append(.restore) }
            }
            _SelectionInk.painting(focusedSelection) {
                element.node.paint(into: &list, context: context.child(at: element.node.presentedFrame))
            }
            if let state = swipe, state.row == index, presentedSwipeOffset(state) != 0 {
                // The revealed strip, clipped to the card.
                let edge: HorizontalEdge = presentedSwipeOffset(state) < 0 ? .trailing : .leading
                if let strip = strips[ObjectIdentifier(element.node)]?[edge], let target = stripNode(strip) {
                    let card = CGRect(x: layoutMinX + profile.margin, y: element.frame.minY, width: layoutMaxX - layoutMinX - 2 * profile.margin, height: element.frame.height)
                    list.append(.save)
                    list.append(.clipRect(context.absoluteRect(card)))
                    target.paint(into: &list, context: context.child(at: target.presentedFrame))
                    list.append(.restore)
                }
            }
            if editingAccessories, element.kind == .row { paintEditAccessories(for: element, into: &list, context: context) }
            // iOS: a navigation link row shows a chevron at its trailing edge.
            if profile.linkChevron, element.kind == .row, let link = element.node.layoutValue(for: NavigationLinkActivationKey.self) {
                let size = PlatformMetrics.listLinkChevronSize
                let right = context.origin.x + element.contentFrame.maxX - PlatformMetrics.listLinkChevronTrailing
                let midY = context.origin.y + element.frame.midY
                var chevron = Path()
                chevron.move(to: CGPoint(x: right - size.width, y: midY - size.height / 2))
                chevron.addLine(to: CGPoint(x: right, y: midY))
                chevron.addLine(to: CGPoint(x: right - size.width, y: midY + size.height / 2))
                // Right to left it is at the row's left end, pointing left (ios/nav/rtl).
                list.append(.strokePath(visual(chevron), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round), (environment._isDark ? PlatformMetrics.listLinkChevronColorDark : PlatformMetrics.listLinkChevronColor).multiplyingAlpha(by: PlatformMetrics.listLinkChevronAlpha * (link.isDisabledLink ? PlatformMetrics.disabledLinkRowOpacity : 1))))
            }
        }
        // Rows removed under an animation linger as ghosts until their transition ends.
        paintExiting(into: &list, context: context)
        if let lifted, lifted < elements.count {
            let element = elements[lifted]
            let scale = PlatformMetrics.reorderLiftScale
            let centre = CGPoint(x: context.origin.x + element.frame.midX, y: context.origin.y + element.frame.midY + dragOffset)
            list.append(.beginShadow(environment._ink(PlatformMetrics.reorderLiftShadowAlpha), radius: PlatformMetrics.reorderLiftShadowRadius, offset: CGSize(width: 0, height: 2)))
            list.append(.save)
            list.append(.concat(CGAffineTransform(translationX: centre.x, y: centre.y).scaledBy(x: scale, y: scale).translatedBy(x: -centre.x + 0, y: -centre.y + 0)))
            list.append(.concat(CGAffineTransform(translationX: 0, y: dragOffset)))
            let cell = context.absoluteRect(element.frame.insetBy(dx: PlatformMetrics.listSelectionInset, dy: 0))
            list.append(.fillRRect(cell, cornerRadius: PlatformMetrics.listSelectionCornerRadius, environment._controlBackground))
            if let background = backgrounds[ObjectIdentifier(element.node)] {
                for layer in background.layoutChildren { layer.paint(into: &list, context: context.child(at: layer.presentedFrame)) }
            }
            element.node.paint(into: &list, context: context.child(at: element.node.presentedFrame))
            if editingAccessories, element.kind == .row { paintEditAccessories(for: element, into: &list, context: context) }
            list.append(.restore)
            list.append(.endGroup)
        }
        // The insertion line of a targeted drop between the rows: 2 pt of accent across the
        // rows' content width, with a 6 pt ring at its leading end (approximate, unmeasured).
        if let insertion = dropInsertion, let row = elements.first(where: { $0.kind == .row && $0.owner === insertion.owner }) {
            let accent = Color.accentColor.resolve(in: environment)
            let x = row.contentFrame.minX
            let width = max(0, layoutMaxX - profile.separatorTrailing - x)
            let y = context.origin.y + insertion.y
            list.append(.fillRect(CGRect(x: context.origin.x + x + 3, y: y - 1, width: width - 3, height: 2), accent))
            list.append(.strokePath(Path(ellipseIn: CGRect(x: context.origin.x + x - 3, y: y - 3, width: 6, height: 6)), style: StrokeStyle(lineWidth: 2), accent))
        }
    }

    // MARK: Drops between the rows (sw-dragdrop-os: `ForEach.dropDestination`, `onInsert`)

    /// The targeted insertion: the `ForEach` whose rows take the drop, the offset and the line's y.
    private struct DropInsertion {
        let owner: any _ForEachNodeProviding
        let offset: Int
        let y: CGFloat
    }
    private var dropInsertion: DropInsertion?

    /// The `ForEach`s whose rows accept `item`.
    private func dropOwners(for item: _TransferItem) -> [any _ForEachNodeProviding] {
        var owners: [any _ForEachNodeProviding] = []
        for element in elements where element.kind == .row {
            guard let owner = element.owner, let drop = owner._dropInsert, !owners.contains(where: { $0 === owner }), drop.accepts(item) else { continue }
            owners.append(owner)
        }
        return owners
    }

    /// Where `item` dropped at `point` would go: among the rows of the nearest accepting
    /// `ForEach`, before the first row whose middle the point is above, else after the last.
    private func insertion(for item: _TransferItem, at point: CGPoint) -> DropInsertion? {
        let owners = dropOwners(for: item)
        guard !owners.isEmpty else { return nil }
        let rows = elements.filter { $0.kind == .row && $0.owner.map { owner in owners.contains { $0 === owner } } ?? false }
        guard let nearest = rows.min(by: { abs($0.frame.midY - point.y) < abs($1.frame.midY - point.y) }), let owner = nearest.owner else {
            // No rows yet: the drop inserts at the start of the first ForEach.
            return DropInsertion(owner: owners[0], offset: 0, y: 0)
        }
        let siblings = rows.filter { $0.owner === owner }
        for row in siblings where point.y < row.frame.midY {
            return DropInsertion(owner: owner, offset: row.offset, y: row.frame.minY)
        }
        let last = siblings.last ?? nearest
        return DropInsertion(owner: owner, offset: last.offset + 1, y: last.frame.maxY)
    }

    package func accepts(_ item: _TransferItem) -> Bool { !dropOwners(for: item).isEmpty }

    package func setTargeted(_ targeted: Bool) {
        if !targeted, let insertion = dropInsertion {
            dropInsertion = nil
            insertion.owner._dropInsert?.isTargeted(false)
            runtime.setNeedsDisplay()
        }
    }

    package func dragUpdated(_ item: _TransferItem, at point: CGPoint) {
        let next = insertion(for: item, at: point)
        if next?.owner !== dropInsertion?.owner {
            dropInsertion?.owner._dropInsert?.isTargeted(false)
            next?.owner._dropInsert?.isTargeted(true)
        }
        dropInsertion = next
        runtime.setNeedsDisplay()
    }

    package func perform(_ item: _TransferItem, at point: CGPoint) -> Bool {
        guard let insertion = insertion(for: item, at: point), let drop = insertion.owner._dropInsert else { return false }
        drop.perform(item, insertion.offset, point)
        return true
    }

    /// iOS edit mode (ios/list/editing): a red disc with a white minus at the row's leading edge
    /// when the row can be deleted, three grey lines at its trailing edge when it can be moved.
    private func paintEditAccessories(for element: Element, into list: inout DisplayList, context: PaintContext) {
        let midY = element.frame.midY
        // The disc's top sits on the pixel at or under the row's centre less half its size.
        let scale = max(1, environment.displayScale)
        func discTop(_ size: CGFloat) -> CGFloat {
            let top = context.origin.y + midY - size / 2
            return (top * scale - 0.001).rounded(.up) / scale - context.origin.y
        }
        if selectionCircles, let id = selectionValue(of: element), let selection = view.selection {
            let size = PlatformMetrics.listEditCircleSize
            let disc = context.absoluteRect(CGRect(x: layoutMinX + profile.margin + PlatformMetrics.listEditCircleInset, y: discTop(size), width: size, height: size))
            if selection.isSelected(id) {
                list.append(.fillPath(Path(ellipseIn: disc), PlatformMetrics.listSelectionCircleFill))
                var check = Path()
                check.move(to: CGPoint(x: disc.minX + size * 0.28, y: disc.minY + size * 0.53))
                check.addLine(to: CGPoint(x: disc.minX + size * 0.44, y: disc.minY + size * 0.69))
                check.addLine(to: CGPoint(x: disc.minX + size * 0.73, y: disc.minY + size * 0.36))
                list.append(.strokePath(check, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round), RGBA(r: 255, g: 255, b: 255)))
            } else {
                let ring = PlatformMetrics.listSelectionCircleStroke
                list.append(.strokePath(Path(ellipseIn: disc.insetBy(dx: ring / 2, dy: ring / 2)), style: StrokeStyle(lineWidth: ring), PlatformMetrics.listEditGripFill))
            }
        } else if canDelete(element) {
            let size = PlatformMetrics.listEditCircleSize
            let disc = CGRect(x: layoutMinX + profile.margin + PlatformMetrics.listEditCircleInset, y: discTop(size), width: size, height: size)
            list.append(.fillPath(Path(ellipseIn: context.absoluteRect(disc)), PlatformMetrics.listEditCircleFill))
            let minus = PlatformMetrics.listEditMinusSize
            // The minus turns a quarter turn into a bar while the row's Delete is revealed.
            let revealed = swipe.map { $0.revealed && elements.indices.contains($0.row) && elements[$0.row].node === element.node } ?? false
            let bar = revealed ? CGRect(x: disc.midX - minus.height / 2, y: disc.midY - minus.width / 2, width: minus.height, height: minus.width)
                : CGRect(x: disc.midX - minus.width / 2, y: disc.midY - minus.height / 2, width: minus.width, height: minus.height)
            list.append(.fillRect(context.absoluteRect(bar), RGBA(r: 255, g: 255, b: 255)))
        }
        if canMove(element) {
            let line = PlatformMetrics.listEditGripLineSize
            let right = layoutMaxX - profile.margin - PlatformMetrics.listEditGripTrailingInset
            for index in -1...1 {
                let y = midY + CGFloat(index) * PlatformMetrics.listEditGripPitch - line.height / 2
                list.append(.fillRect(context.absoluteRect(CGRect(x: right - line.width, y: y, width: line.width, height: line.height)), PlatformMetrics.listEditGripFill))
            }
        }
    }

    // MARK: Selection

    /// Whether the list has keyboard focus in the key window (the accent selection).
    private var isFocusedInKeyWindow: Bool { runtime.focusedIdentifier == identifier && runtime.hostIsFocused }

    package func pressBegan() {}
    package func pressEnded(inside: Bool) {}

    // MARK: Reordering (onMove)

    /// The row a press started on, and how far it has been dragged along the list.
    private var pressedRow: Int?
    private var pressStart: CGPoint = .zero
    private var dragOffset: CGFloat = 0
    private var reordering = false

    // MARK: Swipe actions (swipeActions, the implicit Delete of onDelete on iOS)

    /// The row shifted sideways: its index, its offset (negative reveals the trailing edge) and
    /// whether the offset rests open at an edge.
    private struct Swipe {
        var row: Int
        var offset: CGFloat = 0
        var open = false
        var dragging = false
        var startOffset: CGFloat = 0
        /// The finger's distance from where it started plus the resting offset (unresisted).
        var travel: CGFloat = 0
        /// The offset eases from `from` to `offset` over the settle duration from `start`.
        var settle: (from: CGFloat, start: Double)?
        /// iOS edit mode: the Delete revealed by a press on the row's edit circle.
        var revealed = false
        /// macOS: a trackpad's sideways scroll accumulated over the row.
        var wheel: CGFloat = 0
    }
    private var swipe: Swipe? {
        didSet { reportSwipePresentation(from: oldValue) }
    }
    /// The mounted action strips per row (by the row node), per edge.
    private var strips: [ObjectIdentifier: [HorizontalEdge: TypedNode<AnyView>]] = [:]

    /// The action sets of a row: its `swipeActions` (a trackpad swipes them on macOS too) and,
    /// on iOS, a trailing Delete for a row of a `ForEach` with `onDelete` that declares no
    /// trailing actions itself. Edit mode swipes nothing, but a press on the edit circle reveals
    /// the Delete (`revealing`).
    private func actionSets(for element: Element, revealing: Bool = false) -> [_SwipeActionSet] {
        guard element.kind == .row else { return [] }
        if isEditing && !revealing { return [] }
        var sets = isEditing ? [] : element.node.layoutValue(for: SwipeActionsKey.self)
        if environment.platformProfile.isIOS, !sets.contains(where: { $0.edge == .trailing }), canDelete(element), let owner = element.owner, let delete = owner._onDelete {
            let offset = element.offset
            sets.append(_SwipeActionSet(edge: .trailing, allowsFullSwipe: !isEditing, content: AnyView(Button("Delete", role: .destructive) { delete(IndexSet(integer: offset)) })))
        }
        return sets
    }

    /// Mounts or updates the strip of an edge's actions for a row; nil when it has none.
    private func strip(for element: Element, edge: HorizontalEdge) -> TypedNode<AnyView>? {
        let revealing = swipe.map { $0.revealed && elements.indices.contains($0.row) && elements[$0.row].node === element.node } ?? false
        let sets = actionSets(for: element, revealing: revealing).filter { $0.edge == edge }
        let key = ObjectIdentifier(element.node)
        guard !sets.isEmpty else {
            if let node = strips[key]?[edge] { node.unmount(); strips[key]?[edge] = nil }
            return nil
        }
        guard environment.platformProfile.isIOS else {
            let view = AnyView(HStack(spacing: 0) { ForEach(Array(sets.enumerated()), id: \.offset) { $0.element.content } }
                .buttonStyle(_SwipeActionButtonStyle()).font(.body))
            return mountStrip(view, key: key, edge: edge, environment: sets.first?.environment)
        }
        func view(_ look: _SwipeStripLook) -> AnyView {
            AnyView(HStack(spacing: PlatformMetrics.swipePillGap) { ForEach(Array(sets.enumerated()), id: \.offset) { $0.element.content } }
                .buttonStyle(_SwipeActionButtonStyle()).environment(\._swipeStripLook, look)
                .environment(\._lazyContainerAxis, nil)   // a strip mounts all its buttons
                .padding(.horizontal, PlatformMetrics.swipePillGap))
        }
        // The buttons decide the look together, once they are mounted.
        var look = _SwipeStripLook(rowHeight: element.frame.height)
        let declared = sets.first?.environment
        var node = mountStrip(view(look), key: key, edge: edge, environment: declared)
        for _ in 0..<2 {
            let next = stripLook(of: node, rowHeight: element.frame.height)
            if next == look { break }
            look = next
            node = mountStrip(view(look), key: key, edge: edge, environment: declared)
        }
        return node
    }

    /// A strip takes the environment its row declared the actions in, else the list's.
    private func mountStrip(_ view: AnyView, key: ObjectIdentifier, edge: HorizontalEdge, environment declared: EnvironmentValues?) -> TypedNode<AnyView> {
        let environment = declared ?? environment
        if let node = strips[key]?[edge] {
            node.update(view: view, environment: environment, force: false)
            return node
        }
        let node = AnyView._makeNode(_NodeContext(view: view, parent: self, environment: environment))
        strips[key, default: [:]][edge] = node
        return node
    }

    /// iOS 27.2's rules for the pills of one strip (Docs/elements/List.md, Swipe actions).
    private func stripLook(of strip: TypedNode<AnyView>, rowHeight: CGFloat) -> _SwipeStripLook {
        /// A symbol's width at its size alone in a pill (`swipePillIconSize`), though beside a title it
        /// is drawn at the title's; any other image's own.
        @MainActor func fullWidth(_ icon: ViewNode) -> CGFloat {
            if let image = icon as? ImageNode, let name = image.symbolName,
               let size = SystemSymbolMetrics.size(named: name, pointSize: PlatformMetrics.swipePillIconSize, weight: .regular, scale: image.environment.imageScale, extended: runtime.extendedSymbolMetrics) {
                return size.width
            }
            return icon.sizeThatFits(.unspecified).width
        }
        let labels = strip.descendants(where: { $0 is ButtonHostNode }).map { button -> (icon: CGFloat?, title: CGFloat?) in
            @MainActor func width(_ matches: (ViewNode) -> Bool) -> CGFloat? { button.descendants(where: matches).first?.sizeThatFits(.unspecified).width }
            return (button.descendants(where: { $0 is any _ImageNodeMarker }).first.map(fullWidth), width { $0 is TextNode })
        }
        var look = _SwipeStripLook(rowHeight: rowHeight)
        look.hasPlainTitle = labels.contains { $0.icon == nil }
        if labels.allSatisfy({ $0.icon != nil && $0.title != nil }) {
            let titles = labels.compactMap(\.title).max() ?? 0
            look.stacked = _SwipeStripLook.stackedHeight(rowHeight) >= PlatformMetrics.swipePillStackedMinHeight
            if look.stacked {
                look.width = max(look.iconWidth, titles)
            } else {
                let widest = labels.map { ($0.icon ?? 0) + PlatformMetrics.swipePillTitleSpacing + ($0.title ?? 0) }.max() ?? 0
                look.width = widest + 2 * PlatformMetrics.swipePillPadding
            }
        } else if labels.allSatisfy({ $0.icon == nil }) {
            look.width = (labels.compactMap(\.title).max() ?? 0) + 2 * PlatformMetrics.swipePillPadding
        }
        if !look.stacked, let width = look.width, width > PlatformMetrics.swipePillSharedMaxWidth { look.width = nil }
        return look
    }

    private func stripNode(_ node: TypedNode<AnyView>) -> ViewNode? { node.layoutChildren.first }

    /// The row whose Delete a circle press revealed, waiting for its strip's width.
    private var pendingReveal: Int?

    /// Lays the strips out beside the row content, shifted with it.
    private func layoutStrips() {
        if let index = pendingReveal, var state = swipe, state.row == index {
            pendingReveal = nil
            for edge in [HorizontalEdge.trailing] { _ = strip(for: elements[index], edge: edge).flatMap(stripNode).map { $0.sizeThatFits(ProposedViewSize(width: nil, height: elements[index].frame.height)) } }
            if let strip = strip(for: elements[index], edge: .trailing), let target = stripNode(strip) {
                let width = target.sizeThatFits(ProposedViewSize(width: nil, height: elements[index].frame.height)).width
                settle(&state, to: -width)
                swipe = state
            }
        }
        var live: Set<ObjectIdentifier> = []
        for (index, element) in elements.enumerated() where element.kind == .row {
            let shift = swipe?.row == index ? presentedSwipeOffset(swipe!) : 0
            live.insert(ObjectIdentifier(element.node))
            for edge in [HorizontalEdge.leading, .trailing] {
                guard let strip = strip(for: element, edge: edge), let target = stripNode(strip) else { continue }
                let size = target.sizeThatFits(ProposedViewSize(width: nil, height: element.frame.height))
                let cardLeft = layoutMinX + profile.margin, cardRight = layoutMaxX - profile.margin
                let x = edge == .trailing ? cardRight + shift : cardLeft + shift - size.width
                target.place(at: CGPoint(x: x, y: element.frame.minY), anchor: .topLeading, proposal: ProposedViewSize(width: size.width, height: element.frame.height), by: self)
                // The first declared action is the outermost: a trailing strip's cells run from
                // its far edge back, so they are placed again in reverse order.
                if edge == .trailing {
                    // The cells: each button's outermost ancestor below the stack, in declaration order.
                    var stack: ViewNode = target
                    while true {
                        if let modifier = stack as? any _UnaryLayoutModifier { stack = modifier.modifiedContent }
                        else if !stack.isLayoutNode, let child = stack.layoutChildren.first { stack = child }   // an environment writer
                        else { break }
                    }
                    var cells: [ViewNode] = []
                    for button in stack.descendants(where: { $0 is ButtonHostNode }) {
                        // The outermost layout node below the first container on the way up.
                        var cell: ViewNode = button, node: ViewNode = button
                        while let parent = node.parent, parent !== stack, parent !== target {
                            if parent.isLayoutNode {
                                if parent.layoutChildren.count > 1 { break }
                                cell = parent
                            }
                            node = parent
                        }
                        if !cells.contains(where: { $0 === cell }) { cells.append(cell) }
                    }
                    let gap = environment.platformProfile.isIOS ? PlatformMetrics.swipePillGap : 0
                    var cellX = stack.frame.width
                    for cell in cells {
                        cellX -= cell.frame.width
                        cell.moveFrame(toOrigin: CGPoint(x: cellX, y: cell.frame.minY))
                        cellX -= gap
                    }
                }
            }
        }
        for (key, byEdge) in strips where !live.contains(key) {
            for node in byEdge.values { node.unmount() }
            strips[key] = nil
        }
    }

    /// The width of a row's strip at an edge (0 without one).
    private func stripWidth(_ index: Int, _ edge: HorizontalEdge) -> CGFloat {
        guard index < elements.count, let strip = strips[ObjectIdentifier(elements[index].node)]?[edge], let target = stripNode(strip) else { return 0 }
        return target.frame.width
    }

    /// The row and edge whose actions a swipe state shows: any offset off the rest.
    private func presentedSwipe(_ state: Swipe?) -> (node: ViewNode, edge: HorizontalEdge)? {
        guard let state, state.offset != 0, elements.indices.contains(state.row) else { return nil }
        return (elements[state.row].node, state.offset < 0 ? .trailing : .leading)
    }

    /// Tells a row's `onPresentationChanged` when its actions come into view or go.
    private func reportSwipePresentation(from old: Swipe?) {
        let before = presentedSwipe(old), after = presentedSwipe(swipe)
        guard before?.node !== after?.node || before?.edge != after?.edge else { return }
        func report(_ shown: (node: ViewNode, edge: HorizontalEdge)?, _ value: Bool) {
            guard let shown, let element = elements.first(where: { $0.node === shown.node }) else { return }
            for set in actionSets(for: element) where set.edge == shown.edge { set.onPresentationChanged?(value) }
        }
        report(before, false)
        report(after, true)
    }

    private func closeSwipe() {
        guard var state = swipe else { return }
        guard state.offset != 0 else { swipe = nil; runtime.requestFullLayout(); return }
        // The row eases shut; the state goes once it is there.
        state.open = false
        state.revealed = false
        settle(&state, to: 0)
        swipe = state
        runtime.requestFullLayout()
    }

    /// Starts easing the swiped row from its offset to `target` (swipeSettleDuration, ease-out).
    private func settle(_ state: inout Swipe, to target: CGFloat) {
        state.settle = (state.offset, runtime.animationClock)
        state.offset = target
        runtime.subscribeFrames(self)
    }

    /// The offset shown this frame: the settling tween, else the resting offset.
    private func presentedSwipeOffset(_ state: Swipe) -> CGFloat {
        guard let settle = state.settle else { return state.offset }
        let duration = environment.platformProfile.metrics.swipeSettleDuration
        let t = min(1, max(0, (runtime.animationClock - settle.start) / max(0.001, duration)))
        let eased = 1 - (1 - t) * (1 - t)
        return settle.from + (state.offset - settle.from) * CGFloat(eased)
    }

    package func frameDidAdvance() {
        guard var state = swipe, let settle = state.settle else { runtime.unsubscribeFrames(self); return }
        let duration = environment.platformProfile.metrics.swipeSettleDuration
        if runtime.animationClock - settle.start >= duration {
            state.settle = nil
            swipe = state.offset == 0 && !state.open ? nil : state
            runtime.unsubscribeFrames(self)
        }
        runtime.requestFullLayout()
    }

    /// Runs the outermost action of the strip at `edge` of the swiped row (a full swipe).
    private func performFirstAction(row: Int, edge: HorizontalEdge) {
        guard let strip = strips[ObjectIdentifier(elements[row].node)]?[edge] else { return }
        guard let button = strip.descendants(where: { $0 is ButtonHostNode }).first as? ButtonHostNode else { return }
        button.pressBegan()
        button.pressEnded(inside: true)
    }

    package func pressBegan(at point: CGPoint) {
        pressedRow = elements.firstIndex { $0.kind == .row && $0.frame.contains(point) }
        pressStart = point
        dragOffset = 0
        reordering = false
    }

    /// A row whose `ForEach` has `onMove` follows a vertical drag (macOS: any press on it; iOS: a
    /// press on its reorder grip in edit mode).
    package var dragAxes: Axis.Set {
        guard let index = pressedRow else { return [] }
        if swipe != nil || !actionSets(for: elements[index]).isEmpty { return canMove(elements[index]) && isEditing ? [.horizontal, .vertical] : .horizontal }
        guard canMove(elements[index]) else { return [] }
        if environment.platformProfile.isIOS {
            // Read through the profile: presses arrive outside a layout pass's metrics selection.
            let grip = elements[index].frame.maxX - environment.platformProfile.metrics.listEditGripWidth
            return isEditing && pressStart.x >= grip ? .vertical : []
        }
        return .vertical
    }

    package func pressMoved(to point: CGPoint) {
        guard let index = pressedRow else { return }
        let dx = point.x - pressStart.x, dy = point.y - pressStart.y
        let slop = environment.platformProfile.metrics.panSlop
        // A sideways drag on a row with actions swipes it; a drag along the list reorders.
        if !reordering, !actionSets(for: elements[index]).isEmpty, swipe?.dragging == true || (abs(dx) >= slop && abs(dx) > abs(dy)) {
            var state = swipe?.row == index ? swipe! : Swipe(row: index)
            if !state.dragging { state.dragging = true; state.startOffset = state.offset }
            let trailing = stripWidth(index, .trailing), leading = stripWidth(index, .leading)
            var offset = state.startOffset + dx
            state.travel = offset
            // Past the strip the row follows the finger at a third of its distance; without a
            // strip on that side it stays put.
            if offset < -trailing { offset = trailing > 0 ? -trailing + (offset + trailing) / 3 : 0 }
            if offset > leading { offset = leading > 0 ? leading + (offset - leading) / 3 : 0 }
            state.offset = offset
            swipe = state
            runtime.requestFullLayout()
            return
        }
        guard canMove(elements[index]), swipe?.dragging != true else { return }
        dragOffset = dy
        if abs(dragOffset) >= slop { reordering = true }
        if reordering { runtime.setNeedsDisplay() }
    }

    /// Ends a swipe: past `swipeFullFraction` of the row it performs the first action of that
    /// edge (when allowed), past half the strip it rests open, else it closes.
    private func finishSwipe(at point: CGPoint) {
        guard var state = swipe else { return }
        state.dragging = false
        let row = state.row
        let edge: HorizontalEdge = state.offset < 0 ? .trailing : .leading
        let width = stripWidth(row, edge)
        let sets = actionSets(for: elements[row]).filter { $0.edge == edge }
        let full = sets.contains { $0.allowsFullSwipe } && abs(state.travel) >= elements[row].frame.width * environment.platformProfile.metrics.swipeFullFraction
        if full {
            swipe = nil
            performFirstAction(row: row, edge: edge)
            runtime.requestFullLayout()
            return
        }
        if width > 0, abs(state.offset) >= width / 2 {
            state.open = true
            settle(&state, to: edge == .trailing ? -width : width)
            swipe = state
        } else {
            settle(&state, to: 0)
            swipe = state
        }
        runtime.requestFullLayout()
    }

    // MARK: macOS trackpad swipes (sw-list-editing-rest)

    /// A trackpad's sideways scroll over a row with actions: past the threshold the row opens
    /// (toward the strip's edge) or shuts (the other way). Returns whether the list took it.
    package func swipeWheel(by dx: CGFloat, at point: CGPoint) -> Bool {
        guard !environment.platformProfile.isIOS, swipe?.dragging != true,
              let index = elements.firstIndex(where: { $0.kind == .row && $0.frame.contains(point) }) else { return false }
        let sets = actionSets(for: elements[index])
        guard !sets.isEmpty else { return false }
        var state = swipe?.row == index ? swipe! : Swipe(row: index)
        if swipe != nil, swipe!.row != index { closeSwipe(); state = Swipe(row: index) }
        state.wheel += dx
        let threshold = environment.platformProfile.metrics.swipeWheelThreshold
        if state.wheel <= -threshold, !state.open || state.offset > 0 {
            // Scrolling leftwards reveals the trailing strip (or shuts a leading one).
            let width = stripWidth(index, .trailing)
            state.wheel = 0
            if state.offset > 0 || width == 0 { state.open = false; settle(&state, to: 0) } else { state.open = true; settle(&state, to: -width) }
        } else if state.wheel >= threshold, !state.open || state.offset < 0 {
            let width = stripWidth(index, .leading)
            state.wheel = 0
            if state.offset < 0 || width == 0 { state.open = false; settle(&state, to: 0) } else { state.open = true; settle(&state, to: width) }
        }
        swipe = state
        runtime.requestFullLayout()
        return true
    }

    /// iOS edit mode with rows that can be deleted or moved shows the accessories.
    private var editingAccessories: Bool { isEditing && PlatformMetrics.listEditLeadingInset > 0 }
    /// iOS edit mode with a multiple selection: every row shows a selection circle
    /// (ios/list/multiselect: 22 pt, 17 in from the card, a 1.5 pt grey ring; filled with the
    /// accent and a white check when selected).
    private var selectionCircles: Bool { editingAccessories && view.selection?.isMultiple == true }

    // MARK: Outlines (list/outline: `List(_:children:)`, `OutlineGroup`, `DisclosureGroup` rows)

    private func outlineRow(_ element: Element) -> _OutlineRow? { element.node.layoutValue(for: OutlineRowKey.self) }
    private func outlineDepth(_ element: Element) -> Int { max(element.outlineDepth, outlineRow(element)?.depth ?? 0) }
    /// A list with any outline row moves every row in for the chevron column.
    private var hasOutline: Bool { elements.contains { outlineRow($0) != nil } }
    private func outlineIndent(_ element: Element, hasOutline: Bool) -> CGFloat {
        hasOutline ? PlatformMetrics.listOutlineIndent + CGFloat(outlineDepth(element)) * PlatformMetrics.listOutlineLevelIndent : 0
    }

    private func canMove(_ element: Element) -> Bool {
        element.owner?._onMove != nil && !element.node.layoutValue(for: MoveDisabledKey.self)
    }

    private func canDelete(_ element: Element) -> Bool {
        element.owner?._onDelete != nil && !element.node.layoutValue(for: DeleteDisabledKey.self)
    }

    package var isEditing: Bool { environment.editMode?.wrappedValue.isEditing ?? false }

    /// Where the lifted row would land now (its `ForEach` offset), from the drag offset.
    private func reorderDestination(for index: Int) -> Int? {
        guard let owner = elements[index].owner else { return nil }
        let siblings = elements.filter { $0.kind == .row && $0.owner === owner }
        let y = elements[index].frame.midY + dragOffset
        for element in siblings where y < element.frame.midY { return element.offset }
        return siblings.count
    }

    /// The rows the lifted row has passed, each shifted by its height into the gap (by element index).
    private func reorderShifts(for index: Int) -> [Int: CGFloat] {
        guard let owner = elements[index].owner, let destination = reorderDestination(for: index) else { return [:] }
        let from = elements[index].offset
        let height = elements[index].frame.height
        var shifts: [Int: CGFloat] = [:]
        for (elementIndex, element) in elements.enumerated() where element.kind == .row && element.owner === owner && elementIndex != index {
            if from < destination, element.offset > from, element.offset < destination { shifts[elementIndex] = -height }
            if from > destination, element.offset >= destination, element.offset < from { shifts[elementIndex] = height }
        }
        return shifts
    }

    /// Ends a reorder: the row lands before the row whose top the drop point passed, among the
    /// rows of the same `ForEach`, or, over the rows of another `ForEach` reordering in its own
    /// collection of the same container, among those, in that collection (#1199).
    private func finishReorder(at point: CGPoint) {
        defer { pressedRow = nil; reordering = false; dragOffset = 0 }
        guard let index = pressedRow, let owner = elements[index].owner, let move = owner._onMove else { return }
        let from = elements[index].offset
        if owner._reorderCollectionID != nil {
            let rows = elements.filter { $0.kind == .row && $0.owner != nil }
            let over = rows.first { $0.frame.minY <= point.y && point.y < $0.frame.maxY }
                ?? rows.min { abs($0.frame.midY - point.y) < abs($1.frame.midY - point.y) }
            if let other = over?.owner, other !== owner, other._reorderCollectionID != nil {
                let theirs = rows.filter { $0.owner === other }
                let destination = theirs.first { point.y < $0.frame.midY }?.offset ?? theirs.count
                if owner._reorderAcross(from: from, to: destination, in: other) {
                    runtime.setNeedsDisplay()
                    return
                }
            }
        }
        let siblings = elements.enumerated().filter { $0.element.kind == .row && $0.element.owner === owner }
        var destination = siblings.count
        for (_, element) in siblings where point.y < element.frame.midY {
            destination = element.offset
            break
        }
        guard destination != from && destination != from + 1 else { runtime.setNeedsDisplay(); return }
        move(IndexSet(integer: from), destination)
        runtime.setNeedsDisplay()
    }

    package func pressEnded(inside: Bool, at point: CGPoint) {
        if reordering { finishReorder(at: point); return }
        if swipe?.dragging == true { pressedRow = nil; finishSwipe(at: point); return }
        pressedRow = nil
        // An open row: a press on its strip presses that button, anywhere else closes it.
        if let state = swipe, state.open {
            let element = elements[state.row]
            let edge: HorizontalEdge = state.offset < 0 ? .trailing : .leading
            if let strip = strips[ObjectIdentifier(element.node)]?[edge], let target = stripNode(strip), target.frame.contains(point),
               let hit = target.hitTest(CGPoint(x: point.x - target.frame.minX, y: point.y - target.frame.minY), where: { $0 is _Interactive }) as? (ViewNode & _Interactive) {
                hit.pressBegan()
                hit.pressEnded(inside: true)
            }
            closeSwipe()
            return
        }
        guard inside, let element = elements.first(where: { $0.kind == .row && $0.frame.contains(point) }) else { return }
        // An outline row's chevron discloses or hides its children: a press within the chevron's
        // slot (its centre ± the slot's half width); the rest of the row selects as any row.
        // On iOS the whole row does (not verified by a press on a device: the chevron has no slot of its own there).
        if let row = outlineRow(element), row.hasChildren,
           PlatformMetrics.disclosureChevronTrailing || abs(point.x - (PlatformMetrics.listOutlineChevronCentre + CGFloat(row.depth) * PlatformMetrics.listOutlineLevelIndent)) <= PlatformMetrics.listOutlineChevronHitRadius {
            row.toggle.run()
            runtime.setNeedsDisplay()
            return
        }
        // iOS edit mode: a press on the delete circle reveals the row's Delete (the circle turns
        // into a bar, the content slides left); the Delete button then deletes, anything else shuts it.
        if isEditing, environment.platformProfile.isIOS, canDelete(element), !selectionCircles,
           point.x < element.frame.minX + profile.margin + environment.platformProfile.metrics.listEditLeadingInset,
           let index = elements.firstIndex(where: { $0.node === element.node }) {
            var state = Swipe(row: index)
            state.revealed = true
            state.open = true
            swipe = state
            runtime.requestFullLayout()
            // The strip exists once laid out: ease to its width on the next pass.
            pendingReveal = index
            return
        }
        // A row that is a `NavigationLink` pushes — or holds one anywhere in its content (the
        // hidden link under a custom row, `ZStack { NavigationLink(value:) { EmptyView() }.opacity(0); row }`,
        // which SwiftUI's list activates from a tap anywhere in the row); a selectable row
        // toggles its selection. On macOS a multiple selection follows the modifier keys: a
        // plain click selects the row alone, ⌘ toggles it, ⇧ extends the range from the anchor row.
        // iOS edit mode with a selection: a press anywhere on the row toggles its selection (its
        // circle); a link in the row does not push.
        if isEditing, environment.platformProfile.isIOS, let selection = view.selection {
            let value = isSelectionDisabled(element) ? nil
                : linkValue(of: element).flatMap { selection.accepts($0) ? $0 : nil } ?? selectionValue(of: element)
            if let value {
                selection.toggle(value)
                runtime.setNeedsDisplay()
            }
            return
        }
        let activation = linkActivation(of: element)
        // In a list with a selection, a value link's value is the row's tag (SwiftUI): the press
        // selects it rather than pushing, and a split view's compact width shows the detail.
        if let value = activation?.linkValue, let selection = view.selection, selection.accepts(value), !isSelectionDisabled(element) {
            selection.select([value])
            environment._navigationContext?.showDetail? { selection.select([]) }
            runtime.setNeedsDisplay()
            return
        }
        activation?.run()
        if let selection = view.selection, let id = selectionValue(of: element) {
            let rows = elements.filter { $0.kind == .row && $0.id != nil && !isSelectionDisabled($0) }
            let index = rows.firstIndex { selectionValue(of: $0) == id }
            let modifiers = runtime.pointerModifiers.shortcutModifiers
            if !selection.isMultiple || environment.platformProfile.isIOS {
                selection.toggle(id)
            } else if modifiers.contains(.command) {
                selection.toggle(id)
                selectionAnchor = index
            } else if modifiers.contains(.shift), let anchor = selectionAnchor, let index {
                selection.select(rows[min(anchor, index)...max(anchor, index)].compactMap { selectionValue(of: $0) })
            } else {
                selection.select([id])
                selectionAnchor = index
            }
            runtime.setNeedsDisplay()
        }
    }

    package var semantics: SemanticsNode {
        var node = SemanticsNode(role: view.selection == nil ? .group : .list, label: "", frame: frameInRoot, identifier: identifier)
        node.isFocusable = view.selection != nil
        return node
    }
    package var exposesChildren: Bool { true }

    // MARK: Keyboard

    /// The row a Shift-extended range starts from (an index into the selectable rows).
    private var selectionAnchor: Int?

    /// A row's text, for type-to-select.
    private func rowText(_ element: Element) -> String {
        element.node.descendants(where: { $0 is TextNode }).compactMap { ($0 as? TextNode)?.view.resolvedString }.joined(separator: " ")
    }

    /// Up/Down move the selection to the previous/next row (from the last selected one; from the
    /// ends when nothing is selected), Home/End to the first/last; Shift extends a range from the
    /// anchor row in a multiple selection.
    /// Type-to-select: the letters typed within a second of each other.
    private var typeAhead = ""
    private var typeAheadTime = 0.0

    package func handleKey(_ press: KeyPress) -> Bool {
        guard let selection = view.selection, press.modifiers.shortcutModifiers.isSubset(of: [.shift]) else { return false }
        // Typing selects the first row whose text starts with the letters typed so far.
        if press.characters.count == 1, let scalar = press.characters.unicodeScalars.first, !scalar.properties.isWhitespace,
           scalar.properties.isAlphabetic || scalar.properties.numericType != nil {
            if runtime.lastKeyTime - typeAheadTime > 1 { typeAhead = "" }
            typeAhead += press.characters.lowercased()
            typeAheadTime = runtime.lastKeyTime
            let rows = elements.filter { $0.kind == .row && $0.id != nil && !isSelectionDisabled($0) }
            guard let index = rows.firstIndex(where: { rowText($0).lowercased().hasPrefix(typeAhead) }) else { return false }
            selectionAnchor = index
            selection.select([selectionValue(of: rows[index])!])
            runtime.setNeedsDisplay()
            return true
        }
        // Delete removes the selected rows through their `ForEach`'s `onDelete`.
        if press.key == .delete || press.key == .deleteForward {
            var deleted = false
            for owner in elements.compactMap(\.owner) where owner._onDelete != nil {
                let offsets = elements.filter { $0.kind == .row && $0.owner === owner && isSelected($0) && canDelete($0) }.map(\.offset)
                if !offsets.isEmpty { owner._onDelete?(IndexSet(offsets)); deleted = true }
            }
            if deleted { runtime.setNeedsDisplay() }
            return deleted
        }
        let rows = elements.filter { $0.kind == .row && $0.id != nil && !isSelectionDisabled($0) }
        guard !rows.isEmpty else { return false }
        let current = rows.lastIndex { selection.isSelected(selectionValue(of: $0)!) }
        let target: Int
        switch press.key {
        case .downArrow: target = current.map { min($0 + 1, rows.count - 1) } ?? 0
        case .upArrow: target = current.map { max($0 - 1, 0) } ?? rows.count - 1
        case .home: target = 0
        case .end: target = rows.count - 1
        default: return false
        }
        if press.modifiers.contains(.shift), let anchor = selectionAnchor ?? current {
            selection.select(rows[min(anchor, target)...max(anchor, target)].compactMap { selectionValue(of: $0) })
        } else {
            selectionAnchor = target
            selection.select([selectionValue(of: rows[target])!])
        }
        runtime.setNeedsDisplay()
        return true
    }
}

/// How a container styles the headers and footers of its sections.
package struct _SectionStyling: Equatable {
    package var font: Font
    package var foreground: Color
    package var footerFont: Font? = nil
    /// The footer's colour when it differs from the header's (a grouped form: secondary).
    package var footerForeground: Color? = nil
}

package struct SectionStylingKey: EnvironmentKey {
    package static let defaultValue: _SectionStyling? = nil
}

extension EnvironmentValues {
    package var _sectionStyling: _SectionStyling? {
        get { self[SectionStylingKey.self] }
        set { self[SectionStylingKey.self] = newValue }
    }
}

/// Type-erased access to a section's three subtrees.
@MainActor
package protocol _SectionNodeProviding: AnyObject {
    var _headerNode: ViewNode { get }
    var _contentNode: ViewNode { get }
    var _footerNode: ViewNode { get }
}

/// Type-erased access to a `ForEach`'s entries.
@MainActor
package protocol _ForEachNodeProviding: AnyObject {
    var _entries: [(AnyHashable, ViewNode)] { get }
    /// The `ForEach`'s edit actions (`onDelete`, `onMove`), by row offset.
    var _onDelete: ((IndexSet) -> Void)? { get }
    var _onMove: ((IndexSet, Int) -> Void)? { get }
    /// The `ForEach`'s drop between its rows (`dropDestination`, `onInsert`).
    var _dropInsert: _ForEachDrop? { get }
    /// The collection its rows reorder in (`reorderable(collectionID:)` in an enabled
    /// `reorderContainer`), nil when it reorders no other way than `onMove`.
    var _reorderCollectionID: AnyHashable? { get }
    /// Moves the row at `from` to before the row at `destination` of `other`'s rows (its end
    /// past them), in `other`'s collection; false when either does not reorder by collection.
    func _reorderAcross(from: Int, to destination: Int, in other: any _ForEachNodeProviding) -> Bool
}

extension _ForEachNodeProviding {
    package var _reorderCollectionID: AnyHashable? { nil }
    package func _reorderAcross(from: Int, to destination: Int, in other: any _ForEachNodeProviding) -> Bool { false }
}

/// `swipeActions`: transparent to layout; adds its set to the ones below it in the chain.
@MainActor
package final class SwipeActionsNode<Content: View>: UnaryLayoutModifierNode<Content, _SwipeActionsModifier> {
    override package func layoutValue<K: LayoutValueKey>(for key: K.Type) -> K.Value {
        if key == SwipeActionsKey.self {
            var set = modifier.set
            set.environment = environment
            if let sets = (super.layoutValue(for: SwipeActionsKey.self) + [set]) as? K.Value { return sets }
        }
        return super.layoutValue(for: key)
    }
}


extension ListContentNode: _ListRowIdentifying {
    package func contextSelection(at point: CGPoint) -> Set<AnyHashable> {
        let selected = Set(elements.compactMap { element -> AnyHashable? in
            guard element.kind == .row, let id = element.id, let selection = view.selection, selection.isSelected(id) else { return nil }
            return id
        })
        guard let hit = elements.first(where: { $0.kind == .row && $0.frame.contains(point) }), let id = hit.id else { return [] }
        return selected.contains(id) ? selected : [id]
    }
}

extension EnvironmentValues {
    /// The colour of a list's separators: the ink at the platform's alpha, or iOS's own in dark.
    package var _listSeparator: RGBA {
        (_isDark ? PlatformMetrics.listSeparatorDark : nil) ?? _ink(PlatformMetrics.listSeparatorAlpha)
    }
}
