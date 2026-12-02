// The Foundation calls EhPanda's pinned packages make that wasm lacked: SwiftyBeaver names the
// queue a message was logged on with `__dispatch_queue_get_label`. The answers are Apple's, and
// the cases run against Apple's Dispatch on macOS too, so the wasm form (WebFoundation) answers
// as Apple's does. (Linux's Dispatch names the C function differently, so the cases skip it.)
import Testing
import WebFoundation

#if canImport(Darwin) || os(WASI)
@Test func aQueuesLabelReadsAsACString() {
    let queue = DispatchQueue(label: "com.example.ehpanda.log")
    #expect(String(cString: __dispatch_queue_get_label(queue)) == "com.example.ehpanda.log")
    // The same queue answers the same text however often it is asked.
    #expect(String(cString: __dispatch_queue_get_label(queue)) == queue.label)
}

@Test func theCurrentQueuesLabelIsTheRunningQueues() {
    let queue = DispatchQueue(label: "com.example.ehpanda.current")
    let label = queue.sync { String(cString: __dispatch_queue_get_label(nil)) }
    #expect(label == "com.example.ehpanda.current")
}
#endif
