// Apple's `Metal` module for wasm, with a device: the page's WebGPU (WebGPUMetal). It takes the
// place of Shadows' `Metal`, whose `MTLCreateSystemDefaultDevice()` is nil; this module's own
// hides the one it re-exports.
#if os(WASI)
@_exported import WebGPUMetal
import JavaScriptKit
import UIKitWebCore
import WebFoundation

/// The page's GPU, or nil in a browser without WebGPU (`_metalUnavailableReason` says why).
public func MTLCreateSystemDefaultDevice() -> (any MTLDevice)? { _WebGPUDevice.shared }
public func MTLCopyAllDevices() -> [any MTLDevice] { _WebGPUDevice.shared.map { [$0] } ?? [] }

/// Why there's no device: what the page found when it asked.
public var _metalUnavailableReason: String {
    JSObject.global.__swiftuiwebGPU.object.map { $0.reason.string ?? "" } ?? "the page didn't ask for a GPU before the app started (boot.js)"
}

/// A drawable of a layer or a view.
public protocol CAMetalDrawable: MTLDrawable {
    var texture: any MTLTexture { get }
    @MainActor var layer: CAMetalLayer { get }
}

public final class _WebGPUDrawable: CAMetalDrawable, @unchecked Sendable {
    public let texture: any MTLTexture
    private let owner: CAMetalLayer?
    @MainActor public var layer: CAMetalLayer { owner ?? CAMetalLayer() }
    public init(texture: any MTLTexture, layer: CAMetalLayer?) {
        self.texture = texture
        owner = layer
    }
    public func present() {}
}

/// A layer an app draws into with Metal (`nextDrawable()`): a canvas beneath the app's own, at
/// the layer's place, as a map's is.
@MainActor open class CAMetalLayer: CALayer, _UIHostElementProviding, _HostElementReceiving {
    open var device: (any MTLDevice)? { didSet { setNeedsDisplay() } }
    open var pixelFormat: MTLPixelFormat = .bgra8Unorm { didSet { setNeedsDisplay() } }
    open var framebufferOnly = true { didSet { setNeedsDisplay() } }
    open var drawableSize: CGSize = .zero { didSet { if drawableSize != oldValue { setNeedsDisplay() } } }
    open var maximumDrawableCount = 3
    open var presentsWithTransaction = false
    open var allowsNextDrawableTimeout = true
    private var identifier = 0
    private var isReady = false

    private var size: (width: Int, height: Int) {
        drawableSize.width > 0 ? (Int(drawableSize.width), Int(drawableSize.height)) : (max(1, Int(bounds.width * contentsScale)), max(1, Int(bounds.height * contentsScale)))
    }

    /// The canvas's texture for this frame; nil until the page has made the canvas.
    open func nextDrawable() -> (any CAMetalDrawable)? {
        guard isReady, let device = device as? _WebGPUDevice else { return nil }
        return _WebGPUDrawable(texture: _WebGPUTexture(drawable: device, id: identifier, format: pixelFormat, width: size.width, height: size.height), layer: self)
    }

    public var _hostElementKind: HostElement.Kind? {
        guard let device = device as? _WebGPUDevice else { return nil }
        if identifier == 0 { identifier = device.identifier() }
        return .script(name: "metal", code: _metalViewScript, state: _metalViewState([
            "id": identifier, "format": Int(pixelFormat.rawValue), "opaque": isOpaque, "readable": !framebufferOnly, "auto": false, "w": size.width, "h": size.height, "view": false, "turn": 0,
        ]))
    }
    public func _hostElementReceived(_ message: String) { if message == "ready" { isReady = true } }
}
#endif
