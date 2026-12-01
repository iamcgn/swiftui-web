// Reserved regions (iOS 27.1): the parts of a view that something else covers (a camera, the
// Dynamic Island, window controls) or splits (the fold of iPhone Duo), which a `GeometryProxy`
// lists by kind. A browser page has none of either: the browser keeps its own controls and any
// cutout outside the page, and a page never spans a fold, so the list is always empty, as on a
// device without them. Dime's tab bar asks for occlusions along the side edges and finds none.

/// A region within a view's coordinate space that another entity reserves.
public struct ReservedRegion: Hashable, Identifiable, Sendable, CustomStringConvertible, CustomDebugStringConvertible {
    /// An identifier that stays the same for a region from one query to the next.
    public struct ID: Hashable, Sendable, CustomStringConvertible, CustomDebugStringConvertible {
        let value: Int
        public var description: String { "ReservedRegion.ID(\(value))" }
        public var debugDescription: String { description }
    }

    /// A kind of reserved region.
    public struct Kind: Hashable, Sendable, CustomStringConvertible, CustomDebugStringConvertible {
        let name: String

        /// A region that covers part of the view, such as a camera, the Dynamic Island or
        /// window controls: place content outside it.
        public static var occlusion: Kind { Kind(name: "occlusion") }
        /// A region that splits the view into parts, such as a fold: keep each view on one side.
        public static var division: Kind { Kind(name: "division") }

        public var description: String { name }
        public var debugDescription: String { "ReservedRegion.Kind.\(name)" }
    }

    /// Options for querying reserved regions.
    @frozen
    public struct QueryOptions: OptionSet, Hashable, Sendable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }

        /// Includes regions that don't affect the view at the moment.
        public static var includeInactive: QueryOptions { QueryOptions(rawValue: 1 << 0) }
    }

    public let id: ID
    public let kind: Kind
    /// The region in the view's own coordinates, in points, margins included.
    public let frame: CGRect
    /// The space around the reserved area that keeps interactive content clear of it.
    public let margins: EdgeInsets
    /// Whether the region affects the view now.
    public let isActive: Bool

    public var description: String { "ReservedRegion(\(kind), frame: \(frame), active: \(isActive))" }
    public var debugDescription: String { description }
}

extension GeometryProxy {
    /// The reserved regions of `kind` that overlap the container view, in its coordinate space:
    /// active ones only unless `options` includes inactive ones, with frames mirrored for a
    /// right-to-left layout unless `layoutDirectionBehavior` is `.fixed`. A page has no camera,
    /// controls or fold over it, so there are none.
    public func reservedRegions(kind: ReservedRegion.Kind, options: ReservedRegion.QueryOptions = [],
                                layoutDirectionBehavior: LayoutDirectionBehavior = .mirrors) -> [ReservedRegion] {
        []
    }
}
