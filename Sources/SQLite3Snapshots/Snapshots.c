// SQLite's WAL snapshot calls (sqlite3_snapshot_get, _open, _free, _cmp, _recover).
//
// STUB ONLY. Apple's SQLite is built with SQLITE_ENABLE_SNAPSHOT, so GRDB (BreadBuddy) calls
// these whenever it is not built against a custom SQLite. The Swift project's SQLite package,
// which our SQLite3 module links, is built without them, so a build that calls them could not
// link. Each stub logs once and fails as SQLite does when no snapshot can be taken: get and open
// return SQLITE_ERROR, as for a database not in WAL mode, so GRDB falls back to a plain read.
// Weak, so a SQLite built with snapshots takes their place.
#include "SQLite3Snapshots.h"
#include <stdio.h>
#include <sqlite3.h>

static void swiftuiweb_snapshot_stub_note(const char *call) {
    static int noted = 0;
    if (noted) return;
    noted = 1;
    fprintf(stderr, "SwiftUIWeb stub: %s: this SQLite has no WAL snapshots; the call fails with SQLITE_ERROR\n", call);
}

__attribute__((weak)) int sqlite3_snapshot_get(sqlite3 *db, const char *schema, sqlite3_snapshot **snapshot) {
    (void)db; (void)schema;
    if (snapshot) *snapshot = 0;
    swiftuiweb_snapshot_stub_note("sqlite3_snapshot_get");
    return SQLITE_ERROR;
}

__attribute__((weak)) int sqlite3_snapshot_open(sqlite3 *db, const char *schema, sqlite3_snapshot *snapshot) {
    (void)db; (void)schema; (void)snapshot;
    swiftuiweb_snapshot_stub_note("sqlite3_snapshot_open");
    return SQLITE_ERROR;
}

__attribute__((weak)) void sqlite3_snapshot_free(sqlite3_snapshot *snapshot) { (void)snapshot; }

__attribute__((weak)) int sqlite3_snapshot_cmp(sqlite3_snapshot *first, sqlite3_snapshot *second) {
    (void)first; (void)second;
    swiftuiweb_snapshot_stub_note("sqlite3_snapshot_cmp");
    return 0;
}

__attribute__((weak)) int sqlite3_snapshot_recover(sqlite3 *db, const char *schema) {
    (void)db; (void)schema;
    swiftuiweb_snapshot_stub_note("sqlite3_snapshot_recover");
    return SQLITE_ERROR;
}
