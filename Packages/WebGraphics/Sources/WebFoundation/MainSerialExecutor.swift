#if os(WASI)
// ConcurrencyExtras' `uncheckedUseMainSerialExecutor` (swift-concurrency-extras), which TCA's
// TestStore reads and sets as it starts and finishes (`useMainSerialExecutor`). The package leaves
// it out on WASI, where it can't look up the runtime's enqueue hook with `dlsym`, so TCA stopped
// building on wasm and every module of an app behind it (CriticalMaps, OnlineStoreTCA) with it.
//
// Here it only records its value, for whoever reads it back. On wasm one thread runs one job at a
// time, so the work is already serial, but the executor does not keep the jobs in the order they
// were enqueued, as the main serial executor would: TCA's own tests can see a different order.
// What an app runs never reads the switch (TestStore is for tests), so its screens build and run.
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
