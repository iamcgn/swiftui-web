// Foundation's formatting that apps call and the wasm stand-ins add (Packages/WebGraphics
// WebFoundationFormats/MoreFormats.swift and WebDecimalFormats/DecimalFormats.swift): the same
// answers as Foundation's on macOS and Linux, in en_US.
import Testing
import WebFoundation
import WebFoundationFormats
import WebDecimalFormats

private let english = Locale(identifier: "en_US")

/// Reads `currencyCode` without its deprecation on Apple platforms (apps still call it, and
/// warnings are errors here).
private protocol CurrencyNaming { var currencyCode: String? { get } }
extension Locale: CurrencyNaming {}

@Suite struct FoundationFormatTests {
    #if os(WASI)
    /// String's index-range substrings (OldOS's App Store); Foundation's are deprecated, so the
    /// wasm stand-ins alone are called here.
    @Test func indexRangeSubstrings() {
        let link = "https://apps.example/app/id12345?mt=8"
        let start = link.firstIndex(of: "d")!, end = link.firstIndex(of: "?")!
        #expect(link.substring(with: start..<end) == "d12345")
        #expect(link.substring(from: end) == "?mt=8")
        #expect(link.substring(to: start) == "https://apps.example/app/i")
    }
    #endif

    @Test func separators() {
        func both(_ identifier: String) -> [String?] {
            let locale = Locale(identifier: identifier)
            return [locale.decimalSeparator, locale.groupingSeparator]
        }
        #expect(both("en_US") == [".", ","])
        #expect(both("de_DE") == [",", "."])
        #expect(both("fr_FR") == [",", "\u{202F}"])
        #if canImport(Darwin)
        // macOS 26's locale data groups Swiss German with an ASCII apostrophe, as the wasm table
        // does; earlier releases, and Linux's ICU, with a right single quotation mark.
        if #available(macOS 26, *) {
            #expect(both("de_CH") == [".", "'"])
        } else {
            #expect(both("de_CH") == [".", "\u{2019}"])
        }
        #elseif os(WASI)
        #expect(both("de_CH") == [".", "'"])
        #else
        #expect(both("de_CH") == [".", "\u{2019}"])
        #endif
        #expect(both("pt_BR") == [",", "."])
        #expect(both("es_MX") == [".", ","])
        #expect(both("ru_RU") == [",", "\u{00A0}"])
        #expect(both("ja_JP") == [".", ","])
        #if os(WASI)
        // The wasm table's regional exceptions, ahead of their languages.
        #expect(both("de_AT") == [",", "\u{00A0}"])
        #expect(both("fr_CA") == [",", "\u{00A0}"])
        #expect(both("pt_PT") == [",", "\u{00A0}"])
        #expect(both("es_ES") == [",", "."])
        #expect(both("it_CH") == [".", "'"])
        #expect(both("rm_CH") == [".", "'"])
        #expect(both("en_DE") == [",", "."])
        #endif
    }

    @Test func decimals() {
        let amount = Decimal(string: "1234.5")!
        #expect(amount.formatted(.number.locale(english)) == "1,234.5")
        #expect(amount.formatted(.currency(code: "USD").locale(english)) == "$1,234.50")
        #expect(amount.formatted(.number.precision(.fractionLength(2)).locale(english)) == "1,234.50")
        #expect(amount.formatted(.number.grouping(.never).locale(english)) == "1234.5")
        #expect(Decimal(string: "0.25")!.formatted(.percent.locale(english)) == "25%")
        #expect(Decimal(string: "-3")!.formatted(.currency(code: "EUR").locale(english)) == "-€3.00")
        #expect(Decimal(string: "1500")!.formatted(.currency(code: "JPY").locale(english)) == "¥1,500")
    }

    // Text fields and imports read numbers back with the style that wrote them.
    @Test func numbersReadBackWithAFormat() throws {
        #expect(try Double("1,234.5", format: .number.locale(english)) == 1234.5)
        #expect(try Double("25%", format: .percent.locale(english)) == 0.25)
        #expect(try Double("$12.50", format: .currency(code: "USD").locale(english)) == 12.5)
        #expect(try Int("1,234", format: .number.locale(english)) == 1234)
        #expect(try Int("25%", format: .percent.locale(english)) == 25)
        #expect(try Int("29%", format: .percent.locale(english)) == 29)
        #expect(try Int("-42", format: .number.locale(english)) == -42)
        #expect(throws: (any Error).self) { try Double("abc", format: .number.locale(english)) }
        let style = FloatingPointFormatStyle<Double>(locale: english)
        #expect(try Double("3.75", strategy: style.parseStrategy) == 3.75)
        #expect(try FloatingPointParseStrategy(format: style, lenient: true).parse("2,000") == 2000)
        #expect(try IntegerParseStrategy(format: IntegerFormatStyle<Int>(locale: english), lenient: true).parse("7") == 7)
    }

    // Not lenient, the text must be written as the style writes it: whole groups, and the
    // style's own percent sign or currency symbol (Foundation's strict parsing).
    @Test func strictReadingWantsTheStylesText() throws {
        #expect(try Double("1,234.5", format: .number.locale(english), lenient: false) == 1234.5)
        #expect(try Double("1234.5", format: .number.locale(english), lenient: false) == 1234.5)
        #expect(try Int("1,234,567", format: .number.locale(english), lenient: false) == 1_234_567)
        #expect(try Double("25%", format: .percent.locale(english), lenient: false) == 0.25)
        #expect(try Int("25%", format: .percent.locale(english), lenient: false) == 25)
        #expect(try Double("$12.50", format: .currency(code: "USD").locale(english), lenient: false) == 12.5)
        #expect(throws: (any Error).self) { try Int("1,23,4", format: .number.locale(english), lenient: false) }
        #expect(throws: (any Error).self) { try Int("12,34", format: .number.locale(english), lenient: false) }
        #expect(throws: (any Error).self) { try Double("25", format: .percent.locale(english), lenient: false) }
        #expect(throws: (any Error).self) { try Double("12.50", format: .currency(code: "USD").locale(english), lenient: false) }
        let strict = FloatingPointParseStrategy(format: FloatingPointFormatStyle<Double>(locale: english), lenient: false)
        #expect(!strict.lenient)
        #expect(throws: (any Error).self) { try strict.parse("1,2,3") }
        #if os(WASI)
        // Lenient, grouping separators may stand anywhere between digits (ours; Linux's
        // Foundation refuses this one even when lenient, so it isn't held to it natively).
        #expect(try Int("1,23,4", format: .number.locale(english)) == 1234)
        #endif
    }

    #if os(WASI)
    /// A 64-bit integer past a Double's 53 bits reads back digit for digit.
    @Test func longIntegersReadBackExactly() throws {
        #expect(try Int64("9,007,199,254,740,993", format: .number) == 9_007_199_254_740_993)
        #expect(try Int64("-123456789012345678", format: .number) == -123_456_789_012_345_678)
        // Nineteen digits and the 64-bit extremes (#1449).
        let int64 = IntegerFormatStyle<Int64>(locale: english)
        #expect(try int64.parseStrategy.parse("1234567890123456789") == 1_234_567_890_123_456_789)
        #expect(try int64.parseStrategy.parse("9223372036854775807") == Int64.max)
        #expect(try int64.parseStrategy.parse("-9,223,372,036,854,775,808") == Int64.min)
        #expect(throws: (any Error).self) { try int64.parseStrategy.parse("9223372036854775808") }
        let uint64 = IntegerFormatStyle<UInt64>(locale: english)
        #expect(try uint64.parseStrategy.parse("18446744073709551615") == UInt64.max)
        #expect(throws: (any Error).self) { try uint64.parseStrategy.parse("18446744073709551616") }
    }
    #endif

    // A price read back keeps every digit, and a percentage is its fraction.
    @Test func decimalsReadBackWithAFormat() throws {
        #expect(try Decimal("1,234.56", format: .number.locale(english)) == Decimal(string: "1234.56")!)
        #expect(try Decimal("$1,234.56", format: .currency(code: "USD").locale(english)) == Decimal(string: "1234.56")!)
        #expect(try Decimal("12.5%", format: .percent.locale(english)) == Decimal(string: "0.125")!)
        #expect(try Decimal("-0.1", format: .number.locale(english)) == Decimal(string: "-0.1")!)
        #expect(try Decimal("0.1", strategy: Decimal.FormatStyle(locale: english).parseStrategy) == Decimal(string: "0.1")!)
        #expect(try Decimal.ParseStrategy(format: Decimal.FormatStyle(locale: english), lenient: true).parse("1,000.25") == Decimal(string: "1000.25")!)
        #expect(throws: (any Error).self) { try Decimal("twelve", format: .number.locale(english)) }
    }

    // Decimal styles take the sign, notation and rounding the other number styles do.
    @Test func decimalSignsNotationsAndRounding() {
        #expect(Decimal(string: "2.5")!.formatted(.number.sign(strategy: .always()).locale(english)) == "+2.5")
        #expect(Decimal(string: "-2.5")!.formatted(.number.sign(strategy: .never).locale(english)) == "2.5")
        #expect(Decimal(string: "0.25")!.formatted(.percent.sign(strategy: .always()).locale(english)) == "+25%")
        #expect(Decimal(string: "1234.5")!.formatted(.number.notation(.compactName).locale(english)) == "1.2K")
        #expect(Decimal(string: "1234")!.formatted(.number.notation(.scientific).locale(english)) == "1.234E3")
        #expect(Decimal(string: "2.25")!.formatted(.number.rounded(rule: .up, increment: 1).locale(english)) == "3")
        #expect(Decimal(string: "2.5")!.formatted(.number.rounded(rule: .down).precision(.fractionLength(0)).locale(english)) == "2")
    }

    // An amount's sign on a Decimal style too, and the accounting form as the locale writes it:
    // in parentheses in English, with its minus in German (CLDR's German accounting pattern).
    @Test func decimalAmountsTakeASignStrategy() {
        let dollars = Decimal.FormatStyle.Currency(code: "USD").locale(english)
        #expect(Decimal(string: "-3")!.formatted(dollars.sign(strategy: .accounting)) == "($3.00)")
        #expect(Decimal(string: "3")!.formatted(dollars.sign(strategy: .always())) == "+$3.00")
        #expect(Decimal(string: "-3")!.formatted(dollars.sign(strategy: .never)) == "$3.00")
        let german = Locale(identifier: "de_DE")
        let euros = Decimal.FormatStyle.Currency(code: "EUR").locale(german).sign(strategy: .accounting)
        #expect(Decimal(string: "-1234.5")!.formatted(euros) == "-1.234,50\u{00A0}€")
        #expect((-1234.5).formatted(.currency(code: "EUR").sign(strategy: .accounting).locale(german)) == "-1.234,50\u{00A0}€")
    }

    // Whole digits at an integer length: zeros before a short value, the highest digits of a
    // long one dropped, as ICU's integer width writes them.
    @Test func integerLengths() {
        #expect(5.formatted(.number.precision(.integerLength(2)).locale(english)) == "05")
        #expect(12345.formatted(.number.precision(.integerLength(1...3)).locale(english)) == "345")
        #expect(1234.5.formatted(.number.precision(.integerLength(2)).locale(english)) == "34.5")
        #expect(7.5.formatted(.number.precision(.integerAndFractionLength(integer: 3, fraction: 2)).locale(english)) == "007.50")
        #expect(12.0.formatted(.number.precision(.integerAndFractionLength(integerLimits: 1..., fractionLimits: 1...2)).locale(english)) == "12.0")
        #expect(Decimal(string: "3.25")!.formatted(.number.precision(.integerLength(3...)).locale(english)) == "003.25")
    }

    // FoodTruck's sales charts: significant digits round whole digits and pad to the minimum.
    @Test func significantDigits() {
        #expect(12345.0.formatted(.number.precision(.significantDigits(3)).locale(english)) == "12,300")
        #expect(0.123456.formatted(.number.precision(.significantDigits(3)).locale(english)) == "0.123")
        #expect(0.123456.formatted(.percent.precision(.significantDigits(3)).locale(english)) == "12.3%")
        #expect(2.71828.formatted(.number.precision(.significantDigits(1...3)).locale(english)) == "2.72")
        #expect(2.0.formatted(.number.precision(.significantDigits(3)).locale(english)) == "2.00")
        #expect(98765.formatted(.number.precision(.significantDigits(2)).locale(english)) == "99,000")
        #expect(Int64(9007199254740993).formatted(.number.precision(.significantDigits(1...19)).locale(english)) == "9,007,199,254,740,993")
        #expect(Int64.max.formatted(.number.precision(.significantDigits(1...19)).locale(english)) == "9,223,372,036,854,775,807")
    }

    // Dime's chart labels: compact notation with and without a precision, and scientific.
    @Test func notations() {
        #expect(1234.formatted(.number.notation(.compactName).locale(english)) == "1.2K")
        #expect(15_000.formatted(.number.notation(.compactName).locale(english)) == "15K")
        #expect(2_500_000.0.formatted(.number.notation(.compactName).locale(english)) == "2.5M")
        let magnitude = 1500.0
        #expect(magnitude.formatted(.number.notation(.compactName).precision(.fractionLength(magnitude < 10_000 ? 1 : 0)).locale(english)) == "1.5K")
        #expect(25_400.0.formatted(.number.notation(.compactName).precision(.fractionLength(0)).locale(english)) == "25K")
        #expect(1234.formatted(.number.notation(.scientific).locale(english)) == "1.234E3")
        // An integer past 2^53 keeps its digits (issue 558).
        #expect(Int64(10_000_000_000_000_001).formatted(.number.notation(.scientific).precision(.significantDigits(1...17)).locale(english)) == "1.0000000000000001E16")
        #expect(Int64(10_000_000_000_000_000).formatted(.number.notation(.scientific).precision(.significantDigits(1...17)).locale(english)) == "1E16")
    }

    // Dime's totals: the compact notation on a percentage and on an amount of money.
    // The currency and percent styles' notation(_:) is new in macOS 15 and iOS 18.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, *)
    @Test func notationsOnPercentagesAndCurrencies() {
        #expect(1234.0.formatted(.currency(code: "USD").notation(.compactName).locale(english)) == "$1.2K")
        #expect(2_500_000.formatted(.currency(code: "USD").notation(.compactName).locale(english)) == "$2.5M")
        #expect((-15_000.0).formatted(.currency(code: "USD").notation(.compactName).locale(english)) == "-$15K")
        #expect(12.345.formatted(.percent.notation(.compactName).locale(english)) == "1.2K%")
        #expect(0.5.formatted(.percent.notation(.compactName).locale(english)) == "50%")
        // An integer percentage is already in percent.
        #expect(1234.formatted(.percent.notation(.compactName).locale(english)) == "1.2K%")
    }

    // An amount's sign: always, never, and the accounting form's parentheses.
    // The currency and percent styles' notation(_:) is new in macOS 15 and iOS 18.
    @available(macOS 15, iOS 18, tvOS 18, watchOS 11, *)
    @Test func currencySigns() {
        let dollars = FloatingPointFormatStyle<Double>.Currency(code: "USD").locale(english)
        #expect((-1234.5).formatted(dollars.sign(strategy: .accounting)) == "($1,234.50)")
        #expect(12.0.formatted(dollars.sign(strategy: .accounting)) == "$12.00")
        #expect(12.0.formatted(dollars.sign(strategy: .always())) == "+$12.00")
        #expect(0.0.formatted(dollars.sign(strategy: .always(showZero: true))) == "+$0.00")
        #expect((-5.0).formatted(dollars.sign(strategy: .never)) == "$5.00")
        #expect(12.0.formatted(dollars.sign(strategy: .accountingAlways())) == "+$12.00")
        #if os(WASI) || canImport(Darwin)
        // With a notation (#1459): a compact suffix takes a minus, a scientific one stays inside.
        let accounting = dollars.sign(strategy: .accounting)
        #expect(accounting.notation(.compactName).format(-1234.5) == "-$1.2K")
        #expect(accounting.notation(.compactName).format(-500) == "($500)")
        #expect(accounting.notation(.scientific).format(-1234.5) == "($1.23E3)")
        #expect(accounting.notation(.scientific).format(-500) == "($5.00E2)")
        #endif
    }

    @Test func lists() {
        #expect(["a", "b", "c"].formatted(.list(type: .and).locale(english)) == "a, b, and c")
        #expect(["a", "b"].formatted(.list(type: .and).locale(english)) == "a and b")
        #expect(["a", "b", "c"].formatted(.list(type: .or).locale(english)) == "a, b, or c")
        #expect(["a"].formatted(.list(type: .and).locale(english)) == "a")
    }

    @Test func durations() {
        let duration = Duration.seconds(3905)
        #expect(duration.formatted(.time(pattern: .hourMinuteSecond).locale(english)) == "1:05:05")
        #expect(duration.formatted(.time(pattern: .minuteSecond).locale(english)) == "65:05")
        #expect(duration.formatted(.time(pattern: .hourMinute).locale(english)) == "1:05")
        let units = Duration.seconds(3 * 3600 + 5 * 60)
        #expect(units.formatted(.units(width: .narrow).locale(english)) == "3h 5m")
        #expect(units.formatted(.units(width: .wide).locale(english)) == "3 hours, 5 minutes")
        #expect(units.formatted(.units(allowed: [.minutes], width: .wide).locale(english)) == "185 minutes")
    }

    @Test func languages() {
        let locale = Locale(identifier: "en_US")
        #expect(locale.language.languageCode?.identifier == "en")
        #expect(locale.language.region?.identifier == "US")
        #expect(locale.region?.identifier == "US")
        #expect(Locale(identifier: "zh_Hans_CN").language.script?.identifier == "Hans")
    }

    #if os(WASI) || canImport(Darwin)
    /// A number formatter writes and reads in its locale, and takes separators set on it.
    @Test func numberFormattersFollowTheirLocale() {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "de_DE")
        formatter.numberStyle = .decimal
        #expect(formatter.string(from: NSNumber(value: 1234.5)) == "1.234,5")
        #expect(formatter.decimalSeparator == "," && formatter.groupingSeparator == ".")
        #expect(formatter.number(from: "1.234,5").map { "\($0)" } == "1234.5")
        formatter.numberStyle = .currency
        formatter.currencyCode = "EUR"
        #expect(formatter.string(from: NSNumber(value: 1234.5)) == "1.234,50\u{00A0}€")
        let dotted = NumberFormatter()
        dotted.locale = Locale(identifier: "de_DE")
        dotted.numberStyle = .decimal
        dotted.decimalSeparator = "·"
        #expect(dotted.string(from: NSNumber(value: 2.5)) == "2·5")
    }
    #endif

    #if os(WASI) || canImport(Darwin)
    /// A name in Chinese, Japanese or Korean script is written family name first, with no space.
    @Test func easternNamesPutTheFamilyNameFirst() {
        let japanese = PersonNameComponents(givenName: "太郎", familyName: "山田")
        #expect(PersonNameComponentsFormatter.localizedString(from: japanese, style: .medium) == "山田太郎")
        let korean = PersonNameComponents(givenName: "길동", familyName: "홍")
        #expect(PersonNameComponentsFormatter.localizedString(from: korean, style: .medium) == "홍길동")
        let latin = PersonNameComponents(givenName: "Jane", familyName: "Appleseed")
        #expect(PersonNameComponentsFormatter.localizedString(from: latin, style: .medium) == "Jane Appleseed")
    }
    #endif

    #if os(WASI) || canImport(Darwin)
    /// Likely subtags fill in a language's script and region, and the minimal form drops them.
    @Test func likelyScriptsAndRegions() {
        #expect(Locale.Language(identifier: "en").maximalIdentifier == "en-Latn-US")
        #expect(Locale.Language(identifier: "zh").maximalIdentifier == "zh-Hans-CN")
        #expect(Locale.Language(identifier: "zh-TW").maximalIdentifier == "zh-Hant-TW")
        #expect(Locale.Language(identifier: "zh-Hant").maximalIdentifier == "zh-Hant-TW")
        #expect(Locale.Language(identifier: "pt").maximalIdentifier == "pt-Latn-BR")
        #expect(Locale.Language(identifier: "yo").maximalIdentifier == "yo-Latn-NG")
        #expect(Locale.Language(identifier: "ps").maximalIdentifier == "ps-Arab-AF")
        #expect(Locale.Language(identifier: "dv").maximalIdentifier == "dv-Thaa-MV")
        #expect(Locale.Language(identifier: "mi-Latn-NZ").minimalIdentifier == "mi")
        #expect(Locale.Language(identifier: "en-Latn-US").minimalIdentifier == "en")
        #expect(Locale.Language(identifier: "en-GB").minimalIdentifier == "en-GB")
        #expect(Locale.Language(identifier: "zh-Hant-TW").minimalIdentifier == "zh-TW")
        #expect(Locale.Language(identifier: "sr-Latn").minimalIdentifier == "sr-Latn")
        #expect(Locale.Language(identifier: "en").isEquivalent(to: Locale.Language(identifier: "en-US")))
        #expect(!Locale.Language(identifier: "en").isEquivalent(to: Locale.Language(identifier: "en-GB")))
    }
    #endif

    #if os(WASI) || canImport(Darwin)
    /// NSCalendar finds the dates that match components, as Foundation's does.
    @Test func nsCalendarMatching() {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = TimeZone(identifier: "GMT")!
        let calendar = gregorian as NSCalendar
        let tuesday = Date(timeIntervalSince1970: 1_798_538_400)   // 2026-12-29 10:00 GMT
        let monday = DateComponents(hour: 9, minute: 30, weekday: 2)
        #expect(calendar.nextDate(after: tuesday, matching: monday, options: .matchNextTime) == Date(timeIntervalSince1970: 1_799_055_000))
        #expect(calendar.nextDate(after: tuesday, matchingHour: 9, minute: 30, second: 0, options: .matchNextTime) == Date(timeIntervalSince1970: 1_798_623_000))
        #expect(calendar.date(Date(timeIntervalSince1970: 1_799_055_000), matchesComponents: monday))
        var found: [Date] = []
        calendar.enumerateDates(startingAfter: tuesday, matching: DateComponents(hour: 12), options: .matchNextTime) { date, _, stop in
            if let date { found.append(date) }
            if found.count == 3 { stop.pointee = true }
        }
        #expect(found == [1_798_545_600, 1_798_632_000, 1_798_718_400].map { Date(timeIntervalSince1970: $0) })
        #expect(calendar.compare(tuesday, to: tuesday.addingTimeInterval(3600), toUnitGranularity: .day) == .orderedSame)
    }
    #endif

    #if os(WASI) || canImport(Darwin)
    @Test func dateComponents() {
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = [.hour, .minute, .second]
        #expect(formatter.string(from: 3725) == "1:02:05")
        formatter.allowedUnits = [.minute, .second]
        #expect(formatter.string(from: 65) == "1:05")
        formatter.allowedUnits = [.hour, .minute, .second]
        formatter.unitsStyle = .abbreviated
        #expect(formatter.string(from: 3725) == "1h 2m 5s")
        #expect(formatter.string(from: 3600) == "1h")
        formatter.unitsStyle = .full
        #expect(formatter.string(from: 3725) == "1 hour, 2 minutes, 5 seconds")
    }

    /// Spelled-out styles, Foundation's approximation and remaining phrases, and a largest unit
    /// of one folded into the next.
    @Test func spelledOutAndPhrasedDurations() {
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = [.hour, .minute, .second]
        formatter.unitsStyle = .spellOut
        #expect(formatter.string(from: 3725) == "one hour, two minutes, five seconds")
        formatter.unitsStyle = .full
        formatter.allowedUnits = [.minute, .second]
        formatter.includesApproximationPhrase = true
        #expect(formatter.string(from: 300) == "About 5 minutes")
        formatter.includesApproximationPhrase = false
        formatter.includesTimeRemainingPhrase = true
        #expect(formatter.string(from: 300) == "5 minutes remaining")
        formatter.includesTimeRemainingPhrase = false
        formatter.collapsesLargestUnit = true
        #expect(formatter.string(from: 65) == "65 seconds")
        #expect(formatter.string(from: 125) == "2 minutes, 5 seconds")

        let numbers = NumberFormatter()
        numbers.numberStyle = .spellOut
        #expect(numbers.string(from: 123) == "one hundred twenty-three")
        #expect(numbers.string(from: 1_234) == "one thousand two hundred thirty-four")
        #expect(numbers.string(from: -5) == "minus five")
        #expect(numbers.string(from: 3.14) == "three point one four")
        #expect(numbers.string(from: 2_000_005) == "two million five")
    }
    /// Numbers read back through their format styles, a decimal keeping every digit.
    @Test func numbersParseThroughTheirFormatStyles() throws {
        let us = Locale(identifier: "en_US")
        #expect(try Double("1,234.5", format: .number.locale(us)) == 1234.5)
        #expect(try Int("1,234", format: .number.locale(us)) == 1234)
        #expect(try Double("25%", format: .percent.locale(us)) == 0.25)
        #expect(try Decimal("$1,234.56", format: .currency(code: "USD").locale(us)) == Decimal(string: "1234.56"))
        #expect(try Decimal("12.5%", format: .percent.locale(us)) == Decimal(string: "0.125"))
        #expect(try Decimal("0.1", strategy: Decimal.FormatStyle(locale: us).parseStrategy) == Decimal(string: "0.1"))
        #expect(throws: (any Error).self) { try Decimal("abc", format: .number.locale(us)) }
    }

    /// Months and years between two dates are the calendar's, not average lengths.
    @Test func dateComponentsBetweenDates() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        func day(_ year: Int, _ month: Int, _ day: Int) -> Date {
            calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
        }
        let formatter = DateComponentsFormatter()
        formatter.calendar = calendar
        formatter.unitsStyle = .full
        formatter.allowedUnits = [.month, .day]
        #expect(formatter.string(from: day(2026, 1, 15), to: day(2026, 3, 20)) == "2 months, 5 days")
        formatter.allowedUnits = [.year, .month, .day]
        #expect(formatter.string(from: day(2024, 2, 10), to: day(2026, 5, 12)) == "2 years, 3 months, 2 days")
        // From a reference date, an interval counts the same way.
        formatter.allowedUnits = [.month, .day]
        formatter.referenceDate = day(2026, 1, 15)
        #expect(formatter.string(from: day(2026, 3, 20).timeIntervalSince(day(2026, 1, 15))) == "2 months, 5 days")
        // Units of fixed length with a reference date set come back at once (#1440).
        formatter.allowedUnits = [.minute, .second]
        formatter.unitsStyle = .abbreviated
        #expect(formatter.string(from: 70) == "1m 10s")
        #expect(formatter.string(from: day(2026, 1, 15), to: day(2026, 1, 15).addingTimeInterval(70)) == "1m 10s")
    }
    #endif

    #if os(WASI)
    /// The number styles' attributed forms mark the integer and fraction digits, the
    /// separators, the sign, the percent sign and the currency symbol.
    @Test func numberStylesMarkTheirParts() {
        typealias Part = AttributeScopes.FoundationAttributes.NumberFormatAttributes.NumberPartAttribute
        typealias Symbol = AttributeScopes.FoundationAttributes.NumberFormatAttributes.SymbolAttribute
        func describe(_ text: AttributedString) -> [String] {
            text.runs.map { run in
                let piece = String(text[run.range].characters)
                return piece + ":" + (run[Symbol.self].map { "\($0)" } ?? run[Part.self].map { "\($0)" } ?? "-")
            }
        }
        let money = FloatingPointFormatStyle<Double>.Currency(code: "USD").attributed.format(1234.5)
        #expect(String(money.characters) == "$1,234.50")
        #expect(describe(money) == ["$:currency", "1:integer", ",:groupingSeparator", "234:integer", ".:decimalSeparator", "50:fraction"])
        #expect(describe(IntegerFormatStyle<Int>.Percent().attributed.format(-25)) == ["-:sign", "25:integer", "%:percent"])
        #expect(describe(Decimal.FormatStyle().attributed.format(Decimal(string: "0.5")!)) == ["0:integer", ".:decimalSeparator", "5:fraction"])
        #expect(describe(1234.formatted(IntegerFormatStyle<Int>().attributed)) == ["1:integer", ",:groupingSeparator", "234:integer"])
    }

    /// A date style's attributed form marks each field's run.
    @Test func dateStylesMarkTheirFields() {
        typealias DateField = AttributeScopes.FoundationAttributes.DateFieldAttribute
        let date = Date(timeIntervalSince1970: 1_767_441_600)   // 2026-01-03 12:00Z
        let style = Date.FormatStyle(date: .abbreviated, time: .shortened, locale: Locale(identifier: "en_US"),
                                     calendar: Calendar(identifier: .gregorian), timeZone: TimeZone(secondsFromGMT: 0)!)
        let text = style.attributed.format(date)
        #expect(String(text.characters) == style.format(date))
        let fields = text.runs.compactMap { run in run[DateField.self].map { "\(String(text[run.range].characters)):\($0)" } }
        #expect(fields == ["Jan:month", "3:day", "2026:year", "12:hour", "00:minute", "PM:amPM"])
    }

    /// The duration styles' attributed forms mark each field, and a units style's numbers and
    /// names with the measurement attribute too.
    @Test func durationStylesMarkTheirFields() {
        typealias DurationField = AttributeScopes.FoundationAttributes.DurationFieldAttribute
        typealias MeasurementPart = AttributeScopes.FoundationAttributes.MeasurementAttribute
        let clock = Duration.TimeFormatStyle(pattern: .hourMinuteSecond).attributed.format(.seconds(3725))
        #expect(String(clock.characters) == "1:02:05")
        let clockFields = clock.runs.compactMap { run in run[DurationField.self].map { "\(String(clock[run.range].characters)):\($0)" } }
        #expect(clockFields == ["1:hours", "02:minutes", "05:seconds"])
        let units = Duration.UnitsFormatStyle(allowedUnits: [.hours, .minutes], width: .wide).attributed.format(.seconds(3900))
        #expect(String(units.characters) == "1 hour, 5 minutes")
        let parts = units.runs.compactMap { run in run[MeasurementPart.self].map { "\(String(units[run.range].characters)):\($0)" } }
        #expect(parts == ["1:value", "hour:unit", "5:value", "minutes:unit"])
    }

    /// NumberFormatter's scientific style: a mantissa and an exponent.
    @Test func numberFormatterScientific() {
        let formatter = NumberFormatter()
        formatter.numberStyle = .scientific
        #expect(formatter.string(from: 1234.5) == "1.2345E3")
        #expect(formatter.string(from: 100) == "1E2")
        #expect(formatter.string(from: 0.00012) == "1.2E-4")
    }

    /// A compact number's scale in a measurement: written out in the wide width, a letter in the
    /// others, left off when the style hides it.
    @Test func measurementScaleNames() {
        let trip = Measurement(value: 1500, unit: UnitLength.meters)
        let compact = FloatingPointFormatStyle<Double>().notation(.compactName)
        var wide = Measurement<UnitLength>.FormatStyle(width: .wide, locale: Locale(identifier: "en_US"), usage: .asProvided, numberFormatStyle: compact)
        #expect(wide.format(trip) == "1.5 thousand meters")
        let short = Measurement<UnitLength>.FormatStyle(width: .abbreviated, locale: Locale(identifier: "en_US"), usage: .asProvided, numberFormatStyle: compact)
        #expect(short.format(trip) == "1.5K m")
        wide.hidesScaleName = true
        #expect(wide.format(trip) == "1.5 meters")
    }

    /// With fractional units, what the smallest allowed unit can't hold is its fraction.
    @Test func fractionalDurationUnits() {
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = [.hour]
        formatter.unitsStyle = .abbreviated
        formatter.allowsFractionalUnits = true
        #expect(formatter.string(from: 5_400) == "1.5h")
        formatter.unitsStyle = .full
        #expect(formatter.string(from: 5_400) == "1.5 hours")
        #expect(formatter.string(from: 7_200) == "2 hours")
    }

    @Test func groupContainers() {
        #expect(FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: "group.app")?.path.hasSuffix("group.app") == true)
    }
    #endif
    @Test func byteCounts() {
        func file(_ count: Int64) -> String { ByteCountFormatter.string(fromByteCount: count, countStyle: .file) }
        #expect(file(0) == "Zero KB")
        #expect(file(1) == "1 byte")
        #expect(file(999) == "999 bytes")
        #expect(file(1_000) == "1 KB")
        #expect(file(1_500_000) == "1.5 MB")
        #expect(file(2_000_000_000) == "2 GB")
        #expect(file(1_234_567_890) == "1.23 GB")
        #expect(ByteCountFormatter.string(fromByteCount: 1_048_576, countStyle: .memory) == "1 MB")
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = .useMB
        formatter.countStyle = .decimal
        #expect(formatter.string(fromByteCount: 1_500_000) == "1.5 MB")
    }

    @Test func nsStringNumbers() {
        func string(_ text: String) -> NSString { NSString(string: text) }
        #expect(string("12.5 kg").doubleValue == 12.5)
        #expect(string("  -3e2xyz").doubleValue == -300)
        #expect(string(".5").doubleValue == 0.5)
        #expect(string("abc").doubleValue == 0)
        #expect(string("42abc").integerValue == 42)
        #expect(string("-7.9").intValue == -7)
        #expect(string("YES").boolValue && string("007").boolValue && !string("0").boolValue && !string("no").boolValue)
    }

    @Test func currentCalendarAndTemporaryDirectory() {
        #expect(NSCalendar.current.identifier == Calendar.current.identifier)
        #expect(NSTemporaryDirectory().hasSuffix("/"))
    }
}

// Measurement formatting (WebFoundationFormats/MeasurementFormats.swift): CriticalMaps' road
// distances, OscarWeather's unit symbols and Mlem's response times. Linux's Foundation has no
// measurement format style or working MeasurementFormatter, so these hold on macOS and wasm.
#if !os(Linux)
@Suite struct MeasurementFormatTests {
    @Test func providedUnitsInEachWidth() {
        let distance = Measurement(value: 5, unit: UnitLength.kilometers)
        #expect(distance.formatted(.measurement(width: .abbreviated, usage: .asProvided).locale(english)) == "5 km")
        #expect(distance.formatted(.measurement(width: .wide, usage: .asProvided).locale(english)) == "5 kilometers")
        #expect(distance.formatted(.measurement(width: .narrow, usage: .asProvided).locale(english)) == "5km")
        #expect(Measurement(value: 1, unit: UnitLength.kilometers).formatted(.measurement(width: .wide, usage: .asProvided).locale(english)) == "1 kilometer")
        let warm = Measurement(value: 20, unit: UnitTemperature.celsius)
        #expect(warm.formatted(.measurement(width: .abbreviated, usage: .asProvided).locale(english)) == "20°C")
        #expect(warm.formatted(.measurement(width: .wide, usage: .asProvided).locale(english)) == "20 degrees Celsius")
        let scrolled = Measurement(value: 1234.4, unit: UnitLength.meters)
        #expect(scrolled.formatted(.measurement(width: .abbreviated, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(0))).locale(english)) == "1,234 m")
    }

    @Test func usagesConvertToTheLocalesUnits() {
        // Apple's own examples for the format style.
        let trip = Measurement(value: 100, unit: UnitLength.kilometers)
        #expect(trip.formatted(.measurement(width: .wide, usage: .road).locale(english)) == "62 miles")
        let fever = Measurement(value: 38, unit: UnitTemperature.celsius)
        #expect(fever.formatted(.measurement(width: .wide, usage: .weather, numberFormatStyle: .number.precision(.fractionLength(1))).locale(english)) == "100.4 degrees Fahrenheit")
        #expect(Measurement(value: 5, unit: UnitLength.kilometers).formatted(.measurement(width: .abbreviated, usage: .road).locale(Locale(identifier: "de_DE"))) == "5 km")
    }

    /// Foundation's fuel-efficiency, electrical, light, concentration and dispersion units convert
    /// by its factors (miles per gallon through its reciprocal).
    @Test func theOtherDimensionsConvert() {
        let mpg = Measurement(value: 30, unit: UnitFuelEfficiency.milesPerGallon)
        #expect(abs(mpg.converted(to: .litersPer100Kilometers).value - 7.8405) < 0.001)
        #expect(abs(mpg.converted(to: .milesPerImperialGallon).value - 36.028) < 0.01)
        #expect(Measurement(value: 2, unit: UnitElectricCharge.ampereHours).converted(to: .coulombs).value == 7200)
        #expect(Measurement(value: 1500, unit: UnitElectricCurrent.milliamperes).converted(to: .amperes).value == 1.5)
        #expect(Measurement(value: 3, unit: UnitElectricPotentialDifference.kilovolts).converted(to: .volts).value == 3000)
        #expect(Measurement(value: 4.7, unit: UnitElectricResistance.kiloohms).converted(to: .ohms).value == 4700)
        #expect(Measurement(value: 90, unit: UnitConcentrationMass.milligramsPerDeciliter).converted(to: .gramsPerLiter).value == 0.9)
        #expect(UnitIlluminance.baseUnit() == .lux && UnitDispersion.baseUnit() == .partsPerMillion)
    }

    #if os(WASI)
    /// Areas and fuel efficiency in the locale's system, by CLDR's unit preferences.
    @Test func areasAndFuelEfficiencyConvertToTheLocalesUnits() {
        let plot = Measurement(value: 5000, unit: UnitArea.squareMeters)
        #expect(plot.formatted(.measurement(width: .wide, usage: .general).locale(english)) == "1.2 acres")
        let field = Measurement(value: 50_000, unit: UnitArea.squareMeters)
        #expect(field.formatted(.measurement(width: .abbreviated, usage: .general).locale(Locale(identifier: "en_DE"))) == "5 ha")
        #expect(field.formatted(.measurement(width: .wide, usage: .general).locale(english)) == "12 acres")
        let economy = Measurement(value: 8, unit: UnitFuelEfficiency.litersPer100Kilometers)
        #expect(economy.formatted(.measurement(width: .wide, usage: .general).locale(english)) == "29 miles per gallon")
        #expect(economy.formatted(.measurement(width: .abbreviated, usage: .general).locale(Locale(identifier: "en_GB"))) == "35 mpg")
        #expect(Measurement(value: 6, unit: UnitElectricPotentialDifference.volts).formatted(.measurement(width: .wide).locale(english)) == "6 volts")
    }
    #endif

    // OscarWeather picks its display units with `UnitTemperature(forLocale:)` and the rest.
    @Test func unitsForALocaleAndUsage() {
        let us = Locale(identifier: "en_US"), de = Locale(identifier: "de_DE"), gb = Locale(identifier: "en_GB")
        #expect(UnitTemperature(forLocale: us) == .fahrenheit)
        #expect(UnitTemperature(forLocale: de) == .celsius)
        #expect(UnitSpeed(forLocale: us, usage: .wind) == .milesPerHour)
        #expect(UnitSpeed(forLocale: de, usage: .wind) == .kilometersPerHour)
        #expect(UnitLength(forLocale: us, usage: .road) == .miles)
        #expect(UnitLength(forLocale: de, usage: .road) == .kilometers)
        #expect(UnitLength(forLocale: gb, usage: .road) == .miles)
        #expect(UnitLength(forLocale: us, usage: .rainfall) == .inches)
        #expect(UnitLength(forLocale: de, usage: .rainfall) == .millimeters)
        #expect(UnitPressure(forLocale: us, usage: .barometric) == .inchesOfMercury)
        #expect(UnitPressure(forLocale: de, usage: .barometric) == .hectopascals)
    }

    @Test func signStrategies() {
        let english = Locale(identifier: "en_US")
        #expect(1.5.formatted(.number.sign(strategy: .always()).locale(english)) == "+1.5")
        #expect((-1.5).formatted(.number.sign(strategy: .always()).locale(english)) == "-1.5")
        #expect(0.0.formatted(.number.sign(strategy: .always()).locale(english)) == "+0")
        #expect(0.0.formatted(.number.sign(strategy: .always(includingZero: false)).locale(english)) == "0")
        #expect((-1.5).formatted(.number.sign(strategy: .never).locale(english)) == "1.5")
        #expect(2.25.formatted(.number.precision(.fractionLength(1)).sign(strategy: .always(includingZero: false)).locale(english)) == "+2.2")
        #expect(5.formatted(.number.sign(strategy: .always()).locale(english)) == "+5")
        #expect(0.25.formatted(.percent.sign(strategy: .always()).locale(english)) == "+25%")
    }

    @Test func theAttributedFormMarksTheUnit() {
        let text = Measurement(value: 1, unit: UnitLength.kilometers).formatted(.measurement(width: .abbreviated, usage: .asProvided).locale(english).attributed)
        let unit = text.runs.filter { $0.measurement == .unit }.map { String(text[$0.range].characters) }.joined()
        let value = text.runs.filter { $0.measurement == .value }.map { String(text[$0.range].characters) }.joined()
        #expect(unit == "km" && value == "1")
        #expect(String(text.characters) == "1 km")
    }

    @Test func measurementFormatterUsesTheProvidedUnit() {
        let formatter = MeasurementFormatter()
        formatter.locale = english
        formatter.unitOptions = .providedUnit
        formatter.unitStyle = .short
        let latency = Measurement(value: 250, unit: UnitDuration.milliseconds)
        // Swift 6.4.4's swiftpm-testing-helper, the process these tests run in on macOS, is linked
        // against the macOS 14 SDK (6.3.3's was 15.2), and Foundation keeps its older answers for
        // such a process: sub-second durations are "250 ms" at every width. A program linked
        // against a current SDK gets the widths below, which is what the stand-in gives.
        formatter.unitStyle = .long
        let hostFormatsSubSeconds = formatter.string(from: UnitDuration.milliseconds) != "ms"
        formatter.unitStyle = .short
        if hostFormatsSubSeconds { #expect(formatter.string(from: latency) == "250ms") }
        formatter.unitStyle = .medium
        #expect(formatter.string(from: latency) == "250 ms")
        formatter.unitStyle = .long
        if hostFormatsSubSeconds { #expect(formatter.string(from: latency) == "250 milliseconds") }
    }

    @Test func measurementFormatterRoundsToThreeDigitsByDefault() {
        let formatter = MeasurementFormatter()
        formatter.locale = english
        formatter.unitOptions = .providedUnit
        #expect(formatter.numberFormatter != nil)
        let length = Measurement(value: 12.3456, unit: UnitLength.meters)
        #expect(formatter.string(from: length) == "12.346 m")
        #expect(formatter.string(for: length) == "12.346 m")
        // A replacement number formatter's digit limits are used.
        let oneDigit = NumberFormatter()
        oneDigit.numberStyle = .decimal
        oneDigit.maximumFractionDigits = 1
        formatter.numberFormatter = oneDigit
        #expect(formatter.string(from: length) == "12.3 m")
    }

    /// A formatter's currency symbols (Dime lists them to match search text).
    @Test func numberFormatterNamesItsCurrency() {
        let formatter = NumberFormatter()
        formatter.locale = english
        formatter.numberStyle = .currency
        formatter.currencyCode = "EUR"
        #expect(formatter.currencySymbol == "€")
        #expect(formatter.internationalCurrencySymbol == "EUR")
        formatter.currencyCode = "USD"
        #expect(formatter.currencySymbol == "$")
        #expect(formatter.internationalCurrencySymbol == "USD")
        formatter.currencyCode = "CHF"
        #expect(formatter.currencySymbol == "CHF")
    }
}
#endif

#if os(WASI)
// Length, mass and energy formatters (WebFoundationFormats' QuantityFormatters.swift).
/// The older length, mass and energy formatters.
@Suite struct WasmQuantityFormatterTests {
    private static let us = Locale(identifier: "en_US"), uk = Locale(identifier: "en_GB")

    @Test func lengths() {
        let formatter = LengthFormatter()
        formatter.locale = Self.us
        #expect(formatter.string(fromValue: 5, unit: .kilometer) == "5 km")
        #expect(formatter.unitString(fromValue: 5, unit: .kilometer) == "km")
        formatter.unitStyle = .long
        #expect(formatter.string(fromValue: 5, unit: .kilometer) == "5 kilometers")
        #expect(formatter.string(fromValue: 1, unit: .mile) == "1 mile")
        formatter.unitStyle = .short
        #expect(formatter.string(fromValue: 5, unit: .kilometer) == "5km")
        formatter.unitStyle = .medium
        #expect(formatter.string(fromMeters: 5000) == "3.107 mi")
        var used = LengthFormatter.Unit.meter
        #expect(formatter.unitString(fromMeters: 5000, usedUnit: &used) == "mi" && used == .mile)
        formatter.isForPersonHeightUse = true
        #expect(formatter.string(fromMeters: 1.75) == "5 ft, 9 in")
        formatter.isForPersonHeightUse = false
        formatter.locale = Self.uk
        #expect(formatter.string(fromMeters: 1500) == "1.5 km")
        #expect(formatter.string(fromMeters: 0.5) == "50 cm")
    }

    @Test func masses() {
        let formatter = MassFormatter()
        formatter.locale = Self.us
        #expect(formatter.string(fromValue: 70, unit: .kilogram) == "70 kg")
        #expect(formatter.string(fromKilograms: 70) == "154.324 lb")
        formatter.locale = Self.uk
        #expect(formatter.string(fromKilograms: 0.25) == "250 g")
    }

    @Test func energies() {
        let formatter = EnergyFormatter()
        formatter.locale = Self.us
        #expect(formatter.string(fromValue: 2, unit: .kilojoule) == "2 kJ")
        #expect(formatter.string(fromJoules: 500) == "500 J")
        formatter.isForFoodEnergyUse = true
        #expect(formatter.string(fromJoules: 1_046_000) == "250 Cal")
        formatter.unitStyle = .long
        #expect(formatter.string(fromValue: 250, unit: .kilocalorie) == "250 Calories")
    }
}
#endif

#if canImport(Darwin)
/// Foundation's ranges across days with times: each end written whole, as the single date is,
/// the text WasmFoundationTests holds the wasm formatter to.
@Suite struct AppleDateRangeTests {
    @Test func rangesAcrossDaysKeepEachEndWhole() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "GMT")!
        let ten = Date(timeIntervalSince1970: 1_767_434_400)   // 2026-01-03 10:00Z
        let formatter = DateIntervalFormatter()
        formatter.locale = Locale(identifier: "en_US")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        #expect(formatter.string(from: ten, to: ten.addingTimeInterval(86_400 + 3600)) == "Jan 3, 2026 at 10:00\u{202F}AM\u{2009}–\u{2009}Jan 4, 2026 at 11:00\u{202F}AM")
        #expect(formatter.string(from: ten, to: ten.addingTimeInterval(400 * 86_400)) == "Jan 3, 2026 at 10:00\u{202F}AM\u{2009}–\u{2009}Feb 7, 2027 at 10:00\u{202F}AM")
        formatter.dateStyle = .short
        #expect(formatter.string(from: ten, to: ten.addingTimeInterval(40 * 86_400)) == "1/3/26, 10:00\u{202F}AM\u{2009}–\u{2009}2/12/26, 10:00\u{202F}AM")
        var dated = Date.IntervalFormatStyle(calendar: calendar, timeZone: calendar.timeZone).day().month(.abbreviated).year().hour().minute()
        dated.locale = Locale(identifier: "en_US")
        #expect((ten..<ten.addingTimeInterval(86_400 + 5 * 3600)).formatted(dated) == "Jan 3, 2026 at 10:00\u{202F}AM\u{2009}–\u{2009}Jan 4, 2026 at 3:00\u{202F}PM")
    }
}

/// What Apple's length, mass and energy formatters choose for a value in meters, kilograms or
/// joules in four locales, printed as QPROBE lines so that the wasm formatters' unit thresholds
/// can be set to Apple's (QuantityFormatters.swift says they are not yet measured).
@Suite struct AppleQuantityFormatterProbe {
    @Test func printApplesChoices() {
        let locales = ["en_US", "en_GB", "de_DE", "fr_FR"]
        let meters: [Double] = [0.005, 0.01, 0.05, 0.1, 0.3, 0.5, 0.9, 0.99, 1, 1.5, 10, 100, 160, 161, 500, 999, 1000, 1500, 5000, 16_093]
        let kilograms: [Double] = [0.001, 0.01, 0.1, 0.25, 0.45, 0.46, 0.5, 0.99, 1, 5, 70, 1000, 2000]
        let joules: [Double] = [1, 500, 999, 1000, 4184, 10_000, 1_046_000]
        for identifier in locales {
            let locale = Locale(identifier: identifier)
            for style in [Formatter.UnitStyle.medium, .long] {
                let length = LengthFormatter()
                length.numberFormatter.locale = locale
                length.unitStyle = style
                for value in meters { print("QPROBE length \(identifier) \(style.rawValue) \(value) => \(length.string(fromMeters: value))") }
                length.isForPersonHeightUse = true
                for value in [0.5, 1.0, 1.75, 2.1] { print("QPROBE height \(identifier) \(style.rawValue) \(value) => \(length.string(fromMeters: value))") }
                let mass = MassFormatter()
                mass.numberFormatter.locale = locale
                mass.unitStyle = style
                for value in kilograms { print("QPROBE mass \(identifier) \(style.rawValue) \(value) => \(mass.string(fromKilograms: value))") }
                mass.isForPersonMassUse = true
                for value in [3.5, 70.0] { print("QPROBE personmass \(identifier) \(style.rawValue) \(value) => \(mass.string(fromKilograms: value))") }
                let energy = EnergyFormatter()
                energy.numberFormatter.locale = locale
                energy.unitStyle = style
                for value in joules { print("QPROBE energy \(identifier) \(style.rawValue) \(value) => \(energy.string(fromJoules: value))") }
                energy.isForFoodEnergyUse = true
                for value in [4184.0, 1_046_000] { print("QPROBE food \(identifier) \(style.rawValue) \(value) => \(energy.string(fromJoules: value))") }
            }
        }
        // The ISO lists, which the wasm Locale gives as ICU 74 lists them (ISOCodesTests compares).
        let languages = Locale.LanguageCode.isoLanguageCodes.map(\.identifier)
        print("LPROBE languages \(languages.count) two-letter \(languages.filter { $0.count == 2 }.count) others \(languages.filter { $0.count != 2 }.joined(separator: ","))")
        let regions = Locale.Region.isoRegions.map(\.identifier)
        print("LPROBE regions \(regions.count) others \(regions.filter { $0.count != 2 }.joined(separator: ","))")
        // Date ranges across days, months and years with times, which the wasm formatter writes
        // with each end whole.
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "GMT")!
        let ten = Date(timeIntervalSince1970: 1_767_434_400)   // 2026-01-03 10:00Z
        let ends: [(String, Date)] = [("next day", ten.addingTimeInterval(86_400 + 3600)), ("next month", ten.addingTimeInterval(40 * 86_400)),
                                      ("next year", ten.addingTimeInterval(400 * 86_400)), ("next day PM", ten.addingTimeInterval(86_400 + 5 * 3600))]
        let interval = DateIntervalFormatter()
        interval.locale = Locale(identifier: "en_US")
        interval.calendar = calendar
        interval.timeZone = calendar.timeZone
        for (dateStyle, timeStyle) in [(DateIntervalFormatter.Style.medium, DateIntervalFormatter.Style.short), (.short, .short), (.long, .short), (.medium, .medium)] {
            interval.dateStyle = dateStyle
            interval.timeStyle = timeStyle
            for (name, end) in ends { print("DPROBE formatter \(dateStyle.rawValue)/\(timeStyle.rawValue) \(name) => \(interval.string(from: ten, to: end).debugDescription)") }
        }
        var style = Date.IntervalFormatStyle(calendar: calendar, timeZone: calendar.timeZone).day().month(.abbreviated).year().hour().minute()
        style.locale = Locale(identifier: "en_US")
        for (name, end) in ends { print("DPROBE style \(name) => \((ten..<end).formatted(style).debugDescription)") }
        #expect(Bool(true))
    }
}
#endif
