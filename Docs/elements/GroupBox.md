# GroupBox

Apple docs: [GroupBox](https://developer.apple.com/documentation/swiftui/groupbox),
[GroupBoxStyle](https://developer.apple.com/documentation/swiftui/groupboxstyle).

## API surface

| API | Notes |
|---|---|
| `GroupBox(content:)`, `GroupBox(_ title, content:)`, `GroupBox(content:label:)`, `GroupBox(_ configuration:)` | implemented |
| `GroupBoxStyle`, `GroupBoxStyleConfiguration` (`label`, `content`), `.automatic`, `groupBoxStyle(_:)` | implemented |
| The macOS 26 look (a rounded card, no border) | implemented from the golden; earlier macOS borders are not offered |

## Behaviour

`DefaultGroupBoxStyle` is a leading-aligned `VStack` with 3 pt spacing: the label (when there is
one) in the subheadline font 10 pt in from the leading edge, then the content padded 5 on every
side over a `RoundedRectangle` of radius 12 filled black at 8/255. The box is as wide as the
wider of the label plus its inset and the card, so a wide label sticks out to the right of a
narrow card and a wide card centres nothing.

On iOS it is one card around both (the iOS section below): a centred `VStack` of the label, in
the headline font at the leading edge of a full-width row, and the content, padded 16 over a
continuous rounded rectangle of radius 8 in the secondary system background, the fill
alternating with the depth of boxes in boxes.

A checkbox directly under a text inside the box sits 6 under it: the checkbox's spacing
replaces the text's 8.15 (declared in the text-to-text category, where the lower neighbour's
value applies, `Docs/elements/Toggle.md`); text fields keep the text's distance (form fixtures).

## Measured (macOS 26.2, `groupbox/basic`, 2026-09-04)

| Property | Value | Probe |
|---|---|---|
| Card | content + 5 on every side; radius 12 (from the corner ramp at 2×), fill black 8/255 (dark: white 8/255, a nested box compositing to 16/255, read from the capture's alpha; `dark/groupbox`, macOS 27.0.1, 2026-12-25), no border | `plain` (89.5 × 26 around 79.5 × 16), pixels |
| Label | subheadline (11 pt, 16 line) at x 10, primary colour; 3 between it and the card (19 to the card's top) | `titled`, pixels |
| Width | max(label + 10, card): a 72.5 wide `Label` makes an 82.5 box over a 40.5 text; a 62 content makes a 72 box under a 52 label | `custom`, `customLabel`, `titled` |
| Stretching | `frame(maxWidth: .infinity)` content fills the window less 10 | `wide`, `wideContent` |
| Nesting | inner 53.5 × 45 inside outer 63.5 × 74 | `inner`, `outer` |
| Text over checkbox inside the box | 6 (the checkbox's), not the text's 8.15 | `content` (40.5 = 16 + 6 + 18.5) |

## Verification (2026-09-04)

Tier A: `groupbox/basic` exact. Tier B: Chromium 0.60 %, WebKit 0.32 %; Firefox 0.62 % with `inside`
0.5 narrower (its glyph-hinting class: "Inside" measures 36, not 36.5). Tier C: 0.32 %. `GroupBoxTests` cover the
card and label geometry, widths, nesting, a custom label and a custom style.

## In a columns form (macOS 27.0.1, `groupbox/form`, 2026-12-25)

Two identical captures of a columns form holding a labelled row, a titled box, a box with a
toggle and a labelled row, an untitled box and another labelled row.

| Measured | Apple | We drew |
|---|---|---|
| Labelled row to the box under it | 8.15 | 1.5 |
| Box to box | 8 | 6 |
| Box to the labelled row under it | 4.74 | 0 |
| A box whose content is a toggle and a labelled row | one card, the two as a centred column 4.74 apart (the toggle's 70 centred over the row's 77), 68.25 tall with its title | a card per view, 60.5 tall |
| That box's place | 48.5 left of the control column (x 113.5): its row's label, the 8 pt gap and the card's 5 pt padding, so the row's value starts on the form's control column | on the control column (x 162) |
| A box with plain content | on the control column, like any row without a label | the same |

So a box keeps the plain distances from its neighbours rather than those of the text at its
edges (a text row's own 8.15 under it and 4.74 above it are the text's), its content is a column
of its own, and the control-column guide of a labelled row inside reaches the form through the
box. That last part is SwiftUI's rule for a guide with an `AlignmentID` of its own crossing a
stack (the control column is one): the stack's value is the mean of its children's explicit
values, and it has none when no child has one. It was first applied here to every guide
across a `VStack`; `layout/guide-crossing` (2026-12-26) showed that edge and centre guides
do not cross, and that custom ones cross rows and `ZStack`s too (Docs/elements/Layout.md).
All ten frames exact; Tier C 0.02 %. Not measured: an untitled box holding a labelled row.

## iOS (`ios/groupbox/stack`, `ios/dark/groupbox`, iOS 27.2, 2026-12-25)

Two identical captures each. On iOS the box is a different thing from macOS's: one card around
the label and the content. We drew the macOS one there (a subheadline label above a 5 pt
padded card at black 8/255).

| | Apple (iOS 27.2) | Ours before |
|---|---|---|
| Card | around the label and the content, padded 16 on every side, continuous corners of radius 8 | around the content only, padded 5, radius 12 |
| Fill | the secondary system background: (242, 242, 247) light, (28, 28, 30) dark | black or white at 8/255 |
| A box in a box | white, then (242, 242, 247) again a level deeper; dark (44, 44, 46), then (58, 58, 60) | the same translucent ink, compounding |
| Label | the headline font (17 pt semibold, 24.5 tall) at the card's leading edge, in a row as wide as the box is offered | subheadline, 10 in, above the card |
| Width | a labelled box fills the offered width (288 of 320 under 16 pt of padding); an unlabelled one hugs its content (99.5 + 32) | both hugged |
| Content | a centred column under the label, at the stack's own distances: 2 from the label to a text and between texts, 14.81 from the label to a toggle or to another box, 8.43 from a toggle to a text | 3 under the label |
| Box to its neighbours | 8 to another box, 14.81 under a text, 8.43 above one: the plain distances, not those of the texts at its edges | the edge texts' distances (2 between two boxes) |

All frames exact in both fixtures (eighteen and eleven probes); Tier C 0.68 % and 0.55 %. The
fills past three levels are not measured (light repeats the two, dark stays at the third).

As a row of a form or a list (`ios/groupbox/form`, `ios/groupbox/list`, two identical captures
each) the box is the same card: (242, 242, 247) on the row's white, padded 16, the row's own
15 pt above and below it. A labelled box is as wide as the row's content (248 in a form's card,
288 in a plain list) and an unlabelled one hugs its content at the row's leading edge. We drew
the content bare under a subheadline label in a form and the macOS card in a list. All frames
exact in both. Not measured: the row in dark, and a box in a macOS grouped form's row on iOS
terms (macOS keeps the bare content measured in `form/grouped`).

## Not yet covered

The pre-macOS-26 bordered look, labels with accessory views. Inside a grouped
form the content sits bare under the label (`form/grouped`, Docs/elements/Form.md, 2026-10-04).
