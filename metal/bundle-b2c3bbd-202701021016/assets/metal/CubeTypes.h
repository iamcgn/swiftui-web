// What the cubes' shaders read, in a header of its own, which the web build copies beside Cubes.metal.
#pragma once
#include <metal_stdlib>
using namespace metal;

struct Vertex { float3 position [[attribute(0)]]; float3 normal [[attribute(1)]]; float2 uv [[attribute(2)]]; };
struct Instance { packed_float3 offset; float scale; uchar4 color; float spin; };
struct Uniforms { float4x4 viewProjection; float4x4 model; float3 light; float time; };
