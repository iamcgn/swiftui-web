# 0032 — Metal's drawing API on WebGPU

Date: 2026-12-31
Status: accepted (Corey, 2026-12-30: "Your job is about Metal rendering not all SwiftUI web
rendering"; "Patchy support is fine by me if it offers the performance gains
and compatibility gap coverage that I think it will")

## Context

Decision 0031 draws an app's Metal through WebGL2 where the canvas is MapLibre's. WebGL2 has no
compute shaders, no storage buffers and no indirect draws, and its device has no `MTKView`
drawable. WebGPU has all of them, and its commands (queues, encoders, pipelines, bind groups) are
Metal's by other names. It can't draw into MapLibre's WebGL context, so 0031 keeps the map.

## Decision

- **A WebGPU device behind the same protocols** (`Packages/WebGPUMetal`), which Shadows' `Metal` and
  `MetalKit` re-export, so an app's `import Metal` has it. `MTLCreateSystemDefaultDevice()` returns
  it, or nil where the browser has none, as Metal does on a Mac without a GPU. Map layers keep
  0031's device, which MapLibre hands them itself.
- **The page asks for its GPU before the app starts** (`Runtime/boot.js`), because Metal's call
  answers at once and WebGPU's doesn't. `scripts/build-wasm.sh` puts that ahead of the bundle's
  start for an app whose wasm names the page's GPU, so other apps never wait for one.
- **Command buffers are recorded in Swift** as a list of numbers and one block of bytes, handed
  over once at `commit()` and replayed by `Runtime/metal.js`. A draw costs no call out of wasm.
- **Buffers are wasm memory.** `contents()` is a real pointer; `commit()` uploads the 4 KB pages
  that changed. A command buffer's status is completed once the GPU is done and what it wrote is
  read back, for an app that has a completed handler or looks at the status; for one that does
  neither nothing is copied. Shared buffers come back whole, so one that a kernel writes each frame
  is best private, as on a Mac. A shared texture that frames on screen draw into comes back the
  first time, and after that with each frame if the app has read it.
- **Shaders are compiled, not rewritten as text** (`Packages/MSLCompiler`, Metal's language to
  WGSL). WGSL converts nothing by itself, has no `?:`, no pointers kept in variables and no 8- or
  16-bit values in buffers, so the compiler types every expression, makes a copy of a helper for
  each buffer it's given, and lays structs out by Metal's rules. A function it can't take is left
  out with its line and reason; the rest of the file works.
- **`MTKView` is a canvas of its own beneath the app's**, asked for a frame as the display
  refreshes, with at most three frames in flight. An app that calls `draw()` itself is drawn when it
  says; a view that isn't opaque has its canvas over the app's instead, and over a camera's picture.

## What works

Checked by `Packages/MSLCompiler/Tests` (each module also goes to Chromium's own WGSL compiler)
and `Examples/MetalDemo` in Chromium, which ci.yml draws on a software GPU. The site has it at
`/metal/` (`scripts/build-landing.sh`), where the page says what stops it if it can't draw.

| Metal | |
| --- | --- |
| Drawing | render pipelines, vertex descriptors, `[[vertex_id]]` and `[[instance_id]]`, indexed, instanced and indirect draws, points with `[[point_size]]`, blending, write masks, depth and stencil, culling, scissor, viewport, 4x antialiasing with resolve |
| Targets | `MTKView` and `CAMetalLayer` drawables, render to texture, several colour targets, depth textures |
| Compute | kernels, `dispatchThreads` and `dispatchThreadgroups`, threadgroup memory (declared or `[[threadgroup(n)]]`), barriers, integer atomics, reading and writing textures, kernels that write the drawable |
| Resources | shared, private and managed buffers, `setBytes`, 2D, array, cube, 3D, depth and mipmapped textures, samplers (made or declared), blits, mipmap generation, `MTKTextureLoader` |
| Shaders | structs of any layout, `packed_`, `half`, `short`, `uchar` and `bool` in buffers, helpers with references and pointers, overloads, function templates, struct methods, constants, enums, function constants, MRT, depth output, derivatives, gather, comparison sampling |
| Libraries | `makeLibrary(source:)`, `makeFunction(name:constantValues:)`. `makeDefaultLibrary()` compiles the app's `.metal` files, which the build copies beside the assets with the headers they include (`scripts/metal-sources.py`; two headers of one name stay apart) |

## What doesn't

| Metal | Why |
| --- | --- |
| `waitUntilCompleted()` returns before the GPU is done | a page can't block; completed handlers and `await completed()` work |
| Vertex functions that write buffers, `atomic<float>`, reading the target with `[[color(n)]]`, wireframe fill, raster order groups | WebGPU has no form of them |
| Argument buffers, arrays of textures | WebGPU binds each resource on its own; a small fixed array could be unrolled |
| Tessellation, mesh and object shaders, ray tracing | WebGPU has none; the first two could be compute passes |
| SIMD-group functions | WebGPU has them only as an extra some browsers offer |
| Struct templates, constructors and default member values, unions | ordinary compiler work, not done |
| MetalFX, Metal Performance Shaders, MetalKit meshes | whole libraries of their own |
| What the app paints in front of a view that isn't opaque | the view's canvas is above the app's, so what overlaps it in front is hidden; what the app paints behind it does show |
| Drawing inside MapLibre | a WebGL canvas (decision 0031) |

## Speed

One Metal scene (`Examples/MetalDemo`, `?scene=swarm`), one frame with the app's Swift, the page's
script and the GPU, in milliseconds. Corey's M1 Pro, macOS 27.0.1, Chrome 159, 1472 x 1030, on
2026-12-31 while CI jobs ran beside it (load 144); the middle of up to 25 batches. The two devices'
pictures match in every row. "By hand" is the same scene written straight in WebGL2, with no Metal
and no Swift.

| | WebGPU | WebGL2 device (0031) | WebGL2 by hand |
| --- | --- | --- | --- |
| 200 draw calls | 0.33 | 19.6 | 0.18 |
| 1,000 draw calls | 1.0 | 93.5 | 0.44 |
| 4,000 draw calls | 3.5 | 374 | 1.3 |
| 1,000 instances, one draw | 0.24 | 2.0 | 0.14 |
| 10,000 instances, one draw | 0.46 | 15.4 | 0.40 |
| 50,000 instances, one draw | 1.35 | 71.1 | 1.67 |

What only WebGPU draws: lit cubes 0.30, 100,000 particles moved by a kernel 0.82, a fractal from a
kernel 0.56, blurred glow 0.67.

The last column says where the difference comes from: not the browser's API but how the WebGL2
device hands a frame over (a dictionary, JSON and base64 for each draw, against numbers in one
block of memory here). A map layer makes a few draws a frame, where that costs little; the same
hand-over would make 0031's device about as quick if an app needs it. So WebGPU's gain is what it
can draw.

## Size

A small release app (a UIKit view in SwiftUI), its wasm in brotli bytes
(`Playwright/webgpu-metal/size.sh`, 2026-12-31):

| The app | Bytes | Over no Metal |
| --- | --- | --- |
| No Metal | 4,147,770 | |
| Asks for a device and gets WebMetal's nil (decision 0031 alone) | 4,221,114 | 73 KB, 1.8% |
| Imports MetalKit and never asks for a device | 4,288,233 | 140 KB, 3.4% |
| Asks for this device | 4,408,133 | 260 KB, 6.3% |

An app that imports no Metal pays nothing and its page asks for no GPU. The linker keeps a class for
its protocol conformances whether or not anything makes one, so the shader compiler sits behind
closures the device sets (`_ShaderFile`): importing alone cost 231 KB before that. Loading the
compiler as a wasm of its own would carry Swift's runtime twice, which is more than it saves.

## OldOS's camera

The corpus's one `MTKView`: the iris over the camera, whose shaders are a string in `Camera.swift`.
Its own classes, cut from the app unchanged but for one `#selector` (the stock wasm SDK has no
Objective-C), draw the blades opening and closing over a camera's picture
(`Playwright/webgpu-metal/oldos-iris.sh`, Chromium). Its display link's `timestamp` is subtracted
from `CACurrentMediaTime()`, one clock on iOS and two here until then, so the blades stood still;
the links now run on the media clock (`UIKitScene.advanceDisplayLinks`). The iris was drawn on its
own: the rest of the camera screen hasn't been.

## Browsers

- Chrome on Linux (software GPU) and on Corey's Mac: every scene draws, no errors.
- Safari: unproven. The iPhone simulator (Safari 26.5) offers it no GPU; there the demo says so on
  screen instead of staying blank. On the laptop the CI runner's Safari never answered, with frames
  from a timer too: it needs a Safari somebody is signed in to and can see.

## Next

1. Safari on a Mac in use, and a real iPhone.
2. The rest of OldOS's camera screen. No app of the corpus has a compute kernel.
3. Paint under a clear view.
