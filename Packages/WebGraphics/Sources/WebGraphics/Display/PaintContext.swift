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
    /// A colour that replaces every text's (a list's selected row in a focused list paints
    /// its text white); nil for the texts' own.
    public var foregroundOverride: RGBA?
    /// Whether the node is drawn by SwiftUI's own renderer rather than the window's layers: a
    /// canvas's drawing, and the views inside a `drawingGroup`. That renderer blurs the shadow
    /// of a filled rectangle, rounded rectangle or circle, and of a circle's solid stroke, half
    /// as wide as it blurs anything else's and as the layers blur every shadow (measured,
    /// Docs/elements/Effects.md).
    public var rasterized = false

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
        child.foregroundOverride = foregroundOverride
        child.rasterized = rasterized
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
        for effect in PaintContext.layered(effects) { list.append(effect.begin(bounds: box, narrowShadow: narrow)) }
        list.commands += inner
        for _ in effects { list.append(.endGroup) }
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
    public func begin(bounds: CGRect, narrowShadow: Bool = false) -> DisplayCommand {
        switch self {
        case .opacity(let opacity): return .beginGroup(opacity: opacity)
        case .shadow(let color, let radius, let offset): return .beginShadow(color, radius: narrowShadow ? radius / 2 : radius, offset: offset)
        case .filter(let filter): return .beginFilter(filter, bounds: bounds)
        case .blend(let mode): return .beginBlend(mode, bounds: bounds)
        }
    }
}
