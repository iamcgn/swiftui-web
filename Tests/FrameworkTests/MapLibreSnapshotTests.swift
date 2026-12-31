// MapLibre's map snapshots: the options and coordinate mapping are MapLibre Native's, and on the
// web a snapshot fails after `start` returns (the picture isn't drawn yet), so an app's fallback
// shows rather than waiting for ever.
#if os(WASI)
// WebFoundation, as the module's other wasm tests: the SDK's own Foundation would bring its
// formats beside WebFoundationFormats' and make their names ambiguous for every file here.
import WebFoundation
import Testing
import MapLibre

@Suite struct MapLibreSnapshotTests {
    @Test func snapshotFailsAfterStartReturns() async {
        let camera = MLNMapCamera(lookingAtCenter: CLLocationCoordinate2D(latitude: 52.5, longitude: 13.4), altitude: 1000, pitch: 0, heading: 0)
        let options = MLNMapSnapshotOptions(styleURL: URL(string: "https://example.com/style.json"), camera: camera, size: CGSize(width: 300, height: 200))
        options.zoomLevel = 9
        let snapshotter = MLNMapSnapshotter(options: options)
        var called = false
        let error: (any Error)? = await withCheckedContinuation { done in
            snapshotter.start { snapshot, error in
                #expect(snapshot == nil)
                done.resume(returning: error)
            }
            called = true
            #expect(snapshotter.isLoading)
        }
        #expect(called)
        #expect((error as? NSError)?.domain == "MLNErrorDomain")
        #expect(!snapshotter.isLoading)
    }

    @Test func cancelledSnapshotCallsNothing() async throws {
        let options = MLNMapSnapshotOptions(styleURL: nil, camera: MLNMapCamera(), size: CGSize(width: 10, height: 10))
        let snapshotter = MLNMapSnapshotter(options: options)
        var calls = 0
        snapshotter.start { _, _ in calls += 1 }
        snapshotter.cancel()
        try await Task.sleep(nanoseconds: 50_000_000)
        #expect(calls == 0)
        #expect(!snapshotter.isLoading)
    }
}
#endif
