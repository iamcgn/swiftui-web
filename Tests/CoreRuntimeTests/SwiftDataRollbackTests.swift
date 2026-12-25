// SwiftData's rollback and pending changes: a context's inserts, changes and deletes since its
// last save, and `rollback()` undoing them.
//
// What the tests prove: insertedModelsArray and deletedModelsArray list what the next save will
// write and remove; a delete keeps the row in the store (another context still fetches it) until
// the save; rollback brings deleted models back, drops inserted ones and restores changed values,
// relationships included, leaving the context with no changes.
import Testing
import SwiftUI
import SwiftData
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)

@Model
final class RollbackShelf {
    var name: String
    @Relationship(inverse: \RollbackBook.shelf) var books: [RollbackBook] = []
    init(name: String) { self.name = name }
}

@Model
final class RollbackBook {
    var title: String
    var shelf: RollbackShelf?
    init(title: String, shelf: RollbackShelf? = nil) {
        self.title = title
        self.shelf = shelf
    }
}

extension SwiftDataHostSuites {
@Suite(.serialized) struct SwiftDataRollbackTests {
    private func makeContext() throws -> (ModelContainer, ModelContext) {
        let container = try ModelContainer(for: RollbackShelf.self, RollbackBook.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = ModelContext(container)
        context.autosaveEnabled = false
        return (container, context)
    }

    private func titles(_ context: ModelContext) throws -> [String] {
        try context.fetch(FetchDescriptor<RollbackBook>(sortBy: [SortDescriptor(\.title)])).map(\.title)
    }

    @Test func pendingArraysListWhatTheNextSaveWrites() throws {
        let (container, context) = try makeContext()
        let dune = RollbackBook(title: "Dune")
        context.insert(dune)
        #expect(context.insertedModelsArray.count == 1)
        try context.save()
        #expect(context.insertedModelsArray.isEmpty)

        context.delete(dune)
        #expect(context.deletedModelsArray.count == 1)
        #expect(try titles(context).isEmpty)
        let other = ModelContext(container)
        #expect(try titles(other) == ["Dune"])

        try context.save()
        #expect(context.deletedModelsArray.isEmpty)
        #expect(try titles(ModelContext(container)).isEmpty)
    }

    @Test func rollbackUndoesInsertsDeletesAndChanges() throws {
        let (_, context) = try makeContext()
        let shelf = RollbackShelf(name: "Fiction")
        let dune = RollbackBook(title: "Dune", shelf: shelf)
        let emma = RollbackBook(title: "Emma")
        context.insert(shelf)
        context.insert(dune)
        context.insert(emma)
        try context.save()

        dune.title = "Dune Messiah"
        dune.shelf = nil
        context.delete(emma)
        context.insert(RollbackBook(title: "Anathem"))
        #expect(context.hasChanges)

        context.rollback()
        #expect(!context.hasChanges)
        #expect(try titles(context) == ["Dune", "Emma"])
        #expect(dune.title == "Dune")
        #expect(dune.shelf === shelf)
        #expect(shelf.books.map(\.title) == ["Dune"])
        #expect(!emma.isDeleted)
        #expect(context.insertedModelsArray.isEmpty)
        #expect(context.deletedModelsArray.isEmpty)
    }

    @Test func aRefusedSaveLeavesTheStoreForRollback() throws {
        nonisolated(unsafe) var saved: [String: String] = [:]
        nonisolated(unsafe) var refuse = false
        struct Refused: Error {}
        _ModelStore.Host.store = (load: { saved[$0] }, save: { name, json in
            if refuse { throw Refused() }
            saved[name] = json
        })
        defer { _ModelStore.Host.store = nil }
        let name = "rollback-refused-\(Int.random(in: 0..<1_000_000))"
        let schema = Schema([RollbackShelf.self, RollbackBook.self])
        let container = try ModelContainer(for: schema, configurations: [ModelConfiguration(name, schema: schema)])
        let context = ModelContext(container)
        context.autosaveEnabled = false
        let a = RollbackBook(title: "A"), b = RollbackBook(title: "B")
        context.insert(a)
        context.insert(b)
        try context.save()

        a.title = "A2"
        context.delete(b)
        context.insert(RollbackBook(title: "C"))
        refuse = true
        #expect(throws: SwiftDataError.self) { try context.save() }
        #expect(context.hasChanges)
        #expect(context.deletedModelsArray.count == 1)
        #expect(try titles(ModelContext(container)) == ["A", "B"])

        context.rollback()
        #expect(try titles(context) == ["A", "B"])
        #expect(a.title == "A")
        refuse = false
    }

    @Test func deletingThenInsertingAgainKeepsTheModel() throws {
        let (_, context) = try makeContext()
        let dune = RollbackBook(title: "Dune")
        context.insert(dune)
        try context.save()
        context.delete(dune)
        context.insert(dune)
        #expect(context.deletedModelsArray.isEmpty)
        try context.save()
        #expect(try titles(context) == ["Dune"])
    }
}
}

#endif
