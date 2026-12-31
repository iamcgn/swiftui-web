// MapLibre's map snapshots (OscarWeather's widget basemaps): the options and coordinate mapping
// are MapLibre Native's, and on the web a snapshot fails after `start` returns (the picture isn't
// drawn yet), so an app's fallback shows rather than waiting for ever. Here, not in
// FrameworkTests, as the main queue drains in this runner.
import Testing
import SwiftUI
import MapLibre
#if !os(WASI)
import Foundation
#endif

@Suite @MainActor struct MapLibreSnapshotTests {
    @Test func aSnapshotFailsAfterStartReturns() async {
        let camera = MLNMapCamera(lookingAtCenter: CLLocationCoordinate2D(latitude: 52.5, longitude: 13.4), altitude: 1000, pitch: 0, heading: 0)
        let options = MLNMapSnapshotOptions(styleURL: URL(string: "https://example.com/style.json"), camera: camera, size: CGSize(width: 300, height: 200))
        options.zoomLevel = 9
        let snapshotter = MLNMapSnapshotter(options: options)
        var returned = false
        let domain: String? = await withCheckedContinuation { continuation in
            snapshotter.start { snapshot, error in
                #expect(snapshot == nil)
                #expect(returned)
                continuation.resume(returning: (error as? NSError)?.domain)
            }
            returned = true
            #expect(snapshotter.isLoading)
        }
        #expect(domain == "MLNErrorDomain")
        #expect(!snapshotter.isLoading)
    }

    @Test func aCancelledSnapshotCallsNothing() async {
        let options = MLNMapSnapshotOptions(styleURL: nil, camera: MLNMapCamera(), size: CGSize(width: 10, height: 10))
        let cancelled = MLNMapSnapshotter(options: options)
        var calls = 0
        cancelled.start { _, _ in calls += 1 }
        cancelled.cancel()
        #expect(!cancelled.isLoading)
        // A second snapshot started after it on the same queue answers first-in, first-out: once
        // it has, the cancelled one's turn has passed too.
        let after = MLNMapSnapshotter(options: options)
        await withCheckedContinuation { continuation in after.start { _, _ in continuation.resume() } }
        #expect(calls == 0)
    }
}
