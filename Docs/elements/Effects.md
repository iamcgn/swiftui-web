# shadow, zIndex, hidden, colour effects, blur, blendMode, mask, compositingGroup

Apple docs: [shadow(color:radius:x:y:)](https://developer.apple.com/documentation/swiftui/view/shadow(color:radius:x:y:)),
[zIndex(_:)](https://developer.apple.com/documentation/swiftui/view/zindex(_:)),
[hidden()](https://developer.apple.com/documentation/swiftui/view/hidden()),
[brightness(_:)](https://developer.apple.com/documentation/swiftui/view/brightness(_:)),
[contrast(_:)](https://developer.apple.com/documentation/swiftui/view/contrast(_:)),
[saturation(_:)](https://developer.apple.com/documentation/swiftui/view/saturation(_:)),
[grayscale(_:)](https://developer.apple.com/documentation/swiftui/view/grayscale(_:)),
[hueRotation(_:)](https://developer.apple.com/documentation/swiftui/view/huerotation(_:)),
[colorInvert()](https://developer.apple.com/documentation/swiftui/view/colorinvert()),
[colorMultiply(_:)](https://developer.apple.com/documentation/swiftui/view/colormultiply(_:)),
[luminanceToAlpha()](https://developer.apple.com/documentation/swiftui/view/luminancetoalpha()),
[blur(radius:opaque:)](https://developer.apple.com/documentation/swiftui/view/blur(radius:opaque:)),
[blendMode(_:)](https://developer.apple.com/documentation/swiftui/view/blendmode(_:)),
[mask(alignment:_:)](https://developer.apple.com/documentation/swiftui/view/mask(alignment:_:)),
[compositingGroup()](https://developer.apple.com/documentation/swiftui/view/compositinggroup()),
[drawingGroup(opaque:colorMode:)](https://developer.apple.com/documentation/swiftui/view/drawinggroup(opaque:colormode:)).

## API surface

| API | Notes |
|---|---|
| `shadow(color:radius:x:y:)` | implemented; the default colour is `Color(.sRGBLinear, white: 0, opacity: 0.33)` |
| `Color(_:red:green:blue:opacity:)`, `Color(_:white:opacity:)` with `Color.RGBColorSpace` | implemented; linear components go through the sRGB transfer function; Display P3 components are converted to sRGB and cut to its gamut, as SwiftUI paints them on a standard-range surface (`color/spaces`, macOS 27.0.1: P3 0.3, 0.6, 0.8 paints 37, 155, 209; the P3 primaries paint as sRGB's; a gradient between P3 red and blue is within 3 levels of the sRGB one). `Color.Resolved(colorSpace: .displayP3, …)` keeps the extended components (P3 red is 1.0931, -0.2266, -0.1504), and so does a P3 or linear `Color`'s `resolve(in:)` (2026-12-28, #1132); what paints is cut to the gamut, so its pixels are as before. The matrix is SwiftUI's own, read from the three primaries' linear components: rows (1.2249, -0.2247, 0), (-0.0420, 1.0419, 0), (-0.0197, -0.0786, 1.0979). `GraphicsContext.Shading.color(.displayP3, red:green:blue:)` and its `white:` form read their components as linear sRGB, as measured (0.8, 0.5, 0.2 paints 231, 188, 124 and a white of 0.5 paints 188, the same as the `.sRGBLinear` forms; `.color(Color(.displayP3, …))` paints 217, 123, 21) |
| `zIndex(_:)` | implemented (paint order and hit testing among the siblings of one container) |
| `hidden()` | implemented (layout kept; not painted, hit tested or in the semantics tree) |
| `brightness`, `contrast`, `saturation`, `grayscale`, `hueRotation`, `colorInvert`, `colorMultiply`, `luminanceToAlpha` | implemented (colour-matrix filter groups; the values animate, 2026-10-11) |
| `blur(radius:opaque:)` | implemented (Gaussian, sigma = radius; `opaque` keeps the edges; the radius animates) |
| `blendMode(_:)` with every `BlendMode` | implemented (`plusDarker` is composited by hand in the browser) |
| `mask(alignment:_:)`, `mask(_:)` | implemented (the mask's alpha; laid out like an overlay) |
| `compositingGroup()`, `drawingGroup(opaque:colorMode:)` | implemented (one group for the distributed effects; `opaque`/`colorMode` accepted: measured without visible effect, see Corners) |
| `position` | implemented (Docs/elements/Position.md) |

## Behaviour

`shadow` is a `UnaryLayoutModifierNode` whose `paintTarget` wraps the target in
`DisplayCommand.beginShadow(color, radius:, offset:)` … `endGroup` (op 18): the painters render the
group offscreen and composite it with a shadow of its alpha. The browser painter sets
`shadowColor`/`shadowBlur`/`shadowOffset` on the compositing `drawImage`; the CoreGraphics painter
sets `setShadow` before `beginTransparencyLayer`. Both take the blur and offset in device pixels
(CoreGraphics in base space, y up), so the painter scales them by its transform. A clear shadow
colour paints the content plainly. The node reports `paintsOutsideFrame`, so scroll views never cull
a shadow whose content is just outside the viewport.

`zIndex` is the `ViewNode.zIndex` trait: `ZIndexNode` surfaces the value through every unary
modifier above it (`_UnaryLayoutModifier.zIndex(of:)`, as `layoutPriority` does) and
`ViewNode.paintOrderedChildren` stable-sorts a container's painted children by it; `hitTest` walks
that order backwards, so the front-most view takes the pointer.

`hidden` is `HiddenNode`: `hidesTargets` empties `paintedChildren` (and the proxies' when the
content is a list), which removes the target from painting, hit testing and the semantics walk
while the layout still measures and places it.

Colour effects are `ColorMatrixNode`: the target paints inside `DisplayCommand.beginFilter(.colorMatrix(m),
bounds:)` … `endGroup` (op 19), where `m` is a 4 × 5 matrix over straight-alpha sRGB components
(`ColorMatrix`, the SVG `feColorMatrix` convention: red, green, blue and alpha rows of four factors
and an offset; results clamp to 0…1). `blur` is `BlurNode` with `.beginFilter(.blur(radius:opaque:),
bounds:)`; a soft blur reports `paintsOutsideFrame`. `blendMode` is `BlendModeNode` with
`.beginBlend(mode, bounds:)` (op 20). `bounds` is the target's absolute frame grown to what it
paints (`PaintContext.withEffects` paints the body first and unions `DisplayList.paintedExtent`:
fills and clips by their geometry, strokes by their outline, images and bitmaps by their rects),
so a stroke wider than its frame is filtered whole; the painters filter that box (a soft blur
pads it by three sigma). Identity matrices, a zero radius and `.normal` paint no group. The
values tween under `withAnimation` (below).

The browser painter renders the group into an offscreen canvas and, at `endGroup`, applies the
matrix to the box's `ImageData` (un-premultiplied components, rounded per channel), or blurs with
`CanvasRenderingContext2D.filter = blur(sigma·scale px)` (where the context has no `filter` —
WebKit, Firefox's OffscreenCanvas — the box is drawn down by ⌊σ/4⌋, blurred by three box passes
each way and drawn back up smoothed: a Gaussian within a few 255ths of the native one at a cost
that does not grow with σ; see Performance.md); an opaque blur copies the original alpha back
over the blurred pixels, which un-premultiplication has already edge-normalised. Blend modes map to
`globalCompositeOperation` (`plusLighter` = `lighter`; `plusDarker` has no canvas operation and is
computed as max(0, source + destination − 1) over the box). The CoreGraphics painter paints filter
groups into a bitmap context covering the box in device space, runs `ColorMatrix.apply(toPremultiplied:)`
or `PixelFilters.gaussianBlur` on it and draws the image back; blend groups are transparency layers
begun with the matching `CGBlendMode`.

### Effects apply per element

SwiftUI applies `opacity`, `shadow`, the colour effects, `blur` and `blendMode` to every element
of the modified view separately, not to its composite (`effects/compositing`: two overlapping
circles under `opacity(0.5)` show the overlap darker; under `shadow` the front circle's shadow
falls on the back one; a text with a white background under `shadow` gets a shadow of the text
on the background as well). `compositingGroup()` and `drawingGroup()` collect the subtree into one
group first, so the effect acts on the composite. SwiftUIWeb models this with
`PaintContext.effects`: an effect node appends a `PendingEffect` (opacity, shadow, filter, blend)
to the context instead of opening a group, and `ViewNode.paint` wraps each node's own drawing
(`paintSelf`) in the pending groups over that node's frame, outermost first; nothing is emitted
for nodes that draw nothing. `CompositingGroupNode` opens the pending groups once over its
target's frame and paints the subtree with an empty effect list. Transition opacity stays a group
around the whole node.

`mask` is a `LayeredNode` in `.mask` mode: the mask view is laid out over the content like an
overlay (proposed the content's size, aligned by `alignment`), and painting emits
`beginMask(bounds:)`, the mask's commands, `beginMasked`, the content's commands and `endGroup`
(ops 21/22). The mask draws with an opaque black foreground (the label colour's 85 % alpha would
fade the content: a `Circle()` or `Text` mask shows the content at full strength, measured on
`effects/mask`) and free of the distributed effects, which the content keeps. The browser painter
draws the mask and the content into two offscreens and composites the mask into the content with
`destination-in`; the CoreGraphics painter draws the mask into a bitmap and sets it as the clip
mask (`clip(to:mask:)` in base space) while the content paints.

## Measured (macOS 26.2, `effects/shadow-profile`, 2026-09-04)

| Property | Value | Probe |
|---|---|---|
| Blur profile | the shadow's alpha across an edge is a Gaussian whose sigma is `radius` in points: half the colour's alpha at the edge, 16 % one radius out, nothing beyond about two radii | `blur10` (alpha 0.49 at the edge, 0.16 at 10 pt, 0 at 21 pt) |
| Offsets | `x` moves the shadow right by that many points; the hard case (`radius: 0`) is an exact copy of the alpha | `blur4`, `sharp` |
| Layout | every probe frame equals the layout without shadows | all probes |
| Vertical offsets | the harness's offscreen window draws `y` upwards (SwiftUI hands CoreGraphics a base-space offset there, unlike a layer-backed window on screen), so `effects/shadow-offset` is frames-only; the painters move the shadow down for a positive `y` as the documentation describes | `effects/shadow-offset` |

`effects/zindex`: within a `ZStack`, values 2, 0, 1, −1 paint back to front −1, 0, 1, 2 regardless of
declaration order; in an `HStack` with negative spacing the middle view with `zIndex(1)` covers both
neighbours. `effects/hidden`: hidden views keep their frames (the 80 × 30 colour and the button
still occupy their slots), and nothing of them is painted.

## Measured (macOS 26.2, `effects/brightness`, `effects/saturation`, `effects/color-map`, `effects/blur`, `effects/blend`, 2026-09-04)

Colour effects, blur and blend modes are CoreAnimation layer filters: the render server applies them
on screen and an offscreen `cacheDisplay` capture (the harness's) draws the layers without them. The
harness therefore captures these fixtures through SwiftUI's own rasteriser (`Fixture.rasterized()`
wraps the root in `drawingGroup()`), which draws them in gamma-encoded sRGB, reproducibly. (A
window-server capture applies the same filters in the display's colour space, so the on-screen
result of `colorInvert` on a P3 display clips differently; it is not a usable golden.)

Every filter works on the un-premultiplied components in 0…1 and clamps; results on (204, 102, 51):

| Effect | Rule | Result |
|---|---|---|
| `brightness(a)` | adds `a` to red, green and blue | 0.2 → (255, 153, 102); −0.3 → (127, 25, 0) |
| `contrast(a)` | `(c − 0.5) · a + 0.5` | 0.5 → (166, 115, 89); 1.5 → (242, 89, 13); 2 → (255, 76, 0) |
| `saturation(a)` | the SVG `saturate` matrix with luminance weights 0.2126 / 0.7152 / 0.0722 | 0.5 → (162, 111, 85); 2 → (255, 84, 0) |
| `grayscale(a)` | `saturation(1 − a)` | 1 → (120, 120, 120); 0.5 → (162, 111, 85) |
| `hueRotation(θ)` | the SVG `hueRotate` matrix | 90° → (51, 149, 36); 200° → (65, 127, 213) |
| `colorInvert()` | `1 − c` | (51, 153, 204) |
| `colorMultiply(k)` | multiplies red, green, blue and alpha by `k`'s | (0, 0.5, 1) → (0, 51, 51); white at 0.5 → alpha halves, colours unchanged |
| `luminanceToAlpha()` | black with alpha = luminance of the un-premultiplied colour; the content's own alpha is replaced, not multiplied | (0, 0, 0, α 120) for both the opaque and the half-transparent swatch |
| chained | each effect filters the previous result, clamped between steps | `saturation(0).brightness(0.2).colorInvert()` → (84, 84, 84) |

Two harness artefacts: the rasteriser treats a lone `saturation(0)` and `contrast(0)` as identity
(both work when chained, and the window server applies them), so the fixtures use 0.25 and 2
instead; SwiftUIWeb applies the mathematical result. Exact halves round down in Apple's pixels
(0.5 → 127), SwiftUIWeb rounds to nearest; the unit tests allow one step.

`blur(radius:)`: a Gaussian whose sigma is the radius in points, spreading outside the frame (half
coverage at the edge, 16 % one radius out, nothing beyond three). `blur(radius:opaque: true)` keeps
the content's alpha (hard edges) and blurs the colours inside as if the outside were more of the
content: a uniform swatch stays uniform to its edge (an edge-normalised kernel). `blur(radius: 0)`
paints plainly. Frames are the layout without blur.

`blendMode`: the PDF / W3C compositing formulas on gamma-encoded sRGB, including the non-separable
`hue`/`saturation`/`color`/`luminosity` and the Porter–Duff `sourceAtop`/`destinationOver`/
`destinationOut`; `plusLighter` adds premultiplied components (clamped), `plusDarker` is
max(0, source + destination − 1). `softLight` is the Pegtop formula `(1 − 2s)·b² + 2s·b` for every
`s` (the W3C one differs for `s > 0.5`: 75 vs 89 on the fixture's red channel); CoreGraphics agrees
with Apple, the canvas `soft-light` follows W3C and lands within Tier B's tolerance.

## Verification (2026-09-04)

Tier A: 13 fixtures exact. `effects/mask` Tier C 0.31 %, `effects/compositing` 0.18 % (both with
the per-element distribution); Tier B Chromium, WebKit and Firefox exact frames on both, pixels ≤ 0.7 %.

Earlier the same day, before mask and compositing: Tier A: 11 fixtures exact. Tier C: every effects fixture within tolerance; `effects/brightness`,
`effects/saturation`, `effects/color-map` and `effects/blend` pixel-identical (0.00 %),
`effects/blur` 0.28 %, `effects/color-text` 0.77 % (text antialiasing). Tier C now paints onto a
transparent bitmap and composites over white afterwards, like the goldens, so `destinationOut`
punches through as Apple's does. Tier B: Chromium and WebKit 11/11 (blend, brightness,
saturation and color-map 0.00 %; blur ≤ 1.1 %); Firefox 9/11, the two being the known 0.25 pt
glyph-hinting shifts ("Gray", "Above"). `EffectsTests` cover the shadow command, its encoding,
the colour spaces, z-ordering with ties and hit testing, hidden views, every colour matrix against
the measured pixels, the filter and blend groups (identity cases, chaining, layout untouched),
their encoding and the Gaussian blur.

## Corners (sw-effects, macOS 26.6, `effects/corners`, 2026-10-11)

| Property | Value | Probe |
|---|---|---|
| `saturation(0)` on a 20 pt stroke of a 40 pt frame | the whole 60 pt stroke is grey, inside and outside the frame | `overflowSaturation` |
| `shadow(radius: 0, x: 30)` on the same stroke | the shadow is the stroke's full outline shifted, the overflow included | `overflowShadow` |
| `blur(radius: 2)` on the same stroke | the whole stroke blurs | `overflowBlur` |
| `drawingGroup(opaque: true, colorMode: .linear)` on a red circle | the corners stay transparent (no black backing), the circle's edge and colour unchanged; `.linear` and `.extendedLinear` leave a gradient's and an opacity's pixels as `.nonLinear` does (`NSHostingView` scans) | `opaqueGroup` |
| step `changed`: `saturation` 1 → 0, `blur` 0 → 6, `shadow` radius 0 → 8, `brightness` 0 → 0.4 | the grey, blurred, soft-shadowed and brightened squares; under `withAnimation` the runtime tweens the amounts, the angle, a multiplied colour's components, the blur radius and the shadow's colour, radius and offset per frame (`EffectsTests.effectValuesAnimate`: half way, saturation 0.5, blur 2, shadow 4; a change of kind snaps) | `saturation`, `blur`, `shadow`, `brightness` |

A gradient rendered inside a `drawingGroup` blends a few units differently from one outside it
(red → blue at a quarter: (215, 100, 122) against (214, 88, 119)); both lie within Oklab's
tolerance and the runtime keeps one blend.

The effect nodes keep their tween in `presentation.effect` (`ViewNode._tweenEffect`, the slot
layouts use for animatable data): `ColorMatrixNode` tweens `_ColorMatrixEffect.values` when the
kind stays the same, `BlurNode` the radius, `ShadowNode` the colour, radius and offset;
`OpacityNode` had its own.

Tier A exact, Tier C 0.00 % (step 1.56 %; 0.35 % since 2026-12-23, when the shadow inside the
fixture's drawing group got the renderer's width), Tier B Chromium 0.02 % (step 1.88 % before).

## Shadows drawn by SwiftUI's renderer (macOS 27.0.1, `canvas/shadow`, `effects/shadow-group`, 2026-12-23)

A window's layers draw a view's shadow as a Gaussian whose sigma is the radius (above). SwiftUI's
own renderer, which draws a `Canvas` and everything inside a `drawingGroup`, does not always:
for some shapes it takes a faster way that blurs half as wide. Sigmas fitted to the shadow's
profile across an edge, radius 6 unless said:

| Drawn under a shadow | Sigma |
|---|---|
| Canvas: a filled rectangle, at radius 2, 3, 4, 6, 10 | 1.04, 1.49, 2.02, 2.99, 5.03: half the radius |
| Canvas: a filled rounded rectangle (circular or continuous), a circle, a path built with `addRect`, `addEllipse` or `addRoundedRect`, a path moved with `applying` or `offsetBy` | 2.9 to 3.0 |
| Canvas: the same rectangle with a gradient, at half opacity, in a turned and scaled context, with an even-odd unantialiased fill, under a clip | 2.9 to 3.0 |
| Canvas: a circle's solid stroke | narrow (the profile of sigma 3) |
| Canvas: an outline with one slanted side, at radius 2, 3, 4 | 1.99, 3.0, 4.0: the radius |
| Canvas: a rectangle's or a rounded rectangle's stroke, a dashed circle, two rectangles in one path, an image, text, a `drawLayer` holding a rectangle | 5.5 to 6 (the radius; a thin shape reads a little under) |
| In a `drawingGroup`: `Color`, `Rectangle`, `RoundedRectangle`, `UnevenRoundedRectangle`, `Circle`, `Capsule` (as a circle) fills, a `LinearGradient`, a half-opaque `Color`, under `rotationEffect`, `clipShape` or `cornerRadius`, a `Rectangle` filled with a `.drop` shadow style | 2.9 to 3.0 |
| In a `drawingGroup`: `Circle().strokeBorder` | narrow |
| In a `drawingGroup`: an `Ellipse` that is not a circle, a trimmed circle, a `Path` with a slanted side, `strokeBorder` of a rectangle, rounded rectangle or capsule, a dashed circle, an image, a `compositingGroup` of a `Color` | 5.5 to 7.7 (the radius) |
| The same shadows outside a drawing group, on the group itself, or in a `compositingGroup` | the radius, as the layers draw them |

So: the shadow of one filled rectangle, rounded rectangle or circle, and of a circle's solid
stroke, has sigma `radius / 2` when SwiftUI's renderer draws it; every other shadow has sigma
`radius`. `PaintContext.rasterized` marks drawing the renderer does (`Canvas`'s operations,
the subtree of a `drawingGroup`), and `PaintContext.withEffects` halves a shadow group's radius
when what it wraps is one such shape (`Path.isRoundedRectangle`, `Path.isCircle`), under any
transform or clip. A vertical offset moves these shadows down (the harness's layer capture
draws a layer shadow's `y` upwards, see above; the renderer does not).

A `drawingGroup` is an image of the view's bounds: what its content draws outside them is cut
off. `Color.black.frame(width: 60, height: 60).shadow(radius: 10).drawingGroup()` shows no
shadow at all; with padding inside the group it shows. The node clips its content to its frame.
A rasterised fixture (`Fixture.rasterized`) is mounted in a drawing group here too, as the
harness mounts it.

Not reproduced: the renderer's fast shadows are not exactly Gaussian. Their corners are
rounder (10 pt radius: 4 % of the colour at the corner point against a Gaussian's 23 %) and a
6 pt ring's shadow is fainter (25 % at the ring's edge against 45 %).

More shapes (macOS 27.0.1, `effects/shadow-shapes`, 2026-12-27, captured twice, identical; all
of radius 6 in one drawing group, sigma read where the shadow falls to 16 %): a capsule longer
than tall, a tall one and a circular one are 3.0 along their sides and 2.7 to 2.8 at their
ends, the same as the rounded rectangle of their size (ours: the same, as it was). A
rectangle under `rotationEffect(.degrees(30))` and a rectangle filled in a canvas context
turned 30° are 3.1: half the radius at any angle. `Rectangle().rotation(.degrees(30))`, whose
outline is slanted, is 5.8: the radius. Ours drew the canvas one with the whole radius, since
the path was slanted by the time it reached the display list; now a simple shape filled under
a shadow in a turned context is recorded untransformed under the context's matrix. Tier C
0.64 % before, 0.17 % after. The fixture holds a title's shadow too (within tolerance, its
sigma not fitted).

Strokes and symbols (macOS 27.0.1, `effects/shadow-strokes`, 2026-12-27, ten probes, captured
twice, identical): stroked rectangles, a stroked circle, canvases stroking upright and in a
turned context, a filled ellipse in a turned context and two symbols, all of radius 6 in one
drawing group. Tier A exact, Tier C 0.51 %, nothing changed for it then. Outside a stroked
rectangle ours falls off as Apple's does (173, 185, 200, 214 against 170, 183, 198, 212 over
the first 5 pt); inside the outline Apple's shadow stays at 244 where the CoreGraphics
painter's clears to 254: Apple's is a Gaussian of sigma 6 there (2.2 % from each long side at
12 pt), CoreGraphics' shadow kernel ends sooner. Not changed.

Stroked circles (macOS 27.0.1, `effects/shadow-rings`, 2026-12-28, ten probes, captured twice,
identical). A stroked circle's shadow was lighter in Apple's than ours (203 at the edge
against 159). Each measured profile is a Gaussian blur of the ring at half the radius, as a
simple shape's, times one factor (fit error under 0.001 in summed squares, where a blur at
the whole radius is off by 0.07 or more):

| Circle of 40, stroke | Shadow radius | Sigma | Factor |
|---|---|---|---|
| 2 | 6 | 3 | 0.246 |
| 6 | 6 | 3 | 0.575 (a stroked border of 6: 0.577) |
| 12 | 6 | 3 | 0.863 |
| 6 | 3 | 1.5 | 0.860 |
| 6 | 12 | 6 | 0.347 |
| filled | 6 | 3 | 0.984 |

The factor goes by the stroke's width over the sigma (2/3, 2, 4, 4, 1). Ours now multiplies
the shadow's colour by 1 − exp(−(0.426 x + 0.065 max(0, x − 2)²)), a curve fitted through
those points and not derived; why the renderer's shadow of a ring is fainter is not known.
A stroked ellipse, a dashed circle and a stroked capsule blur at the whole radius at full
strength, as ours drew them. `effects/shadow-rings` 0.00 % of pixels, `effects/shadow-strokes`
0.51 to 0.20 %; a circle stroked in a canvas under a shadow filter takes the same factor
(`canvas/shadow` 0.65 to 0.31 %). The two symbols of `effects/shadow-strokes` fit a blur at the
whole radius at full strength (sigma 6, factors 0.98 and 0.97), as ours draws them: what is
left there is the stand-in outlines. 

More rings (macOS 27.0.1, `effects/shadow-ring-styles`, 2026-12-28, eight circles of 40 in a
drawing group, captured twice, identical): a stroke with a gradient, a half-clear stroke, a
half-clear shadow colour and a shadow moved by an offset take the same factor, and widths
over sigma of a sixth, a half, 12 and 16 follow the fitted curve. Ours: 0.00 % of pixels with
nothing changed. Not measured: symbols at other sizes.

On an iPhone (iOS 27.2, `ios/drawing/canvas-shadow`, `ios/drawing/shadow-rings`,
`ios/drawing/shadow-strokes`, the same views, 2026-12-28, each captured twice, identical) the
renderer has no faster way: the shadow of a filled rectangle, rounded rectangle or circle and
of a circle's stroke, in a `Canvas` and in a `drawingGroup`, blurs at its radius like any
other drawing's. Ours kept the Mac's halved blur there: canvas-shadow 3.05 to 0.00 % of
pixels, shadow-rings 1.97 to 0.58 %; shadow-strokes 0.22 % (0.20 before).

Tier C: `canvas/shadow` 0.65 % (2.60 % before), `effects/shadow-group` 0.36 % (3.28 %),
`effects/corners` step 0.35 % (1.56 %), `effects/compositing` 0.02 % (0.18 %).

## Shadows and masks under a transform, a clip or an opacity (macOS 27.0.1, `effects/nested`, 2026-12-25)

Eleven cases in a 420 × 240 window, captured twice with identical frames and pixels. The
shadows are offset sideways only, since the harness's offscreen window draws a vertical offset
upwards (`effects/shadow-offset`).

| Case | SwiftUI | Ours before |
|---|---|---|
| a shadow under `rotationEffect`, no offset | the blur turns with the square | the same |
| a shadow offset 6 pt under `scaleEffect(0.6)` | offset and blur scale with the view | the same in the native painter; the browser painters kept the unscaled offset and blur |
| the same under `scaleEffect(x: -1, y: 1)` | the shadow falls to the left: the offset mirrors with the view | to the right in every painter |
| `.shadow(…).offset(…).opacity(0.5)` | the square and its shadow are each faded, so the shadow shows through the square | the two were faded as one picture: no shadow under the square |
| `.shadow(…).compositingGroup().opacity(0.5)` | faded as one picture | the same |
| a shadow inside `clipped()` and inside `clipShape(Circle())` | cut at the clip | the same |
| a mask under `rotationEffect` and under an anchored `scaleEffect` | the mask turns and scales with its content | the same |

Now the shadow's offset goes through the transform its group opens under in the CoreGraphics,
Canvas2D and WebGL painters (the blur by the larger axis scale), and an opacity set outside a
shadow opens inside it (`PaintContext.layered`), so the faded view casts the shadow. Tier C
3.60 % of pixels off before (7.90 % with vertical offsets, which the capture cannot show),
0.00 % now. Not measured: a shadow with a vertical offset under a turn (the capture's offset
artefact), and the Cairo painter, which is unchanged.

## Mask forms (macOS 27.0.1, `effects/mask-forms`, 2026-12-26)

Captured twice, identical, through SwiftUI's rasteriser. Changed to follow it:

- Several views in one mask are a column, not a pile: one under the other at the default
  spacing (8 between shapes), centred on each other, sharing the content's height as a
  `VStack`'s children do (a colour above a 30 pt circle in a 50 pt mask is a 12 pt strip), and
  the column's box is what `alignment` places; guides set on its views do not move it. A
  background's or an overlay's views are a pile (`paint/layer-forms`); ours piled a mask's too.
- A shadow or a blur set outside a mask is the masked view's (a capsule-masked rectangle casts
  a capsule's shadow). Ours opened the shadow inside the mask, which cut it off.

Matched as they were: a guide on a mask's only view, a mask larger than its content (the
content's own extent is all there is to show), a mask on a mask, a mask over and under an
overlay, and the view form with an offset shape. Tier A exact; Tier C 4.52 % before, 0.17 %
after. On an iPhone (iOS 27.2, `ios/drawing/layer-forms`, the same views, 2026-12-28,
captured twice, identical) the same: exact frames, 0.01 % of pixels with nothing changed.

Effects around a mask over two elements (macOS 27.0.1, `effects/mask-effects`, 2026-12-27,
captured twice, identical): a shadow set outside a mask is each element's own. A red and a
blue half under one circle mask each cast a shadow, and the blue half's falls over the red
half along the seam. So the mask does not make a group: every element is masked on its own,
inside its shadow. Ours cast one shadow around the masked whole (0.68 % of pixels off); now
a mask under a shadow or a blur is carried to each element (`PaintContext.elementMasks`), and
`clipShape` and `clipped` are the same (two elements under one clip each cast a shadow, and
under a blur each blurs on its own, which leaves the seam between them lighter): a clip under
a shadow or a blur is carried to each element too (`PaintContext.elementClips`), and such an
element's shadow is not the renderer's narrow one. A `compositingGroup` between the mask and
the shadow makes one shadow, as before. The fixture: 0.68 % before with its first two rows,
0.00 % now with all three. A blur outside the mask, a blur inside it, a blurred mask, opacity
and colour effects outside, a gradient mask and the same under a scale matched as they were.
A lone element's results are unchanged (`paint/clipping-forms`, `effects/mask-forms`).

## Not yet covered

`position` (Docs/elements/Position.md), a Canvas context's `blendMode`, text ink in the filter box
(text is boxed by its frame), the rest of `drawingGroup`'s rasterisation semantics (text stays
vector, platform views stay; its bounds clip and its shadows are covered above).

### A faded view and its shadow on an iPhone

Measured on iOS 27.2 (`ios/drawing/shadow-faded`, `ios/drawing/nested`, 2026-12-28, each captured
twice, identical; both 0.00 %). A view with an `opacity` directly inside its `shadow` is cut out
of that shadow: grey at 0.5 with a 6 pt shadow reads 198 inside the square where the Mac, which
lets the shadow show through, reads 177. The cut follows the view's coverage before the fade, so
a circle's or a rounded rectangle's edge keeps no rim. A second shadow around the first is cast
whole and shows through the view (`twice`). An opaque view is not cut out (it covers its shadow
anyway). More forms read as ours drew them (`ios/drawing/shadow-faded-more`, 2026-12-29,
captured twice, identical; 0.00 %): a faded stack of two views and a faded pair of overlapping
views are cut out of the shadow too (the pair fades each view on its own, so one shows through
the other where they overlap); a shape filled with a translucent colour
and a translucent colour view, with no `opacity`, are not cut out (their shadow shows
through); padding or an offset between the fade and the shadow still cuts; a faded view over an
opaque background set outside the fade shows that background; a `compositingGroup` between the
two stops the cut. Not measured: a faded text or image.

### A mask or a clip under a shadow or a blur on an iPhone

Measured on iOS 27.2 (`ios/drawing/mask-effects`, the views of `effects/mask-effects`,
2026-12-28, captured twice, identical; 0.95 % before, 0.00 % now). On an iPhone a masked view is
one layer: a shadow or a blur set outside a `mask`, a `clipShape` or `clipped` works on the masked
whole, so the halves of a masked stack cast one shadow (none falls along the seam) and blur
into each other. On a Mac each element is masked on its own inside its effects (above). A stack
with no mask or clip is each element's own on both (`effects/compositing` and
`effects/shadow-group` drawn on the simulator read 0.03 % and 0.00 %). Also drawn on the
simulator with nothing changed: `ios/drawing/gradient-corners` 0.91 % before the mesh change
(its symbol differs), `ios/drawing/alpha-threshold` 0.60 % (the simulator softens a threshold's
edge where ours and the Mac's are hard). Not measured: an opacity outside a mask over
overlapping views, and a mask inside a `drawingGroup`.

### An opaque drawing group on an iPhone

`drawingGroup(opaque: true)` (iOS 27.2, `ios/drawing/effect-corners`, the views of
`effects/corners`, 2026-12-28, captured twice, identical; 1.02 % before, 0.08 % now): the
group's image has no alpha, and what the content leaves clear is black on an iPhone (a red
circle in a black 60 pt square). A Mac shows no ground (`effects/corners`). The rest of the
fixture (effects over what a view paints outside its frame) is the Mac's. Not measured:
`colorMode`.
