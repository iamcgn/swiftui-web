#include <metal_stdlib>
using namespace metal;

#define TWO_PI (2.0 * M_PI_F)
#define SQUARE(x) ((x) * (x))

enum BufferIndex { BufferIndexParticles = 0, BufferIndexParams = 1 };

struct Particle {
    float2 position;
    float2 velocity;
    half4 color;
    float life;
    ushort seed;
    ushort flags;
};

struct Params {
    float2 size;
    float2 attractor;
    float delta;
    uint count;
};

constant float kDamping = 0.985;
constant float2 kOffsets[4] = { float2(-1, -1), float2(1, -1), float2(-1, 1), float2(1, 1) };

inline uint wang(uint seed) {
    seed = (seed ^ 61) ^ (seed >> 16);
    seed *= 9;
    seed = seed ^ (seed >> 4);
    seed *= 0x27d4eb2d;
    return seed ^ (seed >> 15);
}

static float random(thread uint &state) {
    state = wang(state);
    return float(state) / float(UINT_MAX);
}

static void bounce(device Particle &p, constant Params &params) {
    if (p.position.x < 0 || p.position.x > params.size.x) { p.velocity.x *= -1; }
    if (p.position.y < 0 || p.position.y > params.size.y) p.velocity.y = -p.velocity.y;
    p.position = clamp(p.position, 0.0, params.size);
}

kernel void updateParticles(device Particle *particles [[buffer(BufferIndexParticles)]],
                            constant Params &params [[buffer(BufferIndexParams)]],
                            device atomic_uint &alive [[buffer(2)]],
                            uint id [[thread_position_in_grid]]) {
    device Particle &p = particles[id];
    uint state = id * 7919u + p.seed;
    float2 toward = params.attractor - p.position;
    float d2 = max(dot(toward, toward), 25.0);
    p.velocity += toward / d2 * 40.0 * params.delta;
    p.velocity *= kDamping;
    p.position += p.velocity * params.delta;
    p.life -= params.delta;
    if (p.life <= 0) {
        float angle = random(state) * TWO_PI;
        p.position = params.size * 0.5 + float2(cos(angle), sin(angle)) * 20.0;
        p.life = 1 + random(state) * 4;
    } else {
        atomic_fetch_add_explicit(&alive, 1, memory_order_relaxed);
    }
    bounce(p, params);
}

struct PointOut {
    float4 position [[position]];
    float size [[point_size]];
    half4 color;
};

vertex PointOut pointVertex(const device Particle *particles [[buffer(0)]], constant Params &params [[buffer(1)]], uint vid [[vertex_id]]) {
    Particle p = particles[vid];
    PointOut out;
    float2 ndc = p.position / params.size * 2 - 1;
    out.position = float4(ndc.x, -ndc.y, 0, 1);
    out.size = 2 + 6 * saturate(p.life);
    out.color = p.color;
    return out;
}

fragment half4 pointFragment(PointOut in [[stage_in]], float2 pc [[point_coord]]) {
    float d = length(pc - 0.5) * 2;
    float a = 1 - smoothstep(0.7, 1.0, d);
    return in.color * half(a);
}

struct QuadOut { float4 position [[position]]; float2 uv; };

vertex QuadOut quadVertex(uint vid [[vertex_id]], uint iid [[instance_id]], constant float2 *centres [[buffer(0)]], constant float2 &half_size [[buffer(1)]]) {
    QuadOut out;
    float2 corner = kOffsets[vid];
    out.position = float4(centres[iid] + corner * half_size, 0, 1);
    out.uv = corner;
    return out;
}

fragment float4 quadFragment(QuadOut in [[stage_in]]) {
    float r = SQUARE(in.uv.x) + SQUARE(in.uv.y);
    return r > 1 ? float4(0) : float4(1 - r, in.uv * 0.5 + 0.5, 1);
}
