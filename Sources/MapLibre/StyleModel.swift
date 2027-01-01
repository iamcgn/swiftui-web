// MapLibre's style object, its custom layers and the style JSON the map draws from.
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif
@_exported import CoreLocation
@_exported import UIKit
#if os(WASI)
import WebCoreData
#endif

/// A 4×4 matrix, as a custom layer's projection.
public struct MLNMatrix4: Equatable, Sendable {
    public var m00 = 1.0, m01 = 0.0, m02 = 0.0, m03 = 0.0
    public var m10 = 0.0, m11 = 1.0, m12 = 0.0, m13 = 0.0
    public var m20 = 0.0, m21 = 0.0, m22 = 1.0, m23 = 0.0
    public var m30 = 0.0, m31 = 0.0, m32 = 0.0, m33 = 1.0
    public init() {}
}

/// What a custom layer draws with: the map's size and camera for this frame.
public struct MLNStyleLayerDrawingContext: Sendable {
    public var size: CGSize
    public var centerCoordinate: CLLocationCoordinate2D
    public var zoomLevel: Double
    public var direction: CLLocationDirection
    public var pitch: CGFloat
    public var fieldOfView: CGFloat
    public var projectionMatrix: MLNMatrix4
    public init(size: CGSize, centerCoordinate: CLLocationCoordinate2D, zoomLevel: Double, direction: CLLocationDirection,
                pitch: CGFloat, fieldOfView: CGFloat, projectionMatrix: MLNMatrix4) {
        self.size = size
        self.centerCoordinate = centerCoordinate
        self.zoomLevel = zoomLevel
        self.direction = direction
        self.pitch = pitch
        self.fieldOfView = fieldOfView
        self.projectionMatrix = projectionMatrix
    }
}

/// A layer the app draws itself, frame by frame.
open class MLNCustomStyleLayer: MLNStyleLayer, @unchecked Sendable {
    /// The style the layer is in, while it's in one.
    public internal(set) weak var style: MLNStyle?
    public override init(identifier: String) { super.init(identifier: identifier) }
    open override var styleType: String { "custom" }
    open func didMove(to mapView: MLNMapView) {}
    open func willMove(from mapView: MLNMapView) {}
    open func draw(in mapView: MLNMapView, with context: MLNStyleLayerDrawingContext) {}
    /// Asks the map to draw the layer again.
    open func setNeedsDisplay() { style?.mapView?.customLayerNeedsDisplay() }
}

/// The map's style: its sources, layers in drawing order, and images.
open class MLNStyle: NSObject, @unchecked Sendable {
    public internal(set) var name: String?
    public internal(set) var url: URL?
    public private(set) var sources: Set<MLNSource> = []
    public private(set) var layers: [MLNStyleLayer] = []
    private var images: [String: UIImage] = [:]
    open var transition = MLNTransition(duration: 0.3, delay: 0)
    /// The parts of the style JSON this model doesn't hold (glyphs, sprite, light, terrain).
    var rest: [String: Any] = [:]
    weak var mapView: MLNMapView?

    package init(url: URL?, json: [String: Any]?) {
        self.url = url
        super.init()
        guard let json else { return }
        name = json["name"] as? String
        for (identifier, value) in json["sources"] as? [String: Any] ?? [:] {
            sources.insert(MLNStyleJSONSource(identifier: identifier, json: value as? [String: Any] ?? [:]))
        }
        for value in json["layers"] as? [[String: Any]] ?? [] {
            if let identifier = value["id"] as? String { layers.append(MLNStyleJSONLayer(identifier: identifier, json: value)) }
        }
        rest = json.filter { !["sources", "layers", "name"].contains($0.key) }
    }

    public func source(withIdentifier identifier: String) -> MLNSource? { sources.first { $0.identifier == identifier } }
    public func layer(withIdentifier identifier: String) -> MLNStyleLayer? { layers.first { $0.identifier == identifier } }

    public func addSource(_ source: MLNSource) {
        guard self.source(withIdentifier: source.identifier) == nil else { return }
        sources.insert(source)
        (source as? MLNShapeSource)?.didChange = { [weak self] in self?.changed() }
        changed()
    }
    public func removeSource(_ source: MLNSource) {
        sources.remove(source)
        changed()
    }
    public func addLayer(_ layer: MLNStyleLayer) { insert(layer, at: layers.count) }
    public func insertLayer(_ layer: MLNStyleLayer, at index: UInt) { insert(layer, at: Int(index)) }
    public func insertLayer(_ layer: MLNStyleLayer, below sibling: MLNStyleLayer) {
        insert(layer, at: layers.firstIndex(of: sibling) ?? 0)
    }
    public func insertLayer(_ layer: MLNStyleLayer, above sibling: MLNStyleLayer) {
        insert(layer, at: layers.firstIndex(of: sibling).map { $0 + 1 } ?? layers.count)
    }
    public func removeLayer(_ layer: MLNStyleLayer) {
        guard let index = layers.firstIndex(of: layer) else { return }
        layers.remove(at: index)
        layer.didChange = nil
        if let custom = layer as? MLNCustomStyleLayer, let mapView {
            custom.willMove(from: mapView)
            custom.style = nil
        }
        if layer is MLNCustomStyleLayer { _MLNDebug.log("custom layer \(layer.identifier) removed") }
        changed()
    }
    private func insert(_ layer: MLNStyleLayer, at index: Int) {
        guard self.layer(withIdentifier: layer.identifier) == nil else { return }
        layers.insert(layer, at: max(0, min(index, layers.count)))
        layer.didChange = { [weak self] in self?.changed() }
        if let custom = layer as? MLNCustomStyleLayer {
            custom.style = self
            if let mapView { custom.didMove(to: mapView) }
            _MLNDebug.log("custom layer \(custom.identifier) added at \(layers.firstIndex(of: layer) ?? -1) of \(layers.count), visible \(custom.isVisible), map view \(mapView != nil)")
        }
        changed()
    }

    public func setImage(_ image: UIImage, forName name: String) {
        images[name] = image
        changed()
    }
    public func image(forName name: String) -> UIImage? { images[name] }
    public func removeImage(forName name: String) {
        images.removeValue(forKey: name)
        changed()
    }
    var imageNames: [String] { images.keys.sorted() }

    /// The custom layers in drawing order, each with the layer of the style JSON it goes beneath
    /// (nil at the top): the page adds them to its map, which draws them by asking the app.
    var customLayerPlacements: [(identifier: String, before: String?)] {
        layers.enumerated().compactMap { index, layer in
            guard layer is MLNCustomStyleLayer, layer.isVisible else { return nil }
            let before = layers[(index + 1)...].first { !($0 is MLNCustomStyleLayer) }?.identifier
            return (layer.identifier, before)
        }
    }

    private func changed() { mapView?.styleDidChange() }

    /// The style as MapLibre style JSON: what the map draws from.
    public func styleJSON() -> [String: Any] {
        var out = rest
        out["version"] = out["version"] ?? 8
        if let name { out["name"] = name }
        out["sources"] = Dictionary(uniqueKeysWithValues: sources.map { ($0.identifier, $0.styleJSON()) })
        out["layers"] = layers.compactMap { $0.layerJSON() }
        out["transition"] = ["duration": Int(transition.duration * 1000), "delay": Int(transition.delay * 1000)]
        return out
    }
}

/// A source the style JSON declared, kept as it was written.
final class MLNStyleJSONSource: MLNSource, @unchecked Sendable {
    let json: [String: Any]
    init(identifier: String, json: [String: Any]) {
        self.json = json
        super.init(identifier: identifier)
    }
    override func styleJSON() -> [String: Any] { json }
}

/// A layer the style JSON declared, kept as it was written (visibility and zoom range follow
/// the app's changes).
final class MLNStyleJSONLayer: MLNStyleLayer, @unchecked Sendable {
    let json: [String: Any]
    init(identifier: String, json: [String: Any]) {
        self.json = json
        super.init(identifier: identifier)
        isVisible = ((json["layout"] as? [String: Any])?["visibility"] as? String) != "none"
        minimumZoomLevel = Float(json["minzoom"] as? Double ?? 0)
        maximumZoomLevel = Float(json["maxzoom"] as? Double ?? 24)
    }
    override var styleType: String { json["type"] as? String ?? "" }
}

extension MLNStyleLayer {
    /// The layer as MapLibre style JSON, or nil for a custom layer (drawn by the app).
    func layerJSON() -> [String: Any]? {
        if self is MLNCustomStyleLayer { return nil }
        var out = (self as? MLNStyleJSONLayer)?.json ?? ["id": identifier, "type": styleType]
        if let foreground = self as? MLNForegroundStyleLayer, let source = foreground.sourceIdentifier { out["source"] = source }
        if let vector = self as? MLNVectorStyleLayer, let sourceLayer = vector.sourceLayerIdentifier { out["source-layer"] = sourceLayer }
        if minimumZoomLevel > 0 { out["minzoom"] = Double(minimumZoomLevel) }
        if maximumZoomLevel < 24 { out["maxzoom"] = Double(maximumZoomLevel) }
        var layoutJSON = out["layout"] as? [String: Any] ?? [:]
        var paintJSON = out["paint"] as? [String: Any] ?? [:]
        #if os(WASI) || canImport(Darwin)
        for (key, value) in layout { layoutJSON[key] = value.mgl_jsonExpressionObject }
        for (key, value) in paint { paintJSON[key] = value.mgl_jsonExpressionObject }
        #endif
        for (key, value) in transitions {
            paintJSON["\(key)-transition"] = ["duration": Int(value.duration * 1000), "delay": Int(value.delay * 1000)]
        }
        layoutJSON["visibility"] = isVisible ? "visible" : "none"
        out["layout"] = layoutJSON
        if !paintJSON.isEmpty { out["paint"] = paintJSON }
        return out
    }
}


/// What the map's custom layers do, on the console, for a page started with the launch argument
/// `-MLNDebugCustomLayers YES` (`?arg=-MLNDebugCustomLayers&arg=YES`): runs that check a scanned
/// app's layers read why one isn't drawing. MapLibre Native logs none of this.
enum _MLNDebug {
    static var enabled: Bool { UserDefaults.standard.bool(forKey: "MLNDebugCustomLayers") }
    static func log(_ message: @autoclosure () -> String) {
        if enabled { print("MapLibre: " + message()) }
    }
}
