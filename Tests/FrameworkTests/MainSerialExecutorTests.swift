// ConcurrencyExtras' `uncheckedUseMainSerialExecutor`, which the package leaves out on WASI and
// TCA's TestStore reads and sets, so TCA builds on wasm. Elsewhere the name is ConcurrencyExtras'
// own, so the case is wasm's alone.
#if os(WASI)
import Testing
import WebFoundation

@Test func theMainSerialExecutorSwitchKeepsItsValue() {
    let original = uncheckedUseMainSerialExecutor
    defer { uncheckedUseMainSerialExecutor = original }
    uncheckedUseMainSerialExecutor = true
    #expect(uncheckedUseMainSerialExecutor)
    uncheckedUseMainSerialExecutor = false
    #expect(!uncheckedUseMainSerialExecutor)
}
#endif
