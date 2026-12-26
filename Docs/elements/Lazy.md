# LazyVStack, LazyHStack, LazyVGrid, LazyHGrid, GridItem

Apple docs: [LazyVStack](https://developer.apple.com/documentation/swiftui/lazyvstack),
[LazyVGrid](https://developer.apple.com/documentation/swiftui/lazyvgrid),
[GridItem](https://developer.apple.com/documentation/swiftui/griditem).

## API surface

| API | Notes |
|---|---|
| `LazyVStack(alignment:spacing:pinnedViews:content:)`, `LazyHStack(…)`, `PinnedScrollableViews` (`sectionHeaders`, `sectionFooters`) | implemented: stacks that fill the axis across them; inside a scroll view a `ForEach` creates its elements as they come within a viewport of the visible region; `pinnedViews` pins the sections' headers and footers to the scroll view's edges (2026-09-19) |
| `LazyVGrid(columns:alignment:spacing:pinnedViews:content:)`, `LazyHGrid(rows:…)`, `GridItem(_:spacing:alignment:)`, `GridItem.Size` (`.fixed`, `.flexible(minimum:maximum:)`, `.adaptive(minimum:maximum:)`) | implemented, eager |
| `Section` headers and footers inside lazy grids | implemented: a line of their own spanning the grid, aligned by the grid's alignment (`lazy/grid-sections`) |
| Laziness | implemented for `ForEach` inside a lazy stack or grid inside a scroll view: elements beyond the first are placeholders sized by the created ones' average until they come within a viewport of the visible region; `scrollTo` and `scrollPosition` to an element not created yet create it where its placeholder sits. Static children and `ForEach` outside scroll views are eager. Created elements are kept (Apple releases the ones scrolled away) |

## Behaviour

**Stacks.** A `LazyVStack` is a `VStack` of its alignment and spacing, proposed nothing along
its axis (`fixedSize(horizontal: false, vertical: true)`: each child takes its ideal height and
the stack is their sum whatever height it was proposed, so a `Spacer` in it takes its minimum,
as in SwiftUI — a distributing stack handed every child a share of its siblings' leftovers, a
proposal nothing memoises, and stretched short rows; Performance.md, 2026-10-25), stretched to
the proposed width (`frame(maxWidth: .infinity)` aligned by the stack's alignment at the top)
inside a `_LazyContainer` (`Runtime/LazyNodes.swift`); a `LazyHStack` an `HStack` proposed
nothing along its width and stretched to the proposed height. Two lazy stacks in an `HStack`
therefore share the width equally, and a lazy horizontal stack bottom-aligns its children at
the bottom of the available height.

**Grids.** `_LazyGridLayout` is a `Layout`: the `GridItem`s are the tracks across the minor axis
(columns of a vertical grid); cells flow line by line, one per track, in order (a horizontal
grid flows column by column). Fixed tracks take their size; the remaining space (the proposal
less fixed tracks and the item spacings, 8 by default) is shared by the flexible and adaptive
items one after another: each is offered what is left divided by the items still to come and
clamped to its bounds, and what it leaves or takes beyond its share changes what the later ones
are offered (`lazy/grid-tracks`). So a 280 grid with 60 fixed and two flexible tracks gets 102
and 80 when the second is capped at 80, and 80 and 124 when the first is. An adaptive item
becomes `floor((room + spacing) / (minimum + spacing))` tracks of its share's width, each at
most its maximum. Minimums that do not fit make the grid wider than its proposal: it reports the
tracks' total, shares that width again when it is placed, and its tracks start at its leading
edge when they are still wider than it. A line is as tall as
its tallest cell (each cell proposed its track's width), lines are `spacing` (8) apart. The grid
takes the proposed size across the minor axis and places its tracks in it by its alignment
(centred by default, so a grid narrower than its frame is centred); cells align in their cell by
the item's alignment, else the grid's (`lazy/grid-alignment`: a `.trailing` grid puts its tracks
at the trailing end and its default cells at the trailing edge of their track; an item's
`.leading` or `.bottomTrailing` overrides that for its track; vertically cells centre in the
line unless the item says otherwise). A section header or footer takes a line of its own across
the whole grid (the proposal's extent, 240 for 196 pt of tracks), its content aligned by the
grid's alignment; the next cell starts a fresh line.

**Laziness.** `_LazyContainer` sets `_lazyContainerAxis` for its content; a `ForEach` under it
inside a scroll view (scroll views and lists reset the key for their content) creates its first
element and stands a `LazyPlaceholderNode` in for each other one: a layout node sized along the
axis by the created elements' average (their layout children summed) and across it by the
proposal, painting nothing. After placing its content the scroll view asks each lazy `ForEach`
to create the elements whose placeholders fall within the visible region grown by one viewport
along each scroll axis, forgets the memoised sizes and places the content again (up to three
rounds, and again after a `scrollTo`). A frame that only scrolled moves the content unless a
placeholder has entered the window, in which case it lays out. `scrollTo` to an element not yet
created (its `ForEach` identity, or the `id(_:)` at the top of its content, read from the view
value without a node) creates it where its placeholder sits. Elements are never released.

**Pinning.** With `pinnedViews`, the container lays out on every scroll frame (`readsGeometry`)
and, after placing the stack, walks the sections among the layout container's content: a
header whose natural position is above the visible start while its section still reaches below
it is placed again at the visible start, but no further than the section's end (or the next
header, which pushes it off); a footer whose natural position is below the visible end while its
section starts above it sits at the visible end, no higher than its header's bottom. Pinned
nodes are painted after everything else by the container (`paintsDeferred`).

## Measured (macOS 26.2, `lazy/stacks`, `lazy/grids`, 2026-09-04)

| Property | Value | Probe |
|---|---|---|
| Lazy stacks fill the cross axis | two `LazyVStack`s in a 320 `HStack(spacing: 20)` with a 37 wide `LazyHStack` are 121.5 each; the `LazyHStack` is 240 tall | `vstack`, `sections`, `hstack` |
| Alignment | leading children at x 0; `.bottom` puts a 30 pt box at y 210 in 240 | `alpha`, `red`, `orange`, `hi` |
| Sections | the header lays out as a plain view above the content (16 + 20 with spacing 0) | `header`, `green` |
| Fixed + flexible columns | 60 / 102 / 80 (capped) in 280 with 8 between, the 258 total centred (x 31) | `cell0…cell5`, `columns` |
| Adaptive columns | `.adaptive(minimum: 50)` with 10 spacing in 240: four 52.5 tracks; rows 24 + 8 apart | `adaptive0…adaptive4` |
| Horizontal grid | two 30 pt rows 8 apart, columns 40 + 6, the grid 132 wide and its 68 content centred in 70 | `hcell0…hcell4`, `rows` |

## Measured (macOS 26.6, `lazy/pinned-*`, `lazy/laziness`, `lazy/grid-*`, 2026-09-19)

Three sections of a 24 pt header, eight 20 pt rows and a 16 pt footer (200 pt each) in a
300 × 200 scroll view; the steps scroll row b3 to the top (offset 284).

| Behaviour | Value | Fixture |
|---|---|---|
| Pinned header | `bH` at y 0 with its natural place at −84; `cH` at its natural 116; the push is measured below (`lazy/pinned-push`) | `lazy/pinned-headers/b3` |
| Pinned footer | `cF` at y 184 (natural 300) while section c starts at 116; `bF` at its natural 100 | `lazy/pinned-footers/b3` |
| Pinned footer of a section entering from below | `bF` at 184 (natural 340) with `bH` at 156, `aF` natural at 140 | `lazy/pinned-footers/b0-bottom` |
| Both | the same positions at once | `lazy/pinned-both/b3` |
| Rows created | 0–9 for a 200 pt viewport at rest; 100–109 after `scrollTo("r100", anchor: .top)`: only the rows in view (ours keeps a viewport ahead, and the rows created earlier) | `lazy/laziness` |
| Grid section header | 240 wide (the grid's proposal) and 24 tall at the top; cells start 4 below; the footer likewise; a `Text` header centres in its line | `lazy/grid-sections` |
| Duplicate ids | cells whose `ForEach` id another section already used are not created by Apple's grid (the fixture uses 10..<14) | `lazy/grid-sections` |
| Grid alignment | `.trailing`: tracks end at the grid's trailing edge (x 44 of 240 for 196 pt), default cells at the trailing edge of their track, a `.leading` item at the leading edge, `.bottomTrailing` at the bottom of a 40 pt line; `.leading`: tracks at 0 | `lazy/grid-alignment` |

### Recaptured on macOS 27.0.1 (SwiftUI 8.0.84, 2026-12-24)

The pictures of every `lazy/` fixture and step are the same as on macOS 26.6 except that the
captures no longer show a scroll indicator, and every frame is the same except in the two
steps that scroll back up: `lazy/pinned-headers/a7` and `lazy/pinned-footers/b0-bottom`. There
SwiftUI 8 draws the rows where SwiftUI 7 did (the content back at the top, or 44 pt down) but
its `GeometryReader` probes still report the frames of the scroll before (`a0` at −260, where
it was 284 pt further down), and the second section's rows report nothing. A longer wait and a
forced display and layout pass change nothing. The positions in the table above for those two
steps are therefore held by the pictures (0.00 % on the CoreGraphics painter), and their
probes are not compared (`ignoredProbes`).

## Measured (macOS 27.0.1, `lazy/grid-tracks`, 2026-12-25)

One line of cells per grid, spacing 8 between tracks; widths in points.

| Columns | In | Tracks | Probe |
|---|---|---|---|
| `.flexible(maximum: 80)`, `.flexible()`, `.fixed(60)` | 280 | 80, 124, 60 | `cappedFirst` |
| `.flexible()`, `.flexible(maximum: 40)` | 280 | 136, 40 (184 centred, x 48) | `cappedLast` |
| `.flexible(maximum: 50)`, `.flexible(maximum: 70)`, `.flexible()` | 280 | 50, 70, 144 | `cascade` |
| `.flexible(minimum: 150)`, `.flexible()` | 200 | 150, 42 | `minFirst` |
| `.flexible()`, `.flexible(minimum: 150)` | 200 | 123, 150 from x −27: the grid is 254 wide (96 + 8 + 150 as measured in 200), centred in its 200 frame, and its tracks are shared again in 254 | `minLast` |
| three with minimums 120, 120 and none | 200 | 120, 120, 10 from x −33 (266 wide) | `minBoth` |
| `.flexible(minimum: 100, maximum: 110)`, `.flexible(maximum: 30)`, `.flexible()` | 280 | 100, 30, 134 | `bounded` |
| three `.flexible()` | 200 | 61.33 each, unrounded | `thirds` |
| `.adaptive(minimum: 50, maximum: 60)` | 280 | four of 60 (264 centred, x 8) | `adaptiveMax` |
| `.adaptive(minimum: 40)`, `.flexible()` | 280 | three of 40, then 136 | `adaptiveMixed` |
| `.fixed(100)`, `.adaptive(minimum: 40, maximum: 45)` with spacing 2 | 280 | 100, then four of 41.5 two apart | `adaptiveFixed` |

What an adaptive item capped by its maximum leaves for a later track, and tracks short of
the width or past it under a leading or trailing grid alignment, are measured in
`lazy/grid-leftovers`, below; the `LazyHGrid` cases in `lazy/hgrid-tracks`.

## Verification (2026-09-04, laziness and pinning 2026-09-19)

Tier A: all eight fixtures exact (the lazy ones report the rows in view as a subset of ours).
Tier B: `grids` 0 % and `stacks` ≤ 0.11 % in Chromium, WebKit and Firefox; the pinned steps
≤ 0.73 % in Chromium; Tier C ≤ 0.73 %. `LazyLayoutTests` cover track resolution (fixed,
flexible clamping, adaptive counts, no proposal), flow order in both axes, and the stacks'
cross-axis filling; `LazyTests` cover rows created a viewport ahead, the scroll reaching
placeholders, `scrollTo` creating a row, pinned header and footer positions and paint order,
and a grid section's lines.

## The push (macOS 27.0.1, `lazy/pinned-push`, `lazy/pinned-push-headers`, 2026-12-25)

Three sections of a 24 pt header, eight 20 pt rows and a 16 pt footer in a 200 pt scroll view,
scrolled downwards in steps; captured twice with identical frames and pixels.

| Case | SwiftUI |
|---|---|
| A pinned footer whose header has just come in (header at 171 to 195) | the footer sits at the header's bottom, 195, past the visible end's 184 |
| The section's footer at 14, headers and footers pinned, or headers alone | the pinned header lies at -10: it stays above its own section's footer, which pushes it off |
| The footer at -4 | the header is gone, the footer still shows; the next header is at 12 and has not reached the top |

Ours let the header sit until the section's end or the next header reached it (at -12 in the
last case, over the footer: 4.00 % of pixels off). The footer's own place is now the limit, and
every picture matches (0.00 %). A header pushed wholly out of view is reported by Apple a
header's length above its own place (-212); that probe is not compared. Not measured: a
section without a footer (ours: the section's end, or the next header), lazy grids, and a
sideways stack.

## Not yet covered

Releasing elements scrolled far away (Apple keeps only the rows in view); hit testing
under a pinned header reaches the rows it covers; `ForEach` elements with several layout
children estimate as their sum; grids inside `ScrollView` with unbounded proposals (flexible
tracks fall back to their minimum); duplicate ids across sections (Apple drops the cells, ours
shows them).

## Measured (macOS 27.0.1, `lazy/hgrid-tracks`, 2026-12-25)

Eleven `LazyHGrid`s of 10 pt wide cells, 120, 100 or 80 pt high, captured twice with identical
frames and pixels. The rows resolve down the height as a `LazyVGrid`'s columns do across the
width, and ours matched every frame without a change:

| Case | Measured |
|---|---|
| `flexible(maximum: 30)`, `flexible()`, `fixed(20)` in 120 | 30, 54, 20: each row offered what is left over the rows still to come |
| `flexible()`, `flexible(maximum: 20)` in 120 | 56 and 20: the tracks are 84 with their spacing and sit centred in the height (from y 18) |
| `flexible(minimum: 50)` twice and `flexible()` in 80 | 50, 50, 10: 126 with spacing, centred over the height (from y -23) |
| `adaptive(minimum: 20, maximum: 25)` in 120 | four rows of 24 |
| `adaptive(minimum: 20)` beside `flexible()` | two rows of 24 and one of 56 |
| `fixed(40)`, then `adaptive(minimum: 20, maximum: 24)` with spacing 2 | 40, then three rows of 22.67 |
| Width | the columns of cells with the grid's spacing: 10, 24 or 38 for one, two or three columns |

Cells fill their row's height whatever the item's alignment, as the cells here have no height
of their own; cells smaller than their row are measured in `lazy/grid-leftovers`, below.


## Measured (macOS 27.0.1, `lazy/grid-leftovers`, 2026-12-25)

Seven `LazyVGrid`s and one `LazyHGrid` in a 320 × 280 `VStack`, captured twice with identical
frames and pixels (41 probes).

| Case | Measured |
|---|---|
| `.adaptive(minimum: 40, maximum: 45)`, `.flexible()` in 280 | three tracks of 40 and one of 136: the adaptive item is offered half, fits three, and the flexible track takes what is left |
| `.adaptive(minimum: 40, maximum: 45)`, `.fixed(60)` in 280 | four tracks of 45 and the 60: 272 with spacing, centred (from x 4) |
| two `.flexible(maximum: 40)` under `alignment: .leading` / `.trailing` | the 88 pt of tracks at the leading / trailing edge of the 280 |
| two `.flexible(minimum: 150)` in 200 under `.leading` / `.trailing` | 308 of tracks centred over the 200 either way (from x -54): the grid's alignment does not move tracks past the width |
| 20 pt cells in `.fixed(80)` tracks aligned `.leading`, `.trailing`, default | at the track's leading edge, its trailing edge, its centre |
| 10 pt cells in a `LazyHGrid`'s `.fixed(30)` rows aligned `.top`, `.bottom`, default | at the row's top, its bottom, its centre |
| The `LazyHGrid` (rows 106 with spacing) as the last child of the `VStack`, 126 left | 126 tall, its rows centred in it: offered an unbounded height it answers with one, so the stack counts it as flexible and gives it what the others leave |

Ours matched every frame but the last: the grid answered an unbounded offer with its tracks'
total, so the stack gave it 106. It now takes an unbounded offer whole, across its tracks.

Not measured: a grid offered an unbounded extent by something other than a stack.
