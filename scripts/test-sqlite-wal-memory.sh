#!/usr/bin/env bash
# Checks Sources/SQLite3Snapshots/WALSharedMemory.c natively (Tests/SQLiteWALMemory): SQLite's
# amalgamation from the Swift project's SQLite package, built as on wasm (SQLITE_WASI: no shared
# memory, dot-file locks), with the wrapper compiled in as on wasm (__wasi__ set for it alone).
# Usage: scripts/test-sqlite-wal-memory.sh <swift-toolchain-sqlite checkout>
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SQLITE="${1:?path to a swift-toolchain-sqlite checkout}/Sources/CSQLite"
CC="${CC:-$(command -v clang || command -v gcc)}"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
"$CC" -O1 -w -DSQLITE_WASI=1 -DSQLITE_THREADSAFE=0 -include sys/mman.h -c "$SQLITE/sqlite3.c" -o "$WORK/sqlite3.o"
"$CC" -O1 -Wall -Wextra -Werror -D__wasi__ -I"$SQLITE/include" -c "$ROOT/Sources/SQLite3Snapshots/WALSharedMemory.c" -o "$WORK/wal.o"
"$CC" -O1 -I"$SQLITE/include" -DDIR="\"$WORK\"" "$ROOT/Tests/SQLiteWALMemory/wal_memory_test.c" "$WORK/wal.o" "$WORK/sqlite3.o" -o "$WORK/test" -lm
"$WORK/test"
