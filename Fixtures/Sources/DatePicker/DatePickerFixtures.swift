// DatePicker fixtures: the macOS field with a stepper (default), the displayed components,
// hidden labels, a range, disabled, the compact/field/stepperField styles, the graphical
// calendar and clock, and a behaviour fixture whose date follows the model. Every fixture pins
// the time zone to UTC (the shown date is local time) and the locale to en_US.
import SwiftUI
import FixtureKit

/// Drives `datepicker/steps`.
@Observable
public final class DateModel {
    public var date = DatePickerFixtures.fixed
    public init() {}
}

public enum DatePickerFixtures {
    /// 15 March 2025, 15:09 UTC.
    public static let fixed = Date(timeIntervalSinceReferenceDate: 763744140)
    public static let utc = TimeZone(secondsFromGMT: 0)!   // a fixed offset: "UTC" by name needs ICU, absent on wasm

    public static let basic = Fixture("datepicker/basic", size: CGSize(width: 360, height: 320)) {
        VStack(alignment: .leading, spacing: 12) {
            DatePicker("Date", selection: .constant(fixed), displayedComponents: .date).probe("date")
            DatePicker("When", selection: .constant(fixed)).probe("dateTime")
            DatePicker("Time", selection: .constant(fixed), displayedComponents: .hourAndMinute).probe("time")
            DatePicker("Date", selection: .constant(fixed), displayedComponents: .date).labelsHidden().probe("hidden")
            DatePicker("Range", selection: .constant(fixed), in: fixed...fixed.addingTimeInterval(86400 * 30), displayedComponents: .date).probe("range")
            DatePicker("Off", selection: .constant(fixed), displayedComponents: .date).disabled(true).probe("disabled")
            HStack(spacing: 8) {
                Text("Row").probe("rowLabel")
                DatePicker("Date", selection: .constant(fixed), displayedComponents: .date).labelsHidden().probe("rowPicker")
                Button("OK") {}.probe("rowButton")
            }
            .probe("row")
        }
        .padding(20)
        .environment(\.timeZone, utc)
        .probe("stack")
    }

    public static let styles = Fixture("datepicker/styles", size: CGSize(width: 360, height: 240)) {
        VStack(alignment: .leading, spacing: 12) {
            DatePicker("Compact", selection: .constant(fixed), displayedComponents: .date).datePickerStyle(.compact).probe("compact")
            #if !os(iOS)   // macOS-only API (true on macOS, wasm and Linux); the iOS builds render only ios/ fixtures
            DatePicker("Field", selection: .constant(fixed), displayedComponents: .date).datePickerStyle(.field).probe("field")
            DatePicker("Stepper", selection: .constant(fixed), displayedComponents: .date).datePickerStyle(.stepperField).probe("stepper")
            DatePicker("Both", selection: .constant(fixed)).datePickerStyle(.field).probe("fieldBoth")
            #endif
            DatePicker("Clock", selection: .constant(fixed), displayedComponents: .hourAndMinute).datePickerStyle(.compact).probe("compactTime")
        }
        .padding(20)
        .environment(\.timeZone, utc)
        .probe("stack")
    }

    /// The stepper field and the plain field at every control size, without their labels.
    public static let sizes = Fixture("datepicker/sizes", size: CGSize(width: 600, height: 260)) {
        VStack(alignment: .leading, spacing: 12) {
            ForEach([("mini", ControlSize.mini), ("small", .small), ("regular", .regular), ("large", .large), ("extraLarge", .extraLarge)], id: \.0) { name, size in
                HStack(spacing: 12) {
                    DatePicker("Date", selection: .constant(fixed), displayedComponents: .date).probe("\(name)Date")
                    DatePicker("When", selection: .constant(fixed)).probe("\(name)DateTime")
                    DatePicker("Time", selection: .constant(fixed), displayedComponents: .hourAndMinute).probe("\(name)Time")
                    #if !os(iOS)
                    DatePicker("Field", selection: .constant(fixed)).datePickerStyle(.field).probe("\(name)Field")
                    #endif
                }
                .labelsHidden()
                .controlSize(size)
            }
        }
        .environment(\.timeZone, utc)
        .probe("stack")
    }

    public static let graphical = Fixture("datepicker/graphical", size: CGSize(width: 360, height: 300)) {
        DatePicker("Calendar", selection: .constant(fixed), displayedComponents: .date).datePickerStyle(.graphical)
            .padding(20)
            .environment(\.timeZone, utc)
            .probe("calendar")
    }

    /// The graphical calendar, disabled.
    public static let disabledGraphical = Fixture("datepicker/disabled-graphical", size: CGSize(width: 360, height: 300)) {
        DatePicker("Calendar", selection: .constant(fixed), displayedComponents: .date).datePickerStyle(.graphical)
            .disabled(true)
            .padding(20)
            .environment(\.timeZone, utc)
            .probe("calendar")
    }

    /// Other values in the field: a two-digit month with a one-digit day and AM (5 December
    /// 2025, 9:41), every slot full of 1s (11 November 2011, 11:11) and midnight on 1 January 2026.
    public static let values = Fixture("datepicker/values", size: CGSize(width: 360, height: 260)) {
        let mixed = Date(timeIntervalSinceReferenceDate: 786620460)
        let ones = Date(timeIntervalSinceReferenceDate: 342702660)
        let midnight = Date(timeIntervalSinceReferenceDate: 788918400)
        return VStack(alignment: .leading, spacing: 12) {
            DatePicker("Mixed", selection: .constant(mixed)).probe("mixed")
            DatePicker("Date", selection: .constant(ones)).probe("ones")
            DatePicker("When", selection: .constant(midnight)).probe("midnight")
            DatePicker("Time", selection: .constant(mixed), displayedComponents: .hourAndMinute).probe("time")
            #if !os(iOS)
            DatePicker("Field", selection: .constant(mixed)).datePickerStyle(.field).probe("field")
            DatePicker("Both", selection: .constant(ones)).datePickerStyle(.field).probe("fieldOnes")
            #endif
        }
        .padding(20)
        .environment(\.timeZone, utc)
        .probe("stack")
    }

    public static let clock = Fixture("datepicker/clock", size: CGSize(width: 360, height: 240)) {
        DatePicker("Clock", selection: .constant(fixed), displayedComponents: .hourAndMinute).datePickerStyle(.graphical)
            .padding(20)
            .environment(\.timeZone, utc)
            .probe("clock")
    }

    public static let steps = Fixture(
        "datepicker/steps", size: CGSize(width: 360, height: 120),
        model: { DateModel() },
        steps: [
            FixtureStep("nextDay") { $0.date = DatePickerFixtures.fixed.addingTimeInterval(86400) },
            FixtureStep("newYear") { $0.date = Date(timeIntervalSinceReferenceDate: 788918400 + 12 * 3600) },
        ]
    ) { model in
        VStack(alignment: .leading, spacing: 12) {
            DatePicker("Date", selection: Binding(get: { model.date }, set: { model.date = $0 })).probe("picker")
            Text("Echo").probe("echo")
        }
        .padding(20)
        .environment(\.timeZone, utc)
        .probe("stack")
    }

    /// The calendar with a range (days outside it dimmed) and both components graphical on one
    /// row (macOS 26.6 draws this calendar as 26.2 did; Docs/elements/DatePicker.md).
    public static let looks = Fixture("datepicker/looks", size: CGSize(width: 420, height: 360)) {
        VStack(alignment: .leading, spacing: 12) {
            DatePicker("Range", selection: .constant(fixed), in: fixed.addingTimeInterval(-86400 * 5)...fixed.addingTimeInterval(86400 * 10), displayedComponents: .date)
                .datePickerStyle(.graphical).labelsHidden().probe("rangeCalendar")
            DatePicker("Both", selection: .constant(fixed)).datePickerStyle(.graphical).labelsHidden().probe("both")
        }
        .padding(20)
        .environment(\.timeZone, utc)
        .probe("stack")
    }

    /// Fields in other locales. Out of the golden set: macOS 26.6 draws the field 24 tall and
    /// narrower than the 26.2 goldens above; the formats it showed ("15/03/2025, 15:09" for
    /// en_GB, "15.  3.2025, 15:09" for de_DE) are in Docs/elements/DatePicker.md.
    public static let locales = Fixture("datepicker/locales", size: CGSize(width: 420, height: 160)) {
        VStack(alignment: .leading, spacing: 12) {
            DatePicker("GB", selection: .constant(fixed)).labelsHidden().environment(\.locale, Locale(identifier: "en_GB")).probe("gb")
            DatePicker("DE", selection: .constant(fixed)).labelsHidden().environment(\.locale, Locale(identifier: "de_DE")).probe("de")
            DatePicker("FR", selection: .constant(fixed), displayedComponents: .date).labelsHidden().environment(\.locale, Locale(identifier: "fr_FR")).probe("fr")
            DatePicker("JA", selection: .constant(fixed)).labelsHidden().environment(\.locale, Locale(identifier: "ja_JP")).probe("ja")
        }
        .padding(20)
        .environment(\.timeZone, utc)
        .probe("stack")
    }

    public static let all: [Fixture] = [sizes, basic, styles, graphical, clock, steps, looks, values, disabledGraphical]
}
