// Expressions: C++'s operators and conversions, and the calls of a file's own functions.

extension Emitter {
    func emit(_ expr: Expr) throws -> Value {
        let line = expr.line
        switch expr.kind {
        case .int(let value, let unsigned):
            let type = unsigned ? MType.uint : .int
            var out = Value(Self.number(value, unsigned ? .uint : .int), type)
            out.literal = value
            return out
        case .float(let text, let half): return Value(text + "f", .scalar(half ? .half : .float))
        case .bool(let value): return Value(value ? "true" : "false", .bool)
        case .ident(let name): return try named(name, line: line)
        case .member(let base, let name, let arrow): return try member(base, name, arrow: arrow, line: line)
        case .index(let base, let index): return try element(base, index, line: line)
        case .construct(let type, let arguments): return try construct(type, arguments, line: line)
        case .list: throw MSLError("a braced list where its type isn't known", line: line)
        case .sizeOf(let type):
            let bytes = try size(type, line: line).size
            var out = Value("\(bytes)u", .uint)
            out.literal = bytes
            return out
        case .comma(let a, let b):
            try effect(a)
            return try emit(b)
        case .assign(let op, let target, let source):
            try assign(op, target, source, line: line)
            return try emit(target)
        case .prefix(let op, let value): return try prefix(op, value, line: line)
        case .postfix(_, let target):
            let before = try emit(target)
            guard before.place != nil else {
                guard var pointer = before.pointer, let index = pointer.index else { throw MSLError("it steps something that isn't a variable", line: line) }
                let held = temporary()
                output.append("let \(held) = \(index);")
                try effect(expr)
                var out = before
                pointer.index = held
                out.pointer = pointer
                return out
            }
            let held = temporary()
            output.append("let \(held) = \(before.code);")
            try effect(expr)
            return Value(held, before.type)
        case .binary(let op, let left, let right):
            if op == "&&" || op == "||" { return try logic(op, left, right, line: line) }
            return try operate(op, try emit(left), try emit(right), line: line)
        case .ternary(let condition, let a, let b): return try choose(condition, a, b, line: line)
        case .call(let name, let types, let arguments): return try call(name, types, arguments, line: line)
        case .method(let base, let name, let arguments): return try method(base, name, arguments, line: line)
        }
    }

    private func named(_ name: String, line: Int) throws -> Value {
        if let value = find(name) {
            // An array names its first element where a pointer is wanted.
            return value
        }
        if let value = file.enumerators[name] {
            var out = Value(Self.number(value, .int), .int)
            out.literal = value
            return out
        }
        if let decl = file.constants[name] {
            if case .scalar(let s) = decl.type, !s.isFloat, let value = try? file.constant(Expr(.ident(name), line)) {
                var out = Value(Self.number(value, s), decl.type)
                out.literal = value
                return out
            }
            return try global(decl)
        }
        if let sampler = file.samplers[name] {
            var out = Value("", .sampler)
            out.sampler = constantSampler(sampler)
            return out
        }
        if let text = Self.constants[name] { return Value(text, .float) }
        if name == "INFINITY" || name == "HUGE_VALF" { return Value("\(try use("infinity", line: line))()", .float) }
        if name == "NAN" { return Value("\(try use("nan", line: line))()", .float) }
        let integers = ["INT_MAX": Int(Int32.max), "INT_MIN": Int(Int32.min), "UINT_MAX": Int(UInt32.max), "USHRT_MAX": 65535, "SHRT_MAX": 32767, "UCHAR_MAX": 255]
        if let value = integers[name] {
            let type = value > Int(Int32.max) ? MType.uint : .int
            var out = Value(Self.number(value, type == .uint ? .uint : .int), type)
            out.literal = value
            return out
        }
        // In a method, a field of its struct.
        if name != "this", let own = find("this"), case .pointer(.structure(let structure), _, _, _) = own.type, file.structs[structure]?.contains(where: { $0.name == name }) == true {
            return try member(Expr(.ident("this"), line), name, arrow: false, line: line)
        }
        if name != "this", let own = find("this"), case .structure(let structure) = own.type, file.structs[structure]?.contains(where: { $0.name == name }) == true {
            return try member(Expr(.ident("this"), line), name, arrow: false, line: line)
        }
        throw MSLError("\(name) isn't defined", line: line)
    }

    static let constants: [String: String] = [
        "M_PI_F": "3.14159274f", "M_PI_H": "3.14159274f", "M_PI": "3.14159274f", "M_PI_2_F": "1.57079637f", "M_PI_4_F": "0.785398185f", "M_1_PI_F": "0.318309873f", "M_2_PI_F": "0.636619747f",
        "M_2_SQRTPI_F": "1.12837923f", "M_SQRT2_F": "1.41421354f", "M_SQRT1_2_F": "0.707106769f", "M_E_F": "2.71828175f", "M_LN2_F": "0.693147182f", "M_LN10_F": "2.30258512f", "M_LOG2E_F": "1.44269502f",
        "M_LOG10E_F": "0.434294492f", "M_PI_2_H": "1.57079637f", "M_PI_4_H": "0.785398185f", "FLT_MAX": "3.40282347e+38f", "MAXFLOAT": "3.40282347e+38f", "FLT_MIN": "1.17549435e-38f", "FLT_EPSILON": "1.1920929e-07f", "HALF_MAX": "65504.0f",
    ]

    // MARK: Parts

    private static let swizzles: [Character: Int] = ["x": 0, "y": 1, "z": 2, "w": 3, "r": 0, "g": 1, "b": 2, "a": 3]

    private func member(_ base: Expr, _ name: String, arrow: Bool, line: Int) throws -> Value {
        var source = try emit(base)
        var arrow = arrow
        if arrow, case .ident("this") = base.kind { arrow = false }   // kept as a reference
        if arrow {
            guard let pointer = source.pointer ?? decayed(source) else { throw MSLError("-> on something that isn't a pointer", line: line) }
            source = try value(at: try place(pointer, at: "0", line: line), root: pointer.root, space: pointer.space, line: line)
        }
        switch source.type {
        case .matrix where name == "columns": return source
        case .structure(let structure):
            guard let field = file.structs[structure]?.first(where: { $0.name == name }) else { throw MSLError("\(structure) has no \(name)", line: line) }
            if case .memory(let reference, _, _, _)? = source.place {
                var place = Place.memory(reference.appending(".m_\(name)"), .same, field.type, shift: "0u")
                if source.space.isLaidOut, let at = try layout(structure, line: line).fields[name] {
                    place = .memory(reference.appending(".\(at.member)"), at.form, field.type, shift: "\(at.offset % 4 * 8)u")
                }
                return try value(at: place, root: source.root, space: source.space, line: line)
            }
            return Value("\(source.code).m_\(name)", field.type)
        default: break
        }
        guard let (scalar, count) = source.type.components, count > 1 else { throw MSLError("\(describe(source.type)) has no \(name)", line: line) }
        let components = try name.map { letter -> Int in
            guard let k = Self.swizzles[letter], k < count else { throw MSLError("\(describe(source.type)) has no \(name)", line: line) }
            return k
        }
        guard components.count <= 4 else { throw MSLError("\(describe(source.type)) has no \(name)", line: line) }
        var out = Value("\(source.code).\(Self.letters(components))", .of(scalar, components.count))
        if let place = source.place {
            if case .swizzle(let inner, let outer, _) = place {
                out.place = .swizzle(inner, components.map { outer[$0] }, scalar)
            } else {
                out.place = .swizzle(place, components, scalar)
            }
            out.root = source.root
            out.space = source.space
        }
        return out
    }

    /// An array in memory as a pointer to its first element.
    func decayed(_ value: Value) -> Pointer? {
        guard case .array(let element, _) = value.type, case .memory(let reference, _, _, _)? = value.place else { return nil }
        return Pointer(base: reference, index: "0", element: element, space: value.space, root: value.root)
    }

    private func element(_ base: Expr, _ index: Expr, line: Int) throws -> Value {
        let source = try emit(base)
        let at = try self.index(try emit(index), line: line)
        if let pointer = source.pointer ?? decayed(source) {
            return try value(at: try place(pointer, at: at, line: line), root: pointer.root, space: pointer.space, line: line)
        }
        let type: MType
        switch source.type {
        case .array(let element, _): type = element
        case .vector(let s, _), .packed(let s, _): type = .scalar(s)
        case .matrix(let s, _, let rows): type = .vector(s, rows)
        default: throw MSLError("it indexes a \(describe(source.type))", line: line)
        }
        if case .memory(let reference, .same, _, _)? = source.place {
            return try value(at: .memory(reference.indexed(at), .same, type, shift: "0u"), root: source.root, space: source.space, line: line)
        }
        if case .packed(let s, _) = source.type, s.size == 4, case .memory(let reference, _, _, _)? = source.place {
            // A packed vector in a buffer is an array of its numbers there.
            return try value(at: .memory(reference.indexed(at), .same, type, shift: "0u"), root: source.root, space: source.space, line: line)
        }
        // A value WGSL won't index by a running index until it's in a variable.
        if Int(at) != nil { return Value("\(source.code)[\(at)]", type) }
        let held = temporary()
        output.append("var \(held) = \(source.code);")
        return Value("\(held)[\(at)]", type)
    }

    // MARK: Constructors

    func construct(_ type: MType, _ arguments: [Expr], line: Int) throws -> Value {
        if arguments.count == 1, case .list = arguments[0].kind { return Value(try initial(arguments[0], type), type) }
        if arguments.isEmpty { return Value("\(try valueType(type, line: line))()", type) }
        let values = try arguments.map { try emit($0) }
        switch type {
        case .void: return Value("", .void)
        case .scalar(let s):
            guard values.count == 1 else { throw MSLError("a \(describe(type)) of \(values.count) values", line: line) }
            if let literal = values[0].literal {
                var out = Value(Self.number(literal, s), type)
                if !s.isFloat, s != .bool { out.literal = literal }
                return out
            }
            var code = try convert(values[0], type, line: line)
            // A cast to a small integer drops the bits that don't fit.
            if s.size < 4, !s.isFloat, s != .bool, let from = values[0].type.components?.scalar, from.size > s.size || from.isFloat {
                code = s.isUnsigned ? "(\(code) & \(s.size == 1 ? "0xffu" : "0xffffu"))" : "extractBits(\(code), 0u, \(s.size * 8)u)"
            }
            return Value(code, type)
        case .vector(let s, let n), .packed(let s, let n):
            let name = try valueType(type)
            if values.count == 1 { return Value(try convert(values[0], type, line: line), type) }
            var total = 0
            let parts = try values.map { value -> String in
                guard let (_, count) = value.type.components else { throw MSLError("a \(describe(type)) from a \(describe(value.type))", line: line) }
                total += count
                return try convert(value, .of(s, count), line: line)
            }
            guard total == n else { throw MSLError("a \(describe(type)) of \(total) numbers", line: line) }
            return Value("\(name)(\(parts.joined(separator: ", ")))", type)
        case .matrix(let s, let columns, let rows):
            let name = try valueType(type)
            if values.count == 1 {
                if case .matrix = values[0].type { return Value(try convert(values[0], type, line: line), type) }
                let diagonal = try convert(values[0], .scalar(s), line: line)
                let held = temporary()
                output.append("let \(held) = \(diagonal);")
                let parts = (0..<columns).map { c in "vec\(rows)f(" + (0..<rows).map { $0 == c ? held : "0.0" }.joined(separator: ", ") + ")" }
                return Value("\(name)(\(parts.joined(separator: ", ")))", type)
            }
            let each = values.count == columns ? rows : 1
            guard values.count == columns || values.count == columns * rows else { throw MSLError("a \(describe(type)) of \(values.count) values", line: line) }
            return Value("\(name)(\(try values.map { try convert($0, .of(s, each), line: line) }.joined(separator: ", ")))", type)
        case .structure, .array:
            if values.count == 1, values[0].type == type { return Value(values[0].code, type) }
            return Value(try initial(Expr(.list(arguments.map { (nil, $0) }), line), type), type)
        default: throw MSLError("it makes a \(describe(type))", line: line)
        }
    }

    // MARK: Operators

    /// What C++ computes two numbers as.
    static func promoted(_ a: Scalar, _ b: Scalar) -> Scalar {
        if a == .float || b == .float { return .float }
        if a == .half || b == .half { return .half }
        if a == .uint || b == .uint { return .uint }
        return .int
    }

    private func prefix(_ op: String, _ expr: Expr, line: Int) throws -> Value {
        if op == "++" || op == "--" {
            try effect(Expr(.prefix(op, expr), line))
            return try emit(expr)
        }
        let value = try emit(expr)
        switch op {
        case "*":
            guard let pointer = value.pointer ?? decayed(value) else { throw MSLError("* on something that isn't a pointer", line: line) }
            return try self.value(at: try place(pointer, at: "0", line: line), root: pointer.root, space: pointer.space, line: line)
        case "&":
            var out = value
            guard case .memory(let reference, _, let type, _)? = value.place else { throw MSLError("& on something without a place", line: line) }
            var pointer = Pointer(base: reference, index: nil, element: type, space: value.space, root: value.root)
            // `&p[i]` can go on through the array.
            if reference.parts.last == "]" {
                pointer.base.parts.removeLast()
                pointer.index = pointer.base.indices.removeLast()
                pointer.base.parts[pointer.base.parts.count - 1].removeLast()
            }
            out.pointer = pointer
            out.place = nil
            out.type = .pointer(type, value.space, isReference: false, isConst: false)
            return out
        case "+": return value
        case "-":
            if let literal = value.literal {
                var out = Value(Self.number(-literal, value.type == .uint ? .uint : .int), value.type)
                out.literal = -literal
                return out
            }
            if case .matrix = value.type { return Value("(-1.0 * \(value.code))", value.type) }
            guard let (s, n) = value.type.components else { break }
            if s.wgsl == "u32" { return Value("(~\(value.code) + \(try convert(literal(1), .of(s, n), line: line)))", value.type) }
            return Value("(-\(try convert(value, .of(s == .bool ? .int : s, n), line: line)))", .of(s == .bool ? .int : s, n))
        case "!":
            guard let (_, n) = value.type.components else { break }
            return Value("(!\(try convert(value, .of(.bool, n), line: line)))", .of(.bool, n))
        case "~":
            guard let (s, n) = value.type.components, !s.isFloat else { break }
            return Value("(~\(value.literal != nil ? Self.number(value.literal!, s) : value.code))", .of(s, n))
        default: break
        }
        throw MSLError("\(op) on a \(describe(value.type))", line: line)
    }

    func literal(_ value: Int) -> Value {
        var out = Value(Self.number(value, .int), .int)
        out.literal = value
        return out
    }

    func operate(_ op: String, _ left: Value, _ right: Value, line: Int) throws -> Value {
        // Pointer arithmetic.
        if left.place == nil || left.type.components == nil, var pointer = left.pointer ?? decayed(left), op == "+" || op == "-" {
            guard let at = pointer.index else { throw MSLError("it moves a pointer that points at one value", line: line) }
            let by = try index(right, line: line)
            pointer.index = at == "0" && op == "+" ? by : "(\(at) \(op) \(by))"
            var out = Value("", .pointer(pointer.element, pointer.space, isReference: false, isConst: false))
            out.pointer = pointer
            return out
        }
        if case .matrix(let s, let columns, let rows) = left.type { return try multiply(op, left, right, s, columns, rows, line: line) }
        if case .matrix(let s, let columns, let rows) = right.type {
            guard op == "*", let (_, n) = left.type.components else { throw MSLError("\(describe(left.type)) \(op) \(describe(right.type))", line: line) }
            if n == 1 { return Value("(\(try convert(left, .scalar(s), line: line)) * \(right.code))", right.type) }
            guard n == rows else { throw MSLError("\(describe(left.type)) \(op) \(describe(right.type))", line: line) }
            return Value("(\(left.code) * \(right.code))", .of(s, columns))
        }
        guard let (a, m) = left.type.components, let (b, n) = right.type.components, m == n || m == 1 || n == 1 else {
            throw MSLError("\(describe(left.type)) \(op) \(describe(right.type))", line: line)
        }
        let count = max(m, n)
        // Vectors of the same small type stay that type; numbers alone become int, as C++ has it.
        var scalar = a == b && count > 1 && a != .bool ? a : Self.promoted(a, b)
        // A literal takes the vector's type, and an int with a vector of floats becomes one.
        if count > 1, m != n { scalar = m > 1 ? (b.isFloat && !a.isFloat ? Self.promoted(a, b) : a) : (a.isFloat && !b.isFloat ? Self.promoted(a, b) : b) }
        if let x = left.literal, let y = right.literal, let folded = Self.fold(op, x, y) {
            var out = Value(Self.number(folded, scalar), .scalar(scalar))
            out.literal = folded
            return out
        }
        switch op {
        case "+", "-", "*", "/", "%":
            if op == "%", scalar.isFloat { throw MSLError("% on floats", line: line) }
            // WGSL takes a vector with a number as they are.
            return Value("(\(try convert(left, .of(scalar, m), line: line)) \(op) \(try convert(right, .of(scalar, n), line: line)))", .of(scalar, count))
        case "==", "!=", "<", ">", "<=", ">=":
            if a == .bool, b == .bool { scalar = .bool }
            return Value("(\(try convert(left, .of(scalar, count), line: line)) \(op) \(try convert(right, .of(scalar, count), line: line)))", .of(.bool, count))
        case "&", "|", "^":
            if a == .bool, b == .bool {
                let sides = (try convert(left, .of(.bool, count), line: line), try convert(right, .of(.bool, count), line: line))
                return Value("(\(sides.0) \(op == "^" ? "!=" : op) \(sides.1))", .of(.bool, count))
            }
            guard !scalar.isFloat else { break }
            return Value("(\(try convert(left, .of(scalar, count), line: line)) \(op) \(try convert(right, .of(scalar, count), line: line)))", .of(scalar, count))
        case "<<", ">>":
            guard !a.isFloat, !b.isFloat else { break }
            let kept: Scalar = m > 1 ? a : (a == .uint ? .uint : .int)
            return Value("(\(try convert(left, .of(kept, count), line: line)) \(op) \(try convert(right, .of(.uint, count), line: line)))", .of(kept, count))
        default: break
        }
        throw MSLError("\(describe(left.type)) \(op) \(describe(right.type))", line: line)
    }

    static func fold(_ op: String, _ a: Int, _ b: Int) -> Int? {
        switch op {
        case "+": return a + b
        case "-": return a - b
        case "*": return a.multipliedReportingOverflow(by: b).overflow ? nil : a * b
        case "/": return b == 0 ? nil : a / b
        case "%": return b == 0 ? nil : a % b
        case "<<": return b >= 0 && b < 31 ? a << b : nil
        case ">>": return b >= 0 && b < 63 ? a >> b : nil
        case "&": return a & b
        case "|": return a | b
        case "^": return a ^ b
        default: return nil
        }
    }

    private func multiply(_ op: String, _ left: Value, _ right: Value, _ s: Scalar, _ columns: Int, _ rows: Int, line: Int) throws -> Value {
        if case .matrix(_, let c, let r) = right.type {
            if op == "*", columns == r { return Value("(\(left.code) * \(right.code))", .matrix(s, c, rows)) }
            if op == "+" || op == "-", c == columns, r == rows { return Value("(\(left.code) \(op) \(right.code))", left.type) }
        } else if let (_, n) = right.type.components {
            if n == 1, op == "*" { return Value("(\(left.code) * \(try convert(right, .scalar(s), line: line)))", left.type) }
            if n == 1, op == "/" { return Value("(\(left.code) * (1.0 / \(try convert(right, .scalar(s), line: line))))", left.type) }
            if op == "*", n == columns { return Value("(\(left.code) * \(try convert(right, .vector(s, n), line: line)))", .of(s, rows)) }
        }
        throw MSLError("\(describe(left.type)) \(op) \(describe(right.type))", line: line)
    }

    /// What `body` emits, kept apart from the statements so far.
    private func apart(_ body: () throws -> Value) throws -> (lines: [String], value: Value) {
        let saved = output
        output = []
        defer { output = saved }
        let value = try body()
        return (output, value)
    }

    private func logic(_ op: String, _ left: Expr, _ right: Expr, line: Int) throws -> Value {
        let a = try emit(left)
        let (lines, b) = try apart { try emit(right) }
        let first = try convert(a, .bool, line: line), second = try convert(b, .bool, line: line)
        guard !lines.isEmpty else { return Value("(\(first) \(op) \(second))", .bool) }
        // The right side takes statements, which run only when the left doesn't settle it.
        let held = temporary()
        output.append("var \(held) = \(first);")
        output.append("if (\(op == "&&" ? held : "!" + held)) {")
        output.append(contentsOf: lines)
        output.append("\(held) = \(second);")
        output.append("}")
        return Value(held, .bool)
    }

    private func choose(_ condition: Expr, _ a: Expr, _ b: Expr, line: Int) throws -> Value {
        let test = try self.test(condition)
        let (first, x) = try apart { try emit(a) }
        let (second, y) = try apart { try emit(b) }
        var type = x.type
        if x.type != y.type {
            guard let (s, m) = x.type.components, let (t, n) = y.type.components, m == n || m == 1 || n == 1 else { throw MSLError("?: between a \(describe(x.type)) and a \(describe(y.type))", line: line) }
            type = .of(s == t ? s : Self.promoted(s, t), max(m, n))
        }
        if x.pointer != nil, x.place == nil { throw MSLError("?: between pointers", line: line) }
        let yes = try convert(x, type, line: line), no = try convert(y, type, line: line)
        let plain = { (code: String) in code.utf8.count < 160 && !code.contains("fn_") }
        if first.isEmpty, second.isEmpty, type.components != nil, plain(yes), plain(no) {
            return Value("select(\(no), \(yes), \(test))", type)
        }
        let held = temporary()
        output.append("var \(held): \(try valueType(type));")
        output.append("if (\(test)) {")
        output.append(contentsOf: first + ["\(held) = \(yes);", "} else {"] + second + ["\(held) = \(no);", "}"])
        return Value(held, type)
    }

    // MARK: Calls of the file's own functions

    func call(_ name: String, _ types: [MType], _ arguments: [Expr], line: Int) throws -> Value {
        if let templates = file.functionTemplates[name] { try instantiate(name, templates, types, arguments) }
        // In a method, another of its struct's.
        if let own = find("this"), !name.contains("::"), file.functions.contains(where: { $0.name.hasSuffix("::" + name) }) {
            var type = own.type
            if case .pointer(let to, _, _, _) = type { type = to }
            if case .structure(let structure) = type, file.functions.contains(where: { $0.name == "\(structure)::\(name)" }) {
                return try call("\(structure)::\(name)", types, [Expr(.ident("this"), line)] + arguments, line: line)
            }
        }
        let candidates = file.functions.indices.filter { file.functions[$0].name == name && file.functions[$0].stage == nil }
        guard !candidates.isEmpty else {
            if let value = try builtin(name, types, arguments, line: line) { return value }
            if let skipped = file.skipped.first(where: { $0.name == name }) { throw MSLError("it calls \(name), which is left out: \(skipped.error.reason)", line: line) }
            throw MSLError("it calls \(name), which isn't defined", line: line)
        }
        let values = try arguments.map { expr -> Value in
            if case .list = expr.kind { return Value("", .auto) }
            return try emit(expr)
        }
        // The overload whose parameters are nearest the arguments.
        func distance(_ function: Function) -> Int? {
            guard values.count <= function.parameters.count, function.parameters.dropFirst(values.count).allSatisfy({ $0.value != nil }) else { return nil }
            var total = 0
            for (value, parameter) in zip(values, function.parameters) {
                var type = parameter.type
                if case .pointer(let to, _, true, _) = type { type = to }
                if value.type == type { continue }
                if case .pointer = type { total += 1; continue }
                guard let (s, m) = value.type.components, let (t, n) = type.components, m == n || m == 1 else { return value.type == .auto ? total + 1 : nil }
                total += (m == n ? 1 : 20) + (s.isFloat == t.isFloat ? 0 : 4)
            }
            return total
        }
        let ranked = candidates.compactMap { index in distance(file.functions[index]).map { (index, $0) } }.min { $0.1 < $1.1 }
        guard let chosen = ranked?.0 else { throw MSLError("it calls \(name) with arguments none of its forms take", line: line) }
        return try call(chosen, values, arguments, line: line)
    }

    /// Makes the function a template gives for a call: with the types written, or those among the
    /// arguments' own that its parameters then match.
    private func instantiate(_ name: String, _ templates: [(parameters: [String], start: Int)], _ types: [MType], _ arguments: [Expr]) throws {
        func fits(_ function: Function, _ given: [MType]) -> Bool {
            guard given.count <= function.parameters.count, function.parameters.dropFirst(given.count).allSatisfy({ $0.value != nil }) else { return false }
            return zip(given, function.parameters).allSatisfy { type, parameter in
                var wanted = parameter.type
                if case .pointer(let to, _, true, _) = wanted { wanted = to }
                if case .pointer(let to, _, false, _) = wanted, case .pointer(let from, _, _, _) = type { return to == from }
                return wanted == type
            }
        }
        for template in templates where !types.isEmpty && types.count == template.parameters.count { if file.instantiate(template, types) != nil { return } }
        // Only to see their types: what emitting them writes is dropped.
        let saved = (output, temporaries)
        defer { (output, temporaries) = saved }
        let given = try arguments.map { try emit($0).type }
        if file.functions.contains(where: { $0.name == name && $0.stage == nil && fits($0, given) }) { return }
        var choices: [MType] = []
        for type in given {
            var type = type
            if case .pointer(let to, _, _, _) = type { type = to }
            if !choices.contains(type) { choices.append(type) }
            if let (scalar, count) = type.components, count > 1, !choices.contains(.scalar(scalar)) { choices.append(.scalar(scalar)) }
            if case .texture(let texture) = type, !choices.contains(.scalar(texture.sample)) { choices.append(.scalar(texture.sample)) }
        }
        for template in templates {
            var lists: [[MType]] = [[]]
            for _ in template.parameters { lists = lists.flatMap { list in choices.map { list + [$0] } }; if lists.count > 256 { return } }
            for list in lists {
                guard let made = file.instantiate(template, list) else { continue }
                if fits(file.functions[made], given) { return }
                file.functions.removeLast()
            }
        }
    }

    private func call(_ index: Int, _ given: [Value], _ expressions: [Expr], line: Int) throws -> Value {
        let function = file.functions[index]
        var values = given
        for parameter in function.parameters.dropFirst(values.count) { values.append(try emit(parameter.value!)) }
        var key = "\(index)"
        var bound: [Value?] = []
        var passed: [String] = []
        var after: [String] = []
        for (n, parameter) in function.parameters.enumerated() {
            let value = values[n]
            if case .texture = parameter.type {
                guard let texture = value.texture else { throw MSLError("it passes \(function.name) a texture it can't follow", line: line) }
                key += "|\(texture.name)"
                bound.append(value)
                continue
            }
            if case .sampler = parameter.type {
                guard let sampler = value.sampler else { throw MSLError("it passes \(function.name) a sampler it can't follow", line: line) }
                key += "|\(sampler.name)"
                bound.append(value)
                continue
            }
            guard case .pointer(let element, _, let isReference, let isConst) = parameter.type else {
                passed.append(n < expressions.count ? try initialOrConvert(expressions[n], value, parameter.type) : try convert(value, parameter.type, line: line))
                bound.append(nil)
                continue
            }
            // Memory other than the function's own: named in the function made for it.
            var pointer = value.pointer ?? decayed(value)
            if isReference, case .memory(let reference, _, let type, _)? = value.place, value.pointer == nil {
                pointer = Pointer(base: reference, index: nil, element: type, space: value.space, root: value.root)
            }
            if let pointer, pointer.space != .thread {
                let place = pointer.index.map { pointer.base.indexed($0) } ?? pointer.base
                key += "|\(pointer.space.rawValue)\(pointer.index == nil ? "" : "*")\(place.parts.joined(separator: "$"))"
                var inner = pointer
                for k in pointer.base.indices.indices { inner.base.indices[k] = "p\(n)_\(k)" }
                passed.append(contentsOf: pointer.base.indices)
                if let at = pointer.index { passed.append(at); inner.index = "p\(n)_i" }
                var value = Value("", parameter.type)
                value.pointer = inner
                bound.append(value)
                continue
            }
            // The caller's own variable, by WGSL's pointer to it: whole variables only, so
            // anything else goes through a copy.
            var type = element
            var code: String?
            if let pointer, pointer.element == element {
                if let at = pointer.index {
                    // A pointer into an array: the array goes, with where.
                    guard at == "0", case .memory(let reference, _, let whole, _)? = value.place, case .array = whole else { throw MSLError("it passes \(function.name) a pointer into the middle of an array", line: line) }
                    type = whole
                    code = reference.code
                } else {
                    code = pointer.base.code
                }
            }
            key += "|\(try valueType(type))"
            if let code, !code.contains("."), !code.contains("[") {
                passed.append(code.hasPrefix("(*") ? String(code.dropFirst(2).dropLast()) : "&\(code)")
            } else {
                let held = temporary()
                output.append("var \(held): \(try valueType(type)) = \(try code ?? convert(value, type, line: line));")
                passed.append("&\(held)")
                if !isConst {
                    guard let place = value.place ?? pointer.map({ .memory($0.base, .same, $0.element, shift: "0u") }) else { throw MSLError("it passes \(function.name) something it can't write back to", line: line) }
                    let saved = output
                    output = []
                    let text = try storeText(place, held, line: line)
                    after += output + [text]
                    output = saved
                }
            }
            var inner = Value("(*p\(n))", type)
            inner.place = .memory(Reference("(*p\(n))"), .same, type, shift: "0u")
            if !isReference, case .array = type {} else if !isReference {
                inner.type = parameter.type
                inner.place = nil
                inner.pointer = Pointer(base: Reference("(*p\(n))"), index: nil, element: type, space: .thread)
            }
            bound.append(inner)
        }
        let made = try make(index, key, bound)
        let code = "\(made)(\(passed.joined(separator: ", ")))"
        guard !after.isEmpty else { return Value(code, function.returns) }
        if function.returns == .void {
            output.append("\(code);")
            output += after
            return Value("", .void)
        }
        let held = temporary()
        output.append("let \(held) = \(code);")
        output += after
        return Value(held, function.returns)
    }

    private func initialOrConvert(_ expr: Expr, _ value: Value, _ type: MType) throws -> String {
        if case .list = expr.kind { return try initial(expr, type) }
        return try convert(value, type, line: expr.line)
    }

    /// The WGSL function for one of the file's, made for the memory, textures and samplers in
    /// `bound` (nil where the parameter is a plain value).
    func make(_ index: Int, _ key: String, _ bound: [Value?]) throws -> String {
        if let made = madeFunctions[key] { return made.name }
        let function = file.functions[index]
        let name = "fn_\(function.name.replacing("::", with: "_"))_\(madeFunctions.count)"
        madeFunctions[key] = (name, function.returns)
        let saved = (output, scopes, returns, temporaries)
        defer { (output, scopes, returns, temporaries) = saved }
        output = []
        scopes = [[:]]
        returns = function.returns
        var parameters: [String] = []
        for (n, parameter) in function.parameters.enumerated() {
            guard var value = bound[n] else {
                parameters.append("p\(n): \(try valueType(parameter.type, line: function.line))")
                let local = unique(parameter.name)
                output.append("var \(local) = p\(n);")
                bind(parameter.name, variable(local, parameter.type))
                continue
            }
            if var pointer = value.pointer, pointer.space != .thread {
                for k in pointer.base.indices.indices { parameters.append("p\(n)_\(k): i32") }
                if pointer.index != nil {
                    parameters.append("p\(n)_i: i32")
                    let local = unique(parameter.name)
                    output.append("var \(local) = p\(n)_i;")
                    pointer.index = local
                }
                value.pointer = pointer
                if case .pointer(_, _, true, _) = parameter.type {
                    value = try self.value(at: try place(pointer, at: "0", line: function.line), root: pointer.root, space: pointer.space, line: function.line)
                }
            } else if value.texture == nil, value.sampler == nil {
                let type: MType
                if case .memory(_, _, let held, _)? = value.place { type = held } else { type = value.pointer?.element ?? parameter.type }
                parameters.append("p\(n): ptr<function, \(try valueType(type))>")
            }
            bind(parameter.name, value)
        }
        try statements(function.body)
        var text = "fn \(name)(\(parameters.joined(separator: ", ")))"
        if function.returns != .void {
            let type = try valueType(function.returns, line: function.line)
            text += " -> \(type)"
            if output.last?.hasPrefix("return") != true { output.append("return \(type)();") }
        }
        functionTexts.append(text + " {\n" + Self.indented(output) + "\n}")
        return name
    }

    static func indented(_ lines: [String]) -> String {
        var depth = 1
        return lines.map { line in
            if line.hasPrefix("}") { depth -= 1 }
            defer { if line.hasSuffix("{") { depth += 1 } }
            return String(repeating: "  ", count: max(depth, 0)) + line
        }.joined(separator: "\n")
    }
}
