// SwiftUI's shader effects (decision 0030) on Examples/ShaderDemo: the WebGL painter runs the
// app's Metal functions, translated to GLSL at build time, over each tile; Canvas2D draws the
// tiles as they are. Each tile is found by its accessibility label and sampled a quarter of the
// way in from each side.
//   ?webgl=overlay   Tile 1 blue (colorEffect), Tile 2 green then red (mirrored by a
//                    distortionEffect), Tile 3 green then clear (a layerEffect sampling half a
//                    tile to the right), Tile 4 red (its function samples an image, so it isn't
//                    translated)
//   ?webgl=2d        every tile as drawn: red, or red then green
//   auto             a frame holding a shader goes to WebGL (software WebGL allowed here)
//   node shader-probe.mjs <url> [--out dir]
import { chromium } from 'playwright';
import { webglLaunch } from './webgl-launch.mjs';
import { PNG } from 'pngjs';
import { mkdirSync, writeFileSync } from 'node:fs';
const args = process.argv.slice(2);
const url = args[0];
const opt = (n, d) => { const i = args.indexOf(n); return i >= 0 ? args[i + 1] : d; };
const out = opt('--out', '../.build/shader-probe');
mkdirSync(out, { recursive: true });
const withQuery = (u, q) => u + (u.includes('?') ? '&' : '?') + q;
const launch = await webglLaunch();
console.log(`Shader probe launches Chromium as: ${launch.name} (${launch.renderer})`);
const report = [];
let failures = 0;

async function open(name, query) {
  const browser = await chromium.launch({ headless: launch.headless, args: launch.args });
  const page = await browser.newPage({ viewport: { width: 640, height: 400 }, deviceScaleFactor: 2 });
  const errors = [];
  page.on('pageerror', e => errors.push(String(e).slice(0, 300)));
  page.on('console', m => { if ((m.type() === 'error' || /shader .* did not build/.test(m.text())) && !/Failed to load resource/.test(m.text())) errors.push(m.text().slice(0, 300)); });
  await page.goto(withQuery(url, query), { waitUntil: 'commit', timeout: 180000 });
  await page.waitForFunction(() => window.__swiftuiwebDebug && window.__swiftuiwebDebug.frameCount() > 0, null, { timeout: 180000 });
  await page.waitForFunction(() => window.__swiftuiwebGL !== undefined || !window.WebGL2RenderingContext, null, { timeout: 30000 }).catch(() => {});
  const boxes = [];
  for (let k = 1; k <= 4; k++) boxes.push(await page.locator(`[aria-label="Tile ${k}"]`).first().boundingBox({ timeout: 30000 }).catch(() => null));
  // The painter loads after the first frame: a click repaints the page with it in place.
  if (boxes[0]) await page.mouse.click(boxes[0].x + 2, boxes[0].y + 2);
  await page.waitForTimeout(800);
  const info = await page.evaluate(() => { const i = window.__swiftuiwebGL; return i ? { mode: i.mode, active: i.active, reason: i.reason, renderer: i.renderer, frames: i.frames, glFrames: i.glFrames, using: i.using, fallbacks: i.fallbacks, shaders: i.stats && i.stats.shaders, errors: i.errors.slice(0, 3) } : null; });
  const png = await page.screenshot({ path: `${out}/${name}.png` });
  await browser.close();
  return { info, boxes, shot: PNG.sync.read(png), errors };
}

// The colour of a 9 x 9 pixel patch around a CSS point, by name.
function colourAt(shot, x, y) {
  const cx = Math.round(x * 2), cy = Math.round(y * 2);
  let r = 0, g = 0, b = 0, n = 0;
  for (let dy = -4; dy <= 4; dy++) for (let dx = -4; dx <= 4; dx++) {
    const i = ((cy + dy) * shot.width + (cx + dx)) * 4;
    r += shot.data[i]; g += shot.data[i + 1]; b += shot.data[i + 2]; n++;
  }
  r /= n; g /= n; b /= n;
  if (r > 225 && g > 225 && b > 225) return 'white';
  if (r > 180 && g < 120 && b < 120) return 'red';
  if (g > 150 && r < 120 && b < 160) return 'green';
  if (b > 180 && r < 100) return 'blue';
  return `rgb(${r | 0},${g | 0},${b | 0})`;
}
function tiles(r) {
  return r.boxes.map(box => box ? [colourAt(r.shot, box.x + box.width * 0.25, box.y + box.height / 2), colourAt(r.shot, box.x + box.width * 0.75, box.y + box.height / 2)] : null);
}
function check(name, r, expected, extra) {
  const seen = tiles(r);
  let why = extra || '';
  if (!why && seen.some(t => !t)) why = 'a tile has no accessibility box';
  if (!why) {
    const wrong = expected.map((e, k) => (e[0] !== seen[k][0] || e[1] !== seen[k][1]) ? `Tile ${k + 1} ${seen[k].join('/')} (expected ${e.join('/')})` : '').filter(Boolean);
    if (wrong.length) why = wrong.join('; ');
  }
  if (!why && r.errors.length) why = 'page errors';
  report.push({ name, ok: !why, why, info: r.info, tiles: seen, errors: r.errors.slice(0, 5) });
  if (why) failures++;
  console.log(`${why ? 'FAIL' : 'PASS'} ${name}${why ? ': ' + why : ''}  ${JSON.stringify(seen)}  ${JSON.stringify(r.info)}${r.errors.length ? '  errors ' + JSON.stringify(r.errors.slice(0, 3)) : ''}`);
}

const SHADED = [['blue', 'blue'], ['green', 'red'], ['green', 'white'], ['red', 'red']];
const PLAIN = [['red', 'red'], ['red', 'green'], ['red', 'green'], ['red', 'red']];
const inGL = (r) => !r.info ? 'painter not loaded' : !r.info.active ? `WebGL not active (${r.info.reason})` :
  r.info.glFrames === 0 ? 'no WebGL frames' : r.info.fallbacks > 0 ? `${r.info.fallbacks} frames fell back` :
  r.info.errors.length ? `painter errors ${JSON.stringify(r.info.errors)}` : '';

const forced = await open('webgl', 'webgl=overlay');
check('?webgl=overlay: the WebGL painter runs the shader effects', forced, SHADED, inGL(forced));
const plain = await open('canvas2d', 'webgl=2d');
check('?webgl=2d: Canvas2D draws the tiles as they are', plain, PLAIN, plain.info && plain.info.glFrames > 0 ? 'WebGL painted with webgl=2d' : '');
const auto = await open('auto', 'webglSoftware');
check('auto: a frame with a shader effect goes to WebGL', auto, SHADED, inGL(auto) || (auto.info && auto.info.using !== 'webgl' ? `last frame used ${auto.info.using}` : ''));

writeFileSync(`${out}/report.json`, JSON.stringify({ cases: report }, null, 2));
console.log(failures ? `shader effects: ${failures} failure(s)` : 'shader effects: all passed');
process.exit(failures ? 1 : 0);
