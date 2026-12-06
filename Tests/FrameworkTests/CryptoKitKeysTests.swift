// P-256 ECDSA signatures and the DER, PEM and compact forms of P-256 keys, against answers from
// OpenSSL (Python's cryptography package): its PKCS #8, SEC 1 and SubjectPublicKeyInfo bytes and
// a signature it made; Apple's CryptoKit writes the same DER and PEM. AES key wrap against
// RFC 3394's vectors.
import Testing
import CryptoKit
import WebFoundation

private func hex<S: Sequence>(_ bytes: S) -> String where S.Element == UInt8 {
    bytes.map { byte in
        let digits = Array("0123456789abcdef")
        return String([digits[Int(byte >> 4)], digits[Int(byte & 0xF)]])
    }.joined()
}

private func bytes(_ hex: String) -> [UInt8] {
    var out: [UInt8] = []
    var index = hex.startIndex
    while index < hex.endIndex {
        let next = hex.index(index, offsetBy: 2)
        out.append(UInt8(hex[index..<next], radix: 16)!)
        index = next
    }
    return out
}

@Suite struct P256SigningTests {
    static let scalar = "c88f01f510d9ac3f70a292daa2316de544e9aab8afe84049c62a9c57862d1433"
    static let point = "04dad0b65394221cf9b051e1feca5787d098dfe637fc90b9ef945d0c37725811805271a0461cdb8252d61f1c456fa3e59ab1f45b33accf5f58389e0577b8990bb3"
    static let pkcs8 = "308187020100301306072a8648ce3d020106082a8648ce3d030107046d306b0201010420" + scalar + "a14403420004dad0b65394221cf9b051e1feca5787d098dfe637fc90b9ef945d0c37725811805271a0461cdb8252d61f1c456fa3e59ab1f45b33accf5f58389e0577b8990bb3"
    static let sec1 = "30770201010420" + scalar + "a00a06082a8648ce3d030107a14403420004dad0b65394221cf9b051e1feca5787d098dfe637fc90b9ef945d0c37725811805271a0461cdb8252d61f1c456fa3e59ab1f45b33accf5f58389e0577b8990bb3"
    static let spki = "3059301306072a8648ce3d020106082a8648ce3d03010703420004dad0b65394221cf9b051e1feca5787d098dfe637fc90b9ef945d0c37725811805271a0461cdb8252d61f1c456fa3e59ab1f45b33accf5f58389e0577b8990bb3"
    static let publicPEM = """
        -----BEGIN PUBLIC KEY-----
        MFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAE2tC2U5QiHPmwUeH+yleH0Jjf5jf8
        kLnvlF0MN3JYEYBScaBGHNuCUtYfHEVvo+WasfRbM6zPX1g4ngV3uJkLsw==
        -----END PUBLIC KEY-----
        """
    static let privatePEM = """
        -----BEGIN PRIVATE KEY-----
        MIGHAgEAMBMGByqGSM49AgEGCCqGSM49AwEHBG0wawIBAQQgyI8B9RDZrD9wopLa
        ojFt5UTpqriv6EBJxiqcV4YtFDOhRANCAATa0LZTlCIc+bBR4f7KV4fQmN/mN/yQ
        ue+UXQw3clgRgFJxoEYc24JS1h8cRW+j5Zqx9FszrM9fWDieBXe4mQuz
        -----END PRIVATE KEY-----
        """
    static let signatureDER = "3045022100aae86ddd56ccbefb0d88eefd587ccd8952db612e1f9e445368a16ec9f819fe9502203af0999aff010656cba2cd8a861b3615d5289af9dd2cd33a2d162168b0e50979"
    static let signatureRaw = "aae86ddd56ccbefb0d88eefd587ccd8952db612e1f9e445368a16ec9f819fe953af0999aff010656cba2cd8a861b3615d5289af9dd2cd33a2d162168b0e50979"
    static let message = Array("Hello, P-256".utf8)

    @Test func keysWriteOpenSSLsDERAndPEM() throws {
        let key = try P256.Signing.PrivateKey(rawRepresentation: bytes(Self.scalar))
        #expect(hex(key.derRepresentation) == Self.pkcs8)
        #expect(key.pemRepresentation == Self.privatePEM)
        #expect(hex(key.publicKey.derRepresentation) == Self.spki)
        #expect(key.publicKey.pemRepresentation == Self.publicPEM)
        let agreement = try P256.KeyAgreement.PrivateKey(rawRepresentation: bytes(Self.scalar))
        #expect(hex(agreement.derRepresentation) == Self.pkcs8)
        #expect(hex(agreement.publicKey.derRepresentation) == Self.spki)
    }

    @Test func keysReadDERAndPEM() throws {
        #expect(hex(try P256.Signing.PrivateKey(derRepresentation: bytes(Self.pkcs8)).rawRepresentation) == Self.scalar)
        #expect(hex(try P256.Signing.PrivateKey(derRepresentation: bytes(Self.sec1)).rawRepresentation) == Self.scalar)
        #expect(hex(try P256.Signing.PrivateKey(pemRepresentation: Self.privatePEM).rawRepresentation) == Self.scalar)
        let sec1PEM = "-----BEGIN EC PRIVATE KEY-----\n" + Data(bytes(Self.sec1)).base64EncodedString() + "\n-----END EC PRIVATE KEY-----\n"
        #expect(hex(try P256.KeyAgreement.PrivateKey(pemRepresentation: sec1PEM).rawRepresentation) == Self.scalar)
        #expect(hex(try P256.Signing.PublicKey(derRepresentation: bytes(Self.spki)).x963Representation) == Self.point)
        #expect(hex(try P256.KeyAgreement.PublicKey(pemRepresentation: Self.publicPEM).x963Representation) == Self.point)
    }

    @Test func malformedDocumentsAreRefused() {
        #expect(throws: CryptoKitASN1Error.invalidPEMDocument) { try P256.Signing.PublicKey(pemRepresentation: Self.privatePEM) }
        #expect(throws: CryptoKitASN1Error.invalidPEMDocument) { try P256.Signing.PublicKey(pemRepresentation: "not a key") }
        #expect(throws: CryptoKitASN1Error.truncatedASN1Field) { try P256.Signing.PublicKey(derRepresentation: bytes(Self.spki).dropLast(4)) }
        var otherCurve = bytes(Self.spki)
        otherCurve[22] ^= 1  // the curve's object identifier
        #expect(throws: CryptoKitASN1Error.invalidObjectIdentifier) { try P256.Signing.PublicKey(derRepresentation: otherCurve) }
        var mismatched = bytes(Self.pkcs8)
        mismatched[mismatched.count - 1] ^= 1  // the embedded public key no longer matches
        #expect(throws: (any Error).self) { try P256.Signing.PrivateKey(derRepresentation: mismatched) }
    }

    @Test func compactKeys() throws {
        let key = try P256.Signing.PublicKey(x963Representation: bytes(Self.point))
        let compact = try #require(key.compactRepresentation)
        #expect(hex(compact) == String(Self.point.dropFirst(2).prefix(64)))
        #expect(hex(try P256.Signing.PublicKey(compactRepresentation: compact).x963Representation) == Self.point)
        // The same x with the other y has no compact form.
        let other = try P256.KeyAgreement.PublicKey(compressedRepresentation: [2] + bytes(String(Self.point.dropFirst(2).prefix(64))))
        #expect(other.compactRepresentation == nil)
        for _ in 0..<3 { #expect(P256.Signing.PrivateKey().publicKey.compactRepresentation != nil) }
    }

    @Test func openSSLsSignatureChecks() throws {
        let key = try P256.Signing.PublicKey(x963Representation: bytes(Self.point))
        let signature = try P256.Signing.ECDSASignature(derRepresentation: bytes(Self.signatureDER))
        #expect(hex(signature.rawRepresentation) == Self.signatureRaw)
        #expect(hex(signature.derRepresentation) == Self.signatureDER)
        #expect(key.isValidSignature(signature, for: Self.message))
        #expect(key.isValidSignature(signature, for: SHA256.hash(data: Self.message)))
        #expect(!key.isValidSignature(signature, for: Array("Hello, P-257".utf8)))
        var tampered = bytes(Self.signatureRaw)
        tampered[63] ^= 1
        #expect(!key.isValidSignature(try P256.Signing.ECDSASignature(rawRepresentation: tampered), for: Self.message))
    }

    @Test func signaturesCheckAgainstTheirKey() throws {
        let key = P256.Signing.PrivateKey()
        let first = try key.signature(for: Self.message)
        let second = try key.signature(for: Self.message)
        #expect(first.rawRepresentation != second.rawRepresentation)  // a random nonce each time
        #expect(key.publicKey.isValidSignature(first, for: Self.message))
        #expect(key.publicKey.isValidSignature(second, for: Self.message))
        let roundTrip = try P256.Signing.ECDSASignature(derRepresentation: first.derRepresentation)
        #expect(roundTrip.rawRepresentation == first.rawRepresentation)
        #expect(!P256.Signing.PrivateKey().publicKey.isValidSignature(first, for: Self.message))
        let digest = SHA384.hash(data: Self.message)
        #expect(key.publicKey.isValidSignature(try key.signature(for: digest), for: digest))
    }

    @Test func theSecureEnclaveIsUnavailable() {
        #expect(!SecureEnclave.isAvailable)
        #expect(throws: (any Error).self) { try SecureEnclave.P256.Signing.PrivateKey() }
    }
}

@Suite struct AESKeyWrapTests {
    static let keyData = "00112233445566778899aabbccddeeff"

    @Test func rfc3394With128BitKEK() throws {
        let kek = SymmetricKey(data: bytes("000102030405060708090a0b0c0d0e0f"))
        let wrapped = try AES.KeyWrap.wrap(SymmetricKey(data: bytes(Self.keyData)), using: kek)
        #expect(hex(wrapped) == "1fa68b0a8112b447aef34bd8fb5a7b829d3e862371d2cfe5")
        let unwrapped = try AES.KeyWrap.unwrap(wrapped, using: kek)
        #expect(unwrapped.withUnsafeBytes { hex($0) } == Self.keyData)
    }

    @Test func rfc3394With256BitKEKAnd256BitKey() throws {
        let kek = SymmetricKey(data: bytes("000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f"))
        let key = SymmetricKey(data: bytes(Self.keyData + "000102030405060708090a0b0c0d0e0f"))
        let wrapped = try AES.KeyWrap.wrap(key, using: kek)
        #expect(hex(wrapped) == "28c9f404c4b810f4cbccb35cfb87f8263f5786e2d80ed326cbc7f0e71a99f43bfb988b9b7a02dd21")
        #expect(try AES.KeyWrap.unwrap(wrapped, using: kek) == key)
    }

    @Test func aWrongKEKOrTamperingFailsToUnwrap() throws {
        let kek = SymmetricKey(size: .bits256)
        var wrapped = Array(try AES.KeyWrap.wrap(SymmetricKey(size: .bits128), using: kek))
        #expect(throws: CryptoKitError.unwrapFailure) { try AES.KeyWrap.unwrap(wrapped, using: SymmetricKey(size: .bits256)) }
        wrapped[10] ^= 1
        #expect(throws: CryptoKitError.unwrapFailure) { try AES.KeyWrap.unwrap(wrapped, using: kek) }
        #expect(throws: (any Error).self) { try AES.KeyWrap.unwrap(wrapped.dropLast(), using: kek) }
    }
}
