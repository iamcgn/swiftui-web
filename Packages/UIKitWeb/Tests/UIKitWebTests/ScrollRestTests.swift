// uk-scroll-rest (Controls/UIScrollView.swift): zooming with setZoomScale, zoom(to:) and a
// pinch about its centre with the delegate's callbacks, keyboardDismissMode on a drag (the iOS 16 modes included),
// scroll-to-top as a status bar tap, the indicator insets, and animated setContentOffset.
import Testing
import UIKit
import WebFoundation
@testable import UIKitWebCore

@MainActor private final class ScrollLog: NSObject, UIScrollViewDelegate {
    var offsets: [CGFloat] = []
    var ended = 0
    func scrollViewDidScroll(_ scrollView: UIScrollView) { offsets.append(scrollView.contentOffset.y) }
    func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) { ended += 1 }
}

@MainActor private final class Zoomer: NSObject, UIScrollViewDelegate {
    let view: UIView
    var zooms = 0
    var began = 0, ended: [CGFloat] = []
    var toTop = 0
    init(view: UIView) { self.view = view }
    func viewForZooming(in scrollView: UIScrollView) -> UIView? { view }
    func scrollViewDidZoom(_ scrollView: UIScrollView) { zooms += 1 }
    func scrollViewWillBeginZooming(_ scrollView: UIScrollView, with view: UIView?) { began += 1 }
    func scrollViewDidEndZooming(_ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat) { ended.append(scale) }
    func scrollViewDidScrollToTop(_ scrollView: UIScrollView) { toTop += 1 }
}

@Suite @MainActor struct ScrollRestTests {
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

    @Test func zoomingScalesTheDelegatesView() {
        let (scene, root) = scene()
        let scroll = UIScrollView(frame: CGRect(x: 0, y: 0, width: 200, height: 150))
        let content = UIView(frame: CGRect(x: 0, y: 0, width: 200, height: 150))
        let zoomer = Zoomer(view: content)
        scroll.delegate = zoomer
        scroll.minimumZoomScale = 0.5
        scroll.maximumZoomScale = 3
        scroll.addSubview(content)
        scroll.contentSize = content.bounds.size
        root.view.addSubview(scroll)
        scene.layout(in: CGSize(width: 320, height: 400))
        scroll.setZoomScale(2, animated: false)
        #expect(scroll.zoomScale == 2 && content.frame == CGRect(x: 0, y: 0, width: 400, height: 300) && scroll.contentSize == CGSize(width: 400, height: 300))
        #expect(zoomer.zooms == 1 && scroll.contentOffset == .zero)
        scroll.zoomScale = 5   // clamped to the maximum
        #expect(scroll.zoomScale == 3)
        scroll.zoom(to: CGRect(x: 50, y: 50, width: 100, height: 75), animated: false)
        #expect(scroll.zoomScale == 2 && scroll.contentOffset == CGPoint(x: 100, y: 100))
        // A pinch from 2 to 1 about (100, 75) keeps the content point under the fingers there.
        scene.pinch(.began, scale: 1, rotation: 0, at: CGPoint(x: 100, y: 75), time: 0)
        #expect(!scroll.isZooming)   // the recognizer begins once the fingers move
        scene.pinch(.changed, scale: 0.5, rotation: 0, at: CGPoint(x: 100, y: 75), time: 0.1)
        #expect(scroll.isZooming && zoomer.began == 1)
        #expect(scroll.zoomScale == 1 && content.frame.size == CGSize(width: 200, height: 150))
        #expect(scroll.contentOffset == .zero)   // (200, 175) / 2 − (100, 75) = (0, 12.5), clamped to the 150 pt content
        scene.pinch(.ended, scale: 0.5, rotation: 0, at: CGPoint(x: 100, y: 75), time: 0.2)
        #expect(!scroll.isZooming && zoomer.ended == [1])
        scroll.setZoomScale(0.5, animated: false)
        #expect(content.frame == CGRect(x: 0, y: 0, width: 100, height: 75) && scroll.contentSize == CGSize(width: 100, height: 75))
    }

    @Test func pinchesPastTheLimitsBounceBack() {
        let (scene, root) = scene()
        let scroll = UIScrollView(frame: CGRect(x: 0, y: 0, width: 200, height: 150))
        let content = UIView(frame: CGRect(x: 0, y: 0, width: 200, height: 150))
        let zoomer = Zoomer(view: content)
        scroll.delegate = zoomer
        scroll.minimumZoomScale = 0.5
        scroll.maximumZoomScale = 3
        scroll.addSubview(content)
        scroll.contentSize = content.bounds.size
        root.view.addSubview(scroll)
        scene.layout(in: CGSize(width: 320, height: 400))
        scroll.setZoomScale(2, animated: false)
        // Pinched to twice 2, the content stretches past 3 with resistance: 3 × √(4 / 3).
        scene.pinch(.began, scale: 1, rotation: 0, at: CGPoint(x: 100, y: 75), time: 0)
        scene.pinch(.changed, scale: 2, rotation: 0, at: CGPoint(x: 100, y: 75), time: 0.1)
        #expect(abs(scroll.zoomScale - 3 * (4.0 / 3).squareRoot()) < 0.001, "\(scroll.zoomScale)")
        scene.pinch(.ended, scale: 2, rotation: 0, at: CGPoint(x: 100, y: 75), time: 0.2)
        // Released, it springs back to the maximum about the fingers; the zoom ends on landing.
        #expect(scroll.isZoomBouncing && !scroll.isZooming && zoomer.ended.isEmpty)
        let before = zoomer.zooms
        _ = scene.advanceFrame(elapsed: 0.15)
        #expect(scroll.zoomScale > 3 && scroll.zoomScale < 3.46, "\(scroll.zoomScale)")
        _ = scene.advanceFrame(elapsed: 0.2)
        #expect(scroll.zoomScale == 3 && !scroll.isZoomBouncing && zoomer.ended == [3])
        #expect(zoomer.zooms == before + 2)
        // The point under the fingers, (50, 37.5) in the content, is back under them.
        #expect(scroll.contentOffset == CGPoint(x: 50, y: 37.5), "\(scroll.contentOffset)")
        #expect(content.frame.size == CGSize(width: 600, height: 450))
        // Without bouncesZoom the pinch stops at the limit and ends at once.
        scroll.bouncesZoom = false
        scene.pinch(.began, scale: 1, rotation: 0, at: CGPoint(x: 100, y: 75), time: 1)
        scene.pinch(.changed, scale: 0.1, rotation: 0, at: CGPoint(x: 100, y: 75), time: 1.1)
        #expect(scroll.zoomScale == 0.5)
        scene.pinch(.ended, scale: 0.1, rotation: 0, at: CGPoint(x: 100, y: 75), time: 1.2)
        #expect(!scroll.isZoomBouncing && zoomer.ended == [3, 0.5])
    }

    @Test func aZoomSetDuringABounceEndsTheBounce() {
        let (scene, root) = scene()
        let scroll = UIScrollView(frame: CGRect(x: 0, y: 0, width: 200, height: 150))
        let content = UIView(frame: CGRect(x: 0, y: 0, width: 200, height: 150))
        let zoomer = Zoomer(view: content)
        scroll.delegate = zoomer
        scroll.minimumZoomScale = 0.5
        scroll.maximumZoomScale = 3
        scroll.addSubview(content)
        scroll.contentSize = content.bounds.size
        root.view.addSubview(scroll)
        scene.layout(in: CGSize(width: 320, height: 400))
        scroll.setZoomScale(2, animated: false)
        func bounce(at time: Double) {
            scene.pinch(.began, scale: 1, rotation: 0, at: CGPoint(x: 100, y: 75), time: time)
            scene.pinch(.changed, scale: 2, rotation: 0, at: CGPoint(x: 100, y: 75), time: time + 0.1)
            scene.pinch(.ended, scale: 2, rotation: 0, at: CGPoint(x: 100, y: 75), time: time + 0.2)
            _ = scene.advanceFrame(elapsed: 0.1)
        }
        // A zoom set straight away mid-bounce: the bounce stops, and the pinch's zoom ends
        // where the bounce had got to.
        bounce(at: 0)
        #expect(scroll.isZoomBouncing && zoomer.ended.isEmpty)
        scroll.setZoomScale(1, animated: false)
        #expect(!scroll.isZoomBouncing && scroll.zoomScale == 1)
        #expect(zoomer.ended.count == 1 && zoomer.ended[0] > 3)
        _ = scene.advanceFrame(elapsed: 0.5)
        #expect(!scroll.isZoomBouncing && scroll.zoomScale == 1 && zoomer.ended.count == 1)
        // An animated one too: the new zoom runs to its end, and the bounce never comes back.
        scroll.setZoomScale(2, animated: false)
        bounce(at: 2)
        scroll.setZoomScale(1.5, animated: true)
        #expect(!scroll.isZoomBouncing && zoomer.ended.count == 2)
        _ = scene.advanceFrame(elapsed: 0.5)
        #expect(!scroll.isZoomBouncing && scroll.zoomScale == 1.5 && zoomer.ended.count == 2)
        // A pinch begun mid-bounce ends the old zoom before its own begins.
        scroll.setZoomScale(2, animated: false)
        bounce(at: 4)
        // (The recognizer begins once the fingers have moved.)
        scene.pinch(.began, scale: 1, rotation: 0, at: CGPoint(x: 100, y: 75), time: 4.5)
        scene.pinch(.changed, scale: 0.9, rotation: 0, at: CGPoint(x: 100, y: 75), time: 4.55)
        #expect(!scroll.isZoomBouncing && scroll.isZooming && zoomer.ended.count == 3, "\(scroll.isZoomBouncing) \(scroll.isZooming) \(zoomer.ended)")
        scene.pinch(.ended, scale: 0.9, rotation: 0, at: CGPoint(x: 100, y: 75), time: 4.6)
    }

    @Test func animatedZoomsMoveThereOverFrames() {
        let (scene, root) = scene()
        let scroll = UIScrollView(frame: CGRect(x: 0, y: 0, width: 200, height: 150))
        let content = UIView(frame: CGRect(x: 0, y: 0, width: 200, height: 150))
        let zoomer = Zoomer(view: content)
        scroll.delegate = zoomer
        scroll.minimumZoomScale = 0.5
        scroll.maximumZoomScale = 3
        scroll.addSubview(content)
        scroll.contentSize = content.bounds.size
        root.view.addSubview(scroll)
        scene.layout(in: CGSize(width: 320, height: 400))
        scroll.setZoomScale(2, animated: true)
        #expect(scroll.zoomScale == 1 && zoomer.zooms == 0)
        _ = scene.advanceFrame(elapsed: 0.1)
        #expect(scroll.zoomScale > 1 && scroll.zoomScale < 2 && zoomer.zooms == 1)
        _ = scene.advanceFrame(elapsed: 0.3)
        #expect(scroll.zoomScale == 2 && content.frame.size == CGSize(width: 400, height: 300) && zoomer.zooms == 2)
        #expect(zoomer.ended.isEmpty)   // only a pinch ends a zoom
        // zoom(to:) moves the scale and the offset together.
        scroll.zoom(to: CGRect(x: 50, y: 50, width: 100, height: 75), animated: true)
        _ = scene.advanceFrame(elapsed: 0.1)
        #expect(scroll.contentOffset.x > 0 && scroll.contentOffset.x < 100)
        _ = scene.advanceFrame(elapsed: 0.3)
        #expect(scroll.zoomScale == 2 && scroll.contentOffset == CGPoint(x: 100, y: 100))
    }

    @Test func animatedSetContentOffsetGlidesThere() {
        let (scene, root) = scene()
        let scroll = UIScrollView(frame: CGRect(x: 0, y: 0, width: 320, height: 400))
        scroll.contentSize = CGSize(width: 320, height: 2000)
        let log = ScrollLog()
        scroll.delegate = log
        root.view.addSubview(scroll)
        scene.layout(in: CGSize(width: 320, height: 400))

        scroll.setContentOffset(CGPoint(x: 0, y: 600), animated: true)
        // Nothing moves until frames run; then the content glides and lands once.
        #expect(scroll.contentOffset == .zero && log.ended == 0)
        _ = scene.advanceFrame(elapsed: 0.1)
        let early = scroll.contentOffset.y
        _ = scene.advanceFrame(elapsed: 0.1)
        let later = scroll.contentOffset.y
        #expect(early > 0 && later > early && later < 600)
        #expect(log.ended == 0)
        _ = scene.advanceFrame(elapsed: 0.2)
        #expect(scroll.contentOffset.y == 600 && log.ended == 1)
        #expect(log.offsets.count >= 3 && log.offsets.last == 600)
        // Already there: nothing animates and nothing is reported.
        scroll.setContentOffset(CGPoint(x: 0, y: 600), animated: true)
        _ = scene.advanceFrame(elapsed: 0.5)
        #expect(log.ended == 1)
        // The target is clamped to the content.
        scroll.setContentOffset(CGPoint(x: 0, y: 5000), animated: true)
        _ = scene.advanceFrame(elapsed: 0.5)
        #expect(scroll.contentOffset.y == 1600 && log.ended == 2)

        // An unanimated change stops a glide where it is told to go.
        scroll.setContentOffset(.zero, animated: true)
        _ = scene.advanceFrame(elapsed: 0.1)
        scroll.setContentOffset(CGPoint(x: 0, y: 300), animated: false)
        _ = scene.advanceFrame(elapsed: 0.5)
        #expect(scroll.contentOffset.y == 300 && log.ended == 2)

        // A finger on the content stops a glide short, with no landing reported.
        scroll.setContentOffset(CGPoint(x: 0, y: 1000), animated: true)
        _ = scene.advanceFrame(elapsed: 0.1)
        scene.pointerDown(at: CGPoint(x: 160, y: 200), type: .touch, time: 10)
        let stopped = scroll.contentOffset.y
        _ = scene.advanceFrame(elapsed: 0.5)
        scene.pointerUp(at: CGPoint(x: 160, y: 200), time: 10.05)
        #expect(stopped > 300 && stopped < 1000 && scroll.contentOffset.y == stopped && log.ended == 2)
    }

    @Test func interactiveDismissalWaitsForTheFingerToReachTheKeyboard() {
        let (scene, root) = scene()
        let scroll = UIScrollView(frame: CGRect(x: 0, y: 0, width: 320, height: 400))
        scroll.contentSize = CGSize(width: 320, height: 2000)
        scroll.keyboardDismissMode = .interactive
        #expect(UIScrollView.KeyboardDismissMode.onDragWithAccessory.rawValue == 3 && UIScrollView.KeyboardDismissMode.interactiveWithAccessory.rawValue == 4)
        let field = UITextField(frame: CGRect(x: 16, y: 16, width: 200, height: 34))
        scroll.addSubview(field)
        root.view.addSubview(scroll)
        scene.layout(in: CGSize(width: 320, height: 400))
        defer { scene.keyboardFrame = nil }

        // No on-screen keyboard (a desktop, a hardware keyboard): a drag leaves the editing alone.
        // (The drags start on the field: a press elsewhere ends its editing by itself.)
        field.becomeFirstResponder()
        scene.pointerDown(at: CGPoint(x: 100, y: 30), type: .touch, time: 0)
        scene.pointerMoved(to: CGPoint(x: 160, y: 200), time: 0.05)
        scene.pointerMoved(to: CGPoint(x: 160, y: 390), time: 0.1)
        scene.pointerMoved(to: CGPoint(x: 160, y: 390), time: 0.6)
        scene.pointerUp(at: CGPoint(x: 160, y: 390), time: 0.7)
        _ = scene.advanceFrame(elapsed: 1)
        #expect(field.isFirstResponder)

        // With the keyboard up, the field keeps editing while the finger stays above it…
        scroll.setContentOffset(.zero, animated: false)
        scene.keyboardFrame = CGRect(x: 0, y: 300, width: 320, height: 100)
        scene.pointerDown(at: CGPoint(x: 100, y: 30), type: .touch, time: 2)
        scene.pointerMoved(to: CGPoint(x: 160, y: 200), time: 2.05)
        scene.pointerMoved(to: CGPoint(x: 160, y: 290), time: 2.1)
        #expect(field.isFirstResponder)
        // …and stops as it reaches the keyboard.
        scene.pointerMoved(to: CGPoint(x: 160, y: 320), time: 2.15)
        #expect(!field.isFirstResponder)
        #expect(_WebStub.hasWarned("UIScrollView.KeyboardDismissMode.interactive"))
        scene.pointerMoved(to: CGPoint(x: 160, y: 320), time: 2.7)
        scene.pointerUp(at: CGPoint(x: 160, y: 320), time: 2.8)
        _ = scene.advanceFrame(elapsed: 1)

        // .onDragWithAccessory closes it as the drag starts, as .onDrag does.
        scroll.keyboardDismissMode = .onDragWithAccessory
        scroll.setContentOffset(.zero, animated: false)
        field.becomeFirstResponder()
        scene.pointerDown(at: CGPoint(x: 100, y: 30), type: .touch, time: 4)
        scene.pointerMoved(to: CGPoint(x: 100, y: 60), time: 4.05)
        #expect(!field.isFirstResponder)
        scene.pointerMoved(to: CGPoint(x: 100, y: 90), time: 4.1)
        scene.pointerMoved(to: CGPoint(x: 100, y: 90), time: 4.6)
        scene.pointerUp(at: CGPoint(x: 100, y: 90), time: 4.7)
    }

    @Test func dragsDismissTheKeyboardAndTapsScrollToTop() {
        let (scene, root) = scene()
        let scroll = UIScrollView(frame: CGRect(x: 0, y: 0, width: 320, height: 400))
        scroll.contentSize = CGSize(width: 320, height: 2000)
        scroll.keyboardDismissMode = .onDrag
        let field = UITextField(frame: CGRect(x: 16, y: 16, width: 200, height: 34))
        scroll.addSubview(field)
        root.view.addSubview(scroll)
        scene.layout(in: CGSize(width: 320, height: 400))
        field.becomeFirstResponder()
        #expect(field.isFirstResponder)
        scene.pointerDown(at: CGPoint(x: 160, y: 300), type: .touch, time: 0)
        scene.pointerMoved(to: CGPoint(x: 160, y: 250), time: 0.05)
        scene.pointerMoved(to: CGPoint(x: 160, y: 200), time: 0.1)
        #expect(!field.isFirstResponder && scroll.contentOffset.y > 0)
        scene.pointerMoved(to: CGPoint(x: 160, y: 200), time: 0.6)   // a still finger: no momentum
        scene.pointerUp(at: CGPoint(x: 160, y: 200), time: 0.7)
        scroll.setContentOffset(CGPoint(x: 0, y: 500), animated: false)

        // A status bar tap scrolls the frontmost scroll view to its top, unless told not to.
        let zoomer = Zoomer(view: UIView())
        scroll.delegate = zoomer
        #expect(scene.scrollToTop())
        _ = scene.advanceFrame(elapsed: 1)
        #expect(scroll.contentOffset.y == 0 && zoomer.toTop == 1)
        scroll.setContentOffset(CGPoint(x: 0, y: 500), animated: false)
        scroll.scrollsToTop = false
        #expect(!scene.scrollToTop() && scroll.contentOffset.y == 500)

        // Indicator insets replace the 3 pt margins on their edges (uikit/scroll/zoom).
        scroll.scrollsToTop = true
        scroll.verticalScrollIndicatorInsets = UIEdgeInsets(top: 10, left: 0, bottom: 10, right: 4)
        scroll.setContentOffset(CGPoint(x: 0, y: 100), animated: false)
        scene.layout(in: CGSize(width: 320, height: 400))
        let bar = scroll.verticalIndicator.frame
        #expect(bar.minX == 320 - 4 - 3 && bar.minY >= 100 + 10)
    }
}
