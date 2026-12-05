# 0027 — CGFloat is its own type on wasm

Date: 2026-12-04
Status: accepted (with swift-objc-wasm patch 0010, SDK v0.1.7)

## Context

Decisions 0006 and 0014 made wasm's `CGFloat` a typealias of `Double`, the cheapest way to
declare it without Foundation. On iOS it is a struct, and so it is in swift-corelibs Foundation
on Linux, so packages and apps declare members for both types. With the alias, each pair is a
redeclaration on wasm:

- GRDB's `#if canImport(CoreGraphics)` conformance of CGFloat to `DatabaseValueConvertible`
  repeats Double's: 11 errors in GRDB, which block BreadBuddy's app module (17).
- PureSwiftUI's CGFloat and Double conversions (OldOS, about 100 errors).
- Our own code skipped its CGFloat members on wasm (`Animatable`, `VectorArithmetic`, Charts'
  plottables, SceneKit's vector initialisers, Cassowary's operators), so an app that calls them
  with a CGFloat in a generic context did not build.

## Decision

- A module `WebCGFloat`, with nothing below it, declares `public struct CGFloat` wrapping a
  Double (`native`, `NativeType`), with the API iOS has: `BinaryFloatingPoint`, `Codable`,
  `Hashable` (hashing as its Double, so `AnyHashable` agrees with Double's), `Strideable`,
  `CVarArg`, `Double(_:)` and `Float(_:)` from it, and the C maths functions CoreGraphics's
  overlay adds for it. It is empty off wasm: Linux keeps Foundation's CGFloat, Apple platforms
  CoreGraphics's.
- WebGraphics re-exports it, and so do the `CoreGraphics` and `CoreFoundation` shadows.
- The compiler converts Double and CGFloat implicitly (SE-0307) only for a CGFloat declared in a
  module it knows by name (CoreGraphics, Foundation or CoreFoundation). The Objective-C runtime
  SDK's compiler adds `WebCGFloat` to that list (swift-objc-wasm patch 0010), and imports C's
  `typedef double CGFloat` as the struct, so `WebCGGeometry`'s C structs have CGFloat fields as
  on iOS. A module of our own named CoreFoundation was the other way; the shadows already have
  that name.
- The members our code left out on wasm come back.

## Evidence

From the Objective-C runtime sweep at the change (SDK v0.1.7, PR 608), against main before it:

- BreadBuddy 28 errors to 0: GRDB 11 to 0, the app module 17 to 0.
- OldOS 892 to 824: PureSwiftUI 84 to 15.
- GistHub went up, all in Runestone: `kern as NSNumber` needs the CGFloat to NSNumber bridge
  that Double has. PR 616 gives the struct that bridge (`_WebNumberBridged`, and
  `CGFloat(truncating:)`).
- Counter's brotli size: 3,241,838 bytes before, 3,247,213 after (budget 4,194,304); 3,239,850
  after PR 616.

## Consequences

- The struct needs a compiler with patch 0010, so it comes with the Objective-C runtime SDK
  (`canImport(ObjectiveC)`, v0.1.7 on). The stock wasm SDK's compiler has no conversion for it,
  so there `WebCGFloat` keeps `CGFloat = Double` and the members that would redeclare Double's
  stay out (`#if !os(WASI) || canImport(ObjectiveC)`): the Linux CI build and `sdk: stock`
  sweeps work as before.
- `CGFloat` and `Double` overloads now differ on wasm as they do on iOS, so code that builds for
  iOS builds here the same way.
