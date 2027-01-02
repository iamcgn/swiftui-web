// Foundation's number format styles and `NumberFormatter` on wasm (decision 0017): `.number`,
// `.percent` and `.currency(code:)` for integers and floating-point values, with precision and
// grouping, and the parse strategies `TextField(_:value:format:)` uses. `_NumberFormatting` is
// the platform-neutral core, held to Foundation's output on macOS by `WebFoundationTests`:
// grouping in threes, up to six fraction digits with trailing zeros dropped (half-even
// rounding), two for a currency, en_US symbols.

#if !os(WASI)
import Foundation
#endif

/// Formats and parses numbers the way Foundation's en_US styles do.
public struct _NumberFormatting: Hashable, Sendable {
    public enum Style: Hashable, Sendable { case decimal, percent, currency(String) }

    public var style: Style
    /// The fraction digits shown: at least `minimumFractionDigits`, at most `maximumFractionDigits`
    /// (nil: Foundation's six for a decimal or percent, the currency's two).
    public var minimumFractionDigits = 0
    public var maximumFractionDigits: Int?
    public var usesGrouping = true
    /// Rounds the shown value to a multiple of the increment first (`rounded(rule:increment:)`;
    /// a percentage's increment is in percent).
    public var roundingIncrement: Double?
    public var roundingRule: FloatingPointRoundingRule = .toNearestOrEven
    /// Significant digits shown instead of fraction digits (`precision(.significantDigits(_:))`):
    /// at least the minimum, at most the maximum (nil: no limit). Nil: fraction digits apply.
    public var minimumSignificantDigits: Int?
    public var maximumSignificantDigits: Int?
    /// The whole digits shown (`precision(.integerLength(_:))`): at least the minimum, padded
    /// with zeros, and at most the maximum, the highest dropped (nil: no limit).
    public var minimumIntegerDigits = 1
    public var maximumIntegerDigits: Int?
    /// A negative value that an increment rounded to zero keeps its sign ("-0"), as ICU writes it.
    private var showsNegativeZero = false
    /// When a sign is shown (`sign(strategy:)`): a minus only (automatic), none, or a plus too,
    /// on zero as well unless `includingZero` is false.
    /// An amount in accounting form puts a negative one in parentheses ("($1.50)"), and with
    /// `always` a plus on a positive one, on zero too unless `includingZero` is false.
    public enum SignDisplay: Hashable, Sendable { case automatic, never, always(includingZero: Bool), accounting(always: Bool, includingZero: Bool) }
    public var signDisplay: SignDisplay = .automatic
    /// How the value is written (`notation(_:)`): plainly, shortened with a magnitude suffix
    /// ("1.2K"), or as a mantissa and power of ten ("1.234E3").
    public enum Notation: Hashable, Sendable { case automatic, compactName, scientific }
    public var notation: Notation = .automatic
    /// The locale's separators (`localized(_:)`): the decimal one and the one between groups.
    public var decimalSeparator = "."
    public var groupingSeparator = ","
    /// The size of the groups after the first three ("12,34,567" in India, where it is 2).
    public var secondaryGroupingSize = 3
    /// The fewest digits before the first separator: Spanish and Polish write "1234" and
    /// "12.345", grouping from five digits on, as Italian does, where it is 2.
    public var minimumGroupingDigits = 1
    /// What follows a percentage's digits ("%", "\u{00A0}%" in German).
    public var percentSuffix = "%"
    /// The minus sign: "-", or U+2212 in Swedish, Norwegian, Finnish and a few others.
    public var minusSign = "-"
    /// Where a currency's symbol goes: before the digits ("$1.50"), before them after a space
    /// ("€ 1,50" in Dutch), or after them after a space ("1,50 €" in German).
    public enum CurrencyPlacement: Hashable, Sendable { case before, beforeSpaced, after }
    public var currencyPlacement = CurrencyPlacement.before
    /// Whether the accounting form puts a negative amount in parentheses, as most locales'
    /// does ("($1.50)", "(1,50 €)" in French); German, Spanish, Italian and Russian write it
    /// with the minus, as their standard form (CLDR's accounting patterns).
    public var accountingUsesParentheses = true
    /// The BCP 47 locale of a language other than English (`localized(_:)`), for the host's
    /// compact names ("1,2 Mio." in German); nil in English.
    public var compactLocale: String?

    /// The host's compact form of a decimal value in a locale (the browser's
    /// Intl.NumberFormat with compact notation): the locale, the value as decimal text, and the
    /// fraction digits asked for (nil: the notation's own rounding); nil when it has none.
    nonisolated(unsafe) package static var hostCompact: ((_ locale: String, _ value: String, _ fractionDigits: ClosedRange<Int>?) -> String?)?

    public init(style: Style = .decimal) { self.style = style }

    /// The style in `locale`'s conventions, from CLDR: its decimal and grouping separators, its
    /// grouping sizes, its minus sign, the space before a percent sign and where a currency's
    /// symbol goes. The symbols themselves are the English ones ("$", "€"), and the compact and
    /// scientific notations keep the English form.
    public func localized(_ locale: Locale) -> _NumberFormatting {
        var copy = self
        #if os(WASI)
        let language = locale.languageCode?.lowercased() ?? "en"
        let region = locale.regionCode?.uppercased()
        #else
        let language = locale.language.languageCode?.identifier.lowercased() ?? "en"
        let region = locale.region?.identifier.uppercased()
        #endif
        let separators = Locale._separators(language, region)
        copy.decimalSeparator = separators.decimal
        copy.groupingSeparator = separators.grouping
        let indic: Set<String> = ["hi", "bn", "te", "ta", "mr", "gu", "kn", "ml", "pa", "or", "as"]
        copy.secondaryGroupingSize = region == "IN" || indic.contains(language) ? 2 : 3
        copy.minimumGroupingDigits = language == "pl" || language == "it" || (language == "es" && (region == nil || region == "ES")) || (language == "pt" && region == "PT") ? 2 : 1
        let typographicMinus: Set<String> = ["sv", "nb", "nn", "no", "fi", "et", "lt", "sl", "eu", "fo", "se"]
        copy.minusSign = typographicMinus.contains(language) ? "\u{2212}" : "-"
        let symbolAfter: Set<String> = ["de", "fr", "es", "it", "sv", "fi", "da", "pl", "cs", "sk", "ru", "uk", "el", "ro", "hu", "bg", "hr", "sl", "et", "lv", "lt"]
        if language == "nl" || (language == "de" && (region == "AT" || region == "CH")) || (language == "pt" && region != "PT") {
            copy.currencyPlacement = .beforeSpaced
        } else if symbolAfter.contains(language) || (language == "pt" && region == "PT") {
            copy.currencyPlacement = .after
        } else {
            copy.currencyPlacement = .before
        }
        switch language {
        case "de", "es", "fr": copy.percentSuffix = "\u{00A0}%"
        default: copy.percentSuffix = "%"
        }
        copy.accountingUsesParentheses = !["de", "es", "it", "ru"].contains(language)
        copy.compactLocale = language == "en" ? nil : language + (region.map { "-" + $0 } ?? "")
        return copy
    }

    private var fractionRange: ClosedRange<Int> {
        switch style {
        case .currency(let code):
            let digits = Self.currencyDigits(code)
            let lower = maximumFractionDigits == nil ? digits : minimumFractionDigits
            return lower...max(lower, maximumFractionDigits ?? digits)
        default:
            // A minimum past the default six (an increment of 0.0000001 asks for seven) raises
            // the maximum with it, as ICU does.
            return minimumFractionDigits...max(minimumFractionDigits, maximumFractionDigits ?? 6)
        }
    }

    static func currencyDigits(_ code: String) -> Int { ["JPY", "KRW", "VND", "CLP", "ISK", "HUF"].contains(code.uppercased()) ? 0 : 2 }

    /// The symbol before the number for a currency, en_US style ("$", "€"; other codes are
    /// written out with a space).
    static func currencySymbol(_ code: String) -> String {
        switch code.uppercased() {
        case "USD": return "$"
        case "EUR": return "€"
        case "GBP": return "£"
        case "JPY": return "¥"
        case "CNY": return "CN¥"
        case "INR": return "₹"
        case "KRW": return "₩"
        case "CAD": return "CA$"
        case "AUD": return "A$"
        case "MXN": return "MX$"
        case "BRL": return "R$"
        default: return code.uppercased() + "\u{00A0}"
        }
    }

    /// The host's symbol for a currency in a locale (the browser's Intl.NumberFormat: "$ US"
    /// in Canadian French, "￥" in Japanese); nil when it has none.
    nonisolated(unsafe) package static var hostCurrencySymbol: ((_ locale: String, _ code: String) -> String?)?

    /// The currency's symbol in the style's language: the host's in a language other than
    /// English (a bare code gets the space the English table gives one), else the English one.
    package func localSymbol(_ code: String, host: ((String, String) -> String?)? = hostCurrencySymbol) -> String {
        guard let locale = compactLocale, let host, let symbol = host(locale, code.uppercased()), !symbol.isEmpty else {
            return Self.currencySymbol(code)
        }
        return symbol.allSatisfy({ $0.isASCII && $0.isLetter }) ? symbol + "\u{00A0}" : symbol
    }

    public func format(_ value: Double) -> String {
        guard value.isFinite else { return value.isNaN ? "NaN" : (value < 0 ? "-∞" : "∞") }
        // Every style takes a notation: a percentage in percent ("1.2K%"), an amount after its
        // currency's symbol ("$1.2K").
        if notation != .automatic {
            var (digits, exponent) = Self.decimalDigits(abs(value))
            if case .percent = style, !digits.isEmpty { exponent += 2 }
            return formatNotation(digits: digits, exponent: exponent, negative: value < 0)
        }
        if let increment = roundingIncrement, increment > 0 {
            let scale: Double = style == .percent ? 100 : 1
            // ICU divides in decimal, so 1.15 is exactly 23 steps of 0.05 (the binary quotient is
            // 22.999999999999996) while 1.999999999 is just under 2 steps of 1.
            let steps = Self.decimalSteps(value, of: increment, percent: style == .percent, rule: roundingRule)
                ?? ((value * scale) / increment).rounded(roundingRule)
            let shown = steps * increment
            var plain = self
            plain.roundingIncrement = nil
            plain.showsNegativeZero = value < 0
            // An increment is ICU's precision, so it takes the place of significant digits
            // (Foundation's skeleton puts the increment after them, and the last one counts).
            plain.minimumSignificantDigits = nil
            plain.maximumSignificantDigits = nil
            // The rule was applied to the increment; the digits that are left round to nearest.
            plain.roundingRule = .toNearestOrEven
            // ICU shows as many fraction digits as the increment has, so 7 in quarters is "7.00".
            let (stepDigits, stepExponent) = Self.decimalDigits(increment)
            let stepFraction = max(0, stepDigits.count - stepExponent)
            plain.minimumFractionDigits = min(max(minimumFractionDigits, stepFraction), maximumFractionDigits ?? .max)
            return plain.format(shown / scale)
        }
        if let minimum = minimumSignificantDigits { return formatSignificant(value, minimum: minimum, maximum: maximumSignificantDigits) }
        // ICU rounds the shortest decimal representation (2.675 → "2.68"), not the binary value.
        var (digits, exponent) = Self.decimalDigits(abs(value))
        if case .percent = style { exponent += 2 }
        return formatFraction(digits: digits, exponent: exponent, negative: value < 0 || (showsNegativeZero && value == 0))
    }

    /// Decimal digits `0.d₁d₂… × 10^exponent` (already in percent for a percentage) at the
    /// style's fraction digits.
    private func formatFraction(digits: [UInt8], exponent: Int, negative isNegative: Bool) -> String {
        let range = fractionRange
        var integer: [UInt8] = exponent > 0 ? Array(digits.prefix(exponent)) : []
        while integer.count < max(0, exponent) { integer.append(0) }
        var fraction: [UInt8] = exponent < 0 ? Array(repeating: 0, count: -exponent) : []
        if exponent < digits.count { fraction += digits[max(0, exponent)...] }
        if fraction.count > range.upperBound {
            let next = fraction[range.upperBound]
            let restNonZero = fraction[(range.upperBound + 1)...].contains { $0 != 0 }
            fraction.removeSubrange(range.upperBound...)
            let lastKept = range.upperBound > 0 ? fraction[range.upperBound - 1] : (integer.last ?? 0)
            if Self.roundsUp(next: next, restNonZero: restNonZero, lastKept: lastKept, rule: roundingRule, negative: isNegative) {
                Self.increment(&integer, &fraction)
            }
        }
        while fraction.count > range.lowerBound, fraction.last == 0 { fraction.removeLast() }
        while fraction.count < range.lowerBound { fraction.append(0) }
        while integer.count > 1, integer.first == 0 { integer.removeFirst() }
        var integerPart = integerLength(integer.isEmpty ? "0" : integer.map { String($0) }.joined(), beforeFraction: !fraction.isEmpty)
        if usesGrouping { integerPart = grouped(integerPart) }
        let negative = isNegative && (showsNegativeZero || integer.contains { $0 != 0 } || fraction.contains { $0 != 0 })
        return assemble(integer: integerPart, fraction: fraction.map { String($0) }.joined(), negative: negative)
    }

    /// Whether no precision or rounding was asked for, so a notation's own default applies.
    private var hasDefaultPrecision: Bool {
        minimumFractionDigits == 0 && maximumFractionDigits == nil && minimumSignificantDigits == nil
            && maximumSignificantDigits == nil && roundingIncrement == nil
    }

    /// Decimal digits `0.d₁d₂… × 10^exponent` in the style's notation, worked on the digits so an
    /// integer past 2^53 keeps every one (issue 558).
    private func formatNotation(digits: [UInt8], exponent: Int, negative: Bool) -> String {
        if notation == .compactName, let text = compactThroughHost(digits: digits, exponent: exponent, negative: negative) { return text }
        // The notations keep their English form in every locale, unless the host writes them.
        if decimalSeparator != "." || groupingSeparator != "," || percentSuffix != "%" || minusSign != "-"
            || secondaryGroupingSize != 3 || minimumGroupingDigits != 1 {
            var english = self
            english.decimalSeparator = "."
            english.groupingSeparator = ","
            english.percentSuffix = "%"
            english.minusSign = "-"
            english.secondaryGroupingSize = 3
            english.minimumGroupingDigits = 1
            return english.formatNotation(digits: digits, exponent: exponent, negative: negative)
        }
        switch notation {
        case .automatic: return formatPlain(digits: digits, exponent: exponent, negative: negative)
        case .compactName: return formatCompact(digits: digits, exponent: exponent, negative: negative)
        case .scientific: return formatScientific(digits: digits, exponent: exponent, negative: negative)
        }
    }

    /// The digits at the style's precision, with no notation.
    private func formatPlain(digits: [UInt8], exponent: Int, negative: Bool) -> String {
        var plain = self
        plain.notation = .automatic
        if let increment = roundingIncrement, increment > 0 {
            // An increment rounds a Double, as the plain style does.
            var text = digits.isEmpty ? "0" : "0." + digits.map { String($0) }.joined()
            text += "e" + String(exponent)
            let value = (Double(text) ?? 0) * (negative ? -1 : 1)
            // The digits of a percentage are already in percent; the plain style scales again.
            if case .percent = style { return plain.format(value / 100) }
            return plain.format(value)
        }
        if let minimum = minimumSignificantDigits {
            return plain.formatSignificant(digits: digits, exponent: exponent, negative: negative, minimum: minimum, maximum: maximumSignificantDigits)
        }
        return plain.formatFraction(digits: digits, exponent: exponent, negative: negative)
    }

    /// The value in en_US compact notation: divided by the largest of a thousand, a million, a
    /// billion and a trillion it reaches, with K, M, B or T after it. Without a precision, ICU
    /// keeps two significant digits but never drops a whole digit ("1.2K", "12K", "123K"); a
    /// value that rounds up to a thousand of one unit is written in the next ("1M").
    /// A decimal value's compact form in a language other than English, from the host: with the
    /// notation's own rounding or fraction digits, and the sign shown only when negative.
    package func compactThroughHost(digits: [UInt8], exponent: Int, negative: Bool,
                                    host: ((String, String, ClosedRange<Int>?) -> String?)? = hostCompact) -> String? {
        guard let locale = compactLocale, let host, style == .decimal, signDisplay == .automatic, usesGrouping,
              roundingIncrement == nil, minimumSignificantDigits == nil, maximumSignificantDigits == nil else { return nil }
        let fractions: ClosedRange<Int>? = hasDefaultPrecision ? nil : minimumFractionDigits...max(minimumFractionDigits, maximumFractionDigits ?? 6)
        let value = digits.isEmpty ? "0" : (negative ? "-" : "") + "0." + digits.map { String($0) }.joined() + "e" + String(exponent)
        return host(locale, value, fractions)
    }

    private func formatCompact(digits: [UInt8], exponent: Int, negative: Bool) -> String {
        let suffixes = ["", "K", "M", "B", "T"]
        // Whole digits: the exponent of a value at least 1 (1000 is 0.1 × 10^4).
        var index = digits.isEmpty ? 0 : min(suffixes.count - 1, max(0, (exponent - 1) / 3))
        while true {
            let scaled = exponent - 3 * index
            var shown = self
            if hasDefaultPrecision {
                if !digits.isEmpty, scaled >= 2 {
                    shown.maximumFractionDigits = 0
                } else {
                    shown.minimumSignificantDigits = 1
                    shown.maximumSignificantDigits = 2
                }
            }
            var text = shown.formatPlain(digits: digits, exponent: scaled, negative: negative)
            if index < suffixes.count - 1, Self.shownWholeDigits(text) > 3 { index += 1; continue }
            // ICU's compact form keeps the minus on a negative value that rounds to zero ("-0").
            if negative, !digits.isEmpty, signDisplay == .automatic, text.first != "-" { text = "-" + text }
            // An accounting amount with a magnitude suffix takes a minus, not parentheses, as
            // Foundation writes it ("-$1.2K"); one with no suffix keeps them ("($500)").
            if !suffixes[index].isEmpty, text.hasPrefix("("), text.hasSuffix(")") { text = "-" + text.dropFirst().dropLast() }
            return appendingToNumber(text, suffixes[index])
        }
    }

    /// The value as a mantissa from 1 up to 10 and its power of ten, en_US style ("1.234E3",
    /// "1.5E-3", "0E0"); the mantissa follows the style's precision, six fraction digits at most
    /// by default, and is never grouped.
    private func formatScientific(digits: [UInt8], exponent: Int, negative: Bool) -> String {
        var plain = self
        plain.usesGrouping = false
        guard !digits.isEmpty else { return plain.formatPlain(digits: [], exponent: 0, negative: false) + "E0" }
        var text = plain.formatPlain(digits: digits, exponent: 1, negative: negative)
        var power = exponent - 1
        if Self.shownWholeDigits(text) > 1 {
            // 9.9999999 rounds to "10": write it as the next power instead.
            power += 1
            text = plain.formatPlain(digits: digits, exponent: 0, negative: negative)
        }
        return appendingToNumber(text, "E" + String(power))
    }

    /// `suffix` right after the number's digits: before a percent sign, at the end otherwise
    /// (a currency's symbol comes first in en_US).
    private func appendingToNumber(_ text: String, _ suffix: String) -> String {
        if case .percent = style, text.hasSuffix("%") { return String(text.dropLast()) + suffix + "%" }
        // Inside an accounting amount's parentheses ("($1.23E3)").
        if text.hasPrefix("("), text.hasSuffix(")") { return String(text.dropLast()) + suffix + ")" }
        return text + suffix
    }

    /// How many whole digits a formatted text shows (grouping, signs and suffixes ignored).
    private static func shownWholeDigits(_ text: String) -> Int {
        var count = 0
        for character in text {
            if character == "." { break }
            if character.isNumber { count += 1 }
        }
        return count
    }

    /// Whether dropping digits from `next` on (the rest non-zero or not) rounds the last kept
    /// digit up under the rule, for a value of that sign.
    private static func roundsUp(next: UInt8, restNonZero: Bool, lastKept: UInt8, rule: FloatingPointRoundingRule,
                                 negative: Bool) -> Bool {
        let dropped = next != 0 || restNonZero
        switch rule {
        case .toNearestOrAwayFromZero: return next >= 5
        case .up: return dropped && !negative
        case .down: return dropped && negative
        case .towardZero: return false
        case .awayFromZero: return dropped
        default: return next > 5 || (next == 5 && (restNonZero || lastKept % 2 == 1))
        }
    }

    /// The value at significant digits, as ICU writes it: rounded to at most `maximum` of them
    /// (whole digits too, so 12345 at three is "12,300"), then padded with fraction zeros to
    /// `minimum` (0.5 at three is "0.500"); no fraction limit of its own.
    private func formatSignificant(_ value: Double, minimum: Int, maximum: Int?) -> String {
        var (digits, exponent) = Self.decimalDigits(abs(value))
        if case .percent = style { exponent += 2 }
        return formatSignificant(digits: digits, exponent: exponent, negative: value < 0, minimum: minimum, maximum: maximum)
    }

    /// The same for decimal digits `0.d₁d₂… × 10^exponent` (no leading or trailing zeros; none
    /// for zero), so an integer keeps every digit (`Int64.max` at nineteen is exact, issue 231).
    private func formatSignificant(digits: [UInt8], exponent: Int, negative: Bool, minimum: Int, maximum: Int?) -> String {
        var digits = digits, exponent = exponent
        if let maximum, digits.count > max(maximum, 1) {
            let keep = max(maximum, 1)
            let next = digits[keep]
            let restNonZero = digits[(keep + 1)...].contains { $0 != 0 }
            let lastKept = digits[keep - 1]
            digits.removeSubrange(keep...)
            if Self.roundsUp(next: next, restNonZero: restNonZero, lastKept: lastKept, rule: roundingRule, negative: negative) {
                var index = digits.count - 1
                while index >= 0, digits[index] == 9 { digits[index] = 0; index -= 1 }
                if index >= 0 { digits[index] += 1 } else { digits.insert(1, at: 0); exponent += 1 }
            }
            while let last = digits.last, last == 0 { digits.removeLast() }
        }
        // Zero has no digits to place: it is "0" whatever the exponent (a percentage's included).
        if digits.isEmpty { exponent = 0 }
        var integer: [UInt8] = exponent > 0 ? Array(digits.prefix(exponent)) : []
        while integer.count < max(0, exponent) { integer.append(0) }
        var fraction: [UInt8] = []
        if !digits.isEmpty {
            if exponent < 0 { fraction = Array(repeating: 0, count: -exponent) }
            if exponent < digits.count { fraction += digits[max(0, exponent)...] }
        }
        // Zero shows one significant digit, its "0".
        var shown = digits.isEmpty ? 1 : (exponent > 0 ? integer.count + fraction.count : fraction.count + exponent)
        while shown < minimum { fraction.append(0); shown += 1 }
        var integerPart = integerLength(integer.isEmpty ? "0" : integer.map { String($0) }.joined(), beforeFraction: !fraction.isEmpty)
        if usesGrouping { integerPart = grouped(integerPart) }
        return assemble(integer: integerPart, fraction: fraction.map { String($0) }.joined(), negative: negative && !digits.isEmpty)
    }

    /// How many whole increments `value` (in percent when `percent`) rounds to under the rule,
    /// worked in decimal from each number's shortest digits, as ICU does. Nil when the digits don't
    /// fit in 64-bit integers.
    static func decimalSteps(_ value: Double, of increment: Double, percent: Bool,
                             rule: FloatingPointRoundingRule) -> Double? {
        func whole(_ digits: [UInt8]) -> Int64? {
            var result: Int64 = 0
            for digit in digits {
                let (times, o1) = result.multipliedReportingOverflow(by: 10)
                let (plus, o2) = times.addingReportingOverflow(Int64(digit))
                if o1 || o2 { return nil }
                result = plus
            }
            return result
        }
        func scaled(_ number: Int64, _ power: Int) -> Int64? {
            var result = number
            for _ in 0..<power {
                let (times, overflow) = result.multipliedReportingOverflow(by: 10)
                if overflow { return nil }
                result = times
            }
            return result
        }
        let (valueDigits, valueExponent) = decimalDigits(abs(value))
        let (stepDigits, stepExponent) = decimalDigits(increment)
        if valueDigits.isEmpty { return 0 }
        guard !stepDigits.isEmpty, let v = whole(valueDigits), let i = whole(stepDigits) else { return nil }
        // value = v × 10^(valueExponent − its digit count), and likewise the increment.
        let power = (valueExponent - valueDigits.count + (percent ? 2 : 0)) - (stepExponent - stepDigits.count)
        guard let numerator = power >= 0 ? scaled(v, power) : v,
              let denominator = power >= 0 ? i : scaled(i, -power) else { return nil }
        var quotient = numerator / denominator
        let remainder = numerator % denominator
        let negative = value < 0
        if remainder != 0 {
            let twice = remainder.multipliedReportingOverflow(by: 2)
            let half = twice.overflow ? 1 : (twice.partialValue < denominator ? -1 : (twice.partialValue == denominator ? 0 : 1))
            switch rule {
            case .toNearestOrAwayFromZero: if half >= 0 { quotient += 1 }
            case .up: if !negative { quotient += 1 }
            case .down: if negative { quotient += 1 }
            case .towardZero: break
            case .awayFromZero: quotient += 1
            default: if half > 0 || (half == 0 && quotient % 2 == 1) { quotient += 1 }
            }
        }
        return negative ? -Double(quotient) : Double(quotient)
    }

    /// Adds one unit in the last fraction place, carrying into the whole part.
    private static func increment(_ integer: inout [UInt8], _ fraction: inout [UInt8]) {
        var index = fraction.count - 1
        while index >= 0 {
            if fraction[index] < 9 { fraction[index] += 1; return }
            fraction[index] = 0
            index -= 1
        }
        index = integer.count - 1
        while index >= 0 {
            if integer[index] < 9 { integer[index] += 1; return }
            integer[index] = 0
            index -= 1
        }
        integer.insert(1, at: 0)
    }

    /// The shortest decimal digits of a finite, non-negative value, as `0.d₁d₂… × 10^exponent`
    /// (from Swift's shortest round-trip description; no leading or trailing zeros).
    static func decimalDigits(_ value: Double) -> (digits: [UInt8], exponent: Int) { decimalDigits(text: "\(value)") }

    /// A decimal text's digits `0.d₁d₂… × 10^exponent` ("1234.5", "1.5e-7"; a sign is skipped).
    static func decimalDigits(text description: String) -> (digits: [UInt8], exponent: Int) {
        var mantissa = Substring(description)
        var exponent10 = 0
        if let e = description.firstIndex(where: { $0 == "e" || $0 == "E" }) {
            mantissa = description[..<e]
            exponent10 = Int(description[description.index(after: e)...]) ?? 0
        }
        var digits: [UInt8] = []
        var pointPosition: Int?
        for character in mantissa {
            if character == "." { pointPosition = digits.count } else if let digit = character.wholeNumberValue { digits.append(UInt8(digit)) }
        }
        var exponent = (pointPosition ?? digits.count) + exponent10
        while let first = digits.first, first == 0 { digits.removeFirst(); exponent -= 1 }
        while let last = digits.last, last == 0 { digits.removeLast() }
        if digits.isEmpty { return ([], 0) }
        return (digits, exponent)
    }

    /// A number given as its exact decimal text ("-12345678901234567890.25"), formatted digit
    /// for digit, where a Double would keep only its 15 to 17 (Decimal's styles). A rounding
    /// increment still goes through the Double.
    public func format(decimalText text: String) -> String {
        guard let value = Double(text), value.isFinite else { return format(Double(text) ?? .nan) }
        guard roundingIncrement == nil else { return format(value) }
        let negative = text.hasPrefix("-")
        var (digits, exponent) = Self.decimalDigits(text: text)
        if notation != .automatic {
            if case .percent = style, !digits.isEmpty { exponent += 2 }
            return formatNotation(digits: digits, exponent: exponent, negative: negative)
        }
        if case .percent = style { exponent += 2 }
        if let minimum = minimumSignificantDigits {
            return formatSignificant(digits: digits, exponent: exponent, negative: negative, minimum: minimum, maximum: maximumSignificantDigits)
        }
        return formatFraction(digits: digits, exponent: exponent, negative: negative)
    }

    public func format<I: BinaryInteger>(_ value: I) -> String {
        if notation != .automatic {
            // The integer's own digits, not a Double's 53 bits (issue 558); an integer
            // percentage is already in percent.
            var digits = String(value.magnitude).compactMap { $0.wholeNumberValue.map(UInt8.init) }
            let exponent = digits == [0] ? 0 : digits.count
            while let last = digits.last, last == 0 { digits.removeLast() }
            return formatNotation(digits: digits, exponent: exponent, negative: value < 0)
        }
        if let minimum = minimumSignificantDigits, roundingIncrement == nil {
            // The integer's own digits, not a Double's 53 bits; an integer percentage is already
            // in percent (7 → "7%"), so it isn't scaled.
            var digits = String(value.magnitude).compactMap { $0.wholeNumberValue.map(UInt8.init) }
            let exponent = digits == [0] ? 0 : digits.count
            while let last = digits.last, last == 0 { digits.removeLast() }
            return formatSignificant(digits: digits, exponent: exponent, negative: value < 0, minimum: minimum, maximum: maximumSignificantDigits)
        }
        if let increment = roundingIncrement, increment > 0 {
            // An integer percentage is already in percent (7 → "7%"), so it isn't scaled by 100
            // the way the floating-point path scales 0.07.
            let shown = (Double(value) / increment).rounded(roundingRule) * increment
            var plain = self
            plain.roundingIncrement = nil
            if shown.rounded() == shown, abs(shown) < 9e15 { return plain.format(Int64(shown)) }
            if case .percent = style { return plain.format(shown / 100) }
            return plain.format(shown)
        }
        let magnitude = value.magnitude
        let range = fractionRange
        let fraction = String(repeating: "0", count: range.lowerBound)
        var integerPart = integerLength(String(magnitude), beforeFraction: !fraction.isEmpty)
        if usesGrouping { integerPart = grouped(integerPart) }
        return assemble(integer: integerPart, fraction: fraction, negative: value < 0)
    }

    /// The whole digits (no leading zeros but a lone "0") at the integer length asked for, as
    /// ICU's integer width writes them: past the maximum the highest digits are dropped ("1234"
    /// at two is "34"), short of the minimum zeros come first ("5" at two is "05"), and with a
    /// minimum of zero a lone zero before a fraction is left out ("0.5" is ".5").
    private func integerLength(_ digits: String, beforeFraction: Bool) -> String {
        guard minimumIntegerDigits != 1 || maximumIntegerDigits != nil else { return digits }
        var digits = Substring(digits)
        if let maximum = maximumIntegerDigits, digits.count > maximum { digits = digits.suffix(max(0, maximum)) }
        while digits.count > max(1, minimumIntegerDigits), digits.first == "0" { digits = digits.dropFirst() }
        var text = String(repeating: "0", count: max(0, minimumIntegerDigits - digits.count)) + digits
        if minimumIntegerDigits == 0, text == "0", beforeFraction { text = "" }
        // Nothing left and no fraction to show: the zero stays.
        if text.isEmpty, !beforeFraction { text = "0" }
        return text
    }

    private func assemble(integer: String, fraction: String, negative: Bool) -> String {
        var body = integer
        if !fraction.isEmpty { body += decimalSeparator + fraction }
        let sign: String
        // Zero is what is shown: every digit of it a 0 ("0.00" after rounding).
        var zero = true
        for character in body where character.isNumber && character != "0" { zero = false; break }
        switch signDisplay {
        case .automatic: sign = negative ? minusSign : ""
        case .never: sign = ""
        case .always(let includingZero):
            sign = negative ? minusSign : (zero && !includingZero ? "" : "+")
        case .accounting(let always, let includingZero):
            // A negative amount in parentheses where the locale's accounting form has them, the
            // symbol inside where the locale puts it ("($1.50)", "(1,50 €)"); else with its minus.
            if negative, case .currency = style, accountingUsesParentheses {
                var positive = self
                positive.signDisplay = .automatic
                return "(" + positive.assemble(integer: integer, fraction: fraction, negative: false) + ")"
            }
            sign = negative ? minusSign : (always && !(zero && !includingZero) ? "+" : "")
        }
        switch style {
        case .decimal: return sign + body
        case .percent: return sign + body + percentSuffix
        case .currency(let code):
            // The English symbols end in a space where they are a code ("CHF "); here the
            // placement gives the space.
            var symbol = localSymbol(code)
            if currencyPlacement != .before { while symbol.last == "\u{00A0}" || symbol.last == " " { symbol.removeLast() } }
            switch currencyPlacement {
            case .before: return sign + symbol + body
            case .beforeSpaced: return symbol + "\u{00A0}" + sign + body
            case .after: return sign + body + "\u{00A0}" + symbol
            }
        }
    }

    /// The number in `text`, read the way Foundation's parser reads one: spaces around it, a
    /// sign, a currency symbol before the digits, digits with grouping commas between them, a
    /// fraction, an exponent (`1e3`, `1.2E3`), and a percent sign after. Anything else, before,
    /// inside or after the number, makes it nil, so `USD12`, `12 / 34` and `12.5 kg x 2` are not
    /// numbers (#1058). Foundation's strategies reject `abc` and accept `12.7`. `strict` reads
    /// as a strategy that isn't lenient does (`parseNumeral(_:strict:)`).
    public func parse(_ text: String, strict: Bool = false) -> Double? {
        guard let numeral = parseNumeral(text, strict: strict), var value = Double(numeral.digits), value.isFinite else { return nil }
        if numeral.negative { value = -value }
        return numeral.inPercent ? value / 100 : value
    }

    /// The number in `text` as written, read as `parse(_:)` reads it: its digits with any point
    /// and exponent but no grouping, whether it is negative, and whether it is in percent (a
    /// percent style, or a percent sign after it). Integer and decimal parsing build their value
    /// from the digits, so no digit is lost to a `Double` on the way.
    ///
    /// `strict` reads as Foundation's strategies with `lenient: false` do (ICU's strict
    /// parsing): the style's own symbols are required (a percentage's percent sign, an amount's
    /// currency symbol or code, where the locale writes it) and no other is taken, grouping
    /// separators stand only between whole groups ("1,234,567"; "1,23,4" and "12,34" are not
    /// numbers, nor is "1,234" without grouping), and no space is skipped inside the number
    /// except where the style writes one (after a currency code, around a spaced symbol or
    /// percent sign). Spaces around the whole text are trimmed either way.
    package func parseNumeral(_ text: String, strict: Bool = false) -> (digits: String, negative: Bool, inPercent: Bool)? {
        let spaces: Set<Character> = [" ", "\u{00A0}", "\u{202F}", "\t"]
        var rest = Substring(text)
        // A locale's separators read as the English ones: a space between groups in any of its
        // forms, its decimal separator as the point.
        if decimalSeparator != "." || groupingSeparator != "," {
            let groupsWithSpace = groupingSeparator.allSatisfy { spaces.contains($0) }
            var english = ""
            let characters = Array(text)
            for (index, character) in characters.enumerated() {
                // A separator stands between digits; a space elsewhere is a space.
                let betweenDigits = english.last?.isNumber == true && index + 1 < characters.count && characters[index + 1].isNumber
                if String(character) == decimalSeparator { english.append(".") }
                else if betweenDigits, String(character) == groupingSeparator || (groupsWithSpace && spaces.contains(character)) { english.append(",") }
                else if character == "." || character == "," { return nil }
                else { english.append(character) }
            }
            rest = Substring(english)
        }
        func skipSpaces() { while let first = rest.first, spaces.contains(first) { rest = rest.dropFirst() } }
        func isDigit(_ character: Character?) -> Bool { character.map { $0.isASCII && $0.isNumber } ?? false }
        skipSpaces()
        var negative = false
        if let first = rest.first, first == "-" || first == "+" || first == "\u{2212}" {
            negative = first != "+"
            rest = rest.dropFirst()
            if !strict { skipSpaces() }
        }
        var sawSymbol = false
        if case .currency(let code) = style, !(strict && currencyPlacement == .after) {
            for symbol in strict ? [localSymbol(code), code.uppercased()] : [localSymbol(code), code.uppercased(), "$"] where !symbol.isEmpty && rest.hasPrefix(symbol) {
                rest = rest.dropFirst(symbol.count)
                sawSymbol = true
                // Strictly, a space only where the style writes one: after a code, or the
                // locale's space after its symbol.
                if !strict || currencyPlacement == .beforeSpaced || symbol.last?.isLetter == true { skipSpaces() }
                break
            }
            if !negative, rest.first == "-" { negative = true; rest = rest.dropFirst() }
        }
        var digits = ""
        // The digits of each group of the whole part, between its grouping separators.
        var groups = [0]
        while isDigit(rest.first) || (rest.first == "," && !digits.isEmpty && isDigit(rest.dropFirst().first)) {
            if rest.first == "," { groups.append(0) } else { digits.append(rest.first!); groups[groups.count - 1] += 1 }
            rest = rest.dropFirst()
        }
        if strict, groups.count > 1 {
            // Whole groups only: three digits last, the secondary size between, at most that first.
            guard usesGrouping, groups.last == 3, (1...secondaryGroupingSize).contains(groups[0]),
                  groups.dropFirst().dropLast().allSatisfy({ $0 == secondaryGroupingSize }) else { return nil }
        }
        if rest.first == "." {
            rest = rest.dropFirst()
            var fraction = ""
            while isDigit(rest.first) { fraction.append(rest.first!); rest = rest.dropFirst() }
            guard !digits.isEmpty || !fraction.isEmpty else { return nil }
            digits += "." + fraction
        }
        guard !digits.isEmpty else { return nil }
        if let marker = rest.first, marker == "e" || marker == "E" {
            var exponent = String(marker)
            var after = rest.dropFirst()
            if let sign = after.first, sign == "+" || sign == "-" { exponent.append(sign); after = after.dropFirst() }
            let exponentDigits = after.prefix { $0.isASCII && $0.isNumber }
            guard !exponentDigits.isEmpty else { return nil }
            digits += exponent + exponentDigits
            rest = after.dropFirst(exponentDigits.count)
        }
        // Strictly, a space after the number only before a symbol the style writes after a space.
        var spacedSuffix = false
        if case .currency = style { spacedSuffix = currencyPlacement == .after }
        if case .percent = style { spacedSuffix = percentSuffix.first.map { spaces.contains($0) } ?? false }
        if !strict || spacedSuffix || rest.allSatisfy({ spaces.contains($0) }) { skipSpaces() }
        // A symbol after the amount, where the locale writes it there ("1.234,50 €").
        if case .currency(let code) = style, !(strict && currencyPlacement != .after) {
            var symbol = localSymbol(code)
            while symbol.last == "\u{00A0}" || symbol.last == " " { symbol.removeLast() }
            for candidate in [symbol, code.uppercased()] where !candidate.isEmpty && rest.hasPrefix(candidate) {
                rest = rest.dropFirst(candidate.count)
                sawSymbol = true
                skipSpaces()
                break
            }
        }
        var sawPercent = false
        // Strictly, a percent sign only in a percent style.
        if !strict || style == .percent, rest.first == "%" { sawPercent = true; rest = rest.dropFirst(); skipSpaces() }
        guard rest.isEmpty else { return nil }
        if strict {
            // The style's own symbol, as strict parsing requires its affixes.
            if case .percent = style, !sawPercent { return nil }
            if case .currency = style, !sawSymbol { return nil }
        }
        if case .percent = style { sawPercent = true }
        return (digits, negative, sawPercent)
    }

    // MARK: Digits

    /// The integer digits with the locale's separator between groups: three digits last, then
    /// groups of the secondary size, once there are enough digits to group.
    private func grouped(_ digits: String) -> String {
        guard digits.count > 3, digits.count - 3 >= minimumGroupingDigits else { return digits }
        let characters = Array(digits)
        var groups: [String] = [String(characters.suffix(3))]
        var end = characters.count - 3
        while end > 0 {
            let start = max(0, end - secondaryGroupingSize)
            groups.insert(String(characters[start..<end]), at: 0)
            end = start
        }
        return groups.joined(separator: groupingSeparator)
    }
}

#if os(WASI)
import FoundationEssentials

/// A type that converts a given data type into a representation in another type, such as a string.
public protocol FormatStyle: Hashable, Sendable {
    associatedtype FormatInput
    associatedtype FormatOutput
    func format(_ value: FormatInput) -> FormatOutput
    func locale(_ locale: Locale) -> Self
}

extension FormatStyle {
    public func locale(_ locale: Locale) -> Self { self }
}

/// A type that parses an input into an output, the inverse of a format style.
public protocol ParseStrategy: Hashable, Sendable {
    associatedtype ParseInput
    associatedtype ParseOutput
    func parse(_ value: ParseInput) throws -> ParseOutput
}

/// A format style that can parse the strings it produces.
public protocol ParseableFormatStyle: FormatStyle {
    associatedtype Strategy: ParseStrategy where Strategy.ParseInput == FormatOutput, Strategy.ParseOutput == FormatInput
    var parseStrategy: Strategy { get }
}

/// The error a parse strategy throws for text it cannot read.
public struct FormatParseError: Error, Sendable {
    public let text: String
    package init(text: String) { self.text = text }
}

/// Configuration for the number format styles.
public enum NumberFormatStyleConfiguration {
    /// The number of fraction digits a style shows.
    public struct Precision: Hashable, Sendable {
        package var minimum: Int
        package var maximum: Int?
        /// Significant digits instead of fraction digits (nil: fraction digits).
        package var minimumSignificant: Int? = nil
        package var maximumSignificant: Int? = nil
        /// Whole digits: at least the minimum (nil: one), at most the maximum (nil: no limit).
        package var minimumInteger: Int? = nil
        package var maximumInteger: Int? = nil

        public static func fractionLength(_ length: Int) -> Precision { Precision(minimum: length, maximum: length) }
        /// Exactly `length` whole digits: zeros before a shorter value ("05"), the highest digits of
        /// a longer one dropped ("1234" at two is "34"); the fraction as the style's default.
        public static func integerLength(_ length: Int) -> Precision {
            Precision(minimum: 0, maximum: nil, minimumInteger: length, maximumInteger: length)
        }
        /// Between the range's bounds of whole digits (an open upper bound: no limit).
        public static func integerLength<R: RangeExpression>(_ limits: R) -> Precision where R.Bound == Int {
            let range = Precision.integerBounds(limits)
            return Precision(minimum: 0, maximum: nil, minimumInteger: range.minimum, maximumInteger: range.maximum)
        }
        /// Exactly `integer` whole digits and `fraction` fraction digits.
        public static func integerAndFractionLength(integer: Int, fraction: Int) -> Precision {
            Precision(minimum: fraction, maximum: fraction, minimumInteger: integer, maximumInteger: integer)
        }
        /// Whole and fraction digits each between their range's bounds.
        public static func integerAndFractionLength<R1: RangeExpression, R2: RangeExpression>(integerLimits: R1, fractionLimits: R2) -> Precision
            where R1.Bound == Int, R2.Bound == Int {
            let whole = Precision.integerBounds(integerLimits)
            let fraction = fractionLimits.relative(to: 0..<100)
            return Precision(minimum: fraction.lowerBound, maximum: fraction.upperBound - 1, minimumInteger: whole.minimum, maximumInteger: whole.maximum)
        }
        /// A range of whole digits as its minimum and maximum (nil for an open upper bound).
        private static func integerBounds<R: RangeExpression>(_ limits: R) -> (minimum: Int, maximum: Int?) where R.Bound == Int {
            let range = limits.relative(to: 0..<1000)
            return (range.lowerBound, range.upperBound >= 1000 ? nil : range.upperBound - 1)
        }
        public static func fractionLength<R: RangeExpression>(_ limits: R) -> Precision where R.Bound == Int {
            let range = limits.relative(to: 0..<100)
            return Precision(minimum: range.lowerBound, maximum: range.upperBound - 1)
        }
        /// Exactly `digits` significant digits (0.5 at three is "0.500", 12345 is "12,300").
        public static func significantDigits(_ digits: Int) -> Precision {
            Precision(minimum: 0, maximum: nil, minimumSignificant: digits, maximumSignificant: digits)
        }
        /// Between the range's bounds of significant digits (an open upper bound: no limit).
        public static func significantDigits<R: RangeExpression>(_ limits: R) -> Precision where R.Bound == Int {
            let range = limits.relative(to: 1..<1000)
            return Precision(minimum: 0, maximum: nil, minimumSignificant: range.lowerBound,
                             maximumSignificant: range.upperBound >= 1000 ? nil : range.upperBound - 1)
        }
    }

    /// When the sign is shown (`sign(strategy:)`).
    public struct SignDisplayStrategy: Hashable, Sendable {
        package let display: _NumberFormatting.SignDisplay
        /// A minus sign on negative values only.
        public static var automatic: SignDisplayStrategy { SignDisplayStrategy(display: .automatic) }
        /// No sign, even on negative values.
        public static var never: SignDisplayStrategy { SignDisplayStrategy(display: .never) }
        /// A plus sign on positive values too, and on zero unless `includingZero` is false.
        public static func always(includingZero: Bool = true) -> SignDisplayStrategy {
            SignDisplayStrategy(display: .always(includingZero: includingZero))
        }
    }

    /// How a number is written (`notation(_:)`).
    public struct Notation: Hashable, Sendable {
        package let notation: _NumberFormatting.Notation
        /// Plainly ("1,234").
        public static var automatic: Notation { Notation(notation: .automatic) }
        /// Shortened with a magnitude suffix ("1.2K", "3.4M").
        public static var compactName: Notation { Notation(notation: .compactName) }
        /// As a mantissa and power of ten ("1.234E3").
        public static var scientific: Notation { Notation(notation: .scientific) }
    }

    /// Whether thousands are grouped.
    public struct Grouping: Hashable, Sendable {
        package let groups: Bool
        public static let automatic = Grouping(groups: true)
        public static let never = Grouping(groups: false)
    }
}

extension _NumberFormatting {
    public func precision(_ precision: NumberFormatStyleConfiguration.Precision) -> _NumberFormatting {
        var copy = self
        copy.minimumFractionDigits = precision.minimum
        copy.maximumFractionDigits = precision.maximum
        copy.minimumSignificantDigits = precision.minimumSignificant
        copy.maximumSignificantDigits = precision.maximumSignificant
        copy.minimumIntegerDigits = precision.minimumInteger ?? 1
        copy.maximumIntegerDigits = precision.maximumInteger
        return copy
    }

    public func grouping(_ grouping: NumberFormatStyleConfiguration.Grouping) -> _NumberFormatting {
        var copy = self
        copy.usesGrouping = grouping.groups
        return copy
    }

    public func sign(strategy: NumberFormatStyleConfiguration.SignDisplayStrategy) -> _NumberFormatting {
        var copy = self
        copy.signDisplay = strategy.display
        return copy
    }

    public func rounded(rule: FloatingPointRoundingRule, increment: Double?) -> _NumberFormatting {
        var copy = self
        copy.roundingRule = rule
        copy.roundingIncrement = increment
        return copy
    }
}

/// The currency styles' configuration (`sign(strategy:)` on an amount).
public enum CurrencyFormatStyleConfiguration {
    /// When an amount's sign is shown: as the number styles' strategies, or in accounting form,
    /// a negative amount in parentheses.
    public struct SignDisplayStrategy: Hashable, Sendable {
        package let display: _NumberFormatting.SignDisplay
        /// A minus sign on negative amounts only.
        public static var automatic: SignDisplayStrategy { SignDisplayStrategy(display: .automatic) }
        /// No sign, even on negative amounts.
        public static var never: SignDisplayStrategy { SignDisplayStrategy(display: .never) }
        /// A plus sign on positive amounts too, and on zero if `showZero`.
        public static func always(showZero: Bool = false) -> SignDisplayStrategy { SignDisplayStrategy(display: .always(includingZero: showZero)) }
        /// A negative amount in parentheses.
        public static var accounting: SignDisplayStrategy { SignDisplayStrategy(display: .accounting(always: false, includingZero: false)) }
        /// A negative amount in parentheses and a plus on a positive one, and on zero if `showZero`.
        public static func accountingAlways(showZero: Bool = false) -> SignDisplayStrategy {
            SignDisplayStrategy(display: .accounting(always: true, includingZero: showZero))
        }
    }
}

/// A structure that converts between integer values and their textual representations.
public struct IntegerFormatStyle<Value: BinaryInteger>: ParseableFormatStyle {
    public var core = _NumberFormatting()
    public init() {}
    public init(locale: Locale) { core = core.localized(locale) }
    /// The style in the locale's conventions: its separators and grouping.
    public func locale(_ locale: Locale) -> Self { var copy = self; copy.core = core.localized(locale); return copy }
    public func format(_ value: Value) -> String { core.format(value) }
    public var parseStrategy: IntegerParseStrategy<Self> { IntegerParseStrategy(core: core) }
    public func precision(_ precision: NumberFormatStyleConfiguration.Precision) -> Self { var copy = self; copy.core = core.precision(precision); return copy }
    public func grouping(_ grouping: NumberFormatStyleConfiguration.Grouping) -> Self { var copy = self; copy.core = core.grouping(grouping); return copy }
    public func sign(strategy: NumberFormatStyleConfiguration.SignDisplayStrategy) -> Self { var copy = self; copy.core = core.sign(strategy: strategy); return copy }
    public func notation(_ notation: NumberFormatStyleConfiguration.Notation) -> Self { var copy = self; copy.core.notation = notation.notation; return copy }
    public func rounded(rule: FloatingPointRoundingRule = .toNearestOrEven, increment: Int? = nil) -> Self { var copy = self; copy.core = core.rounded(rule: rule, increment: increment.map(Double.init)); return copy }

    /// The integer as a percentage (7 → "7%").
    public struct Percent: ParseableFormatStyle {
        public var core = _NumberFormatting(style: .percent)
        public init() {}
        public init(locale: Locale) { core = core.localized(locale) }
        /// The style in the locale's conventions: its separators, grouping and percent sign.
        public func locale(_ locale: Locale) -> Self { var copy = self; copy.core = core.localized(locale); return copy }
        public func format(_ value: Value) -> String { core.format(value) }
        public var parseStrategy: IntegerParseStrategy<Self> { IntegerParseStrategy(core: core) }
        public func precision(_ precision: NumberFormatStyleConfiguration.Precision) -> Self { var copy = self; copy.core = core.precision(precision); return copy }
        public func notation(_ notation: NumberFormatStyleConfiguration.Notation) -> Self { var copy = self; copy.core.notation = notation.notation; return copy }
        public func grouping(_ grouping: NumberFormatStyleConfiguration.Grouping) -> Self { var copy = self; copy.core = core.grouping(grouping); return copy }
        public func sign(strategy: NumberFormatStyleConfiguration.SignDisplayStrategy) -> Self { var copy = self; copy.core = core.sign(strategy: strategy); return copy }
        public func rounded(rule: FloatingPointRoundingRule = .toNearestOrEven, increment: Int? = nil) -> Self { var copy = self; copy.core = core.rounded(rule: rule, increment: increment.map(Double.init)); return copy }
    }

    /// The integer as an amount of a currency (1234 → "$1,234.00").
    public struct Currency: ParseableFormatStyle {
        public var core: _NumberFormatting
        public init(code: String) { core = _NumberFormatting(style: .currency(code)) }
        public init(code: String, locale: Locale) { core = _NumberFormatting(style: .currency(code)).localized(locale) }
        /// The style in the locale's conventions: its separators and where the symbol goes.
        public func locale(_ locale: Locale) -> Self { var copy = self; copy.core = core.localized(locale); return copy }
        public func format(_ value: Value) -> String { core.format(value) }
        public var parseStrategy: IntegerParseStrategy<Self> { IntegerParseStrategy(core: core) }
        public func sign(strategy: CurrencyFormatStyleConfiguration.SignDisplayStrategy) -> Self { var copy = self; copy.core.signDisplay = strategy.display; return copy }
        public func precision(_ precision: NumberFormatStyleConfiguration.Precision) -> Self { var copy = self; copy.core = core.precision(precision); return copy }
        public func notation(_ notation: NumberFormatStyleConfiguration.Notation) -> Self { var copy = self; copy.core.notation = notation.notation; return copy }
        public func grouping(_ grouping: NumberFormatStyleConfiguration.Grouping) -> Self { var copy = self; copy.core = core.grouping(grouping); return copy }
        public func rounded(rule: FloatingPointRoundingRule = .toNearestOrEven, increment: Int? = nil) -> Self { var copy = self; copy.core = core.rounded(rule: rule, increment: increment.map(Double.init)); return copy }
    }
}

/// A structure that converts between floating-point values and their textual representations.
public struct FloatingPointFormatStyle<Value: BinaryFloatingPoint>: ParseableFormatStyle {
    public var core = _NumberFormatting()
    public init() {}
    public init(locale: Locale) { core = core.localized(locale) }
    /// The style in the locale's conventions: its separators and grouping.
    public func locale(_ locale: Locale) -> Self { var copy = self; copy.core = core.localized(locale); return copy }
    public func format(_ value: Value) -> String { core.format(Double(value)) }
    public var parseStrategy: FloatingPointParseStrategy<Self> { FloatingPointParseStrategy(core: core) }
    public func precision(_ precision: NumberFormatStyleConfiguration.Precision) -> Self { var copy = self; copy.core = core.precision(precision); return copy }
    public func grouping(_ grouping: NumberFormatStyleConfiguration.Grouping) -> Self { var copy = self; copy.core = core.grouping(grouping); return copy }
    public func sign(strategy: NumberFormatStyleConfiguration.SignDisplayStrategy) -> Self { var copy = self; copy.core = core.sign(strategy: strategy); return copy }
    public func notation(_ notation: NumberFormatStyleConfiguration.Notation) -> Self { var copy = self; copy.core.notation = notation.notation; return copy }
    public func rounded(rule: FloatingPointRoundingRule = .toNearestOrEven, increment: Double? = nil) -> Self { var copy = self; copy.core = core.rounded(rule: rule, increment: increment); return copy }

    /// The value as a percentage (0.25 → "25%").
    public struct Percent: ParseableFormatStyle {
        public var core = _NumberFormatting(style: .percent)
        public init() {}
        public init(locale: Locale) { core = core.localized(locale) }
        /// The style in the locale's conventions: its separators, grouping and percent sign.
        public func locale(_ locale: Locale) -> Self { var copy = self; copy.core = core.localized(locale); return copy }
        public func format(_ value: Value) -> String { core.format(Double(value)) }
        public var parseStrategy: FloatingPointParseStrategy<Self> { FloatingPointParseStrategy(core: core) }
        public func precision(_ precision: NumberFormatStyleConfiguration.Precision) -> Self { var copy = self; copy.core = core.precision(precision); return copy }
        public func notation(_ notation: NumberFormatStyleConfiguration.Notation) -> Self { var copy = self; copy.core.notation = notation.notation; return copy }
        public func grouping(_ grouping: NumberFormatStyleConfiguration.Grouping) -> Self { var copy = self; copy.core = core.grouping(grouping); return copy }
        public func sign(strategy: NumberFormatStyleConfiguration.SignDisplayStrategy) -> Self { var copy = self; copy.core = core.sign(strategy: strategy); return copy }
        public func rounded(rule: FloatingPointRoundingRule = .toNearestOrEven, increment: Double? = nil) -> Self { var copy = self; copy.core = core.rounded(rule: rule, increment: increment); return copy }
    }

    /// The value as an amount of a currency (12.5 → "$12.50").
    public struct Currency: ParseableFormatStyle {
        public var core: _NumberFormatting
        public init(code: String) { core = _NumberFormatting(style: .currency(code)) }
        public init(code: String, locale: Locale) { core = _NumberFormatting(style: .currency(code)).localized(locale) }
        /// The style in the locale's conventions: its separators and where the symbol goes.
        public func locale(_ locale: Locale) -> Self { var copy = self; copy.core = core.localized(locale); return copy }
        public func format(_ value: Value) -> String { core.format(Double(value)) }
        public var parseStrategy: FloatingPointParseStrategy<Self> { FloatingPointParseStrategy(core: core) }
        public func sign(strategy: CurrencyFormatStyleConfiguration.SignDisplayStrategy) -> Self { var copy = self; copy.core.signDisplay = strategy.display; return copy }
        public func precision(_ precision: NumberFormatStyleConfiguration.Precision) -> Self { var copy = self; copy.core = core.precision(precision); return copy }
        public func notation(_ notation: NumberFormatStyleConfiguration.Notation) -> Self { var copy = self; copy.core.notation = notation.notation; return copy }
        public func grouping(_ grouping: NumberFormatStyleConfiguration.Grouping) -> Self { var copy = self; copy.core = core.grouping(grouping); return copy }
        public func rounded(rule: FloatingPointRoundingRule = .toNearestOrEven, increment: Double? = nil) -> Self { var copy = self; copy.core = core.rounded(rule: rule, increment: increment); return copy }
    }
}

/// Parses the text of an integer format style (a fraction is truncated, as Foundation does).
public struct IntegerParseStrategy<Format: FormatStyle>: ParseStrategy where Format.FormatInput: BinaryInteger {
    package let core: _NumberFormatting
    /// Whether the text may leave out the style's symbols and group its digits freely; false
    /// reads strictly, as Foundation's strategy does (`_NumberFormatting.parseNumeral`).
    public var lenient = true
    public func parse(_ value: String) throws -> Format.FormatInput {
        guard let numeral = core.parseNumeral(value, strict: !lenient) else { throw FormatParseError(text: value) }
        let digits = numeral.digits
        // Whole digits are read exactly, before any Double could round them (#1449): every
        // 64-bit value, Int64.min and UInt64.max included; past the type's range throws.
        if !numeral.inPercent || core.style == .percent, !digits.isEmpty, digits.count <= 20, digits.allSatisfy({ $0.isASCII && $0.isNumber }) {
            var magnitude: UInt64 = 0
            for digit in digits {
                let (times, overflowA) = magnitude.multipliedReportingOverflow(by: 10)
                let (sum, overflowB) = times.addingReportingOverflow(UInt64(digit.wholeNumberValue!))
                guard !overflowA, !overflowB else { throw FormatParseError(text: value) }
                magnitude = sum
            }
            if numeral.negative {
                guard magnitude <= UInt64(Int64.max) + 1, let result = Format.FormatInput(exactly: Int64(bitPattern: 0 &- magnitude)) else {
                    throw FormatParseError(text: value)
                }
                return result
            }
            guard let result = Format.FormatInput(exactly: magnitude) else { throw FormatParseError(text: value) }
            return result
        }
        guard var number = Double(digits), number.isFinite else { throw FormatParseError(text: value) }
        if numeral.negative { number = -number }
        // An integer percentage is in percent as written ("25%" is 25); a percent sign after a
        // plain integer's digits takes the hundredth, as the other styles do.
        if numeral.inPercent, core.style != .percent { number /= 100 }
        guard let result = Format.FormatInput(exactly: number.rounded(.towardZero)) else { throw FormatParseError(text: value) }
        return result
    }
}

/// Parses the text of a floating-point format style.
public struct FloatingPointParseStrategy<Format: FormatStyle>: ParseStrategy where Format.FormatInput: BinaryFloatingPoint {
    package let core: _NumberFormatting
    /// Whether the text may leave out the style's symbols and group its digits freely; false
    /// reads strictly, as Foundation's strategy does (`_NumberFormatting.parseNumeral`).
    public var lenient = true
    public func parse(_ value: String) throws -> Format.FormatInput {
        guard let number = core.parse(value, strict: !lenient) else { throw FormatParseError(text: value) }
        return Format.FormatInput(number)
    }
}

// `.number` hangs off the plain style, `.percent` and `.currency` off their own styles, as in
// Foundation: one declaration each, so `format: .percent` is unambiguous.
extension FormatStyle where Self == IntegerFormatStyle<Int> {
    public static var number: IntegerFormatStyle<Int> { IntegerFormatStyle() }
}
extension FormatStyle where Self == IntegerFormatStyle<Int>.Percent {
    public static var percent: IntegerFormatStyle<Int>.Percent { IntegerFormatStyle<Int>.Percent() }
}
extension FormatStyle where Self == IntegerFormatStyle<Int>.Currency {
    public static func currency(code: String) -> IntegerFormatStyle<Int>.Currency { IntegerFormatStyle<Int>.Currency(code: code) }
}
extension FormatStyle where Self == IntegerFormatStyle<Int64> {
    public static var number: IntegerFormatStyle<Int64> { IntegerFormatStyle() }
}
extension FormatStyle where Self == IntegerFormatStyle<UInt> {
    public static var number: IntegerFormatStyle<UInt> { IntegerFormatStyle() }
}
extension FormatStyle where Self == FloatingPointFormatStyle<Double> {
    public static var number: FloatingPointFormatStyle<Double> { FloatingPointFormatStyle() }
}
extension FormatStyle where Self == FloatingPointFormatStyle<Double>.Percent {
    public static var percent: FloatingPointFormatStyle<Double>.Percent { FloatingPointFormatStyle<Double>.Percent() }
}
extension FormatStyle where Self == FloatingPointFormatStyle<Double>.Currency {
    public static func currency(code: String) -> FloatingPointFormatStyle<Double>.Currency { FloatingPointFormatStyle<Double>.Currency(code: code) }
}
extension FormatStyle where Self == FloatingPointFormatStyle<Float> {
    public static var number: FloatingPointFormatStyle<Float> { FloatingPointFormatStyle() }
}
extension FormatStyle where Self == FloatingPointFormatStyle<Float>.Percent {
    public static var percent: FloatingPointFormatStyle<Float>.Percent { FloatingPointFormatStyle<Float>.Percent() }
}
extension FormatStyle where Self == FloatingPointFormatStyle<Float>.Currency {
    public static func currency(code: String) -> FloatingPointFormatStyle<Float>.Currency { FloatingPointFormatStyle<Float>.Currency(code: code) }
}

extension BinaryInteger {
    /// The integer formatted by `style` (`1234.formatted(.number)`).
    public func formatted<F: FormatStyle>(_ style: F) -> F.FormatOutput where F.FormatInput == Self { style.format(self) }
    /// The integer formatted the default way ("1,234").
    public func formatted() -> String { IntegerFormatStyle<Self>().format(self) }
}

extension BinaryFloatingPoint {
    public func formatted<F: FormatStyle>(_ style: F) -> F.FormatOutput where F.FormatInput == Self { style.format(self) }
    /// The value formatted the default way ("3.14159", up to six fraction digits).
    public func formatted() -> String { FloatingPointFormatStyle<Self>().format(self) }
}

// MARK: - Formatter

/// Foundation's `Formatter` on wasm: string conversions of arbitrary values, overridable. An
/// `NSObject`, as Apple's is, so formatters hash and compare by identity (a struct holding one
/// stays `Hashable`, as SwiftDate's `DateInRegion` is).
open class Formatter: NSObject {
    public override init() { super.init() }
    /// The string for `obj`, nil when the formatter cannot represent it.
    open func string(for obj: Any?) -> String? { nil }
    /// The string shown while editing (the same by default).
    open func editingString(for obj: Any) -> String? { string(for: obj) }
    /// The value read from `string`, nil when it does not parse.
    open func value(from string: String) -> Any? { nil }
}

/// Foundation's `NumberFormatter` on wasm: the none, decimal, percent, currency and ordinal styles.
open class NumberFormatter: Formatter, @unchecked Sendable {
    public enum Style: Int, Sendable { case none = 0, decimal, currency, percent, scientific, spellOut, ordinal }

    open var numberStyle: Style = .none
    open var minimumFractionDigits = 0
    open var maximumFractionDigits = 0
    open var usesGroupingSeparator = false
    open var currencyCode = "USD"
    private var _currencySymbol: String?
    /// The symbol for `currencyCode`, as en_US writes it ("$", "€", "CA$"; a code with no symbol
    /// of its own is the code). Setting it keeps the symbol given; currency strings still format
    /// with the code's own symbol.
    open var currencySymbol: String! {
        get {
            if let _currencySymbol { return _currencySymbol }
            let symbol = _NumberFormatting.currencySymbol(currencyCode)
            return symbol.last == "\u{00A0}" ? String(symbol.dropLast()) : symbol
        }
        set { _currencySymbol = newValue }
    }
    private var _internationalCurrencySymbol: String?
    /// The ISO 4217 code for the currency ("USD").
    open var internationalCurrencySymbol: String! {
        get { _internationalCurrencySymbol ?? currencyCode.uppercased() }
        set { _internationalCurrencySymbol = newValue }
    }
    /// Whether a number with no fraction digits still shows its decimal point ("12.").
    open var alwaysShowsDecimalSeparator = false
    /// Whether `number(from:)` accepts a fraction; false reads only whole numbers.
    open var allowsFloats = true
    /// The fewest integer digits shown, padded with leading zeros ("007" for 3); 0 or 1 adds none.
    open var minimumIntegerDigits = 0
    /// Text after a number that is zero or more ("K" in "12K").
    open var positiveSuffix: String! = ""
    /// Text after a negative number.
    open var negativeSuffix: String! = ""
    /// The locale the formatter is for: its separators, grouping, minus and percent signs and
    /// where a currency's symbol goes (`_NumberFormatting.localized(_:)`).
    open lazy var locale: Locale = .current
    private var _decimalSeparator: String?
    private var _groupingSeparator: String?
    /// The separator before the fraction: the locale's ("," for de_DE) unless one is set.
    open var decimalSeparator: String! {
        get { _decimalSeparator ?? _NumberFormatting().localized(locale).decimalSeparator }
        set { _decimalSeparator = newValue }
    }
    /// The separator between groups of digits: the locale's ("." for de_DE) unless one is set.
    open var groupingSeparator: String! {
        get { _groupingSeparator ?? _NumberFormatting().localized(locale).groupingSeparator }
        set { _groupingSeparator = newValue }
    }

    private var core: _NumberFormatting {
        var core: _NumberFormatting
        switch numberStyle {
        case .scientific:
            // A mantissa and exponent with every digit the value needs ("1.2345E3", "1E2").
            core = _NumberFormatting(style: .decimal)
            core.notation = .scientific
        case .none, .spellOut:
            core = _NumberFormatting(style: .decimal)
            core.usesGrouping = usesGroupingSeparator
            core.maximumFractionDigits = maximumFractionDigits
        case .decimal:
            core = _NumberFormatting(style: .decimal)
            core.maximumFractionDigits = max(maximumFractionDigits, 3)
        case .ordinal:
            core = _NumberFormatting(style: .decimal)
            core.maximumFractionDigits = 0
        case .percent:
            core = _NumberFormatting(style: .percent)
            core.maximumFractionDigits = maximumFractionDigits
        case .currency:
            core = _NumberFormatting(style: .currency(currencyCode))
            if maximumFractionDigits > 0 { core.maximumFractionDigits = maximumFractionDigits }
        }
        core.minimumFractionDigits = minimumFractionDigits
        core = core.localized(locale)
        if let _decimalSeparator { core.decimalSeparator = _decimalSeparator }
        if let _groupingSeparator { core.groupingSeparator = _groupingSeparator }
        return core
    }

    public override init() { super.init() }

    /// The string for a number of any integer or floating-point type.
    open override func string(for obj: Any?) -> String? {
        switch obj {
        case let value as Double: return format(value)
        case let value as Float: return format(Double(value))
        case let value as Int: return format(value)
        case let value as Int64: return format(value)
        case let value as UInt: return format(value)
        case let value as Int32: return format(value)
        case let value as NSNumber: return string(from: value)
        default: return nil
        }
    }

    @_disfavoredOverload
    public func string(from value: Double) -> String? { format(value) }

    /// The string for a number (Foundation's only `string(from:)`).
    public func string(from number: NSNumber) -> String? { format(number.doubleValue) }

    private func format(_ value: Double) -> String { decorate(styled(value), negative: value < 0) }

    private func format<I: BinaryInteger>(_ value: I) -> String { decorate(styled(value), negative: value < 0) }

    /// `text` with the integer digits padded, the decimal separator kept and the sign's suffix.
    private func decorate(_ text: String, negative: Bool) -> String {
        var out = text
        if minimumIntegerDigits > 1, let first = out.firstIndex(where: \.isNumber) {
            let grouping = groupingSeparator ?? ","
            let integer = out[first...].prefix { $0.isNumber || String($0) == grouping }
            let digits = integer.filter(\.isNumber).count
            if digits < minimumIntegerDigits {
                out.insert(contentsOf: String(repeating: "0", count: minimumIntegerDigits - digits), at: first)
            }
        }
        let decimal = decimalSeparator ?? "."
        if alwaysShowsDecimalSeparator, !out.contains(decimal), let last = out.lastIndex(where: \.isNumber) {
            out.insert(contentsOf: decimal, at: out.index(after: last))
        }
        return out + ((negative ? negativeSuffix : positiveSuffix) ?? "")
    }

    private func styled(_ value: Double) -> String {
        if numberStyle == .spellOut { return _NumberWords.spell(value, maximumFractionDigits: maximumFractionDigits > 0 ? maximumFractionDigits : 6) }
        guard numberStyle == .ordinal else { return core.format(value) }
        let rounded = value.rounded(.toNearestOrEven)
        guard let whole = Int(exactly: rounded) else { return core.format(value) }
        return styled(whole)
    }

    private func styled<I: BinaryInteger>(_ value: I) -> String {
        if numberStyle == .spellOut { return _NumberWords.spell(value) }
        guard numberStyle == .ordinal else { return core.format(value) }
        // The carried languages' digit ordinals, as ICU writes them: "1." in German, "1er" and
        // "2e" in French, "1.º" in Spanish, "1º" in Italian and Portuguese, "1e" in Dutch.
        switch locale.languageCode?.lowercased() {
        case "de": return core.format(value) + "."
        case "fr": return core.format(value) + (value == 1 ? "er" : "e")
        case "es": return core.format(value) + ".º"
        case "it", "pt": return core.format(value) + "º"
        case "nl": return core.format(value) + "e"
        default: break
        }
        // English suffixes: 1st, 2nd, 3rd, then th, with 11th to 13th in every hundred.
        let lastTwo = Int(value.magnitude % 100)
        let suffix: String
        switch (lastTwo / 10 == 1 ? 0 : lastTwo % 10) {
        case 1: suffix = "st"
        case 2: suffix = "nd"
        case 3: suffix = "rd"
        default: suffix = "th"
        }
        return core.format(value) + suffix
    }

    /// The number in `string`, nil when it does not parse.
    public func number(from string: String) -> Double? {
        #if canImport(ObjectiveC)
        // Through `getObjectValue`, as Foundation's, so a subclass's own reading applies.
        var object: AnyObject?
        try? getObjectValue(&object, for: string, range: nil)
        return (object as? NSNumber)?.doubleValue
        #else
        parse(string)
        #endif
    }

    open override func value(from string: String) -> Any? { parse(string) }

    private func parse(_ string: String) -> Double? {
        var text = string
        for suffix in [positiveSuffix ?? "", negativeSuffix ?? ""] where !suffix.isEmpty && text.hasSuffix(suffix) {
            text.removeLast(suffix.count)
            break
        }
        guard let value = core.parse(text) else { return nil }
        return allowsFloats || value.rounded(.towardZero) == value ? value : nil
    }

    #if canImport(ObjectiveC)
    /// Reads the number in `string` into `obj` (an `NSNumber`); subclasses override it to read
    /// their own forms, as Foundation's does. Throws nothing here: a string that does not
    /// parse leaves `obj` nil.
    open func getObjectValue(_ obj: AutoreleasingUnsafeMutablePointer<AnyObject?>?, for string: String,
                             range rangep: UnsafeMutablePointer<NSRange>?) throws {
        obj?.pointee = parse(string).map { NSNumber(value: $0) }
    }
    #endif
}

/// A format style whose output changes only at discrete inputs, so a view showing it can
/// schedule its next update (`SystemFormatStyle`'s timers and offsets).
public protocol DiscreteFormatStyle: FormatStyle {
    /// The latest input before `input` whose output differs from `input`'s.
    func discreteInput(before input: FormatInput) -> FormatInput?
    /// The earliest input after `input` whose output differs from `input`'s.
    func discreteInput(after input: FormatInput) -> FormatInput?
    /// The input just before `input`.
    func input(before input: FormatInput) -> FormatInput?
    /// The input just after `input`.
    func input(after input: FormatInput) -> FormatInput?
}

extension DiscreteFormatStyle where FormatInput == Date {
    public func input(before input: Date) -> Date? { Date(timeIntervalSinceReferenceDate: input.timeIntervalSinceReferenceDate.nextDown) }
    public func input(after input: Date) -> Date? { Date(timeIntervalSinceReferenceDate: input.timeIntervalSinceReferenceDate.nextUp) }
}
#endif

// MARK: - ListFormatter (decision 0021)

#if os(WASI)
/// Foundation's `ListFormatter`: items joined as prose in the locale's language ("a, b, and c",
/// "a, b und c"), for the languages ListPatterns.swift carries; English for the rest.
open class ListFormatter: Formatter, @unchecked Sendable {
    public var locale: Locale = .current
    public var itemFormatter: Formatter?

    public override init() { super.init() }

    /// The items joined with the locale's conjunction.
    open class func localizedString(byJoining strings: [String]) -> String {
        ListFormatter().string(from: strings) ?? ""
    }

    open func string(from items: [Any]) -> String? {
        let strings = items.map { item -> String in
            if let formatter = itemFormatter, let text = formatter.string(for: item) { return text }
            return "\(item)"
        }
        return _ListPatterns.join(strings, localeIdentifier: locale.identifier)
    }

    open override func string(for obj: Any?) -> String? {
        guard let items = obj as? [Any] else { return nil }
        return string(from: items)
    }
}
#endif
