// See-through Metal views (Examples/SeeThroughMetal, issue 1589): a red page painted by SwiftUI,
// with a see-through MTKView that clears to half-transparent green and an opaque one that
// clears to blue, both on the WebGL2 device. The probe reads the page as a person sees it (a
// screenshot, every canvas composited) and checks:
//   beside the views         red (the page)
//   in the see-through view  red tinted green: the view drew, and what's behind it shows
//                            (the fault was a hole cut under it, white through green)
//   in the opaque view       blue: it covers the red
//   node see-through-metal-probe.mjs <url> [--out dir]
import { chromium } from 'playwright';
import { PNG } from 'pngjs';
import { webglLaunch } from './webgl-launch.mjs';
import { mkdirSync, writeFileSync } from 'node:fs';
const args = process.argv.slice(2);
const url = args[0];
const opt = (n, d) => { const i = args.indexOf(n); return i >= 0 ? args[i + 1] : d; };
const out = opt('--out', '../.build/see-through-metal-probe');
mkdirSync(out, { recursive: true });
const launch = await webglLaunch();
console.log(`See-through Metal probe launches Chromium as: ${launch.name} (${launch.renderer})`);
let failures = 0;
const check = (name, ok, detail = '') => { console.log((ok ? 'PASS ' : 'FAIL ') + name + (detail ? `  ${detail}` : '')); if (!ok) failures++; };

const browser = await chromium.launch({ headless: launch.headless, args: launch.args });
const page = await browser.newPage({ viewport: { width: 400, height: 300 }, deviceScaleFactor: 1 });
const warnings = [];
page.on('pageerror', e => warnings.push(String(e).slice(0, 300)));
page.on('console', m => { if ((m.type() === 'error' || /^Metal /.test(m.text())) && !/Failed to load resource/.test(m.text())) warnings.push(m.text().slice(0, 400)); });
await page.goto(url, { waitUntil: 'commit', timeout: 180000 });
await page.waitForFunction(() => window.__swiftuiwebDebug && window.__swiftuiwebDebug.frameCount() > 0, null, { timeout: 180000 });
// Both views' canvases on the page, and a few frames for them to clear.
await page.waitForFunction(() => document.querySelectorAll('canvas').length >= 3, null, { timeout: 60000 }).catch(() => {});
console.log('INFO canvases ' + JSON.stringify(await page.evaluate(() => [...document.querySelectorAll('canvas')].map(c => {
  const r = c.getBoundingClientRect();
  return `${Math.round(r.x)},${Math.round(r.y)} ${Math.round(r.width)}x${Math.round(r.height)}${c.closest('[data-metal-over]') ? ' over' : ''}`;
}))));
await page.waitForTimeout(1500);
const shot = await page.screenshot({ type: 'png' });
writeFileSync(`${out}/page.png`, shot);
const png = PNG.sync.read(shot);
const at = (x, y) => { const i = (y * png.width + x) * 4; return [png.data[i], png.data[i + 1], png.data[i + 2]]; };
const near = (p, q, t = 40) => p.every((v, i) => Math.abs(v - q[i]) <= t);
const page0 = at(200, 250), through = at(100, 100), covered = at(300, 100);
console.log('INFO pixels ' + JSON.stringify({ page: page0, seeThrough: through, opaque: covered }));
check('the page beside the views is red', near(page0, [255, 0, 0]), JSON.stringify(page0));
// An MTKView on the WebGL2 device draws through the page's replay of its frames
// (`__swiftuiwebMetalGL`, WebGLDevice.swift's `_pageReplayScript`). Where the view's script doesn't
// bring it yet, the views' canvases stay clear, and what can be checked is the app's painter: red
// kept under the see-through view, none under the opaque one (its canvas shows, black and empty).
const drawn = await page.evaluate(() => typeof globalThis.__swiftuiwebMetalGL === 'function');
if (drawn) {
  // Half green over red: about (128, 128, 0). A hole under the view would give white under the
  // green, about (128, 255, 128).
  check('the see-through view shows the red behind it, tinted green', near(through, [128, 128, 0], 48), JSON.stringify(through));
  check('the opaque view covers the red with its blue', near(covered, [0, 0, 255]), JSON.stringify(covered));
} else {
  console.log('INFO the views draw nothing: the page has no __swiftuiwebMetalGL replay, so only the painter is checked');
  check('the painter keeps the red under the see-through view', near(through, [255, 0, 0]), JSON.stringify(through));
  check('the painter leaves no red under the opaque view', !near(covered, [255, 0, 0], 80), JSON.stringify(covered));
}
check('no page errors', warnings.length === 0, warnings.slice(0, 5).join(' | '));
await browser.close();
process.exit(failures ? 1 : 0);
