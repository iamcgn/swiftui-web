#include <metal_stdlib>
#include <simd/simd.h>
using namespace metal;

typedef struct {
    float4x4 modelViewProjection;
    float4x4 model;
    float3 lightDirection;
    float time;
    packed_float3 tint;
    half opacity;
    bool lit;
} Uniforms;

struct VertexIn {
    float3 position [[attribute(0)]];
    float3 normal   [[attribute(1)]];
    float2 uv       [[attribute(2)]];
};

struct VertexOut {
    float4 position [[position]];
    float3 normal;
    float2 uv;
    half4 color [[flat]];
};

struct Instance { packed_float3 offset; float scale; uchar4 color; };

vertex VertexOut sceneVertex(VertexIn in [[stage_in]],
                             constant Uniforms &uniforms [[buffer(1)]],
                             const device Instance *instances [[buffer(2)]],
                             uint iid [[instance_id]]) {
    VertexOut out;
    const device Instance &instance = instances[iid];
    float3 p = in.position * instance.scale + float3(instance.offset);
    out.position = uniforms.modelViewProjection * float4(p, 1.0);
    out.normal = normalize((uniforms.model * float4(in.normal, 0)).xyz);
    out.uv = in.uv;
    out.color = half4(instance.color) / 255.0h;
    return out;
}

static float3 shade(float3 n, constant Uniforms &u, thread float &strength) {
    strength = max(0.0, dot(n, normalize(u.lightDirection)));
    return float3(u.tint) * (0.2 + 0.8 * strength);
}

fragment half4 sceneFragment(VertexOut in [[stage_in]],
                             constant Uniforms &uniforms [[buffer(1)]],
                             texture2d<half> albedo [[texture(0)]],
                             sampler smp [[sampler(0)]]) {
    constexpr sampler repeated(filter::linear, address::repeat, mip_filter::linear);
    float strength = 0;
    float3 color = uniforms.lit ? shade(in.normal, uniforms, strength) : float3(1);
    half4 texel = albedo.sample(repeated, in.uv * 2.0) * albedo.sample(smp, in.uv);
    if (texel.a < 0.01h) discard_fragment();
    color += pow(strength, 32.0f) * 0.5;
    return half4(half3(color), 1) * texel * in.color * uniforms.opacity;
}

vertex float4 depthOnly(const device packed_float3 *positions [[buffer(0)]], uint vid [[vertex_id]], constant float4x4 &mvp [[buffer(1)]]) {
    return mvp * float4(positions[vid], 1);
}
