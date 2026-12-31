// Toggle primitives: the host that flips the binding, and the painted checkbox and switch
// (geometry and colours from Docs/elements/Toggle.md).

/// Transparent layout node owning a toggle's activation and its accessibility node.
@MainActor
package final class ToggleHostNode: LayoutNode<_ToggleHost>, _Interactive, _FocusRingProviding {
    package private(set) var child: TypedNode<AnyView>!
    private static var nextIdentifier = 2_000_000
    private let identifier: Int

    package init(_ context: _NodeContext<_ToggleHost>) {
        Self.nextIdentifier += 1
        identifier = Self.nextIdentifier
        super.init(view: context.view, parent: context.parent, runtime: context.runtime, environment: context.environment)
        child = AnyView._makeNode(_NodeContext(view: context.view.content, parent: self, environment: context.environment))
    }

    override package func update(view: _ToggleHost, environment: EnvironmentValues, force: Bool) {
        self.view = view
        self.environment = environment
        clearNeedsUpdate()
        child.update(view: view.content, environment: environment, force: force)
    }

    private var target: ViewNode? { child.layoutChildren.first }

    override package func computeSizeThatFits(_ proposal: ProposedViewSize) -> CGSize {
        target?.sizeThatFits(proposal) ?? .zero
    }
    override package func dimensions(in proposal: ProposedViewSize) -> ViewDimensions {
        target?.dimensions(in: proposal) ?? ViewDimensions(size: .zero)
    }
    override package func layoutContents(proposal: ProposedViewSize) {
        target?.place(at: .zero, anchor: .topLeading, proposal: proposal, by: self)
    }
    /// A checkbox keeps 6 from its neighbours; under a text its 6 replaces the text's 8.15
    /// (groupbox/basic `content`), which the text-to-text category expresses (the lower
    /// neighbour's value applies), unlike text fields, which keep the text's distance.
    override package var layoutSpacing: ViewSpacing {
        if PlatformMetrics.controlsUsePlainSpacing { return ViewSpacing.plain }
        // macOS 27 (toggle/spacing): 6 from any control on either side, whatever that control
        // declares (a button's 8, a pop-up button's 8.15); a text keeps its own distance (8.15
        // above the box, 4.74 below it).
        guard PlatformMetrics.controlsKeepSixFromText else {
            var spacing = ViewSpacing.control(top: PlatformMetrics.checkboxSpacing, bottom: PlatformMetrics.checkboxSpacing)
            spacing[.fixed, .top] = PlatformMetrics.checkboxSpacing
            spacing[.fixed, .bottom] = PlatformMetrics.checkboxSpacing
            return spacing
        }
        var spacing = ViewSpacing.control(top: PlatformMetrics.checkboxSpacing, bottom: PlatformMetrics.checkboxSpacing,
                                          belowText: PlatformMetrics.checkboxSpacing, aboveText: PlatformMetrics.checkboxSpacing)
        spacing[.edgeBelowText, .top] = nil
        spacing[.textToText, .top] = PlatformMetrics.checkboxSpacing
        return spacing
    }
    override package var paintedChildren: [ViewNode] { target.map { [$0] } ?? [] }
    override package var structuralChildren: [ViewNode] { [child] }
    override package var nodeDescription: String { "Toggle" }

    /// The focus ring goes around the control, not the label (approximate: unfocused goldens).
    package var focusRingFrame: CGRect {
        child.descendants(where: { $0 is CheckboxNode || $0 is SwitchNode }).first?.frameInRoot ?? frameInRoot
    }

    package func pressBegan() { if environment.isEnabled { view.isPressed.wrappedValue = true } }
    package func pressEnded(inside: Bool) {
        view.isPressed.wrappedValue = false
        guard inside, environment.isEnabled else { return }
        view.isOn.wrappedValue.toggle()
        // A menu row closes the menu unless `menuActionDismissBehavior(.disabled)`.
        if environment._inMenu, environment._dismissesOnActivation, environment._menuActionDismissBehavior.dismisses { runtime.dismissMenus() }
    }

    package var semantics: SemanticsNode {
        let label = child.descendants(where: { $0 is TextNode }).compactMap { ($0 as? TextNode)?.view.resolvedString }.joined(separator: " ")
        let isSwitch = !child.descendants(where: { $0 is SwitchNode }).isEmpty
        return SemanticsNode(role: isSwitch ? .switch : .checkbox, label: label, frame: frameInRoot, identifier: identifier, isOn: view.isOn.wrappedValue)
    }
}

/// The checkbox: a continuous rounded square, a stroked check mark when on, a dash when mixed;
/// in an active window (`Runtime.windowIsActive`) the on and mixed boxes fill with the tint and
/// the mark is white (approximate).
@MainActor
package final class CheckboxNode: LeafNode<_CheckboxControl> {
    private var boxSize: CGFloat {
        switch view.size {
        case .mini: return PlatformMetrics.checkboxMiniSize
        case .small: return PlatformMetrics.checkboxSmallSize
        case .large, .extraLarge: return PlatformMetrics.checkboxLargeSize
        case .regular: return PlatformMetrics.checkboxSize
        }
    }

    override package func computeSizeThatFits(_ proposal: ProposedViewSize) -> CGSize {
        CGSize(width: boxSize, height: boxSize)
    }

    /// The regular box's text baseline sits 13 down (a grouped `LabeledContent` row puts the
    /// box 1 below its label's top); smaller boxes scale it.
    override package func dimensions(in proposal: ProposedViewSize) -> ViewDimensions {
        let baseline = PlatformMetrics.checkboxBaseline * boxSize / PlatformMetrics.checkboxSize
        return ViewDimensions(size: sizeThatFits(proposal), explicit: [VerticalAlignment.firstTextBaseline.key: baseline, VerticalAlignment.lastTextBaseline.key: baseline])
    }

    override package func paintSelf(into list: inout DisplayList, context: PaintContext) {
        let box = absoluteBounds(context)
        let enabled = environment.isEnabled
        let marked = view.isOn || view.isMixed
        let accent = marked && enabled && runtime.controlsShowAccent
        let s = box.width / PlatformMetrics.checkboxSize
        let held = environment._toggleIsHeld && enabled
        if accent {
            let shape = Path(roundedRect: box, cornerRadius: PlatformMetrics.checkboxCornerRadius * s)
            list.append(.fillPath(shape, environment._controlAccent))
            if held { list.append(.fillPath(shape, environment._ink(PlatformMetrics.buttonPressedOverlayAlpha))) }
        } else {
            let fill = marked
                ? (enabled ? PlatformMetrics.checkboxFillOn : PlatformMetrics.checkboxDisabledFillOn)
                : (held ? PlatformMetrics.checkboxPressedFillOff : enabled ? PlatformMetrics.checkboxFillOff : PlatformMetrics.checkboxDisabledFillOff)
            list.append(.fillPath(Path(roundedRect: box, cornerRadius: PlatformMetrics.checkboxCornerRadius * s), environment._ink(fill)))
        }
        guard marked else { return }
        if accent, environment._drawsPlaceholders {
            // Redacted (redacted/controls): an 11.5 pt square of white at 41/255 for the mark.
            let side = 11.5 * s
            let square = CGRect(x: ((box.midX - side / 2) * 2).rounded() / 2, y: ((box.midY - side / 2) * 2).rounded() / 2, width: side, height: side)
            list.append(.fillRect(square, RGBA(r: 255, g: 255, b: 255, a: PlatformMetrics.placeholderTintedInkAlpha)))
            return
        }
        var mark = Path()
        if view.isMixed {
            let inset = PlatformMetrics.checkboxMixedDashInset * s
            mark.move(to: CGPoint(x: box.minX + inset, y: box.midY))
            mark.addLine(to: CGPoint(x: box.maxX - inset, y: box.midY))
        } else {
            mark.move(to: CGPoint(x: box.minX + 4 * s, y: box.minY + 8.75 * s))
            mark.addLine(to: CGPoint(x: box.minX + 6.75 * s, y: box.minY + 11.5 * s))
            mark.addLine(to: CGPoint(x: box.minX + 11.75 * s, y: box.minY + 5 * s))
        }
        let width = (view.isMixed ? PlatformMetrics.checkboxMixedDashWidth : PlatformMetrics.checkMarkWidth) * s
        let style = StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round)
        let color = accent ? RGBA(r: 255, g: 255, b: 255, a: PlatformMetrics.checkboxAccentCheckAlpha)
            : environment._ink(enabled ? PlatformMetrics.checkMarkAlpha : PlatformMetrics.checkMarkDisabledAlpha)
        list.append(.strokePath(mark, style: style, color))
    }
}

/// The switch: a capsule track and a white capsule knob at the on or off end.
@MainActor
package final class SwitchNode: LeafNode<_SwitchControl> {
    override package func computeSizeThatFits(_ proposal: ProposedViewSize) -> CGSize {
        if environment.platformProfile.isIOS {
            // In a list row the toggle is its label's line (ios/form/basic: 24.5) and the switch
            // overflows it, centred; elsewhere the 66 × 30 frame. A switch with its label hidden
            // keeps its own frame in a row too (ios/labeled/form: 61 × 28 as a row's value).
            if environment._inListRow, !environment.labelsHidden { return CGSize(width: PlatformMetrics.switchFrameSize.width, height: environment._lineHeight) }
            return PlatformMetrics.switchFrameSize
        }
        return macSizes.track
    }

    /// macOS: the track and knob for the control size (the grouped form's small switch, too).
    private var macSizes: (track: CGSize, knob: CGSize, inset: CGFloat) {
        if view.small { return (PlatformMetrics.formGroupedSwitchSize, PlatformMetrics.formGroupedSwitchKnobSize, 1) }
        switch view.size {
        case .mini: return (PlatformMetrics.switchMiniSize, PlatformMetrics.switchMiniKnobSize, PlatformMetrics.switchMiniKnobInset)
        case .small: return (PlatformMetrics.switchSmallSize, PlatformMetrics.switchSmallKnobSize, PlatformMetrics.switchKnobInset)
        case .regular: return (PlatformMetrics.switchSize, PlatformMetrics.switchKnobSize, PlatformMetrics.switchKnobInset)
        case .large: return (PlatformMetrics.switchLargeSize, PlatformMetrics.switchLargeKnobSize, PlatformMetrics.switchKnobInset)
        case .extraLarge: return (PlatformMetrics.switchExtraLargeSize, PlatformMetrics.switchExtraLargeKnobSize, PlatformMetrics.switchExtraLargeKnobInset)
        }
    }

    override package func paintSelf(into list: inout DisplayList, context: PaintContext) {
        if environment.platformProfile.isIOS { paintIOS(into: &list, context: context); return }
        let track = absoluteBounds(context)
        let enabled = environment.isEnabled
        var fill = view.isOn ? PlatformMetrics.switchTrackOn : PlatformMetrics.switchTrackOff
        if !enabled { fill /= 2 }
        if view.isOn, enabled, runtime.windowIsActive == true {
            // An active window's switch: the tint (approximate, unverified).
            list.append(.fillRRect(track, cornerRadius: track.height / 2, (environment._tint ?? Color.accentColor).resolve(in: environment)))
        } else {
            list.append(.fillRRect(track, cornerRadius: track.height / 2, environment._ink(fill)))
        }
        let sizes = macSizes
        let inset = context.round(sizes.inset)
        let knobSize = sizes.knob
        // The on end is the trailing one: the right in a left-to-right layout, the left in a
        // right-to-left one (sw-rtl).
        let onEnd = view.isOn != (environment.layoutDirection == .rightToLeft)
        let knob = CGRect(x: onEnd ? track.maxX - inset - knobSize.width : track.minX + inset,
                          y: track.minY + inset, width: knobSize.width, height: knobSize.height)
        // The knob's soft shadow: two rings over the track (toggle/styles pixels).
        let spread = PlatformMetrics.switchKnobShadowRingSpread
        for ring in [2.0, 1.0] {
            let shadow = knob.insetBy(dx: -spread * ring, dy: -spread * ring).intersection(track)
            list.append(.fillRRect(shadow, cornerRadius: shadow.height / 2, RGBA(r: 0, g: 0, b: 0, a: PlatformMetrics.switchKnobShadowRingAlpha * (enabled ? 1 : 0.5))))
        }
        // A disabled switch keeps its knob's colour (button/disabled-inputs, dark/disabled-inputs).
        list.append(.fillRRect(knob, cornerRadius: knob.height / 2, environment._knob))
    }

    /// The iOS 26 switch (ios/toggle/basic): a green (on) or grey (off) capsule filling its frame
    /// with a white pill knob and its shadow; disabled, the track at half strength and the knob
    /// as it is (Docs/elements/iOS.md).
    private func paintIOS(into list: inout DisplayList, context: PaintContext) {
        let frame = absoluteBounds(context)
        let size = PlatformMetrics.switchSize
        // The capsule starts at the frame's leading edge and runs past its trailing one when it is
        // wider (ios/controls/settings: 68 wide on the 66 pt frame, 238 ... 306 in the 320 window;
        // ios/toggle/basic clips it at the window's edge). Right to left it starts at the same left
        // edge, which is then the row's (ios/dark/rtl-controls, iOS 27.2: 20 ... 83 on the frame at
        // 20 ... 81); only the knob changes ends.
        let frameWidth = PlatformMetrics.switchFrameSize.width
        let leading = frame.midX - frameWidth / 2
        // The capsule is centred on the node before either is put on the pixel grid: in a list
        // row the node is its label's 24.5 pt line and the 28 pt capsule around a line at 116.25
        // starts at 114.5 (ios/dark/form), not at the rounded line's 114.75.
        let top = context.round(context.origin.y + presentedFrame.height / 2 - size.height / 2)
        let track = CGRect(x: leading, y: top, width: size.width, height: size.height)
        let enabled = environment.isEnabled
        let dim = enabled ? 1.0 : 0.5
        // The off track is the fill grey (ios/toggle/basic: (118, 118, 124) at 41/255; dark,
        // ios/dark/controls: (118, 118, 128) at 82/255) and the on one the appearance's green.
        let dark = environment._isDark
        let off = dark ? PlatformMetrics.switchOffColorDark : PlatformMetrics.switchOffColor
        let onColor = environment._tint.map { $0.resolve(in: environment) } ?? (dark ? PlatformMetrics.switchOnColorDark : PlatformMetrics.switchOnColor)
        let fill = view.isOn ? onColor.multiplyingAlpha(by: dim) : off.multiplyingAlpha(by: dim)
        let inset = PlatformMetrics.switchKnobInset
        let knobSize = PlatformMetrics.switchKnobSize
        // The knob sits `inset` from the capsule's end on either side.
        let onTrailing = view.isOn != (environment.layoutDirection == .rightToLeft)
        let knobX = onTrailing ? track.maxX - inset - knobSize.width : track.minX + inset
        let knob = CGRect(x: knobX, y: track.midY - knobSize.height / 2, width: knobSize.width, height: knobSize.height)
        if enabled {
            list.append(.fillRRect(track, cornerRadius: track.height / 2, fill))
        } else {
            // Disabled, the whole switch is at half strength as one layer: the track stops at
            // the knob, which is white at half alpha over what lies behind the switch
            // (ios/controls/disabled-inputs, ios/dark/disabled-inputs: white at 128/255).
            var ring = Path(roundedRect: track, cornerRadius: track.height / 2)
            ring.addPath(Path(roundedRect: knob, cornerRadius: knob.height / 2))
            list.append(.fillPath(ring, fill, eoFill: true))
        }
        // No shadow under the knob on iOS 26 (ios/toggle/basic, ios/dark/controls: the track's
        // colour runs to the knob's edge on every side); a profile that sets the alpha draws one.
        if PlatformMetrics.switchKnobShadowAlpha > 0 {
            list.append(.fillRRect(knob.offsetBy(dx: 0, dy: 1).insetBy(dx: -0.5, dy: -0.5), cornerRadius: knob.height / 2 + 0.5,
                                   RGBA(r: 0, g: 0, b: 0, a: PlatformMetrics.switchKnobShadowAlpha * dim)))
        }
        list.append(.fillRRect(knob, cornerRadius: knob.height / 2, RGBA(r: 255, g: 255, b: 255, a: dim)))
    }
}
