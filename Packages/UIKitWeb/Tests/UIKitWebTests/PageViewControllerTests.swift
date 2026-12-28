// uk-pageviewcontroller (Containers/UIPageViewController.swift): the slots and the indicator,
// a drag loading the neighbours and settling on the next page with the delegate's callbacks,
// the edges without neighbours, setViewControllers (sliding, or turning a page-curl
// controller's page), and a tap on the page control.
import Testing
import UIKit
@testable import UIKitWebCore

@MainActor private final class Page: UIViewController {
    /// No archive to decode on the web: nil, as for an archive this class cannot read.
    required init?(coder: NSCoder) { return nil }

    let index: Int
    init(_ index: Int) { self.index = index; super.init(nibName: nil, bundle: nil) }
}

@MainActor private final class Source: UIPageViewControllerDataSource, UIPageViewControllerDelegate {
    let pages = [Page(0), Page(1), Page(2)]
    var pending: [[Int]] = []
    var finished: [(previous: [Int], completed: Bool)] = []
    func pageViewController(_ pageViewController: UIPageViewController, viewControllerBefore viewController: UIViewController) -> UIViewController? {
        guard let page = viewController as? Page, page.index > 0 else { return nil }
        return pages[page.index - 1]
    }
    func pageViewController(_ pageViewController: UIPageViewController, viewControllerAfter viewController: UIViewController) -> UIViewController? {
        guard let page = viewController as? Page, page.index < 2 else { return nil }
        return pages[page.index + 1]
    }
    func presentationCount(for pageViewController: UIPageViewController) -> Int { 3 }
    func presentationIndex(for pageViewController: UIPageViewController) -> Int { (pageViewController.viewControllers?.first as? Page)?.index ?? 0 }
    func pageViewController(_ pageViewController: UIPageViewController, willTransitionTo pendingViewControllers: [UIViewController]) {
        pending.append(pendingViewControllers.compactMap { ($0 as? Page)?.index })
    }
    func pageViewController(_ pageViewController: UIPageViewController, didFinishAnimating finished: Bool, previousViewControllers: [UIViewController], transitionCompleted completed: Bool) {
        self.finished.append((previousViewControllers.compactMap { ($0 as? Page)?.index }, completed))
    }
}

@Suite @MainActor struct PageViewControllerTests {
    private func drag(_ scene: UIKitScene, from start: CGPoint, to end: CGPoint) {
        scene.pointerDown(at: start, type: .touch, time: 0)
        scene.pointerMoved(to: CGPoint(x: (start.x + end.x) / 2, y: (start.y + end.y) / 2), time: 0.05)
        scene.pointerMoved(to: end, time: 0.1)
        scene.pointerMoved(to: end, time: 0.6)   // a still finger: no momentum
        scene.pointerUp(at: end, time: 0.7)
    }

    @Test func pagesScrollBetweenNeighbours() {
        let scene = UIKitScene.shared
        scene.removeAllWindows()
        scene.textEngine = try! Goldens.textEngine()
        scene.configureScreen(size: CGSize(width: 320, height: 400), scale: 2)
        let source = Source()
        let pager = UIPageViewController(transitionStyle: .scroll, navigationOrientation: .horizontal, options: [.interPageSpacing: 20])
        pager.dataSource = source
        pager.delegate = source
        pager.setViewControllers([source.pages[0]], direction: .forward, animated: false)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 400))
        window.rootViewController = pager
        window.makeKeyAndVisible()
        scene.layout(in: CGSize(width: 320, height: 400))
        #expect(pager.scrollView.frame == CGRect(x: -10, y: 0, width: 340, height: 374))
        #expect(pager.scrollView.contentOffset == CGPoint(x: 340, y: 0) && source.pages[0].view.convert(source.pages[0].view.bounds, to: nil) == CGRect(x: 0, y: 0, width: 320, height: 374))
        #expect(!pager.pageControl.isHidden && pager.pageControl.frame == CGRect(x: 123, y: 374, width: 74, height: 26) && pager.pageControl.currentPage == 0)
        #expect(pager.children.count == 1 && source.pages[1].viewIfLoaded == nil)

        // A drag to the left brings the next page; the neighbours load as the drag begins.
        drag(scene, from: CGPoint(x: 300, y: 200), to: CGPoint(x: 20, y: 200))
        #expect(source.pending == [[1]])   // the first page has no page before it
        _ = scene.advanceFrame(elapsed: 1)
        scene.layout(in: CGSize(width: 320, height: 400))
        #expect((pager.viewControllers?.first as? Page)?.index == 1)
        #expect(source.finished.last?.previous == [0] && source.finished.last?.completed == true)
        #expect(pager.pageControl.currentPage == 1 && pager.children.count == 1)
        #expect(source.pages[1].view.convert(source.pages[1].view.bounds, to: nil) == CGRect(x: 0, y: 0, width: 320, height: 374))
        #expect(pager.scrollView.contentOffset == CGPoint(x: 340, y: 0))

        // A short drag settles back on the same page.
        drag(scene, from: CGPoint(x: 300, y: 200), to: CGPoint(x: 240, y: 200))
        _ = scene.advanceFrame(elapsed: 1)
        scene.layout(in: CGSize(width: 320, height: 400))
        #expect((pager.viewControllers?.first as? Page)?.index == 1 && source.finished.last?.completed == false)

        // The page control steps forward; the last page cannot be dragged past.
        // The tap slides the page in, as UIKit does, and reports the change once it lands.
        let reportedBeforeTap = source.finished.count
        pager.pageControl.currentPage = 2
        pager.pageControl.sendActions(for: .valueChanged)
        scene.layout(in: CGSize(width: 320, height: 400))
        #expect((pager.viewControllers?.first as? Page)?.index == 2 && pager.pageControl.currentPage == 2)
        #expect(source.finished.count == reportedBeforeTap)
        _ = scene.advanceFrame(elapsed: 0.15)
        #expect(pager.scrollView.contentOffset.x > 340 && pager.scrollView.contentOffset.x < 680)
        _ = scene.advanceFrame(elapsed: 0.2)
        scene.layout(in: CGSize(width: 320, height: 400))
        #expect(source.finished.count == reportedBeforeTap + 1 && source.finished.last?.previous == [1])
        #expect(pager.scrollView.contentOffset == CGPoint(x: 340, y: 0) && pager.children.count == 1)
        #expect(source.pages[2].view.convert(source.pages[2].view.bounds, to: nil) == CGRect(x: 0, y: 0, width: 320, height: 374))
        drag(scene, from: CGPoint(x: 300, y: 200), to: CGPoint(x: 20, y: 200))
        _ = scene.advanceFrame(elapsed: 1)
        scene.layout(in: CGSize(width: 320, height: 400))
        #expect((pager.viewControllers?.first as? Page)?.index == 2 && pager.scrollView.contentOffset == CGPoint(x: 340, y: 0))
        // A programmatic change tells the delegate nothing, as in UIKit.
        let reported = source.finished.count
        pager.setViewControllers([source.pages[0]], direction: .reverse, animated: false)
        scene.layout(in: CGSize(width: 320, height: 400))
        #expect((pager.viewControllers?.first as? Page)?.index == 0 && source.finished.count == reported)
    }

    @Test func animatedSetViewControllersSlidesThePageIn() {
        let scene = UIKitScene.shared
        scene.removeAllWindows()
        scene.textEngine = try! Goldens.textEngine()
        scene.configureScreen(size: CGSize(width: 320, height: 400), scale: 2)
        let source = Source()
        let pager = UIPageViewController(transitionStyle: .scroll, navigationOrientation: .horizontal)
        pager.delegate = source
        pager.setViewControllers([source.pages[0]], direction: .forward, animated: false)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 400))
        window.rootViewController = pager
        window.makeKeyAndVisible()
        scene.layout(in: CGSize(width: 320, height: 400))
        #expect(pager.scrollView.contentOffset == CGPoint(x: 320, y: 0))

        var landed: [Bool] = []
        pager.setViewControllers([source.pages[1]], direction: .forward, animated: true) { landed.append($0) }
        // The pages read the new one at once; the old page is still on screen.
        #expect((pager.viewControllers?.first as? Page)?.index == 1 && landed.isEmpty)
        #expect(source.pages[0].view.window === window && source.pages[1].view.window === window)
        _ = scene.advanceFrame(elapsed: 0.15)
        scene.layout(in: CGSize(width: 320, height: 400))
        // Half way: the new page comes in from the trailing edge.
        let middle = source.pages[1].view.convert(source.pages[1].view.bounds, to: nil)
        #expect(middle.minX > 0 && middle.minX < 320)
        #expect(source.pages[0].view.convert(source.pages[0].view.bounds, to: nil).maxX == middle.minX)
        _ = scene.advanceFrame(elapsed: 0.2)
        scene.layout(in: CGSize(width: 320, height: 400))
        #expect(landed == [true])
        #expect(source.pages[1].view.convert(source.pages[1].view.bounds, to: nil) == CGRect(x: 0, y: 0, width: 320, height: 400))
        #expect(pager.scrollView.contentOffset == CGPoint(x: 320, y: 0))
        #expect(pager.children.count == 1 && source.pages[0].parent == nil)
        // A programmatic change tells the delegate nothing.
        #expect(source.finished.isEmpty)

        // Reverse comes in from the leading edge.
        pager.setViewControllers([source.pages[0]], direction: .reverse, animated: true) { landed.append($0) }
        _ = scene.advanceFrame(elapsed: 0.15)
        scene.layout(in: CGSize(width: 320, height: 400))
        let coming = source.pages[0].view.convert(source.pages[0].view.bounds, to: nil)
        #expect(coming.maxX > 0 && coming.maxX < 320)
        _ = scene.advanceFrame(elapsed: 0.2)
        scene.layout(in: CGSize(width: 320, height: 400))
        #expect(landed == [true, true] && (pager.viewControllers?.first as? Page)?.index == 0)
        #expect(source.pages[0].view.convert(source.pages[0].view.bounds, to: nil) == CGRect(x: 0, y: 0, width: 320, height: 400))
        #expect(pager.children.count == 1 && source.pages[1].parent == nil)

        // Off screen there is nothing to slide: the change is immediate.
        let offscreen = UIPageViewController(transitionStyle: .scroll, navigationOrientation: .horizontal)
        offscreen.setViewControllers([Page(5)], direction: .forward, animated: false)
        var immediate = false
        offscreen.setViewControllers([Page(6)], direction: .forward, animated: true) { immediate = $0 }
        #expect(immediate && (offscreen.viewControllers?.first as? Page)?.index == 6)
    }

    /// The horizontal and vertical scales the frame's drawing is turned by.
    private func scales(_ scene: UIKitScene) -> [(CGFloat, CGFloat)] {
        scene.layout(in: CGSize(width: 320, height: 400))
        return scene.render(scale: 2, background: false).commands.compactMap {
            if case .concat(let t) = $0 { return (t.a, t.d) } else { return nil }
        }
    }

    /// An animated change on a page-curl controller turns the page about its spine: forward,
    /// the old page folds to the spine over the new one; in reverse, the new one unfolds over
    /// the old.
    @Test func animatedSetViewControllersTurnsTheCurlControllersPage() {
        let scene = UIKitScene.shared
        scene.removeAllWindows()
        scene.textEngine = try! Goldens.textEngine()
        scene.configureScreen(size: CGSize(width: 320, height: 400), scale: 2)
        let source = Source()
        let pager = UIPageViewController(transitionStyle: .pageCurl, navigationOrientation: .horizontal)
        pager.setViewControllers([source.pages[0]], direction: .forward, animated: false)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 400))
        window.rootViewController = pager
        window.makeKeyAndVisible()
        scene.layout(in: CGSize(width: 320, height: 400))
        func pictures() -> [UIImageView] { pager.view.subviews.compactMap { $0 as? UIImageView } }

        var turned: [Bool] = []
        pager.setViewControllers([source.pages[1]], direction: .forward, animated: true) { turned.append($0) }
        // The new page is in place at once, under a picture of the old one.
        #expect((pager.viewControllers?.first as? Page)?.index == 1 && turned.isEmpty)
        #expect(source.pages[1].view.window === window && source.pages[0].parent == nil)
        #expect(pictures().count == 1)
        #expect(pictures().first?.bounds.size == CGSize(width: 320, height: 400))
        #expect(pictures().first?.isUserInteractionEnabled == false)
        // Half way the old page is half its width, full height.
        _ = scene.advanceFrame(elapsed: 0.25)
        let half = scales(scene)
        #expect(half.contains { abs($0.0 - 0.5) < 0.02 && abs($0.1 - 1) < 1e-6 }, "\(half)")
        _ = scene.advanceFrame(elapsed: 0.3)
        #expect(turned == [true])
        #expect(pictures().isEmpty)
        // A programmatic change tells the delegate nothing.
        #expect(source.finished.isEmpty)

        // In reverse the old page stays underneath and the new one unfolds over it.
        pager.setViewControllers([source.pages[0]], direction: .reverse, animated: true) { turned.append($0) }
        #expect(pictures().count == 2)
        _ = scene.advanceFrame(elapsed: 0.25)
        let unfolding = scales(scene)
        #expect(unfolding.contains { abs($0.0 - 0.5) < 0.02 && abs($0.1 - 1) < 1e-6 }, "\(unfolding)")
        // A new change mid-turn ends the turn first.
        pager.setViewControllers([source.pages[2]], direction: .forward, animated: false)
        #expect(turned == [true, true])
        #expect(pictures().isEmpty && (pager.viewControllers?.first as? Page)?.index == 2)

        // A turn a completion starts as the change cuts its turn short ends too: nothing is
        // left over the page, and every completion is heard.
        pager.setViewControllers([source.pages[0]], direction: .reverse, animated: false)
        var chained = false
        pager.setViewControllers([source.pages[1]], direction: .forward, animated: true) { _ in
            pager.setViewControllers([source.pages[0]], direction: .reverse, animated: true) { _ in chained = true }
        }
        pager.setViewControllers([source.pages[2]], direction: .forward, animated: true)
        #expect(chained)
        _ = scene.advanceFrame(elapsed: 0.6)
        #expect(pictures().isEmpty && (pager.viewControllers?.first as? Page)?.index == 2)

        // A page folds towards its spine: the leading edge, or the trailing one for a spine at the end.
        #expect(pager.turnedToSpine(CGSize(width: 320, height: 400)).tx < 0)
        let rightToLeft = UIPageViewController(transitionStyle: .pageCurl, navigationOrientation: .horizontal, options: [.spineLocation: UIPageViewController.SpineLocation.max])
        #expect(rightToLeft.turnedToSpine(CGSize(width: 320, height: 400)).tx > 0)
        let vertical = UIPageViewController(transitionStyle: .pageCurl, navigationOrientation: .vertical)
        let down = vertical.turnedToSpine(CGSize(width: 320, height: 400))
        #expect(down.ty < 0 && down.a == 1 && down.d < 0.01)
    }
    /// Issue 1326: a turn started from the completion of one that finished on its own is a
    /// turn of its own: its picture stays over the page and its completion waits for it.
    @Test func aTurnStartedAsAnotherFinishesRunsItsOwnCourse() {
        let scene = UIKitScene.shared
        scene.removeAllWindows()
        scene.textEngine = try! Goldens.textEngine()
        scene.configureScreen(size: CGSize(width: 320, height: 400), scale: 2)
        let source = Source()
        let pager = UIPageViewController(transitionStyle: .pageCurl, navigationOrientation: .horizontal)
        pager.setViewControllers([source.pages[0]], direction: .forward, animated: false)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 400))
        window.rootViewController = pager
        window.makeKeyAndVisible()
        scene.layout(in: CGSize(width: 320, height: 400))
        func pictures() -> [UIImageView] { pager.view.subviews.compactMap { $0 as? UIImageView } }

        var first: [Bool] = [], second: [Bool] = []
        pager.setViewControllers([source.pages[1]], direction: .forward, animated: true) { finished in
            first.append(finished)
            pager.setViewControllers([source.pages[2]], direction: .forward, animated: true) { second.append($0) }
        }
        _ = scene.advanceFrame(elapsed: 0.55)
        // The first turn is over; the second is under way with its picture over the page.
        #expect(first == [true] && second.isEmpty)
        #expect((pager.viewControllers?.first as? Page)?.index == 2)
        #expect(pictures().count == 1)
        _ = scene.advanceFrame(elapsed: 0.25)
        #expect(second.isEmpty && pictures().count == 1)
        _ = scene.advanceFrame(elapsed: 0.3)
        #expect(second == [true] && pictures().isEmpty)
    }
}
