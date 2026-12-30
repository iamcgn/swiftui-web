# Gradient, LinearGradient, RadialGradient, AngularGradient, EllipticalGradient, MeshGradient

Apple docs: [Gradient](https://developer.apple.com/documentation/swiftui/gradient),
[LinearGradient](https://developer.apple.com/documentation/swiftui/lineargradient),
[RadialGradient](https://developer.apple.com/documentation/swiftui/radialgradient),
[AngularGradient](https://developer.apple.com/documentation/swiftui/angulargradient),
[EllipticalGradient](https://developer.apple.com/documentation/swiftui/ellipticalgradient),
[MeshGradient](https://developer.apple.com/documentation/swiftui/meshgradient).

## API surface

| API | Notes |
|---|---|
| `Gradient(colors:)`, `Gradient(stops:)`, `Gradient.Stop` | implemented |
| `LinearGradient(gradient:/colors:/stops:, startPoint:endPoint:)`, `RadialGradient(…, center:startRadius:endRadius:)`, `AngularGradient(…, center:startAngle:endAngle:)`, `AngularGradient(…, center:angle:)` | implemented; `.linearGradient/.radialGradient/.angularGradient/.conicGradient` shorthands too |
| Gradients as fills, strokes, `strokeBorder` and `background(_:)` of shapes | implemented |
| `foregroundStyle(gradient)` on text | implemented 2026-09-04: the text's runs without a colour of their own draw through `drawTextGradient` (op 17: the painter draws the text into an offscreen the size of its ink and fills the gradient through it with `source-in`); the gradient spans the text's frame |
| `GraphicsContext.Shading.linearGradient/radialGradient/conicGradient/style(_:)`, `GradientOptions` | implemented 2026-09-04: points and radii follow the context's transform, a gradient style resolves against the path's bounds; options as measured (below) |
| `HierarchicalShapeStyle` (`.primary` … `.quinary`) in `foregroundStyle` | implemented 2026-09-04: `.primary` keeps the inherited style (a red text stays red under `.primary`, `gradient/text` `hierarchical`), lower levels leave 50 / 25 / 18 / 18 % of an inherited colour, the quaternary and quinary alike, and `Color.red.secondary` and its like the same (measured on macOS 27.0.1, `gradient/hierarchy`, 2026-12-25, captured twice, identical: red and blue at alphas 128, 64, 46, 46 of 255); with no colour inherited the levels are the label colours, black at 85 / 50 / 26 / 10 / 5 % (216, 127, 66, 25, 12). Before, the levels were 50 / 35 / 25 / 18 % of either. In the dark appearance the label is white at 85 / 55 / 25 / 10 / 5 % (`gradient/hierarchy-dark`: 216, 140, 63, 25, 12 of 255) and the levels over a colour keep their shares. On iOS 27.2 (`ios/drawing/hierarchy`, `ios/dark/hierarchy`, captured twice, identical) the levels over a colour take the same shares (128, 64, 46, 46), and with none inherited the label is (60, 60, 67) at 60 / 30 / 18 / 9 %, or (235, 235, 245) at 60 / 30 / 16 / 8 % in the dark; the quinary was the quaternary's 18 % before. All four goldens 0.00 % of pixels off |
| `EllipticalGradient(gradient:/colors:/stops:, center:startRadiusFraction:endRadiusFraction:)`, `.ellipticalGradient` shorthands | implemented 2026-10-11: the radii are fractions of the bounds' width and height (display kind `elliptical`: a radial gradient in a space squashed about the centre; Canvas2D strokes and text take the circle of the horizontal radius) |
| `MeshGradient(width:height:points:/bezierPoints:/locations:, colors:, background:smoothsColors:colorSpace:)`, `MeshGradient.BezierPoint`, `.Locations`, `.Colors`, `Gradient.ColorSpace` (`.device`, `.perceptual`) | implemented 2026-10-11: rasterised at the paint scale (`MeshRasterizer`) and drawn as a bitmap inside the shape's clip (display op `drawBitmap`); Bézier points use their positions (control points derived); not animatable yet; in text it falls back to a linear gradient of the first row |
| `ShapeStyle.in(_:)`, `ShapeStyle.opacity(_:)`, `.secondary` … `.quinary` on a gradient, `AnyShapeStyle` | implemented 2026-10-11 (`_ModifiedGradientStyle`): `in` resolves the gradient against the rect in the view's space, the others multiply the stops' alpha (0.5 / 0.25 / 0.18 / 0.18, measured) |
| Gradients on symbols and template images | implemented 2026-10-11: a symbol's paths fill and stroke with the foreground gradient over its frame; a template image's `ImageDraw.tintGradient` fills its alpha through the gradient (painters: Canvas2D `source-in`, CoreGraphics transparency layer) |
| `GradientOptions.repeat` / `.mirror` / `.linearColor` on Canvas shadings | measured on macOS 27.0.1 (`canvas/gradient-options`, 2026-12-25, captured twice, identical): `.linearColor` mixes the colours in linear sRGB (halfway from system red to system green is 190, 150, 76); with no option a gradient shading mixes in sRGB as given (153, 128, 75, the mean of the two), not perceptually as a view's gradient does; `.repeat` and `.mirror` change nothing on linear, radial or conic shadings, alone or together. Before, a plain shading was mixed perceptually and `.linearColor` did nothing (10.90 % of the picture off; 1.30 % now). Not measured: a gradient given as `.style(_:)`, which keeps the view's mix On an iPhone (iOS 27.2, `ios/drawing/gradient-options`, 2026-12-28, captured twice, identical; 27.89 % before, 0.09 % now) both work for linear and radial shadings: `.repeat` starts the gradient again past its end and before its start (a radial one inwards too), `.mirror` runs every other period backwards, also when combined with `.repeat`; a conic shading is unchanged. Not measured: a shading under a transform that is not a rotation or a scale. |

## Behaviour

A gradient style conforms to `_GradientStyle` and resolves, for the shape's absolute bounds, to
a `DisplayGradient` (linear start/end points, radial centre and radii, angular centre and start
angle, plus stops). The shape paint paths (`_ShapeView`, `FillShapeView`, `StrokeShapeView`,
`StrokeBorderShapeView`) check for a gradient style before resolving a colour and emit
`fillGradient`/`strokeGradient` (display ops 15 and 16), which Canvas2D paints with
`createLinearGradient`, `createRadialGradient` and `createConicGradient` (whose start angle and
clockwise direction match SwiftUI's angular gradient: red at the trailing edge, then down).

Blending: Apple's pixels put the midpoint of a red → blue gradient at (170, 121, 168); sRGB
blending gives (128, 96, 158) and Oklab (172, 121, 168), so `Gradient.resolvedStops` expands
every pair of stops into eight sub-stops interpolated in Oklab (`_Oklab`, with series
`_log`/`_pow`/`_cbrt` on wasm) that the painter joins with short sRGB segments. A partial angular
sweep compresses its stops into the sweep and holds the end colour to a full turn.

## Measured (macOS 26.2, `gradient/basic`, 2026-09-03)

| Property | Value | Probe |
|---|---|---|
| Layout | gradients do not affect frames (the shapes keep their frames) | all probes |
| Blend space | Oklab: red → blue samples at 0.075…0.925 within a few units of Apple's (sRGB blending was 3.2 % of pixels off) | pixels of `linear` |
| Angular start | at the trailing edge, clockwise (red right, yellow bottom, green left, blue top) | pixels of `angular` |
| Stops | a 0/0.25/1 yellow–green–black gradient keeps its knee at a quarter | pixels of `stops` |

## Verification (2026-09-03)

Tier A: `gradient/basic` and `gradient/text` exact. Tier B 2/2 in all three browsers (`basic` ≤ 0.08 %;
`text` 0.63 % Chromium, 0.01 % WebKit, 0.54 % Firefox: the text's own anti-aliasing under the gradient). `GradientTests` cover the gradient geometry of fills and strokes, the Oklab
midpoint, evenly spaced colours and partial sweeps. wasm js tests pass.

## Corners (sw-gradients, macOS 26.6, 2026-10-11)

Measured on `NSHostingView` renders and pinned by `gradient/corners`:

| Property | Value |
|---|---|
| `EllipticalGradient` radii | `endRadiusFraction` 0.5 touches all four edges of a 200 × 100 box (rx = 100, ry = 50); `startRadiusFraction` 0.25 holds the first colour to x 50…150; the blend is perceptual like the other gradients (the midpoint matches the linear gradient's) |
| `MeshGradient` colours | blended in device sRGB by default; `.perceptual` blends in Oklab. A cell whose sides are straight and evenly walked (every cell of an even grid, a 2 × 2 mesh) is two flat triangles cut from its first corner to its last: a red / blue / yellow / green mesh is (153, 128, 75) at its centre, the mean of red and green, and black, white, black over an even 3 × 3 grid is a straight ramp whether `smoothsColors` is set or not. That is a Mac's renderer (macOS 27.0.1); an iPhone's (iOS 27.2, `ios/drawing/mesh-forms`, `ios/drawing/gradient-corners`) divides an even cell like any other: the 2 × 2 mesh is bilinear, (141, 150, 101) at its centre, and the smooth ramp eases |
| `MeshGradient` shape | measured 2026-12-28 on macOS 27.0.1 and iOS 27.2 (`gradient/mesh-forms`, `ios/drawing/mesh-forms`, each captured twice, identical; the two systems draw the same pixels in cells that are not even). A cell is a Coons patch over its four sides, each a cubic: at the end of a line of points the side leaves along the segment, and at a point inside a line it leaves in the direction halfway between the two segments' with that side's segment as its length, so a straight line of points is walked evenly (a top edge with its middle point at 0.3 is linear on both sides) and a moved centre bends the cells around it. Smooth colours are the same patch over colour curves whose slope at a vertex is nothing at a line's ends and where the colour turns back, and otherwise the mean of the two differences held to three times the smaller (black, black, white eases from the middle; a ramp is 0.378 of the way to its middle colour halfway there); unsmoothed colours are bilinear in the cell. Ours was a bicubic surface with Catmull-Rom tangents for points and colours: `gradient/corners` 0.85 % before, 0.31 % now with its mesh within 2 levels (the rest is the elliptical and framed gradients, below); `gradient/mesh-forms` 0.00 % |
| `gradient.opacity(0.5)` | every stop at alpha 0.5 |
| `gradient.secondary` / `.tertiary` / `.quaternary` / `.quinary` | alpha 0.5 / 0.25 / 0.18 / 0.18; `.secondary.opacity(0.5)` is 0.25 |
| `gradient.in(CGRect(x: 50, y: 0, width: 100, height: 20))` in a 200 wide view | the first colour to x 50, the last from x 150: the rect is the gradient's frame, in the view's coordinates |
| `foregroundStyle(gradient)` on `Image(systemName:)` and a template image | the gradient spans the image's frame (the midpoint colour at the frame's centre) |

The mesh raster: each cell is split into two-pixel steps, the surface and colours evaluated on
the lattice, every small quad drawn as two Gouraud triangles into a straight-alpha RGBA bitmap
of the shape's bounds at the paint scale; the bitmap crosses to the Canvas2D painter as a
`Uint8ClampedArray` side table (`ImageData` → `OffscreenCanvas` → `drawImage`, so clips and
transforms apply) and to CoreGraphics as a `CGImage`. The last eight rasters are cached by
their description, size and scale.

## A colour's gradient (macOS 27.0.1, `gradient/color-gradient`, 2026-12-26)

`Color.gradient` was a guess here (the colour mixed 15 % with white at the top). Measured from
SwiftUI through `ImageRenderer`, 400 random colours and 40 greys, a 200 pt column each; a
straight-line model fits every unclipped channel within 0.6 of 255:

| The colour's luma (0.2126 r + 0.7152 g + 0.0722 b on the encoded components) | The gradient |
|---|---|
| under 0.25 | from a lighter colour at the top to the colour itself 70 % of the way down, the colour from there on; lighter: each channel plus 0.2, less 0.16 of the luma and 0.04 of the channel |
| 0.25 to 0.5 | the same, the lighter colour plus 0.25, less 0.15 of the luma and 0.10 of the channel |
| 0.5 to 0.75 | the same, plus 0.3, less 0.14 of the luma and 0.16 of the channel |
| from 0.75 | the colour itself down to 30 %, then to a darker colour at the bottom: each channel less 0.175 of the luma, plus 0.075 of the channel |

The stops are mixed in sRGB (black's column is a straight ramp from 51 to 0), the alpha is the
colour's, and the gradient spans the shape's bounds top to bottom whatever its size. In the
dark appearance the same rule runs on the colour as it resolves there. The fixture (system and
plain colours, other shapes, a stroke, faded, dark; captured twice, identical): native pixels
0.03 %. Not measured: on iOS.

In the other gradient kinds (macOS 27.0.1, `gradient/color-gradient-kinds`, 2026-12-27,
captured twice, identical): `.linearGradient`, `.radialGradient`, `.ellipticalGradient`,
`.angularGradient` and `.conicGradient` made from a colour's gradient run through the same
stops, so a radial one is lighter at its centre (a light colour: darker at its rim) and an
angular one where it starts. Ours drew the flat colour there (4.43 % of the fixture's pixels
off); now 0.05 %. `colorSpace(.perceptual)` and `.device` on a colour's gradient change no
pixel past the tolerance in the cells measured (red top to bottom, blue across and radial).

## Colour spaces (macOS 27.0.1, `gradient/color-space`, 2026-12-26)

With no space named and with `.perceptual` a gradient is the same picture (the Oklab mix above).
`colorSpace(.device)` mixes the stops in sRGB as they stand: black to white is 32, 64, 96 …
at each eighth where the perceptual one is 7, 34, 65, 100, 136, 174, 214; red to blue passes
(127, 0, 128) where the perceptual one passes (140, 83, 163). Ours ignored the space; it is
now kept on the gradient, for the linear, radial, elliptical and conic styles made from an
`AnyGradient` and for the gradient used as a style.

The fixture is captured through SwiftUI's rasteriser. A window on this Mac's display mixes
the stops in the display's colour space (black to white in the device space read 43, 115, 174,
230 in the window's capture against 32, 96, 159, 223 from the rasteriser, and pure red came
back as 255, 38, 0), so a window capture of a gradient depends on the monitor.

## Angular gradients in the CoreGraphics painter (2026-12-26)

The native painter draws a sweep as 256 wedges. Drawn antialiased, each wedge was part-covered
along both edges and the ground showed through between neighbours: a moiré over the whole
sweep and a paler picture. The wedges are now drawn without antialiasing inside the shape's
antialiased clip. Native pixels: `gradient/basic` 1.29 % to 0.02 %, `canvas/gradient-options`
1.30 % to 0.04 %, `gradient/text` 1.05 % to 0.42 %. The browser painters were not affected.

## Angles, radii and stops out of the ordinary (macOS 27.0.1, `gradient/forms`, 2026-12-27)

Eighteen 60 × 44 tiles, captured twice, identical. Tier C 8.04 % before, 0.10 % after.

| Case | Measured | Ours before |
|---|---|---|
| An angular gradient from 0° to 180° | the gradient over the half turn; the rest is halved: the quarter after the end keeps the end's colour, the quarter before the start the start's | the whole rest in the end's colour |
| From 90° to 270° | the same, the switch at 0° | the same fault |
| From 180° to 90° (the end before the start) | the sweep runs backwards from the start: the first colour at 180°, the last at 90°, the rest halved at 315° | the gradient spread over the other three quarters |
| From 0° to 540° | the last turn shows: the gradient from a third of its way at 180° round to its end at 180° | the first turn |
| A conic gradient at an angle, an angular one off centre | as ours | the same |
| Radial: a start radius, a centre off the middle, an end radius smaller than the start, both radii zero; elliptical: radius fractions, a centre off the middle | as ours | the same |
| Linear: points beyond the unit square, both points equal, stops out of order (sorted), two stops at one location, stops within 0.25 to 0.75, one colour | as ours | the same |

An end before the start is resolved as the same sweep from the end with the stops reversed
(`AngularGradient._resolveGradient`).

Sweeps of nothing and of more than a turn (macOS 27.0.1, `gradient/angular-sweeps`,
2026-12-27, twelve tiles, captured twice, identical). Before 19.29 % of pixels, now 0.34 %.

| Case | Measured | Ours before |
|---|---|---|
| A start and an end at one angle (0°, 90°) | two flat halves: the half turn after the angle is the first colour, the half before it the last | the whole gradient over a turn |
| Forwards by two and a half turns, three turns, two turns from 30°, a turn and a quarter | the last turn before the end shows | the same |
| Exactly one turn from 45°, backwards one turn (360° to 0°) | the whole gradient, backwards with its colours the other way round | the same |
| Backwards by a turn and a quarter, two turns, two and a half | the last turn before the end shows, as forwards: for 0° to -450° the seam is at -90° | the first turn, the seam at the start |
| A sweep of one degree | the two halves of a partial sweep: the last colour after it, the first before | the same |

On an iPhone (iOS 27.2, `ios/drawing/angular-sweeps`, `ios/drawing/gradient-forms`, the same
views, 2026-12-28, each captured twice, identical) five things differ from the Mac:

| Case | iOS 27.2 | Ours before (the Mac's rule) |
|---|---|---|
| An angular gradient in a shape that is not square | drawn in the shape's unit square and stretched with it: 45° points at the corner of a 60 × 44 tile (36.3° on the screen), and the colours 20 pt along and 14.67 down from the centre are the Mac's 15 along and 15 down | even in the angle on the screen |
| An end before the start (180° to 90°, 360° to 0°, 0° to -450°, -720°, -900°) | no gradient: the angles between the two are the first colour, the rest is halved, the last colour after the start and the first before the end; a turn or more backwards is the first colour all round | the reversed sweep from the end; the last turn |
| A start and an end at one angle | the last colour for the half turn after it, the first before it (as a sweep of one degree) | the other way round |
| Linear stops out of order (red at 0.8, yellow at 0.2, blue at 0.5) | kept in their order, a stop before the one ahead of it moved up to it: red to 0.8, blue after | sorted |
| A linear gradient from a point to the same point | the last colour over the whole shape | the first colour left of it, the last right |

Forward sweeps of more than a turn, radial and elliptical gradients and the other linear
cases are as on a Mac. Ours: angular-sweeps 28.84 to 0.25 % of pixels, gradient-forms 8.43 to
0.17 %. The stretch is made by moving the stops (64 to a turn) to where their angles land;
the painters are unchanged. Not measured on an iPhone: a `Canvas` conic shading (it has no
shape to stretch with; unchanged), an angular gradient on text.

## Not yet covered

A known difference, measured and not explained (macOS 27.0.1, 2026-12-28, a 200 pt red to blue
bar captured twice): the Mac's blend agrees with the Oklab mix used here at the ends and at the
midpoint (171, 121, 168) but leaves it in between, by up to 12 levels of green in the first half
(88 against 100 a quarter of the way) and up to 22 of red in the second (101 against 118 at
three quarters); linear, radial, elliptical, framed and type-erased gradients all do the same,
and three colours do it between each pair. iOS 27.2 follows the Oklab mix to 1 to 3 levels
(`ios/drawing/gradient-corners`). Neither a straight sRGB or linear-light run between Oklab
knots nor CIELAB reproduces the Mac's curve. No fixture fails by it (`gradient/corners` reads
0.31 % with it).

A second one, measured with the cause unknown (2026-12-29): in some of the captures a gradient's flat
end is a few levels off the colour given for it. In `ios/drawing/gradient-forms` blue is (6, 136, 254)
to (9, 137, 253) where the colour is (0, 136, 255); in `gradient/color-gradient` the last colour of a
purple circle is (203, 53, 224) where it is (203, 48, 224), and three more tiles differ by up to 12
levels of one channel. The same gradients drawn by Apple's `ImageRenderer` on macOS end exactly on the
colour, or a level off for `Color.gradient`, on rectangles, circles, capsules and rounded rectangles.
Ours ends on the colour; nothing is fitted to the captures. The two fixtures read 0.17 % and stay
within tolerance.

Animating a mesh's points or colours, Bézier control points on mesh vertices (positions only),
mesh gradients in text (a linear fallback), elliptical gradients on Canvas2D strokes and text
(the horizontal circle), repeating/mirrored canvas gradients, the exact perceptual space Apple
uses (Oklab is within a few units, not identical).
