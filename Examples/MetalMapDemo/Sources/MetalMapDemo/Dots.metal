#include <metal_stdlib>
using namespace metal;

// The demo's dots (MetalMapDemoApp.swift): from the app's default library, as OscarWeather's
// wind shaders are.
struct Dots { float2 halfSize; float4 colour; };
struct Dot { float4 position [[position]]; half4 colour; };

vertex Dot dot_vertex(uint vid [[vertex_id]], uint iid [[instance_id]],
                      const device float2* centres [[buffer(0)]], constant Dots& dots [[buffer(1)]]) {
    float2 corner = float2(vid & 1, vid >> 1) * 2.0 - 1.0;
    Dot out;
    out.position = float4(centres[iid] + corner * dots.halfSize, 0.5, 1);
    out.colour = half4(dots.colour);
    return out;
}

fragment half4 dot_fragment(Dot in [[stage_in]]) { return in.colour; }
