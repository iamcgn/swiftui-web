// MapLibre Native's Metal backend as OscarWeather's custom radar and wind layers use it: the map's
// backend resource and a custom layer's render encoder, which a page never has (no Metal device),
// and simd's matrices through Metal, as Apple's Metal re-exports simd.
#if os(WASI)
import Testing
import MapLibre
import WebMetal

/// A layer drawn as OscarWeather draws its radar: it takes the map's resource when added and
/// draws only when the map hands it an encoder.
private final class RadarLayer: MLNCustomStyleLayer, @unchecked Sendable {
    var device: (any MTLDevice)?
    var drew = false
    override func didMove(to mapView: MLNMapView) {
        let resource = mapView.backendResource()
        device = resource.device
    }
    override func draw(in mapView: MLNMapView, with context: MLNStyleLayerDrawingContext) {
        guard let renderEncoder, let device else { return }
        _ = (renderEncoder, device)
        let planeToClip = simd_double3x3(columns: (SIMD3(1, 0, 0), SIMD3(0, 1, 0), SIMD3(0, 0, 1)))
        drew = planeToClip.columns.0.x == 1
    }
}

@Suite @MainActor struct MapLibreMetalTests {
    @Test func aCustomLayerFindsNoMetalDeviceAndDrawsNothing() {
        let mapView = MLNMapView(frame: .zero)
        let resource = mapView.backendResource()
        #expect(resource.device == nil && resource.commandBuffer == nil && resource.renderPassDescriptor == nil)
        let layer = RadarLayer(identifier: "radar")
        layer.didMove(to: mapView)
        #expect(layer.device == nil && layer.renderEncoder == nil)
        #expect(!layer.drew)
    }
}
#endif
