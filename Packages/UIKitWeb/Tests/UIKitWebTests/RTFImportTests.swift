// RTF documents (Drawing/RTFImport.swift): the font and colour tables, character and paragraph
// formatting, groups restoring what they changed, skipped destinations, special characters,
// Unicode escapes with their fallbacks, code-page bytes, HYPERLINK fields and the title, as a
// Cocoa-written document holds them.
import Testing
import UIKit
@testable import UIKitWebCore

@Suite struct RTFImportTests {
    /// The RTF reader behind `NSAttributedString(data:options:documentAttributes:)`. Called
    /// directly because on macOS AppKit's document types share the initializer's names.
    static func read(_ rtf: String) -> (NSAttributedString, String?) {
        var importer = RTFImport(defaults: [:])
        let text = importer.read(rtf)
        return (text, importer.title)
    }

    static func attributes(_ text: NSAttributedString, at word: String) -> [NSAttributedString.Key: Any] {
        let string = text.string
        guard let found = string.range(of: word) else { return [:] }
        return text.attributes(at: string.utf16.distance(from: string.utf16.startIndex, to: found.lowerBound), effectiveRange: nil)
    }

    /// As TextEdit saves a document: Cocoa's header, two fonts, a colour table with the automatic
    /// colour first, an ignorable expanded table, and formatting that groups undo.
    static let document = #"""
    {\rtf1\ansi\ansicpg1252\cocoartf2761
    \cocoatextscaling0\cocoaplatform0{\fonttbl\f0\fswiss\fcharset0 Helvetica;\f1\fnil\fcharset0 Menlo-Bold;}
    {\colortbl;\red255\green255\blue255;\red255\green0\blue0;}
    {\*\expandedcolortbl;;\csgenericrgb\c100000\c0\c0;}
    {\info{\title Shopping list}{\author Someone}}
    \paperw11900\paperh16840\margl1440\margr1440\vieww11520\viewh8400\viewkind0
    \pard\tx566\pardirnatural\partightenfactor0

    \f0\fs24 \cf0 Plain {\b bold} {\i slant} {\ul under}\ulnone  {\strike gone} \cf2 red\cf0  {\f1\fs36 code}\
    after}
    """#

    @Test func charactersTakeTheirFormatting() throws {
        let (text, title) = Self.read(Self.document)
        #expect(text.string == "Plain bold slant under gone red code\nafter")
        #expect(title == "Shopping list")
        let plain = try #require(Self.attributes(text, at: "Plain")[.font] as? UIFont)
        #expect(plain.familyName == "Helvetica" && plain.pointSize == 12 && plain.weight == .regular)
        #expect(Self.attributes(text, at: "Plain")[.foregroundColor] == nil)   // the automatic colour
        #expect((Self.attributes(text, at: "bold")[.font] as? UIFont)?.weight == .bold)
        #expect((Self.attributes(text, at: "slant")[.font] as? UIFont)?.resolved.italic == true)
        #expect(Self.attributes(text, at: "under")[.underlineStyle] as? Int == NSUnderlineStyle.single.rawValue)
        #expect(Self.attributes(text, at: "gone")[.strikethroughStyle] as? Int == NSUnderlineStyle.single.rawValue)
        #expect(Self.attributes(text, at: "red")[.foregroundColor] as? UIColor == UIColor(red: 1, green: 0, blue: 0, alpha: 1))
        // A PostScript name's face: Menlo-Bold is Menlo, bold; 18 pt from \fs36.
        let code = try #require(Self.attributes(text, at: "code")[.font] as? UIFont)
        #expect(code.resolved.family == "Menlo" && code.weight == .bold && code.pointSize == 18)
        // The group ended: "after" is back to the plain run's font, with no underline.
        let after = Self.attributes(text, at: "after")
        #expect((after[.font] as? UIFont)?.pointSize == 12 && after[.underlineStyle] == nil)
    }

    @Test func paragraphsTakeTheirLayout() throws {
        let (text, _) = Self.read(#"{\rtf1\pard\qc Centred\par\pard\li720\fi-360\ri360\sb120\sa240\sl360\slmult1 Hanging\par\pard\sl-300 Exact\par\pard Plain}"#)
        #expect(text.string == "Centred\nHanging\nExact\nPlain")
        func paragraph(_ word: String) -> NSParagraphStyle? { Self.attributes(text, at: word)[.paragraphStyle] as? NSParagraphStyle }
        #expect(paragraph("Centred")?.alignment == .center)
        let hanging = try #require(paragraph("Hanging"))
        #expect(hanging.headIndent == 36 && hanging.firstLineHeadIndent == 18 && hanging.tailIndent == -18)
        #expect(hanging.paragraphSpacingBefore == 6 && hanging.paragraphSpacing == 12 && hanging.lineHeightMultiple == 1.5)
        #expect(paragraph("Exact")?.minimumLineHeight == 15 && paragraph("Exact")?.maximumLineHeight == 15)
        #expect(paragraph("Plain") == nil)   // \pard reset it
    }

    @Test func specialCharactersAndEscapes() {
        // \u with its fallback dropped (\uc1, the default), a surrogate pair, \uc0, a code-page
        // byte, the escaped braces and backslash, and the named characters.
        let (text, _) = Self.read(#"{\rtf1 caf\u233 e \u-10179 ?\u-8704 ?{\uc0 \u8217 }s \'93q\'94 \{\}\\ a\tab b\line c\~d\emdash e\bullet}"#)
        #expect(text.string == "café 😀’s “q” {}\\ a\tb\u{2028}c\u{00A0}d\u{2014}e\u{2022}")
    }

    @Test func linksAndSkippedDestinations() throws {
        let (text, _) = Self.read(#"{\rtf1{\stylesheet{\s0 Normal;}}{\*\unknowndest secret}{\pict\pngblip 89504e47}See {\field{\*\fldinst{HYPERLINK "https://example.com/a"}}{\fldrslt {\ul Apple}}} now}"#)
        #expect(text.string == "See Apple now")
        #expect((Self.attributes(text, at: "Apple")[.link] as? URL)?.absoluteString == "https://example.com/a")
        #expect(Self.attributes(text, at: "now")[.link] == nil)
        #expect(RTFImport.hyperlink("HYPERLINK  https://a.example/b") == URL(string: "https://a.example/b"))
        #expect(RTFImport.hyperlink(#"PAGE \* MERGEFORMAT"#) == nil)
    }

    @Test func fontNamesGiveFamiliesAndFaces() {
        #expect(RTFImport.face("Helvetica-BoldOblique") == ("Helvetica", true, true))
        #expect(RTFImport.face("Menlo-Regular") == ("Menlo", false, false))
        #expect(RTFImport.face("TimesNewRomanPSMT") == ("Times New Roman", false, false))
        #expect(RTFImport.face(".SFNS-Bold") == ("system", true, false))
        #expect(RTFImport.face(nil) == ("Helvetica", false, false))
        #expect(RTFImport.windows1252(0x80) == "€" && RTFImport.windows1252(0xE9) == "é")
    }
}
