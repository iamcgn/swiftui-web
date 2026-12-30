# Shape, Path, stroke, fill, border

Apple docs: [Shape](https://developer.apple.com/documentation/swiftui/shape),
[Path](https://developer.apple.com/documentation/swiftui/path),
[InsettableShape](https://developer.apple.com/documentation/swiftui/insettableshape),
[ShapeView](https://developer.apple.com/documentation/swiftui/shapeview),
[StrokeStyle](https://developer.apple.com/documentation/swiftui/strokestyle),
[RoundedRectangle](https://developer.apple.com/documentation/swiftui/roundedrectangle),
[UnevenRoundedRectangle](https://developer.apple.com/documentation/swiftui/unevenroundedrectangle),
[border(_:width:)](https://developer.apple.com/documentation/swiftui/view/border(_:width:)).

Geometry is checked against Apple's own `Path.description` output: `Fixtures/Sources/Shape/PathRequests.swift`
lists 74 paths that `scripts/gen-goldens.sh shape/` records from real SwiftUI into
`Fixtures/Goldens/shape/paths.json`, and `PathGoldenTests` compares ours element by element
(1e-3; stroked outlines by bounding box). Pixels are compared in Tier B.

## API surface

| API | Notes |
|---|---|
| `Shape` (`path(in:)`, `sizeThatFits(_:)`, `role`, `layoutDirectionBehavior`), `ShapeRole` | implemented |
| `Rectangle`, `RoundedRectangle(cornerRadius:style:)`, `RoundedRectangle(cornerSize:style:)`, `RoundedCornerStyle` (`.circular`, `.continuous`, the default) | implemented, paths identical to Apple's |
| `UnevenRoundedRectangle(cornerRadii:style:)`, `UnevenRoundedRectangle(topLeadingRadius:…)`, `RectangleCornerRadii` | implemented, incl. the per-corner radius limit |
| `Circle`, `Ellipse`, `Capsule(style:)` | implemented |
| `ContainerRelativeShape`, `View.containerShape(_:)` | implemented: the container's shape inset by the smallest edge distance between the view and the container, drawn in the view's rect; a rectangle without a container (`shape/corners`) |
| `AnyShape` | implemented |
| `Path`: `init()`, `init(_ rect:)`, `init(roundedRect:cornerRadius:style:)`, `init(roundedRect:cornerSize:style:)`, `init(roundedRect:cornerRadii:style:)`, `init(ellipseIn:)`, `init(_ callback:)`, `init?(_ string:)` | implemented; `init(_ cgPath:)` and `cgPath` on Apple platforms only (no CoreGraphics on wasm) |
| `Path`: `move`, `addLine`, `addQuadCurve`, `addCurve`, `closeSubpath`, `addRect(_:transform:)`, `addRects`, `addLines`, `addEllipse(in:transform:)`, `addRoundedRect(in:cornerSize:style:transform:)`, `addRoundedRect(in:cornerRadii:style:transform:)`, `addArc(center:radius:startAngle:endAngle:clockwise:transform:)`, `addRelativeArc`, `addPath(_:transform:)` | implemented, element for element as Apple |
| `Path.addArc(tangent1End:tangent2End:radius:transform:)` | as measured on macOS 27.0.1 (`shape/paths.json` `tangent-*`, 2026-12-25, twelve requests, recorded twice, identical): one line to where the arc leaves the first tangent, then cubics of at most a quarter turn; the current point is read through the transform's inverse; an empty path takes the origin as its current point and starts with a move; tangents along one line give the line to `tangent1End` alone; a zero radius or a current point at `tangent1End` gives that line and a curve whose points are all `tangent1End`. Before, the line to the arc's start was added twice and a transform bent the arc from the untransformed current point |
| Building rules found with them (`move-twice`, `close-twice`, `line-without-a-start`, `quad-without-a-start`, `curve-without-a-start`, `arc-after-close`, `lines-after-move`) | a move straight after a move takes its place; closing a closed subpath adds nothing; a line or curve on a path with no current point adds nothing (the path stays empty); an arc after a closed subpath starts with a move, where a line after one continues from the subpath's start. Ours kept both moves and both closes, added the line or curve, and led to the arc with a line |
| `Path`: `isEmpty`, `boundingRect` (tight: curves by their extrema), `currentPoint`, `description`, `forEach`, `applying(_:)`, `offsetBy(dx:dy:)`, `contains(_:eoFill:)`, `trimmedPath(from:to:)` | implemented |
| `Path.strokedPath(_:)` | implemented: the offset outline as CoreGraphics builds it, element for element on lines (curves flattened first); dashes honoured |
| `Path: Shape` (a `Path` is a view in local coordinates), `Path: LosslessStringConvertible` | implemented |
| `Shape.fill(_:style:)` → `FillShapeView`, `fill(style:)`, `stroke(_:style:antialiased:)` / `stroke(_:lineWidth:antialiased:)` → `StrokeShapeView`, `stroke(style:)` / `stroke(lineWidth:)` → `_StrokedShape` (a `Shape`) | implemented; `antialiased` stored, no effect (canvas always antialiases) |
| `ShapeView` chaining: `.fill`, `.stroke`, `.strokeBorder` on a shape view draw over the earlier view | implemented (`shape/stroke` `fillStroke`, `strokeFill`) |
| `StrokeStyle` (`lineWidth`, `lineCap`, `lineJoin`, `miterLimit`, `dash`, `dashPhase`), `FillStyle` (`eoFill`, `antialiased`) | implemented; `CGLineCap`/`CGLineJoin` declared on wasm |
| `InsettableShape`, `inset(by:)` on every built-in, `strokeBorder(_:style:antialiased:)`, `strokeBorder(_:lineWidth:antialiased:)`, `strokeBorder(style:)`, `strokeBorder(lineWidth:)` → `StrokeBorderShapeView` | implemented |
| `Shape.trim(from:to:)`, `offset(_:)`/`offset(x:y:)` → `OffsetShape`, `scale(_:anchor:)`/`scale(x:y:anchor:)` → `ScaledShape`, `rotation(_:anchor:)` → `RotatedShape`, `transform(_:)` → `TransformedShape`, `size(_:)`/`size(width:height:)` | implemented; `OffsetShape`/`ScaledShape`/`RotatedShape`/`TransformedShape` are `InsettableShape` when their content is |
| `Shape.union`, `intersection`, `subtracting`, `symmetricDifference`, `lineIntersection`, `lineSubtraction` (iOS 17 boolean operations) | implemented (flattened geometry, pixel-identical on `shapebool/*`) |
| `View.border(_:width:)` | implemented: an inset rectangle stroke overlaid on the content |
| `Angle` (`radians`, `degrees`, `.zero`, `Comparable`, `Animatable`) | implemented |
| `Shape.role`, `.separator` / `.stroke` roles affecting styles | implemented: a separator draws a bare hierarchical level at the primary level; the stroke role (a `_StrokedShape`) changes nothing (measured). On an iPhone (iOS 27.2, `ios/drawing/shape-corners`, 2026-12-28; 3.84 % before, 0.05 % now) a separator draws the level as any shape does |

## Corner geometry (from Apple's paths, macOS 26.2, 2026-09-02)

Rounded rectangles start at the middle of the trailing edge's straight part, between the two
trailing radii (`(maxX, minY + (rTopTrailing + h − rBottomTrailing) / 2)`), and run clockwise on
screen: bottom-trailing, bottom-leading, top-leading, top-trailing, then close. Each corner is a
line to the corner's start followed by its curves. Ellipses start at `(maxX, midY)` and run the
same way. Rectangles start top-leading.

- **Limits.** `RoundedRectangle` limits both radii to half the smaller side (`cornerSize 60 × 8`
  in `100 × 60` → `30 × 8`); a zero or negative radius is a plain rectangle. `UnevenRoundedRectangle`
  limits every corner to `max(edge / 2, edge − neighbouring radius)` on each adjacent edge
  (radii `20, 90` on a 100 edge → `20, 80`; `50, 70` → `50, 50`; `40` alone in 60 → `40`) and
  emits every corner even when its radius is 0 (degenerate curves).
- **Circular.** One cubic per corner with kappa 0.5522847 (`RoundedRectangle(…, style: .circular)`,
  `Capsule(style: .circular)`, the `paint/*` fixtures).
- **Continuous** (the default). Three cubics per corner. Measured from the corner along each
  edge, in units of that axis's radius: the corner starts at 1.528665, control points 1.08849
  and 0.868407, then (0.631494, 0.0749114), (0.372824, 0.169060) → (0.169060, 0.372824) →
  (0.0749114, 0.631494), and the mirror of the first curve into the other edge. When the
  edge has no room for 1.528665 r (two corners share `edge · r / (r + rNeighbour)`), the start
  moves to that share and the two control points move linearly towards 0.96 r and 0.82 r as the
  share shrinks from 1.528665 r to r (`r = 100` in `2000 × 240`: 1.00861 r and 0.838313 r;
  `Capsule` in `30 × 80`: 0.96 r, 0.82 r). Elliptical corners scale each axis by its own radius.
- **Inset.** `RoundedRectangle`/`UnevenRoundedRectangle.inset(by:)` shrink the radii by the
  inset (12 − 5 = 7; never below 0); `Circle`, `Ellipse`, `Capsule`, `Rectangle` inset the rect.

## Arcs, trimming, strokes

- `addArc(center:radius:startAngle:endAngle:clockwise:)`: with `d = end − start`, `|d| < 1e-9`
  adds only the start point; counter-clockwise (`clockwise: false`, increasing angles, clockwise
  on screen) sweeps `d` when `d > 0` and `2π − (−d mod 2π)` when `d < 0` (`0 → −90` is 270°);
  `clockwise: true` sweeps `−d` when `d < 0` and `2π − (d mod 2π)` when `d > 0` (`0 → 45` is 315°,
  `0 → 720` one turn). Only `d ≈ +2π` closes the subpath. The sweep is emitted as full quarter
  cubics then the remainder (`kappa = 4/3 · tan(θ/4)`), preceded by a line from the current point
  (a move when the path is empty). `addRelativeArc` sweeps exactly `delta`, never closes.
- `trimmedPath(from:to:)` measures arc length over every segment including closing segments,
  clamps to 0…1, and returns an empty path when `to ≤ from`; a partially included subpath gets a
  move, a fully included closing segment stays a close (`rect 0…1`), a clipped one becomes a line
  (`rect 0…0.999` ends with `0 0.32 l`). Curves are split by parameter at the matching chord length
  (Apple's split differs by under 0.1 pt on a 100 pt circle).
- `Path(string)` parses Apple's postfix format (`x y m`, `x y l`, `cx cy x y q`, `c1 c2 x y c`,
  `h`); trailing coordinates are ignored, anything else is `nil`. `description` prints six
  significant digits like `%g`.
- Stroking: painters stroke the base path natively (`strokePath` carries the full `StrokeStyle`,
  Canvas2D `lineCap`/`lineJoin`/`miterLimit`/`setLineDash`/`lineDashOffset`); `strokeBorder`
  strokes the shape inset by half the width. `Path.strokedPath` (a `_StrokedShape` used for
  clipping, `contains`, or stroked again) builds the offset outline: see Corners below.

## Measured layout rules (macOS 26.2, `shape/*` fixtures, 2026-09-02)

| Rule | Fixture / probe |
|---|---|
| Shapes take the proposal; `Circle` the smaller dimension; the ideal size is 10 × 10 for every shape and `Path` (`fixedSize`) | `shape/layout` `c1`, `e1`, `ideal`, `circleIdeal`; `shape/modifiers` `pathIdeal` |
| In an `HStack` a circle takes its square (40) and the flexible shapes share the rest equally (110 each); a `VStack` 60 × 100 gives the circle 50 × 50 and the rectangle 60 × 50 | `shape/layout` `row1`, `vCircle`, `vRect` |
| `trim` and `stroke(style:)`/`stroke(lineWidth:)` lay out like the base shape (a trimmed or stroked circle stays square: 40 × 40 in 60 × 40) | `shape/modifiers` `trimmed`; `shape/layout` `strokedFlex`; `shape/stroke` `stroke`, `strokeShape`, `fillStroke` |
| `offset`, `scale`, `rotation`, `transform`, `size`, `inset(by:)` and `strokeBorder` take the proposal (60 × 40 for a circle) | `shape/modifiers` `scaled`, `offset`, `anchored`; `shape/stroke` `strokeBorder`; probe sweep in the session |
| `size(width:height:)` draws the base in a rect of that size at the frame's origin and changes no layout (10 × 10 ideal) | `shape/modifiers` `sized`, `sizedIdeal` |
| A `Path` view draws its coordinates from the frame's origin, unclipped (a 24 × 16 rect in a 10 × 10 frame overflows) | `shape/modifiers` `pathIdeal` |
| Strokes centre on the outline and overflow the frame; frames are unchanged | `shape/stroke` `stroke` (50 × 50) vs its pixels |
| `border` changes no frame or spacing: `Text("Hello")` stays 31 × 16, a width-8 border draws inside the text's frame, width 0 draws nothing | `shape/border` `text`, `textInner`, `thick`, `zero` |

## Verification (2026-09-02)

Tier A: 7 fixtures exact (`shape/steps` steps included); 74/74 Apple paths matched (68 element
for element, 6 stroked outlines by bounds). Tier B, all frames exact: Chromium ≤ 0.9 % pixels
(`shape/steps/thicker` 1.4 %, anti-aliasing of a 6 pt dashed stroke), WebKit ≤ 0.11 % (continuous
corners and strokes are pixel-identical to CoreGraphics), Firefox ≤ 1.2 %. The wasm build
carries its own `sin`/`cos`/`tan`/`atan2`/`acos` (`Geometry/Math.swift`): wasi-libc's trap.

## Boolean operations (2026-09-05)

`union`, `intersection`, `subtracting`, `symmetricDifference` (fills) and `lineIntersection`,
`lineSubtraction` (outlines) combine two shapes into one whose `path(in:)` is the combined
geometry, so fills, strokes, clips and hit tests all see it (`Shapes/PathBoolean.swift`). Both
paths are flattened (16 segments per curve), every edge is cut at the crossings with the other
path, each fragment is classified by whether its middle lies inside the other path (winding, or
even-odd with `eoFill`), the operation keeps the fragments it needs (a subtracted or
symmetric-difference inside fragment reversed), and the kept fragments chain into loops with
holes oriented against their containers for a non-zero fill. Input loops are oriented by
nesting depth first, so shapes drawn either way combine. The line operations cut the first
shape's outline at the crossings and keep the pieces inside (or outside) the other.

A circle against an offset square, filled and stroked, in all six operations
(`shapebool/fills`, `shapebool/strokes`) is pixel-identical to SwiftUI's in Tier B and C, and
`PathBooleanTests` checks rectangles exactly, holes, nested and disjoint shapes, curves within
1 % of the analytic areas, and the outline lengths of the line operations.

Limits: curved boundaries are polygons at 1/16 of a curve; coincident edges are kept once from
the first shape; two pieces that touch at a corner may chain into one loop.

## Corners (sw-shapes, macOS 26.6, 2026-10-11)

`Path.strokedPath` follows `CGPath.copy(strokingWithWidth:…)` element for element (`ShapeTests`
compare an L, a dashed line, a sharp V against both miter limits, a rectangle and a round-joined
triangle): curves are flattened, then every open piece (a subpath or a dash) becomes one loop,
the left side forward, the end cap, the right side back and the start cap, closed with an
explicit line back to the start (butt and square caps) or the cap's last arc (round); a closed
subpath becomes two loops of opposite winding. Only the outer side of a corner gets the join
(a miter tip within the limit, a bevel line, or a round join as a single cubic whatever its
angle); the inner side is bridged straight across, the small bow-tie resolved by the nonzero
fill, as CoreGraphics does. Round caps are two quarter cubics; a lone point draws a disc or a
square. The vertices of a flattened curve (turns under 15°) are bridged on both sides so a
stroked circle has no miter spikes. A stroke of a stroke therefore draws the double outline
(`shape/corners` `double`, `rings`, with the inner joins' diagonals visible like SwiftUI's).
`Path.boundingRect` is tight (curve extrema), as SwiftUI's.

`ContainerRelativeShape` inside `containerShape(_:)` is the container's shape inset by the
smallest distance between the view's edges and the container's, drawn in the view's own rect:
a 30 pt rounded container with a view padded 10 gives a 20 pt radius, padded horizontally only
it keeps the 30 (the top corners sweep the whole width), a 60 × 60 view in the top-leading corner
gets 20 on all four corners, a nested `containerShape` wins, without one the shape is a
rectangle, and `clipShape(ContainerRelativeShape())` resolves the same way (pixel scans of
`NSHostingView` renders, then `shape/corners`). The runtime keeps the container's node in the
environment (`_ContainerShapeContext`) and resolves the shape around each node's path requests
(`_withContainerShape`), so every wrapper (`inset`, `fill`, `clipShape`) sees it.

`Shape.role`: a `.separator` shape filled with a bare hierarchical level (`.secondary` …
`.quinary`) draws at the primary level when no foreground colour is set (0.847 like `.primary`;
with `foregroundStyle(.red)` it is red at 0.5 like any shape; a colour fill is itself); the
`.stroke` role (`_StrokedShape`) changes nothing. `Path(_ cgPath:)` and `Path.cgPath` exist on
Apple platforms.

Tier A exact, Tier C 2.5 %, Tier B Chromium exact frames, pixels 0.14 %.

## ButtonBorderShape as a shape (macOS 27.0.1, `shape/button-border`, `shape/paths.json` `border-*`, 2026-12-23)

| Property | Value |
|---|---|
| `path(in:)` outside a view | the rectangle itself for every spelling (automatic, capsule, roundedRectangle, roundedRectangle(radius:), circle), and the inset rectangle after `inset(by:)`: the shape resolves only where a view draws it |
| `.automatic` / `.buttonBorder` in a view | the environment's `buttonBorderShape`: under `.buttonBorderShape(.roundedRectangle)` it is that rounded rectangle, under `.roundedRectangle(radius: 2)` radius 2. With nothing set it is a capsule, pixel for pixel the `.capsule` spelling |
| `.capsule` | `Capsule()` (continuous) to within 0.2 pt; upright in a tall frame. SwiftUI's ends are a little more pointed over the middle 6 pt of a 40 pt end (inset 1.04, 0.59 and 0.25 pt at 5.75, 3.75 and 1.75 pt from the middle, where `Capsule()`'s path gives 0.93, 0.40 and 0.09); the rest of the outline is the capsule's. Not reproduced |
| `.roundedRectangle` | a continuous rounded rectangle whose radius is `ceil(0.175 × height)`: 3 at 12 and 16 pt, 4 at 20 and 22, 5 at 24 and 28, 6 at 32, 7 at 36 and 40, 8 at 44, 10 at 52, 11 at 60 (twelve heights, measured against reference rounded rectangles of radius 2 to 12). The width does not matter (20 to 200 wide at 40 pt: 7), nor does `controlSize` |
| `.roundedRectangle(radius:)` | that radius, continuous |
| `.circle` | the circle of the shorter side, centred in the frame |
| `controlSize` | no effect on any spelling (mini to extraLarge) |
| A spelled shape under `buttonBorderShape(_:)` | unchanged: only automatic reads the environment |
| `strokeBorder` on the automatic shape | a capsule outline inside the frame; SwiftUI's has two small square remnants at the middle of its ends (not reproduced) |

The fill, a clip (`clipShape(.buttonBorder)`), `background(_:in:)` and the content shape all
resolve it: `_withContainerShape(for:)` sets the node's border shape for the time its paths are
made, beside the container shape. Tier C 0.12 %.

Found on the way: macOS 27 fits an oversized `RoundedRectangle(cornerSize:)` differently. A
60 × 8 corner in 100 × 60 is now 50 × 6.667, the whole corner scaled until its width fits half
the width; macOS 26.2 cut each side to half the shorter side (30 × 8). `Path.addRoundedRect`
follows 27. Equal sides come to the same either way. The continuous style with oversized sides takes
the same rule and is measured in `shape/oversized-corners` (macOS 27.0.1, 2026-12-25, captured
twice, identical): 100 × 60 rectangles with corners 60 × 8, 8 × 40, 60 × 40 and 70 × 70 in both
styles. The circular ones match to the pixel; the continuous ones differ at the corners only
(0.17 % of the picture): where two oversized continuous corners meet, SwiftUI leaves a slight
point at the middle of the side (clearest with 70 × 70) and ours joins them smoothly. Not
modelled.

## ConcentricRectangle (macOS 27.0.1, `shape/concentric`, 2026-12-25)

Twelve cells, captured twice, identical; the radii ours resolved matched Apple's in every one
with no change. In a rounded container of radius 30: inset evenly by 10 the corners are 20;
inset on the sides only they are 20 too (a corner's distance from the container's is the
larger of its two insets, where `ContainerRelativeShape` keeps 30); a minimum of 26 holds
them at 26; fixed corners keep their radii beside concentric ones; inset 4 from the top
leading corner and 24 from the others the near corner is 26 and the rest 6, and `isUniform`
gives every corner the largest, 26. Without a container a corner is its minimum (8); in a circle the shape is
the circle inset; an uneven container gives each corner its own radius less the inset; inset
by more than the radius it is a square; a stroke and a clip resolve the same way.

Not matched: the outline of a corner whose radius is past what a continuous corner has room
for (the minimum-26 cell, the uniform cell, the circle). Apple's meets the next corner in a
slight point at the middle of the edge; ours is the smooth outline `RoundedRectangle` has
(`shape/oversized-corners`). The difference is under a point; Tier C 0.16 %. Apple's
`ConcentricRectangle` is not an `InsettableShape` (no `strokeBorder`); ours is, which is more
permissive.

## Trims, miter limits and strokes as shapes (macOS 27.0.1, `shape/trim-forms`, 2026-12-27)

Eighteen shapes, captured twice, identical; all matched as they were (Tier A exact, Tier C
0.00 %): where a trim starts on a rectangle, a circular and a continuous rounded rectangle, a
capsule, a circle and an ellipse; a trim running backwards (nothing) and past 1 (to the end);
a trim of a dashed stroke, of a rotated and an inset shape and of an uneven rounded rectangle;
a sharp corner at miter limits of 1, 4 and 10; a stroke filled with a gradient; a stroke of a
stroke; and a trimmed fill.

## Fill and stroke chains, corner sizes, container-relative insets (macOS 27.0.1, `shape/fill-forms`, 2026-12-27)

Eighteen shapes, captured twice, identical. Tier C 0.88 % before, 0.04 % after. A
`ContainerRelativeShape` inset by 4 in a 56 × 40 view whose container is a 16 pt rounded
rectangle is 48 × 32 with 12 pt corners; ours rounded less but kept the view's size
(`ContainerRelativeShape._insetPath`). The rest matched as it was: a fill followed by a stroke
or a border, two strokes, a border then a stroke, a gradient border, a fill that is not
antialiased, corner sizes that differ by axis or exceed the shape, an ellipse rotated about a
corner, a scale of -1, an offset before and after a rotation, a container-relative shape with
no container (a rectangle). Not looked into: the continuous capsule and the continuous
rounded rectangle with a corner size differ from ours by about 50 pixels each at 2x (within
tolerance); iOS is not measured.

## Shapes put together (macOS 27.0.1, `shape/composed-forms`, 2026-12-27)

Eight cells, captured twice, identical; 0.04 % of pixels now. Seven drew as SwiftUI does
before: a scale about one corner then a turn about another and the reverse order, a transform
then an offset, a dashed stroke with a phase on a trimmed ellipse, `Path.normalized(eoFill:)`
stroked, and `clipShape` with `.rect(cornerSize:)` and `.rect(topLeadingRadius:bottomTrailingRadius:style:)`.

One did not: `size(width:height:anchor:)` places the path it makes by the path's own bounds,
not by the size's rectangle. `Circle().size(width: 40, height: 30, anchor: .bottomTrailing)`
in 80 by 60 is the 30 pt circle touching the trailing and bottom edges (ours left 5 pt, the
circle centred in a 40 pt wide rectangle), and with `.topLeading` it starts at the leading
edge; a capsule, whose path fills its rectangle, is where it was. On an iPhone (iOS 27.2,
`ios/drawing/composed-forms`, the same views, 2026-12-28, captured twice, identical) the same:
exact frames, 0.04 % of pixels with nothing changed.

## Not yet covered

gradients and materials as shape styles,
`contentShape`/hit testing on shapes, curve offsetting in `strokedPath` (curves are flattened at up to 96 chords).

## Paths against SwiftUI's own (2026-12-29)

`Shape.path(in:)` and the `Path` builders were asked of SwiftUI itself (macOS 27.0.1) for 56
cases and compared element by element with ours: rounded rectangles of both styles (radii
within and past the short side, corner sizes), capsules, ellipses, uneven rounded rectangles,
`Path(roundedRect:)`, arcs (both directions, past a half turn, a full turn, after a move,
relative, by tangents), quad curves, line and rectangle lists, trims of a circle, a rectangle,
a rounded rectangle and an open path, insets of five shapes, `offset`, `rotation`, `scale`,
`size`, `transform`, `strokedPath` (the three caps, miter and bevel joins, dashes with a
phase), `applying` and `offsetBy`. 54 are the same elements within 0.0015 pt; the trimmed
circle's ends differ by 0.006 pt and the trimmed rounded rectangle's by 0.058 pt (arc length
along the curves). `ShapePathParityTests` holds SwiftUI's answers. Not asked: round joins and
`strokedPath` of curves, `ContainerRelativeShape`, path operations (union, intersection).

## A circle offered one length (macOS 27.0.1 and iOS 27.2, 2026-12-29)

Offered 200 across and no height, a `Circle` is 200 by 200; ours was 10 by 10. In `lazy/offers` and
`ios/lazy/offers`: a circle with a fixed vertical size in a 36 pt frame is 36 by 36.
