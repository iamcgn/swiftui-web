// Apple's `Metal` module for wasm: SwiftUIWeb's WebMetal under Apple's module name (WebMetal's
// Metal.swift says what it holds and why it lives in the root package).
#if os(WASI)
@_exported import WebMetal
#endif
