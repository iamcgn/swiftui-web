// MapLibre's map snapshots (MLNMapSnapshotter): what a widget or a share card draws from a style
// without a map view (OscarWeather's widget basemaps). The options, the snapshot and its
// coordinate mapping are MapLibre Native's; drawing the picture needs an offscreen map on the
// page, which comes in its own change, so for now a snapshot fails after `start` returns, as
// MapLibre's does when its style can't load, and the app's own fallback shows.
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif

/// What a snapshot shows: the style, the camera or bounds, and the picture's size and scale.
open class MLNMapSnapshotOptions: NSObject, @unchecked Sendable {
    public let styleURL: URL?
    open var zoomLevel: Double = 0
    open var camera: MLNMapCamera
    /// When set, the area the picture fits; it wins over the camera's center and the zoom level.
    open var coordinateBounds = MLNCoordinateBounds(sw: CLLocationCoordinate2D(latitude: 0, longitude: 0),
                                                    ne: CLLocationCoordinate2D(latitude: 0, longitude: 0))
    public let size: CGSize
    open var scale: CGFloat = 2
    open var showsLogo = true
    open var showsAttribution = true

    public init(styleURL: URL?, camera: MLNMapCamera, size: CGSize) {
        self.styleURL = styleURL
        self.camera = camera
        self.size = size
        super.init()
    }
}

/// A picture of a map, and where coordinates fall in it.
open class MLNMapSnapshot: NSObject, @unchecked Sendable {
    public let image: UIImage
    private let center: CLLocationCoordinate2D
    private let zoomLevel: Double
    private let size: CGSize

    init(image: UIImage, center: CLLocationCoordinate2D, zoomLevel: Double, size: CGSize) {
        self.image = image
        self.center = center
        self.zoomLevel = zoomLevel
        self.size = size
        super.init()
    }

    /// Where `coordinate` falls in the picture, in points (Web Mercator, 512-point tiles).
    open func point(for coordinate: CLLocationCoordinate2D) -> CGPoint {
        let world = 512 * pow(2, zoomLevel)
        let a = _MLNMercator(coordinate), c = _MLNMercator(center)
        return CGPoint(x: (a.x - c.x) * world + Double(size.width) / 2, y: (a.y - c.y) * world + Double(size.height) / 2)
    }

    /// The coordinate under `point` in the picture.
    open func coordinate(for point: CGPoint) -> CLLocationCoordinate2D {
        let world = 512 * pow(2, zoomLevel)
        let c = _MLNMercator(center)
        let x = c.x + (Double(point.x) - Double(size.width) / 2) / world
        let y = c.y + (Double(point.y) - Double(size.height) / 2) / world
        let latitude = atan(sinh(Double.pi * (1 - 2 * y))) * 180 / Double.pi
        return CLLocationCoordinate2D(latitude: latitude, longitude: x * 360 - 180)
    }
}

/// Where a coordinate falls on the Web Mercator world, 0 to 1 each way.
func _MLNMercator(_ c: CLLocationCoordinate2D) -> (x: Double, y: Double) {
    let latitude = max(-85.05112878, min(85.05112878, c.latitude)) * Double.pi / 180
    return ((c.longitude + 180) / 360, (1 - log(tan(latitude) + 1 / cos(latitude)) / Double.pi) / 2)
}

/// The drawing context of a snapshot's overlay, and its coordinate mapping.
open class MLNMapSnapshotOverlay: NSObject, @unchecked Sendable {
    /// The recording context, which is what `CGContext` names on wasm (UIKit's drawing).
    public let context: UIGraphicsRecordingContext
    private let snapshot: MLNMapSnapshot
    init(context: UIGraphicsRecordingContext, snapshot: MLNMapSnapshot) {
        self.context = context
        self.snapshot = snapshot
        super.init()
    }
    open func point(for coordinate: CLLocationCoordinate2D) -> CGPoint { snapshot.point(for: coordinate) }
    open func coordinate(for point: CGPoint) -> CLLocationCoordinate2D { snapshot.coordinate(for: point) }
}

public typealias MLNMapSnapshotCompletionHandler = (MLNMapSnapshot?, (any Error)?) -> Void
public typealias MLNMapSnapshotOverlayHandler = (MLNMapSnapshotOverlay) -> Void

/// What a snapshotter tells its delegate.
public protocol MLNMapSnapshotterDelegate: NSObjectProtocol {
    func mapSnapshotter(_ snapshotter: MLNMapSnapshotter, didFailLoadingStyleWithError error: any Error)
    func mapSnapshotter(_ snapshotter: MLNMapSnapshotter, didFinishLoading style: MLNStyle)
    func mapSnapshotterDidFail(_ snapshotter: MLNMapSnapshotter, withError error: any Error)
    func mapSnapshotterDidFinishLoadingStyle(_ snapshotter: MLNMapSnapshotter)
}
public extension MLNMapSnapshotterDelegate {
    func mapSnapshotter(_ snapshotter: MLNMapSnapshotter, didFailLoadingStyleWithError error: any Error) {}
    func mapSnapshotter(_ snapshotter: MLNMapSnapshotter, didFinishLoading style: MLNStyle) {}
    func mapSnapshotterDidFail(_ snapshotter: MLNMapSnapshotter, withError error: any Error) {}
    func mapSnapshotterDidFinishLoadingStyle(_ snapshotter: MLNMapSnapshotter) {}
}

/// Makes pictures of a style. On the web the picture isn't drawn yet: `start` reports a failure
/// to its handler (and the delegate) after it returns.
open class MLNMapSnapshotter: NSObject, @unchecked Sendable {
    open var options: MLNMapSnapshotOptions
    open weak var delegate: (any MLNMapSnapshotterDelegate)?
    open private(set) var isLoading = false
    open private(set) var style: MLNStyle?
    private var generation = 0

    public init(options: MLNMapSnapshotOptions) {
        self.options = options
        super.init()
    }

    open func start(completionHandler: @escaping MLNMapSnapshotCompletionHandler) {
        start(with: .main, overlayHandler: nil, completionHandler: completionHandler)
    }

    open func start(with queue: DispatchQueue, completionHandler: @escaping MLNMapSnapshotCompletionHandler) {
        start(with: queue, overlayHandler: nil, completionHandler: completionHandler)
    }

    open func start(overlayHandler: @escaping MLNMapSnapshotOverlayHandler, completionHandler: @escaping MLNMapSnapshotCompletionHandler) {
        start(with: .main, overlayHandler: overlayHandler, completionHandler: completionHandler)
    }

    private func start(with queue: DispatchQueue, overlayHandler: MLNMapSnapshotOverlayHandler?,
                       completionHandler: @escaping MLNMapSnapshotCompletionHandler) {
        generation += 1
        isLoading = true
        // The snapshotter and its handler travel separately: Swift 6.4.4's ownership verifier
        // crashed on a tuple of the two taken apart inside the closure.
        let token = generation
        let snapshotter = _MLNCarried(self), completion = _MLNCarried(completionHandler)
        queue.async { snapshotter.value.finish(token, completion.value) }
    }

    private func finish(_ token: Int, _ completion: MLNMapSnapshotCompletionHandler) {
        guard generation == token, isLoading else { return }
        isLoading = false
        let error = NSError(domain: "MLNErrorDomain", code: 6,
                            userInfo: [NSLocalizedDescriptionKey: "Map snapshots aren't drawn in the browser yet."])
        delegate?.mapSnapshotterDidFail(self, withError: error)
        completion(nil, error)
    }

    /// Stops a snapshot; its handler isn't called.
    open func cancel() {
        generation += 1
        isLoading = false
    }
}

/// Carries a value the caller hands over across a queue hop.
struct _MLNCarried<Value>: @unchecked Sendable {
    let value: Value
    init(_ value: Value) { self.value = value }
}
