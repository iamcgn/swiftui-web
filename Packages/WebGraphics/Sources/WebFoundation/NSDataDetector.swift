// `NSDataDetector` on wasm (AcknowList's license parser: the first link in a license's text,
// `NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)`). Foundation's
// detectors are Apple's data-detection engine; this one finds links, phone numbers and dates by a
// scan of the UTF-16 code units (the ranges an `NSString` indexes by), and finds nothing for
// addresses or transit information.
//
// A link is what Foundation's link detector takes for one in running text: an address with a
// scheme (`https://…`, `ftp://…`), one starting `www.` (an `http` URL), an email address
// (a `mailto:` URL) or a bare host on a common top-level domain (`github.com/…`, an `http`
// URL), with sentence punctuation after it left off. Foundation's subclasses
// `NSRegularExpression`; that class is final here, so the detector stands alone with the same
// matching methods.
#if os(WASI)
/// Foundation's name for the bit set of `NSTextCheckingResult.CheckingType` raw values.
public typealias NSTextCheckingTypes = UInt64
public let NSTextCheckingAllSystemTypes: NSTextCheckingTypes = 0xffff_ffff
public let NSTextCheckingAllCustomTypes: NSTextCheckingTypes = 0xffff_ffff << 32
public let NSTextCheckingAllTypes: NSTextCheckingTypes = .max

/// A specialized regular expression object that matches natural language text for
/// predefined data patterns (links, here).
public final class NSDataDetector: @unchecked Sendable {
    /// The checking types the detector was made for.
    public let checkingTypes: NSTextCheckingTypes

    public struct _Error: Error, CustomStringConvertible {
        public let description: String
    }

    /// A detector for `checkingTypes`; throws when none of them is a kind a data detector
    /// finds (date, address, link, phone number, transit information), as Foundation's does.
    public init(types checkingTypes: NSTextCheckingTypes) throws {
        let detectable: NSTextCheckingResult.CheckingType = [.date, .address, .link, .phoneNumber, .transitInformation]
        guard checkingTypes & detectable.rawValue != 0 else {
            throw _Error(description: "NSDataDetector: none of the checking types \(checkingTypes) is one a data detector finds")
        }
        self.checkingTypes = checkingTypes
    }

    /// Every link, phone number and date (of the kinds asked for) in the range of the string,
    /// in order, none overlapping another.
    public func matches(in string: String, options: NSRegularExpression.MatchingOptions = [], range: NSRange) -> [NSTextCheckingResult] {
        let units = Array(string.utf16)
        let start = max(0, min(range.location, units.count))
        let end = max(start, min(range.location + range.length, units.count))
        var found: [NSTextCheckingResult] = []
        if checkingTypes & NSTextCheckingResult.CheckingType.link.rawValue != 0 { found += links(units, start, end, options) }
        if checkingTypes & NSTextCheckingResult.CheckingType.phoneNumber.rawValue != 0 {
            found += _PhoneScan.numbers(in: units, start: start, end: end)
        }
        if checkingTypes & NSTextCheckingResult.CheckingType.date.rawValue != 0 {
            found += _DateScan.dates(in: units, start: start, end: end, reference: Date())
        }
        found.sort { $0.range.location != $1.range.location ? $0.range.location < $1.range.location : $0.range.length > $1.range.length }
        var results: [NSTextCheckingResult] = []
        var covered = start
        for result in found where result.range.location >= covered {
            if options.contains(.anchored), result.range.location != start { break }
            results.append(result)
            covered = result.range.location + result.range.length
        }
        return results
    }

    private func links(_ units: [UInt16], _ start: Int, _ end: Int, _ options: NSRegularExpression.MatchingOptions) -> [NSTextCheckingResult] {
        var results: [NSTextCheckingResult] = []
        var index = start
        while index < end {
            if index == start || !_LinkScan.isWordUnit(units[index - 1]),
               let found = _LinkScan.link(in: units, at: index, end: end) {
                if !options.contains(.anchored) || index == start {
                    results.append(.linkCheckingResult(range: NSRange(location: index, length: found.length), url: found.url))
                }
                index += found.length
            } else {
                index += 1
            }
        }
        return results
    }

    public func firstMatch(in string: String, options: NSRegularExpression.MatchingOptions = [], range: NSRange) -> NSTextCheckingResult? {
        matches(in: string, options: options, range: range).first
    }

    public func numberOfMatches(in string: String, options: NSRegularExpression.MatchingOptions = [], range: NSRange) -> Int {
        matches(in: string, options: options, range: range).count
    }

    public func rangeOfFirstMatch(in string: String, options: NSRegularExpression.MatchingOptions = [], range: NSRange) -> NSRange {
        firstMatch(in: string, options: options, range: range)?.range ?? .notFound
    }

    public func enumerateMatches(in string: String, options: NSRegularExpression.MatchingOptions = [], range: NSRange,
                                 using block: (NSTextCheckingResult?, NSRegularExpression.MatchingFlags, UnsafeMutablePointer<ObjCBool>) -> Void) {
        var stop = ObjCBool(false)
        for match in matches(in: string, options: options, range: range) {
            block(match, [], &stop)
            if stop.boolValue { break }
        }
    }
}

/// The link scan over UTF-16 code units.
enum _LinkScan {
    static func isLetter(_ u: UInt16) -> Bool { (u >= 0x41 && u <= 0x5A) || (u >= 0x61 && u <= 0x7A) }
    static func isDigit(_ u: UInt16) -> Bool { u >= 0x30 && u <= 0x39 }
    static func isWordUnit(_ u: UInt16) -> Bool { isLetter(u) || isDigit(u) || u == 0x5F || u > 0x7F }
    static func lower(_ u: UInt16) -> UInt16 { u >= 0x41 && u <= 0x5A ? u + 0x20 : u }

    /// A host's characters: letters, digits, hyphens and dots (and anything beyond ASCII, for
    /// internationalized names).
    static func isHostUnit(_ u: UInt16) -> Bool { isLetter(u) || isDigit(u) || u == 0x2D || u == 0x2E || u > 0x7F }

    /// What may run on in an address after its host: anything but space, controls and the
    /// characters that delimit an address in text (`<`, `>`, `"`, backtick, braces, `|`, `\`, `^`).
    static func isAddressUnit(_ u: UInt16) -> Bool {
        if u <= 0x20 || u == 0x7F { return false }
        switch u {
        case 0x22, 0x3C, 0x3E, 0x60, 0x7B, 0x7D, 0x7C, 0x5C, 0x5E: return false
        case 0x00A0, 0x2028, 0x2029, 0x3000: return false
        default: return true
        }
    }

    /// An email's local part: letters, digits and `. _ % + -`.
    static func isLocalUnit(_ u: UInt16) -> Bool {
        isLetter(u) || isDigit(u) || u == 0x2E || u == 0x5F || u == 0x25 || u == 0x2B || u == 0x2D
    }

    /// The top-level domains a bare host is taken as a link for.
    static let domains: Set<String> = ["com", "org", "net", "edu", "gov", "io", "dev", "app", "co", "me", "info", "biz",
                                       "uk", "de", "fr", "jp", "ca", "au", "us", "eu", "ly", "gl", "gg", "xyz", "ai"]

    /// The link starting at `index`: its length in code units and its URL.
    static func link(in units: [UInt16], at index: Int, end: Int) -> (length: Int, url: URL)? {
        // `mailto:` and the address: the scheme is part of the link.
        let mailto: [UInt16] = [0x6D, 0x61, 0x69, 0x6C, 0x74, 0x6F, 0x3A]
        if index + mailto.count < end, (0..<mailto.count).allSatisfy({ lower(units[index + $0]) == mailto[$0] }),
           let found = emailLink(in: units, at: index + mailto.count, end: end) {
            return (found.0 + mailto.count, found.1)
        }
        if let found = schemeLink(in: units, at: index, end: end) { return found }
        if let found = emailLink(in: units, at: index, end: end) { return found }
        return hostLink(in: units, at: index, end: end)
    }

    /// `scheme://rest`, a scheme of a letter then letters, digits, `+`, `-` or `.`.
    static func schemeLink(in units: [UInt16], at index: Int, end: Int) -> (Int, URL)? {
        guard isLetter(units[index]) else { return nil }
        var cursor = index + 1
        while cursor < end, isLetter(units[cursor]) || isDigit(units[cursor]) || units[cursor] == 0x2B || units[cursor] == 0x2D || units[cursor] == 0x2E {
            cursor += 1
        }
        guard cursor - index >= 2, cursor + 3 < end, units[cursor] == 0x3A, units[cursor + 1] == 0x2F, units[cursor + 2] == 0x2F,
              isAddressUnit(units[cursor + 3]) else { return nil }
        return address(in: units, from: index, after: cursor + 3, end: end, prefix: "")
    }

    /// `www.host…`, an `http` URL.
    static func hostLink(in units: [UInt16], at index: Int, end: Int) -> (Int, URL)? {
        var cursor = index
        while cursor < end, isHostUnit(units[cursor]) { cursor += 1 }
        // The host without a trailing dot (the end of a sentence).
        var hostEnd = cursor
        while hostEnd > index, units[hostEnd - 1] == 0x2E { hostEnd -= 1 }
        guard hostEnd > index else { return nil }
        let host = String(decoding: units[index..<hostEnd], as: UTF16.self)
        let labels = host.split(separator: ".", omittingEmptySubsequences: false)
        guard labels.count >= 2, !labels.contains(where: \.isEmpty) else { return nil }
        let isWWW = labels[0].lowercased() == "www" && labels.count >= 3
        guard isWWW || domains.contains(labels[labels.count - 1].lowercased()) else { return nil }
        // A bare host's labels are letters, digits and hyphens.
        if !isWWW {
            for label in labels where label.utf16.contains(where: { !(isLetter($0) || isDigit($0) || $0 == 0x2D) }) { return nil }
        }
        if hostEnd < end, units[hostEnd] == 0x40 { return nil }
        return address(in: units, from: index, after: hostEnd, end: end, prefix: "http://")
    }

    /// `local@host.domain`, a `mailto:` URL.
    static func emailLink(in units: [UInt16], at index: Int, end: Int) -> (Int, URL)? {
        guard isLocalUnit(units[index]), units[index] != 0x2E else { return nil }
        var cursor = index
        while cursor < end, isLocalUnit(units[cursor]) { cursor += 1 }
        guard cursor < end, units[cursor] == 0x40, units[cursor - 1] != 0x2E else { return nil }
        let hostStart = cursor + 1
        var hostEnd = hostStart
        while hostEnd < end, isLetter(units[hostEnd]) || isDigit(units[hostEnd]) || units[hostEnd] == 0x2D || units[hostEnd] == 0x2E {
            hostEnd += 1
        }
        while hostEnd > hostStart, units[hostEnd - 1] == 0x2E || units[hostEnd - 1] == 0x2D { hostEnd -= 1 }
        guard hostEnd > hostStart else { return nil }
        let host = String(decoding: units[hostStart..<hostEnd], as: UTF16.self)
        let labels = host.split(separator: ".", omittingEmptySubsequences: false)
        guard labels.count >= 2, !labels.contains(where: \.isEmpty), let tld = labels.last, tld.count >= 2,
              tld.utf16.allSatisfy(isLetter) else { return nil }
        let text = String(decoding: units[index..<hostEnd], as: UTF16.self)
        guard let url = URL(string: "mailto:" + text) else { return nil }
        return (hostEnd - index, url)
    }

    /// The address from `start`, running on from `after` over address characters, without
    /// trailing sentence punctuation or a closing bracket it did not open.
    static func address(in units: [UInt16], from start: Int, after: Int, end: Int, prefix: String) -> (Int, URL)? {
        var cursor = after
        while cursor < end, isAddressUnit(units[cursor]) { cursor += 1 }
        while cursor > after {
            let last = units[cursor - 1]
            switch last {
            case 0x2E, 0x2C, 0x3B, 0x3A, 0x21, 0x3F, 0x27, 0x2A:
                cursor -= 1
                continue
            case 0x29, 0x5D:
                let open: UInt16 = last == 0x29 ? 0x28 : 0x5B
                var opens = 0, closes = 0
                for u in units[start..<cursor] { if u == open { opens += 1 } else if u == last { closes += 1 } }
                if closes > opens { cursor -= 1; continue }
            default: break
            }
            break
        }
        let text = String(decoding: units[start..<cursor], as: UTF16.self)
        guard let url = URL(string: prefix + text) else { return nil }
        return (cursor - start, url)
    }
}
#endif

#if os(WASI)
/// Phone numbers in running text: "+1 (555) 123-4567", "555-123-4567", "(555) 123 4567",
/// "555.123.4567", "+44 20 7946 0958", "555-1234". Digits with the usual separators, ten (or a
/// leading 1 and ten), seven as three and four, or eight to fifteen after a plus sign; a run
/// next to a letter or another digit, or written as a date, is no number.
enum _PhoneScan {
    static func numbers(in units: [UInt16], start: Int, end: Int) -> [NSTextCheckingResult] {
        var results: [NSTextCheckingResult] = []
        var index = start
        while index < end {
            let unit = units[index]
            let opens = unit == 0x2B || unit == 0x28 || _LinkScan.isDigit(unit)
            let afterBoundary = index == start || !(_LinkScan.isWordUnit(units[index - 1]) || units[index - 1] == 0x2B)
            guard opens, afterBoundary, let length = number(units, index, end) else { index += 1; continue }
            let text = String(decoding: units[index..<(index + length)], as: UTF16.self)
            results.append(.phoneNumberCheckingResult(range: NSRange(location: index, length: length), phoneNumber: text))
            index += length
        }
        return results
    }

    /// The length of the phone number starting at `index`, if one does.
    private static func number(_ units: [UInt16], _ index: Int, _ end: Int) -> Int? {
        var cursor = index
        var digits = 0
        var lastDigit = -1
        var separators: [UInt16] = []
        let plus = units[index] == 0x2B
        if plus { cursor += 1 }
        while cursor < end {
            let unit = units[cursor]
            if _LinkScan.isDigit(unit) {
                digits += 1
                lastDigit = cursor
            } else if unit == 0x20 || unit == 0x2D || unit == 0x2E || unit == 0x28 || unit == 0x29 {
                // A separator, never two spaces or two marks in a row.
                if cursor > index, !_LinkScan.isDigit(units[cursor - 1]), unit != 0x28, units[cursor - 1] != 0x29 { break }
                separators.append(unit)
            } else {
                break
            }
            cursor += 1
        }
        guard lastDigit >= 0 else { return nil }
        let length = lastDigit + 1 - index
        if lastDigit + 1 < end, _LinkScan.isWordUnit(units[lastDigit + 1]) { return nil }
        let marks = separators.filter { $0 != 0x20 }
        // "2026-12-30" and "12.5.2026" are dates, not numbers.
        if !plus, digits == 8 { return nil }
        if plus { return (8...15).contains(digits) ? length : nil }
        if digits == 10 || (digits == 11 && units[index] == 0x31) { return separators.isEmpty && digits == 10 ? nil : length }
        if digits == 7, marks == [0x2D] { return length }
        return nil
    }
}

/// Dates in running English text: "January 5, 2027", "Jan 5", "5 January 2027", "1/5/2027",
/// "2027-01-05", "today", "tomorrow", "next Friday", with a time after them ("at 3pm",
/// "3:30 PM", "at 10:30", "at noon"), or a time alone ("at 5pm", today). A date without a time
/// is at noon, as Foundation's detector gives one; a month and day without a year is the next
/// one on or after the reference day.
enum _DateScan {
    struct Token {
        let text: String     // lowercased
        let start: Int
        let end: Int
        let isNumber: Bool
        let isWord: Bool
    }

    static let months = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]
    static let weekdays = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"]

    static func month(_ word: String) -> Int? {
        let names = ["january", "february", "march", "april", "may", "june", "july", "august", "september", "october", "november", "december"]
        if let full = names.firstIndex(of: word) { return full + 1 }
        if word == "sept" { return 9 }
        if word.count == 3, let short = months.firstIndex(of: word) { return short + 1 }
        return nil
    }

    static func weekday(_ word: String) -> Int? {
        if let full = weekdays.firstIndex(of: word) { return full + 1 }
        let short = ["sun", "mon", "tue", "wed", "thu", "fri", "sat"]
        if let index = short.firstIndex(of: word) { return index + 1 }
        if ["tues"].contains(word) { return 3 }
        if ["thur", "thurs"].contains(word) { return 5 }
        return nil
    }

    static func tokens(_ units: [UInt16], _ start: Int, _ end: Int) -> [Token] {
        var tokens: [Token] = []
        var index = start
        while index < end {
            let unit = units[index]
            if unit == 0x20 || unit == 0x0A || unit == 0x09 || unit == 0xA0 { index += 1; continue }
            var stop = index + 1
            let digit = _LinkScan.isDigit(unit), letter = _LinkScan.isLetter(unit)
            if digit { while stop < end, _LinkScan.isDigit(units[stop]) { stop += 1 } }
            else if letter { while stop < end, _LinkScan.isLetter(units[stop]) { stop += 1 } }
            let text = String(decoding: units[index..<stop], as: UTF16.self).lowercased()
            tokens.append(Token(text: text, start: index, end: stop, isNumber: digit, isWord: letter))
            index = stop
        }
        return tokens
    }

    static func dates(in units: [UInt16], start: Int, end: Int, reference: Date) -> [NSTextCheckingResult] {
        let tokens = tokens(units, start, end)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone.current
        let today = calendar.dateComponents([.year, .month, .day, .weekday], from: reference)
        var results: [NSTextCheckingResult] = []
        var i = 0
        func number(_ k: Int) -> Int? { k < tokens.count && tokens[k].isNumber ? Int(tokens[k].text) : nil }
        func word(_ k: Int) -> String? { k < tokens.count && tokens[k].isWord ? tokens[k].text : nil }
        func punct(_ k: Int, _ mark: String) -> Bool { k < tokens.count && tokens[k].text == mark }
        func adjacent(_ a: Int, _ b: Int) -> Bool { b < tokens.count && tokens[a].end == tokens[b].start }
        func startsWord(_ k: Int) -> Bool {
            let at = tokens[k].start
            return at == start || !_LinkScan.isWordUnit(units[at - 1])
        }
        while i < tokens.count {
            guard startsWord(i) else { i += 1; continue }
            var year: Int?, month: Int?, day: Int?
            var next = i
            var relativeDays: Int?
            var weekdayTarget: Int?
            // A weekday before a date ("Friday, January 5") is part of it.
            var k = i
            if let w = word(k), weekday(w) != nil, let _ = word(k + (punct(k + 1, ",") ? 2 : 1)).flatMap(Self.month) {
                k += punct(k + 1, ",") ? 2 : 1
            }
            if let m = word(k).flatMap(Self.month), let d = number(k + (punct(k + 1, ".") ? 2 : 1)), (1...31).contains(d) {
                var cursor = k + (punct(k + 1, ".") ? 3 : 2)
                if let suffix = word(cursor), ["st", "nd", "rd", "th"].contains(suffix), adjacent(cursor - 1, cursor) { cursor += 1 }
                let yearAt = punct(cursor, ",") ? cursor + 1 : cursor
                if let y = number(yearAt), tokens[yearAt].text.count == 4 { year = y; cursor = yearAt + 1 }
                (month, day, next) = (m, d, cursor)
            } else if let d = number(i), (1...31).contains(d) {
                var cursor = i + 1
                if let suffix = word(cursor), ["st", "nd", "rd", "th"].contains(suffix), adjacent(i, cursor) { cursor += 1 }
                if let m = word(cursor).flatMap(Self.month), tokens[cursor].text.count >= 3 {
                    cursor += 1
                    if punct(cursor, ".") { cursor += 1 }
                    let yearAt = punct(cursor, ",") ? cursor + 1 : cursor
                    if let y = number(yearAt), tokens[yearAt].text.count == 4 { year = y; cursor = yearAt + 1 }
                    (month, day, next) = (m, d, cursor)
                } else if punct(i + 1, "/"), let d2 = number(i + 2), punct(i + 3, "/"), let y = number(i + 4),
                          adjacent(i, i + 1), adjacent(i + 1, i + 2), adjacent(i + 2, i + 3), adjacent(i + 3, i + 4),
                          (1...12).contains(d), (1...31).contains(d2), [2, 4].contains(tokens[i + 4].text.count) {
                    (month, day, year, next) = (d, d2, y < 100 ? 2000 + y : y, i + 5)
                }
            } else if let y = number(i), tokens[i].text.count == 4, punct(i + 1, "-"), let m = number(i + 2), punct(i + 3, "-"), let d = number(i + 4),
                      adjacent(i, i + 1), adjacent(i + 1, i + 2), adjacent(i + 2, i + 3), adjacent(i + 3, i + 4),
                      (1...12).contains(m), (1...31).contains(d) {
                (year, month, day, next) = (y, m, d, i + 5)
            }
            if month == nil, let w = word(i) {
                switch w {
                case "today", "tonight": relativeDays = 0; next = i + 1
                case "tomorrow": relativeDays = 1; next = i + 1
                case "yesterday": relativeDays = -1; next = i + 1
                default:
                    var cursor = i
                    var skipWeek = false
                    if w == "next" || w == "this", let target = word(i + 1).flatMap(Self.weekday) {
                        skipWeek = w == "next"
                        weekdayTarget = target
                        cursor = i + 2
                    } else if weekdays.contains(w), let target = weekday(w) {
                        weekdayTarget = target
                        cursor = i + 1
                    }
                    if let target = weekdayTarget, let current = today.weekday {
                        var ahead = (target - current + 7) % 7
                        if skipWeek && ahead == 0 { ahead = 7 }
                        relativeDays = ahead
                        next = cursor
                    }
                }
            }
            // A time after the date, or on its own with a.m. or p.m.
            var hour: Int?, minute = 0
            var timeEnd = next
            let hasDate = month != nil || relativeDays != nil
            var t = next
            if punct(t, ",") { t += 1 }
            let sawAt = word(t) == "at"
            if sawAt { t += 1 }
            if let w = word(t), w == "noon" || w == "midnight", sawAt || hasDate {
                hour = w == "noon" ? 12 : 0
                timeEnd = t + 1
            } else if let h = number(t), (0...23).contains(h) {
                var cursor = t + 1
                var hasMinutes = false
                if punct(cursor, ":"), let m = number(cursor + 1), tokens[cursor + 1].text.count == 2, m < 60 {
                    minute = m; cursor += 2; hasMinutes = true
                }
                var period: String?
                if let p = word(cursor), p == "am" || p == "pm" { period = p; cursor += 1 }
                else if let p = word(cursor), p == "a" || p == "p", punct(cursor + 1, "."), word(cursor + 2) == "m" {
                    period = p + "m"; cursor += punct(cursor + 3, ".") ? 4 : 3
                }
                if let period, (1...12).contains(h) {
                    hour = h % 12 + (period == "pm" ? 12 : 0)
                    timeEnd = cursor
                } else if hasMinutes, sawAt || hasDate {
                    hour = h
                    timeEnd = cursor
                }
            }
            guard hasDate || hour != nil else { i += 1; continue }
            var components = DateComponents()
            if let month, let day {
                var y = year ?? today.year ?? 2000
                if year == nil, let thisMonth = today.month, let thisDay = today.day, (month, day) < (thisMonth, thisDay) { y += 1 }
                components.year = y
                components.month = month
                components.day = day
            } else {
                let base = calendar.date(byAdding: .day, value: relativeDays ?? 0, to: reference) ?? reference
                let parts = calendar.dateComponents([.year, .month, .day], from: base)
                components.year = parts.year
                components.month = parts.month
                components.day = parts.day
            }
            components.hour = hour ?? 12
            components.minute = hour == nil ? 0 : minute
            guard let date = calendar.date(from: components) else { i += 1; continue }
            let last = hour != nil ? timeEnd - 1 : next - 1
            let range = NSRange(location: tokens[i].start, length: tokens[last].end - tokens[i].start)
            results.append(.dateCheckingResult(range: range, date: date))
            i = last + 1
        }
        return results
    }
}
#endif
