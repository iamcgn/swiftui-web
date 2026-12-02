# SQLite3

The module Apple's SDK names `SQLite3`, so an app's `import SQLite3` (and packages such as GRDB
and SQLite.swift that wrap it) builds for the web.

SQLite's source is not in this repository. The target re-exports `SwiftToolchainCSQLite` from
the Swift project's own SQLite package,
[swift-toolchain-sqlite](https://github.com/swiftlang/swift-toolchain-sqlite), pinned to an
exact version in `Package.swift` (1.0.13, SQLite 3.53.4). SwiftPM downloads a package only for
the products an app uses, so only an app that depends on the `SQLite3` product downloads SQLite.
SQLite is in the public domain.

That package builds SQLite as it comes, for WASI too (no loadable extensions, no threads, no
shared-memory WAL). It does not turn on the extras Apple's build has (full-text search, R*Tree,
column metadata), so an app that uses those finds them missing.

To update, change the exact version in `Package.swift` and `Package.resolved`, and the versions
above.
