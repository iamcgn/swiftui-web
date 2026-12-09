// CriticalMaps' annotations and overlays (#703, #665). With the Objective-C runtime SDK the
// coordinate is a C struct, so an annotation can expose it as `@objc dynamic`, and MKAnnotation is
// an `@objc` protocol whose title and subtitle are optional requirements: read through
// `any MKOverlay`, a title keeps the extra layer of optionality Apple's MapKit gives it. Without
// the runtime both stay Swift's, and the same callers read one layer.
import Testing
import CoreLocation
import MapKit
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif

/// Like CriticalMaps' ride annotation: a coordinate and a title, and no subtitle.
private final class RideAnnotation: NSObject, MKAnnotation {
    #if os(WASI) && canImport(ObjectiveC)
    @objc dynamic var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: 52.52, longitude: 13.405) }
    #else
    var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: 52.52, longitude: 13.405) }
    #endif
    var title: String? { "Critical Mass" }
}

@Suite struct MapKitAnnotationTests {
    /// CriticalMaps keeps its privacy zones by the prefix of their overlays' titles.
    @Test func overlaysAreFoundByTheirTitles() {
        let zone = MKCircle(center: CLLocationCoordinate2D(latitude: 52.52, longitude: 13.405), radius: 200)
        zone.title = "privacy-zone-1"
        let route = MKPolyline(coordinates: [CLLocationCoordinate2D(), CLLocationCoordinate2D(latitude: 1, longitude: 1)], count: 2)
        let overlays: [any MKOverlay] = [zone, route]
        #if os(WASI) && canImport(ObjectiveC)
        // CriticalMaps' MapView, unchanged: the coalesced title is still optional.
        let zones = overlays.compactMap { overlay -> (any MKOverlay)? in
            let title = overlay.title ?? ""
            return title?.hasPrefix("privacy-zone-") == true ? overlay : nil
        }
        #else
        let zones = overlays.filter { $0.title?.hasPrefix("privacy-zone-") == true }
        #endif
        #expect(zones.count == 1)
        #expect(zones.first === zone)
    }

    /// An annotation that leaves out the subtitle answers nil for it.
    @Test func anAnnotationMayLeaveOutItsSubtitle() {
        let ride: any MKAnnotation = RideAnnotation()
        #expect(ride.coordinate == CLLocationCoordinate2D(latitude: 52.52, longitude: 13.405))
        #expect(ride.title == "Critical Mass")
        #expect(ride.subtitle == nil)
        let pin: any MKAnnotation = MKPointAnnotation(coordinate: CLLocationCoordinate2D(latitude: 1, longitude: 2), title: "Start")
        #expect(pin.title == "Start")
        #expect(pin.subtitle == nil)
    }

    /// Coordinates compare, hash and round-trip through JSON by latitude and longitude.
    @Test func coordinatesCompareHashAndCode() throws {
        let start = CLLocationCoordinate2D(latitude: 1.5, longitude: -2.25)
        #expect(start == CLLocationCoordinate2DMake(1.5, -2.25))
        #expect(start != CLLocationCoordinate2D(latitude: 1.5, longitude: 2.25))
        #expect(Set([start, start, CLLocationCoordinate2D()]).count == 2)
        #expect(CLLocationCoordinate2D() == CLLocationCoordinate2D(latitude: 0, longitude: 0))
        let data = try JSONEncoder().encode(start)
        let object = try JSONDecoder().decode([String: Double].self, from: data)
        #expect(object == ["latitude": 1.5, "longitude": -2.25])
        #expect(try JSONDecoder().decode(CLLocationCoordinate2D.self, from: data) == start)
        #expect(CLLocationCoordinate2DIsValid(start))
        #expect(!CLLocationCoordinate2DIsValid(kCLLocationCoordinate2DInvalid))
    }
}
