// Drawing the map (decision 0029): the page draws it with MapLibre GL JS, the web build of the
// same renderer, beneath the canvas at the map view's frame (`HostElement.Kind.script`). The
// view hands the page its camera and, when it changed, the style as this model holds it, with
// what the app added; the page answers when it took the style, when it's done drawing and when
// something failed. The map view clears its frame on the canvas, so its annotation views,
// ornaments and whatever the app puts over it still paint above the map.
//
// MapLibre GL JS 5.24.1 (BSD-3-Clause, about 275 KB compressed) comes from jsDelivr, checked by
// its integrity hash, the first time a map shows: a page without a map never fetches it, and
// the module adds only the few lines below to an app that links it. Tiles, glyphs and sprites
// come from wherever the app's style says; nothing here names a tile service.
#if os(WASI)
import WebFoundation
#else
import Foundation
#endif

extension MLNMapView: _UIHostElementProviding, _HostElementReceiving, _HostElementAnswering {
    /// The page's map, once there's a style to draw.
    public var _hostElementKind: HostElement.Kind? {
        guard style != nil else { return nil }
        return .script(name: "maplibre", code: Self.pageScript, state: hostState())
    }

    /// The camera as JSON on the first line; after a line break, while the page hasn't taken this
    /// revision of the style, the style JSON and the images the app gave the style, as PNG data
    /// URLs with their scale (JSON text never holds a raw line break).
    func hostState() -> String {
        if let hostStateCache { return hostStateCache }
        var camera: [String: Any] = [
            "center": [cameraCenter.longitude, cameraCenter.latitude],
            "zoom": zoom,
            "bearing": heading,
            "pitch": Double(tilt),
            "styleRevision": styleRevision,
            "repaint": customLayerRevision,
        ]
        if _MLNDebug.enabled { camera["debug"] = true }
        var text = Self.jsonText(camera) ?? "{}"
        if drawnStyleRevision != styleRevision, let style {
            var images: [String: Any] = [:]
            for name in style.imageNames {
                guard let image = style.image(forName: name), let png = image.pngData() ?? image.data else { continue }
                images[name] = ["url": "data:image/png;base64," + png.base64EncodedString(), "pixelRatio": Double(image.scale)]
            }
            let custom = style.customLayerPlacements.map { placement -> [String: Any] in
                var entry: [String: Any] = ["id": placement.identifier]
                if let before = placement.before { entry["before"] = before }
                return entry
            }
            if let json = Self.jsonText(["style": style.styleJSON(), "images": images, "custom": custom]) { text += "\n" + json }
            _MLNDebug.log("style revision \(styleRevision) goes to the page with \(style.layers.count) layers, custom \(custom.map { $0["id"] as? String ?? "" })")
        }
        hostStateCache = text
        return text
    }

    /// What the page sent: it took a style revision, wants the style again (a new element), is
    /// done drawing, or failed.
    public func _hostElementReceived(_ message: String) {
        guard let data = message.data(using: .utf8),
              let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let event = object["event"] as? String else { return }
        switch event {
        case "styled":
            _MLNDebug.log("the page took style revision \(object["revision"] as? Int ?? -1) (now \(styleRevision))")
            if let revision = object["revision"] as? Int, revision == styleRevision {
                drawnStyleRevision = revision
                hostStateCache = nil
            }
        case "restyle":
            drawnStyleRevision = -1
            hostStateCache = nil
            setNeedsDisplay()
        case "idle":
            delegate?.mapViewDidFinishRenderingMap(self, fullyRendered: true)
            delegate?.mapViewDidBecomeIdle(self)
        case "error":
            let text = object["message"] as? String ?? "The map couldn't be drawn."
            delegate?.mapViewDidFailLoadingMap(self, withError: NSError(domain: "MLNErrorDomain", code: 3, userInfo: [NSLocalizedDescriptionKey: text]))
        default:
            break
        }
    }

    /// What the page asks while it draws: a custom layer's frame (`MetalBackend.swift`).
    public func _hostElementAsked(_ message: String) -> String {
        guard let data = message.data(using: .utf8),
              let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              object["event"] as? String == "draw" else { return "" }
        #if os(WASI)
        return drawCustomLayer(object)
        #else
        return ""
        #endif
    }

    private static func jsonText(_ object: Any) -> String? {
        var replaced: [String] = []
        let safe = jsonSafe(object, path: "", replaced: &replaced)
        if !replaced.isEmpty { _MLNDebug.log("values JSON can't hold went to the page as null or text: \(replaced.prefix(8).joined(separator: ", "))") }
        guard JSONSerialization.isValidJSONObject(safe), let data = try? JSONSerialization.data(withJSONObject: safe) else {
            _MLNDebug.log("the page's state couldn't be written as JSON")
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    /// The value as only what JSON holds: an app's style can carry a number JSON has no form for
    /// (NaN or an infinity), a Float or CGFloat, an Optional, or an object of its own, any of
    /// which made the whole style fail to go to the page. Each becomes the nearest JSON value.
    static func jsonSafe(_ value: Any, path: String, replaced: inout [String]) -> Any {
        if let dictionary = value as? [String: Any] {
            var out: [String: Any] = [:]
            for (key, item) in dictionary { out[key] = jsonSafe(item, path: path + "." + key, replaced: &replaced) }
            return out
        }
        if let array = value as? [Any] {
            return array.enumerated().map { jsonSafe($0.element, path: path + "[\($0.offset)]", replaced: &replaced) }
        }
        let mirror = Mirror(reflecting: value)
        if mirror.displayStyle == .optional {
            guard let wrapped = mirror.children.first?.value else { return NSNull() }
            return jsonSafe(wrapped, path: path, replaced: &replaced)
        }
        switch value {
        case let text as String: return text
        case let flag as Bool: return flag
        case let number as Int: return number
        case let number as Int32: return Int(number)
        case let number as Int64: return Int(truncatingIfNeeded: number)
        case let number as UInt: return Int(truncatingIfNeeded: number)
        case let number as UInt32: return Int(number)
        case let number as Double: return finite(number, path, &replaced)
        case let number as Float: return finite(Double(number), path, &replaced)
        case let number as CGFloat: return finite(Double(number), path, &replaced)
        case is NSNull: return value
        case let number as NSNumber: return finite(number.doubleValue, path, &replaced)
        case let url as URL: return url.absoluteString
        default:
            replaced.append(path + " (\(type(of: value)))")
            return String(describing: value)
        }
    }

    private static func finite(_ number: Double, _ path: String, _ replaced: inout [String]) -> Any {
        if number.isFinite { return number }
        replaced.append(path + " (\(number))")
        return NSNull()
    }

    /// Registers `maplibre` with the page's element registry: loads MapLibre GL JS once, makes a
    /// map per element that the app's gestures move (the map itself takes no input), applies
    /// each state, and reports back.
    static let pageScript = """
    (() => {
      const B = 'https://cdn.jsdelivr.net/npm/maplibre-gl@5.24.1/dist/maplibre-gl.';
      let ready;
      const load = () => ready || (ready = new Promise((ok, fail) => {
        if (window.maplibregl) return ok();
        const css = document.createElement('link');
        css.rel = 'stylesheet'; css.href = B + 'css'; css.crossOrigin = 'anonymous';
        css.integrity = 'sha384-uTttxo/aOKbdE5RlD/SPzSDoDmNvGlUYPjONi2MN/b7c9HPSvW07OIuyP7uL6jxK';
        document.head.appendChild(css);
        const s = document.createElement('script');
        s.src = B + 'js'; s.crossOrigin = 'anonymous';
        s.integrity = 'sha384-nXMl9YiLoSG5KBPTFgvxVuIqQQcqIvo0bFrvoEaGJC6r7IibIzF1S36Zbf/sKBtL';
        s.onload = () => ok(); s.onerror = () => { ready = null; fail(new Error('MapLibre GL JS did not load')); };
        document.head.appendChild(s);
      }));
      const parse = (t) => { const i = t.indexOf('\\n'); return { c: JSON.parse(i < 0 ? t : t.slice(0, i)), s: i < 0 ? null : JSON.parse(t.slice(i + 1)) }; };
      // The app's style images join when the style asks for one; a changed image is dropped and
      // asked for again.
      const images = (el, map, given) => {
        for (const name of Object.keys(el.__images || {})) if (map.hasImage(name)) map.removeImage(name);
        el.__images = given || {};
      };
      const missing = (el, map, name) => {
        const entry = (el.__images || {})[name];
        if (!entry || map.hasImage(name)) return;
        const img = new Image();
        img.onload = () => { if (!map.hasImage(name)) map.addImage(name, img, { pixelRatio: entry.pixelRatio || 1 }); };
        img.src = entry.url;
      };
      const styled = (el, c) => el.__send(JSON.stringify({ event: 'styled', revision: c.styleRevision }));
      // With -MLNDebugCustomLayers YES the page says what it did with each state (StyleModel.swift).
      const debug = (el, ...words) => { const c = el.__debugCamera; if (c && c.debug) console.log('MapLibre page:', ...words); };
      const view = (c) => ({ center: c.center, zoom: c.zoom, bearing: c.bearing, pitch: c.pitch });
      // Custom layers (MetalBackend.swift): GL JS asks the app to draw each while it draws its
      // frame, with its projection in world pixels as Native's is, and replays the frame the app
      // recorded on the map's own context.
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
      const custom = (el, id) => ({ id, type: 'custom', renderingMode: '2d',
        render(gl, a) {
          const map = el.__map;
          if (!map || !el.__ask) return;
          // A run's pixel check leaves one layer's draws out to compare (the page re-adds custom
          // layers with each restyle, so their visibility doesn't stay set).
          if (el.__metalSkip === id) return;
          const m = (a && (a.modelViewProjectionMatrix || (a.defaultProjectionData && a.defaultProjectionData.mainMatrix))) || a;
          const ws = 512 * Math.pow(2, map.getZoom()), n = Array.from(m);
          // Native's matrix takes world pixels: GL JS's takes Mercator units (0 to 1), which the
          // map's centre shows, projecting to the middle of the screen.
          const mc = maplibregl.MercatorCoordinate.fromLngLat(map.getCenter());
          const cw = n[3] * mc.x + n[7] * mc.y + n[15], cx = (n[0] * mc.x + n[4] * mc.y + n[12]) / cw;
          el.__metalCentre = cx;
          if (Math.abs(cx) < 0.5) for (let i = 0; i < 4; i++) { n[i] /= ws; n[4 + i] /= ws; }
          // GL's clip depth (-w to w) as Metal's (0 to w), kept to the middle half (w/4 to 3w/4).
          // GL JS puts the map's plane at its far plane: the 2D layers' points came out with a
          // depth a few millionths of w from it, which rounding to 32-bit floats pushed past it,
          // and the GPU clipped the whole layer (OscarWeather's radar drew nothing).
          for (let c = 0; c < 4; c++) n[c * 4 + 2] = 0.25 * n[c * 4 + 2] + 0.5 * n[c * 4 + 3];
          const fresh = el.__context !== gl;
          if (fresh) { el.__context = gl; el.__gl = { programs: {}, textures: {}, buffers: {}, samplers: {}, scratch: [] }; }
          const c = map.getCenter(), cv = map.getCanvas();
          const text = el.__ask(JSON.stringify({ event: 'draw', layer: id, ctx: el.__ctx, fresh, matrix: n, zoom: map.getZoom(),
            bearing: map.getBearing(), pitch: map.getPitch(), lat: c.lat, lng: c.lng, fov: (a && a.fov) || 0.6435011087932844,
            w: cv.clientWidth, h: cv.clientHeight, pw: gl.drawingBufferWidth, ph: gl.drawingBufferHeight }));
          el.__metalFrames = (el.__metalFrames || 0) + 1; el.__metalLast = text ? text.length : 0; el.__metalMatrix = n;
          if (text) {
            try {
              const f = JSON.parse(text);
              // For a run that asks why a layer shows nothing: what its last frame held.
              if (el.__debugCamera && el.__debugCamera.debug) el.__metalSummary = { draws: f.draws.length, programs: f.programs.length,
                textures: f.textures.map((t) => t.f + ' ' + t.w + 'x' + t.h), buffers: f.buffers.length,
                prims: f.draws.map((d) => d.prim + ':' + d.count + 'x' + d.inst + (d.blend ? ' blend' : '') + (d.depth ? ' depth ' + d.depth.join('/') : '') + ' tex ' + d.tex.length + ' uni ' + d.uni.length),
                draw: f.draws.slice(0, 2).map((d) => ({ mask: d.mask, blend: d.blend || null, vp: d.vp || null, sc: d.sc || null, cull: d.cull,
                  uni: d.uni.map((u) => u.s + ' ' + u.n + ' ' + u.t + ' ' + JSON.stringify(u.v).slice(0, 120)),
                  data: d.data.map((b) => b.s + ' ' + b.u + (b.b !== undefined ? ' buffer ' + b.b : ' bytes ' + (b.d || '').length) + ' at ' + b.off),
                  tex: d.tex.map((t) => t.s + ' ' + t.u + ' #' + t.t + ' ' + t.p.join('/')) })),
                passed: el.__gl && el.__gl.passed, textureStats: el.__gl && el.__gl.texStats };
              el.__gl.debug = !!(el.__debugCamera && el.__debugCamera.debug);
              replay(gl, el.__gl, f);
            } catch (e) { console.warn('Metal layer:', e); }
          }
        } });
      // Custom layers join once the style has loaded, beneath the style layer each goes under.
      // The style's own layers are in once its JSON is applied: `isStyleLoaded()` also waits for
      // every source's tiles and image, which never all settle on a map that changes its style
      // several times a second (OscarWeather's pulsing location dot), so the layers never joined.
      const applied = (map) => !!(map.style && (map.style._loaded || map.isStyleLoaded()));
      const customs = (el, map) => {
        if (!applied(map)) {
          if (!el.__customWait) { el.__customWait = true; map.once('styledata', () => { el.__customWait = false; customs(el, map); }); }
          return;
        }
        const want = el.__custom || [];
        debug(el, 'custom layers join', JSON.stringify(want.map((w) => w.id)), 'style layers', (map.getStyle().layers || []).length);
        for (const id of el.__customHave || []) if (map.getLayer(id)) map.removeLayer(id);
        for (const w of want) {
          if (map.getLayer(w.id)) map.removeLayer(w.id);
          map.addLayer(custom(el, w.id), w.before && map.getLayer(w.before) ? w.before : undefined);
        }
        el.__customHave = want.map((w) => w.id);
      };
      window.__swiftuiwebElements.modules.maplibre = {
        mount(el, t, send, ask) {
          el.__send = send; el.__ask = ask; el.__state = t; el.__ctx = 'map' + Math.random().toString(36).slice(2);
          load().then(() => {
            if (!el.isConnected || el.__map) return;
            const { c, s } = parse(el.__state);
            el.__debugCamera = c;
            debug(el, 'mount: revision', c.styleRevision, s ? 'with its style, custom ' + JSON.stringify((s.custom || []).map((w) => w.id)) : 'without a style, asks for it');
            const map = new maplibregl.Map(Object.assign({ container: el, interactive: false,
              style: s ? s.style : { version: 8, sources: {}, layers: [] } }, view(c)));
            el.__map = map;
            el.__images = s ? s.images : {};
            el.__custom = s ? (s.custom || []) : []; el.__repaint = c.repaint;
            customs(el, map);
            // A restyle GL JS can't apply as a diff reloads the whole style when it has loaded,
            // later than the update that asked for it, and that drops the custom layers: they
            // join again whenever the style has changed and one is missing.
            map.on('styledata', () => {
              if (applied(map) && (el.__custom || []).some((w) => !map.getLayer(w.id))) customs(el, map);
            });
            map.on('styleimagemissing', (e) => missing(el, map, e.id));
            if (s) styled(el, c); else send('{"event":"restyle"}');
            map.on('idle', () => send('{"event":"idle"}'));
            map.on('error', (e) => send(JSON.stringify({ event: 'error', message: String((e && e.error && e.error.message) || 'error') })));
            el.__resize = new ResizeObserver(() => map.resize());
            el.__resize.observe(el);
          }, (e) => send(JSON.stringify({ event: 'error', message: String(e.message) })));
        },
        update(el, t) {
          el.__state = t;
          const map = el.__map;
          if (!map) return;
          const { c, s } = parse(t);
          el.__debugCamera = c;
          if (s) debug(el, 'update: revision', c.styleRevision, 'with its style, custom', JSON.stringify((s.custom || []).map((w) => w.id)));
          if (s) {
            images(el, map, s.images);
            if (applied(map)) {
              map.setStyle(s.style);
            } else {
              // A style still loading starts again from nothing under a new one, so an app that
              // restyles every few milliseconds (OscarWeather) kept the map from ever loading
              // one: the newest style waits for the load instead.
              const waiting = !!el.__pendingStyle;
              el.__pendingStyle = s.style;
              if (!waiting) map.once('style.load', () => {
                const pending = el.__pendingStyle;
                el.__pendingStyle = null;
                if (pending) map.setStyle(pending);
                customs(el, map);
              });
            }
            styled(el, c); el.__custom = s.custom || []; customs(el, map);
          }
          map.jumpTo(view(c));
          if (c.repaint !== el.__repaint) { el.__repaint = c.repaint; map.triggerRepaint(); }
        },
        unmount(el) {
          if (el.__resize) el.__resize.disconnect();
          if (el.__map) el.__map.remove();
          el.__map = null;
        }
      };
    })();
    """
}

// MARK: Gestures

extension MLNMapView {
    /// Panning, pinching, rotating and double-tapping move the camera, as on iOS; the page's map
    /// follows the camera.
    func addGestures() {
        var lastPan = CGPoint.zero
        let pan = UIPanGestureRecognizer { [weak self] recognizer in
            guard let self, self.isScrollEnabled, let pan = recognizer as? UIPanGestureRecognizer else { return }
            let translation = pan.translation(in: self)
            if pan.state == .began { lastPan = .zero }
            let delta = CGPoint(x: translation.x - lastPan.x, y: translation.y - lastPan.y)
            lastPan = translation
            self.pan(by: delta)
        }
        addGestureRecognizer(pan)
        var startZoom = 0.0
        let pinch = UIPinchGestureRecognizer { [weak self] recognizer in
            guard let self, self.isZoomEnabled, let pinch = recognizer as? UIPinchGestureRecognizer, pinch.scale > 0 else { return }
            if pinch.state == .began { startZoom = self.zoom }
            self.move(cameraCenter: self.cameraCenter, zoom: startZoom + log2(Double(pinch.scale)), heading: self.heading, pitch: self.tilt,
                      animated: false, reason: .gesturePinch)
        }
        addGestureRecognizer(pinch)
        var startHeading = 0.0
        let rotate = UIRotationGestureRecognizer { [weak self] recognizer in
            guard let self, self.isRotateEnabled, let rotate = recognizer as? UIRotationGestureRecognizer else { return }
            if rotate.state == .began { startHeading = self.heading }
            self.move(cameraCenter: self.cameraCenter, zoom: self.zoom, heading: startHeading - Double(rotate.rotation) * 180 / .pi, pitch: self.tilt,
                      animated: false, reason: .gestureRotate)
        }
        addGestureRecognizer(rotate)
        let doubleTap = UITapGestureRecognizer { [weak self] recognizer in
            guard let self, self.isZoomEnabled, recognizer.state == .ended else { return }
            self.zoomIn(around: recognizer.location(in: self))
        }
        doubleTap.numberOfTapsRequired = 2
        addGestureRecognizer(doubleTap)
    }

    /// Moves the map with the finger: the point under it stays under it.
    package func pan(by delta: CGPoint) {
        let middle = CGPoint(x: bounds.midX - delta.x, y: bounds.midY - delta.y)
        move(cameraCenter: convert(middle, toCoordinateFrom: self), zoom: zoom, heading: heading, pitch: tilt, animated: false, reason: .gesturePan)
    }

    /// Zooms in a level around `point`, which stays where it is: the point goes to the middle
    /// at the new zoom, then the map moves it back by its distance from the middle.
    package func zoomIn(around point: CGPoint) {
        let anchor = convert(point, toCoordinateFrom: self)
        let target = min(zoom + 1, maximumZoomLevel)
        move(cameraCenter: anchor, zoom: target, heading: heading, pitch: tilt, animated: false, reason: .gestureZoomIn)
        let centre = convert(CGPoint(x: 2 * bounds.midX - point.x, y: 2 * bounds.midY - point.y), toCoordinateFrom: self)
        move(cameraCenter: centre, zoom: target, heading: heading, pitch: tilt, animated: false, reason: .gestureZoomIn)
    }
}
