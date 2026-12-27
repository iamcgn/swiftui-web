// Layers drawn through 3D transforms (Layers/LayerPainting.swift): a perspective term in a
// layer's transform or its superlayer's sublayerTransform paints the layer in a projection
// group, a turn with none stays one affine transform, a layer seen from behind is left out when
// it isn't double sided, and one wholly behind the eye draws nothing.
import Testing
import UIKit
@testable import UIKitWebCore

@Suite @MainActor struct LayerPerspectiveTests {
    private func window() -> UIWindow {
        UIKitScene.shared.removeAllWindows()
        UIKitScene.shared.configureScreen(size: CGSize(width: 200, height: 200), scale: 2)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 200, height: 200))
        window.makeKeyAndVisible()
        return window
    }

    private func render() -> [DisplayCommand] {
        UIKitScene.shared.layout(in: CGSize(width: 200, height: 200))
        return UIKitScene.shared.render(scale: 2, background: false).commands
    }

    private func projections(_ commands: [DisplayCommand]) -> [DisplayProjection] {
        commands.compactMap { if case .beginProjection(let p, _) = $0 { return p } else { return nil } }
    }

    private func redFills(_ commands: [DisplayCommand]) -> Int {
        commands.map(\.description).filter { $0.hasPrefix("fillRect") && $0.contains("#FF0000") }.count
    }

    private func box(in window: UIWindow) -> UIView {
        let box = UIView(frame: CGRect(x: 50, y: 50, width: 100, height: 100))
        box.backgroundColor = UIColor(red: 1, green: 0, blue: 0, alpha: 1)
        window.addSubview(box)
        return box
    }

    /// The height a projection gives the vertical line at `x` from y = 50 to 150.
    private func height(_ p: DisplayProjection, atX x: CGFloat) -> CGFloat {
        p.apply(CGPoint(x: x, y: 150)).y - p.apply(CGPoint(x: x, y: 50)).y
    }

    @Test func aPerspectiveTurnPaintsAProjectionGroup() throws {
        let window = window()
        let box = box(in: window)
        var perspective = CATransform3DIdentity
        perspective.m34 = -1 / 500
        box.layer.transform = CATransform3DRotate(perspective, .pi / 4, 0, 1, 0)
        let commands = render()
        let p = try #require(projections(commands).first)
        // The turn is about the layer's centre, which stays where it was.
        let centre = p.apply(CGPoint(x: 100, y: 100))
        #expect(abs(centre.x - 100) < 1e-9 && abs(centre.y - 100) < 1e-9)
        // One side swings towards the eye and grows, the other away and shrinks.
        let left = height(p, atX: 50), right = height(p, atX: 150)
        #expect(abs(left - right) > 10)
        #expect(max(left, right) > 100 && min(left, right) < 100)
        // The layer's fill is inside the group.
        #expect(redFills(commands) == 1)
    }

    @Test func aTurnWithoutPerspectiveStaysAffine() {
        let window = window()
        let box = box(in: window)
        box.layer.transform = CATransform3DMakeRotation(.pi / 3, 0, 1, 0)
        let commands = render()
        #expect(projections(commands).isEmpty)
        // Seen flat, a card turned 60° about its vertical axis is half as wide about its centre.
        let concat = commands.compactMap { if case .concat(let t) = $0 { return t } else { return nil } }.first
        #expect(concat.map { abs($0.a - 0.5) < 1e-9 && abs($0.d - 1) < 1e-9 && abs($0.tx - 50) < 1e-9 } == true)
    }

    @Test func aSuperlayersSublayerTransformGivesItsSublayersPerspective() throws {
        let window = window()
        let container = UIView(frame: CGRect(x: 0, y: 0, width: 200, height: 200))
        window.addSubview(container)
        var perspective = CATransform3DIdentity
        perspective.m34 = -1 / 400
        container.layer.sublayerTransform = perspective
        let card = UIView(frame: CGRect(x: 50, y: 50, width: 100, height: 100))
        card.backgroundColor = UIColor(red: 1, green: 0, blue: 0, alpha: 1)
        container.addSubview(card)
        // No perspective of its own: the depth its turn gives it meets the container's.
        card.layer.transform = CATransform3DMakeRotation(.pi / 4, 0, 1, 0)
        let p = try #require(projections(render()).first)
        #expect(abs(height(p, atX: 50) - height(p, atX: 150)) > 10)
        // Without the turn, the card lies in the container's plane and draws flat.
        card.layer.transform = CATransform3DIdentity
        #expect(projections(render()).isEmpty)
    }

    @Test func aLayerSeenFromBehindIsLeftOutUnlessDoubleSided() {
        let window = window()
        let box = box(in: window)
        var perspective = CATransform3DIdentity
        perspective.m34 = -1 / 500
        box.layer.transform = CATransform3DRotate(perspective, .pi * 0.9, 0, 1, 0)
        #expect(redFills(render()) == 1)
        box.layer.isDoubleSided = false
        #expect(redFills(render()) == 0)
        // Flat too: a half turn with no perspective shows the back.
        box.layer.transform = CATransform3DMakeRotation(.pi, 0, 1, 0)
        #expect(redFills(render()) == 0)
        box.layer.isDoubleSided = true
        #expect(redFills(render()) == 1)
    }

    @Test func aLayerWhollyBehindTheEyeDrawsNothing() {
        let window = window()
        let box = box(in: window)
        var perspective = CATransform3DIdentity
        perspective.m34 = -1 / 100
        // Moved 200 points towards a viewer 100 points away, past them.
        box.layer.transform = CATransform3DConcat(CATransform3DMakeTranslation(0, 0, 200), perspective)
        #expect(redFills(render()) == 0)
        // Moved back from the eye, it draws, smaller.
        box.layer.transform = CATransform3DConcat(CATransform3DMakeTranslation(0, 0, -100), perspective)
        let commands = render()
        #expect(redFills(commands) == 1)
        let concat = commands.compactMap { if case .concat(let t) = $0 { return t } else { return nil } }.first
        #expect(concat.map { abs($0.a - 0.5) < 1e-9 } == true)
    }

    @Test func theMakeFunctionsBuildWhole3DTransforms() {
        let turn = CATransform3DMakeRotation(.pi / 2, 0, 1, 0)
        #expect(abs(turn.m11) < 1e-12 && abs(turn.m13 + 1) < 1e-12 && abs(turn.m31 - 1) < 1e-12)
        #expect(CATransform3DMakeRotation(0.3, 0, 0, -1) == CATransform3DMakeRotation(-0.3, 0, 0, 1))
        #expect(CATransform3DMakeRotation(0.3, 0, 0, 0) == CATransform3DIdentity)
        let flat = CATransform3DMakeRotation(0.3, 0, 0, 1)
        #expect(flat.affine == CGAffineTransform(rotationAngle: 0.3))
        let move = CATransform3DMakeTranslation(1, 2, 3)
        #expect(move.m41 == 1 && move.m42 == 2 && move.m43 == 3)
        let scale = CATransform3DMakeScale(2, 3, 4)
        #expect(scale.m11 == 2 && scale.m22 == 3 && scale.m33 == 4)
    }

    /// Issue 1318: zPosition moves a layer along z under its superlayer's perspective, so the
    /// eye sees it bigger nearer (w = 1 - z / 500) and smaller farther; alone it changes nothing.
    @Test func zPositionMovesALayerInDepthUnderPerspective() {
        func scale(at z: CGFloat, perspective: Bool = true) -> CGAffineTransform? {
            let window = window()
            let container = UIView(frame: CGRect(x: 0, y: 0, width: 200, height: 200))
            window.addSubview(container)
            if perspective {
                var p = CATransform3DIdentity
                p.m34 = -1 / 500
                container.layer.sublayerTransform = p
            }
            let card = UIView(frame: CGRect(x: 50, y: 50, width: 100, height: 100))
            card.backgroundColor = UIColor(red: 1, green: 0, blue: 0, alpha: 1)
            card.layer.zPosition = z
            container.addSubview(card)
            let commands = render()
            #expect(projections(commands).isEmpty)
            return commands.compactMap { if case .concat(let t) = $0 { return t } else { return nil } }.first
        }
        // Halfway to the eye: twice the size about the centre (100 × 100 becomes 200 × 200).
        let near = scale(at: 250)
        #expect(near.map { abs($0.a - 2) < 1e-9 && abs($0.d - 2) < 1e-9 && abs($0.tx + 100) < 1e-9 && abs($0.ty + 100) < 1e-9 } == true)
        // As far again behind the plane: half the size (50 × 50).
        let far = scale(at: -500)
        #expect(far.map { abs($0.a - 0.5) < 1e-9 && abs($0.d - 0.5) < 1e-9 && abs($0.tx - 50) < 1e-9 } == true)
        // At z = 0, or with no perspective above it, nothing is transformed.
        #expect(scale(at: 0) == nil)
        #expect(scale(at: 250, perspective: false) == nil)
    }
}
