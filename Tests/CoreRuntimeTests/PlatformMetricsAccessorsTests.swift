// `PlatformMetricsAccessors.swift` is generated (scripts/platform-metrics-accessors.py): every
// member of the metrics table has a static accessor on `PlatformMetrics`, in the table's order.
// A member added without running the script compiles until something reads it through
// `PlatformMetrics`; this fails first.
#if !os(WASI)
import Testing
import Foundation

@Suite struct PlatformMetricsAccessorsTests {
    @Test func everyTableMemberHasAnAccessorInOrder() throws {
        let platform = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/SwiftUIWebCore/Platform")
        let table = try String(contentsOf: platform.appendingPathComponent("PlatformMetrics.swift"), encoding: .utf8).components(separatedBy: "\n")
        let accessors = try String(contentsOf: platform.appendingPathComponent("PlatformMetricsAccessors.swift"), encoding: .utf8).components(separatedBy: "\n")
        let start = try #require(table.firstIndex { $0.hasPrefix("package final class PlatformMetricsTable") })
        let end = try #require(table[start...].firstIndex { $0 == "}" })
        func name(_ line: String, after prefix: String) -> String? {
            guard line.hasPrefix(prefix) else { return nil }
            return String(line.dropFirst(prefix.count).prefix { $0.isLetter || $0.isNumber || $0 == "_" })
        }
        let members = table[(start + 1)..<end].compactMap { name($0, after: "    package var ") ?? name($0, after: "    package func ") }
        let generated = accessors.compactMap { name($0, after: "    package static var ") ?? name($0, after: "    package static func ") }
        #expect(members.count > 800)
        #expect(members == generated, "run scripts/platform-metrics-accessors.py: missing \(Set(members).subtracting(generated).sorted()), extra \(Set(generated).subtracting(members).sorted())")
    }
}
#endif
