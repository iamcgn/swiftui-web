// The iOS looks of the menu button and a footer followed by a header. (The compact date picker is
// not measurable on Catalyst, which draws the Mac field: Docs/elements/iOS.md.)
import SwiftUI
import FixtureKit

public enum IOSPickersFixtures {
    /// Menu buttons: the automatic look, the button style, a hidden indicator, in a row with text.
    public static let menu = Fixture("ios/menu/basic", size: CGSize(width: 320, height: 300)) {
        VStack(alignment: .leading, spacing: 12) {
            Menu("Options") { Button("Cut") {}; Button("Copy") {} }.probe("menu")
            Menu("Plain") { Button("Cut") {} }.menuStyle(.button).probe("buttonStyle")
            Menu("Hidden") { Button("Cut") {} }.menuIndicator(.hidden).probe("noIndicator")
            Menu("Off") { Button("Cut") {} }.disabled(true).probe("disabled")
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("Hg").probe("rowText")
                Menu("Options") { Button("Cut") {} }.probe("rowMenu")
            }
            .probe("row")
        }
        .probe("stack")
    }.platform(.iOS)

    /// A footer followed by the next section's header.
    public static let listFooterHeader = Fixture("ios/list/footer-header", size: CGSize(width: 320, height: 400)) {
        List {
            Section {
                Text("Apple").probe("row1")
            } footer: {
                Text("Banana").probe("footer")
            }
            Section("Fruit") {
                Text("Cherry").probe("row2")
            }
        }
        .probe("list")
    }.platform(.iOS)

    // MARK: The graphical date picker (15 March 2025, 11:09 AM)

    static let utc = TimeZone(secondsFromGMT: 0)!
    static let day = DatePickerFixtures.fixed.addingTimeInterval(-4 * 3600)

    /// The graphical style as wide as an iPhone's margins leave: six weeks, Saturday selected.
    public static let calendar = Fixture("ios/datepicker/graphical", size: CGSize(width: 375, height: 420)) {
        VStack(spacing: 0) {
            DatePicker("Calendar", selection: .constant(day), displayedComponents: .date).datePickerStyle(.graphical).probe("calendar")
        }
        .padding(16)
        .environment(\.timeZone, utc)
        .probe("stack")
    }.platform(.iOS)

    /// Both components: the time's row under the calendar.
    public static let calendarTime = Fixture("ios/datepicker/graphical-time", size: CGSize(width: 375, height: 470)) {
        VStack(spacing: 0) {
            DatePicker("Calendar", selection: .constant(day)).datePickerStyle(.graphical).labelsHidden().frame(width: 320).probe("calendar")
        }
        .padding(16)
        .environment(\.timeZone, utc)
        .probe("stack")
    }.platform(.iOS)

    /// A range inside the month (days outside it and the paging chevrons are dimmed), 320 wide.
    public static let calendarRange = Fixture("ios/datepicker/graphical-range", size: CGSize(width: 375, height: 420)) {
        VStack(spacing: 0) {
            DatePicker("Calendar", selection: .constant(day), in: day.addingTimeInterval(-86400 * 5)...day.addingTimeInterval(86400 * 10), displayedComponents: .date)
                .datePickerStyle(.graphical).labelsHidden().frame(width: 320).probe("calendar")
        }
        .environment(\.timeZone, utc)
        .probe("stack")
    }.platform(.iOS)

    /// A five-week month (September 2026) in a form row.
    public static let calendarForm = Fixture("ios/datepicker/graphical-form", size: CGSize(width: 375, height: 480)) {
        Form {
            DatePicker("Calendar", selection: .constant(day.addingTimeInterval(86400 * 545)), displayedComponents: .date).datePickerStyle(.graphical).probe("calendar")
            Text("Row").probe("under")
        }
        .environment(\.timeZone, utc)
        .probe("form")
    }.platform(.iOS)

    /// Three chosen days, two of them neighbours, in a picker bounded by its month.
    public static let multipleDates = Fixture("ios/datepicker/multiple", size: CGSize(width: 375, height: 420)) {
        let march = Date(timeIntervalSince1970: 1_740_787_200)
        let days: Set<DateComponents> = [DateComponents(year: 2025, month: 3, day: 11), DateComponents(year: 2025, month: 3, day: 12), DateComponents(year: 2025, month: 3, day: 20)]
        return VStack(spacing: 0) {
            fixtureMultiDatePicker("Days", selection: .constant(days), in: march..<march.addingTimeInterval(86400 * 31)).probe("days")
        }
        .padding(16)
        .environment(\.timeZone, utc)
        .probe("stack")
    }.platform(.iOS)

    /// Three chosen days, two of them neighbours, at the picker's own height; days past the 28th
    /// are out of bounds.
    public static let multipleDatesFitted = Fixture("ios/datepicker/multiple-fitted", size: CGSize(width: 375, height: 420)) {
        let march = Date(timeIntervalSince1970: 1_740_787_200)
        let days: Set<DateComponents> = [DateComponents(year: 2025, month: 3, day: 11), DateComponents(year: 2025, month: 3, day: 12), DateComponents(year: 2025, month: 3, day: 20)]
        return VStack(spacing: 0) {
            fixtureMultiDatePicker("Days", selection: .constant(days), in: march..<march.addingTimeInterval(86400 * 27)).fixedSize(horizontal: false, vertical: true).probe("days")
        }
        .padding(16)
        .environment(\.timeZone, utc)
        .probe("stack")
    }.platform(.iOS)

    /// Disabled: the whole picker fades, its chevrons without the tint.
    public static let calendarDisabled = Fixture("ios/datepicker/graphical-disabled", size: CGSize(width: 375, height: 420)) {
        DatePicker("Calendar", selection: .constant(day)).datePickerStyle(.graphical).labelsHidden().disabled(true).frame(width: 320).probe("calendar")
            .environment(\.timeZone, utc)
    }.platform(.iOS)

    /// Right to left and tinted: the chevrons take the tint, the chosen day's disc does not.
    public static let calendarRTL = Fixture("ios/datepicker/graphical-rtl", size: CGSize(width: 375, height: 420)) {
        DatePicker("Calendar", selection: .constant(day)).datePickerStyle(.graphical).labelsHidden().tint(.red).frame(width: 320).probe("calendar")
            .environment(\.timeZone, utc)
            .environment(\.layoutDirection, .rightToLeft)
    }.platform(.iOS)

    /// The time alone: the compact style's pill with 8 around it, in a form and on its own.
    public static let calendarHour = Fixture("ios/datepicker/graphical-hour", size: CGSize(width: 375, height: 300)) {
        VStack(spacing: 0) {
            Form { DatePicker("Clock", selection: .constant(day), displayedComponents: .hourAndMinute).datePickerStyle(.graphical).probe("row") }.frame(height: 160)
            DatePicker("Clock", selection: .constant(day), displayedComponents: .hourAndMinute).datePickerStyle(.graphical).probe("alone").padding(.horizontal, 16)
        }
        .environment(\.timeZone, utc)
        .probe("stack")
    }.platform(.iOS)

    public static let calendarDark = Fixture("ios/dark/datepicker-graphical", size: CGSize(width: 375, height: 420)) {
        DatePicker("Calendar", selection: .constant(day), in: day.addingTimeInterval(-86400 * 12)...day.addingTimeInterval(86400 * 40)).datePickerStyle(.graphical).labelsHidden().frame(width: 320).probe("calendar")
            .environment(\.timeZone, utc)
    }.platform(.iOS).colorScheme(.dark)

    public static let all: [Fixture] = [menu, listFooterHeader, calendar, calendarTime, calendarRange, calendarForm, multipleDates, multipleDatesFitted, calendarDisabled, calendarRTL, calendarHour, calendarDark]
}
