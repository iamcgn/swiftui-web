// Metal on the page's WebGPU device: the device, its resources and its shader libraries, behind
// WebMetal's protocols. Everything lives in Swift until a command buffer is committed; then the
// bytes the GPU hasn't had go to the page with the commands, and Runtime/metal.js replays them.
//
// Metal's buffers are memory both sides see. Here the app's side is a block of wasm memory and
// the GPU's is a copy: a commit sends what the app changed since the last one, found by comparing
// (an app writes through `contents()` without saying so). What the GPU writes comes back before a
// command buffer's completed handlers run, since a page can't wait in `waitUntilCompleted()`.
#if os(WASI)
import JavaScriptKit
import MSLCompiler
import WASILibc
@_exported import WebMetal
import WebFoundation

public final class _WebGPUDevice: MTLDevice, @unchecked Sendable {
    /// The page's device, or nil without WebGPU; the page asked for it before the app started
    /// (Runtime/boot.js).
    public nonisolated(unsafe) static let shared: _WebGPUDevice? = _WebGPUDevice()

    private var defaultLibrary: _WebGPULibrary??
    /// Metal sources for `makeDefaultLibrary()`, with the headers they include.
    public nonisolated(unsafe) static var defaultLibrarySources: [String] = []
    public nonisolated(unsafe) static var defaultLibraryHeaders: [String: String] = [:]

    public let name: String
    public let registryID: UInt64 = 1
    public let maxThreadsPerThreadgroup: MTLSize
    public let maxBufferLength: Int
    public let hasUnifiedMemory = true
    public let recommendedMaxWorkingSetSize: UInt64 = 1 << 30
    let maxThreadsTotal: Int
    let runtime: JSObject
    private var done: JSClosure?
    private var nextIdentifier = 0
    /// Command buffers whose completed handlers wait for the GPU, by token.
    var waiting: [Int: _WebGPUCommandBuffer] = [:]
    private var said: Set<String> = []

    private init?() {
        guard let boot = JSObject.global.__swiftuiwebGPU.object, let gpu = boot.device.object else { return nil }
        if JSObject.global.__swiftuiwebMetal.isUndefined { Self.run(_MetalScripts.metal) }
        guard let runtime = JSObject.global.__swiftuiwebMetal.object, let limits = gpu.limits.object else { return nil }
        self.runtime = runtime
        _ShaderFile.open = { try _ShaderFile(MSLCompiler(source: $0, headers: $1, defines: $2)) }
        name = boot.name.string ?? "WebGPU"
        func limit(_ name: String, _ usual: Int) -> Int { limits[name].number.map { Int(min($0, 1_073_741_824.0)) } ?? usual }   // a page's number can be past a 32-bit Int
        maxThreadsPerThreadgroup = MTLSize(width: limit("maxComputeWorkgroupSizeX", 256), height: limit("maxComputeWorkgroupSizeY", 256), depth: limit("maxComputeWorkgroupSizeZ", 64))
        maxThreadsTotal = limit("maxComputeInvocationsPerWorkgroup", 256)
        maxBufferLength = min(limit("maxBufferSize", 256 << 20), 1 << 30)
        let done = JSClosure { [weak self] arguments in
            if let token = arguments.first?.number { self?.waiting.removeValue(forKey: Int(token))?.finished(arguments.count > 1 && arguments[1].boolean == true) }
            return .undefined
        }
        self.done = done
        runtime.done = .object(done)
    }

    public static func run(_ code: String) {
        let document = JSObject.global.document.object!
        let script = document.createElement!("script").object!
        script.textContent = .string(code)
        _ = document.head.object!.appendChild!(script)
    }

    public func identifier() -> Int {
        nextIdentifier += 1
        return nextIdentifier
    }

    /// Something the app asked for that WebGPU can't do, said once on the console.
    func say(_ text: String) { if said.insert(text).inserted { print("Metal on WebGPU: \(text)") } }

    func release(_ kind: Int, _ id: Int) { _ = runtime.release!(kind, id) }

    static func json(_ object: Any) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: object) else { return "{}" }
        return String(data: data, encoding: .utf8) ?? "{}"
    }

    public func supportsFamily(_ gpuFamily: MTLGPUFamily) -> Bool { [.common1, .common2].contains(gpuFamily) }
    public func supportsTextureSampleCount(_ sampleCount: Int) -> Bool { sampleCount == 1 || sampleCount == 4 }
    func supports(_ format: MTLPixelFormat) -> Bool { runtime.supportsFormat!(Int(format.rawValue)).boolean == true }

    public func makeCommandQueue() -> (any MTLCommandQueue)? { _WebGPUCommandQueue(device: self) }
    public func makeCommandQueue(maxCommandBufferCount: Int) -> (any MTLCommandQueue)? { _WebGPUCommandQueue(device: self) }

    public func makeBuffer(length: Int, options: MTLResourceOptions) -> (any MTLBuffer)? {
        guard length > 0, length <= maxBufferLength else { return nil }
        return _WebGPUBuffer(device: self, length: length, options: options)
    }
    public func makeBuffer(bytes pointer: UnsafeRawPointer, length: Int, options: MTLResourceOptions) -> (any MTLBuffer)? {
        guard length > 0, length <= maxBufferLength else { return nil }
        let buffer = _WebGPUBuffer(device: self, length: length, options: options)
        buffer.storage.copyMemory(from: pointer, byteCount: length)
        return buffer
    }

    public func makeTexture(descriptor: MTLTextureDescriptor) -> (any MTLTexture)? {
        guard _WebGPUTexture.bytes(descriptor.pixelFormat) > 0, supports(descriptor.pixelFormat), descriptor.width > 0, descriptor.height > 0,
              _WebGPUTexture.dimension(descriptor.textureType) != nil else {
            say("no texture of \(descriptor.pixelFormat) as \(descriptor.textureType)")
            return nil
        }
        return _WebGPUTexture(device: self, descriptor: descriptor)
    }

    public func makeSamplerState(descriptor: MTLSamplerDescriptor) -> (any MTLSamplerState)? { _WebGPUSamplerState(device: self, descriptor: descriptor) }
    public func makeDepthStencilState(descriptor: MTLDepthStencilDescriptor) -> (any MTLDepthStencilState)? { _WebGPUDepthStencilState(device: self, descriptor: descriptor) }

    // MARK: Libraries

    /// The app's `.metal` files, which the build copies beside the assets under `metal/`
    /// (scripts/build-wasm.sh), compiled once.
    public func makeDefaultLibrary() -> (any MTLLibrary)? {
        if let defaultLibrary { return defaultLibrary }
        let sources = Self.defaultLibrarySources + bundled("metal").map(\.text)
        let headers = Self.defaultLibraryHeaders.merging(["h", "hpp", "metal"].flatMap(bundled).map { ($0.name, $0.text) }) { given, _ in given }
        let library = sources.isEmpty ? nil : try? _WebGPULibrary(device: self, sources: sources, headers: headers, defines: [:])
        defaultLibrary = .some(library)
        return library
    }
    private func bundled(_ type: String) -> [(name: String, text: String)] {
        Bundle.main.paths(forResourcesOfType: type, inDirectory: "metal").compactMap { path in
            guard let url = URL(string: path), let data = try? Data(contentsOf: url), let text = String(data: data, encoding: .utf8) else { return nil }
            return (url.lastPathComponent, text)
        }
    }
    public func makeDefaultLibrary(bundle: Bundle) throws -> any MTLLibrary {
        guard let library = makeDefaultLibrary() else { throw MTLLibraryError(.fileNotFound) }
        return library
    }
    public func makeLibrary(source: String, options: MTLCompileOptions?) throws -> any MTLLibrary {
        var defines: [String: String] = [:]
        for (name, value) in options?.preprocessorMacros ?? [:] { defines[name] = "\(value)" }
        return try _WebGPULibrary(device: self, sources: [source], headers: Self.defaultLibraryHeaders, defines: defines)
    }
    public func makeLibrary(URL url: URL) throws -> any MTLLibrary {
        guard let data = try? Data(contentsOf: url), let source = String(data: data, encoding: .utf8) else { throw MTLLibraryError(.fileNotFound) }
        return try makeLibrary(source: source, options: nil)
    }

    public func makeRenderPipelineState(descriptor: MTLRenderPipelineDescriptor) throws -> any MTLRenderPipelineState {
        guard let vertex = descriptor.vertexFunction as? _WebGPUFunction, vertex.functionType == .vertex else { throw MTLLibraryError(.functionNotFound) }
        let fragment = descriptor.fragmentFunction as? _WebGPUFunction
        if descriptor.fragmentFunction != nil, fragment?.functionType != .fragment { throw MTLLibraryError(.functionNotFound) }
        do {
            let (first, second) = try vertex.file.pipeline(vertex.name, fragment?.name, fragment?.file)
            return try _WebGPURenderPipelineState(device: self, descriptor: descriptor, vertex: first, fragment: second)
        } catch {
            print("Metal library: \(vertex.name)\(fragment.map { " with " + $0.name } ?? "") can't be drawn with: \(error)")
            throw MTLLibraryError(.compileFailure)
        }
    }

    public func makeComputePipelineState(function computeFunction: any MTLFunction) throws -> any MTLComputePipelineState {
        guard let kernel = computeFunction as? _WebGPUFunction, kernel.functionType == .kernel else { throw MTLLibraryError(.functionNotFound) }
        do {
            return _WebGPUComputePipelineState(device: self, label: kernel.label, kernel: try kernel.file.kernel(kernel.name))
        } catch {
            print("Metal library: \(kernel.name) can't be run: \(error)")
            throw MTLLibraryError(.compileFailure)
        }
    }
}

/// What the page runs for the element a view or a layer draws in, and that element's state.
public var _metalViewScript: String { _MetalScripts.view }
public func _metalViewState(_ state: [String: Any]) -> String { _WebGPUDevice.json(state) }

// MARK: - Buffers

public final class _WebGPUBuffer: MTLBuffer, @unchecked Sendable {
    public var label: String?
    public let device: any MTLDevice
    public let length: Int
    public let storageMode: MTLStorageMode
    public let cpuCacheMode: MTLCPUCacheMode
    public var allocatedSize: Int { length }
    let id: Int
    let gpu: _WebGPUDevice
    let storage: UnsafeMutableRawPointer
    /// The bytes as the GPU last had them from here, kept once the app has the pointer.
    private var sent: UnsafeMutableRawPointer?
    private var isMade = false
    private var isShared = false
    /// The commits whose commands write it, and how many of them the app's memory has.
    var writes = 0, seen = 0
    /// Whether a shader or a copy wrote it since its bytes last came back.
    var isWrittenByGPU: Bool { writes > seen }
    /// The storage, rounded up to whole words.
    let capacity: Int
    private static let page = 4096

    init(device: _WebGPUDevice, length: Int, options: MTLResourceOptions) {
        self.device = device
        gpu = device
        self.length = length
        capacity = (length + 15) / 16 * 16
        id = device.identifier()
        storageMode = MTLStorageMode(rawValue: (options.rawValue >> 4) & 0xf) ?? .shared
        cpuCacheMode = options.contains(.cpuCacheModeWriteCombined) ? .writeCombined : .defaultCache
        storage = .allocate(byteCount: capacity, alignment: 16)
        storage.initializeMemory(as: UInt8.self, repeating: 0, count: capacity)
    }

    deinit {
        storage.deallocate()
        sent?.deallocate()
        if isMade { gpu.release(0, id) }
    }

    public func contents() -> UnsafeMutableRawPointer {
        isShared = true
        return storage
    }
    public func didModifyRange(_ range: Range<Int>) {}

    /// Adds what the GPU's copy lacks to a commit.
    func upload(into stream: inout _CommandStream) {
        if !isMade {
            isMade = true
            stream.upload(self, 0..<capacity)
            remember()
            return
        }
        // Until the app has asked for the memory it can't have changed.
        guard isShared else { return }
        guard let sent else {
            stream.upload(self, 0..<capacity)
            remember()
            return
        }
        var start = 0
        var changed: Range<Int>?
        while start < capacity {
            let end = min(start + Self.page, capacity)
            if memcmp(storage + start, sent + start, end - start) != 0 {
                changed = (changed?.lowerBound ?? start)..<end
            } else if let range = changed, start - range.upperBound >= Self.page * 4 {
                stream.upload(self, range)
                memcpy(sent + range.lowerBound, storage + range.lowerBound, range.count)
                changed = nil
            }
            start = end
        }
        if let range = changed {
            stream.upload(self, range)
            memcpy(sent + range.lowerBound, storage + range.lowerBound, range.count)
        }
    }

    private func remember() {
        guard isShared else { return }
        if sent == nil { sent = .allocate(byteCount: capacity, alignment: 16) }
        memcpy(sent!, storage, capacity)
    }

    /// The GPU's bytes, back in the app's memory, as the first `written` commits left them.
    func receive(_ bytes: UnsafeRawBufferPointer, written: Int) {
        guard let base = bytes.baseAddress else { return }
        let count = min(bytes.count, length)
        memcpy(storage, base, count)
        if let sent { memcpy(sent, base, count) }
        seen = max(seen, written)
    }
}

// MARK: - Textures

public final class _WebGPUTexture: MTLTexture, @unchecked Sendable {
    public var label: String?
    public let device: any MTLDevice
    public let textureType: MTLTextureType
    public let pixelFormat: MTLPixelFormat
    public internal(set) var width: Int
    public internal(set) var height: Int
    public let depth: Int
    public let mipmapLevelCount: Int
    public let arrayLength: Int
    public let sampleCount: Int
    public let usage: MTLTextureUsage
    public let storageMode: MTLStorageMode
    public var cpuCacheMode: MTLCPUCacheMode { .defaultCache }
    public var allocatedSize: Int { width * height * depth * layers * Self.bytes(pixelFormat) * sampleCount }
    public let id: Int
    let gpu: _WebGPUDevice
    /// Whether it's a view's canvas, which the page makes.
    let isDrawable: Bool
    var layers: Int { textureType == .typeCube ? 6 : textureType == .typeCubeArray ? 6 * arrayLength : arrayLength }
    /// Pixels the app set since the last commit.
    struct Change { var level: Int, slice: Int, region: MTLRegion, bytesPerRow: Int, bytes: [UInt8] }
    var changes: [Change] = []
    /// The first level's pixels as they last came back, for `getBytes`.
    private var readBack: [Int: [UInt8]] = [:]
    var writes = 0, seen = 0
    var isWrittenByGPU: Bool { writes > seen }
    /// Whether the app has read pixels, and whether any have come back. A texture that frames on
    /// screen draw into is shared by default and mostly never read, so after the first time only
    /// one the app does read comes back with them.
    private var isRead = false, hasComeBack = false, isLeft = false
    var isWantedWithFrames: Bool { isRead || !hasComeBack }
    func leave() { isLeft = true }

    init(device: _WebGPUDevice, descriptor: MTLTextureDescriptor) {
        self.device = device
        gpu = device
        textureType = descriptor.textureType
        pixelFormat = descriptor.pixelFormat
        width = descriptor.width
        height = descriptor.height
        depth = max(1, descriptor.depth)
        mipmapLevelCount = max(1, descriptor.mipmapLevelCount)
        arrayLength = max(1, descriptor.arrayLength)
        sampleCount = [.type2DMultisample, .type2DMultisampleArray].contains(descriptor.textureType) ? max(1, descriptor.sampleCount) : 1
        usage = descriptor.usage
        storageMode = descriptor.storageMode
        isDrawable = false
        id = device.identifier()
        _ = device.runtime.texture!(id, _WebGPUDevice.json([
            "width": width, "height": height, "depth": depth, "layers": layers, "levels": mipmapLevelCount, "samples": sampleCount, "format": Int(pixelFormat.rawValue), "type": Self.dimension(textureType)!,
            "target": usage.contains(.renderTarget) || usage == .unknown, "write": usage.contains(.shaderWrite), "views": usage.contains(.pixelFormatView),
        ]))
    }

    /// A view's canvas: the page makes it a texture under `id`.
    public init(drawable device: _WebGPUDevice, id: Int, format: MTLPixelFormat, width: Int, height: Int) {
        self.device = device
        gpu = device
        textureType = .type2D
        pixelFormat = format
        self.width = width
        self.height = height
        depth = 1
        mipmapLevelCount = 1
        arrayLength = 1
        sampleCount = 1
        usage = .renderTarget
        storageMode = .private
        isDrawable = true
        self.id = id
    }

    deinit { if !isDrawable { gpu.release(1, id) } }

    static func dimension(_ type: MTLTextureType) -> String? {
        switch type {
        case .type1D: return "1d"
        case .type2D, .type2DMultisample: return "2d"
        case .type2DArray: return "2d-array"
        case .typeCube: return "cube"
        case .typeCubeArray: return "cube-array"
        case .type3D: return "3d"
        default: return nil
        }
    }

    /// Bytes a pixel, or 0 for a format WebGPU has none of.
    static func bytes(_ format: MTLPixelFormat) -> Int {
        switch format {
        case .a8Unorm, .r8Unorm, .r8Snorm, .r8Uint, .r8Sint, .stencil8: return 1
        case .r16Unorm, .r16Snorm, .r16Uint, .r16Sint, .r16Float, .rg8Unorm, .rg8Snorm, .rg8Uint, .rg8Sint, .depth16Unorm: return 2
        case .r32Uint, .r32Sint, .r32Float, .rg16Unorm, .rg16Snorm, .rg16Uint, .rg16Sint, .rg16Float, .rgba8Unorm, .rgba8Unorm_srgb, .rgba8Snorm, .rgba8Uint, .rgba8Sint, .bgra8Unorm, .bgra8Unorm_srgb,
             .rgb10a2Unorm, .rgb10a2Uint, .rg11b10Float, .rgb9e5Float, .depth32Float, .depth24Unorm_stencil8: return 4
        case .rg32Uint, .rg32Sint, .rg32Float, .rgba16Unorm, .rgba16Snorm, .rgba16Uint, .rgba16Sint, .rgba16Float, .depth32Float_stencil8: return 8
        case .rgba32Uint, .rgba32Sint, .rgba32Float: return 16
        default: return 0
        }
    }

    public func replace(region: MTLRegion, mipmapLevel level: Int, withBytes pixelBytes: UnsafeRawPointer, bytesPerRow: Int) {
        replace(region: region, mipmapLevel: level, slice: 0, withBytes: pixelBytes, bytesPerRow: bytesPerRow, bytesPerImage: 0)
    }

    public func replace(region: MTLRegion, mipmapLevel level: Int, slice: Int, withBytes pixelBytes: UnsafeRawPointer, bytesPerRow: Int, bytesPerImage: Int) {
        let row = region.size.width * Self.bytes(pixelFormat), rows = region.size.height, images = max(1, region.size.depth)
        guard row > 0, rows > 0, level < mipmapLevelCount else { return }
        let from = bytesPerRow == 0 ? row : bytesPerRow, image = bytesPerImage == 0 ? from * rows : bytesPerImage
        let bytes = [UInt8](unsafeUninitializedCapacity: row * rows * images) { target, count in
            for z in 0..<images {
                if from == row { memcpy(target.baseAddress! + z * row * rows, pixelBytes + z * image, row * rows); continue }
                for y in 0..<rows { memcpy(target.baseAddress! + (z * rows + y) * row, pixelBytes + z * image + y * from, row) }
            }
            count = row * rows * images
        }
        changes.append(Change(level: level, slice: slice, region: region, bytesPerRow: row, bytes: bytes))
        if level == 0, slice == 0, region.size.width == width, region.size.height == height { readBack[0] = bytes; seen = writes }
    }

    /// What the GPU drew comes back with a command buffer's completed handlers; before that this
    /// is what the app last set.
    public func getBytes(_ pixelBytes: UnsafeMutableRawPointer, bytesPerRow: Int, from region: MTLRegion, mipmapLevel level: Int) {
        let each = Self.bytes(pixelFormat), levelWidth = max(1, width >> level)
        isRead = true
        if isLeft { gpu.say("getBytes(_:) of a texture that frames on screen draw into, first read after its first frame: its pixels are current from the next frame on") }
        guard let pixels = readBack[level] else {
            gpu.say("getBytes(_:) before the GPU's pixels came back: read them in a command buffer's completed handler")
            return
        }
        pixels.withUnsafeBytes { source in
            for y in 0..<region.size.height {
                let start = ((region.origin.y + y) * levelWidth + region.origin.x) * each
                guard start + region.size.width * each <= source.count else { return }
                memcpy(pixelBytes + y * bytesPerRow, source.baseAddress! + start, region.size.width * each)
            }
        }
    }

    /// Fills the texture from a picture file, once the browser has decoded it.
    public func fill(picture bytes: [UInt8], x: Int, y: Int) { _ = gpu.runtime.picture!(id, JSTypedArray<UInt8>(bytes), x, y) }

    func receive(_ bytes: [UInt8], written: Int) {
        readBack[0] = bytes
        seen = max(seen, written)
        hasComeBack = true
        isLeft = false
    }

    func upload(into stream: inout _CommandStream) {
        guard !changes.isEmpty else { return }
        for change in changes { stream.upload(self, change) }
        changes = []
    }
}

// MARK: - Samplers, depth and stencil

enum _WebGPUNames {
    static func address(_ mode: MTLSamplerAddressMode) -> String {
        switch mode {
        case .repeat: return "repeat"
        case .mirrorRepeat: return "mirror-repeat"
        default: return "clamp-to-edge"
        }
    }
    static func compare(_ function: MTLCompareFunction) -> String {
        ["never", "less", "equal", "less-equal", "greater", "not-equal", "greater-equal", "always"][Int(function.rawValue)]
    }
    static func factor(_ factor: MTLBlendFactor) -> String {
        ["zero", "one", "src", "one-minus-src", "src-alpha", "one-minus-src-alpha", "dst", "one-minus-dst", "dst-alpha", "one-minus-dst-alpha", "src-alpha-saturated", "constant", "one-minus-constant", "constant", "one-minus-constant"][Int(factor.rawValue)]
    }
    static func operation(_ operation: MTLBlendOperation) -> String { ["add", "subtract", "reverse-subtract", "min", "max"][Int(operation.rawValue)] }

    /// A vertex attribute's format by Metal's number, which covers more than WebMetal's enum names.
    static func vertexFormat(_ raw: UInt) -> String? {
        let names: [UInt: String] = [
            1: "uint8x2", 3: "uint8x4", 4: "sint8x2", 6: "sint8x4", 7: "unorm8x2", 9: "unorm8x4", 10: "snorm8x2", 12: "snorm8x4", 13: "uint16x2", 15: "uint16x4", 16: "sint16x2", 18: "sint16x4", 19: "unorm16x2", 21: "unorm16x4", 22: "snorm16x2", 24: "snorm16x4",
            25: "float16x2", 27: "float16x4", 28: "float32", 29: "float32x2", 30: "float32x3", 31: "float32x4", 32: "sint32", 33: "sint32x2", 34: "sint32x3", 35: "sint32x4", 36: "uint32", 37: "uint32x2", 38: "uint32x3", 39: "uint32x4", 41: "unorm10-10-10-2", 42: "unorm8x4-bgra",
            45: "uint8", 46: "sint8", 47: "unorm8", 48: "snorm8", 49: "uint16", 50: "sint16", 51: "unorm16", 52: "snorm16", 53: "float16",
        ]
        return names[raw]
    }

    static func sampler(_ sampler: MSLSampler) -> [String: Any] {
        func address(_ mode: MSLSampler.Address) -> String { mode == .repeats ? "repeat" : mode == .mirrored ? "mirror-repeat" : "clamp-to-edge" }
        var out: [String: Any] = ["mag": sampler.magLinear ? "linear" : "nearest", "min": sampler.minLinear ? "linear" : "nearest", "s": address(sampler.s), "t": address(sampler.t), "r": address(sampler.r), "aniso": sampler.anisotropy]
        if let mip = sampler.mipLinear { out["mip"] = mip ? "linear" : "nearest" }
        if let compare = sampler.compare { out["compare"] = compare.replacingOccurrences(of: "_", with: "-") }
        return out
    }
}

public final class _WebGPUSamplerState: MTLSamplerState, @unchecked Sendable {
    public let label: String?
    public let device: any MTLDevice
    let id: Int
    private let gpu: _WebGPUDevice

    init(device: _WebGPUDevice, descriptor: MTLSamplerDescriptor) {
        label = descriptor.label
        self.device = device
        gpu = device
        id = device.identifier()
        let linear = descriptor.minFilter == .linear && descriptor.magFilter == .linear && descriptor.mipFilter == .linear
        _ = device.runtime.sampler!(id, _WebGPUDevice.json([
            "magFilter": descriptor.magFilter == .linear ? "linear" : "nearest", "minFilter": descriptor.minFilter == .linear ? "linear" : "nearest", "mipmapFilter": descriptor.mipFilter == .linear ? "linear" : "nearest",
            "lodMaxClamp": descriptor.mipFilter == .notMipmapped ? 0 : 32, "maxAnisotropy": linear ? max(1, descriptor.maxAnisotropy) : 1,
            "addressModeU": _WebGPUNames.address(descriptor.sAddressMode), "addressModeV": _WebGPUNames.address(descriptor.tAddressMode), "addressModeW": _WebGPUNames.address(descriptor.rAddressMode),
        ] as [String: Any]))
    }
    deinit { gpu.release(2, id) }
}

public final class _WebGPUDepthStencilState: MTLDepthStencilState, @unchecked Sendable {
    public let label: String?
    public let device: any MTLDevice
    let id: Int
    private let gpu: _WebGPUDevice

    init(device: _WebGPUDevice, descriptor: MTLDepthStencilDescriptor) {
        label = descriptor.label
        self.device = device
        gpu = device
        id = device.identifier()
        let front = descriptor.frontFaceStencil ?? MTLStencilDescriptor()   // WebGPU has one pair of masks for both faces
        _ = device.runtime.depthState!(id, _WebGPUDevice.json(["compare": _WebGPUNames.compare(descriptor.depthCompareFunction), "write": descriptor.isDepthWriteEnabled, "readMask": Int(truncatingIfNeeded: front.readMask) & 0xFF, "writeMask": Int(truncatingIfNeeded: front.writeMask) & 0xFF,
                                                                "front": Self.face(front), "back": Self.face(descriptor.backFaceStencil ?? front)] as [String: Any]))
    }
    deinit { gpu.release(4, id) }

    private static func face(_ face: MTLStencilDescriptor) -> [String: Any] {
        func name(_ operation: MTLStencilOperation) -> String { ["keep", "zero", "replace", "increment-clamp", "decrement-clamp", "invert", "increment-wrap", "decrement-wrap"][Int(operation.rawValue)] }
        return ["compare": _WebGPUNames.compare(face.stencilCompareFunction), "fail": name(face.stencilFailureOperation), "depthFail": name(face.depthFailureOperation), "pass": name(face.depthStencilPassOperation)]
    }
}

// MARK: - Libraries and pipelines

/// A compiled `.metal` file, with the compiler behind closures that only a device sets. The linker
/// keeps every class with a protocol's conformance, so a library that named the compiler would
/// put all of it in an app that imports Metal and never asks for a device.
struct _ShaderFile {
    nonisolated(unsafe) static var open: ((_ source: String, _ headers: [String: String], _ defines: [String: String]) throws -> _ShaderFile)?
    let entries: [(name: String, stage: MSLStage)]
    let skipped: [(name: String, reason: MSLError)]
    let specialized: ([String: String]) -> _ShaderFile
    let kernel: (String) throws -> MSLStageCode
    let pipeline: (_ vertex: String, _ fragment: String?, _ from: _ShaderFile?) throws -> (MSLStageCode, MSLStageCode?)
    private let compiler: AnyObject

    init(_ compiler: MSLCompiler) {
        self.compiler = compiler
        entries = compiler.entries
        skipped = compiler.skipped
        specialized = { _ShaderFile(compiler.specialized($0)) }
        kernel = { try compiler.kernel($0) }
        pipeline = { try compiler.pipeline(vertex: $0, fragment: $1, from: $2?.compiler as? MSLCompiler) }
    }
}

public final class _WebGPULibrary: MTLLibrary, @unchecked Sendable {
    public var label: String?
    public let device: any MTLDevice
    let files: [_ShaderFile]
    public var functionNames: [String] { files.flatMap { $0.entries.map(\.name) } }

    /// Each file compiles on its own, as Xcode compiles them, so two may name a helper alike.
    init(device: _WebGPUDevice, sources: [String], headers: [String: String], defines: [String: String]) throws {
        self.device = device
        var made: [_ShaderFile] = []
        for source in sources {
            do {
                guard let file = try _ShaderFile.open?(source, headers, defines) else { break }
                for skipped in file.skipped { print("Metal library: \(skipped.name) is left out: \(skipped.reason)") }
                made.append(file)
            } catch { print("Metal library: \(error)") }
        }
        guard made.contains(where: { !$0.entries.isEmpty }) else { throw MTLLibraryError(.compileFailure) }
        files = made
    }

    /// The function with its constants given: the file is read again with them.
    public func makeFunction(name: String, constantValues: MTLFunctionConstantValues) throws -> any MTLFunction {
        for file in files { if let entry = file.entries.first(where: { $0.name == name }) { return _WebGPUFunction(device: device, file: file.specialized(constantValues._values), name: name, stage: entry.stage) } }
        throw MTLLibraryError(.functionNotFound)
    }

    public func makeFunction(name functionName: String) -> (any MTLFunction)? {
        for file in files { if let entry = file.entries.first(where: { $0.name == functionName }) { return _WebGPUFunction(device: device, file: file, name: entry.name, stage: entry.stage) } }
        return nil
    }
}

public final class _WebGPUFunction: MTLFunction, @unchecked Sendable {
    public var label: String?
    public let device: any MTLDevice
    public let name: String
    let file: _ShaderFile
    let stage: MSLStage
    public var functionType: MTLFunctionType { stage == .vertex ? .vertex : stage == .fragment ? .fragment : .kernel }

    init(device: any MTLDevice, file: _ShaderFile, name: String, stage: MSLStage) {
        self.device = device
        self.file = file
        self.name = name
        self.stage = stage
    }
}

extension MSLStageCode {
    /// The stage as the page takes it.
    var description: [String: Any] {
        var out: [String: Any] = ["wgsl": wgsl, "entry": entry, "usesSystem": usesSystem, "colors": colors, "bindings": bindings.map { binding -> [String: Any] in
            var one: [String: Any] = ["index": binding.index, "binding": binding.binding]
            switch binding.kind {
            case .buffer(let isUniform, let isWritten, let size):
                one["kind"] = "buffer"; one["uniform"] = isUniform; one["written"] = isWritten; one["size"] = size
            case .texture(let dimension, let sample, let access):
                one["kind"] = "texture"; one["sample"] = sample; one["dimension"] = dimension == "2d_ms" ? "2d" : dimension.replacingOccurrences(of: "_", with: "-")
                if dimension == "2d_ms" { one["multisampled"] = true }
                if let access { one["access"] = access }
            case .sampler(let isComparison): one["kind"] = "sampler"; one["comparison"] = isComparison
            case .constantSampler(let sampler): one["kind"] = "constantSampler"; one["sampler"] = _WebGPUNames.sampler(sampler); one["comparison"] = sampler.compare != nil
            }
            return one
        }]
        if let pointEntry { out["pointEntry"] = pointEntry }
        if !threadgroupMemory.isEmpty { out["threadgroupMemory"] = threadgroupMemory.map { ["index": $0.index, "stride": $0.stride] } }
        return out
    }
}

public final class _WebGPURenderPipelineState: MTLRenderPipelineState, @unchecked Sendable {
    public let label: String?
    public let device: any MTLDevice
    let id: Int
    private let gpu: _WebGPUDevice

    init(device: _WebGPUDevice, descriptor: MTLRenderPipelineDescriptor, vertex: MSLStageCode, fragment: MSLStageCode?) throws {
        label = descriptor.label
        self.device = device
        gpu = device
        id = device.identifier()
        var object: [String: Any] = ["vertex": vertex.description, "label": descriptor.label ?? vertex.name, "alphaToCoverage": descriptor.isAlphaToCoverageEnabled]
        if let fragment { object["fragment"] = fragment.description }
        // The vertex descriptor's attributes the function reads, by the buffer each is in.
        var buffers: [Int: [[String: Any]]] = [:]
        if !vertex.attributes.isEmpty {
            guard let layout = descriptor.vertexDescriptor else { throw MSLError("\(vertex.name) reads vertex attributes, and the pipeline has no vertex descriptor") }
            for index in vertex.attributes {
                let attribute = layout.attributes[index]!
                guard let format = _WebGPUNames.vertexFormat(attribute.format.rawValue) else { throw MSLError("vertex attribute \(index) is \(attribute.format), which WebGPU has no form of") }
                buffers[attribute.bufferIndex, default: []].append(["shaderLocation": index, "offset": attribute.offset, "format": format])
            }
            object["vertexBuffers"] = buffers.sorted { $0.key < $1.key }.map { index, attributes -> [String: Any] in
                let one = layout.layouts[index]!
                return ["index": index, "stride": one.stepFunction == .constant ? 0 : one.stride, "step": Int(one.stepFunction.rawValue), "attributes": attributes]
            }
        } else {
            object["vertexBuffers"] = [Any]()
        }
        object["colors"] = (0..<((fragment?.colors.max() ?? 0) + 1)).map { index -> [String: Any] in
            let color = descriptor.colorAttachments[index]!
            // WebGPU's mask counts red as 1, Metal's as 8.
            var one: [String: Any] = ["mask": (color.writeMask.contains(.red) ? 1 : 0) | (color.writeMask.contains(.green) ? 2 : 0) | (color.writeMask.contains(.blue) ? 4 : 0) | (color.writeMask.contains(.alpha) ? 8 : 0)]
            if color.isBlendingEnabled {
                func part(_ source: MTLBlendFactor, _ destination: MTLBlendFactor, _ operation: MTLBlendOperation) -> [String: Any] {
                    let extremes = operation == .min || operation == .max   // WebGPU wants these factors one
                    return ["srcFactor": extremes ? "one" : _WebGPUNames.factor(source), "dstFactor": extremes ? "one" : _WebGPUNames.factor(destination), "operation": _WebGPUNames.operation(operation)]
                }
                one["blend"] = ["color": part(color.sourceRGBBlendFactor, color.destinationRGBBlendFactor, color.rgbBlendOperation), "alpha": part(color.sourceAlphaBlendFactor, color.destinationAlphaBlendFactor, color.alphaBlendOperation)]
            }
            return one
        }
        _ = device.runtime.pipeline!(id, _WebGPUDevice.json(object))
    }
    deinit { gpu.release(3, id) }
}

public final class _WebGPUComputePipelineState: MTLComputePipelineState, @unchecked Sendable {
    public let label: String?
    public let device: any MTLDevice
    public let maxTotalThreadsPerThreadgroup: Int
    public let threadExecutionWidth = 32
    let id: Int
    let writes: [Int]
    let writtenTextures: [Int]
    private let gpu: _WebGPUDevice

    init(device: _WebGPUDevice, label: String?, kernel: MSLStageCode) {
        self.label = label
        self.device = device
        gpu = device
        id = device.identifier()
        maxTotalThreadsPerThreadgroup = device.maxThreadsTotal
        writes = kernel.bindings.compactMap { if case .buffer(_, true, _) = $0.kind { return $0.index } else { return nil } }
        writtenTextures = kernel.bindings.compactMap { if case .texture(_, _, _?) = $0.kind { return $0.index } else { return nil } }
        _ = device.runtime.pipeline!(id, _WebGPUDevice.json(["kernel": kernel.description, "label": label ?? kernel.name] as [String: Any]))
    }
    deinit { gpu.release(3, id) }
}
#endif
