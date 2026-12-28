// Document-based SwiftData apps: `DocumentGroup(editing:contentType:)` gives each document a
// model container of its own, prepared by `prepareDocument` when new.
//
// What the tests prove: a new document's editor sees the models prepareDocument inserted and
// those it inserts itself; saving writes the document's models out and opening that file reads
// them into a new window's container; a viewing group makes no new documents.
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
