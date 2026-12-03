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

@Test func tasksRunInTheOrderTheyStartWithTheSwitchOn() async {
    let original = uncheckedUseMainSerialExecutor
    defer { uncheckedUseMainSerialExecutor = original }
    uncheckedUseMainSerialExecutor = true
    // What the switch promises TCA's tests: work started in order finishes in that order.
    let order = Order()
    let first = Task { await order.append(1) }
    let second = Task { await order.append(2) }
    let third = Task { await order.append(3) }
    _ = await (first.value, second.value, third.value)
    #expect(await order.values == [1, 2, 3])
}

private actor Order {
    var values: [Int] = []
    func append(_ value: Int) { values.append(value) }
}
#endif
