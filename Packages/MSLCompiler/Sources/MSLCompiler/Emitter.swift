// One entry function to a WGSL module. A body is walked once: each expression becomes WGSL of a
// known type, C++'s conversions written out, and what WGSL has no expression for (an assignment
// or `i++` inside one) becomes statements ahead of it. A pointer into a buffer is known here as
// the buffer and an index, so a function that takes one is made again for each buffer it is
// given; WGSL can't pass such a pointer.

/// WGSL that names a place in memory, with its index expressions kept apart so a function can be
/// made once for every index into the same buffer.
struct Reference: Equatable {
    var parts: [String]
    var indices: [String] = []
    /// Whether other threads can write there.
    var isShared = false
    /// Whether it's an array of atomic words, for values smaller than one that threads write.
    var hasAtomicWords = false

    init(_ code: String, isShared: Bool = false, hasAtomicWords: Bool = false) {
        parts = [code]
        self.isShared = isShared
        self.hasAtomicWords = hasAtomicWords
    }

    var code: String {
        var out = parts[0]
        for (n, index) in indices.enumerated() { out += index + parts[n + 1] }
        return out
    }
    func indexed(_ index: String) -> Reference {
        var out = self
        out.parts[out.parts.count - 1] += "["
        out.parts.append("]")
        out.indices.append(index)
        return out
    }
    func appending(_ text: String) -> Reference {
        var out = self
        out.parts[out.parts.count - 1] += text
        return out
    }
}

/// A pointer: the array it points into and where, or one value.
struct Pointer {
    var base: Reference
    var index: String?
    var element: MType
    var space: Space
    /// The storage buffer it reads, if one, to mark when it's written.
    var root: Int?
}

/// Somewhere a value can be put.
indirect enum Place {
    case memory(Reference, MemoryForm, MType, shift: String)
    case swizzle(Place, [Int], Scalar)

    var type: MType {
        switch self {
        case .memory(_, _, let type, _): return type
        case .swizzle(_, let components, let scalar): return .of(scalar, components.count)
        }
    }
}

struct TextureUse: Equatable {
    var name: String
    var index: Int
    var type: TextureType
}

struct SamplerUse: Equatable {
    var name: String
    var index: Int?
    var description: MSLSampler?
}

/// An expression's value.
struct Value {
    var code: String
    var type: MType
    /// Set for an integer literal.
    var literal: Int?
    var place: Place?
    var pointer: Pointer?
    var root: Int?
    var space: Space = .thread
    var texture: TextureUse?
    var sampler: SamplerUse?

    init(_ code: String, _ type: MType) {
        self.code = code
        self.type = type
    }
}

/// Thrown to start a function over with a buffer's words atomic.
struct NeedsAtomicWords: Error { let root: Int }

final class Emitter {
    let file: Parser
    let stage: MSLStage
    /// The buffers of small values that threads write.
    let atomicRoots: Set<Int>

    // The module's text.
    var declarations: [String] = []
    var functionTexts: [String] = []
    var declared: Set<String> = []
    var layouts: [String: StructLayout] = [:]
    var madeFunctions: [String: (name: String, returns: MType)] = [:]
    var bindings: [MSLBinding] = []
    /// The storage buffers written, by index.
    var written: Set<Int> = []
    var usesSystem = false
    var usesBarrier = false
    var texturesCompared: Set<Int> = []
    var samplersCompared: Set<String> = []
    var constantSamplers: [MSLSampler] = []

    // The function being made.
    var output: [String] = []
    var scopes: [[String: Value]] = [[:]]
    var returns = MType.void
    var temporaries = 0
    var names = 0

    init(file: Parser, stage: MSLStage, atomicRoots: Set<Int> = []) {
        self.atomicRoots = atomicRoots
        self.file = file
        self.stage = stage
    }

    func temporary() -> String {
        temporaries += 1
        return "t\(temporaries)"
    }

    func describe(_ type: MType) -> String {
        switch type {
        case .void: return "void"
        case .auto: return "auto"
        case .sampler: return "a sampler"
        case .scalar(let s): return s.rawValue
        case .vector(let s, let n): return "\(s.rawValue)\(n)"
        case .packed(let s, let n): return "packed_\(s.rawValue)\(n)"
        case .matrix(let s, let c, let r): return "\(s.rawValue)\(c)x\(r)"
        case .array(let element, let n): return "\(describe(element))[\(n)]"
        case .structure(let name): return name
        case .atomic(let s): return "atomic_\(s.rawValue)"
        case .texture(let t): return "texture\(t.dimension)"
        case .pointer(let to, let space, let isReference, _): return "\(space.rawValue) \(describe(to))\(isReference ? "&" : "*")"
        }
    }

    // MARK: Types

    /// The WGSL type a value is computed with.
    func valueType(_ type: MType, line: Int = 0) throws -> String {
        switch type {
        case .scalar(let s): return s.wgsl
        case .vector(let s, let n), .packed(let s, let n): return s == .bool ? "vec\(n)<bool>" : "vec\(n)\(s.suffix)"
        case .matrix(_, let columns, let rows): return "mat\(columns)x\(rows)f"
        case .array(let element, let count):
            guard count > 0 else { throw MSLError("an array without a count", line: line) }
            return "array<\(try valueType(element, line: line)), \(count)>"
        case .atomic(let s): return "atomic<\(s.wgsl)>"
        case .structure(let name):
            if declared.insert("S_" + name).inserted {
                guard let fields = file.structs[name] else { throw MSLError("\(name) isn't a struct of the file", line: line) }
                // The same declaration serves its bytes in a buffer where WGSL reads them as they are.
                if let layout = try? layout(name), layout.isSame, !layout.hasAtomics {
                    declarations.append(try structText("S_" + name, layout))
                } else {
                    let members = try fields.map { field -> String in
                        if case .pointer = field.type { throw MSLError("\(name) holds a pointer (an argument buffer), which WebGPU has no form of", line: line) }
                        if case .texture = field.type { throw MSLError("\(name) holds a texture (an argument buffer), which WebGPU has no form of", line: line) }
                        return "  m_\(field.name): \(try valueType(field.type, line: line)),"
                    }
                    declarations.append("struct S_\(name) {\n\(members.joined(separator: "\n"))\n}")
                }
            }
            return "S_\(name)"
        default: throw MSLError("\(describe(type)) isn't a value WGSL can hold", line: line)
        }
    }

    /// `value` as `type`.
    func convert(_ value: Value, _ type: MType, line: Int) throws -> String {
        if let literal = value.literal {
            if case .scalar(let s) = type { return Self.number(literal, s) }
            if case .vector(let s, _) = type { return "\(try valueType(type))(\(Self.number(literal, s)))" }
        }
        if value.pointer != nil, value.place == nil { throw MSLError("it uses a pointer as a \(describe(type))", line: line) }
        if value.type == type { return value.code }
        switch (value.type, type) {
        case (.scalar(let a), .scalar(let b)):
            return a.wgsl == b.wgsl ? value.code : "\(b.wgsl)(\(value.code))"
        case (.scalar(let a), .vector(let b, _)), (.scalar(let a), .packed(let b, _)):
            return "\(try valueType(type))(\(a.wgsl == b.wgsl ? value.code : "\(b.wgsl)(\(value.code))"))"
        case (.vector(let a, let m), .vector(let b, let n)), (.packed(let a, let m), .vector(let b, let n)), (.vector(let a, let m), .packed(let b, let n)), (.packed(let a, let m), .packed(let b, let n)):
            guard m == n else { break }
            return a.wgsl == b.wgsl ? value.code : "\(try valueType(type))(\(value.code))"
        case (.matrix(_, let c, let r), .matrix(_, let d, let q)) where c == d && r == q: return value.code
        case (.atomic(let a), .scalar(let b)):
            let loaded = "atomicLoad(&\(value.code))"
            return a.wgsl == b.wgsl ? loaded : "\(b.wgsl)(\(loaded))"
        case (.array(let a, let m), .array(let b, let n)) where m == n:
            if try valueType(a) == valueType(b) { return value.code }
        default: break
        }
        throw MSLError("it uses a \(describe(value.type)) as a \(describe(type))", line: line)
    }

    static func number(_ value: Int, _ scalar: Scalar) -> String {
        switch scalar.wgsl {
        case "f32": return value < 0 ? "(\(value).0f)" : "\(value).0f"
        case "bool": return value != 0 ? "true" : "false"
        case "u32": return "\(UInt32(truncatingIfNeeded: value))u"
        default:
            let wrapped = Int32(truncatingIfNeeded: value)
            if wrapped == Int32.min { return "(-2147483647i - 1i)" }
            return wrapped < 0 ? "(\(wrapped)i)" : "\(wrapped)i"
        }
    }

    /// An index as WGSL's `i32`.
    func index(_ value: Value, line: Int) throws -> String {
        if let literal = value.literal { return "\(literal)" }
        guard case .scalar(let s)? = value.type.components.map({ MType.of($0.scalar, $0.count) }), !s.isFloat else { throw MSLError("it indexes with a \(describe(value.type))", line: line) }
        return s.wgsl == "i32" ? value.code : "i32(\(value.code))"
    }

    /// An initializer (`{1, 2}`, `{}`, an expression) as `type`.
    func initial(_ expr: Expr, _ type: MType) throws -> String {
        guard case .list(let values) = expr.kind else { return try convert(try emit(expr), type, line: expr.line) }
        let name = try valueType(type, line: expr.line)
        if values.isEmpty { return "\(name)()" }
        switch type {
        case .structure(let structure):
            let fields = file.structs[structure] ?? []
            var parts: [String] = []
            for (n, field) in fields.enumerated() {
                let named = values.first { $0.0 == field.name }
                if let value = named?.1 ?? (values[0].0 == nil && n < values.count ? values[n].1 : nil) {
                    parts.append(try initial(value, field.type))
                } else {
                    parts.append("\(try valueType(field.type))()")
                }
            }
            return "\(name)(\(parts.joined(separator: ", ")))"
        case .array(let element, let count):
            let parts = try (0..<count).map { n in n < values.count ? try initial(values[n].1, element) : "\(try valueType(element))()" }
            return "\(name)(\(parts.joined(separator: ", ")))"
        case .scalar:
            return try initial(values[0].1, type)
        default:
            return try construct(type, values.map(\.1), line: expr.line).code
        }
    }

    // MARK: Names

    func find(_ name: String) -> Value? {
        for scope in scopes.reversed() { if let value = scope[name] { return value } }
        return nil
    }

    func bind(_ name: String, _ value: Value) { scopes[scopes.count - 1][name] = value }

    /// A local variable's value and place.
    func variable(_ code: String, _ type: MType) -> Value {
        var value = Value(code, type)
        value.place = .memory(Reference(code), .same, type, shift: "0u")
        return value
    }

    /// A place's value, ready to use.
    func value(at place: Place, root: Int?, space: Space, line: Int) throws -> Value {
        var value = Value(try load(place, line: line), place.type)
        value.place = place
        value.root = root
        value.space = space
        return value
    }

    /// A constant of the file, declared when first used.
    func global(_ decl: VariableDecl) throws -> Value {
        let name = "c_\(decl.name)"
        guard let initializer = decl.value else { throw MSLError("the constant \(decl.name) has no value", line: decl.line) }
        if declared.insert(name).inserted {
            let saved = (output, scopes)
            output = []
            scopes = [[:]]
            defer { (output, scopes) = saved }
            let code = try initial(initializer, decl.type)
            guard output.isEmpty else { throw MSLError("the constant \(decl.name) takes statements to work out", line: decl.line) }
            // An array read by a running index is quicker from a variable than from a constant.
            var isArray = false
            if case .array = decl.type { isArray = true }
            declarations.append("\(isArray ? "var<private>" : "const") \(name): \(try valueType(decl.type, line: decl.line)) = \(code);")
        }
        guard case .array = decl.type else { return Value(name, decl.type) }
        var value = variable(name, decl.type)
        value.space = .threadgroup   // named where it's used, as shared memory is
        return value
    }

    // MARK: Statements

    func statements(_ list: [Stmt]) throws {
        scopes.append([:])
        defer { scopes.removeLast() }
        for statement in list { try emit(statement) }
    }

    func block(_ statement: Stmt) throws {
        if case .block(let list) = statement { try statements(list) } else { try statements([statement]) }
    }

    func emit(_ statement: Stmt) throws {
        switch statement {
        case .block(let list):
            if list.isEmpty { return }
            output.append("{")
            try statements(list)
            output.append("}")
        case .variables(let list):
            for decl in list { try declare(decl) }
        case .sampler(let name, let sampler):
            var value = Value("", .sampler)
            value.sampler = constantSampler(sampler)
            bind(name, value)
        case .expression(let expr):
            try effect(expr)
        case .branch(let condition, let then, let otherwise):
            output.append("if (\(try test(condition))) {")
            try block(then)
            if let otherwise {
                output.append("} else {")
                try block(otherwise)
            }
            output.append("}")
        case .loop(let start, let condition, let step, let body):
            scopes.append([:])
            defer { scopes.removeLast() }
            output.append("{")
            if let start { try emit(start) }
            output.append("loop {")
            if let condition { output.append("if (!(\(try test(condition)))) { break; }") }
            try block(body)
            if let step {
                output.append("continuing {")
                try effect(step)
                output.append("}")
            }
            output.append("}")
            output.append("}")
        case .doWhile(let body, let condition):
            output.append("loop {")
            try block(body)
            output.append("continuing {")
            output.append("break if (!(\(try test(condition))));")
            output.append("}")
            output.append("}")
        case .choose(let subject, let cases):
            let value = try emit(subject)
            guard let scalar = value.type.components?.scalar, !scalar.isFloat, scalar != .bool else { throw MSLError("it switches on a \(describe(value.type))", line: subject.line) }
            output.append("switch (\(value.literal.map { Self.number($0, scalar) } ?? value.code)) {")
            var hasDefault = false
            for (n, one) in cases.enumerated() {
                var labels = try one.values.map { Self.number(try file.constant($0), scalar) }
                if one.isDefault { labels.append("default"); hasDefault = true }
                var body = one.body
                if case .block(let inner)? = body.first, body.count == 1 { body = inner }
                switch body.last {
                case .leave: body.removeLast()
                case .give, .next: break
                default: if n + 1 < cases.count { throw MSLError("a switch case falls through to the next", line: subject.line) }
                }
                output.append("case \(labels.joined(separator: ", ")): {")
                try statements(body)
                output.append("}")
            }
            if !hasDefault { output.append("default: {}") }
            output.append("}")
        case .give(let expr, _):
            guard let expr else {
                output.append("return;")
                return
            }
            if returns == .void { try effect(expr); output.append("return;"); return }
            let code = try initial(expr, returns)
            output.append("return \(code);")
        case .leave: output.append("break;")
        case .next: output.append("continue;")
        }
    }

    /// A condition as WGSL's `bool`.
    func test(_ expr: Expr) throws -> String { try convert(try emit(expr), .bool, line: expr.line) }

    private func declare(_ decl: VariableDecl) throws {
        if case .pointer(let element, _, let isReference, _) = decl.type {
            guard let initializer = decl.value else { throw MSLError("the pointer \(decl.name) starts nowhere", line: decl.line) }
            let source = try emit(initializer)
            if isReference {
                // Another name for a place: its indices are worked out once, here.
                guard let place = source.place else {
                    let code = try declareValue(decl.name, element == .auto ? source.type : element, try convert(source, element == .auto ? source.type : element, line: decl.line))
                    bind(decl.name, variable(code, element == .auto ? source.type : element))
                    return
                }
                bind(decl.name, try value(at: settled(place), root: source.root, space: source.space, line: decl.line))
                return
            }
            guard var pointer = source.pointer else { throw MSLError("the pointer \(decl.name) doesn't start from a buffer or a variable", line: decl.line) }
            guard element == .auto || pointer.element == element else { throw MSLError("the pointer \(decl.name) reads \(describe(pointer.element)) as \(describe(element))", line: decl.line) }
            pointer.base = settled(pointer.base)
            if let index = pointer.index {
                let name = "\(unique(decl.name))"
                output.append("var \(name): i32 = \(index);")
                pointer.index = name
            }
            var value = Value("", .pointer(pointer.element, pointer.space, isReference: false, isConst: false))
            value.pointer = pointer
            bind(decl.name, value)
            return
        }
        if decl.space == .threadgroup {
            guard stage == .kernel else { throw MSLError("threadgroup memory outside a kernel", line: decl.line) }
            let name = "g_\(decl.name)_\(names)"
            names += 1
            declarations.append("var<workgroup> \(name): \(try valueType(decl.type, line: decl.line));")
            var value = variable(name, decl.type)
            value.space = .threadgroup
            bind(decl.name, value)
            return
        }
        var type = decl.type
        guard let initializer = decl.value else {
            let name = unique(decl.name)
            output.append("var \(name): \(try valueType(type, line: decl.line));")
            bind(decl.name, variable(name, type))
            return
        }
        if type == .auto {
            let source = try emit(initializer)
            if source.pointer != nil, source.place == nil {
                var pointed = decl
                pointed.type = .pointer(.auto, .thread, isReference: false, isConst: true)
                try declare(pointed)
                return
            }
            type = source.type
            let name = try declareValue(decl.name, type, try convert(source, type, line: decl.line))
            bind(decl.name, variable(name, type))
            return
        }
        let code = try initial(initializer, type)
        bind(decl.name, variable(try declareValue(decl.name, type, code), type))
    }

    private func declareValue(_ name: String, _ type: MType, _ code: String) throws -> String {
        let made = unique(name)
        output.append("var \(made): \(try valueType(type)) = \(code);")
        return made
    }

    /// A name no other in the function has: C++ lets an inner scope reuse one that its own
    /// initializer reads.
    func unique(_ name: String) -> String {
        names += 1
        return "v_\(name)_\(names)"
    }

    /// A reference whose indices are constants or variables of their own, so using it twice, or
    /// after what they were worked out from changes, reads the same place.
    func settled(_ reference: Reference) -> Reference {
        var out = reference
        for (n, index) in reference.indices.enumerated() where Int(index) == nil {
            let name = temporary()
            output.append("let \(name) = \(index);")
            out.indices[n] = name
        }
        return out
    }

    func settled(_ place: Place) -> Place {
        switch place {
        case .memory(let reference, let form, let type, let shift): return .memory(settled(reference), form, type, shift: shift)
        case .swizzle(let base, let components, let scalar): return .swizzle(settled(base), components, scalar)
        }
    }

    /// An expression for what it does.
    func effect(_ expr: Expr) throws {
        switch expr.kind {
        case .comma(let a, let b):
            try effect(a)
            try effect(b)
        case .prefix("++", let target), .postfix("++", let target): try step(target, "+", line: expr.line)
        case .prefix("--", let target), .postfix("--", let target): try step(target, "-", line: expr.line)
        case .assign(let op, let target, let value): try assign(op, target, value, line: expr.line)
        case .construct(.void, let arguments): for argument in arguments { _ = try emit(argument) }
        default:
            let value = try emit(expr)
            if value.type == .void { if !value.code.isEmpty { output.append("\(value.code);") } } else if value.place == nil, value.pointer == nil, value.literal == nil { output.append("_ = \(value.code);") }
        }
    }

    private func step(_ target: Expr, _ op: String, line: Int) throws {
        try assign(op + "=", target, Expr(.int(1, unsigned: false), line), line: line)
    }

    func assign(_ op: String, _ target: Expr, _ source: Expr, line: Int) throws {
        let left = try emit(target)
        if var pointer = left.pointer, left.place == nil {
            // A pointer variable moves within its buffer.
            guard case .ident(let name) = target.kind, let index = pointer.index, index.hasPrefix("v_") else { throw MSLError("it moves a pointer that points at one value", line: line) }
            if op == "=" {
                guard let new = try emit(source).pointer, new.base == pointer.base, let at = new.index else { throw MSLError("it points \(name) at another buffer", line: line) }
                output.append("\(index) = \(at);")
            } else {
                output.append("\(index) = \(index) \(op.dropLast()) \(try self.index(try emit(source), line: line));")
            }
            pointer.index = index
            return
        }
        guard let place = left.place else { throw MSLError("it assigns to something that isn't a variable", line: line) }
        let code: String
        if op == "=" {
            code = try initial(source, left.type)
        } else {
            code = try convert(try operate(String(op.dropLast()), left, try emit(source), line: line), left.type, line: line)
        }
        if let root = left.root {
            guard left.space == .device else { throw MSLError("it writes to constant memory", line: line) }
            written.insert(root)
        }
        output.append(try storeText(place, code, line: line))
    }

    func constantSampler(_ sampler: MSLSampler) -> SamplerUse {
        let index: Int
        if let known = constantSamplers.firstIndex(of: sampler) { index = known } else {
            index = constantSamplers.count
            constantSamplers.append(sampler)
        }
        return SamplerUse(name: "cs\(index)", index: nil, description: sampler)
    }
}
