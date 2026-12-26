// Paint fixtures: background/overlay layout, shapes, and a colour swatch grid whose pixels
// give the macOS system colour table (sampled by scripts/sample-colors.py).
import SwiftUI
import FixtureKit

public enum PaintFixtures {
    public static let backgroundOverlay = Fixture("paint/background-overlay", size: CGSize(width: 300, height: 200)) {
        VStack(spacing: 20) {
            Color.red.frame(width: 100, height: 60).probe("content")
                .background(Color.blue.frame(width: 20, height: 20).probe("bg"), alignment: .bottomTrailing)
                .overlay(alignment: .topLeading) { Color.green.frame(width: 10, height: 10).probe("ov") }
                .probe("modified")
            Text("Hello").probe("text")
                .padding(4)
                .background(Color.yellow.probe("textBg"))
                .probe("padded")
            Color.red.frame(width: 40, height: 20).probe("small")
                .background { Color.blue.frame(width: 80, height: 40).probe("bigBg") }
                .probe("smallOuter")
        }
    }

    public static let shapes = Fixture("paint/shapes", size: CGSize(width: 300, height: 200)) {
        HStack(spacing: 10) {
            Circle().probe("circle")
            Rectangle().fill(Color.red).frame(width: 40).probe("rect")
            RoundedRectangle(cornerRadius: 8).fill(Color.blue).frame(width: 40, height: 40).probe("rounded")
            Capsule().fill(Color.green).frame(width: 60, height: 30).probe("capsule")
            Ellipse().frame(width: 50, height: 30).probe("ellipse")
        }
        .frame(height: 100)
        .probe("row")
    }

    public static let clipping = Fixture("paint/clipping", size: CGSize(width: 200, height: 200)) {
        VStack(spacing: 10) {
            Color.red.frame(width: 100, height: 60).probe("clipped").clipShape(RoundedRectangle(cornerRadius: 12))
            Color.blue.frame(width: 100, height: 60).probe("corner").clipShape(RoundedRectangle(cornerRadius: 20))
            Color.green.frame(width: 100, height: 40).opacity(0.5).probe("faded")
        }
        .probe("stack")
    }

    public static let systemColors = Fixture("paint/system-colors", size: CGSize(width: 400, height: 240)) {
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
                Color(red: 0.2, green: 0.4, blue: 0.6).probe("rgb"); Color(white: 0.5).probe("white50")
                Color.red.opacity(0.5).probe("redHalf"); Color(red: 1, green: 0, blue: 0, opacity: 0.25).probe("redQuarter")
                Rectangle().probe("shapeDefault")
            }
        }
    }

    /// What paints the accent: the colour as a view, the tint style, and the controls that fill
    /// with it, beside `Color.blue`. `radio` adds macOS's radio group.
    @MainActor @ViewBuilder public static func accentSamples(radio: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 0) {
                Color.accentColor.probe("accentColor")
                Rectangle().fill(.tint).probe("tint")
                Rectangle().fill(Color.accentColor).probe("accentFill")
                Color.blue.probe("blue")
            }
            .frame(height: 40)
            Button("Prominent") {}.buttonStyle(.borderedProminent).probe("prominent")
            Toggle("Toggle", isOn: .constant(true)).probe("toggle")
            Toggle("Switch", isOn: .constant(true)).toggleStyle(.switch).probe("switch")
            Slider(value: .constant(0.5)).probe("slider")
            Picker("Pick", selection: .constant(1)) { Text("One").tag(1); Text("Two").tag(2) }.pickerStyle(.segmented).labelsHidden().probe("segmented")
            if radio {
                Picker("Radio", selection: .constant(1)) { Text("One").tag(1); Text("Two").tag(2) }.pickerStyle(.inline).labelsHidden().probe("radio")
            }
            ProgressView(value: 0.5).probe("progress")
        }
        .padding(16)
    }

    /// The controls under `tint(.red)`: which of them take a tint on each platform.
    @MainActor @ViewBuilder public static func tintSamples(radio: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 0) {
                Color.accentColor.probe("accentColor")
                Rectangle().fill(.tint).probe("tint")
            }
            .frame(height: 30)
            HStack(spacing: 8) {
                Button("Prominent") {}.buttonStyle(.borderedProminent).probe("prominent")
                Button("Bordered") {}.buttonStyle(.bordered).probe("bordered")
                Button("Plain") {}.probe("plain")
            }
            Toggle("Toggle", isOn: .constant(true)).probe("toggle")
            Toggle("Switch", isOn: .constant(true)).toggleStyle(.switch).probe("switch")
            Slider(value: .constant(0.5)).probe("slider")
            Picker("Pick", selection: .constant(1)) { Text("One").tag(1); Text("Two").tag(2) }.pickerStyle(.segmented).labelsHidden().probe("segmented")
            if radio {
                Picker("Radio", selection: .constant(1)) { Text("One").tag(1); Text("Two").tag(2) }.pickerStyle(.inline).labelsHidden().probe("radio")
            }
            Picker("Fruit", selection: .constant(1)) { Text("Apple").tag(1); Text("Banana").tag(2) }.labelsHidden().probe("menu")
            ProgressView(value: 0.5).probe("progress")
        }
        .padding(16)
        .tint(.red)
    }

    /// Disabled and destructive buttons under a tint, and one tinted itself inside it.
    @MainActor @ViewBuilder public static func tintStateSamples(tintSpacing: CGFloat = 8) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Button("Prominent") {}.buttonStyle(.borderedProminent).probe("prominentDisabled")
                Button("Bordered") {}.buttonStyle(.bordered).probe("borderedDisabled")
                Button("Plain") {}.probe("plainDisabled")
            }
            .disabled(true)
            // Destructive under a green tint, so the role's red and the tint tell apart.
            HStack(spacing: 8) {
                Button("Prominent", role: .destructive) {}.buttonStyle(.borderedProminent).probe("prominentDestructive")
                Button("Bordered", role: .destructive) {}.buttonStyle(.bordered).probe("borderedDestructive")
                Button("Plain", role: .destructive) {}.probe("plainDestructive")
            }
            .tint(.green)
            HStack(spacing: 8) {
                Button("Prominent", role: .destructive) {}.buttonStyle(.borderedProminent).probe("prominentDestructiveDisabled")
                Button("Bordered", role: .destructive) {}.buttonStyle(.bordered).probe("borderedDestructiveDisabled")
                Button("Plain", role: .destructive) {}.probe("plainDestructiveDisabled")
            }
            .tint(.green)
            .disabled(true)
            // The bordered fill for other tints (closer together on iOS, where five do not fit).
            HStack(spacing: tintSpacing) {
                Button("One") {}.tint(.blue).probe("blue")
                Button("One") {}.tint(.orange).probe("orange")
                Button("One") {}.tint(.yellow).probe("yellow")
                Button("One") {}.tint(.purple).probe("purple")
                Button("One") {}.tint(.gray).probe("gray")
            }
            .buttonStyle(.bordered)
            HStack(spacing: 8) {
                Button("Prominent") {}.buttonStyle(.borderedProminent).probe("prominentOwn")
                Button("Bordered") {}.buttonStyle(.bordered).probe("borderedOwn")
                Button("Plain") {}.probe("plainOwn")
            }
            .tint(.green)
            Toggle("Toggle", isOn: .constant(true)).disabled(true).probe("toggleDisabled")
            Slider(value: .constant(0.5)).disabled(true).probe("sliderDisabled")
        }
        .padding(16)
        .tint(.red)
    }

    public static let tintStates = Fixture("paint/tint-states", size: CGSize(width: 320, height: 300)) { tintStateSamples() }
    public static let darkTintStates = Fixture("dark/tint-states", size: CGSize(width: 320, height: 300)) { tintStateSamples() }.colorScheme(.dark)
    public static let iOSTintStates = Fixture("ios/color/tint-states", size: CGSize(width: 320, height: 390)) { tintStateSamples(tintSpacing: 2) }.platform(.iOS)
    public static let iOSDarkTintStates = Fixture("ios/dark/tint-states", size: CGSize(width: 320, height: 390)) { tintStateSamples(tintSpacing: 2) }
        .platform(.iOS).colorScheme(.dark)

    public static let tint = Fixture("paint/tint", size: CGSize(width: 320, height: 400)) { tintSamples(radio: true) }

    public static let accent = Fixture("paint/accent", size: CGSize(width: 320, height: 380)) { accentSamples(radio: true) }
    /// The same in a window that is on screen and key (`capturesWindow`).
    public static let accentKey = Fixture("paint/accent-key", size: CGSize(width: 320, height: 380)) { accentSamples(radio: true) }.capturesWindow()

    public static let all: [Fixture] = [backgroundOverlay, shapes, clipping, systemColors, accent, accentKey, tint, tintStates, darkTintStates, iOSTintStates, iOSDarkTintStates]
}
