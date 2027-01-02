// UINavigationController and UINavigationBar (Docs/elements/UIKit/Navigation.md): a stack of
// view controllers whose top one fills the container, under a translucent bar 10 below the
// safe area's top: an inline title (54 pt bar) or a large one (106.5), items and the back
// button as glass platters. Measured on the iPhone SE simulator (iOS 26).
import WebFoundation   // NSCoder, for init?(coder:)

/// A container view controller that defines a stack-based scheme for navigating hierarchical
/// content.
@preconcurrency @MainActor
open class UINavigationController: UIViewController {
    /// No archive to decode on the web: nil, as for an archive this class cannot read.
    public required init?(coder: NSCoder) { return nil }

    /// The stack, bottom first. Setting it replaces the stack without animation, as
    /// `setViewControllers(_:animated: false)` does.
    open var viewControllers: [UIViewController] {
        get { stack }
        set { setViewControllers(newValue, animated: false) }
    }
    private var stack: [UIViewController] = []
    public let navigationBar = UINavigationBar()
    open weak var delegate: (any UINavigationControllerDelegate)?
    open var isNavigationBarHidden = false { didSet { navigationBar.isHidden = isNavigationBarHidden; viewIfLoaded?.setNeedsLayout() } }
    /// The toolbar floating over the bottom of the screen with the top controller's
    /// `toolbarItems` (hidden by default, as in UIKit). Implicitly unwrapped, as UIKit declares
    /// it, so `toolbar?.` compiles (Hipstapaper's opaque toolbar); it is never nil.
    public private(set) var toolbar: UIToolbar! = UIToolbar()
    open var isToolbarHidden = true { didSet { toolbar.isHidden = isToolbarHidden; viewIfLoaded?.setNeedsLayout() } }
    open func setToolbarHidden(_ hidden: Bool, animated: Bool) { isToolbarHidden = hidden }
    /// The floating platter holding the top item's search field.
    private var searchPlatter: FloatingSearchPlatter?
    private weak var hostedSearchBar: UISearchBar?
    /// A search bar that hides on scroll shows again once the content is pulled past its top.
    private var searchBarRevealed = false
    /// The presented search's results view (or the dimming over the content) while it is active.
    private var searchResultsView: UIView?
    private var searchDimming: UIView?
    open var hidesBarsOnSwipe = false
    open var hidesBarsWhenKeyboardAppears = false
    /// The edge pan that pops interactively: the top screen follows the finger, the one below
    /// slides in behind it; releasing past half the width (or fast) completes the pop.
    public private(set) var interactivePopGestureRecognizer: UIGestureRecognizer?
    private var interactivePop: (top: UIView, previous: UIView, veil: UIView)?

    /// The operation a push or pop performs (`UINavigationControllerDelegate`'s animator).
    #if canImport(ObjectiveC)
    @objc public enum Operation: Int, Sendable { case none = 0, push, pop }
    #else
    public enum Operation: Int, Sendable { case none = 0, push, pop }
    #endif

    public init(rootViewController: UIViewController) {
        super.init(nibName: nil, bundle: nil)
        navigationBar.controller = self
        setViewControllers([rootViewController], animated: false)
    }

    public override init(nibName: String? = nil, bundle: Bundle? = nil) {
        super.init(nibName: nibName, bundle: bundle)
        navigationBar.controller = self
    }

    /// A navigation controller with its own bar and toolbar classes (accepted: the bar and the
    /// toolbar here are always UIKitWeb's, which apps customise through their appearance).
    public init(navigationBarClass: AnyClass?, toolbarClass: AnyClass?) {
        super.init(nibName: nil, bundle: nil)
        navigationBar.controller = self
    }

    open var topViewController: UIViewController? { viewControllers.last }

    // The navigation controller starts its screens' appearance transitions as they slide in
    // and out (showTop); its own transitions reach only the screen on top.
    override var managesChildAppearance: Bool { true }
    override var appearanceChildren: [UIViewController] { topViewController.map { [$0] } ?? [] }
    open var visibleViewController: UIViewController? { presentedViewController ?? topViewController }

    open override func loadView() {
        let view = UIView(frame: UIScreen.main.bounds)
        view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.backgroundColor = .systemBackground
        self.view = view
        view.addSubview(navigationBar)
        toolbar.isFloating = true
        toolbar.isHidden = isToolbarHidden
        view.addSubview(toolbar)
        let edge = InteractivePopRecognizer(navigation: self)
        edge.edges = .left
        edge.addTarget { [weak self] recognizer in self?.handleInteractivePop(recognizer as! UIScreenEdgePanGestureRecognizer) }
        view.addGestureRecognizer(edge)
        interactivePopGestureRecognizer = edge
        showTop()
    }

    // MARK: Interactive pop

    private func handleInteractivePop(_ pan: UIScreenEdgePanGestureRecognizer) {
        guard let view = viewIfLoaded else { return }
        let width = view.bounds.width
        switch pan.state {
        case .began:
            guard viewControllers.count > 1, let top = topViewController?.viewIfLoaded, let previous = viewControllers[viewControllers.count - 2].view else { return }
            previous.frame = CGRect(x: -width / 3, y: 0, width: width, height: view.bounds.height)
            view.insertSubview(previous, belowSubview: top)
            let veil = UIView(frame: view.bounds)
            veil.backgroundColor = UIColor(white: 0, alpha: 0.1)
            veil.isUserInteractionEnabled = false
            view.insertSubview(veil, aboveSubview: previous)
            interactivePop = (top, previous, veil)
            follow(pan)
        case .changed:
            follow(pan)
        case .ended, .cancelled, .failed:
            guard let pop = interactivePop else { return }
            interactivePop = nil
            let progress = min(max(pan.translation(in: view).x / width, 0), 1)
            let completes = pan.state == .ended && (progress > 0.5 || pan.velocity(in: view).x > 300)
            let remaining = completes ? 1 - progress : progress
            UIView.animate(withDuration: Self.slideDuration * Double(remaining), delay: 0, options: .curveEaseOut, animations: {
                pop.top.frame.origin.x = completes ? width : 0
                pop.previous.frame.origin.x = completes ? 0 : -width / 3
                pop.veil.backgroundColor = UIColor(white: 0, alpha: completes ? 0 : 0.1)
            }, completion: { [weak self] _ in
                pop.veil.removeFromSuperview()
                guard let self else { return }
                if completes {
                    // The previous screen is in place: the model pop keeps it and drops the top.
                    self.setViewControllers(Array(self.viewControllers.dropLast()), animated: false)
                } else {
                    pop.previous.removeFromSuperview()
                    pop.previous.frame.origin.x = 0
                }
            })
        default:
            break
        }
    }

    /// The screens follow the finger: the top one by the translation, the one below from a
    /// third of the width behind to its place, the veil fading with it.
    private func follow(_ pan: UIScreenEdgePanGestureRecognizer) {
        guard let pop = interactivePop, let view = viewIfLoaded else { return }
        let width = view.bounds.width
        let progress = min(max(pan.translation(in: view).x / width, 0), 1)
        pop.top.frame.origin.x = progress * width
        pop.previous.frame.origin.x = -width / 3 * (1 - progress)
        pop.veil.backgroundColor = UIColor(white: 0, alpha: 0.1 * (1 - progress))
    }

    // MARK: Large title collapse

    /// Whether the top screen's content has scrolled the large title away.
    private(set) var largeTitleCollapsed = false

    /// A scroll view inside the stack moved (`UIScrollView.contentOffset`). Scrolled past the
    /// large title's height the bar collapses to the inline title (SwiftUI's iOS behaviour,
    /// `Docs/elements/Navigation.md`: the content under the bar stays put, the bar shrinks);
    /// back at the top it expands again.
    func contentDidScroll(_ scrollView: UIScrollView) {
        guard !applyingCollapse, let top = topViewController?.viewIfLoaded, scrollView.isDescendant(of: top), let view = viewIfLoaded else { return }
        if hostedSearchBar != nil, topViewController?.navigationItem.hidesSearchBarWhenScrolling == true {
            // Pulled past the top the hidden search bar comes back; scrolled on it hides again.
            let pulled = scrollView.contentOffset.y + scrollView.adjustedContentInset.top < -1
            let scrolledAway = scrollView.contentOffset.y + scrollView.adjustedContentInset.top >= UINavigationBar.largeTitleHeight
            if pulled != searchBarRevealed, pulled || scrolledAway {
                searchBarRevealed = pulled
                view.setNeedsLayout()
            }
        }
        guard navigationBar.prefersLargeTitles, navigationBar.showsLargeTitleAtRest else { return }
        // How far the content scrolled from its rest under the expanded bar: the offset moves
        // with the inset when the bar collapses (UIScrollView.adjustedContentInsetDidChange), so
        // the sum is the same either way.
        let scrolled = scrollView.contentOffset.y + scrollView.adjustedContentInset.top
        // Collapsed, the content rests exactly where it collapsed (UIKit's bar reopens as the
        // content is pulled past the top): any pull beyond it expands the bar.
        if !largeTitleCollapsed, scrolled >= UINavigationBar.largeTitleHeight {
            largeTitleCollapsed = true
        } else if largeTitleCollapsed, scrolled < UINavigationBar.largeTitleHeight - 0.5 {
            largeTitleCollapsed = false
        } else {
            return
        }
        applyingCollapse = true
        navigationBar.isCollapsed = largeTitleCollapsed
        navigationBar.setNeedsLayout()
        view.setNeedsLayout()
        applyingCollapse = false
    }

    private var applyingCollapse = false

    /// A wheel scroll tried to go above the content's top (`UIScrollView.scroll(by:)`): a
    /// collapsed bar at rest expands.
    func contentDidPullBeyondTop(_ scrollView: UIScrollView) {
        guard largeTitleCollapsed, !applyingCollapse, let top = topViewController?.viewIfLoaded, scrollView.isDescendant(of: top), let view = viewIfLoaded else { return }
        largeTitleCollapsed = false
        applyingCollapse = true
        navigationBar.isCollapsed = false
        navigationBar.setNeedsLayout()
        view.setNeedsLayout()
        applyingCollapse = false
    }

    open func setNavigationBarHidden(_ hidden: Bool, animated: Bool) { isNavigationBarHidden = hidden }

    open func pushViewController(_ viewController: UIViewController, animated: Bool) {
        guard !viewControllers.contains(where: { $0 === viewController }) else { return }
        setViewControllers(viewControllers + [viewController], animated: animated)
    }

    @discardableResult
    open func popViewController(animated: Bool) -> UIViewController? {
        guard viewControllers.count > 1, let popped = viewControllers.last else { return nil }
        setViewControllers(Array(viewControllers.dropLast()), animated: animated)
        return popped
    }

    @discardableResult
    open func popToRootViewController(animated: Bool) -> [UIViewController]? {
        guard viewControllers.count > 1, let root = viewControllers.first else { return nil }
        let popped = Array(viewControllers.dropFirst())
        setViewControllers([root], animated: animated)
        return popped
    }

    @discardableResult
    open func popToViewController(_ viewController: UIViewController, animated: Bool) -> [UIViewController]? {
        guard let index = viewControllers.firstIndex(where: { $0 === viewController }), index < viewControllers.count - 1 else { return nil }
        let popped = Array(viewControllers[(index + 1)...])
        setViewControllers(Array(viewControllers[...index]), animated: animated)
        return popped
    }

    /// Replaces the stack: the old top disappears, the new one appears, the bar follows. An
    /// animated push or pop slides the screens over 0.35 s (the pushed one in from the trailing
    /// edge, the one below moving a third of the width behind a dimming veil, as iOS does).
    open func setViewControllers(_ controllers: [UIViewController], animated: Bool) {
        let oldTop = topViewController
        let isPush = controllers.count > viewControllers.count
        let slides = animated && isViewLoaded && hasAppeared && oldTop != nil && controllers.last !== oldTop && UIView.areAnimationsEnabled
        for controller in viewControllers where !controllers.contains(where: { $0 === controller }) {
            // The old top stays in the hierarchy through its slide out.
            if !(slides && controller === oldTop) { controller.viewIfLoaded?.removeFromSuperview() }
            controller.removeFromParent()
        }
        stack = controllers
        for controller in controllers where controller.parent !== self {
            addChild(controller)
            controller.didMove(toParent: self)
        }
        if controllers.last !== oldTop {
            largeTitleCollapsed = false
            navigationBar.isCollapsed = false
            // The tab bar hides or shows for `hidesBottomBarWhenPushed`.
            tabBarController?.viewIfLoaded?.setNeedsLayout()
        }
        if let newTop = topViewController, newTop !== oldTop {
            delegateWillShow(newTop, animated: animated)
        }
        if isViewLoaded { showTop(previous: oldTop, sliding: slides ? (push: isPush, leaving: oldTop) : nil) }
        if let newTop = topViewController, newTop !== oldTop {
            delegateDidShow(newTop, animated: animated)
        }
    }

    /// The slide's duration.
    static let slideDuration = 0.35

    /// Puts the top controller's view in the container under the bar and hands the bar its items.
    private func showTop(previous: UIViewController? = nil, sliding: (push: Bool, leaving: UIViewController?)? = nil) {
        guard let view = viewIfLoaded else { return }
        let width = view.bounds.width
        var leavingView: UIView?
        if let previous, previous !== topViewController, let old = previous.viewIfLoaded, old.superview === view {
            if hasAppeared { previous.beginAppearanceTransition(false, animated: sliding != nil) }
            if sliding == nil {
                old.removeFromSuperview()
                if hasAppeared { previous.endAppearanceTransition() }
            } else {
                leavingView = old
            }
        }
        if let top = topViewController {
            let content = top.view!
            if content.superview !== view {
                content.frame = view.bounds
                content.autoresizingMask = [.flexibleWidth, .flexibleHeight]
                if hasAppeared { top.beginAppearanceTransition(true, animated: sliding != nil) }
                if let sliding, let leavingView, let previous,
                   let animator = delegateAnimator(for: sliding.push ? .push : .pop, from: previous, to: top) {
                    // The delegate's animator moves the screens itself.
                    view.insertSubview(content, belowSubview: navigationBar)
                    // The screen is in the hierarchy as its transition starts.
                    if hasAppeared { top.deliverViewIsAppearing() }
                    let context = TransitionContext(containerView: view, from: previous, to: top,
                                                    initialFrames: [ObjectIdentifier(previous): leavingView.frame],
                                                    finalFrames: [ObjectIdentifier(top): view.bounds, ObjectIdentifier(previous): leavingView.frame],
                                                    onComplete: { [weak self] completed in
                                                        leavingView.removeFromSuperview()
                                                        leavingView.frame.origin = .zero
                                                        animator.transitionEnded(completed)
                                                        if self?.hasAppeared == true {
                                                            previous.endAppearanceTransition()
                                                            top.endAppearanceTransition()
                                                        }
                                                    })
                    animator.animateTransition(using: context)
                } else if let sliding, let leavingView {
                    // The slide: the pushed screen starts off the trailing edge (a popped one a third
                    // to the leading side, behind) and both move together.
                    let startX: CGFloat = sliding.push ? width : -width / 3
                    content.frame.origin.x = startX
                    if sliding.push { view.insertSubview(content, belowSubview: navigationBar) } else { view.insertSubview(content, belowSubview: leavingView) }
                    let veil = UIView(frame: view.bounds)
                    veil.backgroundColor = UIColor(white: 0, alpha: sliding.push ? 0 : 0.1)
                    veil.isUserInteractionEnabled = false
                    view.insertSubview(veil, aboveSubview: sliding.push ? leavingView : content)
                    if hasAppeared { top.deliverViewIsAppearing() }
                    let previousController = previous
                    UIView.animate(withDuration: Self.slideDuration, delay: 0, options: .curveEaseInOut, animations: {
                        content.frame.origin.x = 0
                        leavingView.frame.origin.x = sliding.push ? -width / 3 : width
                        veil.backgroundColor = UIColor(white: 0, alpha: sliding.push ? 0.1 : 0)
                    }, completion: { [weak self] _ in
                        veil.removeFromSuperview()
                        leavingView.removeFromSuperview()
                        leavingView.frame.origin.x = 0
                        if self?.hasAppeared == true {
                            previousController?.endAppearanceTransition()
                            top.endAppearanceTransition()
                        }
                    })
                } else {
                    view.insertSubview(content, belowSubview: navigationBar)
                    if hasAppeared { top.endAppearanceTransition() }
                }
            }
            // A title or items set later (a hosting controller bridging its content's
            // navigation title and toolbar) rebuild the bar.
            top.navigationItem.onChange = { [weak self] in
                self?.navigationBar.rebuild()
                self?.navigationBar.setNeedsLayout()
            }
        }
        navigationBar.items = viewControllers.map(\.navigationItem)
        toolbar.items = topViewController?.toolbarItems
        hostSearchBar(of: topViewController)
        view.setNeedsLayout()
    }

    func toolbarItemsDidChange(for controller: UIViewController) {
        guard controller === topViewController else { return }
        toolbar.items = controller.toolbarItems
    }

    /// The top item's search controller: its bar sits under the navigation bar as an empty
    /// 60 pt band and its field lives in a glass capsule floating over the bottom.
    private func hostSearchBar(of controller: UIViewController?) {
        let searchBar = controller?.navigationItem.searchController?.searchBar
        guard searchBar !== hostedSearchBar else { return }
        if let old = hostedSearchBar {
            old.hostsFieldExternally = false
            old.removeFromSuperview()
        }
        searchPlatter?.removeFromSuperview()
        searchPlatter = nil
        hostedSearchBar = searchBar
        searchBarRevealed = false
        searchResultsView?.removeFromSuperview()
        searchResultsView = nil
        searchDimming?.removeFromSuperview()
        searchDimming = nil
        guard let searchBar, let view = viewIfLoaded else { return }
        searchBar.hostsFieldExternally = true
        controller?.navigationItem.searchController?.host = self
        view.insertSubview(searchBar, belowSubview: navigationBar)
        let platter = FloatingSearchPlatter(field: searchBar.searchTextField)
        view.addSubview(platter)
        searchPlatter = platter
    }

    /// The search controller became active or inactive, or its text changed.
    func searchPresentationDidChange() {
        guard let controller = topViewController?.navigationItem.searchController, let view = viewIfLoaded else { return }
        let results = controller.searchResultsController
        if controller.showsResults, let results {
            if searchResultsView == nil {
                results.willMove(toParent: self)
                results.loadViewIfNeeded()
                view.insertSubview(results.view, belowSubview: navigationBar)
                searchResultsView = results.view
            }
        } else if let shown = searchResultsView {
            shown.removeFromSuperview()
            searchResultsView = nil
        }
        // Active without results showing: the content is dimmed when the controller obscures it
        // (approximate: UIKit's dim is unmeasured).
        if controller.isActive, searchResultsView == nil, controller.obscuresBackgroundDuringPresentation {
            if searchDimming == nil {
                let dimming = UIView(frame: view.bounds)
                dimming.backgroundColor = UIColor(white: 0, alpha: 0.2)
                view.insertSubview(dimming, belowSubview: navigationBar)
                searchDimming = dimming
            }
        } else {
            searchDimming?.removeFromSuperview()
            searchDimming = nil
        }
        navigationBar.hostsActiveSearch = controller.isActive
        navigationBar.setNeedsLayout()
        view.setNeedsLayout()
    }

    /// Whether the top item's search bar hides until the content is pulled (iOS 26 hides it
    /// while the content can scroll and the item asks for it; uikit/nav/search-results).
    private var searchBarHidesForScrolling: Bool {
        guard let top = topViewController, top.navigationItem.hidesSearchBarWhenScrolling, !searchBarRevealed,
              let scrollView = top.viewIfLoaded?.firstDescendant(where: { $0 is UIScrollView }) as? UIScrollView else { return false }
        return scrollView.contentSize.height > scrollView.bounds.height - scrollView.adjustedContentInset.top - scrollView.adjustedContentInset.bottom
    }

    override func layoutContainedViews() {
        guard let view = viewIfLoaded else { return }
        let top = view.safeAreaInsets.top
        let height = navigationBar.isHidden ? 0 : navigationBar.preferredHeight
        navigationBar.frame = CGRect(x: 0, y: top + UINavigationBar.topOffset, width: view.bounds.width, height: height)
        var contentTop = navigationBar.isHidden ? 0 : navigationBar.frame.maxY
        let searchController = topViewController?.navigationItem.searchController
        let searchActive = searchController?.isActive == true
        let searchHidden = searchBarHidesForScrolling && !searchActive
        if let searchBar = hostedSearchBar {
            if searchActive {
                // Active: the bar takes the navigation bar's place (60 tall at 10), its field
                // inside it with the cancel circle; the results fill the container under it.
                searchBar.hostsFieldExternally = false
                searchBar.isActiveLayout = true
                if searchBar.superview !== navigationBar { navigationBar.addSubview(searchBar) }
                searchBar.frame = CGRect(origin: .zero, size: navigationBar.bounds.size)
                navigationBar.bringSubviewToFront(searchBar)
            } else {
                searchBar.isActiveLayout = false
                searchBar.hostsFieldExternally = true
                if searchBar.superview !== view { view.insertSubview(searchBar, belowSubview: navigationBar) }
                searchBar.frame = CGRect(x: 0, y: contentTop, width: view.bounds.width, height: searchHidden ? 0 : UISearchBar.navigationHeight)
                contentTop = searchBar.frame.maxY
            }
        }
        searchResultsView?.frame = view.bounds
        searchDimming?.frame = view.bounds
        // The floating bar: 76 tall over the bottom safe area, the platters in its top 48.
        let floatingY = view.bounds.height - view.safeAreaInsets.bottom - UIToolbar.floatingHeight
        toolbar.frame = CGRect(x: 0, y: floatingY, width: view.bounds.width, height: UIToolbar.floatingHeight)
        let platterShown = searchPlatter != nil && !searchHidden && !searchActive
        toolbar.isHidden = isToolbarHidden || (toolbar.items ?? []).isEmpty || platterShown
        if let platter = searchPlatter {
            platter.isHidden = !platterShown
            platter.frame = CGRect(x: UIToolbar.floatingInset, y: floatingY, width: view.bounds.width - 2 * UIToolbar.floatingInset, height: UIToolbar.height)
            view.bringSubviewToFront(platter)
        }
        var contentBottom: CGFloat = 0
        if !toolbar.isHidden || platterShown { contentBottom = view.bounds.height - floatingY }
        if let content = topViewController?.viewIfLoaded {
            // A screen mid-slide keeps its x (the animation owns it); its size follows the container.
            if content.frame.size != view.bounds.size { content.frame.size = view.bounds.size }
            if content.layer.animatingGroups.isEmpty, content.frame.origin != .zero, interactivePop == nil { content.frame.origin = .zero }
            content.containerSafeAreaInsets = UIEdgeInsets(top: contentTop, left: 0, bottom: contentBottom, right: 0)
        }
    }
}

#if canImport(ObjectiveC)
/// The methods a navigation controller's delegate implements: an `@objc` protocol of optional
/// methods with the Objective-C runtime, as UIKit's is, so a delegate that forwards to another
/// asks whether it implements one (`base?.navigationController?(_:willShow:animated:)` or
/// `base.responds(to:)`, swift-navigation's NavigationStackController).
@preconcurrency @MainActor
@objc public protocol UINavigationControllerDelegate: NSObjectProtocol {
    @objc optional func navigationController(_ navigationController: UINavigationController, willShow viewController: UIViewController, animated: Bool)
    @objc optional func navigationController(_ navigationController: UINavigationController, didShow viewController: UIViewController, animated: Bool)
    /// The orientations the controller supports (asked of the delegate; the page keeps its own).
    @objc optional func navigationControllerSupportedInterfaceOrientations(_ navigationController: UINavigationController) -> UIInterfaceOrientationMask
    @objc optional func navigationControllerPreferredInterfaceOrientationForPresentation(_ navigationController: UINavigationController) -> UIInterfaceOrientation
    /// An interaction controller for the animator (accepted: transitions here run to completion).
    @objc optional func navigationController(_ navigationController: UINavigationController,
                                             interactionControllerFor animationController: any UIViewControllerAnimatedTransitioning) -> (any UIViewControllerInteractiveTransitioning)?
    /// An animator for a push or pop (nil for the standard slide).
    @objc optional func navigationController(_ navigationController: UINavigationController, animationControllerFor operation: UINavigationController.Operation,
                                             from fromVC: UIViewController, to toVC: UIViewController) -> (any UIViewControllerAnimatedTransitioning)?
}

extension UINavigationController {
    func delegateWillShow(_ viewController: UIViewController, animated: Bool) {
        delegate?.navigationController?(self, willShow: viewController, animated: animated)
    }
    func delegateDidShow(_ viewController: UIViewController, animated: Bool) {
        delegate?.navigationController?(self, didShow: viewController, animated: animated)
    }
    func delegateAnimator(for operation: Operation, from: UIViewController, to: UIViewController) -> (any UIViewControllerAnimatedTransitioning)? {
        delegate?.navigationController?(self, animationControllerFor: operation, from: from, to: to)
    }
}
#else
/// The methods a navigation controller's delegate implements.
@preconcurrency @MainActor
public protocol UINavigationControllerDelegate: AnyObject {
    func navigationController(_ navigationController: UINavigationController, willShow viewController: UIViewController, animated: Bool)
    func navigationController(_ navigationController: UINavigationController, didShow viewController: UIViewController, animated: Bool)
    /// The orientations the controller supports (asked of the delegate; the page keeps its own).
    func navigationControllerSupportedInterfaceOrientations(_ navigationController: UINavigationController) -> UIInterfaceOrientationMask
    func navigationControllerPreferredInterfaceOrientationForPresentation(_ navigationController: UINavigationController) -> UIInterfaceOrientation
    /// An interaction controller for the animator (accepted: transitions here run to completion).
    func navigationController(_ navigationController: UINavigationController,
                              interactionControllerFor animationController: any UIViewControllerAnimatedTransitioning) -> (any UIViewControllerInteractiveTransitioning)?
    /// An animator for a push or pop (nil for the standard slide).
    func navigationController(_ navigationController: UINavigationController, animationControllerFor operation: UINavigationController.Operation,
                              from fromVC: UIViewController, to toVC: UIViewController) -> (any UIViewControllerAnimatedTransitioning)?
}

extension UINavigationControllerDelegate {
    public func navigationController(_ navigationController: UINavigationController, willShow viewController: UIViewController, animated: Bool) {}
    public func navigationController(_ navigationController: UINavigationController, didShow viewController: UIViewController, animated: Bool) {}
    public func navigationControllerSupportedInterfaceOrientations(_ navigationController: UINavigationController) -> UIInterfaceOrientationMask {
        navigationController.topViewController?.supportedInterfaceOrientations ?? .allButUpsideDown
    }
    public func navigationControllerPreferredInterfaceOrientationForPresentation(_ navigationController: UINavigationController) -> UIInterfaceOrientation {
        navigationController.topViewController?.preferredInterfaceOrientationForPresentation ?? .portrait
    }
    public func navigationController(_ navigationController: UINavigationController,
                                     interactionControllerFor animationController: any UIViewControllerAnimatedTransitioning) -> (any UIViewControllerInteractiveTransitioning)? { nil }
    public func navigationController(_ navigationController: UINavigationController, animationControllerFor operation: UINavigationController.Operation,
                                     from fromVC: UIViewController, to toVC: UIViewController) -> (any UIViewControllerAnimatedTransitioning)? { nil }
}

extension UINavigationController {
    func delegateWillShow(_ viewController: UIViewController, animated: Bool) {
        delegate?.navigationController(self, willShow: viewController, animated: animated)
    }
    func delegateDidShow(_ viewController: UIViewController, animated: Bool) {
        delegate?.navigationController(self, didShow: viewController, animated: animated)
    }
    func delegateAnimator(for operation: Operation, from: UIViewController, to: UIViewController) -> (any UIViewControllerAnimatedTransitioning)? {
        delegate?.navigationController(self, animationControllerFor: operation, from: from, to: to)
    }
}
#endif

/// Navigational controls in a bar along the top of the screen.
@preconcurrency @MainActor
open class UINavigationBar: UIView {
    /// No archive to decode on the web: nil, as for an archive this class cannot read.
    public required init?(coder: NSCoder) { return nil }

    /// The bar sits this far below the safe area's top (uikit/nav/basic: y 10 with no status bar).
    static let topOffset: CGFloat = 10
    /// A split view column's bar: the part of the bar under a floating sidebar (the title and
    /// items keep out of it), the items' inset from the edges, and the title's nudge.
    var leadingInset: CGFloat = 0 { didSet { if leadingInset != oldValue { setNeedsLayout() } } }
    var edgeInset: CGFloat = 16 { didSet { if edgeInset != oldValue { setNeedsLayout() } } }
    var titleOffset: CGFloat = 0 { didSet { if titleOffset != oldValue { setNeedsLayout() } } }
    /// The content area's height; the inline bar is one content area.
    static let contentHeight: CGFloat = 54
    /// The large title view's height under the content area.
    static let largeTitleHeight: CGFloat = 52.5

    open var items: [UINavigationItem]? { didSet { rebuild() } }
    open var topItem: UINavigationItem? { items?.last }
    open var backItem: UINavigationItem? { (items?.count ?? 0) > 1 ? items?[items!.count - 2] : nil }
    open var prefersLargeTitles = false { didSet { rebuild() } }
    open var isTranslucent = true
    /// The hairline under the bar (kept; an empty image is how apps hide it).
    open var shadowImage: UIImage?
    private var backgroundImages: [UIBarMetrics: UIImage] = [:]
    /// Sets the bar's background image for the metrics (kept; the bar paints its appearance).
    open func setBackgroundImage(_ backgroundImage: UIImage?, for barMetrics: UIBarMetrics) { backgroundImages[barMetrics] = backgroundImage }
    open func backgroundImage(for barMetrics: UIBarMetrics) -> UIImage? { backgroundImages[barMetrics] }
    open var barStyle = 0
    open var barTintColor: UIColor?
    open var titleTextAttributes: [NSAttributedString.Key: Any]? { didSet { setNeedsLayout() } }
    open var largeTitleTextAttributes: [NSAttributedString.Key: Any]? { didSet { setNeedsLayout() } }
    open var standardAppearance: UINavigationBarAppearance = UINavigationBarAppearance() { didSet { rebuild() } }
    open var scrollEdgeAppearance: UINavigationBarAppearance? { didSet { rebuild() } }
    open var compactAppearance: UINavigationBarAppearance?
    open var compactScrollEdgeAppearance: UINavigationBarAppearance?
    weak var controller: UINavigationController?

    private let titleLabel = UILabel()
    private let largeTitleLabel = UILabel()
    private var backButton: BarPlatterButton?
    private var leftButtons: [BarPlatterButton] = []
    private var rightButtons: [BarPlatterButton] = []

    public override init(frame: CGRect) {
        super.init(frame: frame)
        titleLabel.font = .systemFont(ofSize: 17, weight: .semibold)
        titleLabel.textAlignment = .center
        // A navigation title is a heading to assistive technology (uk-accessibility).
        titleLabel.accessibilityTraits = .header
        addSubview(titleLabel)
        largeTitleLabel.font = .systemFont(ofSize: 34, weight: .bold)
        largeTitleLabel.accessibilityTraits = .header
        addSubview(largeTitleLabel)
    }

    /// Set while the top screen's content has scrolled the large title away.
    var isCollapsed = false { didSet { if isCollapsed != oldValue { setNeedsLayout(); controller?.viewIfLoaded?.setNeedsLayout() } } }

    /// Whether the top item shows a large title (collapsed by scrolling: the inline one).
    var showsLargeTitle: Bool { showsLargeTitleAtRest && !isCollapsed }

    /// Whether the top item would show a large title with its content at the top.
    var showsLargeTitleAtRest: Bool {
        guard prefersLargeTitles, let item = topItem else { return false }
        switch item.largeTitleDisplayMode {
        case .always: return true
        case .never, .inline: return false
        case .automatic: return (items?.count ?? 0) == 1 || (items?.first?.largeTitleDisplayMode == .always)
        }
    }

    /// An active search controller's bar takes the whole bar (60 tall) and hides its content.
    var hostsActiveSearch = false { didSet { if hostsActiveSearch != oldValue { setNeedsLayout(); controller?.viewIfLoaded?.setNeedsLayout() } } }

    var preferredHeight: CGFloat { hostsActiveSearch ? UISearchBar.navigationHeight : Self.contentHeight + (showsLargeTitle ? Self.largeTitleHeight : 0) }

    func rebuild() {
        backButton?.removeFromSuperview()
        backButton = nil
        for button in leftButtons + rightButtons { button.removeFromSuperview() }
        leftButtons = []
        rightButtons = []
        guard let item = topItem else { setNeedsLayout(); return }
        if backItem != nil, !item.hidesBackButton {
            let back = BarPlatterButton(kind: .chevron)
            back.addAction(UIAction { [weak self] _ in _ = self?.controller?.popViewController(animated: true) }, for: .primaryActionTriggered)
            back.accessibilityLabel = "Back"
            addSubview(back)
            backButton = back
        }
        let look = shownAppearance
        for barItem in item.leftBarButtonItems ?? [] where !barItem.isSpace {
            let button = BarPlatterButton(item: barItem)
            button.applyTitleAttributes(BarPlatterButton.titleAttributes(for: barItem, plain: look.buttonAppearance, done: look.doneButtonAppearance))
            addSubview(button)
            leftButtons.append(button)
        }
        for barItem in item.rightBarButtonItems ?? [] where !barItem.isSpace {
            let button = BarPlatterButton(item: barItem)
            button.applyTitleAttributes(BarPlatterButton.titleAttributes(for: barItem, plain: look.buttonAppearance, done: look.doneButtonAppearance))
            addSubview(button)
            rightButtons.append(button)
        }
        controller?.viewIfLoaded?.setNeedsLayout()
        setNeedsLayout()
    }

    /// The appearance the bar shows: the top item's, else the bar's; the scroll edge one while
    /// the content rests at the top (a large title not scrolled away), if there is one.
    var shownAppearance: UINavigationBarAppearance {
        let item = topItem
        if !isCollapsed, let edge = item?.scrollEdgeAppearance ?? scrollEdgeAppearance { return edge }
        return item?.standardAppearance ?? standardAppearance
    }

    open override func layoutSubviews() {
        super.layoutSubviews()
        let item = topItem
        let large = showsLargeTitle && !hostsActiveSearch
        // The titles take the appearance's attributes, or the bar's own when it sets none.
        let look = shownAppearance
        let titleAttributes = look.titleTextAttributes.isEmpty ? (titleTextAttributes ?? [:]) : look.titleTextAttributes
        titleLabel.font = titleAttributes.barFont ?? .systemFont(ofSize: 17, weight: .semibold)
        titleLabel.textColor = titleAttributes.barColor ?? .label
        let largeAttributes = look.largeTitleTextAttributes.isEmpty ? (largeTitleTextAttributes ?? [:]) : look.largeTitleTextAttributes
        largeTitleLabel.font = largeAttributes.barFont ?? .systemFont(ofSize: 34, weight: .bold)
        largeTitleLabel.textColor = largeAttributes.barColor ?? .label
        // The inline title: 24.5 tall at 9.75, centred (uikit/nav/basic); hidden under a large
        // title or an active search.
        titleLabel.text = item?.title
        titleLabel.isHidden = large || item?.titleView != nil || hostsActiveSearch
        backButton?.isHidden = hostsActiveSearch
        for button in leftButtons + rightButtons { button.isHidden = hostsActiveSearch }
        // The buttons follow the appearance shown now: the scroll edge one at the top, the
        // standard one once the content scrolls under the bar (#1310).
        for button in leftButtons + rightButtons {
            guard let barItem = button.item else { continue }
            button.applyTitleAttributes(BarPlatterButton.titleAttributes(for: barItem, plain: look.buttonAppearance, done: look.doneButtonAppearance))
        }
        let titleWidth = titleLabel.intrinsicContentSize.width
        // A split view's secondary under the sidebar centres its title in the uncovered part
        // (`leadingInset`); an overlaid column's title sits 3 left of centre (uikit/split/modes).
        let titleRoom = bounds.width - leadingInset
        let adjustment = look.titlePositionAdjustment
        titleLabel.frame = CGRect(x: leadingInset + ((titleRoom - titleWidth) / 2 * 4).rounded() / 4 + titleOffset + adjustment.horizontal,
                                  y: 9.75 + adjustment.vertical, width: titleWidth, height: 24.5)
        // The large title: 34 pt bold at 16, 49 tall under the content area (uikit/nav/large).
        largeTitleLabel.text = large ? item?.title : nil
        largeTitleLabel.isHidden = !large
        if large { largeTitleLabel.frame = CGRect(x: 16, y: Self.contentHeight, width: largeTitleLabel.intrinsicContentSize.width, height: 49) }
        // Platters: 44 tall from the bar's top, 16 from the edges, 8 apart (uikit/nav/items);
        // a split view's tiled columns keep theirs 10 from the edges (uikit/split/columns).
        var x: CGFloat = leadingInset + edgeInset
        if let backButton {
            backButton.frame = CGRect(x: x, y: 0, width: backButton.platterWidth, height: 44)
            x += backButton.platterWidth + 8
        }
        for button in leftButtons {
            button.frame = CGRect(x: x, y: 0, width: button.platterWidth, height: 44)
            x += button.platterWidth + 8
        }
        var right = bounds.width - edgeInset
        for button in rightButtons {
            button.frame = CGRect(x: right - button.platterWidth, y: 0, width: button.platterWidth, height: 44)
            right -= button.platterWidth + 8
        }
        if let custom = item?.titleView {
            // The title view: its intrinsic size (or what it says fits), at most the room between
            // the items, centred in the bar's content area; off centre only when it has to be.
            if custom.superview !== self { addSubview(custom) }
            let room = CGSize(width: max(0, right - x - 8), height: 44)
            var size = custom.intrinsicContentSize
            if size.width <= 0 || size.height <= 0 { size = custom.sizeThatFits(room) }
            if size.width <= 0 || size.height <= 0 { size = custom.frame.size }
            size.width = min(size.width, room.width)
            size.height = min(size.height, room.height)
            var originX = (bounds.width - size.width) / 2
            originX = min(max(originX, x + 8), right - size.width)
            custom.frame = CGRect(x: originX, y: (44 - size.height) / 2, width: size.width, height: size.height)
        }
    }

    open override func sizeThatFits(_ size: CGSize) -> CGSize { CGSize(width: size.width, height: preferredHeight) }
}

/// A glass platter in a bar (uikit/nav/items): a near-white capsule with a faint shadow holding
/// a 17 pt medium title 16 in, a 23 × 22 image, or the back chevron.
@preconcurrency @MainActor
final class BarPlatterButton: UIControl {
    /// No archive to decode on the web: nil, as for an archive this class cannot read.
    required init?(coder: NSCoder) { return nil }

    enum Kind { case title(String), image(String), chevron, custom(UIView) }
    let kind: Kind
    /// Whether the view was made for a fixture still on its iOS 26 golden (decision 0028).
    private let iOS26Look = UIKitScene.shared._usesIOS26Metrics
    weak var item: UIBarButtonItem?
    private let label = UILabel()
    /// The capsule's height: 44 in a navigation bar, 48 in a toolbar (uikit/toolbar/basic).
    var platterHeight: CGFloat = 44
    /// A `done` item: the capsule filled with the tint, a white semibold title (uikit/toolbar/basic).
    private(set) var isProminent = false

    init(item: UIBarButtonItem, platterHeight: CGFloat = 44) {
        self.item = item
        self.platterHeight = platterHeight
        isProminent = item.style == .done && item.customView == nil
        if let view = item.customView {
            kind = .custom(view)
        } else if let name = item.image?.name, item.image?.isSystemSymbol == true {
            kind = .image(name)
        } else if let name = item.systemImageName {
            kind = .image(name)
        } else {
            kind = .title(item.title ?? item.systemTitle ?? "")
        }
        super.init(frame: .zero)
        // The item's own tint, else the bar's, inherited as any view's is.
        if let tint = item.tintColor { tintColor = tint }
        configure()
        isEnabled = item.isEnabled
        // A custom view takes its own touches and speaks for itself.
        if case .custom = kind { return }
        accessibilityLabel = item.title ?? item.systemTitle ?? item.systemImageName
        // A primary action replaces the button (the item rebuilds its bar when it changes); the
        // target, selector and menu are read when the tap lands, as UIKit reads them, so an item
        // whose `action` or `target` changes after the bar is built sends the current pair.
        if let action = item.primaryAction {
            addAction(action, for: .primaryActionTriggered)
        } else {
            addAction(UIAction { [weak self] _ in self?.itemTapped() }, for: .primaryActionTriggered)
        }
    }

    /// A tap on an item without a primary action: its selector where it has one (the runtime
    /// build; sent with the item as the sender, a nil target going up the responder chain), else
    /// its menu.
    private func itemTapped() {
        guard let item, item.primaryAction == nil else { return }
        #if canImport(ObjectiveC)
        if let selector = item.action as? Selector {
            UIApplication.shared.sendAction(selector, to: item.target, from: item, for: nil)
            return
        }
        #endif
        if let menu = item.menu { MenuPresenter.present(menu, from: self) }
    }

    /// An item's menu opens on a long press when a tap does something else.
    override var longPressMenu: UIMenu? { item?.primaryAction != nil || sendsSelector ? item?.menu : nil }
    /// Whether a tap sends the item's selector (the runtime build), leaving its menu to a long press.
    private var sendsSelector: Bool {
        #if canImport(ObjectiveC)
        return item?.primaryAction == nil && item?.action is Selector
        #else
        return false
        #endif
    }

    init(kind: Kind) {
        self.kind = kind
        super.init(frame: .zero)
        configure()
    }

    private func configure() {
        if case .custom(let view) = kind {
            addSubview(view)
            return
        }
        isAccessibilityElement = true
        accessibilityTraits = .button
        if case .title(let text) = kind {
            label.text = text
            label.font = .systemFont(ofSize: 17, weight: isProminent ? .semibold : .medium)
            label.textColor = isProminent ? .white : (item?.tintColor ?? .label)
            addSubview(label)
        }
    }

    /// A title button takes the font and colour its bar's appearance and its item give it.
    /// Attributes without a font or colour give back the button's own, so a bar whose
    /// appearance changes (the scroll edge one giving way to the standard one) shows the new
    /// look rather than keeping the old one.
    func applyTitleAttributes(_ attributes: [NSAttributedString.Key: Any]) {
        guard case .title = kind else { return }
        label.font = attributes.barFont ?? .systemFont(ofSize: 17, weight: isProminent ? .semibold : .medium)
        label.textColor = attributes.barColor ?? (isProminent ? .white : (item?.tintColor ?? .label))
    }

    /// The title attributes for `item` in a bar whose appearance gives `plain` and `done`
    /// button looks: the look for its style in its state, then the item's own.
    static func titleAttributes(for item: UIBarButtonItem, plain: UIBarButtonItemAppearance, done: UIBarButtonItemAppearance) -> [NSAttributedString.Key: Any] {
        let look = item.style == .done ? done : plain
        return look.state(enabled: item.isEnabled).titleTextAttributes.overlaid(with: item.shownTitleAttributes)
    }

    /// The image a system item draws, at its own size (a 17 pt medium symbol: 23 × 22 for plus,
    /// 24 × 28 for trash, 24.5 × 30 for the share arrow), centred in the capsule.
    static func imageSize(for name: String) -> CGSize {
        switch name {
        case "trash": return CGSize(width: 24, height: 28)
        case "square.and.arrow.up": return CGSize(width: 24.5, height: 30)
        default: return CGSize(width: 23, height: 22)
        }
    }

    /// A title's distance from the capsule's ends: 16 on iOS 27 (12 on iOS 26).
    private var titleInset: CGFloat { iOS26Look ? 12 : 16 }

    /// 44 for an image or the chevron; a title's width plus its insets (uikit/toolbar/basic:
    /// 62.5 for "Edit").
    var platterWidth: CGFloat {
        switch kind {
        case .title: return label.intrinsicContentSize.width + 2 * titleInset
        case .image, .chevron: return platterHeight
        case .custom(let view): return Self.customSize(of: view, height: platterHeight).width
        }
    }

    /// A custom view's size: its frame's when it has one, else its intrinsic size, else the size
    /// its constraints (or `sizeThatFits`) give it, no taller than the bar.
    static func customSize(of view: UIView, height: CGFloat) -> CGSize {
        if view.bounds.width > 0, view.bounds.height > 0 { return view.bounds.size }
        let intrinsic = view.intrinsicContentSize
        if intrinsic.width > 0 {
            return CGSize(width: intrinsic.width, height: intrinsic.height > 0 ? min(intrinsic.height, height) : height)
        }
        let fitted = view.translatesAutoresizingMaskIntoConstraints
            ? view.sizeThatFits(CGSize(width: CGFloat.greatestFiniteMagnitude, height: height))
            : view.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize)
        return CGSize(width: max(0, fitted.width), height: fitted.height > 0 ? min(fitted.height, height) : height)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if case .custom(let view) = kind {
            // Centred down the bar, at its own size.
            let size = Self.customSize(of: view, height: bounds.height)
            view.frame = CGRect(x: 0, y: ((bounds.height - size.height) / 2 * 2).rounded() / 2, width: bounds.width, height: size.height)
            return
        }
        if case .title = kind {
            // The 24.5 pt label sits 9.5 down in a 44 pt platter, 12 down in a 48 pt one.
            let y = platterHeight == 44 ? 9.5 : ((platterHeight - 24.5) / 2 * 2).rounded() / 2
            label.frame = CGRect(x: titleInset, y: y, width: bounds.width - 2 * titleInset, height: 24.5)
        }
    }

    override func drawContent(into list: inout DisplayList, context: PaintContext, style: UIUserInterfaceStyle) {
        // A custom view draws itself, with no platter behind it.
        if case .custom = kind { return }
        let rect = context.absoluteRect(CGRect(origin: .zero, size: bounds.size))
        if isProminent {
            list.append(.beginShadow(RGBA(red: 0, green: 0, blue: 0, alpha: 0.08), radius: 10, offset: CGSize(width: 0, height: 4)))
            list.append(.fillRRect(rect, cornerRadius: rect.height / 2, (tintColor ?? .systemBlue).rgba(for: style)))
            list.append(.endGroup)
        } else {
            GlassPainter.paintPlatter(rect, style: style, into: &list)
        }
        let ink = isProminent ? UIColor.white.rgba(for: style) : (isEnabled ? (item?.tintColor ?? UIColor.label) : UIColor.tertiaryLabel).rgba(for: style)
        switch kind {
        case .image(let name):
            let size = Self.imageSize(for: name)
            let image = CGRect(x: (bounds.width - size.width) / 2, y: (bounds.height - size.height) / 2, width: size.width, height: size.height)
            SymbolPainter.paint(name: name, in: context.absoluteRect(image), color: ink, weight: 500, into: &list)
        case .chevron:
            var chevron = Path()
            let centre = CGPoint(x: rect.midX - 1, y: rect.midY)
            chevron.move(to: CGPoint(x: centre.x + 4.5, y: centre.y - 9))
            chevron.addLine(to: CGPoint(x: centre.x - 4.5, y: centre.y))
            chevron.addLine(to: CGPoint(x: centre.x + 4.5, y: centre.y + 9))
            list.append(.strokePath(chevron, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round), ink))
        case .title, .custom:
            break
        }
    }
}

/// The sizes a bar is drawn at, for its background images.
public enum UIBarMetrics: Int, Sendable {
    case `default` = 0, compact = 1, defaultPrompt = 101, compactPrompt = 102
}

/// Where a bar sits, for its background and shadow images: `any` is the image for every place.
public enum UIBarPosition: Int, Sendable {
    case `any` = 0, bottom = 1, top = 2, topAttached = 3
}

/// The back swipe: an edge pan that begins only with a screen to go back to, as UIKit's own
/// recognizer's delegate refuses it at the root, so the edge stays free for a split view's
/// sidebar pan (or the app's own edge recognizers) on a one-screen stack.
final class InteractivePopRecognizer: UIScreenEdgePanGestureRecognizer {
    weak var navigation: UINavigationController?

    init(navigation: UINavigationController) {
        self.navigation = navigation
        super.init()
    }

    override func mayBegin() -> Bool {
        guard let navigation, navigation.viewControllers.count > 1 else { return false }
        return super.mayBegin()
    }
}
