// Schema migration (SwiftData): a SchemaMigrationPlan lists a store's versioned schemas and the
// stages between them. A container opened with the plan on a store an earlier version wrote runs
// each stage from the stored version to the current one: a lightweight stage keeps the rows
// (properties the new models add take their defaults; ones they drop are left out), and a custom
// stage also runs willMigrate on a context over the old schema and didMigrate on one over the new.

/// A plan that describes how to migrate a store across the versions of its schema.
public protocol SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { get }
    static var stages: [MigrationStage] { get }
}

/// One step of a migration plan, from one versioned schema to the next.
public enum MigrationStage {
    case lightweight(fromVersion: any VersionedSchema.Type, toVersion: any VersionedSchema.Type)
    case custom(fromVersion: any VersionedSchema.Type, toVersion: any VersionedSchema.Type,
                willMigrate: ((ModelContext) throws -> Void)?, didMigrate: ((ModelContext) throws -> Void)?)

    var from: any VersionedSchema.Type {
        switch self { case .lightweight(let from, _), .custom(let from, _, _, _): return from }
    }
    var to: any VersionedSchema.Type {
        switch self { case .lightweight(_, let to), .custom(_, let to, _, _): return to }
    }
}

extension _ModelStore {
    /// Runs the plan's stages from `stored` up to this store's schema version.
    func migrate(from stored: String, plan: any SchemaMigrationPlan.Type) throws {
        var version = stored
        var steps = 0
        while version != schema.version.description {
            guard let stage = plan.stages.first(where: { $0.from.versionIdentifier.description == version }), steps < 64 else {
                throw SwiftDataError.incompatibleSchema(name, stored: stored, expected: schema.version.description)
            }
            steps += 1
            if case .custom(let from, _, let willMigrate, let didMigrate) = stage {
                if let willMigrate {
                    // A context over the old schema, holding the store's rows as they are.
                    let oldSchema = Schema(versionedSchema: from)
                    let oldStore = try _ModelStore(name: name, schema: oldSchema, inMemory: true)
                    oldStore.adopt(rows: allRows, counters: allCounters)
                    let container = ModelContainer(schema: oldSchema, store: oldStore)
                    let context = ModelContext(container)
                    context.autosaveEnabled = false
                    try willMigrate(context)
                    try context.save()
                    adopt(rows: oldStore.allRows, counters: oldStore.allCounters)
                }
                if let didMigrate { pendingDidMigrate.append(didMigrate) }
            }
            keepEntities(of: stage.to)
            version = stage.to.versionIdentifier.description
        }
        clearHistory()
    }

    /// Rows of entities the target schema no longer has are left out, and so are the properties
    /// it no longer has.
    private func keepEntities(of target: any VersionedSchema.Type) {
        var properties: [String: Set<String>] = [:]
        for model in target.models { properties[model._entityName] = Set(model._persistedProperties.map(\.name)) }
        var kept: [PersistentIdentifier: [String: _StoredValue]] = [:]
        for (identifier, values) in allRows {
            guard let names = properties[identifier.entityName] else { continue }
            kept[identifier] = values.filter { names.contains($0.key) }
        }
        adopt(rows: kept, counters: allCounters)
    }
}

extension ModelContainer {
    /// The migration's didMigrate closures, each on a context over the new schema.
    func runDidMigrate() throws {
        let closures = store.pendingDidMigrate
        store.pendingDidMigrate = []
        guard !closures.isEmpty else { return }
        let context = ModelContext(self)
        context.autosaveEnabled = false
        for didMigrate in closures { try didMigrate(context) }
        try context.save()
    }

    public convenience init(for schema: Schema, migrationPlan: (any SchemaMigrationPlan.Type)?, configurations: ModelConfiguration...) throws {
        try self.init(for: schema, migrationPlan: migrationPlan, configurations: configurations)
    }

    public convenience init(for types: any PersistentModel.Type..., migrationPlan: (any SchemaMigrationPlan.Type)?, configurations: ModelConfiguration...) throws {
        try self.init(for: Schema(types), migrationPlan: migrationPlan, configurations: configurations)
    }
}
