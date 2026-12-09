// combine-schedulers' Timer publisher is compiled wherever `import Combine` works, but the
// `Lock` it names is declared only in a `#if canImport(Darwin)` file (as a pointer to an unfair
// lock, with `init()`, `lock()`, `unlock()`, `tryLock()` and `cleanupLock()`). Apple's Combine
// exists only on Darwin, so that holds there; here Combine exists without Darwin, so the name
// is declared beside it (EhPanda's CombineSchedulers, 2026-12-03). A module's own `Lock` still
// wins over this one.

#if !canImport(Darwin)
#if canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#endif

/// A lock with the shape combine-schedulers' timer expects of its Darwin `Lock`. Where threads
/// run (Linux) it is a POSIX mutex: a second thread's `lock()` waits until the first unlocks,
/// and `tryLock` fails while another holds it. On wasm one thread runs, so locking marks the
/// lock held and unlocking clears it.
public final class Lock: @unchecked Sendable {
    #if canImport(Glibc) || canImport(Musl)
    private let mutex: UnsafeMutablePointer<pthread_mutex_t>

    public init() {
        mutex = .allocate(capacity: 1)
        mutex.initialize(to: pthread_mutex_t())
        pthread_mutex_init(mutex, nil)
    }

    deinit {
        pthread_mutex_destroy(mutex)
        mutex.deinitialize(count: 1)
        mutex.deallocate()
    }

    public func lock() { pthread_mutex_lock(mutex) }
    public func unlock() { pthread_mutex_unlock(mutex) }

    /// Takes the lock unless another holds it.
    public func tryLock() -> Bool { pthread_mutex_trylock(mutex) == 0 }

    /// Where the Darwin form deallocates its pointer; the mutex is freed with the lock instead,
    /// so a timer that cleans up and then drops the lock frees it once.
    public func cleanupLock() {}
    #else
    private var held = false

    public init() {}

    public func lock() { held = true }
    public func unlock() { held = false }

    /// Takes the lock unless it is held.
    public func tryLock() -> Bool {
        guard !held else { return false }
        held = true
        return true
    }

    /// Releases what the lock holds (the Darwin form deallocates its pointer; nothing here).
    public func cleanupLock() { held = false }
    #endif
}
#endif
