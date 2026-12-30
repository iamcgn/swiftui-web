#if os(WASI)
import WebFoundation
#else
import Foundation
#endif

/// A value interpolated into a `LocalizedStringKey`, as the format specifier that stands for it
/// reads it.
package enum _LocalizedArgument: Equatable, Sendable {
    case signed(Int64)
    case unsigned(UInt64)
    case double(Double)
    case object(String)

    /// A value given with its own specifier (`"\(value, specifier: "%.1f")"`).
    init(_ value: some CVarArg) {
        switch value {
        case let v as Int: self = .signed(Int64(v))
        case let v as Int8: self = .signed(Int64(v))
        case let v as Int16: self = .signed(Int64(v))
        case let v as Int32: self = .signed(Int64(v))
        case let v as Int64: self = .signed(v)
        case let v as UInt: self = .unsigned(UInt64(v))
        case let v as UInt8: self = .unsigned(UInt64(v))
        case let v as UInt16: self = .unsigned(UInt64(v))
        case let v as UInt32: self = .unsigned(UInt64(v))
        case let v as UInt64: self = .unsigned(v)
        case let v as Double: self = .double(v)
        case let v as Float: self = .double(Double(v))
        #if !os(WASI) || canImport(ObjectiveC)
        case let v as CGFloat: self = .double(Double(v))
        #endif
        default: self = .object(String(describing: value))
        }
    }

    var value: Any {
        switch self {
        case .signed(let v): return v
        case .unsigned(let v): return v
        case .double(let v): return v
        case .object(let v): return v
        }
    }

    #if !os(WASI)
    var cVarArg: CVarArg {
        switch self {
        case .signed(let v): return v
        case .unsigned(let v): return v
        case .double(let v): return v
        case .object(let v): return NSString(string: v)
        }
    }
    #endif
}

/// How a `Text` of a localized key finds what to show.
package enum _LocalizedLookup {
    /// `format` filled with `arguments` in the current locale's conventions.
    static func fill(_ format: String, _ arguments: [_LocalizedArgument]) -> String {
        #if os(WASI)
        return String(format: format, locale: .current, arguments: arguments.map(\.value))
        #else
        return String(format: format, locale: .current, arguments: arguments.map(\.cVarArg))
        #endif
    }

    /// The table's entry for `format` with the arguments filled in, else `rendered`.
    static func string(format: String, arguments: [_LocalizedArgument], rendered: String, table: String?, bundlePath: String?) -> String {
        let bundle = bundlePath.flatMap { Bundle(path: $0) } ?? .main
        #if os(WASI)
        return bundle._localizedFormat(forKey: format, table: table, arguments: arguments.map(\.value)) ?? rendered
        #else
        // Foundation's lookup returns a format that remembers its plural forms, which filling it
        // in reads.
        let missing = "\u{1}\u{2}"
        let found = bundle.localizedString(forKey: format, value: missing, table: table)
        guard found != missing else { return rendered }
        return arguments.isEmpty ? found : String(format: found, locale: .current, arguments: arguments.map(\.cVarArg))
        #endif
    }
}
