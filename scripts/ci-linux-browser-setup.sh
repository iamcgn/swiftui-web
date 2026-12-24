#!/bin/bash
# The browser job's Linux parts on GitHub's ubuntu-24.04: Swift through swiftly (at
# $SWIFT_VERSION, with ~/.swiftly/env.sh, the file every step sources on the Mac), the wasm SDK,
# binaryen and brotli from Homebrew (Ubuntu's binaryen is too old for wasm-opt's flags here), and,
# with --inter, Inter as fontconfig's system-ui and sans-serif. Linux's default DejaVu Sans is
# about 8% wider than Apple's system font, enough to cut labels short ("Welcome to Em…"); Inter
# is a free font close to its widths (the Dec 24 trial on claude/linux-browser-trial).
set -euo pipefail
version="${SWIFT_VERSION:?}"
sudo apt-get update -qq
sudo apt-get install -y -qq libcurl4-openssl-dev
eval "$(/home/linuxbrew/.linuxbrew/bin/brew shellenv)"
brew install binaryen brotli
echo "/home/linuxbrew/.linuxbrew/bin" >> "${GITHUB_PATH:-/dev/null}"
work="${RUNNER_TEMP:-/tmp}/swiftly-install"
mkdir -p "$work" && cd "$work"
curl -fsSLO "https://download.swift.org/swiftly/linux/swiftly-$(uname -m).tar.gz"
tar zxf "swiftly-$(uname -m).tar.gz"
./swiftly init --quiet-shell-followup --assume-yes --skip-install
home="${SWIFTLY_HOME_DIR:-$HOME/.local/share/swiftly}"
. "$home/env.sh"
swiftly install --use "$version"
mkdir -p ~/.swiftly
echo ". \"$home/env.sh\"; hash -r" > ~/.swiftly/env.sh
cd "${GITHUB_WORKSPACE:-$OLDPWD}"
. ~/.swiftly/env.sh
swift --version
wasm-opt --version
if [ "${1:-}" = --inter ]; then
  sudo apt-get install -y -qq fonts-inter
  mkdir -p ~/.config/fontconfig
  cat > ~/.config/fontconfig/fonts.conf <<'XML'
<?xml version="1.0"?>
<!DOCTYPE fontconfig SYSTEM "fonts.dtd">
<fontconfig>
  <alias binding="strong"><family>system-ui</family><prefer><family>Inter</family></prefer></alias>
  <alias binding="strong"><family>sans-serif</family><prefer><family>Inter</family></prefer></alias>
</fontconfig>
XML
  fc-cache -f >/dev/null
  echo "system-ui: $(fc-match system-ui)"
fi
