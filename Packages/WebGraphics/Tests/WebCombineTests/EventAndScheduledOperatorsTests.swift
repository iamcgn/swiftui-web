// `handleEvents` with Combine's closures and its `Publishers.HandleEvents` type,
// `prefix(untilOutputFrom:)`, and `delay`, `debounce` and `throttle` timed by a scheduler that
// the test advances by hand.
import Testing
#if !canImport(Darwin)
import WebFoundation
#endif
@testable import WebCombine

private struct Boom: Error {}

/// A point on the step scheduler's clock.
private struct Step: Strideable, Hashable {
    typealias Stride = ImmediateScheduler.SchedulerTimeType.Stride
    var count: Int
    func distance(to other: Step) -> Stride { Stride(other.count - count) }
    func advanced(by n: Stride) -> Step { Step(count: count + n.magnitude) }
    static func < (lhs: Step, rhs: Step) -> Bool { lhs.count < rhs.count }
}

/// A scheduler whose clock moves only when the test advances it; due actions run in time order.
private final class StepScheduler: Scheduler, @unchecked Sendable {
    typealias SchedulerTimeType = Step
    typealias SchedulerOptions = Never
    private(set) var now = Step(count: 0)
    var minimumTolerance: Step.Stride { .zero }
    private var queued: [(at: Step, order: Int, action: () -> Void)] = []
    private var made = 0

    func schedule(options: Never?, _ action: @escaping () -> Void) { enqueue(now, action) }
    func schedule(after date: Step, tolerance: Step.Stride, options: Never?, _ action: @escaping () -> Void) {
        enqueue(date, action)
    }
    func schedule(after date: Step, interval: Step.Stride, tolerance: Step.Stride, options: Never?,
                  _ action: @escaping () -> Void) -> any Cancellable {
        enqueue(date, action)
        return AnyCancellable {}
    }
    private func enqueue(_ date: Step, _ action: @escaping () -> Void) {
        made += 1
        queued.append((date, made, action))
    }
    func advance(by steps: Int) {
        let end = Step(count: now.count + steps)
        while let next = queued.filter({ $0.at <= end }).min(by: { ($0.at, $0.order) < ($1.at, $1.order) }) {
            queued.removeAll { $0.order == next.order }
            if now < next.at { now = next.at }
            next.action()
        }
        now = end
    }
}

@MainActor @Suite struct EventAndScheduledOperatorsTests {
    @Test func handleEventsHearsEachEventBeforeTheSubscriber() {
        var events: [String] = []
        let subject = PassthroughSubject<Int, Never>()
        let observed: Publishers.HandleEvents<PassthroughSubject<Int, Never>> = subject.handleEvents(
            receiveSubscription: { _ in events.append("subscription") },
            receiveOutput: { events.append("output \($0)") },
            receiveCompletion: { _ in events.append("completion") },
            receiveCancel: { events.append("cancel") },
            receiveRequest: { events.append("request \($0)") })
        let subscription = observed.sink { events.append("sink \($0)") }
        subject.send(1)
        subject.send(completion: .finished)
        subscription.cancel()
        #expect(events == ["subscription", "request unlimited", "output 1", "sink 1", "completion"])
    }

    @Test func theSubscriptionHandedToHandleEventsCancels() {
        var events: [String] = []
        var handed: (any Subscription)?
        let subject = PassthroughSubject<Int, Never>()
        let subscription = subject
            .handleEvents(receiveSubscription: { handed = $0 }, receiveCancel: { events.append("cancel") })
            .sink { events.append("sink \($0)") }
        subject.send(1)
        handed?.cancel()
        subject.send(2)
        #expect(events == ["sink 1", "cancel"])
        subscription.cancel()
        #expect(events == ["sink 1", "cancel"])
    }

    @Test func prefixUntilOutputIgnoresTheOthersEnd() {
        var values: [Int] = []
        var finished = false
        let subject = PassthroughSubject<Int, Never>()
        let stop = PassthroughSubject<Void, Never>()
        let prefixed: Publishers.PrefixUntilOutput<PassthroughSubject<Int, Never>, PassthroughSubject<Void, Never>> =
            subject.prefix(untilOutputFrom: stop)
        let subscription = prefixed.sink(receiveCompletion: { _ in finished = true }, receiveValue: { values.append($0) })
        subject.send(1)
        stop.send(completion: .finished)
        subject.send(2)
        #expect(values == [1, 2])
        #expect(!finished)
        subscription.cancel()
    }

    @Test func prefixUntilOutputStopsAtTheOthersValue() {
        var values: [Int] = []
        var finished = false
        let subject = PassthroughSubject<Int, Never>()
        let stop = PassthroughSubject<Void, Never>()
        let subscription = subject.prefix(untilOutputFrom: stop)
            .sink(receiveCompletion: { _ in finished = true }, receiveValue: { values.append($0) })
        subject.send(1)
        subject.send(2)
        stop.send(())
        subject.send(3)
        #expect(values == [1, 2])
        #expect(finished)
        subscription.cancel()
    }

    @Test func delayWaitsForTheSchedulersClock() {
        let scheduler = StepScheduler()
        var values: [Int] = []
        var finished = false
        let subject = PassthroughSubject<Int, Never>()
        let subscription = subject.delay(for: .seconds(2), scheduler: scheduler)
            .sink(receiveCompletion: { _ in finished = true }, receiveValue: { values.append($0) })
        subject.send(1)
        subject.send(completion: .finished)
        scheduler.advance(by: 1)
        #expect(values.isEmpty)
        #expect(!finished)
        scheduler.advance(by: 1)
        #expect(values == [1])
        #expect(finished)
        subscription.cancel()
    }

    @Test func debounceDeliversTheLastValueOfABurst() {
        let scheduler = StepScheduler()
        var values: [Int] = []
        let subject = PassthroughSubject<Int, Never>()
        let subscription = subject.debounce(for: .seconds(3), scheduler: scheduler).sink { values.append($0) }
        subject.send(1)
        scheduler.advance(by: 2)
        subject.send(2)
        scheduler.advance(by: 2)
        #expect(values.isEmpty)
        scheduler.advance(by: 1)
        #expect(values == [2])
        subject.send(3)
        subscription.cancel()
        scheduler.advance(by: 5)
        #expect(values == [2])
    }

    @Test func throttleDeliversTheFirstThenTheLatestOfTheWindow() {
        let scheduler = StepScheduler()
        var latest: [Int] = []
        var first: [Int] = []
        let subject = PassthroughSubject<Int, Never>()
        let keepingLatest = subject.throttle(for: .seconds(2), scheduler: scheduler, latest: true).sink { latest.append($0) }
        let keepingFirst = subject.throttle(for: .seconds(2), scheduler: scheduler, latest: false).sink { first.append($0) }
        subject.send(1)
        // Every delivery waits for the scheduler, the first one too.
        #expect(latest.isEmpty && first.isEmpty)
        subject.send(2)
        subject.send(3)
        scheduler.advance(by: 0)
        #expect(latest == [3] && first == [1])
        subject.send(4)
        subject.send(5)
        scheduler.advance(by: 1)
        #expect(latest == [3] && first == [1])
        scheduler.advance(by: 1)
        #expect(latest == [3, 5] && first == [1, 4])
        keepingLatest.cancel()
        keepingFirst.cancel()
    }

    /// Apple's order for a three-second throttle that keeps the first value: 1 at 0 goes out at
    /// 0, 2 at 1 goes out at 3, and 3 at 5 goes out at 6 (#1043).
    @Test func throttleKeepingTheFirstSpacesDeliveriesByTheInterval() {
        let scheduler = StepScheduler()
        var delivered: [(time: Int, value: Int)] = []
        let subject = PassthroughSubject<Int, Never>()
        let subscription = subject.throttle(for: .seconds(3), scheduler: scheduler, latest: false)
            .sink { delivered.append((scheduler.now.count, $0)) }
        subject.send(1)
        #expect(delivered.isEmpty)
        scheduler.advance(by: 1)
        subject.send(2)
        scheduler.advance(by: 4)
        subject.send(3)
        scheduler.advance(by: 3)
        #expect(delivered.map(\.time) == [0, 3, 6] && delivered.map(\.value) == [1, 2, 3])
        subscription.cancel()
    }

    @Test func nothingFollowsAThrottledStreamsCompletion() {
        let scheduler = StepScheduler()
        var events: [String] = []
        let subject = PassthroughSubject<Int, Never>()
        let subscription = subject.throttle(for: .seconds(2), scheduler: scheduler, latest: true)
            .sink(receiveCompletion: { _ in events.append("finished") }, receiveValue: { events.append("value \($0)") })
        subject.send(1)
        scheduler.advance(by: 0)
        subject.send(2)
        subject.send(completion: .finished)
        #expect(events == ["value 1", "finished"])
        scheduler.advance(by: 2)
        #expect(events == ["value 1", "finished"])
        subscription.cancel()
    }

    @Test func aNumberStillPicksTheSecondsForms() {
        let delayed: _Pipe<Int, Never> = Just(1).delay(for: 0.01, scheduler: StepScheduler())
        _ = delayed
    }

    @Test func plainClosuresFromNonisolatedCode() {
        let log = EventLog()
        let subject = PassthroughSubject<Int, Never>()
        var values: [Int] = []
        var finished = false
        let subscription = eventsPipeline(subject, log)
            .sink(receiveCompletion: { _ in finished = true }, receiveValue: { values.append($0) })
        subject.send(1)
        subject.send(-2)
        subject.send(3)
        subject.send(completion: .finished)
        #expect(values == [10, 30])
        #expect(finished)
        #expect(log.events == ["subscribed", "output 1", "output -2", "output 3", "finished"])
        subscription.cancel()
    }

    /// receive(on:) hands each value and the completion to the scheduler in order; timeout fails
    /// once the interval passes with no value; both name Combine's types.
    @Test func receiveOnAndTimeoutGoThroughTheScheduler() {
        let scheduler = StepScheduler()
        let subject = PassthroughSubject<Int, Never>()
        var events: [String] = []
        let delivered: Publishers.ReceiveOn<PassthroughSubject<Int, Never>, StepScheduler> = subject.receive(on: scheduler)
        let subscribed: Publishers.SubscribeOn<PassthroughSubject<Int, Never>, StepScheduler> = subject.subscribe(on: scheduler)
        let receiving = delivered.sink(receiveCompletion: { _ in events.append("finished") }, receiveValue: { events.append("\($0)") })
        let direct = subscribed.sink { events.append("direct \($0)") }
        subject.send(1)
        subject.send(2)
        subject.send(completion: .finished)
        #expect(events == ["direct 1", "direct 2"])
        scheduler.advance(by: 0)
        #expect(events == ["direct 1", "direct 2", "1", "2", "finished"])

        let values = PassthroughSubject<Int, Boom>()
        var outcome: [String] = []
        let timed: Publishers.Timeout<PassthroughSubject<Int, Boom>, StepScheduler> =
            values.timeout(.seconds(3), scheduler: scheduler, customError: { Boom() })
        let timing = timed.sink(receiveCompletion: { if case .failure = $0 { outcome.append("timed out") } },
                                receiveValue: { outcome.append("\($0)") })
        scheduler.advance(by: 2)
        values.send(7)
        scheduler.advance(by: 2)
        values.send(8)
        #expect(outcome == ["7", "8"])
        scheduler.advance(by: 3)
        values.send(9)
        #expect(outcome == ["7", "8", "timed out"])
        [receiving, direct, timing].forEach { $0.cancel() }
    }
}

/// State a nonisolated caller captures, as the Composable Architecture's test store does.
private final class EventLog {
    var events: [String] = []
}

/// Combine's operator closures are plain: nonisolated code hands them closures that capture
/// state that isn't `Sendable` (TCA's `TestStore` and its deprecated `receive(on:)` shims).
private func eventsPipeline(_ upstream: PassthroughSubject<Int, Never>, _ log: EventLog) -> AnyPublisher<Int, Never> {
    upstream
        .handleEvents(receiveSubscription: { _ in log.events.append("subscribed") },
                      receiveOutput: { log.events.append("output \($0)") },
                      receiveCompletion: { _ in log.events.append("finished") },
                      receiveCancel: { log.events.append("cancelled") })
        .filter { value in value > 0 && !log.events.isEmpty }
        .flatMap { value in Just(value).map { $0 * 10 } }
        .compactMap { value in log.events.isEmpty ? nil : value }
        .eraseToAnyPublisher()
}
