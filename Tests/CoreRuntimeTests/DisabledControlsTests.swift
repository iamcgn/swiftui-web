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

    // MARK: Inputs (button/disabled-inputs, ios/controls/disabled-inputs and their dark twins)

    private func texts(_ commands: [String], _ text: String) -> [String] {
        commands.filter { $0.hasPrefix("drawText(\"\(text)\"") }.map { String($0.split(separator: " ").last ?? "") }
    }

    /// macOS dims a disabled toggle's label and no other control's.
    @Test func onlyAToggleDimsItsLabel() {
        func label<V: View>(_ view: V, disabled: Bool) -> [String] { texts(commands(view.disabled(disabled)), "Abc") }
        let stepper = Stepper("Abc", value: .constant(1))
        #expect(label(stepper, disabled: true) == label(stepper, disabled: false) && !label(stepper, disabled: true).isEmpty)
        let date = DatePicker("Abc", selection: .constant(Date(timeIntervalSinceReferenceDate: 0)), displayedComponents: .date)
        #expect(label(date, disabled: true) == label(date, disabled: false) && !label(date, disabled: true).isEmpty)
        let well = ColorPicker("Abc", selection: .constant(Color.red))
        #expect(label(well, disabled: true) == label(well, disabled: false) && !label(well, disabled: true).isEmpty)
        let slider = Slider(value: .constant(0.5)) { Text("Abc") }
        #expect(label(slider, disabled: true) == label(slider, disabled: false) && !label(slider, disabled: true).isEmpty)
        let picker = Picker("Abc", selection: .constant(1)) { Text("One").tag(1) }
        #expect(label(picker, disabled: true) == label(picker, disabled: false) && !label(picker, disabled: true).isEmpty)
        let toggle = Toggle("Abc", isOn: .constant(true))
        #expect(label(toggle, disabled: true) != label(toggle, disabled: false))
    }

    /// A disabled switch keeps its knob on macOS; on iOS the knob is white at half alpha and
    /// the track stops at it.
    @Test func disabledSwitchKnob() {
        let toggle = Toggle("A", isOn: .constant(false)).toggleStyle(.switch).labelsHidden()
        #expect(commands(toggle.disabled(true)).last == commands(toggle).last)
        let iOS = commands(toggle.disabled(true), iOS: true)
        #expect(iOS.last?.hasSuffix("#FFFFFF@0.5") == true, "\(iOS)")
        #expect(iOS.contains { $0.hasPrefix("fillPath") }, "\(iOS)")
        #expect(commands(toggle, iOS: true).last?.hasSuffix("#FFFFFF") == true)
    }

    /// A disabled well shows an opaque colour without the black and white under it.
    @Test func disabledColorWell() {
        let well = ColorPicker("A", selection: .constant(Color.red)).labelsHidden()
        let enabled = commands(well), disabled = commands(well.disabled(true))
        #expect(disabled.count == enabled.count - 2, "\(enabled) \(disabled)")
        let clear = ColorPicker("A", selection: .constant(Color.red.opacity(0.5))).labelsHidden()
        #expect(commands(clear.disabled(true)).count == commands(clear).count)
    }

    /// A plain field's disabled text is black at 112/255, a bezelled one's fainter.
    @Test func disabledFieldText() {
        let plain = texts(commands(TextField("P", text: .constant("Abc")).textFieldStyle(.plain).disabled(true)), "Abc")
        let rounded = texts(commands(TextField("P", text: .constant("Abc")).textFieldStyle(.roundedBorder).disabled(true)), "Abc")
        #expect(plain.count == 1 && rounded.count == 1 && plain != rounded, "\(plain) \(rounded)")
        #expect(plain.first?.hasPrefix("#000000@\(112.0 / 255)".prefix(13)) == true, "\(plain)")
        // Enabled, a plain field's text is black at 249/255 and its prompt black at 191/255.
        #expect(texts(commands(TextField("P", text: .constant("Abc")).textFieldStyle(.plain)), "Abc") == ["#000000@\(249.0 / 255))"])
        #expect(texts(commands(TextField("Abc", text: .constant("")).textFieldStyle(.plain)), "Abc") == ["#000000@\(191.0 / 255))"])
        #expect(texts(commands(TextField("P", text: .constant("Abc")).textFieldStyle(.plain), iOS: true), "Abc") == ["#000000)"])
    }

    /// The editor's ground and text follow the appearance; iOS starts the text 14.5 lower.
    @Test func textEditorAppearance() {
        let editor = TextEditor(text: .constant("Abc")).frame(height: 40)
        #expect(commands(editor).contains { $0.hasPrefix("fillRect") && $0.hasSuffix("#FFFFFF") })
        #expect(texts(commands(editor), "Abc") == ["#000000)"])
        let dark = commands(editor, dark: true)
        #expect(dark.contains { $0.hasPrefix("fillRect") && $0.hasSuffix("#1E1E1E") }, "\(dark)")
        #expect(texts(dark, "Abc") == ["#FFFFFF)"])
        let iOSDark = commands(editor, iOS: true, dark: true)
        #expect(iOSDark.contains { $0.hasPrefix("fillRect") && $0.hasSuffix("#000000") }, "\(iOSDark)")
        #expect(texts(iOSDark, "Abc") == ["#FFFFFF)"])
    }

    /// A labelled iOS date picker takes the offered width; without its label it hugs.
    @Test func iOSDatePickerSpansItsWidth() throws {
        let date = Date(timeIntervalSinceReferenceDate: 0)
        let frames = runtime(VStack {
            DatePicker("Abc", selection: .constant(date), displayedComponents: .date)._probe("labelled")
            DatePicker("Abc", selection: .constant(date), displayedComponents: .date).labelsHidden()._probe("bare")
        }, iOS: true).probeFrames
        #expect(try #require(frames["labelled"]).width == 320)
        #expect(try #require(frames["bare"]).width < 320)
    }
}
#endif
