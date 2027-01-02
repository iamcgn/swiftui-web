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
shared-memory WAL, which this module adds: see WAL mode on wasm below). It does not turn on the extras Apple's build has (full-text search, R*Tree,
column metadata), so an app that uses those finds them missing.

To update, change the exact version in `Package.swift` and `Package.resolved`, and the versions
above.

## WAL mode on wasm

WASI has no shared file mapping, so SQLite's own wasm build has no shared memory for a WAL database's index, and its default VFS locks with a dot-file, which lets one connection hold a lock at a time. `Sources/SQLite3Snapshots/WALSharedMemory.c` wraps SQLite's lock-free unix VFS at startup and becomes the default: the index lives in memory shared by every connection to the same file on the page, and the file's shared, reserved, pending and exclusive locks are counted between those connections. So `PRAGMA journal_mode=WAL` works with several connections, as GRDB's `DatabasePool` needs (BreadBuddy). `scripts/test-sqlite-wal-memory.sh` checks it natively in CI, with the amalgamation built as on wasm.
