// Date ranges as text on wasm: Foundation's `DateIntervalFormatter` and `Date.IntervalFormatStyle`
// (`(start..<end).formatted(.interval.day().month(.abbreviated).year())`). Each end is written
// with the same pattern and the two are joined by an en dash; a year both ends share at the
// end of their text is written once ("Jan 3 – Feb 9, 2026"), and so is a shared month when
// each end is a month and a day ("Jan 3 – 9, 2026"), as Foundation's `en` output collapses
// them. A date with a time is joined by ", ", and two times on one day write the date once
// ("Jan 3, 2026, 10:00 – 11:00 AM"). Ends that read the same are written once.
#if os(WASI)

/// The text of a range: `first` and `last` joined, the shared trailing year written once, and a
/// shared month too when each end is a month name and a day ("Jan 3 – 9, 2026").
private func _intervalText(_ first: String, _ last: String, year: String) -> String {
    if first == last { return first }
    if let text = _timesText(first, last) { return text }
    for tail in [", " + year, " " + year] where first.hasSuffix(tail) && last.hasSuffix(tail) {
        let head = first.dropLast(tail.count)
        if let day = _sharedMonthDay(head, last.dropLast(tail.count)) { return String(head) + "\u{2009}–\u{2009}" + String(day) + tail }
        return String(head) + "\u{2009}–\u{2009}" + last
    }
    if let day = _sharedMonthDay(Substring(first), Substring(last)) { return first + "\u{2009}–\u{2009}" + String(day) }
    return first + "\u{2009}–\u{2009}" + last
}

/// A range of times: ICU's interval patterns join a date and a time with ", " (not " at "),
/// and two times on one day write the date once, and a shared AM or PM once
/// ("Jan 3, 2026, 10:00 – 11:00 AM"). Nil when either end has no date and time.
private func _timesText(_ first: String, _ last: String) -> String? {
    func split(_ text: String) -> (date: String, time: String)? {
        for joiner in [" at ", ", "] {
            guard let range = text.range(of: joiner, options: .backwards) else { continue }
            let time = text[range.upperBound...]
            guard let start = time.first, start.isNumber, time.contains(":") else { continue }
            return (String(text[..<range.lowerBound]), String(time))
        }
        return nil
    }
    guard let a = split(first), let b = split(last) else { return nil }
    guard a.date == b.date else { return a.date + ", " + a.time + "\u{2009}–\u{2009}" + b.date + ", " + b.time }
    for meridiem in ["\u{202F}AM", "\u{202F}PM"] where a.time.hasSuffix(meridiem) && b.time.hasSuffix(meridiem) {
        return a.date + ", " + String(a.time.dropLast(meridiem.count)) + "\u{2009}–\u{2009}" + b.time
    }
    return a.date + ", " + a.time + "\u{2009}–\u{2009}" + b.time
}

/// The last end's day, when both ends read "<month> <day>" with the same month name (no weekday
/// or time), so the range writes the month once; nil otherwise.
private func _sharedMonthDay(_ first: Substring, _ last: Substring) -> Substring? {
    guard let firstSpace = first.lastIndex(of: " "), let lastSpace = last.lastIndex(of: " ") else { return nil }
    let month = first[..<firstSpace]
    guard month == last[..<lastSpace], !month.isEmpty, month.allSatisfy(\.isLetter) else { return nil }
    let firstDay = first[first.index(after: firstSpace)...], lastDay = last[last.index(after: lastSpace)...]
    guard !firstDay.isEmpty, !lastDay.isEmpty, firstDay.allSatisfy(\.isNumber), lastDay.allSatisfy(\.isNumber) else { return nil }
    return lastDay
}

/// A formatter that creates string representations of time intervals.
open class DateIntervalFormatter: Formatter, @unchecked Sendable {
    public enum Style: UInt, Sendable { case none = 0, short, medium, long, full }

    open var dateStyle: Style = .medium
    open var timeStyle: Style = .medium
    /// A skeleton ("MMMMyyyy"); set, it takes over from the styles.
    open var dateTemplate: String!
    open var locale: Locale! = .autoupdatingCurrent
    open var calendar: Calendar! = .autoupdatingCurrent
    open var timeZone: TimeZone! = .autoupdatingCurrent

    public override init() { super.init() }

    private var formatter: DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.calendar = calendar
        formatter.timeZone = timeZone
        if let dateTemplate, !dateTemplate.isEmpty {
            formatter.setLocalizedDateFormatFromTemplate(dateTemplate)
        } else {
            formatter.dateStyle = DateFormatter.Style(rawValue: dateStyle.rawValue) ?? .none
            formatter.timeStyle = DateFormatter.Style(rawValue: timeStyle.rawValue) ?? .none
        }
        return formatter
    }

    /// The range from `fromDate` to `toDate` as text.
    open func string(from fromDate: Date, to toDate: Date) -> String {
        let formatter = formatter
        var yearCalendar: Calendar = calendar
        yearCalendar.timeZone = timeZone
        let year = String(yearCalendar.component(.year, from: toDate))
        return _intervalText(formatter.string(from: fromDate), formatter.string(from: toDate), year: year)
    }

    /// The interval as text.
    open func string(from dateInterval: DateInterval) -> String? {
        string(from: dateInterval.start, to: dateInterval.end)
    }

    open override func string(for obj: Any?) -> String? {
        (obj as? DateInterval).map { string(from: $0.start, to: $0.end) }
    }
}

extension Date {
    /// A format style that writes a range of dates.
    public struct IntervalFormatStyle: WebFoundation.FormatStyle, Codable, Hashable, Sendable {
        public typealias FormatInput = Range<Date>
        public typealias FormatOutput = String

        var base: Date.FormatStyle

        public typealias DateStyle = Date.FormatStyle.DateStyle
        public typealias TimeStyle = Date.FormatStyle.TimeStyle

        public var locale: Locale { get { base.locale } set { base.locale = newValue } }
        public var calendar: Calendar { get { base.calendar } set { base.calendar = newValue } }
        public var timeZone: TimeZone { get { base.timeZone } set { base.timeZone = newValue } }

        public init(date: DateStyle? = nil, time: TimeStyle? = nil, locale: Locale = .autoupdatingCurrent,
                    calendar: Calendar = .autoupdatingCurrent, timeZone: TimeZone = .autoupdatingCurrent) {
            base = Date.FormatStyle(date: date, time: time, locale: locale, calendar: calendar, timeZone: timeZone)
        }

        public func format(_ range: Range<Date>) -> String {
            var yearCalendar = calendar
            yearCalendar.timeZone = timeZone
            let year = String(yearCalendar.component(.year, from: range.upperBound))
            return _intervalText(base.format(range.lowerBound), base.format(range.upperBound), year: year)
        }

        public func locale(_ locale: Locale) -> Self { var copy = self; copy.base.locale = locale; return copy }

        private func with(_ change: (Date.FormatStyle) -> Date.FormatStyle) -> Self { var copy = self; copy.base = change(base); return copy }
        public func year() -> Self { with { $0.year() } }
        public func month(_ format: Date.FormatStyle.Symbol.Month = .abbreviated) -> Self { with { $0.month(format) } }
        public func day() -> Self { with { $0.day() } }
        public func weekday(_ format: Date.FormatStyle.Symbol.Weekday = .abbreviated) -> Self { with { $0.weekday(format) } }
        public func hour(_ format: Date.FormatStyle.Symbol.Hour = .defaultDigits(amPM: .abbreviated)) -> Self { with { $0.hour(format) } }
        public func minute() -> Self { with { $0.minute() } }
        public func second() -> Self { with { $0.second() } }
        public func timeZone(_ format: Date.FormatStyle.Symbol.TimeZone = .specificName(.short)) -> Self { with { $0.timeZone(format) } }
    }
}

extension WebFoundation.FormatStyle where Self == Date.IntervalFormatStyle {
    /// Writes a range of dates.
    public static var interval: Date.IntervalFormatStyle { Date.IntervalFormatStyle() }
}

extension Range where Bound == Date {
    /// The range as text, in the style.
    public func formatted<S: WebFoundation.FormatStyle>(_ style: S) -> S.FormatOutput where S.FormatInput == Range<Date> { style.format(self) }
    /// The range as text, its dates and times in the styles.
    public func formatted(date: Date.IntervalFormatStyle.DateStyle, time: Date.IntervalFormatStyle.TimeStyle) -> String {
        Date.IntervalFormatStyle(date: date, time: time).format(self)
    }
    /// The range as text, as dates and times in Foundation's default.
    public func formatted() -> String { Date.IntervalFormatStyle(date: .numeric, time: .shortened).format(self) }
}
#endif
