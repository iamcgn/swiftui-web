import SwiftUI
import FixtureKit

/// Phase 2 Text completeness: concatenation with mixed styles, lineLimit, truncationMode,
/// multilineTextAlignment, lineSpacing, wrapped paragraphs and baseline alignment of wrapped text.
extension TextFixtures {
    typealias R = TextMetricsRequests

    public static let concatenation = Fixture("text/concatenation", size: CGSize(width: 400, height: 300)) {
        VStack(alignment: .leading, spacing: 0) {
            (Text("Hello, ").bold() + Text("World")).probe("boldPlain")
            (Text("Big ").font(.largeTitle) + Text("small")).probe("mixedSize")
            (Text("Red ").foregroundColor(.red) + Text("Blue").foregroundColor(.blue)).probe("colors")
            (Text("Title ") + Text("italic").italic()).font(.title).probe("titleItalic")
            VStack(alignment: .leading, spacing: 0) {
                (Text("Env ") + Text("bold").bold()).probe("envBold")
            }
            .font(.title)
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                (Text("Big ").font(.largeTitle) + Text("small")).probe("mixedBaseline")
                Color.red.frame(width: 10, height: 10).probe("baselineBox")
            }
            (Text(R.richParagraphHead).bold() + Text(R.richParagraphTail))
                .frame(width: 150, alignment: .topLeading).probe("wrappedRich")
        }
        .probe("column")
    }

    public static let lineLimit = Fixture("text/line-limit", size: CGSize(width: 400, height: 420)) {
        VStack(alignment: .leading, spacing: 0) {
            Text(R.paragraph).lineLimit(1).probe("limit1").frame(width: 150, alignment: .topLeading)
            Text(R.paragraph).lineLimit(2).probe("limit2").frame(width: 150, alignment: .topLeading)
            Text(R.paragraph).lineLimit(3).probe("limit3").frame(width: 150, alignment: .topLeading)
            Text(R.paragraph).lineLimit(10).probe("limit10").frame(width: 150, alignment: .topLeading)
            Text(R.paragraph).lineLimit(...2).probe("upTo2").frame(width: 150, alignment: .topLeading)
            Text(R.paragraph).lineLimit(1...3).probe("range1to3").frame(width: 150, alignment: .topLeading)
            Text("Hello").lineLimit(1).probe("short")
            Text("Hello").lineLimit(2, reservesSpace: true).probe("reserved2")
            Text("Hello").lineLimit(2...4).probe("range2to4")
            Text("Hello").lineLimit(3...).probe("atLeast3")
        }
        .probe("column")
    }

    public static let truncation = Fixture("text/truncation", size: CGSize(width: 400, height: 200)) {
        VStack(alignment: .leading, spacing: 0) {
            Text(R.paragraph).lineLimit(1).truncationMode(.head).probe("head").frame(width: 150, alignment: .topLeading)
            Text(R.paragraph).lineLimit(1).truncationMode(.middle).probe("middle").frame(width: 150, alignment: .topLeading)
            Text(R.paragraph).lineLimit(1).truncationMode(.tail).probe("tail").frame(width: 150, alignment: .topLeading)
            Text(R.paragraph).lineLimit(1).probe("wide").frame(width: 260, alignment: .topLeading)
            Text(R.paragraph).lineLimit(2).truncationMode(.middle).probe("middle2").frame(width: 150, alignment: .topLeading)
            Text("Hello").truncationMode(.head).probe("fits")
        }
        .probe("column")
    }

    public static let alignment = Fixture("text/alignment", size: CGSize(width: 400, height: 300)) {
        VStack(spacing: 0) {
            Text(R.paragraph).multilineTextAlignment(.leading).probe("leading").frame(width: 200, alignment: .top)
            Text(R.paragraph).multilineTextAlignment(.center).probe("center").frame(width: 200, alignment: .top)
            Text(R.paragraph).multilineTextAlignment(.trailing).probe("trailing").frame(width: 200, alignment: .top)
            Text(R.newlineShort).multilineTextAlignment(.trailing).probe("newline")
            Text(R.newlineShort).multilineTextAlignment(.center).probe("newlineCenter")
            Text("Hi").multilineTextAlignment(.trailing).probe("single").frame(width: 200, alignment: .leading)
        }
        .probe("column")
    }

    public static let lineSpacing = Fixture("text/line-spacing", size: CGSize(width: 400, height: 320)) {
        VStack(alignment: .leading, spacing: 0) {
            Text(R.paragraph).lineSpacing(4).probe("s4").frame(width: 150, alignment: .topLeading)
            Text(R.paragraph).lineSpacing(10).probe("s10").frame(width: 150, alignment: .topLeading)
            Text(R.paragraph).font(.body).lineSpacing(4).probe("bodyS4").frame(width: 150, alignment: .topLeading)
            Text("Hello").lineSpacing(10).probe("single")
        }
        .probe("column")
    }

    public static let paragraphs = Fixture("text/paragraphs", size: CGSize(width: 400, height: 420)) {
        VStack(alignment: .leading, spacing: 0) {
            // 134 fits the drawn width of "Layout must wrap this" (133.5) but not its trailing space (137).
            Text(R.paragraph).probe("hanging").frame(width: 134, alignment: .topLeading)
            Text(R.paragraph).probe("w100").frame(width: 100, alignment: .topLeading)
            Text(R.paragraph).probe("w300").frame(width: 300, alignment: .topLeading)
            Text(R.longWord).probe("longWord").frame(width: 60, alignment: .topLeading)
            Text(R.twoParagraphs).probe("twoFree")
            Text(R.twoParagraphs).probe("twoWrapped").frame(width: 220, alignment: .topLeading)
            Text(R.paragraph).font(.title).probe("titleWrap").frame(width: 300, alignment: .topLeading)
        }
        .probe("column")
    }

    public static let baselineWrapped = Fixture("text/baseline-wrapped", size: CGSize(width: 400, height: 200)) {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .lastTextBaseline, spacing: 0) {
                Text(R.paragraph).probe("lastWrapped").frame(width: 120, alignment: .topLeading)
                Text("End").font(.largeTitle).probe("lastEnd")
                Color.red.frame(width: 10, height: 10).probe("lastBox")
            }
            .probe("last")
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text(R.paragraph).probe("firstWrapped").frame(width: 120, alignment: .topLeading)
                Text("End").font(.largeTitle).probe("firstEnd")
                Color.red.frame(width: 10, height: 10).probe("firstBox")
            }
            .probe("first")
        }
        .probe("column")
    }

    /// The sizes `minimumScaleFactor` settles on (`text/fit-sizes`): one line in narrowing
    /// frames with a low minimum. The narrower frames, the other font sizes and the higher
    /// minimums are in `FitSizesTests`: Chromium spaces their letters differently (Docs/elements/Text.md).
    public static let fitSizesString = "The quick brown fox jumps over the lazy dog and runs far away"
    public static let fitSizesWidths: [CGFloat] = [380, 340, 300, 260, 200]
    public static let fitSizes = Fixture("text/fit-sizes", size: CGSize(width: 420, height: 240)) {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(fitSizesWidths, id: \.self) { width in
                Text(fitSizesString).lineLimit(1).minimumScaleFactor(0.1).probe("w\(Int(width))").frame(width: width, alignment: .topLeading)
            }
        }
        .probe("column")
    }

    /// Two fonts on a line: the baseline of the one with the most above it, the bottom of the
    /// one with the most below it (caption beside 13 pt: 17 tall, where the taller line is 16).
    public static let mixedLinePairs: [(String, String, CGFloat?, String, CGFloat?)] = [
        ("captionSys13", "caption", nil, "", 13), ("titleSys32", "title", nil, "", 32), ("sys32LargeTitle", "", 32, "largeTitle", nil),
        ("footnoteSys13", "footnote", nil, "", 13), ("bodyTitle3", "body", nil, "title3", nil), ("captionCallout", "caption", nil, "callout", nil),
        ("sys20Title2", "", 20, "title2", nil), ("bodyCaption", "body", nil, "caption", nil),
    ]
    static func mixedFont(_ style: String, _ size: CGFloat?) -> Font {
        if let size { return .system(size: size) }
        switch style {
        case "largeTitle": return .largeTitle
        case "title": return .title
        case "title2": return .title2
        case "title3": return .title3
        case "callout": return .callout
        case "footnote": return .footnote
        case "caption": return .caption
        default: return .body
        }
    }
    public static let mixedLines = Fixture("text/mixed-lines", size: CGSize(width: 420, height: 260)) {
        HStack(alignment: .top, spacing: 24) {
            ForEach(0..<2, id: \.self) { column in
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(mixedLinePairs.enumerated()).filter { $0.offset % 2 == column }, id: \.offset) { _, pair in
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            (Text("Hxg ").font(mixedFont(pair.1, pair.2)) + Text("Hxg").font(mixedFont(pair.3, pair.4))).probe(pair.0)
                            Color.red.frame(width: 6, height: 6).probe(pair.0 + "Box")
                        }
                        .background(Color.yellow.opacity(0.3))
                    }
                }
            }
        }
    }

    /// Lines after the first: unrounded pitches, baselines and totals rounded up to the half
    /// point (three body lines with 2 pt spacing are 59 tall, the last baseline 55 down).
    public static let lineStackCases: [(String, String, Int, CGFloat)] = [
        ("body3s2", "body", 3, 2), ("body5s2", "body", 5, 2), ("title2s2", "title2", 2, 2), ("title2x3s7", "title2", 3, 7),
        ("largeTitle2s2", "largeTitle", 2, 2), ("callout3s1", "callout", 3, 1), ("caption3s3", "caption", 3, 3.5), ("title2lines", "title", 2, 3.5),
    ]
    static func lineStackText(_ count: Int) -> String { Array(repeating: "Hxg", count: count).joined(separator: "\n") }
    public static let lineStack = Fixture("text/line-stack", size: CGSize(width: 420, height: 300)) {
        HStack(alignment: .top, spacing: 14) {
            ForEach(Array(lineStackCases.enumerated()), id: \.offset) { _, item in
                HStack(alignment: .lastTextBaseline, spacing: 2) {
                    Text(lineStackText(item.2)).font(mixedFont(item.1, nil)).lineSpacing(item.3).probe(item.0)
                    Color.red.frame(width: 4, height: 4).probe(item.0 + "Box")
                }
                .background(Color.yellow.opacity(0.3))
            }
        }
    }

    /// Lines after the first in the serif design and with a weight: New York's pitch is its
    /// ascent, descent and leading, and a whole-point line (title3) ends by its rounded height.
    /// (name, style, design, bold, lines, spacing)
    public static let designLineCases: [(String, String, String, Bool, Int, CGFloat)] = [
        ("serifBody5s2", "body", "serif", false, 5, 2), ("serifLarge2", "largeTitle", "serif", false, 2, 0), ("serifTitle3s2", "title", "serif", false, 3, 2),
        ("serifTitle3x3", "title3", "serif", false, 3, 0), ("serifCaption5s2", "caption", "serif", false, 5, 2),
        ("title3s3", "title3", "default", false, 2, 3.5), ("title3bold5", "title3", "default", true, 5, 0), ("monoBody3s2", "body", "monospaced", false, 3, 2),
    ]
    static func designLineFont(_ style: String, _ design: String, _ bold: Bool) -> Font {
        let textStyle: Font.TextStyle = style == "largeTitle" ? .largeTitle : style == "title" ? .title : style == "title3" ? .title3 : style == "caption" ? .caption : .body
        let fontDesign: Font.Design = design == "serif" ? .serif : design == "monospaced" ? .monospaced : .default
        return .system(textStyle, design: fontDesign, weight: bold ? .bold : nil)
    }
    public static let designLines = Fixture("text/design-lines", size: CGSize(width: 420, height: 300)) {
        HStack(alignment: .top, spacing: 12) {
            ForEach(Array(designLineCases.enumerated()), id: \.offset) { _, item in
                HStack(alignment: .lastTextBaseline, spacing: 2) {
                    Text(lineStackText(item.4)).font(designLineFont(item.1, item.2, item.3)).lineSpacing(item.5).probe(item.0)
                    Color.red.frame(width: 4, height: 4).probe(item.0 + "Box")
                }
                .background(Color.yellow.opacity(0.3))
            }
        }
    }

    /// Stack distances around a text of several fonts: the font with the lowest baseline gives
    /// them, moved by the deepest descent (caption with 13 pt: 8.818 below, 5.409 above).
    public static let mixedSpacing = Fixture("text/mixed-spacing", size: CGSize(width: 420, height: 300)) {
        HStack(alignment: .top, spacing: 12) {
            ForEach(Array(mixedLinePairs.prefix(3).enumerated()) + [(3, mixedLinePairs[7])], id: \.0) { _, pair in
                VStack(alignment: .leading) {
                    Color.red.frame(width: 20, height: 10).probe(pair.0 + "Top")
                    (Text("Hxg ").font(mixedFont(pair.1, pair.2)) + Text("Hxg").font(mixedFont(pair.3, pair.4))).probe(pair.0)
                    Color.red.frame(width: 20, height: 10).probe(pair.0 + "Mid")
                    Text("Hxg").font(.body).probe(pair.0 + "Body")
                    (Text("Hxg ").font(mixedFont(pair.1, pair.2)) + Text("Hxg").font(mixedFont(pair.3, pair.4))).probe(pair.0 + "Low")
                }
            }
            VStack(alignment: .leading) {
                Color.red.frame(width: 20, height: 10).probe("twoTop")
                (Text("Hxg\n").font(.title) + Text("Hxg").font(.caption)).probe("two")
                Color.red.frame(width: 20, height: 10).probe("twoMid")
                Text("Hxg").font(.body).probe("twoBody")
                (Text("Hxg\n").font(.caption) + Text("Hxg").font(.system(size: 13))).probe("twoLow")
            }
        }
    }

    public static let completeness: [Fixture] = [fit, concatenation, lineLimit, truncation, alignment, lineSpacing, paragraphs, baselineWrapped, fitSizes, mixedLines, lineStack, mixedSpacing, designLines]

    /// `minimumScaleFactor` and `allowsTightening`: the sample shrunk into narrowing frames at
    /// two factors, with and without a line limit, a title, and tightening alone and combined.
    public static let fit = Fixture("text/fit", size: CGSize(width: 400, height: 520)) {
        VStack(alignment: .leading, spacing: 0) {
            ForEach([120, 100, 80, 60, 40], id: \.self) { width in
                Text(R.sample).lineLimit(1).minimumScaleFactor(0.5).probe("fit\(width)").frame(width: CGFloat(width), alignment: .topLeading)
            }
            ForEach([100, 80, 60], id: \.self) { width in
                Text(R.sample).lineLimit(1).minimumScaleFactor(0.8).probe("fit8_\(width)").frame(width: CGFloat(width), alignment: .topLeading)
            }
            Text(R.sample).minimumScaleFactor(0.5).probe("wrap80").frame(width: 80, alignment: .topLeading)
            Text(R.sample).lineLimit(2).minimumScaleFactor(0.5).probe("twoLines60").frame(width: 60, alignment: .topLeading)
            Text(R.sample).font(.title).lineLimit(1).minimumScaleFactor(0.5).probe("title100").frame(width: 100, alignment: .topLeading)
            ForEach([116, 112, 108, 100], id: \.self) { width in
                Text(R.sample).lineLimit(1).allowsTightening(true).probe("tight\(width)").frame(width: CGFloat(width), alignment: .topLeading)
            }
            Text(R.sample).lineLimit(1).allowsTightening(true).minimumScaleFactor(0.5).probe("both100").frame(width: 100, alignment: .topLeading)
            Text(R.paragraph).lineLimit(2).allowsTightening(true).probe("tightPara").frame(width: 150, alignment: .topLeading)
        }
        .probe("column")
    }
}
