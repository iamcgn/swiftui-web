// Preloaded (node --import) into the apps' own probes: each screenshot a probe takes also writes
// the display list on screen to $RECORD_DIR/<probe>/<name>.json.gz. The probes stay as they are.
import path from 'node:path';
import { mkdirSync, writeFileSync, readFileSync } from 'node:fs';
import { gzipSync } from 'node:zlib';
import { fileURLToPath } from 'node:url';
const dir = process.env.RECORD_DIR;
const probe = path.basename(process.argv[1] || '', '.mjs').replace(/-probe$/, '');
const hook = readFileSync(path.join(path.dirname(fileURLToPath(import.meta.url)), 'recorder-page.js'), 'utf8');
if (dir && /-probe\.mjs$/.test(process.argv[1] || '')) {
  const { chromium } = await import('playwright');
  const launch = chromium.launch.bind(chromium);
  const patchPage = page => {
    if (page.__recorded) return page; page.__recorded = true;
    const shot = page.screenshot.bind(page);
    page.screenshot = async (o = {}) => {
      const png = await shot(o);
      if (o.path) try {
        const rec = await page.evaluate(() => window.__displayRecorder && window.__displayRecorder.take());
        if (rec && rec.frames.length) { mkdirSync(path.join(dir, probe), { recursive: true }); writeFileSync(path.join(dir, probe, path.basename(o.path, '.png') + '.json.gz'), gzipSync(JSON.stringify(rec))); }
      } catch (e) { console.log('record: ' + String(e).split('\n')[0]); }
      return png;
    };
    return page;
  };
  chromium.launch = async (options) => {
    const browser = await launch(options);
    const newContext = browser.newContext.bind(browser);
    browser.newContext = async (o) => {
      const context = await newContext(o);
      await context.addInitScript(hook);
      const newPage = context.newPage.bind(context);
      context.newPage = async () => patchPage(await newPage());
      return context;
    };
    browser.newPage = async (o) => (await browser.newContext(o)).newPage();
    return browser;
  };
}
