/// Anchors: a geometry value (a rectangle, a point) captured in one view and read back in
/// another's coordinates through `GeometryProxy`'s subscript (`g[proxy.plotAreaFrame]`). The
/// anchor holds its value in the root view's coordinates; the subscript moves it into the
/// reader's.
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif

/// An opaque value derived from a view's geometry, resolved in another view's coordinate
/// space by `GeometryProxy`.
public struct Anchor<Value> {
    /// The value in the root view's coordinates.
    package let rootValue: Value
    /// The value taken through a transform (a rectangle becomes the box around the result).
    package let transform: @Sendable (Value, CGAffineTransform) -> Value
    /// What else the anchor resolves from, beyond its root value: for a turned or sheared
    /// rectangle, the root coordinates of its corners, since two such rectangles can share a
    /// bounding box and still read as different rectangles (#1373). Empty when the root value
    /// says it all. Equality and hashing include it.
    package let geometry: [Double]

    package init(rootValue: Value, geometry: [Double] = [], transform: @escaping @Sendable (Value, CGAffineTransform) -> Value) {
        self.rootValue = rootValue
        self.geometry = geometry
        self.transform = transform
    }

    /// The value in coordinates whose origin is at `origin` (in the root's).
    package func value(relativeTo origin: CGPoint) -> Value {
        transform(rootValue, CGAffineTransform(translationX: -origin.x, y: -origin.y))
    }

    /// The value in the coordinates that `toRoot` takes to the root's: a reader under a
    /// geometry effect reads an anchor in its own, scaled or turned, coordinates, as SwiftUI
    /// does (measured, position/anchor-forms).
    package func value(in toRoot: CGAffineTransform) -> Value {
        guard toRoot.a * toRoot.d - toRoot.b * toRoot.c != 0 else { return rootValue }
        return transform(rootValue, toRoot.inverted())
    }
}

extension Anchor where Value == CGRect {
    /// An anchor for a rectangle in the root view's coordinates.
    package init(rootRect: CGRect) {
        self.init(rootValue: rootRect) { rect, transform in rect.applying(transform) }
    }

    /// An anchor for a rectangle in a view's own coordinates, which `toRoot` takes to the
    /// root's. The rectangle keeps its orientation until it's read: a reader takes it through
    /// the whole source-to-reader transform at once, so a turn the two share cancels (#1323: the
    /// box around a 30 × 20 rectangle turned 45° is 35.4 square, and turning that box back
    /// doesn't give 30 × 20). The root value is that box.
    package init(localRect: CGRect, toRoot: CGAffineTransform) {
        let root = localRect.applying(toRoot)
        // A transform that turns or shears the rectangle loses its shape in the box, so the
        // corners it reaches tell anchors apart; a scale, flip or move keeps it a rectangle.
        var geometry: [Double] = []
        if toRoot.b != 0 || toRoot.c != 0 {
            let rect = localRect.standardized
            for corner in [CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.minY), CGPoint(x: rect.minX, y: rect.maxY)] {
                let point = corner.applying(toRoot)
                geometry += [Double(point.x), Double(point.y)]
            }
        }
        self.init(rootValue: root, geometry: geometry) { rect, transform in
            rect == root ? localRect.applying(toRoot.concatenating(transform)) : rect.applying(transform)
        }
    }
}

extension Anchor where Value == CGPoint {
    /// An anchor for a point in the root view's coordinates.
    package init(rootPoint: CGPoint) {
        self.init(rootValue: rootPoint) { point, transform in point.applying(transform) }
    }
}

extension Anchor: @unchecked Sendable where Value: Sendable {}

extension Anchor: Equatable where Value: Equatable {
    public static func == (lhs: Anchor, rhs: Anchor) -> Bool { lhs.rootValue == rhs.rootValue && lhs.geometry == rhs.geometry }
}

extension Anchor: Hashable where Value: Hashable {
    public func hash(into hasher: inout Hasher) {
        hasher.combine(rootValue)
        hasher.combine(geometry)
    }
}

extension GeometryProxy {
    /// The anchor's value in this container's coordinate space.
    public subscript<T>(anchor: Anchor<T>) -> T {
        anchor.value(in: _transformToRoot)
    }
}

// MARK: - Sources

extension Anchor {
    /// A type-erased geometry value that produces an anchored value: what `anchorPreference`
    /// captures from the view it modifies.
    public struct Source {
        /// The anchor for a view of the given size whose own coordinates the transform takes
        /// to the root's (its placers' origins and the geometry effects above it).
        package let make: @Sendable (CGSize, CGAffineTransform) -> Anchor<Value>

        package init(make: @escaping @Sendable (CGSize, CGAffineTransform) -> Anchor<Value>) { self.make = make }
    }
}

extension Anchor.Source: @unchecked Sendable {}

extension Anchor.Source {
    /// An optional anchor source: the anchor, or nil without one.
    public init<T>(_ anchor: Anchor<T>.Source?) where Value == T? {
        self.init { size, toRoot in
            guard let anchor else {
                return Anchor(rootValue: nil) { value, _ in value }
            }
            nonisolated(unsafe) let made = anchor.make(size, toRoot)
            return Anchor(rootValue: made.rootValue, geometry: made.geometry) { value, transform in value.map { made.transform($0, transform) } }
        }
    }
}

extension Anchor.Source where Value == CGRect {
    /// The view's bounds.
    public static var bounds: Anchor<CGRect>.Source { Anchor<CGRect>.Source { size, toRoot in Anchor(localRect: CGRect(origin: .zero, size: size), toRoot: toRoot) } }

    /// A rectangle in the view's own coordinates.
    public static func rect(_ r: CGRect) -> Anchor<CGRect>.Source {
        Anchor<CGRect>.Source { _, toRoot in Anchor(localRect: r, toRoot: toRoot) }
    }
}

extension Anchor.Source where Value == CGPoint {
    /// A point in the view's own coordinates.
    public static func point(_ p: CGPoint) -> Anchor<CGPoint>.Source {
        Anchor<CGPoint>.Source { _, toRoot in Anchor(rootPoint: p.applying(toRoot)) }
    }

    /// A point at a unit position in the view's bounds.
    public static func unitPoint(_ p: UnitPoint) -> Anchor<CGPoint>.Source {
        Anchor<CGPoint>.Source { size, toRoot in
            Anchor(rootPoint: CGPoint(x: size.width * p.x, y: size.height * p.y).applying(toRoot))
        }
    }

    public static var topLeading: Anchor<CGPoint>.Source { unitPoint(.topLeading) }
    public static var top: Anchor<CGPoint>.Source { unitPoint(.top) }
    public static var topTrailing: Anchor<CGPoint>.Source { unitPoint(.topTrailing) }
    public static var leading: Anchor<CGPoint>.Source { unitPoint(.leading) }
    public static var center: Anchor<CGPoint>.Source { unitPoint(.center) }
    public static var trailing: Anchor<CGPoint>.Source { unitPoint(.trailing) }
    public static var bottomLeading: Anchor<CGPoint>.Source { unitPoint(.bottomLeading) }
    public static var bottom: Anchor<CGPoint>.Source { unitPoint(.bottom) }
    public static var bottomTrailing: Anchor<CGPoint>.Source { unitPoint(.bottomTrailing) }
}
