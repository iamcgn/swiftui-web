# Layout core (stacks, Spacer, Divider, frame, padding, fixedSize, layoutPriority, alignment guides)

Apple docs: [Layout](https://developer.apple.com/documentation/swiftui/layout),
[HStack](https://developer.apple.com/documentation/swiftui/hstack),
[frame(minWidth:…)](https://developer.apple.com/documentation/swiftui/view/frame(minwidth:idealwidth:maxwidth:minheight:idealheight:maxheight:alignment:)),
[Spacer](https://developer.apple.com/documentation/swiftui/spacer).

## Measured constants (macOS 26.2, SwiftUI 7.2.5, goldens 2026-09-02)

| Constant | Value | Fixture |
|---|---|---|
| `.padding()` default | 16 pt on every edge | `layout/padding-default` |
| `.scenePadding()`, `.scenePadding(.horizontal)`, `.scenePadding(.minimum, edges:)` | 20 pt on each edge named, the minimum placement the same (macOS 27.0.1, 2026-12-25; captured twice, identical). On iOS 27.2 it is 16 pt, the default padding's length, on every edge named and for the minimum placement (`ios/drawing/scene-padding`, captured twice, identical; ours matched unchanged) | `layout/scene-padding`, `ios/drawing/scene-padding` |
| Default stack spacing (non-text neighbours) | 8 pt | `layout/spacing-default`, `layout/vstack-spacing-default` |
| `Spacer` default `minLength` | 8 pt | `layout/spacer-min-length` |
| Spacing between a `Spacer` and its neighbours | 0 (no categories in common) | `layout/spacer` |
| `Divider` thickness | 1 pt; fills the cross axis | `layout/divider` |
| `Divider` colour (macOS 27.0.1) | black at 25/255, white at 25/255 in dark; it fills its frame | `layout/divider`, `dark/divider` |
| `Divider` forms (macOS 27.0.1, captured twice, identical) | under `foregroundStyle(.red)` the line is the red at 18 % (the style's fourth level); `tint` does not colour it; in a taller frame the 1 pt line stays centred; padding, a background (behind), an overlay (over), `opacity`, a `ZStack` and `scaleEffect` matched as they were. Not measured on iOS | `layout/divider-forms` |
| `Divider` on iOS 27.2 | 0.5 pt of (60, 60, 67) at 74/255, (84, 84, 88) at 153/255 in dark: UIKit's separator, not a list's line | `ios/divider/basic`, `ios/dark/divider` |
| `Divider` under a foreground style or tint on iOS 27.2 | neither changes the line (macOS colours it with a foreground style: `layout/divider-forms`); a background or overlay covers it, an opacity multiplies it, and in a taller frame the line stays 0.5 pt, centred. Two identical captures, 2026-12-27, 0.00 % | `ios/divider/styled` |
| `Color` ideal size (`fixedSize`) | 10 × 10 | `layout/fixed-size` |

## What a stack and a frame ask of their neighbours (macOS 27.0.1 and iOS 27.2, 2026-12-25)

Measured between dividers in `layout/spacing-frames` and `ios/layout/spacing-frames` (two captures
each, identical). A text stands 4.74 under a divider and 8.15 over one on macOS, 8.43 and 14.81 on
iOS; a plain view 8 on both.

| Between dividers | Above it | Below it |
|---|---|---|
| `HStack`, `VStack` or `ZStack` of texts | a text's (4.74 / 8.43) | a text's (8.15 / 14.81) |
| `HStack` of texts and a plain view | not measured under a divider | a text's (8.15 / 14.81) |
| `HStack { Spacer(); Color }` | 8 | 8 |
| `VStack { Color; Text }` | 8: the first child's | a text's: the last child's |
| `VStack { Text; Color }` | a text's: the first child's | 8: the last child's |
| a text in `.frame(height: 40)` | 8 | 8 |
| a row of texts in `.frame(height: 40)` | 8 | 8 |
| a text in `.frame(width: 100)` | a text's | a text's |

So a stack adds no preference of its own: along its axis it asks what its first child asks before
it and what its last child asks after it; across its axis it asks what all its children ask,
merged (`StackLayoutEngine.spacing(of:axis:)`). Before this a stack merged every child on every
edge and added a zero default, which put a row of texts 8 under a divider on macOS and a column
ending in a plain view a text's distance above what followed. A frame of a set height replaces
the distances above and below with the default; a frame of a set width leaves them. Whether a set
width resets the distances at the sides is not measured (a text's are the default there anyway),
nor is a flexible frame's minimum or maximum height.

## The offer a stack places a child with (macOS 27.0.1 and iOS 27.2, 2026-12-26)

`layout/stack-offer` and `ios/layout/stack-offer` (two identical captures each; every frame the
same on both platforms). The fixture's layout answers half of its offer plus 30 on each axis,
so offering it its own answer gives a different size, and it places its marker a quarter of the
offer it is placed with, which makes that offer readable. Found by agent 2b with an unframed
`Grid` of flexible cells in an `HStack`.

| Case | Share offered | Answer (frame) | Marker (placement offer / 4) |
|---|---|---|---|
| `HStack` in 440: 112, 96, the layout, spacing 16 | 200 | 130 | 50, so placed with 200 |
| `HStack` of two layouts and a flexible colour | 136, then (408 - 98) / 2 = 155 | 98, 107.5 | 34 and 38.75: 136 and 155 |
| `VStack`: 40, 30, the layout, spacing 8 | 190 | 125 | 47.5: 190 |
| `VStack` in `frame(width: 100, height: 120)` | 120 | 90 | 30: 120 |
| `padding(10)` around the layout | 188 x 256 | 124 x 158 | 47 x 64: the offer less the padding |

A stack places each child with the share it offered it in the sizing pass, not with the size
the child answered. Ours proposed the answer again, so such a child was laid out a second
time for a smaller offer (95 for 130 in the first row) while the stack still counted 130.
`_StackAxisLayout` now keeps each share next to the size it produced and places with it;
children that were not offered a share (rigid ones, and bounded ones given their maximum) are
placed with their size as before.

## A stack offered nothing across its axis (macOS 27.0.1 and iOS 27.2, 2026-12-26)

`layout/fixed-stack-cross` and `ios/layout/fixed-stack-cross` (two identical captures each; iOS
differs only in its half-point dividers). Found by agent 2b under `fixedSize()`.

Offered no size across its axis (under `fixedSize`, or a row in a vertical scroll view), a
stack is as large across as its largest child, and then offers every child that size across.
Along the axis the stack's size counts the children's first answers.

| Case | Apple |
|---|---|
| Fixed `HStack`: a colour with ideal 20 x 10, a 10 x 30 box, a plain colour | 48 x 30; the colours 20 x 30 and 10 x 30 |
| Fixed `VStack`: the same turned | 30 x 38; the colours 30 x 10 |
| Fixed `ZStack`: a colour behind a 30 x 20 box | the colour 30 x 20 |
| Fixed `HStack` with a 10 x 40 box | a `Divider` 40 high; `frame(maxHeight: 25)` 25, centred; `frame(width: 12)` 12 x 40 |
| ... and `Color.aspectRatio(2, .fit)` | counted 10 wide in the stack's 59, placed 80 x 40: offered nothing along the axis and 40 across |
| Fixed `VStack` 60 wide | a `Divider` 60 wide; the ratio colour counted 10 high, placed 60 x 30 |
| Fixed `ZStack(alignment: .topLeading)` of 40 x 30, `frame(maxWidth: 20, maxHeight: 50)`, 60 x 6 | 60 x 30; the capped colour 20 x 30 |
| A `VStack` of a colour and a 16 x 6 box inside a fixed `HStack` with a 30 pt box | the column 16 x 30, its colour 16 x 22 |
| A row in a vertical `ScrollView` 200 wide: a 10 x 24 box, a colour, a divider, a 10 pt wide colour | the row 200 x 24; the colour 167 x 24, the divider 24 high |
| Fixed across only (`fixedSize(horizontal: false, vertical: true)`, 60 wide) | 60 x 30, the colour 46 x 30 |

Ours offered nothing across at placement too, so the flexible children kept their ideal 10
(the colour 20 x 10 beside the 30 pt box, the divider 10 high). `_StackAxisLayout.makePlan`
now measures the children a second time with the stack's cross size when none was offered and
`ZStackLayout` places with its own size on the axes nothing was offered on; a stack offered
nothing along its axis offers its children nothing along it at placement.

## A flexible frame around content larger than its offer (macOS 27.0.1, 2026-12-26)

`layout/flex-frame-overflow` (two identical captures). First seen by agent 2 in
`layout/padding-text` at a 460 pt offer; measured here on its own. Each cell is 150 pt of
rigid content in a flexible frame, inside a 100 pt box (so the offer is 100); the last row is
70 pt of content offered 40 high.

| Frame | The frame | Where |
|---|---|---|
| `maxWidth: .infinity` | 150: the content | centred in the box (25 out on each side), content at its leading edge |
| `maxWidth: 120` | 120 | centred, the content from its leading edge |
| `maxWidth: 60` | 60 | centred |
| `minWidth: 50` | 100: the offer | fills the box, the content from its leading edge |
| `minWidth: 50, maxWidth: .infinity` | 100 | |
| `minWidth: 50, maxWidth: 120` | 100 | |
| `maxWidth: .infinity` around `Color.frame(minWidth: 150)` | 150 | centred |
| `minWidth: 150` around 40 pt | 150 | centred, the content at its leading edge |
| `maxHeight: .infinity` around 70 pt, offered 40 | 70 | centred |
| `minHeight: 20` around 70 pt, offered 40 | 40 | |
| `maxWidth: .infinity, maxHeight: .infinity` around 12 x 70, offered 8 x 40 | 12 x 70 | centred |

So, per axis: with both bounds the offer decides, clamped to them; with a maximum alone the
frame is min(max, max(content, offer)), never smaller than its content; with a minimum alone
it is max(min, min(content, offer)), never larger than the offer unless the minimum is. With
no offer the content stands in for the offer, which is the rule of the next section: the two
are one rule. Ours kept the offer under a maximum alone (100 for the first row) and took the
content under a minimum alone (150 for the fourth). `FlexFrameNode.resolve` now follows the
table; frames exact, Tier C 0.00 %.

## A flexible frame offered nothing (macOS 27.0.1 and iOS 27.2, 2026-12-26)

`layout/flex-frame-unsized` and `ios/layout/flex-frame-unsized` (two identical captures each,
the same frames on both platforms apart from the text's). Found by agent 2b. Each cell is a
colour (ideal 10 x 10) in a flexible frame under `fixedSize()`, or in a stack inside a scroll
view; the inner probe is the colour.

| Frame | The frame | The colour inside |
|---|---|---|
| `minWidth: 50, maxWidth: 80, minHeight: 30` | 50 x 30 | 50 x 30 |
| `maxWidth: 30, maxHeight: 6` | 10 x 6 | 10 x 6 |
| `minWidth: 40` / `minHeight: 40` | 40 x 10 / 10 x 40 | fills it |
| `idealWidth: 24, maxWidth: 60, idealHeight: 16` | 24 x 16 | 24 x 16 |
| `minWidth: 30, idealWidth: 20, minHeight: 8, idealHeight: 30, maxHeight: 20` | 30 x 30 | 30 x 30 |
| `maxWidth: .infinity, maxHeight: .infinity` | 10 x 10 | 10 x 10 |
| `minWidth: 40, minHeight: 30, alignment: .bottomTrailing` around a 12 x 12 box | 40 x 30 | 12 x 12 at the bottom trailing corner |
| `minWidth: 60, minHeight: 30` around a text | 60 x 30 | the text at its own size, centred |
| `padding(4)` inside `minWidth: 40, minHeight: 20` | 40 x 20 | 32 x 12 |
| In a row of a vertical scroll view: `minHeight: 30`, `maxHeight: 6`, `idealHeight: 16, maxHeight: 40` | 30, 6 and 30 high | fill them |
| In a column of a horizontal scroll view: `minWidth: 30`, `maxWidth: 6` | 30 and 6 wide | fill them |

Offered nothing on an axis, a flexible frame resolves its size there from the content's ideal
and its own limits, and then offers the content that size. Ours agreed on the frame and placed
the content with the nil offer, so the colour stayed 10 x 10 in the middle of a 50 x 30 frame
and stood 2 pt out of a 6 pt one. `FlexFrameNode.placementProposal` now offers the resolved
size on the axes the frame constrains.
An ideal above the maximum stands when nothing is offered (30 high for `idealHeight: 30,
maxHeight: 20`); ours clamped it to 20.

## Confirmed behaviours

- Frames reported by `GeometryReader` are **not** pixel-rounded (`text/hello` has y = 40.75).
  Layout keeps fractional positions; rounding happens at paint time.
- Stack distribution: least flexible child first, equal share of the remainder, priority groups
  sized highest first with lower groups reserved their minimum (`layout/hstack-distribution`,
  `layout/hstack-priority`). Overflowing content is centred (`layout/spacer-min-length`).
- Spacers in the distribution (measured 2026-09-05, `pressure/stack-spacer-*`,
  `pressure/spacer-min0/min30/roomy`): a `Spacer` (also one under painting modifiers or a probe)
  is set aside with its `minLength` reserved, the other children are sized against the rest, and
  the spacers then share whatever is left; a text in a tight stack with a spacer keeps
  `floor((available − minLength) / pitch)` lines (Docs/elements/Text.md, height pressure).
- Flexible frame: with a proposal, the result is the clamped proposal when a `max` is given,
  otherwise the child size clamped by `min`; with no proposal, `ideal` wins (`layout/frame-flex`).
- Modifiers applied to a `Group` apply to every element (`layout/group-modifier`).
- Alignment guides: a stack's cross extent is the union of children aligned on the guide
  (`layout/alignment-guide`), and it reaches back to the guide's line when every child sits
  past it (`layout/guide-crossing` `b`: guides of −6 and −10 make a 36 pt column, not 30).
- Which explicit guides cross a stack (`layout/guide-crossing`, macOS 27.0.1, two identical
  captures, 2026-12-26; cells `a` and `d` are agent 2b's findings, re-measured here):
  - An **edge or centre guide** (`.leading`, `.center`, `.trailing`, `.top`, `.bottom`) stops
    at the stack. A child's explicit value, set with `alignmentGuide` or answered by a custom
    layout's `explicitAlignment`, moves that child inside the stack that aligns on the guide
    and tells whoever aligns the stack nothing: an overlay (`a`, `b`, `k`, `l`), a frame
    (`c`, `d`, `e`) or an outer stack (`f`). In `d` a row aligned on `.top` whose second
    child answers a top of 10 is 40 tall with that child 10 above the others, and
    `frame(alignment: .top)` still puts the row's top edge at the frame's.
  - A **guide with an `AlignmentID` of the app's own** crosses: a column, a row, a `ZStack`
    and a `GroupBox` each hand an outer stack aligned on that guide their child's value,
    where the child sits (`g`, `h`, `j`, `i`: the marker lines up 10 pt into the blue box).
    Several children merge by the guide's rule, the mean by default: guides of 10 and 4 in
    one column give 7 (`m`), 4 and 10 on a row's first two children give 13 (`n`). The form's
    control column crosses a `GroupBox` this way (`groupbox/form`).
  - Text baselines cross as before (the topmost first and bottommost last baseline in a row,
    the first child's first and last child's last in a column).
  - A custom guide asked for by an overlay or a background is in `paint/layer-guides`
    (Paint.md). Not measured: one asked for by a frame, right-to-left.

## Right-to-left layout (sw-rtl, measured 2026-10-09 on macOS 26.6, `layout/rtl-*`)

`environment(\.layoutDirection, .rightToLeft)` mirrors the subtree it is set on. The clone
keeps the layout math left-to-right and mirrors every child placement inside its parent once
per level (`ViewNode.place`: `x' = parentWidth − x − width` when the parent is right-to-left);
composing the mirrors down the tree gives the measured result. The root and the presenters
(sheets, popovers, menus placed in window coordinates) do not mirror.

| Behaviour | Measured | Fixture |
|---|---|---|
| `HStack`, `Spacer` | Children run from the right; the spacer still takes the slack | `layout/rtl-stacks` |
| `VStack(alignment: .leading)`, `.frame(alignment: .leading)`, `ZStack(alignment: .topLeading)` | Leading is the right edge | `layout/rtl-stacks` |
| `.padding(.leading, 30)` | The inset is on the right | `layout/rtl-stacks` |
| `alignmentGuide(.leading) { -10 }` | Mirrored: the view sits 10 in from the right | `layout/rtl-stacks` |
| A `.leftToRight` island inside | Placed mirrored as a whole; its own children run left to right | `layout/rtl-stacks` |
| `Grid`, `gridCellColumns`, `LazyVGrid` | Columns run from the right, spans with them | `layout/rtl-grid` |
| A custom `Layout` | Its `placeSubviews` placements are mirrored by the system | `layout/rtl-custom` |
| Text, `multilineTextAlignment(.leading/.trailing)` | Leading lines sit at the right edge, trailing at the left, centre unchanged | `layout/rtl-text` |
| `Label` | The icon is right of the title | `layout/rtl-text` |
| `Shape` (default `layoutDirectionBehavior = .mirrors`) | The path is mirrored horizontally in its frame | `layout/rtl-shapes` |
| `Shape` with `.fixed` | Drawn as in left-to-right | `layout/rtl-shapes` |
| `Image(systemName:)` | Not mirrored; `flipsForRightToLeftLayoutDirection(true)` mirrors it | `layout/rtl-shapes` |
| `LinearGradient(startPoint: .leading, …)` and the other gradients' `UnitPoint`s | Mirrored: `.leading` is the right edge, x becomes 1 − x (macOS 27, 2026-10-11; the 2026-10-09 golden came from a harness macOS drew with its pre-26 behaviour, decision 0019) | `layout/rtl-shapes` |
| `.offset(x: 40)`, `.position(x: 30, …)` | Mirrored (the offset moves left, the position counts from the right) | `layout/rtl-shapes` |
| `rotationEffect`, `scaleEffect`, `transformEffect`, `rotation3DEffect`, `projectionEffect`, a custom `GeometryEffect`, `visualEffect` | Mirrored: each applies in mirrored coordinates (Docs/elements/Transform.md, "Right to left") | `layout/rtl-effects`, `layout/rtl-perspective` |
| `Rectangle`, `RoundedRectangle`, `Circle`, `Ellipse`, `Capsule` and a trim, offset, rotation, scale, inset, size or stroke of one | `.fixed`: `Circle().trim(from: 0, to: 0.25)` is the same quarter in both directions, `Rectangle().offset(x: 10)` moves right | `layout/rtl-effects` |
| `shadow(x: 8)`, a `Canvas`'s drawing | Not mirrored | `layout/rtl-effects` |
| Horizontal `ScrollView` | Starts at its trailing end (content x = viewport − content); a leftward swipe lowers the offset | `layout/rtl-scroll`, `RTLTests` |
| `ProgressView`, `Slider`, `Toggle` | The bar fills from the right, the slider's value grows leftward, the switch sits left of its label with the on knob at the left; a checkbox is right of its title (macOS 27.0.1 and iOS 27.2, 2026-12-27) | `layout/rtl-controls`, `ios/dark/rtl-controls`, `RTLTests` |
| `Stepper` | macOS: the arrows left of the label, unchanged. iOS: the plus is on the left (centre 23.5 from the left edge) and the minus on the right (70) | `layout/rtl-controls`, `ios/dark/rtl-controls` |
| `Picker` (menu) | The button is left of its label, the chevrons at the button's left (the same distance from that edge), the value right of them | `layout/rtl-controls`, `layout/rtl-form` |
| `Picker` (segmented) | macOS: the control is left of its label and the segments keep their left-to-right order. iOS: the segments run from the right | `layout/rtl-controls`, `ios/dark/rtl-controls` |
| `Picker` (radio group) | Each button is at the right end of its row, the title to its left; the group's label right of the first row | `layout/rtl-radio` |
| `DisclosureGroup` | The chevron is right of the label and points left when closed | `layout/rtl-controls` |
| A columns `Form` | The labels' column is on the right, the controls left of it | `layout/rtl-form` |
| `stroke(style:)`, `stroke(lineWidth:)` (the shape), filled | Mirrored as the base shape is | `layout/rtl-stroked` |
| `List` on macOS | Rows end 25 from the right edge; every separator runs margin to margin (16 to 304 of 320), also under an outline's rows, where left to right they start at the row's text; a disclosure group's chevron is right of its label (collapsed ink 299 to 304, pointing left; expanded 297 to 305), its content 13 further in | `layout/rtl-list` |
| `List` on iOS (inset grouped) | The left-to-right list mirrored: separators from the card's left inset (36) to the row's text (284, or 264 under a disclosure group's content); the disclosure chevron at the row's left end, pointing left when closed | `ios/list/rtl` |
| iOS navigation stack | The large title ends at the trailing inset (right-aligned, 16 from the right edge); a navigation link row's chevron is at the row's left end, pointing left | `ios/nav/rtl` |
| iOS bar items | Leading items on the right, trailing on the left, the bottom bar mirrored; an inline title that cannot be centred ends 12 before the leading items' glass (it ends at 239.5, the glass starts at 251.5) | `ios/nav/rtl-toolbar` |
| iOS switch | The 63 pt capsule starts at the 61 pt frame's left edge in both directions (20 … 83 on a frame at 20 … 81); only the knob changes ends | `ios/dark/rtl-controls` |
| iOS rounded text field | Latin text stays at the left edge | `ios/dark/rtl-controls` |

Not mirrored, as SwiftUI does not: `GeometryReader` coordinates. A `UnitPoint` anchor of a
geometry effect counts from the right edge (measured 2026-12-23, `layout/rtl-effects`). Open: the ellipsis of a truncated right-aligned line (placed as in left-to-right,
within 2 pt), bidirectional text (the layouter has no bidi; Arabic and Hebrew strings lay out
as given), the iOS navigation chrome in a right-to-left locale.

The controls' rows were captured on 2026-12-27 (macOS 27.0.1 and iOS 27.2, two identical
captures each). Frames are exact; Tier C `layout/rtl-controls` 0.48 % (1.29 % before the pickers
and the disclosure chevron mirrored), `layout/rtl-form` 0.43 %, `layout/rtl-radio` 0.65 %,
`layout/rtl-stroked` 0.00 %, `ios/dark/rtl-controls` 0.20 % (0.54 %).

Lists (2026-12-27, two identical captures each on macOS 27.0.1 and iOS 27.2): a list paints its
separators and outline chevrons itself, so it mirrors them itself. `ios/list/rtl` 0.51 % to
0.46 % with exact frames (the separators and chevrons were on the left-to-right sides);
`layout/rtl-list` 0.88 % with exact frames (the count is text and chevron ink; the separators
are too light to count and are checked by their runs: 16 to 304 on every row). A probe on a
closed disclosure group in a list reports its label, as Apple's does (it reported an empty
frame). Not matched: on macOS Apple's collapsed chevron is half a point right of the mirror
image of the left-to-right one and the expanded one a point left of it; ours are the plain
mirror image. Not measured: explicit `listRowSeparatorLeading` guides right to left, a
swipe actions, the sidebar style.

iOS navigation (2026-12-28, iOS 27.2, two identical captures each): `ios/nav/rtl` 2.23 % to
0.11 % (the large title was left-aligned and the link chevron stayed on the right);
`ios/nav/rtl-toolbar` 1.27 % to 0.55 % (the inline title went to the wrong side of the bar;
what remains is the gear's drawing and the glass). A large title's subtitle ends at the
trailing inset as the title does, and under an inline title it stays centred
(`ios/nav/rtl-subtitle` 0.18 % to 0.03 %, `ios/nav/rtl-subtitle-inline` 0.07 %, two identical
captures, 2026-12-28).

The search field right to left (iOS 27.2, 2026-12-28). Two captures disagree, and ours follows
the first:

- Under the system's right-to-left setting (the same fixtures on a throwaway simulator with
  `AppleTextDirection` and `NSForceRightToLeftWritingDirection` set; not a golden, since
  `scripts/gen-goldens-sim.sh` cannot ask for it) the bar is the exact mirror of the
  left-to-right one: magnifier ink 261.5 to 278, the cancel circle on the left (its cross 43.5
  to 60), the clear circle 103 to 120, the prompt 183 to 250.5 and typed text 233.5 to 250
  ending beside the magnifier, the caret after the text at 250 to 251.5. Ours: magnifier 262 to
  277, clear circle 103 to 120, text ending at 250, caret 250 to 251.5.
- With the direction forced through the environment alone (`ios/search/rtl`, the goldens) the
  cancel circle and the field change sides but UIKit's field is not mirrored: the magnifier
  stays at its left (47 to 63.5), the text ends at 271.5 and no clear circle shows. This is
  what an app that only sets `layoutDirection` gets; ours does not follow it, so those goldens
  read 0.77 % at rest, 1.06 % presented and 0.53 % typed (0.74 %, 1.03 % and 0.52 % before the
  field's text and marks got their 27.2 weights on 2026-12-29; before the text ended at the right:
  0.84 %, 1.43 %, 0.53 %).

The field's 27.2 weights and glyph sizes (medium text, prompt and tokens, a 17 pt magnifier, a
21 pt cancel cross; 2026-12-29) were fitted left to right. They raise the environment-forced
goldens by 0.01 to 0.03 points, because the heavier marks are drawn where the system's setting
puts them. Against two new captures of the same fixtures under the system's setting
(throwaway simulator, not goldens) every step improves; share of pixels more than 32 levels off,
against the first capture and, where it differs, the second:

| | before | after |
|---|---|---|
| `rtl` at rest | 0.660 % | 0.636 % |
| `rtl` presented | 0.868 / 0.869 % | 0.846 / 0.847 % |
| `rtl` typed | 0.350 / 0.352 % | 0.330 / 0.331 % |
| `rtl-active` at rest | 0.660 % | 0.636 % |
| `rtl-active` presented | 0.817 / 1.092 % | 0.793 / 1.069 % |
| `rtl-active` typed | 0.474 / 0.496 % | 0.452 / 0.473 % |
| `rtl-tokens` | 0.712 % | 0.599 % |

The two captures agree but for the caret and the resting tokens' fading clear circle, except in
`rtl-active` presented and typed, where the list under the suggestions had scrolled differently.
The magnifier was a point too far from the leading edge there, and left to right too (ink from 42,
ours 43); it is drawn a point nearer it now (2026-12-29).

A resting field with text has its clear circle, in both directions (2026-12-29): 260 to 277.5,
and 42.5 to 60 under the system's right-to-left setting. UIKit fades it in after the first layout,
so it only shows once the harness has waited; two settled captures agree in each direction. Ours
now draws it: 0.09 % against the settled tokens left to right, and right to left under the system's
setting 0.74 % to 0.62 % (0.85 % before this work).

`ios/search/rtl-tokens` reads worse on purpose: native 2.07 % to 2.14 %, in the browser 2.36 % to
2.42 % (the browser figure includes the weights), then native 2.14 % to 2.15 % for the measured gap
between tokens and text (1.5, was 2.5; the browser stays at 2.42 %). With the direction forced through the environment
alone iOS shows no clear circle at all: two captures that waited are identical to that golden.
The `ios/search/rtl*` goldens measure a direction ours deliberately does not imitate, so they can
get worse as ours gets closer to the system's setting. Open: fixtures captured under the system's
setting, which would measure what ours follows; the harness cannot ask for it yet. Also open:
presented, Apple's list stands 1 pt higher than ours in the pictures (`ios/search/tokens-only`,
left to right); the cause is not known.

Navigation bars, toolbar items and the back button come out the same under both (checked on
`ios/nav/toolbar-items` and `ios/nav/push-inline`). Captures of `ios/search/rtl`: the frames,
the resting image and the typed step agree; the presented step's two agree but for the
blinking caret (207 pixels in its column), and a first capture caught the list 1 pt higher
in mid move and was discarded. The typed steps also show the caret after text written from
outside, which ours now follows (`ios/search/presented/typed` 0.35 % to 0.33 %,
`ios/search/active/typed` 0.41 % to 0.38 %).

Scopes and suggestions right to left (`ios/search/rtl-active`, two captures agreeing but for
the caret): the suggestion rows mirror (frames exact), at rest 0.74 %, presented 0.97 %,
typed 0.64 %. The hidden list's rows under the suggestions are left out of the frame
comparison, as in the left-to-right fixture (UIKit scrolls that list while the search
presents).

Tokens right to left (iOS 27.2, 2026-12-28). Seven more cases captured twice each under the
system's setting, on a throwaway simulator as above (not goldens): text alone, one, two and
three tokens with text, tokens alone, all at rest; and two with steps that present the search,
type and add tokens. The two captures of each agree in the field; they differ in the blinking
caret, in a clear circle caught at different moments of a fade at rest, and in the list half a
point higher in one capture's presented steps. Apple's rule, which ours now follows:

- A field holding tokens is one run: the tokens in reverse order from the left (Red, then
  Fresh, for `[Fresh, Red]`), 3 apart, then the text's box 1.5 after the last token's edge (3 left
  to right; 2.5 until 2026-12-29, which left the presented tags and the resting text a point off).
- At rest the run starts after the clear circle's place: the first token 39.5 from the
  capsule's left edge (Red 67.5 to 106, Fresh 109 to 161, "ch" 163.5 to 180.5), 38 with no
  text (66 to 104.5, 107.5 to 159.5). Text alone at rest starts there too (ink 65.5 to 82.5),
  not beside the magnifier where typed text ends. A text too long for the field is cut short
  before the magnifier (three tokens and "cherry": "che…" ending at 250); ours clips it
  without the ellipsis.
- Presented, the run ends beside the magnifier, where typed text ends: "ch" 233 to 250, Fresh
  178.5 to 230.5, Red 137 to 175.5, the clear circle 103 to 120.
- Ours against those captures (native painter, the temporary fixtures; ink positions within
  half a point for the tokens and a point for the text, as left to right): at rest 0.57 % to
  0.71 % (0.87 % with three tokens), presented with tokens 1.01 % and 1.42 %.
- The caret at the end of the text stands left of the tokens, its middle 2.5 before the run's
  left end (133.5 to 135.5, Red from 137). With tokens and no text the run ends 1.5 earlier
  (Fresh to 250) and the caret's middle is 1.5 before it (154 to 156, Red from 156.5; two
  settled captures). Left to right without text it is 1.5 before the text's start (164 to 166,
  `ios/search/tokens-only`). Ours follows all of this (2026-12-29). Not measured: a caret in
  the middle of the text beside tokens (ours stays in the text).
- Tokens hide the prompt and show the clear circle without text too, at rest and presented. Not
  measured: what a press on the circle removes when there are tokens (ours clears both).
- Not known: whether the run returns to the left when a search with tokens is dismissed (the
  capture's dismiss step still showed the search presented).
- The environment-only golden `ios/search/rtl-tokens` keeps UIKit's unmirrored field (the
  magnifier at the left, Red 105 to 143.5, Fresh 146.5 to 198.5, the text 200.5 to 219);
  ours deliberately does not follow it, and reads 2.09 % against it (2.34 % before).

The back button (`ios/nav/rtl-push`, and left to right `ios/nav/push-inline`, iOS 27.2): its
circle is a bar item's glass, 15.5 to 59.5 across and 10 to 54 down (it was drawn at 10), and
its chevron is the label colour on it ((15, 15, 15); it was the accent colour), ink 31 to 42 by
22.5 to 41.5. Right to left it is at the right end of the bar (260.5 to 304.5) and points
right, ink 277.5 to 288.5: half a point right of the circle's centre where left to right it
is a point left. `ios/nav/push/push` and `push-inline/push` 0.11 % to 0.03 %,
`ios/nav/rtl-push/push` 0.20 % to 0.11 %, `ios/dark/nav/push` 0.40 % to 0.07 % (its place;
the dark chevron's colour is not measured and stays the accent). Not drawn: the glass's rim
and shadow round the back button (190/255 at its sides in the golden).

## Not yet covered

`Layout.updateCache` reuse across passes, `GeometryReader`, text spacing categories (step 6).

## Padding forms (macOS 27.0.1, `layout/padding-forms`, 2026-12-26)

32 probes, exact; pixels 0.00 %. One rule was missing: a size under negative padding stops at
zero (a 20 pt square under -15 is an empty view; the square keeps its -15 inset, so the empty
view sits at its centre). Ours answered 10 by 10 before (2 probes and the row off). Matching
as they were: negative padding draws the content past the frame (40 by 30 under -8 is 24 by
14), insets of mixed signs, a nil length on named edges (the default 16), no edges and zero;
padding larger than the room offers the content zero and overflows the frame (30 on each side
in 40: the content is empty, the padded view 60); a minimum inside padding overflows likewise;
negative padding offers the content more (60 in a 40 frame); the bottom guide of a padded view
is its padded bottom, and an explicit guide set inside padding is still read through it (moved
by the padding, on either edge, and by negative padding), one set outside is read as set.

Not measured: padding on iOS, `padding3D`.

## Padding around text (macOS 27.0.1, `layout/padding-text`, 2026-12-26)

36 probes, exact as they were; pixels 0.00 % (captured twice, the captures agree). No change
was needed: a paragraph wraps in what horizontal padding leaves (137 wide in 200 less 25 on
each side, 134 beside 66 of leading padding, 196.5 by 32 inside 30 all round in 260);
negative padding offers it more (137 wide in a 100 pt frame under -25); a text's first and
last baselines are read through vertical padding on either side, through negative padding,
and through a padded background, in a row aligned on the first or the last baseline, also for
paragraphs of several lines.

The fixture is 520 wide so that nothing overflows its `frame(maxWidth: .infinity)`: a
one-sided flexible frame around content wider than the offer follows the rule measured with
the frame row (see the flexible frame's section).

## Alignment guide forms (macOS 27.0.1, `layout/guide-forms`, 2026-12-26)

27 probes, exact; pixels 0.00 %; no code change. Matching: explicit guides on both axes in
overlays, backgrounds, a ZStack (which grows to hold what the guides move out) and a fixed or
flexible frame; a guide for an alignment the container does not use changes nothing; of two
guides for one alignment the outer wins, and it can read the inner through `$0[.leading]` or
`$0[explicit:]` (nil when none is set); a guide read for another axis's closure; an explicit
guide passes through padding, an offset, a fixed size and a background, and stops at a frame
(the frame places its content by the guide and answers with its own).

## fixedSize forms (macOS 27.0.1, `layout/fixed-size-forms`, 2026-12-26)

14 probes, exact; pixels 0.00 %; no code change. Matching: a frame's ideal under `fixedSize()`
(with and without limits around it), one axis fixed at a time, neither, a fixed size larger
than its frame (centred, or by the frame's alignment, drawn past it), padding inside, an
aspect ratio with and without an ideal on either side of it, a plain colour (10 by 10).

Two differences were seen while measuring and are not in the fixture, both outside this row's
code: flexible children of a stack that is offered no size do not take the stack's cross size
(stack layout), and the content of a flexible frame offered no size is not placed at the
frame's resolved size (`frame(minWidth: 50).fixedSize()` around a colour: the frame is 50, the
colour stays 10 where SwiftUI's fills it). Both were measured on their own and fixed the same
day (the sections "A stack offered nothing across its axis" and "A flexible frame offered
nothing" above); `FlexFrameUnsizedTests.aFlexibleFrameInAFixedRow` checks the two together
(2027-01-01).

## containerRelativeFrame (macOS 27.0.1, `layout/container-relative-frame`, 2026-12-26)

36 frames, captured twice, identical.

| What | SwiftUI |
|---|---|
| No scroll view around it | the window's length, whatever the parent's width: half of 400 is 200, and a span of 3 of 4 columns with 8 between is 298 inside a 200 wide stack |
| In a horizontal scroll view 320 wide, `count: 3, spacing: 10` | 100 each; `count: 4, span: 2` 155 |
| The whole length, a closure | 320; the closure's result (0.4 of 320) |
| `contentMargins(.horizontal, 20)` or `safeAreaPadding(.horizontal, 20)` on the scroll view | the length is what is left inside: two columns of 280 are 135 |
| `.horizontal` inside a vertical scroll view | the window's 400, not the scroll view's 120: a scroll view is the container only along the axes it scrolls |
| Both axes inside a vertical scroll view, half the length | 40 tall (half of 80) and 0 wide: the scroll view is the container, and its length across is zero |
| Both axes in a scroll view of both axes | its visible size |
| The alignment | places the view in the length taken |

Ours took the nearest scroll view for both axes; the two axis rules are new.

## ViewThatFits (macOS 26.6, `layout/view-that-fits`, 2026-10-04)

`ViewThatFits(in:content:)` is `ViewThatFitsNode`: the content's layout children are the
candidates; each is asked its ideal size (an unspecified proposal) and the first whose size
fits the proposal on the constrained axes (both by default; an unproposed axis always fits) is
the one laid out with the proposal, painted and reporting preferences; when none fits, the
last. The fixture: a three-text `HStack` (101.5 wide) over a `Text("One")` fallback in frames
200 (the stack), 60 and 10 (the fallback, overflowing the 10); `in: .vertical` a two-text
`VStack` (32 tall) over a text in frames 60 (the stack) and 20 (the text); `in: .horizontal`
the stack in a 100 × 8 frame (the height is not consulted). Tier A exact, Tier C 0.00 %;
`ViewThatFitsTests` cover the choice following a changing frame and the axes.

## A stack offered nothing across: children that answer the re-offer differently (macOS 27.0.1, 2026-12-27)

`layout/fixed-stack-cross-layouts` (two identical captures) puts self-sizing children beside a
rigid sibling in such a stack: a custom layout that answers half of its offer plus 30, a
`Grid` of colours, `ViewThatFits`, flexible frames (minimum, maximum, both), lazy stacks, a
nested stack with a `Spacer`, a text wider than its sibling, and the same in the implicit
column of a horizontal `ScrollView`.

| Case | Apple | Ours before |
|---|---|---|
| `HStack { 10 x 60; half-plus-30 layout }.fixedSize()` | stack 94 x 80; the layout is 80 x 70 (it asked for 80 of nothing, and takes 70 of the 80 it is then offered); the two children are centred on each other from the stack's top | stack 94 x 70 |
| the same beside 10 x 120 | stack 94 x 120, layout 80 x 90 | same |
| `VStack { 60 x 10; half-plus-30 layout }.fixedSize()` | stack 80 x 94, layout 70 x 80 at the leading edge | stack 70 x 94 |
| `HStack { 10 x 40; Grid of 2 x 2 colours, gaps 2 }.fixedSize()` | grid 22 x 40, cells 10 x 19 | grid 2 x 40, cells 0 x 19 |
| `ViewThatFits(in: .vertical)`, flexible frames, `LazyVStack`/`LazyHStack`, nested `VStack` with a `Spacer`, text | as ours | same |

The stack's own size across is the extent of its first pass: what the children answer to the
size it then offers them moves them, not the stack. The `Grid` difference is the grid's own
(Docs/elements/Grid.md: a flexible column offered no width). Lazy grids are measured in `lazygrid/` (their answer to
a size they asked for is theirs to keep, #1321).

## Children of equal flexibility (macOS 27.0.1 and iOS 27.2, 2026-12-27)

`layout/stack-flex-order` and `ios/layout/stack-flex-order` (two identical captures each; iOS 27.2
gives the same sizes for all 50 probes). A stack serves its children from the least
flexible to the most, flexibility being the size at an infinite offer less the size at zero.
Found by agent 2b with charts in rows; measured here with colours and a layout of chosen bounds.

| Case (spacing 0) | Apple | Ours before |
|---|---|---|
| `VStack { Color; Color; Color.frame(minHeight: 40) }` in 90 | 25, 25, 40 | 30, 30, 40 (10 over) |
| the same with the 40 first | 40, 25, 25 | same |
| minimums 40, 28 and none, in either order | 40, 28, 22 | 40, 28, 22 one way; 30, 30, 40 the other |
| two of 40 at least and a colour | 40, 40, 10 | same |
| a row of a 40 pt box and a colour under two colours | 25, 25, 40; the row's colour is 30 | 30, 30, 40 |
| layouts bounded 10...50 then 45...85 (both 40 flexible) in 70 | 35, 45: in order, 10 over | same |
| 45...85 then 10...50 | 45, 25 | same |
| a layout bounded 0...1000 and `Color.frame(minHeight: 50)` in 90, either order | 45 and 50, 5 over: the bounded one first | same |
| `HStack` with minimum widths none, 28, 40 in 90 | 22, 28, 40 | 30, 30, 40 |

Among children that grow without end the one with the larger least size is served first,
wherever it stands, as though "without end" were one large length the least size is taken from.
Children of the same bounded flexibility are served in order, whatever their least sizes.
`StackLayoutEngine.distributeWithOffers` breaks the tie that way.

## Children that answer less to more (macOS 27.0.1 and iOS 27.2, 2026-12-29)

`layout/stack-shrinking-order` and `ios/layout/stack-shrinking-order` (two identical captures each,
the same frames on both). A lazy grid offered everything across its tracks answers nothing, less
than it answers to an offer of nothing. A stack counts such a child as one of a fixed size, not as
less flexible than those: it is served where it stands among them, and before any that can grow.
Measured with a layout that takes its offer, at least 20, and answers 0 to an endless one, in 100:

| Case (spacing 0) | Apple | Ours before |
|---|---|---|
| before, between and after two 10 pt boxes | 33.33, 45, 80 | 33.33 each |
| after a view of 5 to 15 | 50 | same |
| beside a colour, either side | 50 | same |
| at least 30, a box, at least 20 | 33.33, 10, 56.67 | 33.33, 10, 33.33 |

Open: a child that answers the same to nothing and to everything but more in between (no view of
SwiftUI's own is known to) is offered its share there (20, 20 and 90 beside a 10 pt box); ours
takes the first answer without asking again.

## containerRelativeFrame in an iOS sheet (iOS 27.2, 2026-12-28)

`ios/sheet/container-relative` (a medium detent) and `ios/sheet/container-relative-large`,
two identical captures each. The lengths are relative to the size the sheet's content is
laid out in, not the window: in the medium card (359 by 344 on screen, its content laid out
375 wide and drawn at 359/375) a bar a quarter of the container's height is 86 pt on screen
where ours was 159.5 (a quarter of the window), and half the width is 179.5 on screen.
`present` 7.79 % to 0.34 %; the large detent's 0.27 %. A scroll view inside the sheet is
still the container along its own axis.

## The macOS list styles right to left (macOS 27.0.1, 2026-12-28)

`layout/rtl-list-styles` (`list/styles` under a right-to-left direction, with a plain and an
inset row that run edge to edge; two identical captures, 21 probes).

| Style | Apple | Ours before |
|---|---|---|
| inset, bordered, sidebar | rows mirror: text ends 16, 7 and 16 from the right edge | same |
| plain: the row | starts 9 from the right edge and ends 8 from the left (311 and 8) | 8 and 8 (312 and 8) |
| plain: the lines | 8 to 320, as left to right | 0 to 320 |
| inset: a row edge to edge | 304 to 16 | same |

So a line right to left is where a top-level row's line is left to right, from the list's
margin on the left to the line's usual end on the right, which for the inset style is the
margin-to-margin line measured in `layout/rtl-list`. 0.54 % to 0.30 %.

## macOS text fields and segmented controls right to left (macOS 27.0.1, 2026-12-28)

`layout/rtl-fields`, captured two ways, each twice with identical results:

- the golden, with the direction from `.environment(\.layoutDirection, .rightToLeft)` alone;
- a reference with the system's right-to-left setting, passed to the capture tool as launch
  arguments (`-AppleTextDirection YES -NSForceRightToLeftWritingDirection YES`; nothing is
  written to the defaults). `scripts/gen-goldens.sh` cannot make this capture.

The frames are the same in both (10 probes). What AppKit draws inside the controls is not:

| | environment only (the golden) | system setting |
|---|---|---|
| Text of a field ("Hello" in 144 … 344; automatic, rounded and square border) | ink 151 … 180.5 | ink 308 … 337.5 |
| Plain field | ink 145 … 174.5 | ink 314 … 343.5 |
| Prompt | ink 151 … 221 | ink 267.5 … 337.5 |
| Secure field's bullets | 151 … 189.5 | 298.5 … 337 |
| Segments (Apple, Banana, Cherry; control 73 … 279) | Apple 73 … 141 at the left | Apple 211 … 279 at the right |
| Palette picker (Apple, Banana) | Apple at the left | Apple at the right |

Under the system setting every one of them is the mirror image of the left-to-right control. A
right-to-left user has the system setting, so ours follows it: a one-line field's text, prompt
and bullets end as far from the right edge as they start from the left left to right, and the
segments run from the right. Ours against the reference: 0.62 %; against the golden 2.57 %.

`layout/rtl-controls` (the segmented picker) and `layout/rtl-form` (the form's text field) are
environment-only goldens too, and ours deliberately no longer follows them in those two parts:
`layout/rtl-controls` 0.48 % → 0.81 % against the golden and 0.53 % against a system-setting
capture; `layout/rtl-form` 0.43 % → 0.65 % and 0.43 %. The other twelve `layout/rtl-*` fixtures
are pixel-identical under the two captures.

iOS differs: under both captures (`ios/dark/rtl-controls`, identical) the segments run from the
right and a field's Latin text stays at the left, which is what ours draws there.

Not covered: the caret, the selection and typing in a right-to-left macOS field (the browser's
own input does the editing), wrapping fields, and the toolbar search field.

## What `layoutPriority` passes on (macOS 27.0.1 and iOS 27.2, 2026-12-29)

`layout/priority-reach`, `ios/layout/priority-reach` (two identical captures each, the same frames
on both): a view of priority 1 inside each container or modifier, beside a colour in 100 pt.

- A modifier that lays its child out has no priority of its own: `padding`, `frame`, `fixedSize`,
  `position`, `safeAreaPadding`. `border`, `background`, `offset` and `opacity` pass it on. A second
  `layoutPriority` outside wins.
- A stack of one child has that child's priority, one of several children none.
- `Group` and `AnyView` pass it on. `AnyLayout`, `Grid`, `ViewThatFits`, `GeometryReader`, a lazy
  stack and a stack of a `ForEach`, even of one element, do not.

## A pile's priorities (macOS 27.0.1 and iOS 27.2, 2026-12-29)

`layout/pile-priority`, `ios/layout/pile-priority` (two identical captures each, the same frames on
both). A `ZStack` is as large as its children of the highest `layoutPriority`; the others are only
lined up with them. Those of the highest priority are offered what the pile is offered, the others
the size it came out at: a colour under a 30 x 20 box of priority 1 is 30 x 20 in a 60 x 40 frame.
Not measured: whether a child of the highest priority is asked again once the pile's size is known.

## Default distances around containers (macOS 27.0.1 and iOS 27.2, 2026-12-29)

`layout/spacing-reach`, `layout/spacing-mixed` and their `ios/` twins (two agreeing captures each).

- An edge nothing speaks for asks for nothing and gets nothing: an empty stack, pile, grid or custom
  layout touches its neighbours.
- A stack of only spacers stands the default 8 from anything across its axis. Beside another child
  its spacers say nothing: a row of a text and a spacer is a text to its neighbours.
- What both sides say of a text goes before the plain distance. A row of a text and a box stands the
  text's distance from a box above or below, not 8 (body on macOS: 4.74).
- A padded edge is a plain view's, the other edges keep theirs. A frame with a height makes both
  vertical edges plain when either asks for anything, and neither when neither does.
- A lazy container is a plain view whatever it holds.

`layout/spacing-symbols` and `ios/layout/spacing-symbols` (two agreeing captures each; ours 0.25 %
and 0.28 % of pixels):

- A view with `position` is a plain view to its neighbours, whatever it holds: 8.
- An empty `Text` asks for nothing above and below and stands 8 from what is beside it. It is 0 x 14
  in any font, with its baseline at 11.
- A symbol `Image` stands closer to a plain view than 8, by its size and its descent below the
  baseline. The distance above it is the descent less a share of the point size, rounded to half a
  point, and the one below is a point more. The shares are fitted: 0.08722 of the size, 0.0685 at
  the small scale and 0.1126 at the large one, which give all 468 sizes tried on macOS and all 41
  on iOS. Not measured: a 3x screen, symbols under redaction.

Open differences, from a wider comparison without fixtures (88 cases, macOS):

- A `Label` and a plain `Button` have distances of their own there: 8.15 above a box and 4.74 below
  one, as a text has.
- A column of an empty row and a text stands 0 from its neighbour sideways; ours 8.

Not measured: padding on an edge where only the other vertical edge speaks, negative padding, and a
frame with only a width over rows of spacers.
