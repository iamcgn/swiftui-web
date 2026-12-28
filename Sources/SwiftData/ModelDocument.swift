// Document-based SwiftData apps (`DocumentGroup(editing:contentType:)`): each document is a model
// container of its own. A new document starts empty (`prepareDocument` fills it); opening a file
// reads its models into the document's container; saving writes them out as the store's JSON.
import WebFoundation
import SwiftUIWebCore

/// A document type that uses SwiftData to manage its storage.
public struct ModelDocument {}

/// A model document window's state: the document's container and where it came from.
@MainActor
public final class _ModelDocumentState: _AnyDocumentState, Hashable {
    nonisolated public static func == (lhs: _ModelDocumentState, rhs: _ModelDocumentState) -> Bool { lhs === rhs }
    nonisolated public func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }

    public let container: ModelContainer
    let contentType: UTType
    public var url: URL?
    public var fileName: String?

    init(container: ModelContainer, contentType: UTType, url: URL?, fileName: String?) {
        self.container = container
        self.contentType = contentType
        self.url = url
        self.fileName = fileName
    }

    nonisolated(unsafe) private static var opened = 0
    /// A container of its own for a document, in memory: the file is its storage.
    static func makeContainer(schema: Schema) -> ModelContainer {
        opened += 1
        // An in-memory store reads nothing, so opening it does not fail.
        let store = try! _ModelStore(name: "document-\(opened)", schema: schema, inMemory: true)
        return ModelContainer(schema: schema, store: store)
    }

    /// The models' bytes for saving (unsaved changes saved first), the content type and a name.
    public func serialized() throws -> (data: Data, type: UTType, name: String)? {
        try container.mainContext.save()
        let store = container.store
        let json = _StoreCodec.encode(rows: store.allRows, counters: store.allCounters, version: container.schema.version.description)
        let name = url?.lastPathComponent ?? fileName ?? "Untitled.\(contentType.preferredFilenameExtension ?? "store")"
        return (Data(json.utf8), contentType, name)
    }

    public var fileURL: URL? { url }
    public func setFileURL(_ url: URL?) { self.url = url }
    public var windowValue: AnyHashable { AnyHashable(self) }
}

extension DocumentGroup where Document == ModelDocument {
    /// A document group whose documents keep models of a type.
    public init(editing modelType: any PersistentModel.Type, contentType: UTType, @ViewBuilder editor: @escaping () -> Content,
                prepareDocument: @escaping @MainActor (ModelContext) -> Void = { _ in }) {
        self.init(editing: Schema([modelType]), migrationPlan: nil, contentType: contentType, editor: editor, prepareDocument: prepareDocument)
    }

    /// A document group whose documents keep models of several types.
    public init(editing modelTypes: [any PersistentModel.Type], contentType: UTType, @ViewBuilder editor: @escaping () -> Content,
                prepareDocument: @escaping @MainActor (ModelContext) -> Void = { _ in }) {
        self.init(editing: Schema(modelTypes), migrationPlan: nil, contentType: contentType, editor: editor, prepareDocument: prepareDocument)
    }

    /// A document group whose documents keep a schema's models.
    public init(editing schema: Schema, migrationPlan: (any SchemaMigrationPlan.Type)?, contentType: UTType, @ViewBuilder editor: @escaping () -> Content,
                prepareDocument: @escaping @MainActor (ModelContext) -> Void = { _ in }) {
        self.init(_descriptor: Self.modelDescriptor(schema: schema, migrationPlan: migrationPlan, contentType: contentType, isEditable: true,
                                                    prepare: prepareDocument, content: editor))
    }

    /// A document group whose documents keep the models of a migration plan's last schema; a file
    /// an earlier schema wrote goes through the plan's stages when it opens.
    public init(editing contentType: UTType, migrationPlan: any SchemaMigrationPlan.Type, @ViewBuilder editor: @escaping () -> Content,
                prepareDocument: @escaping @MainActor (ModelContext) -> Void = { _ in }) {
        self.init(editing: Self.lastSchema(of: migrationPlan), migrationPlan: migrationPlan, contentType: contentType, editor: editor,
                  prepareDocument: prepareDocument)
    }

    /// A document group that views documents keeping models of a type.
    public init(viewing modelType: any PersistentModel.Type, contentType: UTType, @ViewBuilder viewer: @escaping () -> Content) {
        self.init(viewing: Schema([modelType]), contentType: contentType, viewer: viewer)
    }

    /// A document group that views documents keeping models of several types.
    public init(viewing modelTypes: [any PersistentModel.Type], contentType: UTType, @ViewBuilder viewer: @escaping () -> Content) {
        self.init(viewing: Schema(modelTypes), contentType: contentType, viewer: viewer)
    }

    /// A document group that views documents keeping a schema's models.
    public init(viewing schema: Schema, contentType: UTType, @ViewBuilder viewer: @escaping () -> Content) {
        self.init(_descriptor: Self.modelDescriptor(schema: schema, migrationPlan: nil, contentType: contentType, isEditable: false, prepare: nil,
                                                    content: viewer))
    }

    /// A document group that views documents keeping the models of a migration plan's last
    /// schema; a file an earlier schema wrote goes through the plan's stages when it opens.
    public init(viewing contentType: UTType, migrationPlan: any SchemaMigrationPlan.Type, @ViewBuilder viewer: @escaping () -> Content) {
        self.init(_descriptor: Self.modelDescriptor(schema: Self.lastSchema(of: migrationPlan), migrationPlan: migrationPlan,
                                                    contentType: contentType, isEditable: false, prepare: nil, content: viewer))
    }

    /// The plan's last versioned schema, which Apple's migration-plan document groups use.
    private static func lastSchema(of plan: any SchemaMigrationPlan.Type) -> Schema {
        guard let last = plan.schemas.last else { fatalError("DocumentGroup: \(plan) lists no versioned schemas") }
        return Schema(versionedSchema: last)
    }

    private static func modelDescriptor(schema: Schema, migrationPlan: (any SchemaMigrationPlan.Type)?, contentType: UTType, isEditable: Bool,
                                        prepare: (@MainActor (ModelContext) -> Void)?, content: @escaping () -> Content) -> _WindowDescriptor {
        let makeNew: @MainActor () -> _ModelDocumentState = {
            let container = _ModelDocumentState.makeContainer(schema: schema)
            prepare?(container.mainContext)
            try? container.mainContext.save()
            return _ModelDocumentState(container: container, contentType: contentType, url: nil, fileName: nil)
        }
        let make: @MainActor (_WindowValueBox?) -> AnyView = { box in
            let state: _ModelDocumentState?
            if let existing = box?.value as? _ModelDocumentState {
                state = existing
            } else {
                state = isEditable ? makeNew() : nil
                if let state { box?.value = state }
            }
            guard let state else { return AnyView(Text("No Document").foregroundStyle(.secondary)) }
            return AnyView(content()
                .modelContainer(state.container)
                .environment(\.documentConfiguration, DocumentConfiguration(fileURL: state.url, isEditable: isEditable)))
        }
        var descriptor = _WindowDescriptor(kind: .windowGroup, id: "document", title: nil, valueType: nil, make: make)
        let read: @MainActor (Data, UTType, URL?, String?) throws -> any _AnyDocumentState = { data, type, url, name in
            guard let stored = _StoreCodec.decode(String(decoding: data, as: UTF8.self), store: "document") else {
                throw SwiftDataError.corruptStore(name ?? url?.lastPathComponent ?? "document")
            }
            let container = _ModelDocumentState.makeContainer(schema: schema)
            container.store.adopt(rows: stored.rows, counters: stored.counters)
            // A file an earlier schema wrote: the plan's stages bring it up to this one, or it
            // fails to open, as a container's store does.
            if stored.version != schema.version.description {
                guard let migrationPlan else {
                    throw SwiftDataError.incompatibleSchema(name ?? url?.lastPathComponent ?? "document", stored: stored.version,
                                                            expected: schema.version.description)
                }
                try container.store.migrate(from: stored.version, plan: migrationPlan)
                try container.runDidMigrate()
            }
            return _ModelDocumentState(container: container, contentType: contentType, url: url, fileName: name)
        }
        var newDocument: (@MainActor () -> any _AnyDocumentState)?
        if isEditable { newDocument = { makeNew() } }
        descriptor.documentType = _DocumentTypeBox(readableTypes: [contentType], makeNew: newDocument, read: read)
        return descriptor
    }
}
