// The items bars show (Docs/elements/UIKit/Navigation.md): a navigation item per view
// controller (title, bar button items, large title mode), bar button items (a title, an image
// or a system item, with an action), tab bar items.
import WebFoundation   // NSAttributedString.Key, for the title text attributes

/// An abstract superclass for items that can be added to a bar that appears at the bottom or
/// top of the screen. Rooted as the responders are (`UIResponderBase`, `NSObject` with the
/// runtime), as UIKit's is an `NSObject`: an `@objc` action method can take the item that sent
/// it (SwiftyFORM's toolbar, `@objc func nextButtonAction(_ sender: UIBarButtonItem)`, which its
/// `#selector` names).
@preconcurrency @MainActor
open class UIBarItem: UIResponderBase {
    open var title: String? { didSet { itemDidChange() } }
    open var image: UIImage? { didSet { itemDidChange() } }
    open var isEnabled = true { didSet { itemDidChange() } }
    open var tag = 0
    open var imageInsets = UIEdgeInsets.zero
    open var accessibilityLabel: String?
    open var accessibilityIdentifier: String?

    public override init() { super.init() }

    private var titleAttributesByState: [UInt: [NSAttributedString.Key: Any]] = [:]

    /// The title's attributes in a state (font and foreground colour reach the bar's button).
    open func setTitleTextAttributes(_ attributes: [NSAttributedString.Key: Any]?, for state: UIControl.State) {
        titleAttributesByState[state.rawValue] = attributes
        itemDidChange()
    }

    open func titleTextAttributes(for state: UIControl.State) -> [NSAttributedString.Key: Any]? {
        titleAttributesByState[state.rawValue]
    }

    /// The title attributes a button shows with: the disabled state's when disabled, falling
    /// back to the normal state's.
    var shownTitleAttributes: [NSAttributedString.Key: Any] {
        let normal = titleAttributesByState[UIControl.State.normal.rawValue] ?? [:]
        guard !isEnabled, let disabled = titleAttributesByState[UIControl.State.disabled.rawValue] else { return normal }
        return normal.overlaid(with: disabled)
    }

    /// The bar showing the item, told when it changes.
    var onChange: (@MainActor () -> Void)?
    func itemDidChange() { onChange?() }
}

/// A specialized button for placement on a toolbar, navigation bar, or shortcuts bar.
@preconcurrency @MainActor
open class UIBarButtonItem: UIBarItem {
    /// `prominent` is iOS 26's filled, tinted item, drawn as `done` is (Dime's Done button).
    public enum Style: Int, Sendable { case plain = 0, done = 2, prominent = 3 }
    /// Which items a bar keeps when it is too narrow for all of them (iOS 27.1); every item
    /// fits a page's bar, so it changes nothing there.
    public struct VisibilityPriority: Hashable, Sendable, RawRepresentable {
        public let rawValue: Int
        public init(rawValue: Int) { self.rawValue = rawValue }
        public static let low = VisibilityPriority(rawValue: 250)
        public static let `default` = VisibilityPriority(rawValue: 500)
        public static let high = VisibilityPriority(rawValue: 750)
    }
    open var visibilityPriority: VisibilityPriority = .default
    public enum SystemItem: Int, Sendable {
        case done = 0, cancel, edit, save, add, flexibleSpace, fixedSpace, compose, reply, action, organize, bookmarks, search, refresh, stop, camera, trash, play, pause, rewind, fastForward, undo, redo, close
    }

    open var style: Style = .plain
    open var systemItem: SystemItem?
    open var width: CGFloat = 0
    open var tintColor: UIColor?
    open var primaryAction: UIAction? { didSet { itemDidChange() } }
    open var menu: UIMenu?
    /// The target and action of the classic initializer. With the Objective-C runtime (decision
    /// 0023) a tap sends the action, a selector, to the target; without it there is nothing to
    /// send them with, and `primaryAction` is the way to act on a tap.
    open weak var target: AnyObject?
    open var action: Any?
    /// A view the bar shows in the item's place, at the view's own size and with no platter of
    /// its own; it takes its own touches, so the item's action is not sent.
    open var customView: UIView? { didSet { itemDidChange() } }

    public override init() { super.init() }

    /// An item showing `customView` (KeyboardToolbar's tool buttons).
    public convenience init(customView: UIView) {
        self.init()
        self.customView = customView
    }

    public convenience init(title: String?, style: Style = .plain, target: AnyObject? = nil, action: Any? = nil) {
        self.init()
        self.title = title
        self.style = style
        self.target = target
        self.action = action
    }

    public convenience init(image: UIImage?, style: Style = .plain, target: AnyObject? = nil, action: Any? = nil) {
        self.init()
        self.image = image
        self.style = style
        self.target = target
        self.action = action
    }

    public convenience init(barButtonSystemItem systemItem: SystemItem, target: AnyObject? = nil, action: Any? = nil) {
        self.init()
        self.systemItem = systemItem
        self.target = target
        self.action = action
    }

    public convenience init(title: String? = nil, image: UIImage? = nil, primaryAction: UIAction?, menu: UIMenu? = nil) {
        self.init()
        self.title = title ?? primaryAction?.title
        self.image = image ?? primaryAction?.image
        self.primaryAction = primaryAction
        self.menu = menu
    }

    /// A space of the width between items (UIKit's default with no width: 8 points).
    public static func fixedSpace(_ width: CGFloat) -> UIBarButtonItem {
        let item = UIBarButtonItem(barButtonSystemItem: .fixedSpace)
        item.width = width
        return item
    }
    public static func fixedSpace() -> UIBarButtonItem { fixedSpace(8) }
    /// A space that takes what the bar has left over.
    public static func flexibleSpace() -> UIBarButtonItem { UIBarButtonItem(barButtonSystemItem: .flexibleSpace) }

    public convenience init(systemItem: SystemItem, primaryAction: UIAction?, menu: UIMenu? = nil) {
        self.init()
        self.systemItem = systemItem
        self.primaryAction = primaryAction
        self.menu = menu
    }

    /// The symbol a system item shows (the substrate's glyph table names).
    var systemImageName: String? {
        switch systemItem {
        case .add?: return "plus"
        case .done?, .save?: return nil
        case .edit?: return nil
        case .compose?: return "square.and.pencil"
        case .reply?: return "arrowshape.turn.up.left"
        case .action?: return "square.and.arrow.up"
        case .organize?: return "folder"
        case .bookmarks?: return "book"
        case .search?: return "magnifyingglass"
        case .refresh?: return "arrow.clockwise"
        case .stop?: return "xmark"
        case .camera?: return "camera"
        case .trash?: return "trash"
        case .play?: return "play.fill"
        case .pause?: return "pause.fill"
        case .rewind?: return "backward.fill"
        case .fastForward?: return "forward.fill"
        case .undo?: return "arrow.uturn.backward"
        case .redo?: return "arrow.uturn.forward"
        case .close?: return "xmark"
        default: return nil
        }
    }

    /// The title a system item shows.
    var systemTitle: String? {
        switch systemItem {
        case .done?: return "Done"
        case .cancel?: return "Cancel"
        case .edit?: return "Edit"
        case .save?: return "Save"
        default: return nil
        }
    }

    var isSpace: Bool { systemItem == .flexibleSpace || systemItem == .fixedSpace }
}

/// An item in a tab bar.
@preconcurrency @MainActor
open class UITabBarItem: UIBarItem {
    public enum SystemItem: Int, Sendable { case more = 0, favorites, featured, topRated, recents, contacts, history, bookmarks, search, downloads, mostRecent, mostViewed }

    open var selectedImage: UIImage?
    open var badgeValue: String? { didSet { itemDidChange() } }
    open var badgeColor: UIColor? { didSet { itemDidChange() } }
    /// Moves the title from where the bar puts it.
    open var titlePositionAdjustment = UIOffset.zero { didSet { itemDidChange() } }
    private var badgeAttributesByState: [UInt: [NSAttributedString.Key: Any]] = [:]

    open func setBadgeTextAttributes(_ textAttributes: [NSAttributedString.Key: Any]?, for state: UIControl.State) {
        badgeAttributesByState[state.rawValue] = textAttributes
        itemDidChange()
    }

    open func badgeTextAttributes(for state: UIControl.State) -> [NSAttributedString.Key: Any]? {
        badgeAttributesByState[state.rawValue]
    }

    public override init() { super.init() }

    public convenience init(title: String?, image: UIImage?, tag: Int) {
        self.init()
        self.title = title
        self.image = image
        self.tag = tag
    }

    public convenience init(title: String?, image: UIImage?, selectedImage: UIImage?) {
        self.init()
        self.title = title
        self.image = image
        self.selectedImage = selectedImage
    }

    public convenience init(tabBarSystemItem systemItem: SystemItem, tag: Int) {
        self.init()
        self.tag = tag
        switch systemItem {
        case .search: title = "Search"; image = UIImage(systemName: "magnifyingglass")
        case .favorites: title = "Favorites"; image = UIImage(systemName: "star")
        case .bookmarks: title = "Bookmarks"; image = UIImage(systemName: "book")
        case .history, .recents: title = systemItem == .history ? "History" : "Recents"; image = UIImage(systemName: "clock")
        case .contacts: title = "Contacts"; image = UIImage(systemName: "person")
        case .downloads: title = "Downloads"; image = UIImage(systemName: "arrow.down.circle")
        default: title = "More"; image = UIImage(systemName: "ellipsis")
        }
    }
}

/// The items a navigation bar shows for a view controller.
@preconcurrency @MainActor
open class UINavigationItem {
    public enum LargeTitleDisplayMode: Int, Sendable { case automatic = 0, always, never, inline }
    public enum BackButtonDisplayMode: Int, Sendable { case `default` = 0, generic, minimal }

    open var title: String? { didSet { onChange?() } }
    open var titleView: UIView? { didSet { onChange?() } }
    open var prompt: String?
    open var backButtonTitle: String? { didSet { onChange?() } }
    open var backButtonDisplayMode: BackButtonDisplayMode = .default
    open var hidesBackButton = false { didSet { onChange?() } }
    open var largeTitleDisplayMode: LargeTitleDisplayMode = .automatic { didSet { onChange?() } }
    /// The bar's appearances while this item is on top (the bar's own where nil).
    open var standardAppearance: UINavigationBarAppearance? { didSet { onChange?() } }
    open var compactAppearance: UINavigationBarAppearance? { didSet { onChange?() } }
    open var scrollEdgeAppearance: UINavigationBarAppearance? { didSet { onChange?() } }
    open var compactScrollEdgeAppearance: UINavigationBarAppearance? { didSet { onChange?() } }
    open var leftBarButtonItems: [UIBarButtonItem]? { didSet { onChange?() } }
    open var rightBarButtonItems: [UIBarButtonItem]? { didSet { onChange?() } }
    open var leftItemsSupplementBackButton = false
    open var backBarButtonItem: UIBarButtonItem?
    open var searchController: UISearchController? { didSet { onChange?() } }
    open var hidesSearchBarWhenScrolling = true
    open var preferredSearchBarPlacement: UINavigationItem.SearchBarPlacement = .automatic { didSet { onChange?() } }
    public enum SearchBarPlacement: Int, Sendable { case automatic = 0, inline, stacked, integrated, integratedCentered, integratedButton }

    open var leftBarButtonItem: UIBarButtonItem? {
        get { leftBarButtonItems?.first }
        set { leftBarButtonItems = newValue.map { [$0] } }
    }
    open var rightBarButtonItem: UIBarButtonItem? {
        get { rightBarButtonItems?.first }
        set { rightBarButtonItems = newValue.map { [$0] } }
    }

    public init() {}
    public init(title: String) { self.title = title }

    open func setRightBarButton(_ item: UIBarButtonItem?, animated: Bool) { rightBarButtonItem = item }
    open func setLeftBarButton(_ item: UIBarButtonItem?, animated: Bool) { leftBarButtonItem = item }
    open func setHidesBackButton(_ hidesBackButton: Bool, animated: Bool) { self.hidesBackButton = hidesBackButton }

    /// The bar showing the item.
    var onChange: (@MainActor () -> Void)?
}

extension UIViewController {
    /// The navigation item used to represent the view controller in a parent's navigation bar.
    public var navigationItem: UINavigationItem {
        if let item = storedNavigationItem { return item }
        let item = UINavigationItem()
        item.title = title
        storedNavigationItem = item
        return item
    }

    /// The tab bar item that represents the view controller in a tab bar.
    public var tabBarItem: UITabBarItem! {
        get {
            if let item = storedTabBarItem { return item }
            let item = UITabBarItem()
            item.title = title
            storedTabBarItem = item
            return item
        }
        set { storedTabBarItem = newValue }
    }

    /// The nearest ancestor that is a navigation controller.
    public var navigationController: UINavigationController? {
        var node: UIViewController? = parent
        while let current = node {
            if let navigation = current as? UINavigationController { return navigation }
            node = current.parent
        }
        return nil
    }

    /// The nearest ancestor that is a tab bar controller.
    public var tabBarController: UITabBarController? {
        var node: UIViewController? = parent
        while let current = node {
            if let tabs = current as? UITabBarController { return tabs }
            node = current.parent
        }
        return nil
    }
}
