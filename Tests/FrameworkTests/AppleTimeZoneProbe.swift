// Foundation's time zone abbreviations, printed on macOS for the wasm TimeZone to follow (the
// TimeZone row's open point: TimeZone(abbreviation:) and abbreviationDictionary). Each TZPROBE
// line is an abbreviation and the zone Foundation names for it.
#if canImport(Darwin)
import Foundation
import Testing

@Suite struct AppleTimeZoneProbe {
    @Test func printApplesAbbreviations() {
        for (abbreviation, identifier) in TimeZone.abbreviationDictionary.sorted(by: { $0.key < $1.key }) {
            print("TZPROBE dict \(abbreviation) \(identifier)")
        }
        for abbreviation in ["PST", "EST", "GMT", "UTC", "GMT+2", "UTC+02:00", "GMT-0530", "CET", "XYZ", "Z"] {
            print("TZPROBE init \(abbreviation) \(TimeZone(abbreviation: abbreviation)?.identifier ?? "nil")")
        }
        for seconds in [0, 3600, -19_800, 20_700, 86_400] {
            print("TZPROBE seconds \(seconds) \(TimeZone(secondsFromGMT: seconds)?.identifier ?? "nil")")
        }
        print("TZPROBE version \(TimeZone.timeZoneDataVersion.isEmpty ? "empty" : "set")")
    }
}
#endif
