// The arithmetic of the larger NIST curves, P-384 and P-521: numbers of any width modulo an odd
// number in Montgomery form (CIOS over 64-bit limbs), short Weierstrass points with a = -3 in
// Jacobian coordinates, and ECDSA. It is generic where P-256's is unrolled, so it is slower, and
// like P-256's it isn't constant-time: it suits keys an app keeps for itself.

/// Arithmetic modulo an odd number m below 2^(64k), on k little-endian limbs.
struct _Modulus: Sendable {
    typealias Limbs = [UInt64]
    let m: Limbs
    let k: Int
    /// -m⁻¹ mod 2^64.
    let mInverse: UInt64
    /// 2^(64k) mod m: 1 in Montgomery form.
    let one: Limbs
    /// 2^(128k) mod m, which takes a number into Montgomery form.
    let r2: Limbs
    let mMinus2: Limbs
    var zero: Limbs { Limbs(repeating: 0, count: k) }

    init(_ m: Limbs) {
        self.m = m
        k = m.count
        var inverse: UInt64 = 1  // Newton's iteration doubles the correct low bits each step.
        for _ in 0..<6 { inverse = inverse &* (2 &- m[0] &* inverse) }
        mInverse = 0 &- inverse
        var x = Limbs(repeating: 0, count: m.count)
        x[0] = 1
        func double(_ a: Limbs) -> Limbs {
            let (sum, carry) = _Modulus.addLimbs(a, a)
            return carry || !_Modulus.isLess(sum, m) ? _Modulus.subtractLimbs(sum, m).0 : sum
        }
        if !_Modulus.isLess(x, m) { x = _Modulus.subtractLimbs(x, m).0 }
        for _ in 0..<(64 * m.count) { x = double(x) }
        one = x
        for _ in 0..<(64 * m.count) { x = double(x) }
        r2 = x
        var two = Limbs(repeating: 0, count: m.count)
        two[0] = 2
        mMinus2 = _Modulus.subtractLimbs(m, two).0
    }

    static func isLess(_ a: Limbs, _ b: Limbs) -> Bool {
        for i in stride(from: a.count - 1, through: 0, by: -1) where a[i] != b[i] { return a[i] < b[i] }
        return false
    }

    static func addLimbs(_ a: Limbs, _ b: Limbs) -> (Limbs, Bool) {
        var out = a
        var carry = false
        for i in 0..<a.count {
            let (s1, o1) = a[i].addingReportingOverflow(b[i])
            let (s2, o2) = s1.addingReportingOverflow(carry ? 1 : 0)
            out[i] = s2
            carry = o1 || o2
        }
        return (out, carry)
    }

    static func subtractLimbs(_ a: Limbs, _ b: Limbs) -> (Limbs, Bool) {
        var out = a
        var borrow = false
        for i in 0..<a.count {
            let (d1, o1) = a[i].subtractingReportingOverflow(b[i])
            let (d2, o2) = d1.subtractingReportingOverflow(borrow ? 1 : 0)
            out[i] = d2
            borrow = o1 || o2
        }
        return (out, borrow)
    }

    func add(_ a: Limbs, _ b: Limbs) -> Limbs {
        let (sum, carry) = _Modulus.addLimbs(a, b)
        return carry || !_Modulus.isLess(sum, m) ? _Modulus.subtractLimbs(sum, m).0 : sum
    }

    func subtract(_ a: Limbs, _ b: Limbs) -> Limbs {
        let (difference, borrow) = _Modulus.subtractLimbs(a, b)
        return borrow ? _Modulus.addLimbs(difference, m).0 : difference
    }

    /// A number below 2m reduced mod m.
    func reduce(_ a: Limbs) -> Limbs { _Modulus.isLess(a, m) ? a : _Modulus.subtractLimbs(a, m).0 }

    /// The Montgomery product a·b·2^(-64k) mod m.
    func multiply(_ a: Limbs, _ b: Limbs) -> Limbs {
        var t = Limbs(repeating: 0, count: k + 2)
        for i in 0..<k {
            var carry: UInt64 = 0
            for j in 0..<k { (carry, t[j]) = _P256.multiplyAdd(t[j], a[j], b[i], carry) }
            let (s1, o1) = t[k].addingReportingOverflow(carry)
            t[k] = s1
            t[k + 1] = o1 ? 1 : 0
            let q = t[0] &* mInverse
            carry = _P256.multiplyAdd(t[0], q, m[0], 0).0
            for j in 1..<k { (carry, t[j - 1]) = _P256.multiplyAdd(t[j], q, m[j], carry) }
            let (s2, o2) = t[k].addingReportingOverflow(carry)
            t[k - 1] = s2
            t[k] = t[k + 1] &+ (o2 ? 1 : 0)
        }
        let result = Array(t[0..<k])
        return t[k] != 0 || !_Modulus.isLess(result, m) ? _Modulus.subtractLimbs(result, m).0 : result
    }

    func toMontgomery(_ a: Limbs) -> Limbs { multiply(a, r2) }

    func fromMontgomery(_ a: Limbs) -> Limbs {
        var unit = zero
        unit[0] = 1
        return multiply(a, unit)
    }

    /// a to the power of the exponent, in and out of Montgomery form as a is.
    func power(_ a: Limbs, _ exponent: Limbs) -> Limbs {
        var result = one
        for bit in stride(from: 64 * k - 1, through: 0, by: -1) {
            result = multiply(result, result)
            if (exponent[bit / 64] >> UInt64(bit % 64)) & 1 == 1 { result = multiply(result, a) }
        }
        return result
    }

    /// The inverse of a nonzero number (Fermat: a^(m-2)), in Montgomery form as a is.
    func inverse(_ a: Limbs) -> Limbs { power(a, mMinus2) }
}

/// A NIST prime curve y² = x³ - 3x + b over the field of p, with a generator of prime order n.
struct _PrimeCurve: Sendable {
    typealias Limbs = [UInt64]
    struct Point {
        var x: Limbs
        var y: Limbs
        var z: Limbs  // zero for the point at infinity
    }

    let field: _Modulus
    let order: _Modulus
    /// The width of a coordinate or scalar in bytes.
    let byteCount: Int
    /// The order's width in bits.
    let orderBits: Int
    let b: Limbs  // Montgomery form
    let generator: Point
    /// (p + 1) / 4: p is 3 mod 4, so a square's root is its power by this.
    let sqrtExponent: Limbs
    /// The curve's object identifier's contents, for DER.
    let oid: [UInt8]

    init(p: String, n: String, b: String, gx: String, gy: String, byteCount: Int, oid: [UInt8]) {
        let k = (byteCount + 7) / 8
        field = _Modulus(_PrimeCurve.limbs(hex: p, count: k))
        order = _Modulus(_PrimeCurve.limbs(hex: n, count: k))
        self.byteCount = byteCount
        let top = order.m.lastIndex { $0 != 0 }!
        orderBits = top * 64 + (64 - order.m[top].leadingZeroBitCount)
        self.b = field.toMontgomery(_PrimeCurve.limbs(hex: b, count: k))
        generator = Point(x: field.toMontgomery(_PrimeCurve.limbs(hex: gx, count: k)),
                          y: field.toMontgomery(_PrimeCurve.limbs(hex: gy, count: k)), z: field.one)
        var unit = Limbs(repeating: 0, count: k)
        unit[0] = 1
        var exponent = _Modulus.addLimbs(field.m, unit).0  // p < 2^(64k) - 1, so no carry
        for _ in 0..<2 {
            for i in 0..<k { exponent[i] = exponent[i] >> 1 | (i + 1 < k ? exponent[i + 1] << 63 : 0) }
        }
        sqrtExponent = exponent
        self.oid = oid
    }

    var infinity: Point { Point(x: field.zero, y: field.zero, z: field.zero) }

    // MARK: Bytes

    static func limbs(hex: String, count: Int) -> Limbs {
        var bytes: [UInt8] = []
        var digits = Array(hex.utf8)
        if digits.count % 2 == 1 { digits.insert(UInt8(ascii: "0"), at: 0) }
        func value(_ c: UInt8) -> UInt8 { c <= 57 ? c - 48 : (c | 0x20) - 87 }
        for i in stride(from: 0, to: digits.count, by: 2) { bytes.append(value(digits[i]) << 4 | value(digits[i + 1])) }
        return limbs(bytes, count: count)
    }

    /// Big-endian bytes as `count` limbs.
    static func limbs(_ bytes: [UInt8], count: Int) -> Limbs {
        var out = Limbs(repeating: 0, count: count)
        for (offset, byte) in bytes.reversed().enumerated() where offset < count * 8 {
            out[offset / 8] |= UInt64(byte) << UInt64((offset % 8) * 8)
        }
        return out
    }

    func limbs(_ bytes: [UInt8]) -> Limbs { _PrimeCurve.limbs(bytes, count: field.k) }

    /// Limbs as the curve's width of big-endian bytes.
    func bytes(_ limbs: Limbs) -> [UInt8] {
        (0..<byteCount).map { index in
            let offset = byteCount - 1 - index
            return UInt8(truncatingIfNeeded: limbs[offset / 8] >> UInt64((offset % 8) * 8))
        }
    }

    func isValidScalar(_ bytes: [UInt8]) -> Bool {
        guard bytes.count == byteCount else { return false }
        let scalar = limbs(bytes)
        return scalar != field.zero && _Modulus.isLess(scalar, order.m)
    }

    func randomScalar() -> [UInt8] {
        var random = SystemRandomNumberGenerator()
        let topBits = orderBits % 8
        var bytes: [UInt8]
        repeat {
            bytes = (0..<byteCount).map { _ in UInt8.random(in: .min ... .max, using: &random) }
            if topBits != 0 { bytes[0] &= UInt8((1 << topBits) - 1) }
        } while !isValidScalar(bytes)
        return bytes
    }

    // MARK: Field

    /// x³ - 3x + b, in Montgomery form.
    func curveRight(_ x: Limbs) -> Limbs {
        let cube = field.multiply(field.multiply(x, x), x)
        return field.add(field.subtract(cube, field.add(field.add(x, x), x)), b)
    }

    func isOnCurve(x: [UInt8], y: [UInt8]) -> Bool {
        guard x.count == byteCount, y.count == byteCount else { return false }
        let xl = limbs(x), yl = limbs(y)
        guard _Modulus.isLess(xl, field.m), _Modulus.isLess(yl, field.m) else { return false }
        let xm = field.toMontgomery(xl), ym = field.toMontgomery(yl)
        return field.multiply(ym, ym) == curveRight(xm)
    }

    /// The y coordinate of the point with this x and y's parity, if there is one.
    func y(forX x: [UInt8], odd: Bool) -> [UInt8]? {
        let xl = limbs(x)
        guard _Modulus.isLess(xl, field.m) else { return nil }
        let right = curveRight(field.toMontgomery(xl))
        let root = field.power(right, sqrtExponent)
        guard field.multiply(root, root) == right else { return nil }
        var y = field.fromMontgomery(root)
        if (y[0] & 1 == 1) != odd, y != field.zero { y = _Modulus.subtractLimbs(field.m, y).0 }
        return bytes(y)
    }

    /// The smaller of y and p - y, for a key's compact form.
    func compactY(_ y: [UInt8]) -> [UInt8] {
        let other = bytes(_Modulus.subtractLimbs(field.m, limbs(y)).0)
        return other.lexicographicallyPrecedes(y) ? other : y
    }

    // MARK: Points

    func point(x: [UInt8], y: [UInt8]) -> Point {
        Point(x: field.toMontgomery(limbs(x)), y: field.toMontgomery(limbs(y)), z: field.one)
    }

    func doublePoint(_ point: Point) -> Point {
        let f = field
        if point.z == f.zero { return point }
        let delta = f.multiply(point.z, point.z)
        let gamma = f.multiply(point.y, point.y)
        let beta = f.multiply(point.x, gamma)
        let t = f.multiply(f.subtract(point.x, delta), f.add(point.x, delta))
        let alpha = f.add(f.add(t, t), t)
        let beta4 = f.add(f.add(beta, beta), f.add(beta, beta))
        let x3 = f.subtract(f.multiply(alpha, alpha), f.add(beta4, beta4))
        let yz = f.add(point.y, point.z)
        let z3 = f.subtract(f.subtract(f.multiply(yz, yz), gamma), delta)
        let gamma2 = f.multiply(gamma, gamma)
        let gamma2x2 = f.add(gamma2, gamma2)
        let gamma2x4 = f.add(gamma2x2, gamma2x2)
        let gamma8 = f.add(gamma2x4, gamma2x4)
        let y3 = f.subtract(f.multiply(alpha, f.subtract(beta4, x3)), gamma8)
        return Point(x: x3, y: y3, z: z3)
    }

    func addPoints(_ p1: Point, _ p2: Point) -> Point {
        let f = field
        if p1.z == f.zero { return p2 }
        if p2.z == f.zero { return p1 }
        let z1z1 = f.multiply(p1.z, p1.z), z2z2 = f.multiply(p2.z, p2.z)
        let u1 = f.multiply(p1.x, z2z2), u2 = f.multiply(p2.x, z1z1)
        let s1 = f.multiply(f.multiply(p1.y, p2.z), z2z2), s2 = f.multiply(f.multiply(p2.y, p1.z), z1z1)
        let h = f.subtract(u2, u1)
        let r = f.add(f.subtract(s2, s1), f.subtract(s2, s1))
        if h == f.zero { return r == f.zero ? doublePoint(p1) : infinity }
        let i = f.multiply(f.add(h, h), f.add(h, h))
        let j = f.multiply(h, i)
        let v = f.multiply(u1, i)
        let x3 = f.subtract(f.subtract(f.multiply(r, r), j), f.add(v, v))
        let s1j = f.multiply(s1, j)
        let y3 = f.subtract(f.multiply(r, f.subtract(v, x3)), f.add(s1j, s1j))
        let z12 = f.add(p1.z, p2.z)
        let z3 = f.multiply(f.subtract(f.subtract(f.multiply(z12, z12), z1z1), z2z2), h)
        return Point(x: x3, y: y3, z: z3)
    }

    /// The point times the big-endian scalar, by doubling and adding.
    func scalarMultiply(_ scalar: [UInt8], _ point: Point) -> Point {
        var result = infinity
        for byte in scalar {
            for bit in stride(from: 7, through: 0, by: -1) {
                result = doublePoint(result)
                if (byte >> UInt8(bit)) & 1 == 1 { result = addPoints(result, point) }
            }
        }
        return result
    }

    /// The point's coordinates as big-endian bytes; nil at infinity.
    func affine(_ point: Point) -> ([UInt8], [UInt8])? {
        if point.z == field.zero { return nil }
        let zInverse = field.inverse(point.z)
        let zInverse2 = field.multiply(zInverse, zInverse)
        let x = field.fromMontgomery(field.multiply(point.x, zInverse2))
        let y = field.fromMontgomery(field.multiply(point.y, field.multiply(zInverse2, zInverse)))
        return (bytes(x), bytes(y))
    }

    /// The public point of a valid scalar (never infinity, as the scalar is below the order).
    func publicPoint(_ scalar: [UInt8]) -> ([UInt8], [UInt8]) { affine(scalarMultiply(scalar, generator))! }

    // MARK: ECDSA

    /// The digest as an integer mod n: its leftmost bits, as many as the order has.
    func digestScalar(_ digest: [UInt8]) -> Limbs {
        var bytes = digest
        let width = (orderBits + 7) / 8
        if bytes.count > width { bytes = Array(bytes.prefix(width)) }
        var value = _PrimeCurve.limbs(bytes, count: field.k)
        let shift = bytes.count * 8 - orderBits
        if shift > 0 {
            for i in 0..<field.k {
                value[i] = value[i] >> UInt64(shift) | (i + 1 < field.k ? value[i + 1] << UInt64(64 - shift) : 0)
            }
        }
        return order.reduce(value)
    }

    /// r and s for the digest, with a random nonce.
    func sign(digest: [UInt8], scalar: [UInt8]) -> [UInt8] {
        let n = order
        let e = n.toMontgomery(digestScalar(digest))
        let d = n.toMontgomery(limbs(scalar))
        while true {
            let k = randomScalar()
            guard let point = affine(scalarMultiply(k, generator)) else { continue }
            let r = n.reduce(limbs(point.0))
            if r == n.zero { continue }
            let kInverse = n.inverse(n.toMontgomery(limbs(k)))
            let s = n.fromMontgomery(n.multiply(kInverse, n.add(e, n.multiply(n.toMontgomery(r), d))))
            if s == n.zero { continue }
            return bytes(r) + bytes(s)
        }
    }

    /// Whether r and s sign the digest for the public point (x, y).
    func verify(r rBytes: [UInt8], s sBytes: [UInt8], digest: [UInt8], x: [UInt8], y: [UInt8]) -> Bool {
        guard isValidScalar(rBytes), isValidScalar(sBytes) else { return false }
        let n = order
        let r = limbs(rBytes)
        let w = n.inverse(n.toMontgomery(limbs(sBytes)))
        let u1 = n.fromMontgomery(n.multiply(n.toMontgomery(digestScalar(digest)), w))
        let u2 = n.fromMontgomery(n.multiply(n.toMontgomery(r), w))
        let sum = addPoints(scalarMultiply(bytes(u1), generator), scalarMultiply(bytes(u2), point(x: x, y: y)))
        guard let result = affine(sum) else { return false }
        return n.reduce(limbs(result.0)) == r
    }

    static let p384 = _PrimeCurve(
        p: "FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFEFFFFFFFF0000000000000000FFFFFFFF",
        n: "FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFC7634D81F4372DDF581A0DB248B0A77AECEC196ACCC52973",
        b: "B3312FA7E23EE7E4988E056BE3F82D19181D9C6EFE8141120314088F5013875AC656398D8A2ED19D2A85C8EDD3EC2AEF",
        gx: "AA87CA22BE8B05378EB1C71EF320AD746E1D3B628BA79B9859F741E082542A385502F25DBF55296C3A545E3872760AB7",
        gy: "3617DE4A96262C6F5D9E98BF9292DC29F8F41DBD289A147CE9DA3113B5F0B8C00A60B1CE1D7E819D7A431D7C90EA0E5F",
        byteCount: 48, oid: [0x2B, 0x81, 0x04, 0x00, 0x22])

    static let p521 = _PrimeCurve(
        p: "01" + String(repeating: "FF", count: 65),
        n: "01FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFA51868783BF2F966B7FCC0148F709A5D03BB5C9B8899C47AEBB6FB71E91386409",
        b: "0051953EB9618E1C9A1F929A21A0B68540EEA2DA725B99B315F3B8B489918EF109E156193951EC7E937B1652C0BD3BB1BF073573DF883D2C34F1EF451FD46B503F00",
        gx: "00C6858E06B70404E9CD9E3ECB662395B4429C648139053FB521F828AF606B4D3DBAA14B5E77EFE75928FE1DC127A2FFA8DE3348B3C1856A429BF97E7E31C2E5BD66",
        gy: "011839296A789A3BC0045C8A5FB42C7D1BD998F54449579B446817AFBD17273E662C97EE72995EF42640C550B9013FAD0761353C7086A272C24088BE94769FD16650",
        byteCount: 66, oid: [0x2B, 0x81, 0x04, 0x00, 0x23])
}
