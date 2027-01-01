/// State carried through one painting pass.
public struct PaintContext {
    /// Absolute origin (points) of the node being painted, unrounded.
    public var origin: CGPoint
    /// Pixels per point; frame edges are rounded to this grid.
    public let scale: CGFloat
    /// Absolute area a clipping scroll view can show, plus a margin: nodes whose frames lie
    /// outside it are not painted (`ViewNode.paintChildren`).
    public var visibleRect: CGRect?
    /// The exact area a clipping scroll view shows (`visibleRect` without its margin): host
    /// elements are shown through it.
    public var clipRect: CGRect?
    /// Effects the ancestors applied that SwiftUI distributes to every element (opacity, shadow,
    /// colour filters, blend modes): each painted leaf wraps its own drawing in these groups,
    /// outermost first, unless a compositing group collects the subtree into one.
    public var effects: [PendingEffect] = []
    /// Masks the ancestors applied under an effect that spreads (a shadow, a blur): each
    /// painted element is masked on its own, inside its effects, so every element of a masked
    /// stack casts its own shadow (measured, `effects/mask-effects`).
    public var elementMasks: [ElementMask] = []
    /// Clips the ancestors applied under an effect that spreads, likewise: each element is
    /// clipped on its own inside its effects (`clipShape` and `clipped` under a shadow).
    public var elementClips: [DisplayCommand] = []
    /// Whether an element has a mask or a clip of its own to draw inside.
    public var confinesElements: Bool { !elementMasks.isEmpty || !elementClips.isEmpty }
    /// Whether the node is drawn by SwiftUI's own renderer rather than the window's layers: a
    /// canvas's drawing, and the views inside a `drawingGroup`. That renderer blurs the shadow
    /// of a filled rectangle, rounded rectangle or circle, and of a circle's solid stroke, half
    /// as wide as it blurs anything else's and as the layers blur every shadow (measured,
    /// Docs/elements/Effects.md).
    public var rasterized = false
    /// A faded view's shadow is not drawn under the view itself: an iPhone's layers punch
    /// the view's own shape out of its shadow, so nothing of it shows through a view with
    /// an opacity (measured on iOS 27.2, `ios/drawing/shadow`: a grey at half opacity over
    /// its shadow reads 198 inside, the grey alone, where a Mac reads 177).
    public var punchesShadows = false
    /// How far the offsets around the node move what it paints (`offset` paints through a
    /// concat, not the origin): a host element the page places by its frame (a web view, a Metal
    /// view) moves with them.
    public var elementOffset: CGPoint = .zero

    public init(origin: CGPoint, scale: CGFloat) {
        self.origin = origin
        self.scale = scale
    }

    /// Rounds a value to the pixel grid.
    public func round(_ value: CGFloat) -> CGFloat {
        (value * scale).rounded(.toNearestOrAwayFromZero) / scale
    }

    /// The absolute, pixel-aligned rectangle for a frame relative to this context.
    public func absoluteRect(_ frame: CGRect) -> CGRect {
        let minX = round(origin.x + frame.minX), minY = round(origin.y + frame.minY)
        let maxX = round(origin.x + frame.maxX), maxY = round(origin.y + frame.maxY)
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    /// The context for a child placed at `frame` within this node.
    public func child(at frame: CGRect) -> PaintContext {
        var child = PaintContext(origin: CGPoint(x: origin.x + frame.minX, y: origin.y + frame.minY), scale: scale)
        child.visibleRect = visibleRect
        child.clipRect = clipRect
        child.effects = effects
        child.elementMasks = elementMasks
        child.elementClips = elementClips
        child.rasterized = rasterized
        child.punchesShadows = punchesShadows
        child.elementOffset = elementOffset
        return child
    }

    /// Wraps a leaf's or a group's drawing in the pending effects: the group commands opened
    /// over `bounds` before `body` runs and closed after it. Nothing is emitted when `body`
    /// draws nothing.
    /// `composite` says the drawing is a group's composite rather than one element's.
    public func withEffects(_ bounds: CGRect, into list: inout DisplayList, composite: Bool = false, _ body: (inout DisplayList) -> Void) {
        guard !effects.isEmpty || confinesElements else {
            body(&list)
            return
        }
        // The body paints first so the groups can cover what it paints outside `bounds` (a
        // stroke wider than its frame is filtered whole, as SwiftUI filters a view's rendering).
        let mark = list.commands.count
        body(&list)
        guard list.commands.count > mark else { return }
        let painted = list.paintedExtent(from: mark)
        let box = painted.isNull ? bounds : bounds.union(painted)
        var inner = Array(list.commands[mark...])
        list.commands.removeSubrange(mark...)

        // An element cut by a clip of its own is no longer the simple shape it was.
        let narrow = rasterized && !composite && !confinesElements && effects.contains { if case .shadow = $0 { return true } else { return false } }
            && PaintContext.drawsOneSimpleShape(inner)
        if !elementClips.isEmpty { inner = [.save] + elementClips + inner + [.restore] }
        for mask in elementMasks {
            inner = [.beginMask(bounds: mask.bounds)] + mask.commands + [.beginMasked] + inner + [.endGroup]
        }
        let stroke = narrow ? PaintContext.simpleStrokeWidth(inner) : nil
        let ordered = PaintContext.layered(effects)
        guard punchesShadows, ordered.contains(where: { if case .shadow = $0 { return true } else { return false } }) else {
            for effect in ordered { list.append(effect.begin(bounds: box, narrowShadow: narrow, strokeWidth: stroke)) }
            list.commands += inner
            for _ in effects { list.append(.endGroup) }
            return
        }
        // A punched shadow: the shadow's group with what casts it erased from it, as far as
        // that covers each pixel before it is faded, and then what casts it drawn over the hole.
        func wrapped(_ effects: ArraySlice<PendingEffect>) -> [DisplayCommand] {
            guard let effect = effects.first else { return inner }
            let rest = wrapped(effects.dropFirst())
            // Only a view faded directly inside its shadow is punched out (a second shadow
            // around that one is cast whole, `ios/drawing/shadow-faded` `twice`): an opaque
            // view covers its shadow anyway, and punching it would thin the shadow along its
            // soft edge (`ios/drawing/shadow-rings` reads 0.58 % as it is and 1.20 % punched).
            guard case .shadow = effect, case .opacity(let amount)? = effects.dropFirst().first, amount > 0 else {
                return [effect.begin(bounds: box, narrowShadow: narrow, strokeWidth: stroke)] + rest + [.endGroup]
            }
            let reach = box.insetBy(dx: -4096, dy: -4096)
            return [.beginGroup(opacity: 1), effect.begin(bounds: box, narrowShadow: narrow, strokeWidth: stroke)] + rest + [.endGroup,
                    .beginBlend(.destinationOut, bounds: reach), .beginFilter(.colorMatrix(PaintContext.unfaded(amount)), bounds: box)] + rest + [.endGroup, .endGroup, .endGroup]
                + rest
        }
        list.commands += wrapped(ordered[...])
    }

    /// The coverage a drawing had before it was faded to `amount`: its alpha over the amount.
    static func unfaded(_ amount: Double) -> ColorMatrix {
        ColorMatrix([1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1 / amount, 0])
    }

    /// The effects in the order their groups open. An opacity set outside a shadow fades the
    /// view and its shadow each on their own, as SwiftUI's layers do, so the shadow shows
    /// through the faded view (`effects/nested` `faded`): the opacity goes inside the shadow,
    /// which the faded view then casts. A `compositingGroup` between the two keeps them apart
    /// (its composite takes the opacity whole).
    static func layered(_ effects: [PendingEffect]) -> [PendingEffect] {
        var result = effects
        var index = result.count - 2
        while index >= 0 {
            if case .opacity = result[index] {
                var position = index
                while position + 1 < result.count, case .shadow = result[position + 1] {
                    result.swapAt(position, position + 1)
                    position += 1
                }
            }
            index -= 1
        }
        return result
    }
}

extension PaintContext {
    /// Whether `commands` draw one shape whose shadow SwiftUI's renderer blurs half as wide: a
    /// fill of a rectangle, a rounded rectangle or a circle, or a circle's solid stroke, under
    /// any transform or clip.
    /// The width of the stroke, when the one simple shape `commands` draw is a stroked circle.
    public static func simpleStrokeWidth(_ commands: [DisplayCommand]) -> CGFloat? {
        for command in commands {
            switch command {
            case .strokePath(_, let style, _), .strokeGradient(_, let style, _): return style.lineWidth
            default: continue
            }
        }
        return nil
    }

    /// How strong the renderer's shadow of a stroked circle is, of a blur of half the radius
    /// of the stroke's ring. Measured on macOS 27.0.1 (`effects/shadow-rings`: circles of 40
    /// stroked 2, 6 and 12 wide under a radius of 6, and 6 wide under 3 and 12; each profile
    /// is that blur times one factor, within 0.003): the factor goes by the stroke's width
    /// over the blur's sigma, 0.246 at 2/3, 0.347 at 1, 0.575 at 2, 0.86 at 4 (twice). The
    /// curve through them is a fit, not a derivation.
    public static func strokeShadowStrength(lineWidth: CGFloat, radius: CGFloat) -> Double {
        guard radius > 0, lineWidth > 0 else { return 1 }
        let x = Double(lineWidth) / (Double(radius) / 2)
        let over = max(0, x - 2)
        return 1 - _exp(-(0.426 * x + 0.065 * over * over))
    }

    public static func drawsOneSimpleShape(_ commands: [DisplayCommand]) -> Bool {
        var found = false
        for command in commands {
            switch command {
            case .save, .restore, .concat, .clipRect, .clipRRect, .clipPath:
                continue
            case .fillRect, .fillRRect:
                guard !found else { return false }
                found = true
            case .fillPath(let path, _, _), .fillGradient(let path, _, _):
                guard !found, path.isRoundedRectangle else { return false }
                found = true
            case .strokePath(let path, let style, _), .strokeGradient(let path, let style, _):
                guard !found, style.dash.isEmpty, path.isCircle else { return false }
                found = true
            default:
                return false
            }
        }
        return found
    }
}

/// A mask applied to each element on its own (see `PaintContext.elementMasks`): the mask's
/// drawing and the bounds it is drawn over.
public struct ElementMask: Equatable, Sendable {
    public var bounds: CGRect
    public var commands: [DisplayCommand]

    public init(bounds: CGRect, commands: [DisplayCommand]) {
        self.bounds = bounds
        self.commands = commands
    }
}

/// One distributed effect (see `PaintContext.effects`).
public enum PendingEffect: Equatable, Sendable {
    case opacity(Double)
    case shadow(RGBA, radius: CGFloat, offset: CGSize)
    case filter(DisplayFilter)
    case blend(BlendMode)

    /// The command that opens this effect's group over `bounds` (closed by `endGroup`).
    /// `narrowShadow` halves a shadow's blur (`PaintContext.rasterized`).
    /// `strokeWidth` is the width of the stroked circle a narrow shadow is cast by, whose
    /// shadow is fainter the thinner it is (`PaintContext.strokeShadowStrength`).
    public func begin(bounds: CGRect, narrowShadow: Bool = false, strokeWidth: CGFloat? = nil) -> DisplayCommand {
        switch self {
        case .opacity(let opacity): return .beginGroup(opacity: opacity)
        case .shadow(let color, let radius, let offset):
            if narrowShadow, let strokeWidth {
                return .beginShadow(color.multiplyingAlpha(by: PaintContext.strokeShadowStrength(lineWidth: strokeWidth, radius: radius)), radius: radius / 2, offset: offset)
            }
            return .beginShadow(color, radius: narrowShadow ? radius / 2 : radius, offset: offset)
        case .filter(let filter): return .beginFilter(filter, bounds: bounds)
        case .blend(let mode): return .beginBlend(mode, bounds: bounds)
        }
    }
}
