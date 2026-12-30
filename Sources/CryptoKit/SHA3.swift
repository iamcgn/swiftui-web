// SHA-3 (FIPS 202), as iOS 26's CryptoKit names it: SHA3_256, SHA3_384 and SHA3_512, each a
// Keccak-f[1600] sponge with the SHA-3 domain byte. Their block size is the sponge's rate, so
// HMAC over them matches other HMAC-SHA3 implementations.

/// The Keccak sponge the SHA-3 functions share: 25 lanes of state and the bytes not yet absorbed.
struct _Keccak: Sendable {
    var state = [UInt64](repeating: 0, count: 25)
    var pending: [UInt8] = []
    let rate: Int

    init(rate: Int) { self.rate = rate }

    mutating func absorb(_ bytes: UnsafeRawBufferPointer) {
        pending.append(contentsOf: bytes)
        var offset = 0
        while pending.count - offset >= rate {
            absorbBlock(pending[offset ..< offset + rate])
            offset += rate
        }
        if offset > 0 { pending.removeFirst(offset) }
    }

    mutating func absorbBlock(_ block: ArraySlice<UInt8>) {
        var index = block.startIndex
        for lane in 0 ..< rate / 8 {
            var word: UInt64 = 0
            for byte in 0 ..< 8 { word |= UInt64(block[index + byte]) << (8 * UInt64(byte)) }
            state[lane] ^= word
            index += 8
        }
        Self.permute(&state)
    }

    /// Pads with the domain bits (SHA-3's 0x06, or SHAKE's 0x1F) and squeezes out `count` bytes.
    func squeeze(_ count: Int, domain: UInt8 = 0x06) -> [UInt8] {
        var sponge = self
        var last = sponge.pending
        last.append(domain)
        while last.count < rate { last.append(0) }
        last[rate - 1] |= 0x80
        sponge.absorbBlock(last[...])
        var out: [UInt8] = []
        while true {
            for lane in 0 ..< rate / 8 {
                for byte in 0 ..< 8 {
                    out.append(UInt8(truncatingIfNeeded: sponge.state[lane] >> (8 * UInt64(byte))))
                    if out.count == count { return out }
                }
            }
            Self.permute(&sponge.state)
        }
    }

    static let roundConstants: [UInt64] = [
        0x0000000000000001, 0x0000000000008082, 0x800000000000808A, 0x8000000080008000,
        0x000000000000808B, 0x0000000080000001, 0x8000000080008081, 0x8000000000008009,
        0x000000000000008A, 0x0000000000000088, 0x0000000080008009, 0x000000008000000A,
        0x000000008000808B, 0x800000000000008B, 0x8000000000008089, 0x8000000000008003,
        0x8000000000008002, 0x8000000000000080, 0x000000000000800A, 0x800000008000000A,
        0x8000000080008081, 0x8000000000008080, 0x0000000080000001, 0x8000000080008008,
    ]
    static let rotations: [UInt64] = [
        0, 1, 62, 28, 27, 36, 44, 6, 55, 20, 3, 10, 43, 25, 39, 41, 45, 15, 21, 8, 18, 2, 61, 56, 14,
    ]

    static func rotl(_ value: UInt64, _ amount: UInt64) -> UInt64 {
        amount == 0 ? value : (value << amount) | (value >> (64 - amount))
    }

    /// Keccak-f[1600]: 24 rounds of theta, rho and pi, chi and iota over lanes indexed x + 5y.
    static func permute(_ a: inout [UInt64]) {
        var b = [UInt64](repeating: 0, count: 25)
        var c = [UInt64](repeating: 0, count: 5)
        for round in 0 ..< 24 {
            for x in 0 ..< 5 { c[x] = a[x] ^ a[x + 5] ^ a[x + 10] ^ a[x + 15] ^ a[x + 20] }
            for x in 0 ..< 5 {
                let d = c[(x + 4) % 5] ^ rotl(c[(x + 1) % 5], 1)
                for y in 0 ..< 5 { a[x + 5 * y] ^= d }
            }
            for x in 0 ..< 5 {
                for y in 0 ..< 5 {
                    b[y + 5 * ((2 * x + 3 * y) % 5)] = rotl(a[x + 5 * y], rotations[x + 5 * y])
                }
            }
            for x in 0 ..< 5 {
                for y in 0 ..< 5 {
                    a[x + 5 * y] = b[x + 5 * y] ^ (~b[(x + 1) % 5 + 5 * y] & b[(x + 2) % 5 + 5 * y])
                }
            }
            a[0] ^= roundConstants[round]
        }
    }
}

/// The SHA3-256 digest.
public struct SHA3_256Digest: _ByteDigest {
    public static var byteCount: Int { 32 }
    public static var _name: String { "SHA3-256" }
    public let _storage: _DigestBytes
    public init(_storage: _DigestBytes) { self._storage = _storage }
}

/// The SHA3-384 digest.
public struct SHA3_384Digest: _ByteDigest {
    public static var byteCount: Int { 48 }
    public static var _name: String { "SHA3-384" }
    public let _storage: _DigestBytes
    public init(_storage: _DigestBytes) { self._storage = _storage }
}

/// The SHA3-512 digest.
public struct SHA3_512Digest: _ByteDigest {
    public static var byteCount: Int { 64 }
    public static var _name: String { "SHA3-512" }
    public let _storage: _DigestBytes
    public init(_storage: _DigestBytes) { self._storage = _storage }
}

/// An implementation of Secure Hashing Algorithm 3 (SHA-3) hashing with a 256-bit digest.
public struct SHA3_256: HashFunction, Sendable {
    public typealias Digest = SHA3_256Digest
    public static var blockByteCount: Int { 136 }
    var sponge = _Keccak(rate: 136)
    public init() {}
    public mutating func update(bufferPointer: UnsafeRawBufferPointer) { sponge.absorb(bufferPointer) }
    public func finalize() -> SHA3_256Digest { SHA3_256Digest(_storage: _DigestBytes(bytes: sponge.squeeze(32))) }
}

/// An implementation of Secure Hashing Algorithm 3 (SHA-3) hashing with a 384-bit digest.
public struct SHA3_384: HashFunction, Sendable {
    public typealias Digest = SHA3_384Digest
    public static var blockByteCount: Int { 104 }
    var sponge = _Keccak(rate: 104)
    public init() {}
    public mutating func update(bufferPointer: UnsafeRawBufferPointer) { sponge.absorb(bufferPointer) }
    public func finalize() -> SHA3_384Digest { SHA3_384Digest(_storage: _DigestBytes(bytes: sponge.squeeze(48))) }
}

/// An implementation of Secure Hashing Algorithm 3 (SHA-3) hashing with a 512-bit digest.
public struct SHA3_512: HashFunction, Sendable {
    public typealias Digest = SHA3_512Digest
    public static var blockByteCount: Int { 72 }
    var sponge = _Keccak(rate: 72)
    public init() {}
    public mutating func update(bufferPointer: UnsafeRawBufferPointer) { sponge.absorb(bufferPointer) }
    public func finalize() -> SHA3_512Digest { SHA3_512Digest(_storage: _DigestBytes(bytes: sponge.squeeze(64))) }
}
