// The shader functions ShaderDemo runs: one of each effect, and one the translator leaves out.
#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

/// Paints every pixel `to`, keeping its alpha.
[[ stitchable ]] half4 recolor(float2 position, half4 color, half4 to) {
    return half4(to.rgb * color.a, color.a);
}

/// Mirrors the view left to right.
[[ stitchable ]] float2 mirror(float2 position, float4 bounds) {
    return float2(bounds.z - position.x, position.y);
}

/// Shows the layer `dx` points to the right of each pixel.
[[ stitchable ]] half4 shifted(float2 position, SwiftUI::Layer layer, float dx) {
    return layer.sample(position + float2(dx, 0));
}

/// Samples an image, which isn't passed to the browser: the view draws as it is.
[[ stitchable ]] half4 sticker(float2 position, half4 color, texture2d<half> image) {
    return color;
}
