// What Playwright/webgpu-metal/probe.mjs asks with `?check=completion`: command buffers that write
// memory and pixels, and what the app sees of them while the page holds the GPU's answer back
// (issue 1571) and when they also present a frame (issue 1574), and two shader files that each have
// their own header of one name.
import JavaScriptKit
import MetalKit

enum CompletionCheck {
    /// Something to present: only that the command buffer does counts here.
    private final class Frame: MTLDrawable { func present() {} }

    nonisolated(unsafe) private static var buffer: (any MTLCommandBuffer)?
    nonisolated(unsafe) private static var result: (any MTLBuffer)?
    nonisolated(unsafe) private static var picture: (any MTLTexture)?
    nonisolated(unsafe) private static var handled = 0
    nonisolated(unsafe) private static var kept: [JSClosure] = []

    static func offer(_ device: any MTLDevice) {
        let functions: [(String, JSClosure)] = [
            ("start", JSClosure { arguments in
                .boolean(start(device, handler: arguments[0].boolean == true, length: Int(arguments[1].number ?? 4), presents: arguments[2].boolean == true))
            }),
            ("status", JSClosure { _ in .number(Double(buffer?.status.rawValue ?? 0)) }),
            ("value", JSClosure { _ in .number(Double(value)) }),
            ("handled", JSClosure { _ in .number(Double(handled)) }),
            ("draw", JSClosure { arguments in .boolean(draw(device, red: arguments[0].number ?? 0)) }),
            ("red", JSClosure { _ in .number(Double(red)) }),
            ("shades", JSClosure { _ in .boolean(shades(device)) }),
        ]
        kept = functions.map(\.1)
        let check = JSObject.global.Object.function!.new()
        for (name, closure) in functions { check[name] = .object(closure) }
        JSObject.global.__metalCheck = .object(check)
    }

    /// Copies `length` bytes, each a 7.
    private static func start(_ device: any MTLDevice, handler: Bool, length: Int, presents: Bool) -> Bool {
        let sevens = [UInt8](repeating: 7, count: length)
        guard let commands = device.makeCommandQueue()?.makeCommandBuffer(), let blit = commands.makeBlitCommandEncoder(),
              let from = device.makeBuffer(bytes: sevens, length: length, options: .storageModeShared), let to = device.makeBuffer(length: length, options: .storageModeShared) else { return false }
        blit.copy(from: from, sourceOffset: 0, to: to, destinationOffset: 0, size: length)
        blit.endEncoding()
        commit(commands, handler: handler, presents: presents)
        result = to
        return true
    }

    /// The first byte and the last, as 100 times one and the other.
    private static var value: Int {
        guard let result else { return 0 }
        let bytes = result.contents().assumingMemoryBound(to: UInt8.self)
        return Int(bytes[0]) * 100 + Int(bytes[result.length - 1])
    }

    /// A frame that also fills a texture, the same one each time.
    private static func draw(_ device: any MTLDevice, red: Double) -> Bool {
        if picture == nil {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: 8, height: 8, mipmapped: false)
            descriptor.usage = .renderTarget
            descriptor.storageMode = .shared
            picture = device.makeTexture(descriptor: descriptor)
        }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = picture
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store
        pass.colorAttachments[0].clearColor = MTLClearColor(red: red / 255, green: 0, blue: 0, alpha: 1)
        guard let commands = device.makeCommandQueue()?.makeCommandBuffer(), let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { return false }
        encoder.endEncoding()
        commit(commands, handler: true, presents: true)
        return true
    }

    private static var red: Int {
        var pixel = [UInt8](repeating: 0, count: 4)
        picture?.getBytes(&pixel, bytesPerRow: 4, from: MTLRegionMake2D(0, 0, 1, 1), mipmapLevel: 0)
        return Int(pixel[0])
    }

    /// Runs a kernel from each folder of Shades: two files that include their own `Shade.h`
    /// (issue 1585). `value` is then 307.
    private static func shades(_ device: any MTLDevice) -> Bool {
        guard let library = device.makeDefaultLibrary(), let commands = device.makeCommandQueue()?.makeCommandBuffer(), let encoder = commands.makeComputeCommandEncoder(),
              let to = device.makeBuffer(length: 4, options: .storageModeShared) else { return false }
        for name in ["coolShade", "warmShade"] {
            guard let function = library.makeFunction(name: name), let pipeline = try? device.makeComputePipelineState(function: function) else { return false }
            encoder.setComputePipelineState(pipeline)
            encoder.setBuffer(to, offset: 0, index: 0)
            encoder.dispatchThreadgroups(MTLSize(width: 1, height: 1, depth: 1), threadsPerThreadgroup: MTLSize(width: 1, height: 1, depth: 1))
        }
        encoder.endEncoding()
        commit(commands, handler: true, presents: false)
        result = to
        return true
    }

    private static func commit(_ commands: any MTLCommandBuffer, handler: Bool, presents: Bool) {
        handled = 0
        if handler { commands.addCompletedHandler { _ in handled += 1 } }
        if presents { commands.present(Frame()) }
        commands.commit()
        buffer = commands
    }
}
