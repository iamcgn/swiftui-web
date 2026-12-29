// The everyday API batch (Docs/coverage.md's ranking): `@AppStorage` and `defaultAppStorage`,
// `allowsHitTesting`, `Color.gradient`, Liquid Glass, `sensoryFeedback`, `ImageRenderer` and
// the `UTType` lookups.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless
import WebFoundation

#if !os(WASI)
@MainActor private final class Taps { var below = 0; var above = 0 }

@MainActor private enum Store {
    static let defaults = UserDefaults(suiteName: "swiftui-web.everyday-tests")!
}

private struct StoredCounter: View {
    @AppStorage("everyday.count", store: Store.defaults) var count = 0
    var body: some View { Button("n\(count)") { count += 1 }.buttonStyle(.plain) }
}

private struct StoredMirror: View {
    @AppStorage("everyday.count", store: Store.defaults) var count = 0
    var body: some View { Text("m\(count)") }
}

private struct EnvironmentStored: View {
    @AppStorage("everyday.mode") var mode = "none"
    @AppStorage("everyday.missing") var missing: String?
    var body: some View { Text("\(mode) \(missing ?? "nil")") }
}

private enum Flavor: String { case vanilla, mint }

private struct RawStored: View {
    @AppStorage("everyday.flavor", store: Store.defaults) var flavor = Flavor.vanilla
    var body: some View { Text(flavor.rawValue) }
}

@Suite(.serialized) @MainActor struct EverydayAPITests {
    private func texts(_ runtime: Runtime) -> [String] {
        runtime.root.descendants(where: { $0 is TextNode }).compactMap { ($0 as? TextNode)?.view.resolvedString }
    }

    private func tap(_ renderer: HeadlessRenderer, _ point: CGPoint) {
        renderer.runtime.pointerDown(at: point)
        renderer.runtime.pointerUp(at: point)
        renderer.renderFrame()
    }

    @Test func appStorageReadsWritesAndUpdatesEveryView() throws {
        for key in ["everyday.count", "everyday.mode", "everyday.missing", "everyday.flavor"] { Store.defaults.removeObject(forKey: key) }
        let renderer = HeadlessRenderer(size: CGSize(width: 200, height: 100), textEngine: MonospaceTextEngine())
        renderer.mount(VStack { StoredCounter()._probe("counter"); StoredMirror() })
        renderer.renderFrame()
        #expect(texts(renderer.runtime) == ["n0", "m0"])
        let frame = try #require(renderer.probeFrames["counter"])
        tap(renderer, CGPoint(x: frame.midX, y: frame.midY))
        #expect(Store.defaults.integer(forKey: "everyday.count") == 1)
        #expect(texts(renderer.runtime) == ["n1", "m1"])

        // A store set above the views serves the properties without one of their own.
        Store.defaults.set("dark", forKey: "everyday.mode")
        renderer.mount(EnvironmentStored().defaultAppStorage(Store.defaults))
        renderer.renderFrame()
        #expect(texts(renderer.runtime) == ["dark nil"])

        // Raw-value enums go in as their raw values.
        Store.defaults.set("mint", forKey: "everyday.flavor")
        renderer.mount(RawStored())
        renderer.renderFrame()
        #expect(texts(renderer.runtime) == ["mint"])
    }

    @Test func hitTestingOffLetsPressesThrough() {
        let taps = Taps()
        let renderer = HeadlessRenderer(size: CGSize(width: 200, height: 100))
        renderer.mount(ZStack {
            Color.blue.frame(width: 100, height: 100).onTapGesture { taps.below += 1 }
            Color.red.frame(width: 100, height: 100).onTapGesture { taps.above += 1 }.allowsHitTesting(false)
        })
        renderer.renderFrame()
        tap(renderer, CGPoint(x: 100, y: 50))
        #expect(taps.below == 1 && taps.above == 0)

        // Below the gesture, the content has nothing to hit either.
        renderer.mount(ZStack {
            Color.blue.frame(width: 100, height: 100).onTapGesture { taps.below += 1 }
            Color.red.frame(width: 100, height: 100).allowsHitTesting(false).onTapGesture { taps.above += 1 }
        })
        renderer.renderFrame()
        tap(renderer, CGPoint(x: 100, y: 50))
        #expect(taps.below == 2 && taps.above == 0)

        // On, it changes nothing.
        renderer.mount(ZStack {
            Color.blue.frame(width: 100, height: 100).onTapGesture { taps.below += 1 }
            Color.red.frame(width: 100, height: 100).onTapGesture { taps.above += 1 }.allowsHitTesting(true)
        })
        renderer.renderFrame()
        tap(renderer, CGPoint(x: 100, y: 50))
        #expect(taps.below == 2 && taps.above == 1)
    }

    @Test func colorGradientRunsTopToBottom() {
        let renderer = HeadlessRenderer(size: CGSize(width: 200, height: 100))
        renderer.mount(Rectangle().fill(Color.red.gradient).frame(width: 40, height: 60))
        var gradients: [DisplayGradient] = []
        for command in renderer.renderFrame().commands {
            if case .fillGradient(_, let g, _) = command { gradients.append(g) }
        }
        #expect(gradients.count == 1)
        guard let gradient = gradients.first else { return }
        if case .linear(let start, let end) = gradient.kind {
            #expect(start == CGPoint(x: 100, y: 20) && end == CGPoint(x: 100, y: 80))
        } else { Issue.record("expected a linear gradient") }
        // Lighter at the top, the colour itself from 70 % down (gradient/color-gradient).
        #expect(gradient.stops.count == 3 && gradient.stops[0].color.green > gradient.stops[1].color.green)
        #expect(gradient.stops[1].location == 0.7 && gradient.stops[1].color == gradient.stops[2].color)
        #expect(AnyGradient(Gradient(colors: [.red, .blue])) != Color.red.gradient)
    }

    /// An angular gradient over part of a turn halves the rest between its end and its start
    /// colour, one that ends before it starts is the reversed sweep from its end, and over
    /// more than a turn the last turn shows (`gradient/forms`).
    @Test func angularGradientsOverPartOfATurnAndMore() {
        func angular(_ start: Double, _ end: Double) -> (Double, [DisplayGradient.Stop]) {
            let renderer = HeadlessRenderer(size: CGSize(width: 100, height: 100))
            renderer.mount(Rectangle().fill(AngularGradient(gradient: Gradient(colors: [Color(red: 1, green: 0, blue: 0), Color(red: 0, green: 0, blue: 1)]), center: .center,
                                                            startAngle: .degrees(start), endAngle: .degrees(end))))
            for command in renderer.renderFrame().commands {
                if case .fillGradient(_, let g, _) = command, case .angular(_, let angle) = g.kind { return (angle * 180 / .pi, g.stops) }
            }
            return (0, [])
        }
        let half = angular(0, 180)
        #expect(half.0 == 0 && half.1.last?.color == half.1.first?.color)
        #expect(half.1.filter { $0.location == 0.75 }.count == 2, "\(half.1)")
        let back = angular(180, 90)
        #expect(abs(back.0 - 90) < 1e-9 && back.1.first!.color.blue > 0.9 && back.1.filter { abs($0.location - 0.625) < 1e-9 }.count == 2, "\(back)")
        let more = angular(0, 540)
        #expect(abs(more.0 - 180) < 1e-9 && more.1.first!.location == 0 && more.1.last!.location == 1, "\(more)")
        #expect(more.1.first!.color.blue > 0.02 && more.1.first!.color.blue < more.1.last!.color.blue - 0.2 && more.1.first!.color.red > 0.2, "\(more.1)")
        // Measured (`gradient/angular-sweeps`): backwards over more than a turn the last turn
        // before the end shows too, here from -90 degrees back to -450 with the end's blue
        // just after the seam; a start and an end at one angle are two flat halves.
        let backMore = angular(0, -450)
        #expect(abs(backMore.0 + 450) < 1e-9 && backMore.1.first!.color.blue > 0.9 && backMore.1.last!.color.red > 0.5, "\(backMore)")
        let none = angular(90, 90)
        #expect(abs(none.0 - 90) < 1e-9 && none.1.map(\.location) == [0, 0.5, 0.5, 1] && none.1[1].color.red > 0.9 && none.1[2].color.blue > 0.9, "\(none)")
    }

    /// On an iPhone (iOS 27.2, `ios/drawing/angular-sweeps`, `ios/drawing/gradient-forms`): an
    /// end before the start draws no gradient, a start and an end at one angle put the last
    /// colour after it, the sweep is stretched with the shape, stops out of order keep their
    /// order, and a linear gradient between two points at one place is the last colour.
    @Test func gradientsOutOfTheOrdinaryOnAnIPhone() {
        var environment = EnvironmentValues()
        environment.platformProfile = .iOS
        let red = Color(red: 1, green: 0, blue: 0), blue = Color(red: 0, green: 0, blue: 1)
        func angular(_ start: Double, _ end: Double, in size: CGSize = CGSize(width: 100, height: 100)) -> (Double, [DisplayGradient.Stop]) {
            let gradient = AngularGradient(gradient: Gradient(colors: [red, blue]), center: .center, startAngle: .degrees(start), endAngle: .degrees(end))
                ._resolveGradient(in: CGRect(origin: .zero, size: size), environment: environment)
            if case .angular(_, let angle) = gradient.kind { return (angle * 180 / .pi, gradient.stops) }
            return (.nan, [])
        }
        let back = angular(180, 90)
        #expect(abs(back.0 - 90) < 1e-9 && back.1.map(\.location) == [0, 0.25, 0.25, 0.625, 0.625, 1], "\(back)")
        #expect(back.1[0].color.red > 0.9 && back.1[2].color.blue > 0.9 && back.1[5].color.red > 0.9)
        let turn = angular(360, 0)
        #expect(turn.1.allSatisfy { $0.color.red > 0.9 }, "\(turn)")
        let none = angular(90, 90)
        #expect(none.1.suffix(4).map(\.location) == [0, 0.5, 0.5, 1] && none.1[3].color.blue > 0.9 && none.1[4].color.red > 0.9, "\(none)")
        // 45 degrees in a 60 x 44 shape points at its corner.
        let wide = angular(45, 405, in: CGSize(width: 60, height: 44))
        #expect(abs(wide.0 - atan2(44.0, 60.0) * 180 / .pi) < 1e-6 && wide.1.first?.location == 0 && wide.1.last?.location == 1, "\(wide.0)")
        #expect(zip(wide.1, wide.1.dropFirst()).allSatisfy { $0.location <= $1.location })
        let stops = Gradient(stops: [.init(color: red, location: 0.8), .init(color: .yellow, location: 0.2), .init(color: blue, location: 0.5)]).resolvedStops(in: environment)
        #expect(stops.allSatisfy { $0.location == 0.8 } && stops.first?.color.red == 1 && stops.last?.color.blue == 1, "\(stops)")
        let point = LinearGradient(colors: [red, blue], startPoint: .center, endPoint: .center)._resolveGradient(in: CGRect(x: 0, y: 0, width: 60, height: 44), environment: environment)
        #expect(point.stops.count == 2 && point.stops.allSatisfy { $0.color.blue > 0.9 })
    }

    /// On an iPhone (iOS 27.2, `ios/drawing/gradient-options`, `ios/drawing/shape-corners`,
    /// `ios/drawing/shadow`, `ios/drawing/nested`): a canvas shading repeats or mirrors, a
    /// separator's role does not change a level, and a faded view is punched out of its shadow.
    @Test func canvasSpreadsSeparatorsAndPunchedShadowsOnAnIPhone() {
        let red = RGBA(red: 1, green: 0, blue: 0, alpha: 1), blue = RGBA(red: 0, green: 0, blue: 1, alpha: 1)
        let plain = DisplayGradient(kind: .linear(start: CGPoint(x: 25, y: 0), end: CGPoint(x: 45, y: 0)),
                                    stops: [DisplayGradient.Stop(location: 0, color: red), DisplayGradient.Stop(location: 1, color: blue)])
        let box = CGRect(x: 0, y: 0, width: 70, height: 50)
        // The box and 32 pt around it reach from -32 to 102: seven 20 pt periods from -35 to 105.
        let repeated = GraphicsContext.Shading.spreading(plain, mirrored: false, over: box)
        if case .linear(let start, let end) = repeated.kind { #expect(start.x == -35 && end.x == 105) } else { Issue.record("not linear") }
        #expect(repeated.stops.count == 14 && repeated.stops[0].color == red && repeated.stops[1].color == blue && repeated.stops[2].color == red)
        #expect(abs(repeated.stops[1].location - 1.0 / 7) < 1e-9 && repeated.stops[2].location == repeated.stops[1].location)
        // Mirrored, the periods on either side of the gradient's own run backwards.
        let mirrored = GraphicsContext.Shading.spreading(plain, mirrored: true, over: box)
        #expect(mirrored.stops.count == 14 && mirrored.stops[6].color == red && mirrored.stops[7].color == blue && mirrored.stops[5].color == red && mirrored.stops[4].color == blue)
        // A radial one starts again inwards too: from 10 to 20 pt, the first period is 0 to 10.
        let ring = GraphicsContext.Shading.spreading(DisplayGradient(kind: .radial(center: CGPoint(x: 35, y: 25), startRadius: 10, endRadius: 20), stops: plain.stops), mirrored: false, over: box)
        if case .radial(_, let inner, let outer) = ring.kind { #expect(inner == 0 && outer.truncatingRemainder(dividingBy: 10) == 0 && outer >= 75) } else { Issue.record("not radial") }
        #expect(ring.stops.first?.color == red && ring.stops[1].color == blue)

        var phone = EnvironmentValues()
        phone.platformProfile = .iOS
        let mac = EnvironmentValues()
        #expect(_resolveFillColor(HierarchicalShapeStyle.tertiary, role: .separator, in: phone) == HierarchicalShapeStyle.tertiary.resolveColor(in: phone))
        #expect(_resolveFillColor(HierarchicalShapeStyle.tertiary, role: .separator, in: mac) == HierarchicalShapeStyle.primary.resolveColor(in: mac))

        func commands(punched: Bool, faded: Bool) -> [DisplayCommand] {
            var context = PaintContext(origin: .zero, scale: 2)
            context.effects = [.shadow(RGBA(red: 0, green: 0, blue: 0, alpha: 1), radius: 6, offset: .zero)] + (faded ? [.opacity(0.5)] : [])
            context.punchesShadows = punched
            var list = DisplayList()
            context.withEffects(CGRect(x: 0, y: 0, width: 10, height: 10), into: &list) { $0.append(.fillRect(CGRect(x: 0, y: 0, width: 10, height: 10), red)) }
            return list.commands
        }
        func erases(_ list: [DisplayCommand]) -> Bool { list.contains { if case .beginBlend(.destinationOut, _) = $0 { return true } else { return false } } }
        #expect(erases(commands(punched: true, faded: true)))
        #expect(!erases(commands(punched: true, faded: false)) && !erases(commands(punched: false, faded: true)))
    }

    /// A mesh gradient as SwiftUI builds it (macOS 27.0.1 and iOS 27.2, `gradient/mesh-forms`):
    /// smooth colours ease in and out of a vertex where they turn back or end, a straight line
    /// of points is walked evenly, and an even cell is two flat triangles.
    @Test func meshGradientsAsMeasured() {
        let black = RGBA(red: 0, green: 0, blue: 0, alpha: 1), white = RGBA(red: 1, green: 1, blue: 1, alpha: 1)
        let even: [CGPoint] = [0, 0.5, 1].flatMap { y in [0, 0.5, 1].map { CGPoint(x: $0, y: y) } }
        var bent = even
        bent[4] = CGPoint(x: 0.8, y: 0.3)
        func row(_ points: [CGPoint], _ colors: [RGBA], smooth: Bool = true, y: Int = 99, phone: Bool = false) -> [Int] {
            let mesh = MeshDescription(width: 3, height: 3, points: points, colors: colors, background: RGBA(red: 0, green: 0, blue: 0, alpha: 0), smoothsColors: smooth, perceptual: false,
                                       dividesEvenCells: phone)
            let bitmap = MeshRasterizer.rasterize(mesh, size: CGSize(width: 100, height: 100), scale: 1)
            return (0..<100).map { Int(bitmap.pixels[(y * 100 + $0) * 4]) }
        }
        // Even cells: black, white, black is a straight ramp up and down, smoothed or not.
        let peak = row(even, [black, white, black, black, white, black, black, white, black])
        #expect(abs(peak[25] - 130) <= 3 && abs(peak[12] - 64) <= 3 && abs(peak[75] - 125) <= 4, "\(peak[12]) \(peak[25]) \(peak[75])")
        // An iPhone divides an even cell like any other, and the smooth ramp eases there.
        let eased = row(even, [black, white, black, black, white, black, black, white, black], phone: true)
        #expect(abs(eased[12] - 40) <= 6 && abs(eased[25] - 128) <= 6, "\(eased[12]) \(eased[25])")
        // Over a moved centre the cells are curved, and the colours ease: along the bottom
        // edge (straight, evenly walked) black, black, white is black to the middle and a
        // quarter of the way into the last cell 0.156 of the way to white, with no dip below.
        let step = row(bent, [black, black, white, black, black, white, black, black, white])
        #expect(step[..<50].allSatisfy { $0 == 0 }, "\(step[..<50].max() ?? 0)")
        #expect(abs(step[62] - 40) <= 6 && abs(step[75] - 128) <= 6 && step[99] >= 250, "\(step[62]) \(step[75]) \(step[99])")
        // A ramp's middle keeps its slope: halfway to it the colour is 0.378 of the way.
        let grey = RGBA(red: 0.5, green: 0.5, blue: 0.5, alpha: 1)
        let ramp = row(bent, [black, grey, white, black, grey, white, black, grey, white])
        #expect(abs(ramp[25] - 48) <= 5 && abs(ramp[50] - 128) <= 4, "\(ramp[25]) \(ramp[50])")
    }

    /// On an iPhone a masked or clipped view is one layer under a shadow or a blur set outside
    /// it (iOS 27.2, `ios/drawing/mask-effects`); on a Mac each element is masked on its own.
    @Test func masksAndClipsAreLayersOnAnIPhone() {
        func shadows<V: View>(_ view: V, iOS: Bool) -> Int {
            var environment = EnvironmentValues()
            if iOS { environment.platformProfile = .iOS }
            let runtime = Runtime(environment: environment)
            runtime.textEngine = MonospaceTextEngine()
            runtime.mount(view)
            runtime.layout(in: CGSize(width: 200, height: 200))
            return runtime.render(scale: 2).commands.filter { if case .beginShadow = $0 { return true } else { return false } }.count
        }
        let tile = HStack(spacing: 0) { Color.red; Color.blue }.frame(width: 60, height: 50)
        #expect(shadows(tile.mask { Circle() }.shadow(radius: 4), iOS: true) == 1)
        #expect(shadows(tile.mask { Circle() }.shadow(radius: 4), iOS: false) == 2)
        #expect(shadows(tile.clipShape(Circle()).shadow(radius: 4), iOS: true) == 1)
        #expect(shadows(tile.clipShape(Circle()).shadow(radius: 4), iOS: false) == 2)
        // A stack with no mask or clip is still each element's own on both.
        #expect(shadows(tile.shadow(radius: 4), iOS: true) == 2)
    }

    /// On an iPhone (iOS 27.2, `ios/drawing/semantic-styles`, `ios/drawing/style-levels`,
    /// `ios/drawing/effect-corners`, `ios/layout/safe-area-elements`): the semantic styles'
    /// levels are UIKit's colours, an opaque drawing group has a black ground, and a view with
    /// a safe-area inset is as wide as its inset view.
    @Test func semanticLevelsOpaqueGroupsAndInsetWidthsOnAnIPhone() {
        var phone = EnvironmentValues()
        phone.platformProfile = .iOS
        var dark = phone
        dark.colorScheme = .dark
        #expect(FillShapeStyle()._resolveColor(level: 1, in: phone) == RGBA(r: 120, g: 120, b: 128, a: 0.16))
        #expect(FillShapeStyle()._resolveColor(level: 2, in: phone) == RGBA(r: 118, g: 118, b: 128, a: 0.12))
        #expect(FillShapeStyle()._resolveColor(level: 4, in: dark) == RGBA(r: 118, g: 118, b: 128, a: 0.18))
        #expect(BackgroundStyle()._resolveColor(level: 1, in: phone) == RGBA(r: 242, g: 242, b: 247))
        #expect(BackgroundStyle()._resolveColor(level: 2, in: phone) == RGBA(r: 255, g: 255, b: 255))
        #expect(BackgroundStyle()._resolveColor(level: 2, in: dark) == RGBA(r: 44, g: 44, b: 46))
        #expect(BackgroundStyle()._resolveColor(level: 4, in: dark) == RGBA(r: 58, g: 58, b: 60))
        #expect(LinkShapeStyle()._resolveBaseColor(in: phone) == RGBA(r: 0, g: 122, b: 255))
        #expect(LinkShapeStyle()._resolveBaseColor(in: dark) == RGBA(r: 9, g: 132, b: 255))
        // The placeholder is the secondary label colour, and its third level the tertiary one.
        #expect(PlaceholderTextShapeStyle()._resolveBaseColor(in: phone) == Color.secondary.resolve(in: phone))
        #expect(PlaceholderTextShapeStyle()._resolveColor(level: 2, in: phone) == RGBA(r: 60, g: 60, b: 67, a: 0.3))
        // A Mac's are as they were.
        #expect(FillShapeStyle()._resolveColor(level: 1, in: EnvironmentValues()) == EnvironmentValues()._ink(0.08))

        func commands<V: View>(_ view: V, iOS: Bool) -> [DisplayCommand] {
            var environment = EnvironmentValues()
            if iOS { environment.platformProfile = .iOS }
            let runtime = Runtime(environment: environment)
            runtime.textEngine = MonospaceTextEngine()
            runtime.mount(view)
            runtime.layout(in: CGSize(width: 200, height: 200))
            return runtime.render(scale: 2).commands
        }
        func rects(_ list: [DisplayCommand], _ color: RGBA) -> [CGRect] {
            list.compactMap { if case .fillRect(let rect, let fill) = $0, fill == color { return rect } else { return nil } }
        }
        let black = RGBA(r: 0, g: 0, b: 0)
        let group = Circle().fill(Color(red: 1, green: 0, blue: 0)).drawingGroup(opaque: true).frame(width: 60, height: 60)
        #expect(rects(commands(group, iOS: true), black).map(\.size) == [CGSize(width: 60, height: 60)])
        #expect(rects(commands(group, iOS: false), black).isEmpty)
        #expect(rects(commands(Circle().fill(Color(red: 1, green: 0, blue: 0)).drawingGroup().frame(width: 60, height: 60), iOS: true), black).isEmpty)

        let red = RGBA(r: 255, g: 0, b: 0)
        let column = VStack(spacing: 0) {
            Color(red: 0, green: 0, blue: 1).frame(width: 30, height: 20)
                .safeAreaInset(edge: .bottom, spacing: 2) { Color(red: 1, green: 0, blue: 0).frame(height: 6) }
        }
        .frame(width: 100)
        #expect(rects(commands(column, iOS: true), red).map(\.width) == [100])
        #expect(rects(commands(column, iOS: false), red).map(\.width) == [30])
    }

    /// A colour's gradient in a gradient of another kind runs through the colour's own stops
    /// (`gradient/color-gradient-kinds`), not the flat colour.
    @Test func colorGradientKeepsItsStopsInOtherKinds() {
        let renderer = HeadlessRenderer(size: CGSize(width: 200, height: 100))
        renderer.mount(VStack(spacing: 0) {
            Rectangle().fill(.radialGradient(Color.red.gradient, endRadius: 20)).frame(width: 40, height: 40)
            Rectangle().fill(.linearGradient(Color.red.gradient, startPoint: .leading, endPoint: .trailing)).frame(width: 40, height: 40)
        })
        var gradients: [DisplayGradient] = []
        for command in renderer.renderFrame().commands {
            if case .fillGradient(_, let g, _) = command { gradients.append(g) }
        }
        #expect(gradients.count == 2)
        for gradient in gradients {
            #expect(gradient.stops.count == 3 && gradient.stops[0].color.green > gradient.stops[1].color.green)
            #expect(gradient.stops[1].location == 0.7 && gradient.stops[1].color == gradient.stops[2].color)
        }
        if case .radial = gradients.first?.kind {} else { Issue.record("expected a radial gradient") }
    }

    @Test func glassDrawsAMaterialAndStylesCompile() {
        let renderer = HeadlessRenderer(size: CGSize(width: 200, height: 100), textEngine: MonospaceTextEngine())
        renderer.mount(VStack {
            Text("Glass").padding().glassEffect(.regular.tint(.blue).interactive(), in: RoundedRectangle(cornerRadius: 8))
            Text("None").glassEffect(.identity)
            GlassEffectContainer(spacing: 8) {
                Button("A") {}.buttonStyle(.glass)
                Button("B") {}.buttonStyle(.glassProminent)
                Button("C") {}.buttonStyle(.glass(.clear))
            }
        }
        .sensoryFeedback(.success, trigger: 1)
        .sensoryFeedback(trigger: 2) { _, _ in .impact(weight: .heavy) })
        let painted = renderer.renderFrame().commands.map(\.description)
        #expect(painted.contains { $0.hasPrefix("drawText(\"Glass\"") } && painted.contains { $0.hasPrefix("drawText(\"C\"") })
        #expect(painted.count > 6, "\(painted)")
    }

    @Test func imageRendererDrawsItsContent() {
        let renderer = ImageRenderer(content: Color.red.frame(width: 30, height: 20))
        let drawn = renderer._draw()
        #expect(drawn.size == CGSize(width: 30, height: 20))
        #expect(drawn.commands.map(\.description).contains { $0.hasPrefix("fillRect(0, 0, 30, 20)") }, "\(drawn.commands.map(\.description))")
        renderer.proposedSize = ProposedViewSize(width: 50, height: 50)
        #expect(renderer._draw().size == CGSize(width: 30, height: 20))
        #expect(ImageRenderer(content: EmptyView())._draw().commands.isEmpty)
    }

    @Test func uniformTypesConformAndName() {
        #expect(UTType.png.conforms(to: .image) && UTType.swiftSource.conforms(to: .text) && UTType.mpeg4Movie.conforms(to: .audiovisualContent))
        #expect(!UTType.png.conforms(to: .text) && UTType.png.isSubtype(of: .image) && UTType.image.isSupertype(of: .jpeg))
        #expect(UTType(mimeType: "image/png") == .png && UTType(mimeType: "video/mp4") == .mpeg4Movie && UTType(mimeType: "x-unknown/thing") == nil)
        #expect(UTType.png.preferredMIMEType == "image/png" && UTType.gif.preferredMIMEType == "image/gif" && UTType.data.preferredMIMEType == nil)
        #expect(UTType(filenameExtension: "json", conformingTo: .text) == .json && UTType(filenameExtension: "png", conformingTo: .text) == nil)
        #expect(UTType(exportedAs: "com.example.notes").identifier == "com.example.notes" && UTType.png.description == "public.png")
        #expect(UTType.png.supertypes.contains(.image) && UTType.png.supertypes.contains(.data))
        // Each declared type's preferred tag in Apple's system type table; none for abstract types.
        #expect(UTType.wav.preferredFilenameExtension == "wav" && UTType.mpeg4Movie.preferredFilenameExtension == "mp4" && UTType.gzip.preferredFilenameExtension == "gz")
        #expect(UTType.javaScript.preferredFilenameExtension == "js" && UTType.heic.preferredFilenameExtension == "heic" && UTType.epub.preferredFilenameExtension == "epub")
        #expect(UTType.movie.preferredFilenameExtension == nil && UTType.data.preferredFilenameExtension == nil && UTType(exportedAs: "com.example.notes").preferredFilenameExtension == "notes")
        #expect(UTType(filenameExtension: "txt") == .plainText && UTType(filenameExtension: "WAV") == .wav && UTType(filenameExtension: "mp4") == .mpeg4Movie && UTType(filenameExtension: "nope") == nil)
    }
}
#endif

#if os(WASI)
/// UniformTypeIdentifiers' URL methods and the reading options (Mlem's settings files).
@Suite struct WasmTypedURLTests {
    @Test func urlsTakeTheTypesFilenameExtension() throws {
        let root = URL(fileURLWithPath: "/Documents")
        #expect(root.appendingPathComponent("Accounts", conformingTo: .json).lastPathComponent == "Accounts.json")
        #expect(root.appendingPathComponent("notes.JSON", conformingTo: .json).lastPathComponent == "notes.JSON")
        #expect(root.appendingPathComponent("Settings", conformingTo: .directory).hasDirectoryPath)
        #expect(root.appendingPathComponent("Plain", conformingTo: .data).lastPathComponent == "Plain")
        #expect(URL(fileURLWithPath: "/tmp/recording").appendingPathExtension(for: .wav).lastPathComponent == "recording.wav")
        #expect(URL(fileURLWithPath: "/tmp").appendingPathComponent("clip", conformingTo: .mpeg4Movie).lastPathComponent == "clip.mp4")
        var picture = root.appendingPathComponent("Picture")
        picture.appendPathExtension(for: .png)
        #expect(picture.lastPathComponent == "Picture.png")
        let file = root.appendingPathComponent("blob")
        try Data([1, 2]).write(to: file)
        #expect(try Data(contentsOf: file, options: .mappedIfSafe) == Data([1, 2]))
        try FileManager.default.removeItem(at: file)
    }
}
#endif
