// Combine's scheduling operators by Apple's types: timeout(_:scheduler:) gives
// Publishers.Timeout, receive(on:) gives Publishers.ReceiveOn and subscribe(on:) gives
// Publishers.SubscribeOn. receive(on:) hands each value and the completion to the scheduler, in
// order, as Combine's does, so on a dispatch queue or run loop they arrive after the current
// work; subscribe(on:) subscribes at once, since a page has one thread to subscribe on.

extension Publishers {
    public struct Timeout<Upstream: Publisher, Context: Scheduler>: _PipedPublisher {
        public typealias Output = Upstream.Output
        public typealias Failure = Upstream.Failure
        public let upstream: Upstream
        public let interval: Context.SchedulerTimeType.Stride
        public let scheduler: Context
        public let options: Context.SchedulerOptions?
        public let customError: (() -> Upstream.Failure)?
        public init(upstream: Upstream, interval: Context.SchedulerTimeType.Stride, scheduler: Context,
                    options: Context.SchedulerOptions?, customError: (() -> Upstream.Failure)?) {
            self.upstream = upstream
            self.interval = interval
            self.scheduler = scheduler
            self.options = options
            self.customError = customError
        }
        public var _pipe: _Pipe<Output, Failure> {
            upstream._timeout(interval, scheduler: scheduler, options: options, customError: customError)
        }
    }

    public struct ReceiveOn<Upstream: Publisher, Context: Scheduler>: _PipedPublisher {
        public typealias Output = Upstream.Output
        public typealias Failure = Upstream.Failure
        public let upstream: Upstream
        public let scheduler: Context
        public let options: Context.SchedulerOptions?
        public init(upstream: Upstream, scheduler: Context, options: Context.SchedulerOptions?) {
            self.upstream = upstream
            self.scheduler = scheduler
            self.options = options
        }
        public var _pipe: _Pipe<Output, Failure> {
            let upstream = upstream
            nonisolated(unsafe) let scheduler = scheduler
            nonisolated(unsafe) let options = options
            return _Pipe { receive, complete in
                let live = _State(true)
                let subscription = upstream._subscribeOnMain({ value in
                    nonisolated(unsafe) let value = value
                    scheduler.schedule(options: options) { MainActor.assumeIsolated { if live.value { receive(value) } } }
                }, { completion in
                    scheduler.schedule(options: options) { MainActor.assumeIsolated { if live.value { live.value = false; complete(completion) } } }
                })
                return AnyCancellable { live.value = false; subscription.cancel() }
            }
        }
    }

    public struct SubscribeOn<Upstream: Publisher, Context: Scheduler>: _PipedPublisher {
        public typealias Output = Upstream.Output
        public typealias Failure = Upstream.Failure
        public let upstream: Upstream
        public let scheduler: Context
        public let options: Context.SchedulerOptions?
        public init(upstream: Upstream, scheduler: Context, options: Context.SchedulerOptions?) {
            self.upstream = upstream
            self.scheduler = scheduler
            self.options = options
        }
        public var _pipe: _Pipe<Output, Failure> {
            let upstream = upstream
            return _Pipe { receive, complete in upstream._subscribeOnMain(receive, complete) }
        }
    }
}

extension Publisher {
    /// Fails with `customError()`, or finishes without one, when `interval` of `scheduler`'s
    /// clock passes with no value (counted from the subscription and from each value).
    public func timeout<S: Scheduler>(_ interval: S.SchedulerTimeType.Stride, scheduler: S, options: S.SchedulerOptions? = nil,
                                      customError: (() -> Failure)? = nil) -> Publishers.Timeout<Self, S> {
        Publishers.Timeout(upstream: self, interval: interval, scheduler: scheduler, options: options, customError: customError)
    }

    /// The values and the completion, each handed to `scheduler` to deliver.
    public func receive<S: Scheduler>(on scheduler: S, options: S.SchedulerOptions? = nil) -> Publishers.ReceiveOn<Self, S> {
        Publishers.ReceiveOn(upstream: self, scheduler: scheduler, options: options)
    }

    public func subscribe<S: Scheduler>(on scheduler: S, options: S.SchedulerOptions? = nil) -> Publishers.SubscribeOn<Self, S> {
        Publishers.SubscribeOn(upstream: self, scheduler: scheduler, options: options)
    }

    func _timeout<S: Scheduler>(_ interval: S.SchedulerTimeType.Stride, scheduler: S, options: S.SchedulerOptions?,
                                customError: (() -> Failure)?) -> _Pipe<Output, Failure> {
        let wait = _SchedulerWait(scheduler, interval, nil, options)
        nonisolated(unsafe) let customError = customError
        return _Pipe { receive, complete in
            let generation = _State(0)
            let done = _State(false)
            let upstream = _State<AnyCancellable?>(nil)
            @MainActor func arm() {
                generation.value += 1
                let mine = generation.value
                wait.after {
                    guard generation.value == mine, !done.value else { return }
                    done.value = true
                    upstream.value?.cancel()
                    if let customError { complete(.failure(customError())) } else { complete(.finished) }
                }
            }
            upstream.value = self._subscribeOnMain({ value in guard !done.value else { return }; receive(value); arm() },
                                                   { completion in guard !done.value else { return }; done.value = true; complete(completion) })
            MainActor.assumeIsolated { if !done.value { arm() } }
            return AnyCancellable { done.value = true; upstream.value?.cancel() }
        }
    }
}
