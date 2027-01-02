// `import XCTest` in an app's own code on wasm (decision 0021). The wasm SDK's XCTest is built
// against the SDK's Foundation, so beside this project's `Foundation` its module can't be read
// (the compiler stops on `_BridgedStoredNSError`). Point-Free's libraries import it outside
// tests (xctest-dynamic-overlay before 1.0 re-exports `XCTFail` from it, and swift-dependencies
// adds a test observer through `XCTestObservationCenter` on WASI), and an app can run its own
// cases in a page: WebGraphics' WebXCTest has the cases, suites, assertions, expectations and
// observers, tested natively.
#if os(WASI)
@_exported import WebXCTest
#endif
