// Colour well node (Docs/elements/ColorPicker.md): 48 × 24, a 230-grey rounded rect (radius 11)
// with the colour in a concentric swatch inset 3 pt over a black/white diagonal ground, a 10 %
// inner stroke and a darker top edge; half opacity when disabled; the label's baseline 1.5 pt
// above the bottom. A press asks the host for its system colour chooser (the browser's colour
// input, NSColorPanel) and, without one, opens the preset panel as a popover below the well;
// while a chooser targets the well its frame is the focus blue (macOS 27). Dropped colours set it.
#if os(WASI)
import WebFoundation   // never full Foundation on wasm: it links ICU (decisions 0006, 0017)
#else
import Foundation
#endif

@MainActor
private var nextColorWellIdentifier = 9_900_000

@MainActor
package final class ColorWellNode: LeafNode<_ColorWellHost>, _Interactive, _DropTarget {
    private let identifier: Int
    private weak var panel: PresentationNode?
    private var pressed = false
    /// Whether a colour chooser (the host's or the preset popover) targets the well.
    private(set) var active = false
    private var targeted = false

    package var wellIdentifier: Int { identifier }

    override package init(_ context: _NodeContext<_ColorWellHost>) {
        nextColorWellIdentifier += 1
        identifier = nextColorWellIdentifier
        super.init(context)
    }

    /// The well's height at its control size (nil at regular, and on iOS, which has one size).
    private var sizedHeight: CGFloat? {
        environment.platformProfile.isIOS ? nil : environment.platformProfile.metrics.colorWellHeights[environment.controlSize]
    }

    override package func computeSizeThatFits(_ proposal: ProposedViewSize) -> CGSize {
        sizedHeight.map { CGSize(width: 2 * $0, height: $0) } ?? PlatformMetrics.colorWellSize
    }
    /// Rows of wells sit 8.15 apart and so does a checkbox row below one (`colorpicker/form` on
    /// macOS 27; 26.2 put the checkbox 6 below): the well asks 8.15 on every side.
    override package var layoutSpacing: ViewSpacing {
        var spacing = ViewSpacing.control(top: PlatformMetrics.controlSpacingBelow, bottom: PlatformMetrics.controlSpacingBelow,
                                          belowText: PlatformMetrics.controlSpacingBelow, aboveText: PlatformMetrics.controlSpacingBelow)
        // macOS 27 (colorpicker/form): a checkbox under the well keeps the well's 8.15, not
        // its own 6.
        if !PlatformMetrics.controlsKeepSixFromText {
            spacing[.fixed, .top] = PlatformMetrics.controlSpacingBelow
            spacing[.fixed, .bottom] = PlatformMetrics.controlSpacingBelow
        }
        return spacing
    }

    override package func dimensions(in proposal: ProposedViewSize) -> ViewDimensions {
        // Read at the regular size; the others keep its 1.5 above the well's bottom.
        let baseline = sizedHeight.map { $0 - PlatformMetrics.colorWellSize.height + PlatformMetrics.colorWellBaseline } ?? PlatformMetrics.colorWellBaseline
        return ViewDimensions(size: sizeThatFits(proposal), explicit: [VerticalAlignment.firstTextBaseline.key: baseline,
                                                                       VerticalAlignment.lastTextBaseline.key: baseline])
    }

    /// iOS's ring at radius 12.5 of the 28 pt well, every 30° counter-clockwise from the
    /// trailing side (ios/colorpicker/basic, iOS 27.2).
    private static let ringColors: [RGBA] = [
        RGBA(r: 232, g: 78, b: 77), RGBA(r: 232, g: 140, b: 74), RGBA(r: 232, g: 188, b: 74), RGBA(r: 228, g: 227, b: 71),
        RGBA(r: 168, g: 228, b: 74), RGBA(r: 120, g: 231, b: 92), RGBA(r: 70, g: 231, b: 139), RGBA(r: 73, g: 209, b: 199),
        RGBA(r: 85, g: 161, b: 232), RGBA(r: 115, g: 78, b: 232), RGBA(r: 163, g: 74, b: 217), RGBA(r: 202, g: 74, b: 164),
    ]

    /// iOS: a disc of the colour inside a rainbow ring, the same enabled or not.
    private func paintRing(in bounds: CGRect, into list: inout DisplayList) {
        let centre = CGPoint(x: bounds.midX, y: bounds.midY)
        let outer = min(bounds.width, bounds.height) / 2, inner = outer - PlatformMetrics.colorWellRingWidth
        let colors = Self.ringColors, steps = 72
        for step in 0..<steps {
            // Each sector overlaps the next a little so no seam shows between them.
            let from = Double(step) / Double(steps) * 2 * Double.pi, to = (Double(step) + 1.15) / Double(steps) * 2 * Double.pi
            let position = (Double(step) + 0.5) / Double(steps) * Double(colors.count)
            let lower = colors[Int(position) % colors.count], upper = colors[(Int(position) + 1) % colors.count]
            let t = position - position.rounded(.down)
            var sector = Path()
            // Screen coordinates: counter-clockwise on screen is a negative angle.
            sector.move(to: CGPoint(x: centre.x + outer * CGFloat(_cos(from)), y: centre.y - outer * CGFloat(_sin(from))))
            sector.addLine(to: CGPoint(x: centre.x + outer * CGFloat(_cos(to)), y: centre.y - outer * CGFloat(_sin(to))))
            sector.addLine(to: CGPoint(x: centre.x + inner * CGFloat(_cos(to)), y: centre.y - inner * CGFloat(_sin(to))))
            sector.addLine(to: CGPoint(x: centre.x + inner * CGFloat(_cos(from)), y: centre.y - inner * CGFloat(_sin(from))))
            sector.closeSubpath()
            list.append(.fillPath(sector, RGBA(red: lower.red + (upper.red - lower.red) * t, green: lower.green + (upper.green - lower.green) * t,
                                               blue: lower.blue + (upper.blue - lower.blue) * t, alpha: 1)))
        }
        let radius = inner - PlatformMetrics.colorWellRingGap
        list.append(.fillPath(Path(ellipseIn: CGRect(x: centre.x - radius, y: centre.y - radius, width: 2 * radius, height: 2 * radius)),
                              view.color.resolve(in: environment)))
    }

    override package func paintSelf(into list: inout DisplayList, context: PaintContext) {
        let bounds = absoluteBounds(context)
        if PlatformMetrics.colorWellIsRing {
            paintRing(in: bounds, into: &list)
            return
        }
        let opacity = environment.isEnabled ? 1 : PlatformMetrics.colorWellDisabledOpacity
        let radius = sizedHeight.map { $0 / 2 - 1 } ?? PlatformMetrics.colorWellCornerRadius
        let well = Path(roundedRect: bounds, cornerRadius: radius, style: .continuous)
        if active || targeted {
            list.append(.fillPath(well, PlatformMetrics.colorWellActiveColor.resolve(in: environment).multiplyingAlpha(by: opacity)))
        } else {
            list.append(.fillPath(well, environment._ink(PlatformMetrics.colorWellAlpha * opacity)))   // white at 25/255 in the dark appearance (dark/chrome)
        }
        let inset = PlatformMetrics.colorWellSwatchInset
        Self.paintSwatch(in: bounds.insetBy(dx: inset, dy: inset), cornerRadius: radius - inset,
                         color: view.color.resolve(in: environment), opacity: opacity, into: &list)
    }

    /// The swatch: white and a black upper-left triangle (split by the diagonal through the
    /// centre at slope −½) under the colour, then the inner stroke and the top shade.
    package static func paintSwatch(in rect: CGRect, cornerRadius: CGFloat, color: RGBA, opacity: Double, into list: inout DisplayList) {
        let swatch = Path(roundedRect: rect, cornerRadius: cornerRadius, style: .continuous)
        list.withSavedState { list in
            list.append(.clipPath(swatch))
            // A disabled well shows an opaque colour alone, at the well's strength
            // (colorpicker/basic `disabled`: red at 134/255 with nothing under it).
            let checker = opacity >= 1 || color.alpha < 1
            if checker { list.append(.fillRect(rect, RGBA(red: 1, green: 1, blue: 1, alpha: opacity))) }
            var triangle = Path()
            let rise = rect.width / 4
            triangle.move(to: CGPoint(x: rect.minX, y: rect.midY + rise))
            triangle.addLine(to: CGPoint(x: rect.maxX, y: rect.midY - rise))
            triangle.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            triangle.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
            triangle.closeSubpath()
            if checker { list.append(.fillPath(triangle, RGBA(red: 0, green: 0, blue: 0, alpha: opacity))) }
            list.append(.fillPath(swatch, RGBA(red: color.red, green: color.green, blue: color.blue, alpha: color.alpha * opacity)))
            list.append(.fillRect(CGRect(x: rect.minX + 1, y: rect.minY, width: rect.width - 2, height: 0.5),
                                  RGBA(red: 0, green: 0, blue: 0, alpha: PlatformMetrics.colorWellTopShadeAlpha * opacity)))
        }
        let stroke = Path(roundedRect: rect.insetBy(dx: 0.25, dy: 0.25), cornerRadius: cornerRadius - 0.25, style: .continuous)
        list.append(.strokePath(stroke, style: StrokeStyle(lineWidth: 0.5), RGBA(red: 0, green: 0, blue: 0, alpha: PlatformMetrics.colorWellStrokeAlpha * opacity)))
    }

    // MARK: Interaction

    package func pressBegan() { pressed = true }

    /// A press (or Space / Return on the focused well) opens a chooser: the host's when it has
    /// one, else the preset popover. A press while the popover is open closes it.
    package func pressEnded(inside: Bool) {
        pressed = false
        guard inside, environment.isEnabled else { return }
        if let panel {
            panel.dismiss()
            self.panel = nil
            return
        }
        let request = ColorPanelRequest(identifier: identifier, color: view.color.resolve(in: environment), supportsOpacity: view.supportsOpacity, anchor: frameInRoot)
        if runtime.colorPanelHandler?(request) == true {
            active = true
            runtime.setNeedsDisplay()
            return
        }
        let selection = view.selection, supportsOpacity = view.supportsOpacity
        weak let weakSelf = self
        let content = _ColorPanel(selection: selection, supportsOpacity: supportsOpacity) { weakSelf?.panel?.dismiss(); weakSelf?.panel = nil }
        panel = runtime.present(kind: .popover(arrowEdge: .top, anchor: .rect(.bounds)), view: AnyView(content), environment: environment, anchor: self) {
            weakSelf?.panel = nil
            weakSelf?.panelDidClose()
        }
        active = true
        runtime.setNeedsDisplay()
    }

    /// The host's chooser picked: the binding follows (the alpha stays 1 without opacity support).
    package func panelDidPick(_ color: RGBA) {
        let alpha = view.supportsOpacity ? Double(color.alpha) : 1
        view.selection.binding.wrappedValue = Color(red: Double(color.red), green: Double(color.green), blue: Double(color.blue), opacity: alpha)
        runtime.setNeedsDisplay()
    }

    package func panelDidClose() {
        guard active else { return }
        active = false
        runtime.setNeedsDisplay()
    }

    // MARK: Drops

    /// A dragged `Color` (or anything exporting one) lands in the well as its selection.
    package func accepts(_ item: _TransferItem) -> Bool { environment.isEnabled && item.load(as: Color.self) != nil }

    package func setTargeted(_ targeted: Bool) {
        guard targeted != self.targeted else { return }
        self.targeted = targeted
        runtime.setNeedsDisplay()
    }

    package func perform(_ item: _TransferItem, at point: CGPoint) -> Bool {
        guard let color = item.load(as: Color.self) else { return false }
        let dropped = color.resolve(in: environment)
        view.selection.binding.wrappedValue = view.supportsOpacity ? color : Color(red: Double(dropped.red), green: Double(dropped.green), blue: Double(dropped.blue))
        runtime.setNeedsDisplay()
        return true
    }

    package var semantics: SemanticsNode {
        var node = SemanticsNode(role: .button, label: view.title.map { "\($0), color" } ?? "Color", frame: frameInRoot, identifier: identifier)
        node.value = _ColorSwatch.name(of: view.color)
        return node
    }
}

/// A panel swatch painted like the well's.
@MainActor
package final class ColorSwatchNode: LeafNode<_ColorSwatchHost> {
    override package func computeSizeThatFits(_ proposal: ProposedViewSize) -> CGSize {
        CGSize(width: proposal.width ?? PlatformMetrics.colorPanelSwatchSize, height: proposal.height ?? PlatformMetrics.colorPanelSwatchSize)
    }

    override package func paintSelf(into list: inout DisplayList, context: PaintContext) {
        ColorWellNode.paintSwatch(in: absoluteBounds(context), cornerRadius: 4, color: view.color.resolve(in: environment), opacity: 1, into: &list)
    }
}
