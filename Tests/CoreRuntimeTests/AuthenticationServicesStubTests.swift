// AuthenticationServices' stubs (Sources/AuthenticationServices): Sign in with Apple, single
// sign-on, Platform SSO and credential exchange each warn once in the console and end as before,
// as on a device without the service; passkeys, security keys and passwords are not stubs.
import Foundation
import Testing
import SwiftUI
import SwiftUIWebCore
import SwiftUIWebHeadless
import AuthenticationServices
import WebFoundation

#if !os(WASI)
@Suite(.serialized) @MainActor struct AuthenticationServicesStubTests {
    @Test func signInWithAppleWarnsThatItIsAStub() async throws {
        await #expect(throws: ASAuthorizationError(.notHandled)) {
            _ = try await EnvironmentValues().authorizationController.performRequest(ASAuthorizationAppleIDProvider().createRequest())
        }
        #expect(_WebStub.hasWarned("ASAuthorizationController.performRequests() with an ASAuthorizationAppleIDRequest"))

        #expect(try await ASAuthorizationAppleIDProvider().credentialState(forUserID: "001") == .notFound)
        #expect(_WebStub.hasWarned("ASAuthorizationAppleIDProvider.getCredentialState(forUserID:completion:)"))
        var state: ASAuthorizationAppleIDProvider.CredentialState?
        ASAuthorizationAppleIDProvider().getCredentialState(forUserID: "001") { answer, error in
            #expect(error == nil)
            state = answer
        }
        #expect(state == .notFound)
        #expect(_WebStub.hasWarned("ASAuthorizationAppleIDProvider.getCredentialState(forUserID:completion:)"))

        var outcome: Result<ASAuthorization, any Error>?
        let runtime = Runtime()
        runtime.textEngine = MetricsTextEngine()
        runtime.mount(SignInWithAppleButton(.signIn) { _ in } onCompletion: { outcome = $0 }
            .frame(height: 50))
        runtime.layout(in: CGSize(width: 320, height: 480))
        _ = runtime.render(scale: 2)
        let button = try #require(runtime.semanticsTree().first { $0.label == "Sign in with Apple" })
        runtime.activate(semanticsIdentifier: button.identifier)
        guard case let .failure(error) = outcome else { Issue.record("no failure"); return }
        #expect((error as? ASAuthorizationError)?.code == .notHandled)
        #expect(_WebStub.hasWarned("SignInWithAppleButton"))
        #expect(_WebStub.hasWarned("ASAuthorizationAppleIDProvider.getCredentialState(forUserID:completion:)"))
    }

    @Test func singleSignOnAndPlatformSSOWarnThatTheyAreStubs() async throws {
        let provider = ASAuthorizationSingleSignOnProvider(identityProvider: try #require(URL(string: "https://login.example.com")))
        #expect(!provider.canPerformAuthorization)
        #expect(_WebStub.hasWarned("ASAuthorizationSingleSignOnProvider.canPerformAuthorization"))
        await #expect(throws: ASAuthorizationError(.notHandled)) {
            _ = try await EnvironmentValues().authorizationController.performRequests([provider.createRequest()])
        }
        #expect(_WebStub.hasWarned("ASAuthorizationController.performRequests() with an ASAuthorizationSingleSignOnRequest"))

        let request = ASAuthorizationProviderExtensionAuthorizationRequest(url: try #require(URL(string: "https://login.example.com/authorize")))
        #expect(request.loginManager == nil)
        #expect(_WebStub.hasWarned("ASAuthorizationProviderExtensionAuthorizationRequest.loginManager"))
        await #expect(throws: ASAuthorizationError(.notHandled)) { _ = try await request.presentAuthorizationViewController() }
        #expect(_WebStub.hasWarned("ASAuthorizationProviderExtensionAuthorizationRequest.presentAuthorizationViewController(completion:)"))
        var presented: Bool?
        var failure: (any Error)?
        request.presentAuthorizationViewController { shown, error in
            presented = shown
            failure = error
        }
        #expect(presented == false && (failure as? ASAuthorizationError)?.code == .notHandled)
        #expect(_WebStub.hasWarned("ASAuthorizationProviderExtensionAuthorizationRequest.presentAuthorizationViewController(completion:)"))
        #expect(_WebStub.hasWarned("ASAuthorizationSingleSignOnProvider.canPerformAuthorization"))
    }

    @Test func credentialExchangeWarnsThatItIsAStub() async {
        let export = EnvironmentValues().credentialExportManager
        await #expect(throws: ASAuthorizationError(.credentialExport)) { _ = try await export.requestExport(for: nil) }
        #expect(_WebStub.hasWarned("ASCredentialExportManager.requestExport(for:)"))
        let data = ASExportedCredentialData(exporterRelyingPartyIdentifier: "example.com", exporterDisplayName: "Example")
        await #expect(throws: ASAuthorizationError(.credentialExport)) { try await export.exportCredentials(data) }
        #expect(_WebStub.hasWarned("ASCredentialExportManager.exportCredentials(_:)"))
        await #expect(throws: ASAuthorizationError(.credentialImport)) {
            _ = try await EnvironmentValues().credentialImportManager.importCredentials(token: UUID())
        }
        #expect(_WebStub.hasWarned("ASCredentialImportManager.importCredentials(token:)"))
        #expect(_WebStub.hasWarned("ASCredentialExportManager.requestExport(for:)"))
    }
}
#endif
