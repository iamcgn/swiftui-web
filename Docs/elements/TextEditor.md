# TextEditor

Apple docs: [TextEditor](https://developer.apple.com/documentation/swiftui/texteditor),
[TextEditorStyle](https://developer.apple.com/documentation/swiftui/texteditorstyle),
[scrollContentBackground(_:)](https://developer.apple.com/documentation/swiftui/view/scrollcontentbackground(_:)).

## API surface

| API | Notes |
|---|---|
| `TextEditor(text:)` | implemented |
| `TextEditorStyle` (`.automatic`, `.plain`), `textEditorStyle(_:)` | implemented: the plain style paints no background; custom styles are not (the protocol exposes only that flag) |
| `scrollContentBackground(_:)` | implemented for the editor (`.hidden` removes its white background); lists and scroll views ignore it |
| `font`, `foregroundColor`, `lineSpacing`, `disabled` | honoured (a disabled editor keeps its black text, as on macOS) |
| Editing | the host's multi-line input: a transparent `<textarea>` over the text in the browser (typing, IME, caret, selection are the browser's), typing at the end of the text natively (Return inserts a newline) |
| `TextEditor(text:selection:)`, `TextSelection` (`range`, `insertionPoint`, `ranges`, `indices`, `isInsertion`) | implemented 2026-10-11: the host's selection (UTF-16 offsets) sets the binding; a binding change reaches the host's element once (`TextInputInfo.selection`) |
| `findNavigator(isPresented:)`, `findDisabled`, `replaceDisabled` | implemented 2026-10-11: a 32 pt bar at the editor's top (measured), matches highlighted, previous/next, Done, a Replace row; `findDisabled` keeps it away, `replaceDisabled` hides the checkbox |
| Scrolling of long content | implemented 2026-10-11: the wheel over an unfocused editor scrolls its lines (`_Scrollable`), the host's textarea scrolls while focused and the painted text follows (`textField(_:scrolledTo:)`), and a wheel scroll moves the textarea |
| `lineLimit` on editors | accepted, no effect (measured: four lines show under `lineLimit(2)`) |
| `writingToolsBehavior` | missing |

## Behaviour

`TextEditorNode` fills whatever it is proposed (like a scroll view; 100 × 100 unproposed,
unverified) and declares the default 8 pt stack spacing. It paints a white background unless
the plain style or `scrollContentBackground(.hidden)` removes it, then the text laid out at the
width minus 5 pt each side, clipped to its bounds, in the text view's font and lines (below)
plus the line spacing.
The text is pure black (not the primary 85 %) unless a `foregroundColor` is set. A press focuses
the editor through the runtime's text-field focus; its semantics carry a multi-line
`TextInputInfo` (line height and first baseline) for the hosts.

## Measured (macOS 26.2, `texteditor/basic`, `texteditor/sizing`, `texteditor/styles`, `texteditor/steps`, 2026-09-04)

| Property | Value | Probe |
|---|---|---|
| Frame | fills its proposal: 280 wide in a padded stack, 320 × 148 between texts at the default 8 pt spacing, 280 next to a 32 pt text in a row; `frame(width:height:)` honoured | `lines`, `fill`, `left`, `narrow` |
| Text origin | 5 pt in; the baseline 9 down (Helvetica 12, see below) | pixels of `lines`, `fill` |
| Line pitch | 12 ("World" 12 under "Hello"); `lineSpacing(10)` makes 22 | `lines`, `spaced` |
| Title font | `.font(.title)` (22 pt): the baseline 25 down | `title` |
| Colours | text black (0, 0, 0); `foregroundColor(.red)` honoured; disabled unchanged; no border or visible background against white | `red`, `disabled`, pixels |
| Wrapping | "…several lines" (265 pt of ink) stays on the first line at 270 pt: Helvetica 12 is narrower than the 13 pt system font | `wrapping` |
| Model changes | the text repaints; the echo text re-lays out | `texteditor/steps` |

## Verification (2026-09-04)

Tier A: all 4 fixtures exact, the `texteditor/steps` steps included. Tier B, frames exact in
Chromium and WebKit; Firefox's hinting shifts "Above" in `texteditor/sizing` (the known class).
Pixels: `basic` 2.6 % in every browser (the wrapped paragraph, listed approximate), `sizing`
≤ 0.45 %, `styles` ≤ 1.02 %, `steps` ≤ 0.76 %. Tier C: 2.60 / 0.35 / 0.97 / ≤ 0.68 %.
`TextEditorTests` cover sizing and spacing, the text's inset, baseline and pitch, the
background and its removal, colours and line spacing, focus and the host's input and submit.

## Corners (sw-texteditor, macOS 27.0.1, `texteditor/corners`, 2026-10-11)

| Property | Value | Probe |
|---|---|---|
| `findNavigator(isPresented: true)` on a 300 × 100 editor | a bar across the top: 17 pt controls from y 8 (a search field 8.5 → 126 with a magnifier and "Find", previous/next 135 → 171.5, "Done" 180 → 221.5, a "Replace" checkbox from 230), the band's bottom a soft shadow (26.5 → 31.5), the text starting at 32; the editor's frame unchanged | `find` (pixels). Re-read 2026-12-29 from the same golden (macOS 27.0.1), which replaces the figures above: 11 pt text; a capsule search field 8 → 118, 20 tall, inside a 1 pt border of black at 20/255, magnifier and menu chevron before "Find" at 32.5; previous/next 126 → 168.5 and "Done" 176.5 → 224, grey (20/255) with no edge, 5 pt corners (fitted); the checkbox at 232; the band ends in a soft shadow, 28.5 → 34.5. The Replace row, dark and right to left are not measured |
| `lineLimit(2)` on a four-line editor | all four lines show | `limited` |
| twenty lines in a 60 pt frame | the first five show, clipped at the frame; no indicator at rest | `long` |

The runtime composes the bar from its own controls at the measured frames (small control sizes
are not modelled, so the looks are the default controls' in 17 pt frames: Tier C 2.7 %, Tier B
2.7 %); matches of the field's query (case-insensitive) are highlighted in the text, the
current one stronger, previous/next step through them, Done sets the binding false, the
Replace checkbox adds a second 32 pt row (a field and a Replace button, unmeasured) that
replaces the current match. `TextEditorTests` cover the selection binding both ways, wheel and
host scrolling with the clamp at the end, the matches and highlights, Done, `findDisabled` and
`lineLimit`.

## The text view's font and lines (macOS 27.0.1, 2026-12-28)

Read from the `NSTextView` inside a hosted `TextEditor` (its font, and the TextKit 2 line
fragments), and matched against the existing goldens' ink:

| Editor | Font | Line, baseline |
|---|---|---|
| no font in the environment | **Helvetica 12** (AppKit's default for a text view; SwiftUI sets none) | 12, 9 |
| `.font(.system(size:))` | SF at that size | 13 pt: 16, 13; 17 pt: 20, 16; 22 pt: 26, 21 |
| `.font(.body)`, `.title`, `.largeTitle` (text styles) | the style's font | 19, 14; 33, 25; 39, 29 |
| `lineSpacing(6)` | | added to every line after the first |

A line is the font's rounded ascent plus its rounded descent and leading; for the system font
those are the values of the font table (`linePitch`, `baseline`). So the earlier reading (a 13 pt
text with a 12 pt pitch and tighter letters, "not reproduced") was Helvetica 12: the editor now
draws that, and the paragraph in `texteditor/basic` wraps as Apple's does. Tier C:
`texteditor/basic` 2.59 % to 0.00 %, `sizing` 0.35 % to 0.00 %, `styles` 0.97 % to 0.00 % (the
title's baseline was 24, is 25), `steps` 0.31 % and 0.68 % to 0.00 %, `corners` 2.34 % to 0.80 %,
`button/disabled-inputs` 0.19 % to 0.07 %, `dark/disabled-inputs` 0.31 % to 0.19 %. Frames unchanged.

The environment's traits (`texteditor/faces`, two identical captures, 16 editors; Tier C 0.00 %):

| Editor without a font | Face | Line, baseline |
|---|---|---|
| `bold()`, `fontWeight(.medium)` and heavier | Helvetica Bold | 12, 9 |
| `fontWeight(.light)` and lighter | Helvetica Light | 12, 9 |
| `italic()` | Helvetica Oblique | 12, 9 |
| `monospaced()` | Menlo 12; bold with `bold()`, never light or italic | 14, 11 |
| `fontDesign(.serif)` / `.rounded` / `.monospaced` | the system font's design at 12 pt (the serif one italic with `italic()`, the others not) | 14, 11 / 15, 12 / 15, 12 |

An editor with a font takes the traits as a text does (`.body` with `bold()` is semibold, a 13 pt
system font with `italic()` italic, with `monospaced()` the monospaced design; a serif 13 pt
line is 15 with the baseline 12 down). Fonts of other named families keep the earlier factors.
The native painter now picks a named family's bold or light face from the weight, as a browser
does from the CSS weight (it drew the regular face).

In the browser the font is the browser's Helvetica, with Arial, Liberation Sans and Arimo
(the same advances) behind it where there is none; the widths come from the browser. Tier B,
Chromium on this Mac, a fresh build, Canvas2D and WebGL (forced, on the GPU) alike: `basic`
0.52 % (was 2.6 %, and no longer listed approximate), `sizing` 0.15 %, `styles` 0.19 % and
0.18 %, `steps` 0.12 % / 0.18 % / 0.09 %, `corners` 1.07 %, `button/disabled-inputs` 0.19 %,
`dark/disabled-inputs` 0.24 %; frames exact. Not measured: WebKit, Firefox, a Linux browser
(CI compares these fixtures' pixels on the Mac only). iOS is unchanged (the body font).

## The iOS text view's lines (iOS 27.2, 2026-12-29)

`ios/texteditor/lines` and `ios/texteditor/styles` (two identical captures each; 24 editors of
two or three lines, read from the ink rows):

| Editor | Line, baseline under the frame's top |
|---|---|
| no font | the body font: lines 26 apart, the first baseline 26.5 down (the 8 pt container inset plus the body's 18.5); `bold()`, `italic()`, `monospaced()`, `fontDesign(.serif)` change the face, not the lines; `lineSpacing(6)` makes 32 |
| a text style | its pitch and baseline of the font table under the inset (title 42 and 39.5, title 2 34, headline 26, subheadline 23, callout 25, footnote 21), except four that sit half a point lower (large title, title 3, caption, caption 2) and the large title's lines, 48.5 apart |
| `.system(size:)` | the font's own unrounded line: 13 pt 15.5 apart with the baseline 20.4 down, 17 pt 20.3 and 24.2, 24 pt 28.6 and 30.9 |
| `.system(size: 17, design: .serif)` | the same ratios (20.3 and 24.2) |

It drew every font at a pitch of 0.955 of its size (16 for the body font) from a top gap
measured for one body line only. Tier C: `ios/texteditor/lines` 0.23 %, `styles` 0.23 %;
`ios/controls/disabled-inputs` and `ios/dark/disabled-inputs` unchanged (0.05 %, 0.06 %). What
is left in the two fixtures is open: a named family keeps the earlier factors (Helvetica 17:
Apple's lines 19.5 apart with the cap top 12 down, ours 2.5 lower; Helvetica 12: 13.5 and 11),
and the large title's second line is half a point off (Apple's tops 49.5 apart, bottoms 48.5).

## Not yet covered

The caret inside the text natively, `writingToolsBehavior`,
the Replace row's looks, scroll indicators of the editor, the unverified ideal size, the top gap
on iOS for named families and the serif design at a fixed size.

2026-12-26 (`dark/disabled-inputs`, `ios/controls/disabled-inputs`, `ios/dark/disabled-inputs`
`editor`): in dark the ground is (30, 30, 30) on macOS and black on iOS, the text white (it was
white ground and black text). iOS: the body text's cap top is 14.5 below the frame's top
(`textEditorTopGap`), 5 in from the side; the other fonts and the line pitch were measured on 2026-12-29 (above).
A disabled editor looks like an enabled one on both platforms.
