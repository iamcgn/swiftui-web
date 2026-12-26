// Core Animation's clocks (Layers/LayerTiming.swift, CAAnimation.makeGroup): an animation's
// timeOffset starts its run part way and wraps round to the start, a speed of 0 holds it at
// that offset, and a layer's own speed, timeOffset and beginTime run every animation on it
// and its sublayers, so the usual pause and resume hold an animation and carry it on.
import Testing
import UIKit
@testable import UIKitWebCore

@Suite @MainActor struct CALayerTimingTests {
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
