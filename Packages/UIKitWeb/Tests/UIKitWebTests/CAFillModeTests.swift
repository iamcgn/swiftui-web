// When a Core Animation shows and how long it stays (Layers/CAAnimation.swift): a beginTime in
// the layer's time (CACurrentMediaTime()'s, `layerMediaTime()` here) delays the start or, passed, starts part way; the
// model shows during the delay unless the fill mode is backwards or both; speed scales the
// clock; and an animation not removed on completion stays listed, showing its final value
// only when it fills forwards, with its delegate told once.
import Testing
import UIKit
@testable import UIKitWebCore

@Suite @MainActor struct CAFillModeTests {
    final class Stops: CAAnimationDelegate {
        var stops: [Bool] = []
        func animationDidStop(_ anim: CAAnimation, finished flag: Bool) { stops.append(flag) }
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

    private func slide(duration: Double = 1) -> CABasicAnimation {
        let slide = CABasicAnimation(keyPath: "position.x")
        slide.fromValue = 100
        slide.toValue = 200
        slide.duration = duration
        slide.timingFunction = CAMediaTimingFunction(name: .linear)
        return slide
    }

    @Test func aLaterBeginTimeShowsTheModelUntilItStarts() {
        let (scene, layer) = setUp()
        let later = slide()
        later.beginTime = layerMediaTime() + 0.5
        layer.add(later, forKey: "later")
        _ = scene.advanceFrame(elapsed: 0.25)
        #expect(x(layer) == 20, "\(x(layer))")   // the model: the delay hasn't run out
        _ = scene.advanceFrame(elapsed: 0.5)
        #expect(abs(x(layer) - 125) < 0.5, "\(x(layer))")   // a quarter of the way
    }

    @Test func fillingBackwardsShowsTheStartDuringTheDelay() {
        let (scene, layer) = setUp()
        for mode in [CAMediaTimingFillMode.backwards, .both] {
            layer.removeAllAnimations()
            let later = slide()
            later.beginTime = layerMediaTime() + 0.5
            later.fillMode = mode
            layer.add(later, forKey: "later")
            _ = scene.advanceFrame(elapsed: 0.25)
            #expect(x(layer) == 100, "\(mode.rawValue): \(x(layer))")
        }
    }

    @Test func aPassedBeginTimeStartsPartWay() {
        let before = layerMediaTime()
        let (_, layer) = setUp()
        // Half the time since `before` has gone by in an animation twice that long, as an app
        // staggering animations by subtracting from the current time has it.
        let now = layerMediaTime()
        let gone = min(0.5, (now - before) / 2)
        #expect(gone > 0)
        let started = slide(duration: 2 * gone)
        started.beginTime = now - gone
        layer.add(started, forKey: "started")
        // Wall-clock time passes between the reading and the add; it only adds to the offset.
        #expect(x(layer) >= 149.9 && x(layer) < 200, "\(x(layer))")
    }

    @Test func speedScalesTheClock() {
        let (scene, layer) = setUp()
        let fast = slide()
        fast.speed = 2
        let stops = Stops()
        fast.delegate = stops
        layer.add(fast, forKey: "fast")
        _ = scene.advanceFrame(elapsed: 0.25)
        #expect(abs(x(layer) - 150) < 0.01, "\(x(layer))")
        _ = scene.advanceFrame(elapsed: 0.3)
        #expect(x(layer) == 20 && stops.stops == [true])
    }

    @Test func notRemovedOnCompletionStaysListed() {
        let (scene, layer) = setUp()
        // Without a forwards fill, it shows the model once done, but stays on the layer.
        let kept = slide(duration: 0.2)
        kept.isRemovedOnCompletion = false
        let stops = Stops()
        kept.delegate = stops
        layer.add(kept, forKey: "kept")
        _ = scene.advanceFrame(elapsed: 0.5)
        #expect(x(layer) == 20)
        #expect(layer.animationKeys() == ["kept"] && layer.animation(forKey: "kept") === kept)
        #expect(stops.stops == [true])
        // Taking it off later tells the delegate nothing more: it finished already.
        layer.removeAnimation(forKey: "kept")
        #expect(layer.animationKeys() == nil && stops.stops == [true])

        // Filling forwards, it holds the end value until removed, again with one stop.
        let held = slide(duration: 0.2)
        held.isRemovedOnCompletion = false
        held.fillMode = .forwards
        let heldStops = Stops()
        held.delegate = heldStops
        layer.add(held, forKey: "held")
        _ = scene.advanceFrame(elapsed: 0.5)
        #expect(x(layer) == 200 && heldStops.stops == [true])
        layer.removeAnimation(forKey: "held")
        #expect(x(layer) == 20 && heldStops.stops == [true])

        // One removed while it runs is told it didn't finish.
        let cut = slide()
        let cutStops = Stops()
        cut.delegate = cutStops
        layer.add(cut, forKey: "cut")
        _ = scene.advanceFrame(elapsed: 0.25)
        layer.removeAnimation(forKey: "cut")
        #expect(cutStops.stops == [false])
    }
}
