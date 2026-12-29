// Phase 8 step 6, sw-transform3d: 3D rotations and projections paint their affine part, custom
// geometry effects animate, hit testing follows rotations and scales, scale transitions keep
// their anchor (Docs/elements/Transform.md).
import Testing
import SwiftUI
import SwiftUIWebHeadless
import Foundation

#if !os(WASI)
@MainActor private final class Counter { var taps = 0 }
@Observable private final class Model { var skew: CGFloat = 0; var shown = true }

private struct Skew: GeometryEffect {
    var amount: CGFloat
    var animatableData: CGFloat {
        get { amount }
        set { amount = newValue }
    }
    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(a: 1, b: 0, c: amount, d: 1, tx: 0, ty: 0))
    }
}

private struct Skewed: View {
    let model: Model
    var body: some View { Color.red.frame(width: 40, height: 40).modifier(Skew(amount: model.skew)) }
}

@Suite @MainActor struct Transform3DTests {
    private func runtime<V: View>(_ view: V) -> Runtime {
        let runtime = Runtime()
        runtime.textEngine = RecordedTextEngine(entries: [:])
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 200, height: 200))
        return runtime
    }

    private func concat(_ runtime: Runtime) -> String? {
        runtime.render(scale: 2).commands.map(\.description).first { $0.hasPrefix("concat(") }
    }

    /// The transform's six numbers, or nil (floating-point noise rounded away).
    private func matrix(_ runtime: Runtime) -> [Double]? {
        guard let text = concat(runtime) else { return nil }
        let inner = text.dropFirst("concat(".count).dropLast()
        return inner.split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }.map { ($0 * 1000).rounded() / 1000 }
    }

    @Test func rotations3DAndProjectionsPaintTheirAffinePart() {
        // Without perspective a 60° turn about the vertical axis halves the width (cos 60° = 0.5).
        let y = runtime(Color.red.frame(width: 40, height: 40).rotation3DEffect(.degrees(60), axis: (x: 0, y: 1, z: 0), perspective: 0))
        #expect(matrix(y)?.prefix(4) == [0.5, 0, 0, 1])
        // About the depth axis it is a plain rotation.
        let z = runtime(Color.red.frame(width: 40, height: 40).rotation3DEffect(.degrees(90), axis: (x: 0, y: 0, z: 1)))
        #expect(matrix(z)?.prefix(4) == [0, 1, -1, 0])
        let projected = runtime(Color.red.frame(width: 40, height: 40).projectionEffect(ProjectionTransform(CGAffineTransform(a: 1, b: 0, c: 0.5, d: 1, tx: 0, ty: 0))))
        #expect(matrix(projected)?.prefix(4) == [1, 0, 0.5, 1])
        #expect(ProjectionTransform(CGAffineTransform(scaleX: 2, y: 3)).affine == CGAffineTransform(scaleX: 2, y: 3))
        #expect(!ProjectionTransform(CGAffineTransform(scaleX: 2, y: 3)).isIdentity && ProjectionTransform().isIdentity)
    }

    private func corners(_ m: ProjectionTransform, _ size: CGSize) -> [CGPoint] {
        [CGPoint(x: 0, y: 0), CGPoint(x: size.width, y: 0), CGPoint(x: size.width, y: size.height), CGPoint(x: 0, y: size.height)].map { $0.applying(m) }
    }

    private func near(_ a: CGPoint, _ x: CGFloat, _ y: CGFloat, _ tolerance: CGFloat = 0.5) -> Bool { abs(a.x - x) <= tolerance && abs(a.y - y) <= tolerance }

    /// The corners SwiftUI puts a turned card's at (macOS 27.0.1, read from `ImageRenderer`
    /// pictures at 4x; the card's origin at 0, 0).
    @Test func turnsProjectAsMeasured() {
        func turn(_ degrees: Double, _ axis: (x: CGFloat, y: CGFloat, z: CGFloat), anchor: UnitPoint = .center, anchorZ: CGFloat = 0,
                  perspective: CGFloat = 1, _ size: CGSize) -> [CGPoint] {
            corners(_Rotation3DEffect.projection(radians: degrees * .pi / 180, axis: axis, anchor: anchor, anchorZ: anchorZ, perspective: perspective, size: size), size)
        }
        // 45° about y: the left edge comes nearer (154.5 tall), the right goes away (74.5 tall).
        let y = turn(45, (0, 1, 0), CGSize(width: 100, height: 100))
        #expect(near(y[0], -4.75, -27.25) && near(y[1], 76, 12.75) && near(y[2], 76, 87.25) && near(y[3], -4.75, 127.25))
        // The eye's distance is the longer side: 120 × 60 and 60 × 120 grow the near edge by the same factor per point.
        let wide = turn(45, (0, 1, 0), CGSize(width: 120, height: 60))
        #expect(near(wide[0], -5.75, -16.5) && near(wide[1], 91.25, 7.75))
        let tall = turn(45, (0, 1, 0), CGSize(width: 60, height: 120))
        #expect(near(tall[0], 4.25, -13) && near(tall[1], 48, 8.75))
        // About x the bottom comes nearer.
        let x = turn(45, (1, 0, 0), CGSize(width: 120, height: 60))
        #expect(near(x[0], 8.75, 12) && near(x[3], -13, 55.75) && near(x[2], 133, 55.75))
        // The axis is normalised; perspective 2 halves the eye's distance; 0 is flat.
        #expect(turn(45, (0, 2, 0), CGSize(width: 100, height: 100)) == y)
        let strong = turn(45, (0, 1, 0), perspective: 2, CGSize(width: 100, height: 100))
        #expect(near(strong[0], -70.75, -120.75, 1) && near(strong[1], 70.75, 20.25))
        let flat = turn(45, (0, 1, 0), perspective: 0, CGSize(width: 100, height: 100))
        #expect(near(flat[0], 14.5, 0) && near(flat[2], 85.5, 100))
        // The vanishing point is the anchor.
        let trailing = turn(45, (0, 1, 0), anchor: .bottomTrailing, CGSize(width: 100, height: 60))
        #expect(near(trailing[0], -141.5, -144.75, 1) && near(trailing[2], 100, 60) && near(trailing[1], 100, 0))
        // anchorZ puts the view that far behind the point it turns about.
        let deep = turn(45, (0, 1, 0), anchorZ: 20, CGSize(width: 100, height: 100))
        #expect(near(deep[0], -12.75, -13.5) && near(deep[1], 64.25, 16.5))
        // Past a quarter turn the back shows, mirrored.
        let back = turn(120, (0, 1, 0), CGSize(width: 100, height: 100))
        #expect(near(back[0], 94, -38) && near(back[1], 32.5, 14.75))
        let diagonal = turn(60, (1, 1, 0), CGSize(width: 100, height: 100))
        #expect(near(diagonal[0], 0, 0) && near(diagonal[2], 100, 100) && near(diagonal[3], -14.5, 114.5))
        // No turn is no effect, even with anchorZ; a turn about z with anchorZ shrinks (114 wide at 30°).
        #expect(_Rotation3DEffect.projection(radians: 0, axis: (0, 1, 0), anchor: .center, anchorZ: 20, perspective: 1, size: CGSize(width: 100, height: 100)).isIdentity)
        let spun = turn(30, (0, 0, 1), anchorZ: 20, CGSize(width: 100, height: 100))
        #expect(abs((spun.map(\.x).max()! - spun.map(\.x).min()!) - 114) < 0.5)
    }

    @Test func projectionsInvertAndCompose() {
        var m = ProjectionTransform(CGAffineTransform(rotationAngle: 0.3))
        m.m13 = 0.004; m.m23 = -0.002; m.m33 = 1.2
        #expect(!m.isAffine)
        let p = CGPoint(x: 30, y: 70)
        let back = p.applying(m).applying(m.inverted())
        #expect(abs(back.x - p.x) < 1e-9 && abs(back.y - p.y) < 1e-9)
        // `projectionEffect` with perspective terms: measured corners of a 100 × 100 card.
        var q = ProjectionTransform()
        q.m13 = 0.004; q.m23 = 0.002
        let c = corners(q, CGSize(width: 100, height: 100))
        #expect(near(c[1], 71.5, 0) && near(c[3], 0, 83.25) && near(c[2], 62.5, 62.5))
    }

    /// A perspective projection is a projection group: the painters draw the content into a
    /// layer and the layer back in strips, each an affine transform that lands every point of
    /// its strip within three quarters of a device pixel of the projection.
    @Test func perspectiveIsAProjectionGroup() {
        func group(_ runtime: Runtime) -> (DisplayProjection, CGRect)? {
            for command in runtime.render(scale: 2).commands { if case .beginProjection(let projection, let bounds) = command { return (projection, bounds) } }
            return nil
        }
        // The card is centred in 200 × 200: its frame is (50, 50, 100, 100), and the group's
        // projection puts its corners where SwiftUI's are.
        let turned = runtime(Color.red.frame(width: 100, height: 100).rotation3DEffect(.degrees(45), axis: (x: 0, y: 1, z: 0)))
        guard let (projection, bounds) = group(turned) else { Issue.record("no projection group"); return }
        #expect(bounds == CGRect(x: 50, y: 50, width: 100, height: 100))
        #expect(near(projection.apply(CGPoint(x: 50, y: 50)), 45.25, 22.75) && near(projection.apply(CGPoint(x: 150, y: 150)), 126, 137.25))
        let commands = turned.render(scale: 2).commands.map(\.description)
        #expect(commands.filter { $0.hasPrefix("fillRect") }.count == 1 && commands.last == "endGroup")
        // What the content paints outside its frame is in the layer.
        let shadowed = runtime(Color.red.frame(width: 60, height: 60).shadow(color: .black, radius: 0, x: -40, y: 0).rotation3DEffect(.degrees(45), axis: (x: 0, y: 1, z: 0)))
        #expect(group(shadowed)?.1.minX == 30)
        // A view with a corner behind the eye is not drawn (measured: 70° with perspective 2.2), nor one seen edge on.
        let behind = runtime(Color.red.frame(width: 100, height: 100).rotation3DEffect(.degrees(70), axis: (x: 0, y: 1, z: 0), perspective: 2.2))
        #expect(behind.render(scale: 2).commands.isEmpty)
        // Without perspective terms there is no group: one transform.
        let flat = runtime(Color.red.frame(width: 100, height: 100).rotation3DEffect(.degrees(45), axis: (x: 0, y: 1, z: 0), perspective: 0))
        #expect(group(flat) == nil && concat(flat) != nil)
        // visualEffect's turn draws the same way.
        let effect = runtime(Color.red.frame(width: 100, height: 100).visualEffect { content, _ in content.rotation3DEffect(.degrees(45), axis: (x: 0, y: 1, z: 0)) })
        #expect(group(effect)?.0 == projection)
    }

    @Test func projectionStripsCoverTheLayer() {
        let size = CGSize(width: 100, height: 100)
        let scale = CGAffineTransform(scaleX: 2, y: 2)
        let source = CGRect(x: 40, y: 60, width: 200, height: 200), target = CGRect(x: 0, y: 0, width: 400, height: 400)
        func inside(_ quad: [CGPoint], _ p: CGPoint) -> Bool {
            var sign: CGFloat = 0
            for i in 0..<4 {
                let a = quad[i], b = quad[(i + 1) % 4]
                let cross = (b.x - a.x) * (p.y - a.y) - (b.y - a.y) * (p.x - a.x)
                if abs(cross) < 1e-6 { continue }
                if sign == 0 { sign = cross > 0 ? 1 : -1 } else if (cross > 0 ? 1 : -1) != sign { return false }
            }
            return true
        }
        for (degrees, axis) in [(45.0, (x: CGFloat(0), y: CGFloat(1), z: CGFloat(0))), (45, (1, 0, 0)), (60, (1, 1, 0)), (120, (0, 1, 0)), (70, (1, -2, 0.5))] {
            let local = _Rotation3DEffect.projection(radians: degrees * .pi / 180, axis: axis, anchor: .center, anchorZ: 0, perspective: 1, size: size)
            let device = local.about(CGPoint(x: 20, y: 30)).display.conjugated(by: scale)
            let strips = device.strips(source: source, target: target)
            #expect(strips.count > 20 && strips.count <= 400, "\(degrees): \(strips.count) strips")
            for i in 0...20 {
                for j in 0...20 {
                    let p = CGPoint(x: source.minX + source.width * CGFloat(i) / 20, y: source.minY + source.height * CGFloat(j) / 20)
                    let exact = device.apply(p)
                    guard target.insetBy(dx: 1, dy: 1).contains(exact) else { continue }
                    let holding = strips.filter { inside($0.quad, exact) }
                    #expect(!holding.isEmpty, "\(degrees): \(p) is in no strip")
                    for strip in holding {
                        let drawn = p.applying(strip.transform)
                        #expect(abs(drawn.x - exact.x) < 0.75 && abs(drawn.y - exact.y) < 0.75, "\(degrees) at \(p): \(drawn) for \(exact)")
                    }
                }
            }
        }
        // Strips for a turn about y are upright and a whole pixel wide; about x, level.
        let upright = _Rotation3DEffect.projection(radians: .pi / 4, axis: (0, 1, 0), anchor: .center, anchorZ: 0, perspective: 1, size: size)
            .about(CGPoint(x: 20, y: 30)).display.conjugated(by: scale).strips(source: source, target: target)
        for strip in upright {
            let xs = Set(strip.quad.map { $0.x.rounded() })
            #expect(xs.count == 2 && abs(xs.max()! - xs.min()!) == 1 && strip.quad.allSatisfy { abs($0.x - $0.x.rounded()) < 1e-6 })
        }
        // More pixels than the limit: thicker strips.
        #expect(upright.count > 100 && _Rotation3DEffect.projection(radians: .pi / 4, axis: (0, 1, 0), anchor: .center, anchorZ: 0, perspective: 1, size: size)
            .about(CGPoint(x: 20, y: 30)).display.conjugated(by: scale).strips(source: source, target: target, limit: 50).count <= 50)
        // No perspective terms: one strip, the affine transform.
        let plain = DisplayProjection(CGAffineTransform(scaleX: 2, y: 3)).strips(source: source, target: target)
        #expect(plain.count == 1 && plain.first?.transform == CGAffineTransform(scaleX: 2, y: 3))
    }

    @Test func hitTestingFollowsPerspective() {
        let counter = Counter()
        let runtime = runtime(Button(action: { counter.taps += 1 }) { Color.red.frame(width: 100, height: 100) }.buttonStyle(.plain)
            .rotation3DEffect(.degrees(45), axis: (x: 0, y: 1, z: 0))._probe("card"))
        let card = runtime.probeFrames["card"]!
        func press(_ dx: CGFloat, _ dy: CGFloat) { let p = CGPoint(x: card.midX + dx, y: card.midY + dy); runtime.pointerDown(at: p); runtime.pointerUp(at: p) }
        // The near (left) edge is 154.5 tall and reaches 54.75 left of the centre; the far edge stops 26 right of it.
        press(-52, 70); #expect(counter.taps == 1)
        press(-52, 80); #expect(counter.taps == 1)
        press(24, 36); #expect(counter.taps == 2)
        press(24, 40); #expect(counter.taps == 2)
        press(30, 0); #expect(counter.taps == 2)
    }

    /// #1151: a view with a corner behind the eye is not drawn, so it takes no press either,
    /// and the press goes on to what is drawn beneath it.
    @Test func aViewNotDrawnThroughItsPerspectiveIsNotHit() {
        let card = Counter(), under = Counter()
        let runtime = runtime(ZStack {
            Button(action: { under.taps += 1 }) { Color.blue.frame(width: 100, height: 100) }.buttonStyle(.plain)
            Button(action: { card.taps += 1 }) { Color.red.frame(width: 100, height: 100) }.buttonStyle(.plain)
                .rotation3DEffect(.degrees(70), axis: (x: 0, y: 1, z: 0), perspective: 2.2)
        }._probe("stack"))
        let frame = runtime.probeFrames["stack"]!
        let point = CGPoint(x: frame.midX, y: frame.midY)
        runtime.pointerDown(at: point); runtime.pointerUp(at: point)
        #expect(card.taps == 0 && under.taps == 1, "card \(card.taps), under \(under.taps)")
    }

    @Test func geometryEffectsAnimateTheirData() {
        let model = Model()
        let runtime = runtime(Skewed(model: model))
        #expect(concat(runtime) == nil)
        withAnimation(.linear(duration: 1)) { model.skew = 1 }
        runtime.layout(in: CGSize(width: 200, height: 200))
        _ = runtime.advanceAnimations(elapsed: 0.5)
        #expect(matrix(runtime)?.prefix(4) == [1, 0, 0.5, 1])
        _ = runtime.advanceAnimations(elapsed: 0.6)
        #expect(matrix(runtime)?.prefix(4) == [1, 0, 1, 1] && !runtime.isAnimating)
    }

    @Test func hitTestingFollowsRotationsAndScales() {
        let counter = Counter()
        let runtime = runtime(VStack {
            Button(action: { counter.taps += 1 }) { Color.red.frame(width: 40, height: 10) }.buttonStyle(.plain)
                .rotationEffect(.degrees(90))._probe("rotated")
            Button(action: { counter.taps += 10 }) { Color.blue.frame(width: 10, height: 10) }.buttonStyle(.plain)
                .scaleEffect(3)._probe("scaled")
        })
        let rotated = runtime.probeFrames["rotated"]!
        // Turned 90° about its centre the bar stands upright: a press at its centre 15 above hits, 15 beside misses.
        runtime.pointerDown(at: CGPoint(x: rotated.midX, y: rotated.midY - 15)); runtime.pointerUp(at: CGPoint(x: rotated.midX, y: rotated.midY - 15))
        #expect(counter.taps == 1)
        runtime.pointerDown(at: CGPoint(x: rotated.midX + 15, y: rotated.midY)); runtime.pointerUp(at: CGPoint(x: rotated.midX + 15, y: rotated.midY))
        #expect(counter.taps == 1)
        // Scaled three times the square takes presses 12 from its centre.
        let scaled = runtime.probeFrames["scaled"]!
        runtime.pointerDown(at: CGPoint(x: scaled.midX + 12, y: scaled.midY)); runtime.pointerUp(at: CGPoint(x: scaled.midX + 12, y: scaled.midY))
        #expect(counter.taps == 11)
    }

    @Test func scaleTransitionsKeepTheirAnchor() {
        let model = Model()
        struct Appearing: View {
            let model: Model
            var body: some View {
                VStack(spacing: 0) { if model.shown { Color.red.frame(width: 40, height: 40).transition(.scale(0.5, anchor: .topLeading)) } }
            }
        }
        let runtime = runtime(Appearing(model: model))
        withAnimation(.linear(duration: 1)) { model.shown = false }
        runtime.layout(in: CGSize(width: 200, height: 200))
        _ = runtime.advanceAnimations(elapsed: 0.5)
        // Halfway the ghost is scaled 0.75 about its top leading corner (90, 90): the corner
        // stays put, so the translation is a quarter of it.
        #expect(matrix(runtime) == [0.75, 0, 0, 0.75, 22.5, 22.5])
    }
}
#endif
