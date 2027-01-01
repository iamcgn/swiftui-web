// Metal's vertex and fragment functions as WebGL2 shaders (decision 0031): what the translator
// makes of buffers read by vertex and instance, uniforms laid out the way Metal lays out a
// struct, textures sampled with samplers declared in the shader, helpers that take textures,
// and what it leaves out. The shaders here are written for these tests.
import Testing
import MetalShaderTranslator

@Suite struct RenderFunctionTests {
    static let quad = """
    #include <metal_stdlib>
    using namespace metal;

    struct Tint { float4 colour; float2 offset; float scale; float fade; };
    struct QuadOut { float4 position [[position]]; float2 uv; half4 tint; };

    vertex QuadOut quad_vertex(uint vid [[vertex_id]],
                               uint iid [[instance_id]],
                               constant float2* corners [[buffer(0)]],
                               constant Tint& tint [[buffer(1)]]) {
        QuadOut out;
        float2 c = corners[vid];
        out.position = float4(c * tint.scale + tint.offset + float2(iid, 0), 0.5, 1);
        out.uv = (vid & 1) ? float2(1, 0) : float2(0, 1);
        out.tint = half4(tint.colour) * half(tint.fade);
        return out;
    }

    static float average(texture2d<float> image, sampler s, float2 uv) {
        float2 texel = 1.0 / float2(image.get_width(), image.get_height());
        return 0.5 * (image.sample(s, uv).r + image.sample(s, uv + texel).r);
    }

    fragment half4 quad_fragment(QuadOut in [[stage_in]],
                                 texture2d<float> heights [[texture(0)]],
                                 texture2d<half> pattern [[texture(1)]]) {
        constexpr sampler smooth(filter::linear, address::clamp_to_edge);
        constexpr sampler tiles(filter::linear, mip_filter::linear, address::repeat);
        float h = average(heights, smooth, in.uv);
        half4 p = pattern.sample(tiles, in.uv * 4.0, gradient2d(dfdx(in.uv), dfdy(in.uv)));
        return in.tint * half(h) + p * 0.25h;
    }

    kernel void blur(texture2d<float, access::write> out [[texture(0)]], uint2 gid [[thread_position_in_grid]]) {}
    """

    @Test func vertexAndFragmentFunctionsAreTranslatedAndKernelsLeftOut() throws {
        let result = MetalShaderTranslator.translateRender(Self.quad)
        #expect(result.functions.map(\.name) == ["quad_vertex", "quad_fragment"])
        #expect(result.functions.map(\.stage) == [.vertex, .fragment])
        #expect(result.skipped.map(\.name) == ["blur"] && result.skipped[0].reason.contains("compute"))
        for function in result.functions {
            #expect(function.glsl.hasPrefix("#version 300 es\n"), "\(function.glsl)")
            #expect(function.glsl.contains("void main() {"), "\(function.glsl)")
            #expect(!function.glsl.contains("[["), "\(function.glsl)")
        }
    }

    @Test func aVertexFunctionReadsItsBuffersByVertexAndItsUniformsByLayout() throws {
        let vertex = try #require(MetalShaderTranslator.translateRender(Self.quad).functions.first)
        let glsl = vertex.glsl
        // The pointer is an index into the buffer's float texture; reading it by vertex loads two floats.
        #expect(glsl.contains("uniform highp sampler2D _mtl_vb0;") && glsl.contains("uniform int _mtl_vo0;"), "\(glsl)")
        #expect(glsl.contains("_mtl_ld2(_mtl_vb0,corners+(vid)*0x2)"), "\(glsl)")
        #expect(glsl.contains("int(gl_VertexID)") && glsl.contains("int(gl_InstanceID)"), "\(glsl)")
        // A bit test as a condition is compared with zero.
        #expect(glsl.contains("((vid&1)!=0x0)?"), "\(glsl)")
        // The position is gl_Position, with Metal's depth range moved to GL's; the rest are varyings.
        #expect(glsl.contains("gl_Position = _mtl_r.position;") && glsl.contains("gl_Position.z = gl_Position.z * 2.0 - gl_Position.w;"), "\(glsl)")
        #expect(glsl.contains("out vec2 _mtl_v_uv;") && glsl.contains("out vec4 _mtl_v_tint;"), "\(glsl)")
        #expect(vertex.bindings.contains(.bufferData(index: 0, texture: "_mtl_vb0", offset: "_mtl_vo0")))
        // float4 at 0, float2 at 16, then two floats packed after it.
        #expect(vertex.bindings.contains(.bufferUniform(index: 1, name: "_mtl_vu1", fields: [
            MetalUniformField(name: "_mtl_vu1.colour", type: "vec4", offset: 0),
            MetalUniformField(name: "_mtl_vu1.offset", type: "vec2", offset: 16),
            MetalUniformField(name: "_mtl_vu1.scale", type: "float", offset: 24),
            MetalUniformField(name: "_mtl_vu1.fade", type: "float", offset: 28),
        ])))
        #expect(glsl.contains("uniform Tint _mtl_vu1;"), "\(glsl)")
    }

    @Test func aFragmentFunctionSamplesEachTextureWithItsSampler() throws {
        let fragment = try #require(MetalShaderTranslator.translateRender(Self.quad).functions.last)
        let glsl = fragment.glsl
        var smooth = MetalSamplerDescription()
        smooth.magFilter = .linear
        smooth.minFilter = .linear
        var tiles = smooth
        tiles.mipFilter = .linear
        tiles.sAddress = .repeatAddress
        tiles.tAddress = .repeatAddress
        #expect(fragment.bindings.contains(.texture(index: 0, uniform: "_mtl_fts0", sampler: .constant(smooth))), "\(fragment.bindings)")
        #expect(fragment.bindings.contains(.texture(index: 1, uniform: "_mtl_fts1", sampler: .constant(tiles))), "\(fragment.bindings)")
        // The helper is specialised for the texture and sampler it is called with.
        #expect(glsl.contains("float _mtl_average_0(vec2 uv)"), "\(glsl)")
        #expect(glsl.contains("_mtl_tex(_mtl_fts0,uv)"), "\(glsl)")
        #expect(glsl.contains("_mtl_ftsz0.x") && glsl.contains("uniform ivec2 _mtl_ftsz0;"), "\(glsl)")
        #expect(fragment.bindings.contains(.textureSize(index: 0, uniform: "_mtl_ftsz0")))
        #expect(glsl.contains("_mtl_texg(_mtl_fts1,"), "\(glsl)")
        // The varyings come back as the stage_in struct; the colour is the output.
        #expect(glsl.contains("in vec2 _mtl_v_uv;") && glsl.contains("_mtl_in.uv = _mtl_v_uv;"), "\(glsl)")
        #expect(glsl.contains("out vec4 _mtl_color;") && glsl.contains("_mtl_color = _mtl_entry(_mtl_in);"), "\(glsl)")
        #expect(!glsl.contains("sampler smooth") && !glsl.contains("constexpr"), "\(glsl)")
    }

    /// A `const` local keeps its value but not the word: GLSL ES takes `const` only with a constant
    /// expression, so `const float2 p = c * 2;` would not build (OscarWeather's wind shaders).
    @Test func constLocalsLoseTheWordAndFileConstantsKeepIt() throws {
        let source = """
        #include <metal_stdlib>
        using namespace metal;
        constant float kScale = 2.0;
        struct Out { float4 position [[position]]; };
        vertex Out trail(uint vid [[vertex_id]], constant float2* points [[buffer(0)]]) {
            const float2 p = points[vid] * kScale;
            constexpr float fade = 0.5;
            Out out;
            out.position = float4(p * fade, 0, 1);
            return out;
        }
        """
        let vertex = try #require(MetalShaderTranslator.translateRender(source).functions.first)
        #expect(vertex.glsl.contains("const float kScale=2.0;"), "\(vertex.glsl)")
        #expect(!vertex.glsl.contains("const vec2 p") && !vertex.glsl.contains("const float fade"), "\(vertex.glsl)")
        #expect(vertex.glsl.contains("vec2 p=") && vertex.glsl.contains("float fade=0.5;"), "\(vertex.glsl)")
    }

    @Test func pointersMovedByAnInstanceReadFromTheirNewStart() throws {
        let source = """
        struct Trail { float width; uint length; };
        struct TrailOut { float4 position [[position]]; float alpha; };
        vertex TrailOut trail(uint vid [[vertex_id]], uint iid [[instance_id]],
                              const device float2* points [[buffer(0)]],
                              const device float* alphas [[buffer(1)]],
                              constant Trail& trail [[buffer(2)]]) {
            const device float2* mine = points + iid * trail.length;
            uint i = min(vid / 2, trail.length - 1);
            TrailOut out;
            out.position = float4(mine[i], 0, 1);
            out.alpha = alphas[iid];
            return out;
        }
        fragment float4 trail_colour(TrailOut in [[stage_in]]) { return float4(1, 1, 1, in.alpha); }
        """
        let result = MetalShaderTranslator.translateRender(source)
        #expect(result.skipped.isEmpty, "\(result.skipped)")
        let glsl = try #require(result.functions.first).glsl
        #expect(glsl.contains("int mine=points+(iid*trail.length)*0x2;"), "\(glsl)")
        #expect(glsl.contains("_mtl_ld2(_mtl_vb0,mine+(i)*0x2)"), "\(glsl)")
        #expect(glsl.contains("_mtl_ld1(_mtl_vb1,alphas+(iid)*0x1)"), "\(glsl)")
        #expect(glsl.contains("int i=min(vid/2,trail.length-1);"), "\(glsl)")
        let fragment = try #require(result.functions.last)
        #expect(fragment.glsl.contains("_mtl_color = _mtl_entry(_mtl_in);"), "\(fragment.glsl)")
    }

    @Test func anIndexKeepsItsIntegerLiteralsOutOfItsBrackets() throws {
        let source = """
        struct Out { float4 position [[position]]; };
        vertex Out previous(uint vid [[vertex_id]], const device float2* points [[buffer(0)]]) {
            int i = int(vid / 2);
            Out out;
            out.position = float4(points[max(i - 1, 0)] - points[min(i + 1, 3)], 0, 1);
            return out;
        }
        """
        let glsl = try #require(MetalShaderTranslator.translateRender(source).functions.first).glsl
        #expect(glsl.contains("_mtl_ld2(_mtl_vb0,points+(max(i-0x1,0x0))*0x2)"), "\(glsl)")
        #expect(glsl.contains("_mtl_ld2(_mtl_vb0,points+(min(i+0x1,0x3))*0x2)"), "\(glsl)")
    }

    @Test func anIntegerCastOfAFieldLeavesTheStructAFloat() throws {
        let source = """
        struct Tail { float length; float phase; };
        struct Out { float4 position [[position]]; float age; };
        vertex Out tail(uint vid [[vertex_id]], constant Tail& t [[buffer(0)]]) {
            int count = int(t.length) + 1;
            int i = int(vid / 2);
            Out out;
            out.position = float4(0, 0, 0, 1);
            out.age = i == 0 ? 0.0 : float(i - 1) + t.phase + pow(t.length, float(count));
            return out;
        }
        """
        let glsl = try #require(MetalShaderTranslator.translateRender(source).functions.first).glsl
        #expect(glsl.contains("float(i-1)+t.phase"), "\(glsl)")
        #expect(!glsl.contains("float(t)"), "\(glsl)")
    }

    @Test func aSamplerThatClampsToZeroIsDoneInTheShader() throws {
        let source = """
        struct Out { float4 position [[position]]; float2 uv; };
        fragment half4 edge(Out in [[stage_in]], texture2d<float> mask [[texture(0)]]) {
            constexpr sampler outside(filter::linear, address::clamp_to_zero);
            return half4(mask.sample(outside, in.uv).r);
        }
        """
        let fragment = try #require(MetalShaderTranslator.translateRender(source).functions.first)
        #expect(fragment.glsl.contains("_mtl_zero(_mtl_tex(_mtl_fts0,in_.uv),in_.uv)"), "\(fragment.glsl)")
        #expect(fragment.glsl.contains("vec4 _mtl_zero(vec4 c, vec2 uv)"), "\(fragment.glsl)")
    }

    @Test func whatWebGLCantSupplyIsLeftOutWithTheReason() {
        let source = """
        struct In { float2 p [[attribute(0)]]; };
        struct Out { float4 position [[position]]; };
        vertex Out attributes(In v [[stage_in]]) { Out o; o.position = float4(v.p, 0, 1); return o; }
        vertex Out depthTexture(uint vid [[vertex_id]], texture3d<float> volume [[texture(0)]]) { Out o; o.position = float4(0); return o; }
        """
        let result = MetalShaderTranslator.translateRender(source)
        #expect(result.functions.isEmpty)
        #expect(result.skipped.map(\.name) == ["attributes", "depthTexture"])
        #expect(result.skipped[0].reason.contains("vertex attributes"))
        #expect(result.skipped[1].reason.contains("2D texture"))
    }
}
