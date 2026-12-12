// The collections `ForEach` names as its data (IndexedIdentifierCollection, the subview and
// section collections) and the binding-backed `editActions:` forms of `ForEach` and `List`, which
// edit any mutable collection (moves) and any range-replaceable one (deletes too).
import Testing
import SwiftUI
import SwiftUIWebCore

#if !os(WASI)
@Suite @MainActor struct EditableCollectionTests {
    struct Item: Identifiable, Equatable { var id: String { name }; let name: String }

    final class Model {
        var items = [Item(name: "Apple"), Item(name: "Banana"), Item(name: "Cherry")]
        var trio = Trio(values: ["a", "b", "c"])
        var one: String?
        var many: Set<String> = []
        var plain = "Apple"
    }

    /// A mutable collection that cannot change its count.
    struct Trio: MutableCollection, RandomAccessCollection {
        var values: [String]
        var startIndex: Int { 0 }
        var endIndex: Int { values.count }
        subscript(position: Int) -> String {
            get { values[position] }
            set { values[position] = newValue }
        }
    }

    @Test func theIndexedCollectionPairsIndicesWithIdentifiers() {
        let pairs = IndexedIdentifierCollection(base: ["a", "b", "c"], id: \String.self)
        #expect(pairs.map(\.index) == [0, 1, 2])
        #expect(pairs.map(\.id) == ["a", "b", "c"])
        #expect(pairs[1].id == "b")
        #expect(pairs.index(before: pairs.endIndex) == 2)
        #expect(pairs.distance(from: pairs.startIndex, to: pairs.endIndex) == 3)
        #expect(pairs.indices.count == 3)
    }

    @Test func editActionsDeleteAndMoveThroughTheBinding() {
        let model = Model()
        let items = Binding(get: { model.items }, set: { model.items = $0 })
        let each: ForEach<IndexedIdentifierCollection<[Item], String>, String, EditableCollectionContent<Text, [Item]>> =
            ForEach(items, editActions: .all) { $item in Text(item.name) }
        #expect(each.data.map(\.id) == ["Apple", "Banana", "Cherry"])
        each._onMove?(IndexSet(integer: 0), 3)
        #expect(model.items.map(\.name) == ["Banana", "Cherry", "Apple"])
        each._onDelete?(IndexSet(integer: 1))
        #expect(model.items.map(\.name) == ["Banana", "Apple"])

        let movesOnly = ForEach(items, editActions: .move) { $item in Text(item.name) }
        #expect(movesOnly._onDelete == nil)
        #expect(movesOnly._onMove != nil)
    }

    @Test func aFixedSizeCollectionMovesButKeepsItsCount() {
        let model = Model()
        let trio = Binding(get: { model.trio }, set: { model.trio = $0 })
        let each = ForEach(trio, id: \.self, editActions: .all) { $letter in Text(letter) }
        each._onMove?(IndexSet(integer: 2), 0)
        #expect(model.trio.values == ["c", "a", "b"])
        each._onDelete?(IndexSet(integer: 0))
        #expect(model.trio.values == ["c", "a", "b"])
    }

    @Test func editableRowsShowTheirContent() {
        let row = EditableCollectionContent<Text, [Item]>(content: Text("Apple"))
        #expect(row.body.resolvedString == "Apple")
    }

    @Test func editableListsTakeASelectionOfTheirOwnType() {
        let model = Model()
        let items = Binding(get: { model.items }, set: { model.items = $0 })
        let single = List(items, editActions: .all, selection: Binding(get: { model.one }, set: { model.one = $0 })) { $item in Text(item.name) }
        #expect(single.selection?.isMultiple == false)
        single.selection?.toggle(AnyHashable("Banana"))
        #expect(model.one == "Banana")

        let multiple = List(items, id: \.name, editActions: .delete, selection: Binding(get: { model.many }, set: { model.many = $0 })) { $item in Text(item.name) }
        #expect(multiple.selection?.isMultiple == true)
        multiple.selection?.toggle(AnyHashable("Apple"))
        multiple.selection?.toggle(AnyHashable("Cherry"))
        #expect(model.many == ["Apple", "Cherry"])

        // A plain value selects one row, which stays selected.
        let plain = List(items, editActions: .move, selection: Binding(get: { model.plain }, set: { model.plain = $0 })) { $item in Text(item.name) }
        #expect(plain.selection?.isSelected(AnyHashable("Apple")) == true)
        plain.selection?.toggle(AnyHashable("Cherry"))
        #expect(model.plain == "Cherry")
        plain.selection?.toggle(AnyHashable("Cherry"))
        #expect(model.plain == "Cherry")

        let unselectable = List(items, id: \.name, editActions: .all) { $item in Text(item.name) }
        #expect(unselectable.selection == nil)
    }

    @Test func subviewsAndSectionsIterateTheirOwnCollections() {
        let subviews: ForEach<ForEachSubviewCollection<Text>, Subview.ID, Text> = ForEach(subviews: Group { Text("a"); Text("b") }) { _ in Text("row") }
        #expect(subviews.data.count == 2)
        let sections: ForEach<ForEachSectionCollection<Text>, SectionConfiguration.ID, Text> =
            ForEach(sections: Group { Section("One") { Text("1") }; Section("Two") { Text("2") } }) { _ in Text("section") }
        #expect(sections.data.count == 2)
    }
}
#endif
