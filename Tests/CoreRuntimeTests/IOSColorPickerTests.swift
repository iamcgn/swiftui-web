// iOS's colour well (ios/colorpicker/basic, iOS 27.2): a disc inside a rainbow ring.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct IOSColorPickerTests {
    private func mount<V: View>(_ view: V) -> Runtime {
        var environment = EnvironmentValues()
        environment.platformProfile = .iOS
        let runtime = Runtime(environment: environment)
        runtime.textEngine = MonospaceTextEngine()
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 320, height: 200))
        return runtime
    }

    /// The picker is as wide as it is offered with the 28 pt well at its trailing edge; with
    /// its label hidden it is the well alone.
    @Test func theWellTrailsItsLabel() throws {
        let runtime = mount(VStack(alignment: .leading) {
            ColorPicker("Tint", selection: .constant(.red))._probe("labelled")
            ColorPicker("Tint", selection: .constant(.red)).labelsHidden()._probe("hidden")
        }.padding(16))
        let labelled = try #require(runtime.probeFrames["labelled"]), hidden = try #require(runtime.probeFrames["hidden"])
        #expect(labelled.width == 288 && labelled.height == 28)
        #expect(hidden.size == CGSize(width: 28, height: 28))
    }

    /// The disc is the colour itself (radius 9, inside the 3 pt ring and a 2 pt gap), also at
    /// half opacity, and a disabled picker is drawn like an enabled one.
    @Test func theDiscIsTheColourAndDisablingDoesNotDim() {
        func fills(_ disabled: Bool) -> [String] {
            mount(ColorPicker("Tint", selection: .constant(Color(red: 0, green: 1, blue: 0, opacity: 0.5))).labelsHidden().disabled(disabled))
                .render(scale: 2).commands.map(\.description).filter { $0.hasPrefix("fillPath") }
        }
        let enabled = fills(false)
        #expect(enabled.count == 73, "72 ring sectors and the disc: \(enabled.count)")
        #expect(enabled.last?.hasSuffix("#00FF00@0.5") == true, "\(enabled.last ?? "")")
        #expect(enabled.dropLast().allSatisfy { !$0.contains("@") }, "the ring is opaque")
        #expect(fills(true) == enabled)
    }
}
#endif
