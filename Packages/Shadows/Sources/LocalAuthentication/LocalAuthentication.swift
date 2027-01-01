// Apple's `LocalAuthentication` module for wasm. A page has no Face ID, Touch ID or device
// passcode it can ask for, so a context reports that no biometry is available: `canEvaluatePolicy`
// answers false with `LAError.biometryNotAvailable` (or `.passcodeNotSet` for the owner policy) and
// `evaluatePolicy` replies false with the same error, on a later turn as Apple's does. Apps then
// take the path they already have for a device without biometry. Like Apple's, it brings
// Foundation in with it: a file that imports only it and the Composable Architecture names
// `NSError`, `URL` and `ByteCountFormatter` (EhPanda's authorization client and settings).
// iOS 16's rights and iOS 18's environment and domain state say the same: a right never
// authorizes (its key and secret fail as an unauthorized right's do), the environment has no
// biometry or companion and no usable passcode, and the domain state has no biometry to hash.
// Evaluating a policy or an access control and authorizing a right are stubs only in a page: a
// browser can't reach the device's Face ID, Touch ID or passcode, though a desktop app could later.
// Each warns once (`_WebStub.pageOnly`); creating a context or a right, and the properties, stay silent.
#if os(WASI)
@_exported import Foundation
import WebFoundation

public let LAErrorDomain = "com.apple.LocalAuthentication"
public let LATouchIDAuthenticationMaximumAllowableReuseDuration: TimeInterval = 300

public enum LAPolicy: Int, Sendable {
    case deviceOwnerAuthenticationWithBiometrics = 1
    case deviceOwnerAuthentication = 2
    case deviceOwnerAuthenticationWithWatch = 3
    case deviceOwnerAuthenticationWithBiometricsOrWatch = 4
    case deviceOwnerAuthenticationWithWristDetection = 5

    /// iOS 18's names for the watch policies: any paired companion device.
    public static let deviceOwnerAuthenticationWithCompanion = LAPolicy.deviceOwnerAuthenticationWithWatch
    public static let deviceOwnerAuthenticationWithBiometricsOrCompanion = LAPolicy.deviceOwnerAuthenticationWithBiometricsOrWatch
}

public enum LABiometryType: Int, Sendable {
    case none = 0
    case touchID = 1
    case faceID = 2
    case opticID = 4
}

public enum LACredentialType: Int, Sendable {
    case applicationPassword = 0
    case smartCardPIN = -3
}

/// A device that can authenticate for this one.
public struct LACompanionType: RawRepresentable, Hashable, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let watch = LACompanionType(rawValue: 1)
    public static let mac = LACompanionType(rawValue: 2)
    public static let vision = LACompanionType(rawValue: 4)
}

public enum LAAccessControlOperation: Int, Sendable {
    case createItem, useItem, createKey, useKeySign, useKeyDecrypt, useKeyKeyExchange
}

/// An error from `LAContext`, with Apple's codes.
public struct LAError: Error, Hashable, Sendable, CustomNSError, LocalizedError {
    public enum Code: Int, Sendable {
        case authenticationFailed = -1
        case userCancel = -2
        case userFallback = -3
        case systemCancel = -4
        case passcodeNotSet = -5
        case biometryNotAvailable = -6
        case biometryNotEnrolled = -7
        case biometryLockout = -8
        case appCancel = -9
        case invalidContext = -10
        case watchNotAvailable = -11
        case biometryNotPaired = -12
        case biometryDisconnected = -13
        case invalidDimensions = -14
        case notInteractive = -1004

        public static let touchIDNotAvailable = Code.biometryNotAvailable
        public static let touchIDNotEnrolled = Code.biometryNotEnrolled
        public static let touchIDLockout = Code.biometryLockout
        /// iOS 18's name for `watchNotAvailable`.
        public static let companionNotAvailable = Code.watchNotAvailable

        /// `catch LAError.userCancel` and `case LAError.userCancel:` on an `Error`.
        public static func ~= (code: Code, error: any Error) -> Bool {
            if let error = error as? LAError { return error.code == code }
            let value: Any = error
            if let error = value as? NSError { return error.domain == LAErrorDomain && error.code == code.rawValue }
            return false
        }
    }

    public let code: Code

    public init(_ code: Code) { self.code = code }

    public static var errorDomain: String { LAErrorDomain }
    public var errorCode: Int { code.rawValue }
    public var errorUserInfo: [String: Any] { [NSLocalizedDescriptionKey: LAError.describe(code)] }
    public var errorDescription: String? { LAError.describe(code) }

    public static let authenticationFailed = Code.authenticationFailed
    public static let userCancel = Code.userCancel
    public static let userFallback = Code.userFallback
    public static let systemCancel = Code.systemCancel
    public static let passcodeNotSet = Code.passcodeNotSet
    public static let biometryNotAvailable = Code.biometryNotAvailable
    public static let biometryNotEnrolled = Code.biometryNotEnrolled
    public static let biometryLockout = Code.biometryLockout
    public static let appCancel = Code.appCancel
    public static let invalidContext = Code.invalidContext
    public static let watchNotAvailable = Code.watchNotAvailable
    public static let biometryNotPaired = Code.biometryNotPaired
    public static let biometryDisconnected = Code.biometryDisconnected
    public static let invalidDimensions = Code.invalidDimensions
    public static let notInteractive = Code.notInteractive
    public static let touchIDNotAvailable = Code.biometryNotAvailable
    public static let touchIDNotEnrolled = Code.biometryNotEnrolled
    public static let touchIDLockout = Code.biometryLockout
    public static let companionNotAvailable = Code.watchNotAvailable

    fileprivate static func describe(_ code: Code) -> String {
        switch code {
        case .biometryNotAvailable: "Biometry is not available on this device."
        case .passcodeNotSet: "A passcode is not set on this device."
        case .appCancel: "Authentication was canceled by the app."
        case .invalidContext: "The context was invalidated."
        default: "Authentication failed."
        }
    }
}

/// Where an app asks for the device owner's authentication. Nothing here can authenticate.
open class LAContext: NSObject, @unchecked Sendable {
    open var localizedFallbackTitle: String?
    open var localizedCancelTitle: String?
    open var localizedReason = ""
    open var touchIDAuthenticationAllowableReuseDuration: TimeInterval = 0
    open var interactionNotAllowed = false
    open var biometryType: LABiometryType { .none }
    open var evaluatedPolicyDomainState: Data? { nil }
    private var invalidated = false

    public override init() { super.init() }

    /// Whether `policy` can be evaluated: never in a browser.
    open func canEvaluatePolicy(_ policy: LAPolicy, error: UnsafeMutablePointer<NSError?>?) -> Bool {
        let failure = failure(for: policy)
        // Stub only (SwiftUI Web): a page can't reach Face ID, Touch ID or the device passcode.
        _WebStub.pageOnly("LAContext.canEvaluatePolicy(_:error:)", "it answers false with the policy's error, as on a device without biometry")
        error?.pointee = NSError(domain: LAErrorDomain, code: failure.errorCode, userInfo: failure.errorUserInfo)
        return false
    }

    /// Replies `false` with the reason on the main queue's next turn.
    open func evaluatePolicy(_ policy: LAPolicy, localizedReason: String,
                             reply: @escaping @Sendable (Bool, (any Error)?) -> Void) {
        let failure = failure(for: policy)
        // Stub only (SwiftUI Web): a page can't ask for Face ID, Touch ID or the device passcode.
        _WebStub.pageOnly("LAContext.evaluatePolicy(_:localizedReason:reply:)", "it replies false with the policy's error and nobody is asked")
        DispatchQueue.main.async { reply(false, failure) }
    }

    open func evaluatePolicy(_ policy: LAPolicy, localizedReason: String) async throws -> Bool {
        // Stub only (SwiftUI Web): a page can't ask for Face ID, Touch ID or the device passcode.
        _WebStub.pageOnly("LAContext.evaluatePolicy(_:localizedReason:)", "it throws the policy's error and nobody is asked")
        throw failure(for: policy)
    }

    open func evaluateAccessControl(_ accessControl: Any, operation: LAAccessControlOperation, localizedReason: String,
                                    reply: @escaping @Sendable (Bool, (any Error)?) -> Void) {
        let failure = invalidated ? LAError(.invalidContext) : LAError(.biometryNotAvailable)
        // Stub only (SwiftUI Web): a page can't ask for Face ID, Touch ID or the device passcode.
        _WebStub.pageOnly("LAContext.evaluateAccessControl(_:operation:localizedReason:reply:)", "it replies false with .biometryNotAvailable and nobody is asked")
        DispatchQueue.main.async { reply(false, failure) }
    }

    open func evaluateAccessControl(_ accessControl: Any, operation: LAAccessControlOperation, localizedReason: String) async throws -> Bool {
        // Stub only (SwiftUI Web): a page can't ask for Face ID, Touch ID or the device passcode.
        _WebStub.pageOnly("LAContext.evaluateAccessControl(_:operation:localizedReason:)", "it throws .biometryNotAvailable and nobody is asked")
        throw invalidated ? LAError(.invalidContext) : LAError(.biometryNotAvailable)
    }

    /// The biometry and companions as this context sees them: none in a page.
    open var domainState: LADomainState { LADomainState() }

    open func setCredential(_ credential: Data?, type: LACredentialType) -> Bool { false }
    open func isCredentialSet(_ type: LACredentialType) -> Bool { false }

    /// Ends the context: later evaluations fail with `.invalidContext`.
    open func invalidate() { invalidated = true }

    private func failure(for policy: LAPolicy) -> LAError {
        if invalidated { return LAError(.invalidContext) }
        switch policy {
        case .deviceOwnerAuthentication: return LAError(.passcodeNotSet)
        case .deviceOwnerAuthenticationWithWatch: return LAError(.watchNotAvailable)
        default: return LAError(.biometryNotAvailable)
        }
    }
}

// MARK: Constants (the C names)

public let kLAErrorDomain = LAErrorDomain
public let kLAPolicyDeviceOwnerAuthenticationWithBiometrics = LAPolicy.deviceOwnerAuthenticationWithBiometrics.rawValue
public let kLAPolicyDeviceOwnerAuthentication = LAPolicy.deviceOwnerAuthentication.rawValue
public let kLAPolicyDeviceOwnerAuthenticationWithWatch = LAPolicy.deviceOwnerAuthenticationWithWatch.rawValue
public let kLAPolicyDeviceOwnerAuthenticationWithCompanion = LAPolicy.deviceOwnerAuthenticationWithWatch.rawValue
public let kLAPolicyDeviceOwnerAuthenticationWithBiometricsOrWatch = LAPolicy.deviceOwnerAuthenticationWithBiometricsOrWatch.rawValue
public let kLAPolicyDeviceOwnerAuthenticationWithBiometricsOrCompanion = LAPolicy.deviceOwnerAuthenticationWithBiometricsOrWatch.rawValue
public let kLAPolicyDeviceOwnerAuthenticationWithWristDetection = LAPolicy.deviceOwnerAuthenticationWithWristDetection.rawValue
public let kLAErrorAuthenticationFailed = LAError.Code.authenticationFailed.rawValue
public let kLAErrorUserCancel = LAError.Code.userCancel.rawValue
public let kLAErrorUserFallback = LAError.Code.userFallback.rawValue
public let kLAErrorSystemCancel = LAError.Code.systemCancel.rawValue
public let kLAErrorPasscodeNotSet = LAError.Code.passcodeNotSet.rawValue
public let kLAErrorBiometryNotAvailable = LAError.Code.biometryNotAvailable.rawValue
public let kLAErrorBiometryNotEnrolled = LAError.Code.biometryNotEnrolled.rawValue
public let kLAErrorBiometryLockout = LAError.Code.biometryLockout.rawValue
public let kLAErrorTouchIDNotAvailable = LAError.Code.biometryNotAvailable.rawValue
public let kLAErrorTouchIDNotEnrolled = LAError.Code.biometryNotEnrolled.rawValue
public let kLAErrorTouchIDLockout = LAError.Code.biometryLockout.rawValue
public let kLAErrorAppCancel = LAError.Code.appCancel.rawValue
public let kLAErrorInvalidContext = LAError.Code.invalidContext.rawValue
public let kLAErrorWatchNotAvailable = LAError.Code.watchNotAvailable.rawValue
public let kLAErrorCompanionNotAvailable = LAError.Code.watchNotAvailable.rawValue
public let kLAErrorBiometryNotPaired = LAError.Code.biometryNotPaired.rawValue
public let kLAErrorBiometryDisconnected = LAError.Code.biometryDisconnected.rawValue
public let kLAErrorInvalidDimensions = LAError.Code.invalidDimensions.rawValue
public let kLAErrorNotInteractive = LAError.Code.notInteractive.rawValue
public let kLABiometryTypeNone = LABiometryType.none.rawValue
public let kLABiometryTypeTouchID = LABiometryType.touchID.rawValue
public let kLABiometryTypeFaceID = LABiometryType.faceID.rawValue
public let kLABiometryTypeOpticID = LABiometryType.opticID.rawValue
public let kLACompanionTypeNone = 0
public let kLACompanionTypeWatch = LACompanionType.watch.rawValue
public let kLACompanionTypeMac = LACompanionType.mac.rawValue
public let kLACompanionTypeVision = LACompanionType.vision.rawValue
public let kLACredentialTypeApplicationPassword = LACredentialType.applicationPassword.rawValue
public let kLACredentialSmartCardPIN = LACredentialType.smartCardPIN.rawValue
public let kLAAccessControlOperationCreateItem = LAAccessControlOperation.createItem.rawValue
public let kLAAccessControlOperationUseItem = LAAccessControlOperation.useItem.rawValue
public let kLAAccessControlOperationCreateKey = LAAccessControlOperation.createKey.rawValue
public let kLAAccessControlOperationUseKeySign = LAAccessControlOperation.useKeySign.rawValue
public let kLAAccessControlOperationUseKeyDecrypt = LAAccessControlOperation.useKeyDecrypt.rawValue
public let kLAAccessControlOperationUseKeyKeyExchange = LAAccessControlOperation.useKeyKeyExchange.rawValue

// MARK: Domain state (iOS 18)

/// What the context's biometry and companions are, hashed so an app can tell when they change.
public final class LADomainState: NSObject, @unchecked Sendable {
    public let biometry = LADomainStateBiometry()
    public let companion = LADomainStateCompanion()
    /// Nothing enrolled to hash.
    public var stateHash: Data? { nil }
}

public final class LADomainStateBiometry: NSObject, @unchecked Sendable {
    public var biometryType: LABiometryType { .none }
    public var stateHash: Data? { nil }
}

public final class LADomainStateCompanion: NSObject, @unchecked Sendable {
    public var availableCompanionTypes: Set<LACompanionType> { [] }
    public var stateHash: Data? { nil }
    public func stateHash(for companionType: LACompanionType) -> Data? { nil }
}

// MARK: Environment (iOS 18)

/// The user's authentication mechanisms and their state: in a page, a passcode that isn't set.
public final class LAEnvironment: NSObject, @unchecked Sendable {
    /// One way to authenticate.
    public class Mechanism: NSObject, @unchecked Sendable {
        public var isUsable: Bool { false }
        public var localizedName: String { "" }
        public var iconSystemName: String { "" }
    }

    public final class MechanismBiometry: Mechanism, @unchecked Sendable {
        public var biometryType: LABiometryType { .none }
        public var isEnrolled: Bool { false }
        public var isLockedOut: Bool { false }
        public var stateHash: Data { Data() }
        public var builtInSensorInaccessible: Bool { false }
    }

    public final class MechanismUserPassword: Mechanism, @unchecked Sendable {
        public var isSet: Bool { false }
        public override var localizedName: String { "Passcode" }
        public override var iconSystemName: String { "key.fill" }
    }

    public final class MechanismCompanion: Mechanism, @unchecked Sendable {
        public let type: LACompanionType
        public var stateHash: Data? { nil }
        init(type: LACompanionType) { self.type = type }
    }

    /// The mechanisms at one moment.
    public final class State: NSObject, @unchecked Sendable {
        public var biometry: MechanismBiometry? { nil }
        public let userPassword: MechanismUserPassword? = MechanismUserPassword()
        public var companions: [MechanismCompanion] { [] }
        public var allMechanisms: [Mechanism] { userPassword.map { [$0] } ?? [] }
    }

    /// Told when the state changes (it doesn't, in a page).
    public protocol Observer: AnyObject {
        func environment(_ environment: LAEnvironment, stateDidChangeFromOldState oldState: LAEnvironment.State)
    }

    public static let currentUser = LAEnvironment()
    public let state = State()

    public func addObserver(_ observer: any Observer) {}
    public func removeObserver(_ observer: any Observer) {}
}

// MARK: Rights (iOS 16)

/// What authorizing a right requires.
public struct LAAuthenticationRequirement: Sendable {
    let biometric: Bool
    public static let `default` = LAAuthenticationRequirement(biometric: false)
    public static let biometry = LAAuthenticationRequirement(biometric: true)
    public static let biometryCurrentSet = LAAuthenticationRequirement(biometric: true)
    public static func biometry(fallback: LABiometryFallbackRequirement) -> LAAuthenticationRequirement {
        LAAuthenticationRequirement(biometric: true)
    }
}

/// What a biometric requirement falls back to.
public struct LABiometryFallbackRequirement: Sendable {
    public static let `default` = LABiometryFallbackRequirement()
    public static let devicePasscode = LABiometryFallbackRequirement()
}

/// A right the user grants by authenticating. In a page none can be granted.
open class LARight: NSObject, @unchecked Sendable {
    public enum State: Int, Sendable {
        case unknown = 0, authorizing, authorized, notAuthorized
    }

    open private(set) var state = State.unknown
    open var tag = 0
    let requirement: LAAuthenticationRequirement

    public override convenience init() { self.init(requirement: .default) }

    public init(requirement: LAAuthenticationRequirement) {
        self.requirement = requirement
        super.init()
    }

    /// Why authorizing fails: no biometry, or no passcode for the default requirement.
    var failure: LAError { LAError(requirement.biometric ? .biometryNotAvailable : .passcodeNotSet) }

    open func authorize(localizedReason: String) async throws {
        state = .notAuthorized
        // Stub only (SwiftUI Web): a page can't ask for Face ID, Touch ID or the device passcode.
        _WebStub.pageOnly("LARight.authorize(localizedReason:)", "the right is never authorized and it throws")
        throw failure
    }

    open func authorize(localizedReason: String, completion: @escaping @Sendable ((any Error)?) -> Void) {
        state = .notAuthorized
        let failure = failure
        // Stub only (SwiftUI Web): a page can't ask for Face ID, Touch ID or the device passcode.
        _WebStub.pageOnly("LARight.authorize(localizedReason:completion:)", "the right is never authorized and the completion gets an error")
        DispatchQueue.main.async { completion(failure) }
    }

    open func checkCanAuthorize() async throws { throw failure }

    open func checkCanAuthorize(completion: @escaping @Sendable ((any Error)?) -> Void) {
        let failure = failure
        DispatchQueue.main.async { completion(failure) }
    }

    open func deauthorize() async { state = .notAuthorized }

    open func deauthorize(completion: @escaping @Sendable () -> Void) {
        state = .notAuthorized
        DispatchQueue.main.async { completion() }
    }
}

/// A right kept in the store, with a key and a secret only an authorized right can use.
open class LAPersistedRight: LARight, @unchecked Sendable {
    public let key: LAPrivateKey
    public let secret: LASecret

    init(requirement: LAAuthenticationRequirement, secret: Data?) {
        let failure = LAError(requirement.biometric ? .biometryNotAvailable : .passcodeNotSet)
        key = LAPrivateKey(failure: failure)
        self.secret = LASecret(failure: failure)
        super.init(requirement: requirement)
    }
}

/// A right's secret, readable once the right is authorized: never, in a page.
public final class LASecret: NSObject, @unchecked Sendable {
    let failure: LAError
    init(failure: LAError) { self.failure = failure }

    public var rawData: Data {
        get async throws { throw failure }
    }

    public func loadData(completion: @escaping @Sendable (Data?, (any Error)?) -> Void) {
        let failure = failure
        DispatchQueue.main.async { completion(nil, failure) }
    }
}

/// A right's private key: each use needs the right authorized, so each fails.
public final class LAPrivateKey: NSObject, @unchecked Sendable {
    let failure: LAError
    public let publicKey: LAPublicKey

    init(failure: LAError) {
        self.failure = failure
        publicKey = LAPublicKey(failure: failure)
    }

    public func canSign(using algorithm: SecKeyAlgorithm) -> Bool { false }
    public func canDecrypt(using algorithm: SecKeyAlgorithm) -> Bool { false }
    public func canExchangeKeys(using algorithm: SecKeyAlgorithm) -> Bool { false }

    public func sign(_ data: Data, algorithm: SecKeyAlgorithm) async throws -> Data { throw failure }
    public func sign(_ data: Data, algorithm: SecKeyAlgorithm, completion: @escaping @Sendable (Data?, (any Error)?) -> Void) {
        fail(completion)
    }

    public func decrypt(_ data: Data, algorithm: SecKeyAlgorithm) async throws -> Data { throw failure }
    public func decrypt(_ data: Data, algorithm: SecKeyAlgorithm, completion: @escaping @Sendable (Data?, (any Error)?) -> Void) {
        fail(completion)
    }

    public func exchangeKeys(publicKey: Data, algorithm: SecKeyAlgorithm, parameters: [AnyHashable: Any]) async throws -> Data {
        throw failure
    }
    public func exchangeKeys(publicKey: Data, algorithm: SecKeyAlgorithm, parameters: [AnyHashable: Any],
                             completion: @escaping @Sendable (Data?, (any Error)?) -> Void) {
        fail(completion)
    }

    private func fail(_ completion: @escaping @Sendable (Data?, (any Error)?) -> Void) {
        let failure = failure
        DispatchQueue.main.async { completion(nil, failure) }
    }
}

/// A right's public key. A page made no key pair, so there are no bytes to export or use.
public final class LAPublicKey: NSObject, @unchecked Sendable {
    let failure: LAError
    init(failure: LAError) { self.failure = failure }

    public var bytes: Data {
        get async throws { throw failure }
    }

    public func exportBytes(completion: @escaping @Sendable (Data?, (any Error)?) -> Void) {
        let failure = failure
        DispatchQueue.main.async { completion(nil, failure) }
    }

    public func canEncrypt(using algorithm: SecKeyAlgorithm) -> Bool { false }
    public func canVerify(using algorithm: SecKeyAlgorithm) -> Bool { false }

    public func encrypt(_ data: Data, algorithm: SecKeyAlgorithm) async throws -> Data { throw failure }
    public func encrypt(_ data: Data, algorithm: SecKeyAlgorithm, completion: @escaping @Sendable (Data?, (any Error)?) -> Void) {
        let failure = failure
        DispatchQueue.main.async { completion(nil, failure) }
    }

    public func verify(_ signedData: Data, signature: Data, algorithm: SecKeyAlgorithm) async throws { throw failure }
    public func verify(_ signedData: Data, signature: Data, algorithm: SecKeyAlgorithm,
                       completion: @escaping @Sendable ((any Error)?) -> Void) {
        let failure = failure
        DispatchQueue.main.async { completion(failure) }
    }
}

/// The app's saved rights, kept for as long as the page is open.
public final class LARightStore: NSObject, @unchecked Sendable {
    public static let shared = LARightStore()
    private var rights: [String: LAPersistedRight] = [:]

    public func right(forIdentifier identifier: String) async throws -> LAPersistedRight {
        guard let right = rights[identifier] else { throw LAError(.authenticationFailed) }
        return right
    }

    public func right(forIdentifier identifier: String, completion: @escaping @Sendable (LAPersistedRight?, (any Error)?) -> Void) {
        let right = rights[identifier]
        DispatchQueue.main.async { completion(right, right == nil ? LAError(.authenticationFailed) : nil) }
    }

    public func saveRight(_ right: LARight, identifier: String) async throws -> LAPersistedRight {
        save(right, identifier, nil)
    }

    public func saveRight(_ right: LARight, identifier: String, secret: Data) async throws -> LAPersistedRight {
        save(right, identifier, secret)
    }

    public func saveRight(_ right: LARight, identifier: String, completion: @escaping @Sendable (LAPersistedRight?, (any Error)?) -> Void) {
        let saved = save(right, identifier, nil)
        DispatchQueue.main.async { completion(saved, nil) }
    }

    public func saveRight(_ right: LARight, identifier: String, secret: Data,
                          completion: @escaping @Sendable (LAPersistedRight?, (any Error)?) -> Void) {
        let saved = save(right, identifier, secret)
        DispatchQueue.main.async { completion(saved, nil) }
    }

    public func removeRight(_ right: LAPersistedRight) async throws {
        rights = rights.filter { $0.value !== right }
    }

    public func removeRight(_ right: LAPersistedRight, completion: @escaping @Sendable ((any Error)?) -> Void) {
        rights = rights.filter { $0.value !== right }
        DispatchQueue.main.async { completion(nil) }
    }

    public func removeRight(forIdentifier identifier: String) async throws { rights[identifier] = nil }

    public func removeRight(forIdentifier identifier: String, completion: @escaping @Sendable ((any Error)?) -> Void) {
        rights[identifier] = nil
        DispatchQueue.main.async { completion(nil) }
    }

    public func removeAllRights() async throws { rights = [:] }

    public func removeAllRights(completion: @escaping @Sendable ((any Error)?) -> Void) {
        rights = [:]
        DispatchQueue.main.async { completion(nil) }
    }

    @discardableResult
    private func save(_ right: LARight, _ identifier: String, _ secret: Data?) -> LAPersistedRight {
        let saved = LAPersistedRight(requirement: right.requirement, secret: secret)
        saved.tag = right.tag
        rights[identifier] = saved
        return saved
    }
}

#endif
