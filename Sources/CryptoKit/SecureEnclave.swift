// The Secure Enclave, which a browser doesn't have: `SecureEnclave.isAvailable` is false, as it
// is on a Mac without one or in the Simulator, and its keys can't be made, so an app takes the
// path it takes there (an ordinary `P256` key, kept in its own storage).

/// The device's Secure Enclave, which keeps keys that never leave it.
public enum SecureEnclave {
    /// Whether the device has a Secure Enclave: never in a browser.
    public static var isAvailable: Bool { false }

    /// P-256 keys kept in the Secure Enclave.
    public enum P256 {
        public enum Signing {
            /// A signing key in the Secure Enclave; making or restoring one throws.
            public struct PrivateKey: Sendable {
                public init(compactRepresentable: Bool = true) throws { throw _unavailable }
                public init<D: Sequence>(dataRepresentation: D) throws where D.Element == UInt8 { throw _unavailable }
                public var publicKey: CryptoKit.P256.Signing.PublicKey { fatalError("no Secure Enclave key exists") }
                public var dataRepresentation: Data { Data() }
                public func signature<D: Sequence>(for data: D) throws -> CryptoKit.P256.Signing.ECDSASignature where D.Element == UInt8 {
                    throw _unavailable
                }
                public func signature<D: Digest>(for digest: D) throws -> CryptoKit.P256.Signing.ECDSASignature { throw _unavailable }
            }
        }

        public enum KeyAgreement {
            /// A key-agreement key in the Secure Enclave; making or restoring one throws.
            public struct PrivateKey: Sendable {
                public init(compactRepresentable: Bool = true) throws { throw _unavailable }
                public init<D: Sequence>(dataRepresentation: D) throws where D.Element == UInt8 { throw _unavailable }
                public var publicKey: CryptoKit.P256.KeyAgreement.PublicKey { fatalError("no Secure Enclave key exists") }
                public var dataRepresentation: Data { Data() }
                public func sharedSecretFromKeyAgreement(with publicKeyShare: CryptoKit.P256.KeyAgreement.PublicKey) throws -> SharedSecret {
                    throw _unavailable
                }
            }
        }
    }
}

/// What making a Secure Enclave key throws without one (Security's errSecNotAvailable).
private let _unavailable = CryptoKitError.underlyingCoreCryptoError(error: -25291)
