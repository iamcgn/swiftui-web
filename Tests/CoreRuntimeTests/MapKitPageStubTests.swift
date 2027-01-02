// Place search is a stub only in a page (Sources/MapKit/MKLocalSearch.swift): a search and a
// completer's fragment each warn once in the console and fail as before, with no service.
import Testing
import SwiftUI
import MapKit
import WebFoundation

#if !os(WASI)
private final class CompleterListener: MKLocalSearchCompleterDelegate {
    var failures: [MKError.Code] = []
    func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: any Error) {
        failures.append((error as? MKError)?.code ?? .unknown)
    }
}

@Suite @MainActor struct MapKitPageStubTests {
    private func settle() async { for _ in 0..<20 { await Task.yield() } }

    @Test func placeSearchesWarnThatTheyAreStubs() async {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = "coffee"
        let search = MKLocalSearch(request: request)
        var answers: [MKError.Code] = []
        search.start { response, error in
            #expect(response == nil)
            answers.append((error as? MKError)?.code ?? .unknown)
        }
        #expect(_WebStub.hasWarned("MKLocalSearch.start(completionHandler:)"))
        await settle()
        #expect(answers == [.serverFailure])
        do {
            _ = try await MKLocalSearch(request: request).start()
            Issue.record("searched without a service")
        } catch {
            #expect(error as? MKError == MKError(.serverFailure))
        }
        #expect(_WebStub.hasWarned("MKLocalSearch.start()"))
    }

    @Test func aCompletersFragmentWarnsThatItIsAStub() async {
        let completer = MKLocalSearchCompleter()
        let listener = CompleterListener()
        completer.delegate = listener
        completer.queryFragment = "Cof"
        #expect(_WebStub.hasWarned("MKLocalSearchCompleter.queryFragment"))
        await settle()
        #expect(listener.failures == [.serverFailure] && completer.results.isEmpty)
    }
}
#endif
