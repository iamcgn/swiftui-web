// Apple's `Metal` module for wasm: SwiftUIWeb's WebMetal under Apple's module name (WebMetal's
// Metal.swift says what it holds and why it lives in the root package), with the device
// WebGPUMetal has where the browser has WebGPU (decision 0032).
#if os(WASI)
@_exported import WebMetal
@_exported import WebGPUMetal
#endif
