// The iOS 27 reorder API: rows made `reorderable()` inside a `reorderContainer` move as a list's
// rows do, and the container hears each move as a `ReorderDifference`.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct ReorderContainerTests {
    struct Fruit: Identifiable, Hashable { var id: String { name }; let name: String }
    enum Shelf: Hashable, Sendable { case top, bottom }

    @Observable final class Model: @unchecked Sendable {
        var fruits = ["Apple", "Banana", "Cherry", "Date"].map(Fruit.init)
        var single: [ReorderDifference<String, ReorderableSingleCollectionIdentifier>] = []
        var shelved: [ReorderDifference<String, Shelf>] = []
        var enabled = true
    }

    private let size = CGSize(width: 320, height: 300)

    private func runtime<V: View>(_ view: V) -> Runtime {
        let runtime = Runtime()
        runtime.textEngine = MonospaceTextEngine()
        runtime.mount(view)
        runtime.layout(in: size)
        return runtime
    }

    /// A vertical drag from one row to below another (macOS lists move rows by dragging).
    private func drag(_ r: Runtime, from: String, toBelow: String) {
        let start = r.probeFrames[from]!, end = r.probeFrames[toBelow]!
        r.pointerDown(at: CGPoint(x: 100, y: start.midY))
        r.pointerMoved(to: CGPoint(x: 100, y: start.midY + 20))
        r.pointerMoved(to: CGPoint(x: 100, y: end.maxY + 4))
        r.pointerUp(at: CGPoint(x: 100, y: end.maxY + 4))
        r.layout(in: size)
    }

    struct Single: View {
        let model: Model
        var body: some View {
            List {
                ForEach(model.fruits) { fruit in Text(fruit.name)._probe(fruit.name) }
                    .reorderable()
            }
            .reorderContainer(for: Fruit.self, isEnabled: model.enabled) { model.single.append($0) }
        }
    }

    @Test func aMoveReachesTheContainerAsADifference() {
        let model = Model()
        let r = runtime(Single(model: model))
        drag(r, from: "Apple", toBelow: "Cherry")
        #expect(model.single == [ReorderDifference(sources: ["Apple"], destination: .init(position: .before("Date")))])
        // A move past the last row goes to the end.
        drag(r, from: "Banana", toBelow: "Date")
        #expect(model.single.last?.sources == ["Banana"] && model.single.last?.destination.position == .end)
        #expect(model.single.last?.destination.collectionID == ReorderableSingleCollectionIdentifier())
    }

    @Test func aDisabledContainerMovesNothing() {
        let model = Model()
        model.enabled = false
        let r = runtime(Single(model: model))
        drag(r, from: "Apple", toBelow: "Cherry")
        #expect(model.single.isEmpty)
    }

    struct Shelves: View {
        let model: Model
        var body: some View {
            List {
                Section("Top") {
                    ForEach(model.fruits.prefix(2)) { fruit in Text(fruit.name)._probe(fruit.name) }
                        .reorderable(collectionID: Shelf.top)
                }
                Section("Bottom") {
                    ForEach(model.fruits.suffix(2)) { fruit in Text(fruit.name)._probe(fruit.name) }
                        .reorderable(collectionID: Shelf.bottom)
                }
            }
            .reorderContainer(for: Fruit.self, in: Shelf.self) { model.shelved.append($0) }
        }
    }

    @Test func aMoveInACollectionNamesIt() {
        let model = Model()
        let r = runtime(Shelves(model: model))
        drag(r, from: "Cherry", toBelow: "Date")
        #expect(model.shelved == [ReorderDifference(sources: ["Cherry"], destination: .init(position: .end, collectionID: .bottom))])
    }

    @Test func theTypesReadAsTheDocumentationAppliesThem() {
        // The types build the way the documentation's apply functions read them.
        let difference = ReorderDifference<String, ReorderableSingleCollectionIdentifier>(
            sources: ["A", "B"], destination: .init(position: .before("C")))
        if case .before(let id) = difference.destination.position { #expect(id == "C") } else { Issue.record("not before") }
        #expect(Set([difference, difference]).count == 1)
        _ = Text("x").reorderContainer(for: Fruit.self, itemID: \.name) { _ in }
        _ = Text("x").reorderContainer(for: Fruit.self, itemID: \.name, in: Shelf.self) { _ in }
    }
}
#endif
