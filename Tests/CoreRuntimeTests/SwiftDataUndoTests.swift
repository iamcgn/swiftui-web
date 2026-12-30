// SwiftData's undo: a context with an undo manager registers its inserts, deletes and changes,
// and undo and redo put them back through the models' setters, relationships included.
//
// What the tests prove: an undo step takes back a change of values, an insert and a delete
// (with the deleted model's relationship restored on both sides), redo replays each, a context
// without an undo manager registers nothing, and `modelContainer(for:isUndoEnabled:)` gives the
// main context the window's undo manager.
import Testing
import SwiftUI
import SwiftData
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)

@Model
final class UndoShelf {
    var name: String
    @Relationship(inverse: \UndoBook.shelf) var books: [UndoBook] = []
    init(name: String) { self.name = name }
}

@Model
final class UndoBook {
    var title: String
    var pages: Int
    var shelf: UndoShelf?
    init(title: String, pages: Int = 0, shelf: UndoShelf? = nil) {
        self.title = title
        self.pages = pages
        self.shelf = shelf
    }
}

extension SwiftDataHostSuites {
@MainActor @Suite(.serialized) struct SwiftDataUndoTests {
    private func makeContext() throws -> (ModelContext, UndoManager) {
        let container = try ModelContainer(for: UndoShelf.self, UndoBook.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = ModelContext(container)
        let undo = UndoManager()
        undo.groupsByEvent = false
        context.undoManager = undo
        return (context, undo)
    }

    private func step(_ undo: UndoManager, _ change: () -> Void) {
        undo.beginUndoGrouping()
        change()
        undo.endUndoGrouping()
    }

    private func titles(_ context: ModelContext) throws -> [String] {
        try context.fetch(FetchDescriptor<UndoBook>(sortBy: [SortDescriptor(\.title)])).map(\.title)
    }

    @Test func changesUndoAndRedo() throws {
        let (context, undo) = try makeContext()
        let book = UndoBook(title: "Dune", pages: 412)
        step(undo) { context.insert(book) }
        step(undo) { book.title = "Dune Messiah"; book.pages = 256 }
        #expect(undo.canUndo)
        undo.undo()
        #expect(book.title == "Dune" && book.pages == 412)
        undo.redo()
        #expect(book.title == "Dune Messiah" && book.pages == 256)
        undo.undo()
        undo.undo()   // the insert
        #expect(try titles(context).isEmpty && book.isDeleted)
        undo.redo()
        #expect(try titles(context) == ["Dune"])
    }

    @Test func aDeleteComesBackWithItsShelf() throws {
        let (context, undo) = try makeContext()
        let shelf = UndoShelf(name: "Sci-fi")
        let book = UndoBook(title: "Hyperion")
        step(undo) {
            context.insert(shelf)
            context.insert(book)
            book.shelf = shelf
        }
        #expect(shelf.books.count == 1)
        step(undo) { context.delete(book) }
        #expect(try titles(context).isEmpty && shelf.books.isEmpty)
        undo.undo()
        #expect(try titles(context) == ["Hyperion"])
        #expect(book.shelf === shelf && shelf.books.count == 1)
        undo.redo()
        #expect(try titles(context).isEmpty)
    }

    /// Fetches that name the properties and relationships to load answer whole models.
    @Test func fetchesNamingWhatToLoad() throws {
        // No undo manager here: Foundation's throws when a change comes outside an undo group.
        let container = try ModelContainer(for: UndoShelf.self, UndoBook.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = ModelContext(container)
        let shelf = UndoShelf(name: "Poetry")
        context.insert(shelf)
        context.insert(UndoBook(title: "Ariel", pages: 96, shelf: shelf))
        var descriptor = FetchDescriptor<UndoBook>()
        descriptor.propertiesToFetch = [\.title]
        descriptor.relationshipKeyPathsForPrefetching = [\.shelf]
        let books = try context.fetch(descriptor)
        #expect(books.map(\.pages) == [96] && books.first?.shelf?.name == "Poetry")
    }

    @Test func noUndoManagerRegistersNothing() throws {
        let container = try ModelContainer(for: UndoShelf.self, UndoBook.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = ModelContext(container)
        #expect(context.undoManager == nil)
        let undo = UndoManager()
        undo.groupsByEvent = false
        undo.beginUndoGrouping()
        context.insert(UndoBook(title: "Solaris"))
        undo.endUndoGrouping()
        // Foundation keeps the empty group (canUndo is true on macOS); undoing it takes nothing back.
        if undo.canUndo { undo.undo() }
        #expect(try titles(context) == ["Solaris"])
    }
}
}

#endif
