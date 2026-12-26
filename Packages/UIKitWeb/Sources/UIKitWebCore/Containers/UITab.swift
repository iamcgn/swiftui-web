// Tabs (iOS 18, Docs/elements/UIKit/Navigation.md): a tab bar controller set up with `tabs`
// instead of `viewControllers`. Each `UITab` names its tab with a title, an image and an
// identifier, and gives its controller from a provider the first time the controller is
// needed; the bar shows the tabs that are not hidden, and `selectedTab` reads and sets the
// selection by tab, as swift-navigation's `bind(selectedTab:)` (EhPanda) does by identifier.
// A `UITabGroup` is one tab of the bar holding child tabs: selecting a child selects the group
// with that child (its managing navigation controller, when it has one, shows the child's
// controller), and `selectedTab` is the child. `UISearchTab` is a tab titled Search with the
// magnifying glass. The sidebar is not here: groups show as single tabs, as on an iPhone.
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif

/// A tab in a tab bar controller: its title, image and identifier, and the controller it shows.
/// With an Objective-C runtime it is an `NSObject`, as UIKit's is, so a delegate's tab methods
/// can be `@objc`.
@preconcurrency @MainActor
open class UITab: UIResponderBase {
    /// The tab's identifier, unique among the controller's tabs.
    public let identifier: String
    open var title: String { didSet { updateItem() } }
    open var image: UIImage? { didSet { updateItem() } }
    open var subtitle: String?
    open var badgeValue: String? { didSet { updateItem() } }
    open var isEnabled = true { didSet { updateItem() } }
    /// A hidden tab leaves the bar (its controller is kept).
    open var isHidden = false { didSet { if isHidden != oldValue { tabBarController?.tabsDidChange() } } }
    open var userInfo: Any?
    /// The tab bar controller that shows the tab (a group's children share their group's).
    public internal(set) weak var tabBarController: UITabBarController?
    /// The group holding the tab, if it is one of a group's children.
    public internal(set) weak var parent: UITabGroup?
    /// Where the tab may go when the user customises the bar (accepted: no customisation here).
    open var preferredPlacement: Placement = .automatic
    open var allowsHiding = false
    open var isHiddenByDefault = false

    let provider: ((UITab) -> UIViewController)?
    private var provided: UIViewController?

    public init(title: String, image: UIImage?, identifier: String, viewControllerProvider: ((UITab) -> UIViewController)? = nil) {
        self.title = title
        self.image = image
        self.identifier = identifier
        provider = viewControllerProvider
        super.init()
    }

    /// Takes the tab (and a group's children) into a tab bar controller, or out of one.
    func adoptController(_ controller: UITabBarController?) { tabBarController = controller }

    /// The tab's controller, made by the provider the first time it's asked for (an empty
    /// controller for a tab with no provider).
    open var viewController: UIViewController? { resolvedViewController }

    var resolvedViewController: UIViewController { providedViewController }

    /// The controller, if it has been made.
    var madeViewController: UIViewController? { provided }

    /// The provider's controller, made once.
    var providedViewController: UIViewController {
        if let provided { return provided }
        let controller = provider?(self) ?? UIViewController()
        provided = controller
        updateItem()
        return controller
    }

    /// The controller's bar item shows the tab's title, image, badge and state (a group's
    /// child leaves it to the group, whose tab the bar shows).
    func updateItem() {
        guard parent == nil, let controller = provided else { return }
        applyItem(to: controller)
    }

    func applyItem(to controller: UIViewController) {
        let item: UITabBarItem = controller.tabBarItem
        item.title = title
        item.image = image
        item.badgeValue = badgeValue
        item.isEnabled = isEnabled
    }
}

extension UITab {
    /// Where a tab goes in a customisable bar.
    public enum Placement: Int, Sendable { case automatic = 0, `default`, optional, movable, pinned, fixed, sidebarOnly }

    /// The groups above the tab, nearest first.
    var ancestors: [UITabGroup] {
        var result: [UITabGroup] = []
        var current = parent
        while let group = current { result.append(group); current = group.parent }
        return result
    }
}

/// A tab holding child tabs (iOS 18). In the bar it is one tab; selecting one of its children
/// selects it with that child.
@preconcurrency @MainActor
open class UITabGroup: UITab {
    open var children: [UITab] { didSet { adopt(oldValue) } }
    /// The child the group shows (setting it to a tab that isn't a child does nothing).
    open var selectedChild: UITab? {
        get { _selectedChild }
        set {
            guard newValue == nil || children.contains(where: { $0 === newValue }) else { return }
            _selectedChild = newValue
            showSelectedChild()
        }
    }
    private weak var _selectedChild: UITab?
    /// The child selected until another is, by identifier.
    open var defaultChildIdentifier: String? { didSet { if _selectedChild == nil { showSelectedChild() } } }
    /// The children's order by identifier (the rest follow in their own order), and that order.
    open var displayOrderIdentifiers: [String] = []
    open var displayOrder: [UITab] {
        let ordered = displayOrderIdentifiers.compactMap { id in children.first { $0.identifier == id } }
        return ordered + children.filter { child in !ordered.contains { $0 === child } }
    }
    open var allowsReordering = false
    open var sidebarActions: [UIAction] = []
    /// A navigation controller showing the selected child's controller as its root, which
    /// the bar shows for the group.
    open var managingNavigationController: UINavigationController? { didSet { showSelectedChild() } }

    public init(title: String, image: UIImage?, identifier: String, children: [UITab], viewControllerProvider: ((UITab) -> UIViewController)? = nil) {
        self.children = children
        super.init(title: title, image: image, identifier: identifier, viewControllerProvider: viewControllerProvider)
        adopt([])
    }

    /// The tab with `identifier` among the children and theirs.
    open func tab(forIdentifier identifier: String) -> UITab? {
        for child in children {
            if child.identifier == identifier { return child }
            if let group = child as? UITabGroup, let found = group.tab(forIdentifier: identifier) { return found }
        }
        return nil
    }

    /// The child shown: the selected one, else the default, else the first.
    var shownChild: UITab? {
        _selectedChild ?? defaultChildIdentifier.flatMap { id in children.first { $0.identifier == id } } ?? children.first
    }

    /// The bar shows the managing navigation controller, else the provider's controller, else
    /// the shown child's.
    override var resolvedViewController: UIViewController {
        let controller: UIViewController
        if let managingNavigationController {
            syncNavigation()
            controller = managingNavigationController
        } else if provider != nil {
            controller = providedViewController
        } else {
            controller = shownChild?.resolvedViewController ?? providedViewController
        }
        applyItem(to: controller)
        return controller
    }

    /// The bar item of the controller the group shows carries the group's title and image.
    override func updateItem() {
        if let controller = managingNavigationController ?? madeViewController ?? shownChild?.madeViewController { applyItem(to: controller) }
    }

    private func adopt(_ old: [UITab]) {
        for tab in old where tab.parent === self && !children.contains(where: { $0 === tab }) { tab.parent = nil; tab.tabBarController = nil }
        for child in children { child.parent = self; child.tabBarController = tabBarController }
        if let selected = _selectedChild, !children.contains(where: { $0 === selected }) { _selectedChild = nil }
        tabBarController?.tabsDidChange()
    }

    /// The managing navigation controller shows the shown child, and the bar the group's
    /// controller, if the group is selected.
    private func showSelectedChild() {
        syncNavigation()
        tabBarController?.tabsDidChange()
    }

    /// The managing navigation controller's root is the shown child's controller.
    private func syncNavigation() {
        guard let navigation = managingNavigationController, let child = shownChild else { return }
        let controller = child.resolvedViewController
        if navigation.viewControllers.first !== controller { navigation.setViewControllers([controller], animated: false) }
    }

    /// Whether `controller` is the controller made for the group or one of its descendants.
    func holds(_ controller: UIViewController) -> Bool {
        if madeViewController === controller || managingNavigationController === controller { return true }
        return children.contains { $0.madeViewController === controller || ($0 as? UITabGroup)?.holds(controller) == true }
    }

    override func adoptController(_ controller: UITabBarController?) {
        super.adoptController(controller)
        for child in children { child.adoptController(controller) }
    }
}

/// The search tab (iOS 18): titled Search with the magnifying glass.
@preconcurrency @MainActor
open class UISearchTab: UITab {
    /// Whether selecting the tab activates its search field (accepted).
    open var automaticallyActivatesSearch = false

    public init(viewControllerProvider: ((UITab) -> UIViewController)? = nil) {
        super.init(title: "Search", image: UIImage(systemName: "magnifyingglass"), identifier: "search", viewControllerProvider: viewControllerProvider)
    }
}

extension UITabBarController {
    /// Makes a tab bar controller showing `tabs`.
    public convenience init(tabs: [UITab]) {
        self.init(nibName: nil, bundle: nil)
        setTabs(tabs, animated: false)
    }

    /// The tabs; setting them shows their controllers (iOS 18).
    public var tabs: [UITab] {
        get { storedTabs }
        set { setTabs(newValue, animated: false) }
    }

    public func setTabs(_ tabs: [UITab], animated: Bool) {
        let selected = selectedTopTab
        for tab in storedTabs where tab.tabBarController === self && !tabs.contains(where: { $0 === tab }) { tab.adoptController(nil) }
        storedTabs = tabs
        for tab in tabs { tab.adoptController(self) }
        showTabs(keeping: selected, animated: animated)
    }

    /// The tab whose controller shows; setting it selects that tab (a hidden tab or one this
    /// controller does not hold leaves the selection as it is).
    /// A group's selected child stands for it: setting a child selects its group with that
    /// child, and reading gives the child.
    public var selectedTab: UITab? {
        get {
            guard let top = selectedTopTab else { return nil }
            var tab: UITab = top
            while let group = tab as? UITabGroup, let child = group.selectedChild { tab = child }
            return tab
        }
        set {
            guard let tab = newValue, !tab.isHidden else { return }
            let chain = [tab] + tab.ancestors.map { $0 as UITab }
            guard let top = chain.last, storedTabs.contains(where: { $0 === top }), !top.isHidden else { return }
            for (child, group) in zip(chain, chain.dropFirst()) { (group as? UITabGroup)?.selectedChild = child }
            selectedViewController = top.resolvedViewController
        }
    }

    /// The tab of the bar that is selected (a group, when a child of one is).
    var selectedTopTab: UITab? {
        guard let selected = selectedViewController else { return nil }
        return storedTabs.first { !$0.isHidden && ($0.resolvedViewController === selected || ($0 as? UITabGroup)?.holds(selected) == true) }
    }

    /// The tab with `identifier`, among the tabs and their groups' children, or nil.
    public func tab(forIdentifier identifier: String) -> UITab? {
        for tab in storedTabs {
            if tab.identifier == identifier { return tab }
            if let group = tab as? UITabGroup, let found = group.tab(forIdentifier: identifier) { return found }
        }
        return nil
    }

    /// The tab whose controller is `controller`, among the bar's tabs.
    func tab(for controller: UIViewController) -> UITab? {
        storedTabs.first { !$0.isHidden && ($0.resolvedViewController === controller || ($0 as? UITabGroup)?.holds(controller) == true) }
    }

    /// A tab was hidden or shown: the bar shows the visible ones.
    func tabsDidChange() { showTabs(keeping: selectedTopTab, animated: false) }

    private func showTabs(keeping selected: UITab?, animated: Bool) {
        let visible = storedTabs.filter { !$0.isHidden }
        setViewControllers(visible.map { $0.resolvedViewController }, animated: animated)
        if let selected, !selected.isHidden, visible.contains(where: { $0 === selected }) {
            selectedViewController = selected.resolvedViewController
        }
    }
}
