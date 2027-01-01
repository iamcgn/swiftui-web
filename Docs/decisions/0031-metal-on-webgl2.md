# 0031 — Metal's drawing API on WebGL2

Date: 2026-12-31
Status: accepted (Corey, 2026-12-30: "What about metal to vulkan or something? Can we make that
work in the browser?"; the coordinator settled on WebGL2 first)

## Context

Decision 0030 translates SwiftUI's `[[ stitchable ]]` shader functions to GLSL ES 3.0 and leaves
Metal's own drawing API out. PR 1529 gave the corpus Metal's protocols, descriptors and enums
(`WebMetal`, re-exported by Shadows' `Metal`) so code that draws with Metal compiles, but no
device exists, so nothing draws.

The corpus's Metal drawing is OscarWeather's two MapLibre custom style layers (radar and wind):
vertex and fragment functions, no compute kernels. One library is compiled from a source string at
run time (`makeLibrary(source:)`), the other comes from the app's `.metal` file
(`makeDefaultLibrary()`). They use per-vertex data read by `[[vertex_id]]` and `[[instance_id]]`
with pointer arithmetic, uniform structs from `setVertexBytes` / `setFragmentBytes`, up to eight
fragment textures (r8, rg8 with mipmaps, rgba8, rg16 float), samplers declared in the shader,
derivatives, gradient sampling, triangle strips, instanced draws and premultiplied-alpha blending.
OldOS's camera draws into an `MTKView`.

A page has no Vulkan; WebGPU is the browser's modern GPU API. But MapLibre GL JS draws a custom
layer inside its own WebGL context, between the map's other layers, and a WebGPU device can't draw
into a WebGL context.

## Decision

- **A WebGL2 device:** a device (`_WebGLDevice`) whose buffers, textures, samplers, libraries,
  pipelines and command buffers are Swift objects conforming to 1529's protocols. Buffers and
  textures keep their bytes in Swift; an encoder records each draw with everything it reads
  resolved (programs, textures with WebGL's sampler settings, uniforms read out of the bytes), so
  the page's part is a short replay. It reaches apps through MapLibre's backend resource, the one
  host that draws its frames; `MTLCreateSystemDefaultDevice()` stays nil until something presents
  a drawable, so apps that draw into an `MTKView` keep taking their fallback.
- **Shaders:** `MetalShaderTranslator` grows from stitchable functions to `vertex` and `fragment`
  functions, translated to a GLSL ES 3.0 program pair with a binding table:
  - A `[[buffer(n)]]` pointer is read from a float texture by index, so `[[vertex_id]]`,
    `[[instance_id]]` and pointer arithmetic all work.
  - A `[[buffer(n)]]` reference to a struct becomes uniforms filled from the bytes by Metal's layout.
  - Each texture and sampler pair a function samples becomes a GLSL sampler; a helper that takes
    textures is specialised per call.
  - `half` becomes `float`, Metal's clip depth (0 to 1) becomes GL's (-1 to 1), and
    `clamp_to_zero` is done in the shader, which WebGL2 has no border colour for.
  - `makeLibrary(source:)` translates at run time. `makeDefaultLibrary()` translates the app's
    `.metal` files, which the web build copies beside the assets (`metal/`), read the way a
    bundle resource is. Their own headers (`#include "Common.h"`, copied there too) are read in
    where the line stands, once per library; Metal's own (`<metal_stdlib>`) are dropped.
- **MapLibre:** the page adds each custom layer to MapLibre GL JS beneath the style layer that
  follows it. GL JS's `render(gl, …)` asks Swift synchronously (a host element's new `ask`, which
  returns an answer within the page's task), with the frame's matrix converted to MapLibre
  Native's world-pixel projection. The layer's `draw(in:with:)` runs with a recording
  `renderEncoder`, and the answer (resources the context hasn't had at their current revision,
  then the draws) is replayed in MapLibre's WebGL context before it draws the next layer. A
  layer's `setNeedsDisplay()` makes GL JS draw a frame. The backend resource's `mtkView` is a
  stand-in with the formats a pipeline matches (the map's own `MTKView` doesn't exist).
- **Our own tests:** the corpus's shaders have no licence, so our tests use shaders written here
  that exercise the same features. The real layers are proven through the app build the sweep does.
- **Page size:** an app that doesn't import Metal carries none of this; one that does carries the
  translator, since a library can be compiled from a string at run time.

## Not covered, and why

- **Compute kernels and the compute encoder:** WebGL2 has no compute stage. They wait for a WebGPU
  device, which nothing in the corpus needs yet.
- **Render targets other than the map's:** drawing into a texture, and an `MTKView`'s drawable
  (OldOS's camera), need a framebuffer path and an `MTKView` host of their own. OldOS's camera is
  better served by the camera host element.
- **Metal features GLSL ES 3.0 lacks:** `[[center_no_perspective]]` and other interpolation
  qualifiers draw as perspective-correct, which a screen-space quad can't tell apart. Argument
  buffers, indirect draws, tessellation, raster order groups and `as_type` on pointers are left
  out with the reason, and the pipeline fails to build, as Metal's would.
- **Depth and stencil:** depth testing follows the depth-stencil state; stencil operations are kept
  but not applied, and custom layers draw without a depth buffer of their own.

## Consequences

- A Metal custom layer draws in the browser, in map order, with the camera of the frame it draws
  in, and one more synchronous call into Swift per layer per frame.
- A shader feature the translator doesn't know makes `makeLibrary` throw or `makeFunction` return
  nil, which apps already handle, so the layer draws nothing rather than drawing wrong.
- The Canvas2D, Core Graphics and Cairo painters have no GPU and no map: Metal there stays without
  a device.
