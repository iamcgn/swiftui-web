// An experimental WebGPU painter for DisplayListEncoder's flat format (Playwright/webgpu/README.md).
// It sits beside the shipped painters and changes nothing in them.
//
// One frontend turns a display list into a frame graph (one vertex buffer, one uniform buffer, a
// list of passes), and three backends run that graph: WebGPU, WebGL2 and a null one that draws
// nothing (its time is the JavaScript's own). The same graph on both APIs is what tells "WebGPU is
// faster" from "a deferred painter is faster".
//
// The geometry (flattening, strokes, stencil fills, rounded-rect distances, text atlas, ramps,
// blend formulas) is the shipped WebGL painter's (PainterGLScript.swift), so pictures can match.
// What differs from it:
//   - nothing is sent while the list is read: draws are recorded, neighbours with equal state are
//     merged, and vertices go up in one write;
//   - groups draw into targets cropped to what they painted, before their parent's pass begins, so
//     the parent's multisampled pass is not broken up unless something reads the destination
//     (blend modes, backdrop blur): on a tile GPU its samples never leave the tile;
//   - a full atlas opens another page instead of flushing.
// Not done here: the GLSL shader effects (decision 0030) need WGSL from the translator; a view
// with one draws without it, counted in stats.shaders.
(function (root) {
  'use strict';
  const MSAA = 4, STRIDE = 19, SLOT = 64;   // floats a vertex; floats a uniform slot (256 bytes)
  // ---- Text helpers (PainterGLScript).
  let tabularSlot = 0;
  const slotCache = new Map();
  function isDigit(ch) { return ch >= '0' && ch <= '9'; }
  function setFont(ctx, font) {
    const parts = font.split('|');
    ctx.font = parts[0];
    if (parts.length > 2 && parts[2][0] === 't') {
      let slot = slotCache.get(font);
      if (slot === undefined) { slot = ctx.measureText('0').width * Number(parts[2].slice(1)); slotCache.set(font, slot); }
      tabularSlot = slot;
    } else {
      tabularSlot = 0;
    }
    const spacing = parts.length > 1 ? Number(parts[1]) : 0;
    if ('letterSpacing' in ctx) { ctx.letterSpacing = spacing + 'px'; return 0; }
    return spacing;
  }
  function fillSpacedText(ctx, text, x, y, spacing) {
    if (!spacing && !tabularSlot) { ctx.fillText(text, x, y); return; }
    let cursor = x;
    const slot = tabularSlot;
    for (const ch of Array.from(text)) {
      const w = ctx.measureText(ch).width;
      if (slot && isDigit(ch)) { ctx.fillText(ch, cursor + (slot - w) / 2, y); cursor += slot + spacing; }
      else { ctx.fillText(ch, cursor, y); cursor += w + spacing; }
    }
  }

  // ---------------------------------------------------------------------------------------
  // The frontend: display list -> frame graph.
  function createFrontend(env) {
    const { makeCanvas, makeImage, imageReady } = env;
    const uid = (() => { let n = 0; return () => ++n; })();
    let verts = new Float32Array(STRIDE * 6 * 4096), count = 0;
    let uniforms = new Float32Array(SLOT * 64), slots = 0;
    let passes = [];
    let stats = {};
    let W = 0, H = 0;
    let layer = null; const layers = [];
    function slot() {
      if ((slots + 1) * SLOT > uniforms.length) { const b = new Float32Array(uniforms.length * 2); b.set(uniforms); uniforms = b; }
      uniforms.fill(0, slots * SLOT, (slots + 1) * SLOT);
      return slots++;
    }

    // --- Gradient ramps (pages of 256 rows).
    const RAMP_W = 1024, RAMP_H = 256;
    let rampPages = [], ramp = null, curRamp = null;
    function newRampPage() { ramp = { id: uid(), kind: 'ramp', w: RAMP_W, h: RAMP_H, data: new Uint8Array(RAMP_W * RAMP_H * 4), rows: new Map(), lo: RAMP_H, hi: -1, used: 0 }; rampPages.push(ramp); }
    function rampRow(stops) {
      let key = '';
      for (let k = 0; k < stops.length; k += 5) key += stops[k] + ',' + stops[k + 1] + ',' + stops[k + 2] + ',' + stops[k + 3] + ',' + stops[k + 4] + ';';
      if (!ramp) newRampPage();
      let row = ramp.rows.get(key);
      if (row !== undefined) { curRamp = ramp; return row; }
      if (ramp.rows.size >= RAMP_H) newRampPage();
      row = ramp.rows.size;
      ramp.rows.set(key, row);
      const rampData = ramp.data;
      const n = stops.length / 5;
      const base = row * RAMP_W * 4;
      for (let x = 0; x < RAMP_W; x++) {
        const t = x / (RAMP_W - 1);
        let r, g, b, a;
        if (n === 0) { r = g = b = a = 0; }
        else if (t <= stops[0]) { r = stops[1]; g = stops[2]; b = stops[3]; a = stops[4]; }
        else if (t >= stops[(n - 1) * 5]) { const k = (n - 1) * 5; r = stops[k + 1]; g = stops[k + 2]; b = stops[k + 3]; a = stops[k + 4]; }
        else {
          let k = 0;
          while (k < n - 1 && stops[(k + 1) * 5] <= t) k++;
          const s0 = k * 5, s1 = Math.min(n - 1, k + 1) * 5;
          const span = stops[s1] - stops[s0];
          const f = span > 0 ? (t - stops[s0]) / span : 1;
          r = stops[s0 + 1] + (stops[s1 + 1] - stops[s0 + 1]) * f;
          g = stops[s0 + 2] + (stops[s1 + 2] - stops[s0 + 2]) * f;
          b = stops[s0 + 3] + (stops[s1 + 3] - stops[s0 + 3]) * f;
          a = stops[s0 + 4] + (stops[s1 + 4] - stops[s0 + 4]) * f;
        }
        rampData[base + x * 4] = r; rampData[base + x * 4 + 1] = g; rampData[base + x * 4 + 2] = b; rampData[base + x * 4 + 3] = Math.round(a * 255);
      }
      ramp.lo = Math.min(ramp.lo, row); ramp.hi = Math.max(ramp.hi, row);
      curRamp = ramp;
      return row;
    }

    // --- Text atlas (pages; a full one opens the next, the oldest unused go at frame end).
    const ATLAS = 2048;
    const measureCtx = makeCanvas(4, 4).getContext('2d');
    measureCtx.textBaseline = 'alphabetic';
    const metricsCache = new Map();
    let atlasPages = [], atlas = null, curAtlas = null, frameNo = 0;
    function newAtlasPage() {
      const canvas = makeCanvas(ATLAS, ATLAS), ctx = canvas.getContext('2d', { willReadFrequently: true });
      ctx.textBaseline = 'alphabetic';
      atlas = { id: uid(), kind: 'atlas', w: ATLAS, h: ATLAS, canvas, ctx, entries: new Map(), shelves: [], top: 0, dirty: null, used: frameNo };
      atlasPages.push(atlas);
    }
    function forgetText() { metricsCache.clear(); slotCache.clear(); for (const p of atlasPages) p.dead = true; atlasPages = []; atlas = null; }
    function allocate(p, w, h) {
      if (w > ATLAS || h > ATLAS) return null;
      const sh = Math.ceil(h / 4) * 4;
      for (const s of p.shelves) if (s.h >= sh && s.h <= sh * 1.5 + 4 && s.x + w <= ATLAS) { const x = s.x; s.x += w + 1; return { x, y: s.y }; }
      if (p.top + sh > ATLAS) return null;
      const s = { y: p.top, h: sh, x: w + 1 };
      p.shelves.push(s); p.top += sh + 1;
      return { x: 0, y: s.y };
    }
    function textMetrics(font, text) {
      const key = font + '\u0000' + text;
      let m = metricsCache.get(key);
      if (m) return m;
      const spacing = setFont(measureCtx, font);
      const mt = measureCtx.measureText(text);
      const n = Array.from(text).length;
      let width = mt.width + spacing * n;
      if (tabularSlot) { width = 0; for (const ch of Array.from(text)) width += (isDigit(ch) ? tabularSlot : measureCtx.measureText(ch).width) + spacing; }
      m = { left: mt.actualBoundingBoxLeft || 0, right: Math.max(width, mt.actualBoundingBoxRight || 0), ascent: mt.actualBoundingBoxAscent || 0, descent: mt.actualBoundingBoxDescent || 0, size: parseFloat((font.match(/(\d+(?:\.\d+)?)px/) || [0, 12])[1]) };
      if (metricsCache.size > 20000) metricsCache.clear();
      metricsCache.set(key, m);
      return m;
    }
    function textEntry(text, font, fill, sx, sy, fx, fy) {
      const key = fill + '\u0000' + font + '\u0000' + text + '\u0000' + sx + ',' + sy + ',' + fx + ',' + fy;
      for (let k = atlasPages.length - 1; k >= 0; k--) { const e = atlasPages[k].entries.get(key); if (e) { curAtlas = atlasPages[k]; curAtlas.used = frameNo; return e; } }
      stats.atlasMisses++;
      const m = textMetrics(font, text);
      const pad = Math.ceil(Math.max(2, m.size * 0.25) * Math.max(sx, sy));
      const padL = Math.ceil(Math.max(0, m.left) * sx) + pad, padT = Math.ceil(Math.max(0, m.ascent) * sy) + pad;
      const w = padL + Math.ceil(m.right * sx + fx) + pad, h = padT + Math.ceil(Math.max(0, m.descent) * sy + fy) + pad;
      if (!atlas) newAtlasPage();
      let slot = allocate(atlas, w, h);
      if (!slot) { newAtlasPage(); slot = allocate(atlas, w, h); if (!slot) return null; }
      const actx = atlas.ctx;
      const e = { x: slot.x, y: slot.y, w, h, ox: padL, oy: padT };
      actx.save();
      actx.setTransform(1, 0, 0, 1, 0, 0);
      actx.beginPath(); actx.rect(slot.x, slot.y, w, h); actx.clip();
      actx.setTransform(sx, 0, 0, sy, slot.x + padL + fx, slot.y + padT + fy);
      actx.fillStyle = fill;
      const spacing = setFont(actx, font);
      fillSpacedText(actx, text, 0, 0, spacing);
      actx.restore();
      const d = atlas.dirty || (atlas.dirty = { x0: Infinity, y0: Infinity, x1: -Infinity, y1: -Infinity });
      d.x0 = Math.min(d.x0, slot.x); d.y0 = Math.min(d.y0, slot.y); d.x1 = Math.max(d.x1, slot.x + w); d.y1 = Math.max(d.y1, slot.y + h);
      atlas.entries.set(key, e);
      atlas.used = frameNo; curAtlas = atlas;
      return e;
    }

    // --- Images: a canvas of the image's pixels, uploaded once by the backend (mipmapped).
    const images = new Map();
    function image(file) {
      let e = images.get(file);
      if (!e) { e = { file, img: makeImage(file), svg: /\.svg(\?|$)/i.test(file) || file.startsWith('data:image/svg'), tex: null, sized: new Map() }; images.set(file, e); }
      return imageReady(e.img) ? e : null;
    }
    function imageTexture(e, dw, dh) {
      const nw = e.img.naturalWidth || e.img.width, nh = e.img.naturalHeight || e.img.height;
      if (!e.svg) {
        if (!e.tex) {
          const f = Math.min(1, 8192 / Math.max(nw, nh)), c = makeCanvas(Math.max(1, Math.round(nw * f)), Math.max(1, Math.round(nh * f)));
          c.getContext('2d').drawImage(e.img, 0, 0, c.width, c.height);
          e.tex = { id: uid(), kind: 'image', w: c.width, h: c.height, canvas: c, mips: true, nw, nh };
        }
        return e.tex;
      }
      const pw = Math.max(1, Math.min(4096, Math.round(dw))), ph = Math.max(1, Math.min(4096, Math.round(dh)));
      const key = pw + 'x' + ph;
      let t = e.sized.get(key);
      if (!t) {
        const c = makeCanvas(pw, ph);
        c.getContext('2d').drawImage(e.img, 0, 0, pw, ph);
        t = { id: uid(), kind: 'image', w: pw, h: ph, canvas: c, mips: false, nw: nw || pw, nh: nh || ph };
        if (e.sized.size > 16) { for (const v of e.sized.values()) v.dead = true; e.sized.clear(); }
        e.sized.set(key, t);
      }
      return t;
    }

    // --- Boxes (device pixels).
    function emptyBox() { return { x0: Infinity, y0: Infinity, x1: -Infinity, y1: -Infinity }; }
    function unionBox(b, x0, y0, x1, y1) { if (x0 < b.x0) b.x0 = x0; if (y0 < b.y0) b.y0 = y0; if (x1 > b.x1) b.x1 = x1; if (y1 > b.y1) b.y1 = y1; }
    function clampInts(b, W, H, pad) {
      const p = pad || 0;
      const x0 = Math.max(0, Math.floor(b.x0 - p)), y0 = Math.max(0, Math.floor(b.y0 - p));
      const x1 = Math.min(W, Math.ceil(b.x1 + p)), y1 = Math.min(H, Math.ceil(b.y1 + p));
      return x1 > x0 && y1 > y0 ? { x0, y0, x1, y1 } : null;
    }

    // --- Vertices and items.
    let cr = 0, cg = 0, cb = 0, ca = 0, p00 = 0, p01 = 0, p02 = 0, p03 = 0, p10 = 0, p11 = 0, p12 = 0, p13 = 0, kind = 0;
    function ensure(n) {
      if ((count + n) * STRIDE > verts.length) {
        const bigger = new Float32Array(Math.max(verts.length * 2, (count + n) * STRIDE));
        bigger.set(verts.subarray(0, count * STRIDE)); verts = bigger;
      }
    }
    function vert(x, y, tx, ty, lx, ly) {
      let o = count * STRIDE;
      verts[o++] = x; verts[o++] = y; verts[o++] = tx; verts[o++] = ty; verts[o++] = lx; verts[o++] = ly;
      verts[o++] = cr; verts[o++] = cg; verts[o++] = cb; verts[o++] = ca;
      verts[o++] = p00; verts[o++] = p01; verts[o++] = p02; verts[o++] = p03;
      verts[o++] = p10; verts[o++] = p11; verts[o++] = p12; verts[o++] = p13;
      verts[o] = kind;
      count++;
    }
    function setColor(r, g, b, a) { cr = r / 255 * a; cg = g / 255 * a; cb = b / 255 * a; ca = a; }
    // Records the vertices since `start` as a draw: merged into the last one when every piece of
    // state is equal (a texture a draw does not read, null, is equal to any).
    function commit(start, pipe, ref, tex, nearest) {
      const n = count - start;
      if (!n) return;
      const sc = layer.state.scissor;
      if (sc && (sc.x1 <= sc.x0 || sc.y1 <= sc.y0)) { count = start; return; }
      const k = kind;
      const at = k === 6 || k === 7 ? curAtlas : null, rp = k === 4 || k === 5 || k === 7 ? curRamp : null;
      if (rp) rp.used = frameNo;
      const L = layer.items, last = L.length ? L[L.length - 1] : null;
      if (last && last.pipe === pipe && last.ref === ref && last.first + last.count === start
        && (last.sc === sc || (last.sc && sc && last.sc.x0 === sc.x0 && last.sc.y0 === sc.y0 && last.sc.x1 === sc.x1 && last.sc.y1 === sc.y1))
        && (!tex || !last.tex || (last.tex === tex && last.nearest === nearest)) && (!at || !last.atlas || last.atlas === at) && (!rp || !last.ramp || last.ramp === rp)) {
        last.count += n;
        if (tex && !last.tex) { last.tex = tex; last.nearest = nearest; }
        if (at) last.atlas = at;
        if (rp) last.ramp = rp;
        return;
      }
      L.push({ comp: false, pipe, ref, sc, first: start, count: n, tex: tex || null, nearest: !!nearest, atlas: at, ramp: rp });
      stats.draws++;
    }
    function normal(start, tex, nearest) { commit(start, 'normal', layer.state.clip << 4, tex, nearest); }
    function setColor(r, g, b, a) { cr = r / 255 * a; cg = g / 255 * a; cb = b / 255 * a; ca = a; }

    // --- Transform helpers.
    function dev(m, x, y) { return [m[0] * x + m[2] * y + m[4], m[1] * x + m[3] * y + m[5]]; }
    function axisAligned(m) { return Math.abs(m[1]) < 1e-9 && Math.abs(m[2]) < 1e-9; }
    function scaleOf(m) { return Math.max(Math.hypot(m[0], m[1]), Math.hypot(m[2], m[3])) || 1; }
    function inverse(m) {
      const det = m[0] * m[3] - m[1] * m[2];
      if (Math.abs(det) < 1e-12) return null;
      const a = m[3] / det, b = -m[1] / det, c = -m[2] / det, d = m[0] / det;
      return [a, b, c, d, -(a * m[4] + c * m[5]), -(b * m[4] + d * m[5])];
    }
    function deviceRectBox(m, x, y, w, h) {
      const b = emptyBox();
      for (const [px, py] of [[x, y], [x + w, y], [x, y + h], [x + w, y + h]]) { const [dx, dy] = dev(m, px, py); unionBox(b, dx, dy, dx, dy); }
      return b;
    }

    // --- Paths: read and flattened in user space into contours ({pts, closed}).
    let contours = [];
    const pathBox = emptyBox();   // user space, points and control points
    function flattenQuad(out, x0, y0, cx, cy, x1, y1, tol) {
      const dd = Math.hypot(x0 - 2 * cx + x1, y0 - 2 * cy + y1);
      const n = Math.max(1, Math.min(256, Math.ceil(Math.sqrt(dd / (4 * tol)))));
      for (let k = 1; k <= n; k++) {
        const t = k / n, u = 1 - t;
        out.push(u * u * x0 + 2 * u * t * cx + t * t * x1, u * u * y0 + 2 * u * t * cy + t * t * y1);
      }
    }
    function flattenCubic(out, x0, y0, c1x, c1y, c2x, c2y, x1, y1, tol) {
      const dd = Math.max(Math.hypot(x0 - 2 * c1x + c2x, y0 - 2 * c1y + c2y), Math.hypot(c1x - 2 * c2x + x1, c1y - 2 * c2y + y1));
      const n = Math.max(1, Math.min(256, Math.ceil(Math.sqrt(3 * dd / (4 * tol)))));
      for (let k = 1; k <= n; k++) {
        const t = k / n, u = 1 - t;
        const a = u * u * u, b = 3 * u * u * t, c = 3 * u * t * t, d = t * t * t;
        out.push(a * x0 + b * c1x + c * c2x + d * x1, a * y0 + b * c1y + c * c2y + d * y1);
      }
    }
    function readPath(buf, i, m) {
      const tol = 0.2 / scaleOf(m);
      contours = [];
      pathBox.x0 = pathBox.y0 = Infinity; pathBox.x1 = pathBox.y1 = -Infinity;
      const pt = (x, y) => unionBox(pathBox, x, y, x, y);
      const count = buf[i++];
      let cur = null, cx = 0, cy = 0, sx = 0, sy = 0, have = false;
      const start = (x, y) => { cur = { pts: [x, y], closed: false }; contours.push(cur); };
      for (let k = 0; k < count; k++) {
        const tag = buf[i++];
        switch (tag) {
          case 0: { const x = buf[i++], y = buf[i++]; start(x, y); sx = cx = x; sy = cy = y; have = true; pt(x, y); break; }
          case 1: {
            const x = buf[i++], y = buf[i++]; pt(x, y);
            if (!have) { start(x, y); sx = x; sy = y; have = true; }
            else { if (!cur) start(cx, cy); cur.pts.push(x, y); }
            cx = x; cy = y; break;
          }
          case 2: {
            const x = buf[i++], y = buf[i++], qx = buf[i++], qy = buf[i++]; pt(x, y); pt(qx, qy);
            if (!have) { start(qx, qy); sx = cx = qx; sy = cy = qy; have = true; }
            if (!cur) start(cx, cy);
            flattenQuad(cur.pts, cx, cy, qx, qy, x, y, tol); cx = x; cy = y; break;
          }
          case 3: {
            const x = buf[i++], y = buf[i++], c1x = buf[i++], c1y = buf[i++], c2x = buf[i++], c2y = buf[i++]; pt(x, y); pt(c1x, c1y); pt(c2x, c2y);
            if (!have) { start(c1x, c1y); sx = cx = c1x; sy = cy = c1y; have = true; }
            if (!cur) start(cx, cy);
            flattenCubic(cur.pts, cx, cy, c1x, c1y, c2x, c2y, x, y, tol); cx = x; cy = y; break;
          }
          case 4: if (cur) { cur.closed = true; cur = null; } cx = sx; cy = sy; break;
          default: throw new Error('unknown path tag ' + tag);
        }
      }
      return i;
    }
    function rrectContour(x, y, w, h, r, m) {
      r = Math.max(0, Math.min(r, Math.abs(w) / 2, Math.abs(h) / 2));
      const pts = [];
      if (r <= 0) { pts.push(x, y, x + w, y, x + w, y + h, x, y + h); return { pts, closed: true }; }
      const rd = r * scaleOf(m);
      const step = 2 * Math.acos(Math.max(-1, 1 - 0.2 / Math.max(rd, 0.2)));
      const n = Math.max(2, Math.ceil((Math.PI / 2) / Math.max(step, 0.02)));
      const corner = (cx, cy, a0) => { for (let k = 0; k <= n; k++) { const a = a0 + (Math.PI / 2) * k / n; pts.push(cx + r * Math.cos(a), cy + r * Math.sin(a)); } };
      corner(x + w - r, y + r, -Math.PI / 2);
      corner(x + w - r, y + h - r, 0);
      corner(x + r, y + h - r, Math.PI / 2);
      corner(x + r, y + r, Math.PI);
      return { pts, closed: true };
    }
    // Styles for geometry: a colour, or a gradient (kind 4) with parameters read from the buffer.
    // readGradient returns the next index and sets the current style registers.
    let gradTint = 0;
    function readGradient(buf, i, forStroke) {
      const type = buf[i++];
      let t, a0 = 0, a1 = 0, a2 = 0, a3 = 0, b0 = 0, b1 = 0, b2 = 0;
      if (type === 0) { a0 = buf[i++]; a1 = buf[i++]; a2 = buf[i++]; a3 = buf[i++]; t = 0; }
      else if (type === 1) { const cx = buf[i++], cy = buf[i++]; b0 = buf[i++]; b1 = buf[i++]; a0 = a2 = cx; a1 = a3 = cy; t = 1; }
      else if (type === 2) { a0 = buf[i++]; a1 = buf[i++]; a2 = buf[i++]; t = 2; }
      else if (type === 3) { a0 = buf[i++]; a1 = buf[i++]; b0 = buf[i++]; a2 = buf[i++]; a3 = buf[i++]; b1 = buf[i++]; t = 1; }
      else {
        const cx = buf[i++], cy = buf[i++]; b0 = buf[i++]; b1 = buf[i++]; const aspect = buf[i++];
        // Strokes and text take the circle of the horizontal radius (as the Canvas2D painter).
        if (forStroke) { a0 = a2 = cx; a1 = a3 = cy; t = 1; } else { a0 = cx; a1 = cy; b2 = aspect || 1; t = 4; }
      }
      const n = buf[i++];
      const stops = [];
      for (let k = 0; k < n; k++) { stops.push(Math.min(Math.max(buf[i++], 0), 1), buf[i++], buf[i++], buf[i++], buf[i++]); }
      const row = rampRow(stops);
      p00 = a0; p01 = a1; p02 = a2; p03 = a3; p10 = b0; p11 = b1; p12 = b2; p13 = t;
      cr = row; cg = 0; cb = 0; ca = 1;
      gradTint = 1;
      return i;
    }
    function styleColor(r, g, b, a) { setColor(r, g, b, a); kind = 0; gradTint = 0; }

    function emitTriangles(tris, m, box) {
      const n = tris.length;
      ensure(n / 2);
      const a = m[0], b = m[1], c = m[2], d = m[3], e = m[4], f = m[5];
      for (let k = 0; k < n; k += 2) {
        const x = tris[k], y = tris[k + 1], dx = a * x + c * y + e, dy = b * x + d * y + f;
        vert(dx, dy, 0, 0, x, y);
        if (box) unionBox(box, dx, dy, dx, dy);
      }
    }
    function fanTriangles(pts, out) {
      for (let k = 2; k + 3 < pts.length; k += 2) out.push(pts[0], pts[1], pts[k], pts[k + 1], pts[k + 2], pts[k + 3]);
    }
    function isConvex(pts, m) {
      const n = pts.length / 2;
      if (n < 3) return false;
      let sign = 0, turn = 0;
      for (let k = 0; k < n; k++) {
        const ax = pts[2 * k], ay = pts[2 * k + 1];
        const bx = pts[2 * ((k + 1) % n)], by = pts[2 * ((k + 1) % n) + 1];
        const cx = pts[2 * ((k + 2) % n)], cy = pts[2 * ((k + 2) % n) + 1];
        const ux = bx - ax, uy = by - ay, vx = cx - bx, vy = cy - by;
        const cross = ux * vy - uy * vx, dot = ux * vx + uy * vy;
        if (Math.abs(cross) < 1e-12 * (Math.abs(dot) + 1e-12)) { if (dot < 0) return false; continue; }
        const s = cross > 0 ? 1 : -1;
        if (sign === 0) sign = s; else if (s !== sign) return false;
        turn += Math.atan2(cross, dot);
      }
      return Math.abs(Math.abs(turn) - 2 * Math.PI) < 0.01;
    }
    // A cover quad over a device box, its local coordinates through the inverse transform.
    function emitCover(b, m) {
      const inv = inverse(m) || [1, 0, 0, 1, 0, 0];
      ensure(6);
      const q = [[b.x0, b.y0], [b.x1, b.y0], [b.x1, b.y1], [b.x0, b.y0], [b.x1, b.y1], [b.x0, b.y1]];
      for (const [x, y] of q) vert(x, y, 0, 0, inv[0] * x + inv[2] * y + inv[4], inv[1] * x + inv[3] * y + inv[5]);
    }
    function stencilPath(eo, m) {
      const tris = [];
      for (const c of contours) if (c.pts.length >= 6) fanTriangles(c.pts, tris);
      if (!tris.length) return false;
      const saveKind = kind, start = count; kind = 0;
      emitTriangles(tris, m, null);
      commit(start, eo ? 'evenodd' : 'nonzero', layer.state.clip << 4);
      kind = saveKind;
      stats.stencilPaths++;
      return true;
    }
    function deviceBoxOfContours(m) {
      const b = emptyBox();
      for (const c of contours) for (let k = 0; k < c.pts.length; k += 2) { const x = c.pts[k], y = c.pts[k + 1]; const dx = m[0] * x + m[2] * y + m[4], dy = m[1] * x + m[3] * y + m[5]; unionBox(b, dx, dy, dx, dy); }
      return b;
    }
    const outset = b => ({ x0: Math.floor(b.x0) - 1, y0: Math.floor(b.y0) - 1, x1: Math.ceil(b.x1) + 1, y1: Math.ceil(b.y1) + 1 });
    function fillContours(eo, m) {
      const live = contours.filter(c => c.pts.length >= 6);
      if (!live.length) return;
      const box = deviceBoxOfContours(m);
      if (live.length === 1 && isConvex(live[0].pts, m)) {
        const tris = [], start = count;
        fanTriangles(live[0].pts, tris);
        emitTriangles(tris, m, null);
        normal(start);
      } else {
        if (!stencilPath(eo, m)) return;
        const start = count;
        emitCover(outset(box), m);
        commit(start, 'cover', layer.state.clip << 4);
      }
      markPainted(box, 1);
    }
    function markPainted(b, pad) { const p = pad || 0; unionBox(layer.box, b.x0 - p, b.y0 - p, b.x1 + p, b.y1 + p); }

    // --- Strokes.
    function dedupe(pts, closed) {
      const out = [pts[0], pts[1]];
      for (let k = 2; k < pts.length; k += 2) {
        const x = pts[k], y = pts[k + 1];
        if (Math.abs(x - out[out.length - 2]) > 1e-9 || Math.abs(y - out[out.length - 1]) > 1e-9) out.push(x, y);
      }
      if (closed && out.length > 4 && Math.abs(out[0] - out[out.length - 2]) < 1e-9 && Math.abs(out[1] - out[out.length - 1]) < 1e-9) out.length -= 2;
      return out;
    }
    function dashContour(pts, closed, dashes, phase, out) {
      const total = dashes.reduce((a, b) => a + b, 0);
      const seq = closed ? pts.concat([pts[0], pts[1]]) : pts;
      let pos = ((phase % total) + total) % total;
      let di = 0;
      while (pos >= dashes[di]) { pos -= dashes[di]; di = (di + 1) % dashes.length; }
      let remaining = dashes[di] - pos;
      let on = di % 2 === 0;
      let piece = on ? [seq[0], seq[1]] : null;
      for (let k = 0; k + 3 < seq.length; k += 2) {
        let ax = seq[k], ay = seq[k + 1];
        const bx = seq[k + 2], by = seq[k + 3];
        let len = Math.hypot(bx - ax, by - ay);
        while (len > 0) {
          if (len < remaining) {
            if (on) piece.push(bx, by);
            remaining -= len; len = 0;
          } else {
            const f = remaining / len;
            const mx = ax + (bx - ax) * f, my = ay + (by - ay) * f;
            if (on) { piece.push(mx, my); out.push({ pts: piece, closed: false }); piece = null; }
            else piece = [mx, my];
            on = !on;
            len -= remaining; ax = mx; ay = my;
            di = (di + 1) % dashes.length;
            remaining = dashes[di];
          }
        }
      }
      if (on && piece && piece.length >= 4) out.push({ pts: piece, closed: false });
    }
    function arcFan(out, cx, cy, ux, uy, vx, vy, r, step) {
      // Fan from direction u to direction v (unit vectors) the short way round.
      const a0 = Math.atan2(uy, ux);
      let da = Math.atan2(vy, vx) - a0;
      while (da > Math.PI) da -= 2 * Math.PI;
      while (da < -Math.PI) da += 2 * Math.PI;
      const n = Math.max(1, Math.ceil(Math.abs(da) / step));
      let px = cx + ux * r, py = cy + uy * r;
      for (let k = 1; k <= n; k++) {
        const a = a0 + da * k / n;
        const qx = cx + Math.cos(a) * r, qy = cy + Math.sin(a) * r;
        out.push(cx, cy, px, py, qx, qy);
        px = qx; py = qy;
      }
    }
    function strokeContour(raw, closed, hw, cap, join, miter, step, out) {
      const p = dedupe(raw, closed);
      const n = p.length / 2;
      if (n === 1) {
        if (raw.length < 4) return;   // a lone moveTo
        const x = p[0], y = p[1];
        if (cap === 1) { arcFan(out, x, y, 1, 0, -1, 0, hw, step); arcFan(out, x, y, -1, 0, 1, 0, hw, step); }
        else if (cap === 2) out.push(x - hw, y - hw, x + hw, y - hw, x + hw, y + hw, x - hw, y - hw, x + hw, y + hw, x - hw, y + hw);
        return;
      }
      const segs = closed ? n : n - 1;
      const dir = [];
      for (let s = 0; s < segs; s++) {
        const a = s, b = (s + 1) % n;
        const dx = p[2 * b] - p[2 * a], dy = p[2 * b + 1] - p[2 * a + 1];
        const l = Math.hypot(dx, dy);
        dir.push(dx / l, dy / l);
        const nx = -dy / l * hw, ny = dx / l * hw;
        const ax = p[2 * a], ay = p[2 * a + 1], bx = p[2 * b], by = p[2 * b + 1];
        out.push(ax + nx, ay + ny, ax - nx, ay - ny, bx - nx, by - ny, ax + nx, ay + ny, bx - nx, by - ny, bx + nx, by + ny);
      }
      const joinAt = (v, s0, s1) => {
        const d0x = dir[2 * s0], d0y = dir[2 * s0 + 1], d1x = dir[2 * s1], d1y = dir[2 * s1 + 1];
        const cross = d0x * d1y - d0y * d1x, dot = d0x * d1x + d0y * d1y;
        if (Math.abs(cross) < 1e-9 && dot > 0) return;
        const side = cross > 0 ? -1 : 1;
        const px = p[2 * v], py = p[2 * v + 1];
        const n0x = -d0y * side, n0y = d0x * side, n1x = -d1y * side, n1y = d1x * side;
        const ax = px + n0x * hw, ay = py + n0y * hw, bx = px + n1x * hw, by = py + n1y * hw;
        if (join === 1) { arcFan(out, px, py, n0x, n0y, n1x, n1y, hw, step); return; }
        if (join === 0) {
          const cosHalf = Math.sqrt(Math.max(0, (1 + dot) / 2));
          if (cosHalf > 1e-9 && 1 / cosHalf <= miter) {
            let mx = n0x + n1x, my = n0y + n1y;
            const ml = Math.hypot(mx, my);
            if (ml > 1e-9) {
              mx = mx / ml * hw / cosHalf; my = my / ml * hw / cosHalf;
              out.push(px, py, ax, ay, px + mx, py + my, px, py, px + mx, py + my, bx, by);
              return;
            }
          }
        }
        out.push(px, py, ax, ay, bx, by);
      };
      if (closed) { for (let v = 0; v < n; v++) joinAt(v, (v - 1 + n) % n, v % segs); }
      else {
        for (let v = 1; v < n - 1; v++) joinAt(v, v - 1, v);
        const capAt = (x, y, dx, dy) => {   // (dx, dy): outward
          const nx = -dy * hw, ny = dx * hw;
          if (cap === 2) { const ex = x + dx * hw, ey = y + dy * hw; out.push(x + nx, y + ny, x - nx, y - ny, ex - nx, ey - ny, x + nx, y + ny, ex - nx, ey - ny, ex + nx, ey + ny); }
          else if (cap === 1) { arcFan(out, x, y, -dy, dx, dx, dy, hw, step); arcFan(out, x, y, dx, dy, dy, -dx, hw, step); }
        };
        capAt(p[0], p[1], -dir[0], -dir[1]);
        capAt(p[2 * (n - 1)], p[2 * (n - 1) + 1], dir[2 * (segs - 1)], dir[2 * (segs - 1) + 1]);
      }
    }
    function strokeContours(width, cap, join, miter, dashes, phase, m, translucent) {
      if (!(width > 0)) return;
      const scale = scaleOf(m);
      let hw = width / 2;
      const devWidth = width * scale;
      let alphaScale = 1;
      if (devWidth < 1) { hw = 0.5 / scale; alphaScale = devWidth; }
      let pieces = contours;
      const total = dashes.reduce((a, b) => a + b, 0);
      if (dashes.length && total > 0 && dashes.every(d => d >= 0 && isFinite(d))) {
        const ds = dashes.length % 2 ? dashes.concat(dashes) : dashes;
        pieces = [];
        for (const c of contours) { const q = dedupe(c.pts, c.closed); if (q.length >= 4) dashContour(q, c.closed, ds, phase, pieces); }
      }
      const step = 2 * Math.acos(Math.max(-1, 1 - 0.2 / Math.max(hw * scale, 0.2)));
      const tris = [];
      for (const c of pieces) if (c.pts.length >= 2) strokeContour(c.pts, c.closed, hw, cap, join, miter, Math.max(step, 0.05), tris);
      if (!tris.length) return;
      if (alphaScale < 1) { cr *= alphaScale; cg *= alphaScale; cb *= alphaScale; ca *= alphaScale; }
      const box = emptyBox();
      let start = count;
      emitTriangles(tris, m, box);
      if (!translucent && alphaScale === 1) { normal(start); markPainted(box, 1); return; }
      // Overlapping triangles would paint twice: the stencil lets each sample through once.
      commit(start, 'once', layer.state.clip << 4);
      start = count;
      const saveKind = kind; kind = 0;
      emitCover(outset(box), m);
      commit(start, 'clearlow', layer.state.clip << 4);
      kind = saveKind;
      markPainted(box, 1);
    }

    // --- Clips.
    function resetClips(toDepth, boxes) {
      if (!boxes.length) return;
      const b = emptyBox();
      for (const c of boxes) unionBox(b, c.x0, c.y0, c.x1, c.y1);
      const saveKind = kind, start = count; kind = 0;
      emitCover(b, layer.state.m);
      commit(start, 'unclip', (toDepth << 4) | 0x0F);
      kind = saveKind;
    }
    function clipPathOp(eo) {
      const st = layer.state, m = st.m;
      if (st.clip >= 15) { stats.clipOverflow = (stats.clipOverflow || 0) + 1; return; }
      const b = outset(deviceBoxOfContours(m));
      if (stencilPath(eo, m)) {
        const saveKind = kind, start = count; kind = 0;
        emitCover(b, m);
        commit(start, 'promote', (st.clip + 1) << 4);
        kind = saveKind;
      }
      st.clip++;
      st.clips = st.clips.concat([b]);
    }
    function clipRectOp(x, y, w, h) {
      const st = layer.state, m = st.m;
      if (axisAligned(m)) {
        const b = deviceRectBox(m, x, y, w, h);
        const near = v => Math.abs(v - Math.round(v)) < 0.01;
        if (near(b.x0) && near(b.y0) && near(b.x1) && near(b.y1)) {
          const s = st.scissor || { x0: 0, y0: 0, x1: W, y1: H };
          const r = { x0: Math.max(s.x0, Math.round(b.x0)), y0: Math.max(s.y0, Math.round(b.y0)), x1: Math.min(s.x1, Math.round(b.x1)), y1: Math.min(s.y1, Math.round(b.y1)) };
          if (r.x1 < r.x0) r.x1 = r.x0;
          if (r.y1 < r.y0) r.y1 = r.y0;
          st.scissor = r;
          return;
        }
      }
      contours = [{ pts: [x, y, x + w, y, x + w, y + h, x, y + h], closed: true }];
      clipPathOp(false);
    }
    const freshState = m => ({ m: m.slice(), scissor: null, clip: 0, clips: [] });
    function save() { const s = layer.state; layer.stack.push(s); layer.state = { m: s.m, scissor: s.scissor, clip: s.clip, clips: s.clips }; }
    function restore() {
      if (!layer.stack.length) return;
      const popped = layer.state;
      layer.state = layer.stack.pop();
      if (popped.clip > layer.state.clip) resetClips(layer.state.clip, popped.clips.slice(layer.state.clip));
    }

    // --- Rects, images, text.
    function fillRectOp(x, y, w, h, radius) {
      const m = layer.state.m;
      if (w < 0) { x += w; w = -w; }
      if (h < 0) { y += h; h = -h; }
      if (w === 0 || h === 0) return;
      if (axisAligned(m) && (radius === 0 || Math.abs(Math.abs(m[0]) - Math.abs(m[3])) < 1e-6)) {
        const ax = m[0] * x + m[4], ay = m[3] * y + m[5], bx = m[0] * (x + w) + m[4], by = m[3] * (y + h) + m[5];
        const b = { x0: Math.min(ax, bx), y0: Math.min(ay, by), x1: Math.max(ax, bx), y1: Math.max(ay, by) };
        p00 = (b.x0 + b.x1) / 2; p01 = (b.y0 + b.y1) / 2; p02 = (b.x1 - b.x0) / 2; p03 = (b.y1 - b.y0) / 2;
        p10 = Math.max(0, Math.min(radius, w / 2, h / 2)) * Math.abs(m[0]); p11 = 0; p12 = 0; p13 = 0;
        kind = 1;
        const x0 = Math.floor(b.x0) - 1, y0 = Math.floor(b.y0) - 1, x1 = Math.ceil(b.x1) + 1, y1 = Math.ceil(b.y1) + 1, start = count;
        ensure(6);
        vert(x0, y0, 0, 0, 0, 0); vert(x1, y0, 0, 0, 0, 0); vert(x1, y1, 0, 0, 0, 0);
        vert(x0, y0, 0, 0, 0, 0); vert(x1, y1, 0, 0, 0, 0); vert(x0, y1, 0, 0, 0, 0);
        normal(start);
        kind = 0;
        markPainted(b, 1);
        return;
      }
      contours = [rrectContour(x, y, w, h, radius, m)];
      fillContours(false, m);
    }
    function quad(m, x, y, w, h, u0, v0, u1, v1, box) {
      ensure(6);
      const [ax, ay] = dev(m, x, y), [bx, by] = dev(m, x + w, y), [cx, cy] = dev(m, x + w, y + h), [dx, dy] = dev(m, x, y + h);
      vert(ax, ay, u0, v0, x, y); vert(bx, by, u1, v0, x + w, y); vert(cx, cy, u1, v1, x + w, y + h);
      vert(ax, ay, u0, v0, x, y); vert(cx, cy, u1, v1, x + w, y + h); vert(dx, dy, u0, v1, x, y + h);
      if (box) { unionBox(box, Math.min(ax, bx, cx, dx), Math.min(ay, by, cy, dy), Math.max(ax, bx, cx, dx), Math.max(ay, by, cy, dy)); }
    }
    function imagePart(m, tex, sx, sy, sw, sh, dx, dy, dw, dh, tile, scale, box) {
      if (sw <= 0 || sh <= 0 || dw <= 0 || dh <= 0) return;
      const u0 = sx / tex.w, v0 = sy / tex.h, u1 = (sx + sw) / tex.w, v1 = (sy + sh) / tex.h;
      if (!tile) { quad(m, dx, dy, dw, dh, u0, v0, u1, v1, box); return; }
      const tw = sw / scale, th = sh / scale;
      for (let y = dy; y < dy + dh - 1e-9; y += th) {
        for (let x = dx; x < dx + dw - 1e-9; x += tw) {
          const w = Math.min(tw, dx + dw - x), h = Math.min(th, dy + dh - y);
          quad(m, x, y, w, h, u0, v0, u0 + (u1 - u0) * (w / tw), v0 + (v1 - v0) * (h / th), box);
        }
      }
    }
    function drawImageOp(file, scale, pw, ph, x, y, w, h, tile, top, leading, bottom, trailing, smoothing, tintKind, tint) {
      const entry = image(file);
      if (!entry) { stats.missingImages = (stats.missingImages || 0) + 1; return; }
      const m = layer.state.m, s = scaleOf(m);
      const t = imageTexture(entry, w * s, h * s);
      const tex = { w: t.nw, h: t.nh };   // source rects are in the image's own pixels
      if (tintKind === 0) { kind = 2; cr = cg = cb = 0; ca = 1; }
      else if (tintKind === 1) { kind = 3; setColor(tint[0], tint[1], tint[2], tint[3]); }
      else kind = 5;
      const box = emptyBox(), start = count;
      if (top === 0 && leading === 0 && bottom === 0 && trailing === 0) {
        imagePart(m, tex, 0, 0, tex.w, tex.h, x, y, w, h, tile, scale * (tex.w / (pw || tex.w)), box);
      } else {
        const k = tex.w / (pw || tex.w);
        const l = leading * scale * k, r = trailing * scale * k, tp = top * scale * k, b = bottom * scale * k;
        const sxs = [0, l, tex.w - r], sws = [l, tex.w - l - r, r], sys = [0, tp, tex.h - b], shs = [tp, tex.h - tp - b, b];
        const dxs = [x, x + leading, x + w - trailing], dws = [leading, w - leading - trailing, trailing];
        const dys = [y, y + top, y + h - bottom], dhs = [top, h - top - bottom, bottom];
        for (let i = 0; i < 3; i++) for (let j = 0; j < 3; j++) imagePart(m, tex, sxs[i], sys[j], sws[i], shs[j], dxs[i], dys[j], dws[i], dhs[j], tile && !(i !== 1 && j !== 1), scale * k, box);
      }
      normal(start, t, !smoothing);
      if (box.x1 > box.x0) markPainted(box, 1);
    }
    // A picture that lives one frame (a bitmap by value, a SceneKit canvas).
    let frameImages = [];
    function drawOnce(tex, x, y, w, h) {
      frameImages.push(tex);
      kind = 2; cr = cg = cb = 0; ca = 1;
      const box = emptyBox(), start = count;
      quad(layer.state.m, x, y, w, h, 0, 0, 1, 1, box);
      normal(start, tex, false);
      markPainted(box, 1);
    }
    function drawTextOp(text, font, x, y, fill, gradient) {
      if (!text) return;
      stats.texts++;
      const m = layer.state.m, start = count;
      if (axisAligned(m) && m[0] > 0 && m[3] > 0) {
        const sx = m[0], sy = m[3], X = sx * x + m[4], Y = sy * y + m[5], fX = Math.floor(X), fY = Math.floor(Y);
        const e = textEntry(text, font, gradient ? '#fff' : fill, sx, sy, Math.round((X - fX) * 16) / 16, Math.round((Y - fY) * 16) / 16);
        if (!e) return;
        const x0 = fX - e.ox, y0 = fY - e.oy, x1 = x0 + e.w, y1 = y0 + e.h;
        if (gradient) kind = 7; else { kind = 6; cr = cg = cb = 0; ca = 1; }
        ensure(6);
        const u0 = e.x / ATLAS, v0 = e.y / ATLAS, u1 = (e.x + e.w) / ATLAS, v1 = (e.y + e.h) / ATLAS;
        const lx0 = (x0 - m[4]) / sx, lx1 = (x1 - m[4]) / sx, ly0 = (y0 - m[5]) / sy, ly1 = (y1 - m[5]) / sy;
        vert(x0, y0, u0, v0, lx0, ly0); vert(x1, y0, u1, v0, lx1, ly0); vert(x1, y1, u1, v1, lx1, ly1);
        vert(x0, y0, u0, v0, lx0, ly0); vert(x1, y1, u1, v1, lx1, ly1); vert(x0, y1, u0, v1, lx0, ly1);
        normal(start);
        unionBox(layer.box, x0, y0, x1, y1);
        return;
      }
      const k = Math.min(8, scaleOf(m));
      const e = textEntry(text, font, gradient ? '#fff' : fill, k, k, 0, 0);
      if (!e) return;
      if (gradient) kind = 7; else { kind = 6; cr = cg = cb = 0; ca = 1; }
      const box = emptyBox();
      quad(m, x - e.ox / k, y - e.oy / k, e.w / k, e.h / k, e.x / ATLAS, e.y / ATLAS, (e.x + e.w) / ATLAS, (e.y + e.h) / ATLAS, box);
      normal(start);
      markPainted(box, 1);
    }

    // --- Targets and passes. A layer's items become one draw pass, or several when something
    // reads what it has drawn so far. A texture here is virtual: { w, h } and a view
    // { x0, y0 } of device pixels; the backend gives it a real one for the passes it lives in.
    const round64 = v => Math.ceil(v / 64) * 64;
    function pushLayer(props) {
      stats.groups++;
      layer = Object.assign({ state: freshState(layer.state.m), stack: [], box: emptyBox(), items: [], segments: 0, crop: null, parent: layer, isRoot: false }, props);
      layers.push(layer);
    }
    function target(crop) { const w = round64(crop.x1 - crop.x0), h = round64(crop.y1 - crop.y0); return { id: uid(), kind: 'target', w, h, x0: crop.x0, y0: crop.y0, crop }; }
    // Ends the layer's current pass, resolved into a texture that later passes can read.
    function segment(l, last) {
      if (!l.crop) l.crop = l.isRoot || !last ? { x0: 0, y0: 0, x1: W, y1: H } : clampInts(l.box, W, H, 2) || { x0: 0, y0: 0, x1: 1, y1: 1 };
      const w = l.isRoot ? W : round64(l.crop.x1 - l.crop.x0), h = l.isRoot ? H : round64(l.crop.y1 - l.crop.y0);
      if (!l.ms) l.ms = { id: uid(), kind: 'msaa', w, h };
      const out = l.isRoot && last ? null : { id: uid(), kind: 'target', w, h, x0: l.crop.x0, y0: l.crop.y0, crop: l.crop, root: l.isRoot };
      const u = slot(), o = u * SLOT;
      uniforms[o] = l.crop.x0; uniforms[o + 1] = l.crop.y0; uniforms[o + 2] = w; uniforms[o + 3] = h;
      passes.push({ type: 'draw', items: l.items, first: l.segments === 0, last, ms: l.ms, out, u, crop: l.crop, root: l.isRoot });
      l.items = []; l.segments++;
      return out;
    }
    const setView = (o, t) => { uniforms[o] = t.x0; uniforms[o + 1] = t.y0; uniforms[o + 2] = t.k || 1; uniforms[o + 3] = t.root ? 1 : 0; };   // the root flag: WebGL's root rows run bottom up
    function blur(src, r, sigma) {
      const k = sigma > 4 ? Math.max(1, Math.min(8, Math.floor(sigma / 4))) : 1;
      const w = Math.max(1, Math.ceil((r.x1 - r.x0) / k)), h = Math.max(1, Math.ceil((r.y1 - r.y0) / k));
      const make = () => ({ id: uid(), kind: 'temp', w: round64(w), h: round64(h), x0: r.x0, y0: r.y0, k, crop: r });
      const a = make(), b = make(), c = make();
      let u = slot(), o = u * SLOT;
      setView(o, src); uniforms[o + 4] = src.w; uniforms[o + 5] = src.h;
      const cl = src.crop;
      uniforms[o + 8] = Math.max(r.x0, cl.x0); uniforms[o + 9] = Math.max(r.y0, cl.y0); uniforms[o + 10] = Math.min(r.x1, cl.x1); uniforms[o + 11] = Math.min(r.y1, cl.y1);
      setView(o + 12, a);
      passes.push({ type: 'copy', src, out: a, u });
      const s = sigma / k, radius = Math.min(256, Math.ceil(s * 3));
      for (const [from, to, dx, dy] of [[a, b, 1, 0], [b, c, 0, 1]]) {
        u = slot(); o = u * SLOT;
        uniforms[o] = dx; uniforms[o + 1] = dy; uniforms[o + 2] = Math.max(s, 1e-3); uniforms[o + 3] = radius;
        passes.push({ type: 'blur', src: from, out: to, u });
      }
      stats.blurs++;
      return c;
    }
    const BLENDS = { 16: 1, 17: 1, 18: 1, 20: 1, 21: 1, 22: 1, 23: 1, 24: 1, 25: 1, 26: 1 };
    // A composite quad over device box r in the current layer.
    function composite(r, opts) {
      const start = count, saveKind = kind;
      kind = 0; ensure(6);
      vert(r.x0, r.y0, 0, 0, 0, 0); vert(r.x1, r.y0, 0, 0, 0, 0); vert(r.x1, r.y1, 0, 0, 0, 0);
      vert(r.x0, r.y0, 0, 0, 0, 0); vert(r.x1, r.y1, 0, 0, 0, 0); vert(r.x0, r.y1, 0, 0, 0, 0);
      kind = saveKind;
      const sc = layer.state.scissor;
      unionBox(layer.box, r.x0, r.y0, r.x1, r.y1);
      if (sc && (sc.x1 <= sc.x0 || sc.y1 <= sc.y0)) { count = start; return; }
      const src = opts.src, aux = opts.aux || null, dst = opts.dst || null;
      const u = slot(), o = u * SLOT, U = uniforms;
      setView(o, src); U[o + 4] = src.w; U[o + 5] = src.h; U[o + 6] = aux ? aux.w : 1; U[o + 7] = aux ? aux.h : 1;
      const c = opts.clamp || src.crop, sk = src.crop;
      U[o + 8] = Math.max(c.x0, sk.x0); U[o + 9] = Math.max(c.y0, sk.y0); U[o + 10] = Math.min(c.x1, sk.x1); U[o + 11] = Math.min(c.y1, sk.y1);
      if (aux) { setView(o + 12, aux); U[o + 48] = aux.crop.x0; U[o + 49] = aux.crop.y0; U[o + 50] = aux.crop.x1; U[o + 51] = aux.crop.y1; }
      if (dst) { setView(o + 16, dst); U[o + 20] = dst.w; U[o + 21] = dst.h; }
      if (opts.offset) { U[o + 22] = opts.offset[0]; U[o + 23] = opts.offset[1]; }
      if (opts.matrix) {
        const mr = opts.matrixRect, mm = opts.matrix;
        U[o + 24] = mr.x0; U[o + 25] = mr.y0; U[o + 26] = mr.x1; U[o + 27] = mr.y1;
        for (let k = 0; k < 4; k++) { U[o + 32 + k * 4] = mm[k * 5]; U[o + 33 + k * 4] = mm[k * 5 + 1]; U[o + 34 + k * 4] = mm[k * 5 + 2]; U[o + 35 + k * 4] = mm[k * 5 + 3]; U[o + 52 + k] = mm[k * 5 + 4]; }
      }
      if (opts.tint) for (let k = 0; k < 4; k++) U[o + 28 + k] = opts.tint[k];
      U[o + 56] = opts.auxMode || 0; U[o + 57] = opts.matrix ? 1 : 0; U[o + 58] = opts.tint ? 1 : 0; U[o + 59] = opts.shaderBlend || 0;
      U[o + 60] = opts.opacity === undefined ? 1 : opts.opacity;
      layer.items.push({ comp: true, pipe: opts.shaderBlend ? 'comp-replace' : 'comp-' + (opts.blend || 0), ref: layer.state.clip << 4, sc, first: start, count: 6, src, aux, dst, u });
      stats.draws++;
    }
    // A projection (nine values, row-major, row vectors) between the coordinates the transform
    // `t` takes to the device, as one between device coordinates.
    function projectionToDevice(p, t) {
      const det = t[0] * t[3] - t[1] * t[2];
      if (!det) return null;
      const mul = (x, y) => {
        const r = new Array(9);
        for (let row = 0; row < 3; row++) for (let col = 0; col < 3; col++) r[row * 3 + col] = x[row * 3] * y[col] + x[row * 3 + 1] * y[3 + col] + x[row * 3 + 2] * y[6 + col];
        return r;
      };
      const inv = [t[3] / det, -t[1] / det, 0, -t[2] / det, t[0] / det, 0, (t[2] * t[5] - t[3] * t[4]) / det, (t[1] * t[4] - t[0] * t[5]) / det, 1];
      return mul(mul(inv, p), [t[0], t[1], 0, t[2], t[3], 0, t[4], t[5], 1]);
    }
    function projectGroup(g, src) {
      const r = clampInts(g.box, W, H, 0), p = g.projection;
      if (!r || !p) return;
      kind = 2; cr = cg = cb = 0; ca = 1;
      const nx = Math.min(96, Math.max(1, Math.ceil((r.x1 - r.x0) / 8))), ny = Math.min(96, Math.max(1, Math.ceil((r.y1 - r.y0) / 8)));
      const box = emptyBox(), start = count;
      const at = (x, y) => {
        const w = x * p[2] + y * p[5] + p[8];
        return w > 0.001 ? [(x * p[0] + y * p[3] + p[6]) / w, (x * p[1] + y * p[4] + p[7]) / w, (x - src.x0) / src.w, (y - src.y0) / src.h] : null;
      };
      ensure(nx * ny * 6);
      for (let j = 0; j < ny; j++) {
        const ya = r.y0 + (r.y1 - r.y0) * j / ny, yb = r.y0 + (r.y1 - r.y0) * (j + 1) / ny;
        for (let i = 0; i < nx; i++) {
          const xa = r.x0 + (r.x1 - r.x0) * i / nx, xb = r.x0 + (r.x1 - r.x0) * (i + 1) / nx;
          const a = at(xa, ya), b = at(xb, ya), c = at(xb, yb), d = at(xa, yb);
          if (!a || !b || !c || !d) continue;
          vert(a[0], a[1], a[2], a[3], xa, ya); vert(b[0], b[1], b[2], b[3], xb, ya); vert(c[0], c[1], c[2], c[3], xb, yb);
          vert(a[0], a[1], a[2], a[3], xa, ya); vert(c[0], c[1], c[2], c[3], xb, yb); vert(d[0], d[1], d[2], d[3], xa, yb);
          unionBox(box, Math.min(a[0], b[0], c[0], d[0]), Math.min(a[1], b[1], c[1], d[1]), Math.max(a[0], b[0], c[0], d[0]), Math.max(a[1], b[1], c[1], d[1]));
        }
      }
      normal(start, src, false);
      if (box.x1 > box.x0) markPainted(box, 1);
    }
    function endGroup() {
      const g = layers.pop();
      const src = segment(g, true);
      layer = g.parent;
      if (g.projection !== undefined) { projectGroup(g, src); return; }
      let region = g.box;
      if (g.filter && g.bounds) region = { x0: Math.min(region.x0, g.bounds.x0), y0: Math.min(region.y0, g.bounds.y0), x1: Math.max(region.x1, g.bounds.x1), y1: Math.max(region.y1, g.bounds.y1) };
      if (g.blend >= 21 && g.blend <= 25 && g.bounds) region = g.bounds;
      const r = clampInts(region, W, H, 0);
      if (!r) return;
      const opts = { src, opacity: g.opacity === undefined ? 1 : g.opacity };
      if (g.maskTex) { opts.aux = g.maskTex; opts.auxMode = 1; }
      if (g.filter) {
        if (g.filter.matrix) { opts.matrix = g.filter.matrix; opts.matrixRect = g.bounds; }
        else if (g.filter.sigma > 0 && g.bounds) {
          const br = clampInts(g.bounds, W, H, 0);
          if (br) {
            opts.src = blur(src, br, g.filter.sigma); opts.clamp = br;
            if (g.filter.opaque) { opts.aux = src; opts.auxMode = 2; }
          }
        }
      }
      let reach = 0;
      if (g.shadow) {
        const sigma = g.shadow.radius * g.shadow.spread, dx = g.shadow.dx, dy = g.shadow.dy, c = g.shadow.color;
        reach = Math.ceil(sigma * 3) + Math.abs(dx) + Math.abs(dy);
        const sr = clampInts(r, W, H, Math.ceil(sigma * 3) + 1);
        const shadowSrc = sigma > 0 ? blur(src, sr, sigma) : src;
        const dr = clampInts({ x0: sr.x0 + dx, y0: sr.y0 + dy, x1: sr.x1 + dx, y1: sr.y1 + dy }, W, H, 0);
        if (dr) composite(dr, { src: shadowSrc, clamp: sr, tint: [c[0] / 255 * c[3], c[1] / 255 * c[3], c[2] / 255 * c[3], c[3]], offset: [dx, dy], opacity: opts.opacity });
      }
      if (g.blend) {
        if (BLENDS[g.blend]) opts.blend = g.blend;
        else if (g.blend > 0) { opts.dst = segment(layer, false); opts.shaderBlend = g.blend; stats.destinationReads++; }
      }
      composite(r, opts);
      if (reach) unionBox(layer.box, r.x0 - reach, r.y0 - reach, r.x1 + reach, r.y1 + reach);
    }
    function backdropBlurOp(eo, x, y, w, h, radius, saturation) {
      const m = layer.state.m, sigma = radius * Math.hypot(m[0], m[1]);
      if (!(sigma > 0)) return;
      const b = clampInts(deviceRectBox(m, x, y, w, h), W, H, Math.ceil(sigma * 3));
      if (!b) return;
      const src = segment(layer, false);
      stats.destinationReads++;
      const opts = { src: blur(src, b, sigma), clamp: b, aux: src, auxMode: 2 };
      if (saturation !== 1) {
        const s = saturation, lr = 0.2126, lg = 0.7152, lb = 0.0722;
        opts.matrix = [lr + (1 - lr) * s, lg - lg * s, lb - lb * s, 0, 0, lr - lr * s, lg + (1 - lg) * s, lb - lb * s, 0, 0, lr - lr * s, lg - lg * s, lb + (1 - lb) * s, 0, 0, 0, 0, 0, 1, 0];
        opts.matrixRect = b;
      }
      save(); clipPathOp(eo); composite(b, opts); restore();
    }

    // --- The frame.
    function build(buf, strings, dpr, w, h, bitmaps) {
      frameNo++;
      stats = { draws: 0, vertices: 0, passes: 0, groups: 0, blurs: 0, destinationReads: 0, stencilPaths: 0, texts: 0, atlasMisses: 0 };
      W = Math.max(1, Math.round(w * dpr)); H = Math.max(1, Math.round(h * dpr));
      count = 0; slots = 0; passes = []; layers.length = 0; kind = 0; frameImages = [];
      layer = { state: freshState([dpr, 0, 0, dpr, 0, 0]), stack: [], box: emptyBox(), items: [], segments: 0, crop: null, parent: null, isRoot: true };
      const rootLayer = layer;
      let i = 0; const n = buf.length;
      const readDashes = () => { const c = buf[i++], d = []; for (let k = 0; k < c; k++) d.push(buf[i++]); return d; };
      while (i < n) {
        const op = buf[i++], m = layer.state.m;
        switch (op) {
          case 1: save(); break;
          case 2: restore(); break;
          case 3: { const x = buf[i++], y = buf[i++], rw = buf[i++], rh = buf[i++]; clipRectOp(x, y, rw, rh); break; }
          case 4: { const x = buf[i++], y = buf[i++], rw = buf[i++], rh = buf[i++], r = buf[i++]; contours = [rrectContour(x, y, rw, rh, r, m)]; clipPathOp(false); break; }
          case 5: { i = readPath(buf, i, m); clipPathOp(buf[i++] === 1); break; }
          case 6: { const opacity = buf[i++]; pushLayer({ opacity }); break; }
          case 7: { if (layers.length) endGroup(); break; }
          case 8: { const x = buf[i++], y = buf[i++], rw = buf[i++], rh = buf[i++]; styleColor(buf[i++], buf[i++], buf[i++], buf[i++]); fillRectOp(x, y, rw, rh, 0); break; }
          case 9: { const x = buf[i++], y = buf[i++], rw = buf[i++], rh = buf[i++], r = buf[i++]; styleColor(buf[i++], buf[i++], buf[i++], buf[i++]); fillRectOp(x, y, rw, rh, r); break; }
          case 10: { i = readPath(buf, i, m); styleColor(buf[i++], buf[i++], buf[i++], buf[i++]); fillContours(buf[i++] === 1, m); break; }
          case 11: {
            i = readPath(buf, i, m);
            const width = buf[i++], cap = buf[i++], join = buf[i++], miter = buf[i++], dashes = readDashes(), phase = buf[i++];
            const r = buf[i++], g = buf[i++], b = buf[i++], a = buf[i++];
            styleColor(r, g, b, a); strokeContours(width, cap, join, miter, dashes, phase, m, a < 1); break;
          }
          case 12: {
            const text = strings[buf[i++]], font = strings[buf[i++]], x = buf[i++], y = buf[i++], r = buf[i++], g = buf[i++], b = buf[i++], a = buf[i++];
            drawTextOp(text, font, x, y, 'rgba(' + r + ',' + g + ',' + b + ',' + a + ')', false); break;
          }
          case 13: {
            const file = strings[buf[i++]], scale = buf[i++], pw = buf[i++], ph = buf[i++], x = buf[i++], y = buf[i++], rw = buf[i++], rh = buf[i++];
            const tile = buf[i++] === 1, top = buf[i++], leading = buf[i++], bottom = buf[i++], trailing = buf[i++];
            const smoothing = buf[i++] === 1, tintKind = buf[i++], tint = [buf[i++], buf[i++], buf[i++], buf[i++]];
            if (tintKind === 2) i = readGradient(buf, i, false);
            drawImageOp(file, scale, pw, ph, x, y, rw, rh, tile, top, leading, bottom, trailing, smoothing, tintKind, tint); break;
          }
          case 14: {
            const a = buf[i++], b = buf[i++], c = buf[i++], d = buf[i++], e = buf[i++], f = buf[i++];
            layer.state.m = [m[0] * a + m[2] * b, m[1] * a + m[3] * b, m[0] * c + m[2] * d, m[1] * c + m[3] * d, m[0] * e + m[2] * f + m[4], m[1] * e + m[3] * f + m[5]]; break;
          }
          case 15: { i = readPath(buf, i, m); i = readGradient(buf, i, false); kind = 4; fillContours(buf[i++] === 1, m); break; }
          case 16: {
            i = readPath(buf, i, m);
            const width = buf[i++], cap = buf[i++], join = buf[i++], miter = buf[i++], dashes = readDashes(), phase = buf[i++];
            i = readGradient(buf, i, true); kind = 4; strokeContours(width, cap, join, miter, dashes, phase, m, true); break;
          }
          case 17: { const text = strings[buf[i++]], font = strings[buf[i++]], x = buf[i++], y = buf[i++]; i = readGradient(buf, i, true); drawTextOp(text, font, x, y, '#fff', true); break; }
          case 18: {
            const color = [buf[i++], buf[i++], buf[i++], buf[i++]], radius = buf[i++], dx = buf[i++], dy = buf[i++];
            pushLayer({ opacity: 1, shadow: { color, radius, dx: m[0] * dx + m[2] * dy, dy: m[1] * dx + m[3] * dy, spread: scaleOf(m) } }); break;
          }
          case 19: {
            const x = buf[i++], y = buf[i++], rw = buf[i++], rh = buf[i++], fk = buf[i++];
            let filter = null, pad = 0;
            if (fk === 0) { const mm = []; for (let k = 0; k < 20; k++) mm.push(buf[i++]); filter = { matrix: mm }; }
            else if (fk === 1) { filter = { sigma: buf[i++] * Math.hypot(m[0], m[1]), opaque: buf[i++] === 1 }; pad = filter.opaque ? 0 : Math.ceil(filter.sigma * 3); }
            else { i += 5; const nv = buf[i++]; for (let k = 0; k < nv; k++) { const type = buf[i++], c = buf[i++]; i += type === 3 ? c * 4 : c; } stats.shaders = (stats.shaders || 0) + 1; }
            const bounds = clampInts(deviceRectBox(m, x, y, rw, rh), W, H, pad) || { x0: 0, y0: 0, x1: 0, y1: 0 };
            pushLayer({ opacity: 1, filter, bounds }); break;
          }
          case 20: { const mode = buf[i++], x = buf[i++], y = buf[i++], rw = buf[i++], rh = buf[i++]; pushLayer({ opacity: 1, blend: mode | 0, bounds: clampInts(deviceRectBox(m, x, y, rw, rh), W, H, 0) }); break; }
          case 21: { i += 4; pushLayer({ opacity: 1 }); break; }
          case 22: {   // the mask is drawn: the content gets a pass of its own
            const g = layer;
            g.maskTex = segment(g, true);
            g.crop = null; g.ms = null; g.segments = 0; g.state = freshState(g.parent.state.m); g.stack = []; g.box = emptyBox(); break;
          }
          case 23: { i = readPath(buf, i, m); const x = buf[i++], y = buf[i++], rw = buf[i++], rh = buf[i++], radius = buf[i++], saturation = buf[i++]; backdropBlurOp(false, x, y, rw, rh, radius, saturation); break; }
          case 24: {
            const bm = (bitmaps || [])[buf[i++]], bx = buf[i++], by = buf[i++], bw = buf[i++], bh = buf[i++];
            if (bm) drawOnce({ id: uid(), kind: 'image', w: bm.width, h: bm.height, pixels: bm.pixels, once: true }, bx, by, bw, bh); break;
          }
          case 25: {
            const mx = buf[i++], my = buf[i++], mw = buf[i++], mh = buf[i++], nf = buf[i++], files = [];
            for (let k = 0; k < nf; k++) files.push(strings[buf[i++]]);
            const nv = buf[i++], mesh = root.__swiftuiwebMesh;
            if (mesh && mesh.render) {
              const s = scaleOf(m), pw = Math.max(1, Math.min(4096, Math.round(mw * s))), ph = Math.max(1, Math.min(4096, Math.round(mh * s)));
              const loader = f => { const e = image(f); return e ? e.img : null; }; loader.forget = () => {};
              const drawn = mesh.render(buf, i, nv, files, mw, mh, pw, ph, loader);
              if (drawn) drawOnce({ id: uid(), kind: 'image', w: drawn.width, h: drawn.height, canvas: drawn, once: true }, mx, my, mw, mh);
            } else stats.meshes = (stats.meshes || 0) + 1;
            i += nv; break;
          }
          case 26: { i += 4; const pm = []; for (let k = 0; k < 9; k++) pm.push(buf[i++]); pushLayer({ opacity: 1, projection: projectionToDevice(pm, m) }); break; }
          default: throw new Error('unknown display op ' + op + ' at ' + (i - 1));
        }
      }
      while (layers.length) endGroup();
      segment(rootLayer, true);
      stats.vertices = count; stats.passes = passes.length;
      const retired = [];
      if (atlasPages.length > 3) atlasPages = atlasPages.filter(p => p === atlas || p.used === frameNo || (p.dead = true, retired.push(p), false));
      if (rampPages.length > 3) rampPages = rampPages.filter(p => p === ramp || p.used === frameNo || (p.dead = true, retired.push(p), false));
      return { W, H, verts, floats: count * STRIDE, uniforms, slots, passes, stats, frameImages, retired };
    }
    return { build, forgetText, images };
  }

  // ---------------------------------------------------------------------------------------
  // The WebGPU backend.
  const WGSL_MAIN = `
diagnostic(off, derivative_uniformity);
struct Pass { origin: vec2f, size: vec2f };
@group(0) @binding(0) var<uniform> pass_: Pass;
@group(1) @binding(0) var u_tex: texture_2d<f32>;
@group(1) @binding(1) var u_texSampler: sampler;
@group(1) @binding(2) var u_ramp: texture_2d<f32>;
@group(1) @binding(3) var u_atlas: texture_2d<f32>;
@group(1) @binding(4) var u_linear: sampler;
struct V { @builtin(position) at: vec4f, @location(0) pos: vec2f, @location(1) tex: vec2f, @location(2) local: vec2f, @location(3) color: vec4f, @location(4) p0: vec4f, @location(5) p1: vec4f, @location(6) @interpolate(flat) kind: i32 };
@vertex fn vs(@location(0) pos: vec2f, @location(1) tex: vec2f, @location(2) local: vec2f, @location(3) color: vec4f, @location(4) p0: vec4f, @location(5) p1: vec4f, @location(6) kind: f32) -> V {
  var o: V;
  o.pos = pos; o.tex = tex; o.local = local; o.color = color; o.p0 = p0; o.p1 = p1; o.kind = i32(kind + 0.5);
  let q = (pos - pass_.origin) / pass_.size;
  o.at = vec4f(q.x * 2.0 - 1.0, 1.0 - q.y * 2.0, 0.0, 1.0);
  return o;
}
const TAU = 6.283185307179586;
fn gradient(p: vec2f, color: vec4f, p0: vec4f, p1: vec4f) -> vec4f {
  let kind = i32(p1.w + 0.5);
  var t = 0.0;
  if (kind == 0) {
    let d = p0.zw - p0.xy; let dd = dot(d, d);
    if (dd <= 0.0) { return vec4f(0.0); }
    t = dot(p - p0.xy, d) / dd;
  } else if (kind == 1) {
    let c0 = p0.xy; let r0 = p1.x; let cd = p0.zw - c0; let dr = p1.y - r0; let pd = p - c0;
    let a = dot(cd, cd) - dr * dr; let b = dot(pd, cd) + r0 * dr; let c = dot(pd, pd) - r0 * r0;
    if (abs(a) < 1e-6) {
      if (abs(b) < 1e-9) { return vec4f(0.0); }
      t = c / (2.0 * b);
      if (r0 + t * dr < 0.0) { return vec4f(0.0); }
    } else {
      let disc = b * b - a * c;
      if (disc < 0.0) { return vec4f(0.0); }
      let s = sqrt(disc); let t1 = (b + s) / a; let t2 = (b - s) / a;
      let hi = max(t1, t2); let lo = min(t1, t2);
      if (r0 + hi * dr >= 0.0) { t = hi; } else if (r0 + lo * dr >= 0.0) { t = lo; } else { return vec4f(0.0); }
    }
  } else if (kind == 2) {
    let d = p - p0.xy;
    t = fract((atan2(d.y, d.x) - p0.z) / TAU);
  } else {
    let q = vec2f(p.x - p0.x, (p.y - p0.y) / p1.z); let dr = p1.y - p1.x;
    if (abs(dr) < 1e-9) { return vec4f(0.0); }
    t = (length(q) - p1.x) / dr;
  }
  t = clamp(t, 0.0, 1.0);
  let c = textureSampleLevel(u_ramp, u_linear, vec2f((t * 1023.0 + 0.5) / 1024.0, (color.r + 0.5) / 256.0), 0.0);
  return vec4f(c.rgb * c.a, c.a) * color.a;
}
@fragment fn fs(v: V) -> @location(0) vec4f {
  switch (v.kind) {
    case 0: { return v.color; }
    case 1: {
      let q = abs(v.pos - v.p0.xy) - v.p0.zw + v.p1.x;
      let d = length(max(q, vec2f(0.0))) + min(max(q.x, q.y), 0.0) - v.p1.x;
      return v.color * clamp(0.5 - d, 0.0, 1.0);
    }
    case 2: { return textureSample(u_tex, u_texSampler, v.tex) * v.color.a; }
    case 3: { return v.color * textureSample(u_tex, u_texSampler, v.tex).a; }
    case 4: { return gradient(v.local, v.color, v.p0, v.p1); }
    case 5: { return gradient(v.local, v.color, v.p0, v.p1) * textureSample(u_tex, u_texSampler, v.tex).a; }
    case 6: { return textureSampleLevel(u_atlas, u_linear, v.tex, 0.0) * v.color.a; }
    default: { return gradient(v.local, v.color, v.p0, v.p1) * textureSampleLevel(u_atlas, u_linear, v.tex, 0.0).a; }
  }
}`;
  // Slot layout of a composite: see composite().
  const WGSL_COMP = `
struct Pass { origin: vec2f, size: vec2f };
@group(0) @binding(0) var<uniform> pass_: Pass;
struct C { srcView: vec4f, sizes: vec4f, srcClamp: vec4f, auxView: vec4f, dstView: vec4f, dstSizeOffset: vec4f, matrixRect: vec4f, tint: vec4f, m0: vec4f, m1: vec4f, m2: vec4f, m3: vec4f, auxClamp: vec4f, bias: vec4f, flags: vec4f, opacity: vec4f };
@group(1) @binding(0) var u_src: texture_2d<f32>;
@group(1) @binding(1) var u_aux: texture_2d<f32>;
@group(1) @binding(2) var u_dst: texture_2d<f32>;
@group(1) @binding(3) var u_linear: sampler;
@group(2) @binding(0) var<uniform> c: C;
struct V { @builtin(position) at: vec4f, @location(0) pos: vec2f };
@vertex fn vs(@location(0) pos: vec2f) -> V {
  var o: V; o.pos = pos;
  let q = (pos - pass_.origin) / pass_.size;
  o.at = vec4f(q.x * 2.0 - 1.0, 1.0 - q.y * 2.0, 0.0, 1.0);
  return o;
}
fn at(p: vec2f, view: vec4f, size: vec2f) -> vec2f { return (p - view.xy) / view.z / size; }
fn inside(p: vec2f, r: vec4f) -> bool { return p.x >= r.x && p.y >= r.y && p.x <= r.z && p.y <= r.w; }
fn aux(p: vec2f) -> f32 { if (inside(p, c.auxClamp)) { return textureSampleLevel(u_aux, u_linear, at(p, c.auxView, c.sizes.zw), 0.0).a; } return 0.0; }
fn lum(v: vec3f) -> f32 { return dot(v, vec3f(0.3, 0.59, 0.11)); }
fn clipColor(v: vec3f) -> vec3f {
  var x = v; let l = lum(x); let n = min(min(x.r, x.g), x.b); let m = max(max(x.r, x.g), x.b);
  if (n < 0.0) { x = l + (x - l) * l / max(l - n, 1e-6); }
  if (m > 1.0) { x = l + (x - l) * (1.0 - l) / max(m - l, 1e-6); }
  return x;
}
fn setLum(v: vec3f, l: f32) -> vec3f { return clipColor(v + (l - lum(v))); }
fn sat(v: vec3f) -> f32 { return max(max(v.r, v.g), v.b) - min(min(v.r, v.g), v.b); }
fn setSat(v: vec3f, s: f32) -> vec3f { let mx = max(max(v.r, v.g), v.b); let mn = min(min(v.r, v.g), v.b); if (mx - mn <= 1e-6) { return vec3f(0.0); } return (v - mn) * s / (mx - mn); }
fn dodge(s: f32, d: f32) -> f32 { if (d <= 0.0) { return 0.0; } if (s >= 1.0) { return 1.0; } return min(1.0, d / (1.0 - s)); }
fn burn(s: f32, d: f32) -> f32 { if (d >= 1.0) { return 1.0; } if (s <= 0.0) { return 0.0; } return 1.0 - min(1.0, (1.0 - d) / s); }
fn softLight(s: f32, d: f32) -> f32 {
  if (s <= 0.5) { return d - (1.0 - 2.0 * s) * d * (1.0 - d); }
  var g = sqrt(max(d, 0.0)); if (d <= 0.25) { g = ((16.0 * d - 12.0) * d + 4.0) * d; }
  return d + (2.0 * s - 1.0) * (g - d);
}
fn hardLight(s: f32, d: f32) -> f32 { if (s <= 0.5) { return d * 2.0 * s; } return 1.0 - (1.0 - d) * (1.0 - (2.0 * s - 1.0)); }
fn blendFn(m: i32, s: vec3f, d: vec3f) -> vec3f {
  switch (m) {
    case 1: { return s * d; }
    case 2: { return s + d - s * d; }
    case 3: { return vec3f(hardLight(d.r, s.r), hardLight(d.g, s.g), hardLight(d.b, s.b)); }
    case 4: { return min(s, d); }
    case 5: { return max(s, d); }
    case 6: { return vec3f(dodge(s.r, d.r), dodge(s.g, d.g), dodge(s.b, d.b)); }
    case 7: { return vec3f(burn(s.r, d.r), burn(s.g, d.g), burn(s.b, d.b)); }
    case 8: { return vec3f(softLight(s.r, d.r), softLight(s.g, d.g), softLight(s.b, d.b)); }
    case 9: { return vec3f(hardLight(s.r, d.r), hardLight(s.g, d.g), hardLight(s.b, d.b)); }
    case 10: { return abs(s - d); }
    case 11: { return s + d - 2.0 * s * d; }
    case 12: { return setLum(setSat(s, sat(d)), lum(d)); }
    case 13: { return setLum(setSat(d, sat(s)), lum(d)); }
    case 14: { return setLum(s, lum(d)); }
    case 15: { return setLum(d, lum(s)); }
    default: { return s; }
  }
}
@fragment fn fs(v: V) -> @location(0) vec4f {
  let p = v.pos - c.dstSizeOffset.zw;
  var s = vec4f(0.0);
  if (inside(p, c.srcClamp)) { s = textureSampleLevel(u_src, u_linear, at(p, c.srcView, c.sizes.xy), 0.0); }
  if (c.flags.x == 1.0) { s *= aux(v.pos); }
  else if (c.flags.x == 2.0) { let a = aux(v.pos); if (s.a > 0.0) { s = vec4f(s.rgb / s.a * a, a); } else { s = vec4f(0.0); } }
  if (c.flags.y == 1.0 && inside(v.pos, c.matrixRect)) {
    var q = vec4f(0.0); if (s.a > 0.0) { q = vec4f(s.rgb / s.a, s.a); }
    let r = clamp(vec4f(dot(c.m0, q), dot(c.m1, q), dot(c.m2, q), dot(c.m3, q)) + c.bias, vec4f(0.0), vec4f(1.0));
    s = vec4f(r.rgb * r.a, r.a);
  }
  if (c.flags.z == 1.0) { s = c.tint * s.a; }
  s *= c.opacity.x;
  let blend = i32(c.flags.w + 0.5);
  if (blend > 0) {
    let d = textureSampleLevel(u_dst, u_linear, at(v.pos, c.dstView, c.dstSizeOffset.xy), 0.0);
    let sa = s.a; let da = d.a;
    if (blend == 19) { let a = max(0.0, sa + da - 1.0); return vec4f(min(vec3f(a), max(vec3f(0.0), s.rgb + d.rgb - vec3f(1.0))), a); }
    var cs = vec3f(0.0); if (sa > 0.0) { cs = s.rgb / sa; }
    var cd = vec3f(0.0); if (da > 0.0) { cd = d.rgb / da; }
    let b = clamp(blendFn(blend, cs, cd), vec3f(0.0), vec3f(1.0));
    return vec4f(s.rgb * (1.0 - da) + d.rgb * (1.0 - sa) + sa * da * b, sa + da - sa * da);
  }
  return s;
}`;
  const WGSL_FULL = `@vertex fn vs(@builtin(vertex_index) i: u32) -> @builtin(position) vec4f { return vec4f(f32(i32(i & 1u) * 4 - 1), f32(i32(i >> 1u) * 4 - 1), 0.0, 1.0); }\n`;
  const WGSL_COPY = WGSL_FULL + `
struct C { srcView: vec4f, srcSize: vec4f, clampTo: vec4f, dstView: vec4f };
@group(0) @binding(0) var<uniform> c: C;
@group(1) @binding(0) var u_src: texture_2d<f32>;
@group(1) @binding(1) var u_linear: sampler;
@fragment fn fs(@builtin(position) at: vec4f) -> @location(0) vec4f {
  let p = c.dstView.xy + at.xy * c.dstView.z;
  if (p.x < c.clampTo.x || p.y < c.clampTo.y || p.x > c.clampTo.z || p.y > c.clampTo.w) { return vec4f(0.0); }
  return textureSampleLevel(u_src, u_linear, (p - c.srcView.xy) / c.srcView.z / c.srcSize.xy, 0.0);
}`;
  const WGSL_BLUR = WGSL_FULL + `
@group(0) @binding(0) var<uniform> c: vec4f;
@group(1) @binding(0) var u_src: texture_2d<f32>;
@fragment fn fs(@builtin(position) at: vec4f) -> @location(0) vec4f {
  let size = vec2i(textureDimensions(u_src)); let p = vec2i(at.xy); let dir = vec2i(c.xy); let radius = i32(c.w);
  var sum = vec4f(0.0); var weights = 0.0; let k = -0.5 / (c.z * c.z);
  for (var i = -radius; i <= radius; i++) {
    let w = exp(f32(i * i) * k); let q = p + dir * i;
    weights += w;
    if (q.x < 0 || q.y < 0 || q.x >= size.x || q.y >= size.y) { continue; }
    sum += textureLoad(u_src, q, 0) * w;
  }
  return sum / weights;
}`;
  const WGSL_MIP = WGSL_FULL + `
@group(0) @binding(0) var u_src: texture_2d<f32>;
@group(0) @binding(1) var u_linear: sampler;
@fragment fn fs(@builtin(position) at: vec4f) -> @location(0) vec4f { return textureSampleLevel(u_src, u_linear, at.xy * 2.0 / vec2f(textureDimensions(u_src)), 0.0); }`;

  // Stencil states by pipe name: [compare, readMask, writeMask, front pass op, back pass op, fail op, colour?].
  const PIPES = {
    normal: ['equal', 0xF0, 0, 'keep', 'keep', 'keep', true],
    evenodd: ['equal', 0xF0, 0x01, 'invert', 'invert', 'keep', false],
    nonzero: ['equal', 0xF0, 0x0F, 'increment-wrap', 'decrement-wrap', 'keep', false],
    cover: ['less', 0xFF, 0x0F, 'replace', 'replace', 'keep', true],
    once: ['equal', 0xFF, 0x0F, 'increment-clamp', 'increment-clamp', 'keep', true],
    clearlow: ['equal', 0xF0, 0x0F, 'replace', 'replace', 'replace', false],
    unclip: ['less', 0xFF, 0xF0, 'replace', 'replace', 'keep', false],
    promote: ['not-equal', 0x0F, 0xFF, 'replace', 'replace', 'keep', false],
  };
  const FACTORS = { 0: ['one', 'one-minus-src-alpha'], 16: ['dst-alpha', 'one-minus-src-alpha'], 17: ['one-minus-dst-alpha', 'one'], 18: ['zero', 'one-minus-src-alpha'], 20: ['one', 'one'],
    21: ['one', 'zero'], 22: ['dst-alpha', 'zero'], 23: ['one-minus-dst-alpha', 'zero'], 24: ['zero', 'src-alpha'], 25: ['one-minus-dst-alpha', 'src-alpha'], 26: ['one-minus-dst-alpha', 'one-minus-src-alpha'] };
  function premultiplied(src) { const d = new Uint8Array(src.length); for (let i = 0; i < d.length; i += 4) { const a = src[i + 3]; if (a === 255) { d[i] = src[i]; d[i + 1] = src[i + 1]; d[i + 2] = src[i + 2]; d[i + 3] = 255; } else if (a) { d[i] = (src[i] * a + 127) / 255; d[i + 1] = (src[i + 1] * a + 127) / 255; d[i + 2] = (src[i + 2] * a + 127) / 255; d[i + 3] = a; } } return d; }
  // The passes each virtual texture lives in, and what a pass reads.
  function lifetimes(passes) {
    passes.forEach((p, k) => {
      if (p.type === 'draw') for (const it of p.items) { if (it.comp) { it.src.last = k; if (it.aux) it.aux.last = k; if (it.dst) it.dst.last = k; } else if (it.tex && it.tex.kind === 'target') it.tex.last = k; }
      else p.src.last = k;
    });
  }

  function webgpuBackend(device, options) {
    const o = Object.assign({ format: 'bgra8unorm', external: true, transient: false }, options);
    const U = GPUBufferUsageBits(), T = GPUTextureUsageBits();
    const queue = device.queue, format = o.format;
    const module = code => device.createShaderModule({ code });
    const FR = 2, VF = 3;
    const passLayout = device.createBindGroupLayout({ entries: [{ binding: 0, visibility: VF, buffer: { type: 'uniform', hasDynamicOffset: true, minBindingSize: 16 } }] });
    const copyLayout = device.createBindGroupLayout({ entries: [{ binding: 0, visibility: FR, buffer: { type: 'uniform', hasDynamicOffset: true, minBindingSize: 64 } }] });
    const compLayout = device.createBindGroupLayout({ entries: [{ binding: 0, visibility: FR, buffer: { type: 'uniform', hasDynamicOffset: true, minBindingSize: 256 } }] });
    const tex = b => ({ binding: b, visibility: FR, texture: {} }), smp = b => ({ binding: b, visibility: FR, sampler: {} });
    const mainTex = device.createBindGroupLayout({ entries: [tex(0), smp(1), tex(2), tex(3), smp(4)] });
    const compTex = device.createBindGroupLayout({ entries: [tex(0), tex(1), tex(2), smp(3)] });
    const srcTex = device.createBindGroupLayout({ entries: [tex(0), smp(1)] });
    const srcOnly = device.createBindGroupLayout({ entries: [tex(0)] });
    const linear = device.createSampler({ minFilter: 'linear', magFilter: 'linear', mipmapFilter: 'linear' });
    const nearest = device.createSampler({ minFilter: 'nearest', magFilter: 'nearest' });
    const mMain = module(WGSL_MAIN), mComp = module(WGSL_COMP), mCopy = module(WGSL_COPY), mBlur = module(WGSL_BLUR), mMip = module(WGSL_MIP);
    const formats = [['float32x2', 0], ['float32x2', 8], ['float32x2', 16], ['float32x4', 24], ['float32x4', 40], ['float32x4', 56], ['float32', 72]];
    const attributes = formats.map(([format, offset], shaderLocation) => ({ format, offset, shaderLocation }));
    const pipelines = new Map();
    function drawPipeline(name) {
      let p = pipelines.get(name);
      if (p) return p;
      const comp = name.startsWith('comp-');
      const [compare, readMask, writeMask, front, back, fail, colour] = PIPES[comp ? 'normal' : name];
      const f = comp ? (name === 'comp-replace' ? null : FACTORS[name.slice(5)]) : FACTORS[0];
      const part = f && { srcFactor: f[0], dstFactor: f[1], operation: 'add' };
      const face = passOp => ({ compare, passOp, failOp: fail, depthFailOp: fail });
      const m = comp ? mComp : mMain;
      p = device.createRenderPipeline({
        layout: device.createPipelineLayout({ bindGroupLayouts: comp ? [passLayout, compTex, compLayout] : [passLayout, mainTex] }),
        vertex: { module: m, entryPoint: 'vs', buffers: [{ arrayStride: STRIDE * 4, attributes: comp ? attributes.slice(0, 1) : attributes }] },
        fragment: { module: m, entryPoint: 'fs', targets: [{ format, writeMask: colour ? 15 : 0, blend: part ? { color: part, alpha: part } : undefined }] },
        primitive: { topology: 'triangle-list' }, multisample: { count: MSAA },
        depthStencil: { format: 'stencil8', stencilFront: face(front), stencilBack: face(back), stencilReadMask: readMask, stencilWriteMask: writeMask },
      });
      pipelines.set(name, p);
      return p;
    }
    const fullPipeline = (m, layouts, fmt) => device.createRenderPipeline({ layout: device.createPipelineLayout({ bindGroupLayouts: layouts }), vertex: { module: m, entryPoint: 'vs' }, fragment: { module: m, entryPoint: 'fs', targets: [{ format: fmt }] }, primitive: { topology: 'triangle-list' } });
    const pCopy = fullPipeline(mCopy, [copyLayout, srcTex], format), pBlur = fullPipeline(mBlur, [passLayout, srcOnly], format), pMip = fullPipeline(mMip, [srcTex], 'rgba8unorm');
    for (const name of Object.keys(PIPES)) drawPipeline(name);
    drawPipeline('comp-0'); drawPipeline('comp-replace');

    let vbo = null, ubo = null, gPass = null, gCopy = null, gComp = null;
    const real = new Map();   // virtual texture id -> { texture, view }
    const groups = new Map();
    let blank = null;
    const wrap = texture => ({ texture, view: texture.createView(), key: ++serial });
    let serial = 0;
    function makeTexture(w, h, usage, fmt, samples, mips) { return wrap(device.createTexture({ size: [w, h], format: fmt || format, usage, sampleCount: samples || 1, mipLevelCount: mips || 1 })); }
    // Targets by size and kind, kept while in use lately.
    const pool = [];
    let frameNo = 0;
    function acquire(kind, w, h) {
      for (let k = pool.length - 1; k >= 0; k--) { const t = pool[k]; if (t.kind === kind && t.w === w && t.h === h) { pool.splice(k, 1); return t; } }
      const A = T.RENDER_ATTACHMENT, transient = o.transient && T.TRANSIENT_ATTACHMENT ? T.TRANSIENT_ATTACHMENT : 0;
      const t = kind === 'msaa' ? Object.assign(makeTexture(w, h, A | transient, format, MSAA), { stencil: makeTexture(w, h, A | transient, 'stencil8', MSAA) }) : makeTexture(w, h, A | T.TEXTURE_BINDING, format, 1);
      return Object.assign(t, { kind, w, h });
    }
    function release(t) { t.frame = frameNo; pool.push(t); }
    function trim() {
      for (let k = pool.length - 1; k >= 0; k--) if (frameNo - pool[k].frame > 60 || pool.length > 48) { const t = pool.splice(k, 1)[0]; t.texture.destroy(); if (t.stencil) t.stencil.texture.destroy(); }
      if (groups.size > 2000) groups.clear();
    }
    function upload(texture, canvas, x, y, w, h) {
      if (o.external) try { queue.copyExternalImageToTexture({ source: canvas, origin: [x, y] }, { texture, origin: [x, y], premultipliedAlpha: true }, [w, h]); return; } catch (e) { o.external = false; }
      queue.writeTexture({ texture, origin: [x, y] }, premultiplied(canvas.getContext('2d').getImageData(x, y, w, h).data), { bytesPerRow: w * 4 }, [w, h]);
    }
    const uploadUsage = T.TEXTURE_BINDING | T.COPY_DST | T.RENDER_ATTACHMENT;
    function resident(v) {   // atlas and ramp pages, images: real on first use
      let r = real.get(v.id);
      if (r) return r;
      const mips = v.mips ? 1 + Math.floor(Math.log2(Math.max(v.w, v.h))) : 1;
      r = makeTexture(v.w, v.h, uploadUsage, 'rgba8unorm', 1, mips);
      real.set(v.id, r); r.v = v;
      if (v.canvas && v.kind === 'image') upload(r.texture, v.canvas, 0, 0, v.w, v.h);
      else if (v.pixels) queue.writeTexture({ texture: r.texture }, premultiplied(v.pixels), { bytesPerRow: v.w * 4 }, [v.w, v.h]);
      if (mips > 1) {
        const enc = device.createCommandEncoder();
        for (let k = 1; k < mips; k++) {
          const p = enc.beginRenderPass({ colorAttachments: [{ view: r.texture.createView({ baseMipLevel: k, mipLevelCount: 1 }), loadOp: 'clear', storeOp: 'store' }] });
          p.setPipeline(pMip);
          p.setBindGroup(0, device.createBindGroup({ layout: srcTex, entries: [{ binding: 0, resource: r.texture.createView({ baseMipLevel: k - 1, mipLevelCount: 1 }) }, { binding: 1, resource: linear }] }));
          p.draw(3); p.end();
        }
        queue.submit([enc.finish()]);
      }
      return r;
    }
    function group(key, make) { let g = groups.get(key); if (!g) { g = make(); groups.set(key, g); } return g; }
    const buffer = (size, usage) => device.createBuffer({ size, usage });
    // Runs a frame into `out`, a view of a texture of the frame's size and this format.
    function run(frame, out) {
      frameNo++;
      if (!blank) { blank = makeTexture(1, 1, uploadUsage, 'rgba8unorm'); }
      const vBytes = Math.max(4, frame.floats * 4), uBytes = frame.slots * 256;
      if (!vbo || vbo.size < vBytes) { if (vbo) vbo.destroy(); vbo = buffer(Math.ceil(vBytes * 1.5 / 256) * 256, U.VERTEX | U.COPY_DST); }
      if (!ubo || ubo.size < uBytes) {
        if (ubo) ubo.destroy(); ubo = buffer(Math.ceil(uBytes * 1.5 / 256) * 256, U.UNIFORM | U.COPY_DST);
        const g = (layout, size) => device.createBindGroup({ layout, entries: [{ binding: 0, resource: { buffer: ubo, size } }] });
        gPass = g(passLayout, 16); gCopy = g(copyLayout, 64); gComp = g(compLayout, 256);
      }
      if (frame.floats) queue.writeBuffer(vbo, 0, frame.verts.buffer, frame.verts.byteOffset, frame.floats * 4);
      queue.writeBuffer(ubo, 0, frame.uniforms.buffer, frame.uniforms.byteOffset, uBytes);
      lifetimes(frame.passes);
      const resolveView = v => v.kind === "target" ? v.real : resident(v);
      // Pages first: their uploads are queued before the frame's commands.
      const seen = new Set();
      for (const p of frame.passes) if (p.type === 'draw') for (const it of p.items) for (const pg of [it.atlas, it.ramp]) if (pg && !seen.has(pg)) {
        seen.add(pg);
        const r = resident(pg);
        if (pg.kind === 'atlas' && pg.dirty) { const d = pg.dirty; pg.dirty = null; const w = Math.min(ATLAS_MAX, d.x1) - d.x0, h = Math.min(ATLAS_MAX, d.y1) - d.y0; upload(r.texture, pg.canvas, d.x0, d.y0, w, h); }
        if (pg.kind === 'ramp' && pg.hi >= pg.lo) { queue.writeTexture({ texture: r.texture, origin: [0, pg.lo] }, pg.data, { offset: pg.lo * pg.w * 4, bytesPerRow: pg.w * 4 }, [pg.w, pg.hi - pg.lo + 1]); pg.lo = pg.h; pg.hi = -1; }
      }
      const enc = device.createCommandEncoder();
      const done = (v, k) => { if (v && v.last === k && v.real) { release(v.real); v.real = null; } };
      frame.passes.forEach((p, k) => {
        if (p.type !== 'draw') {
          p.out.real = acquire('temp', p.out.w, p.out.h);
          const rp = enc.beginRenderPass({ colorAttachments: [{ view: p.out.real.view, loadOp: 'clear', storeOp: 'store' }] });
          const src = p.src.real;
          if (p.type === 'copy') { rp.setPipeline(pCopy); rp.setBindGroup(0, gCopy, [p.u * 256]); rp.setBindGroup(1, group('s' + src.key, () => device.createBindGroup({ layout: srcTex, entries: [{ binding: 0, resource: src.view }, { binding: 1, resource: linear }] }))); }
          else { rp.setPipeline(pBlur); rp.setBindGroup(0, gPass, [p.u * 256]); rp.setBindGroup(1, group('b' + src.key, () => device.createBindGroup({ layout: srcOnly, entries: [{ binding: 0, resource: src.view }] }))); }
          rp.draw(3); rp.end();
          done(p.src, k);
          return;
        }
        if (!p.ms.real) p.ms.real = acquire('msaa', p.ms.w, p.ms.h);
        const ms = p.ms.real;
        if (p.out) p.out.real = acquire('target', p.out.w, p.out.h);
        const load = p.first ? 'clear' : 'load', store = p.last ? 'discard' : 'store';
        const rp = enc.beginRenderPass({
          colorAttachments: [{ view: ms.view, resolveTarget: p.out ? p.out.real.view : out, loadOp: load, storeOp: store, clearValue: [0, 0, 0, 0] }],
          depthStencilAttachment: { view: ms.stencil.view, stencilLoadOp: load, stencilStoreOp: store, stencilClearValue: 0 },
        });
        rp.setVertexBuffer(0, vbo);
        rp.setBindGroup(0, gPass, [p.u * 256]);
        let pipe = null, ref = -1, sc = null, bound = null;
        for (const it of p.items) {
          if (it.pipe !== pipe) { pipe = it.pipe; rp.setPipeline(drawPipeline(pipe)); }
          if (it.ref !== ref) { ref = it.ref; rp.setStencilReference(ref); }
          if (it.sc !== sc) {
            sc = it.sc;
            if (sc) {
              const x0 = Math.min(p.ms.w, Math.max(0, sc.x0 - p.crop.x0)), y0 = Math.min(p.ms.h, Math.max(0, sc.y0 - p.crop.y0));
              rp.setScissorRect(x0, y0, Math.max(0, Math.min(p.ms.w, sc.x1 - p.crop.x0) - x0), Math.max(0, Math.min(p.ms.h, sc.y1 - p.crop.y0) - y0));
            } else rp.setScissorRect(0, 0, p.ms.w, p.ms.h);
          }
          let g;
          if (it.comp) {
            const s = it.src.real, a = it.aux ? it.aux.real : blank, d = it.dst ? it.dst.real : blank;
            g = group('c' + s.key + ',' + a.key + ',' + d.key, () => device.createBindGroup({ layout: compTex, entries: [{ binding: 0, resource: s.view }, { binding: 1, resource: a.view }, { binding: 2, resource: d.view }, { binding: 3, resource: linear }] }));
            rp.setBindGroup(2, gComp, [it.u * 256]);
          } else {
            const t = it.tex ? resolveView(it.tex) : blank, r = it.ramp ? resident(it.ramp) : blank, a = it.atlas ? resident(it.atlas) : blank;
            g = group('m' + t.key + ',' + (it.nearest ? 1 : 0) + ',' + r.key + ',' + a.key, () => device.createBindGroup({ layout: mainTex, entries: [{ binding: 0, resource: t.view }, { binding: 1, resource: it.nearest ? nearest : linear }, { binding: 2, resource: r.view }, { binding: 3, resource: a.view }, { binding: 4, resource: linear }] }));
          }
          if (g !== bound) { bound = g; rp.setBindGroup(1, g); }
          rp.draw(it.count, 1, it.first, 0);
        }
        rp.end();
        if (p.last) { release(ms); p.ms.real = null; }
        for (const it of p.items) { if (it.comp) { done(it.src, k); done(it.aux, k); done(it.dst, k); } else if (it.tex && it.tex.kind === 'target') done(it.tex, k); }
        if (p.out && p.out.last === undefined) { release(p.out.real); p.out.real = null; }
      });
      queue.submit([enc.finish()]);
      for (const v of frame.frameImages.concat(frame.retired)) { const r = real.get(v.id); if (r) { r.texture.destroy(); real.delete(v.id); } }
      if (frameNo % 60 === 0) for (const [id, r] of real) if (r.v && r.v.dead) { r.texture.destroy(); real.delete(id); }
      trim();
    }
    return { run, finished: () => queue.onSubmittedWorkDone(), format };
  }
  const ATLAS_MAX = 2048;
  function GPUBufferUsageBits() { return root.GPUBufferUsage || { COPY_SRC: 4, COPY_DST: 8, VERTEX: 32, UNIFORM: 64, STORAGE: 128, MAP_READ: 1 }; }
  function GPUTextureUsageBits() { return root.GPUTextureUsage || { COPY_SRC: 1, COPY_DST: 2, TEXTURE_BINDING: 4, STORAGE_BINDING: 8, RENDER_ATTACHMENT: 16 }; }

  // ---------------------------------------------------------------------------------------
  // The WebGL2 backend: the same graph. Textures are top down as in WebGPU (the projection is
  // flipped when drawing into them); only the root, which the canvas shows, is bottom up.
  const GLSL_VS = `#version 300 es
  precision highp float;
  in vec2 a_pos; in vec2 a_tex; in vec2 a_local; in vec4 a_color; in vec4 a_p0; in vec4 a_p1; in float a_kind;
  uniform vec4 u_pass; uniform float u_up;
  out vec2 v_pos; out vec2 v_tex; out vec2 v_local; out vec4 v_color; out vec4 v_p0; out vec4 v_p1; flat out int v_kind;
  void main() {
    v_pos = a_pos; v_tex = a_tex; v_local = a_local; v_color = a_color; v_p0 = a_p0; v_p1 = a_p1; v_kind = int(a_kind + 0.5);
    vec2 q = (a_pos - u_pass.xy) / u_pass.zw;
    gl_Position = vec4(q.x * 2.0 - 1.0, (1.0 - q.y * 2.0) * u_up, 0.0, 1.0);
  }`;
  const GLSL_MAIN = `#version 300 es
  precision highp float;
  in vec2 v_pos; in vec2 v_tex; in vec2 v_local; in vec4 v_color; in vec4 v_p0; in vec4 v_p1; flat in int v_kind;
  uniform sampler2D u_tex; uniform sampler2D u_ramp; uniform sampler2D u_atlas;
  uniform vec2 u_rampSize;
  out vec4 o;
  const float TAU = 6.283185307179586;
  vec4 gradient() {
    int type = int(v_p1.w + 0.5);
    vec2 p = v_local;
    float t = 0.0;
    if (type == 0) {
      vec2 d = v_p0.zw - v_p0.xy;
      float dd = dot(d, d);
      if (dd <= 0.0) return vec4(0.0);
      t = dot(p - v_p0.xy, d) / dd;
    } else if (type == 1) {
      // Two circles (Canvas2D's createRadialGradient): the largest t whose circle passes through p with r(t) >= 0.
      vec2 c0 = v_p0.xy, c1 = v_p0.zw; float r0 = v_p1.x, r1 = v_p1.y;
      vec2 cd = c1 - c0; float dr = r1 - r0; vec2 pd = p - c0;
      float a = dot(cd, cd) - dr * dr;
      float b = dot(pd, cd) + r0 * dr;
      float c = dot(pd, pd) - r0 * r0;
      if (abs(a) < 1e-6) {
        if (abs(b) < 1e-9) return vec4(0.0);
        t = c / (2.0 * b);
        if (r0 + t * dr < 0.0) return vec4(0.0);
      } else {
        float disc = b * b - a * c;
        if (disc < 0.0) return vec4(0.0);
        float s = sqrt(disc);
        float t1 = (b + s) / a, t2 = (b - s) / a;
        float hi = max(t1, t2), lo = min(t1, t2);
        if (r0 + hi * dr >= 0.0) t = hi; else if (r0 + lo * dr >= 0.0) t = lo; else return vec4(0.0);
      }
    } else if (type == 2) {
      vec2 d = p - v_p0.xy;
      t = fract((atan(d.y, d.x) - v_p0.z) / TAU);
    } else {
      // Elliptical: concentric circles in a space squashed vertically about the centre.
      vec2 q = vec2(p.x - v_p0.x, (p.y - v_p0.y) / v_p1.z);
      float dr = v_p1.y - v_p1.x;
      if (abs(dr) < 1e-9) return vec4(0.0);
      t = (length(q) - v_p1.x) / dr;
    }
    t = clamp(t, 0.0, 1.0);
    vec4 c = texture(u_ramp, vec2((t * (u_rampSize.x - 1.0) + 0.5) / u_rampSize.x, (v_color.r + 0.5) / u_rampSize.y));
    return vec4(c.rgb * c.a, c.a) * v_color.a;
  }
  void main() {
    if (v_kind == 0) { o = v_color; }
    else if (v_kind == 1) {
      vec2 q = abs(v_pos - v_p0.xy) - v_p0.zw + v_p1.x;
      float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - v_p1.x;
      o = v_color * clamp(0.5 - d, 0.0, 1.0);
    }
    else if (v_kind == 2) { o = texture(u_tex, v_tex) * v_color.a; }
    else if (v_kind == 3) { o = v_color * texture(u_tex, v_tex).a; }
    else if (v_kind == 4) { o = gradient(); }
    else if (v_kind == 5) { o = gradient() * texture(u_tex, v_tex).a; }
    else if (v_kind == 6) { o = texture(u_atlas, v_tex) * v_color.a; }
    else { o = gradient() * texture(u_atlas, v_tex).a; }
  }`;
  const GLSL_COMP = `#version 300 es
  precision highp float;
  in vec2 v_pos;
  uniform sampler2D u_src; uniform sampler2D u_aux; uniform sampler2D u_dst;
  uniform vec4 U[16];
  out vec4 o;
  vec4 fetch(sampler2D t, vec4 view, vec2 size, vec2 p) { vec2 q = (p - view.xy) / view.z / size; if (view.w > 0.5) q.y = 1.0 - q.y; return texture(t, q); }
  float lum(vec3 c) { return dot(c, vec3(0.3, 0.59, 0.11)); }
  vec3 clipColor(vec3 c) {
    float l = lum(c); float n = min(min(c.r, c.g), c.b); float x = max(max(c.r, c.g), c.b);
    if (n < 0.0) c = l + (c - l) * l / max(l - n, 1e-6);
    if (x > 1.0) c = l + (c - l) * (1.0 - l) / max(x - l, 1e-6);
    return c;
  }
  vec3 setLum(vec3 c, float l) { return clipColor(c + (l - lum(c))); }
  float sat(vec3 c) { return max(max(c.r, c.g), c.b) - min(min(c.r, c.g), c.b); }
  vec3 setSat(vec3 c, float s) {
    float mx = max(max(c.r, c.g), c.b), mn = min(min(c.r, c.g), c.b);
    if (mx - mn <= 1e-6) return vec3(0.0);
    return (c - mn) * s / (mx - mn);
  }
  float dodge(float s, float d) { if (d <= 0.0) return 0.0; if (s >= 1.0) return 1.0; return min(1.0, d / (1.0 - s)); }
  float burn(float s, float d) { if (d >= 1.0) return 1.0; if (s <= 0.0) return 0.0; return 1.0 - min(1.0, (1.0 - d) / s); }
  float softLight(float s, float d) {
    if (s <= 0.5) return d - (1.0 - 2.0 * s) * d * (1.0 - d);
    float g = d <= 0.25 ? ((16.0 * d - 12.0) * d + 4.0) * d : sqrt(d);
    return d + (2.0 * s - 1.0) * (g - d);
  }
  float hardLight(float s, float d) { return s <= 0.5 ? d * 2.0 * s : 1.0 - (1.0 - d) * (1.0 - (2.0 * s - 1.0)); }
  vec3 blendFn(int m, vec3 s, vec3 d) {
    if (m == 1) return s * d;
    if (m == 2) return s + d - s * d;
    if (m == 3) return vec3(hardLight(d.r, s.r), hardLight(d.g, s.g), hardLight(d.b, s.b));
    if (m == 4) return min(s, d);
    if (m == 5) return max(s, d);
    if (m == 6) return vec3(dodge(s.r, d.r), dodge(s.g, d.g), dodge(s.b, d.b));
    if (m == 7) return vec3(burn(s.r, d.r), burn(s.g, d.g), burn(s.b, d.b));
    if (m == 8) return vec3(softLight(s.r, d.r), softLight(s.g, d.g), softLight(s.b, d.b));
    if (m == 9) return vec3(hardLight(s.r, d.r), hardLight(s.g, d.g), hardLight(s.b, d.b));
    if (m == 10) return abs(s - d);
    if (m == 11) return s + d - 2.0 * s * d;
    if (m == 12) return setLum(setSat(s, sat(d)), lum(d));
    if (m == 13) return setLum(setSat(d, sat(s)), lum(d));
    if (m == 14) return setLum(s, lum(d));
    if (m == 15) return setLum(d, lum(s));
    return s;
  }
  bool inside(vec2 p, vec4 r) { return p.x >= r.x && p.y >= r.y && p.x <= r.z && p.y <= r.w; }
  float aux() { return inside(v_pos, U[12]) ? fetch(u_aux, U[3], U[1].zw, v_pos).a : 0.0; }
  void main() {
    vec2 p = v_pos - U[5].zw;
    vec4 s = inside(p, U[2]) ? fetch(u_src, U[0], U[1].xy, p) : vec4(0.0);
    if (U[14].x == 1.0) s *= aux();
    else if (U[14].x == 2.0) { float a = aux(); s = s.a > 0.0 ? vec4(s.rgb / s.a * a, a) : vec4(0.0); }
    if (U[14].y == 1.0 && inside(v_pos, U[6])) {
      vec4 q = s.a > 0.0 ? vec4(s.rgb / s.a, s.a) : vec4(0.0);
      vec4 r = clamp(vec4(dot(U[8], q), dot(U[9], q), dot(U[10], q), dot(U[11], q)) + U[13], 0.0, 1.0);
      s = vec4(r.rgb * r.a, r.a);
    }
    if (U[14].z == 1.0) s = U[7] * s.a;
    s *= U[15].x;
    int blend = int(U[14].w + 0.5);
    if (blend > 0) {
      vec4 d = fetch(u_dst, U[4], U[5].xy, v_pos);
      float sa = s.a, da = d.a;
      if (blend == 19) { float a = max(0.0, sa + da - 1.0); o = vec4(min(vec3(a), max(vec3(0.0), s.rgb + d.rgb - vec3(1.0))), a); return; }
      vec3 cs = sa > 0.0 ? s.rgb / sa : vec3(0.0), cd = da > 0.0 ? d.rgb / da : vec3(0.0);
      vec3 b = clamp(blendFn(blend, cs, cd), 0.0, 1.0);
      o = vec4(s.rgb * (1.0 - da) + d.rgb * (1.0 - sa) + sa * da * b, sa + da - sa * da); return;
    }
    o = s;
  }`;
  const GLSL_FULL = `#version 300 es
  void main() { gl_Position = vec4(float(gl_VertexID & 1) * 4.0 - 1.0, float(gl_VertexID >> 1) * 4.0 - 1.0, 0.0, 1.0); }`;
  const GLSL_COPY = `#version 300 es
  precision highp float;
  uniform sampler2D u_src; uniform vec4 U[4]; out vec4 o;
  void main() {
    vec2 p = U[3].xy + gl_FragCoord.xy * U[3].z;
    if (p.x < U[2].x || p.y < U[2].y || p.x > U[2].z || p.y > U[2].w) { o = vec4(0.0); return; }
    vec2 q = (p - U[0].xy) / U[0].z / U[1].xy; if (U[0].w > 0.5) q.y = 1.0 - q.y;
    o = texture(u_src, q);
  }`;
  const GLSL_BLUR = `#version 300 es
  precision highp float;
  uniform sampler2D u_src; uniform vec4 U[1]; out vec4 o;
  void main() {
    ivec2 size = textureSize(u_src, 0), p = ivec2(gl_FragCoord.xy), dir = ivec2(U[0].xy); int radius = int(U[0].w);
    vec4 sum = vec4(0.0); float weights = 0.0, k = -0.5 / (U[0].z * U[0].z);
    for (int i = -radius; i <= radius; i++) {
      float w = exp(float(i * i) * k); ivec2 q = p + dir * i;
      weights += w;
      if (q.x < 0 || q.y < 0 || q.x >= size.x || q.y >= size.y) continue;
      sum += texelFetch(u_src, q, 0) * w;
    }
    o = sum / weights;
  }`;
  function webglBackend(gl) {
    const compile = (type, source) => { const s = gl.createShader(type); gl.shaderSource(s, source); gl.compileShader(s); if (!gl.getShaderParameter(s, gl.COMPILE_STATUS)) throw new Error('shader: ' + gl.getShaderInfoLog(s)); return s; };
    const program = (vs, fs, samplers) => {
      const p = gl.createProgram();
      gl.attachShader(p, compile(gl.VERTEX_SHADER, vs)); gl.attachShader(p, compile(gl.FRAGMENT_SHADER, fs));
      ['a_pos', 'a_tex', 'a_local', 'a_color', 'a_p0', 'a_p1', 'a_kind'].forEach((n, k) => gl.bindAttribLocation(p, k, n));
      gl.linkProgram(p);
      if (!gl.getProgramParameter(p, gl.LINK_STATUS)) throw new Error('link: ' + gl.getProgramInfoLog(p));
      gl.useProgram(p);
      samplers.forEach((n, k) => { const l = gl.getUniformLocation(p, n); if (l) gl.uniform1i(l, k); });
      return { p, U: gl.getUniformLocation(p, 'U'), pass: gl.getUniformLocation(p, 'u_pass'), up: gl.getUniformLocation(p, 'u_up'), stamp: -1 };
    };
    const main = program(GLSL_VS, GLSL_MAIN, ['u_tex', 'u_ramp', 'u_atlas']); gl.uniform2f(gl.getUniformLocation(main.p, 'u_rampSize'), 1024, 256);
    const comp = program(GLSL_VS, GLSL_COMP, ['u_src', 'u_aux', 'u_dst']), copy = program(GLSL_FULL, GLSL_COPY, ['u_src']), blurP = program(GLSL_FULL, GLSL_BLUR, ['u_src']);
    const vbo = gl.createBuffer(), vao = gl.createVertexArray(), none = gl.createVertexArray();
    gl.bindVertexArray(vao); gl.bindBuffer(gl.ARRAY_BUFFER, vbo);
    let off = 0; [2, 2, 2, 4, 4, 4, 1].forEach((n, k) => { gl.enableVertexAttribArray(k); gl.vertexAttribPointer(k, n, gl.FLOAT, false, STRIDE * 4, off * 4); off += n; });
    const sampler = (f, mip) => { const s = gl.createSampler(); gl.samplerParameteri(s, gl.TEXTURE_MIN_FILTER, mip || f); gl.samplerParameteri(s, gl.TEXTURE_MAG_FILTER, f); gl.samplerParameteri(s, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE); gl.samplerParameteri(s, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE); return s; };
    const linear = sampler(gl.LINEAR), mipmapped = sampler(gl.LINEAR, gl.LINEAR_MIPMAP_LINEAR), nearest = sampler(gl.NEAREST);
    const samples = Math.min(MSAA, gl.getParameter(gl.MAX_SAMPLES));
    const real = new Map(), pool = [];
    let frameNo = 0;
    const storage = (w, h, levels) => { const t = gl.createTexture(); gl.activeTexture(gl.TEXTURE0); gl.bindTexture(gl.TEXTURE_2D, t); gl.texStorage2D(gl.TEXTURE_2D, levels || 1, gl.RGBA8, w, h); return t; };
    const COMPARE = { equal: gl.EQUAL, less: gl.LESS, 'not-equal': gl.NOTEQUAL };
    const OP = { keep: gl.KEEP, invert: gl.INVERT, replace: gl.REPLACE, 'increment-wrap': gl.INCR_WRAP, 'decrement-wrap': gl.DECR_WRAP, 'increment-clamp': gl.INCR };
    const F = { one: gl.ONE, zero: gl.ZERO, 'one-minus-src-alpha': gl.ONE_MINUS_SRC_ALPHA, 'src-alpha': gl.SRC_ALPHA, 'dst-alpha': gl.DST_ALPHA, 'one-minus-dst-alpha': gl.ONE_MINUS_DST_ALPHA };
    function acquire(kind, w, h) {
      for (let k = pool.length - 1; k >= 0; k--) { const t = pool[k]; if (t.kind === kind && t.w === w && t.h === h) { pool.splice(k, 1); return t; } }
      const t = { kind, w, h, fb: gl.createFramebuffer() };
      if (kind === 'msaa') {
        const rb = f => { const r = gl.createRenderbuffer(); gl.bindRenderbuffer(gl.RENDERBUFFER, r); gl.renderbufferStorageMultisample(gl.RENDERBUFFER, samples, f, w, h); return r; };
        t.color = rb(gl.RGBA8); t.stencil = rb(gl.DEPTH24_STENCIL8);
        gl.bindFramebuffer(gl.FRAMEBUFFER, t.fb);
        gl.framebufferRenderbuffer(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.RENDERBUFFER, t.color); gl.framebufferRenderbuffer(gl.FRAMEBUFFER, gl.DEPTH_STENCIL_ATTACHMENT, gl.RENDERBUFFER, t.stencil);
      } else { t.tex = storage(w, h); gl.bindFramebuffer(gl.FRAMEBUFFER, t.fb); gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, t.tex, 0); }
      return t;
    }
    function release(t) { t.frame = frameNo; pool.push(t); }
    function drop(t) { gl.deleteFramebuffer(t.fb); if (t.tex) gl.deleteTexture(t.tex); if (t.color) { gl.deleteRenderbuffer(t.color); gl.deleteRenderbuffer(t.stencil); } }
    function resident(v) {
      let r = real.get(v.id);
      if (r) return r;
      const mips = v.mips ? 1 + Math.floor(Math.log2(Math.max(v.w, v.h))) : 1;
      r = { tex: storage(v.w, v.h, mips), v, mips: mips > 1 };
      real.set(v.id, r);
      gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL, true);
      if (v.canvas && v.kind === 'image') gl.texSubImage2D(gl.TEXTURE_2D, 0, 0, 0, gl.RGBA, gl.UNSIGNED_BYTE, v.canvas);
      else if (v.pixels) gl.texSubImage2D(gl.TEXTURE_2D, 0, 0, 0, v.w, v.h, gl.RGBA, gl.UNSIGNED_BYTE, new Uint8Array(v.pixels.buffer, v.pixels.byteOffset, v.pixels.byteLength));
      if (mips > 1) gl.generateMipmap(gl.TEXTURE_2D);
      return r;
    }
    const bindTex = (unit, t, s) => { gl.activeTexture(gl.TEXTURE0 + unit); gl.bindTexture(gl.TEXTURE_2D, t); gl.bindSampler(unit, s); };
    const blank = storage(1, 1);
    function run(frame) {
      frameNo++;
      gl.bindVertexArray(vao); gl.bindBuffer(gl.ARRAY_BUFFER, vbo);
      gl.bufferData(gl.ARRAY_BUFFER, frame.verts.subarray(0, frame.floats), gl.STREAM_DRAW);
      lifetimes(frame.passes);
      const seen = new Set();
      for (const p of frame.passes) if (p.type === 'draw') for (const it of p.items) for (const pg of [it.atlas, it.ramp]) if (pg && !seen.has(pg)) {
        seen.add(pg);
        const r = resident(pg);
        gl.activeTexture(gl.TEXTURE0); gl.bindTexture(gl.TEXTURE_2D, r.tex);
        if (pg.kind === 'atlas' && pg.dirty) { const d = pg.dirty; pg.dirty = null; const w = Math.min(ATLAS_MAX, d.x1) - d.x0, h = Math.min(ATLAS_MAX, d.y1) - d.y0; gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL, true); gl.texSubImage2D(gl.TEXTURE_2D, 0, d.x0, d.y0, w, h, gl.RGBA, gl.UNSIGNED_BYTE, pg.ctx.getImageData(d.x0, d.y0, w, h).data); }
        if (pg.kind === 'ramp' && pg.hi >= pg.lo) { gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL, false); gl.texSubImage2D(gl.TEXTURE_2D, 0, 0, pg.lo, pg.w, pg.hi - pg.lo + 1, gl.RGBA, gl.UNSIGNED_BYTE, pg.data.subarray(pg.lo * pg.w * 4, (pg.hi + 1) * pg.w * 4)); pg.lo = pg.h; pg.hi = -1; }
      }
      const done = (v, k) => { if (v && v.last === k && v.real) { release(v.real); v.real = null; } };
      const U = (u, n) => frame.uniforms.subarray(u * SLOT, u * SLOT + n * 4);
      frame.passes.forEach((p, k) => {
        if (p.type !== 'draw') {
          p.out.real = acquire('temp', p.out.w, p.out.h);
          const g = p.type === 'copy' ? copy : blurP;
          gl.bindFramebuffer(gl.FRAMEBUFFER, p.out.real.fb); gl.viewport(0, 0, p.out.w, p.out.h);
          gl.disable(gl.SCISSOR_TEST); gl.disable(gl.STENCIL_TEST); gl.disable(gl.BLEND); gl.colorMask(true, true, true, true);
          gl.useProgram(g.p); gl.uniform4fv(g.U, U(p.u, p.type === 'copy' ? 4 : 1));
          bindTex(0, p.src.real.tex, linear);
          gl.bindVertexArray(none); gl.drawArrays(gl.TRIANGLES, 0, 3);
          done(p.src, k); return;
        }
        if (!p.ms.real) p.ms.real = acquire('msaa', p.ms.w, p.ms.h);
        const ms = p.ms.real, w = p.ms.w, h = p.ms.h;
        gl.bindFramebuffer(gl.FRAMEBUFFER, ms.fb); gl.viewport(0, 0, w, h); gl.bindVertexArray(vao);
        gl.disable(gl.SCISSOR_TEST); gl.enable(gl.STENCIL_TEST); gl.enable(gl.BLEND);
        if (p.first) { gl.colorMask(true, true, true, true); gl.stencilMask(0xFF); gl.clearColor(0, 0, 0, 0); gl.clearStencil(0); gl.clear(gl.COLOR_BUFFER_BIT | gl.STENCIL_BUFFER_BIT); }
        let pipe = null, ref = -1, sc = null, prog = null;
        for (const it of p.items) {
          const g = it.comp ? comp : main;
          if (g !== prog) { prog = g; gl.useProgram(g.p); gl.uniform4fv(g.pass, U(p.u, 1)); gl.uniform1f(g.up, p.root ? 1 : -1); }
          if (it.pipe !== pipe || it.ref !== ref) {
            const isComp = it.comp, [compare, readMask, writeMask, front, back, fail, colour] = PIPES[isComp ? 'normal' : it.pipe];
            if (it.pipe !== pipe) {
              gl.colorMask(colour, colour, colour, colour); gl.stencilMask(writeMask);
              if (front === back) gl.stencilOp(OP[fail], OP[fail], OP[front]); else { gl.stencilOpSeparate(gl.FRONT, OP[fail], OP[fail], OP[front]); gl.stencilOpSeparate(gl.BACK, OP[fail], OP[fail], OP[back]); }
              const f = isComp ? (it.pipe === 'comp-replace' ? FACTORS[21] : FACTORS[it.pipe.slice(5)]) : FACTORS[0];
              gl.blendFunc(F[f[0]], F[f[1]]);
            }
            gl.stencilFunc(COMPARE[compare], it.ref, readMask);
            pipe = it.pipe; ref = it.ref;
          }
          if (it.sc !== sc) {
            sc = it.sc;
            if (sc) {
              const x0 = sc.x0 - p.crop.x0, x1 = sc.x1 - p.crop.x0, y0 = sc.y0 - p.crop.y0, y1 = sc.y1 - p.crop.y0;
              gl.enable(gl.SCISSOR_TEST); gl.scissor(x0, p.root ? h - y1 : y0, x1 - x0, y1 - y0);
            } else gl.disable(gl.SCISSOR_TEST);
          }
          if (it.comp) {
            gl.uniform4fv(comp.U, U(it.u, 16));
            bindTex(0, it.src.real.tex, linear); bindTex(1, it.aux ? it.aux.real.tex : blank, linear); bindTex(2, it.dst ? it.dst.real.tex : blank, linear);
          } else {
            if (it.tex) { const t = it.tex.kind === 'target' ? it.tex.real : resident(it.tex); bindTex(0, t.tex, it.nearest ? nearest : t.mips ? mipmapped : linear); }
            else bindTex(0, blank, linear);
            bindTex(1, it.ramp ? resident(it.ramp).tex : blank, linear); bindTex(2, it.atlas ? resident(it.atlas).tex : blank, linear);
          }
          gl.drawArrays(gl.TRIANGLES, it.first, it.count);
        }
        gl.disable(gl.SCISSOR_TEST); gl.colorMask(true, true, true, true);
        if (p.out) p.out.real = acquire('target', p.out.w, p.out.h);
        gl.bindFramebuffer(gl.READ_FRAMEBUFFER, ms.fb); gl.bindFramebuffer(gl.DRAW_FRAMEBUFFER, p.out ? p.out.real.fb : null);
        gl.blitFramebuffer(0, 0, w, h, 0, 0, w, h, gl.COLOR_BUFFER_BIT, gl.NEAREST);
        if (p.last) { gl.invalidateFramebuffer(gl.READ_FRAMEBUFFER, [gl.COLOR_ATTACHMENT0, gl.DEPTH_STENCIL_ATTACHMENT]); release(ms); p.ms.real = null; }
        for (const it of p.items) { if (it.comp) { done(it.src, k); done(it.aux, k); done(it.dst, k); } else if (it.tex && it.tex.kind === 'target') done(it.tex, k); }
        if (p.out && p.out.last === undefined) { release(p.out.real); p.out.real = null; }
      });
      for (const v of frame.frameImages.concat(frame.retired)) { const r = real.get(v.id); if (r) { gl.deleteTexture(r.tex); real.delete(v.id); } }
      if (frameNo % 60 === 0) for (const [id, r] of real) if (r.v.dead) { gl.deleteTexture(r.tex); real.delete(id); }
      for (let k = pool.length - 1; k >= 0; k--) if (frameNo - pool[k].frame > 60 || pool.length > 48) drop(pool.splice(k, 1)[0]);
    }
    return { run, finished: () => { const px = new Uint8Array(4); gl.bindFramebuffer(gl.FRAMEBUFFER, null); gl.readPixels(0, 0, 1, 1, gl.RGBA, gl.UNSIGNED_BYTE, px); } };
  }

  root.SwiftUIWebDeferred = { createFrontend, webgpuBackend, webglBackend };
})(globalThis);
