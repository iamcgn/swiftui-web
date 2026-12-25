// The safe area changing (Views/UIView.swift): a view's `safeAreaInsets` derive from the window,
// a container's bars and its controller's `additionalSafeAreaInsets`; when they change, the next
// layout pass tells the view (`safeAreaInsetsDidChange()`) and its controller
// (`viewSafeAreaInsetsDidChange()`) once, and lays the view out again.
import Testing
import UIKit
@testable import UIKitWebCore

@Suite @MainActor struct SafeAreaChangeTests {
    final class LoggingView: UIView {
        var changes: [UIEdgeInsets] = []
        override func safeAreaInsetsDidChange() {
            super.safeAreaInsetsDidChange()
            changes.append(safeAreaInsets)
        }
    }

    final class LoggingController: UIViewController {
        var changes: [UIEdgeInsets] = []
        override func loadView() { view = LoggingView(frame: .zero) }
        override func viewSafeAreaInsetsDidChange() {
            super.viewSafeAreaInsetsDidChange()
            changes.append(view.safeAreaInsets)
        }
    }

    private func insets(_ top: CGFloat, _ left: CGFloat, _ bottom: CGFloat, _ right: CGFloat) -> UIEdgeInsets {
        UIEdgeInsets(top: top, left: left, bottom: bottom, right: right)
    }

    @Test func additionalSafeAreaInsetsReachTheViewAndItsSubviews() {
        let scene = UIKitScene.shared
        scene.removeAllWindows()
        scene.configureScreen(size: CGSize(width: 320, height: 400), scale: 2)
        let controller = LoggingController()
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 400))
        window.rootViewController = controller
        window.makeKeyAndVisible()
        let child = LoggingView(frame: CGRect(x: 0, y: 10, width: 320, height: 100))
        controller.view.addSubview(child)
        scene.layout(in: CGSize(width: 320, height: 400))
        // A page has no safe area of its own: nothing to report.
        #expect(controller.view.safeAreaInsets == .zero)
        #expect(controller.changes.isEmpty && child.changes.isEmpty)

        controller.additionalSafeAreaInsets = insets(20, 0, 30, 0)
        // Reported in the layout pass, not as the property is set.
        #expect(controller.changes.isEmpty)
        scene.layout(in: CGSize(width: 320, height: 400))
        #expect(controller.view.safeAreaInsets == insets(20, 0, 30, 0))
        #expect(controller.changes == [insets(20, 0, 30, 0)])
        #expect((controller.view as! LoggingView).changes == [insets(20, 0, 30, 0)])
        // The subview 10 pt down sits under the remaining 10 pt of the top inset.
        #expect(child.safeAreaInsets == insets(10, 0, 0, 0))
        #expect(child.changes == [insets(10, 0, 0, 0)])

        // Nothing changed: nothing is reported again.
        scene.layout(in: CGSize(width: 320, height: 400))
        #expect(controller.changes.count == 1 && child.changes.count == 1)

        // Moving the subview to the top puts the whole inset over it; the controller's view
        // did not change, so only the subview hears it.
        child.frame.origin.y = 0
        scene.layout(in: CGSize(width: 320, height: 400))
        #expect(child.changes == [insets(10, 0, 0, 0), insets(20, 0, 0, 0)])
        #expect(controller.changes.count == 1)

        controller.additionalSafeAreaInsets = .zero
        scene.layout(in: CGSize(width: 320, height: 400))
        #expect(controller.view.safeAreaInsets == .zero)
        #expect(controller.changes.last == .zero && controller.changes.count == 2)
        #expect(child.changes.last == .zero && child.changes.count == 3)
    }

    @Test func aViewAddedUnderTheSafeAreaHearsItsInsets() {
        let scene = UIKitScene.shared
        scene.removeAllWindows()
        scene.configureScreen(size: CGSize(width: 320, height: 400), scale: 2)
        let controller = LoggingController()
        controller.additionalSafeAreaInsets = insets(0, 12, 0, 12)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 400))
        window.rootViewController = controller
        window.makeKeyAndVisible()
        scene.layout(in: CGSize(width: 320, height: 400))
        #expect(controller.changes == [insets(0, 12, 0, 12)])

        let banner = LoggingView(frame: CGRect(x: 4, y: 0, width: 312, height: 40))
        controller.view.addSubview(banner)
        // A view pinned to the safe area guide sits inside the added insets.
        let pinned = UIView()
        pinned.translatesAutoresizingMaskIntoConstraints = false
        controller.view.addSubview(pinned)
        let guide = controller.view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            pinned.leadingAnchor.constraint(equalTo: guide.leadingAnchor),
            pinned.trailingAnchor.constraint(equalTo: guide.trailingAnchor),
            pinned.topAnchor.constraint(equalTo: guide.topAnchor, constant: 50),
            pinned.heightAnchor.constraint(equalToConstant: 20),
        ])
        scene.layout(in: CGSize(width: 320, height: 400))
        #expect(banner.changes == [insets(0, 8, 0, 8)])
        #expect(pinned.frame == CGRect(x: 12, y: 50, width: 296, height: 20))
    }

    @Test func aHostedTreesInsetsArriveInTheNextLayoutPass() {
        let tree = UIKitHostedTree()
        let controller = LoggingController()
        tree.setRootViewController(controller)
        tree.layout(size: CGSize(width: 200, height: 300))
        #expect(controller.changes.isEmpty)
        tree.safeAreaInsets = insets(44, 0, 0, 0)
        tree.layout(size: CGSize(width: 200, height: 300))
        #expect(controller.view.safeAreaInsets == insets(44, 0, 0, 0))
        #expect(controller.changes == [insets(44, 0, 0, 0)])
        #expect((controller.view as! LoggingView).changes == [insets(44, 0, 0, 0)])
        tree.layout(size: CGSize(width: 200, height: 300))
        #expect(controller.changes.count == 1)
    }

    @Test func aNavigationBarsInsetIsReportedToTheScreenUnderIt() {
        let scene = UIKitScene.shared
        scene.removeAllWindows()
        scene.textEngine = try! Goldens.textEngine()
        scene.configureScreen(size: CGSize(width: 320, height: 400), scale: 2)
        let root = LoggingController()
        root.title = "Files"
        root.toolbarItems = [UIBarButtonItem(title: "Edit", style: .plain, target: nil, action: nil)]
        let navigation = UINavigationController(rootViewController: root)
        navigation.isToolbarHidden = false
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 400))
        window.rootViewController = navigation
        window.makeKeyAndVisible()
        scene.layout(in: CGSize(width: 320, height: 400))
        scene.layout(in: CGSize(width: 320, height: 400))
        #expect(root.view.safeAreaInsets.bottom == 76)
        #expect(root.view.safeAreaInsets.top > 0)
        #expect(root.changes.last == root.view.safeAreaInsets)
        let reported = root.changes.count
        #expect(reported >= 1)

        navigation.isToolbarHidden = true
        scene.layout(in: CGSize(width: 320, height: 400))
        scene.layout(in: CGSize(width: 320, height: 400))
        #expect(root.view.safeAreaInsets.bottom == 0)
        #expect(root.changes.count == reported + 1)
        #expect(root.changes.last?.bottom == 0)
    }
}
