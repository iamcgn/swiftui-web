// Metal drawing on a MapLibre map (decision 0031) on Examples/MetalMapDemo: MapLibre GL JS draws
// the map, asks the app to draw its custom layer while it draws each frame, and replays the Metal
// draws the app encoded on the map's own WebGL2 context. The probe reads the map's pixels in the
// frame they were drawn (MapLibre's render event) and checks what the demo's shaders draw:
//   the background            blue (the style's own layer)
//   the centre square         red at the top left and bottom right, green at the other corners
//                             (a mask texture sampled with a sampler the shader declares, colours
//                             from a uniform struct, corners read by vertex from bytes)
//   two dots ±100 pt from it  white (instances whose centres come from a buffer at an offset)
// MapLibre GL JS comes from jsDelivr, as in the product.
//   node metal-map-probe.mjs <url> [--out dir]
import { chromium } from 'playwright';
import { webglLaunch } from './webgl-launch.mjs';
import { mkdirSync, writeFileSync } from 'node:fs';
const args = process.argv.slice(2);
const url = args[0];
const opt = (n, d) => { const i = args.indexOf(n); return i >= 0 ? args[i + 1] : d; };
const out = opt('--out', '../.build/metal-map-probe');
mkdirSync(out, { recursive: true });
const launch = await webglLaunch();
console.log(`Metal map probe launches Chromium as: ${launch.name} (${launch.renderer})`);
let failures = 0;
const check = (name, ok, detail = '') => { console.log((ok ? 'PASS ' : 'FAIL ') + name + (detail ? `  ${detail}` : '')); if (!ok) failures++; };

const browser = await chromium.launch({ headless: launch.headless, args: launch.args });
const page = await browser.newPage({ viewport: { width: 600, height: 400 }, deviceScaleFactor: 1 });
const warnings = [];
const log = [];
page.on('console', m => log.push(`${m.type()}: ${m.text().slice(0, 200)}`));
page.on('pageerror', e => warnings.push(String(e).slice(0, 300)));
page.on('console', m => { if ((m.type() === 'error' || /^Metal /.test(m.text())) && !/Failed to load resource/.test(m.text())) warnings.push(m.text().slice(0, 400)); });
await page.goto(url, { waitUntil: 'commit', timeout: 180000 });
await page.waitForFunction(() => window.__swiftuiwebDebug && window.__swiftuiwebDebug.frameCount() > 0, null, { timeout: 180000 });
const mapped = await page.waitForFunction(() => {
  const el = [...document.querySelectorAll('div')].find(d => d.__map);
  return !!el && el.__map.loaded() && !!el.__map.getLayer('metal-square');
}, null, { timeout: 90000 }).then(() => true).catch(() => false);
check('the map loads with the custom layer added', mapped);
if (!mapped) {
  // What the page got to, for the log.
  const state = await page.evaluate(() => {
    const el = [...document.querySelectorAll('div')].find(d => d.__map || d.__state !== undefined);
    const map = el && el.__map;
    return { library: !!window.maplibregl, registry: !!(window.__swiftuiwebElements && window.__swiftuiwebElements.modules.maplibre),
      element: !!el, state: el && typeof el.__state === 'string' ? el.__state.slice(0, 300) : null, map: !!map,
      loaded: map ? map.loaded() : null, styleLoaded: map ? map.isStyleLoaded() : null,
      layers: map && map.getStyle() ? map.getStyle().layers.map(l => l.id) : null, custom: el ? el.__custom : null };
  }).catch(e => ({ error: String(e) }));
  console.log('INFO page state ' + JSON.stringify(state));
  console.log('INFO console ' + JSON.stringify(log.slice(-15)));
}

let pixels = null;
if (mapped) {
  pixels = await page.evaluate(() => new Promise((done) => {
    const map = [...document.querySelectorAll('div')].find(d => d.__map).__map;
    map.once('render', () => {
      const gl = map.getCanvas().getContext('webgl2');
      const canvas = map.getCanvas(), scale = gl.drawingBufferWidth / canvas.clientWidth, H = gl.drawingBufferHeight;
      const cx = canvas.clientWidth / 2, cy = canvas.clientHeight / 2;
      const at = (dx, dy) => {
        const a = new Uint8Array(4);
        gl.readPixels(Math.round((cx + dx) * scale), Math.round(H - 1 - (cy + dy) * scale), 1, 1, gl.RGBA, gl.UNSIGNED_BYTE, a);
        return [...a];
      };
      done({ size: [canvas.clientWidth, canvas.clientHeight], background: at(-cx + 12, -cy + 12),
        topLeft: at(-32, -32), topRight: at(32, -32), bottomLeft: at(-32, 32), bottomRight: at(32, 32),
        leftDot: at(-100, 0), rightDot: at(100, 0), beside: at(-100, 24) });
    });
    map.triggerRepaint();
  }));
  writeFileSync(`${out}/pixels.json`, JSON.stringify(pixels, null, 2));
  const asked = await page.evaluate(() => { const el = [...document.querySelectorAll('div')].find(d => d.__map); const st = el.__gl || {}; return { frames: el.__metalFrames || 0, lastAnswer: el.__metalLast || 0, centreClipX: el.__metalCentre, matrix: (el.__metalMatrix || []).map(v => +v.toPrecision(4)), drawn: st.drawn || 0, units: st.units, unbound: st.unbound || null, glError: st.error, programs: Object.values(st.programs || {}).map(p => p.failed ? 'failed' : 'ok') }; });
  console.log('INFO layer drawn ' + JSON.stringify(asked) + ' console ' + JSON.stringify(log.filter(l => /Metal/.test(l)).slice(-8)));
  await page.screenshot({ path: `${out}/map.png` });
  const near = (p, rgb) => !!p && rgb.every((v, i) => Math.abs(p[i] - v) <= 24);
  const show = (p) => p ? `rgba(${p.join(',')})` : 'none';
  check('the style\'s background is blue', near(pixels.background, [0, 0, 255]), show(pixels.background));
  check('the square\'s top left is red', near(pixels.topLeft, [255, 0, 0]), show(pixels.topLeft));
  check('the square\'s top right is green', near(pixels.topRight, [0, 255, 0]), show(pixels.topRight));
  check('the square\'s bottom left is green', near(pixels.bottomLeft, [0, 255, 0]), show(pixels.bottomLeft));
  check('the square\'s bottom right is red', near(pixels.bottomRight, [255, 0, 0]), show(pixels.bottomRight));
  check('the left dot is white', near(pixels.leftDot, [255, 255, 255]), show(pixels.leftDot));
  check('the right dot is white', near(pixels.rightDot, [255, 255, 255]), show(pixels.rightDot));
  check('beside the dots is the background', near(pixels.beside, [0, 0, 255]), show(pixels.beside));
}
check('no shader, program or page errors', warnings.length === 0, warnings.slice(0, 4).join(' | '));
await browser.close();
console.log(failures === 0 ? 'metal map probe: all passed' : `metal map probe: ${failures} failed`);
process.exit(failures === 0 ? 0 : 1);
