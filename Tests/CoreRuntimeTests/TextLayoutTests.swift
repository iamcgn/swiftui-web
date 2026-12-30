// Phase 2 Text completeness: the greedy layouter (wrapping, character wrapping, line limit and
// truncation, line spacing, mixed fonts), the recorded-metrics key convention and concatenation.
import Testing
import SwiftUI
import SwiftUIWebHeadless

/// A synthetic measurer: every character is 10 points wide, the ellipsis 5, in every font;
/// 13 pt fonts have a 16 pt line (baseline 13), 26 pt fonts a 38 pt line (baseline 29).
private func layouter() -> TextLayouter {
    TextLayouter(
        measure: { text, _ in text.reduce(0) { $0 + ($1 == "\u{2026}" ? 5 : 10) } },
        metrics: { font in
            font.size > 13
                ? SystemFontMetrics(lineHeight: 38, baseline: 29, spacingBelow: 0, spacingAbove: 0, textToText: 0)
                : SystemFontMetrics(lineHeight: 16, baseline: 13, spacingBelow: 0, spacingAbove: 0, textToText: 0)
        })
}

private let small = ResolvedFont(family: "system", size: 13, weight: .regular, italic: false, textStyle: nil)
private let large = ResolvedFont(family: "system", size: 26, weight: .regular, italic: false, textStyle: .largeTitle)

@Suite struct TextLayoutTests {
    private func lay(_ s: String, width: CGFloat?, options: TextLayoutOptions = .default) -> TextLayout {
        layouter().layout([StyledRun(s, font: small)], options: options, width: width)
    }
    private func texts(_ layout: TextLayout) -> [String] { layout.lines.map { $0.fragments.map(\.text).joined() } }

    @Test func singleLineWhenItFits() {
        let l = lay("Hello world", width: nil)
        #expect(l.size == CGSize(width: 110, height: 16))
        #expect(l.firstBaseline == 13 && l.lastBaseline == 13)
        #expect(texts(l) == ["Hello world"])
        #expect(lay("Hello world", width: 110).lines.count == 1)
    }

    @Test func wrapsAfterSpacesCountingTheTrailingSpace() {
        // "Hello " is 60 wide, "Hello world" 110: at 100 the first line is "Hello " (reported 60).
        let l = lay("Hello world", width: 100)
        #expect(texts(l) == ["Hello", "world"])
        #expect(l.lines[0].width == 60 && l.lines[0].inkWidth == 50)
        #expect(l.size == CGSize(width: 60, height: 32))
        #expect(l.lines[1].baseline == 29)
        // At 55 the trailing space hangs beyond the proposal; the line reports the proposal.
        #expect(texts(lay("Hello world", width: 55)) == ["Hello", "world"])
        #expect(lay("Hello world", width: 55).lines[0].width == 55)
    }

    @Test func wordsWiderThanTheProposalWrapByCharacter() {
        let l = lay("Hello", width: 25)
        #expect(texts(l) == ["He", "ll", "o"])
        #expect(l.size.width == 20)
        // A zero proposal gives one character per line and reports no width.
        let zero = lay("Hello", width: 0)
        #expect(zero.lines.count == 5 && zero.size.width == 0 && zero.size.height == 80)
        // Spaces hang off the preceding character instead of taking lines of their own.
        #expect(lay("ab cd", width: 0).lines.count == 4)
    }

    @Test func twoLineParagraphsAvoidALoneLastWord() {
        // Greedy would give "aaaa bbbb cc" / "dd" (120 vs 20); moving "cc" down evens the lines out.
        let pushed = lay("aaaa bbbb cc dd", width: 125)
        #expect(texts(pushed) == ["aaaa bbbb", "cc dd"])
        #expect(pushed.lines[0].width == 100)   // "aaaa bbbb " including the hanging space
        // Greedy "aaaa bb" / "cccccccc" (70 vs 80) is already more even than "aaaa" / "bb cccccccc" (40 vs 110).
        #expect(texts(lay("aaaa bb cccccccc", width: 100)) == ["aaaa bb", "cccccccc"])
        // The pushed-down line must still fit: "cc dddddddddd" (130) does not at 125.
        #expect(texts(lay("aaaa bbbb cc dddddddddd", width: 125)) == ["aaaa bbbb cc", "dddddddddd"])
        // Only two-line paragraphs: with three lines the lone word stays.
        #expect(texts(lay("aaaa bbbb cc dd ee ff gg hhhh", width: 125)) == ["aaaa bbbb cc", "dd ee ff gg", "hhhh"])
        // Each hard-break paragraph is balanced on its own.
        #expect(texts(lay("x\naaaa bbbb cc dd", width: 125)) == ["x", "aaaa bbbb", "cc dd"])
    }

    @Test func pitchIsTheLargerOfBasePitchAndUnroundedHeightPlusSpacing() {
        // A body-like font: single line 18.5, pitch 19, unrounded 18.333.
        let body = ResolvedFont(family: "system", size: 13, weight: .regular, italic: false, textStyle: .body)
        let engine = TextLayouter(
            measure: { text, _ in CGFloat(text.count) * 10 },
            metrics: { _ in SystemFontMetrics(lineHeight: 18.5, baseline: 14, spacingBelow: 0, spacingAbove: 0, textToText: 0,
                                             linePitch: 19, unroundedLineHeight: 18 + 1.0 / 3) })
        let plain = engine.layout([StyledRun("aaaa bbbb", font: body)], options: .default, width: 60)
        #expect(plain.size.height == 37.5 && plain.lastBaseline == 33)        // 18.5 + 19, 14 + 19
        let spaced = engine.layout([StyledRun("aaaa bbbb", font: body)], options: TextLayoutOptions(lineSpacing: 4), width: 60)
        // Spacing adds to the unrounded height, and the total is rounded up to the half point:
        // 2 × 18.333 + 4 = 40.67 → 41.
        #expect(spaced.size.height == 41 && spaced.lastBaseline == 36.5)
        let barely = engine.layout([StyledRun("aaaa bbbb", font: body)], options: TextLayoutOptions(lineSpacing: 0.5), width: 60)
        #expect(barely.size.height == 37.5)                                     // 18.833 < 19: the base pitch wins
        #expect(SystemFontMetrics(lineHeight: 16, baseline: 13, spacingBelow: 0, spacingAbove: 0, textToText: 0).pitch(lineSpacing: 0.25) == 16.25)
    }

    @Test func newlinesForceBreaks() {
        let l = lay("a b\ncd", width: nil)
        #expect(texts(l) == ["a b", "cd"])
        #expect(l.lines[0].width == 30)
    }

    @Test func lineLimitTruncatesTheLastLine() {
        let s = "one two three four"   // 180 wide
        let tail = lay(s, width: 100, options: TextLayoutOptions(lineLimit: 1))
        #expect(texts(tail) == ["one two t…"])   // 9 chars (90) + 5 = 95 ≤ 100
        #expect(tail.size == CGSize(width: 95, height: 16))
        let head = lay(s, width: 100, options: TextLayoutOptions(lineLimit: 1, truncationMode: .head))
        #expect(texts(head) == ["…hree four"])
        let middle = lay(s, width: 100, options: TextLayoutOptions(lineLimit: 1, truncationMode: .middle))
        #expect(texts(middle) == ["one t…four"])
        #expect(texts(lay(s, width: 100, options: TextLayoutOptions(lineLimit: 2))) == ["one two", "three four"])   // fits exactly
        let two = lay(s, width: 95, options: TextLayoutOptions(lineLimit: 2))
        #expect(texts(two) == ["one two", "three fou…"])
        // A limit above the line count changes nothing; reservesSpace pads the height.
        #expect(lay(s, width: 100, options: TextLayoutOptions(lineLimit: 5)).lines.count == 2)
        let reserved = lay("one", width: 100, options: TextLayoutOptions(lineLimit: 3, minimumLines: 3))
        #expect(reserved.size == CGSize(width: 30, height: 48) && reserved.lines.count == 3)
        #expect(reserved.lastBaseline == 13)   // reserved lines do not move the last baseline
        // Spaces next to the ellipsis are dropped: "one two " + "…" would fit in 85, but the space goes.
        #expect(texts(lay("one two three", width: 85, options: TextLayoutOptions(lineLimit: 1))) == ["one two…"])
        #expect(lay("one two three", width: 85, options: TextLayoutOptions(lineLimit: 1)).size.width == 75)
        #expect(texts(lay("one two three", width: 85, options: TextLayoutOptions(lineLimit: 1, truncationMode: .head))) == ["…wo three"])   // "…" + "wo three" = 85
    }

    @Test func lineSpacingAddsToThePitch() {
        let l = lay("Hello world", width: 100, options: TextLayoutOptions(lineSpacing: 4))
        #expect(l.size.height == 36)   // 16 + 4 + 16
        #expect(l.lines[1].baseline == 33)   // 13 + (16 + 4)
    }

    /// `_lineHeightMultiple` (Mlem's name labels): each line is that multiple of its natural
    /// height, the difference taken off its top, so the baseline moves by it; line spacing
    /// still adds to the pitch.
    @Test func lineHeightMultipleScalesEachLineFromTheTop() {
        var tight = TextLayoutOptions()
        tight.lineHeightMultiple = 0.75
        let l = lay("Hello world", width: 100, options: tight)
        #expect(l.size.height == 24)   // two 12 pt lines (16 × 0.75)
        #expect(l.lines.map(\.baseline) == [9, 21])   // 13 − 4, then a 12 pt pitch below
        let one = lay("Hello", width: nil, options: tight)
        #expect(one.size == CGSize(width: 50, height: 12) && one.firstBaseline == 9)
        var loose = TextLayoutOptions(lineSpacing: 4)
        loose.lineHeightMultiple = 1.5
        let spaced = lay("Hello world", width: 100, options: loose)
        #expect(spaced.size.height == 52 && spaced.lines.map(\.baseline) == [21, 49])   // 24 + 4 + 24
        // The multiple is part of a recording's key.
        let body = ResolvedFont(family: "system", size: 13, weight: .regular, italic: false, textStyle: .body)
        #expect(TextMetricsKey.make(runs: [StyledRun("Hi", font: body)], options: tight, width: nil) == "style:body|;m0.75|Hi")
    }

    @Test @MainActor func lineHeightMultipleReachesTheLayoutOptions() {
        let runtime = Runtime()
        runtime.mount(Text("x").environment(\._lineHeightMultiple, 0.8))
        runtime.layout(in: CGSize(width: 100, height: 100))
        var node: ViewNode? = runtime.root
        while let n = node, !(n is TextNode) { node = n.structuralChildren.first }
        let text = try! #require(node as? TextNode)
        #expect(text.environment.textLayoutOptions.lineHeightMultiple == 0.8)
    }

    @Test func mixedFontsShareOneLineWithTheTallestMetrics() {
        let l = layouter().layout([StyledRun("Big ", font: large), StyledRun("small", font: small)], options: .default, width: nil)
        #expect(l.lines.count == 1 && l.size == CGSize(width: 90, height: 38) && l.firstBaseline == 29)
        #expect(l.lines[0].fragments.map(\.text) == ["Big ", "small"])
        #expect(l.lines[0].fragments.map(\.x) == [0, 40])
        // Wrapping across a run boundary keeps the fragments in their fonts.
        let wrapped = layouter().layout([StyledRun("Big ", font: large), StyledRun("small", font: small)], options: .default, width: 60)
        #expect(texts(wrapped) == ["Big", "small"])
        #expect(wrapped.lines[1].fragments.first?.run == 1)
        #expect(wrapped.size.height == 54)   // a large line (38), then a small one (16)
    }

    @Test func recordedKeysFollowTheHarnessConvention() {
        let body = ResolvedFont(family: "system", size: 13, weight: .regular, italic: false, textStyle: .body)
        #expect(TextMetricsKey.make(runs: [StyledRun("Hi", font: body)], options: .default, width: nil) == "style:body||Hi")
        #expect(TextMetricsKey.make(runs: [StyledRun("Hi", font: body)], options: .default, width: 150) == "style:body|150.0|Hi")
        #expect(TextMetricsKey.make(runs: [StyledRun("Hi", font: body)], options: TextLayoutOptions(lineLimit: 2, lineSpacing: 4), width: 150) == "style:body|150.0;l2;s4.0|Hi")
        #expect(TextMetricsKey.make(runs: [StyledRun("Hi", font: body)], options: TextLayoutOptions(lineLimit: 1, truncationMode: .head), width: nil) == "style:body|;l1;thead|Hi")
        #expect(TextMetricsKey.make(runs: [StyledRun("Hi", font: body)], options: TextLayoutOptions(lineLimit: 2, minimumLines: 2), width: nil) == "style:body|;l2;r2|Hi")
        // Runs in the same font merge (colour boundaries do not matter); different fonts make a rich key.
        #expect(TextMetricsKey.make(runs: [StyledRun("Hel", font: body), StyledRun("lo", font: body)], options: .default, width: nil) == "style:body||Hello")
        #expect(TextMetricsKey.make(runs: [StyledRun("Big ", font: large), StyledRun("small", font: small)], options: .default, width: nil)
                == "rich:style:largeTitle=4,system:13:400:default=5||Big small")
    }

    @Test func concatenationResolvesPartModifiers() {
        let text = (Text("a").bold() + Text("b").foregroundColor(.red) + (Text("c") + Text("d").italic()).font(.title)).font(.body)
        let parts = text.parts()
        #expect(parts.map(\.string) == ["a", "b", "c", "d"])
        #expect(parts[0].modifiers.bold && parts[0].modifiers.font == .body)
        #expect(parts[1].modifiers.foregroundColor == .red && !parts[1].modifiers.bold)
        #expect(parts[2].modifiers.font == .title && parts[3].modifiers.font == .title && parts[3].modifiers.italic)
    }

    @Test @MainActor func environmentModifiersReachTheNode() {
        let runtime = Runtime()
        runtime.mount(Text("x").lineLimit(2).multilineTextAlignment(.center).truncationMode(.middle).lineSpacing(3))
        runtime.layout(in: CGSize(width: 100, height: 100))
        var node: ViewNode? = runtime.root
        while let n = node, !(n is TextNode) { node = n.structuralChildren.first }
        let text = try! #require(node as? TextNode)
        #expect(text.environment.textLayoutOptions == TextLayoutOptions(lineLimit: 2, truncationMode: .middle, lineSpacing: 3))
        #expect(text.environment.multilineTextAlignment == .center)
        let runtime2 = Runtime()
        runtime2.mount(Text("x").lineLimit(2, reservesSpace: true))
        runtime2.layout(in: CGSize(width: 100, height: 100))
        node = runtime2.root
        while let n = node, !(n is TextNode) { node = n.structuralChildren.first }
        #expect((node as? TextNode)?.environment.textLayoutOptions == TextLayoutOptions(lineLimit: 2, minimumLines: 2))
        let runtime3 = Runtime()
        runtime3.mount(VStack { Text("x").lineLimit(1...3); Text("y").lineLimit(2...); Text("z").lineLimit(...4) })
        runtime3.layout(in: CGSize(width: 100, height: 100))
        var texts: [TextNode] = []
        func collect(_ n: ViewNode) { if let t = n as? TextNode { texts.append(t) }; n.structuralChildren.forEach(collect) }
        collect(runtime3.root)
        #expect(texts.map(\.environment.textLayoutOptions) == [
            TextLayoutOptions(lineLimit: 3, minimumLines: 1), TextLayoutOptions(minimumLines: 2), TextLayoutOptions(lineLimit: 4)])
    }

    // MARK: Fitting (minimumScaleFactor, allowsTightening)

    /// Widths scale with the font size in the synthetic measurer: 10 per character at 13 pt.
    private func scaling() -> TextLayouter {
        TextLayouter(
            measure: { text, font in text.reduce(0) { $0 + ($1 == "\u{2026}" ? 5 : 10) } * font.size / 13 },
            metrics: { font in SystemFontMetrics(lineHeight: (16 * font.size / 13).rounded(), baseline: (13 * font.size / 13).rounded(), spacingBelow: 0, spacingAbove: 0, textToText: 0) })
    }

    @Test func fontsOnOneLineShareBaselineAndBottom() {
        // Measured for 210 pairs of fonts (Docs/elements/Text.md): caption beside a 13 pt
        // system font is 13 + 4 tall, a title beside 32 pt 31 + 8.
        func line(_ a: ResolvedFont, _ b: ResolvedFont) -> (CGFloat, CGFloat) {
            let l = TextLayouter(measure: { text, font in CGFloat(text.count) * font.size * 0.5 }, metrics: { SystemFontMetricsTables.systemFontMetrics(for: $0) })
                .layout([StyledRun("Hxg ", font: a), StyledRun("Hxg", font: b)], options: TextLayoutOptions(), width: 1000)
            return (l.size.height, l.lines[0].baseline)
        }
        func style(_ s: FontTextStyle, _ size: CGFloat) -> ResolvedFont { ResolvedFont(family: "system", size: size, weight: .regular, italic: false, textStyle: s) }
        func system(_ size: CGFloat) -> ResolvedFont { ResolvedFont(family: "system", size: size, weight: .regular, italic: false, textStyle: nil) }
        #expect(line(style(.caption, 10), system(13)) == (17, 13))
        #expect(line(style(.title, 22), system(32)) == (39, 31))
        #expect(line(system(32), style(.largeTitle, 26)) == (40, 31))
        #expect(line(style(.body, 13), style(.title3, 15)) == (22, 17))
        #expect(line(style(.body, 13), style(.caption, 10)) == (18.5, 14))
        // An iPhone adds the unrounded ascent and descent (iOS 27.2 simulator, two captures).
        func phone(_ size: CGFloat, _ s: FontTextStyle, _ natural: CGFloat) -> (CGFloat, CGFloat) {
            line(ResolvedFont(family: "system", size: size, weight: .regular, italic: false, textStyle: nil, profile: "iOS"),
                 ResolvedFont(family: "system", size: natural, weight: .regular, italic: false, textStyle: s, profile: "iOS"))
        }
        #expect(phone(40, .largeTitle, 34) == (50, 38))
        #expect(phone(34, .title, 28) == (42.5, 32.5))
        #expect(phone(20, .body, 17) == (25, 19))
        #expect(phone(15, .caption, 12) == (19, 14.5))
        #expect(phone(30, .title2, 22) == (36.5, 28.5))
        #expect(phone(24, .title3, 20) == (30, 23))
    }

    @Test func iPhoneDescentsGiveTheMixedFontDistances() {
        // The owner's distance below plus how much further the deepest descent reaches
        // (iOS 27.2 simulator, two captures: 20 pt with body 13.381, 15 pt with a caption 9.942).
        func below(_ size: CGFloat, _ s: FontTextStyle, _ natural: CGFloat) -> CGFloat {
            let owner = SystemFontMetricsTables.systemFontMetrics(for: ResolvedFont(family: "system", size: size, weight: .regular, italic: false, textStyle: nil, profile: "iOS"))
            let other = SystemFontMetricsTables.systemFontMetrics(for: ResolvedFont(family: "system", size: natural, weight: .regular, italic: false, textStyle: s, profile: "iOS"))
            return owner.spacingBelow + max(other.exactDescent - owner.exactDescent, 0)
        }
        #expect(abs(below(20, .body, 17) - 13.3807) < 0.001)
        #expect(abs(below(15, .caption, 12) - 9.942) < 0.001)
    }

    @Test func aCutAtALineBreakKeepsTheLineAndAddsAnEllipsis() {
        // `pressure/line-fonts` (macOS 27.0.1): "Hxg" lines cut to one are "Hxg…".
        let lay = TextLayouter(measure: { text, font in CGFloat(text.count) * 8 }, metrics: { SystemFontMetricsTables.systemFontMetrics(for: $0) })
        let font = ResolvedFont(family: "system", size: 13, weight: .regular, italic: false, textStyle: .body)
        var o = TextLayoutOptions(); o.lineLimit = 2
        let free = lay.layout([StyledRun("Hxg\nHxg\nHxg", font: font)], options: o, width: nil)
        #expect(free.lines.count == 2 && free.lines[1].fragments.map(\.text).joined() == "Hxg…" && free.size.width == 32 && free.isTruncated)
        // The line that fits with its ellipsis does not take the next line's letters.
        let wide = lay.layout([StyledRun("Hxg\nHxg\nHxg", font: font)], options: o, width: 40)
        #expect(wide.lines[1].fragments.map(\.text).joined() == "Hxg…")
        // Too narrow for that: the line itself is cut.
        let narrow = lay.layout([StyledRun("Hxg\nHxg\nHxg", font: font)], options: o, width: 24)
        #expect(narrow.lines[1].fragments.map(\.text).joined() == "Hx…")
    }

    /// A tail ellipsis is measured with the letter before it, on a Mac.
    @Test func anEllipsisIsKernedWithTheLetterBeforeIt() {
        let lay = TextLayouter(measure: { text, _ in CGFloat(text.count) * 8 - (text.hasSuffix("g\u{2026}") ? 0.75 : 0) }, metrics: { SystemFontMetricsTables.systemFontMetrics(for: $0) })
        var o = TextLayoutOptions(); o.lineLimit = 1
        func cut(_ profile: String) -> TextLayout {
            lay.layout([StyledRun("Hxg\nHxg", font: ResolvedFont(family: "system", size: 13, weight: .regular, italic: false, textStyle: .body, profile: profile))], options: o, width: 100)
        }
        #expect(cut("macOS").size.width == 31.5 && cut("macOS").lines[0].fragments.last?.x == 24 && cut("macOS").lines[0].fragments.last?.width == 7.25)
        #expect(cut("iOS").size.width == 32, "not measured on an iPhone")
        // Cut because it is too wide, a line has its ellipsis on its own.
        let narrow = lay.layout([StyledRun("Hxg Hxg", font: ResolvedFont(family: "system", size: 13, weight: .regular, italic: false, textStyle: .body))], options: o, width: 33)
        #expect(narrow.size.width == 32 && narrow.lines[0].fragments.map(\.text).joined() == "Hxg\u{2026}")
    }

    /// The height of one to three lines with 0, 2 and 3.5 pt between them, whole and then cut
    /// from one line more, asked of SwiftUI's layout (macOS 27.0.1, two runs).
    @Test func cutLinesCountByAscentAndDescent() {
        let sizes: [String: (FontTextStyle, CGFloat)] = ["body": (.body, 13), "title3": (.title3, 15), "title": (.title, 22), "largeTitle": (.largeTitle, 26), "caption": (.caption, 10), "subheadline": (.subheadline, 11)]
        // Cut because it is too wide: a first line keeps its height, a later one does not.
        var title = ResolvedFont(family: "system", size: 15, weight: .bold, italic: false, textStyle: .title3); title.weightOverridden = true
        for (limit, height) in [(1, CGFloat(23)), (2, 46)] {
            var o = TextLayoutOptions(); o.lineLimit = limit
            let wide = TextLayouter(measure: { text, _ in CGFloat(text.count) * 8 }, metrics: { SystemFontMetricsTables.systemFontMetrics(for: $0) })
            #expect(wide.layout([StyledRun("Tag Way kiwi grows here among taller shrubs", font: title)], options: o, width: 100).size.height == height)
        }
        let measured: [(String, String, Bool, [CGFloat])] = [
            ("body", "default", true, [18.5, 37.5, 56.5, 18.5, 39, 59, 18.5, 40.5, 62, 18.5, 37.5, 56.5, 18.5, 39, 59, 18.5, 40.5, 62]),
            ("body", "default", false, [18.5, 37.5, 56.5, 18.5, 39, 59, 18.5, 40.5, 62, 18.5, 37.5, 56.5, 18.5, 39, 59, 18.5, 40.5, 62]),
            ("body", "monospaced", true, [18.5, 37.5, 56.5, 18.5, 39, 59, 18.5, 40.5, 62, 18.5, 37.5, 56.5, 18.5, 39, 59, 18.5, 40.5, 62]),
            ("body", "monospaced", false, [18.5, 37.5, 56.5, 18.5, 39, 59, 18.5, 40.5, 62, 18.5, 37.5, 56.5, 18.5, 39, 59, 18.5, 40.5, 62]),
            ("body", "rounded", true, [18.5, 37.5, 56.5, 18.5, 39, 59, 18.5, 40.5, 62, 18.5, 37.5, 56.5, 18.5, 39, 59, 18.5, 40.5, 62]),
            ("body", "rounded", false, [18.5, 37.5, 56.5, 18.5, 39, 59, 18.5, 40.5, 62, 18.5, 37.5, 56.5, 18.5, 39, 59, 18.5, 40.5, 62]),
            ("body", "serif", true, [19, 38, 57, 19, 40, 60.5, 19, 41.5, 63.5, 19, 38, 57, 19, 39.5, 60, 19, 41, 63]),
            ("body", "serif", false, [19, 38, 57, 19, 40, 60.5, 19, 41.5, 63.5, 19, 38, 57, 19, 39.5, 60, 19, 41, 63]),
            ("caption", "default", true, [15, 31, 47, 15, 32, 48.5, 15, 33.5, 51.5, 15, 31, 47, 15, 32, 48.5, 15, 33.5, 51.5]),
            ("caption", "default", false, [15, 31, 47, 15, 32, 48.5, 15, 33.5, 51.5, 15, 31, 47, 15, 32, 48.5, 15, 33.5, 51.5]),
            ("caption", "monospaced", true, [15, 31, 47, 15, 32, 48.5, 15, 33.5, 51.5, 15, 31, 47, 15, 32, 48.5, 15, 33.5, 51.5]),
            ("caption", "monospaced", false, [15, 31, 47, 15, 32, 48.5, 15, 33.5, 51.5, 15, 31, 47, 15, 32, 48.5, 15, 33.5, 51.5]),
            ("caption", "rounded", true, [15, 31, 47, 15, 32, 48.5, 15, 33.5, 51.5, 15, 31, 47, 15, 32, 48.5, 15, 33.5, 51.5]),
            ("caption", "rounded", false, [15, 31, 47, 15, 32, 48.5, 15, 33.5, 51.5, 15, 31, 47, 15, 32, 48.5, 15, 33.5, 51.5]),
            ("caption", "serif", true, [15, 31, 47, 15, 32, 49, 15, 33.5, 52, 15, 31, 47, 15, 32, 49, 15, 33.5, 52]),
            ("caption", "serif", false, [15, 31, 47, 15, 32, 49, 15, 33.5, 52, 15, 31, 47, 15, 32, 49, 15, 33.5, 52]),
            ("largeTitle", "default", true, [38, 77, 116, 38, 77.5, 117, 38, 79, 120, 38, 77, 116, 38, 77.5, 117, 38, 79, 120]),
            ("largeTitle", "default", false, [38, 77, 116, 38, 77.5, 117, 38, 79, 120, 38, 77, 116, 38, 77.5, 117, 38, 79, 120]),
            ("largeTitle", "monospaced", true, [38, 77, 116, 38, 77.5, 117, 38, 79, 120, 38, 77, 116, 38, 77.5, 117, 38, 79, 120]),
            ("largeTitle", "monospaced", false, [38, 77, 116, 38, 77.5, 117, 38, 79, 120, 38, 77, 116, 38, 77.5, 117, 38, 79, 120]),
            ("largeTitle", "rounded", true, [38, 77, 116, 38, 77.5, 117, 38, 79, 120, 38, 77, 116, 38, 77.5, 117, 38, 79, 120]),
            ("largeTitle", "rounded", false, [38, 77, 116, 38, 77.5, 117, 38, 79, 120, 38, 77, 116, 38, 77.5, 117, 38, 79, 120]),
            ("largeTitle", "serif", true, [38.5, 77.5, 116.5, 38.5, 78.5, 118.5, 38.5, 80, 121.5, 38.5, 77.5, 116.5, 38.5, 78.5, 118.5, 38.5, 80, 121.5]),
            ("largeTitle", "serif", false, [38.5, 77.5, 116.5, 38.5, 78.5, 118.5, 38.5, 80, 121.5, 38.5, 77.5, 116.5, 38.5, 78.5, 118.5, 38.5, 80, 121.5]),
            ("subheadline", "default", true, [16, 33, 50, 16, 34, 52, 16, 35.5, 55, 16, 33, 50, 16, 34, 52, 16, 35.5, 55]),
            ("subheadline", "default", false, [16, 33, 50, 16, 34, 52, 16, 35.5, 55, 16, 33, 50, 16, 34, 52, 16, 35.5, 55]),
            ("subheadline", "monospaced", true, [16, 33, 50, 16, 34, 52, 16, 35.5, 55, 16, 33, 50, 16, 34, 52, 16, 35.5, 55]),
            ("subheadline", "monospaced", false, [16, 33, 50, 16, 34, 52, 16, 35.5, 55, 16, 33, 50, 16, 34, 52, 16, 35.5, 55]),
            ("subheadline", "rounded", true, [16, 33, 50, 16, 34, 52, 16, 35.5, 55, 16, 33, 50, 16, 34, 52, 16, 35.5, 55]),
            ("subheadline", "rounded", false, [16, 33, 50, 16, 34, 52, 16, 35.5, 55, 16, 33, 50, 16, 34, 52, 16, 35.5, 55]),
            ("subheadline", "serif", true, [16.5, 33.5, 50.5, 16.5, 34.5, 52.5, 16.5, 36, 55.5, 16.5, 33.5, 50.5, 16.5, 34.5, 52.5, 16.5, 36, 55.5]),
            ("subheadline", "serif", false, [16.5, 33.5, 50.5, 16.5, 34.5, 52.5, 16.5, 36, 55.5, 16.5, 33.5, 50.5, 16.5, 34.5, 52.5, 16.5, 36, 55.5]),
            ("title", "default", true, [33, 66, 99, 33, 68, 103, 33, 69.5, 106, 33, 66, 99, 33, 68, 103, 33, 69.5, 106]),
            ("title", "default", false, [33, 66, 99, 33, 68, 103, 33, 69.5, 106, 33, 66, 99, 33, 68, 103, 33, 69.5, 106]),
            ("title", "monospaced", true, [33, 66, 99, 33, 68, 103, 33, 69.5, 106, 33, 66, 99, 33, 68, 103, 33, 69.5, 106]),
            ("title", "monospaced", false, [33, 66, 99, 33, 68, 103, 33, 69.5, 106, 33, 66, 99, 33, 68, 103, 33, 69.5, 106]),
            ("title", "rounded", true, [33, 66, 99, 33, 68, 103, 33, 69.5, 106, 33, 66, 99, 33, 68, 103, 33, 69.5, 106]),
            ("title", "rounded", false, [33, 66, 99, 33, 68, 103, 33, 69.5, 106, 33, 66, 99, 33, 68, 103, 33, 69.5, 106]),
            ("title", "serif", true, [33.5, 66.5, 99.5, 33.5, 68.5, 103.5, 33.5, 70, 106.5, 33.5, 66.5, 99.5, 33.5, 68.5, 103.5, 33.5, 70, 106.5]),
            ("title", "serif", false, [33.5, 66.5, 99.5, 33.5, 68.5, 103.5, 33.5, 70, 106.5, 33.5, 66.5, 99.5, 33.5, 68.5, 103.5, 33.5, 70, 106.5]),
            ("title3", "default", true, [23, 47, 71, 23, 47, 71, 23, 48.5, 73.5, 22, 46, 70, 22, 46, 70, 22, 47, 72]),
            ("title3", "default", false, [22, 46, 70, 22, 46, 70, 22, 47.5, 72.5, 22, 46, 70, 22, 46, 70, 22, 47, 72]),
            ("title3", "monospaced", true, [23, 47, 71, 23, 47, 71, 23, 48.5, 73.5, 22, 46, 70, 22, 46, 70, 22, 47, 72]),
            ("title3", "monospaced", false, [23, 47, 71, 23, 47, 71, 23, 48.5, 73.5, 22, 46, 70, 22, 46, 70, 22, 47, 72]),
            ("title3", "rounded", true, [23, 47, 71, 23, 47, 71, 23, 48.5, 73.5, 22, 46, 70, 22, 46, 70, 22, 47, 72]),
            ("title3", "rounded", false, [22, 46, 70, 22, 46, 70, 22, 47.5, 72.5, 22, 46, 70, 22, 46, 70, 22, 47, 72]),
            ("title3", "serif", true, [22, 46, 70, 22, 46, 70, 22, 47.5, 73, 22, 46, 70, 22, 46, 70, 22, 47.5, 73]),
            ("title3", "serif", false, [22, 46, 70, 22, 46, 70, 22, 47.5, 73, 22, 46, 70, 22, 46, 70, 22, 47.5, 73]),
        ]
        let lay = TextLayouter(measure: { text, font in CGFloat(text.count) * font.size * 0.5 }, metrics: { SystemFontMetricsTables.systemFontMetrics(for: $0) })
        for (name, design, bold, heights) in measured {
            let (style, size) = sizes[name]!
            var font = ResolvedFont(family: design == "default" ? "system" : "system-" + design, size: size, weight: bold ? .bold : .regular, italic: false, textStyle: style)
            font.weightOverridden = bold
            var index = 0
            for cut in [false, true] {
                for spacing in [CGFloat(0), 2, 3.5] {
                    for count in 1...3 {
                        var o = TextLayoutOptions(); o.lineSpacing = spacing; o.lineLimit = cut ? count : nil
                        let text = Array(repeating: "Hxg", count: cut ? count + 1 : count).joined(separator: "\n")
                        let ours = lay.layout([StyledRun(text, font: font)], options: o, width: nil).size.height
                        #expect(ours == heights[index], "\(name) \(design) bold \(bold) spacing \(spacing) lines \(count) cut \(cut)")
                        index += 1
                    }
                }
            }
        }
    }

    @Test func designAndWeightLinesStack() {
        // Asked of SwiftUI (macOS 27.0.1; Docs/elements/Text.md, "Lines after the first").
        let lay = TextLayouter(measure: { text, font in CGFloat(text.count) * font.size * 0.5 }, metrics: { SystemFontMetricsTables.systemFontMetrics(for: $0) })
        func lines(_ font: ResolvedFont, _ count: Int, spacing: CGFloat) -> [CGFloat] {
            var o = TextLayoutOptions(); o.lineSpacing = spacing
            let l = lay.layout([StyledRun(Array(repeating: "Hxg", count: count).joined(separator: "\n"), font: font)], options: o, width: 1000)
            return [l.size.height, l.lines.first!.baseline, l.lines.last!.baseline]
        }
        func style(_ s: FontTextStyle, _ size: CGFloat, _ family: String = "system", bold: Bool = false) -> ResolvedFont {
            var f = ResolvedFont(family: family, size: size, weight: bold ? .bold : .regular, italic: false, textStyle: s); f.weightOverridden = bold; return f
        }
        // The last line of a whole-point style counts by its rounded height.
        #expect(lines(style(.title3, 15), 2, spacing: 3.5) == [47.5, 17, 42.5])
        #expect(lines(style(.title3, 15, bold: true), 5, spacing: 0) == [119, 17, 113])
        // New York.
        #expect(lines(style(.body, 13, "system-serif"), 5, spacing: 2) == [101.5, 14, 96.5])
        #expect(lines(style(.largeTitle, 26, "system-serif"), 2, spacing: 0) == [77.5, 28, 67])
        #expect(lines(style(.title, 22, "system-serif"), 5, spacing: 2) == [173.5, 25, 165])
        #expect(lines(style(.title3, 15, "system-serif"), 3, spacing: 0) == [70, 16, 64])
        #expect(lines(style(.caption, 10, "system-serif"), 5, spacing: 2) == [83, 11, 79])
        #expect(lines(ResolvedFont(family: "system-serif", size: 24, weight: .regular, italic: false, textStyle: nil), 5, spacing: 2) == [153, 23, 147])
    }

    @Test func laterLinesStackUnrounded() {
        // Asked of SwiftUI (macOS 27.0.1; Docs/elements/Text.md, "Lines after the first").
        let lay = TextLayouter(measure: { text, font in CGFloat(text.count) * font.size * 0.5 }, metrics: { SystemFontMetricsTables.systemFontMetrics(for: $0) })
        func lines(_ style: FontTextStyle, _ size: CGFloat, _ count: Int, spacing: CGFloat) -> (CGFloat, CGFloat) {
            var o = TextLayoutOptions(); o.lineSpacing = spacing
            let font = ResolvedFont(family: "system", size: size, weight: .regular, italic: false, textStyle: style)
            let l = lay.layout([StyledRun(Array(repeating: "Hxg", count: count).joined(separator: "\n"), font: font)], options: o, width: 1000)
            return (l.size.height, l.lines.last!.baseline)
        }
        #expect(lines(.body, 13, 2, spacing: 0) == (37.5, 33))
        #expect(lines(.body, 13, 3, spacing: 2) == (59, 55))
        #expect(lines(.body, 13, 5, spacing: 2) == (100, 95.5))
        #expect(lines(.largeTitle, 26, 2, spacing: 1) == (77, 68))
        #expect(lines(.largeTitle, 26, 2, spacing: 2) == (77.5, 69))
        #expect(lines(.title2, 17, 2, spacing: 2) == (52.5, 46.5))
        #expect(lines(.title, 22, 6, spacing: 3.5) == (215, 207.5))
    }

    @Test func aShrunkTextStyleKeepsItsOwnLine() {
        // Measured from SwiftUI's layout (Docs/elements/Text.md, "The line of a shrunk text style").
        func line(_ style: FontTextStyle, _ natural: CGFloat, _ size: CGFloat, weight: FontWeight = .regular, profile: String = "macOS") -> (CGFloat, CGFloat) {
            let font = ResolvedFont(family: "system", size: natural, weight: weight, italic: false, textStyle: style, profile: profile).scaled(by: size / natural)
            let m = SystemFontMetricsTables.systemFontMetrics(for: font)
            return (m.lineHeight, m.baseline)
        }
        #expect(line(.title, 22, 21) == (31.5, 24))
        #expect(line(.title, 22, 20.5) == (32, 24))
        #expect(line(.title, 22, 21.5) == (32.5, 25))
        #expect(line(.title, 22, 11) == (17, 13))
        #expect(line(.title, 22, 4.75) == (7.5, 5))
        #expect(line(.body, 13, 12.25) == (17.5, 13))
        #expect(line(.body, 13, 9.75) == (15, 11))
        #expect(line(.title2, 17, 13.25) == (20, 15))
        #expect(line(.largeTitle, 26, 24.75) == (36, 28))
        #expect(line(.title, 22, 17.25, weight: .bold) == (27, 20))
        // The serif and monospaced designs have their own ascent and descent.
        func designed(_ family: String, _ style: FontTextStyle, _ natural: CGFloat, _ size: CGFloat) -> (CGFloat, CGFloat) {
            let m = SystemFontMetricsTables.systemFontMetrics(for: ResolvedFont(family: family, size: natural, weight: .regular, italic: false, textStyle: style).scaled(by: size / natural))
            return (m.lineHeight, m.baseline)
        }
        #expect(designed("system-serif", .title, 22, 21) == (33, 24))
        #expect(designed("system-monospaced", .body, 13, 10) == (15, 11))
        // An iPhone rounds both to the half point.
        #expect(line(.largeTitle, 34, 33.25, profile: "iOS") == (48, 36))
        #expect(line(.title, 28, 26.75, profile: "iOS") == (40, 30))
        #expect(line(.caption, 12, 8, profile: "iOS") == (12, 8.5))
        // A point-size font keeps the plain line: ascent and descent rounded on their own.
        func plain(_ size: CGFloat) -> (CGFloat, CGFloat) {
            let m = SystemFontMetricsTables.systemFontMetrics(for: ResolvedFont(family: "system", size: size, weight: .regular, italic: false, textStyle: nil))
            return (m.lineHeight, m.baseline)
        }
        #expect(plain(9.75) == (12, 9))
        #expect(plain(21.25) == (25, 21))
        #expect(plain(20.5) == (25, 20))
        #expect(plain(29.5) == (35, 29))
    }

    @Test func shrinksToTheLargestFittingScale() {
        // 110 wide at 13 pt into 80: the search settles just under 80/110.
        let l = scaling().layout([StyledRun("Hello world", font: small)], options: TextLayoutOptions(lineLimit: 1, minimumScaleFactor: 0.5), width: 80)
        #expect(!l.isTruncated && l.tightening == 0)
        #expect(l.scale > 0.7 && l.scale <= 80.0 / 110)
        #expect(l.size.width <= 80 && l.size.width > 77)
        #expect(l.size.height == (16 * l.scale).rounded())
        // The size is the largest multiple of a quarter point that fits, whatever the font's
        // own size and the minimum (`FitSizesTests`): 9.25 pt here, from 13 and from 13.1 pt.
        #expect(abs(l.scale * 13 - 9.25) < 1e-9)
        var odd = small
        odd = odd.scaled(by: 13.1 / 13)
        let fromOdd = scaling().layout([StyledRun("Hello world", font: odd)], options: TextLayoutOptions(lineLimit: 1, minimumScaleFactor: 0.1), width: 80)
        #expect(abs(fromOdd.scale * 13.1 - 9.25) < 1e-9, "\(fromOdd.scale * 13.1)")
        // A minimum between two quarter points is tried itself: 9.3 pt fits, 9.5 does not.
        let between = scaling().layout([StyledRun("Hello world", font: small)], options: TextLayoutOptions(lineLimit: 1, minimumScaleFactor: 9.3 / 13), width: 80)
        #expect(!between.isTruncated && abs(between.scale * 13 - 9.3) < 1e-9)
        // Text that fits is not scaled; text that cannot fit at the minimum is truncated there.
        #expect(scaling().layout([StyledRun("Hello", font: small)], options: TextLayoutOptions(lineLimit: 1, minimumScaleFactor: 0.5), width: 80).scale == 1)
        let cut = scaling().layout([StyledRun("Hello world", font: small)], options: TextLayoutOptions(lineLimit: 1, minimumScaleFactor: 0.8), width: 60)
        #expect(cut.scale == 0.8 && cut.isTruncated)
    }

    @Test func tightensJustEnoughElseTruncatesTightened() {
        // 110 wide into 109: a point over 11 characters is within the maximum (13 / 72 ≈ 0.18).
        let fit = scaling().layout([StyledRun("Hello world", font: small)], options: TextLayoutOptions(lineLimit: 1, allowsTightening: true), width: 109)
        #expect(!fit.isTruncated && fit.size.width == 109 && abs(fit.tightening + 1.0 / 11) < 1e-9)
        // Too far over: truncated at the maximum tightening, holding more than the plain line.
        let cut = scaling().layout([StyledRun("Hello world", font: small)], options: TextLayoutOptions(lineLimit: 1, allowsTightening: true), width: 60)
        #expect(cut.isTruncated && cut.tightening == -13 * TextLayouter.maximumTightening)
        // Tightening is tried before scaling.
        let both = scaling().layout([StyledRun("Hello world", font: small)], options: TextLayoutOptions(lineLimit: 1, minimumScaleFactor: 0.5, allowsTightening: true), width: 109)
        #expect(both.scale == 1 && both.tightening < 0)
        // Beyond what tightening can do, scaling takes over.
        let shrunk = scaling().layout([StyledRun("Hello world", font: small)], options: TextLayoutOptions(lineLimit: 1, minimumScaleFactor: 0.5, allowsTightening: true), width: 80)
        #expect(shrunk.scale < 1 && !shrunk.isTruncated && shrunk.tightening == 0)
    }
}
