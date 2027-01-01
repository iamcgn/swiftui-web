// The platform-neutral cores of the wasm stand-ins (decision 0017), held to Foundation on
// macOS: the Gregorian arithmetic, the URL parser and base64.
import Testing
import Foundation
@testable import WebFoundation

@Suite struct CalendarMathTests {
    static func foundation(offset: Int, firstWeekday: Int = 1, minimumDays: Int = 1) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: offset)!
        calendar.locale = Locale(identifier: "en_US")
        calendar.firstWeekday = firstWeekday
        calendar.minimumDaysInFirstWeek = minimumDays
        return calendar
    }

    /// Deterministic instants between 1900 and 2100 at odd offsets, plus the edges.
    static var samples: [Double] {
        var generator = SplitMix(seed: 42)
        var times = (0..<400).map { _ in Double(Int(generator.next() % (200 * 366 * 86400)) - 70 * 365 * 86400) }
        times += [0, -1, 86399, 86400, 951782400 /* 2000-02-29 */, 951868799, 1709164800 /* 2024-02-29 */, 4102444800 /* 2100-01-01 */,
                  1704067200 /* 2024-01-01 */, 1735603200 /* 2024-12-31 */, 1767225599, 1767225600 /* 2026-01-01 */]
        return times
    }
    static let offsets = [0, 3600, -18000, 19800, -34200, 46800]

    @Test func fieldsMatchFoundation() {
        for offset in Self.offsets {
            let math = _CalendarMath(offset: offset)
            let calendar = Self.foundation(offset: offset)
            for time in Self.samples {
                let date = Date(timeIntervalSince1970: time)
                let f = math.fields(time)
                let c = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second, .weekday], from: date)
                let ours = [f.year, f.month, f.day, f.hour, f.minute, f.second, f.weekday]
                let theirs = [c.year!, c.month!, c.day!, c.hour!, c.minute!, c.second!, c.weekday!]
                #expect(ours == theirs, "\(time) at \(offset)")
                #expect(f.dayOfYear == calendar.ordinality(of: .day, in: .year, for: date), "dayOfYear \(time)")
                #expect(math.startOfDay(time) == calendar.startOfDay(for: date).timeIntervalSince1970)
                #expect(math.range(of: .day, in: .month, for: time) == calendar.range(of: .day, in: .month, for: date))
                #expect(math.range(of: .weekOfMonth, in: .month, for: time) == calendar.range(of: .weekOfMonth, in: .month, for: date), "weeks in month \(time) at \(offset)")
            }
        }
    }

    @Test func compositionMatchesFoundation() {
        for offset in Self.offsets {
            let math = _CalendarMath(offset: offset)
            let calendar = Self.foundation(offset: offset)
            for time in Self.samples {
                let f = math.fields(time)
                let rebuilt = math.time(year: f.year, month: f.month, day: f.day, hour: f.hour, minute: f.minute, second: f.second)
                #expect(rebuilt == time.rounded(.down), "\(time) at \(offset)")
                // Overflowing fields carry over as Foundation's do.
                for (month, day) in [(13, 1), (14, 40), (0, 1), (-1, 31), (2, 30), (12, 32)] {
                    var components = DateComponents()
                    components.year = f.year; components.month = month; components.day = day; components.hour = f.hour
                    #expect(math.time(year: f.year, month: month, day: day, hour: f.hour) == calendar.date(from: components)!.timeIntervalSince1970, "\(f.year)-\(month)-\(day)")
                }
            }
        }
    }

    @Test func addingMatchesFoundation() {
        // Not `.quarter`: Foundation's `date(byAdding: .quarter, …)` returns the date unchanged.
        let pairs: [(_CalendarUnit, Calendar.Component)] = [(.year, .year), (.month, .month), (.day, .day), (.hour, .hour), (.minute, .minute), (.second, .second), (.weekOfYear, .weekOfYear)]
        for offset in [0, -18000, 19800] {
            let math = _CalendarMath(offset: offset)
            let calendar = Self.foundation(offset: offset)
            for time in Self.samples {
                let date = Date(timeIntervalSince1970: time.rounded(.down))
                for (unit, component) in pairs {
                    for value in [1, -1, 7, -13, 25, 100] {
                        let ours = math.adding(unit, value, to: date.timeIntervalSince1970)
                        let theirs = calendar.date(byAdding: component, value: value, to: date)!.timeIntervalSince1970
                        #expect(ours == theirs, "\(time) + \(value) \(unit) at \(offset)")
                    }
                }
            }
        }
    }

    @Test func weeksMatchFoundation() {
        for (firstWeekday, minimumDays) in [(1, 1), (2, 4), (1, 4), (7, 1)] {
            let math = _CalendarMath(offset: 0, firstWeekday: firstWeekday, minimumDaysInFirstWeek: minimumDays)
            let calendar = Self.foundation(offset: 0, firstWeekday: firstWeekday, minimumDays: minimumDays)
            for time in Self.samples {
                let date = Date(timeIntervalSince1970: time)
                let week = math.weekOfYear(time)
                #expect(week.week == calendar.component(.weekOfYear, from: date), "weekOfYear \(time) fw \(firstWeekday) min \(minimumDays)")
                #expect(week.year == calendar.component(.yearForWeekOfYear, from: date), "yearForWeekOfYear \(time) fw \(firstWeekday) min \(minimumDays)")
                #expect(math.weekOfMonth(time) == calendar.component(.weekOfMonth, from: date), "weekOfMonth \(time) fw \(firstWeekday) min \(minimumDays)")
            }
        }
    }

    @Test func differencesMatchFoundation() {
        let math = _CalendarMath(offset: 0)
        let calendar = Self.foundation(offset: 0)
        let samples = Self.samples.map { $0.rounded(.down) }
        for (i, a) in samples.enumerated() where i % 7 == 0 {
            for b in samples.prefix(60) {
                let ours = math.difference(from: a, to: b, units: [.year, .month, .day, .hour, .minute, .second])
                let theirs = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: Date(timeIntervalSince1970: a), to: Date(timeIntervalSince1970: b))
                let mine: [Int?] = [ours[.year], ours[.month], ours[.day], ours[.hour], ours[.minute], ours[.second]]
                let foundation: [Int?] = [theirs.year, theirs.month, theirs.day, theirs.hour, theirs.minute, theirs.second]
                #expect(mine == foundation, "\(a) to \(b)")
                let days = math.difference(from: a, to: b, units: [.day])
                #expect(days[.day] == calendar.dateComponents([.day], from: Date(timeIntervalSince1970: a), to: Date(timeIntervalSince1970: b)).day)
            }
        }
    }

    // Nanoseconds alone: the count Foundation gives where it fits, and Int's end, not a trap,
    // where it does not (3 seconds of nanoseconds already pass wasm32's Int, #1303).
    @Test func nanosecondDifferencesSaturate() {
        let math = _CalendarMath(offset: 0)
        if Int.bitWidth == 64 {
            for (a, b, expected) in [(0.0, 3.0, 3_000_000_000), (3.0, 0.0, -3_000_000_000), (0.0, 1.0, 1_000_000_000), (10.0, 10.5, 500_000_000)] {
                #expect(math.difference(from: a, to: b, units: [.nanosecond])[.nanosecond] == expected, "\(a) to \(b)")
            }
        }
        #expect(math.difference(from: 0, to: 3.25, units: [.second, .nanosecond]) == [.second: 3, .nanosecond: 250_000_000])
        // Past Int's ends on any platform: a trillion seconds of nanoseconds.
        #expect(math.difference(from: 0, to: 1e12, units: [.nanosecond])[.nanosecond] == Int.max)
        #expect(math.difference(from: 1e12, to: 0, units: [.nanosecond])[.nanosecond] == Int.min)
        #expect(_CalendarMath.saturated(3e9) == Int(exactly: 3e9) ?? Int.max)
        #expect(_CalendarMath.saturated(-3e9) == Int(exactly: -3e9) ?? Int.min)
        #expect(_CalendarMath.saturated(Double(Int.max)) == Int.max && _CalendarMath.saturated(-12.9) == -12)
    }

    struct SplitMix {
        var state: UInt64
        init(seed: UInt64) { state = seed }
        mutating func next() -> UInt64 {
            state &+= 0x9E3779B97F4A7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
            z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
            return z ^ (z >> 31)
        }
    }
}

@Suite struct URLPartsTests {
    static let urls = [
        "https://example.com", "https://example.com/", "http://user:pw@host.example:8080/a/b/c.txt?x=1&y=2#frag",
        "https://example.com/path/to/file.tar.gz", "file:///Users/me/doc.txt", "file:///tmp/dir/", "mailto:someone@example.com",
        "about:blank", "https://[::1]:443/x", "https://example.com/a%20b", "ftp://example.com:21/", "https://example.com/a/b/../c/./d",
        "https://example.com?q=1", "https://example.com#top", "https://example.com/.hidden", "https://example.com/dir.d/file",
        "custom-scheme+x://host/", "https://example.com/a/b/", "/relative/path", "relative/path?x#y",     ]

    @Test func partsMatchFoundation() throws {
        for text in Self.urls {
            guard let theirs = URL(string: text) else { Issue.record("Foundation rejects \(text)"); continue }
            guard let ours = _URLParts.parse(text) else { Issue.record("we reject \(text)"); continue }
            let components = try #require(URLComponents(string: text))
            #expect(ours.string == theirs.absoluteString, Comment(rawValue: text))
            #expect(ours.scheme == theirs.scheme, Comment(rawValue: text))
            #expect(ours.host == theirs.host, Comment(rawValue: text))
            #expect(ours.port == theirs.port, Comment(rawValue: text))
            #expect(ours.user == theirs.user, Comment(rawValue: text))
            #expect(ours.password == theirs.password, Comment(rawValue: text))
            #expect(ours.query == theirs.query, Comment(rawValue: text))
            #expect(ours.fragment == theirs.fragment, Comment(rawValue: text))
            #expect(ours.path == components.percentEncodedPath, Comment(rawValue: text))
            let reference = try pathReference(for: components, url: theirs)
            #expect(ours.lastPathComponent == reference.last, Comment(rawValue: text))
            #expect(ours.pathExtension == reference.pathExtension, Comment(rawValue: text))
            #expect(ours.pathComponents == reference.components, Comment(rawValue: text))
        }
        for bad in ["", "a b", "http://host:port/", "1abc://x", "http://\u{1}"] {
            #expect(_URLParts.parse(bad) == nil, Comment(rawValue: bad))
        }
    }

    /// macOS 15's URL accessors hide opaque paths (mailto:, about:), whereas URLComponents
    /// and current Swift Foundation follow RFC 3986's path-rootless production. Use Foundation's
    /// NSString path utilities on the encoded path, then Foundation's percent decoder on each
    /// component. Older URL accessors also split escaped slashes after decoding (%2F), so even
    /// moving an opaque path under a synthetic authority would not be a portable oracle.
    private func pathReference(for components: URLComponents, url: URL) throws -> (last: String, pathExtension: String, components: [String]) {
        let path = components.percentEncodedPath
        guard components.scheme != nil, components.host == nil, !path.hasPrefix("/") else {
            return (url.lastPathComponent, url.pathExtension, url.pathComponents)
        }
        let encoded = path as NSString
        let last = try #require(encoded.lastPathComponent.removingPercentEncoding)
        var segments = encoded.pathComponents
        if segments.count > 1, segments.last == "/" { segments.removeLast() }
        let decoded = try segments.map { try #require($0.removingPercentEncoding) }
        return (last, (last as NSString).pathExtension, decoded)
    }

    struct RootlessPathCase: Sendable {
        let url: String
        let path: String
        let last: String
        let pathExtension: String
        let components: [String]
    }

    static let rootlessPaths: [RootlessPathCase] = [
        .init(url: "mailto:someone@example.com", path: "someone@example.com", last: "someone@example.com", pathExtension: "com", components: ["someone@example.com"]),
        .init(url: "about:blank", path: "blank", last: "blank", pathExtension: "", components: ["blank"]),
        .init(url: "custom:dir/file.txt", path: "dir/file.txt", last: "file.txt", pathExtension: "txt", components: ["dir", "file.txt"]),
        .init(url: "custom:dir/", path: "dir/", last: "dir", pathExtension: "", components: ["dir"]),
        .init(url: "custom:dir/a%2Fb.txt", path: "dir/a%2Fb.txt", last: "a/b.txt", pathExtension: "txt", components: ["dir", "a/b.txt"]),
        .init(url: "mailto:someone%40example.com?subject=Hello#top", path: "someone%40example.com", last: "someone@example.com", pathExtension: "com", components: ["someone@example.com"]),
        .init(url: "urn:isbn:978-0-00", path: "isbn:978-0-00", last: "isbn:978-0-00", pathExtension: "", components: ["isbn:978-0-00"]),
        .init(url: "custom:?query#fragment", path: "", last: "", pathExtension: "", components: []),
    ]

    @Test(arguments: rootlessPaths)
    func rootlessPathsHaveExplicitRFC3986Components(_ expected: RootlessPathCase) throws {
        let ours = try #require(_URLParts.parse(expected.url))
        let components = try #require(URLComponents(string: expected.url))
        #expect(ours.string == expected.url)
        #expect(ours.path == expected.path)
        #expect(components.percentEncodedPath == expected.path)
        #expect(ours.lastPathComponent == expected.last)
        #expect(ours.pathExtension == expected.pathExtension)
        #expect(ours.pathComponents == expected.components)
        // Check the native reference against the same explicit answers, independently of ours.
        let reference = try pathReference(for: components, url: #require(components.url))
        #expect(reference.last == expected.last)
        #expect(reference.pathExtension == expected.pathExtension)
        #expect(reference.components == expected.components)
    }

    @Test func resolutionMatchesFoundation() {
        let base = "http://a/b/c/d;p?q"
        // RFC 3986 section 5.4.1's normal examples.
        let cases = ["g:h", "g", "./g", "g/", "/g", "//g", "?y", "g?y", "#s", "g#s", "g?y#s", ";x", "g;x", "g;x?y#s", "", ".", "./", "..", "../", "../g", "../..", "../../", "../../g"]
        let expected = ["g:h", "http://a/b/c/g", "http://a/b/c/g", "http://a/b/c/g/", "http://a/g", "http://g", "http://a/b/c/d;p?y", "http://a/b/c/g?y", "http://a/b/c/d;p?q#s",
                        "http://a/b/c/g#s", "http://a/b/c/g?y#s", "http://a/b/c/;x", "http://a/b/c/g;x", "http://a/b/c/g;x?y#s", "http://a/b/c/d;p?q", "http://a/b/c/", "http://a/b/c/",
                        "http://a/b/", "http://a/b/", "http://a/b/g", "http://a/", "http://a/", "http://a/g"]
        let baseParts = _URLParts.parse(base)!
        for (reference, result) in zip(cases, expected) where !reference.isEmpty {
            let ours = _URLParts.parse(reference)!.resolved(against: baseParts).string
            #expect(ours == result, Comment(rawValue: reference))
            let theirs = URL(string: reference, relativeTo: URL(string: base)!)?.absoluteString
            #expect(ours == theirs, "Foundation: \(reference)")
        }
    }
}

@Suite struct Base64Tests {
    @Test func matchesFoundation() {
        var bytes: [UInt8] = []
        for length in 0..<40 {
            bytes = (0..<length).map { UInt8(($0 * 37 + length) % 256) }
            let ours = _Base64.encode(bytes)
            #expect(ours == Data(bytes).base64EncodedString(), "\(length)")
            #expect(_Base64.decode(ours.utf8) == bytes, "\(length)")
            #expect(_Base64.encode(bytes, lineLength: 64) == Data(bytes).base64EncodedString(options: .lineLength64Characters))
        }
        #expect(_Base64.decode("****".utf8) == nil)
        #expect(_Base64.decode("QQ".utf8) == [65])
        #expect(_Base64.decode("Q".utf8) == nil)
        #expect(_Base64.decode("QU JD".utf8) == nil && _Base64.decode("QU JD".utf8, ignoreUnknown: true) == [65, 66, 67])
    }
}

@Suite struct HostRelativeDateTests {
    /// In a language other than English the unit, the signed count, whether named and the
    /// width go to the host; English, a spelled-out count and no host stay with the core.
    @Test func otherLanguagesGoToTheHost() {
        let host: (String, String, Int, Bool, Int) -> String? = { locale, unit, count, named, width in "\(locale) \(unit) \(count) \(named) \(width)" }
        let days = _RelativeDateText.Components(days: -3)
        #expect(_RelativeDateText.text(days, presentation: .numeric, unitsStyle: .wide, locale: "de-DE", host: host) == "de-DE day -3 false 0")
        #expect(_RelativeDateText.text(_RelativeDateText.Components(days: 1), presentation: .named, unitsStyle: .narrow, locale: "fr", host: host) == "fr day 1 true 2")
        #expect(_RelativeDateText.text(_RelativeDateText.Components(), presentation: .named, unitsStyle: .abbreviated, locale: "ja", host: host) == "ja second 0 true 1")
        #expect(_RelativeDateText.text(days, presentation: .numeric, unitsStyle: .wide, locale: nil, host: host) == "3 days ago")
        #expect(_RelativeDateText.text(days, presentation: .numeric, unitsStyle: .spellOut, locale: "de-DE", host: host) == "three days ago")
        #expect(_RelativeDateText.hostLocale("en_GB") == nil && _RelativeDateText.hostLocale("de_AT@calendar=gregorian") == "de-AT")
    }
}

@Suite struct HostMeasurementTests {
    /// A unit in a language other than English takes the host's name and the space before it.
    @Test func otherLanguagesNameTheirUnitsThroughTheHost() {
        let host: (String, String, Double, Int) -> (before: String, after: String)? = { locale, unit, value, width in
            unit == "kilometer" ? ("", "\u{00A0}\(locale)-\(unit)-\(Int(value))-\(width)") : ("km ", "")
        }
        let named = _HostUnits.unitName(symbol: "km", value: 5, width: 0, localeIdentifier: "de_DE", host: host)
        #expect(named?.unit == "de-DE-kilometer-5-0" && named?.separator == "\u{00A0}")
        #expect(_HostUnits.unitName(symbol: "km", value: 5, width: 0, localeIdentifier: "en_US", host: host) == nil)
        #expect(_HostUnits.unitName(symbol: "furlong-ish", value: 5, width: 0, localeIdentifier: "de_DE", host: host) == nil)
        // A name before the number stays with the table.
        #expect(_HostUnits.unitName(symbol: "mi", value: 5, width: 2, localeIdentifier: "de_DE", host: host) == nil)
    }
}

@Suite struct HostUnitsTests {
    /// A language other than English goes to the host with its BCP 47 tag; English stays.
    @Test func otherLanguagesGoToTheHost() {
        let host: (String, [(unit: String, value: Double)], Int, Int, Int) -> String? = { locale, amounts, width, integers, fractions in
            "\(locale) " + amounts.map { "\($0.value) \($0.unit)" }.joined(separator: "+") + " \(width) \(integers) \(fractions)"
        }
        let amounts: [(unit: String, value: Double)] = [("hour", 3), ("minute", 5)]
        #expect(_HostUnits.text(localeIdentifier: "de_DE", amounts: amounts, width: 0, integerDigits: 1, fractionDigits: 0, host: host)
            == "de-DE 3.0 hour+5.0 minute 0 1 0")
        #expect(_HostUnits.text(localeIdentifier: "en_GB", amounts: amounts, width: 0, integerDigits: 1, fractionDigits: 0, host: host) == nil)
        #expect(_HostUnits.text(localeIdentifier: "de_DE", amounts: [], width: 0, integerDigits: 1, fractionDigits: 0, host: host) == nil)
    }
}

@Suite struct HostDateStyleTests {
    /// A language the tables don't carry goes to the host with a BCP 47 tag, the styles and
    /// an IANA zone; the carried ones, a fixed offset and no style at all stay with the tables.
    @Test func uncarriedLanguagesGoToTheHost() {
        let host: (String, Int, Int, String, Double) -> String? = { locale, date, time, zone, seconds in
            "\(locale) \(date) \(time) \(zone) \(Int(seconds))"
        }
        func styled(_ identifier: String, _ language: String?, _ date: Int, _ time: Int, _ zone: String) -> String? {
            _DatePattern.styledThroughHost(localeIdentifier: identifier, language: language, dateStyle: date, timeStyle: time,
                                           zone: zone, time: 86_400, host: host)
        }
        #expect(styled("ru_RU", "ru", 4, 0, "Europe/Moscow") == "ru-RU 4 0 Europe/Moscow 86400")
        #expect(styled("ja_JP@calendar=japanese", "ja", 2, 1, "UTC") == "ja-JP 2 1 UTC 86400")
        #expect(styled("de_DE", "de", 2, 0, "Europe/Berlin") == nil)
        #expect(styled("ru_RU", "ru", 0, 0, "UTC") == nil)
        #expect(styled("ru_RU", "ru", 2, 0, "GMT+0300") == nil)
        #expect(_DatePattern.styledThroughHost(localeIdentifier: "ru_RU", language: "ru", dateStyle: 2, timeStyle: 0, zone: "UTC",
                                               time: 0, host: nil) == nil)
    }

    /// A `Date.FormatStyle` in a language other than English goes to the host with its
    /// skeleton: the fields named, or the styles' own.
    @Test func formatStylesOtherThanEnglishGoToTheHost() {
        let host: (String, String, String, Double) -> String? = { locale, skeleton, zone, _ in "\(locale) \(skeleton) \(zone)" }
        func text(_ identifier: String, _ language: String?, _ skeleton: String, _ zone: String = "UTC") -> String? {
            _DatePattern.skeletonThroughHost(localeIdentifier: identifier, language: language, skeleton: skeleton, zone: zone, time: 0, host: host)
        }
        #expect(text("de_DE", "de", "yMMMd") == "de-DE yMMMd UTC")
        #expect(text("ja_JP", "ja", _DatePattern.styleSkeleton(date: 4, time: 1), "Asia/Tokyo") == "ja-JP yMMMMEEEEdjmm Asia/Tokyo")
        #expect(text("en_GB", "en", "yMMMd") == nil)
        #expect(text("de_DE", "de", "yMMMd", "GMT+0100") == nil)
        #expect(_DatePattern.styleSkeleton(date: 1, time: 0) == "yMd")
        #expect(_DatePattern.styleSkeleton(date: 0, time: 3) == "jmmssz")
    }

    /// A range in a language other than English goes to the host's `formatRange` with its
    /// skeleton and both ends; English, a fixed offset and ends out of order stay here.
    @Test func rangesOtherThanEnglishGoToTheHost() {
        let host: (String, String, String, Double, Double) -> String? = { locale, skeleton, zone, start, end in
            "\(locale) \(skeleton) \(zone) \(Int(start))-\(Int(end))"
        }
        func text(_ identifier: String, _ language: String?, _ skeleton: String, _ zone: String = "UTC", _ start: Double = 0, _ end: Double = 86_400) -> String? {
            _DatePattern.rangeThroughHost(localeIdentifier: identifier, language: language, skeleton: skeleton, zone: zone, start: start, end: end, host: host)
        }
        #expect(text("de_DE", "de", "yMMMd") == "de-DE yMMMd UTC 0-86400")
        #expect(text("ja_JP@calendar=gregorian", "ja", _DatePattern.formatterStyleSkeleton(date: 2, time: 1), "Asia/Tokyo") == "ja-JP yMMMdjmm Asia/Tokyo 0-86400")
        #expect(text("en_US", "en", "yMMMd") == nil)
        #expect(text("de_DE", "de", "yMMMd", "GMT+0100") == nil)
        #expect(text("de_DE", "de", "yMMMd", "UTC", 86_400, 0) == nil)
        #expect(_DatePattern.rangeThroughHost(localeIdentifier: "de_DE", language: "de", skeleton: "yMMMd", zone: "UTC", start: 0, end: 1, host: nil) == nil)
        // DateFormatter's styles as skeletons: the short date with a two-digit year.
        #expect(_DatePattern.formatterStyleSkeleton(date: 1, time: 1) == "yyMdjmm")
        #expect(_DatePattern.formatterStyleSkeleton(date: 4, time: 4) == "yMMMMEEEEdjmmsszzzz")
        #expect(_DatePattern.formatterStyleSkeleton(date: 0, time: 0) == "")
    }
}

@Suite struct NumberFormattingTests {
    static let doubles: [Double] = [3.14159, 1.0 / 3.0, 1234.5678, 12345.6789, 0.1, 100, 2.5, 1e7, 0.000123, 123456789.123456789, -0.5, 0, 0.5, 1.5, 2.675, 1e-7]
    static let integers = [0, 7, 1234, -1234567, 1_000_000]

    /// A currency's symbol in a language other than English comes from the host; a bare code
    /// takes a space; English keeps its own table.
    @Test func currencySymbolsInOtherLanguagesComeFromTheHost() {
        let host: (String, String) -> String? = { locale, code in locale == "fr-CA" && code == "USD" ? "$\u{00A0}US" : code }
        let canadian = _NumberFormatting(style: .currency("USD")).localized(Locale(identifier: "fr_CA"))
        #expect(canadian.localSymbol("usd", host: host) == "$\u{00A0}US")
        #expect(canadian.localSymbol("CHF", host: host) == "CHF\u{00A0}")
        let english = _NumberFormatting(style: .currency("USD")).localized(Locale(identifier: "en_US"))
        #expect(english.localSymbol("USD", host: host) == "$")
        #expect(canadian.localSymbol("USD", host: nil) == "$")
    }

    /// Compact numbers in a language other than English go to the host with the value's
    /// digits and any fraction digits asked for; English, and styles the host form can't
    /// carry, stay with the core.
    @Test func compactNumbersInOtherLanguagesGoToTheHost() {
        let host: (String, String, ClosedRange<Int>?) -> String? = { locale, value, fractions in
            "\(locale) \(value) \(fractions.map { "\($0.lowerBound)-\($0.upperBound)" } ?? "default")"
        }
        var german = _NumberFormatting().localized(Locale(identifier: "de_DE"))
        german.notation = .compactName
        #expect(german.compactLocale == "de-DE")
        #expect(german.compactThroughHost(digits: [1, 2, 3, 4], exponent: 7, negative: false, host: host) == "de-DE 0.1234e7 default")
        #expect(german.compactThroughHost(digits: [5], exponent: 1, negative: true, host: host) == "de-DE -0.5e1 default")
        german.maximumFractionDigits = 1
        #expect(german.compactThroughHost(digits: [1], exponent: 4, negative: false, host: host) == "de-DE 0.1e4 0-1")
        german.signDisplay = .always(includingZero: true)
        #expect(german.compactThroughHost(digits: [1], exponent: 4, negative: false, host: host) == nil)
        var english = _NumberFormatting().localized(Locale(identifier: "en_GB"))
        english.notation = .compactName
        #expect(english.compactLocale == nil)
        #expect(english.compactThroughHost(digits: [1], exponent: 4, negative: false, host: host) == nil)
        var currency = _NumberFormatting(style: .currency("EUR")).localized(Locale(identifier: "de_DE"))
        currency.notation = .compactName
        #expect(currency.compactThroughHost(digits: [1], exponent: 4, negative: false, host: host) == nil)
    }

    /// A Decimal's own digits, past a Double's, held to Foundation's Decimal styles.
    @Test func decimalTextKeepsEveryDigit() {
        let locale = Locale(identifier: "en_US")
        for text in ["12345678901234567890.12", "-98765432109876543.21", "0.1234567890123456789", "1", "0", "1234.5", "99999999999999999.995"] {
            let value = Decimal(string: text)!
            #expect(_NumberFormatting().format(decimalText: value.description) == value.formatted(.number.locale(locale)), "\(text)")
            #expect(_NumberFormatting(style: .percent).format(decimalText: value.description) == value.formatted(.percent.locale(locale)), "\(text) percent")
            var two = _NumberFormatting(); two.minimumFractionDigits = 2; two.maximumFractionDigits = 2
            #expect(two.format(decimalText: value.description) == value.formatted(.number.precision(.fractionLength(2)).locale(locale)), "\(text) frac2")
            var significant = _NumberFormatting(); significant.minimumSignificantDigits = 1; significant.maximumSignificantDigits = 20
            #expect(significant.format(decimalText: value.description) == value.formatted(.number.precision(.significantDigits(1...20)).locale(locale)), "\(text) sig20")
        }
        #expect(_NumberFormatting().format(decimalText: "12345678901234567890.12") == "12,345,678,901,234,567,890.12")
    }

    @Test func decimalPercentAndCurrencyMatchFoundation() {
        // The stand-in implements en_US, independently of the machine's current locale.
        let locale = Locale(identifier: "en_US")
        for value in Self.doubles {
            #expect(_NumberFormatting().format(value) == value.formatted(.number.locale(locale)), "\(value)")
            #expect(_NumberFormatting(style: .percent).format(value) == value.formatted(.percent.locale(locale)), "\(value) percent \(_NumberFormatting(style: .percent).format(value)) vs \(value.formatted(.percent.locale(locale)))")
            #expect(_NumberFormatting(style: .currency("USD")).format(value) == value.formatted(.currency(code: "USD").locale(locale)), "\(value) usd")
            #expect(_NumberFormatting(style: .currency("EUR")).format(value) == value.formatted(.currency(code: "EUR").locale(locale)), "\(value) eur")
            var two = _NumberFormatting(); two.minimumFractionDigits = 2; two.maximumFractionDigits = 2
            #expect(two.format(value) == value.formatted(.number.precision(.fractionLength(2)).locale(locale)), "\(value) frac2")
            var plain = _NumberFormatting(); plain.usesGrouping = false
            #expect(plain.format(value) == value.formatted(.number.grouping(.never).locale(locale)), "\(value) nogroup")
        }
        for value in Self.integers {
            #expect(_NumberFormatting().format(value) == value.formatted(.number.locale(locale)), "\(value)")
            #expect(_NumberFormatting(style: .percent).format(value) == value.formatted(.percent.locale(locale)), "\(value) percent")
            #expect(_NumberFormatting(style: .currency("USD")).format(value) == value.formatted(.currency(code: "USD").locale(locale)), "\(value) usd")
        }
    }

    @Test func roundingRulesAndIncrementsMatchFoundation() {
        let locale = Locale(identifier: "en_US")
        // The style's `rounded(rule:increment:)` sets these two (it is wasm-only, beside the styles).
        var percent = _NumberFormatting(style: .percent)
        percent.roundingIncrement = 1
        #expect(percent.format(7) == 7.formatted(.percent.rounded(increment: 1).locale(locale)))
        var fives = _NumberFormatting()
        fives.roundingRule = .down
        fives.roundingIncrement = 0.05
        #expect(fives.format(1.15) == 1.15.formatted(.number.rounded(rule: .down, increment: 0.05).locale(locale)))
        // A whole result still shows the increment's fraction digits.
        #expect(fives.format(1.0) == 1.0.formatted(.number.rounded(rule: .down, increment: 0.05).locale(locale)))
        // Just under a whole step stays under it, in decimal as ICU works it.
        for rule in [FloatingPointRoundingRule.down, .up, .toNearestOrEven, .towardZero] {
            var ones = _NumberFormatting()
            ones.roundingRule = rule
            ones.roundingIncrement = 1
            for value in [1.999999999, 999999999.6, -1.999999999, 2.5, 0.000001, 12.5] {
                #expect(ones.format(value) == value.formatted(.number.rounded(rule: rule, increment: 1).locale(locale)), "\(value) \(rule)")
            }
        }
        var quarters = _NumberFormatting(style: .percent)
        quarters.roundingRule = .up
        quarters.roundingIncrement = 0.25
        for value in [0.0712, 0.07, -0.0712] {
            #expect(quarters.format(value) == value.formatted(.percent.rounded(rule: .up, increment: 0.25).locale(locale)), "\(value)")
        }
        let rules: [FloatingPointRoundingRule] = [.toNearestOrEven, .toNearestOrAwayFromZero, .up, .down, .towardZero, .awayFromZero]
        for rule in rules {
            var whole = _NumberFormatting()
            whole.maximumFractionDigits = 0
            whole.roundingRule = rule
            for value in [1.9, 2.5, -1.9, -2.5, 3.5, 0.2] {
                let expected = value.formatted(.number.precision(.fractionLength(0)).rounded(rule: rule).locale(locale))
                #expect(whole.format(value) == expected, "\(value) \(rule)")
            }
        }
    }

    /// Whole digits at an integer length (the fields `precision(.integerLength(_:))` and
    /// `integerAndFractionLength` set; the styles' methods are wasm-only): zeros before a short
    /// value, the highest digits of a long one dropped, as ICU's integer width writes them.
    @Test func integerLengthsMatchFoundation() {
        let locale = Locale(identifier: "en_US")
        func digits(_ minimum: Int, _ maximum: Int?, fraction: Int? = nil) -> _NumberFormatting {
            var style = _NumberFormatting()
            style.minimumIntegerDigits = minimum
            style.maximumIntegerDigits = maximum
            if let fraction { style.minimumFractionDigits = fraction; style.maximumFractionDigits = fraction }
            return style
        }
        for value in [5.0, 1234.5, 0.5, 12.25, -7.5, 100.0, 98765.0] {
            #expect(digits(2, 2).format(value) == value.formatted(.number.precision(.integerLength(2)).locale(locale)), "\(value) two")
            #expect(digits(1, 3).format(value) == value.formatted(.number.precision(.integerLength(1...3)).locale(locale)), "\(value) one to three")
            #expect(digits(4, nil).format(value) == value.formatted(.number.precision(.integerLength(4...)).locale(locale)), "\(value) four on")
            #expect(digits(3, 3, fraction: 1).format(value)
                == value.formatted(.number.precision(.integerAndFractionLength(integer: 3, fraction: 1)).locale(locale)), "\(value) three and one")
        }
        for value in [7, 1234, -42, 0] {
            #expect(digits(2, 2).format(value) == value.formatted(.number.precision(.integerLength(2)).locale(locale)), "\(value) two")
            #expect(digits(5, nil).format(value) == value.formatted(.number.precision(.integerLength(5...)).locale(locale)), "\(value) five on")
        }
    }

    /// A negative amount in accounting form: in parentheses in English, with its minus in
    /// German, whose accounting pattern is its standard one.
    @Test func accountingFollowsTheLocale() {
        for identifier in ["en_US", "de_DE"] {
            let locale = Locale(identifier: identifier)
            var euros = _NumberFormatting(style: .currency("EUR")).localized(locale)
            euros.signDisplay = .accounting(always: false, includingZero: false)
            for value in [-1234.5, 12.0] {
                #expect(euros.format(value) == value.formatted(.currency(code: "EUR").sign(strategy: .accounting).locale(locale)), "\(identifier) \(value)")
            }
        }
    }

    // Issue 162: an increment finer than the default six fraction digits shows all of its own.
    @Test func incrementsFinerThanSixDigits() {
        let locale = Locale(identifier: "en_US")
        var fine = _NumberFormatting()
        fine.roundingIncrement = 0.0000001
        for value in [1.0, 1.23456789, 0.5] {
            #expect(fine.format(value) == value.formatted(.number.rounded(increment: 0.0000001).locale(locale)), "\(value) \(fine.format(value))")
        }
    }

    // FoodTruck's `.percent.precision(.significantDigits(3))`: significant digits round whole
    // digits too and pad with zeros to the minimum, as Foundation's ICU styles do.
    @Test func significantDigitsMatchFoundation() {
        let locale = Locale(identifier: "en_US")
        let values = [0.5, 12345.0, 0.000123456, 1.0, 999.96, 0.0, -2.71828, 123.456, 0.1, 99.5, 0.0995]
        for (low, high) in [(3, 3), (1, 3), (2, 6), (1, 1), (1, 19)] {
            var decimal = _NumberFormatting()
            decimal.minimumSignificantDigits = low
            decimal.maximumSignificantDigits = high
            var percent = decimal
            percent.style = .percent
            for value in values {
                let number = value.formatted(.number.precision(.significantDigits(low...high)).locale(locale))
                #expect(decimal.format(value) == number, "\(value) \(low)...\(high): \(decimal.format(value))")
                let percentText = value.formatted(.percent.precision(.significantDigits(low...high)).locale(locale))
                #expect(percent.format(value) == percentText, "\(value) \(low)...\(high) percent: \(percent.format(value))")
            }
            // Past 2^53 an integer keeps its own digits (issue 231).
            for integer in [12345, 7, 0, -98765, 9007199254740993, Int.max, Int.min] {
                #expect(decimal.format(integer) == integer.formatted(.number.precision(.significantDigits(low...high)).locale(locale)), "\(integer) \(low)...\(high)")
            }
        }
    }

    // A locale's separators, grouping sizes, minus sign and percent sign, as Foundation's ICU
    // styles write them, and read back by the same style.
    @Test func localesMatchFoundation() {
        // Swiss German groups with an apostrophe: Apple's ICU writes U+0027, the one on Linux
        // U+2019; the code follows Apple's, so the case is held to Foundation on Apple only.
        #if canImport(Darwin)
        let swiss = ["de_CH"]
        #else
        let swiss: [String] = []
        #endif
        for identifier in ["en_US", "de_DE", "fr_FR", "en_IN", "es_ES", "it_IT", "pt_BR", "sv_SE"] + swiss {
            let locale = Locale(identifier: identifier)
            let number = _NumberFormatting().localized(locale)
            for value in [1234.5, 1234567.891, -98765.4321, 0.5, 12.0] {
                #expect(number.format(value) == value.formatted(.number.locale(locale)), "\(identifier) \(value): \(number.format(value))")
                #expect(number.parse(number.format(value)) == value, "\(identifier) \(value) read back")
            }
            for integer in [1234, 12345, 1234567, -5000] {
                #expect(number.format(integer) == integer.formatted(.number.locale(locale)), "\(identifier) \(integer): \(number.format(integer))")
            }
        }
        for identifier in ["en_US", "de_DE", "fr_FR", "es_ES", "it_IT", "nl_NL"] {
            let locale = Locale(identifier: identifier)
            let euros = _NumberFormatting(style: .currency("EUR")).localized(locale)
            for value in [1234.5, -98765.4321, 0.5] {
                #expect(euros.format(value) == value.formatted(.currency(code: "EUR").locale(locale)), "\(identifier) \(value): \(euros.format(value))")
                #expect(euros.parse(euros.format(value)) == (value * 100).rounded() / 100, "\(identifier) \(value) read back")
            }
        }
        for identifier in ["en_US", "de_DE", "fr_FR", "es_ES"] {
            let locale = Locale(identifier: identifier)
            let percent = _NumberFormatting(style: .percent).localized(locale)
            for value in [0.25, 12.345] {
                #expect(percent.format(value) == value.formatted(.percent.locale(locale)), "\(identifier) \(value): \(percent.format(value))")
            }
        }
    }

    // Significant digits and a rounding increment together: the increment is the precision.
    @Test func significantDigitsWithAnIncrementMatchFoundation() {
        let locale = Locale(identifier: "en_US")
        for value in [12345.0, 7.3, 0.123, 99.96, -2.5] {
            for increment in [0.5, 5.0, 0.05] {
                var core = _NumberFormatting()
                core.minimumSignificantDigits = 3
                core.maximumSignificantDigits = 3
                core.roundingIncrement = increment
                let theirs = value.formatted(.number.precision(.significantDigits(3)).rounded(increment: increment).locale(locale))
                #expect(core.format(value) == theirs, "\(value) by \(increment): \(core.format(value))")
            }
        }
    }

    // Dime's chart labels: `.number.notation(.compactName)` with and without a precision, and
    // the scientific notation, written as Foundation's ICU styles write them.
    @Test func notationsMatchFoundation() {
        let locale = Locale(identifier: "en_US")
        let values = [0.0, 0.1234, 1.234, 12.34, 999.0, 999.9, 1000.0, 1234.0, 1500.0, 9999.0, 12345.0, 99_999.0,
                      123_456.0, 999_950.0, 1_500_000.0, 2_345_678_901.0, 7.5e12, -1234.0, -0.5]
        var compact = _NumberFormatting()
        compact.notation = .compactName
        var scientific = _NumberFormatting()
        scientific.notation = .scientific
        for value in values {
            #expect(compact.format(value) == value.formatted(.number.notation(.compactName).locale(locale)), "\(value): \(compact.format(value))")
            #expect(scientific.format(value) == value.formatted(.number.notation(.scientific).locale(locale)), "\(value): \(scientific.format(value))")
            for digits in [0, 1] {
                var fixed = compact
                fixed.minimumFractionDigits = digits
                fixed.maximumFractionDigits = digits
                let expected = value.formatted(.number.notation(.compactName).precision(.fractionLength(digits)).locale(locale))
                #expect(fixed.format(value) == expected, "\(value) \(digits): \(fixed.format(value))")
            }
        }
        // Past 2^53 an integer keeps its own digits in a notation too (issue 558).
        var exact = scientific
        exact.minimumSignificantDigits = 1
        exact.maximumSignificantDigits = 17
        for integer: Int64 in [10_000_000_000_000_001, 10_000_000_000_000_000, 9_007_199_254_740_993, -9_223_372_036_854_775_807] {
            #expect(exact.format(integer) == integer.formatted(.number.notation(.scientific).precision(.significantDigits(1...17)).locale(locale)), "\(integer): \(exact.format(integer))")
        }
        #expect(exact.format(Int64(10_000_000_000_000_001)) != exact.format(Int64(10_000_000_000_000_000)))
        for integer in [0, 7, 999, 1000, 1234, 15_000, 123_456, -98_765, 1_000_000] {
            #expect(compact.format(integer) == integer.formatted(.number.notation(.compactName).locale(locale)), "\(integer): \(compact.format(integer))")
            #expect(scientific.format(integer) == integer.formatted(.number.notation(.scientific).locale(locale)), "\(integer): \(scientific.format(integer))")
        }
    }

    @Test func parsesLikeFoundation() {
        let core = _NumberFormatting()
        #expect(core.parse("1,234") == 1234)
        #expect(core.parse("3.5") == 3.5)
        #expect(core.parse(" 12 ") == 12)
        #expect(core.parse("abc") == nil)
        #expect(_NumberFormatting(style: .percent).parse("25%") == 0.25)
        #expect(_NumberFormatting(style: .currency("USD")).parse("$12.50") == 12.5)
    }

    @Test func numberFormatterStyles() {
        var none = _NumberFormatting(); none.usesGrouping = false; none.maximumFractionDigits = 0
        #expect(none.format(42) == "42" && none.format(3.14159) == "3" && none.format(1234.5) == "1234")
        var decimal = _NumberFormatting(); decimal.maximumFractionDigits = 3
        #expect(decimal.format(1234.5678) == "1,234.568" && decimal.format(1234567) == "1,234,567")
        var percent = _NumberFormatting(style: .percent); percent.maximumFractionDigits = 0
        #expect(percent.format(0.256) == "26%")
    }

    @Test func roundsToAnIncrement() {
        // `.percent.rounded(increment: 1)` (ButtonKit's progress) and `.number.rounded(increment:)`.
        var percent = _NumberFormatting(style: .percent); percent.roundingIncrement = 1
        #expect(percent.format(0.256) == "26%" && percent.format(0.125) == "12%" && percent.format(1.0) == "100%")
        // An integer percentage is already in percent, as Foundation's IntegerFormatStyle.Percent is.
        #expect(percent.format(1 as Int) == "1%")
        var halves = _NumberFormatting(); halves.roundingIncrement = 0.5
        // An increment's fraction digits always show, as Foundation's do (1.2 → "1.0").
        for value in [1.3, 1.2, 1234.76] {
            #expect(halves.format(value) == value.formatted(.number.rounded(increment: 0.5).locale(Locale(identifier: "en_US"))), "\(value)")
        }
        var down = _NumberFormatting(); down.roundingIncrement = 10; down.roundingRule = .down
        #expect(down.format(57.0) == "50" && down.format(57 as Int) == "50")
    }
}

@Suite struct InlineMarkdownTests {
    private func runs(_ string: String) -> [_InlineMarkdownRun] { _InlineMarkdown.parse(string) }

    @Test func plainTextIsOneRun() {
        #expect(runs("Hello world") == [_InlineMarkdownRun(text: "Hello world")])
        #expect(runs("") == [_InlineMarkdownRun(text: "")])
    }

    @Test func emphasisStrongCodeAndStrikethrough() {
        #expect(runs("Plain **bold** and _italic_ and ***both*** done") == [
            _InlineMarkdownRun(text: "Plain "), _InlineMarkdownRun(text: "bold", bold: true), _InlineMarkdownRun(text: " and "),
            _InlineMarkdownRun(text: "italic", italic: true), _InlineMarkdownRun(text: " and "), _InlineMarkdownRun(text: "both", bold: true, italic: true),
            _InlineMarkdownRun(text: " done")])
        #expect(runs("`code`") == [_InlineMarkdownRun(text: "code", code: true)])
        #expect(runs("~~struck~~ on") == [_InlineMarkdownRun(text: "struck", strikethrough: true), _InlineMarkdownRun(text: " on")])
        #expect(runs("__strong__ *em* nested **a _b_ c**") == [
            _InlineMarkdownRun(text: "strong", bold: true), _InlineMarkdownRun(text: " "), _InlineMarkdownRun(text: "em", italic: true), _InlineMarkdownRun(text: " nested "),
            _InlineMarkdownRun(text: "a ", bold: true), _InlineMarkdownRun(text: "b", bold: true, italic: true), _InlineMarkdownRun(text: " c", bold: true)])
    }

    @Test func linksEscapesAndLooseDelimiters() {
        #expect(runs("[a link](https://example.com) rest") == [_InlineMarkdownRun(text: "a link", link: "https://example.com"), _InlineMarkdownRun(text: " rest")])
        #expect(runs("Escaped \\*stars\\*") == [_InlineMarkdownRun(text: "Escaped *stars*")])
        // Unclosed or space-flanked delimiters stay literal.
        #expect(runs("a * b * c") == [_InlineMarkdownRun(text: "a * b * c")])
        #expect(runs("open **never") == [_InlineMarkdownRun(text: "open **never")])
        #expect(runs("snake_case_name") == [_InlineMarkdownRun(text: "snake_case_name")])
    }
}

// The case changes wasm's `lowercased(with:)`, `uppercased(with:)` and `capitalized(with:)` make
// (issues 213 and 214), held to Foundation's on Apple platforms; Linux's maps some of these its
// own way.
#if canImport(Darwin)
@Suite struct CaseMappingTests {
    /// Greek and Lithuanian go to the host, with the language and the direction; other
    /// languages, and no locale, stay with the tables.
    /// Dutch titles a word's opening "ij" as one letter, as ICU does.
    @Test func dutchTitlesItsIJ() {
        #expect(_CaseMapping.capitalized("ijssel en ijmuiden", dottedI: false, dutch: true) == "IJssel En IJmuiden")
        #expect(_CaseMapping.capitalized("ijssel", dottedI: false) == "Ijssel")
        #if canImport(Darwin)
        #expect("ijssel en ijmuiden".capitalized(with: Locale(identifier: "nl_NL")) == "IJssel En IJmuiden")
        #endif
    }

    @Test func greekAndLithuanianGoToTheHost() {
        let host: (String, String, Bool) -> String? = { text, language, upper in "\(language) \(upper) \(text)" }
        #expect(_CaseMapping.throughHost("άδεια", Locale(identifier: "el_GR"), upper: true, host: host) == "el true άδεια")
        #expect(_CaseMapping.throughHost("Ì", Locale(identifier: "lt"), upper: false, host: host) == "lt false Ì")
        #expect(_CaseMapping.throughHost("a", Locale(identifier: "tr_TR"), upper: true, host: host) == nil)
        #expect(_CaseMapping.throughHost("a", nil, upper: true, host: host) == nil)
        #expect(_CaseMapping.throughHost("a", Locale(identifier: "el_GR"), upper: true, host: nil) == nil)
    }

    static let words = ["ßeta", "123hello", "'hello", "1st place", "ΟΣ", "ΟΔΟΣ ΚΑΙ ΣΑΣ", "ΑΣ. Σ",
                        "i\u{0301}", "I\u{0301}", "I\u{0307}x", "Iİ", "istanbul ılık", "hello wORLD",
                        "straße", "ÉCOLE", "ǆemal ǄEMAL", "x-ray o'neil", "I\u{0323}\u{0307}", "I\u{0323}\u{0307}x"]
    static let locales: [Locale?] = [nil, Locale(identifier: "en_US"), Locale(identifier: "tr_TR"), Locale(identifier: "az")]

    @Test func matchesFoundation() {
        for locale in Self.locales {
            let dotted = _CaseMapping.dottedI(locale)
            let name = locale?.identifier ?? "root"
            for word in Self.words {
                let string = word as NSString
                let lower = _CaseMapping.lowercased(word, dottedI: dotted)
                let upper = _CaseMapping.uppercased(word, dottedI: dotted)
                let title = _CaseMapping.capitalized(word, dottedI: dotted)
                let nsTitle = _CaseMapping.capitalizedAfterUncased(word, dottedI: dotted)
                #expect(lower == string.lowercased(with: locale), "\(word) lower \(name): \(lower)")
                #expect(upper == string.uppercased(with: locale), "\(word) upper \(name): \(upper)")
                // A String titles a word's first letter or digit; NSString any letter after an
                // uncased scalar.
                #expect(title == word.capitalized(with: locale), "\(word) title \(name): \(title)")
                #expect(nsTitle == string.capitalized(with: locale), "\(word) NSString title \(name): \(nsTitle)")
            }
        }
    }

    /// A String's `lowercased(with:)` maps in context, as ICU does: a Turkish I drops a dot above
    /// past other combining marks (issue 214), where NSString's keeps it.
    static let contextWords = ["I\u{0323}\u{0307}", "I\u{0323}\u{0307}x", "I\u{0307}x", "I\u{0301}", "istanbul ılık",
                               "ΟΔΟΣ ΚΑΙ ΣΑΣ", "hello wORLD"]

    @Test func stringLowercasingMatchesFoundation() {
        for locale in Self.locales {
            let dotted = _CaseMapping.dottedI(locale)
            for word in Self.contextWords {
                let lower = _CaseMapping.lowercased(word, dottedI: dotted, contextual: true)
                #expect(lower == word.lowercased(with: locale), "\(word) String lower \(locale?.identifier ?? "root"): \(lower.unicodeScalars.map { String($0.value, radix: 16) })")
            }
        }
    }

    /// The `capitalized` properties: NSString's as Core Foundation does, a String's the same but
    /// leaving an uppercase first letter as it is.
    static let propertyWords = ["ßeta", "123hello", "'hello", "1st place", "don't stop", "x-ray o'neil",
                                "hello wORLD", "ǆemal ǄEMAL", "ÉCOLE normale", "ΟΣ", "ΟΔΟΣ ΚΑΙ ΣΑΣ"]

    @Test func propertyMatchesFoundation() {
        for word in Self.propertyWords {
            let nsTitle = _CaseMapping.capitalizedAfterUncased(word, dottedI: false)
            #expect(nsTitle == (word as NSString).capitalized, "\(word) NSString: \(nsTitle)")
            let title = _CaseMapping.capitalizedAfterUncased(word, dottedI: false, titlesUppercase: false)
            #expect(title == word.capitalized, "\(word): \(title)")
        }
    }
}
#endif

@Suite struct DataBufferTests {
    /// A buffer of any values gives its bytes in memory order, as Foundation's does
    /// (OscarWeather's synthetic radar packs `Int16` samples).
    @Test func buffersOfAnyValuesGiveTheirBytes() {
        var samples: [Int16] = [70, -40, 0x0102]
        let ours = samples.withUnsafeBufferPointer { WebFoundation.Data(buffer: $0) }
        let theirs = samples.withUnsafeBufferPointer { Foundation.Data(buffer: $0) }
        #expect(Array(ours) == Array(theirs))
        #expect(ours.count == 6)
        let mutable = samples.withUnsafeMutableBufferPointer { WebFoundation.Data(buffer: $0) }
        #expect(Array(mutable) == Array(theirs))
        let words: [UInt32] = [1, 0xFFFF_FFFF]
        #expect(Array(words.withUnsafeBufferPointer { WebFoundation.Data(buffer: $0) }) == Array(words.withUnsafeBufferPointer { Foundation.Data(buffer: $0) }))
    }
}
