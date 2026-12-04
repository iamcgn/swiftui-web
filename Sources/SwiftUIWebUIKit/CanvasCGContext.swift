// `GraphicsContext.withCGContext` where there is no Core Graphics (wasm, and Linux for the
// tests): the content draws into an image context the canvas's size, and what it recorded is
// drawn into the canvas through the context's transform, opacity and clips. EhPanda's Live Text
// highlights fill shadowed paths this way. With Core Graphics, SwiftUIWebCore runs the content
// with a scratch bitmap context instead (Canvas.swift).
import SwiftUIWebCore
import UIKitWebCore

#if !canImport(CoreGraphics) || os(WASI)
extension GraphicsContext {
    /// Runs `content` with a Core Graphics context whose drawing lands in the canvas, in the
    /// canvas's coordinates.
    public func withCGContext(content: (UIGraphicsRecordingContext) throws -> Void) rethrows {
        let (cgContext, size) = _runOnMainActor(recorder) { recorder -> (UIGraphicsRecordingContext?, CGSize) in
            let size = recorder.node?.frame.size ?? CGSize(width: 1, height: 1)
            UIGraphicsBeginImageContextWithOptions(size, false, recorder.scale)
            let context = UIGraphicsGetCurrentContext()
            // A state of its own, so a shadow or blend the content sets is closed before the
            // recording is drawn.
            context?.saveGState()
            return (context, size)
        }
        defer { _runOnMainActor(()) { _ in UIGraphicsEndImageContext() } }
        guard let cgContext else { return }
        try content(cgContext)
        _runOnMainActor((self, cgContext, size)) { args in
            let (graphics, cgContext, size) = args
            cgContext.restoreGState()
            guard let drawing = UIGraphicsGetImageFromCurrentImageContext()?.drawing else { return }
            graphics._appendRecorded(drawing.commands, from: .identity, bounds: CGRect(origin: .zero, size: size))
        }
    }
}
#endif
