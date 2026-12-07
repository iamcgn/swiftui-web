// AES key wrap (RFC 3394), Apple's `AES.KeyWrap`: a key sealed under a key-encryption key, with
// the standard's integrity check. Wrapped keys match Apple's (the tests check the RFC's vectors).

extension AES {
    /// The AES key wrap algorithm.
    public enum KeyWrap {
        private static let initialValue: [UInt8] = [0xA6, 0xA6, 0xA6, 0xA6, 0xA6, 0xA6, 0xA6, 0xA6]

        /// The key wrapped under the key-encryption key: 8 bytes longer than the key.
        public static func wrap(_ keyToWrap: SymmetricKey, using kek: SymmetricKey) throws -> Data {
            let plain = keyToWrap.bytes
            guard plain.count >= 16, plain.count % 8 == 0 else { throw CryptoKitError.incorrectKeySize }
            let cipher = try _AESCipher(key: kek.bytes)
            let n = plain.count / 8
            var a = initialValue
            var r = (0..<n).map { Array(plain[$0 * 8..<($0 + 1) * 8]) }
            for j in 0..<6 {
                for i in 0..<n {
                    let b = cipher.encrypt(a + r[i])
                    a = xorCounter(Array(b[0..<8]), UInt64(n * j + i + 1))
                    r[i] = Array(b[8..<16])
                }
            }
            return Data(a + r.flatMap { $0 })
        }

        /// The key the wrapped bytes hold, checked against the key-encryption key.
        public static func unwrap<D: Sequence>(_ wrappedKey: D, using kek: SymmetricKey) throws -> SymmetricKey where D.Element == UInt8 {
            let wrapped = Array(wrappedKey)
            guard wrapped.count >= 24, wrapped.count % 8 == 0 else { throw CryptoKitError.incorrectParameterSize }
            let cipher = try _AESCipher(key: kek.bytes)
            let n = wrapped.count / 8 - 1
            var a = Array(wrapped[0..<8])
            var r = (0..<n).map { Array(wrapped[($0 + 1) * 8..<($0 + 2) * 8]) }
            for j in stride(from: 5, through: 0, by: -1) {
                for i in stride(from: n - 1, through: 0, by: -1) {
                    let b = cipher.decrypt(xorCounter(a, UInt64(n * j + i + 1)) + r[i])
                    a = Array(b[0..<8])
                    r[i] = Array(b[8..<16])
                }
            }
            guard _constantTimeEqual(a, initialValue) else { throw CryptoKitError.unwrapFailure }
            return SymmetricKey(data: r.flatMap { $0 })
        }

        /// The 8 bytes with the step counter, big-endian, xored in.
        private static func xorCounter(_ bytes: [UInt8], _ t: UInt64) -> [UInt8] {
            (0..<8).map { bytes[$0] ^ UInt8(truncatingIfNeeded: t >> UInt64(56 - 8 * $0)) }
        }
    }
}
