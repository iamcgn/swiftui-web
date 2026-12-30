# Custom drawing: draw(_:), UIBezierPath, the graphics context

`Packages/UIKitWeb/Sources/UIKitWebCore/Drawing/` (decision 0014, Phase 3): `UIBezierPath.swift`,
`GraphicsContext.swift`, `StringDrawing.swift`, `Gradients.swift`, `ImageRenderer.swift`.
Fixtures `uikit/draw/basic`, `text` and `gradient` (`Fixtures/UIKit/Draw`), compared by
pixels against the simulator (`UIKitPixelTests`); `DrawingTests` holds the mechanics.

## API

- `UIView.draw(_:)`: overridden by a view that draws itself; the runtime calls it with a
  recording graphics context as the current one and keeps the recording until
  `setNeedsDisplay`, a size change or another appearance (2026-10-09; before, every frame).
- `UIGraphicsGetCurrentContext()`, `UIGraphicsPushContext`, `UIGraphicsPopContext`; `UIRectFill`,
  `UIRectFrame`, `UIRectClip`; `UIColor.setFill()`, `setStroke()`, `set()`.
- `UIBezierPath`: `init()`, `init(rect:)`, `init(ovalIn:)`, `init(roundedRect:cornerRadius:)`,
  `init(roundedRect:byRoundingCorners:cornerRadii:)`, `init(arcCenter:radius:startAngle:endAngle:clockwise:)`,
  `init(cgPath:)`; `move`, `addLine`, `addCurve`, `addQuadCurve`, `addArc`, `close`,
  `removeAllPoints`, `append`, `apply`, `cgPath` (the substrate's `Path`), `bounds`,
  `currentPoint`, `isEmpty`, `lineWidth`, `lineCapStyle`, `lineJoinStyle`, `miterLimit`,
  `setLineDash`, `usesEvenOddFillRule`; `fill()`, `stroke()`, the blend-mode-and-alpha forms,
  `addClip()`. `contains(_:)` tests the bounds only.
- The recording context (`UIGraphicsRecordingContext`; on wasm this is what `CGContext` names, on
  Apple platforms CoreGraphics keeps that name and `UIGraphicsGetCurrentContext()` returns this
  class): `saveGState`/`restoreGState`, `translateBy`, `scaleBy`, `rotate(by:)`, `concatenate`,
  `ctm`; `setFillColor`/`setStrokeColor` (a `CGColor`, components, or grey), `setLineWidth`,
  `setLineCap`, `setLineJoin`, `setMiterLimit`, `setLineDash`, `setAlpha`, `setShadow`;
  `beginPath`, `move`, `addLine(s)`, `addCurve`, `addQuadCurve`, `addRect(s)`, `addEllipse`,
  `addArc` (both forms), `addPath`, `closePath`; `fillPath` (with a fill rule), `strokePath`,
  `drawPath(using:)`, `fill`, `stroke` (with a width), `fillEllipse`, `strokeEllipse`,
  `strokeLineSegments`; `clip` (with a rule, to a rect, to rects); transparency layers;
  `setBlendMode` and `clear` (see "The rest"). Accepted without effect: the antialiasing
  switches (the painters always antialias).

## How it works

`UIView.drawContent` (what the built-in views override to paint) replays the view's recording
for any other view, running `draw(bounds)` with a recorder pushed as the current context when
there is none (`UIView.drawingCache`: the commands in the view's coordinates, the scale and
appearance they were made for, whether they blend). The recorder keeps CoreGraphics's state
(transform, colours, line style, alpha, shadow, blend mode) on a save/restore stack and emits
display list commands: paths are transformed by the current transform when painted (stroke
widths scale with it), clips become `save` + `clipPath` closed at the matching
`restoreGState`, shadows wrap each fill or stroke in a shadow group. At paint time the
commands move by the layer's absolute origin (a top-level `concat`, which string and image
drawing record under, folds the move in), so the list is the one an absolute recording gives.
The view's traits are current while it draws (`UIColor.label.setFill()` resolves them).
`setNeedsDisplay` (the view's, not the layer's, which only asks for a frame) drops the
recording; a view that draws nothing costs an empty recorder once.

## Measured

`uikit/draw/basic` (shapes through UIBezierPath: a rounded rect, a stroked circle, a triangle, a
dashed line, an even-odd ring; the context: a rotated square, an ellipse clip, a shadow, a
stroked rect, a round-capped line) renders within 0.16 % of the simulator's pixels through the
CoreGraphics painter: the transforms, dashes, even-odd fills, clips and shadow match. UIKit's
`UIBezierPath.addArc(clockwise:)` runs clockwise on screen (y down), which is the substrate's
counter-clockwise flag.

## Strings and images (2026-09-11, `uikit/draw/text`)

`Drawing/StringDrawing.swift`. `draw(at:withAttributes:)` (unwrapped), `draw(in:withAttributes:)`
(wrapped to the rect's width, the lines that fit its height), `size(withAttributes:)` and
`boundingRect(with:options:attributes:context:)` on strings; `NSAttributedString.draw(at:)`,
`draw(in:)`, `size()` and `boundingRect` reading the attributes at the string's start
(`.font`, `.foregroundColor`, `.paragraphStyle`; the class is Foundation's on Apple platforms
and a one-dictionary stand-in on wasm); `NSParagraphStyle` / `NSMutableParagraphStyle` with
`alignment` and `lineBreakMode`; `UIImage.draw(at:)` and `draw(in:)` for symbols (the symbol
painter, tinted) and catalog images (an image draw). Everything is recorded between a concat of
the context's transform and a restore, inside the context's shadow group, with its alpha
(images under 1 in an opacity group). Defaults without attributes: the 12 pt system font in
black. Measured: a string's first baseline sits at the font's ascender below the point, lines
one line pitch apart; a right-aligned or centred paragraph places each line by its ink width in
the rect. The fixture (a semibold title with a line under its measured width, right-aligned and
centred lines, an attributed string, text wrapped to 150 pt, a rotated string, a 40 pt tinted
star) renders within 2.6 % of the simulator's pixels, the star's glyph shape from the symbol
table making most of the difference; the CoreText engine wraps the fox sentence on the same
words. Open: per-range attributes, underline and strikethrough, `NSMutableAttributedString`,
`UIImage.draw` with blend modes.

## Gradients and image contexts (2026-09-12, `uikit/draw/gradient`)

`Drawing/Gradients.swift`, `Drawing/ImageRenderer.swift`.

- `CGGradient(colorsSpace:colors:locations:)` (a `CFArray` of `CGColor`s, the locations as an
  array or nil for evenly spaced) and `init(colorSpace:colorComponents:locations:count:)`. The
  class is `UIGraphicsGradient` in `UIKitWebCore`; the thin `UIKit` module declares the
  `CGGradient` typealias beside its re-export of CoreGraphics, and Swift's shadowing rule (a
  module's declarations hide same-named ones in the modules it re-exports) makes a file that
  imports UIKit see only it, so `locations: nil` resolves (a real `CGGradient` cannot be read
  back; `CGGradientShadowTests`). A file that also imports `WebGraphics`, which re-exports
  CoreGraphics, sees both classes and must pass the locations as an array (`[0, 1]` picks the
  array overload over the pointer one; `nil` is ambiguous). On wasm the module also provides
  `CGColorSpace` (`CGColorSpaceCreateDeviceRGB()`, `CGColorSpaceCreateDeviceGray()`), `CFArray`
  (`[Any]`) and `CGGradientDrawingOptions`.
- `drawLinearGradient(_:start:end:options:)`, `drawRadialGradient(_:startCenter:startRadius:endCenter:endRadius:options:)`:
  each becomes one `fillGradient` of the region CoreGraphics paints, inside the current clip:
  the band between the perpendiculars through the two points (extended past either end by the
  options), or the end circle minus the start circle (even-odd; the options extend to the plane
  or fill the start circle). Points go through the current transform, radii by its magnitude.
  The stops are the colours as given: CoreGraphics blends them linearly in the colour space,
  as Canvas2D and the CoreGraphics painter do, so nothing is expanded in Oklab (SwiftUI's
  gradients are). A radial gradient whose circles have different centres is the display
  list's `focalRadial` kind (added for this; Canvas2D's `createRadialGradient` and
  CoreGraphics's `drawRadialGradient` take both circles). The context's alpha multiplies the
  stops; the shadow wraps the fill.
- `UIGraphicsImageRenderer(size:)` / `(bounds:)` / with a `UIGraphicsImageRendererFormat`
  (`scale`, `opaque`, `preferredRange`; `.default()` is the screen's scale): `image(actions:)`
  runs the block with a fresh recording context as the current one (the
  `UIGraphicsImageRendererContext` offers `cgContext`, `format`, `fill`, `stroke`, `clip(to:)`,
  `currentImage`) and returns a `UIImage` whose `drawing` (`UIImageDrawing`: commands, size,
  scale) is the recording. `UIGraphicsBeginImageContext(WithOptions)`,
  `UIGraphicsGetImageFromCurrentImageContext()` and `UIGraphicsEndImageContext()` do the same
  through a context stack. The image is a vector recording, not a bitmap: `draw(at:)`,
  `draw(in:)` and `UIImageView` replay it between a save, a concat scaling the recording into
  the rectangle, and a restore, so it stays sharp at any size; the rendering mode and tint
  do not apply to it (open), nor does `Image(uiImage:)` carry it into SwiftUI yet.

Measured: `uikit/draw/gradient` (a linear gradient clipped to a rect, a radial one with offset
centres in a clipped circle, a rendered badge drawn at its size and scaled) within 0.09 % of the
simulator's pixels. The radial highlight sits where the start centre is, as the simulator draws it.

Open: tinting of rendered images (`pngData()` works, below).

`UIImage.pngData()` (2026-09-18): a recorded drawing rasterised by the host's `ImageRasterizer`
(`UIKitScene.imageRasterizer`: the canvas host paints it into a canvas of its own and reads a
PNG data URL; the native host paints it with CoreGraphics); nil headless and for catalog
images and symbols. `jpegData` returns the same PNG.

## The rest (2026-10-09, `uikit/draw/rest`)

`Drawing/GraphicsContext.swift`, `StringDrawing.swift`, `CGPathBridge.swift`; the fixture
renders within 0.96 % of the simulator's pixels, the blend modes and `clear` exact.

- Blend modes: `setBlendMode` (the state, until the state is restored), `UIBezierPath.fill(with:alpha:)`
  / `stroke(with:alpha:)`, `UIImage.draw(at:blendMode:alpha:)` / `draw(in:blendMode:alpha:)`,
  `UIGraphicsImageRendererContext.fill(_:blendMode:)` / `stroke(_:blendMode:)`,
  `UIRectFillUsingBlendMode` / `UIRectFrameUsingBlendMode`. Every painted operation with a mode
  goes in a `beginBlend` group over its bounds (the shadow group inside), and a drawing that
  blends or clears is painted inside a group of the view's own, opened before the view's
  background: the modes composite against the background and the earlier drawing, as
  CoreGraphics composites in the layer's backing store, not against what lies beneath the view
  (a red circle multiplied over the view's half-transparent yellow ground is (255, 50, 30) on
  the simulator and here). CoreGraphics's `.clear` is the display list's `destinationOut`
  with an opaque ink, so it erases the whole shape whatever the colour's alpha. `.copy`,
  `.sourceIn`, `.sourceOut`, `.destinationIn`, `.destinationAtop` and `.xor` are the display
  list's Porter-Duff groups, the view's own painting being the destination; the five that
  change the destination where the source is clear are confined to the fill's or stroke's shape
  by a clip around their group, as CoreGraphics composites inside the shape only (the rule the
  Canvas measured on macOS 27, canvas/porter-duff), except under a shadow, whose group
  composites over its bounds. `.plusDarker` composites only natively (Canvas2D
  has no plus-darker operation: the browser composites it normally). `UIRectFill` and `UIRectFrame` composite
  normally whatever the context's mode, as UIKit's do (the simulator's orange rectangle under
  `setBlendMode(.multiply)` is the plain orange).
- `clear(_:)`: a `destinationOut` fill of the rectangle inside the view's group, so the view's
  background and drawing go and what lies beneath the view shows (the grey band behind the
  fixture's yellow view).
- Attributed strings draw every range in its own font and colour (the paragraph style read at
  the start), with `.underlineStyle` and `.strikethroughStyle` (any non-zero value; the
  `NSUnderlineStyle` option set is declared here, Foundation keeps it in UIKit and AppKit) in
  `.underlineColor` / `.strikethroughColor` or the text's colour; `NSMutableAttributedString`'s
  `append`, `addAttributes`, `setAttributes`, `removeAttribute`, `replaceCharacters`. Measured:
  UIKit's string drawing does not snap the lines to pixels (they antialias at fractional
  positions); the underline is at least a point thick (1 pt at 15 and 17 pt, the regular face's
  CoreText thickness at 24 pt bold: 2.23) with its top a whole number of points below the
  baseline (the table's centre less half the thickness, rounded: 2 pt at 15 and 17; 24 pt bold
  measures 2.58 where the regular table says 2.17, a half-point residue left open); the
  strikethrough centres on half the x-height, its thickness the table's. Unbounded entries per
  run join the recorded metrics (the recorded engine keys same-font runs merged).
- `CGPath` / `CGMutablePath`: on Apple platforms CoreGraphics's, converted through
  `applyWithBlock` for `UIBezierPath(cgPath:)`, `UIBezierPath.append(_:)`, the context's
  `addPath(_:)` and `CAShapeLayer.setPath(_:)` (`UIBezierPath.cgPath` stays the substrate's
  `Path`); on wasm the module's own classes over a `Path` (`init(rect:transform:)`,
  `init(ellipseIn:)`, `init(roundedRect:…)`, `move`, `addLine(s)`, `addCurve`, `addQuadCurve`,
  `addRect(s)`, `addEllipse`, `addRoundedRect`, both `addArc`s, `addPath`, `closeSubpath`,
  `boundingBox`, `currentPoint`, `contains`, copies). `clockwise` on a CGPath or CGContext arc
  is CoreGraphics's (y up) sense, so in the view's flipped space `false` runs through
  increasing angles, clockwise on screen — the opposite of `UIBezierPath.addArc`'s flag, which
  is the screen's (measured: a `clockwise: false` arc from π to 0 bulges downward). A
  pentagram (even-odd), an arc path filled and stroked, a rotated box with an ellipse cut out
  match the simulator.

## Layers that draw themselves (2026-12-28)

A layer that isn't a view's draws its own content, modelled on Core Animation's documented
behaviour, not measured: when it needs display (`setNeedsDisplay`, and a new layer's first
frame), `display()` asks the delegate's `display(_:)`; a delegate that implements it updates
the layer itself and neither drawing callback runs, as in Core Animation. Otherwise `draw(in:)`
records into a context
whose origin is the top left of the layer's bounds, as on iOS (UIKit drawing goes there once the
context is pushed with `UIGraphicsPushContext`). A `CALayer` subclass overrides `draw(in:)`; the
default asks the delegate's `draw(_:in:)` after `layerWillDraw(_:)`. A view's layer whose class
overrides `draw(in:)` draws that too, in place of nothing (its view's `draw(_:)` is separate).
The drawing is the layer's content: under its sublayers and border, hidden by `contents` when
that is set. When only the size changes the drawing is kept and stretched to the new bounds
(only the `resize` gravity stretches; the others keep its size), unless
`needsDisplayOnBoundsChange` draws it again at the new size; any other repaint the layer
asks for in the same frame draws it again too. Such a layer also lays out its
sublayers before it paints whenever its size changes, a sublayer is added or taken away, or
`setNeedsLayout()` asks: `layoutSublayers()`, whose default asks the delegate's
`layoutSublayers(of:)` (`layoutIfNeeded()` runs it at once, and `needsLayout()` says whether it
is due). A view's layer leaves its layout to its view. The delegate's requirements are each
optional; `action(for:forKey:)` isn't asked.

## CATiledLayer (2026-12-28)

A `CATiledLayer` draws its content one tile at a time. Each tile is `tileSize` pixels (256 by
256 by default), so at a scale of 2 a tile is 128 points. The layer calls `draw(in:)` once per
tile with the context clipped to that tile, and `ctx.boundingBoxOfClipPath` returns the tile's
rect. A view whose `layerClass` is `CATiledLayer` gets one `draw(_:)` call per tile instead,
and the rect it receives is the tile.

Only the tiles that can be seen are drawn: those on screen and inside every superlayer that
masks to its bounds (a scroll view, for example). When scrolling brings another tile into
view, that tile is drawn the next time the layer paints, and the tiles already drawn are kept.
`setNeedsDisplay` throws them all away and draws the visible tiles again. So does changing
the tiled layer's own position, bounds or transform, which iOS would only move: the picture
is the same, it just costs a redraw. A new `contentsScale` or `tileSize` makes a new grid of
tiles, so the tiles drawn on the old grid are dropped and the visible ones drawn again at the
new size (2026-12-29).

On iOS the tiles are drawn on background threads and fade in over `fadeDuration()` (0.25 s).
Here they're drawn at once, on the main thread, and show without fading. The drawing is
recorded as vector commands, so it stays sharp at any zoom. That means one level of detail is
enough: `levelsOfDetail` and `levelsOfDetailBias` are accepted but change nothing.

`boundingBoxOfClipPath` also works on any recording context: it gives the clip's bounding box
in the context's current coordinates. Without a clip it's the canvas of an image context, or
an unbounded rect.

## Layer contents: centre, filters and group opacity (2026-12-28)

A layer's `contentsCenter` marks the part of its image that stretches, in unit coordinates
with the first row at the top. When the image is scaled, it's drawn in nine parts: the
corners keep their size, the edge parts stretch along their edge only, and the middle
stretches both ways, as a resizable image's insets do. When the frame is too small for the
fixed parts, they shrink in proportion and the middle has no size. The parts are cut at whole
pixels. A middle narrower or shorter than one pixel, a zero size included, grows to one pixel,
as Apple's documentation says, so the stretched band always has a pixel to stretch
(2026-12-29).

`magnificationFilter` applies when the image is drawn larger than its pixels and
`minificationFilter` when it's drawn smaller. `nearest` draws hard pixels; `linear` and
`trilinear` draw them smooth. The browser honours this for an image file. A bitmap made in
code is always drawn smooth. `minificationFilterBias` is kept but changes nothing.

`allowsGroupOpacity` false applies the layer's opacity to its own drawing and to each
sublayer on its own, so overlapping sublayers show through one another. True, the default,
fades the layer and its sublayers as one picture. A replicator's copies take the opacity
together.

`allowsEdgeAntialiasing`, `edgeAntialiasingMask` and `drawsAsynchronously` are kept but
change nothing: every edge is drawn smooth, and drawing is recorded on the main thread.
`preferredFrameSize()` answers the bounds' size through the transform's affine part. A
subclass's `needsDisplay(forKey:)` makes `setValue(_:forKey:)` on that key mark the layer for
display; a property animation of a custom key doesn't redraw it yet.

## Images (2026-10-09, `uikit/imageview/modes`, `uikit/imageview/tints`)

`Controls/UIImageView.swift`. `UIImage(data:scale:)` reads the PNG or JPEG header for the
pixel size (a 40 × 40 PNG is 40 points at scale 1) and keeps the bytes; the painters load it as
a `data:` URL (the canvas host's image loader takes one, the native painter decodes the
base64 payload with ImageIO). `pngData()` returns those bytes for a PNG-made image (a
recorded drawing is still rasterised by the host), `jpegData` the bytes of a JPEG-made one.
`UIImage.animatedImage(with:duration:)` holds its frames; an image view given one plays it
at once, and `animationImages` / `animationDuration` / `animationRepeatCount` /
`startAnimating` / `stopAnimating` / `isAnimating` cycle frames on the scene's clock (a 30th
of a second per frame without a duration; the view shows `image` again when the repeats are
done; `highlightedAnimationImages` while highlighted).

Measured on the simulator: every content mode of a clipped 100 × 70 view holding the 80 × 60
photo and an unclipped aspect-fill view drawing past its frame (`modes`, 0.00 % off); the
template icon in the view's tint and as original, a plain image as a template in red and
`withTintColor(.systemGreen)`, a bold 32 pt symbol in orange, a 4 × 4 checker from PNG data
scaled to 48 with the simulator's interpolation, the badge through `pngData()` and back, a
view sized to its image (`tints`, 0.72 %). The real-UIKit fixture kit loads catalog images
from disk (`UIKitFixtureImage.named`), since the SwiftPM harness has no compiled catalog.

`UIImage(contentsOfFile:)` reads the file and takes the scale from an `@2x` or `@3x` name.
Resizable images (2026-12-30, modelled on UIKit's documented behaviour, not measured):
`resizableImage(withCapInsets:resizingMode:)` keeps `capInsets` (points) and `resizingMode`,
and image views, `draw(in:)` and controls draw the image in nine parts, the caps at their size
and the edges and middle tiled (`resizableImage(withCapInsets:)`'s default) or stretched;
copies such as `withTintColor` keep them. `stretchableImage(withLeftCapWidth:topCapHeight:)`
gives the right and bottom caps as the rest of the image but one point, stretched, and a zero
cap stretches that way whole. A catalog image the catalog slices draws in nine parts as it
comes, though its `capInsets` reads zero. Caps apply to bitmap images (data and catalog
files); symbols and recorded drawings are scaled whole.

Open: `preferredSymbolConfiguration` on the view, HEIC and other formats (the header parser
knows PNG, JPEG, GIF and WebP), caps on symbols and recorded drawings, the catalog's slicing
in `capInsets`.

## CGImage, image sources and orientation (2026-11-03)

On wasm and Linux `CGImage` is WebGraphics's (`Images/CGImage.swift`; Apple's platforms keep
CoreGraphics's). It describes what to draw rather than holding decoded pixels: a frame of an
image file (PNG, JPEG, GIF, WebP; `Images/ImageFiles.swift` reads each header for the pixel
size, EXIF orientation, frame count, frame delays and loop count), a premultiplied RGBA bitmap,
or a recording of drawing commands, plus a crop. `CGImage(width:height:bitsPerComponent:...)`
takes 8-bit, 32-bit pixels with alpha first, last or skipped in either byte order;
`dataProvider` hands a bitmap's pixels back; `cropping(to:)` keeps the content and narrows the
crop. A bitmap's PNG is written by `_PNGEncoder` (stored deflate blocks, no compressor). Files
are drawn the way browsers decode them, upright, so a JPEG whose EXIF orientation turns it a
quarter reports its turned size.

`UIImage(cgImage:scale:orientation:)` keeps the CGImage for `cgImage` and shows it turned by
any of the eight orientations (`imageOrientation`); an upright whole file or bitmap becomes a
`data:` URL, anything else a recording. An image made from data or a drawing makes its
CGImage when asked. In a context (`CGImageDrawing.swift`), `draw(_:in:)` draws a CGImage the
way CoreGraphics does, its first row at the rectangle's maximum y, and `makeImage()` turns what
an image context has drawn into a CGImage; the context reports its pixel size and holds no
pixels (`data` is nil). A bitmap context made over caller memory (`CGContext(data:…)` with a
buffer, made from any isolation; `BitmapMemory.swift`) paints into that memory in its own
layout (8-bit RGB with premultiplied or skipped alpha in either byte order, 8-bit grey, 8-bit
alpha): rectangles fill and clear, paths fill (nonzero or even-odd) and stroke (their outline,
as CoreGraphics strokes), antialiased by a scanline pass sampled on four lines per pixel row, a
turned rectangle fills as a polygon, bitmap images draw in scaled through an axis-aligned
transform, all inside the clip (a pixel paints when its centre is inside every clip path, by
its fill rule), and `makeImage()` is the memory's pixels. Linear and radial gradients paint into
it too, each covered pixel taking the gradient's colour at its centre, blended between the stops
component by component as CoreGraphics blends them, with the context's alpha (a two-circle
gradient takes the largest circle through the pixel). Blend modes reach it as well: what is
painted is combined with the pixel there by the mode's formula (the separable and non-separable
blends inside source-over, the Porter-Duff operators, plusDarker and plusLighter), `.clear` erases
whatever the colour, and an antialiased edge mixes the result in by its coverage. Text, shadows
and image files (which only the browser decodes) do not reach the memory. A layer's `contents` CGImage is painted in place of the view's own
drawing, honouring `contentsRect`, `contentsScale` and `contentsGravity` (with iOS's top and
bottom swapped). `display(_:)` on the layer's view runs when the layer needs display.

`import ImageIO` (Packages/Shadows, `WebImageIO`) gives `CGImageSource` over the same
headers: creation from data, a URL, a data provider or incrementally; type, count, status,
properties (pixel size, orientation and the GIF, PNG and WebP frame dictionaries with their
delays and loop counts) and images and thumbnails per frame. `import MobileCoreServices`
gives the `kUTType` constants. Tested in `CGImageTests`.

Open: decoding pixels of a file or a recording (`dataProvider` is nil for them),
`CGImageDestination`, Core Image, vImage.

## Documents (2026-11-14)

`NSAttributedString(data:options:documentAttributes:)` and `init(url:options:documentAttributes:)`
read plain text and HTML (`DocumentType.plain`, `.html`; without a type, markup is read as HTML).
The encoding is the `characterEncoding` option, else the document's `<meta charset>`, else UTF-8.
HTML text takes its style from its tags (bold for `b`, `strong`, `th` and headings at 2, 1.5,
1.17, 1, 0.83 and 0.67 times the base; italic for `i`, `em`, `cite`; underline for `u` and links;
strikethrough for `s` and `del`; Courier at 9.75 pt for `code`, `pre`, `kbd`, `samp`, `tt`), then
the document's `<style>` rules (tag, class and id selectors, compound and descendant, applied by
specificity; pseudo-classes, attribute selectors and at-rules are skipped), then its own `style`
attribute. Sizes are CSS pixels at three quarters of a point, so the base is Times 12, as UIKit's
importer gives. Blocks end their line, `br` breaks one, list items take a tab, a bullet or their
number and a tab, white space collapses outside `pre`, and `head`, `script` and `display:none`
are not text. `documentAttributes` receives the type, the encoding and the title. RTFD throws.

RTF (2026-12-30, modelled on the RTF 1.9 specification and Cocoa's writer, not measured):
`DocumentType.rtf`, or a document that starts `{\rtf`. Groups keep the formatting they inherit
and control words change it; destinations not shown (style sheets, pictures, headers, list
tables, any `\*` group not known) are skipped. Fonts come from the font table by name, a
PostScript name's `-Bold`, `-Italic` and `-Oblique` giving the face, and text with no font is
Helvetica 12; colours come from the colour table, whose first, automatic entry sets no colour.
`\b`, `\i`, `\ul`, `\strike`, `\fs` (half-points), `\cf`, `\cb` and `\highlight`, `\up` and `\dn`
format characters, and `\plain` resets them; `\par` ends a paragraph and `\pard` resets its
`\ql`/`\qc`/`\qr`/`\qj` alignment, `\li`, `\ri` and `\fi` indents (the first line's from the
left indent), `\sb` and `\sa` spacing and `\sl` line spacing (at least, exactly when negative, or
a multiple with `\slmult1`), all in twips. `\tab`, `\line` (a line separator), `\~`, `\-`, `\_`
and the named quotes, dashes and bullet are characters; `\uN` reads a UTF-16 unit, surrogate
pairs included, and drops its `\uc` fallbacks; `\'hh` is a Windows-1252 byte. A HYPERLINK
field's result is a link, and the `\info` group's `\title` is the title. Not read: tables, list
numbering, pictures, styles, `\super` and `\sub`, character spacing and page setup.

Paragraphs (2026-12-30, modelled on CSS and UIKit's documented attributes, not measured) take an
`NSParagraphStyle` built on the default attributes' one: `text-align` (or `<center>`, or an
`align` attribute on a block or cell) gives the alignment, `text-indent` the first line's indent,
`line-height` a multiple when it is a number or percentage and a fixed height (minimum and
maximum) when it is a length, and `direction` or `dir` the writing direction. They inherit into
the blocks inside, as in CSS, and each paragraph, its closing line break included, takes the
style of its first character. Margins and padding don't indent the text.

`AttributeScopes.UIKitAttributes` (`\.uiKit`) names UIKit's keys for `AttributedString`: font,
foreground and background colour, underline and strikethrough styles and colours, kern and
baseline offset, each under its `NSAttributedString.Key` name, so `AttributedString(text,
including: \.uiKit)` keeps them and `NSAttributedString(attributedString)` gives them back.
`Text(AttributedString)` shows a UIKit font (its size, weight, slant and monospacing), foreground
colour, underline and strikethrough. This is how HighlightSwift and Highlightr colour code.

## PDF renderers and PDFKit (2026-11-15)

`UIGraphicsPDFRenderer` runs its drawing block with a fresh recording context for each
`beginPage()` (drawing made before the first page goes nowhere, as in UIKit) and writes the pages
as a PDF 1.4 file: a page tree, one content stream per page and the document information. Each
page is flipped to UIKit's top-left origin with `1 0 0 -1 0 h cm`, so the recording's commands go
out as they are: `q`/`Q` for saves, `cm` for transforms, `re`/`m`/`l`/`c`/`h` for geometry
(quadratic curves raised to cubics), `W n` for clips, `f`/`f*`/`S` for fills and strokes with
their line style, colours as `rg`/`RG` and alpha through an ExtGState. Text is drawn in the
standard face nearest its font (Helvetica, Times for serif families, Courier for monospaced ones,
bold from semibold up) in WinAnsi, with a text matrix that turns the glyphs back upright.
Images, shadows, filters and backdrop blurs have no operators here and are left out; a gradient
fills with its middle colour.

The process also keeps each page's recording, under a marker it writes in the file's
information. `PDFDocument(url:)` and `PDFDocument(data:)` look the marker up, so a file of ours
opens with its pages, text and thumbnails exactly as drawn (Basic-Car-Maintenance's maintenance
report and its share thumbnail). Another PDF is read from its bytes for its version, its
information strings (WinAnsi or UTF-16) and each page object's media box, an inherited one
included; its pages draw blank, and a file whose pages sit in compressed object streams shows
none. `PDFPage.thumbnail(of:for:)` fits the page's proportions inside the size asked for, on white.

