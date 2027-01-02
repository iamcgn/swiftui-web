// CALayer.presentation() and model() (Layers/CALayer.swift), init(layer:) copying every
// property of a layer and its class, and a replicator layer's instance properties animating
// (Layers/CAReplicatorLayer.swift). Modelled on Core Animation's documented behaviour: a
// presentation layer is nil until the layer is committed, holds the values on screen while an
// animation runs, and answers its model layer.
import Testing
import UIKit
@testable import UIKitWebCore

@Suite @MainActor struct PresentationLayerTests {
    private func setUp() -> (UIKitScene, UIView) {
        let scene = UIKitScene.shared
        scene.removeAllWindows()
        scene.configureScreen(size: CGSize(width: 200, height: 200), scale: 2)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 200, height: 200))
        let box = UIView(frame: CGRect(x: 20, y: 20, width: 120, height: 120))
        window.addSubview(box)
        window.makeKeyAndVisible()
        scene.layout(in: CGSize(width: 200, height: 200))
        return (scene, box)
    }

    @Test func nilUntilTheLayerIsDrawn() {
        let (scene, box) = setUp()
        let layer = CALayer()
        layer.frame = CGRect(x: 0, y: 0, width: 10, height: 10)
        #expect(layer.presentation() == nil)
        box.layer.addSublayer(layer)
        _ = scene.render(scale: 2)
        #expect(layer.presentation() != nil)
    }

    @Test func theCopyHoldsTheModelAndAnswersIt() {
        let (scene, box) = setUp()
        let shape = CAShapeLayer()
        shape.frame = CGRect(x: 5, y: 6, width: 40, height: 30)
        shape.path = UIBezierPath(rect: CGRect(x: 0, y: 0, width: 40, height: 30)).cgPath
        shape.lineWidth = 4
        shape.strokeColor = UIColor.red.cgColor
        shape.lineCap = .round
        shape.cornerRadius = 7
        shape.shadowOpacity = 0.5
        shape.name = "ring"
        box.layer.addSublayer(shape)
        _ = scene.render(scale: 2)
        guard let shown = shape.presentation() else { Issue.record("no presentation layer"); return }
        // The same class, so a cast to the subclass works as on iOS.
        #expect(type(of: shown) == CAShapeLayer.self)
        #expect(shown !== shape)
        #expect(shown.frame == shape.frame)
        #expect(shown.lineWidth == 4)
        #expect(shown.lineCap == .round)
        #expect(shown.path?.boundingBox == CGRect(x: 0, y: 0, width: 40, height: 30))
        #expect(shown.cornerRadius == 7)
        #expect(shown.shadowOpacity == 0.5)
        #expect(shown.name == "ring")
        // The copy is outside the tree.
        #expect(shown.superlayer == nil)
        #expect(shown.model() === shape)
        #expect(shape.model() === shape)
    }

    @Test func initLayerCopiesEveryPropertyOfTheClass() {
        let gradient = CAGradientLayer()
        gradient.colors = [UIColor.red.cgColor, UIColor.blue.cgColor]
        gradient.locations = [0.2, 0.8]
        gradient.startPoint = CGPoint(x: 0, y: 0.5)
        gradient.type = .radial
        gradient.borderWidth = 3
        gradient.zPosition = 9
        gradient.masksToBounds = true
        let copy = CAGradientLayer(layer: gradient)
        #expect(copy.colors?.count == 2)
        #expect(copy.locations == [0.2, 0.8])
        #expect(copy.startPoint == CGPoint(x: 0, y: 0.5))
        #expect(copy.type == .radial)
        #expect(copy.borderWidth == 3)
        #expect(copy.zPosition == 9)
        #expect(copy.masksToBounds)

        let text = CATextLayer()
        text.string = "Hello"
        text.fontSize = 17
        text.isWrapped = true
        let textCopy = CATextLayer(layer: text)
        #expect(textCopy.string as? String == "Hello")
        #expect(textCopy.fontSize == 17)
        #expect(textCopy.isWrapped)
    }

    @Test func theCopyShowsARunningAnimationsValue() {
        let (scene, box) = setUp()
        let layer = CALayer()
        layer.frame = CGRect(x: 0, y: 0, width: 20, height: 20)
        box.layer.addSublayer(layer)
        _ = scene.render(scale: 2)
        let move = CABasicAnimation(keyPath: "position.x")
        move.fromValue = 0
        move.toValue = 100
        move.duration = 1
        move.timingFunction = CAMediaTimingFunction(name: .linear)
        layer.add(move, forKey: "move")
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 1
        fade.toValue = 0
        fade.duration = 1
        fade.timingFunction = CAMediaTimingFunction(name: .linear)
        layer.add(fade, forKey: "fade")
        _ = scene.advanceFrame(elapsed: 0.25)
        let shown = layer.presentation()
        #expect(abs((shown?.position.x ?? 0) - 25) < 0.5)
        #expect(abs(Double(shown?.opacity ?? 0) - 0.75) < 0.01)
        // The model keeps its own values.
        #expect(layer.position.x == 10)
        #expect(layer.opacity == 1)
        // Making the copy started no animation of its own.
        #expect(shown?.animationKeys() == nil)
        _ = scene.advanceFrame(elapsed: 1)
        #expect(layer.presentation()?.position.x == 10)
    }

    @Test func aViewAnimationShowsInThePresentationLayer() {
        let (scene, box) = setUp()
        _ = scene.render(scale: 2)
        UIView.animate(withDuration: 1, delay: 0, options: .curveLinear) {
            box.alpha = 0
        }
        _ = scene.advanceFrame(elapsed: 0.5)
        #expect(box.layer.opacity == 0)
        #expect(abs(Double(box.layer.presentation()?.opacity ?? -1) - 0.5) < 0.02)
    }
}

@Suite @MainActor struct ReplicatorLayerAnimationTests {
    private func setUp() -> (UIKitScene, UIView) {
        let scene = UIKitScene.shared
        scene.removeAllWindows()
        scene.configureScreen(size: CGSize(width: 200, height: 200), scale: 2)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 200, height: 200))
        window.makeKeyAndVisible()
        let host = UIView(frame: window.bounds)
        window.addSubview(host)
        return (scene, host)
    }

    /// The centres of the red rectangles filled, in drawing order, through the transforms in force.
    private func redCentres(_ commands: [DisplayCommand]) -> [CGPoint] {
        var current = CGAffineTransform.identity
        var saved: [CGAffineTransform] = []
        var centres: [CGPoint] = []
        for command in commands {
            switch command {
            case .save: saved.append(current)
            case .restore: current = saved.popLast() ?? .identity
            case .concat(let transform): current = transform.concatenating(current)
            case .fillRect(let rect, let color) where color.red == 1 && color.green == 0 && color.blue == 0:
                let placed = rect.applying(current)
                centres.append(CGPoint(x: placed.midX, y: placed.midY))
            default: break
            }
        }
        return centres
    }

    private func replicator() -> CAReplicatorLayer {
        let dot = CALayer()
        dot.frame = CGRect(x: 0, y: 0, width: 20, height: 20)
        dot.backgroundColor = CGColor(red: 1, green: 0, blue: 0, alpha: 1)
        let replicator = CAReplicatorLayer()
        replicator.frame = CGRect(x: 50, y: 50, width: 100, height: 100)
        replicator.addSublayer(dot)
        replicator.instanceCount = 2
        return replicator
    }

    @Test func instanceTransformAnimatesExplicitly() {
        let (scene, host) = setUp()
        let replicator = replicator()
        host.layer.addSublayer(replicator)
        _ = scene.render(scale: 2)
        let spread = CABasicAnimation(keyPath: "instanceTransform")
        spread.fromValue = CATransform3DIdentity
        spread.toValue = CATransform3DMakeTranslation(40, 0, 0)
        spread.duration = 1
        spread.timingFunction = CAMediaTimingFunction(name: .linear)
        replicator.add(spread, forKey: "spread")
        _ = scene.advanceFrame(elapsed: 0.5)
        let centres = redCentres(scene.render(scale: 2, background: false).commands)
        #expect(centres.count == 2)
        // The second copy is half way along its step.
        if centres.count == 2 { #expect(abs(centres[1].x - centres[0].x - 20) < 0.5) }
        // The model already holds nothing new: the animation is explicit.
        #expect(CATransform3DIsIdentity(replicator.instanceTransform))
    }

    @Test func instancePropertiesAnimateImplicitlyOnAStandaloneLayer() {
        let (scene, host) = setUp()
        let replicator = replicator()
        host.layer.addSublayer(replicator)
        _ = scene.render(scale: 2)
        CATransaction.begin()
        CATransaction.setAnimationDuration(1)
        CATransaction.setAnimationTimingFunction(CAMediaTimingFunction(name: .linear))
        replicator.instanceAlphaOffset = -0.5
        replicator.instanceDelay = 0.4
        CATransaction.commit()
        _ = scene.advanceFrame(elapsed: 0.5)
        let shown = replicator.presentation()
        #expect(abs(Double(shown?.instanceAlphaOffset ?? 0) + 0.25) < 0.02)
        #expect(abs((shown?.instanceDelay ?? 0) - 0.2) < 0.02)
        #expect(replicator.instanceAlphaOffset == -0.5)
        // The second copy fades by the offset shown now.
        #expect(abs(replicator.instanceColor(at: 1).alpha - 0.75) < 0.02)
    }

    #if canImport(ObjectiveC)
    @Test func instanceKeysReachTheProperties() {
        let replicator = CAReplicatorLayer()
        replicator.setValue(5, forKey: "instanceCount")
        replicator.setValue(0.1, forKey: "instanceDelay")
        replicator.setValue(CATransform3DMakeTranslation(3, 0, 0), forKey: "instanceTransform")
        replicator.setValue(Float(-0.2), forKey: "instanceBlueOffset")
        #expect(replicator.instanceCount == 5)
        #expect(replicator.instanceDelay == 0.1)
        #expect(replicator.instanceTransform.m41 == 3)
        #expect(replicator.instanceBlueOffset == -0.2)
        #expect(replicator.value(forKey: "instanceCount") as? Int == 5)
        let copy = CAReplicatorLayer(layer: replicator)
        #expect(copy.instanceCount == 5)
        #expect(copy.instanceBlueOffset == -0.2)
    }
    #endif

    @Test func initLayerCopiesTheInstanceProperties() {
        let replicator = CAReplicatorLayer()
        replicator.instanceCount = 5
        replicator.instanceBlueOffset = -0.2
        replicator.instanceTransform = CATransform3DMakeTranslation(3, 0, 0)
        let copy = CAReplicatorLayer(layer: replicator)
        #expect(copy.instanceCount == 5)
        #expect(copy.instanceBlueOffset == -0.2)
        #expect(copy.instanceTransform.m41 == 3)
    }
}

/// CAPropertyAnimation.isCumulative: each repeat carries on from where the one before ended.
@Suite @MainActor struct CumulativeAnimationTests {
    private func setUp() -> (UIKitScene, CALayer) {
        let scene = UIKitScene.shared
        scene.removeAllWindows()
        scene.configureScreen(size: CGSize(width: 200, height: 200), scale: 2)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 200, height: 200))
        window.makeKeyAndVisible()
        let layer = CALayer()
        layer.frame = CGRect(x: 0, y: 0, width: 20, height: 20)
        window.layer.addSublayer(layer)
        _ = scene.render(scale: 2)
        return (scene, layer)
    }

    @Test func repeatsCarryOnFromTheLastEnd() {
        let (scene, layer) = setUp()
        let step = CABasicAnimation(keyPath: "position.x")
        step.fromValue = 0
        step.toValue = 50
        step.duration = 1
        step.repeatCount = 3
        step.isCumulative = true
        step.timingFunction = CAMediaTimingFunction(name: .linear)
        layer.add(step, forKey: "step")
        _ = scene.advanceFrame(elapsed: 0.5)
        #expect(abs((layer.presentation()?.position.x ?? 0) - 25) < 0.5)
        _ = scene.advanceFrame(elapsed: 1)
        #expect(abs((layer.presentation()?.position.x ?? 0) - 75) < 0.5)
        _ = scene.advanceFrame(elapsed: 1)
        #expect(abs((layer.presentation()?.position.x ?? 0) - 125) < 0.5)
    }

    @Test func withoutCumulativeEachRepeatStartsOver() {
        let (scene, layer) = setUp()
        let step = CABasicAnimation(keyPath: "position.x")
        step.fromValue = 0
        step.toValue = 50
        step.duration = 1
        step.repeatCount = 3
        step.timingFunction = CAMediaTimingFunction(name: .linear)
        layer.add(step, forKey: "step")
        _ = scene.advanceFrame(elapsed: 1.5)
        #expect(abs((layer.presentation()?.position.x ?? 0) - 25) < 0.5)
    }

    @Test func aCumulativeHalfTurnTurnsOnRound() {
        let (scene, layer) = setUp()
        let spin = CABasicAnimation(keyPath: "transform.rotation.z")
        spin.fromValue = 0
        spin.toValue = Double.pi
        spin.duration = 1
        spin.repeatCount = 2
        spin.isCumulative = true
        spin.timingFunction = CAMediaTimingFunction(name: .linear)
        layer.add(spin, forKey: "spin")
        _ = scene.advanceFrame(elapsed: 1.5)
        // A turn and a half: three quarters of the way round past a half turn.
        let shown = layer.presentation()?.transform ?? CATransform3DIdentity
        #expect(abs(Double(shown.m11)) < 0.01)
        #expect(abs(Double(shown.m12) + 1) < 0.01)
    }
}

#if canImport(ObjectiveC)
/// A layer subclass's own defaults, read by key-value coding for a key never set.
private final class GlowLayer: CALayer {
    override class func defaultValue(forKey key: String) -> Any? {
        key == "glow" ? 0.5 : super.defaultValue(forKey: key)
    }
}

@Suite @MainActor struct LayerDefaultValueTests {
    @Test func anUnsetKeyReadsTheClassDefault() {
        let layer = GlowLayer()
        #expect(layer.value(forKey: "glow") as? Double == 0.5)
        layer.setValue(0.9, forKey: "glow")
        #expect(layer.value(forKey: "glow") as? Double == 0.9)
        #expect(CALayer.defaultValue(forKey: "glow") == nil)
        #expect(layer.shouldArchiveValue(forKey: "glow"))
    }
}
#endif

/// Keyframes through paths follow the spline in the cubic modes, as numbers and points do.
@Suite @MainActor struct CubicPathKeyframeTests {
    private func line(to y: CGFloat) -> CGPath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 0, y: 0))
        path.addLine(to: CGPoint(x: 100, y: y))
        return path
    }

    private func endY(_ shape: CAShapeLayer) -> CGFloat? {
        guard case .line(let p)? = shape.presented(.path, model: shape.modelValue(.path)).pathValue?.elements.last else { return nil }
        return p.y
    }

    private func animate(_ mode: CAAnimationCalculationMode) -> CGFloat? {
        let scene = UIKitScene.shared
        scene.removeAllWindows()
        scene.configureScreen(size: CGSize(width: 200, height: 200), scale: 2)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 200, height: 200))
        window.makeKeyAndVisible()
        let shape = CAShapeLayer()
        shape.frame = CGRect(x: 0, y: 0, width: 100, height: 100)
        shape.path = line(to: 0)
        window.layer.addSublayer(shape)
        _ = scene.render(scale: 2)
        let bend = CAKeyframeAnimation(keyPath: "path")
        bend.values = [line(to: 0), line(to: 100), line(to: 0)]
        bend.keyTimes = [0, 0.5, 1]
        bend.duration = 1
        bend.calculationMode = mode
        shape.add(bend, forKey: "bend")
        _ = scene.advanceFrame(elapsed: 0.25)
        return endY(shape)
    }

    @Test func theCubicModeCurvesThroughThePaths() {
        // Catmull–Rom half way through the first span: 56.25, where a straight line gives 50.
        #expect(abs((animate(.cubic) ?? 0) - 56.25) < 0.5)
        #expect(abs((animate(.linear) ?? 0) - 50) < 0.5)
    }
}
