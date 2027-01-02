// UIScrollView's later members (Controls/UIScrollView.swift): iOS 17.4's bouncing per axis,
// contentAlignmentPoint, isScrollAnimating, isZoomAnimating and stopScrollingAndZooming();
// touchesShouldBegin and touchesShouldCancel with delaysContentTouches; iOS 17's keyboard
// scrolling. Modelled on Apple's documentation, not measured on a device.
import Testing
import UIKit
@testable import UIKitWebCore

@MainActor private final class ZoomTarget: NSObject, UIScrollViewDelegate {
    let view: UIView
    init(view: UIView) { self.view = view }
    func viewForZooming(in scrollView: UIScrollView) -> UIView? { view }
}

@MainActor private final class CountingView: UIView {
    var began = 0, ended = 0
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) { began += 1 }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { ended += 1 }
}

@MainActor private final class Withholding: UIScrollView {
    override func touchesShouldBegin(_ touches: Set<UITouch>, with event: UIEvent?, in view: UIView) -> Bool { false }
}

@MainActor private final class Cancelling: UIScrollView {
    override func touchesShouldCancel(in view: UIView) -> Bool { true }
}

@Suite(.serialized) @MainActor struct ScrollViewModernTests {
    private func scene() -> (UIKitScene, UIViewController) {
        let scene = UIKitScene.shared
        scene.removeAllWindows()
        scene.textEngine = try! Goldens.textEngine()
        scene.configureScreen(size: CGSize(width: 320, height: 400), scale: 2)
        let root = UIViewController()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 400))
        window.rootViewController = root
        window.makeKeyAndVisible()
        return (scene, root)
    }

    private func drag(_ scene: UIKitScene, from start: CGPoint, to end: CGPoint, at time: Double, hold: Double = 0) {
        scene.pointerDown(at: start, type: .touch, time: time)
        let mid = CGPoint(x: (start.x + end.x) / 2, y: (start.y + end.y) / 2)
        scene.pointerMoved(to: mid, time: time + hold + 0.05)
        scene.pointerMoved(to: end, time: time + hold + 0.1)
    }

    private func lift(_ scene: UIKitScene, at point: CGPoint, time: Double) {
        scene.pointerMoved(to: point, time: time)
        scene.pointerUp(at: point, time: time + 0.1)
        _ = scene.advanceFrame(elapsed: 2)
    }

    private func scroller(_ scroll: UIScrollView = UIScrollView(), in root: UIViewController, content: CGSize) -> UIScrollView {
        scroll.frame = CGRect(x: 0, y: 0, width: 320, height: 400)
        scroll.contentInsetAdjustmentBehavior = .never
        scroll.contentSize = content
        root.view.addSubview(scroll)
        return scroll
    }

    @Test func bouncingIsSetPerAxis() {
        let (scene, root) = scene()
        let scroll = scroller(in: root, content: CGSize(width: 320, height: 2000))
        scene.layout(in: CGSize(width: 320, height: 400))
        #expect(scroll.bounces && scroll.bouncesHorizontally && scroll.bouncesVertically)
        scroll.bouncesVertically = false
        #expect(scroll.bounces, "bounces reads true while either axis bounces")
        // Pulled down past the top, the content stays at the top: no rubber band.
        drag(scene, from: CGPoint(x: 160, y: 100), to: CGPoint(x: 160, y: 250), at: 0)
        #expect(scroll.contentOffset.y == 0)
        lift(scene, at: CGPoint(x: 160, y: 250), time: 0.7)
        scroll.bouncesVertically = true
        drag(scene, from: CGPoint(x: 160, y: 100), to: CGPoint(x: 160, y: 250), at: 3)
        #expect(scroll.contentOffset.y < 0, "with bouncing the pull stretches past the top")
        lift(scene, at: CGPoint(x: 160, y: 250), time: 3.7)
        scroll.bounces = false
        #expect(!scroll.bouncesHorizontally && !scroll.bouncesVertically && !scroll.bounces)
    }

    @Test func smallContentRestsAtTheAlignmentPoint() {
        let (scene, root) = scene()
        let scroll = scroller(in: root, content: CGSize(width: 200, height: 100))
        scene.layout(in: CGSize(width: 320, height: 400))
        #expect(scroll.contentOffset == .zero && scroll.contentAlignmentPoint == .zero)
        scroll.contentAlignmentPoint = CGPoint(x: 0.5, y: 0.5)
        #expect(scroll.contentOffset == CGPoint(x: -60, y: -150), "centred: half of the 120 and 300 pt to spare")
        scroll.contentAlignmentPoint = CGPoint(x: 1, y: 1)
        #expect(scroll.contentOffset == CGPoint(x: -120, y: -300))
        // Content longer than the scroll view on an axis scrolls there as usual.
        scroll.contentSize = CGSize(width: 200, height: 1000)
        scroll.setContentOffset(CGPoint(x: 0, y: 300), animated: false)
        #expect(scroll.contentOffset == CGPoint(x: -120, y: 300))
    }

    @Test func animationsReportAndStop() {
        let (scene, root) = scene()
        let scroll = scroller(in: root, content: CGSize(width: 320, height: 2000))
        scene.layout(in: CGSize(width: 320, height: 400))
        scroll.setContentOffset(CGPoint(x: 0, y: 1000), animated: true)
        _ = scene.advanceFrame(elapsed: 0.1)
        #expect(scroll.isScrollAnimating && !scroll.isZoomAnimating)
        let stopped = scroll.contentOffset.y
        #expect(stopped > 0 && stopped < 1000)
        scroll.stopScrollingAndZooming()
        #expect(!scroll.isScrollAnimating)
        _ = scene.advanceFrame(elapsed: 1)
        #expect(scroll.contentOffset.y == stopped)

        // A zoom in flight stops at the scale it reached.
        let content = UIView(frame: CGRect(x: 0, y: 0, width: 320, height: 400))
        let target = ZoomTarget(view: content)
        let zoomer = scroller(in: root, content: content.bounds.size)
        zoomer.addSubview(content)
        zoomer.delegate = target
        zoomer.maximumZoomScale = 4
        zoomer.setZoomScale(3, animated: true)
        _ = scene.advanceFrame(elapsed: 0.1)
        #expect(zoomer.isZoomAnimating)
        let scale = zoomer.zoomScale
        #expect(scale > 1 && scale < 3)
        zoomer.stopScrollingAndZooming()
        _ = scene.advanceFrame(elapsed: 1)
        #expect(!zoomer.isZoomAnimating && zoomer.zoomScale == scale)
    }

    @Test func aControlHeldBeforeTheDragKeepsItsTouch() {
        let (scene, root) = scene()
        let scroll = scroller(in: root, content: CGSize(width: 320, height: 2000))
        let button = UIButton(type: .system)
        button.frame = CGRect(x: 0, y: 0, width: 320, height: 300)
        scroll.addSubview(button)
        scene.layout(in: CGSize(width: 320, height: 400))
        #expect(scroll.touchesShouldCancel(in: button) == false && scroll.touchesShouldCancel(in: UIView()))

        // A quick drag starting on the button scrolls: the touch never reached the button.
        drag(scene, from: CGPoint(x: 160, y: 250), to: CGPoint(x: 160, y: 150), at: 0)
        #expect(scroll.contentOffset.y > 0)
        lift(scene, at: CGPoint(x: 160, y: 150), time: 0.7)
        scroll.setContentOffset(.zero, animated: false)

        // Resting on it first, the button keeps the touch and the content stays.
        drag(scene, from: CGPoint(x: 160, y: 250), to: CGPoint(x: 160, y: 150), at: 3, hold: 0.3)
        #expect(scroll.contentOffset.y == 0)
        lift(scene, at: CGPoint(x: 160, y: 150), time: 3.7)

        // With canCancelContentTouches off, even a plain view keeps a resting touch.
        let plain = CountingView(frame: CGRect(x: 0, y: 300, width: 320, height: 300))
        scroll.addSubview(plain)
        scroll.canCancelContentTouches = false
        drag(scene, from: CGPoint(x: 160, y: 350), to: CGPoint(x: 160, y: 310), at: 6, hold: 0.3)
        #expect(scroll.contentOffset.y == 0)
        lift(scene, at: CGPoint(x: 160, y: 310), time: 6.7)
        #expect(plain.began == 1 && plain.ended == 1)
    }

    @Test func subclassesDecideWhoGetsTheTouch() {
        let (scene, root) = scene()
        // touchesShouldCancel(in:) true: the drag takes even a button's resting touch.
        let cancelling = scroller(Cancelling(), in: root, content: CGSize(width: 320, height: 2000))
        let button = UIButton(type: .system)
        button.frame = CGRect(x: 0, y: 0, width: 320, height: 400)
        cancelling.addSubview(button)
        scene.layout(in: CGSize(width: 320, height: 400))
        drag(scene, from: CGPoint(x: 160, y: 250), to: CGPoint(x: 160, y: 150), at: 0, hold: 0.3)
        #expect(cancelling.contentOffset.y > 0)
        lift(scene, at: CGPoint(x: 160, y: 150), time: 0.7)
        cancelling.removeFromSuperview()

        // touchesShouldBegin false: the content never hears of the touch; the scroll view still scrolls.
        let withholding = scroller(Withholding(), in: root, content: CGSize(width: 320, height: 2000))
        let counting = CountingView(frame: CGRect(x: 0, y: 0, width: 320, height: 400))
        withholding.addSubview(counting)
        scene.layout(in: CGSize(width: 320, height: 400))
        scene.pointerDown(at: CGPoint(x: 160, y: 200), type: .touch, time: 3)
        scene.pointerUp(at: CGPoint(x: 160, y: 200), time: 3.05)
        #expect(counting.began == 0 && counting.ended == 0)
        drag(scene, from: CGPoint(x: 160, y: 250), to: CGPoint(x: 160, y: 150), at: 4)
        #expect(withholding.contentOffset.y > 0 && counting.began == 0)
        lift(scene, at: CGPoint(x: 160, y: 150), time: 4.7)
    }

    @Test func aHardwareKeyboardScrollsTheContent() {
        let (scene, root) = scene()
        let scroll = scroller(in: root, content: CGSize(width: 320, height: 2000))
        scene.layout(in: CGSize(width: 320, height: 400))
        func press(_ key: KeyEquivalent, _ modifiers: EventModifiers = []) -> Bool {
            let moved = scene.keyDown(KeyEvent(key: key, characters: key == .space ? " " : "", modifiers: modifiers))
            _ = scene.keyUp(KeyEvent(key: key, modifiers: modifiers))
            _ = scene.advanceFrame(elapsed: 1)
            return moved
        }
        #expect(press(.downArrow) && scroll.contentOffset.y == 40)
        #expect(press(.pageDown) && scroll.contentOffset.y == 400)
        #expect(press(.space) && scroll.contentOffset.y == 760)
        #expect(press(.space, .shift) && scroll.contentOffset.y == 400)
        #expect(press(.end) && scroll.contentOffset.y == 1600)
        #expect(!press(.downArrow), "at the end nothing moves, so the key is not taken")
        #expect(press(.upArrow, .command) && scroll.contentOffset.y == 0)
        scroll.allowsKeyboardScrolling = false
        #expect(!press(.pageDown) && scroll.contentOffset.y == 0)
        scroll.allowsKeyboardScrolling = true

        // While a field is being edited the keys stay with the text.
        let field = UITextField(frame: CGRect(x: 16, y: 16, width: 200, height: 34))
        scroll.addSubview(field)
        field.becomeFirstResponder()
        _ = press(.pageDown)
        #expect(scroll.contentOffset.y == 0)
        field.resignFirstResponder()
    }

    @Test func edgeEffectsAreKeptPerEdge() {
        let scroll = UIScrollView()
        #expect(scroll.topEdgeEffect.style == .automatic && !scroll.topEdgeEffect.isHidden)
        scroll.topEdgeEffect.style = .hard
        scroll.bottomEdgeEffect.isHidden = true
        #expect(scroll.topEdgeEffect.style == .hard && scroll.bottomEdgeEffect.isHidden)
        #expect(scroll.leftEdgeEffect.style == .automatic && !scroll.rightEdgeEffect.isHidden)
        #expect(scroll.topEdgeEffect === scroll.topEdgeEffect)
    }
}
