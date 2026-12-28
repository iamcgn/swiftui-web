// Pattern detection on the pasteboard (UIPasteboard.detectPatterns and detectValues, iOS 14
// and 15): what kinds of content the items hold, found without reading them out, as a paste
// button or a "Paste and Go" decides from. Each item's text (its string, or its URL's address)
// is read here by our own rules:
//   probableWebURL     the text, trimmed, is one address: an http(s) URL, or a host name with a
//                      dot and a top-level domain of two letters or more (value: the text)
//   probableWebSearch  text that is not a probable web URL (value: the text)
//   number             the trimmed text reads as a number (value: an NSNumber)
//   link               an address anywhere in the text (value: the first, as a URL)
//   emailAddress       a word of the form name@host.domain (value: the first, as a string)
//   phoneNumber        a run of 7 to 15 digits with spaces, dots, dashes, brackets and a
//                      leading + between them (value: the first, as written)
// Postal addresses, calendar events, tracking and flight numbers and money amounts are never
// detected (no data detector here). The completion runs at once on the main actor.
import WebFoundation

extension UIPasteboard {
    /// A kind of content to look for.
    public struct DetectionPattern: RawRepresentable, Hashable, Sendable {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }
        public static let probableWebURL = DetectionPattern(rawValue: "com.apple.uikit.pasteboard-detection-pattern.probable-web-url")
        public static let probableWebSearch = DetectionPattern(rawValue: "com.apple.uikit.pasteboard-detection-pattern.probable-web-search")
        public static let number = DetectionPattern(rawValue: "com.apple.uikit.pasteboard-detection-pattern.number")
        public static let link = DetectionPattern(rawValue: "com.apple.uikit.pasteboard-detection-pattern.link")
        public static let phoneNumber = DetectionPattern(rawValue: "com.apple.uikit.pasteboard-detection-pattern.phone-number")
        public static let emailAddress = DetectionPattern(rawValue: "com.apple.uikit.pasteboard-detection-pattern.email-address")
        public static let postalAddress = DetectionPattern(rawValue: "com.apple.uikit.pasteboard-detection-pattern.postal-address")
        public static let calendarEvent = DetectionPattern(rawValue: "com.apple.uikit.pasteboard-detection-pattern.calendar-event")
        public static let shipmentTrackingNumber = DetectionPattern(rawValue: "com.apple.uikit.pasteboard-detection-pattern.shipment-tracking-number")
        public static let flightNumber = DetectionPattern(rawValue: "com.apple.uikit.pasteboard-detection-pattern.flight-number")
        public static let moneyAmount = DetectionPattern(rawValue: "com.apple.uikit.pasteboard-detection-pattern.money-amount")
    }

    /// Which of `patterns` the first item holds.
    public func detectPatterns(for patterns: Set<DetectionPattern>, completionHandler: @escaping (Result<Set<DetectionPattern>, any Error>) -> Void) {
        completionHandler(.success(Set(detectedValues(in: itemTexts.first ?? nil, patterns).keys)))
    }

    /// Which of `patterns` each item of `itemSet` holds (every item for nil).
    public func detectPatterns(for patterns: Set<DetectionPattern>, inItemSet itemSet: IndexSet?, completionHandler: @escaping (Result<[Set<DetectionPattern>], any Error>) -> Void) {
        completionHandler(.success(texts(in: itemSet).map { Set(detectedValues(in: $0, patterns).keys) }))
    }

    /// The values the first item holds for `patterns`.
    public func detectValues(for patterns: Set<DetectionPattern>, completionHandler: @escaping (Result<[DetectionPattern: Any], any Error>) -> Void) {
        completionHandler(.success(detectedValues(in: itemTexts.first ?? nil, patterns)))
    }

    /// The values each item of `itemSet` holds for `patterns` (every item for nil).
    public func detectValues(for patterns: Set<DetectionPattern>, inItemSet itemSet: IndexSet?, completionHandler: @escaping (Result<[[DetectionPattern: Any]], any Error>) -> Void) {
        completionHandler(.success(texts(in: itemSet).map { detectedValues(in: $0, patterns) }))
    }

    public func detectedPatterns(for patterns: Set<DetectionPattern>) async throws -> Set<DetectionPattern> {
        Set(detectedValues(in: itemTexts.first ?? nil, patterns).keys)
    }

    public func detectedPatterns(for patterns: Set<DetectionPattern>, inItemSet itemSet: IndexSet?) async throws -> [Set<DetectionPattern>] {
        texts(in: itemSet).map { Set(detectedValues(in: $0, patterns).keys) }
    }

    public func detectedValues(for patterns: Set<DetectionPattern>) async throws -> [DetectionPattern: Any] {
        detectedValues(in: itemTexts.first ?? nil, patterns)
    }

    public func detectedValues(for patterns: Set<DetectionPattern>, inItemSet itemSet: IndexSet?) async throws -> [[DetectionPattern: Any]] {
        texts(in: itemSet).map { detectedValues(in: $0, patterns) }
    }

    private func texts(in itemSet: IndexSet?) -> [String?] {
        let texts = itemTexts
        guard let itemSet else { return texts }
        return itemSet.filter { texts.indices.contains($0) }.map { texts[$0] }
    }

    /// The values `text` holds for each of `patterns` it matches.
    func detectedValues(in text: String?, _ patterns: Set<DetectionPattern>) -> [DetectionPattern: Any] {
        guard let text, !text.isEmpty else { return [:] }
        var values: [DetectionPattern: Any] = [:]
        let trimmed = PasteboardPatterns.trimmed(text)
        let isAddress = PasteboardPatterns.isAddress(trimmed)
        if patterns.contains(.probableWebURL), isAddress { values[.probableWebURL] = trimmed }
        if patterns.contains(.probableWebSearch), !isAddress, !trimmed.isEmpty { values[.probableWebSearch] = trimmed }
        if patterns.contains(.number), let number = Double(trimmed), number.isFinite { values[.number] = NSNumber(value: number) }
        let words = PasteboardPatterns.words(text)
        if patterns.contains(.link), let address = words.first(where: PasteboardPatterns.isAddress), let url = PasteboardPatterns.url(address) { values[.link] = url }
        // Email addresses and phone numbers come as arrays of strings, every match in order, as
        // UIKit documents for these two patterns.
        if patterns.contains(.emailAddress) {
            let emails = words.filter(PasteboardPatterns.isEmailAddress)
            if !emails.isEmpty { values[.emailAddress] = emails }
        }
        if patterns.contains(.phoneNumber) {
            let phones = PasteboardPatterns.phoneNumbers(in: text)
            if !phones.isEmpty { values[.phoneNumber] = phones }
        }
        return values
    }
}

/// The rules the detection reads text by.
enum PasteboardPatterns {
    static func trimmed(_ text: String) -> String {
        String(text.drop(while: \.isWhitespace).reversed().drop(while: \.isWhitespace).reversed())
    }

    /// The text's words, with brackets, quotes and closing punctuation taken off their ends.
    static func words(_ text: String) -> [String] {
        let strip: Set<Character> = ["(", ")", "[", "]", "<", ">", "\"", "'", ",", ";", "!", "?"]
        return text.split(whereSeparator: \.isWhitespace).map { word in
            var word = Substring(word)
            while let first = word.first, strip.contains(first) { word = word.dropFirst() }
            while let last = word.last, strip.contains(last) || last == "." || last == ":" { word = word.dropLast() }
            return String(word)
        }.filter { !$0.isEmpty }
    }

    /// One address: an http(s) URL, or a host name (with a dot and a top-level domain of two
    /// letters or more), optionally with a port and a path.
    static func isAddress(_ text: String) -> Bool {
        guard !text.isEmpty, !text.contains(where: \.isWhitespace), !text.contains("@") || text.lowercased().hasPrefix("http") else { return false }
        let lower = text.lowercased()
        var rest = Substring(text)
        if lower.hasPrefix("https://") { rest = rest.dropFirst(8) } else if lower.hasPrefix("http://") { rest = rest.dropFirst(7) }
        let host = rest.prefix { $0 != "/" && $0 != "?" && $0 != "#" && $0 != ":" }
        let labels = host.split(separator: ".", omittingEmptySubsequences: false)
        guard labels.count >= 2, labels.allSatisfy({ !$0.isEmpty && $0.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" } }) else { return false }
        guard let tld = labels.last, tld.count >= 2, tld.allSatisfy(\.isLetter) else { return false }
        return true
    }

    static func url(_ address: String) -> URL? {
        let lower = address.lowercased()
        return URL(string: lower.hasPrefix("http://") || lower.hasPrefix("https://") ? address : "http://" + address)
    }

    static func isEmailAddress(_ word: String) -> Bool {
        let parts = word.split(separator: "@", omittingEmptySubsequences: false)
        guard parts.count == 2, let name = parts.first, !name.isEmpty,
              name.allSatisfy({ $0.isLetter || $0.isNumber || "._%+-".contains($0) }) else { return false }
        return isAddress(String(parts[1])) && !parts[1].contains("/")
    }

    /// The first run of 7 to 15 digits joined by spaces, dots, dashes and brackets, with an
    /// optional leading +, as written.
    /// Every phone number in the text, in order: 7 to 15 digits joined by spaces, dots, dashes
    /// or brackets, with nothing alphanumeric touching either end.
    static func phoneNumbers(in text: String) -> [String] {
        var found: [String] = []
        let joiners: Set<Character> = [" ", ".", "-", "(", ")"]
        let characters = Array(text)
        var index = 0
        while index < characters.count {
            let start = index
            guard characters[index].isNumber || characters[index] == "+" || characters[index] == "(" else { index += 1; continue }
            var end = index
            var digits = 0
            var cursor = index
            if characters[cursor] == "+" { cursor += 1 }
            while cursor < characters.count, characters[cursor].isASCII, characters[cursor].isNumber || joiners.contains(characters[cursor]) {
                if characters[cursor].isNumber { digits += 1; end = cursor }
                cursor += 1
            }
            let before = start > 0 ? characters[start - 1] : " "
            let after = end + 1 < characters.count ? characters[end + 1] : " "
            if (7...15).contains(digits), !before.isLetter, !before.isNumber, !after.isLetter, !after.isNumber {
                var number = String(characters[start...end])
                if number.hasPrefix("("), !number.contains(")") { number.removeFirst() }
                found.append(number)
            }
            index = max(cursor, index + 1)
        }
        return found
    }
}
