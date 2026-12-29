// Text under height pressure: a paragraph proposed less height than its lines need keeps
// floor(height / line pitch) lines, at least one, and truncates the last (measured 2026-09-04,
// applied 2026-09-05). The stack fixtures measure how SwiftUI shares height with flexible texts
// and Spacers (Docs/elements/Text.md, Layout.md).
import SwiftUI
import FixtureKit

public enum TextPressureFixtures {
    static let paragraph = "Layout must wrap this sentence onto several lines inside a narrow frame."

    public static let heights = Fixture("pressure/heights", size: CGSize(width: 760, height: 200), content: {
        HStack(alignment: .top, spacing: 10) {
            ForEach([8, 20, 32, 40, 48, 70], id: \.self) { height in
                Text(paragraph).probe("t\(height)").frame(width: 110, height: CGFloat(height), alignment: .topLeading).probe("h\(height)")
            }
        }
        .probe("row")
    })

    /// A stack taller than its window: the flexible text gives up lines.
    public static let overflow = Fixture("pressure/overflow", size: CGSize(width: 200, height: 120), content: {
        VStack(spacing: 8) {
            Color.red.frame(height: 40).probe("top")
            Text(paragraph).frame(width: 150, alignment: .leading).probe("text")
            Color.blue.frame(height: 40).probe("bottom")
        }
        .probe("stack")
    })

    /// How a VStack shares height with a wrapped text (4 lines, 64 pt at 150 wide) between two
    /// 40 pt colours: windows that fit, that squeeze the text, and with a Spacer.
    @MainActor static func column(spacer: Bool) -> some View {
        VStack(spacing: 0) {
            Color.red.frame(height: 40).probe("top")
            Text(paragraph).frame(width: 150, alignment: .leading).probe("text")
            if spacer { Spacer().probe("spacer") }
            Color.blue.frame(height: 40).probe("bottom")
        }
        .probe("stack")
    }

    public static let stackFits = Fixture("pressure/stack-fits", size: CGSize(width: 200, height: 200), content: { column(spacer: false) })
    public static let stackTight = Fixture("pressure/stack-tight", size: CGSize(width: 200, height: 130), content: { column(spacer: false) })
    public static let stackSpacerFits = Fixture("pressure/stack-spacer-fits", size: CGSize(width: 200, height: 200), content: { column(spacer: true) })
    public static let stackSpacerTight = Fixture("pressure/stack-spacer-tight", size: CGSize(width: 200, height: 130), content: { column(spacer: true) })

    /// Two wrapped texts sharing a short window: which one gives up lines.
    public static let twoTexts = Fixture("pressure/two-texts", size: CGSize(width: 300, height: 90), content: {
        VStack(spacing: 0) {
            Text(paragraph).frame(width: 150, alignment: .leading).probe("first")
            Text("Short second text that wraps twice here").frame(width: 150, alignment: .leading).probe("second")
        }
        .probe("stack")
    })

    /// A text in a row: the HStack proposes the window height.
    public static let rowTight = Fixture("pressure/row-tight", size: CGSize(width: 300, height: 50), content: {
        HStack(spacing: 0) {
            Color.red.frame(width: 40).probe("left")
            Text(paragraph).frame(width: 150, alignment: .leading).probe("text")
        }
        .probe("row")
    })

    static let shortText = "Short second text that wraps twice here"

    public static let twoTextsSwapped = Fixture("pressure/two-texts-swapped", size: CGSize(width: 300, height: 90), content: {
        VStack(spacing: 0) {
            Text(shortText).frame(width: 150, alignment: .leading).probe("second")
            Text(paragraph).frame(width: 150, alignment: .leading).probe("first")
        }
        .probe("stack")
    })

    public static let threeTexts = Fixture("pressure/three-texts", size: CGSize(width: 300, height: 100), content: {
        VStack(spacing: 0) {
            Text(paragraph).frame(width: 150, alignment: .leading).probe("a")
            Text(shortText).frame(width: 150, alignment: .leading).probe("b")
            Text(paragraph).frame(width: 150, alignment: .leading).probe("c")
        }
        .probe("stack")
    })

    @MainActor static func spacerColumn(minLength: CGFloat?) -> some View {
        VStack(spacing: 0) {
            Color.red.frame(height: 40).probe("top")
            Text(paragraph).frame(width: 150, alignment: .leading).probe("text")
            Spacer(minLength: minLength).probe("spacer")
            Color.blue.frame(height: 40).probe("bottom")
        }
        .probe("stack")
    }

    public static let spacerMin0 = Fixture("pressure/spacer-min0", size: CGSize(width: 200, height: 130), content: { spacerColumn(minLength: 0) })
    public static let spacerMin30 = Fixture("pressure/spacer-min30", size: CGSize(width: 200, height: 130), content: { spacerColumn(minLength: 30) })
    public static let spacerRoomy = Fixture("pressure/spacer-roomy", size: CGSize(width: 200, height: 150), content: { spacerColumn(minLength: nil) })

    /// The text alone under a squeeze: what it answers to a stack's proposal of exactly 25 and 45.
    public static let alone25 = Fixture("pressure/alone25", size: CGSize(width: 300, height: 25), content: {
        VStack(spacing: 0) { Text(paragraph).frame(width: 150, alignment: .leading).probe("text") }.probe("stack")
    })
    public static let alone45 = Fixture("pressure/alone45", size: CGSize(width: 300, height: 45), content: {
        VStack(spacing: 0) { Text(paragraph).frame(width: 150, alignment: .leading).probe("text") }.probe("stack")
    })

    /// Which lines stay under a height, by each line's own fonts and the line spacing: line k
    /// stays from the pitches before it plus its own unrounded line (two body lines with 2 pt
    /// spacing from 38.62, a caption under a title from 47.78, all five title3 lines from 118).
    /// (name, parts as (lines, style, design), line spacing, frame height)
    public static let lineFontCases: [(String, [(Int, String, String)], CGFloat, CGFloat)] = [
        ("bodyOne", [(5, "body", "default")], 2, 38.5), ("bodyTwo", [(5, "body", "default")], 2, 38.75),
        ("underTitleOne", [(1, "title", "default"), (4, "caption", "default")], 0, 47.5), ("underTitleTwo", [(1, "title", "default"), (4, "caption", "default")], 0, 48),
        ("titleBetween", [(2, "caption", "default"), (1, "title", "default"), (2, "caption", "default")], 0, 65),
        ("title3Four", [(5, "title3", "default")], 0, 117.75), ("title3Five", [(5, "title3", "default")], 0, 118),
        ("serifTwo", [(5, "body", "serif")], 2, 39.25),
    ]
    /// The strings of a case's parts: every line "Hxg", a line break after each but the last.
    public static func lineFontStrings(_ parts: [(Int, String, String)]) -> [String] {
        parts.enumerated().map { index, part in
            Array(repeating: "Hxg", count: part.0).joined(separator: "\n") + (index < parts.count - 1 ? "\n" : "")
        }
    }
    @MainActor static func lineFontText(_ parts: [(Int, String, String)]) -> Text {
        var text: Text?
        for (part, string) in zip(parts, lineFontStrings(parts)) {
            let style: Font.TextStyle = part.1 == "title" ? .title : part.1 == "title3" ? .title3 : part.1 == "caption" ? .caption : .body
            let piece = Text(string).font(.system(style, design: part.2 == "serif" ? .serif : .default))
            text = text.map { $0 + piece } ?? piece
        }
        return text ?? Text("")
    }
    public static let lineFonts = Fixture("pressure/line-fonts", size: CGSize(width: 520, height: 160), content: {
        HStack(alignment: .top, spacing: 10) {
            ForEach(Array(lineFontCases.enumerated()), id: \.offset) { _, item in
                lineFontText(item.1).lineSpacing(item.2).fixedSize(horizontal: true, vertical: false).probe(item.0)
                    .frame(height: item.3, alignment: .top).background(Color.yellow.opacity(0.3)).probe(item.0 + "Frame")
            }
        }
    })

    public static let all: [Fixture] = [heights, lineFonts, overflow, stackFits, stackTight, stackSpacerFits, stackSpacerTight, twoTexts, rowTight,
                                        twoTextsSwapped, threeTexts, spacerMin0, spacerMin30, spacerRoomy, alone25, alone45]
}
