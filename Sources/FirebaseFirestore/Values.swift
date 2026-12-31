/// A point in time, to the nanosecond, as Firestore stores it.
public final class Timestamp: NSObject, Codable, Comparable, @unchecked Sendable {
    public let seconds: Int64
    public let nanoseconds: Int32

    public init(seconds: Int64, nanoseconds: Int32) {
        self.seconds = seconds
        self.nanoseconds = nanoseconds
    }

    public convenience init(date: Date) {
        let interval = date.timeIntervalSince1970
        var seconds = interval.rounded(.down)
        var nanos = ((interval - seconds) * 1_000_000_000).rounded()
        if nanos >= 1_000_000_000 { seconds += 1; nanos -= 1_000_000_000 }
        self.init(seconds: Int64(seconds), nanoseconds: Int32(nanos))
    }

    public static func timestamp() -> Timestamp { Timestamp(date: Date()) }

    public func dateValue() -> Date { Date(timeIntervalSince1970: Double(seconds) + Double(nanoseconds) / 1_000_000_000) }

    public static func < (lhs: Timestamp, rhs: Timestamp) -> Bool {
        (lhs.seconds, lhs.nanoseconds) < (rhs.seconds, rhs.nanoseconds)
    }

    public override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? Timestamp else { return false }
        return seconds == other.seconds && nanoseconds == other.nanoseconds
    }

    public override var hash: Int { seconds.hashValue ^ nanoseconds.hashValue }
    public override var description: String { "<FIRTimestamp: seconds=\(seconds) nanoseconds=\(nanoseconds)>" }

    private enum CodingKeys: String, CodingKey { case seconds, nanoseconds }

    public required convenience init(from decoder: Decoder) throws {
        if let stored = (decoder as? _FirestoreDecoder)?.value(as: Timestamp.self) {
            self.init(seconds: stored.seconds, nanoseconds: stored.nanoseconds)
            return
        }
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(seconds: try container.decode(Int64.self, forKey: .seconds), nanoseconds: try container.decode(Int32.self, forKey: .nanoseconds))
    }

    public func encode(to encoder: Encoder) throws {
        if let firestore = encoder as? _FirestoreEncoder {
            firestore.store(self)
            return
        }
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(seconds, forKey: .seconds)
        try container.encode(nanoseconds, forKey: .nanoseconds)
    }

    /// RFC 3339, as the REST service writes timestamps.
    package var rfc3339: String {
        let date = Date(timeIntervalSince1970: Double(seconds))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let c = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        func pad(_ value: Int?, _ width: Int) -> String {
            let text = String(value ?? 0)
            return String(repeating: "0", count: max(0, width - text.count)) + text
        }
        return "\(pad(c.year, 4))-\(pad(c.month, 2))-\(pad(c.day, 2))T\(pad(c.hour, 2)):\(pad(c.minute, 2)):\(pad(c.second, 2)).\(pad(Int(nanoseconds), 9))Z"
    }

    /// A timestamp from RFC 3339 text (`2026-12-31T05:00:00.123456Z`).
    package convenience init?(rfc3339 text: String) {
        let parts = text.split(separator: "T")
        guard parts.count == 2 else { return nil }
        let day = parts[0].split(separator: "-").compactMap { Int($0) }
        var time = String(parts[1])
        var offset = 0
        if time.hasSuffix("Z") {
            time.removeLast()
        } else if let sign = time.lastIndex(where: { $0 == "+" || $0 == "-" }) {
            let zone = time[time.index(after: sign)...].split(separator: ":").compactMap { Int($0) }
            offset = (zone.first ?? 0) * 3600 + (zone.count > 1 ? zone[1] * 60 : 0)
            if time[sign] == "-" { offset = -offset }
            time = String(time[..<sign])
        }
        let clock = time.split(separator: ":")
        guard day.count == 3, clock.count == 3 else { return nil }
        let secondParts = clock[2].split(separator: ".")
        var components = DateComponents()
        components.year = day[0]; components.month = day[1]; components.day = day[2]
        components.hour = Int(clock[0]); components.minute = Int(clock[1]); components.second = Int(secondParts[0])
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        guard let date = calendar.date(from: components) else { return nil }
        var nanos = 0
        if secondParts.count > 1 {
            let digits = String(secondParts[1].prefix(9))
            nanos = (Int(digits) ?? 0) * Int(pow10(9 - digits.count))
        }
        self.init(seconds: Int64(date.timeIntervalSince1970.rounded()) - Int64(offset), nanoseconds: Int32(nanos))
    }
}

private func pow10(_ n: Int) -> Int { (0..<max(0, n)).reduce(1) { value, _ in value * 10 } }

/// A latitude and longitude.
public final class GeoPoint: NSObject, Codable, @unchecked Sendable {
    public let latitude: Double
    public let longitude: Double

    public init(latitude: Double, longitude: Double) {
        self.latitude = latitude
        self.longitude = longitude
    }

    public override func isEqual(_ object: Any?) -> Bool {
        guard let other = object as? GeoPoint else { return false }
        return latitude == other.latitude && longitude == other.longitude
    }

    public override var hash: Int { latitude.hashValue ^ longitude.hashValue }

    private enum CodingKeys: String, CodingKey { case latitude, longitude }

    public required convenience init(from decoder: Decoder) throws {
        if let stored = (decoder as? _FirestoreDecoder)?.value(as: GeoPoint.self) {
            self.init(latitude: stored.latitude, longitude: stored.longitude)
            return
        }
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(latitude: try container.decode(Double.self, forKey: .latitude), longitude: try container.decode(Double.self, forKey: .longitude))
    }

    public func encode(to encoder: Encoder) throws {
        if let firestore = encoder as? _FirestoreEncoder {
            firestore.store(self)
            return
        }
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(latitude, forKey: .latitude)
        try container.encode(longitude, forKey: .longitude)
    }
}

/// A value the service works out when it applies a write.
public final class FieldValue: NSObject, @unchecked Sendable {
    enum Kind {
        case delete
        case serverTimestamp
        case increment(Any)
        case arrayUnion([Any])
        case arrayRemove([Any])
    }
    let kind: Kind

    private init(_ kind: Kind) { self.kind = kind }

    public static func fieldValueForDelete() -> FieldValue { FieldValue(.delete) }
    public static func fieldValueForServerTimestamp() -> FieldValue { FieldValue(.serverTimestamp) }
    public static func delete() -> FieldValue { FieldValue(.delete) }
    public static func serverTimestamp() -> FieldValue { FieldValue(.serverTimestamp) }
    public static func increment(_ l: Int64) -> FieldValue { FieldValue(.increment(l)) }
    public static func increment(_ d: Double) -> FieldValue { FieldValue(.increment(d)) }
    public static func increment(_ n: NSNumber) -> FieldValue { FieldValue(.increment(n.doubleValue.rounded() == n.doubleValue ? (Int64(n.doubleValue) as Any) : (n.doubleValue as Any))) }
    public static func arrayUnion(_ elements: [Any]) -> FieldValue { FieldValue(.arrayUnion(elements)) }
    public static func arrayRemove(_ elements: [Any]) -> FieldValue { FieldValue(.arrayRemove(elements)) }
}

/// A path to a field, one name per segment.
public final class FieldPath: NSObject, @unchecked Sendable {
    let segments: [String]

    public init(_ fieldNames: [String]) { segments = fieldNames }

    public static func documentID() -> FieldPath { FieldPath(["__name__"]) }

    /// The path as the service writes it: segments that aren't plain names are in backticks.
    var serverForm: String {
        segments.map { segment in
            let plain = segment.first.map { $0.isLetter || $0 == "_" } ?? false
                && segment.allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" } && segment.allSatisfy(\.isASCII)
            return plain || segment == "__name__" ? segment
                : "`" + segment.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "`", with: "\\`") + "`"
        }.joined(separator: ".")
    }

    /// A field named by a dotted string (`address.city`) or a `FieldPath`.
    static func from(_ field: Any) -> FieldPath {
        if let path = field as? FieldPath { return path }
        return FieldPath(String(describing: field).split(separator: ".", omittingEmptySubsequences: false).map(String.init))
    }
}

/// How a snapshot shows a server timestamp the service hasn't written yet.
public enum ServerTimestampBehavior: Int, Sendable {
    case none
    case estimate
    case previous
}

// MARK: Values to and from the REST service

enum _Values {
    /// A Swift value as a REST `Value`.
    static func encode(_ value: Any?, _ firestore: Firestore) -> [String: Any] {
        guard let value, !(value is NSNull) else { return ["nullValue": NSNull()] }
        if let carried = value as? _Carried { return encode(carried.value, firestore) }
        if type(of: value) == Bool.self, let bool = value as? Bool { return ["booleanValue": bool] }
        switch value {
        case let v as Int: return ["integerValue": String(v)]
        case let v as Int64: return ["integerValue": String(v)]
        case let v as Int32: return ["integerValue": String(v)]
        case let v as Int16: return ["integerValue": String(v)]
        case let v as Int8: return ["integerValue": String(v)]
        case let v as UInt: return ["integerValue": String(v)]
        case let v as UInt64: return ["integerValue": String(v)]
        case let v as UInt32: return ["integerValue": String(v)]
        case let v as UInt16: return ["integerValue": String(v)]
        case let v as UInt8: return ["integerValue": String(v)]
        case let v as Double: return ["doubleValue": v]
        case let v as Float: return ["doubleValue": Double(v)]
        case let v as CGFloat: return ["doubleValue": Double(v)]
        case let v as String: return ["stringValue": v]
        case let v as Substring: return ["stringValue": String(v)]
        case let v as Date: return ["timestampValue": Timestamp(date: v).rfc3339]
        case let v as Timestamp: return ["timestampValue": v.rfc3339]
        case let v as Data: return ["bytesValue": v.base64EncodedString()]
        case let v as GeoPoint: return ["geoPointValue": ["latitude": v.latitude, "longitude": v.longitude]]
        case let v as DocumentReference: return ["referenceValue": v.firestore.name(of: v.location)]
        case let v as URL: return ["stringValue": v.absoluteString]
        case let v as NSNumber: return ["doubleValue": v.doubleValue]
        case let v as [String: Any]: return ["mapValue": ["fields": fields(v, firestore)]]
        case let v as [Any]: return ["arrayValue": ["values": v.map { encode($0, firestore) }]]
        default: return ["stringValue": String(describing: value)]
        }
    }

    /// A dictionary as a REST `fields` map, without the field transforms.
    static func fields(_ data: [String: Any], _ firestore: Firestore) -> [String: Any] {
        var out: [String: Any] = [:]
        for (key, value) in data where !(value is FieldValue) {
            out[key] = encode(value, firestore)
        }
        return out
    }

    /// A REST `Value` as a Swift value, as the Apple SDK hands them out.
    static func decode(_ value: Any?, _ firestore: Firestore) -> Any {
        guard let value = value as? [String: Any], let (kind, inner) = value.first else { return NSNull() }
        switch kind {
        case "booleanValue": return inner as? Bool ?? false
        case "integerValue":
            let text = inner as? String ?? String(describing: inner)
            if let small = Int(text) { return small }
            return Int64(text) ?? 0
        case "doubleValue": return (inner as? Double) ?? Double(String(describing: inner)) ?? 0
        case "timestampValue": return Timestamp(rfc3339: inner as? String ?? "") ?? Timestamp(seconds: 0, nanoseconds: 0)
        case "stringValue": return inner as? String ?? ""
        case "bytesValue": return Data(base64Encoded: inner as? String ?? "") ?? Data()
        case "referenceValue":
            let name = inner as? String ?? ""
            let prefix = firestore.root + "/"
            return DocumentReference(firestore: firestore, path: _Path(name.hasPrefix(prefix) ? String(name.dropFirst(prefix.count)) : name))
        case "geoPointValue":
            let point = inner as? [String: Any] ?? [:]
            return GeoPoint(latitude: point["latitude"] as? Double ?? 0, longitude: point["longitude"] as? Double ?? 0)
        case "arrayValue":
            return ((inner as? [String: Any])?["values"] as? [Any] ?? []).map { decode($0, firestore) }
        case "mapValue":
            return data(((inner as? [String: Any])?["fields"] as? [String: Any]) ?? [:], firestore)
        default: return NSNull()
        }
    }

    /// A REST `fields` map as a dictionary.
    static func data(_ fields: [String: Any], _ firestore: Firestore) -> [String: Any] {
        fields.mapValues { decode($0, firestore) }
    }
}
