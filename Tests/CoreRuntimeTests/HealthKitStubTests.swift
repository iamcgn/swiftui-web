// HealthKit's health store is a stub only (Sources/HealthKit/HealthKit.swift): each call that asks
// it warns once in the console that it is one and still answers as before (no health data, and
// permission, saves and queries fail), as no page or desktop app has the Health app's store.
import Testing
import HealthKit
import WebFoundation
#if !os(WASI)
import Foundation
#endif

@Suite(.serialized) @MainActor struct HealthKitStubTests {
    @Test func theHealthStoreWarnsThatItIsAStub() async throws {
        // Building types, quantities and samples asks the store nothing.
        let distance = HKQuantityType(.distanceCycling)
        let sample = HKQuantitySample(type: distance, quantity: HKQuantity(unit: .meter(), doubleValue: 1609.344),
                                      start: Date(timeIntervalSince1970: 0), end: Date(timeIntervalSince1970: 600))

        #expect(!HKHealthStore.isHealthDataAvailable())
        #expect(_WebStub.hasWarned("HKHealthStore.isHealthDataAvailable()"))

        let store = HKHealthStore()
        #expect(!store.supportsHealthRecords())
        #expect(_WebStub.hasWarned("HKHealthStore.supportsHealthRecords()"))
        #expect(store.authorizationStatus(for: distance) == .notDetermined)
        #expect(_WebStub.hasWarned("HKHealthStore.authorizationStatus(for:)"))

        await #expect(throws: HKError(.errorHealthDataUnavailable)) {
            try await store.requestAuthorization(toShare: [distance], read: [distance])
        }
        #expect(_WebStub.hasWarned("HKHealthStore.requestAuthorization(toShare:read:completion:)"))

        let request: HKAuthorizationRequestStatus = await withCheckedContinuation { done in
            store.getRequestStatusForAuthorization(toShare: [distance], read: [distance]) { answer, _ in
                done.resume(returning: answer)
            }
            #expect(_WebStub.hasWarned("HKHealthStore.getRequestStatusForAuthorization(toShare:read:completion:)"))
        }
        #expect(request == .unknown)

        await #expect(throws: HKError(.errorHealthDataUnavailable)) { try await store.save(sample) }
        #expect(_WebStub.hasWarned("HKHealthStore.save(_:withCompletion:)"))

        let deleted: Bool = await withCheckedContinuation { done in
            store.delete(sample) { success, _ in done.resume(returning: success) }
            #expect(_WebStub.hasWarned("HKHealthStore.delete(_:withCompletion:)"))
        }
        #expect(!deleted)

        let found: ([HKSample]?, HKError.Code?) = await withCheckedContinuation { done in
            let query = HKSampleQuery(sampleType: distance, predicate: nil, limit: HKObjectQueryNoLimit, sortDescriptors: nil) { _, samples, error in
                done.resume(returning: (samples, (error as? HKError)?.code))
            }
            store.execute(query)
            #expect(_WebStub.hasWarned("HKHealthStore.execute(_:)"))
        }
        #expect(found.0 == nil && found.1 == .errorHealthDataUnavailable)

    }
}
