// UIScrollView (Docs/elements/UIKit/UIScrollView.md): content scrolled by the bounds origin,
// wheel scrolling from the host, finger panning through a pan recognizer, momentum after a pan
// on the scene's frame clock (UIKit's deceleration rate: the velocity keeps 0.998 of itself per
// millisecond), rubber banding past the edges, paging, and the indicators UIKit shows while
// the content moves (3 pt bars 3 in from the edges and the ends, black at 35 %, uikit/textview).
import WebFoundation   // NSCoder, for init?(coder:)

#if canImport(ObjectiveC)
/// The methods a scroll view's delegate implements: an `@objc` protocol of optional methods
/// with the Objective-C runtime, as UIKit's is, so a delegate that forwards to another asks
/// whether it implements one (`delegate?.scrollViewDidScroll?(scrollView)`) and an `@objc`
/// protocol can refine it (GistHub's `ImageScrollViewDelegate`).
@preconcurrency @MainActor
@objc public protocol UIScrollViewDelegate: NSObjectProtocol {
    @objc optional func scrollViewDidScroll(_ scrollView: UIScrollView)
    @objc optional func scrollViewWillBeginDragging(_ scrollView: UIScrollView)
    @objc optional func scrollViewWillEndDragging(_ scrollView: UIScrollView, withVelocity velocity: CGPoint, targetContentOffset: UnsafeMutablePointer<CGPoint>)
    @objc optional func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool)
    @objc optional func scrollViewWillBeginDecelerating(_ scrollView: UIScrollView)
    @objc optional func scrollViewDidEndDecelerating(_ scrollView: UIScrollView)
    @objc optional func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView)
    @objc optional func viewForZooming(in scrollView: UIScrollView) -> UIView?
    @objc optional func scrollViewWillBeginZooming(_ scrollView: UIScrollView, with view: UIView?)
    @objc optional func scrollViewDidEndZooming(_ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat)
    @objc optional func scrollViewDidZoom(_ scrollView: UIScrollView)
    @objc optional func scrollViewShouldScrollToTop(_ scrollView: UIScrollView) -> Bool
    @objc optional func scrollViewDidScrollToTop(_ scrollView: UIScrollView)
    @objc optional func scrollViewDidChangeAdjustedContentInset(_ scrollView: UIScrollView)
}

/// What the scroll view tells and asks its delegate, with UIKit's answer for a method it
/// doesn't implement.
extension UIScrollViewDelegate {
    func _webDidScroll(_ scrollView: UIScrollView) { scrollViewDidScroll?(scrollView) }
    func _webWillBeginDragging(_ scrollView: UIScrollView) { scrollViewWillBeginDragging?(scrollView) }
    func _webWillEndDragging(_ scrollView: UIScrollView, velocity: CGPoint, target: UnsafeMutablePointer<CGPoint>) {
        scrollViewWillEndDragging?(scrollView, withVelocity: velocity, targetContentOffset: target)
    }
    func _webDidEndDragging(_ scrollView: UIScrollView, willDecelerate: Bool) { scrollViewDidEndDragging?(scrollView, willDecelerate: willDecelerate) }
    func _webWillBeginDecelerating(_ scrollView: UIScrollView) { scrollViewWillBeginDecelerating?(scrollView) }
    func _webDidEndDecelerating(_ scrollView: UIScrollView) { scrollViewDidEndDecelerating?(scrollView) }
    func _webDidEndScrollingAnimation(_ scrollView: UIScrollView) { scrollViewDidEndScrollingAnimation?(scrollView) }
    func _webViewForZooming(_ scrollView: UIScrollView) -> UIView? { viewForZooming?(in: scrollView) ?? nil }
    func _webWillBeginZooming(_ scrollView: UIScrollView, _ view: UIView?) { scrollViewWillBeginZooming?(scrollView, with: view) }
    func _webDidEndZooming(_ scrollView: UIScrollView, _ view: UIView?, _ scale: CGFloat) { scrollViewDidEndZooming?(scrollView, with: view, atScale: scale) }
    func _webDidZoom(_ scrollView: UIScrollView) { scrollViewDidZoom?(scrollView) }
    func _webShouldScrollToTop(_ scrollView: UIScrollView) -> Bool { scrollViewShouldScrollToTop?(scrollView) ?? true }
    func _webDidScrollToTop(_ scrollView: UIScrollView) { scrollViewDidScrollToTop?(scrollView) }
    func _webDidChangeAdjustedContentInset(_ scrollView: UIScrollView) { scrollViewDidChangeAdjustedContentInset?(scrollView) }
}
#else
/// The methods a scroll view's delegate implements.
@preconcurrency @MainActor
public protocol UIScrollViewDelegate: AnyObject {
    func scrollViewDidScroll(_ scrollView: UIScrollView)
    func scrollViewWillBeginDragging(_ scrollView: UIScrollView)
    func scrollViewWillEndDragging(_ scrollView: UIScrollView, withVelocity velocity: CGPoint, targetContentOffset: UnsafeMutablePointer<CGPoint>)
    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool)
    func scrollViewWillBeginDecelerating(_ scrollView: UIScrollView)
    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView)
    func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView)
    func viewForZooming(in scrollView: UIScrollView) -> UIView?
    func scrollViewWillBeginZooming(_ scrollView: UIScrollView, with view: UIView?)
    func scrollViewDidEndZooming(_ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat)
    func scrollViewDidZoom(_ scrollView: UIScrollView)
    func scrollViewShouldScrollToTop(_ scrollView: UIScrollView) -> Bool
    func scrollViewDidScrollToTop(_ scrollView: UIScrollView)
    func scrollViewDidChangeAdjustedContentInset(_ scrollView: UIScrollView)
}

extension UIScrollViewDelegate {
    public func scrollViewDidScroll(_ scrollView: UIScrollView) {}
    public func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {}
    public func scrollViewWillEndDragging(_ scrollView: UIScrollView, withVelocity velocity: CGPoint, targetContentOffset: UnsafeMutablePointer<CGPoint>) {}
    public func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {}
    public func scrollViewWillBeginDecelerating(_ scrollView: UIScrollView) {}
    public func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {}
    public func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) {}
    public func viewForZooming(in scrollView: UIScrollView) -> UIView? { nil }
    public func scrollViewWillBeginZooming(_ scrollView: UIScrollView, with view: UIView?) {}
    public func scrollViewDidEndZooming(_ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat) {}
    public func scrollViewDidZoom(_ scrollView: UIScrollView) {}
    public func scrollViewShouldScrollToTop(_ scrollView: UIScrollView) -> Bool { true }
    public func scrollViewDidScrollToTop(_ scrollView: UIScrollView) {}
    public func scrollViewDidChangeAdjustedContentInset(_ scrollView: UIScrollView) {}
}

/// What the scroll view tells and asks its delegate (every method has a default here).
extension UIScrollViewDelegate {
    func _webDidScroll(_ scrollView: UIScrollView) { scrollViewDidScroll(scrollView) }
    func _webWillBeginDragging(_ scrollView: UIScrollView) { scrollViewWillBeginDragging(scrollView) }
    func _webWillEndDragging(_ scrollView: UIScrollView, velocity: CGPoint, target: UnsafeMutablePointer<CGPoint>) {
        scrollViewWillEndDragging(scrollView, withVelocity: velocity, targetContentOffset: target)
    }
    func _webDidEndDragging(_ scrollView: UIScrollView, willDecelerate: Bool) { scrollViewDidEndDragging(scrollView, willDecelerate: willDecelerate) }
    func _webWillBeginDecelerating(_ scrollView: UIScrollView) { scrollViewWillBeginDecelerating(scrollView) }
    func _webDidEndDecelerating(_ scrollView: UIScrollView) { scrollViewDidEndDecelerating(scrollView) }
    func _webDidEndScrollingAnimation(_ scrollView: UIScrollView) { scrollViewDidEndScrollingAnimation(scrollView) }
    func _webViewForZooming(_ scrollView: UIScrollView) -> UIView? { viewForZooming(in: scrollView) }
    func _webWillBeginZooming(_ scrollView: UIScrollView, _ view: UIView?) { scrollViewWillBeginZooming(scrollView, with: view) }
    func _webDidEndZooming(_ scrollView: UIScrollView, _ view: UIView?, _ scale: CGFloat) { scrollViewDidEndZooming(scrollView, with: view, atScale: scale) }
    func _webDidZoom(_ scrollView: UIScrollView) { scrollViewDidZoom(scrollView) }
    func _webShouldScrollToTop(_ scrollView: UIScrollView) -> Bool { scrollViewShouldScrollToTop(scrollView) }
    func _webDidScrollToTop(_ scrollView: UIScrollView) { scrollViewDidScrollToTop(scrollView) }
    func _webDidChangeAdjustedContentInset(_ scrollView: UIScrollView) { scrollViewDidChangeAdjustedContentInset(scrollView) }
}
#endif

/// A view that allows the scrolling and zooming of its contained views.
@preconcurrency @MainActor
open class UIScrollView: UIView {
    /// No archive to decode on the web: nil, as for an archive this class cannot read.
    public required init?(coder: NSCoder) { return nil }

    public enum IndicatorStyle: Int, Sendable { case `default` = 0, black, white }
    public enum ContentInsetAdjustmentBehavior: Int, Sendable { case automatic = 0, scrollableAxes, never, always }
    public enum KeyboardDismissMode: Int, Sendable {
        case none = 0, onDrag, interactive
        /// iOS 16: the keyboard and its accessory view both go when a drag starts.
        case onDragWithAccessory
        /// iOS 16: the keyboard and its accessory view both go as the finger reaches them.
        case interactiveWithAccessory
    }

    open var contentSize = CGSize.zero { didSet { clampOffset(); retargetScrollAnimation(); setNeedsDisplay() } }

    /// The guide for the scrolled content: its leading and top edges are the content's origin,
    /// and the size constraints give it (a subview pinned to its four edges, say) becomes
    /// `contentSize` at each layout pass.
    public var contentLayoutGuide: UILayoutGuide {
        if let guide = layoutState.contentGuide { return guide }
        let guide = UILayoutGuide()
        guide.identifier = "UIScrollView-contentLayoutGuide"
        guide.isScrollContent = true
        guide.attach(to: self)
        layoutState.contentGuide = guide
        setNeedsLayout()
        return guide
    }

    /// The guide for the scroll view's own frame, untouched by scrolling: content made as wide
    /// as it scrolls only vertically.
    public var frameLayoutGuide: UILayoutGuide {
        systemGuide(&layoutState.frameGuide, insets: { view in
            // The guide sits over the visible part of the content: at the bounds origin.
            let origin = view.bounds.origin
            return UIEdgeInsets(top: origin.y, left: origin.x, bottom: -origin.y, right: -origin.x)
        })
    }
    open var contentInset = UIEdgeInsets.zero { didSet { clampOffset() } }
    /// The content inset plus the safe area the scroll view lies under, per
    /// `contentInsetAdjustmentBehavior`: `.never` adds nothing, `.always` the whole safe area,
    /// `.automatic` and `.scrollableAxes` the safe area along the axes the content scrolls on
    /// (ios/representable/safearea-scroll-ignored: a scroll view under a bar starts its content
    /// below the bar).
    open var adjustedContentInset: UIEdgeInsets {
        var insets = contentInset
        // A refreshing control holds the content below itself.
        if let refreshControl, refreshControl.isRefreshing { insets.top += refreshControl.preferredHeight }
        let safe = safeAreaInsets
        switch contentInsetAdjustmentBehavior {
        case .never: break
        case .always:
            insets.top += safe.top; insets.bottom += safe.bottom; insets.left += safe.left; insets.right += safe.right
        case .automatic, .scrollableAxes:
            // `.automatic` also adjusts a view controller's first scroll view that cannot scroll
            // (uikit/nav/scroll-inset: short content still starts under the bar).
            let controllersFirst = contentInsetAdjustmentBehavior == .automatic && superview?.owningViewController != nil && superview?.subviews.first === self
            if alwaysBounceVertical || controllersFirst || contentSize.height + contentInset.top + contentInset.bottom > bounds.height + 0.5 {
                insets.top += safe.top; insets.bottom += safe.bottom
            }
            if alwaysBounceHorizontal || contentSize.width + contentInset.left + contentInset.right > bounds.width + 0.5 {
                insets.left += safe.left; insets.right += safe.right
            }
        }
        return insets
    }
    open var contentInsetAdjustmentBehavior: ContentInsetAdjustmentBehavior = .automatic { didSet { adjustedContentInsetDidChange() } }

    // MARK: Pull to refresh (Controls/UIRefreshControl.swift)

    /// The refresh control above the content: a subview at the content's top, 60 above it
    /// while refreshing (uikit/scroll/refresh).
    open var refreshControl: UIRefreshControl? {
        didSet {
            guard refreshControl !== oldValue else { return }
            if let oldValue { oldValue.scrollView = nil; oldValue.removeFromSuperview() }
            if let refreshControl {
                refreshControl.scrollView = self
                addSubview(refreshControl)
            }
            refreshStateDidChange()
        }
    }

    /// The control began or ended refreshing: the inset follows (the offset keeps its distance
    /// from the inset edge, so content at rest moves with the control) and the control moves.
    func refreshStateDidChange() {
        adjustedContentInsetDidChange()
        setNeedsLayout()
    }
    /// How far a drag has pulled the content past its top (before the rubber band).
    private var pullDistance: CGFloat = 0 {
        didSet {
            guard let refreshControl, !refreshControl.isRefreshing else { return }
            refreshControl.isHidden = pullDistance <= 0
            refreshControl.pullFraction = min(1, pullDistance / UIRefreshControl.threshold)
        }
    }
    /// The adjusted inset the offset was last clamped against: the offset moves with the
    /// adjustment, so content keeps its distance from the inset edge (at rest it stays at the
    /// top; scrolled under a collapsing large title it rises by the collapse, as UIKit's table
    /// does in uikit/nav/search-results).
    private var appliedAdjustedInset = UIEdgeInsets.zero

    /// The safe area or the behaviour changed: the offset follows the new adjusted inset.
    open func adjustedContentInsetDidChange() {
        let adjusted = adjustedContentInset
        guard adjusted != appliedAdjustedInset else { return }
        var offset = contentOffset
        offset.y += appliedAdjustedInset.top - adjusted.top
        offset.x += appliedAdjustedInset.left - adjusted.left
        appliedAdjustedInset = adjusted
        contentOffset = clamped(offset)
        setNeedsLayout()
        delegate?._webDidChangeAdjustedContentInset(self)
    }

    override open func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        adjustedContentInsetDidChange()
    }
    open var isScrollEnabled = true
    open var isPagingEnabled = false
    /// Where a drag settles instead of a page: an orthogonal section's group paging
    /// (Containers/UICollectionView.swift) answers the offset for the release offset and velocity.
    var snapTarget: ((CGPoint, CGPoint) -> CGPoint)?
    /// Whether a drag past the left and right edges stretches on and springs back (iOS 17.4).
    open var bouncesHorizontally = true
    /// Whether a drag past the top and bottom edges stretches on and springs back (iOS 17.4).
    open var bouncesVertically = true
    /// Sets both axes' bouncing; reads whether either bounces.
    open var bounces: Bool {
        get { bouncesHorizontally || bouncesVertically }
        set { bouncesHorizontally = newValue; bouncesVertically = newValue }
    }
    /// Whether a hardware keyboard's arrows, Page Up and Down, Home and End and the space bar
    /// scroll the content (iOS 17; `scroll(for:)`).
    open var allowsKeyboardScrolling = true
    /// Where content smaller than the scroll view rests (iOS 17.4): (0, 0) at the top leading
    /// corner, (0.5, 0.5) in the middle, (1, 1) at the bottom trailing corner, per axis.
    open var contentAlignmentPoint: CGPoint = .zero { didSet { clampOffset() } }
    /// The edge effects made so far, by edge (top, left, bottom, right).
    var edgeEffects: [Int: UIScrollEdgeEffect] = [:]
    open var alwaysBounceVertical = false
    open var alwaysBounceHorizontal = false
    open var showsVerticalScrollIndicator = true
    open var showsHorizontalScrollIndicator = true
    open var indicatorStyle: IndicatorStyle = .default
    open var isDirectionalLockEnabled = false
    open var scrollsToTop = true
    open var keyboardDismissMode: KeyboardDismissMode = .none
    open var delaysContentTouches = true
    open var canCancelContentTouches = true
    open weak var delegate: (any UIScrollViewDelegate)?

    // MARK: Zooming (uikit/scroll/zoom): the delegate's view scales about the content's origin
    // (its frame stays at zero and the content size follows it); a pinch zooms about its centre.

    open var minimumZoomScale: CGFloat = 1
    open var maximumZoomScale: CGFloat = 1
    open var bouncesZoom = true
    public private(set) var isZooming = false
    public private(set) var pinchGestureRecognizer: UIPinchGestureRecognizer?
    private var pinchStartScale: CGFloat = 1
    private var pinchAnchor = CGPoint.zero   // the content point under the pinch's centre, unscaled
    open var zoomScale: CGFloat {
        get { _zoomScale }
        set { setZoomScale(newValue, animated: false) }
    }
    private var _zoomScale: CGFloat = 1

    private var zoomView: UIView? { delegate?._webViewForZooming(self) }

    /// Whether a pinch that went past the limits is springing back to them.
    public private(set) var isZoomBouncing = false

    /// Scales the zoom view to `scale` (within the limits) and sizes the content to it; the
    /// offset stays where it is, clamped to the new content. Animated, the scale and the offset
    /// move there over `zoomAnimationDuration`, the delegate hearing `scrollViewDidZoom(_:)`
    /// each frame.
    open func setZoomScale(_ scale: CGFloat, animated: Bool) {
        let clamped = min(max(scale, minimumZoomScale), maximumZoomScale)
        endZoomAnimation()
        guard let view = zoomView else { _zoomScale = clamped; return }
        guard clamped != _zoomScale || view.transform.isIdentity != (clamped == 1) else { return }
        guard animated, clamped != _zoomScale else {
            _zoomScale = clamped
            applyZoom(to: view)
            delegate?._webDidZoom(self)
            return
        }
        animateZoom(to: clamped, offset: offset(contentOffset, clampedAtScale: clamped, of: view))
    }

    private func applyZoom(to view: UIView) {
        view.transform = CGAffineTransform(scaleX: _zoomScale, y: _zoomScale)
        let size = CGSize(width: view.bounds.width * _zoomScale, height: view.bounds.height * _zoomScale)
        view.center = CGPoint(x: size.width / 2, y: size.height / 2)   // the scaled frame keeps its origin at zero
        contentSize = size
        clampOffset()
        setNeedsLayout()
    }

    /// Zooms so `rect` (in the zoom view's unscaled coordinates) fills the visible area, the
    /// offset at the rectangle's scaled origin; animated, both move there together.
    open func zoom(to rect: CGRect, animated: Bool) {
        guard rect.width > 0, rect.height > 0 else { return }
        let scale = min(max(min(bounds.width / rect.width, bounds.height / rect.height), minimumZoomScale), maximumZoomScale)
        guard animated, let view = zoomView else {
            setZoomScale(scale, animated: false)
            setContentOffset(clamped(CGPoint(x: rect.minX * _zoomScale, y: rect.minY * _zoomScale)), animated: false)
            return
        }
        endZoomAnimation()
        animateZoom(to: scale, offset: offset(CGPoint(x: rect.minX * scale, y: rect.minY * scale), clampedAtScale: scale, of: view))
    }

    /// How long an animated zoom or a zoom bounce takes (approximate: UIKit's is about 0.3 s).
    static let zoomAnimationDuration = 0.3

    /// An animated zoom in flight: the scale and offset it goes between, and whether it ends
    /// a pinch's bounce (the delegate hears the zoom end when it lands).
    private struct ZoomAnimation {
        var fromScale: CGFloat
        var toScale: CGFloat
        var fromOffset: CGPoint
        var toOffset: CGPoint
        var bounce: Bool
        var elapsed: Double = 0
    }
    private var zoomAnimation: ZoomAnimation?

    /// Stops an animated zoom where it is. A pinch's bounce cut short still ends the pinch's
    /// zoom: the bouncing stops and the delegate hears the zoom end at the scale it reached.
    private func endZoomAnimation() {
        guard let animation = zoomAnimation else { return }
        zoomAnimation = nil
        guard animation.bounce else { return }
        isZoomBouncing = false
        if let view = zoomView { delegate?._webDidEndZooming(self, view, _zoomScale) }
    }

    private func animateZoom(to scale: CGFloat, offset: CGPoint, bounce: Bool = false) {
        endZoomAnimation()
        stopMomentum()
        scrollAnimation = nil
        zoomAnimation = ZoomAnimation(fromScale: _zoomScale, toScale: scale, fromOffset: contentOffset, toOffset: offset, bounce: bounce)
        UIKitScene.shared.beginDecelerating(self)
    }

    /// `offset` within the range the content will have at `scale`.
    private func offset(_ offset: CGPoint, clampedAtScale scale: CGFloat, of view: UIView) -> CGPoint {
        let inset = adjustedContentInset
        let maxX = max(-inset.left, view.bounds.width * scale + inset.right - bounds.width)
        let maxY = max(-inset.top, view.bounds.height * scale + inset.bottom - bounds.height)
        return CGPoint(x: min(max(offset.x, -inset.left), maxX), y: min(max(offset.y, -inset.top), maxY))
    }

    /// Moves an animated zoom on by `elapsed` seconds; false once it has landed.
    private func advanceZoomAnimation(elapsed: Double) -> Bool {
        guard var animation = zoomAnimation, let view = zoomView else {
            endZoomAnimation()
            return false
        }
        animation.elapsed += elapsed
        let done = animation.elapsed >= Self.zoomAnimationDuration
        let t = done ? 1 : CGFloat(UIKitWebCore.AnimationCurve.easeOut.value(at: animation.elapsed / Self.zoomAnimationDuration))
        zoomAnimation = done ? nil : animation
        _zoomScale = done ? animation.toScale : animation.fromScale + (animation.toScale - animation.fromScale) * t
        applyZoom(to: view)
        contentOffset = clamped(done ? animation.toOffset : CGPoint(x: animation.fromOffset.x + (animation.toOffset.x - animation.fromOffset.x) * t,
                                                                   y: animation.fromOffset.y + (animation.toOffset.y - animation.fromOffset.y) * t))
        delegate?._webDidZoom(self)
        guard done else { return true }
        if animation.bounce {
            isZoomBouncing = false
            delegate?._webDidEndZooming(self, view, _zoomScale)
        }
        return false
    }

    /// A pinch's scale past the limits, held back (with `bouncesZoom`): the overshoot grows as
    /// the square root of the pinch's, so the content stretches and resists (approximate).
    private func resisted(_ scale: CGFloat) -> CGFloat {
        if scale > maximumZoomScale { return maximumZoomScale * CGFloat(_pow(Double(scale / maximumZoomScale), 0.5)) }
        if scale < minimumZoomScale { return minimumZoomScale * CGFloat(_pow(Double(scale / minimumZoomScale), 0.5)) }
        return scale
    }

    private func handlePinch(_ pinch: UIPinchGestureRecognizer) {
        guard let view = zoomView, maximumZoomScale > minimumZoomScale else { return }
        // The fingers' centre in the visible area: the recognizer's location is in the scroll
        // view's own coordinates, which the content offset shifts.
        let location = pinch.location(in: self)
        let centre = CGPoint(x: location.x - contentOffset.x, y: location.y - contentOffset.y)
        switch pinch.state {
        case .began, .changed:
            if pinch.state == .began {
                // The recognizer begins once the fingers have moved: its scale already counts.
                isZooming = true
                endZoomAnimation()
                pinchStartScale = _zoomScale
                pinchAnchor = CGPoint(x: (contentOffset.x + centre.x) / _zoomScale, y: (contentOffset.y + centre.y) / _zoomScale)
                delegate?._webWillBeginZooming(self, view)
            }
            let pinched = pinchStartScale * pinch.scale
            // Past the limits the content stretches on with resistance when it bounces.
            let scale = bouncesZoom ? resisted(pinched) : min(max(pinched, minimumZoomScale), maximumZoomScale)
            guard scale != _zoomScale else { return }
            _zoomScale = scale
            applyZoom(to: view)
            // The content point under the fingers stays under them.
            contentOffset = clamped(CGPoint(x: pinchAnchor.x * scale - centre.x, y: pinchAnchor.y * scale - centre.y))
            delegate?._webDidZoom(self)
        case .ended, .cancelled, .failed:
            isZooming = false
            let limit = min(max(_zoomScale, minimumZoomScale), maximumZoomScale)
            guard limit != _zoomScale else {
                delegate?._webDidEndZooming(self, view, _zoomScale)
                return
            }
            // Released past a limit: the content springs back to it about the fingers' last
            // place, and the zoom ends when it lands.
            isZoomBouncing = true
            let target = offset(CGPoint(x: pinchAnchor.x * limit - centre.x, y: pinchAnchor.y * limit - centre.y), clampedAtScale: limit, of: view)
            animateZoom(to: limit, offset: target, bounce: true)
        default: break
        }
    }

    // MARK: Scroll to top (`scrollsToTop`, a status bar tap: `UIKitScene.scrollToTop()`)

    /// Scrolls to the content's top as a status bar tap does, when `scrollsToTop` and the
    /// delegate allow it; false when nothing moved.
    @discardableResult
    func scrollToTop(animated: Bool = true) -> Bool {
        guard scrollsToTop, delegate?._webShouldScrollToTop(self) ?? true else { return false }
        let top = CGPoint(x: contentOffset.x, y: -adjustedContentInset.top)
        guard top != contentOffset else { return false }
        setContentOffset(top, animated: animated)
        delegate?._webDidScrollToTop(self)
        return true
    }

    // MARK: Indicator insets (uikit/scroll/zoom): explicit insets take the place of the 3 pt
    // margins on their edges (the top one measured 3 less than asked, approximate).

    open var verticalScrollIndicatorInsets = UIEdgeInsets.zero { didSet { setNeedsLayout() } }
    open var horizontalScrollIndicatorInsets = UIEdgeInsets.zero { didSet { setNeedsLayout() } }
    open var automaticallyAdjustsScrollIndicatorInsets = true
    /// Sets both indicators' insets (UIKit's deprecated single property).
    open var scrollIndicatorInsets: UIEdgeInsets {
        get { verticalScrollIndicatorInsets }
        set { verticalScrollIndicatorInsets = newValue; horizontalScrollIndicatorInsets = newValue }
    }
    public private(set) var isDragging = false
    /// Whether a finger is down on the scroll view (from the touch, before a drag starts, to its end).
    public var isTracking: Bool { _touchDown || isDragging }
    private var _touchDown = false
    open var isDecelerating: Bool { momentum != nil }
    /// The velocity's factor per millisecond while decelerating.
    open var decelerationRate: DecelerationRate = .normal

    public struct DecelerationRate: Hashable, Sendable, RawRepresentable {
        public let rawValue: CGFloat
        public init(rawValue: CGFloat) { self.rawValue = rawValue }
        public static let normal = DecelerationRate(rawValue: 0.998)
        public static let fast = DecelerationRate(rawValue: 0.99)
    }

    /// The velocity (points per second) carrying the content after a pan.
    private var momentum: CGPoint?

    /// The indicators: shown while the finger moves the content or momentum carries it, faded
    /// out 0.3 s after it stops (hidden at rest, as UIKit hides them).
    let verticalIndicator = ScrollIndicatorView()
    let horizontalIndicator = ScrollIndicatorView()
    static let indicatorThickness: CGFloat = 3
    static let indicatorInset: CGFloat = 3
    static let indicatorMinimumLength: CGFloat = 36
    private var indicatorFade: UIKitScene.Timer?
    /// The offset past an edge the finger has dragged to (unclamped), while bouncing.
    private var overscroll = CGPoint.zero

    /// The pan that scrolls the content.
    public private(set) var panGestureRecognizer: UIPanGestureRecognizer!
    private var panStartOffset = CGPoint.zero

    open var contentOffset: CGPoint {
        get { bounds.origin }
        set {
            guard newValue != bounds.origin else { return }
            bounds.origin = newValue
            layoutIndicators()
            delegate?._webDidScroll(self)
            // A navigation controller above collapses or expands its large title.
            var responder: UIResponder? = next
            while let current = responder {
                if let navigation = current as? UINavigationController { navigation.contentDidScroll(self); break }
                responder = current.next
            }
            setNeedsDisplay()
        }
    }

    public override init(frame: CGRect) {
        super.init(frame: frame)
        clipsToBounds = true
        let pan = _ScrollViewPanGestureRecognizer()
        pan.touchDown = { [weak self] down in self?._trackTouch(down) }
        pan.allowsSimultaneousRecognition = true
        pan.addTarget { [weak self] recognizer in self?.handlePan(recognizer as! UIPanGestureRecognizer) }
        panGestureRecognizer = pan
        addGestureRecognizer(pan)
        let pinch = UIPinchGestureRecognizer()
        pinch.addTarget { [weak self] recognizer in self?.handlePinch(recognizer as! UIPinchGestureRecognizer) }
        pinchGestureRecognizer = pinch
        addGestureRecognizer(pinch)
        for indicator in [verticalIndicator, horizontalIndicator] {
            indicator.alpha = 0
            indicator.isUserInteractionEnabled = false
            addSubview(indicator)
        }
    }

    // MARK: Indicators

    /// A scroll view keeps where it was scrolled to, and its zoom, for state restoration.
    override open func encodeRestorableState(with coder: NSCoder) {
        super.encodeRestorableState(with: coder)
        coder.encode(Double(contentOffset.x), forKey: "UIScrollView.contentOffset.x")
        coder.encode(Double(contentOffset.y), forKey: "UIScrollView.contentOffset.y")
        coder.encode(Double(zoomScale), forKey: "UIScrollView.zoomScale")
    }

    override open func decodeRestorableState(with coder: NSCoder) {
        super.decodeRestorableState(with: coder)
        guard coder.containsValue(forKey: "UIScrollView.contentOffset.y") else { return }
        if coder.containsValue(forKey: "UIScrollView.zoomScale") { zoomScale = CGFloat(coder.decodeDouble(forKey: "UIScrollView.zoomScale")) }
        contentOffset = CGPoint(x: coder.decodeDouble(forKey: "UIScrollView.contentOffset.x"), y: coder.decodeDouble(forKey: "UIScrollView.contentOffset.y"))
    }

    override open func layoutSubviews() {
        super.layoutSubviews()
        if let refreshControl {
            let height = refreshControl.preferredHeight
            // Refreshing (or pulled), the control sits above the content; at rest at its top, hidden.
            let above = refreshControl.isRefreshing || pullDistance > 0
            refreshControl.frame = CGRect(x: 0, y: above ? -height : 0, width: bounds.width, height: height)
            if !refreshControl.isRefreshing, pullDistance <= 0 { refreshControl.isHidden = true }
        }
        adjustedContentInsetDidChange()
        layoutIndicators()
    }

    /// The bars' places for the offset: a track the length of the view less 3 at each end, the
    /// bar as long as the visible fraction of the content (at least 36), 3 from the far edges.
    func layoutIndicators() {
        let visible = bounds.size
        let inset = Self.indicatorInset
        let thickness = Self.indicatorThickness
        let content = contentSize
        let vertical = content.height > visible.height + 0.5 && showsVerticalScrollIndicator
        verticalIndicator.isHidden = !vertical
        let v = verticalScrollIndicatorInsets, h = horizontalScrollIndicatorInsets
        let vTop = v.top > 0 ? v.top : inset, vBottom = v.bottom > 0 ? v.bottom : inset, vRight = v.right > 0 ? v.right : inset
        let hLeft = h.left > 0 ? h.left : inset, hRight = h.right > 0 ? h.right : inset, hBottom = h.bottom > 0 ? h.bottom : inset
        if vertical {
            let track = visible.height - vTop - vBottom - (content.width > visible.width ? thickness + inset : 0)
            let length = max(Self.indicatorMinimumLength, (track * visible.height / content.height).rounded())
            let range = max(0, content.height - visible.height)
            let fraction = range > 0 ? min(1, max(0, contentOffset.y / range)) : 0
            verticalIndicator.frame = CGRect(x: contentOffset.x + visible.width - vRight - thickness, y: contentOffset.y + vTop + ((track - length) * fraction).rounded(),
                                             width: thickness, height: length)
        }
        let horizontal = content.width > visible.width + 0.5 && showsHorizontalScrollIndicator
        horizontalIndicator.isHidden = !horizontal
        if horizontal {
            let track = visible.width - hLeft - hRight - (vertical ? thickness + inset : 0)
            let length = max(Self.indicatorMinimumLength, (track * visible.width / content.width).rounded())
            let range = max(0, content.width - visible.width)
            let fraction = range > 0 ? min(1, max(0, contentOffset.x / range)) : 0
            horizontalIndicator.frame = CGRect(x: contentOffset.x + hLeft + ((track - length) * fraction).rounded(), y: contentOffset.y + visible.height - hBottom - thickness,
                                               width: length, height: thickness)
        }
        bringSubviewToFront(verticalIndicator)
        bringSubviewToFront(horizontalIndicator)
    }

    /// Shows the indicators (cancelling a pending fade); `fadeIndicators` hides them 0.3 s later.
    func showIndicators() {
        indicatorFade?.cancel()
        indicatorFade = nil
        for indicator in [verticalIndicator, horizontalIndicator] where indicator.alpha != 1 {
            UIView.performWithoutAnimation { indicator.alpha = 1 }
        }
        layoutIndicators()
    }

    func fadeIndicators() {
        guard indicatorFade == nil else { return }
        indicatorFade = UIKitScene.shared.schedule(after: 0.3) { [weak self] in
            guard let self else { return }
            self.indicatorFade = nil
            UIView.animate(withDuration: 0.25) {
                self.verticalIndicator.alpha = 0
                self.horizontalIndicator.alpha = 0
            }
        }
    }

    /// Flashes the indicators: shown, then faded.
    open func flashScrollIndicators() {
        showIndicators()
        fadeIndicators()
    }

    override open var clipsHitTesting: Bool { true }

    /// Moves the content to `offset`. Animated, the content glides there over
    /// `scrollAnimationDuration` with an ease-in-out curve, the delegate hearing
    /// `scrollViewDidScroll(_:)` each frame and `scrollViewDidEndScrollingAnimation(_:)` when it
    /// lands; a finger on the content, a drag or an unanimated change stops it where it is.
    /// Nothing animates (and nothing is reported) when the content is already there.
    open func setContentOffset(_ offset: CGPoint, animated: Bool) {
        let target = clamped(offset)
        scrollAnimation = nil
        guard animated else {
            contentOffset = target
            return
        }
        guard target != contentOffset else { return }
        stopMomentum()
        scrollAnimation = ScrollAnimation(from: contentOffset, to: target)
        showIndicators()
        UIKitScene.shared.beginDecelerating(self)
    }

    /// How long an animated `setContentOffset` takes (approximate: UIKit's is about 0.3 s).
    static let scrollAnimationDuration = 0.3

    /// An animated `setContentOffset` in flight.
    private struct ScrollAnimation {
        var from: CGPoint
        var to: CGPoint
        var elapsed: Double = 0
    }
    private var scrollAnimation: ScrollAnimation?

    /// Whether an animated `setContentOffset` is still moving the content.
    var isAnimatingScroll: Bool { scrollAnimation != nil }
    /// Whether an animated `setContentOffset` or `scrollRectToVisible` is moving the content
    /// (iOS 17.4; momentum after a drag is `isDecelerating`).
    public var isScrollAnimating: Bool { scrollAnimation != nil }
    /// Whether an animated `setZoomScale`, `zoom(to:animated:)` or a zoom's bounce back is
    /// moving the scale (iOS 17.4).
    public var isZoomAnimating: Bool { zoomAnimation != nil }

    /// Stops an animated scroll or zoom, and momentum, where they are (iOS 17.4): the content
    /// stays at the offset and scale it shows. A glide cut short reports no landing, as when a
    /// finger stops it; momentum ends as a finger ends it.
    open func stopScrollingAndZooming() {
        scrollAnimation = nil
        endZoomAnimation()
        stopMomentum()
        fadeIndicators()
    }

    /// Moves an animated `setContentOffset` on by `elapsed` seconds; false once it has landed or
    /// something else moved the content (a drag, an unanimated change), which stops it.
    private func advanceScrollAnimation(elapsed: Double) -> Bool {
        guard var animation = scrollAnimation else { return false }
        let expected = glidePosition(of: animation)
        guard contentOffset == expected else {
            scrollAnimation = nil
            return false
        }
        animation.elapsed += elapsed
        let done = animation.elapsed >= Self.scrollAnimationDuration
        scrollAnimation = done ? nil : animation
        contentOffset = done ? animation.to : glidePosition(of: animation)
        if done {
            delegate?._webDidEndScrollingAnimation(self)
            fadeIndicators()
            return false
        }
        return true
    }

    /// The scrollable range changed under an animated `setContentOffset`: when its target is
    /// out of the new range, or the offset had to move into it, the glide starts again from
    /// where the content is to the target clamped to the new range, so it never lands beyond
    /// the content.
    private func retargetScrollAnimation() {
        guard let animation = scrollAnimation else { return }
        let target = clamped(animation.to)
        guard target != animation.to || contentOffset != glidePosition(of: animation) else { return }
        scrollAnimation = ScrollAnimation(from: contentOffset, to: target)
    }

    private func glidePosition(of animation: ScrollAnimation) -> CGPoint {
        let t = UIKitWebCore.AnimationCurve.easeInOut.value(at: min(1, animation.elapsed / Self.scrollAnimationDuration))
        return CGPoint(x: animation.from.x + (animation.to.x - animation.from.x) * t,
                       y: animation.from.y + (animation.to.y - animation.from.y) * t)
    }

    open func scrollRectToVisible(_ rect: CGRect, animated: Bool) {
        var offset = contentOffset
        if rect.minX < offset.x { offset.x = rect.minX } else if rect.maxX > offset.x + bounds.width { offset.x = rect.maxX - bounds.width }
        if rect.minY < offset.y { offset.y = rect.minY } else if rect.maxY > offset.y + bounds.height { offset.y = rect.maxY - bounds.height }
        setContentOffset(offset, animated: animated)
    }

    /// The offset within the scrollable range. On an axis where the content and its insets
    /// are shorter than the scroll view, the content rests where `contentAlignmentPoint` puts it.
    func clamped(_ offset: CGPoint) -> CGPoint {
        let inset = adjustedContentInset
        var minX = -inset.left, minY = -inset.top
        let spareX = bounds.width - (contentSize.width + inset.left + inset.right)
        let spareY = bounds.height - (contentSize.height + inset.top + inset.bottom)
        if spareX > 0, contentAlignmentPoint.x != 0 { minX -= spareX * min(max(contentAlignmentPoint.x, 0), 1) }
        if spareY > 0, contentAlignmentPoint.y != 0 { minY -= spareY * min(max(contentAlignmentPoint.y, 0), 1) }
        let maxX = max(minX, contentSize.width + inset.right - bounds.width)
        let maxY = max(minY, contentSize.height + inset.bottom - bounds.height)
        return CGPoint(x: min(max(offset.x, minX), maxX), y: min(max(offset.y, minY), maxY))
    }

    private func clampOffset() {
        let target = clamped(contentOffset)
        if target != contentOffset { contentOffset = target }
    }

    /// Scrolls by a wheel delta; false when nothing moved (an enclosing scroll view takes it).
    func scroll(by delta: CGSize) -> Bool {
        let target = clamped(CGPoint(x: contentOffset.x + delta.width, y: contentOffset.y + delta.height))
        guard target != contentOffset else {
            // At the top already and pulled further: a collapsed large title reopens.
            if delta.height < 0, contentOffset.y <= -adjustedContentInset.top + 0.5 {
                var responder: UIResponder? = next
                while let current = responder {
                    if let navigation = current as? UINavigationController { navigation.contentDidPullBeyondTop(self); return true }
                    responder = current.next
                }
            }
            return false
        }
        contentOffset = target
        return true
    }

    /// The distance the content shows for a drag `over` past an edge on an axis `dimension`
    /// long: UIKit's rubber band, `(1 - 1 / (over * 0.55 / dimension + 1)) * dimension`.
    static func rubberBanded(_ over: CGFloat, dimension: CGFloat) -> CGFloat {
        guard dimension > 0, over != 0 else { return 0 }
        let magnitude = (1 - 1 / (abs(over) * 0.55 / dimension + 1)) * dimension
        return over < 0 ? -magnitude : magnitude
    }

    /// The offset a drag to `raw` shows: clamped, plus the rubber band past the edges when bouncing.
    private func bounced(_ raw: CGPoint) -> CGPoint {
        let inside = clamped(raw)
        guard bounces else { return inside }
        let canBounceVertically = bouncesVertically && (alwaysBounceVertical || contentSize.height + contentInset.top + contentInset.bottom > bounds.height)
        let canBounceHorizontally = bouncesHorizontally && (alwaysBounceHorizontal || contentSize.width + contentInset.left + contentInset.right > bounds.width)
        let overX = canBounceHorizontally ? raw.x - inside.x : 0
        let overY = canBounceVertically ? raw.y - inside.y : 0
        return CGPoint(x: inside.x + Self.rubberBanded(overX, dimension: bounds.width), y: inside.y + Self.rubberBanded(overY, dimension: bounds.height))
    }

    /// Whether a pan mostly along an axis this view cannot scroll is left to an enclosing
    /// scroll view (a carousel inside a list: horizontal drags scroll the carousel, vertical
    /// ones the list).
    private var ignoringPan = false

    private func handlePan(_ pan: UIPanGestureRecognizer) {
        guard isScrollEnabled else { return }
        if pan.state == .began {
            let translation = pan.translation(in: self)
            let scrollsHorizontally = alwaysBounceHorizontal || contentSize.width + contentInset.left + contentInset.right > bounds.width + 0.5
            let scrollsVertically = alwaysBounceVertical || contentSize.height + contentInset.top + contentInset.bottom > bounds.height + 0.5
            let mostlyVertical = abs(translation.y) > abs(translation.x)
            ignoringPan = mostlyVertical ? (!scrollsVertically && scrollsHorizontally) : (!scrollsHorizontally && scrollsVertically)
        }
        guard !ignoringPan else { return }
        switch pan.state {
        case .began:
            panStartOffset = contentOffset
            isDragging = true
            showIndicators()
            delegate?._webWillBeginDragging(self)
            // `.onDrag` dismisses the keyboard as the drag starts; the interactive modes wait
            // for the finger to reach it (below).
            if keyboardDismissMode == .onDrag || keyboardDismissMode == .onDragWithAccessory { dismissKeyboardForDrag() }
        case .changed:
            if keyboardDismissMode == .interactive || keyboardDismissMode == .interactiveWithAccessory { dismissKeyboardIfReached(pan) }
            let translation = pan.translation(in: self)
            let raw = CGPoint(x: panStartOffset.x - translation.x, y: panStartOffset.y - translation.y)
            contentOffset = bounced(raw)
            if refreshControl != nil { pullDistance = max(0, -adjustedContentInset.top - raw.y) }
            showIndicators()
        case .ended, .cancelled, .failed:
            isDragging = false
            _touchDown = false
            let velocity = pan.velocity(in: self)
            let resting = clamped(contentOffset)
            if let refreshControl, !refreshControl.isRefreshing, pullDistance > 0 {
                // A pull released past the threshold starts a refresh; the content settles under
                // the control (or back at its top).
                let triggered = pan.state == .ended && pullDistance >= UIRefreshControl.threshold
                pullDistance = 0
                delegate?._webDidEndDragging(self, willDecelerate: false)
                if triggered { refreshControl.triggerFromPull() }
                settle(to: clamped(contentOffset), duration: 0.4)
                return
            }
            // Where the drag comes to rest: the edge it was pulled past, the snap or the page it
            // points at, or where momentum would carry it. The delegate may move that target
            // (`scrollViewWillEndDragging`, with UIKit's velocity: the content's, in points per
            // millisecond), and the content then settles there instead.
            let snap = snapTarget.map { clamped($0(contentOffset, velocity)) }
            var page: CGPoint?
            if snap == nil, isPagingEnabled {
                // Snap to the page the drag and its velocity point at.
                let width = bounds.width, height = bounds.height
                var target = contentOffset
                if width > 0 { target.x = ((contentOffset.x - velocity.x * 0.1) / width).rounded() * width }
                if height > 0 { target.y = ((contentOffset.y - velocity.y * 0.1) / height).rounded() * height }
                page = clamped(target)
            }
            let carries = pan.state == .ended && (abs(velocity.x) > 50 || abs(velocity.y) > 50)
            let target = resting != contentOffset ? resting : snap ?? page
                ?? (carries ? projectedRest(velocity: CGPoint(x: -velocity.x, y: -velocity.y)) : contentOffset)
            if let moved = delegateTarget(target, velocity: velocity) {
                delegate?._webDidEndDragging(self, willDecelerate: true)
                delegate?._webWillBeginDecelerating(self)
                settle(to: moved, duration: 0.4)
                return
            }
            if resting != contentOffset {
                // Past an edge: spring back, no momentum.
                delegate?._webDidEndDragging(self, willDecelerate: false)
                settle(to: resting, duration: 0.4)
                return
            }
            if let target = snap ?? page {
                delegate?._webDidEndDragging(self, willDecelerate: false)
                settle(to: target, duration: 0.3)
                return
            }
            delegate?._webDidEndDragging(self, willDecelerate: carries)
            if carries {
                delegate?._webWillBeginDecelerating(self)
                momentum = CGPoint(x: -velocity.x, y: -velocity.y)
                UIKitScene.shared.beginDecelerating(self)
            } else {
                fadeIndicators()
            }
        default: break
        }
    }

    /// Where momentum at `velocity` (points per second, the content's) would bring the offset to
    /// rest: the velocity keeps `decelerationRate` of itself per millisecond, so the content
    /// travels velocity / 1000 / (1 - rate) more points, clamped to the content.
    private func projectedRest(velocity: CGPoint) -> CGPoint {
        let travel = 1 / (1000 * (1 - Double(decelerationRate.rawValue)))
        return clamped(CGPoint(x: contentOffset.x + velocity.x * travel, y: contentOffset.y + velocity.y * travel))
    }

    /// Hands the delegate the offset a drag will come to rest at (`target`) and the pan's
    /// `velocity` (the finger's, in points per second); the offset it moved the target to,
    /// clamped, or nil when it left the target alone.
    private func delegateTarget(_ target: CGPoint, velocity: CGPoint) -> CGPoint? {
        guard let delegate else { return nil }
        var proposed = target
        withUnsafeMutablePointer(to: &proposed) { pointer in
            delegate._webWillEndDragging(self, velocity: CGPoint(x: -velocity.x / 1000, y: -velocity.y / 1000), target: pointer)
        }
        return proposed == target ? nil : clamped(proposed)
    }

    /// Animates the offset to `target` (the spring back from an edge, a page snap) and fades
    /// the indicators when it lands; the delegate hears `scrollViewDidEndDecelerating`.
    private func settle(to target: CGPoint, duration: Double) {
        UIView.animate(withDuration: duration, delay: 0, options: .curveEaseOut, animations: {
            self.contentOffset = target
        }, completion: { [weak self] _ in
            guard let self else { return }
            self.layoutIndicators()
            self.delegate?._webDidEndDecelerating(self)
            self.fadeIndicators()
        })
    }

    /// Stops the momentum where the content is (a finger landing on the content).
    func stopMomentum() {
        guard momentum != nil else { return }
        momentum = nil
        delegate?._webDidEndDecelerating(self)
        fadeIndicators()
    }

    /// Carries the content by `elapsed` seconds of momentum; false when it has stopped.
    func advanceMomentum(elapsed: Double) -> Bool {
        // A delegate told that one movement ended may start another (an animated
        // setContentOffset from scrollViewDidEndScrollingAnimation, say): the scroll view keeps
        // its place in the frames then, as the new movement registered while it still held one.
        let moving = advanceMovement(elapsed: elapsed)
        return moving || zoomAnimation != nil || scrollAnimation != nil || momentum != nil
    }

    private func advanceMovement(elapsed: Double) -> Bool {
        if zoomAnimation != nil { return advanceZoomAnimation(elapsed: elapsed) }
        if scrollAnimation != nil { return advanceScrollAnimation(elapsed: elapsed) }
        guard var velocity = momentum else { return false }
        let target = clamped(CGPoint(x: contentOffset.x + velocity.x * elapsed, y: contentOffset.y + velocity.y * elapsed))
        let hitEdge = target.x != contentOffset.x + velocity.x * elapsed || target.y != contentOffset.y + velocity.y * elapsed
        if target != contentOffset { contentOffset = target }
        let factor = _pow(Double(decelerationRate.rawValue), elapsed * 1000)
        velocity = CGPoint(x: velocity.x * factor, y: velocity.y * factor)
        if hitEdge || (abs(velocity.x) < 4 && abs(velocity.y) < 4) {
            momentum = nil
            delegate?._webDidEndDecelerating(self)
            fadeIndicators()
            return false
        }
        momentum = velocity
        showIndicators()
        return true
    }

    /// A finger down on the scroll view or anything in it (its pan recognizer sees the touch
    /// even when a control inside takes it): the scroll view is tracking, and momentum stops.
    fileprivate func _trackTouch(_ down: Bool) {
        if down { stopMomentum(); scrollAnimation = nil }
        _touchDown = down
    }

    override open func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        _trackTouch(true)
        super.touchesBegan(touches, with: event)
    }

    override open func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        _trackTouch(false)
        super.touchesEnded(touches, with: event)
    }

    override open func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        _trackTouch(false)
        super.touchesCancelled(touches, with: event)
    }
}

/// The scroll view's pan recognizer, which also tells it when a touch goes down and up in it.
private final class _ScrollViewPanGestureRecognizer: UIPanGestureRecognizer {
    var touchDown: ((Bool) -> Void)?
    /// When the touch went down and the view it landed on, and the latest time (for
    /// `touchesShouldCancel(in:)`: how long the content has had it).
    private var downTime = 0.0, latestTime = 0.0
    private weak var touchedView: UIView?

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        downTime = event.timestamp
        latestTime = event.timestamp
        touchedView = touches.first?.view
        super.touchesBegan(touches, with: event)
        touchDown?(true)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        latestTime = event.timestamp
        super.touchesMoved(touches, with: event)
    }

    /// Whether the scroll view may take the touch from the view it landed on.
    var mayTakeTouch: Bool {
        guard let scroll = view as? UIScrollView else { return true }
        return scroll.panMayTakeTouch(from: touchedView, heldFor: latestTime - downTime)
    }

    override func mayBegin() -> Bool { mayTakeTouch && super.mayBegin() }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesEnded(touches, with: event)
        touchDown?(false)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesCancelled(touches, with: event)
        touchDown?(false)
    }
}

extension UIKitScene {
    /// Registers a scroll view whose momentum needs frames.
    func beginDecelerating(_ scrollView: UIScrollView) {
        if !decelerating.contains(where: { $0 === scrollView }) { decelerating.append(scrollView) }
        setNeedsFrame()
    }

    /// Advances every decelerating scroll view; true while any still moves.
    func advanceScrolling(elapsed: Double) -> Bool {
        guard !decelerating.isEmpty else { return false }
        decelerating = decelerating.filter { $0.advanceMomentum(elapsed: elapsed) }
        return !decelerating.isEmpty
    }
}

/// A scroll indicator: a 1.5 pt-cornered bar, black at 35 % (white at 50 % for the white style).
@preconcurrency @MainActor
final class ScrollIndicatorView: UIView {
    var style: UIScrollView.IndicatorStyle = .default

    override func drawContent(into list: inout DisplayList, context: PaintContext, style appearance: UIUserInterfaceStyle) {
        let rect = context.absoluteRect(CGRect(origin: .zero, size: bounds.size))
        let color: RGBA
        switch style {
        case .white: color = RGBA(r: 255, g: 255, b: 255, a: 0.5)
        case .black: color = RGBA(r: 0, g: 0, b: 0, a: 0.35)
        case .default: color = appearance == .dark ? RGBA(r: 255, g: 255, b: 255, a: 0.35) : RGBA(r: 0, g: 0, b: 0, a: 0.35)
        }
        list.append(.fillRRect(rect, cornerRadius: 1.5, color))
    }
}

extension UIScrollView {
    /// The first responder resigns for a drag, the keyboard going with it (a scroll view that
    /// is itself first responder stays).
    ///
    /// iOS 16's `.onDrag` keeps the input accessory view docked at the bottom with the keyboard
    /// gone, and `.onDragWithAccessory` takes both. A page cannot keep a text field editing with
    /// the browser's keyboard closed, so here both close the keyboard and the accessory.
    func dismissKeyboardForDrag() {
        if keyboardDismissMode == .onDrag {
            // Stub only (SwiftUI Web): the input accessory view goes with the keyboard, since a
            // page can't keep a field editing with the browser's keyboard closed.
            _WebStub.pageOnly("UIScrollView.KeyboardDismissMode.onDrag", "the input accessory view goes with the keyboard, as with .onDragWithAccessory")
        }
        if let responder = UIKitScene.shared.firstResponder, responder !== self { _ = responder.resignFirstResponder() }
    }

    /// The interactive modes: the keyboard goes once the dragging finger reaches it (or, with
    /// `.interactiveWithAccessory`, reaches the accessory view above it). With no on-screen
    /// keyboard, as on a desktop or with a hardware keyboard, a drag leaves the editing alone,
    /// as UIKit's does.
    ///
    /// On iOS the keyboard follows the finger down and comes back if the finger goes up again.
    /// A page can't move the browser's keyboard, so it closes when the finger reaches it.
    func dismissKeyboardIfReached(_ pan: UIPanGestureRecognizer) {
        guard let keyboard = UIKitScene.shared.keyboardFrame, let responder = UIKitScene.shared.firstResponder, responder !== self else { return }
        var top = keyboard.minY
        if keyboardDismissMode == .interactiveWithAccessory, let accessory = responder.inputAccessoryView, accessory.window != nil {
            top = min(top, accessory.convert(accessory.bounds, to: nil).minY)
        }
        guard pan.location(in: nil).y >= top else { return }
        // Stub only (SwiftUI Web): the keyboard doesn't follow the finger, since a page can't
        // move the browser's keyboard; it closes when the finger reaches it.
        _WebStub.pageOnly("UIScrollView.KeyboardDismissMode.interactive", "the keyboard doesn't follow the finger; it closes when the drag reaches it")
        _ = responder.resignFirstResponder()
    }
}

extension UIScrollView {
    /// Whether a touch in the content goes to `view` (UIKit asks before delivering it): true
    /// unless a subclass says otherwise, and then the view never hears of that touch.
    @objc open func touchesShouldBegin(_ touches: Set<UITouch>, with event: UIEvent?, in view: UIView) -> Bool { true }

    /// Whether a drag may take a touch from `view` once it has it (asked when
    /// `canCancelContentTouches` is on): false for a control, as UIKit's, so a finger resting on
    /// a button before it moves presses the button, not the scroll view.
    @objc open func touchesShouldCancel(in view: UIView) -> Bool { !(view is UIControl) }

    /// Whether the drag starting now may take the touch from the content: a touch that moved
    /// within `delaysContentTouches`' 0.15 s never reached the content, so it may; one that
    /// rested longer reached it, and then `canCancelContentTouches` and `touchesShouldCancel(in:)`
    /// decide.
    func panMayTakeTouch(from view: UIView?, heldFor seconds: Double) -> Bool {
        guard let view, view !== self, view.isDescendant(of: self) else { return true }
        if delaysContentTouches, seconds < 0.15 { return true }
        return canCancelContentTouches && touchesShouldCancel(in: view)
    }

    /// A hardware keyboard's scrolling keys (iOS 17, modelled, not measured): the arrows move
    /// 40 pt, Page Up and Down and the space bar (with Shift, up) a page less 40 pt, Home and
    /// End, or ⌘ with the up and down arrows, to the ends; animated. False when it did not move.
    func scroll(for key: UIKey) -> Bool {
        guard allowsKeyboardScrolling, isScrollEnabled else { return false }
        let line: CGFloat = 40
        let page = max(line, bounds.height - line)
        let command = key.modifierFlags.contains(.command)
        let top = -adjustedContentInset.top, bottom = CGFloat.greatestFiniteMagnitude
        var target = contentOffset
        switch key.key {
        case .downArrow: target.y = command ? bottom : target.y + line
        case .upArrow: target.y = command ? top : target.y - line
        case .rightArrow: target.x += line
        case .leftArrow: target.x -= line
        case .pageDown: target.y += page
        case .pageUp: target.y -= page
        case .space: target.y += key.modifierFlags.contains(.shift) ? -page : page
        case .home: target.y = top
        case .end: target.y = bottom
        default: return false
        }
        target = clamped(target)
        guard target != contentOffset else { return false }
        setContentOffset(target, animated: true)
        return true
    }
}

/// iOS 26's edge effect, where scrolled content passes under a bar at one of the scroll view's
/// edges: its style and whether it shows. The scroll views here draw no edge effect yet, as
/// SwiftUI's `scrollEdgeEffectStyle(_:for:)`, so both are kept and change nothing drawn.
@preconcurrency @MainActor
public final class UIScrollEdgeEffect {
    /// How the content fades under the bar.
    public struct Style: Hashable, Sendable {
        let name: String
        /// The system's choice for the bar above.
        public static let automatic = Style(name: "automatic")
        /// A gradual fade and blur.
        public static let soft = Style(name: "soft")
        /// A sharp line where the content meets the bar.
        public static let hard = Style(name: "hard")
    }
    public var style: Style = .automatic
    public var isHidden = false
    init() {}
}

extension UIScrollView {
    /// iOS 26's edge effects at the four edges (kept; `UIScrollEdgeEffect`).
    public var topEdgeEffect: UIScrollEdgeEffect { edgeEffect(0) }
    public var leftEdgeEffect: UIScrollEdgeEffect { edgeEffect(1) }
    public var bottomEdgeEffect: UIScrollEdgeEffect { edgeEffect(2) }
    public var rightEdgeEffect: UIScrollEdgeEffect { edgeEffect(3) }

    private func edgeEffect(_ edge: Int) -> UIScrollEdgeEffect {
        if let effect = edgeEffects[edge] { return effect }
        let effect = UIScrollEdgeEffect()
        edgeEffects[edge] = effect
        return effect
    }
}
