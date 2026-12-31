// iCarousel's web version (decision 0029): Nick Lockwood's carousel view, which OldOS vendors as
// Objective-C source and reaches through its bridging header for the iPod app's Cover Flow. The
// sweep builds no Objective-C, so the app target imports this module implicitly. The carousel
// asks its data source for item views, lays them out with the 3D transform of its type, scrolls
// with a pan (decelerating onto an item), selects with a tap and tells its delegate, as the
// Objective-C one does.
@_exported import UIKit

/// How a carousel lays out its items.
public enum iCarouselType: Int, Sendable {
    case linear, rotary, invertedRotary, cylinder, invertedCylinder, wheel, invertedWheel,
         coverFlow, coverFlow2, timeMachine, invertedTimeMachine, custom
}

/// A value the delegate may change from the type's default.
#if canImport(ObjectiveC)
@objc public enum iCarouselOption: Int, Sendable {
    case wrap, showBackfaces, offsetMultiplier, visibleItems, count, arc, angle, radius, tilt, spacing,
         fadeMin, fadeMax, fadeRange, fadeMinAlpha
}
#else
public enum iCarouselOption: Int, Sendable {
    case wrap, showBackfaces, offsetMultiplier, visibleItems, count, arc, angle, radius, tilt, spacing,
         fadeMin, fadeMax, fadeRange, fadeMinAlpha
}
#endif

#if canImport(ObjectiveC)
@preconcurrency @MainActor
@objc public protocol iCarouselDataSource: NSObjectProtocol {
    func numberOfItems(in carousel: iCarousel) -> Int
    func carousel(_ carousel: iCarousel, viewForItemAt index: Int, reusing view: UIView?) -> UIView
    @objc optional func numberOfPlaceholders(in carousel: iCarousel) -> Int
    @objc optional func carousel(_ carousel: iCarousel, placeholderViewAt index: Int, reusing view: UIView?) -> UIView
}

@preconcurrency @MainActor
@objc public protocol iCarouselDelegate: NSObjectProtocol {
    @objc optional func carouselWillBeginScrollingAnimation(_ carousel: iCarousel)
    @objc optional func carouselDidEndScrollingAnimation(_ carousel: iCarousel)
    @objc optional func carouselDidScroll(_ carousel: iCarousel)
    @objc optional func carouselCurrentItemIndexDidChange(_ carousel: iCarousel)
    @objc optional func carouselWillBeginDragging(_ carousel: iCarousel)
    @objc optional func carouselDidEndDragging(_ carousel: iCarousel, willDecelerate decelerate: Bool)
    @objc optional func carouselWillBeginDecelerating(_ carousel: iCarousel)
    @objc optional func carouselDidEndDecelerating(_ carousel: iCarousel)
    @objc optional func carousel(_ carousel: iCarousel, shouldSelectItemAt index: Int) -> Bool
    @objc optional func carousel(_ carousel: iCarousel, didSelectItemAt index: Int)
    @objc optional func carouselItemWidth(_ carousel: iCarousel) -> CGFloat
    @objc optional func carousel(_ carousel: iCarousel, valueFor option: iCarouselOption, withDefault value: CGFloat) -> CGFloat
}

/// The transform of each item of a `.custom` carousel. `CATransform3D` is a Swift value here, so
/// this requirement can't be one of the `@objc` delegate's: a delegate that lays out a custom
/// carousel conforms to this protocol too.
@preconcurrency @MainActor
public protocol iCarouselTransformDelegate: AnyObject {
    func carousel(_ carousel: iCarousel, itemTransformForOffset offset: CGFloat, baseTransform transform: CATransform3D) -> CATransform3D
}

extension iCarouselDataSource {
    func _placeholders(_ c: iCarousel) -> Int { numberOfPlaceholders?(in: c) ?? 0 }
}

extension iCarouselDelegate {
    func _willBeginScrolling(_ c: iCarousel) { carouselWillBeginScrollingAnimation?(c) }
    func _didEndScrolling(_ c: iCarousel) { carouselDidEndScrollingAnimation?(c) }
    func _didScroll(_ c: iCarousel) { carouselDidScroll?(c) }
    func _indexDidChange(_ c: iCarousel) { carouselCurrentItemIndexDidChange?(c) }
    func _willBeginDragging(_ c: iCarousel) { carouselWillBeginDragging?(c) }
    func _didEndDragging(_ c: iCarousel, _ decelerate: Bool) { carouselDidEndDragging?(c, willDecelerate: decelerate) }
    func _willBeginDecelerating(_ c: iCarousel) { carouselWillBeginDecelerating?(c) }
    func _didEndDecelerating(_ c: iCarousel) { carouselDidEndDecelerating?(c) }
    func _shouldSelect(_ c: iCarousel, _ i: Int) -> Bool { carousel?(c, shouldSelectItemAt: i) ?? true }
    func _didSelect(_ c: iCarousel, _ i: Int) { carousel?(c, didSelectItemAt: i) }
    func _itemWidth(_ c: iCarousel) -> CGFloat? { carouselItemWidth?(c) }
    func _transform(_ c: iCarousel, _ offset: CGFloat, _ base: CATransform3D) -> CATransform3D? {
        (self as? any iCarouselTransformDelegate)?.carousel(c, itemTransformForOffset: offset, baseTransform: base)
    }
    func _value(_ c: iCarousel, _ option: iCarouselOption, _ value: CGFloat) -> CGFloat {
        carousel?(c, valueFor: option, withDefault: value) ?? value
    }
}
#else
@preconcurrency @MainActor
public protocol iCarouselDataSource: AnyObject {
    func numberOfItems(in carousel: iCarousel) -> Int
    func carousel(_ carousel: iCarousel, viewForItemAt index: Int, reusing view: UIView?) -> UIView
    func numberOfPlaceholders(in carousel: iCarousel) -> Int
    func carousel(_ carousel: iCarousel, placeholderViewAt index: Int, reusing view: UIView?) -> UIView
}

extension iCarouselDataSource {
    public func numberOfPlaceholders(in carousel: iCarousel) -> Int { 0 }
    public func carousel(_ carousel: iCarousel, placeholderViewAt index: Int, reusing view: UIView?) -> UIView { view ?? UIView() }
    func _placeholders(_ c: iCarousel) -> Int { numberOfPlaceholders(in: c) }
}

@preconcurrency @MainActor
public protocol iCarouselDelegate: AnyObject {
    func carouselWillBeginScrollingAnimation(_ carousel: iCarousel)
    func carouselDidEndScrollingAnimation(_ carousel: iCarousel)
    func carouselDidScroll(_ carousel: iCarousel)
    func carouselCurrentItemIndexDidChange(_ carousel: iCarousel)
    func carouselWillBeginDragging(_ carousel: iCarousel)
    func carouselDidEndDragging(_ carousel: iCarousel, willDecelerate decelerate: Bool)
    func carouselWillBeginDecelerating(_ carousel: iCarousel)
    func carouselDidEndDecelerating(_ carousel: iCarousel)
    func carousel(_ carousel: iCarousel, shouldSelectItemAt index: Int) -> Bool
    func carousel(_ carousel: iCarousel, didSelectItemAt index: Int)
    func carouselItemWidth(_ carousel: iCarousel) -> CGFloat
    func carousel(_ carousel: iCarousel, itemTransformForOffset offset: CGFloat, baseTransform transform: CATransform3D) -> CATransform3D
    func carousel(_ carousel: iCarousel, valueFor option: iCarouselOption, withDefault value: CGFloat) -> CGFloat
}

extension iCarouselDelegate {
    public func carouselWillBeginScrollingAnimation(_ carousel: iCarousel) {}
    public func carouselDidEndScrollingAnimation(_ carousel: iCarousel) {}
    public func carouselDidScroll(_ carousel: iCarousel) {}
    public func carouselCurrentItemIndexDidChange(_ carousel: iCarousel) {}
    public func carouselWillBeginDragging(_ carousel: iCarousel) {}
    public func carouselDidEndDragging(_ carousel: iCarousel, willDecelerate decelerate: Bool) {}
    public func carouselWillBeginDecelerating(_ carousel: iCarousel) {}
    public func carouselDidEndDecelerating(_ carousel: iCarousel) {}
    public func carousel(_ carousel: iCarousel, shouldSelectItemAt index: Int) -> Bool { true }
    public func carousel(_ carousel: iCarousel, didSelectItemAt index: Int) {}
    public func carouselItemWidth(_ carousel: iCarousel) -> CGFloat { 0 }
    public func carousel(_ carousel: iCarousel, itemTransformForOffset offset: CGFloat, baseTransform transform: CATransform3D) -> CATransform3D { transform }
    public func carousel(_ carousel: iCarousel, valueFor option: iCarouselOption, withDefault value: CGFloat) -> CGFloat { value }

    func _willBeginScrolling(_ c: iCarousel) { carouselWillBeginScrollingAnimation(c) }
    func _didEndScrolling(_ c: iCarousel) { carouselDidEndScrollingAnimation(c) }
    func _didScroll(_ c: iCarousel) { carouselDidScroll(c) }
    func _indexDidChange(_ c: iCarousel) { carouselCurrentItemIndexDidChange(c) }
    func _willBeginDragging(_ c: iCarousel) { carouselWillBeginDragging(c) }
    func _didEndDragging(_ c: iCarousel, _ decelerate: Bool) { carouselDidEndDragging(c, willDecelerate: decelerate) }
    func _willBeginDecelerating(_ c: iCarousel) { carouselWillBeginDecelerating(c) }
    func _didEndDecelerating(_ c: iCarousel) { carouselDidEndDecelerating(c) }
    func _shouldSelect(_ c: iCarousel, _ i: Int) -> Bool { carousel(c, shouldSelectItemAt: i) }
    func _didSelect(_ c: iCarousel, _ i: Int) { carousel(c, didSelectItemAt: i) }
    func _itemWidth(_ c: iCarousel) -> CGFloat? { let w = carouselItemWidth(c); return w > 0 ? w : nil }
    func _transform(_ c: iCarousel, _ offset: CGFloat, _ base: CATransform3D) -> CATransform3D? {
        carousel(c, itemTransformForOffset: offset, baseTransform: base)
    }
    func _value(_ c: iCarousel, _ option: iCarouselOption, _ value: CGFloat) -> CGFloat {
        carousel(c, valueFor: option, withDefault: value)
    }
}
#endif

/// A scrolling row of item views laid out in 3D by its `type`.
@MainActor
open class iCarousel: UIView {
    open weak var dataSource: (any iCarouselDataSource)? { didSet { if dataSource !== oldValue { reloadData() } } }
    open weak var delegate: (any iCarouselDelegate)? { didSet { setNeedsLayout() } }
    open var type: iCarouselType = .linear { didSet { setNeedsLayout() } }
    open var perspective: CGFloat = -1.0 / 500 { didSet { setNeedsLayout() } }
    open var decelerationRate: CGFloat = 0.95
    open var scrollSpeed: CGFloat = 1
    open var bounceDistance: CGFloat = 1
    open var isScrollEnabled = true
    open var isPagingEnabled = false
    open var isVertical = false { didSet { setNeedsLayout() } }
    open var bounces = true
    open var contentOffset: CGSize = .zero { didSet { setNeedsLayout() } }
    open var viewpointOffset: CGSize = .zero { didSet { setNeedsLayout() } }
    open var stopAtItemBoundary = true
    open var scrollToItemBoundary = true
    open var ignorePerpendicularSwipes = true
    open var centerItemWhenSelected = true
    open var autoscroll: CGFloat = 0 { didSet { updateTicking() } }
    open private(set) var numberOfItems = 0
    open private(set) var numberOfPlaceholders = 0
    open private(set) var isDragging = false
    open private(set) var isDecelerating = false
    open private(set) var isScrolling = false
    public let contentView = UIView()

    /// How far the carousel has scrolled, in items.
    open var scrollOffset: CGFloat {
        get { offset }
        set {
            stopMotion()
            setOffset(newValue)
        }
    }
    open var offsetMultiplier: CGFloat { delegate?._value(self, .offsetMultiplier, defaultOffsetMultiplier) ?? defaultOffsetMultiplier }
    open var itemWidth: CGFloat {
        delegate?._itemWidth(self) ?? itemViews.values.first.map { isVertical ? $0.bounds.height : $0.bounds.width } ?? 0
    }
    open var currentItemIndex: Int {
        get { clamp(Int((offset).rounded())) }
        set { scrollToItem(at: newValue, animated: false) }
    }
    open var currentItemView: UIView? { itemView(at: currentItemIndex) }
    open var numberOfVisibleItems: Int { visibleIndexes().count }
    open var indexesForVisibleItems: [NSNumber] { visibleIndexes().sorted().map { NSNumber(value: $0) } }
    open var visibleItemViews: [UIView] { visibleIndexes().sorted().compactMap { itemViews[$0] } }
    open var isWrapEnabled: Bool { wraps }

    private var offset: CGFloat = 0
    private var itemViews: [Int: UIView] = [:]
    private var reusable: [UIView] = []
    private var lastIndex = 0
    private var velocity: CGFloat = 0
    private var target: CGFloat?
    private var link: CADisplayLink?
    private var dragStart: CGFloat = 0

    public override init(frame: CGRect) {
        super.init(frame: frame)
        setUp()
    }
    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        setUp()
    }

    private func setUp() {
        contentView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        contentView.frame = bounds
        addSubview(contentView)
        let pan = UIPanGestureRecognizer { [weak self] in if let pan = $0 as? UIPanGestureRecognizer { self?.didPan(pan) } }
        let tap = UITapGestureRecognizer { [weak self] in if let tap = $0 as? UITapGestureRecognizer { self?.didTap(tap) } }
        contentView.addGestureRecognizer(pan)
        contentView.addGestureRecognizer(tap)
        clipsToBounds = true
    }

    // MARK: Items

    open func reloadData() {
        for view in itemViews.values { view.removeFromSuperview() }
        itemViews.removeAll()
        numberOfItems = max(0, dataSource?.numberOfItems(in: self) ?? 0)
        numberOfPlaceholders = dataSource?._placeholders(self) ?? 0
        offset = numberOfItems == 0 ? 0 : (wraps ? offset : min(max(offset, 0), CGFloat(numberOfItems - 1)))
        setNeedsLayout()
        layoutIfNeeded()
    }
    open func itemView(at index: Int) -> UIView? { itemViews[index] }
    open func index(ofItemView view: UIView) -> Int { itemViews.first { $0.value === view }?.key ?? NSNotFound }
    open func index(ofItemViewOrSubview view: UIView) -> Int {
        var current: UIView? = view
        while let v = current, v !== contentView {
            let i = index(ofItemView: v)
            if i != NSNotFound { return i }
            current = v.superview
        }
        return NSNotFound
    }
    open func offsetForItem(at index: Int) -> CGFloat {
        var d = CGFloat(index) - offset
        if wraps, numberOfItems > 0 {
            let n = CGFloat(numberOfItems)
            d = d - n * (d / n).rounded()
        }
        return d
    }
    open func itemView(at point: CGPoint) -> UIView? {
        visibleIndexes().sorted { abs(offsetForItem(at: $0)) < abs(offsetForItem(at: $1)) }
            .compactMap { itemViews[$0] }
            .first { $0.frame.contains(contentView.convert(point, from: self)) }
    }
    open func reloadItem(at index: Int, animated: Bool) {
        itemViews[index]?.removeFromSuperview()
        itemViews[index] = nil
        setNeedsLayout()
    }
    open func insertItem(at index: Int, animated: Bool) { reloadData() }
    open func removeItem(at index: Int, animated: Bool) { reloadData() }

    // MARK: Scrolling

    open func scroll(byOffset delta: CGFloat, duration: TimeInterval) { scroll(toOffset: offset + delta, duration: duration) }
    open func scroll(toOffset newOffset: CGFloat, duration: TimeInterval) {
        guard duration > 0 else { scrollOffset = newOffset; return }
        delegate?._willBeginScrolling(self)
        isScrolling = true
        target = newOffset
        velocity = 0
        updateTicking()
    }
    open func scroll(byNumberOfItems count: Int, duration: TimeInterval) { scroll(byOffset: CGFloat(count), duration: duration) }
    open func scrollToItem(at index: Int, duration: TimeInterval) {
        scroll(toOffset: offset + offsetForItem(at: clamp(index)), duration: duration)
    }
    open func scrollToItem(at index: Int, animated: Bool) { scrollToItem(at: index, duration: animated ? 0.4 : 0) }

    private func didPan(_ pan: UIPanGestureRecognizer) {
        guard isScrollEnabled, numberOfItems > 0 else { return }
        let width = max(1, itemWidth)
        let moved = pan.translation(in: self)
        let along = isVertical ? moved.y : moved.x
        switch pan.state {
        case .began:
            stopMotion()
            isDragging = true
            dragStart = offset
            delegate?._willBeginDragging(self)
        case .changed:
            setOffset(dragStart - along / width * scrollSpeed / max(0.01, offsetMultiplier))
        case .ended, .cancelled:
            isDragging = false
            let speed = pan.velocity(in: self)
            velocity = -(isVertical ? speed.y : speed.x) / width * scrollSpeed / max(0.01, offsetMultiplier)
            let decelerate = abs(velocity) > 0.5 && !isPagingEnabled
            delegate?._didEndDragging(self, decelerate)
            if decelerate { delegate?._willBeginDecelerating(self) }
            isDecelerating = true
            if !decelerate || isPagingEnabled {
                let next = isPagingEnabled ? (offset + (velocity > 0.5 ? 0.5 : velocity < -0.5 ? -0.5 : 0)).rounded() : offset.rounded()
                target = next
            }
            updateTicking()
        default:
            break
        }
    }

    private func didTap(_ tap: UITapGestureRecognizer) {
        guard let view = itemView(at: tap.location(in: self)) else { return }
        let index = index(ofItemView: view)
        guard index != NSNotFound, delegate?._shouldSelect(self, index) ?? true else { return }
        if centerItemWhenSelected, index != currentItemIndex { scrollToItem(at: index, animated: true) }
        delegate?._didSelect(self, index)
    }

    private func stopMotion() {
        target = nil
        velocity = 0
        isDecelerating = false
        isScrolling = false
        updateTicking()
    }

    private func updateTicking() {
        let moving = target != nil || abs(velocity) > 0.01 || (autoscroll != 0 && !isDragging)
        if moving, link == nil {
            let link = CADisplayLink { [weak self] link in self?.step(link.duration) }
            link.add(to: .main, forMode: .common)
            self.link = link
        } else if !moving, let link {
            link.invalidate()
            self.link = nil
        }
    }

    private func step(_ dt: Double) {
        let dt = CGFloat(max(1.0 / 120, min(dt, 0.1)))
        if let goal = target {
            let next = offset + (goal - offset) * min(1, dt * 12)
            if abs(goal - next) < 0.001 {
                setOffset(goal)
                target = nil
                if isScrolling { isScrolling = false; delegate?._didEndScrolling(self) }
                if isDecelerating { isDecelerating = false; delegate?._didEndDecelerating(self) }
            } else {
                setOffset(next)
            }
        } else if abs(velocity) > 0.01 {
            setOffset(offset + velocity * dt)
            velocity *= pow(decelerationRate, dt * 60)
            if abs(velocity) < 0.5 {
                velocity = 0
                target = stopAtItemBoundary || scrollToItemBoundary ? offset.rounded() : nil
                if target == nil, isDecelerating { isDecelerating = false; delegate?._didEndDecelerating(self) }
            }
        } else if autoscroll != 0, !isDragging {
            setOffset(offset - autoscroll * dt)
        }
        updateTicking()
    }

    private func setOffset(_ value: CGFloat) {
        var value = value
        if !wraps, numberOfItems > 0 {
            let top = CGFloat(numberOfItems - 1)
            let reach = bounces ? bounceDistance : 0
            value = min(max(value, -reach), top + reach)
            if !isDragging && target == nil && abs(velocity) < 0.01 { value = min(max(value, 0), top) }
        }
        offset = value
        setNeedsLayout()
        layoutIfNeeded()
        delegate?._didScroll(self)
        if currentItemIndex != lastIndex {
            lastIndex = currentItemIndex
            delegate?._indexDidChange(self)
        }
    }

    private func clamp(_ index: Int) -> Int {
        guard numberOfItems > 0 else { return 0 }
        if wraps { return ((index % numberOfItems) + numberOfItems) % numberOfItems }
        return min(max(index, 0), numberOfItems - 1)
    }

    // MARK: Layout

    private var defaultOffsetMultiplier: CGFloat { type == .coverFlow || type == .coverFlow2 ? 2 : 1 }

    private var wraps: Bool {
        let wrapDefault: Bool
        switch type {
        case .rotary, .invertedRotary, .cylinder, .invertedCylinder, .wheel, .invertedWheel: wrapDefault = true
        default: wrapDefault = false
        }
        return (delegate?._value(self, .wrap, wrapDefault ? 1 : 0) ?? (wrapDefault ? 1 : 0)) > 0
    }

    private func value(_ option: iCarouselOption, _ fallback: CGFloat) -> CGFloat { delegate?._value(self, option, fallback) ?? fallback }

    private func visibleIndexes() -> [Int] {
        guard numberOfItems > 0 else { return [] }
        let width = max(1, itemWidth)
        let span = (isVertical ? bounds.height : bounds.width) / width
        let fallback: CGFloat
        switch type {
        case .coverFlow, .coverFlow2: fallback = min(CGFloat(numberOfItems), span * 4 + 2)
        case .linear: fallback = min(CGFloat(numberOfItems), span + 2)
        default: fallback = CGFloat(numberOfItems)
        }
        let count = min(numberOfItems, max(1, Int(value(.visibleItems, fallback).rounded(.up))))
        // The current item, then outward from it on both sides, until `count` are in.
        let center = Int(offset.rounded())
        var result: [Int] = [], seen = Set<Int>()
        for distance in 0...numberOfItems {
            for i in distance == 0 ? [center] : [center - distance, center + distance] {
                let index = wraps ? clamp(i) : i
                guard index >= 0, index < numberOfItems, seen.insert(index).inserted, result.count < count else { continue }
                result.append(index)
            }
            if result.count >= count { break }
        }
        return result
    }

    open override func layoutSubviews() {
        super.layoutSubviews()
        contentView.frame = bounds
        let visible = Set(visibleIndexes())
        for (index, view) in itemViews where !visible.contains(index) {
            view.removeFromSuperview()
            itemViews[index] = nil
            reusable.append(view)
        }
        for index in visible where itemViews[index] == nil {
            guard let dataSource else { break }
            let view = dataSource.carousel(self, viewForItemAt: index, reusing: reusable.popLast())
            itemViews[index] = view
            contentView.addSubview(view)
        }
        let center = CGPoint(x: bounds.midX + contentOffset.width, y: bounds.midY + contentOffset.height)
        let width = max(1, itemWidth)
        let ordered = itemViews.sorted { abs(offsetForItem(at: $0.key)) > abs(offsetForItem(at: $1.key)) }
        for (z, (index, view)) in ordered.enumerated() {
            let d = offsetForItem(at: index)
            view.center = center
            view.layer.transform = transform(forOffset: d, width: width)
            view.layer.zPosition = CGFloat(z)
            view.alpha = alpha(forOffset: d)
            view.isHidden = value(.showBackfaces, 1) == 0 && isFacingAway(view.layer.transform)
        }
    }

    private func transform(forOffset d: CGFloat, width: CGFloat) -> CATransform3D {
        var t = CATransform3DIdentity
        t.m34 = perspective
        t = CATransform3DTranslate(t, -viewpointOffset.width, -viewpointOffset.height, 0)
        let along: (CGFloat) -> CATransform3D = { [isVertical] amount in
            isVertical ? CATransform3DTranslate(t, 0, amount, 0) : CATransform3DTranslate(t, amount, 0, 0)
        }
        let count = CGFloat(max(1, numberOfItems))
        switch type {
        case .custom:
            return delegate?._transform(self, d, t) ?? along(d * width)
        case .linear:
            return along(d * width * value(.spacing, 1))
        case .rotary, .invertedRotary:
            let spacing = value(.spacing, 1)
            let arc = value(.arc, .pi * 2)
            var radius = value(.radius, max(width * spacing / 2, width * spacing / 2 / tan(arc / 2 / count)))
            var angle = value(.angle, d / count * arc)
            if type == .invertedRotary { radius = -radius; angle = -angle }
            return isVertical
                ? CATransform3DTranslate(t, 0, radius * sin(angle), radius * cos(angle) - radius)
                : CATransform3DTranslate(t, radius * sin(angle), 0, radius * cos(angle) - radius)
        case .cylinder, .invertedCylinder:
            let spacing = value(.spacing, 1)
            let arc = value(.arc, .pi * 2)
            var radius = value(.radius, max(0.01, width * spacing / 2 / tan(arc / 2 / count)))
            var angle = value(.angle, d / count * arc)
            if type == .invertedCylinder { radius = -radius; angle = -angle }
            t = CATransform3DTranslate(t, 0, 0, -radius)
            t = isVertical ? CATransform3DRotate(t, angle, -1, 0, 0) : CATransform3DRotate(t, angle, 0, 1, 0)
            return CATransform3DTranslate(t, 0, 0, radius + 0.01)
        case .wheel, .invertedWheel:
            let spacing = value(.spacing, 1)
            let arc = value(.arc, .pi * 2)
            var radius = value(.radius, width * spacing * count / arc)
            var angle = value(.angle, d / count * arc)
            if type == .invertedWheel { radius = -radius; angle = -angle }
            if isVertical {
                t = CATransform3DTranslate(t, -radius, 0, 0)
                t = CATransform3DRotate(t, angle, 0, 0, 1)
                return CATransform3DTranslate(t, radius, 0, d * 0.01)
            }
            t = CATransform3DTranslate(t, 0, radius, 0)
            t = CATransform3DRotate(t, angle, 0, 0, 1)
            return CATransform3DTranslate(t, 0, -radius, d * 0.01)
        case .coverFlow, .coverFlow2:
            let tilt = value(.tilt, 0.9)
            let spacing = value(.spacing, 0.25)
            let clamped = max(-1, min(1, d))
            let x = (clamped * 0.5 * tilt + d * spacing) * width
            let z = abs(clamped) * -width * 0.5
            t = isVertical ? CATransform3DTranslate(t, 0, x, z) : CATransform3DTranslate(t, x, 0, z)
            return isVertical ? CATransform3DRotate(t, -clamped * .pi / 2 * tilt, -1, 0, 0)
                              : CATransform3DRotate(t, -clamped * .pi / 2 * tilt, 0, 1, 0)
        case .timeMachine, .invertedTimeMachine:
            let tilt = value(.tilt, 0.3)
            let spacing = value(.spacing, 1)
            var d = d
            if type == .invertedTimeMachine { d = -d }
            return isVertical ? CATransform3DTranslate(t, 0, d * width * tilt, d * width * spacing)
                              : CATransform3DTranslate(t, d * width * tilt, 0, d * width * spacing)
        }
    }

    private func alpha(forOffset d: CGFloat) -> CGFloat {
        let fadeMin = value(.fadeMin, -.infinity), fadeMax = value(.fadeMax, .infinity)
        let range = value(.fadeRange, 1), minAlpha = value(.fadeMinAlpha, 0)
        var distance: CGFloat = 0
        if d > fadeMax { distance = d - fadeMax } else if d < fadeMin { distance = fadeMin - d }
        return 1 - min(distance, range) / max(range, 0.0001) * (1 - minAlpha)
    }

    private func isFacingAway(_ t: CATransform3D) -> Bool { t.m33 < 0 }
}
