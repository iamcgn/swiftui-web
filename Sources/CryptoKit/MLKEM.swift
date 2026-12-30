// ML-KEM (FIPS 203), as iOS 26's CryptoKit names it: MLKEM768 and MLKEM1024 keys, which
// encapsulate a 32-byte shared secret to a public key and decapsulate it with the private key.
// A private key is kept as its 64-byte seed (d and z) and expanded on use; a public key is
// checked as FIPS 203 asks (every coefficient below q). Decapsulating a tampered ciphertext
// gives the implicit-rejection secret, not an error, as the standard specifies. Arithmetic over
// Z_3329 with the number-theoretic transform; it is not constant-time. The answers match the
// standard's internal functions for fixed seeds (CryptoKitMLKEMTests).

/// Types that key encapsulation mechanisms share.
public enum KEM {
    /// A shared secret and the ciphertext that carries it to the private key's holder.
    public struct EncapsulationResult: Sendable {
        public let sharedSecret: SymmetricKey
        public let encapsulated: Data
        public init(sharedSecret: SymmetricKey, encapsulated: Data) {
            self.sharedSecret = sharedSecret
            self.encapsulated = encapsulated
        }
    }
}

/// A key that encapsulates shared secrets.
public protocol KEMPublicKey {
    func encapsulate() throws -> KEM.EncapsulationResult
}

/// A key that decapsulates what its public key encapsulated.
public protocol KEMPrivateKey {
    associatedtype PublicKey: KEMPublicKey
    static func generate() throws -> Self
    func decapsulate(_ encapsulated: Data) throws -> SymmetricKey
    var publicKey: PublicKey { get }
}

/// One ML-KEM parameter set.
struct _MLKEMParameters: Sendable {
    let k: Int, eta1: Int, du: Int, dv: Int
    var publicKeyCount: Int { 384 * k + 32 }
    var ciphertextCount: Int { 32 * (du * k + dv) }
    static let mlkem768 = _MLKEMParameters(k: 3, eta1: 2, du: 10, dv: 4)
    static let mlkem1024 = _MLKEMParameters(k: 4, eta1: 2, du: 11, dv: 5)
}

/// FIPS 203's algorithms over polynomials of 256 coefficients modulo 3329.
enum _MLKEM {
    static let q = 3329
    static let eta2 = 2

    static func bitReversed7(_ x: Int) -> Int {
        var result = 0
        for bit in 0..<7 where x & (1 << bit) != 0 { result |= 1 << (6 - bit) }
        return result
    }
    static func power17(_ exponent: Int) -> Int {
        var result = 1
        for _ in 0..<exponent { result = result * 17 % q }
        return result
    }
    /// 17 to the bit-reversed powers, for the transform.
    static let zetas: [Int] = (0..<128).map { power17(bitReversed7($0)) }
    /// 17 to the odd powers 2 BitRev7(i) + 1, for multiplying in the transform's domain.
    static let gammas: [Int] = (0..<128).map { power17(2 * bitReversed7($0) + 1) }

    @inline(__always) static func reduce(_ x: Int) -> Int {
        let r = x % q
        return r < 0 ? r + q : r
    }

    static func ntt(_ input: [Int]) -> [Int] {
        var f = input
        var k = 1
        var length = 128
        while length >= 2 {
            var start = 0
            while start < 256 {
                let zeta = zetas[k]
                k += 1
                for j in start..<(start + length) {
                    let t = zeta * f[j + length] % q
                    f[j + length] = reduce(f[j] - t)
                    f[j] = reduce(f[j] + t)
                }
                start += 2 * length
            }
            length /= 2
        }
        return f
    }

    static func inverseNTT(_ input: [Int]) -> [Int] {
        var f = input
        var k = 127
        var length = 2
        while length <= 128 {
            var start = 0
            while start < 256 {
                let zeta = zetas[k]
                k -= 1
                for j in start..<(start + length) {
                    let t = f[j]
                    f[j] = reduce(t + f[j + length])
                    f[j + length] = zeta * reduce(f[j + length] - t) % q
                }
                start += 2 * length
            }
            length *= 2
        }
        return f.map { $0 * 3303 % q }
    }

    /// The product of two polynomials in the transform's domain.
    static func multiply(_ f: [Int], _ g: [Int]) -> [Int] {
        var h = [Int](repeating: 0, count: 256)
        for i in 0..<128 {
            let a0 = f[2 * i], a1 = f[2 * i + 1], b0 = g[2 * i], b1 = g[2 * i + 1]
            h[2 * i] = reduce(a0 * b0 + a1 * b1 % q * gammas[i])
            h[2 * i + 1] = reduce(a0 * b1 + a1 * b0)
        }
        return h
    }

    static func add(_ f: [Int], _ g: [Int]) -> [Int] { (0..<256).map { reduce(f[$0] + g[$0]) } }
    static func subtract(_ f: [Int], _ g: [Int]) -> [Int] { (0..<256).map { reduce(f[$0] - g[$0]) } }

    static func sponge(_ bytes: [UInt8], rate: Int, count: Int, domain: UInt8) -> [UInt8] {
        var keccak = _Keccak(rate: rate)
        bytes.withUnsafeBytes { keccak.absorb($0) }
        return keccak.squeeze(count, domain: domain)
    }
    static func sha3_256(_ bytes: [UInt8]) -> [UInt8] { sponge(bytes, rate: 136, count: 32, domain: 0x06) }
    static func sha3_512(_ bytes: [UInt8]) -> [UInt8] { sponge(bytes, rate: 72, count: 64, domain: 0x06) }
    static func shake128(_ bytes: [UInt8], _ count: Int) -> [UInt8] { sponge(bytes, rate: 168, count: count, domain: 0x1F) }
    static func shake256(_ bytes: [UInt8], _ count: Int) -> [UInt8] { sponge(bytes, rate: 136, count: count, domain: 0x1F) }

    /// A uniform polynomial in the transform's domain from SHAKE128 of the seed (rejection sampling).
    static func sampleNTT(_ seed: [UInt8]) -> [Int] {
        var count = 504
        while true {
            let stream = shake128(seed, count)
            var a: [Int] = []
            a.reserveCapacity(256)
            var i = 0
            while a.count < 256, i + 3 <= stream.count {
                let d1 = Int(stream[i]) + 256 * (Int(stream[i + 1]) & 15)
                let d2 = Int(stream[i + 1]) >> 4 + 16 * Int(stream[i + 2])
                if d1 < q { a.append(d1) }
                if d2 < q, a.count < 256 { a.append(d2) }
                i += 3
            }
            if a.count == 256 { return a }
            count *= 2
        }
    }

    /// A small polynomial from the centered binomial distribution with parameter `eta`.
    static func sampleCBD(_ bytes: [UInt8], eta: Int) -> [Int] {
        func bit(_ index: Int) -> Int { Int(bytes[index >> 3] >> UInt8(index & 7)) & 1 }
        return (0..<256).map { i in
            var x = 0, y = 0
            for j in 0..<eta {
                x += bit(2 * i * eta + j)
                y += bit(2 * i * eta + eta + j)
            }
            return reduce(x - y)
        }
    }

    static func prf(_ seed: [UInt8], _ counter: Int, eta: Int) -> [UInt8] { shake256(seed + [UInt8(counter)], 64 * eta) }

    /// The coefficients packed `d` bits each, least significant bit first.
    static func encode(_ f: [Int], _ d: Int) -> [UInt8] {
        var out = [UInt8](repeating: 0, count: 32 * d)
        var index = 0
        for value in f {
            for bit in 0..<d {
                if (value >> bit) & 1 == 1 { out[index >> 3] |= 1 << UInt8(index & 7) }
                index += 1
            }
        }
        return out
    }

    /// 256 coefficients of `d` bits each from the bytes (12-bit ones reduced modulo q).
    static func decode(_ bytes: ArraySlice<UInt8>, _ d: Int) -> [Int] {
        let base = bytes.startIndex
        return (0..<256).map { i in
            var value = 0
            for bit in 0..<d {
                let index = i * d + bit
                value |= Int((bytes[base + (index >> 3)] >> UInt8(index & 7)) & 1) << bit
            }
            return d == 12 ? value % q : value
        }
    }

    static func compress(_ x: Int, _ d: Int) -> Int { (((x << d) + q / 2) / q) & ((1 << d) - 1) }
    static func decompress(_ y: Int, _ d: Int) -> Int { (q * y + (1 << (d - 1))) >> d }

    static func matrix(_ rho: [UInt8], _ k: Int) -> [[[Int]]] {
        (0..<k).map { i in (0..<k).map { j in sampleNTT(rho + [UInt8(j), UInt8(i)]) } }
    }

    /// K-PKE.KeyGen: the encryption key and the decryption key from the 32-byte seed d.
    static func pkeKeyGen(_ d: [UInt8], _ p: _MLKEMParameters) -> (ek: [UInt8], dk: [UInt8]) {
        let g = sha3_512(d + [UInt8(p.k)])
        let rho = Array(g[0..<32]), sigma = Array(g[32..<64])
        let a = matrix(rho, p.k)
        var counter = 0
        func next(_ eta: Int) -> [Int] {
            defer { counter += 1 }
            return sampleCBD(prf(sigma, counter, eta: eta), eta: eta)
        }
        let s = (0..<p.k).map { _ in ntt(next(p.eta1)) }
        let e = (0..<p.k).map { _ in ntt(next(p.eta1)) }
        let t = (0..<p.k).map { i in
            (0..<p.k).reduce(e[i]) { sum, j in add(sum, multiply(a[i][j], s[j])) }
        }
        return (t.flatMap { encode($0, 12) } + rho, s.flatMap { encode($0, 12) })
    }

    /// K-PKE.Encrypt: the 32-byte message under the encryption key, with randomness r.
    static func pkeEncrypt(_ ek: [UInt8], _ m: [UInt8], _ r: [UInt8], _ p: _MLKEMParameters) -> [UInt8] {
        let t = (0..<p.k).map { decode(ek[(384 * $0)..<(384 * $0 + 384)], 12) }
        let rho = Array(ek[(384 * p.k)...])
        let a = matrix(rho, p.k)
        var counter = 0
        func next(_ eta: Int) -> [Int] {
            defer { counter += 1 }
            return sampleCBD(prf(r, counter, eta: eta), eta: eta)
        }
        let y = (0..<p.k).map { _ in ntt(next(p.eta1)) }
        let e1 = (0..<p.k).map { _ in next(eta2) }
        let e2 = next(eta2)
        let u = (0..<p.k).map { i in
            add(inverseNTT((0..<p.k).reduce([Int](repeating: 0, count: 256)) { sum, j in add(sum, multiply(a[j][i], y[j])) }), e1[i])
        }
        let mu = decode(m[...], 1).map { decompress($0, 1) }
        let v = add(add(inverseNTT((0..<p.k).reduce([Int](repeating: 0, count: 256)) { sum, i in add(sum, multiply(t[i], y[i])) }), e2), mu)
        return u.flatMap { encode($0.map { compress($0, p.du) }, p.du) } + encode(v.map { compress($0, p.dv) }, p.dv)
    }

    /// K-PKE.Decrypt: the message a ciphertext carries.
    static func pkeDecrypt(_ dk: ArraySlice<UInt8>, _ c: [UInt8], _ p: _MLKEMParameters) -> [UInt8] {
        let uBytes = 32 * p.du
        let u = (0..<p.k).map { i in decode(c[(uBytes * i)..<(uBytes * i + uBytes)], p.du).map { decompress($0, p.du) } }
        let v = decode(c[(uBytes * p.k)...], p.dv).map { decompress($0, p.dv) }
        let base = dk.startIndex
        let s = (0..<p.k).map { decode(dk[(base + 384 * $0)..<(base + 384 * $0 + 384)], 12) }
        let product = (0..<p.k).reduce([Int](repeating: 0, count: 256)) { sum, i in add(sum, multiply(s[i], ntt(u[i]))) }
        let w = subtract(v, inverseNTT(product))
        return encode(w.map { compress($0, 1) }, 1)
    }

    /// ML-KEM.KeyGen_internal: the encapsulation key and the decapsulation key from d and z.
    static func keyGen(_ d: [UInt8], _ z: [UInt8], _ p: _MLKEMParameters) -> (ek: [UInt8], dk: [UInt8]) {
        let (ek, dkPKE) = pkeKeyGen(d, p)
        return (ek, dkPKE + ek + sha3_256(ek) + z)
    }

    /// ML-KEM.Encaps_internal: the shared secret and its ciphertext for the message m.
    static func encapsulate(_ ek: [UInt8], _ m: [UInt8], _ p: _MLKEMParameters) -> (secret: [UInt8], ciphertext: [UInt8]) {
        let g = sha3_512(m + sha3_256(ek))
        return (Array(g[0..<32]), pkeEncrypt(ek, m, Array(g[32..<64]), p))
    }

    /// ML-KEM.Decaps_internal: the shared secret, or the implicit-rejection secret when the
    /// ciphertext is not the one the recovered message makes.
    static func decapsulate(_ dk: [UInt8], _ c: [UInt8], _ p: _MLKEMParameters) -> [UInt8] {
        let pke = dk[0..<(384 * p.k)]
        let ek = Array(dk[(384 * p.k)..<(768 * p.k + 32)])
        let h = Array(dk[(768 * p.k + 32)..<(768 * p.k + 64)])
        let z = Array(dk[(768 * p.k + 64)...])
        let m = pkeDecrypt(pke, c, p)
        let g = sha3_512(m + h)
        let rejection = shake256(z + c, 32)
        let again = pkeEncrypt(ek, m, Array(g[32..<64]), p)
        return _constantTimeEqual(again, c) ? Array(g[0..<32]) : rejection
    }

    /// Whether every 12-bit coefficient of the key's vector is below q.
    static func isValidPublicKey(_ ek: [UInt8], _ p: _MLKEMParameters) -> Bool {
        guard ek.count == p.publicKeyCount else { return false }
        let vector = ek[0..<(384 * p.k)]
        return (0..<p.k).flatMap { encode(decode(vector[(384 * $0)..<(384 * $0 + 384)], 12), 12) } == Array(vector)
    }

    static func randomBytes(_ count: Int) -> [UInt8] {
        var generator = SystemRandomNumberGenerator()
        return (0..<count).map { _ in UInt8.random(in: .min ... .max, using: &generator) }
    }
}

/// ML-KEM-768.
public enum MLKEM768 {
    /// A key that encapsulates shared secrets.
    public struct PublicKey: KEMPublicKey, Sendable, Equatable {
        let bytes: [UInt8]

        /// A key from its 1184 bytes; a key with a coefficient out of range throws.
        public init<D: Sequence>(rawRepresentation: D) throws where D.Element == UInt8 {
            let bytes = Array(rawRepresentation)
            guard bytes.count == _MLKEMParameters.mlkem768.publicKeyCount else { throw CryptoKitError.incorrectKeySize }
            guard _MLKEM.isValidPublicKey(bytes, _MLKEMParameters.mlkem768) else { throw CryptoKitError.invalidParameter }
            self.bytes = bytes
        }

        init(_bytes: [UInt8]) { bytes = _bytes }

        public var rawRepresentation: Data { Data(bytes) }

        /// A fresh shared secret and the ciphertext that carries it.
        public func encapsulate() throws -> KEM.EncapsulationResult { _encapsulate(message: _MLKEM.randomBytes(32)) }

        /// The encapsulation of the 32-byte message (FIPS 203's internal function), for tests.
        package func _encapsulate(message: [UInt8]) -> KEM.EncapsulationResult {
            let result = _MLKEM.encapsulate(bytes, message, _MLKEMParameters.mlkem768)
            return KEM.EncapsulationResult(sharedSecret: SymmetricKey(data: result.secret), encapsulated: Data(result.ciphertext))
        }
    }

    /// A key that decapsulates what its public key encapsulated, kept as its 64-byte seed.
    public struct PrivateKey: KEMPrivateKey, Sendable {
        let seed: [UInt8]
        let expanded: [UInt8]
        public let publicKey: PublicKey

        /// A new random key.
        public init() throws { try self.init(seedRepresentation: _MLKEM.randomBytes(64), publicKey: nil) }

        public static func generate() throws -> MLKEM768.PrivateKey { try MLKEM768.PrivateKey() }

        /// The key from its seed (d then z); a public key given must be the seed's.
        public init<D: Sequence>(seedRepresentation: D, publicKey: MLKEM768.PublicKey?) throws where D.Element == UInt8 {
            let seed = Array(seedRepresentation)
            guard seed.count == 64 else { throw CryptoKitError.incorrectKeySize }
            let keys = _MLKEM.keyGen(Array(seed[0..<32]), Array(seed[32..<64]), _MLKEMParameters.mlkem768)
            if let publicKey, publicKey.bytes != keys.ek { throw CryptoKitError.invalidParameter }
            self.seed = seed
            expanded = keys.dk
            self.publicKey = PublicKey(_bytes: keys.ek)
        }

        /// The key from its seed followed by the SHA3-256 hash of its public key, which must match.
        public init<D: Sequence>(integrityCheckedRepresentation: D) throws where D.Element == UInt8 {
            let bytes = Array(integrityCheckedRepresentation)
            guard bytes.count == 96 else { throw CryptoKitError.incorrectKeySize }
            try self.init(seedRepresentation: bytes[0..<64], publicKey: nil)
            guard _MLKEM.sha3_256(publicKey.bytes) == Array(bytes[64..<96]) else { throw CryptoKitError.invalidParameter }
        }

        /// The 64-byte seed: d then z.
        public var seedRepresentation: Data { Data(seed) }

        /// The seed followed by the SHA3-256 hash of the public key.
        public var integrityCheckedRepresentation: Data { Data(seed + _MLKEM.sha3_256(publicKey.bytes)) }

        /// The shared secret the ciphertext carries (the implicit-rejection secret for a tampered one).
        public func decapsulate(_ encapsulated: Data) throws -> SymmetricKey { try decapsulate(Array(encapsulated)) }

        public func decapsulate<D: Sequence>(_ encapsulated: D) throws -> SymmetricKey where D.Element == UInt8 {
            let ciphertext = Array(encapsulated)
            guard ciphertext.count == _MLKEMParameters.mlkem768.ciphertextCount else { throw CryptoKitError.incorrectParameterSize }
            return SymmetricKey(data: _MLKEM.decapsulate(expanded, ciphertext, _MLKEMParameters.mlkem768))
        }
    }
}

/// ML-KEM-1024.
public enum MLKEM1024 {
    /// A key that encapsulates shared secrets.
    public struct PublicKey: KEMPublicKey, Sendable, Equatable {
        let bytes: [UInt8]

        /// A key from its 1568 bytes; a key with a coefficient out of range throws.
        public init<D: Sequence>(rawRepresentation: D) throws where D.Element == UInt8 {
            let bytes = Array(rawRepresentation)
            guard bytes.count == _MLKEMParameters.mlkem1024.publicKeyCount else { throw CryptoKitError.incorrectKeySize }
            guard _MLKEM.isValidPublicKey(bytes, _MLKEMParameters.mlkem1024) else { throw CryptoKitError.invalidParameter }
            self.bytes = bytes
        }

        init(_bytes: [UInt8]) { bytes = _bytes }

        public var rawRepresentation: Data { Data(bytes) }

        /// A fresh shared secret and the ciphertext that carries it.
        public func encapsulate() throws -> KEM.EncapsulationResult { _encapsulate(message: _MLKEM.randomBytes(32)) }

        /// The encapsulation of the 32-byte message (FIPS 203's internal function), for tests.
        package func _encapsulate(message: [UInt8]) -> KEM.EncapsulationResult {
            let result = _MLKEM.encapsulate(bytes, message, _MLKEMParameters.mlkem1024)
            return KEM.EncapsulationResult(sharedSecret: SymmetricKey(data: result.secret), encapsulated: Data(result.ciphertext))
        }
    }

    /// A key that decapsulates what its public key encapsulated, kept as its 64-byte seed.
    public struct PrivateKey: KEMPrivateKey, Sendable {
        let seed: [UInt8]
        let expanded: [UInt8]
        public let publicKey: PublicKey

        /// A new random key.
        public init() throws { try self.init(seedRepresentation: _MLKEM.randomBytes(64), publicKey: nil) }

        public static func generate() throws -> MLKEM1024.PrivateKey { try MLKEM1024.PrivateKey() }

        /// The key from its seed (d then z); a public key given must be the seed's.
        public init<D: Sequence>(seedRepresentation: D, publicKey: MLKEM1024.PublicKey?) throws where D.Element == UInt8 {
            let seed = Array(seedRepresentation)
            guard seed.count == 64 else { throw CryptoKitError.incorrectKeySize }
            let keys = _MLKEM.keyGen(Array(seed[0..<32]), Array(seed[32..<64]), _MLKEMParameters.mlkem1024)
            if let publicKey, publicKey.bytes != keys.ek { throw CryptoKitError.invalidParameter }
            self.seed = seed
            expanded = keys.dk
            self.publicKey = PublicKey(_bytes: keys.ek)
        }

        /// The key from its seed followed by the SHA3-256 hash of its public key, which must match.
        public init<D: Sequence>(integrityCheckedRepresentation: D) throws where D.Element == UInt8 {
            let bytes = Array(integrityCheckedRepresentation)
            guard bytes.count == 96 else { throw CryptoKitError.incorrectKeySize }
            try self.init(seedRepresentation: bytes[0..<64], publicKey: nil)
            guard _MLKEM.sha3_256(publicKey.bytes) == Array(bytes[64..<96]) else { throw CryptoKitError.invalidParameter }
        }

        /// The 64-byte seed: d then z.
        public var seedRepresentation: Data { Data(seed) }

        /// The seed followed by the SHA3-256 hash of the public key.
        public var integrityCheckedRepresentation: Data { Data(seed + _MLKEM.sha3_256(publicKey.bytes)) }

        /// The shared secret the ciphertext carries (the implicit-rejection secret for a tampered one).
        public func decapsulate(_ encapsulated: Data) throws -> SymmetricKey { try decapsulate(Array(encapsulated)) }

        public func decapsulate<D: Sequence>(_ encapsulated: D) throws -> SymmetricKey where D.Element == UInt8 {
            let ciphertext = Array(encapsulated)
            guard ciphertext.count == _MLKEMParameters.mlkem1024.ciphertextCount else { throw CryptoKitError.incorrectParameterSize }
            return SymmetricKey(data: _MLKEM.decapsulate(expanded, ciphertext, _MLKEMParameters.mlkem1024))
        }
    }
}
