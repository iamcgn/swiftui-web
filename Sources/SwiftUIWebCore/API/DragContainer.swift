// Drag containers (macOS 26, iOS 27): views marked `draggable(containerItemID:)` inside a
// `dragContainer` drag the payload the container builds from the dragged items' identifiers,
// all the selected items when the dragged one is selected (`dragContainerSelection`). A drop
// destination takes every item of such a drag. `dropConfiguration` picks a drop's operation and
// how many items it takes, and `onDropSessionUpdated` follows the drops below it.

/// A drag container around some views: its namespace, which identifiers it takes and the
/// transfer items it builds from them (empty to refuse the drag).
package struct _DragContainer: @unchecked Sendable {
    package let namespace: Namespace.ID?
    package let accepts: (AnyHashable) -> Bool
    package let makeItems: ([AnyHashable]) -> [_TransferItem]

    package func matches(_ id: AnyHashable, namespace: Namespace.ID?) -> Bool {
        (namespace == nil || namespace == self.namespace) && accepts(id)
    }
}

/// A drag container selection: the selected identifiers, of one type, in a namespace.
package struct _DragSelection: @unchecked Sendable {
    package let namespace: Namespace.ID?
    package let accepts: (AnyHashable) -> Bool
    package let ids: () -> [AnyHashable]

    package func matches(_ id: AnyHashable, namespace: Namespace.ID?) -> Bool {
        (namespace == nil || self.namespace == nil || namespace == self.namespace) && accepts(id)
    }
}

package struct _DragContainersKey: EnvironmentKey { package static let defaultValue: [_DragContainer] = [] }
package struct _DragSelectionsKey: EnvironmentKey { package static let defaultValue: [_DragSelection] = [] }
package struct _DropConfigurationKey: EnvironmentKey {
    package nonisolated(unsafe) static let defaultValue: ((DropSession) -> DropConfiguration)? = nil
}
package struct _DropSessionUpdatedKey: EnvironmentKey {
    package nonisolated(unsafe) static let defaultValue: ((DropSession) -> Void)? = nil
}

extension EnvironmentValues {
    /// The drag containers around a view, innermost last.
    package var _dragContainers: [_DragContainer] {
        get { self[_DragContainersKey.self] }
        set { self[_DragContainersKey.self] = newValue }
    }
    /// The drag container selections around a view, innermost last.
    package var _dragSelections: [_DragSelection] {
        get { self[_DragSelectionsKey.self] }
        set { self[_DragSelectionsKey.self] = newValue }
    }
    package var _dropConfiguration: ((DropSession) -> DropConfiguration)? {
        get { self[_DropConfigurationKey.self] }
        set { self[_DropConfigurationKey.self] = newValue }
    }
    package var _dropSessionUpdated: ((DropSession) -> Void)? {
        get { self[_DropSessionUpdatedKey.self] }
        set { self[_DropSessionUpdatedKey.self] = newValue }
    }
}

/// A view dragged as an item of its drag container, or, outside one, as its own payload.
public struct _ContainerDraggableModifier {
    /// The dragged item's identifier (nil drags nothing from a container).
    package let itemID: () -> AnyHashable?
    package let namespace: Namespace.ID?
    /// The payload outside a container (nil drags nothing there).
    package let fallback: (() -> _TransferItem?)?
}

extension _ContainerDraggableModifier: ViewModifier {
    public typealias Body = Never
    public static func _makeNode<Content: View>(_ context: _NodeContext<ModifiedContent<Content, Self>>) -> TypedNode<ModifiedContent<Content, Self>> {
        ContainerDraggableNode(context)
    }
}

@MainActor
package final class ContainerDraggableNode<Content: View>: UnaryLayoutModifierNode<Content, _ContainerDraggableModifier>, _DragSource {
    package func makeDragItem() -> _TransferItem? {
        if let id = modifier.itemID(), let container = environment._dragContainers.last(where: { $0.matches(id, namespace: modifier.namespace) }) {
            // The whole selection when the dragged item is in it, else the dragged item alone.
            var ids = [id]
            if let selection = environment._dragSelections.last(where: { $0.matches(id, namespace: modifier.namespace) }) {
                let selected = selection.ids()
                if selected.contains(id) { ids = selected }
            }
            let items = container.makeItems(ids)
            guard var first = items.first else { return nil }
            first.additional = Array(items.dropFirst())
            return first
        }
        return modifier.fallback?()
    }

    package var previewNode: ViewNode { self }

    override package var nodeDescription: String { "Draggable" }
}

extension View {
    /// A container of draggable views whose payload `payload` builds from the dragged items'
    /// identifiers (all the selected ones when the dragged item is selected); an empty payload
    /// refuses the drag.
    nonisolated public func dragContainer<Item, Data>(for itemType: Item.Type = Item.self, in namespace: Namespace.ID? = nil,
                                                      _ payload: @escaping (Array<Item.ID>) -> Data) -> some View
    where Item: Transferable, Item: Identifiable, Item == Data.Element, Data: Collection, Item.ID: Sendable {
        let container = _DragContainer(namespace: namespace, accepts: { $0.base is Item.ID }, makeItems: { ids in
            let typed = ids.compactMap { $0.base as? Item.ID }
            guard typed.count == ids.count else { return [] }
            return payload(typed).map { _TransferItem($0) }
        })
        return transformEnvironment(\._dragContainers) { $0.append(container) }
    }

    /// A container of draggable views whose items are identified by `itemID`.
    nonisolated public func dragContainer<ItemID, Item, Data>(for itemType: Item.Type = Item.self, itemID: KeyPath<Item, ItemID>,
                                                              in namespace: Namespace.ID? = nil,
                                                              _ payload: @escaping (Array<ItemID>) -> Data) -> some View
    where ItemID: Hashable, ItemID: Sendable, Item: Transferable, Item == Data.Element, Data: Collection {
        let container = _DragContainer(namespace: namespace, accepts: { $0.base is ItemID }, makeItems: { ids in
            let typed = ids.compactMap { $0.base as? ItemID }
            guard typed.count == ids.count else { return [] }
            return payload(typed).map { _TransferItem($0) }
        })
        return transformEnvironment(\._dragContainers) { $0.append(container) }
    }

    /// The selected item identifiers for the drag containers inside: dragging a selected item
    /// drags them all.
    nonisolated public func dragContainerSelection<ItemID>(_ selection: @autoclosure @escaping () -> Array<ItemID>,
                                                           containerNamespace: Namespace.ID? = nil) -> some View
    where ItemID: Hashable, ItemID: Sendable {
        let entry = _DragSelection(namespace: containerNamespace, accepts: { $0.base is ItemID }, ids: { selection().map { AnyHashable($0) } })
        return transformEnvironment(\._dragSelections) { $0.append(entry) }
    }

    /// Inside a drag container, makes this view the drag source of the item with this
    /// identifier; the container builds the payload when the drag starts.
    nonisolated public func draggable<ItemID>(containerItemID: ItemID, containerNamespace: Namespace.ID? = nil) -> some View
    where ItemID: Hashable, ItemID: Sendable {
        modifier(_ContainerDraggableModifier(itemID: { AnyHashable(containerItemID) }, namespace: containerNamespace, fallback: nil))
    }

    /// A drag source for the item `item` returns; inside a drag container, an item of it.
    nonisolated public func draggable<Item>(_ itemType: Item.Type = Item.self, containerNamespace: Namespace.ID? = nil,
                                            _ item: @escaping () -> Item?) -> some View
    where Item: Transferable, Item: Identifiable, Item.ID: Sendable {
        modifier(_ContainerDraggableModifier(itemID: { item().map { AnyHashable($0.id) } }, namespace: containerNamespace,
                                             fallback: { item().map { _TransferItem($0) } }))
    }

    /// A drag source for the item `payload` returns, identified by `id`.
    nonisolated public func draggable<Item, ItemID>(_ itemType: Item.Type = Item.self, id: KeyPath<Item, ItemID>, containerNamespace: Namespace.ID? = nil,
                                                    _ payload: @escaping () -> Item?) -> some View
    where Item: Transferable, ItemID: Hashable, ItemID: Sendable {
        modifier(_ContainerDraggableModifier(itemID: { payload().map { AnyHashable($0[keyPath: id]) } }, namespace: containerNamespace,
                                             fallback: { payload().map { _TransferItem($0) } }))
    }

    /// A drag source for `item`, identified by `id`.
    nonisolated public func draggable<Item, ItemID>(_ itemType: Item.Type = Item.self, id: KeyPath<Item, ItemID>, item: @autoclosure @escaping () -> Item?,
                                                    containerNamespace: Namespace.ID? = nil) -> some View
    where Item: Transferable, ItemID: Hashable, ItemID: Sendable {
        draggable(itemType, id: id, containerNamespace: containerNamespace, item)
    }

    /// A drag source for the identifiable `item`.
    nonisolated public func draggable<Item>(_ itemType: Item.Type = Item.self, item: @autoclosure @escaping () -> Item?,
                                            containerNamespace: Namespace.ID? = nil) -> some View
    where Item: Transferable, Item: Identifiable, Item.ID: Sendable {
        draggable(itemType, containerNamespace: containerNamespace, item)
    }

    /// Picks the operation of drops on the destinations inside, and how many items they take.
    nonisolated public func dropConfiguration(_ configuration: @escaping (DropSession) -> DropConfiguration) -> some View {
        environment(\._dropConfiguration, configuration)
    }

    /// Follows the drop sessions of the destinations inside: entering, active and exiting as a
    /// drag passes over one, then ended and the data transferred when it lands.
    nonisolated public func onDropSessionUpdated(_ onUpdate: @escaping (DropSession) -> Void) -> some View {
        environment(\._dropSessionUpdated, onUpdate)
    }
}
