// The host's window focus and accessibility settings reach the environment: appearsActive
// follows the window's focus, accessibilityReduceTransparency `prefers-reduced-transparency`
// and accessibilityInvertColors `inverted-colors`.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct HostSettingsTests {
    struct Readout: View {
        @Environment(\.appearsActive) private var appearsActive
        @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
        @Environment(\.accessibilityInvertColors) private var invertColors
        var body: some View {
            Text("\(appearsActive ? "active" : "inactive") \(reduceTransparency ? "solid" : "glass") \(invertColors ? "inverted" : "plain")")
        }
    }

    private func readout(_ r: Runtime) -> String? {
        r.layout(in: CGSize(width: 300, height: 100))
        return r.semanticsTree().first { $0.role == .text }?.label
    }

    @Test func theWindowsFocusAndSettingsReachTheEnvironment() {
        let r = Runtime()
        r.textEngine = MetricsTextEngine()
        r.mount(Readout())
        #expect(readout(r) == "active glass plain")
        r.hostIsFocused = false
        #expect(readout(r) == "inactive glass plain")
        #expect(r.scenePhase == .inactive)
        r.hostIsFocused = true
        r.hostReducesTransparency = true
        r.hostInvertsColors = true
        #expect(readout(r) == "active solid inverted")
    }
}
#endif
