// Two-page spreads (Containers/UIPageViewController.swift): a page-curl controller whose spine
// is in the middle shows two pages side by side, a drag moves a whole spread with the data
// source's pages taken two at a time, and an animated change folds the leaving page to the
// spine, then unfolds the arriving one. Modelled on UIKit's documented behaviour, not measured.
import Testing
import UIKit
@testable import UIKitWebCore

@MainActor private final class SpreadPage: UIViewController {
    required init?(coder: NSCoder) { return nil }
    let index: Int
    init(_ index: Int) { self.index = index; super.init(nibName: nil, bundle: nil) }
}

@MainActor private final class Book: UIPageViewControllerDataSource, UIPageViewControllerDelegate {
    let pages = [SpreadPage(0), SpreadPage(1), SpreadPage(2), SpreadPage(3), SpreadPage(4), SpreadPage(5)]
    var pending: [[Int]] = []
    var finished: [(previous: [Int], completed: Bool)] = []
    func pageViewController(_ pageViewController: UIPageViewController, viewControllerBefore viewController: UIViewController) -> UIViewController? {
        guard let page = viewController as? SpreadPage, page.index > 0 else { return nil }
        return pages[page.index - 1]
    }
    func pageViewController(_ pageViewController: UIPageViewController, viewControllerAfter viewController: UIViewController) -> UIViewController? {
        guard let page = viewController as? SpreadPage, page.index < pages.count - 1 else { return nil }
        return pages[page.index + 1]
    }
    func pageViewController(_ pageViewController: UIPageViewController, willTransitionTo pendingViewControllers: [UIViewController]) {
        pending.append(pendingViewControllers.compactMap { ($0 as? SpreadPage)?.index })
    }
    func pageViewController(_ pageViewController: UIPageViewController, didFinishAnimating finished: Bool, previousViewControllers: [UIViewController], transitionCompleted completed: Bool) {
        self.finished.append((previousViewControllers.compactMap { ($0 as? SpreadPage)?.index }, completed))
    }
}

@Suite @MainActor struct PageSpreadTests {
    private func drag(_ scene: UIKitScene, from start: CGPoint, to end: CGPoint) {
        scene.pointerDown(at: start, type: .touch, time: 0)
        scene.pointerMoved(to: CGPoint(x: (start.x + end.x) / 2, y: (start.y + end.y) / 2), time: 0.05)
        scene.pointerMoved(to: end, time: 0.1)
        scene.pointerMoved(to: end, time: 0.6)
        scene.pointerUp(at: end, time: 0.7)
    }

    private func setUp() -> (UIKitScene, UIPageViewController, Book, UIWindow) {
        let scene = UIKitScene.shared
        scene.removeAllWindows()
        scene.textEngine = SyntheticTextEngine()
        scene.configureScreen(size: CGSize(width: 320, height: 400), scale: 2)
        let book = Book()
        let pager = UIPageViewController(transitionStyle: .pageCurl, navigationOrientation: .horizontal,
                                         options: [.spineLocation: UIPageViewController.SpineLocation.mid])
        pager.isDoubleSided = true
        pager.dataSource = book
        pager.delegate = book
        pager.setViewControllers([book.pages[0], book.pages[1]], direction: .forward, animated: false)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 400))
        window.rootViewController = pager
        window.makeKeyAndVisible()
        scene.layout(in: CGSize(width: 320, height: 400))
        return (scene, pager, book, window)
    }

    private func frame(_ page: SpreadPage) -> CGRect { page.view.convert(page.view.bounds, to: nil) }
    private func shown(_ pager: UIPageViewController) -> [Int] { (pager.viewControllers ?? []).compactMap { ($0 as? SpreadPage)?.index } }

    @Test func aSpreadShowsTwoPagesSideBySide() {
        let (_, pager, book, _) = setUp()
        #expect(pager.showsSpreads)
        #expect(shown(pager) == [0, 1])
        #expect(frame(book.pages[0]) == CGRect(x: 0, y: 0, width: 160, height: 400))
        #expect(frame(book.pages[1]) == CGRect(x: 160, y: 0, width: 160, height: 400))
        #expect(pager.children.count == 2)
    }

    @Test func aDragMovesAWholeSpread() {
        let (scene, pager, book, _) = setUp()
        drag(scene, from: CGPoint(x: 300, y: 200), to: CGPoint(x: 20, y: 200))
        // The next spread loads as the drag begins; there is none before the first.
        #expect(book.pending == [[2, 3]])
        _ = scene.advanceFrame(elapsed: 1)
        scene.layout(in: CGSize(width: 320, height: 400))
        #expect(shown(pager) == [2, 3])
        #expect(book.finished.last?.previous == [0, 1] && book.finished.last?.completed == true)
        #expect(frame(book.pages[2]) == CGRect(x: 0, y: 0, width: 160, height: 400))
        #expect(frame(book.pages[3]) == CGRect(x: 160, y: 0, width: 160, height: 400))
        #expect(pager.children.count == 2 && book.pages[0].parent == nil)
        // Back again: the spread before is the two pages before the first, in reading order.
        drag(scene, from: CGPoint(x: 20, y: 200), to: CGPoint(x: 300, y: 200))
        #expect(book.pending.last == [0, 1, 4, 5])
        _ = scene.advanceFrame(elapsed: 1)
        scene.layout(in: CGSize(width: 320, height: 400))
        #expect(shown(pager) == [0, 1])
        #expect(frame(book.pages[0]) == CGRect(x: 0, y: 0, width: 160, height: 400))
    }

    @Test func anAnimatedChangeTurnsOnePageAtATime() {
        let (scene, pager, book, _) = setUp()
        func pictures() -> [UIView] { pager.view.subviews.filter { $0.clipsToBounds && $0.subviews.first is UIImageView } }
        var turned: [Bool] = []
        pager.setViewControllers([book.pages[2], book.pages[3]], direction: .forward, animated: true) { turned.append($0) }
        #expect(shown(pager) == [2, 3] && turned.isEmpty)
        // The old leading page stays, the old trailing page turns, the new leading page waits.
        let halves = pictures()
        #expect(halves.count == 3, "\(pager.view.subviews)")
        #expect(halves.map(\.center.x) == [80, 240, 80])
        #expect(halves.allSatisfy { $0.bounds.size == CGSize(width: 160, height: 400) && !$0.isUserInteractionEnabled })
        _ = scene.advanceFrame(elapsed: 0.6)
        #expect(turned == [true] && pictures().isEmpty)
        // Each half folds towards the spine in the middle.
        #expect(pager.foldedToSpine(side: 0, size: CGSize(width: 160, height: 400)).tx > 0)
        #expect(pager.foldedToSpine(side: 1, size: CGSize(width: 160, height: 400)).tx < 0)
    }

    @Test func aSpineAtTheEdgeStillShowsOnePage() {
        let book = Book()
        let pager = UIPageViewController(transitionStyle: .pageCurl, navigationOrientation: .horizontal)
        pager.setViewControllers([book.pages[0], book.pages[1]], direction: .forward, animated: false)
        #expect(!pager.showsSpreads)
        pager.loadViewIfNeeded()
        #expect(pager.children.count == 1)
    }
}
