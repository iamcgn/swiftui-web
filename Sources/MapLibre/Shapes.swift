// MapLibre's shapes and features (decision 0029): points, polylines, polygons and collections,
// as annotations and as GeoJSON features with attributes, read from and written to GeoJSON.
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif
@_exported import CoreLocation
@_exported import UIKit

/// A rectangle of the map in coordinates: its south-west and north-east corners.
public struct MLNCoordinateBounds: Equatable, Sendable {
    public var sw: CLLocationCoordinate2D
    public var ne: CLLocationCoordinate2D
    public init(sw: CLLocationCoordinate2D, ne: CLLocationCoordinate2D) {
        self.sw = sw
        self.ne = ne
    }
    public static func == (a: MLNCoordinateBounds, b: MLNCoordinateBounds) -> Bool {
        a.sw.latitude == b.sw.latitude && a.sw.longitude == b.sw.longitude && a.ne.latitude == b.ne.latitude && a.ne.longitude == b.ne.longitude
    }
}

public func MLNCoordinateBoundsMake(_ sw: CLLocationCoordinate2D, _ ne: CLLocationCoordinate2D) -> MLNCoordinateBounds {
    MLNCoordinateBounds(sw: sw, ne: ne)
}

public func MLNCoordinateInCoordinateBounds(_ coordinate: CLLocationCoordinate2D, _ bounds: MLNCoordinateBounds) -> Bool {
    coordinate.latitude >= bounds.sw.latitude && coordinate.latitude <= bounds.ne.latitude
        && coordinate.longitude >= bounds.sw.longitude && coordinate.longitude <= bounds.ne.longitude
}

/// Something with a place on the map.
public protocol MLNAnnotation: AnyObject {
    var coordinate: CLLocationCoordinate2D { get }
    var title: String? { get }
    var subtitle: String? { get }
}

extension MLNAnnotation {
    public var title: String? { nil }
    public var subtitle: String? { nil }
}

/// A shape with attributes, as a GeoJSON feature.
public protocol MLNFeature: MLNAnnotation {
    var identifier: Any? { get set }
    var attributes: [String: Any] { get set }
    func attribute(forKey key: String) -> Any?
    func geoJSONDictionary() -> [String: Any]
}

/// A shape on the map, read from or written to GeoJSON.
open class MLNShape: NSObject, MLNAnnotation, @unchecked Sendable {
    open var title: String?
    open var subtitle: String?
    open var coordinate: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: 0, longitude: 0) }

    public override init() {}

    /// The shape's GeoJSON geometry.
    open func geoJSONGeometry() -> [String: Any] { [:] }

    /// The shape as GeoJSON bytes.
    open func geoJSONData(usingEncoding encoding: UInt) -> Data {
        let object = (self as? MLNFeature)?.geoJSONDictionary() ?? geoJSONGeometry()
        return (try? JSONSerialization.data(withJSONObject: object)) ?? Data()
    }

    static func parse(_ data: Data) throws -> MLNShape {
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any], let shape = shape(from: object) else {
            throw NSError(domain: "MLNErrorDomain", code: 1, userInfo: [NSLocalizedDescriptionKey: "The data isn't GeoJSON."])
        }
        return shape
    }

    static func coordinate(_ value: Any?) -> CLLocationCoordinate2D? {
        guard let pair = value as? [Any], pair.count >= 2, let lon = number(pair[0]), let lat = number(pair[1]) else { return nil }
        return CLLocationCoordinate2D(latitude: lat, longitude: lon)
    }
    static func number(_ value: Any) -> Double? { (value as? Double) ?? (value as? Int).map(Double.init) ?? (value as? NSNumber)?.doubleValue }
    static func coordinates(_ value: Any?) -> [CLLocationCoordinate2D] { (value as? [Any])?.compactMap(coordinate) ?? [] }

    static func shape(from object: [String: Any]) -> MLNShape? {
        switch object["type"] as? String {
        case "FeatureCollection":
            let features = (object["features"] as? [[String: Any]])?.compactMap { shape(from: $0) as? MLNShape & MLNFeature } ?? []
            return MLNShapeCollectionFeature(shapes: features)
        case "Feature":
            guard let geometry = object["geometry"] as? [String: Any], var shape = shape(from: geometry) else { return nil }
            // A feature whose geometry is a collection is a collection feature, as MapLibre reads it.
            if let collection = shape as? MLNShapeCollection {
                shape = MLNShapeCollectionFeature(shapes: collection.shapes.compactMap { $0 as? MLNShape & MLNFeature })
            }
            if let feature = shape as? MLNFeature {
                feature.identifier = object["id"]
                feature.attributes = object["properties"] as? [String: Any] ?? [:]
            }
            return shape
        case "Point":
            guard let point = coordinate(object["coordinates"]) else { return nil }
            let feature = MLNPointFeature()
            feature.coordinate = point
            return feature
        case "LineString":
            return MLNPolylineFeature(coordinates: coordinates(object["coordinates"]))
        case "Polygon":
            let rings = (object["coordinates"] as? [Any])?.map(coordinates) ?? []
            guard let outer = rings.first else { return nil }
            return MLNPolygonFeature(coordinates: outer, interiorPolygons: rings.dropFirst().map { MLNPolygon(coordinates: $0) })
        case "MultiPoint":
            return MLNPointCollectionFeature(coordinates: coordinates(object["coordinates"]))
        case "MultiLineString":
            return MLNMultiPolylineFeature(polylines: ((object["coordinates"] as? [Any]) ?? []).map { MLNPolyline(coordinates: coordinates($0)) })
        case "MultiPolygon":
            let polygons = ((object["coordinates"] as? [Any]) ?? []).compactMap { rings -> MLNPolygon? in
                let rings = (rings as? [Any])?.map(coordinates) ?? []
                guard let outer = rings.first else { return nil }
                return MLNPolygon(coordinates: outer, interiorPolygons: rings.dropFirst().map { MLNPolygon(coordinates: $0) })
            }
            return MLNMultiPolygonFeature(polygons: polygons)
        case "GeometryCollection":
            return MLNShapeCollection(shapes: ((object["geometries"] as? [[String: Any]]) ?? []).compactMap(shape(from:)))
        default:
            return nil
        }
    }

    static func position(_ c: CLLocationCoordinate2D) -> [Double] { [c.longitude, c.latitude] }
}

/// Lets `MLNShape(data:encoding:)` answer with the shape the GeoJSON describes (a feature
/// collection, a polygon feature), as MapLibre's Objective-C factory does.
/// (Not class-bound: only a protocol that isn't may assign `self` in an initializer.)
public protocol _MLNGeoJSONDecodable {}
extension MLNShape: _MLNGeoJSONDecodable {}

extension _MLNGeoJSONDecodable {
    /// The shape GeoJSON bytes describe: a geometry, a feature or a feature collection.
    public init(data: Data, encoding: UInt) throws {
        guard let shape = try MLNShape.parse(data) as? Self else {
            throw NSError(domain: "MLNErrorDomain", code: 1, userInfo: [NSLocalizedDescriptionKey: "The GeoJSON is another kind of shape."])
        }
        self = shape
    }
}

/// A single point.
open class MLNPointAnnotation: MLNShape, @unchecked Sendable {
    private var point = CLLocationCoordinate2D(latitude: 0, longitude: 0)
    open override var coordinate: CLLocationCoordinate2D {
        get { point }
        set { point = newValue }
    }
    public override init() {}
    open override func geoJSONGeometry() -> [String: Any] { ["type": "Point", "coordinates": MLNShape.position(point)] }
}

/// Points joined in order, the base of polylines and polygons.
open class MLNMultiPoint: MLNShape, @unchecked Sendable {
    open private(set) var coordinates: [CLLocationCoordinate2D]
    public init(coordinates: [CLLocationCoordinate2D]) { self.coordinates = coordinates }
    public convenience init(coordinates: UnsafePointer<CLLocationCoordinate2D>, count: UInt) {
        self.init(coordinates: Array(UnsafeBufferPointer(start: coordinates, count: Int(count))))
    }
    open var pointCount: UInt { UInt(coordinates.count) }
    open override var coordinate: CLLocationCoordinate2D {
        guard !coordinates.isEmpty else { return CLLocationCoordinate2D(latitude: 0, longitude: 0) }
        let lat = coordinates.map(\.latitude).reduce(0, +) / Double(coordinates.count)
        let lon = coordinates.map(\.longitude).reduce(0, +) / Double(coordinates.count)
        return CLLocationCoordinate2D(latitude: lat, longitude: lon)
    }
    open func setCoordinates(_ coords: UnsafeMutablePointer<CLLocationCoordinate2D>, count: UInt) {
        coordinates = Array(UnsafeBufferPointer(start: coords, count: Int(count)))
    }
    open func replaceCoordinates(_ new: [CLLocationCoordinate2D]) { coordinates = new }
    /// The smallest bounds holding every point.
    open var overlayBounds: MLNCoordinateBounds {
        let lats = coordinates.map(\.latitude), lons = coordinates.map(\.longitude)
        return MLNCoordinateBounds(sw: CLLocationCoordinate2D(latitude: lats.min() ?? 0, longitude: lons.min() ?? 0),
                                   ne: CLLocationCoordinate2D(latitude: lats.max() ?? 0, longitude: lons.max() ?? 0))
    }
}

open class MLNPolyline: MLNMultiPoint, @unchecked Sendable {
    open override func geoJSONGeometry() -> [String: Any] { ["type": "LineString", "coordinates": coordinates.map(MLNShape.position)] }
}

open class MLNPolygon: MLNMultiPoint, @unchecked Sendable {
    open private(set) var interiorPolygons: [MLNPolygon]?
    public override init(coordinates: [CLLocationCoordinate2D]) { super.init(coordinates: coordinates) }
    public init(coordinates: [CLLocationCoordinate2D], interiorPolygons: [MLNPolygon]?) {
        self.interiorPolygons = interiorPolygons
        super.init(coordinates: coordinates)
    }
    public convenience init(coordinates: UnsafePointer<CLLocationCoordinate2D>, count: UInt, interiorPolygons: [MLNPolygon]?) {
        self.init(coordinates: Array(UnsafeBufferPointer(start: coordinates, count: Int(count))), interiorPolygons: interiorPolygons)
    }
    func rings() -> [[[Double]]] {
        [coordinates.map(MLNShape.position)] + (interiorPolygons ?? []).map { $0.coordinates.map(MLNShape.position) }
    }
    open override func geoJSONGeometry() -> [String: Any] { ["type": "Polygon", "coordinates": rings()] }
}

open class MLNPointCollection: MLNMultiPoint, @unchecked Sendable {
    open override func geoJSONGeometry() -> [String: Any] { ["type": "MultiPoint", "coordinates": coordinates.map(MLNShape.position)] }
}

open class MLNMultiPolyline: MLNShape, @unchecked Sendable {
    public let polylines: [MLNPolyline]
    public init(polylines: [MLNPolyline]) { self.polylines = polylines }
    open override var coordinate: CLLocationCoordinate2D { polylines.first?.coordinate ?? super.coordinate }
    open override func geoJSONGeometry() -> [String: Any] {
        ["type": "MultiLineString", "coordinates": polylines.map { $0.coordinates.map(MLNShape.position) }]
    }
}

open class MLNMultiPolygon: MLNShape, @unchecked Sendable {
    public let polygons: [MLNPolygon]
    public init(polygons: [MLNPolygon]) { self.polygons = polygons }
    open override var coordinate: CLLocationCoordinate2D { polygons.first?.coordinate ?? super.coordinate }
    open override func geoJSONGeometry() -> [String: Any] { ["type": "MultiPolygon", "coordinates": polygons.map { $0.rings() }] }
}

open class MLNShapeCollection: MLNShape, @unchecked Sendable {
    public let shapes: [MLNShape]
    public init(shapes: [MLNShape]) { self.shapes = shapes }
    open override var coordinate: CLLocationCoordinate2D { shapes.first?.coordinate ?? super.coordinate }
    open override func geoJSONGeometry() -> [String: Any] {
        ["type": "GeometryCollection", "geometries": shapes.map { $0.geoJSONGeometry() }]
    }
}

/// What every feature class keeps: an identifier and attributes.
private func featureDictionary(_ feature: MLNFeature, geometry: [String: Any]) -> [String: Any] {
    var out: [String: Any] = ["type": "Feature", "geometry": geometry, "properties": feature.attributes]
    if let identifier = feature.identifier { out["id"] = identifier }
    return out
}

open class MLNPointFeature: MLNPointAnnotation, MLNFeature, @unchecked Sendable {
    open var identifier: Any?
    open var attributes: [String: Any] = [:]
    open func attribute(forKey key: String) -> Any? { attributes[key] }
    open func geoJSONDictionary() -> [String: Any] { featureDictionary(self, geometry: geoJSONGeometry()) }
}

open class MLNPolylineFeature: MLNPolyline, MLNFeature, @unchecked Sendable {
    open var identifier: Any?
    open var attributes: [String: Any] = [:]
    open func attribute(forKey key: String) -> Any? { attributes[key] }
    open func geoJSONDictionary() -> [String: Any] { featureDictionary(self, geometry: geoJSONGeometry()) }
}

open class MLNPolygonFeature: MLNPolygon, MLNFeature, @unchecked Sendable {
    open var identifier: Any?
    open var attributes: [String: Any] = [:]
    open func attribute(forKey key: String) -> Any? { attributes[key] }
    open func geoJSONDictionary() -> [String: Any] { featureDictionary(self, geometry: geoJSONGeometry()) }
}

open class MLNPointCollectionFeature: MLNPointCollection, MLNFeature, @unchecked Sendable {
    open var identifier: Any?
    open var attributes: [String: Any] = [:]
    open func attribute(forKey key: String) -> Any? { attributes[key] }
    open func geoJSONDictionary() -> [String: Any] { featureDictionary(self, geometry: geoJSONGeometry()) }
}

open class MLNMultiPolylineFeature: MLNMultiPolyline, MLNFeature, @unchecked Sendable {
    open var identifier: Any?
    open var attributes: [String: Any] = [:]
    open func attribute(forKey key: String) -> Any? { attributes[key] }
    open func geoJSONDictionary() -> [String: Any] { featureDictionary(self, geometry: geoJSONGeometry()) }
}

open class MLNMultiPolygonFeature: MLNMultiPolygon, MLNFeature, @unchecked Sendable {
    open var identifier: Any?
    open var attributes: [String: Any] = [:]
    open func attribute(forKey key: String) -> Any? { attributes[key] }
    open func geoJSONDictionary() -> [String: Any] { featureDictionary(self, geometry: geoJSONGeometry()) }
}

/// Features together, written as a GeoJSON feature collection. Its shapes are features, as
/// MapLibre's are (`[MLNShape & MLNFeature]`); Swift can't narrow an inherited property's type the
/// way Objective-C's headers do, so it stands beside MLNShapeCollection rather than under it.
open class MLNShapeCollectionFeature: MLNShape, MLNFeature, @unchecked Sendable {
    public let shapes: [MLNShape & MLNFeature]
    public init(shapes: [MLNShape & MLNFeature]) { self.shapes = shapes }
    open var identifier: Any?
    open var attributes: [String: Any] = [:]
    open func attribute(forKey key: String) -> Any? { attributes[key] }
    open override var coordinate: CLLocationCoordinate2D { shapes.first?.coordinate ?? super.coordinate }
    open override func geoJSONGeometry() -> [String: Any] {
        ["type": "GeometryCollection", "geometries": shapes.map { $0.geoJSONGeometry() }]
    }
    open func geoJSONDictionary() -> [String: Any] {
        ["type": "FeatureCollection", "features": shapes.map { $0.geoJSONDictionary() }]
    }
}
