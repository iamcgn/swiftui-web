// The wasm `String(format:)` formatter held to Foundation's, natively: each format and its
// arguments through both, and the two must print the same.
import Testing
import Foundation
@testable import WebFoundation

@Suite struct StringFormatParityTests {
    /// Formats with the arguments Foundation takes as CVarArg; ours takes the same values.
    nonisolated(unsafe) static let cases: [(String, [any CVarArg])] = [
        ("%d", [42]), ("%5d|", [42]), ("%-5d|", [42]), ("%05d", [-42]), ("%+d % d", [7, 7]),
        ("%i and %u", [-3, 3]), ("%ld %lld %qd", [1, 2, 3]), ("%zd %td %jd", [4, 5, 6]),
        ("%d", [5_000_000_000]), ("%hd %hhd", [70_000, 300]), ("%hu %hhu", [-1, -1]),
        ("%x %X %#x %#X", [255, 255, 255, 255]), ("%o %#o", [8, 8]), ("%08.3x", [255]),
        ("%lx", [-1]), ("%llX", [Int64.max]), ("%u", [-1]), ("%lu", [UInt.max]),
        ("%f", [3.14159]), ("%.2f", [2.675]), ("%.0f %.0f", [0.5, 1.5]), ("%10.3f|", [-3.14159]),
        ("%-10.1f|", [2.25]), ("%+.1f", [2.0]), ("%e %E", [12345.678, 12345.678]),
        ("%.3e", [0.000123]), ("%g %g %g", [100000.0, 1000000.0, 0.0001]), ("%G", [1e-10]),
        ("%#.3g", [1.0]), ("%F", [1.5]), ("%f", [Float(0.1)]), ("%.15g", [0.1]),
        ("%*d|", [6, 42]), ("%-*d|", [6, 42]), ("%.*f", [3, 1.0]), ("%*.*f|", [8, 2, 3.14159]),
        ("%2$d %1$d", [1, 2]), ("%1$d %1$d", [9]), ("100%%", []), ("%c%c", [72, 105]),
        ("%@", ["text"]), ("%@ is %d", ["Answer", 42]), ("%10@|", ["pad"]), ("%-6@|", ["pad"]),
        ("%2$@ %1$@", ["world", "hello"]), ("[%@]", [""]), ("%@", [NSNumber(value: 1.5)]),
        ("%d%%", [50]), ("%.3d", [7]), ("%+05d", [42]), ("% 05.1f", [2.5]),
    ]

    @Test(arguments: cases.indices)
    func printsWhatFoundationPrints(_ index: Int) {
        let (format, arguments) = Self.cases[index]
        #if os(Linux)
        // Linux's Foundation ignores a width on %@, where Apple's pads the object's text.
        if format.contains("@|") { return }
        #endif
        let ours = _PrintfFormat.formatPlain(format, arguments.map { $0 as Any })
        let theirs = String(format: format, arguments: arguments)
        #expect(ours == theirs, "\(format)")
    }

    @Test func theLocaleFormsGroupAndMarkTheDecimalAsFoundationsDo() {
        let german = Locale(identifier: "de_DE")
        for (format, arguments) in [("%d", [98765] as [any CVarArg]), ("%.2f", [1234.5]), ("%u", [1000]), ("%10.1f|", [12345.6])] {
            let ours = _PrintfFormat.formatPlain(format, arguments.map { $0 as Any }, locale: german)
            let theirs = String(format: format, locale: german, arguments: arguments)
            #expect(ours == theirs, "\(format)")
        }
    }
}
