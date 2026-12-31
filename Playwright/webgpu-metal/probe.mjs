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
let bad = 0; const report = {};
for (const [device, viewport, scale] of [['wide', { width: 900, height: 600 }, 1], ['phone', { width: 390, height: 844 }, 2]]) for (const scene of scenes) {
  if (device === 'phone' && !/^(cubes|glow)$/.test(scene)) continue;
  const name = `${device}-${scene.replace(/[&=]/g, '-')}`, log = [];
  const page = await browser.newPage({ viewport, deviceScaleFactor: scale });
  page.on('console', m => log.push(`${m.type()}: ${m.text().slice(0, 1500)}`)); page.on('pageerror', e => log.push('pageerror: ' + String(e.stack || e).slice(0, 1500)));
  if (!real) await page.addInitScript(() => {
    const get = HTMLCanvasElement.prototype.getContext;
    HTMLCanvasElement.prototype.getContext = function (kind, ...rest) {
      if (kind !== 'webgpu') return get.call(this, kind, ...rest);
      const canvas = this; let config, texture;
      return canvas.__stand ??= { configure(c) { config = c; texture = null; }, getCurrentTexture() {
        if (!texture || texture.width !== canvas.width || texture.height !== canvas.height) texture = config.device.createTexture({ size: [canvas.width, canvas.height], format: config.format, viewFormats: config.viewFormats, usage: config.usage | GPUTextureUsage.COPY_SRC });
        return texture; }, get texture() { return texture; }, get format() { return config.format; } };
    };
  });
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
writeFileSync(`${out}/report.json`, JSON.stringify(report, null, 1)); await browser.close(); process.exit(bad ? 1 : 0);
