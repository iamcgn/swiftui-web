# redacted, privacySensitive, unredacted

Apple docs: [redacted(reason:)](https://developer.apple.com/documentation/swiftui/view/redacted(reason:)),
[RedactionReasons](https://developer.apple.com/documentation/swiftui/redactionreasons),
[privacySensitive(_:)](https://developer.apple.com/documentation/swiftui/view/privacysensitive(_:)),
[unredacted()](https://developer.apple.com/documentation/swiftui/view/unredacted()).

## API surface

| API | Notes |
|---|---|
| `redacted(reason:)`, `RedactionReasons` (`placeholder`, `privacy`, `invalidated`), `redactionReasons` environment | implemented; `invalidated` draws the content as it is, as SwiftUI does |
| `privacySensitive(_:)` | implemented |
| `unredacted()` | implemented |
| Placeholders for text and system symbols | implemented (measured) |
| Placeholders for catalog images | implemented: the image's frame filled with the placeholder ink (measured 2026-10-11, `image/corners` `placeholder`: black at 13.7 %; the dark ink in `dark/images`) |
| Custom placeholder shapes, `RedactionReasons.invalidated` styling, shimmering | missing |

## Behaviour

`redacted(reason:)` adds the reasons to the environment's `redactionReasons`, `unredacted()`
clears them, `privacySensitive` sets a flag; nothing about the tree changes. Two environment
questions decide painting:

- `_usesPlaceholderLayout`: the placeholder reason on content that is not privacy-sensitive.
  A `Text` then lays out a placeholder string instead of itself: one non-breaking character per
  character of the text (spaces included) at the placeholder advance for the font's size and
  design, on the font's own line, so lines wrap by character; a single line is `count × advance` rounded to the nearest half point.
  A system symbol takes the placeholder frame, the same for every symbol.
- `_drawsPlaceholders`: the placeholder layout, or the privacy reason on privacy-sensitive
  content, which keeps its plain layout under the bars.

Bars are `fillRRect`s in `_placeholderColor` (13.7 % ink: black in light, white in dark), one per
line, standing on the baseline, as tall as the font's cap height rounded up to the half point,
with corners a fifth of that height; a wrapped placeholder line's bar stretches to the frame and
the last line keeps its own width. Symbols paint a square of the point size centred in their
frame. Shapes, colours and control chrome are untouched: a button keeps its border around a bar,
a toggle keeps its checkbox. A privacy-sensitive text under the placeholder reason alone draws
as itself (measured), as does everything under `invalidated`.

## Measured (macOS 26.2, `redacted/placeholder`, `redacted/widths`, `redacted/privacy`, 2026-09-04)

| Property | Value |
|---|---|
| Placeholder advance per character (spaces included; letters, digits and weight irrelevant) | 11 pt: 5.45, 13 pt: 6.30, 17 pt: 7.90, 22 pt: 10.50, 26 pt: 12.95 (no fixed fraction of the size: SF's optical sizes); the line width rounds to the nearest half point ("a b c d e" 56.5, "x" 6.5) |
| Wrapping | by character: 40 characters in 100 pt make three lines of 15, 15 and 10; the first two bars span the full 100 pt, the last 62.5 |
| Bar | from the baseline up by the cap height rounded up to the half point (9.5 pt at 13 pt, 16 at the 22 pt title); ink 35/255 black; corners about a fifth of the height |
| Symbol placeholder | a square frame of `round(1.18 × size)` on macOS 27.0.1 (13 at 11 pt, 15 at 13, 20 at 17, 26 at 22, 31 at 26, 40 at 34; recaptured 2026-12-25) with a square of the point size centred. macOS 26.2 made the frame `round(1.145 × size)` tall, a point less from 17 pt up (20 × 19, 26 × 25, 31 × 30, 40 × 39); the same for `star`, `gear` and `chevron.right` |
| Privacy | `privacySensitive` text under `.privacy` keeps its plain width (85 for "Hidden secret") under a bar; other text is untouched |
| Placeholder + privacySensitive | draws as itself |
| Layout of everything else | unchanged |

## Measured (macOS 27.0.1, `redacted/views`, `redacted/fonts`, 2026-12-23)

| Property | Value |
|---|---|
| Advance by font | The default design keeps the table above. The rounded design is wider: 5.95, 6.90, 8.70, 11.10 and 13.10 at 11, 13, 17, 22 and 26 pt (ten characters 59.5, 69, 87, 111, 131). Every other font takes one narrower advance, 5.35, 6.25, 7.80, 10.10 and 11.75 (53.5, 62.5, 78, 101, 117.5): the monospaced and serif designs and named families alike (the bundled Abel in the fixture; Menlo, Georgia and Helvetica gave the same widths in a first version of it). So a monospaced placeholder is narrower than its text, not as wide. Bold and italic change nothing |
| Default design at 13 pt | 6.292 to 6.295 rather than 6.30: eleven characters are 69 wide, six 38 and thirteen 82 |
| Bar height by font | the default design's cap height as before (8, 9.5, 12, 16, 18.5 at 11, 13, 17, 22, 26 pt); the rounded design the same except 15.5 at 22 pt (0.7036 of the size fits all five); every other font 7.5, 9, 11.5, 15, 17.5, about two thirds of the size, whatever its own capitals measure (Abel's bars are the monospaced design's) |
| Line | the font's own, as for the text itself: a 17 pt serif placeholder is 21 high and wraps on a 21 pt pitch (two lines 42), Abel's lines are 14, 17, 22, 28 and 33 |
| Serif design's line | 13 at 11 pt, 16 at 13, 21 at 17, 24 at 20, 26 at 22, 31 at 26 (the default design: 14, 16, 20, 24, 26, 30); first baseline 10, 12, 16, 19, 21, 25. This is the text's line with or without redaction; the three sizes that differ are in `macOSSerifPointSizeLines` |
| Privacy on views that are not text | a `privacySensitive` catalog image is its frame in the placeholder ink, a symbol the placeholder square in its own frame, a `Label` a square and a bar, a button its bezel around a bar, and a stack hides each text in it; `Color` and a filled shape draw as they are |
| Placeholders for images | a catalog image, a resized one and one clipped to a circle are their frame or clip in the placeholder ink |
| Checkbox toggles (measured, not reproduced) | Under the placeholder reason, or privacy-sensitive under the privacy reason, a checked checkbox keeps its accent box and draws an 11.5 pt square of white at 16 % where the check was; an unchecked one is unchanged; a switch that is on draws its track grey (black at 17 %) instead of the accent colour. A toggle that is not sensitive under the privacy reason, and any toggle under `invalidated`, draw as usual. The 26.2 golden shows the check kept; this renderer still draws that |

Two harness lessons repeated here: the first placeholder fixture was too short for its stack and
SwiftUI dropped the wrapped paragraph to fewer lines (height pressure), and `star.fill` at the
title size is not in the symbol table (its fallback size differs), so the fixture uses `star`.

## Verification (2026-09-04)

Tier A: 3 fixtures exact. Tier C: 0.01 %, 0.10 %, 0.01 %. Tier B: Chromium and WebKit 3/3
exact frames; Firefox 2/3 (one plain word in its known hinting class). `RedactionTests` cover
the widths and rounding, the bar command, character wrapping with stretched bars, privacy on the
plain layout, the placeholder-and-sensitive exception, `unredacted`, `invalidated`, and symbol
frames and squares.

## Not yet covered

The exact corner radius; a checked toggle's square and a redacted switch's grey track (measured
above); the advance of the rounded and other designs at text styles rather than point sizes
(assumed the same per point size); the serif design's line at sizes that were not measured.
