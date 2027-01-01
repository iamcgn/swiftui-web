// CoreMotion's sensors a browser and the desktop app don't have are stubs only
// (Sources/CoreMotion/CoreMotion.swift): the magnetometer, a north-referenced frame, the
// altimeter, the pedometer, activity recognition and fall detection answer as before
// (unavailable, CoreMotion's errors) and each warns once in the console. The accelerometer, the
// gyroscope and device motion are not stubs.
#if !os(WASI)
import CoreMotion
import Foundation
import Testing
import WebFoundation

private func code(_ error: (any Error)?) -> Int? { error.map { ($0 as NSError).code } }

@Suite(.serialized) @MainActor
struct CoreMotionStubTests {
    @Test func theSensorsABrowserLacksWarn() {
        let notAvailable = Int(CMErrorNotAvailable.rawValue)

        // The magnetometer and a north-referenced frame.
        let manager = CMMotionManager()
        #expect(!manager.isMagnetometerAvailable)
        #expect(_WebStub.hasWarned("CMMotionManager.isMagnetometerAvailable"))
        manager.startMagnetometerUpdates()
        #expect(!manager.isMagnetometerActive)
        var magnetometerError: (any Error)?
        manager.startMagnetometerUpdates(to: .main) { data, error in
            #expect(data == nil)
            magnetometerError = error
        }
        #expect(code(magnetometerError) == notAvailable)
        manager.stopMagnetometerUpdates()
        #expect(_WebStub.hasWarned("CMMotionManager.startMagnetometerUpdates(to:withHandler:)"))
        var northError: (any Error)?
        manager.startDeviceMotionUpdates(using: .xTrueNorthZVertical, to: .main) { _, error in northError = error }
        #expect(!manager.isDeviceMotionActive && code(northError) == Int(CMErrorTrueNorthNotAvailable.rawValue))
        #expect(_WebStub.hasWarned("CMMotionManager.startDeviceMotionUpdates(using:to:withHandler:)"))

        // The altimeter.
        #expect(!CMAltimeter.isRelativeAltitudeAvailable())
        #expect(_WebStub.hasWarned("CMAltimeter.isRelativeAltitudeAvailable()"))
        #expect(!CMAltimeter.isAbsoluteAltitudeAvailable())
        #expect(_WebStub.hasWarned("CMAltimeter.isAbsoluteAltitudeAvailable()"))
        var altitudeError: (any Error)?
        let altimeter = CMAltimeter()
        altimeter.startRelativeAltitudeUpdates(to: .main) { data, error in
            #expect(data == nil)
            altitudeError = error
        }
        altimeter.stopRelativeAltitudeUpdates()
        #expect(code(altitudeError) == notAvailable)
        #expect(_WebStub.hasWarned("CMAltimeter.startRelativeAltitudeUpdates(to:withHandler:)"))

        // The pedometer.
        #expect(!CMPedometer.isStepCountingAvailable())
        #expect(_WebStub.hasWarned("CMPedometer.isStepCountingAvailable()"))
        #expect(!CMPedometer.isDistanceAvailable())
        #expect(_WebStub.hasWarned("CMPedometer.isDistanceAvailable()"))
        #expect(!CMPedometer.isFloorCountingAvailable())
        #expect(_WebStub.hasWarned("CMPedometer.isFloorCountingAvailable()"))
        #expect(!CMPedometer.isPaceAvailable())
        #expect(_WebStub.hasWarned("CMPedometer.isPaceAvailable()"))
        #expect(!CMPedometer.isCadenceAvailable())
        #expect(_WebStub.hasWarned("CMPedometer.isCadenceAvailable()"))
        #expect(!CMPedometer.isPedometerEventTrackingAvailable())
        #expect(_WebStub.hasWarned("CMPedometer.isPedometerEventTrackingAvailable()"))
        let pedometer = CMPedometer()
        var queryError: (any Error)?
        pedometer.queryPedometerData(from: Date(), to: Date()) { data, error in
            #expect(data == nil)
            queryError = error
        }
        #expect(code(queryError) == notAvailable)
        #expect(_WebStub.hasWarned("CMPedometer.queryPedometerData(from:to:withHandler:)"))
        var updatesError: (any Error)?
        pedometer.startUpdates(from: Date()) { data, error in
            #expect(data == nil)
            updatesError = error
        }
        pedometer.stopUpdates()
        #expect(code(updatesError) == notAvailable)
        #expect(_WebStub.hasWarned("CMPedometer.startUpdates(from:withHandler:)"))
        var eventError: (any Error)?
        pedometer.startEventUpdates { event, error in
            #expect(event == nil)
            eventError = error
        }
        pedometer.stopEventUpdates()
        #expect(code(eventError) == notAvailable)
        #expect(_WebStub.hasWarned("CMPedometer.startEventUpdates(handler:)"))

        // Activity recognition.
        #expect(!CMMotionActivityManager.isActivityAvailable())
        #expect(_WebStub.hasWarned("CMMotionActivityManager.isActivityAvailable()"))
        let activities = CMMotionActivityManager()
        var heardActivity = false
        activities.startActivityUpdates(to: .main) { _ in heardActivity = true }
        activities.stopActivityUpdates()
        #expect(!heardActivity)
        #expect(_WebStub.hasWarned("CMMotionActivityManager.startActivityUpdates(to:withHandler:)"))
        var activityError: (any Error)?
        activities.queryActivityStarting(from: Date(), to: Date(), to: .main) { found, error in
            #expect(found == nil)
            activityError = error
        }
        #expect(code(activityError) == Int(CMErrorMotionActivityNotAvailable.rawValue))
        #expect(_WebStub.hasWarned("CMMotionActivityManager.queryActivityStarting(from:to:to:withHandler:)"))

        // Fall detection.
        #expect(!CMFallDetectionManager.isAvailable)
        #expect(_WebStub.hasWarned("CMFallDetectionManager.isAvailable"))
        var status: CMAuthorizationStatus?
        CMFallDetectionManager().requestAuthorization { status = $0 }
        #expect(status == .restricted)
        #expect(_WebStub.hasWarned("CMFallDetectionManager.requestAuthorization(handler:)"))
        #expect(_WebStub.hasWarned("CMPedometer.queryPedometerData(from:to:withHandler:)"))
    }
}
#endif
