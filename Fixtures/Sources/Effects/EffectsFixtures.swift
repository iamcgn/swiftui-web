// Layer effect fixtures: `shadow` paints outside the frame without changing layout, `zIndex`
// reorders overlapping siblings, and `hidden` keeps a view's space while drawing nothing.
import SwiftUI
import FixtureKit

/// Drives `effects/corners`.
@Observable
public final class EffectStepsModel {
    public var saturation: Double = 1
    public var blur: CGFloat = 0
    public var shadowRadius: CGFloat = 0
    public var brightness: Double = 0
    public init() {}
}

public enum EffectsFixtures {
    public static let shadow = Fixture("effects/shadow", size: CGSize(width: 360, height: 260)) {
        VStack(spacing: 50) {
            HStack(spacing: 60) {
                Color.red.frame(width: 60, height: 60).shadow(radius: 8).probe("default")
                Color.blue.frame(width: 60, height: 60).shadow(color: .black, radius: 4, x: 6).probe("offset")
                Circle().fill(Color.green).frame(width: 60, height: 60).shadow(color: .blue.opacity(0.5), radius: 0, x: 4).probe("hard")
            }
            .probe("row1")
            HStack(spacing: 60) {
                Text("Shadow").font(.title).shadow(radius: 2).probe("text")
                RoundedRectangle(cornerRadius: 12).fill(Color.orange).frame(width: 90, height: 50).shadow(color: .purple, radius: 12).probe("rounded")
                Color.gray.frame(width: 60, height: 60).opacity(0.5).shadow(radius: 6).probe("faded")
            }
            .probe("row2")
        }
        .probe("stack")
    }

    /// Black squares on a transparent background: the golden's alpha across each edge gives
    /// the blur profile (Docs/elements/Effects.md).
    public static let shadowProfile = Fixture("effects/shadow-profile", size: CGSize(width: 360, height: 160)) {
        HStack(spacing: 60) {
            Color.black.frame(width: 60, height: 60).shadow(color: .black, radius: 10).probe("blur10")
            Color.black.frame(width: 60, height: 60).shadow(color: .black, radius: 4, x: 10).probe("blur4")
            Color.black.frame(width: 60, height: 60).shadow(color: .red, radius: 0, x: 5).probe("sharp")
        }
        .probe("row")
    }

    /// Vertical offsets. The harness's offscreen window draws them upwards (a CoreGraphics
    /// base-space offset), unlike a window on screen, so this fixture's pixels are not compared.
    public static let shadowOffset = Fixture("effects/shadow-offset", size: CGSize(width: 360, height: 160)) {
        HStack(spacing: 60) {
            Color.blue.frame(width: 60, height: 60).shadow(color: .black, radius: 4, x: 6, y: 6).probe("offset")
            Color.black.frame(width: 60, height: 60).shadow(color: .red, radius: 0, x: 5, y: 5).probe("sharp")
            Text("Shadow").font(.title).shadow(radius: 2, y: 2).probe("text")
        }
        .probe("row")
    }

    public static let zIndex = Fixture("effects/zindex", size: CGSize(width: 320, height: 240)) {
        VStack(spacing: 30) {
            ZStack {
                Color.red.frame(width: 80, height: 80).offset(x: -25, y: -15).zIndex(2).probe("red")
                Color.blue.frame(width: 80, height: 80).probe("blue")
                Color.green.frame(width: 80, height: 80).offset(x: 25, y: 15).zIndex(1).probe("green")
                Color.yellow.frame(width: 120, height: 120).zIndex(-1).probe("yellow")
            }
            .probe("zstack")
            HStack(spacing: -30) {
                Color.orange.frame(width: 70, height: 50).probe("first")
                Color.purple.frame(width: 70, height: 50).zIndex(1).probe("middle")
                Color.mint.frame(width: 70, height: 50).probe("last")
            }
            .probe("hstack")
        }
        .probe("stack")
    }

    public static let hidden = Fixture("effects/hidden", size: CGSize(width: 240, height: 200)) {
        VStack(spacing: 10) {
            Text("Above").probe("above")
            Color.red.frame(width: 80, height: 30).hidden().probe("hidden")
            Text("Below").probe("below")
            HStack(spacing: 8) {
                Button("Ghost") {}.hidden().probe("ghostButton")
                Color.blue.frame(width: 40, height: 20).probe("visible")
            }
            .probe("row")
            Color.green.frame(width: 60, height: 20).opacity(0).probe("transparent")
        }
        .probe("stack")
    }


    // MARK: Colour effects

    /// Known sRGB inputs for measuring the colour filters (Docs/elements/Effects.md).
    static let samples: [Color] = [
        Color(red: 0.8, green: 0.4, blue: 0.2),
        Color(red: 0.2, green: 0.6, blue: 0.9),
        Color(red: 0.5, green: 0.5, blue: 0.5),
        Color(red: 1, green: 0, blue: 0),
        Color(red: 0.8, green: 0.4, blue: 0.2).opacity(0.5),
    ]

    static func swatchGrid<V: View>(_ name: String, columns: [String], @ViewBuilder cell: @escaping @Sendable (Color, Int) -> V) -> Fixture {
        Fixture(name, size: CGSize(width: 40 * columns.count + 20, height: 40 * samples.count + 20), content: {
            VStack(spacing: 10) {
                ForEach(0..<samples.count, id: \.self) { row in
                    HStack(spacing: 10) {
                        ForEach(0..<columns.count, id: \.self) { column in
                            cell(samples[row], column).frame(width: 30, height: 30).probe("\(columns[column])-\(row)")
                        }
                    }
                }
            }
            .probe("grid")
        }).rasterized()
    }

    public static let brightness = swatchGrid("effects/brightness", columns: ["plain", "b02", "b05", "bneg", "c05", "c15", "c2"]) { color, column in
        switch column {
        case 0: color
        case 1: color.brightness(0.2)
        case 2: color.brightness(0.5)
        case 3: color.brightness(-0.3)
        case 4: color.contrast(0.5)
        case 5: color.contrast(1.5)
        default: color.contrast(2)
        }
    }

    public static let saturation = swatchGrid("effects/saturation", columns: ["plain", "s05", "s2", "s025", "g05", "g1", "h90", "h200"]) { color, column in
        switch column {
        case 0: color
        case 1: color.saturation(0.5)
        case 2: color.saturation(2)
        case 3: color.saturation(0.25)
        case 4: color.grayscale(0.5)
        case 5: color.grayscale(1)
        case 6: color.hueRotation(.degrees(90))
        default: color.hueRotation(.degrees(200))
        }
    }

    public static let colorMap = swatchGrid("effects/color-map", columns: ["plain", "invert", "mulBlue", "mulHalf", "lumAlpha", "chain"]) { color, column in
        switch column {
        case 0: color
        case 1: color.colorInvert()
        case 2: color.colorMultiply(Color(red: 0, green: 0.5, blue: 1))
        case 3: color.colorMultiply(Color(red: 1, green: 1, blue: 1).opacity(0.5))
        case 4: color.luminanceToAlpha()
        default: color.saturation(0).brightness(0.2).colorInvert()
        }
    }

    /// Effects over a coloured background and on text: the alpha-changing filters composite
    /// with what is behind, and text keeps its layout.
    public static let colorText = Fixture("effects/color-text", size: CGSize(width: 360, height: 200), content: {
        ZStack {
            Color(red: 0.1, green: 0.2, blue: 0.3).frame(width: 340, height: 180).probe("background")
            VStack(spacing: 12) {
                HStack(spacing: 20) {
                    Text("Bright").font(.title).foregroundStyle(Color(red: 0.8, green: 0.4, blue: 0.2)).brightness(0.3).probe("bright")
                    Text("Gray").font(.title).foregroundStyle(Color(red: 0.8, green: 0.4, blue: 0.2)).grayscale(1).probe("gray")
                    Text("Invert").font(.title).foregroundStyle(Color(red: 0.8, green: 0.4, blue: 0.2)).colorInvert().probe("invert")
                }
                .probe("row1")
                HStack(spacing: 20) {
                    Circle().fill(Color(red: 0.8, green: 0.4, blue: 0.2)).frame(width: 40, height: 40).luminanceToAlpha().probe("lumCircle")
                    Text("Hue").padding(.horizontal, 10).padding(.vertical, 4).background(Capsule().fill(Color(red: 0.9, green: 0.2, blue: 0.3))).hueRotation(.degrees(120)).probe("capsule")
                    Image(systemName: "star.fill").font(.largeTitle).foregroundStyle(Color.yellow).saturation(0).probe("symbol")
                    RoundedRectangle(cornerRadius: 8).fill(Color(red: 0.2, green: 0.6, blue: 0.9)).frame(width: 60, height: 40).colorMultiply(Color(red: 1, green: 0.5, blue: 0.5)).probe("multiplied")
                }
                .probe("row2")
            }
            .probe("stack")
        }
        .probe("zstack")
    }).rasterized()

    /// Gaussian blur: the edge profile of a square, `opaque`, text, and the frame it keeps.
    public static let blur = Fixture("effects/blur", size: CGSize(width: 360, height: 200), content: {
        VStack(spacing: 30) {
            HStack(spacing: 50) {
                Color.black.frame(width: 50, height: 50).blur(radius: 6).probe("blur6")
                Color(red: 0.8, green: 0.4, blue: 0.2).frame(width: 50, height: 50).blur(radius: 3, opaque: true).probe("opaque3")
                Color.blue.frame(width: 50, height: 50).blur(radius: 0).probe("blur0")
            }
            .probe("row1")
            HStack(spacing: 30) {
                Text("Blurred").font(.title).blur(radius: 2).probe("text")
                HStack(spacing: 0) {
                    Color.red.frame(width: 30, height: 40)
                    Color.green.frame(width: 30, height: 40)
                }
                .blur(radius: 4)
                .probe("pair")
            }
            .probe("row2")
        }
        .probe("stack")
    }).rasterized()

    /// Blend modes over a two-colour background.
    static let blendModes: [(String, BlendMode)] = [
        ("normal", .normal), ("multiply", .multiply), ("screen", .screen), ("overlay", .overlay), ("darken", .darken), ("lighten", .lighten),
        ("colorDodge", .colorDodge), ("colorBurn", .colorBurn), ("softLight", .softLight), ("hardLight", .hardLight), ("difference", .difference),
        ("exclusion", .exclusion), ("hue", .hue), ("saturation", .saturation), ("color", .color), ("luminosity", .luminosity),
        ("sourceAtop", .sourceAtop), ("destinationOver", .destinationOver), ("destinationOut", .destinationOut), ("plusDarker", .plusDarker), ("plusLighter", .plusLighter),
    ]

    public static let blend = Fixture("effects/blend", size: CGSize(width: 380, height: 220), content: {
        ZStack {
            HStack(spacing: 0) {
                Color(red: 0.2, green: 0.6, blue: 0.9).frame(width: 160)
                Color(red: 0.9, green: 0.9, blue: 0.2).frame(width: 200)
            }
            .probe("background")
            VStack(spacing: 6) {
                ForEach(0..<3, id: \.self) { row in
                    HStack(spacing: 6) {
                        ForEach(0..<7, id: \.self) { column in
                            let index = row * 7 + column
                            Color(red: 0.8, green: 0.4, blue: 0.2).opacity(index == 20 ? 0.5 : 1)
                                .frame(width: 44, height: 44)
                                .blendMode(blendModes[index].1)
                                .probe(blendModes[index].0)
                        }
                    }
                }
            }
            .probe("grid")
        }
        .frame(width: 380, height: 220)
        .probe("zstack")
    }).rasterized()

    // MARK: Masks and compositing

    /// `mask`: the content shows through the mask's alpha; the mask is laid out like an overlay.
    public static let mask = Fixture("effects/mask", size: CGSize(width: 400, height: 220), content: {
        VStack(spacing: 30) {
            HStack(spacing: 30) {
                Color.red.frame(width: 80, height: 80).mask { Circle() }.probe("circle")
                LinearGradient(colors: [.blue, .green], startPoint: .leading, endPoint: .trailing)
                    .frame(width: 120, height: 80)
                    .mask { Text("Mask").font(.system(size: 40, weight: .bold)) }
                    .probe("gradientText")
                Color.blue.frame(width: 80, height: 80).mask(alignment: .topLeading) { Rectangle().frame(width: 40, height: 40) }.probe("aligned")
            }
            .probe("row1")
            HStack(spacing: 30) {
                Color.green.frame(width: 80, height: 80).mask { Circle().opacity(0.5) }.probe("half")
                Color.purple.frame(width: 120, height: 50)
                    .mask { LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing) }
                    .probe("fade")
                Text("Masked text").mask { Rectangle().frame(width: 50) }.probe("text")
            }
            .probe("row2")
        }
        .probe("stack")
    }).rasterized()

    /// Effects set outside a mask and inside it (`effects/mask-effects`). Row 0: a blur outside
    /// a circle mask, a blur inside it, a blur on the mask's own view, an opacity outside.
    /// Row 1: a saturation and a brightness outside, a blur outside a gradient mask, a shadow
    /// and a blur both outside, and a blur outside a mask under a scale. Row 2: a shadow and a
    /// blur outside `clipShape`, a shadow outside `clipped`, and one outside a compositing group
    /// of the masked tile.
    public static let maskEffects = Fixture("effects/mask-effects", size: CGSize(width: 440, height: 280), content: {
        VStack(spacing: 30) {
            HStack(spacing: 30) {
                MaskTile().mask { Circle().frame(width: 44, height: 44) }.blur(radius: 4).probe("blurOutside")
                MaskTile().blur(radius: 4).mask { Circle().frame(width: 44, height: 44) }.probe("blurInside")
                MaskTile().mask { Circle().frame(width: 36, height: 36).blur(radius: 4) }.probe("blurredMask")
                MaskTile().mask { Circle().frame(width: 44, height: 44) }.opacity(0.5).probe("fadedOutside")
            }
            HStack(spacing: 30) {
                MaskTile().mask { Circle().frame(width: 44, height: 44) }.saturation(0).brightness(0.2).probe("coloursOutside")
                MaskTile().mask { LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing) }.blur(radius: 4).probe("gradientMask")
                MaskTile().mask { Circle().frame(width: 44, height: 44) }.shadow(color: .black, radius: 4).blur(radius: 2).probe("shadowAndBlur")
                MaskTile().mask { Circle().frame(width: 44, height: 44) }.blur(radius: 4).scaleEffect(0.6).probe("scaled")
            }
            HStack(spacing: 30) {
                MaskTile().clipShape(Circle()).shadow(color: .black, radius: 4).probe("clipShadow")
                MaskTile().clipShape(Circle()).blur(radius: 4).probe("clipBlur")
                MaskTile().frame(width: 40, height: 40).clipped().shadow(color: .black, radius: 4).probe("clippedShadow")
                MaskTile().mask { Circle().frame(width: 44, height: 44) }.compositingGroup().shadow(color: .black, radius: 4).probe("groupedShadow")
            }
        }
        .padding(20)
        .probe("stack")
    }).rasterized()

    /// A two-coloured 60 × 50 tile for `effects/mask-effects`.
    struct MaskTile: View {
        var body: some View {
            HStack(spacing: 0) { Color.red; Color.blue }.frame(width: 60, height: 50)
        }
    }

    /// Mask forms: several views in one mask, guides inside it, a mask larger than its content,
    /// masks on masks and a mask beside a shadow and an overlay.
    public static let maskForms = Fixture("effects/mask-forms", size: CGSize(width: 520, height: 180), content: {
        VStack(spacing: 20) {
            HStack(spacing: 20) {
                Color.red.frame(width: 70, height: 50)
                    .mask(alignment: .bottomTrailing) {
                        Rectangle().frame(width: 50, height: 16)
                        Rectangle().frame(width: 16, height: 40)
                    }
                    .probe("several")
                Color.red.frame(width: 70, height: 50)
                    .mask(alignment: .top) { Rectangle().frame(width: 30, height: 20).alignmentGuide(.top) { _ in -10 } }
                    .probe("guided")
                Color.red.frame(width: 70, height: 50)
                    .mask(alignment: .top) {
                        Rectangle().frame(width: 40, height: 10).alignmentGuide(.top) { _ in -10 }
                        Rectangle().frame(width: 10, height: 30).alignmentGuide(.top) { _ in -20 }
                    }
                    .probe("guidedGroup")
                Color.red.frame(width: 40, height: 30).mask { Circle().frame(width: 70, height: 70) }.frame(width: 70, height: 50).probe("larger")
                Color.red.frame(width: 70, height: 50).mask { Circle() }.mask { Rectangle().frame(width: 30) }.probe("twice")
            }
            HStack(spacing: 20) {
                Color.blue.frame(width: 70, height: 50).mask { Capsule().frame(height: 30) }.shadow(color: .black, radius: 2, x: 4, y: 4).probe("shadowed")
                Color.blue.frame(width: 70, height: 50).overlay(alignment: .topLeading) { Color.green.frame(width: 40, height: 40).offset(x: -10, y: -10) }
                    .mask { Circle() }.probe("overOverlay")
                Color.blue.frame(width: 70, height: 50).mask { Circle() }.overlay(alignment: .topLeading) { Color.green.frame(width: 20, height: 20) }.probe("underOverlay")
                Color.blue.frame(width: 70, height: 50).mask { Color.black.opacity(0.5); Circle().frame(width: 30, height: 30) }.probe("overlapping")
                Color.blue.frame(width: 70, height: 50).mask(Circle().offset(x: 20)).probe("offsetMask")
            }
        }
        .probe("stack")
    }).rasterized()

    /// Two overlapping circles under an effect, with and without a compositing group: SwiftUI
    /// applies opacity, shadows and blend modes to each element unless the group composites them.
    static func pair() -> some View {
        ZStack {
            Circle().fill(Color.red).frame(width: 50, height: 50).offset(x: -12)
            Circle().fill(Color.blue).frame(width: 50, height: 50).offset(x: 12)
        }
        .frame(width: 80, height: 60)
    }

    public static let compositing = Fixture("effects/compositing", size: CGSize(width: 420, height: 300), content: {
        ZStack {
            Color(red: 0.9, green: 0.9, blue: 0.6).frame(width: 400, height: 280)
            VStack(spacing: 20) {
                HStack(spacing: 20) {
                    pair().opacity(0.5).probe("opacity")
                    pair().compositingGroup().opacity(0.5).probe("opacityGroup")
                    pair().shadow(color: .black, radius: 3, x: 6).probe("shadow")
                    pair().compositingGroup().shadow(color: .black, radius: 3, x: 6).probe("shadowGroup")
                }
                .probe("row1")
                HStack(spacing: 20) {
                    pair().blendMode(.multiply).probe("blend")
                    pair().compositingGroup().blendMode(.multiply).probe("blendGroup")
                    pair().blur(radius: 3).probe("blur")
                    pair().drawingGroup().blur(radius: 3).probe("blurGroup")
                }
                .probe("row2")
                HStack(spacing: 20) {
                    Text("Label").padding(8).background(Color.white).shadow(color: .black, radius: 2, x: 4).probe("labelShadow")
                    Text("Label").padding(8).background(Color.white).compositingGroup().shadow(color: .black, radius: 2, x: 4).probe("labelShadowGroup")
                    pair().colorInvert().probe("invert")
                    pair().opacity(0.5).colorInvert().probe("invertOpacity")
                }
                .probe("row3")
            }
            .probe("stack")
        }
        .probe("zstack")
    }).rasterized()

    /// Corners (sw-effects): effects cover what a view paints outside its frame (a 20 pt stroke on
    /// a 40 pt frame under `saturation(0)`, a shadow, a blur and a blend), `drawingGroup`'s
    /// options, and the effect values animating (`effects/corners` steps: a colour effect, a blur
    /// radius and a shadow tween to new values).
    public static let corners = Fixture(
        "effects/corners", size: CGSize(width: 360, height: 220),
        model: { EffectStepsModel() },
        steps: [
            FixtureStep("changed") { $0.saturation = 0; $0.blur = 6; $0.shadowRadius = 8; $0.brightness = 0.4 },
        ]
    ) { model in
        VStack(spacing: 30) {
            HStack(spacing: 50) {
                Rectangle().stroke(Color.red, lineWidth: 20).frame(width: 40, height: 40).saturation(0).probe("overflowSaturation")
                Rectangle().stroke(Color.red, lineWidth: 20).frame(width: 40, height: 40).shadow(color: .black, radius: 0, x: 30, y: 0).probe("overflowShadow")
                Rectangle().stroke(Color.red, lineWidth: 20).frame(width: 40, height: 40).blur(radius: 2).probe("overflowBlur")
                Circle().fill(Color.red).drawingGroup(opaque: true, colorMode: .linear).frame(width: 60, height: 60).probe("opaqueGroup")
            }
            .probe("row1")
            HStack(spacing: 30) {
                Color.blue.frame(width: 60, height: 60).saturation(model.saturation).probe("saturation")
                Color.blue.frame(width: 60, height: 60).blur(radius: model.blur).probe("blur")
                Color.blue.frame(width: 60, height: 60).shadow(color: .black, radius: model.shadowRadius, x: 4, y: 4).probe("shadow")
                Color.blue.frame(width: 60, height: 60).brightness(model.brightness).probe("brightness")
            }
            .probe("row2")
        }
    }.rasterized()

    /// Shadows drawn by SwiftUI's own renderer: inside a `drawingGroup` the blur is half as
    /// wide as the same shadow drawn by the window's layers (the last row).
    public static let shadowGroup = Fixture("effects/shadow-group", size: CGSize(width: 480, height: 380)) {
        VStack(spacing: 50) {
            HStack(spacing: 60) {
                Color.black.frame(width: 60, height: 60).shadow(color: .black, radius: 10).probe("blur10")
                Color.black.frame(width: 60, height: 60).shadow(color: .black, radius: 4, x: 10).probe("blur4")
                Color.blue.frame(width: 60, height: 60).shadow(color: .black, radius: 8, x: 4, y: 4).probe("offset")
                Circle().fill(Color.red).frame(width: 60, height: 60).shadow(color: .black, radius: 16).probe("blur16")
            }
            .padding(40)
            .drawingGroup()
            .probe("group")
            HStack(spacing: 60) {
                Color.black.frame(width: 60, height: 60).drawingGroup().shadow(color: .black, radius: 10).probe("outside")
                Color.black.frame(width: 60, height: 60).shadow(color: .black, radius: 10).drawingGroup().probe("inside")
                Color.black.frame(width: 60, height: 60).shadow(color: .black, radius: 10).compositingGroup().probe("compositing")
                Color.black.frame(width: 60, height: 60).shadow(color: .black, radius: 10).probe("plain")
            }
            .probe("row")
        }
    }

    /// More shadows drawn by SwiftUI's renderer (`effects/shadow-shapes`), all of radius 6
    /// inside one `drawingGroup`. Row 0: a capsule longer than tall, a tall one, a circular
    /// capsule, a rounded rectangle of the same size for reference. Row 1: a rectangle under
    /// `rotationEffect` of 30°, a `Rectangle().rotation` of 30° (a slanted outline), a canvas
    /// filling a rectangle in a context turned 30°, and a title.
    public static let shadowShapes = Fixture("effects/shadow-shapes", size: CGSize(width: 480, height: 260)) {
        VStack(spacing: 40) {
            HStack(spacing: 40) {
                Capsule().fill(Color.red).frame(width: 80, height: 30).shadow(color: .black, radius: 6).probe("long")
                Capsule().fill(Color.red).frame(width: 30, height: 70).shadow(color: .black, radius: 6).probe("tall")
                Capsule(style: .circular).fill(Color.red).frame(width: 80, height: 30).shadow(color: .black, radius: 6).probe("circular")
                RoundedRectangle(cornerRadius: 15).fill(Color.red).frame(width: 80, height: 30).shadow(color: .black, radius: 6).probe("rounded")
            }
            HStack(spacing: 40) {
                Rectangle().fill(Color.red).frame(width: 60, height: 30).rotationEffect(.degrees(30)).shadow(color: .black, radius: 6).probe("turned")
                Rectangle().rotation(.degrees(30)).fill(Color.red).frame(width: 60, height: 30).shadow(color: .black, radius: 6).probe("slanted")
                Canvas { context, size in
                    context.translateBy(x: size.width / 2, y: size.height / 2)
                    context.rotate(by: .degrees(30))
                    context.addFilter(.shadow(color: .black, radius: 6))
                    context.fill(Path(CGRect(x: -30, y: -15, width: 60, height: 30)), with: .color(.red))
                }
                .frame(width: 90, height: 70)
                .probe("canvas")
                Text("Shadow").font(.title).frame(width: 80).shadow(color: .black, radius: 6).probe("text")
            }
        }
        .padding(30)
        .drawingGroup()
        .probe("group")
    }

    /// Shadows of strokes and symbols drawn by SwiftUI's renderer (`effects/shadow-strokes`),
    /// all of radius 6 inside one `drawingGroup`. Row 0: a stroked rectangle, a stroked
    /// rounded rectangle, a stroked circle, a stroked rectangle under `rotationEffect` of 30°.
    /// Row 1: canvases stroking a rectangle upright and in a context turned 30°, a filled
    /// ellipse in a turned context, and two symbols.
    public static let shadowStrokes = Fixture("effects/shadow-strokes", size: CGSize(width: 480, height: 240)) {
        VStack(spacing: 40) {
            HStack(spacing: 40) {
                Rectangle().stroke(Color.red, lineWidth: 6).frame(width: 60, height: 30).shadow(color: .black, radius: 6).probe("stroked")
                RoundedRectangle(cornerRadius: 10).stroke(Color.red, lineWidth: 6).frame(width: 60, height: 30).shadow(color: .black, radius: 6).probe("strokedRounded")
                Circle().stroke(Color.red, lineWidth: 6).frame(width: 40, height: 40).shadow(color: .black, radius: 6).probe("strokedCircle")
                Rectangle().stroke(Color.red, lineWidth: 6).frame(width: 60, height: 30).rotationEffect(.degrees(30)).shadow(color: .black, radius: 6).probe("strokedTurned")
            }
            HStack(spacing: 30) {
                ShadowStrokeCanvas(turn: 0, ellipse: false).probe("canvasStroke")
                ShadowStrokeCanvas(turn: 30, ellipse: false).probe("canvasStrokeTurned")
                ShadowStrokeCanvas(turn: 30, ellipse: true).probe("canvasEllipseTurned")
                Image(systemName: "star.fill").font(.system(size: 32)).foregroundStyle(.red).frame(width: 44, height: 44).shadow(color: .black, radius: 6).probe("symbol")
                Image(systemName: "circle").font(.system(size: 32)).foregroundStyle(.red).frame(width: 44, height: 44).shadow(color: .black, radius: 6).probe("symbolOutline")
            }
        }
        .padding(30)
        .drawingGroup()
        .probe("group")
    }

    /// Shadows of stroked circles and their kin drawn by SwiftUI's renderer
    /// (`effects/shadow-rings`), inside one `drawingGroup`. Row 0: circles of 40 stroked 2, 6
    /// and 12 wide under a shadow of radius 6, and 6 wide under radii 3 and 12. Row 1: a
    /// stroked ellipse, a stroked border, a dashed circle, a stroked capsule, a filled circle.
    public static let shadowRings = Fixture("effects/shadow-rings", size: CGSize(width: 480, height: 240)) {
        VStack(spacing: 40) {
            HStack(spacing: 40) {
                Circle().stroke(Color.red, lineWidth: 2).frame(width: 40, height: 40).shadow(color: .black, radius: 6).probe("thin")
                Circle().stroke(Color.red, lineWidth: 6).frame(width: 40, height: 40).shadow(color: .black, radius: 6).probe("six")
                Circle().stroke(Color.red, lineWidth: 12).frame(width: 40, height: 40).shadow(color: .black, radius: 6).probe("thick")
                Circle().stroke(Color.red, lineWidth: 6).frame(width: 40, height: 40).shadow(color: .black, radius: 3).probe("near")
                Circle().stroke(Color.red, lineWidth: 6).frame(width: 40, height: 40).shadow(color: .black, radius: 12).probe("far")
            }
            HStack(spacing: 40) {
                Ellipse().stroke(Color.red, lineWidth: 6).frame(width: 60, height: 30).shadow(color: .black, radius: 6).probe("ellipse")
                Circle().strokeBorder(Color.red, lineWidth: 6).frame(width: 40, height: 40).shadow(color: .black, radius: 6).probe("border")
                Circle().stroke(Color.red, style: StrokeStyle(lineWidth: 6, dash: [8, 6])).frame(width: 40, height: 40).shadow(color: .black, radius: 6).probe("dashed")
                Capsule().stroke(Color.red, lineWidth: 6).frame(width: 60, height: 30).shadow(color: .black, radius: 6).probe("capsule")
                Circle().fill(Color.red).frame(width: 40, height: 40).shadow(color: .black, radius: 6).probe("filled")
            }
        }
        .padding(30)
        .drawingGroup()
        .probe("group")
    }

    /// What `effects/shadow-rings` left (`effects/shadow-ring-styles`), inside one
    /// `drawingGroup`. Row 0: circles of 40 stroked 6 wide under a shadow of radius 6 with a
    /// gradient, a half-clear red and a blue of a hierarchy's second level. Row 1: strokes 1
    /// and 3 wide under radius 12, and 12 and 16 wide under radius 2 (widths over sigma of a
    /// sixth, a half, 12 and 16).
    public static let shadowRingStyles = Fixture("effects/shadow-ring-styles", size: CGSize(width: 400, height: 240)) {
        VStack(spacing: 40) {
            HStack(spacing: 40) {
                Circle().stroke(LinearGradient(colors: [.red, .blue], startPoint: .leading, endPoint: .trailing), lineWidth: 6).frame(width: 40, height: 40).shadow(color: .black, radius: 6).probe("gradient")
                Circle().stroke(Color.red.opacity(0.5), lineWidth: 6).frame(width: 40, height: 40).shadow(color: .black, radius: 6).probe("clear")
                Circle().stroke(Color.red, lineWidth: 6).frame(width: 40, height: 40).shadow(color: .black.opacity(0.5), radius: 6).probe("faint")
                Circle().stroke(Color.red, lineWidth: 6).frame(width: 40, height: 40).shadow(color: .blue, radius: 6, x: 4, y: 4).probe("moved")
            }
            HStack(spacing: 40) {
                Circle().stroke(Color.red, lineWidth: 1).frame(width: 40, height: 40).shadow(color: .black, radius: 12).probe("sixth")
                Circle().stroke(Color.red, lineWidth: 3).frame(width: 40, height: 40).shadow(color: .black, radius: 12).probe("half")
                Circle().stroke(Color.red, lineWidth: 12).frame(width: 40, height: 40).shadow(color: .black, radius: 2).probe("twelve")
                Circle().stroke(Color.red, lineWidth: 16).frame(width: 40, height: 40).shadow(color: .black, radius: 2).probe("sixteen")
            }
        }
        .padding(30)
        .drawingGroup()
        .probe("group")
    }

    struct ShadowStrokeCanvas: View {
        let turn: Double
        let ellipse: Bool
        var body: some View {
            Canvas { context, size in
                context.translateBy(x: size.width / 2, y: size.height / 2)
                context.rotate(by: .degrees(turn))
                context.addFilter(.shadow(color: .black, radius: 6))
                let box = CGRect(x: -30, y: -15, width: 60, height: 30)
                if ellipse {
                    context.fill(Path(ellipseIn: box), with: .color(.red))
                } else {
                    context.stroke(Path(box), with: .color(.red), lineWidth: 6)
                }
            }
            .frame(width: 90, height: 70)
        }
    }

    /// A two-coloured 48 × 32 tile in a 70 × 56 cell with a grey outline where it lies before
    /// any effect (`effects/visual-effect`).
    struct VisualEffectCell<Tile: View>: View {
        let name: String
        let tile: (AnyView) -> Tile

        init(_ name: String, @ViewBuilder tile: @escaping (AnyView) -> Tile) {
            self.name = name
            self.tile = tile
        }

        var body: some View {
            tile(AnyView(HStack(spacing: 0) { Color.blue; Color.orange }.frame(width: 48, height: 32)))
                .probe(name)
                .background(Rectangle().stroke(Color.gray, lineWidth: 1))
                .frame(width: 70, height: 56)
        }
    }

    /// `visualEffect`: each effect a closure returns, applied to the picture and not the layout
    /// (the probes keep the tile's frame): moves, scales and turns about anchors, effects in
    /// both orders, a move by the proxy's size, colour effects, blur and a turn in space.
    public static let visualEffect = Fixture("effects/visual-effect", size: CGSize(width: 320, height: 264)) {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                VisualEffectCell("offset") { $0.visualEffect { content, _ in content.offset(x: 10, y: 6) } }
                VisualEffectCell("scale") { $0.visualEffect { content, _ in content.scaleEffect(0.5) } }
                VisualEffectCell("scaleAnchor") { $0.visualEffect { content, _ in content.scaleEffect(x: 1.25, y: 0.5, anchor: .topLeading) } }
                VisualEffectCell("rotate") { $0.visualEffect { content, _ in content.rotationEffect(.degrees(20)) } }
            }
            HStack(spacing: 8) {
                VisualEffectCell("rotateAnchor") { $0.visualEffect { content, _ in content.rotationEffect(.degrees(30), anchor: .bottomTrailing) } }
                VisualEffectCell("scaleThenOffset") { $0.visualEffect { content, _ in content.scaleEffect(0.5).offset(x: 12, y: 0) } }
                VisualEffectCell("offsetThenScale") { $0.visualEffect { content, _ in content.offset(x: 12, y: 0).scaleEffect(0.5) } }
                VisualEffectCell("proxy") { $0.visualEffect { content, proxy in content.offset(x: proxy.size.width / 4, y: -proxy.size.height / 4) } }
            }
            HStack(spacing: 8) {
                VisualEffectCell("opacity") { $0.visualEffect { content, _ in content.opacity(0.4) } }
                VisualEffectCell("brightness") { $0.visualEffect { content, _ in content.brightness(0.3) } }
                VisualEffectCell("contrast") { $0.visualEffect { content, _ in content.contrast(0.5) } }
                VisualEffectCell("saturation") { $0.visualEffect { content, _ in content.saturation(0.3) } }
            }
            HStack(spacing: 8) {
                VisualEffectCell("grayscale") { $0.visualEffect { content, _ in content.grayscale(0.8) } }
                VisualEffectCell("hue") { $0.visualEffect { content, _ in content.hueRotation(.degrees(90)) } }
                VisualEffectCell("blur") { $0.visualEffect { content, _ in content.blur(radius: 3) } }
                VisualEffectCell("turn") { $0.visualEffect { content, _ in content.rotation3DEffect(.degrees(50), axis: (x: 0, y: 1, z: 0)) } }
            }
        }
    }.rendersOffscreen()

    /// Shadows and masks of views inside a transformed or clipped ancestor (`effects/nested`):
    /// a shadow under a turn, a scale, a mirror and a move with an opacity outside it (and
    /// a compositing group between the two), inside a clip and a clip shape, and a mask under
    /// a turn and a scale. The shadows are offset sideways only: the harness's offscreen
    /// window draws a vertical offset upwards (`effects/shadow-offset`).
    public static let nested = Fixture("effects/nested", size: CGSize(width: 420, height: 240)) {
        VStack(spacing: 30) {
            HStack(spacing: 30) {
                Color.blue.frame(width: 50, height: 50).shadow(color: .black, radius: 6)
                    .rotationEffect(.degrees(30)).probe("turned")
                Color.blue.frame(width: 50, height: 50).shadow(color: .black, radius: 6, x: 6)
                    .scaleEffect(0.6).probe("scaled")
                Color.blue.frame(width: 50, height: 50).shadow(color: .black, radius: 6, x: 6)
                    .scaleEffect(x: -1, y: 1).probe("flipped")
                Color.blue.frame(width: 50, height: 50).shadow(color: .black, radius: 6, x: 6)
                    .offset(x: 8, y: -8).opacity(0.5).probe("faded")
                Color.blue.frame(width: 50, height: 50).shadow(color: .black, radius: 6, x: 6)
                    .compositingGroup().opacity(0.5).probe("fadedGroup")
            }
            .probe("row1")
            HStack(spacing: 44) {
                Color.blue.frame(width: 40, height: 40).shadow(color: .black, radius: 6, x: 6)
                    .frame(width: 50, height: 50).clipped().probe("clipped")
                Color.blue.frame(width: 40, height: 40).shadow(color: .black, radius: 6, x: 6)
                    .frame(width: 56, height: 56).clipShape(Circle()).probe("clipShape")
                LinearGradient(colors: [.red, .blue], startPoint: .leading, endPoint: .trailing)
                    .frame(width: 50, height: 50)
                    .mask(Circle().frame(width: 30, height: 30).offset(x: 10))
                    .rotationEffect(.degrees(45)).probe("maskTurned")
                LinearGradient(colors: [.red, .blue], startPoint: .leading, endPoint: .trailing)
                    .frame(width: 50, height: 50)
                    .mask(Rectangle().frame(width: 30, height: 50).offset(x: -10))
                    .scaleEffect(x: 0.5, y: 1, anchor: .leading).probe("maskScaled")
            }
            .probe("row2")
        }
    }

    public static let all: [Fixture] = [shadow, shadowProfile, shadowOffset, zIndex, hidden, brightness, saturation, colorMap, colorText, blur, blend, mask, compositing, corners, shadowGroup, visualEffect, nested, maskForms, shadowShapes, shadowStrokes, shadowRings, shadowRingStyles, maskEffects]
}
