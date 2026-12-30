// `NSString` and `NSRegularExpression` on wasm (decision 0021, the Ember app's favourites page
// scrape: `html as NSString`, a pattern's matches by `NSRange`). FoundationEssentials has
// neither, and a regular-expression engine of its own would be most of a megabyte of wasm
// (`_StringProcessing`, the size trap of pf-web-foundation-gaps): the pattern runs on the
// browser's `RegExp` instead, through `_RegexHost`, whose strings are UTF-16 as NSString's
// ranges are — an index the host reports is the index the app indexes with. ICU and
// ECMAScript patterns agree on what apps write (`\d`, groups, classes, quantifiers); the
// corners where they differ (possessive quantifiers, `\p{...}` without the `u` flag,
// lookbehind in older engines) are the host's. Without a host the initializer throws.
//
// `NSString` is on both SDKs. The interop SDK's compiler (decision 0023) takes a single
// declaration named `NSString` in the module named Foundation as Apple's Foundation being
// present and emits `@UIApplicationMain`'s entry against UIKit's Objective-C module, which that
// SDK has not (`emitArtificialTopLevel` asserts); the Foundation shadow declares a second,
// uncallable `NSString` function so that lookup finds two (Packages/Shadows, Foundation.swift).
#if os(WASI)
/// Foundation's name for the string object (`_WebNSString`, see above).
public typealias NSString = _WebNSString

/// A plain-text Unicode string object, bridged from `String` (`as NSString`). An `NSObject`
/// with the Objective-C runtime, as Foundation's is, so `key as NSString` goes where an
/// `NSObject` does (RevenueCat's `[String: NSObject]` attribute dictionaries). Its subclass
/// `NSMutableString` (NSMutableString.swift) changes the characters in place.
public class _WebNSString: _WebObjectBase, ExpressibleByStringLiteral, @unchecked Sendable {
    /// The characters. Only `NSMutableString` sets them.
    public internal(set) var string: String { didSet { _units = nil } }
    private var _units: [UInt16]?
    /// The UTF-16 units, as NSString indexes them (made once per change of the characters).
    var utf16: [UInt16] {
        if let units = _units { return units }
        let units = Array(string.utf16)
        _units = units
        return units
    }

    /// Required, so `self.init(string:)` on any string class's metatype makes one (GRDB's
    /// `NSString.fromDatabaseValue`), as it does with Foundation's Objective-C initializer.
    public required init(string: String) {
        self.string = string
        super.init()
    }
    public override init() {
        string = ""
        super.init()
    }
    /// `NSMutableString(string: other)` with an `NSString`, as Foundation's `-initWithString:` takes
    /// one (Runestone keeps its text this way); a literal still picks the `String` form.
    public convenience init(string aString: _WebNSString) { self.init(string: aString.string) }
    /// `let key: NSString = "name"`, as Foundation's bridged string takes a literal.
    public required convenience init(stringLiteral value: String) { self.init(string: value) }
    public required convenience init(extendedGraphemeClusterLiteral value: String) { self.init(string: value) }
    public required convenience init(unicodeScalarLiteral value: String) { self.init(string: value) }

    /// The number of UTF-16 code units.
    public var length: Int { string.utf16.count }

    public func substring(with range: NSRange) -> String { string.substring(with: range) }
    public func substring(from index: Int) -> String { string.substring(from: index) }
    public func substring(to index: Int) -> String { string.substring(to: index) }
    public func character(at index: Int) -> UInt16 { utf16[index] }
    public func range(of searchString: String) -> NSRange {
        guard let found = string.range(of: searchString) else { return .notFound }
        return NSRange(found, in: string)
    }
    public func replacingOccurrences(of target: String, with replacement: String) -> String { string.replacingOccurrences(of: target, with: replacement) }
    /// The string with the UTF-16 range replaced, as a text field's delegate builds the text an
    /// edit would leave.
    public func replacingCharacters(in range: NSRange, with replacement: String) -> String {
        var units = utf16
        units.replaceSubrange(range.location..<range.location + range.length, with: Array(replacement.utf16))
        return String(decoding: units, as: UTF16.self)
    }
    public var lastPathComponent: String { URL(fileURLWithPath: string).lastPathComponent }
    public var pathExtension: String { URL(fileURLWithPath: string).pathExtension }
    public var lowercased: String { string.lowercased() }
    public var uppercased: String { string.uppercased() }
    #if canImport(ObjectiveC)
    public override var description: String { string }
    public override var hash: Int { string.hashValue }
    /// Equal to another string object with the same characters, as Foundation's `isEqual(_:)`.
    public override func isEqual(_ object: Any?) -> Bool { (object as? NSString)?.string == string }
    #else
    public var description: String { string }
    public var hashValue: Int { string.hashValue }
    public func hash(into hasher: inout Hasher) { hasher.combine(string) }
    public static func == (lhs: NSString, rhs: NSString) -> Bool { lhs.string == rhs.string }
    #endif
    public func isEqual(to aString: String) -> Bool { string == aString }

    /// The number at the start of the string, after any whitespace (0 when there is none), as
    /// Foundation reads it: `("12.5 kg" as NSString).doubleValue` is 12.5.
    public var doubleValue: Double { Double(Self.leadingNumber(string, fraction: true)) ?? 0 }
    public var floatValue: Float { Float(doubleValue) }
    /// The integer at the start of the string (0 when there is none; clamped to the type's range).
    public var integerValue: Int {
        let digits = Self.leadingNumber(string, fraction: false)
        if let value = Int(digits) { return value }
        return digits.isEmpty ? 0 : (digits.hasPrefix("-") ? Int.min : Int.max)
    }
    public var intValue: Int32 { Int32(clamping: integerValue) }
    public var longLongValue: Int64 { Int64(integerValue) }
    /// True when the string starts, after whitespace and zeros, with Y, y, T, t or a digit 1-9.
    public var boolValue: Bool {
        var rest = string.drop { $0 == " " || $0 == "\t" || $0 == "\n" || $0 == "\r" }
        if rest.first == "+" || rest.first == "-" { rest = rest.dropFirst() }
        rest = rest.drop { $0 == "0" }
        guard let first = rest.first else { return false }
        return "YyTt123456789".contains(first)
    }

    /// The longest prefix (after whitespace) that reads as a number: a sign, digits and, with
    /// `fraction`, a decimal part and an exponent.
    static func leadingNumber(_ text: String, fraction: Bool) -> String {
        let chars = Array(text.unicodeScalars.drop { $0 == " " || $0 == "\t" || $0 == "\n" || $0 == "\r" })
        var i = 0
        func digits() -> Int {
            let start = i
            while i < chars.count, (48...57).contains(chars[i].value) { i += 1 }
            return i - start
        }
        if i < chars.count, chars[i] == "+" || chars[i] == "-" { i += 1 }
        var count = digits()
        if fraction, i < chars.count, chars[i] == "." {
            let dot = i
            i += 1
            let after = digits()
            if count + after == 0 { i = dot }
            count += after
        }
        guard count > 0 else { return "" }
        if fraction, i < chars.count, chars[i] == "e" || chars[i] == "E" {
            let mark = i
            i += 1
            if i < chars.count, chars[i] == "+" || chars[i] == "-" { i += 1 }
            if digits() == 0 { i = mark }
        }
        var result = String.UnicodeScalarView()
        result.append(contentsOf: chars[0..<i])
        return String(result)
    }
}

#if !canImport(ObjectiveC)
extension _WebNSString: Hashable, CustomStringConvertible {}
#endif

extension String: @retroactive _ObjectiveCBridgeable {
    public typealias _ObjectiveCType = NSString
    public func _bridgeToObjectiveC() -> NSString { NSString(string: self) }
    public static func _forceBridgeFromObjectiveC(_ source: NSString, result: inout String?) { result = source.string }
    public static func _conditionallyBridgeFromObjectiveC(_ source: NSString, result: inout String?) -> Bool { result = source.string; return true }
    public static func _unconditionallyBridgeFromObjectiveC(_ source: NSString?) -> String { source?.string ?? "" }
}

/// What a host provides: a compiled pattern's matches over a string, as UTF-16 ranges.
public enum _RegexHost {
    /// A match: the whole range and each capture group's (location -1 for a group that did not take part).
    public struct Match: Sendable {
        public var ranges: [NSRange]
        public init(ranges: [NSRange]) { self.ranges = ranges }
    }
    /// `compile(pattern, flags)` returns nil for a pattern the engine rejects; `matches(handle, string, from, to)`
    /// every match within the UTF-16 range, in order.
    nonisolated(unsafe) public static var compile: ((_ pattern: String, _ flags: String) -> AnyObject?)?
    nonisolated(unsafe) public static var matches: ((_ handle: AnyObject, _ string: String, _ location: Int, _ length: Int) -> [Match])?
}

/// An immutable representation of a compiled regular expression that you apply to Unicode strings.
public final class NSRegularExpression: @unchecked Sendable {
    public struct Options: OptionSet, Hashable, Sendable {
        public let rawValue: UInt
        public init(rawValue: UInt) { self.rawValue = rawValue }
        public static let caseInsensitive = Options(rawValue: 1 << 0)
        public static let allowCommentsAndWhitespace = Options(rawValue: 1 << 1)
        public static let ignoreMetacharacters = Options(rawValue: 1 << 2)
        public static let dotMatchesLineSeparators = Options(rawValue: 1 << 3)
        public static let anchorsMatchLines = Options(rawValue: 1 << 4)
        public static let useUnixLineSeparators = Options(rawValue: 1 << 5)
        public static let useUnicodeWordBoundaries = Options(rawValue: 1 << 6)
    }

    public struct MatchingOptions: OptionSet, Hashable, Sendable {
        public let rawValue: UInt
        public init(rawValue: UInt) { self.rawValue = rawValue }
        public static let reportProgress = MatchingOptions(rawValue: 1 << 0)
        public static let reportCompletion = MatchingOptions(rawValue: 1 << 1)
        public static let anchored = MatchingOptions(rawValue: 1 << 2)
        public static let withTransparentBounds = MatchingOptions(rawValue: 1 << 3)
        public static let withoutAnchoringBounds = MatchingOptions(rawValue: 1 << 4)
    }

    public struct _Error: Error, CustomStringConvertible {
        public let description: String
    }

    public let pattern: String
    public let options: Options
    public let numberOfCaptureGroups: Int
    private let handle: AnyObject

    /// Compiles the pattern on the host's engine; throws for a pattern it rejects or without a host.
    public init(pattern: String, options: Options = []) throws {
        self.pattern = pattern
        self.options = options
        guard let compile = _RegexHost.compile, _RegexHost.matches != nil else {
            throw _Error(description: "NSRegularExpression: no regular-expression engine in this host")
        }
        var flags = "g"
        if options.contains(.caseInsensitive) { flags += "i" }
        if options.contains(.anchorsMatchLines) { flags += "m" }
        if options.contains(.dotMatchesLineSeparators) { flags += "s" }
        let source = options.contains(.ignoreMetacharacters) ? NSRegularExpression.escapedPattern(for: pattern) : pattern
        guard let handle = compile(source, flags) else {
            throw _Error(description: "NSRegularExpression: the pattern “\(pattern)” is not valid")
        }
        self.handle = handle
        numberOfCaptureGroups = NSRegularExpression.countGroups(in: source)
    }

    /// Returns an array containing all the matches of the regular expression in the string.
    public func matches(in string: String, options: MatchingOptions = [], range: NSRange) -> [NSTextCheckingResult] {
        guard let find = _RegexHost.matches else { return [] }
        var results = find(handle, string, range.location, range.length).map { NSTextCheckingResult(ranges: $0.ranges, expression: self) }
        if options.contains(.anchored) { results = results.filter { $0.range.location == range.location } }
        return results
    }

    public func firstMatch(in string: String, options: MatchingOptions = [], range: NSRange) -> NSTextCheckingResult? {
        matches(in: string, options: options, range: range).first
    }

    public func numberOfMatches(in string: String, options: MatchingOptions = [], range: NSRange) -> Int {
        matches(in: string, options: options, range: range).count
    }

    public func rangeOfFirstMatch(in string: String, options: MatchingOptions = [], range: NSRange) -> NSRange {
        firstMatch(in: string, options: options, range: range)?.range ?? .notFound
    }

    public func enumerateMatches(in string: String, options: MatchingOptions = [], range: NSRange, using block: (NSTextCheckingResult?, MatchingFlags, UnsafeMutablePointer<ObjCBool>) -> Void) {
        var stop = ObjCBool(false)
        for match in matches(in: string, options: options, range: range) {
            block(match, [], &stop)
            if stop.boolValue { break }
        }
    }

    public struct MatchingFlags: OptionSet, Hashable, Sendable {
        public let rawValue: UInt
        public init(rawValue: UInt) { self.rawValue = rawValue }
        public static let progress = MatchingFlags(rawValue: 1 << 0)
        public static let completed = MatchingFlags(rawValue: 1 << 1)
        public static let hitEnd = MatchingFlags(rawValue: 1 << 2)
        public static let requiredEnd = MatchingFlags(rawValue: 1 << 3)
        public static let internalError = MatchingFlags(rawValue: 1 << 4)
    }

    /// The string with every match replaced by the template (`$1` for a group, `$0` the match).
    public func stringByReplacingMatches(in string: String, options: MatchingOptions = [], range: NSRange, withTemplate templ: String) -> String {
        let utf16 = Array(string.utf16)
        var out: [UInt16] = []
        var cursor = range.location
        for match in matches(in: string, options: options, range: range) {
            out += utf16[cursor..<match.range.location]
            out += Array(replacement(for: match, in: utf16, template: templ).utf16)
            cursor = match.range.location + match.range.length
        }
        out += utf16[cursor...]
        return String(decoding: out, as: UTF16.self)
    }

    /// Replaces every match in the mutable string with the template, in place, and answers how
    /// many it replaced (GRDB's inflections).
    @discardableResult
    public func replaceMatches(in string: NSMutableString, options: MatchingOptions = [], range: NSRange, withTemplate templ: String) -> Int {
        let count = numberOfMatches(in: string.string, options: options, range: range)
        if count > 0 {
            string.string = stringByReplacingMatches(in: string.string, options: options, range: range, withTemplate: templ)
        }
        return count
    }

    public func replacementString(for result: NSTextCheckingResult, in string: String, offset: Int, template templ: String) -> String {
        replacement(for: result, in: Array(string.utf16), template: templ)
    }

    private func replacement(for match: NSTextCheckingResult, in utf16: [UInt16], template: String) -> String {
        var out = ""
        var iterator = template.makeIterator()
        while let character = iterator.next() {
            if character == "\\", let next = iterator.next() { out.append(next); continue }
            if character == "$", let digit = iterator.next(), let index = Int(String(digit)) {
                let range = match.range(at: index)
                if range.location != NSNotFound { out += String(decoding: utf16[range.location..<range.location + range.length], as: UTF16.self) }
                continue
            }
            out.append(character)
        }
        return out
    }

    /// The string with the characters that have meaning in a pattern escaped.
    public class func escapedPattern(for string: String) -> String {
        var out = ""
        for character in string {
            if "\\^$.|?*+()[]{}".contains(character) { out.append("\\") }
            out.append(character)
        }
        return out
    }

    public class func escapedTemplate(for string: String) -> String {
        var out = ""
        for character in string {
            if "\\$".contains(character) { out.append("\\") }
            out.append(character)
        }
        return out
    }

    /// The capture groups a pattern opens: `(` not escaped, not `(?...` other than a named group.
    private static func countGroups(in pattern: String) -> Int {
        var count = 0
        var characters = Array(pattern)
        var index = 0
        var inClass = false
        while index < characters.count {
            let c = characters[index]
            if c == "\\" { index += 2; continue }
            if inClass { if c == "]" { inClass = false }; index += 1; continue }
            if c == "[" { inClass = true; index += 1; continue }
            if c == "(" {
                let next = index + 1 < characters.count ? characters[index + 1] : " "
                if next != "?" || (index + 2 < characters.count && characters[index + 2] == "<" && index + 3 < characters.count && characters[index + 3] != "=" && characters[index + 3] != "!") { count += 1 }
            }
            index += 1
        }
        characters.removeAll()
        return count
    }
}

/// An occurrence of textual content found during the analysis of a block of text, such as
/// when matching a regular expression.
public final class NSTextCheckingResult: @unchecked Sendable {
    public let regularExpression: NSRegularExpression?
    private let ranges: [NSRange]
    /// The link a data detector found (`.link` results only).
    public let url: URL?
    private let type: CheckingType

    init(ranges: [NSRange], expression: NSRegularExpression?) {
        self.ranges = ranges.isEmpty ? [.notFound] : ranges
        regularExpression = expression
        url = nil
        type = .regularExpression
    }

    /// A link result over `range` (what `NSDataDetector` returns, and Foundation's
    /// `NSTextCheckingResult.linkCheckingResult(range:url:)`).
    public class func linkCheckingResult(range: NSRange, url: URL) -> NSTextCheckingResult {
        NSTextCheckingResult(range: range, url: url)
    }

    private init(range: NSRange, url: URL) {
        ranges = [range]
        regularExpression = nil
        self.url = url
        type = .link
    }

    private init(range: NSRange, type: CheckingType, phoneNumber: String? = nil, date: Date? = nil, timeZone: TimeZone? = nil,
                 duration: TimeInterval = 0) {
        ranges = [range]
        regularExpression = nil
        url = nil
        self.type = type
        self.phoneNumber = phoneNumber
        self.date = date
        self.timeZone = timeZone
        self.duration = duration
    }

    /// A phone-number result over `range` (Foundation's `phoneNumberCheckingResult(range:phoneNumber:)`).
    public class func phoneNumberCheckingResult(range: NSRange, phoneNumber: String) -> NSTextCheckingResult {
        NSTextCheckingResult(range: range, type: .phoneNumber, phoneNumber: phoneNumber)
    }

    /// A date result over `range` (Foundation's `dateCheckingResult(range:date:)`).
    public class func dateCheckingResult(range: NSRange, date: Date) -> NSTextCheckingResult {
        NSTextCheckingResult(range: range, type: .date, date: date)
    }

    /// A date result with its zone and length.
    public class func dateCheckingResult(range: NSRange, date: Date, timeZone: TimeZone, duration: TimeInterval) -> NSTextCheckingResult {
        NSTextCheckingResult(range: range, type: .date, date: date, timeZone: timeZone, duration: duration)
    }

    public var range: NSRange { ranges[0] }
    public var numberOfRanges: Int { ranges.count }
    public func range(at idx: Int) -> NSRange { idx < ranges.count ? ranges[idx] : .notFound }
    public func range(withName name: String) -> NSRange { .notFound }
    public var resultType: CheckingType { type }

    /// The date a data detector found (`.date` results).
    public private(set) var date: Date?
    /// The time zone of a found date, when the text named one.
    public private(set) var timeZone: TimeZone?
    /// The length of a found date range; 0 for one date.
    public private(set) var duration: TimeInterval = 0
    /// The phone number a data detector found (`.phoneNumber` results), as written.
    public private(set) var phoneNumber: String?

    /// The kinds of result, by Foundation's raw values (`NSTextCheckingTypes` is the raw type).
    public struct CheckingType: OptionSet, Hashable, Sendable {
        public let rawValue: UInt64
        public init(rawValue: UInt64) { self.rawValue = rawValue }
        public static let orthography = CheckingType(rawValue: 1 << 0)
        public static let spelling = CheckingType(rawValue: 1 << 1)
        public static let grammar = CheckingType(rawValue: 1 << 2)
        public static let date = CheckingType(rawValue: 1 << 3)
        public static let address = CheckingType(rawValue: 1 << 4)
        public static let link = CheckingType(rawValue: 1 << 5)
        public static let quote = CheckingType(rawValue: 1 << 6)
        public static let dash = CheckingType(rawValue: 1 << 7)
        public static let replacement = CheckingType(rawValue: 1 << 8)
        public static let correction = CheckingType(rawValue: 1 << 9)
        public static let regularExpression = CheckingType(rawValue: 1 << 10)
        public static let phoneNumber = CheckingType(rawValue: 1 << 11)
        public static let transitInformation = CheckingType(rawValue: 1 << 12)
        public static let allSystemTypes = CheckingType(rawValue: 0xffff_ffff)
        public static let allCustomTypes = CheckingType(rawValue: 0xffff_ffff << 32)
        public static let allTypes = CheckingType(rawValue: UInt64.max)
    }
}

// Foundation's are NSObjects, so they compare and hash: an expression equals another with the
// same pattern and options, as `isEqual(_:)` says on Apple platforms, and a result is equal only
// to itself. A struct that keeps a compiled expression can then synthesize `Equatable` and
// `Hashable` (IceCubes' and MastodonKit's `HTMLString`).
extension NSRegularExpression: Hashable {
    public static func == (lhs: NSRegularExpression, rhs: NSRegularExpression) -> Bool {
        lhs === rhs || (lhs.pattern == rhs.pattern && lhs.options == rhs.options)
    }
    public func hash(into hasher: inout Hasher) {
        hasher.combine(pattern)
        hasher.combine(options)
    }
}

extension NSTextCheckingResult: Hashable {
    public static func == (lhs: NSTextCheckingResult, rhs: NSTextCheckingResult) -> Bool { lhs === rhs }
    public func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
}


#endif
