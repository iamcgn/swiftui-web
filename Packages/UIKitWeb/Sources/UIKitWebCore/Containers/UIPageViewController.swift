// UIPageViewController (Docs/elements/UIKit/Navigation.md): pages from a data source shown
// one at a time in a paging scroll view of three slots (the neighbours loaded as a drag
// begins), the page indicator the data source's counts bring under them, and
// setViewControllers moving between pages. Measured on the iPhone SE simulator (iOS 26,
// uikit/page/scroll, uikit/page/curl): the scroll style's queuing scroll view spans the view
// widened by the inter-page spacing (−10 … 330 for 20), its slots 320 apart plus the spacing,
// 374 tall under a 26 pt page control centred at the bottom; the page-curl style shows its page
// edge to edge and a finger drags it like the scroll style. An animated setViewControllers on a
// page-curl controller turns the page about its spine (`turnPage`): forward, the old page folds
// away to the spine and uncovers the new one; in reverse, the new page unfolds from the spine
// over the old. The turn is drawn flat, the page narrowing towards the spine, with no curl of
// the paper or shadow, over half a second (not measured). A controller whose spine is in the
// middle shows two pages at once, a spread, side by side (one above the other in a vertical
// book): a drag or a slide moves a whole spread, the data source's pages taken two at a time,
// and a turn folds the leaving page to the spine, then unfolds the arriving one from it.
import WebFoundation   // NSCoder, for init?(coder:)
#if canImport(ObjectiveC)
// `UIInterfaceOrientationMask` as C declares it, which `@objc` delegate methods can return.
@_exported import UIKitWebCTypes
#endif

@preconcurrency @MainActor
public protocol UIPageViewControllerDataSource: AnyObject {
    func pageViewController(_ pageViewController: UIPageViewController, viewControllerBefore viewController: UIViewController) -> UIViewController?
    func pageViewController(_ pageViewController: UIPageViewController, viewControllerAfter viewController: UIViewController) -> UIViewController?
    /// The indicator's page count (0 for none) and the current page.
    func presentationCount(for pageViewController: UIPageViewController) -> Int
    func presentationIndex(for pageViewController: UIPageViewController) -> Int
}

extension UIPageViewControllerDataSource {
    public func presentationCount(for pageViewController: UIPageViewController) -> Int { 0 }
    public func presentationIndex(for pageViewController: UIPageViewController) -> Int { 0 }
}

@preconcurrency @MainActor
public protocol UIPageViewControllerDelegate: AnyObject {
    func pageViewController(_ pageViewController: UIPageViewController, willTransitionTo pendingViewControllers: [UIViewController])
    func pageViewController(_ pageViewController: UIPageViewController, didFinishAnimating finished: Bool, previousViewControllers: [UIViewController], transitionCompleted completed: Bool)
    func pageViewController(_ pageViewController: UIPageViewController, spineLocationFor orientation: UIInterfaceOrientation) -> UIPageViewController.SpineLocation
}

extension UIPageViewControllerDelegate {
    public func pageViewController(_ pageViewController: UIPageViewController, willTransitionTo pendingViewControllers: [UIViewController]) {}
    public func pageViewController(_ pageViewController: UIPageViewController, didFinishAnimating finished: Bool, previousViewControllers: [UIViewController], transitionCompleted completed: Bool) {}
    public func pageViewController(_ pageViewController: UIPageViewController, spineLocationFor orientation: UIInterfaceOrientation) -> UIPageViewController.SpineLocation { .min }
}

#if canImport(ObjectiveC)
/// The orientation of the interface (the browser's window is a portrait phone). An `@objc` enum
/// with the Objective-C runtime, as UIKit's is, so `@objc` delegate methods can return it.
@objc public enum UIInterfaceOrientation: Int, Sendable { case unknown = 0, portrait, portraitUpsideDown, landscapeLeft, landscapeRight }
// `UIInterfaceOrientationMask` is C's here (UIKitWebCTypes, imported above).
// The importer makes it an `OptionSet` but not `Hashable`, which UIKit's is (apps key
// dictionaries and sets by it); the raw value's hash is RawRepresentable's.
extension UIInterfaceOrientationMask: @retroactive Hashable {}
#else
/// The orientation of the interface (the browser's window is a portrait phone).
public enum UIInterfaceOrientation: Int, Sendable { case unknown = 0, portrait, portraitUpsideDown, landscapeLeft, landscapeRight }

/// The orientations a view controller supports.
public struct UIInterfaceOrientationMask: OptionSet, Hashable, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    public static let portrait = UIInterfaceOrientationMask(rawValue: 1 << 1)
    public static let portraitUpsideDown = UIInterfaceOrientationMask(rawValue: 1 << 2)
    public static let landscapeRight = UIInterfaceOrientationMask(rawValue: 1 << 3)
    public static let landscapeLeft = UIInterfaceOrientationMask(rawValue: 1 << 4)
    public static let landscape: UIInterfaceOrientationMask = [.landscapeLeft, .landscapeRight]
    public static let all: UIInterfaceOrientationMask = [.portrait, .portraitUpsideDown, .landscape]
    public static let allButUpsideDown: UIInterfaceOrientationMask = [.portrait, .landscape]
}
#endif

/// A container view controller that manages navigation between pages of content.
@preconcurrency @MainActor
open class UIPageViewController: UIViewController, UIScrollViewDelegate {
    /// No archive to decode on the web: nil, as for an archive this class cannot read.
    public required init?(coder: NSCoder) { return nil }

    public enum TransitionStyle: Int, Sendable { case pageCurl = 0, scroll }
    public enum NavigationOrientation: Int, Sendable { case horizontal = 0, vertical }
    public enum SpineLocation: Int, Sendable { case none = 0, min, mid, max }
    public enum NavigationDirection: Int, Sendable { case forward = 0, reverse }

    public struct OptionsKey: Hashable, Sendable, RawRepresentable {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public static let spineLocation = OptionsKey(rawValue: "UIPageViewControllerOptionSpineLocationKey")
        public static let interPageSpacing = OptionsKey(rawValue: "UIPageViewControllerOptionInterPageSpacingKey")
    }

    public let transitionStyle: TransitionStyle
    public let navigationOrientation: NavigationOrientation
    public let spineLocation: SpineLocation
    public let options: [OptionsKey: Any]?
    open var isDoubleSided = false
    open weak var dataSource: (any UIPageViewControllerDataSource)?
    open weak var delegate: (any UIPageViewControllerDelegate)?
    /// The gesture recognizers a page-curl controller exposes (the scroll view's pan here).
    open var gestureRecognizers: [UIGestureRecognizer] { scrollView.gestureRecognizers ?? [] }
    open private(set) var viewControllers: [UIViewController]?

    /// The gap between pages while scrolling (`OptionsKey.interPageSpacing`).
    let interPageSpacing: CGFloat
    let scrollView = UIScrollView()
    let pageControl = UIPageControl()
    private var slots: [UIView] = []
    /// The controllers in the slots before and after the current page while a drag runs.
    private var neighbours: (before: [UIViewController], after: [UIViewController]) = ([], [])
    /// Whether the controller shows two pages at once: a spine in the middle.
    var showsSpreads: Bool { spineLocation == .mid }
    /// The pages of `controllers` the controller shows: two for a spread, else one.
    private func shown(_ controllers: [UIViewController]?) -> [UIViewController] {
        Array((controllers ?? []).prefix(showsSpreads ? 2 : 1))
    }

    public init(transitionStyle style: TransitionStyle, navigationOrientation: NavigationOrientation, options: [OptionsKey: Any]? = nil) {
        transitionStyle = style
        self.navigationOrientation = navigationOrientation
        self.options = options
        spineLocation = (options?[.spineLocation] as? SpineLocation) ?? ((options?[.spineLocation] as? Int).flatMap(SpineLocation.init(rawValue:))) ?? .min
        interPageSpacing = style == .scroll ? ((options?[.interPageSpacing] as? CGFloat) ?? (options?[.interPageSpacing] as? Double).map { CGFloat($0) } ?? (options?[.interPageSpacing] as? Int).map { CGFloat($0) } ?? 0) : 0
        super.init(nibName: nil, bundle: nil)
    }

    open override func loadView() {
        let view = UIView(frame: UIScreen.main.bounds)
        view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.backgroundColor = .systemBackground
        self.view = view
        scrollView.isPagingEnabled = true
        scrollView.bounces = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.contentInsetAdjustmentBehavior = .never
        scrollView.delegate = self
        view.addSubview(scrollView)
        slots = (0..<3).map { _ in UIView() }
        for slot in slots { scrollView.addSubview(slot) }
        pageControl.isHidden = true
        pageControl.addAction(UIAction { [weak self] _ in self?.pageControlChanged() }, for: .valueChanged)
        view.addSubview(pageControl)
        install(shown(viewControllers), in: 1)
    }

    /// Shows `viewControllers`: one page, or the two of a spread with a spine in the middle.
    /// Animated, a scrolling controller on screen slides the new page in from the side
    /// `direction` names and calls `completion` when it lands; `viewControllers` reads the new
    /// pages at once. A programmatic change tells the delegate nothing, as in UIKit, where only
    /// gesture-driven transitions (a drag, a tap on the page control) report `didFinishAnimating`.
    open func setViewControllers(_ viewControllers: [UIViewController]?, direction: NavigationDirection, animated: Bool, completion: ((Bool) -> Void)? = nil) {
        finishSlide()
        finishTurn()
        if animated, let target = viewControllers?.first, canSlide(to: target) {
            slide(to: viewControllers ?? [], forward: direction == .forward, notifiesDelegate: false, completion: completion)
            return
        }
        if animated, let target = viewControllers?.first, canTurn(to: target) {
            turnPage(to: viewControllers ?? [], forward: direction == .forward, completion: completion)
            return
        }
        showPages(viewControllers, notifiesDelegate: false)
        completion?(true)
    }

    // MARK: Sliding to a page (an animated setViewControllers, a tap on the page control)

    /// A slide in flight: the page coming in, the slot it comes in from, and what to report.
    private struct Slide {
        var targets: [UIViewController]
        var slot: Int
        var previous: [UIViewController]
        var notifiesDelegate: Bool
        var completion: ((Bool) -> Void)?
    }
    private var activeSlide: Slide?

    private func canSlide(to target: UIViewController) -> Bool {
        transitionStyle == .scroll && viewIfLoaded?.window != nil && pitch > 0
            && viewControllers?.first.map { $0 !== target } == true && !scrollView.isDragging
    }

    /// Puts `pages`' first page in the slot after (or before) the current one and scrolls to it;
    /// the page moves to the middle slot when the scroll lands (`finishSlide`).
    private func slide(to pages: [UIViewController], forward: Bool, notifiesDelegate: Bool, completion: ((Bool) -> Void)?) {
        let targets = shown(pages)
        guard !targets.isEmpty else { return }
        let previous = viewControllers ?? []
        let slot = forward ? 2 : 0
        viewControllers = pages
        clear(slot: slot)
        install(targets, in: slot)
        updatePageControl()
        activeSlide = Slide(targets: targets, slot: slot, previous: previous, notifiesDelegate: notifiesDelegate, completion: completion)
        let distance = CGFloat(slot) * pitch
        scrollView.setContentOffset(horizontal ? CGPoint(x: distance, y: 0) : CGPoint(x: 0, y: distance), animated: true)
    }

    /// The slide's scroll landed.
    public func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) { finishSlide() }

    /// Ends a slide in flight (where it landed, or at once when something else needs the
    /// pages): the new page takes the middle slot and the offset recentres on it.
    private func finishSlide() {
        guard let slide = activeSlide else { return }
        activeSlide = nil
        for index in slots.indices where index != slide.slot { clear(slot: index) }
        move(slide.targets, toMiddleFrom: slide.slot)
        scrollView.contentOffset = horizontal ? CGPoint(x: pitch, y: 0) : CGPoint(x: 0, y: pitch)
        viewIfLoaded?.setNeedsLayout()
        if slide.notifiesDelegate {
            delegate?.pageViewController(self, didFinishAnimating: true, previousViewControllers: slide.previous, transitionCompleted: true)
        }
        slide.completion?(true)
    }

    private func showPages(_ viewControllers: [UIViewController]?, notifiesDelegate: Bool) {
        let previous = self.viewControllers ?? []
        self.viewControllers = viewControllers
        if viewIfLoaded != nil {
            for slot in slots.indices { clear(slot: slot) }
            install(shown(viewControllers), in: 1)
            viewIfLoaded?.setNeedsLayout()
        }
        updatePageControl()
        if notifiesDelegate, previous.first !== viewControllers?.first { delegate?.pageViewController(self, didFinishAnimating: true, previousViewControllers: previous, transitionCompleted: true) }
    }

    // MARK: Turning the page (an animated setViewControllers on a page-curl controller)

    /// Seconds a page takes to turn.
    static let turnDuration = 0.5
    /// A turn in flight: the pictures laid over the page, and what to call when it ends.
    private struct Turn {
        var id: Int
        var pictures: [UIView]
        var completion: ((Bool) -> Void)?
    }
    private var activeTurn: Turn?
    private var turns = 0

    private func canTurn(to target: UIViewController) -> Bool {
        transitionStyle == .pageCurl && viewIfLoaded?.window != nil && pitch > 0 && UIView.areAnimationsEnabled && !UIViewAnimationContext.disabled
            && viewControllers?.first.map { $0 !== target } == true && !scrollView.isDragging
    }

    /// The page turned to the spine: a sliver at the spine's edge (the leading one, or the
    /// trailing one for a spine at the end), full height across a horizontal book.
    func turnedToSpine(_ size: CGSize) -> CGAffineTransform {
        let sliver: CGFloat = 0.001
        let sign: CGFloat = spineLocation == .max ? 1 : -1
        if horizontal {
            return CGAffineTransform(translationX: sign * size.width * (1 - sliver) / 2, y: 0).scaledBy(x: sliver, y: 1)
        }
        return CGAffineTransform(translationX: 0, y: sign * size.height * (1 - sliver) / 2).scaledBy(x: 1, y: sliver)
    }

    /// Shows `pages` at once and turns pictures of the old and new pages over them.
    private func turnPage(to pages: [UIViewController], forward: Bool, completion: ((Bool) -> Void)?) {
        guard let view = viewIfLoaded else { return }
        let page = slots[1]
        let before = UIView.picture(of: page)
        showPages(pages, notifiesDelegate: false)
        view.layoutIfNeeded()
        let after = UIView.picture(of: page)
        let frame = page.convert(page.bounds, to: view)
        func picture(_ image: UIImage) -> UIImageView {
            let picture = UIImageView(image: image)
            picture.frame = frame
            picture.isUserInteractionEnabled = false
            return picture
        }
        if showsSpreads {
            turnSpread(from: before, to: after, frame: frame, forward: forward, completion: completion)
            return
        }
        let turning = picture(forward ? before : after)
        var pictures = [turning]
        if !forward {
            // The old page stays under the new one as it unfolds.
            let under = picture(before)
            view.insertSubview(under, aboveSubview: scrollView)
            pictures.insert(under, at: 0)
        }
        view.insertSubview(turning, aboveSubview: pictures.count > 1 ? pictures[0] : scrollView)
        let folded = turnedToSpine(frame.size)
        if !forward { turning.transform = folded }
        turns += 1
        let id = turns
        activeTurn = Turn(id: id, pictures: pictures, completion: completion)
        UIView.animate(withDuration: Self.turnDuration, delay: 0, options: [.curveEaseInOut], animations: {
            turning.transform = forward ? folded : .identity
        }, completion: { [weak self] _ in
            guard let self, self.activeTurn?.id == id else { return }
            // Finished on its own: a turn its completion starts is a new turn and runs.
            self.finishTurn(endingTurnsItStarts: false)
        })
    }

    /// Turns a spread: the leaving page (the trailing one going forward, the leading one going
    /// back) folds to the spine over the arriving spread's page under it, then the arriving
    /// spread's page on the other side unfolds from the spine over the old one, each in half
    /// the turn's time.
    private func turnSpread(from before: UIImage, to after: UIImage, frame: CGRect, forward: Bool, completion: ((Bool) -> Void)?) {
        guard let view = viewIfLoaded else { return }
        // The leaving side is the trailing half going forward; the arriving page shows on the other.
        let leavingSide = forward ? 1 : 0
        let arrivingSide = 1 - leavingSide
        let staying = halfPicture(of: before, side: arrivingSide, in: frame)
        let leaving = halfPicture(of: before, side: leavingSide, in: frame)
        let arriving = halfPicture(of: after, side: arrivingSide, in: frame)
        view.insertSubview(staying, aboveSubview: scrollView)
        view.insertSubview(leaving, aboveSubview: staying)
        view.insertSubview(arriving, aboveSubview: leaving)
        arriving.transform = foldedToSpine(side: arrivingSide, size: staying.bounds.size)
        turns += 1
        let id = turns
        activeTurn = Turn(id: id, pictures: [staying, leaving, arriving], completion: completion)
        let half = Self.turnDuration / 2
        let leavingFolded = foldedToSpine(side: leavingSide, size: leaving.bounds.size)
        UIView.animate(withDuration: half, delay: 0, options: [.curveEaseIn], animations: {
            leaving.transform = leavingFolded
        }, completion: nil)
        UIView.animate(withDuration: half, delay: half, options: [.curveEaseOut], animations: {
            arriving.transform = .identity
        }, completion: { [weak self] _ in
            guard let self, self.activeTurn?.id == id else { return }
            self.finishTurn(endingTurnsItStarts: false)
        })
    }

    /// One half of a spread's picture (`side` 0 the leading half, 1 the trailing), cut from
    /// `image` laid over `frame`.
    private func halfPicture(of image: UIImage, side: Int, in frame: CGRect) -> UIView {
        let half: CGRect
        if horizontal {
            let width = frame.width / 2
            half = CGRect(x: frame.minX + CGFloat(side) * width, y: frame.minY, width: width, height: frame.height)
        } else {
            let height = frame.height / 2
            half = CGRect(x: frame.minX, y: frame.minY + CGFloat(side) * height, width: frame.width, height: height)
        }
        let clip = UIView(frame: half)
        clip.clipsToBounds = true
        clip.isUserInteractionEnabled = false
        let picture = UIImageView(image: image)
        picture.frame = CGRect(x: frame.minX - half.minX, y: frame.minY - half.minY, width: frame.width, height: frame.height)
        clip.addSubview(picture)
        return clip
    }

    /// A spread's half folded to the spine at the middle: a sliver at its edge nearest the
    /// spine (the trailing edge of the leading half, the leading edge of the trailing half).
    func foldedToSpine(side: Int, size: CGSize) -> CGAffineTransform {
        let sliver: CGFloat = 0.001
        let sign: CGFloat = side == 0 ? 1 : -1
        if horizontal {
            return CGAffineTransform(translationX: sign * size.width * (1 - sliver) / 2, y: 0).scaledBy(x: sliver, y: 1)
        }
        return CGAffineTransform(translationX: 0, y: sign * size.height * (1 - sliver) / 2).scaledBy(x: 1, y: sliver)
    }

    /// Ends a turn in flight (as it finishes, or at once when the pages change again). When
    /// the pages change again, a turn the ended turn's completion starts is ended too, so none
    /// is left behind with its pictures over the page (a completion that keeps starting turns
    /// is cut off after a few). A turn that finished on its own leaves the one its completion
    /// starts to run, and that one's completion waits for its own animation.
    private func finishTurn(endingTurnsItStarts: Bool = true) {
        var ended = 0
        while let turn = activeTurn {
            activeTurn = nil
            for picture in turn.pictures { picture.removeFromSuperview() }
            ended += 1
            guard ended <= Self.chainedTurnLimit else { continue }
            turn.completion?(true)
            if !endingTurnsItStarts { return }
        }
    }
    static let chainedTurnLimit = 32

    // MARK: Slots

    private var horizontal: Bool { navigationOrientation == .horizontal }
    private var showsIndicator: Bool { transitionStyle == .scroll && (dataSource?.presentationCount(for: self) ?? 0) > 0 }
    private var pageSize: CGSize {
        guard let view = viewIfLoaded else { return .zero }
        return CGSize(width: view.bounds.width, height: view.bounds.height - (showsIndicator ? UIPageControl.height : 0))
    }
    private var pitch: CGFloat { (horizontal ? pageSize.width : pageSize.height) + interPageSpacing }

    private func install(_ controller: UIViewController, in slot: Int) {
        guard controller.parent !== self || controller.viewIfLoaded?.superview !== slots[slot] else { return }
        if controller.parent !== self { addChild(controller) }
        controller.loadViewIfNeeded()
        controller.view.frame = CGRect(origin: .zero, size: slots[slot].bounds.size)
        controller.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        slots[slot].addSubview(controller.view)
        controller.didMove(toParent: self)
    }

    /// Installs a page or a spread's pages in `slot`, in reading order, and lays them out.
    private func install(_ controllers: [UIViewController], in slot: Int) {
        for controller in controllers { install(controller, in: slot) }
        layOut(slot: slots[slot])
    }

    /// Moves the pages that came in at `slot` to the middle slot, in reading order.
    private func move(_ controllers: [UIViewController], toMiddleFrom slot: Int) {
        for controller in controllers { if let pageView = controller.viewIfLoaded { slots[1].addSubview(pageView) } }
        layOut(slot: slots[1])
    }

    /// A slot's pages: one fills it; a spread's two share it, the first on the leading half
    /// (the top in a vertical book).
    private func layOut(slot: UIView) {
        let views = slot.subviews
        let size = slot.bounds.size
        guard showsSpreads, views.count == 2 else {
            for view in views { view.frame = CGRect(origin: .zero, size: size) }
            return
        }
        if horizontal {
            let half = size.width / 2
            views[0].frame = CGRect(x: 0, y: 0, width: half, height: size.height)
            views[1].frame = CGRect(x: half, y: 0, width: size.width - half, height: size.height)
        } else {
            let half = size.height / 2
            views[0].frame = CGRect(x: 0, y: 0, width: size.width, height: half)
            views[1].frame = CGRect(x: 0, y: half, width: size.width, height: size.height - half)
        }
    }

    private func clear(slot: Int) {
        for subview in slots[slot].subviews {
            if let child = children.first(where: { $0.viewIfLoaded === subview }) {
                child.willMove(toParent: nil)
                subview.removeFromSuperview()
                child.removeFromParent()
            } else {
                subview.removeFromSuperview()
            }
        }
    }

    open override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        guard let view = viewIfLoaded else { return }
        // A finger stopped the slide's scroll short: the slide ends where the page was going.
        if activeSlide != nil, !scrollView.isAnimatingScroll { finishSlide() }
        let size = pageSize
        let spacing = interPageSpacing
        if horizontal {
            scrollView.frame = CGRect(x: -spacing / 2, y: 0, width: size.width + spacing, height: size.height)
            scrollView.contentSize = CGSize(width: 3 * (size.width + spacing), height: size.height)
            for (index, slot) in slots.enumerated() { slot.frame = CGRect(x: spacing / 2 + CGFloat(index) * (size.width + spacing), y: 0, width: size.width, height: size.height) }
        } else {
            scrollView.frame = CGRect(x: 0, y: -spacing / 2, width: size.width, height: size.height + spacing)
            scrollView.contentSize = CGSize(width: size.width, height: 3 * (size.height + spacing))
            for (index, slot) in slots.enumerated() { slot.frame = CGRect(x: 0, y: spacing / 2 + CGFloat(index) * (size.height + spacing), width: size.width, height: size.height) }
        }
        for slot in slots { layOut(slot: slot) }
        if !scrollView.isDragging, !scrollView.isDecelerating, activeSlide == nil { scrollView.contentOffset = horizontal ? CGPoint(x: pitch, y: 0) : CGPoint(x: 0, y: pitch) }
        pageControl.isHidden = !showsIndicator
        if showsIndicator {
            let width = pageControl.sizeThatFits(.zero).width
            pageControl.frame = CGRect(x: ((view.bounds.width - width) / 2).rounded(), y: view.bounds.height - UIPageControl.height, width: width, height: UIPageControl.height)
        }
    }

    private func updatePageControl() {
        guard let dataSource else { pageControl.numberOfPages = 0; return }
        pageControl.numberOfPages = dataSource.presentationCount(for: self)
        pageControl.currentPage = dataSource.presentationIndex(for: self)
        viewIfLoaded?.setNeedsLayout()
    }

    private func pageControlChanged() {
        guard let current = viewControllers?.first, let dataSource else { return }
        let index = dataSource.presentationIndex(for: self)
        let target = pageControl.currentPage > index ? dataSource.pageViewController(self, viewControllerAfter: current) : pageControl.currentPage < index ? dataSource.pageViewController(self, viewControllerBefore: current) : nil
        guard let target else { return }
        finishSlide()
        if canSlide(to: target) {
            slide(to: [target], forward: pageControl.currentPage > index, notifiesDelegate: true, completion: nil)
        } else {
            showPages([target], notifiesDelegate: true)
        }
    }

    // MARK: Dragging between pages

    public func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        finishSlide()
        finishTurn()
        let current = shown(viewControllers)
        guard let first = current.first, let last = current.last, let dataSource else { return }
        neighbours = (pages(before: first, from: dataSource), pages(after: last, from: dataSource))
        install(neighbours.before, in: 0)
        install(neighbours.after, in: 2)
        // Without a neighbour the content ends at the current page.
        let pitch = self.pitch
        let start = neighbours.before.isEmpty ? pitch : 0
        let end = neighbours.after.isEmpty ? 2 * pitch : 3 * pitch
        if horizontal {
            scrollView.contentInset = UIEdgeInsets(top: 0, left: -start, bottom: 0, right: -(3 * pitch - end))
        } else {
            scrollView.contentInset = UIEdgeInsets(top: -start, left: 0, bottom: -(3 * pitch - end), right: 0)
        }
        delegate?.pageViewController(self, willTransitionTo: neighbours.before + neighbours.after)
    }

    /// The page before `page`, or the spread before it: the data source's two pages before,
    /// in reading order.
    private func pages(before page: UIViewController, from dataSource: UIPageViewControllerDataSource) -> [UIViewController] {
        guard let previous = dataSource.pageViewController(self, viewControllerBefore: page) else { return [] }
        guard showsSpreads, let earlier = dataSource.pageViewController(self, viewControllerBefore: previous) else { return [previous] }
        return [earlier, previous]
    }

    /// The page after `page`, or the spread after it: the data source's two pages after.
    private func pages(after page: UIViewController, from dataSource: UIPageViewControllerDataSource) -> [UIViewController] {
        guard let next = dataSource.pageViewController(self, viewControllerAfter: page) else { return [] }
        guard showsSpreads, let later = dataSource.pageViewController(self, viewControllerAfter: next) else { return [next] }
        return [next, later]
    }

    /// A paging scroll view always settles on a page with an animation that ends here.
    public func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) { settlePage() }

    /// The drag ended on a slot: the slot's page becomes the current one.
    private func settlePage() {
        let position = horizontal ? scrollView.contentOffset.x : scrollView.contentOffset.y
        let slot = Int((position / pitch).rounded())
        let previous = viewControllers ?? []
        let targets = slot <= 0 ? neighbours.before : slot >= 2 ? neighbours.after : []
        scrollView.contentInset = .zero
        if !targets.isEmpty {
            viewControllers = targets
            for index in slots.indices where index != slot { clear(slot: index) }
            // The pages move to the middle slot and the offset recentres on them.
            move(targets, toMiddleFrom: slot)
            updatePageControl()
            delegate?.pageViewController(self, didFinishAnimating: true, previousViewControllers: previous, transitionCompleted: true)
        } else {
            for index in [0, 2] { clear(slot: index) }
            delegate?.pageViewController(self, didFinishAnimating: true, previousViewControllers: previous, transitionCompleted: false)
        }
        neighbours = ([], [])
        scrollView.contentOffset = horizontal ? CGPoint(x: pitch, y: 0) : CGPoint(x: 0, y: pitch)
        viewIfLoaded?.setNeedsLayout()
    }
}
