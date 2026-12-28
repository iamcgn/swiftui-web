// Document-based SwiftData apps: `DocumentGroup(editing:contentType:)` gives each document a
// model container of its own, prepared by `prepareDocument` when new.
//
// What the tests prove: a new document's editor sees the models prepareDocument inserted and
// those it inserts itself; saving writes the document's models out and opening that file reads
// them into a new window's container; a viewing group makes no new documents. Apple's
// migration-plan forms (`DocumentGroup(editing:migrationPlan:)`, `(viewing:migrationPlan:)`)
// use the plan's last schema, and a file an earlier schema wrote opens through its stages (#1231).
import Testing
import SwiftUI
import SwiftData
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Model final class DocNote {
    var text: String
    init(text: String) { self.text = text }
}

private struct NoteList: View {
    @Query(sort: \DocNote.text) private var notes: [DocNote]
    @Environment(\.modelContext) private var context
    var body: some View {
        VStack {
            ForEach(notes) { note in Text(note.text) }
            Button("Add") { context.insert(DocNote(text: "second")) }
        }
    }
}

private struct Notebook: App {
    var body: some Scene {
        DocumentGroup(editing: DocNote.self, contentType: .json, editor: { NoteList() },
                      prepareDocument: { context in context.insert(DocNote(text: "first")) })
    }
}

private struct NoteViewer: App {
    var body: some Scene {
        DocumentGroup(viewing: DocNote.self, contentType: .json) { NoteList() }
    }
}

enum DocNotesV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }
    static var models: [any PersistentModel.Type] { [DocNote.self] }
}

enum DocNotesV2: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(2, 0, 0) }
    static var models: [any PersistentModel.Type] { [DocNote.self] }
}

enum DocNotesPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [DocNotesV1.self, DocNotesV2.self] }
    static var stages: [MigrationStage] { [.lightweight(fromVersion: DocNotesV1.self, toVersion: DocNotesV2.self)] }
}

private struct PlannedNotebook: App {
    var body: some Scene {
        DocumentGroup(editing: .json, migrationPlan: DocNotesPlan.self) { NoteList() }
    }
}

private struct PlannedViewer: App {
    var body: some Scene {
        DocumentGroup(viewing: .json, migrationPlan: DocNotesPlan.self) { NoteList() }
    }
}

@Suite @MainActor struct SwiftDataDocumentTests {
    private func relayout(_ r: Runtime) {
        for _ in 0..<3 { r.layout(in: CGSize(width: 600, height: 400)) }
    }

    private func element(_ r: Runtime, _ label: String) -> SemanticsNode? { r.semanticsTree().first { $0.label == label } }

    @Test func documentsKeepTheirOwnModels() throws {
        let r = Runtime()
        r.installWindows(Notebook._windows())
        r.mount(Notebook._rootView())
        relayout(r)
        #expect(element(r, "first") != nil)
        let add = try #require(element(r, "Add"))
        r.activate(semanticsIdentifier: add.identifier)
        relayout(r)
        #expect(element(r, "second") != nil)
        let state = try #require(r.frontmostDocument as? _ModelDocumentState)
        #expect(try state.container.mainContext.fetch(FetchDescriptor<DocNote>()).count == 2)

        var saved: (Data, String)?
        r.documentSaveHandler = { data, name, _, _ in saved = (data, name); return nil }
        #expect(r.saveDocument())
        let bytes = try #require(saved?.0)
        #expect(String(decoding: bytes, as: UTF8.self).contains("second"))

        r.documentOpenHandler = { types, completion in #expect(types == [.json]); completion(bytes, "notes.json", nil) }
        #expect(r.openDocument())
        relayout(r)
        let opened = try #require(r.frontmostDocument as? _ModelDocumentState)
        #expect(opened !== state)
        let texts = try opened.container.mainContext.fetch(FetchDescriptor<DocNote>()).map(\.text).sorted()
        #expect(texts == ["first", "second"])
    }

    @Test func migrationPlanGroupsOpenOlderFilesThroughThePlan() throws {
        // A file the version 1 group (Schema([DocNote]), 1.0.0) wrote.
        let first = Runtime()
        first.installWindows(Notebook._windows())
        first.mount(Notebook._rootView())
        relayout(first)
        var saved: Data?
        first.documentSaveHandler = { data, _, _, _ in saved = data; return nil }
        #expect(first.saveDocument())
        let bytes = try #require(saved)

        let r = Runtime()
        r.installWindows(PlannedNotebook._windows())
        r.mount(PlannedNotebook._rootView())
        relayout(r)
        let new = try #require(r.frontmostDocument as? _ModelDocumentState)
        #expect(new.container.schema.version == Schema.Version(2, 0, 0))
        r.documentOpenHandler = { _, completion in completion(bytes, "old.json", nil) }
        #expect(r.openDocument())
        relayout(r)
        let opened = try #require(r.frontmostDocument as? _ModelDocumentState)
        #expect(opened !== new)
        #expect(try opened.container.mainContext.fetch(FetchDescriptor<DocNote>()).map(\.text) == ["first"])
        #expect(element(r, "first") != nil)

        // The viewing form reads the same file, and makes no new documents.
        let viewer = Runtime()
        viewer.installWindows(PlannedViewer._windows())
        viewer.mount(PlannedViewer._rootView())
        relayout(viewer)
        #expect(!viewer.newDocument())
        viewer.documentOpenHandler = { _, completion in completion(bytes, "old.json", nil) }
        #expect(viewer.openDocument())
        relayout(viewer)
        let viewed = try #require(viewer.frontmostDocument as? _ModelDocumentState)
        #expect(try viewed.container.mainContext.fetch(FetchDescriptor<DocNote>()).map(\.text) == ["first"])
    }

    @Test func viewingGroupsMakeNoNewDocuments() {
        let r = Runtime()
        r.installWindows(NoteViewer._windows())
        r.mount(NoteViewer._rootView())
        relayout(r)
        #expect(!r.newDocument())
        #expect(element(r, "No Document") != nil)
    }
}
#endif
