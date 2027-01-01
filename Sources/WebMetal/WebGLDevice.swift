// Metal drawing on WebGL2 (decision 0031): a device whose buffers, textures, libraries and
// pipelines live in Swift, and whose render encoders record each draw with everything it reads
// resolved — the translated programs, the textures with their sampler settings in WebGL's
// numbers, the uniforms read out of the bytes Metal would have bound. A host that draws into a
// WebGL2 context (MapLibre's custom layers) opens a frame, lets the app encode, and takes the
// frame as JSON for the page to replay on its own context; only what that context hasn't had yet,
// or what changed since, rides along. `MTLCreateSystemDefaultDevice()` stays nil, since nothing
// presents a drawable yet: the device reaches apps through the host that draws its frames.
#if os(WASI)
import MetalShaderTranslator

/// The WebGL2-backed device: one per page, shared by the hosts that draw with it.
public final class _WebGLDevice: MTLDevice, @unchecked Sendable {
    public static let shared = _WebGLDevice()

    /// The page's replay of a frame (`_endFrame`'s JSON) on a WebGL2 context, as
    /// `globalThis.__swiftuiwebMetalGL(gl, state, frame)`: MapLibre's custom layers and an MTKView
    /// on this device both draw through it, and whichever script the page runs first defines it.
    public static let _pageReplayScript = """
    globalThis.__swiftuiwebMetalGL = globalThis.__swiftuiwebMetalGL || (() => {
      const bytes = (t) => { const b = atob(t || ''); const a = new Uint8Array(b.length); for (let i = 0; i < b.length; i++) a[i] = b.charCodeAt(i); return a; };
      const typed = (gl, a, type) => type === gl.FLOAT ? new Float32Array(a.buffer, a.byteOffset, a.byteLength >> 2)
        : type === gl.HALF_FLOAT ? new Uint16Array(a.buffer, a.byteOffset, a.byteLength >> 1) : a;
      const formats = (gl) => ({ r8: [gl.R8, gl.RED, gl.UNSIGNED_BYTE], rg8: [gl.RG8, gl.RG, gl.UNSIGNED_BYTE], rgba8: [gl.RGBA8, gl.RGBA, gl.UNSIGNED_BYTE],
        r16f: [gl.R16F, gl.RED, gl.HALF_FLOAT], rg16f: [gl.RG16F, gl.RG, gl.HALF_FLOAT], rgba16f: [gl.RGBA16F, gl.RGBA, gl.HALF_FLOAT],
        r32f: [gl.R32F, gl.RED, gl.FLOAT], rg32f: [gl.RG32F, gl.RG, gl.FLOAT], rgba32f: [gl.RGBA32F, gl.RGBA, gl.FLOAT] });
      const shader = (gl, type, source) => {
        const sh = gl.createShader(type); gl.shaderSource(sh, source); gl.compileShader(sh);
        if (gl.getShaderParameter(sh, gl.COMPILE_STATUS)) return sh;
        console.warn('Metal shader:', gl.getShaderInfoLog(sh)); return null;
      };
      const program = (gl, p) => {
        const v = shader(gl, gl.VERTEX_SHADER, p.vs), f = shader(gl, gl.FRAGMENT_SHADER, p.fs);
        if (!v || !f) return { failed: true };
        const pr = gl.createProgram(); gl.attachShader(pr, v); gl.attachShader(pr, f); gl.linkProgram(pr);
        if (gl.getProgramParameter(pr, gl.LINK_STATUS)) return { program: pr, at: {} };
        console.warn('Metal program:', gl.getProgramInfoLog(pr)); return { failed: true };
      };
      const at = (gl, p, n) => (n in p.at) ? p.at[n] : (p.at[n] = gl.getUniformLocation(p.program, n));
      const floats = (gl, tex, a) => {
        const n = Math.max(1, a.byteLength >> 2), w = Math.min(n, 4096), h = Math.ceil(n / 4096);
        const data = new Float32Array(w * h); data.set(new Float32Array(a.buffer, a.byteOffset, a.byteLength >> 2));
        const t = tex || gl.createTexture();
        gl.bindTexture(gl.TEXTURE_2D, t); gl.pixelStorei(gl.UNPACK_ALIGNMENT, 1);
        gl.texImage2D(gl.TEXTURE_2D, 0, gl.R32F, w, h, 0, gl.RED, gl.FLOAT, data);
        gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.NEAREST); gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.NEAREST);
        gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAX_LEVEL, 0);
        return t;
      };
      const sampler = (gl, st, p) => {
        const k = p.join(',');
        if (st.samplers[k]) return st.samplers[k];
        const s = gl.createSampler();
        gl.samplerParameteri(s, gl.TEXTURE_MIN_FILTER, p[0]); gl.samplerParameteri(s, gl.TEXTURE_MAG_FILTER, p[1]);
        gl.samplerParameteri(s, gl.TEXTURE_WRAP_S, p[2]); gl.samplerParameteri(s, gl.TEXTURE_WRAP_T, p[3]);
        return (st.samplers[k] = s);
      };
      const uniform = (gl, l, t, v) => {
        if (l === null) return;
        switch (t) {
          case 'float': gl.uniform1f(l, v[0]); break;
          case 'vec2': gl.uniform2fv(l, v); break;
          case 'vec3': gl.uniform3fv(l, v); break;
          case 'vec4': gl.uniform4fv(l, v); break;
          case 'int': case 'bool': gl.uniform1i(l, v[0]); break;
          case 'ivec2': gl.uniform2iv(l, v); break;
          case 'ivec3': gl.uniform3iv(l, v); break;
          case 'ivec4': gl.uniform4iv(l, v); break;
          case 'mat2': gl.uniformMatrix2fv(l, false, v); break;
          case 'mat3': gl.uniformMatrix3fv(l, false, v); break;
          case 'mat4': gl.uniformMatrix4fv(l, false, v); break;
        }
      };
      const replay = (gl, st, f) => {
        const F = st.formats || (st.formats = formats(gl));
        gl.activeTexture(gl.TEXTURE0);
        gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, false); gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL, false);
        for (const p of f.programs) st.programs[p.id] = program(gl, p);
        for (const t of f.textures) {
          const fm = F[t.f]; if (!fm) continue;
          const tex = st.textures[t.id] || (st.textures[t.id] = gl.createTexture());
          gl.bindTexture(gl.TEXTURE_2D, tex); gl.pixelStorei(gl.UNPACK_ALIGNMENT, 1);
          if (st.debug) {
            // For a run that asks why a layer shows nothing: how much of each texture is filled.
            const b0 = bytes(t.levels[0] || ''); let nz = 0, mx = 0;
            for (let i = 0; i < b0.length; i++) { if (b0[i]) nz++; if (b0[i] > mx) mx = b0[i]; }
            (st.texStats || (st.texStats = {}))[t.id] = t.f + ' ' + t.w + 'x' + t.h + ' levels ' + t.levels.length + ' bytes ' + b0.length + ' nonzero ' + nz + ' max ' + mx;
          }
          t.levels.forEach((d, l) => gl.texImage2D(gl.TEXTURE_2D, l, fm[0], Math.max(1, t.w >> l), Math.max(1, t.h >> l), 0, fm[1], fm[2], typed(gl, bytes(d), fm[2])));
          gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_BASE_LEVEL, 0); gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAX_LEVEL, t.levels.length - 1);
        }
        for (const b of f.buffers) {
          const old = st.buffers[b.id];
          if (old && old.tex) gl.deleteTexture(old.tex);
          if (old && old.ebo) gl.deleteBuffer(old.ebo);
          st.buffers[b.id] = { bytes: bytes(b.d) };
        }
        if (st.query && gl.getQueryParameter(st.query, gl.QUERY_RESULT_AVAILABLE)) {
          st.passed = gl.getQueryParameter(st.query, gl.QUERY_RESULT); gl.deleteQuery(st.query); st.query = null;
        }
        const W = gl.drawingBufferWidth, H = gl.drawingBufferHeight;
        gl.bindVertexArray(st.vao || (st.vao = gl.createVertexArray()));
        gl.disable(gl.STENCIL_TEST);
        let scratch = 0;
        for (const d of f.draws) {
          const p = st.programs[d.p];
          if (!p || p.failed) continue;
          gl.useProgram(p.program);
          let unit = 0;
          const bind = (name, tex, params) => {
            const l = at(gl, p, name); if (l === null || !tex) return;
            gl.activeTexture(gl.TEXTURE0 + unit); gl.bindTexture(gl.TEXTURE_2D, tex);
            gl.bindSampler(unit, sampler(gl, st, params)); gl.uniform1i(l, unit); unit++;
          };
          for (const b of d.data) {
            let tex;
            if (b.b !== undefined) { const e = st.buffers[b.b]; if (!e) continue; gl.activeTexture(gl.TEXTURE0 + unit); tex = e.tex || (e.tex = floats(gl, null, e.bytes)); }
            else { gl.activeTexture(gl.TEXTURE0 + unit); tex = st.scratch[scratch] = floats(gl, st.scratch[scratch], bytes(b.d)); scratch++; }
            bind(b.u, tex, [gl.NEAREST, gl.NEAREST, gl.CLAMP_TO_EDGE, gl.CLAMP_TO_EDGE]);
            const ol = at(gl, p, b.o); if (ol !== null) gl.uniform1i(ol, b.off);
          }
          for (const t of d.tex) bind(t.u, st.textures[t.t], t.p);
          for (const z of d.size) { const l = at(gl, p, z.u); if (l !== null) gl.uniform2i(l, z.v[0], z.v[1]); }
          for (const u of d.uni) { const l = at(gl, p, u.n); if (l === null) st.unbound = u.n; uniform(gl, l, u.t, u.v); }
          const vl = at(gl, p, '_mtl_viewport'); if (vl !== null) gl.uniform2f(vl, W, H);
          if (d.vp) gl.viewport(d.vp[0], H - d.vp[1] - d.vp[3], d.vp[2], d.vp[3]); else gl.viewport(0, 0, W, H);
          if (d.sc) { gl.enable(gl.SCISSOR_TEST); gl.scissor(d.sc[0], H - d.sc[1] - d.sc[3], d.sc[2], d.sc[3]); } else gl.disable(gl.SCISSOR_TEST);
          if (d.blend) { gl.enable(gl.BLEND); gl.blendFuncSeparate(d.blend[0], d.blend[1], d.blend[2], d.blend[3]); gl.blendEquationSeparate(d.blend[4], d.blend[5]); }
          else gl.disable(gl.BLEND);
          gl.colorMask(d.mask[0], d.mask[1], d.mask[2], d.mask[3]);
          if (d.depth) { gl.enable(gl.DEPTH_TEST); gl.depthFunc(d.depth[0]); gl.depthMask(!!d.depth[1]); } else { gl.disable(gl.DEPTH_TEST); gl.depthMask(false); }
          if (d.cull) { gl.enable(gl.CULL_FACE); gl.cullFace(d.cull); gl.frontFace(d.front); } else gl.disable(gl.CULL_FACE);
          if (d.idx) {
            const e = st.buffers[d.idx.b];
            if (e) {
              if (!e.ebo) { e.ebo = gl.createBuffer(); gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, e.ebo); gl.bufferData(gl.ELEMENT_ARRAY_BUFFER, e.bytes, gl.STATIC_DRAW); }
              else gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER, e.ebo);
              gl.drawElementsInstanced(d.prim, d.count, d.idx.t, d.idx.o, d.inst);
            }
          } else {
            // For a run that asks why a layer shows nothing: whether any of its fragments passed.
            const ask = st.debug && !st.query;
            if (ask) { st.query = gl.createQuery(); gl.beginQuery(gl.ANY_SAMPLES_PASSED, st.query); }
            gl.drawArraysInstanced(d.prim, d.first, d.count, d.inst);
            if (ask) gl.endQuery(gl.ANY_SAMPLES_PASSED);
          }
          st.drawn = (st.drawn || 0) + 1; st.units = unit; st.error = gl.getError();
          for (let i = 0; i < unit; i++) gl.bindSampler(i, null);
        }
        gl.bindVertexArray(null); gl.useProgram(null); gl.activeTexture(gl.TEXTURE0); gl.disable(gl.SCISSOR_TEST);
        gl.colorMask(true, true, true, true);
      };
      return replay;
    })();
    """

    /// Metal sources `makeDefaultLibrary()` adds to the app's own `.metal` files (which the
    /// build copies beside the assets, under `metal/`).
    public nonisolated(unsafe) static var defaultLibrarySources: [String] = []
    private var defaultLibrary: _WebGLLibrary??

    /// The app's `.metal` files, read from the bundle (synchronously, as a file read is), with
    /// the headers they include (`#include "Common.h"`, copied beside them) read in once each.
    private func bundledMetalSources() -> [String] {
        func read(_ type: String) -> [(path: String, text: String)] {
            Bundle.main.paths(forResourcesOfType: type, inDirectory: "metal").compactMap { path in
                guard let url = URL(string: path), let data = try? Data(contentsOf: url),
                      let text = String(data: data, encoding: .utf8) else { return nil }
                // The path below the library's `metal/` folder.
                let parts = path.split(separator: "/", omittingEmptySubsequences: false)
                let relative = parts.lastIndex(of: "metal").map { parts[($0 + 1)...].joined(separator: "/") } ?? path
                return (relative, text)
            }
        }
        var headers: [String: String] = [:]
        for type in ["h", "hpp"] { for header in read(type) { headers[header.path] = header.text } }
        var included = Set<String>()
        return read("metal").map { file in
            let folder = file.path.split(separator: "/").dropLast().joined(separator: "/")
            return MetalShaderTranslator.inlineIncludes(file.text, directory: folder, headers: headers, included: &included)
        }
    }

    public let name = "WebGL2"
    public let registryID: UInt64 = 1
    public var maxThreadsPerThreadgroup: MTLSize { MTLSize(width: 1, height: 1, depth: 1) }
    public let maxBufferLength = 256 << 20
    public let hasUnifiedMemory = true
    public let recommendedMaxWorkingSetSize: UInt64 = 512 << 20

    private var nextIdentifier = 0
    func identifier() -> Int {
        nextIdentifier += 1
        return nextIdentifier
    }

    /// The frame being recorded, while a host has one open.
    var frame: _WebGLFrame?
    /// What each context has been sent: resource identifier to revision.
    private var sent: [String: [Int: Int]] = [:]

    public init() {}

    public func supportsFamily(_ gpuFamily: MTLGPUFamily) -> Bool { gpuFamily == .common1 || gpuFamily == .common2 }
    public func supportsTextureSampleCount(_ sampleCount: Int) -> Bool { sampleCount == 1 }
    public func makeCommandQueue() -> (any MTLCommandQueue)? { _WebGLCommandQueue(device: self) }
    public func makeCommandQueue(maxCommandBufferCount: Int) -> (any MTLCommandQueue)? { _WebGLCommandQueue(device: self) }
    public func makeBuffer(length: Int, options: MTLResourceOptions) -> (any MTLBuffer)? {
        guard length > 0, length <= maxBufferLength else { return nil }
        return _WebGLBuffer(device: self, length: length)
    }
    public func makeBuffer(bytes pointer: UnsafeRawPointer, length: Int, options: MTLResourceOptions) -> (any MTLBuffer)? {
        guard length > 0, length <= maxBufferLength else { return nil }
        let buffer = _WebGLBuffer(device: self, length: length)
        buffer.contents().copyMemory(from: pointer, byteCount: length)
        return buffer
    }
    public func makeTexture(descriptor: MTLTextureDescriptor) -> (any MTLTexture)? {
        guard descriptor.textureType == .type2D, descriptor.width > 0, descriptor.height > 0,
              _WebGLTexture.layout(descriptor.pixelFormat) != nil else { return nil }
        return _WebGLTexture(device: self, descriptor: descriptor)
    }
    public func makeSamplerState(descriptor: MTLSamplerDescriptor) -> (any MTLSamplerState)? {
        _WebGLSamplerState(device: self, descriptor: descriptor)
    }
    public func makeDepthStencilState(descriptor: MTLDepthStencilDescriptor) -> (any MTLDepthStencilState)? {
        _WebGLDepthStencilState(device: self, descriptor: descriptor)
    }
    public func makeDefaultLibrary() -> (any MTLLibrary)? {
        if let defaultLibrary { return defaultLibrary }
        let sources = Self.defaultLibrarySources + bundledMetalSources()
        let library = sources.isEmpty ? nil : (try? makeLibrary(source: sources.joined(separator: "\n"), options: nil)) as? _WebGLLibrary
        defaultLibrary = .some(library)
        return library
    }
    public func makeDefaultLibrary(bundle: Bundle) throws -> any MTLLibrary {
        guard let library = makeDefaultLibrary() else { throw MTLLibraryError(.fileNotFound) }
        return library
    }
    public func makeLibrary(source: String, options: MTLCompileOptions?) throws -> any MTLLibrary {
        let translated = MetalShaderTranslator.translateRender(source)
        // What's left out goes to the console, as Metal's compiler reports to Xcode's.
        for skipped in translated.skipped { print("Metal library: \(skipped.name) is left out, as \(skipped.reason)") }
        guard !translated.functions.isEmpty else { throw MTLLibraryError(.compileFailure) }
        return _WebGLLibrary(device: self, functions: translated.functions)
    }
    public func makeLibrary(URL url: URL) throws -> any MTLLibrary {
        guard let data = try? Data(contentsOf: url), let source = String(data: data, encoding: .utf8) else {
            throw MTLLibraryError(.fileNotFound)
        }
        return try makeLibrary(source: source, options: nil)
    }
    public func makeRenderPipelineState(descriptor: MTLRenderPipelineDescriptor) throws -> any MTLRenderPipelineState {
        guard let vertex = descriptor.vertexFunction as? _WebGLFunction, vertex.function.stage == .vertex,
              let fragment = descriptor.fragmentFunction as? _WebGLFunction, fragment.function.stage == .fragment else {
            throw MTLLibraryError(.functionNotFound)
        }
        return _WebGLRenderPipelineState(device: self, label: descriptor.label, vertex: vertex.function, fragment: fragment.function,
                                         color: descriptor.colorAttachments[0])
    }
    /// Compute needs WebGPU (decision 0031).
    public func makeComputePipelineState(function computeFunction: any MTLFunction) throws -> any MTLComputePipelineState {
        throw MTLLibraryError(.unsupported)
    }

    // MARK: Frames

    /// Opens a frame for the context `context` (a map's own WebGL context), drawn at
    /// `width` × `height` pixels. What's encoded until `_endFrame` is recorded.
    public func _beginFrame(context: String, width: Int, height: Int) {
        frame = _WebGLFrame(context: context, width: width, height: height)
    }

    /// The frame as JSON for the page: the programs, textures and buffers its context hasn't
    /// had at their current revision, then the draws.
    public func _endFrame() -> String {
        guard let frame else { return "" }
        self.frame = nil
        let clock = ContinuousClock(), started = clock.now
        var marks: [ContinuousClock.Instant] = []
        var known = sent[frame.context] ?? [:]
        var programs: [[String: Any]] = []
        var textures: [[String: Any]] = []
        for pipeline in frame.pipelines where known[pipeline.id] == nil {
            programs.append(["id": pipeline.id, "vs": pipeline.vertex.glsl, "fs": pipeline.fragment.glsl])
            known[pipeline.id] = 0
        }
        for texture in frame.textures where known[texture.id] != texture.revision {
            textures.append(texture.upload())
            known[texture.id] = texture.revision
        }
        marks.append(clock.now)
        // A buffer goes again only when its bytes changed, written straight into the text as
        // base64: a particle layer rewrites a large buffer every frame (OscarWeather's wind).
        var buffers = ""
        for buffer in frame.buffers {
            let revision = buffer.revision()
            guard known[buffer.id] != revision else { continue }
            known[buffer.id] = revision
            if !buffers.isEmpty { buffers += "," }
            buffers += "{\"id\":" + String(buffer.id) + ",\"d\":\""
            buffers += _WebGLBase64.encode(buffer.bytes)
            buffers += "\"}"
        }
        sent[frame.context] = known
        marks.append(clock.now)
        // Written straight from the Swift values: JSONSerialization bridged every draw through
        // Foundation's objects, most of a frame's cost on a busy map. The draws are already text.
        var text = ""
        text.reserveCapacity(256 + buffers.utf8.count + frame.draws.reduce(0) { $0 + $1.utf8.count + 1 })
        text += "{\"programs\":"
        _WebGLJSON.append(programs, to: &text)
        text += ",\"textures\":"
        _WebGLJSON.append(textures, to: &text)
        text += ",\"buffers\":["
        text += buffers
        text += "],\"draws\":["
        for (i, draw) in frame.draws.enumerated() {
            if i > 0 { text += "," }
            text += draw
        }
        text += "]}"
        marks.append(clock.now)
        // Where the frame's writing went, in milliseconds: programs and textures, buffers, JSON.
        var last = started
        _endFrameMilliseconds = marks.map { mark in
            let d = mark - last
            last = mark
            return Double(d.components.seconds) * 1000 + Double(d.components.attoseconds) / 1e15
        }
        _endFrameBufferBytes = frame.buffers.reduce(0) { $0 + $1.length }
        return text
    }

    /// How long the last `_endFrame` took in each of its parts (programs and textures, buffers,
    /// JSON), in milliseconds, and the bytes of the buffers its frame used.
    public private(set) var _endFrameMilliseconds: [Double] = []
    public private(set) var _endFrameBufferBytes = 0

    /// A context was made afresh (or lost): it gets everything again.
    public func _resetContext(_ context: String) { sent[context] = nil }
}

/// A frame being recorded: the draws, and the resources they read.
final class _WebGLFrame {
    let context: String
    let width: Int
    let height: Int
    /// Each draw as JSON text, written as it was encoded (`_WebGLDrawWriter`).
    var draws: [String] = []
    var pipelines: [_WebGLRenderPipelineState] = []
    var textures: [_WebGLTexture] = []
    var buffers: [_WebGLBuffer] = []

    init(context: String, width: Int, height: Int) {
        self.context = context
        self.width = width
        self.height = height
    }

    func use(_ pipeline: _WebGLRenderPipelineState) { if !pipelines.contains(where: { $0 === pipeline }) { pipelines.append(pipeline) } }
    func use(_ texture: _WebGLTexture) { if !textures.contains(where: { $0 === texture }) { textures.append(texture) } }
    func use(_ buffer: _WebGLBuffer) { if !buffers.contains(where: { $0 === buffer }) { buffers.append(buffer) } }
}

// MARK: - Resources

public final class _WebGLBuffer: MTLBuffer, @unchecked Sendable {
    public var label: String?
    public let device: any MTLDevice
    public let length: Int
    public var storageMode: MTLStorageMode { .shared }
    public var cpuCacheMode: MTLCPUCacheMode { .defaultCache }
    public var allocatedSize: Int { length }
    let id: Int
    private let storage: UnsafeMutableRawPointer
    /// The bytes as last sent, to tell whether the app wrote since (it writes through `contents()`).
    private var sentBytes: [UInt8] = []
    private var sentRevision = 0

    init(device: _WebGLDevice, length: Int) {
        self.device = device
        self.length = length
        id = device.identifier()
        storage = UnsafeMutableRawPointer.allocate(byteCount: length, alignment: 16)
        storage.initializeMemory(as: UInt8.self, repeating: 0, count: length)
    }

    deinit { storage.deallocate() }

    public func contents() -> UnsafeMutableRawPointer { storage }
    public func didModifyRange(_ range: Range<Int>) {}

    var bytes: UnsafeRawBufferPointer { UnsafeRawBufferPointer(start: storage, count: length) }

    /// The revision of the contents: it moves when they differ from what was last sent. The
    /// bytes are compared and kept eight at a time: a byte-by-byte sequence comparison took most
    /// of a frame for a buffer a layer rewrites every frame.
    func revision() -> Int {
        if sentBytes.count != length {
            sentBytes = Array(bytes)
            sentRevision += 1
            return sentRevision
        }
        let same = sentBytes.withUnsafeBytes { kept in _WebGLBase64.equal(kept, bytes) }
        if !same {
            sentBytes.withUnsafeMutableBytes { kept in kept.copyMemory(from: bytes) }
            sentRevision += 1
        }
        return sentRevision
    }

    func base64() -> String { _WebGLBase64.encode(bytes) }
}

public final class _WebGLTexture: MTLTexture, @unchecked Sendable {
    public var label: String?
    public let device: any MTLDevice
    public let textureType: MTLTextureType
    public let pixelFormat: MTLPixelFormat
    public let width: Int
    public let height: Int
    public var depth: Int { 1 }
    public let mipmapLevelCount: Int
    public var arrayLength: Int { 1 }
    public var sampleCount: Int { 1 }
    public let usage: MTLTextureUsage
    public let storageMode: MTLStorageMode
    public var cpuCacheMode: MTLCPUCacheMode { .defaultCache }
    public var allocatedSize: Int { levels.reduce(0) { $0 + $1.count } }
    let id: Int
    var revision = 1
    /// Each level's pixels, tightly packed, first row first.
    private(set) var levels: [[UInt8]]
    let bytesPerPixel: Int
    let format: String

    init(device: _WebGLDevice, descriptor: MTLTextureDescriptor) {
        self.device = device
        textureType = descriptor.textureType
        pixelFormat = descriptor.pixelFormat
        width = descriptor.width
        height = descriptor.height
        mipmapLevelCount = max(1, descriptor.mipmapLevelCount)
        usage = descriptor.usage
        storageMode = descriptor.storageMode
        let layout = Self.layout(descriptor.pixelFormat) ?? (4, "rgba8")
        bytesPerPixel = layout.bytes
        format = layout.format
        id = device.identifier()
        levels = (0..<max(1, descriptor.mipmapLevelCount)).map { level in
            [UInt8](repeating: 0, count: max(1, descriptor.width >> level) * max(1, descriptor.height >> level) * layout.bytes)
        }
    }

    /// Bytes a pixel and the format the page uploads it as. `bgra8` is swapped to RGBA on upload.
    static func layout(_ format: MTLPixelFormat) -> (bytes: Int, format: String)? {
        switch format {
        case .r8Unorm, .a8Unorm: return (1, "r8")
        case .rg8Unorm: return (2, "rg8")
        case .rgba8Unorm, .rgba8Unorm_srgb: return (4, "rgba8")
        case .bgra8Unorm, .bgra8Unorm_srgb: return (4, "bgra8")
        case .r16Float: return (2, "r16f")
        case .rg16Float: return (4, "rg16f")
        case .rgba16Float: return (8, "rgba16f")
        case .r32Float: return (4, "r32f")
        case .rg32Float: return (8, "rg32f")
        case .rgba32Float: return (16, "rgba32f")
        default: return nil
        }
    }

    func size(_ level: Int) -> (width: Int, height: Int) { (max(1, width >> level), max(1, height >> level)) }

    public func replace(region: MTLRegion, mipmapLevel level: Int, withBytes pixelBytes: UnsafeRawPointer, bytesPerRow: Int) {
        guard levels.indices.contains(level) else { return }
        let (levelWidth, levelHeight) = size(level)
        let x = max(0, region.origin.x), y = max(0, region.origin.y)
        let w = min(region.size.width, levelWidth - x), h = min(region.size.height, levelHeight - y)
        guard w > 0, h > 0 else { return }
        let rowBytes = w * bytesPerPixel
        levels[level].withUnsafeMutableBytes { target in
            for row in 0..<h {
                let source = pixelBytes.advanced(by: row * bytesPerRow)
                let start = ((y + row) * levelWidth + x) * bytesPerPixel
                target.baseAddress!.advanced(by: start).copyMemory(from: source, byteCount: rowBytes)
            }
        }
        revision += 1
    }

    public func replace(region: MTLRegion, mipmapLevel level: Int, slice: Int, withBytes pixelBytes: UnsafeRawPointer,
                        bytesPerRow: Int, bytesPerImage: Int) {
        guard slice == 0 else { return }
        replace(region: region, mipmapLevel: level, withBytes: pixelBytes, bytesPerRow: bytesPerRow)
    }

    public func getBytes(_ pixelBytes: UnsafeMutableRawPointer, bytesPerRow: Int, from region: MTLRegion, mipmapLevel level: Int) {
        guard levels.indices.contains(level) else { return }
        let (levelWidth, levelHeight) = size(level)
        let x = max(0, region.origin.x), y = max(0, region.origin.y)
        let w = min(region.size.width, levelWidth - x), h = min(region.size.height, levelHeight - y)
        guard w > 0, h > 0 else { return }
        levels[level].withUnsafeBytes { source in
            for row in 0..<h {
                let start = ((y + row) * levelWidth + x) * bytesPerPixel
                pixelBytes.advanced(by: row * bytesPerRow).copyMemory(from: source.baseAddress!.advanced(by: start), byteCount: w * bytesPerPixel)
            }
        }
    }

    /// Fills the levels below the first by averaging (`generateMipmaps`): each channel of each
    /// texel is the mean of the four below it, as 8-bit, 16-bit float or 32-bit float values.
    func generateMipmaps() {
        guard levels.count > 1 else { return }
        // A channel's width in bytes: 1 for 8-bit, 2 for half floats, 4 for floats.
        let channelBytes = format.hasSuffix("32f") ? 4 : format.hasSuffix("16f") ? 2 : 1
        let channels = bytesPerPixel / channelBytes
        func read(_ bytes: [UInt8], _ at: Int) -> Float {
            switch channelBytes {
            case 4: return Float(bitPattern: UInt32(bytes[at]) | UInt32(bytes[at + 1]) << 8 | UInt32(bytes[at + 2]) << 16 | UInt32(bytes[at + 3]) << 24)
            case 2: return Float(halfBits: UInt16(bytes[at]) | UInt16(bytes[at + 1]) << 8)
            default: return Float(bytes[at])
            }
        }
        func write(_ value: Float, _ bytes: inout [UInt8], _ at: Int) {
            switch channelBytes {
            case 4:
                let bits = value.bitPattern
                for i in 0..<4 { bytes[at + i] = UInt8(truncatingIfNeeded: bits >> (8 * UInt32(i))) }
            case 2:
                let bits = value.halfBits
                bytes[at] = UInt8(truncatingIfNeeded: bits); bytes[at + 1] = UInt8(truncatingIfNeeded: bits >> 8)
            default:
                bytes[at] = UInt8(max(0, min(255, value.rounded(.down))))
            }
        }
        for level in 1..<levels.count {
            let (w, h) = size(level)
            let (pw, ph) = size(level - 1)
            let previous = levels[level - 1]
            var next = [UInt8](repeating: 0, count: w * h * bytesPerPixel)
            for y in 0..<h {
                for x in 0..<w {
                    for c in 0..<channels {
                        var total: Float = 0
                        for (dx, dy) in [(0, 0), (1, 0), (0, 1), (1, 1)] {
                            let sx = min(pw - 1, 2 * x + dx), sy = min(ph - 1, 2 * y + dy)
                            total += read(previous, (sy * pw + sx) * bytesPerPixel + c * channelBytes)
                        }
                        write(total / 4, &next, (y * w + x) * bytesPerPixel + c * channelBytes)
                    }
                }
            }
            levels[level] = next
        }
        revision += 1
    }

    /// The texture as the page uploads it: size, format and each level's pixels (BGRA swapped).
    func upload() -> [String: Any] {
        let data: [String] = levels.map { level in
            guard format == "bgra8" else { return Data(level).base64EncodedString() }
            var swapped = level
            var i = 0
            while i + 3 < swapped.count {
                swapped.swapAt(i, i + 2)
                i += 4
            }
            return Data(swapped).base64EncodedString()
        }
        return ["id": id, "w": width, "h": height, "f": format == "bgra8" ? "rgba8" : format, "levels": data]
    }
}

public final class _WebGLSamplerState: MTLSamplerState, @unchecked Sendable {
    public let label: String?
    public let device: any MTLDevice
    /// WebGL's minification and magnification filters and wrap modes.
    let parameters: [Int]

    init(device: _WebGLDevice, descriptor: MTLSamplerDescriptor) {
        label = descriptor.label
        self.device = device
        parameters = _WebGLConstants.sampler(min: descriptor.minFilter == .linear, mag: descriptor.magFilter == .linear,
                                             mip: descriptor.mipFilter == .notMipmapped ? nil : descriptor.mipFilter == .linear,
                                             s: _WebGLConstants.wrap(descriptor.sAddressMode), t: _WebGLConstants.wrap(descriptor.tAddressMode))
    }
}

public final class _WebGLDepthStencilState: MTLDepthStencilState, @unchecked Sendable {
    public let label: String?
    public let device: any MTLDevice
    let compare: MTLCompareFunction
    let writes: Bool

    init(device: _WebGLDevice, descriptor: MTLDepthStencilDescriptor) {
        label = descriptor.label
        self.device = device
        compare = descriptor.depthCompareFunction
        writes = descriptor.isDepthWriteEnabled
    }
}

// MARK: - Libraries and pipelines

public final class _WebGLLibrary: MTLLibrary, @unchecked Sendable {
    public var label: String?
    public let device: any MTLDevice
    let functions: [MetalRenderFunction]
    public var functionNames: [String] { functions.map(\.name) }

    init(device: _WebGLDevice, functions: [MetalRenderFunction]) {
        self.device = device
        self.functions = functions
    }

    public func makeFunction(name functionName: String) -> (any MTLFunction)? {
        functions.first { $0.name == functionName }.map { _WebGLFunction(device: device, function: $0) }
    }
}

public final class _WebGLFunction: MTLFunction, @unchecked Sendable {
    public var label: String?
    public let device: any MTLDevice
    let function: MetalRenderFunction
    public var name: String { function.name }
    public var functionType: MTLFunctionType { function.stage == .vertex ? .vertex : .fragment }

    init(device: any MTLDevice, function: MetalRenderFunction) {
        self.device = device
        self.function = function
    }
}

public final class _WebGLRenderPipelineState: MTLRenderPipelineState, @unchecked Sendable {
    public let label: String?
    public let device: any MTLDevice
    let id: Int
    let vertex: MetalRenderFunction
    let fragment: MetalRenderFunction
    /// WebGL's blend factors and equations (source and destination colour, then alpha, then the
    /// two equations), or nil when blending is off.
    let blend: [Int]?
    let writeMask: [Bool]

    init(device: _WebGLDevice, label: String?, vertex: MetalRenderFunction, fragment: MetalRenderFunction,
         color: MTLRenderPipelineColorAttachmentDescriptor) {
        self.label = label
        self.device = device
        id = device.identifier()
        self.vertex = vertex
        self.fragment = fragment
        blend = color.isBlendingEnabled
            ? [_WebGLConstants.factor(color.sourceRGBBlendFactor), _WebGLConstants.factor(color.destinationRGBBlendFactor),
               _WebGLConstants.factor(color.sourceAlphaBlendFactor), _WebGLConstants.factor(color.destinationAlphaBlendFactor),
               _WebGLConstants.equation(color.rgbBlendOperation), _WebGLConstants.equation(color.alphaBlendOperation)]
            : nil
        writeMask = [color.writeMask.contains(.red), color.writeMask.contains(.green), color.writeMask.contains(.blue), color.writeMask.contains(.alpha)]
    }
}

// MARK: - Commands

public final class _WebGLCommandQueue: MTLCommandQueue, @unchecked Sendable {
    public var label: String?
    public let device: any MTLDevice
    init(device: _WebGLDevice) { self.device = device }
    public func makeCommandBuffer() -> (any MTLCommandBuffer)? { _WebGLCommandBuffer(device: device) }
}

public final class _WebGLCommandBuffer: MTLCommandBuffer, @unchecked Sendable {
    public var label: String?
    public let device: any MTLDevice
    public private(set) var status: MTLCommandBufferStatus = .notEnqueued
    public var error: (any Error)? { nil }
    private var handlers: [@Sendable (any MTLCommandBuffer) -> Void] = []

    public init(device: any MTLDevice) { self.device = device }

    public func makeRenderCommandEncoder(descriptor renderPassDescriptor: MTLRenderPassDescriptor) -> (any MTLRenderCommandEncoder)? {
        guard let device = device as? _WebGLDevice else { return nil }
        return _WebGLRenderCommandEncoder(device: device)
    }
    public func makeComputeCommandEncoder() -> (any MTLComputeCommandEncoder)? { nil }
    public func makeBlitCommandEncoder() -> (any MTLBlitCommandEncoder)? { _WebGLBlitCommandEncoder(device: device) }
    public func present(_ drawable: any MTLDrawable) {}
    public func addCompletedHandler(_ block: @escaping @Sendable (any MTLCommandBuffer) -> Void) { handlers.append(block) }
    /// The draws were recorded as they were encoded; the buffer completes at once.
    public func commit() {
        status = .completed
        let handlers = handlers
        self.handlers = []
        for handler in handlers { handler(self) }
    }
    public func waitUntilCompleted() {}
}

public final class _WebGLBlitCommandEncoder: MTLBlitCommandEncoder {
    public var label: String?
    public let device: any MTLDevice
    init(device: any MTLDevice) { self.device = device }
    public func endEncoding() {}
    public func copy(from sourceBuffer: any MTLBuffer, sourceOffset: Int, to destinationBuffer: any MTLBuffer, destinationOffset: Int, size: Int) {
        guard size > 0, sourceOffset + size <= sourceBuffer.length, destinationOffset + size <= destinationBuffer.length else { return }
        destinationBuffer.contents().advanced(by: destinationOffset).copyMemory(from: sourceBuffer.contents().advanced(by: sourceOffset), byteCount: size)
    }
    public func generateMipmaps(for texture: any MTLTexture) { (texture as? _WebGLTexture)?.generateMipmaps() }
}

/// What a draw reads at a buffer index: a buffer from an offset, or bytes set inline.
enum _WebGLBufferBinding {
    case buffer(_WebGLBuffer, offset: Int)
    case bytes([UInt8])

    func withBytes<R>(_ body: (UnsafeRawBufferPointer) -> R) -> R {
        switch self {
        case .buffer(let buffer, let offset):
            let all = buffer.bytes
            return body(UnsafeRawBufferPointer(rebasing: all[min(offset, all.count)...]))
        case .bytes(let bytes):
            return bytes.withUnsafeBytes(body)
        }
    }
}

public final class _WebGLRenderCommandEncoder: MTLRenderCommandEncoder {
    public var label: String?
    public var device: any MTLDevice { webDevice }
    let webDevice: _WebGLDevice
    private var pipeline: _WebGLRenderPipelineState?
    private var depthState: _WebGLDepthStencilState?
    private var cull: MTLCullMode = .none
    private var winding: MTLWinding = .clockwise
    private var viewport: MTLViewport?
    private var scissor: MTLScissorRect?
    private var vertexBuffers: [Int: _WebGLBufferBinding] = [:]
    private var fragmentBuffers: [Int: _WebGLBufferBinding] = [:]
    private var vertexTextures: [Int: _WebGLTexture] = [:]
    private var fragmentTextures: [Int: _WebGLTexture] = [:]
    private var fragmentSamplers: [Int: _WebGLSamplerState] = [:]

    init(device: _WebGLDevice) { webDevice = device }

    public func endEncoding() {}
    public func setRenderPipelineState(_ pipelineState: any MTLRenderPipelineState) { pipeline = pipelineState as? _WebGLRenderPipelineState }
    public func setDepthStencilState(_ depthStencilState: (any MTLDepthStencilState)?) { depthState = depthStencilState as? _WebGLDepthStencilState }
    public func setCullMode(_ cullMode: MTLCullMode) { cull = cullMode }
    public func setFrontFacing(_ frontFacingWinding: MTLWinding) { winding = frontFacingWinding }
    public func setTriangleFillMode(_ fillMode: MTLTriangleFillMode) {}
    public func setViewport(_ viewport: MTLViewport) { self.viewport = viewport }
    public func setScissorRect(_ rect: MTLScissorRect) { scissor = rect }
    public func setVertexBuffer(_ buffer: (any MTLBuffer)?, offset: Int, index: Int) {
        vertexBuffers[index] = (buffer as? _WebGLBuffer).map { .buffer($0, offset: offset) }
    }
    public func setVertexBytes(_ bytes: UnsafeRawPointer, length: Int, index: Int) {
        vertexBuffers[index] = .bytes(Array(UnsafeRawBufferPointer(start: bytes, count: length)))
    }
    public func setVertexTexture(_ texture: (any MTLTexture)?, index: Int) { vertexTextures[index] = texture as? _WebGLTexture }
    public func setFragmentBuffer(_ buffer: (any MTLBuffer)?, offset: Int, index: Int) {
        fragmentBuffers[index] = (buffer as? _WebGLBuffer).map { .buffer($0, offset: offset) }
    }
    public func setFragmentBytes(_ bytes: UnsafeRawPointer, length: Int, index: Int) {
        fragmentBuffers[index] = .bytes(Array(UnsafeRawBufferPointer(start: bytes, count: length)))
    }
    public func setFragmentTexture(_ texture: (any MTLTexture)?, index: Int) { fragmentTextures[index] = texture as? _WebGLTexture }
    public func setFragmentSamplerState(_ sampler: (any MTLSamplerState)?, index: Int) { fragmentSamplers[index] = sampler as? _WebGLSamplerState }

    public func drawPrimitives(type primitiveType: MTLPrimitiveType, vertexStart: Int, vertexCount: Int) {
        draw(primitiveType, start: vertexStart, count: vertexCount, instances: 1, indices: nil)
    }
    public func drawPrimitives(type primitiveType: MTLPrimitiveType, vertexStart: Int, vertexCount: Int, instanceCount: Int) {
        draw(primitiveType, start: vertexStart, count: vertexCount, instances: instanceCount, indices: nil)
    }
    public func drawIndexedPrimitives(type primitiveType: MTLPrimitiveType, indexCount: Int, indexType: MTLIndexType,
                                      indexBuffer: any MTLBuffer, indexBufferOffset: Int) {
        guard let indexBuffer = indexBuffer as? _WebGLBuffer else { return }
        draw(primitiveType, start: 0, count: indexCount, instances: 1, indices: (indexBuffer, indexBufferOffset, indexType))
    }

    /// Records a draw with what it reads resolved for the page.
    private func draw(_ primitive: MTLPrimitiveType, start: Int, count: Int, instances: Int,
                      indices: (_WebGLBuffer, Int, MTLIndexType)?) {
        guard let frame = webDevice.frame, let pipeline, count > 0, instances > 0 else { return }
        frame.use(pipeline)
        // Written as JSON text at once, with no dictionaries: a dictionary per part of every draw
        // and the casts to write it out were most of a frame's cost (1,000 draws took 94 ms).
        var data = _WebGLDrawWriter(), uniforms = _WebGLDrawWriter(), textures = _WebGLDrawWriter(), sizes = _WebGLDrawWriter()
        for (stage, function, buffers, stageTextures) in [("v", pipeline.vertex, vertexBuffers, vertexTextures),
                                                          ("f", pipeline.fragment, fragmentBuffers, fragmentTextures)] {
            for binding in function.bindings {
                switch binding {
                case .bufferData(let index, let texture, let offset):
                    data.open()
                    data.key("s"); data.string(stage)
                    data.key("u"); data.string(texture)
                    data.key("o"); data.string(offset)
                    switch buffers[index] {
                    case .buffer(let buffer, let byteOffset)?:
                        frame.use(buffer)
                        data.key("b"); data.int(buffer.id)
                        data.key("off"); data.int(byteOffset / 4)
                    case .bytes(let bytes)?:
                        data.key("d"); data.string(Data(bytes).base64EncodedString())
                        data.key("off"); data.int(0)
                    case nil:
                        data.key("d"); data.string("")
                        data.key("off"); data.int(0)
                    }
                    data.close()
                case .bufferUniform(let index, _, let fields):
                    guard let source = buffers[index] else { continue }
                    source.withBytes { bytes in
                        for field in fields {
                            uniforms.open()
                            uniforms.key("s"); uniforms.string(stage)
                            uniforms.key("n"); uniforms.string(field.name)
                            uniforms.key("t"); uniforms.string(field.type)
                            uniforms.key("v"); uniforms.numbers(_WebGLConstants.values(field, in: bytes))
                            uniforms.close()
                        }
                    }
                case .texture(let index, let uniform, let sampler):
                    guard let texture = stageTextures[index] else { continue }
                    frame.use(texture)
                    let parameters: [Int]
                    switch sampler {
                    case .constant(let description):
                        parameters = _WebGLConstants.sampler(description)
                    case .argument(let samplerIndex):
                        parameters = (stage == "f" ? fragmentSamplers[samplerIndex]?.parameters : nil) ?? _WebGLConstants.sampler(MetalSamplerDescription())
                    }
                    textures.open()
                    textures.key("s"); textures.string(stage)
                    textures.key("u"); textures.string(uniform)
                    textures.key("t"); textures.int(texture.id)
                    textures.key("p"); textures.ints(parameters)
                    textures.close()
                case .textureSize(let index, let uniform):
                    let texture = stageTextures[index]
                    sizes.open()
                    sizes.key("s"); sizes.string(stage)
                    sizes.key("u"); sizes.string(uniform)
                    sizes.key("v"); sizes.ints([texture?.width ?? 0, texture?.height ?? 0])
                    sizes.close()
                }
            }
        }
        var draw = _WebGLDrawWriter()
        draw.open()
        draw.key("p"); draw.int(pipeline.id)
        draw.key("prim"); draw.int(_WebGLConstants.primitive(primitive))
        draw.key("first"); draw.int(start)
        draw.key("count"); draw.int(count)
        draw.key("inst"); draw.int(instances)
        draw.key("data"); draw.list(data)
        draw.key("uni"); draw.list(uniforms)
        draw.key("tex"); draw.list(textures)
        draw.key("size"); draw.list(sizes)
        draw.key("mask"); draw.bools(pipeline.writeMask)
        draw.key("cull"); draw.int(cull == .none ? 0 : (cull == .front ? 0x0404 : 0x0405))
        draw.key("front"); draw.int(winding == .clockwise ? 0x0900 : 0x0901)
        if let blend = pipeline.blend { draw.key("blend"); draw.ints(blend) }
        if let depthState, depthState.compare != .always || depthState.writes {
            draw.key("depth"); draw.ints([0x0200 + Int(depthState.compare.rawValue), depthState.writes ? 1 : 0])
        }
        if let viewport { draw.key("vp"); draw.numbers([viewport.originX, viewport.originY, viewport.width, viewport.height]) }
        if let scissor { draw.key("sc"); draw.ints([scissor.x, scissor.y, scissor.width, scissor.height]) }
        if case let (buffer, offset, type)? = indices {
            frame.use(buffer)
            draw.key("idx")
            var index = _WebGLDrawWriter()
            index.open()
            index.key("b"); index.int(buffer.id)
            index.key("o"); index.int(offset)
            index.key("t"); index.int(type == .uint16 ? 0x1403 : 0x1405)
            index.close()
            draw.raw(index.text)
        }
        draw.close()
        frame.draws.append(draw.text)
    }
}

/// Base64 for the bytes a frame sends, written through pointers into the string's own storage,
/// and a comparison of two byte ranges eight bytes at a time.
public enum _WebGLBase64 {
    private static let alphabet: [UInt8] = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/".utf8)

    public static func encode(_ bytes: UnsafeRawBufferPointer) -> String {
        let count = bytes.count
        guard count > 0 else { return "" }
        let length = (count + 2) / 3 * 4
        return alphabet.withUnsafeBufferPointer { table in
            String(unsafeUninitializedCapacity: length) { out in
                let input = bytes
                var i = 0, o = 0
                while i + 3 <= count {
                    let chunk = UInt32(input[i]) << 16 | UInt32(input[i + 1]) << 8 | UInt32(input[i + 2])
                    out[o] = table[Int(chunk >> 18)]
                    out[o + 1] = table[Int(chunk >> 12 & 63)]
                    out[o + 2] = table[Int(chunk >> 6 & 63)]
                    out[o + 3] = table[Int(chunk & 63)]
                    i += 3
                    o += 4
                }
                let rest = count - i
                if rest > 0 {
                    let chunk = UInt32(input[i]) << 16 | (rest == 2 ? UInt32(input[i + 1]) << 8 : 0)
                    out[o] = table[Int(chunk >> 18)]
                    out[o + 1] = table[Int(chunk >> 12 & 63)]
                    out[o + 2] = rest == 2 ? table[Int(chunk >> 6 & 63)] : UInt8(ascii: "=")
                    out[o + 3] = UInt8(ascii: "=")
                    o += 4
                }
                return o
            }
        }
    }

    public static func equal(_ a: UnsafeRawBufferPointer, _ b: UnsafeRawBufferPointer) -> Bool {
        guard a.count == b.count else { return false }
        let count = a.count
        var i = 0
        while i + 8 <= count {
            if a.loadUnaligned(fromByteOffset: i, as: UInt64.self) != b.loadUnaligned(fromByteOffset: i, as: UInt64.self) { return false }
            i += 8
        }
        while i < count {
            if a[i] != b[i] { return false }
            i += 1
        }
        return true
    }
}

/// A draw's JSON, or a list of its parts, written as it is recorded: `open` and `close` an
/// object (each `open` after the first starts a new list item), `key` names the next value.
struct _WebGLDrawWriter {
    private(set) var text = ""
    private var needsComma = false
    private var items = 0

    mutating func open() {
        if items > 0 { text += "," }
        items += 1
        text += "{"
        needsComma = false
    }
    mutating func close() { text += "}" }
    mutating func key(_ key: String) {
        if needsComma { text += "," }
        needsComma = true
        text += "\""; text += key; text += "\":"
    }
    mutating func string(_ value: String) { _WebGLJSON.appendString(value, to: &text) }
    mutating func int(_ value: Int) { text += String(value) }
    mutating func raw(_ json: String) { text += json }
    mutating func ints(_ values: [Int]) {
        text += "["
        for (i, v) in values.enumerated() { if i > 0 { text += "," }; text += String(v) }
        text += "]"
    }
    mutating func bools(_ values: [Bool]) {
        text += "["
        for (i, v) in values.enumerated() { if i > 0 { text += "," }; text += v ? "true" : "false" }
        text += "]"
    }
    mutating func numbers(_ values: [Double]) {
        text += "["
        for (i, v) in values.enumerated() { if i > 0 { text += "," }; _WebGLJSON.appendNumber(v, to: &text) }
        text += "]"
    }
    /// The items another writer wrote, as a JSON list.
    mutating func list(_ other: _WebGLDrawWriter) { text += "["; text += other.text; text += "]" }
}

/// JSON text for the frames the page reads, written from the dictionaries, arrays, strings and
/// numbers the device records. A number JSON can't hold (infinity, not a number) goes as null.
public enum _WebGLJSON {
    /// `value` as JSON text.
    public static func text(_ value: Any) -> String {
        var text = ""
        append(value, to: &text)
        return text
    }

    static func append(_ value: Any, to text: inout String) {
        switch value {
        case let string as String: appendString(string, to: &text)
        case let int as Int: text += String(int)
        case let double as Double: appendNumber(double, to: &text)
        case let float as Float: appendNumber(Double(float), to: &text)
        case let bool as Bool: text += bool ? "true" : "false"
        case let ints as [Int]:
            text += "["
            for (i, v) in ints.enumerated() { if i > 0 { text += "," }; text += String(v) }
            text += "]"
        case let doubles as [Double]:
            text += "["
            for (i, v) in doubles.enumerated() { if i > 0 { text += "," }; appendNumber(v, to: &text) }
            text += "]"
        case let object as [String: Any]:
            text += "{"
            var first = true
            for (key, v) in object {
                if !first { text += "," }
                first = false
                appendString(key, to: &text)
                text += ":"
                append(v, to: &text)
            }
            text += "}"
        case let array as [Any]:
            text += "["
            for (i, v) in array.enumerated() { if i > 0 { text += "," }; append(v, to: &text) }
            text += "]"
        case let number as any BinaryInteger: text += String(describing: number)
        case let number as any BinaryFloatingPoint: appendNumber(Double(number), to: &text)
        default: text += "null"
        }
    }

    static func appendNumber(_ value: Double, to text: inout String) {
        guard value.isFinite else { text += "null"; return }
        if value == value.rounded(.towardZero), abs(value) < 1e15 { text += String(Int64(value)); return }
        text += String(value)
    }

    static func appendString(_ string: String, to text: inout String) {
        // Base64 data and most GLSL need no escapes: copied whole.
        if !string.utf8.contains(where: { $0 < 0x20 || $0 == 0x22 || $0 == 0x5c }) {
            text += "\""
            text += string
            text += "\""
            return
        }
        text += "\""
        for scalar in string.unicodeScalars {
            switch scalar {
            case "\"": text += "\\\""
            case "\\": text += "\\\\"
            case "\n": text += "\\n"
            case "\r": text += "\\r"
            case "\t": text += "\\t"
            case _ where scalar.value < 0x20:
                let hex = String(scalar.value, radix: 16)
                text += "\\u" + String(repeating: "0", count: 4 - hex.count) + hex
            default: text.unicodeScalars.append(scalar)
            }
        }
        text += "\""
    }
}

// MARK: - WebGL's numbers

enum _WebGLConstants {
    static func factor(_ factor: MTLBlendFactor) -> Int {
        switch factor {
        case .zero: return 0
        case .one: return 1
        case .sourceColor: return 0x0300
        case .oneMinusSourceColor: return 0x0301
        case .sourceAlpha: return 0x0302
        case .oneMinusSourceAlpha: return 0x0303
        case .destinationAlpha: return 0x0304
        case .oneMinusDestinationAlpha: return 0x0305
        case .destinationColor: return 0x0306
        case .oneMinusDestinationColor: return 0x0307
        case .sourceAlphaSaturated: return 0x0308
        case .blendColor: return 0x8001
        case .oneMinusBlendColor: return 0x8002
        case .blendAlpha: return 0x8003
        case .oneMinusBlendAlpha: return 0x8004
        }
    }

    static func equation(_ operation: MTLBlendOperation) -> Int {
        switch operation {
        case .add: return 0x8006
        case .subtract: return 0x800A
        case .reverseSubtract: return 0x800B
        case .min: return 0x8007
        case .max: return 0x8008
        }
    }

    static func primitive(_ type: MTLPrimitiveType) -> Int {
        switch type {
        case .point: return 0
        case .line: return 1
        case .lineStrip: return 3
        case .triangle: return 4
        case .triangleStrip: return 5
        }
    }

    static func wrap(_ mode: MTLSamplerAddressMode) -> Int {
        switch mode {
        case .repeat: return 0x2901
        case .mirrorRepeat: return 0x8370
        default: return 0x812F
        }
    }

    static func wrap(_ address: MetalSamplerDescription.Address) -> Int {
        switch address {
        case .repeatAddress: return 0x2901
        case .mirroredRepeat: return 0x8370
        case .clampToEdge, .clampToZero: return 0x812F
        }
    }

    /// Minification and magnification filters, then the wrap modes.
    static func sampler(min: Bool, mag: Bool, mip: Bool?, s: Int, t: Int) -> [Int] {
        let minFilter: Int
        switch (min, mip) {
        case (false, nil): minFilter = 0x2600
        case (true, nil): minFilter = 0x2601
        case (false, false?): minFilter = 0x2700
        case (true, false?): minFilter = 0x2701
        case (false, true?): minFilter = 0x2702
        case (true, true?): minFilter = 0x2703
        }
        return [minFilter, mag ? 0x2601 : 0x2600, s, t]
    }

    static func sampler(_ description: MetalSamplerDescription) -> [Int] {
        sampler(min: description.minFilter == .linear, mag: description.magFilter == .linear,
                mip: description.mipFilter == .none ? nil : description.mipFilter == .linear,
                s: wrap(description.sAddress), t: wrap(description.tAddress))
    }

    /// A uniform's numbers read from the bytes Metal would have bound: floats (from halves where
    /// the field holds halves), integers, and matrices without the padding Metal puts after each
    /// column of a `float3x3`.
    static func values(_ field: MetalUniformField, in bytes: UnsafeRawBufferPointer) -> [Double] {
        func float(_ offset: Int) -> Double {
            if field.isHalf {
                guard offset + 2 <= bytes.count else { return 0 }
                return Double(Float(halfBits: UInt16(bytes[offset]) | UInt16(bytes[offset + 1]) << 8))
            }
            guard offset + 4 <= bytes.count else { return 0 }
            let bits = UInt32(bytes[offset]) | UInt32(bytes[offset + 1]) << 8 | UInt32(bytes[offset + 2]) << 16 | UInt32(bytes[offset + 3]) << 24
            return Double(Float(bitPattern: bits))
        }
        func int(_ offset: Int) -> Double {
            guard offset + 4 <= bytes.count else { return 0 }
            let bits = UInt32(bytes[offset]) | UInt32(bytes[offset + 1]) << 8 | UInt32(bytes[offset + 2]) << 16 | UInt32(bytes[offset + 3]) << 24
            return Double(Int32(bitPattern: bits))
        }
        let step = field.isHalf ? 2 : 4
        let o = field.offset
        switch field.type {
        case "float": return [float(o)]
        case "vec2": return (0..<2).map { float(o + $0 * step) }
        case "vec3": return (0..<3).map { float(o + $0 * step) }
        case "vec4": return (0..<4).map { float(o + $0 * step) }
        case "int", "bool": return [int(o)]
        case "ivec2": return (0..<2).map { int(o + $0 * 4) }
        case "ivec3": return (0..<3).map { int(o + $0 * 4) }
        case "ivec4": return (0..<4).map { int(o + $0 * 4) }
        case "mat2": return (0..<4).map { float(o + $0 * 4) }
        case "mat3": return (0..<3).flatMap { column in (0..<3).map { float(o + column * 16 + $0 * 4) } }
        case "mat4": return (0..<16).map { float(o + $0 * 4) }
        default: return []
        }
    }
}

extension Float {
    /// The nearest 16-bit float, as its bits (rounding to nearest even; out-of-range values become
    /// infinity, and values too small for a half become zero or a subnormal).
    var halfBits: UInt16 {
        let bits = bitPattern
        let sign = UInt16((bits >> 16) & 0x8000)
        let exponent = Int((bits >> 23) & 0xff)
        var mantissa = bits & 0x7f_ffff
        if exponent == 0xff { return sign | 0x7c00 | (mantissa != 0 ? 0x200 : 0) }
        var e = exponent - 127 + 15
        if e >= 0x1f { return sign | 0x7c00 }
        if e <= 0 {
            if e < -10 { return sign }
            mantissa |= 0x80_0000
            let shift = UInt32(14 - e)
            var half = mantissa >> shift
            let rest = mantissa & ((1 << shift) - 1), halfway = UInt32(1) << (shift - 1)
            if rest > halfway || (rest == halfway && half & 1 == 1) { half += 1 }
            return sign | UInt16(half)
        }
        var half = mantissa >> 13
        let rest = mantissa & 0x1fff
        if rest > 0x1000 || (rest == 0x1000 && half & 1 == 1) {
            half += 1
            if half == 0x400 { half = 0; e += 1; if e >= 0x1f { return sign | 0x7c00 } }
        }
        return sign | UInt16(e) << 10 | UInt16(half)
    }

    /// A 16-bit float's value.
    fileprivate init(halfBits bits: UInt16) {
        let sign: Float = bits & 0x8000 != 0 ? -1 : 1
        let exponent = Int((bits >> 10) & 0x1f)
        let mantissa = Float(bits & 0x3ff)
        switch exponent {
        case 0: self = sign * mantissa * Float(sign: .plus, exponent: -24, significand: 1)
        case 31: self = mantissa == 0 ? sign * .infinity : .nan
        default: self = sign * (1 + mantissa / 1024) * Float(sign: .plus, exponent: exponent - 15, significand: 1)
        }
    }
}
#endif
