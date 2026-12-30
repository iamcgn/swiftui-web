# DisclosureGroup

Apple docs: [DisclosureGroup](https://developer.apple.com/documentation/swiftui/disclosuregroup),
[DisclosureGroupStyle](https://developer.apple.com/documentation/swiftui/disclosuregroupstyle).

## API surface

| API | Notes |
|---|---|
| `DisclosureGroup(_ title, content:)`, `DisclosureGroup(_ title, isExpanded:content:)`, `DisclosureGroup(isExpanded:content:label:)`, `DisclosureGroup(content:label:)` | implemented; without a binding the group keeps its own state (collapsed at first) |
| `DisclosureGroupStyle`, `DisclosureGroupStyleConfiguration` (`label`, `content`, `isExpanded` with its binding), `.automatic`, `disclosureGroupStyle(_:)` | implemented |
| The expand/collapse animation | implemented (2026-10-04): a press on the row toggles under the default animation, so the group's frames tween while the content is uncovered from its top; a binding changed outside a transaction snaps |
| `DisclosureGroup` inside `List` (outline rows), `OutlineGroup`, `List(_:children:)` | implemented 2026-09-19 (Docs/elements/List.md, "Outline") |
| The chevron glyph | approximate: a 1.5 pt stroke matching the measured ink (Tier C 0.04 %); SwiftUI draws the `chevron` symbol |

## Behaviour

`AutomaticDisclosureGroupStyle` stacks a row and, when expanded, the content. The row is a plain
`Button` toggling the binding: the chevron (6.5 wide, 8 tall, a 1.5 pt grey stroke at black
64/255, pointing right when collapsed and down when expanded), 5, the label, padded 4 above and
below, stretched to the full width and leading-aligned; the content is a centred `VStack` right
under the row (no spacing), so a text over a checkbox keeps their own 6.

## Measured (macOS 26.2, `disclosure/basic`, 2026-09-04)

| Property | Value | Probe |
|---|---|---|
| Row | full width, 24 tall for a 16 pt text label (4 above and below); a 24 pt `Label` makes a 32 row | `group`, `expanded`, `customLabel` |
| Label | at x 11.5 (the chevron's 6.5 and 5) | `customLabel` |
| Chevron | grey (191 over white = black 64/255); collapsed ink 1.5…4 × 8…16, expanded 0…6.5 × 10…14 | pixels |
| Expanded | the content directly under the row, centred; a text then a toggle 6 apart: 24 + 16 + 6 + 18.5 = 64.5 | step `expand` (`group`, `inside`, `toggle`) |
| Nesting | the inner group's row and content at the outer group's full width (no indent) | `inner`, `outer`, `nested` |

## iOS (iOS 27.2, `ios/disclosure/basic` and `ios/disclosure/form`, 2026-12-25)

Two captures each, identical.

| Property | Value | Probe |
|---|---|---|
| Row in a stack | full width, 32.5 tall for a body label (4 above and below) | `closed`, `open`, `custom` |
| Label | at the leading edge, in the accent colour (0, 136, 255), a custom label too | `customLabel`, pixels |
| Chevron | black, 2 pt, at the trailing edge: pointing right its ink is 7 × 12, 1 in from the edge and 0.25 below the row's middle; pointing down 11.5 × 7.5 at the edge, 1 below | pixels |
| Expanded | the content directly under the row, centred, at the column's own distances (two texts 2 apart) | `shown`, `second`, `inside` |
| Distances | 8 between two groups whose first is closed; after an open group what its last child asks (14.81 after a text before a group, 2 before a text) | `open`, `custom`, `below` |
| In a form | the label is a row as wide as the card's content (248 of 320) in the label colour, the same chevron against the content's trailing edge; each child is a row of its own 20 further in, and the separators start at each row's own leading edge | `closed`, `shown`, `second`, `row`, pixels |

The row is a button and keeps the default distances whatever its label is. In a list the whole
label row toggles the group here; that is not measured on a device. The chevron is drawn as two
strokes, not Apple's glyph.

## The content's clip and the reveal (2026-12-30)

At rest (`disclosure/clip`, macOS 27.0.1, and `ios/disclosure/clip`, iOS 27.2; two identical
captures each): the content is cut at its own bounds, not the group's. Squares that hang 10 over a
60 × 40 content show only the part inside it, on every side; a content wider than its group shows
whole.

While it changes (macOS 27.0.1 in a scratch window, iOS 27.2 in a scratch app on a simulator; a
4 s linear animation drawn into bitmaps six times each way, two runs each with the same picture):

| | Apple, both systems unless named |
|---|---|
| Opening | the content stands at its final place at full strength from the start and is uncovered from its top down; what is below the group follows the uncovered edge |
| Closing | the content is gone from the first picture on; the group's end moves up |
| Chevron, macOS | the two chevrons crossfade, in step with the group; the glyph does not turn |
| Chevron, iOS | the one chevron turns a quarter clockwise, in step with the group, and back |

Ours faded the content in and out, and the chevron changed at once. Now as above
(`DisclosureAnimationTests`). The point the iOS chevron turns about is derived: the one point about
which a quarter turn takes the first measured glyph's centre to the second's, 5.5 in from the edge
at the row's middle. The curve was the linear one the scratch views asked for, not a press's own.

## Verification (2026-09-04)

Tier A: `disclosure/basic` exact, expand step included. Tier B: Chromium ≤ 0.28 %, WebKit 0.04 %, Firefox ≤ 0.35 %
with the expanded step's "Inside" in its glyph-hinting class (36 for 36.5); Tier C 0.04 %.
`DisclosureGroupTests` cover the row, the chevron, toggling by press, own state and a custom style;
`DisclosureAnimationTests` the animated press.

## Not yet covered

The curve a press animates with, the exact chevron glyph (approximate
stroke), hover looks, keyboard toggling (Space works through the button).

2026-12-26 (`button/disabled-more`, `dark/disabled-more`, `ios/controls/disabled-more`,
`ios/dark/disabled-more`): a disabled group dims its label and not its chevron. macOS: the label at
half strength (black at 108/255), the chevron the enabled (191, 191, 191); in dark the chevron is
white. iOS: the label in the disabled ink ((60, 60, 67) at 76/255), the chevron as enabled.
