// The Foundation calls EhPanda's pinned packages make that wasm lacked: SwiftyBeaver names the
// queue a message was logged on with `__dispatch_queue_get_label` and reads the C string with
// `String(cString:encoding:)` (issue 564). The answers are Apple's, and the cases run against
// Foundation and Apple's Dispatch on macOS too, so the wasm forms (WebFoundation) answer as
// Apple's do. (Linux's Dispatch names the C function differently, so the label cases skip it.)
import Testing
import WebFoundation

@Test func aCStringReadsInAnEncoding() {
    let text = "粗麵包 rye"
    #expect(text.withCString { String(cString: $0, encoding: .utf8) } == text)
    #expect("rye".withCString { String(cString: $0, encoding: .ascii) } == "rye")
    // Bytes that are not UTF-8 spell nothing in it.
    let invalid: [CChar] = [CChar(bitPattern: 0xC3), 0x28, 0]
    #expect(invalid.withUnsafeBufferPointer { String(cString: $0.baseAddress!, encoding: .utf8) } == nil)
}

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
