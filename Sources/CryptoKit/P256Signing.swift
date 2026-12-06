// P-256 ECDSA signatures, as `P256.Signing` (an App Store Connect or APNs token's ES256, a
// WebAuthn assertion, a signed request), and the DER, PEM and compact forms of P-256 keys,
// which both `Signing` and `KeyAgreement` take. Signatures use a random nonce, as Apple's do,
// so the same key and message sign differently each time; each one checks against the key.
// Like the key agreement, the arithmetic isn't constant-time.

extension P256.KeyAgreement.PublicKey {
    /// A key from its 32-byte compact form (its x coordinate; y is the smaller of y and p - y).
    public init<D: Sequence>(compactRepresentation data: D) throws where D.Element == UInt8 {
        let x = Array(data)
        guard x.count == 32 else { throw CryptoKitError.incorrectKeySize }
        guard let y = _P256.y(forX: x, odd: false) else { throw CryptoKitError.invalidParameter }
        self.init(_trustedX: x, y: _P256.compactY(y))
    }

    /// A key from its DER SubjectPublicKeyInfo.
    public init<D: Sequence>(derRepresentation data: D) throws where D.Element == UInt8 {
        let point = try _DER.publicKeyPoint(Array(data), curve: _DER.prime256v1)
        if point.count == 33 { try self.init(compressedRepresentation: point) } else { try self.init(x963Representation: point) }
    }

    /// A key from its PEM document (`-----BEGIN PUBLIC KEY-----`).
    public init(pemRepresentation: String) throws {
        let document = try _DER.der(fromPEM: pemRepresentation)
        guard document.label == "PUBLIC KEY" else { throw CryptoKitASN1Error.invalidPEMDocument }
        try self.init(derRepresentation: document.der)
    }

    /// The key's x coordinate, when y is the smaller of y and p - y; nil otherwise.
    public var compactRepresentation: Data? { _P256.compactY(y) == y ? Data(x) : nil }

    /// The key's DER SubjectPublicKeyInfo.
    public var derRepresentation: Data { Data(_DER.subjectPublicKeyInfo(curve: _DER.prime256v1, x963: [4] + x + y)) }

    /// The key's PEM document.
    public var pemRepresentation: String { _DER.pem("PUBLIC KEY", Array(derRepresentation)) }
}

extension P256.KeyAgreement.PrivateKey {
    /// A new random key; when compact-representable, one whose public key has a compact form.
    public init(compactRepresentable: Bool = true) {
        var scalar = _P256.randomScalar()
        while compactRepresentable,
              _P256.affine(_P256.scalarMultiply(scalar, _P256.generator)).map({ _P256.compactY($0.1) != $0.1 }) ?? true {
            scalar = _P256.randomScalar()
        }
        try! self.init(rawRepresentation: scalar)  // a random scalar is valid
    }

    /// A key from its DER form: PKCS #8, or SEC 1's ECPrivateKey.
    public init<D: Sequence>(derRepresentation data: D) throws where D.Element == UInt8 {
        let parsed = try _DER.privateKey(Array(data), curve: _DER.prime256v1, scalarWidth: 32)
        try self.init(rawRepresentation: parsed.scalar)
        if let point = parsed.point, point != [4] + publicKey.x + publicKey.y { throw CryptoKitError.invalidParameter }
    }

    /// A key from its PEM document (`PRIVATE KEY` or `EC PRIVATE KEY`).
    public init(pemRepresentation: String) throws {
        let document = try _DER.der(fromPEM: pemRepresentation)
        guard document.label == "PRIVATE KEY" || document.label == "EC PRIVATE KEY" else {
            throw CryptoKitASN1Error.invalidPEMDocument
        }
        try self.init(derRepresentation: document.der)
    }

    /// The key's PKCS #8 DER form.
    public var derRepresentation: Data {
        let key = publicKey
        return Data(_DER.pkcs8(curve: _DER.prime256v1, scalar: scalar, x963: [4] + key.x + key.y))
    }

    /// The key's PKCS #8 PEM document.
    public var pemRepresentation: String { _DER.pem("PRIVATE KEY", Array(derRepresentation)) }
}

extension P256 {
    /// ECDSA signatures over P-256 with SHA-256.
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

            /// Whether the signature is this key's over the data's SHA-256 digest.
            public func isValidSignature<D: Sequence>(_ signature: ECDSASignature, for data: D) -> Bool where D.Element == UInt8 {
                _isValid(signature, digest: Array(SHA256.hash(data: data)))
            }

            /// Whether the signature is this key's over the digest.
            public func isValidSignature<D: Digest>(_ signature: ECDSASignature, for digest: D) -> Bool {
                _isValid(signature, digest: Array(digest))
            }

            func _isValid(_ signature: ECDSASignature, digest: [UInt8]) -> Bool {
                _P256.verify(r: Array(signature.raw[0..<32]), s: Array(signature.raw[32..<64]),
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

            /// The key's signature over the data's SHA-256 digest.
            public func signature<D: Sequence>(for data: D) throws -> ECDSASignature where D.Element == UInt8 {
                ECDSASignature(raw: _P256.sign(digest: Array(SHA256.hash(data: data)), scalar: _key.scalar))
            }

            /// The key's signature over the digest (its leftmost 32 bytes, for a longer one).
            public func signature<D: Digest>(for digest: D) throws -> ECDSASignature {
                ECDSASignature(raw: _P256.sign(digest: Array(digest), scalar: _key.scalar))
            }
        }

        /// An ECDSA signature: the integers r and s.
        public struct ECDSASignature: ContiguousBytes, Sendable {
            let raw: [UInt8]  // r then s, 32 big-endian bytes each

            init(raw: [UInt8]) { self.raw = raw }

            /// A signature from its 64 bytes: r and then s.
            public init<D: Sequence>(rawRepresentation data: D) throws where D.Element == UInt8 {
                let bytes = Array(data)
                guard bytes.count == 64 else { throw CryptoKitError.incorrectParameterSize }
                raw = bytes
            }

            /// A signature from its DER form, a sequence of the two integers.
            public init<D: Sequence>(derRepresentation data: D) throws where D.Element == UInt8 {
                let parts = try _DER.elements(try _DER.single(Array(data)[...], tag: _DER.sequence))
                guard parts.count == 2 else { throw CryptoKitASN1Error.invalidASN1Object }
                raw = try _DER.unsignedInteger(parts[0], width: 32) + _DER.unsignedInteger(parts[1], width: 32)
            }

            /// The signature's 64 bytes.
            public var rawRepresentation: Data { Data(raw) }

            /// The signature's DER form.
            public var derRepresentation: Data {
                Data(_DER.element(_DER.sequence, _DER.unsignedInteger(Array(raw[0..<32])) + _DER.unsignedInteger(Array(raw[32..<64]))))
            }

            public func withUnsafeBytes<R>(_ body: (UnsafeRawBufferPointer) throws -> R) rethrows -> R {
                try raw.withUnsafeBytes(body)
            }
        }
    }
}

// MARK: - Arithmetic

extension _P256 {
    /// -n⁻¹ mod 2^64.
    static let nInverse: UInt64 = 0xCCD1_C8AA_EE00_BC4F
    /// 2^512 mod n.
    static let r2n: Limbs = [0x8324_4C95_BE79_EEA2, 0x4699_799C_49BD_6FA6, 0x2845_B239_2B6B_EC59, 0x66E1_2D94_F3D9_5620]
    static let nMinus2: Limbs = [0xF3B9_CAC2_FC63_254F, 0xBCE6_FAAD_A717_9E84, 0xFFFF_FFFF_FFFF_FFFF, 0xFFFF_FFFF_0000_0000]

    /// The smaller of y and p - y, for a key's compact form.
    static func compactY(_ y: [UInt8]) -> [UInt8] {
        let other = bytes(subtractLimbs(p, limbs(y)).0)
        return other.lexicographicallyPrecedes(y) ? other : y
    }

    /// The Montgomery product a·b·2^-256 mod n.
    static func multiplyModN(_ a: Limbs, _ b: Limbs) -> Limbs {
        var t = [UInt64](repeating: 0, count: 6)
        for i in 0..<4 {
            var carry: UInt64 = 0
            for j in 0..<4 { (carry, t[j]) = multiplyAdd(t[j], a[j], b[i], carry) }
            let (s1, o1) = t[4].addingReportingOverflow(carry)
            t[4] = s1
            t[5] = o1 ? 1 : 0
            let q = t[0] &* nInverse
            carry = multiplyAdd(t[0], q, n[0], 0).0
            for j in 1..<4 { (carry, t[j - 1]) = multiplyAdd(t[j], q, n[j], carry) }
            let (s2, o2) = t[4].addingReportingOverflow(carry)
            t[3] = s2
            t[4] = t[5] &+ (o2 ? 1 : 0)
        }
        let result = Array(t[0..<4])
        return t[4] != 0 || !isLess(result, n) ? subtractLimbs(result, n).0 : result
    }

    /// A number below 2^256 reduced mod n (one subtraction, since 2^256 < 2n).
    static func reduceModN(_ a: Limbs) -> Limbs { isLess(a, n) ? a : subtractLimbs(a, n).0 }

    static func addModN(_ a: Limbs, _ b: Limbs) -> Limbs {
        let (sum, carry) = addLimbs(a, b)
        return carry || !isLess(sum, n) ? subtractLimbs(sum, n).0 : sum
    }

    static func toMontgomeryModN(_ a: Limbs) -> Limbs { multiplyModN(a, r2n) }
    static func fromMontgomeryModN(_ a: Limbs) -> Limbs { multiplyModN(a, [1, 0, 0, 0]) }

    /// The inverse of a nonzero number mod n, in Montgomery form as a is (Fermat: a^(n-2)).
    static func inverseModN(_ a: Limbs) -> Limbs {
        var result = toMontgomeryModN([1, 0, 0, 0])
        for bit in stride(from: 255, through: 0, by: -1) {
            result = multiplyModN(result, result)
            if (nMinus2[bit / 64] >> UInt64(bit % 64)) & 1 == 1 { result = multiplyModN(result, a) }
        }
        return result
    }

    /// The digest as an integer mod n: its leftmost 256 bits.
    static func digestScalar(_ digest: [UInt8]) -> Limbs {
        let bytes = digest.count >= 32 ? Array(digest.prefix(32)) : [UInt8](repeating: 0, count: 32 - digest.count) + digest
        return reduceModN(limbs(bytes))
    }

    /// r and s for the digest, with a random nonce.
    static func sign(digest: [UInt8], scalar: [UInt8]) -> [UInt8] {
        let e = toMontgomeryModN(digestScalar(digest))
        let d = toMontgomeryModN(limbs(scalar))
        while true {
            let k = randomScalar()
            guard let point = affine(scalarMultiply(k, generator)) else { continue }
            let r = reduceModN(limbs(point.0))
            if r == zero { continue }
            let kInverse = inverseModN(toMontgomeryModN(limbs(k)))
            let s = fromMontgomeryModN(multiplyModN(kInverse, addModN(e, multiplyModN(toMontgomeryModN(r), d))))
            if s == zero { continue }
            return bytes(r) + bytes(s)
        }
    }

    /// Whether r and s sign the digest for the public point (x, y).
    static func verify(r rBytes: [UInt8], s sBytes: [UInt8], digest: [UInt8], x: [UInt8], y: [UInt8]) -> Bool {
        guard isValidScalar(rBytes), isValidScalar(sBytes) else { return false }
        let r = limbs(rBytes)
        let w = inverseModN(toMontgomeryModN(limbs(sBytes)))
        let u1 = fromMontgomeryModN(multiplyModN(toMontgomeryModN(digestScalar(digest)), w))
        let u2 = fromMontgomeryModN(multiplyModN(toMontgomeryModN(r), w))
        let q = Point(x: toMontgomery(limbs(x)), y: toMontgomery(limbs(y)), z: one)
        let sum = addPoints(scalarMultiply(bytes(u1), generator), scalarMultiply(bytes(u2), q))
        guard let point = affine(sum) else { return false }
        return reduceModN(limbs(point.0)) == r
    }

    /// A random scalar between 1 and n - 1.
    static func randomScalar() -> [UInt8] {
        var random = SystemRandomNumberGenerator()
        var bytes: [UInt8]
        repeat {
            bytes = (0..<32).map { _ in UInt8.random(in: .min ... .max, using: &random) }
        } while !isValidScalar(bytes)
        return bytes
    }
}
