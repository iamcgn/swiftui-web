// The Foundation members IceCubes' packages (SwiftSoup, swift-markdown, keychain-swift) reach
// for on wasm: string comparison and normalization, `Data`'s settable count, JSON5, and, on
// wasm, `NSMutableData` bridged to `Data`, the locale's code lists and `NSCopying`. The shared
// cases run against Foundation on macOS and Linux too.
import Testing
import WebFoundation
import WebFoundationFormats

/// What a deallocator saw (a class, so a sendable closure can record it).
private final class ReleasedCount: @unchecked Sendable {
    var value = 0
}

@Suite struct FoundationGapsTests {
    @Test func comparisons() {
        #expect("abc".caseInsensitiveCompare("ABD") == .orderedAscending)
        #expect("Hello".caseInsensitiveCompare("hELLO") == .orderedSame)
        #expect("B".compare("a") == .orderedAscending)
        #expect("x9".compare("x10", options: .numeric) == .orderedAscending)
        #expect("x9".compare("x10") == .orderedDescending)
        #expect("café".compare("cafe", options: .diacriticInsensitive) == .orderedSame)
        #expect("e\u{301}".compare("é") == .orderedSame)
        #expect("e\u{301}".compare("é", options: .literal) != .orderedSame)
    }

    /// Searching while ignoring accents (a recipe app finding "creme" in "Crème brûlée"), and
    /// halfwidth katakana as fullwidth.
    @Test func diacriticAndWidthInsensitiveSearch() {
        let dessert = "Crème brûlée"
        let creme = dessert.range(of: "creme", options: [.caseInsensitive, .diacriticInsensitive])
        #expect(creme.map { String(dessert[$0]) } == "Crème")
        #expect(dessert.range(of: "brulee", options: .diacriticInsensitive).map { String(dessert[$0]) } == "brûlée")
        #expect(dessert.range(of: "creme", options: .diacriticInsensitive) == nil)
        #expect(dessert.range(of: "brulee") == nil)
        let backwards = "résumé or resume".range(of: "resume", options: [.diacriticInsensitive, .backwards])
        #expect(backwards.map { "résumé or resume".distance(from: "résumé or resume".startIndex, to: $0.lowerBound) } == 10)
        #expect("ｶﾀｶﾅ".range(of: "カタ", options: .widthInsensitive) != nil)
    }

    @Test func normalizationAndReplacing() {
        #expect("e\u{301}".precomposedStringWithCanonicalMapping.unicodeScalars.count == 1)
        #expect("é".decomposedStringWithCanonicalMapping.unicodeScalars.count == 2)
        let text = "hello world"
        let range = text.range(of: "world")!
        #expect(text.replacingCharacters(in: range, with: "there") == "hello there")
        #expect("a,b;;c".components(separatedBy: CharacterSet(charactersIn: ",;")) == ["a", "b", "", "c"])
    }

    @Test func settableDataCount() {
        var data = Data([1, 2, 3])
        data.count = 1
        #expect(Array(data) == [1])
        data.count = 3
        #expect(Array(data) == [1, 0, 0])
        #expect(Data(count: 2).count == 2)
    }

    /// SwiftNIO's `ByteBuffer` hands its storage over with a custom deallocator; the bytes read
    /// back through the value, and the deallocator runs once the last copy is gone.
    @Test func noCopyDataReleasesThroughItsDeallocator() {
        // Larger than the bytes Foundation keeps inline, which it copies and releases at once.
        let bytes = (0..<64).map { UInt8($0) }
        let buffer = UnsafeMutableRawPointer.allocate(byteCount: 64, alignment: 1)
        buffer.copyMemory(from: bytes, byteCount: 64)
        let released = ReleasedCount()
        do {
            let data = Data(bytesNoCopy: buffer, count: 64, deallocator: .custom { pointer, count in
                released.value = count
                pointer.deallocate()
            })
            let copy = data
            #expect(Array(data) == bytes)
            // Not while a copy still holds the buffer.
            withExtendedLifetime(copy) { #expect(released.value == 0) }
        }
        #expect(released.value == 64)

        let unowned = UnsafeMutableRawPointer.allocate(byteCount: 2, alignment: 1)
        unowned.storeBytes(of: 0x0201, as: UInt16.self)
        #expect(Data(bytesNoCopy: unowned, count: 2, deallocator: .none).count == 2)
        unowned.deallocate()
    }

    /// A language's own sort order: "ö" after "z" in Swedish, where the root order puts it
    /// with "o". On wasm it is the host's collator, given the options as Intl's sensitivity.
    @Test func languagesSortInTheirOwnOrder() {
        let swedish = Locale(identifier: "sv_SE")
        #if os(WASI)
        let saved = _StringCompare.hostCollate
        defer { _StringCompare.hostCollate = saved }
        var asked: [String] = []
        _StringCompare.hostCollate = { lhs, rhs, locale, sensitivity, numeric in
            asked.append("\(locale) \(sensitivity) \(numeric)")
            let order = ["a", "z", "ö"]
            return (order.firstIndex(of: lhs) ?? 0) - (order.firstIndex(of: rhs) ?? 0)
        }
        _ = "ö".compare("a", options: [.caseInsensitive, .numeric], locale: Locale(identifier: "en_US"))
        #expect(asked.isEmpty)
        #endif
        #expect("ö".compare("z", locale: swedish) == .orderedDescending)
        #expect("z".compare("ö", locale: swedish) == .orderedAscending)
        #expect("ö".compare("z", locale: Locale(identifier: "en_US")) == .orderedAscending)
        #if os(WASI)
        #expect("ö".compare("z", options: .caseInsensitive, locale: swedish) == .orderedDescending)
        #expect(asked == ["sv-SE 3 false", "sv-SE 3 false", "sv-SE 1 false"])
        #endif
    }

    #if canImport(Darwin)
    /// Foundation's IDNA of a full-width and an eszett host, for the support list (URLPROBE).
    @Test func printInternationalHosts() {
        for host in ["\u{FF22}\u{FC}cher.example", "stra\u{DF}e.example", "\u{2163}.example"] {
            print("URLPROBE", host, URL(string: "https://\(host)/")?.host ?? "nil")
        }
    }
    #endif

    @Test func json5() throws {
        struct Settings: Decodable, Equatable { var name: String; var size: Int; var ratio: Double; var tags: [String] }
        let text = """
        // settings
        { name: 'Ice Cubes', size: 0x10, /* inline */ ratio: .5, tags: ["a", 'b',], }
        """
        let decoder = JSONDecoder()
        decoder.allowsJSON5 = true
        let settings = try decoder.decode(Settings.self, from: Data(text.utf8))
        #expect(settings == Settings(name: "Ice Cubes", size: 16, ratio: 0.5, tags: ["a", "b"]))
        #expect(throws: (any Error).self) { try JSONDecoder().decode(Settings.self, from: Data(text.utf8)) }
        // JSON5's Infinity and NaN are numbers, with no non-conforming-float strategy.
        struct Limits: Decodable { var high: Double; var low: Double; var unset: Float }
        let limits = try decoder.decode(Limits.self, from: Data("{high: Infinity, low: -Infinity, unset: NaN}".utf8))
        #expect(limits.high == .infinity && limits.low == -.infinity && limits.unset.isNaN)
        // Linux's Foundation has no `.json5Allowed`.
        #if os(WASI) || canImport(Darwin)
        let object = try JSONSerialization.jsonObject(with: Data("[+Infinity, NaN]".utf8), options: .json5Allowed) as? [Any]
        #expect((object?.first as? Double) == .infinity)
        #expect((object?.last as? Double)?.isNaN == true)
        #endif
    }

    /// Regular expressions compare and hash as Foundation's NSObjects do, so a struct that keeps
    /// compiled ones synthesizes Equatable and Hashable (IceCubes' `HTMLString`).
    @Test func regularExpressionsAreHashable() throws {
        struct Pattern: Hashable { var regex: NSRegularExpression?; var match: NSTextCheckingResult? }
        #expect(Pattern(regex: nil, match: nil) == Pattern(regex: nil, match: nil))
        // The wasm build matches on the host's engine, which a test host may lack.
        guard let digits = try? NSRegularExpression(pattern: "[0-9]+") else { return }
        let words = try NSRegularExpression(pattern: "[a-z]+")
        #expect(Pattern(regex: digits) == Pattern(regex: digits))
        #expect(Pattern(regex: digits) != Pattern(regex: words))
        #expect(Set([Pattern(regex: digits), Pattern(regex: digits), Pattern(regex: words)]).count == 2)
        #if os(WASI)
        #expect(digits == (try NSRegularExpression(pattern: "[0-9]+")))
        #expect(digits != (try NSRegularExpression(pattern: "[0-9]+", options: .caseInsensitive)))
        #endif
        let match = try #require(digits.firstMatch(in: "ab 42", options: [], range: NSRange(location: 0, length: 5)))
        #expect(match == match)
    }

    #if os(WASI) || canImport(Darwin)
    /// A link detector finds addresses in running text (AcknowList's license parser), without
    /// the sentence punctuation after them.
    @Test func dataDetectorLinks() throws {
        let detector = try NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
        func links(_ text: String) -> [String] {
            detector.matches(in: text, options: [], range: NSRange(location: 0, length: text.utf16.count)).compactMap { $0.url?.absoluteString }
        }
        let license = "Copyright (c) 2015 the authors. See https://github.com/vtourraine/AcknowList."
        let first = try #require(detector.firstMatch(in: license, options: [], range: NSMakeRange(0, license.utf16.count)))
        #expect(first.url?.absoluteString == "https://github.com/vtourraine/AcknowList")
        #expect(first.resultType == .link)
        #expect(first.range == NSRange(location: 36, length: 40))
        #expect(links("Mail someone@example.com today") == ["mailto:someone@example.com"])
        #expect(links("Visit www.example.org, then (see https://example.com/a).") == ["http://www.example.org", "https://example.com/a"])
        #expect(links("No links in this sentence.").isEmpty)
        #expect(NSTextCheckingResult.CheckingType.link.rawValue == 1 << 5)
        #expect(ProcessInfo.processInfo.isMacCatalystApp == false)
    }
    #endif

    #if os(WASI)
    /// Phone numbers and dates in running text, with their values.
    @Test func dataDetectorPhoneNumbersAndDates() throws {
        let kinds = NSTextCheckingResult.CheckingType.phoneNumber.rawValue | NSTextCheckingResult.CheckingType.date.rawValue
        let detector = try NSDataDetector(types: kinds)
        let text = "Call +1 (555) 123-4567 or 555-765-4321 before January 5, 2027 at 3:30 PM, not on 2026-12-30."
        let found = detector.matches(in: text, range: NSRange(location: 0, length: text.utf16.count))
        #expect(found.compactMap(\.phoneNumber) == ["+1 (555) 123-4567", "555-765-4321"])
        let dates = found.filter { $0.resultType == .date }
        #expect(dates.count == 2)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let meeting = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: try #require(dates.first?.date))
        #expect(meeting.year == 2027 && meeting.month == 1 && meeting.day == 5 && meeting.hour == 15 && meeting.minute == 30)
        #expect((text as NSString).substring(with: try #require(dates.first?.range)) == "January 5, 2027 at 3:30 PM")
        let day = calendar.dateComponents([.year, .month, .day, .hour], from: try #require(dates.last?.date))
        #expect(day.year == 2026 && day.month == 12 && day.day == 30 && day.hour == 12)
        #expect(detector.matches(in: "Room 12 holds 3 people.", range: NSRange(location: 0, length: 23)).isEmpty)
    }

    @Test func dataDetectorKinds() throws {
        // A date detector finds the date and not the link; one for no detectable kind throws.
        let dates = try NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue)
        // Cut short, "tomorro" is no date.
        #expect(dates.numberOfMatches(in: "https://example.com tomorrow", range: NSRange(location: 0, length: 27)) == 0)
        // Linux's Foundation finds no dates.
        #if os(WASI) || canImport(Darwin)
        let tomorrow = dates.matches(in: "https://example.com tomorrow", range: NSRange(location: 0, length: 28))
        #expect(tomorrow.count == 1 && tomorrow.first?.resultType == .date && tomorrow.first?.range == NSRange(location: 20, length: 8))
        #endif
        #expect(throws: (any Error).self) { try NSDataDetector(types: NSTextCheckingResult.CheckingType.spelling.rawValue) }
        let links = try NSDataDetector(types: NSTextCheckingAllTypes)
        let text = "github.com/apple and file:///tmp/x but not README.md or e.g. this"
        let found = links.matches(in: text, range: NSRange(location: 0, length: text.utf16.count)).compactMap { $0.url?.absoluteString }
        #expect(found == ["http://github.com/apple", "file:///tmp/x"])
        let mail = "write to mailto:a.b@example.co.uk."
        let match = try #require(links.firstMatch(in: mail, range: NSRange(location: 0, length: mail.utf16.count)))
        #expect(match.range == NSRange(location: 9, length: 24))
        #expect(match.url?.absoluteString == "mailto:a.b@example.co.uk")
    }

    /// KeychainAccess' iOS 8 workaround compares the running Foundation with iOS 8's.
    @Test func foundationVersionNumber() {
        #expect(NSFoundationVersionNumber.rounded(.down) > NSFoundationVersionNumber_iOS_8_0.rounded(.down))
        #expect(NSFoundationVersionNumber_iOS_8_0 > NSFoundationVersionNumber_iOS_7_1)
    }
    #endif

    #if os(WASI)
    @Test func localizedOrder() {
        #expect("a".localizedCompare("B") == .orderedAscending)
        #expect("a".localizedCompare("A") == .orderedAscending)
        #expect("é".localizedCompare("f") == .orderedAscending)
        #expect("File 2".localizedStandardCompare("File 10") == .orderedAscending)
        #expect("ß".caseInsensitiveCompare("SS") == .orderedSame)
    }

    @Test func mutableDataBridgesToData() {
        let body = NSMutableData()
        body.append(Data("--b\r\n".utf8))
        body.append(Data([0x41]))
        #expect(body.length == 6)
        let data = body as Data
        #expect(String(data: data, encoding: .utf8) == "--b\r\nA")
        #expect((data as NSData).isEqual(to: data))
        #expect((body.copy() as? NSData)?.length == 6)
    }

    @Test func stringsFromBytes() {
        let bytes: ArraySlice<UInt8> = [0x68, 0x69][...]
        #expect(String(bytes: bytes, encoding: .utf8) != nil)
        #expect(String(bytes: [0xFF, 0xFE], encoding: .ascii) == nil)
        let data: Data? = "hi".data(using: .utf8)
        #expect(data.map(Array.init) == [0x68, 0x69])
    }

    @Test func localeCodes() {
        #expect(Locale.LanguageCode.isoLanguageCodes.contains(Locale.LanguageCode("fr")))
        #expect(Locale.isoRegionCodes.contains("US"))
        #expect(Locale(languageComponents: Locale.Language.Components(languageCode: "zh", script: "Hans", region: "CN")).identifier == "zh-Hans_CN")
        let storefront = Locale(components: .init(languageCode: nil, script: nil, languageRegion: .init("US")))
        #expect(storefront.identifier == "_US")
        #expect(storefront.region?.identifier == "US")
        #expect(storefront.languageCode == nil)
        let chinese = Locale(components: Locale.Components(languageCode: "zh", script: "Hans", languageRegion: "CN"))
        #expect(chinese.identifier == "zh-Hans_CN")
        #expect(chinese.scriptCode == "Hans")
        #expect(Locale.Components(locale: chinese).languageComponents.region == "CN")
        #expect(Locale(identifier: "en_US@currency=EUR").languageCode == "en")
        let saved = Locale._hostDisplayName
        defer { Locale._hostDisplayName = saved }
        Locale._hostDisplayName = { locale, type, code in locale == "fr" && type == "language" && code == "fr" ? "français" : nil }
        #expect(Locale(identifier: "fr").localizedString(forLanguageCode: "fr") == "français")
        #expect(Locale(identifier: "fr").localizedString(forRegionCode: "FR") == nil)
    }

    @Test func copying() {
        final class Box: NSCopying {
            let value: Int
            init(_ value: Int) { self.value = value }
            func copy(with zone: NSZone? = nil) -> Any { Box(value) }
        }
        #expect((Box(3).copy(with: nil) as? Box)?.value == 3)
    }
    #endif
}

extension FoundationGapsTests {
    @Test func localizedCase() {
        #expect("hello wORLD, it's here".localizedCapitalized == "Hello World, It's Here")
        #expect("Ab".localizedLowercase == "ab")
        #expect("Ab".localizedUppercase == "AB")
    }

    #if os(WASI) || canImport(Darwin)
    /// `NotificationCenter.notifications(named:)`: the posts after the sequence is made, in order
    /// (CloudKitSyncMonitor reads the container's sync events this way).
    @Test func notificationsAsAnAsyncSequence() async {
        let center = NotificationCenter()
        let name = Notification.Name("FoundationGapsTests.ping")
        let iterator = center.notifications(named: name).makeAsyncIterator()
        center.post(name: name, object: nil, userInfo: ["n": 1])
        center.post(name: Notification.Name("FoundationGapsTests.other"), object: nil)
        center.post(name: name, object: nil, userInfo: ["n": 2])
        let first = await iterator.next()
        let second = await iterator.next()
        #expect(first?.userInfo?["n"] as? Int == 1)
        #expect(second?.userInfo?["n"] as? Int == 2)
        #expect(second?.name == name)
    }

    /// `addObserver(forName:object:queue:using:)` returns an `NSObjectProtocol`, which an app keeps
    /// in an `(any NSObjectProtocol)?` and later removes (TCA's app storage and file storage keys).
    @Test func observerTokenIsAnNSObjectProtocol() {
        let center = NotificationCenter()
        let name = Notification.Name("FoundationGapsTests.token")
        nonisolated(unsafe) var heard = 0
        let token: (any NSObjectProtocol)? = center.addObserver(forName: name, object: nil, queue: nil) { _ in heard += 1 }
        center.post(name: name, object: nil)
        if let token { center.removeObserver(token) }
        center.post(name: name, object: nil)
        #expect(heard == 1)
    }
    #endif
}
