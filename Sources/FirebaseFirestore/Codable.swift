// Firestore's Codable support: models to and from documents, as the Apple SDK maps them. Dates,
// timestamps, geopoints, references and data stay themselves; `@DocumentID` takes the document's
// ID and is never written; `@ServerTimestamp` asks the service for its time while it is nil.

extension Firestore {
    /// Encodes a model into a document's fields.
    public struct Encoder {
        public var userInfo: [CodingUserInfoKey: Any] = [:]
        public init() {}

        public func encode<T: Encodable>(_ value: T) throws -> [String: Any] {
            guard let fields = try _FirestoreEncoder.box(value, at: [], userInfo: userInfo) as? [String: Any] else {
                throw EncodingError.invalidValue(value, EncodingError.Context(codingPath: [], debugDescription: "Only a keyed value can be a document."))
            }
            return fields
        }
    }

    /// Decodes a document's fields into a model.
    public struct Decoder {
        public var userInfo: [CodingUserInfoKey: Any] = [:]
        public init() {}

        public func decode<T: Decodable>(_ type: T.Type, from data: Any, in reference: DocumentReference? = nil) throws -> T {
            try _FirestoreDecoder(data, codingPath: [], userInfo: userInfo, reference: reference).unbox(type)
        }
    }
}

// MARK: Encoding

final class _FirestoreEncoder: Swift.Encoder {
    final class Box {
        var value: Any?
        var keyed: [String: Box]?
        var unkeyed: [Box]?
        init(_ value: Any? = nil) { self.value = value }

        var resolved: Any {
            if let keyed { return keyed.mapValues(\.resolved) }
            if let unkeyed { return unkeyed.map(\.resolved) }
            return value ?? NSNull()
        }
    }

    let codingPath: [CodingKey]
    let userInfo: [CodingUserInfoKey: Any]
    let root: Box

    init(codingPath: [CodingKey], userInfo: [CodingUserInfoKey: Any], root: Box = Box()) {
        self.codingPath = codingPath
        self.userInfo = userInfo
        self.root = root
    }

    /// Keeps a value the service stores as it is.
    func store(_ value: Any) { root.value = value }

    static func box<T: Encodable>(_ value: T, at path: [CodingKey], userInfo: [CodingUserInfoKey: Any]) throws -> Any {
        if let special = special(value) { return special }
        let encoder = _FirestoreEncoder(codingPath: path, userInfo: userInfo)
        try value.encode(to: encoder)
        return encoder.root.resolved
    }

    /// Values Firestore keeps as they are, not as their Codable form.
    static func special(_ value: Any) -> Any? {
        switch value {
        case is Date, is Timestamp, is GeoPoint, is DocumentReference, is FieldValue, is Data: return value
        case let url as URL: return url.absoluteString
        case let decimal as Decimal: return Double(decimal.description) ?? 0
        default: return nil
        }
    }

    func container<Key: CodingKey>(keyedBy type: Key.Type) -> KeyedEncodingContainer<Key> {
        if root.keyed == nil { root.keyed = [:] }
        return KeyedEncodingContainer(Keyed<Key>(encoder: self, box: root, codingPath: codingPath))
    }

    func unkeyedContainer() -> UnkeyedEncodingContainer {
        if root.unkeyed == nil { root.unkeyed = [] }
        return Unkeyed(encoder: self, box: root, codingPath: codingPath)
    }

    func singleValueContainer() -> SingleValueEncodingContainer { Single(encoder: self, codingPath: codingPath) }

    struct Keyed<Key: CodingKey>: KeyedEncodingContainerProtocol {
        let encoder: _FirestoreEncoder
        let box: Box
        let codingPath: [CodingKey]

        mutating func encodeNil(forKey key: Key) throws { box.keyed?[key.stringValue] = Box(NSNull()) }
        private mutating func encode(_ value: Any?, _ key: Key) throws { box.keyed?[key.stringValue] = Box(value) }
        mutating func encode(_ value: Bool, forKey key: Key) throws { try encode(value as Bool?, key) }
        mutating func encode(_ value: String, forKey key: Key) throws { try encode(value as String?, key) }
        mutating func encode(_ value: Double, forKey key: Key) throws { try encode(value as Double?, key) }
        mutating func encode(_ value: Float, forKey key: Key) throws { try encode(value as Float?, key) }
        mutating func encode(_ value: Int, forKey key: Key) throws { try encode(value as Int?, key) }
        mutating func encode(_ value: Int8, forKey key: Key) throws { try encode(value as Int8?, key) }
        mutating func encode(_ value: Int16, forKey key: Key) throws { try encode(value as Int16?, key) }
        mutating func encode(_ value: Int32, forKey key: Key) throws { try encode(value as Int32?, key) }
        mutating func encode(_ value: Int64, forKey key: Key) throws { try encode(value as Int64?, key) }
        mutating func encode(_ value: UInt, forKey key: Key) throws { try encode(value as UInt?, key) }
        mutating func encode(_ value: UInt8, forKey key: Key) throws { try encode(value as UInt8?, key) }
        mutating func encode(_ value: UInt16, forKey key: Key) throws { try encode(value as UInt16?, key) }
        mutating func encode(_ value: UInt32, forKey key: Key) throws { try encode(value as UInt32?, key) }
        mutating func encode(_ value: UInt64, forKey key: Key) throws { try encode(value as UInt64?, key) }
        mutating func encode<T: Encodable>(_ value: T, forKey key: Key) throws {
            box.keyed?[key.stringValue] = Box(try _FirestoreEncoder.box(value, at: codingPath + [key], userInfo: encoder.userInfo))
        }
        mutating func nestedContainer<NestedKey: CodingKey>(keyedBy keyType: NestedKey.Type, forKey key: Key) -> KeyedEncodingContainer<NestedKey> {
            let child = Box()
            child.keyed = [:]
            box.keyed?[key.stringValue] = child
            return KeyedEncodingContainer(Keyed<NestedKey>(encoder: encoder, box: child, codingPath: codingPath + [key]))
        }
        mutating func nestedUnkeyedContainer(forKey key: Key) -> UnkeyedEncodingContainer {
            let child = Box()
            child.unkeyed = []
            box.keyed?[key.stringValue] = child
            return Unkeyed(encoder: encoder, box: child, codingPath: codingPath + [key])
        }
        mutating func superEncoder() -> Swift.Encoder { superEncoder(forKey: Key(stringValue: "super")!) }
        mutating func superEncoder(forKey key: Key) -> Swift.Encoder {
            let child = Box()
            box.keyed?[key.stringValue] = child
            return _FirestoreEncoder(codingPath: codingPath + [key], userInfo: encoder.userInfo, root: child)
        }
    }

    struct Unkeyed: UnkeyedEncodingContainer {
        let encoder: _FirestoreEncoder
        let box: Box
        let codingPath: [CodingKey]
        var count: Int { box.unkeyed?.count ?? 0 }

        private var key: CodingKey { _IndexKey(count) }

        mutating func encodeNil() throws { box.unkeyed?.append(Box(NSNull())) }
        mutating func encode(_ value: Bool) throws { box.unkeyed?.append(Box(value)) }
        mutating func encode(_ value: String) throws { box.unkeyed?.append(Box(value)) }
        mutating func encode(_ value: Double) throws { box.unkeyed?.append(Box(value)) }
        mutating func encode(_ value: Float) throws { box.unkeyed?.append(Box(value)) }
        mutating func encode(_ value: Int) throws { box.unkeyed?.append(Box(value)) }
        mutating func encode(_ value: Int8) throws { box.unkeyed?.append(Box(value)) }
        mutating func encode(_ value: Int16) throws { box.unkeyed?.append(Box(value)) }
        mutating func encode(_ value: Int32) throws { box.unkeyed?.append(Box(value)) }
        mutating func encode(_ value: Int64) throws { box.unkeyed?.append(Box(value)) }
        mutating func encode(_ value: UInt) throws { box.unkeyed?.append(Box(value)) }
        mutating func encode(_ value: UInt8) throws { box.unkeyed?.append(Box(value)) }
        mutating func encode(_ value: UInt16) throws { box.unkeyed?.append(Box(value)) }
        mutating func encode(_ value: UInt32) throws { box.unkeyed?.append(Box(value)) }
        mutating func encode(_ value: UInt64) throws { box.unkeyed?.append(Box(value)) }
        mutating func encode<T: Encodable>(_ value: T) throws {
            // Boxed first: the index key reads the array, which the append is changing.
            let boxed = try _FirestoreEncoder.box(value, at: codingPath + [key], userInfo: encoder.userInfo)
            box.unkeyed?.append(Box(boxed))
        }
        mutating func nestedContainer<NestedKey: CodingKey>(keyedBy keyType: NestedKey.Type) -> KeyedEncodingContainer<NestedKey> {
            let child = Box()
            child.keyed = [:]
            let path = codingPath + [key]
            box.unkeyed?.append(child)
            return KeyedEncodingContainer(Keyed<NestedKey>(encoder: encoder, box: child, codingPath: path))
        }
        mutating func nestedUnkeyedContainer() -> UnkeyedEncodingContainer {
            let child = Box()
            child.unkeyed = []
            let path = codingPath + [key]
            box.unkeyed?.append(child)
            return Unkeyed(encoder: encoder, box: child, codingPath: path)
        }
        mutating func superEncoder() -> Swift.Encoder {
            let child = Box()
            let path = codingPath + [key]
            box.unkeyed?.append(child)
            return _FirestoreEncoder(codingPath: path, userInfo: encoder.userInfo, root: child)
        }
    }

    struct Single: SingleValueEncodingContainer {
        let encoder: _FirestoreEncoder
        let codingPath: [CodingKey]

        mutating func encodeNil() throws { encoder.root.value = NSNull() }
        mutating func encode(_ value: Bool) throws { encoder.root.value = value }
        mutating func encode(_ value: String) throws { encoder.root.value = value }
        mutating func encode(_ value: Double) throws { encoder.root.value = value }
        mutating func encode(_ value: Float) throws { encoder.root.value = value }
        mutating func encode(_ value: Int) throws { encoder.root.value = value }
        mutating func encode(_ value: Int8) throws { encoder.root.value = value }
        mutating func encode(_ value: Int16) throws { encoder.root.value = value }
        mutating func encode(_ value: Int32) throws { encoder.root.value = value }
        mutating func encode(_ value: Int64) throws { encoder.root.value = value }
        mutating func encode(_ value: UInt) throws { encoder.root.value = value }
        mutating func encode(_ value: UInt8) throws { encoder.root.value = value }
        mutating func encode(_ value: UInt16) throws { encoder.root.value = value }
        mutating func encode(_ value: UInt32) throws { encoder.root.value = value }
        mutating func encode(_ value: UInt64) throws { encoder.root.value = value }
        mutating func encode<T: Encodable>(_ value: T) throws {
            encoder.root.value = try _FirestoreEncoder.box(value, at: codingPath, userInfo: encoder.userInfo)
        }
    }
}

struct _IndexKey: CodingKey {
    let intValue: Int?
    var stringValue: String { "Index \(intValue ?? 0)" }
    init(_ index: Int) { intValue = index }
    init?(stringValue: String) { return nil }
    init?(intValue: Int) { self.intValue = intValue }
}

// MARK: Decoding

final class _FirestoreDecoder: Swift.Decoder, SingleValueDecodingContainer {
    let storage: Any
    let codingPath: [CodingKey]
    let userInfo: [CodingUserInfoKey: Any]
    /// The document being decoded, for `@DocumentID`.
    let reference: DocumentReference?

    init(_ storage: Any, codingPath: [CodingKey], userInfo: [CodingUserInfoKey: Any], reference: DocumentReference?) {
        self.storage = storage
        self.codingPath = codingPath
        self.userInfo = userInfo
        self.reference = reference
    }

    func value<T>(as type: T.Type) -> T? { storage as? T }

    func child(_ value: Any, _ key: CodingKey) -> _FirestoreDecoder {
        _FirestoreDecoder(value, codingPath: codingPath + [key], userInfo: userInfo, reference: reference)
    }

    private func mismatch<T>(_ type: T.Type) -> DecodingError {
        DecodingError.typeMismatch(type, DecodingError.Context(codingPath: codingPath, debugDescription: "Expected \(type), found \(Swift.type(of: storage))."))
    }

    func unbox<T: Decodable>(_ type: T.Type) throws -> T {
        if type == Date.self {
            if let timestamp = storage as? Timestamp { return timestamp.dateValue() as! T }
            if let date = storage as? Date { return date as! T }
            throw mismatch(type)
        }
        if type == Timestamp.self || type == GeoPoint.self || type == DocumentReference.self || type == Data.self {
            if let value = storage as? T { return value }
            throw mismatch(type)
        }
        if type == URL.self {
            guard let text = storage as? String, let url = URL(string: text) else { throw mismatch(type) }
            return url as! T
        }
        if type == Decimal.self {
            guard let number = double else { throw mismatch(type) }
            return Decimal(number) as! T
        }
        return try T(from: self)
    }

    func container<Key: CodingKey>(keyedBy type: Key.Type) throws -> KeyedDecodingContainer<Key> {
        guard let map = storage as? [String: Any] else { throw mismatch([String: Any].self) }
        return KeyedDecodingContainer(Keyed<Key>(decoder: self, map: map))
    }

    func unkeyedContainer() throws -> UnkeyedDecodingContainer {
        guard let array = storage as? [Any] else { throw mismatch([Any].self) }
        return Unkeyed(decoder: self, array: array)
    }

    func singleValueContainer() throws -> SingleValueDecodingContainer { self }

    // MARK: Single values

    private var double: Double? {
        switch storage {
        case let v as Double: return v
        case let v as Int: return Double(v)
        case let v as Int64: return Double(v)
        case let v as NSNumber: return v.doubleValue
        default: return nil
        }
    }

    private func integer<I: FixedWidthInteger>(_ type: I.Type) throws -> I {
        switch storage {
        case let v as Int: if let i = I(exactly: v) { return i }
        case let v as Int64: if let i = I(exactly: v) { return i }
        case let v as Double: if let i = I(exactly: v) { return i }
        default: break
        }
        throw mismatch(type)
    }

    func decodeNil() -> Bool { storage is NSNull }
    func decode(_ type: Bool.Type) throws -> Bool { guard let v = storage as? Bool else { throw mismatch(type) }; return v }
    func decode(_ type: String.Type) throws -> String { guard let v = storage as? String else { throw mismatch(type) }; return v }
    func decode(_ type: Double.Type) throws -> Double { guard let v = double else { throw mismatch(type) }; return v }
    func decode(_ type: Float.Type) throws -> Float { guard let v = double else { throw mismatch(type) }; return Float(v) }
    func decode(_ type: Int.Type) throws -> Int { try integer(type) }
    func decode(_ type: Int8.Type) throws -> Int8 { try integer(type) }
    func decode(_ type: Int16.Type) throws -> Int16 { try integer(type) }
    func decode(_ type: Int32.Type) throws -> Int32 { try integer(type) }
    func decode(_ type: Int64.Type) throws -> Int64 { try integer(type) }
    func decode(_ type: UInt.Type) throws -> UInt { try integer(type) }
    func decode(_ type: UInt8.Type) throws -> UInt8 { try integer(type) }
    func decode(_ type: UInt16.Type) throws -> UInt16 { try integer(type) }
    func decode(_ type: UInt32.Type) throws -> UInt32 { try integer(type) }
    func decode(_ type: UInt64.Type) throws -> UInt64 { try integer(type) }
    func decode<T: Decodable>(_ type: T.Type) throws -> T { try unbox(type) }

    struct Keyed<Key: CodingKey>: KeyedDecodingContainerProtocol {
        let decoder: _FirestoreDecoder
        let map: [String: Any]
        var codingPath: [CodingKey] { decoder.codingPath }
        var allKeys: [Key] { map.keys.compactMap { Key(stringValue: $0) } }

        func contains(_ key: Key) -> Bool { map[key.stringValue] != nil }

        private func value(_ key: Key) throws -> Any {
            guard let value = map[key.stringValue] else {
                throw DecodingError.keyNotFound(key, DecodingError.Context(codingPath: codingPath, debugDescription: "No value for \(key.stringValue)."))
            }
            return value
        }

        func decodeNil(forKey key: Key) throws -> Bool { (map[key.stringValue] ?? NSNull()) is NSNull }
        func decode(_ type: Bool.Type, forKey key: Key) throws -> Bool { try decoder.child(try value(key), key).decode(type) }
        func decode(_ type: String.Type, forKey key: Key) throws -> String { try decoder.child(try value(key), key).decode(type) }
        func decode(_ type: Double.Type, forKey key: Key) throws -> Double { try decoder.child(try value(key), key).decode(type) }
        func decode(_ type: Float.Type, forKey key: Key) throws -> Float { try decoder.child(try value(key), key).decode(type) }
        func decode(_ type: Int.Type, forKey key: Key) throws -> Int { try decoder.child(try value(key), key).decode(type) }
        func decode(_ type: Int8.Type, forKey key: Key) throws -> Int8 { try decoder.child(try value(key), key).decode(type) }
        func decode(_ type: Int16.Type, forKey key: Key) throws -> Int16 { try decoder.child(try value(key), key).decode(type) }
        func decode(_ type: Int32.Type, forKey key: Key) throws -> Int32 { try decoder.child(try value(key), key).decode(type) }
        func decode(_ type: Int64.Type, forKey key: Key) throws -> Int64 { try decoder.child(try value(key), key).decode(type) }
        func decode(_ type: UInt.Type, forKey key: Key) throws -> UInt { try decoder.child(try value(key), key).decode(type) }
        func decode(_ type: UInt8.Type, forKey key: Key) throws -> UInt8 { try decoder.child(try value(key), key).decode(type) }
        func decode(_ type: UInt16.Type, forKey key: Key) throws -> UInt16 { try decoder.child(try value(key), key).decode(type) }
        func decode(_ type: UInt32.Type, forKey key: Key) throws -> UInt32 { try decoder.child(try value(key), key).decode(type) }
        func decode(_ type: UInt64.Type, forKey key: Key) throws -> UInt64 { try decoder.child(try value(key), key).decode(type) }
        func decode<T: Decodable>(_ type: T.Type, forKey key: Key) throws -> T {
            try decoder.child(try value(key), key).unbox(type)
        }
        func nestedContainer<NestedKey: CodingKey>(keyedBy type: NestedKey.Type, forKey key: Key) throws -> KeyedDecodingContainer<NestedKey> {
            try decoder.child(try value(key), key).container(keyedBy: type)
        }
        func nestedUnkeyedContainer(forKey key: Key) throws -> UnkeyedDecodingContainer {
            try decoder.child(try value(key), key).unkeyedContainer()
        }
        func superDecoder() throws -> Swift.Decoder {
            let key: CodingKey = Key(stringValue: "super").map { $0 as CodingKey } ?? _IndexKey(0)
            return decoder.child(map["super"] ?? NSNull(), key)
        }
        func superDecoder(forKey key: Key) throws -> Swift.Decoder { decoder.child(map[key.stringValue] ?? NSNull(), key) }
    }

    struct Unkeyed: UnkeyedDecodingContainer {
        let decoder: _FirestoreDecoder
        let array: [Any]
        var currentIndex = 0
        var codingPath: [CodingKey] { decoder.codingPath }
        var count: Int? { array.count }
        var isAtEnd: Bool { currentIndex >= array.count }

        private mutating func next() throws -> _FirestoreDecoder {
            guard !isAtEnd else {
                throw DecodingError.valueNotFound(Any.self, DecodingError.Context(codingPath: codingPath, debugDescription: "The array has no more values."))
            }
            defer { currentIndex += 1 }
            return decoder.child(array[currentIndex], _IndexKey(currentIndex))
        }

        mutating func decodeNil() throws -> Bool {
            guard !isAtEnd, array[currentIndex] is NSNull else { return false }
            currentIndex += 1
            return true
        }
        mutating func decode<T: Decodable>(_ type: T.Type) throws -> T { try next().unbox(type) }
        mutating func decode(_ type: Bool.Type) throws -> Bool { try next().decode(type) }
        mutating func decode(_ type: String.Type) throws -> String { try next().decode(type) }
        mutating func decode(_ type: Double.Type) throws -> Double { try next().decode(type) }
        mutating func decode(_ type: Float.Type) throws -> Float { try next().decode(type) }
        mutating func decode(_ type: Int.Type) throws -> Int { try next().decode(type) }
        mutating func decode(_ type: Int8.Type) throws -> Int8 { try next().decode(type) }
        mutating func decode(_ type: Int16.Type) throws -> Int16 { try next().decode(type) }
        mutating func decode(_ type: Int32.Type) throws -> Int32 { try next().decode(type) }
        mutating func decode(_ type: Int64.Type) throws -> Int64 { try next().decode(type) }
        mutating func decode(_ type: UInt.Type) throws -> UInt { try next().decode(type) }
        mutating func decode(_ type: UInt8.Type) throws -> UInt8 { try next().decode(type) }
        mutating func decode(_ type: UInt16.Type) throws -> UInt16 { try next().decode(type) }
        mutating func decode(_ type: UInt32.Type) throws -> UInt32 { try next().decode(type) }
        mutating func decode(_ type: UInt64.Type) throws -> UInt64 { try next().decode(type) }
        mutating func nestedContainer<NestedKey: CodingKey>(keyedBy type: NestedKey.Type) throws -> KeyedDecodingContainer<NestedKey> {
            try next().container(keyedBy: type)
        }
        mutating func nestedUnkeyedContainer() throws -> UnkeyedDecodingContainer { try next().unkeyedContainer() }
        mutating func superDecoder() throws -> Swift.Decoder { try next() }
    }
}

// MARK: Property wrappers

/// A type `@DocumentID` can hold: the document's ID or its reference.
public protocol DocumentIDWrappable {
    static func wrap(_ documentReference: DocumentReference) throws -> Self
}

extension String: DocumentIDWrappable {
    public static func wrap(_ documentReference: DocumentReference) throws -> String { documentReference.documentID }
}

extension DocumentReference: DocumentIDWrappable {
    public static func wrap(_ documentReference: DocumentReference) throws -> Self {
        guard let reference = documentReference as? Self else { throw FirestoreErrorCode(.internal) }
        return reference
    }
}

extension DocumentReference: Codable {
    public convenience init(from decoder: Swift.Decoder) throws {
        guard let reference = (decoder as? _FirestoreDecoder)?.value(as: DocumentReference.self) else {
            throw DecodingError.typeMismatch(DocumentReference.self, DecodingError.Context(codingPath: decoder.codingPath,
                                                                                            debugDescription: "Only Firestore's decoder reads a reference."))
        }
        self.init(firestore: reference.firestore, path: reference.location)
    }

    public func encode(to encoder: Swift.Encoder) throws {
        guard let firestore = encoder as? _FirestoreEncoder else {
            throw EncodingError.invalidValue(self, EncodingError.Context(codingPath: encoder.codingPath, debugDescription: "Only Firestore's encoder writes a reference."))
        }
        firestore.store(self)
    }
}

/// The ID (or reference) of the document a model was read from. It is never written.
@propertyWrapper
public struct DocumentID<Value: DocumentIDWrappable & Codable>: Codable {
    private var value: Value?

    public init(wrappedValue value: Value?) { self.value = value }

    public var wrappedValue: Value? {
        get { value }
        set { value = newValue }
    }

    public init(from decoder: Swift.Decoder) throws {
        if let firestore = decoder as? _FirestoreDecoder, let reference = firestore.reference {
            value = try Value.wrap(reference)
            return
        }
        let container = try decoder.singleValueContainer()
        value = container.decodeNil() ? nil : try container.decode(Value.self)
    }

    public func encode(to encoder: Swift.Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(value)
    }
}

extension DocumentID: Equatable where Value: Equatable {}
extension DocumentID: Hashable where Value: Hashable {}
extension DocumentID: @unchecked Sendable where Value: Sendable {}

/// A type `@ServerTimestamp` can hold.
public protocol ServerTimestampWrappable {
    static func wrap(_ timestamp: Timestamp) throws -> Self
    static func unwrap(_ value: Self) throws -> Timestamp
}

extension Date: ServerTimestampWrappable {
    public static func wrap(_ timestamp: Timestamp) throws -> Date { timestamp.dateValue() }
    public static func unwrap(_ value: Date) throws -> Timestamp { Timestamp(date: value) }
}

extension Timestamp: ServerTimestampWrappable {
    public static func wrap(_ timestamp: Timestamp) throws -> Self {
        guard let value = timestamp as? Self else { throw FirestoreErrorCode(.internal) }
        return value
    }
    public static func unwrap(_ value: Timestamp) throws -> Timestamp { value }
}

/// A time the service fills in when the value is nil as it is written.
@propertyWrapper
public struct ServerTimestamp<Value: ServerTimestampWrappable & Codable>: Codable {
    private var value: Value?

    public init(wrappedValue value: Value?) { self.value = value }

    public var wrappedValue: Value? {
        get { value }
        set { value = newValue }
    }

    public init(from decoder: Swift.Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            value = nil
        } else {
            value = try Value.wrap(container.decode(Timestamp.self))
        }
    }

    public func encode(to encoder: Swift.Encoder) throws {
        if let firestore = encoder as? _FirestoreEncoder {
            if let value {
                firestore.store(try Value.unwrap(value))
            } else {
                firestore.store(FieldValue.serverTimestamp())
            }
            return
        }
        var container = encoder.singleValueContainer()
        try container.encode(value.map { try Value.unwrap($0) })
    }
}

extension ServerTimestamp: Equatable where Value: Equatable {}
extension ServerTimestamp: Hashable where Value: Hashable {}
extension ServerTimestamp: @unchecked Sendable where Value: Sendable {}

extension KeyedDecodingContainer {
    /// `@DocumentID` comes from the document, whether or not its key is in the fields.
    public func decode<T: DocumentIDWrappable & Codable>(_ type: DocumentID<T>.Type, forKey key: Key) throws -> DocumentID<T> {
        (try? DocumentID<T>(from: superDecoder(forKey: key))) ?? DocumentID(wrappedValue: nil)
    }

    public func decodeIfPresent<T: DocumentIDWrappable & Codable>(_ type: DocumentID<T>.Type, forKey key: Key) throws -> DocumentID<T>? {
        try decode(type, forKey: key)
    }

    /// A missing `@ServerTimestamp` is nil.
    public func decode<T: ServerTimestampWrappable & Codable>(_ type: ServerTimestamp<T>.Type, forKey key: Key) throws -> ServerTimestamp<T> {
        guard contains(key), try !decodeNil(forKey: key) else { return ServerTimestamp(wrappedValue: nil) }
        return try ServerTimestamp<T>(from: superDecoder(forKey: key))
    }
}

extension KeyedEncodingContainer {
    /// `@DocumentID` is never written.
    public mutating func encode<T: DocumentIDWrappable & Codable>(_ value: DocumentID<T>, forKey key: Key) throws {}
}
