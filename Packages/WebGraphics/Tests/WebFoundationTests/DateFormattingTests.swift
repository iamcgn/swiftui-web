// pf-web-foundation-gaps: the date pattern core held to Foundation's en_US output for the
// `Date.FormatStyle` styles and symbols, `DateFormatter`'s styles and patterns, ISO 8601 and
// the relative forms.
import Testing
import Foundation
@testable import WebFoundation

/// Foundation on macOS 26 is the reference (its ICU made the goldens). macOS 15's and Linux's
/// swift-foundation ICU differ in a few places — the zero localized GMT offset as a bare "GMT"
/// (CLDR's zero format), the hour without its period padded to two digits, Amete Alem reported
/// as Gregorian, a 385-day Hebrew 5806 — so those comparisons run only on current systems.
let foundationIsCurrent: Bool = {
    #if os(macOS)
    return ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 26
    #else
    return false
    #endif
}()

@Suite struct DateFormattingTests {
    static let zone = TimeZone(secondsFromGMT: 0)!
    static let locale = Locale(identifier: "en_US")
    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        calendar.locale = locale
        return calendar
    }
    static let math = _CalendarMath(offset: 0)

    /// A spread of instants: every hour of a day, month ends, both halves of the day, 1900–2100.
    static var samples: [Date] {
        var generator = CalendarMathTests.SplitMix(seed: 11)
        var times = (0..<120).map { _ in Double(Int(generator.next() % (200 * 366 * 86400)) - 70 * 365 * 86400) }
        times += [0, 43200, 1_775_000_000, 1_767_225_600, 1_775_912_645.25, 2_000_000_000, 951_782_400, 4_102_444_799]
        return times.map { Date(timeIntervalSince1970: $0.rounded(.down)) }
    }

    /// The pattern core's input, with Foundation's names for the zone (the browser's `Intl`
    /// provides them on wasm; the engine is what is under test).
    static func input(_ date: Date) -> _DateFormatInput {
        _DateFormatInput(time: date.timeIntervalSince1970, math: math) { style in
            switch style {
            case "long": return zone.localizedName(for: .standard, locale: locale) ?? "GMT"
            case "shortGeneric": return zone.localizedName(for: .shortGeneric, locale: locale) ?? "GMT"
            case "longGeneric": return zone.localizedName(for: .generic, locale: locale) ?? "GMT"
            case "identifier": return zone.identifier
            default: return zone.abbreviation(for: date) ?? "GMT"
            }
        }
    }

    /// Patterns in German, French, Spanish, Italian, Portuguese and Dutch: the language's month
    /// and weekday names, as Foundation's DateFormatter writes them, and read back.
    @Test func localeNamesMatchFoundation() {
        for language in ["de", "fr", "es", "it", "pt", "nl"] {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: language)
            formatter.timeZone = Self.zone
            formatter.calendar = Self.calendar
            let symbols = _DateSymbols.forLanguage(language)
            for month in 0..<12 {
                let date = Date(timeIntervalSince1970: 1_767_225_600 + Double(month) * 31 * 86400 + 3 * 3600)
                for pattern in ["EEEE d MMMM y", "MMMM", "LLLL", "EEEE", "MMM", "EEE"] {
                    formatter.dateFormat = pattern
                    #expect(_DatePattern.format(pattern, Self.input(date), symbols: symbols) == formatter.string(from: date), "\(language) \(pattern) \(month)")
                }
                for dateStyle in 0...4 {
                    for timeStyle in 0...2 {
                        formatter.dateStyle = DateFormatter.Style(rawValue: UInt(dateStyle))!
                        formatter.timeStyle = DateFormatter.Style(rawValue: UInt(timeStyle))!
                        formatter.dateFormat = nil
                        let pattern = _DatePattern.formatterPattern(dateStyle: dateStyle, timeStyle: timeStyle, language: language)
                        // Spanish joins a long date and a time with "a las" in Apple's ICU and
                        // with a comma in the one on Linux; the code follows Apple's.
                        #if !canImport(Darwin)
                        if language == "es", dateStyle == 3, timeStyle > 0 { continue }
                        #endif
                        #expect(_DatePattern.format(pattern, Self.input(date), symbols: symbols) == formatter.string(from: date), "\(language) styles \(dateStyle) \(timeStyle): \(pattern)")
                    }
                }
                let read = _DatePattern.parse(_DatePattern.format("d MMMM y", Self.input(date), symbols: symbols), pattern: "d MMMM y", symbols: symbols)
                #expect(read?.month == Self.calendar.component(.month, from: date), "\(language) read back \(month)")
            }
        }
    }

    @Test func dateAndTimeStylesMatchFoundation() {
        let dates: [(Int?, Date.FormatStyle.DateStyle?)] = [(nil, nil), (0, .omitted), (1, .numeric), (2, .abbreviated), (3, .long), (4, .complete)]
        let times: [(Int?, Date.FormatStyle.TimeStyle?)] = [(nil, nil), (0, .omitted), (1, .shortened), (2, .standard), (3, .complete)]
        for date in Self.samples {
            for (d, dateStyle) in dates {
                for (t, timeStyle) in times {
                    var style = Date.FormatStyle(date: dateStyle, time: timeStyle, locale: Self.locale, calendar: Self.calendar, timeZone: Self.zone)
                    if dateStyle == nil, timeStyle == nil { style = Date.FormatStyle(locale: Self.locale, calendar: Self.calendar, timeZone: Self.zone) }
                    if dateStyle == nil, let timeStyle { style = Date.FormatStyle(time: timeStyle, locale: Self.locale, calendar: Self.calendar, timeZone: Self.zone) }
                    if timeStyle == nil, let dateStyle { style = Date.FormatStyle(date: dateStyle, locale: Self.locale, calendar: Self.calendar, timeZone: Self.zone) }
                    let dateRaw = d ?? (t == nil ? 1 : 0), timeRaw = t ?? (d == nil ? 1 : 0)
                    let pattern = _DatePattern.stylePattern(date: dateRaw, time: timeRaw)
                    // Foundation names the fixed GMT zone "GMT+0" before 1970 while `abbreviation(for:)`
                    // says "GMT"; the engine takes the host's name, so zone forms are compared from 1970.
                    if pattern.contains("z"), date.timeIntervalSince1970 < 0 { continue }
                    #expect(_DatePattern.format(pattern, Self.input(date)) == style.format(date), "date \(String(describing: d)) time \(String(describing: t)) at \(date.timeIntervalSince1970)")
                }
            }
        }
    }

    /// Symbol combinations and the skeletons they are, as `Date.FormatStyle` builds them.
    static let symbolCases: [(String, @Sendable (Date.FormatStyle) -> Date.FormatStyle)] = [
        ("y", { $0.year() }), ("yy", { $0.year(.twoDigits) }), ("MMM", { $0.month() }), ("MMMM", { $0.month(.wide) }), ("M", { $0.month(.defaultDigits) }),
        ("MM", { $0.month(.twoDigits) }), ("MMMMM", { $0.month(.narrow) }), ("d", { $0.day() }), ("dd", { $0.day(.twoDigits) }), ("EEE", { $0.weekday() }),
        ("EEEE", { $0.weekday(.wide) }), ("EEEEE", { $0.weekday(.narrow) }), ("EEEEEE", { $0.weekday(.short) }), ("h", { $0.hour() }), ("J", { $0.hour(.defaultDigits(amPM: .omitted)) }),
        ("JJ", { $0.hour(.twoDigits(amPM: .omitted)) }), ("hh", { $0.hour(.twoDigits(amPM: .abbreviated)) }), ("m", { $0.minute() }), ("mm", { $0.minute(.twoDigits) }), ("s", { $0.second() }),
        ("G", { $0.era() }), ("GGGG", { $0.era(.wide) }), ("QQQ", { $0.quarter() }), ("QQQQ", { $0.quarter(.wide) }), ("Q", { $0.quarter(.oneDigit) }),
        ("D", { $0.dayOfYear() }), ("DDD", { $0.dayOfYear(.threeDigits) }), ("w", { $0.week() }), ("W", { $0.week(.weekOfMonth) }),
        ("yMMMd", { $0.year().month().day() }), ("yMMMMd", { $0.year().month(.wide).day() }), ("yMd", { $0.year().month(.defaultDigits).day() }),
        ("MMMd", { $0.month().day() }), ("Md", { $0.month(.defaultDigits).day() }), ("yMMM", { $0.year().month() }), ("yMMMM", { $0.year().month(.wide) }),
        ("yM", { $0.year().month(.defaultDigits) }), ("hm", { $0.hour().minute() }), ("Jm", { $0.hour(.defaultDigits(amPM: .omitted)).minute() }), ("hms", { $0.hour().minute().second() }),
        ("Jms", { $0.hour(.defaultDigits(amPM: .omitted)).minute().second() }), ("ms", { $0.minute().second() }), ("yMMMEd", { $0.year().month().day().weekday() }),
        ("yMMMMEEEEd", { $0.year().month(.wide).day().weekday(.wide) }), ("MMMEd", { $0.month().day().weekday() }), ("MEd", { $0.month(.defaultDigits).day().weekday() }),
        ("yMEd", { $0.year().month(.defaultDigits).day().weekday() }), ("Ed", { $0.day().weekday() }), ("Ehm", { $0.weekday().hour().minute() }),
        ("yMMMdhm", { $0.year().month().day().hour().minute() }), ("yMMMMdhm", { $0.year().month(.wide).day().hour().minute() }), ("yMdJm", { $0.year().month(.defaultDigits).day().hour(.defaultDigits(amPM: .omitted)).minute() }),
        ("MMMdhms", { $0.month().day().hour().minute().second() }), ("yMMMEdhm", { $0.year().month().day().weekday().hour().minute() }),
        ("yQQQ", { $0.year().quarter() }), ("GyMMMd", { $0.era().year().month().day() }), ("MMMMd", { $0.month(.wide).day() }), ("yyMMdd", { $0.year(.twoDigits).month(.twoDigits).day(.twoDigits) }),
        ("hmz", { $0.hour().minute().timeZone() }), ("hmsz", { $0.hour().minute().second().timeZone() }), ("hmO", { $0.hour().minute().timeZone(.localizedGMT(.short)) }),
    ]

    @Test func symbolSkeletonsMatchFoundation() {
        let base = Date.FormatStyle(locale: Self.locale, calendar: Self.calendar, timeZone: Self.zone)
        for date in Self.samples.prefix(40) {
            for (skeleton, build) in Self.symbolCases {
                if skeleton.contains("z"), date.timeIntervalSince1970 < 0 { continue }
                // Older ICU pads the hour without its period ("J") and names the zero offset "GMT".
                if !foundationIsCurrent, skeleton.contains("J") || skeleton.contains("z") || skeleton.contains("O") { continue }
                let theirs = build(base).format(date)
                let ours = _DatePattern.format(_DatePattern.pattern(forSkeleton: skeleton), Self.input(date))
                #expect(ours == theirs, "\(skeleton) → \(_DatePattern.pattern(forSkeleton: skeleton)) at \(date.timeIntervalSince1970)")
            }
        }
    }

    @Test func formatterStylesAndPatternsMatchFoundation() {
        let formatter = DateFormatter()
        formatter.locale = Self.locale
        formatter.timeZone = Self.zone
        formatter.calendar = Self.calendar
        for date in Self.samples.prefix(30) {
            for dateStyle in 0...4 {
                for timeStyle in 0...4 {
                    formatter.dateStyle = DateFormatter.Style(rawValue: UInt(dateStyle))!
                    formatter.timeStyle = DateFormatter.Style(rawValue: UInt(timeStyle))!
                    formatter.dateFormat = nil
                    let pattern = _DatePattern.formatterPattern(dateStyle: dateStyle, timeStyle: timeStyle)
                    if pattern.contains("z"), date.timeIntervalSince1970 < 0 { continue }
                    #expect(_DatePattern.format(pattern, Self.input(date)) == formatter.string(from: date), "styles \(dateStyle) \(timeStyle) at \(date.timeIntervalSince1970)")
                }
            }
            for pattern in ["yyyy-MM-dd'T'HH:mm:ssZ", "EEEE, d MMMM yyyy", "h 'o''clock' a", "yyyy.MM.dd G 'at' HH:mm:ss zzz", "EEE, MMM d, ''yy", "hh:mm:ss a, zzzz", "K:mm a, z", "yyyyy.MMMMM.dd GGG hh:mm aaa",
                            "D/w/W F", "QQQQ yyyy", "u-MM-dd", "yyyy-MM-dd'T'HH:mm:ss.SSSXXX", "xx x xxx", "ZZZZ ZZZZZ", "OOOO O", "e ee c cc EEEEEE", "L LL LLL LLLL", "k kk", "A"] {
                if !foundationIsCurrent, pattern.contains("O") || pattern.contains("ZZZZ") { continue }   // older ICU: a bare "GMT" at zero
                formatter.dateFormat = pattern
                if (pattern.contains("z") || pattern.contains("v")), date.timeIntervalSince1970 < 0 { continue }
                #expect(_DatePattern.format(pattern, Self.input(date)) == formatter.string(from: date), "\(pattern) at \(date.timeIntervalSince1970)")
            }
        }
    }

    @Test func templatesMatchFoundation() {
        for template in ["yMMMd", "MMMd", "yMMMMEEEEd", "Hm", "hm", "yMd", "MMMMd", "yMMM", "Md", "yQQQ", "hms", "Ehm", "yMEd", "y", "d", "MMM"] {
            #expect(_DatePattern.pattern(forSkeleton: template) == DateFormatter.dateFormat(fromTemplate: template, options: 0, locale: Self.locale), Comment(rawValue: template))
        }
    }

    @Test func parsingReadsWhatFormattingWrote() {
        for date in Self.samples.prefix(40) {
            for pattern in ["M/d/y, h:mm:ss\u{202F}a", "MMMM d, y 'at' h:mm\u{202F}a", "yyyy-MM-dd'T'HH:mm:ssXXXXX", "EEEE, MMMM d, y", "MMM d, y", "d MMM yyyy HH:mm", "yyyy-MM-dd HH:mm:ss.SSS"] {
                let text = _DatePattern.format(pattern, Self.input(date))
                let fields = _DatePattern.parse(text, pattern: pattern)
                #expect(fields != nil, "\(pattern): \(text)")
                guard let fields else { continue }
                // Patterns without a time read midnight; those without seconds drop them.
                var expected = date.timeIntervalSince1970
                let hasTime = pattern.contains("H") || pattern.contains("h"), hasSeconds = pattern.contains("s")
                if !hasTime { expected = Self.math.startOfDay(expected) } else if !hasSeconds { expected -= Double(Self.math.fields(expected).second) }
                #expect(fields.time(in: Self.math) == expected, "\(pattern): \(text)")
            }
        }
        let formatter = DateFormatter()
        formatter.locale = Self.locale
        formatter.timeZone = Self.zone
        formatter.dateFormat = "yyyy-MM-dd HH:mm Z"
        for text in ["2026-10-09 15:04 +0200", "1999-12-31 23:59 -0530", "2000-02-29 00:00 +0000"] {
            #expect(_DatePattern.parse(text, pattern: formatter.dateFormat)?.time(in: Self.math) == formatter.date(from: text)?.timeIntervalSince1970, Comment(rawValue: text))
        }
        #expect(_DatePattern.parse("not a date", pattern: "yyyy-MM-dd") == nil && _DatePattern.parse("2026-13-45 extra", pattern: "yyyy-MM-dd") == nil)
    }

    @Test func iso8601MatchesFoundation() {
        for date in Self.samples.prefix(40) {
            #expect(_DatePattern.format("yyyy-MM-dd'T'HH:mm:ssXXXX", Self.input(date)) == date.formatted(.iso8601), "iso at \(date.timeIntervalSince1970)")
            #expect(_DatePattern.format("yyyy-MM-dd", Self.input(date)) == date.formatted(.iso8601.year().month().day()), "iso date at \(date.timeIntervalSince1970)")
            #expect(_DatePattern.format("yyyy-MM-dd'T'HH:mm:ss.SSSXXXX", Self.input(date)) == date.formatted(.iso8601.year().month().day().time(includingFractionalSeconds: true).timeZone(separator: .omitted)), "iso fractional at \(date.timeIntervalSince1970)")
            #expect(_DatePattern.format("yyyy-MM-dd'T'HH:mm:ssXXXXX", Self.input(date)) == date.formatted(.iso8601.year().month().day().time(includingFractionalSeconds: false).timeZone(separator: .colon)), "iso colon at \(date.timeIntervalSince1970)")
            #expect(_DatePattern.format("yyyy-MM-dd HH:mm:ss", Self.input(date)) == date.formatted(.iso8601.year().month().day().dateTimeSeparator(.space).time(includingFractionalSeconds: false)), "iso space at \(date.timeIntervalSince1970)")
        }
    }

    /// Calendar years: the same span of one year, 11 months and 30 days is "next year" from
    /// January 1 and "in 2 years" from December 31 (Foundation's answers on those days).
    @Test func relativeYearsCountCalendarYears() {
        let newYear: Double = 1_798_762_080        // 2027-01-01 00:08Z
        let newYearsEve: Double = 1_798_675_680    // 2026-12-31 00:08Z
        let span: Double = 730 * 86400
        let fromNewYear = _RelativeDateText.Components(from: newYear, to: newYear + span, math: Self.math)
        let fromEve = _RelativeDateText.Components(from: newYearsEve, to: newYearsEve + span, math: Self.math)
        let back = _RelativeDateText.Components(from: newYear, to: newYear - span, math: Self.math)
        let numeric: String = _RelativeDateText.text(fromNewYear, presentation: .numeric, unitsStyle: .wide)
        let named: String = _RelativeDateText.text(fromNewYear, presentation: .named, unitsStyle: .wide)
        let eve: String = _RelativeDateText.text(fromEve, presentation: .numeric, unitsStyle: .wide)
        let ago: String = _RelativeDateText.text(back, presentation: .numeric, unitsStyle: .wide)
        #expect(numeric == "in 1 year")
        #expect(named == "next year")
        #expect(eve == "in 2 years")
        #expect(ago == "2 years ago")
        // The formatter keeps whole units: still one year.
        let whole: String = _RelativeDateText.text(fromEve, presentation: .numeric, unitsStyle: .wide, rounding: false)
        #expect(whole == "in 1 year")
        // Months and weeks from the reference's week and month (Foundation's answers on macOS).
        let cases: [(Double, Double, String)] = [
            (1_798_762_080, 27, "next month"),        // Friday 2027-01-01: a month from Sunday, December 27
            (1_773_554_400, 27, "in 3 weeks"),        // Sunday 2026-03-15: three weeks by the calendar
            (1_773_554_400, 13, "next week"),
            (1_835_438_400, -60, "last month"),       // 2028-02-29 back to 2027-12-31
            (1_835_438_400, -91, "2 months ago"),
            (1_798_762_080, 364, "in 11 months"),     // to 2027-12-31: not yet a year from January 1
            (1_798_762_080, -340, "last year"),       // to 2026-01-26
            (1_830_297_600, -6, "6 days ago"),        // midnight, 2028-01-01
        ]
        for (reference, days, expected) in cases {
            let target: Double = reference + days * 86400
            let span = _RelativeDateText.Components(from: reference, to: target, math: Self.math)
            let text: String = _RelativeDateText.text(span, presentation: .named, unitsStyle: .wide)
            #expect(text == expected, "\(reference) \(days)")
        }
    }

    #if canImport(ObjectiveC)
    /// Foundation's answers at fixed dates (New Year, leap days, month ends, past and future),
    /// through `Date.AnchoredRelativeFormatStyle`, which tells its anchor relative to the date it
    /// formats, as `Date.RelativeFormatStyle` tells a date relative to now.
    @Test func relativeFormsMatchFoundationOnFixedDates() {
        guard #available(macOS 15, iOS 18, *) else { return }
        let nows: [Double] = [1_798_762_080, 1_798_675_680, 1_791_763_440, 1_791_759_840, 1_835_438_400, 1_830_297_600,
                              1_813_062_630, 1_738_281_600, 1_893_455_999, 1_773_554_400, 1_911_753_900]
        let seconds: [Double] = [5, 59, 60, 119, 3599, 3600, 7200, 86399]
        let days: [Double] = [1, 2, 6, 7, 13, 14, 20, 21, 27, 28, 29, 30, 31, 45, 59, 60, 61, 75, 89, 90, 91, 120, 150, 179, 180, 181,
                              200, 240, 270, 300, 330, 334, 340, 345, 350, 355, 360, 364, 365, 366, 400, 450, 500, 547, 548, 549,
                              600, 700, 720, 729, 730, 731, 800, 1000, 1095, 1096, 1460, 3650]
        var offsets: [Double] = seconds
        for day in days { offsets.append(day * 86400) }
        var calendar = Self.calendar
        calendar.timeZone = Self.zone
        var mismatches: [String] = []
        var total = 0
        for now in nows {
            for magnitude in offsets {
                for offset in [magnitude, -magnitude] {
                    let reference = Date(timeIntervalSince1970: now)
                    let date = reference.addingTimeInterval(offset)
                    let numericStyle = Date.AnchoredRelativeFormatStyle(anchor: date, presentation: .numeric, unitsStyle: .wide, locale: Self.locale, calendar: calendar)
                    let namedStyle = Date.AnchoredRelativeFormatStyle(anchor: date, presentation: .named, unitsStyle: .wide, locale: Self.locale, calendar: calendar)
                    let components = _RelativeDateText.Components(from: now, to: now + offset, math: Self.math)
                    let pairs: [(String, String, String)] = [
                        ("numeric", _RelativeDateText.text(components, presentation: .numeric, unitsStyle: .wide), numericStyle.format(reference)),
                        ("named", _RelativeDateText.text(components, presentation: .named, unitsStyle: .wide), namedStyle.format(reference)),
                    ]
                    for (kind, ours, theirs) in pairs {
                        total += 1
                        if ours != theirs {
                            let split = "\(components.years)y \(components.months)m \(components.weeks)w \(components.days)d \(components.hours)h"
                            mismatches.append("RELGRID now=\(Int(now)) \(reference) offset=\(offset / 86400)d \(kind) ours=\(ours) theirs=\(theirs) [\(split)]")
                        }
                    }
                }
            }
        }
        print("RELGRID \(mismatches.count) of \(total) differ")
        for line in mismatches { print(line) }
        #expect(mismatches.isEmpty, "\(mismatches.count) of \(total) relative forms differ from Foundation's (RELGRID lines)")
    }
    #endif

    @Test func relativeFormsMatchFoundation() {
        let offsets: [Double] = [-5, -59, -60, -119, -3599, -3600, -7200, -86399, -86400, -172800, -604800, -1_209_600, -2_592_000, -5_184_000, -31_536_000, -63_072_000,
                                 5, 59, 60, 3600, 7200, 86400, 172800, 604800, 2_592_000, 31_536_000, 63_072_000, 0]
        var calendar = Self.calendar
        calendar.timeZone = Self.zone
        #if canImport(ObjectiveC)
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = Self.locale
        formatter.calendar = calendar
        #endif
        for offset in offsets {
            // The style measures from the current time; the reference is taken just before each call.
            // Thirty days, sixty and two years depend on the date the test runs on (30 days is
            // "in 1 month" from Monday, 2026-10-12 and "in 4 weeks" from the Sunday before; 730
            // days "in 1 year" from 2027-01-01), which `_RelativeDateText.Components` measures as
            // Foundation does, so every offset is compared on whatever day this runs (#1591).
            for (presentation, theirPresentation) in [(_RelativeDateText.Presentation.numeric, Date.RelativeFormatStyle.Presentation.numeric), (.named, .named)] {
                for (units, theirUnits) in [(_RelativeDateText.UnitsStyle.wide, Date.RelativeFormatStyle.UnitsStyle.wide), (.abbreviated, .abbreviated), (.narrow, .narrow), (.spellOut, .spellOut)] {
                    let now = Date()
                    let date = now.addingTimeInterval(offset)
                    let style = Date.RelativeFormatStyle(presentation: theirPresentation, unitsStyle: theirUnits, locale: Self.locale, calendar: calendar)
                    let theirs = style.format(date)
                    let components = _RelativeDateText.Components(from: now.timeIntervalSince1970, to: date.timeIntervalSince1970, math: Self.math)
                    let ours = _RelativeDateText.text(components, presentation: presentation, unitsStyle: units)
                    #expect(ours == theirs, "\(offset) \(presentation) \(units)")
                }
            }
            #if canImport(ObjectiveC)   // corelibs Foundation has no RelativeDateTimeFormatter
            // The formatter keeps whole units (no rounding) and maps full and spellOut to the style's,
            // short to abbreviated, abbreviated to narrow.
            let now = Date(timeIntervalSince1970: 1_775_000_000)
            let date = now.addingTimeInterval(offset)
            let components = _RelativeDateText.Components(from: now.timeIntervalSince1970, to: date.timeIntervalSince1970, math: Self.math)
            for (theirUnits, units) in [(RelativeDateTimeFormatter.UnitsStyle.full, _RelativeDateText.UnitsStyle.wide), (.spellOut, .spellOut), (.short, .abbreviated), (.abbreviated, .narrow)] {
                formatter.unitsStyle = theirUnits
                formatter.dateTimeStyle = .numeric
                let ours = _RelativeDateText.text(components, presentation: .numeric, unitsStyle: units, rounding: false)
                #expect(ours == formatter.localizedString(for: date, relativeTo: now), "formatter \(offset) \(theirUnits)")
            }
            #endif
        }
        // Months measured from the reference's week: thirty days from Sunday, 2026-10-11 is
        // "4 weeks" (a month from that Sunday is November 11, a day past), from Monday, 2026-10-12
        // "1 month" (measured from the Sunday before).
        let october = Date(timeIntervalSince1970: 1_791_676_800)   // 2026-10-11 00:00Z, a Sunday
        let thirtyDays = _RelativeDateText.Components(from: october.timeIntervalSince1970, to: october.timeIntervalSince1970 + 2_592_000, math: Self.math)
        #expect(_RelativeDateText.text(thirtyDays, presentation: .numeric, unitsStyle: .wide) == "in 4 weeks")
        let monday: Double = 1_791_763_200   // 2026-10-12 00:00Z
        let thirtyFromMonday = _RelativeDateText.Components(from: monday, to: monday + 2_592_000, math: Self.math)
        #expect(_RelativeDateText.text(thirtyFromMonday, presentation: .numeric, unitsStyle: .wide) == "in 1 month")
        let september = Date(timeIntervalSince1970: 1_789_171_200)   // 2026-09-12 00:00Z
        let thirtyFromSeptember = _RelativeDateText.Components(from: september.timeIntervalSince1970, to: september.timeIntervalSince1970 + 2_592_000, math: Self.math)
        #expect(_RelativeDateText.text(thirtyFromSeptember, presentation: .numeric, unitsStyle: .wide) == "in 1 month")
        #expect(_RelativeDateText.text(.init(minutes: 59, seconds: 59), presentation: .numeric, unitsStyle: .wide) == "in 1 hour")
        #expect(_RelativeDateText.text(.init(hours: -23, minutes: -59), presentation: .named, unitsStyle: .wide) == "yesterday")
        #expect(_RelativeDateText.text(.init(years: 1, months: 11), presentation: .numeric, unitsStyle: .wide) == "in 2 years")
    }
}
