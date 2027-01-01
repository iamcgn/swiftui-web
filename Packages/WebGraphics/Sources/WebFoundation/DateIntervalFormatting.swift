// Date ranges as text on wasm: Foundation's `DateIntervalFormatter` and `Date.IntervalFormatStyle`
// (`(start..<end).formatted(.interval.day().month(.abbreviated).year())`). Each end is written
// with the same pattern and the two are joined by an en dash, collapsed as Foundation's `en`
// output is: a year both ends share at the end of their text is written once ("Jan 3 – Feb 9,
// 2026"), a month too ("Jan 3 – 9, 2026"), and on one day the date once before the two times
// ("Jan 3, 2026, 10:00 – 11:00 AM"). Ends that read the same are written once, and ends on
// different days with times are each written whole, as the single date is ("Jan 3, 2026 at
// 10:00 AM – Jan 4, 2026 at 11:00 AM"), as ICU's interval formats fall back to. Other languages
// go to the host's ranges (the browser's Intl.DateTimeFormat `formatRange`), since the
// collapsing here is English's.
#if os(WASI)

/// The text of a range: `first` and `last` joined by an en dash, written as Foundation's `en`
/// output collapses them. Ends on one day write the date once and then the two times, a
/// meridiem both share written once ("Jan 3, 2026, 10:00 – 11:00 AM"); ends in one month write
/// the month once ("Jan 3 – 9, 2026"); a year both share at the end is written once.
private func _intervalText(_ first: String, _ last: String, year: String, sameMonth: Bool, sameDay: Bool) -> String {
    if first == last { return first }
    let dash = "\u{2009}–\u{2009}"
    if sameDay, let split = _splitTimes(first, last) {
        var start = split.start
        for meridiem in ["\u{202F}AM", "\u{202F}PM", " AM", " PM"] where start.hasSuffix(meridiem) && split.end.hasSuffix(meridiem) {
            start = String(start.dropLast(meridiem.count))
            break
        }
        return (split.date.isEmpty ? "" : split.date + ", ") + start + dash + split.end
    }
    var head = first
    for tail in [", " + year, " " + year] where first.hasSuffix(tail) && last.hasSuffix(tail) {
        head = String(first.dropLast(tail.count))
        break
    }
    // A month name both ends start with, in text with no time, is written once.
    if sameMonth, !head.contains(":"), let space = head.firstIndex(of: " "), last.hasPrefix(String(head[...space])) {
        let month = head[..<space]
        if month.allSatisfy(\.isLetter) {
            return head + dash + String(last.dropFirst(month.count + 1))
        }
    }
    return head + dash + last
}

/// The date both ends share and each end's time, when the texts differ only in their times:
/// the shared text up to its last " at " or ", " before a digit ("" when only times are written).
private func _splitTimes(_ first: String, _ last: String) -> (date: String, start: String, end: String)? {
    let a = Array(first), b = Array(last)
    var shared = 0
    while shared < min(a.count, b.count), a[shared] == b[shared] { shared += 1 }
    for connector in [" at ", ", "].map({ Array($0) }) where shared >= connector.count {
        // The last place in the shared text where the connector starts.
        if let at = stride(from: shared - connector.count, through: 0, by: -1).first(where: { Array(a[$0..<$0 + connector.count]) == connector }) {
            let date = String(a[..<at])
            let start = String(a[(at + connector.count)...])
            let end = String(b[(at + connector.count)...])
            if start.first?.isNumber == true, end.first?.isNumber == true, !start.contains(","), !end.contains(",") {
                return (date, start, end)
            }
        }
    }
    if first.first?.isNumber == true, last.first?.isNumber == true, !first.contains(","), !last.contains(","), first.contains(":") {
        return ("", first, last)
    }
    return nil
}

/// Whether two dates share their month (and year) and their day, in `calendar` and `zone`.
private func _shared(_ a: Date, _ b: Date, calendar: Calendar, zone: TimeZone) -> (month: Bool, day: Bool, year: String) {
    var calendar = calendar
    calendar.timeZone = zone
    let x = calendar.dateComponents([.year, .month, .day], from: a)
    let y = calendar.dateComponents([.year, .month, .day], from: b)
    let month = x.year == y.year && x.month == y.month
    return (month, month && x.day == y.day, String(y.year ?? 0))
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
        if calendar.identifier == .gregorian {
            let skeleton = dateTemplate.flatMap { $0.isEmpty ? nil : $0 }
                ?? _DatePattern.formatterStyleSkeleton(date: Int(dateStyle.rawValue), time: Int(timeStyle.rawValue))
            if let text = _DatePattern.rangeThroughHost(localeIdentifier: locale.identifier, language: locale.languageCode, skeleton: skeleton,
                                                        zone: timeZone.identifier, start: fromDate.timeIntervalSince1970, end: toDate.timeIntervalSince1970) {
                return text
            }
        }
        let formatter = formatter
        let shared = _shared(fromDate, toDate, calendar: calendar, zone: timeZone)
        return _intervalText(formatter.string(from: fromDate), formatter.string(from: toDate), year: shared.year,
                             sameMonth: shared.month, sameDay: shared.day)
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
            if calendar.identifier == .gregorian {
                let skeleton = base.skeleton.isEmpty
                    ? _DatePattern.styleSkeleton(date: base.dateStyle?.rawValue ?? (base.timeStyle == nil ? 1 : 0),
                                                 time: base.timeStyle?.rawValue ?? (base.dateStyle == nil ? 1 : 0))
                    : base.skeleton
                if let text = _DatePattern.rangeThroughHost(localeIdentifier: locale.identifier, language: locale.languageCode, skeleton: skeleton, zone: timeZone.identifier,
                                                            start: range.lowerBound.timeIntervalSince1970, end: range.upperBound.timeIntervalSince1970) {
                    return text
                }
            }
            let shared = _shared(range.lowerBound, range.upperBound, calendar: calendar, zone: timeZone)
            return _intervalText(base.format(range.lowerBound), base.format(range.upperBound), year: shared.year,
                                 sameMonth: shared.month, sameDay: shared.day)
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
