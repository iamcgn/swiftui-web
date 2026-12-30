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

// A component key path replaces its part of the model's transform rather than adding to it
// (LayerTransform.decomposing, LayerKeyPath.split): the model is split into its scale, turns and
// translation first, as Core Animation splits it.
@Suite @MainActor struct ComponentReplacesModelPartTests {
    private func linear(_ keyPath: String, from: Double?, to: Double, held: Bool = true) -> CABasicAnimation {
        let animation = CABasicAnimation(keyPath: keyPath)
        animation.fromValue = from
        animation.toValue = to
        animation.duration = 1
        animation.timingFunction = CAMediaTimingFunction(name: .linear)
        if held {
            animation.fillMode = .forwards
            animation.isRemovedOnCompletion = false
        }
        return animation
    }

    @Test func aZTranslationReplacesTheModelsOwn() {
        let (scene, _, box) = animationScene()
        box.layer.transform = CATransform3DMakeTranslation(0, 0, 100)
        box.layer.add(linear("transform.translation.z", from: 100, to: 200), forKey: "lift")
        #expect(abs(shown(box).m43 - 100) < 1e-9, "\(shown(box))")
        _ = scene.advanceFrame(elapsed: 0.5)
        #expect(abs(shown(box).m43 - 150) < 1e-9, "\(shown(box))")
        _ = scene.advanceFrame(elapsed: 1)
        #expect(abs(shown(box).m43 - 200) < 1e-9, "\(shown(box))")
        #expect(box.layer.transform.m43 == 100)
    }

    @Test func aTurnWithNoStartGoesOnFromTheModelsTurn() {
        let (scene, _, box) = animationScene()
        box.layer.transform = CATransform3DMakeRotation(.pi / 2, 0, 0, 1)
        box.layer.add(linear("transform.rotation.z", from: nil, to: .pi), forKey: "turn")
        _ = scene.advanceFrame(elapsed: 0.5)
        let half = shown(box)
        #expect(abs(half.m11 - CGFloat(_cos(3 * Double.pi / 4))) < 1e-9 && abs(half.m12 - CGFloat(_sin(3 * Double.pi / 4))) < 1e-9, "\(half)")
        _ = scene.advanceFrame(elapsed: 1)
        #expect(abs(shown(box).m11 + 1) < 1e-9, "\(shown(box))")
    }

    @Test func oneScaleChangesAndTheRestOfTheModelStays() {
        let (scene, _, box) = animationScene()
        box.layer.transform = CATransform3DConcat(CATransform3DMakeScale(2, 2, 1), CATransform3DMakeTranslation(30, 0, 0))
        box.layer.add(linear("transform.scale.x", from: 1, to: 3), forKey: "stretch")
        _ = scene.advanceFrame(elapsed: 0.5)
        let half = shown(box)
        #expect(abs(half.m11 - 2) < 1e-9 && abs(half.m22 - 2) < 1e-9 && abs(half.m41 - 30) < 1e-9, "\(half)")
        _ = scene.advanceFrame(elapsed: 1)
        let end = shown(box)
        #expect(abs(end.m11 - 3) < 1e-9 && abs(end.m22 - 2) < 1e-9, "\(end)")
    }

    @Test func aByValueOnOneCoordinateLeavesTheOther() {
        let (scene, _, box) = animationScene()
        let nudge = CABasicAnimation(keyPath: "position.x")
        nudge.byValue = 50.0
        nudge.duration = 1
        nudge.timingFunction = CAMediaTimingFunction(name: .linear)
        box.layer.add(nudge, forKey: "nudge")
        _ = scene.advanceFrame(elapsed: 0.5)
        let point = box.layer.presented(.position, model: .point(box.layer.position)).point
        #expect(abs(point.x - 125) < 1e-9 && abs(point.y - 100) < 1e-9, "\(point)")
    }
}

@Suite struct TransformDecompositionTests {
    @Test func aScaledTurnedMovedMatrixSplitsIntoItsParts() {
        var m = CATransform3DMakeScale(2, 3, 4)
        m = CATransform3DConcat(m, CATransform3DMakeRotation(0.3, 1, 0, 0))
        m = CATransform3DConcat(m, CATransform3DMakeRotation(-0.4, 0, 1, 0))
        m = CATransform3DConcat(m, CATransform3DMakeRotation(1.1, 0, 0, 1))
        m = CATransform3DConcat(m, CATransform3DMakeTranslation(5, 6, 7))
        let split = LayerTransform.decomposing(m)
        let expected: [Double] = [0.3, -0.4, 1.1, 2, 3, 4, 5, 6, 7]
        #expect(split.base == CATransform3DIdentity)
        for (part, value) in zip(split.parts, expected) { #expect(abs(part - value) < 1e-9, "\(split.parts)") }
        let back = split.matrix
        let a = [back.m11, back.m12, back.m13, back.m21, back.m22, back.m23, back.m31, back.m32, back.m33, back.m41, back.m42, back.m43]
        let b = [m.m11, m.m12, m.m13, m.m21, m.m22, m.m23, m.m31, m.m32, m.m33, m.m41, m.m42, m.m43]
        for (x, y) in zip(a, b) { #expect(abs(x - y) < 1e-9) }
    }

    @Test func perspectiveStaysInTheBase() {
        var m = CATransform3DMakeTranslation(10, 0, 0)
        m.m34 = -1 / 500
        let split = LayerTransform.decomposing(m)
        #expect(split.base == m && split.parts == LayerTransform.identityParts)
    }

    @Test func aMirrorKeepsItsTurnsInTheBase() {
        let m = CATransform3DConcat(CATransform3DMakeScale(-1, 1, 1), CATransform3DMakeTranslation(4, 0, 0))
        let split = LayerTransform.decomposing(m)
        #expect(split.parts[LayerTransform.translationX] == 4 && split.base == CATransform3DMakeScale(-1, 1, 1))
    }

    /// What can't be split rebuilds as it was: the translation isn't run through the mirror,
    /// shear or right-angle turn kept in the base (issue 1358).
    @Test func aResidualBaseRebuildsItsTranslation() {
        var mirror = CATransform3DIdentity
        mirror.m11 = -1
        mirror.m41 = 100
        var shear = CATransform3DIdentity
        shear.m21 = 0.5
        shear.m41 = 10; shear.m42 = 20; shear.m43 = 30
        let quarter = CATransform3DConcat(CATransform3DMakeRotation(.pi / 2, 0, 1, 0), CATransform3DMakeTranslation(7, 8, 9))
        for m in [mirror, shear, quarter] {
            let split = LayerTransform.decomposing(m)
            let back = split.matrix
            let a = [back.m11, back.m12, back.m13, back.m21, back.m22, back.m23, back.m31, back.m32, back.m33, back.m41, back.m42, back.m43]
            let b = [m.m11, m.m12, m.m13, m.m21, m.m22, m.m23, m.m31, m.m32, m.m33, m.m41, m.m42, m.m43]
            for (x, y) in zip(a, b) { #expect(abs(x - y) < 1e-9, "\(back) from \(m)") }
        }
        // A translation set on the mirrored model lands where it says.
        let moved = LayerTransform.decomposing(mirror).setting(LayerTransform.translationX, to: 40).matrix
        #expect(moved.m11 == -1 && moved.m41 == 40, "\(moved)")
    }

    /// Perspective still comes after the parts, so a z translation set on it moves in depth.
    @Test func perspectiveStillComesAfterTheParts() {
        var p = CATransform3DIdentity
        p.m34 = -1 / 500
        let near = LayerTransform.decomposing(p).setting(LayerTransform.translationZ, to: 100).matrix
        #expect(near == CATransform3DConcat(CATransform3DMakeTranslation(0, 0, 100), p))
    }
}
