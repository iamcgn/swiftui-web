// CSSearchQuery over the app's own indexes: the items an app indexed, searched with Core
// Spotlight's query language as an app searches its own content (`title == "trip*"cd &&
// keywords == "paris"c`). Comparisons of text attributes with == and != take * wildcards and the
// c (case), d (diacritics) and w (word) modifiers; numbers compare with ==, !=, <, >, <= and >=;
// terms join with && and ||, group in parentheses and negate with !. The attribute * is any of an
// item's text attributes. Results are new items carrying the attributes the query fetches, in the
// order the app indexed them, delivered to foundItemsHandler and then completionHandler when the
// query starts. A date attribute compares with a `$time` value (`$time.now`, `$time.now(-3600)`,
// `$time.today(-1)`, `$time.yesterday`, `$time.this_week`, `$time.this_month`, `$time.this_year`,
// each with an optional offset in its own unit, `$time.iso(2026-01-01T00:00:00Z)` and
// `$time.absolute(seconds since 2001)`) or with a plain number, read as seconds since 2001.

/// The errors a query reports.
public struct CSSearchQueryError: Error, Hashable, Sendable {
    public enum Code: Int, Sendable {
        case unknown = -2000
        case indexUnreachable = -2001
        case invalidQuery = -2002
        case cancelled = -2003
    }
    public let code: Code
    public init(_ code: Code) { self.code = code }
}

/// What a query fetches and what else it filters by.
open class CSSearchQueryContext: @unchecked Sendable {
    /// The attributes each found item carries.
    open var fetchAttributes: [String] = []
    /// Further queries every found item matches as well.
    open var filterQueries: [String] = []
    open var keyboardLanguage: String?
    public init() {}
}

/// A search of the app's indexed items.
open class CSSearchQuery: @unchecked Sendable {
    public let queryString: String
    private let attributes: [String]
    private let filters: [String]
    /// The items found, a batch at a time.
    open var foundItemsHandler: (([CSSearchableItem]) -> Void)?
    /// Called once the query finished: nil, or the error that stopped it.
    open var completionHandler: (((any Error)?) -> Void)?
    open private(set) var foundItemCount = 0
    open private(set) var isCancelled = false
    open var protectionClasses: [String] = []

    public init(queryString: String, attributes: [String]?) {
        self.queryString = queryString
        self.attributes = attributes ?? []
        self.filters = []
    }

    public init(queryString: String, queryContext: CSSearchQueryContext?) {
        self.queryString = queryString
        self.attributes = queryContext?.fetchAttributes ?? []
        self.filters = queryContext?.filterQueries ?? []
    }

    /// Runs the query over the app's indexes.
    open func start() {
        guard !isCancelled else { completionHandler?(CSSearchQueryError(.cancelled)); return }
        var expressions: [_QueryExpression] = []
        for text in [queryString] + filters {
            guard let expression = _QueryParser.parse(text) else {
                completionHandler?(CSSearchQueryError(.invalidQuery))
                return
            }
            expressions.append(expression)
        }
        let found = _IndexRegistry.shared.items().filter { item in expressions.allSatisfy { $0.matches(item) } }
        let results = found.map { _fetched($0, attributes: attributes) }
        foundItemCount += results.count
        if !results.isEmpty { foundItemsHandler?(results) }
        completionHandler?(isCancelled ? CSSearchQueryError(.cancelled) : nil)
    }

    open func cancel() { isCancelled = true }
}

/// Every index the app made, the default one included.
final class _IndexRegistry: @unchecked Sendable {
    static let shared = _IndexRegistry()
    private var indexes: [CSSearchableIndex] = []
    private let lock = NSLock()

    func add(_ index: CSSearchableIndex) {
        lock.lock()
        defer { lock.unlock() }
        indexes.append(index)
    }

    /// The items of every index, each index's by unique identifier, the default index first.
    func items() -> [CSSearchableItem] {
        _ = CSSearchableIndex.default()
        lock.lock()
        let all = indexes
        lock.unlock()
        return all.flatMap { index in index._items.values.sorted { $0.uniqueIdentifier < $1.uniqueIdentifier } }
    }
}

/// A new item with the item's identifiers and the attributes the query fetches.
private func _fetched(_ item: CSSearchableItem, attributes: [String]) -> CSSearchableItem {
    let set = CSSearchableItemAttributeSet()
    set.contentType = item.attributeSet.contentType
    for name in attributes {
        switch name {
        case "title": set.title = item.attributeSet.title
        case "displayName": set.displayName = item.attributeSet.displayName
        case "contentDescription": set.contentDescription = item.attributeSet.contentDescription
        case "keywords": set.keywords = item.attributeSet.keywords
        case "textContent": set.textContent = item.attributeSet.textContent
        case "alternateNames": set.alternateNames = item.attributeSet.alternateNames
        case "authorNames": set.authorNames = item.attributeSet.authorNames
        case "subject": set.subject = item.attributeSet.subject
        case "url": set.url = item.attributeSet.url
        case "contentURL": set.contentURL = item.attributeSet.contentURL
        case "thumbnailURL": set.thumbnailURL = item.attributeSet.thumbnailURL
        case "thumbnailData": set.thumbnailData = item.attributeSet.thumbnailData
        case "rating": set.rating = item.attributeSet.rating
        case "namedLocation": set.namedLocation = item.attributeSet.namedLocation
        case "latitude": set.latitude = item.attributeSet.latitude
        case "longitude": set.longitude = item.attributeSet.longitude
        case "contentCreationDate": set.contentCreationDate = item.attributeSet.contentCreationDate
        case "contentModificationDate": set.contentModificationDate = item.attributeSet.contentModificationDate
        default: break
        }
    }
    return CSSearchableItem(uniqueIdentifier: item.uniqueIdentifier, domainIdentifier: item.domainIdentifier, attributeSet: set)
}

// MARK: - The query language

indirect enum _QueryExpression {
    case text(attribute: String, pattern: String, modifiers: Set<Character>, negated: Bool)
    case number(attribute: String, op: String, value: Double)
    case and(_QueryExpression, _QueryExpression)
    case or(_QueryExpression, _QueryExpression)
    case not(_QueryExpression)
    case constant(Bool)

    /// The text attributes `*` searches.
    static let textAttributes = ["title", "displayName", "alternateNames", "contentDescription", "keywords", "textContent",
                                 "authorNames", "subject", "theme", "namedLocation", "path"]

    static func texts(_ attribute: String, of set: CSSearchableItemAttributeSet) -> [String] {
        switch attribute {
        case "*": return textAttributes.flatMap { texts($0, of: set) }
        case "title": return set.title.map { [$0] } ?? []
        case "displayName": return set.displayName.map { [$0] } ?? []
        case "alternateNames": return set.alternateNames ?? []
        case "contentDescription": return set.contentDescription.map { [$0] } ?? []
        case "keywords": return set.keywords ?? []
        case "textContent": return set.textContent.map { [$0] } ?? []
        case "authorNames": return set.authorNames ?? []
        case "subject": return set.subject.map { [$0] } ?? []
        case "theme": return set.theme.map { [$0] } ?? []
        case "namedLocation": return set.namedLocation.map { [$0] } ?? []
        case "path": return set.path.map { [$0] } ?? []
        case "contentType": return set.contentType.map { [$0] } ?? []
        case "contentTypeTree": return set.contentTypeTree ?? set.contentType.map { [$0] } ?? []
        case "domainIdentifier": return set.domainIdentifier.map { [$0] } ?? []
        case "identifier": return set.identifier.map { [$0] } ?? []
        case "url": return set.url.map { [$0.absoluteString] } ?? []
        case "phoneNumbers": return set.phoneNumbers ?? []
        case "emailAddresses": return set.emailAddresses ?? []
        default: return (set.customValues[attribute] as? String).map { [$0] } ?? (set.customValues[attribute] as? [String]) ?? []
        }
    }

    static func number(_ attribute: String, of set: CSSearchableItemAttributeSet) -> Double? {
        switch attribute {
        case "rating": return set.rating
        case "latitude": return set.latitude
        case "longitude": return set.longitude
        default:
            if let date = date(attribute, of: set) { return date.timeIntervalSinceReferenceDate }
            return (set.customValues[attribute] as? Double) ?? (set.customValues[attribute] as? Int).map(Double.init)
        }
    }

    /// A date attribute's value, which compares as seconds since 2001.
    static func date(_ attribute: String, of set: CSSearchableItemAttributeSet) -> Date? {
        switch attribute {
        case "contentCreationDate": return set.contentCreationDate
        case "contentModificationDate": return set.contentModificationDate
        case "addedDate": return set.addedDate
        case "lastUsedDate": return set.lastUsedDate
        case "dueDate": return set.dueDate
        case "completionDate": return set.completionDate
        case "startDate": return set.startDate
        case "endDate": return set.endDate
        default: return set.customValues[attribute] as? Date
        }
    }

    func matches(_ item: CSSearchableItem) -> Bool {
        switch self {
        case .constant(let value): return value
        case .and(let a, let b): return a.matches(item) && b.matches(item)
        case .or(let a, let b): return a.matches(item) || b.matches(item)
        case .not(let a): return !a.matches(item)
        case .number(let attribute, let op, let value):
            guard let number = Self.number(attribute, of: item.attributeSet) else { return op == "!=" }
            switch op {
            case "==": return number == value
            case "!=": return number != value
            case "<": return number < value
            case ">": return number > value
            case "<=": return number <= value
            default: return number >= value
            }
        case .text(let attribute, let pattern, let modifiers, let negated):
            var values = Self.texts(attribute, of: item.attributeSet)
            if attribute == "domainIdentifier", let domain = item.domainIdentifier { values.append(domain) }
            let folded = Self.fold(pattern, modifiers)
            let found = values.contains { value in
                let text = Self.fold(value, modifiers)
                if modifiers.contains("w") {
                    return text.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).contains { Self.glob(folded, Substring($0)) }
                }
                return Self.glob(folded, Substring(text))
            }
            return found != negated
        }
    }

    static func fold(_ text: String, _ modifiers: Set<Character>) -> String {
        var options: String.CompareOptions = []
        if modifiers.contains("c") { options.insert(.caseInsensitive) }
        if modifiers.contains("d") { options.insert(.diacriticInsensitive) }
        return options.isEmpty ? text : text.folding(options: options, locale: nil)
    }

    /// Whether `text` matches `pattern`, where * stands for any run of characters.
    static func glob(_ pattern: String, _ text: Substring) -> Bool {
        let parts = pattern.split(separator: "*", omittingEmptySubsequences: false)
        guard parts.count > 1 else { return pattern == text }
        guard text.hasPrefix(parts[0]) else { return false }
        var rest = text.dropFirst(parts[0].count)
        for part in parts.dropFirst().dropLast() where !part.isEmpty {
            guard let range = rest.range(of: part) else { return false }
            rest = rest[range.upperBound...]
        }
        return rest.hasSuffix(parts[parts.count - 1])
    }
}

/// Reads a query string into an expression, nil when it isn't one.
enum _QueryParser {
    private enum Token: Equatable {
        case word(String), string(String, Set<Character>), number(Double), op(String), open, close, and, or, not
    }

    static func parse(_ text: String) -> _QueryExpression? {
        guard let tokens = tokenize(text), !tokens.isEmpty else { return nil }
        var index = 0
        guard let expression = parseOr(tokens, &index), index == tokens.count else { return nil }
        return expression
    }

    private static func tokenize(_ text: String) -> [Token]? {
        var tokens: [Token] = []
        let characters = Array(text)
        var i = 0
        while i < characters.count {
            let c = characters[i]
            if c.isWhitespace { i += 1; continue }
            if c == "(" { tokens.append(.open); i += 1; continue }
            if c == ")" { tokens.append(.close); i += 1; continue }
            if c == "&", i + 1 < characters.count, characters[i + 1] == "&" { tokens.append(.and); i += 2; continue }
            if c == "|", i + 1 < characters.count, characters[i + 1] == "|" { tokens.append(.or); i += 2; continue }
            if "=!<>".contains(c) {
                if i + 1 < characters.count, characters[i + 1] == "=" { tokens.append(.op(String([c, "="]))); i += 2; continue }
                if c == "!" { tokens.append(.not); i += 1; continue }
                if c == "=" { return nil }
                tokens.append(.op(String(c))); i += 1; continue
            }
            if c == "\"" || c == "'" {
                var value = ""
                i += 1
                while i < characters.count, characters[i] != c {
                    if characters[i] == "\\", i + 1 < characters.count { i += 1 }
                    value.append(characters[i])
                    i += 1
                }
                guard i < characters.count else { return nil }
                i += 1
                var modifiers = Set<Character>()
                while i < characters.count, "cdwt".contains(characters[i]) { modifiers.insert(characters[i]); i += 1 }
                tokens.append(.string(value, modifiers))
                continue
            }
            if c.isNumber || c == "-" || c == "." {
                var j = i + 1
                while j < characters.count, characters[j].isNumber || characters[j] == "." { j += 1 }
                guard let value = Double(String(characters[i..<j])) else { return nil }
                tokens.append(.number(value))
                i = j
                continue
            }
            if c.isLetter || c == "*" || c == "_" || c == "$" {
                var j = i + 1
                while j < characters.count, characters[j].isLetter || characters[j].isNumber || characters[j] == "_" || characters[j] == ":" || characters[j] == "." { j += 1 }
                let word = String(characters[i..<j])
                i = j
                // A `$time` value, with its argument in parentheses if it has one.
                if word.hasPrefix("$time.") {
                    var argument: String?
                    if i < characters.count, characters[i] == "(" {
                        guard let close = characters[i...].firstIndex(of: ")") else { return nil }
                        argument = String(characters[(i + 1)..<close]).trimmingCharacters(in: .whitespaces)
                        i = close + 1
                    }
                    guard let seconds = time(String(word.dropFirst(6)), argument) else { return nil }
                    tokens.append(.number(seconds))
                    continue
                }
                tokens.append(.word(word))
                continue
            }
            return nil
        }
        return tokens
    }

    /// A `$time` value as seconds since 2001: now, or the start of today, this week, month or
    /// year in the current calendar, moved by the argument in that unit; an ISO 8601 date; or
    /// an absolute time.
    static func time(_ name: String, _ argument: String?, now: Date = Date(), calendar: Calendar = .current) -> Double? {
        let offset: Int
        if let argument, name != "iso" {
            guard let value = Double(argument) else { return nil }
            if name == "now" || name == "absolute" {
                return name == "now" ? now.timeIntervalSinceReferenceDate + value : value
            }
            guard value == value.rounded() else { return nil }
            offset = Int(value)
        } else {
            offset = 0
        }
        func start(_ component: Calendar.Component, moved unit: Calendar.Component, by amount: Int) -> Double? {
            guard let interval = calendar.dateInterval(of: component, for: now),
                  let moved = calendar.date(byAdding: unit, value: amount, to: interval.start) else { return nil }
            return moved.timeIntervalSinceReferenceDate
        }
        switch name {
        case "now": return now.timeIntervalSinceReferenceDate
        case "today": return start(.day, moved: .day, by: offset)
        case "yesterday": return start(.day, moved: .day, by: offset - 1)
        case "this_week": return start(.weekOfYear, moved: .weekOfYear, by: offset)
        case "this_month": return start(.month, moved: .month, by: offset)
        case "this_year": return start(.year, moved: .year, by: offset)
        case "iso":
            guard let argument else { return nil }
            let formatter = ISO8601DateFormatter()
            if let date = formatter.date(from: argument) { return date.timeIntervalSinceReferenceDate }
            formatter.formatOptions = [.withFullDate]
            return formatter.date(from: argument)?.timeIntervalSinceReferenceDate
        default: return nil
        }
    }

    private static func parseOr(_ tokens: [Token], _ index: inout Int) -> _QueryExpression? {
        guard var left = parseAnd(tokens, &index) else { return nil }
        while index < tokens.count, tokens[index] == .or {
            index += 1
            guard let right = parseAnd(tokens, &index) else { return nil }
            left = .or(left, right)
        }
        return left
    }

    private static func parseAnd(_ tokens: [Token], _ index: inout Int) -> _QueryExpression? {
        guard var left = parseUnary(tokens, &index) else { return nil }
        while index < tokens.count, tokens[index] == .and {
            index += 1
            guard let right = parseUnary(tokens, &index) else { return nil }
            left = .and(left, right)
        }
        return left
    }

    private static func parseUnary(_ tokens: [Token], _ index: inout Int) -> _QueryExpression? {
        guard index < tokens.count else { return nil }
        switch tokens[index] {
        case .not:
            index += 1
            return parseUnary(tokens, &index).map { .not($0) }
        case .open:
            index += 1
            guard let inner = parseOr(tokens, &index), index < tokens.count, tokens[index] == .close else { return nil }
            index += 1
            return inner
        case .word("true"):
            index += 1
            return .constant(true)
        case .word("false"):
            index += 1
            return .constant(false)
        case .word(let attribute) where !attribute.hasPrefix("$"):
            guard index + 2 < tokens.count, case .op(let op) = tokens[index + 1] else { return nil }
            let value = tokens[index + 2]
            index += 3
            switch value {
            case .string(let pattern, let modifiers):
                guard op == "==" || op == "!=" else { return nil }
                return .text(attribute: attribute, pattern: pattern, modifiers: modifiers, negated: op == "!=")
            case .number(let number):
                return .number(attribute: attribute, op: op, value: number)
            default:
                return nil
            }
        default:
            return nil
        }
    }
}
