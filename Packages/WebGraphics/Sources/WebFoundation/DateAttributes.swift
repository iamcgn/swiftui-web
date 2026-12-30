// Date.FormatStyle's attributed form (`date.formatted(.dateTime.hour().minute().attributed)`): the
// same text as the plain style, each field's run marked with Foundation's `dateField` attribute
// (`.hour`, `.minute`, `.month`, …), so an app can style one part of a date.
#if os(WASI)

extension AttributeScopes.FoundationAttributes {
    /// Which field of a formatted date a run is.
    public enum DateFieldAttribute: AttributedStringKey {
        public enum Field: Int, Codable, Hashable, Sendable {
            case era, year, relatedGregorianYear, quarter, month, weekOfYear, weekOfMonth, weekday, weekdayOrdinal, day, dayOfYear
            case amPM, hour, minute, second, secondFraction, timeZone
        }
        public typealias Value = Field
        public static let name = "Foundation.DateFormatField"
    }

    public var dateField: DateFieldAttribute { fatalError("an attribute key path, never instantiated") }
}

extension Date {
    /// A date style's attributed form: its text with each field's run marked by `dateField`.
    public struct AttributedStyle: WebFoundation.FormatStyle, Codable, Hashable, Sendable {
        public var base: Date.FormatStyle
        public init(base: Date.FormatStyle) { self.base = base }

        public func format(_ value: Date) -> AttributedString {
            typealias Field = AttributeScopes.FoundationAttributes.DateFieldAttribute.Field
            let input = Date.input(value, calendar: base.calendar, timeZone: base.timeZone)
            var result = AttributedString()
            for token in _DatePattern.tokens(base.pattern) {
                let text = _DatePattern.format([token], input)
                guard !text.isEmpty else { continue }
                var attributes = AttributeContainer()
                if case .field(let letter, _) = token, let field = Self.field(letter) {
                    attributes[AttributeScopes.FoundationAttributes.DateFieldAttribute.self] = field
                }
                result.append(AttributedString(text, attributes: attributes))
            }
            return result
        }

        public func locale(_ locale: Locale) -> Self { Self(base: base.locale(locale)) }

        /// The field an LDML pattern letter writes.
        static func field(_ letter: Character) -> AttributeScopes.FoundationAttributes.DateFieldAttribute.Field? {
            switch letter {
            case "G": .era
            case "y", "u": .year
            case "Y": .year
            case "r": .relatedGregorianYear
            case "Q", "q": .quarter
            case "M", "L": .month
            case "w": .weekOfYear
            case "W": .weekOfMonth
            case "E", "c", "e": .weekday
            case "F": .weekdayOrdinal
            case "d": .day
            case "D": .dayOfYear
            case "a", "b", "B": .amPM
            case "h", "H", "K", "k", "J": .hour
            case "m": .minute
            case "s": .second
            case "S", "A": .secondFraction
            case "z", "Z", "O", "v", "V", "x", "X": .timeZone
            default: nil
            }
        }
    }
}

extension Date.FormatStyle {
    /// The same text, each field's run marked by the `dateField` attribute.
    public var attributed: Date.AttributedStyle { Date.AttributedStyle(base: self) }
    public typealias Attributed = Date.AttributedStyle
}
#endif
