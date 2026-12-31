# 0032 — Metal's drawing API on WebGPU

Date: 2026-12-31
Status: experiment on `claude/metal-webgpu` (Corey, 2026-12-30: "Your job is about Metal rendering
not all SwiftUI web rendering"; "Patchy support is fine by me if it offers the performance gains
and compatibility gap coverage that I think it will")

## Context

Decision 0031 draws an app's Metal through WebGL2 where the canvas is MapLibre's. WebGL2 has no
compute shaders, no storage buffers and no indirect draws, and its device has no `MTKView`
drawable. WebGPU has all of them, and its commands (queues, encoders, pipelines, bind groups) are
Metal's by other names. It can't draw into MapLibre's WebGL context, so 0031 keeps the map.

## Decision

- **A WebGPU device behind the same protocols** (`Packages/WebGPUMetal`, products `Metal` and
  `MetalKit`). `MTLCreateSystemDefaultDevice()` returns it, or nil where the browser has none, as
  Metal does on a Mac without a GPU. A page has to ask for the GPU before the app starts
  (`Runtime/boot.js`), because Metal's call answers at once and WebGPU's doesn't.
- **Command buffers are recorded in Swift** as a list of numbers and one block of bytes, handed
  over once at `commit()` and replayed by `Runtime/metal.js`. A draw costs no call out of wasm.
- **Buffers are wasm memory.** `contents()` is a real pointer; `commit()` uploads the 4 KB pages
  that changed. What a kernel wrote is read back before completed handlers run.
- **Shaders are compiled, not rewritten as text** (`Packages/MSLCompiler`, Metal's language to
  WGSL). WGSL converts nothing by itself, has no `?:`, no pointers kept in variables and no 8- or
  16-bit values in buffers, so the compiler types every expression, makes a copy of a helper for
  each buffer it's given, and lays structs out by Metal's rules. A function it can't take is left
  out with its line and reason; the rest of the file works.
- **`MTKView` is a canvas of its own beneath the app's**, asked for a frame as the display
  refreshes, with at most three frames in flight.

## What works

Checked by `Packages/MSLCompiler/Tests` (each module also goes to Chromium's own WGSL compiler)
and `Examples/MetalDemo` in Chromium.

| Metal | |
| --- | --- |
| Drawing | render pipelines, vertex descriptors, `[[vertex_id]]` and `[[instance_id]]`, indexed, instanced and indirect draws, points with `[[point_size]]`, blending, write masks, depth and stencil, culling, scissor, viewport, 4x antialiasing with resolve |
| Targets | `MTKView` and `CAMetalLayer` drawables, render to texture, several colour targets, depth textures |
| Compute | kernels, `dispatchThreads` and `dispatchThreadgroups`, threadgroup memory (declared or `[[threadgroup(n)]]`), barriers, integer atomics, reading and writing textures, kernels that write the drawable |
| Resources | shared, private and managed buffers, `setBytes`, 2D, array, cube, 3D, depth and mipmapped textures, samplers (made or declared), blits, mipmap generation, `MTKTextureLoader` |
| Shaders | structs of any layout, `packed_`, `half`, `short`, `uchar` and `bool` in buffers, helpers with references and pointers, overloads, constants, enums, function constants, MRT, depth output, derivatives, gather, comparison sampling |
| Libraries | `makeLibrary(source:)`, the app's `.metal` files, `makeFunction(name:constantValues:)` |

## What doesn't

| Metal | Why |
| --- | --- |
| `waitUntilCompleted()` returns before the GPU is done | a page can't block; completed handlers and `await completed()` work |
| Vertex functions that write buffers, `atomic<float>`, reading the target with `[[color(n)]]`, wireframe fill, raster order groups | WebGPU has no form of them |
| Argument buffers, arrays of textures | WebGPU binds each resource on its own; a small fixed array could be unrolled |
| Tessellation, mesh and object shaders, ray tracing | WebGPU has none; the first two could be compute passes |
| SIMD-group functions | WebGPU has them only as an extra some browsers offer |
| Templates, methods in structs | ordinary compiler work, not done |
| MetalFX, Metal Performance Shaders, MetalKit meshes | whole libraries of their own |
| Drawing inside MapLibre | a WebGL canvas (decision 0031) |
