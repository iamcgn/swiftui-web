// ML-KEM (FIPS 203) against the standard's internal functions for fixed seeds, as a pure-Python
// implementation of FIPS 203 (kyber-py 1.2.0) computes them: the public key and ciphertext (by
// their SHA3-256 hashes), the shared secret, and the implicit-rejection secret for a ciphertext
// with one bit flipped; then round trips with random keys and the keys' representations.
import Testing
import CryptoKit
import WebFoundation

private func hex<S: Sequence>(_ bytes: S) -> String where S.Element == UInt8 {
    let digits = Array("0123456789abcdef")
    return String(bytes.flatMap { [digits[Int($0 >> 4)], digits[Int($0 & 0xF)]] })
}

private func bytes(_ key: SymmetricKey) -> [UInt8] { key.withUnsafeBytes { Array($0) } }

private let seed = [UInt8](0..<64)
private let message = [UInt8](64..<96)

@Suite struct CryptoKitMLKEMTests {
    @Test func mlkem768MatchesTheStandard() throws {
        let key = try MLKEM768.PrivateKey(seedRepresentation: seed, publicKey: nil)
        let publicKey = key.publicKey.rawRepresentation
        #expect(publicKey.count == 1184)
        #expect(hex(SHA3_256.hash(data: publicKey)) == "a24e16d8f8f9383a95b77050f4d9fd2f5733eec1d63ef3c23ebf9918173669a7")
        let result = key.publicKey._encapsulate(message: message)
        #expect(result.encapsulated.count == 1088)
        #expect(hex(SHA3_256.hash(data: result.encapsulated)) == "b4cfbd24cef67afd3764276c6980e0f88f8e9ca57f59b7f12fe1a9c1e72f4710")
        #expect(hex(bytes(result.sharedSecret)) == "9cddd089ffe70e3996e76f7c8d06746df34d07e8657bc0fcf2bb0e1c3084aea1")
        #expect(try key.decapsulate(result.encapsulated) == result.sharedSecret)
        var tampered = Array(result.encapsulated)
        tampered[0] ^= 1
        #expect(hex(bytes(try key.decapsulate(tampered))) == "dcfc80c6db46ff7028e3a4398651c063ae7a42c107a6dc8cb07141861698ab92")
    }

    @Test func mlkem1024MatchesTheStandard() throws {
        let key = try MLKEM1024.PrivateKey(seedRepresentation: seed, publicKey: nil)
        #expect(hex(SHA3_256.hash(data: key.publicKey.rawRepresentation)) == "61349e5c131a7e116a0463861d7d18663c5627c38c7147ddaadfd48acd7a4535")
        let result = key.publicKey._encapsulate(message: message)
        #expect(result.encapsulated.count == 1568)
        #expect(hex(SHA3_256.hash(data: result.encapsulated)) == "c1579fa02c614f3762b2a799b51e41cebb8f820f34fa736af02c56de2460ce3c")
        #expect(hex(bytes(result.sharedSecret)) == "0ad8d1ea1b8dd788979b4379581218df9321bdce5567eca42ae6be7d395f1a54")
        var tampered = Array(result.encapsulated)
        tampered[0] ^= 1
        #expect(hex(bytes(try key.decapsulate(tampered))) == "8f2c880890996c587aa500cf8b6da03372de706a9f96075744bb0956ea6fbaac")
    }

    @Test func randomKeysRoundTripAndRepresentations() throws {
        let key = try MLKEM768.PrivateKey.generate()
        let result = try key.publicKey.encapsulate()
        #expect(try key.decapsulate(result.encapsulated) == result.sharedSecret)
        let restored = try MLKEM768.PrivateKey(integrityCheckedRepresentation: key.integrityCheckedRepresentation)
        #expect(restored.publicKey == key.publicKey && restored.seedRepresentation == key.seedRepresentation)
        let peer = try MLKEM768.PublicKey(rawRepresentation: key.publicKey.rawRepresentation)
        #expect(try key.decapsulate(peer.encapsulate().encapsulated).bitCount == 256)
        let other = try MLKEM768.PrivateKey()
        #expect(throws: CryptoKitError.invalidParameter) {
            try MLKEM768.PrivateKey(seedRepresentation: key.seedRepresentation, publicKey: other.publicKey)
        }
    }

    @Test func malformedInputsThrow() throws {
        var raw = Array(try MLKEM768.PrivateKey(seedRepresentation: seed, publicKey: nil).publicKey.rawRepresentation)
        // The first coefficient set to 4095, above q.
        raw[0] = 0xFF
        raw[1] |= 0x0F
        #expect(throws: CryptoKitError.invalidParameter) { try MLKEM768.PublicKey(rawRepresentation: raw) }
        #expect(throws: CryptoKitError.incorrectKeySize) { try MLKEM768.PublicKey(rawRepresentation: raw.dropLast()) }
        #expect(throws: CryptoKitError.incorrectKeySize) { try MLKEM1024.PrivateKey(seedRepresentation: seed.dropLast(), publicKey: nil) }
        let key = try MLKEM1024.PrivateKey(seedRepresentation: seed, publicKey: nil)
        #expect(throws: CryptoKitError.incorrectParameterSize) { try key.decapsulate([UInt8](repeating: 0, count: 1088)) }
    }
}
