// Phase 6: shadow (a shadow group in the display list), zIndex (paint order and hit testing),
// hidden (layout kept, nothing painted, hit tested or exposed), colour effects, blur and blend
// modes (filter and blend groups; the matrices against Apple's measured pixels).
import Testing
import SwiftUI
import SwiftUIWebHeadless

#if !os(WASI)
@MainActor private final class Counter { var taps = 0 }

@Suite @MainActor struct EffectsTests {
    private func render<V: View>(_ view: V, size: CGSize = CGSize(width: 200, height: 100)) -> [String] {
        let runtime = Runtime()
        runtime.mount(view)
        runtime.layout(in: size)
        return runtime.render(scale: 2).commands.map(\.description)
    }

    @Test func shadowWrapsTheContentInAShadowGroup() {
        let commands = render(Color.red.frame(width: 20, height: 10).shadow(color: .black, radius: 4, x: 2, y: 3))
        #expect(commands == ["beginShadow(#000000 r=4 dx=2 dy=3)", "fillRect(90, 45, 20, 10) #FF383C", "endGroup"])
        // The default colour is a third-opaque black; a clear colour paints no group.
        #expect(render(Color.red.frame(width: 20, height: 10).shadow(radius: 1)).first == "beginShadow(#000000@0.33 r=1 dx=0 dy=0)")
        #expect(render(Color.red.frame(width: 20, height: 10).shadow(color: .clear, radius: 1)) == ["fillRect(90, 45, 20, 10) #FF383C"])
        // Per element on a list.
        let list = render(VStack(spacing: 0) {
            Group { Color.red.frame(width: 20, height: 10); Color.red.frame(width: 20, height: 10) }.shadow(color: .black, radius: 2)
        })
        #expect(list.filter { $0.hasPrefix("beginShadow") }.count == 2)
    }

    /// An opacity outside a shadow fades the view and its shadow each on their own, so the
    /// shadow shows through the view: the faded view casts the shadow. A compositing group
    /// between the two is faded whole (measured, `effects/nested` `faded`, `fadedGroup`).
    @Test func anOpacityOutsideAShadowFadesTheViewUnderIt() {
        let box = Color.red.frame(width: 20, height: 10)
        let fill = "fillRect(90, 45, 20, 10) #FF383C"
        #expect(render(box.shadow(color: .black, radius: 4, x: 2).opacity(0.5))
                == ["beginShadow(#000000 r=4 dx=2 dy=0)", "beginGroup(opacity: 0.5)", fill, "endGroup", "endGroup"])
        #expect(render(box.opacity(0.5).shadow(color: .black, radius: 4, x: 2))
                == ["beginShadow(#000000 r=4 dx=2 dy=0)", "beginGroup(opacity: 0.5)", fill, "endGroup", "endGroup"])
        let grouped = render(box.shadow(color: .black, radius: 4, x: 2).compositingGroup().opacity(0.5))
        #expect(grouped.first == "beginGroup(opacity: 0.5)" && grouped.dropFirst().first == "beginShadow(#000000 r=4 dx=2 dy=0)", "\(grouped)")
        // A filter between the two keeps the order written.
        let blurred = render(box.shadow(color: .black, radius: 4).blur(radius: 2).opacity(0.5))
        #expect(blurred.first == "beginGroup(opacity: 0.5)", "\(blurred)")
    }

    /// A shadow or a blur outside a clip works on the clipped view: the clip is inside the
    /// effect's group, not around it (measured, `paint/clipping-forms`). An opacity alone
    /// stays on each element, inside the clip.
    @Test func aShadowOutsideAClipIsTheClippedViews() {
        let box = Color.red.frame(width: 20, height: 10)
        let shadowed = render(box.clipShape(Circle()).shadow(color: .black, radius: 4, x: 2))
        #expect(shadowed.first == "beginShadow(#000000 r=4 dx=2 dy=0)" && shadowed.dropFirst().first == "save" && shadowed.last == "endGroup", "\(shadowed)")
        let blurred = render(box.clipped().blur(radius: 2))
        #expect(blurred.first?.hasPrefix("beginFilter(") == true && blurred.dropFirst().first == "save", "\(blurred)")
        let faded = render(box.clipped().opacity(0.5))
        #expect(faded.first == "save" && faded.contains("beginGroup(opacity: 0.5)"), "\(faded)")
    }

    /// A shadow outside a mask is the masked view's: the mask is inside the shadow's group
    /// (measured, `effects/mask-forms`).
    @Test func aShadowOutsideAMaskIsTheMaskedViews() {
        let shadowed = render(Color.red.frame(width: 20, height: 10).mask { Circle() }.shadow(color: .black, radius: 4, x: 2))
        #expect(shadowed.first == "beginShadow(#000000 r=4 dx=2 dy=0)" && shadowed.dropFirst().first?.hasPrefix("beginMask") == true, "\(shadowed)")
        #expect(shadowed.filter { $0.hasPrefix("beginShadow") }.count == 1, "\(shadowed)")
    }

    /// SwiftUI's own renderer, which draws a canvas and the inside of a `drawingGroup`, blurs
    /// the shadow of a filled rectangle, rounded rectangle or circle and of a circle's solid
    /// stroke half as wide as any other drawing's (measured, `canvas/shadow`,
    /// `effects/shadow-group`). The display list's radius is the layers' one.
    @Test func theRendererNarrowsSimpleShapesShadows() {
        func radii<V: View>(_ view: V) -> [String] {
            render(view).filter { $0.hasPrefix("beginShadow") }.map { String($0.split(separator: " ")[1]) }
        }
        func canvas(_ draw: @escaping (inout GraphicsContext) -> Void) -> some View {
            Canvas { context, _ in
                context.addFilter(.shadow(color: .black, radius: 6))
                draw(&context)
            }
        }
        let box = CGRect(x: 10, y: 10, width: 60, height: 40)
        let square = CGRect(x: 10, y: 10, width: 40, height: 40)
        #expect(radii(canvas { $0.fill(Path(box), with: .color(.red)) }) == ["r=3"])
        #expect(radii(canvas { $0.fill(Path(roundedRect: box, cornerRadius: 8), with: .color(.red)) }) == ["r=3"])
        #expect(radii(canvas { $0.fill(Path(roundedRect: box, cornerRadius: 20, style: .circular), with: .color(.red)) }) == ["r=3"])   // a capsule
        #expect(radii(canvas { $0.fill(Path(ellipseIn: square), with: .color(.red)) }) == ["r=3"])
        #expect(radii(canvas { $0.fill(Path(box), with: .linearGradient(Gradient(colors: [.red, .blue]), startPoint: .zero, endPoint: CGPoint(x: 60, y: 0))) }) == ["r=3"])
        #expect(radii(canvas { $0.stroke(Path(ellipseIn: square), with: .color(.red), lineWidth: 4) }) == ["r=3"])
        // Everything else keeps the whole radius: an ellipse, an outline with a slanted side, two
        // rectangles in one path, the stroke of a rectangle, a dashed ring.
        #expect(radii(canvas { $0.fill(Path(ellipseIn: box), with: .color(.red)) }) == ["r=6"])
        #expect(radii(canvas { context in
            var path = Path()
            path.move(to: CGPoint(x: 10, y: 10)); path.addLine(to: CGPoint(x: 70, y: 10)); path.addLine(to: CGPoint(x: 70, y: 50)); path.addLine(to: CGPoint(x: 20, y: 50))
            path.closeSubpath()
            context.fill(path, with: .color(.red))
        }) == ["r=6"])
        #expect(radii(canvas { context in
            var path = Path()
            path.addRect(box); path.addRect(box.offsetBy(dx: 80, dy: 0))
            context.fill(path, with: .color(.red))
        }) == ["r=6"])
        #expect(radii(canvas { $0.stroke(Path(box), with: .color(.red), lineWidth: 4) }) == ["r=6"])
        #expect(radii(canvas { $0.stroke(Path(ellipseIn: square), with: .color(.red), style: StrokeStyle(lineWidth: 4, dash: [6, 3])) }) == ["r=6"])

        // Views: the layers draw a shadow at its radius; inside a drawing group the renderer does.
        func shadowed<V: View>(_ view: V) -> some View { view.frame(width: 40, height: 40).shadow(color: .black, radius: 6) }
        #expect(radii(shadowed(Color.red)) == ["r=6"])
        #expect(radii(shadowed(Color.red).padding(20).drawingGroup()) == ["r=3"])
        #expect(radii(shadowed(Circle().fill(.red)).padding(20).drawingGroup()) == ["r=3"])
        #expect(radii(shadowed(RoundedRectangle(cornerRadius: 8).fill(.red)).padding(20).drawingGroup()) == ["r=3"])
        #expect(radii(shadowed(Rectangle().stroke(.red, lineWidth: 4)).padding(20).drawingGroup()) == ["r=6"])
        #expect(radii(shadowed(Ellipse().fill(.red).frame(width: 40, height: 20)).padding(20).drawingGroup()) == ["r=6"])
        #expect(radii(shadowed(Color.red.compositingGroup()).padding(20).drawingGroup()) == ["r=6"])
        // A shadow on the group itself, and one in a compositing group, are the layers'.
        #expect(radii(shadowed(Color.red.drawingGroup())) == ["r=6"])
        #expect(radii(shadowed(Color.red).padding(20).compositingGroup()) == ["r=6"])
    }

    /// A drawing group is an image of the view's bounds: what the content draws outside them
    /// is cut off (measured: a shadow inside a group with no room around it does not show).
    @Test func aDrawingGroupCutsItsContentOffAtItsBounds() {
        let grouped = render(Color.red.frame(width: 20, height: 10).shadow(color: .black, radius: 4).drawingGroup())
        #expect(grouped == ["save", "clipRect(90, 45, 20, 10)", "beginShadow(#000000 r=2 dx=0 dy=0)", "fillRect(90, 45, 20, 10) #FF383C", "endGroup", "restore"], "\(grouped)")
        let composited = render(Color.red.frame(width: 20, height: 10).shadow(color: .black, radius: 4).compositingGroup())
        #expect(!composited.contains { $0.hasPrefix("clipRect") })
        #expect(render(EmptyView().drawingGroup()).isEmpty)
    }

    @Test func pathsKnowWhenTheyAreARoundedRectangle() {
        let box = CGRect(x: 0, y: 0, width: 60, height: 40)
        #expect(Path(box).isRoundedRectangle && !Path(box).isCircle)
        #expect(Path(roundedRect: box, cornerRadius: 8).isRoundedRectangle && Path(roundedRect: box, cornerRadius: 8, style: .circular).isRoundedRectangle)
        #expect(Path(roundedRect: box, cornerRadii: RectangleCornerRadii(topLeading: 12)).isRoundedRectangle)
        #expect(Path(roundedRect: box, cornerRadius: 20).isRoundedRectangle)
        let circle = Path(ellipseIn: CGRect(x: 0, y: 0, width: 40, height: 40))
        #expect(circle.isCircle && circle.isRoundedRectangle)
        #expect(!Path(ellipseIn: box).isCircle && !Path(ellipseIn: box).isRoundedRectangle)
        #expect(Path(box).offsetBy(dx: 5, dy: 5).isRoundedRectangle)
        #expect(!circle.trimmedPath(from: 0, to: 0.75).isRoundedRectangle)
        var two = Path(box); two.addRect(box.offsetBy(dx: 80, dy: 0))
        #expect(!two.isRoundedRectangle && !Path().isRoundedRectangle)
        var open = Path(); open.move(to: .zero); open.addLine(to: CGPoint(x: 10, y: 0)); open.addLine(to: CGPoint(x: 10, y: 10)); open.addLine(to: CGPoint(x: 0, y: 10))
        #expect(!open.isRoundedRectangle)
    }

    @Test func shadowEncodesAndDecodes() {
        var list = DisplayList()
        list.append(.beginShadow(RGBA(r: 0, g: 0, b: 0, a: 0.5), radius: 3, offset: CGSize(width: 1, height: -2)))
        list.append(.endGroup)
        let encoded = DisplayListEncoder.encode(list, font: DisplayListEncoder.cssFont)
        #expect(DisplayListDecoder.decode(encoded) == ["beginShadow rgba(0,0,0,0.5) r3.0 1.0,-2.0", "endGroup"])
    }

    @Test func linearColorSpaceConvertsToSRGB() {
        let environment = EnvironmentValues()
        #expect(Color(.sRGBLinear, white: 0, opacity: 0.33).resolve(in: environment) == RGBA(red: 0, green: 0, blue: 0, alpha: 0.33))
        let mid = Color(.sRGBLinear, white: 0.5).resolve(in: environment)
        #expect(abs(mid.red - 0.7354) < 0.001)
        #expect(Color(.sRGB, red: 0.2, green: 0.4, blue: 0.6).resolve(in: environment) == RGBA(red: 0.2, green: 0.4, blue: 0.6, alpha: 1))
    }

    /// `color/spaces`: Display P3 components convert to sRGB and are cut to its gamut.
    @Test func displayP3ConvertsToSRGB() {
        let environment = EnvironmentValues()
        let mid = Color(.displayP3, red: 0.3, green: 0.6, blue: 0.8).resolve(in: environment) as RGBA
        #expect(abs(mid.red - 0.1434) < 0.0005 && abs(mid.green - 0.6087) < 0.0005 && abs(mid.blue - 0.8190) < 0.0005, "\(mid)")
        #expect(Color(.displayP3, red: 1, green: 0, blue: 0).resolve(in: environment) == RGBA(red: 1, green: 0, blue: 0, alpha: 1))
        #expect(Color(.displayP3, red: 0, green: 1, blue: 0, opacity: 0.5).resolve(in: environment) == RGBA(red: 0, green: 1, blue: 0, alpha: 0.5))
        let gray = Color(.displayP3, white: 0.5).resolve(in: environment) as RGBA
        // SwiftUI's matrix has four decimals: a P3 gray of 0.5 is 0.5000, 0.5000, 0.4999 (128, 127, 127 painted).
        #expect(abs(gray.red - 0.5) < 0.001 && abs(gray.green - 0.5) < 0.001 && abs(gray.blue - 0.5) < 0.001)
        #expect(gray.green < 0.5 && gray.blue < gray.green && gray.red > 0.5)
        // A resolved value keeps the extended components.
        let red = Color.Resolved(colorSpace: .displayP3, red: 1, green: 0, blue: 0)
        #expect(abs(red.red - 1.0931) < 0.0005 && abs(red.green + 0.2266) < 0.0005 && abs(red.blue + 0.1504) < 0.0005, "\(red)")
        #expect(abs(red.linearRed - 1.2249) < 0.0005 && abs(red.linearGreen + 0.0420) < 0.0005)
        // The canvas shading's own colour-space form reads P3 components as linear ones (measured).
        guard case .color(let shading) = GraphicsContext.Shading.color(.displayP3, red: 0.8, green: 0.5, blue: 0.2).kind else { Issue.record("not a colour"); return }
        #expect(shading == Color(.sRGBLinear, red: 0.8, green: 0.5, blue: 0.2))
    }

    /// #1132: `resolve(in:)` keeps a wide colour's extended sRGB components, as the resolved
    /// colour's own colour-space initializer gives them; painting still cuts them to 0...1.
    @Test func wideColorsResolveToExtendedComponents() {
        let environment = EnvironmentValues()
        func close(_ a: Color.Resolved, _ b: Color.Resolved) -> Bool {
            abs(a.red - b.red) < 1e-5 && abs(a.green - b.green) < 1e-5 && abs(a.blue - b.blue) < 1e-5 && abs(a.opacity - b.opacity) < 1e-5
        }
        let p3: Color.Resolved = Color(.displayP3, red: 1, green: 0, blue: 0).resolve(in: environment)
        #expect(close(p3, Color.Resolved(colorSpace: .displayP3, red: 1, green: 0, blue: 0)), "\(p3.red) \(p3.green) \(p3.blue)")
        #expect(p3.red > 1 && p3.green < 0 && p3.blue < 0)
        let linear: Color.Resolved = Color(.sRGBLinear, red: 1.2, green: -0.1, blue: 0.5).resolve(in: environment)
        #expect(close(linear, Color.Resolved(colorSpace: .sRGBLinear, red: 1.2, green: -0.1, blue: 0.5)), "\(linear.red) \(linear.green) \(linear.blue)")
        // Opacity applies on top, as for any colour.
        let faded: Color.Resolved = Color(.displayP3, red: 0, green: 1, blue: 0).opacity(0.5).resolve(in: environment)
        #expect(close(faded, Color.Resolved(colorSpace: .displayP3, red: 0, green: 1, blue: 0, opacity: 0.5)))
        // An in-gamut colour resolves as before.
        let inside: Color.Resolved = Color(.sRGBLinear, white: 0.5).resolve(in: environment)
        #expect(abs(inside.red - 0.7354) < 0.001 && inside.red == inside.blue)
        // What paints is cut to sRGB's gamut: P3 red paints as sRGB red, a negative channel as 0.
        #expect(Color(.displayP3, red: 1, green: 0, blue: 0).resolve(in: environment) == RGBA(red: 1, green: 0, blue: 0, alpha: 1))
        let painted = Color(.sRGBLinear, red: 1.2, green: -0.1, blue: 0.5).resolve(in: environment) as RGBA
        #expect(painted.red == 1 && painted.green == 0 && abs(painted.blue - 0.7354) < 0.001)
    }

    /// A colour set's colour space as AppKit reads it (Docs/elements/Image.md).
    @Test func colourSetsConvertTheirColourSpace() {
        func bytes(_ space: String, _ r: Double, _ g: Double, _ b: Double) -> [Int] {
            let c = ColorVariant(colorSpace: space, red: r, green: g, blue: b).rgba
            return [Int((c.red * 255).rounded()), Int((c.green * 255).rounded()), Int((c.blue * 255).rounded())]
        }
        #expect(bytes("display-p3", 0.3, 0.6, 0.8) == [37, 155, 209])
        #expect(bytes("display-p3", 1, 0, 0) == [255, 0, 0])
        #expect(bytes("extended-linear-srgb", 0.3, 0.6, 0.8) == [149, 203, 231])
        #expect(bytes("srgb", 0.3, 0.6, 0.8) == [77, 153, 204])
        #expect(bytes("extended-srgb", 1.2, -0.1, 0.5) == [255, 0, 128])
        #expect(bytes("gray-gamma-22", 0.4, 0.4, 0.4) == [102, 102, 102])
        let catalog = AssetCatalog(colors: ["Lagoon": [ColorVariant(colorSpace: "display-p3", red: 0.3, green: 0.6, blue: 0.8)]])
        #expect(catalog.color(named: "Lagoon", scheme: .light).map { Int(($0.red * 255).rounded()) } == 37)
        #expect(catalog.color(named: "Missing", scheme: .light) == nil)
    }

    @Test func zIndexOrdersSiblingsAndHitTesting() {
        let commands = render(ZStack {
            Color.red.frame(width: 40, height: 40).zIndex(1)
            Color.blue.frame(width: 40, height: 40)
            Color.green.frame(width: 40, height: 40).zIndex(-1)
        })
        #expect(commands == ["fillRect(80, 30, 40, 40) #34C759", "fillRect(80, 30, 40, 40) #0088FF", "fillRect(80, 30, 40, 40) #FF383C"])
        // Equal values keep declaration order; the value survives other modifiers.
        let ties = render(ZStack {
            Color.red.frame(width: 40, height: 40).zIndex(1).opacity(1)
            Color.blue.frame(width: 40, height: 40).zIndex(1)
        })
        #expect(ties == ["fillRect(80, 30, 40, 40) #FF383C", "fillRect(80, 30, 40, 40) #0088FF"])
        // The front-most view takes the tap.
        let counter = Counter()
        let renderer = HeadlessRenderer(size: CGSize(width: 200, height: 100))
        renderer.mount(ZStack {
            Color.red.frame(width: 100, height: 100).onTapGesture { counter.taps += 10 }.zIndex(1)
            Color.blue.frame(width: 100, height: 100).onTapGesture { counter.taps += 1 }
        })
        renderer.renderFrame()
        renderer.runtime.pointerDown(at: CGPoint(x: 100, y: 50))
        renderer.runtime.pointerUp(at: CGPoint(x: 100, y: 50))
        #expect(counter.taps == 10)
    }

    /// Apple's rasteriser on (204, 102, 51) (`effects/brightness`, `effects/saturation`,
    /// `effects/color-map`, 2026-09-04).
    @Test func colorMatricesMatchTheMeasuredPixels() {
        let orange = RGBA(r: 204, g: 102, b: 51)
        // Within one 8-bit step of the golden (Apple rounds exact halves down).
        func matches(_ matrix: ColorMatrix, _ expected: [Int], _ color: RGBA = orange) -> Bool {
            let out = matrix.apply(color)
            let bytes = [out.red, out.green, out.blue, out.alpha].map { Int(($0 * 255).rounded()) }
            return zip(bytes, expected).allSatisfy { abs($0 - $1) <= 1 }
        }
        #expect(matches(.brightness(0.2), [255, 153, 102, 255]))
        #expect(matches(.brightness(-0.3), [127, 25, 0, 255]))
        #expect(matches(.contrast(0.5), [166, 115, 89, 255]))
        #expect(matches(.contrast(1.5), [242, 89, 13, 255]))
        #expect(matches(.contrast(2), [255, 76, 0, 255]))
        #expect(matches(.saturation(0), [120, 120, 120, 255]))
        #expect(matches(.saturation(0.5), [162, 111, 85, 255]))
        #expect(matches(.saturation(2), [255, 84, 0, 255]))
        #expect(matches(.hueRotation(.degrees(90)), [51, 149, 36, 255]))
        #expect(matches(.hueRotation(.degrees(200)), [65, 127, 213, 255]))
        #expect(matches(.invert, [51, 153, 204, 255]))
        #expect(matches(.multiply(RGBA(red: 0, green: 0.5, blue: 1)), [0, 51, 51, 255]))
        #expect(matches(.multiply(RGBA(red: 1, green: 1, blue: 1, alpha: 0.5)), [204, 102, 51, 128]))
        #expect(matches(.luminanceToAlpha, [0, 0, 0, 120]))
        // luminanceToAlpha replaces the content's alpha rather than scaling it.
        #expect(matches(.luminanceToAlpha, [0, 0, 0, 120], orange.multiplyingAlpha(by: 0.5)))
        // Premultiplied pixels: un-premultiplied, transformed, premultiplied again.
        var pixels: [UInt8] = [102, 51, 26, 128, 204, 102, 51, 255]
        pixels.withUnsafeMutableBufferPointer { ColorMatrix.invert.apply(toPremultiplied: $0) }
        #expect(pixels == [26, 77, 102, 128, 51, 153, 204, 255])
    }

    @Test func colorEffectsWrapTheContentInFilterGroups() {
        let box = Color.red.frame(width: 20, height: 10)
        #expect(render(box.colorInvert()) == ["beginFilter(colorMatrix(-1 0 0 0 1 0 -1 0 0 1 0 0 -1 0 1 0 0 0 1 0)(90, 45, 20, 10))", "fillRect(90, 45, 20, 10) #FF383C", "endGroup"])
        #expect(render(box.brightness(0.25)).first == "beginFilter(colorMatrix(1 0 0 0 0.25 0 1 0 0 0.25 0 0 1 0 0.25 0 0 0 1 0)(90, 45, 20, 10))")
        // grayscale is the complementary saturation; identity matrices paint no group.
        #expect(render(box.grayscale(0.5)) == render(box.saturation(0.5)))
        #expect(render(box.saturation(1)) == ["fillRect(90, 45, 20, 10) #FF383C"])
        #expect(render(box.brightness(0)) == ["fillRect(90, 45, 20, 10) #FF383C"])
        // Chained effects nest, innermost first.
        let chain = render(box.saturation(0).brightness(0.2))
        #expect(chain.count == 5 && chain[0].hasPrefix("beginFilter(colorMatrix(1 0 0 0 0.2") && chain[1].hasPrefix("beginFilter(colorMatrix(0.2126"))
        // Blur: a soft blur paints outside the frame, an opaque one keeps its edges; zero is plain.
        #expect(render(box.blur(radius: 3)) == ["beginFilter(blur(3)(90, 45, 20, 10))", "fillRect(90, 45, 20, 10) #FF383C", "endGroup"])
        #expect(render(box.blur(radius: 3, opaque: true)).first == "beginFilter(blur(3 opaque)(90, 45, 20, 10))")
        #expect(render(box.blur(radius: 0)) == ["fillRect(90, 45, 20, 10) #FF383C"])
        // Blend modes; normal paints plainly.
        #expect(render(box.blendMode(.multiply)) == ["beginBlend(multiply(90, 45, 20, 10))", "fillRect(90, 45, 20, 10) #FF383C", "endGroup"])
        #expect(render(box.blendMode(.normal)) == ["fillRect(90, 45, 20, 10) #FF383C"])
        // Layout is untouched.
        let runtime = Runtime()
        runtime.mount(HStack(spacing: 0) { box.blur(radius: 10); box.colorInvert(); box.blendMode(.screen) })
        runtime.layout(in: CGSize(width: 200, height: 100))
        #expect(runtime.render(scale: 2).commands.filter { $0.description.hasPrefix("fillRect") }.map(\.description) == ["fillRect(70, 45, 20, 10) #FF383C", "fillRect(90, 45, 20, 10) #FF383C", "fillRect(110, 45, 20, 10) #FF383C"])
    }

    @Test func filterAndBlendGroupsEncodeAndDecode() {
        var list = DisplayList()
        list.append(.beginFilter(.blur(radius: 2.5, opaque: true), bounds: CGRect(x: 1, y: 2, width: 3, height: 4)))
        list.append(.endGroup)
        list.append(.beginFilter(.colorMatrix(.invert), bounds: CGRect(x: 0, y: 0, width: 10, height: 10)))
        list.append(.endGroup)
        list.append(.beginBlend(.plusLighter, bounds: CGRect(x: 5, y: 6, width: 7, height: 8)))
        list.append(.endGroup)
        let decoded = DisplayListDecoder.decode(DisplayListEncoder.encode(list, font: DisplayListEncoder.cssFont))
        #expect(decoded[0] == "beginFilter 1.0,2.0,3.0,4.0 blur 2.5 opaque")
        #expect(decoded[2] == "beginFilter 0.0,0.0,10.0,10.0 matrix [-1.0, 0.0, 0.0, 0.0, 1.0, 0.0, -1.0, 0.0, 0.0, 1.0, 0.0, 0.0, -1.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0]")
        #expect(decoded[4] == "beginBlend 20 5.0,6.0,7.0,8.0")
        // The view modes keep their positions; a canvas context's Porter-Duff operators follow.
        #expect(BlendMode.allCases.map(\._index) == Array(0..<27) && BlendMode.plusLighter._index == 20)
    }

    @Test func gaussianBlurSpreadsSoftEdgesAndKeepsOpaqueOnes() {
        // A 12 × 12 bitmap with an opaque black band in columns 4…7; the middle row has full
        // vertical support, so it reads as a one-dimensional profile.
        let width = 12, height = 12
        var soft = [UInt8](repeating: 0, count: width * height * 4)
        for y in 0..<height { for x in 4..<8 { soft[(y * width + x) * 4 + 3] = 255 } }
        var opaque = soft
        soft.withUnsafeMutableBufferPointer { PixelFilters.gaussianBlur($0, width: width, height: height, sigma: 1, keepAlpha: false) }
        opaque.withUnsafeMutableBufferPointer { PixelFilters.gaussianBlur($0, width: width, height: height, sigma: 1, keepAlpha: true) }
        let row = 6 * width
        let softAlpha = (0..<width).map { Int(soft[(row + $0) * 4 + 3]) }
        // Coverage falls across the edge symmetrically and is gone beyond three sigma.
        #expect(softAlpha[0] == 0 && softAlpha[11] == 0)
        #expect(softAlpha[3] > 30 && softAlpha[3] < 128 && softAlpha[4] > 128 && softAlpha[5] > softAlpha[4])
        #expect(abs(softAlpha[3] - (255 - softAlpha[4])) <= 2)
        #expect(softAlpha == softAlpha.reversed())
        #expect((0..<width).map { Int(opaque[(row + $0) * 4 + 3]) } == (0..<width).map { $0 >= 4 && $0 < 8 ? 255 : 0 })
        // An opaque blur of a uniform colour keeps it uniform right to the edge.
        var colour = [UInt8](repeating: 0, count: width * height * 4)
        for y in 0..<height { for x in 4..<8 { let o = (y * width + x) * 4; colour[o] = 200; colour[o + 1] = 100; colour[o + 3] = 255 } }
        colour.withUnsafeMutableBufferPointer { PixelFilters.gaussianBlur($0, width: width, height: height, sigma: 2, keepAlpha: true) }
        #expect((4..<8).allSatisfy { colour[(row + $0) * 4] == 200 && colour[(row + $0) * 4 + 1] == 100 && colour[(row + $0) * 4 + 3] == 255 })
        #expect(PixelFilters.gaussianKernel(sigma: 0) == [1])
        #expect(PixelFilters.gaussianKernel(sigma: 2).count == 13)
    }

    @Test func effectsApplyPerElementUnlessAGroupComposites() {
        let pair = ZStack {
            Color.red.frame(width: 40, height: 40).frame(width: 60, alignment: .leading)
            Color.blue.frame(width: 40, height: 40).frame(width: 60, alignment: .trailing)
        }
        // Opacity, shadow, filters and blend modes wrap every element in its own group.
        let opacity = render(pair.opacity(0.5))
        #expect(opacity == ["beginGroup(opacity: 0.5)", "fillRect(70, 30, 40, 40) #FF383C", "endGroup",
                            "beginGroup(opacity: 0.5)", "fillRect(90, 30, 40, 40) #0088FF", "endGroup"])
        #expect(render(pair.shadow(color: .black, radius: 2)).filter { $0.hasPrefix("beginShadow") }.count == 2)
        let inverted = render(pair.colorInvert())
        #expect(inverted.filter { $0.hasPrefix("beginFilter") }.count == 2)
        // Each element's group takes that element's own frame.
        #expect(inverted[0].hasSuffix("(70, 30, 40, 40))") && inverted[3].hasSuffix("(90, 30, 40, 40))"))
        #expect(render(pair.blendMode(.multiply)).filter { $0.hasPrefix("beginBlend") }.count == 2)
        // Nested effects nest per element, outermost first.
        let nested = render(pair.opacity(0.5).colorInvert())
        #expect(nested.prefix(2).map { String($0.prefix(11)) } == ["beginFilter", "beginGroup("])
        // A compositing group (and drawingGroup) collects them into one group over the whole frame.
        let grouped = render(pair.compositingGroup().opacity(0.5))
        #expect(grouped == ["beginGroup(opacity: 0.5)", "fillRect(70, 30, 40, 40) #FF383C", "fillRect(90, 30, 40, 40) #0088FF", "endGroup"])
        // A drawing group also cuts its content off at its bounds.
        let drawn = render(pair.drawingGroup().shadow(color: .black, radius: 2))
        #expect(drawn == ["beginShadow(#000000 r=2 dx=0 dy=0)", "save", "clipRect(70, 30, 60, 40)", "fillRect(70, 30, 40, 40) #FF383C", "fillRect(90, 30, 40, 40) #0088FF", "restore", "endGroup"], "\(drawn)")
        // Without pending effects the group is transparent; a text's background gets its own shadow.
        #expect(render(pair.compositingGroup()) == ["fillRect(70, 30, 40, 40) #FF383C", "fillRect(90, 30, 40, 40) #0088FF"])
        let label = render(Color.red.frame(width: 20, height: 10).padding(5).background(Color.white).shadow(color: .black, radius: 1))
        #expect(label.filter { $0.hasPrefix("beginShadow") }.count == 2)
    }

    @Test func maskShowsTheContentThroughTheMaskAlpha() {
        let commands = render(Color.red.frame(width: 40, height: 20).mask { Color.black.frame(width: 20, height: 20) })
        #expect(commands == ["beginMask(80, 40, 40, 20)", "fillRect(90, 40, 20, 20) #000000", "beginMasked", "fillRect(80, 40, 40, 20) #FF383C", "endGroup"])
        // Alignment places the mask like an overlay; the mask ignores the distributed effects,
        // the content keeps them.
        let aligned = render(Color.red.frame(width: 40, height: 20).mask(alignment: .topLeading) { Color.black.frame(width: 20, height: 10) }.opacity(0.5))
        #expect(aligned == ["beginMask(80, 40, 40, 20)", "fillRect(80, 40, 20, 10) #000000", "beginMasked",
                            "beginGroup(opacity: 0.5)", "fillRect(80, 40, 40, 20) #FF383C", "endGroup", "endGroup"])
        // The deprecated spelling, and layout untouched.
        #expect(render(Color.red.frame(width: 40, height: 20).mask(Circle())).first == "beginMask(80, 40, 40, 20)")
        var list = DisplayList()
        list.append(.beginMask(bounds: CGRect(x: 1, y: 2, width: 3, height: 4)))
        list.append(.beginMasked)
        list.append(.endGroup)
        #expect(DisplayListDecoder.decode(DisplayListEncoder.encode(list, font: DisplayListEncoder.cssFont)) == ["beginMask 1.0,2.0,3.0,4.0", "beginMasked", "endGroup"])
    }

    @Observable final class EffectModel {
        var saturation = 1.0
        var blur: CGFloat = 0
        var radius: CGFloat = 0
        var invert = false
    }

    struct Effected: View {
        let model: EffectModel
        var body: some View {
            HStack(spacing: 10) {
                Color.blue.frame(width: 20, height: 20).saturation(model.saturation)
                Color.blue.frame(width: 20, height: 20).blur(radius: model.blur)
                Color.blue.frame(width: 20, height: 20).shadow(color: .black, radius: model.radius, x: 2, y: 2)
                Group { if model.invert { Color.blue.frame(width: 20, height: 20).colorInvert() } else { Color.blue.frame(width: 20, height: 20).saturation(0.5) } }
            }
        }
    }

    /// Effect values tween under `withAnimation` (sw-effects, `effects/corners` steps): the
    /// colour effect's amount, the blur radius and the shadow's radius interpolate per frame.
    @Test func effectValuesAnimate() {
        let model = EffectModel()
        let r = Runtime()
        r.mount(Effected(model: model))
        r.layout(in: CGSize(width: 200, height: 100))
        func groups() -> [String] { r.render(scale: 2).commands.map(\.description).filter { $0.hasPrefix("beginFilter") || $0.hasPrefix("beginShadow") } }
        #expect(groups().count == 2)   // the offset shadow and the half saturation
        withAnimation(.linear(duration: 1)) { model.saturation = 0; model.blur = 4; model.radius = 8 }
        r.layout(in: CGSize(width: 200, height: 100))
        #expect(r.isAnimating)
        r.advanceAnimations(elapsed: 0.5)
        r.layout(in: CGSize(width: 200, height: 100))
        let half = groups()
        // Half way: saturation 0.5 (the same matrix as the fourth square's), blur 2, shadow 4.
        #expect(half.count == 4, "\(half)")
        #expect(half.first { $0.contains("blur") }?.contains("blur(2") == true, "\(half)")
        #expect(half.first { $0.hasPrefix("beginShadow") }?.contains("r=4") == true || half.first { $0.hasPrefix("beginShadow") }?.contains("radius: 4") == true || half.first { $0.hasPrefix("beginShadow") }?.contains(" 4") == true, "\(half)")
        #expect(half[0].prefix(60) == half[3].prefix(60), "\(half)")
        r.advanceAnimations(elapsed: 0.5)
        r.layout(in: CGSize(width: 200, height: 100))
        #expect(!r.isAnimating && groups().first { $0.contains("blur") }?.contains("blur(4") == true)
        // A change of kind snaps.
        withAnimation(.linear(duration: 1)) { model.invert = true }
        r.layout(in: CGSize(width: 200, height: 100))
        #expect(groups().count == 4)
    }

    /// Effects cover what a view paints outside its frame: the filter box of a 20 pt stroke on
    /// a 40 pt frame is the stroke's 60 pt extent (`effects/corners` `overflowSaturation`).
    @Test func effectsCoverContentPaintedOutsideTheFrame() {
        let commands = render(Rectangle().stroke(Color.red, lineWidth: 20).frame(width: 40, height: 40).saturation(0), size: CGSize(width: 100, height: 100))
        #expect(commands.first?.hasPrefix("beginFilter") == true && commands.first?.contains("(20, 20, 60, 60)") == true, "\(commands)")
        let blurred = render(Rectangle().stroke(Color.red, lineWidth: 20).frame(width: 40, height: 40).blur(radius: 2), size: CGSize(width: 100, height: 100))
        #expect(blurred.first?.contains("(20, 20, 60, 60)") == true, "\(blurred)")
    }

    @Test func hiddenKeepsLayoutAndDrawsNothing() {
        let commands = render(VStack(spacing: 0) {
            Color.red.frame(width: 20, height: 10)
            Color.blue.frame(width: 20, height: 10).hidden()
            Color.green.frame(width: 20, height: 10)
        })
        #expect(commands == ["fillRect(90, 35, 20, 10) #FF383C", "fillRect(90, 55, 20, 10) #34C759"])
        // Not hit tested, absent from semantics.
        let counter = Counter()
        let renderer = HeadlessRenderer(size: CGSize(width: 200, height: 100))
        renderer.mount(ZStack {
            Color.blue.frame(width: 100, height: 100).onTapGesture { counter.taps += 1 }
            Button("Ghost") { counter.taps += 100 }.hidden()
        })
        renderer.renderFrame()
        #expect(!renderer.runtime.semanticsTree().contains { $0.label == "Ghost" })
        renderer.runtime.pointerDown(at: CGPoint(x: 100, y: 50))
        renderer.runtime.pointerUp(at: CGPoint(x: 100, y: 50))
        #expect(counter.taps == 1)
    }
    /// A rectangle filled in a turned canvas context is still one simple shape to its shadow:
    /// the renderer blurs it half as wide (`effects/shadow-shapes`).
    @Test func aTurnedCanvasRectangleKeepsTheNarrowShadow() {
        func shadows(turn: Double) -> [String] {
            render(Canvas { context, size in
                context.translateBy(x: 50, y: 50)
                context.rotate(by: .degrees(turn))
                context.addFilter(.shadow(color: .black, radius: 6))
                context.fill(Path(CGRect(x: -30, y: -15, width: 60, height: 30)), with: .color(.red))
            }.frame(width: 100, height: 100)).filter { $0.hasPrefix("beginShadow") }
        }
        #expect(shadows(turn: 0) == shadows(turn: 30))
        #expect(shadows(turn: 30).count == 1 && shadows(turn: 30)[0].contains("r=3"))
    }
    /// A stroke under a scale that differs by axis is the stroke's outline, transformed and
    /// filled, and a radial gradient there is an ellipse (`canvas/stroke-forms`).
    @Test func aCanvasStrokeScalesWithItsAxes() {
        func commands(x: CGFloat) -> [String] {
            render(Canvas { context, size in
                context.scaleBy(x: x, y: 2)
                context.stroke(Path(CGRect(x: 4, y: 4, width: 10, height: 10)), with: .color(.red), lineWidth: 4)
                context.fill(Path(CGRect(x: 20, y: 4, width: 10, height: 10)),
                             with: .radialGradient(Gradient(colors: [.red, .blue]), center: CGPoint(x: 25, y: 9), startRadius: 0, endRadius: 5))
            }.frame(width: 100, height: 100))
        }
        let even = commands(x: 2), uneven = commands(x: 1)
        #expect(even.contains { $0.hasPrefix("strokePath") } && !uneven.contains { $0.hasPrefix("strokePath") }, "\(even) \(uneven)")
        #expect(uneven.contains { $0.hasPrefix("fillPath") }, "\(uneven)")
        #expect(uneven.contains { $0.contains("elliptical") } && !even.contains { $0.contains("elliptical") }, "\(uneven)")
    }
    /// A gradient shading follows the context: under a shear it is drawn in the context's
    /// space, under a turn in the canvas's (`canvas/gradient-transforms`).
    @Test func aCanvasGradientFollowsASlantedContext() {
        func commands(_ matrix: CGAffineTransform) -> [String] {
            render(Canvas { context, size in
                context.concatenate(matrix)
                context.fill(Path(CGRect(x: 20, y: 4, width: 10, height: 10)),
                             with: .linearGradient(Gradient(colors: [.red, .blue]), startPoint: CGPoint(x: 20, y: 4), endPoint: CGPoint(x: 30, y: 14)))
                context.fill(Path(CGRect(x: 40, y: 4, width: 10, height: 10)), with: .conicGradient(Gradient(colors: [.red, .blue]), center: CGPoint(x: 45, y: 9)))
            }.frame(width: 100, height: 100))
        }
        let sheared = commands(CGAffineTransform(a: 1, b: 0, c: 0.5, d: 1, tx: 0, ty: 0)), turned = commands(CGAffineTransform(rotationAngle: 0.5))
        let mirrored = commands(CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: 90, ty: 0))
        #expect(sheared.filter { $0.hasPrefix("concat") }.count == 2 && !turned.contains { $0.hasPrefix("concat") }, "\(sheared) \(turned)")
        // A mirror turns a sweep the other way; a line between two points is the same line.
        #expect(mirrored.filter { $0.hasPrefix("concat") }.count == 1, "\(mirrored)")
    }
    /// A gradient style follows the context too, laid out in the path's own box: under a
    /// shear or a turn it is drawn in the context's space, under a move or an even scale in
    /// the canvas's (`canvas/gradient-strokes`).
    @Test func aCanvasGradientStyleFollowsTheContext() {
        func commands(_ matrix: CGAffineTransform, flat: Bool = false) -> [String] {
            render(Canvas { context, size in
                context.concatenate(matrix)
                context.fill(Path(CGRect(x: 20, y: 4, width: 10, height: 10)),
                             with: flat ? .style(Color.red) : .style(RadialGradient(colors: [.red, .blue], center: .center, startRadius: 1, endRadius: 6)))
            }.frame(width: 100, height: 100))
        }
        func concats(_ list: [String]) -> Int { list.filter { $0.hasPrefix("concat") }.count }
        let sheared = commands(CGAffineTransform(a: 1, b: 0, c: 0.5, d: 1, tx: 0, ty: 0)), turned = commands(CGAffineTransform(rotationAngle: 0.5))
        let moved = commands(CGAffineTransform(translationX: 5, y: 5)), doubled = commands(CGAffineTransform(scaleX: 2, y: 2))
        #expect(concats(sheared) == 1 && concats(turned) == 1 && concats(moved) == 0 && concats(doubled) == 0, "\(sheared) \(turned) \(moved) \(doubled)")
        #expect(concats(commands(CGAffineTransform(a: 1, b: 0, c: 0.5, d: 1, tx: 0, ty: 0), flat: true)) == 0)
    }
    /// A style's shadow is drawn with the shape (`paint/shadow-styles`,
    /// `paint/shadow-targets`): a drop shadow by itself at its radius and moved up by a
    /// positive y on a Mac; an inner shadow at half its radius, through a mask of the shape,
    /// as one blur of what is outside the shape and of that moved; a drop shadow with
    /// another shadow at half its radius, moved down; a second drop shadow not at all.
    @Test func aStylesShadowIsDrawnWithItsShape() {
        func all(_ view: some View) -> [String] { render(view.frame(width: 40, height: 40)) }
        func shadows(_ view: some View) -> [String] { all(view).filter { $0.hasPrefix("beginShadow") } }
        func blurs(_ view: some View) -> [String] { all(view).filter { $0.hasPrefix("beginFilter") } }
        func casters(_ view: some View) -> Int {
            let list = all(view)
            guard let start = list.firstIndex(where: { $0.hasPrefix("beginFilter") }) else { return 0 }
            return list[start...].prefix { !$0.hasPrefix("endGroup") }.filter { $0.hasPrefix("fillPath") }.count
        }
        let drop = shadows(Rectangle().fill(Color.blue.shadow(.drop(radius: 4, x: 1, y: 3))))
        #expect(drop.count == 1 && drop[0].contains("4") && drop[0].contains("-3"), "\(drop)")
        let inner = blurs(Rectangle().fill(Color.blue.shadow(.inner(radius: 4))))
        #expect(inner.count == 1 && inner[0].contains("2") && !inner[0].contains("4"), "\(inner)")
        #expect(casters(Rectangle().fill(Color.blue.shadow(.inner(radius: 4)))) == 1)
        #expect(casters(Rectangle().fill(Color.blue.shadow(.inner(radius: 4, x: 3, y: 3)))) == 2)
        let both = shadows(Rectangle().fill(Color.blue.shadow(.drop(radius: 6, y: 2)).shadow(.inner(radius: 4))))
        #expect(both.count == 1 && both[0].contains("3") && !both[0].contains("-2"), "\(both)")
        // A drop shadow over an inner one is as one under it; a second drop shadow is not
        // drawn, and the first is as if alone.
        let over = shadows(Rectangle().fill(Color.blue.shadow(.inner(radius: 4)).shadow(.drop(radius: 6, y: 2))))
        #expect(over.count == 1 && over[0].contains("r=3") && !over[0].contains("-2"), "\(over)")
        let two = shadows(Rectangle().fill(Color.blue.shadow(.drop(radius: 4, y: 3)).shadow(.drop(radius: 6, y: 2))))
        #expect(two.count == 1 && two[0].contains("r=4") && two[0].contains("-3"), "\(two)")
        // A stroke's inner shadow keeps its radius and is the moved one alone.
        let stroked = Circle().stroke(Color.blue.shadow(.inner(radius: 2, y: 2)), lineWidth: 6)
        #expect(blurs(stroked).count == 1 && blurs(stroked)[0].contains("2") && casters(stroked) == 1, "\(all(stroked))")
        #expect(all(stroked).contains { $0.hasPrefix("beginMask") })
        // A canvas shading's shadows are as those of one of several: half the radius, down.
        let canvas = shadows(Canvas { context, size in
            context.fill(Path(CGRect(x: 5, y: 5, width: 20, height: 20)), with: .style(Color.teal.shadow(.drop(radius: 6, y: 4))))
        })
        #expect(canvas.count == 1 && canvas[0].contains("r=3") && canvas[0].contains("dy=4"), "\(canvas)")
        // A symbol casts its foreground style's shadows.
        #expect(shadows(Image(systemName: "star.fill").foregroundStyle(Color.blue.shadow(.drop(radius: 3)))).count == 1)
        #expect(blurs(Image(systemName: "star.fill").foregroundStyle(Color.blue.shadow(.inner(radius: 3)))).count == 1)
        // An iPhone moves a drop shadow down, keeps the radius, draws a moved inner shadow
        // from the moved outside alone and draws two drop shadows
        // (`ios/drawing/shadow-styles`, `ios/drawing/shadow-targets`).
        let phoneDrop = shadows(Rectangle().fill(Color.blue.shadow(.drop(radius: 4, x: 1, y: 3))).environment(\.platformProfile, .iOS))
        #expect(phoneDrop.count == 1 && !phoneDrop[0].contains("-3"), "\(phoneDrop)")
        let phoneInner = Rectangle().fill(Color.blue.shadow(.inner(radius: 4, x: 3, y: 3))).environment(\.platformProfile, .iOS)
        #expect(blurs(phoneInner).count == 1 && blurs(phoneInner)[0].contains("4") && casters(phoneInner) == 1, "\(all(phoneInner))")
        #expect(shadows(Rectangle().fill(Color.blue.shadow(.drop(radius: 4, y: 3)).shadow(.drop(radius: 6, y: 2))).environment(\.platformProfile, .iOS)).count == 2)
    }
    /// A style's blend mode stays with it under an opacity, as the foreground style and
    /// under a shadow, where the shadow is blended too (`paint/style-blends`).
    @Test func aStylesBlendModeOutlastsItsModifiers() {
        func kinds(_ view: some View) -> [String] { render(view.frame(width: 40, height: 40)).map { String($0.prefix { $0 != "(" && $0 != " " }) } }
        #expect(kinds(Circle().fill(Color.red.blendMode(.multiply).opacity(0.5))).contains("beginBlend"))
        #expect(kinds(Circle().foregroundStyle(Color.red.blendMode(.multiply))).contains("beginBlend"))
        #expect(!kinds(Circle().foregroundStyle(Color.red.blendMode(.multiply)).foregroundStyle(Color.blue)).isEmpty)
        #expect(!kinds(Circle().foregroundStyle(Color.blue).foregroundStyle(Color.red.blendMode(.multiply))).contains("beginBlend"))
        let shadowed = kinds(Circle().fill(Color.red.blendMode(.multiply).shadow(.drop(radius: 3))))
        #expect(shadowed.filter { $0 == "beginBlend" }.count == 1, "\(shadowed)")
        if let blend = shadowed.firstIndex(of: "beginBlend"), let shadow = shadowed.firstIndex(of: "beginShadow") { #expect(blend < shadow) } else { Issue.record("\(shadowed)") }
    }

    /// Styles on canvas strokes (`canvas/style-strokes`): a gradient style is laid out in the
    /// path's box and turned with the context; a style with shadows casts them from the
    /// stroke's outline, and under a turn or a scale in the context's space.
    /// `paint/shadow-bases` (macOS 27.0.1): a base that is not opaque casts a nested shadow
    /// kept outside the shape; drop shadows with an inner one between them are both drawn;
    /// a canvas paints a gradient under a drop shadow and draws no inner shadow on one.
    @Test func shadowStylesOnOtherBases() {
        func all(_ view: some View) -> [String] { render(view.frame(width: 40, height: 40)) }
        let faint = all(Rectangle().fill(Color.blue.opacity(0.4).shadow(.drop(radius: 4, y: 3))))
        let shadow = faint.firstIndex { $0.hasPrefix("beginShadow") }, mask = faint.firstIndex { $0.hasPrefix("beginMask(") }
        #expect(mask != nil && shadow != nil && mask! < shadow! && faint[shadow!].contains("r=2") && faint[shadow!].contains("dy=3"), "\(faint)")
        let level = all(Rectangle().fill(.secondary.shadow(.drop(radius: 4, y: 3))))
        #expect(level.contains { $0.hasPrefix("beginMask(") } && level.contains { $0.hasPrefix("beginShadow") && $0.contains("r=2") }, "\(level)")
        let opaque = all(Rectangle().fill(Color.blue.shadow(.drop(radius: 4, y: 3))))
        #expect(!opaque.contains { $0.hasPrefix("beginMask(") }, "\(opaque)")
        let three = all(Rectangle().fill(Color.teal.shadow(.drop(radius: 2, x: -5)).shadow(.inner(radius: 2, y: 3)).shadow(.drop(radius: 2, x: 5))))
        let drops = three.filter { $0.hasPrefix("beginShadow") }
        #expect(drops.count == 2 && drops.allSatisfy { $0.contains("r=1") } && three.contains { $0.hasPrefix("beginFilter") }, "\(three)")
        func canvas(_ style: some ShapeStyle) -> [String] {
            render(Canvas { context, _ in context.fill(Path(CGRect(x: 10, y: 10, width: 40, height: 20)), with: .style(style)) }.frame(width: 100, height: 100))
        }
        let gradient = LinearGradient(colors: [.red, .blue], startPoint: .leading, endPoint: .trailing)
        let dropped = canvas(gradient.shadow(.drop(radius: 4, y: 3)))
        #expect(dropped.contains { $0.hasPrefix("beginShadow") } && dropped.contains { $0.contains("radient") } && !dropped.contains { $0.hasPrefix("fillPath(") && $0.contains("#000000") }, "\(dropped)")
        let inner = canvas(gradient.shadow(.inner(radius: 4, y: 3)))
        #expect(!inner.contains { $0.hasPrefix("beginFilter") || $0.hasPrefix("beginMask(") } && inner.contains { $0.contains("radient") }, "\(inner)")
    }

    /// `paint/shadow-text`, `ios/drawing/shadow-text`: a text's own style with shadows casts
    /// them from the glyphs; a colour under them is black on a Mac and itself on an iPhone.
    @Test func aTextsStyleWithShadows() {
        func drawn(_ profile: PlatformProfile) -> [String] {
            var environment = EnvironmentValues()
            environment.platformProfile = profile
            let runtime = Runtime(environment: environment)
            runtime.textEngine = MetricsTextEngine()
            runtime.mount(Text("Mask").foregroundStyle(Color.blue.shadow(.drop(radius: 3, y: 4))))
            runtime.layout(in: CGSize(width: 200, height: 60))
            return runtime.render(scale: 2).commands.map(\.description)
        }
        let mac = drawn(.macOS), phone = drawn(.iOS)
        for list in [mac, phone] {
            let shadow = list.firstIndex { $0.hasPrefix("beginShadow") }, text = list.firstIndex { $0.hasPrefix("drawText") }
            #expect(shadow != nil && text != nil && shadow! < text! && list[shadow!].contains("r=3") && list[shadow!].contains("dy=4"), "\(list)")
        }
        #expect(mac.contains { $0.hasPrefix("drawText") && $0.contains("#000000") }, "\(mac)")
        #expect(!phone.contains { $0.hasPrefix("drawText") && $0.contains("#000000") }, "\(phone)")
    }

    /// `paint/shadow-text-view` (macOS 27.0.1): from the view's style the glyphs cast the same
    /// shadows and the colour is drawn with every channel squared (grey 128 is 64).
    @Test func aViewsStyleWithShadowsOnAText() {
        var environment = EnvironmentValues()
        environment.platformProfile = .macOS
        let runtime = Runtime(environment: environment)
        runtime.textEngine = MetricsTextEngine()
        runtime.mount(Group { Text("Mask") }.foregroundStyle(Color(white: 0.5).shadow(.drop(radius: 3, y: 4))))
        runtime.layout(in: CGSize(width: 200, height: 60))
        let list = runtime.render(scale: 2).commands.map(\.description)
        let shadow = list.firstIndex { $0.hasPrefix("beginShadow") }, text = list.firstIndex { $0.hasPrefix("drawText") }
        #expect(shadow != nil && text != nil && shadow! < text! && list[shadow!].contains("r=3") && list[shadow!].contains("dy=4"), "\(list)")
        #expect(list.contains { $0.hasPrefix("drawText") && $0.contains("#404040") }, "\(list)")
    }

    /// `effects/shadow-rings` (macOS 27.0.1): in a drawing group a stroked circle's shadow
    /// blurs half as wide, as a simple shape's, and is fainter the thinner the stroke is.
    @Test func aStrokedCirclesShadowIsFainterTheThinnerItIs() {
        for (width, radius, measured) in [(2.0, 6.0, 0.246), (6, 6, 0.575), (12, 6, 0.86), (6, 3, 0.86), (6, 12, 0.347)] {
            #expect(abs(PaintContext.strokeShadowStrength(lineWidth: width, radius: radius) - measured) < 0.006, "\(width) \(radius)")
        }
        func shadow(_ view: some View) -> String {
            render(view.frame(width: 40, height: 40).shadow(color: .black, radius: 6).drawingGroup()).first { $0.hasPrefix("beginShadow") } ?? ""
        }
        let ring = shadow(Circle().stroke(Color.red, lineWidth: 6))
        #expect(ring.contains("r=3") && ring.contains("@0.57"), "\(ring)")
        let disc = shadow(Circle().fill(Color.red))
        #expect(disc.contains("r=3") && !disc.contains("@0."), "\(disc)")
        let dashed = shadow(Circle().stroke(Color.red, style: StrokeStyle(lineWidth: 6, dash: [8, 6])))
        #expect(dashed.contains("r=6") && !dashed.contains("@0."), "\(dashed)")
    }

    @Test func canvasStrokesTakeStylesAsFillsDo() {
        func commands(_ draw: @escaping (inout GraphicsContext) -> Void) -> [String] {
            render(Canvas { context, _ in draw(&context) }.frame(width: 100, height: 100))
        }
        let gradient = LinearGradient(colors: [.red, .blue], startPoint: .leading, endPoint: .trailing)
        let box = Path(CGRect(x: 10, y: 10, width: 40, height: 20))
        let turned = commands { $0.rotate(by: .degrees(30)); $0.stroke(box, with: .style(gradient), lineWidth: 4) }
        #expect(turned.contains { $0.hasPrefix("concat") } && turned.contains { $0.hasPrefix("strokeGradient") }, "\(turned)")
        let level = commands { $0.stroke(box, with: .style(gradient), lineWidth: 4) }
        #expect(!level.contains { $0.hasPrefix("concat") } && level.contains { $0.hasPrefix("strokeGradient") }, "\(level)")
        let dropped = commands { $0.stroke(box, with: .style(Color.teal.shadow(.drop(radius: 4, y: 3))), lineWidth: 4) }
        #expect(dropped.contains { $0.hasPrefix("beginShadow") && $0.contains("r=2") && $0.contains("dy=3") } && !dropped.contains { $0.hasPrefix("concat") }, "\(dropped)")
        let quarter = commands { $0.rotate(by: .degrees(90)); $0.fill(box, with: .style(Color.teal.shadow(.drop(radius: 4, x: 6)))) }
        let concat = quarter.firstIndex { $0.hasPrefix("concat") }, shadow = quarter.firstIndex { $0.hasPrefix("beginShadow") }
        #expect(concat != nil && shadow != nil && concat! < shadow! && quarter[shadow!].contains("dx=6"), "\(quarter)")
    }

    /// A transform assigned to a canvas's context replaces what was built up, and counts
    /// from the canvas's own corner wherever the canvas is; a projection filter is about that
    /// corner too (`canvas/shading-forms`).
    @Test func aCanvasContextsTransformIsItsOwn() {
        var read = CGAffineTransform.identity
        let runtime = Runtime()
        runtime.mount(Canvas { context, size in
            context.translateBy(x: 100, y: 100)
            context.transform = CGAffineTransform(translationX: 24, y: 6)
            read = context.transform
            context.fill(Path(CGRect(x: 0, y: 0, width: 10, height: 10)), with: .color(.red))
        }.frame(width: 80, height: 60))
        runtime.layout(in: CGSize(width: 200, height: 100))
        // The canvas is at (60, 20).
        let fills = runtime.render(scale: 2).commands.compactMap { command -> CGRect? in
            if case .fillPath(let path, _, _) = command { return path.boundingRect } else { return nil }
        }
        #expect(fills == [CGRect(x: 84, y: 26, width: 10, height: 10)], "\(fills)")
        #expect(read == CGAffineTransform(translationX: 24, y: 6))
        let sheared = render(Canvas { context, size in
            context.addFilter(.projectionTransform(ProjectionTransform(CGAffineTransform(a: 1, b: 0.5, c: 0, d: 1, tx: 0, ty: 0))))
            context.fill(Path(CGRect(x: 0, y: 0, width: 10, height: 10)), with: .color(.red))
        }.frame(width: 80, height: 60))
        // y' = y + 0.5 (x − 60): the canvas's corner, at x 60 here, stays where it is.
        #expect(sheared.contains { $0 == "concat(1, 0.5, 0, 1, 0, -30)" }, "\(sheared)")
    }

    /// A shadow outside a mask is each element's own, masked inside it: the halves of a
    /// masked stack each cast a shadow (`effects/mask-effects`).
    @Test func aShadowOutsideAMaskIsEachElements() {
        let commands = render(HStack(spacing: 0) { Color.red; Color.blue }.frame(width: 60, height: 50)
            .mask { Circle().frame(width: 44, height: 44) }
            .shadow(color: .black, radius: 4))
        let kinds = commands.map { String($0.prefix { $0 != "(" && $0 != " " }) }
        #expect(kinds.filter { $0 == "beginShadow" }.count == 2 && kinds.filter { $0 == "beginMask" }.count == 2, "\(kinds)")
        // Each shadow group holds its own mask.
        #expect(kinds.first == "beginShadow" && kinds.dropFirst().first == "beginMask", "\(kinds)")
        // Without an effect that spreads the mask stays one group around the content.
        let plain = render(HStack(spacing: 0) { Color.red; Color.blue }.frame(width: 60, height: 50)
            .mask { Circle().frame(width: 44, height: 44) }
            .opacity(0.5)).map { String($0.prefix { $0 != "(" && $0 != " " }) }
        #expect(plain.filter { $0 == "beginMask" }.count == 1, "\(plain)")
    }

    /// The same for a clip: each element is clipped inside its own shadow.
    @Test func aShadowOutsideAClipIsEachElements() {
        let commands = render(HStack(spacing: 0) { Color.red; Color.blue }.frame(width: 60, height: 50)
            .clipShape(Circle())
            .shadow(color: .black, radius: 4))
        let kinds = commands.map { String($0.prefix { $0 != "(" && $0 != " " }) }
        #expect(kinds == ["beginShadow", "save", "clipPath", "fillRect", "restore", "endGroup", "beginShadow", "save", "clipPath", "fillRect", "restore", "endGroup"], "\(kinds)")
    }
}
#endif
