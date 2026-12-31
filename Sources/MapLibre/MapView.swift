// MapLibre's map view (decision 0029): its camera in Web Mercator (512-point tiles, as MapLibre
// Native's), the style it loads from its style URL, annotations with their views and images, the
// user's location, the ornaments and the delegate's callbacks. Drawing the map with MapLibre's web
// library comes in its own change; until then the view keeps the style and camera it would draw.
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif
@_exported import CoreLocation
@_exported import UIKit
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public enum MLNOrnamentPosition: Int, Sendable { case topLeft = 0, topRight, bottomLeft, bottomRight }
public enum MLNOrnamentVisibility: Int, Sendable { case adaptive = 0, hidden, visible }
public enum MLNUserTrackingMode: UInt, Sendable { case none = 0, follow, followWithHeading, followWithCourse }
public enum MLNAnnotationViewDragState: UInt, Sendable { case none = 0, starting, dragging, canceling, ending }

/// Why the camera moved.
public struct MLNCameraChangeReason: OptionSet, Sendable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    public static let programmatic = MLNCameraChangeReason(rawValue: 1 << 0)
    public static let resetNorth = MLNCameraChangeReason(rawValue: 1 << 1)
    public static let gesturePan = MLNCameraChangeReason(rawValue: 1 << 2)
    public static let gesturePinch = MLNCameraChangeReason(rawValue: 1 << 3)
    public static let gestureRotate = MLNCameraChangeReason(rawValue: 1 << 4)
    public static let gestureZoomIn = MLNCameraChangeReason(rawValue: 1 << 5)
    public static let gestureZoomOut = MLNCameraChangeReason(rawValue: 1 << 6)
    public static let gestureOneFingerZoom = MLNCameraChangeReason(rawValue: 1 << 7)
    public static let gestureTilt = MLNCameraChangeReason(rawValue: 1 << 8)
    public static let transitionCancelled = MLNCameraChangeReason(rawValue: 1 << 9)
}

/// Where the camera looks from: its center, height, tilt and heading.
open class MLNMapCamera: NSObject, @unchecked Sendable {
    open var centerCoordinate: CLLocationCoordinate2D
    open var altitude: CLLocationDistance
    open var pitch: CGFloat
    open var heading: CLLocationDirection
    public override convenience init() { self.init(lookingAtCenter: CLLocationCoordinate2D(latitude: 0, longitude: 0), altitude: 0, pitch: 0, heading: 0) }
    public init(lookingAtCenter centerCoordinate: CLLocationCoordinate2D, altitude: CLLocationDistance, pitch: CGFloat, heading: CLLocationDirection) {
        self.centerCoordinate = centerCoordinate
        self.altitude = altitude
        self.pitch = pitch
        self.heading = heading
    }
    public convenience init(lookingAtCenter centerCoordinate: CLLocationCoordinate2D, acrossDistance distance: CLLocationDistance,
                            pitch: CGFloat, heading: CLLocationDirection) {
        self.init(lookingAtCenter: centerCoordinate, altitude: distance, pitch: pitch, heading: heading)
    }
    public convenience init(lookingAtCenter centerCoordinate: CLLocationCoordinate2D, fromEyeCoordinate eye: CLLocationCoordinate2D,
                            eyeAltitude: CLLocationDistance) {
        self.init(lookingAtCenter: centerCoordinate, altitude: eyeAltitude, pitch: 0, heading: 0)
    }
}

/// The user's place on the map.
open class MLNUserLocation: NSObject, MLNAnnotation, @unchecked Sendable {
    public internal(set) var location: CLLocation?
    public internal(set) var heading: CLHeading?
    public internal(set) var isUpdating = false
    open var title: String? = "You Are Here"
    open var subtitle: String?
    open var coordinate: CLLocationCoordinate2D { location?.coordinate ?? CLLocationCoordinate2D(latitude: 0, longitude: 0) }
}

/// An image that marks an annotation.
open class MLNAnnotationImage: NSObject, @unchecked Sendable {
    open var image: UIImage
    public let reuseIdentifier: String
    open var isEnabled = true
    public init(image: UIImage, reuseIdentifier: String) {
        self.image = image
        self.reuseIdentifier = reuseIdentifier
    }
}

/// A view that marks an annotation, kept at its place as the map moves.
open class MLNAnnotationView: UIView {
    open var annotation: MLNAnnotation?
    public let reuseIdentifier: String?
    open var centerOffset = CGVector(dx: 0, dy: 0)
    open var scalesWithViewingDistance = true
    open var rotatesToMatchCamera = false
    open var isSelected = false
    open var isEnabled = true
    open var isDraggable = false
    open var dragState: MLNAnnotationViewDragState = .none

    public init(annotation: MLNAnnotation?, reuseIdentifier: String?) {
        self.annotation = annotation
        self.reuseIdentifier = reuseIdentifier
        super.init(frame: .zero)
    }
    public convenience init(reuseIdentifier: String?) { self.init(annotation: nil, reuseIdentifier: reuseIdentifier) }
    public required init?(coder: NSCoder) { return nil }

    open func setSelected(_ selected: Bool, animated: Bool) { isSelected = selected }
    open func setDragState(_ dragState: MLNAnnotationViewDragState, animated: Bool) { self.dragState = dragState }
    open func prepareForReuse() {}
}

/// The view that marks the user's location.
open class MLNUserLocationAnnotationView: MLNAnnotationView {
    public internal(set) weak var mapView: MLNMapView?
    open var userLocation: MLNUserLocation? { annotation as? MLNUserLocation }
    open var hitTestLayer: CALayer? { layer }
    open func update() {}
}

/// The compass, shown when the map is turned.
open class MLNCompassButton: UIImageView {
    open var compassVisibility: MLNOrnamentVisibility = .adaptive
}

/// What a map view tells its delegate. Every method has a default that does nothing. Not
/// main-actor isolated: MapLibre's Objective-C protocol carries no actor, so a conforming
/// coordinator keeps its own isolation, as it does on Apple's platforms.
public protocol MLNMapViewDelegate: AnyObject {
    func mapViewWillStartLoadingMap(_ mapView: MLNMapView)
    func mapViewDidFinishLoadingMap(_ mapView: MLNMapView)
    func mapViewDidFailLoadingMap(_ mapView: MLNMapView, withError error: Error)
    func mapView(_ mapView: MLNMapView, didFinishLoading style: MLNStyle)
    func mapViewDidBecomeIdle(_ mapView: MLNMapView)
    func mapViewDidFinishRenderingMap(_ mapView: MLNMapView, fullyRendered: Bool)
    func mapViewDidFinishRenderingFrame(_ mapView: MLNMapView, fullyRendered: Bool)
    func mapView(_ mapView: MLNMapView, shouldChangeFrom oldCamera: MLNMapCamera, to newCamera: MLNMapCamera) -> Bool
    func mapView(_ mapView: MLNMapView, regionWillChangeAnimated animated: Bool)
    func mapView(_ mapView: MLNMapView, regionWillChangeWith reason: MLNCameraChangeReason, animated: Bool)
    func mapViewRegionIsChanging(_ mapView: MLNMapView)
    func mapView(_ mapView: MLNMapView, regionIsChangingWith reason: MLNCameraChangeReason)
    func mapView(_ mapView: MLNMapView, regionDidChangeAnimated animated: Bool)
    func mapView(_ mapView: MLNMapView, regionDidChangeWith reason: MLNCameraChangeReason, animated: Bool)
    func mapView(_ mapView: MLNMapView, imageFor annotation: MLNAnnotation) -> MLNAnnotationImage?
    func mapView(_ mapView: MLNMapView, viewFor annotation: MLNAnnotation) -> MLNAnnotationView?
    func mapView(_ mapView: MLNMapView, didAdd annotationViews: [MLNAnnotationView])
    func mapView(_ mapView: MLNMapView, annotationCanShowCallout annotation: MLNAnnotation) -> Bool
    func mapView(_ mapView: MLNMapView, didSelect annotation: MLNAnnotation)
    func mapView(_ mapView: MLNMapView, didDeselect annotation: MLNAnnotation)
    func mapView(_ mapView: MLNMapView, didSelect annotationView: MLNAnnotationView)
    func mapView(_ mapView: MLNMapView, didDeselect annotationView: MLNAnnotationView)
    func mapView(_ mapView: MLNMapView, tapOnCalloutFor annotation: MLNAnnotation)
    func mapView(_ mapView: MLNMapView, alphaForShapeAnnotation annotation: MLNShape) -> CGFloat
    func mapView(_ mapView: MLNMapView, strokeColorForShapeAnnotation annotation: MLNShape) -> UIColor
    func mapView(_ mapView: MLNMapView, fillColorForPolygonAnnotation annotation: MLNPolygon) -> UIColor
    func mapView(_ mapView: MLNMapView, lineWidthForPolylineAnnotation annotation: MLNPolyline) -> CGFloat
    func mapViewWillStartLocatingUser(_ mapView: MLNMapView)
    func mapViewDidStopLocatingUser(_ mapView: MLNMapView)
    func mapView(_ mapView: MLNMapView, didUpdate userLocation: MLNUserLocation?)
    func mapView(_ mapView: MLNMapView, didFailToLocateUserWithError error: Error)
    func mapView(_ mapView: MLNMapView, didChange mode: MLNUserTrackingMode, animated: Bool)
}

extension MLNMapViewDelegate {
    public func mapViewWillStartLoadingMap(_ mapView: MLNMapView) {}
    public func mapViewDidFinishLoadingMap(_ mapView: MLNMapView) {}
    public func mapViewDidFailLoadingMap(_ mapView: MLNMapView, withError error: Error) {}
    public func mapView(_ mapView: MLNMapView, didFinishLoading style: MLNStyle) {}
    public func mapViewDidBecomeIdle(_ mapView: MLNMapView) {}
    public func mapViewDidFinishRenderingMap(_ mapView: MLNMapView, fullyRendered: Bool) {}
    public func mapViewDidFinishRenderingFrame(_ mapView: MLNMapView, fullyRendered: Bool) {}
    public func mapView(_ mapView: MLNMapView, shouldChangeFrom oldCamera: MLNMapCamera, to newCamera: MLNMapCamera) -> Bool { true }
    public func mapView(_ mapView: MLNMapView, regionWillChangeAnimated animated: Bool) {}
    public func mapView(_ mapView: MLNMapView, regionWillChangeWith reason: MLNCameraChangeReason, animated: Bool) {}
    public func mapViewRegionIsChanging(_ mapView: MLNMapView) {}
    public func mapView(_ mapView: MLNMapView, regionIsChangingWith reason: MLNCameraChangeReason) {}
    public func mapView(_ mapView: MLNMapView, regionDidChangeAnimated animated: Bool) {}
    public func mapView(_ mapView: MLNMapView, regionDidChangeWith reason: MLNCameraChangeReason, animated: Bool) {}
    public func mapView(_ mapView: MLNMapView, imageFor annotation: MLNAnnotation) -> MLNAnnotationImage? { nil }
    public func mapView(_ mapView: MLNMapView, viewFor annotation: MLNAnnotation) -> MLNAnnotationView? { nil }
    public func mapView(_ mapView: MLNMapView, didAdd annotationViews: [MLNAnnotationView]) {}
    public func mapView(_ mapView: MLNMapView, annotationCanShowCallout annotation: MLNAnnotation) -> Bool { false }
    public func mapView(_ mapView: MLNMapView, didSelect annotation: MLNAnnotation) {}
    public func mapView(_ mapView: MLNMapView, didDeselect annotation: MLNAnnotation) {}
    public func mapView(_ mapView: MLNMapView, didSelect annotationView: MLNAnnotationView) {}
    public func mapView(_ mapView: MLNMapView, didDeselect annotationView: MLNAnnotationView) {}
    public func mapView(_ mapView: MLNMapView, tapOnCalloutFor annotation: MLNAnnotation) {}
    public func mapView(_ mapView: MLNMapView, alphaForShapeAnnotation annotation: MLNShape) -> CGFloat { 1 }
    public func mapView(_ mapView: MLNMapView, strokeColorForShapeAnnotation annotation: MLNShape) -> UIColor {
        MainActor.assumeIsolated { mapView.tintColor }
    }
    public func mapView(_ mapView: MLNMapView, fillColorForPolygonAnnotation annotation: MLNPolygon) -> UIColor {
        MainActor.assumeIsolated { mapView.tintColor }
    }
    public func mapView(_ mapView: MLNMapView, lineWidthForPolylineAnnotation annotation: MLNPolyline) -> CGFloat { 3 }
    public func mapViewWillStartLocatingUser(_ mapView: MLNMapView) {}
    public func mapViewDidStopLocatingUser(_ mapView: MLNMapView) {}
    public func mapView(_ mapView: MLNMapView, didUpdate userLocation: MLNUserLocation?) {}
    public func mapView(_ mapView: MLNMapView, didFailToLocateUserWithError error: Error) {}
    public func mapView(_ mapView: MLNMapView, didChange mode: MLNUserTrackingMode, animated: Bool) {}
}

/// An interactive map drawn from a MapLibre style.
open class MLNMapView: UIView {
    /// Map tiles are 512 points wide at zoom 0, as MapLibre Native's are.
    static let tileSize = 512.0

    open weak var delegate: MLNMapViewDelegate?
    /// The style's URL; setting it loads the style and tells the delegate when it's ready.
    open var styleURL: URL? { didSet { if styleURL != oldValue { loadStyle() } } }
    public private(set) var style: MLNStyle?

    var cameraCenter = CLLocationCoordinate2D(latitude: 0, longitude: 0)
    var zoom = 0.0
    var heading = 0.0
    var tilt: CGFloat = 0
    /// Counts changes of the style, so the page's map takes the style again only when it changed
    /// (WebDrawing.swift); the revision the page last took, and the state it was last handed.
    var styleRevision = 0
    var drawnStyleRevision = -1
    var hostStateCache: String?
    /// Counts custom layers' requests to be drawn again, so the page's map draws a frame for each.
    var customLayerRevision = 0
    open var minimumZoomLevel = 0.0 { didSet { zoomLevel = zoom } }
    open var maximumZoomLevel = 22.0 { didSet { zoomLevel = zoom } }
    open var minimumPitch: CGFloat = 0
    open var maximumPitch: CGFloat = 60

    open var isZoomEnabled = true
    open var isScrollEnabled = true
    open var isRotateEnabled = true
    open var isPitchEnabled = true
    open var isHapticFeedbackEnabled = true
    /// The names MapLibre (and Mapbox before it) gave these flags first, still in its API.
    open var allowsZooming: Bool { get { isZoomEnabled } set { isZoomEnabled = newValue } }
    open var allowsScrolling: Bool { get { isScrollEnabled } set { isScrollEnabled = newValue } }
    open var allowsRotating: Bool { get { isRotateEnabled } set { isRotateEnabled = newValue } }
    open var allowsTilting: Bool { get { isPitchEnabled } set { isPitchEnabled = newValue } }
    open var decelerationRate: CGFloat = 0.998
    open var contentInset = UIEdgeInsets.zero
    open var automaticallyAdjustsContentInset = true
    open var preferredFramesPerSecond = -1

    public let compassView = MLNCompassButton()
    open var compassViewPosition: MLNOrnamentPosition = .topRight
    open var compassViewMargins = CGPoint(x: 8, y: 8)
    public let logoView = UIImageView()
    open var logoViewPosition: MLNOrnamentPosition = .bottomLeft
    open var logoViewMargins = CGPoint(x: 8, y: 8)
    public let attributionButton = UIButton(type: .infoLight)
    open var attributionButtonPosition: MLNOrnamentPosition = .bottomRight
    open var attributionButtonMargins = CGPoint(x: 8, y: 8)
    public let scaleBar = UIView()
    open var scaleBarPosition: MLNOrnamentPosition = .topLeft
    open var scaleBarMargins = CGPoint(x: 8, y: 8)
    open var showsScale = false

    open var showsUserLocation = false { didSet { if showsUserLocation != oldValue { locatingChanged() } } }
    open var showsUserHeadingIndicator = false
    public private(set) var userLocation: MLNUserLocation?
    open var userTrackingMode: MLNUserTrackingMode = .none
    open var isUserLocationVisible: Bool { userLocation.map { MLNCoordinateInCoordinateBounds($0.coordinate, visibleCoordinateBounds) } ?? false }

    public private(set) var annotations: [MLNAnnotation]?
    open var selectedAnnotations: [MLNAnnotation] = []
    private var annotationViews: [ObjectIdentifier: MLNAnnotationView] = [:]
    private var reusableViews: [String: [MLNAnnotationView]] = [:]
    private var reusableImages: [String: MLNAnnotationImage] = [:]
    private var styleTask: URLSessionDataTask?

    public override init(frame: CGRect) {
        super.init(frame: frame)
        compassView.isHidden = true
        addGestures()
    }
    public convenience init(frame: CGRect, styleURL: URL?) {
        self.init(frame: frame)
        self.styleURL = styleURL
        loadStyle()
    }
    public required init?(coder: NSCoder) { return nil }

    // MARK: Style

    private func loadStyle() {
        styleTask?.cancel()
        style = nil
        guard let url = styleURL else { return }
        delegate?.mapViewWillStartLoadingMap(self)
        if url.isFileURL {
            finishLoading(url: url, data: FileManager.default.contents(atPath: url.path), error: nil)
            return
        }
        styleTask = URLSession.shared.dataTask(with: url) { [weak self] data, _, error in
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.finishLoading(url: url, data: data, error: error) }
            }
        }
        styleTask?.resume()
    }

    private func finishLoading(url: URL, data: Data?, error: Error?) {
        guard url == styleURL else { return }
        guard let data, let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            let failure = error ?? NSError(domain: "MLNErrorDomain", code: 2, userInfo: [NSLocalizedDescriptionKey: "The style couldn't be read."])
            delegate?.mapViewDidFailLoadingMap(self, withError: failure)
            return
        }
        let style = MLNStyle(url: url, json: json)
        style.mapView = self
        self.style = style
        if let start = json["center"] as? [Double], start.count == 2, zoom == 0, self.cameraCenter.latitude == 0, self.cameraCenter.longitude == 0 {
            self.cameraCenter = CLLocationCoordinate2D(latitude: start[1], longitude: start[0])
            zoom = json["zoom"] as? Double ?? zoom
        }
        delegate?.mapView(self, didFinishLoading: style)
        delegate?.mapViewDidFinishLoadingMap(self)
        styleDidChange()
    }

    /// Reloads the style from its URL.
    open func reloadStyle(_ sender: Any?) { loadStyle() }

    /// A custom layer wants drawing again: the page's map draws another frame.
    func customLayerNeedsDisplay() {
        customLayerRevision += 1
        hostStateCache = nil
        setNeedsDisplay()
    }

    /// The style changed: the map draws it again.
    func styleDidChange() {
        styleRevision += 1
        hostStateCache = nil
        setNeedsDisplay()
    }

    // MARK: Camera

    open var centerCoordinate: CLLocationCoordinate2D {
        get { cameraCenter }
        set { setCenter(newValue, zoomLevel: zoom, direction: heading, animated: false) }
    }
    open var zoomLevel: Double {
        get { zoom }
        set { setCenter(cameraCenter, zoomLevel: newValue, direction: heading, animated: false) }
    }
    open var direction: CLLocationDirection {
        get { heading }
        set { setCenter(cameraCenter, zoomLevel: zoom, direction: newValue, animated: false) }
    }
    open var camera: MLNMapCamera {
        get { MLNMapCamera(lookingAtCenter: cameraCenter, altitude: altitude(forZoom: zoom), pitch: tilt, heading: heading) }
        set { setCamera(newValue, animated: false) }
    }

    open func setCenter(_ coordinate: CLLocationCoordinate2D, animated: Bool) {
        setCenter(coordinate, zoomLevel: zoom, direction: heading, animated: animated)
    }
    open func setCenter(_ coordinate: CLLocationCoordinate2D, zoomLevel: Double, animated: Bool) {
        setCenter(coordinate, zoomLevel: zoomLevel, direction: heading, animated: animated)
    }
    open func setCenter(_ coordinate: CLLocationCoordinate2D, zoomLevel: Double, direction: CLLocationDirection, animated: Bool) {
        setCenter(coordinate, zoomLevel: zoomLevel, direction: direction, animated: animated, completionHandler: nil)
    }
    open func setCenter(_ coordinate: CLLocationCoordinate2D, zoomLevel: Double, direction: CLLocationDirection, animated: Bool,
                        completionHandler: (() -> Void)?) {
        move(cameraCenter: coordinate, zoom: zoomLevel, heading: direction, pitch: tilt, animated: animated)
        completionHandler?()
    }
    open func setZoomLevel(_ zoomLevel: Double, animated: Bool) {
        setCenter(cameraCenter, zoomLevel: zoomLevel, direction: heading, animated: animated)
    }
    open func setDirection(_ direction: CLLocationDirection, animated: Bool) {
        setCenter(cameraCenter, zoomLevel: zoom, direction: direction, animated: animated)
    }
    open func resetNorth() { setDirection(0, animated: true) }
    open func setCamera(_ camera: MLNMapCamera, animated: Bool) { setCamera(camera, withDuration: animated ? 0.3 : 0, animationTimingFunction: nil) }
    open func setCamera(_ camera: MLNMapCamera, withDuration duration: TimeInterval, animationTimingFunction function: CAMediaTimingFunction?,
                        completionHandler: (() -> Void)? = nil) {
        let target = zoom(forAltitude: camera.altitude)
        move(cameraCenter: camera.centerCoordinate, zoom: target, heading: camera.heading, pitch: camera.pitch, animated: duration > 0)
        completionHandler?()
    }
    open func fly(to camera: MLNMapCamera, completionHandler: (() -> Void)? = nil) {
        setCamera(camera, withDuration: 1, animationTimingFunction: nil, completionHandler: completionHandler)
    }
    open func fly(to camera: MLNMapCamera, withDuration duration: TimeInterval, completionHandler: (() -> Void)? = nil) {
        setCamera(camera, withDuration: duration, animationTimingFunction: nil, completionHandler: completionHandler)
    }

    /// Moves the camera, telling the delegate before and after, as MapLibre does for each move.
    func move(cameraCenter newCenter: CLLocationCoordinate2D, zoom newZoom: Double, heading newHeading: Double, pitch newPitch: CGFloat, animated: Bool,
              reason: MLNCameraChangeReason = .programmatic) {
        let clampedZoom = min(max(newZoom, minimumZoomLevel), maximumZoomLevel)
        let latitude = min(max(newCenter.latitude, -85.051128), 85.051128)
        var longitude = newCenter.longitude.truncatingRemainder(dividingBy: 360)
        if longitude > 180 { longitude -= 360 } else if longitude < -180 { longitude += 360 }
        let newCamera = MLNMapCamera(lookingAtCenter: CLLocationCoordinate2D(latitude: latitude, longitude: longitude),
                                     altitude: altitude(forZoom: clampedZoom), pitch: min(max(newPitch, minimumPitch), maximumPitch),
                                     heading: (newHeading.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360))
        if let delegate, !delegate.mapView(self, shouldChangeFrom: camera, to: newCamera) { return }
        delegate?.mapView(self, regionWillChangeAnimated: animated)
        delegate?.mapView(self, regionWillChangeWith: reason, animated: animated)
        cameraCenter = newCamera.centerCoordinate
        zoom = clampedZoom
        heading = newCamera.heading
        tilt = newCamera.pitch
        compassView.isHidden = compassView.compassVisibility == .hidden || (compassView.compassVisibility == .adaptive && heading == 0)
        if animated {
            delegate?.mapViewRegionIsChanging(self)
            delegate?.mapView(self, regionIsChangingWith: reason)
        }
        hostStateCache = nil
        setNeedsDisplay()
        delegate?.mapView(self, regionDidChangeAnimated: animated)
        delegate?.mapView(self, regionDidChangeWith: reason, animated: animated)
    }

    /// Meters above the ground that show `zoom` in this view, as MapLibre relates them.
    private func altitude(forZoom zoom: Double) -> CLLocationDistance {
        let metersPerPoint = 40_075_016.686 * cos(cameraCenter.latitude * .pi / 180) / (Self.tileSize * pow(2, zoom))
        let height = max(1, Double(bounds.height))
        return metersPerPoint * height / 2 / tan(18.0 * .pi / 180)
    }
    private func zoom(forAltitude altitude: CLLocationDistance) -> Double {
        guard altitude > 0 else { return zoom }
        let height = max(1, Double(bounds.height))
        let metersPerPoint = altitude * 2 * tan(18.0 * .pi / 180) / height
        return log2(40_075_016.686 * cos(cameraCenter.latitude * .pi / 180) / (Self.tileSize * metersPerPoint))
    }

    // MARK: Projection

    /// A coordinate's place in world points at the current zoom (Web Mercator).
    private func worldPoint(_ coordinate: CLLocationCoordinate2D) -> CGPoint {
        let scale = Self.tileSize * pow(2, zoom)
        let x = (coordinate.longitude + 180) / 360 * scale
        let sinLat = sin(min(max(coordinate.latitude, -85.051128), 85.051128) * .pi / 180)
        let y = (0.5 - log((1 + sinLat) / (1 - sinLat)) / (4 * .pi)) * scale
        return CGPoint(x: x, y: y)
    }
    private func coordinate(atWorldPoint point: CGPoint) -> CLLocationCoordinate2D {
        let scale = Self.tileSize * pow(2, zoom)
        let longitude = Double(point.x) / scale * 360 - 180
        let n = .pi - 2 * .pi * Double(point.y) / scale
        let latitude = 180 / .pi * atan(0.5 * (exp(n) - exp(-n)))
        return CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
    private var viewCenter: CGPoint { CGPoint(x: bounds.midX, y: bounds.midY) }

    /// Where a coordinate is in `view`'s coordinates.
    open func convert(_ coordinate: CLLocationCoordinate2D, toPointTo view: UIView?) -> CGPoint {
        let world = worldPoint(coordinate), mid = worldPoint(cameraCenter)
        var dx = Double(world.x - mid.x), dy = Double(world.y - mid.y)
        let angle = -heading * .pi / 180
        (dx, dy) = (dx * cos(angle) - dy * sin(angle), dx * sin(angle) + dy * cos(angle))
        let point = CGPoint(x: Double(viewCenter.x) + dx, y: Double(viewCenter.y) + dy)
        return view.map { convert(point, to: $0) } ?? point
    }
    /// The coordinate at a point in `view`'s coordinates.
    open func convert(_ point: CGPoint, toCoordinateFrom view: UIView?) -> CLLocationCoordinate2D {
        let local = view.map { convert(point, from: $0) } ?? point
        var dx = Double(local.x - viewCenter.x), dy = Double(local.y - viewCenter.y)
        let angle = heading * .pi / 180
        (dx, dy) = (dx * cos(angle) - dy * sin(angle), dx * sin(angle) + dy * cos(angle))
        let mid = worldPoint(cameraCenter)
        return coordinate(atWorldPoint: CGPoint(x: Double(mid.x) + dx, y: Double(mid.y) + dy))
    }
    /// The area the view shows.
    open var visibleCoordinateBounds: MLNCoordinateBounds {
        let corners = [CGPoint(x: bounds.minX, y: bounds.minY), CGPoint(x: bounds.maxX, y: bounds.minY),
                       CGPoint(x: bounds.minX, y: bounds.maxY), CGPoint(x: bounds.maxX, y: bounds.maxY)].map { convert($0, toCoordinateFrom: self) }
        return MLNCoordinateBounds(sw: CLLocationCoordinate2D(latitude: corners.map(\.latitude).min() ?? 0, longitude: corners.map(\.longitude).min() ?? 0),
                                   ne: CLLocationCoordinate2D(latitude: corners.map(\.latitude).max() ?? 0, longitude: corners.map(\.longitude).max() ?? 0))
    }
    open func setVisibleCoordinateBounds(_ bounds: MLNCoordinateBounds, animated: Bool) {
        setVisibleCoordinateBounds(bounds, edgePadding: .zero, animated: animated, completionHandler: nil)
    }
    open func setVisibleCoordinateBounds(_ bounds: MLNCoordinateBounds, edgePadding insets: UIEdgeInsets, animated: Bool,
                                         completionHandler: (() -> Void)?) {
        let camera = cameraThatFitsCoordinateBounds(bounds, edgePadding: insets)
        setCamera(camera, withDuration: animated ? 0.3 : 0, animationTimingFunction: nil, completionHandler: completionHandler)
    }
    open func cameraThatFitsCoordinateBounds(_ bounds: MLNCoordinateBounds) -> MLNMapCamera { cameraThatFitsCoordinateBounds(bounds, edgePadding: .zero) }
    open func cameraThatFitsCoordinateBounds(_ bounds: MLNCoordinateBounds, edgePadding insets: UIEdgeInsets) -> MLNMapCamera {
        let saved = zoom
        zoom = 0
        let sw = worldPoint(bounds.sw), ne = worldPoint(bounds.ne)
        let middle = coordinate(atWorldPoint: CGPoint(x: (sw.x + ne.x) / 2, y: (sw.y + ne.y) / 2))
        let width = max(1, Double(self.bounds.width - insets.left - insets.right)), height = max(1, Double(self.bounds.height - insets.top - insets.bottom))
        let fit = log2(min(width / max(1e-9, Double(abs(ne.x - sw.x))), height / max(1e-9, Double(abs(sw.y - ne.y)))))
        zoom = saved
        let camera = MLNMapCamera(lookingAtCenter: middle, altitude: 0, pitch: 0, heading: 0)
        camera.altitude = altitude(forZoom: min(max(fit, minimumZoomLevel), maximumZoomLevel))
        return camera
    }

    // MARK: Annotations

    open func addAnnotation(_ annotation: MLNAnnotation) { addAnnotations([annotation]) }
    open func addAnnotations(_ added: [MLNAnnotation]) {
        var list = annotations ?? []
        var views: [MLNAnnotationView] = []
        for annotation in added where !list.contains(where: { $0 === annotation }) {
            list.append(annotation)
            if let view = delegate?.mapView(self, viewFor: annotation) {
                view.annotation = annotation
                annotationViews[ObjectIdentifier(annotation)] = view
                addSubview(view)
                views.append(view)
            }
        }
        annotations = list
        if !views.isEmpty { delegate?.mapView(self, didAdd: views) }
        layoutAnnotationViews()
    }
    open func removeAnnotation(_ annotation: MLNAnnotation) { removeAnnotations([annotation]) }
    open func removeAnnotations(_ removed: [MLNAnnotation]) {
        for annotation in removed {
            annotations?.removeAll { $0 === annotation }
            selectedAnnotations.removeAll { $0 === annotation }
            if let view = annotationViews.removeValue(forKey: ObjectIdentifier(annotation)) {
                view.removeFromSuperview()
                if let identifier = view.reuseIdentifier { reusableViews[identifier, default: []].append(view) }
            }
        }
        if annotations?.isEmpty == true { annotations = nil }
    }
    open func view(for annotation: MLNAnnotation) -> MLNAnnotationView? { annotationViews[ObjectIdentifier(annotation)] }
    open func dequeueReusableAnnotationView(withIdentifier identifier: String) -> MLNAnnotationView? {
        guard let view = reusableViews[identifier]?.popLast() else { return nil }
        view.prepareForReuse()
        return view
    }
    open func dequeueReusableAnnotationImage(withIdentifier identifier: String) -> MLNAnnotationImage? { reusableImages[identifier] }
    open func selectAnnotation(_ annotation: MLNAnnotation, animated: Bool) {
        selectAnnotation(annotation, moveIntoView: false, animateSelection: animated, completionHandler: nil)
    }
    open func selectAnnotation(_ annotation: MLNAnnotation, moveIntoView: Bool, animateSelection: Bool, completionHandler: (() -> Void)?) {
        for other in selectedAnnotations where other !== annotation { deselectAnnotation(other, animated: false) }
        guard !selectedAnnotations.contains(where: { $0 === annotation }) else { completionHandler?(); return }
        selectedAnnotations = [annotation]
        if moveIntoView { setCenter(annotation.coordinate, animated: animateSelection) }
        delegate?.mapView(self, didSelect: annotation)
        if let view = view(for: annotation) {
            view.setSelected(true, animated: animateSelection)
            delegate?.mapView(self, didSelect: view)
        }
        completionHandler?()
    }
    open func deselectAnnotation(_ annotation: MLNAnnotation?, animated: Bool) {
        guard let annotation, selectedAnnotations.contains(where: { $0 === annotation }) else { return }
        selectedAnnotations.removeAll { $0 === annotation }
        delegate?.mapView(self, didDeselect: annotation)
        if let view = view(for: annotation) {
            view.setSelected(false, animated: animated)
            delegate?.mapView(self, didDeselect: view)
        }
    }
    open var visibleAnnotations: [MLNAnnotation]? {
        annotations?.filter { MLNCoordinateInCoordinateBounds($0.coordinate, visibleCoordinateBounds) }
    }

    /// Keeps each annotation view over its coordinate, offset by its center offset.
    private func layoutAnnotationViews() {
        for (_, view) in annotationViews {
            guard let annotation = view.annotation else { continue }
            let point = convert(annotation.coordinate, toPointTo: self)
            view.center = CGPoint(x: point.x + view.centerOffset.dx, y: point.y + view.centerOffset.dy)
        }
    }

    open override func layoutSubviews() {
        super.layoutSubviews()
        layoutAnnotationViews()
    }
    open override func setNeedsDisplay() {
        super.setNeedsDisplay()
        layoutAnnotationViews()
    }

    /// The features drawn at a point, from the named layers. They come from drawing, so there are
    /// none until the map draws with MapLibre's web library.
    open func visibleFeatures(at point: CGPoint, styleLayerIdentifiers: Set<String>? = nil) -> [MLNFeature] { [] }
    open func visibleFeatures(in rect: CGRect, styleLayerIdentifiers: Set<String>? = nil) -> [MLNFeature] { [] }

    // MARK: User location

    private func locatingChanged() {
        if showsUserLocation {
            let location = MLNUserLocation()
            location.isUpdating = true
            userLocation = location
            delegate?.mapViewWillStartLocatingUser(self)
        } else {
            userLocation?.isUpdating = false
            userLocation = nil
            delegate?.mapViewDidStopLocatingUser(self)
        }
    }
    open func setUserTrackingMode(_ mode: MLNUserTrackingMode, animated: Bool, completionHandler: (() -> Void)?) {
        userTrackingMode = mode
        if mode != .none, !showsUserLocation { showsUserLocation = true }
        delegate?.mapView(self, didChange: mode, animated: animated)
        completionHandler?()
    }
    /// Takes a new fix for the user's place, as the location manager reports one.
    open func updateUserLocation(_ location: CLLocation) {
        guard showsUserLocation, let userLocation else { return }
        userLocation.location = location
        delegate?.mapView(self, didUpdate: userLocation)
        if userTrackingMode != .none { setCenter(location.coordinate, animated: true) }
    }
}
