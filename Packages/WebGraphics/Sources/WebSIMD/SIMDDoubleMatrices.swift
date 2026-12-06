// simd's double-precision matrices, column-major like the float ones (SIMDMatrices.swift): the
// 2x2, 3x3 and 4x4 forms map code keeps its projections in (OscarWeather's wind particles project
// with a `simd_double4x4` and invert a `simd_double2x2`; its radar layer maps clip space to a
// tile's texture through a `simd_double3x3` it inverts), with the products, the transpose, the
// determinant and the inverse.

/// A 2x2 matrix of doubles, stored as two columns.
public struct simd_double2x2: Sendable, Equatable, CustomStringConvertible {
    public var columns: (simd_double2, simd_double2)

    public init() { columns = (.zero, .zero) }
    public init(columns: (simd_double2, simd_double2)) { self.columns = columns }
    public init(_ c0: simd_double2, _ c1: simd_double2) { columns = (c0, c1) }
    public init(_ columns: [simd_double2]) { self.init(columns[0], columns[1]) }
    public init(diagonal d: simd_double2) { self.init(simd_double2(d.x, 0), simd_double2(0, d.y)) }
    public init(_ scalar: Double) { self.init(diagonal: simd_double2(repeating: scalar)) }
    public init(rows: [simd_double2]) { self = simd_double2x2(rows).transpose }

    public subscript(column: Int) -> simd_double2 {
        get { column == 0 ? columns.0 : columns.1 }
        set { if column == 0 { columns.0 = newValue } else { columns.1 = newValue } }
    }

    public subscript(column: Int, row: Int) -> Double {
        get { self[column][row] }
        set { self[column][row] = newValue }
    }

    public var transpose: simd_double2x2 {
        simd_double2x2(simd_double2(columns.0.x, columns.1.x), simd_double2(columns.0.y, columns.1.y))
    }

    public var determinant: Double { columns.0.x * columns.1.y - columns.1.x * columns.0.y }

    /// The inverse (zero for a singular matrix).
    public var inverse: simd_double2x2 {
        let det = determinant
        guard det != 0 else { return simd_double2x2() }
        return simd_double2x2(simd_double2(columns.1.y, -columns.0.y) / det, simd_double2(-columns.1.x, columns.0.x) / det)
    }

    public static func == (l: simd_double2x2, r: simd_double2x2) -> Bool { l.columns.0 == r.columns.0 && l.columns.1 == r.columns.1 }

    public static func * (m: simd_double2x2, v: simd_double2) -> simd_double2 { m.columns.0 * v.x + m.columns.1 * v.y }
    public static func * (v: simd_double2, m: simd_double2x2) -> simd_double2 { m.transpose * v }
    public static func * (a: simd_double2x2, b: simd_double2x2) -> simd_double2x2 { simd_double2x2(a * b.columns.0, a * b.columns.1) }
    public static func * (s: Double, m: simd_double2x2) -> simd_double2x2 { simd_double2x2(m.columns.0 * s, m.columns.1 * s) }
    public static func * (m: simd_double2x2, s: Double) -> simd_double2x2 { s * m }
    public static func + (a: simd_double2x2, b: simd_double2x2) -> simd_double2x2 { simd_double2x2(a.columns.0 + b.columns.0, a.columns.1 + b.columns.1) }
    public static func - (a: simd_double2x2, b: simd_double2x2) -> simd_double2x2 { simd_double2x2(a.columns.0 - b.columns.0, a.columns.1 - b.columns.1) }
    public static func *= (a: inout simd_double2x2, b: simd_double2x2) { a = a * b }

    public var description: String { "simd_double2x2([\(columns.0), \(columns.1)])" }
}

/// A 3x3 matrix of doubles, stored as three columns.
public struct simd_double3x3: Sendable, Equatable, CustomStringConvertible {
    public var columns: (simd_double3, simd_double3, simd_double3)

    public init() { columns = (.zero, .zero, .zero) }
    public init(columns: (simd_double3, simd_double3, simd_double3)) { self.columns = columns }
    public init(_ c0: simd_double3, _ c1: simd_double3, _ c2: simd_double3) { columns = (c0, c1, c2) }
    public init(_ columns: [simd_double3]) { self.init(columns[0], columns[1], columns[2]) }
    public init(diagonal d: simd_double3) { self.init(simd_double3(d.x, 0, 0), simd_double3(0, d.y, 0), simd_double3(0, 0, d.z)) }
    public init(_ scalar: Double) { self.init(diagonal: simd_double3(repeating: scalar)) }
    public init(rows: [simd_double3]) { self = simd_double3x3(rows).transpose }

    public subscript(column: Int) -> simd_double3 {
        get {
            switch column { case 0: return columns.0; case 1: return columns.1; default: return columns.2 }
        }
        set {
            switch column { case 0: columns.0 = newValue; case 1: columns.1 = newValue; default: columns.2 = newValue }
        }
    }

    public subscript(column: Int, row: Int) -> Double {
        get { self[column][row] }
        set { self[column][row] = newValue }
    }

    public var transpose: simd_double3x3 {
        simd_double3x3(simd_double3(columns.0.x, columns.1.x, columns.2.x),
                       simd_double3(columns.0.y, columns.1.y, columns.2.y),
                       simd_double3(columns.0.z, columns.1.z, columns.2.z))
    }

    public var determinant: Double { simd_double3x3Determinant([columns.0, columns.1, columns.2]) }

    /// The inverse: the rows are the cross products of the other two columns over the
    /// determinant (zero for a singular matrix).
    public var inverse: simd_double3x3 {
        let (a, b, c) = columns
        let det = determinant
        guard det != 0 else { return simd_double3x3() }
        return simd_double3x3(rows: [simd_cross(b, c) / det, simd_cross(c, a) / det, simd_cross(a, b) / det])
    }

    public static func == (l: simd_double3x3, r: simd_double3x3) -> Bool {
        l.columns.0 == r.columns.0 && l.columns.1 == r.columns.1 && l.columns.2 == r.columns.2
    }

    public static func * (m: simd_double3x3, v: simd_double3) -> simd_double3 { m.columns.0 * v.x + m.columns.1 * v.y + m.columns.2 * v.z }
    public static func * (v: simd_double3, m: simd_double3x3) -> simd_double3 { m.transpose * v }
    public static func * (a: simd_double3x3, b: simd_double3x3) -> simd_double3x3 { simd_double3x3(a * b.columns.0, a * b.columns.1, a * b.columns.2) }
    public static func * (s: Double, m: simd_double3x3) -> simd_double3x3 { simd_double3x3(m.columns.0 * s, m.columns.1 * s, m.columns.2 * s) }
    public static func * (m: simd_double3x3, s: Double) -> simd_double3x3 { s * m }
    public static func + (a: simd_double3x3, b: simd_double3x3) -> simd_double3x3 { simd_double3x3(a.columns.0 + b.columns.0, a.columns.1 + b.columns.1, a.columns.2 + b.columns.2) }
    public static func - (a: simd_double3x3, b: simd_double3x3) -> simd_double3x3 { simd_double3x3(a.columns.0 - b.columns.0, a.columns.1 - b.columns.1, a.columns.2 - b.columns.2) }
    public static func *= (a: inout simd_double3x3, b: simd_double3x3) { a = a * b }

    public var description: String { "simd_double3x3([\(columns.0), \(columns.1), \(columns.2)])" }
}

/// A 4x4 matrix of doubles, stored as four columns.
public struct simd_double4x4: Sendable, Equatable, CustomStringConvertible {
    public var columns: (simd_double4, simd_double4, simd_double4, simd_double4)

    public init() { columns = (.zero, .zero, .zero, .zero) }
    public init(columns: (simd_double4, simd_double4, simd_double4, simd_double4)) { self.columns = columns }
    public init(_ c0: simd_double4, _ c1: simd_double4, _ c2: simd_double4, _ c3: simd_double4) { columns = (c0, c1, c2, c3) }
    public init(_ columns: [simd_double4]) { self.init(columns[0], columns[1], columns[2], columns[3]) }
    public init(diagonal d: simd_double4) {
        self.init(simd_double4(d.x, 0, 0, 0), simd_double4(0, d.y, 0, 0), simd_double4(0, 0, d.z, 0), simd_double4(0, 0, 0, d.w))
    }
    public init(_ scalar: Double) { self.init(diagonal: simd_double4(repeating: scalar)) }
    public init(rows: [simd_double4]) { self = simd_double4x4(rows).transpose }

    public subscript(column: Int) -> simd_double4 {
        get {
            switch column { case 0: return columns.0; case 1: return columns.1; case 2: return columns.2; default: return columns.3 }
        }
        set {
            switch column { case 0: columns.0 = newValue; case 1: columns.1 = newValue; case 2: columns.2 = newValue; default: columns.3 = newValue }
        }
    }

    public subscript(column: Int, row: Int) -> Double {
        get { self[column][row] }
        set { self[column][row] = newValue }
    }

    public var transpose: simd_double4x4 {
        var t = simd_double4x4()
        for c in 0..<4 { for r in 0..<4 { t[r, c] = self[c, r] } }
        return t
    }

    /// The determinant, by expanding along the first row.
    public var determinant: Double {
        var total = 0.0
        for c in 0..<4 {
            let others = (0..<4).filter { $0 != c }
            let minor = simd_double3x3Determinant(others.map { simd_double3(self[$0, 1], self[$0, 2], self[$0, 3]) })
            total += (c % 2 == 0 ? 1 : -1) * self[c, 0] * minor
        }
        return total
    }

    /// The inverse by Gauss-Jordan elimination with partial pivoting (zero for a singular matrix).
    public var inverse: simd_double4x4 {
        // Rows of [self | identity], each eight wide.
        var rows = (0..<4).map { r in (0..<4).map { self[$0, r] } + (0..<4).map { $0 == r ? 1.0 : 0.0 } }
        for pivot in 0..<4 {
            guard let best = (pivot..<4).max(by: { Swift.abs(rows[$0][pivot]) < Swift.abs(rows[$1][pivot]) }),
                  rows[best][pivot] != 0 else { return simd_double4x4() }
            rows.swapAt(pivot, best)
            let scale = rows[pivot][pivot]
            rows[pivot] = rows[pivot].map { $0 / scale }
            for r in 0..<4 where r != pivot {
                let factor = rows[r][pivot]
                if factor != 0 { rows[r] = zip(rows[r], rows[pivot]).map { $0 - factor * $1 } }
            }
        }
        var result = simd_double4x4()
        for c in 0..<4 { for r in 0..<4 { result[c, r] = rows[r][4 + c] } }
        return result
    }

    public static func == (l: simd_double4x4, r: simd_double4x4) -> Bool {
        l.columns.0 == r.columns.0 && l.columns.1 == r.columns.1 && l.columns.2 == r.columns.2 && l.columns.3 == r.columns.3
    }

    public static func * (m: simd_double4x4, v: simd_double4) -> simd_double4 {
        m.columns.0 * v.x + m.columns.1 * v.y + m.columns.2 * v.z + m.columns.3 * v.w
    }
    public static func * (v: simd_double4, m: simd_double4x4) -> simd_double4 { m.transpose * v }
    public static func * (a: simd_double4x4, b: simd_double4x4) -> simd_double4x4 {
        simd_double4x4(a * b.columns.0, a * b.columns.1, a * b.columns.2, a * b.columns.3)
    }
    public static func * (s: Double, m: simd_double4x4) -> simd_double4x4 { simd_double4x4(m.columns.0 * s, m.columns.1 * s, m.columns.2 * s, m.columns.3 * s) }
    public static func * (m: simd_double4x4, s: Double) -> simd_double4x4 { s * m }
    public static func + (a: simd_double4x4, b: simd_double4x4) -> simd_double4x4 {
        simd_double4x4(a.columns.0 + b.columns.0, a.columns.1 + b.columns.1, a.columns.2 + b.columns.2, a.columns.3 + b.columns.3)
    }
    public static func - (a: simd_double4x4, b: simd_double4x4) -> simd_double4x4 {
        simd_double4x4(a.columns.0 - b.columns.0, a.columns.1 - b.columns.1, a.columns.2 - b.columns.2, a.columns.3 - b.columns.3)
    }
    public static func *= (a: inout simd_double4x4, b: simd_double4x4) { a = a * b }

    public var description: String { "simd_double4x4([\(columns.0), \(columns.1), \(columns.2), \(columns.3)])" }
}

/// The determinant of the 3x3 matrix with these three columns.
private func simd_double3x3Determinant(_ c: [simd_double3]) -> Double {
    c[0].x * (c[1].y * c[2].z - c[2].y * c[1].z)
        - c[1].x * (c[0].y * c[2].z - c[2].y * c[0].z)
        + c[2].x * (c[0].y * c[1].z - c[1].y * c[0].z)
}

public typealias double2x2 = simd_double2x2
public typealias double3x3 = simd_double3x3
public typealias double4x4 = simd_double4x4
public typealias matrix_double2x2 = simd_double2x2
public typealias matrix_double3x3 = simd_double3x3
public typealias matrix_double4x4 = simd_double4x4

/// The product of two matrices or of a matrix and a vector, as simd's C functions spell it.
public func simd_mul(_ a: simd_double2x2, _ b: simd_double2x2) -> simd_double2x2 { a * b }
public func simd_mul(_ m: simd_double2x2, _ v: simd_double2) -> simd_double2 { m * v }
public func simd_mul(_ a: simd_double3x3, _ b: simd_double3x3) -> simd_double3x3 { a * b }
public func simd_mul(_ m: simd_double3x3, _ v: simd_double3) -> simd_double3 { m * v }
public func simd_mul(_ a: simd_double4x4, _ b: simd_double4x4) -> simd_double4x4 { a * b }
public func simd_mul(_ m: simd_double4x4, _ v: simd_double4) -> simd_double4 { m * v }
public func simd_inverse(_ m: simd_double2x2) -> simd_double2x2 { m.inverse }
public func simd_inverse(_ m: simd_double3x3) -> simd_double3x3 { m.inverse }
public func simd_inverse(_ m: simd_double4x4) -> simd_double4x4 { m.inverse }
public func simd_transpose(_ m: simd_double2x2) -> simd_double2x2 { m.transpose }
public func simd_transpose(_ m: simd_double3x3) -> simd_double3x3 { m.transpose }
public func simd_transpose(_ m: simd_double4x4) -> simd_double4x4 { m.transpose }
public func simd_determinant(_ m: simd_double2x2) -> Double { m.determinant }
public func simd_determinant(_ m: simd_double3x3) -> Double { m.determinant }
public func simd_determinant(_ m: simd_double4x4) -> Double { m.determinant }
