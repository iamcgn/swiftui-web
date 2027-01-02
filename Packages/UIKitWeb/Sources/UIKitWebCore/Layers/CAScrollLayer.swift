// CAScrollLayer (Docs/elements/UIKit/Animation.md, "Scroll layers"): a layer that shows part of
// its sublayers by moving its bounds' origin, with no scroll bars or touch handling of its own,
// as in Core Animation. Any layer inside one can ask it to bring a point or a rect into view
// (`scroll(_:)`, `scrollRectToVisible(_:)`), and `visibleRect` is what of a layer the nearest
// scroll layer above it shows. Modelled on Core Animation's documented behaviour, not measured.

/// The directions a scroll layer moves in.
public struct CAScrollLayerScrollMode: Hashable, Sendable, RawRepresentable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let none = CAScrollLayerScrollMode(rawValue: "none")
    public static let vertically = CAScrollLayerScrollMode(rawValue: "vertically")
    public static let horizontally = CAScrollLayerScrollMode(rawValue: "horizontally")
    public static let both = CAScrollLayerScrollMode(rawValue: "both")
}

/// A layer that scrolls its content by moving its bounds' origin.
open class CAScrollLayer: CALayer {
    /// The directions `scroll(to:)` moves in; the others keep their origin.
    open var scrollMode: CAScrollLayerScrollMode = .both

    public required init() { super.init() }

    public override init(layer: Any) { super.init(layer: layer) }

    override func copyLayerState(from other: CALayer) {
        super.copyLayerState(from: other)
        if let other = other as? CAScrollLayer { scrollMode = other.scrollMode }
    }

    /// Moves the bounds' origin to `point` along the directions the scroll mode allows.
    open func scroll(to point: CGPoint) {
        var origin = bounds.origin
        if scrollMode == .horizontally || scrollMode == .both { origin.x = point.x }
        if scrollMode == .vertically || scrollMode == .both { origin.y = point.y }
        guard origin != bounds.origin else { return }
        bounds.origin = origin
    }

    /// Scrolls the least that brings `rect` (in the layer's own coordinates) into view: its
    /// leading and top edges first when it is bigger than the bounds.
    open func scroll(to rect: CGRect) {
        func axis(_ min: CGFloat, _ max: CGFloat, _ start: CGFloat, _ length: CGFloat) -> CGFloat {
            if min < start || max - min > length { return min }
            if max > start + length { return max - length }
            return start
        }
        scroll(to: CGPoint(x: axis(rect.minX, rect.maxX, bounds.minX, bounds.width),
                           y: axis(rect.minY, rect.maxY, bounds.minY, bounds.height)))
    }
}

extension CALayer {
    /// The nearest scroll layer above this one (not the layer itself).
    private var enclosingScrollLayer: CAScrollLayer? {
        var layer = superlayer
        while let current = layer {
            if let scroll = current as? CAScrollLayer { return scroll }
            layer = current.superlayer
        }
        return nil
    }

    /// Asks the nearest scroll layer above to scroll so that `point`, in this layer's
    /// coordinates, is at its origin.
    public func scroll(_ point: CGPoint) {
        guard let scroll = enclosingScrollLayer else { return }
        scroll.scroll(to: scroll.convert(point, from: self))
    }

    /// Asks the nearest scroll layer above to scroll the least that brings `rect`, in this
    /// layer's coordinates, into view.
    public func scrollRectToVisible(_ rect: CGRect) {
        guard let scroll = enclosingScrollLayer else { return }
        scroll.scroll(to: scroll.convert(rect, from: self))
    }

    /// The part of the layer's bounds the nearest scroll layer above shows, in the layer's own
    /// coordinates (the whole bounds without one).
    public var visibleRect: CGRect {
        guard let scroll = enclosingScrollLayer else { return bounds }
        return bounds.intersection(convert(scroll.bounds, from: scroll))
    }
}
