// UISplitViewController's sidebar pan (Containers/UISplitViewController.swift): with
// presentsWithGesture on, a pan from the primary's edge reveals the hidden leading column and a
// pan toward that edge on a shown column hides it, committing past 40 % of the column's width
// or on a flick; pans elsewhere, a split view without the gesture and a column with a screen to
// go back to (its back swipe keeps the edge) leave the columns as they are.
import Testing
@testable import UIKitWebCore
import UIKit

@Suite @MainActor struct SplitViewSidebarPanTests {
    final class Delegate: NSObject, UISplitViewControllerDelegate {
        var events: [String] = []
        func splitViewController(_ svc: UISplitViewController, willHide column: UISplitViewController.Column) { events.append("hide \(column)") }
        func splitViewController(_ svc: UISplitViewController, willShow column: UISplitViewController.Column) { events.append("show \(column)") }
    }

    private func host(_ split: UISplitViewController, width: CGFloat, height: CGFloat = 600) -> UIWindow {
        let scene = UIKitScene.shared
        scene.removeAllWindows()
        scene.configureScreen(size: CGSize(width: width, height: height), scale: 2)
        scene.textEngine = try! Goldens.textEngine()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: width, height: height))
        window.rootViewController = split
        window.makeKeyAndVisible()
        scene.layout(in: CGSize(width: width, height: height))
        return window
    }

    private func controller(_ title: String) -> UIViewController {
        let controller = UIViewController()
        controller.title = title
        return controller
    }

    /// A drag that ends with the finger still (no flick), or a quick one that ends moving.
    private func drag(from start: CGPoint, to end: CGPoint, flick: Bool = false) {
        let scene = UIKitScene.shared
        scene.pointerDown(at: start, type: .touch, time: 0)
        scene.pointerMoved(to: CGPoint(x: (start.x + end.x) / 2, y: (start.y + end.y) / 2), time: 0.05)
        scene.pointerMoved(to: end, time: 0.1)
        if !flick { scene.pointerMoved(to: end, time: 0.6) }
        scene.pointerUp(at: end, time: flick ? 0.1 : 0.7)
    }

    private func doubleColumn(width: CGFloat = 800) -> (UISplitViewController, UIViewController, UIViewController, Delegate, UIWindow) {
        let split = UISplitViewController(style: .doubleColumn)
        let primary = controller("Sidebar"), secondary = controller("Detail")
        split.setViewController(primary, for: .primary)
        split.setViewController(secondary, for: .secondary)
        let delegate = Delegate()
        split.delegate = delegate
        let window = host(split, width: width)
        return (split, primary, secondary, delegate, window)
    }

    @Test func aPanFromTheEdgeRevealsTheSidebar() {
        let (split, primary, _, delegate, window) = doubleColumn()
        split.hide(.primary)
        window.layoutIfNeeded()
        #expect(split.displayMode == .secondaryOnly && primary.navigationController?.view.superview == nil)
        delegate.events.removeAll()
        drag(from: CGPoint(x: 5, y: 300), to: CGPoint(x: 200, y: 300))
        #expect(split.displayMode == .oneBesideSecondary)
        #expect(primary.navigationController?.view.frame == CGRect(x: 0, y: 0, width: 320, height: 600))
        #expect(delegate.events == ["show primary"])
    }

    @Test func aShortPanSettlesBackAndAFlickCommits() {
        let (split, _, _, _, window) = doubleColumn()
        split.hide(.primary)
        window.layoutIfNeeded()
        // 75 pt is short of 40 % of the 320 pt column, and the finger stops.
        drag(from: CGPoint(x: 5, y: 300), to: CGPoint(x: 80, y: 300))
        #expect(split.displayMode == .secondaryOnly)
        // The same distance released moving (750 pt/s) commits.
        drag(from: CGPoint(x: 5, y: 300), to: CGPoint(x: 80, y: 300), flick: true)
        #expect(split.displayMode == .oneBesideSecondary)
    }

    @Test func aPanTowardTheEdgeOnAnOverlaidSidebarHidesIt() {
        let (split, primary, _, delegate, window) = doubleColumn()
        #expect(split.displayMode == .oneBesideSecondary)
        // A tiled sidebar keeps its horizontal pans (its rows' swipe actions).
        drag(from: CGPoint(x: 250, y: 300), to: CGPoint(x: 50, y: 300))
        #expect(split.displayMode == .oneBesideSecondary)
        split.preferredSplitBehavior = .overlay
        split.preferredDisplayMode = .oneOverSecondary
        window.layoutIfNeeded()
        #expect(split.displayMode == .oneOverSecondary && !split.dimmingIsHidden)
        // On the dimmed secondary the pan is not the split view's.
        drag(from: CGPoint(x: 600, y: 300), to: CGPoint(x: 400, y: 300))
        #expect(split.displayMode == .oneOverSecondary)
        drag(from: CGPoint(x: 250, y: 300), to: CGPoint(x: 50, y: 300))
        #expect(split.displayMode == .secondaryOnly && primary.navigationController?.view.superview == nil)
        #expect(delegate.events.contains("hide primary"))
    }

    @Test func panAwayFromTheEdgeOrWithoutTheGestureDoNothing() {
        let (split, _, _, _, window) = doubleColumn()
        split.hide(.primary)
        window.layoutIfNeeded()
        // Starting 100 pt in is no edge pan; a vertical pan from the edge is not either.
        drag(from: CGPoint(x: 100, y: 300), to: CGPoint(x: 400, y: 300))
        drag(from: CGPoint(x: 5, y: 100), to: CGPoint(x: 30, y: 400))
        #expect(split.displayMode == .secondaryOnly)
        split.presentsWithGesture = false
        drag(from: CGPoint(x: 5, y: 300), to: CGPoint(x: 300, y: 300))
        #expect(split.displayMode == .secondaryOnly)
    }

    @Test func threeColumnsRevealAndHideOneColumnAtATime() {
        let split = UISplitViewController(style: .tripleColumn)
        let primary = controller("Sidebar"), supplementary = controller("List"), secondary = controller("Detail")
        split.setViewController(primary, for: .primary)
        split.setViewController(supplementary, for: .supplementary)
        split.setViewController(secondary, for: .secondary)
        let window = host(split, width: 1200)
        #expect(split.displayMode == .twoBesideSecondary)
        split.hide(.supplementary)
        window.layoutIfNeeded()
        #expect(split.displayMode == .secondaryOnly)
        // The first reveal brings the supplementary, the second the primary.
        drag(from: CGPoint(x: 5, y: 300), to: CGPoint(x: 200, y: 300))
        #expect(split.displayMode == .oneBesideSecondary)
        #expect(supplementary.navigationController?.view.frame.minX == 0 && primary.navigationController?.view.superview == nil)
        drag(from: CGPoint(x: 5, y: 300), to: CGPoint(x: 200, y: 300))
        #expect(split.displayMode == .twoBesideSecondary)
        #expect(primary.navigationController?.view.frame == CGRect(x: 0, y: 0, width: 280, height: 600))
        // Tiled, the columns keep their pans; overlaid, a pan hides the primary.
        drag(from: CGPoint(x: 200, y: 300), to: CGPoint(x: 20, y: 300))
        #expect(split.displayMode == .twoBesideSecondary)
        split.preferredSplitBehavior = .overlay
        split.preferredDisplayMode = .twoOverSecondary
        window.layoutIfNeeded()
        #expect(split.displayMode == .twoOverSecondary)
        drag(from: CGPoint(x: 200, y: 300), to: CGPoint(x: 20, y: 300))
        #expect(split.displayMode == .oneBesideSecondary && primary.navigationController?.view.superview == nil)
    }

    @Test func aColumnsBackSwipeKeepsTheEdge() {
        let (split, _, secondary, _, window) = doubleColumn()
        split.hide(.primary)
        window.layoutIfNeeded()
        let navigation = secondary.navigationController!
        navigation.pushViewController(controller("More"), animated: false)
        window.layoutIfNeeded()
        drag(from: CGPoint(x: 5, y: 300), to: CGPoint(x: 500, y: 300))
        _ = UIKitScene.shared.advanceFrame(elapsed: 1)
        _ = UIKitScene.shared.advanceFrame(elapsed: 1)
        #expect(split.displayMode == .secondaryOnly)
        #expect(navigation.viewControllers.count == 1)
        // At the stack's root the back swipe stands aside and the edge reveals the sidebar.
        drag(from: CGPoint(x: 5, y: 300), to: CGPoint(x: 200, y: 300))
        #expect(split.displayMode == .oneBesideSecondary)
    }
}
