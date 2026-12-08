# 0025 — An iOS app's `#if os(iOS)` code is the app

Date: 2026-11-09
Status: accepted

## Context

On wasm every `os(...)` condition is false. An iOS app written for several platforms mostly
spells its differences as `#if os(macOS) … #else … #endif`, and its `#else` is the iOS code, so it
built as iOS. PomPadDo (the sixth app in the browser) also spells them the other way, 22 times
in its iOS target: `#if os(iOS) @Binding var activeTasksCount: Int #endif` in one view, a call
passing `activeTasksCount:` in another. Compiled as not-iOS it is not the app at all: one file
calls an initializer another file does not declare. The browser runs iOS apps, as an iPhone
would (decision 0020's phone frame); their iOS code is what should compile.

There is no compiler flag that makes `os(iOS)` true for a wasm triple, and Apps/upstream/*
stays exactly its pin (scripts/check-apps.sh).

## Decision

`Apps/ios-conditions.txt` lists the apps whose iOS branches are the app. For each,
`scripts/ios-conditions.py` (run by `scripts/build-wasm.sh` for the Apps package, before every
build) writes `Apps/ios-sources/<app>`: the upstream tree with `os(iOS)` replaced by `true` in
`#if` and `#elseif` lines and nothing else (same files, same lines, so diagnostics keep their
line numbers; the copy is not committed). The app's target in `Apps/Package.swift` builds the
copy. `canImport` conditions still decide by what the SDK has, so `#if os(iOS) &&
canImport(ActivityKit)` stays out.

An app is listed when it needs it. The five apps already in the browser are not: their code
under `os(iOS)` is either absent or would bring in APIs they do not need here, and their pass
in CI is the measure.

## Consequences

The app's source is still upstream's, unchanged; what changes is the platform it is compiled
for, which is the platform it is written for. Diagnostics name `Apps/ios-sources/...` paths
with upstream's line numbers. A later step could do this for every app and drop the list.

## Amendment (2026-12-07): Foundation's halves

FoundationEssentials and FoundationInternationalization are not modules on an iPhone, where
Foundation is one module. The wasm SDK has both, and a file that imports FoundationEssentials sees
its `URL`, `Data` and `JSONDecoder` beside WebFoundation's, which the rest of the app uses
(decision 0017), so its lookups are ambiguous: swift-openapi-runtime 1.13, which imports
FoundationEssentials wherever it can, failed with 45 errors. The rewrite (scripts/ios-conditions.py,
and the coverage sweep's `--ios` mode for apps and the packages it builds from source) makes a
whole-module import of either half an import of Foundation, on the same line.

`canImport` of either half stays true. Reading it as false, as on an iPhone, was tried first and
broke more than it fixed: on an iPhone such a file takes its `canImport(Darwin)` branch, but
`canImport(Darwin)` is false on wasm, so a package with a Darwin, Glibc, FoundationEssentials chain
lost every branch (Alamofire's `Instant` had no `init()`), and swift-http-types and
swift-openapi-runtime took their CoreFoundation paths. With the import rewritten, the
FoundationEssentials branch compiles against WebFoundation.

## Amendment (2026-12-07): Foundation guards against WASI

Some packages keep Foundation API off WASI with a condition that names Foundation:
swift-dependencies declares `DependencyValues.urlSession` under `#if FoundationNetworking &&
!os(WASI)` and `notificationCenter` under `#if canImport(Foundation) && !os(WASI)`, because
swift-corelibs-foundation has neither URLSession nor NotificationCenter on WASI. Here Foundation is
WebFoundation, which has both, and on an iPhone the condition is true, so CriticalMaps'
`@Dependency(\.urlSession)` failed to resolve in its API client and every feature behind it. In an
`#if` or `#elseif` line that names `canImport(Foundation)` or `FoundationNetworking`, the rewrite
reads `os(WASI)` as false. Every other `os(WASI)` condition stays as the compiler decides it:
swift-perception's `#elseif os(WASI)` thread-local storage and ConcurrencyExtras'
`!os(WASI)`-guarded `dlsym` hook are about the platform, not Foundation.
