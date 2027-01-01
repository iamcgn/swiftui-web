// A stub warns once, per API, that it is a stub only and what won't happen.
import Testing
@testable import WebFoundation

@Suite(.serialized) struct WebStubTests {
    @Test func aStubWarnsOncePerAPI() {
        var lines: [String] = []
        let saved = _WebStub.log
        _WebStub._reset()
        _WebStub.log = { lines.append($0) }
        defer { _WebStub.log = saved; _WebStub._reset() }
        _WebStub.used("WeatherService.weather(for:)", "every request fails")
        _WebStub.used("WeatherService.weather(for:)", "every request fails")
        _WebStub.used("GKLocalPlayer.authenticateHandler", "no one is signed in")
        #expect(lines == [
            "SwiftUI Web: WeatherService.weather(for:) is a stub only, with no route in a browser or the desktop app: every request fails.",
            "SwiftUI Web: GKLocalPlayer.authenticateHandler is a stub only, with no route in a browser or the desktop app: no one is signed in.",
        ])
        #expect(_WebStub.hasWarned("WeatherService.weather(for:)") && !_WebStub.hasWarned("CKContainer.default()"))
    }
}
