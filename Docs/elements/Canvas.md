# Canvas, GraphicsContext

Apple docs: [Canvas](https://developer.apple.com/documentation/swiftui/canvas),
[GraphicsContext](https://developer.apple.com/documentation/swiftui/graphicscontext).

## API surface

| API | Notes |
|---|---|
| `Canvas(opaque:colorMode:rendersAsynchronously:renderer:)`, with `symbols:` | implemented (the flags are stored; `rendersAsynchronously` changes nothing here); the `symbols` views are mounted under the canvas and resolved by tag (2026-10-04) |
| `GraphicsContext.fill(_:with:style:)`, `stroke(_:with:lineWidth:)`, `stroke(_:with:style:)` | implemented |
| `draw(Text, at:anchor:)`, `draw(Text, in:)`, `resolve(Text)`, `ResolvedText.measure(in:)`/`firstBaseline(in:)` | implemented (text uses the environment's font and colour; `draw(in:)` wraps at the rect's width from its top leading corner, as Apple does) |
| `transform`, `translateBy`, `scaleBy`, `rotate(by:)`, `concatenate` | implemented (paths are transformed before recording; text rotation uses the display list's new `concat` op) |
| `opacity`, `clip(to:style:options:)`, `clipBoundingRect` | implemented; `ClipOptions.inverse` keeps the drawing outside the path (2026-12-23, `canvas/clip-inverse`) |
| `drawLayer(content:)` | implemented (2026-12-23, `canvas/draw-layer`): the closure's drawing is one layer, composited through the context's opacity, clips, layer masks, filters and blend mode once |
| `blendMode` | implemented (2026-10-04): each operation composites in a `beginBlend` group over its bounds (`canvas/images`: yellow over cyan multiplied to green) |
| `Shading.color`, `.foreground`, `.backgroundStyle`, `.linearGradient`, `.radialGradient`, `.conicGradient`, `.style(_:)` | implemented (gradients since 2026-09-04, `Docs/elements/Gradient.md`) |
| `Shading.tiledImage(_:origin:sourceRect:scale:)` | implemented: a catalog image tiled from the origin at the scale across the path's bounds, clipped to the path; a `sourceRect` repeats that part of the image (2026-12-23, `canvas/tiled-source`, below) |
| `draw(Image, in:)`, `draw(Image, at:anchor:)`, `resolve(Image)`, `ResolvedImage` (`size`, `baseline`, `shading` as a tint) | implemented: the image's node (catalog images, symbol stand-ins, recordings) is laid out in the rect and painted through the context's transform, clips and effects |
| `resolveSymbol(id:)`, `ResolvedSymbol` (`size`), `draw(_ symbol, at:anchor:)`, `draw(_ symbol, in:)` | implemented: the tagged `symbols` child (a `ForEach` id stands in for a missing tag), painted at its ideal size or resized |
| `addFilter(_:options:)`, `Filter.blur`, `.shadow`, `.colorMatrix`, `.colorMultiply`, `.grayscale`, `.saturation`, `.brightness`, `.contrast`, `.colorInvert`, `.hueRotation`, `.luminanceToAlpha` | implemented: filters wrap each later operation on its own (`beginFilter`/`beginShadow` groups), the filter added last innermost; `FilterOptions`, `BlurOptions`, `ShadowOptions` accepted |
| `Filter.alphaThreshold(min:max:color:)` | implemented (2026-12-23, `canvas/alpha-threshold`): the colour where the operation's alpha is in range, through a colour matrix group; a `max` under 1 draws the operation twice (the cut at `min` under a mask without the cut at `max`) |
| `GraphicsContext.BlendMode` (Core Graphics' 28 modes) | implemented (2026-12-10): the modes a view's `blendMode` has composite exactly; the Porter-Duff operators composite as Core Graphics' do (2026-12-23, `canvas/porter-duff`, below) |
| `clipToLayer(opacity:options:content:)` | implemented (2026-12-10): the layer `content` draws becomes a mask (`beginMask`) around each later operation, at `opacity`; with `ClipOptions.inverse` the mask is the operation's box with the layer erased from it (2026-12-23, `canvas/clip-layer`) |
| `Filter.projectionTransform`, `.colorShader`, `.distortionShader`, `.layerShader` | projection: the affine part wraps each later operation in a `concat`; the shader filters are accepted without effect (shaders don't run in a browser) |
| `Shading.meshGradient`, `.palette`, `.shader(_:bounds:)`, `.backdrop` | a mesh fills as a mesh style; a palette fills with its first shading; a shader fills as a shader style; the backdrop fills with nothing (a canvas records, it doesn't read pixels back) |
| `ResolvedText.shading`, `lastBaseline(in:)` | implemented: a shading other than `.foreground` replaces the runs' colours |
| `ColorMatrix` `init()`, `r1`...`a5` | implemented: the identity matrix and its named entries |
| `withCGContext` | Apple platforms only: a scratch Core Graphics context the canvas's size whose drawing is not shown (the web has no Core Graphics) |
| Invalidation | a state read inside the renderer repaints the canvas when it changes (the renderer runs under observation tracking) |

## Behaviour

`CanvasNode` is a `LeafNode` sized like `Color` (fills its proposal, 10 pt when unspecified).
At paint time it creates a `_GraphicsRecorder` (its own display list, the canvas's environment
and the runtime's text engine), a `GraphicsContext` translated to the canvas's absolute origin,
runs the renderer and splices the recorded commands into the frame's list between a
`save`/`clipRect(bounds)` and a `restore`. Copies of a `GraphicsContext` share the recorder but
carry their own transform, opacity and clips: a fill or stroke applies `path.applying(transform)`
(stroke widths scaled by the transform's scale), wraps itself in `beginGroup(opacity)` when
translucent and in `save`/`clipPath`/`restore` when clipped; text lays out through the engine
like `TextNode` and is offset by a translation-only transform, otherwise drawn inside
`save`/`concat(transform)`/`restore`. `DisplayCommand.concat` (op 14) is new: Canvas2D applies
it with `ctx.transform`.

## Measured (macOS 26.2, `canvas/basic`, `canvas/sizing`, 2026-09-03)

| Property | Value | Probe |
|---|---|---|
| Sizing | a canvas is flexible: it fills the width of its stack and takes the height its stack leaves (320 × 158 under a 16 pt text with 8 pt gaps); a frame sizes it | `fill` (0, 24, 320, 158), `framed` (120, 190, 80, 50) |
| Drawing | pixels within 0.11 % (Chromium) / 0.03 % (WebKit) of Apple's for fills, an ellipse, a 3 pt stroked path, text centred at a point, text from a rect's corner, a translated and rotated square, a 50 % fill and an ellipse clip | `canvas/basic` pixels |
| Text placement | `draw(_:at:anchor: .center)` centres the text's frame on the point; `draw(_:in:)` starts at the rect's top leading corner | pixels ("Canvas" centred at 40, 80; "Corner" at 100, 70) |

## Porter-Duff blend modes (macOS 27.0.1, `canvas/porter-duff`, 2026-12-23)

Each cell is a blue square, then a red circle over its right half drawn with the mode, opaque in
rows 0 and 1 and at half alpha in rows 2 and 3. Sampled in the square alone, in the overlap, in
the circle alone, and in the square's corner beside the circle (inside the circle's box).

| Mode | Overlap, opaque source | Circle alone | Overlap, half-alpha source |
|---|---|---|---|
| `clear` | erased | erased | erased whole (alpha 0), whatever the source's alpha |
| `copy` | red | red | red at alpha 128, the blue gone |
| `sourceIn` | red | nothing | red at alpha 128, the blue gone |
| `sourceOut` | erased | red | erased |
| `sourceAtop` | red | nothing | red over blue, opaque (128, 96, 157) |
| `destinationOver` | blue | red | blue |
| `destinationIn` | blue | nothing | blue at alpha 128 |
| `destinationOut` | erased | nothing | blue at alpha 127 |
| `destinationAtop` | blue | red | blue at alpha 128 |
| `xor` | erased | red | blue at alpha 127 |

- **Inside the shape only.** In every mode the square outside the circle is untouched, also
  inside the circle's bounding box: `copy` and `destinationIn` do not clear around the shape.
- **The destination is the canvas.** `sourceIn` and `sourceAtop` draw nothing where the canvas
  is empty, though the window under it is opaque. Inside a `drawLayer` the destination is the
  layer's drawing (row 4: a grey bar under the layer is not part of it).

Here each of the six operators is a display-list blend mode with the painters' own operator
(Canvas2D's composite operations, WebGL blend functions over premultiplied colours, Core
Graphics' blend modes, cairo's operators). A blend group in `copy`, `sourceIn`, `sourceOut`,
`destinationIn` or `destinationAtop` composites over the whole of its bounds, since those change
the destination where the source is clear; a fill or stroke is confined to its shape by a clip
around the group, the colour filling the shape's box inside it. `clear` is `destinationOut` with
an opaque source. A canvas that uses any of these paints in a group of its own, so the views
under it are not its destination. Tier A exact; Tier C 0.00 %; Tier B in Chromium 0.18 % with
the Canvas2D painter and 0.15 % with the WebGL painter; the Cairo painter's groups are checked
by pixels in `CairoPorterDuffTests`.

## Blend modes on gradients, images and text (macOS 27.0.1, `canvas/blend-sources`, 2026-12-25)

The canvas is tiled with blue and green cells, then each cell draws a source with `clear`,
`copy`, `sourceIn`, `destinationOut` and `destinationIn`. Captured twice, identical.

| Source | Measured |
|---|---|
| A circle filled with a gradient from red to clear | `clear` erases the whole circle, whatever the gradient's alpha; the others take the gradient's alpha point by point, inside the circle only |
| A template symbol drawn `in:` a rectangle | `clear` erases the whole rectangle; `copy`, `sourceIn` and `destinationIn` work on the rectangle (its corners become clear); `destinationOut` erases by the symbol's alpha; a copied symbol keeps the label colour's alpha (216 of 255) |
| A line of text drawn `at:` a point | the modes that change the canvas where the source is clear work on a box much larger than the text: per line, two font sizes above and below the baseline (a square of four sizes for a short word: 40, 68, 96 and 160 pt at 10, 17, 24 and 40 pt), one size before the first glyph and 2.23 sizes past the last glyph's origin (a probe with a long line and two lines); `clear` erases that whole box; `destinationOut` erases by the glyphs |

Ours follows each row. The text's far edge is taken 1.66 sizes past the line's end (the
advance of a middling glyph), so it is off by the difference for a narrow or wide last glyph;
with the probe's texts the box agreed within a point. Found on the way: a filled symbol in a
translucent colour (macOS's label colour) drew its edge darker than its inside, the stand-in's
fill and stroke overlapping; they are now drawn opaque in one layer faded together. Tier A
exact; Tier C 1.17 % (the symbol stand-in's shape; 9.26 % before).

## A blend mode with opacity, filters and masks (macOS 27.0.1, `canvas/blend-effects`, 2026-12-23)

Yellow drawn with `multiply` over a cyan square (row 0) and other modes over a blue one (row 1).

| Combination | SwiftUI | Probe |
|---|---|---|
| `multiply`, context opacity 0.5 | the multiplied result at half strength: (0, 255, 127) in the overlap, yellow at alpha 128 beside it | cell (0, 0) |
| `multiply`, blur 3 | the blurred yellow is multiplied: green with a soft edge in the overlap | cell (1, 0) |
| `multiply`, grayscale | the grey of yellow (237) is multiplied over the cyan: (0, 237, 237) | cell (2, 0) |
| `multiply`, shadow | the shadow is multiplied too: system red over cyan is (0, 56, 60) | cell (3, 0) |
| `multiply`, `clipToLayer` | multiplied inside the layer's ellipse only | cell (4, 0) |
| `destinationOut`, opacity 0.5 | the blue under the shape at alpha 127 | cell (0, 1) |
| `destinationOut`, blur 3 | a hole with a soft edge | cell (1, 1) |
| `copy`, opacity 0.5 | red at alpha 128 in the shape, the blue under it gone | cell (2, 1) |
| `plusLighter`, blur 3 | the blurred red added to the blue | cell (3, 1) |

The operation is finished first (its filters, the layer masks, the context's opacity) and the
result is blended with the canvas. Here the blend group is therefore the outermost group of an
operation, inside its clips. Before 2026-12-23 it was the innermost, where it blended with the
empty layer of the opacity, mask or filter group around it: no blend at all. A fill or stroke
under a filter is not confined to its shape for the modes that change the canvas where the
source is clear (not measured: `copy` with a blur). Tier A exact; Tier C 0.00 %; Tier B in
Chromium 0.03 % with the Canvas2D and the WebGL painter.

## Images, symbols and filters (macOS 26.6, `canvas/images`, 2026-10-04)

A catalog image in a 60 × 40 rect and at its own size, a `star.fill` symbol (the stand-in
glyph), a text and a colour drawn as resolved symbols, two fills multiplied, a blurred ellipse,
a shadowed and a greyscaled rect, and a tiled image at half scale: Tier A exact, Tier C 0.56 %
(the symbol glyph and the blur's spread differ a little). `CanvasImagesTests` cover the symbol
and effect groups, the catalog lookups and the renderer's observation.

## A tiled image's source rectangle (macOS 27.0.1, `canvas/tiled-source`, 2026-12-23)

The 64 × 40 pt swatch (a 2 pt dark border around four 30 × 18 quarters) tiled over 70 × 50 cells
from each cell's corner; runs of colour read along a row and a column of each.

| `sourceRect` | SwiftUI | Probe |
|---|---|---|
| (0, 0, 0.5, 0.5) | 32 × 20 tiles of the top-left quarter: border 2, red 30, repeated | cell (1, 0) |
| (0.5, 0.5, 0.5, 0.5) | 32 × 20 tiles of the bottom-right quarter: yellow 30, border 2 | cell (2, 0) |
| (0.25, 0, 0.5, 1), scale 0.5 | 16 × 20 tiles; the row starts green 8, red 8: the tiles start 8 pt in, the source's offset in the scaled image, as if the image's own corner sat at the origin | cell (3, 0) |
| (0, 0, 0.5, 1), origin (7, 5) inside the cell | 32 × 40 tiles from the origin, also before it | cell (0, 1) |
| (0.5, 0.5, 1, 1), reaching past the image | 64 × 40 tiles (the rectangle's size), filled by the part inside the image stretched to twice its size: yellow 60, border 4; tiles start at (32, 20) | cell (1, 1) |
| (0, 0, 2, 2) | 128 × 80 tiles, the whole image at twice its size | cell (2, 1) |
| empty | nothing | cell (3, 1) |

Here a source rectangle other than the unit square is drawn tile by tile: the image behind a
clip of the tile's cell, stretched so the part of the source inside the image fills the cell
(at most 4096 tiles; a shading that would take more draws nothing). Tier A exact; Tier C 0.87 %:
with a source that starts halfway down, SwiftUI's tiles sit one device pixel (0.5 pt) higher
than ours (yellow 17.5 where ours is 18), and the half-scale tiles differ by resampling. A wider
sweep (2026-12-30, ten source rectangles at four scales, canvas and `ImagePaint` alike) found the
same shift of a pixel, across too, at some sources from 0.5 on and at none before (0.5 of a half
yes, 0.5 of a quarter no, 0.75 of a quarter yes at scales 1 and 0.75 but not 0.5): no rule was
found, so it is not followed. Tier B
in Chromium 0.71 % with the Canvas2D painter and 0.73 % with the WebGL painter.

## Layer clips (macOS 27.0.1, `canvas/clip-layer`, 2026-12-23)

Fifteen 60 × 40 cells, each filled after one or two `clipToLayer` calls, rendered by SwiftUI 8.

| Property | Value | Probe |
|---|---|---|
| Plain layer | the fill shows with the layer's alpha times `opacity`: an opaque ellipse layer at 0.5 leaves the red at alpha 128 inside it and nothing outside | pixels, cells (0, 0) and (3, 0) |
| `.inverse` | the fill shows with one minus the layer's alpha: clear (alpha 0) under an opaque ellipse layer, whole in the cell's corners | cell (1, 0) |
| `.inverse` with `opacity` | one minus the layer's alpha times `opacity`: an opaque layer at 0.5 and a 50 % black layer at 1 both leave the blue at alpha 127 under the ellipse | cells (2, 0) and (0, 1) |
| Gradient layer | the inverse follows the alpha point by point: a black-to-clear gradient across the cell leaves the red at alpha 9, 66, 128, 193, 248 at x = 2, 15, 30, 45, 58 of 60 | cell (0, 2) |
| Several layers | the masks multiply: a plain ellipse then an inverse bar draws the ellipse without the bar; two inverse bars leave the four corners | cells (2, 1) and (3, 1) |
| Reach | an inverse layer hides nothing it does not cover: a fill beside the layer, and a later fill of the same context elsewhere, are whole | cells (1, 2) and (2, 3) |
| Space | the layer draws in the context's space at the time of the call (a rotated context's layer is rotated with its fill); the context's own `opacity` applies after the mask | cells (0, 3) and (3, 2) |

Here an inverse layer is recorded with ops every painter already has: `beginMask`, a black
`fillRect` over the operation's bounds grown by a point, the layer inside a
`beginBlend(.destinationOut)` group, `beginMasked`. An inverse layer at `opacity` 0 records no
mask. Tier A exact; Tier C (CoreGraphics painter) 0.00 % of the pixels differ; Tier B in
Chromium 0.18 % with the Canvas2D painter and 0.16 % with the WebGL painter; `CairoPainterTests`
paints the same ops through cairo (`inverseLayerMask`).

## Verification (2026-09-03)

Tier A: 2 fixtures exact. Tier B 2/2 in Chromium (≤ 0.11 %) and WebKit (≤ 0.03 %); Firefox 1/2
with the failure the 0.5 pt narrower "Above" (the known hinting class), canvas pixels ≤ 0.08 %.
`CanvasTests` cover canvas-space offsets and clipping, transforms, opacity, clips, rotated text
and flexibility. wasm js tests pass.

## Layers (macOS 27.0.1, `canvas/draw-layer`, 2026-12-23)

Sixteen 60 × 40 cells rendered by SwiftUI 8, each a `drawLayer` under one piece of context state.

| Property | Value | Probe |
|---|---|---|
| Opacity | applied to the finished layer: two overlapping red circles in a layer of a 0.5 context are alpha 128 everywhere, the overlap included; the same fills drawn straight into the context are 128 and 192 in the overlap | cells (0, 0) and (1, 0) |
| Filters | applied to the finished layer: one blur over a blue and a yellow rect, one shadow under two overlapping rects (none of the upper rect on the lower), one greyscale | cells (2, 0), (3, 0), (0, 3), (1, 3) |
| Blend mode | the layer's contents composite normally among themselves, and the layer is multiplied into the canvas | cell (0, 1) |
| Clips and layer masks | cut the finished layer: an ellipse clip, and a `clipToLayer` mask at 0.5 (alpha 128 over the whole union of two circles) | cells (1, 1) and (2, 1) |
| The layer's context | starts with `opacity` 1 and `blendMode` `.normal` whatever the outer context has, with the outer `transform`, and reports the outer `clipBoundingRect` | cell (3, 1): six marks, green for true |
| State set inside | stays inside: an opacity set in the layer multiplies with the outer one (0.5 × 0.5 leaves alpha 64), a filter added in the layer applies to its later drawing only and is gone after it, and a layer in a layer composites the same way | cells (0, 2), (2, 2), (3, 2) |
| Empty and throwing layers | an empty layer draws nothing; what a closure drew before it threw is drawn | cell (3, 3) |

Here `drawLayer` records the closure's commands apart (a context with the transform kept and the
rest reset), takes them out of the list and records them again as one operation over the union
of their bounds, so the opacity group, the clips, the masks and the filter and blend groups each
open once around the whole layer. A context with none of that state draws its layer straight in.
The CoreGraphics painter now paints a mask's content in a transparency layer of its own, as the
Canvas2D, WebGL and Cairo painters already composited it: drawn straight under the mask's clip,
the two circles of cell (2, 1) were each halved and their overlap showed (0.65 % of the pixels).
Tier A exact; Tier C 0.01 %; Tier B in Chromium 0.09 % (Canvas2D) and 0.07 % (WebGL).

## Inverse clips (macOS 27.0.1, `canvas/clip-inverse`, 2026-12-23)

| Property | Value | Probe |
|---|---|---|
| `clip(to:options: .inverse)` | the drawing is kept outside the path's fill, by the path's fill rule (an even-odd ring keeps its middle and its outside) | cells (0, 0), (1, 0) |
| With other clips | intersects with plain clips and with other inverse clips, in either order | cells (2, 0), (3, 0) |
| Space | the path is placed by the transform at the time of the call; a later translation moves the drawing, not the hole | cell (0, 1) |
| Opacity, layers | the context's opacity and a `drawLayer` are cut once, like any clip | cells (1, 1), (2, 1) |
| `clipBoundingRect` | unchanged by an inverse clip: alone it reports what it did before; over a plain clip, the plain clip's box, even when the inverse path covers all of it and nothing can draw | row 2 |

Here an inverse clip is the mask an inverse `clipToLayer` makes, with the path's fill as the
layer. Tier A exact; Tier C 0.00 %; Tier B in Chromium 0.12 % with the Canvas2D and the WebGL
painter.

## Alpha threshold (macOS 27.0.1, `canvas/alpha-threshold`, 2026-12-23)

Sixteen 60 × 40 cells rendered by SwiftUI 8, each one operation under `.alphaThreshold`.

| Property | Value | Probe |
|---|---|---|
| Colour | the output is the filter's colour whatever the drawing's colours are (black by default; a red and a blue rect in one layer are one grey rect), at the colour's own alpha: `.red.opacity(0.5)` over an opaque fill is red at alpha 128 | cells (0, 0), (2, 1), (2, 2) |
| Minimum | a fill at alpha 0.3 under `min: 0.5` draws nothing, one at 0.7 is opaque; a fade from clear to opaque across 60 pt is cut at x = 30 for 0.5, x = 6 for 0.1 and x = 54 for 0.9, by the alpha alone (a white fade cuts at the same place) | cells (1, 0), (2, 0), (3, 0), (0, 3), (1, 3), (2, 3) |
| Maximum | `min: 0.25, max: 0.75` over the same fade paints x = 15 to 45; an opaque fill under `max: 0.6` draws nothing while a 0.4 fill inside it does | cells (0, 1), (3, 3) |
| Edge | hard: one part-covered pixel at 2x across the fade (under 1/120 in alpha), about one along a blurred edge | cells (3, 0), (3, 1) |
| Order | the filter added last applies first: a threshold then a blur added to the context cuts the blurred drawing (two blurred circles in a layer join with a neck; a blurred rect gets round corners), a blur then a threshold blurs the cut shapes | cells (3, 1), (0, 2), (3, 2) |
| Opacity | the context's opacity applies after the filter: an opaque fill in a 0.4 context under `min: 0.5` is drawn, at alpha 102 | cell (1, 2) |
| Each operation | is cut on its own: two fills in one context are two cuts, a `drawLayer` is one | cells (3, 3), (2, 2) |

Here the cut is a colour matrix over straight alpha (`beginFilter`): the colour rows are the
filter's colour and the alpha row is 128 × alpha + 1 − 128 × `min`, clamped, so an alpha equal
to `min` passes whole and the ramp is two 8-bit levels wide. A translucent colour is an opacity
group around the cut. With `max` under 1 the operation is recorded twice: cut at `min`, inside a
mask that is its box with the cut at `max` (128 × alpha − 128 × `max`) erased from it. A filter
group's box takes in the halo of the blurs and shadows inside it (three sigma): a painter filters
a group within its box, so the cut of a blurred shape left an uncut rim in the browser until the
box grew (1.67 % of this fixture). Tier A exact; Tier C 0.30 %; Tier B in Chromium 0.36 % with
the Canvas2D and the WebGL painter (an ellipse's antialiased edge comes out stepped where
SwiftUI's stays smooth, and SwiftUI's cut through a dithered fade is ragged by a pixel). The
Cairo painter leaves filter groups as they are, so under GTK the threshold does not cut yet.

## Strokes, clips and gradients under transforms (macOS 27.0.1, `canvas/stroke-forms`, 2026-12-27)

Eighteen drawings in one canvas, captured twice, identical. Tier C 2.31 % before, 0.09 % after.

| Case | Measured | Ours before |
|---|---|---|
| A 4 pt stroke in a context scaled 2 × 1 | 8 pt on the upright sides, 4 pt on the level ones: the stroke is made in the context's space and transformed | 8 pt all round (the width times the x scale) |
| A dashed 4 pt stroke in a context scaled 1 × 0.5 | 2 pt at the top and bottom, 4 pt at the sides, dashes shortened where they run upright | 4 pt all round |
| A stroke under translate, rotate and a 1.5 × 0.75 scale | 1.5 pt and 3 pt | 3 pt |
| A radial gradient under a 1 × 0.5 scale | an ellipse, as the shape | a circle |
| A stroke under a shear | the same as ours had it on the level and upright sides (4 pt, 5 pt across the slant) | the same |
| Round caps and joins, even-odd fills and clips, a clip in a clip, `concatenate`, a transform set whole, opacity on a copy inside a layer, an inverse clip, gradient strokes, a linear gradient under a scale, a fill that is not antialiased, a stroke of no width | as ours | the same |

Under a scale that differs by axis or a shear, the stroke's outline is transformed and filled
(`GraphicsContext._stroke`); a line width has one value. A radial gradient under an
axis-aligned uneven scale is an elliptical one.

Gradient shadings under transforms (macOS 27.0.1, `canvas/gradient-transforms`, 2026-12-27,
captured twice, identical): radial, conic and linear shadings under a shear across, a shear
down, an uneven scale then a turn, a turn then an uneven scale, a mirror and a plain turn.
The gradient is laid out in the context's space and transformed with it: under a shear or an
uneven scale a radial one's circles are ellipses, a conic one's sweep is slanted, and a
linear one's lines of one colour stay along the context's axes; under a mirror a conic one
sweeps the other way. Ours kept the circle, turned the sweep only, and drew the linear one
between the two transformed points with its lines square to them: 8.39 % of pixels, now
0.30 %. There the fill is drawn inside a `concat` of the context's matrix
(`Shading.followsContext`); under a turn or an even scale it is drawn as before.

Gradient strokes and gradient styles under transforms (macOS 27.0.1, `canvas/gradient-strokes`,
2026-12-27, captured twice, identical): a 6 pt stroke with a linear, a radial and a conic
shading, and a fill with `.style(LinearGradient)`, `.style(RadialGradient)` and
`.style(AngularGradient)`, each under no transform, a shear across, and an uneven scale then
a turn. The strokes already followed the context (the outline of the stroke is filled). A
gradient style is laid out in the path's own box, before the transform, and transformed with
the context like a gradient shading: its circles become slanted ellipses. Ours laid it out
in the transformed path's box: 2.14 % of pixels, now 0.19 % (`Shading.followsContext`; a
move and an even scale are drawn as before).

Not measured: a fill that is not antialiased at an edge off the pixel grid. On an iPhone
(iOS 27.2, `ios/drawing/gradient-strokes`, the same canvas, 2026-12-28, captured twice,
identical) the same: 0.25 % of pixels with nothing changed. A gradient
style under a plain turn and on strokes is in `canvas/style-strokes`, below.

## Shadings, filters and the context's transform (macOS 27.0.1, `canvas/shading-forms`, 2026-12-27)

Eight canvases of 80 by 60, captured twice, identical; 2.00 % of pixels with the projection
alone wrong (the assigned transform drew nothing before that), 0.00 % now.

| Case | Measured | Ours before |
|---|---|---|
| `.foreground` under `foregroundStyle(.red)`, and with nothing set | red; the label colour | the same |
| `.style(.background)` under `backgroundStyle(.blue)` | blue | the same |
| `.palette([.color(.green), .color(.orange)])` on a fill and a stroke | the first shading | the same |
| `.colorMatrix` swapping red and blue; `.colorMultiply(.yellow)` then `.hueRotation(.degrees(120))` | as the view modifiers | the same |
| `context.transform = matrix` after a `translateBy` | the matrix replaces what was built up, counted from the canvas's own corner | the canvas's place in the window was replaced too: the drawing left the canvas |
| `.projectionTransform` with a shear | about the canvas's corner | about the window's corner |

Measured and not reproduced: a projection with perspective (`m13 = 0.004` on a 50 by 40
rectangle moved by 10 and 4). SwiftUI draws a clipped quadrilateral: a level top at 3.5 pt, a
left edge at 10 pt, a right edge at 39.5 pt and a bottom rising from 40 pt to 30 pt, which
is neither the projected rectangle (bottom 44 to 36.7, right 50) nor that clipped to the
operation's box; ours applies the affine part only. `Shading.backgroundStyle` is ours alone:
SwiftUI has no such member (`.style(.background)` is the spelling).

## Styles on strokes and under transforms (macOS 27.0.1, `canvas/style-strokes`, 2026-12-27)

Eight canvases of 80 by 60, captured twice, identical; 2.98 % of pixels before, 0.00 % now.

| Case | Measured | Ours before |
|---|---|---|
| A fill with `.style(LinearGradient)` under a turn of 30 degrees | the gradient laid out in the path's box and turned with it | the same |
| A stroke with it under the turn | the same: red along one short side, blue along the other | laid out level, in the turned path's box |
| A stroke with it under a shear | in the path's box (not the stroke's outline's), sheared | in the outline's box |
| A fill with `.style(Color.red.blendMode(.multiply))` over yellow | plain red: a canvas shading does not carry the style's blend mode | the same |
| A stroke with `.style(Color.teal.shadow(.drop(radius: 3, y: 4)))` | the stroke's outline casts it, at half the radius, moved down | no shadow |
| A stroke with `.style(Color.orange.shadow(.inner(radius: 2, y: 2)))` | as a shape's stroke: at the radius, from the moved outside alone | no shadow |
| A fill with a drop shadow style under a scale of 1.5 | the move and the blur scaled with the context | neither scaled |
| The same under a quarter turn, the shadow moved along x | the shadow falls down the page: the move is turned with the context | to the right |

A shadow style with a gradient base is in `paint/shadow-bases` (Paint.md): the gradient over
a drop shadow, and no inner shadow at all. Not measured: an inner shadow under a scale, iOS.

## Not yet covered

Perspective in
projection filters, the exact box of a Porter-Duff blend mode on text (see "Blend modes on gradients, images and
text": the far edge is 1.66 font sizes past the line's end, not 2.23 past the last glyph's
origin), a backdrop shading, `withCGContext` drawing on the web, `rendersAsynchronously` (the renderer runs at
paint), `Path` text outlines, the exact SF symbol glyphs.
