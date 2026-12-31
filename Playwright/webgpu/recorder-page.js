// Runs in the page before the app (addInitScript): keeps the display lists the host hands its
// painter, so the same frames can be replayed by any painter, with no wasm (replay.html).
// Installed before PainterScript publishes `window.__swiftuiweb`, inside the WebGL painter's own
// wrapper, so it sees each frame Canvas2D paints (record with ?webgl=2d or on software WebGL).
(function () {
  if (window.__displayRecorder) return;
  const keep = { limit: 1, frames: [] };
  let main = null, value;
  const b64 = bytes => { let s = ''; for (let i = 0; i < bytes.length; i += 32768) s += String.fromCharCode.apply(null, bytes.subarray(i, i + 32768)); return btoa(s); };
  function hook(bridge) {
    if (!bridge || typeof bridge.paint !== 'function' || bridge.__recorded) return bridge;
    const paint = bridge.paint;
    bridge.__recorded = true;
    bridge.paint = function (ctx, buf, strings, dpr, w, h, bitmaps) {
      const canvas = ctx && ctx.canvas;
      if (!main && canvas instanceof HTMLCanvasElement && canvas.isConnected) main = canvas;
      if (canvas === main && main) {
        keep.frames.push({ buf: Float64Array.from(buf), strings: Array.from(strings), dpr, w, h,
          bitmaps: Array.from(bitmaps || []).map(b => b && { width: b.width, height: b.height, pixels: Uint8Array.from(b.pixels) }) });
        while (keep.frames.length > keep.limit) keep.frames.shift();
      }
      return paint.call(this, ctx, buf, strings, dpr, w, h, bitmaps);
    };
    return bridge;
  }
  Object.defineProperty(window, '__swiftuiweb', { configurable: true, enumerable: true, get() { return value; }, set(v) { value = hook(v); } });
  const images = new Map();
  async function dataURL(file) {
    if (images.has(file)) return images.get(file);
    let url = null;
    try {
      const base = (window.__swiftuiwebAssets && window.__swiftuiwebAssets.base) || '';
      const absolute = /^([a-z]+:)?\/\//i.test(file);
      const r = await fetch(absolute || file.startsWith('/') ? file : base + file);
      if (r.ok) url = 'data:' + (r.headers.get('content-type') || 'image/png').split(';')[0] + ';base64,' + b64(new Uint8Array(await r.arrayBuffer()));
    } catch (e) { url = null; }
    images.set(file, url);
    return url;
  }
  window.__displayRecorder = {
    limit(n) { keep.limit = n; keep.frames = keep.frames.slice(-n); },
    async take() {
      const frames = keep.frames.slice(), files = {};
      for (const f of frames) for (const s of f.strings) {
        if (s in files || s.length > 2000 || s.startsWith('data:') || !/\.(png|jpe?g|gif|svg|webp|avif|heic|pdf|ico)(\?|$)/i.test(s) || /\s/.test(s)) continue;
        const u = await dataURL(s); if (u) files[s] = u;
      }
      return { frames: frames.map(f => ({ buf: b64(new Uint8Array(f.buf.buffer)), strings: f.strings, dpr: f.dpr, w: f.w, h: f.h, bitmaps: f.bitmaps.map(b => b && { width: b.width, height: b.height, pixels: b64(b.pixels) }) })), files };
    },
  };
})();
