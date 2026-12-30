// Gradients (Phase 2 opens): shapes and strokes paint gradient ops whose geometry spans the
// shape's bounds; stops are expanded and blended in Oklab; evenly spaced colours get locations.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct GradientTests {
    private func commands<V: View>(_ view: V) -> [DisplayCommand] {
        let r = Runtime()
        r.mount(view)
        r.layout(in: CGSize(width: 200, height: 100))
        return r.render(scale: 2).commands
    }

    @Test func gradientsFillAndStrokeShapes() {
        let painted = commands(VStack(spacing: 0) {
            Rectangle().fill(LinearGradient(colors: [.red, .blue], startPoint: .leading, endPoint: .trailing)).frame(width: 80, height: 20)
            Circle().fill(RadialGradient(colors: [.white, .blue], center: .center, startRadius: 0, endRadius: 10)).frame(width: 20, height: 20)
            Capsule().strokeBorder(AngularGradient(colors: [.red, .blue], center: .center), lineWidth: 4).frame(width: 40, height: 20)
        })
        var gradients: [DisplayGradient] = []
        for command in painted {
            if case .fillGradient(_, let g, _) = command { gradients.append(g) }
            if case .strokeGradient(_, _, let g) = command { gradients.append(g) }
        }
        #expect(gradients.count == 3)
        // The linear gradient spans the 80-wide rectangle at (60, 20).
        if case .linear(let start, let end) = gradients[0].kind {
            #expect(start == CGPoint(x: 60, y: 30) && end == CGPoint(x: 140, y: 30))
        } else { Issue.record("expected a linear gradient") }
        if case .radial(let center, let r0, let r1) = gradients[1].kind {
            #expect(center == CGPoint(x: 100, y: 50) && r0 == 0 && r1 == 10)
        } else { Issue.record("expected a radial gradient") }
        if case .angular(let center, let angle) = gradients[2].kind {
            #expect(center == CGPoint(x: 100, y: 70) && angle == 0)
        } else { Issue.record("expected an angular gradient") }
        // Two colours expand into 8 sub-stops blended in Oklab: the middle one is brighter than sRGB's mix.
        let stops = gradients[0].stops
        #expect(stops.count == 9 && stops.first?.location == 0 && stops.last?.location == 1)
        let mid = stops[4].color
        #expect(abs(mid.red * 255 - 172) < 3 && abs(mid.green * 255 - 121) < 3 && abs(mid.blue * 255 - 168) < 3)
    }

    @Test func gradientStopsAndSweeps() {
        let g = Gradient(colors: [.red, .green, .blue])
        #expect(g.stops.map(\.location) == [0, 0.5, 1])
        let partial = AngularGradient(colors: [.red, .blue], center: .center, startAngle: .zero, endAngle: .degrees(180))
        let resolved = partial._resolveGradient(in: CGRect(x: 0, y: 0, width: 10, height: 10), environment: EnvironmentValues())
        // Half a turn: the stops end at 0.5, the end colour holds to 0.75 and the start colour
        // from there to 1 (`gradient/forms`).
        let tail = resolved.stops.suffix(4)
        #expect(tail.map(\.location) == [0.5, 0.75, 0.75, 1])
        #expect(tail.map(\.color) == [tail.first!.color, tail.first!.color, resolved.stops[0].color, resolved.stops[0].color])
        // Stops out of order are taken by location; equal points and equal radii still paint.
        let sorted = DisplayGradient(kind: .linear(start: .zero, end: CGPoint(x: 1, y: 0)),
                                     stops: [.init(location: 0.8, color: RGBA(r: 255, g: 0, b: 0)), .init(location: 0.2, color: RGBA(r: 0, g: 255, b: 0))])
        #expect(sorted.stops.map(\.location) == [0.2, 0.8])
        let point = LinearGradient(colors: [.red, .blue], startPoint: .center, endPoint: .center)
            ._resolveGradient(in: CGRect(x: 0, y: 0, width: 10, height: 10), environment: EnvironmentValues())
        if case .linear(let start, let end) = point.kind { #expect(end.x > start.x && end.y == start.y) } else { Issue.record("not linear") }
        let none = RadialGradient(colors: [.red, .blue], center: .center, startRadius: 0, endRadius: 0)
            ._resolveGradient(in: CGRect(x: 0, y: 0, width: 10, height: 10), environment: EnvironmentValues())
        if case .radial(_, let r0, let r1) = none.kind { #expect(r1 > r0) } else { Issue.record("not radial") }
    }

    @Test func textAndCanvasGradients() {
        let font = ResolvedFont(family: "system", size: 13, weight: .regular, italic: false, textStyle: nil)
        let engine = RecordedTextEngine(entries: [
            RecordedTextEngine.key(font: font, width: nil, string: "Sky"): .init(width: 22.5, height: 16, firstBaseline: 13, lastBaseline: 13),
            RecordedTextEngine.key(font: font, width: 60, string: "Sky"): .init(width: 22.5, height: 16, firstBaseline: 13, lastBaseline: 13),
        ])
        func render<V: View>(_ view: V) -> [String] {
            let r = Runtime()
            r.textEngine = engine
            r.mount(view)
            r.layout(in: CGSize(width: 60, height: 40))
            return r.render(scale: 2).commands.map(\.description)
        }
        // A gradient foreground style fills the text with the gradient across its frame.
        let gradient = LinearGradient(colors: [.red, .blue], startPoint: .leading, endPoint: .trailing)
        let text = render(Text("Sky").foregroundStyle(gradient))
        #expect(text.count == 1 && text[0].hasPrefix("drawText(\"Sky\" system 13 w400 at 19,25 linear"))
        // A colour set afterwards replaces it; a colour on a part of the text keeps its colour.
        #expect(render(Text("Sky").foregroundStyle(gradient).foregroundColor(.red)).first?.hasSuffix("#FF383C)") == true)
        #expect(render(Text("Sky").foregroundColor(.red).foregroundStyle(gradient)).first?.contains(" linear ") == true)
        // Hierarchical styles keep the inherited style (`.primary`) or fade it.
        #expect(render(Text("Sky").foregroundStyle(.red).foregroundStyle(.primary)).first?.hasSuffix("#FF383C)") == true)
        #expect(render(Text("Sky").foregroundStyle(.red).foregroundStyle(.secondary)).first?.hasSuffix("#FF383C@0.5)") == true)
        #expect(render(Text("Sky").foregroundStyle(.secondary)).first?.hasSuffix("@0.5)") == true)
        // The levels of an inherited colour, and the label colours with none (`gradient/hierarchy`).
        #expect(render(Text("Sky").foregroundStyle(.red).foregroundStyle(.tertiary)).first?.hasSuffix("#FF383C@0.25)") == true)
        #expect(render(Text("Sky").foregroundStyle(.red).foregroundStyle(.quaternary)).first?.hasSuffix("#FF383C@0.18)") == true)
        #expect(render(Text("Sky").foregroundStyle(.red).foregroundStyle(.quinary)).first?.hasSuffix("#FF383C@0.18)") == true)
        #expect(render(Text("Sky").foregroundStyle(.tertiary)).first?.hasSuffix("@0.26)") == true)
        #expect(render(Text("Sky").foregroundStyle(.quaternary)).first?.hasSuffix("@0.1)") == true)
        // Per appearance and platform (`gradient/hierarchy-dark`, `ios/drawing/hierarchy`,
        // `ios/dark/hierarchy`): white at 0.25 / 0.1 / 0.05 in the dark, and an iPhone's
        // label at 0.3 / 0.18 / 0.09, or 0.3 / 0.16 / 0.08 in the dark.
        var dark = EnvironmentValues(); dark.colorScheme = .dark
        var phone = EnvironmentValues(); phone.platformProfile = .iOS
        var darkPhone = phone; darkPhone.colorScheme = .dark
        func alphas(isIOS: Bool, in environment: EnvironmentValues) -> [Double] {
            (2...4).map { (HierarchicalShapeStyle(level: $0).color(foreground: nil, isIOS: isIOS).resolve(in: environment).alpha * 100).rounded() / 100 }
        }
        #expect(alphas(isIOS: false, in: EnvironmentValues()) == [0.26, 0.1, 0.05])
        #expect(alphas(isIOS: false, in: dark) == [0.25, 0.1, 0.05])
        #expect(alphas(isIOS: true, in: phone) == [0.3, 0.18, 0.09])
        #expect(alphas(isIOS: true, in: darkPhone) == [0.3, 0.16, 0.08])
        #expect(HierarchicalShapeStyle(level: 3).color(foreground: nil, isIOS: true).resolve(in: darkPhone).red == 235.0 / 255)
        // Canvas shadings: linear, radial and conic gradients follow the transform, a gradient
        // style resolves against the path's bounds, and colours still fill flat.
        let canvas = render(Canvas { context, _ in
            context.fill(Path(CGRect(x: 0, y: 0, width: 20, height: 10)), with: .linearGradient(Gradient(colors: [.red, .blue]), startPoint: .zero, endPoint: CGPoint(x: 20, y: 0)))
            context.translateBy(x: 10, y: 10)
            context.stroke(Path(CGRect(x: 0, y: 0, width: 10, height: 10)), with: .radialGradient(Gradient(colors: [.red, .blue]), center: CGPoint(x: 5, y: 5), startRadius: 0, endRadius: 5), lineWidth: 2)
            context.fill(Path(CGRect(x: 0, y: 0, width: 10, height: 10)), with: .style(AngularGradient(colors: [.red, .blue], center: .center)))
            context.fill(Path(CGRect(x: 0, y: 0, width: 4, height: 4)), with: .color(.green))
        }.frame(width: 40, height: 30))
        // (Inside the canvas's save/clip/restore.)
        #expect(canvas.count == 7)
        #expect(canvas[2].hasPrefix("fillGradient(") && canvas[2].contains("linear 10.0,5.0→30.0,5.0"))
        #expect(canvas[3].hasPrefix("strokeGradient(") && canvas[3].contains("w=2") && canvas[3].contains("radial 25.0,20.0 r0.0→5.0"))
        #expect(canvas[4].hasPrefix("fillGradient(") && canvas[4].contains("angular 25.0,20.0"))
        #expect(canvas[5].hasPrefix("fillPath(") && canvas[5].hasSuffix("#34C759"))
    }

    /// A `GraphicsContext` gradient shading as measured on macOS 27.0.1
    /// (`canvas/gradient-options`): the stops as given, for the painter to mix in sRGB;
    /// `.linearColor` mixes them in linear sRGB; `.repeat` and `.mirror` change nothing.
    @Test func canvasGradientShadingsMixInSRGBOrLinearLight() {
        let environment = EnvironmentValues()
        let colors = Gradient(colors: [Color(red: 1, green: 0, blue: 0), Color(red: 0, green: 1, blue: 0)])
        func stops(_ options: GraphicsContext.GradientOptions) -> [DisplayGradient.Stop] {
            GraphicsContext.Shading.linearGradient(colors, startPoint: .zero, endPoint: CGPoint(x: 10, y: 0), options: options)
                .gradient(bounds: CGRect(x: 0, y: 0, width: 10, height: 10), transform: .identity, environment: environment)?.stops ?? []
        }
        #expect(stops([]).count == 2 && stops(.repeat) == stops([]) && stops([.repeat, .mirror]) == stops([]))
        let linear = stops(.linearColor)
        #expect(linear.count == Gradient.subdivisions + 1)
        // Halfway in linear light: each of red and green at half intensity, 188 of 255.
        let middle = linear[Gradient.subdivisions / 2].color
        #expect(abs(middle.red - 0.7354) < 0.001 && abs(middle.green - 0.7354) < 0.001 && middle.blue == 0)
        // A view's gradient keeps its perceptual mix.
        #expect(colors.resolvedStops(in: environment).count == Gradient.subdivisions + 1)
        #expect(colors.resolvedStops(in: environment)[Gradient.subdivisions / 2].color != middle)
    }

    /// The corners (sw-gradients, `gradient/corners`, measured 2026-10-11): an elliptical
    /// gradient's radii are fractions of the width and height, `in(_:)` pins the frame, `opacity`
    /// and the hierarchical levels multiply the stops' alpha (0.5 / 0.25 / 0.18 / 0.18), a mesh
    /// clips and draws a bitmap, and gradients reach symbols and template images.
    @Test func ellipticalMeshAndModifiedGradients() {
        func render<V: View>(_ view: V) -> [String] { commands(view).map(\.description) }
        let elliptical = render(Rectangle().fill(EllipticalGradient(colors: [.red, .blue])).frame(width: 100, height: 50))
        #expect(elliptical.first?.contains("elliptical 100.0,50.0 r0.0→50.0 ×0.5") == true, "\(elliptical)")
        // A square frame is a plain radial gradient.
        #expect(render(Rectangle().fill(EllipticalGradient(colors: [.red, .blue])).frame(width: 50, height: 50)).first?.contains("radial 100.0,50.0 r0.0→25.0") == true)
        let linear = LinearGradient(colors: [.red, .blue], startPoint: .leading, endPoint: .trailing)
        let pinned = render(Rectangle().fill(linear.in(CGRect(x: 30, y: 0, width: 50, height: 50))).frame(width: 100, height: 50))
        #expect(pinned.first?.contains("linear 80.0,50.0→130.0,50.0") == true, "\(pinned)")
        let faded = commands(Rectangle().fill(linear.opacity(0.5)).frame(width: 100, height: 50))
        if case .fillGradient(_, let gradient, _) = faded[0] {
            #expect(gradient.stops.allSatisfy { $0.color.alpha == 0.5 })
        } else { Issue.record("\(faded)") }
        for (style, alpha) in [(AnyShapeStyle(linear.secondary), 0.5), (AnyShapeStyle(linear.tertiary), 0.25), (AnyShapeStyle(linear.quaternary), 0.18),
                               (AnyShapeStyle(linear.quinary), 0.18), (AnyShapeStyle(linear.secondary.opacity(0.5)), 0.25)] {
            if case .fillGradient(_, let gradient, _) = commands(Rectangle().fill(style).frame(width: 100, height: 50))[0] {
                #expect(gradient.stops.allSatisfy { abs($0.color.alpha - alpha) < 1e-9 }, "\(alpha)")
            } else { Issue.record("no gradient at \(alpha)") }
        }
        // A mesh: save, clip to the shape, a bitmap at the paint scale, restore.
        let mesh = MeshGradient(width: 2, height: 2, points: [[0, 0], [1, 0], [0, 1], [1, 1]], colors: [.red, .blue, .yellow, .green])
        let meshed = render(Circle().fill(mesh).frame(width: 50, height: 50))
        #expect(meshed == ["save", "clipPath(6 elements)", "drawBitmap(100x100 (75, 25, 50, 50))", "restore"], "\(meshed)")
        // The bitmap's corners carry the corner colours (device space: sRGB components).
        if case .drawBitmap(let bitmap, _) = commands(Rectangle().fill(mesh).frame(width: 50, height: 50))[2] {
            let red = Array(bitmap.pixels[0..<4]), green = Array(bitmap.pixels[(bitmap.pixels.count - 4)...])
            // (The last pixel is 198, as SwiftUI's is: its centre is half a pixel short of the corner.)
            #expect(red[0] == 254 && red[3] == 255 && abs(Int(green[1]) - 199) <= 1 && green[0] == 53, "\(red) \(green)")
            // A flat 2 × 2 red/blue/yellow/green mesh is two triangles cut from its first corner
            // to its last: the centre is the mean of red and green (153, 128, 75 measured on
            // macOS 27.0.1, `gradient/corners`), not of the four.
            let centre = (50 * 100 + 50) * 4
            let c = Array(bitmap.pixels[centre..<(centre + 4)])
            #expect(abs(Int(c[0]) - 153) < 4 && abs(Int(c[1]) - 128) < 4 && abs(Int(c[2]) - 75) < 4, "\(c)")
        } else { Issue.record("no bitmap") }
        // A stroke clips to the stroked outline; a mesh in text falls back to a linear gradient.
        #expect(render(Circle().stroke(mesh, lineWidth: 4).frame(width: 50, height: 50))[1].hasPrefix("clipPath("))
        #expect(mesh._resolveGradient(in: CGRect(x: 0, y: 0, width: 10, height: 10), environment: EnvironmentValues()).summary.hasPrefix("linear 0.0,5.0→10.0,5.0"))
        // Symbols and template images take the gradient over their frame.
        let symbol = render(Image(systemName: "star.fill").resizable().foregroundStyle(linear).frame(width: 40, height: 40))
        #expect(symbol.allSatisfy { $0.contains("linear 80.0,50.0→120.0,50.0") }, "\(symbol)")
        let catalog = AssetCatalog(images: ["icon": CatalogImage(name: "icon", isTemplate: true, variants: [ImageVariant(file: "icon@2x.png", scale: 2, pixelWidth: 48, pixelHeight: 48)])])
        let runtime = Runtime()
        runtime.assetCatalog = catalog
        runtime.mount(Image("icon").resizable().foregroundStyle(linear).frame(width: 40, height: 40))
        runtime.layout(in: CGSize(width: 200, height: 100))
        let template = runtime.render(scale: 2).commands.map(\.description)
        #expect(template.first?.contains("tint=linear 80.0,50.0→120.0,50.0") == true, "\(template)")
        // The erased style forwards.
        #expect(render(Rectangle().fill(AnyShapeStyle(linear)).frame(width: 100, height: 50)).first?.hasPrefix("fillGradient") == true)
        #expect(render(Rectangle().fill(AnyShapeStyle(Color.red)).frame(width: 100, height: 50)).first?.hasSuffix("#FF383C") == true)
    }
}
#endif
