// Map snapshots and the map projection's scale (GoCycling's ride share card). A snapshot is
// drawn from Apple's map tiles, which a page can't load, so every snapshot fails after the call
// returns with `MKError.serverFailure`, as Apple's does offline; apps fall back to a card with
// no map. The scale functions are the Web Mercator projection's own, and a map view's visible
// map rect is its region on that projection.
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif
import SwiftUI

// MARK: - Projection scale

/// How many map points make one meter at `latitude`.
public func MKMapPointsPerMeterAtLatitude(_ latitude: CLLocationDegrees) -> Double {
    1 / MKMetersPerMapPointAtLatitude(latitude)
}

/// How many meters one map point spans at `latitude`.
public func MKMetersPerMapPointAtLatitude(_ latitude: CLLocationDegrees) -> CLLocationDistance {
    // The equator's length spread over the world's width, shrinking with the latitude's cosine.
    let clamped = max(-85.05112878, min(85.05112878, latitude))
    return 2 * Double.pi * 6_378_137 / MKMapSize.world.width * _cosDegrees(clamped)
}

/// The distance in meters between two map points.
public func MKMetersBetweenMapPoints(_ a: MKMapPoint, _ b: MKMapPoint) -> CLLocationDistance { a.distance(to: b) }

extension MKCoordinateRegion {
    /// The map rect the region covers, centred on its projected centre as a map view shows it:
    /// the latitudes `span` apart whose projected midpoint is the centre's, so a rect made into a
    /// region (`init(_:)` takes the rect's projected midpoint) comes back as the same rect.
    var _mapRect: MKMapRect {
        let limit = 85.05112878
        let delta = min(span.latitudeDelta, 2 * limit)
        let centerY = MKMapPoint(center).y
        func y(_ latitude: Double) -> Double {
            MKMapPoint(CLLocationCoordinate2D(latitude: max(-limit, min(limit, latitude)), longitude: 0)).y
        }
        // The northern edge lies between the centre and a whole span north of it; the midpoint of
        // the two edges' map y falls as the edges move north, so halve the bracket until it closes.
        var low = center.latitude, high = center.latitude + delta
        for _ in 0..<64 {
            let north = (low + high) / 2
            if (y(north) + y(north - delta)) / 2 > centerY { low = north } else { high = north }
        }
        let north = (low + high) / 2
        let top = y(north), bottom = y(north - delta)
        let left = MKMapPoint(CLLocationCoordinate2D(latitude: 0, longitude: center.longitude - span.longitudeDelta / 2)).x
        let right = MKMapPoint(CLLocationCoordinate2D(latitude: 0, longitude: center.longitude + span.longitudeDelta / 2)).x
        return MKMapRect(x: min(left, right), y: min(top, bottom), width: abs(right - left), height: abs(bottom - top))
    }
}

// MARK: - Visible map rect

extension MKMapView {
    /// The part of the map projection the view shows: its region's.
    public var visibleMapRect: MKMapRect {
        get { region._mapRect }
        set { region = MKCoordinateRegion(newValue) }
    }

    /// Shows `mapRect`.
    public func setVisibleMapRect(_ mapRect: MKMapRect, animated: Bool) { visibleMapRect = mapRect }

    /// Shows `mapRect` with room around it: the rect grows by the padding, in the view's points.
    public func setVisibleMapRect(_ mapRect: MKMapRect, edgePadding insets: UIEdgeInsets, animated: Bool) {
        visibleMapRect = _padded(mapRect, by: insets)
    }

    /// The rect the view would show for `mapRect`: the same rect, as the view shows any rect.
    public func mapRectThatFits(_ mapRect: MKMapRect) -> MKMapRect { mapRect }

    /// The rect the view would show for `mapRect` with padding around it.
    public func mapRectThatFits(_ mapRect: MKMapRect, edgePadding insets: UIEdgeInsets) -> MKMapRect {
        _padded(mapRect, by: insets)
    }

    private func _padded(_ mapRect: MKMapRect, by insets: UIEdgeInsets) -> MKMapRect {
        let inner = CGSize(width: bounds.width - insets.left - insets.right, height: bounds.height - insets.top - insets.bottom)
        guard inner.width > 0, inner.height > 0, !mapRect.isNull else { return mapRect }
        // Map points per view point, the larger of the two axes so the whole rect fits.
        let scale = max(mapRect.width / Double(inner.width), mapRect.height / Double(inner.height))
        return MKMapRect(x: mapRect.minX - Double(insets.left) * scale, y: mapRect.minY - Double(insets.top) * scale,
                         width: mapRect.width + Double(insets.left + insets.right) * scale,
                         height: mapRect.height + Double(insets.top + insets.bottom) * scale)
    }
}

// MARK: - Snapshots

/// Makes a picture of a map. A page can't load the map tiles a snapshot is drawn from, so a
/// snapshot fails, after `start` returns, with `MKError.serverFailure`.
open class MKMapSnapshotter: NSObject, @unchecked Sendable {
    /// What to take a picture of, and how.
    open class Options: NSObject, @unchecked Sendable {
        open var region = MKCoordinateRegion()
        open var mapRect: MKMapRect {
            get { region._mapRect }
            set { region = MKCoordinateRegion(newValue) }
        }
        open var camera = MKMapCamera()
        open var size = CGSize(width: 256, height: 256)
        open var scale: CGFloat = 2
        open var mapType: MKMapType = .standard
        open var showsBuildings = true
        open var pointOfInterestFilter: MKPointOfInterestFilter?
        open var preferredConfiguration: MKMapConfiguration = MKStandardMapConfiguration()
        open var traitCollection = UITraitCollection(userInterfaceStyle: .light)
        public override init() { super.init() }
    }

    /// A picture of a map, and where its coordinates fall in it.
    open class Snapshot: NSObject, @unchecked Sendable {
        public let image: UIImage
        public let traitCollection: UITraitCollection
        let mapRect: MKMapRect
        let size: CGSize

        init(image: UIImage, traitCollection: UITraitCollection, mapRect: MKMapRect, size: CGSize) {
            self.image = image
            self.traitCollection = traitCollection
            self.mapRect = mapRect
            self.size = size
            super.init()
        }

        /// Where `coordinate` falls in the picture, in points.
        open func point(for coordinate: CLLocationCoordinate2D) -> CGPoint {
            let point = MKMapPoint(coordinate)
            guard mapRect.width > 0, mapRect.height > 0 else { return .zero }
            return CGPoint(x: (point.x - mapRect.minX) / mapRect.width * Double(size.width),
                           y: (point.y - mapRect.minY) / mapRect.height * Double(size.height))
        }
    }

    public typealias CompletionHandler = (Snapshot?, (any Error)?) -> Void

    public let options: Options
    open private(set) var isLoading = false
    private var generation = 0

    public init(options: Options) {
        self.options = options
        super.init()
    }

    public override convenience init() { self.init(options: Options()) }

    /// Starts the snapshot; the handler hears that it failed, after this returns.
    open func start(completionHandler: @escaping CompletionHandler) { start(with: .main, completionHandler: completionHandler) }

    /// Starts the snapshot, calling the handler on `queue`: with `MKError.serverFailure`, as no
    /// map tiles can be loaded.
    open func start(with queue: DispatchQueue, completionHandler: @escaping CompletionHandler) {
        generation += 1
        isLoading = true
        let token = generation, carried = _Carried((self, completionHandler))
        queue.async {
            let (snapshotter, completion) = carried.value
            guard snapshotter.generation == token, snapshotter.isLoading else { return }
            snapshotter.isLoading = false
            completion(nil, MKError(.serverFailure))
        }
    }

    /// Takes the snapshot: it fails with `MKError.serverFailure`.
    open func start() async throws -> Snapshot {
        throw MKError(.serverFailure)
    }

    /// Stops the snapshot without calling its handler.
    open func cancel() { isLoading = false }
}
