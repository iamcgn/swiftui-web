// What Apple's Combine delivers around completion, failure and cancellation, from the reviewer
// reports #1031 to #1034 and #1038 to #1042: retry after a synchronous failure, switchToLatest
// and zip finishing after their pending values, merge and combineLatest cancelling the other
// input, prefix stopping a sequence, share after completion, and the subjects.
import Testing
#if !canImport(Darwin)
import WebFoundation
#endif
@testable import WebCombine

@MainActor @Suite struct CompletionOrderTests {
    enum Oops: Error { case failed }
    static func label(_ completion: Subscribers.Completion<Oops>) -> String {
        if case .finished = completion { return "end" }
        return "error"
    }

    /// #1031: the second attempt's subscription is kept, so its values arrive.
    @Test func retryKeepsTheAttemptAfterASynchronousFailure() {
        let live = PassthroughSubject<Int, Oops>()
        var attempts = 0
        var events: [String] = []
        let subscription = Deferred { () -> AnyPublisher<Int, Oops> in
            attempts += 1
            return attempts == 1 ? Fail(error: Oops.failed).eraseToAnyPublisher() : live.eraseToAnyPublisher()
        }
        .retry(1)
        .sink(receiveCompletion: { _ in events.append("end") }, receiveValue: { events.append("live \($0)") })
        live.send(7)
        live.send(completion: .finished)
        #expect(attempts == 2 && events == ["live 7", "end"])
        subscription.cancel()
    }

    /// #1032: the outer stream's finish waits for the inner one it is on, and a failure ends it.
    @Test func switchToLatestFinishesAfterItsInner() {
        let outer = PassthroughSubject<PassthroughSubject<Int, Oops>, Oops>()
        let a = PassthroughSubject<Int, Oops>(), b = PassthroughSubject<Int, Oops>()
        var events: [String] = []
        let subscription = outer.switchToLatest()
            .sink(receiveCompletion: { events.append(Self.label($0)) }, receiveValue: { events.append("\($0)") })
        outer.send(a)
        outer.send(b)
        a.send(1)
        outer.send(completion: .finished)
        b.send(3)
        #expect(events == ["3"])
        b.send(completion: .finished)
        #expect(events == ["3", "end"])
        subscription.cancel()

        var failing: [String] = []
        let second = PassthroughSubject<PassthroughSubject<Int, Oops>, Oops>()
        let c = PassthroughSubject<Int, Oops>(), d = PassthroughSubject<Int, Oops>()
        let other = second.switchToLatest()
            .sink(receiveCompletion: { failing.append(Self.label($0)) }, receiveValue: { failing.append("\($0)") })
        second.send(c)
        c.send(completion: .failure(.failed))
        second.send(d)
        d.send(9)
        second.send(completion: .finished)
        #expect(failing == ["error"])
        other.cancel()
    }

    /// #1033: a finished side's waiting values are paired before the finish; a failure ends it.
    @Test func zipPairsWhatWaitsBeforeFinishing() {
        let a = PassthroughSubject<Int, Oops>(), b = PassthroughSubject<Int, Oops>()
        var events: [String] = []
        let subscription = a.zip(b)
            .sink(receiveCompletion: { events.append(Self.label($0)) }, receiveValue: { events.append("(\($0.0),\($0.1))") })
        a.send(1); b.send(10)
        a.send(2); a.send(3)
        a.send(completion: .finished)
        #expect(events == ["(1,10)"])
        b.send(20); b.send(30)
        #expect(events == ["(1,10)", "(2,20)", "(3,30)", "end"])
        subscription.cancel()

        let c = PassthroughSubject<Int, Oops>(), d = PassthroughSubject<Int, Oops>()
        var failing: [String] = []
        let other = c.zip(d)
            .sink(receiveCompletion: { failing.append(Self.label($0)) }, receiveValue: { failing.append("(\($0.0),\($0.1))") })
        c.send(1); d.send(10)
        c.send(2); c.send(3)
        c.send(completion: .failure(.failed))
        d.send(20); d.send(30)
        #expect(failing == ["(1,10)", "error"])
        other.cancel()
    }

    /// #1034: a failure cancels the other input before it is passed on, and nothing follows.
    @Test func aFailureCancelsTheOtherInput() {
        for operatorName in ["merge", "combineLatest", "zip"] {
            let a = PassthroughSubject<Int, Oops>(), b = PassthroughSubject<Int, Oops>()
            var events: [String] = []
            let observed = b.handleEvents(receiveCancel: { events.append("cancel b") })
            let combined: AnyPublisher<Int, Oops>
            switch operatorName {
            case "merge": combined = a.merge(with: observed).eraseToAnyPublisher()
            case "combineLatest": combined = a.combineLatest(observed).map { $0 + $1 }.eraseToAnyPublisher()
            default: combined = a.zip(observed).map { $0 + $1 }.eraseToAnyPublisher()
            }
            let subscription = combined.sink(receiveCompletion: { _ in events.append("error") }, receiveValue: { events.append("\($0)") })
            a.send(1)
            b.send(3)
            a.send(completion: .failure(.failed))
            b.send(9)
            let expected = operatorName == "merge" ? ["1", "3", "cancel b", "error"] : ["4", "cancel b", "error"]
            #expect(events == expected, "\(operatorName)")
            subscription.cancel()
        }
    }

    /// #1038: prefix stops a sequence publisher once it has its values.
    @Test func prefixStopsASynchronousUpstream() {
        for limit in [1, 2] {
            var events: [String] = []
            let subscription = [1, 2, 3, 4].publisher
                .handleEvents(receiveOutput: { events.append("up \($0)") }, receiveCompletion: { _ in events.append("up end") })
                .prefix(limit)
                .sink(receiveCompletion: { _ in events.append("end") }, receiveValue: { events.append("value \($0)") })
            let expected = (1...limit).flatMap { ["up \($0)", "value \($0)"] } + ["end"]
            #expect(events.filter { $0 != "up cancel" } == expected, "\(limit)")
            subscription.cancel()
        }
        var all: [Int] = []
        let whole = [1, 2, 3].publisher.prefix(5).sink { all.append($0) }
        #expect(all == [1, 2, 3])
        whole.cancel()
        var leading: [Int] = []
        var produced = 0
        let whileSmall = [1, 2, 3, 4].publisher.handleEvents(receiveOutput: { _ in produced += 1 })
            .prefix(while: { $0 < 2 }).sink { leading.append($0) }
        #expect(leading == [1] && produced == 2)
        whileSmall.cancel()
    }

    /// #1039: a late subscriber to a completed share hears the completion, and the upstream
    /// doesn't start again.
    @Test func aCompletedShareDoesNotRestart() {
        var starts = 0
        let shared = Deferred { () -> Just<Int> in starts += 1; return Just(1) }.share()
        var events: [String] = []
        let first = shared.sink(receiveCompletion: { _ in events.append("first end") }, receiveValue: { events.append("first \($0)") })
        first.cancel()
        let late = shared.sink(receiveCompletion: { _ in events.append("late end") }, receiveValue: { events.append("late \($0)") })
        #expect(starts == 1 && events == ["first 1", "first end", "late end"])
        late.cancel()
    }

    /// #1040: a value written while the current one is heard reaches the subscriber too.
    @Test func aWriteDuringTheFirstValueIsHeard() {
        let subject = CurrentValueSubject<Int, Never>(0)
        var heard: [Int] = []
        let subscription = subject.sink { value in
            heard.append(value)
            if value == 0 { subject.value = 1 }
        }
        subject.value = 2
        #expect(heard == [0, 1, 2])
        subscription.cancel()

        final class Model: ObservableObject {
            @Published var value = 0
        }
        let model = Model()
        var published: [Int] = []
        let watching = model.$value.sink { value in
            published.append(value)
            if value == 0 { model.value = 1 }
        }
        model.value = 2
        #expect(published == [0, 1, 2])
        watching.cancel()
    }

    /// #1041: after completion, send changes nothing; assigning the value still does.
    @Test func sendAfterCompletionKeepsTheValue() {
        let subject = CurrentValueSubject<Int, Never>(1)
        subject.send(2)
        subject.send(completion: .finished)
        var stored: [Int] = []
        subject.send(3); stored.append(subject.value)
        subject.value = 4; stored.append(subject.value)
        subject.send(5); stored.append(subject.value)
        #expect(stored == [2, 4, 4])
    }

    /// #1042: a kept `$property` doesn't keep its object, and still publishes its last value.
    @Test func aKeptProjectionReleasesItsObject() {
        final class Model: ObservableObject {
            @Published var value = 0
        }
        var model: Model? = Model()
        weak let weakModel = model
        let projection = model!.$value
        model!.value = 41
        model = nil
        #expect(weakModel == nil)
        var heard: [Int] = []
        let subscription = projection.sink { heard.append($0) }
        #expect(heard == [41])
        subscription.cancel()
    }
}
