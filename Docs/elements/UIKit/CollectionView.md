# UICollectionView and UICollectionViewFlowLayout

`Packages/UIKitWeb/Sources/UIKitWebCore/Containers/UICollectionView.swift` (decision 0014,
Phase 4): `UICollectionView`, `UICollectionViewCell`, `UICollectionReusableView`,
`UICollectionViewLayout`, `UICollectionViewLayoutAttributes`, `UICollectionViewFlowLayout`, the
data source, delegate and flow layout delegate protocols, `IndexPath.item`. Fixtures
`uikit/collection/grid`, `horizontal`, `sized`, exact in `UIKitGoldenFrameTests` and within
0.2 % in `UIKitPixelTests`, from the iPhone SE simulator on iOS 26.

## API

- `UICollectionView`: `init(frame:collectionViewLayout:)`, `collectionViewLayout`,
  `dataSource`, `delegate`, `register(_:forCellWithReuseIdentifier:)`,
  `dequeueReusableCell(withReuseIdentifier:for:)`, `reloadData` (and the item and section
  reload, insert and delete calls, which reload), `performBatchUpdates`, `visibleCells`,
  `indexPathsForVisibleItems`, `cellForItem(at:)`, `indexPath(for:)`, `indexPathForItem(at:)`,
  `layoutAttributesForItem(at:)`, `numberOfSections`, `numberOfItems(inSection:)`,
  `allowsSelection`, `allowsMultipleSelection`, `indexPathsForSelectedItems`,
  `selectItem(at:animated:scrollPosition:)`, `deselectItem`, `scrollToItem`. A tap selects an
  item through `shouldSelectItemAt` / `didSelectItemAt`.
- `UICollectionViewFlowLayout`: `itemSize`, `minimumLineSpacing`, `minimumInteritemSpacing`,
  `scrollDirection`, `sectionInset` (`estimatedItemSize`, header and footer sizes accepted).
  `UICollectionViewDelegateFlowLayout`: `sizeForItemAt`, `insetForSectionAt`,
  `minimumLineSpacingForSectionAt`, `minimumInteritemSpacingForSectionAt`.
- `UICollectionViewLayout`: `prepare`, `collectionViewContentSize`,
  `layoutAttributesForElements(in:)`, `layoutAttributesForItem(at:)`, `invalidateLayout`; a
  custom layout subclass places items itself.
- `UICollectionViewCell`: `contentView`, `backgroundView`, `isSelected`, `isHighlighted`,
  `prepareForReuse`; `UICollectionReusableView.apply(_:)`.

## Measured (iOS 26, iPhone SE simulator)

- Lines fill greedily along the cross axis with the minimum interitem spacing; a line whose next
  item does not fit is full, and its items spread evenly over the free space (`sized`: 60 and
  100 wide in 300 sit at 10 and 210). A section's last line keeps the minimum spacing when the
  items differ in size (`sized`: 140, 60, 60 at 10, 160, 230).
- Items of one size sit on the grid a full line makes, however many there are: three 90 pt
  items in 288 leave gaps of 9, and the two items of the second section sit at 16 and 115 too
  (`grid`); a single item in a line sits at the leading inset.
- Lines follow each other at the minimum line spacing (60 pt items 8 apart: 16, 84, 152);
  sections add their bottom and top insets (the second section starts at 244).
- Horizontal flow lays columns along the width (120 pt items 12 apart at 20, 152, 284) inside
  the insets.
- Cells exist only for items whose frames meet the bounds (the fourth 120 pt item of a
  320 pt horizontal collection has none until it scrolls in); the reuse pool hands them back.

Open: item animations, drag reordering. (Supplementary and decoration views, compositional
layouts, list cells, content configurations and self-sizing cells landed in the sections below.)

## Supplementary views (2026-09-11, `uikit/collection/headers`)

`register(_:forSupplementaryViewOfKind:withReuseIdentifier:)`,
`dequeueReusableSupplementaryView(ofKind:withReuseIdentifier:for:)`,
`supplementaryView(forElementKind:at:)`, the data source's
`viewForSupplementaryElementOfKind`, the flow layout's `headerReferenceSize` /
`footerReferenceSize` and the delegate's `referenceSizeForHeaderInSection` / `Footer`. A header
spans the cross axis before its section's inset and a footer follows the inset, each the
reference size's extent along the scroll direction (none when zero); views for the ones in
view are made and pooled like cells. `UICollectionReusableView` has no `init?(coder:)` (wasm
has no `NSCoder`), so fixture subclasses add their subviews on first layout.

## Self-sizing cells (2026-09-11, `uikit/collection/selfsizing`)

With `estimatedItemSize` set (`UICollectionViewFlowLayout.automaticSize` or an estimate) the flow
layout asks each item's cell for `preferredLayoutAttributesFitting(_:)`: by default the
`contentView`'s compressed fitting size from its constraints (a 15 pt label 12 in and 8 down
gives 59 × 34 for "Swift"), and the cell returns to the reuse pool. The delegate's
`sizeForItemAt` still wins. The sized items then follow the flow rules: full lines spread
their free space (49.5 and 49 pt gaps in the fixture's first line), a short last line keeps the
minimum spacing. Cells built for measurement add their subviews on first configure, as
`TagCell` does, so both UIKits see the same constraints.

## Diffable data sources and registrations (2026-09-11)

`Containers/DiffableDataSource.swift`. `NSDiffableDataSourceSnapshot` (sections and items:
append, insert before / after, delete, move, reload, reconfigure, lookups),
`UICollectionViewDiffableDataSource` (`init(collectionView:cellProvider:)`, `apply(_:animatingDifferences:completion:)`,
`applySnapshotUsingReloadData`, `snapshot()`, `itemIdentifier(for:)`, `indexPath(for:)`,
`sectionIdentifier(for:)`, `supplementaryViewProvider`), `UITableViewDiffableDataSource` (the
same over a table, `defaultRowAnimation` stored, `titleForHeaderInSection` overridable),
`UICollectionView.CellRegistration` / `SupplementaryRegistration` with
`dequeueConfiguredReusableCell(using:for:item:)` / `dequeueConfiguredReusableSupplementary(using:for:)`.
Applying a snapshot with `animatingDifferences` (2026-09-11) keeps the cells of the items both
snapshots hold and slides them to their new places over 0.3 s while removed items' cells fade
out and added items' cells fade in; reloaded, reconfigured and reloaded-section items get fresh
cells at once, and the completion runs when the animation ends. Without animation, or before the
view's first layout, the view reloads to match and the completion runs on the next frame. The
same animation serves `performBatchUpdates` with `insertItems` / `deleteItems` / `reloadItems` /
`moveItem` and the section calls (`Containers/BatchUpdates.swift`; the mapping rules are in
`Docs/elements/UIKit/TableView.md`). Open: the diffable data source's per-item move detection
when an item also changes section, `UICollectionViewLayout` animation hooks
(`initialLayoutAttributesForAppearingItem` and friends).

## Compositional layouts (2026-09-11, `uikit/collection/compositional`)

`Containers/CompositionalLayout.swift`. `UICollectionViewCompositionalLayout(section:)` /
`(sectionProvider:)` with `UICollectionViewCompositionalLayoutConfiguration` (`scrollDirection`,
`interSectionSpacing`), `NSCollectionLayoutSection` (`contentInsets`, `interGroupSpacing`,
`boundarySupplementaryItems`; `orthogonalScrollingBehavior` stored), `NSCollectionLayoutGroup`
(`horizontal` / `vertical` with `subitems` repeating to fill the group, or `repeatingSubitem:count:`,
nested groups, `interItemSpacing`, `contentInsets`), `NSCollectionLayoutItem` (`contentInsets`),
`NSCollectionLayoutSize` and `NSCollectionLayoutDimension` (`fractionalWidth`, `fractionalHeight`,
`absolute`, `estimated` taken as given), `NSCollectionLayoutSpacing` (`fixed`, `flexible`),
`NSCollectionLayoutBoundarySupplementaryItem` (top and bottom alignments), the environment's
`container.contentSize`. Measured: a group's subitems fill its axis by their own sizes, then a
fixed inter-item spacing comes out of the fractional items' share, on the pixel grid (three
1/3-width items 8 apart in 288 are 90.5 wide at 16, 114.5 and 213); rows follow one another
`interGroupSpacing` apart; a section's top boundary item spans its container above the
content insets. Pixels 0.4 % off the simulator. Open: estimated (self-sizing) dimensions, item
supplementary items.

## Lists (2026-09-11, `uikit/collection/list`)

`Containers/ListLayout.swift`. `UICollectionViewCompositionalLayout.list(using:)` with
`UICollectionLayoutListConfiguration` (`appearance` plain / grouped / insetGrouped / sidebar,
`showsSeparators`, `backgroundColor`, `headerMode` and `footerMode` stored, `headerTopPadding`)
and `UICollectionViewListCell` (`defaultContentConfiguration()` on the list's metrics,
`accessories` of `UICellAccessory`: disclosure indicator, checkmark, detail, label, and the
editing ones stored; `indentationLevel`). Measured (inset grouped): the collection's background
is the grouped ground (242, 242, 247), cards 16 in with 26 pt corners on a section's first and last rows, 35
above each section; a row with body text alone is 56 tall (the 24.5 pt label 16 down), one with
a subheadline secondary text 79.5 (labels at 15 and 43.5); on iOS 27 a card's content
keeps 20 from both its edges (16 on iOS 26), as a table's does: the text, headers and footers,
the disclosure (the 10.5 × 14 chevron), the checkmark (19 × 18, 22.5 in) and the 1 pt separator
between rows. An app's own margins stay as set. Pixels 0.5 % off the simulator. Open: swipe actions, `UIListContentConfiguration` in table cells on these metrics.

## Plain lists (2026-09-11, `uikit/collection/plainlist`)

The plain appearance: full-width 56 pt rows on the system background with separators 16 in
from both edges under every row, the last of a section included; a supplementary header sits
22 below what precedes it (the first at 22), 44.5 tall with the same headline content as a
grouped one, and pins to the visible top while its section scrolls under it until the next
section's header pushes it away (the pinned header paints the ground under itself down to a
hairline, as the plain table's does: TableView.md, "Pinned headers"; the faint blur of a row's
text that iOS 27 lets through there is not drawn). Rows are measured
only as they appear: a row out of view is laid out at the estimate (56; headers 44.5, footers
35) and, when its cell appears with another height, the layout runs again with the measured
value (the fixture's rows below the fold have no cells, as on the simulator; a data source's
cell provider runs only for rows in view). Frames exact with a scroll step, pixels 1.9 % off
the simulator at worst. Header padding and plain footers (`uikit/collection/listpadding`,
`plainfooters`): with supplementary headers `headerTopPadding` adds above every grouped header
(8 puts the first at 8 and the next 8 under the footer before it; the default is 0, the header
replacing the 35 pt gap); a plain footer is the grouped one (35 tall, the footnote 8 down) right
under its rows, the next header 22 below it, and a plain section's last row drops its separator
when a footer follows. The simulator lays the last section's plain footer 21 into its row (a
self-sizing artefact at the list's end) which is not copied, so that footer goes unprobed.
Open: the sidebar appearances, `UIListContentConfiguration.plainHeader()` (the grouped header
for now).

## List headers and footers (2026-09-11, `uikit/collection/listheaders`)

`headerMode` and `footerMode` of `.supplementary` on the list configuration ask the data source
for a header and footer view per section (`elementKindSectionHeader` / `elementKindSectionFooter`,
`UICollectionViewListCell` registered for the kind), each sized through its preferred layout
attributes like a row but without the 44 pt floor, and a list cell dequeued for a supplementary
kind answers `defaultContentConfiguration()` with `UIListContentConfiguration.groupedHeader()` or
`groupedFooter()` (the plain variants are the same) and draws no card. Measured (inset grouped):
the header replaces the 35 pt gap above its section, 44.5 tall with the headline label 20 in, in
the secondary label colour, and 10 down; the rows follow at once; the footer is 35 tall with the footnote label in the secondary
colour 20 in and 8 down, laid out 21 tall although the label fits in 19; the next section's
header sits right under the footer. Pixels 0.5 % off the simulator. Open: `headerTopPadding`
with supplementary headers, plain appearance headers.

## First-item headers (2026-09-11, `uikit/collection/firstitem`)

`headerMode == .firstItemInSection` makes each section's first cell its header: the collection
view marks a list cell dequeued for item 0 so its `defaultContentConfiguration()` is the grouped
header, it draws no card and has no 44 pt floor, and the card starts at item 1. Measured: the
header is 44.5 tall at the section's top (no gap above the first section), the rows follow at
once, and 17.5 separates a section's last row from the next header. Pixels 1.2 % off the
simulator.

## Outlines (2026-09-11, `uikit/collection/outline`)

`NSDiffableDataSourceSectionSnapshot` (`append(_:to:)`, `insert(_:before:/after:)`, `delete`,
`deleteAll`, `expand` / `collapse`, `isExpanded`, `isVisible`, `contains`, `level(of:)`,
`parent(of:)`, `index(of:)`, `items`, `rootItems`, `visibleItems`, `snapshot(of:includingParent:)`)
and `UICollectionViewDiffableDataSource.apply(_:to:animatingDifferences:completion:)` /
`snapshot(for:)` / `sectionSnapshotHandlers` (should / will expand and collapse,
`snapshotForExpandingParent`). Applying an outline to a section shows its visible items
(children only under expanded parents) through the animated diff; the data source sets each
list cell's `indentationLevel` from the item's level and its disclosure open or closed; a tap
on a cell with `.outlineDisclosure()` expands or collapses the item instead of selecting it.
Measured (inset grouped): a child's content view starts 10 in for one level (the label with
it) and its separator with its content (42 in the card rather than 32); rows stay 56 in the
card, and an expanded parent's chevron points down. The fixture's steps collapse and expand
parents; only the roots are probed since a removed child's cell keeps reporting a stale
frame. Pixels 0.8 % off the simulator. Open: the sidebar appearance's outline (its header-style
parents), `UICellAccessory.OutlineDisclosureOptions` (`style`, `isHidden`), reordering
outline items, per-item expansion animation (the rows fade and slide as any batch update).

## Orthogonal scrolling (2026-09-11, `uikit/collection/orthogonal`)

A section with `orthogonalScrollingBehavior` other than `none` lays its groups out sideways in a
scroll view of its own, inset by the section's content insets (a 288 × 100 scroll view at
(16, 16) for 200 × 100 groups 12 apart), its content as wide as the groups and the trailing
inset; the items' layout attributes stay in the collection's coordinates (the third group at
x 440), and only the cells inside the scroll view's visible width exist, as UIKit makes them.
Horizontal drags on the section scroll it (the paging behaviours snap to pages); vertical ones
scroll the list: a scroll view leaves pans mostly along an axis it cannot scroll to the
enclosing one. Pixels 1.3 % off the simulator. Open: `groupPagingCentered` centring,
`visibleItemsInvalidationHandler`.

## Decoration items (2026-09-11, `uikit/collection/decoration`)

`NSCollectionLayoutDecorationItem.background(elementKind:)` (`contentInsets`, `zIndex`) in a
section's `decorationItems`, the view class registered on the layout with
`register(_:forDecorationViewOfKind:)`; the collection view makes the view itself (no data
source call), applies the attributes (`indexPath.section` says which section) and hosts it
behind the cells. Measured: a background spans its section from where the section starts to
where it ends, boundary items and content insets included (128 tall for two 44 pt rows 8 apart
in 16 pt insets), and its own content insets shrink it (8 sideways gives 304 wide at 8). Pixels
0.1 % off the simulator. Open: decorations in orthogonal sections.

Any layout's decorations (2026-12-26): a flow layout subclass (or any custom layout) that
registers a decoration class, or a nib, with `register(_:forDecorationViewOfKind:)` and returns
decoration attributes from `layoutAttributesForElements(in:)` gets those views at the attributes'
frames. A zIndex of 0 or less puts the view behind the cells; a higher one puts it in front;
either way higher values are nearer the front (ties in the layout's order), a decoration whose
zIndex changes moves with it, and the dragged item's cell stays on top. A decoration the layout
stops returning is removed.

## Pinned headers (2026-09-11, `uikit/collection/pinned`)

A top boundary item with `pinToVisibleBounds` holds at the visible top (the content offset plus
the adjusted top inset) while its section scrolls under it, until the next section's start
pushes it away; the collection view re-applies a pinned header's attributes on every layout and
keeps it above the cells. Measured on two scroll steps: at offset 100 the first header sits at 0
in the view and the second at its natural 334 (234 in view); at 320 the second header is pinned
at 14 and the first, pushed to 304, shows at -16 over the last row, faded to the part of it
still in view (14 of 30 pt: the row's teal reads 113, 217, 226 through it). iOS 26 drew a pushed
header beneath the content. No strip or hairline is drawn for an app's own header view. Pixels
0.5 % off the simulator at worst. Not measured: pushed headers in a horizontal layout (the same
rule is used).

## The rest (2026-10-12, `uikit/collection/rest`, `paging`, `sidebar`, `sidebarplain`, Phase 9 item 40)

Measured on the iOS 27 simulator with the view-tree dump. Estimated dimensions: an item of
`.estimated` height is measured through its cell's `preferredLayoutAttributesFitting` at the
layout's width (the content view's fitting size with the width required), a horizontal group
of estimated height grows to its tallest item and a vertical one to the sum; the heights stay
until the layout is invalidated (a 15 pt note cell is 34 for one line, 70 for three: the fit
plus the 16 of margins — a collection cell's wrapped label takes its fit, where a table cell's
takes a point more). Item supplementary items (`NSCollectionLayoutSupplementaryItem` with
`NSCollectionLayoutAnchor` edges and absolute or fractional offsets, an optional item anchor):
the container anchor names the point on the item, the item anchor the point of the badge that
lands there (the same edges when nil, so the badge sits inside the corner), fractional offsets
in the badge's own size: a 20 pt badge at `[.top, .trailing]` offset (0.3, −0.3) on a 90 pt
item at 16 sits at (92, 142) for the item at y 148; badges ride above the cells (z-index 1) and
in an orthogonal section's scroll view. Pinned footers: a bottom boundary item with
`pinToVisibleBounds` holds at the visible bottom (the offset plus the height less the bottom
inset) from its section's start until its natural place scrolls in (370 in a 400 pt view, 410
at offset 40, 558 at the end). `groupPagingCentered`: the carousel starts with its first group
centred (a 240 pt group in 320: the scroll view's offset −40, through 40 pt side insets) and a
released drag settles at the nearest group centre (`groupPaging` and
`continuousGroupLeadingBoundary` at the nearest group's leading edge; `paging` keeps the page
width). `visibleItemsInvalidationHandler`: called before each layout of a section with copies
of its elements in view (`NSCollectionLayoutVisibleItem`: the attributes), the section's own
offset and frames in its scroll view's content for an orthogonal section (the collection's
otherwise) and the layout environment; the cells take the changed transform, alpha, z-index and
centre (the carousel's off-centre groups scaled to 0.85: 204 × 102 at x 270). A decoration in
an orthogonal section spans the section including its insets (152 tall for a 120 pt group in
16 pt insets) and sits under the carousel. Frames exact; pixels 1.2 % (rest), 0.05 % (paging).

The sidebar appearances on a compact width (`uikit/collection/sidebar`, `sidebarplain`):
`.sidebar` sits on the secondary system background with no cards and no separators, rows and
headers 16 in and 288 wide, 52 tall (the body text 14 down, margins 14 / 16 / 13.5 / 16),
sections 10 apart starting at the top; `.sidebarPlain` on the system background, headers the
full width 22 below what precedes them (30 after a section's last row) with their text 24 in,
rows 16 in with their text 8 in (level with the header's), 8 below the header, and a 1 pt
separator under every row from the text to 8 before the trailing edge in the separator colour
at 0.42 of its alpha (232 on white). `sidebarHeader()` is the body style at medium weight in
the secondary label colour (a 24.5 pt label; `UIFont.preferredFont(forTextStyle:weight:)`,
whose ascent and descent are SF's medium-and-up values, 18.326 / −5.961 at 17), `sidebarCell()`
the body style; the header's outline chevron is a 2 pt stroke centred 23 from the trailing edge
(31 for the plain sidebar's full-width header): 12 × 6.5 pointing down when expanded, 6.5 × 11.5
pointing right when closed, in the secondary label colour. Children of a first-item header are
not indented. Pixels 0.41 % each. `UICellAccessory.OutlineDisclosureOptions`: `.header` (and
`.automatic`) toggles on a tap anywhere in the row, `.cell` on the trailing 44 pt only (the row
selects otherwise), `isHidden` draws nothing and never toggles by tap (`reservedLayoutWidth`
keeps the room), `tintColor` colours the chevron; the `actionHandler` runs on each toggle.

Interactive movement (`beginInteractiveMovementForItem(at:)`, `updateInteractiveMovementTargetPosition`,
`endInteractiveMovement`, `cancelInteractiveMovement`, `hasActiveDrag`; the data source's
`canMoveItemAt` / `moveItemAt:to:`, the delegate's `targetIndexPathForMoveFromItemAt`, the
layout's `layoutAttributesForInteractivelyMovingItem` / `targetIndexPath(forInteractivelyMovingItem:)`):
the lifted cell follows the target point above the rest; the cells between its place and the
item under the finger shift by one (sliding over 0.2 s) and the drop tells the data source. A
diffable data source moves through `reorderingHandlers` (`canReorderItem`, `willReorder` and
`didReorder` with an `NSDiffableDataSourceTransaction`: the snapshots and the items'
`CollectionDifference`, plus an `NSDiffableDataSourceSectionTransaction` for each section the
move touched). In an outline a dragged row takes its subtree along and lands by the row above
the drop: the first child of that row when it is an expanded parent, otherwise beside it under
the same parent, so rows move between parents and levels; a parent dropped inside its own
subtree stays put, and a collapsed parent's hidden children move with it (into a flat section
too, which then becomes an outline of its rows).
The layout's animation hooks: `prepare(forCollectionViewUpdates:)` hears the batch's
`UICollectionViewUpdateItem`s (deletes by old path, moves by both) and
`finalizeCollectionViewUpdates` follows; an inserted cell starts from
`initialLayoutAttributesForAppearingItem` (frame, alpha, transform) when the layout gives one,
a deleted cell ends at `finalLayoutAttributesForDisappearingItem`; without them cells fade.
An item that changes section in an applied snapshot keeps its cell and slides (the retained
mapping is by identifier). `CollectionRestTests`.

Open: the sidebar's
selected-row tint, orthogonal sections in horizontal layouts.
