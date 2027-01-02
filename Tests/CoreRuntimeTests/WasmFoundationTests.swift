// pf-web-foundation-gaps: the public wasm stand-ins over their cores: Data slices with their
// indices, string encodings, URLComponents, named time zones answered by a host, the other
// calendars, wrapping addition, the date format styles and DateFormatter.
#if os(WASI)
import Testing
import WASILibc
import WebFoundation
import WebCombine

@Suite(.serialized) struct WasmFoundationTests {
    // Foundation's NSInteger and NSUInteger accessors (Camera-SwiftUI reads a session's
    // interruption reason with `integerValue`), truncating as the others do.
    @Test func numbersGiveTheirIntegerValues() {
        #expect(NSNumber(value: 42).integerValue == 42 && NSNumber(value: -3.9).integerValue == -3)
        #expect(NSNumber(value: UInt64.max).unsignedIntegerValue == UInt.max && NSNumber(value: 7).unsignedIntegerValue == 7)
        #expect(NSNumber(value: true).integerValue == 1 && NSNumber(value: 2.5).doubleValue == 2.5)
        #expect(NSNumber(value: 0).boolValue == false && NSNumber(value: 12).stringValue == "12")
    }

    @Test func dataSlicesKeepTheirIndices() {
        var data = Data([10, 20, 30, 40, 50])
        let slice = data[1..<4]
        #expect(slice.startIndex == 1 && slice.endIndex == 4 && slice.count == 3 && slice[1] == 20 && slice[3] == 40)
        #expect(Array(slice) == [20, 30, 40] && slice.first == 20 && slice.firstIndex(of: 30) == 2)
        #expect(Data(slice).startIndex == 0 && Data(slice) == Data([20, 30, 40]) && slice == Data([20, 30, 40]))
        #expect(slice.subdata(in: 2..<4) == Data([30, 40]) && slice.subdata(in: 2..<4).startIndex == 0)
        #expect(slice[2..<4].startIndex == 2 && Array(slice[2..<4]) == [30, 40])
        data[1..<3] = Data([21])
        #expect(Array(data) == [10, 21, 40, 50])
        #expect(data.range(of: Data([40, 50])) == 2..<4 && data.range(of: Data([99])) == nil)
        var mutable = slice
        mutable.append(60)
        #expect(mutable.startIndex == 1 && mutable.endIndex == 5 && mutable[4] == 60)
        mutable.replaceSubrange(1..<2, with: [1, 2])
        #expect(Array(mutable) == [1, 2, 30, 40, 60])
    }

    private func regionCount<D: DataProtocol>(_ data: D) -> Int { data.regions.count }
    private func firstByte<C: ContiguousBytes>(_ bytes: C) -> UInt8? { bytes.withUnsafeBytes { $0.first } }
    private func zeroed<M: MutableDataProtocol>(_ data: M) -> M where M.Index == Int {
        var data = data
        data.resetBytes(in: data.startIndex..<(data.startIndex + 1))
        return data
    }

    @Test func dataIsFoundationsByteProtocolsAndTheirForms() {
        let data = Data([10, 20, 10, 20])
        // DataProtocol, ContiguousBytes and MutableDataProtocol, as generic code reaches them.
        #expect(regionCount(data) == 1 && firstByte(data) == 10 && Array(zeroed(data)) == [0, 20, 10, 20])
        // An anchored search only matches at the range's start, or its end going backwards.
        #expect(data.range(of: Data([20]), options: .anchored) == nil && data.range(of: Data([10]), options: .anchored) == 0..<1)
        #expect(data.range(of: Data([20]), options: [.anchored, .backwards]) == 3..<4)
        #expect(data.range(of: Data([10]), options: [.anchored, .backwards]) == nil)
        // copyBytes into a buffer of any values, from a range in the value's own indices.
        var words = [UInt16](repeating: 0, count: 2)
        let copied = words.withUnsafeMutableBufferPointer { data.copyBytes(to: $0) }
        #expect(copied == 4 && words == [UInt16(20) << 8 | 10, UInt16(20) << 8 | 10])
        var two = [UInt8](repeating: 0, count: 8)
        let slice = data[1..<4]
        #expect(two.withUnsafeMutableBufferPointer { slice.copyBytes(to: $0, from: 2..<4) } == 2 && two[0..<2] == [10, 20])
        // Appends and replacements from buffers of any values, in memory order.
        var built = Data()
        let wide: [UInt16] = [0x0102]
        wide.withUnsafeBufferPointer { built.append($0) }
        built.append(contentsOf: [3] as [UInt8])
        #expect(Array(built) == [2, 1, 3])
        built.replaceSubrange(0..<1, with: Data([7, 8]))
        let raw: [UInt8] = [9]
        raw.withUnsafeBytes { built.replaceSubrange(3..<4, with: $0.baseAddress!, count: 1) }
        wide.withUnsafeBufferPointer { built.replaceSubrange(0..<0, with: $0) }
        #expect(Array(built) == [2, 1, 7, 8, 1, 9])
    }

    @Test func stringEncodings() {
        let text = "café ü 日本 🙂"
        // `data(using:)` is also FoundationEssentials' (returning its Data): the result's type picks ours.
        let utf8: Data = text.data(using: .utf8)!
        let utf16: Data = text.data(using: .utf16)!
        let utf16BE: Data = text.data(using: .utf16BigEndian)!
        let utf32: Data = text.data(using: .utf32)!
        #expect(String(data: utf8, encoding: .utf8) == text && String(data: utf16, encoding: .utf16) == text)
        #expect(String(data: utf16BE, encoding: .utf16BigEndian) == text && String(data: utf32, encoding: .utf32) == text)
        let ascii: Data? = text.data(using: .ascii), latin: Data? = text.data(using: .isoLatin1), shiftJIS: Data? = text.data(using: .shiftJIS)
        #expect(ascii == nil && latin == nil && shiftJIS == nil)
        let lossy: Data = text.data(using: .ascii, allowLossyConversion: true)!
        #expect(String(decoding: lossy, as: UTF8.self) == "cafe u ?? ?")
        // With the lossy flag and nothing to pick the result type, ours wins (KeychainAccess).
        guard let strict = text.data(using: .utf8, allowLossyConversion: false) else { Issue.record("no UTF-8"); return }
        let ours: Data = strict
        #expect(ours == utf8)
        let cafe: Data? = "café".data(using: .isoLatin1), euro: Data? = "€".data(using: .windowsCP1252)
        #expect(cafe?.bytes == [0x63, 0x61, 0x66, 0xE9] && euro?.bytes == [0x80])
        #expect(String(data: Data([0xC3]), encoding: .utf8) == nil && String(data: Data([0x41, 0x42]), encoding: .ascii) == "AB")
        #expect("abc".lengthOfBytes(using: .utf16) == 8 && "abc".cString(using: .utf8) == [97, 98, 99, 0])
        #expect(String(data: Data([0xFF, 0xFE, 0x41, 0x00]), encoding: .utf16) == "A")
    }

    @Test func urlComponentsAndInternationalHosts() throws {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "bücher.example"
        components.path = "/a b/ü"
        components.port = 8080
        components.queryItems = [URLQueryItem(name: "a b", value: "c&d"), URLQueryItem(name: "ü", value: nil), URLQueryItem(name: "q", value: "x?y/z#w")]
        components.fragment = "frag ment"
        #expect(components.string == "https://xn--bcher-kva.example:8080/a%20b/%C3%BC?a%20b=c%26d&%C3%BC&q=x?y/z%23w#frag%20ment")
        #expect(components.url?.host == "xn--bcher-kva.example" && components.percentEncodedHost == "b%C3%BCcher.example" && components.encodedHost == "xn--bcher-kva.example")
        #expect(components.percentEncodedPath == "/a%20b/%C3%BC" && components.query == "a b=c&d&ü&q=x?y/z#w")
        let parsed = try #require(URLComponents(string: "https://user:p%40ss@xn--bcher-kva.example:81/p%20a?x=1&y=a%20b&z&w=#f%20g"))
        #expect(parsed.host == "bücher.example" && parsed.user == "user" && parsed.password == "p@ss" && parsed.port == 81 && parsed.path == "/p a" && parsed.fragment == "f g")
        #expect(parsed.queryItems?.map(\.name) == ["x", "y", "z", "w"] && parsed.queryItems?.map(\.value) == ["1", "a b", nil, ""])
        #expect(URLComponents(string: "not a url")?.string == "not%20a%20url")
        var changed = parsed
        changed.queryItems = nil
        #expect(changed.string == "https://user:p%40ss@xn--bcher-kva.example:81/p%20a#f%20g")
        var noSlash = try #require(URLComponents(string: "https://host"))
        noSlash.path = "noslash"
        #expect(noSlash.string == nil)
        let relative = try #require(URLComponents(string: "/relative/path?q=1"))
        #expect(relative.url(relativeTo: URL(string: "https://base.example/dir/"))?.absoluteString == "https://base.example/relative/path?q=1")
        #expect(URL(string: "https://Bücher.Example/ü")?.absoluteString == "https://xn--bcher-kva.example/%C3%BC")
        #expect(URL(string: "https://例え.テスト/")?.host == "xn--r8jz45g.xn--zckzah")
        #expect(URL(string: "https://h/p?a=1")?.appending(queryItems: [URLQueryItem(name: "b", value: "2")]).absoluteString == "https://h/p?a=1&b=2")
    }

    /// A pretend host: Europe/Berlin with its 2026 transitions, answered like `Intl` would.
    private func withBerlin<R>(_ body: () throws -> R) rethrows -> R {
        let saved = (TimeZone._hostOffset, TimeZone._hostName, TimeZone._hostIdentifier)
        TimeZone._hostOffset = { identifier, time in
            guard identifier == "Europe/Berlin" else { return nil }
            // Summer time between the last Sundays of March and October (the year taken from the
            // mean year length: the transitions are far from January 1).
            let year = 1970 + Int((time / 31_556_952).rounded(.down))
            let (start, end) = _CalendarMathProbe.transitions(year)
            return time >= start && time < end ? 7200 : 3600
        }
        TimeZone._hostName = { identifier, time, style in
            guard identifier == "Europe/Berlin" else { return nil }
            let summer = TimeZone._hostOffset?(identifier, time) == 7200
            switch style {
            case "short": return summer ? "GMT+2" : "GMT+1"
            case "long": return summer ? "Central European Summer Time" : "Central European Standard Time"
            case "shortGeneric": return "Germany Time"
            default: return "Central European Time"
            }
        }
        TimeZone._hostIdentifier = "Europe/Berlin"
        defer { (TimeZone._hostOffset, TimeZone._hostName, TimeZone._hostIdentifier) = saved }
        return try body()
    }

    @Test func namedZonesFollowTheHost() {
        withBerlin {
            let berlin = TimeZone(identifier: "Europe/Berlin")!
            #expect(TimeZone(identifier: "Mars/Olympus") == nil && TimeZone.current.identifier == "Europe/Berlin")
            let winter = Date(timeIntervalSince1970: 1_767_225_600)   // 2026-01-01
            let summer = Date(timeIntervalSince1970: 1_782_000_000)   // 2026-06-21
            #expect(berlin.secondsFromGMT(for: winter) == 3600 && berlin.secondsFromGMT(for: summer) == 7200)
            #expect(!berlin.isDaylightSavingTime(for: winter) && berlin.isDaylightSavingTime(for: summer) && berlin.daylightSavingTimeOffset(for: summer) == 3600)
            #expect(berlin.abbreviation(for: summer) == "GMT+2" && berlin.localizedName(for: .standard, locale: nil) != nil)
            let transition = berlin.nextDaylightSavingTimeTransition(after: winter)
            #expect(transition == Date(timeIntervalSince1970: 1_774_746_000))   // 2026-03-29 01:00Z
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = berlin
            // 2026-03-29 02:30 does not exist: it moves to 03:30 summer time.
            let gap = calendar.date(from: DateComponents(year: 2026, month: 3, day: 29, hour: 2, minute: 30))!
            #expect(calendar.component(.hour, from: gap) == 3 && gap.timeIntervalSince1970 == 1_774_746_000 + 1800)
            // Adding a day keeps the wall clock across the change.
            let before = calendar.date(from: DateComponents(year: 2026, month: 3, day: 28, hour: 12))!
            let after = calendar.date(byAdding: .day, value: 1, to: before)!
            #expect(calendar.component(.hour, from: after) == 12 && after.timeIntervalSince(before) == 23 * 3600)
            #expect(TimeZone(identifier: "GMT+2")?.secondsFromGMT == 7200 && TimeZone(identifier: "UTC")?.identifier == "GMT")
        }
    }

    /// Dates past what 32 bits of seconds hold (2038 and on, 1901 and back): `Int` is 32 bits
    /// here, and this arithmetic trapped. The values are Foundation's (held to it natively in
    /// WebFoundationTests' far-date cases).
    @Test func datesOutsideThirtyTwoBitsOfSeconds() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        let start = calendar.date(from: DateComponents(year: 2012, month: 1, day: 1))!
        #expect(calendar.date(byAdding: .year, value: 100, to: start)?.timeIntervalSince1970 == 51_864 * 86_400.0)   // 2112-01-01
        let turn = Date(timeIntervalSince1970: 4_102_444_800)   // 2100-01-01
        #expect(calendar.dateComponents([.year, .month, .day, .hour, .weekday], from: turn) == DateComponents(year: 2100, month: 1, day: 1, hour: 0, weekday: 6))
        #expect(calendar.date(from: DateComponents(year: 2100, month: 1, day: 1)) == turn && calendar.startOfDay(for: turn.addingTimeInterval(5_000)) == turn)
        let past = Date(timeIntervalSince1970: 2_147_483_648)   // one second past the 32-bit end: 2038-01-19 03:14:08
        #expect(calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: past) == DateComponents(year: 2038, month: 1, day: 19, hour: 3, minute: 14, second: 8))
        let before = Date(timeIntervalSince1970: -2_147_483_649)   // 1901-12-13 20:45:51
        #expect(calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: before) == DateComponents(year: 1901, month: 12, day: 13, hour: 20, minute: 45, second: 51))
        #expect(calendar.date(byAdding: .day, value: 36_525, to: past)?.timeIntervalSince1970 == 2_147_483_648 + 36_525 * 86_400.0)
        #expect(calendar.date(byAdding: .hour, value: 1_000_000, to: past)?.timeIntervalSince1970 == 2_147_483_648 + 3_600_000_000.0)
        #expect(calendar.dateComponents([.year], from: before, to: turn).year == 198)
        // ISO 8601 coding of such a date, both ways.
        let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
        let json = try? encoder.encode([turn])
        #expect(json.map { String(decoding: $0, as: UTF8.self) } == "[\"2100-01-01T00:00:00Z\"]")
        #expect(json.flatMap { try? decoder.decode([Date].self, from: $0) } == [turn])
    }

    @Test func calendarsAndWrapping() {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = .gmt
        let date = gregorian.date(from: DateComponents(year: 2026, month: 1, day: 31, hour: 23))!
        #expect(gregorian.date(byAdding: .hour, value: 2, to: date, wrappingComponents: true) == gregorian.date(from: DateComponents(year: 2026, month: 1, day: 31, hour: 1)))
        #expect(gregorian.date(byAdding: .day, value: 1, to: date, wrappingComponents: true) == gregorian.date(from: DateComponents(year: 2026, month: 1, day: 1, hour: 23)))
        #expect(gregorian.date(byAdding: .month, value: 12, to: date, wrappingComponents: true) == date)
        var hebrew = Calendar(identifier: .hebrew)
        hebrew.timeZone = .gmt
        let components = hebrew.dateComponents([.era, .year, .month, .day], from: date)
        #expect(components.year == 5786 && components.month == 5 && components.day == 13 && components.era == 0)   // 13 Shevat 5786
        var japanese = Calendar(identifier: .japanese)
        japanese.timeZone = .gmt
        #expect(japanese.component(.year, from: date) == 8 && japanese.component(.era, from: date) == 236)
        var islamic = Calendar(identifier: .islamicCivil)
        islamic.timeZone = .gmt
        #expect(islamic.component(.year, from: date) == 1447 && islamic.range(of: .day, in: .month, for: date)!.count <= 30)
        var persian = Calendar(identifier: .persian)
        persian.timeZone = .gmt
        #expect(persian.dateComponents([.year, .month, .day], from: date).year == 1404)
        #expect(Calendar(identifier: .iso8601).firstWeekday == 2)
    }

    @Test func dateStylesAndFormatter() {
        let gmt = TimeZone.gmt
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = gmt
        let date = Date(timeIntervalSince1970: 1_775_000_000)   // 2026-03-31 23:33:20Z
        let style = Date.FormatStyle(locale: Locale(identifier: "en_US"), calendar: calendar, timeZone: gmt)
        #expect(style.format(date) == "3/31/2026, 11:33\u{202F}PM")
        #expect(date.formatted(style.year().month().day()) == "Mar 31, 2026" && style.month(.wide).day().format(date) == "March 31")
        #expect(style.hour().minute().format(date) == "11:33\u{202F}PM" && style.hour(.defaultDigits(amPM: .omitted)).minute().format(date) == "11:33")
        #expect(Date.FormatStyle(date: .complete, time: .standard, calendar: calendar, timeZone: gmt).format(date) == "Tuesday, March 31, 2026 at 11:33:20\u{202F}PM")
        #expect(Date.FormatStyle(date: .abbreviated, time: .omitted, calendar: calendar, timeZone: gmt).format(date) == "Mar 31, 2026")
        #expect(date.formatted(.iso8601) == "2026-03-31T23:33:20Z" && Date.ISO8601Style().format(date) == "2026-03-31T23:33:20Z")
        #expect(date.formatted(.iso8601.year().month().day()) == "2026-03-31")
        #expect((try? Date("2026-03-31T23:33:20Z", strategy: .iso8601)) == date)
        #expect((try? Date("2026-03-31T23:33:20.500+02:00", strategy: .iso8601)) == Date(timeIntervalSince1970: 1_775_000_000 - 7200 + 0.5))
        #expect((try? style.year().month().day().parseStrategy.parse("Mar 31, 2026")) == Date(timeIntervalSince1970: 1_774_915_200))
        let verbatim = Date.VerbatimFormatStyle(format: "\(year: .defaultDigits)-\(month: .twoDigits)-\(day: .twoDigits) at \(hour: .twoDigits(amPM: .omitted)):\(minute: .twoDigits)", timeZone: gmt, calendar: calendar)
        #expect(verbatim.format(date) == "2026-03-31 at 11:33")
        var relative = Date.RelativeFormatStyle(presentation: .named, unitsStyle: .wide, calendar: calendar)
        relative._reference = date
        #expect(relative.format(date.addingTimeInterval(-86400)) == "yesterday" && relative.format(date.addingTimeInterval(7200)) == "in 2 hours")
        let formatter = DateFormatter()
        formatter.timeZone = gmt
        formatter.calendar = calendar
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        #expect(formatter.string(from: date) == "Mar 31, 2026 at 11:33\u{202F}PM")
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ssZ"
        #expect(formatter.string(from: date) == "2026-03-31T23:33:20+0000" && formatter.date(from: "2026-03-31T23:33:20+0200") == date.addingTimeInterval(-7200))
        formatter.setLocalizedDateFormatFromTemplate("yMMMMd")
        #expect(formatter.dateFormat == "MMMM d, y" && formatter.string(from: date) == "March 31, 2026")
        let relativeFormatter = RelativeDateTimeFormatter()
        relativeFormatter.calendar = calendar
        #expect(relativeFormatter.localizedString(for: date.addingTimeInterval(-3599), relativeTo: date) == "59 minutes ago")
    }

    /// The registration domain is one for every instance, as on Foundation (#1299), so a test
    /// that registers starts from an empty domain and puts the previous one back (#1353).
    private func freshRegistrationDomain() -> [String: Any] {
        let previous = UserDefaults.standard.volatileDomain(forName: UserDefaults.registrationDomain)
        UserDefaults.standard.removeVolatileDomain(forName: UserDefaults.registrationDomain)
        return previous
    }
    private func restoreRegistrationDomain(_ previous: [String: Any]) {
        UserDefaults.standard.setVolatileDomain(previous, forName: UserDefaults.registrationDomain)
    }

    // Decision 0021: `UserDefaults` over the host's store, `Bundle` for SPM resource accessors.
    @Test func userDefaultsRoundTripThroughTheHostStore() throws {
        let registration = freshRegistrationDomain()
        defer { restoreRegistrationDomain(registration) }
        nonisolated(unsafe) var saved: [String: String] = [:]
        UserDefaults._hostStore = (load: { saved[$0] }, save: { saved[$0] = $1 })
        defer { UserDefaults._hostStore = nil }
        let suite = try #require(UserDefaults(suiteName: "test.\(Int.random(in: 0..<1_000_000))"))
        #expect(suite.integer(forKey: "count") == 0 && suite.string(forKey: "name") == nil && !suite.bool(forKey: "flag"))
        suite.register(defaults: ["count": 7, "name": "default"])
        #expect(suite.integer(forKey: "count") == 7 && suite.string(forKey: "name") == "default")
        suite.set(3, forKey: "count")
        suite.set("ada", forKey: "name")
        suite.set(true, forKey: "flag")
        suite.set(2.5, forKey: "ratio")
        suite.set(["a", "b"], forKey: "tags")
        suite.set(Data([1, 2]), forKey: "blob")
        suite.set(URL(string: "https://example.com/x"), forKey: "site")
        #expect(suite.integer(forKey: "count") == 3 && suite.string(forKey: "count") == "3" && suite.double(forKey: "count") == 3)
        #expect(suite.string(forKey: "name") == "ada" && suite.bool(forKey: "flag") && suite.double(forKey: "ratio") == 2.5)
        #expect(suite.stringArray(forKey: "tags") == ["a", "b"] && suite.data(forKey: "blob") == Data([1, 2]))
        #expect(suite.url(forKey: "site")?.host == "example.com" && suite.object(forKey: "missing") == nil)
        suite.removeObject(forKey: "flag")
        #expect(!suite.bool(forKey: "flag") && suite.dictionaryRepresentation().count == 6)
        // A fresh suite of the same name reads what the host kept.
        let again = try #require(UserDefaults(suiteName: suite._suiteName))
        #expect(again.integer(forKey: "count") == 3 && again.stringArray(forKey: "tags") == ["a", "b"] && again.object(forKey: "flag") == nil)
        #expect(again.data(forKey: "blob") == Data([1, 2]) && again.double(forKey: "ratio") == 2.5)
        #expect(UserDefaults(suiteName: nil) == nil)
    }

    // A change posts didChangeNotification; added suites answer after the suite's own values
    // and before the registered defaults; persistent and volatile domains read and replace.
    @Test func userDefaultsDomainsSuitesAndChangeNotifications() throws {
        let registration = freshRegistrationDomain()
        defer { restoreRegistrationDomain(registration) }
        nonisolated(unsafe) var saved: [String: String] = [:]
        UserDefaults._hostStore = (load: { saved[$0] }, save: { saved[$0] = $1 })
        defer { UserDefaults._hostStore = nil }
        let id = Int.random(in: 0..<1_000_000)
        let app = try #require(UserDefaults(suiteName: "app.\(id)"))
        let group = try #require(UserDefaults(suiteName: "group.\(id)"))
        nonisolated(unsafe) var changes = 0
        let token = NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: app, queue: nil) { _ in changes += 1 }
        defer { NotificationCenter.default.removeObserver(token) }

        group.set("shared", forKey: "theme")
        group.set(9, forKey: "count")
        app.register(defaults: ["count": 1, "theme": "plain", "size": 12])
        app.addSuite(named: group._suiteName)
        #expect(app.string(forKey: "theme") == "shared" && app.integer(forKey: "count") == 9 && app.integer(forKey: "size") == 12)
        app.set(4, forKey: "count")
        #expect(app.integer(forKey: "count") == 4 && changes == 1)
        #expect(app.dictionaryRepresentation()["theme"] as? String == "shared")
        app.removeSuite(named: group._suiteName)
        #expect(app.string(forKey: "theme") == "plain")

        #expect(app.persistentDomain(forName: app._suiteName)?["count"] as? Int == 4)
        #expect(app.persistentDomain(forName: group._suiteName)?["theme"] as? String == "shared")
        app.setPersistentDomain(["mode": "dark"], forName: app._suiteName)
        #expect(app.string(forKey: "mode") == "dark" && app.object(forKey: "count") as? Int == 1 && changes == 2)
        app.removePersistentDomain(forName: app._suiteName)
        #expect(app.persistentDomain(forName: app._suiteName) == nil && app.string(forKey: "mode") == nil && changes == 3)

        #expect(app.volatileDomain(forName: UserDefaults.registrationDomain)["size"] as? Int == 12)
        app.setVolatileDomain(["size": 20], forName: UserDefaults.registrationDomain)
        app.setVolatileDomain(["temp": true], forName: "scratch")
        #expect(app.integer(forKey: "size") == 20 && app.object(forKey: "temp") == nil)
        #expect(app.volatileDomainNames == [UserDefaults.registrationDomain, "scratch"])
        app.removeVolatileDomain(forName: "scratch")
        #expect(app.volatileDomain(forName: "scratch").isEmpty && !app.objectIsForced(forKey: "size"))
    }

    // A formatter's locale, time zone or calendar set to nil goes back to its default, as
    // Foundation's, and formats on (OscarWeather stopped at a nil one).
    @Test func formatterPropertiesSetToNilGoBackToTheirDefaults() {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        formatter.timeZone = TimeZone(identifier: "No/Such_Zone")
        formatter.calendar = nil
        formatter.locale = nil
        #expect(formatter.timeZone != nil && formatter.calendar != nil && formatter.locale != nil)
        #expect(formatter.string(from: Date(timeIntervalSince1970: 86_400 * 365)).hasPrefix("197"))
        let iso = ISO8601DateFormatter()
        iso.timeZone = nil
        #expect(iso.timeZone == .gmt)
        #expect(iso.string(from: Date(timeIntervalSince1970: 0)) == "1970-01-01T00:00:00Z")
        let relative = RelativeDateTimeFormatter()
        relative.locale = nil
        relative.calendar = nil
        #expect(relative.locale != nil && relative.calendar != nil)
    }

    // The page's launch arguments are the argument domain: `-key value` answers ahead of what is
    // stored, every suite sees it, it's never saved, and a write changes only the stored value.
    @Test func launchArgumentsAnswerAheadOfStoredValues() throws {
        nonisolated(unsafe) var saved: [String: String] = [:]
        UserDefaults._hostStore = (load: { saved[$0] }, save: { saved[$0] = $1 })
        defer { UserDefaults._hostStore = nil; UserDefaults._launchArguments = [] }
        let suffix = String(Int.random(in: 0..<1_000_000))
        let suite = try #require(UserDefaults(suiteName: "arguments." + suffix))
        suite.set("stored", forKey: "scene." + suffix)
        UserDefaults._launchArguments = ["-scene." + suffix, "mapRadar", "--flag", "-zoom." + suffix, "6.5", "-on." + suffix, "YES", "-dangling"]
        #expect(suite.string(forKey: "scene." + suffix) == "mapRadar")
        #expect(UserDefaults.standard.string(forKey: "scene." + suffix) == "mapRadar")
        #expect(suite.double(forKey: "zoom." + suffix) == 6.5 && suite.bool(forKey: "on." + suffix))
        #expect(suite.object(forKey: "dangling") == nil && suite.object(forKey: "-flag") == nil)
        #expect(suite.dictionaryRepresentation()["scene." + suffix] as? String == "mapRadar")
        suite.set("written", forKey: "scene." + suffix)
        #expect(suite.string(forKey: "scene." + suffix) == "mapRadar")
        #expect(!(saved["arguments." + suffix] ?? "").contains("mapRadar"))
        UserDefaults._launchArguments = []
        #expect(suite.string(forKey: "scene." + suffix) == "written")
    }

    // Every instance shares the registration domain, as Foundation's do (#1299).
    @Test func userDefaultsShareTheRegistrationDomain() throws {
        let registration = freshRegistrationDomain()
        defer { restoreRegistrationDomain(registration) }
        let suffix = String(Int.random(in: 0..<1_000_000))
        let a = try #require(UserDefaults(suiteName: "registration.a." + suffix))
        let b = try #require(UserDefaults(suiteName: "registration.b." + suffix))
        let key = "registration.shared." + suffix
        a.register(defaults: [key: 17])
        #expect(b.integer(forKey: key) == 17)
        #expect(b.volatileDomain(forName: UserDefaults.registrationDomain)[key] as? Int == 17)
        #expect(b.dictionaryRepresentation()[key] as? Int == 17)
        #expect(UserDefaults.standard.integer(forKey: key) == 17)
        // A suite's own value still wins over the shared fallback.
        b.set(4, forKey: key)
        #expect(b.integer(forKey: key) == 4 && a.integer(forKey: key) == 17)
    }

    // The three tests pass in any order and twice over, and leave the shared domain as they
    // found it (#1353).
    @Test func userDefaultsTestsLeaveTheRegistrationDomainAsTheyFoundIt() throws {
        let key = "registration.untouched." + String(Int.random(in: 0..<1_000_000))
        let registration = freshRegistrationDomain()
        defer { restoreRegistrationDomain(registration) }
        UserDefaults.standard.register(defaults: [key: 5])
        try userDefaultsShareTheRegistrationDomain()
        try userDefaultsRoundTripThroughTheHostStore()
        try userDefaultsDomainsSuitesAndChangeNotifications()
        try userDefaultsRoundTripThroughTheHostStore()
        try userDefaultsShareTheRegistrationDomain()
        let after = UserDefaults.standard.volatileDomain(forName: UserDefaults.registrationDomain)
        #expect(after.count == 1 && after[key] as? Int == 5)
    }

    @Test func listFormatterJoinsAsProse() {
        #expect(ListFormatter.localizedString(byJoining: []) == "" && ListFormatter.localizedString(byJoining: ["Ann"]) == "Ann")
        #expect(ListFormatter.localizedString(byJoining: ["Ann", "Bo"]) == "Ann and Bo")
        #expect(ListFormatter.localizedString(byJoining: ["Ann", "Bo", "Cy"]) == "Ann, Bo, and Cy")
        let formatter = ListFormatter()
        #expect(formatter.string(from: [1, 2, 3]) == "1, 2, and 3" && formatter.string(for: "x") == nil)
    }

    @Test func bundleResourcesAreRelativeToTheAssets() throws {
        let bundle = try #require(Bundle(path: "/anywhere/App_Resources.resources"))
        #expect(bundle.url(forResource: "ding", withExtension: "wav")?.relativeString == "assets/ding.wav")
        #expect(bundle.path(forResource: "ding", ofType: "wav") == "assets/ding.wav")
        #expect(bundle.url(forResource: "a", withExtension: nil, subdirectory: "sounds")?.relativeString == "assets/sounds/a")
        #expect(bundle.url(forResource: nil, withExtension: "wav") == nil)
        #expect(bundle.path(forResource: "a", ofType: "wav", inDirectory: "sounds") == "assets/sounds/a.wav")
        // A name with a space (Mlem's haptic files): the path is as written, the URL encoded, and
        // both find the listed file.
        #expect(bundle.path(forResource: "Gentle Info", ofType: "ahap") == "assets/Gentle Info.ahap")
        #expect(bundle.url(forResource: "Gentle Info", withExtension: "ahap")?.relativeString == "assets/Gentle%20Info.ahap")
        let reader = Bundle._hostReadResource
        Bundle._hostResources = ["Gentle Info.ahap"]
        Bundle._hostReadResource = { $0 == "assets/Gentle Info.ahap" ? [7] : nil }
        #expect(Bundle._resource(at: try #require(bundle.url(forResource: "Gentle Info", withExtension: "ahap"))) == Data([7]))
        #expect(Bundle._resource(at: URL(fileURLWithPath: try #require(bundle.path(forResource: "Gentle Info", ofType: "ahap")))) == Data([7]))
        Bundle._hostResources = nil
        Bundle._hostReadResource = reader
        // R.swift's string tables: no localization is the plain lookup, one names its `.lproj`.
        #expect(bundle.url(forResource: "Localizable", withExtension: "strings", subdirectory: nil, localization: nil)?.relativeString == "assets/Localizable.strings")
        #expect(bundle.url(forResource: "Localizable", withExtension: "strings", subdirectory: nil, localization: "vi")?.relativeString == "assets/vi.lproj/Localizable.strings")
        #expect(bundle.path(forResource: "a", ofType: "wav", inDirectory: "sounds", forLocalization: "en") == "assets/sounds/en.lproj/a.wav")
        #expect(bundle.paths(forResourcesOfType: "cer", inDirectory: nil).isEmpty)
        #expect(Bundle.main.bundlePath == "/" && Bundle(url: URL(fileURLWithPath: "/x")) != nil)
        #expect(bundle.localizedString(forKey: "Hello", value: nil, table: nil) == "Hello")
        #expect(bundle.localizedString(forKey: "Hello", value: "Hallo", table: nil) == "Hallo")
    }

    /// EmojiText reads back the emoji data it stored: a cache keeps what the app stores in it.
    @Test func aCacheKeepsTheResponsesStoredInIt() throws {
        let cache = URLCache(memoryCapacity: 1_000, diskCapacity: 0)
        let url = try #require(URL(string: "https://example.com/emoji.png"))
        let request = URLRequest(url: url)
        #expect(cache.cachedResponse(for: request) == nil)
        let response = URLResponse(url: url, mimeType: "image/png", expectedContentLength: 3, textEncodingName: nil)
        cache.storeCachedResponse(CachedURLResponse(response: response, data: Data([1, 2, 3])), for: request)
        #expect(cache.cachedResponse(for: request)?.data == Data([1, 2, 3]))
        #expect(cache.currentMemoryUsage == 3)
        cache.storeCachedResponse(CachedURLResponse(response: response, data: Data([9]), storagePolicy: .notAllowed), for: request)
        #expect(cache.cachedResponse(for: request)?.data == Data([1, 2, 3]))
        cache.storeCachedResponse(CachedURLResponse(response: response, data: Data(count: 2_000)), for: request)
        #expect(cache.cachedResponse(for: request)?.data == Data([1, 2, 3]))
        cache.removeCachedResponses(since: Date(timeIntervalSinceNow: 60))
        #expect(cache.cachedResponse(for: request) != nil)
        cache.removeCachedResponse(for: request)
        #expect(cache.cachedResponse(for: request) == nil && cache.currentMemoryUsage == 0)
    }

    /// The memory capacity bounds the cache's total, not only each response (#316).
    @Test func aCacheStaysWithinItsMemoryCapacity() throws {
        let cache = URLCache(memoryCapacity: 1_000, diskCapacity: 0)
        for name in ["a", "b", "c"] {
            let url = try #require(URL(string: "https://example.com/\(name).png"))
            let response = URLResponse(url: url, mimeType: "image/png", expectedContentLength: 600, textEncodingName: nil)
            cache.storeCachedResponse(CachedURLResponse(response: response, data: Data(count: 600), storagePolicy: .allowedInMemoryOnly),
                                      for: URLRequest(url: url))
            #expect(cache.currentMemoryUsage <= 1_000)
        }
        let newest = try #require(URL(string: "https://example.com/c.png"))
        #expect(cache.cachedResponse(for: URLRequest(url: newest)) != nil)
        cache.memoryCapacity = 100
        #expect(cache.currentMemoryUsage == 0)
    }

    /// Inject's `Bundle(path:)?.load()` in a debug build: only the app's own code is loaded.
    @Test func onlyTheAppsBundleHasLoadedCode() throws {
        #expect(Bundle.main.isLoaded && Bundle.main.load())
        let other = try #require(Bundle(path: "/Applications/InjectionIII.app/Contents/Resources/iOSInjection.bundle"))
        #expect(!other.isLoaded && !other.load() && !other.unload())
        #expect(throws: NSError.self) { try other.loadAndReturnError() }
    }

    /// RevenueCat's JSON encoding tells a boolean from the integers 0 and 1 by Core Foundation
    /// type, and a string object is equal to and hashes as another with the same characters.
    @Test func coreFoundationTypeIDsTellBooleansFromNumbers() {
        #expect(CFGetTypeID(NSNumber(value: true)) == CFBooleanGetTypeID())
        #expect(CFGetTypeID(NSNumber(value: 1)) == CFNumberGetTypeID() && CFGetTypeID(NSNumber(value: 0.5)) == CFNumberGetTypeID())
        #expect(CFGetTypeID(NSString(string: "a")) == CFStringGetTypeID() && CFGetTypeID(NSError(domain: "d", code: 1)) == CFErrorGetTypeID())
        #expect(CFBooleanGetTypeID() != CFNumberGetTypeID())
        let a = NSString(string: "key"), b: NSString = "key"
        #expect(a == b && a.hashValue == b.hashValue && Set([a, b, NSString(string: "other")]).count == 2)
        #expect(a.description == "key" && NSString().length == 0)
    }

    /// swift-openapi-runtime encodes an `NSNumber` by its Core Foundation type: a boolean is the
    /// shared `kCFBooleanTrue` or `kCFBooleanFalse`, any other number reads its C type.
    @Test func coreFoundationNumbersHaveTheirTypes() {
        #expect(CFNumberGetType(NSNumber(value: 3)) == .sInt64Type && CFNumberGetType(NSNumber(value: 0.5)) == .float64Type)
        #expect(CFNumberGetType(NSNumber(value: false)) == .charType && CFNumberIsFloatType(NSNumber(value: 2.5)))
        #expect(CFNumberType.maxType == .cgFloatType && CFNumberType.sInt64Type.rawValue == 4)
        #expect(CFBooleanGetValue(kCFBooleanTrue) && !CFBooleanGetValue(kCFBooleanFalse))
        #if canImport(ObjectiveC)
        let number: NSNumber = kCFBooleanTrue
        #expect(number === kCFBooleanTrue && (true as NSNumber) === kCFBooleanTrue && (false as NSNumber) === kCFBooleanFalse)
        #expect((kCFBooleanTrue as Any) as? Bool == true && (number as CFNumber).boolValue)
        #endif
    }

    /// `String(_:)` reads a string object's characters, as HTMLString's `NSString` extension
    /// does to make a new one (`NSString(string: String(self).addingUnicodeEntities())`).
    @Test func stringFromStringObject() {
        let text = NSString(string: "Caf\u{E9} & tea")
        #expect(String(text) == "Caf\u{E9} & tea")
        #expect(text._shouted.string == "CAF\u{C9} & TEA")
        let mutable = NSMutableString(string: "a")
        mutable.append("b")
        #expect(String(mutable) == "ab")
    }

    /// SwiftSoup's Apple-platform URL parsing goes through Core Foundation.
    @Test func coreFoundationURLs() throws {
        let url = try #require(CFURLCreateWithString(nil, "https://example.com/a?b=c" as CFString, nil) as URL?)
        #expect(url.absoluteString == "https://example.com/a?b=c")
        let base = URL(string: "https://example.com/dir/")!
        let relative = try #require(CFURLCreateWithString(kCFAllocatorDefault, "page.html", base) as URL?)
        #expect(CFURLGetString(relative) == "page.html")
        #expect(CFURLCopyAbsoluteURL(relative)?.absoluteString == "https://example.com/dir/page.html")
        #expect(CFURLCreateWithString(nil, nil, nil) == nil)
    }

    /// `Bundle.localizations` is what the app's string catalogs and `.lproj` folders hold, as
    /// the build recorded them (scripts/assets.py → the manifest → the host); the development
    /// language is the catalogs' source; the preferred one follows the current locale
    /// (EnvironmentOverrides builds its locale picker from these, decision 0021).
    @Test func bundleLanguagesComeFromTheRecordedCatalogs() {
        let previous = Bundle._hostLocalizations
        defer { Bundle._hostLocalizations = previous }
        Bundle._hostLocalizations = nil
        #expect(Bundle.main.localizations == ["en"] && Bundle.main.developmentLocalization == "en")
        Bundle._hostLocalizations = (languages: ["de", "en", "ja"], source: "en")
        #expect(Bundle.main.localizations == ["de", "en", "ja"] && Bundle.main.developmentLocalization == "en")
        let locale = Locale._hostIdentifier
        defer { Locale._hostIdentifier = locale }
        Locale._hostIdentifier = "ja_JP"
        #expect(Bundle.main.preferredLocalizations == ["ja"])
        Locale._hostIdentifier = "fr_FR"
        #expect(Bundle.main.preferredLocalizations == ["en"])
        Bundle._hostLocalizations = (languages: ["pt-BR", "en"], source: "en")
        Locale._hostIdentifier = "pt_BR"
        #expect(Bundle.main.preferredLocalizations == ["pt-BR"])
        Locale._hostIdentifier = "pt_PT"
        #expect(Bundle.main.preferredLocalizations == ["pt-BR"])
    }

    /// `NSObject` as a delegate base (the Countries app's `RealPushNotificationsHandler`),
    /// percent encoding with the URL sets (its web repository), `TopLevelDecoder` (its
    /// `decode(type:decoder:)` chain).
    @Test func nsObjectPercentEncodingAndTopLevelDecoder() throws {
        final class Handler: NSObject { var hits = 0; override var description: String { "handler" } }
        let a = Handler(), b = Handler()
        #expect(a == a && a != b && a.isEqual(a) && !a.isEqual(b) && Set([a, b]).count == 2 && a.description == "handler")
        // Qualified here only because the wasm test target links the SDK's Foundation as well
        // (XCTest wants it); an app sees WebFoundation's alone (the Countries build checks that).
        #expect("Côte d'Ivoire & co".addingPercentEncoding(withAllowedCharacters: WebFoundation.CharacterSet.urlQueryAllowed) == "C%C3%B4te%20d'Ivoire%20&%20co")
        #expect("a b/c?d=e".addingPercentEncoding(withAllowedCharacters: WebFoundation.CharacterSet.urlPathAllowed) == "a%20b/c%3Fd=e")
        #expect("C%C3%B4te%20d".removingPercentEncoding == "Côte d" && "%ZZ".removingPercentEncoding == nil)
        // Foundation's `range(of:)` is a String.Index range (an app slices with it).
        let search = "?platform=ios&cross=http://x"
        #expect(search.range(of: "cross=").map { String(search[$0.upperBound...]) } == "http://x" && search.range(of: "nope") == nil)
        #expect("Hello hello".range(of: "HELLO", options: [.caseInsensitive, .backwards]).map { String("Hello hello"[$0]) } == "hello")
        #expect("a-b-c".replacingOccurrences(of: "-", with: "+") == "a+b+c")
        struct Country: Decodable, Equatable { let name: String }
        func decodeWith<D: TopLevelDecoder>(_ decoder: D, _ input: D.Input) throws -> Country { try decoder.decode(Country.self, from: input) }
        #expect(try decodeWith(JSONDecoder(), Data("{\"name\":\"Chad\"}".utf8)) == Country(name: "Chad"))
        // `Loadable`'s cancellation error and the key-as-string fallback of NSLocalizedString.
        let cancelled = NSError(domain: NSCocoaErrorDomain, code: NSUserCancelledError, userInfo: [NSLocalizedDescriptionKey: NSLocalizedString("Canceled by user", comment: "")])
        #expect(cancelled.code == 3072 && cancelled.localizedDescription == "Canceled by user")
        #expect(NSLocalizedString("key.only", comment: "") == "key.only" && NSLocalizedString("k", value: "Value", comment: "") == "Value")
    }

    /// The public URLSession over the core with a fake host answering at once (the Node runner
    /// cannot wait for the loop): a 404 is an HTTPURLResponse with its status, headers and
    /// mime type; a refusal is a URLError with its code; a task cancelled before it resumes
    /// answers cancelled; the request's method, headers and body reach the host.
    @Test func urlSessionMapsTheHostsAnswersOntoResponsesAndErrors() throws {
        final class Host: _WebHTTPTask, @unchecked Sendable { func cancel() {} }
        nonisolated(unsafe) var sent: [_WebHTTPRequest] = []
        nonisolated(unsafe) var answers: [Result<_WebHTTPResponse, _WebHTTPFailure>] = [
            .success(_WebHTTPResponse(url: "https://api.example/x", status: 404, headers: ["Content-Type": "application/json; charset=utf-8", "X-Trace": "1"], body: Array("{}".utf8))),
            .failure(.unreachable("TypeError: Failed to fetch")),
        ]
        _WebHTTPHost.send = { request, completion in sent.append(request); completion(answers.removeFirst()); return Host() }
        defer { _WebHTTPHost.send = nil }
        let session = URLSession(configuration: .default)
        var request = URLRequest(url: URL(string: "https://api.example/x")!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data("{}".utf8)
        nonisolated(unsafe) var seen: [(Data?, URLResponse?, Error?)] = []
        let task = session.dataTask(with: request) { seen.append(($0, $1, $2)) }
        #expect(task.state == .suspended && seen.isEmpty)
        task.resume()
        #expect(sent[0].method == "POST" && sent[0].headers["Content-Type"] == "application/json" && sent[0].body == Array("{}".utf8))
        let http = try #require(seen[0].1 as? HTTPURLResponse)
        #expect(http.statusCode == 404 && http.mimeType == "application/json" && http.value(forHTTPHeaderField: "x-trace") == "1" && seen[0].0 == Data("{}".utf8) && seen[0].2 == nil)
        #expect(task.state == .completed && HTTPURLResponse.localizedString(forStatusCode: 404) == "not found")
        session.dataTask(with: URL(string: "https://restcountries.example/v2/all")!) { seen.append(($0, $1, $2)) }.resume()
        let refused = try #require(seen[1].2 as? URLError)
        #expect(refused.code == .cannotConnectToHost && refused.errorCode == -1004 && seen[1].1 == nil && seen[1].0 == nil)
        // Cancelled before it resumed: never sent.
        let idle = session.dataTask(with: request) { seen.append(($0, $1, $2)) }
        idle.cancel()
        #expect(idle.state == .completed && (idle.error as? URLError)?.code == .cancelled && sent.count == 2)
        #expect((session.dataTask(with: URL(string: "nowhere")!) { seen.append(($0, $1, $2)) }).error as? URLError == URLError(.badURL))
    }

    /// `bytes(for:)` answers the response with its body as bytes, which read back as lines,
    /// characters (a combining mark stays with its letter) and scalars (a bad byte is U+FFFD).
    @Test func urlSessionBytesReadAsLinesCharactersAndScalars() async throws {
        final class Host: _WebHTTPTask, @unchecked Sendable { func cancel() {} }
        let body = Array("caf\u{65}\u{301}\nnext\r\nend".utf8)
        let malformed: [UInt8] = [0xC0, 0xAF, 0xED, 0xA0, 0x80, 0x62]
        nonisolated(unsafe) var bodies = [body, [0x61, 0xC3, 0x62], malformed]
        _WebHTTPHost.send = { _, completion in
            completion(.success(_WebHTTPResponse(url: "https://api.example/feed", status: 200, headers: [:], body: bodies.removeFirst())))
            return Host()
        }
        defer { _WebHTTPHost.send = nil }
        let session = URLSession(configuration: .default)
        let (bytes, response) = try await session.bytes(from: URL(string: "https://api.example/feed")!)
        #expect((response as? HTTPURLResponse)?.statusCode == 200)
        var all: [UInt8] = []
        for try await byte in bytes { all.append(byte) }
        #expect(all == body)
        var lines: [String] = []
        for try await line in bytes.lines { lines.append(line) }
        #expect(lines == ["cafe\u{301}", "next", "end"])
        var characters: [Character] = []
        for try await character in bytes.characters { characters.append(character) }
        #expect(characters.count == 13 && characters[3] == "\u{E9}" && characters[4] == "\n")
        let (broken, _) = try await session.bytes(for: URLRequest(url: URL(string: "https://api.example/feed")!))
        var scalars: [Unicode.Scalar] = []
        for try await scalar in broken.unicodeScalars { scalars.append(scalar) }
        #expect(scalars == ["a", "\u{FFFD}", "b"])
        // One U+FFFD per malformed maximal subpart, as Swift's decoder gives: C0 AF is two,
        // ED A0 80 (a surrogate) three.
        let (malformedBytes, _) = try await session.bytes(for: URLRequest(url: URL(string: "https://api.example/feed")!))
        var replaced: [Unicode.Scalar] = []
        for try await scalar in malformedBytes.unicodeScalars { replaced.append(scalar) }
        #expect(replaced == Array(String(decoding: malformed, as: UTF8.self).unicodeScalars))
        #expect(replaced == Array(repeating: "\u{FFFD}", count: 5) + ["b"])
    }

    /// The resolver calls: a page has no resolver, so a lookup finds nothing (RevenueCat's
    /// blocked-host check then carries on), and an address formats as dotted decimal.
    @Test func hostLookupFindsNothingAndAddressesFormat() {
        #expect("api.revenuecat.com".withCString { gethostbyname($0) } == nil)
        var address = in_addr()
        address.s_addr = UInt32(0xC000_0201).bigEndian
        #expect(String(cString: inet_ntoa(address)) == "192.0.2.1")
        address.s_addr = UInt32(0x7F00_0001).bigEndian
        #expect(String(cString: inet_ntoa(address)) == "127.0.0.1")

        // An entry of `h_addr_list` is an optional pointer, which `memcpy` takes as on Darwin.
        var bytes: [CChar] = [10, 0, 0, 7]
        bytes.withUnsafeMutableBufferPointer { buffer in
            var list: [UnsafeMutablePointer<CChar>?] = [buffer.baseAddress, nil]
            list.withUnsafeMutableBufferPointer { entries in
                var entry = hostent()
                entry.h_length = 4
                entry.h_addr_list = entries.baseAddress
                memcpy(&address.s_addr, entry.h_addr_list[0], Int(entry.h_length))
            }
        }
        #expect(String(cString: inet_ntoa(address)) == "10.0.0.7")
    }

    /// A notification's sender can be any value, as Foundation's is: RevenueCat posts a tuple
    /// of a purchase's results. A class sender still filters observers by identity.
    @Test func notificationsCarryAnySender() {
        let center = NotificationCenter()
        let name = Notification.Name("purchaseCompleted")
        nonisolated(unsafe) var received: [(String, Bool)] = []
        let sender = NSObject()
        nonisolated(unsafe) var fromSender = 0
        let everyone = center.addObserver(forName: name, object: nil) { note in
            if let data = note.object as? (product: String, cancelled: Bool) { received.append(data) }
        }
        let filtered = center.addObserver(forName: name, object: sender) { _ in fromSender += 1 }
        center.post(name: name, object: (product: "pro", cancelled: false))
        center.post(name: name, object: sender)
        center.post(name: name, object: NSObject())
        #expect(received.count == 1 && received[0].0 == "pro" && !received[0].1)
        #expect(fromSender == 1)
        #expect(Notification(name: name, object: sender) == Notification(name: name, object: sender))
        #expect(Notification(name: name, object: sender) != Notification(name: name, object: NSObject()))
        center.removeObserver(everyone)
        center.removeObserver(filtered)
    }

    /// A data task made without a completion handler reports to the session's delegate in
    /// Foundation's order, as Kingfisher's and Alamofire's session delegates expect: the
    /// response (where the delegate may cancel), the data, then completion; a failure is
    /// completion with its error. Unimplemented methods answer as Foundation does, and the
    /// session lets its delegate go when invalidated.
    @Test func dataTasksWithoutAHandlerReportToTheDelegate() throws {
        final class Host: _WebHTTPTask, @unchecked Sendable { func cancel() {} }
        final class Delegate: NSObject, URLSessionDataDelegate {
            var events: [String] = []
            var cancelsResponses = false
            func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                            completionHandler: @escaping @Sendable (URLSession.ResponseDisposition) -> Void) {
                events.append("response \((response as? HTTPURLResponse)?.statusCode ?? 0)")
                completionHandler(cancelsResponses ? .cancel : .allow)
            }
            func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
                events.append("data \(String(decoding: data, as: UTF8.self))")
            }
            func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
                events.append("complete \((error as? URLError)?.errorCode ?? 0)")
            }
            func urlSession(_ session: URLSession, didBecomeInvalidWithError error: (any Error)?) { events.append("invalid") }
        }
        final class Sender: URLAuthenticationChallengeSender {
            func use(_ credential: URLCredential, for challenge: URLAuthenticationChallenge) {}
            func continueWithoutCredential(for challenge: URLAuthenticationChallenge) {}
            func cancel(_ challenge: URLAuthenticationChallenge) {}
        }
        nonisolated(unsafe) var answers: [Result<_WebHTTPResponse, _WebHTTPFailure>] = [
            .success(_WebHTTPResponse(url: "https://img.example/a.png", status: 200, headers: ["Content-Type": "image/png"], body: Array("png".utf8))),
            .failure(.unreachable("TypeError: Failed to fetch")),
            .success(_WebHTTPResponse(url: "https://img.example/b.png", status: 404, headers: [:], body: Array("gone".utf8))),
        ]
        _WebHTTPHost.send = { _, completion in completion(answers.removeFirst()); return Host() }
        defer { _WebHTTPHost.send = nil }
        let delegate = Delegate()
        let session = URLSession(configuration: .default, delegate: delegate, delegateQueue: .main)

        let task = session.dataTask(with: URL(string: "https://img.example/a.png")!)
        #expect(delegate.events.isEmpty)
        task.resume()
        #expect(delegate.events == ["response 200", "data png", "complete 0"])
        #expect((task.response as? HTTPURLResponse)?.statusCode == 200 && task.state == .completed)

        delegate.events = []
        session.dataTask(with: URLRequest(url: URL(string: "https://img.example/down.png")!)).resume()
        #expect(delegate.events == ["complete -1004"])

        delegate.events = []
        delegate.cancelsResponses = true
        let cancelled = session.dataTask(with: URL(string: "https://img.example/b.png")!)
        cancelled.resume()
        #expect(delegate.events == ["response 404", "complete -999"])
        #expect((cancelled.error as? URLError)?.code == .cancelled)

        // A challenge the delegate doesn't answer gets Foundation's default handling.
        let space = URLProtectionSpace(host: "img.example", port: 443, protocol: NSURLProtectionSpaceHTTPS, realm: nil,
                                       authenticationMethod: NSURLAuthenticationMethodServerTrust)
        let challenge = URLAuthenticationChallenge(protectionSpace: space, proposedCredential: nil, previousFailureCount: 0,
                                                   failureResponse: nil, error: nil, sender: Sender())
        nonisolated(unsafe) var answered: URLSession.AuthChallengeDisposition?
        delegate.urlSession(session, didReceive: challenge) { disposition, _ in answered = disposition }
        #expect(answered == .performDefaultHandling && space.receivesCredentialSecurely && space.serverTrust == nil)
        let credential = URLCredential(user: "ada", password: "secret", persistence: .forSession)
        #expect(credential.hasPassword && credential.user == "ada" && credential.persistence == .forSession)

        session.finishTasksAndInvalidate()
        #expect(delegate.events.last == "invalid" && session.delegate == nil)
    }

    @Test func filesUnderDocumentsSurviveThroughTheHostStore() throws {
        nonisolated(unsafe) var kept: [String: String] = [:]
        _MemoryFiles._hostStore = (list: { Array(kept.keys) }, load: { kept[$0] }, save: { if let text = $1 { kept[$0] = text } else { kept[$0] = nil } })
        defer { _MemoryFiles._hostStore = nil }
        let manager = FileManager.default
        let documents = try #require(manager.urls(for: .documentDirectory, in: .userDomainMask).first)
        #expect(documents.isFileURL && documents.path == "/Documents" && manager.temporaryDirectory.path == "/tmp")
        struct Note: Codable, Equatable { var title: String; var count: Int; var tags: [String] }
        let notes = [Note(title: "a", count: 1, tags: ["x"]), Note(title: "b", count: 2, tags: [])]
        let file = documents.appendingPathComponent("notes.json")
        #expect(!manager.fileExists(atPath: file.path))
        #expect(throws: (any Error).self) { try Data(contentsOf: file) }
        let encoded = try JSONEncoder().encode(notes)
        try encoded.write(to: file, options: .atomic)
        #expect(manager.fileExists(atPath: file.path) && kept.keys.contains("/Documents/notes.json"))
        #expect(try JSONDecoder().decode([Note].self, from: Data(contentsOf: file)) == notes)
        #expect(try manager.contentsOfDirectory(atPath: "/Documents") == ["notes.json"])
        // A temporary file is not kept; a removed one is gone from the host too.
        try Data([1]).write(to: manager.temporaryDirectory.appendingPathComponent("scratch"))
        #expect(kept.count == 1)
        try manager.removeItem(at: file)
        #expect(!manager.fileExists(atPath: file.path) && kept.isEmpty)
        #expect(throws: (any Error).self) { try manager.removeItem(at: file) }
        // Errors describe themselves as Foundation's do.
        enum Failure: Error { case bad }
        struct Described: LocalizedError { var errorDescription: String? { "Nope." } }
        #expect(Described().localizedDescription == "Nope." && Failure.bad.localizedDescription.hasPrefix("The operation couldn’t be completed."))
        #expect(NSError(domain: "D", code: 3).localizedDescription == "The operation couldn’t be completed. (D error 3.)")
        #expect(NSError(domain: "D", code: 3, userInfo: [NSLocalizedDescriptionKey: "Custom"]).localizedDescription == "Custom")
        // Recovery options from the user info, and recovery through `RecoverableError`
        // (Umbrella's `LocalizedNSError`).
        struct Retry: RecoverableError {
            var recoveryOptions: [String] { ["Retry", "Cancel"] }
            func attemptRecovery(optionIndex: Int) -> Bool { optionIndex == 0 }
        }
        let offered = NSError(domain: "D", code: 4, userInfo: [NSLocalizedRecoveryOptionsErrorKey: ["Retry", "Cancel"], NSRecoveryAttempterErrorKey: Retry()])
        #expect(offered.localizedRecoveryOptions == ["Retry", "Cancel"] && NSError(domain: "D", code: 3).localizedRecoveryOptions == nil)
        #expect(NSError.attemptRecovery(fromError: offered, optionIndex: 0) && !NSError.attemptRecovery(fromError: offered, optionIndex: 1))
        #expect(NSError.attemptRecovery(fromError: Retry(), optionIndex: 0) && !NSError.attemptRecovery(fromError: Failure.bad, optionIndex: 0))
        var handled: Bool?
        Retry().attemptRecovery(optionIndex: 0) { handled = $0 }
        #expect(handled == true)
    }

    // The Node test runner cannot wait on the event loop ("async io not supported"), so the
    // queued forms are covered by Examples/Shadows' probe; the in-place forms here.
    @Test func dispatchQueuesRunInPlace() {
        final class Log: @unchecked Sendable { var order: [String] = [] }
        let log = Log()
        DispatchQueue.main.sync { log.order.append("sync") }
        let value = DispatchQueue.global(qos: .background).sync { 7 }
        let item = DispatchWorkItem { log.order.append("cancelled") }
        item.cancel()
        DispatchQueue.main.sync(execute: item)
        DispatchQueue(label: "work").sync(execute: DispatchWorkItem { log.order.append("item") })
        #expect(log.order == ["sync", "item"] && value == 7 && item.isCancelled)
        let now = DispatchTime.now()
        #expect(now < now + 1 && now < now + .milliseconds(5) && (now + .seconds(2))._delay > 1.9)
        #expect((DispatchWallTime.now() + 1)._delay > 0.9 && DispatchTimeInterval.milliseconds(1500)._seconds == 1.5)
    }

    // Dime: a range of dates as text, a detector's date, Darwin's nanosecond clock.
    @Test func dateRangesDetectedDatesAndNanosecondClocks() throws {
        let gmt = TimeZone.gmt
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = gmt
        let end = Date(timeIntervalSince1970: 1_775_000_000)   // 2026-03-31 23:33:20Z
        let start = end.addingTimeInterval(-59 * 86400)          // 2026-01-31
        var style = Date.IntervalFormatStyle(calendar: calendar, timeZone: gmt).day().month(.abbreviated).year()
        style.locale = Locale(identifier: "en_US")
        #expect((start..<end).formatted(style) == "Jan 31\u{2009}–\u{2009}Mar 31, 2026")
        #expect((end..<end).formatted(style) == "Mar 31, 2026")
        let formatter = DateIntervalFormatter()
        formatter.calendar = calendar
        formatter.timeZone = gmt
        formatter.dateTemplate = "MMMMyyyy"
        #expect(formatter.string(from: start, to: end) == "January\u{2009}–\u{2009}March 2026")
        #expect(formatter.string(from: DateInterval(start: start, end: end)) == "January\u{2009}–\u{2009}March 2026")
        // Two ends in one month: the month once (Foundation's "Jan 3 – 9, 2026").
        let third = Date(timeIntervalSince1970: 1_767_441_600)   // 2026-01-03 12:00Z
        let ninth = third.addingTimeInterval(6 * 86400)
        #expect((third..<ninth).formatted(style) == "Jan 3\u{2009}–\u{2009}9, 2026")
        var dayAndMonth = Date.IntervalFormatStyle(calendar: calendar, timeZone: gmt).day().month(.wide)
        dayAndMonth.locale = Locale(identifier: "en_US")
        #expect((third..<ninth).formatted(dayAndMonth) == "January 3\u{2009}–\u{2009}9")
        // The last day of the month collapses too; another month keeps both.
        #expect((third..<start).formatted(style) == "Jan 3\u{2009}–\u{2009}31, 2026")
        #expect((start..<end).formatted(dayAndMonth) == "January 31\u{2009}–\u{2009}March 31")
        // Two times on one day in one half of it: the AM or PM once.
        var times = Date.IntervalFormatStyle(calendar: calendar, timeZone: gmt).hour().minute()
        times.locale = Locale(identifier: "en_US")
        let tenAM = third.addingTimeInterval(-2 * 3600)              // 10:00
        #expect((tenAM..<third.addingTimeInterval(-1800)).formatted(times) == "10:00\u{2009}–\u{2009}11:30\u{202F}AM")
        #expect((tenAM..<third.addingTimeInterval(3600)).formatted(times) == "10:00\u{202F}AM\u{2009}–\u{2009}1:00\u{202F}PM")
        // A month both ends share is written once, and on one day the date before the two times.
        let week = Date(timeIntervalSince1970: 1_767_398_400)   // 2026-01-03
        #expect((week..<week.addingTimeInterval(6 * 86400)).formatted(style) == "Jan 3\u{2009}–\u{2009}9, 2026")
        formatter.dateTemplate = "MMMMd"
        #expect(formatter.string(from: week, to: week.addingTimeInterval(6 * 86400)) == "January 3\u{2009}–\u{2009}9")
        formatter.dateTemplate = nil
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        let ten = week.addingTimeInterval(10 * 3600)
        #expect(formatter.string(from: ten, to: ten.addingTimeInterval(3600)) == "Jan 3, 2026, 10:00\u{2009}–\u{2009}11:00\u{202F}AM")
        #expect(formatter.string(from: ten, to: ten.addingTimeInterval(3 * 3600)) == "Jan 3, 2026, 10:00\u{202F}AM\u{2009}–\u{2009}1:00\u{202F}PM")
        // Ends on different days with times are each written whole, as the single date is
        // (Foundation's text on macOS, FoundationFormatTests' AppleDateRangeTests).
        #expect(formatter.string(from: ten, to: ten.addingTimeInterval(86_400 + 3600)) == "Jan 3, 2026 at 10:00\u{202F}AM\u{2009}–\u{2009}Jan 4, 2026 at 11:00\u{202F}AM")
        #expect(formatter.string(from: ten, to: ten.addingTimeInterval(400 * 86_400)) == "Jan 3, 2026 at 10:00\u{202F}AM\u{2009}–\u{2009}Feb 7, 2027 at 10:00\u{202F}AM")
        formatter.dateStyle = .short
        #expect(formatter.string(from: ten, to: ten.addingTimeInterval(40 * 86_400)) == "1/3/26, 10:00\u{202F}AM\u{2009}–\u{2009}2/12/26, 10:00\u{202F}AM")
        var dated = Date.IntervalFormatStyle(calendar: calendar, timeZone: gmt).day().month(.abbreviated).year().hour().minute()
        dated.locale = Locale(identifier: "en_US")
        #expect((ten..<ten.addingTimeInterval(86_400 + 5 * 3600)).formatted(dated) == "Jan 3, 2026 at 10:00\u{202F}AM\u{2009}–\u{2009}Jan 4, 2026 at 3:00\u{202F}PM")
        formatter.dateStyle = .none
        #expect(formatter.string(from: ten, to: ten.addingTimeInterval(1800)) == "10:00\u{2009}–\u{2009}10:30\u{202F}AM")
        let detector = try NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
        let match = try #require(detector.firstMatch(in: "see https://example.com", range: NSRange(location: 0, length: 23)))
        #expect(match.date == nil && match.duration == 0)
        let first = clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)
        #expect(first > 0 && clock_gettime_nsec_np(CLOCK_UPTIME_RAW) >= first)
        // Every app's bundle has Xcode's standard keys, so force-unwrapping them holds (GoCycling's
        // version, Harbour's identifier); a build's recorded Info.plist wins over them.
        #expect(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String == "1.0")
        #expect(Bundle.main.bundleIdentifier != nil)
        Bundle._info = ["CFBundleShortVersionString": "1.8.1", "CFBundleIdentifier": "ca.example.cycling", "UIAppFonts": ["A.ttf"]]
        #expect(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String == "1.8.1")
        #expect(Bundle.main.bundleIdentifier == "ca.example.cycling" && Bundle.main.infoDictionary?["CFBundleVersion"] as? String == "1")
        Bundle._info = nil
        // A page can't read CPU time, so the CPU clocks read the elapsed time (Dime's log filter).
        let cpu = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
        #expect(cpu >= first && clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID) >= cpu)
        var time = timespec()
        #expect(clock_gettime(CLOCK_THREAD_CPUTIME_ID, &time) == 0)
        #expect(UInt64(time.tv_sec) * 1_000_000_000 + UInt64(time.tv_nsec) >= cpu && time.tv_nsec < 1_000_000_000)
    }

    // Data's older byte initialiser (deprecated in Swift 5, as Foundation's: this deprecated
    // context keeps the warning, an error here, away), its one buffer, its mirror and the
    // Objective-C era option names.
    @available(*, deprecated)
    @Test func dataTakesItsOlderFormsAndShowsItsBytes() {
        let data = Data(bytes: [0x89, 0x50, 0x4E])
        let empty = Data(bytes: [UInt8]())
        let prefix = Data(bytes: data.prefix(2))
        #expect(data == Data([0x89, 0x50, 0x4E]))
        #expect(empty.isEmpty)
        #expect(prefix == Data([0x89, 0x50]))
        let sum = data.withContiguousStorageIfAvailable { buffer in buffer.reduce(0) { $0 + Int($1) } }
        #expect(sum == 0x89 + 0x50 + 0x4E)
        let mirror = Mirror(reflecting: data)
        let labels = mirror.children.map { $0.label ?? "" }
        #expect(labels == ["count", "pointer", "bytes"] && mirror.displayStyle == .struct)
        let children = Array(mirror.children)   // Mirror.Children has no last
        let firstCount: Int? = children.first?.value as? Int
        let lastBytes: [UInt8]? = children.last?.value as? [UInt8]
        #expect(firstCount == 3)
        #expect(lastBytes == [0x89, 0x50, 0x4E])
        let large = Mirror(reflecting: Data(count: 64)).children.map { $0.label ?? "" }
        #expect(large == ["count", "pointer"])
        #expect(Data.ReadingOptions.mappedRead == .mappedIfSafe && Data.ReadingOptions.dataReadingMapped == .mappedIfSafe)
        #expect(Data.ReadingOptions.uncachedRead == .uncached && Data.WritingOptions.atomicWrite == .atomic)
    }

    /// Zones by Foundation's abbreviations, their names in a language and in either time
    /// whatever the date, their coding as Foundation's keyed form, and how they print.
    @Test func zonesByAbbreviationNamedAndCoded() throws {
        let savedNames = TimeZone._hostLocalizedName
        defer { TimeZone._hostLocalizedName = savedNames }
        TimeZone._hostLocalizedName = { identifier, time, style, locale in
            guard identifier == "Europe/Berlin", locale == "de-DE" else { return nil }
            let summer = TimeZone._hostOffset?(identifier, time) == 7200
            return style == "long" ? (summer ? "Mitteleuropäische Sommerzeit" : "Mitteleuropäische Normalzeit") : (summer ? "MESZ" : "MEZ")
        }
        try withBerlin {
            #expect(TimeZone.abbreviationDictionary["PST"] == "America/Los_Angeles" && TimeZone.abbreviationDictionary["CET"] == "Europe/Paris")
            #expect(TimeZone(abbreviation: "UTC")?.identifier == "GMT" && TimeZone(abbreviation: "GMT+0:00")?.secondsFromGMT() == 0)
            #expect(TimeZone(abbreviation: "UTC+2")?.secondsFromGMT() == 7200 && TimeZone(abbreviation: "GMT-0530")?.secondsFromGMT() == -19_800)
            #expect(TimeZone(abbreviation: "Europe/Berlin") == nil && TimeZone(abbreviation: "XYZ") == nil)
            // The app's own table replaces Foundation's.
            let table = TimeZone.abbreviationDictionary
            TimeZone.abbreviationDictionary = ["MEZ": "Europe/Berlin"]
            #expect(TimeZone(abbreviation: "MEZ")?.identifier == "Europe/Berlin" && TimeZone(abbreviation: "PST") == nil)
            TimeZone.abbreviationDictionary = table
            #expect(TimeZone.abbreviationDictionary == table && !TimeZone.timeZoneDataVersion.isEmpty)

            let berlin = try #require(TimeZone(identifier: "Europe/Berlin"))
            #expect(berlin.localizedName(for: .standard, locale: nil) == "Central European Standard Time")
            #expect(berlin.localizedName(for: .daylightSaving, locale: nil) == "Central European Summer Time")
            #expect(berlin.localizedName(for: .shortStandard, locale: nil) == "GMT+1" && berlin.localizedName(for: .shortDaylightSaving, locale: nil) == "GMT+2")
            #expect(berlin.localizedName(for: .generic, locale: nil) == "Central European Time")
            let german = Locale(identifier: "de_DE")
            #expect(berlin.localizedName(for: .daylightSaving, locale: german) == "Mitteleuropäische Sommerzeit")
            #expect(berlin.localizedName(for: .standard, locale: german) == "Mitteleuropäische Normalzeit" && berlin.localizedName(for: .shortStandard, locale: german) == "MEZ")
            // A language the host has no names in reads in English.
            #expect(berlin.localizedName(for: .daylightSaving, locale: Locale(identifier: "fr_FR")) == "Central European Summer Time")
            #expect(TimeZone.NameStyle.standard.rawValue == 0 && TimeZone.NameStyle(rawValue: 5) == .shortGeneric)

            let encoded = try JSONEncoder().encode(TimeZone.gmt)
            #expect(String(decoding: encoded, as: UTF8.self) == #"{"identifier":"GMT"}"#)
            let decoded = try JSONDecoder().decode(TimeZone.self, from: Data(#"{"identifier":"Europe/Berlin"}"#.utf8))
            #expect(decoded == berlin)
            #expect(throws: (any Error).self) { try JSONDecoder().decode(TimeZone.self, from: Data(#"{"identifier":"Mars/Olympus"}"#.utf8)) }
            // What this Foundation wrote before, a bare identifier, still reads.
            let legacy = try JSONDecoder().decode([TimeZone].self, from: Data(#"["Europe/Berlin"]"#.utf8))
            #expect(legacy == [berlin])

            #expect(berlin.debugDescription == "Europe/Berlin (current)" && TimeZone.gmt.debugDescription == "GMT (fixed)")
            let labels = Mirror(reflecting: berlin).children.map { $0.label ?? "" }
            #expect(labels == ["identifier", "kind", "abbreviation", "secondsFromGMT", "isDaylightSavingTime"])
        }
    }

    /// The tz release behind the zones: the host's when it reports one; a browser's `Intl` has no
    /// way to say, and the bundle carries no zone data of its own, so otherwise the release
    /// current browsers carry, "2025b".
    @Test func timeZoneDataVersionIsTheHostsOrTheFallback() {
        let saved = TimeZone._hostDataVersion
        defer { TimeZone._hostDataVersion = saved }
        TimeZone._hostDataVersion = nil
        #expect(TimeZone.timeZoneDataVersion == "2025b")
        TimeZone._hostDataVersion = "2024a"
        #expect(TimeZone.timeZoneDataVersion == "2024a")
    }

    /// The string object's format members and the one every string type has, filled as
    /// `String(format:)` fills a format.
    @Test func stringObjectsAndSubstringsFormat() {
        let german = Locale(identifier: "de_DE")
        #expect(NSString(format: "%d-%@", locale: nil, 7, "x").string == "7-x")
        #expect(NSString(format: "%.2f", arguments: [1.5]).string == "1.50")
        #expect(NSString(format: "%.1f", locale: german, arguments: [1.5]).string == String(format: "%.1f", locale: german, arguments: [1.5]))
        #expect(NSString(string: "x").appendingFormat("%03d", 7).string == "x007")
        let mutable = NSMutableString(string: "a")
        mutable.appendFormat("%d%@", 1, "b")
        #expect(mutable.string == "a1b")
        let localized: NSMutableString = NSMutableString.localizedStringWithFormat("%d items", 5)
        #expect(localized.string == "5 items")
        let value = "key=value".split(separator: "=")[1]
        #expect(value.appendingFormat("=%d", 2) == "value=2" && "n".appendingFormat(Substring(": %@"), "ok") == "n: ok")
    }

    /// A number's objCType is the width it was made with; Core Foundation still tells a boolean
    /// from an `Int8`, whose code is "c" too, by what it holds.
    @Test func numbersKnowTheirWidthAndBooleans() {
        let small = NSNumber(value: Int8(1))
        #expect(String(cString: small.objCType) == "c" && CFGetTypeID(small) == CFNumberGetTypeID() && CFGetTypeID(NSNumber(value: true)) == CFBooleanGetTypeID())
        #expect(CFNumberGetType(small) == .sInt8Type && CFNumberGetType(NSNumber(value: Int16(2))) == .sInt16Type && CFNumberGetType(NSNumber(value: Int32(2))) == .sInt32Type)
        #expect(CFNumberGetType(NSNumber(value: Float(0.5))) == .float32Type && CFNumberIsFloatType(NSNumber(value: Float(0.5))))
        #expect(CFNumberGetType(NSNumber(value: true)) == .charType && small.int8Value == 1 && NSNumber(value: Float(0.5)).doubleValue == 0.5)
        // Values and comparisons stay as they were.
        #expect(NSNumber(value: UInt8(200)) == NSNumber(value: 200) && NSNumber(value: Int16(-3)).int64Value == -3)
    }
}

/// The GMT instants of a year's last-Sunday-of-March and last-Sunday-of-October 01:00, as a
/// browser would answer for Europe/Berlin (plain arithmetic: a `Calendar` here would ask the
/// host for the current zone and recurse).
private enum _CalendarMathProbe {
    static func days(_ year: Int, _ month: Int, _ day: Int) -> Int {
        let y = month <= 2 ? year - 1 : year
        let era = (y >= 0 ? y : y - 399) / 400
        let yoe = y - era * 400
        let doy = (153 * ((month + 9) % 12) + 2) / 5 + day - 1
        return era * 146097 + yoe * 365 + yoe / 4 - yoe / 100 + doy - 719468
    }
    static func transitions(_ year: Int) -> (Double, Double) {
        func lastSunday(month: Int, length: Int) -> Double {
            var day = length
            while (days(year, month, day) + 4) % 7 != 0 { day -= 1 }   // 1970-01-01 was a Thursday
            return Double(days(year, month, day) * 86400 + 3600)
        }
        return (lastSunday(month: 3, length: 31), lastSunday(month: 10, length: 31))
    }
}

private extension NSString {
    var _shouted: NSString { NSString(string: String(self).uppercased()) }
}

/// A relative date with its own "now", relative dates in chosen units, and where an item stands
/// to a directory.
@Suite struct WasmFoundationAnchorsTests {
    private static let date = Date(timeIntervalSince1970: 1_775_000_000)
    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }

    @Test func anAnchoredDateIsToldRelativeToTheInput() {
        let date = Self.date
        #expect(Date.AnchoredRelativeFormatStyle(anchor: date.addingTimeInterval(2 * 86400), calendar: Self.calendar).format(date) == "in 2 days")
        #expect(Date.AnchoredRelativeFormatStyle(anchor: date.addingTimeInterval(-3600), calendar: Self.calendar).format(date) == "1 hour ago")
        #expect(Date.AnchoredRelativeFormatStyle(anchor: date.addingTimeInterval(-86400), presentation: .named, calendar: Self.calendar).format(date) == "yesterday")
        let weeks = Date.AnchoredRelativeFormatStyle(anchor: date.addingTimeInterval(15 * 86400), calendar: Self.calendar, allowedFields: [.day])
        #expect(weeks.format(date) == "in 15 days")
    }

    @Test func allowedFieldsChooseTheUnits() {
        var days = Date.RelativeFormatStyle(allowedFields: [.day], calendar: Self.calendar)
        days._reference = Self.date
        #expect(days.format(Self.date.addingTimeInterval(15 * 86400)) == "in 15 days")
        var hours = Date.RelativeFormatStyle(allowedFields: [.hour, .minute], calendar: Self.calendar)
        hours._reference = Self.date
        #expect(hours.format(Self.date.addingTimeInterval(-2 * 86400)) == "48 hours ago")
        var all = Date.RelativeFormatStyle(calendar: Self.calendar)
        all._reference = Self.date
        #expect(all.format(Self.date.addingTimeInterval(15 * 86400)) == "in 2 weeks")
    }

    @Test func anItemStandsToADirectory() throws {
        let fm = FileManager.default
        var relationship = FileManager.URLRelationship.other
        let root = URL(fileURLWithPath: "/tmp/relationship-\(UUID().uuidString)", isDirectory: true)
        let documents = root.appendingPathComponent("Documents", isDirectory: true)
        try fm.createDirectory(at: documents.appendingPathComponent("a"), withIntermediateDirectories: true)
        try fm.createDirectory(at: root.appendingPathComponent("Library"), withIntermediateDirectories: true)
        try fm.createDirectory(at: root.appendingPathComponent("DocumentsOld"), withIntermediateDirectories: true)
        let file = documents.appendingPathComponent("a/b.txt")
        try Data([1]).write(to: file)
        try fm.getRelationship(&relationship, ofDirectoryAt: documents, toItemAt: file)
        #expect(relationship == .contains)
        try fm.getRelationship(&relationship, ofDirectoryAt: documents, toItemAt: URL(fileURLWithPath: documents.path + "/"))
        #expect(relationship == .same)
        try fm.getRelationship(&relationship, ofDirectoryAt: documents, toItemAt: URL(fileURLWithPath: documents.path + "/../Library"))
        #expect(relationship == .other)
        try fm.getRelationship(&relationship, ofDirectoryAt: documents, toItemAt: root.appendingPathComponent("DocumentsOld"))
        #expect(relationship == .other)
        // A file asked about as the directory is not a directory to compare with (#1450).
        try fm.getRelationship(&relationship, ofDirectoryAt: file, toItemAt: file)
        #expect(relationship == .other)
        // A missing item or directory throws, as Foundation's does.
        #expect(throws: (any Error).self) { try fm.getRelationship(&relationship, ofDirectoryAt: documents, toItemAt: documents.appendingPathComponent("missing.txt")) }
        #expect(throws: (any Error).self) {
            try fm.getRelationship(&relationship, ofDirectoryAt: root.appendingPathComponent("missing"), toItemAt: root.appendingPathComponent("missing/child"))
        }
    }
}

/// Names written in each length and read back.
@Suite struct WasmPersonNameTests {
    private static let name = PersonNameComponents(namePrefix: "Dr.", givenName: "Jane", middleName: "Q.", familyName: "Appleseed",
                                                   nameSuffix: "Jr.", nickname: "Janie")

    @Test func namesInEachLength() {
        #expect(Self.name.formatted(.name(style: .medium)) == "Jane Appleseed")
        #expect(Self.name.formatted(.name(style: .long)) == "Dr. Jane Q. Appleseed Jr.")
        #expect(Self.name.formatted(.name(style: .short)) == "Janie")
        #expect(Self.name.formatted(.name(style: .abbreviated)) == "JA")
        #expect(PersonNameComponentsFormatter.localizedString(from: Self.name, style: .default) == "Jane Appleseed")
        let formatter = PersonNameComponentsFormatter()
        formatter.style = .long
        #expect(formatter.string(from: Self.name) == "Dr. Jane Q. Appleseed Jr.")
        #expect(formatter.string(for: "not a name") == nil)
    }

    @Test func namesReadBack() {
        let formatter = PersonNameComponentsFormatter()
        let full = formatter.personNameComponents(from: "Dr. Jane Q. Appleseed Jr.")
        #expect(full == Self.name.withoutNickname)
        let reversed = formatter.personNameComponents(from: "Appleseed, Jane")
        #expect(reversed?.givenName == "Jane" && reversed?.familyName == "Appleseed")
        let single = formatter.personNameComponents(from: "Cher")
        #expect(single?.givenName == "Cher" && single?.familyName == nil)
        #expect(formatter.personNameComponents(from: "  ") == nil)
    }
}

private extension PersonNameComponents {
    var withoutNickname: PersonNameComponents {
        var copy = self
        copy.nickname = nil
        return copy
    }
}

/// A package target's resources (`Bundle.module`): the build lists the files it copied beside
/// the assets, and `Bundle` reads a listed one when asked, once; an unlisted one costs no read.
@Suite(.serialized) struct WasmBundleResourceTests {
    final class Reads: @unchecked Sendable { var paths: [String] = [] }

    @Test func listedResourcesAreReadAndTablesLookedUp() throws {
        let files: [String: String] = [
            "assets/res-config.json": #"{"name": "Probe", "version": 2}"#,
            "assets/en.lproj/ResTable.strings": "/* note */\n\"hello\" = \"Hi \\U00E9t\u{00E9}\";\n// line\n\"bare\";\nkey = value;\n",
            "assets/Certificates/one.cer": "x",
        ]
        let reads = Reads()
        Bundle._hostResources = Set(files.keys.map { String($0.dropFirst("assets/".count)) })
        Bundle._hostReadResource = { path in reads.paths.append(path); return files[path].map { Array($0.utf8) } }
        Bundle._hostLocalizations = (languages: ["en"], source: "en")
        defer { Bundle._hostResources = nil; Bundle._hostReadResource = nil; Bundle._hostLocalizations = nil }

        let url = try #require(Bundle.main.url(forResource: "res-config", withExtension: "json"))
        #expect(String(decoding: try Data(contentsOf: url), as: UTF8.self).contains("Probe"))
        // The same file through a bundle's own path, as `Bundle.module.resourceURL` builds it.
        let module = try #require(Bundle(path: "/Probe_Probe.resources"))
        #expect(try Data(contentsOf: module.bundleURL.appendingPathComponent("res-config.json")).count == 31)
        #expect(reads.paths == ["assets/res-config.json"])
        #expect(FileManager.default.fileExists(atPath: "/Probe_Probe.resources/res-config.json"))
        #expect(throws: (any Error).self) { try Data(contentsOf: URL(string: "assets/missing.json")!) }
        #expect(reads.paths.count == 1)

        #expect(module.localizedString(forKey: "hello", value: nil, table: "ResTable") == "Hi \u{00E9}t\u{00E9}")
        #expect(module.localizedString(forKey: "bare", value: nil, table: "ResTable") == "bare")
        #expect(module.localizedString(forKey: "key", value: nil, table: "ResTable") == "value")
        #expect(module.localizedString(forKey: "absent", value: "Fallback", table: "ResTable") == "Fallback")
        #expect(NSLocalizedString("absent", tableName: "Nowhere", bundle: module, comment: "") == "absent")

        #expect(module.urls(forResourcesWithExtension: "cer", subdirectory: "Certificates")?.map(\.relativeString) == ["assets/Certificates/one.cer"])
        #expect(module.urls(forResourcesWithExtension: "cer", subdirectory: nil)?.isEmpty == true)
        #expect(module.paths(forResourcesOfType: "json", inDirectory: nil) == ["assets/res-config.json"])
    }

    /// Two targets' resources of the same name: the build copies each into its bundle's own
    /// folder as well (`<Package>_<Target>.resources/`), and each target's `Bundle.module`
    /// (SwiftPM's `.resources` or Swift Build's `.bundle` name) reads its own copy, by URL, path,
    /// listing, file URL and string table; the main bundle and unshared names read the file
    /// beside the assets (Jan 2, 2027).
    @Test func eachTargetReadsItsOwnCopyOfASharedName() throws {
        let files: [String: String] = [
            "assets/config.json": "main",
            "assets/P_A.resources/config.json": "A",
            "assets/P_B.resources/config.json": "B",
            "assets/only.txt": "only",
            "assets/en.lproj/Shared.strings": "\"k\" = \"flat\";",
            "assets/P_A.resources/en.lproj/Shared.strings": "\"k\" = \"from A\";",
        ]
        Bundle._hostResources = Set(files.keys.map { String($0.dropFirst("assets/".count)) })
        Bundle._hostReadResource = { files[$0].map { Array($0.utf8) } }
        Bundle._hostLocalizations = (languages: ["en"], source: "en")
        defer { Bundle._hostResources = nil; Bundle._hostReadResource = nil; Bundle._hostLocalizations = nil }

        let a = try #require(Bundle(path: "/P_A.resources"))
        let b = try #require(Bundle(path: "/P_B.bundle"))
        #expect(a.url(forResource: "config", withExtension: "json")?.relativeString == "assets/P_A.resources/config.json")
        #expect(b.url(forResource: "config", withExtension: "json")?.relativeString == "assets/P_B.resources/config.json")
        #expect(Bundle.main.url(forResource: "config", withExtension: "json")?.relativeString == "assets/config.json")
        #expect(a.path(forResource: "config", ofType: "json") == "assets/P_A.resources/config.json")
        let aURL = try #require(a.url(forResource: "config", withExtension: "json"))
        let bURL = try #require(b.url(forResource: "config", withExtension: "json"))
        let mainURL = try #require(Bundle.main.url(forResource: "config", withExtension: "json"))
        #expect(String(decoding: try Data(contentsOf: aURL), as: UTF8.self) == "A")
        #expect(String(decoding: try Data(contentsOf: bURL), as: UTF8.self) == "B")
        #expect(String(decoding: try Data(contentsOf: mainURL), as: UTF8.self) == "main")
        // `Bundle.module.resourceURL` appending the name, as a file URL.
        #expect(String(decoding: try Data(contentsOf: a.bundleURL.appendingPathComponent("config.json")), as: UTF8.self) == "A")
        #expect(String(decoding: try Data(contentsOf: b.bundleURL.appendingPathComponent("config.json")), as: UTF8.self) == "B")
        // A name only one target has is beside the assets, for every bundle.
        #expect(a.url(forResource: "only", withExtension: "txt")?.relativeString == "assets/only.txt")
        #expect(a.paths(forResourcesOfType: "json", inDirectory: nil) == ["assets/P_A.resources/config.json"])
        #expect(Bundle.main.paths(forResourcesOfType: "json", inDirectory: nil) == ["assets/config.json"])
        #expect(a.localizedString(forKey: "k", value: nil, table: "Shared") == "from A")
        #expect(b.localizedString(forKey: "k", value: nil, table: "Shared") == "flat")
        #expect(Bundle.main.localizedString(forKey: "k", value: nil, table: "Shared") == "flat")
    }

    @Test func stringsFilesInTheirEncodings() {
        let text = "\"a\" = \"\\n\";"
        #expect(_StringsFile.parse(Array(text.utf8)) == ["a": "\n"])
        var utf16: [UInt8] = [0xFF, 0xFE]
        for unit in text.utf16 { utf16 += [UInt8(unit & 0xFF), UInt8(unit >> 8)] }
        #expect(_StringsFile.parse(utf16) == ["a": "\n"])
        let plist = #"<?xml version="1.0"?><plist version="1.0"><dict><key>k</key><string>v</string></dict></plist>"#
        #expect(_StringsFile.parse(Array(plist.utf8)) == ["k": "v"])
        #expect(_StringsFile.parse(Array("\"a\" = ".utf8)) == nil)
    }
}

#endif
