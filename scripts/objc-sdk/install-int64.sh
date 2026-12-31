#!/usr/bin/env bash
# Installs the Swift SDK whose Int is 64 bits wide (decision 0033), which `scripts/build-wasm.sh
# --int64` builds with: swift-objc-wasm's Objective-C runtime SDK with a second build of the
# standard library. It carries its own compiler, so it runs on the hosts it is released for.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
SDK="swift-$(cat "$here/../../.swift-version")-RELEASE_wasm-objc-int64"
case "$(uname -s)-$(uname -m)" in
  Linux-x86_64) RELEASE=linux-1; HOST=linux-x86_64; CHECKSUM=f1247a97a7d9e61af55b715d8529c47627e99f9bda9f821258de986a252d9633;;
  *) echo "error: $SDK is released for Linux x86_64 hosts only so far" >&2; exit 1;;
esac
URL="https://github.com/iamcgn/swift-objc-wasm/releases/download/$RELEASE/$SDK-$HOST.artifactbundle.tar.gz"
"$here/../swift-retry-crash.sh" swift sdk install "$URL" --checksum "$CHECKSUM"
"$here/add-api-notes.sh"
