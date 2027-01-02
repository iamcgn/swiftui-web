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

// How the page is drawn, which the timings depend on (SMOKE_DRAWING):
// - cpu (the default since run 5): the 2D canvas on the CPU. Chromium on GitHub's Linux machines
//   otherwise draws it on SwiftShader, a GPU emulated in software, which made OscarWeather's
//   first frame 237.5 s instead of 16.9 s;
// - swiftshader: as runs 1 to 4 drew, for comparison;
// - gpu: the machine's own GPU (the laptop's job), in new headless mode without vsync, which also
//   gives frames in a login session fast user switching has put in the background.
const drawing = process.env.SMOKE_DRAWING || 'cpu';
let launch;
if (drawing === 'gpu') {
  globalThis.__swiftuiwebOwnGL = true;   // ci-software-gl.mjs leaves this launch alone
  launch = { headless: false, args: ['--headless=new', '--ignore-gpu-blocklist', '--disable-gpu-vsync', '--disable-frame-rate-limit'], renderer: null };
} else {
  launch = await webglLaunch();
}
const extraArgs = drawing === 'cpu' ? ['--disable-accelerated-2d-canvas'] : [];
const browser = await chromium.launch({ headless: launch.headless, args: [...launch.args, ...extraArgs] });
browser.on('disconnected', () => console.log('  the browser closed (its GPU process or the browser itself ended)'));
// The context comes first, and the GPU probe is a page in it that stays open until the app's page
// is: on the laptop's GPU job, closing the browser's only page let Chromium end before the app's
// context was made ("Target page, context or browser has been closed").
const context = await browser.newContext({ viewport: { width: 390, height: 844 }, hasTouch: true, isMobile: true, deviceScaleFactor: 2 });
let probe = null;
if (drawing === 'gpu') {
  probe = await context.newPage();
  await probe.setContent('<canvas></canvas>');
  launch.renderer = await probe.evaluate(() => {
    const gl = document.querySelector('canvas').getContext('webgl2');
    if (!gl) return 'no WebGL2';
    const info = gl.getExtension('WEBGL_debug_renderer_info');
    return String(info ? gl.getParameter(info.UNMASKED_RENDERER_WEBGL) : gl.getParameter(gl.RENDERER));
  });
}
const drawnOn = drawing === 'cpu' ? 'canvas on the CPU' : `canvas on ${drawing === 'gpu' ? 'the GPU' : 'SwiftShader'} (${launch.renderer})`;
console.log(`drawing: ${drawnOn}`);
const page = await context.newPage();
if (probe) await probe.close();
const problems = [];
let crashed = null;
const fatal = /RuntimeError|unreachable|Fatal error|fatalError|Precondition failed|Assertion failed|out of bounds|stack overflow/i;
const note = (line) => {
  // A trap's stack runs to several lines: those keep room for its frames.
  const text = line.slice(0, line.includes('\n      at ') ? 9000 : 300);
  if (problems.length < 8) problems.push(text);
  if (!crashed && fatal.test(line)) crashed = text;
};
// A wasm trap's stack names the functions it ran through (the module keeps its name section):
// the first frames say where a trap like a signature mismatch happened.
page.on('pageerror', e => note('pageerror: ' + e.message
  + (e.stack ? '\n      ' + e.stack.split('\n').slice(1).filter((l, i, all) => i === 0 || l !== all[i - 1]).slice(0, 40).map(l => l.trim().replace(/\(http:[^)]*\)/, '').slice(0, 180)).join('\n      ') : '')));
page.on('crash', () => { crashed = crashed || 'the page crashed'; });
// Every console line is kept: an app that starts blank gets its first ones in the report.
const consoleLines = [];
page.on('console', m => {
  if (consoleLines.length < 200) consoleLines.push(`${m.type()}: ${m.text().slice(0, 300)}`);
  if (m.type() === 'error') note('console error: ' + m.text()); else if (fatal.test(m.text())) note(m.text());
});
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
// Where the time to the first screen goes: the module's download (the resource timing of the
// .wasm), its compile and instantiation (the page's WebAssembly calls, timed here), the app's
// own start on the main thread (a CPU profile, summarised for a slow app), and refused network
// calls (each counted, with when the last one was refused).
// A trap's stack reaches the app's own frames: V8 keeps 10 by default, all of them the runtime's.
await context.addInitScript(() => { Error.stackTraceLimit = 60; });
await context.addInitScript(() => {
  const times = (window.__smokeTimes = {});
  const wrap = (name) => {
    const original = WebAssembly[name];
    if (!original) return;
    WebAssembly[name] = async function (...args) {
      if (times.compileStart === undefined) times.compileStart = performance.now();
      const result = await original.apply(this, args);
      times.compileEnd = performance.now();
      return result;
    };
  };
  wrap('instantiateStreaming'); wrap('instantiate'); wrap('compileStreaming'); wrap('compile');
});
let lastRefused = 0;
page.on('requestfailed', () => { lastRefused = Date.now() - started; });
await cdp.send('Profiler.enable');
await cdp.send('Profiler.setSamplingInterval', { interval: 2000 });
await cdp.send('Profiler.start');
let profiling = true;
await page.goto(url, { waitUntil: 'commit' });
answered = Date.now();
let firstFrameAt = null;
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
  if (frames > 0 && firstFrameAt === null) firstFrameAt = Date.now() - started;
  if (frames > 0 && content(ops).length > 0) break;
  await page.waitForTimeout(500);
}
// A crash soon after the first frame counts too.
if (!crashed) { await page.waitForTimeout(5000); ({ frames, ops } = await read()); }
// A page that drew its first frame and nothing since: does it draw when asked for a frame?
// If it does, the app's content came after the first frame and nothing asked for another.
let drewAfterResize = null;
if (!crashed && !hanging() && frames > 0 && content(ops).length === 0) {
  const size = page.viewportSize();
  if (size) {
    await page.setViewportSize({ width: size.width, height: size.height - 1 });
    await page.waitForTimeout(2000);
    const after = await read();
    drewAfterResize = content(after.ops).length;
    await page.setViewportSize(size);
  }
}
const drawn = content(ops);
const texts = ops.filter(op => op.startsWith('drawText')).map(op => (op.match(/"([^"]*)"/) || [])[1]).filter(Boolean);
const verdict = crashed ? 'CRASH' : hanging() ? 'HANGS' : frames === 0 ? 'NO FRAME' : drawn.length === 0 ? 'BLANK' : 'STARTS';
const seconds = ((Date.now() - started) / 1000).toFixed(1);
const SLOW_MS = 20000;
const slow = firstFrameAt === null || firstFrameAt > SLOW_MS;
const shortDrawing = drawing === 'cpu' ? 'CPU canvas' : drawing === 'gpu' ? 'GPU canvas' : 'SwiftShader canvas';
const firstFrame = firstFrameAt === null ? `no first frame, ${shortDrawing}` : `first frame ${(firstFrameAt / 1000).toFixed(1)} s${firstFrameAt > SLOW_MS ? ', SLOW' : ''}, ${shortDrawing}`;
console.log(`SMOKE ${app}: ${verdict} (${frames} frames, ${drawn.length} draw operations, ${firstFrame}, ${seconds} s)`);
// The timing of the start, for every app; a CPU profile summary for a slow one.
const timing = verdict === 'HANGS' ? null : await Promise.race([
  page.evaluate(() => {
    const wasm = performance.getEntriesByType('resource').filter(e => e.name.endsWith('.wasm'));
    const t = window.__smokeTimes || {};
    return { fetched: wasm.length ? Math.max(...wasm.map(e => e.responseEnd)) : null,
             bytes: wasm.reduce((n, e) => n + (e.encodedBodySize || 0), 0),
             compileStart: t.compileStart ?? null, compileEnd: t.compileEnd ?? null,
             navigation: performance.timeOrigin };
  }),
  new Promise(resolve => setTimeout(() => resolve(null), 10000)),
]).catch(() => null);
if (timing) {
  const s = (ms) => ms == null ? '?' : `${(ms / 1000).toFixed(1)} s`;
  const compile = timing.compileStart != null && timing.compileEnd != null ? timing.compileEnd - timing.compileStart : null;
  const launch = firstFrameAt != null && timing.compileEnd != null ? Math.max(0, firstFrameAt - timing.compileEnd) : null;
  console.log(`  timing: module ${(timing.bytes / 1048576).toFixed(1)} MB fetched by ${s(timing.fetched)}, compiled and instantiated in ${s(compile)} (done at ${s(timing.compileEnd)}), `
    + `app start to first frame ${s(launch)}` + (refused.size ? `, last refused network call at ${s(lastRefused)}` : ''));
}
// SMOKE_PROFILE=1 summarises every app's main thread, not only a slow one's (the laptop's GPU run).
if (profiling && (slow || verdict !== 'STARTS' || process.env.SMOKE_PROFILE === '1')) {
  profiling = false;
  try {
    const { profile } = await Promise.race([cdp.send('Profiler.stop'), new Promise((_, reject) => setTimeout(() => reject(new Error('timed out')), 20000))]);
    const byId = new Map(profile.nodes.map(n => [n.id, n]));
    const self = new Map();
    const deltas = profile.timeDeltas || [];
    profile.samples.forEach((id, i) => {
      const node = byId.get(id); const name = node?.callFrame?.functionName || `(${node?.callFrame?.url ? 'anonymous' : 'program'})`;
      self.set(name, (self.get(name) || 0) + (deltas[i] || 0));
    });
    const total = [...self.values()].reduce((a, b) => a + b, 0) || 1;
    const group = (name) => name === '(idle)' ? 'idle' : name === '(garbage collector)' ? 'garbage collection'
      : name === '(program)' ? 'browser (compiling, layout, GL)' : /^\$s|^\$S|^\$ss|wasm-function/.test(name) ? 'app wasm (Swift)' : 'JavaScript and other wasm';
    const groups = new Map();
    for (const [name, us] of self) groups.set(group(name), (groups.get(group(name)) || 0) + us);
    console.log(`  main thread from load until the report: ${[...groups].sort((a, b) => b[1] - a[1]).map(([g, us]) => `${g} ${(us / 1e6).toFixed(1)} s (${Math.round(100 * us / total)}%)`).join(', ')}`);
    console.log('  busiest functions:');
    for (const [name, us] of [...self].filter(([n]) => n !== '(idle)').sort((a, b) => b[1] - a[1]).slice(0, 12)) {
      console.log(`      ${(us / 1e6).toFixed(2)} s  ${name.slice(0, 150)}`);
    }
  } catch (error) {
    console.log(`  main thread: no profile (${String(error.message || error).slice(0, 100)})`);
  }
}
if (verdict === 'HANGS') for (const line of await stuckAt()) console.log(line);
if (texts.length) console.log(`  first texts: ${texts.slice(0, 6).map(t => JSON.stringify(t.slice(0, 40))).join(', ')}`);
if (drewAfterResize !== null) {
  console.log(drewAfterResize > 0
    ? `  draws ${drewAfterResize} operations once asked for a frame: the app's content came after the first frame and nothing asked for another`
    : '  draws nothing even when asked for a frame');
  const semantics = await page.evaluate(() => { try { const s = window.__swiftuiwebDebug.semantics(); return typeof s === 'string' ? s.slice(0, 600) : JSON.stringify(s).slice(0, 600); } catch (e) { return `none (${e})`; } }).catch(() => 'unreadable');
  console.log(`  semantics: ${semantics}`);
}
// A page that drew nothing: what its console said, first lines first.
if (verdict !== 'STARTS' && consoleLines.length) {
  console.log('  console (first 20 lines):');
  for (const line of consoleLines.slice(0, 20)) console.log(`      ${line}`);
}
if (crashed) console.log(`  crash: ${crashed}`);
for (const p of problems) console.log(`  problem: ${p}`);
if (refused.size) console.log(`  network refused (hosts): ${[...refused].map(([h, n]) => `${h} x${n}`).join(', ')}`);
if (verdict !== 'HANGS') await browser.close();
process.exit(verdict === 'STARTS' ? 0 : 1);
