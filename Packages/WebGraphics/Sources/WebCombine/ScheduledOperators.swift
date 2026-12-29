// Combine's timed operators as Apple declares them, generic over a `Scheduler` and taking its
// stride (`.debounce(for: .milliseconds(300), scheduler: RunLoop.main)`, the Composable
// Architecture's `delay(for: dueTime, scheduler: scheduler)`): the waiting is the scheduler's,
// so a test scheduler that a test advances decides when the values arrive. The `Double` forms
// in Operators.swift keep taking seconds; a plain number literal still picks them.
import WebFoundation

extension Publisher {
    /// Delivers every value, and the completion, `interval` later by `scheduler`'s clock.
    public func delay<S: Scheduler>(for interval: S.SchedulerTimeType.Stride, tolerance: S.SchedulerTimeType.Stride? = nil,
                                    scheduler: S, options: S.SchedulerOptions? = nil) -> _Pipe<Output, Failure> {
        let wait = _SchedulerWait(scheduler, interval, tolerance, options)
        return _Pipe { receive, complete in
            let live = _State(true)
            let upstream = self._subscribeOnMain({ value in
                nonisolated(unsafe) let value = value
                wait.after { if live.value { receive(value) } }
            }, { completion in
                nonisolated(unsafe) let completion = completion
                wait.after { if live.value { complete(completion) } }
            })
            return AnyCancellable { live.value = false; upstream.cancel() }
        }
    }

    /// Delivers a value once `dueTime` passes by `scheduler`'s clock with no newer one (the last
    /// value of a burst).
    public func debounce<S: Scheduler>(for dueTime: S.SchedulerTimeType.Stride, scheduler: S,
                                       options: S.SchedulerOptions? = nil) -> _Pipe<Output, Failure> {
        let wait = _SchedulerWait(scheduler, dueTime, nil, options)
        return _Pipe { receive, complete in
            let latest = _State(0)
            let upstream = self._subscribeOnMain({ value in
                latest.value += 1
                let mine = latest.value
                nonisolated(unsafe) let value = value
                wait.after { if latest.value == mine { receive(value) } }
            }, { completion in latest.value += 1; complete(completion) })
            return AnyCancellable { latest.value += 1; upstream.cancel() }
        }
    }

    /// Delivers at most one value per `interval` of `scheduler`'s clock, each on the scheduler:
    /// a value arriving with none waiting is due at once, or an interval after the last one
    /// delivered, and what goes out then is the first value that arrived meanwhile, or with
    /// `latest` the newest (#1043).
    public func throttle<S: Scheduler>(for interval: S.SchedulerTimeType.Stride, scheduler: S,
                                       latest: Bool) -> _Pipe<Output, Failure> {
        let wait = _SchedulerWait(scheduler, interval, nil, nil)
        return _Pipe { receive, complete in
            let held = _State<Output?>(nil)
            let lastSent = _State<S.SchedulerTimeType?>(nil)
            let due = _State(false)
            let live = _State(true)
            let upstream = self._subscribeOnMain({ value in
                if latest || held.value == nil { held.value = value }
                guard !due.value else { return }
                due.value = true
                let now = wait.scheduler.now
                let deliver: () -> Void = {
                    MainActor.assumeIsolated {
                        due.value = false
                        guard live.value, let value = held.value else { return }
                        held.value = nil
                        lastSent.value = wait.scheduler.now
                        receive(value)
                    }
                }
                if let last = lastSent.value, now < last.advanced(by: wait.interval) {
                    wait.scheduler.schedule(after: last.advanced(by: wait.interval), tolerance: wait.scheduler.minimumTolerance, options: nil, deliver)
                } else {
                    wait.scheduler.schedule(options: nil, deliver)
                }
            }, { completion in
                // A value held for the window's close dies with the stream: nothing follows the
                // completion.
                live.value = false
                held.value = nil
                complete(completion)
            })
            return AnyCancellable { live.value = false; upstream.cancel() }
        }
    }
}

/// One scheduler, its stride and options, kept for an operator's later waits. Every action runs
/// on the main actor: on wasm each scheduler's queue is the page's one thread.
struct _SchedulerWait<S: Scheduler>: @unchecked Sendable {
    let scheduler: S
    let interval: S.SchedulerTimeType.Stride
    let tolerance: S.SchedulerTimeType.Stride?
    let options: S.SchedulerOptions?
    init(_ scheduler: S, _ interval: S.SchedulerTimeType.Stride, _ tolerance: S.SchedulerTimeType.Stride?, _ options: S.SchedulerOptions?) {
        self.scheduler = scheduler
        self.interval = interval
        self.tolerance = tolerance
        self.options = options
    }
    func after(_ action: @escaping @MainActor () -> Void) {
        scheduler.schedule(after: scheduler.now.advanced(by: interval), tolerance: tolerance ?? scheduler.minimumTolerance,
                           options: options) {
            MainActor.assumeIsolated { action() }
        }
    }
}

extension Publisher {
    /// The values in arrays, one for each `interval` of the strategy's scheduler that had any
    /// (and, by time or count, one as soon as `count` are waiting); what's left goes out when the
    /// upstream finishes, and a failure drops it.
    public func collect<S: Scheduler>(_ strategy: Publishers.TimeGroupingStrategy<S>, options: S.SchedulerOptions? = nil) -> _Pipe<[Output], Failure> {
        let scheduler: S
        let interval: S.SchedulerTimeType.Stride
        let limit: Int?
        switch strategy {
        case .byTime(let context, let stride):
            scheduler = context
            interval = stride
            limit = nil
        case .byTimeOrCount(let context, let stride, let count):
            scheduler = context
            interval = stride
            limit = count
        }
        let wait = _SchedulerWait(scheduler, interval, nil, options)
        return _Pipe { receive, complete in
            let waiting = _State<[Output]>([])
            let live = _State(true)
            // Sends what each interval collected, then waits for the next; cleared when the stream ends.
            let tick = _State<(@MainActor () -> Void)?>(nil)
            tick.value = {
                guard live.value else { return }
                if !waiting.value.isEmpty {
                    let group = waiting.value
                    waiting.value = []
                    receive(group)
                }
                if live.value, let next = tick.value { wait.after(next) }
            }
            let upstream = self._subscribeOnMain({ value in
                guard live.value else { return }
                waiting.value.append(value)
                if let limit, waiting.value.count >= limit {
                    let group = waiting.value
                    waiting.value = []
                    receive(group)
                }
            }, { completion in
                guard live.value else { return }
                live.value = false
                tick.value = nil
                let rest = waiting.value
                waiting.value = []
                if case .finished = completion, !rest.isEmpty { receive(rest) }
                complete(completion)
            })
            wait.after { tick.value?() }
            return AnyCancellable {
                live.value = false
                tick.value = nil
                upstream.cancel()
            }
        }
    }

    /// The time since the previous value (since subscribing, for the first) by `scheduler`'s
    /// clock, in place of each value.
    public func measureInterval<S: Scheduler>(using scheduler: S, options: S.SchedulerOptions? = nil) -> _Pipe<S.SchedulerTimeType.Stride, Failure> {
        nonisolated(unsafe) let scheduler = scheduler
        return _Pipe { receive, complete in
            let last = _State(scheduler.now)
            return self._subscribeOnMain({ _ in
                let now = scheduler.now
                let interval = last.value.distance(to: now)
                last.value = now
                receive(interval)
            }, complete)
        }
    }
}

extension Publishers {
    /// How `collect(_:options:)` groups values: by the scheduler's intervals, or by them and a
    /// largest count.
    public enum TimeGroupingStrategy<Context: Scheduler> {
        case byTime(Context, Context.SchedulerTimeType.Stride)
        case byTimeOrCount(Context, Context.SchedulerTimeType.Stride, Int)
    }

    public typealias CollectByTime<Upstream: Publisher, Context: Scheduler> = _Pipe<[Upstream.Output], Upstream.Failure>
    public typealias MeasureInterval<Upstream: Publisher, Context: Scheduler> = _Pipe<Context.SchedulerTimeType.Stride, Upstream.Failure>
}
