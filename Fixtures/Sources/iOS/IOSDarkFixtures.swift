// The iOS profile's colours: the system palette in both appearances and the dark looks of
// text, controls, lists, forms and the navigation bar (Catalyst window in the dark style).
import SwiftUI
import FixtureKit

public enum IOSDarkFixtures {
    @MainActor private static func systemColorGrid() -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Color.red.probe("red"); Color.orange.probe("orange"); Color.yellow.probe("yellow"); Color.green.probe("green")
                Color.mint.probe("mint"); Color.teal.probe("teal"); Color.cyan.probe("cyan"); Color.blue.probe("blue")
            }
            HStack(spacing: 0) {
                Color.indigo.probe("indigo"); Color.purple.probe("purple"); Color.pink.probe("pink"); Color.brown.probe("brown")
                Color.white.probe("white"); Color.gray.probe("gray"); Color.black.probe("black"); Color.clear.probe("clear")
            }
            HStack(spacing: 0) {
                Color.primary.probe("primary"); Color.secondary.probe("secondary"); Color.accentColor.probe("accentColor")
                Rectangle().fill(.tertiary).probe("tertiary"); Rectangle().fill(.quaternary).probe("quaternary")
                Rectangle().probe("shapeDefault")
            }
        }
        .probe("stack")
    }

    /// The light palette (iOS 26 shares most of macOS 26's values; measured rather than assumed).
    public static let systemColors = Fixture("ios/color/system", size: CGSize(width: 400, height: 240)) {
        systemColorGrid()
    }.platform(.iOS)

    public static let darkSystemColors = Fixture("ios/dark/system-colors", size: CGSize(width: 400, height: 240)) {
        systemColorGrid()
    }.platform(.iOS).colorScheme(.dark)

    public static let darkText = Fixture("ios/dark/text", size: CGSize(width: 320, height: 240)) {
        VStack(alignment: .leading, spacing: 12) {
            Text("Hello").probe("primary")
            Text("Hello").foregroundStyle(.secondary).probe("secondary")
            Text("Hello").foregroundStyle(.tertiary).probe("tertiary")
            Text("Hello").foregroundColor(.red).probe("red")
            Text("Hello").disabled(true).probe("disabled")
            Link("Hello", destination: URL(string: "https://example.com")!).probe("link")
            Divider().probe("divider")
            Text("Hello").underline().probe("underlined")
        }
        .probe("stack")
    }.platform(.iOS).colorScheme(.dark)

    public static let darkControls = Fixture("ios/dark/controls", size: CGSize(width: 320, height: 560)) {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Button("OK") {}.probe("plain")
                Button("Bordered") {}.buttonStyle(.bordered).probe("bordered")
                Button("Prominent") {}.buttonStyle(.borderedProminent).probe("prominent")
            }
            .probe("buttons")
            Button("Disabled") {}.buttonStyle(.bordered).disabled(true).probe("disabledButton")
            Toggle("Enabled", isOn: .constant(true)).probe("switchOn")
            Toggle("Enabled", isOn: .constant(false)).probe("switchOff")
            TextField("Placeholder", text: .constant("")).probe("emptyField")
            TextField("Placeholder", text: .constant("Hello")).textFieldStyle(.roundedBorder).probe("roundedField")
            TextField("Placeholder", text: .constant("Hello")).textFieldStyle(.roundedBorder).disabled(true).probe("disabledField")
            Slider(value: .constant(0.5)).probe("slider")
            Stepper("Quantity: 3", value: .constant(3)).probe("stepper")
            Picker("Fruit", selection: .constant(1)) { Text("Apple").tag(1); Text("Banana").tag(2) }.probe("menuPicker")
            Picker("Size", selection: .constant(1)) { Text("Small").tag(1); Text("Medium").tag(2) }.pickerStyle(.segmented).probe("segmented")
        }
        .probe("stack")
    }.platform(.iOS).colorScheme(.dark)

    public static let darkList = Fixture("ios/dark/list", size: CGSize(width: 320, height: 400)) {
        List {
            Text("Apple").probe("row1")
            Text("Banana").probe("row2")
            Section("Fruit") {
                Toggle("Enabled", isOn: .constant(true)).probe("toggle")
                HStack { Text("Detail").probe("detailLabel"); Spacer(); Text("Value").foregroundStyle(.secondary).probe("detailValue") }.probe("detailRow")
            }
        }
        .probe("list")
    }.platform(.iOS).colorScheme(.dark)

    public static let darkListPlain = Fixture("ios/dark/list-plain", size: CGSize(width: 320, height: 240)) {
        List {
            Text("Apple").probe("row1")
            Text("Banana").probe("row2")
        }
        .listStyle(.plain)
        .probe("list")
    }.platform(.iOS).colorScheme(.dark)

    /// Where the slider's thumb sits for a value and a width: dark, so that the white thumb shows.
    public static let darkSliderThumb = Fixture("ios/dark/slider-thumb", size: CGSize(width: 320, height: 400)) {
        VStack(alignment: .leading, spacing: 8) {
            Slider(value: .constant(1)).frame(width: 280).probe("one")
            Slider(value: .constant(0.25)).frame(width: 280).probe("quarter")
            Slider(value: .constant(0.75)).frame(width: 280).probe("threeQuarters")
            Slider(value: .constant(0.1)).frame(width: 280).probe("tenth")
            Slider(value: .constant(0.5)).frame(width: 121).probe("narrowHalf")
            Slider(value: .constant(1)).frame(width: 121).probe("narrowOne")
            Slider(value: .constant(0)).frame(width: 121).probe("narrowZero")
            Slider(value: .constant(0.3)).frame(width: 247).probe("oddThird")
            Slider(value: .constant(30), in: 0...100, step: 10).frame(width: 280).probe("stepped")
        }
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .probe("stack")
    }.platform(.iOS).colorScheme(.dark)

    public static let darkForm = Fixture("ios/dark/form", size: CGSize(width: 320, height: 480)) {
        Form {
            Section("Account") {
                TextField("Name", text: .constant("Ada")).probe("name")
                Toggle("Notifications", isOn: .constant(true)).probe("toggle")
            }
            Section("Preferences") {
                Picker("Flavour", selection: .constant("Vanilla")) {
                    Text("Vanilla").tag("Vanilla"); Text("Chocolate").tag("Chocolate")
                }
                .probe("picker")
                Stepper("Quantity: 3", value: .constant(3)).probe("stepper")
                Slider(value: .constant(0.5)) { Text("Volume") }.probe("slider")
                Button("Save") {}.probe("button")
            }
        }
        .probe("form")
    }.platform(.iOS).colorScheme(.dark)

    /// The bar over a list in the dark style, then pushed: the dark back button.
    public static let darkNavigation = Fixture(
        "ios/dark/nav", size: CGSize(width: 320, height: 400),
        model: { IOSNavigationModel() },
        steps: [FixtureStep("push") { $0.path = [1] }]
    ) { model in
        NavigationStack(path: Binding(get: { model.path }, set: { model.path = $0 })) {
            List {
                NavigationLink("Detail", value: 1).probe("link")
                Text("Row").probe("row")
            }
            .navigationTitle("Settings")
            .navigationDestination(for: Int.self) { _ in
                VStack { Text("Pushed").probe("pushed") }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .navigationTitle("Detail")
                    #if canImport(SwiftUIWebCore) || os(iOS)
                    .navigationBarTitleDisplayMode(.inline)
                    #endif
                    .probe("detail")
            }
            .probe("list")
        }
        .probe("nav")
    }.platform(.iOS).colorScheme(.dark)

    /// The dark bar over scrolled content: a large title sliding away (`row1`), then the
    /// collapsed bar's material over plain rows (`row8`).
    public static let darkNavigationScroll = Fixture(
        "ios/dark/nav-scroll", size: CGSize(width: 320, height: 400),
        model: { IOSScrollModel() },
        steps: [
            FixtureStep("row1") { $0.target = 1 },
            FixtureStep("row8") { $0.target = 8 },
        ]
    ) { model in
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(0..<20, id: \.self) { index in
                            Text("Row").frame(maxWidth: .infinity, alignment: .leading).frame(height: 40).probe("row\(index)").id(index)
                        }
                    }
                    .probe("content")
                }
                .navigationTitle("Settings")
                .probe("scroll")
                .onChange(of: model.target) { _, target in
                    if let target { withAnimation { proxy.scrollTo(target, anchor: .top) } }
                }
            }
        }
        .probe("nav")
    }.platform(.iOS).colorScheme(.dark)

    public static let tint = Fixture("ios/color/tint", size: CGSize(width: 320, height: 420)) { PaintFixtures.tintSamples(radio: false) }.platform(.iOS)
    public static let darkTint = Fixture("ios/dark/tint", size: CGSize(width: 320, height: 420)) { PaintFixtures.tintSamples(radio: false) }
        .platform(.iOS).colorScheme(.dark)
    public static let accent = Fixture("ios/color/accent", size: CGSize(width: 320, height: 420)) { PaintFixtures.accentSamples(radio: false) }.platform(.iOS)
    public static let darkAccent = Fixture("ios/dark/accent", size: CGSize(width: 320, height: 420)) { PaintFixtures.accentSamples(radio: false) }
        .colorScheme(.dark).platform(.iOS)

    /// The form controls measured in light (ios/picker/form, ios/colorpicker/form,
    /// ios/gauge/basic) in the dark appearance: an inline picker's rows and checkmark, a
    /// navigation link picker (disabled here, with no stack), a colour well, a gauge and a progress bar.
    public static let darkFormControls = Fixture("ios/dark/form-controls", size: CGSize(width: 320, height: 620)) {
        Form {
            Picker("Flavour", selection: .constant("Mint")) {
                Text("Vanilla").probe("vanilla").tag("Vanilla")
                Text("Mint").probe("mint").tag("Mint")
            }
            .pickerStyle(.inline)
            Section {
                Picker("Linked", selection: .constant(2)) {
                    Text("One").tag(1)
                    Text("Two").tag(2)
                }
                #if canImport(SwiftUIWebCore) || os(iOS)   // iOS-only API: Apple's macOS SwiftUI lacks it
                .pickerStyle(.navigationLink)
                #endif
                .probe("link")
                ColorPicker("Row", selection: .constant(Color(red: 1, green: 0, blue: 1))).probe("well")
                Gauge(value: 0.6) { Text("Level") }.probe("gauge")
                Gauge(value: 0.4) { Text("Cap") }.gaugeStyle(.accessoryLinearCapacity).probe("capacity")
                ProgressView(value: 0.3).probe("progress")
            }
        }
    }.platform(.iOS).colorScheme(.dark)

    /// Progress views in the dark appearance (iOS 27.2): the bars and their tracks, the spinner's
    /// spokes at each control size and tinted, and the labels.
    public static let darkProgress = Fixture("ios/dark/progress", size: CGSize(width: 320, height: 300)) {
        VStack(alignment: .leading, spacing: 12) {
            ProgressView(value: 0.4).probe("bar")
            ProgressView(value: 0.4).tint(.red).probe("tinted")
            ProgressView(value: 0.4) { Text("Volume") } currentValueLabel: { Text("Volume") }.probe("valueLabel")
            HStack(spacing: 12) {
                ProgressView().probe("spinner")
                ProgressView().tint(.red).probe("spinnerTinted")
                ProgressView().controlSize(.small).probe("small")
                ProgressView().controlSize(.large).probe("large")
                ProgressView { Text("Volume") }.probe("spinnerLabelled")
            }
            .probe("row")
        }
        .probe("stack")
    }.platform(.iOS).colorScheme(.dark)

    public static let all: [Fixture] = [darkProgress, darkSliderThumb, darkFormControls, tint, darkTint, accent, darkAccent, systemColors, darkSystemColors, darkText, darkControls, darkList, darkListPlain, darkForm, darkNavigation, darkNavigationScroll]
}
