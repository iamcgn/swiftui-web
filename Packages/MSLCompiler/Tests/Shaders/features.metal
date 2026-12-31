// One function for each thing Metal code commonly does, so a run says which of them work.
#include <metal_stdlib>
using namespace metal;

enum Mode : uint { ModePlain = 0, ModeTinted = 1 };
constant float3 palette[3] = { float3(1, 0, 0), float3(0, 1, 0), float3(0, 0, 1) };
constant bool useFog [[function_constant(0)]];
struct Light { packed_float3 position; float radius; half4 color; float4x4 view; };
struct VOut { float4 position [[position]]; float2 uv; float3 normal; uint which [[flat]]; };
struct VIn { float3 position [[attribute(0)]]; float2 uv [[attribute(1)]]; };
struct Circle { float2 center; float radius; float area() const { return M_PI_F * radius * radius; } void grow(float by) { radius *= by; } bool holds(float2 p) const { return distance(p, center) < radius && area() > 0; } };
struct Two { float4 a [[color(0)]]; float4 b [[color(1)]]; };
struct Deep { float4 color [[color(0)]]; float depth [[depth(any)]]; };
struct Scene { constant Light *lights; texture2d<float> image; };
template <typename T> T twice(T x) { return x + x; }
template <typename T, typename U> static T between(vec<T, 2> a, U k) { return mix(a.x, a.y, T(k)); }
template <typename T> T first_of(device T *p, uint i) { return p[i]; }
static float luma(float3 c) { return dot(c, float3(0.2126, 0.7152, 0.0722)); }
static void bump(thread float &x, float by) { x += by; }
static float at(constant Light *l, uint i) { return l[i].radius; }

vertex VOut f_stage_in(VIn in [[stage_in]], constant float4x4 &m [[buffer(1)]]) { VOut o; o.position = m * float4(in.position, 1); o.uv = in.uv; o.normal = in.position; o.which = 0; return o; }
vertex VOut f_vertex_id(uint v [[vertex_id]], uint i [[instance_id]], constant Light *l [[buffer(0)]]) { VOut o; float2 p = float2((v << 1) & 2, v & 2); o.position = float4(p * 2 - 1, 0, 1); o.uv = p; o.normal = l[i].position; o.which = i; return o; }
vertex void f_vertex_writes(uint v [[vertex_id]], device float *out [[buffer(0)]]) { out[v] = float(v); }
fragment float4 f_packed_struct(VOut in [[stage_in]], constant Light &l [[buffer(0)]]) { float3 d = l.position - in.normal; return float4(l.color) * saturate(1 - length(d) / l.radius); }
fragment float4 f_constant_array(VOut in [[stage_in]]) { return float4(palette[in.which % 3], 1); }
fragment float4 f_function_constant(VOut in [[stage_in]]) { if (useFog) { return float4(0.5); } return float4(1); }
fragment float4 f_template(VOut in [[stage_in]]) { return float4(twice(in.uv), twice(0.25f), between(in.uv, 0.5h) + twice<float>(1)); }
fragment float4 f_struct_method(VOut in [[stage_in]]) { Circle c{in.uv, 2.0}; c.grow(1.5); return c.holds(in.uv) ? float4(c.area()) : float4(0); }
fragment Two f_two_targets(VOut in [[stage_in]]) { Two t; t.a = float4(in.uv, 0, 1); t.b = float4(in.normal, 1); return t; }
fragment Deep f_depth_out(VOut in [[stage_in]]) { return { float4(1), in.uv.x }; }
fragment float4 f_discard(VOut in [[stage_in]], bool front [[front_facing]]) { if (!front || in.uv.x < 0.5) discard_fragment(); return float4(1); }
fragment float4 f_derivatives(VOut in [[stage_in]]) { return float4(dfdx(in.uv), fwidth(in.uv)); }
fragment float4 f_sample_ways(VOut in [[stage_in]], texture2d<float> t [[texture(0)]], sampler s [[sampler(0)]]) { return t.sample(s, in.uv) + t.sample(s, in.uv, level(1)) + t.sample(s, in.uv, bias(0.5)) + t.sample(s, in.uv, gradient2d(in.uv, in.uv)) + t.sample(s, in.uv, int2(1, 0)); }
fragment float4 f_gather(VOut in [[stage_in]], texture2d<float> t [[texture(0)]], sampler s [[sampler(0)]]) { return t.gather(s, in.uv); }
fragment float4 f_texture_array(VOut in [[stage_in]], texture2d_array<float> t [[texture(0)]], sampler s [[sampler(0)]]) { return t.sample(s, in.uv, in.which); }
fragment float4 f_cube_and_3d(VOut in [[stage_in]], texturecube<float> c [[texture(0)]], texture3d<float> v [[texture(1)]], sampler s [[sampler(0)]]) { return c.sample(s, in.normal) + v.sample(s, in.normal); }
fragment float4 f_shadow_map(VOut in [[stage_in]], depth2d<float> d [[texture(0)]]) { constexpr sampler s(coord::normalized, filter::linear, compare_func::less); return float4(d.sample_compare(s, in.uv, 0.5)); }
fragment float4 f_many_textures(VOut in [[stage_in]], array<texture2d<float>, 4> t [[texture(0)]], sampler s [[sampler(0)]]) { return t[in.which].sample(s, in.uv); }
fragment float4 f_argument_buffer(VOut in [[stage_in]], constant Scene &scene [[buffer(0)]], sampler s [[sampler(0)]]) { return scene.image.sample(s, in.uv) * scene.lights[0].radius; }
fragment float4 f_framebuffer_read(VOut in [[stage_in]], float4 old [[color(0)]]) { return old * 0.5; }
fragment float4 f_point_coord(float2 p [[point_coord]]) { return float4(p, 0, 1); }
fragment half4 f_half(VOut in [[stage_in]]) { half3 c = half3(in.normal); c = mix(c, half3(1), 0.5h); return half4(pow(c, 2.2h), 1); }
fragment float4 f_language(VOut in [[stage_in]], constant uint &mode [[buffer(0)]]) {
  float x = 0; int i = 0; do { x += 0.1; i++; } while (i < 4);
  switch (Mode(mode)) { case ModePlain: x = 1; break; case ModeTinted: { x = 2; break; } default: x = 3; }
  for (int a = 0, b = 4; a < b; ++a, --b) { if (a == 1) continue; x += a > 0 ? 1.0 : -1.0; }
  bump(x, 0.5); float3 c = select(float3(x), float3(luma(in.normal)), in.normal > 0.5); uint bits = as_type<uint>(x) ^ 0xFFu; c.xy = c.yx; c[2] = float(popcount(bits)); auto y = fract(c); y *= -1;
  return float4(y, 1);
}
fragment float4 f_pack(VOut in [[stage_in]], constant uint &c [[buffer(0)]]) { float4 v = unpack_unorm4x8_to_float(c); return v + float4(pack_float_to_unorm4x8(v)); }
fragment float4 f_pointer_argument(VOut in [[stage_in]], constant Light *l [[buffer(0)]]) { return float4(at(l, in.which)); }
kernel void f_threadgroup(uint2 g [[thread_position_in_grid]], uint i [[thread_index_in_threadgroup]], device float *o [[buffer(0)]], threadgroup float *mem [[threadgroup(0)]]) { mem[i] = float(g.x); threadgroup_barrier(mem_flags::mem_threadgroup); o[i] = mem[i]; }
kernel void f_threadgroup_local(uint i [[thread_index_in_threadgroup]], device float *o [[buffer(0)]]) { threadgroup float sums[64]; sums[i] = 1; threadgroup_barrier(mem_flags::mem_threadgroup); o[i] = sums[0]; }
kernel void f_atomics(uint i [[thread_position_in_grid]], device atomic_uint *bins [[buffer(0)]], device atomic_int &top [[buffer(1)]]) { atomic_fetch_add_explicit(&bins[i & 7], 1, memory_order_relaxed); atomic_fetch_max_explicit(&top, int(i), memory_order_relaxed); }
kernel void f_atomic_float(uint i [[thread_position_in_grid]], device atomic<float> *x [[buffer(0)]]) { atomic_fetch_add_explicit(&x[0], 1.0, memory_order_relaxed); }
kernel void f_image_filter(texture2d<float, access::read> a [[texture(0)]], texture2d<float, access::write> b [[texture(1)]], uint2 g [[thread_position_in_grid]]) { if (g.x >= b.get_width()) return; b.write(a.read(g).bgra, g); }
kernel void f_read_write_texture(texture2d<float, access::read_write> a [[texture(0)]], uint2 g [[thread_position_in_grid]]) { a.write(a.read(g) * 0.5, g); }
kernel void f_simd_group(uint i [[thread_position_in_grid]], device float *x [[buffer(0)]]) { x[i] = simd_sum(x[i]); }
kernel void f_short_index(ushort2 g [[thread_position_in_grid]], constant ushort &w [[buffer(1)]], device uchar4 *p [[buffer(0)]]) { p[g.y * w + g.x] = uchar4(g.x, g.y, 0, 255); }
kernel void f_matrices(uint i [[thread_position_in_grid]], device float3x3 *m [[buffer(0)]], device packed_float3 *v [[buffer(1)]]) { float3x3 t = transpose(m[i]); t[0] += 1; v[i] = t * float3(v[i]); m[i] = t * 2.0; }
kernel void f_pointer_walk(uint i [[thread_position_in_grid]], device float *p [[buffer(0)]]) { device float *q = p + i * 4; q[0] = *(q + 1); }
kernel void f_template_pointer(uint i [[thread_position_in_grid]], device float2 *p [[buffer(0)]], device uint *q [[buffer(1)]]) { p[i] = first_of(p, i + 1) * float(first_of(q, i)); }
