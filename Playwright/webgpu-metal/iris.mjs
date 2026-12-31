// OldOS's iris closing and opening: what its MTKView drew, read back every few frames.
//   node iris.mjs <url> <out>
import { chromium } from 'playwright'; import { writeFileSync } from 'node:fs';
const [url, out] = process.argv.slice(2);
const browser = await chromium.launch({ args: ['--enable-unsafe-webgpu', '--enable-unsafe-swiftshader', '--use-angle=swiftshader', '--use-webgpu-adapter=swiftshader', '--enable-features=Vulkan', '--use-fake-device-for-media-stream', '--use-fake-ui-for-media-stream'] });
const page = await browser.newPage({ viewport: { width: 390, height: 640 } }), log = [];
page.on('console', m => log.push(`${m.type()}: ${m.text().slice(0, 800)}`)); page.on('pageerror', e => log.push('pageerror: ' + String(e.stack || e).slice(0, 1500)));
await page.addInitScript(() => {   // a software GPU's canvases can't be read, so a texture stands in
  const get = HTMLCanvasElement.prototype.getContext;
  HTMLCanvasElement.prototype.getContext = function (kind, ...rest) {
    if (kind !== 'webgpu') return get.call(this, kind, ...rest);
    const canvas = this; let config, texture;
    return canvas.__stand ??= { configure(c) { config = c; texture = null; }, getCurrentTexture() {
      if (!texture || texture.width !== canvas.width || texture.height !== canvas.height) texture = config.device.createTexture({ size: [canvas.width, canvas.height], format: config.format, viewFormats: config.viewFormats, usage: config.usage | GPUTextureUsage.COPY_SRC });
      canvas.__drawn = (canvas.__drawn || 0) + 1; return texture; }, get texture() { return texture; }, get format() { return config.format; } };
  };
});
await page.goto(url, { waitUntil: 'commit' });
let shots = 0, most = 0, least = 1, tries = 0, last = -1;
while (shots < 16 && tries++ < 300) {
  await page.waitForTimeout(60);
  const got = await page.evaluate(async (last) => {
    const M = globalThis.__swiftuiwebMetal, v = M && [...M.views][0], c = v?.canvas, t = c?.__stand?.texture; if (!t || c.__drawn === last) return null;
    const dev = globalThis.__swiftuiwebGPU.device, row = Math.ceil(t.width * 4 / 256) * 256, b = dev.createBuffer({ size: row * t.height, usage: 9 }), e = dev.createCommandEncoder(), drawn = c.__drawn;
    e.copyTextureToBuffer({ texture: t }, { buffer: b, bytesPerRow: row }, [t.width, t.height]); dev.queue.submit([e.finish()]); await b.mapAsync(1);
    const a = new Uint8Array(b.getMappedRange()), image = new ImageData(t.width, t.height); let seen = 0;
    for (let y = 0; y < t.height; y++) for (let x = 0; x < t.width; x++) { const i = y * row + x * 4, o = (y * t.width + x) * 4, k = a[i + 3]; image.data[o] = a[i + 2]; image.data[o + 1] = a[i + 1]; image.data[o + 2] = a[i]; image.data[o + 3] = k; if (k) seen++; }
    const d = document.createElement('canvas'); d.width = t.width; d.height = t.height; const g = d.getContext('2d'); g.putImageData(image, 0, 0); const f = document.createElement('canvas'); f.width = d.width; f.height = d.height; const h = f.getContext('2d'); h.fillStyle = '#4aa'; h.fillRect(0, 0, f.width, f.height); h.drawImage(d, 0, 0);
    return { drawn, seen: +(seen / t.width / t.height).toFixed(3), size: [t.width, t.height], over: !!c.closest('[data-metal-over]'), url: f.toDataURL('image/png') };
  }, last).catch(e => ({ error: String(e) }));
  if (!got) continue; if (got.error) { console.log(got.error); break; }
  last = got.drawn; writeFileSync(`${out}/iris-${String(shots).padStart(2, '0')}.png`, Buffer.from(got.url.split(',')[1], 'base64')); delete got.url; shots++; most = Math.max(most, got.seen); least = Math.min(least, got.seen); console.log(JSON.stringify(got));
}
await page.screenshot({ path: `${out}/page.png` });
console.log(JSON.stringify(await page.evaluate(() => ({ gpu: globalThis.__swiftuiwebGPU?.name, stats: globalThis.__swiftuiwebMetal?.stats, errors: globalThis.__swiftuiwebMetal?.errors, views: globalThis.__swiftuiwebMetal?.views.size, videos: document.querySelectorAll('video').length }))));
console.log(log.filter(l => !/favicon/.test(l)).slice(0, 20).join('\n')); console.log(most > 0.9 && least < 0.9 ? 'PASS' : 'FAIL', shots, 'pictures, covering', least, 'to', most); await browser.close();
