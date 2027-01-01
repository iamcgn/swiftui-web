// More of Foundation's formatting on wasm (decision 0017): list formatting
// (`["a", "b"].formatted()`), `Duration`'s time and units styles, `DateComponentsFormatter`
// with `NSCalendar.Unit`, `Locale.Language` and its parts, a locale's currency, and the app
// group container. English output, as the other stand-ins; held to Foundation's output on
// macOS and Linux by the root package's FrameworkTests.
//
// A module of its own, which `import Foundation` (Packages/Shadows) re-exports and `import
// SwiftUI` does not: on wasm a type's protocol conformances keep its code in every bundle that
// links its module, used or not, and these are ~100 KB that an app with no `import Foundation`
// (Counter) would ship (decision 0006's budget). `Decimal.FormatStyle` is in WebDecimalFormats:
// naming `Decimal` links Foundation's Decimal and what it reaches (3.4 MB, AttributedString and
// the collections among them) into every app that links the module that names it.
#if os(WASI)
import WebFoundation

// MARK: - Lists

/// The style that formats each string of a list as itself.
public struct StringStyle: FormatStyle, Hashable, Sendable {
    public init() {}
    public func format(_ value: String) -> String { value }
}

/// A type that formats lists of items with a separator and conjunction ("a, b, and c"), in the
/// locale's language where its list patterns are carried (ListPatterns.swift).
public struct ListFormatStyle<Style: FormatStyle, Base: Sequence>: FormatStyle where Style.FormatInput == Base.Element, Style.FormatOutput == String {
    /// Whether the list joins its items with "and" or "or".
    public enum ListType: Int, Codable, Hashable, Sendable { case and, or }
    /// How much the separators are shortened.
    public enum Width: Int, Codable, Hashable, Sendable { case standard, short, narrow }

    public var width: Width = .standard
    public var listType: ListType = .and
    public var locale: Locale = .current
    private let memberStyle: Style

    public init(memberStyle: Style) { self.memberStyle = memberStyle }

    public func format(_ value: Base) -> String {
        _ListPatterns.join(value.map { memberStyle.format($0) }, or: listType == .or, width: width.rawValue, localeIdentifier: locale.identifier)
    }

    public func locale(_ locale: Locale) -> Self { var copy = self; copy.locale = locale; return copy }
}

extension FormatStyle {
    /// A list whose items are formatted with `memberStyle`.
    public static func list<MemberStyle, Base>(memberStyle: MemberStyle, type: ListFormatStyle<MemberStyle, Base>.ListType,
                                               width: ListFormatStyle<MemberStyle, Base>.Width = .standard) -> Self where Self == ListFormatStyle<MemberStyle, Base> {
        var style = ListFormatStyle<MemberStyle, Base>(memberStyle: memberStyle)
        style.listType = type
        style.width = width
        return style
    }

    /// A list of strings.
    public static func list<Base>(type: ListFormatStyle<StringStyle, Base>.ListType,
                                  width: ListFormatStyle<StringStyle, Base>.Width = .standard) -> Self where Self == ListFormatStyle<StringStyle, Base>, Base: Sequence, Base.Element == String {
        var style = ListFormatStyle<StringStyle, Base>(memberStyle: StringStyle())
        style.listType = type
        style.width = width
        return style
    }
}

extension Sequence {
    /// The sequence formatted by `style`.
    public func formatted<S: FormatStyle>(_ style: S) -> S.FormatOutput where S.FormatInput == Self { style.format(self) }
}

extension Sequence where Element == String {
    /// The strings as a list joined with "and" ("a, b, and c").
    public func formatted() -> String { ListFormatStyle<StringStyle, Self>(memberStyle: StringStyle()).format(self) }
}

// MARK: - Duration

extension Duration {
    /// The duration in seconds, as a `Double`.
    fileprivate var _seconds: Double {
        let (seconds, attoseconds) = components
        return Double(seconds) + Double(attoseconds) / 1e18
    }

    /// A clock-style format: "1:05:05", "1:05", "65:05".
    public struct TimeFormatStyle: FormatStyle, Hashable, Sendable {
        /// Which fields the duration shows.
        public struct Pattern: Hashable, Sendable {
            enum Fields: Int, Hashable, Sendable { case hourMinute, hourMinuteSecond, minuteSecond }
            let fields: Fields
            let padFirstToLength: Int
            let fractionalSecondsLength: Int

            public static var hourMinute: Pattern { Pattern(fields: .hourMinute, padFirstToLength: 1, fractionalSecondsLength: 0) }
            public static var hourMinuteSecond: Pattern { Pattern(fields: .hourMinuteSecond, padFirstToLength: 1, fractionalSecondsLength: 0) }
            public static var minuteSecond: Pattern { Pattern(fields: .minuteSecond, padFirstToLength: 1, fractionalSecondsLength: 0) }

            public static func hourMinute(padHourToLength: Int, roundSeconds: FloatingPointRoundingRule = .toNearestOrEven) -> Pattern {
                Pattern(fields: .hourMinute, padFirstToLength: padHourToLength, fractionalSecondsLength: 0)
            }
            public static func hourMinuteSecond(padHourToLength: Int, fractionalSecondsLength: Int = 0,
                                                roundFractionalSeconds: FloatingPointRoundingRule = .toNearestOrEven) -> Pattern {
                Pattern(fields: .hourMinuteSecond, padFirstToLength: padHourToLength, fractionalSecondsLength: fractionalSecondsLength)
            }
            public static func minuteSecond(padMinuteToLength: Int, fractionalSecondsLength: Int = 0,
                                            roundFractionalSeconds: FloatingPointRoundingRule = .toNearestOrEven) -> Pattern {
                Pattern(fields: .minuteSecond, padFirstToLength: padMinuteToLength, fractionalSecondsLength: fractionalSecondsLength)
            }
        }

        public var pattern: Pattern
        public var locale: Locale = .current

        public init(pattern: Pattern, locale: Locale = .current) {
            self.pattern = pattern
            self.locale = locale
        }

        public func locale(_ locale: Locale) -> Self { var copy = self; copy.locale = locale; return copy }

        /// The same text, each field's digits marked by the durationField attribute.
        public var attributed: Attributed { Attributed(base: self) }
        public typealias Attributed = Duration._TimeAttributed

        public func format(_ value: Duration) -> String {
            let total = value._seconds
            let sign = total < 0 ? "-" : ""
            let magnitude = abs(total)
            func padded(_ n: Int, _ length: Int) -> String {
                let text = String(n)
                return String(repeating: "0", count: max(0, length - text.count)) + text
            }
            func seconds(_ s: Double) -> String {
                let digits = pattern.fractionalSecondsLength
                guard digits > 0 else { return padded(Int(s), 2) }
                let scale = (0..<digits).reduce(1.0) { value, _ in value * 10 }
                let units = Int((s * scale).rounded(.toNearestOrEven))
                return padded(units / Int(scale), 2) + "." + padded(units % Int(scale), digits)
            }
            switch pattern.fields {
            case .hourMinute:
                let minutes = Int((magnitude / 60).rounded(.toNearestOrEven))
                return sign + padded(minutes / 60, pattern.padFirstToLength) + ":" + padded(minutes % 60, 2)
            case .hourMinuteSecond:
                let rounded = pattern.fractionalSecondsLength > 0 ? magnitude : magnitude.rounded(.toNearestOrEven)
                let whole = Int(rounded)
                let s = rounded - Double(whole / 60 * 60)
                return sign + padded(whole / 3600, pattern.padFirstToLength) + ":" + padded(whole / 60 % 60, 2) + ":" + seconds(s)
            case .minuteSecond:
                let rounded = pattern.fractionalSecondsLength > 0 ? magnitude : magnitude.rounded(.toNearestOrEven)
                let whole = Int(rounded)
                let s = rounded - Double(whole / 60 * 60)
                return sign + padded(whole / 60, pattern.padFirstToLength) + ":" + seconds(s)
            }
        }
    }

    /// A clock-style format's attributed form: each field's digits marked by durationField.
    public struct _TimeAttributed: FormatStyle, Hashable, Sendable {
        public var base: TimeFormatStyle
        public func format(_ value: Duration) -> AttributedString {
            typealias Field = AttributeScopes.FoundationAttributes.DurationFieldAttribute.Field
            let text = base.format(value)
            let fields: [Field]
            switch base.pattern.fields {
            case .hourMinute: fields = [.hours, .minutes]
            case .hourMinuteSecond: fields = [.hours, .minutes, .seconds]
            case .minuteSecond: fields = [.minutes, .seconds]
            }
            var result = AttributedString()
            var body = Substring(text)
            if body.first == "-" { result.append(AttributedString("-")); body = body.dropFirst() }
            for (index, piece) in body.split(separator: ":", omittingEmptySubsequences: false).enumerated() {
                if index > 0 { result.append(AttributedString(":")) }
                var attributes = AttributeContainer()
                if index < fields.count { attributes[AttributeScopes.FoundationAttributes.DurationFieldAttribute.self] = fields[index] }
                result.append(AttributedString(String(piece), attributes: attributes))
            }
            return result
        }
        public func locale(_ locale: Locale) -> Self { Self(base: base.locale(locale)) }
    }

    /// A units format: "3 hr, 5 min", "3h 5m", "3 hours, 5 minutes".
    public struct UnitsFormatStyle: FormatStyle, Hashable, Sendable {
        /// A unit a duration can be shown in.
        public struct Unit: Hashable, Sendable {
            let seconds: Double
            let narrow: String
            let abbreviated: (String, String)
            let wide: (String, String)

            public static var weeks: Unit { Unit(seconds: 604_800, narrow: "w", abbreviated: ("wk", "wks"), wide: ("week", "weeks")) }
            public static var days: Unit { Unit(seconds: 86_400, narrow: "d", abbreviated: ("day", "days"), wide: ("day", "days")) }
            public static var hours: Unit { Unit(seconds: 3_600, narrow: "h", abbreviated: ("hr", "hr"), wide: ("hour", "hours")) }
            public static var minutes: Unit { Unit(seconds: 60, narrow: "m", abbreviated: ("min", "min"), wide: ("minute", "minutes")) }
            public static var seconds: Unit { Unit(seconds: 1, narrow: "s", abbreviated: ("sec", "sec"), wide: ("second", "seconds")) }
            public static var milliseconds: Unit { Unit(seconds: 0.001, narrow: "ms", abbreviated: ("ms", "ms"), wide: ("millisecond", "milliseconds")) }
            public static var microseconds: Unit { Unit(seconds: 0.000_001, narrow: "μs", abbreviated: ("μs", "μs"), wide: ("microsecond", "microseconds")) }
            public static var nanoseconds: Unit { Unit(seconds: 0.000_000_001, narrow: "ns", abbreviated: ("ns", "ns"), wide: ("nanosecond", "nanoseconds")) }

            /// CLDR's name for the unit, as Intl takes it.
            var cldrName: String? {
                switch seconds {
                case 604_800: return "week"
                case 86_400: return "day"
                case 3_600: return "hour"
                case 60: return "minute"
                case 1: return "second"
                case 0.001: return "millisecond"
                case 0.000_001: return "microsecond"
                case 0.000_000_001: return "nanosecond"
                default: return nil
                }
            }

            /// The unit's length in nanoseconds, a whole number (so whole units divide exactly).
            var nanoseconds: Double { (seconds * 1_000_000_000).rounded() }

            public static func == (lhs: Unit, rhs: Unit) -> Bool { lhs.seconds == rhs.seconds }
            public func hash(into hasher: inout Hasher) { hasher.combine(seconds) }

            private init(seconds: Double, narrow: String, abbreviated: (String, String), wide: (String, String)) {
                self.seconds = seconds
                self.narrow = narrow
                self.abbreviated = abbreviated
                self.wide = wide
            }
        }

        /// How long the unit names are.
        public struct UnitWidth: Hashable, Sendable {
            enum Kind: Int, Hashable, Sendable { case wide, abbreviated, condensedAbbreviated, narrow }
            let kind: Kind
            public static var wide: UnitWidth { UnitWidth(kind: .wide) }
            public static var abbreviated: UnitWidth { UnitWidth(kind: .abbreviated) }
            public static var condensedAbbreviated: UnitWidth { UnitWidth(kind: .condensedAbbreviated) }
            public static var narrow: UnitWidth { UnitWidth(kind: .narrow) }
        }

        /// Whether units whose value is zero are shown.
        public struct ZeroValueUnitsDisplayStrategy: Hashable, Sendable {
            let length: Int?
            public static var hide: ZeroValueUnitsDisplayStrategy { ZeroValueUnitsDisplayStrategy(length: nil) }
            public static func show(length: Int) -> ZeroValueUnitsDisplayStrategy { ZeroValueUnitsDisplayStrategy(length: length) }
        }

        /// Whether the smallest unit shows a fraction (hidden: the value is rounded).
        public struct FractionalPartDisplayStrategy: Hashable, Sendable {
            let length: Int
            public static var hide: FractionalPartDisplayStrategy { FractionalPartDisplayStrategy(length: 0) }
            public static func show(length: Int, rounded rule: FloatingPointRoundingRule = .toNearestOrEven, increment: Double? = nil) -> FractionalPartDisplayStrategy {
                FractionalPartDisplayStrategy(length: length)
            }
        }

        public var allowedUnits: Set<Unit>
        public var unitWidth: UnitWidth
        public var maximumUnitCount: Int?
        public var zeroValueUnitsDisplay: ZeroValueUnitsDisplayStrategy
        public var valueLengthLimits: Range<Int>?
        public var fractionalPartDisplay: FractionalPartDisplayStrategy
        public var locale: Locale = .current

        public init(allowedUnits: Set<Unit>, width: UnitWidth, maximumUnitCount: Int? = nil, zeroValueUnits: ZeroValueUnitsDisplayStrategy = .hide,
                    valueLength: Int? = nil, fractionalPart: FractionalPartDisplayStrategy = .hide) {
            self.allowedUnits = allowedUnits
            self.unitWidth = width
            self.maximumUnitCount = maximumUnitCount
            self.zeroValueUnitsDisplay = zeroValueUnits
            self.valueLengthLimits = valueLength.map { $0..<Int.max }
            self.fractionalPartDisplay = fractionalPart
        }

        public func locale(_ locale: Locale) -> Self { var copy = self; copy.locale = locale; return copy }

        public func format(_ value: Duration) -> String {
            let shown = _pieces(value)
            // Another language's unit names and list, from the host.
            let amounts = shown.pieces.compactMap { piece in piece.unit.cldrName.flatMap { name in Double(piece.number).map { (unit: name, value: $0) } } }
            if amounts.count == shown.pieces.count,
               let text = _HostUnits.text(localeIdentifier: locale.identifier, amounts: amounts, width: unitWidth.kind.rawValue,
                                          integerDigits: max(1, zeroValueUnitsDisplay.length ?? 1), fractionDigits: fractionalPartDisplay.length) {
                return shown.sign + text
            }
            return shown.sign + shown.pieces.map { $0.number + ($0.spaced ? " " : "") + $0.name }.joined(separator: shown.separator)
        }

        /// The text's pieces: the sign, each unit's number and name (with a space between them or
        /// not), and the separator between units.
        func _pieces(_ value: Duration) -> (sign: String, pieces: [(unit: Unit, number: String, name: String, spaced: Bool)], separator: String) {
            let units = allowedUnits.sorted { $0.seconds > $1.seconds }
            guard let smallest = units.last else { return ("", [], "") }
            let total = value._seconds
            // Whole units from the largest down; the smallest takes the rounded rest. Counted in
            // whole nanoseconds, where taking whole units off is exact (a remainder is), so a
            // millisecond and five microseconds is "1 ms, 5 μs" and not "1 ms, 4 μs".
            let (wholeSeconds, attoseconds) = value.components
            var rest = abs(Double(wholeSeconds) * 1_000_000_000 + (Double(attoseconds) / 1_000_000_000).rounded())
            var values: [(Unit, Double)] = []
            for unit in units {
                let size = unit.nanoseconds
                if unit == smallest {
                    let count = rest / size
                    let scale = (0..<fractionalPartDisplay.length).reduce(1.0) { value, _ in value * 10 }
                    values.append((unit, (count * scale).rounded(.toNearestOrEven) / scale))
                } else {
                    let remainder = rest.truncatingRemainder(dividingBy: size)
                    values.append((unit, (rest - remainder) / size))
                    rest = remainder
                }
            }
            var shown = zeroValueUnitsDisplay.length == nil ? values.filter { $0.1 != 0 } : values
            if shown.isEmpty { shown = [(smallest, 0)] }
            if let maximum = maximumUnitCount, shown.count > maximum { shown = Array(shown.prefix(maximum)) }
            let pieces = shown.map { unit, count -> (unit: Unit, number: String, name: String, spaced: Bool) in
                let number = fractionalPartDisplay.length > 0 ? _fixed(count, fraction: fractionalPartDisplay.length) : String(Int(count))
                let padded = zeroValueUnitsDisplay.length.map { String(repeating: "0", count: max(0, $0 - number.count)) + number } ?? number
                switch unitWidth.kind {
                case .narrow: return (unit, padded, unit.narrow, false)
                case .abbreviated, .condensedAbbreviated: return (unit, padded, count == 1 ? unit.abbreviated.0 : unit.abbreviated.1, true)
                case .wide: return (unit, padded, count == 1 ? unit.wide.0 : unit.wide.1, true)
                }
            }
            let sign = total < 0 ? "-" : ""
            switch unitWidth.kind {
            case .narrow, .condensedAbbreviated: return (sign, pieces, " ")
            case .abbreviated, .wide: return (sign, pieces, ", ")
            }
        }

        /// The same text, each unit's number and name marked by the durationField attribute and
        /// the measurement attribute (`.value`, `.unit`).
        public var attributed: Attributed { Attributed(base: self) }

        public struct Attributed: FormatStyle, Hashable, Sendable {
            public var base: UnitsFormatStyle
            public func format(_ value: Duration) -> AttributedString {
                let shown = base._pieces(value)
                var result = AttributedString(shown.sign)
                for (index, piece) in shown.pieces.enumerated() {
                    if index > 0 { result.append(AttributedString(shown.separator)) }
                    let field = _durationField(piece.unit)
                    var number = AttributeContainer()
                    number[AttributeScopes.FoundationAttributes.DurationFieldAttribute.self] = field
                    number[AttributeScopes.FoundationAttributes.MeasurementAttribute.self] = .value
                    var name = AttributeContainer()
                    name[AttributeScopes.FoundationAttributes.DurationFieldAttribute.self] = field
                    name[AttributeScopes.FoundationAttributes.MeasurementAttribute.self] = .unit
                    result.append(AttributedString(piece.number, attributes: number))
                    if piece.spaced {
                        var space = AttributeContainer()
                        space[AttributeScopes.FoundationAttributes.DurationFieldAttribute.self] = field
                        result.append(AttributedString(" ", attributes: space))
                    }
                    result.append(AttributedString(piece.name, attributes: name))
                }
                return result
            }
            public func locale(_ locale: Locale) -> Self { Self(base: base.locale(locale)) }
        }
    }

    /// The duration formatted by `style`.
    public func formatted<S: FormatStyle>(_ style: S) -> S.FormatOutput where S.FormatInput == Duration { style.format(self) }
    /// The duration as hours, minutes and seconds ("1:05:05").
    public func formatted() -> String { TimeFormatStyle(pattern: .hourMinuteSecond).format(self) }
}

extension AttributeScopes.FoundationAttributes {
    /// Which field of a formatted duration a run is.
    public enum DurationFieldAttribute: AttributedStringKey {
        public enum Field: Int, Codable, Hashable, Sendable {
            case weeks, days, hours, minutes, seconds, milliseconds, microseconds, nanoseconds
        }
        public typealias Value = Field
        public static let name = "Foundation.DurationFieldAttribute"
    }

    public var durationField: DurationFieldAttribute { fatalError("an attribute key path, never instantiated") }
}

/// The duration field a units style's unit is.
private func _durationField(_ unit: Duration.UnitsFormatStyle.Unit) -> AttributeScopes.FoundationAttributes.DurationFieldAttribute.Field {
    switch unit.seconds {
    case 604_800: .weeks
    case 86_400: .days
    case 3_600: .hours
    case 60: .minutes
    case 1: .seconds
    case 0.001: .milliseconds
    case 0.000_001: .microseconds
    default: .nanoseconds
    }
}

/// `value` with exactly `fraction` digits after the point.
private func _fixed(_ value: Double, fraction: Int) -> String {
    let scale = (0..<fraction).reduce(1.0) { value, _ in value * 10 }
    let units = Int((abs(value) * scale).rounded(.toNearestOrEven))
    let digits = String(units % Int(scale))
    return (value < 0 ? "-" : "") + String(units / Int(scale)) + "." + String(repeating: "0", count: max(0, fraction - digits.count)) + digits
}

extension FormatStyle where Self == Duration.TimeFormatStyle {
    public static func time(pattern: Duration.TimeFormatStyle.Pattern) -> Duration.TimeFormatStyle { Duration.TimeFormatStyle(pattern: pattern) }
}

extension FormatStyle where Self == Duration.UnitsFormatStyle {
    public static func units(allowed units: Set<Duration.UnitsFormatStyle.Unit> = [.hours, .minutes, .seconds],
                             width: Duration.UnitsFormatStyle.UnitWidth = .abbreviated, maximumUnitCount: Int? = nil,
                             zeroValueUnits: Duration.UnitsFormatStyle.ZeroValueUnitsDisplayStrategy = .hide, valueLength: Int? = nil,
                             fractionalPart: Duration.UnitsFormatStyle.FractionalPartDisplayStrategy = .hide) -> Duration.UnitsFormatStyle {
        Duration.UnitsFormatStyle(allowedUnits: units, width: width, maximumUnitCount: maximumUnitCount, zeroValueUnits: zeroValueUnits,
                                  valueLength: valueLength, fractionalPart: fractionalPart)
    }
}

// MARK: - DateComponentsFormatter

/// Foundation's `NSCalendar`, for its unit set (`DateComponentsFormatter.allowedUnits`).
open class NSCalendar {
    public struct Unit: OptionSet, Hashable, Sendable {
        public let rawValue: UInt
        public init(rawValue: UInt) { self.rawValue = rawValue }
        public static let era = Unit(rawValue: 1 << 1)
        public static let year = Unit(rawValue: 1 << 2)
        public static let month = Unit(rawValue: 1 << 3)
        public static let day = Unit(rawValue: 1 << 4)
        public static let hour = Unit(rawValue: 1 << 5)
        public static let minute = Unit(rawValue: 1 << 6)
        public static let second = Unit(rawValue: 1 << 7)
        public static let weekday = Unit(rawValue: 1 << 9)
        public static let weekdayOrdinal = Unit(rawValue: 1 << 10)
        public static let quarter = Unit(rawValue: 1 << 11)
        public static let weekOfMonth = Unit(rawValue: 1 << 12)
        public static let weekOfYear = Unit(rawValue: 1 << 13)
        public static let yearForWeekOfYear = Unit(rawValue: 1 << 14)
        public static let nanosecond = Unit(rawValue: 1 << 15)
        public static let calendar = Unit(rawValue: 1 << 20)
        public static let timeZone = Unit(rawValue: 1 << 21)
    }

    /// The calendar this object stands for (`nsCalendar as Calendar`, NSObjects.swift).
    public let _webValue: Calendar
    public init(_webValue: Calendar) { self._webValue = _webValue }
    public convenience init() { self.init(_webValue: .current) }
    public convenience init?(calendarIdentifier ident: Calendar.Identifier) { self.init(_webValue: Calendar(identifier: ident)) }
    public var calendarIdentifier: Calendar.Identifier { _webValue.identifier }

    /// The user's current calendar (`NSCalendar.current` is a `Calendar` in Swift).
    open class var current: Calendar { Calendar.current }
    open class var autoupdatingCurrent: Calendar { Calendar.autoupdatingCurrent }
}

// `(calendar as NSCalendar).components(units, from: date)` and the rest of NSCalendar's date
// math, over the `Calendar` the object holds (CVCalendar reads its months and weeks this way).
extension NSCalendar {
    /// Options for adding components and matching dates.
    public struct Options: OptionSet, Hashable, Sendable {
        public let rawValue: UInt
        public init(rawValue: UInt) { self.rawValue = rawValue }
        public static let wrapComponents = Options(rawValue: 1 << 0)
        public static let matchStrictly = Options(rawValue: 1 << 1)
        public static let searchBackwards = Options(rawValue: 1 << 2)
        public static let matchPreviousTimePreservingSmallerUnits = Options(rawValue: 1 << 8)
        public static let matchNextTimePreservingSmallerUnits = Options(rawValue: 1 << 9)
        public static let matchNextTime = Options(rawValue: 1 << 10)
        public static let matchFirst = Options(rawValue: 1 << 12)
        public static let matchLast = Options(rawValue: 1 << 13)
    }

    /// The `Calendar.Component` each unit stands for, in the order Calendar lists them.
    private static let componentUnits: [(Unit, Calendar.Component)] = [
        (.era, .era), (.year, .year), (.month, .month), (.day, .day), (.hour, .hour), (.minute, .minute),
        (.second, .second), (.weekday, .weekday), (.weekdayOrdinal, .weekdayOrdinal), (.quarter, .quarter),
        (.weekOfMonth, .weekOfMonth), (.weekOfYear, .weekOfYear), (.yearForWeekOfYear, .yearForWeekOfYear),
        (.nanosecond, .nanosecond), (.calendar, .calendar), (.timeZone, .timeZone),
    ]
    static func components(of units: Unit) -> Set<Calendar.Component> {
        Set(componentUnits.filter { units.contains($0.0) }.map(\.1))
    }
    /// The one component a single unit stands for (`.day` for `.day`); a set of several stops.
    static func component(of unit: Unit) -> Calendar.Component {
        guard let match = componentUnits.first(where: { $0.0 == unit }) else {
            preconditionFailure("NSCalendar.Unit \(unit.rawValue) is not one calendar unit")
        }
        return match.1
    }

    public var firstWeekday: Int { _webValue.firstWeekday }
    public var minimumDaysInFirstWeek: Int { _webValue.minimumDaysInFirstWeek }
    public var locale: Locale? { _webValue.locale }
    public var timeZone: TimeZone { _webValue.timeZone }

    /// The date's values for the units.
    public func components(_ unitFlags: Unit, from date: Date) -> DateComponents {
        _webValue.dateComponents(Self.components(of: unitFlags), from: date)
    }
    /// The difference between two dates in the units.
    public func components(_ unitFlags: Unit, from startingDate: Date, to resultDate: Date, options opts: Options = []) -> DateComponents {
        _webValue.dateComponents(Self.components(of: unitFlags), from: startingDate, to: resultDate)
    }
    /// The date's value for one unit.
    public func component(_ unit: Unit, from date: Date) -> Int { _webValue.component(Self.component(of: unit), from: date) }
    public func date(from comps: DateComponents) -> Date? { _webValue.date(from: comps) }
    public func date(byAdding comps: DateComponents, to date: Date, options opts: Options = []) -> Date? {
        _webValue.date(byAdding: comps, to: date, wrappingComponents: opts.contains(.wrapComponents))
    }
    public func date(byAdding unit: Unit, value: Int, to date: Date, options: Options = []) -> Date? {
        _webValue.date(byAdding: Self.component(of: unit), value: value, to: date, wrappingComponents: options.contains(.wrapComponents))
    }
    /// The range of the smaller unit's values in the larger unit around the date, as a location
    /// and a length (a month's weeks: location 1, length 5); `NSNotFound` when there is none.
    public func range(of smaller: Unit, in larger: Unit, for date: Date) -> NSRange {
        guard let range = _webValue.range(of: Self.component(of: smaller), in: Self.component(of: larger), for: date) else {
            return NSRange(location: NSNotFound, length: 0)
        }
        return NSRange(location: range.lowerBound, length: range.count)
    }
    #if canImport(ObjectiveC)
    /// The start and length of the unit around the date (the day, week or month it falls in);
    /// false, leaving both as they were, when there is none. SwiftDate's `dateAtStartOf` reads it.
    public func range(of unit: Unit, start datep: AutoreleasingUnsafeMutablePointer<NSDate?>?,
                      interval tip: UnsafeMutablePointer<TimeInterval>?, for date: Date) -> Bool {
        guard let interval = _webValue.dateInterval(of: Self.component(of: unit), for: date) else { return false }
        datep?.pointee = NSDate(timeIntervalSinceReferenceDate: interval.start.timeIntervalSinceReferenceDate)
        tip?.pointee = interval.duration
        return true
    }
    #else
    /// The start and length of the unit around the date (the day, week or month it falls in);
    /// false, leaving both as they were, when there is none. Without the runtime `NSDate` is
    /// `Date`, so the start comes back as one. SwiftDate's `dateAtStartOf` reads it.
    public func range(of unit: Unit, start datep: UnsafeMutablePointer<Date?>?,
                      interval tip: UnsafeMutablePointer<TimeInterval>?, for date: Date) -> Bool {
        guard let interval = _webValue.dateInterval(of: Self.component(of: unit), for: date) else { return false }
        datep?.pointee = interval.start
        tip?.pointee = interval.duration
        return true
    }
    #endif
    /// The ordinal of the smaller unit in the larger around the date, or `NSNotFound`.
    public func ordinality(of smaller: Unit, in larger: Unit, for date: Date) -> Int {
        _webValue.ordinality(of: Self.component(of: smaller), in: Self.component(of: larger), for: date) ?? NSNotFound
    }
    public func startOfDay(for date: Date) -> Date { _webValue.startOfDay(for: date) }
    public func isDate(_ date1: Date, inSameDayAs date2: Date) -> Bool { _webValue.isDate(date1, inSameDayAs: date2) }
    public func isDateInToday(_ date: Date) -> Bool { _webValue.isDateInToday(date) }
    public func isDateInWeekend(_ date: Date) -> Bool { _webValue.isDateInWeekend(date) }
    public func isDate(_ date1: Date, equalTo date2: Date, toUnitGranularity unit: Unit) -> Bool {
        _webValue.isDate(date1, equalTo: date2, toGranularity: Self.component(of: unit))
    }
    public func isDateInYesterday(_ date: Date) -> Bool { _webValue.isDateInYesterday(date) }
    public func isDateInTomorrow(_ date: Date) -> Bool { _webValue.isDateInTomorrow(date) }
    /// How two dates compare at the unit's granularity (the same day: orderedSame).
    public func compare(_ date1: Date, to date2: Date, toUnitGranularity unit: Unit) -> ComparisonResult {
        _webValue.compare(date1, to: date2, toGranularity: Self.component(of: unit))
    }

    // Matching dates: NSCalendar's options carry what Calendar takes as its matching policy,
    // repeated-time policy and direction.
    private static func policies(_ options: Options) -> (Calendar.MatchingPolicy, Calendar.RepeatedTimePolicy, Calendar.SearchDirection) {
        let matching: Calendar.MatchingPolicy
        if options.contains(.matchStrictly) { matching = .strict }
        else if options.contains(.matchPreviousTimePreservingSmallerUnits) { matching = .previousTimePreservingSmallerComponents }
        else if options.contains(.matchNextTimePreservingSmallerUnits) { matching = .nextTimePreservingSmallerComponents }
        else { matching = .nextTime }
        return (matching, options.contains(.matchLast) ? .last : .first, options.contains(.searchBackwards) ? .backward : .forward)
    }

    /// Whether the date has every value the components set.
    public func date(_ date: Date, matchesComponents components: DateComponents) -> Bool {
        _webValue.date(date, matchesComponents: components)
    }
    /// The first date after (or, with `.searchBackwards`, before) `date` that matches the components.
    public func nextDate(after date: Date, matching comps: DateComponents, options: Options = []) -> Date? {
        let (matching, repeated, direction) = Self.policies(options)
        return _webValue.nextDate(after: date, matching: comps, matchingPolicy: matching, repeatedTimePolicy: repeated, direction: direction)
    }
    /// The first date after `date` whose value for the unit is `value`.
    public func nextDate(after date: Date, matching unit: Unit, value: Int, options: Options = []) -> Date? {
        var comps = DateComponents()
        comps.setValue(value, for: Self.component(of: unit))
        return nextDate(after: date, matching: comps, options: options)
    }
    /// The first date after `date` at the hour, minute and second.
    public func nextDate(after date: Date, matchingHour hourValue: Int, minute minuteValue: Int, second secondValue: Int, options: Options = []) -> Date? {
        nextDate(after: date, matching: DateComponents(hour: hourValue, minute: minuteValue, second: secondValue), options: options)
    }
    /// Calls `block` with each date after `start` that matches the components, until it sets
    /// its stop flag; a nil date ends the search.
    public func enumerateDates(startingAfter start: Date, matching comps: DateComponents, options: Options = [],
                               using block: (Date?, Bool, UnsafeMutablePointer<ObjCBool>) -> Void) {
        let (matching, repeated, direction) = Self.policies(options)
        _webValue.enumerateDates(startingAfter: start, matching: comps, matchingPolicy: matching, repeatedTimePolicy: repeated,
                                 direction: direction) { date, exact, stop in
            var flag = ObjCBool(false)
            block(date, exact, &flag)
            if flag.boolValue { stop = true }
        }
    }
    /// The date with the hour, minute and second set, in the same day.
    public func date(bySettingHour h: Int, minute m: Int, second s: Int, of date: Date, options: Options = []) -> Date? {
        _webValue.date(bySettingHour: h, minute: m, second: s, of: date, matchingPolicy: Self.policies(options).0,
                       repeatedTimePolicy: Self.policies(options).1, direction: Self.policies(options).2)
    }
    /// The date with one unit's value set (the next such date, as Calendar's `date(bySetting:value:of:)`).
    public func date(bySettingUnit unit: Unit, value v: Int, of date: Date, options opts: Options = []) -> Date? {
        _webValue.date(bySetting: Self.component(of: unit), value: v, of: date)
    }
    /// The date of the era, year, month, day and time given.
    public func date(era eraValue: Int, year yearValue: Int, month monthValue: Int, day dayValue: Int, hour hourValue: Int,
                     minute minuteValue: Int, second secondValue: Int, nanosecond nanosecondValue: Int) -> Date? {
        _webValue.date(from: DateComponents(era: eraValue, year: yearValue, month: monthValue, day: dayValue, hour: hourValue,
                                            minute: minuteValue, second: secondValue, nanosecond: nanosecondValue))
    }
}

/// Formats an amount of time ("1h 5m", "1:05:03", "1 hour, 5 minutes").
open class DateComponentsFormatter: Formatter, @unchecked Sendable {
    public enum UnitsStyle: Int, Sendable { case positional = 0, abbreviated, short, full, spellOut, brief }

    public struct ZeroFormattingBehavior: OptionSet, Hashable, Sendable {
        public let rawValue: UInt
        public init(rawValue: UInt) { self.rawValue = rawValue }
        public static let none = ZeroFormattingBehavior([])
        public static let `default` = ZeroFormattingBehavior(rawValue: 1 << 0)
        public static let dropLeading = ZeroFormattingBehavior(rawValue: 1 << 1)
        public static let dropMiddle = ZeroFormattingBehavior(rawValue: 1 << 2)
        public static let dropTrailing = ZeroFormattingBehavior(rawValue: 1 << 3)
        public static let dropAll: ZeroFormattingBehavior = [.dropLeading, .dropMiddle, .dropTrailing]
        public static let pad = ZeroFormattingBehavior(rawValue: 1 << 16)
    }

    open var unitsStyle: UnitsStyle = .positional
    open var allowedUnits: NSCalendar.Unit = [.year, .month, .weekOfMonth, .day, .hour, .minute, .second]
    open var zeroFormattingBehavior: ZeroFormattingBehavior = .default
    open var maximumUnitCount = 0
    open var calendar: Calendar? = Calendar(identifier: .gregorian)
    open var referenceDate: Date?
    open var allowsFractionalUnits = false
    open var collapsesLargestUnit = false
    open var includesApproximationPhrase = false
    open var includesTimeRemainingPhrase = false

    public override init() { super.init() }

    /// The interval in the allowed units: from the reference date in its calendar when one is
    /// set, so months and years are the calendar's own, else at their average lengths.
    open func string(from ti: TimeInterval) -> String? {
        guard ti.isFinite else { return nil }
        if let referenceDate, calendar != nil { return string(from: referenceDate, to: referenceDate.addingTimeInterval(ti)) }
        return _fixedLengthString(ti)
    }

    /// The interval with every unit at its fixed or average length (months and years averaged).
    private func _fixedLengthString(_ ti: TimeInterval) -> String? {
        var rest = allowsFractionalUnits ? abs(ti) : abs(ti).rounded(.toNearestOrEven)
        var values: [(NSCalendar.Unit, Int)] = []
        var lastLength = 1.0
        for (unit, seconds) in Self.lengths where allowedUnits.contains(unit) {
            let count = Int(rest / seconds)
            values.append((unit, count))
            rest -= Double(count) * seconds
            lastLength = seconds
        }
        // With fractional units, what the smallest allowed unit can't hold is its fraction
        // ('1.5 hours' with minutes not allowed).
        let fraction = allowsFractionalUnits && rest >= 0.005 * lastLength ? rest / lastLength : 0
        return render(values, negative: ti < 0, fraction: fraction)
    }

    /// The components in the allowed units, as given (no carrying between units).
    open func string(from components: DateComponents) -> String? {
        var values: [(NSCalendar.Unit, Int)] = []
        let given: [NSCalendar.Unit: Int?] = [.year: components.year, .month: components.month, .weekOfMonth: components.weekOfMonth,
                                              .day: components.day, .hour: components.hour, .minute: components.minute, .second: components.second]
        for (unit, _) in Self.lengths where allowedUnits.contains(unit) {
            values.append((unit, (given[unit] ?? nil) ?? 0))
        }
        let negative = values.contains { $0.1 < 0 }
        return render(values.map { ($0.0, abs($0.1)) }, negative: negative)
    }

    /// The time between two dates, counted in the calendar: months and years are the calendar's
    /// own (January 15 to March 20 is two months and five days), not average lengths.
    open func string(from startDate: Date, to endDate: Date) -> String? {
        guard let calendar, allowedUnits.contains(.year) || allowedUnits.contains(.month) else {
            // Units of fixed length: the plain interval (never back through the reference date, #1440).
            let interval = endDate.timeIntervalSince(startDate)
            return interval.isFinite ? _fixedLengthString(interval) : nil
        }
        let negative = endDate < startDate
        let (from, to) = negative ? (endDate, startDate) : (startDate, endDate)
        var components: Set<Calendar.Component> = []
        let pairs: [(NSCalendar.Unit, Calendar.Component)] = [(.year, .year), (.month, .month), (.day, .day), (.hour, .hour), (.minute, .minute), (.second, .second)]
        for (unit, component) in pairs where allowedUnits.contains(unit) { components.insert(component) }
        // Weeks come out of the days, so the days are counted whenever weeks are allowed.
        if allowedUnits.contains(.weekOfMonth) { components.insert(.day) }
        let counted = calendar.dateComponents(components, from: from, to: to)
        var days = counted.day ?? 0
        var values: [(NSCalendar.Unit, Int)] = []
        for (unit, _) in Self.lengths where allowedUnits.contains(unit) {
            switch unit {
            case .year: values.append((unit, counted.year ?? 0))
            case .month: values.append((unit, counted.month ?? 0))
            case .weekOfMonth:
                values.append((unit, days / 7))
                days %= 7
            case .day: values.append((unit, days))
            case .hour: values.append((unit, counted.hour ?? 0))
            case .minute: values.append((unit, counted.minute ?? 0))
            default: values.append((unit, counted.second ?? 0))
            }
        }
        return render(values, negative: negative)
    }

    open override func string(for obj: Any?) -> String? {
        switch obj {
        case let interval as TimeInterval: return string(from: interval)
        case let components as DateComponents: return string(from: components)
        default: return nil
        }
    }

    /// The components formatted in `unitsStyle`.
    open class func localizedString(from components: DateComponents, unitsStyle: UnitsStyle) -> String? {
        let formatter = DateComponentsFormatter()
        formatter.unitsStyle = unitsStyle
        return formatter.string(from: components)
    }

    /// Each unit and its length in seconds, largest first (months and years at their average).
    private static let lengths: [(NSCalendar.Unit, Double)] = [
        (.year, 31_556_952), (.month, 2_629_746), (.weekOfMonth, 604_800), (.day, 86_400), (.hour, 3_600), (.minute, 60), (.second, 1),
    ]

    private func render(_ all: [(NSCalendar.Unit, Int)], negative: Bool, fraction: Double = 0) -> String? {
        guard !all.isEmpty else { return nil }
        guard let text = renderUnits(all, negative: negative, fraction: fraction) else { return nil }
        // The phrases Foundation adds: "About 5 minutes", "5 minutes remaining".
        var phrased = text
        if includesTimeRemainingPhrase { phrased += " remaining" }
        if includesApproximationPhrase { phrased = "About " + phrased }
        return phrased
    }

    private func renderUnits(_ all: [(NSCalendar.Unit, Int)], negative: Bool, fraction: Double) -> String? {
        var behavior = zeroFormattingBehavior
        if behavior.contains(.default) { behavior = unitsStyle == .positional ? .dropLeading : .dropAll }
        var values = all
        if behavior.contains(.pad) && unitsStyle == .positional {
            // Positional padding keeps every unit.
        } else {
            if behavior.contains(.dropLeading) { while values.count > 1, values[0].1 == 0 { values.removeFirst() } }
            if behavior.contains(.dropTrailing) { while values.count > 1, values[values.count - 1].1 == 0 { values.removeLast() } }
            if behavior.contains(.dropMiddle), values.count > 2 {
                values = [values[0]] + values.dropFirst().dropLast().filter { $0.1 != 0 } + [values[values.count - 1]]
            }
            if behavior == .dropAll, values.allSatisfy({ $0.1 == 0 }) { values = [all[all.count - 1]] }
        }
        // A largest unit of one folds into the next: 1 minute 5 seconds is 65 seconds.
        if collapsesLargestUnit, values.count > 1, values[0].1 == 1, let factor = Self.factor(values[0].0, values[1].0) {
            values[1].1 += factor
            values.removeFirst()
        }
        var fraction = fraction
        if maximumUnitCount > 0, values.count > maximumUnitCount {
            values = Array(values.prefix(maximumUnitCount))
            fraction = 0
        }
        let sign = negative ? (unitsStyle == .spellOut ? "minus " : "-") : ""
        if unitsStyle == .positional {
            let fields = values.enumerated().map { index, value -> String in
                let text = String(value.1)
                return index == 0 && !behavior.contains(.pad) ? text : String(repeating: "0", count: max(0, 2 - text.count)) + text
            }
            return sign + fields.joined(separator: ":")
        }
        var parts = values.map { unit, count in Self.name(unit, count, unitsStyle) }
        if fraction > 0, let last = values.last, unitsStyle != .positional {
            parts[parts.count - 1] = Self.name(last.0, Double(last.1) + fraction, unitsStyle)
        }
        switch unitsStyle {
        case .abbreviated, .brief: return sign + parts.joined(separator: " ")
        default: return sign + parts.joined(separator: ", ")
        }
    }

    /// How many of `smaller` make one `larger`, for units of fixed ratio.
    private static func factor(_ larger: NSCalendar.Unit, _ smaller: NSCalendar.Unit) -> Int? {
        switch (larger, smaller) {
        case (.year, .month): 12
        case (.weekOfMonth, .day): 7
        case (.day, .hour): 24
        case (.hour, .minute), (.minute, .second): 60
        default: nil
        }
    }

    private static func name(_ unit: NSCalendar.Unit, _ value: Double, _ style: UnitsStyle) -> String {
        // A fractional count: up to two decimals, never singular ('1.5 hours').
        let rounded = (value * 100).rounded() / 100
        var number = String(rounded)
        if number.hasSuffix(".0") { number.removeLast(2) }
        let spelled = style == .spellOut ? _NumberWords.spell(rounded, maximumFractionDigits: 2) : number
        let whole = Self.name(unit, 2, style == .spellOut ? .full : style)
        let unitName = whole.drop { !$0.isLetter }
        switch style {
        case .abbreviated, .brief: return number + unitName
        default: return spelled + " " + unitName
        }
    }

    private static func name(_ unit: NSCalendar.Unit, _ count: Int, _ style: UnitsStyle) -> String {
        let one = count == 1
        let (narrow, short, brief, full): (String, String, String, String) = switch unit {
        case .year: ("y", one ? "yr" : "yrs", one ? "yr" : "yrs", one ? "year" : "years")
        case .month: ("mo", one ? "mth" : "mths", one ? "mth" : "mths", one ? "month" : "months")
        case .weekOfMonth: ("w", one ? "wk" : "wks", one ? "wk" : "wks", one ? "week" : "weeks")
        case .day: ("d", one ? "day" : "days", one ? "day" : "days", one ? "day" : "days")
        case .hour: ("h", "hr", "hr", one ? "hour" : "hours")
        case .minute: ("m", "min", "min", one ? "minute" : "minutes")
        default: ("s", "sec", "sec", one ? "second" : "seconds")
        }
        switch style {
        case .abbreviated: return "\(count)\(narrow)"
        case .brief: return "\(count)\(brief)"
        case .short: return "\(count) \(short)"
        case .spellOut: return _NumberWords.spell(count) + " " + full
        default: return "\(count) \(full)"
        }
    }
}

// MARK: - ByteCountFormatter

/// Formats a byte count ("1.5 MB", "Zero KB"), as Foundation's adaptive formatter does: whole
/// kilobytes, megabytes to one decimal, larger units to two, trailing zeros dropped.
open class ByteCountFormatter: Formatter, @unchecked Sendable {
    public struct Units: OptionSet, Hashable, Sendable {
        public let rawValue: UInt
        public init(rawValue: UInt) { self.rawValue = rawValue }
        public static let useBytes = Units(rawValue: 1 << 0)
        public static let useKB = Units(rawValue: 1 << 1)
        public static let useMB = Units(rawValue: 1 << 2)
        public static let useGB = Units(rawValue: 1 << 3)
        public static let useTB = Units(rawValue: 1 << 4)
        public static let usePB = Units(rawValue: 1 << 5)
        public static let useEB = Units(rawValue: 1 << 6)
        public static let useZB = Units(rawValue: 1 << 7)
        public static let useYBOrHigher = Units(rawValue: 0x0FF << 8)
        public static let useAll = Units(rawValue: 0x0FFFF)
    }

    /// Whether a kilobyte is 1,000 bytes (file, decimal) or 1,024 (memory, binary).
    public enum CountStyle: Int, Sendable { case file = 0, memory, decimal, binary }

    /// The units to choose from; empty means all.
    open var allowedUnits: Units = []
    open var countStyle: CountStyle = .file
    /// Whether zero reads "Zero KB" rather than "0 bytes".
    open var allowsNonnumericFormatting = true
    open var includesUnit = true
    open var includesCount = true
    /// Whether "(1,500,000 bytes)" follows a count in a larger unit.
    open var includesActualByteCount = false
    open var isAdaptive = true
    open var zeroPadsFractionDigits = false

    public override init() { super.init() }

    /// `byteCount` formatted in `countStyle` with the default units.
    open class func string(fromByteCount byteCount: Int64, countStyle: CountStyle) -> String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = countStyle
        return formatter.string(fromByteCount: byteCount)
    }

    open func string(fromByteCount byteCount: Int64) -> String {
        let names = ["bytes", "KB", "MB", "GB", "TB", "PB", "EB", "ZB", "YB"]
        if byteCount == 0 && allowsNonnumericFormatting && includesCount && includesUnit { return "Zero KB" }
        let base: Double = countStyle == .memory || countStyle == .binary ? 1024 : 1000
        let allowed = allowedUnits.isEmpty ? Units.useAll : allowedUnits
        let usable = names.indices.filter { index in
            index == 8 ? !allowed.isDisjoint(with: .useYBOrHigher) : allowed.contains(Units(rawValue: 1 << UInt(index)))
        }
        func size(_ unit: Int) -> Double { (0..<unit).reduce(1) { value, _ in value * base } }
        let magnitude = Double(byteCount.magnitude)
        // The largest allowed unit the count reaches, or the smallest allowed one.
        let unit = usable.last { magnitude >= size($0) } ?? usable.first ?? 0
        let amount = Double(byteCount) / size(unit)
        var number = _NumberFormatting()
        let digits = !isAdaptive ? (unit == 0 ? 0 : 2) : unit <= 1 ? 0 : unit == 2 ? 1 : 2
        number.maximumFractionDigits = digits
        number.minimumFractionDigits = zeroPadsFractionDigits ? digits : 0
        let count = number.format(amount)
        let name = unit == 0 ? (byteCount.magnitude == 1 ? "byte" : "bytes") : names[unit]
        var text = includesCount && includesUnit ? "\(count) \(name)" : includesCount ? count : name
        if includesActualByteCount && unit > 0 && includesCount {
            text += " (\(_NumberFormatting().format(Double(byteCount))) bytes)"
        }
        return text
    }

    open override func string(for obj: Any?) -> String? {
        switch obj {
        case let value as Int64: return string(fromByteCount: value)
        case let value as Int: return string(fromByteCount: Int64(value))
        default: return nil
        }
    }
}

// MARK: - Locale's language

extension Locale {
    /// A language code ("en").
    public struct LanguageCode: Hashable, Sendable, Codable, ExpressibleByStringLiteral, CustomStringConvertible, CustomDebugStringConvertible {
        public let identifier: String
        public init(_ identifier: String) { self.identifier = identifier }
        public init(stringLiteral value: String) { self.identifier = value }
        public var description: String { identifier }
        public var debugDescription: String { identifier }
        public var isISOLanguage: Bool { (2...3).contains(identifier.count) && identifier.allSatisfy(\.isLetter) }
        public static let english = LanguageCode("en")
        public static let chinese = LanguageCode("zh")
        public static let japanese = LanguageCode("ja")
        public static let korean = LanguageCode("ko")
        public static let french = LanguageCode("fr")
        public static let german = LanguageCode("de")
        public static let spanish = LanguageCode("es")
        public static let italian = LanguageCode("it")
        public static let portuguese = LanguageCode("pt")
        public static let russian = LanguageCode("ru")
        public static let arabic = LanguageCode("ar")
        public static let hindi = LanguageCode("hi")
        public static let dutch = LanguageCode("nl")
    }

    /// A region code ("US").
    public struct Region: Hashable, Sendable, Codable, ExpressibleByStringLiteral, CustomStringConvertible, CustomDebugStringConvertible {
        public let identifier: String
        public init(_ identifier: String) { self.identifier = identifier }
        public init(stringLiteral value: String) { self.identifier = value }
        public var description: String { identifier }
        public var debugDescription: String { identifier }
        public var isISORegion: Bool { identifier.count == 2 && identifier.allSatisfy(\.isLetter) || identifier.count == 3 && identifier.allSatisfy(\.isNumber) }
        public static let unitedStates = Region("US")
        public static let unitedKingdom = Region("GB")
        public static let china = Region("CN")
        public static let japan = Region("JP")
        public static let germany = Region("DE")
        public static let france = Region("FR")
        public static let taiwan = Region("TW")
        public static let hongKong = Region("HK")
        public static let macao = Region("MO")
        public static let southKorea = Region("KR")
        public static let india = Region("IN")
        public static let canada = Region("CA")
        public static let australia = Region("AU")
        public static let italy = Region("IT")
        public static let spain = Region("ES")
        public static let brazil = Region("BR")
        public static let mexico = Region("MX")
        public static let world = Region("001")
    }

    /// A script code ("Hans").
    public struct Script: Hashable, Sendable, Codable, ExpressibleByStringLiteral, CustomStringConvertible, CustomDebugStringConvertible {
        public let identifier: String
        public init(_ identifier: String) { self.identifier = identifier }
        public init(stringLiteral value: String) { self.identifier = value }
        public var description: String { identifier }
        public var debugDescription: String { identifier }
        public static let latin = Script("Latn")
        public static let hanSimplified = Script("Hans")
        public static let hanTraditional = Script("Hant")
        public static let cyrillic = Script("Cyrl")
        public static let arabic = Script("Arab")
        public static let japanese = Script("Jpan")
    }

    /// A language with its script and region ("zh-Hans-CN").
    public struct Language: Hashable, Sendable, Codable {
        public var languageCode: LanguageCode?
        public var script: Script?
        public var region: Region?

        public init(identifier: String) {
            let locale = Locale(identifier: identifier)
            self.init(languageCode: locale.languageCode.map { LanguageCode($0) }, script: locale.scriptCode.map { Script($0) }, region: locale.regionCode.map { Region($0) })
        }

        public init(languageCode: LanguageCode? = nil, script: Script? = nil, region: Region? = nil) {
            self.languageCode = languageCode
            self.script = script
            self.region = region
        }

        public init(components: Components) {
            self.init(languageCode: components.languageCode, script: components.script, region: components.region)
        }

        /// The parts as given ("zh-Hans-CN").
        var _givenIdentifier: String { [languageCode?.identifier, script?.identifier, region?.identifier].compactMap { $0 }.joined(separator: "-") }
        /// The language with the script and region it most likely has filled in ("zh" is
        /// "zh-Hans-CN", "zh-TW" "zh-Hant-TW", "en" "en-Latn-US"), by CLDR's likely subtags for
        /// common languages; a language not in that table is written as given.
        public var maximalIdentifier: String {
            guard let code = languageCode?.identifier.lowercased(), let likely = Locale._likelySubtags[code] else { return _givenIdentifier }
            var likelyScript = likely.script
            if code == "zh", script == nil, let region = region?.identifier, ["TW", "HK", "MO"].contains(region) { likelyScript = "Hant" }
            var likelyRegion = likely.region
            if region == nil, let script = script?.identifier, script != likely.script, let other = Locale._likelyRegionByScript[code + "-" + script] {
                likelyRegion = other
            }
            return [code, script?.identifier ?? likelyScript, region?.identifier ?? likelyRegion].joined(separator: "-")
        }
        /// The fewest parts that fill in to the same maximal identifier ("en-Latn-US" is "en",
        /// "zh-Hant-TW" "zh-TW").
        public var minimalIdentifier: String {
            let maximal = maximalIdentifier
            guard let code = languageCode?.identifier.lowercased(), Locale._likelySubtags[code] != nil else { return _givenIdentifier }
            for candidate in [Language(languageCode: LanguageCode(code)), Language(languageCode: LanguageCode(code), region: region),
                              Language(languageCode: LanguageCode(code), script: script)]
            where candidate.maximalIdentifier == maximal {
                return candidate._givenIdentifier
            }
            return _givenIdentifier
        }
        public var components: Components { Components(languageCode: languageCode, script: script, region: region) }
        /// The language's parent: none is known here.
        public var parent: Language? { nil }
        public func hasCommonParent(with language: Language) -> Bool { languageCode == language.languageCode }
        /// Whether the two fill in to the same language, script and region ("en" and "en-US").
        public func isEquivalent(to language: Language) -> Bool { self == language || maximalIdentifier == language.maximalIdentifier }
        /// Which way the language's characters run: right to left for the Arabic, Hebrew, Thaana,
        /// Syriac and N'Ko scripts and the languages written in them, else left to right.
        public var characterDirection: LanguageDirection {
            if let script { return Locale._rightToLeftScripts.contains(script.identifier) ? .rightToLeft : .leftToRight }
            return Locale.characterDirection(forLanguage: languageCode?.identifier ?? "")
        }
        /// Which way the language's lines follow each other: top to bottom.
        public var lineLayoutDirection: LanguageDirection { languageCode == nil && script == nil ? .unknown : .topToBottom }

        /// The language, script and region a language is made of.
        public struct Components: Hashable, Sendable, Codable {
            public var languageCode: LanguageCode?
            public var script: Script?
            public var region: Region?
            public init(languageCode: LanguageCode? = nil, script: Script? = nil, region: Region? = nil) {
                self.languageCode = languageCode
                self.script = script
                self.region = region
            }
            public init(identifier: String) {
                let language = Language(identifier: identifier)
                self.init(languageCode: language.languageCode, script: language.script, region: language.region)
            }
        }
    }

    /// The locale's language, with its script and region.
    public var language: Language { Language(identifier: identifier) }

    /// CLDR's likely script and region for common languages.
    static let _likelySubtags: [String: (script: String, region: String)] = {
        let table = """
        af Latn ZA, am Ethi ET, ar Arab EG, az Latn AZ, be Cyrl BY, bg Cyrl BG, bn Beng BD, bs Latn BA, ca Latn ES, cs Latn CZ,
        cy Latn GB, da Latn DK, de Latn DE, el Grek GR, en Latn US, es Latn ES, et Latn EE, eu Latn ES, fa Arab IR, fi Latn FI,
        fil Latn PH, fr Latn FR, ga Latn IE, gl Latn ES, gu Gujr IN, he Hebr IL, hi Deva IN, hr Latn HR, hu Latn HU, hy Armn AM,
        id Latn ID, is Latn IS, it Latn IT, ja Jpan JP, ka Geor GE, kk Cyrl KZ, km Khmr KH, kn Knda IN, ko Kore KR, lo Laoo LA,
        lt Latn LT, lv Latn LV, mk Cyrl MK, ml Mlym IN, mn Cyrl MN, mr Deva IN, ms Latn MY, my Mymr MM, nb Latn NO, ne Deva NP,
        nl Latn NL, no Latn NO, pa Guru IN, pl Latn PL, pt Latn BR, ro Latn RO, ru Cyrl RU, si Sinh LK, sk Latn SK, sl Latn SI,
        sq Latn AL, sr Cyrl RS, sv Latn SE, sw Latn TZ, ta Taml IN, te Telu IN, th Thai TH, tl Latn PH, tr Latn TR, uk Cyrl UA,
        ur Arab PK, uz Latn UZ, vi Latn VN, yue Hant HK, zh Hans CN, zu Latn ZA,
        ab Cyrl GE, ak Latn GH, as Beng IN, ast Latn ES, ba Cyrl RU, bm Latn ML, bo Tibt CN, br Latn FR, brx Deva IN, ce Cyrl RU,
        ceb Latn PH, chr Cher US, ckb Arab IQ, co Latn FR, cv Cyrl RU, doi Deva IN, dsb Latn DE, dv Thaa MV, dz Tibt BT, ee Latn GH,
        ff Latn SN, fo Latn FO, fur Latn IT, fy Latn NL, gd Latn GB, gv Latn IM, ha Latn NG, haw Latn US, hsb Latn DE, ig Latn NG,
        ii Yiii CN, jv Latn ID, kab Latn DZ, kl Latn GL, kok Deva IN, ks Arab IN, ku Latn TR, kw Latn GB, ky Cyrl KG, la Latn VA,
        lb Latn LU, lg Latn UG, ln Latn CD, mai Deva IN, mg Latn MG, mi Latn NZ, mni Beng IN, mt Latn MT, nds Latn DE, nn Latn NO,
        nr Latn ZA, nso Latn ZA, ny Latn MW, oc Latn FR, om Latn ET, or Orya IN, os Cyrl GE, ps Arab AF, qu Latn PE, rm Latn CH,
        rn Latn BI, rw Latn RW, sa Deva IN, sah Cyrl RU, sat Olck IN, sc Latn IT, sd Arab PK, se Latn NO, sg Latn CF, sm Latn WS,
        smn Latn FI, sn Latn ZW, so Latn SO, ss Latn ZA, st Latn ZA, su Latn ID, tg Cyrl TJ, ti Ethi ET, tk Latn TM, tn Latn ZA,
        to Latn TO, ts Latn ZA, tt Cyrl RU, tzm Latn MA, ug Arab CN, ve Latn ZA, wa Latn BE, wo Latn SN, xh Latn ZA, yo Latn NG,
        zgh Tfng MA
        """
        var result: [String: (script: String, region: String)] = [:]
        for entry in table.split(separator: ",") {
            let parts = entry.split(separator: " ").map(String.init)
            if parts.count == 3 { result[parts[0]] = (parts[1], parts[2]) }
        }
        return result
    }()

    /// Where a language written in a script other than its likely one is most likely used.
    static let _likelyRegionByScript: [String: String] = [
        "zh-Hant": "TW", "sr-Latn": "RS", "pa-Arab": "PK", "uz-Cyrl": "UZ", "uz-Arab": "AF", "az-Cyrl": "AZ", "ms-Arab": "MY", "bs-Cyrl": "BA",
        "sd-Deva": "IN", "ks-Deva": "IN", "mn-Mong": "CN", "ha-Arab": "NG", "ku-Arab": "IQ",
    ]

    /// Which way a language's characters or lines run, with Apple's raw values.
    public enum LanguageDirection: UInt, Sendable {
        case unknown = 0
        case leftToRight = 1
        case rightToLeft = 2
        case topToBottom = 3
        case bottomToTop = 4
    }

    /// Which way a language's characters run ("ar" and "he" right to left, "en" left to right);
    /// unknown for an empty code.
    public static func characterDirection(forLanguage isoLangCode: String) -> LanguageDirection {
        let parts = isoLangCode.split { $0 == "-" || $0 == "_" }
        guard let language = parts.first?.lowercased(), !language.isEmpty else { return .unknown }
        if let script = parts.dropFirst().first(where: { $0.count == 4 }) {
            return _rightToLeftScripts.contains(script.prefix(1).uppercased() + script.dropFirst().lowercased()) ? .rightToLeft : .leftToRight
        }
        return _rightToLeftLanguages.contains(language) ? .rightToLeft : .leftToRight
    }

    /// Which way a language's lines follow each other: top to bottom for every language written
    /// horizontally; unknown for an empty code.
    public static func lineDirection(forLanguage isoLangCode: String) -> LanguageDirection {
        isoLangCode.isEmpty ? .unknown : .topToBottom
    }

    /// The scripts written right to left (ISO 15924).
    static let _rightToLeftScripts: Set<String> = ["Arab", "Hebr", "Thaa", "Syrc", "Nkoo", "Adlm", "Mand", "Samr", "Rohg"]
    /// The languages CLDR writes right to left by default.
    static let _rightToLeftLanguages: Set<String> = [
        "ar", "arc", "ckb", "dv", "fa", "he", "iw", "ks", "lrc", "mzn", "nqo", "ps", "sd", "syr", "ug", "ur", "yi", "ji",
    ]
    /// The locale's region.
    public var region: Region? { regionCode.map { Region($0) } }

    /// The locale's currency as an ISO 4217 code: the one its identifier names, with an ICU
    /// keyword ("en_US@currency=EUR") or a BCP 47 one ("en-US-u-cu-eur"), as Foundation reads
    /// them, else its region's ("USD" for en_US, "EUR" for de_DE); nil when the locale names
    /// neither, or a region not in the table below.
    public var currencyCode: String? { _currencyKeyword ?? regionCode.flatMap { Locale._currencies[$0.uppercased()] } }

    /// The currency an identifier's keywords name, uppercased.
    var _currencyKeyword: String? {
        let parts = identifier.split(separator: "@", maxSplits: 1)
        if parts.count == 2 {
            for keyword in parts[1].split(separator: ";") {
                let pair = keyword.split(separator: "=", maxSplits: 1)
                if pair.count == 2, pair[0].lowercased() == "currency", !pair[1].isEmpty { return pair[1].uppercased() }
            }
        }
        // A BCP 47 extension: after the "u" singleton, keys of two characters each followed by
        // their values, up to the next singleton.
        let subtags = parts[0].split { $0 == "-" || $0 == "_" }.map { $0.lowercased() }
        guard var index = subtags.firstIndex(of: "u") else { return nil }
        index += 1
        while index < subtags.count, subtags[index].count > 1 {
            if subtags[index] == "cu", index + 1 < subtags.count, (3...8).contains(subtags[index + 1].count) {
                return subtags[index + 1].uppercased()
            }
            index += 1
        }
        return nil
    }

    /// The symbol the locale writes its own currency with ("$" for en_US, "€" for de_DE), else
    /// the currency's code.
    public var currencySymbol: String? {
        guard let code = currencyCode else { return nil }
        switch code {
        case "USD", "CAD", "AUD", "NZD", "MXN", "SGD", "HKD", "ARS", "CLP", "COP": return "$"
        case "EUR": return "€"
        case "GBP": return "£"
        case "INR": return "₹"
        case "KRW": return "₩"
        case "BRL": return "R$"
        case "ILS": return "₪"
        case "UAH": return "₴"
        case "VND": return "₫"
        case "PHP": return "₱"
        case "THB": return "฿"
        case "NGN": return "₦"
        default: return code
        }
    }

    /// Each region's currency (CLDR's current tender).
    static let _currencies: [String: String] = {
        var table: [String: String] = [:]
        for euro in ["AT", "BE", "CY", "DE", "EE", "ES", "FI", "FR", "GR", "HR", "IE", "IT", "LT", "LU", "LV", "MT", "NL", "PT", "SI", "SK"] {
            table[euro] = "EUR"
        }
        let pairs = "US USD GB GBP CA CAD AU AUD NZ NZD JP JPY CN CNY IN INR KR KRW MX MXN BR BRL CH CHF SE SEK NO NOK DK DKK PL PLN "
            + "CZ CZK HU HUF TR TRY ZA ZAR SG SGD HK HKD TW TWD TH THB ID IDR MY MYR PH PHP VN VND IL ILS AE AED SA SAR EG EGP "
            + "NG NGN KE KES AR ARS CL CLP CO COP PE PEN UA UAH RO RON IS ISK PK PKR BD BDT"
        let words = pairs.split(separator: " ").map(String.init)
        for index in stride(from: 0, to: words.count - 1, by: 2) { table[words[index]] = words[index + 1] }
        return table
    }()
}

// MARK: - App group containers

extension FileManager {
    /// The app group's shared container: a folder of its own in the page's files.
    public func containerURL(forSecurityApplicationGroupIdentifier groupIdentifier: String) -> URL? {
        URL(fileURLWithPath: "/Library/Group Containers/\(groupIdentifier)/", isDirectory: true)
    }
}

#endif
