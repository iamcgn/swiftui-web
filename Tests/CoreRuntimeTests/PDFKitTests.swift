// PDF renderers and PDFKit (UIKitWebCore's Drawing/PDFRenderer.swift, Sources/PDFKit): pages
// drawn as Basic-Car-Maintenance draws its report come out as a PDF file any viewer opens, and
// PDFKit opens that file again with its pages, text and a thumbnail drawn as recorded, and
// reads another PDF's pages and sizes from its bytes.
#if os(WASI)
import WebFoundation   // the SDK's Foundation would make a second CGFloat and Data
#else
import Foundation
#endif
import Testing
import SwiftUI
import SwiftUIWebCore
import UIKit
import PDFKit

/// One line per drawn string, so string drawing records its text without a host's engine.
private final class LineTextEngine: TextEngine {
    func layout(_ runs: [StyledRun], options: TextLayoutOptions, width: CGFloat?) -> TextLayout {
        let string = runs.map(\.string).joined()
        let size = runs.first?.font.size ?? 13
        let w = CGFloat(string.count) * size * 0.5
        let line = TextLayout.Line(range: string.startIndex..<string.endIndex, width: w, baseline: size, fragments: [TextLayout.Fragment(text: string, run: 0, x: 0, width: w)])
        return TextLayout(size: CGSize(width: w, height: size * 1.2), firstBaseline: size, lastBaseline: size, lines: [line])
    }
    func metrics(for font: ResolvedFont) -> FontMetrics {
        FontMetrics(lineHeight: font.size * 1.2, spacingBelow: 0, spacingAbove: 0, textToText: 0)
    }
}

@Suite @MainActor struct PDFKitTests {
    private let a4 = CGRect(x: 0, y: 0, width: 595.2, height: 841.8)

    private func text(_ data: Data) -> String { String(decoding: data, as: UTF8.self) }

    /// Two pages as the report draws them: a title, a red rule, a half-transparent box.
    private func report() -> UIGraphicsPDFRenderer {
        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = ["Title": "Maintenance (2025)", "Author": "Car Owner"]
        return UIGraphicsPDFRenderer(bounds: a4, format: format)
    }

    private func draw(_ context: UIGraphicsPDFRendererContext) {
        let engine = UIKitScene.shared.textEngine
        UIKitScene.shared.textEngine = LineTextEngine()
        defer { UIKitScene.shared.textEngine = engine }
        // Drawing before the first page goes nowhere, as in UIKit.
        "lost".draw(at: CGPoint(x: 10, y: 10), withAttributes: [.font: UIFont.systemFont(ofSize: 12)])
        context.beginPage()
        "Oil change".draw(at: CGPoint(x: 20, y: 50), withAttributes: [.font: UIFont.systemFont(ofSize: 14), .foregroundColor: UIColor.black])
        context.cgContext.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
        context.fill(CGRect(x: 20, y: 80, width: 100, height: 2))
        context.beginPage()
        "Café".draw(at: CGPoint(x: 20, y: 50), withAttributes: [.font: UIFont.boldSystemFont(ofSize: 18)])
        context.cgContext.setFillColor(red: 0, green: 0, blue: 1, alpha: 0.5)
        context.fill(CGRect(x: 20, y: 100, width: 50, height: 50))
    }

    @Test func pagesComeOutAsAPDFFile() throws {
        let data = report().pdfData { draw($0) }
        let pdf = text(data)
        #expect(pdf.hasPrefix("%PDF-1.4\n") && pdf.hasSuffix("%%EOF\n"))
        #expect(pdf.contains("/Type /Pages /Kids [") && pdf.contains("/Count 2 >>"))
        #expect(pdf.contains("/MediaBox [0 0 595.2 841.8]"))
        // The page is flipped to UIKit's top-left origin, and the glyphs back upright.
        #expect(pdf.contains("1 0 0 -1 0 841.8 cm\n"))
        #expect(pdf.contains("(Oil change) Tj") && !pdf.contains("(lost) Tj"))
        #expect(pdf.contains("(Caf\\351) Tj"))
        #expect(pdf.contains("/BaseFont /Helvetica /Encoding /WinAnsiEncoding") && pdf.contains("/BaseFont /Helvetica-Bold "))
        #expect(pdf.contains("1 0 0 rg\n"))
        #expect(pdf.contains("/A500 gs\n0 0 1 rg\n") && pdf.contains("/A500 << /ca 0.5 /CA 0.5 >>"))
        #expect(pdf.contains("/Title (Maintenance \\(2025\\))") && pdf.contains("/Author (Car Owner)"))

        // The cross-reference table points at each object, and startxref at the table.
        let bytes = [UInt8](data)
        let tail = String(decoding: bytes.suffix(40), as: UTF8.self)
        let xref = try #require(Int(tail.split(separator: "\n").dropLast().last.map(String.init) ?? ""))
        #expect(String(decoding: bytes[xref..<(xref + 4)], as: UTF8.self) == "xref")
        let table = String(decoding: bytes[xref...], as: UTF8.self).split(separator: "\n")
        #expect(table[2] == "0000000000 65535 f ")
        let offset = try #require(Int(String(table[3].prefix(10))))
        #expect(String(decoding: bytes[offset..<(offset + 7)], as: UTF8.self) == "1 0 obj")
    }

    @Test func pdfKitOpensTheFileAsDrawn() throws {
        let renderer = report()
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("report-\(UUID().uuidString).pdf")
        try renderer.writePDF(to: url) { draw($0) }
        let document = try #require(PDFDocument(url: url))
        #expect(document.documentURL == url && document.pageCount == 2 && !document.isLocked)
        #expect(document.documentAttributes?["Title"] as? String == "Maintenance (2025)")
        let first = try #require(document.page(at: 0))
        #expect(document.page(at: 2) == nil && document.index(for: first) == 0 && first.label == "1")
        #expect(first.bounds(for: .mediaBox) == a4)
        #expect(first.string == "Oil change" && document.string == "Oil change\nCafé")

        // The thumbnail fits the page's proportions inside the size asked for, on white.
        let thumbnail = first.thumbnail(of: CGSize(width: 390, height: 422), for: .mediaBox)
        #expect(thumbnail.size == CGSize(width: 298, height: 422))
        let commands = try #require(thumbnail.drawing?.commands)
        #expect(commands.contains(.fillRect(a4, RGBA(red: 1, green: 1, blue: 1, alpha: 1))))
        #expect(commands.contains { if case .drawText("Oil change", _, _, _) = $0 { return true }; return false })

        // Unchanged, the document gives back its data; changed, it writes its pages afresh.
        let saved = try Data(contentsOf: url)
        #expect(document.dataRepresentation() == saved)
        document.removePage(at: 0)
        let rewritten = try #require(document.dataRepresentation().flatMap { PDFDocument(data: $0) })
        #expect(rewritten.pageCount == 1 && rewritten.page(at: 0)?.string == "Café")
        try? FileManager.default.removeItem(at: url)
    }

    /// A reader's search and table of contents: every match of a word, the next and previous
    /// match from one, a stretch across pages, and an outline of titled destinations.
    @Test func searchSelectionsAndOutlines() throws {
        let document = try #require(PDFDocument(data: report().pdfData { draw($0) }))
        let first = try #require(document.page(at: 0)), second = try #require(document.page(at: 1))
        let matches = document.findString("c", withOptions: .caseInsensitive)
        #expect(matches.map { $0.string } == ["c", "C"] && matches.map { $0.pages.first === first } == [true, false])
        #expect(matches[0].range(at: 0, on: first) == NSRange(location: 4, length: 1))
        #expect(document.findString("CAFÉ", withOptions: .caseInsensitive).first?.string == "Café")
        #expect(document.findString("cafe", withOptions: [.caseInsensitive, .diacriticInsensitive]).first?.string == "Café")
        #expect(document.findString("tyre").isEmpty && document.findString("").isEmpty)
        #expect(document.findString("c", fromSelection: matches[0], withOptions: .caseInsensitive)?.pages.first === second)
        #expect(document.findString("c", fromSelection: matches[1], withOptions: [.caseInsensitive, .backwards])?.string == "c")
        #expect(document.findString("c", fromSelection: matches[1], withOptions: .caseInsensitive) == nil)

        let stretch = try #require(document.selection(from: first, atCharacterIndex: 4, to: second, atCharacterIndex: 1))
        #expect(stretch.string == "change\nCa" && stretch.pages.count == 2 && stretch.bounds(for: first) == .zero)
        let word = try #require(first.selection(for: NSRange(location: 0, length: 3)))
        let more = try #require(first.selection(for: NSRange(location: 3, length: 3)))
        word.add(more)
        #expect(word.string == "Oil ch" && word.numberOfTextRanges(on: first) == 1)
        word.extendForLineBoundaries()
        #expect(word.string == "Oil change" && word.selectionsByLine().count == 1)
        #expect(first.selection(for: NSRange(location: 8, length: 5)) == nil)

        let root = PDFOutline()
        let oil = PDFOutline(), cafe = PDFOutline()
        oil.label = "Oil change"
        oil.destination = PDFDestination(page: first, at: CGPoint(x: 20, y: 50))
        cafe.label = "Café"
        cafe.destination = PDFDestination(page: second, at: CGPoint(x: 20, y: 50))
        root.insertChild(cafe, at: 0)
        root.insertChild(oil, at: 0)
        document.outlineRoot = root
        #expect(root.numberOfChildren == 2 && root.child(at: 0)?.label == "Oil change" && cafe.index == 1)
        #expect(cafe.parent === root && cafe.document === document)
        let cafeDestination = try #require(cafe.destination)
        #expect(oil.destination?.compare(cafeDestination) == .orderedAscending)
        cafe.removeFromParent()
        #expect(root.numberOfChildren == 1 && cafe.parent == nil)
    }

    @Test func noPagesAndPagesOfTheirOwnSize() throws {
        let empty = UIGraphicsPDFRenderer(bounds: a4).pdfData { _ in }
        #expect(PDFDocument(data: empty)?.pageCount == 0)
        let data = UIGraphicsPDFRenderer(bounds: a4).pdfData { context in
            context.beginPage(withBounds: CGRect(x: 0, y: 0, width: 200, height: 100), pageInfo: [:])
            #expect(context.pdfContextBounds.size == CGSize(width: 200, height: 100))
            context.beginPage()
        }
        let document = try #require(PDFDocument(data: data))
        #expect(document.page(at: 0)?.bounds(for: .cropBox).size == CGSize(width: 200, height: 100))
        #expect(document.page(at: 1)?.bounds(for: .mediaBox) == a4 && document.page(at: 1)?.string == nil)
    }

    @Test func savingKeepsTheInformationAndPageBoundsChanged() throws {
        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = ["Title": "Original"]
        let data = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 300, height: 400), format: format).pdfData { context in
            context.beginPage()
            context.fill(CGRect(x: 10, y: 10, width: 20, height: 20))
        }
        let document = try #require(PDFDocument(data: data))
        document.documentAttributes?["Title"] = "Changed"
        document.page(at: 0)?.setBounds(CGRect(x: 0, y: 0, width: 200, height: 100), for: .mediaBox)
        let saved = try #require(document.dataRepresentation())
        #expect(saved != data)
        let reopened = try #require(PDFDocument(data: saved))
        #expect(reopened.documentAttributes?["Title"] as? String == "Changed")
        #expect(reopened.page(at: 0)?.bounds(for: .mediaBox).size == CGSize(width: 200, height: 100))
    }

    @Test func anotherPDFsPagesAndSizes() throws {
        // Two pages, the first with a box of its own, the second inheriting the tree's.
        let foreign = """
        %PDF-1.7
        1 0 obj << /Type /Catalog /Pages 2 0 R >> endobj
        2 0 obj << /Type/Pages /Kids [3 0 R 4 0 R] /Count 2 /MediaBox [0 0 612 792] >> endobj
        3 0 obj << /Type /Page /Parent 2 0 R /MediaBox [ 0 0 300.5 400 ] >> endobj
        4 0 obj << /Type/Page /Parent 2 0 R >> endobj
        5 0 obj << /Title (A \\(small\\) file) /Producer (\\376\\377\\000H\\000i) >> endobj
        trailer << /Root 1 0 R /Info 5 0 R >>
        %%EOF
        """
        let document = try #require(PDFDocument(data: Data(foreign.utf8)))
        #expect(document.majorVersion == 1 && document.minorVersion == 7)
        #expect(document.pageCount == 2)
        #expect(document.page(at: 0)?.bounds(for: .mediaBox).size == CGSize(width: 300.5, height: 400))
        #expect(document.page(at: 1)?.bounds(for: .mediaBox).size == CGSize(width: 612, height: 792))
        #expect(document.documentAttributes?["Title"] as? String == "A (small) file")
        #expect(document.documentAttributes?["Producer"] as? String == "Hi")
        #expect(PDFDocument(data: Data("not a pdf".utf8)) == nil)
        // Its pages are read for their sizes only, so a changed title keeps the file's own bytes
        // rather than writing blank pages.
        document.documentAttributes?["Title"] = "Renamed"
        #expect(document.dataRepresentation() == Data(foreign.utf8))

        // A page made from a drawn image keeps the drawing; a new page is US Letter.
        let image = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 30)).image { $0.fill(CGRect(x: 0, y: 0, width: 40, height: 30)) }
        let page = try #require(PDFPage(image: image))
        #expect(page.bounds(for: .mediaBox).size == CGSize(width: 40, height: 30))
        #expect(PDFPage().bounds(for: .mediaBox).size == CGSize(width: 612, height: 792))
        let made = PDFDocument()
        made.insert(page, at: 0)
        #expect(made.pageCount == 1 && page.document === made && page.label == "1")
        let reopened = try #require(made.dataRepresentation().flatMap { PDFDocument(data: $0) })
        #expect(reopened.page(at: 0)?.bounds(for: .mediaBox).size == CGSize(width: 40, height: 30))
    }


    /// A PNG of RGBA pixels (8-bit, no filter), its image data a stored DEFLATE block.
    private func png(width: Int, height: Int, rgba: [UInt8]) -> Data {
        func be(_ v: Int) -> [UInt8] { [UInt8(v >> 24 & 255), UInt8(v >> 16 & 255), UInt8(v >> 8 & 255), UInt8(v & 255)] }
        func chunk(_ type: String, _ body: [UInt8]) -> [UInt8] { be(body.count) + Array(type.utf8) + body + [0, 0, 0, 0] }
        var raw: [UInt8] = []
        for y in 0..<height { raw.append(0); raw += rgba[(y * width * 4)..<((y + 1) * width * 4)] }
        var a = 1, b = 0
        for byte in raw { a = (a + Int(byte)) % 65521; b = (b + a) % 65521 }
        let n = raw.count
        let zlib: [UInt8] = [0x78, 0x01, 0x01, UInt8(n & 255), UInt8(n >> 8), UInt8(~n & 255), UInt8(~n >> 8 & 255)] + raw + be(b << 16 | a)
        let header = be(width) + be(height) + [8, 6, 0, 0, 0]
        return Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A] + chunk("IHDR", header) + chunk("IDAT", zlib) + chunk("IEND", []))
    }

    // Images drawn from data go into the file as image objects: a PNG's pixels compressed with
    // its alpha as a soft mask, a JPEG as it is, each stretched over where it was drawn.
    @Test func imagesFromDataAreInTheFile() throws {
        let pixels = try #require(UIImage(data: png(width: 2, height: 1, rgba: [255, 0, 0, 255, 0, 0, 255, 128])))
        // A JPEG's markers up to its frame header (3 components, 4 by 3); PDF decodes the rest.
        let jpegBytes: [UInt8] = [0xFF, 0xD8, 0xFF, 0xE0, 0, 16] + Array("JFIF".utf8) + [0, 1, 1, 0, 0, 1, 0, 1, 0, 0]
            + [0xFF, 0xC0, 0, 17, 8, 0, 3, 0, 4, 3, 1, 0x22, 0, 2, 0x11, 1, 3, 0x11, 1] + [0xFF, 0xD9]
        let photo = try #require(UIImage(data: Data(jpegBytes)))
        let data = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 200, height: 100)).pdfData { context in
            context.beginPage()
            pixels.draw(in: CGRect(x: 10, y: 20, width: 40, height: 20))
            photo.draw(in: CGRect(x: 100, y: 10, width: 80, height: 60))
        }
        let pdf = text(data)
        #expect(pdf.contains("/Subtype /Image /Width 2 /Height 1 /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /FlateDecode /SMask "), "\(pdf.prefix(2000))")
        #expect(pdf.contains("/Subtype /Image /Width 2 /Height 1 /ColorSpace /DeviceGray /BitsPerComponent 8 /Filter /FlateDecode"))
        #expect(pdf.contains("/Subtype /Image /Width 4 /Height 3 /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /DCTDecode"))
        #expect(pdf.contains("/XObject << /Im0 ") && pdf.contains(" /Im1 "))
        // The unit square flipped onto the rectangle: its first row at the rectangle's top.
        #expect(pdf.contains("40 0 0 -20 10 40 cm\n/Im0 Do\n"), "\(pdf.prefix(2000))")
        #expect(pdf.contains("80 0 0 -60 100 70 cm\n/Im1 Do\n"))
        // The JPEG is in the file byte for byte.
        let bytes = [UInt8](data)
        #expect(bytes.indices.contains { i in i + jpegBytes.count <= bytes.count && Array(bytes[i..<(i + jpegBytes.count)]) == jpegBytes })
    }

    // Linear and radial gradients are PDF shadings through their region, with the stops as
    // one stitched colour function; a gradient's alpha goes through an ExtGState.
    /// `UIKit.CGGradient`'s init is failable on macOS and not on Linux, where no other
    /// CGGradient is in scope; either reads as an optional here.
    private func maybe<T>(_ value: T?) -> T? { value }

    @Test func gradientsAreShadings() throws {
        let colours = [UIColor.red.cgColor, UIColor.green.cgColor, UIColor.blue.cgColor] as CFArray
        let locations: [CGFloat] = [0, 0.25, 1]
        let gradient = try #require(maybe(UIKit.CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colours, locations: locations)))
        let faint = try #require(maybe(UIKit.CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [UIColor.red.withAlphaComponent(0.5).cgColor, UIColor.blue.withAlphaComponent(0.5).cgColor] as CFArray, locations: nil)))
        let data = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 200, height: 100)).pdfData { context in
            context.beginPage()
            let cg = context.cgContext
            cg.saveGState()
            cg.clip(to: CGRect(x: 0, y: 0, width: 100, height: 50))
            cg.drawLinearGradient(gradient, start: CGPoint(x: 0, y: 0), end: CGPoint(x: 100, y: 0), options: [])
            cg.restoreGState()
            cg.drawRadialGradient(faint, startCenter: CGPoint(x: 150, y: 50), startRadius: 0, endCenter: CGPoint(x: 150, y: 50), endRadius: 40, options: [])
        }
        let pdf = text(data)
        #expect(pdf.contains("/ShadingType 2 /ColorSpace /DeviceRGB /Coords [0 0 100 0] /Domain [0 1] /Function << /FunctionType 3 /Domain [0 1]"), "\(pdf.prefix(3000))")
        #expect(pdf.contains("/Bounds [0.25] /Encode [0 1 0 1] >>"))
        #expect(pdf.contains("/C0 [1 0 0] /C1 [0 1 0] /N 1"))
        #expect(pdf.contains("/ShadingType 3 /ColorSpace /DeviceRGB /Coords [150 50 0 150 50 40]"), "\(pdf.prefix(3000))")
        #expect(pdf.contains("W n\n/Sh0 sh\nQ\n") && pdf.contains("/Sh1 sh\nQ\n"))
        #expect(pdf.contains("/A500 gs\n"))
    }
}
