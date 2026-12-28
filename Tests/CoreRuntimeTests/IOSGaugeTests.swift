// iOS's gauges (ios/gauge/basic, ios/gauge/accessory; iOS 27.2).
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct IOSGaugeTests {
    private func runtime<V: View>(_ view: V, iOS: Bool = true) -> Runtime {
        var environment = EnvironmentValues()
        if iOS { environment.platformProfile = .iOS }
        let runtime = Runtime(environment: environment)
        runtime.textEngine = MonospaceTextEngine()
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 320, height: 600))
        return runtime
    }

    private func bars(_ r: Runtime) -> [String] {
        r.render(scale: 2).commands.map(\.description).filter { $0.hasPrefix("fillRRect(") }
    }

    /// The default bar is a 16 pt capsule: the accent (or the tint) over a (115, 115, 123)
    /// track at 31/255. macOS keeps its green on a square-cornered track.
    @Test func theBarIsACapsuleInTheAccent() throws {
        let gauge = Gauge(value: 0.5) { Text("A") }.frame(width: 200)
        let iOS = bars(runtime(gauge))
        #expect(iOS.count == 2)
        #expect(iOS[0].contains(", 200, 16) r=8 #73737B@\(31.0 / 255)"), "\(iOS)")
        #expect(iOS[1].contains(", 100, 16) r=8 #0088FF"), "\(iOS)")
        let tinted = bars(runtime(gauge.tint(.red)))
        #expect(tinted[1].hasSuffix("r=8 #FF383C"), "\(tinted)")
        let mac = bars(runtime(gauge, iOS: false))
        #expect(mac[0].contains(" r=1.5 ") && mac[1].contains(" r=1.5 ") && !mac[1].hasSuffix("#0088FF"), "\(mac)")
    }

    /// The bar's row stands the same distance from the label with bounds labels in it as
    /// without: the labels' own distances do not reach the row's neighbours.
    @Test func boundsLabelsDoNotMoveTheRow() throws {
        let r = runtime(VStack(spacing: 0) {
            Gauge(value: 0.5) { Text("A") } currentValueLabel: { Text("5") }._probe("plain")
            Gauge(value: 0.5) { Text("A") } currentValueLabel: { Text("5") } minimumValueLabel: { Text("0")._probe("min") } maximumValueLabel: { Text("9")._probe("max") }
                ._probe("bounds")
        })
        let plain = try #require(r.probeFrames["plain"]), bounds = try #require(r.probeFrames["bounds"]), minimum = try #require(r.probeFrames["min"])
        // The labels are taller than the bar by their line less 16, half of it on each side.
        #expect(bounds.height - plain.height == minimum.height - 16)
    }

    /// The accessory capacity style is the progress bar: a 4 pt capsule 4 under the label,
    /// a caption value 4 under it, in the accent on the progress track.
    @Test func theAccessoryCapacityBarIsTheProgressBar() throws {
        let r = runtime(Gauge(value: 0.5) { Text("Level")._probe("label") } currentValueLabel: { Text("40")._probe("value") }
            .gaugeStyle(.accessoryLinearCapacity).frame(width: 200)._probe("gauge"))
        let label = try #require(r.probeFrames["label"]), value = try #require(r.probeFrames["value"]), gauge = try #require(r.probeFrames["gauge"])
        #expect(value.minY - label.maxY == 12)
        #expect(label.minX == gauge.minX && value.minX == gauge.minX)
        let drawn = bars(r)
        #expect(drawn.count == 2)
        #expect(drawn[0].contains(", \(label.maxY + 4), 200, 4) r=2 #78787D@0.2"), "\(drawn)")
        #expect(drawn[1].contains(", 100, 4) r=2 #0088FF"), "\(drawn)")
    }

    /// The accessory track and its knob are the label colour itself.
    @Test func theAccessoryTrackIsTheLabelColour() {
        let drawn = bars(runtime(Gauge(value: 0.5) { Text("A") }.gaugeStyle(.accessoryLinear).frame(width: 200)))
        // The bar and the knob: the knob's surround is a hole in the bar, not a third shape.
        #expect(drawn.count == 2)
        #expect(drawn[0].hasSuffix(", 200, 8) r=4 #000000"), "\(drawn)")
        #expect(drawn[1].hasSuffix(", 8, 8) r=4 #000000"), "\(drawn)")
    }

    /// iOS 27.2 (ios/gauge/accessory): an open ring's value is 24 pt medium, 1.25 above its
    /// centre (a capacity ring's 0.25; re-read 2026-12-27 without font smoothing); its end labels are 11 pt medium, moved 18.8 under
    /// the ring's centre, the minimum starting 17.98 before it.
    @Test func aRingsLabelsSitWhereApplesDo() throws {
        let gauge = Gauge(value: 0.3) { Text("C") } currentValueLabel: { Text("30") } minimumValueLabel: { Text("0") } maximumValueLabel: { Text("100") }
            .gaugeStyle(.accessoryCircular)
        func drawn(_ r: Runtime) -> [String] {
            // Without the shapes, and without the clip that cuts the marker's surround out of the arc.
            var all = r.render(scale: 2).commands.map(\.description).filter { !$0.hasPrefix("strokePath") && !$0.hasPrefix("fillRRect") }
            if let clip = all.firstIndex(where: { $0.hasPrefix("clipPath") }), clip > 0, clip + 1 < all.count { all.removeSubrange(clip - 1...clip + 1) }
            return all
        }
        let r = runtime(gauge._probe("ring"))
        #expect(try #require(r.probeFrames["ring"]) == CGRect(x: 131, y: 271, width: 58, height: 58))
        let iOS = drawn(r)
        #expect(iOS.count == 9, "\(iOS)")
        #expect(iOS.prefix(2) == ["save", "concat(1, 0, 0, 1, 0, -1.25)"], "\(iOS)")
        #expect(iOS.dropFirst(2).first?.hasPrefix("drawText(\"30\" system 24 w500 at ") == true, "\(iOS)")
        #expect(iOS.dropFirst(4).prefix(2) == ["save", "concat(1, 0, 0, 1, 0, 18.8)"], "\(iOS)")
        #expect(iOS.dropFirst(6).first?.hasPrefix("drawText(\"0\" system 11 w500 at 142,") == true, "\(iOS)")
        let capacity = drawn(runtime(Gauge(value: 0.3) { Text("C") } currentValueLabel: { Text("30") }.gaugeStyle(.accessoryCircularCapacity)))
        #expect(capacity.prefix(2) == ["save", "concat(1, 0, 0, 1, 0, -0.25)"], "\(capacity)")
        #expect(capacity.dropFirst(2).first?.hasPrefix("drawText(\"30\" system 24 w500 at ") == true, "\(capacity)")
        // macOS lifts the value a point and puts the labels 26 / √2 under the centre.
        let mac = drawn(runtime(gauge, iOS: false))
        #expect(mac.contains("concat(1, 0, 0, 1, 0, -1)") && mac.contains("concat(1, 0, 0, 1, 0, 18.385)"), "\(mac)")
    }
}
#endif
