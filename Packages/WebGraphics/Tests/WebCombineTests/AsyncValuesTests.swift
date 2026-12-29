// `Publisher.values`: a never-failing publisher's values are an `AsyncPublisher` that loops with
// plain `for await` (EmojiText's timer loop), and any other's an `AsyncThrowingPublisher` that
// ends by throwing the failure.
import Testing
#if !canImport(Darwin)
import WebFoundation
#endif
@testable import WebCombine

private struct Boom: Error, Equatable {}

@MainActor @Suite struct AsyncValuesTests {
    @Test func aNeverFailingPublishersValuesLoopWithoutTry() async {
        let values: AsyncPublisher<AnyPublisher<Int, Never>> = [1, 2, 3].publisher.eraseToAnyPublisher().values
        var seen: [Int] = []
        for await value in values { seen.append(value) }
        #expect(seen == [1, 2, 3])
    }

    /// The loop asks for one value at a time, as Combine's does: a subject's second value, sent
    /// before the loop came back for it, is dropped as nobody asked for it (#1036).
    @Test func aSubjectsValuesEndWhenItFinishes() async {
        let subject = PassthroughSubject<String, Never>()
        let task = Task { @MainActor in
            var seen: [String] = []
            for await value in subject.values { seen.append(value) }
            return seen
        }
        for _ in 0..<50 { await Task.yield() }
        subject.send("a")
        subject.send("b")
        subject.send(completion: .finished)
        #expect(await task.value == ["a"])
    }

    @Test func aSubjectsValuesSentWhileNobodyWaitsAreDropped() async {
        let passthrough = PassthroughSubject<Int, Never>()
        var iterator = passthrough.values.makeAsyncIterator()
        passthrough.send(1)
        passthrough.send(2)
        passthrough.send(completion: .finished)
        #expect(await iterator.next() == nil)

        // A current value is there when the loop first asks; the newest value sent after it is
        // dropped by the finish, as Combine's subject drops it.
        let current = CurrentValueSubject<Int, Never>(0)
        var values = current.values.makeAsyncIterator()
        #expect(await values.next() == 0)
        current.send(1)
        current.send(2)
        current.send(completion: .finished)
        #expect(await values.next() == nil)
    }

    @Test func aSubjectsFailureDropsTheValueNobodyAskedFor() async {
        let current = CurrentValueSubject<Int, Boom>(0)
        var values = current.values.makeAsyncIterator()
        var seen: [Int] = []
        var thrown: (any Error)?
        do {
            if let first = try await values.next() { seen.append(first) }
            current.send(4)
            current.send(completion: .failure(Boom()))
            while let value = try await values.next() { seen.append(value) }
        } catch {
            thrown = error
        }
        #expect(seen == [0])
        #expect(thrown as? Boom == Boom())
    }

    @Test func aSequencesValuesAreHeldUntilAsked() async {
        var iterator = [5, 6, 7].publisher.values.makeAsyncIterator()
        var seen: [Int] = []
        while let value = await iterator.next() {
            seen.append(value)
            await Task.yield()
        }
        #expect(seen == [5, 6, 7])
    }

    @Test func aFailingPublishersValuesThrowTheFailure() async {
        let values: AsyncThrowingPublisher<AnyPublisher<Int, Boom>> = Fail<Int, Boom>(error: Boom()).eraseToAnyPublisher().values
        var thrown: (any Error)?
        do {
            for try await _ in values {}
        } catch {
            thrown = error
        }
        #expect(thrown as? Boom == Boom())
    }
}
