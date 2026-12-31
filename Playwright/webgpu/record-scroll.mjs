// Consecutive frames of a scroll (60 at most), for the frame-by-frame replay: text at new
// sub-pixel places, rows coming in, as a real scroll has.
//   node record-scroll.mjs <url> <out.json.gz> [--mobile] [--fake-feed] [--tap "text,text"]
import { chromium } from 'playwright';
import { readFileSync, writeFileSync } from 'node:fs';
import { gzipSync } from 'node:zlib';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
const here = dirname(fileURLToPath(import.meta.url));
const args = process.argv.slice(2), [url, out] = args;
const opt = n => { const i = args.indexOf(n); return i >= 0 ? args[i + 1] : ''; };
const mobile = args.includes('--mobile');
const browser = await chromium.launch();
const context = await browser.newContext(mobile ? { viewport: { width: 390, height: 844 }, hasTouch: true, isMobile: true, deviceScaleFactor: 3 } : { viewport: { width: 1280, height: 900 }, deviceScaleFactor: 2 });
await context.addInitScript(readFileSync(join(here, 'recorder-page.js'), 'utf8'));
if (args.includes('--fake-feed')) { const { installFakeHackerNews } = await import('../ember-fake-hn.mjs'); await installFakeHackerNews(context); }
const page = await context.newPage();
await page.goto(url, { waitUntil: 'commit', timeout: 180000 });
await page.waitForFunction(() => window.__swiftuiwebDebug && window.__swiftuiwebDebug.frameCount() > 0, null, { timeout: 180000 });
await page.waitForTimeout(3000);
const drawn = () => page.evaluate(() => window.__swiftuiwebDebug.displayList().filter(c => c.startsWith('drawText')).map(c => { const m = c.match(/^drawText\("(.*)" (\S+) [\d.]+ w\d+ at ([-\d.]+),([-\d.]+)/); return m ? { text: m[1], x: +m[3], y: +m[4] } : null; }).filter(Boolean));
for (const text of opt('--tap').split(',').filter(Boolean)) for (let k = 0; k < 10; k++) {
  const hit = (await drawn()).find(d => d.text === text); if (!hit) { await page.waitForTimeout(400); if (k > 3) break; continue; }
  if (mobile) await page.touchscreen.tap(hit.x + 10, hit.y - 6); else await page.mouse.click(hit.x + 10, hit.y - 6);
  await page.waitForTimeout(500);
}
await page.waitForTimeout(3000);
console.log('on screen: ' + (await drawn()).slice(0, 12).map(d => d.text).join(' | '));
// Where a scrolled frame's time goes: the host's own split (layout, display list, encode, paint).
await page.evaluate(() => { const d = window.__swiftuiwebDebug, out = window.__phases = []; let last = d.frameCount(); const tick = () => { const n = d.frameCount(); if (n !== last) { last = n; const p = d.framePhases(); out.push({ layout: p.layout, render: p.render, encode: p.encode, paint: p.paint, total: d.frameMillis() }); } requestAnimationFrame(tick); }; requestAnimationFrame(tick); });
await page.evaluate(() => window.__displayRecorder.limit(60));
if (mobile) { await page.evaluate(() => window.__swiftuiwebDebug.drag(195, 700, 0, -500, 1.2)); await page.waitForTimeout(4000); }
else { await page.mouse.move(640, 500); for (let i = 0; i < 40; i++) { await page.mouse.wheel(0, 37); await page.waitForTimeout(30); } await page.waitForTimeout(500); }
const phases = await page.evaluate(() => window.__phases);
for (const k of ['layout', 'render', 'encode', 'paint', 'total']) { const v = phases.map(p => p[k]).sort((a, b) => a - b); if (v.length) console.log(`${k.padEnd(7)} median ${v[v.length >> 1].toFixed(2)} ms, p90 ${v[Math.floor(v.length * 0.9)].toFixed(2)} (${v.length} frames)`); }
const rec = await page.evaluate(() => window.__displayRecorder.take());
writeFileSync(out, gzipSync(JSON.stringify(rec)));
console.log(`${out}: ${rec.frames.length} frames, ${rec.frames.map(f => Math.round(f.buf.length * 3 / 32)).join(' ')} values`);
await browser.close();
