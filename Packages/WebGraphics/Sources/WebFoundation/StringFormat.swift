// `String(format:)` for wasm, where FoundationEssentials has none: the printf conversions apps
// and packages use (`%d %i %u %x %X %o %f %e %g %@ %s %c %%`), with the flags (`-+ 0#'`),
// widths, precisions (`*` from the arguments too), length modifiers (`hh h l ll q z t j`: an
// integer is cut to that width, as C reads it) and positional arguments (`%2$@`).
// The arguments are `Any`, because strings aren't `CVarArg` without Objective-C bridging; an
// argument that doesn't fit its conversion prints as its description. Numbers go through the C
// library's `vsnprintf`, as Apple's Foundation formats them, so rounding and padding match.
// The formatter itself also builds natively, where FoundationFormatParityTests hold it to
// Foundation's `String(format:)`.
#if os(WASI)
import WASILibc
#else
import Foundation
#endif

#if os(WASI)
extension String {
    public init(format: String, _ arguments: Any...) {
        self = _PrintfFormat.format(format, arguments)
    }

    public init(format: String, arguments: [Any]) {
        self = _PrintfFormat.format(format, arguments)
    }

    /// Formats in `locale`'s conventions: integers and fixed-point numbers grouped with its
    /// grouping separator, and its decimal separator. With no locale, as `String(format:)`.
    public init(format: String, locale: Locale?, _ arguments: Any...) {
        self = _PrintfFormat.format(format, arguments, locale: locale)
    }

    public init(format: String, locale: Locale?, arguments: [Any]) {
        self = _PrintfFormat.format(format, arguments, locale: locale)
    }

    public static func localizedStringWithFormat(_ format: String, _ arguments: Any...) -> String {
        _PrintfFormat.format(format, arguments, locale: Locale.current)
    }
}

extension StringProtocol {
    /// The string with a format appended, its `%` conversions filled from `arguments` as
    /// `String(format:)` fills them; on a substring too, and with a format of any string type,
    /// as Foundation's `StringProtocol` member takes them.
    public func appendingFormat<T: StringProtocol>(_ format: T, _ arguments: Any...) -> String {
        String(self) + _PrintfFormat.format(String(format), arguments)
    }
}

// The string object's format members, as Foundation's Swift overlay gives `NSString` and
// `NSMutableString` them: the arguments fill the format as `String(format:)`'s do.
extension _WebNSString {
    public convenience init(format: String, locale: Locale?, _ arguments: Any...) {
        self.init(string: _PrintfFormat.format(format, arguments, locale: locale))
    }
    /// The arguments as an array, where Foundation's takes a `va_list`.
    public convenience init(format: String, arguments: [Any]) {
        self.init(string: _PrintfFormat.format(format, arguments))
    }
    public convenience init(format: String, locale: Locale?, arguments: [Any]) {
        self.init(string: _PrintfFormat.format(format, arguments, locale: locale))
    }
    /// A string of the receiving class formatted in the current locale's conventions.
    public class func localizedStringWithFormat(_ format: NSString, _ arguments: Any...) -> Self {
        self.init(string: _PrintfFormat.format(format.string, arguments, locale: Locale.current))
    }
    /// A new string: this one with the format appended.
    public func appendingFormat(_ format: NSString, _ arguments: Any...) -> NSString {
        NSString(string: string + _PrintfFormat.format(format.string, arguments))
    }
}

extension NSMutableString {
    /// Appends the format, its conversions filled from `arguments`.
    public func appendFormat(_ format: NSString, _ arguments: Any...) {
        append(_PrintfFormat.format(format.string, arguments))
    }
}
#endif

public enum _PrintfFormat {
    struct Spec {
        // `'` is no flag in Foundation's formatter: it ends the conversion and prints as itself.
        var leftAlign = false, plus = false, space = false, zero = false, alternate = false
        var width: Int?
        var precision: Int?
        var length = ""
        var conversion: Character = "@"
    }

    public static func format(_ format: String, _ arguments: [Any], locale: Locale? = nil) -> String {
        // A format a bundle looked up with plural forms (`.stringsdict`, a catalog's variations):
        // its forms are chosen by the numbers filled in, as Foundation's are.
        #if os(WASI)
        if let entry = _LocalizedText.registered[format] { return entry.format(arguments, locale: locale ?? .current) }
        #endif
        return formatPlain(format, arguments, locale: locale)
    }

    /// The format filled in, its `%` conversions alone.
    static func formatPlain(_ format: String, _ arguments: [Any], locale: Locale? = nil) -> String {
        var out = ""
        var next = 0
        let characters = Array(format)
        var i = 0
        func argument(_ position: Int?) -> Any? {
            let index: Int
            if let position { index = position - 1 } else { index = next; next += 1 }
            return arguments.indices.contains(index) ? arguments[index] : nil
        }
        while i < characters.count {
            let c = characters[i]
            i += 1
            guard c == "%", i < characters.count else { out.append(c); continue }
            if characters[i] == "%" { out.append("%"); i += 1; continue }
            var spec = Spec()
            // A positional argument: digits followed by `$`.
            var position: Int?
            var j = i
            while j < characters.count, let d = characters[j].wholeNumberValue, characters[j].isASCII { _ = d; j += 1 }
            if j > i, j < characters.count, characters[j] == "$" {
                position = Int(String(characters[i..<j]))
                i = j + 1
            }
            // Flags.
            flags: while i < characters.count {
                switch characters[i] {
                case "-": spec.leftAlign = true
                case "+": spec.plus = true
                case " ": spec.space = true
                case "0": spec.zero = true
                case "#": spec.alternate = true
                default: break flags
                }
                i += 1
            }
            // Width.
            if i < characters.count, characters[i] == "*" {
                spec.width = integer(argument(nil)).map { Int($0) }
                if let w = spec.width, w < 0 { spec.leftAlign = true; spec.width = -w }
                i += 1
            } else {
                var digits = ""
                while i < characters.count, characters[i].isASCII, characters[i].isNumber { digits.append(characters[i]); i += 1 }
                if !digits.isEmpty { spec.width = Int(digits) }
            }
            // Precision.
            if i < characters.count, characters[i] == "." {
                i += 1
                if i < characters.count, characters[i] == "*" {
                    spec.precision = integer(argument(nil)).map { max(0, Int($0)) }
                    i += 1
                } else {
                    var digits = ""
                    while i < characters.count, characters[i].isASCII, characters[i].isNumber { digits.append(characters[i]); i += 1 }
                    spec.precision = Int(digits) ?? 0
                }
            }
            // Length modifiers.
            while i < characters.count, "hlqLzjt".contains(characters[i]) { spec.length.append(characters[i]); i += 1 }
            guard i < characters.count else { break }
            spec.conversion = characters[i]
            i += 1
            out += render(spec, argument(position), locale: locale)
        }
        return out
    }

    /// A C-formatted number in `locale`'s conventions: its decimal separator for a floating
    /// conversion, its grouping separator in the integer digits of `%d`, `%i`, `%u` and `%f`.
    /// A width is filled after the separators are in, so the number keeps it.
    static func localized(_ spec: Spec, _ value: Any?, locale: Locale) -> String {
        let floating = "fFeEgGaA".contains(spec.conversion)
        let grouped = "diuDUfF".contains(spec.conversion)
        guard floating || grouped else { return render(spec, value, locale: nil) }
        var bare = spec
        bare.width = nil
        var text = render(bare, value, locale: nil)
        let decimal = locale.decimalSeparator ?? "."
        if floating, decimal != ".", let point = text.firstIndex(of: ".") { text.replaceSubrange(point...point, with: decimal) }
        if grouped, let separator = locale.groupingSeparator, !separator.isEmpty {
            // The integer digits: the run of digits after any sign.
            let start = text.firstIndex(where: \.isNumber) ?? text.endIndex
            let end = text[start...].firstIndex(where: { !$0.isNumber }) ?? text.endIndex
            let digits = Array(text[start..<end])
            if digits.count > 3 {
                var joined = ""
                for (offset, digit) in digits.enumerated() {
                    if offset > 0, (digits.count - offset) % 3 == 0 { joined += separator }
                    joined.append(digit)
                }
                text.replaceSubrange(start..<end, with: joined)
            }
        }
        guard let width = spec.width, text.count < width else { return text }
        let fill = width - text.count
        if spec.leftAlign { return text + String(repeating: " ", count: fill) }
        if spec.zero, let first = text.firstIndex(where: \.isNumber) {
            text.insert(contentsOf: String(repeating: "0", count: fill), at: first)
            return text
        }
        return String(repeating: " ", count: fill) + text
    }

    static func render(_ spec: Spec, _ value: Any?, locale: Locale?) -> String {
        if let locale { return localized(spec, value, locale: locale) }
        switch spec.conversion {
        case "d", "i", "D":
            guard let n = integer(value) else { return pad(describe(value), spec) }
            return printf(spec, "lld", signed(n, spec.conversion == "D" ? "l" : spec.length))
        case "u", "U":
            guard let n = integer(value) else { return pad(describe(value), spec) }
            return printf(spec, "llu", unsigned(n, spec.conversion == "U" ? "l" : spec.length))
        case "x", "X", "o", "O":
            guard let n = integer(value) else { return pad(describe(value), spec) }
            return printf(spec, "ll" + (spec.conversion == "O" ? "o" : String(spec.conversion)), unsigned(n, spec.conversion == "O" ? "l" : spec.length))
        case "f", "F", "e", "E", "g", "G", "a", "A":
            guard let d = double(value) else { return pad(describe(value), spec) }
            return printf(spec, String(spec.conversion), d)
        case "c", "C":
            if let ch = value as? Character { return pad(String(ch), spec) }
            if let s = value as? String { return pad(String(s.prefix(1)), spec) }
            if let n = integer(value), let scalar = Unicode.Scalar(UInt32(truncatingIfNeeded: n)) { return pad(String(Character(scalar)), spec) }
            return pad(describe(value), spec)
        case "s", "S", "@":
            var body = describe(value)
            // An object's text takes no width or precision: Apple's Foundation (measured on
            // macOS 27) and Linux's both print "%10@" and "%-6@" as the bare text.
            guard spec.conversion != "@" else { return body }
            if let p = spec.precision { body = String(body.prefix(p)) }
            return pad(body, spec)
        case "p":
            return pad("0x" + String(integer(value).map { UInt64(bitPattern: $0) } ?? 0, radix: 16), spec)
        case "'":
            return "'"
        default:
            return "%" + String(spec.conversion)
        }
    }

    /// A number through the C library's own `printf`, so widths, flags and rounding match the
    /// platform's (`%.2f` of 2.675 is "2.67": the double just below it).
    static func printf(_ spec: Spec, _ conversion: String, _ value: CVarArg) -> String {
        var format = "%"
        if spec.leftAlign { format += "-" }
        if spec.plus { format += "+" }
        if spec.space { format += " " }
        if spec.zero { format += "0" }
        if spec.alternate { format += "#" }
        if let width = spec.width { format += String(width) }
        if let precision = spec.precision { format += "." + String(precision) }
        format += conversion
        var buffer = [CChar](repeating: 0, count: 128)
        let needed = withVaList([value]) { vsnprintf(&buffer, buffer.count, format, $0) }
        guard needed >= 0 else { return "" }
        if Int(needed) >= buffer.count {
            buffer = [CChar](repeating: 0, count: Int(needed) + 1)
            _ = withVaList([value]) { vsnprintf(&buffer, buffer.count, format, $0) }
        }
        return String(decoding: buffer.prefix(Int(needed)).map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }

    /// An integer cut to the width its length modifier names, as C reads it: an `int` with none
    /// (`%d` of 5_000_000_000 is 705032704, as on Apple platforms), `short` for `h`, `char` for
    /// `hh`, 64 bits for `l`, `ll`, `q`, `z`, `j` and `t`. `D`, `U` and `O` are always long.
    static func signed(_ n: Int64, _ length: String) -> Int64 {
        switch length {
        case "": return Int64(Int32(truncatingIfNeeded: n))
        case "h": return Int64(Int16(truncatingIfNeeded: n))
        case "hh": return Int64(Int8(truncatingIfNeeded: n))
        default: return n
        }
    }

    static func unsigned(_ n: Int64, _ length: String) -> UInt64 {
        switch length {
        case "": return UInt64(UInt32(truncatingIfNeeded: n))
        case "h": return UInt64(UInt16(truncatingIfNeeded: n))
        case "hh": return UInt64(UInt8(truncatingIfNeeded: n))
        default: return UInt64(bitPattern: n)
        }
    }

    /// Strings, characters and descriptions padded to the width.
    static func pad(_ text: String, _ spec: Spec) -> String {
        guard let width = spec.width, text.count < width else { return text }
        let fill = String(repeating: " ", count: width - text.count)
        return spec.leftAlign ? text + fill : fill + text
    }

    /// `nil` prints as "(null)", optionals as their wrapped value, everything else as its
    /// description.
    static func describe(_ value: Any?) -> String {
        guard let value else { return "(null)" }
        if let optional = value as? _OptionalForFormat { return optional._formatDescription }
        if let string = value as? String { return string }
        return String(describing: value)
    }

    static func integer(_ value: Any?) -> Int64? {
        switch value {
        case let v as Int: return Int64(v)
        case let v as Int8: return Int64(v)
        case let v as Int16: return Int64(v)
        case let v as Int32: return Int64(v)
        case let v as Int64: return v
        case let v as UInt: return Int64(truncatingIfNeeded: v)
        case let v as UInt8: return Int64(v)
        case let v as UInt16: return Int64(v)
        case let v as UInt32: return Int64(v)
        case let v as UInt64: return Int64(truncatingIfNeeded: v)
        case let v as Bool: return v ? 1 : 0
        case let v as Character: return v.unicodeScalars.first.map { Int64($0.value) }
        case let v as NSNumber: return v.int64Value
        case let v as any BinaryFloatingPoint:
            let d = Double(v)
            return d.isFinite && abs(d) < 9.2e18 ? Int64(d) : nil
        default: return nil
        }
    }

    static func double(_ value: Any?) -> Double? {
        switch value {
        case let v as Double: return v
        case let v as Float: return Double(v)
        case let v as any BinaryFloatingPoint: return Double(v)
        case let v as NSNumber: return v.doubleValue
        case let v as any BinaryInteger: return Double(Int64(truncatingIfNeeded: v))
        default: return nil
        }
    }
}

/// Lets `%@` print an optional argument's wrapped value, or "(null)" for nil.
protocol _OptionalForFormat { var _formatDescription: String { get } }

extension Optional: _OptionalForFormat {
    var _formatDescription: String {
        switch self {
        case .some(let wrapped): return _PrintfFormat.describe(wrapped)
        case .none: return "(null)"
        }
    }
}
