// A stub warns once, per API, that it is a stub only and what won't happen.
import Testing
@testable import WebFoundation

@Suite struct WebStubTests {
    /// Each API warns the first time only, with one line naming it and what won't happen. The
    /// names are this test's own, so stubs other suites call at the same time don't touch them.
    @Test func aStubWarnsOncePerAPI() {
        #expect(!_WebStub.hasWarned("WebStubTests.first"))
        _WebStub.used("WebStubTests.first", "every request fails")
        _WebStub.used("WebStubTests.first", "it is said twice")
        _WebStub.used("WebStubTests.second", "no one is signed in")
        #expect(_WebStub.warning(for: "WebStubTests.first") == "SwiftUI Web: WebStubTests.first is a stub only, with no route in a browser or the desktop app: every request fails.")
        #expect(_WebStub.warning(for: "WebStubTests.second") == "SwiftUI Web: WebStubTests.second is a stub only, with no route in a browser or the desktop app: no one is signed in.")
        #expect(!_WebStub.hasWarned("WebStubTests.never"))
    }

    /// What only a page can't do says so, once.
    @Test func aPageOnlyStubSaysTheDesktopAppCouldDoIt() {
        _WebStub.pageOnly("WebStubTests.socket", "it never connects")
        _WebStub.pageOnly("WebStubTests.socket", "it is said twice")
        #expect(_WebStub.warning(for: "WebStubTests.socket") == "SwiftUI Web: WebStubTests.socket is a stub only in a browser and, for now, the desktop app: it never connects.")
    }
}
