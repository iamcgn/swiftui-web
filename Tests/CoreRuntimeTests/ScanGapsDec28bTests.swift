// The rest of what the Dec 28 app scan found missing in OscarWeather: polygon features made from a
// coordinate buffer, a feature collection's shapes typed as features, a map delegate that keeps its
// own isolation, and Sentry's view tracing.
import Testing
import SwiftUI
import MapLibre
import SentrySwiftUI

/// A coordinator as OscarWeather writes one: not main-actor isolated, so a Sendable closure can
/// read and change its state. It only compiles if MLNMapViewDelegate carries no actor.
private final class NonisolatedCoordinator: MLNMapViewDelegate, @unchecked Sendable {
    var isMapInteractionActive = true
    var ended = 0
    func endInteraction() { ended += 1 }
    func scheduleEnd() -> @Sendable () -> Void {
        { [self] in
            if self.isMapInteractionActive {
                self.isMapInteractionActive = false
                self.endInteraction()
            }
        }
    }
}

#if !os(WASI)
@Suite @MainActor struct ScanGapsDec28bTests {
    /// OscarWeather's storm cells build polygons from a coordinate array passed by pointer.
    @Test func aPolygonFeatureTakesACoordinateBufferAndCount() {
        var ring = [CLLocationCoordinate2D(latitude: 1, longitude: 2), CLLocationCoordinate2D(latitude: 3, longitude: 4),
                    CLLocationCoordinate2D(latitude: 5, longitude: 6)]
        let polygon = MLNPolygonFeature(coordinates: &ring, count: UInt(ring.count), interiorPolygons: nil)
        #expect(polygon.pointCount == 3 && polygon.coordinates[2].longitude == 6 && polygon.interiorPolygons == nil)
    }

    /// OscarWeather's warning polygons put a collection's shapes straight into a list of features.
    @Test func aFeatureCollectionsShapesAreFeatures() throws {
        let json = #"{"type":"FeatureCollection","features":[{"type":"Feature","id":7,"properties":{"kind":"warning"},"geometry":{"type":"Polygon","coordinates":[[[0,0],[1,0],[1,1],[0,0]]]}}]}"#
        let shape = try MLNShape(data: Data(json.utf8), encoding: String.Encoding.utf8.rawValue)
        let collection = try #require(shape as? MLNShapeCollectionFeature)
        var buckets: [[MLNFeature]] = [[]]
        for feature in collection.shapes { buckets[0].append(feature) }
        #expect(buckets[0].count == 1 && buckets[0][0].attribute(forKey: "kind") as? String == "warning")
        let geometries = try MLNShape(data: Data(#"{"type":"GeometryCollection","geometries":[{"type":"Point","coordinates":[1,2]}]}"#.utf8),
                                      encoding: String.Encoding.utf8.rawValue)
        #expect((geometries as? MLNShapeCollection)?.shapes.count == 1)
    }

    @Test func aNonisolatedDelegateRunsFromASendableClosure() {
        let coordinator = NonisolatedCoordinator()
        let map = MLNMapView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        map.delegate = coordinator
        coordinator.scheduleEnd()()
        #expect(!coordinator.isMapInteractionActive && coordinator.ended == 1)
        #expect(coordinator.mapView(map, shouldChangeFrom: map.camera, to: map.camera))
    }

    /// OscarWeather traces its root view.
    @Test func sentryTraceDrawsTheViewAsItIs() {
        let traced = Text("Root").sentryTrace("RootTabView")
        let waited = Text("Root").sentryTrace(waitForFullDisplay: true)
        #expect(String(describing: type(of: traced)) == "Text" && String(describing: type(of: waited)) == "Text")
    }
}
#endif
