// Apple Pencil actions, the iOS 26 sensory feedback forms, tab bar placements and preview
// orientations: values that compile and compare, and modifiers that leave the view as it is.
import Testing
import SwiftUI
import SwiftUIWebHeadless
import SwiftUIWebCore

@Suite struct PencilFeedbackTests {
    @Test func sensoryFeedbackForms() {
        #expect(SensoryFeedback.press(.button) == .press(.button))
        #expect(SensoryFeedback.press(.button) != .press(.toggle))
        #expect(SensoryFeedback.release(.slider) != .press(.slider))
        #expect(SensoryFeedback.selection(.on) != .selection(.off))
        // The plain selection feedback stays distinct from the selection states.
        #expect(SensoryFeedback.selection != .selection(.maximum))
        #expect(Set([SensoryFeedback.SelectionFeedback.minimum, .maximum, .minimum]).count == 2)
    }

    @Test func pencilValues() {
        let pose = PencilHoverPose(location: CGPoint(x: 3, y: 4), zDistance: 0.5, azimuth: .degrees(30), altitude: .degrees(60),
                                   anchor: .center, roll: .zero)
        #expect(pose == PencilHoverPose(location: CGPoint(x: 3, y: 4), zDistance: 0.5, azimuth: .degrees(30), altitude: .degrees(60),
                                        anchor: .center, roll: .zero))
        #expect(Set([pose, pose]).count == 1)
        let squeeze = PencilSqueezeGestureValue(hoverPose: pose)
        #expect(PencilSqueezeGesturePhase.active(squeeze) != .ended(squeeze) && PencilSqueezeGesturePhase.failed == .failed)
        #expect(PencilDoubleTapGestureValue(hoverPose: nil).hoverPose == nil)
        let environment = EnvironmentValues()
        #expect(environment.preferredPencilDoubleTapAction == .switchEraser)
        #expect(environment.preferredPencilSqueezeAction == .showContextualPalette)
        #expect(environment.tabBarPlacement == nil && TabBarPlacement.sidebar != .bottomBar)
    }

    @Test func interfaceOrientations() {
        #expect(InterfaceOrientation.allCases.map(\.id) == ["portrait", "portraitUpsideDown", "landscapeLeft", "landscapeRight"])
        #expect(InterfaceOrientation.landscapeLeft != .landscapeRight)
    }

    #if !os(WASI)
    /// The modifiers leave the view as it is: no Pencil input or haptic reaches a page.
    @MainActor @Test func modifiersLeaveTheViewAsItIs() {
        func commands<V: View>(_ view: V) -> [String] {
            let runtime = Runtime()
            runtime.mount(view)
            runtime.layout(in: CGSize(width: 80, height: 80))
            return DisplayListDecoder.decode(DisplayListEncoder.encode(runtime.render(scale: 1), font: DisplayListEncoder.cssFont))
        }
        let plain = commands(Color.red.frame(width: 20, height: 20))
        let modified = commands(Color.red.frame(width: 20, height: 20)
            .onPencilDoubleTap { _ in }
            .onPencilSqueeze { _ in }
            .sensoryFeedback(.press(.button), trigger: 1)
            .previewInterfaceOrientation(.landscapeLeft))
        #expect(!plain.isEmpty && modified == plain)
    }
    #endif
}
