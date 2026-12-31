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

/// The types of function constants (`MTLDataType`'s own numbers).
public enum MTLDataType: UInt, Sendable {
    case none = 0, float = 3, float2, float3, float4, half = 16, half2, half3, half4, int = 29, int2, int3, int4, uint = 33, uint2, uint3, uint4
    case short = 37, short2, short3, short4, ushort = 41, ushort2, ushort3, ushort4, bool = 53, bool2, bool3, bool4
}

/// Values for a function's constants, kept as Metal's compiler reads them.
public final class MTLFunctionConstantValues {
    var values: [String: String] = [:]
    public init() {}
    public func reset() { values = [:] }
    public func setConstantValue(_ value: UnsafeRawPointer, type: MTLDataType, index: Int) { values[String(index)] = Self.text(value, type) }
    public func setConstantValue(_ value: UnsafeRawPointer, type: MTLDataType, withName name: String) { values[name] = Self.text(value, type) }
    public func setConstantValues(_ values: UnsafeRawPointer, type: MTLDataType, range: Range<Int>) {
        let stride = Self.shape(type).map { $0.bytes * ($0.count == 3 ? 4 : $0.count) } ?? 0
        for (n, index) in range.enumerated() { self.values[String(index)] = Self.text(values + n * stride, type) }
    }

    private static func shape(_ type: MTLDataType) -> (name: String, bytes: Int, count: Int)? {
        for (name, bytes, first) in [("float", 4, 3), ("half", 2, 16), ("int", 4, 29), ("uint", 4, 33), ("short", 2, 37), ("ushort", 2, 41), ("bool", 1, 53)] as [(String, Int, UInt)] where (first..<first + 4).contains(type.rawValue) {
            return (name, bytes, Int(type.rawValue - first) + 1)
        }
        return nil
    }

    static func text(_ value: UnsafeRawPointer, _ type: MTLDataType) -> String {
        guard let (name, bytes, count) = shape(type) else { return "0" }
        let parts = (0..<count).map { n -> String in
            let at = value + n * bytes
            switch name {
            case "float": return "\(at.loadUnaligned(as: Float.self))"
            case "half":
                // By hand: a half as a float.
                let bits = Int(at.loadUnaligned(as: UInt16.self)), power = bits >> 10 & 31, rest = Float(bits & 1023) / 1024
                var number = power == 0 ? rest / 16384 : 1 + rest
                if power > 0 { for _ in 0..<abs(power - 15) { number = power > 15 ? number * 2 : number / 2 } }
                return "\(bits >> 15 == 0 ? number : -number)"
            case "int": return "\(at.loadUnaligned(as: Int32.self))"
            case "uint": return "\(at.loadUnaligned(as: UInt32.self))u"
            case "short": return "\(at.loadUnaligned(as: Int16.self))"
            case "ushort": return "\(at.loadUnaligned(as: UInt16.self))"
            default: return at.load(as: UInt8.self) == 0 ? "false" : "true"
            }
        }
        return count == 1 ? parts[0] : "\(name)\(count)(\(parts.joined(separator: ", ")))"
    }
}

extension MTLLibrary {
    /// The function with its constants given: the file is read again with them.
    public func makeFunction(name: String, constantValues: MTLFunctionConstantValues) throws -> any MTLFunction {
        guard let library = self as? _WebGPULibrary, let made = library.makeFunction(name: name, constants: constantValues.values) else { throw MTLLibraryError(.functionNotFound) }
        return made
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
