// The geocoder is a stub only (Sources/CoreLocation/CLGeocoder.swift): each kind of request warns
// once in the console and fails as before, as with no network.
import Testing
import CoreLocation
import WebFoundation

#if !os(WASI)
@Suite(.serialized) @MainActor struct CoreLocationStubTests {
    @Test func theGeocoderWarnsThatItIsAStub() async {
        var answers: [CLError.Code] = []
        let geocoder = CLGeocoder()
        geocoder.geocodeAddressString("1 Infinite Loop") { placemarks, error in
            #expect(placemarks == nil)
            answers.append((error as? CLError)?.code ?? .locationUnknown)
        }
        #expect(_WebStub.hasWarned("CLGeocoder.geocodeAddressString(_:completionHandler:)"))
        for _ in 0..<20 { await Task.yield() }
        geocoder.reverseGeocodeLocation(CLLocation(latitude: 1, longitude: 2)) { placemarks, error in
            #expect(placemarks == nil)
            answers.append((error as? CLError)?.code ?? .locationUnknown)
        }
        #expect(_WebStub.hasWarned("CLGeocoder.reverseGeocodeLocation(_:completionHandler:)"))
        for _ in 0..<20 { await Task.yield() }
        #expect(answers == [.network, .network] && !geocoder.isGeocoding)

        do {
            _ = try await CLGeocoder().geocodeAddressString("Cupertino")
            Issue.record("geocoded without a service")
        } catch {
            #expect(error as? CLError == CLError(.network))
        }
        #expect(_WebStub.hasWarned("CLGeocoder.geocodeAddressString(_:completionHandler:)"))
        do {
            _ = try await CLGeocoder().reverseGeocodeLocation(CLLocation(latitude: 1, longitude: 2))
            Issue.record("reverse geocoded without a service")
        } catch {
            #expect(error as? CLError == CLError(.network))
        }
        #expect(_WebStub.hasWarned("CLGeocoder.reverseGeocodeLocation(_:completionHandler:)"))
        #expect(_WebStub.hasWarned("CLGeocoder.geocodeAddressString(_:completionHandler:)"))
    }
}
#endif
