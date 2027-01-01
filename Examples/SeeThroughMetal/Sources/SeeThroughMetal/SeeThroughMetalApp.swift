// Metal views over painted content (Playwright/see-through-metal-probe.mjs): a red page painted
// by SwiftUI, with two 100-point MTKViews on it on the WebGL2 device, which Chromium draws with
// software GL as well as a GPU.
//   - at (50, 50): a see-through view (its layer not opaque) that clears to half-transparent
//     green each frame, so the red behind it shows through, tinted;
//   - at (250, 50): an opaque view that clears to blue, which covers the red.
// The page shows a see-through view's canvas above the app's, and the app's painter keeps what
// is painted behind it (LayerPainting.swift, issue 1589); an opaque one sits under the app's
// canvas in a cleared hole.
import MetalKit
import SwiftUI

@main
struct SeeThroughMetalApp: App {
    var body: some Scene {
        WindowGroup {
            ZStack(alignment: .topLeading) {
                Color(red: 1, green: 0, blue: 0)
                // Half-transparent green, multiplied by its opacity, as a layer expects its pixels.
                Pane(clear: MTLClearColor(red: 0, green: 0.5, blue: 0, alpha: 0.5), opaque: false)
                    .frame(width: 100, height: 100)
                    .offset(x: 50, y: 50)
                Pane(clear: MTLClearColor(red: 0, green: 0, blue: 1, alpha: 1), opaque: true)
                    .frame(width: 100, height: 100)
                    .offset(x: 250, y: 50)
            }
            .ignoresSafeArea()
        }
    }
}

/// An MTKView that only clears, each frame, to `clear`.
struct Pane: UIViewRepresentable {
    let clear: MTLClearColor
    let opaque: Bool

    func makeCoordinator() -> Clearer { Clearer(device: _WebGLDevice.shared) }

    func makeUIView(context: Context) -> MTKView {
        let view = MTKView(frame: .zero, device: context.coordinator.device)
        view.clearColor = clear
        view.layer.isOpaque = opaque
        view.isOpaque = opaque
        view.delegate = context.coordinator
        return view
    }
    func updateUIView(_ uiView: MTKView, context: Context) {}

    final class Clearer: NSObject, MTKViewDelegate {
        let device: any MTLDevice
        let queue: any MTLCommandQueue
        init(device: any MTLDevice) {
            self.device = device
            queue = device.makeCommandQueue()!
        }
        func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}
        func draw(in view: MTKView) {
            guard let pass = view.currentRenderPassDescriptor, let buffer = queue.makeCommandBuffer(),
                  let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
            encoder.endEncoding()
            if let drawable = view.currentDrawable { buffer.present(drawable) }
            buffer.commit()
        }
    }
}
