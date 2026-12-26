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
        let (_, layer) = setUp()
        // A quarter of a two-second animation has gone by, as an app staggering animations by
        // subtracting from the current time has it. The amount gone is fixed rather than taken
        // from how long the set-up took: on a busy runner the set-up can be quicker than the time
        // between reading the clock and adding the animation, and an animation as short as the
        // set-up then finished before it was looked at (PRs 1225 and 1228). The clock starts at
        // its first reading off Apple's platforms, so wait until it is past the amount gone.
        while layerMediaTime() < 0.6 {}
        let started = slide(duration: 2)
        started.beginTime = layerMediaTime() - 0.5
        layer.add(started, forKey: "started")
        // From 100 to 200 over two seconds, half a second in: 125. Wall-clock time passing
        // between the reading and the add only moves it further on.
        #expect(x(layer) >= 124.9 && x(layer) < 150, "\(x(layer))")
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
