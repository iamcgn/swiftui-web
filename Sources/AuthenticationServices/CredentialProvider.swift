// A password manager's own side of AutoFill: the view controller its extension subclasses, the
// context it hands credentials back through, the passkey requests and credentials that pass
// between them, iOS 26's generate-password request and AutoFill URL scopes, and the account
// modification extension that upgrades a saved password (to a strong one, or to Sign in with
// Apple). A browser never loads an app's AutoFill extension, so nothing here is asked for on its
// own: a page can still make the controllers and call them, and the context records what the
// extension answered, as a host would read it.
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif
import UIKit

/// The `userInfo` key for a localized reason an extension gives with `cancelRequest(withError:)`.
public let ASExtensionLocalizedFailureReasonErrorKey = "ASExtensionLocalizedFailureReasonErrorKey"

// MARK: - Passkey extension inputs and outputs

/// The WebAuthn extensions an assertion asks a passkey provider for.
public struct ASPasskeyAssertionCredentialExtensionInput: Sendable {
    public var largeBlob: ASAuthorizationPublicKeyCredentialLargeBlobAssertionInput?
    public var prf: ASAuthorizationPublicKeyCredentialPRFAssertionInput?

    public init(largeBlob: ASAuthorizationPublicKeyCredentialLargeBlobAssertionInput?, prf: ASAuthorizationPublicKeyCredentialPRFAssertionInput?) {
        self.largeBlob = largeBlob
        self.prf = prf
    }
}

/// What a passkey provider answers to an assertion's extensions.
public struct ASPasskeyAssertionCredentialExtensionOutput: Sendable {
    public var largeBlob: ASAuthorizationPublicKeyCredentialLargeBlobAssertionOutput?
    public var prf: ASAuthorizationPublicKeyCredentialPRFAssertionOutput?

    public init(largeBlob: ASAuthorizationPublicKeyCredentialLargeBlobAssertionOutput?, prf: ASAuthorizationPublicKeyCredentialPRFAssertionOutput?) {
        self.largeBlob = largeBlob
        self.prf = prf
    }
}

/// The WebAuthn extensions a registration asks a passkey provider for.
public struct ASPasskeyRegistrationCredentialExtensionInput: Sendable {
    public var largeBlob: ASAuthorizationPublicKeyCredentialLargeBlobRegistrationInput?
    public var prf: ASAuthorizationPublicKeyCredentialPRFRegistrationInput?

    package init(largeBlob: ASAuthorizationPublicKeyCredentialLargeBlobRegistrationInput?, prf: ASAuthorizationPublicKeyCredentialPRFRegistrationInput?) {
        self.largeBlob = largeBlob
        self.prf = prf
    }
}

/// What a passkey provider answers to a registration's extensions.
public struct ASPasskeyRegistrationCredentialExtensionOutput: Sendable {
    public var largeBlob: ASAuthorizationPublicKeyCredentialLargeBlobRegistrationOutput?
    public var prf: ASAuthorizationPublicKeyCredentialPRFRegistrationOutput?

    public init(largeBlob: ASAuthorizationPublicKeyCredentialLargeBlobRegistrationOutput?, prf: ASAuthorizationPublicKeyCredentialPRFRegistrationOutput?) {
        self.largeBlob = largeBlob
        self.prf = prf
    }
}

/// The extensions a passkey request carries, by kind of request.
public enum ASPasskeyCredentialExtensionInput: Sendable {
    case assertion(ASPasskeyAssertionCredentialExtensionInput)
    case registration(ASPasskeyRegistrationCredentialExtensionInput)
    case none
}

// MARK: - Passkey requests

/// A request AutoFill hands a passkey provider: sign in with a passkey, or make one.
open class ASPasskeyCredentialRequest: NSObject, ASCredentialRequest, NSCopying, @unchecked Sendable {
    public let credentialIdentity: any ASCredentialIdentity
    /// The hash of the client data the relying party's challenge is in.
    public let clientDataHash: Data
    open var userVerificationPreference: ASAuthorizationPublicKeyCredentialUserVerificationPreference
    /// The signing algorithms a new passkey may use, in the relying party's order.
    public let supportedAlgorithms: [ASCOSEAlgorithmIdentifier]
    /// Passkeys the relying party already has for this account (a registration makes no second one).
    public let excludedCredentials: [ASAuthorizationPlatformPublicKeyCredentialDescriptor]?
    public let extensionInput: ASPasskeyCredentialExtensionInput?
    public let type: ASCredentialRequestType

    public convenience init(credentialIdentity: ASPasskeyCredentialIdentity, clientDataHash: Data,
                            userVerificationPreference: ASAuthorizationPublicKeyCredentialUserVerificationPreference,
                            supportedAlgorithms: [ASCOSEAlgorithmIdentifier]) {
        self.init(credentialIdentity: credentialIdentity, clientDataHash: clientDataHash, userVerificationPreference: userVerificationPreference,
                  supportedAlgorithms: supportedAlgorithms, extensionInput: nil)
    }

    public init(credentialIdentity: ASPasskeyCredentialIdentity, clientDataHash: Data,
                userVerificationPreference: ASAuthorizationPublicKeyCredentialUserVerificationPreference,
                supportedAlgorithms: [ASCOSEAlgorithmIdentifier], extensionInput: ASPasskeyCredentialExtensionInput?) {
        self.credentialIdentity = credentialIdentity
        self.clientDataHash = clientDataHash
        self.userVerificationPreference = userVerificationPreference
        self.supportedAlgorithms = supportedAlgorithms
        self.excludedCredentials = nil
        self.extensionInput = extensionInput
        if case .registration? = extensionInput { type = .passkeyRegistration } else { type = .passkeyAssertion }
        super.init()
    }

    /// A registration request, as a host hands one to `prepareInterface(forPasskeyRegistration:)`.
    package init(registrationFor credentialIdentity: ASPasskeyCredentialIdentity, clientDataHash: Data,
                 userVerificationPreference: ASAuthorizationPublicKeyCredentialUserVerificationPreference,
                 supportedAlgorithms: [ASCOSEAlgorithmIdentifier],
                 excludedCredentials: [ASAuthorizationPlatformPublicKeyCredentialDescriptor]?,
                 extensionInput: ASPasskeyCredentialExtensionInput?) {
        self.credentialIdentity = credentialIdentity
        self.clientDataHash = clientDataHash
        self.userVerificationPreference = userVerificationPreference
        self.supportedAlgorithms = supportedAlgorithms
        self.excludedCredentials = excludedCredentials
        self.extensionInput = extensionInput
        self.type = .passkeyRegistration
        super.init()
    }

    open func copy(with zone: NSZone? = nil) -> Any { self }
}

/// What a relying party asks for when AutoFill lists a provider's passkeys.
open class ASPasskeyCredentialRequestParameters: NSObject, NSCopying, @unchecked Sendable {
    public let relyingPartyIdentifier: String
    public let clientDataHash: Data
    public let userVerificationPreference: ASAuthorizationPublicKeyCredentialUserVerificationPreference
    /// The credential IDs the relying party accepts; empty for any of its passkeys.
    public let allowedCredentials: [Data]
    public let extensionInput: ASPasskeyAssertionCredentialExtensionInput?

    package init(relyingPartyIdentifier: String, clientDataHash: Data,
                 userVerificationPreference: ASAuthorizationPublicKeyCredentialUserVerificationPreference = .preferred,
                 allowedCredentials: [Data] = [], extensionInput: ASPasskeyAssertionCredentialExtensionInput? = nil) {
        self.relyingPartyIdentifier = relyingPartyIdentifier
        self.clientDataHash = clientDataHash
        self.userVerificationPreference = userVerificationPreference
        self.allowedCredentials = allowedCredentials
        self.extensionInput = extensionInput
        super.init()
    }

    open func copy(with zone: NSZone? = nil) -> Any { self }
}

// MARK: - Passkey credentials

/// The assertion a passkey provider signs for a sign-in.
open class ASPasskeyAssertionCredential: NSObject, ASAuthorizationCredential, NSCopying, @unchecked Sendable {
    public let userHandle: Data
    public let relyingParty: String
    public let signature: Data
    public let clientDataHash: Data
    public let authenticatorData: Data
    public let credentialID: Data
    open var extensionOutput: ASPasskeyAssertionCredentialExtensionOutput?

    public convenience init(userHandle: Data, relyingParty: String, signature: Data, clientDataHash: Data, authenticatorData: Data, credentialID: Data) {
        self.init(userHandle: userHandle, relyingParty: relyingParty, signature: signature, clientDataHash: clientDataHash,
                  authenticatorData: authenticatorData, credentialID: credentialID, extensionOutput: nil)
    }

    public init(userHandle: Data, relyingParty: String, signature: Data, clientDataHash: Data, authenticatorData: Data, credentialID: Data,
                extensionOutput: ASPasskeyAssertionCredentialExtensionOutput?) {
        self.userHandle = userHandle
        self.relyingParty = relyingParty
        self.signature = signature
        self.clientDataHash = clientDataHash
        self.authenticatorData = authenticatorData
        self.credentialID = credentialID
        self.extensionOutput = extensionOutput
        super.init()
    }

    open func copy(with zone: NSZone? = nil) -> Any { self }
}

/// The new passkey a provider made for a registration.
open class ASPasskeyRegistrationCredential: NSObject, ASAuthorizationCredential, NSCopying, @unchecked Sendable {
    public let relyingParty: String
    public let clientDataHash: Data
    public let credentialID: Data
    public let attestationObject: Data
    open var extensionOutput: ASPasskeyRegistrationCredentialExtensionOutput?

    public convenience init(relyingParty: String, clientDataHash: Data, credentialID: Data, attestationObject: Data) {
        self.init(relyingParty: relyingParty, clientDataHash: clientDataHash, credentialID: credentialID,
                  attestationObject: attestationObject, extensionOutput: nil)
    }

    public init(relyingParty: String, clientDataHash: Data, credentialID: Data, attestationObject: Data,
                extensionOutput: ASPasskeyRegistrationCredentialExtensionOutput?) {
        self.relyingParty = relyingParty
        self.clientDataHash = clientDataHash
        self.credentialID = credentialID
        self.attestationObject = attestationObject
        self.extensionOutput = extensionOutput
        super.init()
    }

    open func copy(with zone: NSZone? = nil) -> Any { self }
}

// MARK: - Generated passwords

/// AutoFill asking a provider for passwords to offer on a sign-up form, with the site's rules.
open class ASGeneratePasswordsRequest: NSObject, @unchecked Sendable {
    public let serviceIdentifier: ASCredentialServiceIdentifier
    /// The `passwordrules` of the form's password field, if it has any.
    public let passwordFieldPasswordRules: String?
    /// The `passwordrules` of the form's confirm-password field, if it has any.
    public let confirmPasswordFieldPasswordRules: String?
    /// Rules the system knows the site keeps, when its fields don't say.
    public let passwordRulesFromQuirks: String?

    public init(serviceIdentifier: ASCredentialServiceIdentifier, passwordFieldPasswordRules: String?,
                confirmPasswordFieldPasswordRules: String?, passwordRulesFromQuirks: String?) {
        self.serviceIdentifier = serviceIdentifier
        self.passwordFieldPasswordRules = passwordFieldPasswordRules
        self.confirmPasswordFieldPasswordRules = confirmPasswordFieldPasswordRules
        self.passwordRulesFromQuirks = passwordRulesFromQuirks
        super.init()
    }
}

// MARK: - AutoFill URL scopes

/// The part of the web a credential is for: a scheme and host, with an optional port and path.
public struct ASAutoFillURLScope: Hashable, Codable, Sendable {
    public enum Scheme: String, Hashable, Codable, Sendable {
        case http
        case https
    }

    public var scheme: Scheme
    public var host: String
    public var port: Int?
    public var path: String?

    public init(scheme: Scheme, host: String, port: Int? = nil, path: String? = nil) {
        self.scheme = scheme
        self.host = host
        self.port = port
        self.path = path
    }

    /// The scope of an http or https address; nil for any other kind of address or one with no host.
    public init?(url: URL) {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let scheme = components.scheme.flatMap({ Scheme(rawValue: $0.lowercased()) }),
              let host = components.host, !host.isEmpty else { return nil }
        self.init(scheme: scheme, host: host.lowercased(), port: components.port,
                  path: components.path.isEmpty || components.path == "/" ? nil : components.path)
    }

    /// The scope as an address.
    public var url: URL {
        var components = URLComponents()
        components.scheme = scheme.rawValue
        components.host = host
        components.port = port
        if let path { components.path = path.hasPrefix("/") ? path : "/" + path }
        return components.url ?? URL(string: "\(scheme.rawValue)://\(host)")!
    }
}

// MARK: - The provider extension

/// The context a credential provider extension answers AutoFill through.
open class ASCredentialProviderExtensionContext: NSObject, @unchecked Sendable {
    /// How the extension ended the request it was given.
    package enum Answer {
        case password(ASPasswordCredential)
        case assertion(ASPasskeyAssertionCredential)
        case registration(ASPasskeyRegistrationCredential)
        case oneTimeCode(ASOneTimeCodeCredential)
        case text(String)
        case generatedPasswords([ASGeneratedPassword])
        case savedPassword
        case configured
        case canceled(any Error)
    }

    private let lock = NSLock()
    private var _answer: Answer?

    public override init() { super.init() }

    /// What the extension answered, if it has (a host reads it; on the web nothing asks).
    package var answer: Answer? { lock.withLock { _answer } }

    private func record(_ answer: Answer, _ completionHandler: ((Bool) -> Void)? = nil) {
        lock.withLock { _answer = answer }
        completionHandler?(false)
    }

    /// Hands AutoFill the password the person picked.
    open func completeRequest(withSelectedCredential credential: ASPasswordCredential, completionHandler: ((Bool) -> Void)? = nil) {
        record(.password(credential), completionHandler)
    }
    open func completeRequest(withSelectedCredential credential: ASPasswordCredential) async -> Bool {
        record(.password(credential)); return false
    }

    /// Hands AutoFill a signed passkey assertion.
    open func completeAssertionRequest(using credential: ASPasskeyAssertionCredential, completionHandler: ((Bool) -> Void)? = nil) {
        record(.assertion(credential), completionHandler)
    }
    open func completeAssertionRequest(using credential: ASPasskeyAssertionCredential) async -> Bool {
        record(.assertion(credential)); return false
    }

    /// Hands AutoFill a new passkey.
    open func completeRegistrationRequest(using credential: ASPasskeyRegistrationCredential, completionHandler: ((Bool) -> Void)? = nil) {
        record(.registration(credential), completionHandler)
    }
    open func completeRegistrationRequest(using credential: ASPasskeyRegistrationCredential) async -> Bool {
        record(.registration(credential)); return false
    }

    /// Hands AutoFill a verification code.
    open func completeOneTimeCodeRequest(using credential: ASOneTimeCodeCredential, completionHandler: ((Bool) -> Void)? = nil) {
        record(.oneTimeCode(credential), completionHandler)
    }
    open func completeOneTimeCodeRequest(using credential: ASOneTimeCodeCredential) async -> Bool {
        record(.oneTimeCode(credential)); return false
    }

    /// Hands AutoFill the text the person picked to insert.
    open func completeRequest(withTextToInsert text: String, completionHandler: ((Bool) -> Void)? = nil) {
        record(.text(text), completionHandler)
    }
    open func completeRequest(withTextToInsert text: String) async -> Bool {
        record(.text(text)); return false
    }

    /// Hands AutoFill the passwords to offer for a sign-up form.
    open func completeGeneratePasswordRequest(results: [ASGeneratedPassword], completionHandler: ((Bool) -> Void)? = nil) {
        record(.generatedPasswords(results), completionHandler)
    }
    open func completeGeneratePasswordRequest(results: [ASGeneratedPassword]) async -> Bool {
        record(.generatedPasswords(results)); return false
    }

    /// Tells AutoFill the password it asked to save is saved.
    open func completeSavePasswordRequest(completionHandler: ((Bool) -> Void)? = nil) {
        record(.savedPassword, completionHandler)
    }
    open func completeSavePasswordRequest() async -> Bool {
        record(.savedPassword); return false
    }

    /// Ends the extension's configuration screen.
    open func completeExtensionConfigurationRequest() { record(.configured) }

    /// Ends the request without a credential (an `ASExtensionError`, usually).
    open func cancelRequest(withError error: any Error) { record(.canceled(error)) }
}

/// The view controller a credential provider extension subclasses: AutoFill calls the method
/// for what it needs, and the extension answers through `extensionContext`.
open class ASCredentialProviderViewController: UIViewController {
    /// Where the extension hands its answer back.
    public let extensionContext = ASCredentialProviderExtensionContext()

    /// Shows the passwords for these services, for the person to pick from.
    open func prepareCredentialList(for serviceIdentifiers: [ASCredentialServiceIdentifier]) {}
    /// Shows the passwords and passkeys for these services and this relying party's request.
    open func prepareCredentialList(for serviceIdentifiers: [ASCredentialServiceIdentifier], requestParameters: ASPasskeyCredentialRequestParameters) {}
    /// Shows the verification codes for these services.
    open func prepareOneTimeCodeCredentialList(for serviceIdentifiers: [ASCredentialServiceIdentifier]) {}

    /// Answers a request for a credential the system already knows of, with no interface; by
    /// default the extension asks to show one (`.userInteractionRequired`).
    open func provideCredentialWithoutUserInteraction(for credentialRequest: any ASCredentialRequest) {
        extensionContext.cancelRequest(withError: ASExtensionError(.userInteractionRequired))
    }
    /// Shows the interface for a request that needs the person (unlocking the vault, say).
    open func prepareInterfaceToProvideCredential(for credentialRequest: any ASCredentialRequest) {}
    /// Shows the interface for making a passkey.
    open func prepareInterface(forPasskeyRegistration registrationRequest: any ASCredentialRequest) {}
    /// Shows the extension's settings, after the person turns it on.
    open func prepareInterfaceForExtensionConfiguration() {}
    /// Shows a list of text the person can insert into the focused field.
    open func prepareInterfaceForUserChoosingTextToInsert() {}
    /// Shows the interface for saving a password.
    open func prepareInterface(for savePasswordRequest: ASSavePasswordRequest) {}
    /// Shows the interface for picking a generated password.
    open func prepareInterface(for generatePasswordsRequest: ASGeneratePasswordsRequest) {}

    /// Makes a passkey with no interface if it can; by default the extension asks to show one.
    open func performWithoutUserInteractionIfPossible(passkeyRegistration registrationRequest: ASPasskeyCredentialRequest) {
        extensionContext.cancelRequest(withError: ASExtensionError(.userInteractionRequired))
    }
    /// Saves a password with no interface if it can; by default the extension asks to show one.
    open func performWithoutUserInteractionIfPossible(savePasswordRequest: ASSavePasswordRequest) {
        extensionContext.cancelRequest(withError: ASExtensionError(.userInteractionRequired))
    }
    /// Makes passwords for a sign-up form; by default the extension offers none.
    open func performWithoutUserInteraction(generatePasswordsRequest: ASGeneratePasswordsRequest) {
        extensionContext.cancelRequest(withError: ASExtensionError(.failed))
    }

    /// A relying party renamed a passkey's account.
    open func reportPublicKeyCredentialUpdate(forRelyingParty relyingParty: String, userHandle: Data, newName: String) {}
    /// A relying party doesn't know this passkey any more.
    open func reportUnknownPublicKeyCredential(forRelyingParty relyingParty: String, credentialID: Data) {}
    /// The passkeys a relying party still accepts for an account.
    open func reportAllAcceptedPublicKeyCredentials(forRelyingParty relyingParty: String, userHandle: Data, acceptedCredentialIDs: [Data]) {}
    /// A site moved an account off its password.
    open func reportUnusedPasswordCredential(forDomain domain: String, userName: String) {}
}

// MARK: - Account authentication modification

/// A request to change how an account signs in, for an account modification extension.
open class ASAccountAuthenticationModificationRequest: NSObject, @unchecked Sendable {
    public override init() { super.init() }
}

/// Asks the app's extension to move an account from its password to Sign in with Apple.
open class ASAccountAuthenticationModificationReplacePasswordWithSignInWithAppleRequest: ASAccountAuthenticationModificationRequest, @unchecked Sendable {
    public let user: String
    public let serviceIdentifier: ASCredentialServiceIdentifier
    public let userInfo: [AnyHashable: Any]?

    public init(user: String, serviceIdentifier: ASCredentialServiceIdentifier, userInfo: [AnyHashable: Any]?) {
        self.user = user
        self.serviceIdentifier = serviceIdentifier
        self.userInfo = userInfo
        super.init()
    }
}

/// Asks the app's extension to replace an account's weak password with a strong one.
open class ASAccountAuthenticationModificationUpgradePasswordToStrongPasswordRequest: ASAccountAuthenticationModificationRequest, @unchecked Sendable {
    public let user: String
    public let serviceIdentifier: ASCredentialServiceIdentifier
    public let userInfo: [AnyHashable: Any]?

    public init(user: String, serviceIdentifier: ASCredentialServiceIdentifier, userInfo: [AnyHashable: Any]?) {
        self.user = user
        self.serviceIdentifier = serviceIdentifier
        self.userInfo = userInfo
        super.init()
    }
}

/// What an account modification controller tells its delegate.
public protocol ASAccountAuthenticationModificationControllerDelegate: NSObjectProtocol {
    @MainActor func accountAuthenticationModificationController(_ controller: ASAccountAuthenticationModificationController,
                                                                didSuccessfullyComplete request: ASAccountAuthenticationModificationRequest,
                                                                userInfo: [AnyHashable: Any]?)
    @MainActor func accountAuthenticationModificationController(_ controller: ASAccountAuthenticationModificationController,
                                                                didFail request: ASAccountAuthenticationModificationRequest, error: any Error)
}

extension ASAccountAuthenticationModificationControllerDelegate {
    @MainActor public func accountAuthenticationModificationController(_ controller: ASAccountAuthenticationModificationController,
                                                                       didSuccessfullyComplete request: ASAccountAuthenticationModificationRequest,
                                                                       userInfo: [AnyHashable: Any]?) {}
    @MainActor public func accountAuthenticationModificationController(_ controller: ASAccountAuthenticationModificationController,
                                                                       didFail request: ASAccountAuthenticationModificationRequest, error: any Error) {}
}

/// Provides the window an account modification controller presents from.
public protocol ASAccountAuthenticationModificationControllerPresentationContextProviding: NSObjectProtocol {
    @MainActor func presentationAnchor(for controller: ASAccountAuthenticationModificationController) -> ASPresentationAnchor
}

/// Runs an account modification request through the app's extension. A page has no such
/// extension to run it, so the delegate hears `.notHandled`.
open class ASAccountAuthenticationModificationController: NSObject, @unchecked Sendable {
    open weak var delegate: (any ASAccountAuthenticationModificationControllerDelegate)?
    open weak var presentationContextProvider: (any ASAccountAuthenticationModificationControllerPresentationContextProviding)?

    public override init() { super.init() }

    open func perform(_ request: ASAccountAuthenticationModificationRequest) {
        let controller = self
        Task { @MainActor in
            controller.delegate?.accountAuthenticationModificationController(controller, didFail: request, error: ASAuthorizationError(.notHandled))
        }
    }
}

/// The context an account modification extension answers through.
open class ASAccountAuthenticationModificationExtensionContext: NSObject, @unchecked Sendable {
    /// How the extension ended the request it was given.
    package enum Answer {
        case changedPassword(ASPasswordCredential)
        case upgradedToSignInWithApple
        case canceled(any Error)
    }

    private let lock = NSLock()
    private var _answer: Answer?

    public override init() { super.init() }

    /// What the extension answered, if it has.
    package var answer: Answer? { lock.withLock { _answer } }

    /// Asks the person to sign in with Apple for the account; fails on the web, with no Apple ID sheet to show.
    open func getSignInWithAppleUpgradeAuthorization(state: String?, nonce: String?,
                                                     completionHandler: @escaping (ASAuthorizationAppleIDCredential?, (any Error)?) -> Void) {
        completionHandler(nil, ASAuthorizationError(.notHandled))
    }
    open func requestSignInWithAppleUpgradeAuthorization(state: String?, nonce: String?) async throws -> ASAuthorizationAppleIDCredential {
        throw ASAuthorizationError(.notHandled)
    }

    /// The account now signs in with Apple.
    open func completeUpgradeToSignInWithApple(userInfo: [AnyHashable: Any]? = nil) {
        lock.withLock { _answer = .upgradedToSignInWithApple }
    }

    /// The account's password changed to this one.
    open func completeChangePasswordRequest(updatedCredential: ASPasswordCredential, userInfo: [AnyHashable: Any]? = nil) {
        lock.withLock { _answer = .changedPassword(updatedCredential) }
    }

    /// Ends the request without a change.
    open func cancelRequest(withError error: any Error) {
        lock.withLock { _answer = .canceled(error) }
    }
}

/// The view controller an account modification extension subclasses.
open class ASAccountAuthenticationModificationViewController: UIViewController {
    public let extensionContext = ASAccountAuthenticationModificationExtensionContext()

    /// Moves the account to Sign in with Apple with no interface; by default it asks to show one.
    open func convertAccountToSignInWithAppleWithoutUserInteraction(for serviceIdentifier: ASCredentialServiceIdentifier,
                                                                     existingCredential: ASPasswordCredential, userInfo: [AnyHashable: Any]?) {
        extensionContext.cancelRequest(withError: ASExtensionError(.userInteractionRequired))
    }
    /// Shows the interface for moving the account to Sign in with Apple.
    open func prepareInterfaceToConvertAccountToSignInWithApple(for serviceIdentifier: ASCredentialServiceIdentifier,
                                                                existingCredential: ASPasswordCredential, userInfo: [AnyHashable: Any]?) {}
    /// Changes the account's password with no interface; by default it asks to show one.
    open func changePasswordWithoutUserInteraction(for serviceIdentifier: ASCredentialServiceIdentifier, existingCredential: ASPasswordCredential,
                                                   newPassword: String, userInfo: [AnyHashable: Any]?) {
        extensionContext.cancelRequest(withError: ASExtensionError(.userInteractionRequired))
    }
    /// Shows the interface for changing the account's password.
    open func prepareInterfaceToChangePassword(for serviceIdentifier: ASCredentialServiceIdentifier, existingCredential: ASPasswordCredential,
                                               newPassword: String, userInfo: [AnyHashable: Any]?) {}
    /// The person dismissed the extension's interface.
    open func cancelRequest() {
        extensionContext.cancelRequest(withError: ASExtensionError(.userCanceled))
    }
}
