import Foundation
import MetalKit
import SwiftUI

/// What the renderers share: a queue, a clock and a way to make pipelines.
class Renderer: NSObject, MTKViewDelegate {
    let device: any MTLDevice
    let queue: any MTLCommandQueue
    private(set) var frame = 0
    var time: Float { Float(frame) / 60 }

    init(_ device: any MTLDevice) {
        self.device = device
        queue = device.makeCommandQueue()!
        super.init()
    }

    func prepare(_ view: MTKView) {}
    func encode(_ view: MTKView, _ buffer: any MTLCommandBuffer) {}

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}
    func draw(in view: MTKView) {
        guard let buffer = queue.makeCommandBuffer() else { return }
        encode(view, buffer)
        if let drawable = view.currentDrawable { buffer.present(drawable) }
        buffer.commit()
        frame += 1
    }


    func aspect(_ view: MTKView) -> Float { Float(view.drawableSize.width / max(view.drawableSize.height, 1)) }
}

func perspective(_ fovy: Float, _ aspect: Float, _ near: Float, _ far: Float) -> simd_float4x4 {
    let y = 1 / tan(fovy / 2), z = far / (near - far)
    return simd_float4x4(columns: (SIMD4(y / aspect, 0, 0, 0), SIMD4(0, y, 0, 0), SIMD4(0, 0, z, -1), SIMD4(0, 0, z * near, 0)))
}
func rotation(_ angle: Float, _ axis: SIMD3<Float>) -> simd_float4x4 {
    let a = axis / (axis.x * axis.x + axis.y * axis.y + axis.z * axis.z).squareRoot(), c = cos(angle), s = sin(angle), t = 1 - c
    return simd_float4x4(columns: (
        SIMD4(t * a.x * a.x + c, t * a.x * a.y + s * a.z, t * a.x * a.z - s * a.y, 0),
        SIMD4(t * a.x * a.y - s * a.z, t * a.y * a.y + c, t * a.y * a.z + s * a.x, 0),
        SIMD4(t * a.x * a.z + s * a.y, t * a.y * a.z - s * a.x, t * a.z * a.z + c, 0), SIMD4(0, 0, 0, 1)))
}
func translation(_ x: Float, _ y: Float, _ z: Float) -> simd_float4x4 {
    simd_float4x4(columns: (SIMD4(1, 0, 0, 0), SIMD4(0, 1, 0, 0), SIMD4(0, 0, 1, 0), SIMD4(x, y, z, 1)))
}

// MARK: - Cubes: vertex descriptors, instances, textures with mipmaps, depth, multisampling

final class Cubes: Renderer {
    struct Vertex { var position: SIMD3<Float>, normal: SIMD3<Float>, uv: SIMD2<Float> }
    struct Instance { var x: Float, y: Float, z: Float, scale: Float, color: SIMD4<UInt8>, spin: Float }
    struct Uniforms { var viewProjection: simd_float4x4, model: simd_float4x4, light: SIMD3<Float>, time: Float }

    static let source = """
    #include <metal_stdlib>
    using namespace metal;

    struct Vertex { float3 position [[attribute(0)]]; float3 normal [[attribute(1)]]; float2 uv [[attribute(2)]]; };
    struct Instance { packed_float3 offset; float scale; uchar4 color; float spin; };
    struct Uniforms { float4x4 viewProjection; float4x4 model; float3 light; float time; };
    struct Varyings { float4 position [[position]]; float3 normal; float2 uv; half4 color; };

    static float3 turn(float3 p, float angle) {
        float c = cos(angle), s = sin(angle);
        return float3(c * p.x + s * p.z, p.y, c * p.z - s * p.x);
    }

    vertex Varyings cube_vertex(Vertex in [[stage_in]], const device Instance *instances [[buffer(1)]],
                                constant Uniforms &uniforms [[buffer(2)]], uint iid [[instance_id]]) {
        const device Instance &one = instances[iid];
        float angle = one.spin * uniforms.time;
        float3 world = turn(in.position * one.scale, angle) + float3(one.offset);
        Varyings out;
        out.position = uniforms.viewProjection * uniforms.model * float4(world, 1);
        out.normal = (uniforms.model * float4(turn(in.normal, angle), 0)).xyz;
        out.uv = in.uv;
        out.color = half4(one.color) / 255.0h;
        return out;
    }

    fragment half4 cube_fragment(Varyings in [[stage_in]], constant Uniforms &uniforms [[buffer(2)]],
                                 texture2d<half> checks [[texture(0)]], sampler smooth [[sampler(0)]]) {
        float3 n = normalize(in.normal);
        float3 l = normalize(uniforms.light);
        half diffuse = half(saturate(dot(n, l)));
        half shine = half(powr(saturate(dot(reflect(-l, n), float3(0, 0, 1))), 24.0));
        half3 base = checks.sample(smooth, in.uv).rgb * in.color.rgb;
        return half4(base * (0.25h + 0.75h * diffuse) + shine * 0.4h, 1);
    }
    """

    let state: any MTLRenderPipelineState
    let depth: any MTLDepthStencilState
    let sampler: any MTLSamplerState
    let vertices: any MTLBuffer, indices: any MTLBuffer, instances: any MTLBuffer
    let checks: any MTLTexture
    let count = 512

    override init(_ device: any MTLDevice) {
        do {
            let library = try device.makeLibrary(source: Self.source, options: nil)
            let layout = MTLVertexDescriptor()
            for (index, format, offset) in [(0, MTLVertexFormat.float3, 0), (1, .float3, 16), (2, .float2, 32)] {
                layout.attributes[index].format = format
                layout.attributes[index].offset = offset
                layout.attributes[index].bufferIndex = 0
            }
            layout.layouts[0].stride = MemoryLayout<Vertex>.stride
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.vertexFunction = library.makeFunction(name: "cube_vertex")
            descriptor.fragmentFunction = library.makeFunction(name: "cube_fragment")
            descriptor.vertexDescriptor = layout
            descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
            descriptor.depthAttachmentPixelFormat = .depth32Float
            descriptor.rasterSampleCount = 4
            state = try device.makeRenderPipelineState(descriptor: descriptor)
        } catch { fatalError("cubes: \(error)") }
        let testing = MTLDepthStencilDescriptor()
        testing.depthCompareFunction = .less
        testing.isDepthWriteEnabled = true
        depth = device.makeDepthStencilState(descriptor: testing)!
        let smooth = MTLSamplerDescriptor()
        smooth.minFilter = .linear
        smooth.magFilter = .linear
        smooth.mipFilter = .linear
        smooth.maxAnisotropy = 4
        sampler = device.makeSamplerState(descriptor: smooth)!

        // Six faces of four corners, seen from outside with the corners clockwise.
        var corners: [Vertex] = [], order: [UInt16] = []
        for (normal, up) in [(SIMD3<Float>(0, 0, 1), SIMD3<Float>(0, 1, 0)), (SIMD3(0, 0, -1), SIMD3(0, 1, 0)), (SIMD3(1, 0, 0), SIMD3(0, 1, 0)), (SIMD3(-1, 0, 0), SIMD3(0, 1, 0)), (SIMD3(0, 1, 0), SIMD3(0, 0, -1)), (SIMD3(0, -1, 0), SIMD3(0, 0, 1))] {
            let right = SIMD3(up.y * normal.z - up.z * normal.y, up.z * normal.x - up.x * normal.z, up.x * normal.y - up.y * normal.x)
            let base = UInt16(corners.count)
            for (x, y) in [(Float(-1), Float(1)), (1, 1), (1, -1), (-1, -1)] {
                corners.append(Vertex(position: (normal + right * x + up * y) * 0.5, normal: normal, uv: SIMD2(x + 1, 1 - y)))
            }
            order += [0, 1, 2, 0, 2, 3].map { base + $0 }
        }
        vertices = device.makeBuffer(bytes: corners, length: MemoryLayout<Vertex>.stride * corners.count, options: [])!
        indices = device.makeBuffer(bytes: order, length: 2 * order.count, options: [])!
        var all: [Instance] = []
        for n in 0..<count {
            let x = Float(n % 8) - 3.5, y = Float(n / 8 % 8) - 3.5, z = Float(n / 64) - 3.5
            all.append(Instance(x: x * 1.4, y: y * 1.4, z: z * 1.4, scale: 0.75, color: SIMD4(UInt8(90 + n % 8 * 22), UInt8(90 + n / 8 % 8 * 22), UInt8(90 + n / 64 * 22), 255), spin: Float(n % 5) * 0.4 - 0.8))
        }
        instances = device.makeBuffer(bytes: all, length: MemoryLayout<Instance>.stride * count, options: [])!

        let size = 64
        let picture = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: size, height: size, mipmapped: true)
        checks = device.makeTexture(descriptor: picture)!
        var pixels = [UInt8](repeating: 255, count: size * size * 4)
        for y in 0..<size { for x in 0..<size where (x / 16 + y / 16) % 2 == 1 { for c in 0..<3 { pixels[(y * size + x) * 4 + c] = 150 } } }
        checks.replace(region: MTLRegionMake2D(0, 0, size, size), mipmapLevel: 0, withBytes: pixels, bytesPerRow: size * 4)
        super.init(device)
        if let buffer = queue.makeCommandBuffer(), let blit = buffer.makeBlitCommandEncoder() {
            blit.generateMipmaps(for: checks)
            blit.endEncoding()
            buffer.commit()
        }
    }

    override func prepare(_ view: MTKView) {
        view.depthStencilPixelFormat = .depth32Float
        view.sampleCount = 4
        view.clearColor = MTLClearColor(red: 0.93, green: 0.95, blue: 0.98, alpha: 1)
    }

    override func encode(_ view: MTKView, _ buffer: any MTLCommandBuffer) {
        guard let pass = view.currentRenderPassDescriptor, let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        let near = max(1, 1.2 / aspect(view))
        var uniforms = Uniforms(viewProjection: perspective(0.8, aspect(view), 0.5, 80) * translation(0, 0, -19 * near), model: rotation(time * 0.4, SIMD3(0.3, 1, 0.2)), light: SIMD3(0.5, 0.8, 1), time: time)
        encoder.setRenderPipelineState(state)
        encoder.setDepthStencilState(depth)
        encoder.setCullMode(.back)
        encoder.setVertexBuffer(vertices, offset: 0, index: 0)
        encoder.setVertexBuffer(instances, offset: 0, index: 1)
        encoder.setVertexBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 2)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<Uniforms>.stride, index: 2)
        encoder.setFragmentTexture(checks, index: 0)
        encoder.setFragmentSamplerState(sampler, index: 0)
        encoder.drawIndexedPrimitives(type: .triangle, indexCount: 36, indexType: .uint16, indexBuffer: indices, indexBufferOffset: 0, instanceCount: count)
        encoder.endEncoding()
    }
}

// MARK: - Particles: a compute kernel, atomics, points

final class Particles: Renderer {
    struct Params { var size: SIMD2<Float>, attractor: SIMD2<Float>, delta: Float, count: UInt32, scale: Float }
    static let source = """
    #include <metal_stdlib>
    using namespace metal;

    struct Particle { float2 position; float2 velocity; half4 color; float life; ushort seed; };
    struct Params { float2 size; float2 attractor; float delta; uint count; float scale; };

    static uint scramble(uint s) { s = (s ^ 61) ^ (s >> 16); s *= 9; s ^= s >> 4; s *= 0x27d4eb2d; return s ^ (s >> 15); }
    static float random(thread uint &state) { state = scramble(state); return float(state) / 4294967295.0; }

    kernel void move_particles(device Particle *particles [[buffer(0)]], constant Params &params [[buffer(1)]],
                               device atomic_uint &born [[buffer(2)]], uint id [[thread_position_in_grid]]) {
        device Particle &p = particles[id];
        p.life -= params.delta;
        if (p.life <= 0) {
            uint state = id * 1973u + uint(params.attractor.x * 7.0) + p.seed;
            float angle = random(state) * 2 * M_PI_F, speed = 20 + 180 * random(state);
            p.position = params.size * 0.5;
            p.velocity = float2(cos(angle), sin(angle)) * speed * params.scale;
            p.life = 1 + 5 * random(state);
            float t = random(state);
            p.color = half4(half3(mix(float3(0.1, 0.35, 1.0), float3(1.0, 0.35, 0.2), t)), 1) * 0.6h;
            p.seed = ushort(state);
            atomic_fetch_add_explicit(&born, 1, memory_order_relaxed);
        }
        float2 toward = params.attractor - p.position;
        float d = max(length(toward), 30.0 * params.scale);
        p.velocity += toward / d * (9000.0 * params.scale * params.scale / d) * params.delta;
        p.velocity *= 1 - 0.25 * params.delta;
        p.position += p.velocity * params.delta;
        if (p.position.x < 0 || p.position.x > params.size.x) p.velocity.x = -p.velocity.x;
        if (p.position.y < 0 || p.position.y > params.size.y) p.velocity.y = -p.velocity.y;
        p.position = clamp(p.position, 0.0, params.size);
    }

    struct Dot { float4 position [[position]]; float size [[point_size]]; half4 color; };

    vertex Dot particle_vertex(const device Particle *particles [[buffer(0)]], constant Params &params [[buffer(1)]], uint vid [[vertex_id]]) {
        Particle p = particles[vid];
        float2 clip = p.position / params.size * 2 - 1;
        Dot out;
        out.position = float4(clip.x, -clip.y, 0, 1);
        out.size = 3.0 * params.scale;
        out.color = p.color * half(saturate(p.life));
        return out;
    }

    fragment half4 particle_fragment(Dot in [[stage_in]], float2 at [[point_coord]]) {
        return in.color * half(1 - smoothstep(0.6, 1.0, length(at - 0.5) * 2));
    }
    """

    let compute: any MTLComputePipelineState
    let state: any MTLRenderPipelineState
    let particles: any MTLBuffer, born: any MTLBuffer
    let count = Options.count ?? 100_000
    /// How many the kernel has made, as its atomic counter came back to the app.
    static nonisolated(unsafe) var born: UInt32 = 0

    override init(_ device: any MTLDevice) {
        do {
            let library = try device.makeLibrary(source: Self.source, options: nil)
            compute = try device.makeComputePipelineState(function: library.makeFunction(name: "move_particles")!)
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.vertexFunction = library.makeFunction(name: "particle_vertex")
            descriptor.fragmentFunction = library.makeFunction(name: "particle_fragment")
            let color = descriptor.colorAttachments[0]!
            color.pixelFormat = .bgra8Unorm
            color.isBlendingEnabled = true
            color.sourceRGBBlendFactor = .one
            color.destinationRGBBlendFactor = .one
            color.sourceAlphaBlendFactor = .one
            color.destinationAlphaBlendFactor = .one
            state = try device.makeRenderPipelineState(descriptor: descriptor)
        } catch { fatalError("particles: \(error)") }
        particles = device.makeBuffer(length: 32 * count, options: .storageModePrivate)!
        born = device.makeBuffer(length: 4, options: .storageModeShared)!
        super.init(device)
    }

    override func prepare(_ view: MTKView) { view.clearColor = MTLClearColor(red: 0.02, green: 0.02, blue: 0.05, alpha: 1) }

    override func encode(_ view: MTKView, _ buffer: any MTLCommandBuffer) {
        let size = SIMD2(Float(view.drawableSize.width), Float(view.drawableSize.height)), scale = Float(view.contentScaleFactor)
        let reach = min(size.x, size.y) * 0.3
        var params = Params(size: size, attractor: size / 2 + SIMD2(cos(time * 0.7), sin(time * 1.1)) * reach, delta: 1 / 60, count: UInt32(count), scale: scale)
        if let encoder = buffer.makeComputeCommandEncoder() {
            encoder.setComputePipelineState(compute)
            encoder.setBuffer(particles, offset: 0, index: 0)
            encoder.setBytes(&params, length: MemoryLayout<Params>.stride, index: 1)
            encoder.setBuffer(born, offset: 0, index: 2)
            encoder.dispatchThreads(MTLSizeMake(count, 1, 1), threadsPerThreadgroup: MTLSizeMake(min(64, compute.maxTotalThreadsPerThreadgroup), 1, 1))
            encoder.endEncoding()
        }
        if let pass = view.currentRenderPassDescriptor, let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) {
            encoder.setRenderPipelineState(state)
            encoder.setVertexBuffer(particles, offset: 0, index: 0)
            encoder.setVertexBytes(&params, length: MemoryLayout<Params>.stride, index: 1)
            encoder.drawPrimitives(type: .point, vertexStart: 0, vertexCount: count)
            encoder.endEncoding()
        }
        if frame % 30 == 0 {
            let counter = born
            buffer.addCompletedHandler { _ in
                Particles.born = counter.contents().load(as: UInt32.self)
                if Particles.born > 0, !Particles.told { Particles.told = true; print("Metal demo: the kernel made \(Particles.born) particles") }
            }
        }
    }
    static nonisolated(unsafe) var told = false
}

// MARK: - Fractal: a compute kernel that writes the drawable

final class Fractal: Renderer {
    static let source = """
    #include <metal_stdlib>
    using namespace metal;

    kernel void fractal(texture2d<float, access::write> out [[texture(0)]], constant float &time [[buffer(0)]], uint2 gid [[thread_position_in_grid]]) {
        float2 size = float2(out.get_width(), out.get_height());
        float2 z = (float2(gid) + 0.5 - size * 0.5) / min(size.x, size.y) * 2.6;
        float2 c = 0.7885 * float2(cos(time * 0.3 + 2.4), sin(time * 0.3 + 2.4));
        int n = 0;
        const int most = 160;
        while (n < most && length_squared(z) < 16) { z = float2(z.x * z.x - z.y * z.y, 2 * z.x * z.y) + c; n++; }
        float t = n == most ? 0 : (n + 1 - log2(max(1.0, log2(length(z))))) / most;
        float3 color = n == most ? float3(0.02, 0.02, 0.06) : 0.5 + 0.5 * cos(6.28318 * (t * 3 + float3(0.55, 0.65, 0.8)));
        out.write(float4(color, 1), gid);
    }
    """
    let compute: any MTLComputePipelineState

    override init(_ device: any MTLDevice) {
        do {
            let library = try device.makeLibrary(source: Self.source, options: nil)
            compute = try device.makeComputePipelineState(function: library.makeFunction(name: "fractal")!)
        } catch { fatalError("fractal: \(error)") }
        super.init(device)
    }

    override func prepare(_ view: MTKView) { view.framebufferOnly = false }

    override func encode(_ view: MTKView, _ buffer: any MTLCommandBuffer) {
        guard let drawable = view.currentDrawable, let encoder = buffer.makeComputeCommandEncoder() else { return }
        var time = time
        encoder.setComputePipelineState(compute)
        encoder.setTexture(drawable.texture, index: 0)
        encoder.setBytes(&time, length: 4, index: 0)
        encoder.dispatchThreads(MTLSizeMake(drawable.texture.width, drawable.texture.height, 1), threadsPerThreadgroup: MTLSizeMake(8, 8, 1))
        encoder.endEncoding()
    }
}

// MARK: - Glow: render to a texture, blur it with compute, combine

final class Glow: Renderer {
    static let source = """
    #include <metal_stdlib>
    using namespace metal;

    struct Screen { float4 position [[position]]; float2 uv; };
    vertex Screen screen_vertex(uint vid [[vertex_id]]) {
        Screen out;
        out.uv = float2((vid << 1) & 2, vid & 2);
        out.position = float4(out.uv * float2(2, -2) + float2(-1, 1), 0, 1);
        return out;
    }
    struct Ring { float4 position [[position]]; float2 at; half4 color; };
    constant float2 corners[4] = { float2(-1, -1), float2(1, -1), float2(-1, 1), float2(1, 1) };
    vertex Ring ring_vertex(uint vid [[vertex_id]], uint iid [[instance_id]], constant float2 &aspect_time [[buffer(0)]]) {
        float a = iid * 0.7854 + aspect_time.y, r = 0.55 + 0.1 * sin(aspect_time.y * 2 + iid);
        Ring out;
        out.at = corners[vid];
        float2 p = float2(cos(a), sin(a)) * r + out.at * 0.13;
        out.position = float4(p / max(float2(aspect_time.x, 1 / aspect_time.x), 1.0), 0, 1);
        out.color = half4(half3(0.5 + 0.5 * cos(float3(0, 2.1, 4.2) + iid * 0.8)), 1);
        return out;
    }
    fragment half4 ring_fragment(Ring in [[stage_in]]) {
        float d = length(in.at), w = fwidth(d);
        half on = half(smoothstep(1.0, 1.0 - 2 * w, d) * smoothstep(0.62 - w, 0.62 + w, d));
        return in.color * on;
    }
    constant int reach = 12;
    static half4 blurred(texture2d<half, access::read> from, int2 at, int2 step) {
        int2 most = int2(from.get_width(), from.get_height()) - 1;
        half4 sum = 0;
        float total = 0;
        for (int i = -reach; i <= reach; i++) {
            float w = exp(-float(i * i) / 60.0);
            sum += from.read(uint2(clamp(at + step * i, int2(0), most))) * half(w);
            total += w;
        }
        return sum / half(total);
    }
    kernel void blur_across(texture2d<half, access::read> from [[texture(0)]], texture2d<half, access::write> to [[texture(1)]], uint2 gid [[thread_position_in_grid]]) {
        to.write(blurred(from, int2(gid), int2(1, 0)), gid);
    }
    kernel void blur_down(texture2d<half, access::read> from [[texture(0)]], texture2d<half, access::write> to [[texture(1)]], uint2 gid [[thread_position_in_grid]]) {
        to.write(blurred(from, int2(gid), int2(0, 1)), gid);
    }
    fragment half4 combine_fragment(Screen in [[stage_in]], texture2d<half> sharp [[texture(0)]], texture2d<half> soft [[texture(1)]]) {
        constexpr sampler smooth(filter::linear, address::clamp_to_edge);
        half3 ground = mix(half3(0.05, 0.04, 0.12), half3(0.02, 0.02, 0.05), half(in.uv.y));
        half4 a = sharp.sample(smooth, in.uv), b = soft.sample(smooth, in.uv);
        return half4(ground * (1 - a.a) + a.rgb + b.rgb * 1.8h, 1);
    }
    """
    let rings: any MTLRenderPipelineState, combine: any MTLRenderPipelineState
    let across: any MTLComputePipelineState, down: any MTLComputePipelineState
    var textures: [any MTLTexture] = []

    override init(_ device: any MTLDevice) {
        do {
            let library = try device.makeLibrary(source: Self.source, options: nil)
            func render(_ vertex: String, _ fragment: String, _ format: MTLPixelFormat, blends: Bool) throws -> any MTLRenderPipelineState {
                let descriptor = MTLRenderPipelineDescriptor()
                descriptor.vertexFunction = library.makeFunction(name: vertex)
                descriptor.fragmentFunction = library.makeFunction(name: fragment)
                let color = descriptor.colorAttachments[0]!
                color.pixelFormat = format
                color.isBlendingEnabled = blends
                color.destinationRGBBlendFactor = .oneMinusSourceAlpha
                color.destinationAlphaBlendFactor = .oneMinusSourceAlpha
                return try device.makeRenderPipelineState(descriptor: descriptor)
            }
            rings = try render("ring_vertex", "ring_fragment", .rgba16Float, blends: true)
            combine = try render("screen_vertex", "combine_fragment", .bgra8Unorm_srgb, blends: false)
            across = try device.makeComputePipelineState(function: library.makeFunction(name: "blur_across")!)
            down = try device.makeComputePipelineState(function: library.makeFunction(name: "blur_down")!)
        } catch { fatalError("glow: \(error)") }
        super.init(device)
    }

    override func prepare(_ view: MTKView) { view.colorPixelFormat = .bgra8Unorm_srgb }

    override func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float, width: max(1, Int(size.width) / 2), height: max(1, Int(size.height) / 2), mipmapped: false)
        descriptor.usage = [.shaderRead, .shaderWrite, .renderTarget]
        descriptor.storageMode = .private
        textures = (0..<3).compactMap { _ in device.makeTexture(descriptor: descriptor) }
    }

    override func encode(_ view: MTKView, _ buffer: any MTLCommandBuffer) {
        guard textures.count == 3 else { return }
        let first = MTLRenderPassDescriptor()
        first.colorAttachments[0].texture = textures[0]
        first.colorAttachments[0].loadAction = .clear
        first.colorAttachments[0].storeAction = .store
        first.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        if let encoder = buffer.makeRenderCommandEncoder(descriptor: first) {
            var numbers = SIMD2(aspect(view), time)
            encoder.setRenderPipelineState(rings)
            encoder.setVertexBytes(&numbers, length: 8, index: 0)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: 8)
            encoder.endEncoding()
        }
        if let encoder = buffer.makeComputeCommandEncoder() {
            for (state, from, to) in [(across, 0, 1), (down, 1, 2)] {
                encoder.setComputePipelineState(state)
                encoder.setTexture(textures[from], index: 0)
                encoder.setTexture(textures[to], index: 1)
                encoder.dispatchThreads(MTLSizeMake(textures[0].width, textures[0].height, 1), threadsPerThreadgroup: MTLSizeMake(8, 8, 1))
            }
            encoder.endEncoding()
        }
        if let pass = view.currentRenderPassDescriptor, let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) {
            encoder.setRenderPipelineState(combine)
            encoder.setFragmentTexture(textures[0], index: 0)
            encoder.setFragmentTexture(textures[2], index: 1)
            encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            encoder.endEncoding()
        }
    }
}

// MARK: - Swarm: what both devices can draw, for comparing them

final class Swarm: Renderer {
    struct One { var place: SIMD4<Float>, color: SIMD4<Float> }
    static let source = """
    #include <metal_stdlib>
    using namespace metal;

    struct One { float4 place; float4 color; };
    struct Out { float4 position [[position]]; float2 at; half4 color; };

    vertex Out swarm_vertex(uint vid [[vertex_id]], constant One &one [[buffer(0)]]) {
        float2 corner = float2(vid & 1, vid >> 1) * 2.0 - 1.0;
        Out out;
        out.position = float4(one.place.xy + corner * one.place.zw, 0.5, 1);
        out.at = corner;
        out.color = half4(one.color);
        return out;
    }
    vertex Out crowd_vertex(uint vid [[vertex_id]], uint iid [[instance_id]], const device float4 *places [[buffer(0)]], constant float4 &size [[buffer(1)]]) {
        float2 corner = float2(vid & 1, vid >> 1) * 2.0 - 1.0;
        float4 one = places[iid];
        Out out;
        out.position = float4(one.xy + corner * size.xy, 0.5, 1);
        out.at = corner;
        out.color = half4(0.5 + 0.5 * cos(one.z + 0.0), 0.4, 0.5 + 0.5 * sin(one.z), 1);
        return out;
    }
    fragment half4 swarm_fragment(Out in [[stage_in]]) {
        float d = dot(in.at, in.at);
        float a = 1.0 - smoothstep(0.7, 1.0, d);
        return half4(in.color.rgb, 1) * half(a);
    }
    """
    let state: any MTLRenderPipelineState
    let isCrowd = Options.value("kind") == "instances"
    let count = Options.count ?? 2000
    let places: any MTLBuffer

    override init(_ device: any MTLDevice) {
        do {
            let library = try device.makeLibrary(source: Self.source, options: nil)
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.vertexFunction = library.makeFunction(name: Options.value("kind") == "instances" ? "crowd_vertex" : "swarm_vertex")
            descriptor.fragmentFunction = library.makeFunction(name: "swarm_fragment")
            let color = descriptor.colorAttachments[0]!
            color.pixelFormat = .bgra8Unorm
            color.isBlendingEnabled = true
            color.destinationRGBBlendFactor = .oneMinusSourceAlpha
            color.destinationAlphaBlendFactor = .oneMinusSourceAlpha
            state = try device.makeRenderPipelineState(descriptor: descriptor)
        } catch { fatalError("swarm: \(error)") }
        places = device.makeBuffer(length: 16 * count, options: .storageModeShared)!
        super.init(device)
    }

    override func prepare(_ view: MTKView) { view.clearColor = MTLClearColor(red: 1, green: 1, blue: 1, alpha: 1) }

    override func encode(_ view: MTKView, _ buffer: any MTLCommandBuffer) {
        guard let pass = view.currentRenderPassDescriptor, let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        let ratio = aspect(view), side: Float = 0.6 / Float(count).squareRoot()
        encoder.setRenderPipelineState(state)
        func place(_ n: Int) -> SIMD2<Float> {
            let turn = Float(n) * 2.39996 + time * 0.3, out = (Float(n) / Float(count)).squareRoot() * 0.92
            return SIMD2(cos(turn) * out / max(ratio, 1), sin(turn) * out * min(ratio, 1))
        }
        if isCrowd {
            let all = places.contents().bindMemory(to: SIMD4<Float>.self, capacity: count)
            for n in 0..<count { let p = place(n); all[n] = SIMD4(p.x, p.y, Float(n) * 0.01, 0) }
            var size = SIMD4(side / max(ratio, 1), side * min(ratio, 1), 0, 0)
            encoder.setVertexBuffer(places, offset: 0, index: 0)
            encoder.setVertexBytes(&size, length: 16, index: 1)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: count)
        } else {
            for n in 0..<count {
                let p = place(n), hue = Float(n) * 0.01
                var one = One(place: SIMD4(p.x, p.y, side / max(ratio, 1), side * min(ratio, 1)), color: SIMD4(0.5 + 0.5 * cos(hue), 0.4, 0.5 + 0.5 * sin(hue), 1))
                encoder.setVertexBytes(&one, length: MemoryLayout<One>.stride, index: 0)
                encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
            }
        }
        encoder.endEncoding()
    }
}
