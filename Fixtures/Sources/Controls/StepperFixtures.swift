// Stepper fixtures: label forms, ranges, hidden labels, custom labels, closures, rows, disabled,
// and a behaviour fixture whose echo text follows the model.
import SwiftUI
import FixtureKit

/// Drives `stepper/steps`.
@Observable
public final class StepperModel {
    public var count = 0
    public init() {}
}

public enum StepperFixtures {
    public static let basic = Fixture("stepper/basic", size: CGSize(width: 320, height: 320)) {
        VStack(alignment: .leading, spacing: 12) {
            Stepper("Count", value: .constant(1)).probe("basic")
            Stepper("Count", value: .constant(1), in: 0...10, step: 2).probe("ranged")
            Stepper("Count", value: .constant(1)).labelsHidden().probe("hidden")
            Stepper(value: .constant(1)) { Label("Count", image: "icon") }.probe("labelStepper")
            Stepper("Count", onIncrement: {}, onDecrement: {}).probe("closures")
            HStack(spacing: 8) {
                Text("Row").probe("rowText")
                Stepper("Count", value: .constant(1)).labelsHidden().probe("rowStepper")
                Button("OK") {}.probe("rowButton")
            }
            .probe("row")
            Stepper("Count", value: .constant(1)).disabled(true).probe("disabled")
            Stepper("Count", value: .constant(1)).frame(width: 200).probe("fixed")
        }
        .probe("stack")
    }

    public static let steps = Fixture(
        "stepper/steps", size: CGSize(width: 320, height: 80),
        model: { StepperModel() },
        steps: [
            FixtureStep("one") { $0.count = 1 },
            FixtureStep("two") { $0.count = 2 },
            FixtureStep("reset") { $0.count = 0 },
        ]
    ) { model in
        HStack(spacing: 12) {
            Stepper("Count", value: Binding(get: { model.count }, set: { model.count = $0 })).probe("stepper")
            Text("\(model.count)").probe("echo")
        }
        .probe("row")
    }

    /// The control sizes: a stepper with its label and alone, mini to extra large.
    public static let sizes = Fixture("stepper/sizes", size: CGSize(width: 240, height: 240)) {
        VStack(alignment: .leading, spacing: 10) {
            sizeRow("mini", .mini)
            sizeRow("small", .small)
            sizeRow("regular", .regular)
            sizeRow("large", .large)
            sizeRow("extraLarge", .extraLarge)
        }
        .probe("stack")
    }

    @MainActor private static func sizeRow(_ name: String, _ size: ControlSize) -> some View {
        HStack(spacing: 12) {
            Stepper("Count", value: .constant(1)).probe("\(name)Stepper")
            Stepper("Count", value: .constant(1)).labelsHidden().probe("\(name)Alone")
        }
        .controlSize(size)
        .probe("\(name)Row")
    }

    public static let all: [Fixture] = [basic, steps, sizes] + DisabledFixtures.all
}

/// Disabled looks of the controls the other fixtures leave enabled: pickers, a menu, a
/// disclosure group, button-style toggles, a progress bar, a gauge, a label and a symbol.
public enum DisabledFixtures {
    @MainActor static func samples(radio: Bool, label: String = "Site", symbol: Bool = true) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Pick", selection: .constant(1)) { Text("One").tag(1); Text("Two").tag(2) }.pickerStyle(.segmented).labelsHidden().probe("segmented")
            Picker("Fruit", selection: .constant(1)) { Text("Apple").tag(1); Text("Banana").tag(2) }.labelsHidden().probe("menuPicker")
            if radio {
                Picker("Radio", selection: .constant(1)) { Text("One").tag(1); Text("Two").tag(2) }.pickerStyle(.inline).labelsHidden().probe("radio")
            }
            HStack(spacing: 8) {
                Menu("Off") { Button("Cut") {} }.fixedSize().probe("menu")
                Toggle("Toggle", isOn: .constant(true)).toggleStyle(.button).probe("toggleOn")
                Toggle("Toggle", isOn: .constant(false)).toggleStyle(.button).probe("toggleOff")
            }
            HStack(spacing: 8) {
                Button("Plain") {}.buttonStyle(.borderless).probe("borderless")
                Label(label, systemImage: "globe").probe("label")
                // Not on iOS, whose bare symbol sizes this renderer only approximates.
                if symbol { Image(systemName: "star").probe("symbol") }
                Text("Apple").probe("text")
            }
            DisclosureGroup("Fruit") { Text("Apple") }.probe("disclosure")
            ProgressView(value: 0.5).probe("progress")
            Gauge(value: 0.4) { Text("Cap") }.gaugeStyle(.accessoryLinearCapacity).probe("gauge")
        }
        .padding(16)
        .disabled(true)
    }

    /// Disabled inputs: text fields, a text editor, a slider, a stepper, a date picker, a colour
    /// well and switches, in light and dark.
    @MainActor static func inputs(labelled: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("Placeholder", text: .constant("Hello")).textFieldStyle(.roundedBorder).probe("field")
            TextField("Placeholder", text: .constant("")).textFieldStyle(.roundedBorder).probe("emptyField")
            TextField("Placeholder", text: .constant("Hello")).textFieldStyle(.plain).probe("plainField")
            TextEditor(text: .constant("Hello")).frame(height: 40).probe("editor")
            Slider(value: .constant(0.5)).probe("slider")
            Stepper("Count", value: .constant(1)).probe("stepper")
            DatePicker("Off", selection: .constant(DatePickerFixtures.fixed), displayedComponents: .date).probe("date")
            ColorPicker("Off", selection: .constant(Color.red)).probe("well")
            HStack(spacing: 12) {
                Toggle("Toggle", isOn: .constant(true)).toggleStyle(.switch).labelsHidden().probe("switchOn")
                Toggle("Toggle", isOn: .constant(false)).toggleStyle(.switch).labelsHidden().probe("switchOff")
            }
            // macOS: which controls dim their label.
            if labelled {
                Picker("Fruit", selection: .constant(1)) { Text("Apple").tag(1) }.fixedSize().probe("labelledPicker")
                Slider(value: .constant(0.5)) { Text("Count") }.probe("labelledSlider")
            }
        }
        .padding(16)
        .environment(\.timeZone, DatePickerFixtures.utc)
        .disabled(true)
    }

    public static let inputsLight = Fixture("button/disabled-inputs", size: CGSize(width: 320, height: 420)) { inputs(labelled: true) }
    public static let inputsDark = Fixture("dark/disabled-inputs", size: CGSize(width: 320, height: 420)) { inputs(labelled: true) }.colorScheme(.dark)
    public static let iOSInputs = Fixture("ios/controls/disabled-inputs", size: CGSize(width: 320, height: 480)) { inputs() }.platform(.iOS)
    public static let iOSDarkInputs = Fixture("ios/dark/disabled-inputs", size: CGSize(width: 320, height: 480)) { inputs() }
        .platform(.iOS).colorScheme(.dark)

    public static let more = Fixture("button/disabled-more", size: CGSize(width: 320, height: 340)) { samples(radio: true, label: "Open site") }
    public static let darkMore = Fixture("dark/disabled-more", size: CGSize(width: 320, height: 340)) { samples(radio: true, label: "Open site") }.colorScheme(.dark)
    public static let iOSMore = Fixture("ios/controls/disabled-more", size: CGSize(width: 320, height: 420)) { samples(radio: false, symbol: false) }.platform(.iOS)
    public static let iOSDarkMore = Fixture("ios/dark/disabled-more", size: CGSize(width: 320, height: 420)) { samples(radio: false, symbol: false) }
        .platform(.iOS).colorScheme(.dark)

    /// iOS's button-style toggle, on and off: plain, tinted, at the control sizes, in a form.
    @MainActor static func toggleButtons() -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Toggle("Toggle", isOn: .constant(true)).probe("on")
                Toggle("Toggle", isOn: .constant(false)).probe("off")
            }
            HStack(spacing: 8) {
                Toggle("Toggle", isOn: .constant(true)).probe("tintedOn")
                Toggle("Toggle", isOn: .constant(false)).probe("tintedOff")
            }
            .tint(.red)
            HStack(spacing: 8) {
                Toggle("Small", isOn: .constant(true)).controlSize(.small).probe("smallOn")
                Toggle("Small", isOn: .constant(false)).controlSize(.small).probe("smallOff")
                Toggle("Toggle", isOn: .constant(true)).controlSize(.large).probe("largeOn")
            }
            HStack(spacing: 8) {
                Toggle(isOn: .constant(true)) { Label("Site", systemImage: "globe") }.probe("labelOn")
                Toggle(isOn: .constant(false)) { Label("Site", systemImage: "globe") }.probe("labelOff")
            }
            HStack(spacing: 8) {
                Button("Bordered") {}.buttonStyle(.bordered).probe("bordered")
                Toggle("Toggle", isOn: .constant(true)).disabled(true).probe("disabledOn")
            }
        }
        .toggleStyle(.button)
        .padding(16)
    }

    public static let iOSToggleButtons = Fixture("ios/toggle/button-style", size: CGSize(width: 320, height: 330)) { toggleButtons() }.platform(.iOS)
    public static let iOSDarkToggleButtons = Fixture("ios/dark/toggle-button-style", size: CGSize(width: 320, height: 330)) { toggleButtons() }
        .platform(.iOS).colorScheme(.dark)

    public static let all: [Fixture] = [more, darkMore, iOSMore, iOSDarkMore, iOSToggleButtons, iOSDarkToggleButtons, inputsLight, inputsDark, iOSInputs, iOSDarkInputs]
}
