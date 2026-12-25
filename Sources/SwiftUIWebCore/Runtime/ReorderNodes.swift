// Reordering rows outside a List: a press on a row of a `reorderable()` ForEach inside an
// enabled `reorderContainer` that travels 4 pt (after a half-second hold for a touch, which
// otherwise scrolls) becomes a reorder, and the release drops the row before the row whose
// middle is past the pointer along the stack's axis; the container hears the move as a
// difference. The lifted row and the gap the others open are not drawn yet: their look is to
// be measured on a Mac. A List reorders its own rows (Runtime/ListNodes.swift).

/// A press that may become a reorder.
package struct _ReorderDrag {
    package weak var source: (ViewNode & _ReorderSource)?
    package let from: Int
    package let start: CGPoint
    package let startTime: Double
    package let touch: Bool
    package var active = false
}

/// A ForEach whose rows can be reordered by dragging outside a List.
@MainActor
package protocol _ReorderSource: AnyObject {
    /// The index of the row whose subtree holds `node` (a direct child of this node), when the
    /// rows can be reordered here.
    func reorderIndex(of node: ViewNode) -> Int?
    /// The offset a row released at `point` (window coordinates) goes to, in `onMove`'s terms.
    func reorderDestination(at point: CGPoint) -> Int
    func performReorder(from: Int, to destination: Int)
}

extension Runtime {
    /// The reorderable row under `point`, if a reorderable ForEach outside a List holds it.
    package func reorderSource(at point: CGPoint) -> (source: ViewNode & _ReorderSource, index: Int)? {
        var deepest: ViewNode?
        for node in root.layoutChildren.reversed() {
            let local = CGPoint(x: point.x - node.frame.minX, y: point.y - node.frame.minY)
            if let hit = node.hitTest(local, where: { _ in true }) { deepest = hit; break }
        }
        var child = deepest
        var current = deepest?.parent
        while let node = current, let below = child {
            if let source = node as? (ViewNode & _ReorderSource), let index = source.reorderIndex(of: below) { return (source, index) }
            child = node
            current = node.parent
        }
        return nil
    }

    /// Moves a press that may be a reorder; true when the reorder has the pointer.
    package func continueReorder(to point: CGPoint, time: Double) -> Bool {
        guard var drag = reorderDrag else { return false }
        if !drag.active {
            let travel = abs(point.x - drag.start.x) + abs(point.y - drag.start.y)
            guard travel >= 4 else { return false }
            // A touch that moves before its hold is a scroll, not a reorder.
            guard !drag.touch || time - drag.startTime >= 0.5 else { reorderDrag = nil; return false }
            drag.active = true
            reorderDrag = drag
            pan = nil
            for node in simultaneousPressNodes { node.pressEnded(inside: false) }
            simultaneousPressNodes = []
            if let pressed = pressedNode {
                pressedNode = nil
                pressed.pressEnded(inside: false, at: .zero)
            }
        }
        return true
    }

    /// Ends a reorder at `point`; true when one was under way.
    package func endReorder(at point: CGPoint) -> Bool {
        guard let drag = reorderDrag else { return false }
        reorderDrag = nil
        guard drag.active, let source = drag.source else { return false }
        source.performReorder(from: drag.from, to: source.reorderDestination(at: point))
        return true
    }
}
