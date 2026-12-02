// The Foundation calls GRDB makes beside SQLite's own (issue 549): numbers and strings made from
// a class's metatype, a decimal's text in the POSIX locale, regular-expression replacement in a
// mutable string, strings read from a buffer SQLite owns, and `ReferenceConvertible` as a
// constraint. The answers are Apple's, and the cases run against Foundation on macOS and Linux
// too, so the wasm forms (WebFoundation) answer as Foundation's do.
import Testing
import WebFoundation

#if !canImport(Darwin)
/// A value type with a class counterpart, as GRDB's `DatabaseValueConvertible` defaults expect.
/// (On Apple's platforms the protocol also asks for Objective-C bridging, which only Foundation's
/// own value types have, so the test there uses `Date`.)
private struct Celsius: ReferenceConvertible {
    typealias ReferenceType = NSNumber
    var degrees: Int
    var description: String { "\(degrees)°" }
    var debugDescription: String { "Celsius(\(degrees))" }
}
#endif

/// Reads a buffer with `String(bytesNoCopy:...)` without its deprecation in Foundation (GRDB
/// still calls it, and warnings are errors here).
private protocol NoCopyReading {
    init?(bytesNoCopy bytes: UnsafeMutableRawPointer, length: Int, encoding: String.Encoding, freeWhenDone: Bool)
}
extension String: NoCopyReading {}

private func readNoCopy<T: NoCopyReading>(_ type: T.Type, _ bytes: UnsafeMutableRawPointer, length: Int) -> T? {
    T(bytesNoCopy: bytes, length: length, encoding: .utf8, freeWhenDone: false)
}

private func referenceName<T: ReferenceConvertible>(_ value: T) -> String {
    "\(T.ReferenceType.self)"
}

#if !os(Linux)
// GRDB makes these from `Self` in its `NSNumber` and `NSString` conformances (not on Linux).
extension NSNumber {
    fileprivate static func _grdbMake(_ value: Int64) -> Self { self.init(value: value) }
    fileprivate static func _grdbMake(_ value: Double) -> Self { self.init(value: value) }
}

extension NSString {
    fileprivate static func _grdbMake(_ string: String) -> Self { self.init(string: string) }
}
#endif

@Suite struct GRDBFoundationTests {
    @Test func aValueNamesItsReferenceType() {
        #if canImport(Darwin)
        #expect(referenceName(Date(timeIntervalSince1970: 0)) == "NSDate")
        #else
        let warm = Celsius(degrees: 21)
        #expect(referenceName(warm) == "NSNumber")
        #expect(warm == Celsius(degrees: 21) && warm.description == "21°")
        #endif
    }

    #if !os(Linux)
    @Test func numbersAndStringsComeFromTheirMetatypes() {
        #expect(NSNumber._grdbMake(Int64(42)).int64Value == 42)
        #expect(NSNumber._grdbMake(2.5).doubleValue == 2.5)
        #expect(NSString._grdbMake("bread").substring(from: 0) == "bread")
        let mutable = NSMutableString._grdbMake("dough")
        mutable.append("!")
        #expect(mutable.substring(from: 0) == "dough!")
    }
    #endif

    @Test func numbersPrintWithoutALocale() {
        #expect(NSNumber(value: 1.5).description(withLocale: nil) == "1.5")
        #expect(NSNumber(value: Int64(-7)).description(withLocale: nil) == "-7")
    }

    @Test func aRegularExpressionReplacesInPlace() {
        // The wasm build matches on the host's engine, which a test host may lack.
        guard let plural = try? NSRegularExpression(pattern: "(ox)$", options: [.caseInsensitive]) else { return }
        let word = NSMutableString(string: "ox")
        let count = plural.replaceMatches(in: word, options: [], range: NSRange(location: 0, length: word.length), withTemplate: "$1en")
        #expect(count == 1 && word.substring(from: 0) == "oxen")

        let none = NSMutableString(string: "bread")
        #expect(plural.replaceMatches(in: none, options: [], range: NSRange(location: 0, length: none.length), withTemplate: "$1en") == 0)
        #expect(none.substring(from: 0) == "bread")
    }

    @Test func aStringReadsABufferItDoesNotOwn() {
        var bytes: [UInt8] = Array("sourdough starter".utf8)
        let first = bytes.withUnsafeMutableBytes { buffer in
            readNoCopy(String.self, buffer.baseAddress!, length: 9)
        }
        #expect(first == "sourdough")
        #expect(bytes.count == 17)
    }

    // OpenCC's wrapper (issue 560): a C string's UTF-8, and nil for bytes that are not UTF-8.
    @Test func aStringReadsUTF8FromACString() {
        let text = "粗麵包 sourdough"
        #expect(text.withCString { String(utf8String: $0) } == text)
        let invalid: [CChar] = [CChar(bitPattern: 0xC3), 0x28, 0]
        #expect(invalid.withUnsafeBufferPointer { String(utf8String: $0.baseAddress!) } == nil)
        #expect(String(utf8String: [0x72, 0x79, 0x65, 0, 0x21]) == "rye")
        #expect(String(utf8String: invalid) == nil)
    }
}
