/// Greedy paragraph layout for engines that can measure advances but not break lines
/// (Canvas2D `measureText`; tests with a synthetic measurer). Reproduces the rules measured from
/// SwiftUI on macOS (`Docs/elements/Text.md`):
///
/// - a line breaks after a space; trailing spaces hang, so a candidate line fits if its drawn
///   width is within the proposal, but the width it reports includes the trailing space (capped
///   at the proposal);
/// - a word wider than the proposal wraps by character (a zero proposal gives one character per
///   line), and a line never reports more than the proposal;
/// - widths are rounded up to the half point; consecutive baselines are `linePitch` apart, or the
///   font's unrounded line height plus `lineSpacing` when that is more (`SystemFontMetrics`);
/// - a paragraph that wraps to exactly two lines moves the first line's last word down rather
///   than leave a single word alone, when that evens the two widths out and fits;
/// - `lineLimit` truncates the last permitted line with an ellipsis at the head, middle or tail,
///   cutting at character granularity and dropping spaces next to the ellipsis; `minimumLines`
///   pads the height with empty lines (the last baseline stays on the last line of text);
/// - `"\n"` forces a break;
/// - a line with several fonts takes the tallest run's line height and baseline.
public struct TextLayouter {
    /// Unrounded advance width of `string` set in `font`.
    public var measure: (String, ResolvedFont) -> CGFloat
    /// Line metrics of a font.
    public var metrics: (ResolvedFont) -> SystemFontMetrics

    public init(measure: @escaping (String, ResolvedFont) -> CGFloat, metrics: @escaping (ResolvedFont) -> SystemFontMetrics) {
        self.measure = measure
        self.metrics = metrics
    }

    public static let ellipsis = "\u{2026}"

    /// The letter spacing the options ask for: tracking when set, else kerning.
    public static func letterSpacing(_ options: TextLayoutOptions) -> CGFloat {
        options.tracking != 0 ? options.tracking : options.kerning
    }

    /// The most `allowsTightening` closes the letter spacing, as a fraction of the font size per
    /// character: a 72nd (0.18 pt at 13 pt; `text/fit` holds one more character than plain
    /// truncation and comes out 2.5 pt narrower).
    public static let maximumTightening: CGFloat = 1 / 72
    /// The step of the sizes `minimumScaleFactor` tries: SwiftUI takes the largest multiple of
    /// a quarter point at which the text fits, whatever the font's own size (measured on macOS
    /// 27.0.1 and iOS 27.2, `FitSizesTests`: the same 9.75 pt in 300 pt from 13, 13.1, 17 and
    /// 20.4 pt).
    public static let fittedSizeStep: CGFloat = 0.25

    /// The layout, tightened or shrunk to fit when the options allow it (Docs/elements/Text.md,
    /// "Fitting"). `allowsTightening`: a single line that would be truncated closes its letter
    /// spacing by just what it needs when that is within `maximumTightening` (a 72nd of the font
    /// size per character), else the text is truncated with the maximum tightening (so the line
    /// holds a little more). `minimumScaleFactor`:
    /// a line that still does not fit shrinks its fonts to the largest quarter-point size, not
    /// under the minimum, at which nothing is truncated, and truncates at the minimum when even
    /// that does not fit.
    public func layout(_ runs: [StyledRun], options: TextLayoutOptions, width maxWidth: CGFloat?) -> TextLayout {
        guard options.minimumScaleFactor < 1 || options.allowsTightening, let maxWidth, !runs.isEmpty else {
            return layoutBase(runs, options: options, width: maxWidth)
        }
        var plain = options
        plain.minimumScaleFactor = 1
        plain.allowsTightening = false
        var result = layoutBase(runs, options: plain, width: maxWidth)
        guard result.isTruncated else { return result }
        if options.allowsTightening {
            let size = runs[0].font.size
            let base = Self.letterSpacing(options)
            let count = CGFloat(runs.reduce(0) { $0 + $1.string.count })
            let maximum = size * Self.maximumTightening
            func tightened(_ tightening: CGFloat) -> TextLayout {
                var tight = plain
                tight.kerning = 0
                tight.tracking = base - tightening
                var layout = layoutBase(runs, options: tight, width: maxWidth)
                layout.tightening = -tightening
                return layout
            }
            if options.lineLimit == 1 || options.lineLimit == nil, count > 0 {
                let natural = layoutBase(runs, options: plain, width: nil)
                let needed = (natural.size.width - maxWidth) / count
                if needed > 0, needed <= maximum {
                    let exact = tightened(needed)
                    if !exact.isTruncated { return exact }
                }
            }
            result = tightened(maximum)
            if !result.isTruncated { return result }
        }
        guard options.minimumScaleFactor < 1 else { return result }
        func scaled(_ scale: CGFloat) -> TextLayout {
            var layout = layoutBase(runs.map { StyledRun($0.string, font: $0.font.scaled(by: scale)) }, options: plain, width: maxWidth)
            layout.scale = scale
            return layout
        }
        // A single line fits at a size by its unrounded width: 80.02 pt does not fit 80, where
        // wrapping would take it as 80 (`text/fit`: 7.75 pt in 80, as 8 pt is 80.02 wide).
        let spacing = Self.letterSpacing(options)
        func fitsUnrounded(_ scale: CGFloat) -> Bool {
            guard options.lineLimit == 1, options.textScale != .secondary, !runs.contains(where: { $0.string.contains("\n") }) else { return true }
            let width = runs.reduce(CGFloat(0)) { $0 + measure($1.string, $1.font.scaled(by: scale)) + spacing * CGFloat($1.string.count) }
            return width <= maxWidth + 1e-6
        }
        // The largest quarter-point size that fits, not under the minimum; the minimum itself
        // when only that fits, and truncated at the minimum when nothing does.
        let size = runs[0].font.size
        let atMinimum = scaled(options.minimumScaleFactor)
        guard !atMinimum.isTruncated, size > 0 else { return atMinimum }
        let step = Self.fittedSizeStep
        var low = Int((size * options.minimumScaleFactor / step).rounded(.up))       // the smallest step to try
        var high = Int(((size - 1e-9) / step).rounded(.down))                        // the largest under the font's size
        var best = atMinimum
        while low <= high {
            let mid = (low + high + 1) / 2
            let scale = CGFloat(mid) * step / size
            let candidate = scaled(scale)
            if candidate.isTruncated || !fitsUnrounded(scale) { high = mid - 1 } else { best = candidate; low = mid + 1 }
        }
        return best
    }

    private func layoutBase(_ runs: [StyledRun], options: TextLayoutOptions, width maxWidth: CGFloat?) -> TextLayout {
        // The secondary text scale measures the scaled font plus its tracking after every
        // character; line metrics stay the base font's (`ResolvedFont.secondaryScaled`).
        if options.textScale == .secondary {
            let base = measure
            var scaled = self
            scaled.measure = { text, font in
                guard let secondary = font.secondaryScaled else { return base(text, font) }
                return base(text, secondary.font) + secondary.tracking * CGFloat(text.count)
            }
            var plain = options
            plain.textScale = .default
            return scaled.layoutBase(runs, options: plain, width: maxWidth)
        }
        // Kerning and tracking add their value after every character, spaces and the last one
        // included (measured 2026-09-04: "Hello" 31 → 41 at 2 pt; Docs/elements/TextStyle.md).
        let spacing = Self.letterSpacing(options)
        if spacing != 0 {
            let base = measure
            var spread = self
            spread.measure = { text, font in base(text, font) + spacing * CGFloat(text.count) }
            return spread.layoutBase(runs, options: options.withoutLetterSpacing, width: maxWidth)
        }
        let string = runs.map(\.string).joined()
        let chars = Array(string)
        var runOf: [Int] = []
        runOf.reserveCapacity(chars.count)
        for (index, run) in runs.enumerated() { runOf += Array(repeating: index, count: run.string.count) }
        let fonts = runs.map(\.font)
        let firstFont = fonts.first ?? ResolvedFont(family: "system", size: 13, weight: .regular, italic: false, textStyle: nil)
        let inlineWidths = runs.map(\.inlineWidth)
        /// The width of `text` from run `run`: an inline object's width, else measured.
        func measureRun(_ text: String, _ run: Int) -> CGFloat {
            if let inline = inlineWidths[run] { return text.isEmpty ? 0 : inline }
            return measure(text, fonts[run])
        }

        func half(_ w: CGFloat) -> CGFloat { (w * 2).rounded(.up) / 2 }
        func isSpace(_ c: Character) -> Bool { c == " " || c == "\n" }
        /// Segments of [lo, hi) by run.
        func segments(_ lo: Int, _ hi: Int) -> [(text: String, run: Int)] {
            var result: [(String, Int)] = []
            var start = lo
            while start < hi {
                let run = runOf[start]
                var end = start
                while end < hi, runOf[end] == run { end += 1 }
                result.append((String(chars[start..<end]), run))
                start = end
            }
            return result
        }
        func raw(_ lo: Int, _ hi: Int) -> CGFloat {
            segments(lo, hi).reduce(0) { $0 + measureRun($1.text, $1.run) }
        }
        /// End of the drawn part of [lo, hi): trailing spaces and newlines are not drawn.
        func inkEnd(_ lo: Int, _ hi: Int) -> Int {
            var end = hi
            while end > lo, isSpace(chars[end - 1]) { end -= 1 }
            return end
        }

        struct Piece { var lo: Int; var hi: Int; var width: CGFloat; var inkWidth: CGFloat; var fragments: [TextLayout.Fragment]; var runsShown: [Int]; var truncated = false; var cutAtBreak = false }
        func plainPiece(_ lo: Int, _ hi: Int, limit: CGFloat?) -> Piece {
            let ink = inkEnd(lo, hi)
            // A hard-broken or final line reports its ink; a wrapped line includes its trailing space.
            let reportEnd = (hi < chars.count && chars[hi - 1] == " ") ? hi : ink
            var reported = half(raw(lo, reportEnd))
            if let limit { reported = min(reported, limit) }
            var fragments: [TextLayout.Fragment] = []
            var x: CGFloat = 0
            for segment in segments(lo, ink) {
                let w = measureRun(segment.text, segment.run)
                fragments.append(.init(text: segment.text, run: segment.run, x: x, width: w))
                x += w
            }
            let runsShown = ink > lo ? Array(Set(runOf[lo..<ink])).sorted() : [runOf.indices.contains(lo) ? runOf[lo] : 0]
            return Piece(lo: lo, hi: hi, width: reported, inkWidth: half(x), fragments: fragments, runsShown: runsShown)
        }

        /// The rest of the text from `lo`, truncated to fit `limit` with an ellipsis.
        func truncatedPiece(_ lo: Int, limit: CGFloat, upTo: Int? = nil) -> Piece {
            let end = upTo ?? chars.count
            func ellipsisWidth(_ run: Int) -> CGFloat { measure(Self.ellipsis, fonts[run]) }
            /// The ellipsis after the whole of a line that ends at a line break: set together with
            /// the letter before it and kerned (New York's "Hxg…" is 34 wide, where the parts are
            /// 24.52 + 9.52 → 34.5; 280 words, sizes and designs asked of SwiftUI's layout, macOS
            /// 27.0.1, all agree). A line cut because it is too wide has the ellipsis on its own
            /// (`pressure/heights`). Not measured on an iPhone, which keeps the parts.
            func joinedEllipsisWidth() -> CGFloat? {
                guard upTo != nil, let last = segments(lo, inkEnd(lo, end)).last, fonts[last.run].profile != "iOS", inlineWidths[last.run] == nil else { return nil }
                return measure(last.text + Self.ellipsis, fonts[last.run]) - measure(last.text, fonts[last.run])
            }
            var fragments: [TextLayout.Fragment] = []
            var x: CGFloat = 0
            func append(_ text: String, _ run: Int) {
                let w = text == Self.ellipsis ? measure(text, fonts[run]) : measureRun(text, run)
                fragments.append(.init(text: text, run: run, x: x, width: w))
                x += w
            }
            func appendSegments(_ a: Int, _ b: Int) { for s in segments(a, b) { append(s.text, s.run) } }
            // Spaces next to the ellipsis are dropped (fixture text/line-limit: "wrap this…" is
            // 144 wide, not 147.5), so a prefix is measured up to its last non-space character
            // and a suffix from its first.
            func suffixStart(_ k: Int) -> Int { var s = k; while s < end, isSpace(chars[s]) { s += 1 }; return s }
            func prefixWidth(_ k: Int) -> CGFloat { raw(lo, inkEnd(lo, k)) }
            func suffixWidth(_ k: Int) -> CGFloat { raw(suffixStart(k), end) }
            switch options.truncationMode {
            case .tail:
                var keep = lo
                var k = lo + 1
                while k <= end {
                    let run = runOf[k - 1]
                    if half(prefixWidth(k) + ellipsisWidth(run)) <= limit { keep = k; k += 1 } else { break }
                }
                keep = inkEnd(lo, keep)
                var ellipsis: CGFloat?
                if let joined = joinedEllipsisWidth(), half(prefixWidth(end) + joined) <= limit { keep = inkEnd(lo, end); ellipsis = joined }
                let run = keep > lo ? runOf[keep - 1] : runOf[max(min(lo, end - 1), 0)]
                appendSegments(lo, keep)
                let w = ellipsis ?? ellipsisWidth(run)
                fragments.append(.init(text: Self.ellipsis, run: run, x: x, width: w))
                x += w
            case .head:
                var keep = end
                var k = end - 1
                while k >= lo {
                    let run = runOf[k]
                    if half(ellipsisWidth(run) + suffixWidth(k)) <= limit { keep = k; k -= 1 } else { break }
                }
                keep = suffixStart(keep)
                let run = keep < end ? runOf[keep] : runOf[min(lo, end - 1)]
                append(Self.ellipsis, run)
                appendSegments(keep, end)
            case .middle:
                var a = lo, b = end
                var growPrefix = true
                func fits(_ a: Int, _ b: Int) -> Bool {
                    let run = a > lo ? runOf[a - 1] : runOf[min(b, end - 1)]
                    return half(prefixWidth(a) + ellipsisWidth(run) + suffixWidth(b)) <= limit
                }
                while a < b {
                    let (na, nb) = growPrefix ? (a + 1, b) : (a, b - 1)
                    if fits(na, nb) {
                        a = na; b = nb
                        growPrefix.toggle()
                    } else if growPrefix, b - 1 > a, fits(a, b - 1) {
                        // The prefix cannot grow; the suffix still can.
                        b -= 1
                    } else {
                        break
                    }
                }
                a = inkEnd(lo, a)
                b = suffixStart(b)
                let run = a > lo ? runOf[a - 1] : (b < end ? runOf[b] : runOf[min(lo, end - 1)])
                appendSegments(lo, a)
                append(Self.ellipsis, run)
                appendSegments(b, end)
            }
            let width = min(half(x), limit)
            let shown = Array(Set(fragments.map(\.run))).sorted()
            return Piece(lo: lo, hi: end, width: width, inkWidth: width, fragments: fragments, runsShown: shown, truncated: true, cutAtBreak: upTo != nil)
        }

        // Break the text into pieces (lines before vertical placement).
        var pieces: [Piece] = []
        if chars.isEmpty {
            pieces.append(Piece(lo: 0, hi: 0, width: 0, inkWidth: 0, fragments: [], runsShown: [0]))
        } else {
            var lo = 0
            let limitCount = options.lineLimit.map { max($0, 1) }
            while lo < chars.count {
                // Candidate ends: after each space (the space counts towards the width), at a
                // newline, or at the end of the text. The last candidate that fits wins.
                var hi = lo
                var best: Int? = nil
                while hi < chars.count {
                    hi += 1
                    guard hi == chars.count || isSpace(chars[hi - 1]) else { continue }
                    // Trailing spaces hang: only the drawn part has to fit.
                    if let maxWidth, half(raw(lo, inkEnd(lo, hi))) > maxWidth { break }
                    best = hi
                    if chars[hi - 1] == "\n" { break }
                }
                var end: Int
                if let best {
                    end = best
                } else if let maxWidth {
                    // Not even the first word fits: wrap by character, at least one per line.
                    end = lo + 1
                    while end < chars.count, !isSpace(chars[end - 1]), !isSpace(chars[end]), half(raw(lo, end + 1)) <= maxWidth { end += 1 }
                    // Spaces after the piece hang off its end rather than starting a line.
                    while end < chars.count, isSpace(chars[end]) { end += 1 }
                } else {
                    end = chars.count
                }
                let isLastPermitted = limitCount.map { pieces.count == $0 - 1 } ?? false
                // The last permitted line ending at a line break: the whole line and an ellipsis
                // when that fits, whatever follows (five "Hxg" lines cut to one are "Hxg…", 34.5
                // wide where a line is 24; `pressure/line-fonts`), else the line cut to fit.
                if isLastPermitted, end < chars.count, chars[end - 1] == "\n", options.truncationMode == .tail {
                    pieces.append(truncatedPiece(lo, limit: maxWidth ?? .greatestFiniteMagnitude, upTo: end - 1))
                    lo = chars.count
                    break
                }
                if isLastPermitted, end < chars.count, let maxWidth {
                    pieces.append(truncatedPiece(lo, limit: maxWidth))
                    lo = chars.count
                    break
                }
                pieces.append(plainPiece(lo, end, limit: maxWidth))
                lo = end
                if let limitCount, pieces.count >= limitCount, lo < chars.count {
                    // Over the limit with no width to truncate against (unspecified proposal): the
                    // remaining text is dropped.
                    break
                }
            }
        }
        // A paragraph that wraps to exactly two lines does not leave a single word alone on the
        // second: the first line's last word moves down when that makes the two lines more
        // even in width and still fits (measured: "Layout must wrap" at 75–107 pt is
        // "Layout" / "must wrap", but "Layout wrap sentence" at 89–129 pt keeps "sentence" alone).
        if let maxWidth, options.balancesTwoLines {
            var start = 0
            var index = 0
            while index < pieces.count {
                let piece = pieces[index]
                let endsParagraph = piece.hi >= chars.count || chars[piece.hi - 1] == "\n"
                if endsParagraph {
                    if index - start == 1, !pieces[start].truncated, !piece.truncated {
                        let first = pieces[start], second = piece
                        let ink1 = inkEnd(first.lo, first.hi), ink2 = inkEnd(second.lo, second.hi)
                        let secondIsOneWord = !chars[second.lo..<ink2].contains(" ")
                        if secondIsOneWord, let lastSpace = chars[first.lo..<ink1].lastIndex(of: " ") {
                            let split = lastSpace + 1
                            let width1 = raw(first.lo, ink1), width2 = raw(second.lo, ink2)
                            let newWidth1 = raw(first.lo, inkEnd(first.lo, split)), newWidth2 = raw(split, ink2)
                            if half(newWidth2) <= maxWidth, abs(newWidth1 - newWidth2) < abs(width1 - width2) {
                                pieces[start] = plainPiece(first.lo, split, limit: maxWidth)
                                pieces[index] = plainPiece(split, second.hi, limit: maxWidth)
                            }
                        }
                    }
                    start = index + 1
                }
                index += 1
            }
        }
        if options.minimumLines > pieces.count {
            let last = pieces.last!
            for _ in pieces.count..<options.minimumLines {
                pieces.append(Piece(lo: last.hi, hi: last.hi, width: 0, inkWidth: 0, fragments: [], runsShown: last.runsShown))
            }
        }

        // Vertical placement: each line takes the tallest font on it. For a text style at another
        // Dynamic Type category the lines after the first sit a pitch below the one before,
        // unrounded, and their baselines and the total height are rounded up to the half point,
        // as SwiftUI reports them (two lines of iOS body at xxxLarge: 32.71 + 34.25 = 66.96 → 67,
        // the second baseline 24.5 + 34.25 = 58.75 → 59; at accessibility4 66.17 + 66.17 → 132.5;
        // measured on `ios/text/dynamic-*`). Other fonts keep their rounded line (a bundled font's
        // four lines are four times its 26, `text/custom-font`); the general rule is unmeasured.
        var lines: [TextLayout.Line] = []
        var top: CGFloat = 0
        var widest: CGFloat = 0
        var height: CGFloat = 0
        func halfUp(_ value: CGFloat) -> CGFloat { (value * 2 - 1e-9).rounded(.up) / 2 }
        for (index, piece) in pieces.enumerated() {
            let lineFonts = piece.runsShown.map { fonts.indices.contains($0) ? fonts[$0] : firstFont }
            let lineMetrics = lineFonts.map(metrics)
            let inlineHeight = piece.runsShown.compactMap { runs.indices.contains($0) ? runs[$0].inlineHeight : nil }.max() ?? 0
            // Fonts sharing a line share the baseline of the one with the most above it, and the
            // line ends below the one with the most under it: caption beside a 13 pt system font
            // is 13 + 4 = 17 tall, where the taller of the two lines is 16 (`text/mixed-lines`;
            // asked of SwiftUI for 210 pairs of fonts, macOS 27.0.1, all agree).
            let above = lineMetrics.map(\.baseline).max() ?? 0
            let below = lineMetrics.map { $0.lineHeight - $0.baseline }.max() ?? 0
            var lineHeight = max(above + below, inlineHeight)
            // On an iPhone the largest ascent and the largest descent add before the rounding up
            // to the half point (40 pt beside a large title: 38.09 + 11.90 → 50, where the rounded
            // parts give 50.5; six pairs on the iOS 27.2 simulator, two captures).
            if Set(lineFonts).count > 1, !lineMetrics.contains(where: { $0.exactAscent <= 0 }) {
                let exact = (lineMetrics.map(\.exactAscent).max() ?? 0) + (lineMetrics.map(\.exactDescent).max() ?? 0)
                lineHeight = max(halfUp(exact), inlineHeight)
            }
            // Every line after the first sits a pitch below the one before, unrounded; baselines
            // and the total are rounded up to the half point, and the last line counts by its
            // unrounded height (three body lines with 2 pt spacing: 14 + 2 × 20.31 = 54.62 → 55
            // for the last baseline, 2 × 20.31 + 18.31 = 58.93 → 59 tall; asked of SwiftUI for
            // eight fonts, five spacings and two to seven lines, macOS 27.0.1).
            // An iPhone's text styles do the same (`ios/text/dynamic-*` and five cases at the
            // default category); its point-size fonts are unmeasured and keep the rounded line,
            // which an alert's and a dialog's wrapped title follow.
            let scaledStyle = !lineFonts.contains { $0.profile == "iOS" && $0.textStyle == nil && $0.shrunkStyle == nil }
            let ownHeight = lineMetrics.map { $0.lastLineHeight > 0 ? $0.lastLineHeight : $0.unroundedLineHeight > 0 ? $0.unroundedLineHeight : $0.lineHeight }.max() ?? 0
            var unroundedHeight = max(!scaledStyle || lineHeight > halfUp(ownHeight) ? lineHeight : ownHeight, inlineHeight)
            // A line cut with an ellipsis counts by its bare ascent and descent, without the
            // leading or the rounded ascent of the whole line (bold title3 cut to one line is 22
            // tall and uncut 23; two serif body lines with 2 pt spacing 39.5 and 40). A first line
            // cut because it is too wide, not at a line break, keeps the whole line's height.
            if piece.cutAtBreak || (piece.truncated && index > 0), inlineHeight == 0, Set(lineFonts).count == 1, let cut = lineMetrics.first?.cutLineHeight, cut > 0 {
                lineHeight = halfUp(cut)
                unroundedHeight = cut
            }
            var baseline = lineMetrics.map(\.baseline).max() ?? 0
            var pitch = lineMetrics.map { $0.pitch(lineSpacing: options.lineSpacing) }.max() ?? 0
            if options.lineHeightMultiple > 0 {
                // The line takes the multiple of its natural height; the difference comes off
                // (or goes onto) its top, so the baseline moves with it (Core Text's rule).
                let natural = max(lineMetrics.map { $0.unroundedLineHeight > 0 ? $0.unroundedLineHeight : $0.lineHeight }.max() ?? 0, inlineHeight)
                let scaled = natural * options.lineHeightMultiple
                baseline += scaled - natural
                pitch = scaled + options.lineSpacing
                unroundedHeight = scaled
                lineHeight = halfUp(scaled)
            }
            let start = string.index(string.startIndex, offsetBy: piece.lo)
            let end = string.index(string.startIndex, offsetBy: piece.hi)
            lines.append(TextLayout.Line(range: start..<end, width: piece.width, inkWidth: piece.inkWidth,
                                         baseline: index == 0 || !scaledStyle ? top + baseline : halfUp(top + baseline), fragments: piece.fragments))
            widest = max(widest, piece.width)
            height = index == 0 || !scaledStyle ? top + lineHeight : halfUp(top + unroundedHeight)
            if index < pieces.count - 1 { top += pitch }
        }
        // Reserved (empty) lines add height but the last baseline stays on the last line of text.
        let lastText = lines.indices.last { !lines[$0].fragments.isEmpty } ?? lines.indices.last
        var layout = TextLayout(size: CGSize(width: widest, height: height),
                                firstBaseline: lines.first?.baseline ?? 0, lastBaseline: lastText.map { lines[$0].baseline } ?? 0, lines: lines)
        layout.isTruncated = pieces.contains(where: \.truncated)
        return layout
    }
}
