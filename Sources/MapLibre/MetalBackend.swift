// MapLibre Native's Metal backend, as custom style layers use it (OscarWeather's radar and wind
// layers), on WebGL2 (decision 0031). The page's map adds each custom layer to MapLibre GL JS;
// while GL JS draws its frame it asks the app to draw the layer, handing over its projection and
// camera. The layer encodes with the WebGL2 device's render encoder, and the frame goes back to
// the page as JSON, which replays it on the map's own WebGL context, so the layer sits between
// the map's own layers as on iOS. The backend resource names the device, the frame's command
// buffer and pass, and a stand-in for the map's MTKView with the formats a layer's pipelines
// match. Like Native's headers, which don't mark them nullable, they import as implicitly
// unwrapped optionals.
#if os(WASI)
import WebMetal

/// What a custom style layer draws with on the Metal backend.
open class MLNBackendResource: NSObject, @unchecked Sendable {
    /// The GPU the map draws on.
    open var device: (any MTLDevice)!
    /// The command buffer of the frame being drawn, while one is.
    open var commandBuffer: (any MTLCommandBuffer)!
    /// The render pass the map draws in.
    open var renderPassDescriptor: MTLRenderPassDescriptor!
    /// The view the map draws in, with the formats a layer's pipelines match.
    open var mtkView: _MLNMetalView!

    public override init() { super.init() }
}

/// What a custom layer reads of the map's Metal view: its device, its colour and depth formats,
/// its sample count and its size in pixels.
public final class _MLNMetalView: @unchecked Sendable {
    public var device: (any MTLDevice)?
    public var colorPixelFormat: MTLPixelFormat = .bgra8Unorm
    public var depthStencilPixelFormat: MTLPixelFormat = .depth32Float_stencil8
    public var sampleCount = 1
    public var drawableSize: CGSize
    public init(device: (any MTLDevice)?, drawableSize: CGSize) {
        self.device = device
        self.drawableSize = drawableSize
    }
}

/// The frame being drawn for the page, while a custom layer draws.
enum _MLNMetalFrame {
    nonisolated(unsafe) static var encoder: (any MTLRenderCommandEncoder)?
    nonisolated(unsafe) static var commandBuffer: (any MTLCommandBuffer)?
    nonisolated(unsafe) static var pass: MTLRenderPassDescriptor?
}

extension MLNMapView {
    /// The Metal objects the map draws with, for custom style layers.
    public func backendResource() -> MLNBackendResource {
        let resource = MLNBackendResource()
        let device = _WebGLDevice.shared
        resource.device = device
        resource.commandBuffer = _MLNMetalFrame.commandBuffer
        resource.renderPassDescriptor = _MLNMetalFrame.pass ?? MTLRenderPassDescriptor()
        let scale = UIScreen.main.scale
        resource.mtkView = _MLNMetalView(device: device, drawableSize: CGSize(width: bounds.width * scale, height: bounds.height * scale))
        return resource
    }

    /// Draws the custom layer the page asked for, with the page's projection and camera, and
    /// returns the frame for the page to replay.
    func drawCustomLayer(_ request: [String: Any]) -> String {
        func double(_ value: Any?) -> Double { (value as? Double) ?? (value as? Int).map(Double.init) ?? 0 }
        func number(_ key: String) -> Double { double(request[key]) }
        guard let identifier = request["layer"] as? String, let context = request["ctx"] as? String,
              let layer = style?.layer(withIdentifier: identifier) as? MLNCustomStyleLayer,
              let values = request["matrix"] as? [Any], values.count == 16 else { return "" }
        let device = _WebGLDevice.shared
        if request["fresh"] as? Bool == true { device._resetContext(context) }
        let pixelWidth = Int(number("pw")), pixelHeight = Int(number("ph"))
        device._beginFrame(context: context, width: pixelWidth, height: pixelHeight)
        let pass = MTLRenderPassDescriptor()
        pass.renderTargetWidth = pixelWidth
        pass.renderTargetHeight = pixelHeight
        pass.colorAttachments[0].loadAction = .load
        let buffer = _WebGLCommandBuffer(device: device)
        let encoder = buffer.makeRenderCommandEncoder(descriptor: pass)
        _MLNMetalFrame.encoder = encoder
        _MLNMetalFrame.commandBuffer = buffer
        _MLNMetalFrame.pass = pass
        defer {
            _MLNMetalFrame.encoder = nil
            _MLNMetalFrame.commandBuffer = nil
            _MLNMetalFrame.pass = nil
        }
        // GL JS's matrix is column-major, as Native's MLNMatrix4 is filled.
        let m = values.map(double)
        var matrix = MLNMatrix4()
        matrix.m00 = m[0]; matrix.m01 = m[1]; matrix.m02 = m[2]; matrix.m03 = m[3]
        matrix.m10 = m[4]; matrix.m11 = m[5]; matrix.m12 = m[6]; matrix.m13 = m[7]
        matrix.m20 = m[8]; matrix.m21 = m[9]; matrix.m22 = m[10]; matrix.m23 = m[11]
        matrix.m30 = m[12]; matrix.m31 = m[13]; matrix.m32 = m[14]; matrix.m33 = m[15]
        let drawing = MLNStyleLayerDrawingContext(
            size: CGSize(width: number("w"), height: number("h")),
            centerCoordinate: CLLocationCoordinate2D(latitude: number("lat"), longitude: number("lng")),
            zoomLevel: number("zoom"), direction: number("bearing"), pitch: CGFloat(number("pitch")),
            fieldOfView: CGFloat(number("fov")), projectionMatrix: matrix)
        let clock = ContinuousClock(), started = clock.now
        layer.draw(in: self, with: drawing)
        encoder?.endEncoding()
        buffer.commit()
        let drawn = clock.now
        let text = device._endFrame()
        // Only a run that times the app asks for the timing (it copies the whole frame's text).
        guard request["timing"] as? Bool == true, text.hasSuffix("}") else { return text }
        // How long the layer took to draw and the frame to be written, in milliseconds, for a
        // run that times the app's answers (Playwright/corpus/oscarweather.mjs).
        func ms(_ d: Duration) -> String { String(Double(d.components.attoseconds / 1_000_000_000_000 + d.components.seconds * 1_000_000) / 1000) }
        let parts = device._endFrameMilliseconds.map { String($0) }.joined(separator: ",")
        return String(text.dropLast()) + ",\"ms\":[" + ms(drawn - started) + "," + ms(clock.now - drawn) + "],\"parts\":[" + parts + "],\"bufferBytes\":" + String(device._endFrameBufferBytes) + "}"

    }
}

extension MLNCustomStyleLayer {
    /// The encoder of the frame being drawn, while the map draws the layer.
    public var renderEncoder: (any MTLRenderCommandEncoder)? { _MLNMetalFrame.encoder }
}
#endif
