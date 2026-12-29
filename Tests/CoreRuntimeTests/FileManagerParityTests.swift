// The in-memory file store on wasm held to Foundation's file system (#1044 to #1051): the same
// tests run against the real file system natively, so each expectation is Foundation's own.
import Testing
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif

@Suite(.serialized) struct FileManagerParityTests {
    private let fm = FileManager.default

    /// A fresh directory for one test.
    private func scratch(_ name: String) throws -> URL {
        let url = fm.temporaryDirectory.appendingPathComponent("fm-\(name)-\(Int.random(in: 0..<1_000_000_000))", isDirectory: true)
        try fm.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func text(_ url: URL) -> String {
        (try? Data(contentsOf: url)).map { String(decoding: $0, as: UTF8.self) } ?? "missing"
    }

    private func put(_ string: String, _ url: URL) throws { try Data(string.utf8).write(to: url) }

    /// #1044: `.withoutOverwriting` refuses a file already there.
    @Test func writingWithoutOverwritingKeepsTheFile() throws {
        let file = try scratch("nooverwrite").appendingPathComponent("draft.txt")
        try Data("first".utf8).write(to: file, options: .withoutOverwriting)
        #expect(throws: (any Error).self) { try Data("second".utf8).write(to: file, options: .withoutOverwriting) }
        #expect(text(file) == "first")
        try Data("third".utf8).write(to: file)
        #expect(text(file) == "third")
    }

    /// #1045: copying or moving onto a file already there is refused and changes nothing.
    @Test func copyAndMoveRefuseAnOccupiedDestination() throws {
        let dir = try scratch("occupied")
        let source = dir.appendingPathComponent("new.txt"), destination = dir.appendingPathComponent("old.txt")
        try put("new", source)
        try put("old", destination)
        #expect(throws: (any Error).self) { try fm.copyItem(at: source, to: destination) }
        #expect(throws: (any Error).self) { try fm.moveItem(atPath: source.path, toPath: destination.path) }
        #expect(text(source) == "new" && text(destination) == "old")
        try fm.removeItem(at: destination)
        try fm.moveItem(at: source, to: destination)
        #expect(text(source) == "missing" && text(destination) == "new")
    }

    /// #1046: removing a directory removes what is under it.
    @Test func removingADirectoryRemovesItsFiles() throws {
        let dir = try scratch("remove")
        let cache = dir.appendingPathComponent("cache", isDirectory: true)
        let thumbs = cache.appendingPathComponent("thumbs", isDirectory: true)
        try fm.createDirectory(at: thumbs, withIntermediateDirectories: true)
        try put("cached", thumbs.appendingPathComponent("1"))
        try put("keep", dir.appendingPathComponent("keep"))
        try fm.removeItem(at: cache)
        #expect(text(thumbs.appendingPathComponent("1")) == "missing" && text(dir.appendingPathComponent("keep")) == "keep")
        #expect(!fm.fileExists(atPath: thumbs.path) && !fm.fileExists(atPath: cache.path))
        try fm.createDirectory(at: thumbs, withIntermediateDirectories: true)
        #expect(text(thumbs.appendingPathComponent("1")) == "missing")
    }

    /// #1047: a handle open on a file follows it when it is renamed.
    @Test func aHandleFollowsItsFileThroughARename() throws {
        let dir = try scratch("rename")
        let active = dir.appendingPathComponent("active"), rotated = dir.appendingPathComponent("rotated")
        try put("A", active)
        let handle = try FileHandle(forUpdating: active)
        _ = try handle.seekToEnd()
        try fm.moveItem(at: active, to: rotated)
        try put("X", active)
        try handle.write(contentsOf: Data("B".utf8))
        try handle.close()
        #expect(text(active) == "X" && text(rotated) == "AB", "\(text(active)) \(text(rotated))")
    }

    /// #1048: a handle sees what another wrote since it opened.
    @Test func aHandleSeesAnotherHandlesAppend() throws {
        let file = try scratch("append").appendingPathComponent("log")
        try put("A", file)
        let first = try FileHandle(forUpdating: file), second = try FileHandle(forUpdating: file)
        _ = try first.seekToEnd()
        try first.write(contentsOf: Data("B".utf8))
        try first.synchronize()
        #expect(text(file) == "AB")
        #expect(try second.seekToEnd() == 2)
        try second.write(contentsOf: Data("C".utf8))
        try first.close()
        try second.close()
        #expect(text(file) == "ABC")
    }

    /// #1049: a directory copies and moves with what is under it.
    @Test func aDirectoryCopiesAndMovesWithItsTree() throws {
        let dir = try scratch("tree")
        let group = dir.appendingPathComponent("group", isDirectory: true)
        try fm.createDirectory(at: group.appendingPathComponent("notes", isDirectory: true), withIntermediateDirectories: true)
        try put("hello", group.appendingPathComponent("notes/note.txt"))
        let copy = dir.appendingPathComponent("copy", isDirectory: true), moved = dir.appendingPathComponent("moved", isDirectory: true)
        try fm.copyItem(at: group, to: copy)
        #expect(text(copy.appendingPathComponent("notes/note.txt")) == "hello" && text(group.appendingPathComponent("notes/note.txt")) == "hello")
        try fm.moveItem(at: group, to: moved)
        #expect(text(moved.appendingPathComponent("notes/note.txt")) == "hello")
        #expect(text(group.appendingPathComponent("notes/note.txt")) == "missing" && !fm.fileExists(atPath: group.path))
    }

    /// #1050: a directory exists by the plain check too.
    /// #1405: a directory moved into a folder inside itself is refused, and its tree stays.
    @Test func aDirectoryCannotMoveIntoItself() throws {
        let source = try scratch("intoitself").appendingPathComponent("group", isDirectory: true)
        try fm.createDirectory(at: source, withIntermediateDirectories: true)
        let note = source.appendingPathComponent("note.txt")
        try put("kept", note)
        let child = source.appendingPathComponent("child", isDirectory: true)
        #expect(throws: (any Error).self) { try fm.moveItem(at: source, to: child) }
        #expect(text(note) == "kept")
        #expect(!fm.fileExists(atPath: child.path))
        // A sibling whose name starts the same is somewhere else.
        let sibling = source.deletingLastPathComponent().appendingPathComponent("group-moved", isDirectory: true)
        try fm.moveItem(at: source, to: sibling)
        #expect(text(sibling.appendingPathComponent("note.txt")) == "kept")
    }

    @Test func aDirectoryExists() throws {
        let dir = try scratch("exists")
        var isDirectory: ObjCBool = false
        #expect(fm.fileExists(atPath: dir.path))
        #expect(fm.fileExists(atPath: dir.path, isDirectory: &isDirectory) && isDirectory.boolValue)
    }

    /// #1051: without intermediate directories, the parent must exist and the directory must not.
    @Test func creatingADirectoryChecksItsParentAndItself() throws {
        let dir = try scratch("mkdir")
        let child = dir.appendingPathComponent("parent/child", isDirectory: true)
        #expect(throws: (any Error).self) { try fm.createDirectory(at: child, withIntermediateDirectories: false) }
        #expect(!fm.fileExists(atPath: dir.appendingPathComponent("parent").path))
        try fm.createDirectory(at: child, withIntermediateDirectories: true)
        #expect(throws: (any Error).self) { try fm.createDirectory(at: child, withIntermediateDirectories: false) }
        try fm.createDirectory(at: child, withIntermediateDirectories: true)
        var isDirectory: ObjCBool = false
        #expect(fm.fileExists(atPath: child.path, isDirectory: &isDirectory) && isDirectory.boolValue)
    }
}
