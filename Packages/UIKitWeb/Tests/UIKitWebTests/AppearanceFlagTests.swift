// The appearance callbacks' animated flag (App/UIViewController.swift): a transition passes
// one flag to all of its callbacks, so an animated presentation or push reports true in
// viewIsAppearing and the did-callbacks as in the will-callbacks, and an unanimated one false.
// viewIsAppearing runs in every appearance (a pushed screen as its slide starts, a selected
// tab, a container's children), once, with the view in the window and before viewDidAppear.
import Testing
import UIKit
@testable import UIKitWebCore

@Suite @MainActor struct AppearanceFlagTests {
    final class Logged: UIViewController {
        var calls: [String] = []
        override func viewWillAppear(_ animated: Bool) { super.viewWillAppear(animated); calls.append("willAppear \(animated)") }
        override func viewIsAppearing(_ animated: Bool) { super.viewIsAppearing(animated); calls.append("isAppearing \(animated)") }
        override func viewDidAppear(_ animated: Bool) { super.viewDidAppear(animated); calls.append("didAppear \(animated)") }
        override func viewWillDisappear(_ animated: Bool) { super.viewWillDisappear(animated); calls.append("willDisappear \(animated)") }
        override func viewDidDisappear(_ animated: Bool) { super.viewDidDisappear(animated); calls.append("didDisappear \(animated)") }
    }

    private let size = CGSize(width: 320, height: 500)

    private func window(root: UIViewController) -> UIWindow {
        let scene = UIKitScene.shared
        scene.removeAllWindows()
        scene.configureScreen(size: size, scale: 2)
        let window = UIWindow(frame: CGRect(origin: .zero, size: size))
        window.rootViewController = root
        window.makeKeyAndVisible()
        scene.layout(in: size)
        return window
    }

    @Test func presentationsPassTheirFlagToEveryCallback() {
        let root = UIViewController()
        _ = window(root: root)
        let scene = UIKitScene.shared
        let sheet = Logged()
        root.present(sheet, animated: true)
        scene.layout(in: size)
        _ = scene.advanceFrame(elapsed: 0.6)
        #expect(sheet.calls == ["willAppear true", "isAppearing true", "didAppear true"])
        sheet.calls = []
        sheet.dismiss(animated: true)
        _ = scene.advanceFrame(elapsed: 0.6)
        #expect(sheet.calls == ["willDisappear true", "didDisappear true"])

        let plain = Logged()
        root.present(plain, animated: false)
        scene.layout(in: size)
        #expect(plain.calls == ["willAppear false", "isAppearing false", "didAppear false"])
        plain.calls = []
        plain.dismiss(animated: false)
        scene.layout(in: size)
        #expect(plain.calls == ["willDisappear false", "didDisappear false"])
    }

    @Test func animatedPushesReportTrueOnBothScreens() {
        let first = Logged()
        let navigation = UINavigationController(rootViewController: first)
        _ = window(root: navigation)
        let scene = UIKitScene.shared
        #expect(first.calls == ["willAppear false", "isAppearing false", "didAppear false"])
        first.calls = []
        let second = Logged()
        navigation.pushViewController(second, animated: true)
        scene.layout(in: size)
        // The pushed screen is in the hierarchy as the slide starts, so viewIsAppearing runs
        // then, and viewDidAppear once the slide ends.
        #expect(second.calls == ["willAppear true", "isAppearing true"])
        _ = scene.advanceFrame(elapsed: 0.5)
        // Each screen goes through one transition: no appearance as the pushed screen
        // becomes a child, then the slide's, animated.
        #expect(second.calls == ["willAppear true", "isAppearing true", "didAppear true"])
        #expect(first.calls == ["willDisappear true", "didDisappear true"])
    }

    @Test func containersReachOnlyTheScreenOnShow() {
        // A navigation stack appearing reaches its top screen, not the ones it covers.
        let bottom = Logged(), top = Logged()
        let navigation = UINavigationController(rootViewController: bottom)
        navigation.pushViewController(top, animated: false)
        _ = window(root: navigation)
        #expect(top.calls == ["willAppear false", "isAppearing false", "didAppear false"])
        #expect(bottom.calls.isEmpty)

        // A tab bar reaches its selected tab; switching tabs moves the transition across.
        let one = Logged(), two = Logged()
        let tabs = UITabBarController()
        tabs.viewControllers = [one, two]
        _ = window(root: tabs)
        #expect(one.calls == ["willAppear false", "isAppearing false", "didAppear false"])
        #expect(two.calls.isEmpty)
        one.calls = []
        tabs.selectedIndex = 1
        #expect(one.calls == ["willDisappear false", "didDisappear false"])
        #expect(two.calls == ["willAppear false", "isAppearing false", "didAppear false"])
    }

    final class Shared: UIViewController {
        let name: String
        let log: Log
        final class Log { var lines: [String] = [] }
        init(_ name: String, log: Log) { self.name = name; self.log = log; super.init(nibName: nil, bundle: nil) }
        required init?(coder: NSCoder) { fatalError() }
        override func viewWillAppear(_ animated: Bool) { super.viewWillAppear(animated); log.lines.append("\(name) will") }
        override func viewIsAppearing(_ animated: Bool) {
            super.viewIsAppearing(animated)
            // The view is in the window by now.
            log.lines.append("\(name) is \(view.window != nil)")
        }
        override func viewDidAppear(_ animated: Bool) { super.viewDidAppear(animated); log.lines.append("\(name) did") }
    }

    @Test func childrenGetViewIsAppearingTopDownBeforeAnyDidAppear() {
        // A custom container's children appear with it: every viewIsAppearing, parent first,
        // runs with the views in the window and before any viewDidAppear.
        let log = Shared.Log()
        let parent = Shared("parent", log: log)
        let child = Shared("child", log: log)
        parent.addChild(child)
        parent.view.addSubview(child.view)
        child.didMove(toParent: parent)
        _ = window(root: parent)
        #expect(log.lines == ["parent will", "child will", "parent is true", "child is true", "parent did", "child did"])

        // A child added once the parent is on screen gets its own transition, viewIsAppearing
        // included, when it moves to its parent.
        log.lines = []
        let late = Shared("late", log: log)
        parent.addChild(late)
        parent.view.addSubview(late.view)
        late.didMove(toParent: parent)
        #expect(log.lines == ["late will", "late is true", "late did"])
    }

    @Test func viewIsAppearingRunsOncePerTransition() {
        // Showing a screen again is a new transition with its own viewIsAppearing; one
        // transition never delivers it twice.
        let one = Logged(), two = Logged()
        let tabs = UITabBarController()
        tabs.viewControllers = [one, two]
        _ = window(root: tabs)
        tabs.selectedIndex = 1
        tabs.selectedIndex = 0
        #expect(one.calls == ["willAppear false", "isAppearing false", "didAppear false",
                              "willDisappear false", "didDisappear false",
                              "willAppear false", "isAppearing false", "didAppear false"])
        UIKitScene.shared.layout(in: size)
        #expect(one.calls.filter { $0.hasPrefix("isAppearing") }.count == 2)
    }
}
