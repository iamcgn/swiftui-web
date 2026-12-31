import Foundation
import Testing
import MSLCompiler

private func shaders(_ name: String) throws -> MSLCompiler {
    let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Shaders/\(name).metal")
    let compiler = try MSLCompiler(source: try String(contentsOf: file, encoding: .utf8))
    #expect(compiler.skipped.map { "\($0.name): \($0.reason)" } == [])
    return compiler
}

private func text(_ source: String) throws -> String {
    try MSLCompiler(source: "using namespace metal;\nkernel void k(device float *out [[buffer(0)]], uint id [[thread_position_in_grid]]) {\n\(source)\n}").kernel("k").wgsl
}

@Suite struct CompilerTests {
    @Test func aSceneWithVertexAttributes() throws {
        let compiler = try shaders("scene")
        let (vertex, fragment) = try compiler.pipeline(vertex: "sceneVertex", fragment: "sceneFragment")
        #expect(vertex.attributes == [0, 1, 2])
        #expect(vertex.bindings.map(\.index) == [1, 2])
        // The uniforms are 176 bytes in Metal: the half and the bool share the word after the packed tint.
        #expect(vertex.bindings[0].kind == .buffer(isUniform: false, isWritten: false, size: 176))
        #expect(vertex.wgsl.contains("w_40: u32"))
        #expect(vertex.wgsl.contains("@interpolate(flat, either)"))
        #expect(fragment?.colors == [0])
        #expect(fragment?.bindings.contains { if case .constantSampler(let s) = $0.kind { return s.mipLinear == true && s.s == .repeats } else { return false } } == true)
        _ = try compiler.pipeline(vertex: "depthOnly", fragment: nil)
    }

    @Test func particlesAndPoints() throws {
        let compiler = try shaders("particles")
        let kernel = try compiler.kernel("updateParticles")
        #expect(kernel.bindings.map(\.kind) == [.buffer(isUniform: false, isWritten: true, size: 32), .buffer(isUniform: true, isWritten: false, size: 32), .buffer(isUniform: false, isWritten: true, size: 4)])
        #expect(kernel.checksGrid)
        let (vertex, fragment) = try compiler.pipeline(vertex: "pointVertex", fragment: "pointFragment")
        #expect(vertex.pointEntry == "main_points")
        #expect(fragment?.wgsl.contains("point: vec2f") == true)
        _ = try compiler.pipeline(vertex: "quadVertex", fragment: "quadFragment")
    }

    @Test func kernelsWithTexturesAndThreadgroups() throws {
        let compiler = try shaders("compute")
        #expect(try compiler.kernel("mandelbrot").wgsl.contains("texture_storage_2d<FORMAT_0, write>"))
        _ = try compiler.kernel("blur")
        let sum = try compiler.kernel("reduceSum")
        #expect(!sum.checksGrid)   // it has a barrier
        #expect(sum.wgsl.contains("var<workgroup>"))
        _ = try compiler.kernel("life")
    }

    @Test func conversionsAreWrittenOut() throws {
        #expect(try text("out[id] = id * 2;").contains("f32("))
        #expect(try text("float3 a = 1; a.zx = a.xy; out[id] = a.z;").contains("vec3f("))
        #expect(try text("int i = 3; out[i++] = 1; out[i] = 2;").contains("let t1 = "))
    }

    @Test func smallValuesInBuffers() throws {
        let kernel = try MSLCompiler(source: "struct S { ushort a; uchar b; bool c; };\nkernel void k(device ushort *p [[buffer(0)]], device S *s [[buffer(1)]], device uchar4 *q [[buffer(2)]], uint i [[thread_position_in_grid]]) { p[i] = p[i + 1]; s[i].b = 3; s[i].c = s[i].a > 2; q[i] = uchar4(i); }").kernel("k")
        #expect(kernel.wgsl.contains("array<atomic<u32>>"))
        #expect(kernel.wgsl.contains("].w_0 & ~(0xffu << 16u))"))
    }

    @Test func whatWebGPUCannotDoIsSaid() throws {
        func reason(_ source: String) -> String {
            do {
                let compiler = try MSLCompiler(source: source)
                if let skipped = compiler.skipped.first { return skipped.reason.reason }
                for entry in compiler.entries { if entry.stage == .kernel { _ = try compiler.kernel(entry.name) } else { _ = try compiler.pipeline(vertex: entry.name, fragment: nil) } }
                return ""
            } catch { return "\(error)" }
        }
        #expect(reason("kernel void k(device atomic<float> *p [[buffer(0)]]) { }").contains("atomic"))
        #expect(reason("vertex float4 v(device float *p [[buffer(0)]]) { p[0] = 1; return 0; }").contains("vertex function writes"))
    }

    @Test func aHeaderOfTheAppsOwn() throws {
        let header = "#ifndef T_h\n#define T_h\n#ifdef __METAL_VERSION__\n#define NS_ENUM(_type, _name) enum _name : _type _name; enum _name : _type\n#endif\ntypedef NS_ENUM(int, Slot) { SlotData = 3 };\ntypedef struct { matrix_float4x4 m; vector_float2 v; } Shared;\n#endif"
        let source = "#include \"ShaderTypes.h\"\nkernel void k(constant Shared &s [[buffer(SlotData)]], device float2 *o [[buffer(0)]]) { o[0] = s.v; }"
        let kernel = try MSLCompiler(source: source, headers: ["ShaderTypes.h": header]).kernel("k")
        #expect(kernel.bindings.map(\.index) == [0, 3])
    }
}
