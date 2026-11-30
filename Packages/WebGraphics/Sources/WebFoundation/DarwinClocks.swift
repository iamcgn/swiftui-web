// Darwin's clocks in nanoseconds (`clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)`, Dime's lock
// timer) on wasm: WASI's `clock_gettime` read in nanoseconds. Darwin's raw and uptime clocks are
// WASI's monotonic clock (a page has no sleep the monotonic clock leaves out), and its
// approximate ones are their precise ones.
#if os(WASI)
import WASILibc

public let CLOCK_MONOTONIC_RAW: clockid_t = CLOCK_MONOTONIC
public let CLOCK_MONOTONIC_RAW_APPROX: clockid_t = CLOCK_MONOTONIC
public let CLOCK_UPTIME_RAW: clockid_t = CLOCK_MONOTONIC
public let CLOCK_UPTIME_RAW_APPROX: clockid_t = CLOCK_MONOTONIC

/// The clock's time in nanoseconds, or 0 when it can't be read.
public func clock_gettime_nsec_np(_ clock_id: clockid_t) -> UInt64 {
    var time = timespec()
    guard clock_gettime(clock_id, &time) == 0 else { return 0 }
    return UInt64(time.tv_sec) * 1_000_000_000 + UInt64(time.tv_nsec)
}
#endif
