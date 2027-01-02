#include <metal_stdlib>
#include "Shade-2.h"
using namespace metal;

kernel void warmShade(device uint *shades [[buffer(0)]]) { shades[0] |= uint(SHADE) << 24; }
