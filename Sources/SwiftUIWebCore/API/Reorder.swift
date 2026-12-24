// The iOS 27 reorder API: `reorderable()` rows inside a `reorderContainer` that hears each move
// as a `ReorderDifference` (the moved items' identifiers, and the item they go before or the
// end of a collection). In a List the rows move as `onMove` moves them (a drag on macOS, edit
// mode's handles on iOS); in other containers a drag on a row moves it (Runtime/ReorderNodes.swift),
// without the lift and gap, whose look is still to be measured.

/// The empty identifier of a container's one collection (`reorderable()`).
public struct ReorderableSingleCollectionIdentifier: Hashable, Sendable {
    public init() {}
}

/// What a reorder did: the identifiers of the items moved, in the order they were picked, and
/// where they go.
public struct ReorderDifference<ItemID, CollectionID> {
    /// The identifiers of the items to move.
    public var sources: [ItemID]
    /// Where the items go.
    public var destination: Destination

    package init(sources: [ItemID], destination: Destination) {
        self.sources = sources
        self.destination = destination
    }

    /// Where a reorder puts its items: a position in a collection.
    public struct Destination {
        /// The collection the items go into.
        public var collectionID: CollectionID
        /// Where in it they go.
        public var position: Position

        /// A position in a container's one collection.
        public init(position: Position) where CollectionID == ReorderableSingleCollectionIdentifier {
            self.init(position: position, collectionID: ReorderableSingleCollectionIdentifier())
        }

        public init(position: Position, collectionID: CollectionID) {
            self.collectionID = collectionID
            self.position = position
        }

        /// A position in a collection.
        public enum Position {
            /// Before the item with this identifier: the moved items take its index.
            case before(ItemID)
            /// After the collection's last item.
            case end
        }
    }
}

extension ReorderDifference: Equatable where ItemID: Equatable, CollectionID: Equatable {}
extension ReorderDifference: Hashable where ItemID: Hashable, CollectionID: Hashable {}
extension ReorderDifference: Sendable where ItemID: Sendable, CollectionID: Sendable {}
extension ReorderDifference.Destination: Equatable where ItemID: Equatable, CollectionID: Equatable {}
extension ReorderDifference.Destination: Hashable where ItemID: Hashable, CollectionID: Hashable {}
extension ReorderDifference.Destination: Sendable where ItemID: Sendable, CollectionID: Sendable {}
extension ReorderDifference.Destination.Position: Equatable where ItemID: Equatable {}
extension ReorderDifference.Destination.Position: Hashable where ItemID: Hashable {}
extension ReorderDifference.Destination.Position: Sendable where ItemID: Sendable {}

/// The reorder container around some rows: whether it reorders, and its move, type-erased (the
/// rows' identifiers, the identifier they go before or nil for the end, and their collection).
package struct _ReorderContainer: @unchecked Sendable {
    package let isEnabled: Bool
    package let move: ([AnyHashable], AnyHashable?, AnyHashable) -> Void

    /// A container whose move hears differences over `ItemID` and `CollectionID`; a move whose
    /// identifiers are of other types (a `ForEach` identified another way) is dropped.
    package init<ItemID, CollectionID>(isEnabled: Bool, itemID: ItemID.Type, collectionID: CollectionID.Type,
                                       move: @escaping (ReorderDifference<ItemID, CollectionID>) -> Void) {
        self.isEnabled = isEnabled
        self.move = { sources, before, collection in
            guard let collectionID = collection.base as? CollectionID else { return }
            let ids = sources.compactMap { $0.base as? ItemID }
            guard ids.count == sources.count else { return }
            let position: ReorderDifference<ItemID, CollectionID>.Destination.Position
            if let before {
                guard let id = before.base as? ItemID else { return }
                position = .before(id)
            } else {
                position = .end
            }
            move(ReorderDifference(sources: ids, destination: .init(position: position, collectionID: collectionID)))
        }
    }
}

package struct _ReorderContainerKey: EnvironmentKey {
    package static let defaultValue: _ReorderContainer? = nil
}

extension EnvironmentValues {
    package var _reorderContainer: _ReorderContainer? {
        get { self[_ReorderContainerKey.self] }
        set { self[_ReorderContainerKey.self] = newValue }
    }
}

extension View {
    /// A container of one collection of reorderable items: `move` hears each finished reorder.
    nonisolated public func reorderContainer<Item: Identifiable>(for item: Item.Type, isEnabled: Bool = true,
                                                                 move: @escaping (ReorderDifference<Item.ID, ReorderableSingleCollectionIdentifier>) -> ()) -> some View
    where Item.ID: Sendable {
        environment(\._reorderContainer, _ReorderContainer(isEnabled: isEnabled, itemID: Item.ID.self,
                                                           collectionID: ReorderableSingleCollectionIdentifier.self, move: move))
    }

    /// A container of several collections, each `reorderable(collectionID:)`: a move's
    /// destination names its collection.
    nonisolated public func reorderContainer<Item: Identifiable, CollectionID: Hashable & Sendable>(for item: Item.Type, in collectionID: CollectionID.Type,
                                                                                                    isEnabled: Bool = true,
                                                                                                    move: @escaping (ReorderDifference<Item.ID, CollectionID>) -> ()) -> some View
    where Item.ID: Sendable {
        environment(\._reorderContainer, _ReorderContainer(isEnabled: isEnabled, itemID: Item.ID.self, collectionID: CollectionID.self, move: move))
    }

    /// A container of one collection whose items are identified by `itemID` (the rows'
    /// `ForEach` is identified by the same key path).
    nonisolated public func reorderContainer<Item, ItemID: Hashable & Sendable>(for item: Item.Type, itemID: KeyPath<Item, ItemID>, isEnabled: Bool = true,
                                                                                move: @escaping (ReorderDifference<ItemID, ReorderableSingleCollectionIdentifier>) -> ()) -> some View {
        environment(\._reorderContainer, _ReorderContainer(isEnabled: isEnabled, itemID: ItemID.self,
                                                           collectionID: ReorderableSingleCollectionIdentifier.self, move: move))
    }

    /// A container of several collections whose items are identified by `itemID`.
    nonisolated public func reorderContainer<Item, ItemID: Hashable & Sendable, CollectionID: Hashable & Sendable>(
        for item: Item.Type, itemID: KeyPath<Item, ItemID>, in collectionID: CollectionID.Type, isEnabled: Bool = true,
        move: @escaping (ReorderDifference<ItemID, CollectionID>) -> ()) -> some View {
        environment(\._reorderContainer, _ReorderContainer(isEnabled: isEnabled, itemID: ItemID.self, collectionID: CollectionID.self, move: move))
    }
}

extension DropSession {
    /// Where a reorder in the drop destination's container puts the dropped items. The
    /// containers here place no drops from outside them, so it is nil, as SwiftUI's is when the
    /// drag never touched an item; the drop should still be accepted (append the items).
    public func reorderDestination<Item: Identifiable, CollectionID>(for item: Item.Type,
                                                                     in collectionID: CollectionID.Type = ReorderableSingleCollectionIdentifier.self)
    -> ReorderDifference<Item.ID, CollectionID>.Destination? { nil }

    /// The same, with the items identified by `itemID`.
    public func reorderDestination<Item, ItemID, CollectionID>(for item: Item.Type, itemID: KeyPath<Item, ItemID>,
                                                               in collectionID: CollectionID.Type = ReorderableSingleCollectionIdentifier.self)
    -> ReorderDifference<ItemID, CollectionID>.Destination? { nil }
}
