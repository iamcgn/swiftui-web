// Combine's reducing and matching operators, the throwing forms of the filtering ones,
// tryCatch, drop(untilOutputFrom:), key-path maps, and buffer and breakpoint passing values
// through. One that has its answer early cancels its upstream.
import Testing
#if !canImport(Darwin)
import WebFoundation
#endif
@testable import WebCombine

private struct Boom: Error, Equatable {}

@MainActor private final class Collected<T> {
    var values: [T] = []
    var finished = 0
    var failure: (any Error)?
    var token: AnyCancellable?
}

@MainActor private func collect<P: Publisher>(_ publisher: P) -> Collected<P.Output> {
    let collected = Collected<P.Output>()
    collected.token = publisher.sink(receiveCompletion: { completion in
        switch completion {
        case .finished: collected.finished += 1
        case .failure(let error): collected.failure = error
        }
    }, receiveValue: { collected.values.append($0) })
    return collected
}

private struct Point { var x: Int; var y: Int; var z: Int }

@MainActor @Suite struct ReducingOperatorTests {
    @Test func reducingOperatorsAnswerWhenTheUpstreamFinishes() {
        let numbers = [3, 1, 4, 1, 5].publisher
        #expect(collect(numbers.count()).values == [5])
        #expect(collect(numbers.reduce(0, +)).values == [14])
        #expect(collect(numbers.min()).values == [1] && collect(numbers.max()).values == [5])
        #expect(collect(numbers.min(by: >)).values == [5])
        #expect(collect(numbers.last(where: { $0 < 4 })).values == [1])
        #expect(collect(numbers.collect(2)).values == [[3, 1], [4, 1], [5]])
        let ignored = collect(numbers.ignoreOutput())
        #expect(ignored.values.isEmpty && ignored.finished == 1)
        // Nothing published: no minimum, a count of 0.
        #expect(collect(Empty<Int, Never>().min()).values.isEmpty)
        #expect(collect(Empty<Int, Never>().count()).values == [0])
        // A subject only answers once it finishes.
        let subject = PassthroughSubject<Int, Never>()
        let counted = collect(subject.count())
        subject.send(1)
        subject.send(2)
        #expect(counted.values.isEmpty)
        subject.send(completion: .finished)
        #expect(counted.values == [2] && counted.finished == 1)
    }

    @Test func matchingOperatorsAnswerEarlyAndCancelTheUpstream() {
        let subject = PassthroughSubject<Int, Never>()
        var cancelled = false
        let watched = subject.handleEvents(receiveCancel: { cancelled = true })
        let found = collect(watched.contains(2))
        subject.send(1)
        #expect(found.values.isEmpty)
        subject.send(2)
        #expect(found.values == [true] && found.finished == 1 && cancelled)
        #expect(collect([1, 3].publisher.contains(2)).values == [false])
        #expect(collect([2, 4, 5, 6].publisher.allSatisfy { $0.isMultiple(of: 2) }).values == [false])
        #expect(collect([2, 4].publisher.allSatisfy { $0.isMultiple(of: 2) }).values == [true])
        #expect(collect([5, 6, 7, 8].publisher.output(at: 2)).values == [7])
        #expect(collect([5, 6, 7, 8, 9].publisher.output(in: 1..<3)).values == [6, 7])
        #expect(collect([5, 6, 7].publisher.output(in: 1...)).values == [6, 7])
    }

    @Test func throwingFormsFailWithTheThrownError() {
        let numbers = [1, 2, 3, 4].publisher
        let filtered = collect(numbers.tryFilter { value in
            if value == 3 { throw Boom() }
            return value.isMultiple(of: 2)
        })
        #expect(filtered.values == [2] && filtered.failure is Boom && filtered.finished == 0)
        #expect(collect(numbers.tryCompactMap { $0 == 2 ? nil : $0 * 10 }).values == [10, 30, 40])
        #expect(collect(numbers.tryScan(0) { $0 + $1 }).values == [1, 3, 6, 10])
        #expect(collect([1, 1, 2, 2, 1].publisher.tryRemoveDuplicates(by: ==)).values == [1, 2, 1])
        #expect(collect(numbers.tryDrop(while: { $0 < 3 })).values == [3, 4])
        #expect(collect(numbers.tryPrefix(while: { $0 < 3 })).values == [1, 2])
        #expect(collect(numbers.tryFirst(where: { $0 > 2 })).values == [3])
        #expect(collect(numbers.tryLast(where: { $0 < 3 })).values == [2])
        #expect(collect(numbers.tryContains(where: { $0 == 4 })).values == [true])
        #expect(collect(numbers.tryAllSatisfy { $0 > 0 }).values == [true])
        #expect(collect(numbers.tryReduce(1, *)).values == [24])
        #expect(collect(numbers.tryMin(by: <)).values == [1] && collect(numbers.tryMax(by: <)).values == [4])
        let failedReduce = collect(numbers.tryReduce(0) { total, value in
            if value == 2 { throw Boom() }
            return total + value
        })
        #expect(failedReduce.values.isEmpty && failedReduce.failure is Boom)
    }

    @Test func tryCatchRecoversOrFailsWithTheHandlersError() {
        let failing = Fail<Int, Boom>(error: Boom())
        #expect(collect(failing.tryCatch { _ in Just(7) }).values == [7])
        let rethrown = collect(failing.tryCatch { _ -> Just<Int> in throw Boom() })
        #expect(rethrown.values.isEmpty && rethrown.failure is Boom)
    }

    @Test func dropUntilOutputWaitsForTheOtherPublisher() {
        let values = PassthroughSubject<Int, Never>()
        let gate = PassthroughSubject<Void, Never>()
        let opened = collect(values.drop(untilOutputFrom: gate))
        values.send(1)
        gate.send(())
        values.send(2)
        values.send(completion: .finished)
        #expect(opened.values == [2] && opened.finished == 1)
    }

    @Test func keyPathMapsAndPassThroughOperators() {
        let point = Just(Point(x: 1, y: 2, z: 3))
        let pairs = collect(point.map(\.x, \.y))
        #expect(pairs.values.count == 1 && pairs.values[0] == (1, 2))
        let triples = collect(point.map(\.x, \.y, \.z))
        #expect(triples.values.count == 1 && triples.values[0] == (1, 2, 3))
        #expect(collect([1, 2].publisher.breakpoint(receiveOutput: { _ in true })).values == [1, 2])
        #expect(collect([1, 2].publisher.breakpointOnError()).values == [1, 2])
        #expect(collect([1, 2].publisher.buffer(size: 1, prefetch: .byRequest, whenFull: .dropOldest)).values == [1, 2])
        // The operator types are the names SwiftUI's apps spell.
        let _: Publishers.Count<Publishers.Sequence<[Int], Never>> = [1].publisher.count()
        let _: Publishers.TryFilter<Just<Int>> = Just(1).tryFilter { _ in true }
        let _: Publishers.MapKeyPath2<Just<Point>, Int, Int> = point.map(\.x, \.y)
        let _: Publishers.ReceiveOn<Just<Int>, ImmediateScheduler> = Just(1).receive(on: ImmediateScheduler.shared)
    }
}
