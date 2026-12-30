// iOS's month calendar (Docs/elements/DatePicker.md, "The iOS calendar"): its size at a width,
// its columns and weeks, paging and choosing days, right to left and a multiple-date picker.
#if !os(WASI)
import Foundation
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

@Suite @MainActor struct IOSCalendarTests {
    nonisolated static let march15 = Date(timeIntervalSinceReferenceDate: 763744140 - 4 * 3600)   // 15 March 2025, 11:09 UTC
    @MainActor final class Box { var date = IOSCalendarTests.march15; var days: Set<DateComponents> = [] }

    private func calendar<V: View>(_ view: V, width: CGFloat = 320) throws -> (Runtime, IOSCalendarNode) {
        var environment = EnvironmentValues()
        environment.platformProfile = .iOS
        let r = Runtime(environment: environment)
        r.textEngine = MonospaceTextEngine()
        r.mount(view.frame(width: width).environment(\.timeZone, TimeZone(secondsFromGMT: 0)!))
        r.layout(in: CGSize(width: 520, height: 600))
        return (r, try #require(r.root.descendants(where: { $0 is IOSCalendarNode }).first as? IOSCalendarNode))
    }

    private func press(_ r: Runtime, _ node: IOSCalendarNode, _ rect: CGRect) {
        let point = CGPoint(x: node.frameInRoot.minX + rect.midX, y: node.frameInRoot.minY + rect.midY)
        r.pointerDown(at: point); r.pointerUp(at: point)
        r.layout(in: CGSize(width: 520, height: 600))
    }

    /// Heights measured on iOS 27.2 (240 to 440 wide), and the grid at 335, 320 and 303.
    @Test func sizesAndGrid() throws {
        typealias M = IOSCalendarMetrics
        for (width, height) in [(240.0, 299.0), (288, 304.5), (296, 310.5), (303, 315.5), (320, 327.5), (335, 338.5), (344, 344.5), (368, 362), (384, 373.5), (400, 378.5)] as [(CGFloat, CGFloat)] {
            #expect(M.height(width: width, multiple: false) == height, "\(width)")
        }
        for (width, height) in [(260.0, 307.0), (300, 321.5), (320, 335.5), (340, 350), (360, 364), (380, 378.5), (440, 386.5)] as [(CGFloat, CGFloat)] {
            #expect(M.height(width: width, multiple: true) == height, "\(width)")
        }
        #expect(M.weekPitch(height: 338.5, weeks: 6, multiple: false) == 39.5)
        #expect(M.weekPitch(height: 315.5, weeks: 5, multiple: false) == 43)
        #expect(M.weekPitch(height: 352, weeks: 6, multiple: true) == 40.5)
        let (_, node) = try calendar(DatePicker("D", selection: .constant(Self.march15), displayedComponents: .date).datePickerStyle(.graphical).labelsHidden())
        #expect(node.frame.size == CGSize(width: 320, height: 327.5))
        #expect(node.cell(row: 2, column: 6).size == CGSize(width: 45, height: 38))
    }

    @Test func aPressChoosesADayAndTheChevronsPage() throws {
        let box = Box()
        let (r, node) = try calendar(DatePicker("D", selection: Binding(get: { box.date }, set: { box.date = $0 }), in: Self.march15.addingTimeInterval(-86400 * 5)..., displayedComponents: .date)
            .datePickerStyle(.graphical).labelsHidden())
        press(r, node, node.cell(row: 3, column: 1))   // Monday the 17th; the time stays
        #expect(box.date == Self.march15.addingTimeInterval(2 * 86400))
        press(r, node, node.cell(row: 1, column: 0))   // the 2nd is before the range
        #expect(box.date == Self.march15.addingTimeInterval(2 * 86400))
        #expect(!node.canPage(by: -1) && node.canPage(by: 1))
        press(r, node, node.controls.previous)
        #expect(node.visibleMonth.month == 3)
        press(r, node, node.controls.next)
        #expect(node.visibleMonth.month == 4)
    }

    @Test func rightToLeftMirrorsTheGridAndTheChevrons() throws {
        let picker = DatePicker("D", selection: .constant(Self.march15), displayedComponents: .date).datePickerStyle(.graphical).labelsHidden()
        let (_, node) = try calendar(picker.environment(\.layoutDirection, .rightToLeft))
        #expect(node.cell(row: 0, column: 0).minX > node.cell(row: 0, column: 6).minX)
        #expect(node.controls.next.minX < node.controls.previous.minX)
        #expect(node.controls.next.minX == 9.5)
    }

    /// The day the upper bound falls on can be chosen, and the calendar opens on it.
    @Test func multipleDatesIncludeTheUpperBoundsDay() throws {
        let box = Box()
        let march = Date(timeIntervalSince1970: 1_740_787_200)
        let (r, node) = try calendar(MultiDatePicker("Days", selection: Binding(get: { box.days }, set: { box.days = $0 }), in: march..<march.addingTimeInterval(86400 * 31)), width: 343)
        #expect(node.visibleMonth.month == 4)
        #expect(node.isInRange(day: 1) && !node.isInRange(day: 2))
        press(r, node, node.cell(row: 0, column: 2))
        #expect(box.days.first?.day == 1 && box.days.first?.month == 4)
        #expect(!node.canPage(by: 1) && node.canPage(by: -1))
    }
}
#endif
