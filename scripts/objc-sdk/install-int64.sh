#!/usr/bin/env bash
# Installs the Swift SDK whose Int is 64 bits wide (decision 0033), which `scripts/build-wasm.sh
# --int64` builds with: swift-objc-wasm's Objective-C runtime SDK with a second build of the
# standard library. It carries its own compiler, so it runs on the hosts it is released for.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
SDK="swift-$(cat "$here/../../.swift-version")-RELEASE_wasm-objc-int64"
case "$(uname -s)-$(uname -m)" in
  Linux-x86_64) RELEASE=linux-2; HOST=linux-x86_64; CHECKSUM=51bed00efb1cea1e44324c21018262e7cc5f25e5a8f5c14f35cecea195568749;;
  *) echo "error: $SDK is released for Linux x86_64 hosts only so far" >&2; exit 1;;
esac
URL="https://github.com/iamcgn/swift-objc-wasm/releases/download/$RELEASE/$SDK-$HOST.artifactbundle.tar.gz"
"$here/../swift-retry-crash.sh" swift sdk install "$URL" --checksum "$CHECKSUM"
"$here/add-api-notes.sh"
