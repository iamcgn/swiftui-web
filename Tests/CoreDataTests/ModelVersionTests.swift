// A model with versions, and a mapping model between two of them: Tests/CoreDataTests/
// Shelves.xcdatamodeld holds "Shelves" (Volume with `cover` and `pages`) and the current
// "Shelves 2" (Volume with `coverURL`, `pageCount` and `location`), and
// Shelves1toShelves2.xcmappingmodel maps the first to the second with a key path expression
// (`pageCount` from `pages`), a constant (`location`), and a policy class that turns the cover
// string into a URL, as EhPanda's version 5 to 6 mapping does.
//
// What the tests prove: each version loads from its compiled model's URL (`Model.momd/Model 2.mom`
// or `.omo`) with its own entities; a store records the version hashes of the model that wrote
// it, and only that version is compatible with its metadata (so an app that checks its store's
// version at launch finds the current one, and migrates nothing); the build plugin's mapping
// model is found for its two versions (by their hashes) and by its compiled URL, and migrating
// with it runs its expressions and its policy. Ledger.xcdatamodeld's versions differ only in Version Hash
// Modifiers, and those alone make the versions' hashes differ (#740).
import Testing
import SwiftUI
import SwiftUIWebCore
@testable import WebCoreData

/// The mapping's policy: Core Data's copy, then the cover string as a URL.
final class VolumeMigrationPolicy: NSEntityMigrationPolicy, @unchecked Sendable {
    override func createDestinationInstances(forSource sInstance: NSManagedObject, in mapping: NSEntityMapping,
                                             manager: NSMigrationManager) throws {
        try super.createDestinationInstances(forSource: sInstance, in: mapping, manager: manager)
        guard let destination = manager.destinationInstances(forEntityMappingName: mapping.name, sourceInstances: [sInstance]).first else { return }
        let cover = sInstance.value(forKey: "cover") as? String
        destination.setValue(cover.flatMap { URL(string: $0) }, forKey: "coverURL")
    }
}

@MainActor
@Suite(.serialized)
struct ModelVersionTests {
    init() {
        _CDStoreData._usesHost = false
    }

    private let bundle = URL(fileURLWithPath: "/app/Shelves.momd")

    private func version(_ file: String) throws -> NSManagedObjectModel {
        try #require(NSManagedObjectModel(contentsOf: bundle.appendingPathComponent(file)))
    }

    /// A store at a new name, opened with the model, holding one volume.
    private func store(with model: NSManagedObjectModel, cover: String) throws -> URL {
        let url = URL(fileURLWithPath: "/app/Shelves-\(UUID().uuidString).sqlite")
        let coordinator = NSPersistentStoreCoordinator(managedObjectModel: model)
        try coordinator.addPersistentStore(ofType: NSSQLiteStoreType, configurationName: nil, at: url)
        let context = NSManagedObjectContext(concurrencyType: .mainQueueConcurrencyType)
        context.persistentStoreCoordinator = coordinator
        let volume = NSEntityDescription.insertNewObject(forEntityName: "Volume", into: context)
        volume.setValue("Dune", forKey: "title")
        if model.entitiesByName["Volume"]?.attributesByName["cover"] != nil {
            volume.setValue(cover, forKey: "cover")
            volume.setValue(Int32(412), forKey: "pages")
        }
        try context.save()
        return url
    }

    @Test func eachVersionLoadsFromItsCompiledURL() throws {
        let first = try version("Shelves.mom")
        let second = try version("Shelves 2.omo")
        let current = try #require(NSManagedObjectModel(contentsOf: bundle))
        #expect(first.entitiesByName["Volume"]?.attributesByName.keys.sorted() == ["cover", "pages", "title"])
        #expect(second.entitiesByName["Volume"]?.attributesByName.keys.sorted() == ["coverURL", "location", "pageCount", "title"])
        #expect(second.entityVersionHashesByName == current.entityVersionHashesByName)
        #expect(first.entityVersionHashesByName != second.entityVersionHashesByName)
        #expect(first.entitiesByName["Volume"]?.versionHash.count == 32)
        // The current version's objects are the generated class; an earlier version's are plain.
        let generated = try #require(current.entitiesByName["Volume"])
        #expect(generated.managedObjectClass == Volume.self)
        #expect(try #require(first.entitiesByName["Volume"]).managedObjectClass == NSManagedObject.self)
        // An earlier version is no part of the merged model.
        let merged = try #require(NSManagedObjectModel.mergedModel(from: [Bundle.main]))
        #expect(merged.entitiesByName["Volume"]?.attributesByName["coverURL"] != nil)
        #expect(merged.entitiesByName["Volume"]?.attributesByName["cover"] == nil)
        #expect(NSManagedObjectModel(contentsOf: bundle.appendingPathComponent("Shelves 9.mom")) == nil)
    }

    @Test func aStoreIsCompatibleWithTheVersionThatWroteIt() throws {
        let first = try version("Shelves.mom")
        let second = try version("Shelves 2.mom")
        let url = try store(with: first, cover: "https://example.com/dune.jpg")
        let metadata = try NSPersistentStoreCoordinator.metadataForPersistentStore(ofType: NSSQLiteStoreType, at: url)
        #expect((metadata[NSStoreModelVersionHashesKey] as? [String: Data]) == first.entityVersionHashesByName)
        #expect(first.isConfiguration(withName: nil, compatibleWithStoreMetadata: metadata))
        #expect(!second.isConfiguration(withName: nil, compatibleWithStoreMetadata: metadata))
        #expect(NSManagedObjectModel.mergedModel(from: [Bundle.main], forStoreMetadata: metadata) == nil)

        // A store written by the current version: an app that walks its versions from the first
        // (EhPanda's launch check) finds the current one, so it migrates nothing.
        let latest = try store(with: second, cover: "")
        let latestMetadata = try NSPersistentStoreCoordinator.metadataForPersistentStore(ofType: NSSQLiteStoreType, at: latest)
        let compatible = ["Shelves", "Shelves 2"].first { name in
            (try? version(name + ".mom"))?.isConfiguration(withName: nil, compatibleWithStoreMetadata: latestMetadata) == true
        }
        #expect(compatible == "Shelves 2")
        // Metadata that records no hashes (a store written before stores kept them) suits the
        // current version and models without versions, not an earlier version.
        #expect(!first.isConfiguration(withName: nil, compatibleWithStoreMetadata: [:]))
        #expect(second.isConfiguration(withName: nil, compatibleWithStoreMetadata: [:]))
    }

    @Test func theCompiledMappingMigratesWithItsExpressionsAndPolicy() throws {
        let first = try version("Shelves.mom")
        let second = try version("Shelves 2.mom")
        let mapping = try #require(NSMappingModel(from: [Bundle.main], forSourceModel: first, destinationModel: second))
        #expect(mapping.entityMappings.map(\.name) == ["VolumeToVolume"])
        let volumes = try #require(mapping.entityMappingsByName["VolumeToVolume"])
        #expect(volumes.entityMigrationPolicyClassName == "CoreDataTests.VolumeMigrationPolicy")
        #expect(volumes.sourceEntityName == "Volume" && volumes.destinationEntityName == "Volume")
        // The orphaned property mapping in the file belongs to no entity mapping.
        #expect(volumes.attributeMappings?.map(\.name) == ["coverURL", "location", "pageCount", "title"])
        let pageCount = try #require(volumes.attributeMappings?.first { $0.name == "pageCount" }?.valueExpression)
        #expect(pageCount.function == "valueForKeyPath:" && pageCount.operand.variable == "source")
        #expect(NSMappingModel(from: [Bundle.main], forSourceModel: second, destinationModel: first) == nil)
        #expect(NSMappingModel(contentsOf: URL(fileURLWithPath: "/app/Shelves1toShelves2.cdm")) != nil)

        let source = try store(with: first, cover: "https://example.com/dune.jpg")
        let destination = URL(fileURLWithPath: "/app/Shelves-\(UUID().uuidString).sqlite")
        let manager = NSMigrationManager(sourceModel: first, destinationModel: second)
        try manager.migrateStore(from: source, sourceType: NSSQLiteStoreType, options: nil, with: mapping,
                                 toDestinationURL: destination, destinationType: NSSQLiteStoreType, destinationOptions: nil)
        #expect(manager.destinationInstances(forEntityMappingName: "VolumeToVolume", sourceInstances: nil).count == 1)

        let container = NSPersistentContainer(name: "Shelves", managedObjectModel: _SwiftUIWebCoreDataModel_Shelves.model)
        container.persistentStoreDescriptions = [NSPersistentStoreDescription(url: destination)]
        var failure: (any Error)?
        container.loadPersistentStores { _, error in failure = error }
        #expect(failure == nil)
        let migrated = try container.viewContext.fetch(NSFetchRequest<Volume>(entityName: "Volume"))
        #expect(migrated.count == 1)
        let volume = try #require(migrated.first)
        #expect(volume.title == "Dune")
        #expect(volume.pageCount == 412)
        #expect(volume.location == "Shelf A")
        #expect(volume.coverURL == URL(string: "https://example.com/dune.jpg"))
        let metadata = try NSPersistentStoreCoordinator.metadataForPersistentStore(ofType: NSSQLiteStoreType, at: destination)
        #expect(second.isConfiguration(withName: nil, compatibleWithStoreMetadata: metadata))
    }

    /// Ledger.xcdatamodeld's two versions have the same schema; the current one sets a Version
    /// Hash Modifier on the entity and on `amount` (and Renaming IDs), which is how an app asks
    /// for a migration when only the meaning of its data changes.
    @Test func aHashModifierAloneMakesANewVersion() throws {
        let ledger = URL(fileURLWithPath: "/app/Ledger.momd")
        let first = try #require(NSManagedObjectModel(contentsOf: ledger.appendingPathComponent("Ledger.mom")))
        let second = try #require(NSManagedObjectModel(contentsOf: ledger.appendingPathComponent("Ledger 2.mom")))
        let entry = try #require(second.entitiesByName["Entry"])
        #expect(entry.versionHashModifier == "cents")
        #expect(entry.renamingIdentifier == "LedgerEntry")
        #expect(entry.attributesByName["amount"]?.versionHashModifier == "cents")
        #expect(entry.attributesByName["memo"]?.renamingIdentifier == "note")
        #expect(entry.attributesByName["memo"]?.versionHashModifier == nil)
        #expect(first.entitiesByName["Entry"]?.versionHashModifier == nil)
        #expect(first.entitiesByName["Entry"]?.attributesByName.keys.sorted() == entry.attributesByName.keys.sorted())
        #expect(first.entityVersionHashesByName["Entry"] != second.entityVersionHashesByName["Entry"])
        #expect(first.entitiesByName["Entry"]?.attributesByName["amount"]?.versionHash != entry.attributesByName["amount"]?.versionHash)
        #expect(first.entitiesByName["Entry"]?.attributesByName["memo"]?.versionHash == entry.attributesByName["memo"]?.versionHash)

        let url = URL(fileURLWithPath: "/app/Ledger-\(UUID().uuidString).sqlite")
        let coordinator = NSPersistentStoreCoordinator(managedObjectModel: first)
        try coordinator.addPersistentStore(ofType: NSSQLiteStoreType, configurationName: nil, at: url)
        let context = NSManagedObjectContext(concurrencyType: .mainQueueConcurrencyType)
        context.persistentStoreCoordinator = coordinator
        NSEntityDescription.insertNewObject(forEntityName: "Entry", into: context).setValue(Int64(1250), forKey: "amount")
        try context.save()
        let metadata = try NSPersistentStoreCoordinator.metadataForPersistentStore(ofType: NSSQLiteStoreType, at: url)
        #expect(first.isConfiguration(withName: nil, compatibleWithStoreMetadata: metadata))
        #expect(!second.isConfiguration(withName: nil, compatibleWithStoreMetadata: metadata))
    }

    @Test func methodExpressionsReadKeyPathsOfTheirTarget() {
        let expression = NSExpression(forFunction: NSExpression(forVariable: "source"), selectorName: "valueForKeyPath:",
                                      arguments: [NSExpression(forConstantValue: "count")])
        #expect(expression.expressionType == .function)
        #expect(expression.description == "FUNCTION($source, \"valueForKeyPath:\", \"count\")")
        #expect(expression.expressionValue(with: nil, context: ["source": ["count": 3]]) as? Int == 3)
    }
}
