// Dark appearance fixtures: the same views as their light fixtures, rendered with
// `colorScheme == .dark` (the harness gives the window the dark appearance).
import SwiftUI
import FixtureKit

public enum DarkFixtures {
    public static let systemColors = Fixture("dark/system-colors", size: CGSize(width: 400, height: 240)) {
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
                Color("Accent").probe("namedAccent"); Color("Panel").probe("namedPanel")
                Rectangle().fill(.tertiary).probe("tertiary"); Rectangle().fill(.quaternary).probe("quaternary")
                Rectangle().probe("shapeDefault")
            }
        }
        .probe("stack")
    }.colorScheme(.dark)

    public static let text = Fixture("dark/text", size: CGSize(width: 320, height: 200)) {
        VStack(alignment: .leading, spacing: 12) {
            Text("Hello").probe("primary")
            Text("Hello").foregroundStyle(.secondary).probe("secondary")
            Text("Hello").foregroundStyle(.tertiary).probe("tertiary")
            Text("Hello").foregroundColor(.red).probe("red")
            Text("Hello").disabled(true).probe("disabled")
            Link("Hello", destination: URL(string: "https://example.com")!).probe("link")
            Divider().probe("divider")
            Text("Hello").font(.title).underline().probe("underlined")
        }
        .probe("stack")
    }.colorScheme(.dark)

    public static let controls = Fixture("dark/controls", size: CGSize(width: 320, height: 460)) {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Button("Plain") {}.buttonStyle(.plain).probe("plain")
                Button("Bordered") {}.buttonStyle(.bordered).probe("bordered")
                Button("Prominent") {}.buttonStyle(.borderedProminent).probe("prominent")
                Button("Hidden") {}.disabled(true).probe("disabledButton")
            }
            .probe("buttons")
            HStack(spacing: 12) {
                Toggle("Enabled", isOn: .constant(true)).probe("checkOn")
                Toggle("Enabled", isOn: .constant(false)).probe("checkOff")
            }
            .probe("checks")
            HStack(spacing: 12) {
                Toggle("Enabled", isOn: .constant(true)).toggleStyle(.switch).probe("switchOn")
                Toggle("Enabled", isOn: .constant(false)).toggleStyle(.switch).probe("switchOff")
            }
            .probe("switches")
            TextField("Placeholder", text: .constant("")).probe("emptyField")
            TextField("Placeholder", text: .constant("Hello")).probe("filledField")
            TextField("Placeholder", text: .constant("Hello")).disabled(true).probe("disabledField")
            Slider(value: .constant(0.5)).probe("slider")
            ProgressView(value: 0.4).probe("progress")
            Stepper("Volume", value: .constant(1)).probe("stepper")
            Picker("Fruit", selection: .constant(1)) { Text("Apple").tag(1); Text("Banana").tag(2) }.probe("menuPicker")
            Picker("Fruit", selection: .constant(1)) { Text("Apple").tag(1); Text("Banana").tag(2) }.pickerStyle(.segmented).probe("segmented")
            GroupBox("Settings") { Text("Inside").probe("inside") }.probe("groupBox")
        }
        .probe("stack")
    }.colorScheme(.dark)

    public static let list = Fixture("dark/list", size: CGSize(width: 320, height: 200)) {
        List {
            Text("Apple").probe("row1")
            Text("Banana").probe("row2")
            Toggle("Enabled", isOn: .constant(true)).probe("toggle")
        }
        .probe("list")
    }.colorScheme(.dark)

    /// `list/styles` in dark: the inset, plain, bordered and sidebar styles.
    public static let listStyles = Fixture("dark/list-styles", size: CGSize(width: 320, height: 320)) {
        ListFixtures.stylesBody()
    }.colorScheme(.dark)

    /// Dark appearance image variants (sw-images): `dual` has a dark file (dark grey with an
    /// orange mark), a set without one keeps its file, a template takes the dark primary, and
    /// the placeholder ink of a redacted catalog image is the dark one.
    public static let images = Fixture("dark/images", size: CGSize(width: 320, height: 120)) {
        HStack(spacing: 12) {
            Image("dual").probe("dual")
            Image("swatch").probe("swatch")
            Image("icon").probe("template")
            Image("swatch").redacted(reason: .placeholder).probe("placeholder")
        }
        .probe("row")
    }.colorScheme(.dark)

    /// sw-dark: the chrome the dark tables had not been checked against — gauges, the date
    /// pickers (field and graphical), the colour well, a grouped form's card.
    public static let chrome = Fixture("dark/chrome", size: CGSize(width: 360, height: 560)) {
        VStack(alignment: .leading, spacing: 12) {
            Gauge(value: 0.6) { Text("Level") } currentValueLabel: { Text("60%") }.probe("gauge")
            Gauge(value: 0.4) { Text("Battery") }.gaugeStyle(.accessoryCircular).probe("circular")
            DatePicker("When", selection: .constant(DatePickerFixtures.fixed)).environment(\.timeZone, DatePickerFixtures.utc).probe("dateTime")
            DatePicker("Date", selection: .constant(DatePickerFixtures.fixed), displayedComponents: .date).datePickerStyle(.graphical).environment(\.timeZone, DatePickerFixtures.utc).probe("graphical")
            ColorPicker("Accent", selection: .constant(.red)).probe("well")
            Form {
                Toggle("Enabled", isOn: .constant(true)).probe("formToggle")
                Text("Plain row").probe("formText")
            }
            .formStyle(.grouped)
            .frame(height: 120)
            .probe("form")
        }
        .probe("stack")
    }.colorScheme(.dark)

    /// Dividers in dark, across a column and in a row (`layout/divider`).
    public static let divider = Fixture("dark/divider", size: CGSize(width: 200, height: 120)) {
        VStack(spacing: 0) {
            Color.red.frame(width: 100, height: 20).probe("a")
            Divider().probe("hdivider")
            HStack(spacing: 0) {
                Color.blue.frame(width: 20, height: 60).probe("b")
                Divider().probe("vdivider")
                Color.green.frame(width: 20, height: 60).probe("c")
            }
            .probe("hstack")
        }
        .probe("vstack")
    }.colorScheme(.dark)

    /// Group boxes in dark: a titled box, a plain one and a nested pair (the boxes of
    /// `groupbox/basic`).
    public static let groupBox = Fixture("dark/groupbox", size: CGSize(width: 320, height: 260)) {
        VStack(spacing: 12) {
            GroupBox("Settings") { Text("Inside").probe("inside") }.probe("titled")
            GroupBox { Text("Plain content").probe("plainContent") }.probe("plain")
            GroupBox("Outer") {
                GroupBox("Inner") { Text("Nested").probe("nested") }.probe("inner")
            }
            .probe("outer")
        }
        .probe("stack")
    }.colorScheme(.dark)

    /// The grouped form's control rows in dark (the first section of `form/grouped-controls`
    /// and its prompt field).
    public static let formGrouped = Fixture("dark/form-grouped", size: CGSize(width: 360, height: 300)) {
        Form {
            Slider(value: .constant(0.5)) { Text("Volume") }.probe("slider")
            Button("Save") {}.probe("button")
            Toggle("Enabled", isOn: .constant(false)).probe("toggle")
            Picker("Fruit", selection: .constant(1)) { Text("Apple").tag(1); Text("Pear").tag(2) }.pickerStyle(.segmented).probe("segmented")
            TextField("Name", text: .constant(""), prompt: Text("Required")).probe("field")
        }
        .formStyle(.grouped)
        .probe("form")
    }.colorScheme(.dark)

    public static let tint = Fixture("dark/tint", size: CGSize(width: 320, height: 400)) { PaintFixtures.tintSamples(radio: true) }.colorScheme(.dark)
    public static let accent = Fixture("dark/accent", size: CGSize(width: 320, height: 380)) { PaintFixtures.accentSamples(radio: true) }.colorScheme(.dark)
    public static let accentKey = Fixture("dark/accent-key", size: CGSize(width: 320, height: 380)) { PaintFixtures.accentSamples(radio: true) }
        .colorScheme(.dark).capturesWindow()

    public static let all: [Fixture] = [tint, accent, accentKey, systemColors, text, controls, list, listStyles, images, chrome, divider, groupBox, formGrouped]
}
