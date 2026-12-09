// The wasm stand-ins for Foundation objects that packages importing only Foundation reach for:
// attributed strings (ATProtoKit, SwiftyFORM), file handles and NSLog (SwiftyBeaver's file
// destination).
#if os(WASI)
import Testing
import WebFoundation

@Suite(.serialized) struct WasmFoundationObjectsTests {
    @Test func mutableStringEditsTheAttributedString() {
        let bold = NSAttributedString.Key("Bold")
        let text = NSMutableAttributedString(string: "hello world", attributes: [bold: true])
        text.mutableString.insert("big ", at: 6)
        #expect(text.string == "hello big world")
        #expect(text.attribute(bold, at: 7, effectiveRange: nil) as? Bool == true)
        let characters = text.mutableString
        characters.append("!")
        characters.deleteCharacters(in: NSRange(location: 0, length: 6))
        #expect(text.string == "big world!" && characters.string == "big world!")
    }

    /// A proxy kept while the owner is edited directly sees the owner's characters as they are
    /// now: its length, its text and where its append lands (#637).
    @Test func aRetainedMutableStringFollowsTheOwnersEdits() {
        let owner = NSMutableAttributedString(string: "hello")
        let proxy = owner.mutableString
        owner.replaceCharacters(in: NSRange(location: 5, length: 0), with: " world")
        #expect(proxy.length == 11 && proxy.string == "hello world")
        proxy.append("!")
        #expect(owner.string == "hello world!")
        owner.replaceCharacters(in: NSRange(location: 0, length: 5), with: "hi")
        proxy.insert(">", at: proxy.length)
        #expect(owner.string == "hi world!>" && proxy.character(at: 0) == UInt16(UInt8(ascii: "h")))
    }

    @Test func attributedStringsEditAndCompare() {
        let bold = NSAttributedString.Key("Bold")
        let text = NSMutableAttributedString(string: "hello world")
        text.beginEditing()
        text.addAttribute(bold, value: true, range: NSRange(location: 0, length: 5))
        text.insert(NSAttributedString(string: ">> "), at: 0)
        text.endEditing()
        #expect(text.string == ">> hello world")
        var range = NSRange(location: 0, length: 0)
        let boldValue = text.attribute(bold, at: 4, effectiveRange: &range) as? Bool
        #expect(boldValue == true && range == NSRange(location: 3, length: 5))
        #expect(text.attribute(bold, at: 0, effectiveRange: nil) == nil)

        text.replaceCharacters(in: NSRange(location: 9, length: 5), with: NSAttributedString(string: "there", attributes: [bold: true]))
        text.deleteCharacters(in: NSRange(location: 0, length: 3))
        #expect(text.string == "hello there")

        let copy = text.mutableCopy() as! NSMutableAttributedString
        #expect(copy == text && copy !== text)
        copy.removeAttribute(bold, range: NSRange(location: 0, length: copy.length))
        #expect(copy != text && copy == NSAttributedString(string: "hello there"))

        var longest = NSRange(location: 0, length: 0)
        _ = text.attributes(at: 1, longestEffectiveRange: &longest, in: NSRange(location: 1, length: 3))
        #expect(longest == NSRange(location: 1, length: 3))
    }

    @Test func fileHandlesAppendSeekAndTruncate() throws {
        let url = URL(fileURLWithPath: "/tmp/handle-test.log")
        try Data("one\n".utf8).write(to: url)
        #expect(FileHandle(forReadingAtPath: "/tmp/missing.log") == nil)
        #expect(throws: (any Error).self) { try FileHandle(forWritingTo: URL(fileURLWithPath: "/tmp/missing.log")) }

        let writer = try FileHandle(forWritingTo: url)
        #expect(try writer.seekToEnd() == 4)
        writer.write(Data("two\n".utf8))
        try writer.write(contentsOf: Array("three\n".utf8))
        try writer.synchronize()
        try writer.close()
        #expect(try Data(contentsOf: url) == Data("one\ntwo\nthree\n".utf8))

        let reader = try #require(FileHandle(forReadingAtPath: url.path))
        #expect(reader.readData(ofLength: 4) == Data("one\n".utf8) && reader.offsetInFile == 4)
        reader.seek(toFileOffset: 8)
        #expect(try reader.readToEnd() == Data("three\n".utf8))
        #expect(try reader.read(upToCount: 1) == nil)

        let updater = try FileHandle(forUpdating: url)
        try updater.truncate(atOffset: 3)
        #expect(try Data(contentsOf: url) == Data("one".utf8))
        try FileManager.default.removeItem(at: url)
    }

    @Test func fileHandleBytesAndLines() async throws {
        let url = URL(fileURLWithPath: "/tmp/lines-test.txt")
        try Data("a\r\nbb\nccc".utf8).write(to: url)
        let handle = try FileHandle(forReadingFrom: url)
        var lines: [String] = []
        for try await line in handle.bytes.lines { lines.append(line) }
        #expect(lines == ["a", "bb", "ccc"])
        try FileManager.default.removeItem(at: url)
    }

    @Test func logFormatFillsSpecifiers() {
        #expect(_logFormat("%@ has %d items (%.1f%%)", ["cart", 3, 42.5]) == "cart has 3 items (42.5%)")
        #expect(FileHandle.standardError.fileDescriptor == 2 && FileHandle(fileDescriptor: 1).fileDescriptor == 1)
    }

    @Test func streamsReadAndWrite() throws {
        let input = InputStream(data: Data("abcdef".utf8))
        var bytes = [UInt8](repeating: 0, count: 4)
        let unopened = input.read(&bytes, maxLength: 1)
        #expect(unopened == -1)
        input.open()
        #expect(input.hasBytesAvailable && input.streamStatus == .open)
        let first = input.read(&bytes, maxLength: 4)
        #expect(first == 4 && bytes == Array("abcd".utf8))
        let second = input.read(&bytes, maxLength: 4)
        #expect(second == 2 && Array(bytes[0..<2]) == Array("ef".utf8))
        #expect(!input.hasBytesAvailable && input.streamStatus == .atEnd)
        input.close()
        #expect(InputStream(fileAtPath: "/tmp/missing-stream") == nil)

        let memory = OutputStream.toMemory()
        memory.open()
        let payload = Array("hello".utf8)
        #expect(memory.write(payload, maxLength: payload.count) == 5)
        #expect(memory.property(forKey: .dataWrittenToMemoryStreamKey) as? Data == Data("hello".utf8))

        let url = URL(fileURLWithPath: "/tmp/stream-out.txt")
        try Data("a".utf8).write(to: url)
        let file = try #require(OutputStream(url: url, append: true))
        file.open()
        _ = file.write(payload, maxLength: 2)
        file.close()
        #expect(try Data(contentsOf: url) == Data("ahe".utf8))
        try FileManager.default.removeItem(at: url)
    }

    /// Errors and streams are `Hashable` as `NSObject`s are, so values holding them can be
    /// (composable-core-location's `LocationManager.Error`, Apollo's multipart body parts).
    @Test func errorsAndStreamsAreHashable() {
        struct Part: Hashable { let error: NSError; let stream: InputStream }
        let stream = InputStream(data: Data())
        let part = Part(error: NSError(domain: "d", code: 1), stream: stream)
        #expect(part == Part(error: NSError(domain: "d", code: 1), stream: stream))
        #expect(part != Part(error: NSError(domain: "d", code: 2), stream: stream))
        #expect(part != Part(error: NSError(domain: "d", code: 1), stream: InputStream(data: Data())))
        #expect(Set([part, Part(error: NSError(domain: "d", code: 1), stream: stream)]).count == 1)
    }

    @Test func propertyListReadsFromAStream() throws {
        let table = try PropertyListSerialization.data(fromPropertyList: ["amp": "&", "lt": "<"], format: .binary, options: 0)
        let stream = InputStream(data: table)
        stream.open()
        var format = PropertyListSerialization.PropertyListFormat.xml
        let read = try PropertyListSerialization.propertyList(with: stream, options: [], format: &format) as? [String: String]
        #expect(read == ["amp": "&", "lt": "<"] && format == .binary)
    }

    /// A substring's bytes are this module's `Data` with nothing to pick the type (Apollo hands
    /// `dataString.prefix(upTo: index).data(using: .utf8)` to a `Data` parameter).
    @Test func substringBytesAreThisModulesData() {
        let text = "head--tail"
        let head = text.prefix(4).data(using: .utf8)
        let tail = text.suffix(4).data(using: .ascii, allowLossyConversion: true)
        let both: [Data?] = [head, tail]
        #expect(both.map { $0.map { Array($0) } } == [Array("head".utf8), Array("tail".utf8)])
        #expect("héllo".prefix(3).data(using: .ascii) == nil)
    }

    @Test func aTaskMadeWithInitHasNothingToSend() {
        let task = URLSessionTask()
        #expect(task.originalRequest == nil && task.taskIdentifier == 0 && task.state == .suspended)
        task.resume()
        #expect(task.state == .running && task.response == nil)
    }

    /// Alamofire keeps a request's metrics and skips a report it already holds
    /// (`metrics.last != metrics`): metrics are equal only to themselves, as NSObjects are.
    @Test func taskMetricsAreEqualOnlyToThemselves() {
        let first = URLSessionTaskMetrics()
        let second = URLSessionTaskMetrics()
        let reports: [URLSessionTaskMetrics] = [first]
        #expect(reports.last == first && reports.last != second && Set([first, first, second]).count == 2)
        #expect(URLSessionTaskTransactionMetrics() != URLSessionTaskTransactionMetrics())
    }
}
#endif
