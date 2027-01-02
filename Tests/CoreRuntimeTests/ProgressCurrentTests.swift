// A current progress and its implicit children. The same test runs natively against
// Foundation's Progress and on wasm against WebFoundation's, so both must agree.
import Foundation
import Testing
#if os(WASI)
import WebFoundation
#endif

@Suite(.serialized) struct ProgressCurrentTests {
    @Test func aCurrentProgressAdoptsTheNextProgressMade() {
        let parent = Progress(totalUnitCount: 10)
        parent.becomeCurrent(withPendingUnitCount: 4)
        #expect(Progress.current() === parent)
        let child = Progress(totalUnitCount: 2)
        parent.resignCurrent()
        #expect(Progress.current() == nil)
        child.completedUnitCount = 1
        #expect(abs(parent.fractionCompleted - 0.2) < 1e-9)
        child.completedUnitCount = 2
        #expect(parent.completedUnitCount == 4 && abs(parent.fractionCompleted - 0.4) < 1e-9)
    }

    @Test func pendingUnitsNoChildTookCompleteWhenTheProgressResigns() {
        let parent = Progress(totalUnitCount: 10)
        parent.becomeCurrent(withPendingUnitCount: 3)
        parent.resignCurrent()
        #expect(parent.completedUnitCount == 3)
        // A discrete progress is nobody's child, so the units still complete at the resign.
        parent.becomeCurrent(withPendingUnitCount: 3)
        let discrete = Progress.discreteProgress(totalUnitCount: 1)
        discrete.completedUnitCount = 1
        parent.resignCurrent()
        #expect(parent.completedUnitCount == 6)
    }

    // Linux's Foundation has no performAsCurrent.
    #if os(WASI) || canImport(Darwin)
    @Test func performAsCurrentGivesTheUnitsToWhatTheWorkMakes() {
        let outer = Progress(totalUnitCount: 1)
        let made = outer.performAsCurrent(withPendingUnitCount: 1) { Progress(totalUnitCount: 5) }
        #expect(Progress.current() == nil && !outer.isFinished)
        made.completedUnitCount = 5
        #expect(outer.isFinished)
    }
    #endif
}

/// Waiting on an operation queue: Foundation's blocks until the work is done; WebFoundation's
/// runs the work now on the page's one thread. Either way the work is done when the wait returns.
@Suite(.serialized) struct OperationWaitTests {
    final class Log: @unchecked Sendable { var entries: [String] = [] }

    @Test func aWaitReturnsWithTheWorkDone() {
        let log = Log()
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 1
        let first = BlockOperation { log.entries.append("first") }
        let second = BlockOperation { log.entries.append("second") }
        second.addDependency(first)
        queue.addOperations([second, first], waitUntilFinished: true)
        #expect(log.entries == ["first", "second"] && first.isFinished && second.isFinished)
        queue.addOperation { log.entries.append("third") }
        queue.waitUntilAllOperationsAreFinished()
        #expect(log.entries.last == "third")
        let fourth = BlockOperation { log.entries.append("fourth") }
        queue.addOperation(fourth)
        fourth.waitUntilFinished()
        #expect(log.entries.last == "fourth" && fourth.isFinished)
    }
}
