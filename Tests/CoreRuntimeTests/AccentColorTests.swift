// What paints the accent on each platform (paint/accent, dark/accent, ios/color/accent,
// ios/dark/accent; macOS 27.0.1 and iOS 27.2).
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct AccentColorTests {
    private func fills<V: View>(_ view: V, iOS: Bool = false, dark: Bool = false) -> [String] {
        var environment = EnvironmentValues()
        if iOS { environment.platformProfile = .iOS }
        if dark { environment.colorScheme = .dark }
        let runtime = Runtime(environment: environment)
        runtime.textEngine = MonospaceTextEngine()
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 320, height: 600))
        return runtime.render(scale: 2).commands.map(\.description).filter { $0.hasPrefix("fill") }
    }

    private func colour(_ fill: String?) -> String { String((fill ?? "").split(separator: " ").last ?? "") }

    /// The accent colour, as a view and as the tint style: (0, 122, 255) on macOS in both
    /// appearances, not the blue; iOS's blue, (0, 136, 255) and (0, 145, 255) in dark.
    @Test func theAccentColourAndTheTintStyleAgree() {
        for (iOS, dark, accent, blue) in [(false, false, "#007AFF", "#0088FF"), (false, true, "#007AFF", "#0091FF"),
                                          (true, false, "#0088FF", "#0088FF"), (true, true, "#0091FF", "#0091FF")] {
            let drawn = fills(VStack(spacing: 0) {
                Color.accentColor
                Rectangle().fill(.tint)
                Color.blue
            }, iOS: iOS, dark: dark).map(colour)
            #expect(drawn == [accent, accent, blue], "iOS \(iOS) dark \(dark): \(drawn)")
        }
    }

    /// macOS's controls: a checkbox, a radio button and a slider's fill are (0, 120, 249),
    /// (6, 126, 255) in dark; a prominent button is (0, 123, 255) in both.
    @Test func macOSControlsPaintTheirOwnAccent() {
        let controls = VStack {
            Toggle("A", isOn: .constant(true))
            Slider(value: .constant(0.5))
            Picker("P", selection: .constant(1)) { Text("One").tag(1); Text("Two").tag(2) }.pickerStyle(.inline)
            Button("B") {}.buttonStyle(.borderedProminent)
        }
        let light = Set(fills(controls).map(colour)), dark = Set(fills(controls, dark: true).map(colour))
        #expect(light.contains("#0078F9") && light.contains("#007BFF") && !light.contains("#007AFF") && !light.contains("#0088FF"), "\(light)")
        #expect(dark.contains("#067EFF") && dark.contains("#007BFF") && !dark.contains("#0078F9"), "\(dark)")
    }

    /// A tint, or an accent of the app's own, is painted as it is.
    @Test func aTintOrTheAppsAccentReplacesIt() {
        let red = Color(red: 1, green: 0, blue: 0), green = Color(red: 0, green: 1, blue: 0)
        let tinted = Set(fills(VStack { Toggle("A", isOn: .constant(true)); Slider(value: .constant(0.5)); Rectangle().fill(.tint) }.tint(red)).map(colour))
        #expect(tinted.contains("#FF0000") && !tinted.contains("#0078F9") && !tinted.contains("#007AFF"), "\(tinted)")
        let accented = Set(fills(VStack { Toggle("A", isOn: .constant(true)); Button("B") {}.buttonStyle(.borderedProminent); Color.accentColor }
            .accentColor(green)).map(colour))
        #expect(accented.contains("#00FF00") && !accented.contains("#0078F9") && !accented.contains("#007BFF"), "\(accented)")
    }

    /// iOS has one blue: a prominent button and a slider paint the accent colour.
    @Test func iOSControlsPaintTheAccentColour() {
        let controls = VStack { Button("B") {}.buttonStyle(.borderedProminent); Slider(value: .constant(0.5)) }
        let light = Set(fills(controls, iOS: true).map(colour)), dark = Set(fills(controls, iOS: true, dark: true).map(colour))
        #expect(light.contains("#0088FF") && !light.contains("#0078F9") && !light.contains("#007BFF"), "\(light)")
        #expect(dark.contains("#0091FF") && !dark.contains("#067EFF"), "\(dark)")
    }
}
#endif
