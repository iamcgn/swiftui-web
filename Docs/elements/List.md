# List

Apple docs: [List](https://developer.apple.com/documentation/swiftui/list),
[ListStyle](https://developer.apple.com/documentation/swiftui/liststyle),
[listStyle(_:)](https://developer.apple.com/documentation/swiftui/view/liststyle(_:)),
[listRowInsets(_:)](https://developer.apple.com/documentation/swiftui/view/listrowinsets(_:)),
[listRowBackground(_:)](https://developer.apple.com/documentation/swiftui/view/listrowbackground(_:)),
[listRowSeparator(_:edges:)](https://developer.apple.com/documentation/swiftui/view/listrowseparator(_:edges:)),
[listRowSeparatorTint(_:edges:)](https://developer.apple.com/documentation/swiftui/view/listrowseparatortint(_:edges:)).

## API surface

| API | Notes |
|---|---|
| `List { }` (content builder), `List(selection: Binding<V?>)`, `List(selection: Binding<Set<V>>)` | implemented |
| `List(data)`, `List(data, id:)`, `List(Range<Int>)`, each with an optional single or multiple `selection:` | implemented (rows are a `ForEach`) |
| `List(data, children:)` (outline), `List(Binding<C>)` and `editActions:` forms | missing |
| `ListStyle`: `.automatic` (= inset on macOS), `.inset`, `.plain`, `.bordered`, `.sidebar`; `listStyle(_:)` | implemented, with `.inset(alternatesRowBackgrounds:)` and `.bordered(alternatesRowBackgrounds:)`; custom styles are not (Apple's protocol is closed) |
| `listRowInsets(_:)`, `listRowBackground(_:)` | implemented |
| `listRowSeparator(_:edges:)`, `listRowSeparatorTint(_:edges:)` | implemented: there is one line between two rows; it is hidden by the upper row's bottom edge or by the lower row's top edge alone, and takes the upper row's bottom tint, else the lower row's top tint (`list/separator-edges`) |
| `listSectionSeparator(_:edges:)`, `listSectionSeparatorTint(_:edges:)`, `listItemTint(_:)` | `listSectionSeparator(.hidden)` hides the header's line (2026-09-19, `list/separators`); the tint is stored (macOS draws the standard grey); `listItemTint` tints a row's label icons (`list/tint`) |
| `Visibility`, `VerticalEdge`, `VerticalEdge.Set` | implemented |
| Selection by press: single (press again deselects), multiple (accumulates) | implemented; keyboard navigation with Shift ranges and an accent selection when focused since 2026-09-04 (`Docs/elements/Keyboard.md`); Cmd ranges and the real focused look missing |
| `Section` inside a list: header and footer styling, spacing, pinned first header | implemented (`Docs/elements/ForEach.md` for `Section` itself) |
| `Label` inside a list: fixed icon slot and accent tint | implemented (`Docs/elements/Label.md`) |
| `listRowSpacing`, `listSectionSpacing` (iOS API), `alternatingRowBackgrounds`, `.inset(alternatesRowBackgrounds:)`, `scrollContentBackground`, `headerProminence` | implemented 2026-09-19 (the looks section below) |
| `List(_:children:)`, `OutlineGroup`, `DisclosureGroup` in a list | implemented 2026-09-19: outline rows with a chevron column, children a level deeper while expanded (`list/outline`) |
| `swipeActions`, `onDelete`/`onMove`, `deleteDisabled`/`moveDisabled`, `editMode`, `refreshable` | implemented 2026-09-18 (the editing section below) |
| `listRowHoverEffect` | missing |

## Behaviour

`List` is a composite: its body reads the `ListStyle` environment and wraps a `_ListContent`
primitive in a vertical `ScrollView`, paints the style's background behind it, the first section's
header pinned at the top over it, and the bordered style's border around it. `ListContentNode`
walks the content once per layout: a `Section` contributes its header, rows and footer, a `ForEach`
its rows with their identity (the selection key), a unary modifier on a section or `ForEach`
(`probe`, `padding`, `listRowInsets`…) applies to each element (the modifier's proxies stand in
for them, see `LayoutModifierProxy`), other containers are transparent. Every element is a
full-width cell; row content is inset by the style's margin plus the row insets, at least the
minimum row height tall and centred vertically. Painting order: separators, then per row its
`listRowBackground` layers, the selection highlight and the row itself. A press that ends inside
the list picks the row under the pointer (`_Interactive.pressEnded(inside:at:)`, new; the default
forwards to `pressEnded(inside:)`) and toggles it in the binding; the binding is read in the body
so observation re-renders when the model changes it.

## Measured (macOS 26.2, `list/basic`, `list/sections`, `list/styles`, `list/modifiers`, `list/steps`, 2026-09-02)

| Property | Value | Probe |
|---|---|---|
| Inset list (default) | opaque white, fills its proposal; content starts 10 pt down; rows are their content plus 4 pt above and below, at least 24 pt; row content 16 pt in from both edges (288 wide in 320) | `list`, `row1` (16, 14), `row2` (16, 38), `tall` (16, 62, 288 × 40), `wide` |
| Taller rows | a 40 pt row is 48 tall, a 24 pt label row 32 (`label` at 134 in 130…162), an 18.5 pt toggle row 26.5 (`toggle` at 166); content is centred vertically | `tall`, `wide` (110), `label`, `toggle` |
| Separators | 1 pt at black 25/255 at the bottom of every element but the last, from the content's leading edge (16 plus the leading row inset) to 16 pt before the trailing edge; hidden by `listRowSeparator(.hidden)`; a `listRowBackground` covers its own; `listRowSeparatorTint` draws the colour at full opacity (`Color.red` = 255, 56, 60) | pixels of `basic` at 33, 57, 105, 129, 161; `modifiers` at 33, (57 covered), 105 red, 129, 153 |
| `listRowInsets(2, 30, 2, 10)` | content at x = 46, 258 wide, the row stays 24 (16 + 4 < 24) | `inset` |
| `listRowBackground` | fills the whole cell edge to edge (0…320 × the row) | pixels of `modifiers` rows 34…58 |
| Section header, footer | the 11 pt subheadline semibold in the secondary colour (black at 50 %) on a 16 pt line, 6 pt above and below (28 pt cell) with a separator below; sections are 20 pt apart; a section without a header starts 20 pt after the previous separator | `vegHeader` (16, 112), `carrot` (138), `vegFooter` (164), `cherry` (210) |
| First header pinned | drawn once, in a 27 pt strip at the top of the list (baseline 17.5) over the background, with a 1 pt line at 27 (black 48/255) under a faint shadow (Apple's is a 4 pt gradient 254…248, ours a 1 pt line at 7/255); its in-flow slot stays blank with no separator, so the first row is at 10 + 28 + 4 | `apple` (16, 42), pixels of `sections` rows 0…28 |
| `.plain` | margin 8, no top inset: the first row's text at (8, 4) | `plainRow1`, `plainRow2` (8, 28) |
| `.bordered` | margin 7, a 1 pt border of black at 63/255 inside the frame, rows start below it: text at (7, 5) | `borderedRow1`, `borderedRow2` (7, 29) |
| `.sidebar` | margin 16, top inset 10, 32 pt rows in the body font (18.5 pt line) at black 70 % on a 240/255 grey background, no separators | `sidebarRow1` (16, 258.75 in a frame at 242), `sidebarRow2` (+32) |
| Selection | a rounded rectangle 10 pt in from each edge (300 wide) over the row's height, black at 35/255, corner radius 7 (approximate); the separators above and below it disappear; the hosted golden window is not focused, so the accent-blue focused look is not modelled | `list/steps` step 1 pixels rows 34…58 |
| Removing a row | the rows below close up in place | `list/steps` step 2: `item2` (16, 14) |
| `Label` in a row | 48.5 × 24: a 16 pt icon slot the 24 pt icon is centred in (overflowing 4 pt each side), 6 pt to the title, icon tinted with the accent colour (0, 122, 255) | `label` |
| `Toggle` in a row | unchanged: 70 × 18.5 | `toggle` |
| Ideal width | 200 pt (assumed; no golden) | — |

## Verification (2026-09-02)

Tier A: 5 fixtures exact (`list/steps` steps included). Tier B, frames exact: Chromium
≤ 0.73 % pixels, WebKit ≤ 0.56 %, Firefox ≤ 0.74 % (the pinned header's shadow gradient is the
largest difference, `list/sections`). wasm js tests pass.

## iOS selection (iPhone SE simulator, `ios/list/selection`, 2026-09-18)

A selected row fills its row across the card with (209, 209, 214) (`listSelectionFill`), the
separators beside it hidden. Rows outside a `ForEach` take their identity from `tag`, so a
`selection` binding matches them as on Apple's platforms.

## Editing (2026-09-18, `ListEditingTests`, `ios/list/editing`)

`ForEach.onDelete` and `onMove` (and the binding-backed `ForEach(_:editActions:)` and
`List(_:editActions:)`, which delete and move through the collection with
`remove(atOffsets:)` and `move(fromOffsets:toOffset:)`), `deleteDisabled`, `moveDisabled`,
`EditMode`, the environment's `editMode` binding and `EditButton`. A list deletes its selected
rows on the Delete key through their `ForEach` and reorders a row dragged along the list
(macOS: any press on a movable row; iOS: a press on the grip in edit mode), landing before the
row whose middle the drop passed. In edit mode on iOS a list with a selection takes a press anywhere on a row as a toggle of its selection, without following a link in the row (2026-11-11, SimpleToDo); a row's `tag` is what the selection holds when the selection takes the tag's type, over the `ForEach` id. In edit mode on iOS the rows of a `ForEach` with `onDelete`
show a 22 pt red (255, 58, 62) disc with a white minus 17 in from the card's edge and move
their content 40 in; rows with `onMove` show three grey (197, 197, 199) 21.5 × 1 lines 5 apart,
18 from the card's trailing edge; other rows keep their place (measured on the simulator,
Tier A exact, Tier C 0.9 %). A press on the disc reveals the row's Delete (2026-10-11): the
content eases left by the strip's width, the minus turns a quarter turn into a bar, the Delete
button deletes and a press anywhere else shuts the row.

### Swipe actions

`swipeActions(edge:allowsFullSwipe:content:)`: a sideways drag on a row (iOS) shifts its content
and reveals the edge's buttons, laid out outermost first; past half the strip the row rests open,
a press on a button runs it and closes the row, a press anywhere else closes it, and a drag past
60 % of the row runs the outermost action when `allowsFullSwipe`. A row of a `ForEach` with
`onDelete` and no trailing actions gets a trailing Delete on iOS. On macOS a trackpad's sideways
scroll over the row (the wheel's horizontal delta) past 30 pt opens the strip toward that edge and
the other way shuts it (2026-10-11). A released row eases to rest or shut over a quarter second
(ease-out; the list subscribes to frames meanwhile).

The opened row on iOS 27.2 (2026-12-29: real `List` rows on an iPhone SE simulator, swiped by
synthesized touches; view frames, corner radii, fonts and screenshots read. The 11 standard rows
were captured twice, pixel for pixel the same; the 38 others, of other heights and titles, once):

- The buttons are pills of their own, 10 pt apart and from both ends of the strip, and the row
  shifts by the strip's width.
- The row turns into a grey slab, (229, 229, 234) or (44, 44, 46) in dark, over the list's ground,
  rounded like a card (26) where it uncovers the pills; the separators at both its ends go. A plain
  list does the same.
- A pill is 4 pt short of the row above and below. With a title alone among the buttons it is at
  most 80 high with 16 pt corners; otherwise it is a capsule at most 50 high.
- Titles are 13 pt white with 12 on each side. Buttons of one kind share the widest one's width,
  up to 100; past that each keeps its own. For a shared width a symbol counts at its full 18 pt
  size though it is drawn at 13 beside a title (a flag 20.5 for 15); a bitmap keeps its own size
  (read from a `UITableView`, not from a `List`).
- An icon alone is 60 wide, or 50 at its full height of 50. Symbols take their filled variant.
- When every button has an icon and a title and the row leaves 30 pt for the icon's pill (a row
  61 or 62 high), the title goes under the pill, 4 below it in the secondary label colour, and the
  pill widens to the title.
- Colours: the destructive role's red, else the tint, else (199, 199, 204), (72, 72, 74) in dark.

These are read off Apple's views except the symbol's 18 pt, which is fitted to its drawn size. The
harness cannot swipe, so there is no golden: `ListEditingTests` holds the strip's width and every
pill of 18 of the rows. A one-off comparison on 2026-12-29 (iOS 27.2, not a test in the
repository) put our native renders of the 49 rows within 0.12 % of the pixels of Apple's
screenshots; 38 of the 49 were captured once, so nothing but that one picture backs them.
`trash.fill` is a stand-in glyph without a filled shape. iOS 26 gets the same look: that is an
assumption, not a measurement.

Not measured: the pills while the finger is down or in a full swipe, the easing, right to left, a
row with its own background, the last row of a card, the Delete that edit mode reveals, and macOS, where the
strip keeps full-height cells (74 pt minimum, 16 pt of padding; approximate).

Reordering (2026-10-11): the row being dragged is painted last, lifted — scaled by 1.02 about
its centre under an 8 pt shadow at 18 % — at its drag offset, and the rows it has passed shift
by its height into the gap it left (the same destination rule as the drop). Approximate.

`refreshable(action:)` (iOS, touch): a pull past the top of a scroll view moves the content down
through UIScrollView's rubber band — offset = (1 − 1 / (x · 0.55 / d + 1)) · d for a pull of x
against a view d tall (half the finger at first, ever less after; 80 pt for a 200 pt pull in a
300 pt view); released past 60 pt it runs the action, the content held 60 down behind a
circular spinner until the action returns. The spinner's growth is not measured.

## Looks (macOS 26.6, `list/alternating`, `list/prominence`, `list/outline`, `list/tint`, `list/separators`, `list/background`, `list/pinning`; iPhone SE simulator `ios/list/spacing`; 2026-09-19)

| Property | Value | Probe |
|---|---|---|
| Alternating rows (`.inset(alternatesRowBackgrounds: true)`, `alternatingRowBackgrounds(.enabled)`) | every other row filled, no separators; the rows keep their places (the stripes: "Alternating rows" below) | `altRow1…4`, `enabledRow1…3` |
| `headerProminence(.increased)` | no change on macOS: the header keeps the subheadline look; the first header is pinned as always, its line 6 down in the 27 pt strip (the probe reads the pinned place) | `increasedHeader` (16, 6), `standardHeader` (16, 88) |
| Outline (`List(_:children:)`, `OutlineGroup`, `DisclosureGroup`) | every row moves 9 in for the chevron column; a row with children shows a 1 pt grey (128) chevron 5 × 5.5 centred 18.5 in, pointing down while expanded; children rows sit 13 further in per level; a press on the chevron column discloses (SwiftUI toggles on the chevron; the whole column here) | `Fruits` (25, 30), `dgApple` (38, 192) |
| `listItemTint` | the row's label icons take the tint (fixed and preferred alike); pixels frames-only (the symbols are stand-ins) | `green`, `orange`, `plain` |
| `listSectionSeparator(.hidden)` | the section's header line disappears; `listSectionSeparatorTint` draws the standard grey (macOS ignores the tint); `listRowSeparator(.hidden, edges: .top)` hides the line above the row | `list/separators` pixels |
| `scrollContentBackground(.hidden)` | the list's white is gone: what is behind it shows (yellow), the separators stay | `list/background` pixels |
| Pinned header while scrolling | only the first header pins and it stays as the content scrolls under it; the second section's header scrolls up beneath the strip. The content keeps the 10 pt inset below its last row, so `scrollTo` at the end leaves it 10 above the bottom | `list/pinning` `scroll` |
| iOS `listRowSpacing(12)`, `listSectionSpacing(30)` | rows become cards of their own, 12 apart, no separators; a section header sits the spacing plus its own 10 below the previous card (the default spacing is 17.5); a header-less card sits the spacing itself below the previous card (default 35) | `a2` (32, 128.25), `b1` (32, 258.75); `ios/list/sectionspacing` `s2` (32, 156.25), `s3` (32, 252.25) |
| iOS `listSectionSpacing(.compact)` (iOS 27 simulator, 2026-10-11) | header-less cards 12 apart; a section header's text 16 below the previous card (27.5 by default) | `ios/list/compact` `c2` (32, 166.75), `c3` (32, 234.75) |
| Focused selection (macOS 27.0.1, 2026-12-29; Docs/elements/Table.md) | the selected row's band fills with the system's selected content colour, (0, 100, 225) or in dark (0, 89, 209) (it was read as (52, 122, 225) on 2026-10-11), 8 pt continuous corners, inset 10 like the grey band; label colours turn white at their level's strength, explicit colours stay. An inactive window (the goldens') keeps the grey band. The runtime shows it while the list has keyboard focus and the host is focused (`Runtime.hostIsFocused`) | `KeyboardTests.listArrowKeysMoveTheSelection` |
| Outline chevron presses (2026-10-11) | a press within 8 pt of the chevron's centre toggles the row; the rest of the row selects as any row | `ListLooksTests.outlineRowsDiscloseOnAPress` |

Every row is laid out (no laziness: `pf-perf`). `listRowHoverEffect` and
`listRowHoverEffectDisabled` are accepted without effect (an iPadOS pointer look).

### Alternating rows (macOS 27.0.1, 2026-12-29)

Read from 32 lists in hidden AppKit windows, each captured twice with identical pictures: none to 20
rows, five heights, a taller row, sections, footers, an outline, a selection. macOS 26 filled the
rows edge to edge and stopped at the last one; macOS 27 does not.

- An inset list's stripes stand 10 in from each side with continuous 8 pt corners, the selection's
  shape. A plain list's run edge to edge, a bordered one's from border to border, square.
- The first row is plain and every second one is striped, whatever its height. Below the last row
  the stripes go on, each a row's least height (24, or `defaultMinListRowHeight`), to the bottom.
- A footer counts as a row and is striped when its turn comes. A header does not. Every `Section`
  after the list's first starts again, with its first row striped; loose rows after a section do not.
- The colours are AppKit's `alternatingContentBackgroundColors`: (244, 245, 245), and white at 0.047
  in dark. A selected row shows only its selection; a `listRowBackground` covers the stripe.

`ListStripesTests` holds these cases; `list/alternating` shows the stripes, but their colour is too
close to white for the pixel tier to judge. Open: a sidebar list with alternating rows (macOS 27 also
fills its plain rows white; ours draws the stripes only), and a scroll past the content's end.

## Section index (iPhone SE simulator, `ios/list/section-index*`)

Measured on iOS 27.0 (2026-12-23); the goldens recaptured on iOS 27.2 (2026-12-24, decision 0028), where
only the grouped rows' content inset moved (20 for 16) and the index did not.

`sectionIndexLabel(_:)` on two or more sections puts their labels down the list's trailing edge;
`listSectionIndexVisibility(.hidden)` removes them, and one labelled section alone shows no index
(`ios/list/section-index-partial`). The index takes no room: rows keep their frames
(`ios/list/section-index` and `section-index-hidden` have the same frames).

| Constant | Value | Fixture |
|---|---|---|
| Label | 11 pt semibold in the tint (cap height 8), centred in a 15 pt column at the trailing edge (ink centred on x = 312.5 of 320) and clipped to it | `section-index`, `section-index-plain` |
| Entry | 14 pt a label, the cap 3 down; the entries centred down the list's frame, below a navigation bar (centre 342.5 in a list from 116.5 to 568) | `section-index`, `section-index-nav` |
| Capacity | a list holds ⌊height / 13.8⌋ entries (26 labels all show from 359 pt and not at 358; 4 from 56, 3 from 42, 2 from 28: between 13.77 and 13.81); the entries are still 14 pt, so a full index can run past the list's ends (26 labels are 364 pt in a 359 pt list) | `section-index-alphabet`, measured at more heights |
| Thinning | with more labels than entries, an odd number of slots s alternates labels and bullets: the first label, then after each bullet the label one past the whole part of a running sum of (n − 2) / (s − 2), added once a slot in double precision (the sum of 24/7 seven times falls just short of 24, so 26 labels in 9 slots read A • E • L • S • Y), and the last label is added when the slots did not end on it (… Y Z). 26 labels read A • F • P • Z at 100 pt, A • C • E • H • J • M • O • R • T • W • Z at 300 | `section-index-crowded`; `ListSectionIndexTests` holds the twelve measured rows |
| Bullet | a 6 pt disc in the tint in a 12 pt entry | `section-index-crowded` |
| No index | a list under 27.6 pt, or one labelled section | `section-index-partial` |

Not modelled: a Q sits 1 pt lower than the other capitals and pushes the labels after it down
by that point (its tail; `g` and `y` do not). A press or drag on the index cannot be driven in the
harness, so the scroll it causes follows UITableView's index and is not measured.

## Separator tints by edge (`list/separator-edges`, macOS 27.0.1; `ios/list/separator-edges`, `ios/list/separator-edges-plain`, iOS 27.2; 2026-12-25)

Two identical captures each. Ten rows; the lines between them, top to bottom:

| Line between | Rows' tints | Apple |
|---|---|---|
| r0, r1 | r1: red on `.top` | red |
| r1, r2 | none | the separator grey |
| r3, r4 | r3: blue on `.bottom` | blue |
| r4, r5 and r5, r6 | r5: green on every edge | green, both |
| r7, r8 | r7: blue on `.bottom`, r8: red on `.top` | blue |
| r8, r9 | none below r8 | grey |

The same on macOS and in both iOS styles: the line under a row takes that row's bottom tint, else
the next row's top tint. The tints are the system colours at full strength ((255, 56, 60),
(0, 136, 255), (52, 199, 89)); the lines are 1 pt at 16…304 (36…284 in the iOS cards). Tier A
exact; Tier C `list/separator-edges` 0.00 %, the iOS two 0.52 % and 0.63 %.

## Where a separator starts and ends on iOS (`ios/list/separator-leading`, `ios/list/separator-leading-plain`, iOS 27.2, 2026-12-26)

Two identical captures each (frames and pixels). The line under a row, in the inset grouped
list (content 36 … 284) and the plain one (content from 16):

| Row | Line, grouped | Line, plain |
|---|---|---|
| A text | 36 … 284 | 16 … 304 |
| A 30 pt swatch, then a text in an `HStack` | 74 … 284: the text's leading edge | 54 … 304 |
| A `Label` | 76 … 284: its title's leading edge | 56 … 304 |
| Two texts either side of a spacer | 36 … 284: the first text | 16 … 304 |
| The swatch row with `alignmentGuide(.listRowSeparatorLeading) { _ in 0 }` | 36 … 284 | 16 … 304 |
| A text with the leading guide at its leading edge + 40 | 76 … 284 | 56 … 304 |
| A row-wide stack with `alignmentGuide(.listRowSeparatorTrailing)` at its trailing edge − 40 | 36 … 244 | 16 … 264 |
| A swatch over a text padded 30 on its leading side | 66 … 284: the text itself, inside its padding | 46 … 304 |
| A colour with no text | 36 … 284 | 16 … 304 |

So the line starts at the row's `listRowSeparatorLeading` guide, and without one at the leading
edge of the first text in the row; it ends at the `listRowSeparatorTrailing` guide, else at the
style's edge. A plain list's lines stop 16 short of the trailing edge (ours ran to the edge in
every plain fixture). Both guides are alignments of their own, so an explicit value crosses the
row's stacks to the list.

macOS 27.0.1 draws the same ends (`list/separator-leading`, the same rows in the default style,
two identical captures, 2026-12-26): 54 … 304 after the swatch, 38 … 304 in the label row,
56 … 304 for the guide at 40, 16 … 264 for the trailing guide, 46 … 304 for the padded text and
16 … 304 otherwise. The same fixture shows that macOS also rounds a row's height up to a whole
pixel and centres the content in it, as iOS does: 28.74 pt of content make a 37 pt row
(36.74 unrounded, the content 0.13 lower) and 16.2 pt a 24.5 pt row. Tier A exact, Tier C 0.00 %.

A `Label` row (`ios/label/list`, iOS 27.2): the label is as tall as its title (24.5 with a
28.5 pt gear), the icon centred on the title's centre and overflowing it, so the rows stay 56
apart (ours grew to 57). A 1 pt difference in a symbol's own height is the symbol size table's
(Docs/elements/Image.md), not this layout's.

Tier A exact for the two new fixtures; Tier C 0.49 % each, `ios/label/list` 1.42 % → 0.89 %,
`ios/list/separator-edges-plain` 0.63 % → 0.58 %.

## Edit-mode accessories on iOS (`ios/list/editing`, `ios/list/multiselect`, iOS 27.2, 2026-12-26)

Read from the committed 27.2 goldens (the numbers in the code were iOS 26's):

| | iOS 27.2 | before |
|---|---|---|
| Delete disc, selection circle | 21.5 across, 21 in from the card's edge (37 … 58.5), its top on the pixel under the row's centre − 10.75 (62 … 83.5 around 72.5) | 22 across, 17 in |
| Disc fill | (255, 56, 60) | (255, 58, 62) |
| Minus | 10.5 × 1.5 at the disc's centre | 10.5 × 2 |
| Reorder grip | three 21.5 × 1.5 lines 4.75 apart about the row's centre, ending 21.5 from the card's trailing edge (261 … 282.5) | 1 pt lines 5 apart, 18 in |

Tier C `ios/list/editing` 1.41 % → 0.77 %, `ios/list/multiselect` 0.58 % → 0.21 %, its
selected step 1.00 % → 0.72 %. The lines' rounded ends are not drawn.

## Section separators on iOS (`ios/list/section-separators`, `ios/list/section-separator-edges`, `ios/list/section-separators-grouped`, iOS 27.2, 2026-12-25)

Two identical captures each. In the plain style a 0.5 pt line (16…304) runs under the last row of
every section, and under the last row of the list (`ios/list/plain` shows the same at 111 and
233.5; we drew neither). It is the section's bottom separator:

| Section | Apple |
|---|---|
| default | grey line under its last row |
| `listSectionSeparator(.hidden)` | none |
| `listSectionSeparator(.hidden, edges: .bottom)` | none |
| `listSectionSeparator(.hidden, edges: .top)` | grey line (no change) |
| `listSectionSeparatorTint(.red)` | red |
| `listSectionSeparatorTint(.blue, edges: .bottom)` | blue |
| `listSectionSeparatorTint(.green, edges: .top)` | grey (no change) |

The lines between a section's rows stay grey in every case. The headers are transparent in the
capture, so a line above the first row, inside the header, could not be read. The inset grouped
style draws no section line and the modifiers change nothing there. Every line of ours is now at
Apple's place in the five fixtures.

### Rows against their section, and `.visible` (`ios/list/section-separator-rows`, `ios/list/section-separator-visible`, iOS 27.2, 2026-12-25)

Two captures each, identical, and two throwaway ones for the cases in between. Every section has
one row unless noted; "top" is a line at the top of the first row's cell, which no section has by
default.

| Last (or first) row | Section | Bottom line | Top line |
|---|---|---|---|
| `listRowSeparatorTint(.red)` | `listSectionSeparatorTint(.blue)` | blue | none |
| `listRowSeparatorTint(.red)` | nothing | red | none |
| `listRowSeparator(.hidden)` | nothing | none | none |
| `listRowSeparator(.hidden)` | `listSectionSeparatorTint(.green)` | green | none |
| `listRowSeparatorTint(.red)` | `listSectionSeparator(.hidden)` | none | none |
| `listRowSeparator(.hidden, edges: .top)` | `listSectionSeparator(.visible)` | (off screen) | grey |
| two plain rows | `listSectionSeparator(.visible)` | grey | grey |
| `listRowSeparatorTint(.red)` | `listSectionSeparator(.visible)` | grey | grey |
| plain | `listSectionSeparator(.visible, edges: .bottom)` | grey | none |
| `listRowSeparator(.hidden)` | `listSectionSeparator(.visible)` | grey | grey |
| `listRowSeparator(.visible)` | nothing | grey | grey |

So the section's bottom line is hidden by the section's `.hidden`; drawn by its `.visible`
whatever the row says, in the section's tint or grey (the row's tint is dropped); drawn in the
section's tint when it has one, also over a row that hides its own; and otherwise follows the
row. The top line is drawn only when `.visible` asks for it, on the section or on the first row.
We drew no top line, hid the green one and drew the row's red under a `.visible` section. All
line positions and colours now match in both fixtures (read from the renders; Tier C cannot see
1 pt lines) and `sectionLinesAgainstTheirRows` holds the rules. Not measured: the top line's
tint (assumed: the section's top tint, else the row's when the row asked), lists without
sections, and macOS.

The separator grey itself was 230 where Apple's reads 232 (black at 23/255 over a white row),
and in dark 25 where Apple's is (42, 42, 44) over black and (56, 56, 59) over a (28, 28, 30)
card, which is (84, 84, 88) at a half (`listSeparatorDark`; `ios/dark/list-plain`,
`ios/dark/list`, `ios/list/plain`, `ios/list/basic`): both set, and the lines of those four
goldens now read exactly as Apple's.

### `.visible` where the style draws no line (`list/separator-visible`, macOS 27.0.1; `ios/list/separator-visible-grouped`, iOS 27.2; 2026-12-25)

Two identical captures each.

- macOS: `listRowSeparator(.visible)` changes nothing. A row before a section header has its
  line with or without it, and the list's last row has none even when it asks. We already drew
  that (every line of the golden at Apple's place and grey, Tier C 0.00 %).
- iOS inset grouped: a card has no line at its top or bottom, and `.visible` adds them. On the
  card's last row it is the usual row line (20 in from each side of the card, the last point of
  the card). On its first row it is a line across the card's whole width at the card's top,
  drawn over the ground where the corners curve away (220 there, 232 over the card). We drew
  neither. Now both are at Apple's place: the top line within 4 levels everywhere, the bottom
  one equal except over the last pixel rows of the card's corners, whose curve differs slightly
  from Apple's as before. `listSectionSeparator(.visible)` alone on a card and the tints on
  these lines are measured in the next section.

### One colour for a section's two lines (`ios/list/section-separator-top-tint`, `ios/list/section-separator-tint-edges`, `ios/list/section-visible-grouped`, `ios/list/section-tint-edges-grouped`, `ios/list/separator-visible-plain`, iOS 27.2, 2026-12-25)

Two identical captures each. The lines were read from the goldens row by row (position, extent
and colour); the pixel tier cannot see a half-point line.

| Section (plain style, one row) | Apple's top line | Apple's bottom line | Ours before |
|---|---|---|---|
| section `.visible`, section tint red on `.top` | grey | grey | red top |
| section `.visible`, section tint red on `.bottom` | red | red | grey top |
| section `.visible`, section tint green | green | green | the same |
| row `.visible`, row tint blue on `.top` | grey | grey | blue top |
| row `.visible`, row tint blue on `.bottom` | blue | blue | grey top |
| row `.visible`, section tint green on `.bottom` | green | green | grey top |
| row `.visible`, section tint green on `.top` | none | grey | green top |
| row `.visible` with a blue tint, section tint green | none | green | green top |

So the two lines of a section have one colour, the bottom edge's tint (a UIKit cell has one
separator colour): a tint on the top edge alone colours neither line, and one on the bottom
edge alone colours both. And a section that says anything about its top edge owns that line:
a section tint there, without `.visible`, takes away the top line a row asked for. The rule is
now: the top line is drawn when the section says `.visible` for the top edge, or when the
first row does and the section has neither a visibility nor a tint for that edge; its colour
is the bottom line's (the section's bottom tint, else the row's bottom tint, else grey; a
section visibility for the bottom edge drops the row's tint, as measured before).

In a plain list without sections, `.visible` on the first and last rows changes nothing: no
line above the first row, the usual one under the last (`ios/list/separator-visible-plain`;
we drew that already).

Inset grouped cards:

| Card | Apple | Ours before |
|---|---|---|
| section `.visible` | a line across the card's top (16 to 304 of 320) and the row line under the last row (36 to 304) | neither |
| section `.visible`, tint red | both red | neither |
| section `.visible`, tint red on `.top` | both grey | neither |
| section `.visible`, tint red on `.bottom` | both red | neither |
| row `.visible`, row tint blue on `.top` | both grey | blue top |
| section tint green alone, two rows | no section line; the line between the rows stays grey | the same |

So a card follows the same rule, except that it has no line at its top or bottom until the
section or a row says `.visible`. All eighteen iOS list fixtures with separators now have every
line at Apple's place and in Apple's colour; where a card's line crosses its rounded corner it
clears the curve about 5 pt later than Apple's at the top and half a point earlier at the
bottom, the corner's shape as before. Not measured: a section `.hidden` for the top edge over a
row that asks for it, and these lines in dark.

## Section separators on macOS (`list/section-separator-visible`, macOS 27.0.1, 2026-12-25)

Two identical captures; the lines read from the golden row by row. A macOS list has one line a
section can speak for, the one under its header, and row lines under every row but the list's
last.

| Section | Apple | Ours before |
|---|---|---|
| `listSectionSeparator(.visible)` | no change: header line, row lines, all (230, 230, 230) | the same |
| `.visible` with a red tint | no change, grey | the same |
| `.hidden, edges: .top` | the header's line stays | hidden |
| `.hidden, edges: .bottom` | the header's line stays | the same |
| `.hidden` (both edges, `list/separators`) | the header's line goes | the same |
| a red tint on `.bottom` | grey | the same |

So the header's line goes only when the section hides both edges. Every line of the golden
below the pinned first header is now at Apple's place and grey (the pinned header's gradient
is not drawn, as before); Tier C 0.01 %.

## `scrollTo` on a row (`list/scroll-to`, macOS 27.0.1, 2026-12-25)

Two identical captures. A 300 × 200 list of thirty rows (24 pt cells, the text 16 tall and 4
down in its cell, the first cell 10 below the list's top) under a `ScrollViewReader`:

| Step | Apple | Ours before |
|---|---|---|
| `scrollTo(20)` (below the fold) | row 20's text at y 180: its cell's bottom on the list's bottom | 184: the text's bottom on the list's bottom |
| `scrollTo(5, anchor: .top)` | text at y 4: the cell's top on the list's top | 0 |
| `scrollTo(12, anchor: .center)` | text at y 92 | the same (the text is centred in its cell) |
| `scrollTo(0)` | text at y 4: the cell at the top, the 10 pt inset above it scrolled away | 0 |

So the target is the row's cell, as on iOS (`ios/nav/list-scroll`); the list now gives its
cell to the scroll view on macOS too. All frames exact, each step's pixels 0.00 % off. AppKit's
list reports only the rows in view, so the frame test compares those.

## Not yet covered

Hover highlight, the pinned header's gradient shadow and
the lifted reorder row's exact look. Rows are lazy since 2026-10-12 (pf-perf): a `ForEach` in
a list creates rows a viewport ahead of the visible region, as a lazy stack's does
(`Docs/elements/Performance.md`).

## iOS: a row's height is a whole number of pixels (iOS 27.2, `ios/dark/form-controls`, 2026-12-26)

A gauge's row content is 55.31 pt tall (a 21.31 pt body label over a 16 pt bar and the caption
labels), which with the row's 15 pt insets is 85.31 pt. On the 2x simulator the row is
85.5 pt: the gauge sits at y 320.595 and the next row's content at 406.0, where an unrounded
row would put them at 320.5 and 405.81. So a row's height is rounded up to a whole pixel and
its content is centred in the rounded height (the 0.095 pt above the gauge is half of the
0.19 added). Rows whose height is already a whole pixel (every other iOS list golden) are
unchanged. Ours: `ListContentNode` rounds `(height × displayScale)` up on iOS
(`IOSListRowPixelTests`). Not measured: a 3x device (the rule is applied at the display's
scale), macOS (unrounded, as its goldens show).

## iOS: a list set in from the window's edge (iOS 27.2, `ios/list/inset-margins`, 2026-12-26)

Two identical simulator captures. A grouped list's cards are 16 pt from the list's edges
only while the list reaches the window's edge. Forms padded 4, 12, 16 and 40 pt have their
cards 12, 8, 8 and 8 pt from their own edge; a form padded 30 pt on the leading side only
has its card 8 from the leading edge and 16 from the trailing one. A plain list padded
12 pt starts its row content 8 in instead of 16. So each side keeps

    max(8, 16 − the list's distance from the window's edge on that side)

which is UIKit's layout margin: 16 from the window, never under 8 from the view itself.
Row content stays 20 inside the card.

Ours: `ListContentNode` reads its place in the window when it lays out and lays its rows
out in a frame that reaches up to 8 pt (`listEdgeMarginGiven`) past its own on each side.
A row is first measured at the unreduced margins, so a row whose text wraps within those
last 16 pt may be measured one line taller than it is laid out.

Not measured: a list in a split view column or a sheet (where the container, not the
window, may set the margin), landscape safe-area insets, `contentMargins`, macOS (unchanged).

