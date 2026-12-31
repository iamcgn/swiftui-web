// What Playwright/webgpu-metal/probe.mjs asks with `?check=completion`: a command buffer that copies
// four bytes, and what the app sees of it while the page holds the GPU's answer back (issue 1571).
import JavaScriptKit
import MetalKit

enum CompletionCheck {
    nonisolated(unsafe) private static var buffer: (any MTLCommandBuffer)?
    nonisolated(unsafe) private static var result: (any MTLBuffer)?
    nonisolated(unsafe) private static var handled = 0
    nonisolated(unsafe) private static var kept: [JSClosure] = []

    static func offer(_ device: any MTLDevice) {
        kept = [
            JSClosure { arguments in .boolean(start(device, handler: arguments.first?.boolean == true)) },
            JSClosure { _ in .number(Double(buffer?.status.rawValue ?? 0)) },
            JSClosure { _ in .number(Double(result?.contents().load(as: UInt32.self) ?? 0)) },
            JSClosure { _ in .number(Double(handled)) },
        ]
        let check = JSObject.global.Object.function!.new()
        for (name, closure) in zip(["start", "status", "value", "handled"], kept) { check[name] = .object(closure) }
        JSObject.global.__metalCheck = .object(check)
    }

    private static func start(_ device: any MTLDevice, handler: Bool) -> Bool {
        var seven: UInt32 = 7
        guard let commands = device.makeCommandQueue()?.makeCommandBuffer(), let blit = commands.makeBlitCommandEncoder(),
              let from = device.makeBuffer(bytes: &seven, length: 4, options: []), let to = device.makeBuffer(length: 4, options: []) else { return false }
        blit.copy(from: from, sourceOffset: 0, to: to, destinationOffset: 0, size: 4)
        blit.endEncoding()
        handled = 0
        if handler { commands.addCompletedHandler { _ in handled += 1 } }
        commands.commit()
        buffer = commands
        result = to
        return true
    }
}
