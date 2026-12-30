// Numbers in English words, as Foundation's spell-out style writes them in English: "one
// hundred twenty-three", "two thousand five", "minus seven", "three point one four". Used by
// NumberFormatter's spellOut style and DateComponentsFormatter's.

package enum _NumberWords {
    private static let ones = ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten",
                               "eleven", "twelve", "thirteen", "fourteen", "fifteen", "sixteen", "seventeen",
                               "eighteen", "nineteen"]
    private static let tens = ["", "", "twenty", "thirty", "forty", "fifty", "sixty", "seventy", "eighty", "ninety"]
    private static let scales: [(UInt64, String)] = [
        (1_000_000_000_000_000_000, "quintillion"), (1_000_000_000_000_000, "quadrillion"), (1_000_000_000_000, "trillion"),
        (1_000_000_000, "billion"), (1_000_000, "million"), (1_000, "thousand"),
    ]

    /// A whole number in words.
    package static func spell<I: BinaryInteger>(_ value: I) -> String {
        let words = spell(magnitude: UInt64(value.magnitude))
        return value < 0 ? "minus " + words : words
    }

    /// A number in words, its fraction digit by digit after "point" (to `maximumFractionDigits`).
    package static func spell(_ value: Double, maximumFractionDigits: Int = 6) -> String {
        guard value.isFinite else { return value.isNaN ? "NaN" : (value < 0 ? "minus infinity" : "infinity") }
        let negative = value < 0
        let digits = Swift.min(Swift.max(maximumFractionDigits, 0), 15)
        var scale = 1.0
        for _ in 0..<digits { scale *= 10 }
        let rounded = (abs(value) * scale).rounded() / scale
        guard rounded < 1.8e19 else { return (negative ? "minus " : "") + String(rounded) }
        let whole = rounded.rounded(.towardZero)
        var text = spell(magnitude: UInt64(whole))
        var fraction = ""
        var rest = rounded - whole
        for _ in 0..<digits where rest > 0.5 / scale {
            rest *= 10
            let digit = Int(rest.rounded(.towardZero) + 1e-9)
            fraction += " " + ones[Swift.min(digit, 9)]
            rest -= Double(Swift.min(digit, 9))
        }
        while fraction.hasSuffix(" zero") { fraction.removeLast(5) }
        if !fraction.isEmpty { text += " point" + fraction }
        return (negative && rounded != 0 ? "minus " : "") + text
    }

    private static func spell(magnitude: UInt64) -> String {
        if magnitude == 0 { return "zero" }
        var rest = magnitude
        var parts: [String] = []
        for (size, name) in scales where rest >= size {
            parts.append(belowThousand(Int(rest / size)) + " " + name)
            rest %= size
        }
        if rest > 0 { parts.append(belowThousand(Int(rest))) }
        return parts.joined(separator: " ")
    }

    private static func belowThousand(_ value: Int) -> String {
        if value < 20 { return ones[value] }
        if value < 100 { return tens[value / 10] + (value % 10 == 0 ? "" : "-" + ones[value % 10]) }
        return ones[value / 100] + " hundred" + (value % 100 == 0 ? "" : " " + belowThousand(value % 100))
    }
}
