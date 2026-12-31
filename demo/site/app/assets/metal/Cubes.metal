// The cubes' shaders, in the app's own .metal file (makeDefaultLibrary()).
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
