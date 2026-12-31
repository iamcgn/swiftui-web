#include <metal_stdlib>
using namespace metal;

constant int kRadius = 3;

struct Settings { float threshold; int iterations; uint2 origin; };

kernel void mandelbrot(texture2d<float, access::write> out [[texture(0)]],
                       constant float4 &view [[buffer(0)]],
                       constant Settings *settings [[buffer(1)]],
                       uint2 gid [[thread_position_in_grid]]) {
    float2 size = float2(out.get_width(), out.get_height());
    float2 c = view.xy + (float2(gid) / size - 0.5) * view.zw;
    float2 z = 0;
    int i = 0;
    for (; i < settings->iterations; ++i) {
        z = float2(z.x * z.x - z.y * z.y, 2 * z.x * z.y) + c;
        if (length_squared(z) > 4) break;
    }
    float t = float(i) / settings[0].iterations;
    float3 color = 0.5 + 0.5 * cos(6.28318 * (t + float3(0.0, 0.33, 0.67)));
    out.write(float4(i == settings->iterations ? float3(0) : color, 1), gid);
}

kernel void blur(texture2d<half, access::read> source [[texture(0)]],
                 texture2d<half, access::write> target [[texture(1)]],
                 ushort2 gid [[thread_position_in_grid]]) {
    if (gid.x >= source.get_width() || gid.y >= source.get_height()) { return; }
    half4 sum = 0;
    float total = 0;
    float weights[2 * kRadius + 1];
    for (int i = -kRadius; i <= kRadius; i++) {
        weights[i + kRadius] = exp(-float(i * i) / 4.0);
    }
    for (int i = -kRadius; i <= kRadius; i++) {
        int x = clamp(int(gid.x) + i, 0, int(source.get_width()) - 1);
        sum += source.read(uint2(x, gid.y)) * weights[i + kRadius];
        total += weights[i + kRadius];
    }
    target.write(sum / total, gid);
}

kernel void reduceSum(const device float *input [[buffer(0)]],
                      device float *output [[buffer(1)]],
                      uint lid [[thread_index_in_threadgroup]],
                      uint3 group [[threadgroup_position_in_grid]],
                      uint3 size [[threads_per_threadgroup]]) {
    threadgroup float local[64];
    const device float *mine = input + group.x * size.x;
    local[lid] = mine[lid];
    threadgroup_barrier(mem_flags::mem_threadgroup);
    for (uint step = size.x / 2; step > 0; step >>= 1) {
        if (lid < step) local[lid] += local[lid + step];
        threadgroup_barrier(mem_flags::mem_threadgroup);
    }
    if (lid == 0) output[group.x] = local[0];
}

struct Cell { half2 flow; uchar2 marks; char level; bool on; };

static int count(const device Cell *cells, int2 at, int2 size) {
    int n = 0;
    int2 d;
    for (d.y = -1; d.y <= 1; d.y++)
        for (d.x = -1; d.x <= 1; d.x++) {
            if (all(d == int2(0))) continue;
            int2 q = (at + d + size) % size;
            n += cells[q.y * size.x + q.x].on ? 1 : 0;
        }
    return n;
}

kernel void life(const device Cell *now [[buffer(0)]], device uint *next [[buffer(1)]], constant int2 &size [[buffer(2)]], uint2 gid [[thread_position_in_grid]]) {
    int2 at = int2(gid);
    int n = count(now, at, size);
    const device Cell *cell = &now[at.y * size.x + at.x];
    uint value = 0;
    switch (n) {
    case 2: value = cell->on; break;
    case 3: value = 1; break;
    default: value = 0; break;
    }
    float2 flow = float2(cell->flow) * 0.5f;
    next[at.y * size.x + at.x] = value | (as_type<uint>(half2(flow)) & 0xff00u) | uint(cell->marks.y + cell->level);
}

struct Small { ushort a; uchar b; bool c; };
kernel void smallValues(device ushort *p [[buffer(0)]], device Small *s [[buffer(1)]], device uchar4 *q [[buffer(2)]], device half *h [[buffer(3)]], uint i [[thread_position_in_grid]]) {
    p[i] = p[i + 1] + 1;
    h[i] *= 0.5h;
    s[i].b = 3;
    s[i].c = s[i].a > 2;
    q[i] = uchar4(i);
}
