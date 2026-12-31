// A recursive-descent parser for shader files. A function it can't read is left out with the
// reason; the rest of the file still parses.

final class Parser {
    var tokens: [Tok]
    var i = 0
    var structs: [String: [Field]] = [:]
    var aliases: [String: MType] = [:]
    var enumerators: [String: Int] = [:]
    var constants: [String: VariableDecl] = [:]
    var samplers: [String: MSLSampler] = [:]
    var functions: [Function] = []
    var skipped: [(name: String, error: MSLError)] = []
    /// Function constants' values as Metal would write them, by name or by index as text, and the
    /// ones the file declares that no value was given for.
    var specialization: [String: String] = [:]
    /// Function templates: their type parameters and where the function after them starts.
    var functionTemplates: [String: [(parameters: [String], start: Int)]] = [:]
    var unset: Set<String> = []

    init(tokens: [Tok]) { self.tokens = tokens }

    // MARK: Tokens

    static let end = Tok(kind: .end, text: "", line: 0)
    var tok: Tok { i < tokens.count ? tokens[i] : Self.end }
    func peek(_ n: Int = 1) -> Tok { i + n < tokens.count ? tokens[i + n] : Self.end }
    var line: Int { i < tokens.count ? tokens[i].line : (tokens.last?.line ?? 0) }
    func at(_ text: String) -> Bool { i < tokens.count && tokens[i].text == text && tokens[i].kind != .string }
    @discardableResult func eat(_ text: String) -> Bool {
        if at(text) {
            i += 1
            return true
        }
        // `a[b[i]]` and `vec<vec<…>>` end two things with one token.
        if text == "]" && at("]]") || text == ">" && at(">>") {
            tokens[i].text = text
            return true
        }
        return false
    }
    func expect(_ text: String) throws {
        guard eat(text) else { throw MSLError("expected \"\(text)\" before \"\(tok.text)\"", line: line) }
    }
    func identifier() throws -> String {
        guard tok.kind == .ident else { throw MSLError("expected a name before \"\(tok.text)\"", line: line) }
        defer { i += 1 }
        return tok.text
    }

    /// The index after the bracket matching the one at `start`.
    func matching(_ start: Int) -> Int {
        var depth = 0
        var k = start
        while k < tokens.count {
            switch tokens[k].text {
            case "(", "{", "[": depth += 1
            case "[[": depth += 2
            case ")", "}", "]": depth -= 1
            case "]]": depth -= 2
            default: break
            }
            k += 1
            if depth <= 0 { return k }
        }
        return k
    }

    // MARK: Types

    static let scalars: [String: Scalar] = [
        "bool": .bool, "int": .int, "uint": .uint, "float": .float, "half": .half, "short": .short, "ushort": .ushort, "char": .char, "uchar": .uchar,
        "int32_t": .int, "uint32_t": .uint, "int16_t": .short, "uint16_t": .ushort, "int8_t": .char, "uint8_t": .uchar, "size_t": .uint, "ptrdiff_t": .int,
    ]
    static let qualifiers: Set<String> = ["const", "constexpr", "static", "inline", "volatile", "device", "constant", "threadgroup", "thread", "METAL_FUNC", "extern", "restrict", "coherent"]

    /// The built-in type a name stands for, without template arguments.
    static func builtin(_ name: String) -> MType? {
        if let scalar = scalars[name] { return .scalar(scalar) }
        switch name {
        case "void": return .void
        case "auto": return .auto
        case "sampler": return .sampler
        case "atomic_int": return .atomic(.int)
        case "atomic_uint": return .atomic(.uint)
        case "atomic_bool": return .atomic(.uint)
        default: break
        }
        for prefix in ["simd_", "vector_", "matrix_", "simd::"] where name.hasPrefix(prefix) { return builtin(String(name.dropFirst(prefix.count))) }
        let packed = name.hasPrefix("packed_")
        let base = packed ? String(name.dropFirst(7)) : name
        let bytes = Array(base.utf8)
        // `float4x4`: columns by rows. `float4`: a vector.
        if bytes.count > 3, bytes[bytes.count - 2] == 120, let scalar = scalars[String(base.dropLast(3))], scalar.isFloat,
           let columns = digit(bytes[bytes.count - 3]), let rows = digit(bytes[bytes.count - 1]) {
            return .matrix(scalar, columns, rows)
        }
        if let last = bytes.last, let n = digit(last), let scalar = scalars[String(base.dropLast())] {
            return packed ? .packed(scalar, n) : .vector(scalar, n)
        }
        return nil
    }

    private static func digit(_ c: UInt8) -> Int? { c >= 50 && c <= 52 ? Int(c) - 48 : nil }

    func namedType(_ name: String) -> MType? {
        if let alias = aliases[name] { return alias }
        if structs[name] != nil { return .structure(name) }
        return Self.builtin(name)
    }

    static let templates: Set<String> = ["vec", "matrix", "array", "atomic", "texture1d", "texture1d_array", "texture2d", "texture2d_array", "texture2d_ms", "texture3d",
                                         "texturecube", "texturecube_array", "depth2d", "depth2d_array", "depthcube", "depth2d_ms", "texture_buffer"]

    /// Whether a type starts at token `k`.
    func startsType(_ k: Int) -> Bool {
        var k = k
        while k + 1 < tokens.count, tokens[k].text == "metal" || tokens[k].text == "simd", tokens[k + 1].text == "::" { k += 2 }
        guard k < tokens.count, tokens[k].kind == .ident else { return false }
        let name = tokens[k].text
        return Self.qualifiers.contains(name) || name == "struct" || name == "unsigned" || Self.templates.contains(name) || namedType(name) != nil
    }

    /// A type with its qualifiers: what it is, its address space and whether it's constant.
    func type() throws -> (type: MType, space: Space?, isConst: Bool) {
        var space: Space?
        var isConst = false
        func qualify() -> Bool {
            guard tok.kind == .ident, Self.qualifiers.contains(tok.text) else { return false }
            if let named = Space(rawValue: tok.text) { space = named }
            if tok.text == "const" || tok.text == "constexpr" || tok.text == "constant" { isConst = true }
            i += 1
            return true
        }
        while qualify() {}
        while (at("metal") || at("simd")) && peek().text == "::" { i += 2 }
        eat("struct")
        let start = line
        var name = try identifier()
        if name == "unsigned" {
            name = tok.kind == .ident && Self.scalars[tok.text] != nil ? "u" + (try identifier()) : "uint"
        }
        var type: MType
        if Self.templates.contains(name), aliases[name] == nil, structs[name] == nil {
            type = try template(name, line: start)
        } else if let named = namedType(name) {
            type = named
        } else {
            throw MSLError("\(name) isn't a type it knows", line: start)
        }
        while qualify() {}
        // `T*` and `T&`: what's pointed to, in the space named (a pointer without one is thread's).
        while at("*") || at("&") {
            type = .pointer(type, space ?? .thread, isReference: at("&"), isConst: isConst)
            i += 1
            while qualify() {}
        }
        return (type, space, isConst)
    }

    private func template(_ name: String, line: Int) throws -> MType {
        guard eat("<") else {
            if name.hasPrefix("texture") || name.hasPrefix("depth") { return .texture(try texture(name, sample: .float, access: "sample", line: line)) }
            throw MSLError("\(name) needs its template arguments", line: line)
        }
        let element = try type().type
        var numbers: [Int] = []
        var access = "sample"
        while eat(",") {
            if at("access"), peek().text == "::" {
                i += 2
                access = try identifier()
            } else {
                numbers.append(try constant(try additive()))
            }
        }
        try expect(">")
        switch name {
        case "array":
            guard let count = numbers.first else { throw MSLError("an array without a count", line: line) }
            return .array(element, count)
        case "vec":
            guard case .scalar(let s) = element, let n = numbers.first, (2...4).contains(n) else { throw MSLError("a vec it can't read", line: line) }
            return .vector(s, n)
        case "matrix":
            guard case .scalar(let s) = element, numbers.count == 2 else { throw MSLError("a matrix it can't read", line: line) }
            return .matrix(s, numbers[0], numbers[1])
        case "atomic":
            guard case .scalar(let s) = element else { throw MSLError("an atomic it can't read", line: line) }
            guard s == .int || s == .uint else { throw MSLError("atomic<\(s.rawValue)> has no WebGPU form: only int and uint do", line: line) }
            return .atomic(s)
        default:
            guard case .scalar(let s) = element else { throw MSLError("a texture of something other than numbers", line: line) }
            return .texture(try texture(name, sample: s, access: access, line: line))
        }
    }

    private func texture(_ name: String, sample: Scalar, access: String, line: Int) throws -> TextureType {
        let dimensions = ["texture1d": "1d", "texture2d": "2d", "texture2d_array": "2d_array", "texture2d_ms": "2d_ms", "texture3d": "3d", "texturecube": "cube", "texturecube_array": "cube_array",
                          "depth2d": "2d", "depth2d_array": "2d_array", "depthcube": "cube", "depth2d_ms": "2d_ms"]
        guard let dimension = dimensions[name] else { throw MSLError("\(name) has no WebGPU form", line: line) }
        return TextureType(dimension: dimension, isDepth: name.hasPrefix("depth"), sample: sample, access: access)
    }

    // MARK: Attributes

    func attributes() throws -> [Attribute] {
        var out: [Attribute] = []
        while eat("[[") {
            while !at("]]"), i < tokens.count {
                var name = try identifier()
                if eat("::") { name = try identifier() }
                var arguments: [Expr] = []
                var text = ""
                if eat("(") {
                    text = tok.text
                    let close = matching(i - 1) - 1
                    // `user(locn0)` and `depth(any)` name things that aren't expressions.
                    if ["user", "depth", "early_fragment_tests", "raster_order_group"].contains(name) {
                        text = tokens[i..<close].map(\.text).joined()
                    } else {
                        while i < close {
                            arguments.append(try assignment())
                            if !eat(",") { break }
                        }
                    }
                    i = close + 1
                }
                out.append(Attribute(name: name, arguments: arguments, text: text))
                if !eat(",") { break }
            }
            try expect("]]")
        }
        return out
    }

    // MARK: The file

    func parseFile() {
        while i < tokens.count {
            let start = i
            do {
                try topLevel()
            } catch {
                let name = functionName(from: start) ?? tokens[start].text
                skipped.append((name, (error as? MSLError) ?? MSLError("\(error)")))
                i = start
                skipDeclaration()
            }
            if i == start { i += 1 }
        }
    }

    /// The function a template makes with these types, added to the file's; nil when it can't be.
    func instantiate(_ template: (parameters: [String], start: Int), _ types: [MType]) -> Int? {
        let saved = (tokens, i, aliases, skipped.count)
        defer {
            (tokens, i, aliases) = (saved.0, saved.1, saved.2)
            skipped.removeLast(skipped.count - saved.3)
        }
        for (name, type) in zip(template.parameters, types) { aliases[name] = type }
        i = template.start
        let count = functions.count
        guard (try? functionOrGlobal()) != nil, functions.count == count + 1 else { return nil }
        return count
    }

    private func functionName(from start: Int) -> String? {
        var k = start
        while k < tokens.count, tokens[k].text != "(", tokens[k].text != ";", tokens[k].text != "{" { k += 1 }
        return k > start && k < tokens.count && tokens[k].text == "(" ? tokens[k - 1].text : nil
    }

    /// Past the declaration at `i`: its `;`, or its body.
    private func skipDeclaration() {
        while i < tokens.count {
            if at(";") {
                i += 1
                return
            }
            if at("{") {
                i = matching(i)
                eat(";")
                return
            }
            if at("(") || at("[") || at("[[") { i = matching(i) } else { i += 1 }
        }
    }

    private func topLevel() throws {
        if eat(";") || eat("}") { return }
        if at("using") {
            i += 1
            if eat("namespace") {
                while i < tokens.count, !eat(";") { i += 1 }
                return
            }
            let name = try identifier()
            if eat("=") { aliases[name] = try type().type } else { while i < tokens.count, !at(";") { i += 1 } }
            try expect(";")
            return
        }
        if at("namespace") {
            // Its names join the file's; the closing brace is eaten above.
            i += 1
            if tok.kind == .ident { i += 1 }
            try expect("{")
            return
        }
        if at("template") {
            i += 1
            try expect("<")
            var parameters: [String] = []
            repeat {
                guard eat("typename") || eat("class") else { throw MSLError("it's a template over something other than types, which isn't translated yet", line: line) }
                parameters.append(try identifier())
            } while eat(",")
            try expect(">")
            guard !at("struct"), !at("class"), let name = functionName(from: i) else { throw MSLError("it's a struct template, which isn't translated yet", line: line) }
            functionTemplates[name, default: []].append((parameters, i))
            skipDeclaration()
            return
        }
        if at("typedef") {
            i += 1
            if at("struct") || at("enum") || at("union") {
                let isEnum = at("enum")
                let made = try isEnum ? enumeration() : structure()
                while tok.kind == .ident {
                    let name = try identifier()
                    if let made, made != .structure(name) { aliases[name] = made }
                    eat(",")
                }
            } else {
                let base = try type().type
                let name = try identifier()
                aliases[name] = try arraySuffix(base)
            }
            try expect(";")
            return
        }
        if at("enum") {
            _ = try enumeration()
            try expect(";")
            return
        }
        if (at("struct") || at("class") || at("union")), peek(2).text == "{" || peek(2).text == ";" || peek(1).text == "{" {
            _ = try structure()
            try expect(";")
            return
        }
        try functionOrGlobal()
    }

    /// `enum Name : uint { a, b = 3 }`: an int type and its constants.
    private func enumeration() throws -> MType? {
        try expect("enum")
        eat("class")
        var underlying = MType.int
        if tok.kind == .ident, !at("{") { let name = try identifier(); aliases[name] = .int; if eat(":") { underlying = try type().type; aliases[name] = underlying } } else if eat(":") { underlying = try type().type }
        guard eat("{") else { return underlying }
        var next = 0
        while !at("}"), i < tokens.count {
            let name = try identifier()
            if eat("=") { next = try constant(try ternary()) }
            enumerators[name] = next
            next += 1
            if !eat(",") { break }
        }
        try expect("}")
        return underlying
    }

    private var anonymous = 0
    private func structure() throws -> MType? {
        if at("union") { throw MSLError("it's a union, which WebGPU has no form of", line: line) }
        i += 1
        var name = ""
        if tok.kind == .ident {
            name = try identifier()
        } else {
            // `typedef struct { … } Name;` takes the name that follows.
            let after = matching(i)
            if after < tokens.count, tokens[after].kind == .ident { name = tokens[after].text } else { anonymous += 1; name = "Unnamed\(anonymous)" }
        }
        guard eat("{") else { return .structure(name) }
        var fields: [Field] = []
        var methods: [Int] = []
        structs[name] = []
        do {
            while !at("}"), i < tokens.count {
                if eat(";") { continue }
                let begin = i
                let base = try type()
                if tok.kind == .ident, peek().text == "(" {
                    // A method: a function whose first parameter is the struct.
                    i = begin
                    methods.append(begin)
                    skipDeclaration()
                    continue
                }
                repeat {
                    var type = base.type
                    while at("*") || at("&") { type = .pointer(type, base.space ?? .thread, isReference: at("&"), isConst: base.isConst); i += 1 }
                    let before = try attributes()
                    let field = try identifier()
                    type = try arraySuffix(type)
                    let attributes = try before + attributes()
                    if eat("=") { throw MSLError("\(name).\(field) has a default value, which isn't read yet", line: line) }
                    fields.append(Field(name: field, type: type, attributes: attributes))
                } while eat(",")
                try expect(";")
            }
        } catch {
            structs[name] = nil
            throw error
        }
        try expect("}")
        structs[name] = fields
        let end = i
        for start in methods {
            i = start
            let line = self.line, count = functions.count
            do {
                try functionOrGlobal()
                guard functions.count == count + 1 else { continue }
                let made = functions[count]
                functions[count].name = "\(name)::\(made.name)"
                functions[count].parameters.insert(Parameter(name: "this", type: .pointer(.structure(name), .thread, isReference: true, isConst: made.isConst), attributes: [], value: nil), at: 0)
            } catch { skipped.append((functionName(from: start) ?? name, (error as? MSLError) ?? MSLError("\(error)", line: line))) }
        }
        i = end
        return .structure(name)
    }

    func arraySuffix(_ base: MType) throws -> MType {
        var counts: [Int] = []
        while at("[") {
            i += 1
            if eat("]") {
                counts.append(0)   // filled from the initializer
            } else {
                counts.append(try constant(try ternary()))
                try expect("]")
            }
        }
        return counts.reversed().reduce(base) { .array($0, $1) }
    }

    private func functionOrGlobal() throws {
        let start = line
        var attributes = try self.attributes()
        var stage: MSLStage?
        while let named = MSLStage(rawValue: tok.text) {
            stage = named
            i += 1
        }
        for attribute in attributes { if let named = MSLStage(rawValue: attribute.name) { stage = named } }
        attributes += try self.attributes()
        while let named = MSLStage(rawValue: tok.text) {
            stage = named
            i += 1
        }
        // A sampler the file's functions share.
        if let (name, sampler) = try samplerDeclaration() {
            samplers[name] = sampler
            return
        }
        let base = try type()
        let name = try identifier()
        guard at("(") else {
            var type = try arraySuffix(base.type)
            var next = name
            while true {
                attributes += try self.attributes()
                if let attribute = attributes.first(where: { $0.name == "function_constant" }), let index = attribute.arguments.first {
                    let number = String(try constant(index))
                    let given = specialization[next] ?? specialization[number]
                    if given == nil { unset.insert(next) }
                    let reader = Parser(tokens: Lexer.tokens(Array((given ?? "0").utf8)[...], number: start))
                    constants[next] = VariableDecl(name: next, type: type, value: Expr(.construct(type, [try reader.ternary()]), start), isConst: true, space: .constant, line: start)
                    attributes = []
                    guard eat(",") else { break }
                    next = try identifier()
                    continue
                }
                var value: Expr?
                if eat("=") { value = try initializer() } else if at("{") { value = try initializer() }
                constants[next] = VariableDecl(name: next, type: Self.counted(type, value), value: value, isConst: true, space: .constant, line: start)
                guard eat(",") else { break }
                next = try identifier()
                type = try arraySuffix(base.type)
            }
            try expect(";")
            return
        }
        try expect("(")
        var parameters: [Parameter] = []
        while !at(")") {
            if at("void"), peek().text == ")" {
                i += 1
                break
            }
            let before = try self.attributes()
            let type = try type()
            var parameter = Parameter(name: "", type: type.type, attributes: before + (try self.attributes()), value: nil)
            // `float (&a)[3]`: an array by reference.
            let grouped = at("(")
            if grouped { i += 1; parameter.type = .pointer(type.type, type.space ?? .thread, isReference: eat("&"), isConst: type.isConst) }
            if tok.kind == .ident { parameter.name = try identifier() }
            if grouped { try expect(")") }
            if at("[") {
                let array = try arraySuffix(grouped ? type.type : parameter.type)
                // An array parameter is a pointer to its first element.
                if grouped { parameter.type = .pointer(array, type.space ?? .thread, isReference: true, isConst: type.isConst) } else if case .array(let element, _) = array {
                    if case .texture = element { throw MSLError("\(parameter.name) is an array of textures, which WebGPU has no form of", line: line) }
                    parameter.type = .pointer(element, type.space ?? .thread, isReference: false, isConst: type.isConst)
                }
            }
            parameter.attributes += try self.attributes()
            if eat("=") { parameter.value = try assignment() }
            if case .array(.texture, _) = parameter.type { throw MSLError("\(parameter.name) is an array of textures, which WebGPU has no form of", line: line) }
            parameters.append(parameter)
            if !eat(",") { break }
        }
        try expect(")")
        attributes += try self.attributes()
        let isConst = eat("const") || (eat("thread") || eat("constant") || eat("device")) && eat("const")
        if eat(";") { return }   // a declaration ahead of its definition
        if attributes.contains(where: { $0.name == "stitchable" }) { throw MSLError("it's a SwiftUI shader function, which runs in the painter (decision 0030)", line: start) }
        guard at("{") else { throw MSLError("expected its body", line: line) }
        let body = try block()
        functions.append(Function(name: name, stage: stage, returns: base.type, returnAttributes: attributes, parameters: parameters, body: body, line: start, isConst: isConst))
    }

    /// An array declared `[]` takes its count from its values.
    static func counted(_ type: MType, _ value: Expr?) -> MType {
        guard case .array(let element, 0) = type, case .list(let values)? = value?.kind else { return type }
        return .array(element, values.count)
    }

    // MARK: Samplers

    /// `constexpr sampler s(filter::linear, …);`, or nil if what's next isn't one.
    func samplerDeclaration() throws -> (String, MSLSampler)? {
        var k = i
        while k < tokens.count, ["constexpr", "constant", "static", "const"].contains(tokens[k].text) { k += 1 }
        if k + 1 < tokens.count, tokens[k].text == "metal", tokens[k + 1].text == "::" { k += 2 }
        guard k + 2 < tokens.count, tokens[k].text == "sampler", tokens[k + 1].kind == .ident, ["(", ";", "=", "{"].contains(tokens[k + 2].text) else { return nil }
        i = k + 1
        let name = try identifier()
        var sampler = MSLSampler()
        if eat("=") { eat("sampler") }
        if eat("(") || eat("{") {
            while !at(")"), !at("}"), i < tokens.count {
                if eat("metal") { eat("::") }
                let group = try identifier()
                if eat("::") {
                    let value = try identifier()
                    try apply(group, value, to: &sampler)
                } else if eat("(") {
                    let value = try constant(try ternary())
                    if group == "max_anisotropy" { sampler.anisotropy = value }
                    while !eat(")"), i < tokens.count { i += 1 }
                }
                if !eat(",") { break }
            }
            if !eat(")") { try expect("}") }
        }
        try expect(";")
        return (name, sampler)
    }

    private func apply(_ group: String, _ value: String, to sampler: inout MSLSampler) throws {
        func address() throws -> MSLSampler.Address {
            guard let address = MSLSampler.Address(rawValue: value) else { throw MSLError("a sampler addresses with \(value)", line: line) }
            return address
        }
        let linear = value == "linear" || value == "bicubic"
        switch group {
        case "filter": sampler.magLinear = linear; sampler.minLinear = linear
        case "mag_filter": sampler.magLinear = linear
        case "min_filter": sampler.minLinear = linear
        case "mip_filter": sampler.mipLinear = value == "none" ? nil : linear
        case "address": sampler.s = try address(); sampler.t = sampler.s; sampler.r = sampler.s
        case "s_address": sampler.s = try address()
        case "t_address": sampler.t = try address()
        case "r_address": sampler.r = try address()
        case "coord": sampler.pixelCoordinates = value == "pixel"
        case "compare_func": sampler.compare = value == "none" ? nil : value
        default: break   // border_color, reduction
        }
    }

    // MARK: Statements

    func block() throws -> [Stmt] {
        try expect("{")
        var out: [Stmt] = []
        while !at("}") {
            guard i < tokens.count else { throw MSLError("its body doesn't end", line: line) }
            out.append(try statement())
        }
        try expect("}")
        return out
    }

    func statement() throws -> Stmt {
        let start = line
        if eat(";") { return .block([]) }
        if at("{") { return .block(try block()) }
        if at("[[") { _ = try attributes() }
        switch tok.text {
        case "if":
            i += 1
            eat("constexpr")
            try expect("(")
            let condition = try expression()
            try expect(")")
            let then = try statement()
            return .branch(condition, then, eat("else") ? try statement() : nil)
        case "for":
            i += 1
            try expect("(")
            var first: Stmt?
            if !eat(";") { first = try simpleStatement() }
            let condition = at(";") ? nil : try expression()
            try expect(";")
            let step = at(")") ? nil : try expression()
            try expect(")")
            return .loop(start: first, condition: condition, step: step, body: try statement())
        case "while":
            i += 1
            try expect("(")
            let condition = try expression()
            try expect(")")
            return .loop(start: nil, condition: condition, step: nil, body: try statement())
        case "do":
            i += 1
            let body = try statement()
            try expect("while")
            try expect("(")
            let condition = try expression()
            try expect(")")
            try expect(";")
            return .doWhile(body, condition)
        case "switch":
            i += 1
            try expect("(")
            let value = try expression()
            try expect(")")
            try expect("{")
            var cases: [(values: [Expr], isDefault: Bool, body: [Stmt])] = []
            while !eat("}") {
                var values: [Expr] = []
                var isDefault = false
                while at("case") || at("default") {
                    if eat("default") { isDefault = true } else { i += 1; values.append(try ternary()) }
                    try expect(":")
                }
                guard !values.isEmpty || isDefault else { throw MSLError("a switch with a statement before its first case", line: line) }
                var body: [Stmt] = []
                while !at("case"), !at("default"), !at("}") { body.append(try statement()) }
                cases.append((values, isDefault, body))
            }
            return .choose(value, cases)
        case "return":
            i += 1
            if eat(";") { return .give(nil, line: start) }
            let value = at("{") ? try initializer() : try expression()
            try expect(";")
            return .give(value, line: start)
        case "break":
            i += 1
            try expect(";")
            return .leave
        case "continue":
            i += 1
            try expect(";")
            return .next
        default:
            return try simpleStatement()
        }
    }

    /// Whether a declaration starts here: a type, then a name (`float3(1).x` starts with a type too).
    private func startsDeclaration() -> Bool {
        guard startsType(i) else { return false }
        if Self.qualifiers.contains(tok.text) || at("struct") { return true }
        let saved = (i, tokens)
        defer { (i, tokens) = saved }
        guard (try? type()) != nil else { return false }
        return tok.kind == .ident && !at("(")
    }

    /// A declaration or an expression, with its `;`.
    func simpleStatement() throws -> Stmt {
        if let (name, sampler) = try samplerDeclaration() { return .sampler(name, sampler) }
        guard startsDeclaration() else {
            let value = try expression()
            try expect(";")
            return .expression(value)
        }
        let start = line
        let base = try type()
        var out: [VariableDecl] = []
        var type = base.type
        while true {
            let name = try identifier()
            var declared = try arraySuffix(type)
            var value: Expr?
            if eat("=") { value = try initializer() } else if at("{") { value = try initializer() } else if at("(") {
                // `float4 c(1, 0, 0, 1);`
                i += 1
                var arguments: [Expr] = []
                while !at(")") {
                    arguments.append(try assignment())
                    if !eat(",") { break }
                }
                try expect(")")
                value = Expr(.construct(declared, arguments), start)
            }
            declared = Self.counted(declared, value)
            out.append(VariableDecl(name: name, type: declared, value: value, isConst: base.isConst, space: base.space ?? .thread, line: start))
            guard eat(",") else { break }
            type = base.type
            if case .pointer(let inner, _, _, _) = type { type = inner }
            while at("*") { type = .pointer(type, base.space ?? .thread, isReference: false, isConst: base.isConst); i += 1 }
        }
        try expect(";")
        return .variables(out)
    }

    func initializer() throws -> Expr {
        guard at("{") else { return try assignment() }
        let start = line
        i += 1
        var values: [(String?, Expr)] = []
        while !at("}") {
            var name: String?
            if eat(".") {
                name = try identifier()
                if !eat("=") { guard at("{") else { throw MSLError("expected = after .\(name ?? "")", line: line) } }
            }
            values.append((name, try initializer()))
            if !eat(",") { break }
        }
        try expect("}")
        return Expr(.list(values), start)
    }

    // MARK: Expressions

    func expression() throws -> Expr {
        var left = try assignment()
        while at(",") {
            let start = line
            i += 1
            left = Expr(.comma(left, try assignment()), start)
        }
        return left
    }

    static let assignments: Set<String> = ["=", "+=", "-=", "*=", "/=", "%=", "&=", "|=", "^=", "<<=", ">>="]

    func assignment() throws -> Expr {
        let left = try ternary()
        guard Self.assignments.contains(tok.text), tok.kind == .punct else { return left }
        let start = line
        let op = tok.text
        i += 1
        let right = at("{") ? try initializer() : try assignment()
        return Expr(.assign(op, left, right), start)
    }

    func ternary() throws -> Expr {
        let condition = try binary(0)
        guard at("?") else { return condition }
        let start = line
        i += 1
        let a = try assignment()
        try expect(":")
        let b = try assignment()
        return Expr(.ternary(condition, a, b), start)
    }

    static let precedence: [String: Int] = ["||": 1, "&&": 2, "|": 3, "^": 4, "&": 5, "==": 6, "!=": 6, "<": 7, ">": 7, "<=": 7, ">=": 7, "<<": 8, ">>": 8, "+": 9, "-": 9, "*": 10, "/": 10, "%": 10]

    func additive() throws -> Expr { try binary(9) }

    func binary(_ minimum: Int) throws -> Expr {
        var left = try unary()
        while tok.kind == .punct, let level = Self.precedence[tok.text], level >= minimum, level > 0 {
            let op = tok.text
            let start = line
            i += 1
            left = Expr(.binary(op, left, try binary(level + 1)), start)
        }
        return left
    }

    func unary() throws -> Expr {
        let start = line
        if tok.kind == .punct, ["-", "+", "!", "~", "*", "&", "++", "--"].contains(tok.text) {
            let op = tok.text
            i += 1
            return Expr(.prefix(op, try unary()), start)
        }
        if at("sizeof") {
            i += 1
            try expect("(")
            let type = try self.type().type
            try expect(")")
            return Expr(.sizeOf(type), start)
        }
        // `(float)x`
        if at("("), startsType(i + 1) {
            let saved = (i, tokens)
            i += 1
            if let cast = try? type(), eat(")"), !["*", ")", ",", ";", "+", "/"].contains(tok.text) || at("(") {
                if at("{") { return Expr(.construct(cast.type, try listArguments()), start) }
                return Expr(.construct(cast.type, [try unary()]), start)
            }
            (i, tokens) = saved
        }
        return try postfix(try primary())
    }

    private func listArguments() throws -> [Expr] {
        guard case .list(let values) = try initializer().kind else { return [] }
        return values.map(\.1)
    }

    func postfix(_ base: Expr) throws -> Expr {
        var value = base
        while true {
            let start = line
            if at(".") || at("->") {
                let arrow = at("->")
                i += 1
                let name = try identifier()
                if at("(") {
                    value = Expr(.method(value, name, try arguments()), start)
                } else {
                    value = Expr(.member(value, name, arrow: arrow), start)
                }
            } else if at("[") {
                i += 1
                let index = try expression()
                try expect("]")
                value = Expr(.index(value, index), start)
            } else if at("++") || at("--") {
                value = Expr(.postfix(tok.text, value), start)
                i += 1
            } else {
                return value
            }
        }
    }

    func arguments() throws -> [Expr] {
        try expect("(")
        var out: [Expr] = []
        while !at(")") {
            out.append(at("{") ? try initializer() : try assignment())
            if !eat(",") { break }
        }
        try expect(")")
        return out
    }

    func primary() throws -> Expr {
        let start = line
        let token = tok
        switch token.kind {
        case .int:
            i += 1
            var text = token.text.lowercased()
            let hex = text.hasPrefix("0x")
            var unsigned = false
            while let last = text.last, last == "u" || last == "l" {
                if last == "u" { unsigned = true }
                text.removeLast()
            }
            guard let value = hex ? Int(text.dropFirst(2), radix: 16) : Int(text) else { throw MSLError("the number \(token.text)", line: start) }
            return Expr(.int(value, unsigned: unsigned || value > Int(Int32.max)), start)
        case .float:
            i += 1
            var text = token.text.lowercased()
            let half = text.hasSuffix("h")
            while let last = text.last, last == "f" || last == "h" || last == "l" { text.removeLast() }
            if text.hasPrefix(".") { text = "0" + text }
            if !text.contains("."), !text.contains("e") { text += ".0" }
            return Expr(.float(text, half: half), start)
        case .punct where token.text == "(":
            i += 1
            let value = try expression()
            try expect(")")
            return value
        case .ident:
            break
        default:
            throw MSLError("it can't read \"\(token.text)\"", line: start)
        }
        if token.text == "true" || token.text == "false" {
            i += 1
            return Expr(.bool(token.text == "true"), start)
        }
        while ["metal", "simd", "fast", "precise"].contains(tok.text), peek().text == "::" { i += 2 }
        if at("as_type") || at("static_cast") || at("reinterpret_cast") {
            let bits = at("as_type")
            if at("reinterpret_cast") { throw MSLError("it reads memory as another type (reinterpret_cast)", line: start) }
            i += 1
            try expect("<")
            let type = try self.type().type
            try expect(">")
            let arguments = try arguments()
            return bits ? Expr(.call("as_type", [type], arguments), start) : Expr(.construct(type, arguments), start)
        }
        if startsType(i), constants[tok.text] == nil {
            let type = try self.type().type
            if at("(") { return Expr(.construct(type, try arguments()), start) }
            if at("{") {
                let list = try initializer()
                if case .structure = type { return Expr(.construct(type, [list]), start) }
                guard case .list(let values) = list.kind else { return list }
                if case .array = type { return Expr(.construct(type, [list]), start) }
                return Expr(.construct(type, values.map(\.1)), start)
            }
            throw MSLError("a type where a value should be", line: start)
        }
        let name = try identifier()
        if at("::") {
            // `mem_flags::mem_threadgroup`, `component::x`, `MyEnum::first`.
            i += 1
            let member = try identifier()
            if enumerators[member] != nil { return Expr(.ident(member), start) }
            return Expr(.ident(name + "::" + member), start)
        }
        // A call with template arguments: `min_component<float>(x)`.
        if at("<"), peek(2).text == ">", peek(3).text == "(", startsType(i + 1) {
            i += 1
            let type = try self.type().type
            try expect(">")
            return Expr(.call(name, [type], try arguments()), start)
        }
        if at("(") { return Expr(.call(name, [], try arguments()), start) }
        return Expr(.ident(name), start)
    }

    // MARK: Constants

    /// An integer expression's value, from literals, enumerators and constant ints.
    func constant(_ expr: Expr) throws -> Int {
        switch expr.kind {
        case .int(let value, _): return value
        case .bool(let value): return value ? 1 : 0
        case .ident(let name):
            if let value = enumerators[name] { return value }
            if let value = constants[name]?.value { return try constant(value) }
        case .construct(_, let arguments) where arguments.count == 1: return try constant(arguments[0])
        case .prefix("-", let value): return -(try constant(value))
        case .prefix("+", let value): return try constant(value)
        case .prefix("~", let value): return ~(try constant(value))
        case .prefix("!", let value): return try constant(value) == 0 ? 1 : 0
        case .ternary(let condition, let a, let b): return try constant(condition) != 0 ? constant(a) : constant(b)
        case .binary(let op, let left, let right):
            let a = try constant(left), b = try constant(right)
            switch op {
            case "+": return a + b
            case "-": return a - b
            case "*": return a * b
            case "/": return b == 0 ? 0 : a / b
            case "%": return b == 0 ? 0 : a % b
            case "<<": return a << b
            case ">>": return a >> b
            case "&": return a & b
            case "|": return a | b
            case "^": return a ^ b
            case "&&": return a != 0 && b != 0 ? 1 : 0
            case "||": return a != 0 || b != 0 ? 1 : 0
            case "==": return a == b ? 1 : 0
            case "!=": return a != b ? 1 : 0
            case "<": return a < b ? 1 : 0
            case ">": return a > b ? 1 : 0
            case "<=": return a <= b ? 1 : 0
            case ">=": return a >= b ? 1 : 0
            default: break
            }
        default: break
        }
        throw MSLError("a number it needs to know ahead isn't constant", line: expr.line)
    }
}
