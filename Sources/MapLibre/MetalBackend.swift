// MapLibre Native's Metal backend, as custom style layers use it (OscarWeather's radar and wind
// layers): the map's backend resource and the render encoder a custom layer draws with. The web
// map draws with MapLibre GL JS, and a page has no Metal device (WebMetal), so the resource's
// device, command buffer and pass descriptor are nil and a custom layer is never handed an
// encoder; a layer that checks for them before it draws draws nothing, as on a device without
// Metal. Like Native's headers, which don't mark them nullable, they import as implicitly
// unwrapped optionals.
#if os(WASI)
import WebMetal

/// What a custom style layer draws with on the Metal backend.
open class MLNBackendResource: NSObject, @unchecked Sendable {
    /// The GPU the map draws on: none on the web.
    open var device: (any MTLDevice)!
    /// The command buffer of the frame being drawn: none on the web.
    open var commandBuffer: (any MTLCommandBuffer)!
    /// The render pass the map draws in: none on the web.
    open var renderPassDescriptor: MTLRenderPassDescriptor!

    public override init() { super.init() }
}

extension MLNMapView {
    /// The Metal objects the map draws with, for custom style layers.
    public func backendResource() -> MLNBackendResource { MLNBackendResource() }
}

extension MLNCustomStyleLayer {
    /// The encoder of the frame being drawn, while the map draws the layer: never on the web.
    public var renderEncoder: (any MTLRenderCommandEncoder)? { nil }
}
#endif
