// Bar appearances (Containers/BarAppearance.swift): the configure methods' backgrounds, copies
// that stand alone, and the values that reach the bars: navigation titles' and bar buttons'
// fonts and colours, an item's own appearance over its bar's, toolbar buttons, and the tab bar
// items' title colours, positions and badges.
import Testing
import UIKit
@testable import UIKitWebCore

@Suite @MainActor struct BarAppearanceTests {
    private func window() -> UIWindow {
        let scene = UIKitScene.shared
        scene.removeAllWindows()
        scene.textEngine = SyntheticTextEngine()
        scene.configureScreen(size: CGSize(width: 320, height: 480), scale: 2)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        window.makeKeyAndVisible()
        return window
    }

    /// The label under `view` showing `text`.
    private func label(_ text: String, in view: UIView) -> UILabel? {
        if let label = view as? UILabel, label.text == text { return label }
        for subview in view.subviews {
            if let found = label(text, in: subview) { return found }
        }
        return nil
    }

    @Test func theConfigureMethodsSetTheBackgrounds() {
        let appearance = UINavigationBarAppearance()
        #expect(appearance.idiom == .phone)
        #expect(appearance.backgroundEffect?.style == .systemChromeMaterial)
        #expect(appearance.backgroundColor == nil && appearance.shadowColor != nil)
        appearance.configureWithOpaqueBackground()
        #expect(appearance.backgroundEffect == nil && appearance.backgroundColor == .systemBackground)
        appearance.configureWithTransparentBackground()
        #expect(appearance.backgroundColor == nil && appearance.shadowColor == nil && appearance.backgroundEffect == nil)
        // The text values stay as they were.
        appearance.titleTextAttributes = [.foregroundColor: UIColor.red]
        appearance.configureWithDefaultBackground()
        #expect(appearance.titleTextAttributes[.foregroundColor] as? UIColor == .red)
    }

    @Test func aCopyStandsAlone() {
        let original = UITabBarAppearance()
        original.stackedLayoutAppearance.normal.iconColor = .red
        original.selectionIndicatorTintColor = .blue
        let copy = UITabBarAppearance(barAppearance: original)
        #expect(copy.stackedLayoutAppearance.normal.iconColor == .red && copy.selectionIndicatorTintColor == .blue)
        copy.stackedLayoutAppearance.normal.iconColor = .green
        #expect(original.stackedLayoutAppearance.normal.iconColor == .red)
        let toolbar = UIToolbarAppearance()
        toolbar.buttonAppearance.normal.titleTextAttributes = [.foregroundColor: UIColor.red]
        let toolbarCopy = UIToolbarAppearance(barAppearance: toolbar)
        toolbarCopy.buttonAppearance.normal.titleTextAttributes = [:]
        #expect(toolbar.buttonAppearance.normal.titleTextAttributes.count == 1)
        // A plain bar appearance copied into a navigation bar's keeps its background.
        let plain = UIBarAppearance()
        plain.configureWithOpaqueBackground()
        #expect(UINavigationBarAppearance(barAppearance: plain).backgroundColor == .systemBackground)
    }

    @Test func navigationTitlesAndButtonsTakeTheAppearance() {
        let window = window()
        let root = UIViewController()
        root.title = "Inbox"
        let edit = UIBarButtonItem(title: "Edit", style: .plain, target: nil, action: nil)
        let done = UIBarButtonItem(title: "Done", style: .done, target: nil, action: nil)
        root.navigationItem.rightBarButtonItems = [edit, done]
        let navigation = UINavigationController(rootViewController: root)
        window.rootViewController = navigation
        let appearance = UINavigationBarAppearance()
        appearance.titleTextAttributes = [.foregroundColor: UIColor.red, .font: UIFont.systemFont(ofSize: 20, weight: .bold)]
        appearance.buttonAppearance.normal.titleTextAttributes = [.foregroundColor: UIColor.green]
        appearance.doneButtonAppearance.normal.titleTextAttributes = [.foregroundColor: UIColor.yellow]
        appearance.titlePositionAdjustment = UIOffset(horizontal: 0, vertical: 3)
        navigation.navigationBar.standardAppearance = appearance
        UIKitScene.shared.layout(in: CGSize(width: 320, height: 480))
        let bar = navigation.navigationBar
        let title = label("Inbox", in: bar)
        #expect(title?.textColor == .red)
        #expect(title?.font.pointSize == 20)
        #expect(title?.frame.minY == 12.75)
        #expect(label("Edit", in: bar)?.textColor == .green)
        #expect(label("Done", in: bar)?.textColor == .yellow)
        // An item's own attributes win over its bar's.
        edit.setTitleTextAttributes([.foregroundColor: UIColor.blue], for: .normal)
        root.navigationItem.rightBarButtonItems = [edit, done]
        UIKitScene.shared.layout(in: CGSize(width: 320, height: 480))
        #expect(label("Edit", in: bar)?.textColor == .blue)
        #expect(edit.titleTextAttributes(for: .normal)?[.foregroundColor] as? UIColor == .blue)
    }

    /// Issue 1310: the bar buttons follow the appearance shown, the scroll edge one at the top
    /// and the standard one once the large title has scrolled away, and back.
    @Test func barButtonsFollowTheScrollEdgeAppearanceAsTheTitleCollapses() {
        let window = window()
        let root = UIViewController()
        root.title = "Inbox"
        root.navigationItem.largeTitleDisplayMode = .always
        let edit = UIBarButtonItem(title: "Edit", style: .plain, target: nil, action: nil)
        root.navigationItem.rightBarButtonItem = edit
        let navigation = UINavigationController(rootViewController: root)
        navigation.navigationBar.prefersLargeTitles = true
        window.rootViewController = navigation
        let standard = UINavigationBarAppearance()
        standard.buttonAppearance.normal.titleTextAttributes = [.foregroundColor: UIColor.red, .font: UIFont.systemFont(ofSize: 17)]
        let edge = UINavigationBarAppearance()
        edge.buttonAppearance.normal.titleTextAttributes = [.foregroundColor: UIColor.green, .font: UIFont.systemFont(ofSize: 20)]
        navigation.navigationBar.standardAppearance = standard
        navigation.navigationBar.scrollEdgeAppearance = edge
        UIKitScene.shared.layout(in: CGSize(width: 320, height: 480))
        let bar = navigation.navigationBar
        #expect(label("Edit", in: bar)?.textColor == .green && label("Edit", in: bar)?.font.pointSize == 20)
        let wide = label("Edit", in: bar)?.superview?.frame.width ?? 0
        bar.isCollapsed = true
        UIKitScene.shared.layout(in: CGSize(width: 320, height: 480))
        #expect(label("Edit", in: bar)?.textColor == .red && label("Edit", in: bar)?.font.pointSize == 17)
        // The platter fits the smaller title.
        #expect((label("Edit", in: bar)?.superview?.frame.width ?? 0) < wide)
        bar.isCollapsed = false
        UIKitScene.shared.layout(in: CGSize(width: 320, height: 480))
        #expect(label("Edit", in: bar)?.textColor == .green && label("Edit", in: bar)?.font.pointSize == 20)
        // With no attributes in the standard appearance, the button's own look comes back.
        standard.buttonAppearance.normal.titleTextAttributes = [:]
        navigation.navigationBar.standardAppearance = standard
        bar.isCollapsed = true
        UIKitScene.shared.layout(in: CGSize(width: 320, height: 480))
        #expect(label("Edit", in: bar)?.textColor == .label && label("Edit", in: bar)?.font.pointSize == 17)
    }

    @Test func anItemsAppearanceWinsOverItsBars() {
        let window = window()
        let root = UIViewController()
        root.title = "Mail"
        let navigation = UINavigationController(rootViewController: root)
        window.rootViewController = navigation
        let bars = UINavigationBarAppearance()
        bars.titleTextAttributes = [.foregroundColor: UIColor.red]
        navigation.navigationBar.standardAppearance = bars
        let own = UINavigationBarAppearance()
        own.titleTextAttributes = [.foregroundColor: UIColor.purple]
        root.navigationItem.standardAppearance = own
        UIKitScene.shared.layout(in: CGSize(width: 320, height: 480))
        #expect(label("Mail", in: navigation.navigationBar)?.textColor == .purple)
        // Without appearances, the bar's own title attributes apply.
        root.navigationItem.standardAppearance = nil
        navigation.navigationBar.standardAppearance = UINavigationBarAppearance()
        navigation.navigationBar.titleTextAttributes = [.foregroundColor: UIColor.orange]
        UIKitScene.shared.layout(in: CGSize(width: 320, height: 480))
        #expect(label("Mail", in: navigation.navigationBar)?.textColor == .orange)
    }

    @Test func toolbarButtonsTakeTheAppearance() {
        let window = window()
        let toolbar = UIToolbar(frame: CGRect(x: 0, y: 0, width: 320, height: 48))
        window.addSubview(toolbar)
        let appearance = UIToolbarAppearance()
        appearance.buttonAppearance.normal.titleTextAttributes = [.foregroundColor: UIColor.green]
        appearance.buttonAppearance.disabled.titleTextAttributes = [.foregroundColor: UIColor.gray]
        toolbar.standardAppearance = appearance
        let share = UIBarButtonItem(title: "Share", style: .plain, target: nil, action: nil)
        let delete = UIBarButtonItem(title: "Delete", style: .plain, target: nil, action: nil)
        delete.isEnabled = false
        toolbar.items = [share, delete]
        toolbar.layoutIfNeeded()
        #expect(label("Share", in: toolbar)?.textColor == .green)
        #expect(label("Delete", in: toolbar)?.textColor == .gray)
    }

    @Test func tabItemsTakeTheStackedLayoutsLooks() {
        let window = window()
        let first = UIViewController(), second = UIViewController()
        first.tabBarItem = UITabBarItem(title: "Home", image: UIImage(systemName: "house"), tag: 0)
        second.tabBarItem = UITabBarItem(title: "Inbox", image: UIImage(systemName: "tray"), tag: 1)
        second.tabBarItem.badgeValue = "3"
        let controller = UITabBarController()
        controller.viewControllers = [first, second]
        window.rootViewController = controller
        let appearance = UITabBarAppearance()
        appearance.stackedLayoutAppearance.normal.titleTextAttributes = [.foregroundColor: UIColor.gray]
        appearance.stackedLayoutAppearance.selected.titleTextAttributes = [.foregroundColor: UIColor.orange]
        appearance.stackedLayoutAppearance.normal.titlePositionAdjustment = UIOffset(horizontal: 0, vertical: -2)
        appearance.stackedLayoutAppearance.normal.badgeBackgroundColor = .blue
        controller.tabBar.standardAppearance = appearance
        UIKitScene.shared.layout(in: CGSize(width: 320, height: 480))
        let bar = controller.tabBar
        #expect(label("Home", in: bar)?.textColor == .orange)
        let inbox = label("Inbox", in: bar)
        #expect(inbox?.textColor == .gray)
        #expect(inbox?.frame.minY == 33)
        // The badge's capsule takes the state's background colour.
        let badge = label("3", in: bar)?.superview
        #expect(badge?.backgroundColor == .blue)
        // An item's own badge colour wins.
        second.tabBarItem.badgeColor = .red
        UIKitScene.shared.layout(in: CGSize(width: 320, height: 480))
        #expect(label("3", in: bar)?.superview?.backgroundColor == .red)
    }
}
