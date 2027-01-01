// Metal through WebGPU on Examples/MetalDemo: opens each scene, waits for frames, reads what was
// drawn and says what the runtime counted and complained of.
//
//   node probe.mjs <url> [--out dir] [--real] [--channel chrome] [--headed] [--scenes a,b]
//
// Without --real the browser draws with a software GPU, whose canvases a screenshot shows blank:
// the canvas's WebGPU context is then a stand-in with a texture the probe reads back.
import { chromium } from 'playwright';
import { mkdirSync, writeFileSync } from 'node:fs';
const args = process.argv.slice(2), url = args[0], opt = (n, d) => { const i = args.indexOf(n); return i >= 0 ? args[i + 1] : d; };
const out = opt('--out', 'out'), real = args.includes('--real'); mkdirSync(out, { recursive: true });
const scenes = opt('--scenes', 'cubes,particles,fractal,glow,swarm,swarm&kind=instances&count=20000').split(',');
const software = ['--enable-unsafe-webgpu', '--enable-unsafe-swiftshader', '--use-angle=swiftshader', '--use-webgpu-adapter=swiftshader', '--enable-features=Vulkan'];
// An installed Chrome takes only the new headless mode, which Playwright 1.47 doesn't ask for.
const channel = opt('--channel', undefined), headed = args.includes('--headed');
const browser = await chromium.launch({ headless: !headed && !channel, channel, args: [...(real ? [] : software), ...(channel && !headed ? ['--headless=new'] : [])] });
console.log('browser', browser.version());
// The stand-in for a canvas's WebGPU context on a software GPU.
const standIn = () => {
    const get = HTMLCanvasElement.prototype.getContext;
    HTMLCanvasElement.prototype.getContext = function (kind, ...rest) {
      if (kind !== 'webgpu') return get.call(this, kind, ...rest);
      const canvas = this; let config, texture;
      return canvas.__stand ??= { configure(c) { config = c; texture = null; }, getCurrentTexture() {
        if (!texture || texture.width !== canvas.width || texture.height !== canvas.height) texture = config.device.createTexture({ size: [canvas.width, canvas.height], format: config.format, viewFormats: config.viewFormats, usage: config.usage | GPUTextureUsage.COPY_SRC });
        return texture; }, get texture() { return texture; }, get format() { return config.format; } };
    };
};
let bad = 0; const report = {};
for (const [device, viewport, scale] of [['wide', { width: 900, height: 600 }, 1], ['phone', { width: 390, height: 844 }, 2]]) for (const scene of scenes) {
  if (device === 'phone' && !/^(cubes|glow)$/.test(scene)) continue;
  const name = `${device}-${scene.replace(/[&=]/g, '-')}`, log = [];
  const page = await browser.newPage({ viewport, deviceScaleFactor: scale });
  page.on('console', m => log.push(`${m.type()}: ${m.text().slice(0, 1500)}`)); page.on('pageerror', e => log.push('pageerror: ' + String(e.stack || e).slice(0, 1500)));
  if (!real) await page.addInitScript(standIn);
  let result;
  try {
    await page.goto(`${url}?scene=${scene}`, { waitUntil: 'commit', timeout: 120000 });
    const died = new Promise((_, no) => page.once('pageerror', no)); died.catch(() => {});
    await Promise.race([died, page.waitForFunction(() => { const v = [...(globalThis.__swiftuiwebMetal?.views ?? [])][0]; if (globalThis.__swiftuiwebGPU?.reason && !globalThis.__swiftuiwebGPU.device) throw new Error('no GPU: ' + globalThis.__swiftuiwebGPU.reason); return v && v.frames >= 40; }, null, { timeout: real ? 40000 : 120000 })]);
    result = await page.evaluate(async () => {
      const M = globalThis.__swiftuiwebMetal, v = [...M.views][0], c = v.canvas, stand = c.__stand;
      const facts = { frames: v.frames, held: v.held, ms: +(v.spent / v.frames).toFixed(2), stats: M.stats, errors: M.errors, size: [c.width, c.height], gpu: globalThis.__swiftuiwebGPU.name, presents: M.presents };
      if (!stand) return facts;
      const dev = globalThis.__swiftuiwebGPU.device, t = stand.texture, row = Math.ceil(t.width * 4 / 256) * 256, b = dev.createBuffer({ size: row * t.height, usage: GPUBufferUsage.MAP_READ | GPUBufferUsage.COPY_DST }), e = dev.createCommandEncoder();
      e.copyTextureToBuffer({ texture: t }, { buffer: b, bytesPerRow: row }, [t.width, t.height]); dev.queue.submit([e.finish()]); await b.mapAsync(GPUMapMode.READ);
      const a = new Uint8Array(b.getMappedRange()), image = new ImageData(t.width, t.height), swap = stand.format.startsWith('bgra');
      for (let y = 0; y < t.height; y++) for (let x = 0; x < t.width; x++) { const i = y * row + x * 4, o = (y * t.width + x) * 4; image.data[o] = a[i + (swap ? 2 : 0)]; image.data[o + 1] = a[i + 1]; image.data[o + 2] = a[i + (swap ? 0 : 2)]; image.data[o + 3] = 255; }
      const d = document.createElement('canvas'); d.width = t.width; d.height = t.height; d.getContext('2d').putImageData(image, 0, 0); facts.picture = d.toDataURL('image/png');
      const seen = new Set(new Uint32Array(image.data.buffer)); facts.colours = seen.size;
      return facts;
    });
    if (result.picture) { writeFileSync(`${out}/${name}-drawn.png`, Buffer.from(result.picture.split(',')[1], 'base64')); delete result.picture; }
  } catch (e) { result = { failed: String(e).slice(0, 400), state: await page.evaluate(() => ({ gpu: globalThis.__swiftuiwebGPU && { reason: __swiftuiwebGPU.reason, name: __swiftuiwebGPU.name, device: !!__swiftuiwebGPU.device }, errors: globalThis.__swiftuiwebMetal?.errors, views: globalThis.__swiftuiwebMetal?.views?.size, frames: [...(globalThis.__swiftuiwebMetal?.views ?? [])].map(v => v.frames), modules: Object.keys(globalThis.__swiftuiwebElements?.modules ?? {}) })).catch(String) }; }
  await page.screenshot({ path: `${out}/${name}.png` }).catch(() => {});
  result.log = log.filter(l => !/favicon|Failed to load resource/.test(l)).slice(0, 30);
  const ok = !result.failed && !result.errors.length && !(result.colours < 8);   // a blank canvas is one colour if (!ok) bad++;
  report[name] = result; console.log(ok ? 'PASS' : 'FAIL', name, JSON.stringify(result));
  await page.close();
}
// A command buffer is completed when the GPU says so, whether or not the app gave it a handler (issue
// 1571): the page holds the GPU's answer back, then lets it come, or fail.
{
  const page = await browser.newPage(); const log = []; page.on('pageerror', e => log.push(String(e).slice(0, 400)));
  if (!real) await page.addInitScript(standIn);
  await page.addInitScript(() => {
    const real = globalThis.GPUQueue?.prototype.onSubmittedWorkDone; if (!real) return;
    GPUQueue.prototype.onSubmittedWorkDone = function () { const held = globalThis.__held; return held ? held.then(() => real.call(this)) : real.call(this); };
    globalThis.__hold = () => { globalThis.__held = new Promise((yes, no) => { globalThis.__answer = ok => { globalThis.__held = null; ok ? yes() : no(new Error('held back, then failed')); }; }); };
  });
  let failed = '';
  try {
    await page.goto(`${url}?scene=cubes&check=completion`, { waitUntil: 'commit', timeout: 120000 });
    await page.waitForFunction(() => globalThis.__metalCheck, null, { timeout: 120000 });
    failed = await page.evaluate(async () => {
      const check = globalThis.__metalCheck, wait = ms => new Promise(r => setTimeout(r, ms)), until = async (f) => { for (let i = 0; i < 100 && !f(); i++) await wait(50); return f(); };
      const scheduled = 3, completed = 4, error = 5, wrong = [];
      const expect = (what, is) => { if (!is) wrong.push(`${what} (status ${check.status()}, value ${check.value()}, handled ${check.handled()})`); };
      for (const handler of [false, true]) for (const looks of [true, false]) {
        const name = `${handler ? 'with' : 'without'} a handler, ${looks ? 'polled' : 'looked at late'}`;
        __hold(); check.start(handler, 4, false);
        if (looks) expect(`${name}: scheduled at once`, check.status() === scheduled);
        await wait(300);
        if (looks) expect(`${name}: still scheduled while the GPU works`, check.status() === scheduled);
        expect(`${name}: nothing written yet`, check.value() === 0 && check.handled() === 0);
        __answer(true); if (!looks) await wait(500);
        expect(`${name}: completed`, await until(() => check.status() === completed));
        expect(`${name}: the copy is there`, check.value() === 707 && check.handled() === (handler ? 1 : 0));
      }
      for (const handler of [false, true]) {
        __hold(); check.start(handler, 4, false); await wait(100); __answer(false);
        expect(`${handler ? 'with' : 'without'} a handler: a failed GPU is an error`, await until(() => check.status() === error) && check.handled() === (handler ? 1 : 0));
      }
      // What a frame's commands wrote in shared memory is there with it, however large (issue 1574).
      for (const presents of [false, true]) for (const length of [65536, 65540, 4 << 20]) for (const handler of [true, false]) {
        const name = `${length} bytes ${presents ? 'with a frame' : 'alone'}, ${handler ? 'handler' : 'polled'}`;
        check.start(handler, length, presents); if (!handler) check.status();
        expect(`${name}: completed`, await until(() => handler ? check.handled() === 1 : check.status() === completed));
        expect(`${name}: both ends are there`, check.value() === 707);
      }
      for (const red of [200, 90, 30]) {
        check.draw(red); expect(`a texture with a frame: completed`, await until(() => check.handled() === 1));
        expect(`a texture with a frame: ${red}, not ${check.red()}`, check.red() === red);
      }
      // Two shader files that include their own Shade.h, one of 3 and one of 7 (issue 1585).
      expect('shades: the kernels are in the library', check.shades()); expect('shades: completed', await until(() => check.handled() === 1));
      expect(`shades: 307, not ${check.value()}`, check.value() === 307);
      return wrong.concat(wrong.length ? globalThis.__swiftuiwebMetal.errors : []).join('; ');
    });
  } catch (e) { failed = String(e).slice(0, 400); }
  failed ||= log.join('; '); if (failed) bad++;
  report.completion = { failed }; console.log(failed ? 'FAIL' : 'PASS', 'completion', failed);
  await page.close();
}
// The page's line looks at the scene's canvas (issue 1600). `__shows` says what it finds there: the
// stand-in leaves the canvas itself empty.
const looks = (real) => {
  const draw = CanvasRenderingContext2D.prototype.drawImage;
  if (!real) globalThis.__shows ??= true;
  CanvasRenderingContext2D.prototype.drawImage = function (from, ...rest) {
    const view = [...(globalThis.__swiftuiwebMetal?.views ?? [])].some(v => v.canvas === from);
    if (!view || globalThis.__shows === undefined) return draw.call(this, from, ...rest);
    if (globalThis.__shows) { this.fillStyle = '#123456'; this.fillRect(0, 0, 9, 9); }
  };
};
const shows = async (page, until, first, then) => { if (!await until(first)) throw new Error('never said ' + first); await page.evaluate(then => { globalThis.__shows = then; }, then); };
// The page always shows something (Examples/MetalDemo/index.html): its line over the scene, or why
// there is none.
for (const [name, text, prepare, act] of [
  ['drawn', /^Drawn with WebGPU, \d+ frames a second$/],
  ['empty', /but the picture looks empty/, page => page.addInitScript(() => { globalThis.__shows = false; })],
  ['drawn-then-empty', /but the picture looks empty/, null, (page, until) => shows(page, until, /^Drawn with/, false)],
  ['empty-then-drawn', /^Drawn with WebGPU, \d+ frames a second$/, page => page.addInitScript(() => { globalThis.__shows = false; }), (page, until) => shows(page, until, /looks empty/, true)],
  ['no-webgpu', /can't start here: this browser has no WebGPU/, page => page.addInitScript(() => Object.defineProperty(Navigator.prototype, 'gpu', { get: () => undefined }))],
  ['no-adapter', /can't start here: WebGPU found no GPU it can use/, page => page.addInitScript(() => { GPU.prototype.requestAdapter = async () => null; })],
  ['no-wasm', /couldn't start: HTTP 404 for MetalDemo\.wasm/, page => page.route('**/MetalDemo.wasm', r => r.fulfill({ status: 404, body: '' }))],
  ['no-bundle', /couldn't start: /, page => page.route('**/index.js', r => r.fulfill({ status: 404, body: '' }))],
  ['lost', /^The GPU stopped: /, null, page => page.evaluate(() => globalThis.__swiftuiwebGPU.device.destroy())],
]) {
  const page = await browser.newPage({ viewport: { width: 390, height: 844 } });
  if (!real) await page.addInitScript(standIn);
  await prepare?.(page); await page.addInitScript(looks, real);
  const shown = () => page.evaluate(() => [...document.querySelectorAll('#loading.failed .status, #says:not([hidden])')].filter(e => e.checkVisibility()).map(e => e.textContent).join(' / '));
  const until = async (is) => { for (let i = 0; i < 120; i++) { if (is.test(await shown())) return true; await new Promise(r => setTimeout(r, 500)); } return false; };
  let ok = false;
  try { await page.goto(url, { waitUntil: 'commit', timeout: 120000 }); if (act) { await until(/frames a second/); await act(page, until); } ok = await until(text); } catch (e) { report[`page-${name}-error`] = String(e).slice(0, 300); }
  const says = await shown().catch(String); if (!ok) bad++;
  await page.screenshot({ path: `${out}/page-${name}.png` }).catch(() => {});
  report[`page-${name}`] = { ok, says }; console.log(ok ? 'PASS' : 'FAIL', `page-${name}`, says);
  await page.close();
}
// An MTKView on the WebGL2 device draws on a page with no map on it (issue 1613), WebGPU or not.
{
  const page = await browser.newPage({ viewport: { width: 900, height: 600 } });
  await page.addInitScript(() => Object.defineProperty(Navigator.prototype, 'gpu', { get: () => undefined }));
  let colours = 0, says = '';
  try {
    await page.goto(`${url}?scene=swarm&gpu=webgl&count=200&bare`, { waitUntil: 'commit', timeout: 120000 });
    await page.waitForFunction(() => globalThis.__swiftuiwebMetalView?.frames >= 20 && getComputedStyle(document.querySelector('#loading')).display === 'none', null, { timeout: 120000 });
    const shot = await page.screenshot({ path: `${out}/webgl.png` });
    colours = await page.evaluate(async (png) => { const i = new Image(); i.src = 'data:image/png;base64,' + png; await i.decode(); const c = document.createElement('canvas'); c.width = i.width; c.height = i.height; const d = c.getContext('2d'); d.drawImage(i, 0, 0); return new Set(new Uint32Array(d.getImageData(0, 0, i.width, i.height).data.buffer)).size; }, shot.toString('base64'));
  } catch (e) { says = String(e).slice(0, 300); }
  const ok = colours >= 8; if (!ok) bad++;
  report.webgl = { ok, colours, says }; console.log(ok ? 'PASS' : 'FAIL', 'webgl', colours, says);
  await page.close();
}
// What the app paints behind a see-through MTKView stays (issue 1589): the stand-in leaves the view's
// own canvas clear, so the page shows the orange behind it.
if (!real) {
  const page = await browser.newPage({ viewport: { width: 390, height: 844 } }); await page.addInitScript(standIn);
  let colour = 'nothing', above = false;
  try {
    await page.goto(`${url}?scene=cubes&over&bare`, { waitUntil: 'commit', timeout: 120000 });
    await page.waitForFunction(() => [...(globalThis.__swiftuiwebMetal?.views ?? [])][0]?.frames >= 20 && !document.querySelector('#loading:not(.done)'), null, { timeout: 120000 });
    await new Promise(r => setTimeout(r, 1000));
    above = await page.evaluate(() => !!document.querySelector('[data-metal-over] canvas'));
    const shot = await page.screenshot({ path: `${out}/see-through.png` });
    colour = await page.evaluate(async (png) => { const i = new Image(); i.src = 'data:image/png;base64,' + png; await i.decode(); const c = document.createElement('canvas'); c.width = i.width; c.height = i.height; const d = c.getContext('2d'); d.drawImage(i, 0, 0); return [...d.getImageData(i.width / 2, i.height / 2, 1, 1).data].slice(0, 3).join(' '); }, shot.toString('base64'));
  } catch (e) { colour = String(e).slice(0, 300); }
  const [r, g, b] = colour.split(' ').map(Number), ok = above && r > 220 && g > 110 && g < 180 && b < 90; if (!ok) bad++;
  report['see-through'] = { ok, colour, above }; console.log(ok ? 'PASS' : 'FAIL', 'see-through', colour, above ? 'above' : 'beneath');
  await page.close();
}
writeFileSync(`${out}/report.json`, JSON.stringify(report, null, 1)); await browser.close(); process.exit(bad ? 1 : 0);
