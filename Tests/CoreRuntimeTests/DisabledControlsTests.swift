// Disabled looks of pickers, button-style toggles and disclosure groups, and iOS's button-style
// toggle (button/disabled-more, ios/controls/disabled-more, ios/toggle/button-style and their
// dark twins; macOS 27.0.1 and iOS 27.2).
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct DisabledControlsTests {
    private func runtime<V: View>(_ view: V, iOS: Bool = false, dark: Bool = false) -> Runtime {
        var environment = EnvironmentValues()
        if iOS { environment.platformProfile = .iOS }
        if dark { environment.colorScheme = .dark }
        let runtime = Runtime(environment: environment)
        runtime.textEngine = MonospaceTextEngine()
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 320, height: 200))
        return runtime
    }

    private func commands<V: View>(_ view: V, iOS: Bool = false, dark: Bool = false) -> [String] {
        runtime(view, iOS: iOS, dark: dark).render(scale: 2).commands.map(\.description)
    }
    private func has(_ commands: [String], _ text: String) -> Bool { commands.contains { $0.contains(text) } }

    /// iOS: on, the tint at 46/255 under a label in the tint, in light and dark; off, the label
    /// alone; both the size of a bordered button.
    @Test func iOSButtonToggle() throws {
        let on = commands(Toggle("A", isOn: .constant(true)).toggleStyle(.button), iOS: true)
        #expect(has(on, "#0088FF@\(46.0 / 255)"), "\(on)")
        #expect(on.contains { $0.hasPrefix("drawText") && $0.hasSuffix("#0088FF)") }, "\(on)")
        #expect(has(commands(Toggle("A", isOn: .constant(true)).toggleStyle(.button), iOS: true, dark: true), "#0091FF@\(46.0 / 255)"))
        let off = commands(Toggle("A", isOn: .constant(false)).toggleStyle(.button), iOS: true)
        #expect(!off.contains { $0.hasPrefix("fill") } && off.contains { $0.hasPrefix("drawText") && $0.hasSuffix("#0088FF)") }, "\(off)")
        #expect(has(commands(Toggle("A", isOn: .constant(true)).toggleStyle(.button).tint(.red), iOS: true), "#FF383C@\(46.0 / 255)"))
        // Disabled: the fill stays, the label is not the tint.
        let disabled = commands(Toggle("A", isOn: .constant(true)).toggleStyle(.button).disabled(true), iOS: true)
        #expect(has(disabled, "#0088FF@\(46.0 / 255)") && !disabled.contains { $0.hasPrefix("drawText") && $0.contains("#0088FF") }, "\(disabled)")
        let frames = runtime(HStack {
            Toggle("Abc", isOn: .constant(false)).toggleStyle(.button)._probe("toggle")
            Button("Abc") {}.buttonStyle(.bordered)._probe("button")
        }, iOS: true).probeFrames
        #expect(try #require(frames["toggle"]).size == (try #require(frames["button"])).size)
    }

    /// macOS, disabled: off, a disabled bordered button; on, the accent at 176/255.
    @Test func macButtonToggleDisabled() {
        let on = commands(Toggle("A", isOn: .constant(true)).toggleStyle(.button).disabled(true))
        #expect(has(on, "#0078F9@\(176.0 / 255)") && has(on, "#FFFFFF@0.5"), "\(on)")
        let enabled = commands(Toggle("A", isOn: .constant(true)).toggleStyle(.button))
        #expect(enabled.contains { $0.hasPrefix("fill") && $0.hasSuffix("#0078F9") }, "\(enabled)")
        let off = commands(Toggle("A", isOn: .constant(false)).toggleStyle(.button).disabled(true))
        let button = commands(Button("A") {}.disabled(true))
        #expect(off.filter { $0.hasPrefix("fill") }.map { $0.split(separator: " ").last } == button.filter { $0.hasPrefix("fill") }.map { $0.split(separator: " ").last }, "\(off) \(button)")
    }

    /// macOS, disabled: the track stays 20/255, the selected segment reads 35/255 over it,
    /// both titles are 66/255.
    @Test func macSegmentedDisabled() {
        let picker = Picker("P", selection: .constant(1)) { Text("One").tag(1); Text("Two").tag(2) }.pickerStyle(.segmented).labelsHidden()
        let disabled = commands(picker.disabled(true))
        #expect(has(disabled, "#000000@\(20.0 / 255)"), "\(disabled)")
        let over = (35.0 / 255 - 20.0 / 255) / (1 - 20.0 / 255)
        #expect(has(disabled, "#000000@\(over)"), "\(disabled)")
        #expect(disabled.filter { $0.hasPrefix("drawText") && $0.contains("#000000@\(66.0 / 255)") }.count == 2, "\(disabled)")
        #expect(has(commands(picker), "#000000@\(20.0 / 255)"))
    }

    /// A disabled disclosure group dims its label and keeps its chevron.
    @Test func disclosureDimsTheLabelOnly() {
        let group = DisclosureGroup("Abc") { Text("x") }
        func chevron(_ commands: [String]) -> String? { commands.first { $0.hasPrefix("strokePath") }?.split(separator: " ").last.map(String.init) }
        #expect(chevron(commands(group.disabled(true))) == chevron(commands(group)))
        #expect(chevron(commands(group.disabled(true), dark: true)) == "#FFFFFF")
        #expect(chevron(commands(group.disabled(true), iOS: true)) == chevron(commands(group, iOS: true)))
        let iOS = commands(group.disabled(true), iOS: true)
        #expect(!has(iOS, "0088FF"), "\(iOS)")
        #expect(has(commands(group, iOS: true), "0088FF"))
    }

    /// macOS: a capacity gauge with a label and no value label keeps the gap under its bar.
    @Test func macCapacityGaugeKeepsTheGap() throws {
        let gauge = Gauge(value: 0.4) { Text("Cap") }.gaugeStyle(.accessoryLinearCapacity)
        #expect(try #require(runtime(gauge._probe("g")).probeFrames["g"]).height == 36)
    }
}
#endif
