// SHA-3 against Python's hashlib: the empty string, "abc", inputs that end exactly on and one
// byte short of the sponge's rate, incremental updates, and HMAC-SHA3-256.
import Testing
import CryptoKit
import WebFoundation

private func hex<S: Sequence>(_ bytes: S) -> String where S.Element == UInt8 {
    let digits = Array("0123456789abcdef")
    return String(bytes.flatMap { [digits[Int($0 >> 4)], digits[Int($0 & 0xF)]] })
}

@Suite struct CryptoKitSHA3Tests {
    @Test func knownDigests() {
        #expect(hex(SHA3_256.hash(data: Data())) == "a7ffc6f8bf1ed76651c14756a061d662f580ff4de43b49fa82d80a4b80f8434a")
        #expect(hex(SHA3_256.hash(data: Data("abc".utf8))) == "3a985da74fe225b2045c172d6bd390bd855f086e3e9d525b46bfe24511431532")
        #expect(hex(SHA3_384.hash(data: Data("abc".utf8))) == "ec01498288516fc926459f58e2c6ad8df9b473cb0fc08c2596da7cf0e49be4b298d88cea927ac7f539f1edf228376d25")
        #expect(hex(SHA3_512.hash(data: Data("abc".utf8))) == "b751850b1a57168a5693cd924b6b096e08f621827444f70d884f5d0240d2712e10e116e9192af3c91a7ec57647e3934057340b4cf408d5a56592f8274eec53f0")
        #expect(hex(SHA3_256.hash(data: [UInt8](repeating: 0x61, count: 200))) == "cce34485baf2bf2aca99b94833892a4f52896d3d153f7b840cc4f9fe695f1387")
        #expect(SHA3_256.byteCount == 32 && SHA3_384.byteCount == 48 && SHA3_512.byteCount == 64)
        #expect(SHA3_256.blockByteCount == 136)
    }

    @Test func rateBoundariesAndIncrementalUpdates() {
        let exact = [UInt8](repeating: 0x78, count: 136), short = [UInt8](repeating: 0x79, count: 135)
        #expect(hex(SHA3_256.hash(data: exact)) == "5bc276bac9c582508b8fa9b3949e7ed9b6e584ee4d2925b29a426b9931ba1486")
        #expect(hex(SHA3_256.hash(data: short)) == "9cdb16759f6048549781740a6d345beee2a33f57d6ac50ed423072461002c12f")
        var hasher = SHA3_256()
        for chunk in stride(from: 0, to: 200, by: 7) {
            hasher.update(data: [UInt8](repeating: 0x61, count: min(7, 200 - chunk)))
        }
        #expect(hasher.finalize() == SHA3_256.hash(data: [UInt8](repeating: 0x61, count: 200)))
    }

    @Test func hmacOverSHA3() {
        let key = SymmetricKey(data: Data("key".utf8))
        let code = HMAC<SHA3_256>.authenticationCode(for: Data("The quick brown fox jumps over the lazy dog".utf8), using: key)
        #expect(hex(code) == "8c6e0683409427f8931711b10ca92a506eb1fafa48fadd66d76126f47ac2c333")
    }
}
