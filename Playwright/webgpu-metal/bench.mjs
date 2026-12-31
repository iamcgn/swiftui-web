// The same Metal scene (Examples/MetalDemo's swarm) on the WebGPU device and the WebGL2 one of
// decision 0031: the app's Swift, the encoding and the page's replay timed as one frame, then
// twelve frames in a row with one wait for the GPU at the end.
//   node bench.mjs <url> [--out file] [--channel chrome] [--headed] [--software]
import { chromium } from 'playwright'; import { writeFileSync } from 'node:fs';
const args = process.argv.slice(2), opt = (n, d) => { const i = args.indexOf(n); return i >= 0 ? args[i + 1] : d; };
const browser = await chromium.launch({ headless: !args.includes('--headed'), channel: opt('--channel', undefined), args: args.includes('--software') ? ['--enable-unsafe-webgpu', '--enable-unsafe-swiftshader', '--use-angle=swiftshader', '--use-webgpu-adapter=swiftshader', '--enable-features=Vulkan'] : [] });
const rows = [];
for (const [kind, counts] of [['draws', [200, 1000, 4000]], ['instances', [1000, 10000, 50000]]]) for (const count of counts) for (const gpu of ['webgpu', 'webgl']) {
  const page = await browser.newPage({ viewport: { width: 1000, height: 700 }, deviceScaleFactor: 2 }), log = [];
  page.on('console', m => log.push(m.text().slice(0, 300))); page.on('pageerror', e => log.push(String(e).slice(0, 300)));
  let r;
  try {
    await page.goto(`${args[0]}?scene=swarm&bare&kind=${kind}&count=${count}&gpu=${gpu}`, { waitUntil: 'commit' });
    const died = new Promise((_, no) => page.once('pageerror', no)); died.catch(() => {});
    await Promise.race([died, page.waitForFunction(() => globalThis.__swiftuiwebMetalView?.frames >= 5, null, { timeout: 30000 })]);
    r = await page.evaluate(async () => {
      const v = globalThis.__swiftuiwebMetalView, one = new Uint8Array(4); v.stopped = true; cancelAnimationFrame(v.request);
      const settle = () => v.gl ? v.gl.readPixels(0, 0, 1, 1, v.gl.RGBA, v.gl.UNSIGNED_BYTE, one) : globalThis.__swiftuiwebGPU.device.queue.onSubmittedWorkDone();
      const frame = () => new Promise(requestAnimationFrame), middle = a => a.sort((x, y) => x - y)[a.length >> 1], script = [], total = [], swift = [], ask = v.ask, start = performance.now();
      v.ask = (...a) => { const s = performance.now(), r = ask(...a); swift.push(performance.now() - s); return r; };
      await settle();
      for (let b = 0; b < 15 && (b < 3 || performance.now() - start < 6000); b++) { await frame(); const a = performance.now(); for (let i = 0; i < 12; i++) { const s = performance.now(); v.step(s); script.push(performance.now() - s); } await settle(); total.push((performance.now() - a) / 12); }
      return { script: +middle(script).toFixed(2), ask: +middle(swift).toFixed(2), batches: total.length, total: +middle(total).toFixed(2), frames: v.frames, errors: globalThis.__swiftuiwebMetal?.errors, gl: v.gl?.getError() };
    });
    if (count === counts[1]) await page.screenshot({ path: `${opt('--shots', '.')}/bench-${kind}-${gpu}.png` });
  } catch (e) { r = { failed: String(e).slice(0, 200) }; }
  rows.push({ kind, count, gpu, ...r, log: log.slice(0, 5) }); console.log(JSON.stringify(rows.at(-1))); await page.close();
}
writeFileSync(opt('--out', 'bench.json'), JSON.stringify(rows, null, 1)); await browser.close();
