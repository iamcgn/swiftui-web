// Pickers for assistive technology (#1606): a segmented control or radio group names itself
// with its label, hidden or not, and lists its choices with the selected one marked; choosing
// one through the accessibility tree selects it. The browser side is in
// Playwright/accessibility-probe.mjs (probe/accessibility-pickers).
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

#if !os(WASI)
@Suite @MainActor struct PickerAccessibilityTests {
    @Observable final class Model: @unchecked Sendable {
        var scene = 1
        var size = 2
    }

    private func runtime(_ model: Model) -> Runtime {
        let runtime = Runtime()
        runtime.textEngine = MetricsTextEngine()
        runtime.mount(VStack {
            Picker("Scene", selection: Binding(get: { model.scene }, set: { model.scene = $0 })) {
                Text("Cubes").tag(1); Text("Particles").tag(2); Text("Fractal").tag(3)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            Picker("Size", selection: Binding(get: { model.size }, set: { model.size = $0 })) {
                Text("Small").tag(1); Text("Large").tag(2)
            }
            .pickerStyle(.radioGroup)
        })
        runtime.layout(in: CGSize(width: 400, height: 200))
        return runtime
    }

    @Test func aHiddenLabelStillNamesTheSegmentedControl() throws {
        let model = Model()
        let r = runtime(model)
        let picker = try #require(r.semanticsTree().first { $0.role == .segmented })
        #expect(picker.label == "Scene")
        let labels: [String] = picker.choices.map(\.label)
        #expect(labels == ["Cubes", "Particles", "Fractal"])
        let selected: [Bool] = picker.choices.map(\.isSelected)
        #expect(selected == [true, false, false])
        // Each choice sits over its own segment, left to right.
        let lefts: [CGFloat] = picker.choices.map(\.frame.minX)
        #expect(lefts == lefts.sorted() && Set(lefts).count == 3)
    }

    @Test func aRadioGroupListsItsButtons() throws {
        let model = Model()
        let r = runtime(model)
        let group = try #require(r.semanticsTree().first { $0.role == .radioGroup })
        #expect(group.label == "Size")
        let labels: [String] = group.choices.map(\.label)
        #expect(labels == ["Small", "Large"])
        let selected: [Bool] = group.choices.map(\.isSelected)
        #expect(selected == [false, true])
    }

    @Test func choosingAChoiceSelectsIt() throws {
        let model = Model()
        let r = runtime(model)
        let picker = try #require(r.semanticsTree().first { $0.role == .segmented })
        r.selectChoice(semanticsIdentifier: picker.identifier, index: 2)
        #expect(model.scene == 3)
        r.layout(in: CGSize(width: 400, height: 200))
        let after = try #require(r.semanticsTree().first { $0.role == .segmented })
        let selected: [Bool] = after.choices.map(\.isSelected)
        #expect(selected == [false, false, true])
        #expect(after.value == "Fractal")
    }

    @Test func iOSNamesTheSegmentedControlItDoesNotLabel() throws {
        let model = Model()
        var environment = EnvironmentValues()
        environment.platformProfile = .iOS
        let r = Runtime(environment: environment)
        r.textEngine = MetricsTextEngine()
        // iOS shows a segmented picker's label only in a form or list row.
        r.mount(Picker("Scene", selection: Binding(get: { model.scene }, set: { model.scene = $0 })) {
            Text("Cubes").tag(1); Text("Particles").tag(2); Text("Fractal").tag(3)
        }.pickerStyle(.segmented))
        r.layout(in: CGSize(width: 390, height: 200))
        #expect(!r.render(scale: 1).commands.map(\.description).contains { $0.hasPrefix("drawText(\"Scene\"") })
        let picker = try #require(r.semanticsTree().first { $0.role == .segmented })
        #expect(picker.label == "Scene")
        #expect(picker.choices.count == 3)
    }

    @Test func iOSInlineRowsMarkTheCheckedOne() throws {
        let model = Model()
        var environment = EnvironmentValues()
        environment.platformProfile = .iOS
        let r = Runtime(environment: environment)
        r.textEngine = MetricsTextEngine()
        r.mount(Form {
            Picker("Size", selection: Binding(get: { model.size }, set: { model.size = $0 })) {
                Text("Small").tag(1); Text("Large").tag(2)
            }.pickerStyle(.inline)
        })
        r.layout(in: CGSize(width: 390, height: 400))
        let tree = r.semanticsTree()
        let small = try #require(tree.first { $0.role == .button && $0.label.hasPrefix("Small") })
        let large = try #require(tree.first { $0.role == .button && $0.label.hasPrefix("Large") })
        #expect(small.isSelected != true)
        #expect(large.isSelected == true)
        // The checkmark is not part of the checked row's title.
        #expect(large.label == "Large")
    }
}
#endif
