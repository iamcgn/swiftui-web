// The wasm parsers' cores against what Apple's Foundation reads (#1056 to #1059). The
// expected values are Apple's, from the reports: macOS 27.0.1, en_US_POSIX or en_US, GMT.
import Testing
import Foundation
@testable import WebFoundation

@Suite struct FoundationParsingParityTests {
    static let math = _CalendarMath(offset: 0)

    /// The instant a strict formatter reads, nil when it refuses the text.
    func strict(_ text: String, _ pattern: String) -> Double? {
        guard let fields = _DatePattern.parse(text, pattern: pattern), fields.isValid(in: Self.math) else { return nil }
        return fields.time(in: Self.math)
    }

    /// #1056: a formatter that isn't lenient refuses impossible dates and times.
    @Test func aStrictFormatterRefusesImpossibleDates() {
        let pattern = "yyyy-MM-dd HH:mm"
        for impossible in ["2023-02-29 12:00", "2024-04-31 12:00", "2024-01-01 25:15", "2024-01-01 12:70", "2024-13-01 00:00", "bad"] {
            #expect(strict(impossible, pattern) == nil, "\(impossible)")
        }
        #expect(strict("2024-02-29 23:59", pattern) == 1_709_251_140)
        #expect(strict("2024-01-01 12:00 PM", "yyyy-MM-dd hh:mm a") == 1_704_110_400)
        #expect(strict("2024-01-01 13:00 PM", "yyyy-MM-dd hh:mm a") == nil)
        // Lenient reading still rolls over, as before.
        #expect(_DatePattern.parse("2023-02-29 12:00", pattern: pattern)?.time(in: Self.math) == 1_677_672_000)
    }

    /// #1057: numeric fields next to each other take their own widths, so a formatter reads
    /// its own `yyyyMMdd` and compact timestamp output.
    @Test func adjacentNumericFieldsReadTheirOwnOutput() {
        #expect(strict("20240229", "yyyyMMdd") == 1_709_164_800)
        #expect(strict("20240229T120000", "yyyyMMdd'T'HHmmss") == 1_709_208_000)
        #expect(strict("2024-02-29T12:00:00", "yyyy-MM-dd'T'HH:mm:ss") == 1_709_208_000)
        #expect(strict("202402", "yyyyMM") == 1_706_745_600)
    }

    /// #1058: an exponent is read, and text around or inside the number is refused.
    @Test func numbersAreReadWhole() {
        let decimal = _NumberFormatting(style: .decimal)
        #expect(decimal.parse("1e3") == 1000)
        #expect(decimal.parse("1.2E3") == 1200)
        #expect(decimal.parse("1,234.5") == 1234.5)
        #expect(decimal.parse("-3.25") == -3.25)
        #expect(decimal.parse(" 12 ") == 12)
        for refused in ["USD12", "12 / 34", "12.5 kg x 2", "abc", "1e", "12-3", "1,2,"] {
            #expect(decimal.parse(refused) == nil, "\(refused)")
        }
        #expect(_NumberFormatting(style: .percent).parse("25%") == 0.25)
        #expect(_NumberFormatting(style: .currency("USD")).parse("$12.50") == 12.5)
        #expect(_NumberFormatting(style: .currency("USD")).parse("-$12.50") == -12.5)
    }

    /// Strictly (a strategy that isn't lenient): whole groups, the style's own symbols, and no
    /// space inside the number but where the style writes one; spaces around are trimmed.
    @Test func strictReadingWantsTheStylesText() {
        let decimal = _NumberFormatting(style: .decimal)
        #expect(decimal.parse("1,234,567.5", strict: true) == 1_234_567.5 && decimal.parse("1234.5", strict: true) == 1234.5)
        #expect(decimal.parse(" 12 ", strict: true) == 12 && decimal.parse("-3.25", strict: true) == -3.25)
        for refused in ["1,23,4", "12,34", "1234,567", "- 5", "25%"] {
            #expect(decimal.parse(refused, strict: true) == nil, "\(refused)")
        }
        #expect(decimal.parse("1,23,4") == 1234 && decimal.parse("- 5") == -5)
        var ungrouped = decimal
        ungrouped.usesGrouping = false
        #expect(ungrouped.parse("1,234", strict: true) == nil && ungrouped.parse("1234", strict: true) == 1234)
        let percent = _NumberFormatting(style: .percent)
        #expect(percent.parse("25%", strict: true) == 0.25 && percent.parse("25", strict: true) == nil && percent.parse("25 %", strict: true) == nil)
        #expect(percent.parse("25") == 0.25)
        let dollars = _NumberFormatting(style: .currency("USD"))
        #expect(dollars.parse("$12.50", strict: true) == 12.5 && dollars.parse("USD 12.50", strict: true) == 12.5)
        #expect(dollars.parse("12.50", strict: true) == nil && dollars.parse("$ 12.50", strict: true) == nil)
        // A locale's own spaced symbol and grouping ("1.234,50 €", "25 %" in German).
        let german = _NumberFormatting(style: .currency("EUR")).localized(Locale(identifier: "de_DE"))
        #expect(german.parse("1.234,50\u{00A0}€", strict: true) == 1234.5 && german.parse("€1.234,50", strict: true) == nil)
        #expect(_NumberFormatting(style: .percent).localized(Locale(identifier: "de_DE")).parse("25\u{00A0}%", strict: true) == 0.25)
    }

    /// #1059: one appended component stays one component and reads back as given.
    @Test func oneComponentStaysOneComponent() {
        let cases = ["a/b": "a%2Fb", "a b": "a%20b", "a?b#c": "a%3Fb%23c", "100%": "100%25", "index": "index"]
        for (component, encoded) in cases {
            #expect(_URLParts.encodedComponent(component) == encoded, "\(component)")
            let reparsed = _URLParts.parse("https://example.invalid/items/" + _URLParts.encodedComponent(component))
            #expect(reparsed?.lastPathComponent == component, "\(component)")
            #expect(reparsed?.query == nil && reparsed?.fragment == nil, "\(component)")
        }
    }
}
