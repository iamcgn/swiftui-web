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

    public static let all: [Fixture] = [basic, sizing, images, shadow]
}
