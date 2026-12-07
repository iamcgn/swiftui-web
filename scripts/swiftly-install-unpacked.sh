#!/bin/bash
# swiftly-install-unpacked.sh <version>: installs Swift <version> for swiftly on macOS without
# Apple's installer, for a user with no login session (the Mac's laptop-ci runner runs as its own
# macOS user from a LaunchDaemon, where `installer -target CurrentUserHomeDirectory`, which
# swiftly install runs, exits 1). The toolchain package is unpacked into the toolchains
# directory swiftly itself installs to, and swiftly's config is told it is installed and in use,
# so swiftly's proxies and `swiftly use` find it as if swiftly had installed it.
set -euo pipefail
version=${1:?usage: swiftly-install-unpacked.sh <version>}
[ "$(uname)" = Darwin ] || { echo "swiftly-install-unpacked.sh: macOS only" >&2; exit 1; }
toolchains="$HOME/Library/Developer/Toolchains"
dest="$toolchains/swift-$version-RELEASE.xctoolchain"
config="${SWIFTLY_HOME_DIR:-$HOME/.swiftly}/config.json"
[ -f "$config" ] || { echo "swiftly-install-unpacked.sh: no swiftly config at $config (run swiftly init first)" >&2; exit 1; }

if [ ! -x "$dest/usr/bin/swiftc" ]; then
  work=$(mktemp -d)
  trap 'rm -rf "$work"' EXIT
  curl -fsSL --retry 3 -o "$work/swift.pkg" \
    "https://download.swift.org/swift-$version-release/xcode/swift-$version-RELEASE/swift-$version-RELEASE-osx.pkg"
  pkgutil --check-signature "$work/swift.pkg"
  pkgutil --expand-full "$work/swift.pkg" "$work/expanded"
  swiftc=$(find "$work/expanded" -path '*/usr/bin/swiftc' -type f -o -path '*/usr/bin/swiftc' -type l | head -1)
  [ -n "$swiftc" ] || { echo "swiftly-install-unpacked.sh: no usr/bin/swiftc in the package" >&2; exit 1; }
  root=${swiftc%/usr/bin/swiftc}
  mkdir -p "$toolchains"
  rm -rf "$dest.partial"
  ditto "$root" "$dest.partial"
  mv "$dest.partial" "$dest"
fi

python3 - "$config" "$version" <<'PY'
import json, sys
path, version = sys.argv[1], sys.argv[2]
with open(path) as f:
    config = json.load(f)
installed = config.get("installedToolchains") or []
if version not in installed:
    installed.append(version)
config["installedToolchains"] = installed
config["inUse"] = version
with open(path, "w") as f:
    json.dump(config, f, indent=2)
PY
# A swiftly set up with --skip-install starts unlinked (no proxies in its bin directory), so
# `swift` would be Xcode's; link it to the toolchain now in use.
swiftly link >/dev/null 2>&1 || swiftly link
hash -r
# swiftly's own proxy, as the job's later steps call it, must now run this toolchain.
if ! out=$(swift --version 2>&1) || ! grep -q "Swift version $version" <<<"$out"; then
  echo "swiftly-install-unpacked.sh: swiftly's swift does not run Swift $version: $out" >&2
  echo "swift is $(command -v swift); swiftly config:" >&2
  cat "$config" >&2
  ls -l "${SWIFTLY_BIN_DIR:-$(dirname "$config")/bin}" >&2 || true
  exit 1
fi
echo "Installed Swift $version at $dest"
