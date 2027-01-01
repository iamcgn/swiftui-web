// Command buffers and encoders: each call appends its operation, by the numbers Runtime/metal.js
// reads, to its command buffer's stream; the commit sends the stream.
#if os(WASI)
import JavaScriptKit
import WebMetal
import WebFoundation

/// Operations as numbers, and the bytes they name.
struct _CommandStream {
    var operations: [Double] = []
    var bytes: [UInt8] = []

    mutating func add(_ values: Int...) { for value in values { operations.append(Double(value)) } }

    /// Bytes kept with the stream, and where they start.
    mutating func keep(_ pointer: UnsafeRawPointer, _ count: Int) -> Int {
        while bytes.count % 8 != 0 { bytes.append(0) }
        let start = bytes.count
        bytes.append(contentsOf: UnsafeRawBufferPointer(start: pointer, count: count))
        return start
    }

    mutating func upload(_ buffer: _WebGPUBuffer, _ range: Range<Int>) {
        let start = keep(buffer.storage + range.lowerBound, range.count)
        add(1, buffer.id, buffer.capacity, range.lowerBound, start, range.count)
    }

    mutating func upload(_ texture: _WebGPUTexture, _ change: _WebGPUTexture.Change) {
        let start = change.bytes.withUnsafeBytes { keep($0.baseAddress!, $0.count) }
        let origin = change.region.origin, size = change.region.size
        add(2, texture.id, change.level, change.slice, origin.x, origin.y, origin.z, size.width, size.height, max(1, size.depth), change.bytesPerRow, start, change.bytes.count)
    }
}

public final class _WebGPUCommandQueue: MTLCommandQueue, @unchecked Sendable {
    public var label: String?
    public let device: any MTLDevice
    private let gpu: _WebGPUDevice
    init(device: _WebGPUDevice) {
        self.device = device
        gpu = device
    }
    public func makeCommandBuffer() -> (any MTLCommandBuffer)? { _WebGPUCommandBuffer(device: gpu) }
}

public final class _WebGPUCommandBuffer: MTLCommandBuffer, @unchecked Sendable {
    public var label: String?
    public let device: any MTLDevice
    /// Completed only once the GPU is done and what it wrote is back. An app that looks has it brought
    /// back, as one with a handler does; for one that never looks nothing is copied.
    public var status: MTLCommandBufferStatus {
        if state == .scheduled, !isWatched {
            isWatched = true
            if isDone { collect() }
        }
        return state
    }
    private var state: MTLCommandBufferStatus = .notEnqueued
    /// Whether the GPU is done, and whether the app waits for that.
    private var isDone = false, isWatched = false
    public private(set) var error: (any Error)?
    let gpu: _WebGPUDevice
    var stream = _CommandStream()
    private var handlers: [@Sendable (any MTLCommandBuffer) -> Void] = []
    /// What the commands use, for its changes to go ahead of them.
    private var buffers: [_WebGPUBuffer] = []
    private var textures: [_WebGPUTexture] = []
    private var kept: [AnyObject] = []
    private var known: Set<ObjectIdentifier> = []
    private var written: [ObjectIdentifier: AnyObject] = [:]
    private var presents = false
    private var coming = 0

    init(device: _WebGPUDevice) {
        self.device = device
        gpu = device
    }

    func use(_ buffer: _WebGPUBuffer) { if known.insert(ObjectIdentifier(buffer)).inserted { buffers.append(buffer) } }
    func use(_ texture: _WebGPUTexture) { if known.insert(ObjectIdentifier(texture)).inserted { textures.append(texture) } }
    /// Holds what the page is told to use until the commit.
    func keep(_ object: AnyObject) { if known.insert(ObjectIdentifier(object)).inserted { kept.append(object) } }
    func writes(_ object: AnyObject) { written[ObjectIdentifier(object)] = object }

    public func makeRenderCommandEncoder(descriptor renderPassDescriptor: MTLRenderPassDescriptor) -> (any MTLRenderCommandEncoder)? {
        _WebGPURenderCommandEncoder(buffer: self, pass: renderPassDescriptor)
    }
    public func makeComputeCommandEncoder() -> (any MTLComputeCommandEncoder)? { _WebGPUComputeCommandEncoder(buffer: self) }
    public func makeBlitCommandEncoder() -> (any MTLBlitCommandEncoder)? { _WebGPUBlitCommandEncoder(buffer: self) }

    /// A canvas shows what was drawn in it when the page's task ends.
    public func present(_ drawable: any MTLDrawable) { presents = true }
    public func addCompletedHandler(_ block: @escaping @Sendable (any MTLCommandBuffer) -> Void) {
        if state == .completed || state == .error { return block(self) }
        handlers.append(block)
        if isDone, !isWatched {
            isWatched = true
            collect()
        }
    }

    public func commit() {
        guard state == .notEnqueued else { return }
        state = .committed
        // The changes go first: the GPU sees memory as it is when the buffer is committed.
        var uploads = _CommandStream()
        for buffer in buffers { buffer.upload(into: &uploads) }
        for texture in textures { texture.upload(into: &uploads) }
        for object in written.values {
            (object as? _WebGPUBuffer)?.writes += 1
            (object as? _WebGPUTexture)?.writes += 1
        }
        // Two blobs, so the commands' offsets stand as they were recorded.
        let token = gpu.identifier()
        gpu.waiting[token] = self
        if !uploads.operations.isEmpty { _ = gpu.runtime.submit!(JSTypedArray<Double>(uploads.operations), JSTypedArray<UInt8>(uploads.bytes), 0) }
        _ = gpu.runtime.submit!(JSTypedArray<Double>(stream.operations), JSTypedArray<UInt8>(stream.bytes), token)
        stream = _CommandStream()
        kept = []
        state = .scheduled
    }

    /// The GPU is done, or it failed.
    func finished(_ succeeded: Bool) {
        isDone = true
        guard succeeded else {
            state = .error
            error = NSError(domain: "MTLCommandBufferErrorDomain", code: 1, userInfo: [NSLocalizedDescriptionKey: "The GPU stopped before the command buffer finished."])
            run()
            return
        }
        if isWatched || !handlers.isEmpty || written.isEmpty {
            isWatched = true
            collect()
        } else {
            buffers = []
            textures = []
        }
    }

    /// What the GPU wrote comes back, then the handlers run.
    private func collect() {
        for object in written.values {
            if let buffer = object as? _WebGPUBuffer, buffer.isWrittenByGPU, buffer.storageMode != .private {
                coming += 1
                let written = buffer.writes
                read(0, buffer.id, buffer.capacity, 0, 0, 0) { [self] bytes in
                    bytes.withUnsafeBytes { buffer.receive($0, written: written) }
                    arrived()
                }
            }
            if let texture = object as? _WebGPUTexture, texture.isWrittenByGPU, texture.storageMode != .private, texture.storageMode != .memoryless, !texture.isDrawable, texture.sampleCount == 1, texture.textureType == .type2D {
                let each = _WebGPUTexture.bytes(texture.pixelFormat)
                guard each > 0, ![.depth24Unorm_stencil8, .depth32Float_stencil8, .stencil8].contains(texture.pixelFormat) else { continue }
                guard !presents || texture.isWantedWithFrames else { texture.leave(); continue }
                coming += 1
                let written = texture.writes
                read(1, texture.id, 0, texture.width, texture.height, each) { [self] bytes in
                    texture.receive(bytes, written: written)
                    arrived()
                }
            }
        }
        if coming == 0 { run() }
    }

    private func arrived() {
        coming -= 1
        if coming == 0 { run() }
    }

    private func run() {
        if state != .error { state = .completed }
        written = [:]
        buffers = []
        textures = []
        let handlers = handlers
        self.handlers = []
        for handler in handlers { handler(self) }
    }

    private func read(_ kind: Int, _ id: Int, _ length: Int, _ width: Int, _ height: Int, _ each: Int, then: @escaping ([UInt8]) -> Void) {
        let received = JSOneshotClosure { arguments in
            if let array = arguments.first?.object { then(JSTypedArray<UInt8>(unsafelyWrapping: array).withUnsafeBytes { Array($0) }) } else { then([]) }
            return .undefined
        }
        let arguments: [any ConvertibleToJSValue] = [kind, id, 0, length, 0, 0, 0, width, height, each, received]
        _ = gpu.runtime.read.function!(this: gpu.runtime, arguments: arguments)
    }

    /// A page can't wait for the GPU: its answer only comes once the page's task ends.
    public func waitUntilCompleted() {
        gpu.say("waitUntilCompleted() can't wait in a page: what the GPU writes is there in a completed handler (addCompletedHandler)")
    }
}

// MARK: - Render

public final class _WebGPURenderCommandEncoder: MTLRenderCommandEncoder {
    public var label: String?
    public var device: any MTLDevice { buffer.device }
    let buffer: _WebGPUCommandBuffer
    private var hasEnded = false

    init(buffer: _WebGPUCommandBuffer, pass: MTLRenderPassDescriptor) {
        self.buffer = buffer
        func id(_ texture: (any MTLTexture)?) -> Int {
            guard let texture = texture as? _WebGPUTexture else { return 0 }
            buffer.use(texture)
            buffer.writes(texture)
            return texture.id
        }
        // The attachments up to the last with a texture; a hole in between is said as 0.
        let last = (0..<8).last { pass.colorAttachments[$0].texture != nil } ?? -1
        buffer.stream.add(10, last + 1)
        for index in 0..<max(0, last + 1) {
            let color = pass.colorAttachments[index]!
            buffer.stream.add(id(color.texture), color.level, color.slice, Int(color.loadAction.rawValue), Int(color.storeAction.rawValue))
            buffer.stream.operations += [color.clearColor.red, color.clearColor.green, color.clearColor.blue, color.clearColor.alpha]
            buffer.stream.add(id(color.resolveTexture), 0, 0)
        }
        let depth = pass.depthAttachment!, stencil = pass.stencilAttachment!
        let first: MTLRenderPassAttachmentDescriptor = depth.texture != nil ? depth : stencil
        buffer.stream.add(id(first.texture), first.level, first.slice, Int(depth.loadAction.rawValue), Int(depth.storeAction.rawValue))
        buffer.stream.operations.append(depth.clearDepth)
        buffer.stream.add(Int(stencil.loadAction.rawValue), Int(stencil.storeAction.rawValue), Int(stencil.clearStencil))
    }

    public func endEncoding() {
        guard !hasEnded else { return }
        hasEnded = true
        buffer.stream.add(12)
    }

    public func setRenderPipelineState(_ pipelineState: any MTLRenderPipelineState) {
        guard let state = pipelineState as? _WebGPURenderPipelineState else { return }
        buffer.keep(state)
        buffer.stream.add(20, state.id)
    }
    public func setDepthStencilState(_ depthStencilState: (any MTLDepthStencilState)?) {
        if let state = depthStencilState as? _WebGPUDepthStencilState { buffer.keep(state); buffer.stream.add(21, state.id) } else { buffer.stream.add(21, 0) }
    }
    public func setCullMode(_ cullMode: MTLCullMode) { buffer.stream.add(22, Int(cullMode.rawValue)) }
    public func setFrontFacing(_ frontFacingWinding: MTLWinding) { buffer.stream.add(23, Int(frontFacingWinding.rawValue)) }
    public func setTriangleFillMode(_ fillMode: MTLTriangleFillMode) { if fillMode == .lines { buffer.gpu.say("triangles as lines (setTriangleFillMode(.lines)) have no WebGPU form; they are filled") } }
    public func setViewport(_ viewport: MTLViewport) {
        buffer.stream.add(24)
        buffer.stream.operations += [viewport.originX, viewport.originY, viewport.width, viewport.height, viewport.znear, viewport.zfar]
    }
    public func setScissorRect(_ rect: MTLScissorRect) { buffer.stream.add(25, rect.x, rect.y, rect.width, rect.height) }

    func set(_ stage: Int, _ target: (any MTLBuffer)?, _ offset: Int, _ index: Int) { buffer.bind(stage, target, offset, index) }
    func set(_ stage: Int, _ bytes: UnsafeRawPointer, _ length: Int, _ index: Int) { buffer.stream.add(31, stage, index, buffer.stream.keep(bytes, length), length) }
    func set(_ stage: Int, _ texture: (any MTLTexture)?, _ index: Int) { buffer.bind(stage, texture, index) }
    func set(_ stage: Int, _ sampler: (any MTLSamplerState)?, _ index: Int) { buffer.bind(stage, sampler, index) }

    public func setVertexBuffer(_ buffer: (any MTLBuffer)?, offset: Int, index: Int) { set(0, buffer, offset, index) }
    public func setVertexBytes(_ bytes: UnsafeRawPointer, length: Int, index: Int) { set(0, bytes, length, index) }
    public func setVertexTexture(_ texture: (any MTLTexture)?, index: Int) { set(0, texture, index) }
    public func setFragmentBuffer(_ buffer: (any MTLBuffer)?, offset: Int, index: Int) { set(1, buffer, offset, index) }
    public func setFragmentBytes(_ bytes: UnsafeRawPointer, length: Int, index: Int) { set(1, bytes, length, index) }
    public func setFragmentTexture(_ texture: (any MTLTexture)?, index: Int) { set(1, texture, index) }
    public func setFragmentSamplerState(_ sampler: (any MTLSamplerState)?, index: Int) { set(1, sampler, index) }

    func draw(_ primitive: MTLPrimitiveType, _ first: Int, _ count: Int, _ instances: Int, _ base: Int) {
        guard count > 0, instances > 0 else { return }
        buffer.stream.add(40, Int(primitive.rawValue), first, count, instances, base)
    }
    func drawIndexed(_ primitive: MTLPrimitiveType, _ count: Int, _ type: MTLIndexType, _ indices: any MTLBuffer, _ offset: Int, _ instances: Int, _ vertex: Int, _ base: Int) {
        guard count > 0, instances > 0, let indices = indices as? _WebGPUBuffer else { return }
        buffer.use(indices)
        buffer.stream.add(41, Int(primitive.rawValue), count, Int(type.rawValue), indices.id, offset, instances, vertex, base)
    }

    public func drawPrimitives(type primitiveType: MTLPrimitiveType, vertexStart: Int, vertexCount: Int) { draw(primitiveType, vertexStart, vertexCount, 1, 0) }
    public func drawPrimitives(type primitiveType: MTLPrimitiveType, vertexStart: Int, vertexCount: Int, instanceCount: Int) { draw(primitiveType, vertexStart, vertexCount, instanceCount, 0) }
    public func drawIndexedPrimitives(type primitiveType: MTLPrimitiveType, indexCount: Int, indexType: MTLIndexType, indexBuffer: any MTLBuffer, indexBufferOffset: Int) {
        drawIndexed(primitiveType, indexCount, indexType, indexBuffer, indexBufferOffset, 1, 0, 0)
    }
}

extension _WebGPUCommandBuffer {
    func bind(_ stage: Int, _ target: (any MTLBuffer)?, _ offset: Int, _ index: Int) {
        guard let target = target as? _WebGPUBuffer else { stream.add(30, stage, index, 0, 0); return }
        use(target)
        stream.add(30, stage, index, target.id, offset)
    }
    func bind(_ stage: Int, _ texture: (any MTLTexture)?, _ index: Int) {
        guard let texture = texture as? _WebGPUTexture else { stream.add(32, stage, index, 0); return }
        use(texture)
        stream.add(32, stage, index, texture.id)
    }
    func bind(_ stage: Int, _ sampler: (any MTLSamplerState)?, _ index: Int) {
        guard let sampler = sampler as? _WebGPUSamplerState else { stream.add(33, stage, index, 0); return }
        keep(sampler)
        stream.add(33, stage, index, sampler.id)
    }
}

// MARK: - Compute

public final class _WebGPUComputeCommandEncoder: MTLComputeCommandEncoder {
    public var label: String?
    public var device: any MTLDevice { buffer.device }
    let buffer: _WebGPUCommandBuffer
    private var hasEnded = false
    private var state: _WebGPUComputePipelineState?
    private var bound: [Int: _WebGPUBuffer] = [:]
    private var images: [Int: _WebGPUTexture] = [:]

    init(buffer: _WebGPUCommandBuffer) {
        self.buffer = buffer
        buffer.stream.add(11)
    }
    public func endEncoding() {
        guard !hasEnded else { return }
        hasEnded = true
        buffer.stream.add(12)
    }
    public func setComputePipelineState(_ state: any MTLComputePipelineState) {
        guard let state = state as? _WebGPUComputePipelineState else { return }
        self.state = state
        buffer.keep(state)
        buffer.stream.add(20, state.id)
    }
    public func setBuffer(_ target: (any MTLBuffer)?, offset: Int, index: Int) {
        bound[index] = target as? _WebGPUBuffer
        buffer.bind(2, target, offset, index)
    }
    public func setBytes(_ bytes: UnsafeRawPointer, length: Int, index: Int) {
        bound[index] = nil
        buffer.stream.add(31, 2, index, buffer.stream.keep(bytes, length), length)
    }
    public func setTexture(_ texture: (any MTLTexture)?, index: Int) {
        images[index] = texture as? _WebGPUTexture
        buffer.bind(2, texture, index)
    }
    func setSampler(_ sampler: (any MTLSamplerState)?, _ index: Int) { buffer.bind(2, sampler, index) }
    func setThreadgroupMemory(_ length: Int, _ index: Int) { buffer.stream.add(34, index, length) }

    private func dispatch(_ countsThreads: Bool, _ grid: MTLSize, _ group: MTLSize) {
        guard let state, grid.width > 0, grid.height > 0, grid.depth > 0 else { return }
        for index in state.writes { if let one = bound[index] { buffer.writes(one) } }
        for index in state.writtenTextures { if let one = images[index] { buffer.writes(one) } }
        buffer.stream.add(50, countsThreads ? 1 : 0, grid.width, grid.height, grid.depth, max(1, group.width), max(1, group.height), max(1, group.depth))
    }
    public func dispatchThreadgroups(_ threadgroupsPerGrid: MTLSize, threadsPerThreadgroup: MTLSize) { dispatch(false, threadgroupsPerGrid, threadsPerThreadgroup) }
    public func dispatchThreads(_ threadsPerGrid: MTLSize, threadsPerThreadgroup: MTLSize) { dispatch(true, threadsPerGrid, threadsPerThreadgroup) }
}

// MARK: - Copies

public final class _WebGPUBlitCommandEncoder: MTLBlitCommandEncoder {
    public var label: String?
    public var device: any MTLDevice { buffer.device }
    let buffer: _WebGPUCommandBuffer
    init(buffer: _WebGPUCommandBuffer) { self.buffer = buffer }
    public func endEncoding() {}
    public func copy(from sourceBuffer: any MTLBuffer, sourceOffset: Int, to destinationBuffer: any MTLBuffer, destinationOffset: Int, size: Int) {
        guard let source = sourceBuffer as? _WebGPUBuffer, let destination = destinationBuffer as? _WebGPUBuffer, size > 0 else { return }
        buffer.use(source)
        buffer.use(destination)
        buffer.writes(destination)
        buffer.stream.add(60, source.id, sourceOffset, destination.id, destinationOffset, size)
    }
    public func generateMipmaps(for texture: any MTLTexture) {
        guard let texture = texture as? _WebGPUTexture else { return }
        buffer.use(texture)
        buffer.stream.add(61, texture.id)
    }
    /// Texture to texture, a region of a level.
    func copy(_ source: any MTLTexture, _ slice: Int, _ level: Int, _ origin: MTLOrigin, _ size: MTLSize, _ destination: any MTLTexture, _ toSlice: Int, _ toLevel: Int, _ to: MTLOrigin) {
        guard let source = source as? _WebGPUTexture, let destination = destination as? _WebGPUTexture else { return }
        buffer.use(source)
        buffer.use(destination)
        buffer.writes(destination)
        buffer.stream.add(62, source.id, slice, level, origin.x, origin.y, origin.z, size.width, size.height, max(1, size.depth), destination.id, toSlice, toLevel, to.x, to.y, to.z)
    }
    func fill(_ target: any MTLBuffer, _ range: Range<Int>, _ value: UInt8) {
        guard let target = target as? _WebGPUBuffer else { return }
        buffer.use(target)
        buffer.writes(target)
        buffer.stream.add(63, target.id, range.lowerBound, range.count, Int(value))
    }
}
#endif
