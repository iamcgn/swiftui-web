// An iOS list row's height is rounded up to a whole pixel and its content centred in it
// (ios/dark/form-controls, iOS 27.2: a gauge row of 85.31 pt is 85.5 at 2x), and the dark
// appearance's progress track is the darker system fill.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct IOSListRowPixelTests {
    private func frames<V: View>(_ view: V, iOS: Bool = true, scale: CGFloat = 2) -> [String: CGRect] {
        var environment = EnvironmentValues()
        if iOS { environment.platformProfile = .iOS }
        environment.displayScale = scale
        let runtime = Runtime(environment: environment)
        runtime.textEngine = MonospaceTextEngine()
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 320, height: 400))
        runtime.layout(in: CGSize(width: 320, height: 400))
        return runtime.probeFrames
    }

    private func rows(_ height: CGFloat) -> some View {
        List {
            Color.clear.frame(height: height)._probe("a")
            Color.clear.frame(height: 10)._probe("b")
        }
        .listStyle(.plain)
    }

    /// The step from one row's content to the next is the row's height: content + insets,
    /// rounded up to a pixel.
    private func step(_ height: CGFloat, iOS: Bool = true, scale: CGFloat = 2) throws -> CGFloat {
        let f = frames(rows(height), iOS: iOS, scale: scale)
        let a = try #require(f["a"]), b = try #require(f["b"])
        return b.midY - a.midY
    }

    @Test func aRowsHeightIsRoundedUpToAPixel() throws {
        // Two rows that differ by 0.2 pt of content land on the same half point at 2x…
        let whole = try step(60), fraction = try step(60.2), next = try step(60.5)
        #expect(abs(fraction - whole - 0.25) < 0.01, "\(whole) \(fraction)")   // 0.5 more height, centred
        #expect(abs(next - fraction) < 0.01, "\(fraction) \(next)")
        // …and on a third of a point at 3x.
        let third = try step(60.2, scale: 3)
        #expect(abs(third - whole - 1.0 / 6) < 0.01, "\(whole) \(third)")
    }

    @Test func aWholePixelHeightIsKept() throws {
        #expect(abs(try step(61) - (try step(60)) - 0.5) < 0.01)
    }

    /// macOS 27.0.1 rounds the same way (list/separator-leading: a 16.2 pt row is 24.5).
    @Test func macOSRowsAreRoundedToo() throws {
        let whole = try step(60, iOS: false), fraction = try step(60.2, iOS: false)
        #expect(abs(fraction - whole - 0.25) < 0.01, "\(whole) \(fraction)")
    }

    /// The bar's track (and the accessory capacity gauge's, which is the same bar): the system
    /// fill, (120, 120, 125) at 51/255 in light and (120, 120, 128) at 92/255 in dark.
    @Test func theDarkProgressTrackIsTheDarkerFill() {
        func tracks<V: View>(_ view: V, dark: Bool) -> [String] {
            var environment = EnvironmentValues()
            environment.platformProfile = .iOS
            if dark { environment.colorScheme = .dark }
            let runtime = Runtime(environment: environment)
            runtime.textEngine = MonospaceTextEngine()
            runtime.mount(view.frame(width: 200))
            runtime.layout(in: CGSize(width: 320, height: 200))
            return runtime.render(scale: 2).commands.map(\.description).filter { $0.hasPrefix("fillRRect(") }
        }
        let bar = ProgressView(value: 0.3), gauge = Gauge(value: 0.4) { Text("A") }.gaugeStyle(.accessoryLinearCapacity)
        #expect(tracks(bar, dark: false).first?.hasSuffix("#78787D@\(51.0 / 255)") == true, "\(tracks(bar, dark: false))")
        #expect(tracks(bar, dark: true).first?.hasSuffix("#787880@\(92.0 / 255)") == true, "\(tracks(bar, dark: true))")
        #expect(tracks(gauge, dark: true).first?.hasSuffix("#787880@\(92.0 / 255)") == true, "\(tracks(gauge, dark: true))")
    }
}
#endif
