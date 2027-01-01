// Darwin's clocks in nanoseconds (`clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)`, Dime's lock
// timer) on wasm. WASI's `CLOCK_MONOTONIC` is a macro over a structure's address, which Swift
// can't import, so the clocks read Swift's `ContinuousClock` (WASI's monotonic clock) instead.
// Darwin's raw and uptime clocks are all that clock (a page has no sleep the monotonic clock
// leaves out), and its approximate ones are their precise ones. The count starts one second
// before the first read, so a read is never 0 (Darwin's answer when a clock can't be read).
// A page can't read the CPU time its thread or process has used, so those two clocks read the
// elapsed time instead, which is never less (Dime times its log filtering with the thread's
// clock, and reads a duration, not a CPU share). `clock_gettime` takes these ids too, so code
// that fills a `timespec` from them builds.
#if os(WASI)
import WASILibc

/// One of Darwin's clocks, as `clock_gettime_nsec_np` takes it.
public struct _DarwinClockID: Hashable, Sendable {
    let id: Int
}

public let CLOCK_MONOTONIC_RAW = _DarwinClockID(id: 4)
public let CLOCK_MONOTONIC_RAW_APPROX = _DarwinClockID(id: 5)
public let CLOCK_UPTIME_RAW = _DarwinClockID(id: 8)
public let CLOCK_UPTIME_RAW_APPROX = _DarwinClockID(id: 9)
public let CLOCK_PROCESS_CPUTIME_ID = _DarwinClockID(id: 12)
public let CLOCK_THREAD_CPUTIME_ID = _DarwinClockID(id: 16)

private let _clockOrigin = ContinuousClock.now - .seconds(1)

/// The clock's time in nanoseconds.
public func clock_gettime_nsec_np(_ clock_id: _DarwinClockID) -> UInt64 {
    let (seconds, attoseconds) = _clockOrigin.duration(to: .now).components
    return UInt64(max(seconds, 0)) * 1_000_000_000 + UInt64(max(attoseconds, 0) / 1_000_000_000)
}

/// The clock's time as seconds and nanoseconds, as Darwin's `clock_gettime` gives it for these ids.
@discardableResult
public func clock_gettime(_ clock_id: _DarwinClockID, _ time: UnsafeMutablePointer<timespec>!) -> Int32 {
    let nanoseconds = clock_gettime_nsec_np(clock_id)
    time.pointee.tv_sec = time_t(nanoseconds / 1_000_000_000)
    // `long`: Int on wasm32, Int32 where Int is 64 bits wide (decision 0033, EasyCrypto).
    time.pointee.tv_nsec = .init(nanoseconds % 1_000_000_000)
    return 0
}
#endif
