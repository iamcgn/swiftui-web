// Apple's `MetalKit` module for wasm (OldOS's camera iris): WebGPUMetalKit's `MTKView`, its
// delegate and `MTKTextureLoader` (decision 0032), with Metal re-exported beside them as Apple's
// does. Where the browser has no WebGPU the device is nil and the view has no drawable, which apps
// guard on before they encode, as they do on a Mac without a Metal-capable GPU.
#if os(WASI)
@_exported import Metal
@_exported import WebGPUMetalKit
#endif
