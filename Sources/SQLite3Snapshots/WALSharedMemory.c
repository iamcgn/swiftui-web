// SQLite's WAL mode on wasm: the shared-memory index every connection to a database reads.
//
// SQLite's unix VFS keeps a WAL database's index in a memory-mapped "-shm" file that every
// connection shares. WASI has no shared file mapping, so the amalgamation leaves the VFS without
// xShmMap there, and `PRAGMA journal_mode=WAL` fails unless the connection holds the database
// exclusively. GRDB's DatabasePool (BreadBuddy) asks for WAL and stops when it doesn't get it
// ("could not activate WAL Mode").
//
// A page is one process with one thread, so the index can live in ordinary memory that all
// connections to the same file share. At startup this wraps SQLite's lock-free unix VFS
// ("unix-none") and becomes the default: files open through it as before, and gain
// - xShmMap, xShmLock, xShmBarrier and xShmUnmap over one heap index per database path, with the
//   eight WAL locks counted per connection (a lock another connection holds is SQLITE_BUSY);
// - the database file's own locks (shared, reserved, pending, exclusive) counted the same way
//   between the page's connections. The default WASI VFS locks with a dot-file, which lets only
//   one connection hold any lock, so a WAL reader beside a writer saw "database is locked".
// The index lasts while a connection has it mapped. Only on wasm; elsewhere SQLite's own VFS has
// shared memory and file locks.
#if defined(__wasi__)
#include <sqlite3.h>
#include <stdlib.h>
#include <string.h>

typedef struct WALIndex WALIndex;
struct WALIndex {
    char *path;
    int openFiles;                         // connections' main files open at this path
    int mappings;                          // of them, those with the index mapped
    int regionSize;
    int regionCount;
    char **regions;
    int shared[SQLITE_SHM_NLOCK];          // connections holding each WAL lock shared
    void *exclusive[SQLITE_SHM_NLOCK];     // the connection holding it exclusively, if any
    int fileShared;                        // connections holding the file SHARED or higher
    void *fileReserved, *filePending, *fileExclusive;
    WALIndex *next;
};
static WALIndex *indexes;

typedef struct WALFile {
    sqlite3_file base;          // its methods: the real file's, with shared memory added
    sqlite3_file *real;         // the file the wrapped VFS opened, right after this struct
    WALIndex *node;             // a main database's shared state, by path
    int mapped;                 // whether it has the index mapped
    int level;                  // its lock on the database file (SQLITE_LOCK_*)
    unsigned sharedLocks, exclusiveLocks;
} WALFile;

static sqlite3_vfs *realVFS;

#define REAL(file) (((WALFile *)(file))->real)

static int walClose(sqlite3_file *file);
static int walRead(sqlite3_file *f, void *b, int n, sqlite3_int64 o) { return REAL(f)->pMethods->xRead(REAL(f), b, n, o); }
static int walWrite(sqlite3_file *f, const void *b, int n, sqlite3_int64 o) { return REAL(f)->pMethods->xWrite(REAL(f), b, n, o); }
static int walTruncate(sqlite3_file *f, sqlite3_int64 s) { return REAL(f)->pMethods->xTruncate(REAL(f), s); }
static int walSync(sqlite3_file *f, int flags) { return REAL(f)->pMethods->xSync(REAL(f), flags); }
static int walFileSize(sqlite3_file *f, sqlite3_int64 *s) { return REAL(f)->pMethods->xFileSize(REAL(f), s); }
static int walFileControl(sqlite3_file *f, int op, void *arg) { return REAL(f)->pMethods->xFileControl(REAL(f), op, arg); }
static int walSectorSize(sqlite3_file *f) { return REAL(f)->pMethods->xSectorSize(REAL(f)); }
static int walDeviceCharacteristics(sqlite3_file *f) { return REAL(f)->pMethods->xDeviceCharacteristics(REAL(f)); }
static int walFetch(sqlite3_file *f, sqlite3_int64 o, int n, void **p) {
    const sqlite3_io_methods *m = REAL(f)->pMethods;
    if (m->iVersion >= 3 && m->xFetch) return m->xFetch(REAL(f), o, n, p);
    *p = 0;
    return SQLITE_OK;
}
static int walUnfetch(sqlite3_file *f, sqlite3_int64 o, void *p) {
    const sqlite3_io_methods *m = REAL(f)->pMethods;
    if (m->iVersion >= 3 && m->xUnfetch) return m->xUnfetch(REAL(f), o, p);
    return SQLITE_OK;
}

// MARK: the database file's locks, between the page's connections

// SQLite's locking (os.h): SHARED to read; RESERVED by one connection that means to write;
// PENDING, taken on the way to EXCLUSIVE, lets no new SHARED in; EXCLUSIVE once no other
// connection holds SHARED.
static int walLock(sqlite3_file *f, int level) {
    WALFile *file = (WALFile *)f;
    WALIndex *node = file->node;
    if (!node) return REAL(f)->pMethods->xLock(REAL(f), level);
    if (file->level >= level) return SQLITE_OK;
    if (level == SQLITE_LOCK_SHARED) {
        if ((node->filePending && node->filePending != file) || (node->fileExclusive && node->fileExclusive != file)) return SQLITE_BUSY;
        node->fileShared++;
        file->level = SQLITE_LOCK_SHARED;
        return SQLITE_OK;
    }
    if (level == SQLITE_LOCK_RESERVED) {
        if (node->fileReserved && node->fileReserved != file) return SQLITE_BUSY;
        node->fileReserved = file;
        file->level = SQLITE_LOCK_RESERVED;
        return SQLITE_OK;
    }
    // EXCLUSIVE (through PENDING).
    if (node->fileReserved && node->fileReserved != file) return SQLITE_BUSY;
    if (node->filePending && node->filePending != file) return SQLITE_BUSY;
    node->filePending = file;
    if (node->fileShared > 1) { file->level = SQLITE_LOCK_PENDING; return SQLITE_BUSY; }
    node->fileExclusive = file;
    file->level = SQLITE_LOCK_EXCLUSIVE;
    return SQLITE_OK;
}

static int walUnlock(sqlite3_file *f, int level) {
    WALFile *file = (WALFile *)f;
    WALIndex *node = file->node;
    if (!node) return REAL(f)->pMethods->xUnlock(REAL(f), level);
    if (file->level <= level) return SQLITE_OK;
    if (file->level > SQLITE_LOCK_SHARED) {
        if (node->fileExclusive == file) node->fileExclusive = 0;
        if (node->filePending == file) node->filePending = 0;
        if (node->fileReserved == file) node->fileReserved = 0;
        file->level = SQLITE_LOCK_SHARED;
    }
    if (level == SQLITE_LOCK_NONE && file->level == SQLITE_LOCK_SHARED) {
        node->fileShared--;
        file->level = SQLITE_LOCK_NONE;
    }
    return SQLITE_OK;
}

static int walCheckReservedLock(sqlite3_file *f, int *reserved) {
    WALFile *file = (WALFile *)f;
    WALIndex *node = file->node;
    if (!node) return REAL(f)->pMethods->xCheckReservedLock(REAL(f), reserved);
    *reserved = (node->fileReserved || node->filePending || node->fileExclusive) ? 1 : 0;
    return SQLITE_OK;
}

// MARK: the WAL index

static WALIndex *nodeFor(const char *path) {
    for (WALIndex *i = indexes; i; i = i->next) if (strcmp(i->path, path) == 0) return i;
    WALIndex *i = calloc(1, sizeof(WALIndex));
    if (!i) return 0;
    i->path = strdup(path);
    if (!i->path) { free(i); return 0; }
    i->next = indexes;
    indexes = i;
    return i;
}

static void releaseNode(WALIndex *node) {
    if (node->openFiles > 0 || node->mappings > 0) return;
    for (WALIndex **link = &indexes; *link; link = &(*link)->next) {
        if (*link == node) { *link = node->next; break; }
    }
    for (int r = 0; r < node->regionCount; r++) free(node->regions[r]);
    free(node->regions);
    free(node->path);
    free(node);
}

static void releaseLocks(WALFile *file, unsigned mask) {
    WALIndex *node = file->node;
    for (int slot = 0; slot < SQLITE_SHM_NLOCK; slot++) {
        unsigned bit = 1u << slot;
        if (!(mask & bit)) continue;
        if (file->sharedLocks & bit) { node->shared[slot]--; file->sharedLocks &= ~bit; }
        if (file->exclusiveLocks & bit) { node->exclusive[slot] = 0; file->exclusiveLocks &= ~bit; }
    }
}

static int walShmMap(sqlite3_file *f, int region, int size, int extend, void volatile **out) {
    WALFile *file = (WALFile *)f;
    WALIndex *node = file->node;
    *out = 0;
    if (!node) return SQLITE_IOERR_SHMOPEN;
    if (!file->mapped) { file->mapped = 1; node->mappings++; }
    if (node->regionSize == 0) node->regionSize = size;
    if (node->regionSize != size) return SQLITE_IOERR_SHMSIZE;
    if (region >= node->regionCount) {
        if (!extend) return SQLITE_OK;
        char **regions = realloc(node->regions, sizeof(char *) * (size_t)(region + 1));
        if (!regions) return SQLITE_NOMEM;
        node->regions = regions;
        for (int r = node->regionCount; r <= region; r++) {
            regions[r] = calloc(1, (size_t)size);
            if (!regions[r]) { node->regionCount = r; return SQLITE_NOMEM; }
        }
        node->regionCount = region + 1;
    }
    *out = node->regions[region];
    return SQLITE_OK;
}

static int walShmLock(sqlite3_file *f, int offset, int count, int flags) {
    WALFile *file = (WALFile *)f;
    WALIndex *node = file->node;
    if (!node || !file->mapped) return SQLITE_IOERR_SHMLOCK;
    unsigned mask = ((1u << count) - 1u) << offset;
    if (flags & SQLITE_SHM_UNLOCK) {
        releaseLocks(file, mask);
        return SQLITE_OK;
    }
    if (flags & SQLITE_SHM_SHARED) {
        unsigned bit = 1u << offset;
        if (file->sharedLocks & bit) return SQLITE_OK;
        void *holder = node->exclusive[offset];
        if (holder && holder != file) return SQLITE_BUSY;
        node->shared[offset]++;
        file->sharedLocks |= bit;
        return SQLITE_OK;
    }
    // Exclusive: nobody else may hold any of the slots, shared or exclusively.
    for (int slot = offset; slot < offset + count; slot++) {
        unsigned bit = 1u << slot;
        void *holder = node->exclusive[slot];
        if (holder && holder != file) return SQLITE_BUSY;
        int others = node->shared[slot] - ((file->sharedLocks & bit) ? 1 : 0);
        if (others > 0) return SQLITE_BUSY;
    }
    for (int slot = offset; slot < offset + count; slot++) {
        node->exclusive[slot] = file;
        file->exclusiveLocks |= 1u << slot;
    }
    return SQLITE_OK;
}

static void walShmBarrier(sqlite3_file *f) { (void)f; }   // one thread: nothing to order

static int walShmUnmap(sqlite3_file *f, int deleteFlag) {
    (void)deleteFlag;
    WALFile *file = (WALFile *)f;
    WALIndex *node = file->node;
    if (!node || !file->mapped) return SQLITE_OK;
    releaseLocks(file, (1u << SQLITE_SHM_NLOCK) - 1u);
    file->mapped = 0;
    if (--node->mappings == 0) {
        // The last mapping gone: a later connection rebuilds the index from the WAL file, as
        // SQLite does when it finds a fresh "-shm" file.
        for (int r = 0; r < node->regionCount; r++) free(node->regions[r]);
        free(node->regions);
        node->regions = 0;
        node->regionCount = 0;
        node->regionSize = 0;
    }
    return SQLITE_OK;
}

static const sqlite3_io_methods walMethods = {
    3,
    walClose, walRead, walWrite, walTruncate, walSync, walFileSize,
    walLock, walUnlock, walCheckReservedLock, walFileControl, walSectorSize, walDeviceCharacteristics,
    walShmMap, walShmLock, walShmBarrier, walShmUnmap,
    walFetch, walUnfetch,
};

static int walClose(sqlite3_file *f) {
    WALFile *file = (WALFile *)f;
    walShmUnmap(f, 0);
    WALIndex *node = file->node;
    if (node) {
        walUnlock(f, SQLITE_LOCK_NONE);
        file->node = 0;
        node->openFiles--;
        releaseNode(node);
    }
    return file->real->pMethods ? file->real->pMethods->xClose(file->real) : SQLITE_OK;
}

static int walOpen(sqlite3_vfs *vfs, const char *name, sqlite3_file *f, int flags, int *outFlags) {
    (void)vfs;
    WALFile *file = (WALFile *)f;
    memset(file, 0, sizeof(WALFile));
    file->real = (sqlite3_file *)&file[1];
    int rc = realVFS->xOpen(realVFS, name, file->real, flags, outFlags);
    if (!file->real->pMethods) { file->base.pMethods = 0; return rc; }
    file->base.pMethods = &walMethods;
    if (rc == SQLITE_OK && name && (flags & SQLITE_OPEN_MAIN_DB)) {
        file->node = nodeFor(name);
        if (!file->node) { file->real->pMethods->xClose(file->real); file->base.pMethods = 0; return SQLITE_NOMEM; }
        file->node->openFiles++;
    }
    return rc;
}

static int walDelete(sqlite3_vfs *v, const char *n, int s) { (void)v; return realVFS->xDelete(realVFS, n, s); }
static int walAccess(sqlite3_vfs *v, const char *n, int fl, int *r) { (void)v; return realVFS->xAccess(realVFS, n, fl, r); }
static int walFullPathname(sqlite3_vfs *v, const char *n, int size, char *out) { (void)v; return realVFS->xFullPathname(realVFS, n, size, out); }
static int walRandomness(sqlite3_vfs *v, int n, char *out) { (void)v; return realVFS->xRandomness(realVFS, n, out); }
static int walSleep(sqlite3_vfs *v, int us) { (void)v; return realVFS->xSleep(realVFS, us); }
static int walCurrentTime(sqlite3_vfs *v, double *t) { (void)v; return realVFS->xCurrentTime(realVFS, t); }
static int walGetLastError(sqlite3_vfs *v, int n, char *out) { (void)v; return realVFS->xGetLastError ? realVFS->xGetLastError(realVFS, n, out) : 0; }
static int walCurrentTimeInt64(sqlite3_vfs *v, sqlite3_int64 *t) { (void)v; return realVFS->xCurrentTimeInt64(realVFS, t); }

static sqlite3_vfs walVFS;

__attribute__((constructor)) static void swiftuiweb_install_wal_shared_memory(void) {
    if (sqlite3_initialize() != SQLITE_OK) return;
    if (realVFS) return;
    // Its locks are ours, so the lock-free unix VFS underneath (the default one if it is missing).
    sqlite3_vfs *real = sqlite3_vfs_find("unix-none");
    if (!real) real = sqlite3_vfs_find(0);
    if (!real) return;
    realVFS = real;
    walVFS.iVersion = real->iVersion < 2 ? real->iVersion : 2;
    walVFS.szOsFile = (int)sizeof(WALFile) + real->szOsFile;
    walVFS.mxPathname = real->mxPathname;
    walVFS.zName = "swiftuiweb-wal";
    walVFS.xOpen = walOpen;
    walVFS.xDelete = walDelete;
    walVFS.xAccess = walAccess;
    walVFS.xFullPathname = walFullPathname;
    walVFS.xRandomness = walRandomness;
    walVFS.xSleep = walSleep;
    walVFS.xCurrentTime = walCurrentTime;
    walVFS.xGetLastError = walGetLastError;
    if (walVFS.iVersion >= 2 && real->xCurrentTimeInt64) walVFS.xCurrentTimeInt64 = walCurrentTimeInt64;
    else if (walVFS.iVersion >= 2) walVFS.iVersion = 1;
    sqlite3_vfs_register(&walVFS, 1);
}
#endif
