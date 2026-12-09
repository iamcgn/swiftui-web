// MKMapView for UIKit code and `UIViewRepresentable` wrappers: it keeps the camera, map type and
// annotations apps set and read back, and paints a plain land-coloured backdrop. Tiles and
// annotation views are not drawn yet (SwiftUI's `Map` draws them); recorded as approximate.
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif
import SwiftUI

#if os(WASI) && canImport(ObjectiveC)
/// An object that provides map-related data to a map view: an `@objc` protocol with the
/// Objective-C runtime, as MapKit's is, so its title and subtitle are optional requirements.
/// Reading one through `any MKAnnotation` or `any MKOverlay` adds a layer of optionality, which
/// callers written for Apple's MapKit count on (CriticalMaps' `let title = overlay.title ?? ""`
/// then `title?.hasPrefix(…)`), and the coordinate is a C struct an `@objc dynamic` property can
/// return.
@objc public protocol MKAnnotation: NSObjectProtocol {
    var coordinate: CLLocationCoordinate2D { get }
    @objc optional var title: String? { get }
    @objc optional var subtitle: String? { get }
    @objc optional func setCoordinate(_ newCoordinate: CLLocationCoordinate2D)
}
#else
/// An object that provides map-related data to a map view.
public protocol MKAnnotation: AnyObject, NSObjectProtocol {
    var coordinate: CLLocationCoordinate2D { get }
    var title: String? { get }
    var subtitle: String? { get }
}

extension MKAnnotation {
    public var title: String? { nil }
    public var subtitle: String? { nil }
}
#endif

/// An annotation at a point, with a title and subtitle.
open class MKPointAnnotation: NSObject, MKAnnotation {
    open var coordinate: CLLocationCoordinate2D
    open var title: String?
    open var subtitle: String?
    public override init() {
        coordinate = CLLocationCoordinate2D()
        super.init()
    }
    public init(coordinate: CLLocationCoordinate2D, title: String? = nil, subtitle: String? = nil) {
        self.coordinate = coordinate
        self.title = title
        self.subtitle = subtitle
        super.init()
    }
}

/// The type of map to display.
public enum MKMapType: UInt, Sendable {
    case standard = 0, satellite, hybrid, satelliteFlyover, hybridFlyover, mutedStandard
}

/// The view that presents an annotation on the map.
@preconcurrency @MainActor
open class MKAnnotationView: UIView {
    public required init?(coder: NSCoder) { return nil }
    open var annotation: MKAnnotation?
    open private(set) var reuseIdentifier: String?
    open var image: UIImage?
    open var canShowCallout = false
    open var isDraggable = false
    open var centerOffset = CGPoint.zero
    open var leftCalloutAccessoryView: UIView?
    open var rightCalloutAccessoryView: UIView?
    open var detailCalloutAccessoryView: UIView?
    open var clusteringIdentifier: String?
    open var calloutOffset = CGPoint.zero
    open var isEnabled = true
    open var isSelected = false
    open var zPriority = MKAnnotationViewZPriority.defaultUnselected
    open var selectedZPriority = MKAnnotationViewZPriority.defaultSelected
    open var displayPriority = MKFeatureDisplayPriority.required
    open var collisionMode = MKAnnotationViewCollisionMode.rectangle
    open var dragState = MKAnnotationView.DragState.none
    public init(annotation: MKAnnotation?, reuseIdentifier: String?) {
        self.annotation = annotation
        self.reuseIdentifier = reuseIdentifier
        super.init(frame: .zero)
    }
    public override init(frame: CGRect) { super.init(frame: frame) }
    open func prepareForReuse() {}
    /// Called before the view is shown, after its annotation is set; subclasses set up their look here.
    open func prepareForDisplay() {}
    open func setSelected(_ selected: Bool, animated: Bool) { isSelected = selected }
    open func setDragState(_ newDragState: MKAnnotationView.DragState, animated: Bool) { dragState = newDragState }

    /// Where a drag of the view stands.
    public enum DragState: UInt, Sendable {
        case none = 0, starting, dragging, canceling, ending
    }
}

/// How strongly an annotation view asks to be shown when it collides with others.
public struct MKFeatureDisplayPriority: RawRepresentable, Hashable, Comparable, Sendable {
    public let rawValue: Float
    public init(rawValue: Float) { self.rawValue = rawValue }
    public init(_ rawValue: Float) { self.rawValue = rawValue }
    public static let required = MKFeatureDisplayPriority(1000)
    public static let defaultHigh = MKFeatureDisplayPriority(750)
    public static let defaultLow = MKFeatureDisplayPriority(250)
    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
}

/// The shape an annotation view uses when deciding whether it collides with another.
public enum MKAnnotationViewCollisionMode: Int, Sendable {
    case rectangle = 0, circle, none
}

/// Whether a marker shows its title or subtitle.
public enum MKFeatureVisibility: Int, Sendable {
    case adaptive = 0, hidden, visible
}

/// Where an annotation view sits among the others, higher in front.
public struct MKAnnotationViewZPriority: RawRepresentable, Hashable, Comparable, Sendable {
    public let rawValue: Float
    public init(rawValue: Float) { self.rawValue = rawValue }
    public init(_ rawValue: Float) { self.rawValue = rawValue }
    public static let max = MKAnnotationViewZPriority(1000)
    public static let defaultSelected = MKAnnotationViewZPriority(1000)
    public static let defaultUnselected = MKAnnotationViewZPriority(500)
    public static let min = MKAnnotationViewZPriority(0)
    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
}

/// An annotation view drawn as a balloon marker.
@preconcurrency @MainActor
open class MKMarkerAnnotationView: MKAnnotationView {
    public required init?(coder: NSCoder) { return nil }
    open var markerTintColor: UIColor?
    open var glyphTintColor: UIColor?
    open var glyphText: String?
    open var glyphImage: UIImage?
    open var selectedGlyphImage: UIImage?
    open var animatesWhenAdded = false
    open var titleVisibility = MKFeatureVisibility.adaptive
    open var subtitleVisibility = MKFeatureVisibility.adaptive
    public override init(annotation: MKAnnotation?, reuseIdentifier: String?) {
        super.init(annotation: annotation, reuseIdentifier: reuseIdentifier)
    }
    public override init(frame: CGRect) { super.init(frame: frame) }
}

/// Methods a map view calls on its delegate; each has a do-nothing default.
@MainActor
public protocol MKMapViewDelegate: AnyObject {
    func mapView(_ mapView: MKMapView, regionWillChangeAnimated animated: Bool)
    func mapView(_ mapView: MKMapView, regionDidChangeAnimated animated: Bool)
    func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView?
    func mapView(_ mapView: MKMapView, didSelect view: MKAnnotationView)
    func mapView(_ mapView: MKMapView, didDeselect view: MKAnnotationView)
    func mapViewDidChangeVisibleRegion(_ mapView: MKMapView)
    func mapView(_ mapView: MKMapView, rendererFor overlay: any MKOverlay) -> MKOverlayRenderer
    func mapView(_ mapView: MKMapView, didChange mode: MKUserTrackingMode, animated: Bool)
}

extension MKMapViewDelegate {
    public func mapView(_ mapView: MKMapView, regionWillChangeAnimated animated: Bool) {}
    public func mapView(_ mapView: MKMapView, regionDidChangeAnimated animated: Bool) {}
    public func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? { nil }
    public func mapView(_ mapView: MKMapView, didSelect view: MKAnnotationView) {}
    public func mapView(_ mapView: MKMapView, didDeselect view: MKAnnotationView) {}
    public func mapViewDidChangeVisibleRegion(_ mapView: MKMapView) {}
    public func mapView(_ mapView: MKMapView, rendererFor overlay: any MKOverlay) -> MKOverlayRenderer {
        MKOverlayRenderer(overlay: overlay)
    }
    public func mapView(_ mapView: MKMapView, didChange mode: MKUserTrackingMode, animated: Bool) {}
}

/// An embeddable map interface, similar to the one that the Maps app provides.
@preconcurrency @MainActor
open class MKMapView: UIView {
    public required init?(coder: NSCoder) { return nil }

    open weak var delegate: MKMapViewDelegate?
    open var mapType: MKMapType = .standard
    open var showsUserLocation = false
    open var showsCompass = true
    open var showsScale = false
    open var showsTraffic = false
    open var showsBuildings = true
    open var isZoomEnabled = true
    open var isScrollEnabled = true
    open var isRotateEnabled = true
    open var isPitchEnabled = true
    open private(set) var annotations: [MKAnnotation] = []
    /// The annotation for the device's location, which the map shows when `showsUserLocation` is on.
    public let userLocation = MKUserLocation()
    open var isUserLocationVisible: Bool { showsUserLocation && userLocation.location != nil }
    /// The part of the view annotations are drawn in: the whole view.
    open var annotationVisibleRect: CGRect { bounds }
    /// The overlays on the map, lowest first.
    open private(set) var overlays: [any MKOverlay] = []
    private var overlayLevels: [ObjectIdentifier: MKOverlayLevel] = [:]
    private var overlayRenderers: [ObjectIdentifier: MKOverlayRenderer] = [:]
    /// How the map follows the user's location; setting it tells the delegate.
    open var userTrackingMode: MKUserTrackingMode = .none {
        didSet { delegate?.mapView(self, didChange: userTrackingMode, animated: false) }
    }
    open var selectedAnnotations: [MKAnnotation] = []

    /// The area the map shows; setting it tells the delegate the region changed.
    open var region = MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 37.33, longitude: -122.03),
                                         span: MKCoordinateSpan(latitudeDelta: 0.2, longitudeDelta: 0.2)) {
        didSet {
            delegate?.mapView(self, regionDidChangeAnimated: false)
            delegate?.mapViewDidChangeVisibleRegion(self)
        }
    }
    open var centerCoordinate: CLLocationCoordinate2D {
        get { region.center }
        set { region.center = newValue }
    }

    /// How the map should be drawn (iOS 16); kept as set, the backdrop doesn't change with it yet.
    open var preferredConfiguration: MKMapConfiguration = MKStandardMapConfiguration()
    /// The points of interest the map shows.
    open var pointOfInterestFilter: MKPointOfInterestFilter?
    private var cameraPitch: CGFloat = 0
    private var cameraHeading: CLLocationDirection = 0

    /// The camera the map is seen through: its centre and distance follow the region, and setting
    /// it moves the region there (the distance spans the map's height).
    open var camera: MKMapCamera {
        get {
            let camera = MKMapCamera(_region: region)
            camera.pitch = cameraPitch
            camera.heading = cameraHeading
            return camera
        }
        set {
            cameraPitch = newValue.pitch
            cameraHeading = newValue.heading
            let distance = newValue.centerCoordinateDistance
            let aspect = bounds.height > 0 ? Double(bounds.width / bounds.height) : 1
            region = MKCoordinateRegion(center: newValue.centerCoordinate, latitudinalMeters: distance,
                                        longitudinalMeters: distance * aspect)
        }
    }

    open func setCamera(_ camera: MKMapCamera, animated: Bool) { self.camera = camera }

    public override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = UIColor(red: 242 / 255, green: 239 / 255, blue: 233 / 255, alpha: 1)
    }

    open func setRegion(_ region: MKCoordinateRegion, animated: Bool) { self.region = region }
    open func setCenter(_ coordinate: CLLocationCoordinate2D, animated: Bool) { centerCoordinate = coordinate }
    open func regionThatFits(_ region: MKCoordinateRegion) -> MKCoordinateRegion { region }

    /// The coordinate under a point in `view` (the map itself when nil): the region is laid
    /// across the bounds, north at the top, longitude and latitude growing evenly with x and y.
    open func convert(_ point: CGPoint, toCoordinateFrom view: UIView?) -> CLLocationCoordinate2D {
        let local = view.map { $0 === self ? point : convert(point, from: $0 as UIView?) } ?? point
        let width = Double(bounds.width), height = Double(bounds.height)
        let fx = width > 0 ? Double(local.x - bounds.minX) / width : 0.5
        let fy = height > 0 ? Double(local.y - bounds.minY) / height : 0.5
        return CLLocationCoordinate2D(latitude: region.center.latitude + region.span.latitudeDelta * (0.5 - fy),
                                      longitude: region.center.longitude + region.span.longitudeDelta * (fx - 0.5))
    }

    /// The point in `view` (the map itself when nil) where a coordinate is drawn.
    open func convert(_ coordinate: CLLocationCoordinate2D, toPointTo view: UIView?) -> CGPoint {
        let span = region.span
        let fx = span.longitudeDelta > 0 ? (coordinate.longitude - region.center.longitude) / span.longitudeDelta + 0.5 : 0.5
        let fy = span.latitudeDelta > 0 ? 0.5 - (coordinate.latitude - region.center.latitude) / span.latitudeDelta : 0.5
        let local = CGPoint(x: bounds.minX + CGFloat(fx) * bounds.width, y: bounds.minY + CGFloat(fy) * bounds.height)
        return view.map { $0 === self ? local : convert(local, to: $0 as UIView?) } ?? local
    }

    /// The region a rectangle in `view` (the map itself when nil) covers.
    open func convert(_ rect: CGRect, toRegionFrom view: UIView?) -> MKCoordinateRegion {
        let topLeft = convert(CGPoint(x: rect.minX, y: rect.minY), toCoordinateFrom: view)
        let bottomRight = convert(CGPoint(x: rect.maxX, y: rect.maxY), toCoordinateFrom: view)
        return MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: (topLeft.latitude + bottomRight.latitude) / 2,
                                           longitude: (topLeft.longitude + bottomRight.longitude) / 2),
            span: MKCoordinateSpan(latitudeDelta: abs(topLeft.latitude - bottomRight.latitude),
                                   longitudeDelta: abs(bottomRight.longitude - topLeft.longitude)))
    }

    /// The rectangle in `view` (the map itself when nil) a region covers.
    open func convert(_ region: MKCoordinateRegion, toRectTo view: UIView?) -> CGRect {
        let half = (region.span.latitudeDelta / 2, region.span.longitudeDelta / 2)
        let topLeft = convert(CLLocationCoordinate2D(latitude: region.center.latitude + half.0, longitude: region.center.longitude - half.1), toPointTo: view)
        let bottomRight = convert(CLLocationCoordinate2D(latitude: region.center.latitude - half.0, longitude: region.center.longitude + half.1), toPointTo: view)
        return CGRect(x: min(topLeft.x, bottomRight.x), y: min(topLeft.y, bottomRight.y),
                      width: abs(bottomRight.x - topLeft.x), height: abs(bottomRight.y - topLeft.y))
    }

    open func setUserTrackingMode(_ mode: MKUserTrackingMode, animated: Bool) { userTrackingMode = mode }

    open func addOverlay(_ overlay: any MKOverlay) { addOverlay(overlay, level: .aboveLabels) }
    open func addOverlay(_ overlay: any MKOverlay, level: MKOverlayLevel) {
        overlays.append(overlay)
        overlayLevels[ObjectIdentifier(overlay)] = level
    }
    open func addOverlays(_ overlays: [any MKOverlay]) { for overlay in overlays { addOverlay(overlay) } }
    open func addOverlays(_ overlays: [any MKOverlay], level: MKOverlayLevel) {
        for overlay in overlays { addOverlay(overlay, level: level) }
    }
    open func insertOverlay(_ overlay: any MKOverlay, at index: Int) {
        overlays.insert(overlay, at: min(max(index, 0), overlays.count))
        overlayLevels[ObjectIdentifier(overlay)] = .aboveLabels
    }
    open func removeOverlay(_ overlay: any MKOverlay) {
        overlays.removeAll { $0 === overlay }
        overlayLevels[ObjectIdentifier(overlay)] = nil
        overlayRenderers[ObjectIdentifier(overlay)] = nil
    }
    open func removeOverlays(_ overlays: [any MKOverlay]) { for overlay in overlays { removeOverlay(overlay) } }
    open func overlays(in level: MKOverlayLevel) -> [any MKOverlay] {
        overlays.filter { overlayLevels[ObjectIdentifier($0)] == level }
    }
    /// The renderer the delegate made for an overlay on the map, asked for once.
    open func renderer(for overlay: any MKOverlay) -> MKOverlayRenderer? {
        guard overlays.contains(where: { $0 === overlay }) else { return nil }
        let key = ObjectIdentifier(overlay)
        if let renderer = overlayRenderers[key] { return renderer }
        let renderer = delegate?.mapView(self, rendererFor: overlay) ?? MKOverlayRenderer(overlay: overlay)
        overlayRenderers[key] = renderer
        return renderer
    }

    open func addAnnotation(_ annotation: MKAnnotation) { annotations.append(annotation) }
    open func addAnnotations(_ annotations: [MKAnnotation]) { self.annotations += annotations }
    open func removeAnnotation(_ annotation: MKAnnotation) { annotations.removeAll { $0 === annotation } }
    open func removeAnnotations(_ annotations: [MKAnnotation]) {
        for annotation in annotations { removeAnnotation(annotation) }
    }
    open func selectAnnotation(_ annotation: MKAnnotation, animated: Bool) { selectedAnnotations = [annotation] }
    open func deselectAnnotation(_ annotation: MKAnnotation?, animated: Bool) {
        selectedAnnotations.removeAll { $0 === annotation }
    }
    /// The annotations whose coordinates lie in `mapRect`, each as the object the app added.
    open func annotations(in mapRect: MKMapRect) -> Set<AnyHashable> {
        var found = Set<AnyHashable>()
        for annotation in annotations where mapRect.contains(MKMapPoint(annotation.coordinate)) {
            if let object = annotation as? NSObject { found.insert(AnyHashable(object)) }
        }
        return found
    }
    open func showAnnotations(_ annotations: [MKAnnotation], animated: Bool) {
        guard let first = annotations.first else { return }
        var minLat = first.coordinate.latitude, maxLat = minLat
        var minLon = first.coordinate.longitude, maxLon = minLon
        for annotation in annotations.dropFirst() {
            minLat = min(minLat, annotation.coordinate.latitude); maxLat = max(maxLat, annotation.coordinate.latitude)
            minLon = min(minLon, annotation.coordinate.longitude); maxLon = max(maxLon, annotation.coordinate.longitude)
        }
        region = MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: (minLat + maxLat) / 2, longitude: (minLon + maxLon) / 2),
                                    span: MKCoordinateSpan(latitudeDelta: max(0.01, (maxLat - minLat) * 1.2), longitudeDelta: max(0.01, (maxLon - minLon) * 1.2)))
    }

    /// Registration is accepted; dequeuing with an annotation makes a marker view each time.
    open func register(_ viewClass: AnyClass?, forAnnotationViewWithReuseIdentifier identifier: String) {}
    open func dequeueReusableAnnotationView(withIdentifier identifier: String) -> MKAnnotationView? { nil }
    open func dequeueReusableAnnotationView(withIdentifier identifier: String, for annotation: MKAnnotation) -> MKAnnotationView {
        MKMarkerAnnotationView(annotation: annotation, reuseIdentifier: identifier)
    }
    open func view(for annotation: MKAnnotation) -> MKAnnotationView? { nil }
}
