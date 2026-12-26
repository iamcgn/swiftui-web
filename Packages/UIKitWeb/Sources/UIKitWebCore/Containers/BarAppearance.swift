// Bar appearances (Docs/elements/UIKit/Navigation.md, "Appearances"): UIBarAppearance and its
// navigation bar, toolbar and tab bar kinds, with the item appearances inside them
// (UIBarButtonItemAppearance, UITabBarItemAppearance) and their per-state values.
//
// The values an app sets reach the bars' text and symbols: a navigation bar's title and large
// title take the font and colour of `titleTextAttributes` and `largeTitleTextAttributes`, bar
// button titles those of `buttonAppearance` (or `doneButtonAppearance` for a done item) in
// their normal or disabled state, and tab bar items the stacked layout's normal and selected
// `iconColor`, title attributes and position adjustment, and `badgeBackgroundColor`. A value an
// app leaves unset keeps the measured iOS 26 look. The backgrounds, effects, shadows and
// images are kept: the iOS 26 bars are glass platters over the content, drawn as measured.
//
// The `configureWith…` methods set the backgrounds iOS sets (the chrome material and a 30 %
// black hairline by default, the system background colour when opaque, nothing when
// transparent) and leave the text values alone. `init(barAppearance:)` makes an independent
// copy, item appearances included.

#if os(WASI)
import WebFoundation
#else
import Foundation
#endif

/// The background and shadow common to the bars' appearances.
@preconcurrency @MainActor
open class UIBarAppearance: NSObject {
    public let idiom: UIUserInterfaceIdiom
    open var backgroundEffect: UIBlurEffect?
    open var backgroundColor: UIColor?
    open var backgroundImage: UIImage?
    open var backgroundImageContentMode: UIView.ContentMode = .scaleToFill
    open var shadowColor: UIColor?
    open var shadowImage: UIImage?

    /// A new appearance with the default background (the chrome material and its hairline).
    public init(idiom: UIUserInterfaceIdiom) {
        self.idiom = idiom
        super.init()
        configureWithDefaultBackground()
    }

    public override convenience init() { self.init(idiom: .phone) }

    /// An independent copy of `barAppearance`.
    public required init(barAppearance: UIBarAppearance) {
        idiom = barAppearance.idiom
        super.init()
        backgroundEffect = barAppearance.backgroundEffect
        backgroundColor = barAppearance.backgroundColor
        backgroundImage = barAppearance.backgroundImage
        backgroundImageContentMode = barAppearance.backgroundImageContentMode
        shadowColor = barAppearance.shadowColor
        shadowImage = barAppearance.shadowImage
    }

    /// The translucent material with a hairline under it.
    open func configureWithDefaultBackground() {
        backgroundEffect = UIBlurEffect(style: .systemChromeMaterial)
        backgroundColor = nil
        backgroundImage = nil
        shadowColor = Self.hairline
        shadowImage = nil
    }

    /// The system background colour with a hairline under it.
    open func configureWithOpaqueBackground() {
        backgroundEffect = nil
        backgroundColor = .systemBackground
        backgroundImage = nil
        shadowColor = Self.hairline
        shadowImage = nil
    }

    /// No background and no hairline.
    open func configureWithTransparentBackground() {
        backgroundEffect = nil
        backgroundColor = nil
        backgroundImage = nil
        shadowColor = nil
        shadowImage = nil
    }

    static var hairline: UIColor { UIColor(white: 0, alpha: 0.3) }
}

// MARK: Navigation bars

/// A navigation bar's appearance: the background, the titles' attributes and the buttons'.
@preconcurrency @MainActor
open class UINavigationBarAppearance: UIBarAppearance {
    open var titleTextAttributes: [NSAttributedString.Key: Any] = [:]
    open var largeTitleTextAttributes: [NSAttributedString.Key: Any] = [:]
    open var titlePositionAdjustment = UIOffset.zero
    open var buttonAppearance = UIBarButtonItemAppearance(style: .plain)
    open var doneButtonAppearance = UIBarButtonItemAppearance(style: .done)
    open var backButtonAppearance = UIBarButtonItemAppearance(style: .plain)
    open private(set) var backIndicatorImage: UIImage?
    open private(set) var backIndicatorTransitionMaskImage: UIImage?

    public override init(idiom: UIUserInterfaceIdiom) { super.init(idiom: idiom) }

    public required init(barAppearance: UIBarAppearance) {
        super.init(barAppearance: barAppearance)
        guard let other = barAppearance as? UINavigationBarAppearance else { return }
        titleTextAttributes = other.titleTextAttributes
        largeTitleTextAttributes = other.largeTitleTextAttributes
        titlePositionAdjustment = other.titlePositionAdjustment
        buttonAppearance = UIBarButtonItemAppearance(copying: other.buttonAppearance)
        doneButtonAppearance = UIBarButtonItemAppearance(copying: other.doneButtonAppearance)
        backButtonAppearance = UIBarButtonItemAppearance(copying: other.backButtonAppearance)
        backIndicatorImage = other.backIndicatorImage
        backIndicatorTransitionMaskImage = other.backIndicatorTransitionMaskImage
    }

    /// The back chevron's image and the mask it moves under during a push (both or neither).
    open func setBackIndicatorImage(_ backIndicatorImage: UIImage?, transitionMaskImage: UIImage?) {
        self.backIndicatorImage = backIndicatorImage
        self.backIndicatorTransitionMaskImage = transitionMaskImage
    }
}

// MARK: Toolbars

/// A toolbar's appearance: the background and the buttons'.
@preconcurrency @MainActor
open class UIToolbarAppearance: UIBarAppearance {
    open var buttonAppearance = UIBarButtonItemAppearance(style: .plain)
    open var doneButtonAppearance = UIBarButtonItemAppearance(style: .done)

    public override init(idiom: UIUserInterfaceIdiom) { super.init(idiom: idiom) }

    public required init(barAppearance: UIBarAppearance) {
        super.init(barAppearance: barAppearance)
        guard let other = barAppearance as? UIToolbarAppearance else { return }
        buttonAppearance = UIBarButtonItemAppearance(copying: other.buttonAppearance)
        doneButtonAppearance = UIBarButtonItemAppearance(copying: other.doneButtonAppearance)
    }
}

// MARK: Tab bars

/// A tab bar's appearance: the background, the selection indicator and the items' looks in
/// each layout.
@preconcurrency @MainActor
open class UITabBarAppearance: UIBarAppearance {
    open var stackedLayoutAppearance = UITabBarItemAppearance(style: .stacked)
    open var inlineLayoutAppearance = UITabBarItemAppearance(style: .inline)
    open var compactInlineLayoutAppearance = UITabBarItemAppearance(style: .compactInline)
    open var selectionIndicatorTintColor: UIColor?
    open var selectionIndicatorImage: UIImage?
    open var stackedItemPositioning: UITabBar.ItemPositioning = .automatic
    open var stackedItemSpacing: CGFloat = 0
    open var stackedItemWidth: CGFloat = 0

    public override init(idiom: UIUserInterfaceIdiom) { super.init(idiom: idiom) }

    public required init(barAppearance: UIBarAppearance) {
        super.init(barAppearance: barAppearance)
        guard let other = barAppearance as? UITabBarAppearance else { return }
        stackedLayoutAppearance = UITabBarItemAppearance(copying: other.stackedLayoutAppearance)
        inlineLayoutAppearance = UITabBarItemAppearance(copying: other.inlineLayoutAppearance)
        compactInlineLayoutAppearance = UITabBarItemAppearance(copying: other.compactInlineLayoutAppearance)
        selectionIndicatorTintColor = other.selectionIndicatorTintColor
        selectionIndicatorImage = other.selectionIndicatorImage
        stackedItemPositioning = other.stackedItemPositioning
        stackedItemSpacing = other.stackedItemSpacing
        stackedItemWidth = other.stackedItemWidth
    }
}

extension UITabBar {
    /// How a tab bar spreads its items (kept: the iOS 26 bar packs them in its platter).
    public enum ItemPositioning: Int, Sendable { case automatic = 0, fill, centered }
}

// MARK: Bar button item appearances

/// The look of a bar's buttons of one style in each state.
@preconcurrency @MainActor
open class UIBarButtonItemAppearance: NSObject {
    public let style: UIBarButtonItem.Style
    open var normal = UIBarButtonItemStateAppearance()
    open var highlighted = UIBarButtonItemStateAppearance()
    open var disabled = UIBarButtonItemStateAppearance()
    open var focused = UIBarButtonItemStateAppearance()

    public init(style: UIBarButtonItem.Style) {
        self.style = style
        super.init()
    }

    public override convenience init() { self.init(style: .plain) }

    convenience init(copying other: UIBarButtonItemAppearance) {
        self.init(style: other.style)
        normal = UIBarButtonItemStateAppearance(copying: other.normal)
        highlighted = UIBarButtonItemStateAppearance(copying: other.highlighted)
        disabled = UIBarButtonItemStateAppearance(copying: other.disabled)
        focused = UIBarButtonItemStateAppearance(copying: other.focused)
    }

    /// Back to the system look for `style`: no values of its own in any state.
    open func configureWithDefault(for style: UIBarButtonItem.Style) {
        normal = UIBarButtonItemStateAppearance()
        highlighted = UIBarButtonItemStateAppearance()
        disabled = UIBarButtonItemStateAppearance()
        focused = UIBarButtonItemStateAppearance()
    }

    /// The state's values for an enabled or disabled button.
    func state(enabled: Bool) -> UIBarButtonItemStateAppearance { enabled ? normal : disabled }
}

/// A bar button's look in one state.
@preconcurrency @MainActor
open class UIBarButtonItemStateAppearance: NSObject {
    open var titleTextAttributes: [NSAttributedString.Key: Any] = [:]
    open var titlePositionAdjustment = UIOffset.zero
    open var backgroundImage: UIImage?
    open var backgroundImagePositionAdjustment = UIOffset.zero

    public override init() { super.init() }

    convenience init(copying other: UIBarButtonItemStateAppearance) {
        self.init()
        titleTextAttributes = other.titleTextAttributes
        titlePositionAdjustment = other.titlePositionAdjustment
        backgroundImage = other.backgroundImage
        backgroundImagePositionAdjustment = other.backgroundImagePositionAdjustment
    }
}

// MARK: Tab bar item appearances

/// The look of a tab bar's items in one layout, in each state.
@preconcurrency @MainActor
open class UITabBarItemAppearance: NSObject {
    public enum Style: Int, Sendable { case stacked = 0, inline, compactInline }

    open var normal = UITabBarItemStateAppearance()
    open var selected = UITabBarItemStateAppearance()
    open var disabled = UITabBarItemStateAppearance()
    open var focused = UITabBarItemStateAppearance()

    public init(style: Style) { super.init() }

    public override convenience init() { self.init(style: .stacked) }

    convenience init(copying other: UITabBarItemAppearance) {
        self.init(style: .stacked)
        normal = UITabBarItemStateAppearance(copying: other.normal)
        selected = UITabBarItemStateAppearance(copying: other.selected)
        disabled = UITabBarItemStateAppearance(copying: other.disabled)
        focused = UITabBarItemStateAppearance(copying: other.focused)
    }

    /// Back to the system look for `style`: no values of its own in any state.
    open func configureWithDefault(for style: Style) {
        normal = UITabBarItemStateAppearance()
        selected = UITabBarItemStateAppearance()
        disabled = UITabBarItemStateAppearance()
        focused = UITabBarItemStateAppearance()
    }
}

/// A tab bar item's look in one state.
@preconcurrency @MainActor
open class UITabBarItemStateAppearance: NSObject {
    open var titleTextAttributes: [NSAttributedString.Key: Any] = [:]
    open var titlePositionAdjustment = UIOffset.zero
    open var iconColor: UIColor?
    open var badgeBackgroundColor: UIColor?
    open var badgeTextAttributes: [NSAttributedString.Key: Any] = [:]
    open var badgePositionAdjustment = UIOffset.zero
    open var badgeTitlePositionAdjustment = UIOffset.zero

    public override init() { super.init() }

    convenience init(copying other: UITabBarItemStateAppearance) {
        self.init()
        titleTextAttributes = other.titleTextAttributes
        titlePositionAdjustment = other.titlePositionAdjustment
        iconColor = other.iconColor
        badgeBackgroundColor = other.badgeBackgroundColor
        badgeTextAttributes = other.badgeTextAttributes
        badgePositionAdjustment = other.badgePositionAdjustment
        badgeTitlePositionAdjustment = other.badgeTitlePositionAdjustment
    }
}

// MARK: Applying the attributes

extension Dictionary where Key == NSAttributedString.Key, Value == Any {
    /// The attributes' font, if they set one.
    var barFont: UIFont? { self[.font] as? UIFont }
    /// The attributes' text colour, if they set one.
    var barColor: UIColor? { self[.foregroundColor] as? UIColor }
    /// These attributes with `other`'s on top.
    func overlaid(with other: [NSAttributedString.Key: Any]) -> [NSAttributedString.Key: Any] {
        merging(other) { _, new in new }
    }
}
