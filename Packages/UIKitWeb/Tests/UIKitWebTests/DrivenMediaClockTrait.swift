// Runs each test of a suite on a driven layer clock (DrivenMediaClock in CADisplayLink.swift):
// layer time moves only with the scene's frames, so a test that changes a layer's speed or
// offset between frames reads the same time its animations are at, on a busy machine too.
import Testing
@testable import UIKitWebCore

struct DrivenMediaClockTrait: SuiteTrait, TestTrait, TestScoping {
    var isRecursive: Bool { true }

    func provideScope(for test: Test, testCase: Test.Case?, performing function: @Sendable () async throws -> Void) async throws {
        try await DrivenMediaClock.$current.withValue(DrivenMediaClock()) { try await function() }
    }
}

extension Trait where Self == DrivenMediaClockTrait {
    /// Layer time moves only with the scene's frames.
    static var drivenMediaClock: Self { Self() }
}
