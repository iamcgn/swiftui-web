// `String(localized:)` and `LocalizedStringResource` on wasm, where FoundationEssentials has
// neither, and the resource on Linux, where swift-corelibs-foundation lacks it
// (Docs/coverage.md: `localized:` is an extraneous label in 7 apps, the resource type is
// missing in 4). Both look the key up in the bundle's string tables the way
// `Bundle.localizedString(forKey:value:table:)` does, falling back to the default value and
// then to the key. An interpolated literal is looked up as Foundation forms its key, the values
// as format specifiers (`"%lld items"`), and the entry found is filled with the values, plural
// forms chosen by them; with no entry the literal shows with its values in place.
#if os(WASI)

extension String {
    /// Creates a localized string from a localization key and its default value (a string
    /// variable; a literal reads as a localization value, as on Apple platforms, so its
    /// interpolated values are looked up as format specifiers).
    @_disfavoredOverload
    public init(localized keyAndValue: String, table: String? = nil, bundle: Bundle? = nil, locale: Locale = .current, comment: StaticString? = nil) {
        self = (bundle ?? .main).localizedString(forKey: keyAndValue, value: keyAndValue, table: table)
    }

    /// Creates a localized string from a static key, with a default value for when the tables
    /// have none.
    public init(localized key: StaticString, defaultValue: String, table: String? = nil, bundle: Bundle? = nil, locale: Locale = .current, comment: StaticString? = nil) {
        self = (bundle ?? .main).localizedString(forKey: "\(key)", value: defaultValue, table: table)
    }

    /// Creates a string from a localized string resource.
    public init(localized resource: LocalizedStringResource) {
        self = resource.resolved
    }

    /// Creates a localized string from a localization value: an interpolated literal whose
    /// values carry a printf specifier or a format style (FoodTruck's
    /// `String(localized: "#\(12)\(number, specifier: "%02d")")`), which a plain `String`'s
    /// interpolation has no form for. A plain literal still reads as the `String` form above.
    public init(localized keyAndValue: LocalizationValue, table: String? = nil, bundle: Bundle? = nil, locale: Locale = .current, comment: StaticString? = nil) {
        self = keyAndValue._resolve(table: table, bundle: bundle ?? .main, locale: locale)
    }

    /// Creates a localized string from a static key, with a localization value as the default.
    public init(localized key: StaticString, defaultValue: LocalizationValue, table: String? = nil, bundle: Bundle? = nil, locale: Locale = .current, comment: StaticString? = nil) {
        self = (bundle ?? .main).localizedString(forKey: "\(key)", value: defaultValue.key, table: table)
    }

    /// A localizable string's key and default value, built from a literal. Its key is the text
    /// with the values in place (see the note at the top of this file).
    public struct LocalizationValue: Hashable, Sendable, Codable, ExpressibleByStringInterpolation, CustomDebugStringConvertible {
        package var key: String
        /// Where each interpolated value sits in `key`, in characters (a localized attributed
        /// string marks them with their replacement index).
        package var _arguments: [Range<Int>] = []
        /// The key Foundation looks up (`"%lld items"`) and the values that fill it; nil when
        /// nothing is interpolated.
        package var _format: String?
        package var _values: [_LocalizationArgument] = []

        private enum CodingKeys: String, CodingKey { case key }

        public init(_ value: String) { key = value }
        public init(stringLiteral value: String) { key = value }
        public init(stringInterpolation: StringInterpolation) {
            key = stringInterpolation.output
            _arguments = stringInterpolation.arguments
            _format = stringInterpolation.format
            _values = stringInterpolation.values
        }

        /// The table's entry filled with the values, else the literal with its values in place.
        func _resolve(table: String?, bundle: Bundle, locale: Locale) -> String {
            guard let format = _format else { return bundle.localizedString(forKey: key, value: key, table: table) }
            return bundle._localizedFormat(forKey: format, table: table, arguments: _values.map(\.value), locale: locale) ?? key
        }
        public static func == (lhs: Self, rhs: Self) -> Bool { lhs.key == rhs.key }
        public func hash(into hasher: inout Hasher) { hasher.combine(key) }

        public var debugDescription: String { key }

        public struct StringInterpolation: StringInterpolationProtocol, Sendable {
            package var output = ""
            package var arguments: [Range<Int>] = []
            package var format = ""
            package var values: [_LocalizationArgument] = []
            private var length = 0
            public init(literalCapacity: Int, interpolationCount: Int) { output.reserveCapacity(literalCapacity) }
            public mutating func appendLiteral(_ literal: String) {
                output += literal
                format += literal.replacingOccurrences(of: "%", with: "%%")
                length += literal.count
            }
            private mutating func argument(_ text: String, _ specifier: String = "%@", _ value: _LocalizationArgument? = nil) {
                output += text
                format += specifier
                values.append(value ?? .object(text))
                arguments.append(length..<length + text.count)
                length += text.count
            }
            public mutating func appendInterpolation(_ string: String) { argument(string) }
            public mutating func appendInterpolation(_ value: Int) { argument(String(value), "%lld", .signed(Int64(value))) }
            public mutating func appendInterpolation(_ value: Int32) { argument(String(value), "%d", .signed(Int64(value))) }
            public mutating func appendInterpolation(_ value: Int64) { argument(String(value), "%lld", .signed(value)) }
            public mutating func appendInterpolation(_ value: UInt) { argument(String(value), "%llu", .unsigned(UInt64(value))) }
            public mutating func appendInterpolation(_ value: UInt64) { argument(String(value), "%llu", .unsigned(value)) }
            public mutating func appendInterpolation(_ value: Double) { argument(String(describing: value), "%lf", .double(value)) }
            public mutating func appendInterpolation(_ value: Float) { argument(String(describing: value), "%f", .double(Double(value))) }
            public mutating func appendInterpolation<T>(_ value: T) { argument(String(describing: value)) }
            /// A value written with a printf specifier: `"\(count, specifier: "%02d")"`.
            public mutating func appendInterpolation<T>(_ value: T, specifier: String) {
                argument(_PrintfFormat.format(specifier, [value]), specifier, _LocalizationArgument(value))
            }
            /// A value written by a format style: `"\(date, format: .dateTime.year())"`.
            public mutating func appendInterpolation<F: FormatStyle>(_ input: F.FormatInput, format: F) where F.FormatOutput == String {
                argument(format.format(input))
            }
        }
    }
}

/// A value interpolated into a localization value, as its format specifier reads it.
package enum _LocalizationArgument: Sendable {
    case signed(Int64)
    case unsigned(UInt64)
    case double(Double)
    case object(String)

    init(_ value: Any) {
        switch value {
        case let v as Int: self = .signed(Int64(v))
        case let v as Int32: self = .signed(Int64(v))
        case let v as Int64: self = .signed(v)
        case let v as UInt: self = .unsigned(UInt64(v))
        case let v as UInt32: self = .unsigned(UInt64(v))
        case let v as UInt64: self = .unsigned(v)
        case let v as Double: self = .double(v)
        case let v as Float: self = .double(Double(v))
        default: self = .object(String(describing: value))
        }
    }

    var value: Any {
        switch self {
        case .signed(let v): return v
        case .unsigned(let v): return v
        case .double(let v): return v
        case .object(let v): return v
        }
    }
}

#endif

#if os(WASI) || os(Linux)
/// A type that names itself with a localizable string (AppIntents' display representations).
public protocol CustomLocalizedStringResourceConvertible {
    var localizedStringResource: LocalizedStringResource { get }
}

/// A reference to a localizable string, accessible from another process.
public struct LocalizedStringResource: Hashable, Sendable, Codable, CustomStringConvertible,
                                       ExpressibleByStringLiteral, ExpressibleByStringInterpolation {
    /// Where a resource's strings are looked up.
    public enum BundleDescription: Hashable, Sendable, Codable {
        case main
        case atURL(URL)
        /// A framework's bundle by the path it was built at; resolved like the main bundle here.
        case forClassPath(String)
    }

    public var key: String
    public var defaultValue: String
    public var table: String?
    public var locale: Locale
    public var bundle: BundleDescription

    public init(_ keyAndValue: String, table: String? = nil, locale: Locale = .current, bundle: BundleDescription = .main, comment: StaticString? = nil) {
        key = keyAndValue
        defaultValue = keyAndValue
        self.table = table
        self.locale = locale
        self.bundle = bundle
    }

    public init(_ key: StaticString, defaultValue: String, table: String? = nil, locale: Locale = .current, bundle: BundleDescription = .main, comment: StaticString? = nil) {
        self.key = "\(key)"
        self.defaultValue = defaultValue
        self.table = table
        self.locale = locale
        self.bundle = bundle
    }

    public init(stringLiteral value: String) { self.init(value) }
    public init(stringInterpolation: DefaultStringInterpolation) { self.init(String(stringInterpolation: stringInterpolation)) }

    /// The string the tables give the key, else the default value.
    var resolved: String { Bundle.main.localizedString(forKey: key, value: defaultValue, table: table) }

    public var description: String { resolved }

    public static func == (lhs: LocalizedStringResource, rhs: LocalizedStringResource) -> Bool {
        lhs.key == rhs.key && lhs.defaultValue == rhs.defaultValue && lhs.table == rhs.table && lhs.bundle == rhs.bundle
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(key)
        hasher.combine(table)
    }

    private enum CodingKeys: String, CodingKey { case key, defaultValue, table, bundle }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        key = try container.decode(String.self, forKey: .key)
        defaultValue = try container.decodeIfPresent(String.self, forKey: .defaultValue) ?? key
        table = try container.decodeIfPresent(String.self, forKey: .table)
        bundle = try container.decodeIfPresent(BundleDescription.self, forKey: .bundle) ?? .main
        locale = .current
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(key, forKey: .key)
        try container.encode(defaultValue, forKey: .defaultValue)
        try container.encodeIfPresent(table, forKey: .table)
        try container.encode(bundle, forKey: .bundle)
    }
}

extension LocalizedStringResource.BundleDescription {
    /// The current module's resource bundle: `LocalizedStringResource("key", defaultValue: "…",
    /// bundle: .module)` in a package. SwiftPM writes this member into each package target only
    /// when it builds for an Apple platform; here a target's strings resolve like the main
    /// bundle's (see `resolved`), so it is `.main`. A target that declares its own `module`
    /// shadows this one.
    public static var module: Self { .main }
}
#endif
