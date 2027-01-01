// OscarWeather (strumswell/oscar-weather) run in Chromium, built by scripts/run-corpus-app.sh from
// its repository at the commit the scan reads: its map's Metal custom layers (radar, wind) draw
// on MapLibre GL JS's WebGL2 context (decision 0031). The check is the layers' own: the map's
// pixels with each custom layer shown and hidden, in the frames they were drawn, so whatever the
// radar data, the layer counts as drawing only when its own pixels differ.
//
// The log carries what the page asked the network for (hosts and paths, no queries), so the
// radar data can be served from here once it is known, and whether the browser refused any of
// it. Nothing of the app is written out: no screenshots, no bundle.
//   node corpus/oscarweather.mjs <url> [--scene mapRadar] [--layers oscar-radar-layer] [--relay-live]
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
// The app's own map log lines (its Logger's, through print): why a layer isn't added yet.
const mapLog = [];
// The lines that say something once (up to 60), and the last 45 of those that repeat with each
// restyle (what the page took), so neither crowds out the other.
const mapLogTail = [];
const repeats = /style revision|the page took|page: update|custom layers join/;
page.on('console', m => {
  if (!/sync blocked|style loaded|map view created|radar|custom layer|draw blocked|first draw|MapLibre|Metal/i.test(m.text())) return;
  const line = m.text().slice(0, 240);
  if (!repeats.test(line) && mapLog.length < 60) mapLog.push(line);
  else { mapLogTail.push(line); if (mapLogTail.length > 45) mapLogTail.shift(); }
});
page.on('console', m => { if (m.type() === 'error' || /^Metal /.test(m.text())) problems.push(`console ${m.type()}: ${m.text().slice(0, 300)}`); });
page.on('request', r => {
  const u = new URL(r.url());
  if (u.hostname === '127.0.0.1' || u.protocol === 'data:' || u.protocol === 'blob:') return;
  const key = `${r.method()} ${u.hostname}${u.pathname.replace(/\/[0-9]+(?=\/|$)/g, '/N')}`;
  requests.set(key, (requests.get(key) || 0) + 1);
});
page.on('requestfailed', r => { const u = new URL(r.url()); refused.push(`${u.hostname}${u.pathname}: ${r.failure()?.errorText}`); });
page.on('response', r => { if (r.status() >= 400) problems.push(`HTTP ${r.status()}: ${new URL(r.url()).hostname}${new URL(r.url()).pathname}`); });

// The app's own server sends no CORS header, so a page can't read it (the first laptop run,
// 2026-12-31). With --relay-live its answers come through the test, fetched outside the page and
// handed back with the header; the log carries only each answer's status, type, size and, for
// JSON, its shape (keys and value types, no values), so made-up answers can stand in later.
const relayLive = process.argv.includes('--relay-live');
const shape = (v, depth = 0) => {
  if (Array.isArray(v)) return v.length ? [shape(v[0], depth + 1), `x${v.length}`] : [];
  if (v && typeof v === 'object') return depth > 3 ? '{…}' : Object.fromEntries(Object.keys(v).slice(0, 24).map(k => [k, shape(v[k], depth + 1)]));
  return typeof v;
};
const relayed = new Map();
if (relayLive) {
  await context.route(/^https:\/\/server\.oscars\.love\//, async (route) => {
    const u = new URL(route.request().url());
    const key = u.pathname.replace(/\/[0-9]+(?=\/|$)/g, '/N');
    try {
      const response = await route.fetch();
      const body = await response.body();
      const type = response.headers()['content-type'] || '';
      if (!relayed.has(key)) {
        let detail = '';
        if (/json/.test(type)) { try { detail = JSON.stringify(shape(JSON.parse(body.toString('utf8')))).slice(0, 1500); } catch { detail = 'unparsed'; } }
        relayed.set(key, `${response.status()} ${type} ${body.length} bytes ${detail}`);
      }
      await route.fulfill({ status: response.status(), body, headers: { ...response.headers(), 'access-control-allow-origin': '*' } });
    } catch (e) { relayed.set(key, 'relay failed: ' + String(e).slice(0, 120)); await route.abort(); }
  });
}

// --made-up-wind: the test answers the app's wind requests itself, as its screenshot mode does
// for the radar (that mode makes up no wind): a frame index of two hours, no value grids (the
// server's 404, which the app takes as an empty frame), and wind field tiles of a steady west
// wind, 10 m/s everywhere (u 10, v 0), each with its own tile's bounds. The data is the test's.
const madeUpWind = process.argv.includes('--made-up-wind');
const windAsked = new Map();
const declined = new Set();
if (madeUpWind) {
  const cors = { 'access-control-allow-origin': '*', 'access-control-allow-headers': '*', 'access-control-allow-methods': 'GET, OPTIONS' };
  const tileLatitude = (y, z) => { const n = Math.PI - 2 * Math.PI * y / 2 ** z; return 180 / Math.PI * Math.atan(Math.sinh(n)); };
  await context.route(/^https:\/\/server\.oscars\.love\/(models\/(icon|ecmwf)\/|colormaps\/wind)/, async (route) => {
    const request = route.request(), u = new URL(request.url());
    const kind = u.pathname.replace(/\/[0-9]+(?=\/|\.|$)/g, '/N').replace(/frames\/[^/]+\//, 'frames/KEY/');
    windAsked.set(kind, (windAsked.get(kind) || 0) + 1);
    if (request.method() === 'OPTIONS') return route.fulfill({ status: 204, headers: cors });
    const json = (body) => route.fulfill({ status: 200, contentType: 'application/json', headers: cors, body: JSON.stringify(body) });
    if (/\/frames$/.test(u.pathname)) {
      const hour = Math.floor(Date.now() / 3_600_000) * 3_600_000;
      const frames = [0, 1].map(i => ({ key: 'test' + i, validTime: new Date(hour + i * 3_600_000).toISOString().replace('.000Z', 'Z') }));
      return json({ frames, bounds: { north: 56, south: 46, west: 3, east: 18 }, image_bounds: { north: 56, south: 46, west: 3, east: 18 } });
    }
    const tile = u.pathname.match(/\/wind\/field\/([0-9]+)\/([0-9]+)\/([0-9]+)\.json$/);
    if (tile) {
      const [z, x, y] = tile.slice(1).map(Number), samples = Math.max(2, Math.min(64, +(u.searchParams.get('samples') || 32)));
      const bounds = { north: tileLatitude(y, z), south: tileLatitude(y + 1, z), west: x / 2 ** z * 360 - 180, east: (x + 1) / 2 ** z * 360 - 180 };
      return json({ gridWidth: samples, gridHeight: samples, bounds, u: Array(samples * samples).fill(10), v: Array(samples * samples).fill(0) });
    }
    // Value grids and colormaps aren't made up: the app takes an empty frame for the grid and
    // draws the particles in its own colour. These 404s are the test's, not faults of the page.
    declined.add(`${u.hostname}${u.pathname}`);
    return route.fulfill({ status: 404, headers: cors, body: '' });
  });
}

// --scene <name>: the app's own App Store screenshot mode (Debug builds), started as its scheme
// starts it, with -screenshotScene <name> (UserDefaults' argument domain). The app then answers
// its own server's requests with its made-up data, and sets its clock and saved places for the
// scene; the report says so, as the radar it draws is the app's own fixture, not live data.
// --layers a,b: the custom layers the run must find drawing (#1556).
const layersAt = process.argv.indexOf('--layers');
const expected = layersAt > 0 ? process.argv[layersAt + 1].split(',').filter(Boolean) : [];
// --tap a,b: once the map is up, tap the controls so labelled (each a regular expression, in
// order), as a person picks a map layer: the scene opens the map, the picker chooses its layer.
const tapAt = process.argv.indexOf('--tap');
const taps = tapAt > 0 ? process.argv[tapAt + 1].split(',').filter(Boolean) : [];
const sceneAt = process.argv.indexOf('--scene');
const scene = sceneAt > 0 ? process.argv[sceneAt + 1] : null;
if (scene) info('the app\'s own screenshot mode', `-screenshotScene ${scene} (its made-up data, clock and places)`);
const sep = url.includes('?') ? '&' : '?';
// -MLNDebugCustomLayers YES: the map's custom layers say on the console when they're added.
const launchArgs = (scene ? `&arg=-screenshotScene&arg=${encodeURIComponent(scene)}` : '') + '&arg=-MLNDebugCustomLayers&arg=YES';
await page.goto(url + sep + 'platform=ios' + launchArgs, { waitUntil: 'commit', timeout: 180000 });
const launched = await page.waitForFunction(() => window.__swiftuiwebDebug && window.__swiftuiwebDebug.frameCount() > 0, null, { timeout: 180000 })
  .then(() => true).catch(() => false);
check('the app launches and draws a frame', launched);

const texts = async () => (await page.evaluate(() => window.__swiftuiwebDebug.displayList())).filter(c => c.startsWith('drawText'))
  .map(c => c.match(/"([^"]*)"/)?.[1] ?? '').filter(Boolean);
// Where a text is drawn on screen, from the display list (its transforms followed through saves
// and restores): for a control the page draws but gives no accessibility element (a chip).
const drawnText = (label) => page.evaluate((label) => {
  const commands = window.__swiftuiwebDebug.displayList();
  let m = [1, 0, 0, 1, 0, 0], found = null; const stack = [];
  const apply = (t, x, y) => [t[0] * x + t[2] * y + t[4], t[1] * x + t[3] * y + t[5]];
  for (const c of commands) {
    if (c === 'save') stack.push(m.slice());
    else if (c === 'restore') m = stack.pop() || [1, 0, 0, 1, 0, 0];
    else if (c.startsWith('concat(')) {
      const t = c.slice(7, -1).split(',').map(Number);
      // The new transform applies first, then the current one.
      m = [m[0] * t[0] + m[2] * t[1], m[1] * t[0] + m[3] * t[1], m[0] * t[2] + m[2] * t[3], m[1] * t[2] + m[3] * t[3],
           m[0] * t[4] + m[2] * t[5] + m[4], m[1] * t[4] + m[3] * t[5] + m[5]];
    } else if (c.startsWith('drawText("' + label + '"')) {
      const at = c.match(/ ([-0-9.]+) w[0-9]+ at ([-0-9.]+),([-0-9.]+)/);
      if (!at) continue;
      const size = +at[1], [x, y] = apply(m, +at[2], +at[3]);
      // The last one drawn is the one on top.
      found = { label, x: x + size * 0.8, y: y - size * 0.35 };
    }
  }
  return found;
}, label);
const controls = () => page.evaluate(() => [...document.querySelectorAll('[aria-label], [data-testid]')].map(e => {
  const r = e.getBoundingClientRect();
  return { label: e.getAttribute('aria-label') || '', id: e.getAttribute('data-testid') || '', x: r.x + r.width / 2, y: r.y + r.height / 2, w: r.width, h: r.height };
}).filter(b => b.w > 0 && b.h > 0 && b.label !== 'SwiftUI content'));
// The controls a person can see and tap: on screen, in a screen that is showing (a tab view keeps
// its other tabs' controls in the page, off to the side or covered).
const visibleControls = () => page.evaluate(() => [...document.querySelectorAll('[aria-label], [data-testid]')].map(e => {
  // The page paints on a canvas above these elements, so what is showing is read from their
  // styles (a hidden tab is hidden or transparent, or aria-hidden), not from what is on top.
  const r = e.getBoundingClientRect(), x = r.x + r.width / 2, y = r.y + r.height / 2;
  const on = x >= 0 && y >= 0 && x < innerWidth && y < innerHeight && r.width > 0 && r.height > 0;
  const styled = typeof e.checkVisibility !== 'function' || e.checkVisibility({ opacityProperty: true, visibilityProperty: true });
  return { label: e.getAttribute('aria-label') || '', id: e.getAttribute('data-testid') || '', x, y, shown: on && styled && !e.closest('[aria-hidden="true"], [inert]') };
}).filter(b => b.shown && b.label !== 'SwiftUI content'));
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
  // The welcome sheet first, then the Maps tab (its label is the tab's own, in the app's language).
  const welcome = (await controls()).find(c => /^(Los geht's|Let's go|Get started|Continue)$/i.test(c.label));
  if (welcome) { info('closing the welcome sheet with', welcome.label); await page.touchscreen.tap(welcome.x, welcome.y); await page.waitForTimeout(3000); }
  let state = await mapState();
  if (!state) {
    // A slow machine (SwiftShader on Linux) can still be animating the sheet away when the first tap
    // lands, so tap the tab again, from fresh positions, until the map mounts: three tries at most.
    for (let attempt = 1; attempt <= 3 && !state; attempt++) {
      const all = await controls();
      const target = all.find(c => /^(Karten|Maps?|Radar)$/i.test(c.label)) || all.find(c => /map|radar|karte/i.test(c.label + ' ' + c.id));
      info('opening the map with', (target ? (target.label || target.id) : 'nothing found') + (attempt > 1 ? ' (try ' + attempt + ')' : ''));
      if (!target) break;
      await page.touchscreen.tap(target.x, target.y);
      // The map view mounts its element once MapLibre GL JS has loaded from jsDelivr.
      for (let i = 0; i < 40 && !state; i++) { await page.waitForTimeout(500); state = await mapState(); }
    }
    if (!state) {
      info('host elements', await page.evaluate(() => ({
        maplibreLoaded: typeof window.maplibregl !== 'undefined',
        modules: Object.keys((window.__swiftuiwebElements || {}).modules || {}),
        mounted: [...document.querySelectorAll('div')].filter(d => d.__state !== undefined).map(d => ({ ctx: !!d.__ctx, w: d.clientWidth, h: d.clientHeight })),
        wrappers: [...document.querySelectorAll('div')].filter(d => d.style && d.style.position === 'absolute' && d.children.length === 1 && d.firstElementChild.tagName === 'DIV').length,
      })));
      info('texts after', (await texts()).slice(0, 40));
      info('controls after', (await controls()).map(c => c.label || '#' + c.id).slice(0, 40));
    }
  }
  check('a MapLibre map is on the page', !!state, JSON.stringify(state));
  if (state) {
    await page.waitForFunction(() => { const el = [...document.querySelectorAll('div')].find(d => d.__map); return el && el.__map.loaded(); }, null, { timeout: 60000 }).catch(() => {});
    info('controls on the map', (await visibleControls()).map(c => (c.label || '#' + c.id).slice(0, 40)).slice(0, 120));
    if (taps.length) {
      // What the map's screen draws and every control the page holds, to find the ones to tap.
      info('texts on the map', [...new Set(await texts())].slice(0, 80));
      info('every control', [...new Set((await controls()).map(c => (c.label || '#' + c.id).slice(0, 30) + ' @' + Math.round(c.x) + ',' + Math.round(c.y)))].slice(-150));
    }
    for (const label of taps) {
      const pattern = new RegExp('^(' + label + ')$', 'i');
      let target = (await visibleControls()).find(c => pattern.test(c.label));
      if (!target) for (const text of label.split('|')) { target = await drawnText(text); if (target) { target.label += ' (drawn text at ' + Math.round(target.x) + ',' + Math.round(target.y) + ')'; break; } }
      info('tapping', target ? target.label : 'nothing labelled ' + label);
      if (target) { await page.touchscreen.tap(target.x, target.y); await page.waitForTimeout(3000); info('controls now', (await visibleControls()).map(c => (c.label || '#' + c.id).slice(0, 40)).slice(0, 120)); }
    }
    if (taps.length) info('controls after tapping', (await visibleControls()).map(c => (c.label || '#' + c.id).slice(0, 40)).slice(0, 120));
    // The app adds its radar layer once its radar data is in: up to 40 s more for it.
    for (let i = 0; i < 80; i++) { state = await mapState(); if (state && expected.length && expected.every(id => state.present.includes(id))) break; await page.waitForTimeout(500); }
    await page.waitForTimeout(3000);
    state = await mapState();
    info('map', state);
    info('map element', await page.evaluate(() => {
      const el = [...document.querySelectorAll('div')].find(d => d.__map);
      const lines = String(el.__state || '').split('\n');
      const g = el.__gl || {};
      return { stateLines: lines.length, camera: lines[0].slice(0, 160), customHave: el.__customHave || [], styleLayers: (el.__map.getStyle()?.layers || []).length,
        // What the app's Metal frames held and what the page drew of them.
        lastFrame: el.__metalSummary || null, drawn: g.drawn || 0, glError: g.error || 0, unbound: g.unbound || null,
        programs: Object.values(g.programs || {}).map(p => p.failed ? 'failed' : 'ok'), textures: Object.keys(g.textures || {}).length,
        centre: el.__metalCentre, matrix: (el.__metalMatrix || []).map(v => +v.toPrecision(4)) };
    }));
    // The layers the scene must add (#1556): each one is checked on its own, so a layer that is
    // missing or draws nothing fails even when the others draw.
    check('the run names the layers it must find', expected.length > 0, 'pass --layers');
    for (const id of expected) check(`the app added its ${id} layer to the map`, state.present.includes(id), `present: ${state.present.join(', ') || 'none'}`);
    check('GL JS asked the app to draw them', state.frames > 0, `frames ${state.frames}, last answer ${state.answer} bytes`);
    // Each layer's own pixels, once the map is still: two frames with the layer hidden (the
    // control: what changes by itself), then one shown. The layer counts as drawing when the shown
    // frame differs from the hidden one in at least 0.5% of the pixels and in ten times as many
    // as the control changed.
    for (const id of expected.filter(id => state.present.includes(id))) {
      const diff = await Promise.race([page.evaluate((id) => new Promise((done) => {
        const el = [...document.querySelectorAll('div')].find(d => d.__map), map = el.__map;
        const grab = () => new Promise((got) => { map.once('render', () => {
          const gl = map.getCanvas().getContext('webgl2');
          const w = gl.drawingBufferWidth, h = gl.drawingBufferHeight, px = new Uint8Array(w * h * 4);
          gl.readPixels(0, 0, w, h, gl.RGBA, gl.UNSIGNED_BYTE, px); got(px);
        }); map.triggerRepaint(); });
        // An app that restyles the map on a timer (OscarWeather pulses its location dot) keeps it
        // from ever going idle, so settle for two seconds of drawing when no idle comes.
        const still = () => new Promise((ok) => {
          if (map.loaded()) return ok();
          const t = setTimeout(() => { map.off('idle', ok); ok(); }, 2000);
          map.once('idle', () => { clearTimeout(t); ok(); });
        });
        const grabOrTimeout = () => Promise.race([grab(), new Promise((no) => setTimeout(() => no(new Error('no frame drawn in 10 s')), 10000))]);
        const count = (a, b) => { let n = 0; for (let i = 0; i < a.length; i += 4) if (Math.abs(a[i] - b[i]) + Math.abs(a[i + 1] - b[i + 1]) + Math.abs(a[i + 2] - b[i + 2]) > 12) n++; return n; };
        (async () => {
          await still();
          // The layer's own draws left out, not its visibility: the page re-adds custom layers with
          // every restyle, which an app that restyles on a timer does several times a second.
          el.__metalSkip = id; await still();
          const hiddenA = await grabOrTimeout(); const hiddenB = await grabOrTimeout();
          el.__metalSkip = null; await still();
          const shown = await grabOrTimeout();
          // How much of the frame isn't the clear colour, and the middle pixel, to tell a frame
          // read empty from one where the layer drew nothing.
          let filled = 0; for (let i = 0; i < shown.length; i += 4) if (shown[i] + shown[i + 1] + shown[i + 2] + shown[i + 3] > 0) filled++;
          const mid = 4 * ((map.getCanvas().height >> 1) * map.getCanvas().width + (map.getCanvas().width >> 1));
          done({ changed: count(shown, hiddenB), control: count(hiddenA, hiddenB), of: shown.length / 4, filled,
            middle: [...shown.slice(mid, mid + 4)], middleHidden: [...hiddenB.slice(mid, mid + 4)] });
        })().catch((e) => done({ error: String(e) }));
      }), id).catch(e => ({ error: String(e) })),
        // A page too busy to answer at all fails the check instead of holding the job.
        new Promise((done) => setTimeout(() => done({ error: 'the page gave no answer in 90 s' }), 90000))]);
      info(`layer ${id}`, diff);
      const ok = !!diff && !diff.error && diff.changed >= 0.005 * diff.of && diff.changed >= 10 * Math.max(diff.control, 1);
      check(`the ${id} layer draws its own pixels`, ok, JSON.stringify(diff));
    }
    // How long the app takes to answer each of GL JS's draw calls (its Metal frame, as JSON,
    // from the debug build the run makes, for the app's screenshot mode), and how large the answers are, over three seconds of drawing.
    const timing = await Promise.race([page.evaluate(() => new Promise((done) => {
      const el = [...document.querySelectorAll('div')].find(d => d.__map), map = el.__map, ask = el.__ask, times = [];
      let lastParts = null, lastBufferBytes = null;
      el.__ask = (question) => {
        // The app adds its own split of the time only when asked.
        const timed = typeof question === 'string' ? question.replace(/\}$/, ',"timing":true}') : question;
        const t = performance.now(); const answer = ask(timed); const asked = performance.now() - t;
        // The app's own split (the layer's drawing, then the frame written), and the page's parse.
        const split = answer && answer.match(/"ms":\[([0-9.e+-]+),([0-9.e+-]+)\]/);
        const tail = answer && answer.match(/"parts":\[([^\]]*)\],"bufferBytes":([0-9]+)\}$/);
        if (tail) { lastParts = tail[1]; lastBufferBytes = +tail[2]; }
        const p = performance.now(); if (answer) JSON.parse(answer); const parsed = performance.now() - p;
        times.push([asked, answer ? answer.length : 0, split ? +split[1] : null, split ? +split[2] : null, parsed]);
        return answer;
      };
      const tick = setInterval(() => map.triggerRepaint(), 50);
      setTimeout(() => {
        clearInterval(tick); el.__ask = ask;
        const ms = times.map(t => t[0]).sort((a, b) => a - b), bytes = times.reduce((n, t) => n + t[1], 0);
        const at = (q) => ms.length ? +ms[Math.min(ms.length - 1, Math.floor(q * ms.length))].toFixed(2) : null;
        const median = (i) => { const v = times.map(t => t[i]).filter(x => x !== null).sort((a, b) => a - b); return v.length ? +v[v.length >> 1].toFixed(2) : null; };
        done({ answers: ms.length, medianMs: at(0.5), p90Ms: at(0.9), maxMs: ms.length ? +ms[ms.length - 1].toFixed(2) : null, meanBytes: ms.length ? Math.round(bytes / ms.length) : 0,
          medianDrawMs: median(2), medianWriteMs: median(3), medianParseMs: median(4), lastWriteParts: lastParts, lastBufferBytes });
      }, 3000);
    })).catch(e => ({ error: String(e) })), new Promise((done) => setTimeout(() => done({ error: 'the page gave no answer in 30 s' }), 30000))]);
    info('the app\'s draw answers (debug build)', timing);
    // --moves-east <layer>: the made-up wind blows from the west, so what the layer draws should
    // move east. Two frames of the layer's own pixels (those that differ from the frame without
    // it) a second apart, compared two ways (see the check below).
    const eastArg = process.argv.indexOf('--moves-east');
    const eastId = eastArg > 0 ? process.argv[eastArg + 1] : null;
    if (eastId && state.present.includes(eastId)) {
      const motion = await Promise.race([page.evaluate((id) => new Promise((done) => {
        const el = [...document.querySelectorAll('div')].find(d => d.__map), map = el.__map;
        const grab = () => new Promise((got, no) => {
          const t = setTimeout(() => no(new Error('no frame drawn in 10 s')), 10000);
          map.once('render', () => {
            clearTimeout(t);
            const gl = map.getCanvas().getContext('webgl2');
            const w = gl.drawingBufferWidth, h = gl.drawingBufferHeight, px = new Uint8Array(w * h * 4);
            gl.readPixels(0, 0, w, h, gl.RGBA, gl.UNSIGNED_BYTE, px); got({ px, w, h });
          }); map.triggerRepaint();
        });
        const wait = (ms) => new Promise((ok) => setTimeout(ok, ms));
        (async () => {
          el.__metalSkip = id; await wait(500);
          const base = await grab();
          el.__metalSkip = null; await wait(500);
          const a = await grab(); await wait(1000); const b = await grab();
          const mask = (f) => { const m = new Uint8Array(f.w * f.h); for (let i = 0, j = 0; i < f.px.length; i += 4, j++) m[j] = Math.abs(f.px[i] - base.px[i]) + Math.abs(f.px[i + 1] - base.px[i + 1]) + Math.abs(f.px[i + 2] - base.px[i + 2]) > 12 ? 1 : 0; return m; };
          const ma = mask(a), mb = mask(b), w = a.w, h = a.h;
          const points = []; for (let j = 0; j < ma.length; j++) if (ma[j]) points.push(j);
          const R = 40, score = (dx, dy) => { let n = 0; for (const j of points) { const x = j % w + dx, y = ((j / w) | 0) + dy; if (x >= 0 && x < w && y >= 0 && y < h && mb[y * w + x]) n++; } return n; };
          let east = { n: -1 }, west = { n: -1 }, north = { n: -1 }, south = { n: -1 };
          for (let dy = -R; dy <= R; dy++) for (let dx = -R; dx <= R; dx++) {
            if (Math.abs(dx) <= 1 && Math.abs(dy) <= 1) continue;
            const s = score(dx, dy);
            // readPixels rows run bottom up, so a larger y is further north.
            if (Math.abs(dy) < Math.abs(dx)) { if (dx > 0 && s > east.n) east = { n: s, dx, dy }; if (dx < 0 && s > west.n) west = { n: s, dx, dy }; }
            else if (Math.abs(dx) < Math.abs(dy)) { if (dy > 0 && s > north.n) north = { n: s, dx, dy }; if (dy < 0 && s > south.n) south = { n: s, dx, dy }; }
          }
          // Where the layer newly drew: a trail's head moving east lands just east of where the
          // trail was, so a new pixel has the old drawing to its west, not to its east.
          let fresh = 0, oldToWest = 0, oldToEast = 0, oldToNorth = 0, oldToSouth = 0;
          const at = (m, x, y) => x >= 0 && x < w && y >= 0 && y < h && m[y * w + x] === 1;
          for (let j = 0; j < mb.length; j++) {
            if (!mb[j] || ma[j]) continue;
            fresh++;
            const x = j % w, y = (j / w) | 0;
            const near = (dx, dy) => [1, 2, 3].some(k => at(ma, x + k * dx, y + k * dy));
            if (near(-1, 0)) oldToWest++; if (near(1, 0)) oldToEast++; if (near(0, 1)) oldToNorth++; if (near(0, -1)) oldToSouth++;
          }
          done({ points: points.length, still: score(0, 0), east, west, north, south, fresh, oldToWest, oldToEast, oldToNorth, oldToSouth });
        })().catch((e) => done({ error: String(e) }));
      }), eastId).catch(e => ({ error: String(e) })),
        new Promise((done) => setTimeout(() => done({ error: 'the page gave no answer in 90 s' }), 90000))]);
      info(`motion of ${eastId}`, motion);
      // Two signs, both needed: the later frame matches the earlier one shifted east better than
      // shifted west, and where it newly drew, the earlier drawing lies mostly to the west.
      const m = motion && !motion.error ? motion : null;
      check(`the ${eastId} layer moves east with a west wind`, !!m && m.points >= 100 && m.fresh >= 20 && m.east.n > m.west.n && m.east.n > Math.max(m.north.n, m.south.n)
        && m.oldToWest >= 2 * Math.max(m.oldToEast, m.oldToNorth, m.oldToSouth, 1), JSON.stringify(motion));
    }
  }
}
info('network requests (host and path)', [...requests.entries()].map(([k, n]) => `${k} x${n}`).slice(0, 60));
info('the app\'s map log', [...new Set(mapLog)]);
if (mapLogTail.length) info('the end of the map log', mapLogTail);
info('refused or failed requests', [...new Set(refused)].slice(0, 30));
if (relayLive) info('relayed answers from the app\'s server (status, type, size, JSON shape)', Object.fromEntries(relayed));
if (madeUpWind) info('wind requests the test answered', Object.fromEntries(windAsked));
// The browser refusing the app's own server (it sends no CORS header for web pages) is what a
// page can't change, not a fault of ours: those refusals, and the failed loads that go with
// them one for one, are reported apart.
const corsRefusals = problems.filter(p => /blocked by CORS policy/.test(p));
let failedLoads = corsRefusals.length;
let declinedLoads = problems.filter(p => p.startsWith('HTTP 404: ') && declined.has(p.slice(10))).length;
if (declined.size) info('requests the test answered with 404 on purpose', [...declined]);
const otherProblems = problems.filter(p => {
  if (/blocked by CORS policy/.test(p)) return false;
  if (p.startsWith('HTTP 404: ') && declined.has(p.slice(10))) return false;
  if (/status of 404/.test(p) && declinedLoads > 0) { declinedLoads--; return false; }
  if (/Failed to load resource: net::ERR_FAILED/.test(p) && failedLoads > 0) { failedLoads--; return false; }
  return true;
});
if (corsRefusals.length) info('requests the browser refused for want of CORS headers', [...new Set(corsRefusals.map(p => (p.match(/at '([^'?]+)/) || [])[1] || p))]);
check('no page errors', otherProblems.length === 0, [...otherProblems.filter(p => p.startsWith('HTTP')), ...otherProblems.filter(p => !p.startsWith('HTTP'))].slice(0, 8).join(' | '));
await browser.close();
console.log(failures === 0 ? 'OscarWeather run: all passed' : `OscarWeather run: ${failures} failed`);
process.exit(failures === 0 ? 0 : 1);
