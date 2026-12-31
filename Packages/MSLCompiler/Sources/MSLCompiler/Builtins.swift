// Metal's standard library: its math by WGSL's name, or by a small function where WGSL's differs;
// its textures' methods; its atomics and barriers.

extension Emitter {
    /// Small functions for what WGSL has no builtin for, made when first used.
    static let helperFunctions: [String: String] = {
        var out: [String: String] = [
            "infinity": "() -> f32 { var bits = 0x7f800000u; return bitcast<f32>(bits); }",
            "nan": "() -> f32 { var bits = 0x7fc00000u; return bitcast<f32>(bits); }",
        ]
        for (suffix, type, flags) in [("1", "f32", "bool"), ("2", "vec2f", "vec2<bool>"), ("3", "vec3f", "vec3<bool>"), ("4", "vec4f", "vec4<bool>")] {
            // WGSL's smoothstep refuses edges that run downward, which Metal's takes.
            out["smooth" + suffix] = "(a: \(type), b: \(type), x: \(type)) -> \(type) { let t = saturate((x - a) / (b - a)); return t * t * (3.0 - 2.0 * t); }"
            out["round" + suffix] = "(x: \(type)) -> \(type) { return sign(x) * floor(abs(x) + 0.5); }"
            out["log10_" + suffix] = "(x: \(type)) -> \(type) { return log(x) * 0.4342944819; }"
            out["exp10_" + suffix] = "(x: \(type)) -> \(type) { return exp2(x * 3.3219280949); }"
            out["copysign" + suffix] = "(x: \(type), y: \(type)) -> \(type) { return select(abs(x), -abs(x), y < \(type)(0.0)); }"
            let bits = suffix == "1" ? "u32" : "vec\(suffix)u"
            out["isnan" + suffix] = "(x: \(type)) -> \(flags) { return (bitcast<\(bits)>(x) & \(bits)(0x7fffffffu)) > \(bits)(0x7f800000u); }"
            out["isinf" + suffix] = "(x: \(type)) -> \(flags) { return (bitcast<\(bits)>(x) & \(bits)(0x7fffffffu)) == \(bits)(0x7f800000u); }"
        }
        for n in 2...4 {
            out["inside\(n)"] = "(c: vec4f, uv: vec\(n)f) -> vec4f { return select(vec4f(0.0), c, all(uv >= vec\(n)f(0.0)) && all(uv <= vec\(n)f(1.0))); }"
        }
        return out
    }()

    /// Metal's functions of floats that go through component by component: WGSL's name, how many
    /// arguments, and whether whole numbers keep their type.
    private static let componentwise: [String: (name: String, count: Int, integers: Bool)] = {
        var out: [String: (String, Int, Bool)] = [:]
        for name in ["acos", "acosh", "asin", "asinh", "atan", "atanh", "ceil", "cos", "cosh", "exp", "exp2", "floor", "fract", "log", "log2", "saturate", "sin", "sinh", "sqrt", "tan", "tanh", "trunc"] { out[name] = (name, 1, false) }
        out["sign"] = ("sign", 1, false)
        out["abs"] = ("abs", 1, true)
        out["fabs"] = ("abs", 1, false)
        out["rint"] = ("round", 1, false)
        out["rsqrt"] = ("inverseSqrt", 1, false)
        for name in ["atan2", "step"] { out[name] = (name, 2, false) }
        out["pow"] = ("pow", 2, false)
        out["powr"] = ("pow", 2, false)
        out["min"] = ("min", 2, true)
        out["max"] = ("max", 2, true)
        out["fmin"] = ("min", 2, false)
        out["fmax"] = ("max", 2, false)
        out["clamp"] = ("clamp", 3, true)
        out["mix"] = ("mix", 3, false)
        out["fma"] = ("fma", 3, false)
        for name in ["popcount": "countOneBits", "clz": "countLeadingZeros", "ctz": "countTrailingZeros", "reverse_bits": "reverseBits"] { out[name.key] = (name.value, 1, true) }
        return out
    }()

    /// The scalar and width several arguments go by together.
    private func common(_ values: [Value], floats: Bool, line: Int) throws -> (Scalar, Int) {
        var width = 1
        var scalar: Scalar?
        for value in values {
            guard let (s, n) = value.type.components else { throw MSLError("a \(describe(value.type)) where a number should be", line: line) }
            width = max(width, n)
            // A literal goes along with the rest.
            if value.literal != nil, values.contains(where: { $0.literal == nil }) { continue }
            scalar = scalar.map { $0 == s ? s : Self.promoted($0, s) } ?? s
        }
        var out = scalar ?? .int
        if floats, !out.isFloat { out = .float }
        if out == .bool { out = .int }
        return (out, width)
    }

    func builtin(_ name: String, _ types: [MType], _ arguments: [Expr], line: Int) throws -> Value? {
        if name == "as_type" { return try reinterpret(try emit(arguments[0]), types[0], line: line) }
        if name.hasPrefix("atomic_") { return try atomic(name, arguments, line: line) }
        switch name {
        case "is_function_constant_defined":
            guard case .ident(let constant)? = arguments.first?.kind else { break }
            return Value(file.unset.contains(constant) ? "false" : "true", .bool)
        case "discard_fragment":
            guard stage == .fragment else { throw MSLError("discard_fragment outside a fragment function", line: line) }
            return Value("discard", .void)
        case "threadgroup_barrier", "simdgroup_barrier":
            usesBarrier = true
            guard case .ident(let flags)? = arguments.first?.kind else { return Value("workgroupBarrier()", .void) }
            return Value(flags.hasSuffix("mem_device") ? "storageBarrier()" : flags.hasSuffix("mem_texture") ? "textureBarrier()" : "workgroupBarrier()", .void)
        case "modf", "frexp", "sincos":
            let x = try emit(arguments[0])
            guard let (s, n) = x.type.components, arguments.count == 2 else { break }
            let value = try convert(x, .of(s.isFloat ? s : .float, n), line: line)
            var target = arguments[1]
            if case .prefix("&", let inner) = target.kind { target = inner }
            guard let place = try emit(target).place else { break }
            let held = temporary()
            output.append("let \(held) = \(name == "sincos" ? value : "\(name)(\(value))");")
            output.append(try storeText(place, name == "sincos" ? "cos(\(held))" : name == "modf" ? "\(held).whole" : "\(held).exp", line: line))
            return Value(name == "sincos" ? "sin(\(held))" : "\(held).fract", .of(s, n))
        default: break
        }
        let values = try arguments.map { try emit($0) }
        if let known = Self.componentwise[name], values.count == known.count {
            let (s, n) = try common(values, floats: !known.integers, line: line)
            let type = MType.of(s, n)
            return Value("\(known.name)(\(try values.map { try convert($0, type, line: line) }.joined(separator: ", ")))", type)
        }
        func floats(_ count: Int) throws -> (type: MType, width: Int, codes: [String]) {
            guard values.count == count else { throw MSLError("\(name) of \(values.count) values", line: line) }
            let (s, n) = try common(values, floats: true, line: line)
            return (.of(s, n), n, try values.map { try convert($0, .of(s, n), line: line) })
        }
        switch name {
        case "round", "smoothstep", "log10", "exp10", "copysign":
            let helper = ["round": "round", "smoothstep": "smooth", "log10": "log10_", "exp10": "exp10_", "copysign": "copysign"][name]!
            let (type, n, codes) = try floats(name == "smoothstep" ? 3 : name == "copysign" ? 2 : 1)
            return Value("\(try use("\(helper)\(n)", line: line))(\(codes.joined(separator: ", ")))", type)
        case "isnan", "isinf":
            let (_, n, codes) = try floats(1)
            return Value("\(try use("\(name)\(n)", line: line))(\(codes[0]))", .of(.bool, n))
        case "isfinite":
            let (_, n, codes) = try floats(1)
            return Value("(!(\(try use("isnan\(n)", line: line))(\(codes[0])) \(n == 1 ? "||" : "|") \(try use("isinf\(n)", line: line))(\(codes[0]))))", .of(.bool, n))
        case "fmod":
            let (type, _, codes) = try floats(2)
            return Value("(\(codes[0]) % \(codes[1]))", type)
        case "min3", "max3", "fmin3", "fmax3":
            let (s, n) = try common(values, floats: name.hasPrefix("f"), line: line)
            let codes = try values.map { try convert($0, .of(s, n), line: line) }
            let one = name.contains("min") ? "min" : "max"
            return Value("\(one)(\(one)(\(codes[0]), \(codes[1])), \(codes[2]))", .of(s, n))
        case "dot", "distance", "length", "distance_squared", "length_squared":
            let (s, n) = try common(values, floats: name != "dot", line: line)
            var codes = try values.map { try convert($0, .of(s, n), line: line) }
            if name.hasSuffix("_squared") {
                let held = temporary()
                output.append("let \(held) = \(codes.count == 2 ? "\(codes[0]) - \(codes[1])" : codes[0]);")
                codes = [held, held]
            }
            if n == 1, name != "length", name != "distance" { return Value("(\(codes[0]) * \(codes[1]))", .scalar(s)) }
            return Value("\(name.hasSuffix("_squared") ? "dot" : name)(\(codes.joined(separator: ", ")))", .scalar(s))
        case "normalize", "fast_normalize", "cross", "reflect", "faceforward":
            let (type, _, codes) = try floats(name.hasSuffix("normalize") ? 1 : name == "faceforward" ? 3 : 2)
            return Value("\(name == "faceforward" ? "faceForward" : name == "fast_normalize" ? "normalize" : name)(\(codes.joined(separator: ", ")))", type)
        case "refract":
            guard values.count == 3 else { break }
            let (s, n) = try common(Array(values.prefix(2)), floats: true, line: line)
            return Value("refract(\(try convert(values[0], .of(s, n), line: line)), \(try convert(values[1], .of(s, n), line: line)), \(try convert(values[2], .scalar(s), line: line)))", .of(s, n))
        case "ldexp":
            let (s, n) = try common([values[0]], floats: true, line: line)
            return Value("ldexp(\(try convert(values[0], .of(s, n), line: line)), \(try convert(values[1], .of(.int, n), line: line)))", .of(s, n))
        case "dfdx", "dfdy", "fwidth":
            guard stage == .fragment else { throw MSLError("\(name) outside a fragment function", line: line) }
            let (type, _, codes) = try floats(1)
            return Value("\(["dfdx": "dpdx", "dfdy": "dpdy", "fwidth": "fwidth"][name]!)(\(codes[0]))", type)
        case "any", "all":
            guard let (_, n) = values.first?.type.components else { break }
            return Value(n == 1 ? try convert(values[0], .bool, line: line) : "\(name)(\(try convert(values[0], .of(.bool, n), line: line)))", .bool)
        case "select":
            guard values.count == 3, let (_, k) = values[2].type.components else { break }
            let (s, n) = try common(Array(values.prefix(2)), floats: false, line: line)
            let bool = values[0].type.components?.scalar == .bool
            let type = MType.of(bool ? .bool : s, max(n, k))
            return Value("select(\(try convert(values[0], type, line: line)), \(try convert(values[1], type, line: line)), \(try convert(values[2], .of(.bool, max(n, k)), line: line)))", type)
        case "absdiff":
            let (s, n) = try common(values, floats: false, line: line)
            let codes = try values.map { try convert($0, .of(s, n), line: line) }
            return Value("(max(\(codes[0]), \(codes[1])) - min(\(codes[0]), \(codes[1])))", .of(s, n))
        case "extract_bits":
            guard values.count == 3 else { break }
            return Value("extractBits(\(values[0].code), \(try convert(values[1], .uint, line: line)), \(try convert(values[2], .uint, line: line)))", values[0].type)
        case "insert_bits":
            guard values.count == 4 else { break }
            return Value("insertBits(\(values[0].code), \(try convert(values[1], values[0].type, line: line)), \(try convert(values[2], .uint, line: line)), \(try convert(values[3], .uint, line: line)))", values[0].type)
        case "transpose":
            if case .matrix(let s, let c, let r)? = values.first?.type { return Value("transpose(\(values[0].code))", .matrix(s, r, c)) }
        case "determinant":
            if case .matrix(let s, _, _)? = values.first?.type { return Value("determinant(\(values[0].code))", .scalar(s)) }
        case "matrix_multiply", "simd_mul":
            return try operate("*", values[0], values[1], line: line)
        case "pack_float_to_unorm4x8": return Value("pack4x8unorm(\(values[0].code))", .uint)
        case "pack_float_to_snorm4x8": return Value("pack4x8snorm(\(values[0].code))", .uint)
        case "pack_float_to_unorm2x16": return Value("pack2x16unorm(\(values[0].code))", .uint)
        case "unpack_unorm4x8_to_float": return Value("unpack4x8unorm(\(try convert(values[0], .uint, line: line)))", .vector(.float, 4))
        case "unpack_unorm4x8_to_half": return Value("unpack4x8unorm(\(try convert(values[0], .uint, line: line)))", .vector(.half, 4))
        case "unpack_unorm4x8_srgb_to_float": break
        case "unpack_snorm4x8_to_float": return Value("unpack4x8snorm(\(try convert(values[0], .uint, line: line)))", .vector(.float, 4))
        case "unpack_unorm2x16_to_float": return Value("unpack2x16unorm(\(try convert(values[0], .uint, line: line)))", .vector(.float, 2))
        default: break
        }
        return nil
    }

    /// `as_type`: the same bits as another type of the same size.
    private func reinterpret(_ value: Value, _ type: MType, line: Int) throws -> Value {
        guard let (a, m) = value.type.components, let (b, n) = type.components, a.size * m == b.size * n else { throw MSLError("as_type between sizes", line: line) }
        let code = value.literal.map { Self.number($0, a) } ?? value.code
        if a.size == 4, b.size == 4 { return Value("bitcast<\(try valueType(type))>(\(code))", type) }
        if a.size == b.size, a.size == 2, m == n {
            // Between a half and its bits.
            if b == .half, n == 1 { return Value("unpack2x16float(\(try convert(value, .uint, line: line))).x", type) }
            if a == .half, n == 1 { return Value("(pack2x16float(vec2f(\(code), 0.0)) & 0xffffu)", type) }
        }
        // Through the words that would hold them.
        func words(_ type: MType) throws -> (load: String?, store: String?, isPair: Bool) {
            if case .through(let held, let load, let store) = try form(type, line: line) { return (try use(load, line: line), try use(store, line: line), held == "vec2u") }
            return (nil, nil, (type.components?.count ?? 1) == 2)
        }
        let from = try words(value.type), to = try words(type)
        let bits = from.store.map { "\($0)(\(code))" } ?? "bitcast<\(from.isPair ? "vec2u" : "u32")>(\(code))"
        return Value(try to.load.map { "\($0)(\(bits))" } ?? "bitcast<\(try valueType(type))>(\(bits))", type)
    }

    private static let atomics = ["fetch_add": "atomicAdd", "fetch_sub": "atomicSub", "fetch_max": "atomicMax", "fetch_min": "atomicMin", "fetch_and": "atomicAnd", "fetch_or": "atomicOr", "fetch_xor": "atomicXor", "exchange": "atomicExchange", "store": "atomicStore", "load": "atomicLoad"]

    private func atomic(_ name: String, _ arguments: [Expr], line: Int) throws -> Value? {
        let operation = String(name.dropFirst(7)).replacingSuffix("_explicit", with: "")
        guard let target = arguments.first else { return nil }
        let given = try emit(target)
        guard let pointer = given.pointer ?? decayed(given), case .atomic(let s) = pointer.element,
              case .memory(let reference, _, _, _) = try place(pointer, at: "0", line: line) else { throw MSLError("\(name) on something that isn't atomic", line: line) }
        if let root = pointer.root { written.insert(root) }   // WGSL's atomics live in memory that can be written
        let place = "&\(reference.code)"
        if operation == "compare_exchange_weak", arguments.count >= 3 {
            // Whether it exchanged, with what was there left in `expected`.
            var expected = arguments[1]
            if case .prefix("&", let inner) = expected.kind { expected = inner }
            let old = try emit(expected)
            guard let oldPlace = old.place else { throw MSLError("\(name) with nothing to compare", line: line) }
            let held = temporary()
            output.append("let \(held) = atomicCompareExchangeWeak(\(place), \(try convert(old, .scalar(s), line: line)), \(try convert(try emit(arguments[2]), .scalar(s), line: line)));")
            output.append(try storeText(oldPlace, "\(held).old_value", line: line))
            return Value("\(held).exchanged", .bool)
        }
        guard let function = Self.atomics[operation] else { return nil }
        if function == "atomicLoad" { return Value("atomicLoad(\(place))", .scalar(s)) }
        guard arguments.count >= 2 else { return nil }
        let value = try convert(try emit(arguments[1]), .scalar(s), line: line)
        return Value("\(function)(\(place), \(value))", function == "atomicStore" ? .void : .scalar(s))
    }

    // MARK: Textures

    func method(_ base: Expr, _ name: String, _ arguments: [Expr], line: Int) throws -> Value {
        let before = output
        let source = try emit(base)
        if case .structure(let structure) = source.type, file.functions.contains(where: { $0.name == "\(structure)::\(name)" }) {
            output = before   // the call emits it again
            return try call("\(structure)::\(name)", [], [base] + arguments, line: line)
        }
        guard let texture = source.texture else { throw MSLError("\(name)() on a \(describe(source.type))", line: line) }
        let type = texture.type
        let t = texture.name
        let result: MType = type.isDepth ? .scalar(type.sample) : .vector(type.sample, 4)
        let axes = ["1d": 1, "2d": 2, "2d_array": 2, "2d_ms": 2, "3d": 3, "cube": 3, "cube_array": 3][type.dimension]!
        let isArray = type.dimension.hasSuffix("array")
        switch name {
        case "get_width", "get_height", "get_depth":
            let level = try arguments.first.map { ", \(try convert(try emit($0), .int, line: line))" } ?? ""
            let size = "textureDimensions(\(t)\(type.isStorage || type.dimension == "2d_ms" ? "" : level))"
            return Value(type.dimension == "1d" ? size : "\(size).\(["get_width": "x", "get_height": "y", "get_depth": "z"][name]!)", .uint)
        case "get_num_mip_levels": return Value("textureNumLevels(\(t))", .uint)
        case "get_array_size": return Value("textureNumLayers(\(t))", .uint)
        case "get_num_samples": return Value("textureNumSamples(\(t))", .uint)
        case "fence": return Value("textureBarrier()", .void)
        case "read":
            var values = try arguments.map { try emit($0) }
            guard !values.isEmpty else { break }
            guard type.access != "write" else { throw MSLError("it reads a texture it may only write", line: line) }
            var parts = [try convert(values.removeFirst(), .of(.int, axes), line: line)]
            if isArray, !values.isEmpty { parts.append(try convert(values.removeFirst(), .int, line: line)) }
            if !type.isStorage { parts.append(try values.first.map { try convert($0, .int, line: line) } ?? "0") }
            return Value("textureLoad(\(t), \(parts.joined(separator: ", ")))", result)
        case "write":
            guard type.isStorage, arguments.count >= 2 else { break }
            let values = try arguments.map { try emit($0) }
            guard let (_, n) = values[0].type.components else { break }
            var color = try convert(values[0], .of(type.sample, n), line: line)
            if n == 1 { color = "vec4\(type.sample.suffix)(\(color))" } else if n < 4 { color = "vec4\(type.sample.suffix)(\(color)\(String(repeating: ", 0", count: 4 - n)))" }
            var parts = [t, try convert(values[1], .of(.int, axes), line: line)]
            if isArray, values.count > 2 { parts.append(try convert(values[2], .int, line: line)) }
            parts.append(color)
            return Value("textureStore(\(parts.joined(separator: ", ")))", .void)
        case "sample", "sample_compare", "gather":
            guard let use = try arguments.first.map({ try emit($0) })?.sampler, arguments.count >= 2 else { throw MSLError("it samples with a sampler it can't follow", line: line) }
            guard type.sample.isFloat else { throw MSLError("it samples a texture of whole numbers, which WebGPU only reads", line: line) }
            var rest = Array(arguments.dropFirst(2))
            var place = try convert(try emit(arguments[1]), .of(.float, axes), line: line)
            let sampler = use.description
            if sampler?.pixelCoordinates == true {
                place = axes == 1 ? "(\(place) / f32(textureDimensions(\(t))))" : "(\(place) / vec\(axes)f(textureDimensions(\(t))))"
            }
            var zero: String?
            if let sampler, axes > 1, [sampler.s, sampler.t].contains(.clampToZero) || [sampler.s, sampler.t].contains(.clampToBorder) {
                let held = temporary()
                output.append("let \(held) = \(place);")
                place = held
                zero = held
            }
            var parts = [t, use.name, place]
            if isArray { guard !rest.isEmpty else { break }; parts.append(try convert(try emit(rest.removeFirst()), .int, line: line)) }
            var function = "textureSample"
            if name == "sample_compare" {
                guard type.isDepth, !rest.isEmpty else { break }
                samplersCompared.insert(use.name)
                parts.append(try convert(try emit(rest.removeFirst()), .float, line: line))
                function = "textureSampleCompare"
            } else if name == "gather" {
                var component = "0"
                for option in rest { if case .ident(let text) = option.kind, text.hasPrefix("component::") { component = ["x": "0", "y": "1", "z": "2", "w": "3"][String(text.suffix(1))] ?? "0" } }
                if !type.isDepth { parts.insert(component, at: 0) }
                return Value("textureGather(\(parts.joined(separator: ", ")))", .vector(type.sample, 4))
            }
            var offset: String?
            for option in rest {
                switch option.kind {
                case .call("level", _, let level) where level.count == 1:
                    if name == "sample_compare" { function = "textureSampleCompareLevel" } else {
                        function = "textureSampleLevel"
                        parts.append(try convert(try emit(level[0]), type.isDepth ? .int : .float, line: line))
                    }
                case .call("bias", _, let bias) where bias.count == 1 && !type.isDepth:
                    function = "textureSampleBias"
                    parts.append(try convert(try emit(bias[0]), .float, line: line))
                case .call("gradient2d", _, let gradient) where gradient.count == 2 && !type.isDepth, .call("gradientcube", _, let gradient) where gradient.count == 2, .call("gradient3d", _, let gradient) where gradient.count == 2:
                    function = "textureSampleGrad"
                    for one in gradient { parts.append(try convert(try emit(one), .of(.float, axes), line: line)) }
                case .construct(.vector(.int, _), let numbers):
                    let values = try numbers.map { try file.constant($0) }
                    offset = "vec\(axes)i(\((values.count == 1 ? Array(repeating: values[0], count: axes) : values).map { "\($0)" }.joined(separator: ", ")))"
                case .call(let other, _, _): throw MSLError("it samples with \(other), which WebGPU has no form of", line: line)
                default: throw MSLError("it samples with an option it can't read", line: line)
                }
            }
            // Only a fragment function knows how fast coordinates change.
            if stage != .fragment {
                if function == "textureSample" { function = "textureSampleLevel"; parts.append(type.isDepth ? "0" : "0.0") }
                if function == "textureSampleCompare" { function = "textureSampleCompareLevel" }
                if function == "textureSampleBias" { throw MSLError("it samples with a bias outside a fragment function", line: line) }
            }
            if let offset { parts.append(offset) }
            let code = "\(function)(\(parts.joined(separator: ", ")))"
            if let zero, !type.isDepth { return Value("\(try self.use("inside\(axes)", line: line))(\(code), \(zero))", result) }
            return Value(code, name == "sample_compare" ? .scalar(type.sample) : result)
        default: break
        }
        throw MSLError("\(describe(source.type)).\(name)() has no WebGPU form", line: line)
    }
}

extension String {
    func replacingSuffix(_ suffix: String, with other: String) -> String { hasSuffix(suffix) ? String(dropLast(suffix.count)) + other : self }
}
