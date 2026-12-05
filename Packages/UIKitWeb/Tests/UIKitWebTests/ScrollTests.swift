// UIScrollView momentum (Controls/UIScrollView.swift): a pan that ends with velocity carries the
// content on the scene's clock, decelerating at UIKit's rate, and stops at the edge or below a
// floor; a touch on the content stops it.
import Testing
import UIKit
@testable import UIKitWebCore

@Suite @MainActor struct ScrollTests {
    final class Log: NSObject, UIScrollViewDelegate {
        var events: [String] = []
        func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) { events.append("endDrag \(decelerate)") }
        func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) { events.append("endDecelerate") }
    }

    private func scrollView() -> (UIScrollView, Log) {
        let scene = UIKitScene.shared
        scene.removeAllWindows()
        scene.configureScreen(size: CGSize(width: 200, height: 300), scale: 2)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 200, height: 300))
        let scroll = UIScrollView(frame: window.bounds)
        scroll.contentSize = CGSize(width: 200, height: 2000)
        let log = Log()
        scroll.delegate = log
        window.addSubview(scroll)
        window.makeKeyAndVisible()
        scene.layout(in: CGSize(width: 200, height: 300))
        return (scroll, log)
    }

    @Test func aFlickCarriesTheContentAndDecelerates() {
        let (scroll, log) = scrollView()
        let scene = UIKitScene.shared
        // A quick upward drag of 100 pt over 0.1 s.
        scene.pointerDown(at: CGPoint(x: 100, y: 200), type: .touch, time: 0)
        scene.pointerMoved(to: CGPoint(x: 100, y: 150), time: 0.05)
        scene.pointerMoved(to: CGPoint(x: 100, y: 100), time: 0.1)
        scene.pointerUp(at: CGPoint(x: 100, y: 100), time: 0.1)
        #expect(scroll.contentOffset.y == 100)
        #expect(scroll.isDecelerating)
        #expect(scene.isAnimating)
        #expect(log.events == ["endDrag true"])
        // Momentum keeps the content moving, slower each frame.
        _ = scene.advanceFrame(elapsed: 0.1)
        let afterFirst = scroll.contentOffset.y
        #expect(afterFirst > 100)
        _ = scene.advanceFrame(elapsed: 0.1)
        let afterSecond = scroll.contentOffset.y
        #expect(afterSecond - afterFirst < afterFirst - 100)
        // It stops eventually and the delegate hears.
        for _ in 0..<100 where scroll.isDecelerating { _ = scene.advanceFrame(elapsed: 0.1) }
        #expect(!scroll.isDecelerating)
        #expect(log.events.last == "endDecelerate")
        #expect(!scene.isAnimating)
    }

    @Test func aTouchStopsTheMomentum() {
        let (scroll, log) = scrollView()
        let scene = UIKitScene.shared
        scene.pointerDown(at: CGPoint(x: 100, y: 250), type: .touch, time: 0)
        scene.pointerMoved(to: CGPoint(x: 100, y: 100), time: 0.1)
        scene.pointerUp(at: CGPoint(x: 100, y: 100), time: 0.1)
        #expect(scroll.isDecelerating)
        _ = scene.advanceFrame(elapsed: 0.05)
        scene.pointerDown(at: CGPoint(x: 100, y: 150), type: .touch, time: 0.2)
        #expect(!scroll.isDecelerating)
        #expect(log.events.last == "endDecelerate")
        scene.pointerUp(at: CGPoint(x: 100, y: 150), time: 0.25)
    }

    /// A drag past the top rubber-bands (UIKit's 0.55 curve) and springs back on release; the
    /// indicator shows while the content moves and fades after it stops.
    @Test func draggingPastAnEdgeRubberBandsAndSpringsBack() {
        let (scroll, _) = scrollView()
        let scene = UIKitScene.shared
        #expect(scroll.verticalIndicator.alpha == 0)
        scene.pointerDown(at: CGPoint(x: 100, y: 100), type: .touch, time: 0)
        scene.pointerMoved(to: CGPoint(x: 100, y: 150), time: 0.05)
        scene.pointerMoved(to: CGPoint(x: 100, y: 200), time: 0.1)
        // 100 pt past the top in a 300 pt view: (1 - 1 / (100 * 0.55 / 300 + 1)) * 300 = 46.48.
        let expected: CGFloat = -46.48
        #expect(abs(scroll.contentOffset.y - expected) < 0.05)
        #expect(scroll.verticalIndicator.alpha == 1)
        #expect(!scroll.verticalIndicator.isHidden)
        #expect(scroll.verticalIndicator.frame.width == 3)
        #expect(scroll.verticalIndicator.frame.minX == scroll.contentOffset.x + 200 - 6)
        scene.pointerUp(at: CGPoint(x: 100, y: 200), time: 0.2)
        #expect(scene.isAnimating)
        _ = scene.advanceFrame(elapsed: 0.5)
        #expect(scroll.contentOffset.y == 0)
        #expect(!scroll.isDecelerating)
        _ = scene.advanceFrame(elapsed: 0.7)
        #expect(scroll.verticalIndicator.alpha == 0)
    }

    /// The indicator's bar is the visible fraction of the content along a track 3 in from the
    /// ends, placed by the offset.
    @Test func indicatorTracksTheOffset() {
        let (scroll, _) = scrollView()
        scroll.contentOffset = CGPoint(x: 0, y: 400)
        scroll.showIndicators()
        // 300 visible of 2000: the track is 294, the bar 44, 400 / 1700 of the way along what is left.
        let bar = scroll.verticalIndicator.frame
        let expectedTop: CGFloat = 400 + 3 + 59
        #expect(bar.height == 44)
        #expect(bar.minY == expectedTop)
        #expect(scroll.horizontalIndicator.isHidden)
    }

    /// UIKit's `scrollViewWillEndDragging`: the delegate hears the content's velocity in points
    /// per millisecond and where the flick would rest, and a target it moves is where the content
    /// settles, after `didEndDragging` with `willDecelerate` and `willBeginDecelerating`.
    @Test func theDelegateCanMoveWhereAFlickComesToRest() {
        final class Redirect: NSObject, UIScrollViewDelegate {
            var events: [String] = []
            var velocity = CGPoint.zero, proposed = CGPoint.zero
            func scrollViewWillEndDragging(_ scrollView: UIScrollView, withVelocity velocity: CGPoint, targetContentOffset: UnsafeMutablePointer<CGPoint>) {
                events.append("willEnd")
                self.velocity = velocity
                proposed = targetContentOffset.pointee
                targetContentOffset.pointee.y = 900
            }
            func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) { events.append("endDrag \(decelerate)") }
            func scrollViewWillBeginDecelerating(_ scrollView: UIScrollView) { events.append("willDecelerate") }
            func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) { events.append("endDecelerate") }
        }
        let (scroll, _) = scrollView()
        let redirect = Redirect()
        scroll.delegate = redirect
        let scene = UIKitScene.shared
        scene.pointerDown(at: CGPoint(x: 100, y: 200), type: .touch, time: 0)
        scene.pointerMoved(to: CGPoint(x: 100, y: 150), time: 0.05)
        scene.pointerMoved(to: CGPoint(x: 100, y: 100), time: 0.1)
        scene.pointerUp(at: CGPoint(x: 100, y: 100), time: 0.1)
        // An upward flick: the content moves down the page, so its velocity is positive.
        #expect(redirect.velocity.y > 0)
        #expect(redirect.proposed.y > 100)
        #expect(redirect.events == ["willEnd", "endDrag true", "willDecelerate"])
        _ = scene.advanceFrame(elapsed: 0.5)
        #expect(scroll.contentOffset.y == 900)
        #expect(redirect.events.last == "endDecelerate")
    }

#if canImport(ObjectiveC)
    /// With the Objective-C runtime the delegate's methods are optional, as UIKit's are: a
    /// delegate that forwards to another asks whether it implements one, and an `@objc`
    /// protocol can refine the delegate protocol (GistHub's image scroll view).
    @Test func delegateMethodsAreOptionalWithTheObjectiveCRuntime() {
        final class Inner: NSObject, UIScrollViewDelegate {
            var scrolls = 0
            func scrollViewDidScroll(_ scrollView: UIScrollView) { scrolls += 1 }
        }
        final class Forwarder: NSObject, UIScrollViewDelegate {
            weak var inner: UIScrollViewDelegate?
            func scrollViewDidScroll(_ scrollView: UIScrollView) { inner?.scrollViewDidScroll?(scrollView) }
            func scrollViewDidZoom(_ scrollView: UIScrollView) { inner?.scrollViewDidZoom?(scrollView) }
        }
        let (scroll, _) = scrollView()
        let inner = Inner(), forwarder = Forwarder()
        forwarder.inner = inner
        scroll.delegate = forwarder
        scroll.contentOffset = CGPoint(x: 0, y: 40)
        #expect(inner.scrolls == 1)
        #expect(inner.responds(to: #selector(UIScrollViewDelegate.scrollViewDidScroll(_:))))
        #expect(!inner.responds(to: #selector(UIScrollViewDelegate.scrollViewDidZoom(_:))))
        // Unimplemented methods take UIKit's answers.
        #expect(scroll.scrollToTop(animated: false))
    }
#endif

    /// Paging snaps to the nearest page on release, without momentum.
    @Test func pagingSnapsToAPage() {
        let (scroll, _) = scrollView()
        let scene = UIKitScene.shared
        scroll.isPagingEnabled = true
        // A drag of 180 with velocity: past the half page, so the snap is to the second page.
        scene.pointerDown(at: CGPoint(x: 100, y: 250), type: .touch, time: 0)
        scene.pointerMoved(to: CGPoint(x: 100, y: 150), time: 0.05)
        scene.pointerMoved(to: CGPoint(x: 100, y: 70), time: 0.1)
        scene.pointerUp(at: CGPoint(x: 100, y: 70), time: 0.15)
        #expect(!scroll.isDecelerating)
        _ = scene.advanceFrame(elapsed: 0.5)
        #expect(scroll.contentOffset.y == 300)
    }
}
