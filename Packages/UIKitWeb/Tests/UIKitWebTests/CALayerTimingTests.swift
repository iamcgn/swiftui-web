// Core Animation's clocks (Layers/LayerTiming.swift, CAAnimation.makeGroup): an animation's
// timeOffset starts its run part way and wraps round to the start, a speed of 0 holds it at
// that offset, and a layer's own speed, timeOffset and beginTime run every animation on it
// and its sublayers, so the usual pause and resume hold an animation and carry it on.
import Testing
import UIKit
@testable import UIKitWebCore

@Suite(.drivenMediaClock) @MainActor struct CALayerTimingTests {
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

    @Test func aTimeOffsetStartsPartWayAndWrapsRound() {
        let (scene, layer) = setUp()
        let slide = slide()
        slide.timeOffset = 0.25
        let stops = Stops()
        slide.delegate = stops
        layer.add(slide, forKey: "slide")
        #expect(abs(x(layer) - 125) < 0.01, "\(x(layer))")
        _ = scene.advanceFrame(elapsed: 0.5)
        #expect(abs(x(layer) - 175) < 0.01, "\(x(layer))")
        // Past the end of the track it starts again from the beginning: 0.9 s in is 0.15 s.
        _ = scene.advanceFrame(elapsed: 0.4)
        #expect(abs(x(layer) - 115) < 0.01, "\(x(layer))")
        #expect(stops.stops.isEmpty)
        // The run keeps its length: a second in all, then the model.
        _ = scene.advanceFrame(elapsed: 0.2)
        #expect(x(layer) == 20 && stops.stops == [true], "\(x(layer)) \(stops.stops)")
    }

    @Test func aSpeedOfZeroHoldsTheAnimationAtItsOffset() {
        let (scene, layer) = setUp()
        let held = slide()
        held.speed = 0
        held.timeOffset = 0.5
        let stops = Stops()
        held.delegate = stops
        layer.add(held, forKey: "held")
        #expect(abs(x(layer) - 150) < 0.01, "\(x(layer))")
        _ = scene.advanceFrame(elapsed: 5)
        #expect(abs(x(layer) - 150) < 0.01, "\(x(layer))")
        #expect(layer.animation(forKey: "held") != nil && stops.stops.isEmpty)
        layer.removeAnimation(forKey: "held")
        #expect(x(layer) == 20)
    }

    @Test func layerSpeedsRunTheirAnimations() {
        let (scene, layer) = setUp()
        layer.speed = 2
        layer.add(slide(), forKey: "slide")
        _ = scene.advanceFrame(elapsed: 0.25)
        #expect(abs(x(layer) - 150) < 0.01, "\(x(layer))")
        layer.removeAllAnimations()
        // The superlayer's speed multiplies in: half of twice is the scene's own pace.
        let window = try! #require(layer.superlayer)
        window.speed = 0.5
        layer.add(slide(), forKey: "slide")
        _ = scene.advanceFrame(elapsed: 0.5)
        #expect(abs(x(layer) - 150) < 0.01, "\(x(layer))")
        layer.removeAllAnimations()
        window.speed = 1
        layer.speed = 1
    }

    @Test func pausingAndResumingALayerHoldsAndCarriesOn() {
        let (scene, layer) = setUp()
        let stops = Stops()
        let slide = slide()
        slide.delegate = stops
        layer.add(slide, forKey: "slide")
        _ = scene.advanceFrame(elapsed: 0.25)
        #expect(abs(x(layer) - 125) < 0.01, "\(x(layer))")
        // The usual pause: the layer's clock stops where it stands.
        let paused = layer.convertTime(layerMediaTime(), from: nil)
        layer.speed = 0
        layer.timeOffset = paused
        _ = scene.advanceFrame(elapsed: 1)
        #expect(abs(x(layer) - 125) < 0.01, "\(x(layer))")
        #expect(abs(layer.convertTime(layerMediaTime(), from: nil) - paused) < 1e-9)
        // The usual resume: the clock runs again from the paused time.
        layer.speed = 1
        layer.timeOffset = 0
        layer.beginTime = 0
        layer.beginTime = layer.convertTime(layerMediaTime(), from: nil) - paused
        #expect(abs(layer.convertTime(layerMediaTime(), from: nil) - paused) < 0.01)
        #expect(abs(x(layer) - 125) < 0.01, "\(x(layer))")
        _ = scene.advanceFrame(elapsed: 0.25)
        #expect(abs(x(layer) - 150) < 0.01, "\(x(layer))")
        #expect(stops.stops.isEmpty)
        _ = scene.advanceFrame(elapsed: 0.6)
        #expect(x(layer) == 20 && stops.stops == [true], "\(x(layer)) \(stops.stops)")
    }

    @Test func eachViewInABlockRunsOnItsOwnLayersClock() {
        let (scene, first) = setUp()
        guard let window = first.view?.superview else { Issue.record("no window"); return }
        let a = UIView(frame: CGRect(x: 0, y: 50, width: 40, height: 40))
        let b = UIView(frame: CGRect(x: 0, y: 100, width: 40, height: 40))
        window.addSubview(a)
        window.addSubview(b)
        a.layer.speed = 2
        var finished = false
        UIView.animate(withDuration: 1, delay: 0, options: [.curveLinear], animations: {
            a.center.x += 100
            b.center.x += 100
        }, completion: { _ in finished = true })
        // A runs twice as fast as B, whichever changed first; neither takes the other's speed.
        _ = scene.advanceFrame(elapsed: 0.25)
        #expect(abs(x(a.layer) - 70) < 0.01 && abs(x(b.layer) - 45) < 0.01, "\(x(a.layer)) \(x(b.layer))")
        _ = scene.advanceFrame(elapsed: 0.5)
        #expect(abs(x(a.layer) - 120) < 0.01 && abs(x(b.layer) - 95) < 0.01, "\(x(a.layer)) \(x(b.layer))")
        // The block ends once the slower view has landed.
        #expect(!finished)
        _ = scene.advanceFrame(elapsed: 0.3)
        #expect(finished && x(b.layer) == 120)
        // A paused first view holds still without freezing the one after it.
        let c = UIView(frame: CGRect(x: 0, y: 0, width: 40, height: 40))
        let d = UIView(frame: CGRect(x: 0, y: 150, width: 40, height: 40))
        window.addSubview(c)
        window.addSubview(d)
        c.layer.speed = 0
        UIView.animate(withDuration: 1, delay: 0, options: [.curveLinear], animations: {
            c.center.x += 100
            d.center.x += 100
        })
        #expect(scene.advanceFrame(elapsed: 0.5))
        #expect(abs(x(c.layer) - 20) < 0.01 && abs(x(d.layer) - 70) < 0.01, "\(x(c.layer)) \(x(d.layer))")
        c.removeFromSuperview()
        d.removeFromSuperview()
    }

    @Test func timesConvertBetweenLayerClocks() {
        let (_, layer) = setUp()
        let window = try! #require(layer.superlayer)
        window.speed = 2
        window.beginTime = 1
        layer.timeOffset = 3
        // The box's time is the window's plus 3; the window's is twice the root's after 1.
        #expect(layer.convertTime(10, from: window) == 13)
        #expect(layer.convertTime(13, to: window) == 10)
        #expect(window.convertTime(6, from: nil) == 10)
        #expect(layer.convertTime(6, from: nil) == 13)
        #expect(layer.convertTime(13, to: nil) == 6)
        window.speed = 1
        window.beginTime = 0
        layer.timeOffset = 0
    }
}

// A negative speed runs an animation's own time backwards from its timeOffset (CAAnimation.makeGroup,
// UIViewAnimationGroup.playsBackwards): the usual reverse is a speed of -1 with a timeOffset of
// the duration, and the run ends when its time reaches the start.
@Suite(.drivenMediaClock) @MainActor struct NegativeAnimationSpeedTests {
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

    private func slide(speed: Float, timeOffset: Double) -> CABasicAnimation {
        let slide = CABasicAnimation(keyPath: "position.x")
        slide.fromValue = 100
        slide.toValue = 200
        slide.duration = 1
        slide.timingFunction = CAMediaTimingFunction(name: .linear)
        slide.speed = speed
        slide.timeOffset = timeOffset
        return slide
    }

    @Test func aSpeedOfMinusOneFromTheEndPlaysInReverse() {
        let (scene, layer) = setUp()
        let reverse = slide(speed: -1, timeOffset: 1)
        let stops = Stops()
        reverse.delegate = stops
        layer.add(reverse, forKey: "reverse")
        #expect(abs(x(layer) - 200) < 0.01, "\(x(layer))")
        _ = scene.advanceFrame(elapsed: 0.25)
        #expect(abs(x(layer) - 175) < 0.01, "\(x(layer))")
        _ = scene.advanceFrame(elapsed: 0.5)
        #expect(abs(x(layer) - 125) < 0.01, "\(x(layer))")
        #expect(stops.stops.isEmpty)
        // Back at the start it ends and the model shows again.
        _ = scene.advanceFrame(elapsed: 0.3)
        #expect(x(layer) == 20 && stops.stops == [true], "\(x(layer)) \(stops.stops)")
        #expect(layer.animation(forKey: "reverse") == nil)
    }

    @Test func aFasterReverseThatFillsBackwardsHoldsTheStart() {
        let (scene, layer) = setUp()
        let reverse = slide(speed: -2, timeOffset: 1)
        reverse.isRemovedOnCompletion = false
        reverse.fillMode = .backwards
        let stops = Stops()
        reverse.delegate = stops
        layer.add(reverse, forKey: "reverse")
        _ = scene.advanceFrame(elapsed: 0.25)
        #expect(abs(x(layer) - 150) < 0.01, "\(x(layer))")
        _ = scene.advanceFrame(elapsed: 0.5)
        #expect(abs(x(layer) - 100) < 0.01 && stops.stops == [true], "\(x(layer)) \(stops.stops)")
        #expect(layer.animation(forKey: "reverse") != nil)
    }

    @Test func aNegativeSpeedWithNoOffsetEndsAtOnce() {
        let (scene, layer) = setUp()
        let reverse = slide(speed: -1, timeOffset: 0)
        let stops = Stops()
        reverse.delegate = stops
        layer.add(reverse, forKey: "reverse")
        _ = scene.advanceFrame(elapsed: 0.01)
        #expect(x(layer) == 20 && stops.stops == [true], "\(x(layer)) \(stops.stops)")
    }

    @Test func anOffsetPastTheEndShowsTheModelUntilTheRunComesBack() {
        let (scene, layer) = setUp()
        let reverse = slide(speed: -1, timeOffset: 1.5)
        layer.add(reverse, forKey: "reverse")
        _ = scene.advanceFrame(elapsed: 0.25)
        #expect(x(layer) == 20, "\(x(layer))")
        _ = scene.advanceFrame(elapsed: 0.5)
        #expect(abs(x(layer) - 175) < 0.01, "\(x(layer))")
        layer.removeAllAnimations()
        // Filling forwards, the end shows while the time stands past it.
        let filled = slide(speed: -1, timeOffset: 1.5)
        filled.fillMode = .forwards
        layer.add(filled, forKey: "filled")
        _ = scene.advanceFrame(elapsed: 0.25)
        #expect(abs(x(layer) - 200) < 0.01, "\(x(layer))")
    }
}

// A layer's own negative speed (Layers/LayerTiming.swift): its local time runs backwards, so
// its animations play back. A running one goes back to its start, a finished one that holds
// its last frame plays back from its end, and back before its start an animation shows the
// model (or its first frame, filling backwards) and stays on the layer. Modelled on Core
// Animation's clock arithmetic, not measured.
@Suite(.drivenMediaClock) @MainActor struct NegativeLayerSpeedTests {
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

    private func slide() -> CABasicAnimation {
        let slide = CABasicAnimation(keyPath: "position.x")
        slide.fromValue = 100
        slide.toValue = 200
        slide.duration = 1
        slide.timingFunction = CAMediaTimingFunction(name: .linear)
        return slide
    }

    /// Turns the layer's clock to `speed` without a jump in its local time.
    private func turn(_ layer: CALayer, to speed: Float) {
        let now = layer.convertTime(layerMediaTime(), from: nil)
        let parent = layer.superlayer?.convertTime(layerMediaTime(), from: nil) ?? layerMediaTime()
        layer.speed = speed
        layer.timeOffset = now
        layer.beginTime = parent
    }

    @Test func aRunningAnimationTurnsBackWithItsLayer() {
        let (scene, layer) = setUp()
        let stops = Stops()
        let slide = slide()
        slide.delegate = stops
        layer.add(slide, forKey: "slide")
        _ = scene.advanceFrame(elapsed: 0.5)
        #expect(abs(x(layer) - 150) < 0.01, "\(x(layer))")
        turn(layer, to: -1)
        #expect(abs(layer.convertTime(layerMediaTime(), from: nil) - layer.timeOffset) < 0.01)
        #expect(abs(x(layer) - 150) < 0.01, "\(x(layer))")
        _ = scene.advanceFrame(elapsed: 0.25)
        #expect(abs(x(layer) - 125) < 0.01, "\(x(layer))")
        // Back before its start it shows the model, and stays on the layer unfinished.
        _ = scene.advanceFrame(elapsed: 0.5)
        #expect(x(layer) == 20, "\(x(layer))")
        #expect(layer.animation(forKey: "slide") != nil && stops.stops.isEmpty, "\(stops.stops)")
        // Turned forward again it plays from its start and ends as usual.
        turn(layer, to: 1)
        _ = scene.advanceFrame(elapsed: 0.5)
        #expect(abs(x(layer) - 150) < 0.01, "\(x(layer))")
        _ = scene.advanceFrame(elapsed: 0.6)
        #expect(x(layer) == 20 && stops.stops == [true], "\(x(layer)) \(stops.stops)")
    }

    @Test func aHeldAnimationPlaysBackFromItsEnd() {
        let (scene, layer) = setUp()
        let stops = Stops()
        let slide = slide()
        slide.isRemovedOnCompletion = false
        slide.fillMode = .both
        slide.delegate = stops
        layer.add(slide, forKey: "slide")
        _ = scene.advanceFrame(elapsed: 1)
        #expect(abs(x(layer) - 200) < 0.01 && stops.stops == [true], "\(x(layer)) \(stops.stops)")
        turn(layer, to: -1)
        _ = scene.advanceFrame(elapsed: 0.25)
        #expect(abs(x(layer) - 175) < 0.01, "\(x(layer))")
        _ = scene.advanceFrame(elapsed: 0.5)
        #expect(abs(x(layer) - 125) < 0.01, "\(x(layer))")
        // Filling backwards, its first frame holds once its time is back before the start.
        _ = scene.advanceFrame(elapsed: 0.5)
        #expect(abs(x(layer) - 100) < 0.01, "\(x(layer))")
        #expect(layer.animation(forKey: "slide") != nil && stops.stops == [true], "\(stops.stops)")
        // Nothing moves there, so the scene asks for no more frames for it.
        #expect(!scene.advanceAnimations(elapsed: 0.1))
    }

    @Test func twiceBackwardsIsForwards() {
        let (scene, layer) = setUp()
        let window = try! #require(layer.superlayer)
        window.speed = -1
        layer.speed = -1
        layer.add(slide(), forKey: "slide")
        _ = scene.advanceFrame(elapsed: 0.25)
        #expect(abs(x(layer) - 125) < 0.01, "\(x(layer))")
        layer.removeAllAnimations()
        window.speed = 1
        layer.speed = 1
    }

    @Test func aNewAnimationOnABackwardsLayerNeverStarts() {
        let (scene, layer) = setUp()
        layer.speed = -1
        let stops = Stops()
        let slide = slide()
        slide.delegate = stops
        layer.add(slide, forKey: "slide")
        _ = scene.advanceFrame(elapsed: 0.25)
        #expect(x(layer) == 20, "\(x(layer))")
        #expect(layer.animation(forKey: "slide") != nil && stops.stops.isEmpty)
        layer.removeAllAnimations()
        layer.speed = 1
    }

    @Test func aHeldAnimationRunsAgainWhenItsLayersTimeMovesBack() {
        let (scene, layer) = setUp()
        let stops = Stops()
        let slide = slide()
        slide.isRemovedOnCompletion = false
        slide.fillMode = .forwards
        slide.delegate = stops
        layer.add(slide, forKey: "slide")
        _ = scene.advanceFrame(elapsed: 1)
        #expect(abs(x(layer) - 200) < 0.01, "\(x(layer))")
        // Half a second back on the layer's clock: half way through the run again.
        layer.timeOffset = -0.5
        #expect(abs(x(layer) - 150) < 0.02, "\(x(layer))")
        _ = scene.advanceFrame(elapsed: 0.25)
        #expect(abs(x(layer) - 175) < 0.02, "\(x(layer))")
        _ = scene.advanceFrame(elapsed: 0.3)
        #expect(abs(x(layer) - 200) < 0.01 && stops.stops == [true], "\(x(layer)) \(stops.stops)")
    }
}
