// The rest of Combine's operators (decision 0021, like Operators.swift): the reducing and
// matching ones (count, reduce, min, max, contains, allSatisfy, ignoreOutput, last(where:),
// output(at:), collect(_:)), the throwing forms of the filtering ones, tryCatch,
// drop(untilOutputFrom:), mapping several key paths, and buffer and breakpoint, which pass values
// through. Each is a `_Pipe`; one that has its answer before the upstream finishes (a match, a
// failed test, the value at an index) cancels the upstream and finishes.
import WebFoundation

/// What a stepping operator does with one upstream value.
enum _Step<T, E: Error> {
    /// Nothing yet.
    case skip
    case emit(T)
    /// Send the value, then finish and cancel the upstream.
    case emitAndFinish(T)
    /// Finish and cancel the upstream.
    case finish
    /// Fail and cancel the upstream.
    case fail(E)
}

/// One subscription's steps: what each value does, and what is sent when the upstream finishes.
struct _Stepper<Input, T, E: Error> {
    let step: (Input) -> _Step<T, E>
    var finish: () -> T? = { nil }
}

extension Publisher {
    /// A pipe that steps through the upstream's values with a stepper made for each
    /// subscription; an upstream failure arrives through `mapFailure`.
    func _stepping<T, E: Error>(mapFailure: @escaping (Failure) -> E,
                                _ make: @escaping () -> _Stepper<Output, T, E>) -> _Pipe<T, E> {
        nonisolated(unsafe) let make = make
        nonisolated(unsafe) let mapFailure = mapFailure
        return _Pipe { receive, complete in
            nonisolated(unsafe) let stepper = make()
            let done = _State(false)
            let upstream = _State<AnyCancellable?>(nil)
            let end: @MainActor (Subscribers.Completion<E>) -> Void = { completion in
                guard !done.value else { return }
                done.value = true
                upstream.value?.cancel()
                upstream.value = nil
                complete(completion)
            }
            upstream.value = self._subscribeOnMain({ value in
                guard !done.value else { return }
                switch stepper.step(value) {
                case .skip: break
                case .emit(let output): receive(output)
                case .emitAndFinish(let output):
                    receive(output)
                    end(.finished)
                case .finish: end(.finished)
                case .fail(let error): end(.failure(error))
                }
            }, { completion in
                guard !done.value else { return }
                done.value = true
                switch completion {
                case .finished:
                    if let last = stepper.finish() { receive(last) }
                    complete(.finished)
                case .failure(let error): complete(.failure(mapFailure(error)))
                }
            })
            // An upstream that ended while subscribing (a sequence) has nothing left to cancel later.
            if done.value { upstream.value?.cancel(); upstream.value = nil }
            return AnyCancellable {
                done.value = true
                upstream.value?.cancel()
                upstream.value = nil
            }
        }
    }

    /// Steps that keep the upstream's failure.
    func _stepping<T>(_ make: @escaping () -> _Stepper<Output, T, Failure>) -> _Pipe<T, Failure> {
        _stepping(mapFailure: { $0 }, make)
    }

    /// Steps that may throw: a thrown error fails the stream.
    func _tryStepping<T>(_ make: @escaping () -> _Stepper<Output, T, any Error>) -> _Pipe<T, any Error> {
        _stepping(mapFailure: { $0 }, make)
    }

    // MARK: Reducing

    /// How many values the upstream published, once it finishes.
    @_disfavoredOverload func count() -> _Pipe<Int, Failure> { reduce(0) { count, _ in count + 1 } }

    /// The values combined into one result, sent once the upstream finishes.
    @_disfavoredOverload func reduce<T>(_ initialResult: T, _ nextPartialResult: @escaping (T, Output) -> T) -> _Pipe<T, Failure> {
        nonisolated(unsafe) let initialResult = initialResult
        return _stepping {
            let result = _State(initialResult)
            return _Stepper(step: { result.value = nextPartialResult(result.value, $0); return .skip }, finish: { result.value })
        }
    }

    /// `reduce` with a combining closure that may throw, which fails the stream.
    @_disfavoredOverload func tryReduce<T>(_ initialResult: T, _ nextPartialResult: @escaping (T, Output) throws -> T) -> _Pipe<T, any Error> {
        nonisolated(unsafe) let initialResult = initialResult
        return _tryStepping {
            let result = _State(initialResult)
            return _Stepper(step: { value in
                do { result.value = try nextPartialResult(result.value, value) } catch { return .fail(error) }
                return .skip
            }, finish: { result.value })
        }
    }

    /// The smallest value, by `areInIncreasingOrder`, once the upstream finishes (the first of
    /// equal ones); nothing if it published none.
    @_disfavoredOverload func min(by areInIncreasingOrder: @escaping (Output, Output) -> Bool) -> _Pipe<Output, Failure> {
        _stepping {
            let kept = _State<Output?>(nil)
            return _Stepper(step: { value in
                if let current = kept.value, !areInIncreasingOrder(value, current) { return .skip }
                kept.value = value
                return .skip
            }, finish: { kept.value })
        }
    }

    /// The largest value, by `areInIncreasingOrder`, once the upstream finishes (the first of
    /// equal ones); nothing if it published none.
    @_disfavoredOverload func max(by areInIncreasingOrder: @escaping (Output, Output) -> Bool) -> _Pipe<Output, Failure> {
        _stepping {
            let kept = _State<Output?>(nil)
            return _Stepper(step: { value in
                if let current = kept.value, !areInIncreasingOrder(current, value) { return .skip }
                kept.value = value
                return .skip
            }, finish: { kept.value })
        }
    }

    @_disfavoredOverload func tryMin(by areInIncreasingOrder: @escaping (Output, Output) throws -> Bool) -> _Pipe<Output, any Error> {
        _tryStepping {
            let kept = _State<Output?>(nil)
            return _Stepper(step: { value in
                do {
                    if let current = kept.value, try !areInIncreasingOrder(value, current) { return .skip }
                } catch { return .fail(error) }
                kept.value = value
                return .skip
            }, finish: { kept.value })
        }
    }

    @_disfavoredOverload func tryMax(by areInIncreasingOrder: @escaping (Output, Output) throws -> Bool) -> _Pipe<Output, any Error> {
        _tryStepping {
            let kept = _State<Output?>(nil)
            return _Stepper(step: { value in
                do {
                    if let current = kept.value, try !areInIncreasingOrder(current, value) { return .skip }
                } catch { return .fail(error) }
                kept.value = value
                return .skip
            }, finish: { kept.value })
        }
    }

    // MARK: Matching

    /// True as soon as a value satisfies `predicate` (the upstream is cancelled), false if
    /// none did by the time it finishes.
    @_disfavoredOverload func contains(where predicate: @escaping (Output) -> Bool) -> _Pipe<Bool, Failure> {
        _stepping { _Stepper(step: { predicate($0) ? .emitAndFinish(true) : .skip }, finish: { false }) }
    }

    @_disfavoredOverload func tryContains(where predicate: @escaping (Output) throws -> Bool) -> _Pipe<Bool, any Error> {
        _tryStepping {
            _Stepper(step: { value in
                do { return try predicate(value) ? .emitAndFinish(true) : .skip } catch { return .fail(error) }
            }, finish: { false })
        }
    }

    /// False as soon as a value fails `predicate` (the upstream is cancelled), true if every
    /// value passed by the time it finishes.
    @_disfavoredOverload func allSatisfy(_ predicate: @escaping (Output) -> Bool) -> _Pipe<Bool, Failure> {
        _stepping { _Stepper(step: { predicate($0) ? .skip : .emitAndFinish(false) }, finish: { true }) }
    }

    @_disfavoredOverload func tryAllSatisfy(_ predicate: @escaping (Output) throws -> Bool) -> _Pipe<Bool, any Error> {
        _tryStepping {
            _Stepper(step: { value in
                do { return try predicate(value) ? .skip : .emitAndFinish(false) } catch { return .fail(error) }
            }, finish: { true })
        }
    }

    // MARK: Filtering

    /// None of the values, only how the upstream ends.
    @_disfavoredOverload func ignoreOutput() -> _Pipe<Never, Failure> {
        _stepping { _Stepper(step: { _ in .skip }) }
    }

    /// The last value that satisfies `predicate`, once the upstream finishes.
    @_disfavoredOverload func last(where predicate: @escaping (Output) -> Bool) -> _Pipe<Output, Failure> {
        _stepping {
            let kept = _State<Output?>(nil)
            return _Stepper(step: { if predicate($0) { kept.value = $0 }; return .skip }, finish: { kept.value })
        }
    }

    @_disfavoredOverload func tryLast(where predicate: @escaping (Output) throws -> Bool) -> _Pipe<Output, any Error> {
        _tryStepping {
            let kept = _State<Output?>(nil)
            return _Stepper(step: { value in
                do { if try predicate(value) { kept.value = value } } catch { return .fail(error) }
                return .skip
            }, finish: { kept.value })
        }
    }

    @_disfavoredOverload func tryFirst(where predicate: @escaping (Output) throws -> Bool) -> _Pipe<Output, any Error> {
        _tryStepping {
            _Stepper(step: { value in
                do { return try predicate(value) ? .emitAndFinish(value) : .skip } catch { return .fail(error) }
            })
        }
    }

    /// The value at `index` (counting from 0), then finished.
    public func output(at index: Int) -> _Pipe<Output, Failure> { output(in: index...index) }

    /// The values at the indices in `range` (counting from 0), finished after the last of them.
    public func output<R: RangeExpression>(in range: R) -> _Pipe<Output, Failure> where R.Bound == Int {
        let indices = range.relative(to: 0..<Int.max)
        return _stepping {
            let seen = _State(0)
            return _Stepper(step: { value in
                let index = seen.value
                seen.value += 1
                guard !indices.isEmpty else { return .finish }
                if index < indices.lowerBound { return .skip }
                return index == indices.upperBound - 1 ? .emitAndFinish(value) : .emit(value)
            })
        }
    }

    /// The values in arrays of `count`, and what's left when the upstream finishes; a failure
    /// drops the values waiting.
    @_disfavoredOverload func collect(_ count: Int) -> _Pipe<[Output], Failure> {
        _stepping {
            let waiting = _State<[Output]>([])
            return _Stepper(step: { value in
                waiting.value.append(value)
                guard waiting.value.count >= count else { return .skip }
                defer { waiting.value = [] }
                return .emit(waiting.value)
            }, finish: { waiting.value.isEmpty ? nil : waiting.value })
        }
    }

    @_disfavoredOverload func tryFilter(_ isIncluded: @escaping (Output) throws -> Bool) -> _Pipe<Output, any Error> {
        _tryStepping {
            _Stepper(step: { value in
                do { return try isIncluded(value) ? .emit(value) : .skip } catch { return .fail(error) }
            })
        }
    }

    @_disfavoredOverload func tryCompactMap<T>(_ transform: @escaping (Output) throws -> T?) -> _Pipe<T, any Error> {
        _tryStepping {
            _Stepper(step: { value in
                do {
                    guard let output = try transform(value) else { return .skip }
                    return .emit(output)
                } catch { return .fail(error) }
            })
        }
    }

    @_disfavoredOverload func tryScan<T>(_ initialResult: T, _ nextPartialResult: @escaping (T, Output) throws -> T) -> _Pipe<T, any Error> {
        nonisolated(unsafe) let initialResult = initialResult
        return _tryStepping {
            let result = _State(initialResult)
            return _Stepper(step: { value in
                do { result.value = try nextPartialResult(result.value, value) } catch { return .fail(error) }
                return .emit(result.value)
            })
        }
    }

    @_disfavoredOverload func tryRemoveDuplicates(by predicate: @escaping (Output, Output) throws -> Bool) -> _Pipe<Output, any Error> {
        _tryStepping {
            let last = _State<Output?>(nil)
            return _Stepper(step: { value in
                do {
                    if let previous = last.value, try predicate(previous, value) { return .skip }
                } catch { return .fail(error) }
                last.value = value
                return .emit(value)
            })
        }
    }

    @_disfavoredOverload func tryDrop(while predicate: @escaping (Output) throws -> Bool) -> _Pipe<Output, any Error> {
        _tryStepping {
            let dropping = _State(true)
            return _Stepper(step: { value in
                if dropping.value {
                    do { if try predicate(value) { return .skip } } catch { return .fail(error) }
                    dropping.value = false
                }
                return .emit(value)
            })
        }
    }

    @_disfavoredOverload func tryPrefix(while predicate: @escaping (Output) throws -> Bool) -> _Pipe<Output, any Error> {
        _tryStepping {
            _Stepper(step: { value in
                do { return try predicate(value) ? .emit(value) : .finish } catch { return .fail(error) }
            })
        }
    }

    /// Nothing until `publisher` publishes a value, then the upstream's values; a failure of
    /// either fails the stream.
    public func drop<P: Publisher>(untilOutputFrom publisher: P) -> _Pipe<Output, Failure> where P.Failure == Failure {
        _Pipe { receive, complete in
            let open = _State(false)
            let done = _State(false)
            let trigger = _State<AnyCancellable?>(nil)
            let upstream = _State<AnyCancellable?>(nil)
            let end: @MainActor (Subscribers.Completion<Failure>) -> Void = { completion in
                guard !done.value else { return }
                done.value = true
                trigger.value?.cancel()
                trigger.value = nil
                upstream.value?.cancel()
                upstream.value = nil
                complete(completion)
            }
            trigger.value = publisher._subscribeOnMain({ _ in
                open.value = true
                trigger.value?.cancel()
                trigger.value = nil
            }, { completion in
                if case .failure = completion { end(completion) }
            })
            if open.value || done.value { trigger.value?.cancel(); trigger.value = nil }
            upstream.value = self._subscribeOnMain({ value in
                if open.value && !done.value { receive(value) }
            }, { completion in end(completion) })
            if done.value { upstream.value?.cancel(); upstream.value = nil }
            return AnyCancellable {
                done.value = true
                trigger.value?.cancel()
                trigger.value = nil
                upstream.value?.cancel()
                upstream.value = nil
            }
        }
    }

    // MARK: Errors

    /// `catch` with a handler that may throw, which fails the stream with its error.
    @_disfavoredOverload func tryCatch<P: Publisher>(_ handler: @escaping (Failure) throws -> P) -> _Pipe<Output, any Error> where P.Output == Output {
        nonisolated(unsafe) let handler = handler
        return _Pipe { receive, complete in
            let fallback = _State<AnyCancellable?>(nil)
            let upstream = self._subscribeOnMain(receive) { completion in
                switch completion {
                case .finished: complete(.finished)
                case .failure(let error):
                    do {
                        fallback.value = try handler(error)._subscribeOnMain(receive) { inner in
                            switch inner {
                            case .finished: complete(.finished)
                            case .failure(let error): complete(.failure(error))
                            }
                        }
                    } catch {
                        complete(.failure(error))
                    }
                }
            }
            return AnyCancellable { upstream.cancel(); fallback.value?.cancel() }
        }
    }

    // MARK: Mapping key paths

    public func map<T0, T1>(_ keyPath0: KeyPath<Output, T0>, _ keyPath1: KeyPath<Output, T1>) -> _Pipe<(T0, T1), Failure> {
        nonisolated(unsafe) let keyPath0 = keyPath0
        nonisolated(unsafe) let keyPath1 = keyPath1
        return map { ($0[keyPath: keyPath0], $0[keyPath: keyPath1]) }
    }

    public func map<T0, T1, T2>(_ keyPath0: KeyPath<Output, T0>, _ keyPath1: KeyPath<Output, T1>,
                                _ keyPath2: KeyPath<Output, T2>) -> _Pipe<(T0, T1, T2), Failure> {
        nonisolated(unsafe) let keyPath0 = keyPath0
        nonisolated(unsafe) let keyPath1 = keyPath1
        nonisolated(unsafe) let keyPath2 = keyPath2
        return map { ($0[keyPath: keyPath0], $0[keyPath: keyPath1], $0[keyPath: keyPath2]) }
    }

    // MARK: Debugging and buffering

    /// Combine stops in the debugger when a closure returns true; a page has no debugger to
    /// stop in, so the values pass through.
    @_disfavoredOverload func breakpoint(receiveSubscription: ((any Subscription) -> Bool)? = nil,
                           receiveOutput: ((Output) -> Bool)? = nil,
                           receiveCompletion: ((Subscribers.Completion<Failure>) -> Bool)? = nil) -> _Pipe<Output, Failure> {
        _Pipe(policy: _demandPolicy) { receive, complete in self._subscribeOnMain(receive, complete) }
    }

    /// Combine stops in the debugger on a failure; here the failure passes through.
    @_disfavoredOverload func breakpointOnError() -> _Pipe<Output, Failure> { breakpoint() }

    /// Values the downstream hasn't asked for yet are kept for it, as a buffer keeps them;
    /// `size` and `whenFull` are not enforced (values arrive as they are published).
    public func buffer(size: Int, prefetch: Publishers.PrefetchStrategy, whenFull: Publishers.BufferingStrategy<Failure>) -> _Pipe<Output, Failure> {
        _Pipe(policy: .hold) { receive, complete in self._subscribeOnMain(receive, complete) }
    }
}

extension Publisher where Output: Comparable {
    /// The smallest value once the upstream finishes.
    @_disfavoredOverload func min() -> _Pipe<Output, Failure> { min(by: <) }
    /// The largest value once the upstream finishes.
    @_disfavoredOverload func max() -> _Pipe<Output, Failure> { max(by: <) }
}

extension Publisher where Output: Equatable {
    /// True as soon as the upstream publishes `output`, false if it finishes without.
    @_disfavoredOverload func contains(_ output: Output) -> _Pipe<Bool, Failure> {
        nonisolated(unsafe) let output = output
        return contains { $0 == output }
    }
}

extension Publishers {
    /// When a buffer fetches values from its upstream.
    public enum PrefetchStrategy: Equatable, Hashable, Sendable {
        case keepFull
        case byRequest
    }

    /// What a full buffer does with another value.
    public enum BufferingStrategy<Failure: Error> {
        case dropNewest
        case dropOldest
        case customError(() -> Failure)
    }

    public typealias Count<Upstream: Publisher> = _Pipe<Int, Upstream.Failure>
    public typealias Reduce<Upstream: Publisher, Output> = _Pipe<Output, Upstream.Failure>
    public typealias TryReduce<Upstream: Publisher, Output> = _Pipe<Output, any Error>
    public typealias Comparison<Upstream: Publisher> = _Pipe<Upstream.Output, Upstream.Failure>
    public typealias TryComparison<Upstream: Publisher> = _Pipe<Upstream.Output, any Error>
    public typealias Contains<Upstream: Publisher> = _Pipe<Bool, Upstream.Failure>
    public typealias ContainsWhere<Upstream: Publisher> = _Pipe<Bool, Upstream.Failure>
    public typealias TryContainsWhere<Upstream: Publisher> = _Pipe<Bool, any Error>
    public typealias AllSatisfy<Upstream: Publisher> = _Pipe<Bool, Upstream.Failure>
    public typealias TryAllSatisfy<Upstream: Publisher> = _Pipe<Bool, any Error>
    public typealias IgnoreOutput<Upstream: Publisher> = _Pipe<Never, Upstream.Failure>
    public typealias LastWhere<Upstream: Publisher> = _Pipe<Upstream.Output, Upstream.Failure>
    public typealias TryLastWhere<Upstream: Publisher> = _Pipe<Upstream.Output, any Error>
    public typealias TryFirstWhere<Upstream: Publisher> = _Pipe<Upstream.Output, any Error>
    public typealias CollectByCount<Upstream: Publisher> = _Pipe<[Upstream.Output], Upstream.Failure>
    public typealias TryFilter<Upstream: Publisher> = _Pipe<Upstream.Output, any Error>
    public typealias TryCompactMap<Upstream: Publisher, Output> = _Pipe<Output, any Error>
    public typealias TryScan<Upstream: Publisher, Output> = _Pipe<Output, any Error>
    public typealias TryRemoveDuplicates<Upstream: Publisher> = _Pipe<Upstream.Output, any Error>
    public typealias TryDropWhile<Upstream: Publisher> = _Pipe<Upstream.Output, any Error>
    public typealias TryPrefixWhile<Upstream: Publisher> = _Pipe<Upstream.Output, any Error>
    public typealias TryCatch<Upstream: Publisher, NewPublisher: Publisher> = _Pipe<Upstream.Output, any Error>
    public typealias DropUntilOutput<Upstream: Publisher, Other: Publisher> = _Pipe<Upstream.Output, Upstream.Failure>
    public typealias Drop<Upstream: Publisher> = _Pipe<Upstream.Output, Upstream.Failure>
    public typealias MapKeyPath<Upstream: Publisher, Output> = _Pipe<Output, Upstream.Failure>
    public typealias MapKeyPath2<Upstream: Publisher, Output0, Output1> = _Pipe<(Output0, Output1), Upstream.Failure>
    public typealias MapKeyPath3<Upstream: Publisher, Output0, Output1, Output2> = _Pipe<(Output0, Output1, Output2), Upstream.Failure>
    public typealias Breakpoint<Upstream: Publisher> = _Pipe<Upstream.Output, Upstream.Failure>
    public typealias Buffer<Upstream: Publisher> = _Pipe<Upstream.Output, Upstream.Failure>
    public typealias ReceiveOn<Upstream: Publisher, Context: Scheduler> = Upstream
    public typealias SubscribeOn<Upstream: Publisher, Context: Scheduler> = Upstream
    public typealias Timeout<Upstream: Publisher, Context: Scheduler> = _Pipe<Upstream.Output, Upstream.Failure>
}
