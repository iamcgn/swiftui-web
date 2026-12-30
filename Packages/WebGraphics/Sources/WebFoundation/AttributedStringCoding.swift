// `AttributedString` and `AttributeContainer` as Codable on wasm, in the shape Foundation writes:
// a string alone when nothing is attributed; a run and its attributes (`["text", {"NSLink": …}]`)
// for one attributed run; otherwise `runs` (each run's text, then the index of its attributes
// when it has any) beside an `attributeTable` of the distinct attribute sets. Attributes are keyed by name and written by
// their key's `encode(_:to:)`, so only keys that are codable and in the scope travel: plain
// `Codable` uses Foundation's scope, and `@CodableConfiguration(from: \.myApp)` or
// `encode(to:configuration:)` a scope of the app's own. A scope's keys are its members (and the
// scopes it holds), found by field reflection as Foundation finds them.
#if os(WASI)
@_spi(Reflection) import Swift

/// The attribute keys a scope can encode and decode, by name.
public struct _AttributeCodingKeys: @unchecked Sendable {
    let keys: [String: any AttributedStringKey.Type]

    public init<S: AttributeScope>(_ scope: S.Type) { keys = _AttributeScopeKeys.keys(of: scope) }
}

/// Every key a scope names: the keys it lists for `NSAttributedString` conversion, then the
/// types of its members, a member that is itself a scope adding that scope's keys.
enum _AttributeScopeKeys {
    nonisolated(unsafe) private static var cache: [ObjectIdentifier: [String: any AttributedStringKey.Type]] = [:]

    static func keys(of scope: Any.Type) -> [String: any AttributedStringKey.Type] {
        if let cached = cache[ObjectIdentifier(scope)] { return cached }
        var found: [String: any AttributedStringKey.Type] = [:]
        var visited: Set<ObjectIdentifier> = []
        collect(scope, into: &found, visited: &visited)
        cache[ObjectIdentifier(scope)] = found
        return found
    }

    private static func collect(_ scope: Any.Type, into found: inout [String: any AttributedStringKey.Type], visited: inout Set<ObjectIdentifier>) {
        guard visited.insert(ObjectIdentifier(scope)).inserted else { return }
        if let listed = scope as? any AttributeScope.Type {
            for key in listed._webKeys where found[key.name] == nil { found[key.name] = key }
        }
        var members: [Any.Type] = []
        _ = _forEachField(of: scope, options: []) { _, _, type, _ in
            members.append(type)
            return true
        }
        for member in members {
            if let key = member as? any AttributedStringKey.Type {
                if found[key.name] == nil { found[key.name] = key }
            } else if member is any AttributeScope.Type {
                collect(member, into: &found, visited: &visited)
            }
        }
    }
}

/// An attribute's name as a coding key.
struct _AttributeNameKey: CodingKey {
    let stringValue: String
    init(stringValue: String) { self.stringValue = stringValue }
    init?(intValue: Int) { return nil }
    var intValue: Int? { nil }
}

extension AttributeContainer: EncodableWithConfiguration, DecodableWithConfiguration {
    public typealias EncodingConfiguration = _AttributeCodingKeys
    public typealias DecodingConfiguration = _AttributeCodingKeys

    /// The attributes whose keys the scope can encode, keyed by name.
    public func encode(to encoder: any Encoder, configuration: _AttributeCodingKeys) throws {
        var container = encoder.container(keyedBy: _AttributeNameKey.self)
        for name in storage.keys.sorted() {
            guard let key = configuration.keys[name] as? any EncodableAttributedStringKey.Type, let value = storage[name] else { continue }
            func write<K: EncodableAttributedStringKey>(_: K.Type) throws {
                guard let typed = value.value(as: K.Value.self) else { return }
                try K.encode(typed, to: container.superEncoder(forKey: _AttributeNameKey(stringValue: name)))
            }
            try write(key)
        }
    }

    /// The attributes the scope can decode; a name it doesn't know is skipped, as Foundation skips it.
    public init(from decoder: any Decoder, configuration: _AttributeCodingKeys) throws {
        try self.init(try decoder.container(keyedBy: _AttributeNameKey.self), configuration: configuration)
    }

    init(_ container: KeyedDecodingContainer<_AttributeNameKey>, configuration: _AttributeCodingKeys) throws {
        self.init()
        for name in container.allKeys {
            guard let key = configuration.keys[name.stringValue] as? any DecodableAttributedStringKey.Type else { continue }
            func read<K: DecodableAttributedStringKey>(_: K.Type) throws -> _AttributeValue {
                _AttributeValue(try K.decode(from: container.superDecoder(forKey: name)))
            }
            storage[name.stringValue] = try read(key)
        }
    }
}

extension AttributeContainer: Codable {
    public func encode(to encoder: any Encoder) throws {
        try encode(to: encoder, configuration: _AttributeCodingKeys(AttributeScopes.FoundationAttributes.self))
    }
    public init(from decoder: any Decoder) throws {
        try self.init(from: decoder, configuration: _AttributeCodingKeys(AttributeScopes.FoundationAttributes.self))
    }
}

extension AttributedString: EncodableWithConfiguration, DecodableWithConfiguration {
    public typealias EncodingConfiguration = _AttributeCodingKeys
    public typealias DecodingConfiguration = _AttributeCodingKeys

    private enum CodingKeys: String, CodingKey {
        case runs
        case attributeTable
    }

    public func encode(to encoder: any Encoder, configuration: _AttributeCodingKeys) throws {
        // The runs as they will be written: only codable attributes, neighbours that now match joined.
        var runs: [(text: String, attributes: AttributeContainer)] = []
        for run in _runs {
            var kept = AttributeContainer()
            for (name, value) in run.attributes.storage where configuration.keys[name] is any EncodableAttributedStringKey.Type {
                kept.storage[name] = value
            }
            if let last = runs.last, last.attributes == kept { runs[runs.count - 1].text += run.string } else { runs.append((run.string, kept)) }
        }
        if runs.isEmpty || (runs.count == 1 && runs[0].attributes.storage.isEmpty) {
            var container = encoder.singleValueContainer()
            try container.encode(runs.first?.text ?? "")
            return
        }
        if runs.count == 1 {
            var container = encoder.unkeyedContainer()
            try container.encode(runs[0].text)
            try runs[0].attributes.encode(to: container.superEncoder(), configuration: configuration)
            return
        }
        var container = encoder.container(keyedBy: CodingKeys.self)
        var table: [AttributeContainer] = []
        var runList = container.nestedUnkeyedContainer(forKey: .runs)
        for run in runs {
            try runList.encode(run.text)
            // A run with no attributes is its text alone.
            guard !run.attributes.storage.isEmpty else { continue }
            if let index = table.firstIndex(of: run.attributes) {
                try runList.encode(index)
            } else {
                table.append(run.attributes)
                try runList.encode(table.count - 1)
            }
        }
        var tableList = container.nestedUnkeyedContainer(forKey: .attributeTable)
        for attributes in table { try attributes.encode(to: tableList.superEncoder(), configuration: configuration) }
    }

    public init(from decoder: any Decoder, configuration: _AttributeCodingKeys) throws {
        self.init()
        if let text = try? decoder.singleValueContainer().decode(String.self) {
            self = AttributedString(text)
            return
        }
        if let keyed = try? decoder.container(keyedBy: CodingKeys.self), keyed.contains(.runs) {
            var table: [AttributeContainer] = []
            if keyed.contains(.attributeTable) {
                var tableList = try keyed.nestedUnkeyedContainer(forKey: .attributeTable)
                while !tableList.isAtEnd { table.append(try AttributeContainer(from: tableList.superDecoder(), configuration: configuration)) }
            }
            var runList = try keyed.nestedUnkeyedContainer(forKey: .runs)
            while !runList.isAtEnd {
                let text = try runList.decode(String.self)
                var attributes = AttributeContainer()
                if !runList.isAtEnd, let index = try? runList.decode(Int.self) {
                    guard table.indices.contains(index) else {
                        throw DecodingError.dataCorruptedError(in: runList, debugDescription: "Attribute table index \(index) is out of range")
                    }
                    attributes = table[index]
                }
                append(AttributedString(text, attributes: attributes))
            }
            return
        }
        // Each run's text and its attributes, in turn.
        var list = try decoder.unkeyedContainer()
        while !list.isAtEnd {
            let text = try list.decode(String.self)
            var attributes = AttributeContainer()
            // A run with no attributes may be followed by the next run's text.
            if !list.isAtEnd, let keyed = try? list.nestedContainer(keyedBy: _AttributeNameKey.self) {
                attributes = try AttributeContainer(keyed, configuration: configuration)
            }
            append(AttributedString(text, attributes: attributes))
        }
    }
}

extension AttributedString: Codable {
    /// Encodes with Foundation's attributes, as Foundation's `AttributedString` does.
    public func encode(to encoder: any Encoder) throws {
        try encode(to: encoder, configuration: _AttributeCodingKeys(AttributeScopes.FoundationAttributes.self))
    }
    public init(from decoder: any Decoder) throws {
        try self.init(from: decoder, configuration: _AttributeCodingKeys(AttributeScopes.FoundationAttributes.self))
    }
}

/// A scope is its own coding configuration: `@CodableConfiguration(from: \.myApp) var text:
/// AttributedString` writes and reads the scope's keys.
extension AttributeScope {
    public static var encodingConfiguration: _AttributeCodingKeys { _AttributeCodingKeys(Self.self) }
    public static var decodingConfiguration: _AttributeCodingKeys { _AttributeCodingKeys(Self.self) }
}

extension CodableConfiguration where ConfigurationProvider: AttributeScope {
    /// A value coded with the attributes of the scope the key path names.
    public init(wrappedValue: T, from keyPath: KeyPath<AttributeScopes, ConfigurationProvider.Type>) {
        self.init(wrappedValue: wrappedValue, from: ConfigurationProvider.self)
    }
}

extension AttributeScopes.FoundationAttributes.LinkAttribute: CodableAttributedStringKey {}
extension AttributeScopes.FoundationAttributes.LanguageIdentifierAttribute: CodableAttributedStringKey {}
extension AttributeScopes.FoundationAttributes.ImageURLAttribute: CodableAttributedStringKey {}
extension AttributeScopes.FoundationAttributes.InlinePresentationIntentAttribute: CodableAttributedStringKey {}
extension AttributeScopes.FoundationAttributes.PresentationIntentAttribute: CodableAttributedStringKey {}
extension InlinePresentationIntent: Codable {}
#endif
