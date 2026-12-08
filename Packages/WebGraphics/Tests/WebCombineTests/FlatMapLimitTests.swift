// `flatMap(maxPublishers:)`: no more than the limit of inner publishers run at once, the next
// upstream value starts when one finishes, and the stream finishes only after the upstream and
// every inner publisher have (Combine's documented behaviour; issue #646).
import Testing
#if !canImport(Darwin)
import WebFoundation
#endif
@testable import WebCombine

private struct TestError: Error, Equatable {}

@MainActor @Suite struct FlatMapLimitTests {
    @Test func oneAtATimeStartsTheNextWhenTheFirstFinishes() {
        let subjects = [PassthroughSubject<Int, TestError>(), PassthroughSubject<Int, TestError>()]
        var started: [Int] = []
        var values: [Int] = []
        var finished = false
        let pipe = [0, 1].publisher.setFailureType(to: TestError.self)
            .flatMap(maxPublishers: .max(1)) { index -> AnyPublisher<Int, TestError> in
                started.append(index)
                return subjects[index].eraseToAnyPublisher()
            }
        let subscription = pipe.sink(receiveCompletion: { if case .finished = $0 { finished = true } },
                                     receiveValue: { values.append($0) })
        #expect(started == [0])
        subjects[0].send(10)
        subjects[1].send(99)
        #expect(values == [10])
        subjects[0].send(completion: .finished)
        #expect(started == [0, 1])
        #expect(!finished)
        subjects[1].send(20)
        subjects[1].send(completion: .finished)
        #expect(values == [10, 20])
        #expect(finished)
        subscription.cancel()
    }

    @Test func aNeverFailingUpstreamHonoursTheLimitToo() {
        let subjects = [PassthroughSubject<Int, TestError>(), PassthroughSubject<Int, TestError>(), PassthroughSubject<Int, TestError>()]
        var started: [Int] = []
        let pipe: _Pipe<Int, TestError> = [0, 1, 2].publisher
            .flatMap(maxPublishers: .max(2)) { index -> AnyPublisher<Int, TestError> in
                started.append(index)
                return subjects[index].eraseToAnyPublisher()
            }
        let subscription = pipe.sink(receiveCompletion: { _ in }, receiveValue: { _ in })
        #expect(started == [0, 1])
        subjects[1].send(completion: .finished)
        #expect(started == [0, 1, 2])
        subscription.cancel()
    }

    @Test func unlimitedWaitsForTheInnerPublishersBeforeFinishing() {
        let inner = PassthroughSubject<Int, Never>()
        var values: [Int] = []
        var finished = false
        let subscription = Just(1).flatMap { _ in inner }
            .sink(receiveCompletion: { _ in finished = true }, receiveValue: { values.append($0) })
        #expect(!finished)
        inner.send(5)
        inner.send(completion: .finished)
        #expect(values == [5])
        #expect(finished)
        subscription.cancel()
    }

    @Test func aSubjectsValuesSentWhileFullAreDropped() {
        let upstream = PassthroughSubject<Int, Never>()
        let inners = [PassthroughSubject<Int, Never>(), PassthroughSubject<Int, Never>(), PassthroughSubject<Int, Never>()]
        var started: [Int] = []
        let subscription = upstream.flatMap(maxPublishers: .max(1)) { index -> PassthroughSubject<Int, Never> in
            started.append(index)
            return inners[index]
        }.sink { _ in }
        upstream.send(0)
        upstream.send(1)
        #expect(started == [0])
        inners[0].send(completion: .finished)
        #expect(started == [0])
        upstream.send(2)
        #expect(started == [0, 2])
        subscription.cancel()
    }

    @Test func anInnerFailureEndsTheStreamAndCancelsTheRest() {
        let subjects = [PassthroughSubject<Int, TestError>(), PassthroughSubject<Int, TestError>()]
        var failure: TestError?
        var values: [Int] = []
        let subscription = [0, 1].publisher.setFailureType(to: TestError.self)
            .flatMap { subjects[$0] }
            .sink(receiveCompletion: { if case .failure(let error) = $0 { failure = error } },
                  receiveValue: { values.append($0) })
        subjects[0].send(completion: .failure(TestError()))
        subjects[1].send(7)
        #expect(failure == TestError())
        #expect(values.isEmpty)
        subscription.cancel()
    }
}
