// The display list of every gallery fixture that has a golden, and of each of its steps, into one
// file: a JSON line a render, gzipped.   node record-gallery.mjs <gallery url> <out.jsonl.gz> [part] [parts]
import { chromium } from 'playwright';
import { readFileSync, readdirSync, statSync, existsSync, createWriteStream } from 'node:fs';
import { createGzip } from 'node:zlib';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
const here = dirname(fileURLToPath(import.meta.url)), root = join(here, '..', '..');
const [url, out, part = 0, parts = 1] = process.argv.slice(2);
const goldens = (dir, prefix = '') => readdirSync(dir).flatMap(e => { const p = join(dir, e); return !statSync(p).isDirectory() ? [] : existsSync(join(p, 'frames.json')) ? [prefix + e] : goldens(p, prefix + e + '/'); });
const names = goldens(join(root, 'Fixtures', 'Goldens')).sort().filter((_, k) => k % parts == part);
const browser = await chromium.launch();
const context = await browser.newContext({ deviceScaleFactor: 2, viewport: { width: 1280, height: 900 } });
await context.addInitScript(readFileSync(join(here, 'recorder-page.js'), 'utf8'));
const page = await context.newPage();
await page.route('https://cdnjs.cloudflare.com/**', r => r.fulfill({ status: 200, body: '' }));
const gz = createGzip(); const file = createWriteStream(out); gz.pipe(file);
const load = async n => { await page.goto(`${url}?fixture=${encodeURIComponent(n)}`, { waitUntil: 'commit', timeout: 180000 }); await page.waitForFunction(() => window.__swiftuiwebDebug && window.__swiftuiwebDebug.frameCount() > 0, null, { timeout: 180000 }); };
const settle = async () => { await page.waitForFunction(() => window.__swiftuiwebDebug.pendingImages() === 0, null, { timeout: 15000 }).catch(() => {}); await page.evaluate(() => document.fonts.ready); await page.waitForTimeout(80); };
let n = 0, first = true;
const keep = async name => { const rec = await page.evaluate(() => window.__displayRecorder.take()); if (rec.frames.length) { gz.write(JSON.stringify({ name, ...rec }) + '\n'); n++; } };
for (const name of names) {
  try {
    if (first) { await load(name); first = false; }
    else {
      await page.evaluate(n => { history.pushState(null, '', '?fixture=' + encodeURIComponent(n)); dispatchEvent(new PopStateEvent('popstate')); }, name);
      await page.waitForFunction(() => window.__galleryFrames !== undefined, null, { timeout: 20000 });
    }
    await settle(); await keep(name);
    const steps = await page.evaluate(() => window.__galleryStepCount || 0);
    for (let i = 0; i < steps; i++) {
      const before = await page.evaluate(() => window.__swiftuiwebDebug.frameCount());
      await page.evaluate(i => window.__galleryStep(i), i);
      await page.waitForFunction(b => window.__swiftuiwebDebug.frameCount() > b && !(window.__swiftuiwebDebug.animating && window.__swiftuiwebDebug.animating()), before, { timeout: 8000 }).catch(() => {});
      await settle(); await keep(`${name}/step-${i + 1}`);
    }
  } catch (e) { console.log(`skip ${name}: ${String(e.message).split('\n')[0]}`); await load(names[0]).catch(() => {}); }
}
await new Promise(r => { file.on('finish', r); gz.end(); });
await browser.close();
console.log(`${n} renders of ${names.length} fixtures`);
