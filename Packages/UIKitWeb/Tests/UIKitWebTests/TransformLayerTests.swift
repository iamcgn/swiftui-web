// CATransformLayer (Layers/CATransformLayer.swift): a transform layer draws nothing of its
// own, keeps its sublayers in its 3D space (each meets the perspective above on its own rather
// than being flattened into the transform layer's plane) and draws them back to front by depth.
import Testing
import UIKit
@testable import UIKitWebCore

@MainActor private func hostWindow() -> (UIWindow, UIView) {
    UIKitScene.shared.removeAllWindows()
    UIKitScene.shared.configureScreen(size: CGSize(width: 200, height: 200), scale: 2)
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 200, height: 200))
    window.makeKeyAndVisible()
    let host = UIView(frame: window.bounds)
    window.addSubview(host)
    return (window, host)
}

@MainActor private func render() -> [DisplayCommand] {
    UIKitScene.shared.layout(in: CGSize(width: 200, height: 200))
    return UIKitScene.shared.render(scale: 2, background: false).commands
}

/// The colours of the rectangles filled, in drawing order: "red" and "blue".
private func fillOrder(_ commands: [DisplayCommand]) -> [String] {
    commands.map(\.description).compactMap { line in
        guard line.hasPrefix("fillRect") else { return nil }
        if line.contains("#FF0000") { return "red" }
        if line.contains("#0000FF") { return "blue" }
        return nil
    }
}

@MainActor private func face(_ red: CGFloat, _ blue: CGFloat, z: CGFloat) -> CALayer {
    let layer = CALayer()
    layer.frame = CGRect(x: 0, y: 0, width: 100, height: 100)
    layer.backgroundColor = CGColor(red: red, green: 0, blue: blue, alpha: 1)
    layer.zPosition = z
    return layer
}

@Suite @MainActor struct TransformLayerDepthTests {
    /// Two faces 50 in front of and behind the middle: the nearer is drawn last. Turned half
    /// round, the transform layer brings the other face to the front; a plain layer sorts its
    /// sublayers by zPosition alone, whichever way it is turned.
    @Test func sublayersAreDrawnBackToFrontByDepth() {
        let (_, host) = hostWindow()
        let holder = CATransformLayer()
        holder.frame = CGRect(x: 50, y: 50, width: 100, height: 100)
        holder.addSublayer(face(1, 0, z: 50))    // red, in front
        holder.addSublayer(face(0, 1, z: -50))   // blue, behind
        host.layer.addSublayer(holder)
        #expect(fillOrder(render()) == ["blue", "red"])
        // Set without an implicit animation (one would show the turn flat as it runs).
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        holder.transform = CATransform3DMakeRotation(.pi, 0, 1, 0)
        CATransaction.commit()
        #expect(fillOrder(render()) == ["red", "blue"])

        let plain = CALayer()
        plain.frame = holder.frame
        plain.addSublayer(face(1, 0, z: 50))
        plain.addSublayer(face(0, 1, z: -50))
        holder.removeFromSuperlayer()
        plain.transform = CATransform3DMakeRotation(.pi, 0, 1, 0)
        host.layer.addSublayer(plain)
        #expect(fillOrder(render()) == ["blue", "red"])
    }

    /// Under its superlayer's perspective, a turned transform layer's sublayers each get their
    /// own projection; a plain layer draws them flattened inside its one projection.
    @Test func eachSublayerMeetsThePerspectiveOnItsOwn() {
        let (_, host) = hostWindow()
        var perspective = CATransform3DIdentity
        perspective.m34 = -1 / 500
        host.layer.sublayerTransform = perspective
        func projections(_ commands: [DisplayCommand]) -> Int {
            commands.filter { if case .beginProjection = $0 { return true } else { return false } }.count
        }
        let holder = CATransformLayer()
        holder.frame = CGRect(x: 50, y: 50, width: 100, height: 100)
        holder.addSublayer(face(1, 0, z: 20))
        holder.addSublayer(face(0, 1, z: -20))
        holder.transform = CATransform3DMakeRotation(.pi / 3, 0, 1, 0)
        host.layer.addSublayer(holder)
        let inDepth = render()
        #expect(projections(inDepth) == 2)
        #expect(Set(fillOrder(inDepth)) == ["red", "blue"])

        holder.removeFromSuperlayer()
        let plain = CALayer()
        plain.frame = holder.frame
        plain.addSublayer(face(1, 0, z: 20))
        plain.addSublayer(face(0, 1, z: -20))
        plain.transform = CATransform3DMakeRotation(.pi / 3, 0, 1, 0)
        host.layer.addSublayer(plain)
        #expect(projections(render()) == 1)
    }

    /// A transform layer's own looks are not drawn, and it has no area to take a hit.
    @Test func aTransformLayerHasNothingOfItsOwn() {
        let (_, host) = hostWindow()
        let holder = CATransformLayer()
        holder.frame = CGRect(x: 50, y: 50, width: 100, height: 100)
        holder.backgroundColor = CGColor(red: 0, green: 1, blue: 0, alpha: 1)
        holder.borderWidth = 2
        holder.borderColor = CGColor(red: 0, green: 1, blue: 0, alpha: 1)
        let small = face(1, 0, z: 0)
        small.frame = CGRect(x: 0, y: 0, width: 50, height: 50)
        holder.addSublayer(small)
        host.layer.addSublayer(holder)
        let commands = render().map(\.description)
        #expect(!commands.contains { $0.contains("#00FF00") })
        #expect(fillOrder(render()) == ["red"])
        // Points given in the superlayer's coordinates.
        #expect(holder.hitTest(CGPoint(x: 60, y: 60)) === small)
        #expect(holder.hitTest(CGPoint(x: 125, y: 125)) == nil)
    }
}

/// A transform layer's opacity goes to each sublayer on its own, not to one group over them all.
@Suite @MainActor struct TransformLayerOpacityTests {
    private func groups(_ commands: [DisplayCommand]) -> [String] {
        // The faces' fills (red and blue) and the groups around them.
        commands.map(\.description).filter { $0.hasPrefix("beginGroup") || ($0.hasPrefix("fillRect") && ($0.contains("#FF0000") || $0.contains("#0000FF"))) }
            .map { $0.hasPrefix("fillRect") ? "fill" : $0 }
    }

    @Test func eachFaceTakesTheTransformLayersOpacity() {
        let (_, host) = hostWindow()
        let holder = CATransformLayer()
        holder.frame = CGRect(x: 50, y: 50, width: 100, height: 100)
        holder.opacity = 0.5
        holder.addSublayer(face(0, 1, z: -10))
        let front = face(1, 0, z: 10)
        front.opacity = 0.5
        holder.addSublayer(front)
        host.layer.addSublayer(holder)
        #expect(groups(render()) == ["beginGroup(opacity: 0.5)", "fill", "beginGroup(opacity: 0.25)", "fill"], "\(groups(render()))")
    }

    @Test func anOpaqueTransformLayerAddsNoGroup() {
        let (_, host) = hostWindow()
        let holder = CATransformLayer()
        holder.frame = CGRect(x: 50, y: 50, width: 100, height: 100)
        holder.addSublayer(face(1, 0, z: 0))
        host.layer.addSublayer(holder)
        #expect(groups(render()) == ["fill"])
    }
}

/// Points convert through a transform layer in depth, as it is drawn: a face standing 250 in
/// front under `m34 = -1/500` is twice its size in its host, and takes touches across all of it.
@Suite @MainActor struct TransformLayerConversionTests {
    private func scene(z: CGFloat) -> (UIView, CATransformLayer, CALayer) {
        let (_, host) = hostWindow()
        var perspective = CATransform3DIdentity
        perspective.m34 = -1 / 500
        host.layer.sublayerTransform = perspective
        let holder = CATransformLayer()
        holder.frame = host.bounds
        let card = face(1, 0, z: z)
        card.position = CGPoint(x: 100, y: 100)
        holder.addSublayer(card)
        host.layer.addSublayer(holder)
        return (host, holder, card)
    }

    @Test func aFaceInFrontConvertsAtItsDrawnSize() {
        let (host, _, card) = scene(z: 250)
        let left = card.convert(CGPoint(x: 0, y: 50), to: host.layer)
        let right = card.convert(CGPoint(x: 100, y: 50), to: host.layer)
        #expect(abs(left.x) < 1e-6 && abs(right.x - 200) < 1e-6, "\(left) \(right)")
        let back = card.convert(CGPoint(x: 200, y: 100), from: host.layer)
        #expect(abs(back.x - 100) < 1e-6 && abs(back.y - 50) < 1e-6, "\(back)")
    }

    @Test func aFaceInThePlaneConvertsAsItIs() {
        let (host, _, card) = scene(z: 0)
        let left = card.convert(CGPoint(x: 0, y: 50), to: host.layer)
        let right = card.convert(CGPoint(x: 100, y: 50), to: host.layer)
        #expect(abs(left.x - 50) < 1e-6 && abs(right.x - 150) < 1e-6, "\(left) \(right)")
    }

    @Test func aFaceInFrontTakesTouchesWhereItIsDrawn() {
        let (_, holder, card) = scene(z: 250)
        #expect(holder.hitTest(CGPoint(x: 190, y: 100)) === card)
        let (_, flatHolder, _) = scene(z: 0)
        #expect(flatHolder.hitTest(CGPoint(x: 190, y: 100)) == nil)
    }

    @Test func theNearerOfTwoOverlappingFacesTakesTheTouch() {
        let (_, host) = hostWindow()
        let holder = CATransformLayer()
        holder.frame = CGRect(x: 50, y: 50, width: 100, height: 100)
        let near = face(1, 0, z: 20)
        let far = face(0, 1, z: -20)
        holder.addSublayer(near)
        holder.addSublayer(far)
        host.layer.addSublayer(holder)
        #expect(holder.hitTest(CGPoint(x: 100, y: 100)) === near)
    }
}
