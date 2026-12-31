(() => {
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
          t.levels.forEach((d, l) => gl.texImage2D(gl.TEXTURE_2D, l, fm[0], Math.max(1, t.w >> l), Math.max(1, t.h >> l), 0, fm[1], fm[2], typed(gl, bytes(d), fm[2])));
          gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_BASE_LEVEL, 0); gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAX_LEVEL, t.levels.length - 1);
        }
        for (const b of f.buffers) {
          const old = st.buffers[b.id];
          if (old && old.tex) gl.deleteTexture(old.tex);
          if (old && old.ebo) gl.deleteBuffer(old.ebo);
          st.buffers[b.id] = { bytes: bytes(b.d) };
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
          } else gl.drawArraysInstanced(d.prim, d.first, d.count, d.inst);
          st.drawn = (st.drawn || 0) + 1; st.units = unit; st.error = gl.getError();
          for (let i = 0; i < unit; i++) gl.bindSampler(i, null);
        }
        gl.bindVertexArray(null); gl.useProgram(null); gl.activeTexture(gl.TEXTURE0); gl.disable(gl.SCISSOR_TEST);
        gl.colorMask(true, true, true, true);
      };
      
globalThis.__swiftuiwebMetalGL = replay;
})();
