# Text, Font, text spacing, wrapping, line limit, truncation, alignment

Apple docs: [Text](https://developer.apple.com/documentation/swiftui/text),
[Font](https://developer.apple.com/documentation/swiftui/font),
[LocalizedStringKey](https://developer.apple.com/documentation/swiftui/localizedstringkey),
[lineLimit](https://developer.apple.com/documentation/swiftui/view/linelimit(_:)-513mb),
[lineLimit(_:reservesSpace:)](https://developer.apple.com/documentation/swiftui/view/linelimit(_:reservesspace:)),
[multilineTextAlignment](https://developer.apple.com/documentation/swiftui/view/multilinetextalignment(_:)),
[truncationMode](https://developer.apple.com/documentation/swiftui/view/truncationmode(_:)),
[lineSpacing](https://developer.apple.com/documentation/swiftui/view/linespacing(_:)),
[Text.TruncationMode](https://developer.apple.com/documentation/swiftui/text/truncationmode),
[TextAlignment](https://developer.apple.com/documentation/swiftui/textalignment).

## API surface

| API | Notes |
|---|---|
| `Text(verbatim:)`, `Text(_: StringProtocol)`, `Text(_: LocalizedStringKey)` with interpolation | implemented; localization is identity |
| `Text` modifiers `font`, `fontWeight`, `bold`, `italic`, `foregroundColor`, `foregroundStyle` | implemented; `foregroundStyle` accepts colours only |
| `Text + Text` | implemented: parts keep their own font, weight, traits and colour; the whole text's modifiers and the environment fill in what a part does not set (`text/concatenation`) |
| `View.lineLimit(Int?)`, `lineLimit(...n)`, `lineLimit(n...)`, `lineLimit(a...b)`, `lineLimit(_:reservesSpace:)` | implemented; environment `lineLimit` plus a package `minimumLines` (reserved lines) |
| `View.multilineTextAlignment(_:)`, `TextAlignment` | implemented (painting only; sizes do not change) |
| `View.truncationMode(_:)`, `Text.TruncationMode` | implemented: head, middle, tail |
| `View.lineSpacing(_:)` | implemented |
| `View.allowsTightening`, `minimumScaleFactor` | implemented (2026-10-03, approximate): a line that would be truncated first closes its letter spacing by what it needs up to a 72nd of the font size per character (else truncates with that tightening, holding one more character), then shrinks its fonts to the largest multiple of a quarter point, not under the minimum, at which nothing is truncated (measured, `text/fit-sizes`, below), and truncates at the minimum (`text/fit`; Tier A exact through the recorded metrics, pixels within the loosened bound) |
| `kerning`, `tracking`, `baselineOffset`, `underline`, `strikethrough`, `Text.Case` | implemented (2026-09-04, `Docs/elements/TextStyle.md`: `textstyle/*`) |
| Markdown in literals: `**bold**`, `_italic_`, `***both***`, `` `code` ``, `~~struck~~`, `[text](url)`, backslash escapes | implemented (2026-10-03, `text/markdown`): a `LocalizedStringKey` literal is parsed by `_InlineMarkdown` (WebFoundation); bold is the bold weight, italic the trait, code the monospaced design, a link the accent colour and a press target; `Text(verbatim:)` and string values stay literal |
| `Text(AttributedString)`, `AttributeScopes.SwiftUIAttributes` (`font`, `foregroundColor`, `backgroundColor`, `underlineStyle`, `strikethroughStyle`, `baselineOffset`, `kern`, `tracking`), Foundation's `link` and `inlinePresentationIntent` | implemented (`text/attributed`): each run becomes a part with those modifiers; on wasm `WebFoundation` stands in for `AttributedString` (`init(markdown:)` included); `kern`/`tracking` on a run apply to the whole text; `backgroundColor` is read but not painted |
| `Text(Image)` | implemented (`text/inline-image`): a system image lays out as a glyph the symbol's width on the baseline (the line grows to the symbol's height); other images take no space |
| `Text(_ date: Date, style:)`, `Text.DateStyle` (`date`, `time`, `relative`, `offset`, `timer`) | implemented (`text/dates`): `date` and `time` in English in the environment's time zone ("May 28, 2026", "8:26 PM" with a narrow no-break space); the live styles re-resolve every second against now (approximate wording: "2 hours", "+2 hours", "1:23:45") |
| `Text(_:format:)` | implemented for any `FormatStyle` producing a string (numbers on wasm through `WebFoundation`; dates on Apple platforms through Foundation) |
| `Link` inside text | implemented: a link part paints in the accent colour, shows the hand and opens through `openURL` on press (the text takes presses only where it has links) |
| `Font.custom(_:size:)`, `custom(_:size:relativeTo:)`, `custom(_:fixedSize:)` with a bundled font file | implemented (2026-10-03, `text/custom-font`): `scripts/assets.py` reads every `*.ttf`/`*.otf` under the source into the manifest (names and vertical metrics) and copies the file; the browser loads it as a `FontFace`, CoreText registers it in the native host, the pixel tier and the harness; the layouter's line is the rounded ascent plus the rounded descent; the recorded engine keys the family (`custom:Abel-Regular:20:400`); `relativeTo` scales nothing (no dynamic type) |
| `Font.bold(_:)`, `italic(_:)`, `monospaced(_:)`, `smallCaps(_:)`, `lowercaseSmallCaps(_:)`, `uppercaseSmallCaps(_:)`, `pointSize(_:)`, `Font.default`, `Font.resolve(in:)`, `Font.Context`, `Font.Resolved`, `EnvironmentValues.fontResolutionContext` | implemented (2026-12-10, `FontResolutionTests`): the switches turn a trait on or off; `pointSize(_:)` replaces the provider's size so Dynamic Type no longer scales it; `Font.default` is iOS's `.body`; resolving against the context gives what text draws (point size at the Dynamic Type size, weight, width, leading, bold at semibold or heavier, italic, monospaced, small caps by case); `Resolved.ctFont` is not offered |
| `Text(DateInterval)`, `Text(ClosedRange<Date>)`, `Text(_: Duration)` | missing |
| `textSelection` | implemented: drag selection, highlight, ⌘C (`Docs/elements/TextScale.md`) |

## How Tier A stays exact

Text sizes are not computed on the headless side: `Fixtures/Goldens/text-metrics.json` records,
for every request in `Fixtures/Sources/TextMetrics/TextMetricsRequests.swift`, the size and
baselines Apple's SwiftUI produced, plus per-font spacing values. The `RecordedTextEngine` replays
them; a request that was never recorded fails the test with its key. Keys are
`<font>|<width>[;l<lineLimit>][;r<minimumLines>][;s<lineSpacing>][;t<head|middle>]|<string>`
(`TextMetricsKey` / `TextMetricRequest.key`), where `<font>` is
`style:<name>[:w<weight>][:<design>][:italic]` or `system:<size>:<weight>:<design>[:italic]`
for one font and `rich:<font>=<count>,…` for a concatenation with several fonts (parts in the
same font are merged; colours do not affect measurement). Rich requests also record each part
alone, which is how the headless engine positions the parts when it paints.

The browser engine (`Canvas2DTextEngine`) measures advances with `measureText` and applies the
rules below through `TextLayouter`, which native tests cover with a synthetic measurer
(`TextLayoutTests`).

## Measured behaviours (macOS 26.2, SwiftUI 7.2.5, hosted-window goldens 2026-09-02)

| Behaviour | Value | Fixture |
|---|---|---|
| Default font (nothing set) | the 13 pt system font: 16 pt line, baseline 13 — **not** `.body` (decision 0010) | `text/hello`, every default-font fixture |
| `.body` line height | 18.5 pt (13 pt SF); `.system(size: 13)` is 16 pt: text styles carry their own leading | `text/styles`, `text/system-fonts` |
| Text-style sizes (macOS) | largeTitle 26, title 22, title2 17, title3 15, headline 13 bold, subheadline 11, body 13, callout 12, footnote 10, caption 10, caption2 10 medium | `text/styles` |
| `Text.bold()` / `Font.bold()` | a bold *trait* resolved per font: point-size and default font → bold (w700); `.body`, `.callout`, `.footnote`, `.subheadline`, `.title3`, `.caption2` → semibold (w600); `.largeTitle`, `.title`, `.title2` → bold; `.headline` → heavy (w800); `.caption` → medium (w500). `fontWeight(_:)` always wins | `text/modifiers`, `text/bold-trait` |
| Line breaking | greedy, after spaces; a line fits if its **drawn** width is within the proposal, its trailing space hangs (133.5 keeps "Layout must wrap this", 133.34 drawn, on one line; 133 wraps it). Probed with a hosted `NSHostingView` sweep at 0.5 pt steps, 60–445 pt | `text/paragraphs` (`hanging`), `text/wrapped` |
| Two-line paragraphs never end in a lone word | when a paragraph wraps to exactly two lines and the second holds one word, the first line's last word moves down **if that makes the two widths more even and still fits**: "Layout must wrap" at 75–107 pt is "Layout" / "must wrap" (not "Layout must" / "wrap"); the paragraph at 397–439 pt is "…inside a" / "narrow frame." (355.5 wide, not 400); but "Layout wrap sentence" at 89–129 pt keeps "sentence" alone (pushing "wrap" would make 40.6 / 89 less even than 74 / 55.5). Three or more lines are plain greedy ("frame." stays alone at 100 and 201 pt); each `"\n"` paragraph is balanced on its own; `TextLayoutOptions.balancesTwoLines` turns this off (UIKit's text views wrap greedily, 2026-10-04) | `text/wrapped` (`free`), `text/paragraphs` (`twoWrapped`), sweep 2026-09-02 |
| Reported width of a wrapped line | drawn width **plus the trailing space**, capped at the proposal: 137 in a 150 frame, 134 in a 134 frame | `text/wrapped`, `text/paragraphs` |
| Paragraph at 100 / 120 / 150 / 200 / 300 (default font) | 6 / 4 / 4 / 3 / 2 lines, 95.5 / 118 / 137 / 196.5 / 274 wide | `text/paragraphs`, `text/wrapped` |
| Word wider than the proposal | wraps by character: "Supercalifragilistic" (112) in 60 → 2 lines, 56.5 wide; a zero proposal gives one character per line and reports width 0 | `text/paragraphs` (`longWord`), `|0.0|` recordings |
| Multi-line pitch | per font, recorded as `linePitch` (13 lines of "Hg"): 16 for the default font, 19 for `.body` (single line 18.5), 33 `.title`, **39** `.largeTitle` (single line 38), **27** `.title2` (25.5), 18 `.callout`, 24 for 20 pt; point-size fonts have pitch = line height | `text/wrapped`, `text/paragraphs` (`titleWrap`), `fonts` in text-metrics.json |
| `lineSpacing(s)` | pitch = `max(linePitch, unroundedLineHeight + s)`, where the unrounded height is the font's own (16 default, 18.3105 `.body`, 32.910 `.title`, 37.621 `.largeTitle`, 25.0215 `.title2`, 17.133 `.callout`, 24 for 20 pt; see "Lines after the first"): default 4 lines 64 → 76 (`s = 4`) → 94 (`s = 10`); `.body` 75.5 → 85.5 (`s = 4`, pitch 22.333) but unchanged for `s ≤ 0.5`; `.largeTitle` unchanged for `s ≤ 1`; a single line is unchanged | `text/line-spacing`, spacing sweep 2026-09-02 |
| `"\n"` | forces a break; the text is as wide as its widest line ("Left\nRight side" 60.5 × 32) | `text/alignment` (`newline`), `text/paragraphs` (`two*`) |
| `lineLimit(n)` | at most `n` lines; the last permitted line is truncated with "…" at **character** granularity ("lines inside a narrow fr…" is 147 wide); spaces next to the ellipsis are dropped ("Layout must wrap this…" is 144, not 147.5); a limit above the line count changes nothing | `text/line-limit` |
| `lineLimit(...n)` | the upper bound only, as `lineLimit(n)` | `text/line-limit` (`upTo2`) |
| `lineLimit(a...b)`, `lineLimit(a...)`, `lineLimit(n, reservesSpace: true)` | the lower bound / `n` reserves lines: "Hello" is 32 tall with `2...4` or `2, reservesSpace: true`, 48 with `3...`; the **last baseline stays on the real last line** (13) | `text/line-limit` (`reserved2`, `range2to4`, `atLeast3`) |
| `truncationMode` | `.head` "…inside a narrow frame." (145), `.middle` "Layout mus…rrow frame." (150), `.tail` "Layout must wrap this…" (144) in a 150 frame with `lineLimit(1)`; with `lineLimit(2)` only the second line is truncated | `text/truncation` |
| `multilineTextAlignment` | sizes and frames are identical for leading / center / trailing; lines are shifted within the text's own width by their drawn width (trailing spaces hang); single-line text is unaffected | `text/alignment` (Tier B pixels) |
| Concatenation with mixed fonts | one paragraph: "Big " (`.largeTitle`) + "small" is 74 × 38 with baseline 29 — the line takes the tallest run's line height and baseline; parts wrap across lines as one text (142.5 × 64 at 150) | `text/concatenation` |
| Concatenation inheritance | `(Text("Env ") + Text("bold").bold())` under `.font(.title)`: both parts title, the second w700; `(Text("Title ") + Text("italic").italic()).font(.title)` 90 wide | `text/concatenation` (`envBold`, `titleItalic`) |
| Baselines of wrapped text | `firstTextBaseline` = first line's, `lastTextBaseline` = last line's (61 for 4 default-font lines); a `.frame` forwards them | `text/baseline-wrapped`, `text/hstack-baseline` |
| Minimum width (zero proposal) | recorded as the `|0.0|` entry (one character per line) | `text/hstack-baseline` |
| Horizontal spacing text↔text, text↔view | 8 pt (default category) | `text/hstack-spacing` |
| Vertical text→view spacing (body) | 11.1509 pt (`spacingBelow`, font-derived) | `text/vstack-spacing` |
| Vertical view→text spacing (body) | 6.2241 pt (`spacingAbove`) | `text/vstack-spacing` |
| Vertical text→text spacing | the **lower** run's `textToText` value: body 1.0, largeTitle 1.5, caption2 1.5, default font 0 | `text/vstack-spacing`, `text/vstack-spacing-mixed` |
| Baseline of non-text views | bottom edge | `text/hstack-baseline` |

Spacing model (`ViewSpacing`): plain views declare the default category at 8 on all edges and
zero for `edgeBelowText` (top) / `edgeAboveText` (bottom); text declares `edgeBelowText` (bottom),
`edgeAboveText` (top) and `textToText` (top only) from its font, and the default category only
horizontally. Distance = max over categories both neighbours declare, 0 if none. A text of
several fonts, whatever lines they are on, takes its distances to views from the font with
the lowest first baseline, moved by how much further the deepest descent among its fonts
reaches than that font's own, and its distance to a text above is the largest of its fonts'.
Caption with a 13 pt system font: 8.151 + (3.409 − 2.742) = 8.818 below, 4.742 + 0.667 = 5.409
above, 1.5 to a text above; title with 32 pt: 19.983 below, 11.592 above. SwiftUI's layout was
asked for the 30 ordered pairs of six fonts on one line and on two lines, and two texts of
three fonts (macOS 27.0.1): all agree with it; `text/mixed-spacing` holds five (captured
twice, identical). Ours used the first part's font before. On iOS the same rule holds where
it was measured, with the iPhone's own descents (iOS 27.2 simulator, two captures): 20 pt with
body is 13.381 below and 15 pt with a caption 9.942, four pairs agree above, and 32 pt before
a large title takes the large title's distances, not the first part's. Not measured on iOS:
the distance to a text above, text styles with each other, designs. No iOS fixture yet (its
text metrics are another batch's).

Fonts on one line share the baseline of the font with the most above its baseline, and the
line ends below the font with the most under it: the height is the largest baseline plus the
largest rest (line height less baseline). Caption (15 tall, baseline 11) beside a 13 pt system
font (16, 13) is 13 + 4 = 17 tall; a title beside 32 pt is 31 + 8 = 39, taller than either
line. SwiftUI's layout was asked for all 210 ordered pairs of fifteen fonts (ten text styles,
13, 20 and 32 pt, a serif title, a monospaced body; macOS 27.0.1): all agree, and twelve
differ from the taller of the two lines, which ours used. `text/mixed-lines` holds eight pairs
(captured twice, identical).

On iOS the line is not built from the rounded lines: the baseline is the largest ascent
rounded to the half point and the height the largest ascent plus the largest descent, rounded
up to the half point. 40 pt beside a large title is 50 tall with its baseline at 38 (48 and
41 alone), 34 pt beside a title 42.5 / 32.5, 20 pt beside body 25 / 19, 15 pt beside a caption
19 / 14.5, 30 pt beside title2 36.5 / 28.5, 24 pt beside title3 30 / 23 (iOS 27.2 simulator,
two captures, identical). A style's ascent is the ratio `iOSTextStyleFaces` holds; its descent
is its distance above a neighbour less a whole number of half points (caption 4.229, body
5.930, title 10.111). An iOS system font at a size the table does not hold has a line of
1.1934 of its size rounded up to the half point and a baseline of 0.9521 of it rounded to the
half point (24, 30, 34 and 40 pt measured; the table's fourteen sizes agree). Not measured on
iOS: pairs other than a system size with a text style, and designs.

### Lines after the first

Each line after the first sits a pitch below the one before, unrounded, and the baselines and
the total height are rounded up to the half point. The pitch is the font's unrounded line
(Core Text's ascent plus descent: 18.3105 for `.body`, 25.0215 for `.title2`) plus the larger
of its leading and the `lineSpacing`; the last line counts by its unrounded height. Three body
lines with 2 pt spacing: the last baseline is 14 + 2 × 20.31 = 54.62 → 55 and the text
2 × 20.31 + 18.31 = 58.93 → 59 tall. SwiftUI's layout was asked for eight fonts (six text
styles, 13 and 20 pt), spacings of 0, 1, 2, 3.5 and 7 pt and two to seven lines (240 cases,
macOS 27.0.1): all agree; `text/line-stack` holds eight of them (captured twice, identical). Ours took the last line at its rounded height and left baselines
and totals unrounded before (two body lines with 2 pt spacing were 38.83 tall, 39 in SwiftUI),
and held the unrounded line to a 24th of a point, which put title2 baselines half a point high
with spacing. On iOS five cases were measured at the default category (iOS 27.2
simulator, two captures: body with three and five lines and 2 pt spacing, callout, caption,
title2) and four agree; title2 with two lines is 67 there and 66.5 here, because the table's
unrounded title2 line (32.25) is a little short. Not measured: other iOS styles (the Mac's
serif and monospaced styles are below).

**Designs and weights** (macOS 27.0.1, asked of SwiftUI's layout: eight styles in four designs,
regular and bold, and four point sizes per design, spacings 0, 2 and 3.5, two, three and five
lines: 720 cases, 711 agree; 139 differed before):

- A style whose line is whole points because its ascent was rounded up (title3; see "The line
  of a shrunk text style") ends by that rounded height: two title3 lines with 3.5 pt spacing
  are 25.17 + 22 = 47.17 → 47.5, not 46.83 → 47.
- A weight with a taller line keeps the style's pitch: bold title3 lines are 24 apart and the
  last 23 tall (five lines 119).
- The serif design at a style's own size has New York's ascent, descent and leading: the
  baseline is the ascent rounded (large title 28, where the default design's is 29), lines are
  ascent + descent + leading apart (body 18.51 + 0.49 = 19), line spacing takes the leading's
  place (body with 2 pt: 20.51), and a negative leading (title, −0.25) comes off the line that
  spacing adds to (33 + 2 = 35 apart).
- The serif design at a point size follows the system font's rule with New York's ascent
  (0.9521 of the size) and descent (0.2412): 24 pt is 29 tall on a baseline of 23, lines 29
  apart.

`TextLayoutTests` holds them, and `text/design-lines` two title3 cases and two in the rounded
design (captured twice, identical). Known difference, nine
cases, each a last baseline half a point higher here than in SwiftUI with the height equal:

| Font, no line spacing | Lines | SwiftUI last baseline | Ours | Height (both) |
|---|---|---|---|---|
| serif subheadline, regular | 2 / 3 / 5 | 29.5 / 46.5 / 80.5 | 29 / 46 / 80 | 33.5 / 50.5 / 84.5 |
| monospaced caption, bold | 2 / 3 / 5 | 27.5 / 43.5 / 75.5 | 27 / 43 / 75 | 31 / 47 / 79 |
| monospaced footnote, bold | 2 / 3 / 5 | 27.5 / 43.5 / 75.5 | 27 / 43 / 75 | 31 / 47 / 79 |

In these, ascent + descent + leading is a whole number in exact arithmetic (17, 16) and a hair
above it in Core Text's floating point (17.000000000000004), so SwiftUI rounds every later
baseline up a half point more than we do; with line spacing the cases agree.

Not measured: title2, callout and caption2 in the serif design, bold other than title3
with a weight override, the designs on iOS.

Open difference in the browser: Chromium reaches neither New York nor SF Mono on a Mac. The
names `ui-serif`, `ui-monospace`, `ui-rounded`, 'New York', 'SF Mono' and the system fonts' own
names all fall through (Playwright's Chromium 129 and Chrome 159, 2026-12-29), so the serif design
is drawn in Georgia, which has no optical sizes, the monospaced one in Menlo (0.602 of the size
wide for SF Mono's 0.618) and the rounded one in the system font. The eight-case fixture with
serif and monospaced text was tried in Chromium and failed: 4.27 % of pixels against the 3 % limit
and five frames; the serif case of `pressure/line-fonts` failed on its frames too. Those cases were
left out of the fixtures. 'SF Pro Rounded' resolves only where Apple's font download is installed.

## Height pressure (measured 2026-09-04, applied 2026-09-05)

A `Text` proposed less height than its lines need keeps `floor(height / line pitch)` lines, at
least one, and tail-truncates the last: the paragraph at 110 pt (five lines, 80 pt) keeps one
line in an 8 or 20 pt frame, two at 32 and 40, three at 48, four at 70 (`pressure/heights`); a
stack taller than its window squeezes its text the same way (`pressure/overflow`: the window's
120 pt leave 24 for the text, one line; `pressure/alone25` and `alone45` keep one and two lines).
`TextNode.textLayout(width:height:)` applies the rule to `sizeThatFits`, `dimensions(in:)` and
painting; a zero-height proposal (a stack's minimum-size probe) yields one line by trimming the
natural layout arithmetically, so the recorded engine sees no extra keys, while positive proposals
lay the kept lines out for real with the ellipsis (keys carry `;lN`).

On a Mac each line counts by its own fonts and the line spacing is in the pitch (macOS 27.0.1,
asked of SwiftUI's layout at every quarter point of height for seven fonts with spacings of 0,
2, 3.5 and 7 pt and five texts of several fonts): line k stays from the pitches of the lines
before it plus its own unrounded line, so five body lines with 2 pt spacing keep two from 38.62
(20.31 + 18.31), though the two are reported 39 tall, taller than the proposal; a caption under
a title stays from 33 + 14.78 = 47.78; the whole text stays from its own unrounded height (five
title3 lines from 118, where four pitches and the Core Text line are 117.67). Ours counted every
line by the first font's pitch plus the spacing and asked for the rounded height before. A cut
at a line break keeps the whole line and adds the ellipsis when that fits ("Hxg…", wider than
the uncut text when the width is free). `pressure/line-fonts` holds seven cases (captured
twice, identical; 0.01 % pixels). Not measured: the same on iOS (it keeps the rule above), a
wrapped text of several fonts through the recorded engine (the engine answers with one box, so
the lines are only known for one font or hard line breaks), `truncationMode` head and middle
at a line break.

**The line cut with an ellipsis** (macOS 27.0.1, asked of SwiftUI's layout, two runs agree):
a text style's line cut at a line break counts by Core Text's bare ascent plus descent, without
the leading or the rounded ascent of a whole line. Bold title3 cut to one line is 22 tall and
whole 23; two serif body lines with 2 pt between are 39.5 cut and 40 whole. 432 pairs of a whole
and a cut text (six styles, four designs, regular and bold, spacings 0, 2 and 3.5, one to three
lines) are held by `TextLayoutTests`; 48 pairs differ. Point-size fonts are the same cut and
whole (360 pairs). A line cut because it is too wide counts the same way from the second line
on, but a first line keeps its whole height (bold title3 23, four styles at 26 widths).

The ellipsis after a whole line that ends at a break is kerned with the letter before it: New
York's "Hxg…" is 34 wide, its parts 34.5. Measuring the two together gives SwiftUI's width for
280 of 280 words, sizes and designs, measuring them apart for 127. After a line that is too wide
the ellipsis stands on its own, as before; there our width is SwiftUI's in 719 of 832 cases and
the others looked at are half a point to a point off (not matched). These rules apply to the Mac
only. Not measured: iOS, a cut line of several fonts, the ellipsis at the head or in the middle.

The stacking of unrounded lines applies on iOS to text styles only: point-size fonts were not
measured there, and with the rule the wrapped titles of alerts and dialogs moved away from
their goldens (`ios/dialog/bottom-leading` 0.52 to 0.69 % of pixels).

Honouring height proposals exposed how stacks share height with texts, measured on the
`pressure/*` stack fixtures (Docs/elements/Layout.md): a `Spacer` stands aside with its minimum
reserved while the other children take equal shares in flexibility order, then the spacers split
what is left (`pressure/stack-spacer-*`, `spacer-min0/min30/roomy`); two texts of different
flexibility give the less flexible one its share first (`two-texts`, `two-texts-swapped`); equal
texts split evenly (`three-texts`: 32/32/32 in 100 pt); a row squeezes the same way
(`row-tight`). 15 fixtures exact in Tier A and Tier C.

## Fitting (macOS 26.6, `text/fit`, 2026-10-03)

"The quick brown fox" (13 pt, 124 wide) in narrowing frames with `lineLimit(1)`.

| Modifier | Frame | Result | Reading |
|---|---|---|---|
| `minimumScaleFactor(0.5)` | 120 | 118.5 × 15, baseline 12 | shrunk to about 0.95: the fitted width stays a little under the frame, so the scale is found by a search rather than the ratio |
| | 100 | 100 × 13, baseline 10 | about 0.81 |
| | 80 | 78 × 9, baseline 7 | about 0.63 |
| | 60, 40 | 60 × 8, 38 × 8 | the minimum (6.5 pt, an 8 pt line), then truncated with an ellipsis |
| `minimumScaleFactor(0.8)` | 100 | 99 × 13 | the minimum (10.4 pt) fits |
| | 80, 60 | 77.5 × 13, 58 × 13 | truncated at the minimum |
| `minimumScaleFactor(0.5)`, no limit | 80 | 63 × 32 | wraps instead of shrinking (nothing is truncated) |
| `lineLimit(2)`, `minimumScaleFactor(0.5)` | 60 | 60 × 32 | two lines fit: no shrinking |
| `.title`, `minimumScaleFactor(0.5)` | 100 | 96 × 17 | truncated at the minimum, 11 pt, in a 17 pt line: a shrunk text style's line is taller than a system font's of that size (see below) |
| `allowsTightening(true)` | 116, 112, 108, 100 | 116, 108.5, 101, 91 (plain truncation: 111, 111, 103.5, 93.5) | never fits the whole text (it would need 0.42 pt per character): each line holds one more character than plain truncation and is 2.5 pt narrower, a tightening of about 0.18 pt (a 72nd of the size) per character |
| `allowsTightening`, `minimumScaleFactor(0.5)` | 100 | 100 × 13 | shrinking takes over once tightening cannot fit |
| paragraph, `lineLimit(2)`, `allowsTightening` | 150 | 149.5 × 32 | the truncated last line holds more ("…several li…" for "…this…") |

### The sizes it settles on (macOS 27.0.1, `text/fit-sizes`, 2026-12-28)

A 61-character line (380.5 wide at 13 pt) with `lineLimit(1)`, captured twice, identical. The
fitted size is the largest multiple of a quarter point at which the line fits, counted in
points and not as a share of the font's own size, and it does not depend on the minimum as
long as it is not under it:

| Frame | `minimumScaleFactor` | Font | Result | Size |
|---|---|---|---|---|
| 380, 340, 300, 260, 200, 140, 100 | 0.1 | 13 pt | 374.5, 336.5, 297, 256.5, 200, 136.5, 96.5 wide | 12.75, 11.25, 9.75, 8.25, 6.25, 4.25, 3 pt |
| 300 | 0.1 | 13.1 pt, 20.4 pt | 297 × 12 both | 9.75 pt, as from 13 pt |
| 300 | 0.75, 0.5 | 13 pt | 297 × 12 | 9.75 pt (0.75 is exactly it) |
| 300 | 0.9, 0.8 | 13 pt | 296 × 14, 297 × 13 | truncated at the minimum (11.7 and 10.4 pt) |

Each width is CoreText's for the string at that size, and the next quarter point up is wider
than the frame in every row (seventeen frames from 380 to 60 pt were compared in a one-off
capture, all exact). The same capture on iOS 27.2 gave the same widths from the 17 pt body
font (374.5 … 56.5), so the rule is the same there; no iOS golden is kept yet because the iOS
text measurements for it are not recorded. Ours searched five halvings between the minimum and
1 before, which made the size depend on the minimum and land up to 3 % under SwiftUI's. Not
measured: wrapped text with a line limit above 1 and text of several fonts.

A line fits at a size by its unrounded width: "The quick brown fox" is 80.02 pt wide at 8 pt
and takes 7.75 pt in an 80 pt frame (`text/fit`), where wrapping would count it as 80. The
line of a system font at a size the table does not hold, shrunk or not, is its ascent and
descent each rounded on their own: the ascent, 0.9668 of the size, to the whole point is the
baseline, and the descent, 0.2109 of the size, is rounded up below it up to 21 pt and to the
nearest above (9.75 pt: 9 + 3 = 12; 21 pt: 20 + 5; 21.25 pt: 21 + 4). SwiftUI's own layout was
asked for every quarter point from 3 to 30 pt (227 sizes, macOS 27.0.1) and the table's whole
sizes from 9 to 40 agree; ours took the halfway line between whole sizes before (13 at
9.75 pt).

`text/fit-sizes` holds the five frames from 380 to 200 pt (captured twice, identical), and
`FitSizesTests` all eleven rows that fit against Core Text, width and height. The two rows cut at
their minimum still differ: 295 and 294.5 wide here (0.9 and 0.8), 296 and 297 in SwiftUI, heights
equal.

Open difference in the browser: Chromium spaces the letters of some fractional sizes up to
0.0005 em apart from Core Text (6.5, 7.25 and 8 pt among them), and below 6 pt it keeps widening
the spacing where Core Text keeps 6 pt's. With all thirteen rows the fixture was tried in Chromium
and failed: 6.51 % of pixels against the 3 % limit, and one width, the 100 pt frame's text at 3 pt,
92.5 there and 96.5 in SwiftUI. The rows left out for it are the 140 and 100 pt frames, the two cut
ones, and the four that repeat the 9.75 pt line from other fonts and minimums.

### The line of a shrunk text style

A text style shrunk by `minimumScaleFactor` keeps its own ascent and descent, scaled to the
fitted size, so its line is taller than a system font's of that size: a title shrunk to 11 pt
is 17 tall, an 11 pt system font 14. `Font.system(size:)` and the default font keep the plain
line above.

- **macOS**: the style's Core Text ascent and descent (title at 22 pt: 25.318 and 7.592; the
  ascent changes a little with the weight, the sum does not) scale with the size. The baseline
  is the ascent rounded to the whole point. The height is ascent plus descent rounded up to the
  half point; but up to 21 pt, when the ascent was rounded up, it is the baseline plus the
  descent rounded up to the whole point. So a title at 21 pt is 31.5 tall and at 20.5 pt 32
  (ascent 23.59 → 24, descent 7.07 → 8). Asked of SwiftUI's layout at every quarter point from
  each style's size down to 3 pt: all eleven styles, bold title and body, semibold title3, 757
  sizes, and the eleven styles in the rounded, serif and monospaced designs with those
  designs' own ascent and descent, 1545 sizes: all agree, the natural sizes included (bold
  title3's 23 pt line and the monospaced title3's are this rule).
- **iOS**: the baseline is the scaled ascent rounded to the half point and the height the
  scaled line rounded up to the half point, at every size; 32 fitted sizes per style on the
  27.2 simulator (two captures) agree with one ascent and line ratio per style
  (`SystemFontMetricsTables.iOSTextStyleFaces`).

`text/fit` reads 0.53 % with it (2.78 % before the fitted sizes and this line). Not measured:
a shrunk style at another Dynamic Type category (it keeps the plain line), weights other than
the style's own in the serif and monospaced designs and other than regular on iOS, the designs
on iOS, and wrapped shrunk text.

Implementation (`TextLayouter.layout`): the plain layout first; when it truncates and tightening
is allowed, the single-line case tries the exact tightening it needs (if ≤ 1/72 em per
character), else the maximum tightening is applied and the line truncates; then, with a
minimum scale below 1, the largest quarter-point size not under the minimum keeps the
largest layout that is not truncated (the fonts of every run scaled, the metrics of the scaled
sizes), or the layout at the minimum, truncated. The layout carries `scale` and `tightening`
so the painter draws the scaled fonts with the closed-up letter spacing. The recorded engine
keys both options (`;m0.5`, `;tt`), so Tier A is exact; Tier B and C hold the fixture's frames
to 10 % and its pixels to the looser bound: CoreText and Canvas2D measure the sample at 119.5
where SwiftUI reports 124, so the fitted lines land a few points off (a tightened line holds
"f…" at 108 where SwiftUI's holds "…" at 101) and the title truncates at the minimum.

## Rich text (macOS 26.6, `text/markdown`, `text/attributed`, `text/dates`, `text/inline-image`, 2026-10-03)

| Behaviour | Value | Probe |
|---|---|---|
| Markdown runs | "bold" 29 wide in the bold weight, "italic" 28.5 in the italic trait, "both" 30.5 bold italic, "code" 32.5 in the monospaced design, "a link" 32 in the accent colour, "struck" 38 with a strikethrough; the mixed sentence 213.5 | `bold`, `italic`, `both`, `code`, `link`, `struck`, `mixed` |
| Verbatim and escapes | `Text(verbatim: "**not** markdown")` keeps its asterisks (110.5); `"Escaped \\*stars\\*"` shows the asterisks (97.5) | `verbatim`, `escaped` |
| Code in a title | "Mono `code` and plain" in `.title3`: 146 × 23, the monospaced design's line (23) over the style's 22 | `codeTitle` |
| Attributed runs | "Hello " + "world" (`.title`, red) + " under" (underlined) + " up" (baseline offset 4) + " link": 169.5 × 33, the raised 13 pt part staying within the title's line | `attributed` |
| Inline presentation intents | strongly emphasized → bold, emphasized → italic, code → monospaced, strikethrough: 202.5 × 16 | `intents` |
| Dates and formats at UTC | `.date` "May 28, 2026" (83.5), `.time` "8:26 PM" (49.5), `.number` 3.14159 and 1,234, `.percent` 25%, `.currency(code: "USD")` $12.50, `.dateTime.year().month().day()` "May 28, 2026" | `date`, `time`, `number`, `int`, `percent`, `currency`, `dateTime` |
| Inline symbols | `Text(Image(systemName: "star"))` 16.5 × 16 (the symbol's image size at 13 pt), with " Starred" 65, "Rate ★ now" 76, the title star 28.5 × 33, "› Next" 42; with `.bold()` the star row grows to 16.5 (the bold symbol's height) | `star`, `starText`, `between`, `starTitle`, `chevron`, `boldStar` |

Implementation: a `LocalizedStringKey` literal is parsed when the text's parts are resolved
(`Text.parts`), each markdown run adding to the part's modifiers (`bold`, `italic`,
`monospaced`, `strikethrough`, `link`). `Text(AttributedString)` reads each run's attributes
through the key types (`_SwiftUIFontAttribute` and the rest; the key paths of
`AttributeScopes.SwiftUIAttributes` alias them) and builds a concatenation. An image part is a
`StyledRun` one object-replacement character long with `inlineWidth`/`inlineHeight` from
`SystemSymbolMetrics` at the part's font; the layouter measures such runs by those instead of
the string and grows the line to the height, and the painter draws the symbol's path on the
baseline by its descent (`_SymbolPainter`). The recorded engine lays text with inline runs out
through the layouter over the text runs' own unconstrained recordings, so Tier A stays exact.
A date part resolves against the environment's time zone and calendar (`_TextContext`); a live
style makes the node invalidate itself every second. A text with a link part becomes
interactive (`_Interactive.isInteractive`, which the hit test honours so plain text never
takes a press from the control around it); a press on a link's fragment opens it through
`openURL`, and hovering it shows the hand.

## Custom fonts (macOS 26.6, `text/custom-font`, Abel-Regular from Fixtures/Fonts, 2026-10-03)

| Behaviour | Value | Probe |
|---|---|---|
| Line height and baseline | the rounded ascent plus the rounded descent of the `hhea` table at the size, the baseline the rounded ascent: 13 pt 17/13, 20 pt 26/20, 40 pt 51/39 (measured at twenty sizes with `NSHostingView`: 15 pt is 19, not the unrounded sum's 20; 32 pt is 40, not 41) | `small`, `sample`, `large` |
| Traits | `.bold()` and `.italic()` on a face without those styles keep its metrics (CoreText synthesises them) | `bold`, `italic` |
| Baselines | a 20 pt custom text and the system body share a first-baseline row: the custom one's frame starts 7 above (its baseline 20 down against the body's 13) | `systemBase`, `customBase` |
| `relativeTo` | the same frame as the plain size | `relative` |
| Unregistered font | SwiftUI falls back to a face whose line equals the size: a harness that measures before registering gets 20 × 20 (the first run did; fonts register at startup since) | — |

Pipeline: `scripts/assets.py` finds font files under the source, parses `head`, `hhea`, `OS/2`,
`post` and `name` (no binary parsing at run time) and writes a `fonts` section keyed by
PostScript name with the copied file's path; `AssetCatalog.fonts` carries it to the hosts.
`Runtime.assetCatalog` registers the fonts' metrics (`CustomFontRegistry`) for the layouter's
`SystemFontMetricsTables.systemFontMetrics(for:)`; the canvas host adds a `FontFace` per name
and, when it loads, drops the engine's width cache and the runtime's layouts and lays out again
(`fontsDidLoad`); the native host, the pixel tier and the harness register the file with
`CTFontManager`. `ResolvedFont.key` names custom families so the recorded engine and the
harness's `FixtureFont.custom` agree.

## Dynamic Type (iPhone simulator, iOS 26, `ios/text/dynamic-*`; macOS 26.6, `text/dynamic-type`; 2026-10-11)

Apple docs: [dynamicTypeSize(_:)](https://developer.apple.com/documentation/swiftui/view/dynamictypesize(_:)-26aj0),
[DynamicTypeSize](https://developer.apple.com/documentation/swiftui/dynamictypesize),
[ScaledMetric](https://developer.apple.com/documentation/swiftui/scaledmetric).

- **macOS has no Dynamic Type**: `Text("Body").font(.body)` is 31 × 16 under `.xSmall`, `.large`
  and `.accessibility5` alike, and a `@ScaledMetric` of 20 stays 20 (`text/dynamic-type`). The
  macOS profile ignores `dynamicTypeSize`; the environment value still flows to hosted UIKit
  views as their trait.
- **iOS text styles take the category's point size** (the HIG table, measured on the simulator
  by `uk-fonts` and generated into `SystemFontMetricsTables.iOSDynamicTypeSizes` by
  `scripts/dynamic-type-table.py`): body 14 / 15 / 16 / 17 / 19 / 21 / 23 / 28 / 33 / 40 / 47 / 53
  from xSmall to accessibility5; caption2 stays 11 from xSmall to large. Each (style, category)
  has its own line (`style:body:XXXL` in `Fixtures/Goldens/ios/text-metrics.json`,
  `iOSScaledTextStyleMetrics`): body at xxxLarge is 33 on a 34.25 pitch, at accessibility4 66.5
  on a 66.17 pitch (the pitch below the line). `Font.resolve(in:)` keys the resolved font by the
  category (`ResolvedFont.sizeCategory`), so the recorded engine answers from the category's
  entries; `.bold()` keeps the category (`style:body:XXXL:w600`).
- **Multi-line heights at another category** are the unrounded line plus the pitches, rounded up
  to the half point: two lines of body at xxxLarge are 32.71 + 34.25 → 67 (not 33 + 34.25), the
  second baseline 24.5 + 34.25 → 59; at accessibility4 66.17 + 66.17 → 132.5. Height pressure
  keeps the lines whose rounded height fits (the xxxLarge paragraph keeps two lines in 90, the
  xSmall one keeps one line in 41.5: 20.5 on a 22.46 pitch). The rule is applied to scaled
  styles only; a bundled font's lines stay its rounded line times the count (`text/custom-font`).
- **`@ScaledMetric(relativeTo:)`** multiplies by the ratio of the style's line heights
  (ascender − descender + leading, `UIFont.lineHeight`) at the category and at large, then rounds
  to the display scale: 20 relative to body is 17.5 at xSmall, 22 at xLarge, 26.5 at xxxLarge,
  51 at accessibility4; relative to largeTitle 18.5 / 21 / 23.5 / 32; relative to caption2 20 up
  to large (its line does not change) then 27.5 / 34 / 63. Not the point-size ratio (that would
  give 16.5 / 22.35 / 27.06 / 55.3).
- **`dynamicTypeSize(_ range:)`** clamps the environment's size into the range
  (`...xLarge` under `.accessibility4` lays out at xLarge; a nested `.xSmall` inside wins), as
  `ios/text/dynamic-clamped` shows: "Clamped" 76 × 27.5, the scaled square 22.
- **The host's text size**: iOS Safari exposes the user's setting through the CSS keyword
  `-apple-system-body`; the canvas host reads a hidden span's computed size (17 at large) and
  maps the body table back to a category (`Runtime.hostDynamicTypeSize`, `UIKitScene`'s
  `preferredContentSizeCategory` follows too). Browsers without the keyword leave the style
  empty and the size stays large. `displayScale` in the environment is the host's pixel ratio.

## Control sizes (macOS 27.0.1 and iOS 27.2, `toggle/text-sizes`, `ios/toggle/text-sizes`, `ios/toggle/symbol-sizes`, 2026-12-31)

On macOS the font of text that is given none follows `controlSize`: 9 pt at mini, 11 at small, 13 from
regular up ("Apple" is 25.5 × 11, 30.5 × 14 and 35 × 16). Symbols, `Label` and a labelled row's value do
the same. A font that is set, `.body` and `.system(size: 13)` included, does not change, nor do the
labels beside a stepper or a labelled row, which are the body font. On iOS nothing changes: text, labels
and symbols keep the 17 pt body at every size. Two agreeing captures each.

`EnvironmentValues._defaultFont` holds the rule; text, symbol images and `Label` read it. The value under a
progress bar keeps 13 pt at every size (`progress/size-labels`); the value under a ring is assumed to.

Known difference: `SystemSymbolMetricsTable` has no 9 pt column and scales the 10 pt one. Of 15 symbols
measured at 9 pt, 9 are off by 0.5 to 1 pt in width or height (star, heart, gear, square, folder, bell,
house, trash, xmark); globe, plus, circle, person, checkmark and magnifyingglass match.

Known difference: the browser draws iPhone text about 15 % heavier than Apple does. The position is
right, but the ink is 1.12 to 1.16 times Apple's in `ios/toggle/text-sizes` and `ios/text/styles`, on both
painters, where the Mac's text is at 0.98 and our native iOS text matches Apple's pixel for pixel. The first
version of `ios/toggle/text-sizes`, 15 words and 10 symbols in one picture, was 3.73 % off, mostly for that
reason, over the 3 % limit. It is now two fixtures, which between them measure all it held. The likely cause is macOS's font
smoothing, which a desktop browser applies to canvas text: "Apple" at 17 pt on a blank page has 1.156 times
the ink in Chromium on a Mac with smoothing as without. Not fixed yet.

Not measured: text drawn by a `Canvas` (it stays at 13 pt), `TextEditor` (left as it was), and
`Font.default`.

## Open

- Dynamic Type: the navigation bar's titles, list rows and controls at other categories (iOS
  lays controls out taller; unmeasured), `Font.custom(_:size:relativeTo:)` scaling, the
  general multi-line rounding rule for unscaled fonts, Safari's `-apple-system-body` read only
  at launch (no change event).
- Custom fonts: `relativeTo` scaling with dynamic type, variable fonts and weight axes (a bold
  request is synthesised), the width cache of the browser before the face loads (text measured
  with the fallback face relayouts once; a page may show one frame of fallback text), fonts
  from `UIFont(name:)` in UIKitWeb, `Font.custom` with a font not in the catalog (the system
  face; names are not resolved against the OS's own fonts in the browser).
- Rich text: `Text(DateInterval)` and ranges, `Duration`, per-run `kern`/`tracking` (applied to
  the whole text), `backgroundColor` attributes (not painted), non-system images in text, the
  live date wordings (SwiftUI's "in 2 hours"/"2 hours ago" forms and thresholds are unmeasured),
  `AttributedString` on wasm is a stand-in with runs, containers, ranges and markdown but none
  of Foundation's views and indices.
- The tightening maximum
  (a 72nd of the size per character fits the four widths within rounding).

- **`textScale`**: see `Docs/elements/TextScale.md`.
- **Height pressure with mixed fonts on iOS**: the kept-line count uses the first part's pitch there (the Mac's is per line, see "Height pressure").
