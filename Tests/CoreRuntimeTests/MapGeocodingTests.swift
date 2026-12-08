// iOS 26 geocoding (Sources/MapKit/MKGeocoding.swift): requests fail as Apple's do with no
// geocoding service, after the call returns, and addresses read from what an item was made with.
import Testing
import SwiftUI
import MapKit

#if !os(WASI)
@Suite @MainActor struct MapGeocodingTests {
    private func settle() async { for _ in 0..<20 { await Task.yield() } }

    private var cupertino: MKMapItem {
        MKMapItem(placemark: MKPlacemark(coordinate: CLLocationCoordinate2D(latitude: 37.3349, longitude: -122.009),
                                         addressDictionary: ["Street": "1 Apple Park Way", "City": "Cupertino", "State": "CA",
                                                             "ZIP": "95014", "Country": "United States", "CountryCode": "US"]))
    }

    /// OscarWeather's location naming: a reverse geocode whose failure leaves the name empty.
    @Test func aReverseGeocodeFailsWithoutAService() async {
        #expect(MKReverseGeocodingRequest(location: CLLocation(latitude: 200, longitude: 0)) == nil)
        guard let request = MKReverseGeocodingRequest(location: CLLocation(latitude: 52.52, longitude: 13.405)) else {
            Issue.record("a valid location made no request")
            return
        }
        #expect(request.location.coordinate.latitude == 52.52 && !request.isLoading && !request.isCancelled)
        let item = try? await request.mapItems.first
        #expect(item == nil)
        do {
            _ = try await request.mapItems
            Issue.record("geocoded without a service")
        } catch {
            #expect(error as? MKError == MKError(.serverFailure))
        }
        var answers: [MKError.Code] = []
        request.getMapItems { items, error in
            #expect(items == nil)
            answers.append((error as? MKError)?.code ?? .decodingFailed)
        }
        #expect(answers.isEmpty && request.isLoading)
        await settle()
        #expect(answers == [.serverFailure] && !request.isLoading)
        // A cancelled request's handler never hears, and later loads fail as unknown.
        request.getMapItems { _, _ in answers.append(.decodingFailed) }
        request.cancel()
        await settle()
        #expect(answers == [.serverFailure] && request.isCancelled)
        await #expect(throws: MKError(.unknown)) { _ = try await request.mapItems }
    }

    @Test func aGeocodeNeedsAnAddress() async {
        #expect(MKGeocodingRequest(addressString: "") == nil)
        let request = MKGeocodingRequest(addressString: "1 Apple Park Way, Cupertino")
        request?.region = MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: 37.33, longitude: -122.0),
                                             latitudinalMeters: 5000, longitudinalMeters: 5000)
        #expect(request?.addressString == "1 Apple Park Way, Cupertino" && request?.region != nil)
        await #expect(throws: MKError(.serverFailure)) { _ = try await request?.mapItems }
    }

    @Test func anItemsAddressComesFromItsPlacemark() {
        let item = cupertino
        #expect(item.address?.fullAddress == "1 Apple Park Way, Cupertino, CA 95014, United States")
        #expect(item.address?.shortAddress == "1 Apple Park Way, Cupertino")
        let address = item.addressRepresentations
        #expect(address?.cityName == "Cupertino" && address?.regionName == "United States" && address?.regionCode == "US")
        #expect(address?.region?.identifier == "US")
        #expect(address?.cityWithContext == "Cupertino, CA" && address?.cityWithContext(.full) == "Cupertino, CA, United States")
        #expect(address?.fullAddress(includingRegion: false, singleLine: true) == "1 Apple Park Way, Cupertino, CA 95014")
        #expect(address?.fullAddress(includingRegion: true, singleLine: false) == "1 Apple Park Way\nCupertino\nCA 95014\nUnited States")
        // OscarWeather's town name: the city unless the short address names another town.
        let town = address?.cityName ?? ""
        #expect(town == "Cupertino" && item.location.coordinate.longitude == -122.009)
    }

    @Test func anItemMadeWithAnAddressKeepsIt() {
        let coordinate = CLLocationCoordinate2D(latitude: 48.8584, longitude: 2.2945)
        let plain = MKMapItem(coordinate: coordinate, name: "Pin")
        #expect(plain.address == nil && plain.addressRepresentations == nil)
        #expect(MKAddress(fullAddress: "", shortAddress: nil) == nil)
        let address = MKAddress(fullAddress: "Champ de Mars, 5 Av. Anatole France, 75007 Paris, France", shortAddress: "Paris")
        let item = MKMapItem(location: CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude), address: address)
        #expect(item.address === address && item.address?.shortAddress == "Paris" && item.addressRepresentations == nil)
        #expect(item.location.coordinate.latitude == 48.8584 && item.name == nil)
    }

    @Test func itemKeepsItsLocationsMeasurements() {
        let input = CLLocation(coordinate: CLLocationCoordinate2D(latitude: 48.8584, longitude: 2.2945), altitude: 42,
                               horizontalAccuracy: 5, verticalAccuracy: 8, timestamp: Date(timeIntervalSince1970: 123456))
        let item = MKMapItem(location: input, address: nil)
        #expect(item.location.coordinate.latitude == 48.8584 && item.location.coordinate.longitude == 2.2945)
        #expect(item.location.altitude == 42 && item.location.horizontalAccuracy == 5 && item.location.verticalAccuracy == 8)
        #expect(item.location.timestamp == Date(timeIntervalSince1970: 123456))
        #expect(item.coordinate.latitude == 48.8584 && item.placemark.thoroughfare == nil)
    }
}
#endif
