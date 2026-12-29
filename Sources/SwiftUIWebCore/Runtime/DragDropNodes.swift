// Drag sessions: a press on a draggable view that moves past the threshold lifts the payload
// (painted as a preview under the pointer), drop destinations under the pointer are targeted,
// and a release over a destination that accepts the payload delivers it. Hosts carry drags
// across the app boundary through the external entry points (sw-dragdrop-os).
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif

/// A node that can start a drag.
@MainActor
package protocol _DragSource: AnyObject {
    /// The dragged item (a multi-item drag's first, carrying the rest), or nil when nothing drags.
    func makeDragItem() -> _TransferItem?
    /// The node painted as the preview.
    var previewNode: ViewNode { get }
}

/// A node that can receive drops.
@MainActor
package protocol _DropTarget: AnyObject {
    func accepts(_ item: _TransferItem) -> Bool
    func setTargeted(_ targeted: Bool)
    /// The drag moved to `point` (the node's coordinates) while targeted: a list moves its
    /// insertion line. The default ignores it.
    func dragUpdated(_ item: _TransferItem, at point: CGPoint)
    func perform(_ item: _TransferItem, at point: CGPoint) -> Bool
}

extension _DropTarget {
    package func dragUpdated(_ item: _TransferItem, at point: CGPoint) {}
}

/// A drag in progress: the app's own (a source, a preview) or one from outside (an item of
/// the host's types, its data arriving with the drop).
package struct _ActiveDrag {
    package var item: _TransferItem
    package weak var source: ViewNode?
    package weak var previewNode: ViewNode?
    /// The pointer's offset within the preview when the drag started.
    package var grab: CGPoint
    package var location: CGPoint
    package weak var target: (ViewNode & _DropTarget)?
    /// Whether the host's system drag carries the session (its own pointer events stop).
    package var isSystemDrag = false
    /// The source's drag session (`onDragSessionUpdated`), for a drag from this app's views.
    package var sessionID = 0
    package var sessionUpdated: ((DragSession) -> Void)?

    /// Tells the source's `onDragSessionUpdated` of a phase.
    @MainActor package func report(_ phase: DragSession.Phase) {
        guard let sessionUpdated else { return }
        let origin = source?.frameInRoot.origin ?? .zero
        sessionUpdated(DragSession(id: DragSession.ID(rawValue: sessionID), draggedItemIndex: 0,
                                   location: CGPoint(x: location.x - origin.x, y: location.y - origin.y), phase: phase,
                                   itemIDs: item.allItems.compactMap { _identity(of: $0.value) }))
    }
}

@MainActor private var _dragSessionCount = 0

@MainActor
package final class DraggableNode<Content: View, Payload: Transferable, Preview: View>: UnaryLayoutModifierNode<Content, _DraggableModifier<Payload, Preview>>, _DragSource {
    private var preview: TypedNode<Preview>?

    package func makeDragItem() -> _TransferItem? { _TransferItem(modifier.payload()) }

    package var previewNode: ViewNode {
        if let make = modifier.preview {
            if preview == nil {
                preview = Preview._makeNode(_NodeContext(view: make(), parent: self, environment: environment))
            }
            let node = preview!
            let size = node.sizeThatFits(.unspecified)
            node.place(at: .zero, anchor: .topLeading, proposal: ProposedViewSize(size), by: self)
            return node
        }
        return self
    }

    override package var nodeDescription: String { "Draggable" }
}

/// The drops delivered so far, which number the drop sessions.
@MainActor private var _dropSessionCount = 0

/// The id of an identifiable dragged value.
private func _identity(of value: Any) -> AnyHashable? {
    guard let identifiable = value as? any Identifiable else { return nil }
    return _hashableID(identifiable)
}

private func _hashableID<V: Identifiable>(_ value: V) -> AnyHashable { AnyHashable(value.id) }

@MainActor
package final class DropDestinationNode<Content: View, T: Transferable>: UnaryLayoutModifierNode<Content, _DropDestinationModifier<T>>, _DropTarget {
    private var targeted = false
    /// The drag over the destination, as `onDropSessionUpdated` last saw it: entering waits
    /// for the first update, which brings the item and the point.
    private var hovering: (location: CGPoint, count: Int, local: DropSession.LocalSession?, suggested: DropOperation.Set)?
    private var entered = false

    package func accepts(_ item: _TransferItem) -> Bool { modifier.isEnabled && item.canLoad(as: T.self) }

    package func setTargeted(_ targeted: Bool) {
        guard targeted != self.targeted else { return }
        self.targeted = targeted
        modifier.isTargeted(targeted)
        // `onDropSessionUpdated` around the destination follows the drag in and out: in on its
        // first update over it (`dragUpdated`), out here with where it last was (#1198).
        if !targeted {
            if entered, let hovering { report(.exiting, hovering) }
            hovering = nil
        }
        entered = false
        runtime.requestLayout()
    }

    /// The drag moved over the destination: its location in the destination, how many of its
    /// items the destination takes and, for a drag from this app, its local session.
    package func dragUpdated(_ item: _TransferItem, at point: CGPoint) {
        guard targeted, environment._dropSessionUpdated != nil else { return }
        let count = Swift.max(1, item.allItems.filter { $0.canLoad(as: T.self) }.count)
        let local = item.isExternal ? nil : DropSession.LocalSession(itemIDs: item.allItems.compactMap { _identity(of: $0.value) })
        let now = (location: point, count: count, local: local, suggested: item.suggestedOperations)
        if !entered {
            entered = true
            hovering = now
            report(.entering, now)
            report(.active, now)
        } else if hovering?.location != point {
            hovering = now
            report(.active, now)
        }
    }

    private func report(_ phase: DropSession.Phase, _ state: (location: CGPoint, count: Int, local: DropSession.LocalSession?, suggested: DropOperation.Set)) {
        environment._dropSessionUpdated?(DropSession(id: DropSession.ID(rawValue: _dropSessionCount + 1), location: state.location, size: frame.size,
                                                     itemsCount: state.count, phase: phase, localSession: state.local, suggestedOperations: state.suggested))
    }

    package func perform(_ item: _TransferItem, at point: CGPoint) -> Bool {
        // Every item of a multi-item drag that loads as `T` (a drag container's payload).
        var values = item.allItems.compactMap { $0.load(as: T.self) }
        guard !values.isEmpty else { return false }
        if let sessionAction = modifier.sessionAction {
            // Each drop is a session of its own; a drag from this app's own views has a local
            // session (with the dragged values' ids when they are identifiable), one from outside none.
            _dropSessionCount += 1
            let id = DropSession.ID(rawValue: _dropSessionCount)
            let local = item.isExternal ? nil : DropSession.LocalSession(itemIDs: item.allItems.compactMap { _identity(of: $0.value) })
            // `dropConfiguration` around the destination picks the operation and how many items it takes.
            var operation = DropOperation.copy
            if let configure = environment._dropConfiguration {
                let configuration = configure(DropSession(id: id, location: point, size: frame.size, itemsCount: values.count, phase: .active,
                                                          localSession: local, suggestedOperations: item.suggestedOperations))
                operation = configuration.operation
                if let count = configuration.acceptedItemCount { values = Array(values.prefix(max(0, count))) }
            }
            guard operation != .cancel, operation != .forbidden else { return false }
            // An operation the source's dragConfiguration does not allow is refused (copy always is).
            if operation != .copy, let allowed = item.configuredOperations, !allowed.contains(operation.set) { return false }
            runtime.lastDropOperation = operation
            sessionAction(values, point, frame.size, id, local, operation)
            if let updated = environment._dropSessionUpdated {
                for phase in [DropSession.Phase.ended(operation), .dataTransferCompleted] {
                    updated(DropSession(id: id, location: point, size: frame.size, itemsCount: values.count, phase: phase,
                                        localSession: local, suggestedOperations: item.suggestedOperations))
                }
            }
            return true
        }
        return modifier.action(values, point)
    }

    override package var nodeDescription: String { "DropDestination" }
}

extension Runtime {
    /// Whether a drag is in progress (the runtime's own, or one of a hosted tree's).
    public var isDragging: Bool { dragSession != nil || draggingPlatformTree != nil }

    /// The drag source under `point`, if any (window coordinates).
    package func dragSource(at point: CGPoint) -> (ViewNode & _DragSource)? {
        for node in root.layoutChildren.reversed() {
            guard let local = node.hitTestPoint(fromParent: point) else { continue }
            if let hit = node.hitTest(local, where: { $0 is _DragSource }) { return hit as? (ViewNode & _DragSource) }
        }
        return nil
    }

    /// The drop target under `point` that accepts `item`, if any.
    package func dropTarget(at point: CGPoint, for item: _TransferItem) -> (ViewNode & _DropTarget)? {
        for node in root.layoutChildren.reversed() {
            guard let local = node.hitTestPoint(fromParent: point) else { continue }
            if let hit = node.hitTest(local, where: { ($0 as? _DropTarget)?.accepts(item) ?? false }) {
                return hit as? (ViewNode & _DropTarget)
            }
        }
        return nil
    }

    /// Lifts the payload of `source`, pressed at `start`, with the pointer now at `point`.
    package func beginDrag(from source: ViewNode & _DragSource, pressedAt start: CGPoint, at point: CGPoint) {
        // A drag container's payload can be empty: then nothing lifts.
        guard var item = source.makeDragItem() else { return }
        if let configuration = source.environment._dragConfiguration {
            item.configuredOperations = configuration.allowedWithinApp.union(.copy)
        }
        let preview = source.previewNode
        let origin = source.frameInRoot.origin
        let grab = preview === source ? CGPoint(x: start.x - origin.x, y: start.y - origin.y)
            : CGPoint(x: preview.frame.width / 2, y: preview.frame.height / 2)
        var session = _ActiveDrag(item: item, source: source, previewNode: preview, grab: grab, location: start, target: nil)
        if let updated = source.environment._dragSessionUpdated {
            _dragSessionCount += 1
            session.sessionID = _dragSessionCount
            session.sessionUpdated = updated
        }
        dragSession = session
        session.report(.initial)
        for node in simultaneousPressNodes { node.pressEnded(inside: false) }
        simultaneousPressNodes = []
        if let pressed = pressedNode {
            pressedNode = nil
            pressed.pressEnded(inside: false, at: .zero)
        }
        setPointerStyle(.grabActive)
        updateDrag(to: point)
    }

    package func updateDrag(to point: CGPoint) {
        guard var session = dragSession else { return }
        let moved = session.location != point
        session.location = point
        if moved { session.report(.active) }
        let target = dropTarget(at: point, for: session.item)
        if target !== session.target {
            session.target?.setTargeted(false)
            target?.setTargeted(true)
            session.target = target
        }
        if let target {
            let origin = target.frameInRoot.origin
            target.dragUpdated(session.item, at: CGPoint(x: point.x - origin.x, y: point.y - origin.y))
        }
        dragSession = session
        setNeedsDisplay()
    }

    /// Cancels the drag in flight: the target is released, nothing is delivered.
    package func cancelDrag() {
        guard let session = dragSession else { return }
        dragSession = nil
        setPointerStyle(nil)
        session.target?.setTargeted(false)
        session.report(.ending(.cancel))
        session.report(.ended(.cancel))
        requestLayout()
        setNeedsDisplay()
    }

    // MARK: Across the app boundary (sw-dragdrop-os)

    /// A drag source of the runtime's own, or one inside a hosted tree under the point
    /// (a UIKit view with a `UIDragInteraction`, uk-dragdrop).
    public func hasDragSource(at point: CGPoint) -> Bool {
        if dragSource(at: point) != nil { return true }
        if let (tree, local) = platformTree(at: point) { return tree.hasDragSource(at: local) }
        return false
    }

    /// The items of the drag in flight for the host's system drag: none for a drag from outside
    /// (the host already has it), none before a payload is lifted.
    public func externalDragItems() -> [ExternalDragItem] {
        if let session = dragSession { return session.item.isExternal ? [] : session.item.externalItems() }
        return draggingPlatformTree?.tree.externalDragItems() ?? []
    }

    /// The host's system drag is starting from the pressed source: the payload lifts now (a
    /// hosted tree's, when the press is inside one).
    public func beginExternalDrag(at point: CGPoint) -> [ExternalDragItem] {
        if dragSession == nil, let pending = pendingDrag {
            pendingDrag = nil
            beginDrag(from: pending.source, pressedAt: pending.start, at: point)
        }
        if dragSession == nil {
            if let dragging = draggingPlatformTree {
                return dragging.tree.beginExternalDrag(at: CGPoint(x: point.x - dragging.frame.minX, y: point.y - dragging.frame.minY))
            }
            if let (tree, local) = platformTree(at: point) { return tree.beginExternalDrag(at: local) }
        }
        guard var session = dragSession, !session.item.isExternal else { return [] }
        session.isSystemDrag = true
        dragSession = session
        return session.item.externalItems()
    }

    /// A system drag over `point`: the app's own session follows it; a drag from outside opens
    /// a session of its announced types (the data comes with the drop). Returns whether a
    /// destination is targeted. A hosted tree's own drag, or a drag from outside over a hosted
    /// tree with no destination of the runtime's, is the tree's.
    public func externalDragUpdated(types: [String], at point: CGPoint) -> Bool {
        if dragSession == nil, let dragging = draggingPlatformTree {
            return dragging.tree.externalDragUpdated(types: types, at: CGPoint(x: point.x - dragging.frame.minX, y: point.y - dragging.frame.minY))
        }
        if dragSession == nil || dragSession?.item.isExternal == true && dragSession?.item.external.map(\.type) != types {
            let items = types.map { ExternalDragItem(type: $0, text: UTType(_mime: $0).isText ? "" : nil, data: Data()) }
            dragSession = _ActiveDrag(item: _TransferItem(external: items), source: nil, previewNode: nil, grab: .zero, location: point, target: nil, isSystemDrag: true)
        }
        updateDrag(to: point)
        if dragSession?.target != nil { return true }
        if dragSession?.item.isExternal == true, let (tree, local) = platformTree(at: point) {
            return tree.externalDragUpdated(types: types, at: local)
        }
        return false
    }

    /// The system drag left the scene: the app's own drag keeps going (it may come back or
    /// drop elsewhere), one from outside is over.
    public func externalDragExited() {
        for entry in platformHosts { entry.node?.tree.externalDragExited() }
        guard let session = dragSession else { return }
        if session.item.isExternal {
            cancelDrag()
        } else {
            session.target?.setTargeted(false)
            var copy = session
            copy.target = nil
            dragSession = copy
            setNeedsDisplay()
        }
    }

    /// The system drag dropped: the app's own session ends at the point; one from outside is
    /// delivered with the items' data (to the hosted tree under the point when nothing of the
    /// runtime's takes it).
    @discardableResult
    public func externalDrop(items: [ExternalDragItem], at point: CGPoint) -> Bool {
        if dragSession == nil, let dragging = draggingPlatformTree {
            return dragging.tree.externalDrop(items: items, at: CGPoint(x: point.x - dragging.frame.minX, y: point.y - dragging.frame.minY))
        }
        guard var session = dragSession else {
            // A drop without any dragover (synthetic hosts): target and deliver in one go.
            dragSession = _ActiveDrag(item: _TransferItem(external: items), source: nil, previewNode: nil, grab: .zero, location: point, target: nil, isSystemDrag: true)
            updateDrag(to: point)
            if dragSession?.target == nil, let (tree, local) = platformTree(at: point) {
                cancelDrag()
                return tree.externalDrop(items: items, at: local)
            }
            return endDrag(at: point)
        }
        if session.item.isExternal {
            session.item = _TransferItem(external: items)
            dragSession = session
        }
        updateDrag(to: point)
        if dragSession?.target == nil, session.item.isExternal, let (tree, local) = platformTree(at: point) {
            cancelDrag()
            return tree.externalDrop(items: items, at: local)
        }
        return endDrag(at: point)
    }

    /// The host's system session for the app's drag ended elsewhere: the drag is over. Taken
    /// by another page or app, it copied, and the source hears so; otherwise it was cancelled
    /// (#1209).
    public func externalDragEnded(dropped: Bool) {
        for entry in platformHosts { entry.node?.tree.externalDragEnded(dropped: dropped) }
        guard let session = dragSession else { return }
        guard dropped, !session.item.isExternal else { cancelDrag(); return }
        dragSession = nil
        setPointerStyle(nil)
        session.target?.setTargeted(false)
        session.report(.ending(.copy))
        session.report(.ended(.copy))
        requestLayout()
        setNeedsDisplay()
    }

    /// The lifted preview painted at the origin of its own space, for the system's drag image.
    public func externalDragPreview() -> ExternalDragPreview? {
        if dragSession == nil, let dragging = draggingPlatformTree { return dragging.tree.externalDragPreview() }
        guard let session = dragSession, let preview = session.previewNode else { return nil }
        var list = DisplayList()
        let size = preview.frame.size
        list.append(.beginGroup(opacity: 0.8))
        preview.paint(into: &list, context: PaintContext(origin: .zero, scale: hostDisplayScale))
        list.append(.endGroup)
        return ExternalDragPreview(list: list, size: size, grab: session.grab)
    }

    /// Drops at `point`: the targeted destination gets the payload; returns whether it took it.
    @discardableResult
    package func endDrag(at point: CGPoint) -> Bool {
        guard let session = dragSession else { return false }
        dragSession = nil
        setPointerStyle(nil)
        var accepted = false
        lastDropOperation = nil
        var landed = session
        landed.location = point
        if let target = session.target {
            let origin = target.frameInRoot.origin
            accepted = target.perform(session.item, at: CGPoint(x: point.x - origin.x, y: point.y - origin.y))
            target.setTargeted(false)
        }
        // The source hears how the drag ended: the destination's operation, or cancel.
        let operation = accepted ? (lastDropOperation ?? .copy) : .cancel
        landed.report(.ending(operation))
        landed.report(.ended(operation))
        if accepted { landed.report(.dataTransferCompleted) }
        requestLayout()
        setNeedsDisplay()
        return accepted
    }

    /// Paints the dragged preview under the pointer, over everything else (the system draws
    /// its own image while it carries the drag).
    package func paintDragPreview(into list: inout DisplayList, context: PaintContext) {
        for entry in platformHosts {
            guard let node = entry.node, node.tree.isDragging else { continue }
            node.tree.paintDragPreview(into: &list, context: context.child(at: node.hostFrameInRoot))
        }
        guard let session = dragSession, !session.isSystemDrag, let preview = session.previewNode else { return }
        let frame = CGRect(x: session.location.x - session.grab.x, y: session.location.y - session.grab.y,
                           width: preview.frame.width, height: preview.frame.height)
        list.append(.beginGroup(opacity: 0.8))
        preview.paint(into: &list, context: context.child(at: frame))
        list.append(.endGroup)
    }
}
