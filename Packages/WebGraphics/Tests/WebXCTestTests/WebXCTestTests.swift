// WebXCTest: a case runs its closure and then its teardown blocks, a suite runs its cases and
// sums their runs, the assertions record XCTest's descriptions against the running case (and
// its observers hear them), skips and thrown errors count as XCTest counts them, and
// expectations wait.
import Testing
import WebXCTest

final class Recorder: XCTestObservation {
    var events: [String] = []
    func testSuiteWillStart(_ testSuite: XCTestSuite) { events.append("suite \(testSuite.name)") }
    func testCaseWillStart(_ testCase: XCTestCase) { events.append("start \(testCase.name)") }
    func testCase(_ testCase: XCTestCase, didFailWithDescription description: String, inFile filePath: String?, atLine lineNumber: Int) {
        events.append(description)
    }
    func testCaseDidFinish(_ testCase: XCTestCase) { events.append("finish \(testCase.name)") }
    func testSuiteDidFinish(_ testSuite: XCTestSuite) { events.append("suite done") }
}

// The cases are plain XCTestCase instances: a subclass of a class named XCTestCase in a test
// target would be taken for one of XCTest's by SwiftPM's Linux test discovery.
enum SampleTests {
    nonisolated(unsafe) static var log: [String] = []

    struct Broken: Error, CustomStringConvertible { var description: String { "broken" } }
    static func fine() throws -> Int { 1 }
    static func broken() throws -> Int { throw Broken() }

    static func passes(_ testCase: XCTestCase) -> () throws -> Void {
        {
            testCase.addTeardownBlock { SampleTests.log.append("first block") }
            testCase.addTeardownBlock { SampleTests.log.append("second block") }
            XCTAssertEqual(1 + 1, 2)
            XCTAssertTrue(true)
            XCTAssertNil(nil as Int?)
            XCTAssertEqual(0.1 + 0.2, 0.3, accuracy: 0.0001)
            XCTAssertGreaterThan(3, 2)
            SampleTests.log.append("passes")
        }
    }

    static func fails(_ testCase: XCTestCase) -> () throws -> Void {
        {
            XCTAssertEqual(1, 2)
            XCTAssertEqual("a", "b", "the letters")
            XCTAssert(false)
            XCTAssertFalse(true)
            XCTAssertNil(5)
            XCTAssertNotNil(nil as String?)
            XCTAssertNotEqual(3, 3)
            XCTAssertLessThan(5, 4)
            XCTAssertGreaterThanOrEqual(1, 2)
            XCTAssertEqual(1.0, 2.0, accuracy: 0.5)
            XCTAssertThrowsError(try SampleTests.fine())
            XCTAssertNoThrow(try SampleTests.broken())
            XCTFail("boom")
        }
    }

    static func unwraps(_ testCase: XCTestCase) -> () throws -> Void {
        {
            let value: Int? = nil
            _ = try XCTUnwrap(value)
            SampleTests.log.append("not reached")
        }
    }

    static func skips(_ testCase: XCTestCase) -> () throws -> Void {
        {
            try XCTSkipIf(true, "not in a page")
            SampleTests.log.append("not reached")
        }
    }

    nonisolated(unsafe) static let allTests: [(String, (XCTestCase) -> () throws -> Void)] = [
        ("testPasses", passes),
        ("testFails", fails),
        ("testThrows", unwraps),
        ("testSkips", skips),
    ]
}

@Suite(.serialized) struct WebXCTestTests {
    @Test func aSuiteRunsItsCasesAndCountsThem() {
        SampleTests.log = []
        let recorder = Recorder()
        XCTestObservationCenter.shared.addTestObserver(recorder)
        defer { XCTestObservationCenter.shared.removeTestObserver(recorder) }
        let suite = XCTestSuite(entry: testCase(SampleTests.allTests))
        #expect(suite.name == "XCTestCase")
        #expect(suite.testCaseCount == 4)
        suite.run()
        let run = suite.testRun!
        #expect(run.executionCount == 4)
        #expect(run.failureCount == 14)
        #expect(run.unexpectedExceptionCount == 1)
        #expect(run.totalFailureCount == 15)
        #expect(run.skipCount == 1)
        #expect(!run.hasSucceeded)
        let log: [String] = SampleTests.log
        // Teardown blocks run after the test, the last added first.
        #expect(log == ["passes", "second block", "first block"])
        let failures: [String] = recorder.events.filter { !$0.hasPrefix("start ") && !$0.hasPrefix("finish ") && !$0.hasPrefix("suite") }
        let expected: [String] = [
            "XCTAssertEqual failed: (\"1\") is not equal to (\"2\")",
            "XCTAssertEqual failed: (\"a\") is not equal to (\"b\") - the letters",
            "XCTAssertTrue failed",
            "XCTAssertFalse failed",
            "XCTAssertNil failed: \"5\"",
            "XCTAssertNotNil failed",
            "XCTAssertNotEqual failed: (\"3\") is equal to (\"3\")",
            "XCTAssertLessThan failed: (\"5\") is not less than (\"4\")",
            "XCTAssertGreaterThanOrEqual failed: (\"1\") is less than (\"2\")",
            "XCTAssertEqual failed: (\"1.0\") is not equal to (\"2.0\") +/- (\"0.5\")",
            "XCTAssertThrowsError failed: did not throw an error",
            "XCTAssertNoThrow failed: threw error \"broken\"",
            "failed - boom",
            "XCTUnwrap failed: expected non-nil value of type \"Int\"",
            "threw error \"UnwrappingFailure()\"",
        ]
        #expect(failures == expected)
        #expect(recorder.events.first == "suite XCTestCase" && recorder.events.last == "suite done")
        #expect(recorder.events.contains("start XCTestCase.testPasses") && recorder.events.contains("finish XCTestCase.testSkips"))
        let cases = (run as? XCTestSuiteRun)?.testRuns ?? []
        let outcomes: [String] = cases.map { "\($0.test.name):\($0.hasSucceeded):\($0.hasBeenSkipped)" }
        #expect(outcomes == ["XCTestCase.testPasses:true:false", "XCTestCase.testFails:false:false",
                             "XCTestCase.testThrows:false:false", "XCTestCase.testSkips:true:true"])
    }

    @Test func expectationsWaitUntilFulfilled() async {
        let expectation = XCTestExpectation(description: "done")
        Task {
            try? await Task.sleep(for: .milliseconds(20))
            expectation.fulfill()
        }
        let result = await XCTWaiter.fulfillment(of: [expectation], timeout: 2)
        #expect(result == .completed)
        let never = XCTestExpectation(description: "never")
        let timedOut = await XCTWaiter.fulfillment(of: [never], timeout: 0.05)
        #expect(timedOut == .timedOut)
        let inverted = XCTestExpectation(description: "inverted")
        inverted.isInverted = true
        inverted.fulfill()
        let invertedResult = await XCTWaiter.fulfillment(of: [inverted], timeout: 0.05)
        #expect(invertedResult == .invertedFulfillment)
        let first = XCTestExpectation(description: "first"), second = XCTestExpectation(description: "second")
        second.fulfill()
        first.fulfill()
        let ordered = await XCTWaiter.fulfillment(of: [first, second], timeout: 0.05, enforceOrder: true)
        #expect(ordered == .incorrectOrder)
    }

    @Test func aSkipWithoutAMessageAndTheSkipDescriptions() {
        #expect(XCTSkip().description == "Test skipped")
        #expect(XCTSkip("offline").description == "Test skipped - offline")
    }
}
