// Lists as prose in the locale's language (`ListFormatter`, `ListFormatStyle`): CLDR's list
// patterns for "and" and "or" in English, German, French, Spanish, Italian, Portuguese, Dutch,
// Swedish, Danish, Norwegian, Russian, Polish, Chinese and Japanese, with Spanish's "e" and "u"
// before words that start with the sounds of "y" and "o", as ICU writes them. English has its
// short and narrow widths; the other languages write their standard form for every width.
// Any other language goes to the browser's `Intl.ListFormat` (CLDR's patterns, as Foundation's
// ICU has them) when the page's host has it, and is written as English otherwise. Held to
// Foundation's output on macOS by WebFoundationTests.

/// Amounts of units as text in a language other than English, from the host (the browser's
/// Intl.NumberFormat unit style, joined by Intl.ListFormat's unit lists, as ICU's measure
/// format writes them): `Duration.UnitsFormatStyle` in the locale's language.
package enum _HostUnits {
    /// A BCP 47 locale; each amount's CLDR unit ("hour", "minute") and value; the width (0 wide,
    /// 1 abbreviated, 2 condensed abbreviated, 3 narrow); the fewest integer digits; and the
    /// fraction digits. Nil when it has none.
    nonisolated(unsafe) package static var host: ((_ locale: String, _ amounts: [(unit: String, value: Double)], _ width: Int,
                                                   _ integerDigits: Int, _ fractionDigits: Int) -> String?)?

    /// A unit's name around a number in a language other than English (Intl.NumberFormat's unit
    /// style): a BCP 47 locale, the CLDR unit ("kilometer"), the value (which picks the plural
    /// form) and the width (0 wide, 1 abbreviated, 2 narrow); what comes before the number and
    /// after it. Nil when it has none.
    nonisolated(unsafe) package static var measure: ((_ locale: String, _ unit: String, _ value: Double, _ width: Int) -> (before: String, after: String)?)?

    /// CLDR's unit names for Foundation's unit symbols, as Intl takes them.
    static let cldrUnits: [String: String] = [
        "km": "kilometer", "m": "meter", "cm": "centimeter", "mm": "millimeter", "in": "inch", "ft": "foot", "yd": "yard",
        "mi": "mile", "smi": "mile-scandinavian", "kg": "kilogram", "g": "gram", "oz": "ounce", "lb": "pound", "st": "stone",
        "°C": "celsius", "°F": "fahrenheit", "L": "liter", "mL": "milliliter", "gal": "gallon", "fl oz": "fluid-ounce",
        "km/h": "kilometer-per-hour", "mph": "mile-per-hour", "m/s": "meter-per-second", "hr": "hour", "min": "minute",
        "s": "second", "ms": "millisecond", "B": "byte", "kB": "kilobyte", "MB": "megabyte", "GB": "gigabyte", "TB": "terabyte",
        "ha": "hectare", "ac": "acre", "°": "degree",
    ]

    /// A unit's name and what goes before it, in a language other than English, from the host
    /// (width 0 wide, 1 abbreviated, 2 narrow); nil in English, for a unit Intl doesn't name, or
    /// where the name would come before the number.
    package static func unitName(symbol: String, value: Double, width: Int, localeIdentifier: String,
                                 host: ((String, String, Double, Int) -> (before: String, after: String)?)? = measure) -> (unit: String, separator: String)? {
        guard let host, let tag = otherLanguage(localeIdentifier), let unit = cldrUnits[symbol] else { return nil }
        guard let parts = host(tag, unit, value, width), parts.before.isEmpty, !parts.after.isEmpty else { return nil }
        let separator = String(parts.after.prefix { $0.isWhitespace })
        return (String(parts.after.dropFirst(separator.count)), separator)
    }

    /// The BCP 47 tag of a locale whose language isn't English.
    package static func otherLanguage(_ identifier: String) -> String? {
        let tag = _ListPatterns.bcp47(identifier)
        let language = tag.prefix { $0 != "-" }.lowercased()
        return language.isEmpty || language == "en" ? nil : tag
    }

    /// The text through the host, for a language other than English.
    package static func text(localeIdentifier: String, amounts: [(unit: String, value: Double)], width: Int, integerDigits: Int, fractionDigits: Int,
                             host: ((String, [(unit: String, value: Double)], Int, Int, Int) -> String?)? = host) -> String? {
        let tag = _ListPatterns.bcp47(localeIdentifier)
        let language = tag.prefix { $0 != "-" }.lowercased()
        guard let host, !language.isEmpty, language != "en", !amounts.isEmpty else { return nil }
        return host(tag, amounts, width, integerDigits, fractionDigits)
    }
}

package enum _ListPatterns {
    /// The host's list formatter for a language the table doesn't carry: a BCP 47 locale, the
    /// items, "or" rather than "and", and the width (0 standard, 1 short, 2 narrow).
    nonisolated(unsafe) package static var host: ((_ locale: String, _ items: [String], _ or: Bool, _ width: Int) -> String?)?

    /// The languages the table carries.
    private static let carried: Set<String> = ["en", "de", "fr", "es", "it", "pt", "nl", "sv", "da", "nb", "no", "nn", "ru", "pl", "zh", "ja"]

    /// A locale identifier as BCP 47 ("fr_CA@calendar=…" is "fr-CA").
    package static func bcp47(_ identifier: String) -> String {
        String(identifier.prefix { $0 != "@" }).replacingOccurrences(of: "_", with: "-")
    }

    /// One language's patterns: what joins two items, what joins the items before the last,
    /// and what joins the last.
    private struct Patterns {
        var two: String
        var middle: String
        var end: String
    }

    /// The patterns for `listType` ("and" when `or` is false) and `width` (0 standard, 1 short,
    /// 2 narrow) in the language of `localeIdentifier`.
    private static func patterns(_ localeIdentifier: String, or: Bool, width: Int) -> Patterns {
        let language = localeIdentifier.split(whereSeparator: { $0 == "_" || $0 == "-" }).first.map(String.init)?.lowercased() ?? "en"
        let isOr = or
        func words(_ andWord: String, _ orWord: String) -> Patterns {
            let word = isOr ? orWord : andWord
            return Patterns(two: " \(word) ", middle: ", ", end: " \(word) ")
        }
        switch language {
        case "de": return words("und", "oder")
        case "fr": return words("et", "ou")
        case "es": return words("y", "o")
        case "it": return words("e", "o")
        case "pt": return words("e", "ou")
        case "nl": return words("en", "of")
        case "sv": return words("och", "eller")
        case "da": return words("og", "eller")
        case "nb", "no", "nn": return words("og", "eller")
        case "ru": return words("и", "или")
        case "pl": return words("i", "lub")
        case "zh": return or ? Patterns(two: "或", middle: "、", end: "或") : Patterns(two: "和", middle: "、", end: "和")
        case "ja": return or ? Patterns(two: "または", middle: "、", end: "、または") : Patterns(two: "、", middle: "、", end: "、")
        default:
            switch (or, width) {
            case (true, _): return Patterns(two: " or ", middle: ", ", end: ", or ")
            case (false, 1): return Patterns(two: " & ", middle: ", ", end: ", & ")
            case (false, 2): return Patterns(two: ", ", middle: ", ", end: ", ")
            default: return Patterns(two: " and ", middle: ", ", end: ", and ")
            }
        }
    }

    /// The items joined as the locale's prose ("a, b, and c"; "a, b und c").
    package static func join(_ items: [String], or: Bool = false, width: Int = 0, localeIdentifier: String) -> String {
        let language = localeIdentifier.split(whereSeparator: { $0 == "_" || $0 == "-" }).first.map(String.init)?.lowercased() ?? "en"
        if !carried.contains(language), items.count > 1, let text = host?(bcp47(localeIdentifier), items, or, width) { return text }
        let patterns = patterns(localeIdentifier, or: or, width: width)
        let spanish = localeIdentifier.lowercased().hasPrefix("es")
        func joiner(_ pattern: String, before next: String) -> String {
            guard spanish else { return pattern }
            if pattern == " y ", startsWithI(next) { return " e " }
            if pattern == " o ", startsWithO(next) { return " u " }
            return pattern
        }
        switch items.count {
        case 0: return ""
        case 1: return items[0]
        case 2: return items[0] + joiner(patterns.two, before: items[1]) + items[1]
        default:
            let last = items[items.count - 1]
            return items.dropLast().joined(separator: patterns.middle) + joiner(patterns.end, before: last) + last
        }
    }

    /// Whether a Spanish word starts with the sound of "i" ("Inés", "hijo"), as ICU decides:
    /// "i" or "hi", except "hi" before a vowel ("hielo").
    private static func startsWithI(_ word: String) -> Bool {
        let text = word.lowercased()
        if text.hasPrefix("i") || text.hasPrefix("í") { return true }
        guard text.hasPrefix("hi") || text.hasPrefix("hí") else { return false }
        let after = text.dropFirst(2).first
        return !(after.map { "aeiouáéíóú".contains($0) } ?? false)
    }

    /// Whether a Spanish word starts with the sound of "o" ("otro", "hora", "8", "11").
    private static func startsWithO(_ word: String) -> Bool {
        let text = word.lowercased()
        if text.hasPrefix("o") || text.hasPrefix("ó") || text.hasPrefix("ho") || text.hasPrefix("hó") || text.hasPrefix("8") { return true }
        // "11" read as "once".
        return text.prefix(while: \.isNumber) == "11"
    }
}
