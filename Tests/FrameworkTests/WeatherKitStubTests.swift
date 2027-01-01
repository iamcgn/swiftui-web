// WeatherKit's service calls are stubs only (Sources/WeatherKit/WeatherKit.swift): each warns once
// in the console that it is one and still fails with `WeatherError.unknown`, as no page or desktop
// app can reach Apple's weather service.
import Testing
import CoreLocation
import WeatherKit
import WebFoundation

@Suite(.serialized) struct WeatherKitStubTests {
    private let location = CLLocation(latitude: 37.33, longitude: -122.03)

    @Test func theServiceCallsWarnThatTheyAreStubs() async {
        await #expect(throws: WeatherError.unknown) { try await WeatherService.shared.weather(for: location) }
        #expect(_WebStub.hasWarned("WeatherService.weather(for:)"))

        await #expect(throws: WeatherError.unknown) {
            try await WeatherService.shared.weather(for: location, including: .current, .hourly)
        }
        #expect(_WebStub.hasWarned("WeatherService.weather(for:including:)"))

        await #expect(throws: WeatherError.unknown) { try await WeatherService.shared.attribution }
        #expect(_WebStub.hasWarned("WeatherService.attribution"))

        // Every warning names itself as a stub's.
    }
}
