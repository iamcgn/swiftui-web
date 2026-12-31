// macOS's control sizes for segments, radio buttons, text fields and colour wells (macOS 27.0.1:
// picker/choice-sizes, textfield/sizes, colorpicker/sizes, datepicker/sizes). Their frames are in GoldenFrameTests;
// these hold what a picture's limit can't: the shapes painted, and presses on the sized rows.
import Observation
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Observable private final class SizeModel { var size = ControlSize.regular }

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

    private func dateField(_ size: ControlSize, _ components: DatePickerComponents = [.date, .hourAndMinute]) -> [String] {
        commands(mounted(DatePicker("", selection: .constant(Date(timeIntervalSinceReferenceDate: 763744140)), displayedComponents: components)
            .labelsHidden().controlSize(size).environment(\.timeZone, TimeZone(secondsFromGMT: 0)!)))
    }

    /// The edge is black at 20/255; it was 12/255, too near for a picture's threshold to tell.
    @Test func aDateFieldsBorderIsAsDarkAsApples() {
        for size in [ControlSize.mini, .small, .regular, .large, .extraLarge] {
            let edge = dateField(size).first { $0.hasPrefix("fillRRect") } ?? ""
            #expect(edge.contains("#000000@0.0784"), "\(size): \(edge)")
        }
    }

    /// The system font raises a colon between digits; the slash beside them stays on the baseline.
    @Test func aDateFieldsColonIsRaised() {
        func y(_ text: String, _ painted: [String]) -> Double? {
            // drawText("3" system 13 w400 at 30.6,53 #000000@0.85)
            guard let line = painted.first(where: { $0.hasPrefix("drawText(\"\(text)\"") }), let at = line.range(of: " at ") else { return nil }
            return line[at.upperBound...].split(separator: " ").first?.split(separator: ",").last.flatMap { Double($0) }
        }
        let painted = dateField(.regular)
        guard let colon = y(":", painted), let slash = y("/", painted) else { Issue.record("\(painted)"); return }
        #expect(abs(slash - colon - 1.365) < 0.01)
    }

    /// The up arrow of an extra large field's 30 × 36 stepper steps the date where it is drawn.
    @Test func anExtraLargeDateFieldsStepperIsPressedWhereItIsDrawn() {
        final class Day { var date = Date(timeIntervalSinceReferenceDate: 763744140) }
        let day = Day(), start = day.date
        let runtime = mounted(DatePicker("", selection: Binding(get: { day.date }, set: { day.date = $0 }), displayedComponents: .date)
            .labelsHidden().controlSize(.extraLarge).environment(\.timeZone, TimeZone(secondsFromGMT: 0)!)._probe("field"))
        guard let frame = runtime.probeFrames["field"] else { Issue.record("no frame"); return }
        #expect(frame.size == CGSize(width: 105, height: 32))
        let point = CGPoint(x: frame.maxX - 8, y: frame.minY + 5)
        runtime.pointerDown(at: point); runtime.pointerUp(at: point)
        #expect(day.date > start)
    }

    /// toggle/text-sizes: text without a font follows the size, also when it changes later; a font
    /// that is set, `.body` included, does not.
    @Test func textWithoutAFontFollowsTheControlSize() {
        struct Sized: View {
            let model: SizeModel
            var body: some View {
                VStack { Text("A"); Text("B").font(.body); Text("C").font(.system(size: 13)) }.controlSize(model.size)
            }
        }
        let model = SizeModel()
        let runtime = mounted(Sized(model: model))
        func size(_ text: String) -> String? {
            let line = commands(runtime).first { $0.hasPrefix("drawText(\"\(text)\"") }
            return line?.split(separator: " ").dropFirst(2).first.map(String.init)
        }
        for (control, expected) in [(ControlSize.regular, "13"), (.mini, "9"), (.small, "11"), (.large, "13"), (.extraLarge, "13")] {
            model.size = control
            runtime.layout(in: CGSize(width: 200, height: 100))
            #expect([size("A"), size("B"), size("C")] == [expected, "13", "13"], "\(control)")
        }
    }

    /// From the regular size up every label keeps the 13 pt it has without a control size.
    @Test func labelsFromTheRegularSizeUpKeepTheirText() {
        func sizes(_ size: ControlSize?) -> [String] {
            let controls = VStack {
                Text("A"); Label("B", systemImage: "globe"); Button("C") {}; Toggle("D", isOn: .constant(true))
                Stepper("E", value: .constant(1)); LabeledContent("F") { Text("G") }; ProgressView("H", value: 0.5)
            }
            let runtime = Runtime(environment: EnvironmentValues())
            runtime.textEngine = MonospaceTextEngine()
            if let size { runtime.mount(controls.controlSize(size)) } else { runtime.mount(controls) }
            runtime.layout(in: CGSize(width: 300, height: 400))
            return commands(runtime).filter { $0.hasPrefix("drawText") }.map { $0.split(separator: " ").dropFirst(2).first.map(String.init) ?? "" }
        }
        let plain = sizes(nil)
        #expect(plain.count == 8 && Set(plain) == ["13"], "\(plain)")
        for size in [ControlSize.regular, .large, .extraLarge] { #expect(sizes(size) == plain, "\(size)") }
    }

    /// ios/toggle/text-sizes: an iPhone's text is the body size at every control size.
    @Test func anIPhonesTextIgnoresTheControlSize() {
        for size in [ControlSize.mini, .small, .regular, .large, .extraLarge] {
            var environment = EnvironmentValues()
            environment.platformProfile = .iOS
            let runtime = Runtime(environment: environment)
            runtime.textEngine = MonospaceTextEngine()
            runtime.mount(VStack { Text("A"); Label("B", systemImage: "globe") }.controlSize(size))
            runtime.layout(in: CGSize(width: 200, height: 100))
            let texts = commands(runtime).filter { $0.hasPrefix("drawText") }
            #expect(texts.count == 2 && texts.allSatisfy { $0.contains(" 17 ") }, "\(size): \(texts)")
        }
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
