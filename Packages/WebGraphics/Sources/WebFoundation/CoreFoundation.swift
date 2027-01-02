// Core Foundation's names on wasm, which has no Core Foundation (decision 0021): packages call
// the keychain and image APIs through CF types (keychain-swift's `kCFBooleanTrue`, Alamofire's
// `CFError`, Kingfisher's `CFDictionary`), and Apple's Foundation re-exports Core Foundation, so
// they are here for `import Foundation` and for the `CoreFoundation` and `Security` shadows
// (Packages/Shadows). Without the Objective-C runtime each CF type is the Swift type it bridges
// to on Apple platforms: a `CFDictionary` is the dictionary an app writes `as CFDictionary` (an
// identity coercion), a `CFString` is `String`, a `CFBoolean` is `Bool`. With the runtime the
// string, dictionary, boolean and number types are the objects Foundation bridges those values
// to, classes as on Apple's platforms, where they are toll-free bridged: a `kSecClass…` constant
// goes where an `AnyObject` is asked for, `[String?: AnyObject]() as CFDictionary` bridges, and
// `cfString as String` reads the text back (SwiftKeychainWrapper). Code here reads them through
// `_cfEntries` and `as String`, which compile either way. The clock types are in Threading.swift.
#if os(WASI)
public typealias CFTypeRef = AnyObject
#if canImport(ObjectiveC)
public typealias CFString = NSString
public typealias CFDictionary = _WebNSDictionary
#else
public typealias CFString = String
public typealias CFDictionary = [String: Any]
#endif

/// A CF dictionary's entries by string key: with the runtime, the bridged dictionary's entries
/// (string objects read as `String`, keys and values alike), else the dictionary itself.
public func _cfEntries(_ dictionary: CFDictionary?) -> [String: Any] {
    guard let dictionary else { return [:] }
    #if canImport(ObjectiveC)
    var result: [String: Any] = [:]
    for (key, value) in dictionary.entries {
        let name: String
        if let text = key.base as? _WebNSString { name = text.string } else if let text = key.base as? String { name = text } else { name = "\(key.base)" }
        result[name] = (value as? _WebNSString).map { $0.string as Any } ?? value
    }
    return result
    #else
    return dictionary
    #endif
}

/// Entries by string key as a CF dictionary (the bridged object with the runtime).
public func _cfDictionary(_ entries: [String: Any]) -> CFDictionary {
    #if canImport(ObjectiveC)
    _WebNSDictionary(entries: Dictionary(uniqueKeysWithValues: entries.map { (AnyHashable($0.key), $0.value) }))
    #else
    entries
    #endif
}
public typealias CFArray = [Any]
public typealias CFData = Data
public typealias CFURL = URL
#if canImport(ObjectiveC)
// With the Objective-C runtime a CF boolean or number is the object Foundation bridges it to, as
// on Apple's platforms, where `CFBoolean` and `CFNumber` are classes toll-free bridged to
// `NSNumber`: `number === kCFBooleanTrue` and `number as CFNumber` compile
// (swift-openapi-runtime's NSNumber encoding), and `true as Any` reads back `as? Bool`.
public typealias CFBoolean = NSNumber
public typealias CFNumber = NSNumber
#else
public typealias CFBoolean = Bool
public typealias CFNumber = Int
#endif
public typealias CFIndex = Int
public typealias CFError = NSError
/// A result code (Core Services' `OSStatus`, which the keychain functions return).
public typealias OSStatus = Int32
/// A bit set of options (Security's revocation flags).
public typealias CFOptionFlags = UInt

/// What allocates a CF object; every allocation here is Swift's, so callers pass nil or the
/// default.
public final class CFAllocator: @unchecked Sendable {
    fileprivate init() {}
}
public let kCFAllocatorDefault: CFAllocator! = CFAllocator()

/// The result code for success.
public let noErr: OSStatus = 0

/// A Core Foundation string encoding (`CFStringBuiltInEncodings`' raw values), and the
/// conversions between it, Foundation's `String.Encoding` raw values and IANA charset names
/// (OpenGraph reads a page's `charset` this way) for the encodings strings convert through here.
public typealias CFStringEncoding = UInt32
public let kCFStringEncodingInvalidId: CFStringEncoding = 0xFFFF_FFFF

/// (CF encoding, Foundation encoding, IANA name) for each encoding carried.
private let _cfEncodings: [(CFStringEncoding, UInt, String)] = [
    (0x0800_0100, 4, "utf-8"), (0x0600, 1, "us-ascii"), (0x0201, 5, "iso-8859-1"), (0x0500, 12, "windows-1252"),
    (0x0100, 10, "utf-16"), (0x1000_0100, 0x9000_0100, "utf-16be"), (0x1400_0100, 0x9400_0100, "utf-16le"),
    (0x0C00_0100, 0x8C00_0100, "utf-32"), (0x1800_0100, 0x9800_0100, "utf-32be"), (0x1C00_0100, 0x9C00_0100, "utf-32le"),
    (0x0000, 30, "macintosh"), (0x0202, 9, "iso-8859-2"), (0x0501, 15, "windows-1250"), (0x0502, 11, "windows-1251"),
    (0x0503, 13, "windows-1253"), (0x0504, 14, "windows-1254"),
]
private let _ianaAliases: [String: String] = ["utf8": "utf-8", "ascii": "us-ascii", "latin1": "iso-8859-1", "iso_8859-1": "iso-8859-1",
                                              "cp1252": "windows-1252", "utf16": "utf-16", "utf32": "utf-32", "mac": "macintosh",
                                              "macroman": "macintosh", "x-mac-roman": "macintosh", "latin2": "iso-8859-2", "iso_8859-2": "iso-8859-2",
                                              "cp1250": "windows-1250", "cp1251": "windows-1251", "cp1253": "windows-1253", "cp1254": "windows-1254"]

/// The encoding an IANA charset name (`"UTF-8"`, `"iso-8859-1"`) names, ignoring case;
/// `kCFStringEncodingInvalidId` for a name it does not know.
public func CFStringConvertIANACharSetNameToEncoding(_ theString: CFString!) -> CFStringEncoding {
    let name = (theString as String).lowercased()
    let canonical = _ianaAliases[name] ?? name
    return _cfEncodings.first { $0.2 == canonical }?.0 ?? kCFStringEncodingInvalidId
}
/// The IANA charset name of an encoding, nil for one it does not know.
public func CFStringConvertEncodingToIANACharSetName(_ encoding: CFStringEncoding) -> CFString! {
    _cfEncodings.first { $0.0 == encoding }.map { $0.2 as CFString }
}
/// The `String.Encoding` raw value of a CF encoding (`kCFStringEncodingInvalidId` for one it does not know).
public func CFStringConvertEncodingToNSStringEncoding(_ encoding: CFStringEncoding) -> UInt {
    _cfEncodings.first { $0.0 == encoding }?.1 ?? UInt(kCFStringEncodingInvalidId)
}
/// The CF encoding of a `String.Encoding` raw value (`kCFStringEncodingInvalidId` for one it does not know).
public func CFStringConvertNSStringEncodingToEncoding(_ encoding: UInt) -> CFStringEncoding {
    _cfEncodings.first { $0.1 == encoding }?.0 ?? kCFStringEncodingInvalidId
}

/// A `CFError`'s domain, code and user info (a `CFError` is an `NSError`).
public typealias CFErrorDomain = CFString
public func CFErrorGetDomain(_ err: CFError!) -> CFErrorDomain! { err.domain as CFString }
/// An error in `domain` with `code`.
public func CFErrorCreate(_ allocator: CFAllocator!, _ domain: CFErrorDomain!, _ code: CFIndex, _ userInfo: CFDictionary!) -> CFError! {
    NSError(domain: (domain.map { $0 as String }) ?? "", code: code, userInfo: _cfEntries(userInfo))
}
#if !canImport(ObjectiveC)
/// The same, for a domain given as an `NSString` (Starscream's `"..." as NSString?`); with the
/// runtime a `CFErrorDomain` is an `NSString`, so the one above takes it.
@_disfavoredOverload
public func CFErrorCreate(_ allocator: CFAllocator!, _ domain: NSString?, _ code: CFIndex, _ userInfo: CFDictionary!) -> CFError! {
    NSError(domain: domain?.string ?? "", code: code, userInfo: _cfEntries(userInfo))
}
#endif
public func CFErrorGetCode(_ err: CFError!) -> CFIndex { err.code }
public func CFErrorCopyUserInfo(_ err: CFError!) -> CFDictionary! { _cfDictionary(err.userInfo) }
public func CFErrorCopyDescription(_ err: CFError!) -> CFString! { err.localizedDescription as CFString }

/// A Core Foundation type's identifier: what `CFGetTypeID` answers for an object, compared with
/// a type's own (`CFGetTypeID(number) == CFBooleanGetTypeID()` tells a JSON boolean from the
/// integers 0 and 1, as RevenueCat's JSON encoding does). The values are this module's own.
public typealias CFTypeID = UInt
public func CFStringGetTypeID() -> CFTypeID { 7 }
public func CFNullGetTypeID() -> CFTypeID { 16 }
public func CFDictionaryGetTypeID() -> CFTypeID { 18 }
public func CFArrayGetTypeID() -> CFTypeID { 19 }
public func CFDataGetTypeID() -> CFTypeID { 20 }
public func CFBooleanGetTypeID() -> CFTypeID { 21 }
public func CFNumberGetTypeID() -> CFTypeID { 22 }
public func CFURLGetTypeID() -> CFTypeID { 29 }

/// A URL from a string, relative to `baseURL` when given (SwiftSoup's URL parsing on Apple
/// platforms); nil for a string that isn't a URL, as Core Foundation's is.
public func CFURLCreateWithString(_ allocator: CFAllocator!, _ URLString: CFString!, _ baseURL: CFURL!) -> CFURL! {
    guard let URLString else { return nil }
    return URL(string: URLString as String, relativeTo: baseURL)
}

/// The URL's string, as it was given (relative to its base, if it has one).
public func CFURLGetString(_ anURL: CFURL!) -> CFString! { anURL.map { $0.relativeString as CFString } }

/// The URL resolved against its base.
public func CFURLCopyAbsoluteURL(_ relativeURL: CFURL!) -> CFURL! { relativeURL?.absoluteURL }
public func CFErrorGetTypeID() -> CFTypeID { 30 }
public func CFDateGetTypeID() -> CFTypeID { 42 }

/// The Core Foundation type the object stands for: a number holding a boolean is a `CFBoolean`,
/// any other number a `CFNumber`, a string a `CFString`, and so on; 1 for any other object.
public func CFGetTypeID(_ cf: CFTypeRef!) -> CFTypeID {
    guard let cf else { return CFNullGetTypeID() }
    if let number = cf as? NSNumber {
        return number._webIsBoolean ? CFBooleanGetTypeID() : CFNumberGetTypeID()
    }
    switch cf {
    case is Bool: return CFBooleanGetTypeID()
    case is Int, is Int8, is Int16, is Int32, is Int64, is UInt, is UInt8, is UInt16, is UInt32, is UInt64,
         is Double, is Float: return CFNumberGetTypeID()
    case is NSString, is String: return CFStringGetTypeID()
    case is NSError: return CFErrorGetTypeID()
    case is Data: return CFDataGetTypeID()
    case is URL: return CFURLGetTypeID()
    case is Date: return CFDateGetTypeID()
    case is NSNull: return CFNullGetTypeID()
    default: return 1
    }
}

/// A range of a CF string or array: where it starts and how many it covers (Core Text's string
/// ranges, where a length of 0 runs to the end).
public struct CFRange: Equatable, Sendable {
    public var location: CFIndex
    public var length: CFIndex
    public init() { location = 0; length = 0 }
    public init(location: CFIndex, length: CFIndex) {
        self.location = location
        self.length = length
    }
}
public func CFRangeMake(_ loc: CFIndex, _ len: CFIndex) -> CFRange { CFRange(location: loc, length: len) }

/// An attributed string, which an app passes `as CFAttributedString` (an identity coercion here).
public typealias CFAttributedString = NSAttributedString
public typealias CFMutableAttributedString = NSMutableAttributedString
/// The length in UTF-16 units.
public func CFAttributedStringGetLength(_ aStr: CFAttributedString!) -> CFIndex { aStr.length }
public func CFAttributedStringGetString(_ aStr: CFAttributedString!) -> CFString! { aStr.string as CFString }

// Implicitly unwrapped, as Apple's Swift overlay declares them. With the Objective-C runtime they
// are the objects a `Bool` bridges to, so `true as AnyObject === kCFBooleanTrue`, as on Apple's.
public let kCFBooleanTrue: CFBoolean! = true
public let kCFBooleanFalse: CFBoolean! = false

/// The truth a CF boolean holds.
public func CFBooleanGetValue(_ boolean: CFBoolean!) -> Bool {
    #if canImport(ObjectiveC)
    boolean.boolValue
    #else
    boolean
    #endif
}

/// The C type a CF number holds, Core Foundation's raw values.
public enum CFNumberType: CFIndex, Sendable {
    case sInt8Type = 1, sInt16Type, sInt32Type, sInt64Type, float32Type, float64Type
    case charType, shortType, intType, longType, longLongType, floatType, doubleType
    case cfIndexType, nsIntegerType, cgFloatType
    /// The highest type, as Core Foundation's `kCFNumberMaxType`.
    public static var maxType: CFNumberType { .cgFloatType }
}

/// The type a number is stored as, by the width it was made with (`objCType`): 8, 16, 32 or 64
/// bits, a float or a double, or a char for a boolean (as `NSNumber(value: true)` reads on
/// Apple's platforms). An unsigned integer reads as the next wider signed one, as Core
/// Foundation stores it.
public func CFNumberGetType(_ number: NSNumber!) -> CFNumberType {
    if number._webIsBoolean { return .charType }
    switch number.objCType.pointee {
    case CChar(UInt8(ascii: "d")): return .float64Type
    case CChar(UInt8(ascii: "f")): return .float32Type
    case CChar(UInt8(ascii: "c")): return .sInt8Type
    case CChar(UInt8(ascii: "s")): return .sInt16Type
    case CChar(UInt8(ascii: "i")): return .sInt32Type
    default: return .sInt64Type
    }
}

/// Whether the number holds a floating-point value.
public func CFNumberIsFloatType(_ number: NSNumber!) -> Bool { [.float32Type, .float64Type].contains(CFNumberGetType(number)) }

// The Info.plist keys an app reads with `Bundle.main.object(forInfoDictionaryKey:)`
// (Clendar's `kCFBundleNameKey as String`), implicitly unwrapped as Apple declares them.
public let kCFBundleNameKey: CFString! = "CFBundleName"
public let kCFBundleVersionKey: CFString! = "CFBundleVersion"
public let kCFBundleIdentifierKey: CFString! = "CFBundleIdentifier"
public let kCFBundleExecutableKey: CFString! = "CFBundleExecutable"
public let kCFBundleInfoDictionaryVersionKey: CFString! = "CFBundleInfoDictionaryVersion"
public let kCFBundleDevelopmentRegionKey: CFString! = "CFBundleDevelopmentRegion"
public let kCFBundleLocalizationsKey: CFString! = "CFBundleLocalizations"
/// Core Foundation's null, which bridges to `NSNull` (a `CIContext` option's "no colour space").
public typealias CFNull = NSNull
public let kCFNull: CFNull! = NSNull()

/// The number of bytes in a data object.
public func CFDataGetLength(_ theData: CFData!) -> CFIndex { theData.count }

/// The bytes of a data object (UIImageColors reads an image's pixels through
/// `CFDataGetBytePtr(cgImage.dataProvider!.data)`). Apple's pointer lasts as long as the data
/// object; a `CFData` here is a `Data` value, which a caller often drops at once, so the last
/// few datas passed in are kept, and the pointer lasts until sixteen more have been.
public func CFDataGetBytePtr(_ theData: CFData!) -> UnsafePointer<UInt8>! {
    _CFDataBytes.keep(theData)
}

private enum _CFDataBytes {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var kept: [UnsafeMutableBufferPointer<UInt8>] = []
    static func keep(_ data: Data) -> UnsafePointer<UInt8> {
        // A copy of its own, so the pointer never depends on how `Data` stores its bytes.
        let copy = UnsafeMutableBufferPointer<UInt8>.allocate(capacity: max(1, data.count))
        _ = copy.initialize(from: data)
        lock.lock()
        defer { lock.unlock() }
        kept.append(copy)
        if kept.count > 16 { kept.removeFirst().deallocate() }
        return UnsafePointer(copy.baseAddress!)
    }
}
#endif
