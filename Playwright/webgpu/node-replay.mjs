// Replays recordings without a browser: Canvas2D by @napi-rs/canvas (Skia), WebGPU by Dawn's node
// bindings (npm `webgpu`, any Vulkan driver). For the painter's correctness and its JavaScript cost
// only: a software driver says nothing about GPU speed. The two packages come from $LAB/node_modules.
//   LAB=dir node node-replay.mjs <recording.json.gz | gallery.jsonl.gz> [--out dir] [--filter text] [--dpr n] [--cpu]
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { gunzipSync } from 'node:zlib';
import { createRequire } from 'node:module';
import { basename, join } from 'node:path';
import { painter2d } from './extract.mjs';
const require = createRequire(join(process.env.LAB || process.cwd(), 'x.js'));
const { createCanvas, Image, Canvas, GlobalFonts } = require('@napi-rs/canvas');
const { create, globals } = await import(require.resolve('webgpu'));
Object.assign(globalThis, globals);
const args = process.argv.slice(2), files = args.filter((a, i) => !a.startsWith('--') && !['--out', '--filter', '--dpr'].includes(args[i - 1]));
const opt = (n, d) => { const i = args.indexOf(n); return i >= 0 ? args[i + 1] : d; };
const out = opt('--out', null), filter = opt('--filter', ''), dprOverride = Number(opt('--dpr', 0));
if (out) mkdirSync(out, { recursive: true });
const fontFix = f => f.replace(/-apple-system|system-ui|BlinkMacSystemFont|ui-rounded|sans-serif/g, 'Inter');
class OffscreenCanvasShim { constructor(w, h) { return shimCanvas(createCanvas(w, h)); } }
function shimCanvas(c) {
  const get = c.getContext.bind(c); let ctx;
  c.getContext = () => { if (!ctx) { ctx = get('2d'); const d = Object.getOwnPropertyDescriptor(Object.getPrototypeOf(ctx), 'font'); if (d && d.set) Object.defineProperty(ctx, 'font', { get() { return d.get.call(ctx); }, set(v) { d.set.call(ctx, fontFix(v)); } }); } return ctx; };
  c.isConnected = true; return c;
}
let assets = {};
const images = new Map();
Object.assign(globalThis, { window: globalThis, location: { search: '', origin: 'null', href: '' }, OffscreenCanvas: OffscreenCanvasShim, HTMLCanvasElement: Canvas, document: { createElement: () => shimCanvas(createCanvas(4, 4)) } });
// The Canvas2D painter's images: from the recording, decoded before the frame is drawn.
globalThis.Image = class { constructor() { const im = new Image(); const holder = this; Object.defineProperty(this, 'src', { set(v) { const u = assets[v] || (v.startsWith('data:') ? v : null); if (!u) { setTimeout(() => holder.onerror && holder.onerror(), 0); return; } im.onload = () => holder.onload && holder.onload(); im.onerror = () => holder.onerror && holder.onerror(); im.src = Buffer.from(u.slice(u.indexOf(',') + 1), u.includes(';base64,') ? 'base64' : 'utf8'); } }); holder.im = im; return new Proxy(im, { set(t, k, v) { if (k === 'onload' || k === 'onerror') holder[k] = v; else if (k === 'src') holder.src = v; else t[k] = v; return true; }, get(t, k) { const v = t[k]; return typeof v === 'function' ? v.bind(t) : v; } }); } };
(0, eval)(painter2d);
(0, eval)(readFileSync(new URL('./painter-gpu.js', import.meta.url), 'utf8'));
const bridge = globalThis.__swiftuiweb;
const gpu = create([]);
const adapter = await gpu.requestAdapter();
const device = await adapter.requestDevice();
const problems = new Set();
device.addEventListener('uncapturederror', e => { if (problems.size < 5) console.log('GPU ERROR', e.error.message.slice(0, 900)); problems.add(e.error.message.slice(0, 80)); });
const D = globalThis.SwiftUIWebDeferred;
const frontend = D.createFrontend({ makeCanvas: (w, h) => new OffscreenCanvasShim(w, h), makeImage: f => images.get(f) || {}, imageReady: i => !!i.width });
const backend = D.webgpuBackend(device, { format: 'rgba8unorm', external: false });
async function loadAssets(files) {
  assets = files;
  for (const [f, u] of Object.entries(files)) if (!images.has(f)) { const im = new Image(); await new Promise(r => { im.onload = r; im.onerror = r; im.src = Buffer.from(u.slice(u.indexOf(',') + 1), 'base64'); }); images.set(f, im); }
}
export const decode = f => { const b = Buffer.from(f.buf, 'base64'); return { ...f, buf: new Float64Array(b.buffer.slice(b.byteOffset, b.byteOffset + b.length)), bitmaps: (f.bitmaps || []).map(m => m && { width: m.width, height: m.height, pixels: new Uint8Array(Buffer.from(m.pixels, 'base64')) }) }; };
async function paintGPU(f) {
  const frame = frontend.build(f.buf, f.strings, f.dpr, f.w, f.h, f.bitmaps);
  const { W, H } = frame;
  const t = device.createTexture({ size: [W, H], format: 'rgba8unorm', usage: 1 | 16 });
  backend.run(frame, t.createView());
  const bpr = Math.ceil(W * 4 / 256) * 256, rb = device.createBuffer({ size: bpr * H, usage: 1 | 8 });
  const enc = device.createCommandEncoder(); enc.copyTextureToBuffer({ texture: t }, { buffer: rb, bytesPerRow: bpr }, [W, H]); device.queue.submit([enc.finish()]);
  await rb.mapAsync(1);
  const src = new Uint8Array(rb.getMappedRange()), px = new Uint8Array(W * H * 4);
  for (let y = 0; y < H; y++) px.set(src.subarray(y * bpr, y * bpr + W * 4), y * W * 4);
  rb.unmap(); rb.destroy(); t.destroy();
  return { px, W, H, stats: frame.stats };
}
const straight = (px) => { const o = new Uint8ClampedArray(px.length); for (let i = 0; i < px.length; i += 4) { const a = px[i + 3]; if (a) { o[i] = px[i] * 255 / a; o[i + 1] = px[i + 1] * 255 / a; o[i + 2] = px[i + 2] * 255 / a; o[i + 3] = a; } } return o; };
const over = (d, i, c) => { const a = d[i + 3] / 255; return d[i + c] * a + 255 * (1 - a); };
const rows = [];
for (const file of files) {
  const text = gunzipSync(readFileSync(file)).toString();
  const recs = file.endsWith('.jsonl.gz') ? text.split('\n').filter(Boolean).map(l => JSON.parse(l)) : [{ name: basename(file, '.json.gz'), ...JSON.parse(text) }];
  for (const rec of recs) {
    if (filter && !rec.name.includes(filter)) continue;
    await loadAssets(rec.files || {});
    const f = decode(rec.frames[rec.frames.length - 1]);
    if (dprOverride) f.dpr = dprOverride;
    const W = Math.max(1, Math.round(f.w * f.dpr)), H = Math.max(1, Math.round(f.h * f.dpr));
    if (args.includes('--cpu')) {
      const n = 60; for (let k = 0; k < 30; k++) frontend.build(f.buf, f.strings, f.dpr, f.w, f.h, f.bitmaps);
      const t0 = performance.now(); let fr; for (let k = 0; k < n; k++) fr = frontend.build(f.buf, f.strings, f.dpr, f.w, f.h, f.bitmaps);
      console.log(`${rec.name.padEnd(40)} values ${String(f.buf.length).padStart(6)}  js ${((performance.now() - t0) / n).toFixed(2)} ms  ${JSON.stringify(fr.stats)}`); continue;
    }
    const c = shimCanvas(createCanvas(W, H)), ctx = c.getContext('2d');
    let e2 = null;
    try { bridge.paint(ctx, f.buf, f.strings, f.dpr, f.w, f.h, f.bitmaps); if (bridge.pendingImages() > 0) { for (let k = 0; k < 50 && bridge.pendingImages() > 0; k++) await new Promise(r => setTimeout(r, 10)); ctx.setTransform(1, 0, 0, 1, 0, 0); ctx.clearRect(0, 0, W, H); bridge.paint(ctx, f.buf, f.strings, f.dpr, f.w, f.h, f.bitmaps); } } catch (e) { e2 = e; }
    const a = ctx.getImageData(0, 0, W, H).data;
    let g; try { g = await paintGPU(f); } catch (e) { console.log(`ERROR ${rec.name}: ${e.stack.split('\n').slice(0, 3).join(' ')}`); continue; }
    const b = straight(g.px);
    let bad = 0; const diff = out && createCanvas(W * 3, H), dctx = diff && diff.getContext('2d'), dd = diff && dctx.createImageData(W, H);
    for (let i = 0; i < a.length; i += 4) { const d = Math.max(Math.abs(over(a, i, 0) - over(b, i, 0)), Math.abs(over(a, i, 1) - over(b, i, 1)), Math.abs(over(a, i, 2) - over(b, i, 2))); if (d > 32) bad++; if (dd) { dd.data[i] = Math.min(255, d * 4); dd.data[i + 3] = 255; } }
    if (args.includes('--verbose')) console.log(rec.name, (bad / (W * H) * 100).toFixed(2), Math.round(performance.now()));
    rows.push({ name: rec.name, share: bad / (W * H), stats: g.stats, error2d: e2 && String(e2) });
    if (out && (bad / (W * H) > 0.01 || args.includes('--all'))) {
      const put = (d, x) => { const id = dctx.createImageData(W, H); id.data.set(d); const t = createCanvas(W, H); t.getContext('2d').putImageData(id, 0, 0); dctx.fillStyle = '#fff'; dctx.fillRect(x, 0, W, H); dctx.drawImage(t, x, 0); };
      put(a, 0); put(b, W); put(dd.data, 2 * W);
      writeFileSync(join(out, rec.name.replace(/\//g, '_') + '.png'), diff.toBuffer('image/png'));
    }
  }
}
if (rows.length) {
  rows.sort((x, y) => y.share - x.share);
  const w = t => rows.filter(r => r.share <= t).length;
  console.log(`${rows.length} renders: within 0.5% ${w(0.005)}, within 3% ${w(0.03)}; GPU errors ${problems.size}`);
  for (const r of rows.slice(0, 25)) console.log(`  ${(r.share * 100).toFixed(2).padStart(6)}%  ${r.name}  ${JSON.stringify(r.stats)} ${r.error2d || ''}`);
}
process.exit(0);
