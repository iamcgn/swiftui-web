// Shape fixtures: built-in shapes and corner styles, strokes (styles, borders, fill/stroke
// chains), custom paths (arcs, curves, even-odd fills), shape modifiers, `border`, layout in
// stacks, and a behaviour fixture that animates nothing but changes stroke and trim parameters.
import SwiftUI
import FixtureKit

/// Drives `shape/steps`.
@Observable
public final class ShapeStepsModel {
    public var radius: CGFloat = 8
    public var lineWidth: CGFloat = 2
    public var trimEnd: CGFloat = 1
    public var dashPhase: CGFloat = 0
    public init() {}
}

public enum ShapeFixtures {
    /// Corner styles (continuous is the default), elliptical and uneven corners, capsules in
    /// both orientations, a circle in a wide frame, a radius larger than half the side.
    public static let builtin = Fixture("shape/builtin", size: CGSize(width: 340, height: 220)) {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 16).fill(Color.blue).frame(width: 80, height: 50).probe("continuous")
                RoundedRectangle(cornerRadius: 16, style: .circular).fill(Color.blue).frame(width: 80, height: 50).probe("circular")
                RoundedRectangle(cornerSize: CGSize(width: 24, height: 10)).fill(Color.green).frame(width: 80, height: 50).probe("elliptical")
                UnevenRoundedRectangle(cornerRadii: .init(topLeading: 4, bottomLeading: 20, bottomTrailing: 4, topTrailing: 20))
                    .fill(Color.orange).frame(width: 60, height: 50).probe("uneven")
            }
            .probe("row1")
            HStack(spacing: 8) {
                Capsule().fill(Color.red).frame(width: 100, height: 40).probe("capsule")
                Capsule(style: .circular).fill(Color.red).frame(width: 100, height: 40).probe("capsuleCircular")
                Capsule().fill(Color.purple).frame(width: 30, height: 60).probe("capsuleTall")
                Circle().fill(Color.mint).probe("circleWide").frame(width: 70, height: 40)
            }
            .probe("row2")
            HStack(spacing: 8) {
                Ellipse().fill(Color.teal).frame(width: 90, height: 40).probe("ellipse")
                Rectangle().fill(Color.gray).frame(width: 60, height: 40).probe("rect")
                RoundedRectangle(cornerRadius: 40).fill(Color.indigo).frame(width: 60, height: 40).probe("clamped")
                AnyShape(Circle()).fill(Color.pink).probe("any").frame(width: 60, height: 40)
            }
            .probe("row3")
        }
        .probe("stack")
    }

    /// Strokes centre on the outline and overflow the frame; `strokeBorder` stays inside; fill
    /// and stroke chain in order; dashes, caps and joins.
    public static let stroke = Fixture("shape/stroke", size: CGSize(width: 320, height: 200)) {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                Circle().stroke(Color.blue, lineWidth: 4).probe("stroke").frame(width: 50, height: 50)
                Circle().strokeBorder(Color.blue, lineWidth: 4).probe("strokeBorder").frame(width: 50, height: 50)
                Circle().stroke(lineWidth: 6).probe("strokeShape").frame(width: 50, height: 50)
                Circle().fill(Color.yellow).stroke(Color.red, lineWidth: 3).probe("fillStroke").frame(width: 50, height: 50)
                Circle().stroke(Color.red, lineWidth: 3).fill(Color.yellow).probe("strokeFill").frame(width: 50, height: 50)
            }
            .probe("row1")
            HStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 8).stroke(Color.green, style: StrokeStyle(lineWidth: 3, dash: [8, 4])).frame(width: 80, height: 40).probe("dashed")
                Rectangle().stroke(Color.purple, style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round, dash: [1, 12])).frame(width: 80, height: 40).probe("dots")
                Capsule().strokeBorder(Color.orange, style: StrokeStyle(lineWidth: 2, dash: [6, 3], dashPhase: 3)).frame(width: 80, height: 40).probe("capsuleDash")
            }
            .probe("row2")
            HStack(spacing: 8) {
                zigzag.stroke(Color.blue, style: StrokeStyle(lineWidth: 6, lineCap: .butt, lineJoin: .miter)).frame(width: 70, height: 40).probe("miter")
                zigzag.stroke(Color.blue, style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round)).frame(width: 70, height: 40).probe("round")
                zigzag.stroke(Color.blue, style: StrokeStyle(lineWidth: 6, lineCap: .square, lineJoin: .bevel)).frame(width: 70, height: 40).probe("bevel")
            }
            .probe("row3")
        }
        .probe("stack")
    }

    static var zigzag: Path {
        Path { p in
            p.move(to: CGPoint(x: 5, y: 35))
            p.addLine(to: CGPoint(x: 25, y: 5))
            p.addLine(to: CGPoint(x: 45, y: 35))
            p.addLine(to: CGPoint(x: 65, y: 5))
        }
    }

    /// Custom paths: lines, arcs both ways, a relative arc, curves, a pentagram filled nonzero
    /// and even-odd, a parsed description, a rounded rect inside a path.
    public static let path = Fixture("shape/path", size: CGSize(width: 300, height: 160)) {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Path { p in
                    p.move(to: CGPoint(x: 30, y: 4)); p.addLine(to: CGPoint(x: 56, y: 56)); p.addLine(to: CGPoint(x: 4, y: 56)); p.closeSubpath()
                }
                .fill(Color.red).probe("triangle").frame(width: 60, height: 60)
                Path { p in
                    p.move(to: CGPoint(x: 30, y: 30))
                    p.addArc(center: CGPoint(x: 30, y: 30), radius: 26, startAngle: .degrees(0), endAngle: .degrees(120), clockwise: false)
                    p.closeSubpath()
                }
                .fill(Color.blue).probe("pie").frame(width: 60, height: 60)
                Path { p in
                    p.move(to: CGPoint(x: 30, y: 30))
                    p.addArc(center: CGPoint(x: 30, y: 30), radius: 26, startAngle: .degrees(0), endAngle: .degrees(120), clockwise: true)
                    p.closeSubpath()
                }
                .fill(Color.green).probe("pieClockwise").frame(width: 60, height: 60)
                Path { p in
                    p.addRelativeArc(center: CGPoint(x: 30, y: 30), radius: 24, startAngle: .degrees(-90), delta: .degrees(270))
                }
                .stroke(Color.orange, lineWidth: 5).probe("ring").frame(width: 60, height: 60)
            }
            .probe("row1")
            HStack(spacing: 8) {
                Path { p in
                    p.move(to: CGPoint(x: 4, y: 30))
                    p.addQuadCurve(to: CGPoint(x: 30, y: 4), control: CGPoint(x: 4, y: 4))
                    p.addCurve(to: CGPoint(x: 56, y: 56), control1: CGPoint(x: 56, y: 4), control2: CGPoint(x: 30, y: 30))
                    p.addLine(to: CGPoint(x: 4, y: 56))
                    p.closeSubpath()
                }
                .fill(Color.purple).probe("curves").frame(width: 60, height: 60)
                star.fill(Color.pink).probe("starNonzero").frame(width: 60, height: 60)
                star.fill(Color.pink, style: FillStyle(eoFill: true)).probe("starEvenOdd").frame(width: 60, height: 60)
                (Path("30 4 m 56 20 l 46 56 l 14 56 l 4 20 l h") ?? Path()).fill(Color.teal).probe("parsed").frame(width: 60, height: 60)
                Path(roundedRect: CGRect(x: 4, y: 4, width: 52, height: 52), cornerRadius: 12).fill(Color.brown).probe("rounded").frame(width: 60, height: 60)
            }
            .probe("row2")
        }
        .probe("stack")
    }

    /// A pentagram (radius 26 about (30, 30), every second vertex): nonzero winding fills the
    /// centre, even-odd leaves it empty. Literal points: fixtures compile without libm on wasm.
    static var star: Path {
        var p = Path()
        p.addLines([CGPoint(x: 30, y: 4), CGPoint(x: 45.28241, y: 51.03444), CGPoint(x: 5.27252, y: 21.96556),
                    CGPoint(x: 54.72748, y: 21.96556), CGPoint(x: 14.71759, y: 51.03444)])
        p.closeSubpath()
        return p
    }

    /// Where a trim starts on each built-in shape, joins under a miter limit, and shapes made
    /// from strokes (`shape/trim-forms`). Row 0: the first quarter of a rectangle, a rounded
    /// rectangle, a continuous one, a capsule, a circle and an ellipse. Row 1: a trim running
    /// backwards, past 1, of a dashed stroke, and of a rotated and an inset shape, and of an
    /// uneven rounded rectangle. Row 2: a sharp corner at miter limits of 1, 4 and 10, a stroke
    /// filled with a gradient, a stroke of a stroke, and a trimmed fill.
    public static let trimForms = Fixture("shape/trim-forms", size: CGSize(width: 440, height: 200)) {
        let line = StrokeStyle(lineWidth: 4, lineCap: .butt)
        return VStack(spacing: 14) {
            HStack(spacing: 14) {
                Rectangle().trim(from: 0, to: 0.25).stroke(Color.red, style: line).frame(width: 56, height: 40).probe("rect")
                RoundedRectangle(cornerRadius: 12, style: .circular).trim(from: 0, to: 0.25).stroke(Color.red, style: line).frame(width: 56, height: 40)
                RoundedRectangle(cornerRadius: 12, style: .continuous).trim(from: 0, to: 0.25).stroke(Color.red, style: line).frame(width: 56, height: 40)
                Capsule().trim(from: 0, to: 0.25).stroke(Color.red, style: line).frame(width: 56, height: 40)
                Circle().trim(from: 0, to: 0.25).stroke(Color.red, style: line).frame(width: 56, height: 40)
                Ellipse().trim(from: 0, to: 0.25).stroke(Color.red, style: line).frame(width: 56, height: 40)
            }
            HStack(spacing: 14) {
                Circle().trim(from: 0.75, to: 0.25).stroke(Color.blue, style: line).frame(width: 56, height: 40).probe("backwards")
                Circle().trim(from: 0.5, to: 1.4).stroke(Color.blue, style: line).frame(width: 56, height: 40)
                Rectangle().trim(from: 0.1, to: 0.6).stroke(Color.blue, style: StrokeStyle(lineWidth: 4, dash: [6, 4])).frame(width: 56, height: 40)
                Rectangle().rotation(.degrees(20)).trim(from: 0, to: 0.4).stroke(Color.blue, style: line).frame(width: 56, height: 40)
                Capsule().inset(by: 6).trim(from: 0.4, to: 0.9).stroke(Color.blue, style: line).frame(width: 56, height: 40)
                UnevenRoundedRectangle(topLeadingRadius: 16, bottomLeadingRadius: 0, bottomTrailingRadius: 10, topTrailingRadius: 4)
                    .trim(from: 0, to: 0.4).stroke(Color.blue, style: line).frame(width: 56, height: 40)
            }
            HStack(spacing: 14) {
                TrimWedge().stroke(Color.purple, style: StrokeStyle(lineWidth: 6, lineJoin: .miter, miterLimit: 1)).frame(width: 56, height: 40).probe("miter1")
                TrimWedge().stroke(Color.purple, style: StrokeStyle(lineWidth: 6, lineJoin: .miter, miterLimit: 4)).frame(width: 56, height: 40)
                TrimWedge().stroke(Color.purple, style: StrokeStyle(lineWidth: 6, lineJoin: .miter, miterLimit: 10)).frame(width: 56, height: 40)
                Circle().stroke(style: StrokeStyle(lineWidth: 8)).fill(LinearGradient(colors: [.red, .blue], startPoint: .leading, endPoint: .trailing))
                    .frame(width: 56, height: 40)
                Circle().inset(by: 6).stroke(style: StrokeStyle(lineWidth: 10)).stroke(Color.green, lineWidth: 1).frame(width: 56, height: 40)
                Circle().trim(from: 0.1, to: 0.6).fill(Color.orange).frame(width: 56, height: 40).probe("trimFill")
            }
        }
        .padding(12)
        .probe("stack")
    }

    /// Fill and stroke chains and less usual shape forms (`shape/fill-forms`), in 56 × 40
    /// cells. Row 0: a fill then a stroke, a fill then a border, two strokes, a border then a
    /// stroke, a gradient border, a fill that is not antialiased. Row 1: corner sizes that
    /// differ by axis (circular and continuous), a corner size larger than the shape, a
    /// continuous capsule, an ellipse rotated about a corner, and a scale of -1 across.
    /// Row 2: a shape scaled about a corner then inset by a border, an offset then a rotation
    /// and the other order, a container-relative shape with no container, the same in a
    /// container shape, and a trimmed border.
    public static let fillForms = Fixture("shape/fill-forms", size: CGSize(width: 440, height: 200)) {
        VStack(spacing: 14) {
            HStack(spacing: 14) {
                Circle().fill(Color.yellow).stroke(Color.red, lineWidth: 4).frame(width: 56, height: 40).probe("fillStroke")
                Circle().fill(Color.yellow).strokeBorder(Color.red, lineWidth: 4).frame(width: 56, height: 40)
                Rectangle().stroke(Color.blue, lineWidth: 8).stroke(Color.red, lineWidth: 2).frame(width: 56, height: 40)
                Rectangle().strokeBorder(Color.blue, lineWidth: 6).stroke(Color.red, lineWidth: 2).frame(width: 56, height: 40)
                Capsule().strokeBorder(LinearGradient(colors: [.red, .blue], startPoint: .leading, endPoint: .trailing), lineWidth: 6).frame(width: 56, height: 40)
                Ellipse().fill(Color.purple, style: FillStyle(antialiased: false)).frame(width: 56, height: 40)
            }
            HStack(spacing: 14) {
                RoundedRectangle(cornerSize: CGSize(width: 20, height: 8), style: .circular).fill(Color.green).frame(width: 56, height: 40).probe("cornerSize")
                RoundedRectangle(cornerSize: CGSize(width: 20, height: 8), style: .continuous).fill(Color.green).frame(width: 56, height: 40)
                RoundedRectangle(cornerSize: CGSize(width: 40, height: 12)).fill(Color.green).frame(width: 56, height: 40)
                Capsule(style: .continuous).fill(Color.green).frame(width: 56, height: 40)
                Ellipse().rotation(.degrees(30), anchor: .topLeading).fill(Color.teal).frame(width: 56, height: 40)
                UnevenRoundedRectangle(topLeadingRadius: 16).scale(x: -1, y: 1).fill(Color.teal).frame(width: 56, height: 40)
            }
            HStack(spacing: 14) {
                Rectangle().scale(0.5, anchor: .bottomTrailing).stroke(Color.orange, lineWidth: 4).frame(width: 56, height: 40).probe("scaled")
                Rectangle().offset(x: 10, y: 0).rotation(.degrees(20)).fill(Color.orange).frame(width: 56, height: 40)
                Rectangle().rotation(.degrees(20)).offset(x: 10, y: 0).fill(Color.orange).frame(width: 56, height: 40)
                ContainerRelativeShape().fill(Color.pink).frame(width: 56, height: 40)
                ContainerRelativeShape().inset(by: 4).fill(Color.pink).frame(width: 56, height: 40)
                    .containerShape(RoundedRectangle(cornerRadius: 16))
                Circle().trim(from: 0, to: 0.6).stroke(Color.pink, style: StrokeStyle(lineWidth: 6, lineCap: .round)).frame(width: 56, height: 40).probe("trimStroke")
            }
        }
        .padding(12)
        .probe("stack")
    }

    /// Shape modifiers (offset, scale, rotation, transform, size, trim, inset, stroke as a
    /// shape) and the layout they produce: forwarded from the base shape, and the ideal size.
    public static let modifiers = Fixture("shape/modifiers", size: CGSize(width: 340, height: 200)) {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Circle().scale(0.5).fill(Color.blue).probe("scaled").frame(width: 60, height: 40)
                Circle().offset(x: 10, y: 5).fill(Color.red).probe("offset").frame(width: 60, height: 40)
                Rectangle().rotation(.degrees(30)).fill(Color.green).probe("rotated").frame(width: 60, height: 40)
                Rectangle().transform(CGAffineTransform(a: 1, b: 0, c: 0.5, d: 1, tx: 0, ty: 0)).fill(Color.orange).probe("sheared").frame(width: 60, height: 40)
                Rectangle().size(width: 30, height: 20).fill(Color.purple).probe("sized").frame(width: 60, height: 40)
            }
            .probe("row1")
            HStack(spacing: 8) {
                Circle().trim(from: 0.25, to: 1).stroke(Color.blue, lineWidth: 4).probe("trimmed").frame(width: 60, height: 40)
                RoundedRectangle(cornerRadius: 12).inset(by: 5).fill(Color.teal).probe("inset").frame(width: 60, height: 40)
                Rectangle().stroke(lineWidth: 3).offset(x: 3, y: 3).fill(Color.red).probe("strokedOffset").frame(width: 60, height: 40)
                Circle().scale(x: 1.5, y: 0.5, anchor: .topLeading).fill(Color.pink).probe("anchored").frame(width: 60, height: 40)
                Ellipse().inset(by: 4).stroke(Color.indigo, lineWidth: 2).probe("insetStroke").frame(width: 60, height: 40)
            }
            .probe("row2")
            HStack(spacing: 8) {
                Circle().offset(x: 5).fill(Color.blue).probe("offsetIdeal")
                Rectangle().size(width: 30, height: 20).fill(Color.green).probe("sizedIdeal")
                Path { p in p.addRect(CGRect(x: 0, y: 0, width: 24, height: 16)) }.fill(Color.red).probe("pathIdeal")
                Circle().trim(from: 0, to: 0.5).fill(Color.orange).probe("trimIdeal")
            }
            .fixedSize()
            .probe("row3")
        }
        .probe("stack")
    }

    /// `border` draws inside the view's bounds and changes no layout.
    public static let border = Fixture("shape/border", size: CGSize(width: 300, height: 160)) {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Text("Hello").probe("textInner").border(Color.red).probe("text")
                Text("Hello").padding(6).border(Color.blue, width: 3).probe("padded")
                Text("Hg").border(Color.red.opacity(0.5), width: 8).probe("thick")
                Text("OK").border(Color.green, width: 0).probe("zero")
            }
            .probe("row1")
            HStack(spacing: 8) {
                Color.yellow.frame(width: 60, height: 30).border(Color.black).probe("color")
                Color.yellow.frame(width: 60, height: 30).border(Color.black, width: 2).padding(4).border(Color.blue).probe("nested")
                Circle().fill(Color.mint).frame(width: 30, height: 30).border(Color.purple, width: 2).probe("circle")
            }
            .probe("row2")
        }
        .probe("stack")
    }

    /// Shapes in stacks: flexible, 10 × 10 ideal, the circle's square, stroked and modified
    /// shapes laid out like their base.
    public static let layout = Fixture("shape/layout", size: CGSize(width: 300, height: 200)) {
        VStack(spacing: 8) {
            HStack(spacing: 0) {
                Circle().fill(Color.red).probe("c1")
                Ellipse().fill(Color.blue).probe("e1")
                Capsule().fill(Color.green).probe("cap1")
                Circle().stroke(lineWidth: 2).probe("strokedFlex")
            }
            .frame(height: 40)
            .probe("row1")
            HStack(spacing: 4) {
                Rectangle().fill(Color.red).probe("r1")
                Rectangle().fill(Color.blue).frame(width: 40).probe("r2")
                Capsule().fill(Color.orange).frame(width: 20).probe("capsuleFixedWidth")
                RoundedRectangle(cornerRadius: 4).fill(Color.purple).frame(maxWidth: 50).probe("maxWidth")
            }
            .frame(width: 200, height: 30)
            .probe("row2")
            HStack(spacing: 4) {
                Rectangle().fill(Color.gray).fixedSize().probe("ideal")
                Circle().fill(Color.mint).fixedSize().probe("circleIdeal")
                Circle().strokeBorder(lineWidth: 2).fixedSize().probe("strokedIdeal")
                VStack(spacing: 0) {
                    Circle().fill(Color.teal).probe("vCircle")
                    Rectangle().fill(Color.pink).probe("vRect")
                }
                .frame(width: 60, height: 100)
                .probe("column")
            }
            .probe("row3")
        }
        .probe("stack")
    }

    /// Behaviour: stroke and trim parameters follow the model (frames constant, pixels change).
    public static let steps = Fixture(
        "shape/steps", size: CGSize(width: 200, height: 120),
        model: { ShapeStepsModel() },
        steps: [
            FixtureStep("rounder") { $0.radius = 20 },
            FixtureStep("thicker") { $0.lineWidth = 6 },
            FixtureStep("half") { $0.trimEnd = 0.5; $0.dashPhase = 4 },
        ]
    ) { model in
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: model.radius)
                .strokeBorder(Color.blue, style: StrokeStyle(lineWidth: model.lineWidth, dash: [6, 3], dashPhase: model.dashPhase))
                .frame(width: 120, height: 60)
                .probe("box")
            Circle().trim(from: 0, to: model.trimEnd).stroke(Color.red, lineWidth: 4).frame(width: 40, height: 40).probe("arc")
        }
        .probe("row")
    }

    /// Corners (sw-shapes): `ContainerRelativeShape` inside a `containerShape` (uniform padding
    /// shrinks the radius, horizontal-only padding keeps it, no container gives a rectangle, a
    /// nested container wins, a clip shape resolves too), a stroke of a stroked shape as a double
    /// outline, and the separator role drawing a hierarchical level at the primary level.
    public static let corners = Fixture("shape/corners", size: CGSize(width: 360, height: 220)) {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                ZStack {
                    Color.gray.opacity(0.3)
                    ContainerRelativeShape().fill(Color.red).padding(10).probe("uniform")
                }
                .frame(width: 80, height: 80)
                .containerShape(RoundedRectangle(cornerRadius: 30))
                ZStack {
                    Color.gray.opacity(0.3)
                    ContainerRelativeShape().fill(Color.red).padding(.horizontal, 10).probe("horizontal")
                }
                .frame(width: 80, height: 80)
                .containerShape(RoundedRectangle(cornerRadius: 30))
                ZStack {
                    Color.gray.opacity(0.3)
                    ContainerRelativeShape().fill(Color.red).padding(10).probe("plain")
                }
                .frame(width: 80, height: 80)
                ZStack {
                    Color.gray.opacity(0.3)
                    Color.blue.clipShape(ContainerRelativeShape()).padding(10).probe("clipped")
                }
                .frame(width: 80, height: 80)
                .containerShape(Circle())
                .padding(10)
                .containerShape(RoundedRectangle(cornerRadius: 30))
            }
            .probe("row1")
            HStack(spacing: 10) {
                Rectangle().stroke(lineWidth: 8).stroke(Color.blue, lineWidth: 2).frame(width: 80, height: 50).probe("double")
                Circle().stroke(lineWidth: 6).stroke(Color.green, lineWidth: 1).frame(width: 50, height: 50).probe("rings")
                SeparatorShape().fill(.tertiary).frame(width: 60, height: 50).probe("separatorTertiary")
                Rectangle().fill(.tertiary).frame(width: 60, height: 50).probe("tertiary")
            }
            .probe("row2")
        }
    }

    /// `ButtonBorderShape` drawn as a shape: each spelling filled in three frames, the
    /// automatic one under each control size, stroked inside its frame and as a clip.
    public static let buttonBorder = Fixture("shape/button-border", size: CGSize(width: 520, height: 330)) {
        let shapes: [(String, ButtonBorderShape)] = [
            ("automatic", .automatic), ("rounded", .roundedRectangle), ("radius12", .roundedRectangle(radius: 12)), ("capsule", .capsule), ("circle", .circle),
        ]
        let sizes: [(String, CGSize)] = [("wide", CGSize(width: 90, height: 40)), ("small", CGSize(width: 60, height: 22)), ("square", CGSize(width: 44, height: 44))]
        VStack(alignment: .leading, spacing: 10) {
            ForEach(sizes, id: \.0) { size in
                HStack(spacing: 8) {
                    ForEach(shapes, id: \.0) { shape in
                        shape.1.fill(Color.blue).frame(width: size.1.width, height: size.1.height).probe("\(shape.0)-\(size.0)")
                    }
                }
                .probe("row-\(size.0)")
            }
            HStack(spacing: 8) {
                ButtonBorderShape.automatic.fill(Color.green).frame(width: 70, height: 30).controlSize(.mini).probe("mini")
                ButtonBorderShape.automatic.fill(Color.green).frame(width: 70, height: 30).controlSize(.small).probe("smallControl")
                ButtonBorderShape.automatic.fill(Color.green).frame(width: 70, height: 30).controlSize(.regular).probe("regular")
                ButtonBorderShape.automatic.fill(Color.green).frame(width: 70, height: 30).controlSize(.large).probe("large")
                ButtonBorderShape.automatic.fill(Color.green).frame(width: 70, height: 30).controlSize(.extraLarge).probe("extraLarge")
            }
            .probe("controlSizes")
            HStack(spacing: 8) {
                ButtonBorderShape.automatic.strokeBorder(Color.red, lineWidth: 4).frame(width: 90, height: 40).probe("strokeBorder")
                Color.orange.frame(width: 90, height: 40).clipShape(.buttonBorder).probe("clip")
                Text("Label").padding(8).background(Color.yellow, in: .buttonBorder).probe("background")
                ButtonBorderShape.automatic.fill(Color.purple).frame(width: 90, height: 40).buttonBorderShape(.capsule).probe("environment")
            }
            .probe("uses")
        }
        .probe("stack")
    }

    /// Corner sizes too large for their rectangle, in both styles (`shape/oversized-corners`):
    /// 100 × 60 rectangles with corners 60 × 8, 8 × 40, 60 × 40 and 70 × 70, continuous above
    /// and circular below.
    public static let oversizedCorners = Fixture("shape/oversized-corners", size: CGSize(width: 448, height: 152)) {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                RoundedRectangle(cornerSize: CGSize(width: 60, height: 8), style: .continuous).fill(Color.blue).frame(width: 100, height: 60).probe("wideContinuous")
                RoundedRectangle(cornerSize: CGSize(width: 8, height: 40), style: .continuous).fill(Color.blue).frame(width: 100, height: 60).probe("tallContinuous")
                RoundedRectangle(cornerSize: CGSize(width: 60, height: 40), style: .continuous).fill(Color.blue).frame(width: 100, height: 60).probe("bothContinuous")
                RoundedRectangle(cornerSize: CGSize(width: 70, height: 70), style: .continuous).fill(Color.blue).frame(width: 100, height: 60).probe("squareContinuous")
            }
            HStack(spacing: 8) {
                RoundedRectangle(cornerSize: CGSize(width: 60, height: 8), style: .circular).fill(Color.green).frame(width: 100, height: 60).probe("wideCircular")
                RoundedRectangle(cornerSize: CGSize(width: 8, height: 40), style: .circular).fill(Color.green).frame(width: 100, height: 60).probe("tallCircular")
                RoundedRectangle(cornerSize: CGSize(width: 60, height: 40), style: .circular).fill(Color.green).frame(width: 100, height: 60).probe("bothCircular")
                RoundedRectangle(cornerSize: CGSize(width: 70, height: 70), style: .circular).fill(Color.green).frame(width: 100, height: 60).probe("squareCircular")
            }
        }
        .padding(12)
    }

    @MainActor fileprivate static func cell<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        ZStack { Color.gray.opacity(0.3); content() }.frame(width: 80, height: 80)
    }

    /// `ConcentricRectangle` (`shape/concentric`): in a rounded container of radius 30, a
    /// rectangle inset evenly by 10, inset on the sides only, held to a minimum radius, with
    /// fixed corners beside concentric ones, uniform, and off centre in a corner (row 0); without
    /// a container, in a circle, in an uneven container, inset by more than the radius, as a
    /// stroke, and as a clip (row 1).
    public static let concentric = Fixture("shape/concentric", size: CGSize(width: 550, height: 200)) {
        Group {
            #if compiler(>=6.2)
            if #available(macOS 26.0, iOS 26.0, *) { ConcentricGrid() }
            #endif
        }
        .probe("grid")
    }

    /// Shapes put together (`shape/composed-forms`). Row 0: sizes with anchors, a scale
    /// about a corner then a turn about another, a turn then a scale, a transform then an
    /// offset. Row 1: a dashed stroke of a trimmed ellipse with a phase, a normalized path
    /// of two overlapping rectangles stroked, `.rect(cornerSize:)` clipping a colour,
    /// `.rect` with two radii in the circular style clipping a gradient.
    public static let composedForms = Fixture("shape/composed-forms", size: CGSize(width: 420, height: 180)) {
        VStack(spacing: 20) {
            HStack(spacing: 20) {
                ZStack {
                    Circle().size(width: 40, height: 30, anchor: .bottomTrailing).fill(Color.blue)
                    Circle().size(width: 40, height: 30, anchor: .topLeading).fill(Color.red)
                    Capsule().size(width: 20, height: 12, anchor: UnitPoint(x: 0.25, y: 1)).fill(Color.green)
                }.frame(width: 80, height: 60).border(Color.gray).probe("sized")
                Rectangle().scale(x: 0.5, y: 0.8, anchor: .topLeading).rotation(.degrees(20), anchor: .bottomLeading).fill(Color.green).frame(width: 80, height: 60).border(Color.gray).probe("scaledTurned")
                Rectangle().rotation(.degrees(20), anchor: .bottomLeading).scale(x: 0.5, y: 0.8, anchor: .topLeading).fill(Color.orange).frame(width: 80, height: 60).border(Color.gray).probe("turnedScaled")
                Ellipse().transform(CGAffineTransform(a: 0.5, b: 0.2, c: -0.2, d: 0.5, tx: 30, ty: 5)).offset(x: 6, y: 8).fill(Color.purple).frame(width: 80, height: 60).border(Color.gray).probe("transformed")
            }
            HStack(spacing: 20) {
                Ellipse().trim(from: 0.1, to: 0.7).stroke(Color.red, style: StrokeStyle(lineWidth: 6, lineCap: .round, dash: [8, 9], dashPhase: 5)).padding(6).frame(width: 80, height: 60).probe("dashed")
                Path { path in
                    path.addRect(CGRect(x: 8, y: 8, width: 44, height: 30))
                    path.addRect(CGRect(x: 30, y: 22, width: 42, height: 30))
                }.normalized(eoFill: true).stroke(Color.blue, lineWidth: 3).frame(width: 80, height: 60).probe("normalized")
                Color.teal.clipShape(.rect(cornerSize: CGSize(width: 24, height: 10))).frame(width: 80, height: 60).probe("cornerSize")
                LinearGradient(colors: [.yellow, .red], startPoint: .top, endPoint: .bottom)
                    .clipShape(.rect(topLeadingRadius: 20, bottomTrailingRadius: 28, style: .circular)).frame(width: 80, height: 60).probe("twoRadii")
            }
        }
        .frame(width: 420, height: 180)
        .background(Color.white)
    }

    public static let all: [Fixture] = [builtin, stroke, path, modifiers, border, layout, steps, corners, buttonBorder, oversizedCorners, concentric, trimForms, fillForms, composedForms]
}

/// A rectangle used as a separator (`Shape.role`).
/// A wedge with a sharp corner at its top (`shape/trim-forms`).
struct TrimWedge: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + 6, y: rect.maxY - 4))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.minY + 12))
        path.addLine(to: CGPoint(x: rect.maxX - 6, y: rect.maxY - 4))
        return path
    }
}

struct SeparatorShape: Shape {
    static var role: ShapeRole { .separator }
    func path(in rect: CGRect) -> Path { Path(rect) }
}

/// The cells of `shape/concentric` (`ConcentricRectangle` arrived with macOS 26).
#if compiler(>=6.2)
@available(macOS 26.0, iOS 26.0, *)
private struct ConcentricGrid: View {
    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                ShapeFixtures.cell { ConcentricRectangle().fill(Color.red).padding(10) }.containerShape(RoundedRectangle(cornerRadius: 30))
                ShapeFixtures.cell { ConcentricRectangle().fill(Color.red).padding(.horizontal, 10) }.containerShape(RoundedRectangle(cornerRadius: 30))
                ShapeFixtures.cell { ConcentricRectangle(corners: .concentric(minimum: .fixed(26))).fill(Color.red).padding(10) }.containerShape(RoundedRectangle(cornerRadius: 30))
                ShapeFixtures.cell { ConcentricRectangle(topLeadingCorner: .fixed(4), topTrailingCorner: .concentric, bottomLeadingCorner: .concentric, bottomTrailingCorner: .fixed(16)).fill(Color.red).padding(10) }
                    .containerShape(RoundedRectangle(cornerRadius: 30))
                ShapeFixtures.cell { ConcentricRectangle(corners: .concentric, isUniform: true).fill(Color.red).padding(.leading, 4).padding(.top, 4).padding(.trailing, 24).padding(.bottom, 24) }
                    .containerShape(RoundedRectangle(cornerRadius: 30))
                ShapeFixtures.cell { ConcentricRectangle().fill(Color.red).padding(.leading, 4).padding(.top, 4).padding(.trailing, 24).padding(.bottom, 24) }
                    .containerShape(RoundedRectangle(cornerRadius: 30))
            }
            HStack(spacing: 10) {
                ShapeFixtures.cell { ConcentricRectangle(corners: .concentric(minimum: .fixed(8))).fill(Color.red).padding(10) }
                ShapeFixtures.cell { ConcentricRectangle().fill(Color.red).padding(10) }.containerShape(Circle())
                ShapeFixtures.cell { ConcentricRectangle().fill(Color.red).padding(10) }
                    .containerShape(UnevenRoundedRectangle(topLeadingRadius: 36, bottomLeadingRadius: 0, bottomTrailingRadius: 20, topTrailingRadius: 12))
                ShapeFixtures.cell { ConcentricRectangle().fill(Color.red).padding(34) }.containerShape(RoundedRectangle(cornerRadius: 30))
                ShapeFixtures.cell { ConcentricRectangle().stroke(Color.blue, lineWidth: 6).padding(10) }.containerShape(RoundedRectangle(cornerRadius: 30))
                ShapeFixtures.cell { Color.blue.clipShape(ConcentricRectangle()).padding(10) }.containerShape(RoundedRectangle(cornerRadius: 30, style: .circular))
            }
        }
    }
}
#endif
