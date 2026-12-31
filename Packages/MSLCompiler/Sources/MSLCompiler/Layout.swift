// How Metal lays types out in a buffer, and the WGSL that reads the same bytes. WGSL's own
// layout agrees for 32-bit numbers, their vectors and matrices; `half`, `short`, `uchar`, packed
// vectors and `bool` are kept as the words that hold them, with a function to load and store.

/// How a value sits in memory.
enum MemoryForm: Equatable {
    /// As WGSL holds it.
    case same
    /// As `type`, through a load and a store function (nil where it can't be stored).
    case through(type: String, load: String, store: String)
    /// Part of a 32-bit word: how many bits, of what.
    case part(bits: Int, Scalar)
    /// A struct with members that aren't `same`, through its own load and store.
    case structure(String)
    /// An array with elements that aren't `same`.
    case elements
}

struct FieldPlace {
    var type: MType
    var offset: Int
    var form: MemoryForm
    /// The member of the memory struct that holds it.
    var member: String
}

struct StructLayout {
    var fields: [String: FieldPlace] = [:]
    var size = 0
    var alignment = 1
    /// Whether the struct's own WGSL form reads its bytes.
    var isSame = true
    /// The memory struct's members, in order.
    var members: [(name: String, type: String, offset: Int)] = []
    var hasAtomics = false
}

extension Emitter {
    static func align(_ value: Int, _ alignment: Int) -> Int { (value + alignment - 1) / alignment * alignment }

    /// Bytes and alignment in a Metal buffer.
    func size(_ type: MType, line: Int = 0) throws -> (size: Int, alignment: Int) {
        switch type {
        case .scalar(let s), .atomic(let s): return (s.size, s.size)
        case .vector(let s, let n): let bytes = s.size * (n == 3 ? 4 : n); return (bytes, bytes)
        case .packed(let s, let n): return (s.size * n, s.size)
        case .matrix(let s, let columns, let rows): let column = s.size * (rows == 3 ? 4 : rows); return (column * columns, column)
        case .array(let element, let count):
            let one = try size(element, line: line)
            return (Self.align(one.size, one.alignment) * count, one.alignment)
        case .structure(let name):
            let layout = try layout(name, line: line)
            return (layout.size, layout.alignment)
        default: throw MSLError("a buffer holds \(describe(type)), which WebGPU can't", line: line)
        }
    }

    func form(_ type: MType, line: Int = 0) throws -> MemoryForm {
        switch type {
        case .atomic: return .same
        case .scalar(let s): return s.size == 4 ? .same : .part(bits: s.size * 8, s)
        case .vector(let s, let n):
            if s.size == 4 { return .same }
            if s.size * n == 2 { return .part(bits: 16, s) }
            let words = (s.size * n + 3) / 4
            return .through(type: words == 1 ? "u32" : "vec2u", load: "ld_\(s.rawValue)\(n)", store: "st_\(s.rawValue)\(n)")
        case .packed(let s, let n):
            if s.size == 4 { return .through(type: "array<\(s.wgsl), \(n)>", load: "ld_packed_\(s.rawValue)\(n)", store: "st_packed_\(s.rawValue)\(n)") }
            guard s.size * n == 4 || s.size * n == 8 else { throw MSLError("a buffer holds \(describe(type)), whose bytes share words with others", line: line) }
            return .through(type: s.size * n == 4 ? "u32" : "vec2u", load: "ld_\(s.rawValue)\(n)", store: "st_\(s.rawValue)\(n)")
        case .matrix(let s, _, _):
            guard s == .float else { throw MSLError("a buffer holds a matrix of halves", line: line) }
            return .same
        case .array(let element, _): return try form(element, line: line) == .same ? .same : .elements
        case .structure(let name): return try layout(name, line: line).isSame ? .same : .structure(name)
        default: throw MSLError("a buffer holds \(describe(type)), which WebGPU can't", line: line)
        }
    }

    /// The WGSL type that holds a value in memory.
    func memoryType(_ type: MType, line: Int = 0) throws -> String {
        switch try form(type, line: line) {
        case .through(let held, _, _): return held
        case .part: return "u32"
        case .structure(let name): _ = try memoryStruct(name); return "M_\(name)"
        case .elements:
            guard case .array(let element, let count) = type else { break }
            if case .part(let bits, _) = try form(element, line: line) { return "array<u32, \((count * bits + 31) / 32)>" }
            return "array<\(try memoryType(element, line: line)), \(count)>"
        case .same:
            if case .atomic(let s) = type { return "atomic<\(s.wgsl)>" }
            if case .array(let element, let count) = type { return "array<\(try memoryType(element, line: line)), \(count)>" }
            if case .structure(let name) = type, try layout(name).hasAtomics { _ = try memoryStruct(name); return "M_\(name)" }
        }
        return try valueType(type, line: line)
    }

    func layout(_ name: String, line: Int = 0) throws -> StructLayout {
        if let made = layouts[name] { return made }
        guard let fields = file.structs[name] else { throw MSLError("\(name) isn't a struct of the file", line: line) }
        var out = StructLayout()
        for field in fields {
            let bytes = try size(field.type, line: line)
            let form = try form(field.type, line: line)
            let offset = Self.align(out.size, bytes.alignment)
            var member = "m_" + field.name
            if case .part = form {
                member = "w_\(offset / 4)"
                if !out.members.contains(where: { $0.name == member }) { out.members.append((member, "u32", offset / 4 * 4)) }
            } else {
                guard offset % 4 == 0 else { throw MSLError("\(name).\(field.name) starts inside a word, which WebGPU can't bind", line: line) }
                out.members.append((member, try memoryType(field.type, line: line), offset))
            }
            if form != .same { out.isSame = false }
            if case .atomic = field.type { out.hasAtomics = true }
            if case .array(.atomic, _) = field.type { out.hasAtomics = true }
            if case .structure(let inner) = field.type, try layout(inner).hasAtomics { out.hasAtomics = true }
            out.fields[field.name] = FieldPlace(type: field.type, offset: offset, form: form, member: member)
            out.size = offset + bytes.size
            out.alignment = max(out.alignment, bytes.alignment)
        }
        out.size = Self.align(max(out.size, 1), out.alignment)
        guard out.size % 4 == 0 else { throw MSLError("\(name) is \(out.size) bytes, and WebGPU's buffers go by words of four", line: line) }
        layouts[name] = out
        return out
    }

    /// Whether WebGPU lets a uniform buffer hold it: arrays there step by 16 bytes.
    func fitsUniform(_ type: MType) -> Bool {
        switch type {
        case .scalar(let s): return s.size == 4
        case .vector, .matrix: return true
        case .packed(let s, _): return s.size < 4
        case .array(let element, _):
            guard let bytes = try? size(element), Self.align(bytes.size, bytes.alignment) % 16 == 0 else { return false }
            return fitsUniform(element)
        case .structure(let name):
            guard let layout = try? layout(name), !layout.hasAtomics else { return false }
            return layout.fields.values.allSatisfy { field in
                if case .part = field.form { return true }
                if case .structure = field.type { return field.offset % 16 == 0 && fitsUniform(field.type) && ((try? size(field.type).size) ?? 1) % 16 == 0 }
                return fitsUniform(field.type)
            }
        default: return false
        }
    }

    /// Declares a struct as the bytes a buffer holds, with its load and store when its own
    /// WGSL form isn't those bytes.
    func memoryStruct(_ name: String) throws -> String {
        let layout = try layout(name)
        guard declared.insert("M_" + name).inserted else { return "M_\(name)" }
        declarations.append(try structText("M_" + name, layout))
        return "M_\(name)"
    }

    /// A struct's members at the offsets Metal gives them.
    func structText(_ name: String, _ layout: StructLayout) throws -> String {
        var lines: [String] = []
        for (n, member) in layout.members.enumerated() {
            let next = n + 1 < layout.members.count ? layout.members[n + 1].offset : layout.size
            lines.append("  @size(\(next - member.offset)) \(member.name): \(member.type),")
        }
        return "struct \(name) {\n\(lines.joined(separator: "\n"))\n}"
    }

    /// The function that loads a whole struct from its memory form.
    func structLoad(_ name: String, line: Int) throws -> String {
        let function = "ldm_\(name)"
        guard declared.insert(function).inserted else { return function }
        let memory = try memoryStruct(name)
        let values = try (file.structs[name] ?? []).map { field -> String in
            let place = try layout(name).fields[field.name]!
            return try load(Place.memory(Reference("m.\(place.member)"), place.form, field.type, shift: "\(place.offset % 4 * 8)u"), line: line)
        }
        _ = try valueType(.structure(name))
        functionTexts.append("fn \(function)(m: \(memory)) -> S_\(name) { return S_\(name)(\(values.joined(separator: ", "))); }")
        return function
    }

    func structStore(_ name: String, line: Int) throws -> String {
        let function = "stm_\(name)"
        guard declared.insert(function).inserted else { return function }
        let memory = try memoryStruct(name)
        _ = try valueType(.structure(name))
        var lines = ["var m: \(memory);"]
        for field in file.structs[name] ?? [] {
            let place = try layout(name).fields[field.name]!
            lines.append(try storeText(Place.memory(Reference("m.\(place.member)"), place.form, field.type, shift: "\(place.offset % 4 * 8)u"), "v.m_\(field.name)", line: line))
        }
        functionTexts.append("fn \(function)(v: S_\(name)) -> \(memory) { \(lines.joined(separator: " ")) return m; }")
        return function
    }

    // MARK: Loads and stores

    /// The load and store functions the forms name, by name; made when first used.
    static let memoryFunctions: [String: String] = {
        var out: [String: String] = [
            "ld_half2": "(x: u32) -> vec2f { return unpack2x16float(x); }", "st_half2": "(v: vec2f) -> u32 { return pack2x16float(v); }",
            "ld_half3": "(x: vec2u) -> vec3f { return vec3f(unpack2x16float(x.x), unpack2x16float(x.y).x); }",
            "st_half3": "(v: vec3f) -> vec2u { return vec2u(pack2x16float(v.xy), pack2x16float(vec2f(v.z, 0.0))); }",
            "ld_half4": "(x: vec2u) -> vec4f { return vec4f(unpack2x16float(x.x), unpack2x16float(x.y)); }",
            "st_half4": "(v: vec4f) -> vec2u { return vec2u(pack2x16float(v.xy), pack2x16float(v.zw)); }",
            "ld_ushort2": "(x: u32) -> vec2u { return vec2u(x & 0xffffu, x >> 16u); }", "st_ushort2": "(v: vec2u) -> u32 { return (v.x & 0xffffu) | (v.y << 16u); }",
            "ld_ushort3": "(x: vec2u) -> vec3u { return vec3u(x.x & 0xffffu, x.x >> 16u, x.y & 0xffffu); }",
            "st_ushort3": "(v: vec3u) -> vec2u { return vec2u((v.x & 0xffffu) | (v.y << 16u), v.z & 0xffffu); }",
            "ld_ushort4": "(x: vec2u) -> vec4u { return vec4u(x.x & 0xffffu, x.x >> 16u, x.y & 0xffffu, x.y >> 16u); }",
            "st_ushort4": "(v: vec4u) -> vec2u { return vec2u((v.x & 0xffffu) | (v.y << 16u), (v.z & 0xffffu) | (v.w << 16u)); }",
            "ld_short2": "(x: u32) -> vec2i { let i = bitcast<i32>(x); return vec2i(extractBits(i, 0u, 16u), extractBits(i, 16u, 16u)); }",
            "st_short2": "(v: vec2i) -> u32 { let u = bitcast<vec2u>(v); return (u.x & 0xffffu) | (u.y << 16u); }",
            "ld_short3": "(x: vec2u) -> vec3i { let i = bitcast<vec2i>(x); return vec3i(extractBits(i.x, 0u, 16u), extractBits(i.x, 16u, 16u), extractBits(i.y, 0u, 16u)); }",
            "st_short3": "(v: vec3i) -> vec2u { let u = bitcast<vec3u>(v); return vec2u((u.x & 0xffffu) | (u.y << 16u), u.z & 0xffffu); }",
            "ld_short4": "(x: vec2u) -> vec4i { let i = bitcast<vec2i>(x); return vec4i(extractBits(i.x, 0u, 16u), extractBits(i.x, 16u, 16u), extractBits(i.y, 0u, 16u), extractBits(i.y, 16u, 16u)); }",
            "st_short4": "(v: vec4i) -> vec2u { let u = bitcast<vec4u>(v); return vec2u((u.x & 0xffffu) | (u.y << 16u), (u.z & 0xffffu) | (u.w << 16u)); }",
            "ld_uchar3": "(x: u32) -> vec3u { return vec3u(x & 0xffu, (x >> 8u) & 0xffu, (x >> 16u) & 0xffu); }",
            "st_uchar3": "(v: vec3u) -> u32 { return (v.x & 0xffu) | ((v.y & 0xffu) << 8u) | ((v.z & 0xffu) << 16u); }",
            "ld_uchar4": "(x: u32) -> vec4u { return vec4u(x & 0xffu, (x >> 8u) & 0xffu, (x >> 16u) & 0xffu, x >> 24u); }",
            "st_uchar4": "(v: vec4u) -> u32 { return (v.x & 0xffu) | ((v.y & 0xffu) << 8u) | ((v.z & 0xffu) << 16u) | (v.w << 24u); }",
            "ld_char3": "(x: u32) -> vec3i { let i = bitcast<i32>(x); return vec3i(extractBits(i, 0u, 8u), extractBits(i, 8u, 8u), extractBits(i, 16u, 8u)); }",
            "st_char3": "(v: vec3i) -> u32 { let u = bitcast<vec3u>(v); return (u.x & 0xffu) | ((u.y & 0xffu) << 8u) | ((u.z & 0xffu) << 16u); }",
            "ld_char4": "(x: u32) -> vec4i { let i = bitcast<i32>(x); return vec4i(extractBits(i, 0u, 8u), extractBits(i, 8u, 8u), extractBits(i, 16u, 8u), extractBits(i, 24u, 8u)); }",
            "st_char4": "(v: vec4i) -> u32 { let u = bitcast<vec4u>(v); return (u.x & 0xffu) | ((u.y & 0xffu) << 8u) | ((u.z & 0xffu) << 16u) | (u.w << 24u); }",
        ]
        for (name, w, v) in [("float", "f32", "f"), ("int", "i32", "i"), ("uint", "u32", "u")] {
            for n in 2...4 {
                let read = (0..<n).map { "a[\($0)]" }.joined(separator: ", ")
                let write = ["v.x", "v.y", "v.z", "v.w"].prefix(n).joined(separator: ", ")
                out["ld_packed_\(name)\(n)"] = "(a: array<\(w), \(n)>) -> vec\(n)\(v) { return vec\(n)\(v)(\(read)); }"
                out["st_packed_\(name)\(n)"] = "(v: vec\(n)\(v)) -> array<\(w), \(n)> { return array<\(w), \(n)>(\(write)); }"
            }
        }
        return out
    }()

    func use(_ function: String, line: Int) throws -> String {
        if declared.insert(function).inserted {
            guard let text = Self.memoryFunctions[function] ?? Self.helperFunctions[function] else { throw MSLError("no way to reach \(function)", line: line) }
            functionTexts.append("fn \(function)\(text)")
        }
        return function
    }

    /// A place's value.
    func load(_ place: Place, line: Int) throws -> String {
        switch place {
        case .memory(let reference, let form, let type, let shift):
            let code = reference.hasAtomicWords ? "atomicLoad(&\(reference.code))" : reference.code
            switch form {
            case .same: return code
            case .through(_, let load, _): return "\(try use(load, line: line))(\(code))"
            case .part(let bits, let scalar):
                let mask = bits == 8 ? "0xffu" : "0xffffu"
                switch (scalar, type) {
                case (.half, _): return "unpack2x16float(\(code) >> \(shift)).x"
                case (.bool, _): return "(((\(code) >> \(shift)) & 0xffu) != 0u)"
                case (_, .vector(let s, 2)):
                    let part = { (at: String) in s.isUnsigned ? "((\(code) >> (\(shift) + \(at))) & 0xffu)" : "extractBits(bitcast<i32>(\(code)), \(shift) + \(at), 8u)" }
                    return "vec2\(s.suffix)(\(part("0u")), \(part("8u")))"
                case (.short, _), (.char, _): return "extractBits(bitcast<i32>(\(code)), \(shift), \(bits)u)"
                default: return "((\(code) >> \(shift)) & \(mask))"
                }
            case .structure(let name): return "\(try structLoad(name, line: line))(\(code))"
            case .elements:
                guard case .array(let element, let count) = type, count <= 64 else { throw MSLError("it copies a large array of \(describe(type)) at once", line: line) }
                let pointer = Pointer(base: reference, index: "0", element: element, space: .device)
                let values = try (0..<count).map { try load(try self.place(pointer, at: "\($0)", line: line), line: line) }
                return "\(try valueType(type))(\(values.joined(separator: ", ")))"
            }
        case .swizzle(let base, let components, _):
            return "\(try load(base, line: line)).\(Self.letters(components))"
        }
    }

    static func letters(_ components: [Int]) -> String { String(components.map { Array("xyzw")[$0] }) }

    /// The statement that puts `value` in a place.
    func storeText(_ place: Place, _ value: String, line: Int) throws -> String {
        switch place {
        case .memory(let reference, let form, let type, let shift):
            let code = reference.code
            switch form {
            case .same: return "\(code) = \(value);"
            case .through(_, _, let store): return "\(code) = \(try use(store, line: line))(\(value));"
            case .part(let bits, let scalar):
                // Threads that write neighbours in an array of these share a word, so there the
                // words are atomic; two members of one struct are taken to be one thread's.
                if reference.isShared, !reference.hasAtomicWords, reference.parts.count == 2, reference.parts[1] == "]", let root = Int(reference.parts[0].dropFirst().dropLast()) { throw NeedsAtomicWords(root: root) }
                let mask = bits == 8 ? "0xffu" : "0xffffu"
                var word = value
                switch (scalar, type) {
                case (.half, _): word = "pack2x16float(vec2f(\(value), 0.0))"
                case (.bool, _): word = "select(0u, 1u, \(value))"
                case (_, .vector): throw MSLError("it writes a pair of bytes", line: line)
                case (.short, _), (.char, _): word = "bitcast<u32>(\(value))"
                default: break
                }
                if reference.hasAtomicWords {
                    // The value first: it may read what's about to be cleared.
                    let bits = temporary()
                    output.append("let \(bits) = (\(word) & \(mask)) << \(shift);")
                    return "atomicAnd(&\(code), ~(\(mask) << \(shift))); atomicOr(&\(code), \(bits));"
                }
                return "\(code) = (\(code) & ~(\(mask) << \(shift))) | ((\(word) & \(mask)) << \(shift));"
            case .structure(let name): return "\(code) = \(try structStore(name, line: line))(\(value));"
            case .elements:
                guard case .array(let element, let count) = type, count <= 64 else { throw MSLError("it copies a large array of \(describe(type)) at once", line: line) }
                let pointer = Pointer(base: reference, index: "0", element: element, space: .thread)
                return try (0..<count).map { try storeText(try self.place(pointer, at: "\($0)", line: line), "\(value)[\($0)]", line: line) }.joined(separator: " ")
            }
        case .swizzle(let base, let components, let scalar):
            if components.count == 1, case .memory(let reference, .same, _, _) = base {
                return "\(reference.code).\(Self.letters(components)) = \(value);"
            }
            guard let width = base.type.components?.count else { throw MSLError("it writes parts of something that isn't a vector", line: line) }
            let new = temporary(), old = temporary()
            output.append("let \(new) = \(value);")
            output.append("let \(old) = \(try load(base, line: line));")
            let parts = (0..<width).map { n -> String in
                guard let k = components.lastIndex(of: n) else { return "\(old).\(Self.letters([n]))" }
                return components.count == 1 ? new : "\(new).\(Self.letters([k]))"
            }
            return try storeText(base, "vec\(width)\(scalar.wgsl == "bool" ? "<bool>" : scalar.suffix)(\(parts.joined(separator: ", ")))", line: line)
        }
    }

    /// The place a pointer points at, `offset` elements on.
    func place(_ pointer: Pointer, at offset: String, line: Int) throws -> Place {
        guard let index = pointer.index else {
            guard offset == "0" else { throw MSLError("it indexes a pointer to one value", line: line) }
            return .memory(pointer.base, pointer.space.isLaidOut ? try form(pointer.element, line: line) : .same, pointer.element, shift: "0u")
        }
        let at = index == "0" ? offset : offset == "0" ? index : "(\(index) + \(offset))"
        guard pointer.space.isLaidOut else { return .memory(pointer.base.indexed(at), .same, pointer.element, shift: "0u") }
        let form = try form(pointer.element, line: line)
        if case .part(let bits, _) = form {
            let each = 32 / bits
            return .memory(pointer.base.indexed("(\(at)) / \(each)"), form, pointer.element, shift: "(u32(\(at)) % \(each)u * \(bits)u)")
        }
        return .memory(pointer.base.indexed(at), form, pointer.element, shift: "0u")
    }
}

extension Space {
    /// Whether what's there has Metal's layout (a buffer), or is WGSL's own to arrange.
    var isLaidOut: Bool { self == .device || self == .constant }
}
