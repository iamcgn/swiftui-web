// Darwin's clocks in nanoseconds (`clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)`, Dime's lock
// timer) on wasm. WASI's `CLOCK_MONOTONIC` is a macro over a structure's address, which Swift
// can't import, so the clocks read Swift's `ContinuousClock` (WASI's monotonic clock) instead.
// Darwin's raw and uptime clocks are all that clock (a page has no sleep the monotonic clock
// leaves out), and its approximate ones are their precise ones. The count starts one second
// before the first read, so a read is never 0 (Darwin's answer when a clock can't be read).
#if os(WASI)

/// One of Darwin's clocks, as `clock_gettime_nsec_np` takes it.
public struct _DarwinClockID: Hashable, Sendable {
    let id: Int
}

public let CLOCK_MONOTONIC_RAW = _DarwinClockID(id: 4)
public let CLOCK_MONOTONIC_RAW_APPROX = _DarwinClockID(id: 5)
public let CLOCK_UPTIME_RAW = _DarwinClockID(id: 8)
public let CLOCK_UPTIME_RAW_APPROX = _DarwinClockID(id: 9)

private let _clockOrigin = ContinuousClock.now - .seconds(1)

/// The clock's time in nanoseconds.
public func clock_gettime_nsec_np(_ clock_id: _DarwinClockID) -> UInt64 {
    let (seconds, attoseconds) = _clockOrigin.duration(to: .now).components
    return UInt64(max(seconds, 0)) * 1_000_000_000 + UInt64(max(attoseconds, 0) / 1_000_000_000)
}
#endif
