// Form runtime: the labelled control row (label + gap + control, or label leading and control
// trailing in a grouped form) and the grouped form's cards (Docs/elements/Form.md).

@MainActor
package final class FormLabeledRowNode: LayoutNode<_FormLabeledRow> {
    package private(set) var label: TypedNode<AnyView>?
    package private(set) var content: TypedNode<AnyView>!

    package init(_ context: _NodeContext<_FormLabeledRow>) {
        super.init(view: context.view, parent: context.parent, runtime: context.runtime, environment: context.environment)
        mount(force: true)
    }

    private func mount(force: Bool) {
        if let labelView = view.label {
            if let label {
                label.update(view: labelView, environment: environment, force: force)
            } else {
                label = AnyView._makeNode(_NodeContext(view: labelView, parent: self, environment: environment))
            }
        } else {
            label?.unmount()
            label = nil
        }
        if let content {
            content.update(view: view.content, environment: environment, force: force)
        } else {
            content = AnyView._makeNode(_NodeContext(view: view.content, parent: self, environment: environment))
        }
    }

    override package func update(view: _FormLabeledRow, environment: EnvironmentValues, force: Bool) {
        self.view = view
        self.environment = environment
        clearNeedsUpdate()
        mount(force: force)
    }

    private var labelTarget: ViewNode? { label?.layoutChildren.first }
    private var contentTarget: ViewNode? { content.layoutChildren.first }

    private struct Plan {
        var labelSize: CGSize
        var contentSize: CGSize
        var contentProposal: ProposedViewSize
        var labelOrigin: CGPoint
        var contentOrigin: CGPoint
        var size: CGSize
    }

    private func plan(_ proposal: ProposedViewSize) -> Plan {
        let gap = PlatformMetrics.controlLabelSpacing
        let labelSize = labelTarget?.sizeThatFits(.unspecified) ?? .zero
        let labelWidth = labelTarget == nil ? 0 : labelSize.width + gap
        let contentProposal = ProposedViewSize(width: proposal.width.map { max(0, $0 - labelWidth) }, height: nil)
        let contentSize = contentTarget?.sizeThatFits(contentProposal) ?? .zero
        switch view.mode {
        case .centered, .centeredFractional:
            let height = max(labelSize.height, contentSize.height)
            return Plan(labelSize: labelSize, contentSize: contentSize, contentProposal: contentProposal,
                        labelOrigin: CGPoint(x: 0, y: (height - labelSize.height) / 2),
                        contentOrigin: CGPoint(x: labelWidth, y: (height - contentSize.height) / 2),
                        size: CGSize(width: labelWidth + contentSize.width, height: height))
        case .firstTextBaseline:
            let labelBaseline = labelTarget?.dimensions(in: .unspecified)[VerticalAlignment.firstTextBaseline] ?? labelSize.height
            let contentBaseline = contentTarget?.dimensions(in: contentProposal)[VerticalAlignment.firstTextBaseline] ?? contentSize.height
            let labelY = max(0, contentBaseline - labelBaseline)
            let contentY = max(0, labelBaseline - contentBaseline)
            let height = max(labelY + labelSize.height, contentY + contentSize.height)
            return Plan(labelSize: labelSize, contentSize: contentSize, contentProposal: contentProposal,
                        labelOrigin: CGPoint(x: 0, y: labelY), contentOrigin: CGPoint(x: labelWidth, y: contentY),
                        size: CGSize(width: labelWidth + contentSize.width, height: height))
        case .sliderColumns:
            return Plan(labelSize: labelSize, contentSize: contentSize, contentProposal: contentProposal,
                        labelOrigin: CGPoint(x: 0, y: PlatformMetrics.formSliderLabelTop),
                        contentOrigin: CGPoint(x: labelWidth, y: PlatformMetrics.formSliderTrackTop),
                        size: CGSize(width: labelWidth + contentSize.width, height: PlatformMetrics.formSliderRowHeight))
        case .groupedBaseline:
            // The content's first text baseline on the label's; content taller above the baseline
            // rises above the row, which stays as tall as the lower of the two bottoms needs.
            let width = proposal.width ?? labelWidth + contentSize.width
            let labelBaseline = labelTarget?.dimensions(in: .unspecified)[VerticalAlignment.firstTextBaseline] ?? labelSize.height
            let contentBaseline = contentTarget?.dimensions(in: contentProposal)[VerticalAlignment.firstTextBaseline] ?? contentSize.height
            let contentY = labelTarget == nil ? 0 : labelBaseline - contentBaseline
            let height = max(labelSize.height, contentY + contentSize.height)
            return Plan(labelSize: labelSize, contentSize: contentSize, contentProposal: contentProposal,
                        labelOrigin: .zero, contentOrigin: CGPoint(x: width - contentSize.width, y: contentY),
                        size: CGSize(width: width, height: height))
        case .groupedValue:
            // Read from 38 rows in forms 300 and 440 pt wide inside (Docs/elements/Form.md). A value
            // that wants more than 55 % of the row gets all the label leaves; a flexible one
            // 55 %, up to a gap less beside a wide label.
            let gap = PlatformMetrics.formGroupedValueGap, share = PlatformMetrics.formGroupedSliderFraction
            let ideal = contentTarget?.sizeThatFits(.unspecified) ?? .zero
            let natural = labelTarget == nil ? ideal.width : labelSize.width + 2 * gap + ideal.width
            let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? natural
            guard natural <= width else {
                let whole = ProposedViewSize(width: width, height: nil)
                let label = labelTarget?.sizeThatFits(whole) ?? .zero, value = contentTarget?.sizeThatFits(whole) ?? .zero
                let top = labelTarget == nil ? 0 : label.height + PlatformMetrics.formGroupedValueSpacing
                return Plan(labelSize: label, contentSize: value, contentProposal: whole, labelOrigin: .zero,
                            contentOrigin: CGPoint(x: width - value.width, y: top), size: CGSize(width: width, height: top + value.height))
            }
            let room = labelTarget == nil ? width : width - labelSize.width - 2 * gap
            let valueProposal = ProposedViewSize(width: labelTarget == nil || ideal.width > width * share ? room : max(width * share - gap, min(width * share, room)), height: nil)
            let value = contentTarget?.sizeThatFits(valueProposal) ?? .zero
            let labelProposal = ProposedViewSize(width: max(width - value.width - 2 * gap, width * (1 - share)), height: nil)
            let label = labelTarget?.sizeThatFits(labelProposal) ?? .zero
            let labelBaseline = labelTarget?.dimensions(in: labelProposal)[VerticalAlignment.firstTextBaseline] ?? label.height
            let valueBaseline = contentTarget?.dimensions(in: valueProposal)[VerticalAlignment.firstTextBaseline] ?? value.height
            let y = labelTarget == nil ? 0 : labelBaseline - valueBaseline
            return Plan(labelSize: label, contentSize: value, contentProposal: valueProposal, labelOrigin: .zero,
                        contentOrigin: CGPoint(x: width - value.width, y: y), size: CGSize(width: width, height: max(label.height, y + value.height)))
        case .groupedSlider:
            let width = proposal.width ?? labelWidth + contentSize.width
            guard labelTarget != nil else {
                return Plan(labelSize: .zero, contentSize: contentSize, contentProposal: contentProposal, labelOrigin: .zero, contentOrigin: .zero,
                            size: CGSize(width: width, height: contentSize.height))
            }
            // 55 % of the row, but never under the label: a wide label leaves the track the room
            // after it and the gap (#1260).
            let trackProposal = ProposedViewSize(width: min(width * PlatformMetrics.formGroupedSliderFraction, max(0, width - labelWidth)), height: nil)
            let trackSize = contentTarget?.sizeThatFits(trackProposal) ?? .zero
            return Plan(labelSize: labelSize, contentSize: trackSize, contentProposal: trackProposal,
                        labelOrigin: .zero, contentOrigin: CGPoint(x: width - trackSize.width, y: 0),
                        size: CGSize(width: width, height: max(labelSize.height, trackSize.height)))
        case .grouped, .groupedFull:
            // The row is as tall as its label; the control is centred on it (a switch overflows).
            // `groupedFull`: as tall as the taller of the two (the date pills).
            let width = proposal.width ?? labelWidth + contentSize.width
            let height = labelTarget == nil || view.mode == .groupedFull ? max(contentSize.height, labelSize.height) : labelSize.height
            return Plan(labelSize: labelSize, contentSize: contentSize, contentProposal: contentProposal,
                        labelOrigin: CGPoint(x: 0, y: (height - labelSize.height) / 2),
                        contentOrigin: CGPoint(x: width - contentSize.width, y: (height - contentSize.height) / 2),
                        size: CGSize(width: width, height: height))
        }
    }

    override package func computeSizeThatFits(_ proposal: ProposedViewSize) -> CGSize { plan(proposal).size }

    override package func dimensions(in proposal: ProposedViewSize) -> ViewDimensions {
        let plan = plan(proposal)
        var dims = ViewDimensions(size: plan.size)
        dims.explicit[HorizontalAlignment._formControlColumn.key] = view.mode == .grouped || view.mode == .groupedFull || view.mode == .groupedBaseline || view.mode == .groupedValue || view.mode == .groupedSlider ? 0 : plan.contentOrigin.x
        if let baseline = labelTarget?.dimensions(in: .unspecified)[explicit: VerticalAlignment.firstTextBaseline] ?? labelTarget.map({ _ in plan.labelSize.height }) {
            dims.explicit[VerticalAlignment.firstTextBaseline.key] = plan.labelOrigin.y + baseline
        }
        return dims
    }

    private func snap(_ value: CGFloat) -> CGFloat { (value * 2).rounded(.toNearestOrAwayFromZero) / 2 }

    override package func layoutContents(proposal: ProposedViewSize) {
        let plan = plan(proposal)
        let root = frameInRoot.origin
        func aligned(_ origin: CGPoint) -> CGPoint {
            guard view.mode == .centered else { return origin }
            return CGPoint(x: snap(root.x + origin.x) - root.x, y: snap(root.y + origin.y) - root.y)
        }
        labelTarget?.place(at: aligned(plan.labelOrigin), anchor: .topLeading, proposal: ProposedViewSize(plan.labelSize), by: self)
        contentTarget?.place(at: aligned(plan.contentOrigin), anchor: .topLeading, proposal: plan.contentProposal, by: self)
    }

    override package var paintedChildren: [ViewNode] { [labelTarget, contentTarget].compactMap { $0 } }
    override package var structuralChildren: [ViewNode] { [label as ViewNode?, content].compactMap { $0 } }
    /// The control decides the row's spacing to its neighbours.
    override package var layoutSpacing: ViewSpacing {
        guard var spacing = contentTarget?.layoutSpacing else { return ViewSpacing.plain }
        // macOS 27 (form/toggle-rows): a labelled pop-up or stepper row keeps a text's distances
        // from a checkbox (4.74 under it, 8.15 above it) where the bare control would get the
        // checkbox's 6; a labelled field or slider row gets the 6.
        if labelTarget != nil, view.mode == .centered, spacing == .textLikeControl {
            spacing[.keepsOwn, .top] = PlatformMetrics.controlSpacingAbove
            spacing[.keepsOwn, .bottom] = PlatformMetrics.controlSpacingBelow
        }
        return spacing
    }
    override package var nodeDescription: String { "FormRow" }

    override package func unmount() {
        label?.unmount()
        content.unmount()
        super.unmount()
    }
}

// MARK: - Grouped cards

@MainActor
package final class FormGroupedNode: LayoutNode<_FormGroupedContent> {
    package private(set) var content: TypedNode<AnyView>!

    package struct Card {
        package var header: ViewNode?
        package var rows: [ViewNode]
        package var footer: ViewNode?
        package var frame: CGRect = .zero
        package var rowFrames: [CGRect] = []
    }

    package private(set) var cards: [Card] = []

    package init(_ context: _NodeContext<_FormGroupedContent>) {
        super.init(view: context.view, parent: context.parent, runtime: context.runtime, environment: context.environment)
        content = AnyView._makeNode(_NodeContext(view: context.view.content, parent: self, environment: Self.contentEnvironment(environment)))
    }

    override package func update(view: _FormGroupedContent, environment: EnvironmentValues, force: Bool) {
        self.view = view
        self.environment = environment
        clearNeedsUpdate()
        content.update(view: view.content, environment: Self.contentEnvironment(environment), force: force)
    }

    /// Section headers in the semibold body font ("Account" 52.5 wide), footers in the
    /// subheadline font (11 pt, a 16 pt line) in the secondary colour at the leading edge
    /// (form/grouped, macOS 27; 26.2 set them in the 13 pt font at the trailing edge).
    package static func contentEnvironment(_ environment: EnvironmentValues) -> EnvironmentValues {
        var inner = environment
        inner._sectionStyling = _SectionStyling(font: .body.weight(.semibold), foreground: .primary, footerFont: .subheadline, footerForeground: .secondary)
        return inner
    }

    /// Sections become cards; loose rows share one card.
    private func collect() -> [Card] {
        var cards: [Card] = []
        var loose: [ViewNode] = []
        func flushLoose() {
            if !loose.isEmpty { cards.append(Card(header: nil, rows: loose, footer: nil)); loose = [] }
        }
        func walk(_ node: ViewNode) {
            if let section = node as? any _SectionNodeProviding {
                flushLoose()
                cards.append(Card(header: section._headerNode.layoutChildren.first, rows: section._contentNode.layoutChildren,
                                  footer: section._footerNode.layoutChildren.first))
                return
            }
            if node.isLayoutNode { loose.append(node); return }
            for structural in node.structuralChildren { walk(structural) }
        }
        walk(content)
        flushLoose()
        return cards
    }

    private struct Plan {
        var cards: [Card]
        var size: CGSize
    }

    private func plan(width: CGFloat) -> Plan {
        var cards = collect()
        var y: CGFloat = 0
        let pad = PlatformMetrics.formGroupedRowPadding
        for index in cards.indices {
            if index > 0 {
                y += PlatformMetrics.formGroupedSectionSpacing
                // A header after another section keeps 30 from it (form/grouped `Levels`).
                if cards[index].header != nil { y += PlatformMetrics.formGroupedHeaderTop }
            }
            if let header = cards[index].header {
                let size = header.sizeThatFits(ProposedViewSize(width: width - 2 * pad, height: nil))
                y += size.height + PlatformMetrics.formGroupedHeaderSpacing
            }
            let top = y
            var rowFrames: [CGRect] = []
            for (rowIndex, row) in cards[index].rows.enumerated() {
                if rowIndex > 0 { y += PlatformMetrics.formGroupedSeparatorHeight }
                let size = row.sizeThatFits(ProposedViewSize(width: width - 2 * pad, height: nil))
                let height = max(PlatformMetrics.formGroupedRowMinimumHeight, size.height + 2 * pad)
                rowFrames.append(CGRect(x: 0, y: y, width: width, height: height))
                y += height
            }
            cards[index].rowFrames = rowFrames
            cards[index].frame = CGRect(x: 0, y: top, width: width, height: y - top)
            if let footer = cards[index].footer {
                let size = footer.sizeThatFits(ProposedViewSize(width: width - 2 * pad, height: nil))
                y += PlatformMetrics.formGroupedHeaderSpacing + size.height
            }
        }
        // The content is as tall as its rows rounded to the nearest half point and sits centred
        // in that: a form whose rows add up to a quarter point (one 21.25 pop-up row) has every
        // card and row 0.125 lower (label/corners: 136.125; with two such rows, or none, there is
        // no shift, form/grouped-controls), and one that adds up to 205.65 has them 0.075 higher
        // (form/grouped-disclosure: 29.925).
        let height = (y * 2).rounded() / 2
        let shift = (height - y) / 2
        if shift != 0 {
            for index in cards.indices {
                cards[index].frame.origin.y += shift
                cards[index].rowFrames = cards[index].rowFrames.map { $0.offsetBy(dx: 0, dy: shift) }
            }
        }
        return Plan(cards: cards, size: CGSize(width: width, height: height))
    }

    override package func computeSizeThatFits(_ proposal: ProposedViewSize) -> CGSize {
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? PlatformMetrics.listIdealWidth
        return plan(width: width).size
    }

    override package func layoutContents(proposal: ProposedViewSize) {
        let plan = plan(width: frame.width)
        cards = plan.cards
        let pad = PlatformMetrics.formGroupedRowPadding
        for card in cards {
            if let header = card.header {
                let size = header.sizeThatFits(ProposedViewSize(width: frame.width - 2 * pad, height: nil))
                header.place(at: CGPoint(x: pad, y: card.frame.minY - PlatformMetrics.formGroupedHeaderSpacing - size.height),
                             anchor: .topLeading, proposal: ProposedViewSize(size), by: self)
            }
            for (row, cell) in zip(card.rows, card.rowFrames) {
                let proposal = ProposedViewSize(width: cell.width - 2 * pad, height: nil)
                // Content sits the padding below the row's top (form/grouped `text`: 10 down).
                row.place(at: CGPoint(x: pad, y: cell.minY + pad), anchor: .topLeading, proposal: proposal, by: self)
            }
            if let footer = card.footer {
                let size = footer.sizeThatFits(ProposedViewSize(width: frame.width - 2 * pad, height: nil))
                let x = PlatformMetrics.formGroupedFooterTrailing ? frame.width - pad - size.width : pad
                footer.place(at: CGPoint(x: x, y: card.frame.maxY + PlatformMetrics.formGroupedHeaderSpacing),
                             anchor: .topLeading, proposal: ProposedViewSize(size), by: self)
            }
        }
    }

    override package var paintedChildren: [ViewNode] {
        cards.flatMap { [$0.header].compactMap { $0 } + $0.rows + [$0.footer].compactMap { $0 } }
    }
    override package var structuralChildren: [ViewNode] { [content] }
    override package var nodeDescription: String { "GroupedForm" }

    override package func paint(into list: inout DisplayList, context: PaintContext) {
        let pad = PlatformMetrics.formGroupedRowPadding
        // The form's ground is the window colour, painted by the form's scroll view (API/Form);
        // the cards are the ink at 8/255 over it (247 light, 37 dark), the separators the ink at
        // 20/255 (10/255 dark: dark/chrome).
        let separatorAlpha = environment.colorScheme == .dark ? PlatformMetrics.formGroupedSeparatorAlphaDark : PlatformMetrics.formGroupedSeparatorAlpha
        for card in cards {
            list.append(.fillRRect(context.absoluteRect(card.frame), cornerRadius: PlatformMetrics.formGroupedCardCornerRadius,
                                   environment._ink(PlatformMetrics.formGroupedCardFill)))
            for cell in card.rowFrames.dropLast() {
                let line = CGRect(x: cell.minX + pad, y: cell.maxY, width: cell.width - 2 * pad, height: PlatformMetrics.formGroupedSeparatorHeight)
                list.append(.fillRect(context.absoluteRect(line), environment._ink(separatorAlpha)))
            }
        }
        for child in paintedChildren { child.paint(into: &list, context: context.child(at: child.presentedFrame)) }
        paintExiting(into: &list, context: context)
    }
}
