// Accessibility fixture: static text, an image with a label, a heading trait, a hidden view,
// a combined element, and the controls whose roles the overlay exposes. The golden is layout
// only; Playwright/accessibility-probe.mjs checks the DOM overlay's roles and labels.
import SwiftUI
import FixtureKit
#if os(WASI)
import WebFoundationFormats   // Measurement and Duration format styles
#endif

@Observable
public final class AccessibilityModel {
    public var volume = 0.25
    public var count = 2
    public init() {}
}

public enum AccessibilityFixtures {
    public static let basic = Fixture(
        "accessibility/basic", size: CGSize(width: 320, height: 300),
        model: { AccessibilityModel() }, steps: []
    ) { model in
        VStack(alignment: .leading, spacing: 10) {
            Text("Heading").accessibilityAddTraits(.isHeader).probe("heading")
            Text("Plain").probe("plain")
            Image("icon").accessibilityLabel("Icon image").probe("image")
            Text("Secret").accessibilityHidden(true).probe("hidden")
            HStack(spacing: 8) {
            Text("Card")
            Text("Detail")
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Card with detail")
            .probe("card")
            Button("Save") {}.accessibilityHint("Saves the document").accessibilityIdentifier("save").probe("button")
            Toggle("Flag", isOn: .constant(true)).toggleStyle(.switch).probe("switch")
            Slider(value: Binding(get: { model.volume }, set: { model.volume = $0 })).accessibilityLabel("Volume").probe("slider")
            Stepper("Count", value: Binding(get: { model.count }, set: { model.count = $0 })).probe("stepper")
        }
        .probe("stack")
    }

    /// Actions, levels, order, live regions, help and rotors on text alone (nothing that
    /// drifts between macOS releases): the golden is layout only, the probe checks the overlay.
    public static let actions = Fixture("accessibility/actions", size: CGSize(width: 320, height: 220)) {
        AccessibilityActionsDemo()
    }

    /// Browser-only (`probe/`, no golden): every picker style that shows its choices, the
    /// segmented one with its label hidden as MetalDemo's scene picker has it (#1606);
    /// Playwright/accessibility-probe.mjs reads the choices from the browser's accessible tree.
    public static let pickers = Fixture(
        "probe/accessibility-pickers", size: CGSize(width: 420, height: 320),
        model: { PickerAccessibilityModel() }, steps: []
    ) { model in
        VStack(alignment: .leading, spacing: 12) {
            Picker("Scene", selection: Binding(get: { model.scene }, set: { model.scene = $0 })) {
            Text("Cubes").tag(0); Text("Particles").tag(1); Text("Fractal").tag(2); Text("Glow").tag(3); Text("Swarm").tag(4)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            #if !os(iOS)   // macOS-only API (true on macOS, wasm and Linux); the iOS builds render only ios/ fixtures
            Picker("Size", selection: Binding(get: { model.size }, set: { model.size = $0 })) {
            Text("Small").tag(0); Text("Medium").tag(1); Text("Large").tag(2)
            }
            .pickerStyle(.radioGroup)
            #endif
            Picker("Speed", selection: Binding(get: { model.speed }, set: { model.speed = $0 })) {
            Text("Slow").tag(0); Text("Fast").tag(1)
            }
            .pickerStyle(.inline)
            Picker("Tool", selection: Binding(get: { model.tool }, set: { model.tool = $0 })) {
            Text("Pen").tag(0); Text("Brush").tag(1)
            }
            .pickerStyle(.palette)
            Text("Scene \(model.scene) size \(model.size) speed \(model.speed) tool \(model.tool)")
        }
    }

    /// The iOS styles (`probe/`, no golden): a segmented picker outside a row, which iOS draws
    /// without its label, and an inline picker's rows in a form.
    public static let iOSPickers = Fixture(
        "probe/ios-accessibility-pickers", size: CGSize(width: 390, height: 420),
        model: { PickerAccessibilityModel() }, steps: []
    ) { model in
        VStack(spacing: 12) {
            Picker("Scene", selection: Binding(get: { model.scene }, set: { model.scene = $0 })) {
            Text("Cubes").tag(0); Text("Particles").tag(1); Text("Fractal").tag(2)
            }
            .pickerStyle(.segmented)
            Form {
                Picker("Speed", selection: Binding(get: { model.speed }, set: { model.speed = $0 })) {
                    Text("Slow").tag(0); Text("Fast").tag(1)
                }
                .pickerStyle(.inline)
            }
        }
    }.platform(.iOS)

    /// Lists in languages WebFoundation's table doesn't carry, which the browser's
    /// Intl.ListFormat writes; Playwright/accessibility-probe.mjs reads the texts.
    public static let intlLists = Fixture("probe/intl-lists", size: CGSize(width: 300, height: 120)) {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(["fi_FI", "tr_TR"], id: \.self) { identifier in
            Text(AccessibilityFixtures.list(["a", "b", "c"], identifier))
            }
            HostFormattedTexts()
        }
        .padding()
    }

    /// Shift JIS bytes read as text (the browser's TextDecoder on wasm).
    static func shiftJIS(_ bytes: [UInt8]) -> String {
        "sjis " + (String(data: Data(bytes), encoding: .shiftJIS) ?? "none")
    }

    /// A Russian formatter's month names and full date (the browser's Intl on wasm).
    static func russianDate() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "ru_RU")
        formatter.timeZone = TimeZone(identifier: "UTC")
        formatter.dateStyle = .full
        return "ru " + formatter.monthSymbols[0] + "|" + formatter.standaloneMonthSymbols[0] + "|"
            + formatter.string(from: Date(timeIntervalSince1970: 1_798_761_600))
    }

    /// A German `Date.FormatStyle`, by style and by fields (the browser's Intl on wasm).
    static func germanFormatStyle() -> String {
        let date = Date(timeIntervalSince1970: 1_798_761_600)
        let style = Date.FormatStyle(date: .long, time: .omitted, locale: Locale(identifier: "de_DE"), timeZone: TimeZone(identifier: "UTC")!)
        let fields = Date.FormatStyle(locale: Locale(identifier: "de_DE"), timeZone: TimeZone(identifier: "UTC")!).weekday(.wide)
        return "de " + style.format(date) + "|" + fields.format(date)
    }

    /// German relative dates, numeric and named (the browser's Intl on wasm).
    /// A German unit name (the browser's Intl on wasm).
    static func germanKilometers() -> String {
        #if os(Linux)
        // Linux's Foundation has no measurement format style; the probe reads the wasm build.
        return "km"
        #else
        return "km " + Measurement(value: 5, unit: UnitLength.kilometers).formatted(.measurement(width: .wide).locale(Locale(identifier: "de_DE")))
        #endif
    }

    static func germanRelative() -> String {
        #if os(Linux)
        // Linux's Foundation has no RelativeDateTimeFormatter here; the probe reads the wasm build.
        return "rel"
        #else
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = Locale(identifier: "de_DE")
        let numeric = formatter.localizedString(fromTimeInterval: -3 * 86_400)
        formatter.dateTimeStyle = .named
        return "rel " + numeric + "|" + formatter.localizedString(fromTimeInterval: 86_400)
        #endif
    }

    static func list(_ items: [String], _ identifier: String) -> String {
        #if os(Linux)
        // Linux's Foundation has no ListFormatter; the probe reads the wasm build.
        return items.joined(separator: ", ")
        #else
        let formatter = ListFormatter()
        formatter.locale = Locale(identifier: identifier)
        return formatter.string(from: items) ?? ""
        #endif
    }

    public static let all: [Fixture] = [basic, actions, pickers, iOSPickers, intlLists]
}

@Observable
public final class PickerAccessibilityModel {
    public var scene = 4
    public var size = 1
    public var speed = 0
    public var tool = 1
    public init() {}
}

struct AccessibilityActionsDemo: View {
    @Namespace private var fruit
    @State private var archived = 0
    @State private var level = 3

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Overview").accessibilityHeading(.h1).probe("title")
            Text("Archived: \(archived)")
                .accessibilityAction(named: "Archive") { archived += 1 }
                .accessibilityAction { archived += 10 }
                .probe("card")
            Text("Level: \(level)")
                .accessibilityAdjustableAction { level += $0 == .increment ? 1 : -1 }
                .probe("level")
            Text("Third").accessibilitySortPriority(-1).probe("third")
            Text("Second").probe("second")
            Text("Ticker").accessibilityAddTraits(.updatesFrequently).help("Updates every second").probe("ticker")
            VStack(alignment: .leading, spacing: 10) {
            Text("Apple").accessibilityRotorEntry(id: "apple", in: fruit).probe("apple")
            Text("Banana").accessibilityRotorEntry(id: "banana", in: fruit).probe("banana")
            }
            .accessibilityRotor("Fruit") {
                AccessibilityRotorEntry("Apple", id: "apple", in: fruit)
                AccessibilityRotorEntry("Banana", id: "banana", in: fruit)
            }
        }
        .probe("stack")
    }
}

/// Texts the browser's Intl, TextDecoder and URL parser write. Their strings are made in a body,
/// so when the gallery mounts the fixture, after its host has installed those bridges.
struct HostFormattedTexts: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(AccessibilityFixtures.shiftJIS([0x82, 0xA0, 0x82, 0xA2, 0x82, 0xA4]))
            Text(AccessibilityFixtures.russianDate())
            Text(AccessibilityFixtures.germanFormatStyle())
            Text(AccessibilityFixtures.germanRelative())
            Text(AccessibilityFixtures.germanKilometers())
            Text("idn " + (URL(string: "https://\u{FF22}\u{FC}cher.example/")?.host ?? "none"))
            Text("cur " + 1.5.formatted(.currency(code: "USD").locale(Locale(identifier: "fr_CA"))))
            Text("dur " + Duration.seconds(11_100).formatted(.units(allowed: [.hours, .minutes], width: .wide).locale(Locale(identifier: "de_DE"))))
            Text("el " + "άδεια".uppercased(with: Locale(identifier: "el_GR")))
            Text("sv " + ["ö", "z", "a"].sorted { $0.compare($1, locale: Locale(identifier: "sv_SE")) == .orderedAscending }.joined(separator: " "))
            Text("cmp " + 1_234_567.formatted(.number.notation(.compactName).locale(Locale(identifier: "de_DE"))))
        }
    }
}
