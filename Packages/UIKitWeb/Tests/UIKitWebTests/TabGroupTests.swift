// Tab groups and the search tab (Containers/UITab.swift): a UITabGroup is one tab of the bar
// holding child tabs, selecting a child selects the group with that child, a managing
// navigation controller shows the selected child, and the delegate hears selections by tab.
import Testing
import UIKit
@testable import UIKitWebCore

@Suite @MainActor struct TabGroupTests {
    final class Selections: NSObject, UITabBarControllerDelegate {
        var refused: Set<String> = []
        var selected: [String] = []
        func tabBarController(_ tabBarController: UITabBarController, shouldSelectTab tab: UITab) -> Bool { !refused.contains(tab.identifier) }
        func tabBarController(_ tabBarController: UITabBarController, didSelectTab selectedTab: UITab, previousTab: UITab?) {
            selected.append("\(previousTab?.identifier ?? "none")>\(selectedTab.identifier)")
        }
    }

    private func window() -> UIWindow {
        let scene = UIKitScene.shared
        scene.removeAllWindows()
        scene.textEngine = SyntheticTextEngine()
        scene.configureScreen(size: CGSize(width: 320, height: 480), scale: 2)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        window.makeKeyAndVisible()
        return window
    }

    private func tab(_ title: String, _ identifier: String) -> UITab {
        UITab(title: title, image: nil, identifier: identifier) { tab in
            let controller = UIViewController()
            controller.title = tab.title
            return controller
        }
    }

    @Test func aGroupIsOneTabOfTheBarHoldingItsChildren() {
        let window = window()
        let home = tab("Home", "home"), inbox = tab("Inbox", "inbox"), archive = tab("Archive", "archive")
        let mail = UITabGroup(title: "Mail", image: nil, identifier: "mail", children: [inbox, archive])
        let search = UISearchTab { _ in UIViewController() }
        let controller = UITabBarController(tabs: [home, mail, search])
        window.rootViewController = controller
        UIKitScene.shared.layout(in: CGSize(width: 320, height: 480))
        #expect(controller.tabBar.items?.map { $0.title } == ["Home", "Mail", "Search"], "\(controller.tabBar.items?.map { $0.title } ?? [])")
        #expect(search.title == "Search" && search.image != nil)
        #expect(inbox.parent === mail && archive.tabBarController === controller && home.parent == nil)
        #expect(controller.tab(forIdentifier: "archive") === archive && mail.tab(forIdentifier: "inbox") === inbox)
        // Selecting a child selects its group with that child; the group's tab shows it.
        controller.selectedTab = archive
        #expect(controller.selectedIndex == 1 && mail.selectedChild === archive)
        #expect(controller.selectedTab === archive && controller.selectedViewController === archive.viewController)
        #expect(controller.tabBar.items?[1].title == "Mail")
        mail.selectedChild = inbox
        #expect(controller.selectedIndex == 1 && controller.selectedTab === inbox && controller.selectedViewController === inbox.viewController)
        // A tab that isn't a child can't be the group's selected child.
        mail.selectedChild = home
        #expect(mail.selectedChild === inbox)
        // Display order follows the identifiers given, the rest after.
        mail.displayOrderIdentifiers = ["archive"]
        #expect(mail.displayOrder.map { $0.identifier } == ["archive", "inbox"])
        // Children taken out leave the group.
        mail.children = [archive]
        #expect(inbox.parent == nil && inbox.tabBarController == nil && mail.selectedChild == nil)
        #expect(controller.selectedIndex == 1 && controller.selectedViewController === archive.viewController)
    }

    @Test func aManagingNavigationControllerShowsTheSelectedChild() {
        let window = window()
        let inbox = tab("Inbox", "inbox"), archive = tab("Archive", "archive")
        let mail = UITabGroup(title: "Mail", image: nil, identifier: "mail", children: [inbox, archive])
        let navigation = UINavigationController()
        mail.managingNavigationController = navigation
        mail.defaultChildIdentifier = "archive"
        let controller = UITabBarController(tabs: [tab("Home", "home"), mail])
        window.rootViewController = controller
        UIKitScene.shared.layout(in: CGSize(width: 320, height: 480))
        #expect(controller.viewControllers?[1] === navigation && navigation.tabBarItem.title == "Mail")
        #expect(navigation.viewControllers.first === archive.viewController)
        controller.selectedTab = inbox
        #expect(controller.selectedViewController === navigation && navigation.viewControllers.count == 1 && navigation.viewControllers.first === inbox.viewController)
    }

    @Test func theDelegateHearsSelectionsByTab() {
        let window = window()
        let home = tab("Home", "home"), settings = tab("Settings", "settings"), locked = tab("Locked", "locked")
        let controller = UITabBarController(tabs: [home, settings, locked])
        let selections = Selections()
        selections.refused = ["locked"]
        controller.delegate = selections
        window.rootViewController = controller
        UIKitScene.shared.layout(in: CGSize(width: 320, height: 480))
        // Settings chosen in the bar, then Locked, which the delegate refuses.
        let buttons = controller.tabBar.subviews.compactMap { $0 as? UIControl }.sorted { $0.frame.minX < $1.frame.minX }
        #expect(buttons.count == 3)
        for button in buttons.dropFirst() { button.sendActions(for: .primaryActionTriggered) }
        #expect(controller.selectedTab === settings, "\(controller.selectedTab?.identifier ?? "none")")
        #expect(selections.selected.last == "home>settings", "\(selections.selected)")
        #expect(!selections.selected.contains { $0.hasSuffix(">locked") })
    }
}
