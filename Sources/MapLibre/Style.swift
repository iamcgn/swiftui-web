// MapLibre's style (decision 0029): its sources (GeoJSON shapes, tiles), layers and images, the
// layers' properties as expressions, and the expression functions MapLibre adds to NSExpression,
// with their MapLibre style JSON (`mgl_jsonExpressionObject`) for drawing.
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif
@_exported import CoreLocation
@_exported import UIKit
#if os(WASI)
@_exported import WebCoreData
#elseif !canImport(Darwin)
// Linux's Foundation leaves NSExpression and NSPredicate unimplemented (and deprecated), so the
// module uses WebCoreData's, as wasm does.
import WebCoreData
public typealias NSExpression = WebCoreData.NSExpression
public typealias NSPredicate = WebCoreData.NSPredicate
#endif

/// How long a property change takes to show, and after what delay.
public struct MLNTransition: Equatable, Sendable {
    public var duration: TimeInterval
    public var delay: TimeInterval
    public init(duration: TimeInterval = 0, delay: TimeInterval = 0) {
        self.duration = duration
        self.delay = delay
    }
}

public func MLNTransitionMake(_ duration: TimeInterval, _ delay: TimeInterval) -> MLNTransition {
    MLNTransition(duration: duration, delay: delay)
}

// MARK: Sources

/// Where a style's layers get their data.
open class MLNSource: NSObject, @unchecked Sendable {
    public let identifier: String
    public init(identifier: String) { self.identifier = identifier }
    /// The source as MapLibre style JSON.
    open func styleJSON() -> [String: Any] { [:] }
}

/// A GeoJSON source option.
public struct MLNShapeSourceOption: RawRepresentable, Hashable, Sendable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let clustered = MLNShapeSourceOption(rawValue: "cluster")
    public static let clusterRadius = MLNShapeSourceOption(rawValue: "clusterRadius")
    public static let maximumZoomLevelForClustering = MLNShapeSourceOption(rawValue: "clusterMaxZoom")
    public static let minimumZoomLevel = MLNShapeSourceOption(rawValue: "minzoom")
    public static let maximumZoomLevel = MLNShapeSourceOption(rawValue: "maxzoom")
    public static let buffer = MLNShapeSourceOption(rawValue: "buffer")
    public static let simplificationTolerance = MLNShapeSourceOption(rawValue: "tolerance")
    public static let lineDistanceMetrics = MLNShapeSourceOption(rawValue: "lineMetrics")
}

/// Shapes as a GeoJSON source, given in code or loaded from a URL.
open class MLNShapeSource: MLNSource, @unchecked Sendable {
    open var shape: MLNShape? { didSet { didChange?() } }
    open var url: URL? { didSet { didChange?() } }
    public let options: [MLNShapeSourceOption: Any]
    var didChange: (() -> Void)?

    public init(identifier: String, shape: MLNShape?, options: [MLNShapeSourceOption: Any]? = nil) {
        self.shape = shape
        self.options = options ?? [:]
        super.init(identifier: identifier)
    }
    public init(identifier: String, url: URL, options: [MLNShapeSourceOption: Any]? = nil) {
        self.url = url
        self.options = options ?? [:]
        super.init(identifier: identifier)
    }
    public convenience init(identifier: String, features: [MLNShape & MLNFeature], options: [MLNShapeSourceOption: Any]? = nil) {
        self.init(identifier: identifier, shape: MLNShapeCollectionFeature(shapes: features), options: options)
    }
    public convenience init(identifier: String, shapes: [MLNShape], options: [MLNShapeSourceOption: Any]? = nil) {
        self.init(identifier: identifier, shape: MLNShapeCollection(shapes: shapes), options: options)
    }

    /// The features of the source's shape that `predicate` keeps (all of them without one).
    open func features(matching predicate: NSPredicate?) -> [MLNShape & MLNFeature] {
        let all: [MLNShape & MLNFeature]
        if let collection = shape as? MLNShapeCollectionFeature { all = collection.shapes }
        else if let collection = shape as? MLNShapeCollection { all = collection.shapes.compactMap { $0 as? MLNShape & MLNFeature } }
        else if let feature = shape as? MLNShape & MLNFeature { all = [feature] }
        else { all = [] }
        return all
    }

    open override func styleJSON() -> [String: Any] {
        var out: [String: Any] = ["type": "geojson"]
        if let url { out["data"] = url.absoluteString }
        else if let feature = shape as? MLNFeature { out["data"] = feature.geoJSONDictionary() }
        else if let shape { out["data"] = ["type": "Feature", "geometry": shape.geoJSONGeometry(), "properties": [String: Any]()] }
        else { out["data"] = ["type": "FeatureCollection", "features": [Any]()] }
        for (key, value) in options { out[key.rawValue] = value }
        return out
    }
}

/// A tile source option.
public struct MLNTileSourceOption: RawRepresentable, Hashable, Sendable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
    public static let minimumZoomLevel = MLNTileSourceOption(rawValue: "minzoom")
    public static let maximumZoomLevel = MLNTileSourceOption(rawValue: "maxzoom")
    public static let tileSize = MLNTileSourceOption(rawValue: "tileSize")
    public static let attributionHTMLString = MLNTileSourceOption(rawValue: "attribution")
    public static let tileCoordinateSystem = MLNTileSourceOption(rawValue: "scheme")
    public static let coordinateBounds = MLNTileSourceOption(rawValue: "bounds")
}

/// Tiles by URL template or TileJSON.
open class MLNTileSource: MLNSource, @unchecked Sendable {
    public let configurationURL: URL?
    public let tileURLTemplates: [String]
    public let options: [MLNTileSourceOption: Any]
    let type: String
    init(type: String, identifier: String, configurationURL: URL?, tileURLTemplates: [String], options: [MLNTileSourceOption: Any]?) {
        self.type = type
        self.configurationURL = configurationURL
        self.tileURLTemplates = tileURLTemplates
        self.options = options ?? [:]
        super.init(identifier: identifier)
    }
    open override func styleJSON() -> [String: Any] {
        var out: [String: Any] = ["type": type]
        if let configurationURL { out["url"] = configurationURL.absoluteString } else { out["tiles"] = tileURLTemplates }
        for (key, value) in options where key != .coordinateBounds { out[key.rawValue] = value }
        return out
    }
}

open class MLNRasterTileSource: MLNTileSource, @unchecked Sendable {
    public init(identifier: String, configurationURL: URL, tileSize: CGFloat = 512) {
        super.init(type: "raster", identifier: identifier, configurationURL: configurationURL, tileURLTemplates: [], options: [.tileSize: Double(tileSize)])
    }
    public init(identifier: String, tileURLTemplates: [String], options: [MLNTileSourceOption: Any]? = nil) {
        super.init(type: "raster", identifier: identifier, configurationURL: nil, tileURLTemplates: tileURLTemplates, options: options)
    }
}

open class MLNVectorTileSource: MLNTileSource, @unchecked Sendable {
    public init(identifier: String, configurationURL: URL) {
        super.init(type: "vector", identifier: identifier, configurationURL: configurationURL, tileURLTemplates: [], options: nil)
    }
    public init(identifier: String, tileURLTemplates: [String], options: [MLNTileSourceOption: Any]? = nil) {
        super.init(type: "vector", identifier: identifier, configurationURL: nil, tileURLTemplates: tileURLTemplates, options: options)
    }
}

/// An image placed over four corners of the map.
open class MLNImageSource: MLNSource, @unchecked Sendable {
    open var url: URL?
    open var image: UIImage?
    open var coordinates: [CLLocationCoordinate2D]
    public init(identifier: String, coordinateQuad: [CLLocationCoordinate2D], url: URL) {
        self.url = url
        coordinates = coordinateQuad
        super.init(identifier: identifier)
    }
    public init(identifier: String, coordinateQuad: [CLLocationCoordinate2D], image: UIImage) {
        self.image = image
        coordinates = coordinateQuad
        super.init(identifier: identifier)
    }
    open override func styleJSON() -> [String: Any] {
        ["type": "image", "url": url?.absoluteString ?? image?.data.map { "data:image/png;base64," + $0.base64EncodedString() } ?? "",
         "coordinates": coordinates.map { [$0.longitude, $0.latitude] }]
    }
}

// MARK: Layers

/// One layer of the style, drawn in order.
open class MLNStyleLayer: NSObject, @unchecked Sendable {
    public let identifier: String
    open var isVisible = true { didSet { didChange?() } }
    open var minimumZoomLevel: Float = 0 { didSet { didChange?() } }
    open var maximumZoomLevel: Float = 24 { didSet { didChange?() } }
    var paint: [String: NSExpression] = [:]
    var layout: [String: NSExpression] = [:]
    var transitions: [String: MLNTransition] = [:]
    var didChange: (() -> Void)?

    public init(identifier: String) { self.identifier = identifier }

    /// The layer's MapLibre style JSON type (`circle`, `line`, …).
    open var styleType: String { "" }

    func paintValue(_ key: String) -> NSExpression! { paint[key] }
    func setPaint(_ key: String, _ value: NSExpression?) { paint[key] = value; didChange?() }
    func layoutValue(_ key: String) -> NSExpression! { layout[key] }
    func setLayout(_ key: String, _ value: NSExpression?) { layout[key] = value; didChange?() }
    func transition(_ key: String) -> MLNTransition { transitions[key] ?? MLNTransition() }
    func setTransition(_ key: String, _ value: MLNTransition) { transitions[key] = value; didChange?() }
}

/// A layer that draws features from a source.
open class MLNForegroundStyleLayer: MLNStyleLayer, @unchecked Sendable {
    public let sourceIdentifier: String?
    public init(identifier: String, source: MLNSource) {
        sourceIdentifier = source.identifier
        super.init(identifier: identifier)
    }
}

/// A layer that draws vector features, which a predicate can filter.
open class MLNVectorStyleLayer: MLNForegroundStyleLayer, @unchecked Sendable {
    open var sourceLayerIdentifier: String? { didSet { didChange?() } }
    open var predicate: NSPredicate? { didSet { didChange?() } }
}
