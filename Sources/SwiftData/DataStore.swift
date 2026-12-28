// Custom data stores (iOS 18): a `DataStore` reads and writes a container's models in a storage
// of its own (a JSON file, a server), and SwiftData hands it snapshots. Here the container's
// store fetches every entity from the data store when it opens, and each save sends the data
// store what changed since the last one: the models inserted, updated and deleted, as
// `DefaultSnapshot`s. Identifiers the data store gives the inserted models are kept beside the
// container's own, so later updates and deletes, and references between models, carry them.
import WebFoundation

/// A configuration that describes a custom data store and makes it (`ModelContainer(for:configurations:)`).
public protocol DataStoreConfiguration: Hashable {
    associatedtype Store: DataStore
    var name: String { get set }
    var schema: Schema? { get set }
    func validate() throws
}

extension DataStoreConfiguration {
    public func validate() throws {}
}

/// An interface that lets SwiftData read and write model data without knowing how it is stored.
public protocol DataStore: AnyObject {
    associatedtype Configuration: DataStoreConfiguration where Configuration.Store == Self
    associatedtype Snapshot: DataStoreSnapshot

    init(_ configuration: Configuration, migrationPlan: (any SchemaMigrationPlan.Type)?) throws
    var configuration: Configuration { get }
    var identifier: String { get }
    var schema: Schema { get }

    func fetch<T: PersistentModel>(_ request: DataStoreFetchRequest<T>) throws -> DataStoreFetchResult<T, Snapshot>
    func fetchCount<T: PersistentModel>(_ request: DataStoreFetchRequest<T>) throws -> Int
    func fetchIdentifiers<T: PersistentModel>(_ request: DataStoreFetchRequest<T>) throws -> [PersistentIdentifier]
    func save(_ request: DataStoreSaveChangesRequest<Snapshot>) throws -> DataStoreSaveChangesResult<Snapshot>
    func erase() throws
    func initializeState(for editingState: EditingState)
    func invalidateState(for editingState: EditingState)
    func cachedSnapshots(for persistentIdentifiers: [PersistentIdentifier], editingState: EditingState) throws -> [PersistentIdentifier: Snapshot]
}

extension DataStore {
    public func fetchCount<T: PersistentModel>(_ request: DataStoreFetchRequest<T>) throws -> Int {
        try fetch(request).fetchedSnapshots.count
    }
    public func fetchIdentifiers<T: PersistentModel>(_ request: DataStoreFetchRequest<T>) throws -> [PersistentIdentifier] {
        try fetch(request).fetchedSnapshots.map(\.persistentIdentifier)
    }
    public func erase() throws { throw DataStoreError.unsupportedFeature }
    public func initializeState(for editingState: EditingState) {}
    public func invalidateState(for editingState: EditingState) {}
    public func cachedSnapshots(for persistentIdentifiers: [PersistentIdentifier], editingState: EditingState) throws -> [PersistentIdentifier: Snapshot] { [:] }
}

/// A data store that can delete models in bulk.
public protocol DataStoreBatching: DataStore {
    func delete<T: PersistentModel>(_ request: DataStoreBatchDeleteRequest<T>) throws
}

/// A data store that keeps the history of changes to the models it persists.
public protocol HistoryProviding {
    associatedtype HistoryType: HistoryTransaction
    static var historyType: HistoryType.Type { get }
    func fetchHistory(_ descriptor: HistoryDescriptor<HistoryType>) throws -> [HistoryType]
    func deleteHistory(_ descriptor: HistoryDescriptor<HistoryType>) throws
}

/// The errors a data store throws to have SwiftData do part of a fetch in memory.
public enum DataStoreError: Error, Hashable, Sendable {
    case invalidPredicate
    case preferInMemoryFilter
    case preferInMemorySort
    case unsupportedFeature
}

/// The state of the context a request comes from.
public struct EditingState: Hashable, Sendable {
    public let id: UUID
    public let author: String?
    public init(id: UUID = UUID(), author: String? = nil) {
        self.id = id
        self.author = author
    }
}

/// A request to fetch the models a descriptor describes.
public struct DataStoreFetchRequest<T: PersistentModel> {
    public let descriptor: FetchDescriptor<T>
    public let editingState: EditingState
    public init(descriptor: FetchDescriptor<T>, editingState: EditingState) {
        self.descriptor = descriptor
        self.editingState = editingState
    }
}

/// A request to delete the models a descriptor describes.
public struct DataStoreBatchDeleteRequest<T: PersistentModel> {
    public let descriptor: FetchDescriptor<T>
    public let editingState: EditingState
    public init(descriptor: FetchDescriptor<T>, editingState: EditingState) {
        self.descriptor = descriptor
        self.editingState = editingState
    }
}

/// What a fetch found: the snapshots of the models it fetched and of models they relate to.
public struct DataStoreFetchResult<ModelType: PersistentModel, SnapshotType: DataStoreSnapshot> {
    public let descriptor: FetchDescriptor<ModelType>
    public let fetchedSnapshots: [SnapshotType]
    public let relatedSnapshots: [PersistentIdentifier: SnapshotType]
    public init(descriptor: FetchDescriptor<ModelType>, fetchedSnapshots: [SnapshotType], relatedSnapshots: [PersistentIdentifier: SnapshotType]) {
        self.descriptor = descriptor
        self.fetchedSnapshots = fetchedSnapshots
        self.relatedSnapshots = relatedSnapshots
    }
}

/// The changes a save sends a data store.
public struct DataStoreSaveChangesRequest<SnapshotType: DataStoreSnapshot> {
    public let editingState: EditingState
    public let inserted: [SnapshotType]
    public let updated: [SnapshotType]
    public let deleted: [SnapshotType]
    public init(editingState: EditingState, inserted: [SnapshotType], updated: [SnapshotType], deleted: [SnapshotType]) {
        self.editingState = editingState
        self.inserted = inserted
        self.updated = updated
        self.deleted = deleted
    }
}

/// What a data store did with a save: the identifiers it gave inserted models.
public final class DataStoreSaveChangesResult<T: DataStoreSnapshot> {
    public let storeIdentifier: String
    public let remappedIdentifiers: [PersistentIdentifier: PersistentIdentifier]
    public let snapshotsToReregister: [PersistentIdentifier: T]
    public let historyToken: (any HistoryToken)?
    public init(for storeIdentifier: String, remappedIdentifiers: [PersistentIdentifier: PersistentIdentifier] = [:],
                snapshotsToReregister: [PersistentIdentifier: T] = [:]) {
        self.storeIdentifier = storeIdentifier
        self.remappedIdentifiers = remappedIdentifiers
        self.snapshotsToReregister = snapshotsToReregister
        historyToken = nil
    }
    public init(for storeIdentifier: String, remappedIdentifiers: [PersistentIdentifier: PersistentIdentifier] = [:],
                snapshotsToReregister: [PersistentIdentifier: T] = [:], historyToken: (any HistoryToken)?) {
        self.storeIdentifier = storeIdentifier
        self.remappedIdentifiers = remappedIdentifiers
        self.snapshotsToReregister = snapshotsToReregister
        self.historyToken = historyToken
    }
}

/// A model's values as a data store reads and writes them.
public protocol DataStoreSnapshot: Codable, Sendable {
    var persistentIdentifier: PersistentIdentifier { get }
    func copy(persistentIdentifier: PersistentIdentifier, remappedIdentifiers: [PersistentIdentifier: PersistentIdentifier]?) -> Self
}

extension DataStoreSnapshot {
    public func copy(persistentIdentifier: PersistentIdentifier) -> Self { copy(persistentIdentifier: persistentIdentifier, remappedIdentifiers: nil) }
}

/// The keys a snapshot's coder uses: the identifier, and each modeled property by name.
public enum DataStoreSnapshotCodingKey: CodingKey, Hashable, Sendable {
    case persistentIdentifier
    case modeledProperty(String)

    public var stringValue: String {
        switch self {
        case .persistentIdentifier: return "persistentIdentifier"
        case .modeledProperty(let name): return name
        }
    }
    public init?(stringValue: String) { self = stringValue == "persistentIdentifier" ? .persistentIdentifier : .modeledProperty(stringValue) }
    public var intValue: Int? { nil }
    public init?(intValue: Int) { nil }
}

/// The snapshot SwiftData gives a data store: a model's identifier and its properties' values,
/// relationships as identifiers.
public struct DefaultSnapshot: DataStoreSnapshot, Hashable {
    public let persistentIdentifier: PersistentIdentifier
    package let values: [String: _StoredValue]

    package init(persistentIdentifier: PersistentIdentifier, values: [String: _StoredValue]) {
        self.persistentIdentifier = persistentIdentifier
        self.values = values
    }

    public static func == (lhs: DefaultSnapshot, rhs: DefaultSnapshot) -> Bool {
        lhs.persistentIdentifier == rhs.persistentIdentifier && lhs.values == rhs.values
    }
    public func hash(into hasher: inout Hasher) { hasher.combine(persistentIdentifier) }

    public func copy(persistentIdentifier: PersistentIdentifier, remappedIdentifiers: [PersistentIdentifier: PersistentIdentifier]?) -> DefaultSnapshot {
        guard let remappedIdentifiers, !remappedIdentifiers.isEmpty else {
            return DefaultSnapshot(persistentIdentifier: persistentIdentifier, values: values)
        }
        return DefaultSnapshot(persistentIdentifier: persistentIdentifier, values: values.mapValues { $0._remapped(remappedIdentifiers) })
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: DataStoreSnapshotCodingKey.self)
        persistentIdentifier = try container.decode(PersistentIdentifier.self, forKey: .persistentIdentifier)
        var values: [String: _StoredValue] = [:]
        for key in container.allKeys where key != .persistentIdentifier {
            values[key.stringValue] = try container.decode(_StoredValue.self, forKey: key)
        }
        self.values = values
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: DataStoreSnapshotCodingKey.self)
        try container.encode(persistentIdentifier, forKey: .persistentIdentifier)
        for (name, value) in values.sorted(by: { $0.key < $1.key }) {
            try container.encode(value, forKey: .modeledProperty(name))
        }
    }
}

extension _StoredValue {
    /// Whether the value refers to one of `ids`.
    func _refers(to ids: Set<PersistentIdentifier>) -> Bool {
        switch self {
        case .reference(let id): return ids.contains(id)
        case .references(let list): return list.contains { ids.contains($0) }
        case .array(let items): return items.contains { $0._refers(to: ids) }
        case .dictionary(let items): return items.values.contains { $0._refers(to: ids) }
        default: return false
        }
    }

    /// The value with its references moved to the identifiers `map` gives them.
    func _remapped(_ map: [PersistentIdentifier: PersistentIdentifier]) -> _StoredValue {
        switch self {
        case .reference(let id): return .reference(map[id] ?? id)
        case .references(let ids): return .references(ids.map { map[$0] ?? $0 })
        case .array(let items): return .array(items.map { $0._remapped(map) })
        case .dictionary(let items): return .dictionary(items.mapValues { $0._remapped(map) })
        default: return self
        }
    }
}

// MARK: - The container's store over a data store

/// Reads a container's rows from a custom data store and saves their changes to it.
class _DataStoreBacking {
    func read(_ store: _ModelStore) throws -> (rows: [PersistentIdentifier: [String: _StoredValue]], counters: [String: Int]) { ([:], [:]) }
    func write(_ store: _ModelStore) throws {}
    /// The identifier a model shows (`persistentModelID`): the data store's own for a row it
    /// gave one, the container's otherwise.
    func publicIdentifier(_ local: PersistentIdentifier) -> PersistentIdentifier { local }
    /// The container's identifier for one a model shows.
    func localIdentifier(_ shown: PersistentIdentifier) -> PersistentIdentifier { shown }
}

/// The backing for a data store whose snapshots are `DefaultSnapshot`s (checked when it is made).
final class _DefaultSnapshotBacking<S: DataStore>: _DataStoreBacking {
    let dataStore: S
    let editingState = EditingState()
    /// The data store's identifier for each of the container's rows it knows by another.
    private var outward: [PersistentIdentifier: PersistentIdentifier] = [:]
    /// The container's identifier for each identifier of the data store's in `outward`.
    private var inward: [PersistentIdentifier: PersistentIdentifier] = [:]
    /// The rows as the data store last saved them.
    private var saved: [PersistentIdentifier: [String: _StoredValue]] = [:]
    /// Rows the data store holds an older copy of than `saved` says: the references a save sent
    /// again after a remap, when that second save failed. The next save sends them again (#1229).
    private var stale: Set<PersistentIdentifier> = []

    override func publicIdentifier(_ local: PersistentIdentifier) -> PersistentIdentifier { outward[local] ?? local }
    override func localIdentifier(_ shown: PersistentIdentifier) -> PersistentIdentifier { inward[shown] ?? shown }
    private func remember(_ own: PersistentIdentifier, as theirs: PersistentIdentifier) {
        if let old = outward[own] { inward[old] = nil }
        outward[own] = theirs
        inward[theirs] = own
    }
    private func forget(_ own: PersistentIdentifier) {
        if let old = outward.removeValue(forKey: own) { inward[old] = nil }
    }

    init(_ dataStore: S) { self.dataStore = dataStore }

    override func read(_ store: _ModelStore) throws -> (rows: [PersistentIdentifier: [String: _StoredValue]], counters: [String: Int]) {
        var snapshots: [PersistentIdentifier: DefaultSnapshot] = [:]
        var order: [PersistentIdentifier] = []
        for entity in store.schema.entities {
            for snapshot in try fetchAll(entity) where store.schema.entity(named: snapshot.persistentIdentifier.entityName) != nil {
                if snapshots[snapshot.persistentIdentifier] == nil { order.append(snapshot.persistentIdentifier) }
                snapshots[snapshot.persistentIdentifier] = snapshot
            }
        }
        // The container's own identifiers: kept as they are when the data store kept them, made
        // anew (and remembered) for the ones it made itself.
        var counters: [String: Int] = [:]
        for id in order where id.primaryKey == nil { counters[id.entityName] = max(counters[id.entityName] ?? 0, id.number) }
        var toOwn: [PersistentIdentifier: PersistentIdentifier] = [:]
        for id in order.sorted(by: { ($0.entityName, $0.primaryKey ?? "") < ($1.entityName, $1.primaryKey ?? "") }) {
            if id.primaryKey == nil {
                toOwn[id] = PersistentIdentifier(entityName: id.entityName, number: id.number, store: store.name)
            } else {
                let number = (counters[id.entityName] ?? 0) + 1
                counters[id.entityName] = number
                let own = PersistentIdentifier(entityName: id.entityName, number: number, store: store.name)
                toOwn[id] = own
                remember(own, as: id)
            }
        }
        var rows: [PersistentIdentifier: [String: _StoredValue]] = [:]
        for id in order {
            guard let own = toOwn[id], let snapshot = snapshots[id] else { continue }
            rows[own] = snapshot.values.mapValues { $0._remapped(toOwn) }
        }
        saved = rows
        return (rows, counters)
    }

    private func fetchAll(_ entity: any PersistentModel.Type) throws -> [DefaultSnapshot] {
        func fetch<T: PersistentModel>(_ type: T.Type) throws -> [DefaultSnapshot] {
            let result = try dataStore.fetch(DataStoreFetchRequest(descriptor: FetchDescriptor<T>(), editingState: editingState))
            return (result.fetchedSnapshots + result.relatedSnapshots.values).compactMap { $0 as? DefaultSnapshot }
        }
        return try fetch(entity)
    }

    override func write(_ store: _ModelStore) throws {
        let rows = store.allRows
        func snapshot(_ id: PersistentIdentifier, _ values: [String: _StoredValue]) -> S.Snapshot {
            DefaultSnapshot(persistentIdentifier: outward[id] ?? id, values: values.mapValues { $0._remapped(outward) }) as! S.Snapshot
        }
        let sort: (PersistentIdentifier, PersistentIdentifier) -> Bool = { ($0.entityName, $0.number) < ($1.entityName, $1.number) }
        let inserted = rows.keys.filter { saved[$0] == nil }.sorted(by: sort)
        let updated = rows.keys.filter { saved[$0] != nil && (saved[$0] != rows[$0] || stale.contains($0)) }.sorted(by: sort)
        let deleted = saved.keys.filter { rows[$0] == nil }.sorted(by: sort)
        guard !inserted.isEmpty || !updated.isEmpty || !deleted.isEmpty else { return }
        let request = DataStoreSaveChangesRequest(editingState: editingState,
                                                  inserted: inserted.map { snapshot($0, rows[$0]!) },
                                                  updated: updated.map { snapshot($0, rows[$0]!) },
                                                  deleted: deleted.map { snapshot($0, saved[$0]!) })
        let result = try dataStore.save(request)
        // The data store now holds these rows as sent: what it remapped, kept under its own
        // identifiers, even if the second save below fails.
        let remapped = Set(inserted.filter { result.remappedIdentifiers[$0] != nil })
        for id in remapped { remember(id, as: result.remappedIdentifiers[id]!) }
        for id in deleted { forget(id) }
        saved = rows
        stale.subtract(updated)
        stale.subtract(deleted)
        // Models that refer to one the data store just gave an identifier of its own still name
        // the old one in what it stored: they go again as updates naming the new one. Until that
        // save succeeds they count as unsaved, so a retry sends them again.
        guard !remapped.isEmpty else { return }
        let referring = rows.keys.filter { id in rows[id]!.values.contains { $0._refers(to: remapped) } }.sorted(by: sort)
        guard !referring.isEmpty else { return }
        stale.formUnion(referring)
        _ = try dataStore.save(DataStoreSaveChangesRequest(editingState: editingState, inserted: [],
                                                           updated: referring.map { snapshot($0, rows[$0]!) }, deleted: []))
        stale.subtract(referring)
    }
}

extension ModelContainer {
    /// A container whose models a custom data store keeps.
    @_disfavoredOverload
    public convenience init(for schema: Schema, migrationPlan: (any SchemaMigrationPlan.Type)? = nil, configurations: any DataStoreConfiguration...) throws {
        try self.init(for: schema, migrationPlan: migrationPlan, dataStoreConfigurations: configurations)
    }

    @_disfavoredOverload
    public convenience init(for types: any PersistentModel.Type..., migrationPlan: (any SchemaMigrationPlan.Type)? = nil,
                            configurations: any DataStoreConfiguration...) throws {
        try self.init(for: Schema(types), migrationPlan: migrationPlan, dataStoreConfigurations: configurations)
    }

    convenience init(for schema: Schema, migrationPlan: (any SchemaMigrationPlan.Type)?, dataStoreConfigurations: [any DataStoreConfiguration]) throws {
        guard let first = dataStoreConfigurations.first else {
            try self.init(for: schema, migrationPlan: migrationPlan, configurations: [ModelConfiguration]())
            return
        }
        // The first configuration's data store keeps the models (one store per container here).
        func open<C: DataStoreConfiguration>(_ configuration: C) throws -> _ModelStore {
            var configuration = configuration
            if configuration.schema == nil { configuration.schema = schema }
            try configuration.validate()
            guard let typed = configuration as? C.Store.Configuration else { throw DataStoreError.unsupportedFeature }
            let dataStore = try C.Store(typed, migrationPlan: migrationPlan)
            guard let backing = _makeBacking(dataStore) else { throw DataStoreError.unsupportedFeature }
            return try _ModelStore(name: dataStore.identifier, schema: schema, backing: backing)
        }
        self.init(schema: schema, store: try open(first))
    }
}

/// A backing for a data store whose snapshots are `DefaultSnapshot`s; other snapshot types are
/// not supported yet.
private func _makeBacking<S: DataStore>(_ dataStore: S) -> _DataStoreBacking? {
    guard S.Snapshot.self == DefaultSnapshot.self else { return nil }
    return _DefaultSnapshotBacking(dataStore)
}
