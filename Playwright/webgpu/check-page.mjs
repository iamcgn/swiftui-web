// Opens the built page, runs the test once at a desktop and a phone size, and keeps pictures and results.
//   node check-page.mjs <page dir> <out dir>
import { chromium } from 'playwright';
import { createServer } from 'node:http';
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { join } from 'node:path';
const [dir, out] = process.argv.slice(2); mkdirSync(out, { recursive: true });
const server = createServer((q, r) => { try { const f = q.url === '/' ? 'index.html' : q.url.slice(1); r.setHeader('content-type', f.endsWith('html') ? 'text/html' : 'application/json'); r.end(readFileSync(join(dir, f))); } catch { r.statusCode = 404; r.end(); } }).listen(0, '127.0.0.1');
await new Promise(r => server.on('listening', r));
const browser = await chromium.launch({ args: (process.env.CHROME_ARGS || '--enable-unsafe-webgpu --enable-unsafe-swiftshader --use-angle=swiftshader --use-webgpu-adapter=swiftshader --enable-features=Vulkan').split(' ') });
for (const [name, width, height, deviceScaleFactor] of [['desktop', 1280, 900, 1], ['phone', 390, 844, 2]].filter(x => !process.env.ONLY || x[0] === process.env.ONLY)) {
  const page = await browser.newPage({ viewport: { width, height }, deviceScaleFactor });
  page.on('pageerror', e => console.log(name, 'page error', String(e.stack).slice(0, 400)));
  page.on('console', m => m.type() === 'error' && console.log(name, m.text().slice(0, 300)));
  await page.goto(`http://127.0.0.1:${server.address().port}/`);
  await page.waitForFunction(() => !document.getElementById('start').disabled, null, { timeout: 60000 });
  await page.screenshot({ path: join(out, name + '-before.png') });
  await page.click('#start'); await page.waitForTimeout(15000); await page.screenshot({ path: join(out, name + '-during.png') });
  await page.waitForFunction(() => !document.getElementById('result').hidden, null, { timeout: 900000 });
  await page.waitForTimeout(500);
  await page.screenshot({ path: join(out, name + '-after.png'), fullPage: true });
  writeFileSync(join(out, name + '.json'), await page.evaluate(() => document.getElementById('text').value));
  console.log(name, await page.evaluate(() => document.getElementById('verdict').textContent + ' | ' + document.getElementById('more').textContent + ' | overflow ' + (document.documentElement.scrollWidth - innerWidth)));
  await page.close();
}
await browser.close(); server.close();
