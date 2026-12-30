// `PersonNameComponents`, which FoundationEssentials lacks on wasm (it lives with ICU's
// formatters): the parts of a person's name, as Sign in with Apple's credential and contact
// forms carry them. Formatting joins the parts in the English order ("Dr. Jane Q. Appleseed Jr."
// in the long style, "Jane Appleseed" by default, "JA" abbreviated).
#if os(WASI)

public struct PersonNameComponents: Hashable, Codable, Sendable, CustomStringConvertible {
    public var namePrefix: String?
    public var givenName: String?
    public var middleName: String?
    public var familyName: String?
    public var nameSuffix: String?
    public var nickname: String?
    /// The name as it sounds, for names whose spelling does not say.
    public var phoneticRepresentation: PersonNameComponents? {
        get { _phonetic?.first }
        set { _phonetic = newValue.map { [$0] } }
    }
    private var _phonetic: [PersonNameComponents]?

    public init() {}

    public init(namePrefix: String? = nil, givenName: String? = nil, middleName: String? = nil, familyName: String? = nil,
                nameSuffix: String? = nil, nickname: String? = nil, phoneticRepresentation: PersonNameComponents? = nil) {
        self.namePrefix = namePrefix
        self.givenName = givenName
        self.middleName = middleName
        self.familyName = familyName
        self.nameSuffix = nameSuffix
        self.nickname = nickname
        self.phoneticRepresentation = phoneticRepresentation
    }

    /// How much of the name a formatted name shows.
    public enum _Style: Sendable { case short, medium, long, abbreviated }

    /// The given and family names ("Jane Appleseed").
    public func formatted() -> String { _formatted(.medium) }

    public func _formatted(_ style: _Style) -> String {
        func join(_ parts: [String?]) -> String { parts.compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ") }
        // A Chinese, Japanese or Korean name is written family name first, with no space
        // ("山田太郎", "홍길동"), as Foundation writes a name in those scripts.
        if style == .medium || style == .long, isEasternName, let familyName, let givenName {
            return familyName + givenName
        }
        switch style {
        case .short: return join([nickname ?? givenName ?? familyName])
        case .medium: return join([givenName, familyName])
        case .long: return join([namePrefix, givenName, middleName, familyName, nameSuffix])
        case .abbreviated: return [givenName, familyName].compactMap { $0?.first.map(String.init) }.joined()
        }
    }

    /// Whether the given and family names are both in Han, kana or Hangul.
    private var isEasternName: Bool {
        guard let givenName, let familyName, !givenName.isEmpty, !familyName.isEmpty else { return false }
        func eastern(_ scalar: Unicode.Scalar) -> Bool {
            switch scalar.value {
            case 0x3040...0x30FF, 0x3400...0x4DBF, 0x4E00...0x9FFF, 0xF900...0xFAFF, 0x1100...0x11FF, 0x3130...0x318F,
                 0xAC00...0xD7AF, 0x20000...0x2FA1F, 0x31F0...0x31FF, 0xFF66...0xFF9F: return true
            default: return false
            }
        }
        return (givenName + familyName).unicodeScalars.allSatisfy(eastern)
    }

    public var description: String { _formatted(.long) }
}

extension PersonNameComponents {
    /// Writes a name in one of the four lengths ("Jane", "Jane Appleseed", "Dr. Jane Q.
    /// Appleseed Jr.", "JA"), in the English order.
    public struct FormatStyle: WebFoundation.FormatStyle, Hashable, Codable, Sendable {
        public enum Style: Int, Hashable, Codable, Sendable {
            case short, medium, long, abbreviated
            var _style: PersonNameComponents._Style {
                switch self {
                case .short: .short
                case .medium: .medium
                case .long: .long
                case .abbreviated: .abbreviated
                }
            }
        }
        public var style: Style
        public var locale: Locale
        public init(style: Style = .medium, locale: Locale = .autoupdatingCurrent) {
            self.style = style
            self.locale = locale
        }
        public func format(_ value: PersonNameComponents) -> String { value._formatted(style._style) }
        public func locale(_ locale: Locale) -> Self { var copy = self; copy.locale = locale; return copy }
    }

    /// The name written by `style`.
    public func formatted<S: WebFoundation.FormatStyle>(_ style: S) -> S.FormatOutput where S.FormatInput == PersonNameComponents {
        style.format(self)
    }
}

extension FormatStyle where Self == PersonNameComponents.FormatStyle {
    /// A name written in `style` (`name.formatted(.name(style: .long))`).
    public static func name(style: PersonNameComponents.FormatStyle.Style) -> PersonNameComponents.FormatStyle {
        PersonNameComponents.FormatStyle(style: style)
    }
}

/// Writes names and reads them back, in the English order.
open class PersonNameComponentsFormatter: Formatter, @unchecked Sendable {
    public enum Style: Int, Sendable {
        case `default` = 0, short, medium, long, abbreviated
    }
    public struct Options: OptionSet, Hashable, Sendable {
        public let rawValue: UInt
        public init(rawValue: UInt) { self.rawValue = rawValue }
        /// The phonetic spelling instead of the name.
        public static let phonetic = Options(rawValue: 1 << 1)
    }

    open var style: Style = .default
    /// Writes the name's phonetic representation, when it has one.
    open var isPhonetic = false
    open var locale: Locale! = .autoupdatingCurrent

    public override init() { super.init() }

    /// The name written as one line of the formatter's style.
    open func string(from components: PersonNameComponents) -> String {
        let name = isPhonetic ? (components.phoneticRepresentation ?? components) : components
        switch style {
        case .default, .medium: return name._formatted(.medium)
        case .short: return name._formatted(.short)
        case .long: return name._formatted(.long)
        case .abbreviated: return name._formatted(.abbreviated)
        }
    }

    open override func string(for obj: Any?) -> String? {
        (obj as? PersonNameComponents).map { string(from: $0) }
    }

    /// The name written in `nameFormatStyle`.
    open class func localizedString(from components: PersonNameComponents, style nameFormatStyle: Style, options nameOptions: Options = []) -> String {
        let formatter = PersonNameComponentsFormatter()
        formatter.style = nameFormatStyle
        formatter.isPhonetic = nameOptions.contains(.phonetic)
        return formatter.string(from: components)
    }

    /// The parts of a name written in English order: a leading title (Dr., Mr., Ms., Mrs.,
    /// Prof.) is the prefix, a trailing Jr., Sr., II, III, IV or a degree the suffix, the first
    /// word left the given name, the last the family name, and any between the middle name.
    /// "Appleseed, Jane" reads family name first. Nil for text with no name in it.
    open func personNameComponents(from string: String) -> PersonNameComponents? {
        var text = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        var components = PersonNameComponents()
        if let comma = text.firstIndex(of: ","), !text[text.index(after: comma)...].contains(",") {
            let family = text[..<comma].trimmingCharacters(in: .whitespaces)
            let rest = text[text.index(after: comma)...].trimmingCharacters(in: .whitespaces)
            let suffixes: Set<String> = ["jr", "jr.", "sr", "sr.", "ii", "iii", "iv", "phd", "ph.d.", "md", "m.d.", "esq", "esq."]
            if suffixes.contains(rest.lowercased()) {
                text = family
                components.nameSuffix = rest
            } else if !family.contains(" ") {
                let given = rest.split(separator: " ").map(String.init)
                components.familyName = family
                components.givenName = given.first
                if given.count > 1 { components.middleName = given.dropFirst().joined(separator: " ") }
                return components
            }
        }
        var words = text.split(separator: " ").map(String.init)
        let prefixes: Set<String> = ["mr", "mr.", "mrs", "mrs.", "ms", "ms.", "miss", "dr", "dr.", "prof", "prof.", "sir", "dame"]
        let suffixes: Set<String> = ["jr", "jr.", "sr", "sr.", "ii", "iii", "iv", "phd", "ph.d.", "md", "m.d.", "esq", "esq."]
        if words.count > 1, let first = words.first, prefixes.contains(first.lowercased()) {
            components.namePrefix = first
            words.removeFirst()
        }
        if words.count > 1, let last = words.last, suffixes.contains(last.lowercased()) {
            components.nameSuffix = last
            words.removeLast()
        }
        guard let given = words.first else { return nil }
        components.givenName = given
        if words.count > 1 { components.familyName = words.last }
        if words.count > 2 { components.middleName = words.dropFirst().dropLast().joined(separator: " ") }
        return components
    }
}
#endif
