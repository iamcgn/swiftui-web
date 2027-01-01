// SwiftUI's shader functions from Metal to GLSL (decision 0030): the `[[ stitchable ]]` functions
// of an app's `.metal` files, written in the part of the Metal Shading Language such shaders use
// (scalars, vectors and matrices, structs, helper functions, constants, loops, Metal's maths), as
// GLSL ES 3.0 functions the WebGL painter runs over a view. Each function keeps its signature
// minus what the painter supplies itself: a layer (`SwiftUI::Layer`) becomes `_swiftui_sample`,
// and a float array (`device const float *` with its count) becomes a uniform array. A function
// that reaches for what GLSL has no form of (images, raw data, pointers, `as_type`, templates)
// is left out with the reason, and the view draws without it, as before.
//
// The two languages differ most in literals: Metal converts an integer to a float where one is
// wanted, GLSL ES does not. An integer literal stays an integer where its neighbours are integers
// (an index, an integer declaration, an operand beside an integer variable, a bit operation) and
// becomes a float everywhere else.
//
// Pure Swift without Foundation, so the build plugin's tool and the tests share it.

/// What a stitchable function takes, in order, after translation.
public enum MetalShaderParameter: String, Sendable, Equatable {
    /// The pixel's position in the view (`float2 position`), always first.
    case position
    /// The pixel's colour (`half4 color`): a colour effect.
    case color
    /// The view's rendered layer (`SwiftUI::Layer layer`): a layer effect.
    case layer
    case float, float2, float3, float4
    case int
    /// A uniform float array and its count (`device const float *values, int count`).
    case floatArray
    /// A uniform colour array and its count (`device const half4 *colors, int count`).
    case colorArray
}

/// One stitchable function, translated.
public struct MetalShaderFunction: Sendable, Equatable {
    /// The function's name in the Metal source (what `ShaderLibrary` calls it by).
    public let name: String
    /// The GLSL name of its entry point.
    public let entry: String
    /// What it returns: a colour (`half4`, a colour or layer effect, or a fill) or a position
    /// (`float2`, a distortion effect).
    public let returnsColor: Bool
    /// What it takes, in order (the painter passes the first and any layer itself).
    public let parameters: [MetalShaderParameter]
    /// The GLSL: the file's helpers, the uniforms its arrays read, and the function.
    public let glsl: String
}

public enum MetalShaderTranslator {
    /// The size of the uniform array a float or colour array argument becomes.
    public static let arrayCapacity = 64

    /// Metal's maths that GLSL names differently or lacks, ahead of every function.
    public static let prelude = """
    float saturate(float x) { return clamp(x, 0.0, 1.0); }
    vec2 saturate(vec2 x) { return clamp(x, 0.0, 1.0); }
    vec3 saturate(vec3 x) { return clamp(x, 0.0, 1.0); }
    vec4 saturate(vec4 x) { return clamp(x, 0.0, 1.0); }
    float fmod(float x, float y) { return x - y * trunc(x / y); }
    vec2 fmod(vec2 x, vec2 y) { return x - y * trunc(x / y); }
    vec3 fmod(vec3 x, vec3 y) { return x - y * trunc(x / y); }
    vec4 fmod(vec4 x, vec4 y) { return x - y * trunc(x / y); }
    float length_squared(vec2 v) { return dot(v, v); }
    float length_squared(vec3 v) { return dot(v, v); }
    float length_squared(vec4 v) { return dot(v, v); }
    float distance_squared(vec2 a, vec2 b) { return dot(a - b, a - b); }
    float distance_squared(vec3 a, vec3 b) { return dot(a - b, a - b); }
    float fma(float a, float b, float c) { return a * b + c; }
    vec2 fma(vec2 a, vec2 b, vec2 c) { return a * b + c; }
    vec3 fma(vec3 a, vec3 b, vec3 c) { return a * b + c; }
    vec4 fma(vec4 a, vec4 b, vec4 c) { return a * b + c; }
    float select(float a, float b, bool c) { return c ? b : a; }
    vec2 select(vec2 a, vec2 b, bool c) { return c ? b : a; }
    vec3 select(vec3 a, vec3 b, bool c) { return c ? b : a; }
    vec4 select(vec4 a, vec4 b, bool c) { return c ? b : a; }
    vec2 select(vec2 a, vec2 b, bvec2 c) { return mix(a, b, c); }
    vec3 select(vec3 a, vec3 b, bvec3 c) { return mix(a, b, c); }
    vec4 select(vec4 a, vec4 b, bvec4 c) { return mix(a, b, c); }
    float copysign(float x, float y) { return abs(x) * (y < 0.0 ? -1.0 : 1.0); }
    float powr(float x, float y) { return pow(x, y); }
    """

    /// Translates every stitchable function in `source`; `skipped` names the ones left out, and why.
    public static func translate(_ source: String) -> (functions: [MetalShaderFunction], skipped: [(name: String, reason: String)]) {
        let tokens = Lexer.tokens(Self.preprocess(source))
        let items = Parser(tokens: tokens).items()
        var helpers: [String] = []
        var structNames: Set<String> = []
        for item in items {
            if case .structure(let name, _) = item { structNames.insert(name) }
        }
        var stitchable: [(name: String, returnType: String, params: [Parameter], body: [Token])] = []
        var skipped: [(name: String, reason: String)] = []
        var defines: [String] = []
        for item in items {
            switch item {
            case .define(let line):
                defines.append(line)
            case .structure(_, let tokens):
                if let text = try? Rewriter(structs: structNames).rewrite(tokens, intNames: []) { helpers.append(text) }
            case .global(var tokens):
                // A file-scope `constant` (or `constexpr`) value is a GLSL `const`.
                tokens.removeAll { $0.text == "static" }
                if let first = tokens.first, first.text == "constant" || first.text == "constexpr" {
                    tokens[0] = Token(kind: .identifier, text: "const")
                }
                if let text = try? Rewriter(structs: structNames).rewrite(tokens, intNames: [], locals: false) { helpers.append(text) }
            case .function(let name, let returnType, let params, let body, let isStitchable):
                if isStitchable {
                    stitchable.append((name, returnType, params, body))
                } else if let text = try? Rewriter(structs: structNames).function(name: name, returnType: returnType, params: params, body: body) {
                    helpers.append(text)
                }
            }
        }
        var functions: [MetalShaderFunction] = []
        for function in stitchable {
            do {
                functions.append(try Self.stitchable(function.name, function.returnType, function.params, function.body,
                                                     prelude: defines + helpers, structs: structNames))
            } catch let error as TranslationError {
                skipped.append((function.name, error.reason))
            } catch {
                skipped.append((function.name, "\(error)"))
            }
        }
        return (functions, skipped)
    }

    // MARK: Stitchable functions

    static func stitchable(_ name: String, _ returnType: String, _ params: [Parameter], _ body: [Token],
                           prelude: [String], structs: Set<String>) throws -> MetalShaderFunction {
        let returnsColor: Bool
        switch returnType {
        case "half4", "float4": returnsColor = true
        case "float2", "half2": returnsColor = false
        default: throw TranslationError("returns \(returnType), not a colour or a position")
        }
        var kinds: [MetalShaderParameter] = []
        var kept: [Parameter] = []
        var renames: [String: String] = [:]
        var uniforms: [String] = []
        var layerName: String?
        var index = 0
        var arrayCount = 0
        while index < params.count {
            let param = params[index]
            let type = param.type
            if index == 0 {
                guard type == "float2" || type == "half2" else { throw TranslationError("its first parameter isn't a float2 position") }
                kinds.append(.position)
                kept.append(Parameter(type: "float2", name: param.name, isReference: false, isPointer: false))
            } else if type == "SwiftUI::Layer" || type == "Layer" {
                kinds.append(.layer)
                layerName = param.name
            } else if param.isPointer {
                guard index + 1 < params.count, ["int", "uint", "short", "ushort"].contains(params[index + 1].type) else {
                    throw TranslationError("its array \(param.name) has no count after it")
                }
                let array = "_swiftui_a\(arrayCount)", count = "_swiftui_n\(arrayCount)"
                arrayCount += 1
                switch type {
                case "float":
                    kinds.append(.floatArray)
                    uniforms.append("uniform float \(array)[\(arrayCapacity)];")
                case "half4", "float4":
                    kinds.append(.colorArray)
                    uniforms.append("uniform vec4 \(array)[\(arrayCapacity)];")
                default:
                    throw TranslationError("its \(type) data can't be passed to the browser")
                }
                uniforms.append("uniform int \(count);")
                renames[param.name] = array
                renames[params[index + 1].name] = count
                index += 1
            } else {
                let isColor = (type == "half4" || type == "float4") && index == 1 && kinds == [.position] && returnsColor
                switch type {
                case _ where isColor:
                    kinds.append(.color)
                case "float", "half": kinds.append(.float)
                case "float2", "half2": kinds.append(.float2)
                case "float3", "half3": kinds.append(.float3)
                case "float4", "half4": kinds.append(.float4)
                case "int", "uint", "short": kinds.append(.int)
                default:
                    if type.hasPrefix("texture") { throw TranslationError("it samples an image, which isn't passed to the browser yet") }
                    throw TranslationError("its parameter \(param.name) is a \(type)")
                }
                kept.append(param)
            }
            index += 1
        }
        let entry = "_swiftui_fn_" + name
        let rewriter = Rewriter(structs: structs, renames: renames, layer: layerName)
        let text = try rewriter.function(name: entry, returnType: returnType, params: kept, body: body)
        let glsl = ([Self.prelude] + prelude + uniforms + [text]).joined(separator: "\n")
        return MetalShaderFunction(name: name, entry: entry, returnsColor: returnsColor, parameters: kinds, glsl: glsl)
    }

    /// Drops comments and the lines GLSL has no use for (includes, `using`, pragmas); keeps
    /// object-like `#define`s, which GLSL has too.
    static func preprocess(_ source: String) -> String {
        var out = ""
        var chars = Array(source.unicodeScalars)
        var i = 0
        // Comments first, keeping line breaks so `#` lines stay lines.
        var stripped: [Unicode.Scalar] = []
        while i < chars.count {
            if chars[i] == "/", i + 1 < chars.count, chars[i + 1] == "/" {
                while i < chars.count, chars[i] != "\n" { i += 1 }
            } else if chars[i] == "/", i + 1 < chars.count, chars[i + 1] == "*" {
                i += 2
                while i + 1 < chars.count, !(chars[i] == "*" && chars[i + 1] == "/") {
                    if chars[i] == "\n" { stripped.append("\n") }
                    i += 1
                }
                i += 2
            } else {
                stripped.append(chars[i])
                i += 1
            }
        }
        chars = stripped
        var line = ""
        func flush() {
            let trimmed = line.drop { $0 == " " || $0 == "\t" }
            if trimmed.hasPrefix("#") {
                if trimmed.hasPrefix("#define") { out += "\u{1}" + trimmed + "\n" }
            } else if trimmed.hasPrefix("using namespace") {
            } else {
                out += line + "\n"
            }
            line = ""
        }
        for c in chars {
            if c == "\n" { flush() } else { line.unicodeScalars.append(c) }
        }
        flush()
        return out
    }
}

struct TranslationError: Error {
    let reason: String
    init(_ reason: String) { self.reason = reason }
}

// MARK: Tokens

struct Token: Equatable {
    enum Kind { case identifier, number, symbol, define }
    let kind: Kind
    let text: String
}

enum Lexer {
    static let symbols = ["<<=", ">>=", "::", "->", "++", "--", "<<", ">>", "<=", ">=", "==", "!=", "&&", "||", "+=", "-=", "*=", "/=", "%=",
                          "&=", "|=", "^=", "[[", "]]"]

    static func tokens(_ source: String) -> [Token] {
        let chars = Array(source.unicodeScalars)
        var out: [Token] = []
        var i = 0
        func isIdentStart(_ c: Unicode.Scalar) -> Bool { c == "_" || (c >= "a" && c <= "z") || (c >= "A" && c <= "Z") }
        func isDigit(_ c: Unicode.Scalar) -> Bool { c >= "0" && c <= "9" }
        while i < chars.count {
            let c = chars[i]
            if c == "\u{1}" {
                var text = ""
                i += 1
                while i < chars.count, chars[i] != "\n" { text.unicodeScalars.append(chars[i]); i += 1 }
                out.append(Token(kind: .define, text: text))
            } else if c == " " || c == "\t" || c == "\n" || c == "\r" {
                i += 1
            } else if isIdentStart(c) {
                var text = ""
                while i < chars.count, isIdentStart(chars[i]) || isDigit(chars[i]) { text.unicodeScalars.append(chars[i]); i += 1 }
                out.append(Token(kind: .identifier, text: text))
            } else if isDigit(c) || (c == "." && i + 1 < chars.count && isDigit(chars[i + 1])) {
                var text = ""
                while i < chars.count {
                    let d = chars[i]
                    if isDigit(d) || d == "." || isIdentStart(d) { text.unicodeScalars.append(d); i += 1 }
                    else if (d == "+" || d == "-"), let last = text.unicodeScalars.last, last == "e" || last == "E", !text.hasPrefix("0x") {
                        text.unicodeScalars.append(d); i += 1
                    } else { break }
                }
                out.append(Token(kind: .number, text: text))
            } else {
                var matched = false
                for symbol in symbols {
                    let s = Array(symbol.unicodeScalars)
                    if i + s.count <= chars.count, Array(chars[i..<i + s.count]) == s {
                        out.append(Token(kind: .symbol, text: symbol))
                        i += s.count
                        matched = true
                        break
                    }
                }
                if !matched {
                    out.append(Token(kind: .symbol, text: String(c)))
                    i += 1
                }
            }
        }
        return out
    }
}

// MARK: Top-level items

struct Parameter: Equatable {
    var type: String
    var name: String
    var isReference: Bool
    var isPointer: Bool
}

enum Item {
    case define(String)
    case structure(String, [Token])
    case global([Token])
    case function(name: String, returnType: String, params: [Parameter], body: [Token], isStitchable: Bool)
}

struct Parser {
    let tokens: [Token]

    /// The file's top-level items: defines, structs, constants and functions.
    func items() -> [Item] {
        var out: [Item] = []
        var i = 0
        var stitchable = false
        while i < tokens.count {
            let token = tokens[i]
            if token.kind == .define { out.append(.define(token.text)); i += 1; continue }
            if token.text == "[[" {
                // An attribute: `[[ stitchable ]]` (others are dropped).
                var j = i + 1
                while j < tokens.count, tokens[j].text != "]]" {
                    if tokens[j].text == "stitchable" { stitchable = true }
                    j += 1
                }
                i = j + 1
                continue
            }
            if token.text == ";" { i += 1; continue }
            if token.text == "struct" {
                let name = i + 1 < tokens.count ? tokens[i + 1].text : ""
                let end = Self.statementEnd(tokens, from: i, braces: true)
                out.append(.structure(name, Array(tokens[i..<end])))
                i = end
                stitchable = false
                continue
            }
            // A function: a type, a name, a parenthesised list, then a body.
            if let open = (i..<min(tokens.count, i + 12)).first(where: { tokens[$0].text == "(" || tokens[$0].text == "=" || tokens[$0].text == ";" || tokens[$0].text == "{" }),
               tokens[open].text == "(", open >= 1, tokens[open - 1].kind == .identifier {
                let close = Self.matching(tokens, open)
                if close + 1 < tokens.count, tokens[close + 1].text == "{" {
                    let name = tokens[open - 1].text
                    let typeTokens = tokens[i..<(open - 1)].filter { !["inline", "static", "METAL_FUNC", "constexpr", "SWIFTUI_FUNC"].contains($0.text) }
                    let returnType = typeTokens.map(\.text).joined()
                    let params = Self.parameters(Array(tokens[(open + 1)..<close]))
                    let bodyEnd = Self.matching(tokens, close + 1)
                    out.append(.function(name: name, returnType: returnType, params: params, body: Array(tokens[(close + 2)..<bodyEnd]), isStitchable: stitchable))
                    i = bodyEnd + 1
                    stitchable = false
                    continue
                }
            }
            let end = Self.statementEnd(tokens, from: i, braces: false)
            out.append(.global(Array(tokens[i..<end])))
            i = end
            stitchable = false
        }
        return out
    }

    /// The index after the `;` that ends the statement starting at `from` (past a braced body).
    static func statementEnd(_ tokens: [Token], from: Int, braces: Bool) -> Int {
        var depth = 0
        var i = from
        while i < tokens.count {
            switch tokens[i].text {
            case "{", "(", "[": depth += 1
            case "}", ")", "]": depth -= 1
            case ";" where depth == 0: return i + 1
            default: break
            }
            i += 1
        }
        return tokens.count
    }

    /// The index of the bracket closing the one at `open`.
    static func matching(_ tokens: [Token], _ open: Int) -> Int {
        let pairs = ["(": ")", "{": "}", "[": "]"]
        guard let closer = pairs[tokens[open].text] else { return open }
        var depth = 0
        var i = open
        while i < tokens.count {
            if tokens[i].text == tokens[open].text { depth += 1 }
            if tokens[i].text == closer { depth -= 1; if depth == 0 { return i } }
            i += 1
        }
        return tokens.count - 1
    }

    /// `thread float &x`, `device const float *values`, `SwiftUI::Layer layer`, `float2 p [[attr]]`.
    static func parameters(_ tokens: [Token]) -> [Parameter] {
        var params: [Parameter] = []
        var current: [Token] = []
        var depth = 0
        func flush() {
            var parts = current.filter { !["thread", "device", "constant", "const", "threadgroup", "volatile"].contains($0.text) }
            if let attr = parts.firstIndex(where: { $0.text == "[[" }) { parts = Array(parts[..<attr]) }
            guard let name = parts.last(where: { $0.kind == .identifier }), parts.count >= 2 else { current = []; return }
            let isReference = parts.contains { $0.text == "&" }
            let isPointer = parts.contains { $0.text == "*" }
            let typeParts = parts.prefix { $0 != name }.filter { $0.text != "&" && $0.text != "*" }
            params.append(Parameter(type: typeParts.map(\.text).joined(), name: name.text, isReference: isReference, isPointer: isPointer))
            current = []
        }
        for token in tokens {
            if token.text == "<" || token.text == "(" { depth += 1 }
            if token.text == ">" || token.text == ")" { depth -= 1 }
            if token.text == ",", depth == 0 { flush() } else { current.append(token) }
        }
        flush()
        return params
    }
}

// MARK: Rewriting

struct Rewriter {
    let structs: Set<String>
    var renames: [String: String] = [:]
    var layer: String?

    static let types: [String: String] = [
        "half": "float", "float": "float", "double": "float",
        "half2": "vec2", "half3": "vec3", "half4": "vec4", "float2": "vec2", "float3": "vec3", "float4": "vec4",
        "int2": "ivec2", "int3": "ivec3", "int4": "ivec4", "uint2": "uvec2", "uint3": "uvec3", "uint4": "uvec4",
        "short": "int", "ushort": "uint", "short2": "ivec2", "bool2": "bvec2", "bool3": "bvec3", "bool4": "bvec4",
        "float2x2": "mat2", "float3x3": "mat3", "float4x4": "mat4", "half2x2": "mat2", "half3x3": "mat3", "half4x4": "mat4",
        "float2x3": "mat2x3", "float3x2": "mat3x2", "float2x4": "mat2x4", "float4x2": "mat4x2", "float3x4": "mat3x4", "float4x3": "mat4x3",
    ]
    static let intTypes: Set<String> = ["int", "uint", "short", "ushort", "char", "uchar"]
    static let functions: [String: String] = ["atan2": "atan", "rsqrt": "inversesqrt", "dfdx": "dFdx", "dfdy": "dFdy", "rint": "roundEven"]
    static let dropped: Set<String> = ["thread", "device", "constant", "threadgroup", "static", "inline", "METAL_FUNC", "volatile", "metal", "precise", "fast"]
    static let unsupported: Set<String> = ["as_type", "template", "typename", "reinterpret_cast", "static_cast", "atomic_int", "atomic_uint", "sampler", "texture2d"]
    /// GLSL reserved words a Metal name may be: renamed with a trailing underscore.
    static let reserved: Set<String> = ["input", "output", "filter", "sample", "texture", "active", "common", "partition", "superp", "noise",
                                        "smooth", "flat", "attribute", "varying", "lowp", "mediump", "highp", "precision", "invariant",
                                        "centroid", "layout", "uniform", "buffer", "shared", "coherent", "readonly", "writeonly", "resource",
                                        "subroutine", "patch", "external", "interface", "long", "unsigned", "fixed", "sizeof", "cast", "namespace",
                                        "using", "out", "inout", "in", "packed", "goto", "union", "enum", "typedef", "class", "this", "asm"]

    /// A function: its signature with GLSL types (references become `inout`), then its body.
    func function(name: String, returnType: String, params: [Parameter], body: [Token]) throws -> String {
        guard let ret = Self.types[returnType] ?? (returnType == "void" || returnType == "bool" || Self.intTypes.contains(returnType) || structs.contains(returnType) ? Self.glslInt(returnType) : nil) else {
            throw TranslationError("returns \(returnType)")
        }
        var ints: Set<String> = []
        var floats: Set<String> = []
        var list: [String] = []
        for param in params {
            if param.isPointer { throw TranslationError("a helper takes a pointer") }
            guard let type = Self.types[param.type] ?? (Self.intTypes.contains(param.type) || param.type == "bool" || structs.contains(param.type) ? Self.glslInt(param.type) : nil) else {
                throw TranslationError("a parameter is a \(param.type)")
            }
            if Self.intTypes.contains(param.type) { ints.insert(param.name) } else if Self.types[param.type] != nil { floats.insert(param.name) }
            list.append((param.isReference ? "inout " : "") + type + " " + Self.safe(param.name))
        }
        let text = try rewrite(body, intNames: ints, floatNames: floats)
        return "\(ret) \(Self.safe(name))(\(list.joined(separator: ", "))) {\n\(text)\n}"
    }

    static func glslInt(_ type: String) -> String {
        switch type {
        case "short", "char": return "int"
        case "ushort", "uchar": return "uint"
        default: return type
        }
    }

    static func safe(_ name: String) -> String { reserved.contains(name) ? name + "_" : name }

    /// Rewrites a run of tokens: types, Metal's names and qualifiers, literals, layer samples,
    /// brace initialisers, and the arrays the function's arguments became.
    /// `locals`: the tokens are a function's (its body, or a whole helper), whose `const` and
    /// `constexpr` locals lose the word: GLSL ES takes `const` only with a constant expression
    /// (`const vec2 p = uv * 2.0;` does not build), and a local needs no more than a name.
    func rewrite(_ input: [Token], intNames: Set<String>, floatNames: Set<String> = [], locals: Bool = true) throws -> String {
        var tokens = input
        // `layer.sample(` becomes the painter's sampler.
        if let layer {
            var out: [Token] = []
            var i = 0
            while i < tokens.count {
                if tokens[i].text == layer, i + 2 < tokens.count, tokens[i + 1].text == ".", tokens[i + 2].text == "sample" {
                    out.append(Token(kind: .identifier, text: "_swiftui_sample"))
                    i += 3
                } else if tokens[i].text == layer {
                    throw TranslationError("it uses its layer other than to sample it")
                } else {
                    out.append(tokens[i]); i += 1
                }
            }
            tokens = out
        }
        // `metal::sin` and `precise::sqrt` lose their namespace.
        var cleaned: [Token] = []
        var i = 0
        while i < tokens.count {
            let t = tokens[i]
            if Self.unsupported.contains(t.text) { throw TranslationError("it uses \(t.text)") }
            if t.text == "SwiftUI", i + 1 < tokens.count, tokens[i + 1].text == "::" { throw TranslationError("it uses SwiftUI's \(i + 2 < tokens.count ? tokens[i + 2].text : "types")") }
            if t.kind == .identifier, Self.dropped.contains(t.text) {
                i += (i + 1 < tokens.count && tokens[i + 1].text == "::") ? 2 : 1
                continue
            }
            if locals, t.text == "const" || t.text == "constexpr" { i += 1; continue }
            if t.text == "constexpr" { cleaned.append(Token(kind: .identifier, text: "const")); i += 1; continue }
            if t.text == "*" , i > 0, Self.types[tokens[i - 1].text] != nil || Self.intTypes.contains(tokens[i - 1].text) {
                throw TranslationError("it uses a pointer")
            }
            cleaned.append(t)
            i += 1
        }
        tokens = cleaned
        // Integer names: declared with an integer type in this run, plus the parameters.
        var ints = intNames
        for (k, t) in tokens.enumerated() where Self.intTypes.contains(t.text) {
            // A declaration (`int a = 0, b = 1;`), not a cast (`int(p.length)`), whose scan would
            // start inside the parentheses and run on past the statement.
            guard k + 1 < tokens.count, tokens[k + 1].kind == .identifier else { continue }
            ints.insert(tokens[k + 1].text)
            var j = k + 2
            var depth = 0
            while j < tokens.count, !(tokens[j].text == ";" && depth == 0), depth >= 0 {
                if tokens[j].text == "(" { depth += 1 } else if tokens[j].text == ")" { depth -= 1 }
                if tokens[j].text == ",", depth == 0, j + 1 < tokens.count, tokens[j + 1].kind == .identifier { ints.insert(tokens[j + 1].text) }
                j += 1
            }
        }
        for glsl in renames.values where glsl.hasPrefix("_swiftui_n") { ints.insert(glsl) }
        for (name, glsl) in renames where glsl.hasPrefix("_swiftui_n") { ints.insert(name) }
        // Float names: declared with a float, vector or matrix type, plus the parameters; and the
        // float arrays (declared `float a[N]`, or an argument's array).
        var floats = floatNames
        var floatArrays: Set<String> = Set(renames.filter { $0.value.hasPrefix("_swiftui_a") }.map(\.key))
        for (k, t) in tokens.enumerated() where Self.types[t.text] != nil {
            guard k + 1 < tokens.count, tokens[k + 1].kind == .identifier else { continue }
            if k + 2 < tokens.count, tokens[k + 2].text == "[" { floatArrays.insert(tokens[k + 1].text) } else { floats.insert(tokens[k + 1].text) }
        }
        var out: [String] = []
        var bracketDepth = 0
        var intDeclaration = false
        var caseLabel = false
        i = 0
        while i < tokens.count {
            let t = tokens[i]
            switch t.kind {
            case .define:
                out.append("\n" + t.text + "\n")
            case .identifier:
                if ints.contains(t.text), bracketDepth == 0, Self.besideFloat(tokens, i, floats: floats, floatArrays: floatArrays) {
                    out.append("float(" + (renames[t.text] ?? Self.safe(t.text)) + ")")
                } else if let renamed = renames[t.text] {
                    out.append(renamed)
                } else if let type = Self.types[t.text] {
                    out.append(type)
                } else if Self.intTypes.contains(t.text) {
                    out.append(Self.glslInt(t.text))
                    intDeclaration = true
                } else if let function = Self.functions[t.text] {
                    out.append(function)
                } else if t.text == "M_PI_F" || t.text == "M_PI_H" {
                    out.append("3.14159265358979")
                } else if t.text == "M_PI_2_F" || t.text == "M_PI_2_H" {
                    out.append("1.57079632679490")
                } else if t.text == "M_1_PI_F" {
                    out.append("0.31830988618379")
                } else if t.text == "case" {
                    caseLabel = true
                    out.append(t.text)
                } else {
                    out.append(Self.safe(t.text))
                }
            case .number:
                let text = literal(tokens, i, ints: ints, inBrackets: bracketDepth > 0, intDeclaration: intDeclaration || caseLabel)
                // `half4 total = 0;` broadcasts in Metal; GLSL wants the vector's constructor.
                if i >= 3, tokens[i - 1].text == "=", tokens[i - 2].kind == .identifier, let vector = Self.types[tokens[i - 3].text], vector.contains("vec") || vector.contains("mat"),
                   i + 1 < tokens.count, tokens[i + 1].text == ";" {
                    out.append(vector + "(" + text + ")")
                } else {
                    out.append(text)
                }
            case .symbol:
                switch t.text {
                case "[": bracketDepth += 1
                case "]": bracketDepth = max(0, bracketDepth - 1)
                case ";": intDeclaration = false
                case ":": caseLabel = false
                default: break
                }
                // `T name[N] = { ... }` and `Struct s = { ... }` become constructor calls.
                if t.text == "{", i > 0, tokens[i - 1].text == "=" {
                    let close = Parser.matching(tokens, i)
                    if let ctor = Self.initializerType(tokens, equals: i - 1, structs: structs) {
                        let inner = try Rewriter(structs: structs, renames: renames, layer: nil).rewrite(Array(tokens[(i + 1)..<close]), intNames: ints)
                        out.append(ctor + "(" + inner + ")")
                        i = close + 1
                        continue
                    }
                }
                out.append(t.text)
            }
            i += 1
        }
        return Self.join(out)
    }

    /// The constructor a brace initialiser stands for: `float[4]` for `float a[4] = {`, the struct
    /// for `S s = {`.
    static func initializerType(_ tokens: [Token], equals: Int, structs: Set<String>) -> String? {
        var j = equals - 1
        if j >= 0, tokens[j].text == "]" {
            // name [ N ] =
            guard j >= 3, tokens[j - 2].text == "[" else { return nil }
            let size = tokens[j - 1].text
            let typeName = tokens[j - 4 >= 0 ? j - 4 : 0].text
            let type = types[typeName] ?? (intTypes.contains(typeName) ? glslInt(typeName) : typeName)
            return "\(type)[\(size)]"
        }
        j -= 1   // past the name
        guard j >= 0 else { return nil }
        let typeName = tokens[j].text
        if structs.contains(typeName) { return typeName }
        if let type = types[typeName] { return type }
        return nil
    }

    /// An integer literal stays an integer beside integers, else becomes a float; suffixes go.
    func literal(_ tokens: [Token], _ i: Int, ints: Set<String>, inBrackets: Bool, intDeclaration: Bool) -> String {
        var text = tokens[i].text
        let lower = text.lowercased()
        if lower.hasPrefix("0x") { return text }
        let isFloatLiteral = text.contains(".") || ((lower.contains("e")) && !lower.hasPrefix("0x"))
        var unsigned = false
        while let last = text.last, "fFhHuUlL".contains(last) {
            if last == "u" || last == "U" { unsigned = true }
            let isHalfOrFloat = last == "f" || last == "F" || last == "h" || last == "H"
            text.removeLast()
            if isHalfOrFloat, !text.contains("."), !text.lowercased().contains("e") { text += ".0" }
        }
        if unsigned { return text + "u" }
        if isFloatLiteral || text.contains(".") {
            if text.hasPrefix(".") { text = "0" + text }
            if text.hasSuffix(".") { text += "0" }
            return text
        }
        if inBrackets || intDeclaration || Self.isIntegerContext(tokens, i, ints: ints) { return text }
        return text + ".0"
    }

    /// Whether the integer name at `i` stands beside a float in arithmetic, where GLSL needs it
    /// converted (`i * radius`).
    static func besideFloat(_ tokens: [Token], _ i: Int, floats: Set<String>, floatArrays: Set<String>) -> Bool {
        let arithmetic: Set<String> = ["+", "-", "*", "/"]
        func isFloat(_ k: Int) -> Bool {
            guard k >= 0, k < tokens.count else { return false }
            let t = tokens[k]
            if t.kind == .number { return t.text.contains(".") || "fFhH".contains(t.text.last ?? " ") }
            if t.kind == .identifier {
                // `p.x`: the member of a float vector.
                if k >= 2, tokens[k - 1].text == "." { return floats.contains(tokens[k - 2].text) }
                if k + 2 < tokens.count, tokens[k + 1].text == "." { return floats.contains(t.text) }
                return floats.contains(t.text)
            }
            if t.text == "]" {
                let open = Parser.matching(reversed: tokens, k)
                return open > 0 && floatArrays.contains(tokens[open - 1].text)
            }
            if t.text == ")" {
                let open = Parser.matching(reversed: tokens, k)
                return open > 0 && types[tokens[open - 1].text] != nil
            }
            return false
        }
        if i >= 2, arithmetic.contains(tokens[i - 1].text), isFloat(i - 2) { return true }
        if i + 2 < tokens.count, arithmetic.contains(tokens[i + 1].text) {
            // `i * radius`, `i * p.x`, `i * float2(...)`: the next operand's first token.
            var k = i + 2
            if tokens[k].kind == .identifier, k + 1 < tokens.count, tokens[k + 1].text == "(" { return types[tokens[k].text] != nil }
            if tokens[k].kind == .identifier, k + 2 < tokens.count, tokens[k + 1].text == "[" {
                return floatArrays.contains(tokens[k].text)
            }
            if tokens[k].text == "(" { k += 1 }
            return isFloat(k)
        }
        return false
    }

    static func isIntegerContext(_ tokens: [Token], _ i: Int, ints: Set<String>) -> Bool {
        let integerOps: Set<String> = ["%", "<<", ">>", "&", "|", "^", "%=", "<<=", ">>=", "&=", "|=", "^="]
        let ops: Set<String> = ["+", "-", "*", "/", "<", ">", "<=", ">=", "==", "!=", "=", "+=", "-=", "*=", "/=", "?", ":"]
        func isInt(_ k: Int) -> Bool {
            guard k >= 0, k < tokens.count else { return false }
            let t = tokens[k]
            if t.kind == .identifier { return ints.contains(t.text) || t.text.hasPrefix("_swiftui_n") }
            if t.kind == .number { return !t.text.contains(".") && !t.text.lowercased().contains("e") && !"fFhH".contains(t.text.last ?? " ") }
            if t.text == ")" || t.text == "]" {
                // `int(x)`, `uint(x)` and `a[i]` of an int array are rare; treat a closing
                // bracket as an integer only when an int cast opened it.
                let open = Parser.matching(reversed: tokens, k)
                return open > 0 && intTypes.contains(tokens[open - 1].text)
            }
            return false
        }
        if i >= 1, integerOps.contains(tokens[i - 1].text) { return true }
        if i + 1 < tokens.count, integerOps.contains(tokens[i + 1].text) { return true }
        if i >= 2, ops.contains(tokens[i - 1].text), isInt(i - 2) { return true }
        if i + 2 < tokens.count, ops.contains(tokens[i + 1].text), isInt(i + 2) { return true }
        // A unary minus: `i < -1`.
        if i >= 3, tokens[i - 1].text == "-", ops.contains(tokens[i - 2].text), isInt(i - 3) { return true }
        return false
    }

    /// Joins tokens with spaces where two words would otherwise run together.
    static func join(_ parts: [String]) -> String {
        var out = ""
        var depth = 0
        for part in parts {
            if part.hasSuffix("(") { depth += 1 }
            if part == ")" { depth = max(0, depth - 1) }
            if let last = out.unicodeScalars.last, let first = part.unicodeScalars.first,
               isWord(last), isWord(first) {
                out += " "
            }
            out += part
            if (part == ";" && depth == 0) || part == "{" || part == "}" { out += "\n" }
        }
        return out
    }

    static func isWord(_ c: Unicode.Scalar) -> Bool { c == "_" || (c >= "a" && c <= "z") || (c >= "A" && c <= "Z") || (c >= "0" && c <= "9") }
}

extension Parser {
    /// The index of the bracket opening the one closing at `close`.
    static func matching(reversed tokens: [Token], _ close: Int) -> Int {
        let pairs = [")": "(", "}": "{", "]": "["]
        guard let opener = pairs[tokens[close].text] else { return close }
        var depth = 0
        var i = close
        while i >= 0 {
            if tokens[i].text == tokens[close].text { depth += 1 }
            if tokens[i].text == opener { depth -= 1; if depth == 0 { return i } }
            i -= 1
        }
        return 0
    }
}
