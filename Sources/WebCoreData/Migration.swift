// Migrating a store from one model to another: the mapping model that says how each source
// entity becomes a destination entity, the policy that makes the destination objects, and the
// manager that runs the mapping over a store and writes the result to another. Xcode compiles
// an app's `.xcmappingmodel` files into `.cdm` resources; here the CoreDataModel build plugin
// turns each into Swift that registers the mapping (its entity mappings, value expressions and
// policy class names) with the versions of the models it maps between, so
// `NSMappingModel(from:forSourceModel:destinationModel:)` finds it by the two models' version
// hashes, as Core Data does. With none, an app falls back to the mapping inferred from the two
// models: each entity's attributes and relationships are copied by name, entities only the
// destination has start empty, and entities only the source has are left behind (EhPanda
// migrates its store version by version, with its own mapping from version 5 to 6).

// MARK: - The mapping model

/// How a source entity's instances become a destination entity's.
public enum NSEntityMappingType: UInt, Sendable {
    case undefinedEntityMappingType = 0
    case customEntityMappingType = 1
    case addEntityMappingType = 2
    case removeEntityMappingType = 3
    case copyEntityMappingType = 4
    case transformEntityMappingType = 5
}

/// How one property of a destination entity gets its value: from the expression, evaluated
/// with the source instance, or (with no expression) from the source's property of the same name.
open class NSPropertyMapping: @unchecked Sendable {
    public var name: String?
    public var valueExpression: NSExpression?
    public var userInfo: [AnyHashable: Any]?
    public init() {}

    /// A compiled mapping model's property mapping (the CoreDataModel plugin).
    public static func _generated(_ name: String, _ valueExpression: NSExpression? = nil) -> NSPropertyMapping {
        let mapping = NSPropertyMapping()
        mapping.name = name
        mapping.valueExpression = valueExpression
        return mapping
    }
}

/// How the instances of one source entity become instances of one destination entity.
open class NSEntityMapping: @unchecked Sendable {
    public var name: String!
    public var mappingType: NSEntityMappingType = .undefinedEntityMappingType
    public var sourceEntityName: String?
    public var sourceEntityVersionHash: Data?
    public var destinationEntityName: String?
    public var destinationEntityVersionHash: Data?
    public var attributeMappings: [NSPropertyMapping]?
    public var relationshipMappings: [NSPropertyMapping]?
    /// The expression that fetches the source instances (here they are all the entity's own).
    public var sourceExpression: NSExpression?
    public var userInfo: [AnyHashable: Any]?
    /// The policy class's name, as `NSStringFromClass` writes it ("Module.Policy").
    public var entityMigrationPolicyClassName: String?
    public init() {}

    /// A compiled mapping model's entity mapping (the CoreDataModel plugin).
    public static func _generated(_ name: String, type: NSEntityMappingType, source: String?, destination: String?,
                                  policy: String? = nil, attributes: [NSPropertyMapping], relationships: [NSPropertyMapping]) -> NSEntityMapping {
        let mapping = NSEntityMapping()
        mapping.name = name
        mapping.mappingType = type
        mapping.sourceEntityName = source
        mapping.destinationEntityName = destination
        mapping.entityMigrationPolicyClassName = policy
        mapping.attributeMappings = attributes
        mapping.relationshipMappings = relationships
        return mapping
    }
}

/// A set of entity mappings that migrate a store from one model to another.
open class NSMappingModel: @unchecked Sendable {
    public var entityMappings: [NSEntityMapping]!

    public init() { entityMappings = [] }

    /// The compiled mapping model from the source to the destination model: the app's mapping
    /// model whose source and destination versions have the two models' version hashes.
    public convenience init?(from bundles: [Bundle]?, forSourceModel sourceModel: NSManagedObjectModel?,
                             destinationModel: NSManagedObjectModel?, _ fileID: String = #fileID) {
        guard let sourceModel, let destinationModel else { return nil }
        _CDModelRegistry.registerGenerated(module: _cdModule(fileID))
        let sourceHashes = sourceModel.entityVersionHashesByName
        let destinationHashes = destinationModel.entityVersionHashesByName
        let found = _CDModelRegistry.mappings.first { entry in
            guard let source = _CDModelRegistry.version(entry.source.version, of: entry.source.bundle, module: entry.module),
                  let destination = _CDModelRegistry.version(entry.destination.version, of: entry.destination.bundle, module: entry.module) else { return false }
            return source.entityVersionHashesByName == sourceHashes && destination.entityVersionHashesByName == destinationHashes
        }
        guard let found else { return nil }
        self.init()
        entityMappings = found.model.entityMappings
    }

    /// The compiled mapping model at the URL: the app's mapping model with the URL's file name
    /// (`Model5toModel6.cdm` is `Model5toModel6.xcmappingmodel`'s).
    public convenience init?(contentsOf url: URL?, _ fileID: String = #fileID) {
        guard let url else { return nil }
        let module = _cdModule(fileID)
        _CDModelRegistry.registerGenerated(module: module)
        let file = url.lastPathComponent
        let stem = file.split(separator: ".", omittingEmptySubsequences: false).dropLast().joined(separator: ".")
        let name = stem.isEmpty ? file : stem
        guard let entry = _CDModelRegistry.mappings.first(where: { $0.name == name && (module == nil || $0.module == module) })
                ?? _CDModelRegistry.mappings.first(where: { $0.name == name }) else { return nil }
        self.init()
        entityMappings = entry.model.entityMappings
    }

    /// A compiled mapping model (the CoreDataModel plugin), registered under its name with the
    /// model versions it maps between.
    public static func _generated(name: String, source: (version: String, bundle: String), destination: (version: String, bundle: String),
                                  module: String, entityMappings: [NSEntityMapping]) -> NSMappingModel {
        let model = NSMappingModel()
        model.entityMappings = entityMappings
        _CDModelRegistry.register(model, named: name, source: source, destination: destination, module: module)
        return model
    }

    /// The entity mappings by name.
    public var entityMappingsByName: [String: NSEntityMapping] {
        Dictionary((entityMappings ?? []).compactMap { m in m.name.map { ($0, m) } }, uniquingKeysWith: { first, _ in first })
    }

    /// The mapping Core Data infers between two models: an entity in both is copied, property by
    /// property of the same name; one only in the destination is added; one only in the source
    /// is removed.
    open class func inferredMappingModel(forSourceModel sourceModel: NSManagedObjectModel,
                                         destinationModel: NSManagedObjectModel) throws -> NSMappingModel {
        var mappings: [NSEntityMapping] = []
        let sources = sourceModel.entitiesByName
        let destinations = destinationModel.entitiesByName
        for destination in destinationModel.entities {
            guard let name = destination.name else { continue }
            let mapping = NSEntityMapping()
            mapping.destinationEntityName = name
            if let source = sources[name] {
                mapping.name = name + "To" + name
                mapping.mappingType = .copyEntityMappingType
                mapping.sourceEntityName = name
                mapping.attributeMappings = destination.attributesByName.keys.sorted()
                    .filter { source.attributesByName[$0] != nil }.map(_propertyMapping)
                mapping.relationshipMappings = destination.relationshipsByName.keys.sorted()
                    .filter { source.relationshipsByName[$0] != nil }.map(_propertyMapping)
            } else {
                mapping.name = "Add" + name
                mapping.mappingType = .addEntityMappingType
            }
            mappings.append(mapping)
        }
        for source in sourceModel.entities {
            guard let name = source.name, destinations[name] == nil else { continue }
            let mapping = NSEntityMapping()
            mapping.name = "Remove" + name
            mapping.mappingType = .removeEntityMappingType
            mapping.sourceEntityName = name
            mappings.append(mapping)
        }
        let model = NSMappingModel()
        model.entityMappings = mappings
        return model
    }

    private static func _propertyMapping(_ name: String) -> NSPropertyMapping {
        let mapping = NSPropertyMapping()
        mapping.name = name
        return mapping
    }
}

// MARK: - The policy

/// The customization points of an entity mapping's migration. Subclasses override
/// `createDestinationInstances(forSource:in:manager:)` (calling super) to change the values
/// copied into the destination.
open class NSEntityMigrationPolicy: @unchecked Sendable {
    public required init() {}

    open func beginEntityMapping(_ mapping: NSEntityMapping, manager: NSMigrationManager) throws {}

    /// Makes the destination instance for a source instance: a new object of the destination
    /// entity whose mapped attributes take the source's values, associated with the source.
    open func createDestinationInstances(forSource sInstance: NSManagedObject, in mapping: NSEntityMapping,
                                         manager: NSMigrationManager) throws {
        guard let name = mapping.destinationEntityName, let context = manager.destinationContext else { return }
        let destination = NSEntityDescription.insertNewObject(forEntityName: name, into: context)
        let variables: [String: Any] = ["source": sInstance, "manager": manager, "entityMapping": mapping]
        for property in mapping.attributeMappings ?? [] {
            guard let key = property.name, destination.entity.attributesByName[key] != nil else { continue }
            let value: Any?
            if let expression = property.valueExpression {
                value = expression.expressionValue(with: sInstance, context: variables)
            } else if sInstance.entity.attributesByName[key] != nil {
                value = sInstance.value(forKey: key)
            } else {
                continue
            }
            destination.setValue(value, forKey: key)
        }
        manager.associate(sourceInstance: sInstance, withDestinationInstance: destination, for: mapping)
    }

    open func endInstanceCreation(forMapping mapping: NSEntityMapping, manager: NSMigrationManager) throws {}

    /// Connects a destination instance's mapped relationships to the destination instances made
    /// for its source's related objects.
    open func createRelationships(forDestination dInstance: NSManagedObject, in mapping: NSEntityMapping,
                                  manager: NSMigrationManager) throws {
        guard let source = manager.sourceInstances(forEntityMappingName: mapping.name, destinationInstances: [dInstance]).first else { return }
        for property in mapping.relationshipMappings ?? [] {
            guard let key = property.name, let relationship = dInstance.entity.relationshipsByName[key] else { continue }
            let related: Any? = property.valueExpression.map {
                $0.expressionValue(with: source, context: ["source": source, "manager": manager, "entityMapping": mapping])
            } ?? source.value(forKey: key)
            // The source's related objects stand for the destination objects made from them; an
            // expression may give destination objects itself (`destinationInstancesForEntityMappingNamed:`).
            let destinations = _cdRelationshipObjects(related).compactMap { object in
                manager._destination(for: object) ?? (object.managedObjectContext === manager.destinationContext ? object : nil)
            }
            if relationship.isToMany {
                dInstance.setValue(destinations, forKey: key)
            } else {
                dInstance.setValue(destinations.first, forKey: key)
            }
        }
    }

    open func endRelationshipCreation(forMapping mapping: NSEntityMapping, manager: NSMigrationManager) throws {}
    open func performCustomValidation(forMapping mapping: NSEntityMapping, manager: NSMigrationManager) throws {}
    open func endEntityMapping(_ mapping: NSEntityMapping, manager: NSMigrationManager) throws {}
}

// MARK: - The manager

/// Runs a mapping model over a store: reads the source store with the source model, makes the
/// destination objects with each mapping's policy, and saves them to the destination store.
open class NSMigrationManager: @unchecked Sendable {
    public let sourceModel: NSManagedObjectModel
    public let destinationModel: NSManagedObjectModel
    public private(set) var mappingModel: NSMappingModel!
    public private(set) var sourceContext: NSManagedObjectContext!
    public private(set) var destinationContext: NSManagedObjectContext!
    public private(set) var currentEntityMapping: NSEntityMapping!
    public private(set) var migrationProgress: Float = 0
    public var userInfo: [AnyHashable: Any]?
    public var usesStoreSpecificMigrationManager = false

    /// Each mapping's pairs of source and destination instances, in the order they were made.
    private var associations: [String: [(source: NSManagedObject, destination: NSManagedObject)]] = [:]
    private var cancellation: Error?

    public init(sourceModel: NSManagedObjectModel, destinationModel: NSManagedObjectModel) {
        self.sourceModel = sourceModel
        self.destinationModel = destinationModel
    }

    /// Migrates the store at `sourceURL` to a new store at `dURL` with the mapping (or the one
    /// inferred from the two models). The source store is left as it was. A store missing at the
    /// source URL throws the no-such-file error, as Core Data does.
    open func migrateStore(from sourceURL: URL, sourceType sStoreType: String, options sOptions: [AnyHashable: Any]? = nil,
                           with mappings: NSMappingModel?, toDestinationURL dURL: URL, destinationType dStoreType: String,
                           destinationOptions dOptions: [AnyHashable: Any]? = nil) throws {
        _ = try NSPersistentStoreCoordinator.metadataForPersistentStore(ofType: sStoreType, at: sourceURL, options: sOptions)
        let mapping = try mappings ?? NSMappingModel.inferredMappingModel(forSourceModel: sourceModel, destinationModel: destinationModel)
        mappingModel = mapping
        associations = [:]
        cancellation = nil
        migrationProgress = 0

        let sourceCoordinator = NSPersistentStoreCoordinator(managedObjectModel: sourceModel)
        let sourceStore = try sourceCoordinator.addPersistentStore(ofType: sStoreType, configurationName: nil, at: sourceURL, options: sOptions)
        defer { try? sourceCoordinator.remove(sourceStore) }
        let destinationCoordinator = NSPersistentStoreCoordinator(managedObjectModel: destinationModel)
        let destinationStore = try destinationCoordinator.addPersistentStore(ofType: dStoreType, configurationName: nil, at: dURL, options: dOptions)
        defer { try? destinationCoordinator.remove(destinationStore) }
        let source = NSManagedObjectContext(concurrencyType: .privateQueueConcurrencyType)
        source.persistentStoreCoordinator = sourceCoordinator
        let destination = NSManagedObjectContext(concurrencyType: .privateQueueConcurrencyType)
        destination.persistentStoreCoordinator = destinationCoordinator
        sourceContext = source
        destinationContext = destination
        defer { currentEntityMapping = nil }

        let steps = (mapping.entityMappings ?? []).map { ($0, _policy(for: $0)) }
        let total = Float(max(steps.count * 3, 1))
        var done: Float = 0
        func step() throws {
            if let cancellation { throw cancellation }
            done += 1
            migrationProgress = min(done / total, 1)
        }

        // Instances first, then relationships between them, then validation, as Core Data's
        // three passes run.
        for (entityMapping, policy) in steps {
            currentEntityMapping = entityMapping
            try policy.beginEntityMapping(entityMapping, manager: self)
            if entityMapping.mappingType != .addEntityMappingType, entityMapping.mappingType != .removeEntityMappingType,
               let name = entityMapping.sourceEntityName {
                let request = NSFetchRequest<NSManagedObject>(entityName: name)
                request.includesSubentities = false
                for instance in try source.fetch(request) {
                    try policy.createDestinationInstances(forSource: instance, in: entityMapping, manager: self)
                    if let cancellation { throw cancellation }
                }
            }
            try policy.endInstanceCreation(forMapping: entityMapping, manager: self)
            try step()
        }
        for (entityMapping, policy) in steps {
            currentEntityMapping = entityMapping
            for pair in associations[entityMapping.name ?? ""] ?? [] {
                try policy.createRelationships(forDestination: pair.destination, in: entityMapping, manager: self)
            }
            try policy.endRelationshipCreation(forMapping: entityMapping, manager: self)
            try step()
        }
        for (entityMapping, policy) in steps {
            currentEntityMapping = entityMapping
            try policy.performCustomValidation(forMapping: entityMapping, manager: self)
            try policy.endEntityMapping(entityMapping, manager: self)
            try step()
        }
        try destination.save()
        migrationProgress = 1
    }

    open func migrateStore(from sourceURL: URL, type sourceType: NSPersistentStore.StoreType, options sOptions: [AnyHashable: Any]? = nil,
                           mapping: NSMappingModel, to dURL: URL, type destinationType: NSPersistentStore.StoreType,
                           options dOptions: [AnyHashable: Any]? = nil) throws {
        try migrateStore(from: sourceURL, sourceType: sourceType.rawValue, options: sOptions, with: mapping,
                         toDestinationURL: dURL, destinationType: destinationType.rawValue, destinationOptions: dOptions)
    }

    /// Records that the destination instance was made for the source instance by the mapping.
    open func associate(sourceInstance: NSManagedObject, withDestinationInstance destinationInstance: NSManagedObject,
                        for entityMapping: NSEntityMapping) {
        associations[entityMapping.name ?? "", default: []].append((sourceInstance, destinationInstance))
    }

    /// The destination instances the mapping made for the source instances (for every source
    /// instance, with none given).
    open func destinationInstances(forEntityMappingName mappingName: String, sourceInstances: [NSManagedObject]?) -> [NSManagedObject] {
        let pairs = associations[mappingName] ?? []
        guard let sourceInstances else { return pairs.map(\.destination) }
        return pairs.filter { pair in sourceInstances.contains { $0 === pair.source } }.map(\.destination)
    }

    /// The source instances the mapping made the destination instances from.
    open func sourceInstances(forEntityMappingName mappingName: String, destinationInstances: [NSManagedObject]?) -> [NSManagedObject] {
        let pairs = associations[mappingName] ?? []
        guard let destinationInstances else { return pairs.map(\.source) }
        return pairs.filter { pair in destinationInstances.contains { $0 === pair.destination } }.map(\.source)
    }

    open func sourceEntity(for mEntity: NSEntityMapping) -> NSEntityDescription? {
        mEntity.sourceEntityName.flatMap { sourceModel.entitiesByName[$0] }
    }

    open func destinationEntity(for mEntity: NSEntityMapping) -> NSEntityDescription? {
        mEntity.destinationEntityName.flatMap { destinationModel.entitiesByName[$0] }
    }

    /// Stops the migration in progress: `migrateStore` throws the error.
    open func cancelMigrationWithError(_ error: any Error) {
        cancellation = error
    }

    /// The destination instance made for a source object by any mapping.
    func _destination(for source: NSManagedObject) -> NSManagedObject? {
        for pairs in associations.values {
            if let pair = pairs.first(where: { $0.source === source }) { return pair.destination }
        }
        return nil
    }

    /// The mapping's policy: an instance of the class it names ("Module.Policy"), when Swift
    /// knows one by that name, or the default policy.
    private func _policy(for mapping: NSEntityMapping) -> NSEntityMigrationPolicy {
        guard let name = mapping.entityMigrationPolicyClassName else { return NSEntityMigrationPolicy() }
        let parts = name.split(separator: ".").map(String.init)
        if parts.count == 2, let type = _cdType(named: parts[1], in: parts[0], kind: "C") as? NSEntityMigrationPolicy.Type {
            return type.init()
        }
        if let type = NSClassFromString(name) as? NSEntityMigrationPolicy.Type {
            return type.init()
        }
        return NSEntityMigrationPolicy()
    }
}

// MARK: - Models for a store

extension NSManagedObjectModel {
    /// The merged model of the bundles when it can open a store with the metadata (stores here
    /// open with any model, so it is the merged model).
    public class func mergedModel(from bundles: [Bundle]?, forStoreMetadata metadata: [String: Any],
                                _ fileID: String = #fileID) -> NSManagedObjectModel? {
        guard let model = mergedModel(from: bundles, fileID),
              model.isConfiguration(withName: nil, compatibleWithStoreMetadata: metadata) else { return nil }
        return model
    }
}
