// Does a corpus app start in Chromium? Built by scripts/run-corpus-app.sh as the scan builds it,
// the app is opened once and the run reports one line: STARTS (its first screen drew something),
// BLANK (frames came, with nothing in them), NO FRAME (no frame within the time), or CRASH (a wasm
// trap or a fatal error), with the first problems the page reported.
//
// The page never reaches a network: every request that isn't to the local server (or the page's
// own WASI shim, which CI serves locally) is refused and only its host is logged, so no app sends to a real service (a Sentry project, Firebase, an
// account) and none needs one. Nothing of the app is written out: no screenshots, no bundle.
//   node corpus/smoke.mjs <url> [--app Name] [--timeout 240000]
import { chromium } from 'playwright';
import { webglLaunch } from '../webgl-launch.mjs';
const args = process.argv.slice(2);
const url = args.find(a => !a.startsWith('--'));
const opt = (name, def) => { const i = args.indexOf(name); return i >= 0 ? args[i + 1] : def; };
const app = opt('--app', 'app');
// OscarWeather's first frame, with its Metal layers on software GL, took 104 s in one run and over 120 s in the next.
const timeout = Number(opt('--timeout', 240000));

const launch = await webglLaunch();
const browser = await chromium.launch({ headless: launch.headless, args: launch.args });
const context = await browser.newContext({ viewport: { width: 390, height: 844 }, hasTouch: true, isMobile: true, deviceScaleFactor: 2 });
const page = await context.newPage();
const problems = [];
let crashed = null;
const fatal = /RuntimeError|unreachable|Fatal error|fatalError|Precondition failed|Assertion failed|out of bounds|stack overflow/i;
const note = (line) => {
  // A trap's stack runs to several lines: those keep room for its frames.
  const text = line.slice(0, line.includes('\n      at ') ? 2400 : 300);
  if (problems.length < 8) problems.push(text);
  if (!crashed && fatal.test(line)) crashed = text;
};
// A wasm trap's stack names the functions it ran through (the module keeps its name section):
// the first frames say where a trap like a signature mismatch happened.
page.on('pageerror', e => note('pageerror: ' + e.message
  + (e.stack ? '\n      ' + e.stack.split('\n').slice(1, 13).map(l => l.trim().replace(/\(http:[^)]*\)/, '').slice(0, 180)).join('\n      ') : '')));
page.on('crash', () => { crashed = crashed || 'the page crashed'; });
page.on('console', m => { if (m.type() === 'error') note('console error: ' + m.text()); else if (fatal.test(m.text())) note(m.text()); });
const refused = new Map();
await context.route('**/*', route => {
  const u = new URL(route.request().url());
  if (u.hostname === '127.0.0.1' || u.hostname === 'localhost' || u.protocol === 'data:' || u.protocol === 'blob:') return route.continue();
  // The page's own runtime: PackageToJS's pages import the WASI shim from jsdelivr, which CI's
  // preload (ci-local-shim.mjs) answers from the copy npm installed here.
  if (u.hostname === 'cdn.jsdelivr.net' && u.pathname.startsWith('/npm/@bjorn3/browser_wasi_shim@')) return route.fallback();
  refused.set(u.hostname, (refused.get(u.hostname) || 0) + 1);
  return route.abort('internetdisconnected');
});

// What counts as the first screen drawing something: text, an image, a path or a rounded
// rectangle, or more than one rectangle (a window's background alone is one fill).
function content(list) {
  const shapes = list.filter(op => /^(drawText|drawImage|fillPath|strokePath|fillRRect)/.test(op));
  const rects = list.filter(op => op.startsWith('fillRect'));
  return shapes.length ? shapes : rects.length > 1 ? rects : [];
}

const started = Date.now();
// A page whose main thread never yields (a loop in the app's start) answers no evaluate: the
// run reports it as hanging, with what the console said, instead of waiting out the job.
let answered = 0;
const report = (verdict, detail) => {
  console.log(`SMOKE ${app}: ${verdict} (${detail})`);
  for (const p of problems) console.log(`  problem: ${p}`);
  if (refused.size) console.log(`  network refused (hosts): ${[...refused].map(([h, n]) => `${h} x${n}`).join(', ')}`);
};
// Where a hanging page is stuck: the debugger pauses it, as a loop in wasm still takes an
// interrupt, and the paused frames name the functions it is looping in.
const cdp = await context.newCDPSession(page);
const stuckAt = async () => {
  try {
    const paused = new Promise(resolve => cdp.once('Debugger.paused', e => resolve(e)));
    await cdp.send('Debugger.enable');
    await cdp.send('Debugger.pause');
    const e = await Promise.race([paused, new Promise(resolve => setTimeout(() => resolve(null), 15000))]);
    if (!e) return ['  stuck at: the debugger could not pause the page'];
    return ['  stuck at:', ...e.callFrames.slice(0, 14).map(f => `      ${(f.functionName || '(anonymous)').slice(0, 180)}`)];
  } catch (error) {
    return [`  stuck at: no debugger (${String(error.message || error).slice(0, 120)})`];
  }
};
setTimeout(() => {
  report('HANGS', `the page stopped answering ${((Date.now() - answered) / 1000).toFixed(0)} s before the ${((Date.now() - started) / 1000).toFixed(0)} s limit`);
  process.exit(1);
}, timeout + 90000).unref?.();
await page.goto(url, { waitUntil: 'commit' });
answered = Date.now();
let frames = 0, ops = [];
const read = () => Promise.race([
  page.evaluate(() => {
    const d = window.__swiftuiwebDebug;
    if (!d) return { frames: 0, ops: [] };
    return { frames: d.frameCount(), ops: d.displayList() };
  }).then(r => { answered = Date.now(); return r; }),
  new Promise(resolve => setTimeout(() => resolve({ frames, ops }), 10000)),
]).catch(() => ({ frames: 0, ops: [] }));
const hanging = () => Date.now() - answered > 60000;
while (Date.now() - started < timeout && !crashed && !hanging()) {
  ({ frames, ops } = await read());
  if (frames > 0 && content(ops).length > 0) break;
  await page.waitForTimeout(500);
}
// A crash soon after the first frame counts too.
if (!crashed) { await page.waitForTimeout(5000); ({ frames, ops } = await read()); }
const drawn = content(ops);
const texts = ops.filter(op => op.startsWith('drawText')).map(op => (op.match(/"([^"]*)"/) || [])[1]).filter(Boolean);
const verdict = crashed ? 'CRASH' : hanging() ? 'HANGS' : frames === 0 ? 'NO FRAME' : drawn.length === 0 ? 'BLANK' : 'STARTS';
const seconds = ((Date.now() - started) / 1000).toFixed(1);
console.log(`SMOKE ${app}: ${verdict} (${frames} frames, ${drawn.length} draw operations, ${seconds} s)`);
if (verdict === 'HANGS') for (const line of await stuckAt()) console.log(line);
if (texts.length) console.log(`  first texts: ${texts.slice(0, 6).map(t => JSON.stringify(t.slice(0, 40))).join(', ')}`);
if (crashed) console.log(`  crash: ${crashed}`);
for (const p of problems) console.log(`  problem: ${p}`);
if (refused.size) console.log(`  network refused (hosts): ${[...refused].map(([h, n]) => `${h} x${n}`).join(', ')}`);
if (verdict !== 'HANGS') await browser.close();
process.exit(verdict === 'STARTS' ? 0 : 1);
