// Security's certificate trust types and functions on wasm (Alamofire's server trust
// evaluators), here so that `import Foundation` sees them as it does on Apple platforms. The
// browser checks a server's certificates before a fetch completes and never hands a page a
// challenge, so no trust arrives from a server. An app can still build one from certificates it
// holds: the certificates and policies are kept and read back, but a page can't verify a chain
// itself, so an evaluation answers "not trusted" with an unimplemented status, and no public
// key is read out of a certificate. A Secure Transport context is a stub only in a page, which
// has no socket to run TLS over: it keeps its peer name and warns once when made.
#if os(WASI)

/// A certificate, kept as the DER bytes it was made from.
public final class SecCertificate: Hashable, @unchecked Sendable {
    let data: Data
    init(data: Data) { self.data = data }
    public static func == (lhs: SecCertificate, rhs: SecCertificate) -> Bool { lhs.data == rhs.data }
    public func hash(into hasher: inout Hasher) { hasher.combine(data) }
}

/// A key: the bytes and attributes an app made it from (`SecKeyCreateWithData`). None is read
/// out of a certificate here, and none is generated.
public final class SecKey: Hashable, @unchecked Sendable {
    let data: Data
    /// The attributes by key (read from the app's dictionary with `_cfEntries`).
    let attributes: [String: Any]
    init(data: Data, attributes: [String: Any]) {
        self.data = data
        self.attributes = attributes
    }
    public static func == (lhs: SecKey, rhs: SecKey) -> Bool { lhs === rhs }
    public func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
}

/// A trust policy: SSL for a host, basic X.509, or revocation checking.
public final class SecPolicy: Hashable, @unchecked Sendable {
    let kind: String
    let hostname: String?
    init(kind: String, hostname: String? = nil) {
        self.kind = kind
        self.hostname = hostname
    }
    public static func == (lhs: SecPolicy, rhs: SecPolicy) -> Bool { lhs === rhs }
    public func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
}

/// Trust in a certificate chain (the trust Foundation's protection space names).
public final class SecTrust: Hashable, @unchecked Sendable {
    var certificates: [SecCertificate]
    var policies: [SecPolicy]
    var anchors: [SecCertificate] = []
    var anchorsOnly = false
    init(certificates: [SecCertificate], policies: [SecPolicy]) {
        self.certificates = certificates
        self.policies = policies
    }
    public static func == (lhs: SecTrust, rhs: SecTrust) -> Bool { lhs === rhs }
    public func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
}

/// The outcome of a trust evaluation.
public enum SecTrustResultType: UInt32, Sendable {
    case invalid = 0, proceed = 1, confirm = 2, deny = 3, unspecified = 4
    case recoverableTrustFailure = 5, fatalTrustFailure = 6, otherError = 7
}

public let kSecRevocationOCSPMethod: CFOptionFlags = 1 << 0
public let kSecRevocationCRLMethod: CFOptionFlags = 1 << 1
public let kSecRevocationPreferCRL: CFOptionFlags = 1 << 2
public let kSecRevocationRequirePositiveResponse: CFOptionFlags = 1 << 3
public let kSecRevocationNetworkAccessDisabled: CFOptionFlags = 1 << 4
public let kSecRevocationUseAnyAvailableMethod: CFOptionFlags = kSecRevocationOCSPMethod | kSecRevocationCRLMethod

// MARK: - Result codes (Security's, here so that UIKit and Foundation both reach them)

public let errSecSuccess: OSStatus = 0
public let errSecUnimplemented: OSStatus = -4
public let errSecParam: OSStatus = -50
public let errSecAllocate: OSStatus = -108
public let errSecNotAvailable: OSStatus = -25291
public let errSecDuplicateItem: OSStatus = -25299
public let errSecItemNotFound: OSStatus = -25300
public let errSecInteractionNotAllowed: OSStatus = -25308
public let errSecDecode: OSStatus = -26275
public let errSecAuthFailed: OSStatus = -25293
public let errSecMissingEntitlement: OSStatus = -34018
public let errSecInvalidValue: OSStatus = -67694

private let unimplemented: OSStatus = errSecUnimplemented

/// A certificate from DER data; nil for empty data.
public func SecCertificateCreateWithData(_ allocator: CFAllocator?, _ data: CFData) -> SecCertificate? {
    data.isEmpty ? nil : SecCertificate(data: data)
}

public func SecCertificateCopyData(_ certificate: SecCertificate) -> CFData { certificate.data }

public func SecPolicyCreateSSL(_ server: Bool, _ hostname: CFString?) -> SecPolicy { SecPolicy(kind: "ssl", hostname: hostname.map { $0 as String }) }
#if !canImport(ObjectiveC)
/// The same, for a host name given as an `NSString` (Starscream's `domain as NSString?`); with the
/// runtime a `CFString` is an `NSString`, so the one above takes it.
@_disfavoredOverload
public func SecPolicyCreateSSL(_ server: Bool, _ hostname: NSString?) -> SecPolicy { SecPolicyCreateSSL(server, hostname?.string) }
#endif
public func SecPolicyCreateBasicX509() -> SecPolicy { SecPolicy(kind: "x509") }
public func SecPolicyCreateRevocation(_ revocationFlags: CFOptionFlags) -> SecPolicy? { SecPolicy(kind: "revocation") }

/// Certificates and policies as an app passes them: one, or an array of them.
private func list<Element>(_ value: Any?) -> [Element]? {
    if let one = value as? Element { return [one] }
    if let many = value as? [Any] { return many.compactMap { $0 as? Element } }
    return value == nil ? [] : nil
}

public func SecTrustCreateWithCertificates(_ certificates: Any, _ policies: Any?, _ trust: UnsafeMutablePointer<SecTrust?>) -> OSStatus {
    guard let certificates: [SecCertificate] = list(certificates), !certificates.isEmpty,
          let policies: [SecPolicy] = list(policies) else { return -50 }
    trust.pointee = SecTrust(certificates: certificates, policies: policies)
    return 0
}

public func SecTrustSetPolicies(_ trust: SecTrust, _ policies: Any) -> OSStatus {
    guard let policies: [SecPolicy] = list(policies) else { return -50 }
    trust.policies = policies
    return 0
}

public func SecTrustCopyPolicies(_ trust: SecTrust, _ policies: UnsafeMutablePointer<CFArray?>) -> OSStatus {
    policies.pointee = trust.policies
    return 0
}

public func SecTrustSetAnchorCertificates(_ trust: SecTrust, _ anchorCertificates: CFArray) -> OSStatus {
    trust.anchors = anchorCertificates.compactMap { $0 as? SecCertificate }
    trust.anchorsOnly = true
    return 0
}

public func SecTrustSetAnchorCertificatesOnly(_ trust: SecTrust, _ anchorCertificatesOnly: Bool) -> OSStatus {
    trust.anchorsOnly = anchorCertificatesOnly
    return 0
}

public func SecTrustGetCertificateCount(_ trust: SecTrust) -> CFIndex { trust.certificates.count }

public func SecTrustGetCertificateAtIndex(_ trust: SecTrust, _ ix: CFIndex) -> SecCertificate? {
    trust.certificates.indices.contains(ix) ? trust.certificates[ix] : nil
}

public func SecTrustCopyCertificateChain(_ trust: SecTrust) -> CFArray? { trust.certificates }

/// No key is read out of a certificate here.
public func SecTrustCopyKey(_ trust: SecTrust) -> SecKey? { nil }
public func SecTrustCopyPublicKey(_ trust: SecTrust) -> SecKey? { nil }

/// Not trusted: a page can't verify a chain (the browser verifies a server's).
public func SecTrustEvaluateWithError(_ trust: SecTrust, _ error: UnsafeMutablePointer<CFError?>?) -> Bool {
    error?.pointee = NSError(domain: NSOSStatusErrorDomain, code: Int(unimplemented),
                             userInfo: [NSLocalizedDescriptionKey: "The browser verifies certificate chains; a page can’t evaluate one."])
    return false
}

public func SecTrustEvaluate(_ trust: SecTrust, _ result: UnsafeMutablePointer<SecTrustResultType>) -> OSStatus {
    result.pointee = .otherError
    return unimplemented
}

public func SecTrustGetTrustResult(_ trust: SecTrust, _ result: UnsafeMutablePointer<SecTrustResultType>) -> OSStatus {
    result.pointee = .invalid
    return 0
}

// MARK: - Keys (ASN1Swift's PKCS #7 digests, TPInAppReceipt's receipt signature check)
//
// An app can make a key from its external representation and read it back. A page has no
// cryptography service to sign, verify, encrypt or decrypt with one, so those answer failure with
// an unimplemented error, as trust evaluation does: a receipt or signature never checks out.

/// An algorithm a key signs, verifies, encrypts or exchanges with, by Apple's identifier.
public struct SecKeyAlgorithm: RawRepresentable, Hashable, Sendable {
    public let rawValue: CFString
    public init(rawValue: CFString) { self.rawValue = rawValue }
    public init(_ rawValue: CFString) { self.rawValue = rawValue }

    public static let rsaSignatureRaw = SecKeyAlgorithm("algid:sign:RSA:raw")
    public static let rsaSignatureDigestPKCS1v15Raw = SecKeyAlgorithm("algid:sign:RSA:digest-PKCS1v15")
    public static let rsaSignatureDigestPKCS1v15SHA1 = SecKeyAlgorithm("algid:sign:RSA:digest-PKCS1v15:SHA1")
    public static let rsaSignatureDigestPKCS1v15SHA224 = SecKeyAlgorithm("algid:sign:RSA:digest-PKCS1v15:SHA224")
    public static let rsaSignatureDigestPKCS1v15SHA256 = SecKeyAlgorithm("algid:sign:RSA:digest-PKCS1v15:SHA256")
    public static let rsaSignatureDigestPKCS1v15SHA384 = SecKeyAlgorithm("algid:sign:RSA:digest-PKCS1v15:SHA384")
    public static let rsaSignatureDigestPKCS1v15SHA512 = SecKeyAlgorithm("algid:sign:RSA:digest-PKCS1v15:SHA512")
    public static let rsaSignatureMessagePKCS1v15SHA1 = SecKeyAlgorithm("algid:sign:RSA:message-PKCS1v15:SHA1")
    public static let rsaSignatureMessagePKCS1v15SHA224 = SecKeyAlgorithm("algid:sign:RSA:message-PKCS1v15:SHA224")
    public static let rsaSignatureMessagePKCS1v15SHA256 = SecKeyAlgorithm("algid:sign:RSA:message-PKCS1v15:SHA256")
    public static let rsaSignatureMessagePKCS1v15SHA384 = SecKeyAlgorithm("algid:sign:RSA:message-PKCS1v15:SHA384")
    public static let rsaSignatureMessagePKCS1v15SHA512 = SecKeyAlgorithm("algid:sign:RSA:message-PKCS1v15:SHA512")
    public static let rsaSignatureDigestPSSSHA1 = SecKeyAlgorithm("algid:sign:RSA:digest-PSS:SHA1:SHA1:20")
    public static let rsaSignatureDigestPSSSHA256 = SecKeyAlgorithm("algid:sign:RSA:digest-PSS:SHA256:SHA256:32")
    public static let rsaSignatureDigestPSSSHA384 = SecKeyAlgorithm("algid:sign:RSA:digest-PSS:SHA384:SHA384:48")
    public static let rsaSignatureDigestPSSSHA512 = SecKeyAlgorithm("algid:sign:RSA:digest-PSS:SHA512:SHA512:64")
    public static let rsaSignatureMessagePSSSHA1 = SecKeyAlgorithm("algid:sign:RSA:message-PSS:SHA1:SHA1:20")
    public static let rsaSignatureMessagePSSSHA256 = SecKeyAlgorithm("algid:sign:RSA:message-PSS:SHA256:SHA256:32")
    public static let rsaSignatureMessagePSSSHA384 = SecKeyAlgorithm("algid:sign:RSA:message-PSS:SHA384:SHA384:48")
    public static let rsaSignatureMessagePSSSHA512 = SecKeyAlgorithm("algid:sign:RSA:message-PSS:SHA512:SHA512:64")
    public static let ecdsaSignatureRFC4754 = SecKeyAlgorithm("algid:sign:ECDSA:RFC4754")
    public static let ecdsaSignatureDigestX962 = SecKeyAlgorithm("algid:sign:ECDSA:digest-X962")
    public static let ecdsaSignatureDigestX962SHA1 = SecKeyAlgorithm("algid:sign:ECDSA:digest-X962:SHA1")
    public static let ecdsaSignatureDigestX962SHA256 = SecKeyAlgorithm("algid:sign:ECDSA:digest-X962:SHA256")
    public static let ecdsaSignatureDigestX962SHA384 = SecKeyAlgorithm("algid:sign:ECDSA:digest-X962:SHA384")
    public static let ecdsaSignatureDigestX962SHA512 = SecKeyAlgorithm("algid:sign:ECDSA:digest-X962:SHA512")
    public static let ecdsaSignatureMessageX962SHA1 = SecKeyAlgorithm("algid:sign:ECDSA:message-X962:SHA1")
    public static let ecdsaSignatureMessageX962SHA256 = SecKeyAlgorithm("algid:sign:ECDSA:message-X962:SHA256")
    public static let ecdsaSignatureMessageX962SHA384 = SecKeyAlgorithm("algid:sign:ECDSA:message-X962:SHA384")
    public static let ecdsaSignatureMessageX962SHA512 = SecKeyAlgorithm("algid:sign:ECDSA:message-X962:SHA512")
    public static let rsaEncryptionRaw = SecKeyAlgorithm("algid:encrypt:RSA:raw")
    public static let rsaEncryptionPKCS1 = SecKeyAlgorithm("algid:encrypt:RSA:PKCS1")
    public static let rsaEncryptionOAEPSHA1 = SecKeyAlgorithm("algid:encrypt:RSA:OAEP:SHA1")
    public static let rsaEncryptionOAEPSHA256 = SecKeyAlgorithm("algid:encrypt:RSA:OAEP:SHA256")
    public static let rsaEncryptionOAEPSHA384 = SecKeyAlgorithm("algid:encrypt:RSA:OAEP:SHA384")
    public static let rsaEncryptionOAEPSHA512 = SecKeyAlgorithm("algid:encrypt:RSA:OAEP:SHA512")
    public static let eciesEncryptionStandardX963SHA256AESGCM = SecKeyAlgorithm("algid:encrypt:ECIES:ECDH:KDFX963:SHA256:AESGCM")
    public static let eciesEncryptionCofactorX963SHA256AESGCM = SecKeyAlgorithm("algid:encrypt:ECIES:ECDHC:KDFX963:SHA256:AESGCM")
    public static let ecdhKeyExchangeStandard = SecKeyAlgorithm("algid:keyexchange:ECDH")
    public static let ecdhKeyExchangeCofactor = SecKeyAlgorithm("algid:keyexchange:ECDHC")
}

/// What a key is for in `SecKeyIsAlgorithmSupported`.
public enum SecKeyOperationType: Int32, Sendable {
    case sign = 0, verify = 1, encrypt = 2, decrypt = 3, keyExchange = 4
}

// The key attributes an app passes `SecKeyCreateWithData` and the keychain, by their C names.
public let kSecAttrKeyClass: CFString = "kcls"
public let kSecAttrKeyClassPublic: CFString = "0"
public let kSecAttrKeyClassPrivate: CFString = "1"
public let kSecAttrKeyClassSymmetric: CFString = "2"
public let kSecAttrKeyType: CFString = "type"
public let kSecAttrKeyTypeRSA: CFString = "42"
public let kSecAttrKeyTypeEC: CFString = "73"
public let kSecAttrKeyTypeECSECPrimeRandom: CFString = "73"
public let kSecAttrKeySizeInBits: CFString = "bsiz"
public let kSecAttrEffectiveKeySize: CFString = "esiz"
public let kSecAttrApplicationTag: CFString = "atag"
public let kSecAttrApplicationLabel: CFString = "klbl"
public let kSecAttrIsPermanent: CFString = "perm"
public let kSecAttrCanSign: CFString = "sign"
public let kSecAttrCanVerify: CFString = "vrfy"
public let kSecAttrCanEncrypt: CFString = "encr"
public let kSecAttrCanDecrypt: CFString = "decr"
public let kSecAttrTokenID: CFString = "tkid"
public let kSecAttrTokenIDSecureEnclave: CFString = "com.apple.setoken"
public let kSecPrivateKeyAttrs: CFString = "private"
public let kSecPublicKeyAttrs: CFString = "public"

private func keyError(_ message: String) -> CFError {
    NSError(domain: NSOSStatusErrorDomain, code: Int(errSecUnimplemented), userInfo: [NSLocalizedDescriptionKey: message])
}

private func fail(_ error: UnsafeMutablePointer<Unmanaged<CFError>?>?, _ message: String) {
    error?.pointee = Unmanaged.passRetained(keyError(message))
}

/// A key from its external representation (PKCS #1 for RSA, X9.63 for elliptic curves); nil for
/// empty data or attributes without a key type and class.
public func SecKeyCreateWithData(_ keyData: CFData, _ attributes: CFDictionary,
                                 _ error: UnsafeMutablePointer<Unmanaged<CFError>?>?) -> SecKey? {
    let entries = _cfEntries(attributes)
    guard !keyData.isEmpty, entries[kSecAttrKeyType as String] != nil, entries[kSecAttrKeyClass as String] != nil else {
        error?.pointee = Unmanaged.passRetained(NSError(domain: NSOSStatusErrorDomain, code: Int(errSecParam), userInfo: nil))
        return nil
    }
    return SecKey(data: keyData, attributes: entries)
}

/// No key is generated here.
public func SecKeyCreateRandomKey(_ parameters: CFDictionary, _ error: UnsafeMutablePointer<Unmanaged<CFError>?>?) -> SecKey? {
    fail(error, "A page can’t generate keys.")
    return nil
}

public func SecKeyCopyExternalRepresentation(_ key: SecKey, _ error: UnsafeMutablePointer<Unmanaged<CFError>?>?) -> CFData? { key.data }
public func SecKeyCopyAttributes(_ key: SecKey) -> CFDictionary? { _cfDictionary(key.attributes) }
/// No public key is derived from a private one here.
public func SecKeyCopyPublicKey(_ key: SecKey) -> SecKey? {
    key.attributes[kSecAttrKeyClass as String] as? String == (kSecAttrKeyClassPublic as String) ? key : nil
}
public func SecKeyGetBlockSize(_ key: SecKey) -> Int {
    (key.attributes[kSecAttrKeySizeInBits as String] as? Int).map { $0 / 8 } ?? key.data.count
}
/// No algorithm is carried out here.
public func SecKeyIsAlgorithmSupported(_ key: SecKey, _ operation: SecKeyOperationType, _ algorithm: SecKeyAlgorithm) -> Bool { false }

/// Not verified: a page has no service to check a signature with, so none checks out.
public func SecKeyVerifySignature(_ key: SecKey, _ algorithm: SecKeyAlgorithm, _ signedData: CFData, _ signature: CFData,
                                  _ error: UnsafeMutablePointer<Unmanaged<CFError>?>?) -> Bool {
    fail(error, "A page can’t verify signatures.")
    return false
}

public func SecKeyCreateSignature(_ key: SecKey, _ algorithm: SecKeyAlgorithm, _ dataToSign: CFData,
                                  _ error: UnsafeMutablePointer<Unmanaged<CFError>?>?) -> CFData? {
    fail(error, "A page can’t sign.")
    return nil
}

public func SecKeyCreateEncryptedData(_ key: SecKey, _ algorithm: SecKeyAlgorithm, _ plaintext: CFData,
                                      _ error: UnsafeMutablePointer<Unmanaged<CFError>?>?) -> CFData? {
    fail(error, "A page can’t encrypt with a key.")
    return nil
}

public func SecKeyCreateDecryptedData(_ key: SecKey, _ algorithm: SecKeyAlgorithm, _ ciphertext: CFData,
                                      _ error: UnsafeMutablePointer<Unmanaged<CFError>?>?) -> CFData? {
    fail(error, "A page can’t decrypt with a key.")
    return nil
}

// MARK: - Secure Transport

public enum SSLProtocolSide: Int32, Sendable { case serverSide, clientSide }
public enum SSLConnectionType: Int32, Sendable { case streamType, datagramType }

/// A Secure Transport session, which a TLS socket stream hands out as its
/// `kCFStreamPropertySSLContext`. A page's connections are the browser's, so one here only
/// keeps the peer name it is given.
public final class SSLContext: @unchecked Sendable {
    let side: SSLProtocolSide
    var peerDomainName: [CChar] = []
    init(side: SSLProtocolSide) { self.side = side }
}

public func SSLCreateContext(_ alloc: CFAllocator?, _ protocolSide: SSLProtocolSide, _ connectionType: SSLConnectionType) -> SSLContext? {
    // Stub only (SwiftUI Web): a page has no TCP socket for a Secure Transport session to run TLS over.
    _WebStub.pageOnly("SSLCreateContext(_:_:_:)", "the context only keeps its peer name and no TLS session runs over it")
    return SSLContext(side: protocolSide)
}

/// Sets the name the peer's certificate is checked against.
@discardableResult
public func SSLSetPeerDomainName(_ context: SSLContext, _ peerName: UnsafePointer<CChar>?, _ peerNameLen: Int) -> OSStatus {
    context.peerDomainName = peerName.map { Array(UnsafeBufferPointer(start: $0, count: max(0, peerNameLen))) } ?? []
    return 0
}

/// How many bytes the peer name takes.
@discardableResult
public func SSLGetPeerDomainNameLength(_ context: SSLContext, _ peerNameLen: UnsafeMutablePointer<Int>) -> OSStatus {
    peerNameLen.pointee = context.peerDomainName.count
    return 0
}

/// Copies the peer name into `peerName`, at most `peerNameLen` bytes, and sets how many it copied.
@discardableResult
public func SSLGetPeerDomainName(_ context: SSLContext, _ peerName: UnsafeMutablePointer<CChar>,
                                 _ peerNameLen: UnsafeMutablePointer<Int>) -> OSStatus {
    let count = min(peerNameLen.pointee, context.peerDomainName.count)
    for index in 0..<max(0, count) { peerName[index] = context.peerDomainName[index] }
    peerNameLen.pointee = max(0, count)
    return 0
}
#endif
