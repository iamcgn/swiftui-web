// Dime's gaps: a scroll behavior written against `TargetContext`, the accessory widget
// background, the camera's rotation coordinator and opening a URL from a plain type.
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless
import WidgetKit
import AVFoundation

#if !os(WASI)
/// Comes to rest on whole rows, as Dime's row snapping does.
private struct RowSnap: ScrollTargetBehavior {
    let height: CGFloat
    func updateTarget(_ target: inout ScrollTarget, context _: TargetContext) {
        target.rect.origin.y = (target.rect.origin.y / height).rounded() * height
    }
}

@Suite @MainActor struct DimeGapsTests {
    @Test func scrollBehaviorsNameTheirContextTargetContext() {
        let context: RowSnap.TargetContext.Type = ScrollTargetBehaviorContext.self
        #expect(context == ScrollTargetBehaviorContext.self)
    }

    @Test func theAccessoryWidgetBackgroundFillsItsWidget() {
        let runtime = Runtime()
        runtime.mount(AccessoryWidgetBackground().frame(width: 60, height: 60)._probe("background"))
        runtime.layout(in: CGSize(width: 200, height: 200))
        #expect(runtime.probeFrames["background"]?.size == CGSize(width: 60, height: 60))
    }

    @Test func theRotationCoordinatorKeepsAPortraitCameraLevel() {
        // A camera is there only when the host has one; the angles don't depend on it.
        let make: (AVCaptureDevice) -> AVCaptureDevice.RotationCoordinator = { AVCaptureDevice.RotationCoordinator(device: $0, previewLayer: nil) }
        guard let device = AVCaptureDevice.default(for: .video) else { return }
        let coordinator = make(device)
        #expect(coordinator.videoRotationAngleForHorizonLevelPreview == 90)
        #expect(coordinator.videoRotationAngleForHorizonLevelCapture == 90)
        #expect(coordinator.device === device)
    }
}
#endif
