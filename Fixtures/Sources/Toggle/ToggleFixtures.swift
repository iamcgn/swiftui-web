// Toggle fixtures: the macOS checkbox (default), switch and button styles, label alignment,
// hidden labels, the disabled look, and a behaviour fixture driven by a model.
import SwiftUI
import FixtureKit

/// Drives `toggle/steps`.
@Observable
public final class ToggleModel {
    public var isOn = false
    public init() {}
}

public enum ToggleFixtures {
    /// Checkbox geometry: control, label spacing, baseline alignment with plain text, hidden
    /// label, disabled appearance.
    public static let basic = Fixture("toggle/basic", size: CGSize(width: 320, height: 240)) {
        VStack(alignment: .leading, spacing: 12) {
            Toggle("Enabled", isOn: .constant(true)).probe("on")
            Toggle("Enabled", isOn: .constant(false)).probe("off")
            Toggle(isOn: .constant(true)) { Text("Hg").probe("customText") }.probe("custom")
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Toggle("Hg", isOn: .constant(true)).probe("baselineToggle")
                Text("Hg").probe("baselineText")
            }
            .probe("baselineRow")
            Toggle("Enabled", isOn: .constant(true)).labelsHidden().probe("hidden")
            Toggle("Enabled", isOn: .constant(true)).disabled(true).probe("disabled")
            Toggle("Enabled", isOn: .constant(false)).disabled(true).probe("disabledOff")
        }
        .probe("stack")
    }

    /// Switch, button and explicit checkbox styles; a switch next to a bordered button.
    public static let styles = Fixture("toggle/styles", size: CGSize(width: 320, height: 300)) {
        VStack(alignment: .leading, spacing: 12) {
            Toggle("Enabled", isOn: .constant(true)).toggleStyle(.switch).probe("switchOn")
            Toggle("Enabled", isOn: .constant(false)).toggleStyle(.switch).probe("switchOff")
            Toggle("Enabled", isOn: .constant(true)).toggleStyle(.switch).labelsHidden().probe("switchHidden")
            Toggle("Enabled", isOn: .constant(true)).toggleStyle(.button).probe("buttonOn")
            Toggle("Enabled", isOn: .constant(false)).toggleStyle(.button).probe("buttonOff")
            #if !os(iOS)   // macOS-only API (true on macOS, wasm and Linux); the iOS builds render only ios/ fixtures
            Toggle("Enabled", isOn: .constant(true)).toggleStyle(.checkbox).probe("checkbox")
            #endif
            HStack(spacing: 8) {
                Toggle("Enabled", isOn: .constant(true)).toggleStyle(.switch).probe("rowSwitch")
                Button("OK") {}.probe("rowButton")
                Toggle("Enabled", isOn: .constant(true)).probe("rowCheckbox")
            }
            .probe("row")
        }
        .probe("stack")
    }

    /// The control sizes: a checkbox and a switch at each, with the label and with the control
    /// alone, on and off.
    public static let sizes = Fixture("toggle/sizes", size: CGSize(width: 480, height: 280)) {
        VStack(alignment: .leading, spacing: 10) {
            sizeRow("mini", .mini)
            sizeRow("small", .small)
            sizeRow("regular", .regular)
            sizeRow("large", .large)
            sizeRow("extraLarge", .extraLarge)
        }
        .probe("stack")
    }

    /// What a control size changes outside the controls: plain text, text with a font of its own, a
    /// label, a bare symbol, a labelled row and a stepper's label.
    public static let textSizes = Fixture("toggle/text-sizes", size: CGSize(width: 560, height: 260)) {
        VStack(alignment: .leading, spacing: 12) {
            textRow("mini", .mini)
            textRow("small", .small)
            textRow("regular", .regular)
            textRow("large", .large)
            textRow("extraLarge", .extraLarge)
        }
        .probe("stack")
    }

    /// The same on iOS, where a control size leaves text alone.
    public static let iOSTextSizes = Fixture("ios/toggle/text-sizes", size: CGSize(width: 320, height: 260)) {
        VStack(alignment: .leading, spacing: 12) {
            ForEach([("mini", ControlSize.mini), ("small", .small), ("regular", .regular), ("large", .large), ("extraLarge", .extraLarge)], id: \.0) { name, size in
                HStack(spacing: 14) {
                    Text("Apple").probe("\(name)Text")
                    Label("Apple", systemImage: "globe").probe("\(name)Label")
                }
                .controlSize(size)
            }
        }
        .probe("stack")
    }.platform(.iOS)

    /// The rest of it on iOS: text in `.body` and a bare symbol.
    public static let iOSSymbolSizes = Fixture("ios/toggle/symbol-sizes", size: CGSize(width: 320, height: 260)) {
        VStack(alignment: .leading, spacing: 12) {
            ForEach([("mini", ControlSize.mini), ("small", .small), ("regular", .regular), ("large", .large), ("extraLarge", .extraLarge)], id: \.0) { name, size in
                HStack(spacing: 14) {
                    Text("Apple").font(.body).probe("\(name)Body")
                    Image(systemName: "globe").probe("\(name)Symbol")
                }
                .controlSize(size)
            }
        }
        .probe("stack")
    }.platform(.iOS)

    @MainActor private static func textRow(_ name: String, _ size: ControlSize) -> some View {
        HStack(spacing: 14) {
            Text("Apple").probe("\(name)Text")
            Text("Apple").font(.body).probe("\(name)Body")
            Text("Apple").font(.system(size: 13)).probe("\(name)Fixed")
            Label("Apple", systemImage: "globe").probe("\(name)Label")
            Image(systemName: "globe").probe("\(name)Symbol")
            LabeledContent("Apple") { Text("Apple").probe("\(name)Value") }.fixedSize().probe("\(name)Content")
            Stepper("Apple", value: .constant(1)).probe("\(name)Stepper")
        }
        .controlSize(size)
        .probe("\(name)Row")
    }

    @MainActor private static func sizeRow(_ name: String, _ size: ControlSize) -> some View {
        HStack(spacing: 12) {
            Toggle("Enabled", isOn: .constant(true)).probe("\(name)Checkbox")
            Toggle("Enabled", isOn: .constant(false)).labelsHidden().probe("\(name)Box")
            Toggle("Enabled", isOn: .constant(true)).toggleStyle(.switch).probe("\(name)Switch")
            Toggle("Enabled", isOn: .constant(true)).toggleStyle(.switch).labelsHidden().probe("\(name)Knob")
            Toggle("Enabled", isOn: .constant(false)).toggleStyle(.switch).labelsHidden().probe("\(name)Off")
        }
        .controlSize(size)
        .probe("\(name)Row")
    }

    /// Behaviour: the checkbox and a text follow the model.
    public static let steps = Fixture(
        "toggle/steps", size: CGSize(width: 240, height: 120),
        model: { ToggleModel() },
        steps: [
            FixtureStep("on") { $0.isOn = true },
            FixtureStep("off") { $0.isOn = false },
        ]
    ) { model in
        HStack(spacing: 12) {
            Toggle("Enabled", isOn: Binding(get: { model.isOn }, set: { model.isOn = $0 })).probe("toggle")
            Text(model.isOn ? "On" : "Off").probe("state")
        }
        .probe("row")
    }

    /// The checkbox's default stack spacing next to text, another checkbox, a text field, a
    /// pop-up button, a slider, a button and a switch.
    public static let spacing = Fixture("toggle/spacing", size: CGSize(width: 320, height: 460)) {
        VStack(alignment: .leading) {
            Text("Above").probe("textAbove")
            Toggle("First", isOn: .constant(true)).probe("first")
            Toggle("Second", isOn: .constant(false)).probe("second")
            Text("Between").probe("textBetween")
            TextField("Field", text: .constant("Hello")).probe("field")
            Toggle("Third", isOn: .constant(false)).probe("third")
            Picker("Fruit", selection: .constant(1)) { Text("Apple").tag(1); Text("Banana").tag(2) }.probe("picker")
            Toggle("Fourth", isOn: .constant(false)).probe("fourth")
            Slider(value: .constant(0.5)).probe("slider")
            Toggle("Fifth", isOn: .constant(false)).probe("fifth")
            Button("Button") {}.probe("button")
            Toggle("Sixth", isOn: .constant(false)).probe("sixth")
            Toggle("Switch", isOn: .constant(false)).toggleStyle(.switch).probe("switch")
            Toggle("Seventh", isOn: .constant(false)).probe("seventh")
            TextField("Field", text: .constant("Hello")).probe("lastField")
            Text("Below").probe("textBelow")
        }
        .probe("stack")
    }

    public static let all: [Fixture] = [textSizes, iOSTextSizes, iOSSymbolSizes, basic, styles, steps, sizes, spacing]
}

/// A source for `Toggle(sources:isOn:)`.
public struct ToggleSource {
    public var value: Binding<Bool>
    public init(_ value: Binding<Bool>) { self.value = value }
}

extension ToggleFixtures {
    /// Mixed state from disagreeing sources, control sizes, tints. Out of the golden set: macOS
    /// 26.6 draws a 14 pt checkbox in a white bezel and a 22 pt switch with a round knob (the
    /// 26.2 goldens above have 16 and 24 with a pill knob), and an inactive window shows no tint;
    /// its measurements are in Docs/elements/Toggle.md ("macOS 26.6").
    public static let looks = Fixture("toggle/looks", size: CGSize(width: 320, height: 300)) {
        VStack(alignment: .leading, spacing: 12) {
            Toggle("Enabled", isOn: .constant(true)).probe("on")
            Toggle("Mixed", sources: [ToggleSource(.constant(true)), ToggleSource(.constant(false))], isOn: \.value).probe("mixed")
            Toggle("Agree", sources: [ToggleSource(.constant(true)), ToggleSource(.constant(true))], isOn: \.value).probe("sourcesOn")
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Toggle("Mini", isOn: .constant(true)).controlSize(.mini).probe("mini")
                Toggle("Small", isOn: .constant(true)).controlSize(.small).probe("small")
                Toggle("Large", isOn: .constant(true)).controlSize(.large).probe("large")
            }
            .probe("sizes")
            HStack(spacing: 8) {
                Toggle("Mini", isOn: .constant(true)).toggleStyle(.switch).controlSize(.mini).probe("switchMini")
                Toggle("Small", isOn: .constant(true)).toggleStyle(.switch).controlSize(.small).probe("switchSmall")
            }
            .probe("switchSizes")
            Toggle("Large", isOn: .constant(true)).toggleStyle(.switch).controlSize(.large).probe("switchLarge")
            Toggle("Tinted", isOn: .constant(true)).tint(.red).probe("tinted")
            Toggle("Tinted", isOn: .constant(true)).toggleStyle(.switch).tint(.red).probe("tintedSwitch")
        }
        .probe("stack")
    }
}
