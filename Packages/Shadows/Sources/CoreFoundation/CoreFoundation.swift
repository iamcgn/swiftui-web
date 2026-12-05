// `import CoreFoundation` on wasm (decision 0021): the wasm SDK has no Core Foundation, and
// packages import it by name for its CF types and constants (Kingfisher's image code, keychain
// wrappers). WebFoundation's names (CoreFoundation.swift there) are what it means here.
#if os(WASI)
@_exported import WebFoundation
// CGFloat, which Core Foundation's overlay declares on iOS (decision 0027).
@_exported import WebCGFloat
#endif
