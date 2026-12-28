// What `tint(_:)` does to each control (paint/tint, dark/tint on macOS 27.0.1; ios/color/tint,
// ios/dark/tint on iOS 27.2).
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct TintOnControlsTests {
    private func commands<V: View>(_ view: V, iOS: Bool = false, dark: Bool = false) -> [String] {
        var environment = EnvironmentValues()
        if iOS { environment.platformProfile = .iOS }
        if dark { environment.colorScheme = .dark }
        let runtime = Runtime(environment: environment)
        runtime.textEngine = MonospaceTextEngine()
        runtime.mount(view.frame(width: 200))
        runtime.layout(in: CGSize(width: 320, height: 200))
        return runtime.render(scale: 2).commands.map(\.description)
    }

    private func has(_ commands: [String], _ color: String) -> Bool { commands.contains { $0.contains(color) } }

    /// macOS: a bordered button and a pop-up are the tint at 13/255 under a label in the tint;
    /// a prominent button fills with the tint itself. Without a tint, none of it.
    @Test func macButtonsAndPopUpsTakeTheTint() {
        let bordered = Button("A") {}.buttonStyle(.bordered)
        let tinted = commands(bordered.tint(.red))
        #expect(has(tinted, "#FF383C@\(13.0 / 255)"), "\(tinted)")
        #expect(tinted.contains { $0.contains("#FF383C") && !$0.contains("#FF383C@") }, "\(tinted)")
        #expect(!has(commands(bordered), "#FF383C"))
        // The same alpha in dark, on the dark red.
        #expect(has(commands(bordered.tint(.red), dark: true), "#FF4245@\(13.0 / 255)"))
        // A disabled one keeps the tint: the label at 82/255 over a fill at 7/255
        // (paint/tint-states).
        let disabled = commands(bordered.disabled(true).tint(.red))
        #expect(has(disabled, "#FF383C@\(7.0 / 255)") && has(disabled, "#FF383C@\(82.0 / 255)"), "\(disabled)")
        // The tint wins over a destructive role, bordered and prominent.
        let destructive = commands(Button("A", role: .destructive) {}.buttonStyle(.bordered).tint(.green))
        #expect(has(destructive, "#34C759@\(13.0 / 255)") && !has(destructive, "#FF383C"), "\(destructive)")
        let prominentDestructive = commands(Button("A", role: .destructive) {}.buttonStyle(.borderedProminent).tint(.green))
        #expect(prominentDestructive.contains { $0.hasSuffix("#34C759") } && !has(prominentDestructive, "#FF383C"), "\(prominentDestructive)")
        let prominent = commands(Button("A") {}.buttonStyle(.borderedProminent).tint(.red))
        #expect(prominent.contains { $0.hasSuffix("#FF383C") } && !has(prominent, "#007BFF"), "\(prominent)")
        let popUp = commands(Picker("P", selection: .constant(1)) { Text("One").tag(1) }.labelsHidden().tint(.red))
        #expect(has(popUp, "#FF383C@\(13.0 / 255)") && popUp.contains { $0.contains("#FF383C") && !$0.contains("#FF383C@") }, "\(popUp)")
    }

    /// macOS: a checkbox and a slider fill with the tint 2.4 % towards black, towards white in
    /// dark: red (255, 56, 60) is (249, 55, 59), the dark (255, 66, 69) is (255, 71, 73).
    @Test func macControlsShadeTheTint() {
        var environment = EnvironmentValues()
        environment._tint = .red
        let light = environment._controlAccent
        #expect((light.red * 255).rounded() == 249 && (light.green * 255).rounded() == 55 && (light.blue * 255).rounded() == 59, "\(light)")
        environment.colorScheme = .dark
        let dark = environment._controlAccent
        #expect((dark.red * 255).rounded() == 255 && (dark.green * 255).rounded() == 71 && abs(dark.blue * 255 - 73.5) < 1, "\(dark)")
        environment.platformProfile = .iOS
        let iOS = environment._controlAccent
        #expect((iOS.green * 255).rounded() == 66 && (iOS.blue * 255).rounded() == 69, "\(iOS)")
    }

    /// iOS: a plain button's label, a bordered button's label over the tint at 46/255 (51/255
    /// in dark), a prominent button's fill, a slider's fill and a menu picker's value.
    @Test func iOSControlsTakeTheTint() {
        let plain = commands(Button("A") {}.tint(.red), iOS: true)
        #expect(has(plain, "#FF383C") && !has(plain, "#0088FF"), "\(plain)")
        let bordered = Button("A") {}.buttonStyle(.bordered)
        #expect(has(commands(bordered.tint(.red), iOS: true), "#FF383C@\(46.0 / 255)"))
        #expect(has(commands(bordered.tint(.red), iOS: true, dark: true), "#FF4245@\(51.0 / 255)"))
        #expect(!has(commands(bordered, iOS: true), "#FF383C"))
        // Other tints are 64/255 in dark; yellow is 51/255 in light (ios/…/tint-states).
        #expect(has(commands(bordered.tint(.green), iOS: true, dark: true), "#30D158@\(64.0 / 255)"))
        #expect(has(commands(bordered.tint(.green), iOS: true), "#34C759@\(46.0 / 255)"))
        #expect(has(commands(bordered.tint(.yellow), iOS: true), "#FFCC00@\(51.0 / 255)"))
        // A bordered or prominent destructive button takes the tint; a borderless one stays red.
        let destructive = commands(Button("A", role: .destructive) {}.buttonStyle(.bordered).tint(.green), iOS: true)
        #expect(has(destructive, "#34C759@\(46.0 / 255)") && !has(destructive, "#FF383C"), "\(destructive)")
        let prominentDestructive = commands(Button("A", role: .destructive) {}.buttonStyle(.borderedProminent).tint(.green), iOS: true)
        #expect(has(prominentDestructive, "#34C759") && !has(prominentDestructive, "#FF383C"), "\(prominentDestructive)")
        let plainDestructive = commands(Button("A", role: .destructive) {}.tint(.green), iOS: true)
        #expect(has(plainDestructive, "#FF393B") && !has(plainDestructive, "#34C759"), "\(plainDestructive)")
        // Disabled, the tint is gone.
        #expect(!has(commands(bordered.tint(.green).disabled(true), iOS: true), "#34C759"))
        let prominent = commands(Button("A") {}.buttonStyle(.borderedProminent).tint(.red), iOS: true)
        #expect(has(prominent, "#FF383C") && !has(prominent, "#0088FF"), "\(prominent)")
        let slider = commands(Slider(value: .constant(0.5)).tint(.red), iOS: true)
        #expect(has(slider, "#FF383C") && !has(slider, "#0088FF"), "\(slider)")
        let menu = commands(Picker("P", selection: .constant(1)) { Text("One").tag(1) }.tint(.red), iOS: true)
        #expect(has(menu, "#FF383C") && !has(menu, "#0088FF"), "\(menu)")
    }

    /// `Color.accentColor` stays the accent under a tint; the `.tint` style follows it.
    @Test func theAccentColourIsNotTheTint() {
        let both = commands(HStack { Color.accentColor; Rectangle().fill(.tint) }.frame(height: 10).tint(.red))
        #expect(has(both, "#007AFF") && has(both, "#FF383C"), "\(both)")
    }
}
#endif

#if !os(WASI)
/// macOS 27's slider details (slider/basic): the value labels' distance and the disabled look.
@Suite @MainActor struct MacSliderDetailTests {
    private func runtime<V: View>(_ view: V) -> Runtime {
        let runtime = Runtime(environment: EnvironmentValues())
        runtime.textEngine = MonospaceTextEngine()
        runtime.mount(view.frame(width: 300))
        runtime.layout(in: CGSize(width: 320, height: 200))
        return runtime
    }

    /// A minimum and maximum value label stand 4 pt from the track.
    @Test func valueLabelsStandFourFromTheTrack() throws {
        let r = runtime(Slider(value: .constant(0.5), in: 0...1) { Text("V") } minimumValueLabel: { Text("Min")._probe("min") } maximumValueLabel: { Text("Max")._probe("max") }.labelsHidden())
        let minimum = try #require(r.probeFrames["min"]), maximum = try #require(r.probeFrames["max"])
        let track = try #require(r.render(scale: 2).commands.map(\.description).first { $0.hasPrefix("fillRRect(") })
        let numbers = track.dropFirst("fillRRect(".count).prefix { $0 != ")" }.split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
        #expect(abs(numbers[0] - Double(minimum.maxX) - 4) < 0.51, "\(track) \(minimum)")
        #expect(abs(Double(maximum.minX) - (numbers[0] + numbers[2]) - 4) < 0.51, "\(track) \(maximum)")
    }

    /// Disabled: the fill reads black at 37/255 with the track under it, and the knob keeps
    /// its shadow.
    @Test func theDisabledSliderKeepsItsKnob() {
        let commands = runtime(Slider(value: .constant(0.5)).disabled(true)).render(scale: 2).commands.map(\.description)
        let track = 25.0 / 255, fill = 1 - (1 - 37.0 / 255) / (1 - track)
        #expect(commands.contains { $0.hasPrefix("fillRRect(") && $0.hasSuffix("#000000@\(fill)") }, "\(commands)")
        #expect(commands.contains { $0.hasPrefix("beginShadow") }, "\(commands)")
    }
}
#endif
