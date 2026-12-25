// SwiftData's observers (iOS 27): a ResultsObserver keeps a fetch's results and sections up to
// date as contexts save, and a HistoryObserver counts saves whose history transactions touch the
// models and authors it watches.
//
// What the tests prove: an observer's results follow inserts and deletes saved in its own context
// and in another context of the container; filterBy and sortBy refetch at once; a sectioned
// observer groups by its key path (nil in the section titled "") and keeps the section's sort
// first; element(at:) and indexPath(for:) map between the two; Observation reports a change to
// results; a HistoryObserver counts only the saves of its models and authors, from its token on;
// fetch(_:batchSize:) gives the same models as a plain fetch; fetchIdentifiers and enumerate walk
// the descriptor's models in order; and didSave carries the identifiers a save wrote.
import Testing
import SwiftUI
import SwiftData
import Observation
import SwiftUIWebCore
import SwiftUIWebHeadless
import WebFoundation

#if !os(WASI)

@Model
final class ObservedBook {
    var title: String
    var genre: String
    var shelf: String?
    var isPublished: Bool
    init(title: String, genre: String, shelf: String? = nil, isPublished: Bool = true) {
        self.title = title
        self.genre = genre
        self.shelf = shelf
        self.isPublished = isPublished
    }
}

@Model
final class ObservedAuthor {
    var name: String
    init(name: String) { self.name = name }
}

@Suite(.serialized) struct SwiftDataObserverTests {
    private func makeContainer() throws -> ModelContainer {
        try ModelContainer(for: ObservedBook.self, ObservedAuthor.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    }

    @Test func resultsFollowSavesInEitherContext() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        context.insert(ObservedBook(title: "Dune", genre: "SF"))
        let observer = try ResultsObserver<ObservedBook, Never>(sortBy: [SortDescriptor(\.title)], modelContext: context)
        #expect(observer.results.map(\.title) == ["Dune"])
        #expect(observer.sections == nil)

        context.insert(ObservedBook(title: "Anathem", genre: "SF"))
        #expect(observer.results.map(\.title) == ["Anathem", "Dune"])

        let other = ModelContext(container)
        other.insert(ObservedBook(title: "Emma", genre: "Classic"))
        #expect(observer.results.map(\.title) == ["Anathem", "Dune", "Emma"])

        let dune = try #require(observer.results.first { $0.title == "Dune" })
        context.delete(dune)
        try context.save()
        #expect(observer.results.map(\.title) == ["Anathem", "Emma"])
    }

    @Test func filterAndSortRefetchAtOnce() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        context.insert(ObservedBook(title: "B", genre: "x", isPublished: true))
        context.insert(ObservedBook(title: "A", genre: "x", isPublished: false))
        context.insert(ObservedBook(title: "C", genre: "x", isPublished: true))
        let observer = try ResultsObserver<ObservedBook, Never>(modelContainer: container)
        #expect(observer.results.count == 3)
        observer.filterBy = #Predicate<ObservedBook> { $0.isPublished }
        observer.sortBy = [SortDescriptor(\.title, order: .reverse)]
        #expect(observer.results.map(\.title) == ["C", "B"])
        #expect(observer.fetchDescriptor.sortBy.count == 1)
        observer.filterBy = nil
        #expect(observer.results.map(\.title) == ["C", "B", "A"])
    }

    @Test func sectionsGroupByTheKeyPathWithItsSortFirst() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        context.insert(ObservedBook(title: "Dune", genre: "SF"))
        context.insert(ObservedBook(title: "Emma", genre: "Classic"))
        context.insert(ObservedBook(title: "Anathem", genre: "SF"))
        let observer = try ResultsObserver<ObservedBook, String>(sortBy: [SortDescriptor(\.title)], sectionBy: \.genre, modelContext: context)
        let sections = try #require(observer.sections)
        #expect(sections.sectionTitles == ["Classic", "SF"])
        #expect(sections[1].map(\.title) == ["Anathem", "Dune"])
        #expect(observer.sortBy.count == 2)
        #expect(observer.sectionBy == (\ObservedBook.genre as PartialKeyPath<ObservedBook>))

        let dune = try #require(observer.element(at: IndexPath(indexes: [1, 1])))
        #expect(dune.title == "Dune")
        #expect(observer.indexPath(for: dune) == IndexPath(indexes: [1, 1]))
        #expect(observer.element(at: IndexPath(indexes: [2, 0])) == nil)

        observer.sortBy = [SortDescriptor(\.title, order: .reverse)]
        #expect(observer.sortBy.count == 2)
        #expect(observer.sections?[1].map(\.title) == ["Dune", "Anathem"])
    }

    @Test func modelsWithNoSectionValueShareTheEmptySection() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        context.insert(ObservedBook(title: "Dune", genre: "SF", shelf: "Top"))
        context.insert(ObservedBook(title: "Emma", genre: "Classic"))
        let observer = try ResultsObserver<ObservedBook, String>(sectionBy: \.shelf, modelContext: context)
        #expect(observer.sections?.sectionTitles.sorted() == ["", "Top"])
        #expect(observer.sections?[sectionTitle: ""]?.map(\.title) == ["Emma"])
    }

    @Test func observationReportsNewResults() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let observer = try ResultsObserver<ObservedBook, Never>(modelContext: context)
        let changed = Flag()
        withObservationTracking { _ = observer.results } onChange: { changed.set() }
        context.insert(ObservedBook(title: "Dune", genre: "SF"))
        #expect(changed.value)
    }

    @Test func historyObserverCountsTheSavesItWatches() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        context.author = "editor"
        context.insert(ObservedBook(title: "Before", genre: "SF"))

        let books = try HistoryObserver(observedModels: [ObservedBook.self], modelContainer: container)
        let byEditor = try HistoryObserver(authors: ["editor"], modelContainer: container)
        #expect(books.eventCounter == 0)

        context.insert(ObservedBook(title: "Dune", genre: "SF"))
        #expect(books.eventCounter == 1)
        #expect(byEditor.eventCounter == 1)

        context.insert(ObservedAuthor(name: "Herbert"))
        #expect(books.eventCounter == 1)
        #expect(byEditor.eventCounter == 2)

        let importer = ModelContext(container)
        importer.author = "importer"
        importer.insert(ObservedBook(title: "Emma", genre: "Classic"))
        #expect(books.eventCounter == 2)
        #expect(byEditor.eventCounter == 2)
    }

    @Test func historyObserverStartsFromItsToken() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        context.insert(ObservedBook(title: "One", genre: "SF"))
        let first = try #require(try context.fetchHistory(HistoryDescriptor<DefaultHistoryTransaction>()).first)
        context.insert(ObservedBook(title: "Two", genre: "SF"))

        let observer = try HistoryObserver(historyTokens: [first.storeIdentifier: first.token], modelContainer: container)
        context.insert(ObservedBook(title: "Three", genre: "SF"))
        #expect(observer.eventCounter == 1)
        #expect(observer.modelContainer === container)
        #expect(observer.observedModels.isEmpty)
        #expect(observer.authors.isEmpty)
    }

    @Test func batchedFetchGivesTheSameModels() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        context.insert(ObservedBook(title: "B", genre: "x"))
        context.insert(ObservedBook(title: "A", genre: "x"))
        let descriptor = FetchDescriptor<ObservedBook>(sortBy: [SortDescriptor(\.title)])
        let batched = try context.fetch(descriptor, batchSize: 1)
        #expect(batched.map(\.title) == ["A", "B"])
    }

    @Test func identifiersAndEnumerationFollowTheDescriptor() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        let b = ObservedBook(title: "B", genre: "x"), a = ObservedBook(title: "A", genre: "x")
        context.insert(b)
        context.insert(a)
        let descriptor = FetchDescriptor<ObservedBook>(sortBy: [SortDescriptor(\.title)])
        #expect(try context.fetchIdentifiers(descriptor) == [a.persistentModelID, b.persistentModelID])
        #expect(Array(try context.fetchIdentifiers(descriptor, batchSize: 1)) == [a.persistentModelID, b.persistentModelID])
        var seen: [String] = []
        try context.enumerate(descriptor) { seen.append($0.title) }
        #expect(seen == ["A", "B"])
        try context.delete(model: ObservedBook.self, where: #Predicate<ObservedBook> { $0.title == "A" }, includeSubclasses: false)
        #expect(try context.fetch(descriptor).map(\.title) == ["B"])
    }

    @Test func didSaveCarriesTheIdentifiersWritten() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        context.autosaveEnabled = false
        let seen = Box()
        let token = NotificationCenter.default.addObserver(forName: ModelContext.didSave, object: context, queue: nil) { note in
            seen.inserted = note.userInfo?[ModelContext.NotificationKey.insertedIdentifiers.rawValue] as? Set<PersistentIdentifier> ?? []
            seen.deleted = note.userInfo?[ModelContext.NotificationKey.deletedIdentifiers.rawValue] as? Set<PersistentIdentifier> ?? []
            seen.saves += 1
        }
        defer { NotificationCenter.default.removeObserver(token) }
        let book = ObservedBook(title: "Dune", genre: "SF")
        context.insert(book)
        try context.save()
        #expect(seen.saves == 1)
        #expect(seen.inserted == [book.persistentModelID])
        let identifier = book.persistentModelID
        context.delete(book)
        try context.save()
        #expect(seen.deleted == [identifier])
    }

    @Test func enumerateRefusesEscapingMutationsUnlessAllowed() throws {
        let container = try makeContainer()
        let context = ModelContext(container)
        context.autosaveEnabled = false
        context.insert(ObservedBook(title: "A", genre: "x"))
        context.insert(ObservedBook(title: "B", genre: "x"))
        try context.save()
        let descriptor = FetchDescriptor<ObservedBook>(sortBy: [SortDescriptor(\.title)])
        var read: [String] = []
        try context.enumerate(descriptor) { read.append($0.title) }
        #expect(read == ["A", "B"])
        #expect(throws: SwiftDataError.self) { try context.enumerate(descriptor, batchSize: 1) { $0.title += "!" } }
        context.rollback()
        try context.enumerate(descriptor, allowEscapingMutations: true) { $0.title += "!" }
        #expect(try context.fetch(descriptor).map(\.title) == ["A!", "B!"])
    }
}

private final class Box: @unchecked Sendable {
    var inserted: Set<PersistentIdentifier> = []
    var deleted: Set<PersistentIdentifier> = []
    var saves = 0
}

private final class Flag: @unchecked Sendable {
    private(set) var value = false
    func set() { value = true }
}

#endif
