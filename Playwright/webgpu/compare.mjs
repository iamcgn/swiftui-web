// Runs the four painters in Chromium over recordings: pixel differences (--pixels) and times
// (--bench). Software GPUs give no meaningful times: --bench is for machines with a real one.
//   node compare.mjs <recordings dir> [--pixels] [--bench] [--out results.json] [--shots dir] [--headed] [--channel chrome] [--args "..."]
import { chromium } from 'playwright';
import { readFileSync, readdirSync, writeFileSync, mkdirSync, statSync, existsSync } from 'node:fs';
import { createServer } from 'node:http';
import { gunzipSync } from 'node:zlib';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { painter2d, painterGL } from './extract.mjs';
const here = dirname(fileURLToPath(import.meta.url)), args = process.argv.slice(2), dir = args[0];
const opt = (n, d) => { const i = args.indexOf(n); return i >= 0 ? args[i + 1] : d; };
const out = opt('--out', 'results.json'), shots = opt('--shots', null);
const walk = (d, p = '') => readdirSync(join(d, p)).flatMap(e => e === '.git' ? [] : statSync(join(d, p, e)).isDirectory() ? walk(d, join(p, e)) : [join(p, e)]);
const html = `<!doctype html><meta charset="utf-8"><body style="margin:0"><div id="host" style="position:relative;width:640px;height:640px"></div>`;
const server = createServer((q, r) => { r.setHeader('content-type', 'text/html'); r.end(html); }).listen(0, '127.0.0.1');
await new Promise(r => server.on('listening', r));
const flags = opt('--args', '--enable-unsafe-webgpu --enable-unsafe-swiftshader --use-angle=swiftshader --use-webgpu-adapter=swiftshader --enable-features=Vulkan').split(' ').filter(Boolean);
const browser = await chromium.launch({ headless: !args.includes('--headed'), channel: opt('--channel', undefined), args: flags });
const page = await browser.newPage({ viewport: { width: 700, height: 700 }, deviceScaleFactor: 2 });
let said = 0;
page.on('console', m => { if (/error|warn/.test(m.type()) && !/ReadPixels|readback/.test(m.text()) && ++said < 40) console.log(`page ${m.type()}: ${m.text().slice(0, 300)}`); });
page.on('pageerror', e => console.log('page error: ' + String(e.stack).slice(0, 500)));
await page.goto(`http://127.0.0.1:${server.address().port}/`);
await page.evaluate(s => { window.__shipped = s; }, { painter2d, painterGL });
for (const f of ['painter-gpu.js', 'bench.js']) await page.addScriptTag({ content: readFileSync(join(here, f), 'utf8') });
const notes = await page.evaluate(async () => { window.__set = await PainterBench.create(document.getElementById('host'), ['canvas2d', 'webgl', 'webgl2', 'webgpu']); return { painters: Object.keys(__set.painters), notes: __set.notes(), ua: navigator.userAgent }; });
console.log(JSON.stringify(notes));
const result = { notes, pixels: [], still: [], live: [] };
function* recordings() {
  for (const f of walk(dir)) {
    if (f.endsWith('.jsonl.gz')) for (const l of gunzipSync(readFileSync(join(dir, f))).toString().split('\n')) { if (l) { const r = JSON.parse(l); yield { ...r, name: 'gallery/' + r.name, gallery: true }; } }
    else if (f.endsWith('.json.gz')) yield { name: f.replace('.json.gz', ''), ...JSON.parse(gunzipSync(readFileSync(join(dir, f)))) };
  }
}
if (args.includes('--pixels')) {
  let n = 0;
  for (const rec of recordings()) {
    const r = await page.evaluate(async ({ rec, shots }) => {
      const B = PainterBench; B.setAssets(rec.files || {});
      const f = B.decode(rec.frames[rec.frames.length - 1]);
      const W = Math.max(1, Math.round(f.w * f.dpr)), H = Math.max(1, Math.round(f.h * f.dpr)), px = {}, errors = {};
      for (const [name, p] of Object.entries(__set.painters)) { try { p.paint(f); for (let k = 0; k < 40 && p.pending(); k++) await B.wait(25); if (rec.files && Object.keys(rec.files).length) { await B.wait(60); } if (p.read) px[name] = await p.read(f); else { p.paint(f); px[name] = B.pixels(p.canvas, W, H); } } catch (e) { errors[name] = String(e); } }
      const d = {}; const at = (a, b) => px[a] && px[b] ? B.differing(px[a].data, px[b].data) : null;
      d.webgl = at('canvas2d', 'webgl'); d.webgl2 = at('canvas2d', 'webgl2'); d.webgpu = at('canvas2d', 'webgpu'); d.webgpuVsWebgl = at('webgl', 'webgpu'); d.webgpuVsWebgl2 = at('webgl2', 'webgpu');
      let shot = null;
      if (shots && (d.webgpu > 0.02 || d.webgpuVsWebgl > 0.01) && W * H < 8e6) { const c = document.createElement('canvas'), k = Math.min(1, 700 / Math.max(W, H)); c.width = W * k * 4; c.height = H * k; const x = c.getContext('2d'); ['canvas2d', 'webgl', 'webgl2', 'webgpu'].forEach((q, i) => px[q] && x.drawImage(px[q].canvas, i * W * k, 0, W * k, H * k)); shot = c.toDataURL('image/png'); }
      return { d, errors, stats: __set.painters.webgpu && __set.painters.webgpu.stats, values: f.buf.length, W, H, shot };
    }, { rec, shots: !!shots });
    if (r.shot) { mkdirSync(shots, { recursive: true }); writeFileSync(join(shots, rec.name.replace(/[^\w.-]+/g, '_') + '.png'), Buffer.from(r.shot.split(',')[1], 'base64')); delete r.shot; }
    result.pixels.push({ name: rec.name, ...r }); if (++n % 50 === 0) console.log(`${n} compared`);
  }
  const P = result.pixels, w = (k, t) => P.filter(r => r.d[k] !== null && r.d[k] <= t).length;
  for (const k of ['webgl', 'webgl2', 'webgpu', 'webgpuVsWebgl', 'webgpuVsWebgl2']) console.log(`${k.padEnd(15)} within 0.5%: ${w(k, 0.005)}, within 3%: ${w(k, 0.03)} of ${P.length}; worst: ${P.slice().sort((a, b) => b.d[k] - a.d[k]).slice(0, 6).map(r => `${r.name} ${(r.d[k] * 100).toFixed(2)}%`).join(', ')}`);
  const bad = P.filter(r => Object.keys(r.errors).length); console.log(`${bad.length} with errors ${JSON.stringify(bad.slice(0, 4).map(b => [b.name, b.errors]))}`);
}
if (args.includes('--bench')) {
  for (const rec of recordings()) {
    if (rec.gallery) continue;
    const rows = await page.evaluate(async ({ rec }) => {
      const B = PainterBench; B.setAssets(rec.files || {});
      const frames = rec.frames.map(B.decode), rows = {};
      for (const name of Object.keys(__set.painters)) rows[name] = frames.length > 5 ? await B.live(__set, name, frames, 2) : await B.still(__set, name, frames[frames.length - 1]);
      return { rows, live: frames.length > 5, values: frames[0].buf.length };
    }, { rec });
    (rows.live ? result.live : result.still).push({ name: rec.name, values: rows.values, rows: rows.rows });
    console.log(rec.name.padEnd(36) + Object.entries(rows.rows).map(([k, v]) => rows.live ? `${k} script ${v.script.toFixed(2)} late ${v.late}/${v.frames}` : `${k} ${v.total.toFixed(2)} (${v.script.toFixed(2)})`).join(' | '));
  }
}
result.after = await page.evaluate(() => __set.notes());
console.log(JSON.stringify(result.after));
writeFileSync(out, JSON.stringify(result));
await browser.close(); server.close();
