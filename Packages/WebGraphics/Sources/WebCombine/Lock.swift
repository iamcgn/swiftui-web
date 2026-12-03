// combine-schedulers' Timer publisher is compiled wherever `import Combine` works, but the
// `Lock` it names is declared only in a `#if canImport(Darwin)` file (as a pointer to an unfair
// lock, with `init()`, `lock()`, `unlock()`, `tryLock()` and `cleanupLock()`). Apple's Combine
// exists only on Darwin, so that holds there; here Combine exists without Darwin, so the name
// is declared beside it (EhPanda's CombineSchedulers, 2026-12-03). A module's own `Lock` still
// wins over this one.

#if !canImport(Darwin)
/// A lock with the shape combine-schedulers' timer expects of its Darwin `Lock`. One thread
/// runs here, so locking marks the lock held and unlocking clears it; `tryLock` fails while it
/// is held.
public final class Lock: @unchecked Sendable {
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
}
#endif
