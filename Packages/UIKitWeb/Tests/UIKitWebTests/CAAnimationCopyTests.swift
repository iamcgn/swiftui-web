// What an animation is as an object (Layers/CAAnimation.swift): a layer adds a copy of it, so
// changing the original afterwards leaves the running one alone; copies keep their class,
// settings, delegate and tagged values; key-value coding reads and sets the timing by name and
// keeps any other key, as apps tag animations; the delegate is held strongly; the plain
// initializers exist; CATransaction reads and sets its properties by key; and animations,
// layers and emitter cells share CAMediaTiming.
import Testing
import UIKit
@testable import UIKitWebCore

@Suite(.drivenMediaClock) @MainActor struct CAAnimationCopyTests {
    final class Stops: CAAnimationDelegate {
        var stopped: [String] = []
        func animationDidStop(_ anim: CAAnimation, finished flag: Bool) {
            stopped.append("\(anim.value(forKey: "name") as? String ?? "?") \(flag)")
        }
    }

    private func setUp() -> (UIKitScene, CALayer) {
        let scene = UIKitScene.shared
        scene.removeAllWindows()
        scene.configureScreen(size: CGSize(width: 200, height: 200), scale: 2)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 200, height: 200))
        let box = UIView(frame: CGRect(x: 0, y: 0, width: 40, height: 40))
        window.addSubview(box)
        window.makeKeyAndVisible()
        scene.layout(in: CGSize(width: 200, height: 200))
        return (scene, box.layer)
    }

    private func x(_ layer: CALayer) -> CGFloat { layer.presented(.position, model: .point(layer.position)).point.x }

    @Test func aLayerAddsACopy() {
        let (scene, layer) = setUp()
        let slide = CABasicAnimation(keyPath: "position.x")
        slide.fromValue = 100
        slide.toValue = 200
        slide.duration = 1
        slide.timingFunction = CAMediaTimingFunction(name: .linear)
        layer.add(slide, forKey: "slide")
        // Changing the original after adding it changes nothing on the layer.
        slide.toValue = 900
        slide.duration = 10
        _ = scene.advanceFrame(elapsed: 0.5)
        #expect(abs(x(layer) - 150) < 0.5)
        let added = layer.animation(forKey: "slide") as? CABasicAnimation
        #expect(added !== slide && added?.duration == 1 && added?.toValue as? Int == 200)
    }

    @Test func copiesKeepTheirClassAndSettings() {
        let spring = CASpringAnimation(keyPath: "transform.scale")
        spring.stiffness = 300
        spring.damping = 20
        spring.toValue = 2
        spring.autoreverses = true
        spring.setValue("pop", forKey: "name")
        let springCopy = spring.copy() as? CASpringAnimation
        #expect(springCopy !== spring && springCopy?.stiffness == 300 && springCopy?.damping == 20)
        #expect(springCopy?.keyPath == "transform.scale" && springCopy?.toValue as? Int == 2 && springCopy?.autoreverses == true)
        #expect(springCopy?.value(forKey: "name") as? String == "pop")

        let hop = CAKeyframeAnimation(keyPath: "position.y")
        hop.values = [0, 20, 0]
        hop.keyTimes = [0, 0.3, 1]
        hop.calculationMode = .cubic
        let hopCopy = hop.copy() as? CAKeyframeAnimation
        #expect(hopCopy?.values?.count == 3 && hopCopy?.keyTimes == [0, 0.3, 1] && hopCopy?.calculationMode == .cubic)

        let fade = CATransition()
        fade.type = .push
        fade.subtype = .fromLeft
        let fadeCopy = fade.copy() as? CATransition
        #expect(fadeCopy?.type == .push && fadeCopy?.subtype == .fromLeft)

        let group = CAAnimationGroup()
        group.animations = [hop]
        group.duration = 2
        let groupCopy = group.copy() as? CAAnimationGroup
        #expect(groupCopy?.animations?.count == 1 && groupCopy?.duration == 2)
    }

    @Test func keyValueCodingTagsAndTimes() {
        let slide = CABasicAnimation()
        #expect(slide.keyPath == nil)
        slide.setValue("position.x", forKey: "keyPath")
        slide.setValue(0.4, forKey: "duration")
        slide.setValue(false, forKey: "removedOnCompletion")
        slide.setValue("card-7", forKey: "cardID")
        #expect(slide.keyPath == "position.x" && slide.duration == 0.4 && !slide.isRemovedOnCompletion)
        #expect(slide.value(forKey: "cardID") as? String == "card-7")
        #expect(slide.value(forKey: "duration") as? Double == 0.4)
        #expect(slide.value(forKey: "missing") == nil)
        #expect(CAAnimation.defaultValue(forKey: "speed") as? Float == 1)
    }

    @Test func theDelegateIsHeldAndTellsAnimationsApartByTag() {
        let (scene, layer) = setUp()
        for name in ["first", "second"] {
            let fade = CABasicAnimation(keyPath: "opacity")
            fade.fromValue = 0
            fade.toValue = 1
            fade.duration = 0.2
            fade.setValue(name, forKey: "name")
            // A delegate kept nowhere else: the animation holds it.
            fade.delegate = name == "first" ? Stops() : nil
            layer.add(fade, forKey: name)
        }
        let kept = layer.animation(forKey: "first")?.delegate as? Stops
        #expect(kept != nil)
        _ = scene.advanceFrame(elapsed: 0.5)
        #expect(kept?.stopped == ["first true"])
    }

    @Test func transactionsReadAndSetByKey() {
        CATransaction.begin()
        CATransaction.setValue(0.8, forKey: kCATransactionAnimationDuration)
        CATransaction.setValue(true, forKey: kCATransactionDisableActions)
        CATransaction.setValue("mine", forKey: "custom")
        #expect(CATransaction.animationDuration() == 0.8 && CATransaction.disableActions())
        #expect(CATransaction.value(forKey: kCATransactionAnimationDuration) as? Double == 0.8)
        #expect(CATransaction.value(forKey: "custom") as? String == "mine")
        CATransaction.lock()
        CATransaction.unlock()
        CATransaction.commit()
    }

    @Test func animationsLayersAndCellsShareMediaTiming() {
        let timed: [any CAMediaTiming] = [CABasicAnimation(keyPath: "opacity"), CALayer(), CAEmitterCell()]
        for item in timed { item.timeOffset = 0.25 }
        #expect(timed.allSatisfy { $0.timeOffset == 0.25 && $0.speed == 1 })
    }
}
