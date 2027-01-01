// simd's half-precision matrices (simd_half2x2 to simd_half4x4, iOS 18 and macOS 15), column-major
// like the float and double ones, with the same products, transposes, determinants, inverses,
// sums and free functions; made from the double matrices' text with Float16 for Double. Float16
// is missing on Intel Macs, as Apple's half types are there.
#if !(os(macOS) && arch(x86_64))

/// A 2x2 matrix of half-precision floats, stored as two columns.
public struct simd_half2x2: Sendable, Equatable, CustomStringConvertible {
    public var columns: (simd_half2, simd_half2)

    public init() { columns = (.zero, .zero) }
    public init(columns: (simd_half2, simd_half2)) { self.columns = columns }
    public init(_ c0: simd_half2, _ c1: simd_half2) { columns = (c0, c1) }
    public init(_ columns: [simd_half2]) { self.init(columns[0], columns[1]) }
    public init(diagonal d: simd_half2) { self.init(simd_half2(d.x, 0), simd_half2(0, d.y)) }
    public init(_ scalar: Float16) { self.init(diagonal: simd_half2(repeating: scalar)) }
    public init(rows: [simd_half2]) { self = simd_half2x2(rows).transpose }

    public subscript(column: Int) -> simd_half2 {
        get { column == 0 ? columns.0 : columns.1 }
        set { if column == 0 { columns.0 = newValue } else { columns.1 = newValue } }
    }

    public subscript(column: Int, row: Int) -> Float16 {
        get { self[column][row] }
        set { self[column][row] = newValue }
    }

    public var transpose: simd_half2x2 {
        simd_half2x2(simd_half2(columns.0.x, columns.1.x), simd_half2(columns.0.y, columns.1.y))
    }

    public var determinant: Float16 { columns.0.x * columns.1.y - columns.1.x * columns.0.y }

    /// The inverse (zero for a singular matrix).
    public var inverse: simd_half2x2 {
        let det = determinant
        guard det != 0 else { return simd_half2x2() }
        return simd_half2x2(simd_half2(columns.1.y, -columns.0.y) / det, simd_half2(-columns.1.x, columns.0.x) / det)
    }

    public static func == (l: simd_half2x2, r: simd_half2x2) -> Bool { l.columns.0 == r.columns.0 && l.columns.1 == r.columns.1 }

    public static func * (m: simd_half2x2, v: simd_half2) -> simd_half2 { m.columns.0 * v.x + m.columns.1 * v.y }
    public static func * (v: simd_half2, m: simd_half2x2) -> simd_half2 { m.transpose * v }
    public static func * (a: simd_half2x2, b: simd_half2x2) -> simd_half2x2 { simd_half2x2(a * b.columns.0, a * b.columns.1) }
    public static func * (s: Float16, m: simd_half2x2) -> simd_half2x2 { simd_half2x2(m.columns.0 * s, m.columns.1 * s) }
    public static func * (m: simd_half2x2, s: Float16) -> simd_half2x2 { s * m }
    public static func + (a: simd_half2x2, b: simd_half2x2) -> simd_half2x2 { simd_half2x2(a.columns.0 + b.columns.0, a.columns.1 + b.columns.1) }
    public static func - (a: simd_half2x2, b: simd_half2x2) -> simd_half2x2 { simd_half2x2(a.columns.0 - b.columns.0, a.columns.1 - b.columns.1) }
    public static func *= (a: inout simd_half2x2, b: simd_half2x2) { a = a * b }

    public var description: String { "simd_half2x2([\(columns.0), \(columns.1)])" }
}

/// A 3x3 matrix of half-precision floats, stored as three columns.
public struct simd_half3x3: Sendable, Equatable, CustomStringConvertible {
    public var columns: (simd_half3, simd_half3, simd_half3)

    public init() { columns = (.zero, .zero, .zero) }
    public init(columns: (simd_half3, simd_half3, simd_half3)) { self.columns = columns }
    public init(_ c0: simd_half3, _ c1: simd_half3, _ c2: simd_half3) { columns = (c0, c1, c2) }
    public init(_ columns: [simd_half3]) { self.init(columns[0], columns[1], columns[2]) }
    public init(diagonal d: simd_half3) { self.init(simd_half3(d.x, 0, 0), simd_half3(0, d.y, 0), simd_half3(0, 0, d.z)) }
    public init(_ scalar: Float16) { self.init(diagonal: simd_half3(repeating: scalar)) }
    public init(rows: [simd_half3]) { self = simd_half3x3(rows).transpose }

    public subscript(column: Int) -> simd_half3 {
        get {
            switch column { case 0: return columns.0; case 1: return columns.1; default: return columns.2 }
        }
        set {
            switch column { case 0: columns.0 = newValue; case 1: columns.1 = newValue; default: columns.2 = newValue }
        }
    }

    public subscript(column: Int, row: Int) -> Float16 {
        get { self[column][row] }
        set { self[column][row] = newValue }
    }

    public var transpose: simd_half3x3 {
        simd_half3x3(simd_half3(columns.0.x, columns.1.x, columns.2.x),
                       simd_half3(columns.0.y, columns.1.y, columns.2.y),
                       simd_half3(columns.0.z, columns.1.z, columns.2.z))
    }

    public var determinant: Float16 { simd_half3x3Determinant([columns.0, columns.1, columns.2]) }

    /// The inverse: the rows are the cross products of the other two columns over the
    /// determinant (zero for a singular matrix).
    public var inverse: simd_half3x3 {
        let (a, b, c) = columns
        let det = determinant
        guard det != 0 else { return simd_half3x3() }
        return simd_half3x3(rows: [simd_cross(b, c) / det, simd_cross(c, a) / det, simd_cross(a, b) / det])
    }

    public static func == (l: simd_half3x3, r: simd_half3x3) -> Bool {
        l.columns.0 == r.columns.0 && l.columns.1 == r.columns.1 && l.columns.2 == r.columns.2
    }

    public static func * (m: simd_half3x3, v: simd_half3) -> simd_half3 { m.columns.0 * v.x + m.columns.1 * v.y + m.columns.2 * v.z }
    public static func * (v: simd_half3, m: simd_half3x3) -> simd_half3 { m.transpose * v }
    public static func * (a: simd_half3x3, b: simd_half3x3) -> simd_half3x3 { simd_half3x3(a * b.columns.0, a * b.columns.1, a * b.columns.2) }
    public static func * (s: Float16, m: simd_half3x3) -> simd_half3x3 { simd_half3x3(m.columns.0 * s, m.columns.1 * s, m.columns.2 * s) }
    public static func * (m: simd_half3x3, s: Float16) -> simd_half3x3 { s * m }
    public static func + (a: simd_half3x3, b: simd_half3x3) -> simd_half3x3 { simd_half3x3(a.columns.0 + b.columns.0, a.columns.1 + b.columns.1, a.columns.2 + b.columns.2) }
    public static func - (a: simd_half3x3, b: simd_half3x3) -> simd_half3x3 { simd_half3x3(a.columns.0 - b.columns.0, a.columns.1 - b.columns.1, a.columns.2 - b.columns.2) }
    public static func *= (a: inout simd_half3x3, b: simd_half3x3) { a = a * b }

    public var description: String { "simd_half3x3([\(columns.0), \(columns.1), \(columns.2)])" }
}

/// A 4x4 matrix of half-precision floats, stored as four columns.
public struct simd_half4x4: Sendable, Equatable, CustomStringConvertible {
    public var columns: (simd_half4, simd_half4, simd_half4, simd_half4)

    public init() { columns = (.zero, .zero, .zero, .zero) }
    public init(columns: (simd_half4, simd_half4, simd_half4, simd_half4)) { self.columns = columns }
    public init(_ c0: simd_half4, _ c1: simd_half4, _ c2: simd_half4, _ c3: simd_half4) { columns = (c0, c1, c2, c3) }
    public init(_ columns: [simd_half4]) { self.init(columns[0], columns[1], columns[2], columns[3]) }
    public init(diagonal d: simd_half4) {
        self.init(simd_half4(d.x, 0, 0, 0), simd_half4(0, d.y, 0, 0), simd_half4(0, 0, d.z, 0), simd_half4(0, 0, 0, d.w))
    }
    public init(_ scalar: Float16) { self.init(diagonal: simd_half4(repeating: scalar)) }
    public init(rows: [simd_half4]) { self = simd_half4x4(rows).transpose }

    public subscript(column: Int) -> simd_half4 {
        get {
            switch column { case 0: return columns.0; case 1: return columns.1; case 2: return columns.2; default: return columns.3 }
        }
        set {
            switch column { case 0: columns.0 = newValue; case 1: columns.1 = newValue; case 2: columns.2 = newValue; default: columns.3 = newValue }
        }
    }

    public subscript(column: Int, row: Int) -> Float16 {
        get { self[column][row] }
        set { self[column][row] = newValue }
    }

    public var transpose: simd_half4x4 {
        var t = simd_half4x4()
        for c in 0..<4 { for r in 0..<4 { t[r, c] = self[c, r] } }
        return t
    }

    /// The determinant, by expanding along the first row.
    public var determinant: Float16 {
        var total: Float16 = 0
        for c in 0..<4 {
            let others = (0..<4).filter { $0 != c }
            let minor = simd_half3x3Determinant(others.map { simd_half3(self[$0, 1], self[$0, 2], self[$0, 3]) })
            total += (c % 2 == 0 ? 1 : -1) * self[c, 0] * minor
        }
        return total
    }

    /// The inverse by Gauss-Jordan elimination with partial pivoting (zero for a singular matrix).
    public var inverse: simd_half4x4 {
        // Rows of [self | identity], each eight wide.
        var rows = (0..<4).map { r in (0..<4).map { self[$0, r] } + (0..<4).map { $0 == r ? Float16(1) : Float16(0) } }
        for pivot in 0..<4 {
            guard let best = (pivot..<4).max(by: { Swift.abs(rows[$0][pivot]) < Swift.abs(rows[$1][pivot]) }),
                  rows[best][pivot] != 0 else { return simd_half4x4() }
            rows.swapAt(pivot, best)
            let scale = rows[pivot][pivot]
            rows[pivot] = rows[pivot].map { $0 / scale }
            for r in 0..<4 where r != pivot {
                let factor = rows[r][pivot]
                if factor != 0 { rows[r] = zip(rows[r], rows[pivot]).map { $0 - factor * $1 } }
            }
        }
        var result = simd_half4x4()
        for c in 0..<4 { for r in 0..<4 { result[c, r] = rows[r][4 + c] } }
        return result
    }

    public static func == (l: simd_half4x4, r: simd_half4x4) -> Bool {
        l.columns.0 == r.columns.0 && l.columns.1 == r.columns.1 && l.columns.2 == r.columns.2 && l.columns.3 == r.columns.3
    }

    public static func * (m: simd_half4x4, v: simd_half4) -> simd_half4 {
        m.columns.0 * v.x + m.columns.1 * v.y + m.columns.2 * v.z + m.columns.3 * v.w
    }
    public static func * (v: simd_half4, m: simd_half4x4) -> simd_half4 { m.transpose * v }
    public static func * (a: simd_half4x4, b: simd_half4x4) -> simd_half4x4 {
        simd_half4x4(a * b.columns.0, a * b.columns.1, a * b.columns.2, a * b.columns.3)
    }
    public static func * (s: Float16, m: simd_half4x4) -> simd_half4x4 { simd_half4x4(m.columns.0 * s, m.columns.1 * s, m.columns.2 * s, m.columns.3 * s) }
    public static func * (m: simd_half4x4, s: Float16) -> simd_half4x4 { s * m }
    public static func + (a: simd_half4x4, b: simd_half4x4) -> simd_half4x4 {
        simd_half4x4(a.columns.0 + b.columns.0, a.columns.1 + b.columns.1, a.columns.2 + b.columns.2, a.columns.3 + b.columns.3)
    }
    public static func - (a: simd_half4x4, b: simd_half4x4) -> simd_half4x4 {
        simd_half4x4(a.columns.0 - b.columns.0, a.columns.1 - b.columns.1, a.columns.2 - b.columns.2, a.columns.3 - b.columns.3)
    }
    public static func *= (a: inout simd_half4x4, b: simd_half4x4) { a = a * b }

    public var description: String { "simd_half4x4([\(columns.0), \(columns.1), \(columns.2), \(columns.3)])" }
}

/// The determinant of the 3x3 matrix with these three columns.
private func simd_half3x3Determinant(_ c: [simd_half3]) -> Float16 {
    c[0].x * (c[1].y * c[2].z - c[2].y * c[1].z)
        - c[1].x * (c[0].y * c[2].z - c[2].y * c[0].z)
        + c[2].x * (c[0].y * c[1].z - c[1].y * c[0].z)
}


/// The product of two matrices or of a matrix and a vector, as simd's C functions spell it.
public func simd_mul(_ a: simd_half2x2, _ b: simd_half2x2) -> simd_half2x2 { a * b }
public func simd_mul(_ m: simd_half2x2, _ v: simd_half2) -> simd_half2 { m * v }
public func simd_mul(_ a: simd_half3x3, _ b: simd_half3x3) -> simd_half3x3 { a * b }
public func simd_mul(_ m: simd_half3x3, _ v: simd_half3) -> simd_half3 { m * v }
public func simd_mul(_ a: simd_half4x4, _ b: simd_half4x4) -> simd_half4x4 { a * b }
public func simd_mul(_ m: simd_half4x4, _ v: simd_half4) -> simd_half4 { m * v }
public func simd_inverse(_ m: simd_half2x2) -> simd_half2x2 { m.inverse }
public func simd_inverse(_ m: simd_half3x3) -> simd_half3x3 { m.inverse }
public func simd_inverse(_ m: simd_half4x4) -> simd_half4x4 { m.inverse }
public func simd_transpose(_ m: simd_half2x2) -> simd_half2x2 { m.transpose }
public func simd_transpose(_ m: simd_half3x3) -> simd_half3x3 { m.transpose }
public func simd_transpose(_ m: simd_half4x4) -> simd_half4x4 { m.transpose }
public func simd_determinant(_ m: simd_half2x2) -> Float16 { m.determinant }
public func simd_determinant(_ m: simd_half3x3) -> Float16 { m.determinant }
public func simd_determinant(_ m: simd_half4x4) -> Float16 { m.determinant }

/// A matrix of 2 columns of 3 half-precision floats.
public struct simd_half2x3: Sendable, Equatable, CustomStringConvertible {
    public var columns: (simd_half3, simd_half3)

    public init() { columns = (.zero, .zero) }
    public init(columns: (simd_half3, simd_half3)) { self.columns = columns }
    public init(_ c0: simd_half3, _ c1: simd_half3) { columns = (c0, c1) }
    public init(_ columns: [simd_half3]) { self.init(columns[0], columns[1]) }
    /// The matrix whose rows are `rows`, each of 2 values.
    public init(rows: [simd_half2]) { self.init(simd_half3(rows[0][0], rows[1][0], rows[2][0]), simd_half3(rows[0][1], rows[1][1], rows[2][1])) }

    public subscript(column: Int) -> simd_half3 {
        get {
            switch column {
            case 0: return columns.0
            default: return columns.1
            }
        }
        set {
            switch column {
            case 0: columns.0 = newValue
            default: columns.1 = newValue
            }
        }
    }

    public subscript(column: Int, row: Int) -> Float16 {
        get { self[column][row] }
        set { self[column][row] = newValue }
    }

    public var transpose: simd_half3x2 { simd_half3x2(simd_half2(columns.0.x, columns.1.x), simd_half2(columns.0.y, columns.1.y), simd_half2(columns.0.z, columns.1.z)) }

    public static func == (l: simd_half2x3, r: simd_half2x3) -> Bool { l.columns.0 == r.columns.0 && l.columns.1 == r.columns.1 }

    public static func * (m: simd_half2x3, v: simd_half2) -> simd_half3 { m.columns.0 * v.x + m.columns.1 * v.y }
    public static func * (v: simd_half3, m: simd_half2x3) -> simd_half2 { simd_half2(simd_dot(v, m.columns.0), simd_dot(v, m.columns.1)) }
    public static func * (s: Float16, m: simd_half2x3) -> simd_half2x3 { simd_half2x3(m.columns.0 * s, m.columns.1 * s) }
    public static func * (m: simd_half2x3, s: Float16) -> simd_half2x3 { s * m }
    public static func + (a: simd_half2x3, b: simd_half2x3) -> simd_half2x3 { simd_half2x3(a.columns.0 + b.columns.0, a.columns.1 + b.columns.1) }
    public static func - (a: simd_half2x3, b: simd_half2x3) -> simd_half2x3 { simd_half2x3(a.columns.0 - b.columns.0, a.columns.1 - b.columns.1) }
    public static prefix func - (m: simd_half2x3) -> simd_half2x3 { simd_half2x3(-m.columns.0, -m.columns.1) }
    public static func += (a: inout simd_half2x3, b: simd_half2x3) { a = a + b }
    public static func -= (a: inout simd_half2x3, b: simd_half2x3) { a = a - b }
    public static func *= (a: inout simd_half2x3, s: Float16) { a = a * s }

    public var description: String { "simd_half2x3([\(columns.0), \(columns.1)])" }
}


/// A matrix of 2 columns of 4 half-precision floats.
public struct simd_half2x4: Sendable, Equatable, CustomStringConvertible {
    public var columns: (simd_half4, simd_half4)

    public init() { columns = (.zero, .zero) }
    public init(columns: (simd_half4, simd_half4)) { self.columns = columns }
    public init(_ c0: simd_half4, _ c1: simd_half4) { columns = (c0, c1) }
    public init(_ columns: [simd_half4]) { self.init(columns[0], columns[1]) }
    /// The matrix whose rows are `rows`, each of 2 values.
    public init(rows: [simd_half2]) { self.init(simd_half4(rows[0][0], rows[1][0], rows[2][0], rows[3][0]), simd_half4(rows[0][1], rows[1][1], rows[2][1], rows[3][1])) }

    public subscript(column: Int) -> simd_half4 {
        get {
            switch column {
            case 0: return columns.0
            default: return columns.1
            }
        }
        set {
            switch column {
            case 0: columns.0 = newValue
            default: columns.1 = newValue
            }
        }
    }

    public subscript(column: Int, row: Int) -> Float16 {
        get { self[column][row] }
        set { self[column][row] = newValue }
    }

    public var transpose: simd_half4x2 { simd_half4x2(simd_half2(columns.0.x, columns.1.x), simd_half2(columns.0.y, columns.1.y), simd_half2(columns.0.z, columns.1.z), simd_half2(columns.0.w, columns.1.w)) }

    public static func == (l: simd_half2x4, r: simd_half2x4) -> Bool { l.columns.0 == r.columns.0 && l.columns.1 == r.columns.1 }

    public static func * (m: simd_half2x4, v: simd_half2) -> simd_half4 { m.columns.0 * v.x + m.columns.1 * v.y }
    public static func * (v: simd_half4, m: simd_half2x4) -> simd_half2 { simd_half2(simd_dot(v, m.columns.0), simd_dot(v, m.columns.1)) }
    public static func * (s: Float16, m: simd_half2x4) -> simd_half2x4 { simd_half2x4(m.columns.0 * s, m.columns.1 * s) }
    public static func * (m: simd_half2x4, s: Float16) -> simd_half2x4 { s * m }
    public static func + (a: simd_half2x4, b: simd_half2x4) -> simd_half2x4 { simd_half2x4(a.columns.0 + b.columns.0, a.columns.1 + b.columns.1) }
    public static func - (a: simd_half2x4, b: simd_half2x4) -> simd_half2x4 { simd_half2x4(a.columns.0 - b.columns.0, a.columns.1 - b.columns.1) }
    public static prefix func - (m: simd_half2x4) -> simd_half2x4 { simd_half2x4(-m.columns.0, -m.columns.1) }
    public static func += (a: inout simd_half2x4, b: simd_half2x4) { a = a + b }
    public static func -= (a: inout simd_half2x4, b: simd_half2x4) { a = a - b }
    public static func *= (a: inout simd_half2x4, s: Float16) { a = a * s }

    public var description: String { "simd_half2x4([\(columns.0), \(columns.1)])" }
}


/// A matrix of 3 columns of 2 half-precision floats.
public struct simd_half3x2: Sendable, Equatable, CustomStringConvertible {
    public var columns: (simd_half2, simd_half2, simd_half2)

    public init() { columns = (.zero, .zero, .zero) }
    public init(columns: (simd_half2, simd_half2, simd_half2)) { self.columns = columns }
    public init(_ c0: simd_half2, _ c1: simd_half2, _ c2: simd_half2) { columns = (c0, c1, c2) }
    public init(_ columns: [simd_half2]) { self.init(columns[0], columns[1], columns[2]) }
    /// The matrix whose rows are `rows`, each of 3 values.
    public init(rows: [simd_half3]) { self.init(simd_half2(rows[0][0], rows[1][0]), simd_half2(rows[0][1], rows[1][1]), simd_half2(rows[0][2], rows[1][2])) }

    public subscript(column: Int) -> simd_half2 {
        get {
            switch column {
            case 0: return columns.0
            case 1: return columns.1
            default: return columns.2
            }
        }
        set {
            switch column {
            case 0: columns.0 = newValue
            case 1: columns.1 = newValue
            default: columns.2 = newValue
            }
        }
    }

    public subscript(column: Int, row: Int) -> Float16 {
        get { self[column][row] }
        set { self[column][row] = newValue }
    }

    public var transpose: simd_half2x3 { simd_half2x3(simd_half3(columns.0.x, columns.1.x, columns.2.x), simd_half3(columns.0.y, columns.1.y, columns.2.y)) }

    public static func == (l: simd_half3x2, r: simd_half3x2) -> Bool { l.columns.0 == r.columns.0 && l.columns.1 == r.columns.1 && l.columns.2 == r.columns.2 }

    public static func * (m: simd_half3x2, v: simd_half3) -> simd_half2 { m.columns.0 * v.x + m.columns.1 * v.y + m.columns.2 * v.z }
    public static func * (v: simd_half2, m: simd_half3x2) -> simd_half3 { simd_half3(simd_dot(v, m.columns.0), simd_dot(v, m.columns.1), simd_dot(v, m.columns.2)) }
    public static func * (s: Float16, m: simd_half3x2) -> simd_half3x2 { simd_half3x2(m.columns.0 * s, m.columns.1 * s, m.columns.2 * s) }
    public static func * (m: simd_half3x2, s: Float16) -> simd_half3x2 { s * m }
    public static func + (a: simd_half3x2, b: simd_half3x2) -> simd_half3x2 { simd_half3x2(a.columns.0 + b.columns.0, a.columns.1 + b.columns.1, a.columns.2 + b.columns.2) }
    public static func - (a: simd_half3x2, b: simd_half3x2) -> simd_half3x2 { simd_half3x2(a.columns.0 - b.columns.0, a.columns.1 - b.columns.1, a.columns.2 - b.columns.2) }
    public static prefix func - (m: simd_half3x2) -> simd_half3x2 { simd_half3x2(-m.columns.0, -m.columns.1, -m.columns.2) }
    public static func += (a: inout simd_half3x2, b: simd_half3x2) { a = a + b }
    public static func -= (a: inout simd_half3x2, b: simd_half3x2) { a = a - b }
    public static func *= (a: inout simd_half3x2, s: Float16) { a = a * s }

    public var description: String { "simd_half3x2([\(columns.0), \(columns.1), \(columns.2)])" }
}


/// A matrix of 3 columns of 4 half-precision floats.
public struct simd_half3x4: Sendable, Equatable, CustomStringConvertible {
    public var columns: (simd_half4, simd_half4, simd_half4)

    public init() { columns = (.zero, .zero, .zero) }
    public init(columns: (simd_half4, simd_half4, simd_half4)) { self.columns = columns }
    public init(_ c0: simd_half4, _ c1: simd_half4, _ c2: simd_half4) { columns = (c0, c1, c2) }
    public init(_ columns: [simd_half4]) { self.init(columns[0], columns[1], columns[2]) }
    /// The matrix whose rows are `rows`, each of 3 values.
    public init(rows: [simd_half3]) { self.init(simd_half4(rows[0][0], rows[1][0], rows[2][0], rows[3][0]), simd_half4(rows[0][1], rows[1][1], rows[2][1], rows[3][1]), simd_half4(rows[0][2], rows[1][2], rows[2][2], rows[3][2])) }

    public subscript(column: Int) -> simd_half4 {
        get {
            switch column {
            case 0: return columns.0
            case 1: return columns.1
            default: return columns.2
            }
        }
        set {
            switch column {
            case 0: columns.0 = newValue
            case 1: columns.1 = newValue
            default: columns.2 = newValue
            }
        }
    }

    public subscript(column: Int, row: Int) -> Float16 {
        get { self[column][row] }
        set { self[column][row] = newValue }
    }

    public var transpose: simd_half4x3 { simd_half4x3(simd_half3(columns.0.x, columns.1.x, columns.2.x), simd_half3(columns.0.y, columns.1.y, columns.2.y), simd_half3(columns.0.z, columns.1.z, columns.2.z), simd_half3(columns.0.w, columns.1.w, columns.2.w)) }

    public static func == (l: simd_half3x4, r: simd_half3x4) -> Bool { l.columns.0 == r.columns.0 && l.columns.1 == r.columns.1 && l.columns.2 == r.columns.2 }

    public static func * (m: simd_half3x4, v: simd_half3) -> simd_half4 { m.columns.0 * v.x + m.columns.1 * v.y + m.columns.2 * v.z }
    public static func * (v: simd_half4, m: simd_half3x4) -> simd_half3 { simd_half3(simd_dot(v, m.columns.0), simd_dot(v, m.columns.1), simd_dot(v, m.columns.2)) }
    public static func * (s: Float16, m: simd_half3x4) -> simd_half3x4 { simd_half3x4(m.columns.0 * s, m.columns.1 * s, m.columns.2 * s) }
    public static func * (m: simd_half3x4, s: Float16) -> simd_half3x4 { s * m }
    public static func + (a: simd_half3x4, b: simd_half3x4) -> simd_half3x4 { simd_half3x4(a.columns.0 + b.columns.0, a.columns.1 + b.columns.1, a.columns.2 + b.columns.2) }
    public static func - (a: simd_half3x4, b: simd_half3x4) -> simd_half3x4 { simd_half3x4(a.columns.0 - b.columns.0, a.columns.1 - b.columns.1, a.columns.2 - b.columns.2) }
    public static prefix func - (m: simd_half3x4) -> simd_half3x4 { simd_half3x4(-m.columns.0, -m.columns.1, -m.columns.2) }
    public static func += (a: inout simd_half3x4, b: simd_half3x4) { a = a + b }
    public static func -= (a: inout simd_half3x4, b: simd_half3x4) { a = a - b }
    public static func *= (a: inout simd_half3x4, s: Float16) { a = a * s }

    public var description: String { "simd_half3x4([\(columns.0), \(columns.1), \(columns.2)])" }
}


/// A matrix of 4 columns of 2 half-precision floats.
public struct simd_half4x2: Sendable, Equatable, CustomStringConvertible {
    public var columns: (simd_half2, simd_half2, simd_half2, simd_half2)

    public init() { columns = (.zero, .zero, .zero, .zero) }
    public init(columns: (simd_half2, simd_half2, simd_half2, simd_half2)) { self.columns = columns }
    public init(_ c0: simd_half2, _ c1: simd_half2, _ c2: simd_half2, _ c3: simd_half2) { columns = (c0, c1, c2, c3) }
    public init(_ columns: [simd_half2]) { self.init(columns[0], columns[1], columns[2], columns[3]) }
    /// The matrix whose rows are `rows`, each of 4 values.
    public init(rows: [simd_half4]) { self.init(simd_half2(rows[0][0], rows[1][0]), simd_half2(rows[0][1], rows[1][1]), simd_half2(rows[0][2], rows[1][2]), simd_half2(rows[0][3], rows[1][3])) }

    public subscript(column: Int) -> simd_half2 {
        get {
            switch column {
            case 0: return columns.0
            case 1: return columns.1
            case 2: return columns.2
            default: return columns.3
            }
        }
        set {
            switch column {
            case 0: columns.0 = newValue
            case 1: columns.1 = newValue
            case 2: columns.2 = newValue
            default: columns.3 = newValue
            }
        }
    }

    public subscript(column: Int, row: Int) -> Float16 {
        get { self[column][row] }
        set { self[column][row] = newValue }
    }

    public var transpose: simd_half2x4 { simd_half2x4(simd_half4(columns.0.x, columns.1.x, columns.2.x, columns.3.x), simd_half4(columns.0.y, columns.1.y, columns.2.y, columns.3.y)) }

    public static func == (l: simd_half4x2, r: simd_half4x2) -> Bool { l.columns.0 == r.columns.0 && l.columns.1 == r.columns.1 && l.columns.2 == r.columns.2 && l.columns.3 == r.columns.3 }

    public static func * (m: simd_half4x2, v: simd_half4) -> simd_half2 { m.columns.0 * v.x + m.columns.1 * v.y + m.columns.2 * v.z + m.columns.3 * v.w }
    public static func * (v: simd_half2, m: simd_half4x2) -> simd_half4 { simd_half4(simd_dot(v, m.columns.0), simd_dot(v, m.columns.1), simd_dot(v, m.columns.2), simd_dot(v, m.columns.3)) }
    public static func * (s: Float16, m: simd_half4x2) -> simd_half4x2 { simd_half4x2(m.columns.0 * s, m.columns.1 * s, m.columns.2 * s, m.columns.3 * s) }
    public static func * (m: simd_half4x2, s: Float16) -> simd_half4x2 { s * m }
    public static func + (a: simd_half4x2, b: simd_half4x2) -> simd_half4x2 { simd_half4x2(a.columns.0 + b.columns.0, a.columns.1 + b.columns.1, a.columns.2 + b.columns.2, a.columns.3 + b.columns.3) }
    public static func - (a: simd_half4x2, b: simd_half4x2) -> simd_half4x2 { simd_half4x2(a.columns.0 - b.columns.0, a.columns.1 - b.columns.1, a.columns.2 - b.columns.2, a.columns.3 - b.columns.3) }
    public static prefix func - (m: simd_half4x2) -> simd_half4x2 { simd_half4x2(-m.columns.0, -m.columns.1, -m.columns.2, -m.columns.3) }
    public static func += (a: inout simd_half4x2, b: simd_half4x2) { a = a + b }
    public static func -= (a: inout simd_half4x2, b: simd_half4x2) { a = a - b }
    public static func *= (a: inout simd_half4x2, s: Float16) { a = a * s }

    public var description: String { "simd_half4x2([\(columns.0), \(columns.1), \(columns.2), \(columns.3)])" }
}


/// A matrix of 4 columns of 3 half-precision floats.
public struct simd_half4x3: Sendable, Equatable, CustomStringConvertible {
    public var columns: (simd_half3, simd_half3, simd_half3, simd_half3)

    public init() { columns = (.zero, .zero, .zero, .zero) }
    public init(columns: (simd_half3, simd_half3, simd_half3, simd_half3)) { self.columns = columns }
    public init(_ c0: simd_half3, _ c1: simd_half3, _ c2: simd_half3, _ c3: simd_half3) { columns = (c0, c1, c2, c3) }
    public init(_ columns: [simd_half3]) { self.init(columns[0], columns[1], columns[2], columns[3]) }
    /// The matrix whose rows are `rows`, each of 4 values.
    public init(rows: [simd_half4]) { self.init(simd_half3(rows[0][0], rows[1][0], rows[2][0]), simd_half3(rows[0][1], rows[1][1], rows[2][1]), simd_half3(rows[0][2], rows[1][2], rows[2][2]), simd_half3(rows[0][3], rows[1][3], rows[2][3])) }

    public subscript(column: Int) -> simd_half3 {
        get {
            switch column {
            case 0: return columns.0
            case 1: return columns.1
            case 2: return columns.2
            default: return columns.3
            }
        }
        set {
            switch column {
            case 0: columns.0 = newValue
            case 1: columns.1 = newValue
            case 2: columns.2 = newValue
            default: columns.3 = newValue
            }
        }
    }

    public subscript(column: Int, row: Int) -> Float16 {
        get { self[column][row] }
        set { self[column][row] = newValue }
    }

    public var transpose: simd_half3x4 { simd_half3x4(simd_half4(columns.0.x, columns.1.x, columns.2.x, columns.3.x), simd_half4(columns.0.y, columns.1.y, columns.2.y, columns.3.y), simd_half4(columns.0.z, columns.1.z, columns.2.z, columns.3.z)) }

    public static func == (l: simd_half4x3, r: simd_half4x3) -> Bool { l.columns.0 == r.columns.0 && l.columns.1 == r.columns.1 && l.columns.2 == r.columns.2 && l.columns.3 == r.columns.3 }

    public static func * (m: simd_half4x3, v: simd_half4) -> simd_half3 { m.columns.0 * v.x + m.columns.1 * v.y + m.columns.2 * v.z + m.columns.3 * v.w }
    public static func * (v: simd_half3, m: simd_half4x3) -> simd_half4 { simd_half4(simd_dot(v, m.columns.0), simd_dot(v, m.columns.1), simd_dot(v, m.columns.2), simd_dot(v, m.columns.3)) }
    public static func * (s: Float16, m: simd_half4x3) -> simd_half4x3 { simd_half4x3(m.columns.0 * s, m.columns.1 * s, m.columns.2 * s, m.columns.3 * s) }
    public static func * (m: simd_half4x3, s: Float16) -> simd_half4x3 { s * m }
    public static func + (a: simd_half4x3, b: simd_half4x3) -> simd_half4x3 { simd_half4x3(a.columns.0 + b.columns.0, a.columns.1 + b.columns.1, a.columns.2 + b.columns.2, a.columns.3 + b.columns.3) }
    public static func - (a: simd_half4x3, b: simd_half4x3) -> simd_half4x3 { simd_half4x3(a.columns.0 - b.columns.0, a.columns.1 - b.columns.1, a.columns.2 - b.columns.2, a.columns.3 - b.columns.3) }
    public static prefix func - (m: simd_half4x3) -> simd_half4x3 { simd_half4x3(-m.columns.0, -m.columns.1, -m.columns.2, -m.columns.3) }
    public static func += (a: inout simd_half4x3, b: simd_half4x3) { a = a + b }
    public static func -= (a: inout simd_half4x3, b: simd_half4x3) { a = a - b }
    public static func *= (a: inout simd_half4x3, s: Float16) { a = a * s }

    public var description: String { "simd_half4x3([\(columns.0), \(columns.1), \(columns.2), \(columns.3)])" }
}



// MARK: Products of matrices of different shapes

extension simd_half2x2 {
    public static func * (a: simd_half2x2, b: simd_half3x2) -> simd_half3x2 { simd_half3x2(a * b.columns.0, a * b.columns.1, a * b.columns.2) }
    public static func * (a: simd_half2x2, b: simd_half4x2) -> simd_half4x2 { simd_half4x2(a * b.columns.0, a * b.columns.1, a * b.columns.2, a * b.columns.3) }
}

extension simd_half2x3 {
    public static func * (a: simd_half2x3, b: simd_half2x2) -> simd_half2x3 { simd_half2x3(a * b.columns.0, a * b.columns.1) }
    public static func * (a: simd_half2x3, b: simd_half3x2) -> simd_half3x3 { simd_half3x3(a * b.columns.0, a * b.columns.1, a * b.columns.2) }
    public static func * (a: simd_half2x3, b: simd_half4x2) -> simd_half4x3 { simd_half4x3(a * b.columns.0, a * b.columns.1, a * b.columns.2, a * b.columns.3) }
}

extension simd_half2x4 {
    public static func * (a: simd_half2x4, b: simd_half2x2) -> simd_half2x4 { simd_half2x4(a * b.columns.0, a * b.columns.1) }
    public static func * (a: simd_half2x4, b: simd_half3x2) -> simd_half3x4 { simd_half3x4(a * b.columns.0, a * b.columns.1, a * b.columns.2) }
    public static func * (a: simd_half2x4, b: simd_half4x2) -> simd_half4x4 { simd_half4x4(a * b.columns.0, a * b.columns.1, a * b.columns.2, a * b.columns.3) }
}

extension simd_half3x2 {
    public static func * (a: simd_half3x2, b: simd_half2x3) -> simd_half2x2 { simd_half2x2(a * b.columns.0, a * b.columns.1) }
    public static func * (a: simd_half3x2, b: simd_half3x3) -> simd_half3x2 { simd_half3x2(a * b.columns.0, a * b.columns.1, a * b.columns.2) }
    public static func * (a: simd_half3x2, b: simd_half4x3) -> simd_half4x2 { simd_half4x2(a * b.columns.0, a * b.columns.1, a * b.columns.2, a * b.columns.3) }
}

extension simd_half3x3 {
    public static func * (a: simd_half3x3, b: simd_half2x3) -> simd_half2x3 { simd_half2x3(a * b.columns.0, a * b.columns.1) }
    public static func * (a: simd_half3x3, b: simd_half4x3) -> simd_half4x3 { simd_half4x3(a * b.columns.0, a * b.columns.1, a * b.columns.2, a * b.columns.3) }
}

extension simd_half3x4 {
    public static func * (a: simd_half3x4, b: simd_half2x3) -> simd_half2x4 { simd_half2x4(a * b.columns.0, a * b.columns.1) }
    public static func * (a: simd_half3x4, b: simd_half3x3) -> simd_half3x4 { simd_half3x4(a * b.columns.0, a * b.columns.1, a * b.columns.2) }
    public static func * (a: simd_half3x4, b: simd_half4x3) -> simd_half4x4 { simd_half4x4(a * b.columns.0, a * b.columns.1, a * b.columns.2, a * b.columns.3) }
}

extension simd_half4x2 {
    public static func * (a: simd_half4x2, b: simd_half2x4) -> simd_half2x2 { simd_half2x2(a * b.columns.0, a * b.columns.1) }
    public static func * (a: simd_half4x2, b: simd_half3x4) -> simd_half3x2 { simd_half3x2(a * b.columns.0, a * b.columns.1, a * b.columns.2) }
    public static func * (a: simd_half4x2, b: simd_half4x4) -> simd_half4x2 { simd_half4x2(a * b.columns.0, a * b.columns.1, a * b.columns.2, a * b.columns.3) }
}

extension simd_half4x3 {
    public static func * (a: simd_half4x3, b: simd_half2x4) -> simd_half2x3 { simd_half2x3(a * b.columns.0, a * b.columns.1) }
    public static func * (a: simd_half4x3, b: simd_half3x4) -> simd_half3x3 { simd_half3x3(a * b.columns.0, a * b.columns.1, a * b.columns.2) }
    public static func * (a: simd_half4x3, b: simd_half4x4) -> simd_half4x3 { simd_half4x3(a * b.columns.0, a * b.columns.1, a * b.columns.2, a * b.columns.3) }
}

extension simd_half4x4 {
    public static func * (a: simd_half4x4, b: simd_half2x4) -> simd_half2x4 { simd_half2x4(a * b.columns.0, a * b.columns.1) }
    public static func * (a: simd_half4x4, b: simd_half3x4) -> simd_half3x4 { simd_half3x4(a * b.columns.0, a * b.columns.1, a * b.columns.2) }
}

// MARK: Free functions

public func simd_mul(_ v: simd_half2, _ m: simd_half2x2) -> simd_half2 { v * m }
public func simd_add(_ a: simd_half2x2, _ b: simd_half2x2) -> simd_half2x2 { a + b }
public func simd_sub(_ a: simd_half2x2, _ b: simd_half2x2) -> simd_half2x2 { a - b }
public func simd_equal(_ a: simd_half2x2, _ b: simd_half2x2) -> Bool { a == b }
public func simd_linear_combination(_ a: Float16, _ x: simd_half2x2, _ b: Float16, _ y: simd_half2x2) -> simd_half2x2 { a * x + b * y }
public func simd_almost_equal_elements(_ a: simd_half2x2, _ b: simd_half2x2, _ tolerance: Float16) -> Bool { simd_reduce_max(simd_abs(a.columns.0 - b.columns.0)) <= tolerance && simd_reduce_max(simd_abs(a.columns.1 - b.columns.1)) <= tolerance }
public func simd_matrix_from_rows(_ r0: simd_half2, _ r1: simd_half2) -> simd_half2x2 { simd_half2x2(rows: [r0, r1]) }
public func simd_matrix(_ c0: simd_half2, _ c1: simd_half2) -> simd_half2x2 { simd_half2x2(c0, c1) }
public func simd_diagonal_matrix(_ d: simd_half2) -> simd_half2x2 { simd_half2x2(diagonal: d) }
public func simd_mul(_ m: simd_half2x3, _ v: simd_half2) -> simd_half3 { m * v }
public func simd_transpose(_ m: simd_half2x3) -> simd_half3x2 { m.transpose }
public func simd_mul(_ v: simd_half3, _ m: simd_half2x3) -> simd_half2 { v * m }
public func simd_add(_ a: simd_half2x3, _ b: simd_half2x3) -> simd_half2x3 { a + b }
public func simd_sub(_ a: simd_half2x3, _ b: simd_half2x3) -> simd_half2x3 { a - b }
public func simd_equal(_ a: simd_half2x3, _ b: simd_half2x3) -> Bool { a == b }
public func simd_linear_combination(_ a: Float16, _ x: simd_half2x3, _ b: Float16, _ y: simd_half2x3) -> simd_half2x3 { a * x + b * y }
public func simd_almost_equal_elements(_ a: simd_half2x3, _ b: simd_half2x3, _ tolerance: Float16) -> Bool { simd_reduce_max(simd_abs(a.columns.0 - b.columns.0)) <= tolerance && simd_reduce_max(simd_abs(a.columns.1 - b.columns.1)) <= tolerance }
public func simd_matrix_from_rows(_ r0: simd_half2, _ r1: simd_half2, _ r2: simd_half2) -> simd_half2x3 { simd_half2x3(rows: [r0, r1, r2]) }
public func simd_matrix(_ c0: simd_half3, _ c1: simd_half3) -> simd_half2x3 { simd_half2x3(c0, c1) }
public func simd_mul(_ m: simd_half2x4, _ v: simd_half2) -> simd_half4 { m * v }
public func simd_transpose(_ m: simd_half2x4) -> simd_half4x2 { m.transpose }
public func simd_mul(_ v: simd_half4, _ m: simd_half2x4) -> simd_half2 { v * m }
public func simd_add(_ a: simd_half2x4, _ b: simd_half2x4) -> simd_half2x4 { a + b }
public func simd_sub(_ a: simd_half2x4, _ b: simd_half2x4) -> simd_half2x4 { a - b }
public func simd_equal(_ a: simd_half2x4, _ b: simd_half2x4) -> Bool { a == b }
public func simd_linear_combination(_ a: Float16, _ x: simd_half2x4, _ b: Float16, _ y: simd_half2x4) -> simd_half2x4 { a * x + b * y }
public func simd_almost_equal_elements(_ a: simd_half2x4, _ b: simd_half2x4, _ tolerance: Float16) -> Bool { simd_reduce_max(simd_abs(a.columns.0 - b.columns.0)) <= tolerance && simd_reduce_max(simd_abs(a.columns.1 - b.columns.1)) <= tolerance }
public func simd_matrix_from_rows(_ r0: simd_half2, _ r1: simd_half2, _ r2: simd_half2, _ r3: simd_half2) -> simd_half2x4 { simd_half2x4(rows: [r0, r1, r2, r3]) }
public func simd_matrix(_ c0: simd_half4, _ c1: simd_half4) -> simd_half2x4 { simd_half2x4(c0, c1) }
public func simd_mul(_ m: simd_half3x2, _ v: simd_half3) -> simd_half2 { m * v }
public func simd_transpose(_ m: simd_half3x2) -> simd_half2x3 { m.transpose }
public func simd_mul(_ v: simd_half2, _ m: simd_half3x2) -> simd_half3 { v * m }
public func simd_add(_ a: simd_half3x2, _ b: simd_half3x2) -> simd_half3x2 { a + b }
public func simd_sub(_ a: simd_half3x2, _ b: simd_half3x2) -> simd_half3x2 { a - b }
public func simd_equal(_ a: simd_half3x2, _ b: simd_half3x2) -> Bool { a == b }
public func simd_linear_combination(_ a: Float16, _ x: simd_half3x2, _ b: Float16, _ y: simd_half3x2) -> simd_half3x2 { a * x + b * y }
public func simd_almost_equal_elements(_ a: simd_half3x2, _ b: simd_half3x2, _ tolerance: Float16) -> Bool { simd_reduce_max(simd_abs(a.columns.0 - b.columns.0)) <= tolerance && simd_reduce_max(simd_abs(a.columns.1 - b.columns.1)) <= tolerance && simd_reduce_max(simd_abs(a.columns.2 - b.columns.2)) <= tolerance }
public func simd_matrix_from_rows(_ r0: simd_half3, _ r1: simd_half3) -> simd_half3x2 { simd_half3x2(rows: [r0, r1]) }
public func simd_matrix(_ c0: simd_half2, _ c1: simd_half2, _ c2: simd_half2) -> simd_half3x2 { simd_half3x2(c0, c1, c2) }
public func simd_mul(_ v: simd_half3, _ m: simd_half3x3) -> simd_half3 { v * m }
public func simd_add(_ a: simd_half3x3, _ b: simd_half3x3) -> simd_half3x3 { a + b }
public func simd_sub(_ a: simd_half3x3, _ b: simd_half3x3) -> simd_half3x3 { a - b }
public func simd_equal(_ a: simd_half3x3, _ b: simd_half3x3) -> Bool { a == b }
public func simd_linear_combination(_ a: Float16, _ x: simd_half3x3, _ b: Float16, _ y: simd_half3x3) -> simd_half3x3 { a * x + b * y }
public func simd_almost_equal_elements(_ a: simd_half3x3, _ b: simd_half3x3, _ tolerance: Float16) -> Bool { simd_reduce_max(simd_abs(a.columns.0 - b.columns.0)) <= tolerance && simd_reduce_max(simd_abs(a.columns.1 - b.columns.1)) <= tolerance && simd_reduce_max(simd_abs(a.columns.2 - b.columns.2)) <= tolerance }
public func simd_matrix_from_rows(_ r0: simd_half3, _ r1: simd_half3, _ r2: simd_half3) -> simd_half3x3 { simd_half3x3(rows: [r0, r1, r2]) }
public func simd_matrix(_ c0: simd_half3, _ c1: simd_half3, _ c2: simd_half3) -> simd_half3x3 { simd_half3x3(c0, c1, c2) }
public func simd_diagonal_matrix(_ d: simd_half3) -> simd_half3x3 { simd_half3x3(diagonal: d) }
public func simd_mul(_ m: simd_half3x4, _ v: simd_half3) -> simd_half4 { m * v }
public func simd_transpose(_ m: simd_half3x4) -> simd_half4x3 { m.transpose }
public func simd_mul(_ v: simd_half4, _ m: simd_half3x4) -> simd_half3 { v * m }
public func simd_add(_ a: simd_half3x4, _ b: simd_half3x4) -> simd_half3x4 { a + b }
public func simd_sub(_ a: simd_half3x4, _ b: simd_half3x4) -> simd_half3x4 { a - b }
public func simd_equal(_ a: simd_half3x4, _ b: simd_half3x4) -> Bool { a == b }
public func simd_linear_combination(_ a: Float16, _ x: simd_half3x4, _ b: Float16, _ y: simd_half3x4) -> simd_half3x4 { a * x + b * y }
public func simd_almost_equal_elements(_ a: simd_half3x4, _ b: simd_half3x4, _ tolerance: Float16) -> Bool { simd_reduce_max(simd_abs(a.columns.0 - b.columns.0)) <= tolerance && simd_reduce_max(simd_abs(a.columns.1 - b.columns.1)) <= tolerance && simd_reduce_max(simd_abs(a.columns.2 - b.columns.2)) <= tolerance }
public func simd_matrix_from_rows(_ r0: simd_half3, _ r1: simd_half3, _ r2: simd_half3, _ r3: simd_half3) -> simd_half3x4 { simd_half3x4(rows: [r0, r1, r2, r3]) }
public func simd_matrix(_ c0: simd_half4, _ c1: simd_half4, _ c2: simd_half4) -> simd_half3x4 { simd_half3x4(c0, c1, c2) }
public func simd_mul(_ m: simd_half4x2, _ v: simd_half4) -> simd_half2 { m * v }
public func simd_transpose(_ m: simd_half4x2) -> simd_half2x4 { m.transpose }
public func simd_mul(_ v: simd_half2, _ m: simd_half4x2) -> simd_half4 { v * m }
public func simd_add(_ a: simd_half4x2, _ b: simd_half4x2) -> simd_half4x2 { a + b }
public func simd_sub(_ a: simd_half4x2, _ b: simd_half4x2) -> simd_half4x2 { a - b }
public func simd_equal(_ a: simd_half4x2, _ b: simd_half4x2) -> Bool { a == b }
public func simd_linear_combination(_ a: Float16, _ x: simd_half4x2, _ b: Float16, _ y: simd_half4x2) -> simd_half4x2 { a * x + b * y }
public func simd_almost_equal_elements(_ a: simd_half4x2, _ b: simd_half4x2, _ tolerance: Float16) -> Bool { simd_reduce_max(simd_abs(a.columns.0 - b.columns.0)) <= tolerance && simd_reduce_max(simd_abs(a.columns.1 - b.columns.1)) <= tolerance && simd_reduce_max(simd_abs(a.columns.2 - b.columns.2)) <= tolerance && simd_reduce_max(simd_abs(a.columns.3 - b.columns.3)) <= tolerance }
public func simd_matrix_from_rows(_ r0: simd_half4, _ r1: simd_half4) -> simd_half4x2 { simd_half4x2(rows: [r0, r1]) }
public func simd_matrix(_ c0: simd_half2, _ c1: simd_half2, _ c2: simd_half2, _ c3: simd_half2) -> simd_half4x2 { simd_half4x2(c0, c1, c2, c3) }
public func simd_mul(_ m: simd_half4x3, _ v: simd_half4) -> simd_half3 { m * v }
public func simd_transpose(_ m: simd_half4x3) -> simd_half3x4 { m.transpose }
public func simd_mul(_ v: simd_half3, _ m: simd_half4x3) -> simd_half4 { v * m }
public func simd_add(_ a: simd_half4x3, _ b: simd_half4x3) -> simd_half4x3 { a + b }
public func simd_sub(_ a: simd_half4x3, _ b: simd_half4x3) -> simd_half4x3 { a - b }
public func simd_equal(_ a: simd_half4x3, _ b: simd_half4x3) -> Bool { a == b }
public func simd_linear_combination(_ a: Float16, _ x: simd_half4x3, _ b: Float16, _ y: simd_half4x3) -> simd_half4x3 { a * x + b * y }
public func simd_almost_equal_elements(_ a: simd_half4x3, _ b: simd_half4x3, _ tolerance: Float16) -> Bool { simd_reduce_max(simd_abs(a.columns.0 - b.columns.0)) <= tolerance && simd_reduce_max(simd_abs(a.columns.1 - b.columns.1)) <= tolerance && simd_reduce_max(simd_abs(a.columns.2 - b.columns.2)) <= tolerance && simd_reduce_max(simd_abs(a.columns.3 - b.columns.3)) <= tolerance }
public func simd_matrix_from_rows(_ r0: simd_half4, _ r1: simd_half4, _ r2: simd_half4) -> simd_half4x3 { simd_half4x3(rows: [r0, r1, r2]) }
public func simd_matrix(_ c0: simd_half3, _ c1: simd_half3, _ c2: simd_half3, _ c3: simd_half3) -> simd_half4x3 { simd_half4x3(c0, c1, c2, c3) }
public func simd_mul(_ v: simd_half4, _ m: simd_half4x4) -> simd_half4 { v * m }
public func simd_add(_ a: simd_half4x4, _ b: simd_half4x4) -> simd_half4x4 { a + b }
public func simd_sub(_ a: simd_half4x4, _ b: simd_half4x4) -> simd_half4x4 { a - b }
public func simd_equal(_ a: simd_half4x4, _ b: simd_half4x4) -> Bool { a == b }
public func simd_linear_combination(_ a: Float16, _ x: simd_half4x4, _ b: Float16, _ y: simd_half4x4) -> simd_half4x4 { a * x + b * y }
public func simd_almost_equal_elements(_ a: simd_half4x4, _ b: simd_half4x4, _ tolerance: Float16) -> Bool { simd_reduce_max(simd_abs(a.columns.0 - b.columns.0)) <= tolerance && simd_reduce_max(simd_abs(a.columns.1 - b.columns.1)) <= tolerance && simd_reduce_max(simd_abs(a.columns.2 - b.columns.2)) <= tolerance && simd_reduce_max(simd_abs(a.columns.3 - b.columns.3)) <= tolerance }
public func simd_matrix_from_rows(_ r0: simd_half4, _ r1: simd_half4, _ r2: simd_half4, _ r3: simd_half4) -> simd_half4x4 { simd_half4x4(rows: [r0, r1, r2, r3]) }
public func simd_matrix(_ c0: simd_half4, _ c1: simd_half4, _ c2: simd_half4, _ c3: simd_half4) -> simd_half4x4 { simd_half4x4(c0, c1, c2, c3) }
public func simd_diagonal_matrix(_ d: simd_half4) -> simd_half4x4 { simd_half4x4(diagonal: d) }
public func simd_mul(_ a: simd_half2x2, _ b: simd_half3x2) -> simd_half3x2 { a * b }
public func simd_mul(_ a: simd_half2x2, _ b: simd_half4x2) -> simd_half4x2 { a * b }
public func simd_mul(_ a: simd_half2x3, _ b: simd_half2x2) -> simd_half2x3 { a * b }
public func simd_mul(_ a: simd_half2x3, _ b: simd_half3x2) -> simd_half3x3 { a * b }
public func simd_mul(_ a: simd_half2x3, _ b: simd_half4x2) -> simd_half4x3 { a * b }
public func simd_mul(_ a: simd_half2x4, _ b: simd_half2x2) -> simd_half2x4 { a * b }
public func simd_mul(_ a: simd_half2x4, _ b: simd_half3x2) -> simd_half3x4 { a * b }
public func simd_mul(_ a: simd_half2x4, _ b: simd_half4x2) -> simd_half4x4 { a * b }
public func simd_mul(_ a: simd_half3x2, _ b: simd_half2x3) -> simd_half2x2 { a * b }
public func simd_mul(_ a: simd_half3x2, _ b: simd_half3x3) -> simd_half3x2 { a * b }
public func simd_mul(_ a: simd_half3x2, _ b: simd_half4x3) -> simd_half4x2 { a * b }
public func simd_mul(_ a: simd_half3x3, _ b: simd_half2x3) -> simd_half2x3 { a * b }
public func simd_mul(_ a: simd_half3x3, _ b: simd_half4x3) -> simd_half4x3 { a * b }
public func simd_mul(_ a: simd_half3x4, _ b: simd_half2x3) -> simd_half2x4 { a * b }
public func simd_mul(_ a: simd_half3x4, _ b: simd_half3x3) -> simd_half3x4 { a * b }
public func simd_mul(_ a: simd_half3x4, _ b: simd_half4x3) -> simd_half4x4 { a * b }
public func simd_mul(_ a: simd_half4x2, _ b: simd_half2x4) -> simd_half2x2 { a * b }
public func simd_mul(_ a: simd_half4x2, _ b: simd_half3x4) -> simd_half3x2 { a * b }
public func simd_mul(_ a: simd_half4x2, _ b: simd_half4x4) -> simd_half4x2 { a * b }
public func simd_mul(_ a: simd_half4x3, _ b: simd_half2x4) -> simd_half2x3 { a * b }
public func simd_mul(_ a: simd_half4x3, _ b: simd_half3x4) -> simd_half3x3 { a * b }
public func simd_mul(_ a: simd_half4x3, _ b: simd_half4x4) -> simd_half4x3 { a * b }
public func simd_mul(_ a: simd_half4x4, _ b: simd_half2x4) -> simd_half2x4 { a * b }
public func simd_mul(_ a: simd_half4x4, _ b: simd_half3x4) -> simd_half3x4 { a * b }
public let matrix_identity_half2x2 = simd_half2x2(diagonal: simd_half2(1, 1))
public let matrix_identity_half3x3 = simd_half3x3(diagonal: simd_half3(1, 1, 1))
public let matrix_identity_half4x4 = simd_half4x4(diagonal: simd_half4(1, 1, 1, 1))
#endif
