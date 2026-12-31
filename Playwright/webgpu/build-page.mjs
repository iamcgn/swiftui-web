// Builds the speed-test page: index.html with the painters inline, and the recorded screens beside
// it as JSON.   node build-page.mjs <recordings dir> <out dir>
import { readFileSync, writeFileSync, mkdirSync, existsSync } from 'node:fs';
import { gunzipSync } from 'node:zlib';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { painter2d, painterGL } from './extract.mjs';
const here = dirname(fileURLToPath(import.meta.url)), [data, out] = process.argv.slice(2);
const SCREENS = [   // name, recording, device pixel ratio, frames kept (a scroll), first frame
  ['Simple list (SimpleToDo)', 'simpletodo/02-two-items', 2], ['2048 board', '2048/02-after-swipes', 2],
  ['Ember, the news feed', 'ember/2-feed', 3], ['Ember, onboarding with 21 groups', 'ember/1-onboarding', 3],
  ['Buttoncraft', 'buttoncraft/01-launch', 2], ['Swift Charts, a page of charts', 'charts/02-scrolled', 2],
  ['Landing page', 'scroll-landing', 2, 1], ['Scrolling the Ember feed', 'scroll-ember', 3, 40], ['Scrolling the landing page', 'scroll-landing', 2, 40],
];
mkdirSync(out, { recursive: true });
const round = v => { const r = Math.round(v * 10000) / 10000; return Number.isFinite(r) ? r : 0; };
const files = [], all = [];
for (const [name, file, dpr, keep] of SCREENS) {
  const path = join(data, file + '.json.gz');
  if (!existsSync(path)) { console.log('missing ' + file); continue; }
  const rec = JSON.parse(gunzipSync(readFileSync(path)));
  let frames = rec.frames.map(f => { const b = Buffer.from(f.buf, 'base64'); return { buf: Array.from(new Float64Array(b.buffer.slice(b.byteOffset, b.byteOffset + b.length)), round), strings: f.strings, dpr, w: f.w, h: f.h, bitmaps: f.bitmaps }; });
  frames = keep > 1 ? frames.slice(0, keep) : frames.slice(-1);
  const used = new Set(frames.flatMap(f => f.strings));
  const assets = Object.fromEntries(Object.entries(rec.files).filter(([k]) => used.has(k)));
  const target = `screen-${files.length}.json`;
  writeFileSync(join(out, target), JSON.stringify([{ name, frames, files: assets }]));
  files.push(target); all.push({ name, frames, files: assets });
  console.log(`${target} ${name}: ${frames.length} frame(s), ${frames[0].w}x${frames[0].h}, ${frames[0].buf.length} values, ${(JSON.stringify(frames).length / 1e6).toFixed(2)} MB, images ${(JSON.stringify(assets).length / 1e6).toFixed(2)} MB`);
}
const inline = s => s.replace(/<\/script/gi, '<\\/script');
const read = f => inline(readFileSync(join(here, f), 'utf8'));
writeFileSync(join(out, 'index.html'), read('page.html').replace(/<\\\/script/g, '</script')
  .replace('/*SHIPPED*/', () => 'window.__shipped = ' + inline(JSON.stringify({ painter2d, painterGL })) + ';')
  .replace('/*PAINTER*/', () => read('painter-gpu.js')).replace('/*BENCH*/', () => read('bench.js')).replace('/*FILES*/', () => JSON.stringify(files)));
// The same page as one file, for a window where the hosted one has no WebGPU.
if (process.argv[4]) writeFileSync(process.argv[4], readFileSync(join(out, 'index.html'), 'utf8').replace(/screens\.push\(\.\.\.await \(await fetch\(name\)\)\.json\(\)\);/, () => 'screens.push(JSON.parse(document.getElementById(name).textContent));').replace('<script>window.__shipped', () => all.map((s, k) => `<script type="application/json" id="${files[k]}">${JSON.stringify(s).replace(/</g, '\\u003c')}</script>`).join('\n') + '\n<script>window.__shipped'));
