// Apple's AppIntents re-exports Foundation: a file that imports only AppIntents names
// `LocalizedStringResource`, `URL` and `Date` (CriticalMaps' CriticalMapsShortcuts.swift gives a
// shortcut's `shortTitle: LocalizedStringResource(…)` with no other import). Here that is
// WebFoundation on wasm, as CoreLocation does, and on Linux WebFoundation as well as Foundation,
// since swift-corelibs-foundation has no `LocalizedStringResource`.
#if os(WASI)
@_exported import WebFoundation
#elseif os(Linux)
@_exported import Foundation
@_exported import WebFoundation
#else
@_exported import Foundation
#endif
