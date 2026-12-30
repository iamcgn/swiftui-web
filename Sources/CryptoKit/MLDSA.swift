// ML-DSA (FIPS 204), as iOS 26's CryptoKit names it: MLDSA65 and MLDSA87 keys, which sign
// data, with an optional context of up to 255 bytes, and check signatures. A private key is
// kept as its 32-byte seed and expanded on use. Signing is hedged, as FIPS 204 recommends and
// Apple's is: fresh randomness goes into every signature, so signing the same data twice gives
// two different valid signatures. Arithmetic over Z_8380417 with the number-theoretic transform
// in 64-bit integers; it is not constant-time. The answers match FIPS 204's internal functions
// for a fixed seed (CryptoKitMLDSATests).

/// One ML-DSA parameter set.
struct _MLDSAParameters: Sendable {
    let k: Int, l: Int, eta: Int, tau: Int, omega: Int, challengeCount: Int
    let gamma1: Int64 = 1 << 19
    let gamma2: Int64 = (8_380_417 - 1) / 32
    var beta: Int64 { Int64(tau * eta) }
    var etaBits: Int { eta == 2 ? 3 : 4 }
    var publicKeyCount: Int { 32 + 320 * k }
    var signatureCount: Int { challengeCount + 640 * l + omega + k }
    static let mldsa65 = _MLDSAParameters(k: 6, l: 5, eta: 4, tau: 49, omega: 55, challengeCount: 48)
    static let mldsa87 = _MLDSAParameters(k: 8, l: 7, eta: 2, tau: 60, omega: 75, challengeCount: 64)
}

/// FIPS 204's algorithms over polynomials of 256 coefficients modulo 8380417.
enum _MLDSA {
    typealias Poly = [Int64]
    static let q: Int64 = 8_380_417

    static func bitReversed8(_ x: Int) -> Int {
        var result = 0
        for bit in 0..<8 where x & (1 << bit) != 0 { result |= 1 << (7 - bit) }
        return result
    }
    /// 1753 to the bit-reversed powers.
    static let zetas: [Int64] = (0..<256).map { i in
        var result: Int64 = 1
        for _ in 0..<bitReversed8(i) { result = result * 1753 % 8_380_417 }
        return result
    }

    @inline(__always) static func reduce(_ x: Int64) -> Int64 {
        let r = x % q
        return r < 0 ? r + q : r
    }

    /// `r` modulo `alpha`, in (-alpha/2, alpha/2].
    @inline(__always) static func centered(_ r: Int64, _ alpha: Int64) -> Int64 {
        var x = r % alpha
        if x < 0 { x += alpha }
        return x > alpha / 2 ? x - alpha : x
    }

    static func ntt(_ input: Poly) -> Poly {
        var w = input
        var m = 0
        var length = 128
        while length >= 1 {
            var start = 0
            while start < 256 {
                m += 1
                let zeta = zetas[m]
                for j in start..<(start + length) {
                    let t = zeta * w[j + length] % q
                    w[j + length] = reduce(w[j] - t)
                    w[j] = reduce(w[j] + t)
                }
                start += 2 * length
            }
            length /= 2
        }
        return w
    }

    static func inverseNTT(_ input: Poly) -> Poly {
        var w = input
        var m = 256
        var length = 1
        while length < 256 {
            var start = 0
            while start < 256 {
                m -= 1
                let zeta = q - zetas[m]
                for j in start..<(start + length) {
                    let t = w[j]
                    w[j] = reduce(t + w[j + length])
                    w[j + length] = zeta * reduce(t - w[j + length]) % q
                }
                start += 2 * length
            }
            length *= 2
        }
        return w.map { $0 * 8_347_681 % q }
    }

    static func multiply(_ a: Poly, _ b: Poly) -> Poly { (0..<256).map { a[$0] * b[$0] % q } }
    static func add(_ a: Poly, _ b: Poly) -> Poly { (0..<256).map { reduce(a[$0] + b[$0]) } }
    static func subtract(_ a: Poly, _ b: Poly) -> Poly { (0..<256).map { reduce(a[$0] - b[$0]) } }
    static let zero = Poly(repeating: 0, count: 256)

    static func shake128(_ bytes: [UInt8], _ count: Int) -> [UInt8] { _MLKEM.shake128(bytes, count) }
    static func shake256(_ bytes: [UInt8], _ count: Int) -> [UInt8] { _MLKEM.shake256(bytes, count) }

    /// A uniform polynomial in the transform's domain (RejNTTPoly).
    static func uniform(_ seed: [UInt8]) -> Poly {
        var count = 840
        while true {
            let stream = shake128(seed, count)
            var a: Poly = []
            a.reserveCapacity(256)
            var i = 0
            while a.count < 256, i + 3 <= stream.count {
                let value = Int64(stream[i]) | Int64(stream[i + 1]) << 8 | Int64(stream[i + 2] & 0x7F) << 16
                if value < q { a.append(value) }
                i += 3
            }
            if a.count == 256 { return a }
            count *= 2
        }
    }

    /// A polynomial with coefficients in [-eta, eta] (RejBoundedPoly).
    static func bounded(_ seed: [UInt8], eta: Int) -> Poly {
        var count = 272
        while true {
            let stream = shake256(seed, count)
            var a: Poly = []
            a.reserveCapacity(256)
            outer: for byte in stream {
                for half in [Int(byte & 15), Int(byte >> 4)] {
                    if a.count == 256 { break outer }
                    if eta == 2, half < 15 { a.append(reduce(Int64(2 - half % 5))) }
                    if eta == 4, half < 9 { a.append(reduce(Int64(4 - half))) }
                }
            }
            if a.count == 256 { return a }
            count *= 2
        }
    }

    /// The challenge: tau coefficients of plus or minus one (SampleInBall).
    static func challenge(_ seed: [UInt8], tau: Int) -> Poly {
        var count = 136
        while true {
            let stream = shake256(seed, count)
            var signs: UInt64 = 0
            for i in 0..<8 { signs |= UInt64(stream[i]) << (8 * UInt64(i)) }
            var c = zero
            var position = 8
            var complete = true
            for i in (256 - tau)..<256 {
                var j = 256
                while position < stream.count {
                    j = Int(stream[position])
                    position += 1
                    if j <= i { break }
                }
                if j > i { complete = false; break }
                c[i] = c[j]
                c[j] = (signs >> UInt64(i + tau - 256)) & 1 == 1 ? q - 1 : 1
            }
            if complete { return c }
            count *= 2
        }
    }

    static func pack(_ values: Poly, _ bits: Int) -> [UInt8] {
        var out = [UInt8](repeating: 0, count: 32 * bits)
        var index = 0
        for value in values {
            for bit in 0..<bits {
                if (value >> Int64(bit)) & 1 == 1 { out[index >> 3] |= 1 << UInt8(index & 7) }
                index += 1
            }
        }
        return out
    }

    static func unpack(_ bytes: ArraySlice<UInt8>, _ bits: Int) -> Poly {
        let base = bytes.startIndex
        return (0..<256).map { i in
            var value: Int64 = 0
            for bit in 0..<bits {
                let index = i * bits + bit
                value |= Int64((bytes[base + (index >> 3)] >> UInt8(index & 7)) & 1) << Int64(bit)
            }
            return value
        }
    }

    /// High and low parts of r for the rounding range 2 gamma2 (Decompose).
    static func decompose(_ r: Int64, _ gamma2: Int64) -> (high: Int64, low: Int64) {
        let rPlus = reduce(r)
        let low = centered(rPlus, 2 * gamma2)
        if rPlus - low == q - 1 { return (0, low - 1) }
        return ((rPlus - low) / (2 * gamma2), low)
    }

    static func infinityNorm(_ p: Poly) -> Int64 { p.reduce(0) { max($0, abs(centered($1, q))) } }

    static func expandA(_ rho: [UInt8], _ p: _MLDSAParameters) -> [[Poly]] {
        (0..<p.k).map { i in (0..<p.l).map { j in uniform(rho + [UInt8(j), UInt8(i)]) } }
    }

    static func matrixTimes(_ a: [[Poly]], _ v: [Poly]) -> [Poly] {
        a.map { row in inverseNTT(zip(row, v).reduce(zero) { add($0, multiply($1.0, $1.1)) }) }
    }

    static func encodeW1(_ w1: [Poly]) -> [UInt8] { w1.flatMap { pack($0, 4) } }

    static func twoBytes(_ value: Int) -> [UInt8] { [UInt8(value & 0xFF), UInt8(value >> 8)] }

    /// ML-DSA.KeyGen_internal: the public key and the expanded private key from the seed.
    static func keyGen(_ seed: [UInt8], _ p: _MLDSAParameters) -> (pk: [UInt8], sk: [UInt8]) {
        let expanded = shake256(seed + [UInt8(p.k), UInt8(p.l)], 128)
        let rho = Array(expanded[0..<32]), rhoPrime = Array(expanded[32..<96]), key = Array(expanded[96..<128])
        let a = expandA(rho, p)
        let s1 = (0..<p.l).map { bounded(rhoPrime + twoBytes($0), eta: p.eta) }
        let s2 = (0..<p.k).map { bounded(rhoPrime + twoBytes($0 + p.l), eta: p.eta) }
        let t = zip(matrixTimes(a, s1.map(ntt)), s2).map { add($0.0, $0.1) }
        // Power2Round: t = t1 2^13 + t0.
        let t0 = t.map { $0.map { centered($0, 1 << 13) } }
        let t1 = zip(t, t0).map { pair in (0..<256).map { (pair.0[$0] - pair.1[$0]) >> 13 } }
        let pk = rho + t1.flatMap { pack($0, 10) }
        let tr = shake256(pk, 64)
        let eta = Int64(p.eta)
        var sk = rho + key + tr
        for poly in s1 + s2 { sk += pack(poly.map { eta - centered($0, q) }, p.etaBits) }
        for poly in t0 { sk += pack(poly.map { 4096 - $0 }, 13) }
        return (pk, sk)
    }

    /// ML-DSA.Sign_internal: the signature of the formatted message with the randomness.
    static func sign(_ sk: [UInt8], _ message: [UInt8], _ randomness: [UInt8], _ p: _MLDSAParameters) -> [UInt8] {
        let rho = Array(sk[0..<32]), key = Array(sk[32..<64]), tr = Array(sk[64..<128])
        var offset = 128
        func next(_ count: Int, _ bits: Int, _ map: (Int64) -> Int64) -> [Poly] {
            (0..<count).map { _ in
                defer { offset += 32 * bits }
                return unpack(sk[offset..<(offset + 32 * bits)], bits).map(map)
            }
        }
        let eta = Int64(p.eta)
        let s1 = next(p.l, p.etaBits) { reduce(eta - $0) }.map(ntt)
        let s2 = next(p.k, p.etaBits) { reduce(eta - $0) }.map(ntt)
        let t0 = next(p.k, 13) { reduce(4096 - $0) }.map(ntt)
        let a = expandA(rho, p)
        let mu = shake256(tr + message, 64)
        let rhoPrime = shake256(key + randomness + mu, 64)
        var kappa = 0
        while true {
            let y = (0..<p.l).map { r in unpack(shake256(rhoPrime + twoBytes(kappa + r), 640)[...], 20).map { reduce(p.gamma1 - $0) } }
            kappa += p.l
            let w = matrixTimes(a, y.map(ntt))
            let w1 = w.map { $0.map { decompose($0, p.gamma2).high } }
            let challengeSeed = shake256(mu + encodeW1(w1), p.challengeCount)
            let c = ntt(challenge(challengeSeed, tau: p.tau))
            let z = zip(y, s1).map { add($0.0, inverseNTT(multiply(c, $0.1))) }
            guard z.allSatisfy({ infinityNorm($0) < p.gamma1 - p.beta }) else { continue }
            let r = zip(w, s2).map { subtract($0.0, inverseNTT(multiply(c, $0.1))) }
            guard r.allSatisfy({ $0.allSatisfy { abs(decompose($0, p.gamma2).low) < p.gamma2 - p.beta } }) else { continue }
            let ct0 = t0.map { inverseNTT(multiply(c, $0)) }
            guard ct0.allSatisfy({ infinityNorm($0) < p.gamma2 }) else { continue }
            // MakeHint(-ct0, r + ct0): whether adding -ct0 changes the high part.
            let hints = zip(r, ct0).map { pair in
                (0..<256).map { j -> Bool in
                    let sum = reduce(pair.0[j] + pair.1[j])
                    return decompose(sum, p.gamma2).high != decompose(pair.0[j], p.gamma2).high
                }
            }
            guard hints.reduce(0, { $0 + $1.filter { $0 }.count }) <= p.omega else { continue }
            var hintBytes = [UInt8](repeating: 0, count: p.omega + p.k)
            var index = 0
            for (i, row) in hints.enumerated() {
                for (j, set) in row.enumerated() where set {
                    hintBytes[index] = UInt8(j)
                    index += 1
                }
                hintBytes[p.omega + i] = UInt8(index)
            }
            var signature = challengeSeed
            for poly in z { signature += pack(poly.map { p.gamma1 - centered($0, q) }, 20) }
            return signature + hintBytes
        }
    }

    /// The hints a signature carries, or nil when they are malformed (HintBitUnpack).
    static func unpackHints(_ bytes: ArraySlice<UInt8>, _ p: _MLDSAParameters) -> [[Bool]]? {
        let base = bytes.startIndex
        var hints = [[Bool]](repeating: [Bool](repeating: false, count: 256), count: p.k)
        var index = 0
        for i in 0..<p.k {
            let end = Int(bytes[base + p.omega + i])
            guard end >= index, end <= p.omega else { return nil }
            let first = index
            while index < end {
                let position = Int(bytes[base + index])
                if index > first, Int(bytes[base + index - 1]) >= position { return nil }
                hints[i][position] = true
                index += 1
            }
        }
        for i in index..<p.omega where bytes[base + i] != 0 { return nil }
        return hints
    }

    /// ML-DSA.Verify_internal.
    static func verify(_ pk: [UInt8], _ message: [UInt8], _ signature: [UInt8], _ p: _MLDSAParameters) -> Bool {
        guard pk.count == p.publicKeyCount, signature.count == p.signatureCount else { return false }
        let rho = Array(pk[0..<32])
        let t1 = (0..<p.k).map { unpack(pk[(32 + 320 * $0)..<(32 + 320 * $0 + 320)], 10) }
        let challengeSeed = Array(signature[0..<p.challengeCount])
        let z = (0..<p.l).map { i -> Poly in
            let start = p.challengeCount + 640 * i
            return unpack(signature[start..<(start + 640)], 20).map { reduce(p.gamma1 - $0) }
        }
        guard let hints = unpackHints(signature[(p.challengeCount + 640 * p.l)...], p) else { return false }
        guard z.allSatisfy({ infinityNorm($0) < p.gamma1 - p.beta }) else { return false }
        let a = expandA(rho, p)
        let mu = shake256(shake256(pk, 64) + message, 64)
        let c = ntt(challenge(challengeSeed, tau: p.tau))
        let zHat = z.map(ntt)
        let approximate = (0..<p.k).map { i in
            let az = zip(a[i], zHat).reduce(zero) { add($0, multiply($1.0, $1.1)) }
            let ct1 = multiply(c, ntt(t1[i].map { $0 << 13 % q }))
            return inverseNTT(subtract(az, ct1))
        }
        // UseHint over the 16 high parts.
        let w1 = (0..<p.k).map { i in
            (0..<256).map { j -> Int64 in
                let (high, low) = decompose(approximate[i][j], p.gamma2)
                guard hints[i][j] else { return high }
                return low > 0 ? (high + 1) % 16 : (high + 15) % 16
            }
        }
        return _constantTimeEqual(shake256(mu + encodeW1(w1), p.challengeCount), challengeSeed)
    }

    /// The formatted message M' for pure ML-DSA: a zero byte, the context's length, the context, the data.
    static func formatted(_ data: [UInt8], context: [UInt8]) throws -> [UInt8] {
        guard context.count <= 255 else { throw CryptoKitError.incorrectParameterSize }
        return [0, UInt8(context.count)] + context + data
    }
}

/// ML-DSA-65.
public enum MLDSA65 {
    /// A key that checks signatures.
    public struct PublicKey: Sendable, Equatable {
        let bytes: [UInt8]

        public init<D: Sequence>(rawRepresentation: D) throws where D.Element == UInt8 {
            let bytes = Array(rawRepresentation)
            guard bytes.count == _MLDSAParameters.mldsa65.publicKeyCount else { throw CryptoKitError.incorrectKeySize }
            self.bytes = bytes
        }

        init(_bytes: [UInt8]) { bytes = _bytes }

        public var rawRepresentation: Data { Data(bytes) }

        /// Whether the signature is the key's signature of the data with an empty context.
        public func isValidSignature<S: Sequence, D: Sequence>(_ signature: S, for data: D) -> Bool
        where S.Element == UInt8, D.Element == UInt8 {
            isValidSignature(signature, for: data, context: [UInt8]())
        }

        /// Whether the signature is the key's signature of the data with the context.
        public func isValidSignature<S: Sequence, D: Sequence, C: Sequence>(_ signature: S, for data: D, context: C) -> Bool
        where S.Element == UInt8, D.Element == UInt8, C.Element == UInt8 {
            guard let message = try? _MLDSA.formatted(Array(data), context: Array(context)) else { return false }
            return _MLDSA.verify(bytes, message, Array(signature), _MLDSAParameters.mldsa65)
        }
    }

    /// A key that signs, kept as its 32-byte seed.
    public struct PrivateKey: Sendable {
        let seed: [UInt8]
        let expanded: [UInt8]
        public let publicKey: PublicKey

        /// A new random key.
        public init() throws { try self.init(seedRepresentation: _MLKEM.randomBytes(32), publicKey: nil) }

        /// The key from its seed; a public key given must be the seed's.
        public init<D: Sequence>(seedRepresentation: D, publicKey: MLDSA65.PublicKey?) throws where D.Element == UInt8 {
            let seed = Array(seedRepresentation)
            guard seed.count == 32 else { throw CryptoKitError.incorrectKeySize }
            let keys = _MLDSA.keyGen(seed, _MLDSAParameters.mldsa65)
            if let publicKey, publicKey.bytes != keys.pk { throw CryptoKitError.invalidParameter }
            self.seed = seed
            expanded = keys.sk
            self.publicKey = PublicKey(_bytes: keys.pk)
        }

        /// The key from its seed followed by the SHA3-256 hash of its public key, which must match.
        public init<D: Sequence>(integrityCheckedRepresentation: D) throws where D.Element == UInt8 {
            let bytes = Array(integrityCheckedRepresentation)
            guard bytes.count == 64 else { throw CryptoKitError.incorrectKeySize }
            try self.init(seedRepresentation: bytes[0..<32], publicKey: nil)
            guard _MLKEM.sha3_256(publicKey.bytes) == Array(bytes[32..<64]) else { throw CryptoKitError.invalidParameter }
        }

        /// The 32-byte seed.
        public var seedRepresentation: Data { Data(seed) }

        /// The seed followed by the SHA3-256 hash of the public key.
        public var integrityCheckedRepresentation: Data { Data(seed + _MLKEM.sha3_256(publicKey.bytes)) }

        /// A signature of the data with an empty context, hedged with fresh randomness.
        public func signature<D: Sequence>(for data: D) throws -> Data where D.Element == UInt8 {
            try signature(for: data, context: [UInt8]())
        }

        /// A signature of the data with the context (at most 255 bytes), hedged with fresh randomness.
        public func signature<D: Sequence, C: Sequence>(for data: D, context: C) throws -> Data where D.Element == UInt8, C.Element == UInt8 {
            try _signature(for: Array(data), context: Array(context), randomness: _MLKEM.randomBytes(32))
        }

        /// The signature with the given 32 bytes of randomness (all zeros: FIPS 204's deterministic variant), for tests.
        package func _signature(for data: [UInt8], context: [UInt8], randomness: [UInt8]) throws -> Data {
            Data(_MLDSA.sign(expanded, try _MLDSA.formatted(data, context: context), randomness, _MLDSAParameters.mldsa65))
        }
    }
}

/// ML-DSA-87.
public enum MLDSA87 {
    /// A key that checks signatures.
    public struct PublicKey: Sendable, Equatable {
        let bytes: [UInt8]

        public init<D: Sequence>(rawRepresentation: D) throws where D.Element == UInt8 {
            let bytes = Array(rawRepresentation)
            guard bytes.count == _MLDSAParameters.mldsa87.publicKeyCount else { throw CryptoKitError.incorrectKeySize }
            self.bytes = bytes
        }

        init(_bytes: [UInt8]) { bytes = _bytes }

        public var rawRepresentation: Data { Data(bytes) }

        /// Whether the signature is the key's signature of the data with an empty context.
        public func isValidSignature<S: Sequence, D: Sequence>(_ signature: S, for data: D) -> Bool
        where S.Element == UInt8, D.Element == UInt8 {
            isValidSignature(signature, for: data, context: [UInt8]())
        }

        /// Whether the signature is the key's signature of the data with the context.
        public func isValidSignature<S: Sequence, D: Sequence, C: Sequence>(_ signature: S, for data: D, context: C) -> Bool
        where S.Element == UInt8, D.Element == UInt8, C.Element == UInt8 {
            guard let message = try? _MLDSA.formatted(Array(data), context: Array(context)) else { return false }
            return _MLDSA.verify(bytes, message, Array(signature), _MLDSAParameters.mldsa87)
        }
    }

    /// A key that signs, kept as its 32-byte seed.
    public struct PrivateKey: Sendable {
        let seed: [UInt8]
        let expanded: [UInt8]
        public let publicKey: PublicKey

        /// A new random key.
        public init() throws { try self.init(seedRepresentation: _MLKEM.randomBytes(32), publicKey: nil) }

        /// The key from its seed; a public key given must be the seed's.
        public init<D: Sequence>(seedRepresentation: D, publicKey: MLDSA87.PublicKey?) throws where D.Element == UInt8 {
            let seed = Array(seedRepresentation)
            guard seed.count == 32 else { throw CryptoKitError.incorrectKeySize }
            let keys = _MLDSA.keyGen(seed, _MLDSAParameters.mldsa87)
            if let publicKey, publicKey.bytes != keys.pk { throw CryptoKitError.invalidParameter }
            self.seed = seed
            expanded = keys.sk
            self.publicKey = PublicKey(_bytes: keys.pk)
        }

        /// The key from its seed followed by the SHA3-256 hash of its public key, which must match.
        public init<D: Sequence>(integrityCheckedRepresentation: D) throws where D.Element == UInt8 {
            let bytes = Array(integrityCheckedRepresentation)
            guard bytes.count == 64 else { throw CryptoKitError.incorrectKeySize }
            try self.init(seedRepresentation: bytes[0..<32], publicKey: nil)
            guard _MLKEM.sha3_256(publicKey.bytes) == Array(bytes[32..<64]) else { throw CryptoKitError.invalidParameter }
        }

        /// The 32-byte seed.
        public var seedRepresentation: Data { Data(seed) }

        /// The seed followed by the SHA3-256 hash of the public key.
        public var integrityCheckedRepresentation: Data { Data(seed + _MLKEM.sha3_256(publicKey.bytes)) }

        /// A signature of the data with an empty context, hedged with fresh randomness.
        public func signature<D: Sequence>(for data: D) throws -> Data where D.Element == UInt8 {
            try signature(for: data, context: [UInt8]())
        }

        /// A signature of the data with the context (at most 255 bytes), hedged with fresh randomness.
        public func signature<D: Sequence, C: Sequence>(for data: D, context: C) throws -> Data where D.Element == UInt8, C.Element == UInt8 {
            try _signature(for: Array(data), context: Array(context), randomness: _MLKEM.randomBytes(32))
        }

        /// The signature with the given 32 bytes of randomness (all zeros: FIPS 204's deterministic variant), for tests.
        package func _signature(for data: [UInt8], context: [UInt8], randomness: [UInt8]) throws -> Data {
            Data(_MLDSA.sign(expanded, try _MLDSA.formatted(data, context: context), randomness, _MLDSAParameters.mldsa87))
        }
    }
}
