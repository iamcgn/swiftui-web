# offset, rotationEffect, scaleEffect, transformEffect

Apple docs: [offset(x:y:)](https://developer.apple.com/documentation/swiftui/view/offset(x:y:)),
[rotationEffect(_:anchor:)](https://developer.apple.com/documentation/swiftui/view/rotationeffect(_:anchor:)),
[scaleEffect(_:anchor:)](https://developer.apple.com/documentation/swiftui/view/scaleeffect(_:anchor:)-pmi7),
[transformEffect(_:)](https://developer.apple.com/documentation/swiftui/view/transformeffect(_:)).

## API surface

| API | Notes |
|---|---|
| `offset(_:)`, `offset(x:y:)` | implemented (hit testing follows) |
| `rotationEffect(_:anchor:)` | implemented |
| `scaleEffect(_:anchor:)` (`CGSize`, scalar, `x:y:`) | implemented |
| `transformEffect(_:)` | implemented |
| `AnyTransition.scale`, `.scale(_:anchor:)` | implemented: the ghost scales about the anchor (2026-10-04) |
| Animating the parameters | implemented (`withAnimation`, `animation(_:value:)`) |
| `rotation3DEffect(_:axis:anchor:anchorZ:perspective:)` | implemented: the turned view in perspective, as measured (2026-12-23, `transform/perspective`; see "Perspective") |
| `projectionEffect(_:)`, `ProjectionTransform` (`init(CGAffineTransform)`, `affine`, `concatenating`, `inverted`, `invert`, `isAffine`, `CGPoint.applying`) | implemented: the whole matrix about the view's origin, perspective terms included (`transform/3d` `projected`, `transform/perspective` `projected`) |
| `GeometryEffect` (`effectValue(size:)`, `animatableData`, `ignoredByLayout()`), `View.modifier(_: GeometryEffect)` | implemented: the effect's projection at the view's size about the origin, perspective terms included (`transform/perspective` `effect`); a changed `animatableData` tweens under an animation (`transform/3d` `skewed`, exact) |
| Hit testing through rotations, scales, affine, projection and 3D effects | implemented: a press maps back through the effect's inverse (`hitTestTransform`), so a turned button is hit where it paints; a window's root view too (2026-12-24: the runtime's own hit tests for presses, pinches, context menus, drags, drops and sideways swipes took only a root view's offset, `RootEffectHitTests`) |

## Behaviour

Each effect is a `UnaryLayoutModifierNode` whose `paintTarget` wraps the target in
`save`/`concat`/`restore` (`DisplayCommand.concat`, painted by Canvas2D's `transform`). Rotation
and scale build their matrix about the anchor point in absolute coordinates (`aboutAnchor`);
`transformEffect` applies its matrix about the view's origin; offsets are translations. On an
update the node compares its parameter vector with the presented one and, under an animation,
records an `effect` tween (`NodePresentation.effect`) that `presentedEffect` reads while painting.
`OffsetNode.hitTestOffset` shifts hit testing, and `hitTest` no longer requires points to be
inside ancestor bounds (only `ScrollNode` clips, `clipsHitTesting`), so a view offset outside its
stack is still hit where it paints. Ghosts of removed views scale about their centre through
`presentedTransitionScale`.

## Measured (macOS 26.2, `transform/basic`, `transform/steps`, 2026-09-03)

| Property | Value | Probe |
|---|---|---|
| Layout is unaffected | every probe frame equals the untransformed layout (the row is 200 wide, the offset square's frame is still at 60) | all probes |
| Anchors and directions | a 30° rotation about `.topLeading` keeps that corner and turns clockwise (leftmost point 20 pt left); `scaleEffect(x: 2, y: 0.5, anchor: .bottom)` keeps the bottom edge; `transformEffect(translation 20, −4)` moves the pixels right and up | pixels of `anchored`, `stretched`, `affine` |
| Pixels | rotated, scaled and offset squares and rotated text within 0.11 % of Apple's | `transform/basic` |
| Animation | after `withAnimation` the frames are unchanged and the end state matches | `transform/steps` |

## Verification (2026-09-03)

Tier A: 2 fixtures exact (the animated step included). Tier B 3/3 in Chromium and WebKit
(≤ 0.11 %), Firefox off by the "Tilt" width hinting. `TransformTests` cover the concat matrices,
parameter tweens, hit testing through an offset and the scale transition. wasm js tests pass.

## 3D and projections (macOS 26.6, `transform/3d`, 2026-10-04)

A 45° turn about the depth axis, a projection skewing by half the height, and a custom
`GeometryEffect` skew: Tier A exact, Tier C 0.00 %. Turns about the x and y axes are in
`transform/perspective` (below): the harness's `cacheDisplay` drops the layer Apple turns about
the vertical axis and draws the one turned about the horizontal axis untransformed at the
window's origin.
`Transform3DTests` cover the affine parts of 3D rotations and projections, an animated geometry
effect, hit testing through a rotation and a scale, and the scale transition's anchor.

## Perspective (macOS 27.0.1, `transform/perspective`, 2026-12-23)

Measured from `ImageRenderer` pictures (a window capture leaves out the layers SwiftUI turns in
3D, and `drawingGroup` draws them broken, so the fixture is `rendersOffscreen`: frames from the
window, pixels from the renderer; no text, since the renderer resolves the default font
differently).

| Fact | Measured |
|---|---|
| The eye's distance | `max(width, height) / perspective` from the view's plane: a 100 × 100 card turned 45° about y has a near edge 154.5 tall and a far edge 74.5 tall; 120 × 60 and 60 × 120 cards grow by the factors a distance of 120 gives; `perspective: 2` halves the distance (near edge 341 tall), `perspective: 0` is flat (71 wide, 100 tall) |
| Direction | a positive turn about y brings the left edge nearer, about x the bottom edge; the axis is normalised (`(0, 2, 0)` is `(0, 1, 0)`) |
| The vanishing point | the anchor: turned about `.bottomTrailing`, that corner and the edges through it stay where they were |
| `anchorZ` | the view sits that far behind the point it turns about: 45° about y with `anchorZ: 20` puts the edges at −62.75 and +14.25 from the centre (127 and 67 tall). A turn about z with `anchorZ: 20` shrinks the view by 1.2. With no turn at all there is no effect |
| Past a quarter turn | the back shows, mirrored (120° about y); at exactly a quarter turn nothing is drawn |
| Behind the eye | when any corner would be at or behind the eye nothing is drawn (70° about y: drawn at perspective 2, where the nearest corner's divisor is 0.06; nothing at 2.2 and 3; a projection with `m13 = −0.012` on a 100 pt card) |
| `ProjectionTransform` | row vectors: `x' = (x·m11 + y·m21 + m31) / w`, `w = x·m13 + y·m23 + m33`; `m13 = 0.004, m23 = 0.002` puts a 100 pt card's corners at (71.5, 0), (62.5, 62.5), (0, 83.25); `m33 = 2` halves the view |
| Outside the frame | what the view paints outside its frame (a shadow offset by 40) is projected with it |

The rule the measurements fit, to 0.1 pt on every corner read: with `R` the rotation about the
normalised axis (y down, z towards the viewer), a point `(u, v)` from the anchor goes to
`(X, Y, Z) = R · (u, v, −anchorZ)` and is drawn at `anchor + (X, Y) / (1 − Z · perspective /
max(width, height))` (`_Rotation3DEffect.projection`, `Transform3DTests.turnsProjectAsMeasured`).

### Drawing it

No painter has a projective transform (Canvas2D, CoreGraphics and Cairo are affine), so a
perspective projection is a group in the display list: `beginProjection(projection, bounds)` …
`endGroup` (`ViewNode.paintProjected`). The painters draw the group into a layer as if nothing
were applied, as SwiftUI does (Core Animation turns a rasterised layer), and draw the layer back
through the projection:

- **Canvas2D, CoreGraphics, Cairo**: in strips (`DisplayProjection.strips`, and the same steps
  in the Canvas2D script). The divisor `w` is constant along one family of parallel lines in the
  layer; those land on parallel lines, and along each the projection is affine. A strip one
  device pixel thick along those lines is the layer drawn through the affine transform that
  agrees with the projection on the strip's middle line; in the strip it stays within three
  quarters of a pixel of the projection (`Transform3DTests.projectionStripsCoverTheLayer`). Strips are added together in a second layer (`lighter`,
  `plusLighter`, `CAIRO_OPERATOR_ADD`), so the two parts of a pixel that two strips share sum
  to the whole and no seam shows, also in translucent content; for turns about x or y the
  strips are whole pixel columns or rows. More than 1024 pixels across get thicker strips.
- **WebGL**: the layer's texture on a mesh of about eight-pixel cells, each vertex where the
  projection puts it.

A projection without perspective terms (`perspective: 0`, a turn about z, an affine
`projectionEffect`) stays one `concat`, with no layer. The layer is at the view's own
resolution, so the near side of a turned view is magnified from it, as on Apple's side.

Hit testing maps a press back through the whole projection (`hitTestProjection`); a point that
comes from behind the eye, or a view seen edge on, is not hit, and a view with a corner at or
behind the eye, which is not drawn, is not hit anywhere: the press goes on to what is beneath
it (2026-12-28, #1151). `visualEffect`'s and
`scrollTransition`'s `rotation3DEffect` draw the same way.

## Right to left (macOS 27.0.1, `layout/rtl-effects`, `layout/rtl-perspective`, 2026-12-23)

In a right-to-left layout SwiftUI applies every geometry effect in mirrored coordinates: with
`M` the mirror of the view's frame about its vertical centre line (`x → width − x`), an effect
`T` given in the view's coordinates is drawn as `M·T·M`. The view itself is not flipped (the
two mirrors cancel on its content). Measured on views 20 to 30 pt wide:

| Effect | Left to right | Right to left |
|---|---|---|
| `offset(x: 12)`, `offset(CGSize(12, 4))` | 12 pt right | 12 pt left (y unchanged) |
| `offset(x: -12)` | 12 pt left | 12 pt right |
| `transformEffect(translation 12)`, `projectionEffect(translation 12)`, `visualEffect { $0.offset(x: 12) }` | 12 pt right | 12 pt left |
| `rotationEffect(30°)` | Clockwise | Anticlockwise by the same angle |
| `rotationEffect(30°, anchor: .leading)` | About the left edge's middle | About the right edge's middle, anticlockwise |
| `scaleEffect(x: 2, anchor: .leading)` and `anchor: UnitPoint(x: 0, y: 0.5)` | Grows to the right | Grows to the left: a unit point's x counts from the right edge, named or not |
| `transformEffect(rotation 0.4)`, a `GeometryEffect` returning a rotation and a translation | About the top left corner | About the top right corner, the other way |
| `rotation3DEffect(…, anchor: .leading, perspective:)`, a `projectionEffect` with perspective terms | | The mirror image of the left-to-right picture, about the mirrored anchor |
| `Image(systemName: "arrow.right").rotationEffect(45°)` | Points down and right | Points up and right: the turn mirrors, the symbol does not |
| `shadow(x: 8)` | Shadow to the right | Shadow to the right (not mirrored) |

Presses map back through the mirrored effect. A left-to-right island inside a right-to-left
layout applies its effects as written.

A shape modifier follows its shape's `layoutDirectionBehavior` instead. SwiftUI's own values
(read from the framework): `Rectangle`, `RoundedRectangle`, `Circle`, `Ellipse` and `Capsule`
are `.fixed`, and so is a trim, offset, rotation, scale, inset, size, transform or stroke of
one; `UnevenRoundedRectangle`, `Path`, `ContainerRelativeShape`, `ButtonBorderShape`, a custom
shape, `AnyShape` (of any shape) and the boolean operations mirror. So
`Rectangle().offset(x: 10)` moves right and `Circle().trim(from: 0, to: 0.25)` stays the
bottom right quarter in a right-to-left layout, while the same modifiers on a custom shape
or on `AnyShape(Rectangle().offset(x: 10))` mirror.

## Not yet covered

Effects on ghosts other than scale. In the Canvas2D painter a projection group's layer is the
size of the canvas, so a part of the view outside the canvas is not in it even where the
projection would bring it in. PDF output draws a projected group unprojected.

## `visualEffect` measured (macOS 27.0.1, `effects/visual-effect`, 2026-12-25)

Sixteen 48 × 32 two-coloured tiles, each with one closure: `offset`, `scaleEffect` about the
centre and about `.topLeading`, `rotationEffect` about the centre and about `.bottomTrailing`,
a scale then a move and a move then a scale, a move by a quarter of the proxy's size,
`opacity`, `brightness`, `contrast`, `saturation`, `grayscale`, `hueRotation`, `blur` and
`rotation3DEffect`. Every probe keeps the tile's frame, and our picture differs from SwiftUI's
in 0.10 % of pixels in the CoreGraphics painter.

The fixture renders offscreen (`rendersOffscreen`): SwiftUI applies a visual effect on the
view's layer, and the window capture the other fixtures use (`cacheDisplay`) leaves the colour
effects, the blur and the turn in space out and draws a second copy of a moved tile at the
window's origin. `scrollTransition` is not measured.

## Forms (macOS 27.0.1, `transform/forms`, 2026-12-26)

Captured twice, identical, through SwiftUI's rasteriser. All eighteen cells matched as they
were (Tier A exact, Tier C 0.03 %): flips (a scale of -1 along x, along y about the top), a
scale of zero (nothing drawn, the background stays), `scaleEffect(_: CGSize, anchor:)`, a
turn about a unit point that is no corner, a half turn, a turn then an offset against an
offset then a turn, three chained effects about one corner, a shear and a turn through
`transformEffect` (about the origin), `offset(_: CGSize)`, a scale inside and outside
`clipped()`, a background inside a scale, a shadow under a quarter turn (it turns with the
view), a scaled stroke (the line scales too) and a turned gradient.

The window capture (`cacheDisplay`) draws the shadow of the turned view on the opposite
side; the rasteriser, which is SwiftUI's own drawing, has it where the turn puts it, so the
golden is the rasterised picture.
