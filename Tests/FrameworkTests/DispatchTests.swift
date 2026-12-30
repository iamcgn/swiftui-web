// Dispatch as packages use it (TelemetryDeck's barrier queue, Alamofire's preconditions,
// Kingfisher's specifics, timer sources): the wasm stand-in
// (Packages/WebGraphics/Sources/WebFoundation/Dispatch.swift) gives the answers Dispatch does
// on macOS and Linux, where these run against the real one.
import Testing
import WebFoundation

private final class Box: @unchecked Sendable {
    private let lock = NSLock()
    private var items: [Int] = []
    func append(_ value: Int) { lock.withLock { items.append(value) } }
    var values: [Int] { lock.withLock { items } }
}

/// Apple's compiler runs a closure given to `DispatchQueue.main.async` or `asyncAfter` on the main
/// actor, so it may read and change main-actor state (OscarWeather's map coordinator ends a map
/// gesture this way, and Mlem passes `flags:` to `asyncAfter`). Compiling this is the check: on
/// wasm the queue is WebFoundation's, which the compiler's rule doesn't know. Nothing calls
/// `scheduleEnd`, because Linux's test runner doesn't drain the main queue.
@MainActor private final class MainQueueCoordinator {
    var isInteracting = true
    func endInteraction() { isInteracting = false }
    func scheduleEnd() {
        DispatchQueue.main.async { if self.isInteracting { self.endInteraction() } }
        DispatchQueue.main.async(qos: .userInitiated, flags: []) { self.isInteracting = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { self.isInteracting = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(300), qos: .userInitiated, flags: []) { self.endInteraction() }
        DispatchQueue.main.asyncAfter(wallDeadline: .now() + 0.3, qos: .default, flags: []) {}
    }
}

#if os(WASI)
/// A debounced work item made in a main-actor method keeps that isolation, as with Dispatch's own
/// (whose block isn't `@Sendable`): compiling this is the check. OscarWeather's map coordinator
/// ends a gesture this way.
@MainActor private final class WorkItemCoordinator {
    var isInteracting = true
    var ended = 0
    func endInteraction() { ended += 1 }
    func debouncedEnd() -> DispatchWorkItem {
        DispatchWorkItem { [weak self] in
            guard let self else { return }
            if self.isInteracting {
                self.isInteracting = false
                self.endInteraction()
            }
        }
    }
}
#endif

@Suite struct DispatchTests {
    @Test @MainActor func mainQueueWorkMayUseMainActorState() {
        #expect(MainQueueCoordinator().isInteracting)
    }

    #if os(WASI)
    @Test @MainActor func aWorkItemMadeOnTheMainActorChangesItsState() {
        let coordinator = WorkItemCoordinator()
        let item = coordinator.debouncedEnd()
        item.perform()
        item.perform()
        #expect(!coordinator.isInteracting)
        #expect(coordinator.ended == 1)
        let kept = WorkItemCoordinator()
        let cancelled = kept.debouncedEnd()
        cancelled.cancel()
        cancelled.perform()
        #expect(cancelled.isCancelled)
        #expect(kept.isInteracting && kept.ended == 0)
    }
    #endif

    @Test func semaphoresAndGroupsAnswerTimedWaits() {
        let semaphore = DispatchSemaphore(value: 1)
        #expect(semaphore.wait(timeout: .now()) == .success)
        #expect(semaphore.wait(timeout: .now()) == .timedOut)
        semaphore.signal()
        #expect(semaphore.wait(timeout: .now()) == .success)
        semaphore.signal()

        let group = DispatchGroup()
        #expect(group.wait(timeout: .now()) == .success)
        group.enter()
        group.leave()
        #expect(group.wait(timeout: .now() + .milliseconds(10)) == .success)
    }

    @Test func queuesKeepSpecificsAndRunBarriers() {
        let queue = DispatchQueue(label: "specifics", qos: .utility, attributes: .concurrent)
        let key = DispatchSpecificKey<Int>()
        queue.setSpecific(key: key, value: 7)
        #expect(queue.getSpecific(key: key) == 7)
        #expect(queue.sync { DispatchQueue.getSpecific(key: key) } == 7)
        #expect(queue.sync(flags: .barrier) { 5 } == 5)
        queue.sync { dispatchPrecondition(condition: .onQueue(queue)) }
        dispatchPrecondition(condition: .notOnQueue(queue))
        queue.setSpecific(key: key, value: nil)
        #expect(queue.getSpecific(key: key) == nil)
        #expect(queue.label == "specifics" && queue.qos == .utility)
    }

    @Test func concurrentPerformRunsEveryIteration() {
        let box = Box()
        DispatchQueue.concurrentPerform(iterations: 10) { box.append($0) }
        #expect(box.values.sorted() == Array(0..<10))
    }

    @Test func uptimeOrdersTimes() {
        #expect(DispatchTime(uptimeNanoseconds: 5_000_000_000) < DispatchTime(uptimeNanoseconds: 6_000_000_000))
        let now = DispatchTime.now()
        #expect((now + .seconds(1)).uptimeNanoseconds > now.uptimeNanoseconds && (now + .seconds(1)) > now && (now - .milliseconds(1)) < now)
    }

    /// Intervals are an enum whose cases code matches (RevenueCat converts them this way), equal
    /// when they span the same time; the span between two times is one.
    @Test func intervalsMatchAsCasesAndMeasureSpans() {
        // `if case` rather than a switch: Apple's enum is resilient and wants `@unknown default`,
        // which the others warn is never reached.
        func seconds(_ interval: DispatchTimeInterval) -> Double {
            if case .seconds(let s) = interval { return Double(s) }
            if case .milliseconds(let ms) = interval { return Double(ms) / 1_000 }
            if case .microseconds(let us) = interval { return Double(us) / 1_000_000 }
            if case .nanoseconds(let ns) = interval { return Double(ns) / 1_000_000_000 }
            if case .never = interval { return .infinity }
            return .nan
        }
        #expect(seconds(.milliseconds(1500)) == 1.5 && seconds(.never) == .infinity)
        #expect(DispatchTimeInterval.seconds(1) == .milliseconds(1000) && DispatchTimeInterval.seconds(1) != .seconds(2))
        if case .microseconds(let us) = DispatchTimeInterval.microseconds(7) { #expect(us == 7) } else { Issue.record("not microseconds") }
        // `distance(to:)` and `advanced(by:)` come from Apple's Dispatch overlay (and ours on
        // wasm); Linux's corelibs Dispatch has neither.
        #if os(WASI) || canImport(Darwin)
        let start = DispatchTime(uptimeNanoseconds: 5_000_000_000)
        let end = DispatchTime(uptimeNanoseconds: 7_000_000_000)
        #expect(abs(seconds(start.distance(to: end)) - 2) < 0.001)
        #expect(abs(seconds(end.distance(to: start)) + 2) < 0.001)
        #expect(start.advanced(by: .seconds(2)) == end)
        // A span whose nanoseconds are past a 32-bit `Int` (wasm's) keeps its length.
        let later = DispatchTime(uptimeNanoseconds: 3_605_000_000_000)
        #expect(abs(seconds(start.distance(to: later)) - 3600) < 0.001)
        #expect(abs(seconds(later.distance(to: start)) + 3600) < 0.001)
        #endif
    }

    /// Lets queued work run: the wasm test runner has no event loop to sleep on (Node's WASI
    /// can't wait), so there it yields to the main actor's queued jobs instead. For the same
    /// reason no test here takes a time limit: its watchdog sleeps. The loops are bounded.
    private func pause() async {
        #if os(WASI)
        await Task.yield()
        #else
        try? await Task.sleep(nanoseconds: 5_000_000)
        #endif
    }

    @Test func groupsAndWorkItemsNotify() async {
        let box = Box()
        let group = DispatchGroup()
        // Their own queues, not `.main`: Linux's test runner doesn't drain the main queue.
        let queue = DispatchQueue(label: "work")
        let done = DispatchQueue(label: "done")
        queue.async(group: group, flags: .barrier) { box.append(1) }
        group.notify(queue: done) { box.append(2) }
        let item = DispatchWorkItem(flags: .barrier) { box.append(3) }
        item.notify(queue: done) { box.append(4) }
        queue.async(execute: item)
        for _ in 0..<400 where box.values.count < 4 { await pause() }
        #expect(box.values.sorted() == [1, 2, 3, 4])
    }

    /// A no-copy value keeps the caller's buffer until its last copy goes, then submits the
    /// custom cleanup to the given queue, as Dispatch does.
    /// #1066: a trailing closure reads the bytes through the unlabeled form, as NIOIMAPCore calls it.
    @Test func dispatchDataEnumeratesWithATrailingClosure() {
        let bytes: [UInt8] = [2, 3, 5]
        let data = bytes.withUnsafeBytes { DispatchData(bytes: $0) }
        var sum = 0
        data.enumerateBytes { buffer, _, _ in
            for byte in buffer { sum += Int(byte) }
        }
        #expect(data.count == 3 && sum == 10)
    }

    @Test func noCopyDispatchDataReleasesOnItsQueueAfterTheLastCopy() async {
        let released = Box()
        let queue = DispatchQueue(label: "cleanup")
        let key = DispatchSpecificKey<Int>()
        queue.setSpecific(key: key, value: 1)
        // Apple's cleanup block is sendable; the buffer is only freed there.
        nonisolated(unsafe) let buffer = UnsafeMutableRawBufferPointer.allocate(byteCount: 4, alignment: 1)
        buffer.copyBytes(from: [1, 2, 3, 4] as [UInt8])
        do {
            let data = DispatchData(bytesNoCopy: UnsafeRawBufferPointer(buffer), deallocator: .custom(queue) {
                released.append(DispatchQueue.getSpecific(key: key) ?? 0)
                buffer.deallocate()
            })
            #expect(data.count == 4 && Array(data) == [1, 2, 3, 4])
            for _ in 0..<5 { await pause() }
            withExtendedLifetime(data) { #expect(released.values.isEmpty) }
        }
        for _ in 0..<400 where released.values.isEmpty { await pause() }
        #expect(released.values == [1])
    }

    /// A slice or an append of a no-copy value holds the caller's buffer as well, as Dispatch's
    /// subranges and concatenations hold the region they came from: the cleanup waits for the
    /// derived value, not only the original.
    @Test(arguments: ["slice", "append"]) func noCopyDispatchDataIsHeldByWhatIsMadeFromIt(_ kind: String) async {
        let released = Box()
        nonisolated(unsafe) let buffer = UnsafeMutableRawBufferPointer.allocate(byteCount: 4, alignment: 1)
        buffer.copyBytes(from: [1, 2, 3, 4] as [UInt8])
        var derived: DispatchData?
        do {
            let source = DispatchData(bytesNoCopy: UnsafeRawBufferPointer(buffer), deallocator: .custom(DispatchQueue(label: "cleanup")) {
                released.append(1)
                buffer.deallocate()
            })
            if kind == "slice" {
                derived = source.subdata(in: 1..<3)
            } else {
                var destination = ([9, 9] as [UInt8]).withUnsafeBytes { DispatchData(bytes: $0) }
                destination.append(source)
                derived = destination
            }
        }
        for _ in 0..<5 { await pause() }
        #expect(released.values.isEmpty)
        let expected: [UInt8] = kind == "slice" ? [2, 3] : [9, 9, 1, 2, 3, 4]
        #expect(derived.map { Array($0) } == expected)
        derived = nil
        for _ in 0..<400 where released.values.isEmpty { await pause() }
        #expect(released.values == [1])
    }

    @Test func sliceOfConcatenationLetsGoOfBuffersOutsideIt() async {
        let released = Box()
        nonisolated(unsafe) let first = UnsafeMutableRawBufferPointer.allocate(byteCount: 3, alignment: 1)
        nonisolated(unsafe) let second = UnsafeMutableRawBufferPointer.allocate(byteCount: 3, alignment: 1)
        first.copyBytes(from: [1, 2, 3] as [UInt8])
        second.copyBytes(from: [4, 5, 6] as [UInt8])
        var slice: DispatchData?
        do {
            var joined = DispatchData(bytesNoCopy: UnsafeRawBufferPointer(first), deallocator: .custom(DispatchQueue(label: "first")) {
                released.append(1)
                first.deallocate()
            })
            joined.append(DispatchData(bytesNoCopy: UnsafeRawBufferPointer(second), deallocator: .custom(DispatchQueue(label: "second")) {
                released.append(2)
                second.deallocate()
            }))
            slice = joined.subdata(in: 1..<3)
        }
        for _ in 0..<400 where released.values.isEmpty { await pause() }
        #expect(released.values == [2])
        #expect(slice.map { Array($0) } == [2, 3] as [UInt8])
        slice = nil
        for _ in 0..<400 where released.values.count < 2 { await pause() }
        #expect(released.values == [2, 1])
    }

    #if !os(WASI)
    // A timer waits out real time, which the wasm test runner can't (see `pause()`).
    @Test func timersFireUntilCancelled() async {
        let ticks = Box()
        let timer = DispatchSource.makeTimerSource(queue: DispatchQueue(label: "timer"))
        timer.schedule(deadline: .now() + .milliseconds(5), repeating: .milliseconds(10))
        timer.setEventHandler { ticks.append(0) }
        timer.setCancelHandler { ticks.append(-1) }
        timer.resume()
        for _ in 0..<400 where ticks.values.count < 2 { await pause() }
        timer.cancel()
        #expect(timer.isCancelled)
        for _ in 0..<400 where !ticks.values.contains(-1) { await pause() }
        let fired = ticks.values.filter { $0 == 0 }.count
        #expect(fired >= 2 && ticks.values.contains(-1))
        try? await Task.sleep(nanoseconds: 40_000_000)
        #expect(ticks.values.filter { $0 == 0 }.count <= fired + 1)
    }
    #endif

    // Thunderbird's SRV resolver: a read source on a descriptor, whose handlers capture the
    // resolver that keeps it. Whether the source fires depends on the descriptor; its cancel
    // handler runs once it is cancelled. (That a handler may capture a resolver that is not
    // Sendable, as Apple's may, the sweep's build of Thunderbird checks.)
    @Test func descriptorSourcesTakeHandlersThatCaptureTheirOwner() async {
        final class Resolver: @unchecked Sendable {
            let events = Box()
            var source: (any DispatchSourceRead)?
        }
        let resolver = Resolver()
        let source = DispatchSource.makeReadSource(fileDescriptor: 0, queue: DispatchQueue(label: "read"))
        resolver.source = source
        source.setEventHandler { resolver.events.append(0); resolver.source?.cancel() }
        source.setCancelHandler { resolver.events.append(-1) }
        #expect(source.handle == 0)
        source.resume()
        source.cancel()
        #expect(source.isCancelled)
        for _ in 0..<400 where !resolver.events.values.contains(-1) { await pause() }
        #expect(resolver.events.values.last == -1)
        let write = DispatchSource.makeWriteSource(fileDescriptor: 1, queue: .main)
        #expect(write.handle == 1)
        write.resume()
        write.cancel()
    }

    // SwiftNIO's ByteBuffer conversions: made from a buffer, appended to, copied out by count,
    // by range and into a typed buffer, and walked region by region.
    @Test func dispatchDataHoldsCopiesAndAppendsBytes() {
        let bytes: [UInt8] = [1, 2, 3, 4, 5]
        var data = bytes.withUnsafeBytes { DispatchData(bytes: $0) }
        #expect(data.count == 5 && Array(data) == bytes && data[2] == 3)
        let more: [UInt8] = [6, 7]
        more.withUnsafeBytes { data.append($0) }
        data.append(DispatchData.empty)
        #expect(Array(data) == [1, 2, 3, 4, 5, 6, 7] && DispatchData.empty.isEmpty)
        #expect(Array(data.subdata(in: 1..<3)) == [2, 3])

        var out = [UInt8](repeating: 0, count: 3)
        out.withUnsafeMutableBytes { buffer in data.copyBytes(to: buffer, count: 3) }
        #expect(out == [1, 2, 3])
        out.withUnsafeMutableBytes { buffer in data.copyBytes(to: buffer, from: 4..<7) }
        #expect(out == [5, 6, 7])
        var wide = [UInt8](repeating: 0, count: 10)
        let copied = wide.withUnsafeMutableBufferPointer { buffer in data.copyBytes(to: buffer, from: nil) }
        #expect(copied == 7 && Array(wide.prefix(7)) == Array(data))

        var seen: [UInt8] = []
        data.enumerateBytes({ buffer, offset, _ in
            if offset == seen.count { seen.append(contentsOf: buffer) }
        })
        #expect(seen == Array(data))
        #expect(data.withUnsafeBytes(body: { (pointer: UnsafePointer<UInt8>) in pointer[6] }) == 7)
        let region = data.region(location: 0)
        #expect(region.offset == 0 && region.data.count >= 1)
    }

    @Test func percentEncodingAndSelectorNames() {
        #expect("a b&c".addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) == "a%20b&c")
        #expect("a%20b".removingPercentEncoding == "a b")
        #expect("x/y z".addingPercentEncoding(withAllowedCharacters: .alphanumerics) == "x%2Fy%20z")
    }
}
