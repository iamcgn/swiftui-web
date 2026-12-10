// The managed object model: entities with their attributes and relationships. On Apple's
// platforms Xcode compiles an `.xcdatamodeld` into a `.momd` the app loads by name; here the
// CoreDataModel build plugin turns the model into Swift (the entity classes Xcode would generate,
// and a description of the model) and `NSPersistentContainer(name:)` finds that description by
// the model's name, in the module that names it.

/// Types of attributes.
public enum NSAttributeType: UInt, Sendable {
    case undefinedAttributeType = 0
    case integer16AttributeType = 100
    case integer32AttributeType = 200
    case integer64AttributeType = 300
    case decimalAttributeType = 400
    case doubleAttributeType = 500
    case floatAttributeType = 600
    case stringAttributeType = 700
    case booleanAttributeType = 800
    case dateAttributeType = 900
    case binaryDataAttributeType = 1000
    case UUIDAttributeType = 1100
    case URIAttributeType = 1200
    case transformableAttributeType = 1800
    case objectIDAttributeType = 2000
    case compositeAttributeType = 2100
}

/// What a relationship does to its destinations when its source is deleted.
public enum NSDeleteRule: UInt, Sendable {
    case noActionDeleteRule = 0, nullifyDeleteRule, cascadeDeleteRule, denyDeleteRule
}

// MARK: - Properties

/// A description of a property of an entity.
open class NSPropertyDescription: Hashable, CustomStringConvertible, @unchecked Sendable {
    public var name: String
    public var isOptional = true
    public var isTransient = false
    public var isIndexed = false
    public var isIndexedBySpotlight = false
    public var renamingIdentifier: String?
    public var userInfo: [AnyHashable: Any]?
    public var versionHashModifier: String?
    /// The entity the property belongs to.
    public internal(set) weak var entity: NSEntityDescription!

    public init() { name = "" }
    init(name: String) { self.name = name }

    /// A digest of what makes the property's stored form (its name, type and optionality), which
    /// a store records to tell which model version wrote it. Not Core Data's own digest: one
    /// computed the same way on every platform here.
    public var versionHash: Data { _cdVersionHash(_versionHashText) }
    var _versionHashText: String {
        "\(name)|\(isOptional)|\(isTransient)|\(versionHashModifier ?? "")"
    }

    public static func == (lhs: NSPropertyDescription, rhs: NSPropertyDescription) -> Bool { lhs === rhs }
    public func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
    open var description: String { "\(type(of: self))(\(name))" }
}

/// A description of an attribute of an entity.
open class NSAttributeDescription: NSPropertyDescription, @unchecked Sendable {
    public var attributeType: NSAttributeType = .undefinedAttributeType
    public var attributeValueClassName: String?
    public var defaultValue: Any?
    public var valueTransformerName: String?
    public var allowsExternalBinaryDataStorage = false
    public var preservesValueInHistoryOnDeletion = false
    public var allowsCloudEncryption = false

    public override init() { super.init() }

    override var _versionHashText: String { super._versionHashText + "|a\(attributeType.rawValue)" }

    /// A generated model's attribute (the CoreDataModel plugin).
    public static func _generated(_ name: String, _ type: NSAttributeType, optional: Bool, transient: Bool = false, defaultValue: Any? = nil,
                                  hashModifier: String? = nil, renamingIdentifier: String? = nil) -> NSAttributeDescription {
        let attribute = NSAttributeDescription()
        attribute.name = name
        attribute.versionHashModifier = hashModifier
        attribute.renamingIdentifier = renamingIdentifier
        attribute.attributeType = type
        attribute.isOptional = optional
        attribute.isTransient = transient
        attribute.defaultValue = defaultValue
        return attribute
    }
}

/// A description of a relationship between two entities.
open class NSRelationshipDescription: NSPropertyDescription, @unchecked Sendable {
    public var destinationEntity: NSEntityDescription?
    public var inverseRelationship: NSRelationshipDescription?
    public var maxCount = 0
    public var minCount = 0
    public var deleteRule: NSDeleteRule = .nullifyDeleteRule
    public var isOrdered = false
    /// Whether the relationship can hold more than one destination.
    public var isToMany: Bool { maxCount != 1 }

    var _destinationName: String?
    var _inverseName: String?

    public override init() { super.init() }

    override var _versionHashText: String {
        super._versionHashText + "|r\(destinationEntity?.name ?? _destinationName ?? "")|\(isToMany)|\(isOrdered)|\(minCount)|\(maxCount)"
    }

    /// A generated model's relationship (the CoreDataModel plugin).
    public static func _generated(_ name: String, destination: String, inverse: String?, toMany: Bool, ordered: Bool = false,
                                  optional: Bool, deleteRule: NSDeleteRule, minCount: Int = 0, maxCount: Int = 0,
                                  hashModifier: String? = nil, renamingIdentifier: String? = nil) -> NSRelationshipDescription {
        let relationship = NSRelationshipDescription()
        relationship.name = name
        relationship.versionHashModifier = hashModifier
        relationship.renamingIdentifier = renamingIdentifier
        relationship._destinationName = destination
        relationship._inverseName = inverse
        relationship.maxCount = toMany ? maxCount : 1
        relationship.minCount = minCount
        relationship.isOrdered = ordered
        relationship.isOptional = optional
        relationship.deleteRule = deleteRule
        return relationship
    }
}

// MARK: - Entities

/// A description of an entity in Core Data.
open class NSEntityDescription: Hashable, CustomStringConvertible, @unchecked Sendable {
    public var name: String?
    public var managedObjectClassName: String!
    public var isAbstract = false
    public var userInfo: [AnyHashable: Any]?
    public var uniquenessConstraints: [[Any]] = []
    public var renamingIdentifier: String?
    public var versionHashModifier: String?
    public internal(set) weak var managedObjectModel: NSManagedObjectModel!
    public internal(set) weak var superentity: NSEntityDescription?
    public var subentities: [NSEntityDescription] = [] {
        didSet { for entity in subentities { entity.superentity = self } }
    }

    private var ownProperties: [NSPropertyDescription] = []
    /// The entity's properties, its superentity's included.
    public var properties: [NSPropertyDescription] {
        get { (superentity?.properties ?? []) + ownProperties }
        set {
            ownProperties = newValue
            for property in newValue { property.entity = self }
        }
    }
    public var propertiesByName: [String: NSPropertyDescription] { Dictionary(properties.map { ($0.name, $0) }, uniquingKeysWith: { _, last in last }) }
    public var attributesByName: [String: NSAttributeDescription] {
        Dictionary(properties.compactMap { $0 as? NSAttributeDescription }.map { ($0.name, $0) }, uniquingKeysWith: { _, last in last })
    }
    public var relationshipsByName: [String: NSRelationshipDescription] {
        Dictionary(properties.compactMap { $0 as? NSRelationshipDescription }.map { ($0.name, $0) }, uniquingKeysWith: { _, last in last })
    }
    public func relationships(forDestination entity: NSEntityDescription) -> [NSRelationshipDescription] {
        relationshipsByName.values.filter { $0.destinationEntity === entity }
    }
    /// Whether the entity is this one or one of its subentities' ancestors.
    public func isKindOf(entity: NSEntityDescription) -> Bool {
        var current: NSEntityDescription? = self
        while let e = current { if e === entity { return true }; current = e.superentity }
        return false
    }

    // The class that represents the entity's objects, as the model names it.
    var _class: NSManagedObject.Type?
    var _module: String?
    var _superentityName: String?
    /// Swift key paths into the generated class, by property name.
    var _keyPaths: [AnyKeyPath: String] = [:]

    public init() {}

    /// The class of the entity's objects: the generated class, or the class the model names
    /// (looked up in the module the model was generated in), or the superentity's, or
    /// `NSManagedObject`.
    var managedObjectClass: NSManagedObject.Type {
        if let _class { return _class }
        if let className = managedObjectClassName, className != "NSManagedObject" {
            let parts = className.split(separator: ".").map(String.init)
            let bare = parts.last ?? className
            let modules = [parts.count > 1 && !parts[0].isEmpty ? parts[0] : nil, _module].compactMap { $0 }
            for module in modules {
                if let type = _cdType(named: bare, in: module, kind: "C") as? NSManagedObject.Type { _class = type; return type }
            }
        }
        return superentity?.managedObjectClass ?? NSManagedObject.self
    }

    /// The entity in the context's model with the name.
    open class func entity(forEntityName entityName: String, in context: NSManagedObjectContext) -> NSEntityDescription? {
        context._model?.entitiesByName[entityName] ?? _CDModelRegistry.entity(named: entityName)
    }

    /// Creates, configures, and returns an instance of the class for the entity with the name.
    open class func insertNewObject(forEntityName entityName: String, into context: NSManagedObjectContext) -> NSManagedObject {
        guard let entity = entity(forEntityName: entityName, in: context) else {
            fatalError("NSEntityDescription: no entity named \(entityName) in the context's model")
        }
        return entity.managedObjectClass.init(entity: entity, insertInto: context)
    }

    /// A generated model's entity (the CoreDataModel plugin).
    public static func _generated(_ name: String, className: String, class managedClass: NSManagedObject.Type?, module: String,
                                  parent: String? = nil, isAbstract: Bool = false, properties: [NSPropertyDescription],
                                  keyPaths: [AnyKeyPath: String] = [:], hashModifier: String? = nil,
                                  renamingIdentifier: String? = nil) -> NSEntityDescription {
        let entity = NSEntityDescription()
        entity.name = name
        entity.versionHashModifier = hashModifier
        entity.renamingIdentifier = renamingIdentifier
        entity.managedObjectClassName = className
        entity._class = managedClass
        entity._module = module
        entity._superentityName = parent
        entity.isAbstract = isAbstract
        entity.properties = properties
        entity._keyPaths = keyPaths
        return entity
    }

    /// A digest of the entity's stored form: its name, its superentity, and its properties'
    /// digests (see `NSPropertyDescription.versionHash`).
    public var versionHash: Data {
        var text = "\(name ?? "")|\(superentity?.name ?? _superentityName ?? "")|\(isAbstract)|\(versionHashModifier ?? "")"
        for property in properties.sorted(by: { $0.name < $1.name }) { text += "\n" + property._versionHashText }
        return _cdVersionHash(text)
    }

    public static func == (lhs: NSEntityDescription, rhs: NSEntityDescription) -> Bool { lhs === rhs }
    public func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
    open var description: String { "NSEntityDescription(\(name ?? "?"))" }
}

// MARK: - The model

/// A programmatic representation of a model, a collection of entities.
open class NSManagedObjectModel: CustomStringConvertible, @unchecked Sendable {
    private var _entities: [NSEntityDescription] = []
    /// The model's name when it was asked for by name before its description was registered:
    /// it is resolved from the registry when first used.
    var _pendingName: String?
    var _pendingModule: String?
    public var versionIdentifiers: Set<AnyHashable> = []
    public var localizationDictionary: [String: String]?
    var _configurations: [String: [String]] = [:]

    public init() {}

    /// The model whose compiled form is at the URL: here, the generated model with the URL's
    /// file name (`Model.momd` is the model of `Model.xcdatamodeld`), or, for a version's
    /// compiled model inside a bundle (`Model.momd/Model 2.mom`, or `.omo`), that version.
    public convenience init?(contentsOf url: URL, _ fileID: String = #fileID) {
        guard let model = NSManagedObjectModel._registered(at: url, module: _cdModule(fileID)) else { return nil }
        self.init(copying: model)
    }

    /// The model at the URL, as a function value (`urls.compactMap(NSManagedObjectModel.init(contentsOf:))`,
    /// Dime's store snapshot): a model already registered under the URL's file name.
    @_disfavoredOverload
    public convenience init?(contentsOf url: URL) {
        guard let model = NSManagedObjectModel._registered(at: url, module: nil) else { return nil }
        self.init(copying: model)
    }

    convenience init(copying model: NSManagedObjectModel) {
        self.init()
        _entities = model.entities
        _configurations = model._configurations
        _versionName = model._versionName
        _isEarlierVersion = model._isEarlierVersion
        for entity in _entities where entity.managedObjectModel == nil { entity.managedObjectModel = self }
    }

    /// The registered model a compiled model's URL names: a version in a bundle
    /// (`Model.momd/Model 2.mom`), or the model by its file name (`Model.momd`).
    static func _registered(at url: URL, module: String?) -> NSManagedObjectModel? {
        func stem(_ file: String) -> String {
            let name = file.split(separator: ".", omittingEmptySubsequences: false).dropLast().joined(separator: ".")
            return name.isEmpty ? file : name
        }
        let file = url.lastPathComponent
        let parent = url.deletingLastPathComponent().lastPathComponent
        if url.pathExtension == "mom" || url.pathExtension == "omo", parent.hasSuffix(".momd"),
           let version = _CDModelRegistry.version(stem(file), of: stem(parent), module: module) {
            return version
        }
        return _CDModelRegistry.model(named: stem(file), module: module)
    }

    /// The model made by merging the models found (here: every generated model registered).
    open class func mergedModel(from bundles: [Bundle]?, _ fileID: String = #fileID) -> NSManagedObjectModel? {
        _CDModelRegistry.registerGenerated(module: _cdModule(fileID))
        return NSManagedObjectModel(byMerging: _CDModelRegistry.all)
    }

    public convenience init?(byMerging models: [NSManagedObjectModel]?) {
        self.init()
        _entities = (models ?? []).flatMap(\.entities)
    }

    /// The entities in the model.
    public var entities: [NSEntityDescription] {
        get { resolvePending(); return _entities }
        set {
            _entities = newValue
            _pendingName = nil
            link()
        }
    }
    public var entitiesByName: [String: NSEntityDescription] {
        Dictionary(entities.compactMap { e in e.name.map { ($0, e) } }, uniquingKeysWith: { first, _ in first })
    }
    public var configurations: [String] { Array(_configurations.keys) }
    public func entities(forConfigurationName configuration: String?) -> [NSEntityDescription]? {
        guard let configuration, let names = _configurations[configuration] else { return entities }
        return entities.filter { names.contains($0.name ?? "") }
    }
    public func fetchRequestTemplate(forName name: String) -> NSFetchRequest<NSFetchRequestResult>? { nil }
    /// Each entity's `versionHash`, by name (what a store records of the model that wrote it).
    public var entityVersionHashesByName: [String: Data] {
        Dictionary(entities.compactMap { e in e.name.map { ($0, e.versionHash) } }, uniquingKeysWith: { first, _ in first })
    }

    /// Whether the configuration's entities are the ones the store's metadata records. A store
    /// that records none (written before stores kept their model's digests) opens with any model
    /// but an earlier version of a bundle's model.
    public func isConfiguration(withName configuration: String?, compatibleWithStoreMetadata metadata: [String: Any]) -> Bool {
        guard let stored = metadata[NSStoreModelVersionHashesKey] as? [String: Data] else { return !_isEarlierVersion }
        let entities = self.entities(forConfigurationName: configuration) ?? []
        if configuration == nil, stored.count != entities.count { return false }
        return entities.allSatisfy { entity in entity.name.map { stored[$0] == entity.versionHash } ?? true }
    }

    /// The version's name in its bundle ("Model/Model 2"), for a version's model.
    var _versionName: String?
    /// Whether this is a bundle's version other than its current one.
    var _isEarlierVersion = false

    /// Connects the entities: superentities, relationship destinations and inverses.
    func link() {
        let byName = Dictionary(_entities.compactMap { e in e.name.map { ($0, e) } }, uniquingKeysWith: { first, _ in first })
        for entity in _entities {
            entity.managedObjectModel = self
            if let parent = entity._superentityName, let superentity = byName[parent], !superentity.subentities.contains(where: { $0 === entity }) {
                superentity.subentities.append(entity)
            }
        }
        for entity in _entities {
            for case let relationship as NSRelationshipDescription in entity.properties {
                if relationship.destinationEntity == nil, let destination = relationship._destinationName { relationship.destinationEntity = byName[destination] }
                if relationship.inverseRelationship == nil, let inverse = relationship._inverseName {
                    relationship.inverseRelationship = relationship.destinationEntity?.relationshipsByName[inverse]
                }
            }
        }
    }

    private func resolvePending() {
        guard let name = _pendingName, let model = _CDModelRegistry.model(named: name, module: _pendingModule), model !== self else { return }
        _pendingName = nil
        _entities = model._entities
        _configurations = model._configurations
    }

    /// A generated model (the CoreDataModel plugin): its entities linked, and registered by name.
    /// The current version's name, for a bundle (`.xcdatamodeld`) with versions: the model is
    /// that version too.
    public static func _generated(name: String, entities: [NSEntityDescription], configurations: [String: [String]] = [:],
                                  currentVersion: String? = nil) -> NSManagedObjectModel {
        let model = NSManagedObjectModel()
        model._entities = entities
        model._configurations = configurations
        model.link()
        _CDModelRegistry.register(model, named: name)
        if let currentVersion { _CDModelRegistry.register(model, version: currentVersion, of: name) }
        return model
    }

    /// An earlier version of a generated bundle's model: its entities' objects are plain
    /// managed objects, as Core Data makes them while it migrates a store.
    public static func _generatedVersion(_ version: String, of bundle: String, entities: [NSEntityDescription],
                                         configurations: [String: [String]] = [:]) -> NSManagedObjectModel {
        let model = NSManagedObjectModel()
        model._entities = entities
        model._configurations = configurations
        model._versionName = bundle + "/" + version
        model._isEarlierVersion = true
        model.link()
        _CDModelRegistry.register(model, version: version, of: bundle)
        return model
    }

    open var description: String { "NSManagedObjectModel(\(entities.compactMap(\.name).joined(separator: ", ")))" }
}

/// What the CoreDataModel plugin generates for each data model: the model's description, made
/// once.
public protocol _GeneratedCoreDataModel {
    static var model: NSManagedObjectModel { get }
}

/// A top-level type of a module by name: its mangled name first (`4Main4ItemC` for a class,
/// `O` for an enum), then the dotted name.
func _cdType(named name: String, in module: String, kind: String) -> Any.Type? {
    func mangled(_ identifier: String) -> String { "\(identifier.utf8.count)\(identifier)" }
    if module.allSatisfy({ $0.isASCII }), name.allSatisfy({ $0.isASCII }),
       let type = _typeByName(mangled(module) + mangled(name) + kind) {
        return type
    }
    return _typeByName("\(module).\(name)")
}

/// The module a `#fileID` names (`Module/File.swift`).
func _cdModule(_ fileID: String) -> String? {
    fileID.split(separator: "/").first.map(String.init)
}

/// The generated models, by name: each registers when made; one not made yet is found by its
/// generated type's name in the module that asks for it.
enum _CDModelRegistry {
    nonisolated(unsafe) private static var models: [String: NSManagedObjectModel] = [:]
    nonisolated(unsafe) private static var order: [String] = []

    static func register(_ model: NSManagedObjectModel, named name: String) {
        if models[name] == nil { order.append(name) }
        models[name] = model
    }

    static var all: [NSManagedObjectModel] { order.compactMap { models[$0] } }

    /// The generated type's name for a model (the plugin writes the same).
    static func typeName(for model: String) -> String {
        "_SwiftUIWebCoreDataModel_" + String(model.map { $0.isLetter || $0.isNumber || $0 == "_" ? $0 : "_" })
    }

    // Each bundle's versions ("Model/Model 2"), apart from the models above: an earlier version
    // is no part of the merged model, and its entities are not the generated classes'.
    nonisolated(unsafe) private static var versions: [String: NSManagedObjectModel] = [:]
    nonisolated(unsafe) static var mappings: [(name: String, source: (version: String, bundle: String),
                                               destination: (version: String, bundle: String), module: String, model: NSMappingModel)] = []

    static func register(_ model: NSManagedObjectModel, version: String, of bundle: String) {
        versions[bundle + "/" + version] = model
    }

    /// The generated type's name for an earlier version of a bundle's model.
    static func typeName(forVersion version: String, of bundle: String) -> String {
        typeName(for: bundle) + "__" + String(version.map { $0.isLetter || $0.isNumber || $0 == "_" ? $0 : "_" })
    }

    /// A version of a bundle's model: an earlier one's own generated type, or the current one
    /// (registered with the bundle's model).
    static func version(_ version: String, of bundle: String, module: String?) -> NSManagedObjectModel? {
        if let model = versions[bundle + "/" + version] { return model }
        guard let module else { return nil }
        if let type = _cdType(named: typeName(forVersion: version, of: bundle), in: module, kind: "O") as? _GeneratedCoreDataModel.Type {
            return type.model
        }
        if let type = _cdType(named: typeName(for: bundle), in: module, kind: "O") as? _GeneratedCoreDataModel.Type {
            _ = type.model
        }
        return versions[bundle + "/" + version]
    }

    static func register(_ mapping: NSMappingModel, named name: String, source: (version: String, bundle: String),
                         destination: (version: String, bundle: String), module: String) {
        mappings.removeAll { $0.name == name && $0.module == module }
        mappings.append((name: name, source: source, destination: destination, module: module, model: mapping))
    }

    static func model(named name: String, module: String?) -> NSManagedObjectModel? {
        if let model = models[name] { return model }
        if let module, let type = _cdType(named: typeName(for: name), in: module, kind: "O") as? _GeneratedCoreDataModel.Type {
            return type.model
        }
        return nil
    }

    /// Registers the models generated in a module that are known by name (the module's own
    /// `_SwiftUIWebCoreDataModels` index, which the plugin writes).
    static func registerGenerated(module: String?) {
        guard let module, let index = _cdType(named: "_SwiftUIWebCoreDataModels", in: module, kind: "O") as? _GeneratedCoreDataModelIndex.Type else { return }
        for type in index.models { _ = type.model }
        for type in index.versions { _ = type.model }
        for type in index.mappings { _ = type.mapping }
    }

    static func entity(named name: String) -> NSEntityDescription? {
        for model in all { if let entity = model.entitiesByName[name] { return entity } }
        return nil
    }

    static func entity(for type: AnyClass) -> NSEntityDescription? {
        for model in all {
            if let entity = model.entities.first(where: { $0._class == type || ($0._class == nil && $0.managedObjectClass == type) }) { return entity }
        }
        return nil
    }

    static func key(for keyPath: AnyKeyPath) -> String? {
        for model in all { for entity in model.entities { if let key = entity._keyPaths[keyPath] { return key } } }
        return nil
    }
}

/// The index of a module's generated models (the CoreDataModel plugin).
public protocol _GeneratedCoreDataModelIndex {
    static var models: [any _GeneratedCoreDataModel.Type] { get }
    /// The earlier versions of the module's bundles.
    static var versions: [any _GeneratedCoreDataModel.Type] { get }
    /// The module's mapping models (`.xcmappingmodel`).
    static var mappings: [any _GeneratedCoreDataMapping.Type] { get }
}

extension _GeneratedCoreDataModelIndex {
    public static var versions: [any _GeneratedCoreDataModel.Type] { [] }
    public static var mappings: [any _GeneratedCoreDataMapping.Type] { [] }
}

/// What the CoreDataModel plugin generates for each mapping model: the mapping, made once.
public protocol _GeneratedCoreDataMapping {
    static var mapping: NSMappingModel { get }
}

/// A digest of a description's text: four 64-bit FNV-1a passes with different offsets, so the
/// same text gives the same 32 bytes on every platform.
func _cdVersionHash(_ text: String) -> Data {
    var bytes: [UInt8] = []
    for seed: UInt64 in [0xcbf2_9ce4_8422_2325, 0x8422_2325_cbf2_9ce4, 0x9e37_79b9_7f4a_7c15, 0x0123_4567_89ab_cdef] {
        var hash = seed
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x0000_0100_0000_01b3
        }
        for shift in stride(from: 56, through: 0, by: -8) { bytes.append(UInt8(truncatingIfNeeded: hash >> UInt64(shift))) }
    }
    return Data(bytes)
}
