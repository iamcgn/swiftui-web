// Sources/SQLite3Snapshots/WALSharedMemory.c, checked natively: SQLite's amalgamation built as
// on wasm (SQLITE_WASI, so no shared memory and dot-file locks) with the wrapper compiled in, then
// two connections to one file in WAL mode and with a rollback journal.
// scripts/test-sqlite-wal-memory.sh builds and runs it.
#include <sqlite3.h>
#include <stdio.h>
#include <string.h>
#include <stdlib.h>
#ifndef DIR
#define DIR "/tmp"
#endif
static int fails = 0;
#define CHECK(c, msg) do { if (c) printf("ok   %s\n", msg); else { printf("FAIL %s\n", msg); fails++; } } while (0)
static char out[256];
static int cb(void *p, int n, char **v, char **c) { (void)p; (void)c; snprintf(out, sizeof out, "%s", n && v[0] ? v[0] : ""); return 0; }
static int q(sqlite3 *db, const char *sql) { out[0] = 0; char *err = 0; int rc = sqlite3_exec(db, sql, cb, 0, &err); if (err) { printf("  (%s: %s)\n", sql, err); sqlite3_free(err); } return rc; }
static void walBetweenConnections(void) {
  sqlite3 *w, *r;
  CHECK(sqlite3_open(DIR "/walt.db", &w) == SQLITE_OK, "writer opens");
  q(w, "PRAGMA journal_mode=WAL"); CHECK(strcmp(out, "wal") == 0, "WAL mode on (not exclusive)");
  q(w, "CREATE TABLE t(x)"); q(w, "INSERT INTO t VALUES (1),(2)");
  CHECK(sqlite3_open(DIR "/walt.db", &r) == SQLITE_OK, "reader opens");
  q(r, "PRAGMA journal_mode"); CHECK(strcmp(out, "wal") == 0, "reader sees WAL");
  q(r, "SELECT count(*) FROM t"); CHECK(strcmp(out, "2") == 0, "reader reads the writer's rows from the WAL");
  q(r, "BEGIN"); q(r, "SELECT count(*) FROM t");
  q(w, "INSERT INTO t VALUES (3)");
  q(r, "SELECT count(*) FROM t"); CHECK(strcmp(out, "2") == 0, "an open read keeps its snapshot");
  q(r, "COMMIT"); q(r, "SELECT count(*) FROM t"); CHECK(strcmp(out, "3") == 0, "a new read sees the new row");
  q(r, "BEGIN IMMEDIATE"); int rc = q(w, "INSERT INTO t VALUES (4)"); CHECK(rc == SQLITE_BUSY, "two writers: the second is busy"); q(r, "ROLLBACK");
  rc = q(w, "PRAGMA wal_checkpoint(TRUNCATE)"); CHECK(rc == SQLITE_OK, "checkpoint runs");
  q(r, "SELECT count(*) FROM t"); CHECK(strcmp(out, "3") == 0, "rows are there after the checkpoint");
  sqlite3_close(r); sqlite3_close(w);
  sqlite3 *again; sqlite3_open(DIR "/walt.db", &again); q(again, "SELECT count(*) FROM t"); CHECK(strcmp(out, "3") == 0, "reopened after all closed");
  sqlite3_close(again);
}
static void rollbackJournalAndLargeIndex(void) {
  sqlite3 *a, *b; sqlite3_open(DIR "/r.db", &a); sqlite3_open(DIR "/r.db", &b);
  q(a, "CREATE TABLE t(x)"); q(a, "INSERT INTO t VALUES (1)");
  q(b, "BEGIN"); q(b, "SELECT count(*) FROM t"); CHECK(strcmp(out,"1")==0, "rollback journal: reader reads");
  CHECK(q(a, "INSERT INTO t VALUES (2)") == SQLITE_BUSY, "rollback journal: a write waits for the open read");
  q(b, "COMMIT");
  CHECK(q(a, "INSERT INTO t VALUES (2)") == SQLITE_OK, "rollback journal: then it commits");
  q(b, "SELECT count(*) FROM t"); CHECK(strcmp(out,"2")==0, "and the other connection sees it");
  sqlite3_close(a); sqlite3_close(b);
  sqlite3 *w, *r; sqlite3_open(DIR "/big.db", &w); sqlite3_open(DIR "/big.db", &r);
  q(w, "PRAGMA journal_mode=WAL"); q(w, "PRAGMA wal_autocheckpoint=0"); q(w, "CREATE TABLE t(x)");
  for (int i = 0; i < 6000; i++) q(w, "INSERT INTO t VALUES (randomblob(100))");
  q(r, "SELECT count(*) FROM t"); CHECK(strcmp(out,"6000")==0, "6000 WAL frames (index past one region) read by another connection");
  q(w, "PRAGMA wal_checkpoint(TRUNCATE)"); q(r, "SELECT count(*) FROM t"); CHECK(strcmp(out,"6000")==0, "after the checkpoint");
  sqlite3_close(r); sqlite3_close(w);
}

int main(void) {
  walBetweenConnections();
  rollbackJournalAndLargeIndex();
  printf("%d failed\n", fails);
  return fails != 0;
}
