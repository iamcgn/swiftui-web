// NSString's searching, comparing, line and path members (WebFoundation's NSStringMethods.swift
// on wasm): what StyledTextKit's trimming, file-name handling and older string code call
// through `as NSString`. The cases are Apple's documented answers and run against Foundation
// on macOS and Linux too, so the wasm forms answer as Apple's do.
import Testing
import WebFoundation
import WebFoundationFormats

@Suite struct NSStringMethodsTests {
    private func ns(_ string: String) -> NSString { NSString(string: string) }

    @Test func searchesAnswerInUTF16Ranges() {
        let text = ns("Hello hello")
        #expect(text.range(of: "hello") == NSRange(location: 6, length: 5))
        #expect(text.range(of: "hello", options: .caseInsensitive) == NSRange(location: 0, length: 5))
        #expect(text.range(of: "hello", options: [.caseInsensitive, .backwards]) == NSRange(location: 6, length: 5))
        #expect(text.range(of: "Hello", options: [], range: NSRange(location: 1, length: 10)).location == NSNotFound)
        #expect(text.range(of: "llo", options: [], range: NSRange(location: 4, length: 7)) == NSRange(location: 8, length: 3))
        #expect(ns("😀 hi").range(of: "hi") == NSRange(location: 3, length: 2))

        let padded = ns("  hello  ")
        #expect(padded.rangeOfCharacter(from: .letters) == NSRange(location: 2, length: 1))
        #expect(padded.rangeOfCharacter(from: .whitespaces, options: .backwards) == NSRange(location: 8, length: 1))
        #expect(padded.rangeOfCharacter(from: .decimalDigits).location == NSNotFound)
        #expect(padded.rangeOfCharacter(from: .letters, options: [], range: NSRange(location: 4, length: 5)) == NSRange(location: 4, length: 1))

        #expect(text.hasPrefix("Hell") && text.hasSuffix("llo") && text.contains("o h") && !text.contains("xyz"))
        #expect(text.localizedCaseInsensitiveContains("HELLO H"))
    }

    /// StyledTextKit's `trimCharactersInSet`: trailing whitespace found backwards until none is left.
    @Test func trimmingFromTheEndAsStyledTextKitDoes() {
        let string = NSMutableAttributedString(string: "title \n ")
        var range = NSString(string: string.string).rangeOfCharacter(from: .whitespacesAndNewlines, options: .backwards)
        while range.length != 0 && NSMaxRange(range) == string.length {
            string.replaceCharacters(in: range, with: "")
            range = NSString(string: string.string).rangeOfCharacter(from: .whitespacesAndNewlines, options: .backwards)
        }
        #expect(string.string == "title")
    }

    @Test func comparisonsPiecesAndCopies() {
        #expect(ns("a").caseInsensitiveCompare("A") == .orderedSame)
        #expect(ns("a").compare("b") == .orderedAscending)
        #expect(ns("File 10").localizedStandardCompare("File 2") == .orderedDescending)
        #expect(ns("abc").compare("ABC", options: .caseInsensitive) == .orderedSame)
        #expect(ns("a, b, c").components(separatedBy: ", ") == ["a", "b", "c"])
        #expect(ns("a,b;c").components(separatedBy: CharacterSet(charactersIn: ",;")) == ["a", "b", "c"])
        #expect(ns("  x  ").trimmingCharacters(in: .whitespaces) == "x")
        #expect(ns("abc").appending("def") == "abcdef")
        #expect(ns("abc").padding(toLength: 6, withPad: "xy", startingAt: 1) == "abcyxy")
        #expect(ns("abcdef").padding(toLength: 2, withPad: " ", startingAt: 0) == "ab")
        #expect(ns("one two one").replacingOccurrences(of: "one", with: "1", options: [], range: NSRange(location: 4, length: 7)) == "one two 1")
        #expect(ns("hello world").capitalized == "Hello World")
    }

    @Test func linesAndParagraphs() {
        let text = ns("one\ntwo\r\nthree")
        #expect(text.lineRange(for: NSRange(location: 0, length: 0)) == NSRange(location: 0, length: 4))
        #expect(text.lineRange(for: NSRange(location: 5, length: 0)) == NSRange(location: 4, length: 5))
        #expect(text.lineRange(for: NSRange(location: 2, length: 4)) == NSRange(location: 0, length: 9))
        #expect(text.lineRange(for: NSRange(location: 10, length: 0)) == NSRange(location: 9, length: 5))
        #expect(text.lineRange(for: NSRange(location: 3, length: 0)) == NSRange(location: 0, length: 4))

        let separated = ns("a\u{2028}b\nc")
        #expect(separated.lineRange(for: NSRange(location: 0, length: 0)) == NSRange(location: 0, length: 2))
        #expect(separated.paragraphRange(for: NSRange(location: 0, length: 0)) == NSRange(location: 0, length: 4))
        #expect(separated.paragraphRange(for: NSRange(location: 4, length: 0)) == NSRange(location: 4, length: 1))

        // A location on the line feed of a CR LF belongs to the line the pair ends.
        let crlf = ns("one\r\ntwo")
        #expect(crlf.lineRange(for: NSRange(location: 4, length: 0)) == NSRange(location: 0, length: 5))
        #expect(crlf.paragraphRange(for: NSRange(location: 4, length: 0)) == NSRange(location: 0, length: 5))
        // NEL ends a line but not a paragraph.
        let nel = ns("a\u{85}b")
        #expect(nel.lineRange(for: NSRange(location: 0, length: 0)) == NSRange(location: 0, length: 2))
        #expect(nel.paragraphRange(for: NSRange(location: 0, length: 0)) == NSRange(location: 0, length: 3))
    }

    @Test func pathsAsTheDocumentationAnswers() {
        #expect(ns("/tmp").appendingPathComponent("scratch.tiff") == "/tmp/scratch.tiff")
        #expect(ns("/tmp/").appendingPathComponent("scratch.tiff") == "/tmp/scratch.tiff")
        #expect(ns("/").appendingPathComponent("scratch.tiff") == "/scratch.tiff")
        #expect(ns("").appendingPathComponent("scratch.tiff") == "scratch.tiff")

        #expect(ns("/tmp/scratch.tiff").deletingLastPathComponent == "/tmp")
        #expect(ns("/tmp/lock/").deletingLastPathComponent == "/tmp")
        #expect(ns("/tmp/").deletingLastPathComponent == "/")
        #expect(ns("/tmp").deletingLastPathComponent == "/")
        #expect(ns("/").deletingLastPathComponent == "/")
        #expect(ns("scratch.tiff").deletingLastPathComponent == "")

        #expect(ns("/tmp/scratch.tiff").deletingPathExtension == "/tmp/scratch")
        #expect(ns("/tmp/").deletingPathExtension == "/tmp")
        #expect(ns("scratch.bundle/").deletingPathExtension == "scratch")
        #expect(ns(".tiff").deletingPathExtension == ".tiff")
        #expect(ns("/").deletingPathExtension == "/")

        #expect(ns("/tmp/scratch.old").appendingPathExtension("tiff") == "/tmp/scratch.old.tiff")
        #expect(ns("/tmp/").appendingPathExtension("tiff") == "/tmp.tiff")
        #expect(ns("scratch").appendingPathExtension("tiff") == "scratch.tiff")

        #expect(ns("tmp/scratch").pathComponents == ["tmp", "scratch"])
        #expect(ns("/tmp/scratch").pathComponents == ["/", "tmp", "scratch"])
        #expect(ns("/tmp/scratch.tiff").lastPathComponent == "scratch.tiff")
        #expect(ns("/tmp/scratch.tiff").pathExtension == "tiff")
        #expect(ns("/tmp").isAbsolutePath && !ns("tmp").isAbsolutePath)
        #expect(NSString.path(withComponents: ["/", "tmp", "scratch.tiff"]) == "/tmp/scratch.tiff")
        #expect(ns("/nonexistent/./a/../b").standardizingPath == "/nonexistent/b")
    }

    /// `String.enumerateLines` (EhPanda's line count): each line without its terminator, a
    /// carriage return and line feed together ending one, no empty line after a final
    /// terminator, and `stop` ending the walk.
    @Test func enumeratingLines() {
        func lines<S: StringProtocol>(_ string: S, upTo limit: Int = .max) -> [String] {
            var seen: [String] = []
            string.enumerateLines { line, stop in
                seen.append(line)
                if seen.count == limit { stop = true }
            }
            return seen
        }
        #expect(lines("one\ntwo\r\nthree\rfour\u{2028}five") == ["one", "two", "three", "four", "five"])
        #expect(lines("a\n\nb\n") == ["a", "", "b"])
        #expect(lines("") == [])
        #expect(lines("x\ny\nz", upTo: 2) == ["x", "y"])
        #expect(lines("a tail\nend".dropFirst(2)) == ["tail", "end"])
    }

    /// `.literal` compares code units, so a precomposed "é" no longer finds "e" with a combining
    /// accent, which the default search takes as the same character.
    @Test func literalSearchesCompareCodeUnits() {
        let precomposed = "caf\u{E9}"
        #expect(precomposed.range(of: "cafe\u{301}") != nil)
        #expect(precomposed.range(of: "cafe\u{301}", options: .literal) == nil)
        #expect(ns(precomposed).range(of: "\u{E9}", options: .literal) == NSRange(location: 3, length: 1))
        #expect(ns("ABC abc").range(of: "abc", options: [.literal, .caseInsensitive]) == NSRange(location: 0, length: 3))
        #expect(ns("abc abc").range(of: "abc", options: [.literal, .backwards]) == NSRange(location: 4, length: 3))
    }

    /// `.regularExpression` reads the search string as a pattern, in the range and case the
    /// other options give, and a replacement as a template.
    @Test func regularExpressionSearches() throws {
        #if os(WASI)
        // The wasm build matches on the host's engine, which a test host may lack.
        guard (try? NSRegularExpression(pattern: "a")) != nil else { return }
        #endif
        let text = "order 66, aisle 7"
        let digits = try #require(text.range(of: "[0-9]+", options: .regularExpression))
        #expect(text[digits] == "66")
        #expect(ns(text).range(of: "[0-9]+", options: .regularExpression, range: NSRange(location: 9, length: 8)) == NSRange(location: 16, length: 1))
        #expect(text.range(of: "AISLE", options: [.regularExpression, .caseInsensitive]) != nil)
        #expect(text.range(of: "[0-9]+", options: [.regularExpression, .anchored]) == nil)
        #expect(text.replacingOccurrences(of: "([a-z]+) ([0-9]+)", with: "$2-$1", options: .regularExpression) == "66-order, 7-aisle")
    }

    /// String's line and paragraph bounds, in its own indices, and its padding.
    @Test func stringLineStartsAndPadding() {
        let text = "ab\r\ncd\u{2028}ef"
        func offset(_ index: String.Index) -> Int { text.utf16.distance(from: text.startIndex, to: index) }
        func at(_ offset: Int) -> String.Index { text.utf16.index(text.startIndex, offsetBy: offset) }
        var start = text.startIndex, end = text.startIndex, contentsEnd = text.startIndex
        text.getLineStart(&start, end: &end, contentsEnd: &contentsEnd, for: at(1)..<at(1))
        let bounds1: [Int] = [offset(start), offset(end), offset(contentsEnd)]
        #expect(bounds1 == [0, 4, 2])
        text.getLineStart(&start, end: &end, contentsEnd: &contentsEnd, for: at(5)..<at(5))
        let bounds2: [Int] = [offset(start), offset(end), offset(contentsEnd)]
        #expect(bounds2 == [4, 7, 6])
        text.getParagraphStart(&start, end: &end, contentsEnd: &contentsEnd, for: at(5)..<at(5))
        let bounds3: [Int] = [offset(start), offset(end), offset(contentsEnd)]
        #expect(bounds3 == [4, 9, 9])
        let line = text.lineRange(for: at(1)..<at(1))
        #expect(offset(line.lowerBound) == 0 && offset(line.upperBound) == 4)
        let paragraph = text.paragraphRange(for: at(5)..<at(5))
        #expect(offset(paragraph.lowerBound) == 4 && offset(paragraph.upperBound) == 9)

        #expect("abc".padding(toLength: 6, withPad: "xy", startingAt: 1) == "abcyxy")
        #expect("abcdef".padding(toLength: 2, withPad: " ", startingAt: 0) == "ab")
    }

    /// String's `lineRange(for:)` and `paragraphRange(for:)` over every terminator, with any range
    /// expression, and on a substring, whose lines stop at its own start (WebFoundation's forms on
    /// wasm, Foundation's on macOS and Linux).
    @Test func stringLineAndParagraphRanges() {
        // Offsets: a0 LF1 b2 CR3 c4 CR5 LF6 d7 LS8 e9 NEL10 f11 PS12 g13, 14 in all.
        let text = "a\nb\rc\r\nd\u{2028}e\u{85}f\u{2029}g"
        func at(_ offset: Int) -> String.Index { text.utf16.index(text.startIndex, offsetBy: offset) }
        func offsets(_ range: Range<String.Index>) -> [Int] {
            [text.utf16.distance(from: text.startIndex, to: range.lowerBound), text.utf16.distance(from: text.startIndex, to: range.upperBound)]
        }
        let lines = [0, 2, 4, 7, 9, 11, 13, 14].map { offsets(text.lineRange(for: at($0)..<at($0))) }
        #expect(lines == [[0, 2], [2, 4], [4, 7], [7, 9], [9, 11], [11, 13], [13, 14], [13, 14]])
        // A line separator and NEL end a line but not a paragraph.
        let paragraphs = [0, 2, 4, 7, 9, 11, 13].map { offsets(text.paragraphRange(for: at($0)..<at($0))) }
        #expect(paragraphs == [[0, 2], [2, 4], [4, 7], [7, 13], [7, 13], [7, 13], [13, 14]])
        // A range takes in every line it touches, with the last one's terminator.
        #expect(offsets(text.lineRange(for: at(1)..<at(3))) == [0, 4])
        #expect(offsets(text.lineRange(for: at(0)..<at(2))) == [0, 2])
        #expect(offsets(text.lineRange(for: at(2)...at(2))) == [2, 4])
        #expect(offsets(text.lineRange(for: at(9)...)) == [9, 14])
        #expect(offsets(text.paragraphRange(for: at(3)..<at(8))) == [2, 13])
        // Past a final terminator is the empty last line.
        let ended = "x\n"
        #expect(ended.lineRange(for: ended.endIndex..<ended.endIndex) == ended.endIndex..<ended.endIndex)
        #expect(ended.paragraphRange(for: ended.startIndex..<ended.startIndex) == ended.startIndex..<ended.endIndex)
        // A substring's first line starts where the substring does.
        let whole = "one two\nthree"
        let tail = whole.dropFirst(4)
        let first = tail.lineRange(for: tail.startIndex..<tail.startIndex)
        #expect(whole.utf16.distance(from: whole.startIndex, to: first.lowerBound) == 4)
        #expect(whole.utf16.distance(from: whole.startIndex, to: first.upperBound) == 8)
        let last = tail.paragraphRange(for: tail.index(tail.endIndex, offsetBy: -1)..<tail.endIndex)
        #expect(String(tail[last]) == "three")
    }

    @Test func fileSystemRepresentations() {
        let path = ns("/tmp/notes.txt")
        #expect(String(cString: path.fileSystemRepresentation) == "/tmp/notes.txt")
        var buffer = [CChar](repeating: 1, count: 32)
        let fits = path.getFileSystemRepresentation(&buffer, maxLength: buffer.count)
        #expect(fits)
        let written = buffer.withUnsafeBufferPointer { String(cString: $0.baseAddress!) }
        #expect(written == "/tmp/notes.txt")
        var small = [CChar](repeating: 0, count: 4)
        let fitsSmall = path.getFileSystemRepresentation(&small, maxLength: small.count)
        #if !os(Linux)
        // Linux's Foundation reports a truncated path as written; Apple's and this one refuse it.
        #expect(!fitsSmall)
        #else
        _ = fitsSmall
        #endif
    }

    #if os(WASI)
    /// A Turkish locale folds "I" to dotless "ı", so the search finds what the root locale's
    /// folding doesn't.
    @Test func searchesFoldCaseAsTheLocaleDoes() {
        let city = ns("IĞDIR")
        let whole = NSRange(location: 0, length: city.length)
        #expect(city.range(of: "ığdır", options: .caseInsensitive, range: whole, locale: Locale(identifier: "tr_TR")) == whole)
        #expect(city.range(of: "ığdır", options: .caseInsensitive, range: whole, locale: nil).location == NSNotFound)
    }

    /// Completion over the page's file system: the entries of the typed directory that start
    /// with the typed name, the longest path they share, and the extensions filtered.
    @Test func completingPaths() throws {
        let directory = NSTemporaryDirectory() + "completion-\(UUID().uuidString)/"
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(atPath: directory) }
        for name in ["alpha.txt", "alphabet.md", "beta.txt"] {
            FileManager.default.createFile(atPath: directory + name, contents: Data("x".utf8))
        }
        var name: NSString?
        var matches: NSArray?
        let count = ns(directory + "alp").completePath(into: &name, caseSensitive: true, matchesInto: &matches, filterTypes: nil)
        let shared = name.map { String($0) }
        let found = Set(matches?.compactMap { $0 as? String } ?? [])
        #expect(count == 2)
        #expect(shared == directory + "alpha")
        #expect(found == [directory + "alpha.txt", directory + "alphabet.md"])

        let typed = ns(directory + "ALP").completePath(into: &name, caseSensitive: false, matchesInto: &matches, filterTypes: ["txt"])
        let only = name.map { String($0) }
        #expect(typed == 1)
        #expect(only == directory + "alpha.txt")
        let none = ns(directory + "gamma").completePath(into: &name, caseSensitive: true, matchesInto: nil, filterTypes: nil)
        #expect(none == 0)
    }
    #endif
}
