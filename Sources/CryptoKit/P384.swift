// NIST P384 (secp384r1), as `P384.KeyAgreement` and `P384.Signing`: keys in their raw, X9.63,
// compressed, compact, DER and PEM forms, ECDH shared secrets (the x coordinate of the product,
// 48 bytes, as Apple's gives it) and ECDSA signatures over SHA-384 with a random nonce, in
// their 96-byte raw and DER forms. The arithmetic is `_PrimeCurve`'s, which isn't constant-time.

/// The NIST P384 elliptic curve.
public enum P384 {
    /// Elliptic-curve Diffie-Hellman key agreement over P384.
    public enum KeyAgreement {
        /// A public key, a point on the curve.
        public struct PublicKey: Sendable {
            let x: [UInt8]  // 48 big-endian bytes each
            let y: [UInt8]

            init(_trustedX x: [UInt8], y: [UInt8]) {
                self.x = x
                self.y = y
            }

            init(_x x: [UInt8], y: [UInt8]) throws {
                guard _PrimeCurve.p384.isOnCurve(x: x, y: y) else { throw CryptoKitError.invalidParameter }
                self.init(_trustedX: x, y: y)
            }

            /// A key from its 96 bytes: the point's x and then its y coordinate.
            public init<D: Sequence>(rawRepresentation data: D) throws where D.Element == UInt8 {
                let bytes = Array(data)
                guard bytes.count == 96 else { throw CryptoKitError.incorrectKeySize }
                try self.init(_x: Array(bytes[0..<48]), y: Array(bytes[48..<96]))
            }

            /// A key from its 97-byte uncompressed ANSI X9.63 form: 0x04, x, then y.
            public init<D: Sequence>(x963Representation data: D) throws where D.Element == UInt8 {
                let bytes = Array(data)
                guard bytes.count == 97 else { throw CryptoKitError.incorrectKeySize }
                guard bytes[0] == 4 else { throw CryptoKitError.invalidParameter }
                try self.init(_x: Array(bytes[1..<49]), y: Array(bytes[49..<97]))
            }

            /// A key from its 49-byte compressed form: 0x02 or 0x03 for y's parity, then x.
            public init<D: Sequence>(compressedRepresentation data: D) throws where D.Element == UInt8 {
                let bytes = Array(data)
                guard bytes.count == 49 else { throw CryptoKitError.incorrectKeySize }
                guard bytes[0] == 2 || bytes[0] == 3,
                      let y = _PrimeCurve.p384.y(forX: Array(bytes[1..<49]), odd: bytes[0] == 3)
                else { throw CryptoKitError.invalidParameter }
                self.init(_trustedX: Array(bytes[1..<49]), y: y)
            }

            /// A key from its 48-byte compact form (its x coordinate; y is the smaller of y and p - y).
            public init<D: Sequence>(compactRepresentation data: D) throws where D.Element == UInt8 {
                let x = Array(data)
                guard x.count == 48 else { throw CryptoKitError.incorrectKeySize }
                guard let y = _PrimeCurve.p384.y(forX: x, odd: false) else { throw CryptoKitError.invalidParameter }
                self.init(_trustedX: x, y: _PrimeCurve.p384.compactY(y))
            }

            /// A key from its DER SubjectPublicKeyInfo.
            public init<D: Sequence>(derRepresentation data: D) throws where D.Element == UInt8 {
                let point = try _DER.publicKeyPoint(Array(data), curve: _PrimeCurve.p384.oid)
                if point.count == 49 { try self.init(compressedRepresentation: point) } else { try self.init(x963Representation: point) }
            }

            /// A key from its PEM document (`-----BEGIN PUBLIC KEY-----`).
            public init(pemRepresentation: String) throws {
                let document = try _DER.der(fromPEM: pemRepresentation)
                guard document.label == "PUBLIC KEY" else { throw CryptoKitASN1Error.invalidPEMDocument }
                try self.init(derRepresentation: document.der)
            }

            /// The key's 96 bytes: x and then y.
            public var rawRepresentation: Data { Data(x + y) }
            /// The key's 97-byte uncompressed ANSI X9.63 form.
            public var x963Representation: Data { Data([4] + x + y) }
            /// The key's 49-byte compressed form.
            public var compressedRepresentation: Data { Data([2 | (y[47] & 1)] + x) }
            /// The key's x coordinate, when y is the smaller of y and p - y; nil otherwise.
            public var compactRepresentation: Data? { _PrimeCurve.p384.compactY(y) == y ? Data(x) : nil }
            /// The key's DER SubjectPublicKeyInfo.
            public var derRepresentation: Data { Data(_DER.subjectPublicKeyInfo(curve: _PrimeCurve.p384.oid, x963: [4] + x + y)) }
            /// The key's PEM document.
            public var pemRepresentation: String { _DER.pem("PUBLIC KEY", Array(derRepresentation)) }
        }

        /// A private key, a scalar between 1 and the curve's order.
        public struct PrivateKey: Sendable {
            let scalar: [UInt8]  // 48 big-endian bytes

            /// A new random key.
            public init() {
                scalar = _PrimeCurve.p384.randomScalar()
            }

            /// A new random key; when compact-representable, one whose public key has a compact form.
            public init(compactRepresentable: Bool = true) {
                let curve = _PrimeCurve.p384
                var bytes = curve.randomScalar()
                while compactRepresentable, case let y = curve.publicPoint(bytes).1, curve.compactY(y) != y {
                    bytes = curve.randomScalar()
                }
                scalar = bytes
            }

            /// A key from its 48 bytes.
            public init<D: Sequence>(rawRepresentation data: D) throws where D.Element == UInt8 {
                let bytes = Array(data)
                guard bytes.count == 48 else { throw CryptoKitError.incorrectKeySize }
                guard _PrimeCurve.p384.isValidScalar(bytes) else { throw CryptoKitError.invalidParameter }
                scalar = bytes
            }

            /// A key from its 145-byte ANSI X9.63 form: the public key's 97 bytes, then the scalar.
            public init<D: Sequence>(x963Representation data: D) throws where D.Element == UInt8 {
                let bytes = Array(data)
                guard bytes.count == 145 else { throw CryptoKitError.incorrectKeySize }
                try self.init(rawRepresentation: bytes[97..<145])
                guard Array(publicKey.x963Representation) == Array(bytes[0..<97]) else { throw CryptoKitError.invalidParameter }
            }

            /// A key from its DER form: PKCS #8, or SEC 1's ECPrivateKey.
            public init<D: Sequence>(derRepresentation data: D) throws where D.Element == UInt8 {
                let parsed = try _DER.privateKey(Array(data), curve: _PrimeCurve.p384.oid, scalarWidth: 48)
                try self.init(rawRepresentation: parsed.scalar)
                if let point = parsed.point, point != Array(publicKey.x963Representation) { throw CryptoKitError.invalidParameter }
            }

            /// A key from its PEM document (`PRIVATE KEY` or `EC PRIVATE KEY`).
            public init(pemRepresentation: String) throws {
                let document = try _DER.der(fromPEM: pemRepresentation)
                guard document.label == "PRIVATE KEY" || document.label == "EC PRIVATE KEY" else {
                    throw CryptoKitASN1Error.invalidPEMDocument
                }
                try self.init(derRepresentation: document.der)
            }

            /// The key's 48 bytes.
            public var rawRepresentation: Data { Data(scalar) }
            /// The key's 145-byte ANSI X9.63 form.
            public var x963Representation: Data { Data(Array(publicKey.x963Representation) + scalar) }
            /// The key's PKCS #8 DER form.
            public var derRepresentation: Data {
                Data(_DER.pkcs8(curve: _PrimeCurve.p384.oid, scalar: scalar, x963: Array(publicKey.x963Representation)))
            }
            /// The key's PKCS #8 PEM document.
            public var pemRepresentation: String { _DER.pem("PRIVATE KEY", Array(derRepresentation)) }

            /// The public key that goes with this key.
            public var publicKey: PublicKey {
                let (x, y) = _PrimeCurve.p384.publicPoint(scalar)
                return PublicKey(_trustedX: x, y: y)
            }

            /// The secret this key and the other party's public key share: the x coordinate of
            /// their product.
            public func sharedSecretFromKeyAgreement(with publicKeyShare: PublicKey) throws -> SharedSecret {
                let curve = _PrimeCurve.p384
                guard let product = curve.affine(curve.scalarMultiply(scalar, curve.point(x: publicKeyShare.x, y: publicKeyShare.y))) else {
                    throw CryptoKitError.invalidParameter
                }
                return SharedSecret(bytes: product.0)
            }
        }
    }

    /// ECDSA signatures over P384 with SHA-384.
    public enum Signing {
        /// A key that checks signatures.
        public struct PublicKey: Sendable {
            let _key: KeyAgreement.PublicKey

            init(_ key: KeyAgreement.PublicKey) { _key = key }

            public init<D: Sequence>(rawRepresentation data: D) throws where D.Element == UInt8 {
                _key = try KeyAgreement.PublicKey(rawRepresentation: data)
            }
            public init<D: Sequence>(compactRepresentation data: D) throws where D.Element == UInt8 {
                _key = try KeyAgreement.PublicKey(compactRepresentation: data)
            }
            public init<D: Sequence>(x963Representation data: D) throws where D.Element == UInt8 {
                _key = try KeyAgreement.PublicKey(x963Representation: data)
            }
            public init<D: Sequence>(compressedRepresentation data: D) throws where D.Element == UInt8 {
                _key = try KeyAgreement.PublicKey(compressedRepresentation: data)
            }
            public init<D: Sequence>(derRepresentation data: D) throws where D.Element == UInt8 {
                _key = try KeyAgreement.PublicKey(derRepresentation: data)
            }
            public init(pemRepresentation: String) throws {
                _key = try KeyAgreement.PublicKey(pemRepresentation: pemRepresentation)
            }

            public var rawRepresentation: Data { _key.rawRepresentation }
            public var x963Representation: Data { _key.x963Representation }
            public var compressedRepresentation: Data { _key.compressedRepresentation }
            public var compactRepresentation: Data? { _key.compactRepresentation }
            public var derRepresentation: Data { _key.derRepresentation }
            public var pemRepresentation: String { _key.pemRepresentation }

            /// Whether the signature is this key's over the data's SHA-384 digest.
            public func isValidSignature<D: Sequence>(_ signature: ECDSASignature, for data: D) -> Bool where D.Element == UInt8 {
                _isValid(signature, digest: Array(SHA384.hash(data: data)))
            }

            /// Whether the signature is this key's over the digest.
            public func isValidSignature<D: Digest>(_ signature: ECDSASignature, for digest: D) -> Bool {
                _isValid(signature, digest: Array(digest))
            }

            func _isValid(_ signature: ECDSASignature, digest: [UInt8]) -> Bool {
                _PrimeCurve.p384.verify(r: Array(signature.raw[0..<48]), s: Array(signature.raw[48..<96]),
                                             digest: digest, x: _key.x, y: _key.y)
            }
        }

        /// A key that signs.
        public struct PrivateKey: Sendable {
            let _key: KeyAgreement.PrivateKey

            /// A new random key; when compact-representable, one whose public key has a compact form.
            public init(compactRepresentable: Bool = true) {
                _key = KeyAgreement.PrivateKey(compactRepresentable: compactRepresentable)
            }
            public init<D: Sequence>(rawRepresentation data: D) throws where D.Element == UInt8 {
                _key = try KeyAgreement.PrivateKey(rawRepresentation: data)
            }
            public init<D: Sequence>(x963Representation data: D) throws where D.Element == UInt8 {
                _key = try KeyAgreement.PrivateKey(x963Representation: data)
            }
            public init<D: Sequence>(derRepresentation data: D) throws where D.Element == UInt8 {
                _key = try KeyAgreement.PrivateKey(derRepresentation: data)
            }
            public init(pemRepresentation: String) throws {
                _key = try KeyAgreement.PrivateKey(pemRepresentation: pemRepresentation)
            }

            public var publicKey: PublicKey { PublicKey(_key.publicKey) }
            public var rawRepresentation: Data { _key.rawRepresentation }
            public var x963Representation: Data { _key.x963Representation }
            public var derRepresentation: Data { _key.derRepresentation }
            public var pemRepresentation: String { _key.pemRepresentation }

            /// The key's signature over the data's SHA-384 digest.
            public func signature<D: Sequence>(for data: D) throws -> ECDSASignature where D.Element == UInt8 {
                ECDSASignature(raw: _PrimeCurve.p384.sign(digest: Array(SHA384.hash(data: data)), scalar: _key.scalar))
            }

            /// The key's signature over the digest.
            public func signature<D: Digest>(for digest: D) throws -> ECDSASignature {
                ECDSASignature(raw: _PrimeCurve.p384.sign(digest: Array(digest), scalar: _key.scalar))
            }
        }

        /// An ECDSA signature: the integers r and s.
        public struct ECDSASignature: ContiguousBytes, Sendable {
            let raw: [UInt8]  // r then s, 48 big-endian bytes each

            init(raw: [UInt8]) { self.raw = raw }

            /// A signature from its 96 bytes: r and then s.
            public init<D: Sequence>(rawRepresentation data: D) throws where D.Element == UInt8 {
                let bytes = Array(data)
                guard bytes.count == 96 else { throw CryptoKitError.incorrectParameterSize }
                raw = bytes
            }

            /// A signature from its DER form, a sequence of the two integers.
            public init<D: Sequence>(derRepresentation data: D) throws where D.Element == UInt8 {
                let parts = try _DER.elements(try _DER.single(Array(data)[...], tag: _DER.sequence))
                guard parts.count == 2 else { throw CryptoKitASN1Error.invalidASN1Object }
                raw = try _DER.unsignedInteger(parts[0], width: 48) + _DER.unsignedInteger(parts[1], width: 48)
            }

            /// The signature's 96 bytes.
            public var rawRepresentation: Data { Data(raw) }

            /// The signature's DER form.
            public var derRepresentation: Data {
                Data(_DER.element(_DER.sequence, _DER.unsignedInteger(Array(raw[0..<48])) + _DER.unsignedInteger(Array(raw[48..<96]))))
            }

            public func withUnsafeBytes<R>(_ body: (UnsafeRawBufferPointer) throws -> R) rethrows -> R {
                try raw.withUnsafeBytes(body)
            }
        }
    }
}
