// Observers (SwiftData, iOS 27): a ResultsObserver keeps a fetch's results, and their sections,
// up to date as contexts of the container save; a HistoryObserver counts the saves whose history
// transactions touch the models and authors it watches. Both are Observable, so a view that reads
// `results` or `eventCounter` updates when they change.
import WebFoundation
import Observation

/// A collection that provides the results of a completed fetch.
public struct FetchResultsCollection<Element>: RandomAccessCollection {
    private let elements: [Element]
    init(_ elements: [Element]) { self.elements = elements }
    public var startIndex: Int { 0 }
    public var endIndex: Int { elements.count }
    public subscript(position: Int) -> Element { elements[position] }
}

extension FetchResultsCollection: Sendable where Element: Sendable {}

extension ModelContext {
    /// The models the descriptor selects, as a collection. Every model is already in memory here,
    /// so `batchSize` changes nothing.
    public func fetch<T: PersistentModel>(_ descriptor: FetchDescriptor<T>, batchSize: Int) throws -> FetchResultsCollection<T> {
        FetchResultsCollection(try fetch(descriptor))
    }
}

/// A weak reference a context's observer can hold across isolation.
private final class _WeakObserver<Object: AnyObject>: @unchecked Sendable {
    weak var object: Object?
    init(_ object: Object) { self.object = object }
}

/// Observes and tracks changes to a collection of persistent models in a model context.
public final class ResultsObserver<Element: PersistentModel, SectionTitle: Hashable>: Observable, CustomDebugStringConvertible {
    private let registrar = ObservationRegistrar()
    /// The model context from which models are fetched.
    public let modelContext: ModelContext
    /// The key path on the element used to determine section grouping.
    public let sectionBy: PartialKeyPath<Element>?
    private let sectionSort: SortDescriptor<Element>?
    private let sectionTitle: ((Element) -> SectionTitle)?
    private var descriptor: FetchDescriptor<Element>
    private var storedResults: FetchResultsCollection<Element>
    private var storedSections: SectionedResults<Element, SectionTitle>?
    private var stop: (@Sendable () -> Void)?

    private init(descriptor: FetchDescriptor<Element>, context: ModelContext, sectionBy: PartialKeyPath<Element>?,
                 sectionSort: SortDescriptor<Element>?, sectionTitle: ((Element) -> SectionTitle)?) throws {
        modelContext = context
        self.sectionBy = sectionBy
        self.sectionSort = sectionSort
        self.sectionTitle = sectionTitle
        self.descriptor = descriptor
        storedResults = FetchResultsCollection([])
        self.descriptor.sortBy = withSectionFirst(descriptor.sortBy)
        try refetch()
        let weak = _WeakObserver(self)
        let end = context.observe { _ in try? weak.object?.refetch() }
        stop = { end() }
    }

    deinit { stop?() }

    /// The section's sort first (the results stay contiguous within each section), unless it is
    /// already first.
    private func withSectionFirst(_ sorts: [SortDescriptor<Element>]) -> [SortDescriptor<Element>] {
        guard let sectionSort else { return sorts }
        if let first = sorts.first, first.keyPath == sectionSort.keyPath { return sorts }
        return [sectionSort] + sorts
    }

    private func refetch() throws {
        let fetched = try modelContext.fetch(descriptor)
        registrar.withMutation(of: self, keyPath: \.results) { storedResults = FetchResultsCollection(fetched) }
        if let sectionTitle {
            registrar.withMutation(of: self, keyPath: \.sections) { storedSections = SectionedResults(fetched, title: sectionTitle) }
        }
    }

    /// The fetch descriptor used to query the model context.
    public var fetchDescriptor: FetchDescriptor<Element> {
        registrar.access(self, keyPath: \.fetchDescriptor)
        return descriptor
    }

    /// The predicate used to filter which models are included; setting it refetches at once.
    public var filterBy: WebFoundation.Predicate<Element>? {
        get {
            registrar.access(self, keyPath: \.fetchDescriptor)
            return descriptor.predicate
        }
        set {
            registrar.withMutation(of: self, keyPath: \.fetchDescriptor) { descriptor.predicate = newValue }
            try? refetch()
        }
    }

    /// The sort descriptors used to order the results; setting them refetches at once, with the
    /// section's sort put back first.
    public var sortBy: [SortDescriptor<Element>] {
        get {
            registrar.access(self, keyPath: \.fetchDescriptor)
            return descriptor.sortBy
        }
        set {
            let sorts = withSectionFirst(newValue)
            registrar.withMutation(of: self, keyPath: \.fetchDescriptor) { descriptor.sortBy = sorts }
            try? refetch()
        }
    }

    /// The current collection of fetched models matching the fetch criteria.
    public var results: FetchResultsCollection<Element> {
        get {
            registrar.access(self, keyPath: \.results)
            return storedResults
        }
        set { registrar.withMutation(of: self, keyPath: \.results) { storedResults = newValue } }
    }

    /// The sections of the current results, grouped by `sectionBy`; nil without a section key path.
    public var sections: SectionedResults<Element, SectionTitle>? {
        get {
            registrar.access(self, keyPath: \.sections)
            return storedSections
        }
        set { registrar.withMutation(of: self, keyPath: \.sections) { storedSections = newValue } }
    }

    /// The element at the index path (section, item), or nil without sections or out of bounds.
    public func element(at indexPath: IndexPath) -> Element? {
        guard let sections, indexPath.count == 2, sections.indices.contains(indexPath[0]) else { return nil }
        let section = sections[indexPath[0]]
        return section.indices.contains(indexPath[1]) ? section[indexPath[1]] : nil
    }

    /// The index path (section, item) of the element in the sections, or nil.
    public func indexPath(for element: Element) -> IndexPath? {
        guard let sections else { return nil }
        for (sectionIndex, section) in sections.enumerated() {
            if let item = section.firstIndex(where: { $0 === element }) { return IndexPath(indexes: [sectionIndex, item]) }
        }
        return nil
    }

    public var debugDescription: String {
        "ResultsObserver<\(Element.self), \(SectionTitle.self)>(\(storedResults.count) results\(storedSections.map { ", \($0.count) sections" } ?? ""))"
    }
}

extension ResultsObserver where SectionTitle == Never {
    /// An unsectioned observer of the descriptor's models in the context.
    public convenience init(fetchDescriptor: FetchDescriptor<Element> = FetchDescriptor<Element>(), modelContext: ModelContext,
                            isolation: isolated (any Actor)? = #isolation) throws {
        try self.init(descriptor: fetchDescriptor, context: modelContext, sectionBy: nil, sectionSort: nil, sectionTitle: nil)
    }

    /// An unsectioned observer of the descriptor's models, in a new context of the container.
    public convenience init(fetchDescriptor: FetchDescriptor<Element> = FetchDescriptor<Element>(), modelContainer: ModelContainer,
                            isolation: isolated (any Actor)? = #isolation) throws {
        try self.init(descriptor: fetchDescriptor, context: ModelContext(modelContainer), sectionBy: nil, sectionSort: nil, sectionTitle: nil)
    }

    /// An unsectioned observer of the models the predicate accepts, in the order given.
    public convenience init(filterBy: WebFoundation.Predicate<Element>? = nil, sortBy: [SortDescriptor<Element>]? = nil,
                            modelContext: ModelContext, isolation: isolated (any Actor)? = #isolation) throws {
        try self.init(descriptor: FetchDescriptor(predicate: filterBy, sortBy: sortBy ?? []), context: modelContext,
                      sectionBy: nil, sectionSort: nil, sectionTitle: nil)
    }

    /// An unsectioned observer of the models the predicate accepts, in a new context of the container.
    public convenience init(filterBy: WebFoundation.Predicate<Element>? = nil, sortBy: [SortDescriptor<Element>]? = nil,
                            modelContainer: ModelContainer, isolation: isolated (any Actor)? = #isolation) throws {
        try self.init(descriptor: FetchDescriptor(predicate: filterBy, sortBy: sortBy ?? []), context: ModelContext(modelContainer),
                      sectionBy: nil, sectionSort: nil, sectionTitle: nil)
    }
}

extension ResultsObserver where SectionTitle == String {
    private convenience init(_ descriptor: FetchDescriptor<Element>, _ context: ModelContext, _ keyPath: KeyPath<Element, String>) throws {
        try self.init(descriptor: descriptor, context: context, sectionBy: keyPath, sectionSort: SortDescriptor(keyPath),
                      sectionTitle: { $0[keyPath: keyPath] })
    }

    /// Models whose section value is nil share the section titled "".
    private convenience init(_ descriptor: FetchDescriptor<Element>, _ context: ModelContext, _ keyPath: KeyPath<Element, String?>) throws {
        try self.init(descriptor: descriptor, context: context, sectionBy: keyPath, sectionSort: SortDescriptor(keyPath),
                      sectionTitle: { $0[keyPath: keyPath] ?? "" })
    }

    public convenience init(fetchDescriptor: FetchDescriptor<Element> = FetchDescriptor<Element>(), sectionBy: KeyPath<Element, String>,
                            modelContext: ModelContext, isolation: isolated (any Actor)? = #isolation) throws {
        try self.init(fetchDescriptor, modelContext, sectionBy)
    }

    public convenience init(fetchDescriptor: FetchDescriptor<Element> = FetchDescriptor<Element>(), sectionBy: KeyPath<Element, String?>,
                            modelContext: ModelContext, isolation: isolated (any Actor)? = #isolation) throws {
        try self.init(fetchDescriptor, modelContext, sectionBy)
    }

    public convenience init(fetchDescriptor: FetchDescriptor<Element> = FetchDescriptor<Element>(), sectionBy: KeyPath<Element, String>,
                            modelContainer: ModelContainer, isolation: isolated (any Actor)? = #isolation) throws {
        try self.init(fetchDescriptor, ModelContext(modelContainer), sectionBy)
    }

    public convenience init(fetchDescriptor: FetchDescriptor<Element> = FetchDescriptor<Element>(), sectionBy: KeyPath<Element, String?>,
                            modelContainer: ModelContainer, isolation: isolated (any Actor)? = #isolation) throws {
        try self.init(fetchDescriptor, ModelContext(modelContainer), sectionBy)
    }

    public convenience init(filterBy: WebFoundation.Predicate<Element>? = nil, sortBy: [SortDescriptor<Element>]? = nil,
                            sectionBy: KeyPath<Element, String>, modelContext: ModelContext,
                            isolation: isolated (any Actor)? = #isolation) throws {
        try self.init(FetchDescriptor(predicate: filterBy, sortBy: sortBy ?? []), modelContext, sectionBy)
    }

    public convenience init(filterBy: WebFoundation.Predicate<Element>? = nil, sortBy: [SortDescriptor<Element>]? = nil,
                            sectionBy: KeyPath<Element, String?>, modelContext: ModelContext,
                            isolation: isolated (any Actor)? = #isolation) throws {
        try self.init(FetchDescriptor(predicate: filterBy, sortBy: sortBy ?? []), modelContext, sectionBy)
    }

    public convenience init(filterBy: WebFoundation.Predicate<Element>? = nil, sortBy: [SortDescriptor<Element>]? = nil,
                            sectionBy: KeyPath<Element, String>, modelContainer: ModelContainer,
                            isolation: isolated (any Actor)? = #isolation) throws {
        try self.init(FetchDescriptor(predicate: filterBy, sortBy: sortBy ?? []), ModelContext(modelContainer), sectionBy)
    }

    public convenience init(filterBy: WebFoundation.Predicate<Element>? = nil, sortBy: [SortDescriptor<Element>]? = nil,
                            sectionBy: KeyPath<Element, String?>, modelContainer: ModelContainer,
                            isolation: isolated (any Actor)? = #isolation) throws {
        try self.init(FetchDescriptor(predicate: filterBy, sortBy: sortBy ?? []), ModelContext(modelContainer), sectionBy)
    }
}

/// Monitors a model container's stores and counts the saves whose history transactions are
/// relevant: they change one of the observed model types (any, when none are given) and were
/// written by one of the authors (any, when none are given).
public final class HistoryObserver: Observable, CustomDebugStringConvertible {
    private let registrar = ObservationRegistrar()
    /// The model container whose data stores this observer monitors for changes.
    public let modelContainer: ModelContainer
    /// The model types that the observer filters for when evaluating history transactions.
    public let observedModels: [any PersistentModel.Type]
    /// The transaction authors that the observer filters for when evaluating history transactions.
    public let authors: Set<String>
    private let observedEntities: Set<String>
    /// The last transaction seen in each store, by store identifier.
    private var positions: [String: Int64]
    private var counter = 0
    private var stop: (@Sendable () -> Void)?

    /// A history observer that reports relevant changes through `eventCounter`. Without tokens it
    /// starts after the store's latest transaction; with them, after each store's token.
    public convenience init(historyTokens: [String: any HistoryToken]? = nil, observedModels: [any PersistentModel.Type] = [],
                            authors: Set<String> = [], modelContainer: ModelContainer,
                            isolation: isolated (any Actor)? = #isolation) throws {
        self.init(historyTokens, observedModels, authors, modelContainer)
    }

    private init(_ tokens: [String: any HistoryToken]?, _ observedModels: [any PersistentModel.Type], _ authors: Set<String>,
                 _ container: ModelContainer) {
        modelContainer = container
        self.observedModels = observedModels
        self.authors = authors
        observedEntities = Set(observedModels.map { $0._entityName })
        let store = container.store
        if let tokens {
            positions = tokens.compactMapValues { ($0 as? DefaultHistoryToken)?.transaction }
        } else {
            positions = [store.name: store.history.last?.transactionIdentifier ?? 0]
        }
        let weak = _WeakObserver(self)
        let end = store.watchSaves { weak.object?.storeDidSave() }
        stop = { end() }
    }

    deinit { stop?() }

    /// A save landed: the transactions after this observer's position that it cares about.
    private func storeDidSave() {
        let store = modelContainer.store
        let after = positions[store.name] ?? .min
        let fresh = store.history.filter { $0.transactionIdentifier > after }
        guard let last = fresh.last else { return }
        positions[store.name] = last.transactionIdentifier
        if fresh.contains(where: isRelevant) {
            registrar.withMutation(of: self, keyPath: \.eventCounter) { counter += 1 }
        }
    }

    private func isRelevant(_ transaction: DefaultHistoryTransaction) -> Bool {
        if !authors.isEmpty, !authors.contains(transaction.author ?? "") { return false }
        if observedEntities.isEmpty { return true }
        return transaction.changes.contains { observedEntities.contains($0.changedPersistentIdentifier.entityName) }
    }

    /// A counter that increments each time the observer detects relevant changes.
    public var eventCounter: Int {
        registrar.access(self, keyPath: \.eventCounter)
        return counter
    }

    public var debugDescription: String { "HistoryObserver(eventCounter: \(counter), observedModels: \(observedModels.map { "\($0)" }))" }
}

// MARK: - Context notifications, identifiers and enumeration

extension ModelContext {
    /// Posted when the context is about to process pending inserts, changes and deletes.
    public static let willSave = Notification.Name("ModelContextWillSave")
    /// Posted when the context finishes a save; `userInfo` holds the identifiers it wrote.
    public static let didSave = Notification.Name("ModelContextDidSave")

    /// The keys of a context notification's `userInfo`.
    public enum NotificationKey: String {
        case deletedIdentifiers
        case insertedIdentifiers
        case invalidatedAllIdentifiers
        case updatedIdentifiers
        case queryGeneration
        case historyTokens
    }

    /// A save's identifiers by kind, as sets, from the transaction it recorded (empty when it changed nothing).
    static func saveUserInfo(_ transaction: DefaultHistoryTransaction?) -> [AnyHashable: Any] {
        var inserted = Set<PersistentIdentifier>(), updated = Set<PersistentIdentifier>(), deleted = Set<PersistentIdentifier>()
        for change in transaction?.changes ?? [] {
            switch change {
            case .insert(let insert): inserted.insert(insert.changedPersistentIdentifier)
            case .update(let update): updated.insert(update.changedPersistentIdentifier)
            case .delete(let delete): deleted.insert(delete.changedPersistentIdentifier)
            }
        }
        var info: [AnyHashable: Any] = [
            NotificationKey.insertedIdentifiers.rawValue: inserted,
            NotificationKey.updatedIdentifiers.rawValue: updated,
            NotificationKey.deletedIdentifiers.rawValue: deleted,
        ]
        if let transaction { info[NotificationKey.historyTokens.rawValue] = [transaction.storeIdentifier: transaction.token] }
        return info
    }

    /// The identifiers of the models the descriptor selects, in its order.
    public func fetchIdentifiers<T: PersistentModel>(_ descriptor: FetchDescriptor<T>) throws -> [PersistentIdentifier] {
        try fetch(descriptor).map(\.persistentModelID)
    }

    /// The identifiers of the models the descriptor selects, as a collection; `batchSize` changes
    /// nothing, as every model is already in memory.
    public func fetchIdentifiers<T: PersistentModel>(_ descriptor: FetchDescriptor<T>, batchSize: Int) throws -> FetchResultsCollection<PersistentIdentifier> {
        FetchResultsCollection(try fetchIdentifiers(descriptor))
    }

    /// Runs `block` for each model the descriptor selects, in its order. The models are fetched
    /// first, so the block may change or delete them; unless `allowEscapingMutations`, a context
    /// left with unsaved changes after a block stops the enumeration with
    /// `SwiftDataError.escapingMutations`.
    public func enumerate<T: PersistentModel>(_ fetch: FetchDescriptor<T>, batchSize: Int = 5000, allowEscapingMutations: Bool = false,
                                              block: (T) throws -> Void) throws {
        for model in try self.fetch(fetch) {
            try block(model)
            if !allowEscapingMutations, hasChanges { throw SwiftDataError.escapingMutations }
        }
    }
}
