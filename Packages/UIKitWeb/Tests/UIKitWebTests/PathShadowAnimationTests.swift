// A shape layer's path and a layer's shadow radius, offset and colour animate
// (Layers/LayerAnimation.swift, Layers/CAAnimation.swift): paths with the same elements move
// point by point, others show the start until the end; explicit animations take paths as the
// substrate's Path, a UIBezierPath or a CGPath, and the shadow changes animate implicitly on
// a standalone layer (a path changes at once unless an action animates it). Modelled on Core Animation's documented behaviour, not measured.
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

@MainActor private func linear(_ keyPath: String) -> CABasicAnimation {
    let animation = CABasicAnimation(keyPath: keyPath)
    animation.duration = 1
    animation.timingFunction = CAMediaTimingFunction(name: .linear)
    return animation
}

@MainActor private func shownPath(_ layer: CAShapeLayer) -> Path? {
    layer.presented(.path, model: .path(layer._path)).pathValue
}

@Suite @MainActor struct PathShadowAnimationTests {
    @Test func pathsWithTheSameElementsMovePointByPoint() {
        let small = Path(CGRect(x: 0, y: 0, width: 10, height: 10))
        let wide = Path(CGRect(x: 0, y: 0, width: 30, height: 10))
        let half = AnimatableValue.path(small).interpolated(to: .path(wide), 0.5).pathValue
        #expect(half?.boundingRect == CGRect(x: 0, y: 0, width: 20, height: 10))
        // A rectangle and an ellipse differ in their elements: the start shows until the end.
        let round = Path(ellipseIn: CGRect(x: 0, y: 0, width: 30, height: 30))
        #expect(AnimatableValue.interpolatedPath(small, round, 0.5) == nil)
        #expect(AnimatableValue.path(small).interpolated(to: .path(round), 0.5).pathValue == small)
        #expect(AnimatableValue.path(small).interpolated(to: .path(round), 1).pathValue == round)
    }

    @Test func anExplicitPathAnimationMorphsTheShape() {
        let shape = CAShapeLayer()
        let scene = host(shape)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        shape.path = UIBezierPath(rect: CGRect(x: 0, y: 0, width: 40, height: 40)).cgPath
        CATransaction.commit()
        let morph = linear("path")
        morph.fromValue = UIBezierPath(rect: CGRect(x: 0, y: 0, width: 20, height: 20)).cgPath
        morph.toValue = UIBezierPath(rect: CGRect(x: 0, y: 0, width: 40, height: 40))
        shape.add(morph, forKey: "morph")
        _ = scene.advanceFrame(elapsed: 0.5)
        let rect = shownPath(shape)?.boundingRect
        #expect(abs((rect?.width ?? 0) - 30) < 0.5, "\(String(describing: rect))")
        _ = scene.advanceFrame(elapsed: 1)
        #expect(shownPath(shape)?.boundingRect.width == 40)
        // The painted fill follows the presented path.
        let filled = scene.render(scale: 2, background: false).commands.contains { command in
            if case .fillPath(let path, _, _) = command { return path.boundingRect.width == 40 }
            return false
        }
        #expect(filled)
    }

    @Test func aPathChangeShowsAtOnce() {
        // Core Animation gives path-valued properties no implicit animation.
        let shape = CAShapeLayer()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        shape.path = UIBezierPath(rect: CGRect(x: 0, y: 0, width: 20, height: 20)).cgPath
        CATransaction.commit()
        let scene = host(shape)
        shape.path = UIBezierPath(rect: CGRect(x: 0, y: 0, width: 60, height: 20)).cgPath
        _ = scene.advanceFrame(elapsed: 0.1)
        #expect(shownPath(shape)?.boundingRect.width == 60)
        #expect(shape.action(forKey: "path") == nil)
    }

    @Test func aPathActionStillAnimatesTheChange() {
        let shape = CAShapeLayer()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        shape.path = UIBezierPath(rect: CGRect(x: 0, y: 0, width: 20, height: 20)).cgPath
        CATransaction.commit()
        let scene = host(shape)
        shape.actions = ["path": linear("path")]
        shape.path = UIBezierPath(rect: CGRect(x: 0, y: 0, width: 60, height: 20)).cgPath
        _ = scene.advanceFrame(elapsed: 0.5)
        let width = shownPath(shape)?.boundingRect.width ?? 0
        #expect(abs(width - 40) < 0.5, "\(width)")
    }

    @Test func shadowRadiusOffsetAndColourAnimate() {
        let layer = CALayer()
        layer.backgroundColor = CGColor(red: 1, green: 1, blue: 1, alpha: 1)
        layer.shadowOpacity = 1
        let scene = host(layer)
        let radius = linear("shadowRadius")
        radius.fromValue = 0
        radius.toValue = 10
        let offset = linear("shadowOffset")
        offset.fromValue = CGSize(width: 0, height: 0)
        offset.toValue = CGSize(width: 10, height: 20)
        let colour = linear("shadowColor")
        colour.fromValue = CGColor(red: 0, green: 0, blue: 0, alpha: 1)
        colour.toValue = CGColor(red: 1, green: 0, blue: 0, alpha: 1)
        layer.add(radius, forKey: "radius")
        layer.add(offset, forKey: "offset")
        layer.add(colour, forKey: "colour")
        _ = scene.advanceFrame(elapsed: 0.5)
        var shadow: (RGBA, CGFloat, CGSize)?
        for command in scene.render(scale: 2, background: false).commands {
            if case .beginShadow(let color, let blur, let shift) = command { shadow = (color, blur, shift) }
        }
        #expect(abs((shadow?.1 ?? 0) - 5) < 0.01, "\(String(describing: shadow))")
        #expect(abs((shadow?.2.width ?? 0) - 5) < 0.01 && abs((shadow?.2.height ?? 0) - 10) < 0.01)
        #expect(abs((shadow?.0.red ?? 0) - 0.5) < 0.01)
    }

    @Test func aShadowRadiusChangeAnimatesImplicitly() {
        let layer = CALayer()
        let scene = host(layer)
        layer.shadowRadius = 13
        _ = scene.advanceFrame(elapsed: 0.1)
        let shown = layer.presented(.shadowRadius, model: .scalar(13)).scalar
        #expect(shown > 3 && shown < 13, "\(shown)")
        #expect(LayerKeyPath("shadowOffset") != nil && LayerKeyPath("path") != nil && LayerKeyPath("shadowColor") != nil)
    }
}
