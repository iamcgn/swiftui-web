// The element beneath the app's canvas that an MTKView or a CAMetalLayer draws in: it keeps the
// canvas at the view's size in pixels and, for a view, asks the app for a frame as the display
// refreshes, holding back while three frames are still on the GPU.
(() => {
  const M = globalThis.__swiftuiwebMetal;
  const start = (el) => {
    const v = el.__metal; let last = -1e9;
    const size = () => {
      const s = v.state, dpr = s.scale || devicePixelRatio || 1;
      return s.auto ? [Math.max(1, Math.round(el.clientWidth * dpr)), Math.max(1, Math.round(el.clientHeight * dpr))] : [Math.max(1, s.w), Math.max(1, s.h)];
    };
    v.fit = () => { const [w, h] = size(), c = v.canvas; if (c.width !== w || c.height !== h) { c.width = w; c.height = h; } if (v.texture) { v.texture.width = w; v.texture.height = h; } return [w, h]; };
    v.step = (now) => {
      const [w, h] = v.fit(), a = performance.now(), answer = v.ask(`draw ${w} ${h} ${now / 1000}`);
      if (answer && v.replay) v.replay(answer);
      v.frames++; v.spent += performance.now() - a;
    };
    const tick = (now) => {
      if (!el.isConnected || v.stopped) return;
      v.request = requestAnimationFrame(tick);
      const s = v.state, wanted = v.turn !== s.turn;
      if (!s.view || (!wanted && (s.paused || s.demand))) return;
      if (M && M.inflight >= 3) { v.held++; return; }
      if (!wanted && s.fps < 60 && now - last < 1000 / s.fps - 2) return;
      if (!el.clientWidth && s.auto) return;
      last = now; v.turn = s.turn;
      v.step(now);
    };
    v.request = requestAnimationFrame(tick);
  };
  globalThis.__swiftuiwebElements.modules.metal = {
    mount(el, text, send, ask) {
      const state = JSON.parse(text), canvas = document.createElement('canvas');
      canvas.style.cssText = 'display:block;width:100%;height:100%';
      const v = el.__metal = { state, canvas, ask, turn: 0, frames: 0, held: 0, spent: 0, failed: (why) => M.message(el, 'The GPU stopped: ' + why) };
      el.append(canvas); globalThis.__swiftuiwebMetalView = v;
      canvas.width = Math.max(1, state.w); canvas.height = Math.max(1, state.h);
      if (state.gl) {
        // The WebGL2 device (decision 0031) draws through the page's replay, for comparing the two.
        const gl = canvas.getContext('webgl2', { alpha: !state.opaque, antialias: false }), replay = globalThis.__swiftuiwebMetalGL;
        if (gl && replay) { const st = { programs: {}, textures: {}, buffers: {}, samplers: {}, scratch: [] }; v.gl = gl; v.replay = (answer) => { const f = JSON.parse(answer); if (f.clear) { gl.disable(gl.SCISSOR_TEST); gl.colorMask(true, true, true, true); gl.clearColor(...f.clear); gl.clear(gl.COLOR_BUFFER_BIT); } replay(gl, st, f); }; }
      } else {
        v.texture = M.canvas(state.id, canvas, state.format, state.opaque, state.readable); M.views.add(v);
      }
      start(el); v.fit(); send('ready');
    },
    update(el, text) {
      const v = el.__metal; if (!v) return;
      const before = v.state; v.state = JSON.parse(text);
      if (M && v.texture && (before.format !== v.state.format || before.opaque !== v.state.opaque || before.readable !== v.state.readable)) v.texture = M.canvas(v.state.id, v.canvas, v.state.format, v.state.opaque, v.state.readable);
      if (!v.state.view) v.fit();
    },
    unmount(el) { const v = el.__metal; if (!v) return; v.stopped = true; cancelAnimationFrame(v.request); if (M) { M.views.delete(v); if (v.texture) M.release(1, v.state.id); } el.__metal = null; }
  };
})();
