// The operators return Combine's own types, so a chain's type can be written out, as code that
// stores or returns one does, and the values flow as before.
import Testing
#if !canImport(Darwin)
import WebFoundation
#endif
@testable import WebCombine

private struct Boom: Error, Equatable {}

@MainActor @Suite struct NamedOperatorTests {
    @Test func aWrittenOutChainDeliversItsValues() {
        let subject = PassthroughSubject<Int, Never>()
        let chain: Publishers.RemoveDuplicates<Publishers.Filter<Publishers.Map<PassthroughSubject<Int, Never>, Int>>> =
            subject.map { $0 * 2 }.filter { $0 > 2 }.removeDuplicates()
        var values: [Int] = []
        let subscription = chain.sink { values.append($0) }
        for value in [1, 2, 2, 3] { subject.send(value) }
        #expect(values == [4, 6])
        #expect(chain.upstream.upstream.upstream === subject)
        subscription.cancel()
    }

    // A map after a map is one Map over the first upstream (#1455), as are filters and compact maps.
    @Test func compositionsKeepTheFirstUpstream() {
        let subject = PassthroughSubject<Int, Never>()
        let mapped: Publishers.Map<PassthroughSubject<Int, Never>, String> = subject.map { $0 + 1 }.map { String($0) }
        let filtered: Publishers.Filter<PassthroughSubject<Int, Never>> = subject.filter { $0 > 1 }.filter { $0 < 4 }
        let compact: Publishers.CompactMap<PassthroughSubject<Int, Never>, Int> = subject.compactMap { $0 % 2 == 0 ? $0 : nil }.map { $0 * 10 }
        let tried: Publishers.TryMap<PassthroughSubject<Int, Never>, Int> = subject.map { $0 }.tryMap { value -> Int in
            if value == 3 { throw Boom() }
            return value
        }
        var strings: [String] = [], kept: [Int] = [], tens: [Int] = [], triedValues: [Int] = []
        var failed = false
        let subscriptions = [
            mapped.sink { strings.append($0) },
            filtered.sink { kept.append($0) },
            compact.sink { tens.append($0) },
            tried.sink(receiveCompletion: { if case .failure = $0 { failed = true } }, receiveValue: { triedValues.append($0) }),
        ]
        for value in [1, 2, 3, 4] { subject.send(value) }
        #expect(strings == ["2", "3", "4", "5"])
        #expect(kept == [2, 3])
        #expect(tens == [20, 40])
        #expect(triedValues == [1, 2] && failed)
        #expect(mapped.upstream === subject && filtered.upstream === subject && compact.upstream === subject)
        subscriptions.forEach { $0.cancel() }
    }

    @Test func reducingOperatorsNameTheirTypes() {
        let numbers = [3, 1, 2].publisher
        var results: [String] = []
        let count: Publishers.Count<Publishers.Sequence<[Int], Never>> = numbers.count()
        let total: Publishers.Reduce<Publishers.Sequence<[Int], Never>, Int> = numbers.reduce(0, +)
        let largest: Publishers.Comparison<Publishers.Sequence<[Int], Never>> = numbers.max()
        let smallest: Publishers.Comparison<Publishers.Sequence<[Int], Never>> = numbers.min()
        let all: Publishers.Collect<Publishers.Sequence<[Int], Never>> = numbers.collect()
        let pairs: Publishers.CollectByCount<Publishers.Sequence<[Int], Never>> = numbers.collect(2)
        let hasTwo: Publishers.Contains<Publishers.Sequence<[Int], Never>> = numbers.contains(2)
        let positive: Publishers.AllSatisfy<Publishers.Sequence<[Int], Never>> = numbers.allSatisfy { $0 > 0 }
        var subscriptions = Set<AnyCancellable>()
        count.sink { results.append("count \($0)") }.store(in: &subscriptions)
        total.sink { results.append("total \($0)") }.store(in: &subscriptions)
        largest.sink { results.append("max \($0)") }.store(in: &subscriptions)
        smallest.sink { results.append("min \($0)") }.store(in: &subscriptions)
        all.sink { results.append("all \($0)") }.store(in: &subscriptions)
        pairs.sink { results.append("pair \($0)") }.store(in: &subscriptions)
        hasTwo.sink { results.append("contains \($0)") }.store(in: &subscriptions)
        positive.sink { results.append("positive \($0)") }.store(in: &subscriptions)
        #expect(results == ["count 3", "total 6", "max 3", "min 1", "all [3, 1, 2]", "pair [3, 1]", "pair [2]",
                            "contains true", "positive true"])
    }

    @Test func failureOperatorsNameTheirTypes() {
        let failing = Fail<Int, Boom>(error: Boom())
        var values: [Int] = []
        let replaced: Publishers.ReplaceError<Fail<Int, Boom>> = failing.replaceError(with: 7)
        let caught: Publishers.Catch<Fail<Int, Boom>, Just<Int>> = failing.catch { _ in Just(8) }
        let mapped: Publishers.MapError<Fail<Int, Boom>, any Error> = failing.mapError { $0 as any Error }
        let retried: Publishers.Retry<Publishers.Catch<Fail<Int, Boom>, Just<Int>>> = caught.retry(2)
        let typed: Publishers.SetFailureType<Just<Int>, Boom> = Just(9).setFailureType(to: Boom.self)
        var subscriptions = Set<AnyCancellable>()
        replaced.sink { values.append($0) }.store(in: &subscriptions)
        caught.sink { values.append($0) }.store(in: &subscriptions)
        retried.sink { values.append($0) }.store(in: &subscriptions)
        typed.sink(receiveCompletion: { _ in }, receiveValue: { values.append($0) }).store(in: &subscriptions)
        var failed = false
        mapped.sink(receiveCompletion: { if case .failure = $0 { failed = true } }, receiveValue: { _ in }).store(in: &subscriptions)
        #expect(values == [7, 8, 8, 9])
        #expect(failed)
    }

    @Test func transformingOperatorsNameTheirTypes() {
        let names = ["a", "", "b"].publisher
        var values: [String] = []
        var subscriptions = Set<AnyCancellable>()
        let counted: Publishers.Map<Publishers.Sequence<[String], Never>, Int> = names.map { $0.count }
        let kept: Publishers.CompactMap<Publishers.Sequence<[String], Never>, String> = names.compactMap { $0.isEmpty ? nil : $0.uppercased() }
        let joined: Publishers.Scan<Publishers.Sequence<[String], Never>, String> = names.scan("") { $0 + $1 }
        let firstEmpty: Publishers.FirstWhere<Publishers.Sequence<[String], Never>> = names.first { $0.isEmpty }
        let dropped: Publishers.Drop<Publishers.Sequence<[String], Never>> = names.dropFirst()
        let lengths: Publishers.MapKeyPath<Publishers.Sequence<[String], Never>, Int> = names.map(\.count)
        let shared: Publishers.Share<Publishers.Sequence<[String], Never>> = names.share()
        let flattened: Publishers.FlatMap<Just<String>, Publishers.Sequence<[String], Never>> = names.flatMap { Just($0 + "!") }
        counted.sink { values.append("count \($0)") }.store(in: &subscriptions)
        kept.sink { values.append("kept \($0)") }.store(in: &subscriptions)
        joined.last().sink { values.append("joined \($0)") }.store(in: &subscriptions)
        firstEmpty.sink { values.append("first empty \($0.isEmpty)") }.store(in: &subscriptions)
        dropped.collect().sink { values.append("dropped \($0)") }.store(in: &subscriptions)
        lengths.collect().sink { values.append("lengths \($0)") }.store(in: &subscriptions)
        shared.collect().sink { values.append("shared \($0)") }.store(in: &subscriptions)
        flattened.collect().sink { values.append("flat \($0)") }.store(in: &subscriptions)
        #expect(values == ["count 1", "count 0", "count 1", "kept A", "kept B", "joined ab", "first empty true",
                           "dropped [\"\", \"b\"]", "lengths [1, 0, 1]", "shared [\"a\", \"\", \"b\"]", "flat [\"a!\", \"!\", \"b!\"]"])
        let again = shared
        #expect(again == shared)
    }

    @Test func aMappedSubjectStillDropsWhatNobodyAskedFor() {
        // The named Map carries its subject's policy, as the closure pipe did.
        let subject = PassthroughSubject<Int, Never>()
        #expect(subject.map { $0 }._demandPolicy == subject._demandPolicy)
        #expect(subject.removeDuplicates()._demandPolicy == .hold)
    }

    private func typeName<T>(_ value: T) -> String { String(describing: T.self) }

    /// A literal interval with a scheduler, as apps write it, gives Apple's named types too.
    @Test func literalIntervalsWithASchedulerGiveTheNamedTypes() {
        typealias Ints = PassthroughSubject<Int, Never>
        let subject = Ints()
        let scheduler = ImmediateScheduler.shared
        #expect(typeName(subject.debounce(for: 0.5, scheduler: scheduler)) == String(describing: Publishers.Debounce<Ints, ImmediateScheduler>.self))
        #expect(typeName(subject.delay(for: 1, scheduler: scheduler)) == String(describing: Publishers.Delay<Ints, ImmediateScheduler>.self))
        #expect(typeName(subject.throttle(for: 0.25, scheduler: scheduler, latest: false)) == String(describing: Publishers.Throttle<Ints, ImmediateScheduler>.self))
        #expect(typeName(subject.timeout(2, scheduler: scheduler)) == String(describing: Publishers.Timeout<Ints, ImmediateScheduler>.self))
    }

    /// The timed and positional operators name their types too, with Apple's properties.
    @Test func timedAndPositionalOperatorsNameTheirTypes() {
        typealias Ints = PassthroughSubject<Int, Never>
        let subject = Ints()
        let gate = PassthroughSubject<Void, Never>()
        let scheduler = ImmediateScheduler.shared
        let delayed: Publishers.Delay<Ints, ImmediateScheduler> = subject.delay(for: .zero, scheduler: scheduler)
        let debounced: Publishers.Debounce<Ints, ImmediateScheduler> = subject.debounce(for: .zero, scheduler: scheduler)
        let throttled: Publishers.Throttle<Ints, ImmediateScheduler> = subject.throttle(for: .zero, scheduler: scheduler, latest: true)
        let measured: Publishers.MeasureInterval<Ints, ImmediateScheduler> = subject.measureInterval(using: scheduler)
        let grouped: Publishers.CollectByTime<Ints, ImmediateScheduler> = subject.collect(.byTimeOrCount(scheduler, .zero, 2))
        let second: Publishers.Output<Ints> = subject.output(at: 1)
        let middle: Publishers.Output<Ints> = subject.output(in: 1..<3)
        let buffered: Publishers.Buffer<Ints> = subject.buffer(size: 2, prefetch: .byRequest, whenFull: .dropOldest)
        let gated: Publishers.DropUntilOutput<Ints, PassthroughSubject<Void, Never>> = subject.drop(untilOutputFrom: gate)
        #expect(second.range == 1..<2 && middle.range == 1..<3 && buffered.size == 2 && throttled.latest)
        #expect(delayed.upstream === subject && debounced.upstream === subject && measured.upstream === subject && grouped.upstream === subject)
        var seen: [String: [Int]] = [:]
        let subscriptions = [
            delayed.sink { seen["delay", default: []].append($0) },
            second.sink { seen["second", default: []].append($0) },
            middle.sink { seen["middle", default: []].append($0) },
            buffered.sink { seen["buffer", default: []].append($0) },
            gated.sink { seen["gated", default: []].append($0) },
        ]
        subject.send(1)
        gate.send()
        for value in [2, 3, 4] { subject.send(value) }
        #expect(seen["delay"] == [1, 2, 3, 4] && seen["buffer"] == [1, 2, 3, 4])
        #expect(seen["second"] == [2] && seen["middle"] == [2, 3] && seen["gated"] == [2, 3, 4])
        subscriptions.forEach { $0.cancel() }
    }

    /// Merging, combining and zipping publishers, and prefix(_:), give Combine's types.
    @Test func combiningOperatorsNameTheirTypes() {
        typealias Ints = PassthroughSubject<Int, Never>
        let a = Ints(), b = Ints(), c = Ints()
        let merged: Publishers.Merge<Ints, Ints> = a.merge(with: b)
        let merged3: Publishers.Merge3<Ints, Ints, Ints> = a.merge(with: b, c)
        let latest: Publishers.CombineLatest<Ints, Ints> = a.combineLatest(b)
        let summed: Publishers.Map<Publishers.CombineLatest<Ints, Ints>, Int> = a.combineLatest(b) { $0 + $1 }
        let zipped3: Publishers.Zip3<Ints, Ints, Ints> = a.zip(b, c)
        let products: Publishers.Map<Publishers.Zip<Ints, Ints>, Int> = a.zip(b) { $0 * $1 }
        let firstTwo: Publishers.Output<Ints> = a.prefix(2)
        #expect(merged.a === a && merged3.c === c && latest.b === b && firstTwo.range == 0..<2)
        var seen: [String: [String]] = [:]
        let subscriptions = [
            merged.sink { seen["merge", default: []].append("\($0)") },
            merged3.sink { seen["merge3", default: []].append("\($0)") },
            summed.sink { seen["sum", default: []].append("\($0)") },
            zipped3.sink { seen["zip3", default: []].append("\($0.0)\($0.1)\($0.2)") },
            products.sink { seen["product", default: []].append("\($0)") },
            firstTwo.sink { seen["prefix", default: []].append("\($0)") },
        ]
        a.send(1)
        b.send(2)
        c.send(3)
        a.send(4)
        #expect(seen["merge"] == ["1", "2", "4"] && seen["merge3"] == ["1", "2", "3", "4"])
        #expect(seen["sum"] == ["3", "6"] && seen["product"] == ["2"] && seen["zip3"] == ["123"] && seen["prefix"] == ["1", "4"])
        subscriptions.forEach { $0.cancel() }
    }
}
