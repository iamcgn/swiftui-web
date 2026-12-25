// Custom data stores (iOS 18), in the shape of Apple's JSON store sample: a store keeps
// `DefaultSnapshot`s in a storage of its own and gives the models it saves identifiers made
// from a primary key of its choosing.
//
// What the tests prove: a container over a custom configuration saves through its store (the
// models inserted, updated and deleted since the last save, with relationships naming the
// identifiers the store gave), reopens with what the store fetches, relationships and all, and
// a snapshot round-trips through JSON with its identifier and references.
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
