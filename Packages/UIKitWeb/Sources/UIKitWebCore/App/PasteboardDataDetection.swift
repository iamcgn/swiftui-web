// Data detection on the pasteboard, iOS 15's half: DataDetection's matches (`DDMatch` and its
// eight kinds) and `UIPasteboard.DetectedValues`, with the key-path forms of detectPatterns,
// detectedPatterns, detectValues and detectedValues. The kinds and their properties are
// Apple's (developer.apple.com, DataDetection and UIPasteboard.DetectedValues); the rules that
// find them in an item's text are our own (PasteboardDetection.swift has the first six):
//   postalAddress      a street number, one to five words and a street type (St, Avenue, Rd...),
//                      with an optional unit, then optionally a city, a US state and a ZIP code
//   calendarEvent      an English date (January 5, 2027 / 5 Jan / 1/5/2027 / 2027-01-05, today,
//                      tomorrow, a weekday), with an optional time or time range; a date with no
//                      time is an all-day event; a missing year is the next such date
//   shipmentTrackingNumber  UPS (1Z and 16 letters or digits), USPS (20 to 22 digits starting
//                      with 9, or two letters, nine digits and US), FedEx (12 or 15 digits) and
//                      DHL (10 digits) when the text names the carrier
//   flightNumber       a known airline's two-character code and one to four digits (UA 123)
//   moneyAmount        an amount with a currency symbol or ISO code before or after it
// The detector is not Apple's, so what it finds in freer text can differ (modelled, not
// measured). Through the pattern-keyed API, iOS reports flight and tracking numbers as arrays of
// strings (here: the matched strings), money amounts as a string and a Double, and calendar
// events as dates, time zones and an all-day flag (here: the matches, which hold exactly
// those); postal addresses come as their matches.
import WebFoundation

/// A piece of text that the data detection matched as a common type of data.
public class DDMatch: Hashable, CustomStringConvertible, CustomDebugStringConvertible, @unchecked Sendable {
    /// The part of the original text that matched.
    public let matchedString: String

    init(matchedString: String) { self.matchedString = matchedString }

    public static func == (lhs: DDMatch, rhs: DDMatch) -> Bool { lhs === rhs }
    public func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
    public var description: String { "<\(type(of: self)): \(matchedString)>" }
    public var debugDescription: String { description }
}

/// A web link.
public final class DDMatchLink: DDMatch, @unchecked Sendable {
    public let url: URL
    init(matchedString: String, url: URL) { self.url = url; super.init(matchedString: matchedString) }
}

/// A phone number.
public final class DDMatchPhoneNumber: DDMatch, @unchecked Sendable {
    public let phoneNumber: String
    /// A category such as Home or Work: none in plain text.
    public let label: String?
    init(matchedString: String, phoneNumber: String, label: String? = nil) {
        self.phoneNumber = phoneNumber
        self.label = label
        super.init(matchedString: matchedString)
    }
}

/// An email address.
public final class DDMatchEmailAddress: DDMatch, @unchecked Sendable {
    public let emailAddress: String
    /// A category such as Home or Work: none in plain text.
    public let label: String?
    init(matchedString: String, emailAddress: String, label: String? = nil) {
        self.emailAddress = emailAddress
        self.label = label
        super.init(matchedString: matchedString)
    }
}

/// A postal address, with the parts it holds.
public final class DDMatchPostalAddress: DDMatch, @unchecked Sendable {
    public let street: String?
    public let city: String?
    public let state: String?
    public let postalCode: String?
    public let country: String?
    init(matchedString: String, street: String?, city: String?, state: String?, postalCode: String?, country: String?) {
        self.street = street
        self.city = city
        self.state = state
        self.postalCode = postalCode
        self.country = country
        super.init(matchedString: matchedString)
    }
}

/// A calendar date or date range.
public final class DDMatchCalendarEvent: DDMatch, @unchecked Sendable {
    public let isAllDay: Bool
    public let startDate: Date?
    public let startTimeZone: TimeZone?
    public let endDate: Date?
    public let endTimeZone: TimeZone?
    init(matchedString: String, isAllDay: Bool, startDate: Date?, startTimeZone: TimeZone?, endDate: Date?, endTimeZone: TimeZone?) {
        self.isAllDay = isAllDay
        self.startDate = startDate
        self.startTimeZone = startTimeZone
        self.endDate = endDate
        self.endTimeZone = endTimeZone
        super.init(matchedString: matchedString)
    }
}

/// A parcel's carrier and tracking number.
public final class DDMatchShipmentTrackingNumber: DDMatch, @unchecked Sendable {
    public let carrier: String
    public let trackingNumber: String
    init(matchedString: String, carrier: String, trackingNumber: String) {
        self.carrier = carrier
        self.trackingNumber = trackingNumber
        super.init(matchedString: matchedString)
    }
}

/// An airline and flight number.
public final class DDMatchFlightNumber: DDMatch, @unchecked Sendable {
    public let airline: String
    public let flightNumber: String
    init(matchedString: String, airline: String, flightNumber: String) {
        self.airline = airline
        self.flightNumber = flightNumber
        super.init(matchedString: matchedString)
    }
}

/// An amount of money and its ISO currency code.
public final class DDMatchMoneyAmount: DDMatch, @unchecked Sendable {
    public let amount: Double
    public let currency: String
    init(matchedString: String, amount: Double, currency: String) {
        self.amount = amount
        self.currency = currency
        super.init(matchedString: matchedString)
    }
}

extension UIPasteboard {
    /// The common types of data the detection matched in a pasteboard item.
    public struct DetectedValues {
        /// The key paths of the patterns that matched.
        public internal(set) var patterns: Set<PartialKeyPath<DetectedValues>> = []
        public internal(set) var probableWebSearch: String = ""
        public internal(set) var probableWebURL: String = ""
        public internal(set) var number: Double?
        public internal(set) var links: [DDMatchLink] = []
        public internal(set) var phoneNumbers: [DDMatchPhoneNumber] = []
        public internal(set) var emailAddresses: [DDMatchEmailAddress] = []
        public internal(set) var postalAddresses: [DDMatchPostalAddress] = []
        public internal(set) var calendarEvents: [DDMatchCalendarEvent] = []
        public internal(set) var shipmentTrackingNumbers: [DDMatchShipmentTrackingNumber] = []
        public internal(set) var flightNumbers: [DDMatchFlightNumber] = []
        public internal(set) var moneyAmounts: [DDMatchMoneyAmount] = []

        /// Each key path and the pattern it stands for.
        static var keyPathPatterns: [(PartialKeyPath<DetectedValues>, DetectionPattern)] {
            [(\DetectedValues.probableWebURL, .probableWebURL), (\DetectedValues.probableWebSearch, .probableWebSearch),
             (\DetectedValues.number, .number), (\DetectedValues.links, .link), (\DetectedValues.phoneNumbers, .phoneNumber),
             (\DetectedValues.emailAddresses, .emailAddress), (\DetectedValues.postalAddresses, .postalAddress),
             (\DetectedValues.calendarEvents, .calendarEvent), (\DetectedValues.shipmentTrackingNumbers, .shipmentTrackingNumber),
             (\DetectedValues.flightNumbers, .flightNumber), (\DetectedValues.moneyAmounts, .moneyAmount)]
        }

        /// What `text` holds for `keyPaths`.
        init(_ text: String?, _ keyPaths: Set<PartialKeyPath<DetectedValues>>) {
            let pairs = Self.keyPathPatterns.filter { keyPaths.contains($0.0) }
            let scan = PasteboardScan(text, Set(pairs.map(\.1)))
            for (keyPath, pattern) in pairs where scan.found.contains(pattern) { patterns.insert(keyPath) }
            probableWebURL = scan.probableWebURL ?? ""
            probableWebSearch = scan.probableWebSearch ?? ""
            number = scan.number
            links = scan.links
            phoneNumbers = scan.phoneNumbers
            emailAddresses = scan.emailAddresses
            postalAddresses = scan.postalAddresses
            calendarEvents = scan.calendarEvents
            shipmentTrackingNumbers = scan.trackingNumbers
            flightNumbers = scan.flightNumbers
            moneyAmounts = scan.moneyAmounts
        }
    }

    /// Which of the key paths' patterns the first item holds.
    @available(*, deprecated, message: "Use detectedPatterns(for:)")
    public func detectPatterns(for keyPaths: Set<PartialKeyPath<DetectedValues>>,
                               completionHandler: @escaping (Result<Set<PartialKeyPath<DetectedValues>>, any Error>) -> Void) {
        completionHandler(.success(DetectedValues(itemTexts.first ?? nil, keyPaths).patterns))
    }

    /// Which of the key paths' patterns each item of `itemSet` holds (every item for nil).
    @available(*, deprecated, message: "Use detectedPatterns(for:inItemSet:)")
    public func detectPatterns(for keyPaths: Set<PartialKeyPath<DetectedValues>>, inItemSet itemSet: IndexSet?,
                               completionHandler: @escaping (Result<[Set<PartialKeyPath<DetectedValues>>], any Error>) -> Void) {
        completionHandler(.success(texts(in: itemSet).map { DetectedValues($0, keyPaths).patterns }))
    }

    public func detectedPatterns(for keyPaths: Set<PartialKeyPath<DetectedValues>>) async throws -> Set<PartialKeyPath<DetectedValues>> {
        DetectedValues(itemTexts.first ?? nil, keyPaths).patterns
    }

    public func detectedPatterns(for keyPaths: Set<PartialKeyPath<DetectedValues>>, inItemSet itemSet: IndexSet?) async throws -> [Set<PartialKeyPath<DetectedValues>>] {
        texts(in: itemSet).map { DetectedValues($0, keyPaths).patterns }
    }

    /// The values the first item holds for the key paths.
    public func detectValues(for keyPaths: Set<PartialKeyPath<DetectedValues>>,
                             completionHandler: @escaping (Result<DetectedValues, any Error>) -> Void) {
        completionHandler(.success(DetectedValues(itemTexts.first ?? nil, keyPaths)))
    }

    /// The values each item of `itemSet` holds for the key paths (every item for nil).
    public func detectValues(for keyPaths: Set<PartialKeyPath<DetectedValues>>, inItemSet itemSet: IndexSet?,
                             completionHandler: @escaping (Result<[DetectedValues], any Error>) -> Void) {
        completionHandler(.success(texts(in: itemSet).map { DetectedValues($0, keyPaths) }))
    }

    public func detectedValues(for keyPaths: Set<PartialKeyPath<DetectedValues>>) async throws -> DetectedValues {
        DetectedValues(itemTexts.first ?? nil, keyPaths)
    }

    public func detectedValues(for keyPaths: Set<PartialKeyPath<DetectedValues>>, inItemSet itemSet: IndexSet?) async throws -> [DetectedValues] {
        texts(in: itemSet).map { DetectedValues($0, keyPaths) }
    }
}

/// Everything one item's text holds for a set of patterns.
struct PasteboardScan {
    var found: Set<UIPasteboard.DetectionPattern> = []
    var probableWebURL: String?
    var probableWebSearch: String?
    var number: Double?
    var links: [DDMatchLink] = []
    var phoneNumbers: [DDMatchPhoneNumber] = []
    var emailAddresses: [DDMatchEmailAddress] = []
    var postalAddresses: [DDMatchPostalAddress] = []
    var calendarEvents: [DDMatchCalendarEvent] = []
    var trackingNumbers: [DDMatchShipmentTrackingNumber] = []
    var flightNumbers: [DDMatchFlightNumber] = []
    var moneyAmounts: [DDMatchMoneyAmount] = []

    init(_ text: String?, _ patterns: Set<UIPasteboard.DetectionPattern>, now: Date = Date()) {
        guard let text, !text.isEmpty else { return }
        let trimmed = PasteboardPatterns.trimmed(text)
        let isAddress = PasteboardPatterns.isAddress(trimmed)
        if patterns.contains(.probableWebURL), isAddress { probableWebURL = trimmed; found.insert(.probableWebURL) }
        if patterns.contains(.probableWebSearch), !isAddress, !trimmed.isEmpty { probableWebSearch = trimmed; found.insert(.probableWebSearch) }
        if patterns.contains(.number), let value = Double(trimmed), value.isFinite { number = value; found.insert(.number) }
        let words = PasteboardPatterns.words(text)
        if patterns.contains(.link) {
            links = words.filter(PasteboardPatterns.isAddress).compactMap { word in PasteboardPatterns.url(word).map { DDMatchLink(matchedString: word, url: $0) } }
            if !links.isEmpty { found.insert(.link) }
        }
        if patterns.contains(.emailAddress) {
            emailAddresses = words.filter(PasteboardPatterns.isEmailAddress).map { DDMatchEmailAddress(matchedString: $0, emailAddress: $0) }
            if !emailAddresses.isEmpty { found.insert(.emailAddress) }
        }
        if patterns.contains(.phoneNumber) {
            phoneNumbers = PasteboardPatterns.phoneNumbers(in: text).map { DDMatchPhoneNumber(matchedString: $0, phoneNumber: $0) }
            if !phoneNumbers.isEmpty { found.insert(.phoneNumber) }
        }
        if patterns.contains(.moneyAmount) {
            moneyAmounts = DataDetectionRules.moneyAmounts(in: text)
            if !moneyAmounts.isEmpty { found.insert(.moneyAmount) }
        }
        if patterns.contains(.flightNumber) {
            flightNumbers = DataDetectionRules.flightNumbers(in: text)
            if !flightNumbers.isEmpty { found.insert(.flightNumber) }
        }
        if patterns.contains(.shipmentTrackingNumber) {
            trackingNumbers = DataDetectionRules.trackingNumbers(in: text)
            if !trackingNumbers.isEmpty { found.insert(.shipmentTrackingNumber) }
        }
        if patterns.contains(.postalAddress) {
            postalAddresses = DataDetectionRules.postalAddresses(in: text)
            if !postalAddresses.isEmpty { found.insert(.postalAddress) }
        }
        if patterns.contains(.calendarEvent) {
            calendarEvents = DataDetectionRules.calendarEvents(in: text, now: now)
            if !calendarEvents.isEmpty { found.insert(.calendarEvent) }
        }
    }
}

/// The rules for the iOS 15 kinds.
enum DataDetectionRules {
    // MARK: Money

    static let currencySymbols: [Character: String] = ["$": "USD", "€": "EUR", "£": "GBP", "¥": "JPY", "₹": "INR", "₩": "KRW", "₽": "RUB", "₺": "TRY", "₪": "ILS", "₫": "VND", "₱": "PHP", "฿": "THB"]
    static let dollarPrefixes: [String: String] = ["US": "USD", "C": "CAD", "CA": "CAD", "A": "AUD", "AU": "AUD", "NZ": "NZD", "HK": "HKD", "S": "SGD", "R": "BRL", "MX": "MXN"]
    static let currencyCodes: Set<String> = ["USD", "EUR", "GBP", "JPY", "CAD", "AUD", "CHF", "CNY", "INR", "MXN", "KRW", "SEK", "NOK",
                                             "DKK", "NZD", "BRL", "RUB", "HKD", "SGD", "ZAR", "PLN", "TRY", "ILS", "THB", "PHP", "CZK", "HUF"]

    /// A number starting at `start`: digits with single commas or dots between them. The last
    /// separator is the decimal point when it has one or two digits after it, or when it is the
    /// only dot; the rest group thousands.
    static func number(in characters: [Character], at start: Int) -> (end: Int, value: Double)? {
        guard start < characters.count, characters[start].isASCII, characters[start].isNumber else { return nil }
        var end = start
        while end < characters.count {
            let c = characters[end]
            if c.isASCII, c.isNumber { end += 1; continue }
            if c == "," || c == ".", end + 1 < characters.count, characters[end + 1].isASCII, characters[end + 1].isNumber { end += 1; continue }
            break
        }
        let run = characters[start..<end]
        let separators = run.indices.filter { run[$0] == "," || run[$0] == "." }
        var digits = run.filter { $0.isNumber }.map(String.init).joined()
        if let last = separators.last {
            let after = end - last - 1
            let dots = separators.filter { run[$0] == "." }.count
            let isDecimal = after <= 2 || (run[last] == "." && dots == 1 && separators.count == 1 && after != 3)
            if isDecimal { digits.insert(".", at: digits.index(digits.endIndex, offsetBy: -after)) }
        }
        guard let value = Double(digits) else { return nil }
        return (end, value)
    }

    static func isWordCharacter(_ c: Character) -> Bool { c.isLetter || c.isNumber }

    static func moneyAmounts(in text: String) -> [DDMatchMoneyAmount] {
        let characters = Array(text)
        var found: [DDMatchMoneyAmount] = []
        var index = 0
        func match(_ start: Int, _ end: Int, _ amount: Double, _ currency: String) {
            found.append(DDMatchMoneyAmount(matchedString: String(characters[start..<end]), amount: amount, currency: currency))
            index = end
        }
        func skipSpace(_ at: Int) -> Int { at < characters.count && characters[at] == " " ? at + 1 : at }
        func code(at start: Int) -> String? {
            guard start + 3 <= characters.count else { return nil }
            let word = String(characters[start..<start + 3])
            guard currencyCodes.contains(word), start + 3 == characters.count || !isWordCharacter(characters[start + 3]) else { return nil }
            return word
        }
        while index < characters.count {
            let c = characters[index]
            let before: Character = index > 0 ? characters[index - 1] : " "
            // A symbol before the amount: $5, € 12,50, US$20.
            if let currency = currencySymbols[c] {
                var start = index
                var resolved = currency
                if c == "$" {
                    var letters = index
                    while letters > 0, characters[letters - 1].isUppercase { letters -= 1 }
                    let prefix = String(characters[letters..<index])
                    if let code = dollarPrefixes[prefix], letters == 0 || !isWordCharacter(characters[letters - 1]) { start = letters; resolved = code }
                }
                if start == index, isWordCharacter(before) { index += 1; continue }
                if case let (end, amount)? = number(in: characters, at: skipSpace(index + 1)), end == characters.count || !characters[end].isLetter {
                    match(start, end, amount, resolved)
                    continue
                }
                index += 1
                continue
            }
            // A code before the amount: USD 20.
            if c.isUppercase, !isWordCharacter(before), let code = code(at: index),
               let (end, amount) = number(in: characters, at: skipSpace(index + 3)) {
                match(index, end, amount, code)
                continue
            }
            // A symbol or code after the amount: 12,50 €, 20 CHF.
            if c.isASCII, c.isNumber, !isWordCharacter(before), before != ".", before != "," {
                if case let (end, amount)? = number(in: characters, at: index) {
                    let after = skipSpace(end)
                    if after < characters.count, let currency = currencySymbols[characters[after]] {
                        match(index, after + 1, amount, currency)
                        continue
                    }
                    if let code = code(at: after) {
                        match(index, after + 3, amount, code)
                        continue
                    }
                    index = end
                    continue
                }
            }
            index += 1
        }
        return found
    }

    // MARK: Flights

    /// Airlines by their two-character IATA code.
    static let airlines: [String: String] = [
        "AA": "American Airlines", "UA": "United Airlines", "DL": "Delta Air Lines", "WN": "Southwest Airlines",
        "B6": "JetBlue Airways", "AS": "Alaska Airlines", "F9": "Frontier Airlines", "NK": "Spirit Airlines",
        "HA": "Hawaiian Airlines", "AC": "Air Canada", "WS": "WestJet", "AM": "Aeromexico", "BA": "British Airways",
        "VS": "Virgin Atlantic", "AF": "Air France", "KL": "KLM", "LH": "Lufthansa", "LX": "Swiss", "OS": "Austrian Airlines",
        "SK": "SAS", "AY": "Finnair", "EI": "Aer Lingus", "IB": "Iberia", "TP": "TAP Air Portugal", "FR": "Ryanair",
        "U2": "easyJet", "TK": "Turkish Airlines", "EK": "Emirates", "QR": "Qatar Airways", "EY": "Etihad Airways",
        "QF": "Qantas", "NZ": "Air New Zealand", "SQ": "Singapore Airlines", "CX": "Cathay Pacific", "NH": "ANA",
        "JL": "Japan Airlines", "KE": "Korean Air", "OZ": "Asiana Airlines", "CA": "Air China", "MU": "China Eastern Airlines",
        "CZ": "China Southern Airlines", "AI": "Air India", "LA": "LATAM Airlines", "AV": "Avianca", "CM": "Copa Airlines",
    ]

    static func flightNumbers(in text: String) -> [DDMatchFlightNumber] {
        let characters = Array(text)
        var found: [DDMatchFlightNumber] = []
        var index = 0
        while index + 2 < characters.count {
            let before: Character = index > 0 ? characters[index - 1] : " "
            let code = String(characters[index..<index + 2])
            guard !isWordCharacter(before), let airline = airlines[code] else { index += 1; continue }
            var digitsStart = index + 2
            if digitsStart < characters.count, characters[digitsStart] == " " { digitsStart += 1 }
            var end = digitsStart
            while end < characters.count, characters[end].isASCII, characters[end].isNumber { end += 1 }
            let count = end - digitsStart
            guard (1...4).contains(count), end == characters.count || !isWordCharacter(characters[end]) else { index += 1; continue }
            found.append(DDMatchFlightNumber(matchedString: String(characters[index..<end]), airline: airline, flightNumber: String(characters[digitsStart..<end])))
            index = end
        }
        return found
    }

    // MARK: Tracking numbers

    static func trackingNumbers(in text: String) -> [DDMatchShipmentTrackingNumber] {
        let lower = text.lowercased()
        let namesFedEx = lower.contains("fedex"), namesDHL = lower.contains("dhl")
        let characters = Array(text)
        var found: [DDMatchShipmentTrackingNumber] = []
        var index = 0
        while index < characters.count {
            let before: Character = index > 0 ? characters[index - 1] : " "
            guard !isWordCharacter(before), isWordCharacter(characters[index]) else { index += 1; continue }
            // A run of letters and digits, with single spaces between groups of digits.
            var end = index
            while end < characters.count {
                if isWordCharacter(characters[end]) { end += 1; continue }
                if characters[end] == " ", end + 1 < characters.count, characters[end + 1].isNumber, end > index, characters[end - 1].isNumber { end += 1; continue }
                break
            }
            let written = String(characters[index..<end])
            let compact = written.filter { $0 != " " }
            let allDigits = compact.allSatisfy { $0.isASCII && $0.isNumber }
            var carrier: String?
            if compact.count == 18, compact.hasPrefix("1Z"), compact.allSatisfy({ $0.isASCII && ($0.isNumber || $0.isUppercase) }) {
                carrier = "UPS"
            } else if allDigits, (20...22).contains(compact.count), compact.hasPrefix("9") {
                carrier = "USPS"
            } else if compact.count == 13, compact.hasSuffix("US"), compact.prefix(2).allSatisfy(\.isUppercase),
                      compact.dropFirst(2).prefix(9).allSatisfy({ $0.isASCII && $0.isNumber }) {
                carrier = "USPS"
            } else if allDigits, namesFedEx, compact.count == 12 || compact.count == 15 {
                carrier = "FedEx"
            } else if allDigits, namesDHL, compact.count == 10 {
                carrier = "DHL"
            }
            if let carrier, !written.contains(" ") || allDigits {
                found.append(DDMatchShipmentTrackingNumber(matchedString: written, carrier: carrier, trackingNumber: compact))
            }
            index = end
        }
        return found
    }

    // MARK: Postal addresses

    static let streetTypes: Set<String> = ["st", "street", "ave", "avenue", "av", "rd", "road", "blvd", "boulevard", "dr", "drive",
                                           "ln", "lane", "way", "ct", "court", "pl", "place", "pkwy", "parkway", "hwy", "highway",
                                           "ter", "terrace", "cir", "circle", "sq", "square", "trl", "trail", "loop", "row"]
    static let unitWords: Set<String> = ["apt", "apartment", "suite", "ste", "unit", "fl", "floor", "rm", "room"]
    static let states: Set<String> = ["AL", "AK", "AZ", "AR", "CA", "CO", "CT", "DE", "FL", "GA", "HI", "ID", "IL", "IN", "IA", "KS",
                                      "KY", "LA", "ME", "MD", "MA", "MI", "MN", "MS", "MO", "MT", "NE", "NV", "NH", "NJ", "NM", "NY",
                                      "NC", "ND", "OH", "OK", "OR", "PA", "RI", "SC", "SD", "TN", "TX", "UT", "VT", "VA", "WA", "WV",
                                      "WI", "WY", "DC", "PR"]

    /// A word of the text, where it sits, and whether a comma or line break comes before it.
    struct Token {
        var text: String
        var start: Int
        var end: Int
        var breakBefore: Bool
        /// The word without an opening bracket before it or a full stop, closing bracket, question
        /// or exclamation mark after it.
        var bare: String { String(text.dropFirst(leading).dropLast(trailing)) }
        /// Where the bare word ends in the text.
        var bareEnd: Int { end - trailing }
        var bareStart: Int { start + leading }
        private var leading: Int { text.prefix { $0 == "(" }.count }
        private var trailing: Int { min(text.reversed().prefix { ".)?!".contains($0) }.count, text.count - leading) }
    }

    static func tokens(_ characters: [Character]) -> [Token] {
        var tokens: [Token] = []
        var index = 0
        var pendingBreak = false
        while index < characters.count {
            let c = characters[index]
            if c == "," || c == "\n" || c == ";" { pendingBreak = true; index += 1; continue }
            if c.isWhitespace { index += 1; continue }
            var end = index
            while end < characters.count, !characters[end].isWhitespace, characters[end] != ",", characters[end] != ";" { end += 1 }
            tokens.append(Token(text: String(characters[index..<end]), start: index, end: end, breakBefore: pendingBreak))
            pendingBreak = false
            index = end
        }
        return tokens
    }

    static func postalAddresses(in text: String) -> [DDMatchPostalAddress] {
        let characters = Array(text)
        let tokens = Self.tokens(characters)
        var found: [DDMatchPostalAddress] = []
        var index = 0
        func isHouseNumber(_ word: String) -> Bool {
            let digits = word.prefix { $0.isASCII && $0.isNumber }
            let rest = word.dropFirst(digits.count)
            return (1...6).contains(digits.count) && rest.count <= 1 && rest.allSatisfy(\.isLetter)
        }
        func isZip(_ word: String) -> Bool {
            let parts = word.split(separator: "-", omittingEmptySubsequences: false)
            guard let first = parts.first, first.count == 5, first.allSatisfy({ $0.isASCII && $0.isNumber }) else { return false }
            return parts.count == 1 || (parts.count == 2 && parts[1].count == 4 && parts[1].allSatisfy { $0.isASCII && $0.isNumber })
        }
        while index < tokens.count {
            guard isHouseNumber(tokens[index].bare) else { index += 1; continue }
            // One to five words, then the street type.
            var typeAt: Int?
            var cursor = index + 1
            while cursor < tokens.count, cursor <= index + 6, !tokens[cursor].breakBefore {
                let word = tokens[cursor].bare
                if cursor > index + 1, streetTypes.contains(word.lowercased()) { typeAt = cursor; break }
                guard let first = word.first, first.isUppercase || first.isNumber else { break }
                cursor += 1
            }
            guard let type = typeAt else { index += 1; continue }
            var last = type
            // A unit: Apt 4B, Suite 200, #12.
            if last + 1 < tokens.count, !tokens[last + 1].breakBefore || unitWords.contains(tokens[last + 1].bare.lowercased()) {
                let word = tokens[last + 1].bare
                if word.hasPrefix("#"), word.count > 1 { last += 1 } else if unitWords.contains(word.lowercased()), last + 2 < tokens.count { last += 2 }
            }
            let street = tokens[index...last].map(\.bare).joined(separator: " ")
            var city: String?, state: String?, zip: String?, country: String?
            // A city after a break, then a state, then a ZIP code.
            var next = last + 1
            if next < tokens.count, tokens[next].breakBefore {
                var cityWords: [String] = []
                var probe = next
                while probe < tokens.count, probe < next + 4, let first = tokens[probe].bare.first, first.isUppercase,
                      !(states.contains(tokens[probe].bare) && !cityWords.isEmpty), probe == next || !tokens[probe].breakBefore {
                    cityWords.append(tokens[probe].bare)
                    probe += 1
                }
                if !cityWords.isEmpty, probe < tokens.count, states.contains(tokens[probe].bare) {
                    city = cityWords.joined(separator: " ")
                    state = tokens[probe].bare
                    next = probe + 1
                    last = probe
                    if next < tokens.count, isZip(tokens[next].bare) { zip = tokens[next].bare; last = next; next += 1 }
                    if next < tokens.count, tokens[next].breakBefore, ["USA", "US", "U.S.A", "U.S"].contains(tokens[next].bare) || tokens[next].bare == "United" {
                        if tokens[next].bare == "United", next + 1 < tokens.count, tokens[next + 1].bare == "States" {
                            country = "United States"; last = next + 1
                        } else if tokens[next].bare != "United" {
                            country = tokens[next].bare; last = next
                        }
                    }
                }
            }
            found.append(DDMatchPostalAddress(matchedString: String(characters[tokens[index].bareStart..<max(tokens[last].bareEnd, tokens[index].bareStart)]),
                                              street: street, city: city, state: state, postalCode: zip, country: country))
            index = last + 1
        }
        return found
    }

    // MARK: Calendar events

    static let months: [String: Int] = ["jan": 1, "january": 1, "feb": 2, "february": 2, "mar": 3, "march": 3, "apr": 4, "april": 4,
                                        "may": 5, "jun": 6, "june": 6, "jul": 7, "july": 7, "aug": 8, "august": 8, "sep": 9, "sept": 9,
                                        "september": 9, "oct": 10, "october": 10, "nov": 11, "november": 11, "dec": 12, "december": 12]
    /// Weekdays by their full names (short ones are ordinary words too often: sun, sat, wed).
    static let weekdays: [String: Int] = ["sunday": 1, "monday": 2, "tuesday": 3, "wednesday": 4, "thursday": 5, "friday": 6, "saturday": 7]

    /// A day of the month written as a word: 5, 5th, 21st.
    static func dayOfMonth(_ word: String) -> Int? {
        var digits = Substring(word.lowercased())
        for suffix in ["st", "nd", "rd", "th"] where digits.hasSuffix(suffix) { digits = digits.dropLast(2) }
        guard let day = Int(digits), (1...31).contains(day) else { return nil }
        return day
    }

    /// A time of day written as one or two words: 3pm, 3 pm, 3:30 PM, 15:00, noon, midnight.
    /// Returns the hour, the minute and how many tokens it used.
    static func time(_ tokens: [Token], at index: Int) -> (hour: Int, minute: Int, used: Int)? {
        guard index < tokens.count else { return nil }
        let word = tokens[index].bare.lowercased()
        if word == "noon" { return (12, 0, 1) }
        if word == "midnight" { return (0, 0, 1) }
        var body = Substring(word)
        var meridiem: String?
        var used = 1
        for suffix in ["am", "pm", "a.m", "p.m"] where body.hasSuffix(suffix) {
            meridiem = String(suffix.prefix(1))
            body = body.dropLast(suffix.count)
            break
        }
        if meridiem == nil, index + 1 < tokens.count, !tokens[index + 1].breakBefore {
            let next = tokens[index + 1].bare.lowercased()
            if ["am", "pm", "a.m", "p.m"].contains(next) { meridiem = String(next.prefix(1)); used = 2 }
        }
        let parts = body.split(separator: ":", omittingEmptySubsequences: false)
        guard (1...2).contains(parts.count), let hour = Int(parts[0]), parts[0].count <= 2 else { return nil }
        let minute = parts.count == 2 ? Int(parts[1]) : 0
        guard let minute, (0...59).contains(minute), parts.count == 1 || parts[1].count == 2 else { return nil }
        if let meridiem {
            guard (1...12).contains(hour) else { return nil }
            return ((hour % 12) + (meridiem == "p" ? 12 : 0), minute, used)
        }
        // A bare hour is a time only with minutes (15:00), not as a lone number.
        guard parts.count == 2, (0...23).contains(hour) else { return nil }
        return (hour, minute, used)
    }

    static func calendarEvents(in text: String, now: Date) -> [DDMatchCalendarEvent] {
        let characters = Array(text)
        let tokens = Self.tokens(characters)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone.current
        let today = calendar.startOfDay(for: now)
        let thisYear = calendar.component(.year, from: now)
        var found: [DDMatchCalendarEvent] = []

        func day(_ year: Int?, _ month: Int, _ dayNumber: Int) -> Date? {
            var components = DateComponents(year: year ?? thisYear, month: month, day: dayNumber)
            guard var date = calendar.date(from: components) else { return nil }
            // The date must exist (no 31 February).
            guard calendar.component(.day, from: date) == dayNumber else { return nil }
            if year == nil, date < today {
                components.year = thisYear + 1
                date = calendar.date(from: components) ?? date
            }
            return date
        }
        /// January 5[, 2027] or 5 January [2027].
        func monthDay(at i: Int) -> (day: Date, used: Int)? {
            guard i < tokens.count else { return nil }
            let first = tokens[i].bare.lowercased()
            if let month = months[first], i + 1 < tokens.count, !tokens[i + 1].breakBefore,
               let dayNumber = dayOfMonth(tokens[i + 1].bare) {
                var used = 2
                var year: Int?
                if i + 2 < tokens.count, tokens[i + 2].bare.count == 4, let y = Int(tokens[i + 2].bare) { year = y; used = 3 }
                if let date = day(year, month, dayNumber) { return (date, used) }
            }
            if let dayNumber = dayOfMonth(tokens[i].bare), i + 1 < tokens.count, !tokens[i + 1].breakBefore,
               let month = months[tokens[i + 1].bare.lowercased()] {
                var used = 2
                var year: Int?
                if i + 2 < tokens.count, !tokens[i + 2].breakBefore, tokens[i + 2].bare.count == 4, let y = Int(tokens[i + 2].bare) { year = y; used = 3 }
                if let date = day(year, month, dayNumber) { return (date, used) }
            }
            return nil
        }
        /// A date starting at token `i`: the day and how many tokens it used.
        func date(at i: Int) -> (day: Date, used: Int)? {
            guard i < tokens.count else { return nil }
            let word = tokens[i].bare
            let lower = word.lowercased()
            if lower == "today" { return (today, 1) }
            if lower == "tomorrow" { return (calendar.date(byAdding: .day, value: 1, to: today) ?? today, 1) }
            var weekdayAt = i
            if lower == "next", i + 1 < tokens.count, weekdays[tokens[i + 1].bare.lowercased()] != nil { weekdayAt = i + 1 }
            if let weekday = weekdays[tokens[weekdayAt].bare.lowercased()] {
                let current = calendar.component(.weekday, from: today)
                var ahead = (weekday - current + 7) % 7
                if weekdayAt > i, ahead == 0 { ahead = 7 }
                let day = calendar.date(byAdding: .day, value: ahead, to: today) ?? today
                // A weekday may be followed by its date (Friday, January 5): the date wins.
                if weekdayAt + 1 < tokens.count, let dated = monthDay(at: weekdayAt + 1) { return (dated.day, weekdayAt - i + 1 + dated.used) }
                return (day, weekdayAt - i + 1)
            }
            if let dated = monthDay(at: i) { return dated }
            // Numbers: 2027-01-05, 1/5/2027, 1/5.
            let dashes = word.split(separator: "-")
            if dashes.count == 3, dashes[0].count == 4, let y = Int(dashes[0]), let m = Int(dashes[1]), let d = Int(dashes[2]),
               (1...12).contains(m), let date = day(y, m, d) { return (date, 1) }
            let slashes = word.split(separator: "/")
            if (2...3).contains(slashes.count), let first = Int(slashes[0]), let second = Int(slashes[1]) {
                var year: Int?
                if slashes.count == 3 {
                    guard let y = Int(slashes[2]) else { return nil }
                    year = slashes[2].count == 2 ? 2000 + y : y
                }
                // Month first, as in the US, unless the first number can't be a month.
                let (m, d) = first > 12 ? (second, first) : (first, second)
                if (1...12).contains(m), let date = day(year, m, d) { return (date, 1) }
            }
            return nil
        }
        let rangeWords: Set<String> = ["-", "–", "—", "to", "until", "till", "through", "thru"]

        var index = 0
        while index < tokens.count {
            guard case let (startDay, used)? = date(at: index) else { index += 1; continue }
            var last = index + used - 1
            var cursor = last + 1
            var start = startDay
            var end: Date?
            var allDay = true
            // A time: [at|@|from|,] 3pm [- 4pm].
            var timeAt = cursor
            if timeAt < tokens.count, ["at", "@", "from", "by"].contains(tokens[timeAt].bare.lowercased()) { timeAt += 1 }
            if case let (hour, minute, timeUsed)? = time(tokens, at: timeAt) {
                allDay = false
                start = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: startDay) ?? startDay
                last = timeAt + timeUsed - 1
                cursor = last + 1
                // An end time: - 4pm, to 5:30 PM, or 3pm-4pm in one word is handled below.
                if cursor + 1 < tokens.count, rangeWords.contains(tokens[cursor].bare.lowercased()),
                   case let (endHour, endMinute, endUsed)? = time(tokens, at: cursor + 1) {
                    var endDate = calendar.date(bySettingHour: endHour, minute: endMinute, second: 0, of: startDay) ?? startDay
                    if endDate < start { endDate = calendar.date(byAdding: .day, value: 1, to: endDate) ?? endDate }
                    end = endDate
                    last = cursor + endUsed
                }
            } else if cursor + 1 < tokens.count, rangeWords.contains(tokens[cursor].bare.lowercased()), case let (endDay, endUsed)? = date(at: cursor + 1), endDay >= startDay {
                // A range of days: January 5 to January 7.
                end = endDay
                last = cursor + endUsed
            }
            let matchStart = tokens[index].bareStart
            found.append(DDMatchCalendarEvent(matchedString: String(characters[matchStart..<max(tokens[last].bareEnd, matchStart)]),
                                              isAllDay: allDay, startDate: start, startTimeZone: allDay ? nil : calendar.timeZone,
                                              endDate: end, endTimeZone: allDay || end == nil ? nil : calendar.timeZone))
            index = last + 1
        }
        return found
    }
}
