// OscarWeather (strumswell/oscar-weather) run in Chromium, built by scripts/run-corpus-app.sh from
// its repository at the commit the scan reads: its map's Metal custom layers (radar, wind) draw
// on MapLibre GL JS's WebGL2 context (decision 0031). The check is the layers' own: the map's
// pixels with each custom layer shown and hidden, in the frames they were drawn, so whatever the
// radar data, the layer counts as drawing only when its own pixels differ.
//
// The log carries what the page asked the network for (hosts and paths, no queries), so the
// radar data can be served from here once it is known, and whether the browser refused any of
// it. Nothing of the app is written out: no screenshots, no bundle.
//   node corpus/oscarweather.mjs <url>
import { chromium } from 'playwright';
import { webglLaunch } from '../webgl-launch.mjs';
const url = process.argv[2];
const launch = await webglLaunch();
console.log(`OscarWeather run launches Chromium as: ${launch.name} (${launch.renderer})`);
let failures = 0;
const check = (name, ok, detail = '') => { console.log((ok ? 'PASS ' : 'FAIL ') + name + (detail ? `  ${detail}` : '')); if (!ok) failures++; };
const info = (name, value) => console.log(`INFO ${name} ${typeof value === 'string' ? value : JSON.stringify(value)}`);

const browser = await chromium.launch({ headless: launch.headless, args: launch.args });
const context = await browser.newContext({ viewport: { width: 390, height: 844 }, hasTouch: true, isMobile: true, deviceScaleFactor: 2,
  geolocation: { latitude: 52.52, longitude: 13.405 }, permissions: ['geolocation'] });
const page = await context.newPage();
const problems = [];
const requests = new Map();
const refused = [];
page.on('pageerror', e => problems.push('pageerror: ' + String(e.message).slice(0, 300)));
page.on('console', m => { if (m.type() === 'error' || /^Metal /.test(m.text())) problems.push(`console ${m.type()}: ${m.text().slice(0, 300)}`); });
page.on('request', r => {
  const u = new URL(r.url());
  if (u.hostname === '127.0.0.1' || u.protocol === 'data:' || u.protocol === 'blob:') return;
  const key = `${r.method()} ${u.hostname}${u.pathname.replace(/\/[0-9]+(?=\/|$)/g, '/N')}`;
  requests.set(key, (requests.get(key) || 0) + 1);
});
page.on('requestfailed', r => { const u = new URL(r.url()); refused.push(`${u.hostname}${u.pathname}: ${r.failure()?.errorText}`); });

const sep = url.includes('?') ? '&' : '?';
await page.goto(url + sep + 'platform=ios', { waitUntil: 'commit', timeout: 180000 });
const launched = await page.waitForFunction(() => window.__swiftuiwebDebug && window.__swiftuiwebDebug.frameCount() > 0, null, { timeout: 180000 })
  .then(() => true).catch(() => false);
check('the app launches and draws a frame', launched);

const texts = async () => (await page.evaluate(() => window.__swiftuiwebDebug.displayList())).filter(c => c.startsWith('drawText'))
  .map(c => c.match(/"([^"]*)"/)?.[1] ?? '').filter(Boolean);
const controls = () => page.evaluate(() => [...document.querySelectorAll('[aria-label], [data-testid]')].map(e => {
  const r = e.getBoundingClientRect();
  return { label: e.getAttribute('aria-label') || '', id: e.getAttribute('data-testid') || '', x: r.x + r.width / 2, y: r.y + r.height / 2, w: r.width, h: r.height };
}).filter(b => b.w > 0 && b.h > 0 && b.label !== 'SwiftUI content'));
const mapState = () => page.evaluate(() => {
  const el = [...document.querySelectorAll('div')].find(d => d.__map);
  if (!el) return null;
  const map = el.__map;
  return { custom: (el.__custom || []).map(c => c.id), present: (el.__custom || []).filter(c => map.getLayer(c.id)).map(c => c.id),
    frames: el.__metalFrames || 0, answer: el.__metalLast || 0, loaded: map.loaded(), style: map.isStyleLoaded() };
});

if (launched) {
  await page.waitForTimeout(8000);
  info('texts at launch', (await texts()).slice(0, 40));
  info('controls at launch', (await controls()).map(c => c.label || '#' + c.id).slice(0, 40));
  // The map may be a screen of its own: open it by its control.
  let state = await mapState();
  if (!state) {
    const target = (await controls()).find(c => /map|radar|karte/i.test(c.label + ' ' + c.id));
    info('opening the map with', target ? (target.label || target.id) : 'nothing found');
    if (target) { await page.touchscreen.tap(target.x, target.y); await page.waitForTimeout(8000); }
    state = await mapState();
    if (!state) {
      info('texts after', (await texts()).slice(0, 40));
      info('controls after', (await controls()).map(c => c.label || '#' + c.id).slice(0, 40));
    }
  }
  check('a MapLibre map is on the page', !!state, JSON.stringify(state));
  if (state) {
    await page.waitForFunction(() => { const el = [...document.querySelectorAll('div')].find(d => d.__map); return el && el.__map.loaded(); }, null, { timeout: 60000 }).catch(() => {});
    await page.waitForTimeout(10000);
    state = await mapState();
    info('map', state);
    check('the app added its custom layers to the map', state.present.length > 0, state.custom.join(', '));
    check('GL JS asked the app to draw them', state.frames > 0, `frames ${state.frames}, last answer ${state.answer} bytes`);
    // Each custom layer's own pixels: the frame with it shown against the frame with it hidden.
    for (const id of state.present) {
      const diff = await page.evaluate((id) => new Promise((done) => {
        const map = [...document.querySelectorAll('div')].find(d => d.__map).__map;
        const grab = () => new Promise((got) => map.once('render', () => {
          const gl = map.getCanvas().getContext('webgl2');
          const w = gl.drawingBufferWidth, h = gl.drawingBufferHeight, px = new Uint8Array(w * h * 4);
          gl.readPixels(0, 0, w, h, gl.RGBA, gl.UNSIGNED_BYTE, px); got(px);
        }));
        (async () => {
          map.triggerRepaint(); const shown = await grab();
          map.setLayoutProperty(id, 'visibility', 'none'); map.triggerRepaint(); const hidden = await grab();
          map.setLayoutProperty(id, 'visibility', 'visible'); map.triggerRepaint();
          let changed = 0;
          for (let i = 0; i < shown.length; i += 4) if (Math.abs(shown[i] - hidden[i]) + Math.abs(shown[i + 1] - hidden[i + 1]) + Math.abs(shown[i + 2] - hidden[i + 2]) > 12) changed++;
          done({ changed, of: shown.length / 4 });
        })();
      }), id).catch(e => ({ error: String(e) }));
      info(`layer ${id}`, diff);
      check(`the ${id} layer draws its own pixels`, !!diff && diff.changed > 0, JSON.stringify(diff));
    }
  }
}
info('network requests (host and path)', [...requests.entries()].map(([k, n]) => `${k} x${n}`).slice(0, 60));
info('refused or failed requests', refused.slice(0, 30));
check('no page errors', problems.length === 0, problems.slice(0, 8).join(' | '));
await browser.close();
console.log(failures === 0 ? 'OscarWeather run: all passed' : `OscarWeather run: ${failures} failed`);
process.exit(failures === 0 ? 0 : 1);
