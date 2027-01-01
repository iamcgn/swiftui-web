// Beacons, visits and deferred updates are stubs only in a page (Sources/CoreLocation/
// CLLocationManager.swift and CLMonitor.swift): each warns once in the console and answers as
// before, as a device without the hardware.
import Testing
import CoreLocation
import WebFoundation

#if !os(WASI)
@Suite(.serialized) @MainActor struct CoreLocationPageStubTests {
    class Recorder: NSObject, CLLocationManagerDelegate {
        var events: [String] = []
        func locationManager(_ manager: CLLocationManager, monitoringDidFailFor region: CLRegion?, withError error: any Error) {
            events.append("fail \(region?.identifier ?? "") \((error as? CLError)?.code.rawValue ?? -1)")
        }
        func locationManager(_ manager: CLLocationManager, didFailRangingFor beaconConstraint: CLBeaconIdentityConstraint, error: any Error) {
            events.append("ranging \((error as? CLError)?.code.rawValue ?? -1)")
        }
        func locationManager(_ manager: CLLocationManager, didFinishDeferredUpdatesWithError error: (any Error)?) {
            events.append("deferred \((error as? CLError)?.code.rawValue ?? -1)")
        }
    }

    private func settled(_ condition: () -> Bool) async {
        for _ in 0..<200 where !condition() { await Task.yield() }
    }

    @Test func beaconsVisitsAndDeferredUpdatesWarnThatTheyAreStubs() async {
        let recorder = Recorder()
        let manager = CLLocationManager()
        manager.delegate = recorder
        let beacons = CLBeaconRegion(uuid: UUID(), major: 1, identifier: "beacons")
        manager.startMonitoring(for: beacons)
        #expect(_WebStub.hasWarned("CLLocationManager.startMonitoring(for:)"))
        manager.startRangingBeacons(satisfying: beacons.beaconIdentityConstraint)
        #expect(_WebStub.hasWarned("CLLocationManager.startRangingBeacons(satisfying:)"))
        manager.allowDeferredLocationUpdates(untilTraveled: 100, timeout: 60)
        #expect(_WebStub.hasWarned("CLLocationManager.allowDeferredLocationUpdates(untilTraveled:timeout:)"))
        manager.startMonitoringVisits()
        #expect(_WebStub.hasWarned("CLLocationManager.startMonitoringVisits()"))
        await settled { recorder.events.count == 3 }
        #expect(recorder.events == ["fail beacons 5", "ranging 16", "deferred 11"])
        #expect(manager.monitoredRegions.isEmpty && manager.rangedBeaconConstraints.isEmpty)
        manager.stopMonitoringVisits()
    }

    @Test func aMonitorsBeaconConditionWarnsThatItIsAStub() async {
        let name = "page-stub-\(UUID().uuidString)"
        let monitor = await CLMonitor(name)
        await monitor.add(CLMonitor.BeaconIdentityCondition(uuid: UUID(), major: 2), identifier: "door")
        #expect(_WebStub.hasWarned("CLMonitor.add(_:identifier:)"))
        let event = await monitor.record(for: "door")?.lastEvent
        #expect(event?.conditionUnsupported == true && event?.state == .unknown)
        await monitor.remove("door")
        #expect(await monitor.identifiers.isEmpty)
    }
}
#endif
