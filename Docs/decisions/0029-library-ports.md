# 0029 — Web versions of libraries apps pin

Date: 2026-12-26
Status: accepted (Corey, 2026-12-25: "build all" for MapLibre, Sentry and SDWebImage)

## Context

After the Swift 6.4.4 sweep, almost all of the corpus's remaining errors were in apps' pinned libraries
that can't build for wasm. Some ship only as a prebuilt Apple binary: MapLibre Native, Sentry's
frameworks and MailCore2. Others are Objective-C sources (SDWebImage has about 70 files) that the
sweep doesn't compile. MapLibre alone accounts for about 258 of OscarWeather's 267 errors. SDWebImage
accounts for Mlem's Media package and OldOS's `WebImage`. Sentry accounts for Dime's 23.

## Decision

SwiftUIWeb carries its own web version of such a library, as it carries Apple's frameworks:

- **Name:** a module under the library's own module name (`Sentry`, `SDWebImage`, `MapLibre`), so
  the app's `import` lines don't change.
- **Linking:** a product an app links in place of the library's package, as it links SwiftUIWeb's
  Apple frameworks.
- **Behavior:** it does what the library does, on the browser's own facilities, not as a mock
  (decision 0021):
  - Sentry sends events to the app's DSN with fetch.
  - SDWebImage decodes with the browser's image decoders.
  - MapLibre draws with MapLibre's own web library, maplibre-gl-js (BSD-3-Clause).
- **Page size:** an app that doesn't link a library carries none of it.
- **Sweep:** the coverage sweep (`PORTS` in `Tools/Coverage/sweep.py`) doesn't build the package's
  own target, and builds what depends on it against SwiftUIWeb's. A web version that is built on
  the app's other pinned packages (NIOSSL on swift-nio's NIOCore) is built from SwiftUIWeb's sources
  in the package target's place instead (`SOURCE_PORTS`). Such a web version lives in a package
  of its own (`Packages/NIOSSLWeb`), since a dependency in SwiftUIWeb's manifest would sit beside
  the copy the sweep builds from source (two packages declaring NIOCore fail every sweep).

At first not every pinned library got one: swift-nio-ssl and MailCore2 (raw TCP sockets for mail)
and Firebase (dozens of binary and Objective-C targets for 2 errors) stayed out. Corey's finish
line of Dec 30 ("parity and all those tests app build with no errors") brings them in too. Where
a call needs what a page can't do, the web version follows the SDK's convention for it (a stream
or socket opens into the error a device with no network gives) and the support list says so.
swift-nio-ssl's client handler is one: a page has no TCP socket, so it closes the connection with
ENETDOWN and passes no write on, and nothing an app meant to encrypt leaves in plain text.
MailCore2 is another: its messages are built and parsed for real, and each IMAP or SMTP operation
completes with MailCore's connection error, its underlying error ENETDOWN.

A library an app pins that can no longer be fetched at all gets one the same way. EhPanda pins
EhPanda-Team's forks of TTProgressHUD, AlertKit (rebeloper's) and its own DeprecatedAPI, and all
three are gone from GitHub, so the app can't build on Xcode either. Their web versions follow the
upstream libraries' API as EhPanda calls it.

## Consequences

- No test, sweep or demo of ours sends anything to an app's own service. Sentry's tests check the
  requests a capture makes through a stand-in transport that keeps them, with `.invalid` DSNs.
  Sweeps only compile.
- A web version has to follow the library's API as apps call it, so it grows as the sweep shows
  new calls, like the framework modules do.
- MapLibre's map is a page element beneath the canvas (`HostElement.Kind.script`), not painted
  into it. The map view clears its frame on the canvas, so annotation views, ornaments and app
  overlays still paint above the map. The app's own gestures move the camera, and the page's
  map follows; the map element takes no input itself.
- MapLibre GL JS 5.24.1 loads from jsDelivr with its integrity hash, only when a map first
  shows: about 275 KB compressed for a page with a map, nothing for one without. Tiles,
  glyphs and sprites come from wherever the app's style points; we name no tile service.
