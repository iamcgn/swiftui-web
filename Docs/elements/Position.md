# position, safeAreaInset, safeAreaPadding, ignoresSafeArea

Apple docs: [position(x:y:)](https://developer.apple.com/documentation/swiftui/view/position(x:y:)),
[position(_:)](https://developer.apple.com/documentation/swiftui/view/position(_:)),
[safeAreaInset(edge:alignment:spacing:content:)](https://developer.apple.com/documentation/swiftui/view/safeareainset(edge:alignment:spacing:content:)-6gwby),
[safeAreaPadding(_:)](https://developer.apple.com/documentation/swiftui/view/safeareapadding(_:)-2qzs2),
[ignoresSafeArea(_:edges:)](https://developer.apple.com/documentation/swiftui/view/ignoressafearea(_:edges:)).

## API surface

| API | Notes |
|---|---|
| `position(x:y:)`, `position(_:)` | implemented |
| `safeAreaInset(edge:alignment:spacing:content:)` for vertical and horizontal edges | implemented (`HorizontalEdge` added) |
| `safeAreaPadding(_:)` (insets, edges + length, length) | implemented |
| `ignoresSafeArea(_:edges:)`, `edgesIgnoringSafeArea(_:)` | implemented (`SafeAreaRegions` added; the keyboard region does not exist in a browser) |
| `GeometryProxy.safeAreaInsets` | still zero: the created safe areas are not reported to geometry readers |

## Behaviour

`position` is `PositionNode`, a unary layout modifier: the modified view takes the proposed size
(the child's size where a dimension is unproposed) and places its child's centre at the point in
its own coordinate space. It reports `paintsOutsideFrame`, so a child moved out of the frame is
not culled by a scroll view.

A browser window has no safe area, but the safe-area modifiers create one for their content,
and a host may give the root one (`Runtime.safeAreaInsets`: a `UIHostingController` under a
navigation bar; the iOS profile's `NavigationStack` gives its screen its bar as one). The safe
area travels down by geometry, set on each node by its placer in `place(at:)` (2026-09-12,
measured on the simulator in `ios/representable/safearea-rule`, `safearea-color`):

- a node's `safeAreaOverlap` is how much of its frame lies in the unsafe region on each edge, and
  its `safeAreaExtension` how far beyond an edge that *touches* the safe boundary the unsafe
  region reaches; an edge inside the safe area gets neither (a colour padded 10 pt below a bar
  stays put; one touching the bar extends under it through a `frame(width:)` or a padding on
  the other edges);
- `SafeAreaNode` (`safeAreaInset` with an inset view, `safeAreaPadding` with fixed lengths) adds
  its insets: a plain child is measured and placed in the bounds minus the insets (with nothing
  proposed the insets add to the child's size); a child that *extends into the safe area*
  (`ViewNode.extendsIntoSafeArea`: scroll views, forwarded through wrappers that do not change
  their child's size) keeps the full bounds and its overlap is the insets. `ScrollNode` takes
  the overlap as content insets: the content starts at the top/leading inset, the scrollable
  range grows by the insets, the frame is unchanged; nested safe-area modifiers accumulate;
- `IgnoresSafeAreaNode` keeps the safe frame its parent gives it (a background or probe outside
  the modifier sees that frame) and proposes its content that frame grown by the extension on
  the ignored edges, placed in the grown rect and centred when smaller; the content gets no safe
  area on those edges (a scroll view ignoring it does not inset), while the geometry stays in
  `platformSafeAreaOverlap` for a hosted UIKit view (Representable.md).

The inset view is proposed the cross length and nothing along its edge's axis, placed at the edge
aligned by `alignment`, and paints (and is hit tested) over the content. Its length plus the
spacing (`spacing`, default 8) is the inset.

## Measured (macOS 26.2, `position/*`, 2026-09-04)

| Property | Value | Probe |
|---|---|---|
| `position` size | the full proposal: a 200 × 90 ZStack cell, the remaining 244 pt of an HStack row, the remaining 40 pt of a VStack column | `inZStack`, `inHStack`, `inVStack` |
| `position` child | centred at the point within that frame (pixels) | `position/basic` |
| `safeAreaInset(edge: .bottom)` on a VStack in a 100 × 200 box | the stack is laid out 162 pt tall: 200 − 30 (bar) − 8 (default spacing); the bar sits at the bottom | `plainContent`, `plainBar` |
| the same on a ScrollView | the scroll view stays 100 × 200 and its content (240 pt) starts at the top | `scroll`, `scrollContent` |
| `ignoresSafeArea()` under a top inset with `spacing: 0` | the content keeps 100 × 200 under the bar | `ignoringContent`, `ignoringBar` |
| `safeAreaPadding(.vertical, 20)` on a ScrollView | frame unchanged, content 20 pt lower | `paddedScroll`, `paddedScrollContent` |

## Verification (2026-09-04)

Tier A: 3 fixtures exact. Tier C: all three 0.00 %. Tier B: Chromium and WebKit 3/3 with exact
frames; Firefox 2/3 (`position/basic` carries the known 0.25 pt shift of "Above"). `PositionTests`
cover the proposal-sized frame and centring, insets on every edge with alignment and spacing, the
scroll view's content inset and scrollable range under nested insets, `safeAreaPadding`'s three
spellings, `ignoresSafeArea` (and the older spelling), the geometric rule through frames,
padding and stacks, the host's safe area, and unproposed sizes (2026-09-12: the earlier
assumption that a frame stops the safe area was refuted by `ios/representable/safearea-rule`).

## Corners (sw-safe-area, macOS 26.6, 2026-10-11)

| Property | Value | Probe |
|---|---|---|
| `GeometryReader` under `safeAreaInset(edge: .bottom)` (30 pt bar) in a 100 × 200 box | the reader fills the 200 (it extends into the safe area like a scroll view) and `proxy.safeAreaInsets.bottom` is 38 (bar + spacing); its content starts at the safe region's origin | `inside`, `insideBar` |
| the same reader with `ignoresSafeArea()` | fills the 200, reports 0 | `ignoring`, `ignoringBar` |
| a leading inset of 20 under an ignoring reader | reports 0 (the ignored edge has no safe area) | `leading`, `topBar` |
| `safeAreaInset(edge: .bottom, spacing: 2)` on a `ForEach` of two texts (6 pt bar) in a VStack | every element gets a bar of its own: the stack is 48 tall (2 × (16 + 6 + 2)), the rows 24 apart, two bars painted | `stack`, `apple`, `banana` |
| `Color.ignoresSafeArea()` under 10 pt insets on all four edges, in a 100 × 100 frame | the ignoring node keeps the safe frame (64 × 64 at the centre); its colour extends under every bar (pixels) | `edges`, `blue` |
| a vertical scroll view under a bottom inset of 38 | the indicator track stops at the inset: 200 − 8 − 38 = 154, the knob 154 × 200 / 638 (to the half point) | `SafeAreaTests` |
| the keyboard region | none: a browser has no keyboard safe area (the page's viewport shrinks instead) | — |

The reader's node (`GeometryReaderNode.extendsIntoSafeArea`) keeps the full bounds under a
safe-area modifier and proposes its content the bounds less the overlap, placed at the safe
origin; `GeometryProxy.safeAreaInsets` reads the node's overlap. `SafeAreaInsetNode` makes one
inset view per target as the targets are placed (a list modifier applies to every element) and
paints each over its element (`paintedChildren(of:)` on the proxies); dropped targets drop their
views. `ScrollNode`'s indicator margins add the overlap.

Tier A exact, Tier C `position/safe-area-geometry` 0.00 %, `position/safe-area-elements` within
tolerance (text), Tier B Chromium 5/5 with exact frames.

## Geometry reader forms (macOS 27.0.1, `position/geometry-forms`, 2026-12-26)

Captured twice, identical; each reading is drawn as a bar's size. Changed to follow it:
`frame(in:)` in the global space or in a space named on an ancestor reads through the
geometry effects between the two. An `offset` moves the frame (20, 10 for an offset of
that), a `scaleEffect` scales its origin and its size (a reader 10 in under a 1.5 scale
about the top leading corner reads 15; a 30 × 20 reader under a scale of 2 reads 60 × 40), and
a turned view reads the box around where it is drawn (a quarter turn: 10, 10). A space named
inside the effect reads the plain frame. Ours read the layout frame in every case
(`ViewNode.transformToRoot`; a node's own effect does not count, and a projection with
perspective is left out, not measured). The fixture's probes are readers too, so five of its
frames were off before and all are exact now.

Matched as they were: several views in a reader (each at the top leading corner), a view
larger than the reader, a reader in a background and in an overlay, `position` inside a
reader, the local frame under padding, the global frame, and a name no ancestor has (the
global frame). Tier A exact; Tier C 0.00 %.

## Anchors under geometry effects (macOS 27.0.1, `position/anchor-forms`, 2026-12-26)

Captured twice, identical; an overlay draws an outline where the anchor says. Changed to
follow it: an anchor carries its view's geometry through the effects above the view. Under
an offset the bounds move, under a scale of 1.5 a 30 × 20 view's bounds are 45 × 30, under a
quarter turn 20 × 30, and under a 30° turn then a 1.5 scale along x the box around the
result (53.97 × 32.32); point anchors (`center`, `bottomTrailing`, `point(_:)`) go through
the same transform. A reader that is itself under an effect reads the anchor in its own
coordinates (scaled by 1.5, it reads 20 × 13.33 for the 30 × 20 view). Ours carried the layout
frame and only moved it by the reader's origin (`Anchor.transform`, `Anchor.value(in:)`,
`Anchor.Source.make(_:_:)`).

The fixture's third row measures the layers `overlayPreferenceValue` and
`backgroundPreferenceValue` build: they are placed as a background's or an overlay's views
are (`paint/layer-forms`): several views are a group centred on each other and aligned as
one box, a lone view's guides place it, and the content's own guide is where the layer hangs.
Ours aligned each view on its own and ignored the content's guides (`ViewNode.placeLayerGroup`,
now shared by both kinds of layer).

Tier A exact; Tier C 2.55 % before, 0.07 % after (2.30 % to 0.10 % on the anchor rows alone).
Not measured: anchors under a projection with perspective (left out), a text layout's origin
anchor.

## `bounds(of:)` (macOS 27.0.1, `position/bounds-of`, 2026-12-26)

Captured twice, identical; the reader draws an outline where `bounds(of:)` says the named
space is. Changed to follow it: the bounds go back through the reader's own effects. A
reader scaled by 1.5 reads the 80 × 70 space as 53.33 × 46.67 around itself (ours read 80 × 70),
and a turned reader reads `nil` (ours read the unturned rectangle). Matched as they were: a
padded reader, a moved one, and a name no ancestor has (`nil`). Tier A exact; Tier C 6.92 %
before, 0.78 % after: under the scale Apple's outline lies about a point further out than
ours, inside the tolerance and not explained.

## A safe-area inset's width on an iPhone (iOS 27.2, `ios/layout/safe-area-elements`, 2026-12-28)

The views of `position/safe-area-elements` on the simulator (captured twice, identical;
frames exact, 0.84 % of pixels before, 0.00 % now). On an iPhone a view with a `safeAreaInset`
is at least as long across the inset's edge as the inset view is under the proposal: a text
in a 100 pt column with a colour as its bottom inset is 100 wide, the text centred and the
bar spanning the column. On a Mac the element keeps the text's width and the bar is as wide
as the text. The sides and inset views of a fixed size read as modelled
(`ios/layout/safe-area-sides`, 2026-12-29, captured twice, identical; frames exact, 0.00 %): a
20 pt tall view with a leading inset that takes the height offered is as tall as the offer, one
with a 60 pt tall trailing inset is 60 tall, and a 40 pt wide view under a top inset 20 or 70
wide is 40 or 70 wide.
