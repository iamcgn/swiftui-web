// AuthenticationServices' stubs only in a page (Sources/AuthenticationServices): a web sign-in
// session's custom-scheme callback, ephemeral session and extra header fields each warn once
// when it starts, and the session starts and cancels as before. In WebAuthenticationSessionTests'
// suite, which is serialized, as both set the host's sign-in window.
import Foundation
import Testing
import SwiftUI
import AuthenticationServices
import AuthenticationServicesHost
import WebFoundation

#if !os(WASI)
private final class PageStubAnchor: NSObject, ASWebAuthenticationPresentationContextProviding {
    @MainActor func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor { ASPresentationAnchor() }
}

extension WebAuthenticationSessionTests {
    @Test func customSchemesEphemeralSessionsAndHeaderFieldsWarnThatTheyAreStubs() {
        _AuthenticationServicesHost.openSession = { _, _, _ in {} }
        defer { _AuthenticationServicesHost.openSession = nil }
        let anchor = PageStubAnchor()
        var errors: [any Error] = []
        let session = ASWebAuthenticationSession(url: URL(string: "https://example.com/login")!, callbackURLScheme: "myapp") { _, error in
            if let error { errors.append(error) }
        }
        session.presentationContextProvider = anchor
        session.prefersEphemeralWebBrowserSession = true
        session.additionalHeaderFields = ["X-Client": "page-stub"]
        let started = session.start()
        #expect(started)
        session.cancel()
        #expect(errors.count == 1)
        let cancelled = errors.allSatisfy { ($0 as? ASWebAuthenticationSessionError)?.code == .canceledLogin }
        #expect(cancelled)
        #expect(session.additionalHeaderFields == ["X-Client": "page-stub"])
        #expect(_WebStub.hasWarned("ASWebAuthenticationSession.Callback.customScheme(_:)"))
        #expect(_WebStub.hasWarned("ASWebAuthenticationSession.prefersEphemeralWebBrowserSession"))
        #expect(_WebStub.hasWarned("ASWebAuthenticationSession.additionalHeaderFields"))

        // An https callback on the app's own site works, and starts as before.
        let https = ASWebAuthenticationSession(url: URL(string: "https://example.com/login")!,
                                               callback: .https(host: "example.com", path: "/done")) { _, _ in }
        https.presentationContextProvider = anchor
        let httpsStarted = https.start()
        #expect(httpsStarted)
        https.cancel()
    }
}
#endif
