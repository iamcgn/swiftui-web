// Apple's `SQLite3` module for the web: SQLite's own C API, so an app's `import SQLite3` (and the
// packages that wrap it, as GRDB and SQLite.swift do) reaches the same calls as on iOS. The C
// library comes from the Swift project's SQLite package, pinned in Package.swift (README.md).
@_exported import SwiftToolchainCSQLite
