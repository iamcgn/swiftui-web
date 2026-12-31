// MapLibre's web version (decision 0029): GeoJSON read into shapes and features and written back,
// the style as MapLibre style JSON (sources, layers, expressions), and the map view's camera,
// projection, annotations and delegate callbacks. Nothing here loads from the network.
import Testing
import MapLibre

private let collection = Data("""
{"type": "FeatureCollection", "features": [
  {"type": "Feature", "id": 7, "properties": {"name": "Cell A", "peak_mmh": 12.5},
   "geometry": {"type": "Point", "coordinates": [13.4, 52.5]}},
  {"type": "Feature", "properties": {"level": 2},
   "geometry": {"type": "Polygon", "coordinates": [[[13, 52], [14, 52], [14, 53], [13, 52]]]}}
]}
""".utf8)

@MainActor private final class Recorder: @MainActor MLNMapViewDelegate {
    var events: [String] = []
    var styleLayers: [String] = []
    func mapView(_ mapView: MLNMapView, didFinishLoading style: MLNStyle) { styleLayers = style.layers.map(\.identifier) }
    func mapView(_ mapView: MLNMapView, regionWillChangeAnimated animated: Bool) { events.append("will") }
    func mapView(_ mapView: MLNMapView, regionDidChangeAnimated animated: Bool) { events.append("did") }
    func mapView(_ mapView: MLNMapView, viewFor annotation: MLNAnnotation) -> MLNAnnotationView? {
        let view = MLNAnnotationView(reuseIdentifier: "pin")
        view.frame = CGRect(x: 0, y: 0, width: 10, height: 10)
        return view
    }
    func mapView(_ mapView: MLNMapView, didSelect annotation: MLNAnnotation) { events.append("select \(annotation.title ?? "")") }
    func mapView(_ mapView: MLNMapView, didDeselect annotation: MLNAnnotation) { events.append("deselect \(annotation.title ?? "")") }
    func mapViewDidFailLoadingMap(_ mapView: MLNMapView, withError error: Error) { events.append("failed") }
    func mapViewDidBecomeIdle(_ mapView: MLNMapView) { events.append("idle") }
}

/// A map view on a style read from a file, as an app's bundled style loads (no network).
@MainActor private func mapOnFileStyle() throws -> MLNMapView {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("maplibre-style-\(UUID().uuidString).json")
    try Data(#"{"version": 8, "name": "Base", "sources": {}, "layers": [{"id": "background", "type": "background"}]}"#.utf8).write(to: url)
    defer { try? FileManager.default.removeItem(at: url) }
    return MLNMapView(frame: CGRect(x: 0, y: 0, width: 512, height: 512), styleURL: url)
}

@Suite struct MapLibreTests {
    @Test func geoJSONBecomesFeaturesAndBack() throws {
        let shape = try MLNShape(data: collection, encoding: String.Encoding.utf8.rawValue)
        let features = try #require(shape as? MLNShapeCollectionFeature)
        #expect(features.shapes.count == 2)
        let point = try #require(features.shapes[0] as? MLNPointFeature)
        #expect(point.coordinate.latitude == 52.5 && point.coordinate.longitude == 13.4)
        #expect(point.attribute(forKey: "name") as? String == "Cell A" && point.identifier as? Int == 7)
        let polygon = try #require(features.shapes[1] as? MLNPolygonFeature)
        #expect(polygon.pointCount == 4 && polygon.attributes["level"] as? Int == 2)

        let written = features.geoJSONDictionary()
        #expect(written["type"] as? String == "FeatureCollection")
        let first = try #require((written["features"] as? [[String: Any]])?.first)
        #expect((first["geometry"] as? [String: Any])?["type"] as? String == "Point")
        #expect((first["properties"] as? [String: Any])?["peak_mmh"] as? Double == 12.5)
        #expect(throws: (any Error).self) { try MLNShape(data: Data("[]".utf8), encoding: String.Encoding.utf8.rawValue) }
    }

    @Test func theStyleIsWrittenAsStyleJSON() throws {
        let style = MLNStyle(url: nil, json: ["version": 8, "name": "Base", "sources": ["osm": ["type": "raster", "tiles": ["https://tiles.invalid/{z}/{x}/{y}.png"]]],
                                              "layers": [["id": "background", "type": "background"]]])
        #expect(style.name == "Base" && style.layers.map(\.identifier) == ["background"] && style.source(withIdentifier: "osm") != nil)
        let cells = MLNShapeSource(identifier: "cells", shape: try MLNShape(data: collection, encoding: String.Encoding.utf8.rawValue))
        style.addSource(cells)
        let circles = MLNCircleStyleLayer(identifier: "cell-circles", source: cells)
        circles.minimumZoomLevel = 5
        circles.circleRadiusTransition = MLNTransition(duration: 0.5, delay: 0)
        style.insertLayer(circles, below: try #require(style.layer(withIdentifier: "background")))
        let labels = MLNSymbolStyleLayer(identifier: "labels", source: cells)
        labels.isVisible = false
        style.addLayer(labels)
        #expect(style.layers.map(\.identifier) == ["cell-circles", "background", "labels"])

        let json = style.styleJSON()
        let sources = try #require(json["sources"] as? [String: Any])
        #expect((sources["cells"] as? [String: Any])?["type"] as? String == "geojson" && sources["osm"] != nil)
        let layers = try #require(json["layers"] as? [[String: Any]])
        #expect(layers.map { $0["id"] as? String } == ["cell-circles", "background", "labels"])
        #expect(layers[0]["type"] as? String == "circle" && layers[0]["source"] as? String == "cells" && layers[0]["minzoom"] as? Double == 5)
        #expect((layers[0]["paint"] as? [String: Any])?["circle-radius-transition"] != nil)
        #expect((layers[2]["layout"] as? [String: Any])?["visibility"] as? String == "none")
        style.removeLayer(labels)
        #expect(style.layer(withIdentifier: "labels") == nil)
    }

    #if os(WASI)
    /// Expressions as MapLibre writes them in style JSON (NSExpression works on wasm and Apple's
    /// platforms; Linux's Foundation leaves it unimplemented).
    @Test func expressionsBecomeStyleJSON() throws {
        let stepped = NSExpression(forMLNStepping: NSExpression(forKeyPath: "peak_mmh"), from: NSExpression(forConstantValue: 2),
                                   stops: NSExpression(forConstantValue: [5: 4, 20: 8]))
        let json = try #require(stepped.mgl_jsonExpressionObject as? [Any])
        #expect(json.count == 7 && json[0] as? String == "step" && json[3] as? Double == 5 && json[5] as? Double == 20)
        let zoomed = NSExpression(forMLNInterpolating: .zoomLevelVariable, curveType: .linear, parameters: nil,
                                  stops: NSExpression(forConstantValue: [0: 1, 10: 6]))
        let interpolation = try #require(zoomed.mgl_jsonExpressionObject as? [Any])
        #expect(interpolation[0] as? String == "interpolate" && (interpolation[2] as? [String]) == ["zoom"])
        let colour = NSExpression(forConstantValue: UIColor.red).mgl_jsonExpressionObject as? String
        #expect(colour == "rgba(255, 0, 0, 1.0)")
        #expect((NSExpression(forKeyPath: "name").mgl_jsonExpressionObject as? [String]) == ["get", "name"])
        // An offset boxed as iOS apps box it (OscarWeather's arrow icons) is the pair style JSON takes.
        let offset = try #require(NSExpression(forConstantValue: NSValue(cgVector: CGVector(dx: 0, dy: -1.5))).mgl_jsonExpressionObject as? [Any])
        #expect(offset.first as? String == "literal" && (offset.last as? [Double]) == [0, -1.5], "\(offset)")
    }
    #endif

    @Test @MainActor func theCameraProjectsAndTellsTheDelegate() {
        let map = MLNMapView(frame: CGRect(x: 0, y: 0, width: 512, height: 512))
        let recorder = Recorder()
        map.delegate = recorder
        let berlin = CLLocationCoordinate2D(latitude: 52.52, longitude: 13.405)
        map.setCenter(berlin, zoomLevel: 6, animated: false)
        #expect(recorder.events == ["will", "did"])
        #expect(abs(map.zoomLevel - 6) < 1e-9 && abs(map.centerCoordinate.latitude - 52.52) < 1e-9)
        let middle = map.convert(berlin, toPointTo: map)
        #expect(abs(middle.x - 256) < 1e-6 && abs(middle.y - 256) < 1e-6)
        let back = map.convert(CGPoint(x: 300, y: 200), toCoordinateFrom: map)
        let again = map.convert(back, toPointTo: map)
        #expect(abs(again.x - 300) < 1e-6 && abs(again.y - 200) < 1e-6)
        #expect(MLNCoordinateInCoordinateBounds(berlin, map.visibleCoordinateBounds))
        map.zoomLevel = 40
        #expect(map.zoomLevel == map.maximumZoomLevel)
    }

    @Test @MainActor func annotationsGetViewsAndSelection() throws {
        let map = MLNMapView(frame: CGRect(x: 0, y: 0, width: 400, height: 400))
        let recorder = Recorder()
        map.delegate = recorder
        map.setCenter(CLLocationCoordinate2D(latitude: 0, longitude: 0), zoomLevel: 3, animated: false)
        let pin = MLNPointAnnotation()
        pin.coordinate = CLLocationCoordinate2D(latitude: 0, longitude: 0)
        pin.title = "Station"
        map.addAnnotation(pin)
        let view = try #require(map.view(for: pin))
        #expect(abs(view.center.x - 200) < 1e-6 && abs(view.center.y - 200) < 1e-6)
        map.selectAnnotation(pin, animated: false)
        map.deselectAnnotation(pin, animated: false)
        #expect(recorder.events.suffix(2) == ["select Station", "deselect Station"])
        map.removeAnnotation(pin)
        #expect(map.annotations == nil && map.dequeueReusableAnnotationView(withIdentifier: "pin") === view)
    }

    @Test @MainActor func thePageGetsTheCameraAndTheStyleUntilItTakesIt() throws {
        let map = try mapOnFileStyle()
        map.setCenter(CLLocationCoordinate2D(latitude: 52.5, longitude: 13.4), zoomLevel: 7, animated: false)
        guard case .script(let name, let code, let state)? = map._hostElementKind else { Issue.record("no element"); return }
        #expect(name == "maplibre" && code.contains("__swiftuiwebElements.modules.maplibre") && code.contains("integrity"))
        let lines = state.split(separator: "\n", maxSplits: 1).map(String.init)
        #expect(lines.count == 2)
        let camera = try #require(try JSONSerialization.jsonObject(with: Data(lines[0].utf8)) as? [String: Any])
        // JSON numbers come back as integers or doubles, depending on the Foundation.
        func number(_ value: Any?) -> Double? { (value as? Double) ?? (value as? Int).map(Double.init) }
        let center = (camera["center"] as? [Any])?.compactMap(number)
        #expect(number(camera["zoom"]) == 7 && abs((center?.first ?? 0) - 13.4) < 1e-9, "\(camera)")
        let payload = try #require(try JSONSerialization.jsonObject(with: Data(lines[1].utf8)) as? [String: Any])
        #expect((payload["style"] as? [String: Any])?["name"] as? String == "Base" && (payload["images"] as? [String: Any])?.isEmpty == true)
        // Taking this revision drops the style from the state; a change brings it back.
        let revision = try #require(number(camera["styleRevision"]).map { Int($0) })
        map._hostElementReceived(#"{"event":"styled","revision":\#(revision)}"#)
        guard case .script(_, _, let lighter)? = map._hostElementKind else { Issue.record("no element"); return }
        #expect(!lighter.contains("\n"))
        map.style?.addLayer(MLNBackgroundStyleLayer(identifier: "tint"))
        guard case .script(_, _, let restyled)? = map._hostElementKind else { Issue.record("no element"); return }
        #expect(restyled.contains("\n") && restyled.contains("tint"))
        // A new element on the page asks for the style again.
        map._hostElementReceived(#"{"event":"styled","revision":\#(revision + 1)}"#)
        map._hostElementReceived(#"{"event":"restyle"}"#)
        guard case .script(_, _, let again)? = map._hostElementKind else { Issue.record("no element"); return }
        #expect(again.contains("\n"))
        // The style's images go with it, as PNG data URLs.
        let pixel = try #require(Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg=="))
        map.style?.setImage(try #require(UIImage(data: pixel)), forName: "pin")
        guard case .script(_, _, let withImage)? = map._hostElementKind else { Issue.record("no element"); return }
        let imageLine = String(try #require(withImage.split(separator: "\n", maxSplits: 1).last))
        let images = try #require((try JSONSerialization.jsonObject(with: Data(imageLine.utf8)) as? [String: Any])?["images"] as? [String: Any])
        #expect(((images["pin"] as? [String: Any])?["url"] as? String)?.hasPrefix("data:image/png;base64,iVBOR") == true)
    }

    #if os(WASI)  // NSExpression: Linux's Foundation leaves it unimplemented.
    /// A value JSON has no form for (NaN, a Float) doesn't keep the whole style from the page:
    /// OscarWeather's style reached the page as the camera alone, so its radar layer never joined.
    @Test @MainActor func aStyleWithValuesJSONCantHoldStillGoesToThePage() throws {
        let map = try mapOnFileStyle()
        let tint = MLNBackgroundStyleLayer(identifier: "tint")
        tint.backgroundOpacity = NSExpression(forConstantValue: Double.nan)
        map.style?.addLayer(tint)
        let dim = MLNBackgroundStyleLayer(identifier: "dim")
        dim.backgroundOpacity = NSExpression(forConstantValue: Float(0.25))
        map.style?.addLayer(dim)
        guard case .script(_, _, let state)? = map._hostElementKind else { Issue.record("no element"); return }
        let lines = state.split(separator: "\n", maxSplits: 1).map(String.init)
        try #require(lines.count == 2)
        let payload = try #require(try JSONSerialization.jsonObject(with: Data(lines[1].utf8)) as? [String: Any])
        let layers = try #require((payload["style"] as? [String: Any])?["layers"] as? [[String: Any]])
        let ids = layers.compactMap { $0["id"] as? String }
        #expect(ids.contains("tint") && ids.contains("dim"), "\(ids)")
        let dimPaint = layers.first { $0["id"] as? String == "dim" }?["paint"] as? [String: Any]
        let opacity = (dimPaint?["background-opacity"] as? Double) ?? (dimPaint?["background-opacity"] as? Int).map(Double.init)
        #expect(opacity == 0.25, "\(String(describing: dimPaint))")
    }
    #endif

    @Test @MainActor func thePageReportsDrawingAndFailures() throws {
        let map = try mapOnFileStyle()
        let recorder = Recorder()
        map.delegate = recorder
        map._hostElementReceived(#"{"event":"idle"}"#)
        map._hostElementReceived(#"{"event":"error","message":"tiles"}"#)
        map._hostElementReceived("not json")
        #expect(recorder.events == ["idle", "failed"])
    }

    @Test @MainActor func gesturesMoveTheCameraUnderTheFinger() throws {
        let map = try mapOnFileStyle()
        let recorder = Recorder()
        map.setCenter(CLLocationCoordinate2D(latitude: 40, longitude: -3.7), zoomLevel: 5, animated: false)
        map.delegate = recorder
        let point = CGPoint(x: 300, y: 200)
        let under = map.convert(point, toCoordinateFrom: map)
        map.pan(by: CGPoint(x: -40, y: 25))
        let moved = map.convert(under, toPointTo: map)
        #expect(abs(moved.x - 260) < 1e-6 && abs(moved.y - 225) < 1e-6)
        let anchor = map.convert(point, toCoordinateFrom: map)
        map.zoomIn(around: point)
        #expect(abs(map.zoomLevel - 6) < 1e-9)
        let still = map.convert(anchor, toPointTo: map)
        #expect(abs(still.x - point.x) < 1e-6 && abs(still.y - point.y) < 1e-6)
        #expect(recorder.events.allSatisfy { $0 == "will" || $0 == "did" } && !recorder.events.isEmpty)
    }

    /// A layer the app draws itself, as OscarWeather's radar and wind layers do with Metal.
    final class CountingLayer: MLNCustomStyleLayer, @unchecked Sendable {
        var draws = 0
        override func draw(in mapView: MLNMapView, with context: MLNStyleLayerDrawingContext) { draws += 1 }
    }

    @Test @MainActor func aCustomLayerIsLeftOutAndTheMapStillDraws() throws {
        let map = try mapOnFileStyle()
        let radar = CountingLayer(identifier: "radar")
        map.style?.addLayer(radar)
        radar.setNeedsDisplay()
        guard case .script(_, _, let state)? = map._hostElementKind else { Issue.record("no element"); return }
        let payload = String(try #require(state.split(separator: "\n", maxSplits: 1).last))
        let style = try #require((try JSONSerialization.jsonObject(with: Data(payload.utf8)) as? [String: Any])?["style"] as? [String: Any])
        #expect((style["layers"] as? [[String: Any]])?.compactMap { $0["id"] as? String } == ["background"])
        #expect(radar.draws == 0 && map.style?.layer(withIdentifier: "radar") === radar)
    }
}
