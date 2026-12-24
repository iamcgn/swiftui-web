// The iOS stepper as the iPhone SE simulator draws it (ios/stepper/basic, ios/form/basic): a
// capsule the control's full 32 pt, also around a list row's 24.5 pt line, black glyphs, and a
// disabled one drawn like an enabled one.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless

@Suite @MainActor struct IOSStepperLookTests {
    private func commands<V: View>(_ view: V, profile: PlatformProfile = .iOS) -> [String] {
        var environment = EnvironmentValues()
        environment.platformProfile = profile
        let runtime = Runtime(environment: environment)
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 320, height: 300))
        return runtime.render(scale: 2).commands.map(\.description)
    }

    private func stepper(disabled: Bool = false) -> some View {
        Stepper("Quantity", value: .constant(3)).labelsHidden().disabled(disabled)
            .frame(width: 320, height: 300, alignment: .topLeading)
    }

    @Test func theCapsuleIsTheControlsHeight() {
        let drawn = commands(stepper())
        // 93 × 32 with 16 pt ends, (238) over white; the divider 4 in from its top and bottom.
        #expect(drawn.contains { $0.hasPrefix("fillRRect(0.5, 0, 93, 32) r=16 #000000@0.0666") }, "\(drawn)")
        #expect(drawn.contains { $0.hasPrefix("fillRect(46.5, 4, 1, 24) #000000@0.22") }, "\(drawn)")
        // The glyphs in the full label colour.
        #expect(drawn.contains { $0.hasPrefix("strokePath") && $0.hasSuffix("#000000") }, "\(drawn)")
    }

    @Test func aDisabledStepperIsDrawnTheSame() {
        #expect(commands(stepper(disabled: true)) == commands(stepper()))
    }

    @Test func aListRowKeepsTheCapsulesHeight() {
        let drawn = commands(List { Stepper("Quantity", value: .constant(3)) })
        #expect(drawn.contains { $0.hasPrefix("fillRRect(") && $0.contains(", 93, 32) r=16 #000000@0.0666") }, "\(drawn)")
    }

    @Test func theMacStepperStillDimsWhenDisabled() {
        let enabled = commands(Stepper("Quantity", value: .constant(3)).labelsHidden(), profile: .macOS)
        let disabled = commands(Stepper("Quantity", value: .constant(3)).labelsHidden().disabled(true), profile: .macOS)
        #expect(enabled != disabled)
    }
}
