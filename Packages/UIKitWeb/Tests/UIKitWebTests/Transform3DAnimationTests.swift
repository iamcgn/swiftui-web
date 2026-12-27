// 3D transforms that animate (Layers/LayerTransformValue.swift): a running animation's
// transform keeps its depth and perspective, and a component key path (`transform.rotation.z`,
// `.rotation.y`, `.translation.z`, ...) interpolates its part as a number, so a spinner turns
// all the way round and a card flips through its edge in depth.
import Testing
import UIKit
@testable import UIKitWebCore

@MainActor private func animationScene() -> (UIKitScene, UIView, UIView) {
    let scene = UIKitScene.shared
    scene.removeAllWindows()
    scene.configureScreen(size: CGSize(width: 200, height: 200), scale: 2)
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 200, height: 200))
    let host = UIView(frame: window.bounds)
    window.addSubview(host)
    let box = UIView(frame: CGRect(x: 50, y: 50, width: 100, height: 100))
    box.backgroundColor = UIColor(red: 1, green: 0, blue: 0, alpha: 1)
    host.addSubview(box)
    window.makeKeyAndVisible()
    scene.layout(in: CGSize(width: 200, height: 200))
    return (scene, host, box)
}

@MainActor private func shown(_ view: UIView) -> CATransform3D {
    view.layer.presented(.transform, model: view.layer.modelValue(.transform)).transform3D
}

@MainActor private func projections() -> Int {
    UIKitScene.shared.layout(in: CGSize(width: 200, height: 200))
    return UIKitScene.shared.render(scale: 2, background: false).commands
        .filter { if case .beginProjection = $0 { return true } else { return false } }.count
}

@Suite @MainActor struct ComponentTransformAnimationTests {
    /// A spinner's turn from 0 to 2π goes all the way round: a quarter in it stands at a
    /// quarter turn, half way at a half turn (mixing the two equal matrices would never move).
    @Test func aFullTurnSpinsAllTheWayRound() {
        let (scene, _, box) = animationScene()
        let spin = CABasicAnimation(keyPath: "transform.rotation.z")
        spin.fromValue = 0.0
        spin.toValue = 2 * Double.pi
        spin.duration = 1
        spin.timingFunction = CAMediaTimingFunction(name: .linear)
        box.layer.add(spin, forKey: "spin")
        _ = scene.advanceFrame(elapsed: 0.25)
        let quarter = shown(box)
        #expect(abs(quarter.m11) < 1e-6 && abs(quarter.m12 - 1) < 1e-6, "\(quarter)")
        _ = scene.advanceFrame(elapsed: 0.25)
        let half = shown(box)
        #expect(abs(half.m11 + 1) < 1e-6 && abs(half.m12) < 1e-6, "\(half)")
    }

    /// A card's flip about y from 0 to π turns in depth: a quarter in, it is turned 45° (its
    /// depth term is there, not squashed flat), and under its superlayer's perspective it is
    /// drawn through a projection mid-flip.
    @Test func aFlipAboutYTurnsInDepth() {
        let (scene, host, box) = animationScene()
        var perspective = CATransform3DIdentity
        perspective.m34 = -1 / 500
        host.layer.sublayerTransform = perspective
        let flip = CABasicAnimation(keyPath: "transform.rotation.y")
        flip.fromValue = 0.0
        flip.toValue = Double.pi
        flip.duration = 1
        flip.timingFunction = CAMediaTimingFunction(name: .linear)
        box.layer.add(flip, forKey: "flip")
        _ = scene.advanceFrame(elapsed: 0.25)
        let turned = shown(box)
        let half = (0.5 as CGFloat).squareRoot()
        #expect(abs(turned.m11 - half) < 1e-6 && abs(abs(turned.m13) - half) < 1e-6, "\(turned)")
        #expect(projections() == 1)
    }

    /// A move along z from 0 to 250 under `m34 = -1/500`, held at its end: the layer stands 250
    /// in front, where it draws at twice its size.
    @Test func aTranslationAlongZIsKept() {
        let (scene, host, box) = animationScene()
        var perspective = CATransform3DIdentity
        perspective.m34 = -1 / 500
        host.layer.sublayerTransform = perspective
        let lift = CABasicAnimation(keyPath: "transform.translation.z")
        lift.fromValue = 0.0
        lift.toValue = 250.0
        lift.duration = 0.2
        lift.fillMode = .forwards
        lift.isRemovedOnCompletion = false
        box.layer.add(lift, forKey: "lift")
        _ = scene.advanceFrame(elapsed: 0.5)
        #expect(abs(shown(box).m43 - 250) < 1e-9)
        #expect(box.layer.transform == CATransform3DIdentity)   // the model stays
    }
}

@Suite @MainActor struct WholeTransformAnimationTests {
    /// A whole 3D transform with its own perspective, animated from identity: mid-way the
    /// presented transform still has its depth and perspective terms.
    @Test func aWhole3DTransformKeepsItsDepthWhileItAnimates() {
        let (scene, _, box) = animationScene()
        var target = CATransform3DIdentity
        target.m34 = -1 / 500
        target = CATransform3DRotate(target, .pi / 3, 0, 1, 0)
        let turn = CABasicAnimation(keyPath: "transform")
        turn.fromValue = CATransform3DIdentity
        turn.toValue = target
        turn.duration = 1
        turn.timingFunction = CAMediaTimingFunction(name: .linear)
        box.layer.add(turn, forKey: "turn")
        _ = scene.advanceFrame(elapsed: 0.5)
        let mid = shown(box)
        #expect(!CATransform3DIsAffine(mid))
        #expect(abs(mid.m34 - target.m34 / 2) < 1e-9 && abs(mid.m13 - target.m13 / 2) < 1e-9)
        #expect(projections() == 1)
    }

    /// A 3D transform set in an animation block animates in 3D too.
    @Test func anAnimationBlockCarriesA3DTransform() {
        let (scene, _, box) = animationScene()
        var target = CATransform3DIdentity
        target.m34 = -1 / 500
        target = CATransform3DRotate(target, .pi / 3, 0, 1, 0)
        UIView.animate(withDuration: 1, delay: 0, options: [.curveLinear], animations: {
            box.layer.transform = target
        })
        #expect(box.layer.transform == target)
        _ = scene.advanceFrame(elapsed: 0.5)
        let mid = shown(box)
        #expect(!CATransform3DIsAffine(mid) && abs(mid.m34 - target.m34 / 2) < 1e-9, "\(mid)")
        _ = scene.advanceFrame(elapsed: 0.6)
        #expect(shown(box) == target)
    }

    /// Affine transforms animate as they always did.
    @Test func affineTransformsAnimateAsBefore() {
        let (scene, _, box) = animationScene()
        UIView.animate(withDuration: 1, delay: 0, options: [.curveLinear], animations: {
            box.transform = CGAffineTransform(scaleX: 3, y: 3)
        })
        _ = scene.advanceFrame(elapsed: 0.5)
        let mid = box.layer.presented(.transform, model: .transform(.identity))
        if case .transform(let t) = mid { #expect(abs(t.a - 2) < 1e-6 && abs(t.d - 2) < 1e-6) } else { Issue.record("\(mid)") }
    }
}
