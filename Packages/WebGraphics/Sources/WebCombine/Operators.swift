// Combine's operators over the closure publishers (decision 0021): each one is a `_Pipe`, a
// publisher made of the upstream's subscription with the downstream closures wrapped, so the
// chain costs one closure per stage. Apple's operator types (`Publishers.Map<Upstream, T>` and
// friends) are names for the pipe their operator returns (`Publishers.CompactMap<Just<A?>, A>` is
// `_Pipe<A, Never>`), so code that spells the type an operator returns compiles. Schedulers are accepted and
// ignored: everything already delivers on the main actor.
import WebFoundation

/// A publisher assembled from a subscribe closure: what every operator returns.
public struct _Pipe<Output, Failure: Error>: Publisher {
    /// Called on the main actor (`_subscribe`); nonisolated in type so an operator built off
    /// the main actor can capture its upstream.
    public let subscribe: (_ receive: @escaping @MainActor (Output) -> Void,
                           _ complete: @escaping @MainActor (Subscribers.Completion<Failure>) -> Void) -> AnyCancellable
    /// What a Combine subscriber's subscription does with values it hasn't asked for.
    let _policy: _DemandPolicy
    public init(_ subscribe: @escaping (_ receive: @escaping @MainActor (Output) -> Void,
                                        _ complete: @escaping @MainActor (Subscribers.Completion<Failure>) -> Void) -> AnyCancellable) {
        self.init(policy: .hold, subscribe)
    }
    init(policy: _DemandPolicy,
         _ subscribe: @escaping (_ receive: @escaping @MainActor (Output) -> Void,
                                 _ complete: @escaping @MainActor (Subscribers.Completion<Failure>) -> Void) -> AnyCancellable) {
        self.subscribe = subscribe
        _policy = policy
    }
    @MainActor public func _subscribe(_ receive: @escaping @MainActor (Output) -> Void,
                                      _ complete: @escaping @MainActor (Subscribers.Completion<Failure>) -> Void) -> AnyCancellable {
        subscribe(receive, complete)
    }
}

extension Publisher {
    /// `_subscribe` from a pipe's closure, which runs on the main actor without saying so.
    func _subscribeOnMain(_ receive: @escaping @MainActor (Output) -> Void,
                          _ complete: @escaping @MainActor (Subscribers.Completion<Failure>) -> Void) -> AnyCancellable {
        _subscribeFromAnywhere(receive, complete)
    }
}

extension _Pipe: _CarriesDemandPolicy {
    var _carriedDemandPolicy: _DemandPolicy { _policy }
}

/// A publisher that performs type erasure by wrapping another publisher.
public struct AnyPublisher<Output, Failure: Error>: Publisher, _CarriesDemandPolicy {
    private let pipe: _Pipe<Output, Failure>
    public init<P: Publisher>(_ publisher: P) where P.Output == Output, P.Failure == Failure {
        pipe = _Pipe(policy: publisher._demandPolicy) { receive, complete in publisher._subscribeOnMain(receive, complete) }
    }
    var _carriedDemandPolicy: _DemandPolicy { pipe._policy }
    @MainActor public func _subscribe(_ receive: @escaping @MainActor (Output) -> Void,
                                      _ complete: @escaping @MainActor (Subscribers.Completion<Failure>) -> Void) -> AnyCancellable {
        pipe.subscribe(receive, complete)
    }
}

/// A box for the state an operator keeps per subscription (the main actor owns it).
final class _State<Value>: @unchecked Sendable {
    var value: Value
    init(_ value: Value) { self.value = value }
}

/// The synchronous sources running right now (a sequence publisher's loop), innermost last. A
/// sequence delivers every element before its subscription token exists, so an operator that
/// has seen enough while its upstream is still subscribing stops the loops its own subscribe
/// started, the ones from the depth it noted on (#1038).
@MainActor enum _SynchronousSources {
    static var running: [_State<Bool>] = []
    static var depth: Int { running.count }
    static func stop(from depth: Int) {
        for flag in running.dropFirst(depth) { flag.value = true }
    }
}

/// What one `flatMap` subscription keeps (the main actor owns it): the upstream values
/// waiting for a free slot, the running inner publishers by id, and whether it has ended.
final class _FlatMapRun<Value>: @unchecked Sendable {
    var waiting: [Value] = []
    var inners: [Int: AnyCancellable] = [:]
    var live: Set<Int> = []
    var nextID = 0
    var upstreamDone = false
    var ended = false
    var upstream: AnyCancellable?
}

extension Publisher {
    public func eraseToAnyPublisher() -> AnyPublisher<Output, Failure> { AnyPublisher(self) }

    // MARK: Transforming

    public func map<T>(_ transform: @escaping (Output) -> T) -> _Pipe<T, Failure> {
        nonisolated(unsafe) let transform = transform
        return _Pipe(policy: _demandPolicy) { receive, complete in self._subscribeOnMain({ receive(transform($0)) }, complete) }
    }
    public func map<T>(_ keyPath: KeyPath<Output, T>) -> _Pipe<T, Failure> {
        nonisolated(unsafe) let keyPath = keyPath
        return map { $0[keyPath: keyPath] }
    }
    public func tryMap<T>(_ transform: @escaping (Output) throws -> T) -> _Pipe<T, any Error> {
        nonisolated(unsafe) let transform = transform
        return _Pipe { receive, complete in
            let done = _State(false)
            let upstream = self._subscribeOnMain({ value in
                guard !done.value else { return }
                do { receive(try transform(value)) } catch { done.value = true; complete(.failure(error)) }
            }, { completion in
                guard !done.value else { return }
                switch completion {
                case .finished: complete(.finished)
                case .failure(let error): complete(.failure(error))
                }
            })
            return AnyCancellable { upstream.cancel() }
        }
    }
    /// Decodes each value with a top-level decoder (`JSONDecoder` over `Data`); a value that
    /// fails to decode ends the stream with the decoder's error.
    public func decode<Item: Decodable, Coder: TopLevelDecoder>(type: Item.Type, decoder: Coder) -> _Pipe<Item, any Error> where Output == Coder.Input {
        nonisolated(unsafe) let decoder = decoder
        return tryMap { try decoder.decode(Item.self, from: $0) }
    }
    /// Encodes each value with a top-level encoder (`JSONEncoder` to `Data`).
    public func encode<Coder: TopLevelEncoder>(encoder: Coder) -> _Pipe<Coder.Output, any Error> where Output: Encodable {
        nonisolated(unsafe) let encoder = encoder
        return tryMap { try encoder.encode($0) }
    }
    public func compactMap<T>(_ transform: @escaping (Output) -> T?) -> _Pipe<T, Failure> {
        nonisolated(unsafe) let transform = transform
        return _Pipe(policy: _demandPolicy) { receive, complete in self._subscribeOnMain({ if let value = transform($0) { receive(value) } }, complete) }
    }
    public func scan<T>(_ initial: T, _ nextPartial: @escaping (T, Output) -> T) -> _Pipe<T, Failure> {
        nonisolated(unsafe) let nextPartial = nextPartial
        return _Pipe { receive, complete in
            let accumulated = _State(initial)
            return self._subscribeOnMain({ accumulated.value = nextPartial(accumulated.value, $0); receive(accumulated.value) }, complete)
        }
    }
    public func replaceNil<T>(with output: T) -> _Pipe<T, Failure> where Output == T? {
        nonisolated(unsafe) let output = output
        return map { $0 ?? output }
    }
    public func replaceEmpty(with output: Output) -> _Pipe<Output, Failure> {
        nonisolated(unsafe) let output = output
        return _Pipe { receive, complete in
            let any = _State(false)
            return self._subscribeOnMain({ any.value = true; receive($0) }, { completion in
                if case .finished = completion, !any.value { receive(output) }
                complete(completion)
            })
        }
    }
    /// At most `maxPublishers` inner publishers run at once. Upstream values that arrive while
    /// that many run wait as Combine's unrequested values would: a sequence's are held and start
    /// in order as inner publishers finish, a `PassthroughSubject`'s are dropped, and a
    /// `CurrentValueSubject` keeps only its newest. The stream finishes once the upstream and
    /// every inner publisher have.
    public func flatMap<P: Publisher>(maxPublishers: Subscribers.Demand = .unlimited, _ transform: @escaping (Output) -> P) -> _Pipe<P.Output, Failure> where P.Failure == Failure {
        _flatMap(maxPublishers, transform)
    }
    /// A never-failing upstream takes on the inner publishers' failure, as Combine's overload
    /// for `Failure == Never` does through `setFailureType`.
    public func flatMap<P: Publisher>(maxPublishers: Subscribers.Demand = .unlimited, _ transform: @escaping (Output) -> P) -> _Pipe<P.Output, P.Failure> where Failure == Never {
        setFailureType(to: P.Failure.self)._flatMap(maxPublishers, transform)
    }
    /// Never-failing inner publishers take on the upstream's failure.
    public func flatMap<P: Publisher>(maxPublishers: Subscribers.Demand = .unlimited, _ transform: @escaping (Output) -> P) -> _Pipe<P.Output, Failure> where P.Failure == Never {
        nonisolated(unsafe) let transform = transform
        return _flatMap(maxPublishers) { transform($0).setFailureType(to: Failure.self) }
    }
    /// Both sides never fail: the overload Combine adds so the three above aren't ambiguous.
    public func flatMap<P: Publisher>(maxPublishers: Subscribers.Demand = .unlimited, _ transform: @escaping (Output) -> P) -> _Pipe<P.Output, Never> where Failure == Never, P.Failure == Never {
        _flatMap(maxPublishers, transform)
    }
    func _flatMap<P: Publisher>(_ maxPublishers: Subscribers.Demand, _ transform: @escaping (Output) -> P) -> _Pipe<P.Output, Failure> where P.Failure == Failure {
        nonisolated(unsafe) let transform = transform
        let limit = maxPublishers.max
        let policy = _demandPolicy
        return _Pipe { receive, complete in
            let run = _FlatMapRun<Output>()
            // Starts an inner publisher; set below so a finishing one can start the next.
            let start = _State<(@MainActor (Output) -> Void)?>(nil)
            let end: @MainActor (Subscribers.Completion<Failure>) -> Void = { completion in
                guard !run.ended else { return }
                run.ended = true
                run.waiting.removeAll()
                run.upstream?.cancel()
                let inners = run.inners.values
                run.inners.removeAll()
                inners.forEach { $0.cancel() }
                complete(completion)
            }
            start.value = { value in
                let id = run.nextID
                run.nextID += 1
                run.live.insert(id)
                let cancellable = transform(value)._subscribeOnMain({ output in
                    if !run.ended { receive(output) }
                }, { completion in
                    guard run.live.remove(id) != nil, !run.ended else { return }
                    run.inners[id] = nil
                    if case .failure = completion { end(completion); return }
                    if !run.waiting.isEmpty {
                        start.value?(run.waiting.removeFirst())
                    } else if run.upstreamDone && run.live.isEmpty {
                        end(.finished)
                    }
                })
                if run.live.contains(id) { run.inners[id] = cancellable } else { cancellable.cancel() }
            }
            let upstream = self._subscribeOnMain({ value in
                guard !run.ended else { return }
                if limit.map({ run.live.count < $0 }) ?? true {
                    start.value?(value)
                    return
                }
                switch policy {
                case .hold: run.waiting.append(value)
                case .drop: break
                case .keepLatest: run.waiting = [value]
                }
            }, { completion in
                guard !run.ended else { return }
                if case .failure = completion { end(completion); return }
                run.upstreamDone = true
                if run.live.isEmpty && run.waiting.isEmpty { end(.finished) }
            })
            if run.ended { upstream.cancel() } else { run.upstream = upstream }
            return AnyCancellable {
                run.ended = true
                run.waiting.removeAll()
                upstream.cancel()
                let inners = run.inners.values
                run.inners.removeAll()
                inners.forEach { $0.cancel() }
                start.value = nil
            }
        }
    }
    /// The values of the newest inner publisher. The stream finishes once the outer one has
    /// finished and so has the inner one it was on, and a failure of either ends it, with
    /// nothing after (#1032).
    public func switchToLatest() -> _Pipe<Output.Output, Failure> where Output: Publisher, Output.Failure == Failure {
        _Pipe { receive, complete in
            let current = _State<AnyCancellable?>(nil)
            let upstream = _State<AnyCancellable?>(nil)
            let generation = _State(0)
            let innerLive = _State(false), outerDone = _State(false), ended = _State(false)
            @MainActor func end(_ completion: Subscribers.Completion<Failure>) {
                guard !ended.value else { return }
                ended.value = true
                generation.value += 1
                current.value?.cancel(); current.value = nil
                upstream.value?.cancel(); upstream.value = nil
                complete(completion)
            }
            let outer = self._subscribeOnMain({ publisher in
                guard !ended.value else { return }
                current.value?.cancel()
                current.value = nil
                generation.value += 1
                let mine = generation.value
                innerLive.value = true
                let token = publisher._subscribeOnMain({ value in
                    if !ended.value, generation.value == mine { receive(value) }
                }, { completion in
                    guard !ended.value, generation.value == mine else { return }
                    switch completion {
                    case .failure: end(completion)
                    case .finished:
                        innerLive.value = false
                        if outerDone.value { end(.finished) }
                    }
                })
                if generation.value == mine, !ended.value { current.value = token } else if generation.value != mine { token.cancel() }
            }, { completion in
                guard !ended.value else { return }
                switch completion {
                case .failure: end(completion)
                case .finished:
                    outerDone.value = true
                    if !innerLive.value { end(.finished) }
                }
            })
            if ended.value { outer.cancel() } else { upstream.value = outer }
            return AnyCancellable { ended.value = true; upstream.value?.cancel(); current.value?.cancel() }
        }
    }

    // MARK: Filtering

    public func filter(_ isIncluded: @escaping (Output) -> Bool) -> _Pipe<Output, Failure> {
        nonisolated(unsafe) let isIncluded = isIncluded
        return _Pipe(policy: _demandPolicy) { receive, complete in self._subscribeOnMain({ if isIncluded($0) { receive($0) } }, complete) }
    }
    /// Apple's takes a plain closure, which TCA's `ViewStore` hands it from nonisolated code; it
    /// runs on the main actor with the rest of the pipe.
    public func removeDuplicates(by predicate: @escaping (Output, Output) -> Bool) -> _Pipe<Output, Failure> {
        nonisolated(unsafe) let predicate = predicate
        return _Pipe { receive, complete in
            let last = _State<Output?>(nil)
            return self._subscribeOnMain({ value in
                if let previous = last.value, predicate(previous, value) { return }
                last.value = value
                receive(value)
            }, complete)
        }
    }
    public func removeDuplicates() -> _Pipe<Output, Failure> where Output: Equatable { removeDuplicates(by: { $0 == $1 }) }
    public func first() -> _Pipe<Output, Failure> { prefix(1) }
    public func first(where predicate: @escaping (Output) -> Bool) -> _Pipe<Output, Failure> { filter(predicate).prefix(1) }
    public func last() -> _Pipe<Output, Failure> {
        _Pipe { receive, complete in
            let kept = _State<Output?>(nil)
            return self._subscribeOnMain({ kept.value = $0 }, { completion in
                if case .finished = completion, let value = kept.value { receive(value) }
                complete(completion)
            })
        }
    }
    public func dropFirst(_ count: Int = 1) -> _Pipe<Output, Failure> {
        _Pipe { receive, complete in
            let seen = _State(0)
            return self._subscribeOnMain({ seen.value += 1; if seen.value > count { receive($0) } }, complete)
        }
    }
    public func drop(while predicate: @escaping (Output) -> Bool) -> _Pipe<Output, Failure> {
        nonisolated(unsafe) let predicate = predicate
        return _Pipe { receive, complete in
            let dropping = _State(true)
            return self._subscribeOnMain({ if dropping.value && predicate($0) { return }; dropping.value = false; receive($0) }, complete)
        }
    }
    /// The first `count` values, then finished (the upstream subscription is cancelled).
    public func prefix(_ count: Int) -> _Pipe<Output, Failure> {
        _Pipe { receive, complete in
            let seen = _State(0)
            let upstream = _State<AnyCancellable?>(nil)
            guard count > 0 else { MainActor.assumeIsolated { complete(.finished) }; return AnyCancellable {} }
            let depth = MainActor.assumeIsolated { _SynchronousSources.depth }
            let subscribing = _State(true)
            upstream.value = self._subscribeOnMain({ value in
                guard seen.value < count else { return }
                seen.value += 1
                receive(value)
                if seen.value == count {
                    // A sequence still delivering inside the subscribe is stopped here (#1038).
                    if subscribing.value { _SynchronousSources.stop(from: depth) }
                    upstream.value?.cancel(); upstream.value = nil
                    complete(.finished)
                }
            }, { completion in if seen.value < count { complete(completion) } })
            subscribing.value = false
            if seen.value >= count { upstream.value?.cancel(); upstream.value = nil }
            return AnyCancellable { upstream.value?.cancel() }
        }
    }
    public func prefix(while predicate: @escaping (Output) -> Bool) -> _Pipe<Output, Failure> {
        nonisolated(unsafe) let predicate = predicate
        return _Pipe { receive, complete in
            let done = _State(false)
            let upstream = _State<AnyCancellable?>(nil)
            let depth = MainActor.assumeIsolated { _SynchronousSources.depth }
            let subscribing = _State(true)
            upstream.value = self._subscribeOnMain({ value in
                guard !done.value else { return }
                if predicate(value) { receive(value) } else {
                    done.value = true
                    if subscribing.value { _SynchronousSources.stop(from: depth) }
                    upstream.value?.cancel()
                    complete(.finished)
                }
            }, { if !done.value { complete($0) } })
            subscribing.value = false
            if done.value { upstream.value?.cancel(); upstream.value = nil }
            return AnyCancellable { upstream.value?.cancel() }
        }
    }
    public func collect() -> _Pipe<[Output], Failure> {
        _Pipe { receive, complete in
            let values = _State<[Output]>([])
            return self._subscribeOnMain({ values.value.append($0) }, { completion in
                if case .finished = completion { receive(values.value) }
                complete(completion)
            })
        }
    }

    // MARK: Errors

    public func mapError<E: Error>(_ transform: @escaping (Failure) -> E) -> _Pipe<Output, E> {
        nonisolated(unsafe) let transform = transform
        return _Pipe(policy: _demandPolicy) { receive, complete in
            self._subscribeOnMain(receive) { completion in
                switch completion {
                case .finished: complete(.finished)
                case .failure(let error): complete(.failure(transform(error)))
                }
            }
        }
    }
    public func setFailureType<E: Error>(to failureType: E.Type) -> _Pipe<Output, E> where Failure == Never {
        _Pipe(policy: _demandPolicy) { receive, complete in self._subscribeOnMain(receive) { _ in complete(.finished) } }
    }
    public func assertNoFailure(_ prefix: String = "") -> _Pipe<Output, Never> {
        _Pipe { receive, complete in
            self._subscribeOnMain(receive) { completion in
                if case .failure(let error) = completion { fatalError("\(prefix)\(error)") }
                complete(.finished)
            }
        }
    }
    public func `catch`<P: Publisher>(_ handler: @escaping (Failure) -> P) -> _Pipe<Output, P.Failure> where P.Output == Output {
        nonisolated(unsafe) let handler = handler
        return _Pipe { receive, complete in
            let fallback = _State<AnyCancellable?>(nil)
            let upstream = self._subscribeOnMain(receive) { completion in
                switch completion {
                case .finished: complete(.finished)
                case .failure(let error): fallback.value = handler(error)._subscribeOnMain(receive, complete)
                }
            }
            return AnyCancellable { upstream.cancel(); fallback.value?.cancel() }
        }
    }
    public func replaceError(with output: Output) -> _Pipe<Output, Never> {
        nonisolated(unsafe) let output = output
        return _Pipe { receive, complete in
            self._subscribeOnMain(receive) { completion in
                if case .failure = completion { receive(output) }
                complete(.finished)
            }
        }
    }
    public func retry(_ retries: Int) -> _Pipe<Output, Failure> {
        nonisolated(unsafe) let upstream = self
        return _Pipe { receive, complete in
            let current = _State<AnyCancellable?>(nil)
            let attempts = _State(0)
            @MainActor func attempt(_ remaining: Int) {
                attempts.value += 1
                let mine = attempts.value
                let token = upstream._subscribeOnMain(receive) { completion in
                    if case .failure = completion, remaining > 0 { attempt(remaining - 1) } else { complete(completion) }
                }
                // An attempt that failed while subscribing has already started the next one,
                // whose token is kept (#1031).
                if attempts.value == mine { current.value = token }
            }
            MainActor.assumeIsolated { attempt(retries) }
            return AnyCancellable { current.value?.cancel() }
        }
    }

    // MARK: Combining

    public func merge<P: Publisher>(with other: P) -> _Pipe<Output, Failure> where P.Output == Output, P.Failure == Failure {
        Publishers.Merge(self, other).pipe
    }
    public func combineLatest<P: Publisher>(_ other: P) -> _Pipe<(Output, P.Output), Failure> where P.Failure == Failure {
        Publishers.CombineLatest(self, other).pipe
    }
    public func combineLatest<P: Publisher, T>(_ other: P, _ transform: @escaping (Output, P.Output) -> T) -> _Pipe<T, Failure> where P.Failure == Failure {
        combineLatest(other).map(transform)
    }
    public func combineLatest<P: Publisher, Q: Publisher>(_ p: P, _ q: Q) -> _Pipe<(Output, P.Output, Q.Output), Failure>
        where P.Failure == Failure, Q.Failure == Failure {
        Publishers.CombineLatest3(self, p, q).pipe
    }
    public func combineLatest<P: Publisher, Q: Publisher, T>(_ p: P, _ q: Q, _ transform: @escaping (Output, P.Output, Q.Output) -> T) -> _Pipe<T, Failure>
        where P.Failure == Failure, Q.Failure == Failure {
        combineLatest(p, q).map(transform)
    }
    public func combineLatest<P: Publisher, Q: Publisher, R: Publisher>(_ p: P, _ q: Q, _ r: R) -> _Pipe<(Output, P.Output, Q.Output, R.Output), Failure>
        where P.Failure == Failure, Q.Failure == Failure, R.Failure == Failure {
        Publishers.CombineLatest4(self, p, q, r).pipe
    }
    public func combineLatest<P: Publisher, Q: Publisher, R: Publisher, T>(_ p: P, _ q: Q, _ r: R, _ transform: @escaping (Output, P.Output, Q.Output, R.Output) -> T) -> _Pipe<T, Failure>
        where P.Failure == Failure, Q.Failure == Failure, R.Failure == Failure {
        combineLatest(p, q, r).map(transform)
    }
    public func zip<P: Publisher, T>(_ other: P, _ transform: @escaping (Output, P.Output) -> T) -> _Pipe<T, Failure> where P.Failure == Failure {
        zip(other).map(transform)
    }
    public func zip<P: Publisher, Q: Publisher>(_ p: P, _ q: Q) -> _Pipe<(Output, P.Output, Q.Output), Failure>
        where P.Failure == Failure, Q.Failure == Failure {
        zip(p).zip(q).map { ($0.0.0, $0.0.1, $0.1) }
    }
    public func zip<P: Publisher, Q: Publisher, T>(_ p: P, _ q: Q, _ transform: @escaping (Output, P.Output, Q.Output) -> T) -> _Pipe<T, Failure>
        where P.Failure == Failure, Q.Failure == Failure {
        zip(p, q).map(transform)
    }
    public func zip<P: Publisher, Q: Publisher, R: Publisher>(_ p: P, _ q: Q, _ r: R) -> _Pipe<(Output, P.Output, Q.Output, R.Output), Failure>
        where P.Failure == Failure, Q.Failure == Failure, R.Failure == Failure {
        zip(p).zip(q).zip(r).map { ($0.0.0.0, $0.0.0.1, $0.0.1, $0.1) }
    }
    public func zip<P: Publisher, Q: Publisher, R: Publisher, T>(_ p: P, _ q: Q, _ r: R, _ transform: @escaping (Output, P.Output, Q.Output, R.Output) -> T) -> _Pipe<T, Failure>
        where P.Failure == Failure, Q.Failure == Failure, R.Failure == Failure {
        zip(p, q, r).map(transform)
    }
    public func merge<P: Publisher, Q: Publisher>(with p: P, _ q: Q) -> _Pipe<Output, Failure>
        where P.Output == Output, P.Failure == Failure, Q.Output == Output, Q.Failure == Failure {
        Publishers.MergeMany([eraseToAnyPublisher(), p.eraseToAnyPublisher(), q.eraseToAnyPublisher()]).pipe
    }
    public func merge<P: Publisher, Q: Publisher, R: Publisher>(with p: P, _ q: Q, _ r: R) -> _Pipe<Output, Failure>
        where P.Output == Output, P.Failure == Failure, Q.Output == Output, Q.Failure == Failure, R.Output == Output, R.Failure == Failure {
        Publishers.MergeMany([eraseToAnyPublisher(), p.eraseToAnyPublisher(), q.eraseToAnyPublisher(), r.eraseToAnyPublisher()]).pipe
    }
    public func merge<P: Publisher, Q: Publisher, R: Publisher, S: Publisher>(with p: P, _ q: Q, _ r: R, _ s: S) -> _Pipe<Output, Failure>
        where P.Output == Output, P.Failure == Failure, Q.Output == Output, Q.Failure == Failure, R.Output == Output, R.Failure == Failure, S.Output == Output, S.Failure == Failure {
        Publishers.MergeMany([eraseToAnyPublisher(), p.eraseToAnyPublisher(), q.eraseToAnyPublisher(), r.eraseToAnyPublisher(), s.eraseToAnyPublisher()]).pipe
    }
    public func merge<P: Publisher, Q: Publisher, R: Publisher, S: Publisher, T: Publisher>(with p: P, _ q: Q, _ r: R, _ s: S, _ t: T) -> _Pipe<Output, Failure>
        where P.Output == Output, P.Failure == Failure, Q.Output == Output, Q.Failure == Failure, R.Output == Output, R.Failure == Failure, S.Output == Output, S.Failure == Failure, T.Output == Output, T.Failure == Failure {
        Publishers.MergeMany([eraseToAnyPublisher(), p.eraseToAnyPublisher(), q.eraseToAnyPublisher(), r.eraseToAnyPublisher(), s.eraseToAnyPublisher(), t.eraseToAnyPublisher()]).pipe
    }
    public func merge<P: Publisher, Q: Publisher, R: Publisher, S: Publisher, T: Publisher, U: Publisher>(with p: P, _ q: Q, _ r: R, _ s: S, _ t: T, _ u: U) -> _Pipe<Output, Failure>
        where P.Output == Output, P.Failure == Failure, Q.Output == Output, Q.Failure == Failure, R.Output == Output, R.Failure == Failure, S.Output == Output, S.Failure == Failure, T.Output == Output, T.Failure == Failure, U.Output == Output, U.Failure == Failure {
        Publishers.MergeMany([eraseToAnyPublisher(), p.eraseToAnyPublisher(), q.eraseToAnyPublisher(), r.eraseToAnyPublisher(), s.eraseToAnyPublisher(), t.eraseToAnyPublisher(), u.eraseToAnyPublisher()]).pipe
    }
    public func merge<P: Publisher, Q: Publisher, R: Publisher, S: Publisher, T: Publisher, U: Publisher, V: Publisher>(with p: P, _ q: Q, _ r: R, _ s: S, _ t: T, _ u: U, _ v: V) -> _Pipe<Output, Failure>
        where P.Output == Output, P.Failure == Failure, Q.Output == Output, Q.Failure == Failure, R.Output == Output, R.Failure == Failure, S.Output == Output, S.Failure == Failure, T.Output == Output, T.Failure == Failure, U.Output == Output, U.Failure == Failure, V.Output == Output, V.Failure == Failure {
        Publishers.MergeMany([eraseToAnyPublisher(), p.eraseToAnyPublisher(), q.eraseToAnyPublisher(), r.eraseToAnyPublisher(), s.eraseToAnyPublisher(), t.eraseToAnyPublisher(), u.eraseToAnyPublisher(), v.eraseToAnyPublisher()]).pipe
    }
    public func zip<P: Publisher>(_ other: P) -> _Pipe<(Output, P.Output), Failure> where P.Failure == Failure {
        _Pipe { receive, complete in
            // A finished side ends the stream once its waiting values are paired; a failure ends
            // it at once, cancelling the other side, with nothing after (#1033, #1034).
            let a = _State<[Output]>([]), b = _State<[P.Output]>([])
            let aDone = _State(false), bDone = _State(false)
            let ended = _State(false)
            let tokens = _State<[AnyCancellable]>([])
            @MainActor func end(_ completion: Subscribers.Completion<Failure>) {
                guard !ended.value else { return }
                ended.value = true
                a.value.removeAll(); b.value.removeAll()
                let all = tokens.value
                tokens.value = []
                all.forEach { $0.cancel() }
                complete(completion)
            }
            @MainActor func drain() {
                while !ended.value, !a.value.isEmpty, !b.value.isEmpty { receive((a.value.removeFirst(), b.value.removeFirst())) }
                if !ended.value, (aDone.value && a.value.isEmpty) || (bDone.value && b.value.isEmpty) { end(.finished) }
            }
            let x = self._subscribeOnMain({ if !ended.value { a.value.append($0); drain() } }) { completion in
                if case .failure = completion { end(completion) } else { aDone.value = true; drain() }
            }
            if ended.value { x.cancel() } else { tokens.value.append(x) }
            guard !ended.value else { return AnyCancellable {} }
            let y = other._subscribeOnMain({ if !ended.value { b.value.append($0); drain() } }) { completion in
                if case .failure = completion { end(completion) } else { bDone.value = true; drain() }
            }
            if ended.value { y.cancel() } else { tokens.value.append(y) }
            return AnyCancellable { ended.value = true; tokens.value.forEach { $0.cancel() }; tokens.value = [] }
        }
    }
    public func prepend(_ elements: Output...) -> _Pipe<Output, Failure> {
        nonisolated(unsafe) let elements = elements
        return _Pipe { receive, complete in
            MainActor.assumeIsolated { for element in elements { receive(element) } }
            return self._subscribeOnMain(receive, complete)
        }
    }
    public func append(_ elements: Output...) -> _Pipe<Output, Failure> {
        nonisolated(unsafe) let elements = elements
        return _Pipe { receive, complete in
            self._subscribeOnMain(receive) { completion in
                if case .finished = completion { for element in elements { receive(element) } }
                complete(completion)
            }
        }
    }

    // MARK: Time

    /// Delivers a value after `interval` of silence (the last one of a burst).
    public func debounce(for interval: Double, scheduler: Any? = nil, options: Any? = nil) -> _Pipe<Output, Failure> {
        _Pipe { receive, complete in
            let pending = _State<Task<Void, Never>?>(nil)
            let upstream = self._subscribeOnMain({ value in
                pending.value?.cancel()
                pending.value = Task { @MainActor in
                    try? await Task.sleep(nanoseconds: UInt64(Swift.max(0, interval) * 1_000_000_000))
                    if !Task.isCancelled { receive(value) }
                }
            }, { completion in pending.value?.cancel(); complete(completion) })
            return AnyCancellable { upstream.cancel(); pending.value?.cancel() }
        }
    }
    /// Delivers every value `interval` later.
    public func delay(for interval: Double, tolerance: Double? = nil, scheduler: Any? = nil, options: Any? = nil) -> _Pipe<Output, Failure> {
        _Pipe { receive, complete in
            let tasks = _State<[Task<Void, Never>]>([])
            let upstream = self._subscribeOnMain({ value in
                tasks.value.append(Task { @MainActor in
                    try? await Task.sleep(nanoseconds: UInt64(Swift.max(0, interval) * 1_000_000_000))
                    if !Task.isCancelled { receive(value) }
                })
            }, { completion in
                tasks.value.append(Task { @MainActor in
                    try? await Task.sleep(nanoseconds: UInt64(Swift.max(0, interval) * 1_000_000_000))
                    if !Task.isCancelled { complete(completion) }
                })
            })
            return AnyCancellable { upstream.cancel(); tasks.value.forEach { $0.cancel() } }
        }
    }
    /// Delivers at most one value per `interval` (the first or the latest of the window).
    public func throttle(for interval: Double, scheduler: Any? = nil, latest: Bool) -> _Pipe<Output, Failure> {
        _Pipe { receive, complete in
            let window = _State<(task: Task<Void, Never>, latest: Output?)?>(nil)
            let upstream = self._subscribeOnMain({ value in
                if let open = window.value {
                    if latest { window.value = (open.task, value) }
                    return
                }
                receive(value)
                window.value = (Task { @MainActor in
                    try? await Task.sleep(nanoseconds: UInt64(Swift.max(0, interval) * 1_000_000_000))
                    let held = window.value?.latest
                    window.value = nil
                    if !Task.isCancelled, let held { receive(held) }
                }, nil)
            }, complete)
            return AnyCancellable { upstream.cancel(); window.value?.task.cancel() }
        }
    }
    /// Fails with `error` (or finishes) when no value arrives within `interval`.
    public func timeout<E: Error>(_ interval: Double, scheduler: Any? = nil, options: Any? = nil, customError: (() -> E)? = nil) -> _Pipe<Output, E> where Failure == E {
        nonisolated(unsafe) let customError = customError
        return _Pipe { receive, complete in
            let timer = _State<Task<Void, Never>?>(nil)
            let upstream = _State<AnyCancellable?>(nil)
            let done = _State(false)
            @MainActor func arm() {
                timer.value?.cancel()
                timer.value = Task { @MainActor in
                    try? await Task.sleep(nanoseconds: UInt64(Swift.max(0, interval) * 1_000_000_000))
                    guard !Task.isCancelled, !done.value else { return }
                    done.value = true
                    upstream.value?.cancel()
                    if let customError { complete(.failure(customError())) } else { complete(.finished) }
                }
            }
            upstream.value = self._subscribeOnMain({ value in guard !done.value else { return }; receive(value); arm() },
                                             { completion in guard !done.value else { return }; done.value = true; timer.value?.cancel(); complete(completion) })
            MainActor.assumeIsolated { arm() }
            return AnyCancellable { upstream.value?.cancel(); timer.value?.cancel() }
        }
    }

    // MARK: Schedulers, sharing, side effects

    /// The values delivered on the main actor (every delivery already is).
    public func receive(on scheduler: Any, options: Any? = nil) -> Self { self }
    public func subscribe(on scheduler: Any, options: Any? = nil) -> Self { self }

    /// One upstream subscription shared by every subscriber, made on the first.
    public func share() -> _Pipe<Output, Failure> {
        let subject = PassthroughSubject<Output, Failure>()
        let upstream = _State<AnyCancellable?>(nil)
        let count = _State(0)
        let completed = _State(false)
        return _Pipe { receive, complete in
            let subscription = subject._subscribeOnMain(receive, complete)
            count.value += 1
            // Once the upstream has completed, a late subscriber hears only that, and the
            // upstream doesn't start again (#1039).
            if upstream.value == nil, !completed.value {
                upstream.value = self._subscribeOnMain({ subject.send($0) }, { completed.value = true; subject.send(completion: $0) })
            }
            return AnyCancellable {
                subscription.cancel()
                count.value -= 1
                if count.value == 0 { upstream.value?.cancel(); upstream.value = nil }
            }
        }
    }
    /// Runs the closures as the subscription's events happen, then passes each one on. The
    /// subscription handed to `receiveSubscription` cancels this one; the closure publishers
    /// deliver without counting demand, so `receiveRequest` hears one `.unlimited`, as a
    /// `sink`'s request would be.
    public func handleEvents(receiveSubscription: ((any Subscription) -> Void)? = nil,
                             receiveOutput: ((Output) -> Void)? = nil,
                             receiveCompletion: ((Subscribers.Completion<Failure>) -> Void)? = nil,
                             receiveCancel: (() -> Void)? = nil,
                             receiveRequest: ((Subscribers.Demand) -> Void)? = nil) -> Publishers.HandleEvents<Self> {
        Publishers.HandleEvents(upstream: self, receiveSubscription: receiveSubscription, receiveOutput: receiveOutput,
                                receiveCompletion: receiveCompletion, receiveCancel: receiveCancel, receiveRequest: receiveRequest)
    }
    public func print(_ prefix: String = "", to stream: Any? = nil) -> _Pipe<Output, Failure> {
        let label = prefix.isEmpty ? "" : prefix + ": "
        let events = handleEvents(receiveSubscription: { _ in Swift.print("\(label)receive subscription") },
                                  receiveOutput: { Swift.print("\(label)receive value: (\($0))") },
                                  receiveCompletion: { Swift.print("\(label)receive \($0)") },
                                  receiveCancel: { Swift.print("\(label)receive cancel") })
        return _Pipe(policy: _demandPolicy) { receive, complete in events._subscribeOnMain(receive, complete) }
    }
    /// Passes the values on until `other` publishes one, then finishes (`other` ending without a
    /// value changes nothing).
    public func prefix<P: Publisher>(untilOutputFrom other: P) -> Publishers.PrefixUntilOutput<Self, P> {
        Publishers.PrefixUntilOutput(upstream: self, other: other)
    }

    /// The values as an asynchronous sequence that ends by throwing the failure
    /// (`for try await value in publisher.values`).
    public var values: AsyncThrowingPublisher<Self> { AsyncThrowingPublisher(self) }

    /// What `values` iterates, with the publisher behind a closure the main actor runs.
    func _valuesFeed() -> _ValuesFeed<Output, Failure> {
        nonisolated(unsafe) let publisher = self
        return _ValuesFeed(policy: _demandPolicy) { receive, complete in publisher._subscribe(receive, complete) }
    }
}

extension Publisher where Failure == Never {
    /// The values as an asynchronous sequence that can't fail (`for await value in publisher.values`).
    public var values: AsyncPublisher<Self> { AsyncPublisher(self) }
}

/// A never-failing publisher's values as an asynchronous sequence (`Publisher.values`). Each
/// iterator subscribes once; ending the loop cancels the subscription.
public struct AsyncPublisher<P: Publisher>: AsyncSequence where P.Failure == Never {
    public typealias Element = P.Output
    public typealias Failure = Never
    let publisher: P
    public init(_ publisher: P) { self.publisher = publisher }

    public struct Iterator: AsyncIteratorProtocol {
        public typealias Element = P.Output
        public typealias Failure = Never
        let feed: _ValuesFeed<P.Output, P.Failure>
        public mutating func next() async -> P.Output? {
            switch await feed.next().step {
            case .value(let value): return value
            case .end: return nil
            }
        }
    }
    public func makeAsyncIterator() -> Iterator { Iterator(feed: publisher._valuesFeed()) }
}

/// A publisher's values as an asynchronous sequence that throws the publisher's failure
/// (`Publisher.values`).
public struct AsyncThrowingPublisher<P: Publisher>: AsyncSequence {
    public typealias Element = P.Output
    public typealias Failure = any Error
    let publisher: P
    public init(_ publisher: P) { self.publisher = publisher }

    public struct Iterator: AsyncIteratorProtocol {
        public typealias Element = P.Output
        public typealias Failure = any Error
        let feed: _ValuesFeed<P.Output, P.Failure>
        public mutating func next() async throws -> P.Output? {
            switch await feed.next().step {
            case .value(let value): return value
            case .end(.finished?), .end(nil): return nil
            case .end(.failure(let error)?): throw error
            }
        }
    }
    public func makeAsyncIterator() -> Iterator { Iterator(feed: publisher._valuesFeed()) }
}

/// What `Publisher.values` iterates: a subscriber that asks for one value each time the loop
/// asks for the next, as Combine's does. A subject's values sent while the loop isn't waiting
/// go by the subject's own rule for values nobody asked for (a `PassthroughSubject` drops them,
/// a `CurrentValueSubject` keeps the newest until a finish), and a sequence's are held (#1036).
/// It subscribes when the loop first asks; ending the loop or its task cancels it.
final class _ValuesFeed<Output, Failure: Error>: @unchecked Sendable {
    /// A value or the end, handed across to the loop's task.
    struct Next: @unchecked Sendable {
        enum Step {
            case value(Output)
            /// The completion, or nil when the task was cancelled.
            case end(Subscribers.Completion<Failure>?)
        }
        let step: Step
    }

    typealias Subscribe = @MainActor (@escaping @MainActor (Output) -> Void,
                                      @escaping @MainActor (Subscribers.Completion<Failure>) -> Void) -> AnyCancellable
    private let policy: _DemandPolicy
    private let subscribe: Subscribe
    private var bridge: _DemandBridge<Output, Failure>?
    private var waiting: CheckedContinuation<Next, Never>?
    private var delivered: [Output] = []
    private var completion: Subscribers.Completion<Failure>?
    private var over = false
    private var cancelled = false

    init(policy: _DemandPolicy, subscribe: @escaping Subscribe) {
        self.policy = policy
        self.subscribe = subscribe
    }

    deinit {
        // The loop may end on any thread; the subscription is cancelled on the main actor.
        guard let bridge else { return }
        Task { @MainActor in bridge.cancel() }
    }

    /// The next value or the end; the work is done on the main actor, where the publisher's
    /// state changes.
    func next() async -> Next {
        await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<Next, Never>) in
                Task { @MainActor in self.ask(continuation) }
            }
        } onCancel: {
            Task { @MainActor in self.cancelWaiting() }
        }
    }

    @MainActor private func ask(_ continuation: CheckedContinuation<Next, Never>) {
        if !delivered.isEmpty { return continuation.resume(returning: Next(step: .value(delivered.removeFirst()))) }
        if cancelled { return continuation.resume(returning: stop()) }
        if over { return continuation.resume(returning: Next(step: .end(completion))) }
        if bridge == nil {
            let bridge = _DemandBridge<Output, Failure>(
                policy: policy,
                receive: { [weak self] value in
                    nonisolated(unsafe) let value = value
                    MainActor.assumeIsolated { self?.deliver(value) }
                    return .none
                },
                complete: { [weak self] completion in
                    nonisolated(unsafe) let completion = completion
                    MainActor.assumeIsolated { self?.end(completion) }
                })
            self.bridge = bridge
            let subscribe = self.subscribe
            bridge.start { subscribe($0, $1) }
            // A finished subject tells a new subscriber at once.
            if over { return continuation.resume(returning: Next(step: .end(completion))) }
        }
        waiting = continuation
        bridge?.request(.max(1))
    }

    @MainActor private func cancelWaiting() {
        cancelled = true
        guard let waiting else { return }
        self.waiting = nil
        waiting.resume(returning: stop())
    }

    @MainActor private func deliver(_ value: Output) {
        if let waiting {
            self.waiting = nil
            waiting.resume(returning: Next(step: .value(value)))
        } else {
            delivered.append(value)
        }
    }

    @MainActor private func end(_ completion: Subscribers.Completion<Failure>) {
        self.completion = completion
        over = true
        bridge = nil
        if let waiting {
            self.waiting = nil
            waiting.resume(returning: Next(step: .end(completion)))
        }
    }

    @MainActor private func stop() -> Next {
        over = true
        completion = nil
        bridge?.cancel()
        bridge = nil
        return Next(step: .end(nil))
    }
}

// MARK: - Publishers

// Apple's names for the operators' publishers, each the pipe its operator returns here
// (TCA's `Effect.cancel(id:)` returns `Publishers.CompactMap<Just<Action?>, Action>`; EhPanda's retry
// helper returns `Publishers.Retry<Self>`).
extension Publishers {
    public typealias Map<Upstream: Publisher, Output> = _Pipe<Output, Upstream.Failure>
    public typealias TryMap<Upstream: Publisher, Output> = _Pipe<Output, any Error>
    public typealias CompactMap<Upstream: Publisher, Output> = _Pipe<Output, Upstream.Failure>
    public typealias Scan<Upstream: Publisher, Output> = _Pipe<Output, Upstream.Failure>
    public typealias Filter<Upstream: Publisher> = _Pipe<Upstream.Output, Upstream.Failure>
    public typealias RemoveDuplicates<Upstream: Publisher> = _Pipe<Upstream.Output, Upstream.Failure>
    public typealias DropFirst<Upstream: Publisher> = _Pipe<Upstream.Output, Upstream.Failure>
    public typealias Collect<Upstream: Publisher> = _Pipe<[Upstream.Output], Upstream.Failure>
    public typealias MapError<Upstream: Publisher, Failure: Error> = _Pipe<Upstream.Output, Failure>
    public typealias SetFailureType<Upstream: Publisher, Failure: Error> = _Pipe<Upstream.Output, Failure>
    public typealias ReplaceError<Upstream: Publisher> = _Pipe<Upstream.Output, Never>
    public typealias FlatMap<NewPublisher: Publisher, Upstream: Publisher> = _Pipe<NewPublisher.Output, Upstream.Failure>
    public typealias SwitchToLatest<P: Publisher, Upstream: Publisher> = _Pipe<P.Output, Upstream.Failure>
    public typealias Share<Upstream: Publisher> = _Pipe<Upstream.Output, Upstream.Failure>

    public typealias Retry<Upstream: Publisher> = _Pipe<Upstream.Output, Upstream.Failure>
    public typealias Catch<Upstream: Publisher, NewPublisher: Publisher> = _Pipe<Upstream.Output, NewPublisher.Failure>
    public typealias AssertNoFailure<Upstream: Publisher> = _Pipe<Upstream.Output, Never>
    public typealias ReplaceEmpty<Upstream: Publisher> = _Pipe<Upstream.Output, Upstream.Failure>
    public typealias First<Upstream: Publisher> = _Pipe<Upstream.Output, Upstream.Failure>
    public typealias FirstWhere<Upstream: Publisher> = _Pipe<Upstream.Output, Upstream.Failure>
    public typealias Last<Upstream: Publisher> = _Pipe<Upstream.Output, Upstream.Failure>
    public typealias DropWhile<Upstream: Publisher> = _Pipe<Upstream.Output, Upstream.Failure>
    public typealias PrefixWhile<Upstream: Publisher> = _Pipe<Upstream.Output, Upstream.Failure>
    public typealias Print<Upstream: Publisher> = _Pipe<Upstream.Output, Upstream.Failure>
    public typealias Decode<Upstream: Publisher, Output: Decodable, Coder: TopLevelDecoder> = _Pipe<Output, any Error>
    public typealias Encode<Upstream: Publisher, Coder: TopLevelEncoder> = _Pipe<Coder.Output, any Error>
    public typealias Debounce<Upstream: Publisher, Context: Scheduler> = _Pipe<Upstream.Output, Upstream.Failure>
    public typealias Delay<Upstream: Publisher, Context: Scheduler> = _Pipe<Upstream.Output, Upstream.Failure>
    public typealias Throttle<Upstream: Publisher, Context: Scheduler> = _Pipe<Upstream.Output, Upstream.Failure>
}


public enum Publishers {
    /// A publisher created by applying the merge function to two upstream publishers.
    public struct Merge<A: Publisher, B: Publisher>: Publisher where A.Output == B.Output, A.Failure == B.Failure {
        public typealias Output = A.Output
        public typealias Failure = A.Failure
        public let a: A
        public let b: B
        public init(_ a: A, _ b: B) { self.a = a; self.b = b }
        var pipe: _Pipe<Output, Failure> { MergeMany<AnyPublisher<Output, Failure>>([a.eraseToAnyPublisher(), b.eraseToAnyPublisher()]).pipe }
        @MainActor public func _subscribe(_ receive: @escaping @MainActor (Output) -> Void,
                                          _ complete: @escaping @MainActor (Subscribers.Completion<Failure>) -> Void) -> AnyCancellable {
            pipe.subscribe(receive, complete)
        }
    }

    /// A publisher created by applying the merge function to an arbitrary number of upstream publishers.
    public struct MergeMany<Upstream: Publisher>: Publisher {
        public typealias Output = Upstream.Output
        public typealias Failure = Upstream.Failure
        public let publishers: [Upstream]
        public init(_ upstream: Upstream...) { publishers = upstream }
        public init<S: Swift.Sequence>(_ upstream: S) where S.Element == Upstream { publishers = Array(upstream) }
        var pipe: _Pipe<Output, Failure> {
            let publishers = self.publishers
            return _Pipe { receive, complete in
                let remaining = _State(publishers.count)
                let ended = _State(false)
                let tokens = _State<[AnyCancellable]>([])
                // A failure cancels the other inputs before it is passed on, and nothing follows
                // it (#1034).
                @MainActor func stopAll() {
                    let all = tokens.value
                    tokens.value = []
                    all.forEach { $0.cancel() }
                }
                for publisher in publishers {
                    if ended.value { break }
                    let token = publisher._subscribeOnMain({ if !ended.value { receive($0) } }) { completion in
                        guard !ended.value else { return }
                        switch completion {
                        case .failure: ended.value = true; stopAll(); complete(completion)
                        case .finished: remaining.value -= 1; if remaining.value == 0 { ended.value = true; complete(.finished) }
                        }
                    }
                    if ended.value { token.cancel() } else { tokens.value.append(token) }
                }
                if publishers.isEmpty { MainActor.assumeIsolated { complete(.finished) } }
                return AnyCancellable { ended.value = true; tokens.value.forEach { $0.cancel() }; tokens.value = [] }
            }
        }
        @MainActor public func _subscribe(_ receive: @escaping @MainActor (Output) -> Void,
                                          _ complete: @escaping @MainActor (Subscribers.Completion<Failure>) -> Void) -> AnyCancellable {
            pipe.subscribe(receive, complete)
        }
    }

    /// A publisher that receives and combines the latest elements from two publishers.
    public struct CombineLatest<A: Publisher, B: Publisher>: Publisher where A.Failure == B.Failure {
        public typealias Output = (A.Output, B.Output)
        public typealias Failure = A.Failure
        public let a: A
        public let b: B
        public init(_ a: A, _ b: B) { self.a = a; self.b = b }
        var pipe: _Pipe<Output, Failure> {
            _Pipe { receive, complete in
                let latestA = _State<A.Output?>(nil), latestB = _State<B.Output?>(nil)
                let remaining = _State(2), ended = _State(false)
                let tokens = _State<[AnyCancellable]>([])
                @MainActor func emit() { if !ended.value, let x = latestA.value, let y = latestB.value { receive((x, y)) } }
                @MainActor func end(_ completion: Subscribers.Completion<Failure>) {
                    guard !ended.value else { return }
                    switch completion {
                    case .failure:
                        // The other input is cancelled before the failure is passed on (#1034).
                        ended.value = true
                        let all = tokens.value
                        tokens.value = []
                        all.forEach { $0.cancel() }
                        complete(completion)
                    case .finished: remaining.value -= 1; if remaining.value == 0 { ended.value = true; complete(.finished) }
                    }
                }
                let x = a._subscribeOnMain({ if !ended.value { latestA.value = $0; emit() } }, end)
                if ended.value { x.cancel(); return AnyCancellable {} }
                tokens.value.append(x)
                let y = b._subscribeOnMain({ if !ended.value { latestB.value = $0; emit() } }, end)
                if ended.value { y.cancel() } else { tokens.value.append(y) }
                return AnyCancellable { ended.value = true; tokens.value.forEach { $0.cancel() }; tokens.value = [] }
            }
        }
        @MainActor public func _subscribe(_ receive: @escaping @MainActor (Output) -> Void,
                                          _ complete: @escaping @MainActor (Subscribers.Completion<Failure>) -> Void) -> AnyCancellable {
            pipe.subscribe(receive, complete)
        }
    }

    /// A publisher that receives and combines the latest elements from three publishers.
    public struct CombineLatest3<A: Publisher, B: Publisher, C: Publisher>: Publisher
        where A.Failure == B.Failure, B.Failure == C.Failure {
        public typealias Output = (A.Output, B.Output, C.Output)
        public typealias Failure = A.Failure
        public let a: A
        public let b: B
        public let c: C
        public init(_ a: A, _ b: B, _ c: C) { self.a = a; self.b = b; self.c = c }
        var pipe: _Pipe<Output, Failure> { CombineLatest(CombineLatest(a, b), c).map { ($0.0.0, $0.0.1, $0.1) } }
        @MainActor public func _subscribe(_ receive: @escaping @MainActor (Output) -> Void,
                                          _ complete: @escaping @MainActor (Subscribers.Completion<Failure>) -> Void) -> AnyCancellable {
            pipe.subscribe(receive, complete)
        }
    }

    /// A publisher that receives and combines the latest elements from four publishers.
    public struct CombineLatest4<A: Publisher, B: Publisher, C: Publisher, D: Publisher>: Publisher
        where A.Failure == B.Failure, B.Failure == C.Failure, C.Failure == D.Failure {
        public typealias Output = (A.Output, B.Output, C.Output, D.Output)
        public typealias Failure = A.Failure
        public let a: A
        public let b: B
        public let c: C
        public let d: D
        public init(_ a: A, _ b: B, _ c: C, _ d: D) { self.a = a; self.b = b; self.c = c; self.d = d }
        var pipe: _Pipe<Output, Failure> {
            CombineLatest(CombineLatest(CombineLatest(a, b), c), d).map { ($0.0.0.0, $0.0.0.1, $0.0.1, $0.1) }
        }
        @MainActor public func _subscribe(_ receive: @escaping @MainActor (Output) -> Void,
                                          _ complete: @escaping @MainActor (Subscribers.Completion<Failure>) -> Void) -> AnyCancellable {
            pipe.subscribe(receive, complete)
        }
    }

    /// A publisher that pairs up elements from two publishers in order.
    public struct Zip<A: Publisher, B: Publisher>: Publisher where A.Failure == B.Failure {
        public typealias Output = (A.Output, B.Output)
        public typealias Failure = A.Failure
        public let a: A
        public let b: B
        public init(_ a: A, _ b: B) { self.a = a; self.b = b }
        @MainActor public func _subscribe(_ receive: @escaping @MainActor (Output) -> Void,
                                          _ complete: @escaping @MainActor (Subscribers.Completion<Failure>) -> Void) -> AnyCancellable {
            a.zip(b).subscribe(receive, complete)
        }
    }

    /// A publisher that groups elements from three publishers in order.
    public struct Zip3<A: Publisher, B: Publisher, C: Publisher>: Publisher
        where A.Failure == B.Failure, B.Failure == C.Failure {
        public typealias Output = (A.Output, B.Output, C.Output)
        public typealias Failure = A.Failure
        public let a: A
        public let b: B
        public let c: C
        public init(_ a: A, _ b: B, _ c: C) { self.a = a; self.b = b; self.c = c }
        @MainActor public func _subscribe(_ receive: @escaping @MainActor (Output) -> Void,
                                          _ complete: @escaping @MainActor (Subscribers.Completion<Failure>) -> Void) -> AnyCancellable {
            a.zip(b, c).subscribe(receive, complete)
        }
    }

    /// A publisher that groups elements from four publishers in order.
    public struct Zip4<A: Publisher, B: Publisher, C: Publisher, D: Publisher>: Publisher
        where A.Failure == B.Failure, B.Failure == C.Failure, C.Failure == D.Failure {
        public typealias Output = (A.Output, B.Output, C.Output, D.Output)
        public typealias Failure = A.Failure
        public let a: A
        public let b: B
        public let c: C
        public let d: D
        public init(_ a: A, _ b: B, _ c: C, _ d: D) { self.a = a; self.b = b; self.c = c; self.d = d }
        @MainActor public func _subscribe(_ receive: @escaping @MainActor (Output) -> Void,
                                          _ complete: @escaping @MainActor (Subscribers.Completion<Failure>) -> Void) -> AnyCancellable {
            a.zip(b, c, d).subscribe(receive, complete)
        }
    }

    /// A publisher created by applying the merge function to three upstream publishers.
    public struct Merge3<A: Publisher, B: Publisher, C: Publisher>: Publisher
        where A.Output == B.Output, B.Output == C.Output, A.Failure == B.Failure, B.Failure == C.Failure {
        public typealias Output = A.Output
        public typealias Failure = A.Failure
        public let a: A
        public let b: B
        public let c: C
        public init(_ a: A, _ b: B, _ c: C) { self.a = a; self.b = b; self.c = c }
        @MainActor public func _subscribe(_ receive: @escaping @MainActor (Output) -> Void,
                                          _ complete: @escaping @MainActor (Subscribers.Completion<Failure>) -> Void) -> AnyCancellable {
            a.merge(with: b, c).subscribe(receive, complete)
        }
    }

    /// A publisher created by applying the merge function to four upstream publishers.
    public struct Merge4<A: Publisher, B: Publisher, C: Publisher, D: Publisher>: Publisher
        where A.Output == B.Output, B.Output == C.Output, C.Output == D.Output,
              A.Failure == B.Failure, B.Failure == C.Failure, C.Failure == D.Failure {
        public typealias Output = A.Output
        public typealias Failure = A.Failure
        public let a: A
        public let b: B
        public let c: C
        public let d: D
        public init(_ a: A, _ b: B, _ c: C, _ d: D) { self.a = a; self.b = b; self.c = c; self.d = d }
        @MainActor public func _subscribe(_ receive: @escaping @MainActor (Output) -> Void,
                                          _ complete: @escaping @MainActor (Subscribers.Completion<Failure>) -> Void) -> AnyCancellable {
            a.merge(with: b, c, d).subscribe(receive, complete)
        }
    }

    /// A publisher created by applying the merge function to five upstream publishers.
    public struct Merge5<A: Publisher, B: Publisher, C: Publisher, D: Publisher, E: Publisher>: Publisher
        where A.Output == B.Output, B.Output == C.Output, C.Output == D.Output, D.Output == E.Output,
              A.Failure == B.Failure, B.Failure == C.Failure, C.Failure == D.Failure, D.Failure == E.Failure {
        public typealias Output = A.Output
        public typealias Failure = A.Failure
        public let a: A
        public let b: B
        public let c: C
        public let d: D
        public let e: E
        public init(_ a: A, _ b: B, _ c: C, _ d: D, _ e: E) { self.a = a; self.b = b; self.c = c; self.d = d; self.e = e }
        @MainActor public func _subscribe(_ receive: @escaping @MainActor (Output) -> Void,
                                          _ complete: @escaping @MainActor (Subscribers.Completion<Failure>) -> Void) -> AnyCancellable {
            a.merge(with: b, c, d, e).subscribe(receive, complete)
        }
    }

    /// A publisher created by applying the merge function to six upstream publishers.
    public struct Merge6<A: Publisher, B: Publisher, C: Publisher, D: Publisher, E: Publisher, F: Publisher>: Publisher
        where A.Output == B.Output, B.Output == C.Output, C.Output == D.Output, D.Output == E.Output, E.Output == F.Output,
              A.Failure == B.Failure, B.Failure == C.Failure, C.Failure == D.Failure, D.Failure == E.Failure, E.Failure == F.Failure {
        public typealias Output = A.Output
        public typealias Failure = A.Failure
        public let a: A
        public let b: B
        public let c: C
        public let d: D
        public let e: E
        public let f: F
        public init(_ a: A, _ b: B, _ c: C, _ d: D, _ e: E, _ f: F) { self.a = a; self.b = b; self.c = c; self.d = d; self.e = e; self.f = f }
        @MainActor public func _subscribe(_ receive: @escaping @MainActor (Output) -> Void,
                                          _ complete: @escaping @MainActor (Subscribers.Completion<Failure>) -> Void) -> AnyCancellable {
            a.merge(with: b, c, d, e, f).subscribe(receive, complete)
        }
    }

    /// A publisher created by applying the merge function to seven upstream publishers.
    public struct Merge7<A: Publisher, B: Publisher, C: Publisher, D: Publisher, E: Publisher, F: Publisher, G: Publisher>: Publisher
        where A.Output == B.Output, B.Output == C.Output, C.Output == D.Output, D.Output == E.Output, E.Output == F.Output, F.Output == G.Output,
              A.Failure == B.Failure, B.Failure == C.Failure, C.Failure == D.Failure, D.Failure == E.Failure, E.Failure == F.Failure, F.Failure == G.Failure {
        public typealias Output = A.Output
        public typealias Failure = A.Failure
        public let a: A
        public let b: B
        public let c: C
        public let d: D
        public let e: E
        public let f: F
        public let g: G
        public init(_ a: A, _ b: B, _ c: C, _ d: D, _ e: E, _ f: F, _ g: G) { self.a = a; self.b = b; self.c = c; self.d = d; self.e = e; self.f = f; self.g = g }
        @MainActor public func _subscribe(_ receive: @escaping @MainActor (Output) -> Void,
                                          _ complete: @escaping @MainActor (Subscribers.Completion<Failure>) -> Void) -> AnyCancellable {
            a.merge(with: b, c, d, e, f, g).subscribe(receive, complete)
        }
    }

    /// A publisher created by applying the merge function to eight upstream publishers.
    public struct Merge8<A: Publisher, B: Publisher, C: Publisher, D: Publisher, E: Publisher, F: Publisher, G: Publisher, H: Publisher>: Publisher
        where A.Output == B.Output, B.Output == C.Output, C.Output == D.Output, D.Output == E.Output, E.Output == F.Output, F.Output == G.Output, G.Output == H.Output,
              A.Failure == B.Failure, B.Failure == C.Failure, C.Failure == D.Failure, D.Failure == E.Failure, E.Failure == F.Failure, F.Failure == G.Failure, G.Failure == H.Failure {
        public typealias Output = A.Output
        public typealias Failure = A.Failure
        public let a: A
        public let b: B
        public let c: C
        public let d: D
        public let e: E
        public let f: F
        public let g: G
        public let h: H
        public init(_ a: A, _ b: B, _ c: C, _ d: D, _ e: E, _ f: F, _ g: G, _ h: H) { self.a = a; self.b = b; self.c = c; self.d = d; self.e = e; self.f = f; self.g = g; self.h = h }
        @MainActor public func _subscribe(_ receive: @escaping @MainActor (Output) -> Void,
                                          _ complete: @escaping @MainActor (Subscribers.Completion<Failure>) -> Void) -> AnyCancellable {
            a.merge(with: b, c, d, e, f, g, h).subscribe(receive, complete)
        }
    }

    /// A publisher that publishes a given sequence of elements.
    public struct Sequence<Elements: Swift.Sequence, Failure: Error>: Publisher {
        public typealias Output = Elements.Element
        public let sequence: Elements
        public init(sequence: Elements) { self.sequence = sequence }
        @MainActor public func _subscribe(_ receive: @escaping @MainActor (Output) -> Void,
                                          _ complete: @escaping @MainActor (Subscribers.Completion<Failure>) -> Void) -> AnyCancellable {
            // A downstream that has seen enough stops the loop through `_SynchronousSources`,
            // as its token doesn't exist yet (#1038).
            let stopped = _State(false)
            _SynchronousSources.running.append(stopped)
            defer { _SynchronousSources.running.removeLast() }
            for element in sequence {
                if stopped.value { break }
                receive(element)
            }
            if !stopped.value { complete(.finished) }
            return AnyCancellable { stopped.value = true }
        }
    }

    /// A publisher that emits all of one publisher's elements before those from another.
    public struct Concatenate<Prefix: Publisher, Suffix: Publisher>: Publisher
    where Prefix.Output == Suffix.Output, Prefix.Failure == Suffix.Failure {
        public typealias Output = Suffix.Output
        public typealias Failure = Suffix.Failure
        public let prefix: Prefix
        public let suffix: Suffix
        public init(prefix: Prefix, suffix: Suffix) { self.prefix = prefix; self.suffix = suffix }
        @MainActor public func _subscribe(_ receive: @escaping @MainActor (Output) -> Void,
                                          _ complete: @escaping @MainActor (Subscribers.Completion<Failure>) -> Void) -> AnyCancellable {
            let suffix = self.suffix
            let current = _State<AnyCancellable?>(nil)
            let cancelled = _State(false)
            // A suffix that publishes synchronously (a sequence) runs to its end before its token
            // exists, so a cancel from downstream mid-way is honoured by dropping what follows.
            let forward: @MainActor (Output) -> Void = { if !cancelled.value { receive($0) } }
            let finish: @MainActor (Subscribers.Completion<Failure>) -> Void = { if !cancelled.value { complete($0) } }
            let first = prefix._subscribeOnMain(forward) { completion in
                guard case .finished = completion else { return finish(completion) }
                guard !cancelled.value else { return }
                current.value = suffix._subscribeOnMain(forward, finish)
            }
            if current.value == nil { current.value = first }
            return AnyCancellable { cancelled.value = true; current.value?.cancel() }
        }
    }
}

extension Publisher {
    /// This publisher's elements, then the other's once this one finishes.
    public func append<P: Publisher>(_ publisher: P) -> Publishers.Concatenate<Self, P> where P.Output == Output, P.Failure == Failure {
        Publishers.Concatenate(prefix: self, suffix: publisher)
    }
    /// The other publisher's elements, then this one's once the other finishes.
    public func prepend<P: Publisher>(_ publisher: P) -> Publishers.Concatenate<P, Self> where P.Output == Output, P.Failure == Failure {
        Publishers.Concatenate(prefix: publisher, suffix: self)
    }
}

extension Sequence {
    /// A publisher of the sequence's elements.
    public var publisher: Publishers.Sequence<Self, Never> { Publishers.Sequence(sequence: self) }
}

/// A publisher that eventually produces a single value and then finishes or fails.
public final class Future<Output, Failure: Error>: Publisher, @unchecked Sendable {
    public typealias Promise = (Result<Output, Failure>) -> Void
    private var result: Result<Output, Failure>?
    private let subscribers = _Subscribers<Output, Failure>()

    public init(_ attemptToFulfill: @escaping (@escaping Promise) -> Void) {
        attemptToFulfill { [weak self] result in
            guard let self, self.result == nil else { return }
            self.result = result
            switch result {
            case .success(let value): self.subscribers.send(value); self.subscribers.send(completion: .finished)
            case .failure(let error): self.subscribers.send(completion: .failure(error))
            }
        }
    }

    @MainActor public func _subscribe(_ receive: @escaping @MainActor (Output) -> Void,
                                      _ complete: @escaping @MainActor (Subscribers.Completion<Failure>) -> Void) -> AnyCancellable {
        if let result {
            switch result {
            case .success(let value): receive(value); complete(.finished)
            case .failure(let error): complete(.failure(error))
            }
            return AnyCancellable {}
        }
        return subscribers.add(receive, complete)
    }
}

/// A publisher that awaits subscription before running the supplied closure to create a publisher for the new subscriber.
public struct Deferred<DeferredPublisher: Publisher>: Publisher {
    public typealias Output = DeferredPublisher.Output
    public typealias Failure = DeferredPublisher.Failure
    public let createPublisher: () -> DeferredPublisher
    public init(createPublisher: @escaping () -> DeferredPublisher) { self.createPublisher = createPublisher }
    @MainActor public func _subscribe(_ receive: @escaping @MainActor (Output) -> Void,
                                      _ complete: @escaping @MainActor (Subscribers.Completion<Failure>) -> Void) -> AnyCancellable {
        createPublisher()._subscribeOnMain(receive, complete)
    }
}

// MARK: - Top-level coders (decision 0021: `decode(type:decoder:)` on a publisher of data)

/// A type that defines methods for decoding (Combine's; `JSONDecoder` conforms).
public protocol TopLevelDecoder {
    associatedtype Input
    func decode<T: Decodable>(_ type: T.Type, from: Input) throws -> T
}

/// A type that defines methods for encoding (Combine's; `JSONEncoder` conforms).
public protocol TopLevelEncoder {
    associatedtype Output
    func encode<T: Encodable>(_ value: T) throws -> Output
}

extension JSONDecoder: TopLevelDecoder {}
extension JSONEncoder: TopLevelEncoder {}
