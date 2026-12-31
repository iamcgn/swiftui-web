// Metal on the web (OscarWeather's radar and wind layers): a page has no Metal GPU, so here
// `MTLCreateSystemDefaultDevice()` returns nil and `MTLCopyAllDevices()` is empty, as on a Mac or
// simulator without a Metal-capable GPU. Apps check for the device before they draw and take their
// fallback, so code that renders with Metal when it can compiles and runs. The protocols an app
// stores (devices, buffers, textures, pipeline states, encoders) and the descriptors, enums and
// structs it builds are all here, the descriptors as plain values an app can fill in and read back.
// Two devices conform to the protocols: MapLibre's canvas (WebGLDevice.swift, decision 0031) and
// the page's GPU (Packages/WebGPUMetal, decision 0032). The module apps import is Shadows'
// `Metal`, which re-exports this one with the second device: a root-package module named `Metal`
// would shadow Apple's for every macOS build that imports AppKit. It lives here, under its own
// name, so SwiftUIWeb's own web versions of libraries can name its types (MapLibre's custom
// style layers draw with a render encoder). As Apple's Metal does, it re-exports simd's types.
#if os(WASI)
@_exported import WebFoundation
@_exported import WebSIMD

// MARK: - Devices

/// The device Metal draws with: none on the web. A module with a device declares its own (WebGPUMetal,
/// decision 0032), which is the one an app that sees both gets.
@_disfavoredOverload public func MTLCreateSystemDefaultDevice() -> (any MTLDevice)? { nil }

/// Every device on the system: none on the web.
@_disfavoredOverload public func MTLCopyAllDevices() -> [any MTLDevice] { [] }

/// A GPU that makes the other Metal objects.
public protocol MTLDevice: AnyObject, Sendable {
    var name: String { get }
    var registryID: UInt64 { get }
    var maxThreadsPerThreadgroup: MTLSize { get }
    var maxBufferLength: Int { get }
    var hasUnifiedMemory: Bool { get }
    var recommendedMaxWorkingSetSize: UInt64 { get }
    func supportsFamily(_ gpuFamily: MTLGPUFamily) -> Bool
    func supportsTextureSampleCount(_ sampleCount: Int) -> Bool
    func makeCommandQueue() -> (any MTLCommandQueue)?
    func makeCommandQueue(maxCommandBufferCount: Int) -> (any MTLCommandQueue)?
    func makeBuffer(length: Int, options: MTLResourceOptions) -> (any MTLBuffer)?
    func makeBuffer(bytes pointer: UnsafeRawPointer, length: Int, options: MTLResourceOptions) -> (any MTLBuffer)?
    func makeTexture(descriptor: MTLTextureDescriptor) -> (any MTLTexture)?
    func makeSamplerState(descriptor: MTLSamplerDescriptor) -> (any MTLSamplerState)?
    func makeDepthStencilState(descriptor: MTLDepthStencilDescriptor) -> (any MTLDepthStencilState)?
    func makeDefaultLibrary() -> (any MTLLibrary)?
    func makeDefaultLibrary(bundle: Bundle) throws -> any MTLLibrary
    func makeLibrary(source: String, options: MTLCompileOptions?) throws -> any MTLLibrary
    func makeLibrary(URL url: URL) throws -> any MTLLibrary
    func makeRenderPipelineState(descriptor: MTLRenderPipelineDescriptor) throws -> any MTLRenderPipelineState
    func makeComputePipelineState(function computeFunction: any MTLFunction) throws -> any MTLComputePipelineState
}

/// The GPU feature sets a device may support.
public enum MTLGPUFamily: Int, Sendable {
    case apple1 = 1001, apple2, apple3, apple4, apple5, apple6, apple7, apple8, apple9
    case mac1 = 2001, mac2
    case common1 = 3001, common2, common3
    case metal3 = 5001
}

// MARK: - Resources

/// Memory a device's GPU can read or write.
public protocol MTLResource: AnyObject, Sendable {
    var label: String? { get set }
    var device: any MTLDevice { get }
    var storageMode: MTLStorageMode { get }
    var cpuCacheMode: MTLCPUCacheMode { get }
    var allocatedSize: Int { get }
}

/// Bytes of memory a device's GPU reads or writes.
public protocol MTLBuffer: MTLResource {
    var length: Int { get }
    func contents() -> UnsafeMutableRawPointer
    func didModifyRange(_ range: Range<Int>)
}

/// An image a device's GPU samples or draws into.
public protocol MTLTexture: MTLResource {
    var textureType: MTLTextureType { get }
    var pixelFormat: MTLPixelFormat { get }
    var width: Int { get }
    var height: Int { get }
    var depth: Int { get }
    var mipmapLevelCount: Int { get }
    var arrayLength: Int { get }
    var sampleCount: Int { get }
    var usage: MTLTextureUsage { get }
    func replace(region: MTLRegion, mipmapLevel level: Int, withBytes pixelBytes: UnsafeRawPointer, bytesPerRow: Int)
    func replace(region: MTLRegion, mipmapLevel level: Int, slice: Int, withBytes pixelBytes: UnsafeRawPointer,
                 bytesPerRow: Int, bytesPerImage: Int)
    func getBytes(_ pixelBytes: UnsafeMutableRawPointer, bytesPerRow: Int, from region: MTLRegion, mipmapLevel level: Int)
}

/// Where a resource's memory lives.
public enum MTLStorageMode: UInt, Sendable {
    case shared = 0
    case managed = 1
    case `private` = 2
    case memoryless = 3
}

/// How the CPU caches a resource's memory.
public enum MTLCPUCacheMode: UInt, Sendable {
    case defaultCache = 0
    case writeCombined = 1
}

/// How a resource is made: its storage, CPU cache and hazard tracking.
public struct MTLResourceOptions: OptionSet, Sendable, Hashable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    public static let cpuCacheModeWriteCombined = MTLResourceOptions(rawValue: 1)
    public static let storageModeShared: MTLResourceOptions = []
    public static let storageModeManaged = MTLResourceOptions(rawValue: 1 << 4)
    public static let storageModePrivate = MTLResourceOptions(rawValue: 2 << 4)
    public static let storageModeMemoryless = MTLResourceOptions(rawValue: 3 << 4)
    public static let hazardTrackingModeUntracked = MTLResourceOptions(rawValue: 1 << 8)
    public static let hazardTrackingModeTracked = MTLResourceOptions(rawValue: 2 << 8)
}

/// The shape of a texture.
public enum MTLTextureType: UInt, Sendable {
    case type1D = 0
    case type1DArray = 1
    case type2D = 2
    case type2DArray = 3
    case type2DMultisample = 4
    case typeCube = 5
    case typeCubeArray = 6
    case type3D = 7
    case type2DMultisampleArray = 8
    case typeTextureBuffer = 9
}

/// What a texture is used for.
public struct MTLTextureUsage: OptionSet, Sendable, Hashable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    public static let unknown: MTLTextureUsage = []
    public static let shaderRead = MTLTextureUsage(rawValue: 1)
    public static let shaderWrite = MTLTextureUsage(rawValue: 2)
    public static let renderTarget = MTLTextureUsage(rawValue: 4)
    public static let pixelFormatView = MTLTextureUsage(rawValue: 0x10)
}

/// How a texture's pixels are laid out.
public enum MTLPixelFormat: UInt, Sendable {
    case invalid = 0
    case a8Unorm = 1
    case r8Unorm = 10
    case r8Unorm_srgb = 11
    case r8Snorm = 12
    case r8Uint = 13
    case r8Sint = 14
    case r16Unorm = 20
    case r16Snorm = 22
    case r16Uint = 23
    case r16Sint = 24
    case r16Float = 25
    case rg8Unorm = 30
    case rg8Unorm_srgb = 31
    case rg8Snorm = 32
    case rg8Uint = 33
    case rg8Sint = 34
    case r32Uint = 53
    case r32Sint = 54
    case r32Float = 55
    case rg16Unorm = 60
    case rg16Snorm = 62
    case rg16Uint = 63
    case rg16Sint = 64
    case rg16Float = 65
    case rgba8Unorm = 70
    case rgba8Unorm_srgb = 71
    case rgba8Snorm = 72
    case rgba8Uint = 73
    case rgba8Sint = 74
    case bgra8Unorm = 80
    case bgra8Unorm_srgb = 81
    case rgb10a2Unorm = 90
    case rgb10a2Uint = 91
    case rg11b10Float = 92
    case rgb9e5Float = 93
    case bgr10a2Unorm = 94
    case rg32Uint = 103
    case rg32Sint = 104
    case rg32Float = 105
    case rgba16Unorm = 110
    case rgba16Snorm = 112
    case rgba16Uint = 113
    case rgba16Sint = 114
    case rgba16Float = 115
    case rgba32Uint = 123
    case rgba32Sint = 124
    case rgba32Float = 125
    case depth16Unorm = 250
    case depth32Float = 252
    case stencil8 = 253
    case depth24Unorm_stencil8 = 255
    case depth32Float_stencil8 = 260
    case x32_stencil8 = 261
    case x24_stencil8 = 262
    case bgra10_xr = 552
    case bgra10_xr_srgb = 553
    case bgr10_xr = 554
    case bgr10_xr_srgb = 555
}

/// The size and layout of a texture a device makes.
open class MTLTextureDescriptor {
    open var textureType: MTLTextureType = .type2D
    open var pixelFormat: MTLPixelFormat = .rgba8Unorm
    open var width = 1
    open var height = 1
    open var depth = 1
    open var mipmapLevelCount = 1
    open var sampleCount = 1
    open var arrayLength = 1
    open var resourceOptions: MTLResourceOptions = []
    open var cpuCacheMode: MTLCPUCacheMode = .defaultCache
    open var storageMode: MTLStorageMode = .shared
    open var usage: MTLTextureUsage = .shaderRead

    public init() {}

    /// A 2D texture's descriptor, with a full chain of mipmaps when `mipmapped`.
    open class func texture2DDescriptor(pixelFormat: MTLPixelFormat, width: Int, height: Int, mipmapped: Bool) -> MTLTextureDescriptor {
        let descriptor = MTLTextureDescriptor()
        descriptor.pixelFormat = pixelFormat
        descriptor.width = width
        descriptor.height = height
        descriptor.mipmapLevelCount = mipmapped ? _mipmapLevels(max(width, height)) : 1
        return descriptor
    }

    /// A cube texture's descriptor: six square faces `size` wide.
    open class func textureCubeDescriptor(pixelFormat: MTLPixelFormat, size: Int, mipmapped: Bool) -> MTLTextureDescriptor {
        let descriptor = texture2DDescriptor(pixelFormat: pixelFormat, width: size, height: size, mipmapped: mipmapped)
        descriptor.textureType = .typeCube
        return descriptor
    }

    /// A texture buffer's descriptor: `width` pixels backed by a buffer.
    open class func textureBufferDescriptor(with pixelFormat: MTLPixelFormat, width: Int, resourceOptions: MTLResourceOptions,
                                            usage: MTLTextureUsage) -> MTLTextureDescriptor {
        let descriptor = MTLTextureDescriptor()
        descriptor.textureType = .typeTextureBuffer
        descriptor.pixelFormat = pixelFormat
        descriptor.width = width
        descriptor.resourceOptions = resourceOptions
        descriptor.usage = usage
        return descriptor
    }

    /// Halving down to one pixel: the levels a full mipmap chain has.
    static func _mipmapLevels(_ size: Int) -> Int {
        var levels = 1
        var side = max(size, 1)
        while side > 1 {
            side /= 2
            levels += 1
        }
        return levels
    }
}

// MARK: - Regions

/// A pixel's place in a texture.
public struct MTLOrigin: Hashable, Sendable {
    public var x: Int, y: Int, z: Int
    public init() { self.init(x: 0, y: 0, z: 0) }
    public init(x: Int, y: Int, z: Int) {
        self.x = x
        self.y = y
        self.z = z
    }
}

/// The extent of a region, or of a grid of threads.
public struct MTLSize: Hashable, Sendable {
    public var width: Int, height: Int, depth: Int
    public init() { self.init(width: 0, height: 0, depth: 0) }
    public init(width: Int, height: Int, depth: Int) {
        self.width = width
        self.height = height
        self.depth = depth
    }
}

/// A block of a texture's pixels.
public struct MTLRegion: Hashable, Sendable {
    public var origin: MTLOrigin
    public var size: MTLSize
    public init() { self.init(origin: MTLOrigin(), size: MTLSize()) }
    public init(origin: MTLOrigin, size: MTLSize) {
        self.origin = origin
        self.size = size
    }
}

public func MTLOriginMake(_ x: Int, _ y: Int, _ z: Int) -> MTLOrigin { MTLOrigin(x: x, y: y, z: z) }
public func MTLSizeMake(_ width: Int, _ height: Int, _ depth: Int) -> MTLSize { MTLSize(width: width, height: height, depth: depth) }

public func MTLRegionMake1D(_ x: Int, _ width: Int) -> MTLRegion {
    MTLRegion(origin: MTLOrigin(x: x, y: 0, z: 0), size: MTLSize(width: width, height: 1, depth: 1))
}

public func MTLRegionMake2D(_ x: Int, _ y: Int, _ width: Int, _ height: Int) -> MTLRegion {
    MTLRegion(origin: MTLOrigin(x: x, y: y, z: 0), size: MTLSize(width: width, height: height, depth: 1))
}

public func MTLRegionMake3D(_ x: Int, _ y: Int, _ z: Int, _ width: Int, _ height: Int, _ depth: Int) -> MTLRegion {
    MTLRegion(origin: MTLOrigin(x: x, y: y, z: z), size: MTLSize(width: width, height: height, depth: depth))
}

/// The part of the render target a draw covers, with its depth range.
public struct MTLViewport: Hashable, Sendable {
    public var originX: Double, originY: Double, width: Double, height: Double, znear: Double, zfar: Double
    public init() { self.init(originX: 0, originY: 0, width: 0, height: 0, znear: 0, zfar: 0) }
    public init(originX: Double, originY: Double, width: Double, height: Double, znear: Double, zfar: Double) {
        self.originX = originX
        self.originY = originY
        self.width = width
        self.height = height
        self.znear = znear
        self.zfar = zfar
    }
}

/// A rectangle of the render target that draws are clipped to.
public struct MTLScissorRect: Hashable, Sendable {
    public var x: Int, y: Int, width: Int, height: Int
    public init() { self.init(x: 0, y: 0, width: 0, height: 0) }
    public init(x: Int, y: Int, width: Int, height: Int) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }
}

/// The color a render pass clears its target to.
public struct MTLClearColor: Hashable, Sendable {
    public var red: Double, green: Double, blue: Double, alpha: Double
    public init() { self.init(red: 0, green: 0, blue: 0, alpha: 1) }
    public init(red: Double, green: Double, blue: Double, alpha: Double) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }
}

public func MTLClearColorMake(_ red: Double, _ green: Double, _ blue: Double, _ alpha: Double) -> MTLClearColor {
    MTLClearColor(red: red, green: green, blue: blue, alpha: alpha)
}

// MARK: - Shaders

/// A set of compiled shader functions.
public protocol MTLLibrary: AnyObject, Sendable {
    var label: String? { get set }
    var device: any MTLDevice { get }
    var functionNames: [String] { get }
    func makeFunction(name functionName: String) -> (any MTLFunction)?
    func makeFunction(name: String, constantValues: MTLFunctionConstantValues) throws -> any MTLFunction
}

/// The types of function constants (`MTLDataType`'s own numbers).
public enum MTLDataType: UInt, Sendable {
    case none = 0, float = 3, float2, float3, float4, half = 16, half2, half3, half4, int = 29, int2, int3, int4, uint = 33, uint2, uint3, uint4
    case short = 37, short2, short3, short4, ushort = 41, ushort2, ushort3, ushort4, bool = 53, bool2, bool3, bool4
}

/// Values for a function's `[[function_constant(n)]]` constants.
public final class MTLFunctionConstantValues {
    /// The values as Metal's language writes them (`true`, `float2(1.0, 2.0)`), by the constant's
    /// name or its index: what a device compiles them from.
    public private(set) var _values: [String: String] = [:]
    public init() {}
    public func reset() { _values = [:] }
    public func setConstantValue(_ value: UnsafeRawPointer, type: MTLDataType, index: Int) { _values[String(index)] = Self.text(value, type) }
    public func setConstantValue(_ value: UnsafeRawPointer, type: MTLDataType, withName name: String) { _values[name] = Self.text(value, type) }
    public func setConstantValues(_ values: UnsafeRawPointer, type: MTLDataType, range: Range<Int>) {
        let stride = Self.shape(type).map { $0.bytes * ($0.count == 3 ? 4 : $0.count) } ?? 0
        for (n, index) in range.enumerated() { _values[String(index)] = Self.text(values + n * stride, type) }
    }

    private static func shape(_ type: MTLDataType) -> (name: String, bytes: Int, count: Int)? {
        for (name, bytes, first) in [("float", 4, 3), ("half", 2, 16), ("int", 4, 29), ("uint", 4, 33), ("short", 2, 37), ("ushort", 2, 41), ("bool", 1, 53)] as [(String, Int, UInt)] where (first..<first + 4).contains(type.rawValue) {
            return (name, bytes, Int(type.rawValue - first) + 1)
        }
        return nil
    }

    private static func text(_ value: UnsafeRawPointer, _ type: MTLDataType) -> String {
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
    /// The function with its constants given; a device that can't compile it so throws.
    public func makeFunction(name: String, constantValues: MTLFunctionConstantValues) throws -> any MTLFunction {
        throw MTLLibraryError(.unsupported)
    }
}

/// One shader function in a library.
public protocol MTLFunction: AnyObject, Sendable {
    var label: String? { get set }
    var device: any MTLDevice { get }
    var name: String { get }
    var functionType: MTLFunctionType { get }
}

/// What stage of drawing a shader function runs in.
public enum MTLFunctionType: UInt, Sendable {
    case vertex = 1
    case fragment = 2
    case kernel = 3
    case visible = 5
    case intersection = 6
    case mesh = 7
    case object = 8
}

/// The language version and options a library's source compiles with.
open class MTLCompileOptions {
    open var preprocessorMacros: [String: NSObject]?
    open var fastMathEnabled = true
    open var languageVersion: MTLLanguageVersion = .version3_0
    open var libraryType: MTLLibraryType = .executable
    open var installName: String?
    public init() {}
}

/// The Metal Shading Language versions.
public enum MTLLanguageVersion: UInt, Sendable {
    case version1_0 = 0x10000
    case version1_1 = 0x10001
    case version1_2 = 0x10002
    case version2_0 = 0x20000
    case version2_1 = 0x20001
    case version2_2 = 0x20002
    case version2_3 = 0x20003
    case version2_4 = 0x20004
    case version3_0 = 0x30000
    case version3_1 = 0x30001
    case version3_2 = 0x30002
}

/// Whether a library runs on its own or is linked into others.
public enum MTLLibraryType: Int, Sendable {
    case executable = 0
    case dynamic = 1
}

/// Why a library could not be made.
public struct MTLLibraryError: Error, Hashable, Sendable, CustomNSError {
    public enum Code: UInt, Sendable {
        case unsupported = 1
        case `internal` = 2
        case compileFailure = 3
        case compileWarning = 4
        case functionNotFound = 5
        case fileNotFound = 6
    }
    public static let errorDomain = "MTLLibraryErrorDomain"
    public let code: Code
    public init(_ code: Code) { self.code = code }
    public var errorCode: Int { Int(code.rawValue) }
    public static var unsupported: Code { .unsupported }
    public static var compileFailure: Code { .compileFailure }
    public static var functionNotFound: Code { .functionNotFound }
    public static var fileNotFound: Code { .fileNotFound }
}

public let MTLLibraryErrorDomain = MTLLibraryError.errorDomain

// MARK: - Pipeline states

/// A compiled pair of vertex and fragment functions with the formats they draw into.
public protocol MTLRenderPipelineState: AnyObject, Sendable {
    var label: String? { get }
    var device: any MTLDevice { get }
}

/// A compiled compute function.
public protocol MTLComputePipelineState: AnyObject, Sendable {
    var label: String? { get }
    var device: any MTLDevice { get }
    var maxTotalThreadsPerThreadgroup: Int { get }
    var threadExecutionWidth: Int { get }
}

/// How depth and stencil tests run for a draw.
public protocol MTLDepthStencilState: AnyObject, Sendable {
    var label: String? { get }
    var device: any MTLDevice { get }
}

/// How a shader samples a texture.
public protocol MTLSamplerState: AnyObject, Sendable {
    var label: String? { get }
    var device: any MTLDevice { get }
}

/// How a pipeline's color output blends with what the target already holds.
open class MTLRenderPipelineColorAttachmentDescriptor {
    open var pixelFormat: MTLPixelFormat = .invalid
    open var isBlendingEnabled = false
    open var sourceRGBBlendFactor: MTLBlendFactor = .one
    open var destinationRGBBlendFactor: MTLBlendFactor = .zero
    open var rgbBlendOperation: MTLBlendOperation = .add
    open var sourceAlphaBlendFactor: MTLBlendFactor = .one
    open var destinationAlphaBlendFactor: MTLBlendFactor = .zero
    open var alphaBlendOperation: MTLBlendOperation = .add
    open var writeMask: MTLColorWriteMask = .all
    public init() {}
}

/// A pipeline's color attachments by index, made as they are first asked for.
open class MTLRenderPipelineColorAttachmentDescriptorArray {
    private var attachments: [Int: MTLRenderPipelineColorAttachmentDescriptor] = [:]
    public init() {}
    open subscript(index: Int) -> MTLRenderPipelineColorAttachmentDescriptor! {
        get {
            if let attachment = attachments[index] { return attachment }
            let attachment = MTLRenderPipelineColorAttachmentDescriptor()
            attachments[index] = attachment
            return attachment
        }
        set { attachments[index] = newValue }
    }
}

/// The functions and formats a render pipeline state is made from.
open class MTLRenderPipelineDescriptor {
    open var label: String?
    open var vertexFunction: (any MTLFunction)?
    open var fragmentFunction: (any MTLFunction)?
    open var vertexDescriptor: MTLVertexDescriptor?
    open var rasterSampleCount = 1
    open var isAlphaToCoverageEnabled = false
    open var isRasterizationEnabled = true
    open private(set) var colorAttachments = MTLRenderPipelineColorAttachmentDescriptorArray()
    open var depthAttachmentPixelFormat: MTLPixelFormat = .invalid
    open var stencilAttachmentPixelFormat: MTLPixelFormat = .invalid
    public init() {}
    open func reset() {
        label = nil
        vertexFunction = nil
        fragmentFunction = nil
        vertexDescriptor = nil
        rasterSampleCount = 1
        isAlphaToCoverageEnabled = false
        isRasterizationEnabled = true
        colorAttachments = MTLRenderPipelineColorAttachmentDescriptorArray()
        depthAttachmentPixelFormat = .invalid
        stencilAttachmentPixelFormat = .invalid
    }
}

/// How the vertex function's inputs are laid out in buffers.
open class MTLVertexDescriptor {
    public init() {}
    open private(set) var attributes = MTLVertexAttributeDescriptorArray()
    open private(set) var layouts = MTLVertexBufferLayoutDescriptorArray()
    open func reset() {
        attributes = MTLVertexAttributeDescriptorArray()
        layouts = MTLVertexBufferLayoutDescriptorArray()
    }
}

/// One vertex input: its format, and where it is in which buffer.
open class MTLVertexAttributeDescriptor {
    open var format: MTLVertexFormat = .invalid
    open var offset = 0
    open var bufferIndex = 0
    public init() {}
}

/// A vertex buffer's stride and how often it steps.
open class MTLVertexBufferLayoutDescriptor {
    open var stride = 0
    open var stepFunction: MTLVertexStepFunction = .perVertex
    open var stepRate = 1
    public init() {}
}

/// Vertex attributes by index, made as they are first asked for.
open class MTLVertexAttributeDescriptorArray {
    private var attributes: [Int: MTLVertexAttributeDescriptor] = [:]
    public init() {}
    open subscript(index: Int) -> MTLVertexAttributeDescriptor! {
        get {
            if let attribute = attributes[index] { return attribute }
            let attribute = MTLVertexAttributeDescriptor()
            attributes[index] = attribute
            return attribute
        }
        set { attributes[index] = newValue }
    }
}

/// Vertex buffer layouts by index, made as they are first asked for.
open class MTLVertexBufferLayoutDescriptorArray {
    private var layouts: [Int: MTLVertexBufferLayoutDescriptor] = [:]
    public init() {}
    open subscript(index: Int) -> MTLVertexBufferLayoutDescriptor! {
        get {
            if let layout = layouts[index] { return layout }
            let layout = MTLVertexBufferLayoutDescriptor()
            layouts[index] = layout
            return layout
        }
        set { layouts[index] = newValue }
    }
}

/// The types a vertex attribute can have.
public enum MTLVertexFormat: UInt, Sendable {
    case invalid = 0
    case uchar2 = 1
    case uchar3 = 2
    case uchar4 = 3
    case char2 = 4
    case char3 = 5
    case char4 = 6
    case uchar2Normalized = 7
    case uchar3Normalized = 8
    case uchar4Normalized = 9
    case char2Normalized = 10
    case char3Normalized = 11
    case char4Normalized = 12
    case ushort2 = 13
    case ushort3 = 14
    case ushort4 = 15
    case short2 = 16
    case short3 = 17
    case short4 = 18
    case ushort2Normalized = 19
    case ushort3Normalized = 20
    case ushort4Normalized = 21
    case short2Normalized = 22
    case short3Normalized = 23
    case short4Normalized = 24
    case half2 = 25
    case half3 = 26
    case half4 = 27
    case float = 28
    case float2 = 29
    case float3 = 30
    case float4 = 31
    case int = 32
    case int2 = 33
    case int3 = 34
    case int4 = 35
    case uint = 36
    case uint2 = 37
    case uint3 = 38
    case uint4 = 39
    case int1010102Normalized = 40
    case uint1010102Normalized = 41
    case uchar4Normalized_bgra = 42
    case uchar = 45
    case char = 46
    case ucharNormalized = 47
    case charNormalized = 48
    case ushort = 49
    case short = 50
    case ushortNormalized = 51
    case shortNormalized = 52
    case half = 53
    case floatRG11B10 = 54
    case floatRGB9E5 = 55
}

/// How often a vertex buffer advances.
public enum MTLVertexStepFunction: UInt, Sendable {
    case constant = 0
    case perVertex = 1
    case perInstance = 2
}

/// The depth test and stencil behavior a depth-stencil state is made from.
open class MTLDepthStencilDescriptor {
    open var label: String?
    open var depthCompareFunction: MTLCompareFunction = .always
    open var isDepthWriteEnabled = false
    /// The stencil test for triangles that face the camera, and for those that face away.
    open var frontFaceStencil: MTLStencilDescriptor! = MTLStencilDescriptor()
    open var backFaceStencil: MTLStencilDescriptor! = MTLStencilDescriptor()
    public init() {}
}

/// A stencil test, and what it leaves in the stencil texture.
open class MTLStencilDescriptor {
    open var stencilCompareFunction: MTLCompareFunction = .always
    /// When the stencil test fails; when it passes and the depth test fails; when both pass.
    open var stencilFailureOperation: MTLStencilOperation = .keep
    open var depthFailureOperation: MTLStencilOperation = .keep
    open var depthStencilPassOperation: MTLStencilOperation = .keep
    open var readMask: UInt32 = 0xFFFF_FFFF
    open var writeMask: UInt32 = 0xFFFF_FFFF
    public init() {}
}

public enum MTLStencilOperation: UInt, Sendable {
    case keep = 0
    case zero = 1
    case replace = 2
    case incrementClamp = 3
    case decrementClamp = 4
    case invert = 5
    case incrementWrap = 6
    case decrementWrap = 7
}

/// How a sampler state filters and wraps.
open class MTLSamplerDescriptor {
    open var label: String?
    open var minFilter: MTLSamplerMinMagFilter = .nearest
    open var magFilter: MTLSamplerMinMagFilter = .nearest
    open var mipFilter: MTLSamplerMipFilter = .notMipmapped
    open var sAddressMode: MTLSamplerAddressMode = .clampToEdge
    open var tAddressMode: MTLSamplerAddressMode = .clampToEdge
    open var rAddressMode: MTLSamplerAddressMode = .clampToEdge
    open var normalizedCoordinates = true
    open var maxAnisotropy = 1
    public init() {}
}

public enum MTLSamplerMinMagFilter: UInt, Sendable {
    case nearest = 0
    case linear = 1
}

public enum MTLSamplerMipFilter: UInt, Sendable {
    case notMipmapped = 0
    case nearest = 1
    case linear = 2
}

public enum MTLSamplerAddressMode: UInt, Sendable {
    case clampToEdge = 0
    case mirrorClampToEdge = 1
    case `repeat` = 2
    case mirrorRepeat = 3
    case clampToZero = 4
    case clampToBorderColor = 5
}

public enum MTLCompareFunction: UInt, Sendable {
    case never = 0
    case less = 1
    case equal = 2
    case lessEqual = 3
    case greater = 4
    case notEqual = 5
    case greaterEqual = 6
    case always = 7
}

public enum MTLBlendFactor: UInt, Sendable {
    case zero = 0
    case one = 1
    case sourceColor = 2
    case oneMinusSourceColor = 3
    case sourceAlpha = 4
    case oneMinusSourceAlpha = 5
    case destinationColor = 6
    case oneMinusDestinationColor = 7
    case destinationAlpha = 8
    case oneMinusDestinationAlpha = 9
    case sourceAlphaSaturated = 10
    case blendColor = 11
    case oneMinusBlendColor = 12
    case blendAlpha = 13
    case oneMinusBlendAlpha = 14
}

public enum MTLBlendOperation: UInt, Sendable {
    case add = 0
    case subtract = 1
    case reverseSubtract = 2
    case min = 3
    case max = 4
}

/// Which color channels a pipeline writes.
public struct MTLColorWriteMask: OptionSet, Sendable, Hashable {
    public let rawValue: UInt
    public init(rawValue: UInt) { self.rawValue = rawValue }
    public static let red = MTLColorWriteMask(rawValue: 0x8)
    public static let green = MTLColorWriteMask(rawValue: 0x4)
    public static let blue = MTLColorWriteMask(rawValue: 0x2)
    public static let alpha = MTLColorWriteMask(rawValue: 0x1)
    public static let all = MTLColorWriteMask(rawValue: 0xf)
}

// MARK: - Render passes

/// What a render pass does with an attachment when it starts.
public enum MTLLoadAction: UInt, Sendable {
    case dontCare = 0
    case load = 1
    case clear = 2
}

/// What a render pass does with an attachment when it ends.
public enum MTLStoreAction: UInt, Sendable {
    case dontCare = 0
    case store = 1
    case multisampleResolve = 2
    case storeAndMultisampleResolve = 3
    case unknown = 4
    case customSampleDepthStore = 5
}

/// A render pass's target texture and what happens to it.
open class MTLRenderPassAttachmentDescriptor {
    open var texture: (any MTLTexture)?
    open var level = 0
    open var slice = 0
    open var loadAction: MTLLoadAction = .dontCare
    open var storeAction: MTLStoreAction = .dontCare
    open var resolveTexture: (any MTLTexture)?
    public init() {}
}

open class MTLRenderPassColorAttachmentDescriptor: MTLRenderPassAttachmentDescriptor {
    open var clearColor = MTLClearColor()
}

open class MTLRenderPassDepthAttachmentDescriptor: MTLRenderPassAttachmentDescriptor {
    open var clearDepth = 1.0
}

open class MTLRenderPassStencilAttachmentDescriptor: MTLRenderPassAttachmentDescriptor {
    open var clearStencil: UInt32 = 0
}

/// A render pass's color attachments by index, made as they are first asked for.
open class MTLRenderPassColorAttachmentDescriptorArray {
    private var attachments: [Int: MTLRenderPassColorAttachmentDescriptor] = [:]
    public init() {}
    open subscript(index: Int) -> MTLRenderPassColorAttachmentDescriptor! {
        get {
            if let attachment = attachments[index] { return attachment }
            let attachment = MTLRenderPassColorAttachmentDescriptor()
            attachments[index] = attachment
            return attachment
        }
        set { attachments[index] = newValue }
    }
}

/// The targets a render pass draws into.
open class MTLRenderPassDescriptor {
    open private(set) var colorAttachments = MTLRenderPassColorAttachmentDescriptorArray()
    open var depthAttachment: MTLRenderPassDepthAttachmentDescriptor! = MTLRenderPassDepthAttachmentDescriptor()
    open var stencilAttachment: MTLRenderPassStencilAttachmentDescriptor! = MTLRenderPassStencilAttachmentDescriptor()
    open var renderTargetWidth = 0
    open var renderTargetHeight = 0
    public init() {}
}

// MARK: - Commands

/// A queue of command buffers a device runs in order.
public protocol MTLCommandQueue: AnyObject, Sendable {
    var label: String? { get set }
    var device: any MTLDevice { get }
    func makeCommandBuffer() -> (any MTLCommandBuffer)?
}

/// A drawable an app shows once its commands have run.
public protocol MTLDrawable: AnyObject, Sendable {
    func present()
}

/// The commands for one frame or piece of work.
public protocol MTLCommandBuffer: AnyObject, Sendable {
    var label: String? { get set }
    var device: any MTLDevice { get }
    var status: MTLCommandBufferStatus { get }
    var error: (any Error)? { get }
    func makeRenderCommandEncoder(descriptor renderPassDescriptor: MTLRenderPassDescriptor) -> (any MTLRenderCommandEncoder)?
    func makeComputeCommandEncoder() -> (any MTLComputeCommandEncoder)?
    func makeBlitCommandEncoder() -> (any MTLBlitCommandEncoder)?
    func present(_ drawable: any MTLDrawable)
    func addCompletedHandler(_ block: @escaping @Sendable (any MTLCommandBuffer) -> Void)
    func commit()
    func waitUntilCompleted()
}

/// Where a command buffer is in its life.
public enum MTLCommandBufferStatus: UInt, Sendable {
    case notEnqueued = 0
    case enqueued = 1
    case committed = 2
    case scheduled = 3
    case completed = 4
    case error = 5
}

/// Writes commands into a command buffer until it ends.
public protocol MTLCommandEncoder: AnyObject {
    var label: String? { get set }
    var device: any MTLDevice { get }
    func endEncoding()
}

/// The primitives a draw assembles from its vertices.
public enum MTLPrimitiveType: UInt, Sendable {
    case point = 0
    case line = 1
    case lineStrip = 2
    case triangle = 3
    case triangleStrip = 4
}

/// Which faces a draw leaves out.
public enum MTLCullMode: UInt, Sendable {
    case none = 0
    case front = 1
    case back = 2
}

/// Which way round a front face's vertices go.
public enum MTLWinding: UInt, Sendable {
    case clockwise = 0
    case counterClockwise = 1
}

/// Whether triangles are filled or drawn as lines.
public enum MTLTriangleFillMode: UInt, Sendable {
    case fill = 0
    case lines = 1
}

/// The size of each index in an index buffer.
public enum MTLIndexType: UInt, Sendable {
    case uint16 = 0
    case uint32 = 1
}

/// Draw commands, with the state, buffers and textures they use.
public protocol MTLRenderCommandEncoder: MTLCommandEncoder {
    func setRenderPipelineState(_ pipelineState: any MTLRenderPipelineState)
    func setDepthStencilState(_ depthStencilState: (any MTLDepthStencilState)?)
    func setCullMode(_ cullMode: MTLCullMode)
    func setFrontFacing(_ frontFacingWinding: MTLWinding)
    func setTriangleFillMode(_ fillMode: MTLTriangleFillMode)
    func setViewport(_ viewport: MTLViewport)
    func setScissorRect(_ rect: MTLScissorRect)
    func setVertexBuffer(_ buffer: (any MTLBuffer)?, offset: Int, index: Int)
    func setVertexBytes(_ bytes: UnsafeRawPointer, length: Int, index: Int)
    func setVertexTexture(_ texture: (any MTLTexture)?, index: Int)
    func setFragmentBuffer(_ buffer: (any MTLBuffer)?, offset: Int, index: Int)
    func setFragmentBytes(_ bytes: UnsafeRawPointer, length: Int, index: Int)
    func setFragmentTexture(_ texture: (any MTLTexture)?, index: Int)
    func setFragmentSamplerState(_ sampler: (any MTLSamplerState)?, index: Int)
    func drawPrimitives(type primitiveType: MTLPrimitiveType, vertexStart: Int, vertexCount: Int)
    func drawPrimitives(type primitiveType: MTLPrimitiveType, vertexStart: Int, vertexCount: Int, instanceCount: Int)
    func drawIndexedPrimitives(type primitiveType: MTLPrimitiveType, indexCount: Int, indexType: MTLIndexType,
                               indexBuffer: any MTLBuffer, indexBufferOffset: Int)
}

/// Compute commands, with the buffers and textures they use.
public protocol MTLComputeCommandEncoder: MTLCommandEncoder {
    func setComputePipelineState(_ state: any MTLComputePipelineState)
    func setBuffer(_ buffer: (any MTLBuffer)?, offset: Int, index: Int)
    func setBytes(_ bytes: UnsafeRawPointer, length: Int, index: Int)
    func setTexture(_ texture: (any MTLTexture)?, index: Int)
    func dispatchThreadgroups(_ threadgroupsPerGrid: MTLSize, threadsPerThreadgroup: MTLSize)
    func dispatchThreads(_ threadsPerGrid: MTLSize, threadsPerThreadgroup: MTLSize)
}

/// Copy commands between buffers and textures.
public protocol MTLBlitCommandEncoder: MTLCommandEncoder {
    func copy(from sourceBuffer: any MTLBuffer, sourceOffset: Int, to destinationBuffer: any MTLBuffer,
              destinationOffset: Int, size: Int)
    func generateMipmaps(for texture: any MTLTexture)
}
#endif
