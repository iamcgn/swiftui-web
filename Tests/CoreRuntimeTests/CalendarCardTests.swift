// The macOS 27 graphical date picker's card and the clock beside it (datepicker/looks,
// datepicker/clock; macOS 27.0.1).
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct CalendarCardTests {
    private static let fixed = Date(timeIntervalSinceReferenceDate: 763744140)   // 15 March 2025, 15:09 UTC

    private func commands(_ components: DatePickerComponents, dark: Bool = false) -> [String] {
        var environment = EnvironmentValues()
        if dark { environment.colorScheme = .dark }
        environment.timeZone = TimeZone(secondsFromGMT: 0)!
        let runtime = Runtime(environment: environment)
        runtime.textEngine = MonospaceTextEngine()
        runtime.mount(DatePicker("D", selection: .constant(Self.fixed), displayedComponents: components).datePickerStyle(.graphical).labelsHidden()
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading))
        runtime.layout(in: CGSize(width: 400, height: 200))
        return runtime.render(scale: 2).commands.map(\.description)
    }

    /// A white card on whole pixels (half a point in is one, at 2x) half a point down, hairlines of 20/255 on three sides,
    /// 61/255 along the bottom and 31/255 under it, and the (230) rule under the weekdays.
    @Test func theCardAndItsRule() {
        let painted = commands(.date)
        #expect(painted.contains("fillRect(0.5, 0.5, 137.5, 147) #FFFFFF"), "\(painted.prefix(8))")
        #expect(painted.contains("fillRect(0.5, 0.5, 137.5, 0.5) #000000@\(20.0 / 255)"))
        #expect(painted.contains("fillRect(0.5, 147, 137.5, 0.5) #000000@\(61.0 / 255)"))
        #expect(painted.contains("fillRect(0.5, 147.5, 137.5, 0.5) #000000@\(31.0 / 255)"))
        #expect(painted.contains("fillRect(3, 37, 132.5, 1) #000000@\(25.0 / 255)"))
        // Dark keeps the rounded box.
        #expect(!commands(.date, dark: true).contains { $0.hasSuffix("#FFFFFF") && $0.hasPrefix("fillRect(0.5, 0.5") })
    }

    /// Weekdays in the secondary colour, the neighbouring months' days at 66/255 (macOS 27.0.1:
    /// 189, datepicker/graphical), 10 pt as the month's own days.
    @Test func weekdayAndNeighbourColours() {
        let painted = commands(.date)
        #expect(painted.contains { $0.hasPrefix("drawText(\"Su\"") && $0.hasSuffix("#000000@0.5)") }, "\(painted.filter { $0.hasPrefix("drawText(\"Su\"") })")
        // 23 February leads March 2025's grid; 15 March is the selection.
        #expect(painted.contains { $0.hasPrefix("drawText(\"23\" system 10 ") && $0.hasSuffix("#000000@\(66.0 / 255))") }, "\(painted.filter { $0.hasPrefix("drawText(\"23\"") })")
        #expect(painted.contains { $0.hasPrefix("drawText(\"15\"") && $0.hasSuffix("#000000@0.85)") })
    }

    /// The clock's ink is plain black, and beside the calendar the dial moves up and left.
    @Test func theClockBesideTheCalendar() throws {
        func cap(_ painted: [String]) -> String? { painted.last { $0.hasPrefix("fillPath") } }
        let alone = commands(.hourAndMinute), both = commands([.date, .hourAndMinute])
        #expect(cap(alone)?.hasSuffix("#000000") == true, "\(String(describing: cap(alone)))")
        #expect(alone.contains { $0.hasPrefix("drawText(\"12\"") && $0.hasSuffix("#000000)") })
        #expect(both.contains { $0.hasPrefix("translate(-1.25, -2)") || $0.contains("-1.25") }, "\(both.filter { $0.contains("translate") || $0.hasPrefix("save") }.prefix(6))")
    }
}
#endif
