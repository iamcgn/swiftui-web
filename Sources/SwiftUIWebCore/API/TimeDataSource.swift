// Time data sources (iOS 18): `Text(.currentDate, format:)` and its kin show a value that moves
// with the clock (the current date, a range up to or from a date, the time left until a date),
// formatted each time the text resolves, as the live system format styles are.
import WebFoundation

/// A source of time-related data that a text formats and keeps current.
public struct TimeDataSource<Value>: Sendable {
    package let _key: _Key
    package let _value: @Sendable (Date) -> Value

    package enum _Key: Hashable, Sendable {
        case currentDate
        case dateRangeEnding(Date)
        case dateRangeStarting(Date)
        case durationOffset(Date)
    }

    package init(key: _Key, value: @escaping @Sendable (Date) -> Value) {
        _key = key
        _value = value
    }
}

extension TimeDataSource where Value == Date {
    /// A source that produces `Date.now`.
    public static var currentDate: TimeDataSource<Date> { TimeDataSource(key: .currentDate) { $0 } }
}

extension TimeDataSource where Value == Range<Date> {
    /// A source that produces `min(date, Date.now)..<date`.
    public static func dateRange(endingAt date: Date) -> TimeDataSource<Range<Date>> {
        TimeDataSource(key: .dateRangeEnding(date)) { now in min(date, now)..<date }
    }

    /// A source that produces `date..<max(date, Date.now)`.
    public static func dateRange(startingAt date: Date) -> TimeDataSource<Range<Date>> {
        TimeDataSource(key: .dateRangeStarting(date)) { now in date..<max(date, now) }
    }
}

extension TimeDataSource where Value == Duration {
    /// A source that produces the time from `Date.now` to `date`, negative once it has passed.
    public static func durationOffset(to date: Date) -> TimeDataSource<Duration> {
        TimeDataSource(key: .durationOffset(date)) { now in .seconds(date.timeIntervalSince(now)) }
    }
}

/// A format style held for a live text's renderer, which may run on any thread.
private final class _HeldFormat<F: FormatStyle>: @unchecked Sendable {
    let style: F
    init(_ style: F) { self.style = style }
}

extension Text {
    /// Creates a text that shows a time source's value in a format, kept current with the clock.
    public init<V, F: FormatStyle>(_ source: TimeDataSource<V>, format: F) where F.FormatInput == V, F.FormatOutput == String {
        let held = _HeldFormat(format)
        let value = source._value
        self.init(storage: .live(_LiveFormattedText(key: AnyHashable([AnyHashable(source._key), AnyHashable(format)]),
                                                    nextChange: Self.nextChange(source, format)) { now in
            held.style.format(value(now))
        }))
    }

    /// Creates a text that shows a time source's value in an attributed format, kept current
    /// with the clock (its attributes are not kept).
    public init<V, F: FormatStyle>(_ source: TimeDataSource<V>, format: F) where F.FormatInput == V, F.FormatOutput == AttributedString {
        let held = _HeldFormat(format)
        let value = source._value
        self.init(storage: .live(_LiveFormattedText(key: AnyHashable([AnyHashable(source._key), AnyHashable(format)]),
                                                    nextChange: Self.nextChange(source, format)) { now in
            String(held.style.format(value(now)).characters)
        }))
    }

    /// When the current date's text next changes, for a system format style that can tell (a
    /// stopwatch's hundredths, a timer's seconds); the other sources and formats wake each second.
    private static func nextChange<V, F: FormatStyle>(_ source: TimeDataSource<V>, _ format: F) -> (@Sendable (Date) -> Date?)? {
        guard case .currentDate = source._key, let style = format as? any _LiveNextChange else { return nil }
        return { now in style._nextChange(after: now) }
    }
}
