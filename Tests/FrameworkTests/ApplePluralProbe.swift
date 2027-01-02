// What Foundation picks from a .stringsdict for fractional numbers, printed on macOS for the wasm
// plural rules to follow (the Bundle row's open point: fractions beyond the digits shown). Each
// PPROBE line is a language, a format and a value with the form Foundation chose.
#if canImport(Darwin)
import Foundation
import Testing

@Suite struct ApplePluralProbe {
    @Test func printApplesChoices() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("plural-probe-\(UUID().uuidString).bundle")
        defer { try? FileManager.default.removeItem(at: root) }
        let formats = ["d": "%d", "f": "%f", "1f": "%.1f", "2f": "%.2f", "g": "%g", "at": "%@"]
        for language in ["en", "fr", "ru", "pl", "cs", "lt"] {
            let folder = root.appendingPathComponent("\(language).lproj")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            var entries = ""
            for (key, spec) in formats.sorted(by: { $0.key < $1.key }) {
                let specifier = spec.dropFirst()
                entries += """
                <key>\(key)</key><dict><key>NSStringLocalizedFormatKey</key><string>%#@n@</string>
                <key>n</key><dict><key>NSStringFormatSpecTypeKey</key><string>NSStringPluralRuleType</string>
                <key>NSStringFormatValueTypeKey</key><string>\(specifier)</string>
                <key>zero</key><string>zero</string><key>one</key><string>one</string><key>two</key><string>two</string>
                <key>few</key><string>few</string><key>many</key><string>many</string><key>other</key><string>other</string></dict></dict>
                """
            }
            let plist = "<?xml version=\"1.0\" encoding=\"UTF-8\"?><plist version=\"1.0\"><dict>\(entries)</dict></plist>"
            try plist.write(to: folder.appendingPathComponent("Localizable.stringsdict"), atomically: true, encoding: .utf8)
        }
        let bundle = try #require(Bundle(path: root.path))
        for language in ["en", "fr", "ru", "pl", "cs", "lt"] {
            guard let path = bundle.path(forResource: language, ofType: "lproj"), let table = Bundle(path: path) else { continue }
            let locale = Locale(identifier: language)
            for value in [0.0, 0.5, 1.0, 1.5, 2.0, 2.5, 5.0, 21.0, 1.25] {
                for key in ["f", "1f", "2f", "g"] {
                    let format = table.localizedString(forKey: key, value: nil, table: nil)
                    print("PPROBE \(language) \(key) \(value) => \(String(format: format, locale: locale, value))")
                }
                let number = NSNumber(value: value)
                print("PPROBE \(language) at \(value) => \(String(format: table.localizedString(forKey: "at", value: nil, table: nil), locale: locale, number))")
            }
            for value in [0, 1, 2, 5, 21, 22, 25, 101] {
                print("PPROBE \(language) d \(value) => \(String(format: table.localizedString(forKey: "d", value: nil, table: nil), locale: locale, value))")
            }
        }
        #expect(Bool(true))
    }
}
#endif
