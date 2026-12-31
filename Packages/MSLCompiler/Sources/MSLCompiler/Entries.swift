// Entry functions: what Metal's attributes ask for, supplied from WGSL's builtins, locations and
// bindings, around the function itself. A vertex and a fragment function are made as a pair, so
// what one hands the other has the same location in both.

/// What a stage reads, by its Metal index and its number in the stage's bind group.
public struct MSLBinding: Sendable, Equatable {
    public enum Kind: Sendable, Equatable {
        /// A buffer: whether it's a uniform, whether it's written, and the fewest bytes it holds.
        case buffer(isUniform: Bool, isWritten: Bool, size: Int)
        /// A texture: `2d`, `cube`…; `float`, `sint`, `uint` or `depth`; and for one that's
        /// written, `write` or `read_write`.
        case texture(dimension: String, sample: String, access: String?)
        case sampler(isComparison: Bool)
        /// A sampler the shader declares.
        case constantSampler(MSLSampler)
    }
    public var kind: Kind
    /// Its index in the encoder's table (`setFragmentTexture(_:index:)`).
    public var index: Int
    public var binding: Int
}

/// One stage as a WGSL module.
public struct MSLStageCode: Sendable {
    public var name: String
    public var stage: MSLStage
    /// The module; a written texture's format stands as `FORMAT_<index>`.
    public var wgsl: String
    public var entry: String
    public var bindings: [MSLBinding]
    /// A vertex function's `[[attribute(n)]]` inputs.
    public var attributes: [Int]
    /// Whether it reads the frame's own numbers (`System`), at binding `MSLCompiler.systemBinding`.
    public var usesSystem: Bool
    /// The vertex entry that draws each point as a square, for a function that sets `[[point_size]]`.
    public var pointEntry: String?
    /// How many colours a fragment function writes, and whether it writes depth.
    public var colors: [Int]
    public var writesDepth: Bool
    /// Whether threads outside `dispatchThreads`' grid stop at once (a kernel with a barrier can't).
    public var checksGrid: Bool
    /// A kernel's `[[threadgroup(n)]]` memory: each index with the bytes of one element. The
    /// pipeline is made with `group_memory_<n>` elements.
    public var threadgroupMemory: [(index: Int, stride: Int)] = []
}

/// A shader file, read once; its functions become WGSL when a pipeline asks.
public final class MSLCompiler: @unchecked Sendable {
    public static let textureBinding = 32, samplerBinding = 160, constantSamplerBinding = 180, systemBinding = 200

    let file: Parser
    /// The file's tokens as read, for reading it again with function constants.
    private let tokens: [Tok]
    /// The entry functions, in the file's order, with their stages.
    public var entries: [(name: String, stage: MSLStage)] { file.functions.compactMap { f in f.stage.map { (f.name, $0) } } }
    /// What the file has that couldn't be read, and why.
    public var skipped: [(name: String, reason: MSLError)] { file.skipped.map { ($0.name, $0.error) } }

    public init(source: String, headers: [String: String] = [:], defines: [String: String] = [:]) throws {
        var preprocessor = Preprocessor(headers: headers, defines: defines)
        tokens = try preprocessor.run(source)
        file = Parser(tokens: tokens)
        file.parseFile()
    }

    private init(tokens: [Tok], constants: [String: String]) {
        self.tokens = tokens
        file = Parser(tokens: tokens)
        file.specialization = constants
        file.parseFile()
    }

    /// The same file with its function constants given: values as Metal writes them (`true`,
    /// `3`, `float2(1, 2)`), by the constant's name or its index.
    public func specialized(_ constants: [String: String]) -> MSLCompiler { MSLCompiler(tokens: tokens, constants: constants) }

    private func function(_ name: String, _ stage: MSLStage) throws -> Int {
        guard let index = file.functions.firstIndex(where: { $0.name == name && $0.stage == stage }) else { throw MSLError("there's no \(stage.rawValue) function \(name)") }
        return index
    }

    public func kernel(_ name: String) throws -> MSLStageCode {
        try Self.entry(file, .kernel, try function(name, .kernel), [])
    }

    /// The function's module; made again when it turns out to write small values into a buffer.
    private static func entry(_ file: Parser, _ stage: MSLStage, _ index: Int, _ varyings: [Varying]) throws -> MSLStageCode {
        var atomicRoots: Set<Int> = []
        while true {
            do {
                return try Emitter(file: file, stage: stage, atomicRoots: atomicRoots).entry(index, varyings: varyings)
            } catch let need as NeedsAtomicWords where !atomicRoots.contains(need.root) { atomicRoots.insert(need.root) }
        }
    }

    /// A pipeline's two stages (`fragment` nil for one that only writes depth).
    public func pipeline(vertex: String, fragment: String?, from other: MSLCompiler? = nil) throws -> (vertex: MSLStageCode, fragment: MSLStageCode?) {
        let index = try function(vertex, .vertex)
        var varyings = try Emitter(file: file, stage: .vertex).varyings(index)
        let second = try fragment.map { name in (other ?? self, try (other ?? self).function(name, .fragment)) }
        // How a value is carried between them is the fragment function's to say.
        if let (library, index) = second {
            for wanted in try Emitter(file: library.file, stage: .fragment).varyings(index) {
                guard let at = varyings.firstIndex(where: { $0.name == wanted.name }) else { throw MSLError("\(fragment ?? "") reads \(wanted.name), which \(vertex) doesn't write") }
                if wanted.interpolation != nil { varyings[at].interpolation = wanted.interpolation }
            }
        }
        return (try Self.entry(file, .vertex, index, varyings), try second.map { library, index in try Self.entry(library.file, .fragment, index, varyings) })
    }
}

/// A value the vertex function hands the fragment function.
struct Varying {
    var name: String
    var type: MType
    /// WGSL's `@interpolate`, when it isn't the usual.
    var interpolation: String?
}

extension Emitter {
    static let interpolations = ["flat": "flat, either", "center_no_perspective": "linear, center", "centroid_perspective": "perspective, centroid", "centroid_no_perspective": "linear, centroid",
                                 "sample_perspective": "perspective, sample", "sample_no_perspective": "linear, sample"]
    static let carried: Set<String> = ["position", "point_size", "clip_distance", "front_facing", "point_coord", "sample_id", "sample_mask", "primitive_id", "render_target_array_index", "viewport_array_index", "color", "depth"]

    /// What passes between the stages: the vertex function's result, or what the fragment function
    /// takes, less what the pipeline itself supplies.
    func varyings(_ index: Int) throws -> [Varying] {
        let function = file.functions[index]
        var fields: [Field] = []
        if stage == .vertex {
            if case .structure(let name) = function.returns { fields = file.structs[name] ?? [] }
        } else {
            for parameter in function.parameters where parameter.attribute("stage_in") != nil {
                guard case .structure(let name) = parameter.type else { throw MSLError("\(function.name)'s stage_in isn't a struct", line: function.line) }
                fields += file.structs[name] ?? []
            }
        }
        return fields.compactMap { field in
            guard !field.attributes.contains(where: { Self.carried.contains($0.name) }) else { return nil }
            let whole = field.type.components.map { !$0.scalar.isFloat } ?? false
            let named = field.attributes.lazy.compactMap { Self.interpolations[$0.name] }.first
            return Varying(name: field.attribute("user")?.text ?? field.name, type: field.type, interpolation: whole ? "flat, either" : named)
        }
    }

    func location(_ name: String, _ varyings: [Varying], line: Int) throws -> String {
        guard let index = varyings.firstIndex(where: { $0.name == name }) else { throw MSLError("\(name) isn't passed between the stages", line: line) }
        return "@location(\(index))" + (varyings[index].interpolation.map { " @interpolate(\($0))" } ?? "")
    }

    /// The module for the entry function at `index`.
    func entry(_ index: Int, varyings: [Varying]) throws -> MSLStageCode {
        let function = file.functions[index]
        let line = function.line
        var bound: [Value?] = []
        var arguments: [String] = []
        /// The WGSL entry's parameters, each once.
        var inputs: [String] = []
        /// Statements ahead of the call.
        var before: [String] = []
        var attributes: [Int] = []
        var threadgroupMemory: [(index: Int, stride: Int)] = []
        var roots: [(index: Int, name: String, type: String, isUniform: Bool, size: Int, space: Space)] = []
        func input(_ builtin: String, _ type: String) -> String {
            let text = "@builtin(\(builtin)) \(builtin): \(type)"
            if !inputs.contains(text) { inputs.append(text) }
            return builtin
        }
        func system() -> String {
            usesSystem = true
            return "system"
        }
        /// A builtin's value as the parameter's own type (`uint2` of three numbers, `ushort`).
        func fitted(_ code: String, _ count: Int, _ type: MType) throws -> String {
            guard let (s, n) = type.components, n <= count else { throw MSLError("\(function.name) takes a builtin as a \(describe(type))", line: line) }
            let part = n == count ? code : "\(code).\(Self.letters(Array(0..<n)))"
            return try convert(Value(part, .of(.uint, n)), .of(s, n), line: line)
        }

        for parameter in function.parameters {
            guard !parameter.attributes.isEmpty || parameter.type == .sampler else { throw MSLError("its parameter \(parameter.name) has no attribute", line: line) }
            if let attribute = parameter.attribute("buffer") {
                let at = try file.constant(attribute.arguments[0])
                guard case .pointer(let element, let space, let isReference, let isConst) = parameter.type else { throw MSLError("its buffer \(parameter.name) isn't a pointer or a reference", line: line) }
                let bytes = try size(element, line: line)
                let name = "b\(at)"
                let isUniform = isReference && space == .constant && fitsUniform(element)
                var held = try memoryType(element, line: line)
                let isAtomic = atomicRoots.contains(at)
                if case .part = try form(element, line: line) { held = isAtomic ? "atomic<u32>" : "u32" }
                if isAtomic { written.insert(at) }
                roots.append((at, name, isReference ? held : "array<\(held)>", isUniform, max(4, isUniform ? Self.align(bytes.size, 16) : Self.align(bytes.size, bytes.alignment)), space))
                var value = Value("", parameter.type)
                value.pointer = Pointer(base: Reference(name, isShared: true, hasAtomicWords: isAtomic), index: isReference ? nil : "0", element: element, space: space == .device && isConst ? .constant : space, root: at)
                if !isReference { arguments.append("0") }
                bound.append(value)
                continue
            }
            if case .texture(let type) = parameter.type {
                guard let attribute = parameter.attribute("texture") else { throw MSLError("its texture \(parameter.name) has no index", line: line) }
                let at = try file.constant(attribute.arguments[0])
                var value = Value("", parameter.type)
                value.texture = TextureUse(name: "tex\(at)", index: at, type: type)
                bound.append(value)
                try declareTexture(at, type, line: line)
                continue
            }
            if case .sampler = parameter.type {
                guard let attribute = parameter.attribute("sampler") else { throw MSLError("its sampler \(parameter.name) has no index", line: line) }
                let at = try file.constant(attribute.arguments[0])
                var value = Value("", .sampler)
                value.sampler = SamplerUse(name: "s\(at)", index: at)
                bound.append(value)
                bindings.append(MSLBinding(kind: .sampler(isComparison: false), index: at, binding: MSLCompiler.samplerBinding + at))
                continue
            }
            if stage == .kernel, let attribute = parameter.attribute("threadgroup"), let first = attribute.arguments.first {
                let at = try file.constant(first)
                guard case .pointer(let element, _, let isReference, _) = parameter.type else { throw MSLError("its threadgroup memory \(parameter.name) isn't a pointer or a reference", line: line) }
                if case .part = try form(element, line: line) { throw MSLError("its threadgroup memory \(parameter.name) is of \(describe(element)), whose values share words", line: line) }
                let bytes = try size(element, line: line)
                let held = try memoryType(element, line: line)
                if !isReference {
                    declarations.append("override group_memory_\(at): u32 = 1u;")
                    threadgroupMemory.append((at, Self.align(bytes.size, bytes.alignment)))
                }
                declarations.append("var<workgroup> tg\(at): \(isReference ? held : "array<\(held), group_memory_\(at)>");")
                var value = Value("", parameter.type)
                value.pointer = Pointer(base: Reference("tg\(at)", isShared: true), index: isReference ? nil : "0", element: element, space: .threadgroup, root: nil)
                if !isReference { arguments.append("0") }
                bound.append(value)
                continue
            }
            bound.append(nil)
            if parameter.attribute("stage_in") != nil {
                guard case .structure(let name) = parameter.type else { throw MSLError("its stage_in isn't a struct", line: line) }
                if stage == .kernel { throw MSLError("a kernel with stage_in", line: line) }
                let type = try valueType(parameter.type, line: line)
                before.append("var stage_in: \(type);")
                for field in file.structs[name] ?? [] {
                    let member = "stage_in.m_\(field.name)"
                    if stage == .vertex {
                        guard let attribute = field.attribute("attribute") else { throw MSLError("\(name).\(field.name) has no [[attribute]]", line: line) }
                        let at = try file.constant(attribute.arguments[0])
                        attributes.append(at)
                        inputs.append("@location(\(at)) a\(at): \(try valueType(field.type, line: line))")
                        before.append("\(member) = a\(at);")
                    } else {
                        before.append("\(member) = \(try fragmentInput(field.attributes, field.name, field.type, varyings, inputs: &inputs, line: line));")
                    }
                }
                arguments.append("stage_in")
                continue
            }
            let name = parameter.attributes[0].name
            let type = parameter.type
            switch (stage, name) {
            case (.vertex, "vertex_id"): arguments.append(try fitted("vertex_number", 1, type))
            case (.vertex, "instance_id"): arguments.append(try fitted("instance_number", 1, type))
            case (.vertex, _): throw MSLError("its parameter \(parameter.name) is [[\(name)]], which WebGPU doesn't supply", line: line)
            case (.fragment, _): arguments.append(try fragmentInput(parameter.attributes, parameter.name, type, varyings, inputs: &inputs, line: line))
            case (.kernel, "thread_position_in_grid"): arguments.append(try fitted(input("global_invocation_id", "vec3u"), 3, type))
            case (.kernel, "thread_position_in_threadgroup"): arguments.append(try fitted(input("local_invocation_id", "vec3u"), 3, type))
            case (.kernel, "thread_index_in_threadgroup"): arguments.append(try fitted(input("local_invocation_index", "u32"), 1, type))
            case (.kernel, "threadgroup_position_in_grid"): arguments.append(try fitted(input("workgroup_id", "vec3u"), 3, type))
            case (.kernel, "threadgroups_per_grid"): arguments.append(try fitted(input("num_workgroups", "vec3u"), 3, type))
            case (.kernel, "threads_per_threadgroup"), (.kernel, "dispatch_threads_per_threadgroup"): arguments.append(try fitted("vec3u(group_x, group_y, group_z)", 3, type))
            case (.kernel, "threads_per_grid"): arguments.append(try fitted("\(system()).grid", 3, type))
            default: throw MSLError("its parameter \(parameter.name) is [[\(name)]], which WebGPU doesn't supply", line: line)
            }
        }
        let made = try make(index, "entry", bound)
        // Its arguments, in the parameters' order: a pointer's index stands where it was added.
        let call = "\(made)(\(arguments.joined(separator: ", ")))"
        for (n, sampler) in constantSamplers.enumerated() {
            let isComparison = samplersCompared.contains("cs\(n)")
            declarations.append("@group(\(group)) @binding(\(MSLCompiler.constantSamplerBinding + n)) var cs\(n): \(isComparison ? "sampler_comparison" : "sampler");")
            bindings.append(MSLBinding(kind: .constantSampler(sampler), index: n, binding: MSLCompiler.constantSamplerBinding + n))
        }
        for (n, binding) in bindings.enumerated() {
            guard case .sampler = binding.kind else { continue }
            let isComparison = samplersCompared.contains("s\(binding.index)")
            bindings[n].kind = .sampler(isComparison: isComparison)
            declarations.append("@group(\(group)) @binding(\(binding.binding)) var s\(binding.index): \(isComparison ? "sampler_comparison" : "sampler");")
        }
        for root in roots {
            let isWritten = written.contains(root.index)
            if isWritten, stage == .vertex { throw MSLError("its vertex function writes to a buffer, which WebGPU doesn't allow", line: line) }
            declarations.append("@group(\(group)) @binding(\(root.index)) var<\(root.isUniform ? "uniform" : isWritten ? "storage, read_write" : "storage, read")> \(root.name): \(root.type);")
            bindings.append(MSLBinding(kind: .buffer(isUniform: root.isUniform, isWritten: isWritten, size: root.size), index: root.index, binding: root.index))
        }

        var text: [String] = []
        var pointEntry: String?
        var colors: [Int] = []
        var writesDepth = false
        var checksGrid = false
        switch stage {
        case .kernel:
            checksGrid = !usesBarrier
            if checksGrid {
                let id = input("global_invocation_id", "vec3u")
                before.append("if (any(\(id) >= \(system()).grid)) { return; }")
            }
            text.append("override group_x: u32 = 1u;\noverride group_y: u32 = 1u;\noverride group_z: u32 = 1u;")
            text.append("@compute @workgroup_size(group_x, group_y, group_z)\nfn main_kernel(\(inputs.joined(separator: ", "))) {\n\(Self.indented(before + [call + ";"]))\n}")
        case .vertex:
            var members = ["@builtin(position) position: vec4f,"]
            var after = ["var out: Out;"]
            var pointSize: String?
            if case .structure(let name) = function.returns {
                after.append("let r = \(call);")
                for field in file.structs[name] ?? [] {
                    let value = "r.m_\(field.name)"
                    if field.attribute("position") != nil { after.append("out.position = \(value);") } else if field.attribute("point_size") != nil { pointSize = value } else if let odd = field.attributes.first(where: { Self.carried.contains($0.name) }) {
                        throw MSLError("its output \(field.name) is [[\(odd.name)]], which WebGPU has no form of", line: line)
                    } else {
                        let key = field.attribute("user")?.text ?? field.name
                        guard field.type.components != nil else { throw MSLError("its output \(field.name) is a \(describe(field.type))", line: line) }
                        members.append("\(try location(key, varyings, line: line)) o_\(field.name): \(try valueType(field.type)),")
                        after.append("out.o_\(field.name) = \(value);")
                    }
                }
            } else {
                guard case .vector(let s, 4) = function.returns, s.isFloat else { throw MSLError("its vertex function returns a \(describe(function.returns))", line: line) }
                after.append("out.position = \(call);")
            }
            let numbers = "@builtin(vertex_index) vertex_index: u32, @builtin(instance_index) instance_index: u32"
            let all = ([numbers] + inputs).joined(separator: ", ")
            text.append("struct Out {\n  \((members + ["@location(\(varyings.count)) @interpolate(linear) point: vec2f,"]).joined(separator: "\n  "))\n}")
            text.append("@vertex\nfn main_vertex(\(all)) -> Out {\n\(Self.indented(["let vertex_number = vertex_index;", "let instance_number = instance_index;"] + before + after + ["return out;"]))\n}")
            if let pointSize {
                // WebGPU's points are a pixel; these are squares, one instance to a vertex.
                usesSystem = true
                pointEntry = "main_points"
                let corner = ["let vertex_number = system.first + instance_index % system.count;", "let instance_number = instance_index / system.count;"]
                let square = ["let corner = vec2f(f32(vertex_index & 1u), f32((vertex_index >> 1u) & 1u));",
                              "out.position += vec4f((corner * 2.0 - 1.0) * vec2f(1.0, -1.0) * \(pointSize) / system.viewport * out.position.w, 0.0, 0.0);", "out.point = corner;"]
                text.append("@vertex\nfn main_points(\(all)) -> Out {\n\(Self.indented(corner + before + after + square + ["return out;"]))\n}")
            }
        case .fragment:
            var members: [String] = []
            var after: [String] = []
            if function.returns == .void {
                after.append(call + ";")
            } else if case .structure(let name) = function.returns {
                after += ["var out: Out;", "let r = \(call);"]
                for field in file.structs[name] ?? [] {
                    if let color = field.attribute("color") {
                        let at = try file.constant(color.arguments[0])
                        colors.append(at)
                        members.append("@location(\(at)) c\(at): \(try valueType(field.type)),")
                        after.append("out.c\(at) = r.m_\(field.name);")
                    } else if field.attribute("depth") != nil {
                        writesDepth = true
                        members.append("@builtin(frag_depth) depth: f32,")
                        after.append("out.depth = r.m_\(field.name);")
                    } else {
                        throw MSLError("its output \(field.name) has no [[color(n)]]", line: line)
                    }
                }
                after.append("return out;")
            } else {
                guard function.returns.components != nil else { throw MSLError("its fragment function returns a \(describe(function.returns))", line: line) }
                colors = [0]
                members.append("@location(0) c0: \(try valueType(function.returns)),")
                after.append("return Out(\(call));")
            }
            if !members.isEmpty { text.append("struct Out {\n  \(members.joined(separator: "\n  "))\n}") }
            text.append("@fragment\nfn main_fragment(\(inputs.joined(separator: ", ")))\(members.isEmpty ? "" : " -> Out") {\n\(Self.indented(before + after))\n}")
        }
        if usesSystem {
            declarations.insert("struct System { viewport: vec2f, count: u32, first: u32, grid: vec3u }\n@group(\(group)) @binding(\(MSLCompiler.systemBinding)) var<uniform> system: System;", at: 0)
        }
        // Metal samples wherever it likes; WGSL would refuse a sample whose branch depends on a varying.
        let wgsl = (["diagnostic(off, derivative_uniformity);"] + declarations + functionTexts + text).joined(separator: "\n\n") + "\n"
        return MSLStageCode(name: function.name, stage: stage, wgsl: wgsl, entry: "main_\(stage.rawValue)", bindings: bindings.sorted { $0.binding < $1.binding }, attributes: attributes, usesSystem: usesSystem,
                            pointEntry: pointEntry, colors: colors, writesDepth: writesDepth, checksGrid: checksGrid, threadgroupMemory: threadgroupMemory)
    }

    private var group: Int { stage == .fragment ? 1 : 0 }

    private func fragmentInput(_ attributes: [Attribute], _ name: String, _ type: MType, _ varyings: [Varying], inputs: inout [String], line: Int) throws -> String {
        func has(_ attribute: String) -> Bool { attributes.contains { $0.name == attribute } }
        func builtin(_ builtin: String, _ type: String) -> String {
            let text = "@builtin(\(builtin)) \(builtin): \(type)"
            if !inputs.contains(text) { inputs.append(text) }
            return builtin
        }
        if has("position") { return try convert(Value(builtin("position", "vec4f"), .vector(.float, 4)), type, line: line) }
        if has("front_facing") { return builtin("front_facing", "bool") }
        if has("sample_id") { return try convert(Value(builtin("sample_index", "u32"), .uint), type, line: line) }
        if has("point_coord") {
            let text = "@location(\(varyings.count)) @interpolate(linear) point: vec2f"
            if !inputs.contains(text) { inputs.append(text) }
            return "point"
        }
        // A fragment function only ever has [[point_size]] in a struct it shares with the vertex function.
        if has("point_size") { return "1.0" }
        if let odd = attributes.first(where: { Self.carried.contains($0.name) }) {
            throw MSLError("its input \(name) is [[\(odd.name)]], which WebGPU doesn't supply", line: line)
        }
        guard type.components != nil else { throw MSLError("its input \(name) is a \(describe(type))", line: line) }
        let key = attributes.first { $0.name == "user" }?.text ?? name
        inputs.append("\(try location(key, varyings, line: line)) i_\(name): \(try valueType(type))")
        return "i_\(name)"
    }

    private func declareTexture(_ index: Int, _ type: TextureType, line: Int) throws {
        let binding = MSLCompiler.textureBinding + index
        let dimension = type.dimension == "2d_ms" ? "2d" : type.dimension
        let text: String
        if type.isStorage {
            guard ["1d", "2d", "2d_array", "3d"].contains(type.dimension) else { throw MSLError("it writes a \(type.dimension) texture, which WebGPU can't", line: line) }
            text = "texture_storage_\(dimension)<FORMAT_\(index), \(type.access)>"
        } else if type.isDepth {
            text = type.dimension == "2d_ms" ? "texture_depth_multisampled_2d" : "texture_depth_\(dimension)"
        } else {
            text = (type.dimension == "2d_ms" ? "texture_multisampled_2d" : "texture_\(dimension)") + "<\(type.sample.wgsl)>"
        }
        declarations.append("@group(\(group)) @binding(\(binding)) var tex\(index): \(text);")
        let sample = type.isDepth ? "depth" : type.sample.isFloat ? "float" : type.sample.isUnsigned ? "uint" : "sint"
        bindings.append(MSLBinding(kind: .texture(dimension: type.dimension, sample: sample, access: type.isStorage ? type.access : nil), index: index, binding: binding))
    }
}
