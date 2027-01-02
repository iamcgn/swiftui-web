// iOS 26's credential exchange and credential reporting for AuthenticationServices, plus the
// errors of credential provider extensions and the identity store.
//
// Credential exchange moves a person's accounts between password managers as the FIDO
// Alliance's Credential Exchange Format: the `ASImportable…` types are that format's accounts,
// items, collections and credentials, compared and coded as Apple's are, so an app can build,
// read and save them. A page has no system credential manager to hand them to or take them
// from, so asking to export ends with `ASAuthorizationError.credentialExport` and importing
// with `.credentialImport`, as on a device with no manager that takes part. Exporting and
// importing are stubs only in a browser and the desktop app, which have no system credential
// manager: each warns once in the console (`_WebStub`).
//
// Reporting passkeys goes to the browser's WebAuthn Signal API (`PublicKeyCredential`'s
// `signalUnknownCredential`, `signalAllAcceptedCredentials` and `signalCurrentUserDetails`),
// which tells the browser's own passkey manager the same things Apple's tells the iCloud
// Keychain; a browser without the API is told nothing. Saving a password goes to the browser's
// password store (`navigator.credentials.store`), where the browser has one.
#if os(WASI)
import WebFoundation
#else
import Foundation
import WebFoundation   // _WebStub
#endif
import SwiftUI
import AuthenticationServicesHost

// MARK: - The credential exchange format

/// A person's credentials as one credential manager exports them for another.
public struct ASExportedCredentialData: Hashable, Codable, Sendable {
    /// The version of the Credential Exchange Format the data follows.
    public enum FormatVersion: String, CaseIterable, Hashable, Codable, Sendable {
        case v1
    }

    public var accounts: [ASImportableAccount]
    public var formatVersion: FormatVersion
    public var exporterRelyingPartyIdentifier: String
    public var exporterDisplayName: String
    public var timestamp: Date

    public init(accounts: [ASImportableAccount] = [], formatVersion: FormatVersion = .v1, exporterRelyingPartyIdentifier: String,
                exporterDisplayName: String, timestamp: Date = Date()) {
        self.accounts = accounts
        self.formatVersion = formatVersion
        self.exporterRelyingPartyIdentifier = exporterRelyingPartyIdentifier
        self.exporterDisplayName = exporterDisplayName
        self.timestamp = timestamp
    }
}

/// One person's account in a credential manager: its items and the collections that group them.
public struct ASImportableAccount: Hashable, Codable, Sendable {
    public var id: Data
    public var userName: String
    public var email: String
    public var fullName: String?
    public var collections: [ASImportableCollection]
    public var items: [ASImportableItem]

    public init(id: Data, userName: String, email: String, fullName: String? = nil,
                collections: [ASImportableCollection] = [], items: [ASImportableItem] = []) {
        self.id = id
        self.userName = userName
        self.email = email
        self.fullName = fullName
        self.collections = collections
        self.items = items
    }
}

/// A folder of items, which may hold folders of its own.
public struct ASImportableCollection: Hashable, Codable, Sendable {
    public var id: Data
    public var created: Date
    public var lastModified: Date
    public var title: String
    public var subtitle: String?
    public var items: [ASImportableLinkedItem]
    public var subcollections: [ASImportableCollection]

    public init(id: Data, created: Date = Date(), lastModified: Date = Date(), title: String, subtitle: String? = nil,
                items: [ASImportableLinkedItem] = [], subcollections: [ASImportableCollection] = []) {
        self.id = id
        self.created = created
        self.lastModified = lastModified
        self.title = title
        self.subtitle = subtitle
        self.items = items
        self.subcollections = subcollections
    }
}

/// An item by its id, in this account or another.
public struct ASImportableLinkedItem: Hashable, Codable, Sendable {
    public var item: Data
    public var account: Data?

    public init(item: Data, account: Data? = nil) {
        self.item = item
        self.account = account
    }
}

/// One entry in a credential manager: a login, a card, a note, and the like, with the sites and
/// apps it is for.
public struct ASImportableItem: Hashable, Codable, Sendable {
    public var id: Data
    public var created: Date
    public var lastModified: Date
    public var title: String
    public var subtitle: String?
    public var favorite: Bool?
    public var scope: ASImportableCredentialScope?
    public var credentials: [ASImportableCredential]
    public var tags: [String]

    public init(id: Data, created: Date, lastModified: Date, title: String, subtitle: String? = nil, favorite: Bool? = nil,
                scope: ASImportableCredentialScope? = nil, credentials: [ASImportableCredential], tags: [String] = []) {
        self.id = id
        self.created = created
        self.lastModified = lastModified
        self.title = title
        self.subtitle = subtitle
        self.favorite = favorite
        self.scope = scope
        self.credentials = credentials
        self.tags = tags
    }

    /// An item made and last changed now.
    public init(id: Data, title: String, subtitle: String? = nil, favorite: Bool? = nil,
                scope: ASImportableCredentialScope? = nil, credentials: [ASImportableCredential], tags: [String] = []) {
        let now = Date()
        self.init(id: id, created: now, lastModified: now, title: title, subtitle: subtitle, favorite: favorite,
                  scope: scope, credentials: credentials, tags: tags)
    }
}

/// The sites and Android apps an item's credentials are for.
public struct ASImportableCredentialScope: Hashable, Codable, Sendable {
    /// An Android app's signing certificate, by its fingerprint.
    public struct AndroidAppCertificationFingerprint: Hashable, Codable, Sendable {
        public var fingerprint: Data
        public var hashAlgorithm: String
        public init(fingerprint: Data, hashAlgorithm: String) {
            self.fingerprint = fingerprint
            self.hashAlgorithm = hashAlgorithm
        }
    }

    /// An Android app, by its package name.
    public struct AndroidAppID: Hashable, Codable, Sendable {
        public var bundleID: String
        public var certificate: AndroidAppCertificationFingerprint?
        public var name: String?
        public init(bundleID: String, certificate: AndroidAppCertificationFingerprint? = nil, name: String? = nil) {
            self.bundleID = bundleID
            self.certificate = certificate
            self.name = name
        }
    }

    public var urls: [URL]
    public var androidApps: [AndroidAppID]

    public init(urls: [URL] = [], androidApps: [AndroidAppID] = []) {
        self.urls = urls
        self.androidApps = androidApps
    }
}

/// A value the person can see and change in their credential manager, with what kind it is.
public struct ASImportableEditableField: Hashable, Codable, Sendable {
    public enum FieldType: String, Hashable, Codable, Sendable {
        case string
        case concealedString = "concealed-string"
        case email
        case number
        case boolean
        case date
        case yearMonth = "year-month"
        case wifiNetworkSecurityType = "wifi-network-security-type"
        case countryCode = "country-code"
        case subdivisionCode = "subdivision-code"
    }

    public var id: Data?
    public var fieldType: FieldType
    public var value: String
    public var label: String?

    public init(id: Data? = nil, fieldType: FieldType, value: String, label: String? = nil) {
        self.id = id
        self.fieldType = fieldType
        self.value = value
        self.label = label
    }
}

/// One credential of an item.
public enum ASImportableCredential: Hashable, Codable, Sendable {
    case basicAuthentication(BasicAuthentication)
    case passkey(Passkey)
    case totp(TOTP)
    case note(Note)
    case creditCard(CreditCard)
    case sshKey(SSHKey)
    case address(Address)
    case apiKey(APIKey)
    case driversLicense(DriversLicense)
    case generatedPassword(GeneratedPassword)
    case identityDocument(IdentityDocument)
    case passport(Passport)
    case personName(PersonName)
    case wifi(WiFi)
    case customFields(CustomFields)
    case itemReference(ItemReference)

    public typealias Field = ASImportableEditableField

    /// A user name and password.
    public struct BasicAuthentication: Hashable, Codable, Sendable {
        public var userName: Field?
        public var password: Field?
        public init(userName: Field? = nil, password: Field? = nil) {
            self.userName = userName
            self.password = password
        }
    }

    /// A passkey with its private key, as PKCS #8 bytes.
    public struct Passkey: Hashable, Codable, Sendable {
        public var credentialID: Data
        public var relyingPartyIdentifier: String
        public var userName: String
        public var userDisplayName: String
        public var userHandle: Data
        public var key: Data
        public init(credentialID: Data, relyingPartyIdentifier: String, userName: String, userDisplayName: String, userHandle: Data, key: Data) {
            self.credentialID = credentialID
            self.relyingPartyIdentifier = relyingPartyIdentifier
            self.userName = userName
            self.userDisplayName = userDisplayName
            self.userHandle = userHandle
            self.key = key
        }
    }

    /// A time-based one-time password's secret and settings.
    public struct TOTP: Hashable, Codable, Sendable {
        public enum Algorithm: String, Hashable, Codable, Sendable {
            case sha1, sha256, sha512
        }
        public var secret: Data
        public var period: UInt16
        public var digits: UInt16
        public var userName: String?
        public var algorithm: Algorithm
        public var issuer: String?
        public init(secret: Data, period: UInt16 = 30, digits: UInt16 = 6, userName: String? = nil, algorithm: Algorithm = .sha1, issuer: String? = nil) {
            self.secret = secret
            self.period = period
            self.digits = digits
            self.userName = userName
            self.algorithm = algorithm
            self.issuer = issuer
        }
    }

    public struct Note: Hashable, Codable, Sendable {
        public var content: Field
        public init(content: Field) { self.content = content }
    }

    public struct CreditCard: Hashable, Codable, Sendable {
        public var number: Field?
        public var fullName: Field?
        public var cardType: Field?
        public var verificationNumber: Field?
        public var pin: Field?
        public var expiryDate: Field?
        public var validFrom: Field?
        public init(number: Field? = nil, fullName: Field? = nil, cardType: Field? = nil, verificationNumber: Field? = nil,
                    pin: Field? = nil, expiryDate: Field? = nil, validFrom: Field? = nil) {
            self.number = number
            self.fullName = fullName
            self.cardType = cardType
            self.verificationNumber = verificationNumber
            self.pin = pin
            self.expiryDate = expiryDate
            self.validFrom = validFrom
        }
    }

    public struct SSHKey: Hashable, Codable, Sendable {
        public var keyType: String
        public var privateKey: Data
        public var keyComment: String?
        public var creationDate: Date?
        public var expiryDate: Date?
        public var keyGenerationSource: Field?
        public init(keyType: String, privateKey: Data, keyComment: String? = nil, creationDate: Date? = nil, expiryDate: Date? = nil,
                    keyGenerationSource: Field? = nil) {
            self.keyType = keyType
            self.privateKey = privateKey
            self.keyComment = keyComment
            self.creationDate = creationDate
            self.expiryDate = expiryDate
            self.keyGenerationSource = keyGenerationSource
        }
    }

    public struct Address: Hashable, Codable, Sendable {
        public var streetAddress: Field?
        public var postalCode: Field?
        public var city: Field?
        public var territory: Field?
        public var country: Field?
        public var telephone: Field?
        public init(streetAddress: Field? = nil, postalCode: Field? = nil, city: Field? = nil, territory: Field? = nil,
                    country: Field? = nil, telephone: Field? = nil) {
            self.streetAddress = streetAddress
            self.postalCode = postalCode
            self.city = city
            self.territory = territory
            self.country = country
            self.telephone = telephone
        }
    }

    public struct APIKey: Hashable, Codable, Sendable {
        public var key: Field?
        public var userName: Field?
        public var keyType: Field?
        public var url: Field?
        public var validFrom: Field?
        public var expiryDate: Field?
        public init(key: Field? = nil, userName: Field? = nil, keyType: Field? = nil, url: Field? = nil, validFrom: Field? = nil,
                    expiryDate: Field? = nil) {
            self.key = key
            self.userName = userName
            self.keyType = keyType
            self.url = url
            self.validFrom = validFrom
            self.expiryDate = expiryDate
        }
    }

    public struct DriversLicense: Hashable, Codable, Sendable {
        public var fullName: Field?
        public var birthDate: Field?
        public var issueDate: Field?
        public var expiryDate: Field?
        public var issuingAuthority: Field?
        public var territory: Field?
        public var country: Field?
        public var licenseNumber: Field?
        public var licenseClass: Field?
        public init(fullName: Field? = nil, birthDate: Field? = nil, issueDate: Field? = nil, expiryDate: Field? = nil,
                    issuingAuthority: Field? = nil, territory: Field? = nil, country: Field? = nil, licenseNumber: Field? = nil,
                    licenseClass: Field? = nil) {
            self.fullName = fullName
            self.birthDate = birthDate
            self.issueDate = issueDate
            self.expiryDate = expiryDate
            self.issuingAuthority = issuingAuthority
            self.territory = territory
            self.country = country
            self.licenseNumber = licenseNumber
            self.licenseClass = licenseClass
        }
    }

    /// A password the credential manager made that hasn't been used with an account yet.
    public struct GeneratedPassword: Hashable, Codable, Sendable {
        public var password: String
        public init(password: String) { self.password = password }
    }

    public struct IdentityDocument: Hashable, Codable, Sendable {
        public var issuingCountry: Field?
        public var documentNumber: Field?
        public var identificationNumber: Field?
        public var nationality: Field?
        public var fullName: Field?
        public var birthDate: Field?
        public var birthPlace: Field?
        public var sex: Field?
        public var issueDate: Field?
        public var expiryDate: Field?
        public var issuingAuthority: Field?
        public init(issuingCountry: Field? = nil, documentNumber: Field? = nil, identificationNumber: Field? = nil, nationality: Field? = nil,
                    fullName: Field? = nil, birthDate: Field? = nil, birthPlace: Field? = nil, sex: Field? = nil, issueDate: Field? = nil,
                    expiryDate: Field? = nil, issuingAuthority: Field? = nil) {
            self.issuingCountry = issuingCountry
            self.documentNumber = documentNumber
            self.identificationNumber = identificationNumber
            self.nationality = nationality
            self.fullName = fullName
            self.birthDate = birthDate
            self.birthPlace = birthPlace
            self.sex = sex
            self.issueDate = issueDate
            self.expiryDate = expiryDate
            self.issuingAuthority = issuingAuthority
        }
    }

    public struct Passport: Hashable, Codable, Sendable {
        public var issuingCountry: Field?
        public var passportType: Field?
        public var passportNumber: Field?
        public var nationalIdentificationNumber: Field?
        public var nationality: Field?
        public var fullName: Field?
        public var birthDate: Field?
        public var birthPlace: Field?
        public var sex: Field?
        public var issueDate: Field?
        public var expiryDate: Field?
        public var issuingAuthority: Field?
        public init(issuingCountry: Field? = nil, passportType: Field? = nil, passportNumber: Field? = nil,
                    nationalIdentificationNumber: Field? = nil, nationality: Field? = nil, fullName: Field? = nil, birthDate: Field? = nil,
                    birthPlace: Field? = nil, sex: Field? = nil, issueDate: Field? = nil, expiryDate: Field? = nil,
                    issuingAuthority: Field? = nil) {
            self.issuingCountry = issuingCountry
            self.passportType = passportType
            self.passportNumber = passportNumber
            self.nationalIdentificationNumber = nationalIdentificationNumber
            self.nationality = nationality
            self.fullName = fullName
            self.birthDate = birthDate
            self.birthPlace = birthPlace
            self.sex = sex
            self.issueDate = issueDate
            self.expiryDate = expiryDate
            self.issuingAuthority = issuingAuthority
        }
    }

    public struct PersonName: Hashable, Codable, Sendable {
        public var title: Field?
        public var given: Field?
        public var givenInformal: Field?
        public var given2: Field?
        public var surnamePrefix: Field?
        public var surname: Field?
        public var surname2: Field?
        public var credentials: Field?
        public var generation: Field?
        public init(title: Field? = nil, given: Field? = nil, givenInformal: Field? = nil, given2: Field? = nil, surnamePrefix: Field? = nil,
                    surname: Field? = nil, surname2: Field? = nil, credentials: Field? = nil, generation: Field? = nil) {
            self.title = title
            self.given = given
            self.givenInformal = givenInformal
            self.given2 = given2
            self.surnamePrefix = surnamePrefix
            self.surname = surname
            self.surname2 = surname2
            self.credentials = credentials
            self.generation = generation
        }
    }

    public struct WiFi: Hashable, Codable, Sendable {
        public var ssid: Field?
        public var networkSecurityType: Field?
        public var passphrase: Field?
        public var hidden: Field?
        public init(ssid: Field? = nil, networkSecurityType: Field? = nil, passphrase: Field? = nil, hidden: Field? = nil) {
            self.ssid = ssid
            self.networkSecurityType = networkSecurityType
            self.passphrase = passphrase
            self.hidden = hidden
        }
    }

    /// Fields the credential manager has no kind for.
    public struct CustomFields: Hashable, Codable, Sendable {
        public var id: Data?
        public var label: String?
        public var fields: [Field]
        public init(id: Data? = nil, label: String? = nil, fields: [Field]) {
            self.id = id
            self.label = label
            self.fields = fields
        }
    }

    /// Another item this one points to.
    public struct ItemReference: Hashable, Codable, Sendable {
        public var reference: ASImportableLinkedItem
        public init(reference: ASImportableLinkedItem) { self.reference = reference }
    }
}

// MARK: - Exporting and importing

/// Hands an app's credentials to another credential manager the person picks.
public final class ASCredentialExportManager: NSObject, @unchecked Sendable {
    /// What the receiving credential manager takes.
    public struct ExportOptions: Hashable, Codable, Sendable {
        public var formatVersion: ASExportedCredentialData.FormatVersion
        init(formatVersion: ASExportedCredentialData.FormatVersion) { self.formatVersion = formatVersion }
    }

    let presentationAnchor: ASPresentationAnchor?

    public init(presentationAnchor: ASPresentationAnchor) { self.presentationAnchor = presentationAnchor }
    init(anchorless: Void) { presentationAnchor = nil }

    /// Asks the person which credential manager receives the export: none takes part in a page.
    public func requestExport(for extensionBundleIdentifier: String? = nil) async throws -> ExportOptions {
        // Stub only (SwiftUI Web): credential exchange goes through the system's credential managers, which a page and the desktop app lack.
        _WebStub.used("ASCredentialExportManager.requestExport(for:)", "it fails with ASAuthorizationError.credentialExport")
        throw ASAuthorizationError(.credentialExport)
    }

    /// Sends `credentialData` to the chosen credential manager: none was chosen in a page.
    public func exportCredentials(_ credentialData: ASExportedCredentialData) async throws {
        // Stub only (SwiftUI Web): credential exchange goes through the system's credential managers, which a page and the desktop app lack.
        _WebStub.used("ASCredentialExportManager.exportCredentials(_:)", "it fails with ASAuthorizationError.credentialExport")
        throw ASAuthorizationError(.credentialExport)
    }
}

/// Receives the credentials another credential manager exported to this app.
public final class ASCredentialImportManager: NSObject, @unchecked Sendable {
    public override init() { super.init() }

    /// The export that `token` names: a page receives none.
    public func importCredentials(token: UUID) async throws -> ASExportedCredentialData {
        // Stub only (SwiftUI Web): credential exchange goes through the system's credential managers, which a page and the desktop app lack.
        _WebStub.used("ASCredentialImportManager.importCredentials(token:)", "it fails with ASAuthorizationError.credentialImport")
        throw ASAuthorizationError(.credentialImport)
    }
}

// MARK: - Reporting credentials

/// Tells the person's credential manager what the app's server knows about their passkeys and
/// passwords, so it can tidy up: in a page, the browser's (WebAuthn's Signal API).
public final class ASCredentialDataManager: NSObject, @unchecked Sendable {
    public override init() { super.init() }

    /// The server no longer knows this passkey: the browser may hide or remove it.
    public func reportUnknownPublicKeyCredential(relyingPartyIdentifier: String, credentialID: Data) async {
        await _signal("signalUnknownCredential", ["rpId": relyingPartyIdentifier, "credentialId": _base64URL(credentialID)])
    }

    /// The passkeys the server still accepts for this user: the browser may hide the others.
    public func reportAllAcceptedPublicKeyCredentials(relyingPartyIdentifier: String, userHandle: Data, acceptedCredentialIDs: [Data]) async {
        await _signal("signalAllAcceptedCredentials", ["rpId": relyingPartyIdentifier, "userId": _base64URL(userHandle),
                                                       "allAcceptedCredentialIds": acceptedCredentialIDs.map(_base64URL)])
    }

    /// The user's new name, for the browser to show beside their passkeys.
    public func reportPublicKeyCredentialUpdate(relyingPartyIdentifier: String, userHandle: Data, newName: String) async {
        await _signal("signalCurrentUserDetails", ["rpId": relyingPartyIdentifier, "userId": _base64URL(userHandle),
                                                   "name": newName, "displayName": newName])
    }

    /// A password the server no longer uses. Browsers take no such report, so nothing is told.
    public func reportUnusedPasswordCredential(domain: String, userName: String) async {}

    /// Saves a password in the browser's password store, for `url`'s site. Throws `.notHandled`
    /// where the browser has no store (or did not save it).
    public func save(password: ASPasswordCredential, for url: URL, title: String? = nil, anchor: ASPresentationAnchor) async throws {
        try await _store(password, title: title)
    }
}

/// `ASCredentialDataManager` for SwiftUI views: `@Environment(\.credentialDataManager)`.
public struct CredentialDataManager: Sendable {
    private let manager = ASCredentialDataManager()

    public func reportUnknownPublicKeyCredential(relyingPartyIdentifier: String, credentialID: Data) async {
        await manager.reportUnknownPublicKeyCredential(relyingPartyIdentifier: relyingPartyIdentifier, credentialID: credentialID)
    }

    public func reportAllAcceptedPublicKeyCredentials(relyingPartyIdentifier: String, userHandle: Data, acceptedCredentialIDs: [Data]) async {
        await manager.reportAllAcceptedPublicKeyCredentials(relyingPartyIdentifier: relyingPartyIdentifier, userHandle: userHandle,
                                                            acceptedCredentialIDs: acceptedCredentialIDs)
    }

    public func reportPublicKeyCredentialUpdate(relyingPartyIdentifier: String, userHandle: Data, newName: String) async {
        await manager.reportPublicKeyCredentialUpdate(relyingPartyIdentifier: relyingPartyIdentifier, userHandle: userHandle, newName: newName)
    }

    public func reportUnusedPasswordCredential(domain: String, userName: String) async {
        await manager.reportUnusedPasswordCredential(domain: domain, userName: userName)
    }

    public func save(password: ASPasswordCredential, for url: URL, title: String? = nil) async throws {
        try await _store(password, title: title)
    }
}

/// One Signal API call: the browser's answer is not waited on beyond the call itself.
private func _signal(_ method: String, _ options: [String: Any]) async {
    guard let json = try? JSONSerialization.data(withJSONObject: options), let text = String(data: json, encoding: .utf8) else { return }
    _ = await _browserCredentials(method, text)
}

/// Saves a password with `navigator.credentials.store`.
private func _store(_ password: ASPasswordCredential, title: String?) async throws {
    var options: [String: Any] = ["id": password.user, "password": password.password]
    if let title { options["name"] = title }
    guard let json = try? JSONSerialization.data(withJSONObject: options), let text = String(data: json, encoding: .utf8) else {
        throw ASAuthorizationError(.notHandled)
    }
    if await _browserCredentials("store", text) != nil { throw ASAuthorizationError(.notHandled) }
}

/// Calls the host's `navigator.credentials` hook and returns the error's name, or nil when the
/// call succeeded.
@MainActor private func _browserCredentials(_ method: String, _ options: String) async -> String? {
    guard let call = _AuthenticationServicesHost.credentials else { return "NotSupportedError" }
    return await withCheckedContinuation { (continuation: CheckedContinuation<String?, Never>) in
        _ = call(method, options) { _, error in continuation.resume(returning: error) }
    }
}

private struct CredentialDataManagerKey: EnvironmentKey {
    static let defaultValue = CredentialDataManager()
}

private struct CredentialExportManagerKey: EnvironmentKey {
    static let defaultValue = ASCredentialExportManager(anchorless: ())
}

private struct CredentialImportManagerKey: EnvironmentKey {
    static let defaultValue = ASCredentialImportManager()
}

extension EnvironmentValues {
    /// Reports passkeys and passwords to the person's credential manager.
    public var credentialDataManager: CredentialDataManager { self[CredentialDataManagerKey.self] }
    /// Exports the app's credentials to another credential manager.
    public var credentialExportManager: ASCredentialExportManager { self[CredentialExportManagerKey.self] }
    /// Imports credentials another credential manager exported.
    public var credentialImportManager: ASCredentialImportManager { self[CredentialImportManagerKey.self] }
}

// MARK: - Extension and identity store errors

public let ASExtensionErrorDomain = "ASExtensionErrorDomain"

/// Why a credential provider extension ended a request without a credential.
public struct ASExtensionError: CustomNSError, Hashable, Sendable {
    public enum Code: Int, Hashable, Sendable {
        case failed = 0
        case userCanceled = 1
        case userInteractionRequired = 100
        case credentialIdentityNotFound = 101
        case matchedExcludedCredential = 102
    }

    public let code: Code
    public init(_ code: Code, userInfo: [String: Any] = [:]) { self.code = code }

    public static var errorDomain: String { ASExtensionErrorDomain }
    public var errorCode: Int { code.rawValue }
    public var errorUserInfo: [String: Any] { [:] }

    public static var failed: Code { .failed }
    public static var userCanceled: Code { .userCanceled }
    public static var userInteractionRequired: Code { .userInteractionRequired }
    public static var credentialIdentityNotFound: Code { .credentialIdentityNotFound }
    public static var matchedExcludedCredential: Code { .matchedExcludedCredential }
}

/// Lets `catch ASExtensionError.userCanceled` match the error.
public func ~= (code: ASExtensionError.Code, error: any Error) -> Bool {
    (error as? ASExtensionError)?.code == code
}

public let ASCredentialIdentityStoreErrorDomain = "ASCredentialIdentityStoreErrorDomain"

/// Why the credential identity store refused a change.
public struct ASCredentialIdentityStoreError: CustomNSError, Hashable, Sendable {
    public enum Code: Int, Hashable, Sendable {
        case internalError = 0
        case storeDisabled = 1
        case storeBusy = 2
    }

    public let code: Code
    public init(_ code: Code, userInfo: [String: Any] = [:]) { self.code = code }

    public static var errorDomain: String { ASCredentialIdentityStoreErrorDomain }
    public var errorCode: Int { code.rawValue }
    public var errorUserInfo: [String: Any] { [:] }

    public static var internalError: Code { .internalError }
    public static var storeDisabled: Code { .storeDisabled }
    public static var storeBusy: Code { .storeBusy }
}

/// Lets `catch ASCredentialIdentityStoreError.storeDisabled` match the error.
public func ~= (code: ASCredentialIdentityStoreError.Code, error: any Error) -> Bool {
    (error as? ASCredentialIdentityStoreError)?.code == code
}
