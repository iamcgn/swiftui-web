// Small iOS looks re-measured against the iOS 26.0 goldens (Docs/elements/iOS.md): a link row's
// chevron in the tertiary label colour, no shadow under the switch's knob, and the compact date
// picker's date pill 11.75 either side of its text. Pixels: NativePixelTests ios/nav/basic,
// ios/toggle/basic, ios/datepicker/compact.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct IOSSmallLooksTests {
    private func commands<V: View>(_ view: V, dark: Bool = false) -> [String] {
        var environment = EnvironmentValues()
        environment.platformProfile = .iOS
        if dark { environment.colorScheme = .dark }
        let runtime = Runtime(environment: environment)
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 320, height: 300))
        return runtime.render(scale: 2).commands.map(\.description)
    }

    // The next three are too close to Apple's old values for the pixel tier (threshold 32), so
    // they are held here (iOS 27.2 goldens, 2026-12-29).

    /// `tertiarySystemFill`: (28, 28, 31) over black in ios/dark/datepicker-graphical.
    @Test func theDatePillWearsTheTertiarySystemFill() {
        let picker = DatePicker("", selection: .constant(Date(timeIntervalSince1970: 0)), displayedComponents: .date).labelsHidden()
        #expect(commands(picker).contains { $0.hasPrefix("fillRRect") && $0.hasSuffix("#767680@0.12") })
        #expect(commands(picker, dark: true).contains { $0.hasPrefix("fillRRect") && $0.hasSuffix("#767680@0.24") })
    }

    /// Disabled, the capsule and the pill are the enabled ones at half opacity together: 255 over
    /// white, (45, 45, 48) over black (ios/controls/disabled-more and its dark twin).
    @Test func aDisabledSegmentedControlFadesAsOne() throws {
        let picker = Picker("", selection: .constant(1)) { Text("One").tag(1); Text("Two").tag(2) }.pickerStyle(.segmented)
        for dark in [false, true] {
            let enabled = commands(picker, dark: dark).filter { $0.hasPrefix("fillRRect") }, all = commands(picker.disabled(true), dark: dark)
            let start = try #require(all.firstIndex { $0.hasPrefix("beginGroup") && $0.contains("0.5") }), end = try #require(all.firstIndex { $0.hasPrefix("endGroup") })
            #expect(enabled.count == 2 && Array(all[(start + 1)..<end]) == enabled, "\(all)")
        }
    }

    /// systemRed, (255, 56, 60) (ios/tabs/badges-all).
    @Test func aTabsBadgeIsSystemRed() {
        let tabs = TabView { Tab("Home", systemImage: "house") { Text("Content") }.badge(3); Tab("Mail", systemImage: "envelope") { Text("Content") } }
        #expect(commands(tabs).contains { $0.hasPrefix("fillRRect") && $0.hasSuffix("#FF383C") })
    }

    @Test func theLinkChevronIsTheTertiaryLabelColour() {
        let list = commands(NavigationStack { List { NavigationLink("Go") { Text("There") } } })
        #expect(list.contains { $0.hasPrefix("strokePath(") && $0.contains("#3C3C43@0.3") })
        #expect(!list.contains { $0.hasPrefix("strokePath(") && $0.contains("#000000@0.3") })
    }

    /// Track and knob only: no third capsule a point under the knob.
    @Test func theSwitchKnobHasNoShadow() {
        for isOn in [false, true] {
            let capsules = commands(Toggle("Hi", isOn: .constant(isOn)).labelsHidden()).filter { $0.hasPrefix("fillRRect") }
            #expect(capsules.count == 2)
            #expect(!capsules.contains { $0.contains("#000000@0.15") })
            #expect(capsules.last?.hasSuffix("#FFFFFF") == true)
        }
    }

    /// iOS 27.2: 63 × 28 from the 61 pt frame's leading edge, the knob 2 from either end and 2 in
    /// above and below.
    @Test func theSwitchCapsuleRunsTwoPastItsFrame() throws {
        for (isOn, knobX) in [(false, 2.0), (true, 63 - 2.0 - 37)] {
            let capsules = commands(Toggle("Hi", isOn: .constant(isOn)).labelsHidden().frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)).filter { $0.hasPrefix("fillRRect") }
            #expect(capsules.first?.hasPrefix("fillRRect(0, 0, 63, 28) r=14") == true, "\(capsules)")
            #expect(capsules.last?.hasPrefix("fillRRect(\(Int(knobX)), 2, 37, 24)") == true)
        }
    }

    /// (118, 118, 124) at 41/255 in the light appearance, (118, 118, 128) at 82/255 in the dark one.
    @Test func theBorderedButtonWearsTheSystemFill() {
        let light = commands(Button("Go") {}.buttonStyle(.bordered))
        #expect(light.contains { $0.contains("#76767C@0.16") })
        let dark = commands(Button("Go") {}.buttonStyle(.bordered), dark: true)
        #expect(dark.contains { $0.contains("#767680@0.32") })
    }

    @Test func theDateAndTimePillsPadTheirTextAlike() {
        #expect(PlatformProfile.iOS.metrics.datePillDatePadding == 11.75)
        #expect(PlatformProfile.iOS.metrics.datePillPadding == 11.75)
        // iOS 27.2: capsules (the radius is capped at half the height), half a point wider, 4 apart.
        #expect(PlatformProfile.iOS.metrics.datePillCornerRadius >= PlatformProfile.iOS.metrics.datePillHeight / 2)
        #expect(PlatformProfile.iOS.metrics.datePillLeadingExtra == 0.5 && PlatformProfile.iOS.metrics.datePillGap == 4)
    }
}
#endif
