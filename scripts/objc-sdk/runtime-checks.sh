#!/usr/bin/env bash
# Runtime checks on the Objective-C runtime wasm SDK (decision 0023): packages under
# Tests/RuntimeSDK exercise what only that runtime does (Core Data's `@NSManaged` accessors,
# added through +resolveInstanceMethod:). The SDK ships no XCTest or swift-testing, so each is an
# executable that prints its checks and traps when one fails; it is built with the SDK and run on
# WasmKit, as swift-objc-wasm runs its end-to-end packages. macOS arm64 only, as the SDK is.
set -uo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
SDK=${SDK:-swift-$(cat "$ROOT/.swift-version")-RELEASE_wasm-objc}
WASMKIT=${WASMKIT:-$HOME/Library/Developer/Toolchains/swift-$(cat "$ROOT/.swift-version")-RELEASE.xctoolchain/usr/bin/wasmkit}
[[ -x "$WASMKIT" ]] || WASMKIT="$(command -v wasmkit || true)"
[[ -n "$WASMKIT" ]] || { echo "FAIL no wasmkit (set WASMKIT)"; exit 1; }
status=0
for pkg in "$ROOT"/Tests/RuntimeSDK/*/; do
  name="$(basename "$pkg")"
  # The SDK builds with SwiftPM's native build system (scripts/build-wasm.sh says why).
  if ! (cd "$pkg" && swift build --build-system native --swift-sdk "$SDK" --scratch-path .build/wasm-objc); then
    echo "FAIL $name (build)"; status=1; continue
  fi
  if "$WASMKIT" run "$pkg/.build/wasm-objc/debug/$name.wasm"; then echo "PASS $name"; else echo "FAIL $name (run)"; status=1; fi
done
exit $status
