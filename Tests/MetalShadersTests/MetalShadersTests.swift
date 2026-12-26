// SwiftUI's shader functions from Metal to GLSL (decision 0030): what the translator makes of the
// Metal apps write (types, literals, Metal's names, layers, arrays, brace initialisers), and the
// `ShaderLibrary` members the MetalShaders plugin writes for Effects.metal beside this file.
import Testing
import SwiftUI
import SwiftUIWebHeadless
import MetalShaderTranslator

@Suite struct MetalShadersTests {
    @Test func theTranslatorKeepsTheStitchableFunctionsWithTheirSignatures() {
        let source = """
        #include <metal_stdlib>
        using namespace metal;
        [[ stitchable ]] half4 dim(float2 position, half4 color, float amount) { return color * (1 - amount); }
        [[ stitchable ]] float2 shift(float2 p, float2 by) { return p + by; }
        [[ stitchable ]] half4 look(float2 p, SwiftUI::Layer layer) { return layer.sample(p); }
        [[ stitchable ]] half4 pic(float2 p, half4 c, texture2d<half> image) { return c; }
        """
        let result = MetalShaderTranslator.translate(source)
        #expect(result.functions.map(\.name) == ["dim", "shift", "look"])
        #expect(result.functions[0].parameters == [.position, .color, .float] && result.functions[0].returnsColor)
        #expect(result.functions[1].parameters == [.position, .float2] && !result.functions[1].returnsColor)
        #expect(result.functions[2].parameters == [.position, .layer])
        #expect(result.skipped.map(\.name) == ["pic"] && result.skipped[0].reason.contains("image"))
        let dim = result.functions[0].glsl
        #expect(dim.contains("vec4 _swiftui_fn_dim(vec2 position, vec4 color, float amount)"), "\(dim)")
        #expect(dim.contains("(1.0-amount)"), "\(dim)")
        #expect(result.functions[2].glsl.contains("return _swiftui_sample(p);"), "\(result.functions[2].glsl)")
        #expect(!dim.contains("#include") && !dim.contains("using"))
    }

    @Test func literalsBecomeFloatsExceptBesideIntegers() throws {
        let source = """
        [[ stitchable ]] half4 f(float2 p, half4 c, device const float *v, int n) {
            float a = 2 * p.x + 1h + 0.5f;
            int k = 3;
            for (int i = 0; i < n; i++) { a += v[i % 4] * k; }
            if (k > 2) { a -= 1; }
            float arr[3] = {1, 2, 3};
            uint m = 5u;
            return half4(a, arr[1], float(m >> 1), 1);
        }
        """
        let glsl = try #require(MetalShaderTranslator.translate(source).functions.first).glsl
        #expect(glsl.contains("float a=2.0*p.x+1.0+0.5;"), "\(glsl)")
        #expect(glsl.contains("int k=3;"), "\(glsl)")
        #expect(glsl.contains("for(int i=0;i<_swiftui_n0;i++)"), "\(glsl)")
        #expect(glsl.contains("_swiftui_a0[i%4]"), "\(glsl)")
        #expect(glsl.contains("if(k>2)"), "\(glsl)")
        #expect(glsl.contains("a-=1.0;"), "\(glsl)")
        #expect(glsl.contains("float arr[3]=float[3](1.0,2.0,3.0);"), "\(glsl)")
        #expect(glsl.contains("uint m=5u;") && glsl.contains("m>>1"), "\(glsl)")
        #expect(glsl.contains("uniform float _swiftui_a0[64];") && glsl.contains("uniform int _swiftui_n0;"), "\(glsl)")
        #expect(glsl.contains("vec4(a,arr[1],float(m>>1),1.0)"), "\(glsl)")
    }

    @Test func metalNamesBecomeGLSLs() throws {
        let source = """
        struct Ring { float radius; float width; };
        constant float2 kCenter = float2(0.5, 0.5);
        static inline float ring(Ring r, float d) { return 1 - smoothstep(r.width, 0, abs(d - r.radius)); }
        void spin(thread float2 &p, float angle) { p = float2x2(cos(angle), -sin(angle), sin(angle), cos(angle)) * p; }
        [[ stitchable ]] half4 g(float2 position, half4 color, float time) {
            Ring r = {0.3, 0.05};
            float2 p = position;
            spin(p, time * M_PI_F);
            float d = metal::distance(p, kCenter) + atan2(p.y, p.x) + rsqrt(time) + fmod(time, 2.0) + precise::sqrt(4.0);
            return half4(color.rgb * ring(r, d), color.a);
        }
        """
        let glsl = try #require(MetalShaderTranslator.translate(source).functions.first).glsl
        #expect(glsl.contains("struct Ring"), "\(glsl)")
        #expect(glsl.contains("const vec2 kCenter=vec2(0.5,0.5);"), "\(glsl)")
        #expect(glsl.contains("float ring(Ring r, float d)"), "\(glsl)")
        #expect(glsl.contains("void spin(inout vec2 p, float angle)"), "\(glsl)")
        #expect(glsl.contains("mat2(cos(angle)"), "\(glsl)")
        #expect(glsl.contains("Ring r=Ring(0.3,0.05);"), "\(glsl)")
        #expect(glsl.contains("3.14159265358979"), "\(glsl)")
        #expect(glsl.contains("distance(p,kCenter)+atan(p.y,p.x)+inversesqrt(time)+fmod(time,2.0)+sqrt(4.0)"), "\(glsl)")
        // Metal's maths GLSL lacks comes ahead of every function.
        #expect(glsl.contains("float saturate(float x)") && glsl.contains("float fmod(float x, float y)"))
    }

    @Test func glslReservedNamesAreRenamed() throws {
        let source = "[[ stitchable ]] half4 h(float2 position, half4 input, float filter) { float sample = filter; return input * sample; }"
        let function = try #require(MetalShaderTranslator.translate(source).functions.first)
        #expect(function.glsl.contains("vec4 input_, float filter_)") && function.glsl.contains("float sample_=filter_;"), "\(function.glsl)")
    }

    @Test func thePluginAddsTheTranslatedFunctionsToTheLibrary() async throws {
        // Members the plugin wrote: static, on the default library, and on any library.
        let tint = ShaderLibrary.tint
        let source = try #require(tint._source)
        #expect(tint.name == "tint" && source.parameters == [.position, .color, .float, .float4] && source.returnsColor)
        #expect(source.glsl.contains("float wave(float x, float time)") && source.glsl.contains("const float kStrength=0.5;"))
        #expect(ShaderLibrary.default.ripple._source?.returnsColor == false)
        #expect(ShaderLibrary.default.blur._source?.parameters == [.position, .layer, .float])
        #expect(ShaderLibrary.bars._source?.parameters == [.position, .color, .floatArray, .float])
        // A function the translator left out has no source, and its shader won't compile.
        #expect(ShaderLibrary.sticker._source == nil)
        await #expect(throws: _ShaderUnavailable.self) { try await ShaderLibrary.sticker(.float(1)).compile(as: .colorEffect) }
        // A translated function compiles for the use its signature fits, with matching arguments.
        try await ShaderLibrary.tint(.float(1), .color(.red)).compile(as: .colorEffect)
        try await ShaderLibrary.ripple(.float2(100, 50), .float(0)).compile(as: .distortionEffect)
        try await ShaderLibrary.blur(.float(2)).compile(as: .layerEffect)
        try await ShaderLibrary.bars(.floatArray([1, 2]), .float(4)).compile(as: .colorEffect)
        await #expect(throws: _ShaderUnavailable.self) { try await ShaderLibrary.tint(.float(1), .color(.red)).compile(as: .layerEffect) }
        await #expect(throws: _ShaderUnavailable.self) { try await ShaderLibrary.tint(.float(1)).compile(as: .colorEffect) }
    }
}

#if !os(WASI)
/// The effects: a view under one paints into a group the WebGL painter runs the function over.
@Suite @MainActor struct ShaderEffectTests {
    private func list<V: View>(_ view: V) -> DisplayList {
        let runtime = Runtime()
        runtime.mount(view)
        runtime.layout(in: CGSize(width: 200, height: 100))
        return runtime.render(scale: 2)
    }
    private func render<V: View>(_ view: V) -> [String] { list(view).commands.map(\.description) }
    private var box: some View { Color.red.frame(width: 20, height: 10) }
    private let halfBlue = Color(red: 0, green: 0, blue: 1, opacity: 0.5)

    @Test func eachEffectPaintsTheViewIntoAShaderGroup() {
        #expect(render(box.colorEffect(ShaderLibrary.tint(.float(2), .color(halfBlue)))) == [
            "beginFilter(shader(color _swiftui_fn_tint 2 0,0,0.5,0.5)(90, 45, 20, 10))", "fillRect(90, 45, 20, 10) #FF383C", "endGroup",
        ])
        #expect(render(box.distortionEffect(ShaderLibrary.ripple(.float2(20, 10), .float(1)), maxSampleOffset: CGSize(width: 3, height: 3))).first
                == "beginFilter(shader(distortion _swiftui_fn_ripple 20,10 1)(90, 45, 20, 10))")
        // The bounding rect is the view's own: its corner at 0, 0.
        #expect(render(box.colorEffect(ShaderLibrary.tint(.float(1), .boundingRect))).first
                == "beginFilter(shader(color _swiftui_fn_tint 1 0,0,20,10)(90, 45, 20, 10))")
        #expect(render(box.layerEffect(ShaderLibrary.blur(.float(2)), maxSampleOffset: CGSize(width: 4, height: 0))).first
                == "beginFilter(shader(layer _swiftui_fn_blur 2)(90, 45, 20, 10))")
        #expect(render(box.colorEffect(ShaderLibrary.bars(.floatArray([3, 4.5]), .float(5)))).first
                == "beginFilter(shader(color _swiftui_fn_bars [3,4.5] 5)(90, 45, 20, 10))")
    }

    @Test func theShaderGroupCarriesTheFunctionAndTheEffectsOutsideItWrapIt() throws {
        let commands = list(box.layerEffect(ShaderLibrary.blur(.float(2)), maxSampleOffset: CGSize(width: 4, height: 1)).opacity(0.5)).commands
        #expect(commands.map(\.description) == [
            "beginGroup(opacity: 0.5)", "beginFilter(shader(layer _swiftui_fn_blur 2)(90, 45, 20, 10))", "fillRect(90, 45, 20, 10) #FF383C", "endGroup", "endGroup",
        ])
        guard case .beginFilter(.shader(let shader), _) = commands[1] else { Issue.record("no shader group"); return }
        #expect(shader.glsl == ShaderLibrary.blur._source?.glsl && shader.maxSampleOffset == CGSize(width: 4, height: 1))
        // A view of several elements is shaded once, as one layer.
        let stack = render(HStack(spacing: 0) { Color.red; Color.green }.frame(width: 40, height: 10).colorEffect(ShaderLibrary.tint(.float(0), .color(.red))))
        #expect(stack.filter { $0.hasPrefix("beginFilter") }.count == 1 && stack.count == 4, "\(stack)")
    }

    @Test func aShaderThatCantRunLeavesTheViewAsItIs() {
        let plain = ["fillRect(90, 45, 20, 10) #FF383C"]
        // Untranslated (it samples an image), the wrong use for its signature, the wrong arguments, or turned off.
        #expect(render(box.colorEffect(ShaderLibrary.sticker(.image(Image(systemName: "star"))))) == plain)
        #expect(render(box.layerEffect(ShaderLibrary.tint(.float(1), .color(.red)), maxSampleOffset: .zero)) == plain)
        #expect(render(box.colorEffect(ShaderLibrary.tint(.float(1)))) == plain)
        #expect(render(box.colorEffect(ShaderLibrary.tint(.float(1), .color(.red)), isEnabled: false)) == plain)
    }

    @Test func visualEffectsRunShadersToo() {
        let commands = render(box.visualEffect { content, proxy in
            content.colorEffect(ShaderLibrary.tint(.float(proxy.size.width), .color(.clear)))
        })
        #expect(commands == ["beginFilter(shader(color _swiftui_fn_tint 20 0,0,0,0)(90, 45, 20, 10))", "fillRect(90, 45, 20, 10) #FF383C", "endGroup"])
        #expect(render(box.visualEffect { content, _ in content.colorEffect(ShaderLibrary.tint(.float(1), .color(.red)), isEnabled: false) })
                == ["fillRect(90, 45, 20, 10) #FF383C"])
    }

    @Test func theEncodingCarriesTheShaderForThePainters() {
        let encoded = DisplayListEncoder.encode(list(box.colorEffect(ShaderLibrary.bars(.floatArray([3]), .float(5)))), font: DisplayListEncoder.cssFont)
        let decoded = DisplayListDecoder.decode(encoded)
        #expect(decoded.first == "beginFilter 90.0,45.0,20.0,10.0 shader 0 _swiftui_fn_bars glsl 0.0,0.0 fa[3.0] f[5.0]", "\(decoded)")
        // The GLSL is marked, so the WebGL painter can tell a frame with a shader from its strings.
        #expect(encoded.strings.filter { $0.hasPrefix(DisplayShader.glslMark) }.count == 1)
    }
}
#endif
