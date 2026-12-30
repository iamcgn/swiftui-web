// PDFKit's text search and selections, outlines and destinations, over the pages' text (the
// strings a page this process drew records, PDFKit.swift): `findString` finds every match in
// the document, a selection names its pages and character ranges and gives its text, and an
// outline is the tree of titled destinations a reader's table of contents shows. A selection's
// bounds aren't measured (the recorded lines keep no glyph positions), so they are empty, and
// an outline is not written into the file the document saves.
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif
import UIKit

/// A stretch of a document's text: ranges of characters on one or more pages.
open class PDFSelection: @unchecked Sendable {
    /// Each page's selected characters, in UTF-16 units of the page's string, in document order.
    var ranges: [(page: PDFPage, range: NSRange)] = []
    /// The colour a view draws the selection in.
    open var color: UIColor?

    /// An empty selection in `document`.
    public init(document: PDFDocument) {}

    init(_ ranges: [(page: PDFPage, range: NSRange)]) { self.ranges = ranges }

    /// The pages the selection touches, each once, in order.
    open var pages: [PDFPage] {
        var seen: [PDFPage] = []
        for (page, _) in ranges where !seen.contains(where: { $0 === page }) { seen.append(page) }
        return seen
    }

    /// The selected text, the pages' parts joined by line breaks; nil for an empty selection.
    open var string: String? {
        let parts = ranges.compactMap { entry -> String? in
            guard let text = entry.page.string, let range = Range(entry.range, in: text) else { return nil }
            return String(text[range])
        }
        return parts.isEmpty ? nil : parts.joined(separator: "\n")
    }

    /// The selected text with no attributes of its own.
    open var attributedString: NSAttributedString? { string.map { NSAttributedString(string: $0) } }

    /// The selection's box on `page`: empty, as the pages' lines keep no glyph positions.
    open func bounds(for page: PDFPage) -> CGRect { .zero }

    /// The page's selected characters (the first range on that page).
    open func range(at index: Int, on page: PDFPage) -> NSRange {
        let onPage = ranges.filter { $0.page === page }
        return onPage.indices.contains(index) ? onPage[index].range : NSRange(location: NSNotFound, length: 0)
    }

    /// How many ranges the selection has on `page`.
    open func numberOfTextRanges(on page: PDFPage) -> Int { ranges.filter { $0.page === page }.count }

    /// Adds another selection's ranges, merging overlapping ranges on one page.
    open func add(_ selection: PDFSelection) {
        for entry in selection.ranges {
            // A range on the same page that overlaps or touches this one takes it in.
            let touching = ranges.firstIndex { $0.page === entry.page && $0.range.location <= NSMaxRange(entry.range) && entry.range.location <= NSMaxRange($0.range) }
            if let index = touching {
                let start = min(ranges[index].range.location, entry.range.location)
                let end = max(NSMaxRange(ranges[index].range), NSMaxRange(entry.range))
                ranges[index].range = NSRange(location: start, length: end - start)
            } else {
                ranges.append(entry)
            }
        }
        sort()
    }

    open func add(_ selections: [PDFSelection]) { selections.forEach(add) }

    /// The selection a line at a time: each part of a range between line breaks.
    open func selectionsByLine() -> [PDFSelection] {
        var lines: [PDFSelection] = []
        for (page, range) in ranges {
            guard let text = page.string else { continue }
            let units = Array(text.utf16)
            var start = range.location
            let end = min(NSMaxRange(range), units.count)
            guard start <= end else { continue }
            for index in range.location..<end where units[index] == 0x0A {
                if index > start { lines.append(PDFSelection([(page, NSRange(location: start, length: index - start))])) }
                start = index + 1
            }
            if end > start { lines.append(PDFSelection([(page, NSRange(location: start, length: end - start))])) }
        }
        return lines
    }

    /// Widens each range to the start and end of the lines it touches.
    open func extendForLineBoundaries() {
        for index in ranges.indices {
            guard let units = ranges[index].page.string.map({ Array($0.utf16) }) else { continue }
            var start = ranges[index].range.location, end = NSMaxRange(ranges[index].range)
            while start > 0, units[start - 1] != 0x0A { start -= 1 }
            while end < units.count, units[end] != 0x0A { end += 1 }
            ranges[index].range = NSRange(location: start, length: end - start)
        }
    }

    /// Widens the selection by `characters` at the start and end of the whole selection.
    open func extend(atStart characters: Int) {
        guard let first = ranges.first else { return }
        let start = max(first.range.location - characters, 0)
        ranges[0].range = NSRange(location: start, length: NSMaxRange(first.range) - start)
    }

    open func extend(atEnd characters: Int) {
        guard let last = ranges.last, let count = last.page.string?.utf16.count else { return }
        let end = min(NSMaxRange(last.range) + characters, count)
        ranges[ranges.count - 1].range = NSRange(location: last.range.location, length: end - last.range.location)
    }

    private func sort() {
        ranges.sort { a, b in
            let pa = a.page.document?.index(for: a.page) ?? 0, pb = b.page.document?.index(for: b.page) ?? 0
            return pa != pb ? pa < pb : a.range.location < b.range.location
        }
    }
}

/// A place in a document: a page and a point on it, with a zoom for a view to show it at.
open class PDFDestination: @unchecked Sendable {
    open private(set) weak var page: PDFPage?
    open private(set) var point: CGPoint
    /// The zoom a view shows the destination at (kPDFDestinationUnspecifiedValue: unchanged).
    open var zoom: CGFloat = kPDFDestinationUnspecifiedValue

    public init(page: PDFPage, at point: CGPoint) {
        self.page = page
        self.point = point
    }

    /// Orders two destinations by page, then from the top of the page down.
    open func compare(_ destination: PDFDestination) -> ComparisonResult {
        let a = page.flatMap { $0.document?.index(for: $0) } ?? 0
        let b = destination.page.flatMap { $0.document?.index(for: $0) } ?? 0
        if a != b { return a < b ? .orderedAscending : .orderedDescending }
        if point.y != destination.point.y { return point.y > destination.point.y ? .orderedAscending : .orderedDescending }
        return .orderedSame
    }
}

/// A coordinate or zoom a destination leaves as it is.
public let kPDFDestinationUnspecifiedValue: CGFloat = .greatestFiniteMagnitude

/// An entry of a document's outline (its table of contents): a label, a destination, and the
/// entries under it.
open class PDFOutline: @unchecked Sendable {
    private var children: [PDFOutline] = []
    open private(set) weak var parent: PDFOutline?
    /// The document whose outline root this entry is under.
    open internal(set) weak var document: PDFDocument?
    open var label: String?
    open var destination: PDFDestination?
    /// Whether a view shows the entries under this one.
    open var isOpen = false

    public init() {}

    open var numberOfChildren: Int { children.count }
    /// The entry's place under its parent (0 for the root).
    open var index: Int { parent?.children.firstIndex { $0 === self } ?? 0 }

    open func child(at index: Int) -> PDFOutline? { children.indices.contains(index) ? children[index] : nil }

    /// Puts `child` at `index` under this entry, taking it from any other parent first.
    open func insertChild(_ child: PDFOutline, at index: Int) {
        child.removeFromParent()
        children.insert(child, at: min(max(index, 0), children.count))
        child.parent = self
        child.setDocument(document)
    }

    open func removeFromParent() {
        parent?.children.removeAll { $0 === self }
        parent = nil
    }

    func setDocument(_ document: PDFDocument?) {
        self.document = document
        children.forEach { $0.setDocument(document) }
    }
}

extension PDFDocument {
    /// Every match of `string` in the document's text, in page order (reversed with
    /// `.backwards`), with the options String's search reads (`.caseInsensitive`, `.diacriticInsensitive`).
    public func findString(_ string: String, withOptions options: String.CompareOptions = []) -> [PDFSelection] {
        guard !string.isEmpty else { return [] }
        var matches: [PDFSelection] = []
        for index in 0..<pageCount {
            guard let page = self.page(at: index), let text = page.string else { continue }
            var searchStart = text.startIndex
            while searchStart < text.endIndex, let found = text.range(of: string, options: options.subtracting(.backwards), range: searchStart..<text.endIndex) {
                matches.append(PDFSelection([(page, NSRange(found, in: text))]))
                searchStart = found.upperBound > found.lowerBound ? found.upperBound : text.index(after: found.lowerBound)
            }
        }
        return options.contains(.backwards) ? matches.reversed() : matches
    }

    /// The next match of `string` after `selection` (before it, `.backwards`), nil when there
    /// is none.
    public func findString(_ string: String, fromSelection selection: PDFSelection?, withOptions options: String.CompareOptions = []) -> PDFSelection? {
        let all = findString(string, withOptions: options.subtracting(.backwards))
        guard let selection, let anchor = selection.ranges.last else { return options.contains(.backwards) ? all.last : all.first }
        let anchorPage = index(for: anchor.page)
        func position(_ match: PDFSelection) -> (Int, Int) { (index(for: match.ranges[0].page), match.ranges[0].range.location) }
        if options.contains(.backwards) {
            let start = selection.ranges.first.map { (index(for: $0.page), $0.range.location) } ?? (anchorPage, anchor.range.location)
            return all.last { position($0) < start }
        }
        return all.first { position($0) > (anchorPage, anchor.range.location) }
    }

    /// The characters from one page's character to another's, inclusive.
    public func selection(from startPage: PDFPage, atCharacterIndex startCharacter: Int, to endPage: PDFPage, atCharacterIndex endCharacter: Int) -> PDFSelection? {
        let first = index(for: startPage), last = index(for: endPage)
        guard first != NSNotFound, last != NSNotFound, first <= last else { return nil }
        var ranges: [(page: PDFPage, range: NSRange)] = []
        for number in first...last {
            guard let page = self.page(at: number), let count = page.string?.utf16.count, count > 0 else { continue }
            let start = number == first ? min(max(startCharacter, 0), count - 1) : 0
            let end = number == last ? min(max(endCharacter, 0), count - 1) : count - 1
            if end >= start { ranges.append((page, NSRange(location: start, length: end - start + 1))) }
        }
        return ranges.isEmpty ? nil : PDFSelection(ranges)
    }
}

extension PDFPage {
    /// The page's characters in `range` (UTF-16 units of its string), nil when out of range.
    public func selection(for range: NSRange) -> PDFSelection? {
        guard let count = string?.utf16.count, range.location >= 0, NSMaxRange(range) <= count, range.length > 0 else { return nil }
        return PDFSelection([(self, range)])
    }

    /// The page's text with no attributes of its own.
    public var attributedString: NSAttributedString? { string.map { NSAttributedString(string: $0) } }
}
