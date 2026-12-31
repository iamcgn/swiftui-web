// macOS's control sizes for segments, radio buttons, text fields and colour wells (macOS 27.0.1:
// picker/choice-sizes, textfield/sizes, colorpicker/sizes). Their frames are in GoldenFrameTests;
// these hold what a picture's limit can't: the shapes painted, and presses on the sized rows.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct MacControlSizesTests {
    private final class Box { var value: Int; init(_ value: Int) { self.value = value } }

    private func mounted<V: View>(_ view: V) -> Runtime {
        let runtime = Runtime(environment: EnvironmentValues())
        runtime.textEngine = MonospaceTextEngine()
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 200, height: 100))
        return runtime
    }
    private func commands(_ runtime: Runtime) -> [String] { runtime.render(scale: 2).commands.map(\.description) }

    @Test func aLargeSegmentedControlIsACapsule() {
        for (size, radius) in [(ControlSize.mini, "4.0"), (.small, "5.0"), (.regular, "6.0"), (.large, "14.0"), (.extraLarge, "18.0")] {
            let picker = Picker("", selection: .constant(1)) { Text("A").tag(1); Text("B").tag(2) }
            let painted = commands(mounted(picker.pickerStyle(.segmented).labelsHidden().controlSize(size)))
            let track = painted.first { $0.hasPrefix("fillRRect") } ?? ""
            #expect(track.contains(radius) || track.contains(radius.replacing(".0", with: "")), "\(size): \(track)")
        }
    }

    @Test func theSecondRowOfASizedRadioGroupIsPressedWhereItIsDrawn() {
        for (size, second) in [(ControlSize.mini, CGFloat(24)), (.small, 27), (.regular, 33)] {
            let box = Box(1)
            let runtime = mounted(Picker("", selection: Binding(get: { box.value }, set: { box.value = $0 })) {
                Text("A").tag(1); Text("B").tag(2)
            }.pickerStyle(.radioGroup).labelsHidden().fixedSize().controlSize(size)._probe("picker"))
            guard let frame = runtime.probeFrames["picker"] else { Issue.record("no frame"); return }
            let point = CGPoint(x: frame.minX + 5, y: frame.minY + second)
            runtime.pointerDown(at: point); runtime.pointerUp(at: point)
            #expect(box.value == 2, "\(size)")
        }
    }

    @Test func aFontSetOnASmallFieldKeepsItsOwnLine() {
        func height(_ font: Font?) -> CGFloat? {
            mounted(TextField("", text: .constant("A")).textFieldStyle(.plain).font(font).controlSize(.small).frame(width: 90)._probe("field")).probeFrames["field"]?.height
        }
        #expect(height(nil) == CGFloat(13))
        #expect((height(.system(size: 20)) ?? 0) > 20)
    }

    @Test func theSizesAreMacOSOnly() {
        func well(_ size: ControlSize) -> CGSize? {
            var environment = EnvironmentValues()
            environment.platformProfile = .iOS
            let runtime = Runtime(environment: environment)
            runtime.textEngine = MonospaceTextEngine()
            runtime.mount(ColorPicker("", selection: .constant(.red)).labelsHidden().controlSize(size)._probe("well"))
            runtime.layout(in: CGSize(width: 200, height: 100))
            return runtime.probeFrames["well"]?.size
        }
        #expect(well(.mini) == well(.regular))
    }
}
#endif
