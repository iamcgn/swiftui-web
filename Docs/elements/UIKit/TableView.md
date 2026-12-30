# UITableView

`Packages/UIKitWeb/Sources/UIKitWebCore/Containers/UITableView.swift` (decision 0014, Phase 4):
`UITableView`, `UITableViewCell`, `UITableViewHeaderFooterView`, the data source and delegate
protocols, `IndexPath.row` / `section` on Foundation's index path (and an empty `NSObject`
stand-in on wasm, where data sources written for UIKit subclass it). Fixtures
`uikit/table/plain`, `subtitle`, `grouped`, `selection` (steps select and deselect), exact in
`UIKitGoldenFrameTests` and within 1.7 % in `UIKitPixelTests`, from the iPhone SE simulator on
iOS 26 (`scripts/gen-goldens-sim.sh uikit --dump uikit/table/` lists UIKit's cell internals).

## API

- `UITableView`: `init(frame:style:)` (`plain`, `grouped`, `insetGrouped`), `dataSource`,
  `delegate` (a `UITableViewDelegate`, which is a scroll view delegate), `rowHeight`,
  `sectionHeaderTopPadding`, `separatorStyle`, `separatorColor`, `separatorInset`,
  `allowsSelection`, `allowsMultipleSelection`, `tableHeaderView`, `tableFooterView`,
  `register(_:forCellReuseIdentifier:)`, `dequeueReusableCell(withIdentifier:)` (and the
  `for:` form), `reloadData` (and the row and section reload, insert and delete calls, which
  reload), `beginUpdates` / `endUpdates` / `performBatchUpdates`, `visibleCells`,
  `indexPathsForVisibleRows`, `cellForRow(at:)`, `indexPath(for:)`, `rectForRow(at:)`,
  `indexPathForRow(at:)`, `numberOfSections`, `numberOfRows(inSection:)`,
  `indexPathForSelectedRow(s)`, `selectRow(at:animated:scrollPosition:)`, `deselectRow`,
  `scrollToRow`. A tap selects a row through `willSelectRowAt` / `didSelectRowAt`.
- `UITableViewDataSource`: `numberOfSections`, `numberOfRowsInSection`, `cellForRowAt`,
  `titleForHeaderInSection`, `titleForFooterInSection` (editing calls accepted).
  `UITableViewDelegate`: `heightForRowAt`, header and footer heights and views,
  `willSelectRowAt`, `didSelectRowAt`, `didDeselectRowAt`, `willDisplay`.
- `UITableViewCell`: `init(style:reuseIdentifier:)` (`default`, `subtitle`, `value1`, `value2`
  as value1), `textLabel`, `detailTextLabel`, `imageView`, `contentView`, `accessoryType`
  (disclosure indicator, checkmark, detail buttons drawn as their glyphs), `accessoryView`,
  `selectionStyle`, `isSelected` / `setSelected`, `isHighlighted`, `prepareForReuse`.
  `UITableViewHeaderFooterView`: `textLabel`, `contentView`.

## Measured (iOS 26, iPhone SE simulator)

- Plain rows with a 17 pt title are 56 tall; the title label spans the row (16 in, the text
  centred). Subtitle rows are 73 tall: the title 24.5 tall at 11, the 15 pt detail 21 tall at
  38.5. Value1 rows are 56 tall with the title at (16, 16) and the detail right-aligned 16 from
  the row's right edge, or 8 before an accessory.
- Separators are 1 pt at the row's bottom, from 16 in to 16 before the right edge in the plain
  style (`(0, 0, 0, 25/255)`: (232, 232, 232) over white); an inset grouped section's last row
  has none, and a row with an accessory stops the line where the accessory starts.
- Accessories: the disclosure chevron 10.5 × 14, centred vertically, 16 from the right (the
  content view ends where it starts); the checkmark 19 × 18, 18.5 from the right.
- A plain section header is 28 tall with a 17 pt semibold title 16 in and 2 down, and the first
  header sits under 22 pt of padding (`sectionHeaderTopPadding`); rows without a header start
  at 0.
- Inset grouped: the ground is (242, 242, 247); cards 16 in (288 wide in 320) with 26 pt corners
  on a section's first and last rows; the first header is 55.5 tall (title 17 pt semibold at
  (32, 27)), later headers 38 (title at 9.5); a footer is a 13 pt secondary label 4.5 down,
  21 tall for one line (30 in all). Ours paints the cards since 2026-12-29 (below, "Faults the
  pixel tier could not see"); until then the rows stood on the grey ground.
- Selection fills the row with `systemGray4` (209, 209, 214).

## Recycling

Rows whose height is known without their cell (the delegate's `heightForRowAt`, `rowHeight`,
or `estimatedRowHeight`) are laid out as frames alone; cells exist for the rows in view plus
half a viewport above and below, are returned to the reuse pool as they scroll out
(`dequeueReusableCell` hands them back), and `cellForRowAt` runs as rows appear
(`TableRecyclingTests`: a thousand 44 pt rows in a 400 pt table cost fewer than 30 cells).
Rows with automatic heights and no estimate still build every cell (their height needs it).

## Self-sizing rows (2026-09-11, `uikit/table/selfsizing`)

With `rowHeight` automatic and an `estimatedRowHeight`, a row is laid out at the estimate until
its cell appears; the cell then measures itself for the row's width and, when the height
differs, the table lays every row out again keeping the cells it has made (the estimate is
never trusted twice: measured heights stay until `reloadData`). A cell's automatic height is,
in order: its content configuration's fit (at least 56); constrained content's fitting size for
the row width required (`systemLayoutSizeFitting` with the width at the required priority, as
UIKit sizes cells: a 15 pt label 12 above and below gives 61 for two lines, 79 for three, 56.5
for two 13 pt lines); a default cell's wrapping `textLabel` plus 13.75 above and below (the
labels use the body and subheadline text styles as UIKit's do, so the lines are 26 apart: three
lines are 76.5 tall in a 104 pt row, one line stays at the 56 minimum); else the style's 56 or
73. An inset-grouped row on the iOS 27 metrics measures at the row's width less the card's 4 pt
margin on each side, the width it lays its content out in. Measured on the simulator; frames
exact, pixels within the text-heavy tolerance. See the
wrapping-label rules in `Docs/elements/UIKit/AutoLayout.md`.

## Section index (2026-09-11, `uikit/table/indexed`)

`Containers/SectionIndex.swift`. The data source's `sectionIndexTitles(for:)` and
`tableView(_:sectionForSectionIndexTitle:at:)`, the table's `sectionIndexColor`,
`sectionIndexBackgroundColor`, `sectionIndexTrackingBackgroundColor` (stored) and
`sectionIndexMinimumDisplayRowCount`. Measured: the strip is 15 wide at the right edge over
the rows, riding the visible bounds; its titles are 11 pt semibold in the tint, one column
centred vertically with the cap tops 14 apart; rows beside it end their content 15 early and
their titles 8 before the content's edge (a 281 wide label in a 320 row). A touch on a title
scrolls its section's header to the top, and dragging along the strip follows. Cells are now
made only for the rows in the bounds (UIKit makes none ahead; the fixture's probes showed the
half-viewport prefetch) while the ones half a viewport away are still kept. Pixels 0.9 % off
the simulator. Open: the tracking background while touched, the haptic, right-to-left layouts.

## Batch updates (2026-09-11)

`Containers/BatchUpdates.swift`. `insertRows` / `deleteRows` / `reloadRows` / `moveRow`,
`insertSections` / `deleteSections` / `reloadSections` / `moveSection`, `beginUpdates` /
`endUpdates` and `performBatchUpdates(_:completion:)` record an update (deletes and reloads
name old index paths, inserts new ones, as UIKit's batch semantics have it; a call outside a
batch is its own update). Committing it maps every surviving row to its new place: the rows a
section keeps take the new indices its inserts and moved-in rows leave free, in order. The
table then lays out for the new data keeping the surviving rows' cells, which slide from their
old frames to the new ones over 0.3 s, while deleted rows' cells fade out on top and inserted
rows' cells fade in; reloaded rows get a fresh cell at once. The completion runs when the
animation ends. A table off screen or before its first layout just reloads (`RowAnimation` is
accepted; every animation is the fade and slide). `BatchUpdateTests` drive the scene's clock
through an update.

## Editing and swipe actions (2026-09-11, `uikit/table/editing`)

`Containers/SwipeActions.swift`. `isEditing` / `setEditing(_:animated:)` (animated over 0.3 s),
`allowsSelectionDuringEditing`; the data source's `canEditRowAt` (true by default, as UIKit),
`canMoveRowAt`, `moveRowAt`, `commit editingStyle`; the delegate's `editingStyleForRowAt`
(delete by default), `titleForDeleteConfirmationButtonForRowAt`, `shouldIndentWhileEditingRowAt`,
`trailingSwipeActionsConfigurationForRowAt` / `leadingSwipeActionsConfigurationForRowAt`,
`willBeginEditingRowAt` / `didEndEditingRowAt`; the cell's `editingStyle`, `showsReorderControl`,
`setEditing`, `isEditing`; `UISwipeActionsConfiguration` (`performsFirstActionWithFullSwipe`)
and `UIContextualAction` (style, title, `backgroundColor`, handler with its completion).

Measured in editing mode: an editable row's content view starts 40 in (the accessory hidden)
behind a 22 pt circle centred at (28, 22), red with a white minus for a delete row, green with
a plus for an insert row; a movable row with `showsReorderControl` ends its content 43 from the
right behind a 27 pt grip of three grey lines, and its title ends 8 before the content's edge
(as it does before an accessory) rather than 16; a row that cannot be edited stays put. Swipes:
a horizontal pan on a row with actions on that side (a plain editable row offers "Delete")
slides the row sideways and reveals the buttons behind it (rubber-banding past their width; their
look is below); the row settles open past
half the buttons' width or on a flick, else closed; a swipe past the row's midpoint performs
the first action when the configuration allows; a tap on a button runs its handler and closes
the row; a tap elsewhere closes it; vertical pans scroll. The delete control reveals the Delete
button, the insert control commits an insert. `EditingTests` drive the scene's pointer through
all of it. Reordering: a pan that starts on a movable row's grip lifts the row (it follows
the finger within its section, above the others), the rows whose middles it crosses make way
over 0.2 s, and on release the data source's `moveRowAt` runs and the rows settle into the new
order through the batch-update path. Not measured: the lifted row's shadow (none is drawn).

The opened row on iOS 27.2 (2026-12-29: a real `UITableViewController` on an iPhone SE simulator,
swiped by synthesized touches; plain, grouped and inset grouped, rows of 44, 80 and 100 pt, 18
rows captured twice, pixel for pixel the same): the pills of a SwiftUI `List`
(`Docs/elements/List.md`, Swipe actions) with these differences:

- The strip is half a point short of the row at each end, so a pill in a 44 pt row is 35 high.
- An image is drawn as given: a symbol keeps its outline, a bitmap its colours and its size,
  clipped to the pill. Beside a title a symbol is drawn at 13 pt instead of 18.
- The row's own separator slides with the grey slab, which is clipped to the card.
- A `.normal` action without a colour of its own is `systemGray3`.

`EditingTests` holds the pills of 11 of the rows. In a one-off comparison (not a test in the
repository) our native renders of the 11 rows without bitmaps were within 0.15 % of the pixels of
Apple's screenshots. A symbol's box is ours (21 for the flag, Apple's 20.5), so pills that share a
width can be half a point wider. Not measured: the pills while the finger is down or in a full
swipe, the easing, the leading side, right to left, the accessory in a swiped row, iOS 26 (it gets
the same look: an assumption).

Open: the grouped (non-inset) style's exact geometry. (Content configurations, the section
index, `UICollectionView` and the dark appearance landed: the sections below and
`Docs/elements/UIKit/CollectionView.md`, `Dark.md`.)

## Content configurations (2026-09-11)

`Containers/ContentConfiguration.swift`. `UITableViewCell.contentConfiguration` and
`UICollectionViewCell.contentConfiguration` (`UIContentConfiguration`, `UIContentView`,
`UIViewConfigurationState`, `UICellConfigurationState`) make a content view that fills the cell's
content view and sizes automatic rows; `backgroundConfiguration` applies its colour.
`UIListContentConfiguration` (`cell()`, `subtitleCell()`, `valueCell()`, the header and footer
variants; `text`, `secondaryText`, `image`, `textProperties`, `secondaryTextProperties`,
`directionalLayoutMargins`, `imageToTextPadding`) draws a `UIListContentView`; a configuration
made by a table cell's `defaultContentConfiguration()` carries the table's metrics, measured on
`uikit/table/configured` (2026-09-11): the body text 16.5 down in a 57 pt row; a subtitle
cell's text 15.5 down with the subheadline secondary text right under it in a 76.5 pt row; a
value cell's secondary text (body, secondary colour) ending 8 before the content's edge, both
labels 16.5 down; a symbol image in a 28 × 27 slot 14 in with the text starting 56 in and the
separator following it. Frames exact, pixels 1.2 %. A configuration made through the static
constructors keeps UIKit's documented margins (11 / 20) and centres its text; the collection
list cell's metrics are in `Docs/elements/UIKit/CollectionView.md`. `UIHostingConfiguration`
(SwiftUIWebUIKit) hosts SwiftUI the same way (`Docs/elements/Representable.md`). Open: catalog
images in list content (sized as the image), `imageProperties` (tint, corner radius, symbol
configuration), grouped tables' content cells (the same metrics assumed).

Configuration state (2026-09-18, `ios/representable/hostingstate`, `ConfigurationStateTests`):
`UITableViewCell` and `UICollectionViewCell` carry `configurationState`
(`UICellConfigurationState`: selected, highlighted, editing, expanded for outline parents, the
traits), `configurationUpdateHandler`, `automaticallyUpdatesContentConfiguration`,
`setNeedsUpdateConfiguration()` and `updateConfiguration(using:)`, which applies the content
configuration's `updated(for:)` and then the handler. An update runs before the cell's first
layout or sizing, after `prepareForReuse`, and whenever the selection, highlight or editing
state changes. A content view that `supports` a new configuration takes it through its
`configuration` setter instead of being remade. A hosted content view's fit (SwiftUIWebUIKit's
`UIHostingConfiguration`, `_HostedCellContentView`) gets the table's separator point added to
the row; a list content view's fit already carries it.

## Pinned headers (2026-09-11, `uikit/table/pinned`)

A plain-style section header sticks to the top of the visible bounds while its section scrolls
under it and is pushed up as its section's last row leaves (its bottom never passes the
section's end: at offset 260 the first header sits at -14 with its rows ending at 14, the
second header at 36); `headerView(forSection:)` / `footerView(forSection:)` return the views on
show. Grouped styles do not pin. Every titled plain header, not only the first, sits 22 below
what precedes it (the second section's header at 296 after rows ending at 274). A pinned header
on iOS 27 covers the rows with the ground, one header tall, ending in a hairline (230 grey on
white, half a point at 27.5). The strip stays at the visible top while the next header pushes
the first one out, and the title fades with the part of it still inside (`PinnedHeaderStrip`,
shared with the collection list). iOS 26 blurred the rows under a scrim there. Pixels: 0.3 % at
rest, 0.4 % scrolled and pushed. Not measured: the next header while it crosses the strip, and
the dark strip (drawn in the separator colour).

## The rest (2026-10-12, `uikit/table/rest`, `uikit/table/rtl`, Phase 9 item 39)

Measured on the iOS 27 simulator with the view-tree dump. The grouped (non-inset) style: the
first titled header 55.5 tall, later headers 38, footers 30, the 17 pt semibold header text
already in place from the inset style, so the "exact geometry" that was open was the two
header heights. `UIListContentConfiguration.imageProperties`: `tintColor`, `cornerRadius`
(clipped, `masksToBounds`), `maximumSize`, `reservedLayoutSize` and
`preferredSymbolConfiguration`. A symbol image takes the 28 × 27 slot at x 14 with the text at
56; an image capped by `maximumSize` is scaled into it and centred in the same slot; a reserved
layout size makes the slot that wide at the leading margin (16) with the image centred in it and
the text after it (width 60 → text at 92). The sidebar presets (`sidebarCell`,
`sidebarSubtitleCell`, `sidebarHeader`, `accompaniedSidebar…`) use margins 14.5 / 15 / 14 / 16,
image-to-text padding 9 and the 15 pt image column: a sidebar row is 53 tall in a table, not
57, and skips the fixed-height fit. `RowAnimation` kinds: `.left`/`.right` slide in from and out
to the off side, `.top`/`.bottom` a row's height away, `.middle` grows from or shrinks to a
zero-height line at the row's midline, `.none` lands at once; fades and `.automatic` fade,
slides do not (`BatchUpdateTests.rowAnimationKinds`). Right-to-left (`semanticContentAttribute =
.forceRightToLeft`, inherited down the tree by `effectiveUserInterfaceLayoutDirection`): the
content view and accessory swap sides, labels right-align, the image and the chevron mirror,
separator insets swap, header and footer labels mirror; the measured RTL label insets are
irregular (42.5 / 56 on the dump) so the mirrored layout is an approximation (Tier C 0.74 %).
Pixels for `rest`: frames exact, 2.00 % (the symbol glyphs). Plain-style headers are in the
secondary label colour, as iOS 27 draws them.

Open: the lifted row's shadow, the tracking background while
touched, catalog images in list content (the UIKit harness has no asset catalog).

## iOS 27.2 (simulator 24B8117, 2026-12-25)

Captured twice with identical frames and pixels, with the harness window attached to the app's
scene (see below).

| Fixture | iOS 27.2 against the previous golden |
|---|---|
| `plain`, `subtitle`, `configured`, `editing`, `indexed`, `selection`, `selfsizing` | frames identical, pixels identical (0.00 to 0.01 %): moved as they are |
| `rest` (non-inset grouped) | identical to its iOS 27.0 golden |
| `grouped` (inset grouped) | frames identical; inside the card everything sits 4 pt further in on both sides: header and footer text start at x 36 (was 32), row text at 36, the detail text and chevron end 20 before the card's edge (was 16), and the separator runs from 36.5 to 20 before the edge. `UITableView.cardMargin` is that 4 pt, read when the table is made; fixtures on the iOS 26 baseline keep 16. Ours against it: 0.82 % of pixels (2.47 % without the margin) |
| `rtl` | recaptured: its first iOS 27.2 golden was taken outside a scene |
| `pinned` | moved 2026-12-29, 3.6 % from the previous golden with identical frames: iOS 27 draws the header's strip with a hard edge (above). A second simulator draws the same. The first capture after a simulator starts is slightly off and is not used |

**Faults the pixel tier could not see** (2026-12-29, iOS 27.2, `UITableView`s of 44, 80 and 100 pt
rows on an iPhone SE simulator). Grouped rows painted no card: white on (242, 242, 247), and
(28, 28, 30) on black, differ by less than the tier's threshold of 32. `EditingTests` holds the card
now. A separator in a grouped section ran to the row's end instead of 16 before it, a list content's
text was not centred in a row of a fixed height, a plain grouped section had no line across at its
ends, and a one-line footer stood 2.5 pt high in its 21 pt. `uikit/table/grouped` 0.82 to 0.56 %,
`uikit/table/rest` 2.00 to 1.55 %, `uikit/dark/table` 1.18 to 0.86 %, no other picture changed.

**The harness and the scene.** `UIKitGoldenGen` used to put its window outside any scene. On
iOS 26.0 and 27.0 that changes nothing. On iOS 27.2 such a window loses its layout margins: an
inset grouped table draws edge to edge without cards, grouped headers start at x 0 and row
content 8 pt further left. With the window attached to the app's connected scene the same
simulator draws the tables as iOS 26 did, which is what an app's windows get. Phone-sized
fixtures are attached now; the wide iPad split fixtures are not, because inside the scene a
split view follows the scene's size and `uikit/split/triple` differed between two captures.

Not measured on iOS 27.2: the editing and reordering controls inside a card.

