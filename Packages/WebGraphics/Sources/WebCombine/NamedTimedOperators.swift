// Combine's timed and positional operators by Apple's names (`Publishers.Debounce<Upstream,
// Context>`, `Publishers.Delay`, `Publishers.Throttle`, `Publishers.CollectByTime`,
// `Publishers.MeasureInterval`, `Publishers.Output`, `Publishers.DropUntilOutput`,
// `Publishers.Buffer`), so code that spells or extends one compiles. Each keeps its upstream and
// arguments in Apple's property names and subscribes through the pipe its operator builds
// (ScheduledOperators.swift and ReducingOperators.swift, where those forms stay as disfavoured
// internal overloads). The `Double` forms in Operators.swift keep their pipes.

extension Publishers {
    public struct Delay<Upstream: Publisher, Context: Scheduler>: _PipedPublisher {
        public typealias Output = Upstream.Output
        public typealias Failure = Upstream.Failure
        public let upstream: Upstream
        public let interval: Context.SchedulerTimeType.Stride
        public let tolerance: Context.SchedulerTimeType.Stride
        public let scheduler: Context
        public let options: Context.SchedulerOptions?
        public init(upstream: Upstream, interval: Context.SchedulerTimeType.Stride, tolerance: Context.SchedulerTimeType.Stride,
                    scheduler: Context, options: Context.SchedulerOptions? = nil) {
            self.upstream = upstream
            self.interval = interval
            self.tolerance = tolerance
            self.scheduler = scheduler
            self.options = options
        }
        public var _pipe: _Pipe<Output, Failure> { upstream.delay(for: interval, tolerance: tolerance, scheduler: scheduler, options: options) }
    }

    public struct Debounce<Upstream: Publisher, Context: Scheduler>: _PipedPublisher {
        public typealias Output = Upstream.Output
        public typealias Failure = Upstream.Failure
        public let upstream: Upstream
        public let dueTime: Context.SchedulerTimeType.Stride
        public let scheduler: Context
        public let options: Context.SchedulerOptions?
        public init(upstream: Upstream, dueTime: Context.SchedulerTimeType.Stride, scheduler: Context, options: Context.SchedulerOptions?) {
            self.upstream = upstream
            self.dueTime = dueTime
            self.scheduler = scheduler
            self.options = options
        }
        public var _pipe: _Pipe<Output, Failure> { upstream.debounce(for: dueTime, scheduler: scheduler, options: options) }
    }

    public struct Throttle<Upstream: Publisher, Context: Scheduler>: _PipedPublisher {
        public typealias Output = Upstream.Output
        public typealias Failure = Upstream.Failure
        public let upstream: Upstream
        public let interval: Context.SchedulerTimeType.Stride
        public let scheduler: Context
        public let latest: Bool
        public init(upstream: Upstream, interval: Context.SchedulerTimeType.Stride, scheduler: Context, latest: Bool) {
            self.upstream = upstream
            self.interval = interval
            self.scheduler = scheduler
            self.latest = latest
        }
        public var _pipe: _Pipe<Output, Failure> { upstream.throttle(for: interval, scheduler: scheduler, latest: latest) }
    }

    public struct CollectByTime<Upstream: Publisher, Context: Scheduler>: _PipedPublisher {
        public typealias Output = [Upstream.Output]
        public typealias Failure = Upstream.Failure
        public let upstream: Upstream
        public let strategy: Publishers.TimeGroupingStrategy<Context>
        public let options: Context.SchedulerOptions?
        public init(upstream: Upstream, strategy: Publishers.TimeGroupingStrategy<Context>, options: Context.SchedulerOptions?) {
            self.upstream = upstream
            self.strategy = strategy
            self.options = options
        }
        public var _pipe: _Pipe<Output, Failure> { upstream.collect(strategy, options: options) }
    }

    public struct MeasureInterval<Upstream: Publisher, Context: Scheduler>: _PipedPublisher {
        public typealias Output = Context.SchedulerTimeType.Stride
        public typealias Failure = Upstream.Failure
        public let upstream: Upstream
        public let scheduler: Context
        public init(upstream: Upstream, scheduler: Context) {
            self.upstream = upstream
            self.scheduler = scheduler
        }
        public var _pipe: _Pipe<Output, Failure> { upstream.measureInterval(using: scheduler, options: nil) }
    }

    public struct Output<Upstream: Publisher>: _PipedPublisher {
        public typealias Output = Upstream.Output
        public typealias Failure = Upstream.Failure
        public let upstream: Upstream
        public let range: CountableRange<Int>
        public init(upstream: Upstream, range: CountableRange<Int>) {
            self.upstream = upstream
            self.range = range
        }
        public var _pipe: _Pipe<Upstream.Output, Upstream.Failure> {
            // From the start, as prefix(_:): it stops a synchronous upstream once it has its values.
            if range.lowerBound == 0 {
                let pipe: _Pipe<Upstream.Output, Upstream.Failure> = upstream.prefix(range.upperBound)
                return pipe
            }
            return upstream.output(in: range)
        }
    }

    public struct DropUntilOutput<Upstream: Publisher, Other: Publisher>: _PipedPublisher where Upstream.Failure == Other.Failure {
        public typealias Output = Upstream.Output
        public typealias Failure = Upstream.Failure
        public let upstream: Upstream
        public let other: Other
        public init(upstream: Upstream, other: Other) {
            self.upstream = upstream
            self.other = other
        }
        public var _pipe: _Pipe<Output, Failure> { upstream.drop(untilOutputFrom: other) }
    }

    public struct Buffer<Upstream: Publisher>: _PipedPublisher {
        public typealias Output = Upstream.Output
        public typealias Failure = Upstream.Failure
        public let upstream: Upstream
        public let size: Int
        public let prefetch: Publishers.PrefetchStrategy
        public let whenFull: Publishers.BufferingStrategy<Upstream.Failure>
        public init(upstream: Upstream, size: Int, prefetch: Publishers.PrefetchStrategy, whenFull: Publishers.BufferingStrategy<Upstream.Failure>) {
            self.upstream = upstream
            self.size = size
            self.prefetch = prefetch
            self.whenFull = whenFull
        }
        public var _pipe: _Pipe<Output, Failure> { upstream.buffer(size: size, prefetch: prefetch, whenFull: whenFull) }
    }
}

extension Publisher {
    public func delay<S: Scheduler>(for interval: S.SchedulerTimeType.Stride, tolerance: S.SchedulerTimeType.Stride? = nil,
                                    scheduler: S, options: S.SchedulerOptions? = nil) -> Publishers.Delay<Self, S> {
        Publishers.Delay(upstream: self, interval: interval, tolerance: tolerance ?? scheduler.minimumTolerance, scheduler: scheduler, options: options)
    }

    public func debounce<S: Scheduler>(for dueTime: S.SchedulerTimeType.Stride, scheduler: S,
                                       options: S.SchedulerOptions? = nil) -> Publishers.Debounce<Self, S> {
        Publishers.Debounce(upstream: self, dueTime: dueTime, scheduler: scheduler, options: options)
    }

    public func throttle<S: Scheduler>(for interval: S.SchedulerTimeType.Stride, scheduler: S, latest: Bool) -> Publishers.Throttle<Self, S> {
        Publishers.Throttle(upstream: self, interval: interval, scheduler: scheduler, latest: latest)
    }

    public func collect<S: Scheduler>(_ strategy: Publishers.TimeGroupingStrategy<S>, options: S.SchedulerOptions? = nil) -> Publishers.CollectByTime<Self, S> {
        Publishers.CollectByTime(upstream: self, strategy: strategy, options: options)
    }

    public func measureInterval<S: Scheduler>(using scheduler: S, options: S.SchedulerOptions? = nil) -> Publishers.MeasureInterval<Self, S> {
        Publishers.MeasureInterval(upstream: self, scheduler: scheduler)
    }

    /// The value at `index` (counting from 0), finished after it.
    public func output(at index: Int) -> Publishers.Output<Self> {
        Publishers.Output(upstream: self, range: index..<(index + 1))
    }

    /// The values at the indices in `range` (counting from 0), finished after the last of them.
    public func output<R: RangeExpression>(in range: R) -> Publishers.Output<Self> where R.Bound == Int {
        Publishers.Output(upstream: self, range: range.relative(to: 0..<Int.max))
    }

    public func drop<P: Publisher>(untilOutputFrom publisher: P) -> Publishers.DropUntilOutput<Self, P> where P.Failure == Failure {
        Publishers.DropUntilOutput(upstream: self, other: publisher)
    }

    public func buffer(size: Int, prefetch: Publishers.PrefetchStrategy, whenFull: Publishers.BufferingStrategy<Failure>) -> Publishers.Buffer<Self> {
        Publishers.Buffer(upstream: self, size: size, prefetch: prefetch, whenFull: whenFull)
    }
}
