// Date ranges as text on wasm: Foundation's `DateIntervalFormatter` and `Date.IntervalFormatStyle`
// (`(start..<end).formatted(.interval.day().month(.abbreviated).year())`). Each end is written
// with the same pattern and the two are joined by an en dash; a year both ends share at the
// end of their text is written once ("Jan 3 – Feb 9, 2026"), as Foundation's `en` output
// collapses it, and so is a month both ends share when each reads as a month and a day
// ("Jan 3 – 9, 2026"). Ends that read the same are written once.
#if os(WASI)

/// The text of a range: `first` and `last` joined, the shared trailing year written once, and
/// the shared month too when both ends are in one month of one year (`sameMonth`).
private func _intervalText(_ first: String, _ last: String, year: String, sameMonth: Bool, sameDay: Bool = false) -> String {
    if first == last { return first }
    let dash = "\u{2009}–\u{2009}"
    // Two times on one day in the same half of it: the AM or PM once ("10:00 – 11:30 AM").
    if sameDay, let (time, period) = _timeAndPeriod(first), let (_, lastPeriod) = _timeAndPeriod(last), period == lastPeriod {
        return String(time) + dash + last
    }
    var head = first
    for tail in [", " + year, " " + year] where first.hasSuffix(tail) && last.hasSuffix(tail) {
        head = String(first.dropLast(tail.count))
        break
    }
    // "Jan 3" and "Jan 9, 2026": the month once, then the days ("Jan 3 – 9, 2026"). Only text
    // that is a month's name and a day is collapsed; a weekday, a time or numbers are not.
    if sameMonth, let (month, _) = _monthAndDay(head), let (lastMonth, lastRest) = _monthAndDay(last, allowingYear: year), month == lastMonth {
        return head + dash + lastRest
    }
    return head + dash + last
}

/// A month's name and a day ("Jan 3", "September 30"), with the year after a comma when
/// `allowingYear` names it: the month and the rest from the day on.
private func _monthAndDay(_ text: String, allowingYear year: String? = nil) -> (month: Substring, rest: Substring)? {
    guard let space = text.firstIndex(of: " ") else { return nil }
    let month = text[..<space]
    guard !month.isEmpty, month.allSatisfy({ $0.isLetter || $0 == "." }) else { return nil }
    let rest = text[text.index(after: space)...]
    var day = rest
    if let year, rest.hasSuffix(", " + year) { day = rest.dropLast(year.count + 2) }
    guard (1...2).contains(day.count), day.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
    return (month, rest)
}

/// A time and its half of the day ("10:00\u{202F}AM"): the digits and the period.
private func _timeAndPeriod(_ text: String) -> (time: Substring, period: Substring)? {
    guard let space = text.firstIndex(of: "\u{202F}") else { return nil }
    let time = text[..<space], period = text[text.index(after: space)...]
    guard period == "AM" || period == "PM", !time.isEmpty,
          time.allSatisfy({ $0 == ":" || ($0.isASCII && $0.isNumber) }), time.contains(":") else { return nil }
    return (time, period)
}

/// Whether two dates are on one day in the calendar and zone.
private func _sameDay(_ a: Date, _ b: Date, calendar: Calendar, timeZone: TimeZone) -> Bool {
    var calendar = calendar
    calendar.timeZone = timeZone
    return calendar.dateComponents([.year, .month, .day], from: a) == calendar.dateComponents([.year, .month, .day], from: b)
}

/// Whether two dates are in one month of one year in the calendar and zone.
private func _sameMonth(_ a: Date, _ b: Date, calendar: Calendar, timeZone: TimeZone) -> Bool {
    var calendar = calendar
    calendar.timeZone = timeZone
    return calendar.component(.year, from: a) == calendar.component(.year, from: b)
        && calendar.component(.month, from: a) == calendar.component(.month, from: b)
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
        return _intervalText(formatter.string(from: fromDate), formatter.string(from: toDate), year: year,
                             sameMonth: _sameMonth(fromDate, toDate, calendar: calendar, timeZone: timeZone),
                             sameDay: _sameDay(fromDate, toDate, calendar: calendar, timeZone: timeZone))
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
            return _intervalText(base.format(range.lowerBound), base.format(range.upperBound), year: year,
                                 sameMonth: _sameMonth(range.lowerBound, range.upperBound, calendar: calendar, timeZone: timeZone),
                                 sameDay: _sameDay(range.lowerBound, range.upperBound, calendar: calendar, timeZone: timeZone))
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
