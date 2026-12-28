// SwiftUI shader functions of the kinds apps write, for the MetalShaders plugin: a colour effect
// with a helper and a constant, a distortion, a layer effect that samples around the pixel, one
// that reads a float array, and one the translator leaves out (it samples an image).
#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

constant float kStrength = 0.5;

/// A helper the effects share.
float wave(float x, float time) {
    return sin(x * 0.1 + time * 2) * kStrength;
}

[[ stitchable ]] half4 tint(float2 position, half4 color, float time, half4 tintColor) {
    float amount = saturate(wave(position.x, time) + 0.5h);
    return half4(mix(color.rgb, tintColor.rgb * color.a, amount), color.a);
}

[[ stitchable ]] float2 ripple(float2 position, float2 size, float time) {
    float2 offset = position - size / 2;
    float distance = length(offset);
    return position + normalize(offset) * sin(distance / 8 - time) * 3;
}

[[ stitchable ]] half4 blur(float2 position, SwiftUI::Layer layer, float radius) {
    half4 total = 0;
    for (int i = -2; i <= 2; i++) {
        total += layer.sample(position + float2(i * radius, 0));
    }
    return total / 5;
}

[[ stitchable ]] half4 bars(float2 position, half4 color, device const float *heights, int count, float width) {
    int index = int(position.x / width);
    if (index >= count) { return color; }
    return position.y > heights[index] ? color : half4(0, 0, 0, 1);
}

[[ stitchable ]] half4 sticker(float2 position, half4 color, texture2d<half> image) {
    return color;
}
