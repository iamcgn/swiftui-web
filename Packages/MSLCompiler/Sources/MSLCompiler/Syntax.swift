// The parts of the Metal Shading Language a shader file is made of, with every type resolved as
// it is read (C++ needs the types' names to tell a declaration from an expression).

enum Scalar: String, Sendable {
    case bool, int, uint, float, half, short, ushort, char, uchar

    var isFloat: Bool { self == .float || self == .half }
    var isUnsigned: Bool { self == .uint || self == .ushort || self == .uchar }
    /// Bytes it takes in a Metal buffer.
    var size: Int {
        switch self {
        case .int, .uint, .float: return 4
        case .half, .short, .ushort: return 2
        case .bool, .char, .uchar: return 1
        }
    }
    /// The type WGSL computes with: `half` as `f32`, the small integers as 32-bit ones.
    var wgsl: String {
        switch self {
        case .float, .half: return "f32"
        case .bool: return "bool"
        case .int, .short, .char: return "i32"
        case .uint, .ushort, .uchar: return "u32"
        }
    }
    var suffix: String {
        switch wgsl {
        case "f32": return "f"
        case "i32": return "i"
        default: return "u"
        }
    }
}

enum Space: String, Sendable { case device, constant, threadgroup, thread }

struct TextureType: Hashable, Sendable {
    /// `2d`, `2d_array`, `3d`, `cube`, `cube_array`, `1d`, `2d_ms`.
    var dimension: String
    var isDepth: Bool
    var sample: Scalar
    /// `sample`, `read`, `write` or `read_write`.
    var access: String

    var isStorage: Bool { access == "write" || access == "read_write" }
}

indirect enum MType: Hashable, Sendable {
    case void, auto, sampler
    case scalar(Scalar)
    case vector(Scalar, Int)
    case packed(Scalar, Int)
    /// Columns, then rows.
    case matrix(Scalar, Int, Int)
    case array(MType, Int)
    case structure(String)
    case atomic(Scalar)
    case texture(TextureType)
    case pointer(MType, Space, isReference: Bool, isConst: Bool)

    static let bool = MType.scalar(.bool), int = MType.scalar(.int), uint = MType.scalar(.uint), float = MType.scalar(.float)

    /// The scalar and how many of them, for a number or a vector.
    var components: (scalar: Scalar, count: Int)? {
        switch self {
        case .scalar(let s): return (s, 1)
        case .vector(let s, let n), .packed(let s, let n): return (s, n)
        case .atomic(let s): return (s, 1)
        default: return nil
        }
    }

    /// The vector of a scalar, or the scalar itself for one.
    static func of(_ scalar: Scalar, _ count: Int) -> MType { count == 1 ? .scalar(scalar) : .vector(scalar, count) }
}

struct Attribute: Sendable {
    var name: String
    var arguments: [Expr]
    /// The first argument's text (`flat`, `locn0`, `any`).
    var text: String
}

final class Expr: Sendable {
    indirect enum Kind: Sendable {
        case int(Int, unsigned: Bool)
        case float(String, half: Bool)
        case bool(Bool)
        case ident(String)
        case member(Expr, String, arrow: Bool)
        case index(Expr, Expr)
        case call(String, [MType], [Expr])
        case method(Expr, String, [Expr])
        case construct(MType, [Expr])
        case list([(String?, Expr)])
        case prefix(String, Expr)
        case postfix(String, Expr)
        case binary(String, Expr, Expr)
        case assign(String, Expr, Expr)
        case ternary(Expr, Expr, Expr)
        case comma(Expr, Expr)
        case sizeOf(MType)
    }
    let kind: Kind
    let line: Int
    init(_ kind: Kind, _ line: Int) {
        self.kind = kind
        self.line = line
    }
}

struct VariableDecl: Sendable {
    var name: String
    var type: MType
    var value: Expr?
    var isConst: Bool
    var space: Space
    var line: Int
}

indirect enum Stmt: Sendable {
    case variables([VariableDecl])
    case sampler(String, MSLSampler)
    case expression(Expr)
    case branch(Expr, Stmt, Stmt?)
    case loop(start: Stmt?, condition: Expr?, step: Expr?, body: Stmt)
    case doWhile(Stmt, Expr)
    case choose(Expr, [(values: [Expr], isDefault: Bool, body: [Stmt])])
    case give(Expr?, line: Int)
    case leave, next
    case block([Stmt])
}

struct Field: Sendable {
    var name: String
    var type: MType
    var attributes: [Attribute]
    func attribute(_ name: String) -> Attribute? { attributes.first { $0.name == name } }
}

struct Parameter: Sendable {
    var name: String
    var type: MType
    var attributes: [Attribute]
    var value: Expr?
    func attribute(_ name: String) -> Attribute? { attributes.first { $0.name == name } }
}

struct Function: Sendable {
    var name: String
    var stage: MSLStage?
    var returns: MType
    var returnAttributes: [Attribute]
    var parameters: [Parameter]
    var body: [Stmt]
    var line: Int
    /// Whether it's a method that leaves its struct as it was.
    var isConst = false
}

public enum MSLStage: String, Sendable { case vertex, fragment, kernel }

/// A sampler the shader declares itself.
public struct MSLSampler: Hashable, Sendable {
    public enum Address: String, Sendable { case clampToEdge = "clamp_to_edge", repeats = "repeat", mirrored = "mirrored_repeat", clampToZero = "clamp_to_zero", clampToBorder = "clamp_to_border" }
    public var magLinear = false
    public var minLinear = false
    /// nil when the texture's first level is all it reads.
    public var mipLinear: Bool?
    public var s = Address.clampToEdge
    public var t = Address.clampToEdge
    public var r = Address.clampToEdge
    /// Whether coordinates run over the texture's pixels.
    public var pixelCoordinates = false
    /// `less`, `less_equal`…, for one that compares depths.
    public var compare: String?
    public var anisotropy = 1
    public init() {}
}
