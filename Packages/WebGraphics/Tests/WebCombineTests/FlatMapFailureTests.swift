// `flatMap` across failure types: a never-failing upstream takes the inner publishers'
// failure, never-failing inner publishers take the upstream's, and both never failing
// stays `Never`, as Combine's four overloads do.
import Testing
#if !canImport(Darwin)
import WebFoundation
#endif
@testable import WebCombine

private struct Boom: Error, Equatable {}

@MainActor @Suite struct FlatMapFailureTests {
    @Test func aNeverFailingUpstreamTakesTheInnerFailure() {
        var values: [Int] = []
        var failure: Boom?
        let pipe: _Pipe<Int, Boom> = [1, 2].publisher
            .flatMap { value -> AnyPublisher<Int, Boom> in
                value == 2 ? Fail(error: Boom()).eraseToAnyPublisher() : Just(value * 10).setFailureType(to: Boom.self).eraseToAnyPublisher()
            }
        let subscription = pipe.sink(receiveCompletion: { if case .failure(let error) = $0 { failure = error } },
                                     receiveValue: { values.append($0) })
        #expect(values == [10])
        #expect(failure == Boom())
        subscription.cancel()
    }

    @Test func neverFailingInnerPublishersTakeTheUpstreamFailure() {
        var values: [Int] = []
        let pipe: _Pipe<Int, Boom> = [3, 4].publisher.setFailureType(to: Boom.self)
            .flatMap { Just($0 + 1) }
        let subscription = pipe.sink(receiveCompletion: { _ in }, receiveValue: { values.append($0) })
        #expect(values == [4, 5])
        subscription.cancel()
    }

    @Test func bothNeverFailingStaysNever() {
        var values: [Int] = []
        let pipe: _Pipe<Int, Never> = Just(2).flatMap { Just($0 * 3) }
        let subscription = pipe.sink { values.append($0) }
        #expect(values == [6])
        subscription.cancel()
    }

    @Test func matchingFailuresUseTheSameFailure() {
        var values: [Int] = []
        let pipe: _Pipe<Int, Boom> = Just(1).setFailureType(to: Boom.self)
            .flatMap { Just($0 + 7).setFailureType(to: Boom.self) }
        let subscription = pipe.sink(receiveCompletion: { _ in }, receiveValue: { values.append($0) })
        #expect(values == [8])
        subscription.cancel()
    }
}
