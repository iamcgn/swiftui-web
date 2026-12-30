# Painting: Color, shapes, background/overlay, opacity, clipping, display list

Apple docs: [Color](https://developer.apple.com/documentation/swiftui/color),
[Shape](https://developer.apple.com/documentation/swiftui/shape),
[background(_:alignment:)](https://developer.apple.com/documentation/swiftui/view/background(_:alignment:)),
[clipShape](https://developer.apple.com/documentation/swiftui/view/clipshape(_:style:)).

## Display list

`Runtime.render(scale:)` walks the laid-out tree and emits `DisplayCommand`s in absolute points:
`save/restore`, `clipRect/clipRRect/clipPath`, `beginGroup(opacity)/endGroup`,
`fillRect/fillRRect/fillPath/strokePath`, `drawText(line, font, baseline origin, colour)`.
Frame edges are rounded to `1/scale` independently (`PaintContext.absoluteRect`), so a view at
y = 40.75 paints at 41 at 2× while its 84.5 x stays on the half-pixel grid. Canvas and native
painters consume the same list (decision 0002); the flat `Float64` encoding for JS is step 10.

## Measured constants (macOS 26.2 light appearance, `paint/system-colors`, 2026-09-02)

| Colour | sRGB |
|---|---|
| red | 255, 56, 60 |
| orange | 255, 141, 40 |
| yellow | 255, 204, 0 |
| green | 52, 199, 89 |
| mint | 0, 200, 179 |
| teal | 0, 195, 208 |
| cyan | 0, 192, 232 |
| blue | 0, 136, 255 |
| accentColor | 0, 122, 255 (see "The accent" below) |
| indigo | 97, 85, 245 |
| purple | 203, 48, 224 |
| pink | 255, 45, 85 |
| brown | 172, 127, 94 |
| gray | 142, 142, 147 |
| primary (text, shape default) | black at 85 % (216/255) |
| secondary | black at 50 % (127/255) |
| `Color(red:green:blue:)` | component × 255, rounded (see "How a component becomes a byte") |
| `.opacity(x)` | multiplies alpha (`red.opacity(0.5)` → alpha 128/255) |

## Confirmed layout behaviours

- `background`/`overlay` propose the content's size to the layer and align it inside the
  content's frame; they never change the content's size (`paint/background-overlay`).
- Shapes are flexible with a 10 × 10 ideal; `Circle` takes the smaller proposed dimension
  (`paint/shapes`). `clipShape`, `cornerRadius`, `opacity` are layout-transparent (`paint/clipping`).

## ImagePaint (macOS 27.0.1, `paint/image-paint`, 2026-12-23)

A shape filled or stroked with `.image(_:sourceRect:scale:)`. The swatch is 64 × 40 pt: a 2 pt
dark border around four 30 × 18 quarters.

| Property | SwiftUI | Probe |
|---|---|---|
| Where the tiles start | at the corner of the rect the shape is asked for (its frame), not of the path's bounding box: a path that starts 13 × 9 pt inside its frame shows the tile from 13 × 9 pt in | `fill`, `circle`, `offcentre` |
| A stroke | the same grid, from the shape's rect; the stroke's outer half shows the tiles before it | `stroke`, `border` |
| `scale` | tiles of the image's point size times the scale | `half`, `background` |
| `sourceRect` inside the image | tiles of the rectangle's size showing that part: (0.5, 0.5, 0.5, 0.5) is 32 × 20 tiles of the bottom-right quarter | `quarter` |
| The grid with a `sourceRect` | the image's own corner sits at the shape's corner, so the tiles start at the rectangle's offset: (0.25, 0, 0.5, 1) at half scale starts 8 pt in (a row reads green 8, red 8) | `middle` |
| `sourceRect` past the image | the tile keeps the rectangle's size and the part inside the image is stretched over it: (0.5, 0.5, 1, 1) is the bottom-right quarter at twice its size in 64 × 40 tiles; (0, 0, 2, 2) the whole image at twice its size | `past`, `double` |
| A template image | the foreground colour through the image's alpha: an opaque image fills with the colour | `template` |

Here a `sourceRect` other than the unit square is drawn tile by tile, the image behind a clip
of each tile's cell (at most 4,096 tiles; beyond that the whole image is tiled). Until
2026-12-23 the tiles of a cropped paint started at the shape's corner and a rectangle past the
image was cut to the image. Tier A exact; Tier C 0.18 %; Tier B in Chromium 1.40 % with the
Canvas2D painter and 1.41 % with the WebGL painter: the half-scale tiles are resampled
differently there, and with a source that starts halfway down SwiftUI's tiles sit one device
pixel higher than ours.

### Symbols and drawn images (`paint/image-paint-symbols`, 2026-12-23)

| Image | SwiftUI | Probe |
|---|---|---|
| `Image(systemName: "star.fill")` | tiles of the glyph's own box, smaller than its layout size: 14.5 × 14 pt at the body font (layout 16.5 × 16), so the stars touch | `symbol`, `stroke` |
| under a foreground colour, a font, an image scale | the tiles take them: purple stars; 28.5 × 27.5 pt at the large title (layout 33.5 × 32.5); 11.5 × 11 pt at the small scale (layout 13.5 × 13) | `coloured`, `large`, `small` |
| `scale: 2` | the body-size tile enlarged to 29 × 28 pt (a bitmap: its edges are soft) | `double` |
| `symbolRenderingMode(.multicolor)` on the image | no change: the foreground colour | `multicolor` |
| `Image(size: 20 × 12) { … }` (`paint/image-paint-drawn`) | tiles of the image's size from the shape's corner; `scale`, `sourceRect`, strokes and other shapes as for a file | `drawn`, `drawnHalf`, `drawnSource`, `drawnStroke`, `drawnCircle` |

Here these images have no file to tile, so each tile replays their commands behind a clip of
its cell (at most 4,096 tiles; beyond that nothing is drawn). A drawn image follows the
measurement (`paint/image-paint-drawn` is compared by pixels). A symbol's tile is approximate: the stand-ins carry no glyph box,
so it is 86 % of the layout size on the half point (14 × 14, 29 × 28 and 11.5 × 11 for the
three measured above, each within half a point), the glyph is the stand-in, and an enlarged
tile stays sharp. `paint/image-paint-symbols` is compared by frames only for that reason.

## The accent (macOS 27.0.1 and iOS 27.2, 2026-12-26)

`paint/accent`, `dark/accent`, their `-key` twins, `ios/color/accent` and `ios/dark/accent`:
one column of everything that paints the accent, beside `Color.blue`. Two captures each,
identical; 8-bit RGBA PNGs tagged sRGB with no ICC profile, read without conversion. No accent
or tint is set by the fixtures or the harness, whose app has no `AccentColor` asset; the Mac's
own accent setting was not read or changed.

| What paints | macOS light | macOS dark | iOS light | iOS dark |
|---|---|---|---|---|
| `Color.accentColor` as a view, `fill(Color.accentColor)`, `fill(.tint)` | 0, 122, 255 | 0, 122, 255 | 0, 136, 255 | 0, 145, 255 |
| `Color.blue` | 0, 136, 255 | 0, 145, 255 | 0, 136, 255 | 0, 145, 255 |
| Prominent button's fill | 0, 123, 255 | 0, 123, 255 | 0, 136, 255 | 0, 145, 255 |
| Checkbox, radio button, slider's fill | 0, 120, 249 | 6, 126, 255 | slider 0, 136, 255 | slider 0, 145, 255 |
| Switch, on | no accent (grey) | no accent | green 52, 199, 89 | green 48, 209, 88 |
| Segmented control's selection, progress bar | no accent | no accent | bar 0, 135, 252 (a gradient to 0, 136, 255) | bar 0, 143, 252 |

So on macOS the accent colour is not the blue, AppKit's controls paint a third and a fourth
value, and none of them changes between the appearances except the controls'. On iOS there is
one blue per appearance. The `-key` captures put the window on screen with
`makeKeyAndOrderFront` in an app with the regular activation policy and are pixel-identical to
the off-screen ones; whether AppKit reported that window as key was not read back.

Ours: the macOS table's accent is (0, 122, 255) in both appearances and iOS's is its blue;
`.tint` is the tint or else that accent; a checkbox, a radio button and a slider's fill use
`EnvironmentValues._controlAccent` (the tint, else the app's own accent, else the platform's
control accent `controlAccentColor` / `controlAccentColorDark`), and the macOS prominent button
fills with `buttonProminentFill` unless the app has an accent of its own. Not measured: what
the controls paint for a custom accent or tint (ours paint that colour unchanged), and the
other macOS accent settings (graphite and the colours).

## Semantic styles and their levels (macOS 27.0.1, `paint/semantic-styles`, 2026-12-25)

54 cells, the light appearance over white and the dark one over black, captured twice,
identical; ours is within one of 255 in every cell after the changes below (0.00 % of pixels,
the tint cells included since the accent table reads (0, 122, 255) on macOS).

| Style | Light (over white) | Dark (over black) | Levels |
|---|---|---|---|
| `.foreground` | 39 (black at 85 %) | 216 | the label colours: 128, 189, 230, 243 light and 140, 63, 25, 12 dark (`.foreground.secondary` is `.secondary`) |
| `.background` | 255 | 30 | grounds of their own: 248 then 255 light, 36 then 42 dark |
| `.tint` | (0, 122, 255) | (0, 122, 255) | shares of its alpha: 0.5, 0.25, 0.18 |
| `.fill` | 230 (black at 10 %) | 25 | its own ladder: 8 %, 5 %, 3 % (235, 243, 248 light; 20, 12, 7 dark) |
| `.separator` | 230 | 25 | the label colours (128 light, 140 dark at the second) |
| `.link` | (0, 104, 218) | (65, 156, 255) | shares of its alpha |
| `.placeholder` | 128 | 140 | none: every level is the colour itself |
| `.windowBackground` | 255 | 30 | none |

Changed to follow it: a level on these styles was a share of the style's alpha for all of them
(`_ModifiedGradientStyle` now carries the level, and a style with colours of its own for its
levels says so through `_LeveledStyle`); the placeholder colour was the ink at 25 % and is the
secondary label colour. The tint style with no tint set reads (0, 122, 255) in both
appearances, as `Color.accentColor` does (`paint/accent`), and follows the accent table. An iPhone's
levels are not measured and stay shares of the alpha.

The levels left out there (macOS 27.0.1, `paint/style-levels`, 2026-12-27, 36 cells, captured
twice, identical; 2.83 % of pixels before, 0.00 % now):

| Style | Measured | Ours before |
|---|---|---|
| `.background.quaternary`, `.quinary` | 248 over white, 48 over black | 255 and 42 (the third's) |
| `.fill.quinary` | 253 over white, 2 over black: the ink at just under 1 % | 248 and 7 (the fourth's) |
| `.placeholder.tertiary` | 189 over white, 63 over black: the tertiary label colour, so its levels are the label's | 128 and 140 (the colour itself) |
| `.separator` third to fifth, `.link` third to fifth (the fourth and fifth alike), `.windowBackground` third and fifth | as ours | the same |
| `.background` and its levels under `backgroundStyle(.blue)`, `.foreground` and its levels under `foregroundStyle(.red)` | shares of the given colour's alpha: 1, 0.5, 0.25 for the first three and 1, 0.5, 0.18 for the first, second and fifth | the same |

Not measured: the placeholder's fourth and fifth levels (the label's are used), an iPhone.

`.selection` is left out of the fixture: captured off screen it is the grey of a window that
is not key (220 light, 70 dark, halved by `.secondary`), where ours fills the accent colour as
a key window does.

## Background, overlay and border forms (macOS 27.0.1, `paint/layer-forms`, 2026-12-25)

Captured twice, identical. Changed to follow it:

- Several views in one background or overlay are one group: they are centred on each other
  whatever the modifier's alignment, and the group's box is what is aligned to the content
  (a 90 × 30 and a 20 × 50 view under `.bottomTrailing` share a centre, and the 90 × 50 box sits
  in the corner). Ours aligned each view on its own.
- A group of several views answers with its box: guides its views set (`alignmentGuide`) do
  not move it (two views with top guides of -4 and -12, and one with a bottom guide beside
  one without, sit as if none were set). A lone view's guides do place it, in the view form
  and in the builder form alike.
- The content answers with the guides it sets itself: a view with a centre guide of its own
  has its background hung from that guide. This is also what a probe on such a view reports
  (a probe is a background), which is why `guided`, `guidedView` and `guidedCenter` read half
  the box away from where the box is painted, on both sides.

Matched as they were: a layer larger than its content, a negative padding in a background,
`border` of the default width, 6, 30 (past half the height: the whole view), 0 (nothing) and
-5 (nothing), a half-transparent border (its corners are not doubled), a gradient border, a
style in a path under the even-odd rule, in a circle and in a capsule, and `background()`
and `background(in:)` with `backgroundStyle`. Tier A exact; Tier C 0.45 % before, 0.01 % after.
Not measured: an iPhone.

Centre guides in a group (macOS 27.0.1, `paint/layer-guides`, 2026-12-27, captured twice,
identical): the group is a `ZStack`'s pile. Its views meet on their centre guides (a 60 pt
view whose horizontal centre guide is its leading edge starts at the middle of the 20 pt
view beside it), and the box around the pile is what is aligned to the content, by its
middle or its edges and not by a guide. Ours centred the views by their middles: 7 of 19
probes and 3.21 % of pixels off, now exact and 0.00 %. A layer aligned on a guide of the
app's own matched as it was: the layer hangs where the content's guide and its own meet,
each side's default standing in when it sets none, and a group's box stands in for a group. A mask's views are a column instead (`effects/mask-forms`, Effects.md).

## Clipping and opacity forms (macOS 27.0.1, `paint/clipping-forms`, 2026-12-25)

Captured twice, identical. Matched as they were: a clip shape under the even-odd rule (the
inner square is a hole), `cornerRadius(_:)` with and without antialiasing, a radius past half
the height (a capsule), a circle in a wide frame (the shorter side's), a continuous capsule,
`clipped()` cutting content wider than its frame, a clip inside a clip, a clip that takes in
an overlay reaching outside, a clipped stroke, `opacity(0)` and an opacity above one (opaque).
One opacity over two overlapping views fades each on its own, as two opacities do (the
overlap shows both), and two opacities multiply.

Changed: a shadow set outside a clip is the clipped view's (the rounded shape's, 5 pt to the
side in the fixture). Ours opened the shadow around each element inside the clip, which then
cut the shadow off, so none showed; `ClipNode` now opens a pending shadow or blur around the
clip (a blur outside a clip softens the clipped edge by the same rule; that half is modelled
on the shadow, not measured). Tier A exact; Tier C 0.86 % before, 0.05 % after.

## A tint on the controls (macOS 27.0.1 and iOS 27.2, 2026-12-26)

`paint/tint`, `dark/tint`, `ios/color/tint` and `ios/dark/tint`: the accent column again with
bordered, default and menu-picker controls added, all under `tint(.red)`. Two captures each,
identical. Red is (255, 56, 60), in dark (255, 66, 69).

| | macOS | iOS |
|---|---|---|
| `Color.accentColor` | stays the accent | stays the accent |
| `.tint` style | the tint | the tint |
| Prominent button | fills with the tint | fills with the tint |
| Bordered and default button | label in the tint over the tint at 13/255, both appearances (untinted: the ink at 19/255 under a label-colour title) | label in the tint over the tint at 46/255, 51/255 in dark (untinted: the grey fill); the default borderless label in the tint |
| Menu picker | value and chevrons in the tint over the tint at 13/255 | value and chevrons in the tint |
| Checkbox, radio button, slider fill | the tint 2.4 % towards black: (249, 55, 59); in dark 2.4 % towards white: (255, 71, 74) | (no checkbox) the slider fills with the tint itself |
| Switch | no tint in the harness's window (grey) | the tint |
| Segmented picker | no tint | no tint |
| Progress bar | no tint in the harness's window (grey) | the tint |

The shade is the same step the accent takes on macOS ((0, 122, 255) fills (0, 120, 249), in
dark (6, 126, 255)); the accent's measured constants stay, a tint goes through
`EnvironmentValues._controlShaded`. Ours drew every button and pop-up as if untinted on both
platforms, the iOS slider and menu picker in the accent, and the macOS checkbox, radio button
and slider in the unshaded tint. Tier C before and after: `paint/tint` 2.08 to 0.25 %,
`dark/tint` 2.06 to 0.25 %, `ios/color/tint` 4.24 to 0.86 %, `ios/dark/tint` 4.36 to 1.01 %.

Not measured: a tinted button pressed, a tint on a key window's switch and progress bar, the
2.4 % step for tints other than red (it is fitted to red and the accent).

### Disabled, destructive and other tints (macOS 27.0.1 and iOS 27.2, 2026-12-26)

`paint/tint-states`, `dark/tint-states`, `ios/color/tint-states`, `ios/dark/tint-states` (two
identical captures each): buttons under `tint(.red)`, disabled; destructive ones under
`tint(.green)`, enabled and disabled; a row tinted green inside the red; bordered buttons in
blue, orange, yellow, purple and gray.

| | macOS | iOS |
|---|---|---|
| Bordered or default, disabled | keeps the tint: label at 82/255 over the tint at 7/255 | the untinted disabled look (grey fill, grey label) |
| Prominent, disabled | the tint at 176/255 under a pale label | the untinted disabled look |
| Destructive, bordered | the tint (green label over green at 13/255), not red | the tint (green over green at 46/255) |
| Destructive, prominent | filled with the tint | filled with the tint |
| Destructive, borderless | (the default style is bordered) | stays red |
| A tint inside a tint | the inner one | the inner one |
| Bordered fill by tint | 13/255 for every colour, light and dark | 46/255 light, 64/255 dark; red is 51/255 in dark and yellow 51/255 in light |

Ours drew a disabled macOS button grey, kept the destructive red under a tint with an untinted
fill on iOS, and used 51/255 for every dark iOS fill. iOS's two exceptions are kept as
measured (`buttonTintedFillRedAlphaDark`, `buttonTintedFillYellowAlpha`); they apply to
`Color.red` and `Color.yellow` themselves, not to custom colours near them.

Seen in these captures and not part of this row: macOS's slider fill is about 25 pt longer
than ours and its knob a wider opaque capsule; the macOS light progress fill is an opaque
(170, 170, 170) where ours is the ink at an alpha that reads 160; iOS's dark selected segment
has no fill under it ((193, 193, 204) at 119/255 alone), ours paints it over the fill.

## Shadows of a style (macOS 27.0.1 and iOS 27.2, `paint/shadow-styles`, 2026-12-27)

`ShapeStyle.shadow(_:)` with `ShadowStyle.drop` and `.inner`, on fills, strokes and
`background(_:in:)`. Eight shapes of 80 by 60, captured twice, identical; 10.28 % of pixels
before (no shadow was drawn), 0.31 % now.

| Case | Measured | Ours before |
|---|---|---|
| `.fill(Color.blue.shadow(.drop(radius: 4)))` | the shadow a view's `shadow(radius: 4)` in the default colour (black at 33 %) would be | none |
| `.drop(color: .red, radius: 3, x: 4, y: 4)` | moved 4 pt right and 4 pt **up**: a drop shadow of a style is moved the other way down the page than a view's shadow (the same on a stroke with `y: 3`) | none |
| `.inner(radius: 4)` | the shape darkened inside its edge (black at 55 %), blurred as a shadow of radius 2 is: an inner shadow's radius comes out halved | none |
| `.inner(color: .black, radius: 3, x: 3, y: 3)` | moved 3 pt right and down, so dark along the top and left; the far edges keep the unmoved shadow | none |
| A stroke with a drop shadow | the shadow of the stroke's outline | none |
| A gradient with `.inner(radius: 6)` | as the colour | none |
| `.background(.shadow(.drop(radius: 5)), in: shape)` | the foreground style with its shadow | the style alone |
| `.shadow(.drop(radius: 3, y: 2)).shadow(.inner(color: .white, radius: 2, y: 2))` | both; the drop shadow under another shadow style is moved **down** and blurred at half its radius, as an inner one is | none |

On iOS 27.2 (`ios/drawing/shadow-styles`, the same eight shapes two to a row, iPhone SE
simulator at 2x, captured twice, identical; 0.15 % of pixels) three of these differ, and the
iOS profile draws them so:

| | macOS 27.0.1 | iOS 27.2 |
|---|---|---|
| A drop shadow of a style by itself, positive `y` | moved up | moved down, as a view's shadow |
| The radius of an inner shadow, and of a drop shadow under another shadow style | halved | as given |
| A moved inner shadow | the unmoved shadow stays along the far edges | only the moved one |
| A second drop shadow | not drawn | drawn |

### What the shadow is on, and two of a kind (`paint/shadow-targets`, `ios/drawing/shadow-targets`)

Eight more cells, each platform captured twice, identical. macOS: 3.70 % of pixels before,
0.49 % now; iOS: 0.51 %. `paint/shadow-styles` went from 0.31 % to 0.07 % with the same
changes, `ios/drawing/shadow-styles` from 0.15 % to 0.04 %.

| Case | macOS 27.0.1 | iOS 27.2 | Ours before |
|---|---|---|---|
| A symbol under `foregroundStyle(Color.blue.shadow(.drop(radius: 3, y: 3)))` | the symbol's shadow, moved up as a shape's | moved down | none |
| A symbol with `.inner(radius: 3, y: 3)` | dark inside its top edges, at the radius given and from the moved outside alone | the same | none |
| `.shadow(.drop(color: .red, radius: 2, x: -5)).shadow(.drop(color: .green, radius: 2, x: 5))` | only the first (red), drawn as a drop shadow by itself; the second is not drawn | both | both, the first at half its radius |
| Two inner shadows, moved opposite ways | both; along the edges neither is moved across, each is as dark as one unmoved shadow (40 % at the edge pixel), not two | both | each drawn twice there (64 %) |
| `Canvas` with `.style(Color.teal.shadow(.drop(radius: 3, y: 4)))` | a shadow at half the radius, moved **down**: as a drop shadow with another shadow | at the radius | none |
| `Canvas` with `.style(Color.orange.shadow(.inner(radius: 4, y: 3)))` | as a fill's | as a fill's | none |
| `.shadow(.inner(...)).shadow(.drop(radius: 3, y: 2))` | as the two the other way round: the drop at half its radius, moved down | at its radius | the drop as by itself |
| `strokeBorder` with `.inner(radius: 2, y: 2)` | the stroke's inner shadow keeps its radius and is that of the moved outside alone | the same | half the radius, with the unmoved one |

The moved inner shadow of a fill on a Mac is one blur of two casters, what is outside the
shape and the same moved, not one shadow of each over the other (which the first fixture
could not tell apart): it is drawn as a blurred group through a mask of the shape. The
symbol cells are 1055 and 356 pixels off of the 0.49 %: the symbols' outlines are stand-ins.

Not measured: a shadow style on a symbol in a rendering
mode with several colours (canvas strokes and transforms are in `canvas/style-strokes`,
Canvas.md; other bases and three shadows in `paint/shadow-bases`, below), either platform at
1x or 3x.

### On text (macOS 27.0.1, `paint/shadow-text`; iOS 27.2, `ios/drawing/shadow-text`; 2026-12-27)

Eight texts ("Mask", bold at 40 pt) with `Text.foregroundStyle(_:)` given a style with
shadows; each golden captured twice, identical. Before, ours drew the base style alone
(13.85 % of the Mac picture off); now 0.36 % on the Mac and 0.15 % on the iPhone.

| Case | macOS | iOS |
|---|---|---|
| `Color.blue.shadow(.drop(radius: 3, y: 4))` | the glyphs in **black**, their shadow at the radius, moved down | the glyphs in blue, the same shadow |
| `Color.blue.opacity(0.4)` and `.secondary` under a drop | black at 40 %, the level's grey; the shadow as faint, not seen through the glyphs | the colour itself |
| a gradient under a drop | the gradient, with the shadow | the same |
| `.shadow(.inner(...))` on the foreground, on a colour | the foreground (a colour in black), dark or light inside the top edges | on the colour |
| an inner shadow and a drop | both | both |

A drop shadow of a text's style is moved the way a view's is on both platforms (a shape's
own is moved up on a Mac). Left over: on the Mac the white inner shadow of the fifth cell
stops about 7 pt above the baseline on Apple's side and runs on in ours (2,506 pixels of
that cell); glyph edge pixels under inner shadows and beside translucent glyphs (600 to 850
pixels a cell, by up to 36 levels). Not measured: a drop under an inner
shadow, underlines, several lines, other sizes.

From the view (macOS 27.0.1, `paint/shadow-text-view`, 2026-12-28, captured twice,
identical): the same style given by the view's `foregroundStyle` casts the same shadows from
the glyphs, and the colour is not black but the colour with every channel squared: grey 128
is drawn 64, (51, 102, 153) is (10, 41, 92), blue (0, 73, 255), red (255, 12, 14), green
(11, 155, 31), orange (255, 78, 6). A gradient under the shadow is drawn as given. Before,
ours drew the base style with no shadow (11.33 % of the first four-cell capture off); now
0.10 %. Six colour cells and the gradient cell are within 5 levels everywhere; the inner
shadow cell differs at glyph edges as the text's own does. On an iPhone (iOS 27.2,
`ios/drawing/shadow-text-view`, 2026-12-28, captured twice, identical) the colour is drawn as
given, with the same shadows: ours 0.15 % of pixels with nothing changed. Not measured: a
hierarchical level or material under the shadows.

### Other bases, and three shadows (macOS 27.0.1, `paint/shadow-bases`, 2026-12-27)

Eight cells, captured twice with identical pixels. 7.04 % of pixels off before, 0.05 % now;
Tier A exact.

| Case | Measured | Ours before |
|---|---|---|
| A gradient with a drop shadow, with an inner shadow, stroked with a drop shadow | as a colour: the drop shadow up at its radius, the inner one at half | the same |
| `Color.blue.opacity(0.4).shadow(.drop(radius: 3, y: 4))` and `.secondary.shadow(…)` | the shadow falls down, at half the radius, as faint as the base (34 and 42 of 255 at the same place for 40 % and 50 %), and is not seen through the shape: the fill is the plain 40 % blue over the page | up, at the radius, seen through the shape |
| Drop, inner, drop | both drop shadows are drawn (half radius, as nested ones) with the inner one | the outer drop shadow left out, as when it is directly over another |
| A canvas shading of a gradient with a drop shadow | the gradient over its shadow | black |
| A canvas shading of a gradient with an inner shadow | the gradient alone, no shadow | black with a shadow |

Not measured: a gradient with translucent stops under a drop shadow (ours: as an opaque one),
a translucent base under an inner shadow or on a stroke or symbol, a gradient with both kinds
of shadow in a canvas (ours draws both). On an iPhone (iOS 27.2, `ios/drawing/shadow-bases`,
the same views, 2026-12-28, captured twice, identical) ours differed in 0.76 % of pixels and now in
0.01 %: a translucent fill hides its shadow there too, and a gradient's inner shadow is drawn in a
canvas, as a fill's (a Mac's canvas leaves it out). Left: under a drop, an inner and a drop shadow
together, the outermost halo is up to 11 levels lighter on an iPhone than ours.

### How a component becomes a byte (macOS 27.0.1 and iOS 27.2, 2026-12-29)

1001 greys from 0 to 1 by a thousandth, and as many opacities of black over white, in a window,
captured twice on each system, identical (a scratch capture, not kept as a golden).

- macOS rounds component × 255. That gives all but 2 of the 1001 greys (0.1 is 25 and 0.3 is 76, where
  it gives 26 and 77) and every opacity.
- iOS rounds the component as a half-precision number × 255: that gives all 1001 greys and all 1001
  opacities. The plain rounding is one level off in 24 greys and 25 opacities (0.9 is 229, not 230).
- A picture made by the renderer on its own, as `effects/blend` is, has the half-precision bytes on
  macOS too (0.1, 0.3, 0.5, 0.7 and 0.9 were read). There the background's 0.9 is 229, and
  `colorBurn` makes the one level five: (0, 0, 125), ours (0, 0, 130), in a 44 pt square.

Not followed: ours draws the plain rounding everywhere.

## Blend modes of a style (macOS 27.0.1, `paint/style-blends`, 2026-12-27)

`ShapeStyle.blendMode(_:)`, each shape over a yellow and a cyan half. Eight cells, captured
twice, identical; 6.02 % of pixels before, 0.00 % now.

| Case | Measured | Ours before |
|---|---|---|
| A fill in `Color.red.blendMode(.multiply)`, `.screen`; a gradient in `.difference`; a stroke in `Color.blue.blendMode(.multiply)`; `background(Color.green.blendMode(.overlay), in: Circle())` | blended onto what is behind | the same |
| `Color.red.blendMode(.multiply).opacity(0.5)` | the red at half, multiplied | the red at half, drawn over |
| `Circle().foregroundStyle(Color.red.blendMode(.multiply))` | the shape is multiplied | drawn over |
| `Color.red.blendMode(.multiply).shadow(.drop(radius: 3))` | the shape and its shadow multiplied as one picture | the blend was lost inside the shadow |

A foreground style with a blend mode or a shadow is kept for shapes drawn in the foreground
style; text and images take its colour. Not measured: such a style on text and symbols, a
hierarchical level of a blended style, a blend mode on an image paint.

## Not yet covered

Materials. Gradients, shadows, blend modes, masks and the dark appearance are in
`Gradient.md` and `Effects.md`. Shapes, strokes, `border`
and `Path` are in `Shape.md`; `RoundedRectangle` and `Capsule` default to continuous corners,
so only the `.circular` style uses the `fillRRect`/`clipRRect` commands.

## The semantic styles on an iPhone (iOS 27.2, `ios/drawing/semantic-styles`, `ios/drawing/style-levels`, 2026-12-28)

The views of `paint/semantic-styles` and `paint/style-levels` drawn on the simulator (each
captured twice, identical; 6.93 % and 5.66 % of pixels before, 0.00 % now). What an iPhone
does that was not modelled:

| Style | iPhone |
|---|---|
| `.link` | UIKit's link colour, (0, 122, 255) and (9, 132, 255) in the dark, not the accent; its levels a share of its alpha (0.5, 0.25, 0.18, 0.18) |
| `.placeholder` | the secondary label colour, as on a Mac (138, 138, 142 over white, 141, 141, 147 over black), not UIKit's `placeholderText`; its second level the same, its third the tertiary label colour |
| `.fill` levels | UIKit's system fills: (120, 120, 128) at 16 %, (118, 118, 128) at 12 %, (116, 116, 128) at 8 %, the fifth as the fourth; dark 32 %, then (118, 118, 128) at 24 % and 18 % twice |
| `.background` levels | UIKit's grounds: (242, 242, 247), white, and the same again for the fourth and fifth; dark (28, 28, 30), (44, 44, 46), (58, 58, 60) twice |

The separator's, the window ground's, the tint's and the foreground's levels were already
right. Not measured: these levels under `backgroundStyle(_:)` other than the three in the
fixture, and in an elevated (sheet) context.
