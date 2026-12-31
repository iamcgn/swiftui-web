// The four painters over recorded frames: pictures and times. Needs painter-gpu.js and the
// shipped scripts (window.__shipped = { painter2d, painterGL }, see build-page.mjs). Used by the
// page (page.html) and by compare.mjs.
(function () {
  'use strict';
  const D = window.SwiftUIWebDeferred;
  const NAMES = { canvas2d: 'Canvas2D (today)', webgl: 'WebGL (today)', webgl2: 'WebGL, new painter', webgpu: 'WebGPU, new painter' };
  let assets = {};
  // Image files come from the recordings: every painter loads them through this.
  const srcOf = Object.getOwnPropertyDescriptor(HTMLImageElement.prototype, 'src');
  Object.defineProperty(HTMLImageElement.prototype, 'src', { configurable: true, get() { return srcOf.get.call(this); }, set(v) { srcOf.set.call(this, assets[v] || v); } });
  const run = source => { const s = document.createElement('script'); s.textContent = source; document.head.appendChild(s); s.remove(); };
  const canvas = host => { const c = document.createElement('canvas'); c.style.cssText = 'position:absolute;left:0;top:0;width:100%;height:100%;visibility:hidden'; host.appendChild(c); return c; };
  const probe = document.createElement('canvas'); probe.width = probe.height = 1;
  const pctx = probe.getContext('2d', { willReadFrequently: true });
  // Waits until a canvas's pixels exist, the same way for all four: one pixel of it is copied and read.
  function settle(c) { pctx.drawImage(c, 0, 0, 1, 1, 0, 0, 1, 1); return pctx.getImageData(0, 0, 1, 1).data[3]; }
  const frontend = () => {
    const images = new Map();
    return D.createFrontend({
      makeCanvas: (w, h) => new OffscreenCanvas(w, h),
      makeImage: f => { let i = images.get(f); if (!i) { i = new Image(); i.src = f; images.set(f, i); } return i; },
      imageReady: i => i.complete && i.naturalWidth > 0,
    });
  };
  async function create(host, wanted, options) {
    options = options || {};
    const painters = {}, notes = {};
    const size = (c, f) => { const W = Math.max(1, Math.round(f.w * f.dpr)), H = Math.max(1, Math.round(f.h * f.dpr)); if (c.width !== W) c.width = W; if (c.height !== H) c.height = H; };
    delete window.__swiftuiweb;
    run(window.__shipped.painter2d);
    const bridge = window.__swiftuiweb, paint2d = bridge.paint;
    if (wanted.includes('canvas2d')) {
      const c = canvas(host), ctx = c.getContext('2d');
      painters.canvas2d = { canvas: c, paint: f => { size(c, f); paint2d.call(bridge, ctx, f.buf, f.strings, f.dpr, f.w, f.h, f.bitmaps); }, pending: () => bridge.pendingImages() };
    }
    if (wanted.includes('webgl')) {
      window.__swiftuiwebGLConfig = { mode: 'overlay' };
      delete window.__swiftuiwebGL;
      run(window.__shipped.painterGL);
      const box = document.createElement('div'); box.style.cssText = 'position:absolute;inset:0;visibility:hidden'; host.appendChild(box);
      const c = canvas(box), ctx = c.getContext('2d'), wrapped = window.__swiftuiweb;
      painters.webgl = { get canvas() { return c.nextElementSibling || c; }, shown: box, paint: f => { size(c, f); wrapped.paint(ctx, f.buf, f.strings, f.dpr, f.w, f.h, f.bitmaps); const g = c.nextElementSibling; if (g) { g.style.width = '100%'; g.style.height = '100%'; } }, pending: () => wrapped.pendingImages(), get stats() { return window.__swiftuiwebGL.stats; } };
      notes.webgl = () => ({ renderer: window.__swiftuiwebGL.renderer, fallbacks: window.__swiftuiwebGL.fallbacks, errors: window.__swiftuiwebGL.errors.slice(0, 3) });
    }
    if (wanted.includes('webgl2')) {
      const c = canvas(host);
      const gl = c.getContext('webgl2', { alpha: true, premultipliedAlpha: true, antialias: false, depth: false, stencil: false, powerPreference: 'high-performance' });
      if (gl) { const front = frontend(), back = D.webglBackend(gl); painters.webgl2 = deferred(c, front, frame => back.run(frame)); }
      else notes.webgl2 = () => 'no WebGL2';
    }
    if (wanted.includes('webgpu')) {
      const adapter = navigator.gpu && await navigator.gpu.requestAdapter({ powerPreference: 'high-performance' });
      if (adapter) {
        const device = await adapter.requestDevice();
        const errors = [], make = device.createShaderModule.bind(device);
        device.createShaderModule = d => { const m = make(d); if (m.getCompilationInfo) m.getCompilationInfo().then(i => i.messages.forEach(x => x.type === 'error' && errors.length < 5 && errors.push(`wgsl ${x.lineNum}: ${x.message}`))).catch(() => {}); return m; };
        device.lost.then(l => { if (l.reason !== 'destroyed') { errors.push('device lost: ' + l.reason + ' ' + l.message); if (painters.webgpu) painters.webgpu.dead = true; } }).catch(() => {});
        device.addEventListener('uncapturederror', e => { if (errors.length < 5) errors.push(String(e.error.message).slice(0, 300)); });
        const c = canvas(host), ctx = c.getContext('webgpu'), format = navigator.gpu.getPreferredCanvasFormat();
        ctx.configure({ device, format, alphaMode: 'premultiplied' });
        const front = frontend(), back = D.webgpuBackend(device, Object.assign({ format }, options.webgpu));
        painters.webgpu = deferred(c, front, frame => back.run(frame, ctx.getCurrentTexture().createView()));
        // The frame's pixels over white, read from a texture (a headless browser's canvas can read back blank).
        painters.webgpu.read = async f => {
          const frame = front.build(f.buf, f.strings, f.dpr, f.w, f.h, f.bitmaps), { W, H } = frame, bpr = Math.ceil(W * 4 / 256) * 256;
          painters.webgpu.stats = frame.stats;
          const t = device.createTexture({ size: [W, H], format, usage: GPUTextureUsage.COPY_SRC | GPUTextureUsage.RENDER_ATTACHMENT }), b = device.createBuffer({ size: bpr * H, usage: GPUBufferUsage.MAP_READ | GPUBufferUsage.COPY_DST });
          back.run(frame, t.createView());
          const enc = device.createCommandEncoder(); enc.copyTextureToBuffer({ texture: t }, { buffer: b, bytesPerRow: bpr }, [W, H]); device.queue.submit([enc.finish()]);
          await b.mapAsync(GPUMapMode.READ);
          const src = new Uint8Array(b.getMappedRange()), o = new Uint8ClampedArray(W * H * 4), r = format[0] === 'b' ? 2 : 0;
          for (let y = 0, k = 0; y < H; y++) for (let q = y * bpr, e = q + W * 4; q < e; q += 4, k += 4) { const w = 255 - src[q + 3]; o[k] = src[q + r] + w; o[k + 1] = src[q + 1] + w; o[k + 2] = src[q + 2 - r] + w; o[k + 3] = 255; }
          b.destroy(); t.destroy();
          const c = document.createElement('canvas'); c.width = W; c.height = H; c.getContext('2d').putImageData(new ImageData(o, W, H), 0, 0);
          return { canvas: c, data: o };
        };
        painters.webgpu.end = () => { ctx.unconfigure(); device.destroy(); };
        painters.webgpu.finished = () => device.queue.onSubmittedWorkDone();
        const i = adapter.info || {};
        notes.webgpu = () => ({ vendor: i.vendor, architecture: i.architecture, description: i.description, errors });
      } else notes.webgpu = () => navigator.gpu ? 'no WebGPU adapter' : 'no WebGPU in this browser';
    }
    function deferred(c, front, go) {
      const p = { canvas: c, build: 0, paint: f => { size(c, f); const frame = front.build(f.buf, f.strings, f.dpr, f.w, f.h, f.bitmaps); p.stats = frame.stats; go(frame); }, buildOnly: f => front.build(f.buf, f.strings, f.dpr, f.w, f.h, f.bitmaps), pending: () => 0 };
      return p;
    }
    // Whether a painter still draws by itself: a lost context or a fall back to Canvas2D is no result.
    const trouble = name => {
      const p = painters[name];
      if (p.dead) return 'the GPU device was lost';
      if (name.startsWith('webgl')) { const gl = p.canvas.getContext('webgl2'); if (!gl || gl.isContextLost()) return 'the WebGL context was lost'; }
      if (name === 'webgl' && window.__swiftuiwebGL.fallbacks) return 'fell back to Canvas2D: ' + String(window.__swiftuiwebGL.errors[0]).slice(0, 120);
      return null;
    };
    const end = () => {
      for (const [name, p] of Object.entries(painters)) try { if (p.end) p.end(); if (name.startsWith('webgl')) { const gl = p.canvas.getContext('webgl2'), x = gl && gl.getExtension('WEBGL_lose_context'); if (x) x.loseContext(); } p.canvas.width = p.canvas.height = 1; } catch (e) { /* gone already */ }
      host.replaceChildren();
    };
    return { painters, trouble, end, notes: () => Object.fromEntries(Object.entries(notes).map(([k, v]) => [k, v()])) };
  }
  function show(set, name) { for (const [k, p] of Object.entries(set.painters)) (p.shown || p.canvas).style.visibility = k === name ? 'visible' : 'hidden'; }
  const decode64 = s => { const b = atob(s), u = new Uint8Array(b.length); for (let i = 0; i < b.length; i++) u[i] = b.charCodeAt(i); return u; };
  const decode = f => ({ buf: typeof f.buf === 'string' ? new Float64Array(decode64(f.buf).buffer) : Float64Array.from(f.buf), strings: f.strings, dpr: f.dpr, w: f.w, h: f.h, bitmaps: (f.bitmaps || []).map(b => b && { width: b.width, height: b.height, pixels: new Uint8ClampedArray(decode64(b.pixels).buffer) }) });
  const frame = () => new Promise(r => requestAnimationFrame(r));
  const wait = ms => new Promise(r => setTimeout(r, ms));
  // Draws until the images a frame needs have loaded.
  async function warm(p, f) { for (let k = 0; k < 40; k++) { p.paint(f); settle(p.canvas); await wait(k < 3 ? 20 : 50); if (k >= 3 && !p.pending()) break; } p.paint(f); settle(p.canvas); }
  const median = xs => { const s = xs.slice().sort((a, b) => a - b); return s[Math.floor(s.length / 2)]; };

  // How to wait for a painter: its canvas read back, or, where a WebGPU canvas reads back blank
  // though the frame is opaque there, the queue's own word.
  const blankReads = p => { if (!p.finished) return false; pctx.clearRect(0, 0, 1, 1); pctx.drawImage(p.canvas, 0, 0, p.canvas.width, p.canvas.height, 0, 0, 1, 1); return pctx.getImageData(0, 0, 1, 1).data[3] === 0; };
  // One still screen: `total` is a frame from its display list to finished pixels, `script` the
  // part the page's own thread is held for. Batches, since some browsers' clocks tick in whole ms.
  async function still(set, name, f, budget) {
    const p = set.painters[name];
    show(set, name); await frame();
    await warm(p, f);
    p.paint(f); const queueWait = blankReads(p);
    let n = 4;
    const batch = async k => { let script = 0; const t0 = performance.now(); for (let i = 0; i < k; i++) { const a = performance.now(); p.paint(f); script += performance.now() - a; if (queueWait) await p.finished(); else settle(p.canvas); } return { total: (performance.now() - t0) / k, script: script / k }; };
    const first = await batch(n); n = Math.max(4, Math.min(200, Math.round((budget || 120) / Math.max(first.total, 0.1))));
    const totals = [], scripts = [];
    for (let b = 0; b < 7; b++) { const r = await batch(n); totals.push(r.total); scripts.push(r.script); await frame(); }
    const r = { total: median(totals), script: median(scripts), n: n * 7, stats: p.stats, queueWait };
    // Frames sent one after another and waited for once: what the painter can sustain, without the
    // read-back's own cost. Not for Canvas2D, which may drop a frame that the next one covers.
    if (name !== 'canvas2d') {
      const k = 12, ks = [];   // few enough that no GPU's queue fills up
      for (let b = 0; b < 12; b++) { const t0 = performance.now(); for (let i = 0; i < k; i++) p.paint(f); if (p.finished) await p.finished(); else settle(p.canvas); ks.push((performance.now() - t0) / k); await frame(); }
      r.sustained = median(ks);
    }
    return r;
  }
  // A recorded scroll, a new frame at each display refresh: how long the thread is held, and how
  // often the screen misses a refresh.
  async function live(set, name, frames, rounds) {
    const p = set.painters[name];
    show(set, name); await warm(p, frames[0]);
    const gaps = [], script = []; let last = 0;
    const order = frames.concat(frames.slice().reverse());
    for (let r = 0; r < (rounds || 2); r++) for (const f of order) {
      const t = await frame();
      if (last) gaps.push(t - last); last = t;
      const a = performance.now(); p.paint(f); script.push(performance.now() - a);
    }
    const refresh = median(gaps.slice().sort((a, b) => a - b).slice(0, Math.ceil(gaps.length / 2)));
    const mean = xs => xs.reduce((a, b) => a + b, 0) / xs.length;
    return { script: mean(script), worst: Math.max(...script), refresh, gap: mean(gaps), late: gaps.filter(g => g > refresh * 1.5).length, frames: gaps.length };
  }
  function pixels(c, W, H) {
    const t = document.createElement('canvas'); t.width = W; t.height = H;
    const x = t.getContext('2d', { willReadFrequently: true }); x.fillStyle = '#fff'; x.fillRect(0, 0, W, H); x.drawImage(c, 0, 0);
    return { canvas: t, data: x.getImageData(0, 0, W, H).data };
  }
  // Tier B's test: the share of pixels with a channel more than 32 away.
  function differing(a, b) { let n = 0; for (let i = 0; i < a.length; i += 4) if (Math.abs(a[i] - b[i]) > 32 || Math.abs(a[i + 1] - b[i + 1]) > 32 || Math.abs(a[i + 2] - b[i + 2]) > 32) n++; return n / (a.length / 4); }
  window.PainterBench = { NAMES, create, show, decode, still, live, warm, pixels, differing, settle, setAssets(a) { assets = Object.assign(assets, a); }, wait };
})();
