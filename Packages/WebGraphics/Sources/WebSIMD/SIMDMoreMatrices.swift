// simd's other matrix shapes, column-major like the 3x3 and 4x4 ones: a float 2x2 and every
// shape with two to four columns of two to four rows, in floats and doubles (simd_float2x3 has
// two columns of three rows), with their products, transposes, sums and the free functions
// (simd_mul, simd_add, simd_sub, simd_transpose, simd_equal, simd_matrix_from_rows and the rest).
// Generated from one template; on macOS WebSIMDTests holds them to Apple's simd.

/// A matrix of 2 columns of 2 floats.
public struct simd_float2x2: Sendable, Equatable, CustomStringConvertible {
    public var columns: (simd_float2, simd_float2)

    public init() { columns = (.zero, .zero) }
    public init(columns: (simd_float2, simd_float2)) { self.columns = columns }
    public init(_ c0: simd_float2, _ c1: simd_float2) { columns = (c0, c1) }
    public init(_ columns: [simd_float2]) { self.init(columns[0], columns[1]) }
    /// The matrix whose rows are `rows`, each of 2 values.
    public init(rows: [simd_float2]) { self.init(simd_float2(rows[0][0], rows[1][0]), simd_float2(rows[0][1], rows[1][1])) }
    public init(diagonal d: simd_float2) { self.init(simd_float2(d.x, 0), simd_float2(0, d.y)) }
    public init(_ scalar: Float) { self.init(diagonal: simd_float2(repeating: scalar)) }

    public subscript(column: Int) -> simd_float2 {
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

    public subscript(column: Int, row: Int) -> Float {
        get { self[column][row] }
        set { self[column][row] = newValue }
    }

    public var transpose: simd_float2x2 { simd_float2x2(simd_float2(columns.0.x, columns.1.x), simd_float2(columns.0.y, columns.1.y)) }

    public var determinant: Float { columns.0.x * columns.1.y - columns.1.x * columns.0.y }

    /// The inverse (zero for a singular matrix).
    public var inverse: simd_float2x2 {
        let det = determinant
        guard det != 0 else { return simd_float2x2() }
        return simd_float2x2(simd_float2(columns.1.y, -columns.0.y) / det, simd_float2(-columns.1.x, columns.0.x) / det)
    }

    public static func == (l: simd_float2x2, r: simd_float2x2) -> Bool { l.columns.0 == r.columns.0 && l.columns.1 == r.columns.1 }

    public static func * (m: simd_float2x2, v: simd_float2) -> simd_float2 { m.columns.0 * v.x + m.columns.1 * v.y }
    public static func * (v: simd_float2, m: simd_float2x2) -> simd_float2 { simd_float2(simd_dot(v, m.columns.0), simd_dot(v, m.columns.1)) }
    public static func * (s: Float, m: simd_float2x2) -> simd_float2x2 { simd_float2x2(m.columns.0 * s, m.columns.1 * s) }
    public static func * (m: simd_float2x2, s: Float) -> simd_float2x2 { s * m }
    public static func + (a: simd_float2x2, b: simd_float2x2) -> simd_float2x2 { simd_float2x2(a.columns.0 + b.columns.0, a.columns.1 + b.columns.1) }
    public static func - (a: simd_float2x2, b: simd_float2x2) -> simd_float2x2 { simd_float2x2(a.columns.0 - b.columns.0, a.columns.1 - b.columns.1) }
    public static prefix func - (m: simd_float2x2) -> simd_float2x2 { simd_float2x2(-m.columns.0, -m.columns.1) }
    public static func += (a: inout simd_float2x2, b: simd_float2x2) { a = a + b }
    public static func -= (a: inout simd_float2x2, b: simd_float2x2) { a = a - b }
    public static func *= (a: inout simd_float2x2, s: Float) { a = a * s }
    public static func *= (a: inout simd_float2x2, b: simd_float2x2) { a = a * b }

    public var description: String { "simd_float2x2([\(columns.0), \(columns.1)])" }
}

public typealias float2x2 = simd_float2x2
public typealias matrix_float2x2 = simd_float2x2

/// A matrix of 2 columns of 3 floats.
public struct simd_float2x3: Sendable, Equatable, CustomStringConvertible {
    public var columns: (simd_float3, simd_float3)

    public init() { columns = (.zero, .zero) }
    public init(columns: (simd_float3, simd_float3)) { self.columns = columns }
    public init(_ c0: simd_float3, _ c1: simd_float3) { columns = (c0, c1) }
    public init(_ columns: [simd_float3]) { self.init(columns[0], columns[1]) }
    /// The matrix whose rows are `rows`, each of 2 values.
    public init(rows: [simd_float2]) { self.init(simd_float3(rows[0][0], rows[1][0], rows[2][0]), simd_float3(rows[0][1], rows[1][1], rows[2][1])) }

    public subscript(column: Int) -> simd_float3 {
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

    public subscript(column: Int, row: Int) -> Float {
        get { self[column][row] }
        set { self[column][row] = newValue }
    }

    public var transpose: simd_float3x2 { simd_float3x2(simd_float2(columns.0.x, columns.1.x), simd_float2(columns.0.y, columns.1.y), simd_float2(columns.0.z, columns.1.z)) }

    public static func == (l: simd_float2x3, r: simd_float2x3) -> Bool { l.columns.0 == r.columns.0 && l.columns.1 == r.columns.1 }

    public static func * (m: simd_float2x3, v: simd_float2) -> simd_float3 { m.columns.0 * v.x + m.columns.1 * v.y }
    public static func * (v: simd_float3, m: simd_float2x3) -> simd_float2 { simd_float2(simd_dot(v, m.columns.0), simd_dot(v, m.columns.1)) }
    public static func * (s: Float, m: simd_float2x3) -> simd_float2x3 { simd_float2x3(m.columns.0 * s, m.columns.1 * s) }
    public static func * (m: simd_float2x3, s: Float) -> simd_float2x3 { s * m }
    public static func + (a: simd_float2x3, b: simd_float2x3) -> simd_float2x3 { simd_float2x3(a.columns.0 + b.columns.0, a.columns.1 + b.columns.1) }
    public static func - (a: simd_float2x3, b: simd_float2x3) -> simd_float2x3 { simd_float2x3(a.columns.0 - b.columns.0, a.columns.1 - b.columns.1) }
    public static prefix func - (m: simd_float2x3) -> simd_float2x3 { simd_float2x3(-m.columns.0, -m.columns.1) }
    public static func += (a: inout simd_float2x3, b: simd_float2x3) { a = a + b }
    public static func -= (a: inout simd_float2x3, b: simd_float2x3) { a = a - b }
    public static func *= (a: inout simd_float2x3, s: Float) { a = a * s }

    public var description: String { "simd_float2x3([\(columns.0), \(columns.1)])" }
}

public typealias float2x3 = simd_float2x3
public typealias matrix_float2x3 = simd_float2x3

/// A matrix of 2 columns of 4 floats.
public struct simd_float2x4: Sendable, Equatable, CustomStringConvertible {
    public var columns: (simd_float4, simd_float4)

    public init() { columns = (.zero, .zero) }
    public init(columns: (simd_float4, simd_float4)) { self.columns = columns }
    public init(_ c0: simd_float4, _ c1: simd_float4) { columns = (c0, c1) }
    public init(_ columns: [simd_float4]) { self.init(columns[0], columns[1]) }
    /// The matrix whose rows are `rows`, each of 2 values.
    public init(rows: [simd_float2]) { self.init(simd_float4(rows[0][0], rows[1][0], rows[2][0], rows[3][0]), simd_float4(rows[0][1], rows[1][1], rows[2][1], rows[3][1])) }

    public subscript(column: Int) -> simd_float4 {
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

    public subscript(column: Int, row: Int) -> Float {
        get { self[column][row] }
        set { self[column][row] = newValue }
    }

    public var transpose: simd_float4x2 { simd_float4x2(simd_float2(columns.0.x, columns.1.x), simd_float2(columns.0.y, columns.1.y), simd_float2(columns.0.z, columns.1.z), simd_float2(columns.0.w, columns.1.w)) }

    public static func == (l: simd_float2x4, r: simd_float2x4) -> Bool { l.columns.0 == r.columns.0 && l.columns.1 == r.columns.1 }

    public static func * (m: simd_float2x4, v: simd_float2) -> simd_float4 { m.columns.0 * v.x + m.columns.1 * v.y }
    public static func * (v: simd_float4, m: simd_float2x4) -> simd_float2 { simd_float2(simd_dot(v, m.columns.0), simd_dot(v, m.columns.1)) }
    public static func * (s: Float, m: simd_float2x4) -> simd_float2x4 { simd_float2x4(m.columns.0 * s, m.columns.1 * s) }
    public static func * (m: simd_float2x4, s: Float) -> simd_float2x4 { s * m }
    public static func + (a: simd_float2x4, b: simd_float2x4) -> simd_float2x4 { simd_float2x4(a.columns.0 + b.columns.0, a.columns.1 + b.columns.1) }
    public static func - (a: simd_float2x4, b: simd_float2x4) -> simd_float2x4 { simd_float2x4(a.columns.0 - b.columns.0, a.columns.1 - b.columns.1) }
    public static prefix func - (m: simd_float2x4) -> simd_float2x4 { simd_float2x4(-m.columns.0, -m.columns.1) }
    public static func += (a: inout simd_float2x4, b: simd_float2x4) { a = a + b }
    public static func -= (a: inout simd_float2x4, b: simd_float2x4) { a = a - b }
    public static func *= (a: inout simd_float2x4, s: Float) { a = a * s }

    public var description: String { "simd_float2x4([\(columns.0), \(columns.1)])" }
}

public typealias float2x4 = simd_float2x4
public typealias matrix_float2x4 = simd_float2x4

/// A matrix of 3 columns of 2 floats.
public struct simd_float3x2: Sendable, Equatable, CustomStringConvertible {
    public var columns: (simd_float2, simd_float2, simd_float2)

    public init() { columns = (.zero, .zero, .zero) }
    public init(columns: (simd_float2, simd_float2, simd_float2)) { self.columns = columns }
    public init(_ c0: simd_float2, _ c1: simd_float2, _ c2: simd_float2) { columns = (c0, c1, c2) }
    public init(_ columns: [simd_float2]) { self.init(columns[0], columns[1], columns[2]) }
    /// The matrix whose rows are `rows`, each of 3 values.
    public init(rows: [simd_float3]) { self.init(simd_float2(rows[0][0], rows[1][0]), simd_float2(rows[0][1], rows[1][1]), simd_float2(rows[0][2], rows[1][2])) }

    public subscript(column: Int) -> simd_float2 {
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

    public subscript(column: Int, row: Int) -> Float {
        get { self[column][row] }
        set { self[column][row] = newValue }
    }

    public var transpose: simd_float2x3 { simd_float2x3(simd_float3(columns.0.x, columns.1.x, columns.2.x), simd_float3(columns.0.y, columns.1.y, columns.2.y)) }

    public static func == (l: simd_float3x2, r: simd_float3x2) -> Bool { l.columns.0 == r.columns.0 && l.columns.1 == r.columns.1 && l.columns.2 == r.columns.2 }

    public static func * (m: simd_float3x2, v: simd_float3) -> simd_float2 { m.columns.0 * v.x + m.columns.1 * v.y + m.columns.2 * v.z }
    public static func * (v: simd_float2, m: simd_float3x2) -> simd_float3 { simd_float3(simd_dot(v, m.columns.0), simd_dot(v, m.columns.1), simd_dot(v, m.columns.2)) }
    public static func * (s: Float, m: simd_float3x2) -> simd_float3x2 { simd_float3x2(m.columns.0 * s, m.columns.1 * s, m.columns.2 * s) }
    public static func * (m: simd_float3x2, s: Float) -> simd_float3x2 { s * m }
    public static func + (a: simd_float3x2, b: simd_float3x2) -> simd_float3x2 { simd_float3x2(a.columns.0 + b.columns.0, a.columns.1 + b.columns.1, a.columns.2 + b.columns.2) }
    public static func - (a: simd_float3x2, b: simd_float3x2) -> simd_float3x2 { simd_float3x2(a.columns.0 - b.columns.0, a.columns.1 - b.columns.1, a.columns.2 - b.columns.2) }
    public static prefix func - (m: simd_float3x2) -> simd_float3x2 { simd_float3x2(-m.columns.0, -m.columns.1, -m.columns.2) }
    public static func += (a: inout simd_float3x2, b: simd_float3x2) { a = a + b }
    public static func -= (a: inout simd_float3x2, b: simd_float3x2) { a = a - b }
    public static func *= (a: inout simd_float3x2, s: Float) { a = a * s }

    public var description: String { "simd_float3x2([\(columns.0), \(columns.1), \(columns.2)])" }
}

public typealias float3x2 = simd_float3x2
public typealias matrix_float3x2 = simd_float3x2

/// A matrix of 3 columns of 4 floats.
public struct simd_float3x4: Sendable, Equatable, CustomStringConvertible {
    public var columns: (simd_float4, simd_float4, simd_float4)

    public init() { columns = (.zero, .zero, .zero) }
    public init(columns: (simd_float4, simd_float4, simd_float4)) { self.columns = columns }
    public init(_ c0: simd_float4, _ c1: simd_float4, _ c2: simd_float4) { columns = (c0, c1, c2) }
    public init(_ columns: [simd_float4]) { self.init(columns[0], columns[1], columns[2]) }
    /// The matrix whose rows are `rows`, each of 3 values.
    public init(rows: [simd_float3]) { self.init(simd_float4(rows[0][0], rows[1][0], rows[2][0], rows[3][0]), simd_float4(rows[0][1], rows[1][1], rows[2][1], rows[3][1]), simd_float4(rows[0][2], rows[1][2], rows[2][2], rows[3][2])) }

    public subscript(column: Int) -> simd_float4 {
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

    public subscript(column: Int, row: Int) -> Float {
        get { self[column][row] }
        set { self[column][row] = newValue }
    }

    public var transpose: simd_float4x3 { simd_float4x3(simd_float3(columns.0.x, columns.1.x, columns.2.x), simd_float3(columns.0.y, columns.1.y, columns.2.y), simd_float3(columns.0.z, columns.1.z, columns.2.z), simd_float3(columns.0.w, columns.1.w, columns.2.w)) }

    public static func == (l: simd_float3x4, r: simd_float3x4) -> Bool { l.columns.0 == r.columns.0 && l.columns.1 == r.columns.1 && l.columns.2 == r.columns.2 }

    public static func * (m: simd_float3x4, v: simd_float3) -> simd_float4 { m.columns.0 * v.x + m.columns.1 * v.y + m.columns.2 * v.z }
    public static func * (v: simd_float4, m: simd_float3x4) -> simd_float3 { simd_float3(simd_dot(v, m.columns.0), simd_dot(v, m.columns.1), simd_dot(v, m.columns.2)) }
    public static func * (s: Float, m: simd_float3x4) -> simd_float3x4 { simd_float3x4(m.columns.0 * s, m.columns.1 * s, m.columns.2 * s) }
    public static func * (m: simd_float3x4, s: Float) -> simd_float3x4 { s * m }
    public static func + (a: simd_float3x4, b: simd_float3x4) -> simd_float3x4 { simd_float3x4(a.columns.0 + b.columns.0, a.columns.1 + b.columns.1, a.columns.2 + b.columns.2) }
    public static func - (a: simd_float3x4, b: simd_float3x4) -> simd_float3x4 { simd_float3x4(a.columns.0 - b.columns.0, a.columns.1 - b.columns.1, a.columns.2 - b.columns.2) }
    public static prefix func - (m: simd_float3x4) -> simd_float3x4 { simd_float3x4(-m.columns.0, -m.columns.1, -m.columns.2) }
    public static func += (a: inout simd_float3x4, b: simd_float3x4) { a = a + b }
    public static func -= (a: inout simd_float3x4, b: simd_float3x4) { a = a - b }
    public static func *= (a: inout simd_float3x4, s: Float) { a = a * s }

    public var description: String { "simd_float3x4([\(columns.0), \(columns.1), \(columns.2)])" }
}

public typealias float3x4 = simd_float3x4
public typealias matrix_float3x4 = simd_float3x4

/// A matrix of 4 columns of 2 floats.
public struct simd_float4x2: Sendable, Equatable, CustomStringConvertible {
    public var columns: (simd_float2, simd_float2, simd_float2, simd_float2)

    public init() { columns = (.zero, .zero, .zero, .zero) }
    public init(columns: (simd_float2, simd_float2, simd_float2, simd_float2)) { self.columns = columns }
    public init(_ c0: simd_float2, _ c1: simd_float2, _ c2: simd_float2, _ c3: simd_float2) { columns = (c0, c1, c2, c3) }
    public init(_ columns: [simd_float2]) { self.init(columns[0], columns[1], columns[2], columns[3]) }
    /// The matrix whose rows are `rows`, each of 4 values.
    public init(rows: [simd_float4]) { self.init(simd_float2(rows[0][0], rows[1][0]), simd_float2(rows[0][1], rows[1][1]), simd_float2(rows[0][2], rows[1][2]), simd_float2(rows[0][3], rows[1][3])) }

    public subscript(column: Int) -> simd_float2 {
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

    public subscript(column: Int, row: Int) -> Float {
        get { self[column][row] }
        set { self[column][row] = newValue }
    }

    public var transpose: simd_float2x4 { simd_float2x4(simd_float4(columns.0.x, columns.1.x, columns.2.x, columns.3.x), simd_float4(columns.0.y, columns.1.y, columns.2.y, columns.3.y)) }

    public static func == (l: simd_float4x2, r: simd_float4x2) -> Bool { l.columns.0 == r.columns.0 && l.columns.1 == r.columns.1 && l.columns.2 == r.columns.2 && l.columns.3 == r.columns.3 }

    public static func * (m: simd_float4x2, v: simd_float4) -> simd_float2 { m.columns.0 * v.x + m.columns.1 * v.y + m.columns.2 * v.z + m.columns.3 * v.w }
    public static func * (v: simd_float2, m: simd_float4x2) -> simd_float4 { simd_float4(simd_dot(v, m.columns.0), simd_dot(v, m.columns.1), simd_dot(v, m.columns.2), simd_dot(v, m.columns.3)) }
    public static func * (s: Float, m: simd_float4x2) -> simd_float4x2 { simd_float4x2(m.columns.0 * s, m.columns.1 * s, m.columns.2 * s, m.columns.3 * s) }
    public static func * (m: simd_float4x2, s: Float) -> simd_float4x2 { s * m }
    public static func + (a: simd_float4x2, b: simd_float4x2) -> simd_float4x2 { simd_float4x2(a.columns.0 + b.columns.0, a.columns.1 + b.columns.1, a.columns.2 + b.columns.2, a.columns.3 + b.columns.3) }
    public static func - (a: simd_float4x2, b: simd_float4x2) -> simd_float4x2 { simd_float4x2(a.columns.0 - b.columns.0, a.columns.1 - b.columns.1, a.columns.2 - b.columns.2, a.columns.3 - b.columns.3) }
    public static prefix func - (m: simd_float4x2) -> simd_float4x2 { simd_float4x2(-m.columns.0, -m.columns.1, -m.columns.2, -m.columns.3) }
    public static func += (a: inout simd_float4x2, b: simd_float4x2) { a = a + b }
    public static func -= (a: inout simd_float4x2, b: simd_float4x2) { a = a - b }
    public static func *= (a: inout simd_float4x2, s: Float) { a = a * s }

    public var description: String { "simd_float4x2([\(columns.0), \(columns.1), \(columns.2), \(columns.3)])" }
}

public typealias float4x2 = simd_float4x2
public typealias matrix_float4x2 = simd_float4x2

/// A matrix of 4 columns of 3 floats.
public struct simd_float4x3: Sendable, Equatable, CustomStringConvertible {
    public var columns: (simd_float3, simd_float3, simd_float3, simd_float3)

    public init() { columns = (.zero, .zero, .zero, .zero) }
    public init(columns: (simd_float3, simd_float3, simd_float3, simd_float3)) { self.columns = columns }
    public init(_ c0: simd_float3, _ c1: simd_float3, _ c2: simd_float3, _ c3: simd_float3) { columns = (c0, c1, c2, c3) }
    public init(_ columns: [simd_float3]) { self.init(columns[0], columns[1], columns[2], columns[3]) }
    /// The matrix whose rows are `rows`, each of 4 values.
    public init(rows: [simd_float4]) { self.init(simd_float3(rows[0][0], rows[1][0], rows[2][0]), simd_float3(rows[0][1], rows[1][1], rows[2][1]), simd_float3(rows[0][2], rows[1][2], rows[2][2]), simd_float3(rows[0][3], rows[1][3], rows[2][3])) }

    public subscript(column: Int) -> simd_float3 {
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

    public subscript(column: Int, row: Int) -> Float {
        get { self[column][row] }
        set { self[column][row] = newValue }
    }

    public var transpose: simd_float3x4 { simd_float3x4(simd_float4(columns.0.x, columns.1.x, columns.2.x, columns.3.x), simd_float4(columns.0.y, columns.1.y, columns.2.y, columns.3.y), simd_float4(columns.0.z, columns.1.z, columns.2.z, columns.3.z)) }

    public static func == (l: simd_float4x3, r: simd_float4x3) -> Bool { l.columns.0 == r.columns.0 && l.columns.1 == r.columns.1 && l.columns.2 == r.columns.2 && l.columns.3 == r.columns.3 }

    public static func * (m: simd_float4x3, v: simd_float4) -> simd_float3 { m.columns.0 * v.x + m.columns.1 * v.y + m.columns.2 * v.z + m.columns.3 * v.w }
    public static func * (v: simd_float3, m: simd_float4x3) -> simd_float4 { simd_float4(simd_dot(v, m.columns.0), simd_dot(v, m.columns.1), simd_dot(v, m.columns.2), simd_dot(v, m.columns.3)) }
    public static func * (s: Float, m: simd_float4x3) -> simd_float4x3 { simd_float4x3(m.columns.0 * s, m.columns.1 * s, m.columns.2 * s, m.columns.3 * s) }
    public static func * (m: simd_float4x3, s: Float) -> simd_float4x3 { s * m }
    public static func + (a: simd_float4x3, b: simd_float4x3) -> simd_float4x3 { simd_float4x3(a.columns.0 + b.columns.0, a.columns.1 + b.columns.1, a.columns.2 + b.columns.2, a.columns.3 + b.columns.3) }
    public static func - (a: simd_float4x3, b: simd_float4x3) -> simd_float4x3 { simd_float4x3(a.columns.0 - b.columns.0, a.columns.1 - b.columns.1, a.columns.2 - b.columns.2, a.columns.3 - b.columns.3) }
    public static prefix func - (m: simd_float4x3) -> simd_float4x3 { simd_float4x3(-m.columns.0, -m.columns.1, -m.columns.2, -m.columns.3) }
    public static func += (a: inout simd_float4x3, b: simd_float4x3) { a = a + b }
    public static func -= (a: inout simd_float4x3, b: simd_float4x3) { a = a - b }
    public static func *= (a: inout simd_float4x3, s: Float) { a = a * s }

    public var description: String { "simd_float4x3([\(columns.0), \(columns.1), \(columns.2), \(columns.3)])" }
}

public typealias float4x3 = simd_float4x3
public typealias matrix_float4x3 = simd_float4x3

/// A matrix of 2 columns of 3 doubles.
public struct simd_double2x3: Sendable, Equatable, CustomStringConvertible {
    public var columns: (simd_double3, simd_double3)

    public init() { columns = (.zero, .zero) }
    public init(columns: (simd_double3, simd_double3)) { self.columns = columns }
    public init(_ c0: simd_double3, _ c1: simd_double3) { columns = (c0, c1) }
    public init(_ columns: [simd_double3]) { self.init(columns[0], columns[1]) }
    /// The matrix whose rows are `rows`, each of 2 values.
    public init(rows: [simd_double2]) { self.init(simd_double3(rows[0][0], rows[1][0], rows[2][0]), simd_double3(rows[0][1], rows[1][1], rows[2][1])) }

    public subscript(column: Int) -> simd_double3 {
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

    public subscript(column: Int, row: Int) -> Double {
        get { self[column][row] }
        set { self[column][row] = newValue }
    }

    public var transpose: simd_double3x2 { simd_double3x2(simd_double2(columns.0.x, columns.1.x), simd_double2(columns.0.y, columns.1.y), simd_double2(columns.0.z, columns.1.z)) }

    public static func == (l: simd_double2x3, r: simd_double2x3) -> Bool { l.columns.0 == r.columns.0 && l.columns.1 == r.columns.1 }

    public static func * (m: simd_double2x3, v: simd_double2) -> simd_double3 { m.columns.0 * v.x + m.columns.1 * v.y }
    public static func * (v: simd_double3, m: simd_double2x3) -> simd_double2 { simd_double2(simd_dot(v, m.columns.0), simd_dot(v, m.columns.1)) }
    public static func * (s: Double, m: simd_double2x3) -> simd_double2x3 { simd_double2x3(m.columns.0 * s, m.columns.1 * s) }
    public static func * (m: simd_double2x3, s: Double) -> simd_double2x3 { s * m }
    public static func + (a: simd_double2x3, b: simd_double2x3) -> simd_double2x3 { simd_double2x3(a.columns.0 + b.columns.0, a.columns.1 + b.columns.1) }
    public static func - (a: simd_double2x3, b: simd_double2x3) -> simd_double2x3 { simd_double2x3(a.columns.0 - b.columns.0, a.columns.1 - b.columns.1) }
    public static prefix func - (m: simd_double2x3) -> simd_double2x3 { simd_double2x3(-m.columns.0, -m.columns.1) }
    public static func += (a: inout simd_double2x3, b: simd_double2x3) { a = a + b }
    public static func -= (a: inout simd_double2x3, b: simd_double2x3) { a = a - b }
    public static func *= (a: inout simd_double2x3, s: Double) { a = a * s }

    public var description: String { "simd_double2x3([\(columns.0), \(columns.1)])" }
}

public typealias double2x3 = simd_double2x3
public typealias matrix_double2x3 = simd_double2x3

/// A matrix of 2 columns of 4 doubles.
public struct simd_double2x4: Sendable, Equatable, CustomStringConvertible {
    public var columns: (simd_double4, simd_double4)

    public init() { columns = (.zero, .zero) }
    public init(columns: (simd_double4, simd_double4)) { self.columns = columns }
    public init(_ c0: simd_double4, _ c1: simd_double4) { columns = (c0, c1) }
    public init(_ columns: [simd_double4]) { self.init(columns[0], columns[1]) }
    /// The matrix whose rows are `rows`, each of 2 values.
    public init(rows: [simd_double2]) { self.init(simd_double4(rows[0][0], rows[1][0], rows[2][0], rows[3][0]), simd_double4(rows[0][1], rows[1][1], rows[2][1], rows[3][1])) }

    public subscript(column: Int) -> simd_double4 {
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

    public subscript(column: Int, row: Int) -> Double {
        get { self[column][row] }
        set { self[column][row] = newValue }
    }

    public var transpose: simd_double4x2 { simd_double4x2(simd_double2(columns.0.x, columns.1.x), simd_double2(columns.0.y, columns.1.y), simd_double2(columns.0.z, columns.1.z), simd_double2(columns.0.w, columns.1.w)) }

    public static func == (l: simd_double2x4, r: simd_double2x4) -> Bool { l.columns.0 == r.columns.0 && l.columns.1 == r.columns.1 }

    public static func * (m: simd_double2x4, v: simd_double2) -> simd_double4 { m.columns.0 * v.x + m.columns.1 * v.y }
    public static func * (v: simd_double4, m: simd_double2x4) -> simd_double2 { simd_double2(simd_dot(v, m.columns.0), simd_dot(v, m.columns.1)) }
    public static func * (s: Double, m: simd_double2x4) -> simd_double2x4 { simd_double2x4(m.columns.0 * s, m.columns.1 * s) }
    public static func * (m: simd_double2x4, s: Double) -> simd_double2x4 { s * m }
    public static func + (a: simd_double2x4, b: simd_double2x4) -> simd_double2x4 { simd_double2x4(a.columns.0 + b.columns.0, a.columns.1 + b.columns.1) }
    public static func - (a: simd_double2x4, b: simd_double2x4) -> simd_double2x4 { simd_double2x4(a.columns.0 - b.columns.0, a.columns.1 - b.columns.1) }
    public static prefix func - (m: simd_double2x4) -> simd_double2x4 { simd_double2x4(-m.columns.0, -m.columns.1) }
    public static func += (a: inout simd_double2x4, b: simd_double2x4) { a = a + b }
    public static func -= (a: inout simd_double2x4, b: simd_double2x4) { a = a - b }
    public static func *= (a: inout simd_double2x4, s: Double) { a = a * s }

    public var description: String { "simd_double2x4([\(columns.0), \(columns.1)])" }
}

public typealias double2x4 = simd_double2x4
public typealias matrix_double2x4 = simd_double2x4

/// A matrix of 3 columns of 2 doubles.
public struct simd_double3x2: Sendable, Equatable, CustomStringConvertible {
    public var columns: (simd_double2, simd_double2, simd_double2)

    public init() { columns = (.zero, .zero, .zero) }
    public init(columns: (simd_double2, simd_double2, simd_double2)) { self.columns = columns }
    public init(_ c0: simd_double2, _ c1: simd_double2, _ c2: simd_double2) { columns = (c0, c1, c2) }
    public init(_ columns: [simd_double2]) { self.init(columns[0], columns[1], columns[2]) }
    /// The matrix whose rows are `rows`, each of 3 values.
    public init(rows: [simd_double3]) { self.init(simd_double2(rows[0][0], rows[1][0]), simd_double2(rows[0][1], rows[1][1]), simd_double2(rows[0][2], rows[1][2])) }

    public subscript(column: Int) -> simd_double2 {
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

    public subscript(column: Int, row: Int) -> Double {
        get { self[column][row] }
        set { self[column][row] = newValue }
    }

    public var transpose: simd_double2x3 { simd_double2x3(simd_double3(columns.0.x, columns.1.x, columns.2.x), simd_double3(columns.0.y, columns.1.y, columns.2.y)) }

    public static func == (l: simd_double3x2, r: simd_double3x2) -> Bool { l.columns.0 == r.columns.0 && l.columns.1 == r.columns.1 && l.columns.2 == r.columns.2 }

    public static func * (m: simd_double3x2, v: simd_double3) -> simd_double2 { m.columns.0 * v.x + m.columns.1 * v.y + m.columns.2 * v.z }
    public static func * (v: simd_double2, m: simd_double3x2) -> simd_double3 { simd_double3(simd_dot(v, m.columns.0), simd_dot(v, m.columns.1), simd_dot(v, m.columns.2)) }
    public static func * (s: Double, m: simd_double3x2) -> simd_double3x2 { simd_double3x2(m.columns.0 * s, m.columns.1 * s, m.columns.2 * s) }
    public static func * (m: simd_double3x2, s: Double) -> simd_double3x2 { s * m }
    public static func + (a: simd_double3x2, b: simd_double3x2) -> simd_double3x2 { simd_double3x2(a.columns.0 + b.columns.0, a.columns.1 + b.columns.1, a.columns.2 + b.columns.2) }
    public static func - (a: simd_double3x2, b: simd_double3x2) -> simd_double3x2 { simd_double3x2(a.columns.0 - b.columns.0, a.columns.1 - b.columns.1, a.columns.2 - b.columns.2) }
    public static prefix func - (m: simd_double3x2) -> simd_double3x2 { simd_double3x2(-m.columns.0, -m.columns.1, -m.columns.2) }
    public static func += (a: inout simd_double3x2, b: simd_double3x2) { a = a + b }
    public static func -= (a: inout simd_double3x2, b: simd_double3x2) { a = a - b }
    public static func *= (a: inout simd_double3x2, s: Double) { a = a * s }

    public var description: String { "simd_double3x2([\(columns.0), \(columns.1), \(columns.2)])" }
}

public typealias double3x2 = simd_double3x2
public typealias matrix_double3x2 = simd_double3x2

/// A matrix of 3 columns of 4 doubles.
public struct simd_double3x4: Sendable, Equatable, CustomStringConvertible {
    public var columns: (simd_double4, simd_double4, simd_double4)

    public init() { columns = (.zero, .zero, .zero) }
    public init(columns: (simd_double4, simd_double4, simd_double4)) { self.columns = columns }
    public init(_ c0: simd_double4, _ c1: simd_double4, _ c2: simd_double4) { columns = (c0, c1, c2) }
    public init(_ columns: [simd_double4]) { self.init(columns[0], columns[1], columns[2]) }
    /// The matrix whose rows are `rows`, each of 3 values.
    public init(rows: [simd_double3]) { self.init(simd_double4(rows[0][0], rows[1][0], rows[2][0], rows[3][0]), simd_double4(rows[0][1], rows[1][1], rows[2][1], rows[3][1]), simd_double4(rows[0][2], rows[1][2], rows[2][2], rows[3][2])) }

    public subscript(column: Int) -> simd_double4 {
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

    public subscript(column: Int, row: Int) -> Double {
        get { self[column][row] }
        set { self[column][row] = newValue }
    }

    public var transpose: simd_double4x3 { simd_double4x3(simd_double3(columns.0.x, columns.1.x, columns.2.x), simd_double3(columns.0.y, columns.1.y, columns.2.y), simd_double3(columns.0.z, columns.1.z, columns.2.z), simd_double3(columns.0.w, columns.1.w, columns.2.w)) }

    public static func == (l: simd_double3x4, r: simd_double3x4) -> Bool { l.columns.0 == r.columns.0 && l.columns.1 == r.columns.1 && l.columns.2 == r.columns.2 }

    public static func * (m: simd_double3x4, v: simd_double3) -> simd_double4 { m.columns.0 * v.x + m.columns.1 * v.y + m.columns.2 * v.z }
    public static func * (v: simd_double4, m: simd_double3x4) -> simd_double3 { simd_double3(simd_dot(v, m.columns.0), simd_dot(v, m.columns.1), simd_dot(v, m.columns.2)) }
    public static func * (s: Double, m: simd_double3x4) -> simd_double3x4 { simd_double3x4(m.columns.0 * s, m.columns.1 * s, m.columns.2 * s) }
    public static func * (m: simd_double3x4, s: Double) -> simd_double3x4 { s * m }
    public static func + (a: simd_double3x4, b: simd_double3x4) -> simd_double3x4 { simd_double3x4(a.columns.0 + b.columns.0, a.columns.1 + b.columns.1, a.columns.2 + b.columns.2) }
    public static func - (a: simd_double3x4, b: simd_double3x4) -> simd_double3x4 { simd_double3x4(a.columns.0 - b.columns.0, a.columns.1 - b.columns.1, a.columns.2 - b.columns.2) }
    public static prefix func - (m: simd_double3x4) -> simd_double3x4 { simd_double3x4(-m.columns.0, -m.columns.1, -m.columns.2) }
    public static func += (a: inout simd_double3x4, b: simd_double3x4) { a = a + b }
    public static func -= (a: inout simd_double3x4, b: simd_double3x4) { a = a - b }
    public static func *= (a: inout simd_double3x4, s: Double) { a = a * s }

    public var description: String { "simd_double3x4([\(columns.0), \(columns.1), \(columns.2)])" }
}

public typealias double3x4 = simd_double3x4
public typealias matrix_double3x4 = simd_double3x4

/// A matrix of 4 columns of 2 doubles.
public struct simd_double4x2: Sendable, Equatable, CustomStringConvertible {
    public var columns: (simd_double2, simd_double2, simd_double2, simd_double2)

    public init() { columns = (.zero, .zero, .zero, .zero) }
    public init(columns: (simd_double2, simd_double2, simd_double2, simd_double2)) { self.columns = columns }
    public init(_ c0: simd_double2, _ c1: simd_double2, _ c2: simd_double2, _ c3: simd_double2) { columns = (c0, c1, c2, c3) }
    public init(_ columns: [simd_double2]) { self.init(columns[0], columns[1], columns[2], columns[3]) }
    /// The matrix whose rows are `rows`, each of 4 values.
    public init(rows: [simd_double4]) { self.init(simd_double2(rows[0][0], rows[1][0]), simd_double2(rows[0][1], rows[1][1]), simd_double2(rows[0][2], rows[1][2]), simd_double2(rows[0][3], rows[1][3])) }

    public subscript(column: Int) -> simd_double2 {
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

    public subscript(column: Int, row: Int) -> Double {
        get { self[column][row] }
        set { self[column][row] = newValue }
    }

    public var transpose: simd_double2x4 { simd_double2x4(simd_double4(columns.0.x, columns.1.x, columns.2.x, columns.3.x), simd_double4(columns.0.y, columns.1.y, columns.2.y, columns.3.y)) }

    public static func == (l: simd_double4x2, r: simd_double4x2) -> Bool { l.columns.0 == r.columns.0 && l.columns.1 == r.columns.1 && l.columns.2 == r.columns.2 && l.columns.3 == r.columns.3 }

    public static func * (m: simd_double4x2, v: simd_double4) -> simd_double2 { m.columns.0 * v.x + m.columns.1 * v.y + m.columns.2 * v.z + m.columns.3 * v.w }
    public static func * (v: simd_double2, m: simd_double4x2) -> simd_double4 { simd_double4(simd_dot(v, m.columns.0), simd_dot(v, m.columns.1), simd_dot(v, m.columns.2), simd_dot(v, m.columns.3)) }
    public static func * (s: Double, m: simd_double4x2) -> simd_double4x2 { simd_double4x2(m.columns.0 * s, m.columns.1 * s, m.columns.2 * s, m.columns.3 * s) }
    public static func * (m: simd_double4x2, s: Double) -> simd_double4x2 { s * m }
    public static func + (a: simd_double4x2, b: simd_double4x2) -> simd_double4x2 { simd_double4x2(a.columns.0 + b.columns.0, a.columns.1 + b.columns.1, a.columns.2 + b.columns.2, a.columns.3 + b.columns.3) }
    public static func - (a: simd_double4x2, b: simd_double4x2) -> simd_double4x2 { simd_double4x2(a.columns.0 - b.columns.0, a.columns.1 - b.columns.1, a.columns.2 - b.columns.2, a.columns.3 - b.columns.3) }
    public static prefix func - (m: simd_double4x2) -> simd_double4x2 { simd_double4x2(-m.columns.0, -m.columns.1, -m.columns.2, -m.columns.3) }
    public static func += (a: inout simd_double4x2, b: simd_double4x2) { a = a + b }
    public static func -= (a: inout simd_double4x2, b: simd_double4x2) { a = a - b }
    public static func *= (a: inout simd_double4x2, s: Double) { a = a * s }

    public var description: String { "simd_double4x2([\(columns.0), \(columns.1), \(columns.2), \(columns.3)])" }
}

public typealias double4x2 = simd_double4x2
public typealias matrix_double4x2 = simd_double4x2

/// A matrix of 4 columns of 3 doubles.
public struct simd_double4x3: Sendable, Equatable, CustomStringConvertible {
    public var columns: (simd_double3, simd_double3, simd_double3, simd_double3)

    public init() { columns = (.zero, .zero, .zero, .zero) }
    public init(columns: (simd_double3, simd_double3, simd_double3, simd_double3)) { self.columns = columns }
    public init(_ c0: simd_double3, _ c1: simd_double3, _ c2: simd_double3, _ c3: simd_double3) { columns = (c0, c1, c2, c3) }
    public init(_ columns: [simd_double3]) { self.init(columns[0], columns[1], columns[2], columns[3]) }
    /// The matrix whose rows are `rows`, each of 4 values.
    public init(rows: [simd_double4]) { self.init(simd_double3(rows[0][0], rows[1][0], rows[2][0]), simd_double3(rows[0][1], rows[1][1], rows[2][1]), simd_double3(rows[0][2], rows[1][2], rows[2][2]), simd_double3(rows[0][3], rows[1][3], rows[2][3])) }

    public subscript(column: Int) -> simd_double3 {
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

    public subscript(column: Int, row: Int) -> Double {
        get { self[column][row] }
        set { self[column][row] = newValue }
    }

    public var transpose: simd_double3x4 { simd_double3x4(simd_double4(columns.0.x, columns.1.x, columns.2.x, columns.3.x), simd_double4(columns.0.y, columns.1.y, columns.2.y, columns.3.y), simd_double4(columns.0.z, columns.1.z, columns.2.z, columns.3.z)) }

    public static func == (l: simd_double4x3, r: simd_double4x3) -> Bool { l.columns.0 == r.columns.0 && l.columns.1 == r.columns.1 && l.columns.2 == r.columns.2 && l.columns.3 == r.columns.3 }

    public static func * (m: simd_double4x3, v: simd_double4) -> simd_double3 { m.columns.0 * v.x + m.columns.1 * v.y + m.columns.2 * v.z + m.columns.3 * v.w }
    public static func * (v: simd_double3, m: simd_double4x3) -> simd_double4 { simd_double4(simd_dot(v, m.columns.0), simd_dot(v, m.columns.1), simd_dot(v, m.columns.2), simd_dot(v, m.columns.3)) }
    public static func * (s: Double, m: simd_double4x3) -> simd_double4x3 { simd_double4x3(m.columns.0 * s, m.columns.1 * s, m.columns.2 * s, m.columns.3 * s) }
    public static func * (m: simd_double4x3, s: Double) -> simd_double4x3 { s * m }
    public static func + (a: simd_double4x3, b: simd_double4x3) -> simd_double4x3 { simd_double4x3(a.columns.0 + b.columns.0, a.columns.1 + b.columns.1, a.columns.2 + b.columns.2, a.columns.3 + b.columns.3) }
    public static func - (a: simd_double4x3, b: simd_double4x3) -> simd_double4x3 { simd_double4x3(a.columns.0 - b.columns.0, a.columns.1 - b.columns.1, a.columns.2 - b.columns.2, a.columns.3 - b.columns.3) }
    public static prefix func - (m: simd_double4x3) -> simd_double4x3 { simd_double4x3(-m.columns.0, -m.columns.1, -m.columns.2, -m.columns.3) }
    public static func += (a: inout simd_double4x3, b: simd_double4x3) { a = a + b }
    public static func -= (a: inout simd_double4x3, b: simd_double4x3) { a = a - b }
    public static func *= (a: inout simd_double4x3, s: Double) { a = a * s }

    public var description: String { "simd_double4x3([\(columns.0), \(columns.1), \(columns.2), \(columns.3)])" }
}

public typealias double4x3 = simd_double4x3
public typealias matrix_double4x3 = simd_double4x3

// MARK: Products of matrices of different shapes

extension simd_float2x2 {
    public static func * (a: simd_float2x2, b: simd_float2x2) -> simd_float2x2 { simd_float2x2(a * b.columns.0, a * b.columns.1) }
    public static func * (a: simd_float2x2, b: simd_float3x2) -> simd_float3x2 { simd_float3x2(a * b.columns.0, a * b.columns.1, a * b.columns.2) }
    public static func * (a: simd_float2x2, b: simd_float4x2) -> simd_float4x2 { simd_float4x2(a * b.columns.0, a * b.columns.1, a * b.columns.2, a * b.columns.3) }
}

extension simd_float2x3 {
    public static func * (a: simd_float2x3, b: simd_float2x2) -> simd_float2x3 { simd_float2x3(a * b.columns.0, a * b.columns.1) }
    public static func * (a: simd_float2x3, b: simd_float3x2) -> simd_float3x3 { simd_float3x3(a * b.columns.0, a * b.columns.1, a * b.columns.2) }
    public static func * (a: simd_float2x3, b: simd_float4x2) -> simd_float4x3 { simd_float4x3(a * b.columns.0, a * b.columns.1, a * b.columns.2, a * b.columns.3) }
}

extension simd_float2x4 {
    public static func * (a: simd_float2x4, b: simd_float2x2) -> simd_float2x4 { simd_float2x4(a * b.columns.0, a * b.columns.1) }
    public static func * (a: simd_float2x4, b: simd_float3x2) -> simd_float3x4 { simd_float3x4(a * b.columns.0, a * b.columns.1, a * b.columns.2) }
    public static func * (a: simd_float2x4, b: simd_float4x2) -> simd_float4x4 { simd_float4x4(a * b.columns.0, a * b.columns.1, a * b.columns.2, a * b.columns.3) }
}

extension simd_float3x2 {
    public static func * (a: simd_float3x2, b: simd_float2x3) -> simd_float2x2 { simd_float2x2(a * b.columns.0, a * b.columns.1) }
    public static func * (a: simd_float3x2, b: simd_float3x3) -> simd_float3x2 { simd_float3x2(a * b.columns.0, a * b.columns.1, a * b.columns.2) }
    public static func * (a: simd_float3x2, b: simd_float4x3) -> simd_float4x2 { simd_float4x2(a * b.columns.0, a * b.columns.1, a * b.columns.2, a * b.columns.3) }
}

extension simd_float3x3 {
    public static func * (a: simd_float3x3, b: simd_float2x3) -> simd_float2x3 { simd_float2x3(a * b.columns.0, a * b.columns.1) }
    public static func * (a: simd_float3x3, b: simd_float4x3) -> simd_float4x3 { simd_float4x3(a * b.columns.0, a * b.columns.1, a * b.columns.2, a * b.columns.3) }
}

extension simd_float3x4 {
    public static func * (a: simd_float3x4, b: simd_float2x3) -> simd_float2x4 { simd_float2x4(a * b.columns.0, a * b.columns.1) }
    public static func * (a: simd_float3x4, b: simd_float3x3) -> simd_float3x4 { simd_float3x4(a * b.columns.0, a * b.columns.1, a * b.columns.2) }
    public static func * (a: simd_float3x4, b: simd_float4x3) -> simd_float4x4 { simd_float4x4(a * b.columns.0, a * b.columns.1, a * b.columns.2, a * b.columns.3) }
}

extension simd_float4x2 {
    public static func * (a: simd_float4x2, b: simd_float2x4) -> simd_float2x2 { simd_float2x2(a * b.columns.0, a * b.columns.1) }
    public static func * (a: simd_float4x2, b: simd_float3x4) -> simd_float3x2 { simd_float3x2(a * b.columns.0, a * b.columns.1, a * b.columns.2) }
    public static func * (a: simd_float4x2, b: simd_float4x4) -> simd_float4x2 { simd_float4x2(a * b.columns.0, a * b.columns.1, a * b.columns.2, a * b.columns.3) }
}

extension simd_float4x3 {
    public static func * (a: simd_float4x3, b: simd_float2x4) -> simd_float2x3 { simd_float2x3(a * b.columns.0, a * b.columns.1) }
    public static func * (a: simd_float4x3, b: simd_float3x4) -> simd_float3x3 { simd_float3x3(a * b.columns.0, a * b.columns.1, a * b.columns.2) }
    public static func * (a: simd_float4x3, b: simd_float4x4) -> simd_float4x3 { simd_float4x3(a * b.columns.0, a * b.columns.1, a * b.columns.2, a * b.columns.3) }
}

extension simd_float4x4 {
    public static func * (a: simd_float4x4, b: simd_float2x4) -> simd_float2x4 { simd_float2x4(a * b.columns.0, a * b.columns.1) }
    public static func * (a: simd_float4x4, b: simd_float3x4) -> simd_float3x4 { simd_float3x4(a * b.columns.0, a * b.columns.1, a * b.columns.2) }
}

extension simd_double2x2 {
    public static func * (a: simd_double2x2, b: simd_double3x2) -> simd_double3x2 { simd_double3x2(a * b.columns.0, a * b.columns.1, a * b.columns.2) }
    public static func * (a: simd_double2x2, b: simd_double4x2) -> simd_double4x2 { simd_double4x2(a * b.columns.0, a * b.columns.1, a * b.columns.2, a * b.columns.3) }
}

extension simd_double2x3 {
    public static func * (a: simd_double2x3, b: simd_double2x2) -> simd_double2x3 { simd_double2x3(a * b.columns.0, a * b.columns.1) }
    public static func * (a: simd_double2x3, b: simd_double3x2) -> simd_double3x3 { simd_double3x3(a * b.columns.0, a * b.columns.1, a * b.columns.2) }
    public static func * (a: simd_double2x3, b: simd_double4x2) -> simd_double4x3 { simd_double4x3(a * b.columns.0, a * b.columns.1, a * b.columns.2, a * b.columns.3) }
}

extension simd_double2x4 {
    public static func * (a: simd_double2x4, b: simd_double2x2) -> simd_double2x4 { simd_double2x4(a * b.columns.0, a * b.columns.1) }
    public static func * (a: simd_double2x4, b: simd_double3x2) -> simd_double3x4 { simd_double3x4(a * b.columns.0, a * b.columns.1, a * b.columns.2) }
    public static func * (a: simd_double2x4, b: simd_double4x2) -> simd_double4x4 { simd_double4x4(a * b.columns.0, a * b.columns.1, a * b.columns.2, a * b.columns.3) }
}

extension simd_double3x2 {
    public static func * (a: simd_double3x2, b: simd_double2x3) -> simd_double2x2 { simd_double2x2(a * b.columns.0, a * b.columns.1) }
    public static func * (a: simd_double3x2, b: simd_double3x3) -> simd_double3x2 { simd_double3x2(a * b.columns.0, a * b.columns.1, a * b.columns.2) }
    public static func * (a: simd_double3x2, b: simd_double4x3) -> simd_double4x2 { simd_double4x2(a * b.columns.0, a * b.columns.1, a * b.columns.2, a * b.columns.3) }
}

extension simd_double3x3 {
    public static func * (a: simd_double3x3, b: simd_double2x3) -> simd_double2x3 { simd_double2x3(a * b.columns.0, a * b.columns.1) }
    public static func * (a: simd_double3x3, b: simd_double4x3) -> simd_double4x3 { simd_double4x3(a * b.columns.0, a * b.columns.1, a * b.columns.2, a * b.columns.3) }
}

extension simd_double3x4 {
    public static func * (a: simd_double3x4, b: simd_double2x3) -> simd_double2x4 { simd_double2x4(a * b.columns.0, a * b.columns.1) }
    public static func * (a: simd_double3x4, b: simd_double3x3) -> simd_double3x4 { simd_double3x4(a * b.columns.0, a * b.columns.1, a * b.columns.2) }
    public static func * (a: simd_double3x4, b: simd_double4x3) -> simd_double4x4 { simd_double4x4(a * b.columns.0, a * b.columns.1, a * b.columns.2, a * b.columns.3) }
}

extension simd_double4x2 {
    public static func * (a: simd_double4x2, b: simd_double2x4) -> simd_double2x2 { simd_double2x2(a * b.columns.0, a * b.columns.1) }
    public static func * (a: simd_double4x2, b: simd_double3x4) -> simd_double3x2 { simd_double3x2(a * b.columns.0, a * b.columns.1, a * b.columns.2) }
    public static func * (a: simd_double4x2, b: simd_double4x4) -> simd_double4x2 { simd_double4x2(a * b.columns.0, a * b.columns.1, a * b.columns.2, a * b.columns.3) }
}

extension simd_double4x3 {
    public static func * (a: simd_double4x3, b: simd_double2x4) -> simd_double2x3 { simd_double2x3(a * b.columns.0, a * b.columns.1) }
    public static func * (a: simd_double4x3, b: simd_double3x4) -> simd_double3x3 { simd_double3x3(a * b.columns.0, a * b.columns.1, a * b.columns.2) }
    public static func * (a: simd_double4x3, b: simd_double4x4) -> simd_double4x3 { simd_double4x3(a * b.columns.0, a * b.columns.1, a * b.columns.2, a * b.columns.3) }
}

extension simd_double4x4 {
    public static func * (a: simd_double4x4, b: simd_double2x4) -> simd_double2x4 { simd_double2x4(a * b.columns.0, a * b.columns.1) }
    public static func * (a: simd_double4x4, b: simd_double3x4) -> simd_double3x4 { simd_double3x4(a * b.columns.0, a * b.columns.1, a * b.columns.2) }
}

// MARK: Free functions

public func simd_mul(_ m: simd_float2x2, _ v: simd_float2) -> simd_float2 { m * v }
public func simd_transpose(_ m: simd_float2x2) -> simd_float2x2 { m.transpose }
public func simd_mul(_ v: simd_float2, _ m: simd_float2x2) -> simd_float2 { v * m }
public func simd_add(_ a: simd_float2x2, _ b: simd_float2x2) -> simd_float2x2 { a + b }
public func simd_sub(_ a: simd_float2x2, _ b: simd_float2x2) -> simd_float2x2 { a - b }
public func simd_equal(_ a: simd_float2x2, _ b: simd_float2x2) -> Bool { a == b }
public func simd_linear_combination(_ a: Float, _ x: simd_float2x2, _ b: Float, _ y: simd_float2x2) -> simd_float2x2 { a * x + b * y }
public func simd_almost_equal_elements(_ a: simd_float2x2, _ b: simd_float2x2, _ tolerance: Float) -> Bool { simd_reduce_max(simd_abs(a.columns.0 - b.columns.0)) <= tolerance && simd_reduce_max(simd_abs(a.columns.1 - b.columns.1)) <= tolerance }
public func simd_matrix_from_rows(_ r0: simd_float2, _ r1: simd_float2) -> simd_float2x2 { simd_float2x2(rows: [r0, r1]) }
public func simd_matrix(_ c0: simd_float2, _ c1: simd_float2) -> simd_float2x2 { simd_float2x2(c0, c1) }
public func simd_diagonal_matrix(_ d: simd_float2) -> simd_float2x2 { simd_float2x2(diagonal: d) }
public func simd_mul(_ m: simd_float2x3, _ v: simd_float2) -> simd_float3 { m * v }
public func simd_transpose(_ m: simd_float2x3) -> simd_float3x2 { m.transpose }
public func simd_mul(_ v: simd_float3, _ m: simd_float2x3) -> simd_float2 { v * m }
public func simd_add(_ a: simd_float2x3, _ b: simd_float2x3) -> simd_float2x3 { a + b }
public func simd_sub(_ a: simd_float2x3, _ b: simd_float2x3) -> simd_float2x3 { a - b }
public func simd_equal(_ a: simd_float2x3, _ b: simd_float2x3) -> Bool { a == b }
public func simd_linear_combination(_ a: Float, _ x: simd_float2x3, _ b: Float, _ y: simd_float2x3) -> simd_float2x3 { a * x + b * y }
public func simd_almost_equal_elements(_ a: simd_float2x3, _ b: simd_float2x3, _ tolerance: Float) -> Bool { simd_reduce_max(simd_abs(a.columns.0 - b.columns.0)) <= tolerance && simd_reduce_max(simd_abs(a.columns.1 - b.columns.1)) <= tolerance }
public func simd_matrix_from_rows(_ r0: simd_float2, _ r1: simd_float2, _ r2: simd_float2) -> simd_float2x3 { simd_float2x3(rows: [r0, r1, r2]) }
public func simd_matrix(_ c0: simd_float3, _ c1: simd_float3) -> simd_float2x3 { simd_float2x3(c0, c1) }
public func simd_mul(_ m: simd_float2x4, _ v: simd_float2) -> simd_float4 { m * v }
public func simd_transpose(_ m: simd_float2x4) -> simd_float4x2 { m.transpose }
public func simd_mul(_ v: simd_float4, _ m: simd_float2x4) -> simd_float2 { v * m }
public func simd_add(_ a: simd_float2x4, _ b: simd_float2x4) -> simd_float2x4 { a + b }
public func simd_sub(_ a: simd_float2x4, _ b: simd_float2x4) -> simd_float2x4 { a - b }
public func simd_equal(_ a: simd_float2x4, _ b: simd_float2x4) -> Bool { a == b }
public func simd_linear_combination(_ a: Float, _ x: simd_float2x4, _ b: Float, _ y: simd_float2x4) -> simd_float2x4 { a * x + b * y }
public func simd_almost_equal_elements(_ a: simd_float2x4, _ b: simd_float2x4, _ tolerance: Float) -> Bool { simd_reduce_max(simd_abs(a.columns.0 - b.columns.0)) <= tolerance && simd_reduce_max(simd_abs(a.columns.1 - b.columns.1)) <= tolerance }
public func simd_matrix_from_rows(_ r0: simd_float2, _ r1: simd_float2, _ r2: simd_float2, _ r3: simd_float2) -> simd_float2x4 { simd_float2x4(rows: [r0, r1, r2, r3]) }
public func simd_matrix(_ c0: simd_float4, _ c1: simd_float4) -> simd_float2x4 { simd_float2x4(c0, c1) }
public func simd_mul(_ m: simd_float3x2, _ v: simd_float3) -> simd_float2 { m * v }
public func simd_transpose(_ m: simd_float3x2) -> simd_float2x3 { m.transpose }
public func simd_mul(_ v: simd_float2, _ m: simd_float3x2) -> simd_float3 { v * m }
public func simd_add(_ a: simd_float3x2, _ b: simd_float3x2) -> simd_float3x2 { a + b }
public func simd_sub(_ a: simd_float3x2, _ b: simd_float3x2) -> simd_float3x2 { a - b }
public func simd_equal(_ a: simd_float3x2, _ b: simd_float3x2) -> Bool { a == b }
public func simd_linear_combination(_ a: Float, _ x: simd_float3x2, _ b: Float, _ y: simd_float3x2) -> simd_float3x2 { a * x + b * y }
public func simd_almost_equal_elements(_ a: simd_float3x2, _ b: simd_float3x2, _ tolerance: Float) -> Bool { simd_reduce_max(simd_abs(a.columns.0 - b.columns.0)) <= tolerance && simd_reduce_max(simd_abs(a.columns.1 - b.columns.1)) <= tolerance && simd_reduce_max(simd_abs(a.columns.2 - b.columns.2)) <= tolerance }
public func simd_matrix_from_rows(_ r0: simd_float3, _ r1: simd_float3) -> simd_float3x2 { simd_float3x2(rows: [r0, r1]) }
public func simd_matrix(_ c0: simd_float2, _ c1: simd_float2, _ c2: simd_float2) -> simd_float3x2 { simd_float3x2(c0, c1, c2) }
public func simd_mul(_ v: simd_float3, _ m: simd_float3x3) -> simd_float3 { v * m }
public func simd_add(_ a: simd_float3x3, _ b: simd_float3x3) -> simd_float3x3 { a + b }
public func simd_sub(_ a: simd_float3x3, _ b: simd_float3x3) -> simd_float3x3 { a - b }
public func simd_equal(_ a: simd_float3x3, _ b: simd_float3x3) -> Bool { a == b }
public func simd_linear_combination(_ a: Float, _ x: simd_float3x3, _ b: Float, _ y: simd_float3x3) -> simd_float3x3 { a * x + b * y }
public func simd_almost_equal_elements(_ a: simd_float3x3, _ b: simd_float3x3, _ tolerance: Float) -> Bool { simd_reduce_max(simd_abs(a.columns.0 - b.columns.0)) <= tolerance && simd_reduce_max(simd_abs(a.columns.1 - b.columns.1)) <= tolerance && simd_reduce_max(simd_abs(a.columns.2 - b.columns.2)) <= tolerance }
public func simd_matrix_from_rows(_ r0: simd_float3, _ r1: simd_float3, _ r2: simd_float3) -> simd_float3x3 { simd_float3x3(rows: [r0, r1, r2]) }
public func simd_diagonal_matrix(_ d: simd_float3) -> simd_float3x3 { simd_float3x3(diagonal: d) }
public func simd_mul(_ m: simd_float3x4, _ v: simd_float3) -> simd_float4 { m * v }
public func simd_transpose(_ m: simd_float3x4) -> simd_float4x3 { m.transpose }
public func simd_mul(_ v: simd_float4, _ m: simd_float3x4) -> simd_float3 { v * m }
public func simd_add(_ a: simd_float3x4, _ b: simd_float3x4) -> simd_float3x4 { a + b }
public func simd_sub(_ a: simd_float3x4, _ b: simd_float3x4) -> simd_float3x4 { a - b }
public func simd_equal(_ a: simd_float3x4, _ b: simd_float3x4) -> Bool { a == b }
public func simd_linear_combination(_ a: Float, _ x: simd_float3x4, _ b: Float, _ y: simd_float3x4) -> simd_float3x4 { a * x + b * y }
public func simd_almost_equal_elements(_ a: simd_float3x4, _ b: simd_float3x4, _ tolerance: Float) -> Bool { simd_reduce_max(simd_abs(a.columns.0 - b.columns.0)) <= tolerance && simd_reduce_max(simd_abs(a.columns.1 - b.columns.1)) <= tolerance && simd_reduce_max(simd_abs(a.columns.2 - b.columns.2)) <= tolerance }
public func simd_matrix_from_rows(_ r0: simd_float3, _ r1: simd_float3, _ r2: simd_float3, _ r3: simd_float3) -> simd_float3x4 { simd_float3x4(rows: [r0, r1, r2, r3]) }
public func simd_matrix(_ c0: simd_float4, _ c1: simd_float4, _ c2: simd_float4) -> simd_float3x4 { simd_float3x4(c0, c1, c2) }
public func simd_mul(_ m: simd_float4x2, _ v: simd_float4) -> simd_float2 { m * v }
public func simd_transpose(_ m: simd_float4x2) -> simd_float2x4 { m.transpose }
public func simd_mul(_ v: simd_float2, _ m: simd_float4x2) -> simd_float4 { v * m }
public func simd_add(_ a: simd_float4x2, _ b: simd_float4x2) -> simd_float4x2 { a + b }
public func simd_sub(_ a: simd_float4x2, _ b: simd_float4x2) -> simd_float4x2 { a - b }
public func simd_equal(_ a: simd_float4x2, _ b: simd_float4x2) -> Bool { a == b }
public func simd_linear_combination(_ a: Float, _ x: simd_float4x2, _ b: Float, _ y: simd_float4x2) -> simd_float4x2 { a * x + b * y }
public func simd_almost_equal_elements(_ a: simd_float4x2, _ b: simd_float4x2, _ tolerance: Float) -> Bool { simd_reduce_max(simd_abs(a.columns.0 - b.columns.0)) <= tolerance && simd_reduce_max(simd_abs(a.columns.1 - b.columns.1)) <= tolerance && simd_reduce_max(simd_abs(a.columns.2 - b.columns.2)) <= tolerance && simd_reduce_max(simd_abs(a.columns.3 - b.columns.3)) <= tolerance }
public func simd_matrix_from_rows(_ r0: simd_float4, _ r1: simd_float4) -> simd_float4x2 { simd_float4x2(rows: [r0, r1]) }
public func simd_matrix(_ c0: simd_float2, _ c1: simd_float2, _ c2: simd_float2, _ c3: simd_float2) -> simd_float4x2 { simd_float4x2(c0, c1, c2, c3) }
public func simd_mul(_ m: simd_float4x3, _ v: simd_float4) -> simd_float3 { m * v }
public func simd_transpose(_ m: simd_float4x3) -> simd_float3x4 { m.transpose }
public func simd_mul(_ v: simd_float3, _ m: simd_float4x3) -> simd_float4 { v * m }
public func simd_add(_ a: simd_float4x3, _ b: simd_float4x3) -> simd_float4x3 { a + b }
public func simd_sub(_ a: simd_float4x3, _ b: simd_float4x3) -> simd_float4x3 { a - b }
public func simd_equal(_ a: simd_float4x3, _ b: simd_float4x3) -> Bool { a == b }
public func simd_linear_combination(_ a: Float, _ x: simd_float4x3, _ b: Float, _ y: simd_float4x3) -> simd_float4x3 { a * x + b * y }
public func simd_almost_equal_elements(_ a: simd_float4x3, _ b: simd_float4x3, _ tolerance: Float) -> Bool { simd_reduce_max(simd_abs(a.columns.0 - b.columns.0)) <= tolerance && simd_reduce_max(simd_abs(a.columns.1 - b.columns.1)) <= tolerance && simd_reduce_max(simd_abs(a.columns.2 - b.columns.2)) <= tolerance && simd_reduce_max(simd_abs(a.columns.3 - b.columns.3)) <= tolerance }
public func simd_matrix_from_rows(_ r0: simd_float4, _ r1: simd_float4, _ r2: simd_float4) -> simd_float4x3 { simd_float4x3(rows: [r0, r1, r2]) }
public func simd_matrix(_ c0: simd_float3, _ c1: simd_float3, _ c2: simd_float3, _ c3: simd_float3) -> simd_float4x3 { simd_float4x3(c0, c1, c2, c3) }
public func simd_mul(_ v: simd_float4, _ m: simd_float4x4) -> simd_float4 { v * m }
public func simd_add(_ a: simd_float4x4, _ b: simd_float4x4) -> simd_float4x4 { a + b }
public func simd_sub(_ a: simd_float4x4, _ b: simd_float4x4) -> simd_float4x4 { a - b }
public func simd_equal(_ a: simd_float4x4, _ b: simd_float4x4) -> Bool { a == b }
public func simd_linear_combination(_ a: Float, _ x: simd_float4x4, _ b: Float, _ y: simd_float4x4) -> simd_float4x4 { a * x + b * y }
public func simd_almost_equal_elements(_ a: simd_float4x4, _ b: simd_float4x4, _ tolerance: Float) -> Bool { simd_reduce_max(simd_abs(a.columns.0 - b.columns.0)) <= tolerance && simd_reduce_max(simd_abs(a.columns.1 - b.columns.1)) <= tolerance && simd_reduce_max(simd_abs(a.columns.2 - b.columns.2)) <= tolerance && simd_reduce_max(simd_abs(a.columns.3 - b.columns.3)) <= tolerance }
public func simd_matrix_from_rows(_ r0: simd_float4, _ r1: simd_float4, _ r2: simd_float4, _ r3: simd_float4) -> simd_float4x4 { simd_float4x4(rows: [r0, r1, r2, r3]) }
public func simd_diagonal_matrix(_ d: simd_float4) -> simd_float4x4 { simd_float4x4(diagonal: d) }
public func simd_mul(_ v: simd_double2, _ m: simd_double2x2) -> simd_double2 { v * m }
public func simd_add(_ a: simd_double2x2, _ b: simd_double2x2) -> simd_double2x2 { a + b }
public func simd_sub(_ a: simd_double2x2, _ b: simd_double2x2) -> simd_double2x2 { a - b }
public func simd_equal(_ a: simd_double2x2, _ b: simd_double2x2) -> Bool { a == b }
public func simd_linear_combination(_ a: Double, _ x: simd_double2x2, _ b: Double, _ y: simd_double2x2) -> simd_double2x2 { a * x + b * y }
public func simd_almost_equal_elements(_ a: simd_double2x2, _ b: simd_double2x2, _ tolerance: Double) -> Bool { simd_reduce_max(simd_abs(a.columns.0 - b.columns.0)) <= tolerance && simd_reduce_max(simd_abs(a.columns.1 - b.columns.1)) <= tolerance }
public func simd_matrix_from_rows(_ r0: simd_double2, _ r1: simd_double2) -> simd_double2x2 { simd_double2x2(rows: [r0, r1]) }
public func simd_matrix(_ c0: simd_double2, _ c1: simd_double2) -> simd_double2x2 { simd_double2x2(c0, c1) }
public func simd_diagonal_matrix(_ d: simd_double2) -> simd_double2x2 { simd_double2x2(diagonal: d) }
public func simd_mul(_ m: simd_double2x3, _ v: simd_double2) -> simd_double3 { m * v }
public func simd_transpose(_ m: simd_double2x3) -> simd_double3x2 { m.transpose }
public func simd_mul(_ v: simd_double3, _ m: simd_double2x3) -> simd_double2 { v * m }
public func simd_add(_ a: simd_double2x3, _ b: simd_double2x3) -> simd_double2x3 { a + b }
public func simd_sub(_ a: simd_double2x3, _ b: simd_double2x3) -> simd_double2x3 { a - b }
public func simd_equal(_ a: simd_double2x3, _ b: simd_double2x3) -> Bool { a == b }
public func simd_linear_combination(_ a: Double, _ x: simd_double2x3, _ b: Double, _ y: simd_double2x3) -> simd_double2x3 { a * x + b * y }
public func simd_almost_equal_elements(_ a: simd_double2x3, _ b: simd_double2x3, _ tolerance: Double) -> Bool { simd_reduce_max(simd_abs(a.columns.0 - b.columns.0)) <= tolerance && simd_reduce_max(simd_abs(a.columns.1 - b.columns.1)) <= tolerance }
public func simd_matrix_from_rows(_ r0: simd_double2, _ r1: simd_double2, _ r2: simd_double2) -> simd_double2x3 { simd_double2x3(rows: [r0, r1, r2]) }
public func simd_matrix(_ c0: simd_double3, _ c1: simd_double3) -> simd_double2x3 { simd_double2x3(c0, c1) }
public func simd_mul(_ m: simd_double2x4, _ v: simd_double2) -> simd_double4 { m * v }
public func simd_transpose(_ m: simd_double2x4) -> simd_double4x2 { m.transpose }
public func simd_mul(_ v: simd_double4, _ m: simd_double2x4) -> simd_double2 { v * m }
public func simd_add(_ a: simd_double2x4, _ b: simd_double2x4) -> simd_double2x4 { a + b }
public func simd_sub(_ a: simd_double2x4, _ b: simd_double2x4) -> simd_double2x4 { a - b }
public func simd_equal(_ a: simd_double2x4, _ b: simd_double2x4) -> Bool { a == b }
public func simd_linear_combination(_ a: Double, _ x: simd_double2x4, _ b: Double, _ y: simd_double2x4) -> simd_double2x4 { a * x + b * y }
public func simd_almost_equal_elements(_ a: simd_double2x4, _ b: simd_double2x4, _ tolerance: Double) -> Bool { simd_reduce_max(simd_abs(a.columns.0 - b.columns.0)) <= tolerance && simd_reduce_max(simd_abs(a.columns.1 - b.columns.1)) <= tolerance }
public func simd_matrix_from_rows(_ r0: simd_double2, _ r1: simd_double2, _ r2: simd_double2, _ r3: simd_double2) -> simd_double2x4 { simd_double2x4(rows: [r0, r1, r2, r3]) }
public func simd_matrix(_ c0: simd_double4, _ c1: simd_double4) -> simd_double2x4 { simd_double2x4(c0, c1) }
public func simd_mul(_ m: simd_double3x2, _ v: simd_double3) -> simd_double2 { m * v }
public func simd_transpose(_ m: simd_double3x2) -> simd_double2x3 { m.transpose }
public func simd_mul(_ v: simd_double2, _ m: simd_double3x2) -> simd_double3 { v * m }
public func simd_add(_ a: simd_double3x2, _ b: simd_double3x2) -> simd_double3x2 { a + b }
public func simd_sub(_ a: simd_double3x2, _ b: simd_double3x2) -> simd_double3x2 { a - b }
public func simd_equal(_ a: simd_double3x2, _ b: simd_double3x2) -> Bool { a == b }
public func simd_linear_combination(_ a: Double, _ x: simd_double3x2, _ b: Double, _ y: simd_double3x2) -> simd_double3x2 { a * x + b * y }
public func simd_almost_equal_elements(_ a: simd_double3x2, _ b: simd_double3x2, _ tolerance: Double) -> Bool { simd_reduce_max(simd_abs(a.columns.0 - b.columns.0)) <= tolerance && simd_reduce_max(simd_abs(a.columns.1 - b.columns.1)) <= tolerance && simd_reduce_max(simd_abs(a.columns.2 - b.columns.2)) <= tolerance }
public func simd_matrix_from_rows(_ r0: simd_double3, _ r1: simd_double3) -> simd_double3x2 { simd_double3x2(rows: [r0, r1]) }
public func simd_matrix(_ c0: simd_double2, _ c1: simd_double2, _ c2: simd_double2) -> simd_double3x2 { simd_double3x2(c0, c1, c2) }
public func simd_mul(_ v: simd_double3, _ m: simd_double3x3) -> simd_double3 { v * m }
public func simd_add(_ a: simd_double3x3, _ b: simd_double3x3) -> simd_double3x3 { a + b }
public func simd_sub(_ a: simd_double3x3, _ b: simd_double3x3) -> simd_double3x3 { a - b }
public func simd_equal(_ a: simd_double3x3, _ b: simd_double3x3) -> Bool { a == b }
public func simd_linear_combination(_ a: Double, _ x: simd_double3x3, _ b: Double, _ y: simd_double3x3) -> simd_double3x3 { a * x + b * y }
public func simd_almost_equal_elements(_ a: simd_double3x3, _ b: simd_double3x3, _ tolerance: Double) -> Bool { simd_reduce_max(simd_abs(a.columns.0 - b.columns.0)) <= tolerance && simd_reduce_max(simd_abs(a.columns.1 - b.columns.1)) <= tolerance && simd_reduce_max(simd_abs(a.columns.2 - b.columns.2)) <= tolerance }
public func simd_matrix_from_rows(_ r0: simd_double3, _ r1: simd_double3, _ r2: simd_double3) -> simd_double3x3 { simd_double3x3(rows: [r0, r1, r2]) }
public func simd_matrix(_ c0: simd_double3, _ c1: simd_double3, _ c2: simd_double3) -> simd_double3x3 { simd_double3x3(c0, c1, c2) }
public func simd_diagonal_matrix(_ d: simd_double3) -> simd_double3x3 { simd_double3x3(diagonal: d) }
public func simd_mul(_ m: simd_double3x4, _ v: simd_double3) -> simd_double4 { m * v }
public func simd_transpose(_ m: simd_double3x4) -> simd_double4x3 { m.transpose }
public func simd_mul(_ v: simd_double4, _ m: simd_double3x4) -> simd_double3 { v * m }
public func simd_add(_ a: simd_double3x4, _ b: simd_double3x4) -> simd_double3x4 { a + b }
public func simd_sub(_ a: simd_double3x4, _ b: simd_double3x4) -> simd_double3x4 { a - b }
public func simd_equal(_ a: simd_double3x4, _ b: simd_double3x4) -> Bool { a == b }
public func simd_linear_combination(_ a: Double, _ x: simd_double3x4, _ b: Double, _ y: simd_double3x4) -> simd_double3x4 { a * x + b * y }
public func simd_almost_equal_elements(_ a: simd_double3x4, _ b: simd_double3x4, _ tolerance: Double) -> Bool { simd_reduce_max(simd_abs(a.columns.0 - b.columns.0)) <= tolerance && simd_reduce_max(simd_abs(a.columns.1 - b.columns.1)) <= tolerance && simd_reduce_max(simd_abs(a.columns.2 - b.columns.2)) <= tolerance }
public func simd_matrix_from_rows(_ r0: simd_double3, _ r1: simd_double3, _ r2: simd_double3, _ r3: simd_double3) -> simd_double3x4 { simd_double3x4(rows: [r0, r1, r2, r3]) }
public func simd_matrix(_ c0: simd_double4, _ c1: simd_double4, _ c2: simd_double4) -> simd_double3x4 { simd_double3x4(c0, c1, c2) }
public func simd_mul(_ m: simd_double4x2, _ v: simd_double4) -> simd_double2 { m * v }
public func simd_transpose(_ m: simd_double4x2) -> simd_double2x4 { m.transpose }
public func simd_mul(_ v: simd_double2, _ m: simd_double4x2) -> simd_double4 { v * m }
public func simd_add(_ a: simd_double4x2, _ b: simd_double4x2) -> simd_double4x2 { a + b }
public func simd_sub(_ a: simd_double4x2, _ b: simd_double4x2) -> simd_double4x2 { a - b }
public func simd_equal(_ a: simd_double4x2, _ b: simd_double4x2) -> Bool { a == b }
public func simd_linear_combination(_ a: Double, _ x: simd_double4x2, _ b: Double, _ y: simd_double4x2) -> simd_double4x2 { a * x + b * y }
public func simd_almost_equal_elements(_ a: simd_double4x2, _ b: simd_double4x2, _ tolerance: Double) -> Bool { simd_reduce_max(simd_abs(a.columns.0 - b.columns.0)) <= tolerance && simd_reduce_max(simd_abs(a.columns.1 - b.columns.1)) <= tolerance && simd_reduce_max(simd_abs(a.columns.2 - b.columns.2)) <= tolerance && simd_reduce_max(simd_abs(a.columns.3 - b.columns.3)) <= tolerance }
public func simd_matrix_from_rows(_ r0: simd_double4, _ r1: simd_double4) -> simd_double4x2 { simd_double4x2(rows: [r0, r1]) }
public func simd_matrix(_ c0: simd_double2, _ c1: simd_double2, _ c2: simd_double2, _ c3: simd_double2) -> simd_double4x2 { simd_double4x2(c0, c1, c2, c3) }
public func simd_mul(_ m: simd_double4x3, _ v: simd_double4) -> simd_double3 { m * v }
public func simd_transpose(_ m: simd_double4x3) -> simd_double3x4 { m.transpose }
public func simd_mul(_ v: simd_double3, _ m: simd_double4x3) -> simd_double4 { v * m }
public func simd_add(_ a: simd_double4x3, _ b: simd_double4x3) -> simd_double4x3 { a + b }
public func simd_sub(_ a: simd_double4x3, _ b: simd_double4x3) -> simd_double4x3 { a - b }
public func simd_equal(_ a: simd_double4x3, _ b: simd_double4x3) -> Bool { a == b }
public func simd_linear_combination(_ a: Double, _ x: simd_double4x3, _ b: Double, _ y: simd_double4x3) -> simd_double4x3 { a * x + b * y }
public func simd_almost_equal_elements(_ a: simd_double4x3, _ b: simd_double4x3, _ tolerance: Double) -> Bool { simd_reduce_max(simd_abs(a.columns.0 - b.columns.0)) <= tolerance && simd_reduce_max(simd_abs(a.columns.1 - b.columns.1)) <= tolerance && simd_reduce_max(simd_abs(a.columns.2 - b.columns.2)) <= tolerance && simd_reduce_max(simd_abs(a.columns.3 - b.columns.3)) <= tolerance }
public func simd_matrix_from_rows(_ r0: simd_double4, _ r1: simd_double4, _ r2: simd_double4) -> simd_double4x3 { simd_double4x3(rows: [r0, r1, r2]) }
public func simd_matrix(_ c0: simd_double3, _ c1: simd_double3, _ c2: simd_double3, _ c3: simd_double3) -> simd_double4x3 { simd_double4x3(c0, c1, c2, c3) }
public func simd_mul(_ v: simd_double4, _ m: simd_double4x4) -> simd_double4 { v * m }
public func simd_add(_ a: simd_double4x4, _ b: simd_double4x4) -> simd_double4x4 { a + b }
public func simd_sub(_ a: simd_double4x4, _ b: simd_double4x4) -> simd_double4x4 { a - b }
public func simd_equal(_ a: simd_double4x4, _ b: simd_double4x4) -> Bool { a == b }
public func simd_linear_combination(_ a: Double, _ x: simd_double4x4, _ b: Double, _ y: simd_double4x4) -> simd_double4x4 { a * x + b * y }
public func simd_almost_equal_elements(_ a: simd_double4x4, _ b: simd_double4x4, _ tolerance: Double) -> Bool { simd_reduce_max(simd_abs(a.columns.0 - b.columns.0)) <= tolerance && simd_reduce_max(simd_abs(a.columns.1 - b.columns.1)) <= tolerance && simd_reduce_max(simd_abs(a.columns.2 - b.columns.2)) <= tolerance && simd_reduce_max(simd_abs(a.columns.3 - b.columns.3)) <= tolerance }
public func simd_matrix_from_rows(_ r0: simd_double4, _ r1: simd_double4, _ r2: simd_double4, _ r3: simd_double4) -> simd_double4x4 { simd_double4x4(rows: [r0, r1, r2, r3]) }
public func simd_matrix(_ c0: simd_double4, _ c1: simd_double4, _ c2: simd_double4, _ c3: simd_double4) -> simd_double4x4 { simd_double4x4(c0, c1, c2, c3) }
public func simd_diagonal_matrix(_ d: simd_double4) -> simd_double4x4 { simd_double4x4(diagonal: d) }
public func simd_mul(_ a: simd_float2x2, _ b: simd_float2x2) -> simd_float2x2 { a * b }
public func simd_mul(_ a: simd_float2x2, _ b: simd_float3x2) -> simd_float3x2 { a * b }
public func simd_mul(_ a: simd_float2x2, _ b: simd_float4x2) -> simd_float4x2 { a * b }
public func simd_mul(_ a: simd_float2x3, _ b: simd_float2x2) -> simd_float2x3 { a * b }
public func simd_mul(_ a: simd_float2x3, _ b: simd_float3x2) -> simd_float3x3 { a * b }
public func simd_mul(_ a: simd_float2x3, _ b: simd_float4x2) -> simd_float4x3 { a * b }
public func simd_mul(_ a: simd_float2x4, _ b: simd_float2x2) -> simd_float2x4 { a * b }
public func simd_mul(_ a: simd_float2x4, _ b: simd_float3x2) -> simd_float3x4 { a * b }
public func simd_mul(_ a: simd_float2x4, _ b: simd_float4x2) -> simd_float4x4 { a * b }
public func simd_mul(_ a: simd_float3x2, _ b: simd_float2x3) -> simd_float2x2 { a * b }
public func simd_mul(_ a: simd_float3x2, _ b: simd_float3x3) -> simd_float3x2 { a * b }
public func simd_mul(_ a: simd_float3x2, _ b: simd_float4x3) -> simd_float4x2 { a * b }
public func simd_mul(_ a: simd_float3x3, _ b: simd_float2x3) -> simd_float2x3 { a * b }
public func simd_mul(_ a: simd_float3x3, _ b: simd_float4x3) -> simd_float4x3 { a * b }
public func simd_mul(_ a: simd_float3x4, _ b: simd_float2x3) -> simd_float2x4 { a * b }
public func simd_mul(_ a: simd_float3x4, _ b: simd_float3x3) -> simd_float3x4 { a * b }
public func simd_mul(_ a: simd_float3x4, _ b: simd_float4x3) -> simd_float4x4 { a * b }
public func simd_mul(_ a: simd_float4x2, _ b: simd_float2x4) -> simd_float2x2 { a * b }
public func simd_mul(_ a: simd_float4x2, _ b: simd_float3x4) -> simd_float3x2 { a * b }
public func simd_mul(_ a: simd_float4x2, _ b: simd_float4x4) -> simd_float4x2 { a * b }
public func simd_mul(_ a: simd_float4x3, _ b: simd_float2x4) -> simd_float2x3 { a * b }
public func simd_mul(_ a: simd_float4x3, _ b: simd_float3x4) -> simd_float3x3 { a * b }
public func simd_mul(_ a: simd_float4x3, _ b: simd_float4x4) -> simd_float4x3 { a * b }
public func simd_mul(_ a: simd_float4x4, _ b: simd_float2x4) -> simd_float2x4 { a * b }
public func simd_mul(_ a: simd_float4x4, _ b: simd_float3x4) -> simd_float3x4 { a * b }
public func simd_mul(_ a: simd_double2x2, _ b: simd_double3x2) -> simd_double3x2 { a * b }
public func simd_mul(_ a: simd_double2x2, _ b: simd_double4x2) -> simd_double4x2 { a * b }
public func simd_mul(_ a: simd_double2x3, _ b: simd_double2x2) -> simd_double2x3 { a * b }
public func simd_mul(_ a: simd_double2x3, _ b: simd_double3x2) -> simd_double3x3 { a * b }
public func simd_mul(_ a: simd_double2x3, _ b: simd_double4x2) -> simd_double4x3 { a * b }
public func simd_mul(_ a: simd_double2x4, _ b: simd_double2x2) -> simd_double2x4 { a * b }
public func simd_mul(_ a: simd_double2x4, _ b: simd_double3x2) -> simd_double3x4 { a * b }
public func simd_mul(_ a: simd_double2x4, _ b: simd_double4x2) -> simd_double4x4 { a * b }
public func simd_mul(_ a: simd_double3x2, _ b: simd_double2x3) -> simd_double2x2 { a * b }
public func simd_mul(_ a: simd_double3x2, _ b: simd_double3x3) -> simd_double3x2 { a * b }
public func simd_mul(_ a: simd_double3x2, _ b: simd_double4x3) -> simd_double4x2 { a * b }
public func simd_mul(_ a: simd_double3x3, _ b: simd_double2x3) -> simd_double2x3 { a * b }
public func simd_mul(_ a: simd_double3x3, _ b: simd_double4x3) -> simd_double4x3 { a * b }
public func simd_mul(_ a: simd_double3x4, _ b: simd_double2x3) -> simd_double2x4 { a * b }
public func simd_mul(_ a: simd_double3x4, _ b: simd_double3x3) -> simd_double3x4 { a * b }
public func simd_mul(_ a: simd_double3x4, _ b: simd_double4x3) -> simd_double4x4 { a * b }
public func simd_mul(_ a: simd_double4x2, _ b: simd_double2x4) -> simd_double2x2 { a * b }
public func simd_mul(_ a: simd_double4x2, _ b: simd_double3x4) -> simd_double3x2 { a * b }
public func simd_mul(_ a: simd_double4x2, _ b: simd_double4x4) -> simd_double4x2 { a * b }
public func simd_mul(_ a: simd_double4x3, _ b: simd_double2x4) -> simd_double2x3 { a * b }
public func simd_mul(_ a: simd_double4x3, _ b: simd_double3x4) -> simd_double3x3 { a * b }
public func simd_mul(_ a: simd_double4x3, _ b: simd_double4x4) -> simd_double4x3 { a * b }
public func simd_mul(_ a: simd_double4x4, _ b: simd_double2x4) -> simd_double2x4 { a * b }
public func simd_mul(_ a: simd_double4x4, _ b: simd_double3x4) -> simd_double3x4 { a * b }
public func simd_inverse(_ m: simd_float2x2) -> simd_float2x2 { m.inverse }
public func simd_determinant(_ m: simd_float2x2) -> Float { m.determinant }
public func matrix_multiply(_ a: simd_float2x2, _ b: simd_float2x2) -> simd_float2x2 { a * b }

public let matrix_identity_float2x2 = simd_float2x2(diagonal: simd_float2(1, 1))
public let matrix_identity_double2x2 = simd_double2x2(diagonal: simd_double2(1, 1))
public let matrix_identity_double3x3 = simd_double3x3(diagonal: simd_double3(1, 1, 1))
public let matrix_identity_double4x4 = simd_double4x4(diagonal: simd_double4(1, 1, 1, 1))
