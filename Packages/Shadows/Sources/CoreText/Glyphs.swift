// Core Text's glyphs on wasm, for an app that draws or samples letter shapes itself
// (SwiftUIExperiments' particle text fills the outline of "Welcome" with dots). The page's text
// engine gives no glyph indices or outlines, so a glyph here is a grapheme cluster numbered the
// first time it is asked for (0 is no glyph), and its outline is read back from the page: the
// cluster drawn into an image at the font's size, and the pixels it covers made into a path of
// row-high rectangles, in Core Text's space (the origin on the baseline, y up). Without a page
// to draw on (no host rasteriser), a glyph has no outline.
#if os(WASI)
import WebFoundation
import WebFoundationFormats
import WebGraphics
import UIKitWebCore

/// A glyph of a font, as Core Text numbers them.
public typealias CGGlyph = UInt16
/// A UTF-16 code unit.
public typealias UniChar = UInt16

/// The clusters glyphs stand for, by number, and the outlines read back for them.
@MainActor
enum _GlyphTable {
    static var numbers: [String: CGGlyph] = [:]
    static var clusters: [String] = [""]
    static var outlines: [OutlineKey: CGPath] = [:]

    struct OutlineKey: Hashable {
        let font: ResolvedFont
        let glyph: CGGlyph
    }

    /// The glyph of `cluster`, numbered now if it is new (0 once all 65,535 are taken).
    static func glyph(for cluster: String) -> CGGlyph {
        if let glyph = numbers[cluster] { return glyph }
        guard !cluster.isEmpty, clusters.count <= Int(CGGlyph.max) else { return 0 }
        let glyph = CGGlyph(clusters.count)
        clusters.append(cluster)
        numbers[cluster] = glyph
        return glyph
    }

    static func cluster(of glyph: CGGlyph) -> String? {
        Int(glyph) > 0 && Int(glyph) < clusters.count ? clusters[Int(glyph)] : nil
    }

    /// The outline of `glyph` in `font`, read back from the page once per font and glyph.
    static func outline(_ font: CTFont, _ glyph: CGGlyph) -> CGPath? {
        guard let cluster = cluster(of: glyph) else { return nil }
        let key = OutlineKey(font: font.resolved, glyph: glyph)
        if let path = outlines[key] { return path }
        guard let path = readOutline(cluster, font) else { return nil }
        outlines[key] = path
        return path
    }

    /// Draws `cluster` with room around it, reads which pixels it covers and makes them a path:
    /// each row's covered stretches, joined with the same stretch on the rows under it.
    static func readOutline(_ cluster: String, _ font: CTFont) -> CGPath? {
        let size = font.pointSize
        // Room for overhangs past the advance and the line's metrics; finer pixels for small type.
        let scale: CGFloat = size < 32 ? 2 : 1
        let pad = (size / 2).rounded(.up)
        let width = (CGFloat(cluster.utf16.count) * size * 1.5 + pad * 2).rounded(.up)
        let height = (size * 2 + pad * 2).rounded(.up)
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        let renderer = UIGraphicsImageRenderer(bounds: CGRect(x: 0, y: 0, width: width, height: height), format: format)
        let image = renderer.image { _ in
            NSAttributedString(string: cluster, attributes: [.font: font, .foregroundColor: UIColor.black])
                .draw(at: CGPoint(x: pad, y: pad))
        }
        guard let png = image.pngData(), let mask = _PNGAlphaMask(png: Array(png)) else { return nil }
        let baseline = pad + font.ascender
        let pixel = 1 / scale
        let path = CGMutablePath()
        // Stretches still growing downwards, by their columns, with the row each began on.
        var open: [ClosedRange<Int>: Int] = [:]
        var lastRow = -1
        func close(_ columns: ClosedRange<Int>, from top: Int, to bottom: Int) {
            // Pixel rows top...bottom, in Core Text's space: y up from the baseline.
            let x = CGFloat(columns.lowerBound) * pixel - pad
            let w = CGFloat(columns.count) * pixel
            let yTop = baseline - CGFloat(top) * pixel
            let yBottom = baseline - CGFloat(bottom + 1) * pixel
            path.addRect(CGRect(x: x, y: yBottom, width: w, height: yTop - yBottom))
        }
        var rowRuns: [ClosedRange<Int>] = []
        func finishRow(_ row: Int) {
            var next: [ClosedRange<Int>: Int] = [:]
            for columns in rowRuns { next[columns] = open[columns] ?? row }
            for (columns, top) in open where next[columns] == nil { close(columns, from: top, to: row - 1) }
            open = next
            rowRuns = []
        }
        for run in mask.coveredRuns() {
            if run.row != lastRow {
                if lastRow >= 0 {
                    finishRow(lastRow)
                    // A row with nothing covered between closes everything open.
                    if run.row > lastRow + 1 { finishRow(lastRow + 1) }
                }
                lastRow = run.row
            }
            rowRuns.append(run.start...(run.end - 1))
        }
        if lastRow >= 0 {
            finishRow(lastRow)
            finishRow(lastRow + 1)
        }
        return path
    }
}

/// The font files read so far (registered or made into a `CGFont`), by their PostScript, full
/// and family names: their `cmap` says which characters a font has glyphs for.
enum _FontFiles {
    nonisolated(unsafe) private static var fonts: [String: CGFont] = [:]

    static func remember(_ font: CGFont) {
        for name in [font.postScriptName, font.fullName, font.familyName] {
            if let name, !name.isEmpty { fonts[name] = font }
        }
    }

    /// The file of `font`, when it was read.
    static func file(of font: CTFont) -> CGFont? { fonts[font.fontName] ?? fonts[font.familyName] }
}

/// The glyphs of `range` of the run (a length of 0 runs to the end of the run): one for each
/// grapheme cluster.
public func CTRunGetGlyphs(_ run: CTRun, _ range: CFRange, _ buffer: UnsafeMutablePointer<CGGlyph>) {
    let indices = run.run.indices
    let units = Array(run.run.text.utf16)
    let start = run.run.location
    let clusters = _clusterRange(run, range).map { index -> String in
        let from = max(0, min(units.count, indices[index] - start))
        let to = index + 1 < indices.count ? max(from, min(units.count, indices[index + 1] - start)) : units.count
        return String(decoding: units[from..<to], as: UTF16.self)
    }
    let glyphs = MainActor.assumeIsolated { clusters.map(_GlyphTable.glyph(for:)) }
    for (offset, glyph) in glyphs.enumerated() { buffer[offset] = glyph }
}

/// Core Text may give no pointer to a run's glyphs; read them with `CTRunGetGlyphs`.
public func CTRunGetGlyphsPtr(_ run: CTRun) -> UnsafePointer<CGGlyph>? { nil }

/// The glyphs of `count` UTF-16 code units: a surrogate pair's glyph on its first unit and 0 on
/// the second, as Core Text's. True when every character has a glyph. A character the font's
/// file has no glyph for (its `cmap`, for a font read from a file) gets 0; the page's fonts
/// can't be asked, so for them every character has one.
@discardableResult
public func CTFontGetGlyphsForCharacters(_ font: CTFont, _ characters: UnsafePointer<UniChar>,
                                         _ glyphs: UnsafeMutablePointer<CGGlyph>, _ count: CFIndex) -> Bool {
    // Each character as (its first unit's index, its text).
    var characterStarts: [(Int, String)] = []
    var index = 0
    while index < count {
        let unit = characters[index]
        let pair = (0xD800...0xDBFF).contains(unit) && index + 1 < count && (0xDC00...0xDFFF).contains(characters[index + 1])
        characterStarts.append((index, String(decoding: pair ? [unit, characters[index + 1]] : [unit], as: UTF16.self)))
        if pair { glyphs[index + 1] = 0 }
        index += pair ? 2 : 1
    }
    let file = _FontFiles.file(of: font)
    let texts = characterStarts.map { start in
        // A character the font's file doesn't cover is left out ("" is no glyph).
        guard let file, let scalar = start.1.unicodeScalars.first, file._glyphIndex(for: scalar) == 0 else { return start.1 }
        return ""
    }
    let numbered = MainActor.assumeIsolated { texts.map(_GlyphTable.glyph(for:)) }
    for ((start, _), glyph) in zip(characterStarts, numbered) { glyphs[start] = glyph }
    return !numbered.contains(0)
}

/// The outline of `glyph` in `font`, transformed by `matrix`: nil for a glyph this font never
/// gave, or with no page to draw it on.
public func CTFontCreatePathForGlyph(_ font: CTFont, _ glyph: CGGlyph, _ matrix: UnsafePointer<CGAffineTransform>?) -> CGPath? {
    guard let outline = MainActor.assumeIsolated({ _GlyphTable.outline(font, glyph) }) else { return nil }
    guard let matrix else { return outline }
    return outline.copy(using: matrix) ?? outline
}

/// The clusters `range` covers (a length of 0 runs to the end of the run).
func _clusterRange(_ run: CTRun, _ range: CFRange) -> Range<Int> {
    let count = run.run.advances.count
    let start = min(max(0, range.location), count)
    let end = range.length > 0 ? min(count, start + range.length) : count
    return start..<end
}
#endif
