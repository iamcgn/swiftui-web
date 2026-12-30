# Grid, GridRow

Apple docs: [Grid](https://developer.apple.com/documentation/swiftui/grid),
[GridRow](https://developer.apple.com/documentation/swiftui/gridrow),
[gridCellColumns(_:)](https://developer.apple.com/documentation/swiftui/view/gridcellcolumns(_:)),
[gridColumnAlignment(_:)](https://developer.apple.com/documentation/swiftui/view/gridcolumnalignment(_:)),
[gridCellAnchor(_:)](https://developer.apple.com/documentation/swiftui/view/gridcellanchor(_:)),
[gridCellUnsizedAxes(_:)](https://developer.apple.com/documentation/swiftui/view/gridcellunsizedaxes(_:)).

## API surface

| API | Notes |
|---|---|
| `Grid(alignment:horizontalSpacing:verticalSpacing:content:)`, `GridRow(alignment:content:)` | implemented |
| `gridCellColumns`, `gridColumnAlignment`, `gridCellAnchor`, `gridCellUnsizedAxes` | implemented |
| Views outside a `GridRow` | implemented: a row spanning every column |
| `GridLayout` as a `Layout` value | implemented |
| `LazyVGrid`/`LazyHGrid`/`GridItem` | implemented (Docs/elements/Lazy.md) |

## Behaviour

`GridNode` walks its content: a `GridRowNode` (transparent, `_GridRowProviding`) contributes its
layout children as cells, a lone layout child becomes a row spanning all columns, and a unary
modifier on a row applies to each cell through the modifier's proxies. `plan` sizes columns
(rigid widths, flexibility, spans), resolves the proposal, then rows: each cell's `dimensions`
for its column width, the row's guide (`GridRow(alignment:)` or the grid's vertical alignment)
and height, the vertical gap from the cells' spacing preferences; cells are placed by anchor or
by the column's horizontal alignment through their alignment guides. `paintedChildren` are the
cells, so transitions and ghosts work as in stacks.

## Measured (macOS 26.2, `grid/basic`, `spacing`, `modifiers`, `alignment`, `flexible`, 2026-09-03)

| Rule | Value | Probe |
|---|---|---|
| Column width | the widest rigid cell in the column ("A"/red/"G" → 30; "BB"/"E"/"H" → 17; "CCC"/blue → 50), columns 8 pt apart: 113 wide | `grid`, `red`, `bb`, `blue` |
| Row height and spacing | the tallest cell (16, 40, 16); gaps are the widest spacing distance between stacked cells: 8.15 under a text row, 4.74 above one (84.89 tall) | `a` (57.55), `blue` (81.70), `g` (126.45) |
| Cell alignment | the grid alignment: `.center` centres "A" in its 30 pt column and "E" in the 40 pt row; `.topLeading` puts cells at their cell's origin; `.bottomTrailing` at its far corner | `a` (114), `e` (93.70); `grid/spacing`; `grid/alignment` |
| Explicit spacing | `horizontalSpacing: 20, verticalSpacing: 4`: 60 + 20 + 30 wide, 30 + 4 + 20 tall | `grid/spacing` |
| `gridCellColumns(2)` | "Header" spans columns 1–2 at the grid's alignment; a spanning cell ignores column alignments | `header` (0, 67.85) |
| `gridColumnAlignment(.trailing)` | "A" trails in its 78 pt column (x = 69) | `a` |
| `gridCellAnchor(.bottomTrailing)` | "E" at the far corner of its cell | `e` (312, 116) |
| A flexible view outside rows | the 4 pt green fills the 320 proposal and the extra 207 spreads equally: columns 9 + 69, 60 + 69, 28 + 69 | `divider`, `red` (86), `ccc` (223) |
| `gridCellUnsizedAxes(.horizontal)` | the blue fills its 78 pt column but did not size it | `blue` (0, 152.15, 78) |
| Flexible columns | three columns each holding a flexible colour share `frame(width: 280)` equally: 88 each | `grid/flexible` |
| A row's `.probe` | reports the last cell (the modifier applies per cell) | `row1` = `ccc` |

## Verification (2026-09-03)

Tier A: 5 fixtures exact. Tier B 5/5 in Chromium, WebKit and Firefox. `GridTests` cover
rigid columns and spans, anchors, column alignment, flexible sharing and the flexible spanning
row. wasm js tests pass.

## Measured (macOS 27.0.1, `grid/forms`, 2026-12-26)

85 probes, all exact; pixels 0.00 % (before: 37 probes off).

| Rule | Value | Probe |
|---|---|---|
| A row's own alignment, anchors at unit points and in a spanning cell, two column alignments in one column | as before (no change needed) | `rows`, `columns` |
| A grid offered less than its width | the columns that cannot change keep their widths; the others share the rest, the one with least to give first, each between its cells' narrowest and its ideal: cells of 20…80 and 20…60 beside a fixed 30 in 130 are 44, 44, 30; 50…80 and 20…60 are 50, 38; 20…80 and 20…30 are 58, 30 | `squeezed`, `minimums`, `smallIdeal` |
| The same grid with room | cells stay at their ideals (80, 60, 30 in 200) | `roomy` |
| A capped and a free flexible column | share equally (62, 62 in 130) | `cappedAndFree` |
| `layoutPriority` on a cell | its column is served first with everything but the gaps (118 of 130); the next column gets what is left (0) and a fixed one keeps its width, so the row overflows; a negative priority is served last (0 beside 88 and 30) | `priority`, `lowPriority` |
| Flexible rows | share the height the other rows leave (two over a 10 pt row in 60: 19 each); a flexible row is at least its fixed cells' height, the one needing least first (30 and 27 in 54, 3 pt over) | `twoFlexibleRows`, `oneFlexibleRow`, `mixedRows` |
| A flexible cell with `gridCellUnsizedAxes` | does not size its column or row, but the column or row counts in the sharing: beside it a flexible column takes half of 127 (63.5), not the rest; rows likewise | `unsized` |
| A flexible view between rows, the grid in a stack | the grid takes the width the stack's other children leave | `divided`, `dividedRow` |
| A span past the last column | adds columns; the extra width a rigid span needs goes to the columns no one-column cell sits in (20 and 26 stay, the grid is 70) | `spans` |

Not measured: flexible spanning cells with priorities, the same on iOS (and see below).

## Measured (macOS 27.0.1, `grid/spacers`, 2026-12-26)

71 probes, all exact; pixels 0.00 % (before: 29 of the first 39 probes off, 13.41 %). The
fixture was captured twice, the captures agree.

| Rule | Value | Probe |
|---|---|---|
| A `Spacer` in a row | takes what the offer leaves once every column has its width, not a share of it: between two 30 pt cells in 200 it is 128; under a 50 pt cell it is 78 (200 − 12 − 30 − 50 − 30) and the column the wider of the two, so the grid is 150 | `inRow`, `underWide` |
| Its row | likewise: 30 of 70 over a 14 pt cell and under a 20 pt row; 20 of 40 beside 20 pt cells. A `Color` in the same places takes everything (128 × 44) | `underWide`, `inRow` |
| Minimum length | counts on both axes and is not what the leftover is counted from (a 20 pt minimum under 50: still the leftover); a row squeezed below it overflows (40 in a 90 pt grid: 112 wide) | `longUnderWide`, `minLength` |
| Several spacer columns or rows | share the leftover equally (76 and 76 of 152; rows 37 and 37 of 74) | `twoSpacers`, `spacerRows` |
| Beside a flexible column | nothing is left: the spacer's column keeps its cells' width (40) and the `Color` takes 118 | `besideFlexible` |
| `gridCellUnsizedAxes(.horizontal)` on a spacer | the column is its minimum length (8), the grid does not grow | `unsizedSpacer` |
| A spacer between rows | fills the height left (58 of 110); across, it is offered the leftover plus the gaps it covers and widens the columns equally only when that is more than they are (50 under 76: no; 120 over 86 with a 100 pt minimum: 47 and 67) | `betweenRows`, `longBetweenRows` |
| `layoutPriority` on rows | the rows of the highest priority are served first with everything but the gaps (98 of 110); a flexible row after it gets 0 or its fixed cells' height (14), a fixed row keeps its height, so the grid overflows (120 and 138 in 110) | `rowPriority`, `rowPriorities` |

Not measured: the same on iOS. Uneven minimums and priorities are in `grid/spacer-priorities`,
below. Measured and not reproduced: an unframed grid with a spacer
row directly in a stack is 230 pt tall for an offer of 250 on Apple's (the offer less the
row's 20 pt cell); our stack offers the 230 a second time and the grid comes out 210 (the
same second offer as for unsized flexible cells: 133 for an offer of 200 and less again for
133). The stack is not this row's to change.

## Not yet covered

`GridLayout` as a `Layout` value (and `AnyLayout(GridLayout())`), lazy grids, rows with more
cells than the widest earlier row combined with spans in later rows (columns are counted from
the widest row), right-to-left, animating cell changes.

## Measured (macOS 27.0.1, `grid/spacer-priorities`, 2026-12-27)

Eight grids, 46 probes, captured twice with identical frames and pixels. Before 24 probes off
and 7.86 % of pixels; now all exact, 0.00 %.

| Case | Measured | Ours before |
|---|---|---|
| Spacers of 10 and 70 pt at least, 86 pt left over | 16 and 70: the one with the larger minimum takes its share or its minimum first, the other what is left | 43 and 70, 27 pt over |
| The same with 72 pt left | 10 and 70, the grid 8 pt over | 36 and 70 |
| Spacer rows of 10 and 40 pt at least, 52 pt left | 12 and 40 | 26 and 40 |
| A spacer with `layoutPriority(1)` beside one without, in 200 | the first takes everything but the gaps (182) and the row's whole height, the other its 8 pt minimum, the two 30 pt cells keep their widths: the grid is 268 wide | 61 and 61 |
| A `Color` with a priority beside a spacer and a `Color` | the `Color` takes everything | the same |
| A flexible cell across two columns with `layoutPriority(1)`, beside a flexible column, in 180 | the span is served first with everything but the gap beside it (174): its 20 and 30 pt columns grow equally to 79 and 89, the flexible column keeps its cell's 20, the grid is 200 wide | the span stayed 56, the column took 118 |
| The same span without a priority, the column with one | the column takes what is left | the same |

Priority pairs (`grid/priority-pairs`, macOS 27.0.1, 2026-12-27): eight grids, 38 probes,
captured twice with identical frames and pixels. Before 8 probes off and 7.13 % of pixels; now
all exact, 0.00 %.

| Case | Measured | Ours before |
|---|---|---|
| Spacers of priority 2, 1 and none, in 200 | the highest takes everything but the gaps (176), the others their 8 pt minimum | the same |
| Spacers of 40 pt at least with priorities 1 and 2 | the higher takes 182, the lower its 40 | the same |
| A spacer and a flexible column, both `layoutPriority(1)`, beside a 30 pt cell, in 200 | they share everything but the gaps: 94 each, the cell keeps its 30, the grid is 230 wide | 188 and 180 |
| Two spacers of priority 1 around a 30 pt cell | 94 each | the same |
| A flexible cell across two columns and a flexible column, both priority 1, in 180 | each column counts once: the column is 56, the span's 20 and 30 pt columns grow equally to 51 and 61 | the column took 168, the span stayed 56 |
| A flexible column of priority -1 beside a plain one | 0 and everything left (158) | the same |
| A priority on the first of three rows | it takes everything but the gaps and the fixed row (78), the flexible row 0 | the same |
| A priority on one cell of a flexible column | the column takes everything, the other column its cell's 30 | the same |

Not measured: a spacer of a raised priority beside a flexible column of a different raised
priority, a span sharing a priority with one of the columns it covers, iOS.

## Flexible columns offered no width, rows that stop growing (macOS 27.0.1, `grid/flexible-rows`, two identical captures, 2026-12-27)

| Case (gaps 2) | Apple | Ours before |
|---|---|---|
| 2 x 2 colours under `fixedSize()` | 22 x 22, cells 10 x 10 | 2 x 22, cells 0 x 10 |
| the same under `fixedSize(horizontal: true, vertical: false)` in 50 | 22 x 50, cells 10 x 24 | 2 x 50, cells 0 x 24 |
| `Color.frame(maxHeight: 15)` over a colour, in 60 | 15 and 43 | 15 in a 29 pt row, and 29 |
| 2 x 2 colours in 70 x 60; a text row over colours; 12 pt, colour, `minHeight: 30` in 80; a text beside a colour; no height offered; two text rows and a colour in 30 | 29 each; 16 and 42; 12, 32, 32; 42; 10 pt rows; the colour's row 0 | same |

A flexible column offered no width is as wide as its widest cell's ideal. A row whose growing
cells all stop growing is at most that tall and is served before the rows that do not stop,
so they take what it leaves.

`ios/layout/grid-flexible-rows` (iOS 27.2, two identical captures) gives the same sizes but for
its taller text rows (24.5, so 33.5 for the colours beside or under them).

## Cells that do not size their column, least sizes (macOS 27.0.1 and iOS 27.2, 2026-12-29)

`grid/unsized`, `grid/minimums`, `ios/layout/grid-unsized`, `ios/layout/grid-minimums` (two
identical captures each, the same frames on both).

- A cell with `gridCellUnsizedAxes` gets no share of the offer, but its column holds what it cannot
  do without: its least width when the grid is offered a width, its ideal when offered none, all it
  takes when offered everything. A 70 pt box makes its column 70; a view of 40 to 90 with an ideal
  of 50 makes it 40, 50 and 90. Rows do the same with heights.
- A growing column is at least as wide as its growing cells' least width. Of the columns that grow
  without end, the one whose cells need most is served first, as in a stack.
- A cell across columns holds them apart to its least width, however little the grid is offered, and
  one that stops growing is served before the flexible columns.
- The cells of a growing row are offered its height also when the grid was offered none: a cell with
  an ideal height of 9 beside a 20 pt box is 20 tall under `fixedSize`.
- Neighbours that ask for no distance get none (a spacer beside a colour). The default 8 is only for
  a gap at which no two cells meet.

Open differences: a spacer beside a flexible column over a rigid cell in another row (Apple 238,
ours 167 at an offer of 150); a wrapping text across columns offered 30 (28 against 30).
