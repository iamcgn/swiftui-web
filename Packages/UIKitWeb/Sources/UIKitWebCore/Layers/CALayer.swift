// CALayer (Docs/elements/UIKit/CALayer.md): the retained visual tree. Every view owns a layer;
// the scene paints the layer tree into the display list. Geometry is CoreAnimation's: `bounds`,
// `position` and `anchorPoint` define `frame`; the transform applies about the anchor.
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif

/// A 3D transform, kept to its affine part (the painter is 2D).
public struct CATransform3D: Equatable, Sendable {
    public var m11: CGFloat = 1, m12: CGFloat = 0, m13: CGFloat = 0, m14: CGFloat = 0
    public var m21: CGFloat = 0, m22: CGFloat = 1, m23: CGFloat = 0, m24: CGFloat = 0
    public var m31: CGFloat = 0, m32: CGFloat = 0, m33: CGFloat = 1, m34: CGFloat = 0
    public var m41: CGFloat = 0, m42: CGFloat = 0, m43: CGFloat = 0, m44: CGFloat = 1

    public init() {}

    public init(affine: CGAffineTransform) {
        m11 = affine.a; m12 = affine.b; m21 = affine.c; m22 = affine.d; m41 = affine.tx; m42 = affine.ty
    }

    /// The affine part.
    public var affine: CGAffineTransform { CGAffineTransform(a: m11, b: m12, c: m21, d: m22, tx: m41, ty: m42) }
    public var isIdentity: Bool { self == CATransform3D() }
}

public let CATransform3DIdentity = CATransform3D()

/// What a layer's delegate is: a view is its layer's. Each requirement is optional, as in
/// Core Animation: a delegate implements those it needs.
@preconcurrency @MainActor
public protocol CALayerDelegate: AnyObject {
    /// Updates the layer's contents itself, in place of drawing.
    func display(_ layer: CALayer)
    /// Draws the layer's content with the context (the layer's bounds, origin at the top left).
    func draw(_ layer: CALayer, in ctx: UIGraphicsRecordingContext)
    /// Called just before the layer draws.
    func layerWillDraw(_ layer: CALayer)
    /// Lays out the layer's sublayers (the layer's bounds changed or it was told to).
    func layoutSublayers(of layer: CALayer)
    /// The action for a change to the layer's `event` key: nil to let the layer look further,
    /// `NSNull` for none.
    func action(for layer: CALayer, forKey event: String) -> (any CAAction)?
}

extension CALayerDelegate {
    /// Not implementing `display(_:)`: the layer draws (`layerWillDraw`, then `draw(_:in:)`).
    public func display(_ layer: CALayer) { CALayer.delegateDisplayDeclined = true }
    public func draw(_ layer: CALayer, in ctx: UIGraphicsRecordingContext) {}
    public func layerWillDraw(_ layer: CALayer) {}
    public func layoutSublayers(of layer: CALayer) {}
    public func action(for layer: CALayer, forKey event: String) -> (any CAAction)? { nil }
}
public func CATransform3DMakeAffineTransform(_ m: CGAffineTransform) -> CATransform3D { CATransform3D(affine: m) }
public func CATransform3DGetAffineTransform(_ t: CATransform3D) -> CGAffineTransform { t.affine }
public func CATransform3DIsIdentity(_ t: CATransform3D) -> Bool { t.isIdentity }
public func CATransform3DMakeTranslation(_ tx: CGFloat, _ ty: CGFloat, _ tz: CGFloat) -> CATransform3D { CATransform3DTranslate(CATransform3DIdentity, tx, ty, tz) }
public func CATransform3DMakeScale(_ sx: CGFloat, _ sy: CGFloat, _ sz: CGFloat) -> CATransform3D { CATransform3DScale(CATransform3DIdentity, sx, sy, sz) }
/// A turn by `angle` radians about the axis (`x`, `y`, `z`); none when the axis has no length.
public func CATransform3DMakeRotation(_ angle: CGFloat, _ x: CGFloat, _ y: CGFloat, _ z: CGFloat) -> CATransform3D { CATransform3D._rotation(angle, x, y, z) }

// Composing transforms, with Core Animation's full 4×4 arithmetic (row vectors, so
// `CATransform3DConcat(a, b)` applies `a` and then `b`). A layer is drawn through its transform
// with depth dropped: a turn about the x or y axis with no perspective shows as the flattened
// view of the turned plane, a card spun about its vertical axis narrowing (SwiftUIExperiments'
// swipe and text-scroll interactions, OldOS's camera preview), and a perspective term (m34, in
// the layer's transform or its superlayer's sublayerTransform) draws the far side smaller.

/// `a` followed by `b`.
public func CATransform3DConcat(_ a: CATransform3D, _ b: CATransform3D) -> CATransform3D {
    let l = a._rows, r = b._rows
    var out = [[CGFloat]](repeating: [0, 0, 0, 0], count: 4)
    for i in 0..<4 {
        for j in 0..<4 {
            out[i][j] = l[i][0] * r[0][j] + l[i][1] * r[1][j] + l[i][2] * r[2][j] + l[i][3] * r[3][j]
        }
    }
    return CATransform3D(_rows: out)
}

/// `t` turned by `angle` radians about the axis (`x`, `y`, `z`), applied before `t`.
public func CATransform3DRotate(_ t: CATransform3D, _ angle: CGFloat, _ x: CGFloat, _ y: CGFloat, _ z: CGFloat) -> CATransform3D {
    CATransform3DConcat(CATransform3D._rotation(angle, x, y, z), t)
}

/// `t` moved by (`tx`, `ty`, `tz`), applied before `t`.
public func CATransform3DTranslate(_ t: CATransform3D, _ tx: CGFloat, _ ty: CGFloat, _ tz: CGFloat) -> CATransform3D {
    var m = CATransform3D()
    m.m41 = tx; m.m42 = ty; m.m43 = tz
    return CATransform3DConcat(m, t)
}

/// `t` scaled by (`sx`, `sy`, `sz`), applied before `t`.
public func CATransform3DScale(_ t: CATransform3D, _ sx: CGFloat, _ sy: CGFloat, _ sz: CGFloat) -> CATransform3D {
    var m = CATransform3D()
    m.m11 = sx; m.m22 = sy; m.m33 = sz
    return CATransform3DConcat(m, t)
}

/// Whether two transforms are exactly equal.
public func CATransform3DEqualToTransform(_ a: CATransform3D, _ b: CATransform3D) -> Bool { a == b }

/// Whether the transform is an affine one (no depth or perspective terms).
public func CATransform3DIsAffine(_ t: CATransform3D) -> Bool {
    t.m13 == 0 && t.m14 == 0 && t.m23 == 0 && t.m24 == 0 && t.m31 == 0 && t.m32 == 0
        && t.m33 == 1 && t.m34 == 0 && t.m43 == 0 && t.m44 == 1
}

/// The inverse, or `t` itself when it has none (as Core Animation answers).
public func CATransform3DInvert(_ t: CATransform3D) -> CATransform3D {
    // Gauss–Jordan elimination with partial pivoting on an equilibrated copy. Each row, then each
    // column, is scaled by a power of two (exact, no rounding) so its largest entry lies in
    // [1, 2): a scale of 1e-16 or a translation of 1e16 then pivots on numbers near 1 and
    // inverts (issue 173), while a singular matrix still leaves only rounding error in a pivot.
    // With A' = R·A·C, the inverse is A⁻¹ = C·A'⁻¹·R. The scales are kept as exponents and
    // applied one entry at a time, so a pair of them past Double's range (a scale of 1e-200
    // beside a translation of 1e200) scales an entry only as far as the entry itself goes.
    var a = t._rows
    guard a.joined().allSatisfy({ $0.isFinite }) else { return t }
    func scaled(_ x: CGFloat, _ e: Int) -> CGFloat { x == 0 ? 0 : CGFloat(sign: .plus, exponent: e, significand: x) }
    var r = [Int](repeating: 0, count: 4), c = [Int](repeating: 0, count: 4)
    for i in 0..<4 {
        let m = a[i].map(abs).max() ?? 0
        guard m > 0 else { return t }
        r[i] = -Int(m.exponent)
        for j in 0..<4 { a[i][j] = scaled(a[i][j], r[i]) }
    }
    for j in 0..<4 {
        let m = (0..<4).map { abs(a[$0][j]) }.max() ?? 0
        guard m > 0 else { return t }
        c[j] = -Int(m.exponent)
        for i in 0..<4 { a[i][j] = scaled(a[i][j], c[j]) }
    }
    var inv: [[CGFloat]] = [[1, 0, 0, 0], [0, 1, 0, 0], [0, 0, 1, 0], [0, 0, 0, 1]]
    let zero = (a.joined().map(abs).max() ?? 0) * 4 * CGFloat.ulpOfOne
    for col in 0..<4 {
        var pivot = col
        for row in col + 1..<4 where abs(a[row][col]) > abs(a[pivot][col]) { pivot = row }
        if abs(a[pivot][col]) <= zero { return t }
        a.swapAt(col, pivot); inv.swapAt(col, pivot)
        let p = a[col][col]
        for j in 0..<4 { a[col][j] /= p; inv[col][j] /= p }
        for row in 0..<4 where row != col {
            let f = a[row][col]
            if f == 0 { continue }
            for j in 0..<4 { a[row][j] -= f * a[col][j]; inv[row][j] -= f * inv[col][j] }
        }
    }
    for i in 0..<4 { for j in 0..<4 { inv[i][j] = scaled(inv[i][j], c[i] + r[j]) } }
    guard inv.joined().allSatisfy({ $0.isFinite }) else { return t }
    return CATransform3D(_rows: inv)
}

extension CATransform3D {
    var _rows: [[CGFloat]] {
        [[m11, m12, m13, m14], [m21, m22, m23, m24], [m31, m32, m33, m34], [m41, m42, m43, m44]]
    }

    init(_rows r: [[CGFloat]]) {
        m11 = r[0][0]; m12 = r[0][1]; m13 = r[0][2]; m14 = r[0][3]
        m21 = r[1][0]; m22 = r[1][1]; m23 = r[1][2]; m24 = r[1][3]
        m31 = r[2][0]; m32 = r[2][1]; m33 = r[2][2]; m34 = r[2][3]
        m41 = r[3][0]; m42 = r[3][1]; m43 = r[3][2]; m44 = r[3][3]
    }

    /// Core Animation's rotation about a unit axis (the identity for a zero axis).
    static func _rotation(_ angle: CGFloat, _ x: CGFloat, _ y: CGFloat, _ z: CGFloat) -> CATransform3D {
        let length = (x * x + y * y + z * z).squareRoot()
        guard length > 0 else { return CATransform3D() }
        let (x, y, z) = (x / length, y / length, z / length)
        let c = CGFloat(_cos(Double(angle))), s = CGFloat(_sin(Double(angle))), t = 1 - c
        var m = CATransform3D()
        m.m11 = t * x * x + c;     m.m12 = t * x * y + z * s; m.m13 = t * x * z - y * s
        m.m21 = t * x * y - z * s; m.m22 = t * y * y + c;     m.m23 = t * y * z + x * s
        m.m31 = t * x * z + y * s; m.m32 = t * y * z - x * s; m.m33 = t * z * z + c
        return m
    }
}

/// Which corners a layer's `cornerRadius` rounds.
public struct CACornerMask: OptionSet, Hashable, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    public static let layerMinXMinYCorner = CACornerMask(rawValue: 1)
    public static let layerMaxXMinYCorner = CACornerMask(rawValue: 2)
    public static let layerMinXMaxYCorner = CACornerMask(rawValue: 4)
    public static let layerMaxXMaxYCorner = CACornerMask(rawValue: 8)
    public static let all: CACornerMask = [.layerMinXMinYCorner, .layerMaxXMinYCorner, .layerMinXMaxYCorner, .layerMaxXMaxYCorner]
}

/// The corner curve of a rounded layer.
public struct CALayerCornerCurve: Hashable, Sendable, RawRepresentable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let circular = CALayerCornerCurve(rawValue: "circular")
    public static let continuous = CALayerCornerCurve(rawValue: "continuous")
}

/// The layer tree's root: with an Objective-C runtime (decision 0023) it is `NSObject`, as
/// Core Animation's is, so a layer can be passed to and returned from `@objc` methods (the
/// layer delegate's `display(_:)`); without one it is the responders' plain root.
public typealias CALayerBase = UIResponderBase

/// An object that manages image-based content and allows you to perform animations on that
/// content.
@preconcurrency @MainActor
open class CALayer: CALayerBase {
    // MARK: Geometry

    /// The layer's own coordinate rectangle: its size, and the origin its content is scrolled to.
    open var bounds = CGRect.zero {
        didSet {
            if bounds != oldValue {
                UIViewAnimationContext.record(self, .bounds, from: .rect(oldValue), to: .rect(bounds))
                boundsDidChange(from: oldValue)
            }
        }
    }
    /// Where the anchor point sits in the superlayer's coordinates.
    open var position = CGPoint.zero {
        didSet {
            if position != oldValue {
                UIViewAnimationContext.record(self, .position, from: .point(oldValue), to: .point(position))
                setNeedsDisplay()
            }
        }
    }
    /// The animation groups with a running animation of one of this layer's properties.
    var animatingGroups: [UIViewAnimationGroup] = []

    // MARK: Timing (CAMediaTiming)

    /// The layer's clock, as Core Animation keeps it: its local time is the superlayer's minus
    /// `beginTime`, times `speed`, plus `timeOffset`. Speed scales the animations of the layer
    /// and its sublayers (0 pauses them), and a change that moves the local time moves the
    /// running animations with it (LayerTiming.swift).
    open var speed: Float = 1 {
        didSet { if speed != oldValue { clockDidChange(speed: oldValue, timeOffset: timeOffset, beginTime: beginTime) } }
    }
    open var timeOffset: Double = 0 {
        didSet { if timeOffset != oldValue { clockDidChange(speed: speed, timeOffset: oldValue, beginTime: beginTime) } }
    }
    open var beginTime: Double = 0 {
        didSet { if beginTime != oldValue { clockDidChange(speed: speed, timeOffset: timeOffset, beginTime: oldValue) } }
    }
    /// The rest of CAMediaTiming on a layer: kept, and the layer's clock runs without end, as
    /// it does with these at their defaults (a duration of 0 is an endless active time).
    open var duration: Double = 0
    open var repeatCount: Float = 0
    open var repeatDuration: Double = 0
    open var autoreverses = false
    open var fillMode: CAMediaTimingFillMode = .removed
    /// The point of `bounds`, in unit coordinates, that `position` places and transforms pivot on.
    open var anchorPoint = CGPoint(x: 0.5, y: 0.5) {
        didSet {
            if anchorPoint != oldValue {
                UIViewAnimationContext.record(self, .anchorPoint, from: .point(oldValue), to: .point(anchorPoint))
                setNeedsDisplay()
            }
        }
    }
    open var zPosition: CGFloat = 0 {
        didSet { if zPosition != oldValue { UIViewAnimationContext.record(self, .zPosition, from: .scalar(Double(oldValue)), to: .scalar(Double(zPosition))) } }
    }
    /// Kept, not drawn: the painter is 2D, so a layer's back never faces the viewer.
    open var isDoubleSided = true
    /// Kept, not drawn: the transform CoreAnimation applies to the sublayers (a perspective
    /// for a 3D flip); each sublayer's own transform is drawn.
    open var sublayerTransform = CATransform3DIdentity
    open var transform = CATransform3DIdentity {
        didSet {
            if transform != oldValue {
                UIViewAnimationContext.record(self, .transform, from: .layerTransform(oldValue), to: .layerTransform(transform))
                setNeedsDisplay()
            }
        }
    }

    /// The layer's frame in its superlayer's coordinates, from the bounds, position and anchor
    /// (with the transform applied, as CoreAnimation does).
    open var frame: CGRect {
        get {
            let untransformed = CGRect(x: position.x - bounds.width * anchorPoint.x, y: position.y - bounds.height * anchorPoint.y,
                                       width: bounds.width, height: bounds.height)
            if transform.isIdentity { return untransformed }
            return untransformed.applying(transformAboutAnchor)
        }
        set {
            // Setting the frame with a transform in place is undefined in CoreAnimation; the
            // untransformed frame is set.
            bounds.size = newValue.size
            position = CGPoint(x: newValue.minX + newValue.width * anchorPoint.x, y: newValue.minY + newValue.height * anchorPoint.y)
        }
    }

    /// The affine transform applied about the anchor, in superlayer coordinates.
    var transformAboutAnchor: CGAffineTransform {
        let anchor = CGPoint(x: position.x, y: position.y)
        return CGAffineTransform(translationX: -anchor.x, y: -anchor.y)
            .concatenating(transform.affine)
            .concatenating(CGAffineTransform(translationX: anchor.x, y: anchor.y))
    }

    public func affineTransform() -> CGAffineTransform { transform.affine }
    public func setAffineTransform(_ m: CGAffineTransform) { transform = CATransform3D(affine: m) }

    func boundsDidChange(from old: CGRect) {
        // A repaint; the drawn content is drawn again at a new size only when the layer asks
        // for it (`needsDisplayOnBoundsChange`), and stretched otherwise.
        let drawn = drawnContent
        setNeedsDisplay()
        if old.size != bounds.size {
            setNeedsLayout()
            if !needsDisplayOnBoundsChange, drawn != nil { keepsDrawnContent = true }
        }
    }

    // MARK: Appearance

    open var backgroundColor: CGColor? {
        didSet {
            UIViewAnimationContext.record(self, .backgroundColor, from: .color(oldValue.flatMap { RGBA(cgColor: $0) }), to: .color(backgroundColor.flatMap { RGBA(cgColor: $0) }))
            setNeedsDisplay()
        }
    }
    open var cornerRadius: CGFloat = 0 {
        didSet {
            if cornerRadius != oldValue { UIViewAnimationContext.record(self, .cornerRadius, from: .scalar(Double(oldValue)), to: .scalar(Double(cornerRadius))) }
            setNeedsDisplay()
        }
    }
    open var maskedCorners: CACornerMask = .all { didSet { setNeedsDisplay() } }
    open var cornerCurve: CALayerCornerCurve = .circular { didSet { setNeedsDisplay() } }
    open var borderWidth: CGFloat = 0 {
        didSet {
            if borderWidth != oldValue { UIViewAnimationContext.record(self, .borderWidth, from: .scalar(Double(oldValue)), to: .scalar(Double(borderWidth))) }
            setNeedsDisplay()
        }
    }
    open var borderColor: CGColor? = CGColor(red: 0, green: 0, blue: 0, alpha: 1) {
        didSet {
            UIViewAnimationContext.record(self, .borderColor, from: .color(oldValue.flatMap { RGBA(cgColor: $0) }), to: .color(borderColor.flatMap { RGBA(cgColor: $0) }))
            setNeedsDisplay()
        }
    }
    open var opacity: Float = 1 {
        didSet {
            if opacity != oldValue { UIViewAnimationContext.record(self, .opacity, from: .scalar(Double(oldValue)), to: .scalar(Double(opacity))) }
            setNeedsDisplay()
        }
    }
    /// A hidden layer isn't drawn. Hiding a layer in a painted tree runs its `onOrderOut`
    /// action and showing it again its `onOrderIn` (Layers/CAAction.swift).
    open var isHidden = false {
        didSet {
            setNeedsDisplay()
            if isHidden != oldValue, superlayer != nil { runEventAction(isHidden ? kCAOnOrderOut : kCAOnOrderIn) }
        }
    }
    open var masksToBounds = false { didSet { setNeedsDisplay() } }
    open var shadowColor: CGColor? = CGColor(red: 0, green: 0, blue: 0, alpha: 1) {
        didSet {
            let from = oldValue.flatMap { RGBA(cgColor: $0) }, to = shadowColor.flatMap { RGBA(cgColor: $0) }
            if from != to { UIViewAnimationContext.record(self, .shadowColor, from: .color(from), to: .color(to)) }
            setNeedsDisplay()
        }
    }
    open var shadowOpacity: Float = 0 {
        didSet {
            if shadowOpacity != oldValue { UIViewAnimationContext.record(self, .shadowOpacity, from: .scalar(Double(oldValue)), to: .scalar(Double(shadowOpacity))) }
            setNeedsDisplay()
        }
    }
    open var shadowOffset = CGSize(width: 0, height: -3) {
        didSet {
            if shadowOffset != oldValue {
                UIViewAnimationContext.record(self, .shadowOffset, from: .point(CGPoint(x: oldValue.width, y: oldValue.height)),
                                              to: .point(CGPoint(x: shadowOffset.width, y: shadowOffset.height)))
            }
            setNeedsDisplay()
        }
    }
    open var shadowRadius: CGFloat = 3 {
        didSet {
            if shadowRadius != oldValue { UIViewAnimationContext.record(self, .shadowRadius, from: .scalar(Double(oldValue)), to: .scalar(Double(shadowRadius))) }
            setNeedsDisplay()
        }
    }
    /// The shape that casts the shadow instead of the layer's composite (in the layer's
    /// bounds). An opaque layer paints the shape in its background colour under its shadow;
    /// a layer that isn't opaque, a clear one included, casts the shape's shadow alone.
    open var shadowPath: CGPath? {
        get { _shadowPath?.cgPath }
        set { _shadowPath = newValue.map { Path($0) } }
    }
    /// The shadow's shape as the substrate's `Path`, which painting and animation read.
    var _shadowPath: Path? {
        didSet {
            if _shadowPath != oldValue { UIViewAnimationContext.record(self, .shadowPath, from: .path(oldValue), to: .path(_shadowPath)) }
            setNeedsDisplay()
        }
    }
    open var contentsScale: CGFloat = 2
    /// Whether Core Animation caches the layer's composite as a bitmap, and the scale it caches
    /// at (SwiftUIExperiments' pixel animations rasterize at the screen's scale). The display
    /// list is redrawn as vectors either way, so neither changes what is painted.
    open var shouldRasterize = false
    open var rasterizationScale: CGFloat = 1
    /// Whether the layer promises to fill its bounds with opaque content, so Core Animation can
    /// skip what lies beneath (false by default, as Core Animation's). A drawing hint: the
    /// display list paints the layer as it is either way.
    open var isOpaque = false
    /// The layer's image (a `CGImage`), drawn in its bounds by `contentsGravity` after its
    /// background and in place of its view's own content (LayerPainting.swift).
    open var contents: Any? {
        didSet {
            setNeedsDisplay()
            // An action set for `contents` runs (a fade between images); none by default.
            runEventAction("contents")
        }
    }
    open var contentsGravity: CALayerContentsGravity = .resize { didSet { setNeedsDisplay() } }
    /// The part of the image shown, in unit coordinates (all of it by default).
    open var contentsRect = CGRect(x: 0, y: 0, width: 1, height: 1) {
        didSet {
            if contentsRect != oldValue { UIViewAnimationContext.record(self, .contentsRect, from: .rect(oldValue), to: .rect(contentsRect)) }
            setNeedsDisplay()
        }
    }
    /// The part of the image that stretches, in unit coordinates of the image: the parts
    /// around it keep their size when the image is scaled (its corners) or stretch along one
    /// edge only, as a resizable image's insets do (CGImageDrawing.swift).
    open var contentsCenter = CGRect(x: 0, y: 0, width: 1, height: 1) { didSet { setNeedsDisplay() } }
    open var contentsFormat: CALayerContentsFormat = .RGBA8Uint
    /// How the image is sampled when drawn smaller (minification) or larger (magnification)
    /// than its pixels: `nearest` draws hard pixels (pixel art), the others smooth them. The
    /// browser draws an image file's pixels by it; a bitmap made in code is drawn smooth.
    open var minificationFilter: CALayerContentsFilter = .linear { didSet { setNeedsDisplay() } }
    open var magnificationFilter: CALayerContentsFilter = .linear { didSet { setNeedsDisplay() } }
    open var minificationFilterBias: Float = 0
    /// Kept, not drawn: the painter smooths every edge, so a turned layer's edges are
    /// antialiased whether or not it asks.
    open var allowsEdgeAntialiasing = false
    open var edgeAntialiasingMask: CAEdgeAntialiasingMask = [.layerLeftEdge, .layerRightEdge, .layerBottomEdge, .layerTopEdge]
    /// Whether the layer's opacity applies to it and its sublayers as one picture (true, as
    /// on iOS since 7), or to each of them on its own, so overlapping sublayers show through
    /// one another (LayerPainting.swift).
    open var allowsGroupOpacity = true { didSet { setNeedsDisplay() } }
    /// Kept, not drawn: drawing is recorded, never queued on another thread.
    open var drawsAsynchronously = false
    /// Whether `setNeedsDisplay` asked for `display` before the next paint.
    var needsDisplayCall = false
    /// Whether the sublayers need laying out (`setNeedsLayout`, a new size, a sublayer added
    /// or taken away) before the next paint: a standalone layer's `layoutSublayers` runs then.
    var needsLayoutCall = false
    /// What `draw(in:)` last drew, in the layer's bounds (nil when it drew nothing), and the
    /// bounds' size then; painted as the layer's content (LayerPainting.swift).
    var drawnContent: (commands: [DisplayCommand], size: CGSize)?
    /// Whether a new size draws the content again; otherwise the drawing is stretched to the
    /// new bounds by `contentsGravity` (only `resize` stretches; the others keep its size).
    open var needsDisplayOnBoundsChange = false
    /// The next `displayIfNeeded` keeps the drawn content (only the size changed).
    private var keepsDrawnContent = false
    open var name: String?
    /// Whether the layer has been painted: a standalone layer's property changes animate
    /// implicitly only once it has a presentation, as in Core Animation (a layer added and
    /// configured in the same transaction shows its values at once).
    var isCommitted = false
    /// A mask layer: its alpha clips this layer's content (its own fill and shape, if any).
    open var mask: CALayer?
    /// A detented sheet's corners, which are rounder at one end than the other (nil: every
    /// corner takes `cornerRadius`). The background fills them and `masksToBounds` clips to them.
    var cornerRadii: RectangleCornerRadii? { didSet { if cornerRadii != oldValue { setNeedsDisplay() } } }

    // MARK: Tree

    private var storedSublayers: [CALayer]?
    /// The sublayers, back to front. Setting the list takes each new layer from its current
    /// superlayer and lets go of the old ones that aren't in it, running their `onOrderIn` and
    /// `onOrderOut` actions and then this layer's `sublayers` action (Layers/CAAction.swift).
    open var sublayers: [CALayer]? {
        get { storedSublayers }
        set { setSublayers(newValue) }
    }
    public private(set) weak var superlayer: CALayer?
    /// The view this layer draws for, if it is a view's layer.
    weak var view: UIView?
    private weak var assignedDelegate: (any CALayerDelegate)?
    /// The layer's delegate: the view a view's layer belongs to, unless another is set.
    open var delegate: (any CALayerDelegate)? {
        get { assignedDelegate ?? view }
        set { assignedDelegate = newValue }
    }
    /// The actions for changes to the layer's keys (Layers/CAAction.swift): an `NSNull`
    /// stops a change from animating.
    open var actions: [String: any CAAction]?
    /// What the layer doesn't set itself, as Core Animation's style dictionary: actions under
    /// "actions" (asked after the layer's own `actions`), other values by key (read for keys
    /// the layer has no property for), and a further style under "style", searched in turn.
    open var style: [AnyHashable: Any]?

    /// The first value for `key` in the style, or in the styles it nests.
    func styleValue(forKey key: String) -> Any? {
        var level = style
        while let dictionary = level {
            if let value = dictionary[key] { return value }
            level = dictionary["style"] as? [AnyHashable: Any]
        }
        return nil
    }

    /// What a change to the `event` key does: the delegate's action, else the `actions`
    /// entry, else the class's default; an `NSNull` at any of them means none. A standalone
    /// layer's animatable property otherwise animates implicitly under the transaction.
    open func action(forKey event: String) -> (any CAAction)? {
        if let found = delegate?.action(for: self, forKey: event) { return found is NSNull ? nil : found }
        if let found = actions?[event] { return found is NSNull ? nil : found }
        var level = style
        while let dictionary = level {
            if let found = (dictionary["actions"] as? [String: Any])?[event] {
                if found is NSNull { return nil }
                if let action = found as? any CAAction { return action }
            }
            level = dictionary["style"] as? [AnyHashable: Any]
        }
        if let found = type(of: self).defaultAction(forKey: event) { return found is NSNull ? nil : found }
        // Path-valued properties animate only when asked: Core Animation gives them no
        // implicit animation (Docs/elements/UIKit/Animation.md, "Paths and shadows").
        guard LayerKeyPath(event) != nil, !Self.pathValuedKeys.contains(event) else { return nil }
        let implicit = CAImplicitAnimation(keyPath: event)
        implicit.duration = CATransaction.animationDuration()
        return implicit
    }

    /// The class's own action for a key: none.
    open class func defaultAction(forKey event: String) -> (any CAAction)? { nil }

    /// The value a key holds before anything sets it: none here, and a subclass gives its own
    /// keys' defaults, which key-value coding reads for a key never set (as Core Animation's).
    open class func defaultValue(forKey key: String) -> Any? { nil }

    /// Whether the key's value is archived with the layer: all of them, as Core Animation's
    /// default answers.
    open func shouldArchiveValue(forKey key: String) -> Bool { true }

    /// The keys whose values are paths, which change at once unless an action animates them.
    static let pathValuedKeys: Set<String> = ["path", "shadowPath"]

    /// The explicit animations added by key (Layers/CAAnimation.swift).
    var explicitAnimations: [String: (animation: CAAnimation, group: UIViewAnimationGroup)] = [:]

    public override required init() { super.init() }

    #if canImport(ObjectiveC)
    /// Key-value coding on a layer, as Core Animation's: a key the layer has no property for
    /// holds whatever is set under it (apps tag layers with `setValue(_:forKey:)`), where
    /// NSObject's default would raise. Nonisolated, as NSObject's key-value coding is.
    nonisolated(unsafe) private var valuesForUndefinedKeys: [String: Any] = [:]

    nonisolated open override func setValue(_ value: Any?, forUndefinedKey key: String) {
        valuesForUndefinedKeys[key] = value
    }

    nonisolated open override func value(forUndefinedKey key: String) -> Any? {
        if let value = valuesForUndefinedKeys[key] { return value }
        nonisolated(unsafe) var styled: Any?
        MainActor.assumeIsolated { styled = self.styleValue(forKey: key) ?? type(of: self).defaultValue(forKey: key) }
        return styled
    }

    /// A layer's own properties by their Core Animation key (`opacity`, `cornerRadius`,
    /// `hidden`…), as `setValue(_:forKey:)` sets them on iOS: the layer's Swift properties are not
    /// visible to the runtime's key-value coding, so without this a key like `opacity` would land
    /// among the undefined keys and the layer would not change. A value of the wrong type, or nil
    /// for a non-optional property, leaves the property as it was.
    nonisolated open override func setValue(_ value: Any?, forKey key: String) {
        nonisolated(unsafe) let value = value
        let handled = MainActor.assumeIsolated { self.setLayerProperty(value, forKey: key) }
        if !handled { super.setValue(value, forKey: key) }
        MainActor.assumeIsolated {
            if type(of: self).needsDisplay(forKey: key) { self.setNeedsDisplay() }
        }
    }

    nonisolated open override func value(forKey key: String) -> Any? {
        nonisolated(unsafe) var found: Any?? = nil
        MainActor.assumeIsolated { found = self.layerProperty(forKey: key) }
        if let found { return found }
        return super.value(forKey: key)
    }

    /// The value of a layer property by its key, or nil when the layer has no such property.
    func layerProperty(forKey key: String) -> Any?? {
        switch key {
        case "bounds": return .some(bounds)
        case "position": return .some(position)
        case "anchorPoint": return .some(anchorPoint)
        case "zPosition": return .some(zPosition)
        case "transform": return .some(transform)
        case "frame": return .some(frame)
        case "backgroundColor": return .some(backgroundColor)
        case "cornerRadius": return .some(cornerRadius)
        case "borderWidth": return .some(borderWidth)
        case "borderColor": return .some(borderColor)
        case "opacity": return .some(opacity)
        case "hidden", "isHidden": return .some(isHidden)
        case "masksToBounds": return .some(masksToBounds)
        case "shadowColor": return .some(shadowColor)
        case "shadowOpacity": return .some(shadowOpacity)
        case "shadowOffset": return .some(shadowOffset)
        case "shadowRadius": return .some(shadowRadius)
        case "contents": return .some(contents)
        case "contentsScale": return .some(contentsScale)
        case "contentsRect": return .some(contentsRect)
        case "contentsCenter": return .some(contentsCenter)
        case "shouldRasterize": return .some(shouldRasterize)
        case "rasterizationScale": return .some(rasterizationScale)
        case "name": return .some(name)
        default: return nil
        }
    }

    /// Sets a layer property by its key; false when the layer has no such property.
    func setLayerProperty(_ value: Any?, forKey key: String) -> Bool {
        switch key {
        case "bounds": if let v = Self.rect(value) { bounds = v }
        case "position": if let v = Self.point(value) { position = v }
        case "anchorPoint": if let v = Self.point(value) { anchorPoint = v }
        case "zPosition": if let v = Self.number(value) { zPosition = v }
        case "transform": if let v = value as? CATransform3D { transform = v }
        case "frame": if let v = Self.rect(value) { frame = v }
        case "backgroundColor": if let v = Self.color(value) { backgroundColor = v }
        case "cornerRadius": if let v = Self.number(value) { cornerRadius = v }
        case "borderWidth": if let v = Self.number(value) { borderWidth = v }
        case "borderColor": if let v = Self.color(value) { borderColor = v }
        case "opacity": if let v = Self.number(value) { opacity = Float(v) }
        case "hidden", "isHidden": if let v = Self.flag(value) { isHidden = v }
        case "masksToBounds": if let v = Self.flag(value) { masksToBounds = v }
        case "shadowColor": if let v = Self.color(value) { shadowColor = v }
        case "shadowOpacity": if let v = Self.number(value) { shadowOpacity = Float(v) }
        case "shadowOffset": if let v = Self.size(value) { shadowOffset = v }
        case "shadowRadius": if let v = Self.number(value) { shadowRadius = v }
        case "contents": contents = value
        case "contentsScale": if let v = Self.number(value) { contentsScale = v }
        case "contentsRect": if let v = Self.rect(value) { contentsRect = v }
        case "contentsCenter": if let v = Self.rect(value) { contentsCenter = v }
        case "shouldRasterize": if let v = Self.flag(value) { shouldRasterize = v }
        case "rasterizationScale": if let v = Self.number(value) { rasterizationScale = v }
        case "name": if value == nil || value is String { name = value as? String }
        default: return false
        }
        return true
    }

    private static func number(_ value: Any?) -> CGFloat? {
        switch value {
        #if !os(WASI) || canImport(ObjectiveC)
        case let v as CGFloat: return v   // its own type but on the stock wasm SDK (decision 0027)
        #endif
        case let v as Double: return CGFloat(v)
        case let v as Float: return CGFloat(v)
        case let v as Int: return CGFloat(v)
        case let v as NSNumber: return CGFloat(v.doubleValue)
        default: return nil
        }
    }

    private static func flag(_ value: Any?) -> Bool? {
        switch value {
        case let v as Bool: return v
        case let v as NSNumber: return v.boolValue
        default: return nil
        }
    }

    /// A color value: `.some(nil)` for nil, `.some(color)` for a `CGColor`, nil for anything else.
    private static func color(_ value: Any?) -> CGColor?? {
        guard let value else { return .some(nil) }
        #if os(WASI)
        return (value as? CGColor).map { .some($0) }
        #else
        // Off wasm `CGColor` is a Core Foundation type, which `as?` can't test: compare type IDs.
        let object = value as AnyObject
        guard CFGetTypeID(object) == CGColor.typeID else { return nil }
        return .some(unsafeDowncast(object, to: CGColor.self))
        #endif
    }

    private static func rect(_ value: Any?) -> CGRect? { (value as? CGRect) ?? (value as? NSValue)?.cgRectValue }
    private static func point(_ value: Any?) -> CGPoint? { (value as? CGPoint) ?? (value as? NSValue)?.cgPointValue }
    private static func size(_ value: Any?) -> CGSize? { (value as? CGSize) ?? (value as? NSValue)?.cgSizeValue }
    #endif

    /// A copy of a layer's properties (`init(layer:)` in CoreAnimation), as Core Animation makes
    /// for a presentation layer: every property of the layer and of its class, without its place
    /// in the tree (superlayer, sublayers, mask) or its delegate.
    public init(layer: Any) {
        super.init()
        guard let other = layer as? CALayer else { return }
        // Copying starts nothing either (an emitter's cells don't start it emitting).
        isPresentationLayer = true
        copyingQuietly { copyLayerState(from: other) }
        isPresentationLayer = false
    }

    /// Whether this layer is a copy `presentation()` made (or one being copied), which shows
    /// values and starts nothing.
    var isPresentationLayer = false
    /// The layer a presentation copy was made from, which `model()` answers.
    weak var presentationSource: CALayer?

    /// Copies `other`'s properties into this layer; each layer class adds its own.
    func copyLayerState(from other: CALayer) {
        bounds = other.bounds; position = other.position; anchorPoint = other.anchorPoint; zPosition = other.zPosition
        transform = other.transform; sublayerTransform = other.sublayerTransform; isDoubleSided = other.isDoubleSided
        speed = other.speed; timeOffset = other.timeOffset; beginTime = other.beginTime; duration = other.duration
        repeatCount = other.repeatCount; repeatDuration = other.repeatDuration; autoreverses = other.autoreverses; fillMode = other.fillMode
        backgroundColor = other.backgroundColor; cornerRadius = other.cornerRadius; maskedCorners = other.maskedCorners
        cornerCurve = other.cornerCurve; borderWidth = other.borderWidth; borderColor = other.borderColor
        opacity = other.opacity; isHidden = other.isHidden; masksToBounds = other.masksToBounds
        shadowColor = other.shadowColor; shadowOpacity = other.shadowOpacity; shadowOffset = other.shadowOffset
        shadowRadius = other.shadowRadius; _shadowPath = other._shadowPath
        contents = other.contents; contentsScale = other.contentsScale; contentsGravity = other.contentsGravity
        contentsRect = other.contentsRect; contentsCenter = other.contentsCenter; contentsFormat = other.contentsFormat
        minificationFilter = other.minificationFilter; magnificationFilter = other.magnificationFilter
        minificationFilterBias = other.minificationFilterBias; allowsEdgeAntialiasing = other.allowsEdgeAntialiasing
        edgeAntialiasingMask = other.edgeAntialiasingMask; allowsGroupOpacity = other.allowsGroupOpacity
        drawsAsynchronously = other.drawsAsynchronously; needsDisplayOnBoundsChange = other.needsDisplayOnBoundsChange
        shouldRasterize = other.shouldRasterize; rasterizationScale = other.rasterizationScale; isOpaque = other.isOpaque
        name = other.name; actions = other.actions; style = other.style
    }

    /// Runs `body` with animation recording and actions off, so copying properties animates
    /// nothing.
    func copyingQuietly(_ body: () -> Void) {
        let previous = UIViewAnimationContext.disabled
        UIViewAnimationContext.disabled = true
        defer { UIViewAnimationContext.disabled = previous }
        body()
    }

    /// A copy of the layer as it shows now, its running animations' values in place of the
    /// model's, as Core Animation's presentation layer is; nil before the layer has been drawn
    /// (committed), as on iOS. The copy is a snapshot: it holds no sublayers and does not move.
    public func presentation() -> Self? {
        guard isCommitted else { return nil }
        let copy = type(of: self).init()
        copy.isPresentationLayer = true
        copy.presentationSource = self
        copyingQuietly {
            copy.copyLayerState(from: self)
            guard !animatingGroups.isEmpty else { return }
            for property in AnimatableProperty.allCases where property != .transitionProgress {
                copy.apply(property, presented(property, model: modelValue(property)))
            }
        }
        return copy
    }

    /// The model layer: the layer itself, or for a presentation copy the layer it was made from.
    public func model() -> Self {
        (presentationSource as? Self) ?? self
    }

    open func addSublayer(_ layer: CALayer) {
        insertSublayer(layer, at: UInt32(clamping: storedSublayers?.count ?? 0))
    }

    open func insertSublayer(_ layer: CALayer, at index: UInt32) {
        // Moving a layer within its own superlayer keeps it in the tree: no order actions.
        let moving = layer.superlayer === self
        if moving { layer.detach() } else { layer.removeFromSuperlayer() }
        layer.superlayer = self
        var list = storedSublayers ?? []
        list.insert(layer, at: min(Int(index), list.count))
        storedSublayers = list
        setNeedsDisplay()
        sublayersDidChange()
        if !moving { layer.orderedIn() }
    }

    open func insertSublayer(_ layer: CALayer, below sibling: CALayer?) {
        guard let sibling, let index = storedSublayers?.firstIndex(where: { $0 === sibling }) else { return addSublayer(layer) }
        insertSublayer(layer, at: UInt32(index))
    }

    open func insertSublayer(_ layer: CALayer, above sibling: CALayer?) {
        guard let sibling, let index = storedSublayers?.firstIndex(where: { $0 === sibling }) else { return addSublayer(layer) }
        insertSublayer(layer, at: UInt32(index + 1))
    }

    /// Puts `newLayer` where `oldLayer` is among the sublayers and takes `oldLayer` out; does
    /// nothing when `oldLayer` isn't a sublayer of this layer.
    open func replaceSublayer(_ oldLayer: CALayer, with newLayer: CALayer) {
        guard oldLayer !== newLayer, let index = storedSublayers?.firstIndex(where: { $0 === oldLayer }) else { return }
        oldLayer.removeFromSuperlayer()
        insertSublayer(newLayer, at: UInt32(min(index, storedSublayers?.count ?? 0)))
        newLayer.replacedIn()
    }

    open func removeFromSuperlayer() {
        guard superlayer != nil else { return }
        orderedOut()
        detach()
    }

    /// Takes the layer out of its superlayer's list without running any action.
    private func detach() {
        guard let superlayer else { return }
        superlayer.storedSublayers?.removeAll { $0 === self }
        if superlayer.storedSublayers?.isEmpty == true { superlayer.storedSublayers = nil }
        superlayer.setNeedsDisplay()
        superlayer.sublayersDidChange()
        self.superlayer = nil
    }

    private func setSublayers(_ list: [CALayer]?) {
        let old = storedSublayers ?? []
        let new = list ?? []
        for layer in old where !new.contains(where: { $0 === layer }) {
            layer.orderedOut()
            layer.superlayer = nil
        }
        storedSublayers = nil
        for layer in new {
            let stays = old.contains { $0 === layer }
            if !stays { layer.removeFromSuperlayer() }
            layer.superlayer = self
            storedSublayers = (storedSublayers ?? []) + [layer]
            if !stays { layer.orderedIn() }
        }
        setNeedsDisplay()
        sublayersDidChange()
        runEventAction("sublayers")
    }

    /// A standalone layer lays its sublayers out again when they change.
    private func sublayersDidChange() { if view == nil { needsLayoutCall = true } }

    /// Moves `layer` in the sublayer order (views reorder their subviews through it).
    func move(_ layer: CALayer, to index: Int) {
        guard var list = storedSublayers, let current = list.firstIndex(where: { $0 === layer }) else { return }
        list.remove(at: current)
        list.insert(layer, at: min(index, list.count))
        storedSublayers = list
        setNeedsDisplay()
    }

    // MARK: Invalidation

    /// Marks the layer's content as needing to be drawn again (the next frame repaints the tree).
    open func setNeedsDisplay() {
        needsDisplayCall = true
        keepsDrawnContent = false
        dirtyRect = nil
        wholeNeedsDisplay = true
        UIKitScene.shared.setNeedsFrame()
    }

    /// Marks only `rect` (in the layer's coordinates) as needing to be drawn again: `draw(in:)`
    /// gets a context clipped to it, and what was drawn elsewhere stays, as Core Animation keeps
    /// the rest of the backing store. A whole-layer request before the next paint wins.
    open func setNeedsDisplay(_ rect: CGRect) {
        let needed = wholeNeedsDisplay && needsDisplayCall
        needsDisplayCall = true
        keepsDrawnContent = false
        if !needed {
            dirtyRect = dirtyRect.map { $0.union(rect) } ?? rect
            wholeNeedsDisplay = false
        }
        UIKitScene.shared.setNeedsFrame()
    }
    /// The part to draw again before the next paint, when only a part was asked for.
    var dirtyRect: CGRect?
    /// Whether the next display draws the whole layer.
    var wholeNeedsDisplay = true

    open func setNeedsLayout() {
        if let view { view.setNeedsLayout() } else { needsLayoutCall = true }
        UIKitScene.shared.setNeedsFrame()
    }

    /// Whether the layer will lay out its sublayers before the next paint.
    open func needsLayout() -> Bool { view?.needsLayout ?? needsLayoutCall }

    /// Lays the sublayers out now if they need it: a view's layer through its view, a
    /// standalone layer by `layoutSublayers()` (each paint calls it first).
    open func layoutIfNeeded() {
        if let view { view.layoutIfNeeded(); return }
        guard needsLayoutCall else { return }
        needsLayoutCall = false
        layoutSublayers()
    }

    /// Lays out the sublayers: the default asks the delegate (a view lays its subviews out on
    /// its own, so a view's layer asks nothing).
    open func layoutSublayers() {
        guard view == nil else { return }
        assignedDelegate?.layoutSublayers(of: self)
    }

    /// Updates the contents: a view's layer asks its view (`display(_:)`), any other layer its
    /// delegate, as Core Animation asks the layer's delegate; then the layer draws
    /// (`draw(in:)`). Called before the paint after `setNeedsDisplay`.
    open func display() {
        if let view {
            view.display(self)
        } else if let delegate = assignedDelegate {
            // A delegate that implements `display(_:)` updates the layer itself, and the
            // drawing callbacks don't run, as in Core Animation; the default declines.
            let previous = Self.delegateDisplayDeclined
            Self.delegateDisplayDeclined = false
            defer { Self.delegateDisplayDeclined = previous }
            delegate.display(self)
            guard Self.delegateDisplayDeclined else { return }
        }
        drawContent()
    }

    /// Set by a delegate's `display(_:)` that the delegate doesn't implement (the protocol's
    /// default, or UIView's), so the layer goes on to draw.
    static var delegateDisplayDeclined = false

    /// Draws the layer's content into the context: the default asks the delegate
    /// (`draw(_:in:)`). A subclass overrides it to draw; the context's origin is the bounds'
    /// top left, and UIKit drawing (`UIBezierPath`, `UIColor.setFill`) takes it once pushed with
    /// `UIGraphicsPushContext`, as on iOS.
    open func draw(in ctx: UIGraphicsRecordingContext) {
        guard view == nil else { return }
        assignedDelegate?.draw(self, in: ctx)
    }

    /// Records `draw(in:)` as the layer's drawn content, at its bounds' size now (a tiled
    /// layer records it tile by tile).
    func drawContent() {
        let dirty = dirtyRect
        dirtyRect = nil
        wholeNeedsDisplay = true
        // The context is the layer's backing store: its bounds' size, so its clip box is the bounds.
        let recorder = UIGraphicsRecordingContext(origin: .zero, scale: contentsScale, canvasSize: bounds.size)
        if view == nil { assignedDelegate?.layerWillDraw(self) }
        // Only part asked for, and a drawing of this size to keep: the part is drawn again
        // under a clip to it, and the earlier drawing shows everywhere else.
        if let dirty, let earlier = drawnContent, earlier.size == bounds.size {
            let part = dirty.offsetBy(dx: -bounds.minX, dy: -bounds.minY)
            recorder.clip(to: part)
            draw(in: recorder)
            recorder.finish()
            var outside = Path(CGRect(x: -1e6, y: -1e6, width: 2e6, height: 2e6))
            outside.addRect(part)
            let commands: [DisplayCommand] = [.save, .clipPath(outside, eoFill: true)] + earlier.commands + [.restore]
                + [.save] + recorder.commands + [.restore]
            drawnContent = (commands: commands, size: bounds.size)
            return
        }
        draw(in: recorder)
        recorder.finish()
        drawnContent = recorder.commands.isEmpty ? nil : (commands: recorder.commands, size: bounds.size)
    }
    open func displayIfNeeded() {
        guard needsDisplayCall else { return }
        needsDisplayCall = false
        if keepsDrawnContent {
            // Only the size changed: the drawing is kept and stretched (no display call).
            keepsDrawnContent = false
            return
        }
        display()
        needsDisplayCall = false   // what `display` set does not ask again
    }
    open func needsDisplay() -> Bool { needsDisplayCall }

    /// Whether a change to the property named `key` draws the layer again: none by default; a
    /// subclass answers true for the keys its `draw(in:)` reads, so setting them by
    /// `setValue(_:forKey:)` marks the layer for display.
    open class func needsDisplay(forKey key: String) -> Bool { false }

    /// The size the layer would like in its superlayer: its bounds' size through its
    /// transform's affine part, as Core Animation's default answers without a layout manager.
    open func preferredFrameSize() -> CGSize {
        let box = CGRect(origin: .zero, size: bounds.size).applying(CATransform3DGetAffineTransform(transform))
        return CGSize(width: box.width, height: box.height)
    }

    // MARK: Geometry queries

    /// Converts a point from `layer`'s coordinate space (nil: the root) to this layer's.
    open func convert(_ point: CGPoint, from layer: CALayer?) -> CGPoint {
        let absolute = layer.map { $0.convertToRoot(point) } ?? point
        return convertFromRoot(absolute)
    }

    open func convert(_ point: CGPoint, to layer: CALayer?) -> CGPoint {
        let absolute = convertToRoot(point)
        return layer.map { $0.convertFromRoot(absolute) } ?? absolute
    }

    /// A rect through a rotation or skew comes back as its bounding box, as Core Animation's does.
    open func convert(_ rect: CGRect, from layer: CALayer?) -> CGRect {
        if projectsToRoot || layer?.projectsToRoot == true { return projectedBox(rect) { self.convert($0, from: layer) } }
        let toRoot = layer?.transformToRoot ?? .identity
        return rect.applying(toRoot.concatenating(transformToRoot.inverted()))
    }

    open func convert(_ rect: CGRect, to layer: CALayer?) -> CGRect {
        if projectsToRoot || layer?.projectsToRoot == true { return projectedBox(rect) { self.convert($0, to: layer) } }
        let fromRoot = layer?.transformToRoot.inverted() ?? .identity
        return rect.applying(transformToRoot.concatenating(fromRoot))
    }

    /// The transform from this layer's coordinates to its superlayer's.
    var transformToSuperlayer: CGAffineTransform {
        let origin = CGPoint(x: position.x - bounds.width * anchorPoint.x - bounds.minX, y: position.y - bounds.height * anchorPoint.y - bounds.minY)
        let translate = CGAffineTransform(translationX: origin.x, y: origin.y)
        return transform.isIdentity ? translate : translate.concatenating(transformAboutAnchor)
    }

    /// The transform from this layer's coordinates to the root layer's.
    var transformToRoot: CGAffineTransform {
        var t = transformToSuperlayer
        var ancestor = superlayer
        while let layer = ancestor {
            t = t.concatenating(layer.transformToSuperlayer)
            ancestor = layer.superlayer
        }
        return t
    }

    /// The transform to the superlayer as the layer shows now: its presented position, bounds
    /// and transform (a property animator's views are hit-tested where they show).
    var presentedTransformToSuperlayer: CGAffineTransform {
        let shownPosition = presented(.position, model: .point(position)).point
        let shownBounds = presented(.bounds, model: .rect(bounds)).rect
        let shownTransform = presented(.transform, model: modelValue(.transform)).transform
        let origin = CGPoint(x: shownPosition.x - shownBounds.width * anchorPoint.x - shownBounds.minX,
                             y: shownPosition.y - shownBounds.height * anchorPoint.y - shownBounds.minY)
        let translate = CGAffineTransform(translationX: origin.x, y: origin.y)
        guard !shownTransform.isIdentity else { return translate }
        return translate.concatenating(CGAffineTransform(translationX: -shownPosition.x, y: -shownPosition.y)
            .concatenating(shownTransform)
            .concatenating(CGAffineTransform(translationX: shownPosition.x, y: shownPosition.y)))
    }

    func convertToRoot(_ point: CGPoint) -> CGPoint {
        guard projectsToRoot else { return point.applying(transformToRoot) }
        return projectToRoot(point) ?? unreachablePoint
    }
    func convertFromRoot(_ point: CGPoint) -> CGPoint {
        guard projectsToRoot else { return point.applying(transformToRoot.inverted()) }
        return unprojectFromRoot(point) ?? unreachablePoint
    }

    open func contains(_ point: CGPoint) -> Bool { bounds.contains(point) }

    /// The deepest sublayer (or this layer) containing `point`, given in the superlayer's space.
    open func hitTest(_ point: CGPoint) -> CALayer? {
        let local: CGPoint
        if projectsToSuperlayer {
            guard !isProjectedAway, let unprojected = unprojectFromSuperlayer(point) else { return nil }
            local = unprojected
        } else {
            local = point.applying(transformToSuperlayer.inverted())
        }
        return hitTest(local: local)
    }

    /// The deepest sublayer (or this layer) containing `local`, given in this layer's own space.
    func hitTest(local: CGPoint) -> CALayer? {
        guard !isHidden, opacity > 0, bounds.contains(local) || !masksToBounds else { return nil }
        for layer in (sublayers ?? []).reversed() {
            if let hit = layer.hitTest(local) { return hit }
        }
        return bounds.contains(local) ? self : nil
    }
}

/// A layer that draws a path.
@preconcurrency @MainActor
open class CAShapeLayer: CALayer {
    /// The path in the layer's coordinates, a CoreGraphics path as on iOS (`UIBezierPath.cgPath`,
    /// `CGMutablePath`).
    open var path: CGPath? {
        get { _path?.cgPath }
        set { _path = newValue.map { Path($0) } }
    }
    /// The path as the substrate's `Path`, which painting and animation read.
    var _path: Path? {
        didSet {
            if _path != oldValue { UIViewAnimationContext.record(self, .path, from: .path(oldValue), to: .path(_path)) }
            setNeedsDisplay()
        }
    }
    open var fillColor: CGColor? = CGColor(red: 0, green: 0, blue: 0, alpha: 1) {
        didSet { recordColor(.fillColor, oldValue, fillColor); setNeedsDisplay() }
    }
    open var strokeColor: CGColor? {
        didSet { recordColor(.strokeColor, oldValue, strokeColor); setNeedsDisplay() }
    }
    open var lineWidth: CGFloat = 1 {
        didSet { recordScalar(.lineWidth, oldValue, lineWidth); setNeedsDisplay() }
    }
    /// Core Animation's own names for the cap and join (`CAShapeLayerLineCap.round`), as on iOS.
    open var lineCap: CAShapeLayerLineCap = .butt { didSet { setNeedsDisplay() } }
    open var lineJoin: CAShapeLayerLineJoin = .miter { didSet { setNeedsDisplay() } }
    /// The dash lengths as numbers, as on iOS (`[4, 2]` or `[NSNumber(value: 4)]`).
    open var lineDashPattern: [NSNumber]? {
        didSet {
            let old = (oldValue ?? []).map(\.doubleValue), new = (lineDashPattern ?? []).map(\.doubleValue)
            if old != new || (oldValue == nil) != (lineDashPattern == nil) {
                UIViewAnimationContext.record(self, .lineDashPattern, from: .numbers(old), to: .numbers(new))
            }
            setNeedsDisplay()
        }
    }
    open var lineDashPhase: CGFloat = 0 {
        didSet { recordScalar(.lineDashPhase, oldValue, lineDashPhase); setNeedsDisplay() }
    }
    open var miterLimit: CGFloat = 10 {
        didSet { recordScalar(.miterLimit, oldValue, miterLimit); setNeedsDisplay() }
    }
    open var strokeStart: CGFloat = 0 {
        didSet { recordScalar(.strokeStart, oldValue, strokeStart); setNeedsDisplay() }
    }
    open var strokeEnd: CGFloat = 1 {
        didSet { recordScalar(.strokeEnd, oldValue, strokeEnd); setNeedsDisplay() }
    }
    open var fillRule: CAShapeLayerFillRule = .nonZero { didSet { setNeedsDisplay() } }

    public required init() { super.init() }
    public override init(layer: Any) { super.init(layer: layer) }

    override func copyLayerState(from other: CALayer) {
        super.copyLayerState(from: other)
        guard let other = other as? CAShapeLayer else { return }
        _path = other._path; fillColor = other.fillColor; strokeColor = other.strokeColor; lineWidth = other.lineWidth
        lineCap = other.lineCap; lineJoin = other.lineJoin; lineDashPattern = other.lineDashPattern
        lineDashPhase = other.lineDashPhase; miterLimit = other.miterLimit
        strokeStart = other.strokeStart; strokeEnd = other.strokeEnd; fillRule = other.fillRule
    }

    /// A change joins the open animation block, or animates implicitly under the current
    /// transaction as a standalone layer's does (Core Animation's default actions for these keys).
    private func recordScalar(_ property: AnimatableProperty, _ old: CGFloat, _ new: CGFloat) {
        if old != new { UIViewAnimationContext.record(self, property, from: .scalar(Double(old)), to: .scalar(Double(new))) }
    }

    private func recordColor(_ property: AnimatableProperty, _ old: CGColor?, _ new: CGColor?) {
        let from = old.flatMap { RGBA(cgColor: $0) }, to = new.flatMap { RGBA(cgColor: $0) }
        if from != to { UIViewAnimationContext.record(self, property, from: .color(from), to: .color(to)) }
    }
}

public struct CAShapeLayerLineCap: Hashable, Sendable, RawRepresentable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let butt = CAShapeLayerLineCap(rawValue: "butt")
    public static let round = CAShapeLayerLineCap(rawValue: "round")
    public static let square = CAShapeLayerLineCap(rawValue: "square")
    /// The stroke's cap; a name Core Animation doesn't know draws as `butt`, as there.
    var cgLineCap: CGLineCap { self == .round ? .round : self == .square ? .square : .butt }
}

public struct CAShapeLayerLineJoin: Hashable, Sendable, RawRepresentable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let miter = CAShapeLayerLineJoin(rawValue: "miter")
    public static let round = CAShapeLayerLineJoin(rawValue: "round")
    public static let bevel = CAShapeLayerLineJoin(rawValue: "bevel")
    /// The stroke's join; a name Core Animation doesn't know draws as `miter`, as there.
    var cgLineJoin: CGLineJoin { self == .round ? .round : self == .bevel ? .bevel : .miter }
}

public struct CAShapeLayerFillRule: Hashable, Sendable, RawRepresentable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let nonZero = CAShapeLayerFillRule(rawValue: "non-zero")
    public static let evenOdd = CAShapeLayerFillRule(rawValue: "even-odd")
}

// MARK: - Gradient and text layers (uikit/layer/content)

public struct CAGradientLayerType: Hashable, Sendable, RawRepresentable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let axial = CAGradientLayerType(rawValue: "axial")
    public static let radial = CAGradientLayerType(rawValue: "radial")
    public static let conic = CAGradientLayerType(rawValue: "conic")
}

/// A layer that draws a colour gradient over its bounds: axial between `startPoint` and
/// `endPoint` (unit coordinates), radial as the ellipse centred on the start whose radii reach
/// the end point, conic around the start beginning in the end point's direction.
@preconcurrency @MainActor
open class CAGradientLayer: CALayer {
    /// The colours, their locations and the start and end points animate, explicitly and
    /// implicitly (a shimmer moves its locations); lists of different lengths jump.
    open var colors: [CGColor]? {
        didSet {
            let from = (oldValue ?? []).compactMap { RGBA(cgColor: $0) }, to = (colors ?? []).compactMap { RGBA(cgColor: $0) }
            if from != to { UIViewAnimationContext.record(self, .colors, from: .colors(from), to: .colors(to)) }
            setNeedsDisplay()
        }
    }
    /// The stops' positions (0…1), as doubles: a literal array works on both platforms.
    open var locations: [Double]? {
        didSet {
            if locations != oldValue {
                // An unset list stands for the evenly spread locations it draws with.
                let even = Self.evenLocations(count: colors?.count ?? 0)
                UIViewAnimationContext.record(self, .locations, from: .numbers(oldValue ?? even), to: .numbers(locations ?? even))
            }
            setNeedsDisplay()
        }
    }
    open var startPoint = CGPoint(x: 0.5, y: 0) {
        didSet {
            if startPoint != oldValue { UIViewAnimationContext.record(self, .startPoint, from: .point(oldValue), to: .point(startPoint)) }
            setNeedsDisplay()
        }
    }
    open var endPoint = CGPoint(x: 0.5, y: 1) {
        didSet {
            if endPoint != oldValue { UIViewAnimationContext.record(self, .endPoint, from: .point(oldValue), to: .point(endPoint)) }
            setNeedsDisplay()
        }
    }

    static func evenLocations(count: Int) -> [Double] {
        (0..<count).map { count > 1 ? Double($0) / Double(count - 1) : 0 }
    }
    open var type: CAGradientLayerType = .axial { didSet { setNeedsDisplay() } }

    public required init() { super.init() }
    public override init(layer: Any) { super.init(layer: layer) }

    override func copyLayerState(from other: CALayer) {
        super.copyLayerState(from: other)
        guard let other = other as? CAGradientLayer else { return }
        colors = other.colors; locations = other.locations; startPoint = other.startPoint; endPoint = other.endPoint; type = other.type
    }

    /// The stops: the colours at their locations, evenly spread without any.
    var stops: [DisplayGradient.Stop] {
        Self.stops(colors: (self.colors ?? []).compactMap { RGBA(cgColor: $0) }, locations: locations)
    }

    static func stops(colors: [RGBA], locations: [Double]?) -> [DisplayGradient.Stop] {
        guard !colors.isEmpty else { return [] }
        return colors.enumerated().map { index, color in
            let location = locations?.indices.contains(index) == true ? locations![index] : (colors.count > 1 ? Double(index) / Double(colors.count - 1) : 0)
            return DisplayGradient.Stop(location: location, color: color)
        }
    }

    func paintGradient(into list: inout DisplayList, context: PaintContext) {
        // The colours, locations and points as they show now (a running animation's).
        let animating = !animatingGroups.isEmpty
        let modelColors = (self.colors ?? []).compactMap { RGBA(cgColor: $0) }
        let colors = animating ? presented(.colors, model: .colors(modelColors)).colors : modelColors
        let modelLocations = self.locations ?? Self.evenLocations(count: modelColors.count)
        let locations = animating ? presented(.locations, model: .numbers(modelLocations)).numbers : self.locations
        let startPoint = animating ? presented(.startPoint, model: .point(self.startPoint)).point : self.startPoint
        let endPoint = animating ? presented(.endPoint, model: .point(self.endPoint)).point : self.endPoint
        let stops = Self.stops(colors: colors, locations: locations)
        guard !stops.isEmpty else { return }
        let rect = context.absoluteRect(CGRect(origin: .zero, size: bounds.size))
        let start = CGPoint(x: rect.minX + startPoint.x * rect.width, y: rect.minY + startPoint.y * rect.height)
        let end = CGPoint(x: rect.minX + endPoint.x * rect.width, y: rect.minY + endPoint.y * rect.height)
        switch type {
        case .radial:
            // An ellipse with the end point's offsets as radii: a circle drawn under a scale.
            let rx = max(0.5, abs(end.x - start.x)), ry = max(0.5, abs(end.y - start.y))
            let scaleY = ry / rx
            list.append(.save)
            list.append(.concat(CGAffineTransform(translationX: 0, y: start.y).scaledBy(x: 1, y: scaleY).translatedBy(x: 0, y: -start.y)))
            let region = Path(CGRect(x: rect.minX, y: start.y + (rect.minY - start.y) / scaleY, width: rect.width, height: rect.height / scaleY))
            list.append(.fillGradient(region, DisplayGradient(kind: .radial(center: start, startRadius: 0, endRadius: rx), stops: stops)))
            list.append(.restore)
        case .conic:
            let angle = Double(_atan2(end.y - start.y, end.x - start.x))
            list.append(.fillGradient(Path(rect), DisplayGradient(kind: .angular(center: start, startAngle: angle), stops: stops)))
        default:
            list.append(.fillGradient(Path(rect), DisplayGradient(kind: .linear(start: start, end: end), stops: stops)))
        }
    }
}

public struct CATextLayerAlignmentMode: Hashable, Sendable, RawRepresentable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let natural = CATextLayerAlignmentMode(rawValue: "natural")
    public static let left = CATextLayerAlignmentMode(rawValue: "left")
    public static let right = CATextLayerAlignmentMode(rawValue: "right")
    public static let center = CATextLayerAlignmentMode(rawValue: "center")
    public static let justified = CATextLayerAlignmentMode(rawValue: "justified")
}

public struct CATextLayerTruncationMode: Hashable, Sendable, RawRepresentable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let none = CATextLayerTruncationMode(rawValue: "none")
    public static let start = CATextLayerTruncationMode(rawValue: "start")
    public static let end = CATextLayerTruncationMode(rawValue: "end")
    public static let middle = CATextLayerTruncationMode(rawValue: "middle")
}

/// A layer that draws a string from its top edge in Helvetica (Core Animation's default
/// font), wrapped when asked, aligned by `alignmentMode`.
@preconcurrency @MainActor
open class CATextLayer: CALayer {
    open var string: Any? { didSet { setNeedsDisplay() } }
    /// A `UIFont` or a font name; nil draws Helvetica at `fontSize`.
    open var font: Any? { didSet { setNeedsDisplay() } }
    open var fontSize: CGFloat = 36 { didSet { setNeedsDisplay() } }
    open var foregroundColor: CGColor? = CGColor(red: 0, green: 0, blue: 0, alpha: 1) { didSet { setNeedsDisplay() } }
    open var isWrapped = false { didSet { setNeedsDisplay() } }
    open var alignmentMode: CATextLayerAlignmentMode = .natural { didSet { setNeedsDisplay() } }
    open var truncationMode: CATextLayerTruncationMode = .none { didSet { setNeedsDisplay() } }
    open var allowsFontSubpixelQuantization = false

    public required init() { super.init() }
    public override init(layer: Any) { super.init(layer: layer) }

    override func copyLayerState(from other: CALayer) {
        super.copyLayerState(from: other)
        guard let other = other as? CATextLayer else { return }
        string = other.string; font = other.font; fontSize = other.fontSize; foregroundColor = other.foregroundColor
        isWrapped = other.isWrapped; alignmentMode = other.alignmentMode; truncationMode = other.truncationMode
        allowsFontSubpixelQuantization = other.allowsFontSubpixelQuantization
    }

    var text: String {
        if let string = string as? String { return string }
        if let attributed = string as? NSAttributedString { return attributed.string }
        return string.map { "\($0)" } ?? ""
    }

    var resolvedFont: UIFont {
        if let font = font as? UIFont { return font.withSize(fontSize) }
        if let name = font as? String, let named = UIFont(name: name, size: fontSize) { return named }
        return UIFont(name: "Helvetica", size: fontSize) ?? .systemFont(ofSize: fontSize)
    }

    /// A piece of the string in one font and colour (nil: the layer's foreground colour),
    /// underlined or struck through where its attributes ask (`.underlineStyle` or
    /// `.strikethroughStyle` other than 0), in `.underlineColor` / `.strikethroughColor` or the
    /// text's colour.
    struct TextRun {
        var text: String
        var font: UIFont
        var color: RGBA?
        var underline: Decoration? = nil
        var strikethrough: Decoration? = nil

        /// A line under or through the run: its own colour, or nil for the text's.
        struct Decoration: Equatable { var color: RGBA? }
    }

    /// The string's runs: an attributed string's fonts and foreground colours (a `UIFont` and a
    /// `UIColor` or `CGColor`), else one run in the layer's font.
    var textRuns: [TextRun] {
        let font = resolvedFont
        guard let attributed = string as? NSAttributedString, attributed.length > 0 else {
            let text = self.text
            return text.isEmpty ? [] : [TextRun(text: text, font: font, color: nil)]
        }
        var result: [TextRun] = []
        let utf16 = Array(attributed.string.utf16)
        attributed.enumerateAttributes(in: NSRange(location: 0, length: attributed.length), options: []) { attributes, range, _ in
            let piece = String(decoding: utf16[range.location..<min(utf16.count, range.location + range.length)], as: UTF16.self)
            let color = attributes[.foregroundColor].flatMap { LayerKeyPath.color($0) }
            let underline = TextAttributeValue.isOn(attributes[.underlineStyle])
                ? TextRun.Decoration(color: attributes[.underlineColor].flatMap { LayerKeyPath.color($0) }) : nil
            let strikethrough = TextAttributeValue.isOn(attributes[.strikethroughStyle])
                ? TextRun.Decoration(color: attributes[.strikethroughColor].flatMap { LayerKeyPath.color($0) }) : nil
            result.append(TextRun(text: piece, font: attributes[.font] as? UIFont ?? font, color: color,
                                  underline: underline, strikethrough: strikethrough))
        }
        return result
    }

    func paintText(into list: inout DisplayList, context: PaintContext) {
        let runs = textRuns
        let layerColor = foregroundColor.flatMap { RGBA(cgColor: $0) }
        guard !runs.isEmpty, layerColor != nil || runs.contains(where: { $0.color != nil }) else { return }
        let rect = context.absoluteRect(CGRect(origin: .zero, size: bounds.size))
        let truncation: TextTruncationMode = truncationMode == .start ? .head : truncationMode == .middle ? .middle : .tail
        // An attributed string's agreed `.kern` spaces every character.
        let kern = (string as? NSAttributedString)?.agreedKern ?? 0
        let options = TextLayoutOptions(lineLimit: isWrapped ? nil : 1, truncationMode: truncation, kerning: kern)
        let layout = UIKitScene.shared.textEngine.layout(runs.map { StyledRun($0.text, font: $0.font.resolved) }, options: options, width: isWrapped ? bounds.width : nil)
        // Mixed runs share the tallest font's line: its ascender and its height.
        let tallest = runs.map(\.font).max { $0.lineHeight < $1.lineHeight } ?? resolvedFont
        var y = rect.minY + tallest.ascender
        for line in layout.lines {
            let width = line.inkWidth
            let x: CGFloat
            switch alignmentMode {
            case .center: x = rect.midX - width / 2
            case .right: x = rect.maxX - width
            default: x = rect.minX
            }
            for fragment in line.fragments {
                let run = runs.indices.contains(fragment.run) ? runs[fragment.run] : runs[0]
                guard let color = run.color ?? layerColor else { continue }
                list.append(.drawText(fragment.text, DisplayFont(run.font.resolved, letterSpacing: kern), origin: CGPoint(x: x + fragment.x, y: y), color))
                // The lines string drawing draws (Drawing/StringDrawing.swift).
                if let underline = run.underline {
                    let line = TextDecorationGeometry.underline(for: run.font.resolved, baseline: y)
                    list.append(.fillRect(CGRect(x: x + fragment.x, y: line.top, width: fragment.width, height: line.height), underline.color ?? color))
                }
                if let strikethrough = run.strikethrough {
                    let line = TextDecorationGeometry.strikethrough(for: run.font.resolved, baseline: y)
                    list.append(.fillRect(CGRect(x: x + fragment.x, y: line.top, width: fragment.width, height: line.height), strikethrough.color ?? color))
                }
            }
            y += tallest.lineHeight
        }
    }
}

/// Where a layer's contents image sits in its bounds.
public struct CALayerContentsGravity: RawRepresentable, Hashable, Sendable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let center = CALayerContentsGravity(rawValue: "center")
    public static let top = CALayerContentsGravity(rawValue: "top")
    public static let bottom = CALayerContentsGravity(rawValue: "bottom")
    public static let left = CALayerContentsGravity(rawValue: "left")
    public static let right = CALayerContentsGravity(rawValue: "right")
    public static let topLeft = CALayerContentsGravity(rawValue: "topLeft")
    public static let topRight = CALayerContentsGravity(rawValue: "topRight")
    public static let bottomLeft = CALayerContentsGravity(rawValue: "bottomLeft")
    public static let bottomRight = CALayerContentsGravity(rawValue: "bottomRight")
    public static let resize = CALayerContentsGravity(rawValue: "resize")
    public static let resizeAspect = CALayerContentsGravity(rawValue: "resizeAspect")
    public static let resizeAspectFill = CALayerContentsGravity(rawValue: "resizeAspectFill")
}

/// The pixel format of a layer's backing store (every layer here is painted, so all alike).
/// How a layer's image is sampled when it is drawn at another size than its pixels.
public struct CALayerContentsFilter: RawRepresentable, Hashable, Sendable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let linear = CALayerContentsFilter(rawValue: "linear")
    public static let nearest = CALayerContentsFilter(rawValue: "nearest")
    public static let trilinear = CALayerContentsFilter(rawValue: "trilinear")
}

/// The edges of a layer that are antialiased when it is turned.
public struct CAEdgeAntialiasingMask: OptionSet, Hashable, Sendable {
    public let rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }
    public static let layerLeftEdge = CAEdgeAntialiasingMask(rawValue: 1)
    public static let layerRightEdge = CAEdgeAntialiasingMask(rawValue: 2)
    public static let layerBottomEdge = CAEdgeAntialiasingMask(rawValue: 4)
    public static let layerTopEdge = CAEdgeAntialiasingMask(rawValue: 8)
}

public struct CALayerContentsFormat: RawRepresentable, Hashable, Sendable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let RGBA8Uint = CALayerContentsFormat(rawValue: "RGBA8")
    public static let RGBA16Float = CALayerContentsFormat(rawValue: "RGBAh")
    public static let gray8Uint = CALayerContentsFormat(rawValue: "Gray8")
}
