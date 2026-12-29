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
        var tapped: [String] = []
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

    /// #1199: a row dragged onto another collection's rows moves there, in that collection.
    @Test func aMoveIntoAnotherCollectionNamesThatOne() {
        let model = Model()
        let r = runtime(Shelves(model: model))
        let start = r.probeFrames["Apple"]!, cherry = r.probeFrames["Cherry"]!
        r.pointerDown(at: CGPoint(x: 100, y: start.midY))
        r.pointerMoved(to: CGPoint(x: 100, y: start.midY + 20))
        r.pointerMoved(to: CGPoint(x: 100, y: cherry.minY + 2))
        r.pointerUp(at: CGPoint(x: 100, y: cherry.minY + 2))
        r.layout(in: size)
        #expect(model.shelved == [ReorderDifference(sources: ["Apple"], destination: .init(position: .before("Cherry"), collectionID: .bottom))], "\(model.shelved)")
    }

    struct Tiles: View {
        let model: Model
        var body: some View {
            LazyVGrid(columns: [GridItem(.fixed(80), spacing: 0), GridItem(.fixed(80), spacing: 0)], spacing: 0) {
                ForEach(model.fruits) { fruit in Color.red.frame(width: 80, height: 40)._probe(fruit.name) }
                    .reorderable()
            }
            .reorderContainer(for: Fruit.self) { model.single.append($0) }
        }
    }

    /// #1212: in a grid, the drop's column counts too: the leading halves of two tiles of one
    /// row are two places.
    @Test func aGridReorderReadsBothCoordinates() {
        func drop(_ name: String, atLeadingOf target: String) -> ReorderDifference<String, ReorderableSingleCollectionIdentifier>? {
            let model = Model()
            let r = runtime(Tiles(model: model))
            let start = r.probeFrames[name]!, end = r.probeFrames[target]!
            r.pointerDown(at: CGPoint(x: start.midX, y: start.midY), time: 10)
            r.pointerMoved(to: CGPoint(x: start.midX, y: start.midY + 10), time: 10.05)
            r.pointerMoved(to: CGPoint(x: end.minX + 10, y: end.midY), time: 10.1)
            r.pointerUp(at: CGPoint(x: end.minX + 10, y: end.midY), time: 10.2)
            return model.single.last
        }
        #expect(drop("Date", atLeadingOf: "Apple")?.destination.position == .before("Apple"))
        #expect(drop("Date", atLeadingOf: "Banana")?.destination.position == .before("Banana"))
        #expect(drop("Apple", atLeadingOf: "Date")?.destination.position == .before("Date"))
    }

    struct Stacked: View {
        let model: Model
        var body: some View {
            VStack(spacing: 8) {
                ForEach(model.fruits) { fruit in
                    Button(fruit.name) { model.tapped.append(fruit.name) }.frame(width: 200, height: 30)._probe(fruit.name)
                }
                .reorderable()
            }
            .reorderContainer(for: Fruit.self, isEnabled: model.enabled) { model.single.append($0) }
        }
    }

    private func press(_ r: Runtime, from: String, toBelow: String, type: PointerType = .mouse, hold: Double = 0) {
        let start = r.probeFrames[from]!, end = r.probeFrames[toBelow]!
        r.pointerDown(at: CGPoint(x: start.midX, y: start.midY), type: type, time: 10)
        r.pointerMoved(to: CGPoint(x: start.midX, y: start.midY + 10), time: 10 + hold)
        r.pointerMoved(to: CGPoint(x: start.midX, y: end.maxY + 3), time: 10 + hold + 0.1)
        r.pointerUp(at: CGPoint(x: start.midX, y: end.maxY + 3), time: 10 + hold + 0.2)
        r.layout(in: size)
    }

    /// Outside a List: a drag on a row reorders it (the lift and gap are not drawn yet).
    @Test func aDragInAStackReordersItsRows() {
        let model = Model()
        let r = runtime(Stacked(model: model))
        press(r, from: "Apple", toBelow: "Cherry")
        #expect(model.single == [ReorderDifference(sources: ["Apple"], destination: .init(position: .before("Date")))])
        #expect(model.tapped.isEmpty, "the drag took the press from the button")
        press(r, from: "Date", toBelow: "Date")
        #expect(model.single.count == 1, "a row dropped where it was does not move")
        // A tap still presses the row's button.
        let banana = r.probeFrames["Banana"]!
        r.pointerDown(at: CGPoint(x: banana.midX, y: banana.midY), time: 20)
        r.pointerUp(at: CGPoint(x: banana.midX, y: banana.midY), time: 20.05)
        #expect(model.tapped == ["Banana"])
    }

    @Test func aTouchReordersOnlyAfterAHold() {
        let model = Model()
        let r = runtime(Stacked(model: model))
        press(r, from: "Apple", toBelow: "Cherry", type: .touch)
        #expect(model.single.isEmpty, "a quick touch drag is a scroll")
        press(r, from: "Apple", toBelow: "Cherry", type: .touch, hold: 0.6)
        #expect(model.single.count == 1)
        model.enabled = false
        r.layout(in: size)
        press(r, from: "Apple", toBelow: "Cherry")
        #expect(model.single.count == 1, "a disabled container reorders nothing")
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
