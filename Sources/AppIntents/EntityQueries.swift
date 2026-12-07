// Entity property queries (the Find action Shortcuts builds for an entity: its properties, the
// comparators each one takes and the orders its results sort in) and the other kinds of entity:
// unique entities (one per app, like its settings), transient entities (made by an intent and
// never looked up), file entities, entities indexed in Spotlight, and the identifiers and search
// criteria that name them. Nothing on the web builds a Find action, so a query runs only when the
// app calls it; the declarations hold what the app gave them, so the app can read them back.
import WebFoundation
import SwiftUI
import CoreSpotlight

// MARK: - Comparators

/// A comparator an entity property query accepts for one property: it turns the value a person
/// compares against into the query's own form (a predicate, a filter).
public protocol EntityQueryComparator<Value, ComparatorMappingType>: Sendable {
    associatedtype Value
    associatedtype ComparatorMappingType
    /// The operation the comparator stands for.
    static var operation: EntityQueryComparatorOperation { get }
    /// The query's form of a comparison with `values` (one value, or two for a range).
    func map(_ values: [Value]) -> ComparatorMappingType?
}

/// The operations a comparator can stand for.
public enum EntityQueryComparatorOperation: Hashable, Sendable {
    case equalTo, notEqualTo, lessThan, lessThanOrEqualTo, greaterThan, greaterThanOrEqualTo
    case contains, hasPrefix, hasSuffix, isBetween
}

/// Whether a query's comparisons must all hold or only one.
public enum EntityQueryComparatorMode: Hashable, Sendable {
    case and
    case or
}

/// A comparator with its value and query types kept and its kind erased.
public struct AnyEntityQueryComparator<Value, ComparatorMappingType>: @unchecked Sendable {
    /// The operation the comparator stands for.
    public let operation: EntityQueryComparatorOperation
    private let transform: ([Value]) -> ComparatorMappingType?

    public init<Comparator: EntityQueryComparator>(_ comparator: Comparator) where Comparator.Value == Value, Comparator.ComparatorMappingType == ComparatorMappingType {
        operation = Comparator.operation
        transform = comparator.map
    }

    /// The query's form of a comparison with `values`.
    public func map(_ values: [Value]) -> ComparatorMappingType? { transform(values) }
}

/// Matches a property equal to the value.
public struct EqualToComparator<Value, ComparatorMappingType>: EntityQueryComparator, @unchecked Sendable {
    public static var operation: EntityQueryComparatorOperation { .equalTo }
    let mappingTransform: (Value) -> ComparatorMappingType
    public init(mappingTransform: @escaping (Value) -> ComparatorMappingType) { self.mappingTransform = mappingTransform }
    public func map(_ values: [Value]) -> ComparatorMappingType? { values.first.map(mappingTransform) }
}

/// Matches a property not equal to the value.
public struct NotEqualToComparator<Value, ComparatorMappingType>: EntityQueryComparator, @unchecked Sendable {
    public static var operation: EntityQueryComparatorOperation { .notEqualTo }
    let mappingTransform: (Value) -> ComparatorMappingType
    public init(mappingTransform: @escaping (Value) -> ComparatorMappingType) { self.mappingTransform = mappingTransform }
    public func map(_ values: [Value]) -> ComparatorMappingType? { values.first.map(mappingTransform) }
}

/// Matches a property less than the value.
public struct LessThanComparator<Value, ComparatorMappingType>: EntityQueryComparator, @unchecked Sendable {
    public static var operation: EntityQueryComparatorOperation { .lessThan }
    let mappingTransform: (Value) -> ComparatorMappingType
    public init(mappingTransform: @escaping (Value) -> ComparatorMappingType) { self.mappingTransform = mappingTransform }
    public func map(_ values: [Value]) -> ComparatorMappingType? { values.first.map(mappingTransform) }
}

/// Matches a property less than or equal to the value.
public struct LessThanOrEqualToComparator<Value, ComparatorMappingType>: EntityQueryComparator, @unchecked Sendable {
    public static var operation: EntityQueryComparatorOperation { .lessThanOrEqualTo }
    let mappingTransform: (Value) -> ComparatorMappingType
    public init(mappingTransform: @escaping (Value) -> ComparatorMappingType) { self.mappingTransform = mappingTransform }
    public func map(_ values: [Value]) -> ComparatorMappingType? { values.first.map(mappingTransform) }
}

/// Matches a property greater than the value.
public struct GreaterThanComparator<Value, ComparatorMappingType>: EntityQueryComparator, @unchecked Sendable {
    public static var operation: EntityQueryComparatorOperation { .greaterThan }
    let mappingTransform: (Value) -> ComparatorMappingType
    public init(mappingTransform: @escaping (Value) -> ComparatorMappingType) { self.mappingTransform = mappingTransform }
    public func map(_ values: [Value]) -> ComparatorMappingType? { values.first.map(mappingTransform) }
}

/// Matches a property greater than or equal to the value.
public struct GreaterThanOrEqualToComparator<Value, ComparatorMappingType>: EntityQueryComparator, @unchecked Sendable {
    public static var operation: EntityQueryComparatorOperation { .greaterThanOrEqualTo }
    let mappingTransform: (Value) -> ComparatorMappingType
    public init(mappingTransform: @escaping (Value) -> ComparatorMappingType) { self.mappingTransform = mappingTransform }
    public func map(_ values: [Value]) -> ComparatorMappingType? { values.first.map(mappingTransform) }
}

/// Matches a property that contains the value.
public struct ContainsComparator<Value, ComparatorMappingType>: EntityQueryComparator, @unchecked Sendable {
    public static var operation: EntityQueryComparatorOperation { .contains }
    let mappingTransform: (Value) -> ComparatorMappingType
    public init(mappingTransform: @escaping (Value) -> ComparatorMappingType) { self.mappingTransform = mappingTransform }
    public func map(_ values: [Value]) -> ComparatorMappingType? { values.first.map(mappingTransform) }
}

/// Matches a property that starts with the value.
public struct HasPrefixComparator<Value, ComparatorMappingType>: EntityQueryComparator, @unchecked Sendable {
    public static var operation: EntityQueryComparatorOperation { .hasPrefix }
    let mappingTransform: (Value) -> ComparatorMappingType
    public init(mappingTransform: @escaping (Value) -> ComparatorMappingType) { self.mappingTransform = mappingTransform }
    public func map(_ values: [Value]) -> ComparatorMappingType? { values.first.map(mappingTransform) }
}

/// Matches a property that ends with the value.
public struct HasSuffixComparator<Value, ComparatorMappingType>: EntityQueryComparator, @unchecked Sendable {
    public static var operation: EntityQueryComparatorOperation { .hasSuffix }
    let mappingTransform: (Value) -> ComparatorMappingType
    public init(mappingTransform: @escaping (Value) -> ComparatorMappingType) { self.mappingTransform = mappingTransform }
    public func map(_ values: [Value]) -> ComparatorMappingType? { values.first.map(mappingTransform) }
}

/// Matches a property between two values, inclusive.
public struct IsBetweenComparator<Value, ComparatorMappingType>: EntityQueryComparator, @unchecked Sendable {
    public static var operation: EntityQueryComparatorOperation { .isBetween }
    let mappingTransform: (Value, Value) -> ComparatorMappingType
    public init(mappingTransform: @escaping (Value, Value) -> ComparatorMappingType) { self.mappingTransform = mappingTransform }

    public func map(_ values: [Value]) -> ComparatorMappingType? {
        values.count == 2 ? mappingTransform(values[0], values[1]) : nil
    }
}

/// Builds the comparators of one property.
@resultBuilder
public enum EntityQueryComparatorsBuilder<Value, ComparatorMappingType> {
    public typealias Component = [AnyEntityQueryComparator<Value, ComparatorMappingType>]

    public static func buildExpression<Comparator: EntityQueryComparator>(_ comparator: Comparator) -> Component
    where Comparator.Value == Value, Comparator.ComparatorMappingType == ComparatorMappingType {
        [AnyEntityQueryComparator(comparator)]
    }

    public static func buildBlock(_ components: Component...) -> Component { components.flatMap { $0 } }
}

// MARK: - Properties

/// One property a query can filter by, with its comparators.
public protocol EntityQueryPropertyDeclaration<Entity, ComparatorMappingType>: Sendable {
    associatedtype Entity: AppEntity
    associatedtype ComparatorMappingType
    /// The property, as a key path to its wrapper on the entity.
    var keyPath: AnyKeyPath { get }
    /// The operations its comparators stand for.
    var operations: [EntityQueryComparatorOperation] { get }
}

/// A property a query can filter by: `Property(\BookEntity.$title) { EqualToComparator { … } }`.
public struct EntityQueryProperty<Entity: AppEntity, PropertyType: AnyIntentValue, ComparatorMappingType>: EntityQueryPropertyDeclaration, @unchecked Sendable {
    public typealias QueryComparators = [AnyEntityQueryComparator<PropertyType.Value, ComparatorMappingType>]

    public let property: KeyPath<Entity, PropertyType>
    /// The property's comparators.
    public let comparators: QueryComparators

    public init(_ property: KeyPath<Entity, PropertyType>,
                @EntityQueryComparatorsBuilder<PropertyType.Value, ComparatorMappingType> comparators: () -> QueryComparators) {
        self.property = property
        self.comparators = comparators()
    }

    /// A property of a related entity, filtered through that entity.
    public init<Root: AppEntity>(_ property: KeyPath<Root, PropertyType>, entityProvider: KeyPath<Entity, Root>,
                                 @EntityQueryComparatorsBuilder<PropertyType.Value, ComparatorMappingType> comparators: () -> QueryComparators) {
        self.property = entityProvider.appending(path: property)
        self.comparators = comparators()
    }

    public var keyPath: AnyKeyPath { property }
    public var operations: [EntityQueryComparatorOperation] { comparators.map(\.operation) }

    /// The query's form of comparing the property with `values` by `operation`, if the property
    /// takes that operation.
    public func map(_ operation: EntityQueryComparatorOperation, _ values: [PropertyType.Value]) -> ComparatorMappingType? {
        comparators.first { $0.operation == operation }?.map(values)
    }
}

/// Builds the properties of a query.
@resultBuilder
public enum EntityQueryPropertiesBuilder<Entity: AppEntity, ComparatorMappingType> {
    public typealias Component = [any EntityQueryPropertyDeclaration<Entity, ComparatorMappingType>]

    public static func buildExpression<Property: EntityQueryPropertyDeclaration>(_ property: Property) -> Component
    where Property.Entity == Entity, Property.ComparatorMappingType == ComparatorMappingType {
        [property]
    }

    public static func buildBlock(_ components: Component...) -> Component { components.flatMap { $0 } }
}

/// The properties a query can filter by.
public struct EntityQueryProperties<Entity: AppEntity, ComparatorMappingType>: @unchecked Sendable {
    public let properties: [any EntityQueryPropertyDeclaration<Entity, ComparatorMappingType>]

    public init(@EntityQueryPropertiesBuilder<Entity, ComparatorMappingType> properties: () -> [any EntityQueryPropertyDeclaration<Entity, ComparatorMappingType>]) {
        self.properties = properties()
    }

    /// The property at `keyPath`, if the query filters by it.
    public subscript(_ keyPath: AnyKeyPath) -> (any EntityQueryPropertyDeclaration<Entity, ComparatorMappingType>)? {
        properties.first { $0.keyPath == keyPath }
    }
}

// MARK: - Sorting

/// A property a query's results can sort by.
public struct EntityQuerySortableByProperty<Entity: AppEntity>: @unchecked Sendable {
    public let keyPath: PartialKeyPath<Entity>
    public init<PropertyType: AnyIntentValue>(_ property: KeyPath<Entity, PropertyType>) { keyPath = property }
}

/// Builds the properties a query's results can sort by.
@resultBuilder
public enum EntityQuerySortingOptionsBuilder<Entity: AppEntity> {
    public static func buildExpression(_ option: EntityQuerySortableByProperty<Entity>) -> [EntityQuerySortableByProperty<Entity>] { [option] }
    public static func buildBlock(_ components: [EntityQuerySortableByProperty<Entity>]...) -> [EntityQuerySortableByProperty<Entity>] { components.flatMap { $0 } }
}

/// The properties a query's results can sort by.
public struct EntityQuerySortingOptions<Entity: AppEntity>: @unchecked Sendable {
    public let options: [EntityQuerySortableByProperty<Entity>]

    public init() { options = [] }
    public init(@EntityQuerySortingOptionsBuilder<Entity> content: () -> [EntityQuerySortableByProperty<Entity>]) { options = content() }

    /// The option for `keyPath`, if the results can sort by it.
    public subscript(_ keyPath: PartialKeyPath<Entity>) -> EntityQuerySortableByProperty<Entity>? {
        options.first { $0.keyPath == keyPath }
    }
}

// MARK: - The query

/// A query that finds entities by comparing their properties, for Shortcuts' Find action.
public protocol EntityPropertyQuery: EntityQuery {
    associatedtype ComparatorMappingType
    /// The properties the query filters by.
    static var properties: EntityQueryProperties<Self.Entity, Self.ComparatorMappingType> { get }
    /// The properties its results sort by.
    static var sortingOptions: EntityQuerySortingOptions<Self.Entity> { get }
    /// What the Find action says it does.
    static var findIntentDescription: IntentDescription? { get }
    /// The entities that match `comparators`, combined by `mode`, sorted and limited.
    func entities(matching comparators: [Self.ComparatorMappingType], mode: EntityQueryComparatorMode,
                  sortedBy: [EntityQuerySort<Self.Entity>], limit: Int?) async throws -> Self.Result
}

extension EntityPropertyQuery {
    public typealias QueryProperties = EntityQueryProperties<Self.Entity, Self.ComparatorMappingType>
    public typealias Property<PropertyType: AnyIntentValue> = EntityQueryProperty<Self.Entity, PropertyType, Self.ComparatorMappingType>
    public typealias SortingOptions = EntityQuerySortingOptions<Self.Entity>
    public typealias SortableBy = EntityQuerySortableByProperty<Self.Entity>
    public typealias Sort = EntityQuerySort<Self.Entity>
    public typealias ComparatorMode = EntityQueryComparatorMode

    public static var sortingOptions: EntityQuerySortingOptions<Self.Entity> { EntityQuerySortingOptions() }
    public static var findIntentDescription: IntentDescription? { nil }
}

// MARK: - Unique entities

/// An entity an app has exactly one of, like its settings.
public protocol UniqueAppEntity: AppEntity where Self.DefaultQuery: UniqueAppEntityQuery {}

extension UniqueAppEntity {
    /// The one entity's identifier: its type's.
    public var id: String { Self.persistentIdentifier }
    /// The one entity shows as its type's name.
    public var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: Self.typeDisplayRepresentation.name) }
}

/// The query of a unique entity: it finds the one entity.
public protocol UniqueAppEntityQuery: EntityQuery where Self.Result == [Self.Entity] {
    typealias Unique = Self.Entity
    /// The app's one entity.
    func uniqueEntity() async throws -> Self.Entity
}

extension UniqueAppEntityQuery {
    public func allEntities() async throws -> [Self.Entity] { [try await uniqueEntity()] }
    public func entities(for identifiers: [Self.Entity.ID]) async throws -> [Self.Entity] {
        let entity = try await uniqueEntity()
        return identifiers.contains(entity.id) ? [entity] : []
    }
    public func suggestedEntities() async throws -> [Self.Entity] { try await allEntities() }
}

/// A unique entity's query from a closure that makes it:
/// `static let defaultQuery = UniqueAppEntityProvider { Settings() }`.
public struct UniqueAppEntityProvider<Entity: UniqueAppEntity>: UniqueAppEntityQuery, @unchecked Sendable {
    public typealias Result = [Entity]
    public typealias DefaultValue = Entity
    private let provider: (() async throws -> Entity)?

    public init() { provider = nil }
    public init(_ provider: @escaping () async throws -> Entity) { self.provider = provider }

    public func uniqueEntity() async throws -> Entity {
        guard let provider else { throw AppIntentError.Unrecoverable.entityNotFound }
        return try await provider()
    }
}

// MARK: - Transient entities

/// An entity an intent makes and returns, which nothing looks up again.
public protocol TransientAppEntity: AppEntity {
    init()
}

extension TransientAppEntity {
    /// A transient entity's identifier: its type's, since nothing finds one by it.
    public var id: String { Self.persistentIdentifier }
    /// A query that finds nothing, since a transient entity is never looked up.
    public static var defaultQuery: _TransientAppEntityQuery<Self> { _TransientAppEntityQuery() }
}

/// The query of a transient entity: it finds nothing.
public struct _TransientAppEntityQuery<Entity: AppEntity>: EntityQuery {
    public init() {}
    public func entities(for identifiers: [Entity.ID]) async throws -> [Entity] { [] }
}

// MARK: - Indexed and file entities

/// An entity the app indexes in Spotlight, with the attributes it's found by.
public protocol IndexedEntity: AppEntity {
    /// The entity's Spotlight attributes.
    var attributeSet: CSSearchableItemAttributeSet { get }
    /// Whether the entity stays out of Spotlight's results.
    static var hideInSpotlight: Bool { get }
}

extension IndexedEntity {
    /// The attributes Spotlight would show: the entity's title and subtitle.
    public var defaultAttributeSet: CSSearchableItemAttributeSet {
        let set = CSSearchableItemAttributeSet(itemContentType: "public.item")
        set.displayName = displayRepresentation.title.key
        set.title = set.displayName
        set.contentDescription = displayRepresentation.subtitle?.key
        return set
    }
    public var attributeSet: CSSearchableItemAttributeSet { defaultAttributeSet }
    public static var hideInSpotlight: Bool { false }
}

/// An entity that is a file: its identifier names the file, or a draft not yet saved.
public protocol FileEntity: AppEntity where Self.ID == FileEntityIdentifier {
    /// The types of file it can be.
    static var supportedContentTypes: [UTType] { get }
}

/// A file entity's identifier: a file's address, or a draft's identifier.
public struct FileEntityIdentifier: Hashable, Codable, Sendable, EntityIdentifierConvertible {
    /// The file's address, for a saved file.
    public let fileURL: URL?
    /// The draft's identifier, for a file not yet saved.
    public let draftIdentifier: UUID?

    /// Whether it names a draft.
    public var isDraft: Bool { draftIdentifier != nil }

    public static func file(url: URL) -> FileEntityIdentifier { FileEntityIdentifier(fileURL: url, draftIdentifier: nil) }
    public static func draft(identifier: UUID) -> FileEntityIdentifier { FileEntityIdentifier(fileURL: nil, draftIdentifier: identifier) }

    public var entityIdentifierString: String { draftIdentifier.map { "draft:" + $0.uuidString } ?? fileURL?.absoluteString ?? "" }

    public static func entityIdentifier(for entityIdentifierString: String) -> FileEntityIdentifier? {
        if entityIdentifierString.hasPrefix("draft:") {
            return UUID(uuidString: String(entityIdentifierString.dropFirst(6))).map(draft(identifier:))
        }
        return URL(string: entityIdentifierString).map(file(url:))
    }
}

// MARK: - Identifiers, annotations and value queries

/// An entity's type and identifier together, so anything can point at one entity.
public struct EntityIdentifier: Hashable, Sendable, CustomStringConvertible, _IntentValue {
    /// The entity type's persistent identifier.
    public let entityType: String
    /// The entity's identifier.
    public let identifier: String

    /// The most characters an identifier keeps.
    public static var valueMaximumLength: Int { 4096 }

    public init<Entity: AppEntity>(for entityType: Entity.Type, identifier: Entity.ID) {
        self.entityType = Entity.persistentIdentifier
        self.identifier = identifier.entityIdentifierString
    }

    public init<Entity: AppEntity>(for entity: Entity) {
        self.init(for: Entity.self, identifier: entity.id)
    }

    /// The entity an activity points at, from the activity's identifier.
    public init?(activityIdentifier: String) {
        guard let colon = activityIdentifier.firstIndex(of: ":") else { return nil }
        entityType = String(activityIdentifier[..<colon])
        identifier = String(activityIdentifier[activityIdentifier.index(after: colon)...])
    }

    public var description: String { entityType + ":" + identifier }
}

/// Something that can point at an entity, like an activity or a view.
public protocol AppEntityAnnotatable: AnyObject {
    var appEntityIdentifier: EntityIdentifier? { get set }
}

/// A query that turns an input into intent values, like the entities a visual search matches.
public protocol IntentValueQuery: _SupportsAppDependencies {
    associatedtype Input
    associatedtype Result
    init()
    func values(for input: Self.Input) async throws -> Self.Result
}

// MARK: - Search criteria

/// What an in-app search intent searches for.
public protocol SearchCriteria: Sendable {
    associatedtype SearchScopes
}

/// The kinds of thing a string search can be limited to.
public enum StringSearchScope: String, AppEnum, CaseIterable, Sendable {
    case general
    case movies
    case tv
    case freeformVideo

    public static var typeDisplayRepresentation: TypeDisplayRepresentation { "Search Scope" }
    public static var caseDisplayRepresentations: [StringSearchScope: DisplayRepresentation] {
        [.general: "General", .movies: "Movies", .tv: "TV", .freeformVideo: "Videos"]
    }
}

/// A search for a string.
public struct StringSearchCriteria: SearchCriteria, Hashable, _IntentValue {
    public typealias SearchScopes = StringSearchScope
    /// The string searched for.
    public let term: String
    public init(term: String) { self.term = term }
}

// MARK: - Entity property options

/// How an entity property is read.
public struct EntityPropertyModifiers: OptionSet, Hashable, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    /// The property can't be set from Shortcuts.
    public static let readOnly = EntityPropertyModifiers(rawValue: 1 << 0)
    /// The property is read asynchronously.
    public static let async = EntityPropertyModifiers(rawValue: 1 << 1)
}
