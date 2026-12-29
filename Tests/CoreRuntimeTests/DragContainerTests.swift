// Drag containers: views marked `draggable(containerItemID:)` drag the payload their container
// builds from the dragged identifiers (the whole selection when the dragged item is selected); a
// drop destination takes every item; `dropConfiguration` and `onDropSessionUpdated` around it.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct DragContainerTests {
    struct Fruit: Transferable, Identifiable {
        let name: String
        var id: String { name }
        static var transferRepresentation: some TransferRepresentation<Fruit> { ProxyRepresentation(exporting: \.name) }
    }

    final class Log {
        var dropped: [[String]] = []
        var sessions: [DropSession] = []
        var phases: [String] = []
        var updates: [DropSession] = []
    }

    struct Shelf: View {
        let log: Log
        var selection: [String] = []
        var acceptedItemCount: Int? = nil
        var refuse = false
        let fruits = ["Apple", "Banana", "Cherry"].map(Fruit.init)

        var body: some View {
            HStack(spacing: 40) {
                VStack(spacing: 10) {
                    ForEach(fruits) { fruit in
                        Color.red.frame(width: 40, height: 30).draggable(containerItemID: fruit.id)._probe(fruit.name)
                    }
                }
                .dragContainer(for: Fruit.self) { ids in refuse ? [] : fruits.filter { ids.contains($0.id) } }
                .dragContainerSelection(selection)
                // Outside the container: its own payload.
                Color.green.frame(width: 40, height: 30).draggable { Fruit(name: "Date") }._probe("Date")
                Color.blue.frame(width: 80, height: 80)
                    .dropDestination(for: Fruit.self) { items, session in
                        log.dropped.append(items.map(\.name))
                        log.sessions.append(session)
                    }
                    .dropConfiguration { _ in
                        var configuration = DropConfiguration(operation: .move)
                        configuration.acceptedItemCount = acceptedItemCount
                        return configuration
                    }
                    .onDropSessionUpdated { log.phases.append($0.phase.description); log.updates.append($0) }
                    ._probe("target")
            }
        }
    }

    private func drag(_ shelf: Shelf, from source: String) {
        let r = Runtime()
        r.mount(shelf)
        r.layout(in: CGSize(width: 320, height: 200))
        let start = r.probeFrames[source]!, target = r.probeFrames["target"]!
        r.pointerDown(at: CGPoint(x: start.midX, y: start.midY))
        r.pointerMoved(to: CGPoint(x: start.midX + 10, y: start.midY + 10))
        r.pointerMoved(to: CGPoint(x: target.minX + 30, y: target.minY + 20))
        r.pointerUp(at: CGPoint(x: target.minX + 30, y: target.minY + 20))
    }

    @Test func anUnselectedItemDragsAloneAndASelectedOneDragsTheSelection() {
        let log = Log()
        drag(Shelf(log: log, selection: ["Banana", "Cherry"]), from: "Apple")
        drag(Shelf(log: log, selection: ["Banana", "Cherry"]), from: "Banana")
        #expect(log.dropped == [["Apple"], ["Banana", "Cherry"]])
        // The session counts the items, knows their identifiers and ends with the configured move.
        #expect(log.sessions.last?.itemsCount == 2 && log.sessions.last?.phase == .ended(.move))
        #expect(log.sessions.last?.localSession?.draggedItemIDs(for: String.self) == ["Banana", "Cherry"])
    }

    @Test func aConfigurationLimitsTheItemsTaken() {
        let log = Log()
        drag(Shelf(log: log, selection: ["Apple", "Banana", "Cherry"], acceptedItemCount: 1), from: "Cherry")
        #expect(log.dropped == [["Apple"]])
    }

    @Test func anEmptyPayloadRefusesTheDrag() {
        let log = Log()
        drag(Shelf(log: log, refuse: true), from: "Apple")
        #expect(log.dropped.isEmpty)
    }

    @Test func aViewOutsideTheContainersItemsDragsItsOwnPayload() {
        let log = Log()
        drag(Shelf(log: log), from: "Date")
        #expect(log.dropped == [["Date"]])
    }

    @Test func theSessionUpdatesFollowTheDrop() {
        let log = Log()
        drag(Shelf(log: log), from: "Apple")
        #expect(log.phases.prefix(2) == ["entering", "active"])
        #expect(log.phases.contains("ended(move)") && log.phases.contains("dataTransferCompleted"))
        // The other draggable forms build.
        _ = Text("x").draggable(Fruit.self, id: \.name) { Fruit(name: "Fig") }
        _ = Text("x").draggable(Fruit.self, id: \.name, item: Fruit(name: "Fig"))
        _ = Text("x").draggable(item: Fruit(name: "Fig"), containerNamespace: nil)
        _ = Text("x").dragContainer(for: Fruit.self, itemID: \.name) { (names: [String]) in names.map(Fruit.init) }
    }

    /// #1198: while a drag is over the destination, its updates carry the point in the
    /// destination, how many items it holds and the dragged ids, and a move updates the point.
    @Test func theUpdatesCarryTheDragInProgress() {
        let log = Log()
        let r = Runtime()
        r.mount(Shelf(log: log, selection: ["Banana", "Cherry"]))
        r.layout(in: CGSize(width: 320, height: 200))
        let start = r.probeFrames["Banana"]!, target = r.probeFrames["target"]!
        r.pointerDown(at: CGPoint(x: start.midX, y: start.midY))
        r.pointerMoved(to: CGPoint(x: start.midX + 10, y: start.midY + 10))
        r.pointerMoved(to: CGPoint(x: target.minX + 30, y: target.minY + 20))
        r.pointerMoved(to: CGPoint(x: target.minX + 50, y: target.minY + 40))
        let entering = log.updates.first { $0.phase == .entering }
        #expect(entering?.location == CGPoint(x: 30, y: 20) && entering?.itemsCount == 2, "\(String(describing: entering))")
        #expect(entering?.localSession?.draggedItemIDs(for: String.self) == ["Banana", "Cherry"])
        #expect(log.updates.last?.phase == .active && log.updates.last?.location == CGPoint(x: 50, y: 40))
        r.pointerUp(at: CGPoint(x: target.minX + 50, y: target.minY + 40))
        #expect(log.dropped == [["Banana", "Cherry"]])
    }

    // MARK: The source's side: dragConfiguration and onDragSessionUpdated

    final class SourceLog {
        var phases: [String] = []
        var locations: [CGPoint] = []
        var ids: [[String]] = []
        var dropped: [String] = []
        var suggested: [DropOperation.Set] = []
    }

    struct Source: View {
        let log: SourceLog
        var allowMove = false
        var operation: DropOperation = .move
        var body: some View {
            HStack(spacing: 40) {
                Color.green.frame(width: 40, height: 30)
                    .draggable { Fruit(name: "Date") }
                    .dragConfiguration(DragConfiguration(allowMove: allowMove))
                    .onDragSessionUpdated { session in
                        log.phases.append(session.phase.description)
                        log.locations.append(session.location)
                        log.ids.append(session.draggedItemIDs(for: String.self))
                    }
                    ._probe("Date")
                Color.blue.frame(width: 80, height: 80)
                    .dropDestination(for: Fruit.self) { items, _ in log.dropped += items.map(\.name) }
                    .dropConfiguration { session in
                        log.suggested.append(session.suggestedOperations)
                        return DropConfiguration(operation: operation)
                    }
                    ._probe("target")
            }
        }
    }

    private func drag(_ view: Source, to destination: String? = "target") {
        let r = Runtime()
        r.mount(view)
        r.layout(in: CGSize(width: 320, height: 200))
        let start = r.probeFrames["Date"]!
        let end = destination.map { r.probeFrames[$0]! }.map { CGPoint(x: $0.minX + 30, y: $0.minY + 20) } ?? CGPoint(x: 300, y: 190)
        r.pointerDown(at: CGPoint(x: start.midX, y: start.midY))
        r.pointerMoved(to: CGPoint(x: start.midX + 10, y: start.midY))
        r.pointerMoved(to: end)
        r.pointerUp(at: end)
    }

    @Test func theSourceHearsItsDragFromLiftToDrop() {
        let log = SourceLog()
        drag(Source(log: log, allowMove: true))
        #expect(log.dropped == ["Date"])
        #expect(log.phases.first == "initial")
        #expect(log.phases.contains("active"))
        #expect(Array(log.phases.suffix(3)) == ["ending(move)", "ended(move)", "dataTransferCompleted"])
        #expect(log.locations.first == CGPoint(x: 20, y: 15), "in the source's own coordinates")
        #expect(log.ids.first == ["Date"])
        #expect(log.suggested == [[.copy, .move]])
    }

    @Test func aMoveTheSourceDoesNotAllowIsRefused() {
        let log = SourceLog()
        drag(Source(log: log, allowMove: false))
        #expect(log.dropped.isEmpty)
        #expect(Array(log.phases.suffix(2)) == ["ending(cancel)", "ended(cancel)"])
        // Copy is always allowed.
        let copies = SourceLog()
        drag(Source(log: copies, allowMove: false, operation: .copy))
        #expect(copies.dropped == ["Date"])
        #expect(copies.phases.last == "dataTransferCompleted")
    }

    /// #1209: a drag the host's system session carried out of the page ends as a copy when
    /// something took it, and as a cancel when nothing did.
    @Test func aDragTakenOutsideThePageEndsCopied() {
        for dropped in [true, false] {
            let log = SourceLog()
            let r = Runtime()
            r.mount(Source(log: log))
            r.layout(in: CGSize(width: 320, height: 200))
            let start = r.probeFrames["Date"]!
            r.pointerDown(at: CGPoint(x: start.midX, y: start.midY))
            // The browser's dragstart, before the scene's own threshold, lifts the item.
            _ = r.beginExternalDrag(at: CGPoint(x: start.midX + 1, y: start.midY))
            #expect(r.isDragging)
            r.externalDragExited()
            r.externalDragEnded(dropped: dropped)
            #expect(!r.isDragging)
            #expect(Array(log.phases.suffix(2)) == (dropped ? ["ending(copy)", "ended(copy)"] : ["ending(cancel)", "ended(cancel)"]), "\(dropped): \(log.phases)")
        }
    }

    @Test func aDragReleasedOverNothingEndsCancelled() {
        let log = SourceLog()
        drag(Source(log: log, allowMove: true), to: nil)
        #expect(log.dropped.isEmpty)
        #expect(Array(log.phases.suffix(2)) == ["ending(cancel)", "ended(cancel)"])
    }
}
#endif
