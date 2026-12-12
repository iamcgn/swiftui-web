// P-384 and P-521 key agreement and ECDSA against OpenSSL: keys it generated (PKCS #8 PEM), the
// public keys it wrote for them, an ECDH secret it derived and a signature it made over
// "hello web"; and this framework's own keys and signatures round-tripping through every form.
import Testing
import CryptoKit
import WebFoundation

private func hexString<S: Sequence>(_ bytes: S) -> String where S.Element == UInt8 {
    bytes.map { byte in
        let digits = Array("0123456789abcdef")
        return String([digits[Int(byte >> 4)], digits[Int(byte & 0xF)]])
    }.joined()
}

private func byteArray(_ hex: String) -> [UInt8] {
    var out: [UInt8] = []
    var index = hex.startIndex
    while index < hex.endIndex {
        let next = hex.index(index, offsetBy: 2)
        out.append(UInt8(hex[index..<next], radix: 16)!)
        index = next
    }
    return out
}

@Suite struct P384Tests {
    static let privateA = """
        -----BEGIN PRIVATE KEY-----
        MIG2AgEAMBAGByqGSM49AgEGBSuBBAAiBIGeMIGbAgEBBDAPwO337EeBo3+9gjay
        bdkhFYGF/jjjhwEtvn8XPNrRfQpWdRGAa6edJ/18B/4oNmahZANiAASF6It+nV3Z
        RxwZt8dNWTXkrNApeFo8IwR77zpSaJO1LYNs1PEVisEF06nZZmDRBjkAeqH5WrUJ
        4PG7hD/BNngDrSn1UUhXYnqQ1T2ZjDQfbfzau7Dr4prB8JKTAgCYqRs=
        -----END PRIVATE KEY-----
        """
    static let publicA = """
        -----BEGIN PUBLIC KEY-----
        MHYwEAYHKoZIzj0CAQYFK4EEACIDYgAEheiLfp1d2UccGbfHTVk15KzQKXhaPCME
        e+86UmiTtS2DbNTxFYrBBdOp2WZg0QY5AHqh+Vq1CeDxu4Q/wTZ4A60p9VFIV2J6
        kNU9mYw0H2382ruw6+KawfCSkwIAmKkb
        -----END PUBLIC KEY-----
        """
    static let publicB = """
        -----BEGIN PUBLIC KEY-----
        MHYwEAYHKoZIzj0CAQYFK4EEACIDYgAEAIcV7bweIoXsbZE70m1vhgXev9u3B4Al
        1y3Jziy6bppC150+h00gqJdR2ihOJ39GwvBlSU/0amRI9DxqEfXNskYXRviluhyb
        S+9eX9aZFBnN8hxoh61QGQ1DNfg0dgio
        -----END PUBLIC KEY-----
        """
    static let shared = "6964f5a4fe452be0be7a235822762f1b97eb7d563f38b6d2a10c6bef027b10da5aec0e05d325b0e4715b3993a550303d"
    static let signature = "306502307386f873cd4fabbad2814cc6caeff300291ebccd2c46609c2c67ae4bb22f255878ee1d8cc20c4dad64c9281c034d14f00231009665177bb33caaeab34d5b0f6b7917949ebfb7e29b68e6df319c6fcf383c4cd16660f287b56d13fae81090e584990a6b"

    @Test func keysReadAndWriteOpenSSLsForms() throws {
        let key = try P384.KeyAgreement.PrivateKey(pemRepresentation: Self.privateA)
        #expect(key.publicKey.pemRepresentation == Self.publicA)
        let reread = try P384.KeyAgreement.PrivateKey(derRepresentation: key.derRepresentation)
        #expect(reread.rawRepresentation == key.rawRepresentation)
        #expect(try P384.KeyAgreement.PrivateKey(x963Representation: key.x963Representation).rawRepresentation == key.rawRepresentation)
        let publicKey = try P384.KeyAgreement.PublicKey(pemRepresentation: Self.publicA)
        #expect(publicKey.x963Representation == key.publicKey.x963Representation)
        #expect(try P384.KeyAgreement.PublicKey(compressedRepresentation: publicKey.compressedRepresentation).rawRepresentation == publicKey.rawRepresentation)
        #expect(try P384.KeyAgreement.PublicKey(derRepresentation: publicKey.derRepresentation).rawRepresentation == publicKey.rawRepresentation)
        #expect(publicKey.rawRepresentation.count == 96 && key.rawRepresentation.count == 48)
        #expect(throws: (any Error).self) { try P384.KeyAgreement.PublicKey(rawRepresentation: [UInt8](repeating: 1, count: 96)) }
    }

    @Test func sharedSecretsMatchOpenSSLs() throws {
        let key = try P384.KeyAgreement.PrivateKey(pemRepresentation: Self.privateA)
        let other = try P384.KeyAgreement.PublicKey(pemRepresentation: Self.publicB)
        let secret = try key.sharedSecretFromKeyAgreement(with: other)
        #expect(secret.withUnsafeBytes { hexString($0) } == Self.shared)
    }

    @Test func openSSLsSignatureChecks() throws {
        let publicKey = try P384.Signing.PublicKey(pemRepresentation: Self.publicA)
        let signature = try P384.Signing.ECDSASignature(derRepresentation: byteArray(Self.signature))
        #expect(publicKey.isValidSignature(signature, for: Array("hello web".utf8)))
        #expect(!publicKey.isValidSignature(signature, for: Array("hello webs".utf8)))
        #expect(publicKey.isValidSignature(signature, for: SHA384.hash(data: Array("hello web".utf8))))
    }

    @Test func signaturesCheckAgainstTheirKey() throws {
        let key = P384.Signing.PrivateKey()
        let compact = try #require(key.publicKey.compactRepresentation)
        let publicKey = try P384.Signing.PublicKey(compactRepresentation: compact)
        let message = Array("parity".utf8)
        let signature = try key.signature(for: message)
        #expect(signature.rawRepresentation.count == 96)
        #expect(publicKey.isValidSignature(signature, for: message))
        let reread = try P384.Signing.ECDSASignature(derRepresentation: signature.derRepresentation)
        #expect(reread.rawRepresentation == signature.rawRepresentation)
        #expect(!P384.Signing.PrivateKey().publicKey.isValidSignature(signature, for: message))
        let a = P384.KeyAgreement.PrivateKey(), b = P384.KeyAgreement.PrivateKey()
        #expect(try a.sharedSecretFromKeyAgreement(with: b.publicKey) == b.sharedSecretFromKeyAgreement(with: a.publicKey))
    }
}

@Suite struct P521Tests {
    static let privateA = """
        -----BEGIN PRIVATE KEY-----
        MIHuAgEAMBAGByqGSM49AgEGBSuBBAAjBIHWMIHTAgEBBEIB/Hu7GYmZGGz7b9fP
        G7veFQ4dxu4CLU3gd1L9kcB5jeb9qYDg2SuW0sGhQtxW8r7q2N/j2scY4Yc9pwDH
        1DXMXpihgYkDgYYABAGFfH060Yfn1jZOMPjcd61K/e6qs7GwymSTkURAaS0y2ikc
        M6W9PCSS2Q4iKXyINpVOph6/J/yYBIoBVoy8mhgbTQGPs0yxiHZAV9LckzxRpgVf
        dazzRFby8RX6ra9e2UevWDiBOCqGdCGHezgdnlFtVc7EIZ05jftHKw3dJiDWsCfk
        Xg==
        -----END PRIVATE KEY-----
        """
    static let publicA = """
        -----BEGIN PUBLIC KEY-----
        MIGbMBAGByqGSM49AgEGBSuBBAAjA4GGAAQBhXx9OtGH59Y2TjD43HetSv3uqrOx
        sMpkk5FEQGktMtopHDOlvTwkktkOIil8iDaVTqYevyf8mASKAVaMvJoYG00Bj7NM
        sYh2QFfS3JM8UaYFX3Ws80RW8vEV+q2vXtlHr1g4gTgqhnQhh3s4HZ5RbVXOxCGd
        OY37RysN3SYg1rAn5F4=
        -----END PUBLIC KEY-----
        """
    static let publicB = """
        -----BEGIN PUBLIC KEY-----
        MIGbMBAGByqGSM49AgEGBSuBBAAjA4GGAAQAROK3cziIuJ2HzY7bqa0Aa51ZJ+oF
        wd6TvJnJxkYQndepxq/ja+jhzO6aRJIQUoUXTXWIz2jU+Uuq1KMtH/eIXvcACyxl
        aPSypBQL+61/ToxiGd2dsckBFa+c6+zfpeb2eH3EJ0RE7pYwYaCK6dFC3t2zucNJ
        877XDCXkoqjOeH98W2Q=
        -----END PUBLIC KEY-----
        """
    static let shared = "003c2c150b7862e1000a6a91525f7a4fa4a0053a0a6ee593d3b7fe2f52de958656e54f4c60e228286774250e3cc366dac4411c971ff3d8e19c6c765de46e086fdd1a"
    static let signature = "3081880242016e783f9813ee097f6c258e575441a0abd01489e4b1fe36388c5f4e482dae0540763dba20dc3b72facd614487ee426ad9777463f5b0cbedfed22dd545c53f04b68e0242019949a44da83480e7ce0568b7f344ba70d67f10305b3cb033092430aee5f01a51ecff7d783974987b28523610b209f0f61c805f6f047235dcadd12e7535265c4df5"

    @Test func keysReadAndWriteOpenSSLsForms() throws {
        let key = try P521.KeyAgreement.PrivateKey(pemRepresentation: Self.privateA)
        #expect(key.publicKey.pemRepresentation == Self.publicA)
        let reread = try P521.KeyAgreement.PrivateKey(derRepresentation: key.derRepresentation)
        #expect(reread.rawRepresentation == key.rawRepresentation)
        #expect(try P521.KeyAgreement.PrivateKey(x963Representation: key.x963Representation).rawRepresentation == key.rawRepresentation)
        let publicKey = try P521.KeyAgreement.PublicKey(pemRepresentation: Self.publicA)
        #expect(publicKey.x963Representation == key.publicKey.x963Representation)
        #expect(try P521.KeyAgreement.PublicKey(compressedRepresentation: publicKey.compressedRepresentation).rawRepresentation == publicKey.rawRepresentation)
        #expect(try P521.KeyAgreement.PublicKey(derRepresentation: publicKey.derRepresentation).rawRepresentation == publicKey.rawRepresentation)
        #expect(publicKey.rawRepresentation.count == 132 && key.rawRepresentation.count == 66)
        #expect(throws: (any Error).self) { try P521.KeyAgreement.PublicKey(rawRepresentation: [UInt8](repeating: 1, count: 132)) }
    }

    @Test func sharedSecretsMatchOpenSSLs() throws {
        let key = try P521.KeyAgreement.PrivateKey(pemRepresentation: Self.privateA)
        let other = try P521.KeyAgreement.PublicKey(pemRepresentation: Self.publicB)
        let secret = try key.sharedSecretFromKeyAgreement(with: other)
        #expect(secret.withUnsafeBytes { hexString($0) } == Self.shared)
    }

    @Test func openSSLsSignatureChecks() throws {
        let publicKey = try P521.Signing.PublicKey(pemRepresentation: Self.publicA)
        let signature = try P521.Signing.ECDSASignature(derRepresentation: byteArray(Self.signature))
        #expect(publicKey.isValidSignature(signature, for: Array("hello web".utf8)))
        #expect(!publicKey.isValidSignature(signature, for: Array("hello webs".utf8)))
        #expect(publicKey.isValidSignature(signature, for: SHA512.hash(data: Array("hello web".utf8))))
    }

    @Test func signaturesCheckAgainstTheirKey() throws {
        let key = P521.Signing.PrivateKey()
        let compact = try #require(key.publicKey.compactRepresentation)
        let publicKey = try P521.Signing.PublicKey(compactRepresentation: compact)
        let message = Array("parity".utf8)
        let signature = try key.signature(for: message)
        #expect(signature.rawRepresentation.count == 132)
        #expect(publicKey.isValidSignature(signature, for: message))
        let reread = try P521.Signing.ECDSASignature(derRepresentation: signature.derRepresentation)
        #expect(reread.rawRepresentation == signature.rawRepresentation)
        #expect(!P521.Signing.PrivateKey().publicKey.isValidSignature(signature, for: message))
        let a = P521.KeyAgreement.PrivateKey(), b = P521.KeyAgreement.PrivateKey()
        #expect(try a.sharedSecretFromKeyAgreement(with: b.publicKey) == b.sharedSecretFromKeyAgreement(with: a.publicKey))
    }
}
