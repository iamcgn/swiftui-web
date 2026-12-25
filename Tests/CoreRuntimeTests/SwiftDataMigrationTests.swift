// SwiftData schema migration: a container opened with a SchemaMigrationPlan on a store an
// earlier schema version wrote runs the plan's stages up to the current version.
//
// What the tests prove: a lightweight stage keeps the rows, a property the new model adds taking
// its default; a custom stage runs willMigrate on the old models and didMigrate on the new ones;
// the store then records the new version, so a later open needs no plan; and with no stage from
// the stored version the container still refuses to open.
import Testing
import SwiftUI
import SwiftData
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)

enum MigrationV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }
    static var models: [any PersistentModel.Type] { [MigTrip.self] }
}
extension MigrationV1 {
    @Model final class MigTrip {
        var name: String
        init(name: String) { self.name = name }
    }
}

enum MigrationV2: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(2, 0, 0) }
    static var models: [any PersistentModel.Type] { [MigTrip.self] }
}
extension MigrationV2 {
    @Model final class MigTrip {
        var name: String
        var days: Int = 1
        init(name: String, days: Int) {
            self.name = name
            self.days = days
        }
    }
}

enum MigrationV3: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(3, 0, 0) }
    static var models: [any PersistentModel.Type] { [MigTrip.self] }
}
extension MigrationV3 {
    @Model final class MigTrip {
        var name: String
        var days: Int = 1
        var note: String = ""
        init(name: String, days: Int, note: String) {
            self.name = name
            self.days = days
            self.note = note
        }
    }
}

enum TripMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [MigrationV1.self, MigrationV2.self, MigrationV3.self] }
    static var stages: [MigrationStage] {
        [
            .lightweight(fromVersion: MigrationV1.self, toVersion: MigrationV2.self),
            .custom(fromVersion: MigrationV2.self, toVersion: MigrationV3.self,
                    willMigrate: { context in
                        for trip in try context.fetch(FetchDescriptor<MigrationV2.MigTrip>()) { trip.name = trip.name.uppercased() }
                    },
                    didMigrate: { context in
                        for trip in try context.fetch(FetchDescriptor<MigrationV3.MigTrip>()) { trip.note = "migrated" }
                    }),
        ]
    }
}

enum ShortTripPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [MigrationV1.self, MigrationV2.self] }
    static var stages: [MigrationStage] { [.lightweight(fromVersion: MigrationV1.self, toVersion: MigrationV2.self)] }
}

extension SwiftDataHostSuites {
@Suite(.serialized) struct SwiftDataMigrationTests {
    private func configuration(_ name: String, _ schema: Schema) -> ModelConfiguration {
        ModelConfiguration(name, schema: schema)
    }

    @Test func stagesBringAnOldStoreUpToTheCurrentSchema() throws {
        nonisolated(unsafe) var saved: [String: String] = [:]
        _ModelStore.Host.store = (load: { saved[$0] }, save: { name, json in saved[name] = json })
        defer { _ModelStore.Host.store = nil }
        let name = "migration-\(Int.random(in: 0..<1_000_000))"

        let v1 = Schema(versionedSchema: MigrationV1.self)
        do {
            let container = try ModelContainer(for: v1, configurations: [configuration(name, v1)])
            let context = ModelContext(container)
            context.insert(MigrationV1.MigTrip(name: "Rome"))
            try context.save()
        }

        let v3 = Schema(versionedSchema: MigrationV3.self)
        do {
            let container = try ModelContainer(for: v3, migrationPlan: TripMigrationPlan.self, configurations: [configuration(name, v3)])
            let trips = try ModelContext(container).fetch(FetchDescriptor<MigrationV3.MigTrip>())
            #expect(trips.map(\.name) == ["ROME"])
            #expect(trips.map(\.days) == [1])
            #expect(trips.map(\.note) == ["migrated"])
        }

        let reopened = try ModelContainer(for: v3, configurations: [configuration(name, v3)])
        #expect(try ModelContext(reopened).fetch(FetchDescriptor<MigrationV3.MigTrip>()).map(\.note) == ["migrated"])
    }

    @Test func noStageFromTheStoredVersionStillRefusesToOpen() throws {
        nonisolated(unsafe) var saved: [String: String] = [:]
        _ModelStore.Host.store = (load: { saved[$0] }, save: { name, json in saved[name] = json })
        defer { _ModelStore.Host.store = nil }
        let name = "migration-gap-\(Int.random(in: 0..<1_000_000))"

        let v1 = Schema(versionedSchema: MigrationV1.self)
        do {
            let container = try ModelContainer(for: v1, configurations: [configuration(name, v1)])
            let context = ModelContext(container)
            context.insert(MigrationV1.MigTrip(name: "Rome"))
            try context.save()
        }
        let v3 = Schema(versionedSchema: MigrationV3.self)
        #expect(throws: SwiftDataError.self) {
            _ = try ModelContainer(for: v3, migrationPlan: ShortTripPlan.self, configurations: [configuration(name, v3)])
        }
    }
}
}

#endif
