// Picker, Slider and Stepper runtime nodes: the picker lays its label and options out per style
// and paints the pop-up button, segmented control or radio group; the slider track and the
// stepper buttons are painted leaves that change their bindings on presses and drags
// (Docs/elements/{Picker,Slider,Stepper}.md).

@MainActor
private var nextControlIdentifier = 5_000_000


extension EnvironmentValues {
    /// The line height of the environment's font (the body line, 24.5, on iOS): the height a
    /// control takes in an iOS list row, where the cell draws the control beside the label.
    package var _lineHeight: CGFloat {
        platformProfile.systemFontMetrics(for: (font ?? platformProfile.defaultFont).resolve(in: self)).lineHeight
    }
}

extension ViewSpacing {
    /// The default-stack spacing a macOS control declares: `top`/`bottom` towards plain
    /// neighbours, `belowText` under a text, `aboveText` over one (form/basic row gaps).
    package static func control(top: CGFloat, bottom: CGFloat, belowText: CGFloat = 0, aboveText: CGFloat = 0) -> ViewSpacing {
        var spacing = ViewSpacing.plain
        spacing[nil, .top] = top
        spacing[nil, .bottom] = bottom
        spacing[.edgeBelowText, .top] = belowText
        spacing[.edgeAboveText, .bottom] = aboveText
        return spacing
    }

    /// A pop-up button or stepper: text-like (4.74 above, 8.15 below).
    package static let textLikeControl = ViewSpacing.control(top: PlatformMetrics.controlSpacingAbove, bottom: PlatformMetrics.controlSpacingBelow,
                                                             aboveText: PlatformMetrics.controlSpacingBelow)
    /// A segmented control or slider: 4.74 on both sides, nothing extra next to text.
    package static let plainControl = ViewSpacing.control(top: PlatformMetrics.controlSpacingAbove, bottom: PlatformMetrics.controlSpacingAbove)
}

/// The layout leaves of a picker's content with their tags (`ForEach` ids stand in for missing
/// tags); a unary modifier on a `ForEach` applies to each option through its proxies.
@MainActor
package func _collectOptions(_ node: ViewNode, wrap: @MainActor (ViewNode) -> ViewNode = { $0 }) -> [(node: ViewNode, id: AnyHashable?)] {
    var result: [(node: ViewNode, id: AnyHashable?)] = []
    func walk(_ node: ViewNode, id: AnyHashable?, wrap: @MainActor (ViewNode) -> ViewNode) {
        if let forEach = node as? any _ForEachNodeProviding {
            for (entryID, entryNode) in forEach._entries { walk(entryNode, id: entryID, wrap: wrap) }
            return
        }
        if let section = node as? any _SectionNodeProviding {
            // A section's header and footer are not options (the pop-up's menu shows the header
            // as a row title; `PickerNode.collectEntries`).
            walk(section._contentNode, id: id, wrap: wrap)
            return
        }
        if let modifier = node as? any _UnaryLayoutModifier {
            var proxies: [ObjectIdentifier: ViewNode] = [:]
            for (target, proxy) in zip(modifier.targets, node.layoutChildren) { proxies[ObjectIdentifier(target)] = proxy }
            walk(modifier.modifiedContent, id: id) { wrap(proxies[ObjectIdentifier($0)] ?? $0) }
            return
        }
        if node is DividerNode { return }     // a separator in the pop-up's menu, not an option
        if node.isLayoutNode {
            result.append((wrap(node), id))
            return
        }
        for structural in node.structuralChildren { walk(structural, id: id, wrap: wrap) }
    }
    walk(node, id: nil, wrap: wrap)
    return result
}

// MARK: - Picker

@MainActor
package final class PickerNode: LayoutNode<_PickerHost>, _Interactive, _KeyHandling {
    private let identifier: Int
    package private(set) var label: TypedNode<AnyView>?
    /// The label's text for assistive technology when the label isn't shown (`labelsHidden`,
    /// an iOS segmented picker outside a row, a grouped form's row label): mounted, never
    /// placed or painted.
    private var spokenLabel: TypedNode<AnyView>?
    package private(set) var content: TypedNode<AnyView>!
    /// The pop-up and segmented styles show each option's title in their own text (as
    /// `NSPopUpButton`/`NSSegmentedControl` do); the option views are only walked for tags and
    /// titles. The radio group lays the option views out themselves.
    private var titles: [TypedNode<AnyView>] = []

    package struct Option {
        package let node: ViewNode
        package let tag: AnyHashable?
        package let title: String
        /// The node placed and painted for this option: the title text, or the option itself.
        package var shown: ViewNode?
        package var frame: CGRect = .zero        // the option's cell (segment or radio row)
    }

    package private(set) var options: [Option] = []
    private var labelFrame: CGRect = .zero
    private var controlFrame: CGRect = .zero

    package init(_ context: _NodeContext<_PickerHost>) {
        nextControlIdentifier += 1
        identifier = nextControlIdentifier
        super.init(view: context.view, parent: context.parent, runtime: context.runtime, environment: context.environment)
        mountChildren(force: true)
    }

    private var style: _PickerStyleKind { view.style }
    private var enabled: Bool { environment.isEnabled }

    private func labelEnvironment() -> EnvironmentValues {
        var environment = environment
        environment.font = .body
        // macOS keeps a disabled picker's label as it is (button/disabled-inputs `labelledPicker`).
        if !enabled, isIOS { environment.foregroundColor = PlatformMetrics.current.disabledLabelInk }
        return environment
    }

    private var isIOS: Bool { environment.platformProfile.isIOS }
    /// iOS menu pickers show their label only in a list or form row, where the value sits at
    /// the trailing edge in the secondary colour (ios/form/basic).
    private var iOSRow: Bool { isIOS && style == .menu && environment._inListRow }

    /// The pop-up's geometry: the control size's on macOS (picker/sizes), else the profile's
    /// regular metrics.
    private var popUp: PopUpGeometry {
        if !isIOS, let sized = environment.platformProfile.metrics.popUpGeometries[environment.controlSize] { return sized }
        return PopUpGeometry(height: PlatformMetrics.popUpHeight, fontSize: PlatformMetrics.buttonLabelSize, textInset: PlatformMetrics.popUpTextInset,
                             chevronGap: PlatformMetrics.popUpChevronGap, chevronWidth: PlatformMetrics.popUpChevronWidth,
                             chevronTrailing: PlatformMetrics.popUpChevronTrailing, chevronRise: PlatformMetrics.popUpChevronHalfHeight,
                             upFeet: PlatformMetrics.popUpChevronOffset - 1.5, downFeet: PlatformMetrics.popUpChevronOffset - 1.5,
                             stroke: PlatformMetrics.popUpChevronStroke, cornerRadius: PlatformMetrics.popUpCornerRadius,
                             baseline: PlatformMetrics.popUpBaseline)
    }

    /// A grouped form's pop-up: the bare title and a round button around the chevrons.
    private var isRound: Bool { style == .menu && !isIOS && environment._roundPopUps }

    /// Segments and radio buttons at the picker's control size (macOS; iOS has one size).
    private var choice: ChoiceGeometry {
        if !isIOS, let sized = environment.platformProfile.metrics.choiceGeometries[environment.controlSize] { return sized }
        return ChoiceGeometry(segmentHeight: PlatformMetrics.segmentedHeight, segmentCornerRadius: PlatformMetrics.segmentedCornerRadius,
                              segmentBaseline: PlatformMetrics.segmentedBaseline, radioSize: PlatformMetrics.radioSize,
                              radioDotSize: PlatformMetrics.radioDotSize, radioLabelSpacing: PlatformMetrics.radioLabelSpacing)
    }

    private func optionEnvironment() -> EnvironmentValues {
        var environment = environment
        environment.font = style == .radioGroup ? choice.fontSize.map { .system(size: $0) } ?? .body : .system(size: PlatformMetrics.buttonLabelSize)
        if !enabled { environment.foregroundColor = PlatformMetrics.current.disabledLabelInk }
        return environment
    }

    /// The text a pop-up or segment shows for an option, in the style's font and colour.
    private var inScopeBar: Bool { environment._inSearchScopeBar }

    private func titleView(_ title: String, selected: Bool) -> AnyView {
        let color: Color
        var font = Font.system(size: PlatformMetrics.buttonLabelSize)
        switch style {
        case .segmented:
            let alpha = selected ? PlatformMetrics.segmentedSelectedTextAlpha : PlatformMetrics.segmentedTextAlpha
            // iOS draws the titles in the label colour (white on the dark appearance, ios/dark/controls).
            // macOS: the ink at the segment alpha, white in dark (dark/form-grouped: 228 over the 80 pill).
            // Disabled on macOS (button/disabled-more): both titles at 66/255.
            let disabledAlpha = isIOS ? alpha / 2 : PlatformMetrics.segmentedDisabledTextAlpha
            color = inScopeBar ? .primary : (isIOS ? Color.primary : (environment._isDark ? Color.white : Color.black)).opacity(enabled ? alpha : disabledAlpha)
            if inScopeBar {
                // A search's scope bar (ios/search/active): 15 pt regular in the label colour.
                font = .system(size: PlatformMetrics.searchScopeFontSize)
            } else if isIOS {
                // iOS: 13 pt regular, the selected segment medium: the faces of UISegmentedControl's
                // own labels (iOS 27.2, 2026-12-30).
                font = .system(size: PlatformMetrics.segmentedFontSize,
                               weight: Font.Weight(selected ? PlatformMetrics.segmentedSelectedFontWeight : PlatformMetrics.segmentedFontWeight))
            } else if let size = choice.fontSize {
                font = .system(size: size)
            }
        case .menu, .radioGroup:
            if isIOS && style == .menu {
                // iOS: the value in the accent colour (secondary inside a row), body font.
                color = !enabled ? PlatformMetrics.current.disabledLabelInk : iOSRow ? Color.secondary : environment._tintOrAccent
                font = .body
            } else {
                // macOS under a tint (paint/tint): a pop-up's value in the tint.
                // In a grouped form a tint only makes it quieter.
                let tint = style == .menu ? environment._tint : nil
                color = enabled ? (isRound && tint != nil ? environment._quietPopUpInk : tint) ?? Color.primary : Color.black.opacity(PlatformMetrics.popUpDisabledTextAlpha)
                if style == .menu { font = .system(size: popUp.fontSize) }
            }
        }
        // Redacted (redacted/controls, ios/redacted/controls): a segment's bar is its title's
        // ink undimmed, and so is an iOS menu picker's value; a macOS pop-up's is the plain ink.
        let ownInk: Color? = style == .segmented || (isIOS && style == .menu) ? color : nil
        return AnyView(Text(title).font(font).foregroundColor(color).environment(\._placeholderInk, ownInk))
    }

    private func mountChildren(force: Bool) {
        // iOS shows a menu or segmented picker's label only inside a form or list row.
        if let labelView = view.label, !(isIOS && style != .radioGroup && !iOSRow) {
            if let label {
                label.update(view: labelView, environment: labelEnvironment(), force: force)
            } else {
                label = AnyView._makeNode(_NodeContext(view: labelView, parent: self, environment: labelEnvironment()))
            }
        } else {
            label?.unmount()
            label = nil
        }
        if label == nil, style != .menu, let spoken = view.label ?? view.spokenLabel {
            if let spokenLabel {
                spokenLabel.update(view: spoken, environment: labelEnvironment(), force: force)
            } else {
                spokenLabel = AnyView._makeNode(_NodeContext(view: spoken, parent: self, environment: labelEnvironment()))
            }
        } else {
            spokenLabel?.unmount()
            spokenLabel = nil
        }
        if let content {
            content.update(view: view.content, environment: optionEnvironment(), force: force)
        } else {
            content = AnyView._makeNode(_NodeContext(view: view.content, parent: self, environment: optionEnvironment()))
        }
    }

    override package func update(view: _PickerHost, environment: EnvironmentValues, force: Bool) {
        self.view = view
        self.environment = environment
        clearNeedsUpdate()
        mountChildren(force: force)
    }

    /// The pop-up's menu rows in content order: options, dividers and section headers.
    package private(set) var menuEntries: [_MenuList.Entry] = []

    /// Walks the content for options (layout leaves with their tags), `Divider`s and the
    /// headers of `Section`s, in order.
    private func collectEntries() -> [(node: ViewNode, id: AnyHashable?, kind: _MenuList.Entry?)] {
        var result: [(node: ViewNode, id: AnyHashable?, kind: _MenuList.Entry?)] = []
        func walk(_ node: ViewNode, id: AnyHashable?) {
            if let forEach = node as? any _ForEachNodeProviding {
                for (entryID, entryNode) in forEach._entries { walk(entryNode, id: entryID) }
                return
            }
            if let section = node as? any _SectionNodeProviding {
                let title = section._headerNode.descendants(where: { $0 is TextNode }).compactMap { ($0 as? TextNode)?.view.resolvedString }.joined(separator: " ")
                if !title.isEmpty { result.append((section._headerNode, nil, .header(title))) }
                walk(section._contentNode, id: id)
                return
            }
            if let modifier = node as? any _UnaryLayoutModifier {
                walk(modifier.modifiedContent, id: id)
                return
            }
            if node is DividerNode {
                result.append((node, nil, .divider))
                return
            }
            if node.isLayoutNode {
                result.append((node, id, nil))
                return
            }
            for structural in node.structuralChildren { walk(structural, id: id) }
        }
        walk(content, id: nil)
        return result
    }

    private func collectOptions() -> [Option] {
        // Options come from `_collectOptions` (proxies for modified leaves); the walk above adds
        // the dividers and headers around them for the pop-up's menu.
        let proxied = _collectOptions(content)
        var result = proxied.map { entry in
            Option(node: entry.node, tag: entry.node.layoutValue(for: TagKey.self) ?? entry.id,
                   title: entry.node.descendants(where: { $0 is TextNode }).compactMap { ($0 as? TextNode)?.view.resolvedString }.joined(separator: " "))
        }
        var entries: [_MenuList.Entry] = []
        var optionIndex = 0
        for entry in collectEntries() {
            if let kind = entry.kind { entries.append(kind); continue }
            guard optionIndex < result.count else { continue }
            entries.append(.option(title: result[optionIndex].title, index: optionIndex))
            optionIndex += 1
        }
        menuEntries = entries
        if style == .radioGroup {
            for node in titles { node.unmount() }
            titles.removeAll()
            for index in result.indices { result[index].shown = result[index].node }
        } else {
            while titles.count > result.count { titles.removeLast().unmount() }
            for index in result.indices {
                let selected = result[index].tag == self.view.selected
                // An option with an image (an `Image` or a `Label`) shows itself; a text its title
                // in the style's font (picker/options).
                let hasImage = !result[index].node.descendants(where: { $0 is any _ImageNodeMarker }).isEmpty
                // A menu picker's `currentValueLabel` stands in for the selected option on its button.
                let custom = selected && style == .menu ? self.view.currentValue : nil
                let showsItself = hasImage && custom == nil
                let view = custom ?? (hasImage ? AnyView(EmptyView()) : titleView(result[index].title, selected: selected))
                if index < titles.count {
                    titles[index].update(view: view, environment: environment, force: false)
                } else {
                    titles.append(AnyView._makeNode(_NodeContext(view: view, parent: self, environment: environment)))
                }
                result[index].shown = showsItself ? result[index].node : titles[index].layoutChildren.first
            }
        }
        return result
    }

    private func isSelected(_ option: Option) -> Bool { option.tag == view.selected }

    // MARK: Layout

    private struct Plan {
        var options: [Option]
        var label: CGRect
        var control: CGRect
        var size: CGSize
    }

    private func plan(proposal: ProposedViewSize) -> Plan {
        var options = collectOptions()
        let unspecified = ProposedViewSize(width: nil, height: nil)
        let labelSize = label?.layoutChildren.first?.sizeThatFits(unspecified) ?? .zero
        let hasLabel = label?.layoutChildren.isEmpty == false
        let labelWidth = hasLabel ? labelSize.width + PlatformMetrics.controlLabelSpacing : 0
        let sizes = options.map { $0.shown?.sizeThatFits(unspecified) ?? .zero }
        let widest = sizes.map(\.width).max() ?? 0
        switch style {
        case .segmented where isIOS:
            // iOS: the control fills the proposed width with equal segments (ios/picker/basic);
            // a search's scope bar is 32 tall (ios/search/active).
            let ideal = (widest + PlatformMetrics.segmentPadding) * CGFloat(options.count)
            let width = proposal.width.flatMap { $0.isFinite ? $0 : nil }.map { max(0, $0 - labelWidth) } ?? ideal
            let segment = options.isEmpty ? width : width / CGFloat(options.count)
            let controlHeight = inScopeBar ? PlatformMetrics.searchScopeBarHeight : PlatformMetrics.segmentedHeight
            let height = max(controlHeight, labelSize.height)
            let control = CGRect(x: labelWidth, y: (height - controlHeight) / 2, width: width, height: controlHeight)
            for index in options.indices {
                options[index].frame = CGRect(x: control.minX + segment * CGFloat(index), y: control.minY, width: segment, height: control.height)
            }
            return Plan(options: options, label: CGRect(x: 0, y: (height - labelSize.height) / 2, width: labelSize.width, height: labelSize.height),
                        control: control, size: CGSize(width: labelWidth + width, height: height))
        case .menu where iOSRow:
            // The row fills the proposal: label leading, value and chevron ending at the trailing edge.
            let selectedWidth = zip(options, sizes).first(where: { isSelected($0.0) })?.1.width ?? widest
            let valueWidth = selectedWidth + PlatformMetrics.popUpRowChevronRoom
            let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? (labelWidth + valueWidth)
            // The row is its label's line (24.5 in ios/form/basic); the 40.5 pt control overflows it, centred.
            let height = labelSize.height
            let control = CGRect(x: width - valueWidth, y: (height - PlatformMetrics.popUpHeight) / 2, width: valueWidth, height: PlatformMetrics.popUpHeight)
            for index in options.indices {
                options[index].frame = CGRect(x: control.minX, y: control.minY + (control.height - sizes[index].height) / 2,
                                              width: sizes[index].width, height: sizes[index].height)
            }
            return Plan(options: options, label: CGRect(x: 0, y: (height - labelSize.height) / 2, width: labelSize.width, height: labelSize.height),
                        control: control, size: CGSize(width: width, height: height))
        case .menu:
            // macOS sizes the pop-up to its widest option; iOS's menu button fits the selected value.
            let selectedWidth = zip(options, sizes).first(where: { isSelected($0.0) })?.1.width ?? widest
            let popUp = popUp
            // In a grouped form it fits the selected option too (none selected: the button alone).
            let shownWidth = isRound ? (options.contains(where: isSelected) ? selectedWidth : 0) : isIOS ? selectedWidth : widest
            let width = shownWidth + popUp.chrome
            let height = max(popUp.height, labelSize.height)
            let control = CGRect(x: labelWidth, y: (height - popUp.height) / 2, width: width, height: popUp.height)
            for index in options.indices {
                options[index].frame = CGRect(x: control.minX + popUp.textInset,
                                              y: control.minY + (control.height - sizes[index].height) / 2 + PlatformMetrics.popUpTextDrop,
                                              width: sizes[index].width, height: sizes[index].height)
            }
            return Plan(options: options, label: CGRect(x: 0, y: (height - labelSize.height) / 2, width: labelSize.width, height: labelSize.height),
                        control: control, size: CGSize(width: labelWidth + width, height: height))
        case .segmented:
            // Options that are symbols alone sit in narrower segments (picker/palette).
            let imagesOnly = !options.isEmpty && options.allSatisfy { $0.title.isEmpty && $0.shown === $0.node }
            let segment = widest + (imagesOnly ? PlatformMetrics.segmentImagePadding : PlatformMetrics.segmentPadding + choice.segmentHeight - PlatformMetrics.segmentedHeight)
            let width = segment * CGFloat(options.count)
            let height = max(choice.segmentHeight, labelSize.height)
            let control = CGRect(x: labelWidth, y: (height - choice.segmentHeight) / 2, width: width, height: choice.segmentHeight)
            for index in options.indices {
                options[index].frame = CGRect(x: control.minX + segment * CGFloat(index), y: control.minY, width: segment, height: control.height)
            }
            return Plan(options: options, label: CGRect(x: 0, y: (height - labelSize.height) / 2, width: labelSize.width, height: labelSize.height),
                        control: control, size: CGSize(width: labelWidth + width, height: height))
        case .radioGroup:
            var y: CGFloat = 0
            var width: CGFloat = 0
            for index in options.indices {
                if index > 0 { y += PlatformMetrics.radioRowSpacing }
                let rowHeight = choice.radioRowHeight.map { max($0, choice.fontSize == nil ? sizes[index].height : 0) } ?? max(choice.radioSize, sizes[index].height)
                let rowWidth = choice.radioSize + choice.radioLabelSpacing + sizes[index].width
                options[index].frame = CGRect(x: labelWidth, y: y, width: rowWidth, height: rowHeight)
                width = max(width, rowWidth)
                y += rowHeight
            }
            let height = max(y, labelSize.height)
            return Plan(options: options, label: CGRect(x: 0, y: 0, width: labelSize.width, height: labelSize.height),
                        control: CGRect(x: labelWidth, y: 0, width: width, height: y), size: CGSize(width: labelWidth + width, height: height))
        }
    }

    override package func computeSizeThatFits(_ proposal: ProposedViewSize) -> CGSize { plan(proposal: proposal).size }

    /// In a columns form the control column starts where the control does; a pop-up's text
    /// baseline is 16.75 down its 24 (a grouped `LabeledContent` row aligns its label on it).
    override package func dimensions(in proposal: ProposedViewSize) -> ViewDimensions {
        let plan = plan(proposal: proposal)
        var dims = ViewDimensions(size: plan.size)
        dims.explicit[HorizontalAlignment._formControlColumn.key] = plan.control.minX
        if view.style == .menu, !environment.platformProfile.isIOS {
            dims.explicit[VerticalAlignment.firstTextBaseline.key] = plan.control.minY + popUp.baseline
            dims.explicit[VerticalAlignment.lastTextBaseline.key] = plan.control.minY + popUp.baseline
        } else if view.style == .segmented, !environment.platformProfile.isIOS {
            dims.explicit[VerticalAlignment.firstTextBaseline.key] = plan.control.minY + choice.segmentBaseline
            dims.explicit[VerticalAlignment.lastTextBaseline.key] = plan.control.minY + choice.segmentBaseline
        }
        return dims
    }

    override package func layoutContents(proposal: ProposedViewSize) {
        let plan = plan(proposal: proposal)
        options = plan.options
        labelFrame = plan.label
        controlFrame = plan.control
        // Right to left the label and the control change sides, as every placement here is
        // mirrored by the system, and with them the segments of a segmented control: the first
        // is at the right on both platforms (layout/rtl-fields under the system's
        // right-to-left setting, ios/dark/rtl-controls). A macOS golden whose direction comes
        // from the environment alone keeps them left to right (layout/rtl-controls), which no
        // right-to-left user sees.
        if let target = label?.layoutChildren.first {
            target.place(at: plan.label.origin, anchor: .topLeading, proposal: ProposedViewSize(plan.label.size), by: self)
        }
        for option in options {
            guard let shown = option.shown else { continue }
            let size = shown.sizeThatFits(ProposedViewSize(width: nil, height: nil))
            let origin: CGPoint
            switch style {
            case .menu: origin = option.frame.origin
            case .segmented:
                // The titles sit a point lower in the control (drawn 32 tall) than in a search's scope bar.
                let textTop = PlatformMetrics.segmentedTextTop - (inScopeBar ? PlatformMetrics.segmentedBottomOverflow : 0)
                let top = PlatformMetrics.segmentedTextTop > 0 ? option.frame.minY + textTop : option.frame.midY - size.height / 2
                origin = CGPoint(x: option.frame.midX - size.width / 2, y: top)
            case .radioGroup:
                origin = CGPoint(x: option.frame.minX + choice.radioSize + choice.radioLabelSpacing,
                                 y: option.frame.midY - size.height / 2)
            }
            shown.place(at: origin, anchor: .topLeading, proposal: ProposedViewSize(size), by: self)
        }
    }

    override package var paintedChildren: [ViewNode] {
        (label?.layoutChildren ?? []) + options.compactMap { style == .menu && !isSelected($0) ? nil : $0.shown }
    }
    override package var layoutSpacing: ViewSpacing {
        if PlatformMetrics.controlsUsePlainSpacing { return ViewSpacing.plain }
        if style == .segmented { return .plainControl }
        var spacing = ViewSpacing.textLikeControl
        // macOS 27 (form/toggle-rows): in a columns form the labelled pop-up row keeps a text's
        // distances from a checkbox (4.74 under it, 8.15 above it); in a plain stack the
        // checkbox's 6 applies (toggle/spacing). `FormRowNode` does the same for a stepper.
        if label != nil, environment._formStyle == .columns {
            spacing[.keepsOwn, .top] = PlatformMetrics.controlSpacingAbove
            spacing[.keepsOwn, .bottom] = PlatformMetrics.controlSpacingBelow
        }
        return spacing
    }
    override package var structuralChildren: [ViewNode] { [label as ViewNode?, content].compactMap { $0 } + titles }
    override package var nodeDescription: String { "Picker" }

    override package func unmount() {
        label?.unmount()
        spokenLabel?.unmount()
        content.unmount()
        for node in titles { node.unmount() }
        super.unmount()
    }

    // MARK: Painting

    override package func paint(into list: inout DisplayList, context: PaintContext) {
        if let target = label?.layoutChildren.first { target.paint(into: &list, context: context.child(at: target.presentedFrame)) }
        switch style {
        case .menu: paintPopUp(into: &list, context: context)
        case .segmented: paintSegmented(into: &list, context: context)
        case .radioGroup: paintRadios(into: &list, context: context)
        }
        paintExiting(into: &list, context: context)
    }

    private func black(_ alpha: Double) -> RGBA { environment._ink(alpha) }

    private var rightToLeft: Bool { environment.layoutDirection == .rightToLeft }
    /// Where a rectangle of the plan is drawn: mirrored in the node right to left, as the
    /// system mirrors the placed children.
    private func visual(_ rect: CGRect) -> CGRect {
        rightToLeft ? CGRect(x: frame.width - rect.maxX, y: rect.minY, width: rect.width, height: rect.height) : rect
    }

    private func paintPopUp(into list: inout DisplayList, context: PaintContext) {
        let control = context.absoluteRect(visual(controlFrame))
        if isIOS {
            // iOS: no box; the value and a pair of chevrons in the accent colour.
            if let shown = options.first(where: isSelected)?.shown {
                shown.paint(into: &list, context: context.child(at: shown.presentedFrame))
            }
            let x1 = control.maxX - (iOSRow ? PlatformMetrics.popUpRowChevronTrailing : PlatformMetrics.popUpChevronTrailing)
            let x0 = x1 - PlatformMetrics.popUpChevronWidth
            let midX = (x0 + x1) / 2, midY = control.midY + (iOSRow ? PlatformMetrics.popUpRowChevronDrop : 0), rise = PlatformMetrics.popUpChevronRise
            var chevrons = Path()
            let feet = PlatformMetrics.popUpChevronOffset
            chevrons.move(to: CGPoint(x: x0, y: midY - feet))
            chevrons.addLine(to: CGPoint(x: midX, y: midY - feet - rise))
            chevrons.addLine(to: CGPoint(x: x1, y: midY - feet))
            chevrons.move(to: CGPoint(x: x0, y: midY + feet))
            chevrons.addLine(to: CGPoint(x: midX, y: midY + feet + rise))
            chevrons.addLine(to: CGPoint(x: x1, y: midY + feet))
            let tint = !enabled ? black(PlatformMetrics.disabledLabelOpacity) : iOSRow ? Color.secondary.resolve(in: environment) : environment._tintOrAccent.resolve(in: environment)
            list.append(.strokePath(chevrons, style: StrokeStyle(lineWidth: PlatformMetrics.popUpChevronStroke, lineCap: .round, lineJoin: .round), tint))
            return
        }
        let popUp = popUp
        // Under a tint (paint/tint, macOS 27): the tint at 13/255 under a value and chevrons in it.
        let tint = enabled ? environment._tint?.resolve(in: environment) : nil
        let tintAlpha = environment._isDark ? PlatformMetrics.buttonTintedFillAlphaDark : PlatformMetrics.buttonTintedFillAlpha
        let round = isRound ? environment._roundPopUpFrame(in: control) : nil
        if let round {
            list.append(.fillRRect(round, cornerRadius: round.width / 2, black(enabled ? PlatformMetrics.popUpFill : PlatformMetrics.popUpDisabledFill)))
        } else {
            list.append(.fillRRect(control, cornerRadius: popUp.cornerRadius ?? control.height / 2,
                                   tint?.multiplyingAlpha(by: tintAlpha) ?? black(enabled ? PlatformMetrics.popUpFill : PlatformMetrics.popUpDisabledFill)))
        }
        if let shown = options.first(where: isSelected)?.shown {
            shown.paint(into: &list, context: context.child(at: shown.presentedFrame))
        }
        // Up and down chevrons before the trailing edge (the left one, right to left).
        let x0 = round.map { $0.midX - popUp.chevronWidth / 2 } ?? (rightToLeft ? control.minX + popUp.chevronTrailing : control.maxX - popUp.chevronTrailing - popUp.chevronWidth)
        let x1 = x0 + popUp.chevronWidth
        let midX = (x0 + x1) / 2, midY = round?.midY ?? control.midY
        var chevrons = Path()
        chevrons.move(to: CGPoint(x: x0, y: midY - popUp.upFeet))
        chevrons.addLine(to: CGPoint(x: midX, y: midY - popUp.upFeet - popUp.chevronRise))
        chevrons.addLine(to: CGPoint(x: x1, y: midY - popUp.upFeet))
        chevrons.move(to: CGPoint(x: x0, y: midY + popUp.downFeet))
        chevrons.addLine(to: CGPoint(x: midX, y: midY + popUp.downFeet + popUp.chevronRise))
        chevrons.addLine(to: CGPoint(x: x1, y: midY + popUp.downFeet))
        if environment._drawsPlaceholders {
            // Redacted (redacted/controls): a square of the ink where the chevrons were.
            let side = PlatformMetrics.popUpPlaceholderSquare
            let square = CGRect(x: ((midX - side / 2) * 2).rounded() / 2, y: ((midY - side / 2) * 2).rounded() / 2, width: side, height: side)
            list.append(.fillRect(square, environment._ink(PlatformMetrics.placeholderInkAlpha)))
            return
        }
        let style = StrokeStyle(lineWidth: popUp.stroke, lineCap: .round, lineJoin: .round)
        let quiet = round != nil && tint != nil ? environment._quietPopUpInk.resolve(in: environment) : tint
        list.append(.strokePath(chevrons, style: style, quiet ?? black(enabled ? PlatformMetrics.radioDotAlpha : PlatformMetrics.popUpDisabledTextAlpha)))
    }

    private func paintSegmented(into list: inout DisplayList, context: PaintContext) {
        let control = context.absoluteRect(visual(controlFrame))
        let selectedIndex = options.firstIndex(where: isSelected)
        if inScopeBar {
            // A search's scope bar (ios/search/active): a near-white capsule, the selected segment
            // a grey one 2 in, the labels in the label colour.
            list.append(.fillRRect(control, cornerRadius: control.height / 2, PlatformMetrics.searchScopeFill))
            if let selectedIndex {
                let inset = PlatformMetrics.searchScopeSelectedInset
                let cell = context.absoluteRect(visual(options[selectedIndex].frame)).insetBy(dx: inset, dy: inset)
                list.append(.fillRRect(cell, cornerRadius: cell.height / 2, PlatformMetrics.searchScopeSelectedFill))
            }
            for option in options {
                if let shown = option.shown { shown.paint(into: &list, context: context.child(at: shown.presentedFrame)) }
            }
            return
        }
        // iOS 26 (ios/picker/basic, ios/dark/controls): the capsule is drawn a point past its
        // 31 pt frame below, in the tertiary fill colour; the selected pill sits 2 inside it.
        let overflow = PlatformMetrics.segmentedBottomOverflow
        let drawn = CGRect(x: control.minX, y: control.minY, width: control.width, height: control.height + overflow)
        // Disabled, iOS shows the capsule and the pill at half opacity together: the pill reads
        // 255 over white and (45, 45, 48) over black (ios/controls/disabled-more and its dark twin).
        let fades = PlatformMetrics.segmentedTint != nil && !enabled
        if fades { list.append(.beginGroup(opacity: 0.5)) }
        if let tint = PlatformMetrics.segmentedTint {
            let alpha = environment._isDark ? PlatformMetrics.segmentedTintAlphaDark : PlatformMetrics.segmentedFill
            list.append(.fillRRect(drawn, cornerRadius: drawn.height / 2, tint.multiplyingAlpha(by: alpha)))
        } else {
            // A disabled control keeps its track (button/disabled-more: 20/255 either way).
            list.append(.fillRRect(control, cornerRadius: choice.segmentCornerRadius, black(PlatformMetrics.segmentedFill)))
        }
        if let selectedIndex {
            let inset = PlatformMetrics.segmentedSelectedInset
            var cell = context.absoluteRect(visual(options[selectedIndex].frame)).insetBy(dx: inset.width, dy: inset.height)
            cell.size.height += overflow
            let fill = PlatformMetrics.segmentedSelectedIsWhite
                ? (environment._isDark ? PlatformMetrics.segmentedSelectedDark : RGBA(r: 255, g: 255, b: 255))
                : black(Self.over(PlatformMetrics.segmentedFill,
                                  toShow: enabled ? PlatformMetrics.segmentedSelectedFill : PlatformMetrics.segmentedDisabledSelectedFill))
            list.append(.fillRRect(cell, cornerRadius: overflow > 0 ? cell.height / 2 : min(choice.segmentCornerRadius, cell.height / 2), fill))
        }
        // Held on macOS (27.0.1): another segment shows the ink at 43/255 over the track, the
        // selected one the ink at a tenth over its fill.
        let heldIndex = isIOS ? nil : self.heldIndex
        if let heldIndex, options.indices.contains(heldIndex) {
            let inset = PlatformMetrics.segmentedSelectedInset
            let cell = context.absoluteRect(visual(options[heldIndex].frame)).insetBy(dx: inset.width, dy: inset.height)
            list.append(.fillRRect(cell, cornerRadius: min(choice.segmentCornerRadius, cell.height / 2),
                                   black(heldIndex == selectedIndex ? PlatformMetrics.buttonPressedOverlayAlpha : PlatformMetrics.segmentedPressedFillAlpha)))
        }
        if fades { list.append(.endGroup) }
        // Keyboard focus: an accent ring around the selected segment (approximate: the goldens
        // come from an unfocused window).
        if let selectedIndex, runtime.focusedIdentifier == identifier, runtime.focusVisible {
            let ring = context.absoluteRect(visual(options[selectedIndex].frame)).insetBy(dx: -PlatformMetrics.focusRingWidth / 2, dy: -PlatformMetrics.focusRingWidth / 2)
            list.append(.strokePath(Path(roundedRect: ring, cornerRadius: choice.segmentCornerRadius + PlatformMetrics.focusRingWidth / 2, style: .circular),
                                    style: StrokeStyle(lineWidth: PlatformMetrics.focusRingWidth),
                                    Color.accentColor.opacity(PlatformMetrics.focusRingOpacity).resolve(in: environment)))
        }
        // Dividers between segments, except next to the selected or held one (none in the iOS goldens).
        for index in options.indices.dropFirst() where index != selectedIndex && index - 1 != selectedIndex && index != heldIndex && index - 1 != heldIndex && !isIOS {
            // The boundary between the two segments, whichever way they run.
            let x = context.round(context.origin.x + max(visual(options[index].frame).minX, visual(options[index - 1].frame).minX))
            let line = CGRect(x: x, y: control.minY + PlatformMetrics.segmentedDividerInset, width: 1,
                              height: control.height - 2 * PlatformMetrics.segmentedDividerInset)
            list.append(.fillRect(line, black(PlatformMetrics.segmentedDividerAlpha)))
        }
        for option in options {
            if let shown = option.shown { shown.paint(into: &list, context: context.child(at: shown.presentedFrame)) }
        }
    }

    /// The alpha that, painted over black at `under`, shows black at `toShow`: the selected
    /// segment's 50/255 is what picker/basic shows there, not that on top of the control's 20.
    private static func over(_ under: Double, toShow: Double) -> Double {
        under < 1 ? max(0, (toShow - under) / (1 - under)) : 0
    }

    private func paintRadios(into list: inout DisplayList, context: PaintContext) {
        for (index, option) in options.enumerated() {
            let selected = isSelected(option), held = enabled && index == heldIndex && !environment.platformProfile.isIOS
            // Right to left the button is at the row's right end, its title on the left
            // (layout/rtl-radio, macOS 27.0.1).
            let row = visual(option.frame)
            let circle = context.absoluteRect(CGRect(x: rightToLeft ? row.maxX - choice.radioSize : row.minX, y: option.frame.midY - choice.radioSize / 2,
                                                     width: choice.radioSize, height: choice.radioSize))
            // Held, an empty circle darkens as an empty checkbox does.
            var fill = selected ? PlatformMetrics.radioFillOn : held ? PlatformMetrics.checkboxPressedFillOff : PlatformMetrics.radioFillOff
            if !enabled { fill /= 2 }
            var path = Path()
            path.addEllipse(in: circle)
            // macOS 27's selected radio button: the accent with a white dot (picker/basic).
            let accent = selected && enabled && runtime.controlsShowAccent
            list.append(.fillPath(path, accent ? environment._controlAccent : black(fill)))
            if held, selected { list.append(.fillPath(path, black(PlatformMetrics.buttonPressedOverlayAlpha))) }
            // Keyboard focus: the accent ring around the selected circle (approximate, as for
            // the segmented control).
            if selected, runtime.focusedIdentifier == identifier, runtime.focusVisible {
                var ring = Path()
                ring.addEllipse(in: circle.insetBy(dx: -PlatformMetrics.focusRingWidth / 2, dy: -PlatformMetrics.focusRingWidth / 2))
                list.append(.strokePath(ring, style: StrokeStyle(lineWidth: PlatformMetrics.focusRingWidth),
                                        Color.accentColor.opacity(PlatformMetrics.focusRingOpacity).resolve(in: environment)))
            }
            if selected {
                let dot = circle.insetBy(dx: (choice.radioSize - choice.radioDotSize) / 2,
                                         dy: (choice.radioSize - choice.radioDotSize) / 2)
                var dotPath = Path()
                dotPath.addEllipse(in: dot)
                list.append(.fillPath(dotPath, accent ? RGBA(r: 255, g: 255, b: 255) : black(enabled ? PlatformMetrics.radioDotAlpha : PlatformMetrics.radioDotAlpha / 2)))
            }
            if let shown = option.shown { shown.paint(into: &list, context: context.child(at: shown.presentedFrame)) }
        }
    }

    // MARK: Interaction

    /// The segment or radio button under a press that is down, which macOS darkens.
    private var heldIndex: Int? { didSet { if heldIndex != oldValue { runtime.setNeedsDisplay() } } }

    package func pressBegan() {}
    package func pressBegan(at point: CGPoint) { hold(at: point) }
    package func pressMoved(to point: CGPoint) { hold(at: point) }
    package func pressEnded(inside: Bool) { heldIndex = nil }

    private func hold(at point: CGPoint) {
        heldIndex = enabled && style != .menu ? options.firstIndex { visual($0.frame).contains(point) } : nil
    }

    package func pressEnded(inside: Bool, at point: CGPoint) {
        heldIndex = nil
        guard inside, enabled else { return }
        switch style {
        case .menu:
            let selectedIndex = options.firstIndex(where: isSelected)
            let select = view.select
            let tags = options.map(\.tag)
            let list = _MenuList(entries: menuEntries, selected: selectedIndex, select: _MenuSelection { index in
                if let tag = tags[index] { select.select(tag) }
            })
            runtime.present(kind: .menu, view: AnyView(list), environment: environment, anchor: self) {}
        case .segmented, .radioGroup:
            guard let option = options.first(where: { visual($0.frame).contains(point) }), let tag = option.tag else { return }
            view.select.select(tag)
            runtime.setNeedsDisplay()
        }
    }

    /// Left/Right (and Up/Down) move a segmented or radio group's selection to the previous or
    /// next option; a pop-up opens its menu on Down.
    package func handleKey(_ press: KeyPress) -> Bool {
        guard enabled, press.modifiers.shortcutModifiers.isEmpty else { return false }
        let step: Int
        switch press.key {
        case .rightArrow, .downArrow: step = 1
        case .leftArrow, .upArrow: step = -1
        default: return false
        }
        if style == .menu {
            guard step == 1 else { return false }
            pressEnded(inside: true, at: .zero)
            return true
        }
        let selectable = options.filter { $0.tag != nil }
        guard !selectable.isEmpty else { return false }
        let current = selectable.firstIndex(where: isSelected) ?? (step == 1 ? -1 : selectable.count)
        let next = min(max(current + step, 0), selectable.count - 1)
        guard let tag = selectable[next].tag, next != current else { return true }
        view.select.select(tag)
        runtime.setNeedsDisplay()
        return true
    }

    /// Assistive technology chose an option (the browser's radio for it).
    package func selectChoice(_ index: Int) {
        guard enabled, style != .menu, options.indices.contains(index), let tag = options[index].tag else { return }
        view.select.select(tag)
        runtime.setNeedsDisplay()
    }

    package var semantics: SemanticsNode {
        let text = (label ?? spokenLabel)?.descendants(where: { $0 is TextNode }).compactMap { ($0 as? TextNode)?.view.resolvedString }.joined(separator: " ") ?? ""
        let role: SemanticsNode.Role
        switch style {
        case .menu: role = .popUpButton
        case .segmented: role = .segmented
        case .radioGroup: role = .radioGroup
        }
        var node = SemanticsNode(role: role, label: text, frame: frameInRoot, identifier: identifier)
        node.value = options.first(where: isSelected)?.title
        // A segmented control's segments and a radio group's buttons are choices of their own
        // (each segment and radio button is an element on iOS and macOS, with the selected trait).
        if style != .menu {
            node.choices = options.map { option in
                SemanticsChoice(label: option.title, isSelected: isSelected(option), isEnabled: enabled && option.tag != nil, frame: visual(option.frame))
            }
        }
        return node
    }
}

// MARK: - Slider

@MainActor
package final class SliderTrackNode: LeafNode<_SliderTrack>, _Interactive {
    private let identifier: Int
    private var editing = false

    override package init(_ context: _NodeContext<_SliderTrack>) {
        nextControlIdentifier += 1
        identifier = nextControlIdentifier
        super.init(context)
    }

    /// The track, knob and ticks at the slider's control size (macOS; iOS has one size).
    private var geometry: SliderGeometry {
        let metrics = environment.platformProfile.metrics
        if !environment.platformProfile.isIOS {
            if view.step != nil || view.ticks != nil, let stepped = metrics.sliderSteppedGeometries[environment.controlSize] { return stepped }
            if let sized = metrics.sliderGeometries[environment.controlSize] { return sized }
        }
        return SliderGeometry(height: metrics.sliderHeight, trackHeight: metrics.sliderTrackHeight, knob: metrics.sliderKnobSize, tickTop: metrics.sliderTickTop)
    }

    /// The knob's centre at the ends of its travel: the measured inset at the regular size.
    private var knobInset: CGFloat {
        let knob = geometry.knob
        return knob == PlatformMetrics.sliderKnobSize ? PlatformMetrics.sliderKnobInset : knob.width / 2
    }

    override package func computeSizeThatFits(_ proposal: ProposedViewSize) -> CGSize {
        CGSize(width: proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? PlatformMetrics.sliderIdealWidth, height: geometry.height)
    }
    override package var layoutSpacing: ViewSpacing { PlatformMetrics.controlsUsePlainSpacing ? ViewSpacing.plain : .plainControl }

    /// Where the knob's centre sits for the current value, in local coordinates; the value runs
    /// from the trailing end in a right-to-left layout (sw-rtl).
    private var knobCenterX: CGFloat { centerX(for: view.value.get()) }

    /// Where a value sits on the track, in local coordinates.
    private func centerX(for value: Double) -> CGFloat {
        let travel = max(0, frame.width - 2 * knobInset)
        let span = view.range.upperBound - view.range.lowerBound
        let t = span > 0 ? (value - view.range.lowerBound) / span : 0
        let fraction = CGFloat(min(max(t, 0), 1))
        if PlatformMetrics.sliderFillsWithAccent {
            // iOS 27.2 (ios/dark/slider-thumb): the thumb's leading edge is the value's share of
            // the width less the thumb's, rounded to a whole point (61 for a quarter of 280 less
            // 37, 182 for three quarters, 142 for half of 320).
            let width = geometry.knob.width
            let leading = (max(0, frame.width - width) * (rightToLeft ? 1 - fraction : fraction)).rounded(.toNearestOrAwayFromZero)
            return leading + width / 2
        }
        return knobInset + travel * (rightToLeft ? 1 - fraction : fraction)
    }

    /// The values a press, drag or adjustment can reach: the range, narrowed by `enabledBounds`.
    private var reachable: ClosedRange<Double> {
        guard let bounds = view.enabledBounds else { return view.range }
        let lower = min(max(bounds.lowerBound, view.range.lowerBound), view.range.upperBound)
        let upper = max(min(bounds.upperBound, view.range.upperBound), lower)
        return lower...upper
    }

    /// The fill runs between the knob and this point: the neutral value's, else the leading end.
    private func fillAnchorX(_ bounds: CGRect, track: CGRect) -> CGFloat {
        if let neutral = view.neutralValue { return bounds.minX + centerX(for: neutral) }
        return rightToLeft ? track.maxX : track.minX
    }

    /// The marks a slider with iOS 26 ticks draws, at the values the ticks name.
    private func appendTicks(_ ticks: [Double], into list: inout DisplayList, bounds: CGRect, top: CGFloat, alpha: Double) {
        let ink = environment
        for value in ticks where value >= view.range.lowerBound && value <= view.range.upperBound {
            let x = bounds.minX + centerX(for: value)
            let tick = CGRect(x: x - PlatformMetrics.sliderTickSize / 2, y: top, width: PlatformMetrics.sliderTickSize, height: PlatformMetrics.sliderTickSize)
            list.append(.fillRRect(tick, cornerRadius: tick.width / 2, ink._ink(alpha)))
        }
    }

    private var rightToLeft: Bool { environment.layoutDirection == .rightToLeft }

    /// How many steps a stepped slider draws a dot for: nil past `limit`. The count is checked
    /// as a Double before it becomes an Int, since a very fine step (1e-10 over 0...1) has more
    /// steps than an Int holds on wasm32 and converting that traps (#1128).
    private func stepCount(limit: Int = 200) -> Int? {
        guard let step = view.step, step > 0 else { return nil }
        let span = view.range.upperBound - view.range.lowerBound
        guard span > 0 else { return nil }
        let steps = (span / step).rounded()
        guard steps.isFinite, steps >= 1, steps <= Double(limit) else { return nil }
        return Int(steps)
    }

    override package func paintSelf(into list: inout DisplayList, context: PaintContext) {
        let bounds = absoluteBounds(context)
        let enabled = environment.isEnabled
        let trackY = bounds.minY + (bounds.height - geometry.trackHeight) / 2
        let track = CGRect(x: bounds.minX, y: trackY, width: bounds.width, height: geometry.trackHeight)
        let ink = environment; let black = { (alpha: Double) in ink._ink(alpha) }
        if PlatformMetrics.sliderFillsWithAccent && !enabled { list.append(.beginGroup(opacity: PlatformMetrics.sliderDisabledAccentAlpha)) }
        list.append(.fillRRect(track, cornerRadius: track.height / 2, black(PlatformMetrics.sliderTrackAlpha)))
        let knobX = bounds.minX + knobCenterX
        let anchorX = fillAnchorX(bounds, track: track)
        let filled = CGRect(x: min(anchorX, knobX), y: track.minY, width: abs(knobX - anchorX), height: track.height)
        if PlatformMetrics.sliderFillsWithAccent {
            // iOS 27.2 (ios/slider/basic, ios/dark/controls, ios/dark/slider-thumb): the accent
            // fill on a 6 pt track, a white 37 × 24 capsule thumb 4 pt under the 31 pt frame's
            // top (half a point below the track's centre) with a soft shadow; a stepped slider's 3 pt dots 8.75 under the centre line, one per step. A
            // disabled slider is the same drawing at half opacity as one layer (the thumb hides
            // the track under it).
            let accent = environment._controlAccent
            list.append(.fillRRect(filled, cornerRadius: track.height / 2, accent))
            if let ticks = view.ticks {
                appendTicks(ticks, into: &list, bounds: bounds, top: bounds.midY - PlatformMetrics.sliderTickSize / 2, alpha: PlatformMetrics.sliderFilledAlpha)
            } else if view.step != nil {
                if let count = stepCount() {
                    let size = PlatformMetrics.sliderTickSize
                    let travel = bounds.width - 2 * knobInset
                    for index in 0...count {
                        let x = bounds.minX + knobInset - 0.5 + travel * CGFloat(index) / CGFloat(count)
                        let tick = CGRect(x: x - size / 2, y: bounds.midY + PlatformMetrics.sliderStepDotOffset - size / 2, width: size, height: size)
                        list.append(.fillRRect(tick, cornerRadius: size / 2, black(PlatformMetrics.sliderStepDotAlpha)))
                    }
                }
            }
            guard environment._sliderThumbVisibility != .hidden else {
                if !enabled { list.append(.endGroup) }
                return
            }
            let knobSize = geometry.knob
            let knob = CGRect(x: knobX - knobSize.width / 2, y: bounds.midY + 0.5 - knobSize.height / 2, width: knobSize.width, height: knobSize.height)
            list.append(.beginShadow(RGBA(r: 0, g: 0, b: 0, a: PlatformMetrics.sliderKnobShadowAlpha),
                                     radius: PlatformMetrics.sliderKnobShadowRadius, offset: CGSize(width: 0, height: PlatformMetrics.sliderKnobShadowOffset)))
            list.append(.fillRRect(knob, cornerRadius: knob.height / 2, RGBA(r: 255, g: 255, b: 255)))
            list.append(.endGroup)
            if !enabled { list.append(.endGroup) }
            return
        }
        // macOS 27's slider fills with the accent (slider/basic); a disabled one, and 26.2's in an
        // inactive window, is grey.
        if enabled, runtime.controlsShowAccent {
            list.append(.fillRRect(filled, cornerRadius: track.height / 2, environment._controlAccent))
            // Held, the ink at a tenth over the fill (macOS 27.0.1); the knob's glass is not measured.
            if editing { list.append(.fillRRect(filled, cornerRadius: track.height / 2, black(PlatformMetrics.buttonPressedOverlayAlpha))) }
        } else {
            // A disabled fill reads 37/255 where it lies, the track's 25 included (slider/basic).
            let trackAlpha = PlatformMetrics.sliderTrackAlpha
            let disabled = max(0, 1 - (1 - PlatformMetrics.sliderDisabledFilledAlpha) / (1 - trackAlpha))
            list.append(.fillRRect(filled, cornerRadius: track.height / 2, black(enabled ? PlatformMetrics.sliderFilledAlpha : disabled)))
        }
        if let ticks = view.ticks {
            appendTicks(ticks, into: &list, bounds: bounds, top: bounds.minY + geometry.tickTop, alpha: PlatformMetrics.sliderFilledAlpha)
        } else if view.step != nil {
            if let count = stepCount() {
                let travel = bounds.width - 2 * knobInset
                for index in 0...count {
                    let x = bounds.minX + knobInset + travel * CGFloat(index) / CGFloat(count)
                    let tick = CGRect(x: x - PlatformMetrics.sliderTickSize / 2, y: bounds.minY + geometry.tickTop,
                                      width: PlatformMetrics.sliderTickSize, height: PlatformMetrics.sliderTickSize)
                    list.append(.fillRRect(tick, cornerRadius: tick.width / 2, black(PlatformMetrics.sliderFilledAlpha)))
                }
            }
        }
        // `sliderThumbVisibility(.hidden)`: the track and its fill with no knob.
        guard environment._sliderThumbVisibility != .hidden else { return }
        let knobSize = geometry.knob
        let knob = CGRect(x: knobX - knobSize.width / 2, y: bounds.minY + (bounds.height - knobSize.height) / 2, width: knobSize.width, height: knobSize.height)
        if enabled || PlatformMetrics.sliderDisabledKnobKeepsShadow {
            // The knob's blurred shadow (slider/basic pixels: 17/255 at the bottom edge fading
            // over 4.5 pt, 6/255 at the top: black at a tenth, sigma 2, a point down).
            list.append(.beginShadow(black(PlatformMetrics.sliderKnobShadowAlpha), radius: PlatformMetrics.sliderKnobShadowRadius,
                                     offset: CGSize(width: 0, height: PlatformMetrics.sliderKnobShadowOffset)))
            list.append(.fillRRect(knob, cornerRadius: min(knob.width, knob.height) / 2, environment._knob))
            list.append(.endGroup)
        } else {
            list.append(.fillRRect(knob, cornerRadius: min(knob.width, knob.height) / 2, environment._knob))
        }
    }

    // MARK: Interaction

    /// Where the knob's travel starts and how long it is, in local coordinates: the same travel
    /// the drawing uses (on iOS the thumb's half width at each end, not the inset).
    private var knobTravel: (start: CGFloat, length: CGFloat) {
        if PlatformMetrics.sliderFillsWithAccent {
            let width = geometry.knob.width
            return (width / 2, max(1, frame.width - width))
        }
        return (knobInset, max(1, frame.width - 2 * knobInset))
    }

    /// The value at a point on the track: the inverse of `centerX(for:)`.
    private func value(at point: CGPoint) -> Double {
        let travel = knobTravel
        var t = min(max((point.x - travel.start) / travel.length, 0), 1)
        if rightToLeft { t = 1 - t }
        return settled(view.range.lowerBound + Double(t) * (view.range.upperBound - view.range.lowerBound))
    }

    /// The value a grabbed thumb reaches when the finger has moved `dx` points: the value it had
    /// when grabbed, plus the share of the travel the finger covered (#1364: mapping the drawn,
    /// whole-point centre back gave a value a step away, so a small drag left could raise it).
    private func value(grabbed: Double, movedBy dx: CGFloat) -> Double {
        var share = Double(dx / knobTravel.length)
        if rightToLeft { share = -share }
        let range = view.range
        return settled(min(max(grabbed + share * (range.upperBound - range.lowerBound), range.lowerBound), range.upperBound))
    }

    /// A value snapped to the slider's step and kept within the reachable values.
    private func settled(_ raw: Double) -> Double {
        var value = raw
        if let step = view.step, step > 0 {
            value = view.range.lowerBound + ((value - view.range.lowerBound) / step).rounded() * step
        }
        let reach = reachable
        return min(max(value, reach.lowerBound), reach.upperBound)
    }

    private func set(_ value: Double) {
        guard value != view.value.get() else { return }
        view.value.set(value)
        runtime.setNeedsDisplay()
    }

    /// A press that grabbed the thumb: where it started and the value then. The value then moves
    /// with the finger from there, so a press that ends where it began leaves it as it was
    /// (#1343: the thumb's drawn centre is rounded to a whole point, so mapping it back could
    /// land a step away).
    private var grab: (startX: CGFloat, value: Double)?

    package func pressBegan() {}
    package func pressBegan(at point: CGPoint) {
        guard environment.isEnabled else { return }
        // Input runs outside layout and paint, so the node selects its own profile's metrics
        // (an iOS slider's thumb and travel, not the page's macOS ones).
        let previousMetrics = PlatformMetrics.select(environment.platformProfile)
        defer { PlatformMetrics.current = previousMetrics }
        editing = true
        runtime.setNeedsDisplay()
        view.onEditingChanged.run(true)
        let center = knobCenterX
        if environment._sliderThumbVisibility != .hidden, abs(point.x - center) <= geometry.knob.width / 2 {
            grab = (point.x, view.value.get())
            return
        }
        grab = nil
        set(value(at: point))
    }
    package func pressMoved(to point: CGPoint) {
        guard editing else { return }
        let previousMetrics = PlatformMetrics.select(environment.platformProfile)
        defer { PlatformMetrics.current = previousMetrics }
        let target = grab.map { point.x == $0.startX ? $0.value : value(grabbed: $0.value, movedBy: point.x - $0.startX) } ?? value(at: point)
        // Dragging the thumb is a continuous action: its values change in a transaction that
        // says so (`Transaction.isContinuous`, which Apple documents for dragging a slider).
        withTransaction(\.isContinuous, true) { set(target) }
    }
    package func pressEnded(inside: Bool) {
        guard editing else { return }
        editing = false
        runtime.setNeedsDisplay()
        grab = nil
        view.onEditingChanged.run(false)
    }
    /// A finger that moves sideways on the track drives the knob; scroll views around it wait.
    package var dragAxes: Axis.Set { .horizontal }

    package var semantics: SemanticsNode {
        var node = SemanticsNode(role: .slider, label: view.accessibilityName ?? "", frame: frameInRoot, identifier: identifier)
        let current = view.value.get()
        node.range = SemanticsRange(minimum: view.range.lowerBound, maximum: view.range.upperBound, value: current, step: view.step)
        let span = view.range.upperBound - view.range.lowerBound
        node.value = "\(Int(((span > 0 ? (current - view.range.lowerBound) / span : 0) * 100).rounded())) percent"
        node.isAdjustable = true
        return node
    }
}

extension SliderTrackNode: _Adjustable {
    package func adjust(increment: Bool) {
        let step = view.step ?? (view.range.upperBound - view.range.lowerBound) / 10
        setValue(view.value.get() + (increment ? step : -step))
    }

    package func setValue(_ value: Double) {
        let reach = reachable
        let clamped = min(max(value, reach.lowerBound), reach.upperBound)
        guard clamped != view.value.get() else { return }
        view.value.set(clamped)
        runtime.setNeedsDisplay()
    }
}

// MARK: - Stepper

@MainActor
package final class StepperControlNode: LeafNode<_StepperControl>, _Interactive, _FrameSubscriber {
    private let identifier: Int
    /// A held press: which half, when it began, and when it last stepped (the animation clock).
    private var held: (increments: Bool, start: Double, last: Double)?

    override package init(_ context: _NodeContext<_StepperControl>) {
        nextControlIdentifier += 1
        identifier = nextControlIdentifier
        super.init(context)
    }

    override package func computeSizeThatFits(_ proposal: ProposedViewSize) -> CGSize {
        // iOS list rows: the stepper is its label's line (ios/form/basic: 24.5); the pill overflows it.
        if environment.platformProfile.isIOS && environment._inListRow { return CGSize(width: PlatformMetrics.stepperSize.width, height: environment._lineHeight) }
        return macGeometry?.size ?? PlatformMetrics.stepperSize
    }
    override package var layoutSpacing: ViewSpacing { PlatformMetrics.controlsUsePlainSpacing ? ViewSpacing.plain : .textLikeControl }

    /// macOS: the geometry for the environment's control size.
    private var macGeometry: StepperGeometry? {
        environment.platformProfile.isIOS ? nil : environment.platformProfile.metrics.stepperGeometries[environment.controlSize]
    }

    /// The macOS control's text baseline, 16.5 down in the regular size (a grouped form row aligns its label on it).
    override package func dimensions(in proposal: ProposedViewSize) -> ViewDimensions {
        let size = sizeThatFits(proposal)
        guard !environment.platformProfile.isIOS else { return ViewDimensions(size: size) }
        // The baseline keeps its distance from the control's bottom at every size.
        let baseline = PlatformMetrics.stepperBaseline + size.height - PlatformMetrics.stepperSize.height
        return ViewDimensions(size: size, explicit: [VerticalAlignment.firstTextBaseline.key: baseline, VerticalAlignment.lastTextBaseline.key: baseline])
    }

    /// An iOS stepper in a list row is its label's line, but its capsule keeps its full height
    /// centred on it: a press on the capsule's part past the line still presses it (#1153).
    override package func contains(_ point: CGPoint) -> Bool {
        // The node's own profile's metrics: a press is hit-tested outside any layout pass, where
        // `PlatformMetrics` reads the default profile's.
        let height = environment.platformProfile.metrics.stepperSize.height
        guard environment.platformProfile.isIOS, frame.height < height else { return super.contains(point) }
        return CGRect(x: 0, y: (frame.height - height) / 2, width: frame.width, height: height).contains(point)
    }

    override package func paintSelf(into list: inout DisplayList, context: PaintContext) {
        let bounds = absoluteBounds(context)
        let enabled = environment.isEnabled
        let ink = environment; let black = { (alpha: Double) in ink._ink(alpha) }
        if environment.platformProfile.isIOS {
            // iOS (ios/stepper/basic): a capsule the control's full height with a vertical divider, a −
            // and a + of 2 pt strokes. In a list row the node is its label's line and the capsule
            // keeps its height around it (ios/form/basic). Disabled, it is drawn the same.
            let height = PlatformMetrics.stepperSize.height
            // The capsule is centred on the node before either is put on the pixel grid: a 32 pt
            // capsule on a 24.5 pt line at 290.25 starts at 286.5 (ios/dark/form), not at the
            // rounded line's 286.75.
            let top = context.round(context.origin.y + presentedFrame.height / 2 - height / 2)
            let full = CGRect(x: bounds.minX, y: top, width: bounds.width, height: height)
            let pill = full.insetBy(dx: PlatformMetrics.stepperPillInset.width, dy: PlatformMetrics.stepperPillInset.height)
            let dims = !enabled && PlatformMetrics.stepperDisabledDims
            let darkFill = environment._isDark ? PlatformMetrics.stepperFillDark : nil
            list.append(.fillRRect(pill, cornerRadius: PlatformMetrics.stepperCornerRadius,
                                   darkFill.map { $0.multiplyingAlpha(by: dims ? 0.5 : 1) } ?? black(enabled ? PlatformMetrics.stepperFill : PlatformMetrics.stepperDisabledFill)))
            let divider = CGRect(x: context.round(bounds.midX) - 0.5, y: full.minY + PlatformMetrics.stepperDividerVerticalInset, width: 1,
                                 height: full.height - 2 * PlatformMetrics.stepperDividerVerticalInset)
            list.append(.fillRect(divider, black(PlatformMetrics.stepperDividerAlpha)))
            let half = PlatformMetrics.stepperGlyphSize / 2, midY = bounds.midY
            var glyphs = Path()
            // Right to left the two change places, each on the other's centre (ios/dark/rtl-controls,
            // iOS 27.2: the plus at 23.5 and the minus at 70 from the left edge).
            let mirrored = environment.layoutDirection == .rightToLeft
            let minusX = bounds.minX + (mirrored ? PlatformMetrics.stepperPlusCenterX : PlatformMetrics.stepperMinusCenterX)
            let plusX = bounds.minX + (mirrored ? PlatformMetrics.stepperMinusCenterX : PlatformMetrics.stepperPlusCenterX)
            if environment._drawsPlaceholders {
                // Redacted (ios/redacted/controls): a 16.5 pt square of the ink for each glyph.
                let side = PlatformMetrics.stepperPlaceholderSquare
                for x in [minusX, plusX] {
                    let square = CGRect(x: ((x - side / 2) * 2).rounded() / 2, y: ((midY - side / 2) * 2).rounded() / 2, width: side, height: side)
                    list.append(.fillRect(square, black(PlatformMetrics.placeholderInkAlpha)))
                }
                return
            }
            glyphs.move(to: CGPoint(x: minusX - half, y: midY)); glyphs.addLine(to: CGPoint(x: minusX + half, y: midY))
            let plusY = midY + PlatformMetrics.stepperPlusDrop
            glyphs.move(to: CGPoint(x: plusX - half, y: plusY)); glyphs.addLine(to: CGPoint(x: plusX + half, y: plusY))
            glyphs.move(to: CGPoint(x: plusX, y: plusY - half)); glyphs.addLine(to: CGPoint(x: plusX, y: plusY + half))
            list.append(.strokePath(glyphs, style: StrokeStyle(lineWidth: PlatformMetrics.stepperGlyphStroke, lineCap: .butt),
                                    black((darkFill != nil ? 1 : PlatformMetrics.stepperGlyphAlpha) * (dims ? 0.35 : 1))))
            return
        }
        let geometry = macGeometry ?? StepperGeometry(size: bounds.size, bezelOverflow: 0, dividerInset: PlatformMetrics.stepperDividerInset,
                                                      chevronLeading: PlatformMetrics.stepperChevronInset, chevronTrailing: bounds.width - PlatformMetrics.stepperChevronInset,
                                                      chevronRise: PlatformMetrics.stepperChevronRise, upBase: PlatformMetrics.stepperUpChevronBase,
                                                      downBase: PlatformMetrics.stepperDownChevronBase)
        let bezel = bounds.insetBy(dx: 0, dy: -geometry.bezelOverflow)
        list.append(.fillRRect(bezel, cornerRadius: bounds.height / 4,
                               black(enabled ? PlatformMetrics.stepperFill : PlatformMetrics.stepperDisabledFill)))
        if let held {
            // Held (macOS 27.0.1): the half under the press shows a held button's fill, up to the
            // middle, and the divider is gone.
            let half = CGRect(x: bezel.minX, y: held.increments ? bezel.minY : bezel.midY, width: bezel.width, height: bezel.height / 2)
            var corners = RectangleCornerRadii()
            if held.increments { corners.topLeading = bounds.height / 4; corners.topTrailing = bounds.height / 4 } else { corners.bottomLeading = bounds.height / 4; corners.bottomTrailing = bounds.height / 4 }
            list.append(.fillPath(UnevenRoundedRectangle(cornerRadii: corners, style: .circular).path(in: half),
                                  black(max(0, 1 - (1 - PlatformMetrics.stepperPressedFill) / (1 - PlatformMetrics.stepperFill)))))
        } else {
            let divider = CGRect(x: bounds.minX + geometry.dividerInset, y: context.round(bounds.midY - 0.5),
                                 width: bounds.width - 2 * geometry.dividerInset, height: 1)
            list.append(.fillRect(divider, black(PlatformMetrics.stepperDividerAlpha)))
        }
        let x0 = bounds.minX + geometry.chevronLeading, x1 = bounds.minX + geometry.chevronTrailing
        let midX = (x0 + x1) / 2
        var chevrons = Path()
        chevrons.move(to: CGPoint(x: x0, y: bounds.minY + geometry.upBase))
        chevrons.addLine(to: CGPoint(x: midX, y: bounds.minY + geometry.upBase - geometry.chevronRise))
        chevrons.addLine(to: CGPoint(x: x1, y: bounds.minY + geometry.upBase))
        chevrons.move(to: CGPoint(x: x0, y: bounds.minY + geometry.downBase))
        chevrons.addLine(to: CGPoint(x: midX, y: bounds.minY + geometry.downBase + geometry.chevronRise))
        chevrons.addLine(to: CGPoint(x: x1, y: bounds.minY + geometry.downBase))
        // The chevrons meet in a point (stepper/basic: one pixel at the apex, then three, then five).
        let style = StrokeStyle(lineWidth: PlatformMetrics.stepperChevronStroke, lineCap: .round, lineJoin: .miter)
        list.append(.strokePath(chevrons, style: style, black(enabled ? PlatformMetrics.stepperChevronAlpha : PlatformMetrics.stepperDisabledChevronAlpha)))
    }

    package func pressBegan() {}
    /// A press steps at once and, held, repeats: after the initial delay, once per interval
    /// (NSStepper's autorepeat: half a second, then ten a second).
    package func pressBegan(at point: CGPoint) {
        guard environment.isEnabled else { return }
        view.onEditingChanged.run(true)
        // macOS stacks the arrows (up increments); iOS puts − left and + right, and the other
        // way round right to left.
        let increments = environment.platformProfile.isIOS ? (point.x >= frame.width / 2) != (environment.layoutDirection == .rightToLeft) : point.y < frame.height / 2
        if increments { view.increment.run() } else { view.decrement.run() }
        held = (increments, runtime.animationClock, runtime.animationClock)
        runtime.subscribeFrames(self)
        runtime.setNeedsDisplay()
    }
    package func pressEnded(inside: Bool) { endPress() }
    package func pressEnded(inside: Bool, at point: CGPoint) { endPress() }

    private func endPress() {
        guard held != nil else { return }
        held = nil
        runtime.unsubscribeFrames(self)
        view.onEditingChanged.run(false)
        runtime.setNeedsDisplay()
    }

    package func frameDidAdvance() {
        guard let press = held else { runtime.unsubscribeFrames(self); return }
        let now = runtime.animationClock
        // A millisecond of slack: the clock accumulates frame times, which never land exactly.
        guard now - press.start >= PlatformMetrics.stepperRepeatDelay - 0.001, now - press.last >= PlatformMetrics.stepperRepeatInterval - 0.001 else { return }
        held = (press.increments, press.start, now)
        // The steps of a held press are a continuous action (`Transaction.isContinuous`, which
        // Apple documents for pressing and holding a stepper); the first step is a tap's.
        withTransaction(\.isContinuous, true) {
            if press.increments { view.increment.run() } else { view.decrement.run() }
        }
        runtime.setNeedsDisplay()
    }

    override package func unmount() {
        runtime.unsubscribeFrames(self)
        super.unmount()
    }

    package var semantics: SemanticsNode {
        var node = SemanticsNode(role: .stepper, label: "", frame: frameInRoot, identifier: identifier)
        node.isAdjustable = true
        return node
    }
}

extension StepperControlNode: _Adjustable {
    package func adjust(increment: Bool) {
        guard environment.isEnabled else { return }
        if increment { view.increment.run() } else { view.decrement.run() }
        runtime.setNeedsDisplay()
    }

    package func setValue(_ value: Double) {}
}

// MARK: - Pixel alignment

/// Places its content at the nearest device pixel (2 × grid, halves rounded up), as the
/// AppKit-backed control rows do on macOS (`slider/basic` `min`, `Docs/elements/Slider.md`).
public struct _PixelAlignedModifier {
    package init() {}
}

extension _PixelAlignedModifier: ViewModifier {
    public typealias Body = Never
    public static func _makeNode<Content: View>(_ context: _NodeContext<ModifiedContent<Content, Self>>) -> TypedNode<ModifiedContent<Content, Self>> {
        PixelAlignedNode(context)
    }
}

@MainActor
package final class PixelAlignedNode<Content: View>: UnaryLayoutModifierNode<Content, _PixelAlignedModifier> {
    private func snap(_ value: CGFloat) -> CGFloat { (value * 2).rounded(.toNearestOrAwayFromZero) / 2 }

    override package func placeTarget(_ target: ViewNode, in bounds: CGRect, proposal: ProposedViewSize, by placer: ViewNode) {
        let root = placer.frameInRoot.origin
        let x = root.x + bounds.minX, y = root.y + bounds.minY
        super.placeTarget(target, in: bounds.offsetBy(dx: snap(x) - x, dy: snap(y) - y), proposal: proposal, by: placer)
    }
}

extension View {
    package func _pixelAligned() -> some View { modifier(_PixelAlignedModifier()) }
}
