// MapKit's geocoding requests and directions are stubs only (Sources/MapKit/MKGeocoding.swift and
// MKDirections.swift): each warns once in the console and fails as before, with no service.
import Testing
import SwiftUI
import MapKit
import WebFoundation

#if !os(WASI)
@Suite(.serialized) @MainActor struct MapKitStubTests {
    private func settle() async { for _ in 0..<20 { await Task.yield() } }

    @Test func geocodingRequestsWarnThatTheyAreStubs() async throws {
        let geocode = try #require(MKGeocodingRequest(addressString: "1 Apple Park Way, Cupertino"))
        await #expect(throws: MKError(.serverFailure)) { _ = try await geocode.mapItems }
        #expect(_WebStub.hasWarned("MKGeocodingRequest.mapItems"))
        var answers: [MKError.Code] = []
        let geocodeAgain = try #require(MKGeocodingRequest(addressString: "Cupertino"))
        geocodeAgain.getMapItems { items, error in
            #expect(items == nil)
            answers.append((error as? MKError)?.code ?? .decodingFailed)
        }
        #expect(_WebStub.hasWarned("MKGeocodingRequest.getMapItems(completionHandler:)"))
        await settle()
        #expect(answers == [.serverFailure])

        let reverse = try #require(MKReverseGeocodingRequest(location: CLLocation(latitude: 52.52, longitude: 13.405)))
        await #expect(throws: MKError(.serverFailure)) { _ = try await reverse.mapItems }
        #expect(_WebStub.hasWarned("MKReverseGeocodingRequest.mapItems"))
        let reverseAgain = try #require(MKReverseGeocodingRequest(location: CLLocation(latitude: 1, longitude: 2)))
        reverseAgain.getMapItems { items, error in
            #expect(items == nil)
            answers.append((error as? MKError)?.code ?? .decodingFailed)
        }
        #expect(_WebStub.hasWarned("MKReverseGeocodingRequest.getMapItems(completionHandler:)"))
        await settle()
        #expect(answers == [.serverFailure, .serverFailure])
        #expect(_WebStub.hasWarned("MKGeocodingRequest.mapItems"))
    }

    @Test func directionsWarnThatTheyAreStubs() async {
        let request = MKDirections.Request()
        request.transportType = .walking
        do {
            _ = try await MKDirections(request: request).calculate()
            Issue.record("a route came back")
        } catch {
            #expect((error as? MKError)?.code == .directionsNotFound)
        }
        #expect(_WebStub.hasWarned("MKDirections.calculate(completionHandler:)"))
        do {
            _ = try await MKDirections(request: request).calculateETA()
            Issue.record("a travel time came back")
        } catch {
            #expect((error as? MKError)?.code == .directionsNotFound)
        }
        #expect(_WebStub.hasWarned("MKDirections.calculateETA(completionHandler:)"))

        var answers: [MKError.Code] = []
        let directions = MKDirections(request: request)
        directions.calculate { response, error in
            #expect(response == nil)
            answers.append((error as? MKError)?.code ?? .unknown)
        }
        #expect(_WebStub.hasWarned("MKDirections.calculate(completionHandler:)"))
        directions.calculateETA { response, error in
            #expect(response == nil)
            answers.append((error as? MKError)?.code ?? .unknown)
        }
        #expect(_WebStub.hasWarned("MKDirections.calculateETA(completionHandler:)"))
        await settle()
        #expect(answers == [.directionsNotFound, .directionsNotFound] && !directions.isCalculating)
        #expect(_WebStub.hasWarned("MKDirections.calculate(completionHandler:)"))
    }
}
#endif
