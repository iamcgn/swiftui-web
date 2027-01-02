// Plural and device variants of localized strings on wasm: `.stringsdict` tables and string
// catalogs (`.xcstrings`), which Apple's build compiles into the bundle and Foundation reads
// when a looked-up format is filled. Here the bundle reads both as the app ships them, picks a
// plural form by the number filled in and the language's CLDR plural rules, and fills the rest
// as `String(format:)` does.
//
// A `.stringsdict` entry is a format (`NSStringLocalizedFormatKey`, "%#@items@") whose
// variables each give a text per plural category (`zero one two few many other`); a variable
// takes the next argument, or the one its position names (`%2$#@items@`). A catalog entry is a
// text per language, which may vary by plural (chosen by the first number filled in) or by
// device (the iPhone's), or name substitutions that are variables of their own.
#if os(WASI)

/// One variable of a localized format: the argument it reads and its text per plural category.
package struct _PluralVariable {
    /// The argument's position (from 1), when the table names one; else the next one in order.
    var argument: Int?
    var forms: [String: String]
}

/// A localized entry, before its arguments are filled in.
package indirect enum _LocalizedText {
    /// A format, with the variables its `%#@name@` tokens name.
    case text(String, [String: _PluralVariable])
    /// A text per plural category, chosen by the first number filled in.
    case plural([String: _LocalizedText])

    /// The text Foundation's lookup returns: the format, or the `other` form of a plural.
    var plainString: String {
        switch self {
        case .text(let format, _): return format
        case .plural(let forms): return (forms["other"] ?? forms.values.first)?.plainString ?? ""
        }
    }

    var hasVariants: Bool {
        if case .text(_, let variables) = self { return !variables.isEmpty }
        return true
    }

    /// Formats looked up with variants, by the string the lookup returned, so a later
    /// `String(format:)` or `localizedStringWithFormat` of that string picks the forms.
    nonisolated(unsafe) static var registered: [String: _LocalizedText] = [:]

    /// The string a lookup returns, remembered when it has variants.
    var lookedUp: String {
        let string = plainString
        if hasVariants { Self.registered[string] = self }
        return string
    }

    /// The entry with its arguments filled in.
    func format(_ arguments: [Any], locale: Locale?) -> String {
        switch self {
        case .plural(let forms):
            let number = arguments.lazy.compactMap(_PluralRules.number).first ?? _PluralNumber(0)
            let category = _PluralRules.category(of: number, language: locale?.languageCode ?? "en")
            let chosen = (number.value == 0 ? forms["zero"] : nil) ?? forms[category] ?? forms["other"] ?? forms.values.first
            return chosen?.format(arguments, locale: locale) ?? ""
        case .text(let format, let variables):
            guard !variables.isEmpty else { return _PrintfFormat.formatPlain(format, arguments, locale: locale) }
            return _PrintfFormat.formatPlain(Self.expand(format, variables, arguments, locale: locale), arguments, locale: locale)
        }
    }

    /// The format with each `%#@name@` replaced by its variable's form for the number it reads,
    /// and every conversion given its argument's position, so the forms' own conversions read
    /// the variable's argument.
    static func expand(_ format: String, _ variables: [String: _PluralVariable], _ arguments: [Any], locale: Locale?) -> String {
        var out = ""
        var next = 1
        var rest = Substring(format)
        while let percent = rest.firstIndex(of: "%") {
            out += rest[..<percent]
            guard let spec = _FormatToken(rest[percent...]) else { out += "%"; rest = rest[rest.index(after: percent)...]; continue }
            rest = rest[spec.end...]
            if spec.isLiteralPercent { out += "%%"; continue }
            let position = spec.position ?? { defer { next += 1 }; return next }()
            if let name = spec.variable {
                guard let variable = variables[name] else { continue }
                let index = variable.argument ?? position
                let value = arguments.indices.contains(index - 1) ? arguments[index - 1] : nil
                let number = value.flatMap(_PluralRules.number) ?? _PluralNumber(0)
                let category = _PluralRules.category(of: number, language: locale?.languageCode ?? "en")
                let form = (number.value == 0 ? variable.forms["zero"] : nil) ?? variable.forms[category] ?? variable.forms["other"] ?? ""
                out += positioned(form, at: index)
            } else {
                out += "%\(position)$" + spec.body
            }
        }
        return out + rest
    }

    /// A form's conversions, each reading the argument at `index`.
    static func positioned(_ form: String, at index: Int) -> String {
        var out = ""
        var rest = Substring(form)
        while let percent = rest.firstIndex(of: "%") {
            out += rest[..<percent]
            guard let spec = _FormatToken(rest[percent...]) else { out += "%%"; rest = rest[rest.index(after: percent)...]; continue }
            rest = rest[spec.end...]
            if spec.isLiteralPercent { out += "%%" }
            else { out += "%\(spec.position ?? index)$" + spec.body }
        }
        return out + rest
    }
}

/// One `%` conversion of a format: its position, the rest of it, and the variable it names.
struct _FormatToken {
    var position: Int?
    /// The flags, width, precision, length and conversion, without the `%` and position.
    var body: String
    var variable: String?
    var isLiteralPercent = false
    var end: Substring.Index

    init?(_ s: Substring) {
        var i = s.index(after: s.startIndex)
        guard i < s.endIndex else { return nil }
        if s[i] == "%" { body = "%"; isLiteralPercent = true; end = s.index(after: i); return }
        var j = i
        while j < s.endIndex, s[j].isASCII, s[j].isNumber { j = s.index(after: j) }
        if j > i, j < s.endIndex, s[j] == "$" { position = Int(s[i..<j]); i = s.index(after: j) }
        let start = i
        while i < s.endIndex, "-+ 0#'.*123456789hlqLzjt".contains(s[i]) || (s[i] == "0") { i = s.index(after: i) }
        guard i < s.endIndex else { return nil }
        let conversion = s[i]
        guard "diouxXeEfFgGaAcsSp@".contains(conversion) else { return nil }
        body = String(s[start...i])
        i = s.index(after: i)
        if conversion == "@", body.contains("#"), let close = s[i...].firstIndex(of: "@") {
            let name = s[i..<close]
            if !name.isEmpty, name.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" }) {
                variable = String(name)
                i = s.index(after: close)
            }
        }
        end = i
    }
}

/// A number a plural form is chosen by: its value and its digits after the point.
package struct _PluralNumber {
    package var value: Double
    /// Visible fraction digits (CLDR's v and f), none for an integer.
    package var fraction: String

    package init(_ value: Double, fraction: String = "") {
        self.value = value
        self.fraction = fraction
    }
}

/// CLDR's cardinal plural rules for the languages apps ship in, each a category by the number's
/// integer part (i), its visible fraction digits (v, f) and its absolute value (n).
package enum _PluralRules {
    package static func number(_ value: Any) -> _PluralNumber? {
        switch value {
        case let v as Int: return _PluralNumber(Double(v))
        case let v as Int8: return _PluralNumber(Double(v))
        case let v as Int16: return _PluralNumber(Double(v))
        case let v as Int32: return _PluralNumber(Double(v))
        case let v as Int64: return _PluralNumber(Double(v))
        case let v as UInt: return _PluralNumber(Double(v))
        case let v as UInt8: return _PluralNumber(Double(v))
        case let v as UInt16: return _PluralNumber(Double(v))
        case let v as UInt32: return _PluralNumber(Double(v))
        case let v as UInt64: return _PluralNumber(Double(v))
        case let v as Double: return fractional(v)
        case let v as Float: return fractional(Double(v))
        case let v as NSNumber: return fractional(v.doubleValue)
        default: return nil
        }
    }

    /// A fractional number's visible fraction digits: those of its shortest decimal form, as
    /// ICU reads a double. A small one is written with an exponent ("1e-07", "2.5e-05"), whose
    /// digits are moved past the point (0.0000001 has v 7 and f 1), not dropped.
    package static func fractional(_ v: Double) -> _PluralNumber {
        guard v.isFinite, v != v.rounded(.towardZero) else { return _PluralNumber(v) }
        let text = "\(v)"
        var mantissa = Substring(text)
        var exponent = 0
        if let e = text.firstIndex(where: { $0 == "e" || $0 == "E" }) {
            mantissa = text[..<e]
            exponent = Int(text[text.index(after: e)...].drop { $0 == "+" }) ?? 0
        }
        let parts = mantissa.split(separator: ".", omittingEmptySubsequences: false)
        let integerDigits = String(parts[0].filter(\.isNumber))
        let digits = integerDigits + (parts.count > 1 ? String(parts[1]) : "")
        let point = integerDigits.count + exponent
        let fraction: String
        if point <= 0 { fraction = String(repeating: "0", count: -point) + digits }
        else if point < digits.count { fraction = String(digits.dropFirst(point)) }
        else { fraction = "" }
        return _PluralNumber(v, fraction: fraction)
    }

    /// The number the last `count` digits of a digit string make (CLDR's f % 10, f % 100), read
    /// from the digits themselves, so a fraction longer than an `Int` holds keeps them.
    private static func last(_ count: Int, of digits: String) -> Int { Int(digits.suffix(count)) ?? 0 }

    /// The category name (`zero one two few many other`) of a number in a language.
    package static func category(of number: _PluralNumber, language: String) -> String {
        let n = abs(number.value)
        let i = Int(n.rounded(.towardZero))
        // CLDR's operands: v the visible fraction digits, f them as a number, t them without
        // trailing zeros; the rules read only f's and t's last two digits and whether t is zero.
        let v = number.fraction.count
        let trimmed = String(number.fraction.reversed().drop(while: { $0 == "0" }).reversed())
        let f100 = last(2, of: number.fraction), f10 = f100 % 10
        let t100 = last(2, of: trimmed), tIsZero = trimmed.isEmpty
        let i10 = i % 10, i100 = i % 100
        switch language.split(separator: "-").first.map(String.init) ?? language {
        case "ja", "zh", "ko", "th", "vi", "id", "ms", "lo", "my", "km", "yue", "jv", "ig", "yo":
            return "other"
        case "fr", "pt", "hi", "bn", "fa", "gu", "kn", "zu", "am", "hy":
            return i == 0 || i == 1 ? "one" : "other"
        case "es", "tr", "el", "hu", "bg", "ka", "kk", "az", "uz", "mn", "ne", "ta", "te", "ml", "ps", "sq", "eu":
            return n == 1 && v == 0 ? "one" : "other"
        case "da":
            return n == 1 || (!tIsZero && (i == 0 || i == 1)) ? "one" : "other"
        case "is":
            return (tIsZero && i10 == 1 && i100 != 11) || (t100 % 10 == 1 && t100 != 11) ? "one" : "other"
        case "ru", "uk", "be":
            guard v == 0 else { return "other" }
            if i10 == 1 && i100 != 11 { return "one" }
            if (2...4).contains(i10) && !(12...14).contains(i100) { return "few" }
            return "many"
        case "pl":
            guard v == 0 else { return "other" }
            if i == 1 { return "one" }
            if (2...4).contains(i10) && !(12...14).contains(i100) { return "few" }
            return "many"
        case "cs", "sk":
            if v != 0 { return "many" }
            if i == 1 { return "one" }
            return (2...4).contains(i) ? "few" : "other"
        case "hr", "sr", "bs":
            if (v == 0 && i10 == 1 && i100 != 11) || (f10 == 1 && f100 != 11) { return "one" }
            if (v == 0 && (2...4).contains(i10) && !(12...14).contains(i100)) || ((2...4).contains(f10) && !(12...14).contains(f100)) { return "few" }
            return "other"
        case "sl":
            guard v == 0 else { return "few" }
            switch i100 { case 1: return "one"; case 2: return "two"; case 3, 4: return "few"; default: return "other" }
        case "lt":
            if v != 0 { return "many" }
            if i10 == 1 && !(11...19).contains(i100) { return "one" }
            if (2...9).contains(i10) && !(11...19).contains(i100) { return "few" }
            return "other"
        case "lv":
            if (n.truncatingRemainder(dividingBy: 10) == 0) || (11...19).contains(i100) || (v == 2 && (11...19).contains(f100)) { return "zero" }
            if (i10 == 1 && i100 != 11 && v == 0) || (v == 2 && f10 == 1 && f100 != 11) || (v != 2 && f10 == 1) { return "one" }
            return "other"
        case "ro", "mo":
            if i == 1 && v == 0 { return "one" }
            return v != 0 || n == 0 || (n != 1 && (1...19).contains(i100)) ? "few" : "other"
        case "he", "iw":
            if (i == 1 && v == 0) || (i == 0 && v != 0) { return "one" }
            return i == 2 && v == 0 ? "two" : "other"
        case "ar":
            guard v == 0 else { return "other" }
            switch i { case 0: return "zero"; case 1: return "one"; case 2: return "two"; default: break }
            if (3...10).contains(i100) { return "few" }
            return (11...99).contains(i100) ? "many" : "other"
        case "cy":
            guard v == 0 else { return "other" }
            switch i { case 0: return "zero"; case 1: return "one"; case 2: return "two"; case 3: return "few"; case 6: return "many"; default: return "other" }
        case "ga":
            guard v == 0 else { return "other" }
            switch i { case 1: return "one"; case 2: return "two"; case 3...6: return "few"; case 7...10: return "many"; default: return "other" }
        default:   // English, German, Dutch, Swedish, Italian, Catalan, Finnish, Norwegian and the rest
            return i == 1 && v == 0 ? "one" : "other"
        }
    }
}

/// `.stringsdict` tables: each key's format and its plural or device variables.
package enum _StringsDictFile {
    private static let categories: Set<String> = ["zero", "one", "two", "few", "many", "other"]

    package static func parse(_ bytes: [UInt8]) -> [String: _LocalizedText]? {
        guard let object = try? PropertyListSerialization.propertyList(from: Data(bytes), options: [], format: nil),
              let entries = object as? [String: Any] else { return nil }
        var table: [String: _LocalizedText] = [:]
        for (key, value) in entries {
            guard let fields = value as? [String: Any] else { continue }
            if let devices = fields["NSStringDeviceSpecificRuleType"] as? [String: Any] {
                let chosen = devices["iphone"] as? String ?? devices["other"] as? String ?? devices.values.first as? String
                if let chosen { table[key] = .text(chosen, [:]) }
                continue
            }
            guard let format = fields["NSStringLocalizedFormatKey"] as? String else { continue }
            var variables: [String: _PluralVariable] = [:]
            for (name, item) in fields where name != "NSStringLocalizedFormatKey" {
                guard let rule = item as? [String: Any] else { continue }
                var forms: [String: String] = [:]
                for (category, text) in rule where categories.contains(category) {
                    if let text = text as? String { forms[category] = text }
                }
                variables[name] = _PluralVariable(argument: nil, forms: forms)
            }
            table[key] = .text(format, variables)
        }
        return table
    }
}

/// String catalogs (`.xcstrings`): each key's entry per language.
package struct _StringCatalog {
    var sourceLanguage: String
    var strings: [String: [String: Any]]

    package init?(_ bytes: [UInt8]) {
        guard let root = try? JSONSerialization.jsonObject(with: Data(bytes)) as? [String: Any],
              let strings = root["strings"] as? [String: Any] else { return nil }
        sourceLanguage = root["sourceLanguage"] as? String ?? "en"
        self.strings = strings.compactMapValues { $0 as? [String: Any] }
    }

    /// The key's entry in the first of `languages` the catalog has it in.
    package func entry(_ key: String, languages: [String]) -> _LocalizedText? {
        guard let localizations = strings[key]?["localizations"] as? [String: Any] else { return nil }
        for language in languages {
            let match = localizations[language] ?? localizations.first(where: { $0.key.hasPrefix(language + "-") || language.hasPrefix($0.key + "-") })?.value
            guard let localization = match as? [String: Any] else { continue }
            var variables: [String: _PluralVariable] = [:]
            for (name, item) in localization["substitutions"] as? [String: Any] ?? [:] {
                guard let substitution = item as? [String: Any] else { continue }
                let specifier = "%" + (substitution["formatSpecifier"] as? String ?? "@")
                let plural = (substitution["variations"] as? [String: Any])?["plural"] as? [String: Any] ?? [:]
                var forms: [String: String] = [:]
                for (category, node) in plural {
                    if let value = ((node as? [String: Any])?["stringUnit"] as? [String: Any])?["value"] as? String {
                        forms[category] = value.replacingOccurrences(of: "%arg", with: specifier)
                    }
                }
                let argument = substitution["argNum"]
                variables[name] = _PluralVariable(argument: argument as? Int ?? (argument as? NSNumber)?.intValue ?? (argument as? Double).map { Int($0) }, forms: forms)
            }
            if let text = Self.node(localization, variables) { return text }
        }
        return nil
    }

    private static func node(_ node: [String: Any], _ variables: [String: _PluralVariable]) -> _LocalizedText? {
        let variations = node["variations"] as? [String: Any]
        if let devices = variations?["device"] as? [String: Any],
           let chosen = (devices["iphone"] ?? devices["other"] ?? devices.values.first) as? [String: Any] {
            return Self.node(chosen, variables)
        }
        if let plural = variations?["plural"] as? [String: Any] {
            var forms: [String: _LocalizedText] = [:]
            for (category, item) in plural {
                if let item = item as? [String: Any], let text = Self.node(item, variables) { forms[category] = text }
            }
            return forms.isEmpty ? nil : .plural(forms)
        }
        guard let value = (node["stringUnit"] as? [String: Any])?["value"] as? String else { return nil }
        return .text(value, value.contains("#@") ? variables : [:])
    }
}

extension Bundle {
    nonisolated(unsafe) private static var pluralTables: [String: [String: _LocalizedText]] = [:]
    /// Each table's catalog, or nil when the bundle has none (asked once).
    nonisolated(unsafe) private static var catalogs: [String: _StringCatalog?] = [:]

    private static func _bytes(_ path: String) -> [UInt8]? {
        guard _hostResources?.contains(path) == true, let url = URL(string: _resourceBase + path), let data = _resource(at: url) else { return nil }
        return Array(data)
    }

    static func _clearLocalizedTables() {
        pluralTables = [:]
        catalogs = [:]
        _LocalizedText.registered = [:]
    }

    static func _pluralTable(_ path: String) -> [String: _LocalizedText]? {
        if let table = pluralTables[path] { return table }
        guard let bytes = _bytes(path) else { return nil }
        let table = _StringsDictFile.parse(bytes) ?? [:]
        pluralTables[path] = table
        return table
    }

    static func _catalog(_ name: String) -> _StringCatalog? {
        if let catalog = catalogs[name] { return catalog }
        let path = name + ".xcstrings"
        let found = _hostResources?.contains(path) == true ? path : _hostResources?.first(where: { $0.hasSuffix("/" + path) })
        let catalog = found.flatMap(_bytes).flatMap(_StringCatalog.init)
        // Not kept before the host lists its resources, so a lookup that early asks again.
        if _hostResources != nil { catalogs[name] = .some(catalog) }
        return catalog
    }

    /// The key's entry in the bundle's tables: for each preferred language (then the
    /// development one, `Base` and the root) its `.stringsdict`, then its `.strings`; then the
    /// table's string catalog.
    package func _localizedEntry(forKey key: String, table: String?) -> _LocalizedText? {
        let name = (table?.isEmpty ?? true) ? "Localizable" : table!
        var languages = preferredLocalizations
        if let development = developmentLocalization, !languages.contains(development) { languages.append(development) }
        for folder in languages.map({ $0 + ".lproj/" }) + ["Base.lproj/", ""] {
            // A table another target's resources share a name with is read from this bundle's own copy.
            if let found = Bundle._pluralTable(_ownRelative(folder + name + ".stringsdict"))?[key] { return found }
            if let found = Bundle._table(_ownRelative(folder + name + ".strings"))?[key] { return .text(found, [:]) }
        }
        if let catalog = Bundle._catalog(String(_ownRelative(name + ".xcstrings").dropLast(".xcstrings".count))) {
            var order = languages
            if !order.contains(catalog.sourceLanguage) { order.append(catalog.sourceLanguage) }
            return catalog.entry(key, languages: order)
        }
        return nil
    }

    /// The key's localized text with `arguments` filled in, its plural forms chosen by them
    /// (SwiftUI's `Text("\(count) items")`, `String(localized:)`); nil when no table has the key.
    public func _localizedFormat(forKey key: String, table: String?, arguments: [Any], locale: Locale? = .current) -> String? {
        guard let entry = _localizedEntry(forKey: key, table: table) else { return nil }
        return arguments.isEmpty && !entry.hasVariants ? entry.plainString : entry.format(arguments, locale: locale)
    }
}

#endif
