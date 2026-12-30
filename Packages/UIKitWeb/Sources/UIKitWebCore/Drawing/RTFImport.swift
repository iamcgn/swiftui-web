// Attributed strings read from RTF (Docs/elements/UIKit/Drawing.md, "Documents"):
// `NSAttributedString(data:options:documentAttributes:)` with `.rtf`, or a document that starts
// `{\rtf`, as TextEdit and Cocoa's writer save them. The reader follows the RTF 1.9 grammar:
// groups keep the formatting they inherit, control words change it, and destinations it does
// not show (style sheets, pictures, headers, list tables, any `\*` group it does not know) are
// skipped.
//
// What it reads: the font table (each font by name, a PostScript name's -Bold, -Italic and
// -Oblique as the face), the colour table (index 0 is the automatic colour, which sets no
// colour), `\f`, `\fs` (half-points), `\b`, `\i`, `\ul` and `\ulnone`, `\strike`, `\cf`, `\cb`
// and `\highlight`, `\up` and `\dn` (half-points of baseline offset), `\plain`; paragraphs from
// `\par` with `\pard`, `\ql`, `\qc`, `\qr`, `\qj`, `\li`, `\ri`, `\fi`, `\sb`, `\sa` and `\sl`
// with `\slmult` (twips: a twentieth of a point); `\tab`, `\line` (a line separator), `\~`,
// `\-` and `\_`; `\uN` with its `\uc` fallbacks, surrogate pairs included, and `\'hh` in the
// Windows-1252 code page; HYPERLINK fields as links over their result; and the `\info`
// group's `\title`. Text with no font is Helvetica 12, the importer's default.
//
// Not read: RTFD (its attachments), tables, lists' numbering, pictures, style sheets as
// styles, `\super` and `\sub`, character spacing and the document's page setup.
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif

struct RTFImport {
    /// Where text goes in the group being read.
    enum Destination: Equatable {
        case text, skip, fontTable, colorTable, info, title, fieldInstruction
    }

    /// The formatting a group inherits and its control words change.
    struct State {
        var destination = Destination.text
        var font: Int?
        var size: CGFloat = 12
        var bold = false
        var italic = false
        var underline = false
        var strikethrough = false
        var color = 0
        var background = 0
        var baseline: CGFloat = 0
        var link: URL?
        var alignment: NSTextAlignment?
        var leftIndent: CGFloat = 0
        var rightIndent: CGFloat = 0
        var firstIndent: CGFloat = 0
        var spaceBefore: CGFloat = 0
        var spaceAfter: CGFloat = 0
        var lineSpacing: CGFloat = 0
        var lineMultiple = false
        /// How many fallback characters follow each `\u` (`\uc`, 1 by default).
        var unicodeFallbacks = 1

        mutating func resetCharacter() {
            font = nil; size = 12; bold = false; italic = false; underline = false; strikethrough = false
            color = 0; background = 0; baseline = 0
        }

        mutating func resetParagraph() {
            alignment = nil; leftIndent = 0; rightIndent = 0; firstIndent = 0
            spaceBefore = 0; spaceAfter = 0; lineSpacing = 0; lineMultiple = false
        }

        var hasParagraphStyle: Bool {
            alignment != nil || leftIndent != 0 || rightIndent != 0 || firstIndent != 0 || spaceBefore != 0 || spaceAfter != 0 || lineSpacing != 0
        }
    }

    let defaults: [NSAttributedString.Key: Any]
    private(set) var title: String?
    private var fonts: [Int: String] = [:]
    private var colors: [UIColor?] = []
    private let output = NSMutableAttributedString(string: "")
    private var state = State()
    private var stack: [State] = []
    /// Text waiting to be written with `pendingState`'s attributes.
    private var pending = ""
    private var pendingState = State()
    // The font table entry and colour being read.
    private var fontIndex = 0
    private var fontName = ""
    private var red = 0, green = 0, blue = 0, hasComponent = false
    /// The field instruction read last (`HYPERLINK "…"`).
    private var fieldInstruction = ""
    /// A `\*` waits for the control word it marks.
    private var ignorable = false
    /// Fallback characters still to drop after a `\u`.
    private var skipFallbacks = 0
    /// A high surrogate from a `\u` waiting for its low half.
    private var highSurrogate: UInt16?

    init(defaults: [NSAttributedString.Key: Any]) {
        self.defaults = defaults
    }

    mutating func read(_ rtf: String) -> NSAttributedString {
        if let font = defaults[.font] as? UIFont { state.size = font.pointSize }
        let scalars = Array(rtf.unicodeScalars)
        var index = 0
        while index < scalars.count {
            let scalar = scalars[index]
            switch scalar {
            case "{":
                flush()
                stack.append(state)
                index += 1
            case "}":
                flush()
                endGroup()
                index += 1
            case "\\":
                index = controlWord(scalars, at: index + 1)
            case "\r", "\n":
                index += 1
            case "\t":
                text("\t")
                index += 1
            default:
                text(String(scalar))
                index += 1
            }
        }
        flush()
        return output
    }

    // MARK: Groups and destinations

    private mutating func endGroup() {
        switch state.destination {
        case .fontTable where !fontName.trimmingCharacters(in: .whitespaces).isEmpty:
            finishFont()
        default:
            break
        }
        if let previous = stack.popLast() { state = previous }
        ignorable = false
    }

    private mutating func finishFont() {
        let name = fontName.trimmingCharacters(in: .whitespaces)
        if !name.isEmpty { fonts[fontIndex] = name }
        fontName = ""
    }

    // MARK: Control words

    /// Reads the control word or symbol after a backslash at `start`; returns where reading goes on.
    private mutating func controlWord(_ s: [Unicode.Scalar], at start: Int) -> Int {
        guard start < s.count else { return start }
        guard s[start].isLetterASCII else { return controlSymbol(s, at: start) }
        var end = start
        while end < s.count, s[end].isLetterASCII { end += 1 }
        let word = String(String.UnicodeScalarView(s[start..<end]))
        var parameter: Int?
        var digitsEnd = end
        if digitsEnd < s.count, s[digitsEnd] == "-" || s[digitsEnd].asciiDigit != nil {
            var sign = 1
            if s[digitsEnd] == "-" { sign = -1; digitsEnd += 1 }
            var value = 0, sawDigit = false
            while digitsEnd < s.count, let digit = s[digitsEnd].asciiDigit {
                value = value &* 10 &+ digit
                sawDigit = true
                digitsEnd += 1
            }
            if sawDigit { parameter = sign * value } else { digitsEnd = end }
        }
        var next = digitsEnd
        if next < s.count, s[next] == " " { next += 1 }
        apply(word, parameter)
        return next
    }

    private mutating func controlSymbol(_ s: [Unicode.Scalar], at index: Int) -> Int {
        let symbol = s[index]
        switch symbol {
        case "\\", "{", "}":
            text(String(symbol))
        case "~": text("\u{00A0}")
        case "-": text("\u{00AD}")
        case "_": text("\u{2011}")
        case "*": ignorable = true
        case "\r", "\n": paragraph()
        case "'":
            guard index + 2 < s.count, let byte = UInt8(String(String.UnicodeScalarView(s[(index + 1)...(index + 2)])), radix: 16) else {
                return index + 1
            }
            text(Self.windows1252(byte))
            return index + 3
        default:
            break
        }
        return index + 1
    }

    private mutating func apply(_ word: String, _ parameter: Int?) {
        let value = parameter ?? 1
        let wasIgnorable = ignorable
        ignorable = false
        switch word {
        // Destinations.
        case "fonttbl": flush(); state.destination = .fontTable
        case "colortbl": flush(); state.destination = .colorTable; colors = []
        case "info": flush(); state.destination = .info
        case "title" where state.destination == .info: state.destination = .title; title = ""
        case "fldinst": flush(); state.destination = .fieldInstruction; fieldInstruction = ""
        case "fldrslt":
            flush()
            state.destination = .text
            state.link = Self.hyperlink(fieldInstruction)
        case "field": flush()
        case "stylesheet", "pict", "header", "headerl", "headerr", "headerf", "footer", "footerl", "footerr", "footerf",
             "footnote", "listtable", "listoverridetable", "rsidtbl", "generator", "xmlnstbl", "themedata",
             "colorschememapping", "latentstyles", "datastore", "object", "nonshppict", "author", "operator",
             "keywords", "comment", "subject", "company", "doccomm", "creatim", "revtim", "printim", "buptim":
            flush(); state.destination = .skip
        // The font table: an entry's index; its name is its text.
        case "f" where state.destination == .fontTable:
            if !fontName.trimmingCharacters(in: .whitespaces).isEmpty { finishFont() }
            fontIndex = value
            fontName = ""
        // The colour table's components.
        case "red" where state.destination == .colorTable: red = value; hasComponent = true
        case "green" where state.destination == .colorTable: green = value; hasComponent = true
        case "blue" where state.destination == .colorTable: blue = value; hasComponent = true
        // Characters.
        case "par": paragraph()
        case "line": text("\u{2028}")
        case "tab": text("\t")
        case "emdash": text("\u{2014}")
        case "endash": text("\u{2013}")
        case "bullet": text("\u{2022}")
        case "lquote": text("\u{2018}")
        case "rquote": text("\u{2019}")
        case "ldblquote": text("\u{201C}")
        case "rdblquote": text("\u{201D}")
        case "emspace": text("\u{2003}")
        case "enspace": text("\u{2002}")
        case "u":
            unicode(parameter ?? 0)
        case "uc": state.unicodeFallbacks = max(0, value)
        // Character formatting.
        case "plain": state.resetCharacter()
        case "f": state.font = value
        case "fs": state.size = CGFloat(value) / 2
        case "b": state.bold = parameter.map { $0 != 0 } ?? true
        case "i": state.italic = parameter.map { $0 != 0 } ?? true
        case "ul": state.underline = parameter.map { $0 != 0 } ?? true
        case "ulnone": state.underline = false
        case "strike": state.strikethrough = parameter.map { $0 != 0 } ?? true
        case "cf": state.color = value
        case "cb", "highlight": state.background = value
        case "up": state.baseline = CGFloat(parameter ?? 6) / 2
        case "dn": state.baseline = -CGFloat(parameter ?? 6) / 2
        // Paragraph formatting.
        case "pard": state.resetParagraph()
        case "ql": state.alignment = .left
        case "qc": state.alignment = .center
        case "qr": state.alignment = .right
        case "qj": state.alignment = .justified
        case "li": state.leftIndent = CGFloat(value) / 20
        case "ri": state.rightIndent = CGFloat(value) / 20
        case "fi": state.firstIndent = CGFloat(value) / 20
        case "sb": state.spaceBefore = CGFloat(value) / 20
        case "sa": state.spaceAfter = CGFloat(value) / 20
        case "sl": state.lineSpacing = CGFloat(parameter ?? 0)
        case "slmult": state.lineMultiple = value != 0
        default:
            // An ignorable destination this reader does not know: its whole group is skipped.
            if wasIgnorable { flush(); state.destination = .skip }
        }
    }

    // MARK: Text

    private mutating func text(_ characters: String) {
        if skipFallbacks > 0 {
            skipFallbacks -= 1
            return
        }
        switch state.destination {
        case .text:
            if !pending.isEmpty, !Self.sameRun(pendingState, state) { flush() }
            if pending.isEmpty { pendingState = state }
            pending += characters
        case .fontTable:
            for character in characters {
                if character == ";" { finishFont() } else { fontName.append(character) }
            }
        case .colorTable:
            if characters.contains(";") {
                colors.append(hasComponent ? UIColor(red: CGFloat(red) / 255, green: CGFloat(green) / 255, blue: CGFloat(blue) / 255, alpha: 1) : nil)
                red = 0; green = 0; blue = 0; hasComponent = false
            }
        case .title:
            title = (title ?? "") + characters
        case .fieldInstruction:
            fieldInstruction += characters
        case .skip, .info:
            break
        }
    }

    private mutating func paragraph() {
        skipFallbacks = 0
        text("\n")
    }

    /// A `\u` character: a UTF-16 unit as a signed 16-bit number, followed by fallbacks to drop.
    private mutating func unicode(_ value: Int) {
        let unit = UInt16(truncatingIfNeeded: value < 0 ? value + 65536 : value)
        skipFallbacks = 0
        if UTF16.isLeadSurrogate(unit) {
            highSurrogate = unit
        } else if UTF16.isTrailSurrogate(unit), let high = highSurrogate {
            highSurrogate = nil
            text(String(decoding: [high, unit], as: UTF16.self))
        } else {
            highSurrogate = nil
            text(String(decoding: [unit], as: UTF16.self))
        }
        skipFallbacks = state.unicodeFallbacks
    }

    private static func sameRun(_ a: State, _ b: State) -> Bool {
        a.font == b.font && a.size == b.size && a.bold == b.bold && a.italic == b.italic && a.underline == b.underline
            && a.strikethrough == b.strikethrough && a.color == b.color && a.background == b.background && a.baseline == b.baseline
            && a.link == b.link && a.alignment == b.alignment && a.leftIndent == b.leftIndent && a.rightIndent == b.rightIndent
            && a.firstIndent == b.firstIndent && a.spaceBefore == b.spaceBefore && a.spaceAfter == b.spaceAfter
            && a.lineSpacing == b.lineSpacing && a.lineMultiple == b.lineMultiple
    }

    private mutating func flush() {
        guard !pending.isEmpty else { return }
        output.append(NSAttributedString(string: pending, attributes: attributes(for: pendingState)))
        pending = ""
    }

    // MARK: Attributes

    func attributes(for style: State) -> [NSAttributedString.Key: Any] {
        var attributes = defaults
        let (family, faceBold, faceItalic) = Self.face(style.font.flatMap { fonts[$0] })
        let bold = style.bold || faceBold
        let weight = bold ? 700 : 400
        attributes[.font] = UIFont(resolved: ResolvedFont(family: family, size: style.size, weight: FontWeight(weight), italic: style.italic || faceItalic,
                                                          textStyle: nil, profile: "iOS"), weight: bold ? .bold : .regular)
        if let color = color(style.color) { attributes[.foregroundColor] = color }
        if let background = color(style.background) { attributes[.backgroundColor] = background }
        if style.underline { attributes[.underlineStyle] = NSUnderlineStyle.single.rawValue }
        if style.strikethrough { attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }
        if style.baseline != 0 { attributes[.baselineOffset] = style.baseline }
        if let link = style.link { attributes[.link] = link }
        if style.hasParagraphStyle {
            let paragraph = ((defaults[.paragraphStyle] as? NSParagraphStyle)?.mutableCopy() as? NSMutableParagraphStyle) ?? NSMutableParagraphStyle()
            if let alignment = style.alignment { paragraph.alignment = alignment }
            // RTF's first-line indent is from the left indent.
            paragraph.headIndent = style.leftIndent
            paragraph.firstLineHeadIndent = style.leftIndent + style.firstIndent
            if style.rightIndent != 0 { paragraph.tailIndent = -style.rightIndent }
            paragraph.paragraphSpacingBefore = style.spaceBefore
            paragraph.paragraphSpacing = style.spaceAfter
            if style.lineSpacing != 0 {
                if style.lineMultiple {
                    // `\sl` in 240ths of a line with `\slmult1`.
                    paragraph.lineHeightMultiple = abs(style.lineSpacing) / 240
                } else if style.lineSpacing > 0 {
                    paragraph.minimumLineHeight = style.lineSpacing / 20   // at least
                } else {
                    paragraph.minimumLineHeight = -style.lineSpacing / 20  // exactly
                    paragraph.maximumLineHeight = -style.lineSpacing / 20
                }
            }
            attributes[.paragraphStyle] = paragraph
        }
        return attributes
    }

    /// The colour table's colour at `index`; nil for the automatic colour (index 0, or a missing
    /// entry), which sets none.
    private func color(_ index: Int) -> UIColor? {
        guard index > 0, index < colors.count else { return nil }
        return colors[index]
    }

    /// The family a font table name draws with, and the face its PostScript suffix names:
    /// "Helvetica-Bold" is Helvetica, bold; "Menlo-Regular" is Menlo; the system font's
    /// dotted names are the system family. With no name, Helvetica.
    static func face(_ name: String?) -> (family: String, bold: Bool, italic: Bool) {
        guard var name = name?.trimmingCharacters(in: .whitespaces), !name.isEmpty else { return ("Helvetica", false, false) }
        if name.hasPrefix(".") { return ("system", name.contains("Bold"), name.contains("Italic")) }
        var bold = false, italic = false
        if let dash = name.lastIndex(of: "-") {
            let suffix = name[name.index(after: dash)...]
            bold = suffix.contains("Bold") || suffix.contains("Heavy") || suffix.contains("Black")
            italic = suffix.contains("Italic") || suffix.contains("Oblique")
            name = String(name[..<dash])
        }
        let known = ["TimesNewRomanPSMT": "Times New Roman", "TimesNewRomanPS": "Times New Roman", "ArialMT": "Arial",
                     "CourierNewPSMT": "Courier New", "CourierNewPS": "Courier New"]
        return (known[name] ?? name, bold, italic)
    }

    /// A HYPERLINK field instruction's address.
    static func hyperlink(_ instruction: String) -> URL? {
        let trimmed = instruction.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.uppercased().hasPrefix("HYPERLINK") else { return nil }
        let rest = trimmed.dropFirst("HYPERLINK".count).trimmingCharacters(in: .whitespaces)
        let address: Substring
        if rest.hasPrefix("\""), let close = rest.dropFirst().firstIndex(of: "\"") {
            address = rest[rest.index(after: rest.startIndex)..<close]
        } else {
            address = rest.split(separator: " ").first ?? ""
        }
        return address.isEmpty ? nil : URL(string: String(address))
    }

    /// A byte in the Windows-1252 code page (`\ansicpg1252`, Cocoa's), whose 0x80…0x9F hold
    /// typographic characters where Latin-1 has control codes.
    static func windows1252(_ byte: UInt8) -> String {
        let high: [UInt16] = [0x20AC, 0x81, 0x201A, 0x0192, 0x201E, 0x2026, 0x2020, 0x2021, 0x02C6, 0x2030, 0x0160, 0x2039, 0x0152, 0x8D, 0x017D, 0x8F,
                              0x90, 0x2018, 0x2019, 0x201C, 0x201D, 0x2022, 0x2013, 0x2014, 0x02DC, 0x2122, 0x0161, 0x203A, 0x0153, 0x9D, 0x017E, 0x0178]
        let code = (0x80...0x9F).contains(byte) ? high[Int(byte) - 0x80] : UInt16(byte)
        return String(decoding: [code], as: UTF16.self)
    }
}

private extension Unicode.Scalar {
    var isLetterASCII: Bool { ("a"..."z").contains(self) || ("A"..."Z").contains(self) }
    var asciiDigit: Int? { ("0"..."9").contains(self) ? Int(value - 48) : nil }
}
