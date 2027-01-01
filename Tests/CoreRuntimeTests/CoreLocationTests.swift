// CoreLocation (pf-corelocation) against a fake browser: authorization as the browser's prompt
// and permission, the one-shot request, updates with a distance filter, circular regions
// entered and left, live updates, CLMonitor's conditions, the iOS 18 sessions' diagnostics,
// and the geocoder's no-service answer. Without a host:
// location services are off, a request answers denied and updates fail.
import Testing
import CoreLocation

#if !os(WASI)
@Suite(.serialized) @MainActor struct CoreLocationTests {
    class Recorder: NSObject, CLLocationManagerDelegate {
        var statuses: [CLAuthorizationStatus] = []
        var changes = 0
        var locations: [CLLocationCoordinate2D] = []
        var errors: [CLError.Code] = []
        var events: [String] = []
        func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) { changes += 1 }
        func locationManager(_ manager: CLLocationManager, didChangeAuthorization status: CLAuthorizationStatus) { statuses.append(status) }
        func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
            self.locations += locations.map(\.coordinate)
        }
        func locationManager(_ manager: CLLocationManager, didFailWithError error: any Error) {
            if let error = error as? CLError { errors.append(error.code) }
        }
        func locationManager(_ manager: CLLocationManager, didStartMonitoringFor region: CLRegion) { events.append("start \(region.identifier)") }
        func locationManager(_ manager: CLLocationManager, didDetermineState state: CLRegionState, for region: CLRegion) {
            events.append("state \(region.identifier) \(state.rawValue)")
        }
        func locationManager(_ manager: CLLocationManager, didEnterRegion region: CLRegion) { events.append("enter \(region.identifier)") }
        func locationManager(_ manager: CLLocationManager, didExitRegion region: CLRegion) { events.append("exit \(region.identifier)") }
        func locationManager(_ manager: CLLocationManager, monitoringDidFailFor region: CLRegion?, withError error: any Error) {
            events.append("fail \(region?.identifier ?? "") \((error as? CLError)?.code.rawValue ?? -1)")
        }
        func locationManager(_ manager: CLLocationManager, didFailRangingFor beaconConstraint: CLBeaconIdentityConstraint, error: any Error) {
            events.append("ranging \((error as? CLError)?.code.rawValue ?? -1)")
        }
    }

    /// The browser: a permission state, pending one-shot requests and live watches.
    final class Browser {
        nonisolated(unsafe) static var state: String? = "prompt"
        nonisolated(unsafe) static var requests: [(highAccuracy: Bool, completion: _CoreLocationHost.Update)] = []
        nonisolated(unsafe) static var watches: [Int: (highAccuracy: Bool, update: _CoreLocationHost.Update)] = [:]
        nonisolated(unsafe) static var cleared: [Int] = []
        nonisolated(unsafe) static var nextID = 1
        /// Delivered to each new watch, after the call that made it returns.
        nonisolated(unsafe) static var queued: [Result<_CoreLocationHost.Position, _CoreLocationHost.Failure>] = []

        static func install() {
            state = "prompt"
            requests = []
            watches = [:]
            cleared = []
            queued = []
            _CoreLocationHost.permission = { Browser.state }
            _CoreLocationHost.locate = { high, completion in Browser.requests.append((high, completion)) }
            _CoreLocationHost.watch = { high, update in
                let id = Browser.nextID
                Browser.nextID += 1
                Browser.watches[id] = (high, update)
                let queued = Browser.queued
                if !queued.isEmpty { Task { @MainActor in for result in queued { update(result) } } }
                return id
            }
            _CoreLocationHost.clearWatch = { id in Browser.cleared.append(id); Browser.watches[id] = nil }
        }

        static func remove() {
            _CoreLocationHost.permission = nil
            _CoreLocationHost.locate = nil
            _CoreLocationHost.watch = nil
            _CoreLocationHost.clearWatch = nil
        }

        static func position(_ latitude: Double, _ longitude: Double) -> _CoreLocationHost.Position {
            _CoreLocationHost.Position(latitude: latitude, longitude: longitude, accuracy: 5, altitude: 12, altitudeAccuracy: 3,
                                       heading: .nan, speed: 1.5, timestamp: 1_700_000_000_000)
        }

        @MainActor static func answerRequest(_ result: Result<_CoreLocationHost.Position, _CoreLocationHost.Failure>) {
            requests.removeFirst().completion(result)
        }

        @MainActor static func move(to latitude: Double, _ longitude: Double) {
            for watch in watches.values { watch.update(.success(position(latitude, longitude))) }
        }
    }

    /// Callbacks are main-actor tasks after the call returns: waits, bounded, until `condition` holds.
    private func settled(_ condition: () -> Bool) async {
        for _ in 0..<200 where !condition() { await Task.yield() }
    }

    private func manager(_ recorder: Recorder) async -> CLLocationManager {
        let manager = CLLocationManager()
        manager.delegate = recorder
        await settled { recorder.changes == 1 }
        return manager
    }

    /// Compass readings from the browser, filtered by `headingFilter`, with no true heading.
    @Test func headingsFollowTheBrowsersCompass() async {
        final class HeadingRecorder: NSObject, CLLocationManagerDelegate {
            var headings: [CLHeading] = []
            var errors: [CLError.Code] = []
            func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) { headings.append(newHeading) }
            func locationManager(_ manager: CLLocationManager, didFailWithError error: any Error) {
                if let error = error as? CLError { errors.append(error.code) }
            }
        }
        _CoreLocationHost.headingAvailable = nil
        _CoreLocationHost.watchHeading = nil
        let recorder = HeadingRecorder()
        let manager = CLLocationManager()
        manager.delegate = recorder
        #expect(!CLLocationManager.headingAvailable())
        manager.startUpdatingHeading()
        await settled { !recorder.errors.isEmpty }
        #expect(recorder.errors == [.headingFailure])
        nonisolated(unsafe) var update: (@MainActor (_CoreLocationHost.Heading) -> Void)?
        nonisolated(unsafe) var cleared: [Int] = []
        _CoreLocationHost.headingAvailable = { true }
        _CoreLocationHost.watchHeading = { given in update = given; return 7 }
        _CoreLocationHost.clearHeadingWatch = { cleared.append($0) }
        defer {
            _CoreLocationHost.headingAvailable = nil
            _CoreLocationHost.watchHeading = nil
            _CoreLocationHost.clearHeadingWatch = nil
        }
        #expect(CLLocationManager.headingAvailable())
        manager.headingFilter = 5
        manager.startUpdatingHeading()
        update?(.init(magnetic: 90, accuracy: 10))
        update?(.init(magnetic: 93, accuracy: 10))    // under the filter
        update?(.init(magnetic: 358, accuracy: -1))   // 92 degrees the other way round
        update?(.init(magnetic: 2, accuracy: -1))     // 4 degrees across north: under the filter
        #expect(recorder.headings.map(\.magneticHeading) == [90, 358])
        #expect(recorder.headings.map(\.headingAccuracy) == [10, 25] && recorder.headings.allSatisfy { $0.trueHeading == -1 })
        #expect(manager.heading?.magneticHeading == 358)
        manager.stopUpdatingHeading()
        #expect(cleared == [7])
    }

    @Test func withoutAHostServicesAreOffAndUpdatesFail() async {
        Browser.remove()
        CLLocationManager._resetForTesting()
        let recorder = Recorder()
        let manager = await manager(recorder)
        #expect(!CLLocationManager.locationServicesEnabled())
        #expect(recorder.statuses == [.notDetermined])   // setting the delegate reports the status
        manager.requestWhenInUseAuthorization()
        await settled { recorder.statuses.count == 2 }
        #expect(recorder.statuses == [.notDetermined, .denied] && manager.authorizationStatus == .denied)
        manager.startUpdatingLocation()
        manager.requestLocation()
        await settled { recorder.errors.count == 2 }
        #expect(recorder.errors == [.denied, .denied] && manager.location == nil)
        manager.startMonitoring(for: CLCircularRegion(center: CLLocationCoordinate2D(), radius: 100, identifier: "home"))
        await settled { !recorder.events.isEmpty }
        #expect(recorder.events == ["fail home 5"])
    }

    @Test func thePromptGrantsAndUpdatesFollowTheBrowser() async {
        Browser.install()
        CLLocationManager._resetForTesting()
        let recorder = Recorder()
        let manager = await manager(recorder)
        #expect(CLLocationManager.locationServicesEnabled() && manager.authorizationStatus == .notDetermined)
        manager.requestWhenInUseAuthorization()
        #expect(Browser.requests.count == 1 && Browser.requests[0].highAccuracy == false)
        Browser.answerRequest(.success(Browser.position(51.5, -0.12)))
        #expect(recorder.statuses == [.notDetermined, .authorizedWhenInUse] && recorder.changes == 2)
        // The prompt's position is the manager's location; it is not an update.
        #expect(manager.location?.coordinate == CLLocationCoordinate2D(latitude: 51.5, longitude: -0.12) && recorder.locations.isEmpty)
        #expect(manager.location?.altitude == 12 && manager.location?.verticalAccuracy == 3 && manager.location?.speed == 1.5)
        #expect(manager.location?.course == -1 && manager.location?.timestamp == Date(timeIntervalSince1970: 1_700_000_000))

        manager.distanceFilter = 100
        manager.startUpdatingLocation()
        #expect(Browser.watches.count == 1 && Browser.watches.values.first?.highAccuracy == true)
        Browser.move(to: 0, 0)
        Browser.move(to: 0, 0.0005)   // about 56 m: filtered
        Browser.move(to: 0, 0.002)    // about 222 m from the last delivered
        #expect(recorder.locations == [CLLocationCoordinate2D(latitude: 0, longitude: 0), CLLocationCoordinate2D(latitude: 0, longitude: 0.002)])
        let id = Browser.watches.keys.first!
        manager.stopUpdatingLocation()
        #expect(Browser.cleared == [id] && Browser.watches.isEmpty)

        manager.desiredAccuracy = kCLLocationAccuracyKilometer
        manager.requestLocation()
        #expect(Browser.requests.count == 1 && Browser.requests[0].highAccuracy == false)
        Browser.answerRequest(.failure(.timeout))
        #expect(recorder.errors == [.locationUnknown])
    }

    @Test func aRefusalIsDeniedAndThePermissionAPIWins() async {
        Browser.install()
        CLLocationManager._resetForTesting()
        let recorder = Recorder()
        let manager = await manager(recorder)
        manager.requestAlwaysAuthorization()
        Browser.answerRequest(.failure(.denied))
        #expect(manager.authorizationStatus == .denied && recorder.statuses == [.notDetermined, .denied])
        manager.requestWhenInUseAuthorization()   // decided: no second prompt
        #expect(Browser.requests.isEmpty)
        manager.requestLocation()
        Browser.answerRequest(.failure(.denied))
        let error = CLError(recorder.errors.first ?? .network)
        #expect(CLError.denied ~= error)
        // The user allows it in the browser's settings: the Permissions API reports the change.
        Browser.state = "granted"
        _CoreLocationHost.permissionDidChange()
        #expect(recorder.statuses.last == .authorizedWhenInUse && CLLocationManager.authorizationStatus() == .authorizedWhenInUse)
        _CoreLocationHost.permissionDidChange()   // unchanged: nothing reported
        #expect(recorder.statuses.count == 3)
    }

    @Test func circularRegionsAreEnteredAndLeft() async {
        Browser.install()
        CLLocationManager._resetForTesting()
        Browser.state = "granted"
        let recorder = Recorder()
        let manager = await manager(recorder)
        #expect(CLLocationManager.isMonitoringAvailable(for: CLCircularRegion.self) && !CLLocationManager.isMonitoringAvailable(for: CLBeaconRegion.self))
        let office = CLCircularRegion(center: CLLocationCoordinate2D(latitude: 10, longitude: 10), radius: 200, identifier: "office")
        office.notifyOnEntry = true
        manager.startMonitoring(for: office)
        await settled { !recorder.events.isEmpty }
        #expect(recorder.events == ["start office"] && manager.monitoredRegions.count == 1 && Browser.watches.count == 1)
        Browser.move(to: 10, 10.001)   // about 110 m from the centre: inside, first known state
        Browser.move(to: 10, 10.01)    // about 1.1 km: left
        Browser.move(to: 10, 10)       // back
        #expect(recorder.events == ["start office", "state office 1", "exit office", "state office 2", "enter office", "state office 1"])
        #expect(recorder.locations.isEmpty)   // regions alone deliver no locations
        manager.stopMonitoring(for: office)
        #expect(Browser.watches.isEmpty && manager.monitoredRegions.isEmpty)

        recorder.events = []
        let beacons = CLBeaconRegion(uuid: UUID(), major: 1, identifier: "beacons")
        manager.startMonitoring(for: beacons)
        manager.startRangingBeacons(satisfying: beacons.beaconIdentityConstraint)
        await settled { recorder.events.count == 2 }
        #expect(recorder.events == ["fail beacons 5", "ranging 16"] && beacons.major == NSNumber(value: 1) && beacons.minor == nil)
    }

    /// Stops monitoring every region it is told it left, from inside the callback.
    final class Leaver: Recorder {
        override func locationManager(_ manager: CLLocationManager, didExitRegion region: CLRegion) {
            super.locationManager(manager, didExitRegion: region)
            manager.stopMonitoring(for: region)
        }
    }

    @Test func aRegionCallbackCanStopMonitoring() async {
        Browser.install()
        CLLocationManager._resetForTesting()
        Browser.state = "granted"
        let recorder = Leaver()
        let manager = await manager(recorder)
        let near = CLCircularRegion(center: CLLocationCoordinate2D(latitude: 10, longitude: 10), radius: 200, identifier: "near")
        let wide = CLCircularRegion(center: CLLocationCoordinate2D(latitude: 10, longitude: 10), radius: 500, identifier: "wide")
        manager.startMonitoring(for: near)
        manager.startMonitoring(for: wide)
        await settled { recorder.events.count == 2 }
        Browser.move(to: 10, 10)        // inside both
        Browser.move(to: 10, 10.01)     // about 1.1 km: out of both, and each exit stops its region
        Browser.move(to: 10, 10.0201)   // a later position finds nothing left to report
        #expect(recorder.events == ["start near", "start wide", "state near 1", "state wide 1", "exit near", "exit wide"])
        #expect(manager.monitoredRegions.isEmpty && Browser.watches.isEmpty)
    }

    @Test func liveUpdatesYieldTheBrowsersPositions() async throws {
        Browser.install()
        CLLocationManager._resetForTesting()
        Browser.queued = [.success(Browser.position(1, 2)), .failure(.denied)]
        var seen: [CLLocationUpdate] = []
        for try await update in CLLocationUpdate.liveUpdates(.fitness) {
            seen.append(update)
            if seen.count == 2 { break }
        }
        #expect(seen.count == 2 && Browser.nextID > 1)
        #expect(seen.first?.location?.coordinate == CLLocationCoordinate2D(latitude: 1, longitude: 2) && seen.first?.authorizationDenied == false)
        #expect(seen.last?.location == nil && seen.last?.authorizationDenied == true)
        // Leaving the loop ends the browser's watch.
        await settled { Browser.watches.isEmpty }
        #expect(Browser.watches.isEmpty && Browser.cleared.count == 1)
    }

    @Test func aMonitorReportsCircularConditionsFromTheBrowsersPositions() async {
        Browser.install()
        CLLocationManager._resetForTesting()
        let monitor = await CLMonitor("places")
        let home = CLMonitor.CircularGeographicCondition(center: CLLocationCoordinate2D(latitude: 0, longitude: 0), radius: 1000)
        await monitor.add(home, identifier: "home")
        await monitor.add(CLMonitor.BeaconIdentityCondition(uuid: UUID(), major: 1), identifier: "beacon")
        #expect(await monitor.identifiers == ["home", "beacon"] && Browser.watches.count == 1)
        var seen: [CLMonitor.Event] = []
        for await event in await monitor.events {
            seen.append(event)
            if seen.count == 1 { Browser.move(to: 0, 0.005) }
            if seen.count == 2 { Browser.move(to: 0, 0.02) }
            if seen.count == 3 { break }
        }
        // A page has no beacons; the circle is entered, then left.
        #expect(seen.map(\.identifier) == ["beacon", "home", "home"])
        #expect(seen[0].conditionUnsupported && seen[0].state == .unknown)
        #expect(seen[1].state == .satisfied && seen[2].state == .unsatisfied && !seen[2].authorizationDenied)
        #expect(await monitor.record(for: "home")?.lastEvent.state == .unsatisfied)
        #expect(await monitor.record(for: "home")?.condition is CLMonitor.CircularGeographicCondition)
        // Made again with the same name, a monitor finds the conditions.
        let again = await CLMonitor("places")
        #expect(await again.identifiers == ["home", "beacon"])
        await again.remove("home")
        await monitor.remove("home")
        #expect(await monitor.identifiers == ["beacon"])
        #expect(await monitor.record(for: "home") == nil)
        await settled { Browser.watches.isEmpty }
        #expect(Browser.watches.isEmpty)
    }

    @Test func aMonitorFindsItsConditionsAfterAReload() async {
        Browser.install()
        CLLocationManager._resetForTesting()
        let name = "reload-\(UUID().uuidString)"
        let monitor = await CLMonitor(name)
        let park = CLMonitor.CircularGeographicCondition(center: CLLocationCoordinate2D(latitude: 1, longitude: 2), radius: 300)
        await monitor.add(park, identifier: "park", assuming: .unsatisfied)
        let beacon = UUID()
        await monitor.add(CLMonitor.BeaconIdentityCondition(uuid: beacon, major: 3), identifier: "door")
        let before = await monitor.record(for: "park")?.lastEvent
        // A reload: the page's own records are gone, the defaults keep theirs.
        CLMonitor._forgetPageRecords()
        let reloaded = await CLMonitor(name)
        #expect(await reloaded.identifiers == ["park", "door"])
        let circle = await reloaded.record(for: "park")?.condition as? CLMonitor.CircularGeographicCondition
        #expect(circle?.center == park.center && circle?.radius == 300)
        #expect(await reloaded.record(for: "park")?.lastEvent.state == before?.state)
        let restored = await reloaded.record(for: "park")?.lastEvent.date
        #expect(abs((restored ?? .distantPast).timeIntervalSince(before?.date ?? .distantFuture)) < 0.001)
        let door = await reloaded.record(for: "door")
        #expect((door?.condition as? CLMonitor.BeaconIdentityCondition)?.uuid == beacon && door?.lastEvent.conditionUnsupported == true)
        // Removing every condition leaves nothing for the next reload.
        await reloaded.remove("park")
        await reloaded.remove("door")
        CLMonitor._forgetPageRecords()
        #expect(await CLMonitor(name).identifiers.isEmpty)
        await settled { Browser.watches.isEmpty }
    }

    @Test func aMonitorWithoutAHostSaysLocationIsDenied() async {
        Browser.remove()
        CLLocationManager._resetForTesting()
        let monitor = await CLMonitor("offline")
        await monitor.add(CLMonitor.CircularGeographicCondition(center: CLLocationCoordinate2D(latitude: 0, longitude: 0), radius: 50),
                          identifier: "spot", assuming: .unsatisfied)
        for await event in await monitor.events {
            #expect(event.identifier == "spot" && event.authorizationDenied && event.authorizationDeniedGlobally && event.state == .unsatisfied)
            break
        }
    }

    @Test func aServiceSessionAsksTheBrowserAndReportsItsAnswer() async {
        Browser.install()
        CLLocationManager._resetForTesting()
        let session = CLServiceSession(authorization: .whenInUse)
        #expect(Browser.requests.count == 1)
        var seen: [CLServiceSession.Diagnostic] = []
        for await diagnostic in session.diagnostics {
            seen.append(diagnostic)
            if seen.count == 1 {
                Browser.state = "denied"
                Browser.answerRequest(.failure(.denied))
            }
            if seen.count == 2 { break }
        }
        #expect(seen.first?.authorizationRequestInProgress == true && seen.first?.authorizationDenied == false)
        #expect(seen.last?.authorizationDenied == true && seen.last?.authorizationDeniedGlobally == false)
        session.invalidate()
        Browser.remove()
        CLLocationManager._resetForTesting()
        let background = CLBackgroundActivitySession()
        for await diagnostic in background.diagnostics {
            #expect(diagnostic.authorizationDenied && diagnostic.authorizationDeniedGlobally)
            break
        }
        background.invalidate()
    }

    @Test func conditionsEncodeAndPushesAreUnsupported() async throws {
        let circle = CLMonitor.CircularGeographicCondition(center: CLLocationCoordinate2D(latitude: 1, longitude: 2), radius: 30)
        let decoded = try JSONDecoder().decode(CLMonitor.CircularGeographicCondition.self, from: JSONEncoder().encode(circle))
        #expect(decoded.center == circle.center && decoded.radius == 30)
        let beacon = CLMonitor.BeaconIdentityCondition(uuid: UUID(), major: 3, minor: 4)
        let decodedBeacon = try JSONDecoder().decode(CLMonitor.BeaconIdentityCondition.self, from: JSONEncoder().encode(beacon))
        #expect(decodedBeacon.uuid == beacon.uuid && decodedBeacon.major == 3 && decodedBeacon.minor == 4)
        do {
            _ = try await CLLocationManager().startMonitoringLocationPushes()
            Issue.record("location pushes started in a page")
        } catch {
            #expect((error as? CLLocationPushServiceError)?.code == .unsupportedPlatform)
        }
        #expect(CLLocationPushServiceError(.unsupportedPlatform).errorCode == 4 && CLLocationPushServiceError.errorDomain == CLLocationPushServiceErrorDomain)
        #expect(CLMonitor.Event.State.unsatisfied.rawValue == 2 && CLServiceSession.AuthorizationRequirement.always != .whenInUse)
        #expect(CLLocationUpdate.LiveConfiguration.fitness == .fitness && CLLocationUpdate.LiveConfiguration.fitness != .airborne)
        #expect(CLError(.regionMonitoringFailure).alternateRegion == nil)
    }

    @Test func theGeocoderHasNoServiceAndCancels() async {
        let geocoder = CLGeocoder()
        var answers: [CLError.Code] = []
        geocoder.geocodeAddressString("1 Infinite Loop") { placemarks, error in
            #expect(placemarks == nil)
            answers.append((error as? CLError)?.code ?? .locationUnknown)
        }
        #expect(geocoder.isGeocoding)
        await settled { !answers.isEmpty }
        #expect(answers == [.network] && !geocoder.isGeocoding)
        geocoder.reverseGeocodeLocation(CLLocation(latitude: 1, longitude: 2)) { _, error in answers.append((error as? CLError)?.code ?? .locationUnknown) }
        geocoder.cancelGeocode()
        for _ in 0..<20 { await Task.yield() }
        #expect(answers == [.network, .geocodeCanceled])
        do {
            _ = try await CLGeocoder().geocodeAddressString("Cupertino")
            Issue.record("geocoded without a service")
        } catch {
            #expect(error as? CLError == CLError(.network))
        }
        let placemark = CLPlacemark(placemark: CLPlacemark(location: CLLocation(latitude: 1, longitude: 2), name: "Park", locality: "Town"))
        #expect(placemark.name == "Park" && placemark.locality == "Town" && placemark.location?.coordinate.latitude == 1)
    }

    @Test func valuesMatchApplesShapes() {
        let location = CLLocation(coordinate: CLLocationCoordinate2D(latitude: 37.33233141, longitude: -122.0312186), altitude: 10,
                                  horizontalAccuracy: 5, verticalAccuracy: 2, course: 90, speed: 3, timestamp: Date(timeIntervalSince1970: 0))
        #expect(location.course == 90 && location.speed == 3 && location.courseAccuracy == -1 && location.floor == nil)
        #expect(location.description.hasPrefix("<+37.33233141,-122.03121860> +/- 5.00m (speed 3.00 mps / course 90.00) @ "))
        #expect(CLLocation(latitude: 1, longitude: 2).horizontalAccuracy == 0 && CLLocation(latitude: 1, longitude: 2).speed == -1)
        // `CLLocation()` is at 0, 0 (LocationProvider starts from one).
        let empty = CLLocation()
        #expect(empty.coordinate.latitude == 0 && empty.coordinate.longitude == 0 && empty.speed == -1)
        #expect(CLLocationCoordinate2DMake(1, 2) == CLLocationCoordinate2D(latitude: 1, longitude: 2))
        #expect(CLAuthorizationStatus.authorizedWhenInUse.rawValue == 4 && CLActivityType.fitness.rawValue == 3 && CLDeviceOrientation.faceDown.rawValue == 6)
        #expect(CLError.Code.geocodeFoundNoResult.rawValue == 8 && CLError.errorDomain == kCLErrorDomain && CLError(.network).errorCode == 2)
        #expect(CLError(.denied) == CLError(.denied) && CLError(.denied) != CLError(.network))
        let region = CLCircularRegion(center: CLLocationCoordinate2D(latitude: 0, longitude: 0), radius: 1000, identifier: "r")
        #expect(region.contains(CLLocationCoordinate2D(latitude: 0, longitude: 0.005)) && !region.contains(CLLocationCoordinate2D(latitude: 0, longitude: 0.02)))
        let uuid = UUID()
        #expect(CLBeaconIdentityConstraint(uuid: uuid, major: 1) == CLBeaconIdentityConstraint(uuid: uuid, major: 1))
        #expect(CLBeaconIdentityConstraint(uuid: uuid, major: 1) != CLBeaconIdentityConstraint(uuid: uuid, major: 1, minor: 2))
        #expect(kCLLocationAccuracyBest == -1 && kCLLocationAccuracyHundredMeters == 100 && CLLocationDistanceMax > 1e300)
    }
}

private final class PushHandler: CLLocationPushServiceExtension, @unchecked Sendable {
    var payloads: [String] = []
    func didReceiveLocationPushPayload(_ payload: [String: Any], completion: @escaping () -> Void) {
        payloads.append(payload["kind"] as? String ?? "")
        completion()
    }
}

/// An extension that implements only the async form, as Apple's documentation allows.
private final class AsyncPushHandler: NSObject, CLLocationPushServiceExtension, @unchecked Sendable {
    var payloads: [String] = []
    func didReceiveLocationPushPayload(_ payload: [String: Any]) async {
        payloads.append(payload["kind"] as? String ?? "")
    }
    func serviceExtensionWillTerminate() {}
}

@Suite struct CoreLocationPushTests {
    @Test func anAsyncOnlyExtensionAnswersTheCompletionForm() async {
        let handler = AsyncPushHandler()
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            handler.didReceiveLocationPushPayload(["kind": "share"]) { done.resume() }
        }
        await handler.didReceiveLocationPushPayload(["kind": "find"])
        #expect(handler.payloads == ["share", "find"])
    }

    @Test func pushExtensionsHandlePayloadsTheyAreGiven() async {
        let handler = PushHandler()
        await handler.didReceiveLocationPushPayload(["kind": "find"])
        handler.serviceExtensionWillTerminate()
        #expect(handler.payloads == ["find"])
    }
}
#endif
