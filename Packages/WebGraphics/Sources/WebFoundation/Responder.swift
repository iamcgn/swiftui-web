// Stand-ins for the Foundation types the frameworks' keyboard and command API names, which
// FoundationEssentials lacks on wasm: `CharacterSet` (predicate-based: the named sets, a set of
// characters, unions and inversion), `Selector` (a command name, as `#selector` has no runtime
// to resolve against) and `NSItemProvider` carrying a string. Linux also needs the latter two;
// Apple platforms use Foundation's declarations.
#if os(WASI)

/// A set of Unicode scalars, by predicate, which also keeps its members when they are few and
/// known (a set built from strings and array literals, and their unions and intersections), so
/// the subset tests answer at once for those.
public struct CharacterSet: @unchecked Sendable {
    private let predicate: (Unicode.Scalar) -> Bool
    private let finite: Set<Unicode.Scalar>?

    public init() { self.init(scalars: []) }
    private init(_ predicate: @escaping (Unicode.Scalar) -> Bool) { self.predicate = predicate; finite = nil }
    private init(scalars: Set<Unicode.Scalar>) { predicate = { scalars.contains($0) }; finite = scalars }

    /// The scalars of `string`.
    public init(charactersIn string: String) { self.init(scalars: Set(string.unicodeScalars)) }

    /// The scalars in `range` (`"a"..."z"`).
    public init(charactersIn range: ClosedRange<Unicode.Scalar>) { self.init { range.contains($0) } }
    public init(charactersIn range: Range<Unicode.Scalar>) { self.init { range.contains($0) } }

    public func contains(_ member: Unicode.Scalar) -> Bool { predicate(member) }

    public var inverted: CharacterSet { CharacterSet { !self.predicate($0) } }
    public func union(_ other: CharacterSet) -> CharacterSet {
        if let finite, let more = other.finite { return CharacterSet(scalars: finite.union(more)) }
        return CharacterSet { self.predicate($0) || other.predicate($0) }
    }
    public func intersection(_ other: CharacterSet) -> CharacterSet {
        if let finite { return CharacterSet(scalars: finite.filter(other.predicate)) }
        if let more = other.finite { return CharacterSet(scalars: more.filter(predicate)) }
        return CharacterSet { self.predicate($0) && other.predicate($0) }
    }
    public func subtracting(_ other: CharacterSet) -> CharacterSet {
        if let finite { return CharacterSet(scalars: finite.filter { !other.predicate($0) }) }
        return CharacterSet { self.predicate($0) && !other.predicate($0) }
    }
    public mutating func insert(charactersIn string: String) { self = union(CharacterSet(charactersIn: string)) }
    public mutating func formUnion(_ other: CharacterSet) { self = union(other) }

    /// Whether every member is also in `other`. A set given only by its predicate is checked
    /// against every scalar, which takes a moment.
    public func isSubset(of other: CharacterSet) -> Bool {
        if let finite { return finite.allSatisfy(other.predicate) }
        return Self.everyScalar { !self.predicate($0) || other.predicate($0) }
    }
    public func isSuperset(of other: CharacterSet) -> Bool { other.isSubset(of: self) }
    public func isDisjoint(with other: CharacterSet) -> Bool {
        if let finite { return !finite.contains(where: other.predicate) }
        if let more = other.finite { return !more.contains(where: predicate) }
        return Self.everyScalar { !self.predicate($0) || !other.predicate($0) }
    }
    public var isEmpty: Bool { finite?.isEmpty ?? Self.everyScalar { !self.predicate($0) } }

    /// Whether `test` holds for every Unicode scalar.
    private static func everyScalar(_ test: (Unicode.Scalar) -> Bool) -> Bool {
        for value in UInt32(0)...0x10FFFF {
            guard let scalar = Unicode.Scalar(value) else { continue }
            if !test(scalar) { return false }
        }
        return true
    }

    public static let letters = CharacterSet { $0.properties.isAlphabetic }
    public static let uppercaseLetters = CharacterSet { $0.properties.isUppercase }
    public static let lowercaseLetters = CharacterSet { $0.properties.isLowercase }
    public static let decimalDigits = CharacterSet { $0.properties.generalCategory == .decimalNumber }
    public static let alphanumerics = CharacterSet { $0.properties.isAlphabetic || $0.properties.numericType != nil }
    public static let whitespaces = CharacterSet { $0.properties.isWhitespace && $0 != "\n" && $0 != "\r" }
    public static let newlines = CharacterSet { ["\n", "\r", "\u{85}", "\u{2028}", "\u{2029}", "\u{0B}", "\u{0C}"].contains($0) }
    public static let whitespacesAndNewlines = CharacterSet { $0.properties.isWhitespace }
    public static let punctuationCharacters = CharacterSet {
        switch $0.properties.generalCategory {
        case .connectorPunctuation, .dashPunctuation, .openPunctuation, .closePunctuation, .initialPunctuation, .finalPunctuation, .otherPunctuation: return true
        default: return false
        }
    }
    public static let symbols = CharacterSet {
        switch $0.properties.generalCategory {
        case .mathSymbol, .currencySymbol, .modifierSymbol, .otherSymbol: return true
        default: return false
        }
    }
    public static let controlCharacters = CharacterSet { $0.properties.generalCategory == .control }
    /// Titlecase letters (category Lt): "ǅ".
    public static let capitalizedLetters = CharacterSet { $0.properties.generalCategory == .titlecaseLetter }
    /// Combining marks (categories Mn, Mc and Me), which attach to the character before them.
    public static let nonBaseCharacters = CharacterSet {
        switch $0.properties.generalCategory {
        case .nonspacingMark, .spacingMark, .enclosingMark: return true
        default: return false
        }
    }
    /// Scalars with a canonical decomposition, such as "é" (e and a combining acute accent).
    public static let decomposables = CharacterSet { !String($0).decomposedStringWithCanonicalMapping.unicodeScalars.elementsEqual([$0]) }
    /// Scalars Unicode leaves unassigned, the noncharacters among them.
    public static let illegalCharacters = CharacterSet { $0.properties.generalCategory == .unassigned }
}

/// `["\""]`, as `trimmingCharacters(in:)` and `components(separatedBy:)` take a set.
extension CharacterSet: ExpressibleByArrayLiteral {
    public init(arrayLiteral elements: Unicode.Scalar...) { self.init(scalars: Set(elements)) }
}

extension CharacterSet {
    /// The scalars of a sequence (`CharacterSet(hyphenLikeScalars)`, as `SetAlgebra` makes one).
    public init<S: Sequence>(_ sequence: S) where S.Element == Unicode.Scalar { self.init(scalars: Set(sequence)) }
}

#endif

#if !canImport(ObjectiveC) && !os(WASI)
// On wasm without the runtime, Selector is SwiftFoundation's (beside NSObject, whose members take it).

/// A command name (`onCommand`); `#selector` needs an Objective-C runtime, so commands are
/// named by their selector string ("copy:", "selectAll:").
public struct Selector: Hashable, Sendable, ExpressibleByStringLiteral, CustomStringConvertible {
    public let name: String
    public init(_ name: String) { self.name = name }
    public init(stringLiteral value: String) { self.name = value }
    public var description: String { name }
}

#endif

#if canImport(ObjectiveC)
extension Selector {
    /// The selector's name, as the stand-in without a runtime spells it.
    public var name: String { String(_sel: self) }
}
#endif

#if os(WASI) && canImport(ObjectiveC)
/// The runtime name of a class (Foundation's; `@UIApplicationMain` names its delegate with it).
public func NSStringFromClass(_ aClass: AnyClass) -> String { String(cString: class_getName(aClass)) }

/// The class the runtime knows by `aClassName`, or nil.
public func NSClassFromString(_ aClassName: String) -> AnyClass? { objc_getClass(aClassName) as? AnyClass }
#endif

#if os(WASI) && !canImport(ObjectiveC)
/// The class's name as Swift spells it, module first (what Apple's gives a Swift class).
public func NSStringFromClass(_ aClass: AnyClass) -> String { String(reflecting: aClass) }
#endif

#if os(WASI)
/// The selector with this name (registered with the runtime when there is one).
public func NSSelectorFromString(_ aSelectorName: String) -> Selector { Selector(aSelectorName) }
/// The selector's name.
public func NSStringFromSelector(_ aSelector: Selector) -> String { aSelector.name }
#endif

#if !canImport(Darwin)

/// An item for the pasteboard commands: a string, or a value with a type identifier.
public final class NSItemProvider: @unchecked Sendable {
    public private(set) var registeredTypeIdentifiers: [String] = []
    private var items: [String: Any] = [:]

    public init() {}

    /// An item carrying `object` (a string registers as UTF-8 plain text).
    public convenience init(object: String) {
        self.init()
        registerItem(object, typeIdentifier: "public.utf8-plain-text")
    }

    #if !os(WASI)
    /// Foundation clients commonly pass NSString, as Apple's NSItemProvider requires.
    public convenience init(object: NSString) { self.init(object: object as String) }
    #else
    /// An item carrying a string object (`text as NSString`, as Apple's takes it).
    public convenience init(object: _WebNSString) { self.init(object: object.string) }
    #endif

    /// An item carrying a file, named after it: registered first as the type its filename
    /// extension names (`public.data` for one nobody declares), as Apple's is, so an image
    /// importer receives a PNG's bytes, and then as a file URL. Returns nil for a URL that is not
    /// a file URL.
    public convenience init?(contentsOf fileURL: URL?) {
        guard let fileURL, fileURL.isFileURL else { return nil }
        self.init()
        suggestedName = fileURL.lastPathComponent
        let type = _UTTypeTable.identifier(forFilenameExtension: fileURL.pathExtension) ?? "public.data"
        registerItem(fileURL, typeIdentifier: type)
        registerItem(fileURL, typeIdentifier: "public.file-url")
    }

    /// The name a receiver should give the item if it saves it to a file.
    public var suggestedName: String?

    public convenience init(item: Any?, typeIdentifier: String?) {
        self.init()
        if let item, let typeIdentifier { registerItem(item, typeIdentifier: typeIdentifier) }
    }

    public func registerItem(_ item: Any, typeIdentifier: String) {
        items[typeIdentifier] = item
        registeredTypeIdentifiers.append(typeIdentifier)
    }

    public func hasItemConformingToTypeIdentifier(_ typeIdentifier: String) -> Bool {
        registeredTypeIdentifiers.contains(typeIdentifier)
            || (_textTypeIdentifiers.contains(typeIdentifier) && registeredTypeIdentifiers.contains(where: _textTypeIdentifiers.contains))
    }

    /// The item registered for `typeIdentifier`, delivered at once.
    public func loadItem(forTypeIdentifier typeIdentifier: String, options: [AnyHashable: Any]? = nil, completionHandler: ((Any?, Error?) -> Void)?) {
        completionHandler?(items[typeIdentifier] ?? (_textTypeIdentifiers.contains(typeIdentifier) ? _text : nil), nil)
    }

    /// The string the item carries, if any.
    public var _text: String? {
        for identifier in registeredTypeIdentifiers where _textTypeIdentifiers.contains(identifier) {
            if let text = items[identifier] as? String { return text }
        }
        return nil
    }
}

private let _textTypeIdentifiers: Set<String> = ["public.utf8-plain-text", "public.plain-text", "public.text"]

#endif


#if os(WASI)
// MARK: - Percent encoding with the URL character sets (with or without the Objective-C runtime)

extension CharacterSet {
    private static let unreserved = CharacterSet { $0.isASCII && ($0.properties.isAlphabetic || ("0"..."9").contains($0) || "-._~".unicodeScalars.contains($0)) }
    private static func allowed(_ extra: String) -> CharacterSet { unreserved.union(CharacterSet(charactersIn: extra)) }
    /// The sets `URLComponents` allows in each part (RFC 3986 as Foundation applies it).
    public static let urlQueryAllowed = allowed("!$&'()*+,;=:@/?")
    public static let urlPathAllowed = allowed("!$&'()*+,;=:@/")
    public static let urlHostAllowed = allowed("!$&'()*+,;=:[]")
    public static let urlUserAllowed = allowed("!$&'()*+,;=")
    public static let urlPasswordAllowed = allowed("!$&'()*+,;=")
    public static let urlFragmentAllowed = allowed("!$&'()*+,;=:@/?")
}

extension StringProtocol {
    /// The string with every byte of a scalar outside `allowedCharacters` as `%XX`.
    public func addingPercentEncoding(withAllowedCharacters allowedCharacters: CharacterSet) -> String? {
        var result = ""
        for scalar in String(self).unicodeScalars {
            if allowedCharacters.contains(scalar) {
                result.unicodeScalars.append(scalar)
            } else {
                for byte in String(scalar).utf8 { result += "%" + String(byte, radix: 16, uppercase: true).leftPadded(to: 2) }
            }
        }
        return result
    }

    /// The string with its `%XX` escapes decoded; nil when a sequence is not valid UTF-8.
    public var removingPercentEncoding: String? {
        var bytes: [UInt8] = []
        var iterator = String(self).utf8.makeIterator()
        while let byte = iterator.next() {
            if byte == UInt8(ascii: "%") {
                guard let high = iterator.next(), let low = iterator.next(),
                      let value = UInt8(String(decoding: [high, low], as: UTF8.self), radix: 16) else { return nil }
                bytes.append(value)
            } else {
                bytes.append(byte)
            }
        }
        return String(validating: bytes, as: UTF8.self)
    }
}

extension String {
    fileprivate func leftPadded(to width: Int) -> String { count >= width ? self : String(repeating: "0", count: width - count) + self }
}
#endif
