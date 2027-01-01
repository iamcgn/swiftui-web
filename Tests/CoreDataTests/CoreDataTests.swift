// Core Data (WebCoreData) against Tests/CoreDataTests/Library.xcdatamodeld, whose classes the
// CoreDataModel plugin generates as Xcode's "Class Definition" codegen would: Author, Book (with
// the Ebook subentity), Tag and Chapter, plus Note, whose codegen is "Category/Extension" (the
// class is written below, the properties are generated).
//
// What the tests prove: the predicate format parser and evaluation, the generated model
// (entities, inverses, subentities, configurations, defaults), the generated accessors, fetches
// (predicates, sort descriptors, limits, offsets, subentities, dictionaries, IDs, counts), inverse
// maintenance, the delete rules (cascade, nullify, deny), validation, rollback, saves reaching
// other containers on the same store and other contexts on the same coordinator, child contexts,
// batch deletes, the store's JSON round trip, and `@FetchRequest` / `@SectionedFetchRequest`
// views following inserts and saves.
//
// Migrations run over an inferred mapping (and one with a value expression); ModelVersionTests
// covers model versions and a compiled mapping model.
//
// Not proven here: SQL semantics, faulting, the host's storage (the native test
// process shares `_ModelStore.Host` with the SwiftData tests, so it is not set here).
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless
@testable import WebCoreData
import WebFoundation

// Foundation (re-exported natively) has its own classes by these names; the tests and the
// generated code mean Core Data's.
public typealias NSPredicate = WebCoreData.NSPredicate
public typealias NSCompoundPredicate = WebCoreData.NSCompoundPredicate
public typealias NSComparisonPredicate = WebCoreData.NSComparisonPredicate
public typealias NSExpression = WebCoreData.NSExpression
public typealias NSSortDescriptor = WebCoreData.NSSortDescriptor
public typealias SortDescriptor<Compared> = WebCoreData.SortDescriptor<Compared>
#if !os(WASI)
public typealias NSSet = WebCoreData.NSSet   // on wasm, Foundation's class (WebFoundationFormats)
#endif
public typealias NSOrderedSet = WebCoreData.NSOrderedSet
public typealias NSMutableSet = WebCoreData.NSMutableSet
public typealias NSMutableOrderedSet = WebCoreData.NSMutableOrderedSet

/// The Note entity's class ("Category/Extension" codegen: the app writes the class).
class Note: NSManagedObject, @unchecked Sendable {}

@MainActor
@Suite(.serialized)
struct CoreDataTests {
    init() {
        // The SwiftData tests in this process install their own host storage and count its
        // writes; these stores stay in process memory.
        _CDStoreData._usesHost = false
    }

    // MARK: Helpers

    /// A container over the Library model with an in-memory store, or a named store shared by
    /// every container that opens the same name.
    private func container(store: String? = nil) throws -> NSPersistentContainer {
        let container = NSPersistentContainer(name: store ?? "Library", managedObjectModel: _SwiftUIWebCoreDataModel_Library.model)
        if store == nil {
            container.persistentStoreDescriptions.first?.url = URL(fileURLWithPath: "/dev/null")
        }
        var failure: (any Error)?
        container.loadPersistentStores { _, error in failure = error }
        if let failure { throw failure }
        return container
    }

    private func uniqueName(_ prefix: String) -> String { "\(prefix)-\(UUID().uuidString)" }

    private func books(_ context: NSManagedObjectContext, _ predicate: NSPredicate? = nil, sortedBy key: String = "title", ascending: Bool = true) throws -> [Book] {
        let request = NSFetchRequest<Book>(entityName: "Book")
        request.predicate = predicate
        request.sortDescriptors = [NSSortDescriptor(key: key, ascending: ascending)]
        return try context.fetch(request)
    }

    @discardableResult
    private func book(_ title: String, pages: Int32 = 0, rating: Double = 0, author: Author? = nil, in context: NSManagedObjectContext) -> Book {
        let book = Book(context: context)
        book.title = title
        book.pages = pages
        book.rating = rating
        book.author = author
        return book
    }

    private func author(_ name: String, in context: NSManagedObjectContext) -> Author {
        let author = Author(context: context)
        author.name = name
        return author
    }

    private func code(of error: (any Error)?) -> Int? {
        guard let error else { return nil }
        return (error as Any as? NSError)?.code
    }

    /// Waits, bounded, until `condition` holds; the assertion after it decides. Under WASI it
    /// only yields: the Node test runner cannot wait on the event loop, and a sleep there ends
    /// the whole run ("async io not supported") whenever the first look comes too early.
    private func settled(_ condition: @escaping @MainActor () -> Bool) async {
        for _ in 0..<1000 {
            if await MainActor.run(body: condition) { return }
            await Task.yield()
            #if !os(WASI)
            try? await Task.sleep(nanoseconds: 1_000_000)
            #endif
        }
    }

    // MARK: Predicates

    @Test func predicateFormatsEvaluateOverDictionaries() {
        let dune: [String: Any] = ["title": "Dune", "pages": 412, "rating": 4.5, "tags": ["sf", "classic"], "author": ["name": "Frank Herbert"]]
        let emma: [String: Any] = ["title": "Emma", "pages": 474, "rating": 3.9, "tags": ["classic"], "author": ["name": "Jane Austen"]]

        #expect(NSPredicate(format: "title == %@", "Dune").evaluate(with: dune))
        #expect(!NSPredicate(format: "title == %@", "Dune").evaluate(with: emma))
        #expect(NSPredicate(format: "pages > %d", 450).evaluate(with: emma))
        #expect(NSPredicate(format: "pages BETWEEN {400, 420}").evaluate(with: dune))
        #expect(NSPredicate(format: "title BEGINSWITH[c] %@", "du").evaluate(with: dune))
        #expect(NSPredicate(format: "title CONTAINS[cd] 'MM'").evaluate(with: emma))
        #expect(NSPredicate(format: "title ENDSWITH 'ne'").evaluate(with: dune))
        #expect(NSPredicate(format: "title LIKE 'D?n*'").evaluate(with: dune))
        #expect(NSPredicate(format: "title IN %@", ["Emma", "Persuasion"]).evaluate(with: emma))
        #expect(NSPredicate(format: "ANY tags == 'sf'").evaluate(with: dune))
        #expect(!NSPredicate(format: "ANY tags == 'sf'").evaluate(with: emma))
        #expect(NSPredicate(format: "tags.@count == 2").evaluate(with: dune))
        #expect(NSPredicate(format: "author.name == %@", "Jane Austen").evaluate(with: emma))
        #expect(NSPredicate(format: "%K == %@", "title", "Emma").evaluate(with: emma))
        #expect(NSPredicate(format: "rating > 4 AND pages < 500").evaluate(with: dune))
        #expect(NSPredicate(format: "rating > 4 OR title == 'Emma'").evaluate(with: emma))
        #expect(NSPredicate(format: "NOT (rating > 4)").evaluate(with: emma))
        #expect(NSPredicate(format: "title == $name").withSubstitutionVariables(["name": "Dune"]).evaluate(with: dune))
        #expect(NSPredicate(value: true).evaluate(with: dune))

        let compound = NSCompoundPredicate(andPredicateWithSubpredicates: [
            NSPredicate(format: "pages > 400"), NSPredicate(format: "rating < 4"),
        ])
        #expect(compound.evaluate(with: emma) && !compound.evaluate(with: dune))
        #expect(NSPredicate(format: "title == %@", "Dune").predicateFormat == "title == \"Dune\"")
    }

    @Test func conditionalExpressionsChooseByTheirPredicateAndExpressionsKeyDictionaries() {
        let indexed = NSExpression(forConditional: NSPredicate(format: "index == YES"),
                                   trueExpression: NSExpression(forConstantValue: 1.0),
                                   falseExpression: NSExpression(forKeyPath: "opacity"))
        #expect(indexed.expressionType == .conditional)
        #expect(indexed.expressionValue(with: ["index": true, "opacity": 0.4], context: nil) as? Double == 1.0)
        #expect(indexed.expressionValue(with: ["index": false, "opacity": 0.4], context: nil) as? Double == 0.4)
        #expect(indexed.predicate.predicateFormat.hasPrefix("index ==") && indexed.`true`.constantValue as? Double == 1.0 && indexed.`false`.keyPath == "opacity")

        // Expressions are equal when they read the same, so a dictionary is keyed by them.
        let colors = [NSExpression(forConstantValue: "meteoalarm"): "red", NSExpression(forKeyPath: "kind"): "blue"]
        #expect(colors[NSExpression(forConstantValue: "meteoalarm")] == "red" && colors[NSExpression(forKeyPath: "kind")] == "blue")
        #expect(NSExpression(forConstantValue: "a") != NSExpression(forConstantValue: "b"))

        // A block nested in a conditional is still equal only to itself, so two conditionals that
        // read alike but choose by different blocks key different entries (review issue 516).
        let always = NSPredicate(block: { _, _ in true }), never = NSPredicate(block: { _, _ in false })
        func choosing(_ predicate: NSPredicate) -> NSExpression {
            NSExpression(forConditional: predicate, trueExpression: NSExpression(forConstantValue: 1),
                         falseExpression: NSExpression(forConstantValue: 2))
        }
        let first = choosing(always), second = choosing(never)
        #expect(first.expressionValue(with: nil, context: nil) as? Int == 1 && second.expressionValue(with: nil, context: nil) as? Int == 2)
        #expect(first.description == second.description && first != second)
        #expect(first == choosing(always))
        var keyed = [first: "first"]
        keyed[second] = "second"
        #expect(keyed.count == 2 && keyed[first] == "first" && keyed[second] == "second")
        // The same holds for a block inside a compound predicate.
        let both = NSCompoundPredicate(andPredicateWithSubpredicates: [NSPredicate(format: "index == YES"), always])
        let other = NSCompoundPredicate(andPredicateWithSubpredicates: [NSPredicate(format: "index == YES"), never])
        #expect(both.predicateFormat == other.predicateFormat && both != other)
    }

    @Test func sortDescriptorsSortDictionaries() {
        let rows: [[String: Any]] = [["title": "b", "n": 2], ["title": "a", "n": 2], ["title": "c", "n": 1]]
        let sorted = NSSortDescriptor._sort(rows, by: [NSSortDescriptor(key: "n", ascending: false), NSSortDescriptor(key: "title", ascending: true)])
        #expect(sorted.compactMap { ($0 as? [String: Any])?["title"] as? String } == ["a", "b", "c"])
    }

    // MARK: The generated model

    @Test func generatedModelDescribesTheEntities() throws {
        let model = _SwiftUIWebCoreDataModel_Library.model
        #expect(Set(model.entitiesByName.keys) == ["Author", "Book", "Ebook", "Tag", "Chapter", "Note"])

        let book = try #require(model.entitiesByName["Book"])
        let ebook = try #require(model.entitiesByName["Ebook"])
        #expect(ebook.superentity === book)
        #expect(book.subentities.map(\.name) == ["Ebook"])
        #expect(ebook.attributesByName["title"] != nil)   // inherited
        #expect(ebook.attributesByName["fileSize"]?.attributeType == .integer64AttributeType)
        #expect(book.attributesByName["pages"]?.attributeType == .integer32AttributeType)

        let author = try #require(book.relationshipsByName["author"])
        #expect(!author.isToMany && author.destinationEntity?.name == "Author")
        #expect(author.inverseRelationship?.name == "books")
        #expect(author.inverseRelationship?.deleteRule == .cascadeDeleteRule)
        let chapters = try #require(book.relationshipsByName["chapters"])
        #expect(chapters.isToMany && chapters.isOrdered)
        #expect(model.entitiesByName["Tag"]?.relationshipsByName["books"]?.deleteRule == .denyDeleteRule)

        #expect(model.entities(forConfigurationName: "Shelf")?.compactMap(\.name).sorted() == ["Author", "Book"])
        #expect(Book.entity() === book)
        #expect(Ebook.entity() === ebook)
        #expect(Note.entity().name == "Note")
    }

    @Test func containerFindsTheGeneratedModelByName() throws {
        let container = NSPersistentContainer(name: "Library")
        #expect(container.managedObjectModel.entitiesByName["Book"] != nil)
        container.persistentStoreDescriptions.first?.url = URL(fileURLWithPath: "/dev/null")
        var failure: (any Error)?
        container.loadPersistentStores { _, error in failure = error }
        #expect(failure == nil)
        let book = NSEntityDescription.insertNewObject(forEntityName: "Book", into: container.viewContext)
        #expect(book is Book)
    }

    // MARK: Objects and fetches

    @Test func defaultsAndGeneratedAccessors() throws {
        let context = try container().viewContext
        let book = Book(context: context)
        #expect(book.pages == 0 && book.rating == 0 && !book.isRead)
        #expect(book.price == Decimal(0))
        #expect(book.title == nil && book.copies == nil && book.author == nil)
        #expect(book.isInserted && context.hasChanges)

        let isbn = UUID()
        book.title = "Dune"
        book.pages = 412
        book.isRead = true
        book.isbn = isbn
        book.copies = NSNumber(value: 3)
        book.keywords = ["desert", "spice"]
        book.price = Decimal(12.5)
        #expect(book.title == "Dune" && book.pages == 412 && book.isRead && book.isbn == isbn)
        #expect(book.copies?.intValue == 3)
        #expect(book.keywords == ["desert", "spice"])
        #expect(book.price == Decimal(12.5))
        #expect(book.value(forKey: "pages") as? Int == 412)
        book.setValue(500, forKey: "pages")
        #expect(book.pages == 500)

        let note = Note(context: context)
        note.text = "remember"
        #expect(note.text == "remember" && note.entity.name == "Note")
    }

    /// `Note()`, as OldOS keeps one as a placeholder: an object of the class's entity in no
    /// context, whose values can be set; a class no loaded model describes gets an empty entity.
    @Test func anObjectMadeWithNoContextHasItsEntity() throws {
        _ = try container()
        let note = Note()
        #expect(note.entity.name == "Note" && note.managedObjectContext == nil && !note.isInserted)
        note.text = "later"
        #expect(note.text == "later")

        final class Unmodelled: NSManagedObject, @unchecked Sendable {}
        let loose = Unmodelled()
        #expect(loose.entity.name == "Unmodelled" && loose.entity.properties.isEmpty)
    }

    @Test func fetchesFilterSortAndLimit() throws {
        let context = try container().viewContext
        let herbert = author("Frank Herbert", in: context)
        let leGuin = author("Ursula K. Le Guin", in: context)
        book("Dune", pages: 412, rating: 4.5, author: herbert, in: context)
        book("Children of Dune", pages: 444, rating: 4.0, author: herbert, in: context)
        book("The Dispossessed", pages: 387, rating: 4.3, author: leGuin, in: context)
        book("A Wizard of Earthsea", pages: 183, rating: 4.2, author: leGuin, in: context)
        try context.save()

        #expect(try books(context).compactMap(\.title) == ["A Wizard of Earthsea", "Children of Dune", "Dune", "The Dispossessed"])
        #expect(try books(context, sortedBy: "pages", ascending: false).map(\.pages) == [444, 412, 387, 183])
        #expect(try books(context, NSPredicate(format: "author.name == %@", "Ursula K. Le Guin")).compactMap(\.title) == ["A Wizard of Earthsea", "The Dispossessed"])
        #expect(try books(context, NSPredicate(format: "title CONTAINS[c] %@", "dune")).count == 2)
        #expect(try books(context, NSPredicate(format: "rating >= 4.3")).count == 2)

        // Foundation's SortDescriptor, turned into the descriptor a fetch sorts with.
        let byRating = NSFetchRequest<Book>(entityName: "Book")
        byRating.sortDescriptors = [NSSortDescriptor(SortDescriptor(\Book.rating, order: .reverse))]
        #expect(try context.fetch(byRating).compactMap(\.title) == ["Dune", "The Dispossessed", "A Wizard of Earthsea", "Children of Dune"])
        #expect(byRating.sortDescriptors?.first?.key == "rating")
        #expect(byRating.sortDescriptors?.first?.ascending == false)
        byRating.sortDescriptors = [NSSortDescriptor(SortDescriptor(\Book.title))]
        #expect(try context.fetch(byRating).compactMap(\.title) == ["A Wizard of Earthsea", "Children of Dune", "Dune", "The Dispossessed"])

        let request = NSFetchRequest<Book>(entityName: "Book")
        request.sortDescriptors = [NSSortDescriptor(keyPath: \Book.rating, ascending: false)]
        request.fetchLimit = 2
        request.fetchOffset = 1
        #expect(try context.fetch(request).compactMap(\.title) == ["The Dispossessed", "A Wizard of Earthsea"])
        #expect(try context.count(for: NSFetchRequest<Book>(entityName: "Book")) == 4)

        let authors = NSFetchRequest<Author>(entityName: "Author")
        authors.predicate = NSPredicate(format: "ANY books.pages < 200")
        #expect(try context.fetch(authors).compactMap(\.name) == ["Ursula K. Le Guin"])
        authors.predicate = NSPredicate(format: "books.@count == 2")
        #expect(try context.count(for: authors) == 2)

        let titles = NSFetchRequest<[String: Any]>(entityName: "Book")
        titles.resultType = .dictionaryResultType
        titles.propertiesToFetch = ["title", "pages"]
        titles.sortDescriptors = [NSSortDescriptor(key: "pages", ascending: true)]
        let rows = try context.fetch(titles)
        #expect(rows.first?["title"] as? String == "A Wizard of Earthsea")
        #expect(rows.count == 4)

        let ids = NSFetchRequest<NSManagedObjectID>(entityName: "Book")
        ids.resultType = .managedObjectIDResultType
        let found = try context.fetch(ids)
        #expect(found.count == 4 && found.allSatisfy { !$0.isTemporaryID })
        let first = try #require(found.first)
        #expect(context.object(with: first) is Book)
        #expect(try context.existingObject(with: first).objectID == first)
    }

    @Test func subentitiesAreFetchedWithTheirParent() throws {
        let context = try container().viewContext
        book("Paper", in: context)
        let ebook = Ebook(context: context)
        ebook.title = "Pixels"
        ebook.fileSize = 2_000_000
        try context.save()

        let all = NSFetchRequest<Book>(entityName: "Book")
        #expect(try context.count(for: all) == 2)
        all.includesSubentities = false
        #expect(try context.fetch(all).compactMap(\.title) == ["Paper"])
        let ebooks = try context.fetch(NSFetchRequest<Ebook>(entityName: "Ebook"))
        #expect(ebooks.count == 1 && ebooks.first?.fileSize == 2_000_000)
    }

    @Test func inversesFollowEitherSide() throws {
        let context = try container().viewContext
        let herbert = author("Frank Herbert", in: context)
        let dune = book("Dune", author: herbert, in: context)
        #expect(herbert.books?.count == 1)
        #expect(herbert.books?.contains(dune) == true)

        let messiah = book("Dune Messiah", in: context)
        herbert.addToBooks(messiah)
        #expect(messiah.author === herbert)
        herbert.removeFromBooks(dune)
        #expect(dune.author == nil && herbert.books?.count == 1)
        // The casts and coercions apps write against `NSSet`, as with Apple's bridging.
        #expect((herbert.books as? Set<Book>) == [messiah])
        #expect(herbert.books?.allObjects.first as? Book === messiah)
        herbert.addToBooks(Set([dune]) as NSSet)
        #expect(dune.author === herbert && herbert.books?.count == 2)
        herbert.removeFromBooks(dune)

        let sf = Tag(context: context)
        sf.name = "sf"
        sf.addToBooks(messiah)
        #expect(messiah.tags?.count == 1)
        messiah.mutableSetValue(forKey: "tags").add(sf)
        #expect(messiah.tags?.count == 1)

        let one = Chapter(context: context)
        one.title = "One"
        let two = Chapter(context: context)
        two.title = "Two"
        let zero = Chapter(context: context)
        zero.title = "Zero"
        messiah.addToChapters(one)
        messiah.addToChapters(two)
        messiah.insertIntoChapters(zero, at: 0)
        #expect(messiah.chapters?.array.compactMap { ($0 as? Chapter)?.title } == ["Zero", "One", "Two"])
        #expect(two.book === messiah)
        messiah.removeFromChapters(at: 1)
        #expect(messiah.chapters?.array.compactMap { ($0 as? Chapter)?.title } == ["Zero", "Two"])
        #expect(one.book == nil)
    }

    // MARK: Deleting and validating

    @Test func deleteRulesCascadeNullifyAndDeny() throws {
        let context = try container().viewContext
        let herbert = author("Frank Herbert", in: context)
        let dune = book("Dune", author: herbert, in: context)
        let chapter = Chapter(context: context)
        dune.addToChapters(chapter)
        let sf = Tag(context: context)
        sf.name = "sf"
        dune.addToTags(sf)
        try context.save()

        // Tag.books is Deny: a tag with books cannot be deleted.
        context.delete(sf)
        let denied = #expect(throws: (any Error).self) { try context.save() }
        #expect(code(of: denied) == NSValidationRelationshipDeniedDeleteError)
        context.rollback()
        #expect(!sf.isDeleted && dune.tags?.count == 1)

        // Author.books is Cascade, Book.chapters is Cascade, Book.tags is Nullify.
        context.delete(herbert)
        try context.save()
        #expect(try context.count(for: NSFetchRequest<Book>(entityName: "Book")) == 0)
        #expect(try context.count(for: NSFetchRequest<Chapter>(entityName: "Chapter")) == 0)
        #expect((sf.books?.count ?? 0) == 0)

        // A tag without books goes.
        context.delete(sf)
        try context.save()
        #expect(try context.count(for: NSFetchRequest<Tag>(entityName: "Tag")) == 0)
    }

    @Test func validationAndRollback() throws {
        let context = try container().viewContext
        _ = Author(context: context)   // `name` is required
        let missing = #expect(throws: (any Error).self) { try context.save() }
        #expect(code(of: missing) == NSValidationMissingMandatoryPropertyError)
        context.rollback()
        #expect(!context.hasChanges)

        let dune = book("Dune", pages: 412, in: context)
        try context.save()
        dune.pages = 1
        dune.title = "Not Dune"
        #expect(dune.isUpdated && dune.changedValues().keys.sorted() == ["pages", "title"])
        context.rollback()
        #expect(dune.pages == 412 && dune.title == "Dune" && !dune.hasChanges)
    }

    // MARK: Contexts and stores

    @Test func savesReachAnotherContainerOnTheSameStore() throws {
        let name = uniqueName("Shelf")
        let first = try container(store: name)
        let herbert = author("Frank Herbert", in: first.viewContext)
        let dune = book("Dune", pages: 412, author: herbert, in: first.viewContext)
        dune.isbn = UUID()
        dune.price = Decimal(9.99)
        try first.viewContext.save()
        #expect(!dune.objectID.isTemporaryID)

        let second = try container(store: name)
        let found = try books(second.viewContext)
        let copy = try #require(found.first)
        #expect(found.count == 1)
        #expect(copy !== dune && copy.objectID == dune.objectID)
        #expect(copy.title == "Dune" && copy.pages == 412 && copy.isbn == dune.isbn && copy.price == Decimal(9.99))
        #expect(copy.author?.name == "Frank Herbert")
        #expect(copy.author?.books?.count == 1)

        // A change saved in the second container shows in the first at its next fetch.
        copy.title = "Dune (1965)"
        try second.viewContext.save()
        #expect(try books(first.viewContext).first?.title == "Dune (1965)")
        #expect(dune.title == "Dune (1965)")

        // An in-memory container does not see the named store.
        #expect(try books(try container().viewContext).isEmpty)
    }

    @Test func replacingAStoreCopiesTheSourceRows() throws {
        let backup = uniqueName("Backup")
        let live = uniqueName("Live")
        let source = try container(store: backup)
        _ = book("Dune", pages: 412, author: author("Frank Herbert", in: source.viewContext), in: source.viewContext)
        try source.viewContext.save()
        let target = try container(store: live)
        _ = book("Emma", pages: 474, author: nil, in: target.viewContext)
        try target.viewContext.save()

        let sourceURL = try #require(source.persistentStoreDescriptions.first?.url)
        let targetURL = try #require(target.persistentStoreDescriptions.first?.url)
        try target.persistentStoreCoordinator.replacePersistentStore(
            at: targetURL, destinationOptions: nil, withPersistentStoreFrom: sourceURL, sourceOptions: nil, ofType: NSSQLiteStoreType)

        // A container opened on the destination after the restore reads the backup's rows.
        #expect(try books(try container(store: live).viewContext).map(\.title) == ["Dune"])
        // The source keeps its own.
        #expect(try books(source.viewContext).map(\.title) == ["Dune"])
    }

    @Test func migratingAStoreCopiesItsObjectsByTheInferredMapping() throws {
        let old = uniqueName("Old")
        let source = try container(store: old)
        let context = source.viewContext
        let herbert = author("Frank Herbert", in: context)
        let dune = book("Dune", pages: 412, rating: 4.5, author: herbert, in: context)
        let ebook = Ebook(context: context)
        ebook.title = "Children of Dune"
        ebook.fileSize = 2048
        ebook.author = herbert
        let chapters = ["One", "Two", "Three"].map { title -> Chapter in
            let chapter = Chapter(context: context)
            chapter.title = title
            return chapter
        }
        dune.setValue(chapters, forKey: "chapters")
        let tag = Tag(context: context)
        tag.name = "SF"
        dune.setValue([tag], forKey: "tags")
        try context.save()

        // No compiled mapping model; the inferred one copies every entity by name.
        let model = _SwiftUIWebCoreDataModel_Library.model
        #expect(NSMappingModel(from: [Bundle.main], forSourceModel: model, destinationModel: model) == nil)
        let mapping = try NSMappingModel.inferredMappingModel(forSourceModel: model, destinationModel: model)
        #expect(!mapping.entityMappings.isEmpty && mapping.entityMappings.allSatisfy { $0.mappingType == .copyEntityMappingType })
        let bookMapping = try #require(mapping.entityMappingsByName["BookToBook"])
        #expect(bookMapping.attributeMappings?.contains { $0.name == "title" } == true)
        #expect(bookMapping.relationshipMappings?.contains { $0.name == "chapters" } == true)
        #expect(NSManagedObjectModel.mergedModel(from: [Bundle.main], forStoreMetadata: [:]) != nil)

        let sourceURL = try #require(source.persistentStoreDescriptions.first?.url)
        let new = uniqueName("New")
        let destinationURL = sourceURL.deletingLastPathComponent().appendingPathComponent(new + ".sqlite")
        let manager = NSMigrationManager(sourceModel: model, destinationModel: model)
        try manager.migrateStore(from: sourceURL, sourceType: NSSQLiteStoreType, options: nil, with: mapping,
                                 toDestinationURL: destinationURL, destinationType: NSSQLiteStoreType, destinationOptions: nil)
        #expect(manager.migrationProgress == 1)
        // Book's mapping took Dune alone; the Ebook went through Ebook's own mapping.
        #expect(manager.destinationInstances(forEntityMappingName: "BookToBook", sourceInstances: nil).count == 1)
        #expect(manager.destinationInstances(forEntityMappingName: "EbookToEbook", sourceInstances: nil).count == 1)

        let migrated = try books(try container(store: new).viewContext)
        #expect(migrated.map(\.title) == ["Children of Dune", "Dune"])
        let copy = try #require(migrated.last)
        #expect(copy !== dune && copy.pages == 412 && copy.rating == 4.5)
        #expect(copy.author?.name == "Frank Herbert" && copy.author?.books?.count == 2)
        #expect(copy.chapters?.array.compactMap { ($0 as? Chapter)?.title } == ["One", "Two", "Three"])
        #expect(copy.tags?.count == 1)
        #expect((migrated.first as? Ebook)?.fileSize == 2048)
        // The source store keeps its own rows.
        #expect(try books(source.viewContext).count == 2)

        // A value expression gives a property its value in place of the source's.
        let renaming = try NSMappingModel.inferredMappingModel(forSourceModel: model, destinationModel: model)
        renaming.entityMappingsByName["AuthorToAuthor"]?.attributeMappings?.first(where: { $0.name == "name" })?.valueExpression =
            NSExpression(forConstantValue: "F. Herbert")
        let renamed = uniqueName("Renamed")
        try NSMigrationManager(sourceModel: model, destinationModel: model).migrateStore(
            from: sourceURL, sourceType: NSSQLiteStoreType, options: nil, with: renaming,
            toDestinationURL: sourceURL.deletingLastPathComponent().appendingPathComponent(renamed + ".sqlite"),
            destinationType: NSSQLiteStoreType, destinationOptions: nil)
        #expect(try books(try container(store: renamed).viewContext).compactMap { $0.author?.name } == ["F. Herbert", "F. Herbert"])

        // A store that is not there throws the missing-file error.
        let missing = sourceURL.deletingLastPathComponent().appendingPathComponent(uniqueName("Missing") + ".sqlite")
        var failure: (any Error)?
        do {
            try NSMigrationManager(sourceModel: model, destinationModel: model).migrateStore(
                from: missing, sourceType: NSSQLiteStoreType, options: nil, with: nil,
                toDestinationURL: destinationURL, destinationType: NSSQLiteStoreType, destinationOptions: nil)
        } catch { failure = error }
        #expect(code(of: failure) == NSFileReadNoSuchFileError)
    }

    @Test func inferredMappingsAddAndRemoveEntities() throws {
        let model = _SwiftUIWebCoreDataModel_Library.model
        let empty = NSManagedObjectModel()
        let removing = try NSMappingModel.inferredMappingModel(forSourceModel: model, destinationModel: empty)
        #expect(removing.entityMappings.count == model.entities.count)
        #expect(removing.entityMappings.allSatisfy { $0.mappingType == .removeEntityMappingType && $0.destinationEntityName == nil })
        let adding = try NSMappingModel.inferredMappingModel(forSourceModel: empty, destinationModel: model)
        #expect(adding.entityMappings.allSatisfy { $0.mappingType == .addEntityMappingType && $0.sourceEntityName == nil })
        #expect(adding.entityMappingsByName["AddBook"]?.destinationEntityName == "Book")
    }

    @Test func storeRowsRoundTripThroughJSON() throws {
        let isbn = UUID()
        let published = Date(timeIntervalSinceReferenceDate: 1_000_000)
        let data = _CDStoreData(name: uniqueName("json"), persistent: false)
        data.rows["Book/p1"] = [
            "title": "Dune", "pages": Int64(412), "rating": 4.5, "isRead": true, "published": published,
            "isbn": isbn, "price": Decimal(12.5), "author": _CDRef.one("Author/p1"),
            "chapters": _CDRef.many(["Chapter/p2", "Chapter/p1"], ordered: true),
        ]
        data.rows["Author/p1"] = ["name": "Frank Herbert", "books": _CDRef.many(["Book/p1"], ordered: false)]
        data.counters = ["Book": 1, "Author": 1, "Chapter": 2]

        let copy = _CDStoreData(name: uniqueName("json"), persistent: false)
        try copy.load(from: try data.encoded())
        let row = try #require(copy.rows["Book/p1"])
        #expect(row["title"] as? String == "Dune")
        #expect(row["pages"] as? Int64 == 412)
        #expect(row["rating"] as? Double == 4.5)
        #expect(row["isRead"] as? Bool == true)
        #expect(row["published"] as? Date == published)
        #expect(row["isbn"] as? UUID == isbn)
        #expect(row["price"] as? Decimal == Decimal(12.5))
        if case .one(let key)? = row["author"] as? _CDRef { #expect(key == "Author/p1") } else { Issue.record("author") }
        if case .many(let keys, let ordered)? = row["chapters"] as? _CDRef { #expect(keys == ["Chapter/p2", "Chapter/p1"] && ordered) } else { Issue.record("chapters") }
        #expect(copy.counters == ["Book": 1, "Author": 1, "Chapter": 2])
        #expect(copy.uuid == data.uuid)
        #expect(throws: (any Error).self) { try copy.load(from: "not a store") }
    }

    @Test func childContextsSaveIntoTheirParent() throws {
        let container = try container()
        let child = NSManagedObjectContext(concurrencyType: .mainQueueConcurrencyType)
        child.parent = container.viewContext
        let draft = book("Draft", pages: 10, in: child)
        try child.save()

        // The parent holds the change; the store does not until the parent saves.
        #expect(container.viewContext.hasChanges)
        #expect(try books(container.viewContext).compactMap(\.title) == ["Draft"])
        #expect(try books(container.newBackgroundContext()).isEmpty)
        try container.viewContext.save()
        #expect(try books(container.newBackgroundContext()).compactMap(\.title) == ["Draft"])

        // An edit in the child reaches the parent's object.
        draft.pages = 20
        try child.save()
        #expect(try books(container.viewContext).first?.pages == 20)
    }

    @Test func backgroundSavesReachTheViewContext() async throws {
        let container = try container()
        #expect(try books(container.viewContext).isEmpty)
        try await container.performBackgroundTask { context in
            let book = Book(context: context)
            book.title = "From the background"
            try context.save()
        }
        #expect(try books(container.viewContext).compactMap(\.title) == ["From the background"])

        let background = container.newBackgroundContext()
        try background.performAndWait {
            let found = try books(background)
            found.first?.title = "Edited"
            try background.save()
        }
        #expect(try books(container.viewContext).first?.title == "Edited")
    }

    /// Dime waits on the coordinator's queue before it reads the loaded stores.
    @Test func coordinatorRunsWorkOnItsQueue() async throws {
        let container = try container()
        let coordinator = container.persistentStoreCoordinator
        let loaded = await withCheckedContinuation { continuation in
            coordinator.perform { continuation.resume(returning: !coordinator.persistentStores.isEmpty) }
        }
        #expect(loaded)
        var ran = false
        coordinator.performAndWait { ran = true }
        #expect(ran)
        #expect(coordinator.performAndWait { coordinator.persistentStores.count } == 1)
        // The async form returns the block's value and rethrows its error (issue 553).
        #expect(await coordinator.perform { coordinator.persistentStores.count } == 1)
        struct Failed: Error {}
        await #expect(throws: Failed.self) { try await coordinator.perform { () throws -> Int in throw Failed() } }
    }

    @Test func batchDeletesRemoveStoreRows() throws {
        let container = try container()
        let context = container.viewContext
        book("Short", pages: 50, in: context)
        book("Long", pages: 900, in: context)
        book("Longer", pages: 1200, in: context)
        try context.save()

        let request = NSFetchRequest<NSFetchRequestResult>(entityName: "Book")
        request.predicate = NSPredicate(format: "pages > 100")
        let delete = NSBatchDeleteRequest(fetchRequest: request)
        delete.resultType = .resultTypeObjectIDs
        let result = try context.execute(delete) as? NSBatchDeleteResult
        #expect((result?.result as? [NSManagedObjectID])?.count == 2)
        #expect(try books(context).compactMap(\.title) == ["Short"])
    }

    // Dime keeps a history token and fetches what its extensions saved after it: a page has no
    // other process writing its stores, so there are no such transactions.
    @Test func persistentHistoryHasNoOtherWriters() throws {
        let container = try container()
        let context = container.viewContext
        let token = container.persistentStoreCoordinator.currentPersistentHistoryToken(fromStores: nil)
        #expect(token != nil)
        let request = NSPersistentHistoryChangeRequest.fetchHistory(after: token)
        request.fetchRequest = NSPersistentHistoryTransaction.fetchRequest
        let result = try context.execute(request) as? NSPersistentHistoryResult
        #expect((result?.result as? [NSPersistentHistoryTransaction])?.isEmpty == true)
        let deleted = try context.execute(NSPersistentHistoryChangeRequest.deleteHistory(before: token)) as? NSPersistentHistoryResult
        #expect(deleted != nil)
    }

    // Dime merges only what its widget saved: it filters the history by the transaction's
    // author, a key path it names with `#keyPath` where there is an Objective-C runtime.
    @Test func historyFiltersByAuthor() throws {
        let container = try container()
        let context = container.viewContext
        let token = container.persistentStoreCoordinator.currentPersistentHistoryToken(fromStores: nil)
        #if canImport(ObjectiveC)
        let key = #keyPath(NSPersistentHistoryTransaction.author)
        #else
        let key = "author"
        #endif
        #expect(key == "author")
        let request = NSPersistentHistoryChangeRequest.fetchHistory(after: token)
        let fetch = try #require(NSPersistentHistoryTransaction.fetchRequest)
        fetch.predicate = NSPredicate(format: "%K == %@", key, "widget")
        request.fetchRequest = fetch
        let result = try context.execute(request) as? NSPersistentHistoryResult
        #expect((result?.result as? [NSPersistentHistoryTransaction])?.isEmpty == true)
    }

    // An app checks a store's metadata before it loads it (Dime's migration check): a store that
    // exists answers its type and identifier, and a URL with no store there throws.
    @Test func storeMetadataNeedsAStoreThere() throws {
        let container = try container(store: uniqueName("Metadata"))
        let store = try #require(container.persistentStoreCoordinator.persistentStores.first)
        let url = try #require(store.url)
        let metadata = try NSPersistentStoreCoordinator.metadataForPersistentStore(ofType: NSSQLiteStoreType, at: url)
        #expect(metadata[NSStoreTypeKey] as? String == NSSQLiteStoreType)
        #expect(metadata[NSStoreUUIDKey] as? String == store.identifier)
        let missing = URL(fileURLWithPath: "/tmp/\(uniqueName("missing")).sqlite")
        let error = #expect(throws: (any Error).self) {
            try NSPersistentStoreCoordinator.metadataForPersistentStore(ofType: NSSQLiteStoreType, at: missing)
        }
        #expect(code(of: error) == NSFileReadNoSuchFileError)
        #expect(throws: (any Error).self) {
            try NSPersistentStoreCoordinator.metadataForPersistentStore(ofType: NSInMemoryStoreType, at: URL(fileURLWithPath: "/dev/null"))
        }
    }

    // MARK: SwiftUI

    struct BookTitles: View {
        @FetchRequest(sortDescriptors: [NSSortDescriptor(keyPath: \Book.title, ascending: true)]) private var books: FetchedResults<Book>
        var body: some View {
            VStack { ForEach(books) { Text($0.title ?? "") } }
        }
    }

    /// Sorted by Foundation's SortDescriptor, as apps written for iOS 15 and later do.
    struct BookTitlesReversed: View {
        @FetchRequest(sortDescriptors: [SortDescriptor(\.title, order: .reverse)]) private var books: FetchedResults<Book>
        var body: some View {
            VStack { ForEach(books) { Text($0.title ?? "") } }
        }
    }

    /// Keeps the results a body read, so a test can sort them as an app's code does.
    final class ResultsBox { var books: FetchedResults<Book>? }

    /// Re-sorted through the results' Foundation sort descriptors (Umbrella's `CDListQuery`).
    struct BookTitlesResortable: View {
        @FetchRequest(sortDescriptors: [SortDescriptor(\.title)]) private var books: FetchedResults<Book>
        let box: ResultsBox
        var body: some View {
            let _ = { box.books = books }()
            VStack { ForEach(books) { Text($0.title ?? "") } }
        }
    }

    struct ReadingList: View {
        @SectionedFetchRequest(sectionIdentifier: \Book.isRead, sortDescriptors: [NSSortDescriptor(key: "isRead", ascending: true), NSSortDescriptor(key: "title", ascending: true)])
        private var sections: SectionedFetchResults<Bool, Book>
        var body: some View {
            VStack {
                ForEach(sections) { section in
                    Text("\(section.id ? "read" : "unread"): \(section.compactMap(\.title).joined(separator: ","))")
                }
            }
        }
    }

    private func texts(_ runtime: Runtime) -> [String] {
        runtime.root.descendants(where: { $0 is TextNode }).compactMap { ($0 as? TextNode)?.view.resolvedString }
    }

    @Test func fetchRequestFollowsInsertsAndSaves() async throws {
        let container = try container()
        let runtime = Runtime()
        runtime.mount(BookTitles().environment(\.managedObjectContext, container.viewContext))
        runtime.layout(in: CGSize(width: 320, height: 400))
        #expect(texts(runtime) == [])

        // An insert in the view context shows in the same turn.
        book("Dune", in: container.viewContext)
        runtime.layout(in: CGSize(width: 320, height: 400))
        #expect(texts(runtime) == ["Dune"])

        // A background context's save shows once the main actor takes it.
        let background = container.newBackgroundContext()
        try background.performAndWait {
            book("Beloved", in: background)
            try background.save()
        }
        await settled { runtime.layout(in: CGSize(width: 320, height: 400)); return texts(runtime).count == 2 }
        #expect(texts(runtime) == ["Beloved", "Dune"])

        // A property set on a shown object re-renders it.
        try books(container.viewContext).first { $0.title == "Dune" }?.title = "Emma"
        runtime.layout(in: CGSize(width: 320, height: 400))
        #expect(texts(runtime) == ["Beloved", "Emma"])
    }

    @Test func fetchRequestSortsBySortDescriptors() throws {
        let container = try container()
        book("Dune", in: container.viewContext)
        book("Beloved", in: container.viewContext)
        book("Emma", in: container.viewContext)
        let runtime = Runtime()
        runtime.mount(BookTitlesReversed().environment(\.managedObjectContext, container.viewContext))
        runtime.layout(in: CGSize(width: 320, height: 400))
        #expect(texts(runtime) == ["Emma", "Dune", "Beloved"])
    }

    @Test func fetchedResultsSortBySortDescriptors() throws {
        let container = try container()
        book("Dune", in: container.viewContext)
        book("Beloved", in: container.viewContext)
        book("Emma", in: container.viewContext)
        let box = ResultsBox()
        let runtime = Runtime()
        runtime.mount(BookTitlesResortable(box: box).environment(\.managedObjectContext, container.viewContext))
        runtime.layout(in: CGSize(width: 320, height: 400))
        #expect(texts(runtime) == ["Beloved", "Dune", "Emma"])
        // The descriptors read back equal to the ones the request was made with.
        #expect(box.books?.sortDescriptors == [SortDescriptor(\Book.title)])
        box.books?.sortDescriptors = [SortDescriptor(\Book.title, order: .reverse)]
        runtime.layout(in: CGSize(width: 320, height: 400))
        #expect(texts(runtime) == ["Emma", "Dune", "Beloved"])
        #expect(box.books?.sortDescriptors == [SortDescriptor(\Book.title, order: .reverse)])
        // A descriptor made from a Core Data one sorts as that one does.
        let byKey = try #require(SortDescriptor(NSSortDescriptor(key: "title", ascending: false), comparing: Book.self))
        #expect(byKey.order == .reverse)
        #expect(try books(container.viewContext).sorted { byKey.compare($0, $1) == .orderedAscending }.compactMap(\.title) == ["Emma", "Dune", "Beloved"])
        #expect(SortDescriptor(NSSortDescriptor(key: nil, ascending: true), comparing: Book.self) == nil)
    }

    @Test func predicatesAndSortDescriptorsCompareByValue() {
        // A configuration that holds them is `Equatable`, as on Apple platforms.
        struct Configuration: Equatable {
            var predicate: NSPredicate?
            var sortDescriptors: [SortDescriptor<Book>] = []
        }
        #expect(NSPredicate(format: "pages > %d", 100) == NSPredicate(format: "pages > %d", 100))
        #expect(NSPredicate(format: "pages > %d", 100) != NSPredicate(format: "pages > %d", 200))
        let block = NSPredicate { _, _ in true }
        #expect(block == block && block != NSPredicate { _, _ in true })
        #expect(Set([NSPredicate(format: "title == 'Dune'"), NSPredicate(format: "title == 'Dune'")]).count == 1)
        #expect(Configuration(predicate: NSPredicate(value: false), sortDescriptors: [SortDescriptor(\.title)])
                == Configuration(predicate: NSPredicate(value: false), sortDescriptors: [SortDescriptor(\.title)]))
        #expect(SortDescriptor(\Book.title) != SortDescriptor(\Book.title, order: .reverse))
        #expect(SortDescriptor(\Book.pages) != SortDescriptor(\Book.rating))
        #expect(Set([SortDescriptor(\Book.pages), SortDescriptor(\Book.pages)]).count == 1)
    }

    @Test func sectionedFetchRequestGroupsResults() throws {
        let container = try container()
        let context = container.viewContext
        book("Dune", in: context).isRead = true
        book("Emma", in: context)
        book("Beloved", in: context).isRead = true
        let runtime = Runtime()
        runtime.mount(ReadingList().environment(\.managedObjectContext, context))
        runtime.layout(in: CGSize(width: 320, height: 400))
        #expect(texts(runtime) == ["unread: Emma", "read: Beloved,Dune"])
    }

    final class SectionsBox {
        var sections: SectionedFetchResults<Bool, Book>?
        var configuration: Binding<SectionedFetchRequest<Bool, Book>.Configuration>?
    }

    /// Regrouped through the results' section identifier and the request's configuration.
    struct RegroupableReadingList: View {
        @SectionedFetchRequest(sectionIdentifier: \Book.isRead, sortDescriptors: [SortDescriptor(\Book.title)])
        private var sections: SectionedFetchResults<Bool, Book>
        let box: SectionsBox
        var body: some View {
            let _ = { box.sections = sections; box.configuration = $sections }()
            VStack {
                ForEach(sections) { section in
                    Text("\(section.id ? "yes" : "no"): \(section.compactMap(\.title).joined(separator: ","))")
                }
            }
        }
    }

    @Test func sectionedResultsRegroupThroughTheirConfiguration() throws {
        let container = try container()
        let context = container.viewContext
        let dune = book("Dune", in: context)
        dune.isRead = true
        dune.pages = 400
        book("Emma", in: context).pages = 200
        let beloved = book("Beloved", in: context)
        beloved.isRead = true
        beloved.pages = 100
        let box = SectionsBox()
        let runtime = Runtime()
        runtime.mount(RegroupableReadingList(box: box).environment(\.managedObjectContext, context))
        runtime.layout(in: CGSize(width: 320, height: 400))
        #expect(texts(runtime) == ["yes: Beloved,Dune", "no: Emma"])
        #expect(box.sections?.sectionIdentifier == \Book.isRead)
        #expect(box.configuration?.wrappedValue.sortDescriptors == [SortDescriptor(\Book.title)])

        // Setting the results' section identifier regroups them.
        box.sections?.sectionIdentifier = \Book._isLong
        runtime.layout(in: CGSize(width: 320, height: 400))
        #expect(texts(runtime) == ["no: Beloved,Emma", "yes: Dune"])
        #expect(box.sections?.sectionIdentifier == \Book._isLong)

        // So does the configuration, with its predicate.
        box.configuration?.wrappedValue.sectionIdentifier = \Book.isRead
        box.configuration?.wrappedValue.nsPredicate = NSPredicate(format: "pages > %d", 150)
        runtime.layout(in: CGSize(width: 320, height: 400))
        #expect(texts(runtime) == ["yes: Dune", "no: Emma"])
        #expect(box.configuration?.wrappedValue.sectionIdentifier == \Book.isRead)
    }

    @Test func actionsReadTheResultsOfTheLatestBody() throws {
        let container = try container()
        let runtime = Runtime()
        let size = CGSize(width: 320, height: 400)
        runtime.mount(Numbered().environment(\.managedObjectContext, container.viewContext))
        runtime.layout(in: size)
        func add() {
            let frame = runtime.probeFrames["add"]!
            runtime.pointerDown(at: CGPoint(x: frame.midX, y: frame.midY))
            runtime.pointerUp(at: CGPoint(x: frame.midX, y: frame.midY))
            runtime.layout(in: size)
        }
        // The action inserts before it reads the count, and still reads the count it rendered.
        add()
        #expect(texts(runtime).filter { $0.hasPrefix("Book") } == ["Book 1"])
        add()
        #expect(texts(runtime).filter { $0.hasPrefix("Book") } == ["Book 1", "Book 2"])
    }

    @Test func managedObjectsAreIdentifiableByIdentity() throws {
        let context = try container().viewContext
        let dune = book("Dune", in: context)
        let emma = book("Emma", in: context)
        #expect(dune.id == ObjectIdentifier(dune))
        #expect(dune.id != emma.id)
        // `ForEach` over fetched results needs no `id:`, as on Apple platforms.
        let runtime = Runtime()
        runtime.mount(Shelf().environment(\.managedObjectContext, context))
        runtime.layout(in: CGSize(width: 320, height: 400))
        #expect(texts(runtime) == ["Dune", "Emma"])
    }

    /// Sync monitors read CloudKit events from the container's notification; nothing syncs here,
    /// but an event posted the way Core Data posts one reads back as on Apple platforms.
    @Test func cloudKitEventsReadFromTheNotification() {
        #expect(NSPersistentCloudKitContainer.eventChangedNotification.rawValue == "NSPersistentCloudKitContainerEventChangedNotification")
        #expect(NSPersistentCloudKitContainer.EventType.import.rawValue == 1)
        let start = Date(timeIntervalSince1970: 100)
        let event = NSPersistentCloudKitContainer.Event(storeIdentifier: "store", type: .export, startDate: start,
                                                        endDate: start.addingTimeInterval(2), succeeded: true)
        let notification = Notification(name: NSPersistentCloudKitContainer.eventChangedNotification, object: nil,
                                        userInfo: [NSPersistentCloudKitContainer.eventNotificationUserInfoKey: event])
        let read = notification.userInfo?[NSPersistentCloudKitContainer.eventNotificationUserInfoKey] as? NSPersistentCloudKitContainer.Event
        #expect(read?.type == .export)
        #expect(read?.succeeded == true)
        #expect(read?.endDate == start.addingTimeInterval(2))
        #expect(read?.error == nil)
        #expect(event.description.contains("type: Export"))
    }

    /// A CloudKit container's stores load as any container's do; its sync is a stub only, which
    /// warns once in the console, as does making its CloudKit schema.
    @Test func aCloudKitContainersSyncIsAStub() throws {
        let container = NSPersistentCloudKitContainer(name: "Library", managedObjectModel: _SwiftUIWebCoreDataModel_Library.model)
        container.persistentStoreDescriptions.first?.url = URL(fileURLWithPath: "/dev/null")
        var failure: (any Error)?
        container.loadPersistentStores { _, error in failure = error }
        #expect(failure == nil)
        #expect(_WebStub.hasWarned("NSPersistentCloudKitContainer"))
        try container.initializeCloudKitSchema(options: [.dryRun])
        #expect(_WebStub.hasWarned("NSPersistentCloudKitContainer.initializeCloudKitSchema(options:)"))
    }

    /// The schema options take Apple's raw values and Hipstapaper's `[.printSchema]` call.
    @Test func cloudKitSchemaOptionsAreAnOptionSet() {
        let options: NSPersistentCloudKitContainerSchemaInitializationOptions = [.printSchema, .dryRun]
        #expect(options.contains(.printSchema) && options.contains(.dryRun))
        #expect(NSPersistentCloudKitContainerSchemaInitializationOptions.dryRun.rawValue == 2)
        #expect(NSPersistentCloudKitContainerSchemaInitializationOptions.printSchema.rawValue == 4)
        let initialize: (NSPersistentCloudKitContainer) throws -> Void = { try $0.initializeCloudKitSchema(options: [.printSchema]) }
        _ = initialize
    }

    // MARK: Fetched results controllers

    /// A controller's results, in sections by author, with the index paths UIKit reads.
    @Test func fetchedResultsControllerSplitsResultsIntoSections() throws {
        let context = try container().viewContext
        let austen = author("Jane Austen", in: context), herbert = author("Frank Herbert", in: context)
        let emma = book("Emma", author: austen, in: context)
        let dune = book("Dune", author: herbert, in: context)
        let persuasion = book("Persuasion", author: austen, in: context)
        try context.save()

        let request = NSFetchRequest<Book>(entityName: "Book")
        request.sortDescriptors = [NSSortDescriptor(key: "author.name", ascending: true), NSSortDescriptor(key: "title", ascending: true)]
        let controller = NSFetchedResultsController(fetchRequest: request, managedObjectContext: context, sectionNameKeyPath: "author.name", cacheName: nil)
        #expect(controller.fetchedObjects == nil)
        try controller.performFetch()
        #expect(controller.fetchedObjects == [dune, emma, persuasion])
        #expect(controller.sections?.map(\.name) == ["Frank Herbert", "Jane Austen"])
        #expect(controller.sections?.map(\.numberOfObjects) == [1, 2])
        #expect(controller.sectionIndexTitles == ["F", "J"])
        #expect(controller.object(at: IndexPath(indexes: [1, 1])) === persuasion)
        #expect(controller.indexPath(forObject: emma) == IndexPath(indexes: [1, 0]))
        #expect(controller.section(forSectionIndexTitle: "J", at: 0) == 1)
    }

    /// The delegate hears of an insert, a change that moves a book, an update in place and a
    /// delete, each between `controllerWillChangeContent` and `controllerDidChangeContent`,
    /// with the controller's results already current (as an app's
    /// `controller.fetchedObjects as? [Book]` reads them).
    @Test func fetchedResultsControllerTellsItsDelegateWhatChanged() async throws {
        let context = try container().viewContext
        book("Dune", in: context)
        let emma = book("Emma", in: context)
        try context.save()

        let request = NSFetchRequest<Book>(entityName: "Book")
        request.sortDescriptors = [NSSortDescriptor(key: "title", ascending: true)]
        let controller = NSFetchedResultsController(fetchRequest: request, managedObjectContext: context, sectionNameKeyPath: nil, cacheName: nil)
        let log = ChangeLog()
        controller.delegate = log
        try controller.performFetch()
        #expect(controller.sections?.map(\.name) == [""])

        // Saved: the delegate hears at the save.
        book("Anathem", in: context)
        try context.save()
        #expect(log.events == ["will", "insert nil [0, 0] Anathem", "did Anathem Dune Emma"])

        // A changed title that sorts elsewhere is a move; heard once the context processes its
        // pending changes.
        log.events = []
        emma.title = "Brave New World"
        context.processPendingChanges()
        #expect(log.events == ["will", "move [0, 2] [0, 1] Brave New World", "did Anathem Brave New World Dune"])

        // A change in place is an update; unsaved, it is heard on the next turn.
        log.events = []
        emma.pages = 300
        await settled { !log.events.isEmpty }
        #expect(log.events == ["will", "update [0, 1] nil Brave New World", "did Anathem Brave New World Dune"])

        log.events = []
        context.delete(emma)
        try context.save()
        #expect(log.events == ["will", "delete [0, 1] nil Brave New World", "did Anathem Dune"])
        #expect(controller.fetchedObjects?.map(\.title) == ["Anathem", "Dune"])
    }

    /// A section that appears or empties is a section change.
    @Test func fetchedResultsControllerReportsSectionChanges() throws {
        let context = try container().viewContext
        let herbert = author("Frank Herbert", in: context)
        let dune = book("Dune", author: herbert, in: context)
        try context.save()
        let request = NSFetchRequest<Book>(entityName: "Book")
        request.sortDescriptors = [NSSortDescriptor(key: "author.name", ascending: true)]
        let controller = NSFetchedResultsController(fetchRequest: request, managedObjectContext: context, sectionNameKeyPath: "author.name", cacheName: nil)
        let log = ChangeLog()
        controller.delegate = log
        try controller.performFetch()

        book("Emma", author: author("Jane Austen", in: context), in: context)
        try context.save()
        #expect(log.sections == ["insert 1 Jane Austen"])
        log.sections = []
        context.delete(dune)
        try context.save()
        #expect(log.sections == ["delete 0 Frank Herbert"])
        #expect(controller.sections?.map(\.name) == ["Jane Austen"])
    }

    /// Generated root entities' classes are `Identifiable` (Xcode's codegen declares it), and a
    /// subentity's class inherits the conformance.
    @Test func generatedClassesAreIdentifiable() throws {
        let context = try container().viewContext
        let ebook = Ebook(context: context)
        let identified: any Identifiable = ebook
        #expect(identified.id as? ObjectIdentifier == ObjectIdentifier(ebook))
    }
}

/// Records what a fetched results controller tells its delegate.
private final class ChangeLog: NSFetchedResultsControllerDelegate {
    var events: [String] = []
    var sections: [String] = []

    func controllerWillChangeContent(_ controller: NSFetchedResultsController<NSFetchRequestResult>) {
        events.append("will")
    }

    func controller(_ controller: NSFetchedResultsController<NSFetchRequestResult>, didChange anObject: Any, at indexPath: IndexPath?, for type: NSFetchedResultsChangeType, newIndexPath: IndexPath?) {
        let name = [.insert: "insert", .delete: "delete", .move: "move", .update: "update"][type] ?? "?"
        let title = (anObject as? Book)?.title ?? "?"
        events.append("\(name) \(indexPath.map { "\(Array($0))" } ?? "nil") \(newIndexPath.map { "\(Array($0))" } ?? "nil") \(title)")
    }

    func controller(_ controller: NSFetchedResultsController<NSFetchRequestResult>, didChange sectionInfo: NSFetchedResultsSectionInfo, atSectionIndex sectionIndex: Int, for type: NSFetchedResultsChangeType) {
        sections.append("\(type == .insert ? "insert" : "delete") \(sectionIndex) \(sectionInfo.name)")
    }

    func controllerDidChangeContent(_ controller: NSFetchedResultsController<NSFetchRequestResult>) {
        let titles = (controller.fetchedObjects as? [Book])?.compactMap(\.title) ?? []
        events.append((["did"] + titles).joined(separator: " "))
    }
}

/// Adds a book named for the count shown, inserting before reading the count (as an app's
/// `Note(context:)` then `note.text = "Note \(notes.count + 1)"` does).
private struct Numbered: View {
    @Environment(\.managedObjectContext) private var context
    @FetchRequest(sortDescriptors: [NSSortDescriptor(key: "title", ascending: true)]) private var books: FetchedResults<Book>
    var body: some View {
        VStack {
            ForEach(books) { Text($0.title ?? "") }
            Button("Add") {
                let book = Book(context: context)
                book.title = "Book \(books.count + 1)"
            }._probe("add")
        }
    }
}

/// A list of every book by title, with `ForEach` keyed by the objects themselves.
private struct Shelf: View {
    @FetchRequest(sortDescriptors: [NSSortDescriptor(key: "title", ascending: true)]) private var books: FetchedResults<Book>
    var body: some View {
        VStack { ForEach(books) { Text($0.title ?? "") } }
    }
}

extension Book {
    /// Over 300 pages (a computed section identifier).
    var _isLong: Bool { pages > 300 }
}
