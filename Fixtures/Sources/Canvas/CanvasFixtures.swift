// Canvas fixtures: immediate-mode drawing through GraphicsContext (fills, strokes, text,
// transforms, opacity, clipping) and the canvas's sizing in a stack and a frame.
import SwiftUI
import FixtureKit

public enum CanvasFixtures {
    /// Shapes, a stroked path, text, a translated and rotated square, opacity and a clip.
    public static let basic = Fixture("canvas/basic", size: CGSize(width: 320, height: 240)) {
        Canvas { context, size in
            context.fill(Path(CGRect(x: 10, y: 10, width: 60, height: 40)), with: .color(.red))
            context.fill(Path(ellipseIn: CGRect(x: 90, y: 10, width: 40, height: 40)), with: .color(.blue))
            var line = Path()
            line.move(to: CGPoint(x: 150, y: 10))
            line.addLine(to: CGPoint(x: 230, y: 50))
            line.addLine(to: CGPoint(x: 150, y: 50))
            context.stroke(line, with: .color(.green), lineWidth: 3)
            context.draw(Text("Canvas"), at: CGPoint(x: 40, y: 80), anchor: .center)
            context.draw(Text("Corner"), in: CGRect(x: 100, y: 70, width: 100, height: 20))
            var moved = context
            moved.translateBy(x: 40, y: 120)
            moved.rotate(by: .degrees(45))
            moved.fill(Path(CGRect(x: -15, y: -15, width: 30, height: 30)), with: .color(.orange))
            var faded = context
            faded.opacity = 0.5
            faded.fill(Path(CGRect(x: 100, y: 100, width: 60, height: 40)), with: .color(.purple))
            var clipped = context
            clipped.clip(to: Path(ellipseIn: CGRect(x: 200, y: 90, width: 60, height: 60)))
            clipped.fill(Path(CGRect(x: 200, y: 90, width: 30, height: 60)), with: .color(.black))
            context.fill(Path(CGRect(x: size.width - 20, y: size.height - 20, width: 20, height: 20)), with: .color(.gray))
        }
        .probe("canvas")
    }

    /// A canvas fills its stack's width and shares the height; a frame sizes it.
    public static let sizing = Fixture("canvas/sizing", size: CGSize(width: 320, height: 240)) {
        VStack(spacing: 8) {
            Text("Above").probe("above")
            Canvas { context, size in
                context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.red))
            }
            .probe("fill")
            Canvas { context, size in
                context.fill(Path(ellipseIn: CGRect(origin: .zero, size: size)), with: .color(.blue))
            }
            .frame(width: 80, height: 50)
            .probe("framed")
        }
        .probe("stack")
    }

    /// Images at a size and at their own, a system symbol, `symbols` resolved by tag, a blend
    /// mode, blur, shadow and greyscale filters, and a tiled image shading (the symbol glyph and
    /// the filters are approximate).
    public static let images = Fixture("canvas/images", size: CGSize(width: 320, height: 240)) {
        Canvas { context, size in
            context.draw(Image("swatch"), in: CGRect(x: 10, y: 10, width: 60, height: 40))
            context.draw(Image("swatch"), at: CGPoint(x: 120, y: 30))
            context.draw(Image(systemName: "star.fill"), at: CGPoint(x: 200, y: 30))
            if let label = context.resolveSymbol(id: "label") { context.draw(label, at: CGPoint(x: 60, y: 90)) }
            if let box = context.resolveSymbol(id: "box") { context.draw(box, in: CGRect(x: 120, y: 70, width: 50, height: 30)) }
            var blended = context
            blended.blendMode = .multiply
            blended.fill(Path(CGRect(x: 200, y: 70, width: 50, height: 40)), with: .color(.yellow))
            blended.fill(Path(CGRect(x: 225, y: 85, width: 50, height: 40)), with: .color(.cyan))
            var blurred = context
            blurred.addFilter(.blur(radius: 3))
            blurred.fill(Path(ellipseIn: CGRect(x: 10, y: 140, width: 50, height: 50)), with: .color(.red))
            var shadowed = context
            shadowed.addFilter(.shadow(color: .black.opacity(0.5), radius: 4, x: 2, y: 2))
            shadowed.fill(Path(CGRect(x: 90, y: 140, width: 50, height: 40)), with: .color(.green))
            var grey = context
            grey.addFilter(.grayscale(1))
            grey.fill(Path(CGRect(x: 170, y: 140, width: 40, height: 40)), with: .color(.blue))
            context.fill(Path(CGRect(x: 230, y: 140, width: 70, height: 60)), with: .tiledImage(Image("swatch"), scale: 0.5))
        } symbols: {
            Text("Sym").tag("label")
            Color.purple.tag("box")
        }
        .probe("canvas")
    }

    /// `clipToLayer`: a layer's alpha masks what is drawn after it, and `.inverse` masks by what
    /// the layer leaves uncovered. Each 60 × 40 cell fills its whole rect after one clip.
    public static let clipLayer = Fixture("canvas/clip-layer", size: CGSize(width: 320, height: 240)) {
        Canvas { context, size in
            func cell(_ column: Int, _ row: Int) -> CGRect { CGRect(x: 10 + CGFloat(column) * 78, y: 10 + CGFloat(row) * 58, width: 60, height: 40) }
            func ellipse(_ rect: CGRect) -> Path { Path(ellipseIn: rect.insetBy(dx: 12, dy: 6)) }
            // Row 0: the layer as a mask, inverted, inverted at half opacity, and at half opacity.
            var plain = context
            plain.clipToLayer { $0.fill(ellipse(cell(0, 0)), with: .color(.black)) }
            plain.fill(Path(cell(0, 0)), with: .color(.red))
            var inverse = context
            inverse.clipToLayer(options: .inverse) { $0.fill(ellipse(cell(1, 0)), with: .color(.black)) }
            inverse.fill(Path(cell(1, 0)), with: .color(.blue))
            var inverseHalf = context
            inverseHalf.clipToLayer(opacity: 0.5, options: .inverse) { $0.fill(ellipse(cell(2, 0)), with: .color(.black)) }
            inverseHalf.fill(Path(cell(2, 0)), with: .color(.blue))
            var half = context
            half.clipToLayer(opacity: 0.5) { $0.fill(ellipse(cell(3, 0)), with: .color(.black)) }
            half.fill(Path(cell(3, 0)), with: .color(.red))
            // Row 1: a half-transparent layer, a stroked layer, an inverse inside a plain layer,
            // and two inverse layers.
            var soft = context
            soft.clipToLayer(options: .inverse) { $0.fill(ellipse(cell(0, 1)), with: .color(.black.opacity(0.5))) }
            soft.fill(Path(cell(0, 1)), with: .color(.blue))
            var ring = context
            ring.clipToLayer(options: .inverse) { $0.stroke(ellipse(cell(1, 1)), with: .color(.black), lineWidth: 6) }
            ring.fill(Path(cell(1, 1)), with: .color(.green))
            var both = context
            both.clipToLayer { $0.fill(ellipse(cell(2, 1)), with: .color(.black)) }
            both.clipToLayer(options: .inverse) { $0.fill(Path(cell(2, 1).insetBy(dx: 24, dy: 0)), with: .color(.black)) }
            both.fill(Path(cell(2, 1)), with: .color(.purple))
            var twice = context
            twice.clipToLayer(options: .inverse) { $0.fill(Path(cell(3, 1).insetBy(dx: 24, dy: 0)), with: .color(.black)) }
            twice.clipToLayer(options: .inverse) { $0.fill(Path(cell(3, 1).insetBy(dx: 0, dy: 14)), with: .color(.black)) }
            twice.fill(Path(cell(3, 1)), with: .color(.orange))
            // Row 2: a gradient layer, a layer beside the drawing, a stroke and a translucent
            // fill under an inverse layer.
            var fade = context
            fade.clipToLayer(options: .inverse) {
                $0.fill(Path(cell(0, 2)), with: .linearGradient(Gradient(colors: [.black, .black.opacity(0)]),
                                                                 startPoint: CGPoint(x: cell(0, 2).minX, y: 0), endPoint: CGPoint(x: cell(0, 2).maxX, y: 0)))
            }
            fade.fill(Path(cell(0, 2)), with: .color(.red))
            var beside = context
            beside.clipToLayer(options: .inverse) { $0.fill(ellipse(cell(0, 3)), with: .color(.black)) }
            beside.fill(Path(cell(1, 2)), with: .color(.blue))
            var stroked = context
            stroked.clipToLayer(options: .inverse) { $0.fill(Path(cell(2, 2).insetBy(dx: 20, dy: -10)), with: .color(.black)) }
            stroked.stroke(Path(cell(2, 2).insetBy(dx: 4, dy: 4)), with: .color(.black), lineWidth: 8)
            var faded = context
            faded.opacity = 0.5
            faded.clipToLayer(options: .inverse) { $0.fill(ellipse(cell(3, 2)), with: .color(.black)) }
            faded.fill(Path(cell(3, 2)), with: .color(.purple))
            // Row 3: a moved context's inverse layer, and a layer over an earlier fill.
            var moved = context
            moved.translateBy(x: cell(0, 3).midX, y: cell(0, 3).midY)
            moved.rotate(by: .degrees(30))
            moved.clipToLayer(options: .inverse) { $0.fill(Path(CGRect(x: -8, y: -8, width: 16, height: 16)), with: .color(.black)) }
            moved.fill(Path(CGRect(x: -20, y: -15, width: 40, height: 30)), with: .color(.orange))
            context.fill(Path(cell(1, 3)), with: .color(.yellow))
            var over = context
            over.clipToLayer(options: .inverse) { $0.fill(ellipse(cell(1, 3)), with: .color(.black)) }
            over.fill(Path(cell(1, 3)), with: .color(.blue))
            over.fill(Path(ellipseIn: cell(2, 3)), with: .color(.green))
        }
        .probe("canvas")
    }

    private struct LayerStopped: Error {}

    /// `drawLayer`: what the closure draws is one layer, composited into the context with the
    /// context's opacity, filters, blend mode and clips applied once to the whole of it.
    public static let drawLayer = Fixture("canvas/draw-layer", size: CGSize(width: 320, height: 240)) {
        Canvas { context, size in
            func cell(_ column: Int, _ row: Int) -> CGRect { CGRect(x: 10 + CGFloat(column) * 78, y: 10 + CGFloat(row) * 58, width: 60, height: 40) }
            func left(_ rect: CGRect) -> Path { Path(ellipseIn: CGRect(x: rect.minX, y: rect.minY, width: 40, height: 40)) }
            func right(_ rect: CGRect) -> Path { Path(ellipseIn: CGRect(x: rect.minX + 20, y: rect.minY, width: 40, height: 40)) }
            // Row 0: half opacity over a layer and over each fill, a blur and a shadow over a layer.
            var faded = context
            faded.opacity = 0.5
            faded.drawLayer { layer in
                layer.fill(left(cell(0, 0)), with: .color(.red))
                layer.fill(right(cell(0, 0)), with: .color(.red))
            }
            faded.fill(left(cell(1, 0)), with: .color(.red))
            faded.fill(right(cell(1, 0)), with: .color(.red))
            var blurred = context
            blurred.addFilter(.blur(radius: 3))
            blurred.drawLayer { layer in
                layer.fill(Path(CGRect(x: cell(2, 0).minX + 5, y: cell(2, 0).minY + 5, width: 25, height: 30)), with: .color(.blue))
                layer.fill(Path(CGRect(x: cell(2, 0).minX + 30, y: cell(2, 0).minY + 5, width: 25, height: 30)), with: .color(.yellow))
            }
            var shadowed = context
            shadowed.addFilter(.shadow(color: .black, radius: 2, x: 6, y: 6))
            shadowed.drawLayer { layer in
                layer.fill(Path(CGRect(x: cell(3, 0).minX, y: cell(3, 0).minY, width: 30, height: 20)), with: .color(.green))
                layer.fill(Path(CGRect(x: cell(3, 0).minX + 15, y: cell(3, 0).minY + 10, width: 30, height: 20)), with: .color(.orange))
            }
            // Row 1: a blend mode, a clip and a layer mask over a layer, and the state a layer starts with.
            context.fill(Path(cell(0, 1)), with: .color(.yellow))
            var multiplied = context
            multiplied.blendMode = .multiply
            multiplied.drawLayer { layer in
                layer.fill(left(cell(0, 1)), with: .color(.cyan))
                layer.fill(right(cell(0, 1)), with: .color(.pink))
            }
            var clipped = context
            clipped.clip(to: Path(ellipseIn: cell(1, 1)))
            clipped.drawLayer { layer in
                layer.fill(Path(cell(1, 1)), with: .color(.purple))
                layer.fill(Path(cell(1, 1).insetBy(dx: 20, dy: 0)), with: .color(.white))
            }
            var masked = context
            masked.clipToLayer(opacity: 0.5) { $0.fill(Path(ellipseIn: cell(2, 1)), with: .color(.black)) }
            masked.drawLayer { layer in
                layer.fill(left(cell(2, 1)), with: .color(.blue))
                layer.fill(right(cell(2, 1)), with: .color(.blue))
            }
            var state = context
            state.opacity = 0.5
            state.blendMode = .multiply
            state.translateBy(x: cell(3, 1).minX, y: cell(3, 1).minY)
            state.clip(to: Path(CGRect(x: 0, y: 0, width: 60, height: 40)))
            state.addFilter(.brightness(0))
            let outer = state
            state.drawLayer { layer in
                func mark(_ index: Int, _ same: Bool) {
                    layer.fill(Path(CGRect(x: CGFloat(index % 3) * 20 + 2, y: CGFloat(index / 3) * 20 + 2, width: 16, height: 16)), with: .color(same ? .green : .red))
                }
                mark(0, layer.opacity == 1)
                mark(1, layer.blendMode == .normal)
                mark(2, layer.transform == outer.transform)
                mark(3, layer.clipBoundingRect == outer.clipBoundingRect)
                mark(4, layer.clipBoundingRect.width > 1000)
                mark(5, layer.opacity == 0.5)
            }
            // Row 2: opacity set inside a faded layer, a rotated context's layer, layers in layers,
            // and a filter added inside a layer that ends with it.
            var twice = context
            twice.opacity = 0.5
            twice.drawLayer { layer in
                layer.fill(left(cell(0, 2)), with: .color(.red))
                layer.opacity = 0.5
                layer.fill(right(cell(0, 2)), with: .color(.red))
            }
            var turned = context
            turned.translateBy(x: cell(1, 2).midX, y: cell(1, 2).midY)
            turned.rotate(by: .degrees(20))
            turned.opacity = 0.5
            turned.drawLayer { layer in
                layer.fill(Path(CGRect(x: -20, y: -12, width: 30, height: 24)), with: .color(.orange))
                layer.translateBy(x: 10, y: 0)
                layer.fill(Path(CGRect(x: -10, y: -12, width: 30, height: 24)), with: .color(.orange))
            }
            var nested = context
            nested.opacity = 0.5
            nested.drawLayer { layer in
                layer.fill(left(cell(2, 2)), with: .color(.green))
                layer.opacity = 0.5
                layer.drawLayer { inner in
                    inner.fill(right(cell(2, 2)), with: .color(.blue))
                    inner.fill(Path(cell(2, 2).insetBy(dx: 10, dy: 15)), with: .color(.blue))
                }
            }
            var scoped = context
            scoped.drawLayer { layer in
                layer.addFilter(.blur(radius: 3))
                layer.fill(Path(CGRect(x: cell(3, 2).minX + 5, y: cell(3, 2).minY + 8, width: 22, height: 24)), with: .color(.purple))
            }
            scoped.fill(Path(CGRect(x: cell(3, 2).minX + 33, y: cell(3, 2).minY + 8, width: 22, height: 24)), with: .color(.purple))
            // Row 3: a blur over two shapes in one layer, a colour filter over a layer, a stroke
            // in a faded layer, an empty layer, and a layer whose closure throws after drawing.
            var merged = context
            merged.addFilter(.blur(radius: 4))
            merged.drawLayer { layer in
                layer.fill(Path(ellipseIn: CGRect(x: cell(0, 3).minX + 4, y: cell(0, 3).minY + 8, width: 24, height: 24)), with: .color(.black))
                layer.fill(Path(ellipseIn: CGRect(x: cell(0, 3).minX + 32, y: cell(0, 3).minY + 8, width: 24, height: 24)), with: .color(.black))
            }
            var grey = context
            grey.addFilter(.grayscale(1))
            grey.opacity = 0.5
            grey.drawLayer { layer in
                layer.fill(left(cell(1, 3)), with: .color(.red))
                layer.fill(right(cell(1, 3)), with: .color(.blue))
            }
            var outlined = context
            outlined.opacity = 0.5
            outlined.drawLayer { layer in
                layer.fill(Path(cell(2, 3).insetBy(dx: 6, dy: 6)), with: .color(.blue))
                layer.stroke(Path(cell(2, 3).insetBy(dx: 6, dy: 6)), with: .color(.blue), lineWidth: 8)
            }
            var empty = context
            empty.opacity = 0.5
            empty.drawLayer { _ in }
            empty.fill(Path(CGRect(x: cell(3, 3).minX, y: cell(3, 3).minY, width: 28, height: 40)), with: .color(.gray))
            try? context.drawLayer { layer in
                layer.fill(Path(CGRect(x: cell(3, 3).minX + 32, y: cell(3, 3).minY, width: 28, height: 40)), with: .color(.red))
                throw LayerStopped()
            }
        }
        .probe("canvas")
    }

    /// `Filter.alphaThreshold`: what a filtered operation covers with an alpha inside the range
    /// is painted in the filter's colour, the rest not at all.
    public static let alphaThreshold = Fixture("canvas/alpha-threshold", size: CGSize(width: 320, height: 240)) {
        Canvas { context, size in
            func cell(_ column: Int, _ row: Int) -> CGRect { CGRect(x: 10 + CGFloat(column) * 78, y: 10 + CGFloat(row) * 58, width: 60, height: 40) }
            func fade(_ rect: CGRect, _ color: Color = .black) -> GraphicsContext.Shading {
                .linearGradient(Gradient(colors: [color.opacity(0), color]), startPoint: CGPoint(x: rect.minX, y: 0), endPoint: CGPoint(x: rect.maxX, y: 0))
            }
            // Row 0: an opaque fill, fills under and over the minimum, and a fade cut at a half.
            var plain = context
            plain.addFilter(.alphaThreshold(min: 0.5))
            plain.fill(Path(cell(0, 0)), with: .color(.blue))
            var under = context
            under.addFilter(.alphaThreshold(min: 0.5, color: .red))
            under.fill(Path(cell(1, 0)), with: .color(.blue.opacity(0.3)))
            var over = context
            over.addFilter(.alphaThreshold(min: 0.5, color: .red))
            over.fill(Path(cell(2, 0)), with: .color(.blue.opacity(0.7)))
            var cut = context
            cut.addFilter(.alphaThreshold(min: 0.5, color: .blue))
            cut.fill(Path(cell(3, 0)), with: fade(cell(3, 0)))
            // Row 1: a band between two alphas, an ellipse's edge, a translucent colour, and two
            // blurred circles in one layer.
            var band = context
            band.addFilter(.alphaThreshold(min: 0.25, max: 0.75, color: .green))
            band.fill(Path(cell(0, 1)), with: fade(cell(0, 1)))
            var edge = context
            edge.addFilter(.alphaThreshold(min: 0.5, color: .purple))
            edge.fill(Path(ellipseIn: cell(1, 1)), with: .color(.black))
            var soft = context
            soft.addFilter(.alphaThreshold(min: 0.5, color: .red.opacity(0.5)))
            soft.fill(Path(cell(2, 1)), with: .color(.black))
            var drops = context
            drops.addFilter(.alphaThreshold(min: 0.5, color: .orange))
            drops.addFilter(.blur(radius: 4))
            drops.drawLayer { layer in
                layer.fill(Path(ellipseIn: CGRect(x: cell(3, 1).minX + 4, y: cell(3, 1).minY + 8, width: 24, height: 24)), with: .color(.black))
                layer.fill(Path(ellipseIn: CGRect(x: cell(3, 1).minX + 32, y: cell(3, 1).minY + 8, width: 24, height: 24)), with: .color(.black))
            }
            // Row 2: the blur added before the threshold, a faded context, two colours under one
            // threshold, and a blurred rect cut at a half.
            var reversed = context
            reversed.addFilter(.blur(radius: 4))
            reversed.addFilter(.alphaThreshold(min: 0.5, color: .orange))
            reversed.drawLayer { layer in
                layer.fill(Path(ellipseIn: CGRect(x: cell(0, 2).minX + 4, y: cell(0, 2).minY + 8, width: 24, height: 24)), with: .color(.black))
                layer.fill(Path(ellipseIn: CGRect(x: cell(0, 2).minX + 32, y: cell(0, 2).minY + 8, width: 24, height: 24)), with: .color(.black))
            }
            var faded = context
            faded.opacity = 0.4
            faded.addFilter(.alphaThreshold(min: 0.5, color: .blue))
            faded.fill(Path(cell(1, 2)), with: .color(.black))
            var mixed = context
            mixed.addFilter(.alphaThreshold(min: 0.5, color: .gray))
            mixed.drawLayer { layer in
                layer.fill(Path(CGRect(x: cell(2, 2).minX, y: cell(2, 2).minY, width: 30, height: 40)), with: .color(.red))
                layer.fill(Path(CGRect(x: cell(2, 2).minX + 30, y: cell(2, 2).minY, width: 30, height: 40)), with: .color(.blue.opacity(0.8)))
            }
            var rounded = context
            rounded.addFilter(.alphaThreshold(min: 0.5, color: .purple))
            rounded.addFilter(.blur(radius: 4))
            rounded.fill(Path(cell(3, 2).insetBy(dx: 6, dy: 6)), with: .color(.black))
            // Row 3: a fade cut low and cut high, a coloured fade cut by its alpha alone, and a
            // band that an opaque fill is above.
            var low = context
            low.addFilter(.alphaThreshold(min: 0.1, color: .red))
            low.fill(Path(cell(0, 3)), with: fade(cell(0, 3)))
            var high = context
            high.addFilter(.alphaThreshold(min: 0.9, color: .red))
            high.fill(Path(cell(1, 3)), with: fade(cell(1, 3)))
            var coloured = context
            coloured.addFilter(.alphaThreshold(min: 0.5, color: .green))
            coloured.fill(Path(cell(2, 3)), with: fade(cell(2, 3), .white))
            var above = context
            above.addFilter(.alphaThreshold(min: 0.2, max: 0.6, color: .blue))
            above.fill(Path(cell(3, 3)), with: .color(.black))
            above.fill(Path(cell(3, 3).insetBy(dx: 15, dy: 10)), with: .color(.black.opacity(0.4)))
        }
        .probe("canvas")
    }

    /// `clip(to:style:options:)` with `.inverse`: the drawing is kept outside the path. Row 0:
    /// an ellipse, an even-odd ring, an inverse inside a plain clip, two inverse clips. Row 1:
    /// a clip made before a translation, a stroke at half opacity, a layer, a clip beside the
    /// drawing. Row 2: what `clipBoundingRect` reports (a mark's colour names the answer).
    public static let clipInverse = Fixture("canvas/clip-inverse", size: CGSize(width: 320, height: 180)) {
        Canvas { context, size in
            func cell(_ column: Int, _ row: Int) -> CGRect { CGRect(x: 10 + CGFloat(column) * 78, y: 10 + CGFloat(row) * 58, width: 60, height: 40) }
            func ellipse(_ rect: CGRect) -> Path { Path(ellipseIn: rect.insetBy(dx: 12, dy: 6)) }
            var hole = context
            hole.clip(to: ellipse(cell(0, 0)), options: .inverse)
            hole.fill(Path(cell(0, 0)), with: .color(.red))
            var ring = context
            var rings = Path(ellipseIn: cell(1, 0).insetBy(dx: 4, dy: 2))
            rings.addEllipse(in: cell(1, 0).insetBy(dx: 18, dy: 10))
            ring.clip(to: rings, style: FillStyle(eoFill: true), options: .inverse)
            ring.fill(Path(cell(1, 0)), with: .color(.blue))
            var both = context
            both.clip(to: ellipse(cell(2, 0)))
            both.clip(to: Path(cell(2, 0).insetBy(dx: 24, dy: 0)), options: .inverse)
            both.fill(Path(cell(2, 0)), with: .color(.purple))
            var twice = context
            twice.clip(to: Path(cell(3, 0).insetBy(dx: 24, dy: 0)), options: .inverse)
            twice.clip(to: Path(cell(3, 0).insetBy(dx: 0, dy: 14)), options: .inverse)
            twice.fill(Path(cell(3, 0)), with: .color(.orange))

            var moved = context
            moved.clip(to: ellipse(cell(0, 1)), options: .inverse)
            moved.translateBy(x: 10, y: 0)
            moved.fill(Path(cell(0, 1).insetBy(dx: 10, dy: 0)), with: .color(.green))
            var faded = context
            faded.opacity = 0.5
            faded.clip(to: Path(cell(1, 1).insetBy(dx: 20, dy: -10)), options: .inverse)
            faded.stroke(Path(cell(1, 1).insetBy(dx: 4, dy: 4)), with: .color(.black), lineWidth: 8)
            var layered = context
            layered.clip(to: ellipse(cell(2, 1)), options: .inverse)
            layered.opacity = 0.5
            layered.drawLayer { layer in
                layer.fill(Path(cell(2, 1).insetBy(dx: 0, dy: 8)), with: .color(.red))
                layer.fill(Path(cell(2, 1).insetBy(dx: 16, dy: 0)), with: .color(.blue))
            }
            var beside = context
            beside.clip(to: ellipse(cell(3, 2)), options: .inverse)
            beside.fill(Path(cell(3, 1)), with: .color(.blue))

            func near(_ a: CGRect, _ b: CGRect) -> Bool {
                abs(a.minX - b.minX) < 0.5 && abs(a.minY - b.minY) < 0.5 && abs(a.maxX - b.maxX) < 0.5 && abs(a.maxY - b.maxY) < 0.5
            }
            func mark(_ column: Int, _ color: Color) { context.fill(Path(cell(column, 2).insetBy(dx: 15, dy: 10)), with: .color(color)) }
            // An inverse clip alone: the path's box (green), the context's box before it (blue),
            // an empty or null box (orange), or something else (red).
            let before = context.clipBoundingRect
            var alone = context
            let box = cell(0, 2)
            alone.clip(to: Path(box), options: .inverse)
            let after = alone.clipBoundingRect
            mark(0, near(after, box) ? .green : near(after, before) || after == before ? .blue : after.isEmpty || after.isNull ? .orange : .red)
            // An inverse clip that overlaps a plain one: the plain clip's box (green), the
            // overlap (blue), the inverse path's box (orange), or something else (red).
            var mixed = context
            let outer = cell(1, 2), cut = cell(1, 2).offsetBy(dx: 20, dy: 0)
            mixed.clip(to: Path(outer))
            mixed.clip(to: Path(cut), options: .inverse)
            let reported = mixed.clipBoundingRect
            mark(1, near(reported, outer) ? .green : near(reported, outer.intersection(cut)) ? .blue : near(reported, cut) ? .orange : .red)
            // An inverse clip that covers the whole plain clip: nothing is left to draw in. The
            // plain clip's box (green), empty or null (blue), or something else (red).
            var covered = context
            covered.clip(to: Path(cell(2, 2)))
            covered.clip(to: Path(cell(2, 2).insetBy(dx: -5, dy: -5)), options: .inverse)
            let left = covered.clipBoundingRect
            mark(2, near(left, cell(2, 2)) ? .green : left.isEmpty || left.isNull ? .blue : .red)
            covered.fill(Path(cell(2, 2)), with: .color(.black))
        }
        .probe("canvas")
    }

    /// The shadow filter's blur profile, offsets and default colour, by what casts the shadow.
    public static let shadow = Fixture("canvas/shadow", size: CGSize(width: 400, height: 360)) {
        Canvas { context, size in
            var blur10 = context
            blur10.addFilter(.shadow(color: .black, radius: 10))
            blur10.fill(Path(CGRect(x: 30, y: 30, width: 60, height: 60)), with: .color(.black))
            var blur4 = context
            blur4.addFilter(.shadow(color: .black, radius: 4, x: 10))
            blur4.fill(Path(CGRect(x: 150, y: 30, width: 60, height: 60)), with: .color(.black))
            var sharp = context
            sharp.addFilter(.shadow(color: .red, radius: 0, x: 5, y: 5))
            sharp.fill(Path(CGRect(x: 270, y: 30, width: 60, height: 60)), with: .color(.black))
            var offset = context
            offset.addFilter(.shadow(color: .black, radius: 8, x: 4, y: 4))
            offset.fill(Path(ellipseIn: CGRect(x: 30, y: 150, width: 60, height: 60)), with: .color(.blue))
            var plain = context
            plain.addFilter(.shadow(radius: 16))
            plain.fill(Path(CGRect(x: 150, y: 150, width: 60, height: 60)), with: .color(.green))
            var line = context
            line.addFilter(.shadow(color: .black, radius: 3, x: 0, y: 6))
            line.stroke(Path(CGRect(x: 280, y: 160, width: 50, height: 40)), with: .color(.orange), lineWidth: 6)
            // The renderer blurs the shadow of a filled rectangle, rounded rectangle or circle
            // and of a circle's stroke half as wide as any other drawing's: the same radius on
            // an outline with a slanted side, an ellipse, a ring and a rounded rectangle.
            var six = context
            six.addFilter(.shadow(color: .black, radius: 6))
            var slanted = Path()
            slanted.move(to: CGPoint(x: 20, y: 260)); slanted.addLine(to: CGPoint(x: 80, y: 260))
            slanted.addLine(to: CGPoint(x: 80, y: 320)); slanted.addLine(to: CGPoint(x: 30, y: 320)); slanted.closeSubpath()
            six.fill(slanted, with: .color(.black))
            six.fill(Path(ellipseIn: CGRect(x: 110, y: 270, width: 60, height: 40)), with: .color(.black))
            six.stroke(Path(ellipseIn: CGRect(x: 203, y: 263, width: 54, height: 54)), with: .color(.black), lineWidth: 6)
            six.fill(Path(roundedRect: CGRect(x: 290, y: 260, width: 60, height: 60), cornerRadius: 12), with: .color(.black))
        }
        .frame(width: 360, height: 340)
        .probe("canvas")
    }

    /// Strokes, fills and clips under context transforms (`canvas/stroke-forms`), in 60 pt
    /// cells. Row 0: a stroke in a context scaled 2 × 1 (its width scales with the axis), a
    /// dashed stroke in a scaled context, a stroke with a `StrokeStyle` of round caps and
    /// joins, an even-odd fill, an even-odd clip, a clip inside a clip. Row 1: a stroke under
    /// a shear, nested transforms (translate, rotate, scale), `concatenate`, a transform set
    /// whole, opacity on a copy inside a `drawLayer`, and clipping with `options: .inverse`.
    /// Row 2: a gradient stroke, a stroked gradient in a rotated context, a linear gradient
    /// fill under a scale, a radial one under a scale, `fill` with a `FillStyle` that is not
    /// antialiased, and a stroke of zero width.
    public static let strokeForms = Fixture("canvas/stroke-forms", size: CGSize(width: 400, height: 220)) {
        Canvas { context, size in
            func cell(_ column: Int, _ row: Int, _ draw: (inout GraphicsContext) -> Void) {
                var inner = context
                inner.translateBy(x: CGFloat(column) * 64 + 10, y: CGFloat(row) * 68 + 10)
                draw(&inner)
            }
            let box = CGRect(x: 6, y: 6, width: 40, height: 40)
            var zigzag = Path()
            zigzag.move(to: CGPoint(x: 4, y: 44)); zigzag.addLine(to: CGPoint(x: 16, y: 8)); zigzag.addLine(to: CGPoint(x: 28, y: 44)); zigzag.addLine(to: CGPoint(x: 40, y: 8))
            var rings = Path(ellipseIn: CGRect(x: 2, y: 2, width: 48, height: 48))
            rings.addEllipse(in: CGRect(x: 14, y: 14, width: 24, height: 24))
            cell(0, 0) { c in c.scaleBy(x: 2, y: 1); c.stroke(Path(CGRect(x: 4, y: 8, width: 18, height: 34)), with: .color(.red), lineWidth: 4) }
            cell(1, 0) { c in c.scaleBy(x: 1, y: 0.5); c.stroke(Path(ellipseIn: CGRect(x: 6, y: 12, width: 40, height: 80)), with: .color(.red), style: StrokeStyle(lineWidth: 4, dash: [8, 4])) }
            cell(2, 0) { c in c.stroke(zigzag, with: .color(.red), style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round)) }
            cell(3, 0) { c in c.fill(rings, with: .color(.blue), style: FillStyle(eoFill: true)) }
            cell(4, 0) { c in c.clip(to: rings, style: FillStyle(eoFill: true)); c.fill(Path(CGRect(x: 0, y: 0, width: 52, height: 26)), with: .color(.blue)) }
            cell(5, 0) { c in
                c.clip(to: Path(ellipseIn: CGRect(x: 2, y: 2, width: 40, height: 40)))
                c.clip(to: Path(ellipseIn: CGRect(x: 14, y: 10, width: 40, height: 40)))
                c.fill(Path(CGRect(x: 0, y: 0, width: 56, height: 56)), with: .color(.blue))
            }
            cell(0, 1) { c in c.concatenate(CGAffineTransform(a: 1, b: 0, c: 0.4, d: 1, tx: 0, ty: 0)); c.stroke(Path(CGRect(x: 4, y: 8, width: 26, height: 36)), with: .color(.green), lineWidth: 4) }
            cell(1, 1) { c in
                c.translateBy(x: 26, y: 26); c.rotate(by: .degrees(30)); c.scaleBy(x: 1.5, y: 0.75)
                c.fill(Path(CGRect(x: -12, y: -12, width: 24, height: 24)), with: .color(.green))
                c.stroke(Path(CGRect(x: -12, y: -12, width: 24, height: 24)), with: .color(.black), lineWidth: 2)
            }
            cell(2, 1) { c in
                c.concatenate(CGAffineTransform(translationX: 26, y: 26).rotated(by: .pi / 6))
                c.fill(Path(roundedRect: CGRect(x: -18, y: -10, width: 36, height: 20), cornerRadius: 6), with: .color(.green))
            }
            cell(3, 1) { c in
                let base = c.transform
                c.transform = CGAffineTransform(scaleX: 0.5, y: 0.5).concatenating(base)
                c.fill(Path(box), with: .color(.green))
                c.transform = base
                c.stroke(Path(box), with: .color(.black), lineWidth: 1)
            }
            cell(4, 1) { c in
                c.drawLayer { layer in
                    var faded = layer
                    faded.opacity = 0.5
                    faded.fill(Path(CGRect(x: 4, y: 4, width: 30, height: 30)), with: .color(.red))
                    faded.fill(Path(CGRect(x: 18, y: 18, width: 30, height: 30)), with: .color(.blue))
                }
            }
            cell(5, 1) { c in
                c.clip(to: Path(ellipseIn: CGRect(x: 14, y: 14, width: 24, height: 24)), options: .inverse)
                c.fill(Path(box), with: .color(.green))
            }
            let gradient = Gradient(colors: [.red, .blue])
            cell(0, 2) { c in c.stroke(Path(ellipseIn: box), with: .linearGradient(gradient, startPoint: CGPoint(x: 6, y: 0), endPoint: CGPoint(x: 46, y: 0)), lineWidth: 8) }
            cell(1, 2) { c in
                c.translateBy(x: 26, y: 26); c.rotate(by: .degrees(45))
                c.stroke(Path(CGRect(x: -16, y: -16, width: 32, height: 32)), with: .linearGradient(gradient, startPoint: CGPoint(x: -16, y: 0), endPoint: CGPoint(x: 16, y: 0)), lineWidth: 6)
            }
            cell(2, 2) { c in c.scaleBy(x: 0.5, y: 1); c.fill(Path(CGRect(x: 8, y: 6, width: 88, height: 40)), with: .linearGradient(gradient, startPoint: CGPoint(x: 8, y: 0), endPoint: CGPoint(x: 96, y: 0))) }
            cell(3, 2) { c in c.scaleBy(x: 1, y: 0.5); c.fill(Path(CGRect(x: 6, y: 12, width: 40, height: 80)), with: .radialGradient(gradient, center: CGPoint(x: 26, y: 52), startRadius: 0, endRadius: 30)) }
            cell(4, 2) { c in c.fill(Path(ellipseIn: box), with: .color(.purple), style: FillStyle(antialiased: false)) }
            cell(5, 2) { c in c.stroke(Path(box), with: .color(.purple), lineWidth: 0); c.fill(Path(CGRect(x: 20, y: 20, width: 12, height: 12)), with: .color(.purple)) }
        }
        .probe("canvas")
    }

    /// Gradient shadings in contexts that are sheared, or scaled unevenly and turned
    /// (`canvas/gradient-transforms`). Row 1 radial, row 2 conic, row 3 linear; the columns
    /// are a shear across, a shear down, an uneven scale turned 30 degrees, a turn then an
    /// uneven scale, a mirror, and a plain turn.
    public static let gradientTransforms = Fixture("canvas/gradient-transforms", size: CGSize(width: 440, height: 230)) {
        Canvas { context, size in
            let gradient = Gradient(colors: [.red, .yellow, .blue])
            let box = CGRect(x: -22, y: -22, width: 44, height: 44)
            let transforms: [CGAffineTransform] = [
                CGAffineTransform(a: 1, b: 0, c: 0.5, d: 1, tx: 0, ty: 0),
                CGAffineTransform(a: 1, b: 0.5, c: 0, d: 1, tx: 0, ty: 0),
                CGAffineTransform(scaleX: 1.3, y: 0.6).concatenating(CGAffineTransform(rotationAngle: .pi / 6)),
                CGAffineTransform(rotationAngle: .pi / 6).concatenating(CGAffineTransform(scaleX: 1.3, y: 0.6)),
                CGAffineTransform(scaleX: -1, y: 1),
                CGAffineTransform(rotationAngle: .pi / 4),
            ]
            for (column, transform) in transforms.enumerated() {
                for row in 0..<3 {
                    var c = context
                    c.translateBy(x: CGFloat(column) * 70 + 44, y: CGFloat(row) * 72 + 42)
                    c.concatenate(transform)
                    if row == 0 {
                        c.fill(Path(box), with: .radialGradient(gradient, center: CGPoint(x: -6, y: 0), startRadius: 2, endRadius: 24))
                    } else if row == 1 {
                        c.fill(Path(box), with: .conicGradient(gradient, center: CGPoint(x: 0, y: 0), angle: .degrees(20)))
                    } else {
                        c.fill(Path(box), with: .linearGradient(gradient, startPoint: CGPoint(x: -22, y: -22), endPoint: CGPoint(x: 22, y: 10)))
                    }
                }
            }
        }
    }

    /// Gradient strokes and gradient styles in contexts that are sheared or scaled unevenly
    /// (`canvas/gradient-strokes`). Row 1: strokes with a linear, a radial and a conic
    /// shading; row 2: fills with `.style` of a linear, a radial and an angular gradient.
    /// The columns are no transform, a shear across, an uneven scale turned 30 degrees.
    public static let gradientStrokes = Fixture("canvas/gradient-strokes", size: CGSize(width: 440, height: 300)) {
        Canvas { context, size in
            let gradient = Gradient(colors: [.red, .yellow, .blue])
            let box = CGRect(x: -20, y: -16, width: 40, height: 32)
            let transforms: [CGAffineTransform] = [
                .identity,
                CGAffineTransform(a: 1, b: 0, c: 0.5, d: 1, tx: 0, ty: 0),
                CGAffineTransform(scaleX: 1.3, y: 0.6).concatenating(CGAffineTransform(rotationAngle: .pi / 6)),
            ]
            for (column, transform) in transforms.enumerated() {
                for kind in 0..<3 {
                    var c = context
                    c.translateBy(x: CGFloat(column * 3 + kind) * 48 + 30, y: 60)
                    c.concatenate(transform)
                    if kind == 0 {
                        c.stroke(Path(box), with: .linearGradient(gradient, startPoint: CGPoint(x: -20, y: -16), endPoint: CGPoint(x: 20, y: 16)), lineWidth: 6)
                    } else if kind == 1 {
                        c.stroke(Path(ellipseIn: box), with: .radialGradient(gradient, center: .zero, startRadius: 8, endRadius: 24), lineWidth: 6)
                    } else {
                        c.stroke(Path(box), with: .conicGradient(gradient, center: .zero, angle: .degrees(20)), lineWidth: 6)
                    }
                    var d = context
                    d.translateBy(x: CGFloat(column * 3 + kind) * 48 + 30, y: 190)
                    d.concatenate(transform)
                    if kind == 0 {
                        d.fill(Path(box), with: .style(LinearGradient(gradient: gradient, startPoint: .topLeading, endPoint: .bottomTrailing)))
                    } else if kind == 1 {
                        d.fill(Path(box), with: .style(RadialGradient(gradient: gradient, center: .center, startRadius: 2, endRadius: 22)))
                    } else {
                        d.fill(Path(box), with: .style(AngularGradient(gradient: gradient, center: .center, angle: .degrees(20))))
                    }
                }
            }
        }
    }

    /// Shadings and filters left unmeasured (`canvas/shading-forms`), eight cells of 80 by 60.
    /// Row 0: the foreground shading under a red foreground style, the background style
    /// (as a style) under a blue one, a palette of green and orange, a colour matrix that swaps red and
    /// blue. Row 1: a projection that is a shear, a transform assigned to the context, a
    /// multiply and a hue rotation together, the foreground shading with nothing set.
    public static let shadingForms = Fixture("canvas/shading-forms", size: CGSize(width: 420, height: 180)) {
        VStack(spacing: 20) {
            HStack(spacing: 20) {
                Canvas { context, size in
                    context.fill(Path(ellipseIn: CGRect(x: 10, y: 8, width: 60, height: 44)), with: .foreground)
                }.foregroundStyle(.red).frame(width: 80, height: 60).probe("foreground")
                Canvas { context, size in
                    context.fill(Path(ellipseIn: CGRect(x: 10, y: 8, width: 60, height: 44)), with: .style(.background))
                }.backgroundStyle(.blue).frame(width: 80, height: 60).probe("background")
                Canvas { context, size in
                    context.fill(Path(ellipseIn: CGRect(x: 10, y: 8, width: 60, height: 44)), with: .palette([.color(.green), .color(.orange)]))
                    context.stroke(Path(CGRect(x: 4, y: 4, width: 72, height: 52)), with: .palette([.color(.orange), .color(.green)]), lineWidth: 4)
                }.frame(width: 80, height: 60).probe("palette")
                Canvas { context, size in
                    var matrix = ColorMatrix()
                    matrix.r1 = 0; matrix.r3 = 1; matrix.b1 = 1; matrix.b3 = 0
                    context.addFilter(.colorMatrix(matrix))
                    context.fill(Path(CGRect(x: 8, y: 8, width: 32, height: 44)), with: .color(.red))
                    context.fill(Path(CGRect(x: 40, y: 8, width: 32, height: 44)), with: .color(.blue))
                }.frame(width: 80, height: 60).probe("matrix")
            }
            HStack(spacing: 20) {
                Canvas { context, size in
                    context.addFilter(.projectionTransform(ProjectionTransform(CGAffineTransform(a: 1, b: 0.25, c: -0.1, d: 0.8, tx: 14, ty: 4))))
                    context.fill(Path(CGRect(x: 0, y: 0, width: 50, height: 40)), with: .color(.purple))
                }.frame(width: 80, height: 60).probe("projection")
                Canvas { context, size in
                    context.translateBy(x: 100, y: 100)
                    context.transform = CGAffineTransform(a: 1, b: 0.2, c: -0.3, d: 1, tx: 24, ty: 6)
                    context.fill(Path(CGRect(x: 0, y: 0, width: 40, height: 36)), with: .color(.teal))
                }.frame(width: 80, height: 60).probe("assigned")
                Canvas { context, size in
                    context.addFilter(.colorMultiply(.yellow))
                    context.addFilter(.hueRotation(.degrees(120)))
                    context.fill(Path(CGRect(x: 8, y: 8, width: 32, height: 44)), with: .color(.white))
                    context.fill(Path(CGRect(x: 40, y: 8, width: 32, height: 44)), with: .color(.cyan))
                }.frame(width: 80, height: 60).probe("filters")
                Canvas { context, size in
                    context.fill(Path(ellipseIn: CGRect(x: 10, y: 8, width: 60, height: 44)), with: .foreground)
                }.frame(width: 80, height: 60).probe("plain")
            }
        }
        .frame(width: 420, height: 180)
        .background(Color.white)
    }

    /// Styles as shadings on strokes and under transforms (`canvas/style-strokes`). Row 0: a
    /// gradient style filled under a turn, stroked under a turn, stroked under a shear, a
    /// multiplied style over a yellow fill. Row 1: a stroke with a drop shadow style, with an
    /// inner shadow style, a fill with a drop shadow style under a scale of 1.5, under a turn.
    public static let styleStrokes = Fixture("canvas/style-strokes", size: CGSize(width: 420, height: 180)) {
        let gradient = LinearGradient(colors: [.red, .blue], startPoint: .leading, endPoint: .trailing)
        let box = CGRect(x: -22, y: -14, width: 44, height: 28)
        return VStack(spacing: 20) {
            HStack(spacing: 20) {
                Canvas { context, size in
                    context.translateBy(x: 40, y: 30); context.rotate(by: .degrees(30))
                    context.fill(Path(box), with: .style(gradient))
                }.frame(width: 80, height: 60).probe("turnedFill")
                Canvas { context, size in
                    context.translateBy(x: 40, y: 30); context.rotate(by: .degrees(30))
                    context.stroke(Path(box), with: .style(gradient), lineWidth: 8)
                }.frame(width: 80, height: 60).probe("turnedStroke")
                Canvas { context, size in
                    context.translateBy(x: 40, y: 30); context.concatenate(CGAffineTransform(a: 1, b: 0, c: 0.5, d: 1, tx: 0, ty: 0))
                    context.stroke(Path(box), with: .style(gradient), lineWidth: 8)
                }.frame(width: 80, height: 60).probe("shearedStroke")
                Canvas { context, size in
                    context.fill(Path(CGRect(x: 10, y: 10, width: 40, height: 40)), with: .color(.yellow))
                    context.fill(Path(ellipseIn: CGRect(x: 30, y: 10, width: 40, height: 40)), with: .style(Color.red.blendMode(.multiply)))
                }.frame(width: 80, height: 60).probe("blended")
            }
            HStack(spacing: 20) {
                Canvas { context, size in
                    context.stroke(Path(roundedRect: CGRect(x: 14, y: 12, width: 52, height: 36), cornerRadius: 8), with: .style(Color.teal.shadow(.drop(radius: 3, y: 4))), lineWidth: 8)
                }.frame(width: 80, height: 60).probe("strokeDrop")
                Canvas { context, size in
                    context.stroke(Path(roundedRect: CGRect(x: 14, y: 12, width: 52, height: 36), cornerRadius: 8), with: .style(Color.orange.shadow(.inner(radius: 2, y: 2))), lineWidth: 12)
                }.frame(width: 80, height: 60).probe("strokeInner")
                Canvas { context, size in
                    context.translateBy(x: 40, y: 30); context.scaleBy(x: 1.5, y: 1.5)
                    context.fill(Path(roundedRect: CGRect(x: -16, y: -10, width: 32, height: 20), cornerRadius: 4), with: .style(Color.teal.shadow(.drop(radius: 2, y: 3))))
                }.frame(width: 80, height: 60).probe("scaledDrop")
                Canvas { context, size in
                    context.translateBy(x: 40, y: 30); context.rotate(by: .degrees(90))
                    context.fill(Path(roundedRect: CGRect(x: -16, y: -16, width: 32, height: 32), cornerRadius: 4), with: .style(Color.indigo.shadow(.drop(radius: 2, x: 6))))
                }.frame(width: 80, height: 60).probe("turnedDrop")
            }
        }
        .frame(width: 420, height: 180)
        .background(Color.white)
    }

    public static let all: [Fixture] = [basic, sizing, images, clipLayer, drawLayer, alphaThreshold, clipInverse, shadow, strokeForms, gradientTransforms, gradientStrokes, shadingForms, styleStrokes]
}
