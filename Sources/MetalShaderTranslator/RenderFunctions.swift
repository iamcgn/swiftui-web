// Metal's `vertex` and `fragment` functions as GLSL ES 3.0 shaders (decision 0031): what a
// render pipeline built from `makeLibrary(source:)` or `makeDefaultLibrary()` runs, translated to
// a program WebGL2 links. The entry function keeps its body; a `main()` around it supplies what
// Metal's attributes name:
//
// - `[[vertex_id]]` and `[[instance_id]]` are `gl_VertexID` and `gl_InstanceID`.
// - A `[[buffer(n)]]` pointer is read from a float texture (one float a texel, 4096 a row) by
//   index, so indexing by vertex or instance and pointer arithmetic work; the pointer itself is
//   the index of its first float.
// - A `[[buffer(n)]]` reference to a struct or a scalar is a uniform, which the device fills from
//   the bytes by Metal's layout (`MetalUniformField.offset`).
// - Each texture and sampler pair the function samples is a GLSL sampler. A sampler declared in
//   the shader (`constexpr sampler`) carries its filter and addressing; a `[[sampler(n)]]`
//   argument is the encoder's sampler state at that index. A helper that takes a texture or a
//   sampler is specialised for each pair it is called with.
// - The vertex function's returned struct is the varyings (its `[[position]]` field is
//   `gl_Position`, with Metal's clip depth of 0 to 1 moved to GL's -1 to 1); the fragment
//   function's `[[stage_in]]` struct is built from them, its `[[position]]` from `gl_FragCoord`
//   with Metal's origin at the top left.
//
// `uint` is `int` in the GLSL, so Metal's mixing of the two needs no conversions; a bit test used
// as a condition (`(vid & 1) ? a : b`) gets its comparison with zero. `half` is `float`. What
// WebGL2 has no form of is left out with the reason: compute kernels, `[[stage_in]]` vertex
// attributes (vertex descriptors), argument buffers, writes through pointers.

/// What a binding of a render function reads, by its Metal index.
public enum MetalRenderBinding: Sendable, Equatable {
    /// A `[[buffer(index)]]` pointer: the buffer's bytes as floats in the texture `texture`, from
    /// the float at the offset in the uniform `offset`.
    case bufferData(index: Int, texture: String, offset: String)
    /// A `[[buffer(index)]]` reference: the uniform `name`, filled from the bytes field by field.
    case bufferUniform(index: Int, name: String, fields: [MetalUniformField])
    /// A `[[texture(index)]]` sampled with `sampler`, as the GLSL sampler `uniform`.
    case texture(index: Int, uniform: String, sampler: MetalSamplerSpec)
    /// The width and height of the `[[texture(index)]]`'s first level, as the `ivec2` `uniform`
    /// (what `get_width()` and `get_height()` read).
    case textureSize(index: Int, uniform: String)
}

/// One uniform value read from a buffer's bytes: the GLSL uniform's name (a struct's field is
/// `name.field`), its GLSL type, where it starts in the bytes, and whether the bytes hold halves
/// (`half4` is a `vec4` read from 16-bit floats).
public struct MetalUniformField: Sendable, Equatable {
    public let name: String
    public let type: String
    public let offset: Int
    public let isHalf: Bool
    public init(name: String, type: String, offset: Int, isHalf: Bool = false) {
        self.name = name
        self.type = type
        self.offset = offset
        self.isHalf = isHalf
    }
}

/// How a texture is sampled: a sampler declared in the shader, or the encoder's at an index.
public enum MetalSamplerSpec: Sendable, Equatable, Hashable {
    case argument(Int)
    case constant(MetalSamplerDescription)
}

/// A sampler declared in the shader: its filters and addressing, as WebGL samples with them.
/// `clampToZero` is done in the shader (WebGL2 has no border colour), so it samples as
/// `clamp_to_edge` here.
public struct MetalSamplerDescription: Sendable, Equatable, Hashable {
    public enum Filter: String, Sendable { case nearest, linear }
    public enum MipFilter: String, Sendable { case none, nearest, linear }
    public enum Address: String, Sendable { case clampToEdge = "clamp_to_edge", repeatAddress = "repeat", mirroredRepeat = "mirrored_repeat", clampToZero = "clamp_to_zero" }
    public var magFilter: Filter = .nearest
    public var minFilter: Filter = .nearest
    public var mipFilter: MipFilter = .none
    public var sAddress: Address = .clampToEdge
    public var tAddress: Address = .clampToEdge
    public init() {}
}

/// A translated `vertex` or `fragment` function.
public struct MetalRenderFunction: Sendable, Equatable {
    public enum Stage: String, Sendable { case vertex, fragment }
    /// Its name in the Metal source (what `makeFunction(name:)` finds it by).
    public let name: String
    public let stage: Stage
    /// The whole shader, from `#version` to `main()`.
    public let glsl: String
    /// What it reads, by Metal index.
    public let bindings: [MetalRenderBinding]
}

extension MetalShaderTranslator {
    /// The size of a row of the float textures buffers are read from.
    public static let bufferRowFloats = 4096

    /// Translates every `vertex` and `fragment` function in `source`; `skipped` names those left
    /// out (compute kernels among them), and why.
    public static func translateRender(_ source: String) -> (functions: [MetalRenderFunction], skipped: [(name: String, reason: String)]) {
        let tokens = Lexer.tokens(preprocess(source))
        let file = RenderFile(tokens: tokens)
        var functions: [MetalRenderFunction] = []
        var skipped: [(name: String, reason: String)] = []
        for entry in file.entries {
            do {
                var translation = RenderTranslation(file: file)
                functions.append(try translation.translate(entry))
            } catch let error as TranslationError {
                skipped.append((entry.name, error.reason))
            } catch {
                skipped.append((entry.name, "\(error)"))
            }
        }
        return (functions, skipped)
    }
}

// MARK: The file

/// A struct's field: its type, name and attribute (`position`, `flat`, `color(0)`), if any.
struct RenderField: Equatable {
    var type: String
    var name: String
    var attribute: String?
}

/// A parameter with its attribute (`buffer(0)`, `vertex_id`, `stage_in`, `texture(2)`).
struct RenderParameter: Equatable {
    var type: String
    var name: String
    var isPointer: Bool
    var isReference: Bool
    var attribute: String?
}

struct RenderEntry {
    var stage: String
    var name: String
    var returnType: String
    var params: [RenderParameter]
    var body: [Token]
}

struct RenderHelper {
    var name: String
    var returnType: String
    var params: [RenderParameter]
    var body: [Token]
    /// Whether it takes a texture or a sampler, so is specialised per call.
    var takesTextures: Bool {
        params.contains { RenderTranslation.isTextureType($0.type) || $0.type == "sampler" }
    }
}

/// The file's structs, constants, file-scope samplers, helpers and entry functions.
struct RenderFile {
    var structs: [String: [RenderField]] = [:]
    var structOrder: [String] = []
    var defines: [String] = []
    var globals: [[Token]] = []
    var samplers: [String: MetalSamplerDescription] = [:]
    var helpers: [String: RenderHelper] = [:]
    var helperOrder: [String] = []
    var entries: [RenderEntry] = []

    init(tokens: [Token]) {
        var i = 0
        while i < tokens.count {
            let token = tokens[i]
            if token.kind == .define { defines.append(token.text); i += 1; continue }
            if token.text == ";" { i += 1; continue }
            if token.text == "[[" {
                i = RenderFile.skipAttribute(tokens, i)
                continue
            }
            if token.text == "struct" {
                let end = Parser.statementEnd(tokens, from: i, braces: true)
                let name = i + 1 < tokens.count ? tokens[i + 1].text : ""
                structs[name] = RenderFile.fields(Array(tokens[i..<end]))
                structOrder.append(name)
                i = end
                continue
            }
            // A function: qualifiers and a type, a name, a parenthesised list, then a body.
            if let open = (i..<min(tokens.count, i + 14)).first(where: { ["(", "=", ";", "{"].contains(tokens[$0].text) }),
               tokens[open].text == "(", open >= 1, tokens[open - 1].kind == .identifier {
                let close = Parser.matching(tokens, open)
                if close + 1 < tokens.count, tokens[close + 1].text == "{" {
                    let name = tokens[open - 1].text
                    let head = tokens[i..<(open - 1)].map(\.text)
                    let stage = head.first { ["vertex", "fragment", "kernel"].contains($0) }
                    let typeTokens = head.filter { !["inline", "static", "METAL_FUNC", "constexpr", "vertex", "fragment", "kernel"].contains($0) }
                    let returnType = typeTokens.joined()
                    let params = RenderFile.parameters(Array(tokens[(open + 1)..<close]))
                    let bodyEnd = Parser.matching(tokens, close + 1)
                    let body = Array(tokens[(close + 2)..<bodyEnd])
                    if let stage {
                        entries.append(RenderEntry(stage: stage, name: name, returnType: returnType, params: params, body: body))
                    } else {
                        helpers[name] = RenderHelper(name: name, returnType: returnType, params: params, body: body)
                        helperOrder.append(name)
                    }
                    i = bodyEnd + 1
                    continue
                }
            }
            let end = Parser.statementEnd(tokens, from: i, braces: false)
            let statement = Array(tokens[i..<end])
            if let (name, description) = RenderFile.samplerDeclaration(statement) {
                samplers[name] = description
            } else {
                globals.append(statement)
            }
            i = end
        }
    }

    /// The index after the `]]` closing the attribute at `i`.
    static func skipAttribute(_ tokens: [Token], _ i: Int) -> Int {
        var j = i + 1
        while j < tokens.count, tokens[j].text != "]]" { j += 1 }
        return j + 1
    }

    /// A struct's fields, each with its attribute.
    static func fields(_ tokens: [Token]) -> [RenderField] {
        guard let open = tokens.firstIndex(where: { $0.text == "{" }) else { return [] }
        let close = Parser.matching(tokens, open)
        var out: [RenderField] = []
        var current: [Token] = []
        for token in tokens[(open + 1)..<close] {
            if token.text == ";" {
                if let field = field(current) { out.append(contentsOf: field) }
                current = []
            } else {
                current.append(token)
            }
        }
        return out
    }

    /// `float4 position [[position]]` and `float a, b`: one field each.
    static func field(_ tokens: [Token]) -> [RenderField]? {
        var attribute: String?
        var parts: [Token] = []
        var i = 0
        while i < tokens.count {
            if tokens[i].text == "[[" {
                let end = skipAttribute(tokens, i)
                attribute = tokens[(i + 1)..<max(i + 1, end - 1)].map(\.text).joined()
                i = end
                continue
            }
            parts.append(tokens[i])
            i += 1
        }
        parts.removeAll { ["const", "constant", "device"].contains($0.text) }
        guard parts.count >= 2 else { return nil }
        let type = parts[0].text
        var names: [String] = []
        for part in parts.dropFirst() where part.kind == .identifier { names.append(part.text) }
        return names.map { RenderField(type: type, name: $0, attribute: attribute) }
    }

    /// Parameters with their attributes; `constant float2* p`, `const device float* a`,
    /// `constant Params& u`, `texture2d<float> t`.
    static func parameters(_ tokens: [Token]) -> [RenderParameter] {
        var params: [RenderParameter] = []
        var current: [Token] = []
        var depth = 0
        func flush() {
            var attribute: String?
            var parts: [Token] = []
            var i = 0
            while i < current.count {
                if current[i].text == "[[" {
                    let end = skipAttribute(current, i)
                    attribute = current[(i + 1)..<max(i + 1, end - 1)].map(\.text).joined()
                    i = end
                    continue
                }
                parts.append(current[i])
                i += 1
            }
            current = []
            parts.removeAll { ["thread", "device", "constant", "const", "threadgroup", "volatile"].contains($0.text) }
            guard let name = parts.last(where: { $0.kind == .identifier }), parts.count >= 2 else { return }
            let isPointer = parts.contains { $0.text == "*" }
            let isReference = parts.contains { $0.text == "&" }
            let typeParts = parts.prefix { $0 != name }.filter { $0.text != "&" && $0.text != "*" }
            params.append(RenderParameter(type: typeParts.map(\.text).joined(), name: name.text, isPointer: isPointer,
                                          isReference: isReference, attribute: attribute))
        }
        for token in tokens {
            if token.text == "<" || token.text == "(" || token.text == "[[" { depth += 1 }
            if token.text == ">" || token.text == ")" || token.text == "]]" { depth -= 1 }
            if token.text == ",", depth == 0 { flush() } else { current.append(token) }
        }
        flush()
        return params
    }

    /// `constexpr sampler name(filter::linear, address::repeat, ...)`: its name and description.
    static func samplerDeclaration(_ tokens: [Token]) -> (String, MetalSamplerDescription)? {
        var list = tokens.filter { !["constexpr", "constant", "static", "const"].contains($0.text) }
        if list.last?.text == ";" { list.removeLast() }
        guard list.count >= 3, list[0].text == "sampler", list[1].kind == .identifier else { return nil }
        let name = list[1].text
        var description = MetalSamplerDescription()
        guard list.count > 3, list[2].text == "(" else { return (name, description) }
        let close = Parser.matching(list, 2)
        var k = 3
        while k < close {
            // `group::value`
            if k + 2 < close, list[k + 1].text == "::" {
                apply(list[k].text, list[k + 2].text, to: &description)
                k += 3
            } else {
                k += 1
            }
        }
        return (name, description)
    }

    static func apply(_ group: String, _ value: String, to description: inout MetalSamplerDescription) {
        let filter = MetalSamplerDescription.Filter(rawValue: value)
        let address = MetalSamplerDescription.Address(rawValue: value)
        switch group {
        case "filter":
            if let filter { description.magFilter = filter; description.minFilter = filter }
        case "mag_filter":
            if let filter { description.magFilter = filter }
        case "min_filter":
            if let filter { description.minFilter = filter }
        case "mip_filter":
            if let mip = MetalSamplerDescription.MipFilter(rawValue: value) { description.mipFilter = mip }
        case "address":
            if let address { description.sAddress = address; description.tAddress = address }
        case "s_address":
            if let address { description.sAddress = address }
        case "t_address":
            if let address { description.tAddress = address }
        default:
            break
        }
    }
}

// MARK: Translating one entry function

/// A pointer in a function's scope: which buffer it reads and the type of what it points to.
struct RenderPointer {
    var buffer: Int
    var element: String
}

/// What a body's names stand for: textures by binding index, samplers, pointers.
struct RenderScope {
    var textures: [String: Int] = [:]
    var samplers: [String: MetalSamplerSpec] = [:]
    var pointers: [String: RenderPointer] = [:]
    var ints: Set<String> = []
    var floats: Set<String> = []
}

struct RenderTranslation {
    let file: RenderFile
    /// The texture and sampler pairs sampled, in order, each a GLSL sampler `<prefix>ts<n>`.
    var pairs: [(texture: Int, sampler: MetalSamplerSpec)] = []
    /// The buffers read through pointers, by index.
    var dataBuffers: Set<Int> = []
    /// Specialised helpers, by their specialised name, in the order made.
    var specialised: [(name: String, text: String)] = []
    var specialisedKeys: [String: String] = [:]
    var usesZeroClamp = false
    /// What the stage's uniforms are named from (`_mtl_vu0`, `_mtl_fts1`), so a program's two
    /// shaders never declare one name with two meanings.
    var prefix = "_mtl_"
    /// The textures whose first level's size is read, each an `ivec2` uniform `<prefix>tsz<index>`.
    var sizes: Set<Int> = []

    init(file: RenderFile) { self.file = file }

    static func isTextureType(_ type: String) -> Bool { type.hasPrefix("texture2d") || type.hasPrefix("depth2d") }

    static func structFields(_ file: RenderFile, _ name: String) throws -> [RenderField] {
        guard let fields = file.structs[name] else { throw TranslationError("its \(name) isn't a struct of the file") }
        return fields
    }

    /// Bytes and alignment of a type in a Metal buffer.
    static func layout(_ type: String) -> (size: Int, align: Int)? {
        switch type {
        case "float", "int", "uint", "bool": return (4, 4)
        case "half", "short", "ushort": return (2, 2)
        case "float2", "int2", "uint2": return (8, 8)
        case "half2": return (4, 4)
        case "float3", "float4", "int3", "int4", "uint3", "uint4": return (16, 16)
        case "half3", "half4": return (8, 8)
        case "packed_float3": return (12, 4)
        case "packed_float2": return (8, 4)
        case "packed_float4": return (16, 4)
        case "float2x2": return (16, 8)
        case "float3x3": return (48, 16)
        case "float4x4": return (64, 16)
        default: return nil
        }
    }

    /// The GLSL type a Metal value type becomes (`uint` as `int`).
    static func glslType(_ type: String) -> String? {
        switch type {
        case "uint", "ushort", "short", "char", "uchar", "int": return "int"
        case "uint2": return "ivec2"
        case "uint3": return "ivec3"
        case "uint4": return "ivec4"
        case "bool": return "bool"
        case "packed_float2": return "vec2"
        case "packed_float3": return "vec3"
        case "packed_float4": return "vec4"
        default: return Rewriter.types[type]
        }
    }

    /// Floats a pointer's element takes in a buffer (its stride) and how to load one from the
    /// float texture at an index.
    static func element(_ type: String) -> (stride: Int, load: String)? {
        switch type {
        case "float", "half": return (1, "_mtl_ld1")
        case "float2", "packed_float2": return (2, "_mtl_ld2")
        case "float3": return (4, "_mtl_ld3")
        case "packed_float3": return (3, "_mtl_ld3")
        case "float4", "packed_float4": return (4, "_mtl_ld4")
        case "int", "uint": return (1, "_mtl_ldi")
        default: return nil
        }
    }

    mutating func translate(_ entry: RenderEntry) throws -> MetalRenderFunction {
        guard entry.stage != "kernel" else { throw TranslationError("it's a compute kernel, which WebGL2 can't run") }
        let isVertex = entry.stage == "vertex"
        prefix = isVertex ? "_mtl_v" : "_mtl_f"
        var scope = RenderScope()
        var signature: [String] = []
        var arguments: [String] = []
        var uniforms: [String] = []
        var bindings: [MetalRenderBinding] = []
        var stageIn: (name: String, type: String)?
        for param in entry.params {
            let attribute = param.attribute ?? ""
            let name = Rewriter.safe(param.name)
            if attribute == "vertex_id" || attribute == "instance_id" {
                guard isVertex else { throw TranslationError("its fragment function takes [[\(attribute)]]") }
                signature.append("int " + name)
                arguments.append(attribute == "vertex_id" ? "int(gl_VertexID)" : "int(gl_InstanceID)")
                scope.ints.insert(param.name)
            } else if attribute == "stage_in" {
                guard !isVertex else { throw TranslationError("its vertex function reads vertex attributes, which aren't supported yet") }
                _ = try Self.structFields(file, param.type)
                signature.append(param.type + " " + name)
                arguments.append("_mtl_in")
                stageIn = (param.name, param.type)
            } else if let index = Self.index(attribute, "buffer") {
                if param.isPointer {
                    guard Self.element(param.type) != nil else { throw TranslationError("its buffer \(param.name) holds \(param.type), which isn't read yet") }
                    dataBuffers.insert(index)
                    scope.pointers[param.name] = RenderPointer(buffer: index, element: param.type)
                    scope.ints.insert(param.name)
                    signature.append("int " + name)
                    arguments.append("\(prefix)o\(index)")
                    bindings.append(.bufferData(index: index, texture: "\(prefix)b\(index)", offset: "\(prefix)o\(index)"))
                } else if file.structs[param.type] != nil {
                    let fields = try uniformFields(param.type, prefix: "\(prefix)u\(index)")
                    uniforms.append("uniform \(param.type) \(prefix)u\(index);")
                    signature.append(param.type + " " + name)
                    arguments.append("\(prefix)u\(index)")
                    bindings.append(.bufferUniform(index: index, name: "\(prefix)u\(index)", fields: fields))
                } else if let type = Self.glslType(param.type), Self.layout(param.type) != nil {
                    uniforms.append("uniform \(type) \(prefix)u\(index);")
                    signature.append(type + " " + name)
                    arguments.append("\(prefix)u\(index)")
                    bindings.append(.bufferUniform(index: index, name: "\(prefix)u\(index)", fields: [MetalUniformField(name: "\(prefix)u\(index)", type: type, offset: 0, isHalf: param.type.hasPrefix("half"))]))
                    if type == "int" { scope.ints.insert(param.name) } else { scope.floats.insert(param.name) }
                } else {
                    throw TranslationError("its buffer \(param.name) is a \(param.type)")
                }
            } else if let index = Self.index(attribute, "texture") {
                guard Self.isTextureType(param.type), param.type.hasPrefix("texture2d") else { throw TranslationError("its texture \(param.name) is a \(param.type), not a 2D texture") }
                scope.textures[param.name] = index
            } else if let index = Self.index(attribute, "sampler") {
                scope.samplers[param.name] = .argument(index)
            } else {
                throw TranslationError("its parameter \(param.name) has no attribute WebGL can supply")
            }
        }
        for (name, description) in file.samplers where scope.samplers[name] == nil { scope.samplers[name] = .constant(description) }

        // The entry's own body, its texture reads and pointers resolved.
        let body = try resolve(entry.body, scope: &scope)
        let rewriter = Rewriter(structs: Set(file.structs.keys))
        let bodyText = try rewriter.rewrite(Self.portable(body), intNames: scope.ints, floatNames: scope.floats)

        // The return type: the varyings' struct (vertex) or the colour (fragment).
        var varyings: [String] = []
        var mainBody: [String] = []
        let entryName = "_mtl_entry"
        let call = "\(entryName)(\(arguments.joined(separator: ", ")))"
        let returnGLSL: String
        if isVertex {
            let fields = try Self.structFields(file, entry.returnType)
            returnGLSL = entry.returnType
            mainBody.append("\(entry.returnType) _mtl_r = \(call);")
            for field in fields {
                let fieldName = Rewriter.safe(field.name)
                if field.attribute == "position" {
                    mainBody.append("gl_Position = _mtl_r.\(fieldName);")
                    mainBody.append("gl_Position.z = gl_Position.z * 2.0 - gl_Position.w;")
                } else {
                    guard let type = Self.glslType(field.type) else { throw TranslationError("its output \(field.name) is a \(field.type)") }
                    let flat = type == "int" || type.hasPrefix("ivec") || field.attribute == "flat" ? "flat " : ""
                    varyings.append("\(flat)out \(type) _mtl_v_\(field.name);")
                    mainBody.append("_mtl_v_\(field.name) = _mtl_r.\(fieldName);")
                }
            }
        } else {
            if let stageIn {
                let fields = try Self.structFields(file, stageIn.type)
                mainBody.append("\(stageIn.type) _mtl_in;")
                for field in fields {
                    let fieldName = Rewriter.safe(field.name)
                    if field.attribute == "position" {
                        mainBody.append("_mtl_in.\(fieldName) = vec4(gl_FragCoord.x, _mtl_viewport.y - gl_FragCoord.y, gl_FragCoord.z, 1.0 / gl_FragCoord.w);")
                    } else {
                        guard let type = Self.glslType(field.type) else { throw TranslationError("its input \(field.name) is a \(field.type)") }
                        let flat = type == "int" || type.hasPrefix("ivec") || field.attribute == "flat" ? "flat " : ""
                        varyings.append("\(flat)in \(type) _mtl_v_\(field.name);")
                        mainBody.append("_mtl_in.\(fieldName) = _mtl_v_\(field.name);")
                    }
                }
            }
            switch entry.returnType {
            case "half4", "float4":
                returnGLSL = "vec4"
                mainBody.append("_mtl_color = \(call);")
            case "half3", "float3":
                returnGLSL = "vec3"
                mainBody.append("_mtl_color = vec4(\(call), 1.0);")
            default:
                let fields = try Self.structFields(file, entry.returnType)
                guard let color = fields.first(where: { $0.attribute == "color(0)" }) else { throw TranslationError("its output has no [[color(0)]]") }
                returnGLSL = entry.returnType
                mainBody.append("_mtl_color = vec4(\(call).\(Rewriter.safe(color.name)));")
            }
            varyings.append("out vec4 _mtl_color;")
        }

        // Every struct of the file (attributes dropped), the constants, the helpers that need
        // no textures, the specialised ones, then the entry and main.
        var text: [String] = ["#version 300 es", "precision highp float;", "precision highp int;", "precision highp sampler2D;"]
        text.append(MetalShaderTranslator.prelude)
        for define in file.defines { text.append(define) }
        for name in file.structOrder {
            guard let fields = file.structs[name] else { continue }
            var members: [String] = []
            for field in fields {
                guard let type = Self.glslType(field.type) else { continue }
                members.append("    \(type) \(Rewriter.safe(field.name));")
            }
            text.append("struct \(name) {\n\(members.joined(separator: "\n"))\n};")
        }
        for global in file.globals {
            var tokens = global
            tokens.removeAll { $0.text == "static" }
            if let first = tokens.first, first.text == "constant" || first.text == "constexpr" {
                tokens[0] = Token(kind: .identifier, text: "const")
            }
            if let line = try? Rewriter(structs: Set(file.structs.keys)).rewrite(Self.portable(tokens), intNames: [], locals: false) { text.append(line) }
        }
        text.append("uniform vec2 _mtl_viewport;")
        for index in dataBuffers.sorted() {
            text.append("uniform highp sampler2D \(prefix)b\(index);")
            text.append("uniform int \(prefix)o\(index);")
        }
        if !dataBuffers.isEmpty { text.append(Self.loaders) }
        text.append(contentsOf: uniforms)
        for (n, pair) in pairs.enumerated() {
            text.append("uniform sampler2D \(prefix)ts\(n);")
            bindings.append(.texture(index: pair.texture, uniform: "\(prefix)ts\(n)", sampler: pair.sampler))
        }
        for index in sizes.sorted() {
            text.append("uniform ivec2 \(prefix)tsz\(index);")
            bindings.append(.textureSize(index: index, uniform: "\(prefix)tsz\(index)"))
        }
        if !pairs.isEmpty { text.append(Self.samplingFunctions) }
        if usesZeroClamp {
            text.append("vec4 _mtl_zero(vec4 c, vec2 uv) { return all(greaterThanEqual(uv, vec2(0.0))) && all(lessThanEqual(uv, vec2(1.0))) ? c : vec4(0.0); }")
        }
        text.append(contentsOf: varyings)
        for name in file.helperOrder {
            guard let helper = file.helpers[name], !helper.takesTextures, !helper.params.contains(where: { $0.isPointer }) else { continue }
            var helperScope = RenderScope()
            for (samplerName, description) in file.samplers { helperScope.samplers[samplerName] = .constant(description) }
            guard let resolved = try? resolve(helper.body, scope: &helperScope),
                  let line = try? Rewriter(structs: Set(file.structs.keys)).function(name: helper.name, returnType: Self.portableType(helper.returnType),
                                                                                       params: helper.params.map { Parameter(type: Self.portableType($0.type), name: $0.name, isReference: $0.isReference, isPointer: false) },
                                                                                       body: Self.portable(resolved)) else { continue }
            text.append(line)
        }
        for helper in specialised { text.append(helper.text) }
        text.append("\(returnGLSL) \(entryName)(\(signature.joined(separator: ", "))) {\n\(bodyText)\n}")
        text.append("void main() {\n    \(mainBody.joined(separator: "\n    "))\n}")
        return MetalRenderFunction(name: entry.name, stage: isVertex ? .vertex : .fragment, glsl: text.joined(separator: "\n"), bindings: bindings)
    }

    /// `buffer(3)` with `buffer` gives 3.
    static func index(_ attribute: String, _ kind: String) -> Int? {
        guard attribute.hasPrefix(kind + "("), attribute.hasSuffix(")") else { return nil }
        return Int(attribute.dropFirst(kind.count + 1).dropLast())
    }

    /// A uniform struct's fields with their offsets by Metal's layout.
    func uniformFields(_ structName: String, prefix: String) throws -> [MetalUniformField] {
        let fields = try Self.structFields(file, structName)
        var offset = 0
        var out: [MetalUniformField] = []
        for field in fields {
            guard let layout = Self.layout(field.type), let type = Self.glslType(field.type) else {
                throw TranslationError("its \(structName).\(field.name) is a \(field.type), which a uniform can't hold yet")
            }
            offset = (offset + layout.align - 1) / layout.align * layout.align
            out.append(MetalUniformField(name: prefix + "." + Rewriter.safe(field.name), type: type, offset: offset, isHalf: field.type.hasPrefix("half")))
            offset += layout.size
        }
        return out
    }

    /// `uint` as `int` (and its vectors), `u` suffixes dropped, so the GLSL never mixes the two.
    static func portable(_ tokens: [Token]) -> [Token] {
        tokens.map { token in
            switch token.kind {
            case .identifier:
                let mapped = portableType(token.text)
                return mapped == token.text ? token : Token(kind: .identifier, text: mapped)
            case .number:
                var text = token.text
                if !text.lowercased().hasPrefix("0x") {
                    while let last = text.last, last == "u" || last == "U" { text.removeLast() }
                }
                return text == token.text ? token : Token(kind: .number, text: text)
            default:
                return token
            }
        }
    }

    static func portableType(_ type: String) -> String {
        switch type {
        case "uint", "ushort": return "int"
        case "uint2", "ushort2": return "int2"
        case "uint3", "ushort3": return "int3"
        case "uint4", "ushort4": return "int4"
        default: return type
        }
    }

    /// Texture sampling through functions, since the rewriter keeps `texture` for Metal's names.
    static let samplingFunctions = """
    vec4 _mtl_tex(sampler2D s, vec2 uv) { return texture(s, uv); }
    vec4 _mtl_texb(sampler2D s, vec2 uv, float b) { return texture(s, uv, b); }
    vec4 _mtl_texl(sampler2D s, vec2 uv, float l) { return textureLod(s, uv, l); }
    vec4 _mtl_texg(sampler2D s, vec2 uv, vec2 dx, vec2 dy) { return textureGrad(s, uv, dx, dy); }
    """

    /// Float-texture loads for buffers read through pointers.
    static let loaders = """
    float _mtl_ld1(highp sampler2D b, int i) { return texelFetch(b, ivec2(i % \(MetalShaderTranslator.bufferRowFloats), i / \(MetalShaderTranslator.bufferRowFloats)), 0).r; }
    vec2 _mtl_ld2(highp sampler2D b, int i) { return vec2(_mtl_ld1(b, i), _mtl_ld1(b, i + 1)); }
    vec3 _mtl_ld3(highp sampler2D b, int i) { return vec3(_mtl_ld1(b, i), _mtl_ld1(b, i + 1), _mtl_ld1(b, i + 2)); }
    vec4 _mtl_ld4(highp sampler2D b, int i) { return vec4(_mtl_ld1(b, i), _mtl_ld1(b, i + 1), _mtl_ld1(b, i + 2), _mtl_ld1(b, i + 3)); }
    int _mtl_ldi(highp sampler2D b, int i) { return floatBitsToInt(_mtl_ld1(b, i)); }
    """

    // MARK: Resolving a body

    /// The GLSL sampler for a texture and sampler pair, made on first use.
    mutating func pair(_ texture: Int, _ sampler: MetalSamplerSpec) -> String {
        if let index = pairs.firstIndex(where: { $0.texture == texture && $0.sampler == sampler }) { return "\(prefix)ts\(index)" }
        pairs.append((texture, sampler))
        return "\(prefix)ts\(pairs.count - 1)"
    }

    /// A body with its sampler declarations taken out, texture reads made GLSL's, calls to helpers
    /// that take textures specialised, pointer declarations made indices and pointer reads loads.
    mutating func resolve(_ input: [Token], scope: inout RenderScope) throws -> [Token] {
        var tokens = input
        var out: [Token] = []
        var i = 0
        func ident(_ text: String) -> Token { Token(kind: .identifier, text: text) }
        func sym(_ text: String) -> Token { Token(kind: .symbol, text: text) }
        while i < tokens.count {
            let t = tokens[i]
            // `constexpr sampler s(...);` declares a sampler for the rest of the scope.
            if (t.text == "constexpr" || t.text == "sampler"), let end = (i..<tokens.count).first(where: { tokens[$0].text == ";" }) {
                let statement = Array(tokens[i...end])
                if let (name, description) = RenderFile.samplerDeclaration(statement) {
                    scope.samplers[name] = .constant(description)
                    i = end + 1
                    continue
                }
            }
            // `const device float2* p = q + n;` makes `p` an index into `q`'s buffer.
            if let declaration = try pointerDeclaration(tokens, i, scope: scope) {
                scope.pointers[declaration.name] = declaration.pointer
                scope.ints.insert(declaration.name)
                out.append(ident("int"))
                out.append(ident(declaration.name))
                out.append(sym("="))
                out.append(contentsOf: Self.integerLiterals(try resolve(declaration.value, scope: &scope)))
                out.append(sym(";"))
                i = declaration.end
                continue
            }
            if t.kind == .identifier, let textureIndex = scope.textures[t.text], i + 2 < tokens.count, tokens[i + 1].text == ".", tokens[i + 3].text == "(" {
                let method = tokens[i + 2].text
                let close = Parser.matching(tokens, i + 3)
                let args = Self.arguments(Array(tokens[(i + 4)..<close]))
                switch method {
                case "sample":
                    guard args.count >= 2, args[0].count == 1, let spec = scope.samplers[args[0][0].text] else {
                        throw TranslationError("it samples \(t.text) with a sampler it doesn't declare")
                    }
                    let uniform = pair(textureIndex, spec)
                    let uv = try resolve(args[1], scope: &scope)
                    var call: [Token] = []
                    if args.count >= 3, let option = args[2].first?.text, args[2].count > 2, args[2][1].text == "(" {
                        let inner = Self.arguments(Array(args[2][2..<(Parser.matching(args[2], 1))]))
                        switch option {
                        case "gradient2d" where inner.count == 2:
                            let dx = try resolve(inner[0], scope: &scope)
                            let dy = try resolve(inner[1], scope: &scope)
                            call = [ident("_mtl_texg"), sym("("), ident(uniform), sym(",")] + uv + [sym(",")] + dx + [sym(",")] + dy + [sym(")")]
                        case "level" where inner.count == 1:
                            let lod = try resolve(inner[0], scope: &scope)
                            call = [ident("_mtl_texl"), sym("("), ident(uniform), sym(",")] + uv + [sym(",")] + lod + [sym(")")]
                        case "bias" where inner.count == 1:
                            let bias = try resolve(inner[0], scope: &scope)
                            call = [ident("_mtl_texb"), sym("("), ident(uniform), sym(",")] + uv + [sym(",")] + bias + [sym(")")]
                        default:
                            throw TranslationError("it samples with \(option), which isn't supported")
                        }
                    } else if args.count == 2 {
                        call = [ident("_mtl_tex"), sym("("), ident(uniform), sym(",")] + uv + [sym(")")]
                    } else {
                        throw TranslationError("it samples \(t.text) with arguments that aren't supported")
                    }
                    if case .constant(let description) = spec, description.sAddress == .clampToZero || description.tAddress == .clampToZero {
                        usesZeroClamp = true
                        call = [ident("_mtl_zero"), sym("(")] + call + [sym(",")] + uv + [sym(")")]
                    }
                    out.append(sym("("))
                    out.append(contentsOf: call)
                    out.append(sym(")"))
                case "get_width", "get_height":
                    let component = method == "get_width" ? "x" : "y"
                    if let first = args.first, !first.isEmpty {
                        // A level other than the first: GLSL's size of the texture at that level.
                        let uniform = pair(textureIndex, anySampler(for: textureIndex))
                        let level = try resolve(first, scope: &scope)
                        out.append(contentsOf: [sym("("), ident("textureSize"), sym("("), ident(uniform), sym(","), sym("(")] + level
                                   + [sym(")"), sym(")"), sym("."), ident(component), sym(")")])
                    } else {
                        sizes.insert(textureIndex)
                        out.append(contentsOf: [ident("\(prefix)tsz\(textureIndex)"), sym("."), ident(component)])
                    }
                case "read":
                    guard !args.isEmpty else { throw TranslationError("it reads \(t.text) without a position") }
                    let uniform = pair(textureIndex, anySampler(for: textureIndex))
                    out.append(contentsOf: [ident("texelFetch"), sym("("), ident(uniform), sym(","), ident("ivec2"), sym("(")])
                    out.append(contentsOf: try resolve(args[0], scope: &scope))
                    out.append(contentsOf: [sym(")"), sym(","), Token(kind: .number, text: "0x0"), sym(")")])
                default:
                    throw TranslationError("it calls \(t.text).\(method), which isn't supported")
                }
                i = close + 1
                continue
            }
            if t.kind == .identifier, scope.textures[t.text] != nil || (scope.samplers[t.text] != nil && !(i > 0 && tokens[i - 1].text == ".")) {
                throw TranslationError("it uses \(t.text) other than to sample it")
            }
            // A call to a helper that takes textures: specialised for its textures and samplers.
            if t.kind == .identifier, let helper = file.helpers[t.text], helper.takesTextures, i + 1 < tokens.count, tokens[i + 1].text == "(" {
                let close = Parser.matching(tokens, i + 1)
                let args = Self.arguments(Array(tokens[(i + 2)..<close]))
                guard args.count == helper.params.count else { throw TranslationError("it calls \(t.text) with the wrong number of arguments") }
                var helperScope = RenderScope()
                for (samplerName, description) in file.samplers { helperScope.samplers[samplerName] = .constant(description) }
                var keptParams: [RenderParameter] = []
                var keptArgs: [[Token]] = []
                var key = helper.name
                for (param, arg) in zip(helper.params, args) {
                    if Self.isTextureType(param.type) {
                        guard arg.count == 1, let index = scope.textures[arg[0].text] else { throw TranslationError("it passes \(t.text) a texture it can't follow") }
                        helperScope.textures[param.name] = index
                        key += "|t\(index)"
                    } else if param.type == "sampler" {
                        guard arg.count == 1, let spec = scope.samplers[arg[0].text] else { throw TranslationError("it passes \(t.text) a sampler it can't follow") }
                        helperScope.samplers[param.name] = spec
                        key += "|s\(spec)"
                    } else {
                        keptParams.append(param)
                        keptArgs.append(arg)
                    }
                }
                let name: String
                if let made = specialisedKeys[key] {
                    name = made
                } else {
                    name = "_mtl_\(helper.name)_\(specialisedKeys.count)"
                    specialisedKeys[key] = name
                    for param in keptParams {
                        if Rewriter.intTypes.contains(param.type) { helperScope.ints.insert(param.name) } else if Rewriter.types[param.type] != nil { helperScope.floats.insert(param.name) }
                    }
                    let resolved = try resolve(helper.body, scope: &helperScope)
                    let text = try Rewriter(structs: Set(file.structs.keys)).function(
                        name: name, returnType: Self.portableType(helper.returnType),
                        params: keptParams.map { Parameter(type: Self.portableType($0.type), name: $0.name, isReference: $0.isReference, isPointer: false) },
                        body: Self.portable(resolved))
                    specialised.append((name, text))
                }
                out.append(ident(name))
                out.append(sym("("))
                for (n, arg) in keptArgs.enumerated() {
                    if n > 0 { out.append(sym(",")) }
                    out.append(contentsOf: try resolve(arg, scope: &scope))
                }
                out.append(sym(")"))
                i = close + 1
                continue
            }
            // `p[i]` through a pointer: a load from its buffer's texture.
            if t.kind == .identifier, let pointer = scope.pointers[t.text], i + 1 < tokens.count, tokens[i + 1].text == "[",
               !(i > 0 && tokens[i - 1].text == ".") {
                guard let element = Self.element(pointer.element) else { throw TranslationError("it reads \(pointer.element) through a pointer") }
                let close = Parser.matching(tokens, i + 1)
                let index = Self.integerLiterals(try resolve(Array(tokens[(i + 2)..<close]), scope: &scope))
                out.append(contentsOf: [ident(element.load), sym("("), ident("\(prefix)b\(pointer.buffer)"), sym(","), ident(t.text), sym("+"), sym("(")])
                out.append(contentsOf: index)
                out.append(contentsOf: [sym(")"), sym("*"), Token(kind: .number, text: "0x\(String(element.stride, radix: 16))"), sym(")")])
                i = close + 1
                continue
            }
            if t.kind == .identifier, scope.pointers[t.text] != nil, i + 1 < tokens.count, tokens[i + 1].text == "->" {
                throw TranslationError("it reads a struct through a pointer")
            }
            // A bit test as a condition: `(a & 1) ? x : y`, `if (a & 1)`.
            if t.text == "(" {
                let close = Parser.matching(tokens, i)
                let isCondition = (close + 1 < tokens.count && tokens[close + 1].text == "?")
                    || (i > 0 && ["if", "while"].contains(tokens[i - 1].text))
                if isCondition, Self.isBitTest(Array(tokens[(i + 1)..<close])) {
                    let inner = try resolve(Array(tokens[(i + 1)..<close]), scope: &scope)
                    out.append(contentsOf: [sym("("), sym("(")] + inner + [sym(")"), sym("!="), Token(kind: .number, text: "0x0"), sym(")")])
                    i = close + 1
                    continue
                }
            }
            out.append(t)
            i += 1
        }
        tokens = out
        return tokens
    }

    /// An index's integer literals in hex, which the rewriter keeps as integers: out of its
    /// brackets (`p[max(i - 1, 0)]` read as a load), it would read `0` beside a call as a float.
    static func integerLiterals(_ tokens: [Token]) -> [Token] {
        tokens.map { token in
            guard token.kind == .number else { return token }
            var text = token.text.lowercased()
            guard !text.hasPrefix("0x"), !text.contains("."), !text.contains("e") else { return token }
            while let last = text.last, last == "u" || last == "l" { text.removeLast() }
            guard let value = Int(text) else { return token }
            return Token(kind: .number, text: "0x" + String(value, radix: 16))
        }
    }

    /// A sampler to read a texture's size or texels with: the first pair already made for it,
    /// else a nearest one.
    func anySampler(for texture: Int) -> MetalSamplerSpec {
        pairs.first { $0.texture == texture }?.sampler ?? .constant(MetalSamplerDescription())
    }

    /// Whether a condition is a bare bit test (`a & 1`): integer bit operations and no comparison.
    static func isBitTest(_ tokens: [Token]) -> Bool {
        var depth = 0
        var hasBitOp = false
        for token in tokens {
            if token.text == "(" { depth += 1 } else if token.text == ")" { depth -= 1 }
            guard depth == 0 else { continue }
            if ["&", "|", "^", "%", "<<", ">>"].contains(token.text) { hasBitOp = true }
            if ["<", ">", "<=", ">=", "==", "!=", "&&", "||", "!", "?"].contains(token.text) { return false }
        }
        return hasBitOp
    }

    /// The comma-separated arguments inside a call's parentheses.
    static func arguments(_ tokens: [Token]) -> [[Token]] {
        guard !tokens.isEmpty else { return [] }
        var out: [[Token]] = []
        var current: [Token] = []
        var depth = 0
        for token in tokens {
            if ["(", "[", "{"].contains(token.text) { depth += 1 }
            if [")", "]", "}"].contains(token.text) { depth -= 1 }
            if token.text == ",", depth == 0 { out.append(current); current = [] } else { current.append(token) }
        }
        out.append(current)
        return out
    }

    /// `const device float2* p = q + n;` at `i`: the pointer, its value as an index (`q + (n) * 2`)
    /// and the index after the statement.
    func pointerDeclaration(_ tokens: [Token], _ i: Int, scope: RenderScope) throws -> (name: String, pointer: RenderPointer, value: [Token], end: Int)? {
        var k = i
        while k < tokens.count, ["const", "device", "constant", "thread"].contains(tokens[k].text) { k += 1 }
        guard k + 3 < tokens.count, tokens[k].kind == .identifier, tokens[k + 1].text == "*", tokens[k + 2].kind == .identifier,
              tokens[k + 3].text == "=" else { return nil }
        guard (k > i) || Self.element(tokens[k].text) != nil else { return nil }
        let element = tokens[k].text
        let name = tokens[k + 2].text
        guard let end = ((k + 4)..<tokens.count).first(where: { tokens[$0].text == ";" }) else { return nil }
        let value = Array(tokens[(k + 4)..<end])
        guard let base = value.first, let source = scope.pointers[base.text], source.element == element else {
            throw TranslationError("its pointer \(name) doesn't start from a buffer of the same type")
        }
        guard let stride = Self.element(element)?.stride else { throw TranslationError("it points to \(element)") }
        var index: [Token] = [base]
        if value.count > 1 {
            guard value[1].text == "+" || value[1].text == "-" else { throw TranslationError("its pointer \(name) moves other than by adding") }
            index += [value[1], Token(kind: .symbol, text: "(")] + Array(value[2...])
                + [Token(kind: .symbol, text: ")"), Token(kind: .symbol, text: "*"), Token(kind: .number, text: "0x\(String(stride, radix: 16))")]
        }
        return (name, RenderPointer(buffer: source.buffer, element: element), index, end + 1)
    }
}
