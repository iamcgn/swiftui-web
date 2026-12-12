// AuthenticationServices' AutoFill provider extension (Sources/AuthenticationServices/
// CredentialProvider.swift): passkey requests and credentials with their WebAuthn extensions,
// generated-password requests, AutoFill URL scopes, the extension context that records the
// extension's answer, the provider view controller's defaults, and account modification.
import WebFoundation
import Testing
import UIKit
import AuthenticationServices

/// A provider that answers every password request with the same credential.
private final class VaultViewController: ASCredentialProviderViewController {
    var listed: [String] = []
    override func prepareCredentialList(for serviceIdentifiers: [ASCredentialServiceIdentifier]) {
        listed = serviceIdentifiers.map(\.identifier)
    }
    override func provideCredentialWithoutUserInteraction(for credentialRequest: any ASCredentialRequest) {
        extensionContext.completeRequest(withSelectedCredential: ASPasswordCredential(user: credentialRequest.credentialIdentity.user, password: "s3cret"))
    }
}

/// Records what an account modification controller reports.
private final class ModificationDelegate: NSObject, ASAccountAuthenticationModificationControllerDelegate {
    var failure: (any Error)?
    var failedRequest: ASAccountAuthenticationModificationRequest?
    func accountAuthenticationModificationController(_ controller: ASAccountAuthenticationModificationController,
                                                     didFail request: ASAccountAuthenticationModificationRequest, error: any Error) {
        failedRequest = request
        failure = error
    }
}

@Suite @MainActor struct AuthenticationServicesProviderTests {
    let passkey = ASPasskeyCredentialIdentity(relyingPartyIdentifier: "example.com", userName: "corey",
                                              credentialID: Data([1, 2]), userHandle: Data([3]), recordIdentifier: nil)

    @Test func passkeyRequestsKnowTheirKind() {
        let assertion = ASPasskeyCredentialRequest(credentialIdentity: passkey, clientDataHash: Data([9]),
                                                   userVerificationPreference: .required, supportedAlgorithms: [.ES256])
        #expect(assertion.type == .passkeyAssertion)
        #expect(assertion.credentialIdentity.user == "corey")
        #expect(assertion.supportedAlgorithms == [.ES256] && assertion.excludedCredentials == nil)

        let registration = ASPasskeyCredentialRequest(credentialIdentity: passkey, clientDataHash: Data([9]),
                                                      userVerificationPreference: .preferred, supportedAlgorithms: [.ES256],
                                                      extensionInput: .registration(ASPasskeyRegistrationCredentialExtensionInput(largeBlob: nil, prf: nil)))
        #expect(registration.type == .passkeyRegistration)

        let assertionInput = ASPasskeyAssertionCredentialExtensionInput(largeBlob: nil, prf: nil)
        let parameters = ASPasskeyCredentialRequestParameters(relyingPartyIdentifier: "example.com", clientDataHash: Data([9]),
                                                              allowedCredentials: [Data([1, 2])], extensionInput: assertionInput)
        #expect(parameters.allowedCredentials == [Data([1, 2])] && parameters.userVerificationPreference == .preferred)
    }

    @Test func passkeyCredentialsKeepWhatTheProviderSigned() {
        let assertion = ASPasskeyAssertionCredential(userHandle: Data([3]), relyingParty: "example.com", signature: Data([4]),
                                                     clientDataHash: Data([9]), authenticatorData: Data([5]), credentialID: Data([1, 2]))
        #expect(assertion.relyingParty == "example.com" && assertion.signature == Data([4]) && assertion.extensionOutput == nil)

        let registration = ASPasskeyRegistrationCredential(relyingParty: "example.com", clientDataHash: Data([9]), credentialID: Data([1, 2]),
                                                           attestationObject: Data([6]),
                                                           extensionOutput: ASPasskeyRegistrationCredentialExtensionOutput(largeBlob: nil, prf: nil))
        #expect(registration.attestationObject == Data([6]) && registration.extensionOutput != nil)
    }

    @Test func urlScopesComeFromWebAddressesOnly() throws {
        let address = try #require(URL(string: "https://Example.com:8443/login"))
        let scope = try #require(ASAutoFillURLScope(url: address))
        #expect(scope.scheme == .https && scope.host == "example.com" && scope.port == 8443 && scope.path == "/login")
        #expect(scope.url.absoluteString == "https://example.com:8443/login")
        #expect(ASAutoFillURLScope(url: try #require(URL(string: "http://example.com/"))) == ASAutoFillURLScope(scheme: .http, host: "example.com"))
        #expect(ASAutoFillURLScope(url: try #require(URL(string: "ftp://example.com"))) == nil)

        let data = try JSONEncoder().encode(scope)
        #expect(try JSONDecoder().decode(ASAutoFillURLScope.self, from: data) == scope)
    }

    @Test func theProviderAnswersThroughItsContext() async {
        let vault = VaultViewController()
        let site = ASCredentialServiceIdentifier(identifier: "example.com", type: .domain)
        vault.prepareCredentialList(for: [site])
        #expect(vault.listed == ["example.com"])

        vault.provideCredentialWithoutUserInteraction(
            for: ASPasswordCredentialRequest(credentialIdentity: ASPasswordCredentialIdentity(serviceIdentifier: site, user: "corey", recordIdentifier: nil)))
        guard case let .password(credential)? = vault.extensionContext.answer else { Issue.record("no password answer"); return }
        #expect(credential.user == "corey" && credential.password == "s3cret")

        let expired = await vault.extensionContext.completeRequest(withTextToInsert: "hello")
        #expect(!expired)
        guard case .text("hello")? = vault.extensionContext.answer else { Issue.record("no text answer"); return }
    }

    @Test func theDefaultsAskForTheirInterface() {
        let provider = ASCredentialProviderViewController()
        provider.performWithoutUserInteractionIfPossible(passkeyRegistration:
            ASPasskeyCredentialRequest(credentialIdentity: passkey, clientDataHash: Data(), userVerificationPreference: .preferred, supportedAlgorithms: []))
        guard case let .canceled(error)? = provider.extensionContext.answer else { Issue.record("not canceled"); return }
        #expect((error as? ASExtensionError)?.code == .userInteractionRequired)

        let request = ASGeneratePasswordsRequest(serviceIdentifier: ASCredentialServiceIdentifier(identifier: "example.com", type: .domain),
                                                 passwordFieldPasswordRules: "minlength: 12;", confirmPasswordFieldPasswordRules: nil,
                                                 passwordRulesFromQuirks: nil)
        #expect(request.passwordFieldPasswordRules == "minlength: 12;")
        provider.performWithoutUserInteraction(generatePasswordsRequest: request)
        guard case let .canceled(failure)? = provider.extensionContext.answer else { Issue.record("not canceled"); return }
        #expect((failure as? ASExtensionError)?.code == .failed)
        #expect(ASExtensionLocalizedFailureReasonErrorKey == "ASExtensionLocalizedFailureReasonErrorKey")
    }

    @Test func accountModificationHasNoExtensionToRunIt() async {
        let site = ASCredentialServiceIdentifier(identifier: "example.com", type: .domain)
        let request = ASAccountAuthenticationModificationUpgradePasswordToStrongPasswordRequest(user: "corey", serviceIdentifier: site, userInfo: nil)
        let delegate = ModificationDelegate()
        let controller = ASAccountAuthenticationModificationController()
        controller.delegate = delegate
        controller.perform(request)
        for _ in 0..<50 where delegate.failure == nil { await Task.yield() }
        #expect(delegate.failedRequest === request)
        #expect((delegate.failure as? ASAuthorizationError)?.code == .notHandled)

        let extensionController = ASAccountAuthenticationModificationViewController()
        extensionController.changePasswordWithoutUserInteraction(for: site, existingCredential: ASPasswordCredential(user: "corey", password: "old"),
                                                                 newPassword: "new", userInfo: nil)
        guard case .canceled? = extensionController.extensionContext.answer else { Issue.record("not canceled"); return }
        extensionController.extensionContext.completeChangePasswordRequest(updatedCredential: ASPasswordCredential(user: "corey", password: "new"))
        guard case let .changedPassword(updated)? = extensionController.extensionContext.answer else { Issue.record("no change"); return }
        #expect(updated.password == "new")
        await #expect(throws: ASAuthorizationError.self) {
            _ = try await extensionController.extensionContext.requestSignInWithAppleUpgradeAuthorization(state: nil, nonce: nil)
        }
    }
}
