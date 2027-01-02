// XCTest for code that runs in a page (decision 0021), which the `XCTest` shadow re-exports on
// wasm: the wasm SDK's own XCTest can't be read beside SwiftUIWeb's Foundation. Point-Free's
// libraries import it outside tests (xctest-dynamic-overlay's `XCTFail`, swift-dependencies'
// test observer), and an app can run its own cases in a page the way swift-corelibs-xctest runs
// them on Linux: a case is a name and a closure (`testCase(_:)` over an `allTests` list, there
// is no Objective-C runtime to find test methods), a suite runs its tests, and the assertions
// record failures against the running case with Apple's descriptions, telling the observers.
// Outside a case a failure is printed (stdout, the browser's console), as the overlay reports
// one outside a test.
//
// Not here: finding test methods by name, a failed assertion stopping its test when
// `continueAfterFailure` is false (the test goes on, as corelibs' does without exceptions),
// `wait(for:timeout:)` waiting (a page can't block its one thread, so it checks the
// expectations as they stand; `fulfillment(of:timeout:)` waits), performance metrics,
// attachments and activities.

// MARK: - Tests, cases and suites

/// A test or a group of tests.
open class XCTest {
    public init() {}
    /// The test's name.
    open var name: String { String(describing: type(of: self)) }
    /// How many test cases it holds.
    open var testCaseCount: Int { 0 }
    /// The run that records how the test went, once it has run.
    open internal(set) var testRun: XCTestRun?
    /// The kind of run the test makes.
    open var testRunClass: AnyClass? { XCTestRun.self }
    /// Runs the test, recording how it went in `testRun`.
    open func run() {}
    open func setUp() {}
    open func tearDown() {}
    open func setUpWithError() throws {}
    open func tearDownWithError() throws {}
}

/// What a test case runs.
public typealias XCTestCaseClosure = (XCTestCase) throws -> Void

/// A test case class and its tests, by name (swift-corelibs-xctest's form).
public typealias XCTestCaseEntry = (testCaseClass: XCTestCase.Type, allTests: [(String, XCTestCaseClosure)])

/// Makes an entry from a case class's `allTests`.
public func testCase<T: XCTestCase>(_ allTests: [(String, (T) -> () throws -> Void)]) -> XCTestCaseEntry {
    let tests: [(String, XCTestCaseClosure)] = allTests.map { name, test in
        (name, { testCase in try test(testCase as! T)() })
    }
    return (testCaseClass: T.self as XCTestCase.Type, allTests: tests)
}

/// A single test: its name, the closure it runs, and set-up and tear-down around it.
open class XCTestCase: XCTest {
    /// The case being run, which the assertions record their failures against.
    nonisolated(unsafe) static var current: XCTestCase?

    private let testName: String
    private let testClosure: XCTestCaseClosure?
    private var teardownBlocks: [() throws -> Void] = []
    fileprivate var expectations: [XCTestExpectation] = []

    /// Whether a test goes on after a failure. Kept: a failure here never stops its test.
    open var continueAfterFailure = true

    public override init() {
        testName = String(describing: type(of: self))
        testClosure = nil
        super.init()
    }

    /// A case named `name` that runs `testClosure` with itself.
    public required init(name: String, testClosure: @escaping XCTestCaseClosure) {
        testName = name
        self.testClosure = testClosure
        super.init()
    }

    open override var name: String { "\(String(describing: type(of: self))).\(testName)" }
    open override var testCaseCount: Int { 1 }
    open override var testRunClass: AnyClass? { XCTestCaseRun.self }

    /// Set-up and tear-down for the whole class, around its tests in a suite.
    open class func setUp() {}
    open class func tearDown() {}

    /// A suite of the class's tests, when they were given by `testCase(_:)`.
    open class var defaultTestSuite: XCTestSuite { XCTestSuite(name: String(describing: self)) }

    /// A block run after the test, before `tearDown`, the last added first.
    open func addTeardownBlock(_ block: @escaping () -> Void) { teardownBlocks.append(block) }

    /// Runs set-up, the test and tear-down, recording failures, errors and skips.
    open override func run() {
        let run = XCTestCaseRun(test: self)
        testRun = run
        let previous = XCTestCase.current
        XCTestCase.current = self
        defer { XCTestCase.current = previous }
        run.start()
        XCTestObservationCenter.shared.forEachObserver { $0.testCaseWillStart(self) }
        func perform(_ body: () throws -> Void) -> Bool {
            do {
                try body()
                return true
            } catch let skip as XCTSkip {
                run.recordSkip(skip)
                return false
            } catch {
                recordUnexpected(error)
                return false
            }
        }
        if perform({ try setUpWithError() }) {
            setUp()
            if let testClosure { _ = perform { try testClosure(self) } }
        }
        while let block = teardownBlocks.popLast() { _ = perform(block) }
        tearDown()
        _ = perform { try tearDownWithError() }
        run.stop()
        XCTestObservationCenter.shared.forEachObserver { $0.testCaseDidFinish(self) }
    }

    /// Records a failure against this case.
    open func recordFailure(withDescription description: String, inFile filePath: String, atLine lineNumber: Int, expected: Bool) {
        (testRun as? XCTestCaseRun)?.recordFailure(expected: expected)
        XCTestObservationCenter.shared.forEachObserver {
            $0.testCase(self, didFailWithDescription: description, inFile: filePath, atLine: lineNumber)
        }
    }

    private func recordUnexpected(_ error: any Error) {
        recordFailure(withDescription: "threw error \"\(error)\"", inFile: "<unknown>", atLine: 0, expected: false)
    }

    // MARK: Expectations

    /// An expectation this case waits for.
    open func expectation(description: String) -> XCTestExpectation {
        let expectation = XCTestExpectation(description: description)
        expectations.append(expectation)
        return expectation
    }

    /// Checks that the expectations are fulfilled. A page can't block, so this doesn't wait: an
    /// expectation still unfulfilled fails the test as a timeout would.
    open func wait(for expectations: [XCTestExpectation], timeout seconds: Double, enforceOrder: Bool = false,
                   file: StaticString = #filePath, line: UInt = #line) {
        let result = XCTWaiter.result(of: expectations, enforceOrder: enforceOrder)
        if let failure = XCTWaiter.failureDescription(result, expectations, timeout: seconds) {
            _XCTRecord(failure, file, line)
        }
    }

    /// Checks the expectations this case made.
    open func waitForExpectations(timeout seconds: Double, handler: ((Error?) -> Void)? = nil) {
        wait(for: expectations, timeout: seconds)
        handler?(nil)
    }

    /// Waits until the expectations are fulfilled or the time runs out.
    open func fulfillment(of expectations: [XCTestExpectation], timeout seconds: Double = .infinity, enforceOrder: Bool = false,
                          file: StaticString = #filePath, line: UInt = #line) async {
        let result = await XCTWaiter.fulfillment(of: expectations, timeout: seconds, enforceOrder: enforceOrder)
        if let failure = XCTWaiter.failureDescription(result, expectations, timeout: seconds) {
            _XCTRecord(failure, file, line)
        }
    }
}

/// A named group of tests run one after another.
open class XCTestSuite: XCTest {
    private let suiteName: String
    /// The tests in the suite, in the order they run.
    open private(set) var tests: [XCTest] = []

    public init(name: String) {
        suiteName = name
        super.init()
    }

    /// A suite of a case class's tests.
    public convenience init(entry: XCTestCaseEntry) {
        self.init(name: String(describing: entry.testCaseClass))
        for (name, closure) in entry.allTests { addTest(entry.testCaseClass.init(name: name, testClosure: closure)) }
    }

    open override var name: String { suiteName }
    open override var testCaseCount: Int { tests.reduce(0) { $0 + $1.testCaseCount } }
    open override var testRunClass: AnyClass? { XCTestSuiteRun.self }

    open func addTest(_ test: XCTest) { tests.append(test) }

    open override func run() {
        let run = XCTestSuiteRun(test: self)
        testRun = run
        XCTestObservationCenter.shared.forEachObserver { $0.testSuiteWillStart(self) }
        run.start()
        let classes = Set(tests.compactMap { ($0 as? XCTestCase).map { ObjectIdentifier(type(of: $0)) } })
        let caseClass = tests.first.flatMap { $0 as? XCTestCase }.map { type(of: $0) }
        if classes.count == 1 { caseClass?.setUp() }
        setUp()
        for test in tests {
            test.run()
            if let testRun = test.testRun { run.addTestRun(testRun) }
        }
        tearDown()
        if classes.count == 1 { caseClass?.tearDown() }
        run.stop()
        XCTestObservationCenter.shared.forEachObserver { $0.testSuiteDidFinish(self) }
    }
}

// MARK: - Runs

/// How a test went: when it ran and what it recorded.
open class XCTestRun {
    /// The test that made the run.
    public let test: XCTest
    private var started: ContinuousClock.Instant?
    private var stopped: ContinuousClock.Instant?
    fileprivate var failures = 0
    fileprivate var unexpected = 0
    fileprivate var skips = 0
    fileprivate var executions = 0

    public required init(test: XCTest) { self.test = test }

    open func start() { started = ContinuousClock.now }
    open func stop() { stopped = ContinuousClock.now }

    /// The seconds the test took.
    open var testDuration: Double {
        guard let started, let stopped else { return 0 }
        let duration = started.duration(to: stopped).components
        return Double(duration.seconds) + Double(duration.attoseconds) / 1e18
    }
    open var totalDuration: Double { testDuration }
    open var testCaseCount: Int { test.testCaseCount }
    /// The test cases that ran.
    open var executionCount: Int { executions }
    /// Failed assertions.
    open var failureCount: Int { failures }
    /// Errors a test threw.
    open var unexpectedExceptionCount: Int { unexpected }
    open var totalFailureCount: Int { failureCount + unexpectedExceptionCount }
    open var skipCount: Int { skips }
    open var hasBeenSkipped: Bool { skipCount > 0 && executionCount == skipCount }
    open var hasSucceeded: Bool { totalFailureCount == 0 }
}

/// A test case's run.
open class XCTestCaseRun: XCTestRun {
    open override func start() {
        super.start()
        executions = 1
    }

    fileprivate func recordFailure(expected: Bool) {
        if expected { failures += 1 } else { unexpected += 1 }
    }

    fileprivate func recordSkip(_ skip: XCTSkip) { skips = 1 }
}

/// A suite's run: the sum of its tests' runs.
open class XCTestSuiteRun: XCTestRun {
    /// The runs of the suite's tests.
    open private(set) var testRuns: [XCTestRun] = []

    open func addTestRun(_ testRun: XCTestRun) {
        testRuns.append(testRun)
        executions += testRun.executionCount
        failures += testRun.failureCount
        unexpected += testRun.unexpectedExceptionCount
        skips += testRun.skipCount
    }
}

// MARK: - Skips

/// Thrown by a test to skip the rest of it.
public struct XCTSkip: Error, CustomStringConvertible {
    public let message: String?
    public let sourceLocation: (file: StaticString, line: UInt)

    public init(_ message: @autoclosure () -> String? = nil, file: StaticString = #filePath, line: UInt = #line) {
        self.message = message()
        sourceLocation = (file, line)
    }

    public var description: String { message.map { "Test skipped - \($0)" } ?? "Test skipped" }
}

/// Skips the test when the condition holds.
public func XCTSkipIf(_ expression: @autoclosure () throws -> Bool, _ message: @autoclosure () -> String? = nil,
                      file: StaticString = #filePath, line: UInt = #line) throws {
    if try expression() { throw XCTSkip(message(), file: file, line: line) }
}

/// Skips the test unless the condition holds.
public func XCTSkipUnless(_ expression: @autoclosure () throws -> Bool, _ message: @autoclosure () -> String? = nil,
                          file: StaticString = #filePath, line: UInt = #line) throws {
    if try !expression() { throw XCTSkip(message(), file: file, line: line) }
}

// MARK: - Observation

/// What a test observer hears about. Each event has a default that does nothing, so an observer
/// implements the ones it wants.
public protocol XCTestObservation: AnyObject {
    func testSuiteWillStart(_ testSuite: XCTestSuite)
    func testCaseWillStart(_ testCase: XCTestCase)
    func testCase(_ testCase: XCTestCase, didFailWithDescription description: String, inFile filePath: String?, atLine lineNumber: Int)
    func testCaseDidFinish(_ testCase: XCTestCase)
    func testSuiteDidFinish(_ testSuite: XCTestSuite)
}

extension XCTestObservation {
    public func testSuiteWillStart(_ testSuite: XCTestSuite) {}
    public func testCaseWillStart(_ testCase: XCTestCase) {}
    public func testCase(_ testCase: XCTestCase, didFailWithDescription description: String, inFile filePath: String?, atLine lineNumber: Int) {}
    public func testCaseDidFinish(_ testCase: XCTestCase) {}
    public func testSuiteDidFinish(_ testSuite: XCTestSuite) {}
}

/// The observers of the test run, told about each suite and case as it runs.
open class XCTestObservationCenter: @unchecked Sendable {
    /// The one center, as XCTest has.
    public static let shared = XCTestObservationCenter()

    private var observers: [any XCTestObservation] = []

    public init() {}

    open func addTestObserver(_ testObserver: any XCTestObservation) {
        guard !observers.contains(where: { $0 === testObserver }) else { return }
        observers.append(testObserver)
    }

    open func removeTestObserver(_ testObserver: any XCTestObservation) {
        observers.removeAll { $0 === testObserver }
    }

    fileprivate func forEachObserver(_ body: (any XCTestObservation) -> Void) {
        for observer in observers { body(observer) }
    }
}

// MARK: - Expectations

/// Something a test expects to happen: fulfilled as many times as it expects (or never, when
/// inverted).
open class XCTestExpectation: @unchecked Sendable {
    open var expectationDescription: String
    open var expectedFulfillmentCount = 1
    open var isInverted = false
    open var assertForOverFulfill = true
    fileprivate private(set) var fulfillments = 0
    fileprivate private(set) var fulfillmentOrder: Int?
    nonisolated(unsafe) private static var fulfillmentCounter = 0

    public init(description expectationDescription: String = "no description provided") {
        self.expectationDescription = expectationDescription
    }

    /// Marks the expectation met once more.
    open func fulfill(file: StaticString = #filePath, line: UInt = #line) {
        fulfillments += 1
        if fulfillments == expectedFulfillmentCount {
            Self.fulfillmentCounter += 1
            fulfillmentOrder = Self.fulfillmentCounter
        } else if fulfillments > expectedFulfillmentCount, assertForOverFulfill, !isInverted {
            _XCTRecord("API violation - multiple calls made to XCTestExpectation.fulfill() for \(expectationDescription).", file, line)
        }
    }

    fileprivate var isFulfilled: Bool { fulfillments >= expectedFulfillmentCount }
}

/// Waits for expectations and says how the wait ended.
open class XCTWaiter {
    public enum Result: Int, Sendable {
        case completed = 1, timedOut, incorrectOrder, invertedFulfillment, interrupted
    }

    public init() {}

    /// Waits until the expectations are fulfilled or the time runs out.
    open class func fulfillment(of expectations: [XCTestExpectation], timeout seconds: Double = .infinity, enforceOrder: Bool = false) async -> Result {
        let deadline = seconds.isFinite ? ContinuousClock.now.advanced(by: .milliseconds(Int64(max(0, seconds) * 1000))) : nil
        while true {
            let result = self.result(of: expectations, enforceOrder: enforceOrder)
            // An inverted expectation is waited on to the end, as it passes only if nothing fulfils it.
            let waitsForInverted = expectations.contains { $0.isInverted } && result == .completed
            if result != .timedOut && !waitsForInverted { return result }
            if let deadline, ContinuousClock.now >= deadline { return result }
            try? await Task.sleep(for: .milliseconds(5))
        }
    }

    static func result(of expectations: [XCTestExpectation], enforceOrder: Bool) -> Result {
        if expectations.contains(where: { $0.isInverted && $0.fulfillments > 0 }) { return .invertedFulfillment }
        let expected = expectations.filter { !$0.isInverted }
        if expected.contains(where: { !$0.isFulfilled }) { return .timedOut }
        if enforceOrder {
            let order = expected.compactMap(\.fulfillmentOrder)
            if order != order.sorted() { return .incorrectOrder }
        }
        return .completed
    }

    static func failureDescription(_ result: Result, _ expectations: [XCTestExpectation], timeout: Double) -> String? {
        let timeoutText = timeout.isFinite ? "\(timeout)" : "∞"
        switch result {
        case .completed: return nil
        case .timedOut:
            let names = expectations.filter { !$0.isInverted && !$0.isFulfilled }.map { "\"\($0.expectationDescription)\"" }.joined(separator: ", ")
            return "Asynchronous wait failed: Exceeded timeout of \(timeoutText) seconds, with unfulfilled expectations: \(names)."
        case .incorrectOrder:
            return "Failed due to expectation fulfilled in incorrect order: requires the order of the expectations as given."
        case .invertedFulfillment:
            let names = expectations.filter { $0.isInverted && $0.fulfillments > 0 }.map { "\"\($0.expectationDescription)\"" }.joined(separator: ", ")
            return "Asynchronous wait failed: Fulfilled inverted expectation \(names)."
        case .interrupted: return "Asynchronous waiter was interrupted."
        }
    }
}

// MARK: - Assertions

/// Records a failure against the running case, or prints it when none is running.
func _XCTRecord(_ description: String, _ file: StaticString, _ line: UInt) {
    if let testCase = XCTestCase.current {
        testCase.recordFailure(withDescription: description, inFile: "\(file)", atLine: Int(line), expected: true)
    } else {
        print("\(description) (\(file):\(line))")
    }
}

private func _describe<T>(_ value: T) -> String { String(describing: value) }

/// `failed - message`, or the assertion's own words alone.
private func _failure(_ words: String, _ message: () -> String) -> String {
    let text = message()
    return text.isEmpty ? words : "\(words) - \(text)"
}

/// Evaluates the assertion's expressions, recording an error they throw.
private func _evaluate(_ name: String, _ message: () -> String, _ file: StaticString, _ line: UInt, _ body: () throws -> String?) {
    do {
        if let failure = try body() { _XCTRecord(_failure("\(name) failed: \(failure)", message), file, line) }
    } catch {
        _XCTRecord(_failure("\(name) threw error \"\(error)\"", message), file, line)
    }
}

/// Records a failure, with or without a message.
public func XCTFail(_ message: String = "", file: StaticString = #filePath, line: UInt = #line) {
    guard XCTestCase.current != nil else {
        print("XCTFail\(message.isEmpty ? "" : ": \(message)") (\(file):\(line))")
        return
    }
    _XCTRecord(message.isEmpty ? "failed" : "failed - \(message)", file, line)
}

private func _truth(_ name: String, _ expression: () throws -> Bool, _ wanted: Bool, _ message: () -> String, _ file: StaticString, _ line: UInt) {
    do {
        if try expression() != wanted { _XCTRecord(_failure("\(name) failed", message), file, line) }
    } catch {
        _XCTRecord(_failure("\(name) threw error \"\(error)\"", message), file, line)
    }
}

public func XCTAssert(_ expression: @autoclosure () throws -> Bool, _ message: @autoclosure () -> String = "", file: StaticString = #filePath, line: UInt = #line) {
    _truth("XCTAssertTrue", expression, true, message, file, line)
}

public func XCTAssertTrue(_ expression: @autoclosure () throws -> Bool, _ message: @autoclosure () -> String = "", file: StaticString = #filePath, line: UInt = #line) {
    _truth("XCTAssertTrue", expression, true, message, file, line)
}

public func XCTAssertFalse(_ expression: @autoclosure () throws -> Bool, _ message: @autoclosure () -> String = "", file: StaticString = #filePath, line: UInt = #line) {
    _truth("XCTAssertFalse", expression, false, message, file, line)
}

public func XCTAssertNil(_ expression: @autoclosure () throws -> Any?, _ message: @autoclosure () -> String = "", file: StaticString = #filePath, line: UInt = #line) {
    _evaluate("XCTAssertNil", message, file, line) {
        guard let value = try expression() else { return nil }
        return "\"\(_describe(value))\""
    }
}

public func XCTAssertNotNil(_ expression: @autoclosure () throws -> Any?, _ message: @autoclosure () -> String = "", file: StaticString = #filePath, line: UInt = #line) {
    do {
        if try expression() == nil { _XCTRecord(_failure("XCTAssertNotNil failed", message), file, line) }
    } catch {
        _XCTRecord(_failure("XCTAssertNotNil threw error \"\(error)\"", message), file, line)
    }
}

public func XCTAssertEqual<T: Equatable>(_ expression1: @autoclosure () throws -> T, _ expression2: @autoclosure () throws -> T,
                                         _ message: @autoclosure () -> String = "", file: StaticString = #filePath, line: UInt = #line) {
    _evaluate("XCTAssertEqual", message, file, line) {
        let (a, b) = (try expression1(), try expression2())
        return a == b ? nil : "(\"\(_describe(a))\") is not equal to (\"\(_describe(b))\")"
    }
}

public func XCTAssertEqual<T: FloatingPoint>(_ expression1: @autoclosure () throws -> T, _ expression2: @autoclosure () throws -> T, accuracy: T,
                                             _ message: @autoclosure () -> String = "", file: StaticString = #filePath, line: UInt = #line) {
    _evaluate("XCTAssertEqual", message, file, line) {
        let (a, b) = (try expression1(), try expression2())
        return a == b || abs(a - b) <= abs(accuracy) ? nil : "(\"\(_describe(a))\") is not equal to (\"\(_describe(b))\") +/- (\"\(_describe(accuracy))\")"
    }
}

public func XCTAssertNotEqual<T: Equatable>(_ expression1: @autoclosure () throws -> T, _ expression2: @autoclosure () throws -> T,
                                            _ message: @autoclosure () -> String = "", file: StaticString = #filePath, line: UInt = #line) {
    _evaluate("XCTAssertNotEqual", message, file, line) {
        let (a, b) = (try expression1(), try expression2())
        return a != b ? nil : "(\"\(_describe(a))\") is equal to (\"\(_describe(b))\")"
    }
}

public func XCTAssertNotEqual<T: FloatingPoint>(_ expression1: @autoclosure () throws -> T, _ expression2: @autoclosure () throws -> T, accuracy: T,
                                                _ message: @autoclosure () -> String = "", file: StaticString = #filePath, line: UInt = #line) {
    _evaluate("XCTAssertNotEqual", message, file, line) {
        let (a, b) = (try expression1(), try expression2())
        return abs(a - b) > abs(accuracy) ? nil : "(\"\(_describe(a))\") is equal to (\"\(_describe(b))\") +/- (\"\(_describe(accuracy))\")"
    }
}

private func _compare<T: Comparable>(_ name: String, _ words: String, _ holds: (T, T) -> Bool, _ expression1: () throws -> T, _ expression2: () throws -> T,
                                     _ message: () -> String, _ file: StaticString, _ line: UInt) {
    _evaluate(name, message, file, line) {
        let (a, b) = (try expression1(), try expression2())
        return holds(a, b) ? nil : "(\"\(_describe(a))\") \(words) (\"\(_describe(b))\")"
    }
}

public func XCTAssertGreaterThan<T: Comparable>(_ expression1: @autoclosure () throws -> T, _ expression2: @autoclosure () throws -> T,
                                                _ message: @autoclosure () -> String = "", file: StaticString = #filePath, line: UInt = #line) {
    _compare("XCTAssertGreaterThan", "is not greater than", { $0 > $1 }, expression1, expression2, message, file, line)
}

public func XCTAssertGreaterThanOrEqual<T: Comparable>(_ expression1: @autoclosure () throws -> T, _ expression2: @autoclosure () throws -> T,
                                                       _ message: @autoclosure () -> String = "", file: StaticString = #filePath, line: UInt = #line) {
    _compare("XCTAssertGreaterThanOrEqual", "is less than", { $0 >= $1 }, expression1, expression2, message, file, line)
}

public func XCTAssertLessThan<T: Comparable>(_ expression1: @autoclosure () throws -> T, _ expression2: @autoclosure () throws -> T,
                                             _ message: @autoclosure () -> String = "", file: StaticString = #filePath, line: UInt = #line) {
    _compare("XCTAssertLessThan", "is not less than", { $0 < $1 }, expression1, expression2, message, file, line)
}

public func XCTAssertLessThanOrEqual<T: Comparable>(_ expression1: @autoclosure () throws -> T, _ expression2: @autoclosure () throws -> T,
                                                    _ message: @autoclosure () -> String = "", file: StaticString = #filePath, line: UInt = #line) {
    _compare("XCTAssertLessThanOrEqual", "is greater than", { $0 <= $1 }, expression1, expression2, message, file, line)
}

public func XCTAssertIdentical(_ expression1: @autoclosure () throws -> AnyObject?, _ expression2: @autoclosure () throws -> AnyObject?,
                               _ message: @autoclosure () -> String = "", file: StaticString = #filePath, line: UInt = #line) {
    _evaluate("XCTAssertIdentical", message, file, line) {
        let (a, b) = (try expression1(), try expression2())
        return a === b ? nil : "(\"\(a.map(_describe) ?? "nil")\") is not identical to (\"\(b.map(_describe) ?? "nil")\")"
    }
}

public func XCTAssertNotIdentical(_ expression1: @autoclosure () throws -> AnyObject?, _ expression2: @autoclosure () throws -> AnyObject?,
                                  _ message: @autoclosure () -> String = "", file: StaticString = #filePath, line: UInt = #line) {
    _evaluate("XCTAssertNotIdentical", message, file, line) {
        let (a, b) = (try expression1(), try expression2())
        return a !== b ? nil : "(\"\(a.map(_describe) ?? "nil")\") is identical to (\"\(b.map(_describe) ?? "nil")\")"
    }
}

public func XCTAssertThrowsError<T>(_ expression: @autoclosure () throws -> T, _ message: @autoclosure () -> String = "",
                                    file: StaticString = #filePath, line: UInt = #line, _ errorHandler: (_ error: any Error) -> Void = { _ in }) {
    do {
        _ = try expression()
        _XCTRecord(_failure("XCTAssertThrowsError failed: did not throw an error", message), file, line)
    } catch {
        errorHandler(error)
    }
}

public func XCTAssertNoThrow<T>(_ expression: @autoclosure () throws -> T, _ message: @autoclosure () -> String = "",
                                file: StaticString = #filePath, line: UInt = #line) {
    do {
        _ = try expression()
    } catch {
        _XCTRecord(_failure("XCTAssertNoThrow failed: threw error \"\(error)\"", message), file, line)
    }
}

/// The error `XCTUnwrap` throws for a nil.
public struct UnwrappingFailure: Error {}

/// The value, or a recorded failure and an error when it is nil.
public func XCTUnwrap<T>(_ expression: @autoclosure () throws -> T?, _ message: @autoclosure () -> String = "",
                         file: StaticString = #filePath, line: UInt = #line) throws -> T {
    if let value = try expression() { return value }
    _XCTRecord(_failure("XCTUnwrap failed: expected non-nil value of type \"\(T.self)\"", message), file, line)
    throw UnwrappingFailure()
}
