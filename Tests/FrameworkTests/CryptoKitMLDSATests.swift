// ML-DSA (FIPS 204) against the standard's internal functions for a fixed seed, as a pure-Python
// implementation of FIPS 204 (dilithium-py 1.x) computes them: the public key and the
// deterministic signatures of "abc" with no context and with the context "ctx" (by their
// SHA3-256 hashes); then hedged signatures, checks that fail, and the keys' representations.
import Testing
import CryptoKit
import WebFoundation

private func hex<S: Sequence>(_ bytes: S) -> String where S.Element == UInt8 {
    let digits = Array("0123456789abcdef")
    return String(bytes.flatMap { [digits[Int($0 >> 4)], digits[Int($0 & 0xF)]] })
}

private let seed = [UInt8](0..<32)
private let abc = Array("abc".utf8), ctx = Array("ctx".utf8)
private let zeros = [UInt8](repeating: 0, count: 32)

@Suite struct CryptoKitMLDSATests {
    @Test func mldsa65MatchesTheStandard() throws {
        let key = try MLDSA65.PrivateKey(seedRepresentation: seed, publicKey: nil)
        #expect(key.publicKey.rawRepresentation.count == 1952)
        #expect(hex(SHA3_256.hash(data: key.publicKey.rawRepresentation)) == "1800725067e388d837d911fe4f66101cc1961b1bb755030dc574272cfb00013f")
        let signature = try key._signature(for: abc, context: [], randomness: zeros)
        #expect(signature.count == 3309)
        #expect(hex(SHA3_256.hash(data: signature)) == "550579b66147d21c080f63af777a62bc763258cd5f69fefdff4a4e1cea116398")
        let withContext = try key._signature(for: abc, context: ctx, randomness: zeros)
        #expect(hex(SHA3_256.hash(data: withContext)) == "364e5a00064c237e0818572a80bc3c98868b7bffa5d7c3af905bc75346e6833d")
        #expect(key.publicKey.isValidSignature(signature, for: abc))
        #expect(!key.publicKey.isValidSignature(signature, for: Array("abd".utf8)))
        #expect(key.publicKey.isValidSignature(withContext, for: abc, context: ctx))
        #expect(!key.publicKey.isValidSignature(withContext, for: abc))
    }

    @Test func mldsa87MatchesTheStandard() throws {
        let key = try MLDSA87.PrivateKey(seedRepresentation: seed, publicKey: nil)
        #expect(hex(SHA3_256.hash(data: key.publicKey.rawRepresentation)) == "e6cf50a9c2fa5234f59949ff61f8161db4d629532127f4aefa8bb10811ecfb1e")
        let signature = try key._signature(for: abc, context: [], randomness: zeros)
        #expect(signature.count == 4627)
        #expect(hex(SHA3_256.hash(data: signature)) == "8c868d3c97737b72631046f262a235c56042b167cfbe9208e0320fe1f142d8a4")
        let withContext = try key._signature(for: abc, context: ctx, randomness: zeros)
        #expect(hex(SHA3_256.hash(data: withContext)) == "a7f9103cc60b491602eb45773baaf5930db66e90379b57e0bcacb5cc718820a9")
        #expect(key.publicKey.isValidSignature(signature, for: abc))
    }

    @Test func hedgedSignaturesAndRepresentations() throws {
        let key = try MLDSA65.PrivateKey()
        let first = try key.signature(for: abc), second = try key.signature(for: abc)
        #expect(first != second)
        #expect(key.publicKey.isValidSignature(first, for: abc) && key.publicKey.isValidSignature(second, for: abc))
        var tampered = Array(first)
        tampered[100] ^= 1
        #expect(!key.publicKey.isValidSignature(tampered, for: abc))
        #expect(!key.publicKey.isValidSignature(first.dropLast(), for: abc))
        let restored = try MLDSA65.PrivateKey(integrityCheckedRepresentation: key.integrityCheckedRepresentation)
        #expect(restored.publicKey == key.publicKey)
        let peer = try MLDSA65.PublicKey(rawRepresentation: key.publicKey.rawRepresentation)
        #expect(peer.isValidSignature(first, for: abc))
        #expect(throws: CryptoKitError.incorrectParameterSize) {
            try key.signature(for: abc, context: [UInt8](repeating: 1, count: 256))
        }
        #expect(throws: CryptoKitError.incorrectKeySize) { try MLDSA87.PrivateKey(seedRepresentation: seed.dropLast(), publicKey: nil) }
        #expect(throws: CryptoKitError.invalidParameter) {
            try MLDSA65.PrivateKey(seedRepresentation: seed, publicKey: key.publicKey)
        }
    }
}
