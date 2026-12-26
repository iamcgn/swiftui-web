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
| `Color(red:green:blue:)` | component × 255, rounded |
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

## Not yet covered

Gradients, materials, `shadow`, dark appearance, `blendMode`, `mask`. Shapes, strokes, `border`
and `Path` are in `Shape.md`; `RoundedRectangle` and `Capsule` default to continuous corners,
so only the `.circular` style uses the `fillRRect`/`clipRRect` commands.
