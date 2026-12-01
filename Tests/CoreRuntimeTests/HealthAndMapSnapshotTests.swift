// GoCycling's health sync, ride share card and route map: a page has no health store, so health
// data is unavailable and a save fails after the call returns; quantities convert between units
// of a kind; a map snapshot fails as no tiles can be loaded; the projection's scale is Web
// Mercator's; a map view's visible map rect is its region; and a picker shown as a navigation
// link picks as a menu does.
import Testing
import SwiftUI
import MapKit
import HealthKit
import UIKit
#if !os(WASI)
import Foundation
#endif

@Suite @MainActor struct HealthAndMapSnapshotTests {
    @Test func aPageHasNoHealthData() async throws {
        #expect(!HKHealthStore.isHealthDataAvailable())
        let distance = try #require(HKObjectType.quantityType(forIdentifier: .distanceCycling))
        #expect(distance == HKQuantityType(.distanceCycling))
        #expect(distance.identifier == "HKQuantityTypeIdentifierDistanceCycling")
        #expect(distance.aggregationStyle == .cumulative)
        #expect(HKQuantityType(.heartRate).aggregationStyle == .discreteArithmetic)
        // A set of quantity types is a set of sample types, as an app passes it.
        let toShare = Set([distance])
        #expect(toShare.contains(HKQuantityType(.distanceCycling)))

        let store = HKHealthStore()
        #expect(store.authorizationStatus(for: distance) == .notDetermined)
        let answer: (Bool, HKError.Code?) = await withCheckedContinuation { continuation in
            store.requestAuthorization(toShare: toShare, read: nil) { success, error in
                continuation.resume(returning: (success, (error as? HKError)?.code))
            }
        }
        #expect(answer.0 == false && answer.1 == .errorHealthDataUnavailable)

        let sample = HKQuantitySample(type: distance, quantity: HKQuantity(unit: .meter(), doubleValue: 1609.344),
                                      start: Date(timeIntervalSince1970: 0), end: Date(timeIntervalSince1970: 600))
        #expect(sample.quantityType == distance && sample.sampleType == distance)
        let saved: Bool = await withCheckedContinuation { continuation in
            store.save(sample) { success, _ in continuation.resume(returning: success) }
        }
        #expect(!saved)
    }

    @Test func quantitiesConvertWithinAKind() {
        let ride = HKQuantity(unit: .meter(), doubleValue: 1609.344)
        #expect(ride.doubleValue(for: .mile()) == 1)
        #expect(abs(ride.doubleValue(for: .meterUnit(with: .kilo)) - 1.609344) < 1e-12)
        #expect(ride.is(compatibleWith: .foot()))
        #expect(!ride.is(compatibleWith: .kilocalorie()))
        #expect(abs(HKQuantity(unit: .kilocalorie(), doubleValue: 1).doubleValue(for: .jouleUnit(with: .kilo)) - 4.184) < 1e-12)
        #expect(HKQuantity(unit: .hour(), doubleValue: 1).doubleValue(for: .minute()) == 60)
        #expect(HKUnit(from: "mi") == .mile())
        #expect(HKQuantity(unit: .mile(), doubleValue: 1) == ride)
        #expect(HKQuantity(unit: .meter(), doubleValue: 1).compare(HKQuantity(unit: .foot(), doubleValue: 1)) == .orderedDescending)
    }

    @Test func aSnapshotFailsAsNoTilesLoad() async {
        let options = MKMapSnapshotter.Options()
        options.mapRect = MKMapRect(x: 1000, y: 2000, width: 300, height: 400)
        options.size = CGSize(width: 1080, height: 1080)
        options.pointOfInterestFilter = .excludingAll
        let snapshotter = MKMapSnapshotter(options: options)
        let failed: MKError.Code? = await withCheckedContinuation { continuation in
            snapshotter.start(with: .main) { snapshot, error in
                continuation.resume(returning: snapshot == nil ? (error as? MKError)?.code : nil)
            }
        }
        #expect(failed == .serverFailure)
        #expect(!snapshotter.isLoading)
    }

    @Test func theProjectionsScale() {
        // At the equator one meter is the world's width over the equator's length.
        #expect(abs(MKMapPointsPerMeterAtLatitude(0) - MKMapSize.world.width / (2 * Double.pi * 6_378_137)) < 1e-9)
        // At 60° a meter takes twice the map points.
        #expect(abs(MKMapPointsPerMeterAtLatitude(60) / MKMapPointsPerMeterAtLatitude(0) - 2) < 1e-9)
        #expect(abs(MKMetersPerMapPointAtLatitude(60) * MKMapPointsPerMeterAtLatitude(60) - 1) < 1e-12)
    }

    @Test func theVisibleMapRectIsTheRegion() {
        let map = MKMapView(frame: CGRect(x: 0, y: 0, width: 200, height: 200))
        let rect = MKMapRect(MKMapPoint(CLLocationCoordinate2D(latitude: 43.7, longitude: -79.4)), side: 20_000)
        map.setVisibleMapRect(rect, animated: false)
        #expect(abs(map.visibleMapRect.midX - rect.midX) < 1 && abs(map.visibleMapRect.midY - rect.midY) < 1)
        #expect(abs(map.visibleMapRect.width - rect.width) < 1)
        // Far from the equator the rect comes back whole: its southern edge stays at 40° N.
        let north = MKMapPoint(CLLocationCoordinate2D(latitude: 70, longitude: -15))
        let south = MKMapPoint(CLLocationCoordinate2D(latitude: 40, longitude: 15))
        let tall = MKMapRect(x: north.x, y: north.y, width: south.x - north.x, height: south.y - north.y)
        map.setVisibleMapRect(tall, animated: false)
        let shown = map.visibleMapRect
        #expect(abs(shown.minY - tall.minY) < 1 && abs(shown.maxY - tall.maxY) < 1, "\(shown) for \(tall)")
        #expect(abs(shown.minX - tall.minX) < 1 && abs(shown.maxX - tall.maxX) < 1)
        // Padding grows the rect by the padding's share of the view: half the view each side here.
        map.setVisibleMapRect(rect, edgePadding: UIEdgeInsets(top: 50, left: 50, bottom: 50, right: 50), animated: false)
        #expect(abs(map.visibleMapRect.width - 2 * rect.width) < 1)
        #expect(abs(map.visibleMapRect.midX - rect.midX) < 1)
    }

    @Test func aNavigationLinkPickerPicksAsAMenu() {
        #expect(NavigationLinkPickerStyle()._kind == MenuPickerStyle()._kind)
        _ = Picker("Units", selection: .constant(0)) { Text("Metric").tag(0) }.pickerStyle(.navigationLink)
    }
}

private extension MKMapRect {
    init(_ center: MKMapPoint, side: Double) {
        self.init(x: center.x - side / 2, y: center.y - side / 2, width: side, height: side)
    }
}
