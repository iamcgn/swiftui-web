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
        // macOS 26's locale data groups Swiss German with an ASCII apostrophe; earlier releases,
        // and the wasm table, with a right single quotation mark.
        if #available(macOS 26, *) {
            #expect(both("de_CH") == [".", "'"])
        } else {
            #expect(both("de_CH") == [".", "\u{2019}"])
        }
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
        #expect(both("it_CH") == [".", "\u{2019}"])
        #expect(both("rm_CH") == [".", "\u{2019}"])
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
    #endif

    #if os(WASI)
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
