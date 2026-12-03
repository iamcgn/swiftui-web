#if os(WASI)
// ConcurrencyExtras' `uncheckedUseMainSerialExecutor` (swift-concurrency-extras), which TCA's
// TestStore reads and sets as it starts and finishes (`useMainSerialExecutor`). The package leaves
// it out on WASI, where it can't look up the runtime's enqueue hook with `dlsym`, so TCA stopped
// building on wasm and every module of an app behind it (CriticalMaps, OnlineStoreTCA) with it.
//
// On wasm there is one thread and the global executor runs one job at a time, the main actor's
// among them, in the order they are enqueued: the work is already serial and deterministic, which
// is all the switch asks for. So here it only records its value, for whoever reads it back.
//
// Disfavoured, so a ConcurrencyExtras that comes to declare it on WASI too is the one a file
// importing both reaches, not an ambiguity.

nonisolated(unsafe) private var mainSerialExecutorRequested = false

@_disfavoredOverload
public var uncheckedUseMainSerialExecutor: Bool {
    get { mainSerialExecutorRequested }
    set { mainSerialExecutorRequested = newValue }
}
#endif
