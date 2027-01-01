// XBCurlView's web version (decision 0029): xissburg's page curl, which OldOS vendors as
// Objective-C source and reaches through its bridging header (the Maps app's curl that shows
// the map options beneath, and Photos). The original draws the page on a cylinder in OpenGL
// ES; here the page is a snapshot of the view, folded back along the cylinder's line with the
// layer's 3D transform, so what lies beneath shows below the line, and unfolded again on uncurl.
@_exported import UIKit

/// A page that curls back from a view to show what's beneath it.
@MainActor
open class XBCurlView: UIView {
    /// Whether the area behind the page is drawn opaque.
    open var pageOpaque = true
    /// Whether the curl snaps to its snapping points when let go (accepted; there are none here).
    open var snappingEnabled = false
    /// Where the cylinder's axis crosses the page, in the view's coordinates.
    open private(set) var cylinderPosition: CGPoint = .zero
    /// The cylinder's angle, in radians from the page's x-axis.
    open private(set) var cylinderAngle: CGFloat = .pi / 2
    /// The cylinder's radius, in points.
    open private(set) var cylinderRadius: CGFloat = 20
    /// The view the page was drawn from, while it is curled.
    open private(set) weak var curledView: UIView?

    private let frontPage = UIImageView()
    private let nextPage = UIImageView()
    private var animating = false

    public override init(frame: CGRect) {
        super.init(frame: frame)
        setUp()
    }
    public convenience init(frame: CGRect, antialiasing: Bool) { self.init(frame: frame) }
    public convenience init(frame: CGRect, horizontalResolution: UInt, verticalResolution: UInt, antialiasing: Bool) {
        self.init(frame: frame)
    }
    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        setUp()
    }

    private func setUp() {
        backgroundColor = .clear
        for view in [nextPage, frontPage] {
            view.frame = bounds
            view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            view.contentMode = .scaleToFill
            addSubview(view)
        }
        frontPage.layer.anchorPoint = CGPoint(x: 0.5, y: 0)
        frontPage.frame = bounds
        nextPage.isHidden = true
    }

    // MARK: Pages

    // The names are the ones Swift gives the Objective-C methods (`-drawViewOnFrontOfPage:` is
    // `draw(onFrontOfPage:)`, `-curlView:cylinderPosition:…` is `curl(_:cylinderPosition:…)`),
    // which is how apps that bridge the library call them.

    /// Draws `view` as it looks now on the page that curls.
    open func draw(onFrontOfPage view: UIView) { frontPage.image = Self.snapshot(of: view) }
    open func draw(onFrontOfPage image: UIImage) { frontPage.image = image }
    /// Draws `view` on the page beneath, which shows as the page curls.
    open func draw(onNextPage view: UIView) {
        nextPage.image = Self.snapshot(of: view)
        nextPage.isHidden = false
    }
    open func draw(onNextPage image: UIImage) {
        nextPage.image = image
        nextPage.isHidden = false
    }

    // MARK: Curling

    /// Curls the page drawn from `view` back to the cylinder: the curl view takes the view's place
    /// on screen (the view is hidden beneath it) and folds the page back over `duration`.
    open func curl(_ view: UIView, cylinderPosition: CGPoint, cylinderAngle: CGFloat, cylinderRadius: CGFloat,
                   animatedWithDuration duration: TimeInterval) {
        curl(view, cylinderPosition: cylinderPosition, cylinderAngle: cylinderAngle, cylinderRadius: cylinderRadius,
                 animatedWithDuration: duration, completion: nil)
    }
    open func curl(_ view: UIView, cylinderPosition: CGPoint, cylinderAngle: CGFloat, cylinderRadius: CGFloat,
                   animatedWithDuration duration: TimeInterval, completion: (() -> Void)?) {
        if frontPage.image == nil { draw(onFrontOfPage: view) }
        frame = view.frame
        if superview == nil, let parent = view.superview { parent.insertSubview(self, aboveSubview: view) }
        curledView = view
        view.isHidden = true
        setCylinderPosition(cylinderPosition, cylinderAngle: cylinderAngle, cylinderRadius: cylinderRadius,
                            animatedWithDuration: duration, completion: completion)
    }

    /// Moves the cylinder: the page folds back along the line through `cylinderPosition`.
    open func setCylinderPosition(_ cylinderPosition: CGPoint, cylinderAngle: CGFloat, cylinderRadius: CGFloat,
                                  animatedWithDuration duration: TimeInterval) {
        setCylinderPosition(cylinderPosition, cylinderAngle: cylinderAngle, cylinderRadius: cylinderRadius,
                            animatedWithDuration: duration, completion: nil)
    }
    open func setCylinderPosition(_ cylinderPosition: CGPoint, cylinderAngle: CGFloat, cylinderRadius: CGFloat,
                                  animatedWithDuration duration: TimeInterval, completion: (() -> Void)?) {
        self.cylinderPosition = cylinderPosition
        self.cylinderAngle = cylinderAngle
        self.cylinderRadius = cylinderRadius
        apply(folded(), duration: duration, completion: completion)
    }

    /// Uncurls the page, then puts the curled view back in its place.
    open func uncurlAnimated(withDuration duration: TimeInterval) { uncurlAnimated(withDuration: duration, completion: nil) }
    open func uncurlAnimated(withDuration duration: TimeInterval, completion: (() -> Void)?) {
        apply(CATransform3DIdentity, duration: duration) { [weak self] in
            self?.curledView?.isHidden = false
            self?.curledView = nil
            self?.removeFromSuperview()
            completion?()
        }
    }

    open func startAnimating() { animating = true }
    open func stopAnimating() { animating = false }

    /// The page folded back over the cylinder's line: rotated half a turn about the line, so
    /// its lower part lies above the line, upside down, as a curled page shows its back.
    private func folded() -> CATransform3D {
        let height = max(1, bounds.height)
        let lineY = min(max(cylinderPosition.y, 0), height)
        var t = CATransform3DIdentity
        t.m34 = -1.0 / 800
        // The page hangs from its top edge (its anchor), so a rotation about the x-axis lifts
        // its lower part; the fold is the share of the page below the line.
        let share = 1 - lineY / height
        t = CATransform3DTranslate(t, 0, 0, cylinderRadius)
        t = CATransform3DRotate(t, .pi * share, 1, 0, 0)
        return CATransform3DRotate(t, (cylinderAngle - .pi / 2) * share * 0.3, 0, 0, 1)
    }

    private func apply(_ transform: CATransform3D, duration: TimeInterval, completion: (() -> Void)?) {
        guard duration > 0 else {
            frontPage.layer.transform = transform
            completion?()
            return
        }
        UIView.animate(withDuration: duration, animations: { [frontPage] in
            frontPage.layer.transform = transform
        }, completion: { _ in completion?() })
    }

    private static func snapshot(of view: UIView) -> UIImage {
        let renderer = UIGraphicsImageRenderer(bounds: view.bounds)
        return renderer.image { _ in _ = view.drawHierarchy(in: view.bounds, afterScreenUpdates: false) }
    }
}
