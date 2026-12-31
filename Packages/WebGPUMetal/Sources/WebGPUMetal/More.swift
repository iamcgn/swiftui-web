// Calls Metal has that WebMetal's protocols don't declare yet, as extensions, so an app's code
// that makes them compiles and draws. On another device (WebGL2's) they do nothing.
#if os(WASI)
import WebMetal
import WebFoundation

extension MTLDevice {
    public func makeBuffer(length: Int) -> (any MTLBuffer)? { makeBuffer(length: length, options: []) }
    public func makeBuffer(bytes pointer: UnsafeRawPointer, length: Int) -> (any MTLBuffer)? { makeBuffer(bytes: pointer, length: length, options: []) }
    public func makeRenderPipelineState(descriptor: MTLRenderPipelineDescriptor, completionHandler: @escaping @Sendable ((any MTLRenderPipelineState)?, (any Error)?) -> Void) {
        do { completionHandler(try makeRenderPipelineState(descriptor: descriptor), nil) } catch { completionHandler(nil, error) }
    }
    public func makeComputePipelineState(function: any MTLFunction, completionHandler: @escaping @Sendable ((any MTLComputePipelineState)?, (any Error)?) -> Void) {
        do { completionHandler(try makeComputePipelineState(function: function), nil) } catch { completionHandler(nil, error) }
    }
}

extension MTLCommandBuffer {
    public func enqueue() {}
    public func waitUntilScheduled() {}
    public func addScheduledHandler(_ block: @escaping @Sendable (any MTLCommandBuffer) -> Void) { block(self) }
    public func pushDebugGroup(_ string: String) {}
    public func popDebugGroup() {}
    /// Runs when the GPU is done, for `await`.
    public func completed() async {
        await withCheckedContinuation { continuation in addCompletedHandler { _ in continuation.resume() } }
    }
}

extension MTLCommandEncoder {
    public func pushDebugGroup(_ string: String) {}
    public func popDebugGroup() {}
    public func insertDebugSignpost(_ string: String) {}
}

extension MTLRenderCommandEncoder {
    private var gpu: _WebGPURenderCommandEncoder? { self as? _WebGPURenderCommandEncoder }
    public func setVertexSamplerState(_ sampler: (any MTLSamplerState)?, index: Int) { gpu?.set(0, sampler, index) }
    public func setFragmentTextures(_ textures: [(any MTLTexture)?], range: Range<Int>) { for (texture, index) in zip(textures, range) { setFragmentTexture(texture, index: index) } }
    public func setVertexTextures(_ textures: [(any MTLTexture)?], range: Range<Int>) { for (texture, index) in zip(textures, range) { setVertexTexture(texture, index: index) } }
    public func setVertexBuffers(_ buffers: [(any MTLBuffer)?], offsets: [Int], range: Range<Int>) { for (n, index) in range.enumerated() { setVertexBuffer(buffers[n], offset: offsets[n], index: index) } }
    public func setFragmentBuffers(_ buffers: [(any MTLBuffer)?], offsets: [Int], range: Range<Int>) { for (n, index) in range.enumerated() { setFragmentBuffer(buffers[n], offset: offsets[n], index: index) } }
    public func setFragmentSamplerStates(_ samplers: [(any MTLSamplerState)?], range: Range<Int>) { for (sampler, index) in zip(samplers, range) { setFragmentSamplerState(sampler, index: index) } }
    public func setBlendColor(red: Float, green: Float, blue: Float, alpha: Float) {
        gpu?.buffer.stream.add(26)
        gpu?.buffer.stream.operations += [Double(red), Double(green), Double(blue), Double(alpha)]
    }
    public func setStencilReferenceValue(_ referenceValue: UInt32) { gpu?.buffer.stream.add(27, Int(referenceValue)) }
    public func setDepthBias(_ depthBias: Float, slopeScale: Float, clamp: Float) {
        gpu?.buffer.stream.add(28)
        gpu?.buffer.stream.operations += [Double(depthBias), Double(slopeScale), Double(clamp)]
    }
    public func drawPrimitives(type primitiveType: MTLPrimitiveType, vertexStart: Int, vertexCount: Int, instanceCount: Int, baseInstance: Int) {
        if let gpu { gpu.draw(primitiveType, vertexStart, vertexCount, instanceCount, baseInstance) } else { drawPrimitives(type: primitiveType, vertexStart: vertexStart, vertexCount: vertexCount, instanceCount: instanceCount) }
    }
    public func drawIndexedPrimitives(type primitiveType: MTLPrimitiveType, indexCount: Int, indexType: MTLIndexType, indexBuffer: any MTLBuffer, indexBufferOffset: Int, instanceCount: Int) {
        gpu?.drawIndexed(primitiveType, indexCount, indexType, indexBuffer, indexBufferOffset, instanceCount, 0, 0)
    }
    public func drawIndexedPrimitives(type primitiveType: MTLPrimitiveType, indexCount: Int, indexType: MTLIndexType, indexBuffer: any MTLBuffer, indexBufferOffset: Int, instanceCount: Int, baseVertex: Int, baseInstance: Int) {
        gpu?.drawIndexed(primitiveType, indexCount, indexType, indexBuffer, indexBufferOffset, instanceCount, baseVertex, baseInstance)
    }
    public func drawPrimitives(type primitiveType: MTLPrimitiveType, indirectBuffer: any MTLBuffer, indirectBufferOffset: Int) {
        guard let gpu, let indirect = indirectBuffer as? _WebGPUBuffer else { return }
        gpu.buffer.use(indirect)
        gpu.buffer.stream.add(42, Int(primitiveType.rawValue), indirect.id, indirectBufferOffset, -1, 0, 0)
    }
}

extension MTLComputeCommandEncoder {
    public func setSamplerState(_ sampler: (any MTLSamplerState)?, index: Int) { (self as? _WebGPUComputeCommandEncoder)?.setSampler(sampler, index) }
    public func setThreadgroupMemoryLength(_ length: Int, index: Int) { (self as? _WebGPUComputeCommandEncoder)?.setThreadgroupMemory(length, index) }
    public func setTextures(_ textures: [(any MTLTexture)?], range: Range<Int>) { for (texture, index) in zip(textures, range) { setTexture(texture, index: index) } }
    public func setBuffers(_ buffers: [(any MTLBuffer)?], offsets: [Int], range: Range<Int>) { for (n, index) in range.enumerated() { setBuffer(buffers[n], offset: offsets[n], index: index) } }
}

extension MTLBlitCommandEncoder {
    public func copy(from sourceTexture: any MTLTexture, sourceSlice: Int, sourceLevel: Int, sourceOrigin: MTLOrigin, sourceSize: MTLSize, to destinationTexture: any MTLTexture, destinationSlice: Int, destinationLevel: Int, destinationOrigin: MTLOrigin) {
        (self as? _WebGPUBlitCommandEncoder)?.copy(sourceTexture, sourceSlice, sourceLevel, sourceOrigin, sourceSize, destinationTexture, destinationSlice, destinationLevel, destinationOrigin)
    }
    public func copy(from sourceTexture: any MTLTexture, to destinationTexture: any MTLTexture) {
        copy(from: sourceTexture, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(), sourceSize: MTLSizeMake(sourceTexture.width, sourceTexture.height, 1), to: destinationTexture, destinationSlice: 0, destinationLevel: 0, destinationOrigin: MTLOrigin())
    }
    public func fill(buffer: any MTLBuffer, range: Range<Int>, value: UInt8) { (self as? _WebGPUBlitCommandEncoder)?.fill(buffer, range, value) }
    public func synchronize(resource: any MTLResource) {}
}

#endif
