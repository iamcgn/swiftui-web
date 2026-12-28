// More of the iOS profile (Docs/elements/iOS.md): the bold trait per text style, progress
// views, and controls spacing like plain views. Frames against goldens are in GoldenFrameTests.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct IOSControlsTests {
    private static let body = ResolvedFont(family: "system", size: 17, weight: .regular, italic: false, textStyle: .body, profile: "iOS")

    private func commands<V: View>(_ view: V) -> [String] {
        var environment = EnvironmentValues()
        environment.platformProfile = .iOS
        let runtime = Runtime(environment: environment)
        runtime.textEngine = RecordedTextEngine(entries: [
            RecordedTextEngine.key(font: Self.body, width: nil, string: "Hi"): .init(width: 16, height: 24.5, firstBaseline: 18, lastBaseline: 18),
        ])
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 320, height: 300))
        return runtime.render(scale: 2).commands.map(\.description)
    }

    @Test func boldTraitWeightsPerStyle() {
        let profile = PlatformProfile.iOS
        #expect(profile.boldTraitWeight(for: .largeTitle) == .bold && profile.boldTraitWeight(for: .title) == .bold && profile.boldTraitWeight(for: .title2) == .bold)
        for style in [Font.TextStyle.title3, .headline, .subheadline, .body, .callout, .footnote, .caption, .caption2] {
            #expect(profile.boldTraitWeight(for: style) == .semibold, "\(style)")
        }
        #expect(PlatformProfile.macOS.boldTraitWeight(for: .headline) == .heavy)
    }

    @Test func progressViewsTakeTheIOSLook() {
        // A 4 pt accent pill on the grey track; no segment while indeterminate.
        let bar = commands(ProgressView(value: 0.5))
        #expect(bar.contains { $0.hasPrefix("fillRRect(0, 148, 320, 4) r=2 #78787D@0.2") })
        #expect(bar.contains { $0.hasPrefix("fillRRect(0, 148, 160, 4) r=2 #0088FF") })
        let indeterminate = commands(ProgressView().progressViewStyle(.linear))
        #expect(indeterminate.filter { $0.hasPrefix("fillRRect") }.count == 1)
        // The circular style is the 20 pt spinner even with a value.
        let ring = commands(ProgressView(value: 0.5).progressViewStyle(.circular)._probe("ring"))
        #expect(ring.filter { $0.hasPrefix("strokePath") }.count == 8)
        #expect(!ring.contains { $0.hasPrefix("strokePath(") && $0.contains("w=5") })
    }

    @Test func aMenuButtonIsItsLabelInTheAccentColour() {
        let menu = commands(Menu("Hi") { Button("Hi") {} }._probe("menu"))
        #expect(menu.filter { $0.hasPrefix("fillRRect") || $0.hasPrefix("strokePath") }.isEmpty)
        #expect(menu.contains { $0.hasPrefix("drawText(\"Hi\" system 17 w400") && $0.contains("#0088FF") }, "\(menu)")
        let disabled = commands(Menu("Hi") { Button("Hi") {} }.disabled(true))
        #expect(disabled.contains { $0.hasPrefix("drawText(\"Hi\"") && $0.contains("#3C3C43@0.298") }, "\(disabled)")
    }

    /// iOS 27.2 (ios/color/tint-states, ios/controls/disabled-more): disabled labels are
    /// tertiaryLabel; over a bordered or prominent fill they are at 0.75 of it.
    @Test func disabledButtonLabelsAreTertiaryLabel() {
        let plain = commands(Button("Hi") {}.buttonStyle(.borderless).disabled(true))
        #expect(plain.contains { $0.hasPrefix("drawText(\"Hi\"") && $0.contains("#3C3C43@0.298") }, "\(plain)")
        for bordered in [commands(Button("Hi") {}.buttonStyle(.bordered).disabled(true)),
                         commands(Button("Hi") {}.buttonStyle(.borderedProminent).disabled(true))] {
            #expect(bordered.contains { $0.hasPrefix("drawText(\"Hi\"") && $0.contains("#3C3C43@0.22") }, "\(bordered)")
        }
    }

    @Test func controlsSpaceLikePlainViewsUnderText() {
        var environment = EnvironmentValues()
        environment.platformProfile = .iOS
        let runtime = Runtime(environment: environment)
        runtime.textEngine = RecordedTextEngine(entries: [
            RecordedTextEngine.key(font: Self.body, width: nil, string: "Hi"): .init(width: 16, height: 24.5, firstBaseline: 18, lastBaseline: 18),
        ], fonts: [Self.body.key: .init(lineHeight: 24.5, spacingBelow: 14.54345703125, spacingAbove: 8.041515904562814, textToText: 2)])
        runtime.mount(VStack { Text("Hi")._probe("text"); Toggle("Hi", isOn: .constant(true))._probe("toggle"); Text("Hi")._probe("below") })
        runtime.layout(in: CGSize(width: 320, height: 300))
        let text = runtime.probeFrames["text"]!, toggle = runtime.probeFrames["toggle"]!, below = runtime.probeFrames["below"]!
        // ios/layout/controls: 14.54 (the body text's distance below) down to the toggle row,
        // 8.04 (its distance above) from the row to the next text.
        #expect(abs((toggle.minY - text.maxY) - 14.54345703125) < 1e-6)
        #expect(abs((below.minY - toggle.maxY) - 8.041515904562814) < 1e-6)
    }

    /// ios/dark/slider-thumb, ios/dark/form (iOS 27.2): the 37 × 24 thumb on whole points, 4
    /// under the frame's top; a switch centred on its row's line before the pixel grid.
    @Test func sliderThumbAndRowSwitchPositions() {
        let quarter = commands(Slider(value: .constant(0.25)).frame(width: 280).frame(width: 320, height: 31, alignment: .topLeading))
        #expect(quarter.contains { $0.hasPrefix("fillRRect(61, 138.5, 37, 24) r=12 #FFFFFF") })
        let full = commands(Slider(value: .constant(1)).frame(width: 280).frame(width: 320, height: 31, alignment: .topLeading))
        #expect(full.contains { $0.hasPrefix("fillRRect(243, 138.5, 37, 24) r=12 #FFFFFF") })
        let form = commands(Form { Section("Account") {
            TextField("Name", text: .constant("Ada"))
            Toggle("Notifications", isOn: .constant(true))
        } })
        let track = form.first { $0.contains(" 63, 28) r=14") }
        #expect(track != nil)
        // The capsule's top is on a half point (a whole pixel at 2x), never a quarter.
        if let y = track.flatMap({ Double($0.split(separator: ",")[1].trimmingCharacters(in: .whitespaces)) }) { #expect((y * 2).rounded() == y * 2) }
    }

    /// ios/progress/forms (iOS 27.2): mini and small spinners are 14 pt, large and extra large
    /// 37 pt with 5 pt spokes; a tint colours the spokes; the value label is the caption style.
    @Test func spinnerSizesTintAndTheValueLabel() {
        func spokes<V: View>(_ view: V) -> [String] { commands(view.frame(width: 320, height: 300, alignment: .topLeading)).filter { $0.hasPrefix("strokePath") } }
        let profile = PlatformProfile.iOS.metrics
        #expect(profile.progressRingDiameter(.mini) == 14 && profile.progressRingDiameter(.small) == 14 && profile.progressRingDiameter(.regular) == 20)
        #expect(profile.progressRingDiameter(.large) == 37 && profile.progressRingDiameter(.extraLarge) == 37)
        let large = spokes(ProgressView().controlSize(.large))
        #expect(large.count == 8 && large.allSatisfy { $0.contains("w=5 ") }, "\(large)")
        let small = spokes(ProgressView().controlSize(.small))
        #expect(small.count == 8 && small.allSatisfy { $0.contains("w=2 ") }, "\(small)")
        let plain = spokes(ProgressView())
        #expect(plain.allSatisfy { $0.contains("#3C3C42") }, "\(plain)")
        let tinted = spokes(ProgressView().tint(.red))
        #expect(tinted.count == 8 && tinted.allSatisfy { !$0.contains("#3C3C42") } && tinted.contains { $0.contains("@0.8496") }, "\(tinted)")
    }

    /// ios/progress/basic (iOS 27.2): the spinner stays inside its 20 pt frame.
    @Test func spinnerFitsItsFrame() {
        let spokes = commands(ProgressView().frame(width: 320, height: 300, alignment: .topLeading)).filter { $0.hasPrefix("strokePath") }
        #expect(spokes.count == 8)
        #expect(spokes.contains { $0.contains("0.5098") } && spokes.filter { $0.contains("0.1647") }.count == 4)
    }
}
#endif
