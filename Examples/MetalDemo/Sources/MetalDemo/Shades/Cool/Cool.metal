#include <metal_stdlib>
#include "Shade.h"
using namespace metal;

kernel void coolShade(device uint *shades [[buffer(0)]]) { shades[0] = SHADE; }
