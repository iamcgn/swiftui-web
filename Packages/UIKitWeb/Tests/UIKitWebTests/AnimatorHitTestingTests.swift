// Touches and a property animator's views (Layers/PropertyAnimator.swift, Views/UIView.swift):
// by default a touch finds an animating view where it shows mid-animation; with
// isManualHitTestingEnabled, where its model is, as for any view; with isUserInteractionEnabled
// false the animated views take no touches until the animator ends. A view whose size animates
// takes touches within the size it shows.
import Testing
import UIKit
@testable import UIKitWebCore

@Suite @MainActor struct AnimatorHitTestingTests {
    private func setUp() -> (UIKitScene, UIWindow, UIView) {
        let scene = UIKitScene.shared
        scene.removeAllWindows()
        scene.configureScreen(size: CGSize(width: 320, height: 200), scale: 2)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 200))
        let box = UIView(frame: CGRect(x: 0, y: 0, width: 40, height: 40))
        window.addSubview(box)
        window.makeKeyAndVisible()
        scene.layout(in: CGSize(width: 320, height: 200))
        return (scene, window, box)
    }

    /// Slides the box from x 0 to x 200 over a second, linearly, and runs it half way: it
    /// shows at x 100…140 while its model is at 200…240.
    private func slideHalfWay(_ scene: UIKitScene, _ box: UIView, configure: (UIViewPropertyAnimator) -> Void = { _ in }) -> UIViewPropertyAnimator {
        let animator = UIViewPropertyAnimator(duration: 1, curve: .linear) { box.frame.origin.x = 200 }
        configure(animator)
        animator.startAnimation()
        _ = scene.advanceFrame(elapsed: 0.5)
        return animator
    }

    @Test func touchesFindAnAnimatingViewWhereItShows() {
        let (scene, window, box) = setUp()
        let animator = slideHalfWay(scene, box)
        #expect(window.hitTest(CGPoint(x: 120, y: 20), with: nil) === box)
        #expect(window.hitTest(CGPoint(x: 220, y: 20), with: nil) !== box)
        // A point inside the box comes out in its own coordinates, where it shows.
        let child = UIView(frame: CGRect(x: 20, y: 0, width: 20, height: 40))
        box.addSubview(child)
        #expect(window.hitTest(CGPoint(x: 130, y: 20), with: nil) === child)
        #expect(window.hitTest(CGPoint(x: 110, y: 20), with: nil) === box)
        // Once it ends, the model's place is where it is (x 210 is in the box, left of the child).
        _ = scene.advanceFrame(elapsed: 0.6)
        #expect(animator.state == .inactive)
        #expect(window.hitTest(CGPoint(x: 210, y: 20), with: nil) === box)
        #expect(window.hitTest(CGPoint(x: 230, y: 20), with: nil) === child)
        #expect(window.hitTest(CGPoint(x: 120, y: 20), with: nil) === window)
    }

    @Test func manualHitTestingUsesTheModel() {
        let (scene, window, box) = setUp()
        let animator = slideHalfWay(scene, box) { $0.isManualHitTestingEnabled = true }
        #expect(window.hitTest(CGPoint(x: 220, y: 20), with: nil) === box)
        #expect(window.hitTest(CGPoint(x: 120, y: 20), with: nil) !== box)
        // Turned back off while running, touches follow the view again.
        animator.isManualHitTestingEnabled = false
        #expect(window.hitTest(CGPoint(x: 120, y: 20), with: nil) === box)
    }

    @Test func turningInteractionOffLetsTouchesPassUntilItEnds() {
        let (scene, window, box) = setUp()
        let animator = slideHalfWay(scene, box) { $0.isUserInteractionEnabled = false }
        #expect(window.hitTest(CGPoint(x: 120, y: 20), with: nil) === window)
        #expect(window.hitTest(CGPoint(x: 220, y: 20), with: nil) === window)
        // Paused, it still holds them off; finished, the view takes touches again.
        animator.pauseAnimation()
        #expect(window.hitTest(CGPoint(x: 120, y: 20), with: nil) === window)
        animator.startAnimation()
        _ = scene.advanceFrame(elapsed: 0.6)
        #expect(window.hitTest(CGPoint(x: 220, y: 20), with: nil) === box)
    }

    @Test func aGrowingViewTakesTouchesWithinTheSizeItShows() {
        // From 40 to 240 wide over a second, half way it shows 140 wide while its model is 240.
        let (scene, window, box) = setUp()
        let animator = UIViewPropertyAnimator(duration: 1, curve: .linear) { box.frame.size.width = 240 }
        animator.startAnimation()
        _ = scene.advanceFrame(elapsed: 0.5)
        #expect(abs(box.hitTestBounds.width - 140) < 0.5)
        #expect(window.hitTest(CGPoint(x: 120, y: 20), with: nil) === box)
        #expect(window.hitTest(CGPoint(x: 180, y: 20), with: nil) === window)
        #expect(box.point(inside: CGPoint(x: 180, y: 20), with: nil) == false)
        // With manual hit testing the model's size counts.
        animator.isManualHitTestingEnabled = true
        #expect(window.hitTest(CGPoint(x: 180, y: 20), with: nil) === box)
        animator.isManualHitTestingEnabled = false
        _ = scene.advanceFrame(elapsed: 0.6)
        #expect(animator.state == .inactive)
        #expect(window.hitTest(CGPoint(x: 220, y: 20), with: nil) === box)
    }

    @Test func aShrinkingViewTakesTouchesWithinTheSizeItShows() {
        let (scene, window, box) = setUp()
        box.frame.size.width = 240
        let animator = UIViewPropertyAnimator(duration: 1, curve: .linear) { box.frame.size.width = 40 }
        animator.startAnimation()
        _ = scene.advanceFrame(elapsed: 0.5)
        #expect(window.hitTest(CGPoint(x: 120, y: 20), with: nil) === box)
        #expect(window.hitTest(CGPoint(x: 160, y: 20), with: nil) === window)
        _ = scene.advanceFrame(elapsed: 0.6)
        #expect(animator.state == .inactive)
        #expect(window.hitTest(CGPoint(x: 120, y: 20), with: nil) === window)
    }

    @Test func blockAnimationsKeepHitTestingTheModel() {
        // UIView.animate's views are hit-tested where their models are, as before.
        let (scene, window, box) = setUp()
        UIView.animate(withDuration: 1, delay: 0, options: [.curveLinear, .allowUserInteraction], animations: { box.frame.origin.x = 200 })
        _ = scene.advanceFrame(elapsed: 0.5)
        #expect(window.hitTest(CGPoint(x: 220, y: 20), with: nil) === box)
    }
}
