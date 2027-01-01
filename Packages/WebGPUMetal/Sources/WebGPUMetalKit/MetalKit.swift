// MetalKit for wasm, with a drawable: `MTKView` draws into a canvas beneath the app's own at its
// frame (`HostElement.Kind.script`, as a map does), so what the app puts over it still shows
// above it. The page asks for each frame as the display refreshes; the view hands its delegate
// the drawable's size, then asks it to draw, all within that one page task.
#if os(WASI)
@_exported import WebGPUMetal
import UIKitWebCore
import WebGraphics
import WebFoundation

/// The methods a Metal view calls to have its contents drawn.
@MainActor public protocol MTKViewDelegate: AnyObject {
    /// The view's drawable is about to change size.
    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize)
    /// The view asks for its contents to be drawn.
    func draw(in view: MTKView)
}

@MainActor open class MTKView: UIView, _UIHostElementProviding, _HostElementAnswering, _HostElementReceiving {
    /// The device that draws the view's contents.
    open var device: (any MTLDevice)? { didSet { setNeedsDisplay() } }
    open weak var delegate: (any MTKViewDelegate)? { didSet { hasToldSize = false } }

    public init(frame frameRect: CGRect, device: (any MTLDevice)?) {
        self.device = device
        super.init(frame: frameRect)
    }
    public convenience override init(frame: CGRect) { self.init(frame: frame, device: nil) }
    public required init?(coder: NSCoder) { super.init(coder: coder) }

    // MARK: What it draws into

    open var colorPixelFormat: MTLPixelFormat = .bgra8Unorm { didSet { change() } }
    open var depthStencilPixelFormat: MTLPixelFormat = .invalid { didSet { depthTexture = nil } }
    open var depthStencilAttachmentTextureUsage: MTLTextureUsage = .renderTarget
    open var multisampleColorAttachmentTextureUsage: MTLTextureUsage = .renderTarget
    open var sampleCount = 1 { didSet { depthTexture = nil; colorTexture = nil } }
    open var clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1) {
        didSet { if (oldValue.alpha >= 1) != (clearColor.alpha >= 1) { change() } }   // see-through or not: the page has to know
    }
    open var clearDepth: Double = 1
    open var clearStencil: UInt32 = 0
    open var framebufferOnly = true { didSet { change() } }
    open var presentsWithTransaction = false

    private var identifier = 0
    private var isDrawing = false
    private var drawable: _WebGPUDrawable?
    private var depthTexture: (any MTLTexture)?
    private var colorTexture: (any MTLTexture)?

    /// This frame's drawable; nil without a device, or before the view is on the page.
    open var currentDrawable: (any CAMetalDrawable)? {
        if let drawable { return drawable }
        guard isOnPage else {
            // An app that draws by itself can do so before the page has the view's canvas.
            missedDrawing = isDrawing
            return nil
        }
        guard let device = device as? _WebGPUDevice, drawableSize.width >= 1 else { return nil }
        let made = _WebGPUDrawable(texture: _WebGPUTexture(drawable: device, id: identifier, format: colorPixelFormat, width: Int(drawableSize.width), height: Int(drawableSize.height)), layer: nil)
        drawable = made
        return made
    }

    /// A pass that clears the drawable, with the depth and multisample textures the view was
    /// asked for.
    open var currentRenderPassDescriptor: MTLRenderPassDescriptor? {
        let pass = MTLRenderPassDescriptor()
        let color = pass.colorAttachments[0]!
        color.loadAction = .clear
        color.storeAction = .store
        color.clearColor = clearColor
        if device is _WebGLDevice { return isDrawing ? pass : nil }
        guard let drawable = currentDrawable else { return nil }
        if sampleCount > 1 {
            color.texture = multisampleColorTexture
            color.resolveTexture = drawable.texture
            color.storeAction = .multisampleResolve
        } else {
            color.texture = drawable.texture
        }
        if let depth = depthStencilTexture {
            if depthStencilPixelFormat != .stencil8 {
                pass.depthAttachment.texture = depth
                pass.depthAttachment.loadAction = .clear
                pass.depthAttachment.clearDepth = clearDepth
            }
            if [.stencil8, .depth24Unorm_stencil8, .depth32Float_stencil8].contains(depthStencilPixelFormat) {
                pass.stencilAttachment.texture = depth
                pass.stencilAttachment.loadAction = .clear
                pass.stencilAttachment.clearStencil = clearStencil
            }
        }
        return pass
    }

    open var multisampleColorTexture: (any MTLTexture)? {
        guard sampleCount > 1 else { return nil }
        if colorTexture == nil { colorTexture = attachment(colorPixelFormat, multisampleColorAttachmentTextureUsage) }
        return colorTexture
    }
    open var depthStencilTexture: (any MTLTexture)? {
        guard depthStencilPixelFormat != .invalid else { return nil }
        if depthTexture == nil { depthTexture = attachment(depthStencilPixelFormat, depthStencilAttachmentTextureUsage) }
        return depthTexture
    }
    private func attachment(_ format: MTLPixelFormat, _ usage: MTLTextureUsage) -> (any MTLTexture)? {
        guard drawableSize.width >= 1, drawableSize.height >= 1 else { return nil }
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: Int(drawableSize.width), height: Int(drawableSize.height), mipmapped: false)
        descriptor.usage = usage.union(.renderTarget)
        descriptor.storageMode = .private
        descriptor.sampleCount = sampleCount
        if sampleCount > 1 { descriptor.textureType = .type2DMultisample }
        return device?.makeTexture(descriptor: descriptor)
    }

    // MARK: Drawing

    /// How often the view asks to be drawn while it isn't paused.
    open var preferredFramesPerSecond = 60 { didSet { change() } }
    open var isPaused = false { didSet { if isPaused != oldValue { change() } } }
    open var enableSetNeedsDisplay = false { didSet { change() } }
    /// Counts the frames asked for outside the timer.
    private var turn = 0
    private var isOnPage = false
    /// Whether `draw()` found no canvas yet, and whether it has drawn on this one.
    private var missedDrawing = false
    private var hasDrawn = false
    private var hasToldSize = false

    /// The page's element takes its new state with the next repaint.
    private func change() { super.setNeedsDisplay() }

    open override func setNeedsDisplay() {
        if enableSetNeedsDisplay { turn += 1 }
        super.setNeedsDisplay()
    }

    /// Draws a frame now: the delegate, or `draw(_:)` when the view has none.
    open func draw() {
        drawable = nil
        isDrawing = true
        defer { hasDrawn = hasDrawn || drawable != nil; isDrawing = false; drawable = nil }
        if let delegate { delegate.draw(in: self) } else { draw(bounds) }
    }

    open func releaseDrawables() {
        depthTexture = nil
        colorTexture = nil
    }

    // MARK: Size

    /// Whether the drawable follows the view's size; when it doesn't, the app sets it.
    open var autoResizeDrawable = true { didSet { change() } }
    open var drawableSize: CGSize = .zero {
        didSet {
            guard drawableSize != oldValue else { return }
            depthTexture = nil
            colorTexture = nil
            hasToldSize = true
            delegate?.mtkView(self, drawableSizeWillChange: drawableSize)
            if !autoResizeDrawable { change() }
        }
    }
    open var preferredDrawableSize: CGSize { CGSize(width: bounds.width * contentScaleFactor, height: bounds.height * contentScaleFactor) }

    /// Without a device there's no canvas to say how large it is, and the view's own size counts.
    open override func layoutSubviews() {
        super.layoutSubviews()
        guard autoResizeDrawable, _hostElementKind == nil else { return }
        drawableSize = CGSize(width: bounds.width * layer.contentsScale, height: bounds.height * layer.contentsScale)
    }

    // MARK: The page

    /// The page's replay of the WebGL2 device's frames. It runs on its own, not ahead of the
    /// view's script: the page runs that once, and a view on the other device may come first.
    private static let replay: Void = _WebGPUDevice.run(_WebGLDevice._pageReplayScript)

    private var isSeenThrough: Bool { !(layer.isOpaque || clearColor.alpha >= 1) }
    /// The page shows a see-through view's canvas above the app's (Runtime/view.js), so the app's
    /// own keeps what is painted behind the view.
    public var _hostElementIsAbove: Bool { isSeenThrough }

    public var _hostElementKind: HostElement.Kind? {
        let usesGL = device is _WebGLDevice
        guard usesGL || device is _WebGPUDevice else { return nil }
        if usesGL { _ = Self.replay }
        if identifier == 0 { identifier = (device as? _WebGPUDevice)?.identifier() ?? 1 }
        return .script(name: "metal", code: _metalViewScript, state: _metalViewState([
            "id": identifier, "format": Int(colorPixelFormat.rawValue), "opaque": !isSeenThrough, "readable": !framebufferOnly, "auto": autoResizeDrawable, "w": Int(drawableSize.width), "h": Int(drawableSize.height),
            "view": true, "fps": preferredFramesPerSecond, "paused": isPaused, "demand": enableSetNeedsDisplay, "turn": turn, "gl": usesGL,
        ]))
    }

    /// `ready <width> <height>` when the page has made the view's canvas, `gone` when it is off it.
    public func _hostElementReceived(_ message: String) {
        let parts = message.split(separator: " ")
        isOnPage = parts.first == "ready"
        hasDrawn = false
        guard isOnPage, parts.count == 3, let width = Int(parts[1]), let height = Int(parts[2]) else { return }
        if autoResizeDrawable { drawableSize = CGSize(width: width, height: height) }
        if missedDrawing {
            missedDrawing = false
            if isPaused { draw() }
        }
    }

    /// The page asks for a frame (`draw <width> <height> <seconds>`).
    public func _hostElementAsked(_ message: String) -> String {
        let parts = message.split(separator: " ")
        guard parts.count >= 3, let width = Int(parts[1]), let height = Int(parts[2]) else { return "" }
        isOnPage = true
        if autoResizeDrawable { drawableSize = CGSize(width: width, height: height) }
        if parts[0] == "size" {
            // Its canvas is new and clear: what was on it is drawn again.
            if hasDrawn { draw() }
            return ""
        }
        if !hasToldSize { hasToldSize = true; delegate?.mtkView(self, drawableSizeWillChange: drawableSize) }
        guard let gl = device as? _WebGLDevice else {
            draw()
            return ""
        }
        // The WebGL2 device (decision 0031): the frame goes back as the answer.
        let context = "view\(ObjectIdentifier(self))"
        gl._beginFrame(context: context, width: width, height: height)
        draw()
        let frame = gl._endFrame()
        return "{\"clear\":[\(clearColor.red),\(clearColor.green),\(clearColor.blue),\(clearColor.alpha)]," + frame.dropFirst()
    }
}

// MARK: - Textures from pictures

/// Makes textures from pictures.
public final class MTKTextureLoader: @unchecked Sendable {
    public struct Option: Hashable, Sendable {
        let name: String
        public static let SRGB = Option(name: "SRGB"), generateMipmaps = Option(name: "generateMipmaps"), textureUsage = Option(name: "textureUsage"), textureStorageMode = Option(name: "textureStorageMode"), origin = Option(name: "origin")
    }
    public let device: any MTLDevice
    public init(device: any MTLDevice) { self.device = device }

    /// The picture's pixels, premultiplied, first row first. A picture file's come once the
    /// browser has decoded it, a moment after the texture is made; until then it is clear.
    public func newTexture(cgImage: CGImage, options: [Option: Any]? = nil) throws -> any MTLTexture {
        let width = cgImage.width, height = cgImage.height, mipmapped = options?[.generateMipmaps] as? Bool == true
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: options?[.SRGB] as? Bool == false ? .rgba8Unorm : .rgba8Unorm_srgb, width: width, height: height, mipmapped: mipmapped)
        descriptor.usage = [.shaderRead, .renderTarget]
        guard let texture = device.makeTexture(descriptor: descriptor) else { throw MTLLibraryError(.internal) }
        switch cgImage._content {
        case .bitmap(let bitmap):
            let start = (Int(cgImage._crop.minY) * bitmap.width + Int(cgImage._crop.minX)) * 4
            bitmap.pixels.withUnsafeBytes { texture.replace(region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0, withBytes: $0.baseAddress! + start, bytesPerRow: bitmap.width * 4) }
            if mipmapped, let buffer = device.makeCommandQueue()?.makeCommandBuffer(), let blit = buffer.makeBlitCommandEncoder() {
                blit.generateMipmaps(for: texture)
                blit.endEncoding()
                buffer.commit()
            }
        case .file(let data, _, _):
            (texture as? _WebGPUTexture)?.fill(picture: Array(data), x: Int(cgImage._crop.minX), y: Int(cgImage._crop.minY))
        case .recording: throw MTLLibraryError(.unsupported)
        }
        return texture
    }
}
#endif
