// Custom data stores (iOS 18), in the shape of Apple's JSON store sample: a store keeps
// `DefaultSnapshot`s in a storage of its own and gives the models it saves identifiers made
// from a primary key of its choosing.
//
// What the tests prove: a container over a custom configuration saves through its store (the
// models inserted, updated and deleted since the last save, with relationships naming the
// identifiers the store gave), reopens with what the store fetches, relationships and all, and
// a snapshot round-trips through JSON with its identifier and references. A model shows the
// identifier the store gave it, and lookups take that identifier, before and after reopening
// (#1230). A save whose relationship update the store refused leaves that update pending, so
// a retry sends it (#1229).
import Testing
import SwiftUI
import SwiftData
import SwiftUIWebCore

#if !os(WASI)

@Model final class StoreTrip {
    var name: String
    @Relationship(deleteRule: .cascade, inverse: \StoreStop.trip) var stops: [StoreStop] = []
    init(name: String) { self.name = name }
}

@Model final class StoreStop {
    var city: String
    var trip: StoreTrip?
    init(city: String) { self.city = city }
}

struct MemoryStoreConfiguration: DataStoreConfiguration {
    typealias Store = MemoryDataStore
    var name: String
    var schema: Schema?
    init(name: String, schema: Schema? = nil) {
        self.name = name
        self.schema = schema
    }
    static func == (lhs: MemoryStoreConfiguration, rhs: MemoryStoreConfiguration) -> Bool { lhs.name == rhs.name }
    func hash(into hasher: inout Hasher) { hasher.combine(name) }
}

/// Keeps each store's snapshots in memory between containers, as a file would.
final class MemoryDataStore: DataStore {
    typealias Configuration = MemoryStoreConfiguration
    typealias Snapshot = DefaultSnapshot

    nonisolated(unsafe) static var disks: [String: [PersistentIdentifier: DefaultSnapshot]] = [:]
    nonisolated(unsafe) static var saves: [String: [(inserted: Int, updated: Int, deleted: Int)]] = [:]
    /// Stores whose next update-only save throws (once).
    nonisolated(unsafe) static var refuseNextUpdate: Set<String> = []
    struct Refused: Error {}

    let configuration: MemoryStoreConfiguration
    var identifier: String { configuration.name }
    var schema: Schema { configuration.schema! }

    init(_ configuration: MemoryStoreConfiguration, migrationPlan: (any SchemaMigrationPlan.Type)?) throws {
        self.configuration = configuration
    }

    func fetch<T: PersistentModel>(_ request: DataStoreFetchRequest<T>) throws -> DataStoreFetchResult<T, DefaultSnapshot> {
        if request.descriptor.predicate != nil { throw DataStoreError.preferInMemoryFilter }
        let all = Self.disks[identifier] ?? [:]
        let fetched = all.values.filter { $0.persistentIdentifier.entityName == T._entityName }
        return DataStoreFetchResult(descriptor: request.descriptor, fetchedSnapshots: fetched, relatedSnapshots: all)
    }

    func save(_ request: DataStoreSaveChangesRequest<DefaultSnapshot>) throws -> DataStoreSaveChangesResult<DefaultSnapshot> {
        if request.inserted.isEmpty, !request.updated.isEmpty, Self.refuseNextUpdate.remove(identifier) != nil { throw Refused() }
        var all = Self.disks[identifier] ?? [:]
        var remapped: [PersistentIdentifier: PersistentIdentifier] = [:]
        for snapshot in request.inserted {
            let permanent = try PersistentIdentifier.identifier(for: identifier, entityName: snapshot.persistentIdentifier.entityName, primaryKey: UUID())
            all[permanent] = snapshot.copy(persistentIdentifier: permanent)
            remapped[snapshot.persistentIdentifier] = permanent
        }
        for snapshot in request.updated { all[snapshot.persistentIdentifier] = snapshot }
        for snapshot in request.deleted { all[snapshot.persistentIdentifier] = nil }
        Self.disks[identifier] = all
        Self.saves[identifier, default: []].append((request.inserted.count, request.updated.count, request.deleted.count))
        return DataStoreSaveChangesResult(for: identifier, remappedIdentifiers: remapped, snapshotsToReregister: [:])
    }
}

@Suite(.serialized) @MainActor struct SwiftDataDataStoreTests {
    private func container(_ name: String) throws -> ModelContainer {
        try ModelContainer(for: StoreTrip.self, StoreStop.self, configurations: MemoryStoreConfiguration(name: name))
    }

    @Test func savesGoThroughTheStore() throws {
        let context = ModelContext(try container("trips-save"))
        context.autosaveEnabled = false   // one save per step, so each request's counts are known
        let trip = StoreTrip(name: "Coast")
        context.insert(trip)
        let stop = StoreStop(city: "Monterey")
        context.insert(stop)
        stop.trip = trip
        try context.save()

        let disk = try #require(MemoryDataStore.disks["trips-save"])
        #expect(disk.count == 2)
        #expect(disk.keys.allSatisfy { $0.storeIdentifier == "trips-save" })
        let storedTrip = try #require(disk.values.first { $0.persistentIdentifier.entityName == "StoreTrip" })
        let storedStop = try #require(disk.values.first { $0.persistentIdentifier.entityName == "StoreStop" })
        #expect(storedTrip.values["name"] == .string("Coast"))
        // The stop names the trip by the identifier the store gave it.
        #expect(storedStop.values["trip"] == .reference(storedTrip.persistentIdentifier))
        #expect(MemoryDataStore.saves["trips-save"]?.first?.inserted == 2)

        trip.name = "Coastline"
        try context.save()
        #expect(MemoryDataStore.disks["trips-save"]?[storedTrip.persistentIdentifier]?.values["name"] == .string("Coastline"))
        #expect(MemoryDataStore.saves["trips-save"]?.last?.updated == 1)

        context.delete(stop)
        try context.save()
        #expect(MemoryDataStore.disks["trips-save"]?.count == 1)
        #expect(MemoryDataStore.saves["trips-save"]?.last?.deleted == 1)
    }

    @Test func aContainerReopensWithWhatTheStoreFetches() throws {
        do {
            let context = ModelContext(try container("trips-reopen"))
            let trip = StoreTrip(name: "Desert")
            context.insert(trip)
            for city in ["Tucson", "Phoenix"] {
                let stop = StoreStop(city: city)
                context.insert(stop)
                stop.trip = trip
            }
            try context.save()
        }
        let context = ModelContext(try container("trips-reopen"))
        let trips = try context.fetch(FetchDescriptor<StoreTrip>())
        #expect(trips.map(\.name) == ["Desert"])
        #expect(Set(trips.first?.stops.map(\.city) ?? []) == ["Tucson", "Phoenix"])
        let stops = try context.fetch(FetchDescriptor<StoreStop>(predicate: #Predicate<StoreStop> { $0.city == "Tucson" }))
        #expect(stops.first?.trip?.name == "Desert")

        // An edit after reopening updates the store's own snapshot, not a new one.
        trips.first?.name = "High desert"
        try context.save()
        let disk = try #require(MemoryDataStore.disks["trips-reopen"])
        #expect(disk.count == 3)
        #expect(disk.values.contains { $0.values["name"] == .string("High desert") })
    }

    @Test func modelsShowTheIdentifierTheStoreGaveThem() throws {
        let context = ModelContext(try container("trips-identity"))
        context.autosaveEnabled = false
        let trip = StoreTrip(name: "Lakes")
        context.insert(trip)
        try context.save()
        let stored = try #require(MemoryDataStore.disks["trips-identity"]?.values.first { $0.persistentIdentifier.entityName == "StoreTrip" })
        #expect(stored.persistentIdentifier.storeIdentifier == "trips-identity")
        #expect(trip.persistentModelID == stored.persistentIdentifier)
        #expect(trip.id == stored.persistentIdentifier)
        let registered: StoreTrip? = context.registeredModel(for: stored.persistentIdentifier)
        #expect(registered === trip)
        #expect(context.model(for: stored.persistentIdentifier) as? StoreTrip === trip)
        #expect(try context.fetchIdentifiers(FetchDescriptor<StoreTrip>()) == [stored.persistentIdentifier])

        // Reopened, the model still shows the store's identifier, whatever order it was read in.
        let reopened = ModelContext(try container("trips-identity"))
        let fetched = try #require(try reopened.fetch(FetchDescriptor<StoreTrip>()).first)
        #expect(fetched.persistentModelID == stored.persistentIdentifier)
        #expect(reopened.model(for: stored.persistentIdentifier) as? StoreTrip === fetched)
    }

    // The store's identifier stays the model's identity when its context lets go of it: a
    // pending delete, a rollback, a save that deletes the row, and the context's release (#1349).
    @Test func aDetachedModelKeepsTheIdentifierTheStoreGaveIt() throws {
        let context = ModelContext(try container("trips-detached"))
        context.autosaveEnabled = false
        let trip = StoreTrip(name: "Fjords")
        context.insert(trip)
        try context.save()
        let stored = try #require(MemoryDataStore.disks["trips-detached"]?.values.first { $0.persistentIdentifier.entityName == "StoreTrip" })
        #expect(trip.persistentModelID == stored.persistentIdentifier)
        context.delete(trip)
        #expect(trip.modelContext == nil && trip.persistentModelID == stored.persistentIdentifier)
        context.rollback()
        #expect(trip.modelContext === context && trip.persistentModelID == stored.persistentIdentifier)
        context.delete(trip)
        try context.save()
        #expect(MemoryDataStore.disks["trips-detached"]?[stored.persistentIdentifier] == nil)
        #expect(trip.persistentModelID == stored.persistentIdentifier)

        // A model kept after its context is released, its row unchanged.
        var kept: StoreTrip?
        do {
            let disposable = ModelContext(try container("trips-detached"))
            disposable.autosaveEnabled = false
            let other = StoreTrip(name: "Steppe")
            disposable.insert(other)
            try disposable.save()
            kept = other
        }
        let keptTrip = try #require(kept)
        let keptStored = try #require(MemoryDataStore.disks["trips-detached"]?.values.first { $0.values["name"] == .string("Steppe") })
        #expect(keptTrip.modelContext == nil)
        #expect(keptTrip.persistentModelID == keptStored.persistentIdentifier)
        let reopened = ModelContext(try container("trips-detached"))
        #expect(reopened.model(for: keptTrip.persistentModelID) is StoreTrip)
    }

    @Test func aRefusedRelationshipUpdateIsSentAgain() throws {
        let context = ModelContext(try container("trips-retry"))
        context.autosaveEnabled = false
        let trip = StoreTrip(name: "Islands")
        context.insert(trip)
        let stop = StoreStop(city: "Kauai")
        context.insert(stop)
        stop.trip = trip
        MemoryDataStore.refuseNextUpdate.insert("trips-retry")
        #expect(throws: MemoryDataStore.Refused.self) { try context.save() }

        // The inserts reached the store; the stop still names the trip by the container's old
        // identifier there, since the update naming the new one was refused.
        let disk = try #require(MemoryDataStore.disks["trips-retry"])
        let storedTrip = try #require(disk.values.first { $0.persistentIdentifier.entityName == "StoreTrip" })
        let storedStop = try #require(disk.values.first { $0.persistentIdentifier.entityName == "StoreStop" })
        #expect(storedStop.values["trip"] != .reference(storedTrip.persistentIdentifier))

        // Retrying with nothing changed sends that update.
        try context.save()
        #expect((MemoryDataStore.saves["trips-retry"]?.last?.updated ?? 0) >= 1)
        let after = try #require(MemoryDataStore.disks["trips-retry"])
        #expect(after.count == 2)
        #expect(after[storedStop.persistentIdentifier]?.values["trip"] == .reference(storedTrip.persistentIdentifier))

        let reopened = ModelContext(try container("trips-retry"))
        let stops = try reopened.fetch(FetchDescriptor<StoreStop>())
        #expect(stops.map(\.city) == ["Kauai"])
        #expect(stops.first?.trip?.name == "Islands")
        #expect(stops.first?.trip?.persistentModelID == storedTrip.persistentIdentifier)
    }

    @Test func snapshotsRoundTripThroughJSON() throws {
        let trip = try PersistentIdentifier.identifier(for: "s", entityName: "StoreTrip", primaryKey: "trip-1")
        let stop = try PersistentIdentifier.identifier(for: "s", entityName: "StoreStop", primaryKey: 7)
        #expect(trip != stop)
        #expect(trip == (try PersistentIdentifier.identifier(for: "s", entityName: "StoreTrip", primaryKey: "trip-1")))
        let snapshot = DefaultSnapshot(persistentIdentifier: stop, values: ["city": .string("Reno"), "trip": .reference(trip)])
        let decoded = try JSONDecoder().decode(DefaultSnapshot.self, from: JSONEncoder().encode(snapshot))
        #expect(decoded == snapshot)
        #expect(decoded.values["trip"] == .reference(trip))
        let moved = try PersistentIdentifier.identifier(for: "s", entityName: "StoreTrip", primaryKey: "trip-2")
        #expect(snapshot.copy(persistentIdentifier: stop, remappedIdentifiers: [trip: moved]).values["trip"] == .reference(moved))
    }

    @Test func dataStoreKeysNameTheirProperties() {
        #expect(DataStoreSnapshotCodingKey.modeledProperty("city").stringValue == "city")
        #expect(DataStoreSnapshotCodingKey(stringValue: "persistentIdentifier") == .persistentIdentifier)
    }
}
#endif
