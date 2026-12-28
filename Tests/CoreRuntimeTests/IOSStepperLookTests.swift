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

    @Observable final class Quantity { var value = 3 }

    /// #1153: in a list row the capsule reaches 3.75 pt past the row's line above and below,
    /// and a press there presses it.
    @Test func aPressOnTheCapsulePastTheLinePressesIt() {
        let quantity = Quantity()
        var environment = EnvironmentValues()
        environment.platformProfile = .iOS
        let runtime = Runtime(environment: environment)
        runtime.mount(List { Stepper("Quantity", value: Binding(get: { quantity.value }, set: { quantity.value = $0 }))._probe("stepper") })
        runtime.layout(in: CGSize(width: 320, height: 300))
        let frame = runtime.probeFrames["stepper"]!
        #expect(frame.height < 32)
        // The control is the row's trailing 94 pt; its plus half is on the right.
        let plusX = frame.maxX - 94 + 70.5
        for y in [frame.minY - 2, frame.midY, frame.maxY + 2] {
            let point = CGPoint(x: plusX, y: y)
            let hit = runtime.interactiveNode(at: point)
            #expect(hit is StepperControlNode, "at \(y) in \(frame): \(hit.map { String(describing: type(of: $0)) } ?? "nothing"), path \(hitPath(runtime, point))")
            runtime.pointerDown(at: point); runtime.pointerUp(at: point)
        }
        #expect(quantity.value == 6, "\(quantity.value)")
    }

    /// The nodes a hit test passes on the way down, with each one's frame and whether it
    /// clips the hit, for a failure's message.
    private func hitPath(_ runtime: Runtime, _ point: CGPoint) -> String {
        guard let control = runtime.root.descendants(where: { $0 is StepperControlNode }).first else { return "no stepper" }
        var chain: [ViewNode] = []
        var current: ViewNode? = control
        while let node = current { chain.append(node); current = node.parent }
        return chain.reversed().map { node in
            let origin = node.frameInRoot.origin
            let local = CGPoint(x: point.x - origin.x, y: point.y - origin.y)
            let reaches = node.hitTest(local, where: { $0 is StepperControlNode }) != nil
            return "\(node.nodeDescription)[\(node.frame) clips:\(node.clipsHitTesting) contains:\(node.contains(local)) reaches:\(reaches)]"
        }.joined(separator: " > ")
    }

    @Test func theMacStepperStillDimsWhenDisabled() {
        let enabled = commands(Stepper("Quantity", value: .constant(3)).labelsHidden(), profile: .macOS)
        let disabled = commands(Stepper("Quantity", value: .constant(3)).labelsHidden().disabled(true), profile: .macOS)
        #expect(enabled != disabled)
    }
}
