// More layer keys animate (Layers/LayerAnimation.swift, Layers/CAAnimation.swift): a shape
// layer's dash phase, dash lengths and miter limit, a layer's zPosition, anchorPoint (and its
// x and y), contentsRect and shadowPath, and the bounds' origin and size; values may come boxed
// in NSValue and NSNumber, as Foundation-style code passes them. Modelled on Core Animation's
// documented behaviour, not measured.
import Testing
import UIKit
@testable import UIKitWebCore

@MainActor private func host(_ layer: CALayer) -> UIKitScene {
    let scene = UIKitScene.shared
    scene.removeAllWindows()
    scene.configureScreen(size: CGSize(width: 200, height: 200), scale: 2)
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 200, height: 200))
    window.makeKeyAndVisible()
    let view = UIView(frame: window.bounds)
    window.addSubview(view)
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    layer.frame = CGRect(x: 0, y: 0, width: 100, height: 100)
    view.layer.addSublayer(layer)
    CATransaction.commit()
    scene.layout(in: CGSize(width: 200, height: 200))
    _ = scene.render(scale: 2, background: false)
    return scene
}

@MainActor private func linear(_ keyPath: String, from: Any, to: Any) -> CABasicAnimation {
    let animation = CABasicAnimation(keyPath: keyPath)
    animation.duration = 1
    animation.timingFunction = CAMediaTimingFunction(name: .linear)
    animation.fromValue = from
    animation.toValue = to
    return animation
}

@MainActor private func shown(_ layer: CALayer, _ property: AnimatableProperty) -> AnimatableValue {
    layer.presented(property, model: layer.modelValue(property))
}

@MainActor private func strokes(_ scene: UIKitScene) -> [StrokeStyle] {
    scene.render(scale: 2, background: false).commands.compactMap { command in
        if case .strokePath(_, let style, _) = command { return style }
        return nil
    }
}

@MainActor private func dashedLine() -> CAShapeLayer {
    let shape = CAShapeLayer()
    shape.path = UIBezierPath(rect: CGRect(x: 10, y: 10, width: 80, height: 80)).cgPath
    shape.fillColor = nil
    shape.strokeColor = CGColor(red: 0, green: 0, blue: 0, alpha: 1)
    shape.lineDashPattern = [4, 4]
    return shape
}

@Suite @MainActor struct MoreAnimatableKeysTests {
    @Test func marchingAntsMoveTheDashPhase() {
        let shape = dashedLine()
        let scene = host(shape)
        shape.add(linear("lineDashPhase", from: 0, to: 8), forKey: "ants")
        _ = scene.advanceFrame(elapsed: 0.5)
        #expect(abs(shown(shape, .lineDashPhase).scalar - 4) < 0.01)
        let phase = strokes(scene).first?.dashPhase ?? -1
        #expect(abs(phase - 4) < 0.01, "\(phase)")
    }

    @Test func dashLengthsAndMiterLimitAnimate() {
        let shape = dashedLine()
        let scene = host(shape)
        shape.add(linear("lineDashPattern", from: [2, 2], to: [NSNumber(value: 6), NSNumber(value: 10)]), forKey: "dash")
        shape.add(linear("miterLimit", from: 2, to: 4), forKey: "miter")
        _ = scene.advanceFrame(elapsed: 0.5)
        #expect(shown(shape, .lineDashPattern).numbers == [4, 6])
        let style = strokes(scene).first
        #expect(style?.dash == [4, 6])
        #expect(abs((style?.miterLimit ?? 0) - 3) < 0.01)
        // The model keeps its own pattern once the animation is gone.
        _ = scene.advanceFrame(elapsed: 1.5)
        #expect(strokes(scene).first?.dash == [4, 4])
    }

    @Test func zPositionAndAnchorPointAnimate() {
        let layer = CALayer()
        let scene = host(layer)
        layer.add(linear("zPosition", from: 0, to: 20), forKey: "z")
        layer.add(linear("anchorPoint", from: CGPoint(x: 0, y: 0), to: CGPoint(x: 1, y: 1)), forKey: "anchor")
        _ = scene.advanceFrame(elapsed: 0.5)
        #expect(abs(shown(layer, .zPosition).scalar - 10) < 0.01)
        #expect(shown(layer, .anchorPoint).point == CGPoint(x: 0.5, y: 0.5))
        // One component of the anchor point keeps the model's other.
        layer.removeAllAnimations()
        layer.add(linear("anchorPoint.x", from: 0, to: 1), forKey: "x")
        _ = scene.advanceFrame(elapsed: 0.25)
        let anchor = shown(layer, .anchorPoint).point
        #expect(abs(anchor.x - 0.25) < 0.01 && anchor.y == 0.5, "\(anchor)")
    }

    /// Siblings paint back to front by their presented depth, so an animated zPosition changes
    /// which of two overlapping layers is on top part way through (issue 1423).
    @Test func anAnimatedZPositionReordersOverlappingSiblings() {
        let container = CALayer()
        let scene = host(container)
        let blue = CALayer(), red = CALayer()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        blue.frame = CGRect(x: 0, y: 0, width: 100, height: 100)
        blue.backgroundColor = CGColor(red: 0, green: 0, blue: 1, alpha: 1)
        red.frame = blue.frame
        red.backgroundColor = CGColor(red: 1, green: 0, blue: 0, alpha: 1)
        red.zPosition = 10
        container.addSublayer(red)
        container.addSublayer(blue)
        CATransaction.commit()
        _ = scene.render(scale: 2, background: false)
        red.add(linear("zPosition", from: -10, to: 10), forKey: "z")
        func lastPainted() -> String? {
            let fills = scene.render(scale: 2, background: false).commands.compactMap { command -> String? in
                guard case .fillRect(_, let color) = command, color.green == 0 else { return nil }
                if color.red == 1 && color.blue == 0 { return "red" }
                if color.blue == 1 && color.red == 0 { return "blue" }
                return nil
            }
            return fills.last
        }
        _ = scene.advanceFrame(elapsed: 0.25)
        #expect(lastPainted() == "blue", "red is at depth -5, behind blue at 0")
        _ = scene.advanceFrame(elapsed: 0.5)
        #expect(lastPainted() == "red", "red is at depth 5, in front of blue")
        // Equal presented depths keep the sublayers' order.
        red.removeAllAnimations()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        red.zPosition = 0
        CATransaction.commit()
        _ = scene.advanceFrame(elapsed: 0.1)
        #expect(lastPainted() == "blue", "added after red at the same depth")
    }

    @Test func aMovingAnchorPointMovesWhatIsPainted() {
        let layer = CALayer()
        layer.backgroundColor = CGColor(red: 1, green: 0, blue: 0, alpha: 1)
        let scene = host(layer)
        // Position (50, 50) with the anchor at the top left puts the layer's corner there.
        layer.add(linear("anchorPoint", from: CGPoint(x: 0, y: 0), to: CGPoint(x: 0, y: 0)), forKey: "anchor")
        _ = scene.advanceFrame(elapsed: 0.5)
        let rects = scene.render(scale: 2, background: false).commands.compactMap { command -> CGRect? in
            if case .fillRect(let rect, _) = command { return rect }
            return nil
        }
        #expect(rects.contains { $0.minX == 50 && $0.minY == 50 }, "\(rects)")
    }

    @Test func aSpriteSheetStepsThroughContentsRect() {
        let layer = CALayer()
        let scene = host(layer)
        let frames = CAKeyframeAnimation(keyPath: "contentsRect")
        frames.values = [CGRect(x: 0, y: 0, width: 0.25, height: 1), CGRect(x: 0.25, y: 0, width: 0.25, height: 1),
                         CGRect(x: 0.5, y: 0, width: 0.25, height: 1), CGRect(x: 0.75, y: 0, width: 0.25, height: 1)]
        frames.calculationMode = .discrete
        frames.duration = 1
        layer.add(frames, forKey: "walk")
        _ = scene.advanceFrame(elapsed: 0.7)
        #expect(shown(layer, .contentsRect).rect == CGRect(x: 0.5, y: 0, width: 0.25, height: 1))
    }

    @Test func boundsOriginAndSizeAnimateApart() {
        let layer = CALayer()
        let scene = host(layer)
        layer.add(linear("bounds.size", from: CGSize(width: 0, height: 0), to: CGSize(width: 40, height: 80)), forKey: "size")
        _ = scene.advanceFrame(elapsed: 0.5)
        #expect(shown(layer, .bounds).rect == CGRect(x: 0, y: 0, width: 20, height: 40))
        layer.removeAllAnimations()
        layer.add(linear("bounds.origin.y", from: 0, to: 30), forKey: "scroll")
        _ = scene.advanceFrame(elapsed: 0.5)
        #expect(shown(layer, .bounds).rect == CGRect(x: 0, y: 15, width: 100, height: 100))
    }

    @Test func boxedValuesAnimate() {
        let layer = CALayer()
        let scene = host(layer)
        layer.add(linear("position", from: NSValue(cgPoint: CGPoint(x: 0, y: 0)), to: NSValue(cgPoint: CGPoint(x: 100, y: 40))), forKey: "move")
        layer.add(linear("opacity", from: NSNumber(value: 0), to: NSNumber(value: 1)), forKey: "fade")
        layer.add(linear("bounds", from: NSValue(cgRect: CGRect(x: 0, y: 0, width: 10, height: 10)),
                         to: NSValue(cgRect: CGRect(x: 0, y: 0, width: 30, height: 10))), forKey: "grow")
        _ = scene.advanceFrame(elapsed: 0.5)
        #expect(shown(layer, .position).point == CGPoint(x: 50, y: 20))
        #expect(abs(shown(layer, .opacity).scalar - 0.5) < 0.01)
        #expect(shown(layer, .bounds).rect.width == 20)
        // A box of the wrong kind is no value: the animation names nothing to play.
        layer.removeAllAnimations()
        layer.add(linear("position", from: NSValue(cgRect: .zero), to: NSValue(cgRect: .zero)), forKey: "wrong")
        _ = scene.advanceFrame(elapsed: 0.5)
        #expect(shown(layer, .position).point == CGPoint(x: 50, y: 50))
    }

    @Test func shadowPathMorphs() {
        let layer = CALayer()
        layer.backgroundColor = CGColor(red: 1, green: 1, blue: 1, alpha: 1)
        layer.shadowOpacity = 1
        let scene = host(layer)
        let small = UIBezierPath(rect: CGRect(x: 0, y: 0, width: 20, height: 20)).cgPath
        let wide = UIBezierPath(rect: CGRect(x: 0, y: 0, width: 60, height: 20)).cgPath
        layer.add(linear("shadowPath", from: small, to: wide), forKey: "shadow")
        _ = scene.advanceFrame(elapsed: 0.5)
        #expect(shown(layer, .shadowPath).pathValue?.boundingRect.width == 40)
    }

    @Test func aShadowPathChangeShowsAtOnce() {
        // Path-valued properties get no implicit animation; an action still animates them.
        let layer = CALayer()
        layer.shadowOpacity = 1
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.shadowPath = UIBezierPath(rect: CGRect(x: 0, y: 0, width: 20, height: 20)).cgPath
        CATransaction.commit()
        let scene = host(layer)
        layer.shadowPath = UIBezierPath(rect: CGRect(x: 0, y: 0, width: 60, height: 20)).cgPath
        _ = scene.advanceFrame(elapsed: 0.1)
        #expect(shown(layer, .shadowPath).pathValue?.boundingRect.width == 60)
        let slow = CABasicAnimation(keyPath: "shadowPath")
        slow.duration = 1
        slow.timingFunction = CAMediaTimingFunction(name: .linear)
        layer.actions = ["shadowPath": slow]
        layer.shadowPath = UIBezierPath(rect: CGRect(x: 0, y: 0, width: 20, height: 20)).cgPath
        _ = scene.advanceFrame(elapsed: 0.5)
        let width = shown(layer, .shadowPath).pathValue?.boundingRect.width ?? 0
        #expect(abs(width - 40) < 0.5, "\(width)")
    }

    @Test func changesAnimateImplicitlyOnAStandaloneLayer() {
        let shape = dashedLine()
        let scene = host(shape)
        shape.zPosition = 40
        shape.lineDashPhase = 10
        _ = scene.advanceFrame(elapsed: 0.1)
        let z = shown(shape, .zPosition).scalar, phase = shown(shape, .lineDashPhase).scalar
        #expect(z > 0 && z < 40, "\(z)")
        #expect(phase > 0 && phase < 10, "\(phase)")
    }
}
